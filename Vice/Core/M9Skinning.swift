import Foundation
import simd

// M26: one shared builder for the iPhone app and the snapshot harness.

// M9 skinned character meshes. Each archetype is one continuous body mesh
// with four joint influences per vertex. The mesh is stored in bind pose and
// deformed by the M5/M9 16-joint rig through a palette of skin matrices.
//
// M27: natural human proportions, neutral face, layered hair, jointed
// fingers, fitted collar/sleeves and no ball shoulders. M26: one shared
// builder for the iPhone app and the snapshot harness.
// The neck runs from the torso into the head, proportions follow the rig
// joints, the head carries M26 face-atlas UVs, hair has a real hairline,
// sideburns and layered volume, hands have a thumb and finger block, shoes
// have a toe cap, heel and laces, and clothing has collar, pocket and seam
// detail.

/// Matches `SkinnedVertex` in Shaders.metal (112 bytes, 16-byte aligned).
struct M9SkinnedVertex {
    var position: SIMD3<Float>
    var normal: SIMD3<Float>
    var color: SIMD3<Float>
    /// x = metallic, y = roughness, z = emissive strength,
    /// w = material flag (13 skin, 14 cloth, 15 hair, 16 shoe).
    var params: SIMD4<Float>
    /// Four joint indices, stored as exact floats for a simple layout.
    var joints: SIMD4<Float>
    /// Four skin weights; they sum to one.
    var weights: SIMD4<Float>
    /// M25 face-atlas UV for skin vertices on the front of the head;
    /// zero for every other vertex.
    var uv: SIMD2<Float>
}

struct M9SkinnedMeshData {
    let vertices: [M9SkinnedVertex]
    let indices: [UInt32]
}

enum M9SkinCatalog {
    static let jointsPerInstance = M9PrototypeBudget.skinnedJointsPerInstance
    static let styleCount = M9ArchetypeCatalog.styleCount
    static let jointVertexField = 0

    /// Bind pose transforms in part order (hips, torso, neck, head, arms,
    /// legs). Built once from the neutral rig pose.
    static let bindPose: [simd_float4x4] = {
        let pose = CharacterRig.solve(
            animation: CharacterAnimationState(),
            basePosition: SIMD3<Float>(0, 0, 0),
            yaw: 0.0,
            scale: 1.0
        )
        return pose.parts.map { $0.transform }
    }()

    static let bindInverse: [simd_float4x4] = bindPose.map { simd_inverse($0) }

    static func archetype(forStyle style: Int) -> M9Archetype {
        M9ArchetypeCatalog.archetype(forSkinStyle: style)
    }

    /// Maps pose parts to skin matrices in world space:
    /// `poseBone * inverse(bindBone)`.
    static func skinPalette(for pose: CharacterPoseResult) -> [simd_float4x4] {
        var palette: [simd_float4x4] = []
        palette.reserveCapacity(jointsPerInstance)
        let count = min(pose.parts.count, jointsPerInstance)
        for index in 0..<count {
            palette.append(pose.parts[index].transform * bindInverse[index])
        }
        while palette.count < jointsPerInstance {
            palette.append(matrix_identity_float4x4)
        }
        return palette
    }

    /// CPU skinning helper used by tests and by fallback code.
    static func skinPosition(vertex: M9SkinnedVertex, palette: [simd_float4x4]) -> SIMD3<Float> {
        let j = vertex.joints
        let w = vertex.weights
        var result = SIMD3<Float>(0, 0, 0)
        let indices = [Int(j.x + 0.5), Int(j.y + 0.5), Int(j.z + 0.5), Int(j.w + 0.5)]
        let weights = [w.x, w.y, w.z, w.w]
        for slot in 0..<4 {
            let weight = weights[slot]
            guard weight > 0.0001 else { continue }
            let index = min(max(indices[slot], 0), palette.count - 1)
            let p = palette[index] * SIMD4<Float>(vertex.position.x, vertex.position.y, vertex.position.z, 1.0)
            result += SIMD3<Float>(p.x, p.y, p.z) * weight
        }
        return result
    }

    static func buildMesh(style: Int) -> M9SkinnedMeshData {
        let arch = archetype(forStyle: style)
        var builder = SkinMeshBuilder(archetype: arch)
        builder.build()
        return builder.data
    }

    static func buildAllMeshes() -> [M9SkinnedMeshData] {
        var result: [M9SkinnedMeshData] = []
        result.reserveCapacity(styleCount)
        for style in 0..<styleCount {
            result.append(buildMesh(style: style))
        }
        return result
    }
}

private struct SkinMeshBuilder {
    let arch: M9Archetype
    private var vertices: [M9SkinnedVertex] = []
    private var indices: [UInt32] = []

    private static let skinParams = SIMD4<Float>(0.0, 0.62, 0.0, 13.0)
    private static let clothParams = SIMD4<Float>(0.0, 0.86, 0.0, 14.0)
    private static let hairParams = SIMD4<Float>(0.0, 0.48, 0.0, 15.0)
    private static let shoeParams = SIMD4<Float>(0.05, 0.55, 0.0, 16.0)

    init(archetype: M9Archetype) {
        self.arch = archetype
    }

    var data: M9SkinnedMeshData {
        M9SkinnedMeshData(vertices: vertices, indices: indices)
    }

    private static func smooth(_ t: Float) -> Float {
        let x = min(max(t, 0.0), 1.0)
        return x * x * (3.0 - 2.0 * x)
    }

    private func bind(_ joint: Int) -> simd_float4x4 {
        let safe = min(max(joint, 0), M9SkinCatalog.bindPose.count - 1)
        return M9SkinCatalog.bindPose[safe]
    }

    private func transformPoint(joint: Int, local: SIMD3<Float>) -> SIMD3<Float> {
        let p = bind(joint) * SIMD4<Float>(local.x, local.y, local.z, 1.0)
        return SIMD3<Float>(p.x, p.y, p.z)
    }

    private func transformNormal(joint: Int, local: SIMD3<Float>) -> SIMD3<Float> {
        let m = bind(joint)
        let v = SIMD3<Float>(
            m.columns.0.x * local.x + m.columns.1.x * local.y + m.columns.2.x * local.z,
            m.columns.0.y * local.x + m.columns.1.y * local.y + m.columns.2.y * local.z,
            m.columns.0.z * local.x + m.columns.1.z * local.y + m.columns.2.z * local.z
        )
        let len = simd_length(v)
        return len > 0.0001 ? v / len : SIMD3<Float>(0, 1, 0)
    }

    private mutating func addVertex(
        _ position: SIMD3<Float>,
        normal: SIMD3<Float>,
        color: SIMD3<Float>,
        params: SIMD4<Float>,
        joints: (Int, Int, Float, Float),
        uv: SIMD2<Float> = SIMD2<Float>(0.0, 0.0)
    ) {
        let w0 = max(joints.2, 0.0)
        let w1 = max(joints.3, 0.0)
        let sum = w0 + w1
        let a = sum > 0.0001 ? w0 / sum : 1.0
        let b = sum > 0.0001 ? w1 / sum : 0.0
        vertices.append(M9SkinnedVertex(
            position: position,
            normal: normal,
            color: color,
            params: params,
            joints: SIMD4<Float>(Float(joints.0), Float(joints.1), 0.0, 0.0),
            weights: SIMD4<Float>(a, b, 0.0, 0.0),
            uv: uv
        ))
    }

    /// Tapered tube along a bone's local -Y axis, optionally blended with a
    /// second joint at the top and bottom.
    private mutating func addTube(
        bone: Int,
        length: Float,
        radiusTop: Float,
        radiusBottom: Float,
        depthScale: Float = 1.0,
        sides: Int = 10,
        rings: Int = 5,
        color: SIMD3<Float>,
        params: SIMD4<Float>,
        otherJoint: Int? = nil,
        otherWeightTop: Float = 0.0,
        otherWeightBottom: Float = 0.0,
        yOffset: Float = 0.0
    ) {
        let safeSides = max(sides, 3)
        let safeRings = max(rings, 2)
        let base = UInt32(vertices.count)
        for ring in 0...safeRings {
            let t = Float(ring) / Float(safeRings)
            let radius = radiusTop + (radiusBottom - radiusTop) * t
            let y = yOffset - t * length
            let blend = SkinMeshBuilder.smooth(t)
            let otherW = otherWeightTop + (otherWeightBottom - otherWeightTop) * blend
            let other = otherJoint ?? bone
            for side in 0..<safeSides {
                let angle = Float(side) / Float(safeSides) * 2.0 * Float.pi
                let cx = cosf(angle)
                let sz = sinf(angle)
                let local = SIMD3<Float>(cx * radius, y, sz * radius * depthScale)
                let nLocal = simd_normalize(SIMD3<Float>(cx, 0.0, sz * depthScale))
                addVertex(
                    transformPoint(joint: bone, local: local),
                    normal: transformNormal(joint: bone, local: nLocal),
                    color: color,
                    params: params,
                    joints: (bone, other, 1.0 - otherW, otherW)
                )
            }
        }
        for ring in 0..<safeRings {
            for side in 0..<safeSides {
                let nextSide = (side + 1) % safeSides
                let a = base + UInt32(ring * safeSides + side)
                let b = base + UInt32(ring * safeSides + nextSide)
                let c = base + UInt32((ring + 1) * safeSides + nextSide)
                let d = base + UInt32((ring + 1) * safeSides + side)
                indices.append(a)
                indices.append(b)
                indices.append(c)
                indices.append(a)
                indices.append(c)
                indices.append(d)
            }
        }
    }

    /// Ellipsoid in a bone's local space. Latitude runs -pi/2...pi/2 and
    /// longitude runs around the local Y axis. When `faceUV` is true the
    /// front cap carries face-atlas UVs for `faceCell`.
    private mutating func addEllipsoid(
        bone: Int,
        center: SIMD3<Float>,
        radii: SIMD3<Float>,
        latMin: Float = -Float.pi * 0.5,
        latMax: Float = Float.pi * 0.5,
        lonCount: Int = 10,
        latCount: Int = 6,
        color: SIMD3<Float>,
        params: SIMD4<Float>,
        otherJoint: Int? = nil,
        otherWeight: Float = 0.0,
        faceUV: Bool = false,
        faceCell: Int = 0
    ) {
        let safeLon = max(lonCount, 3)
        let safeLat = max(latCount, 2)
        let base = UInt32(vertices.count)
        let other = otherJoint ?? bone
        // M27 reuses the M26 cell layout on a 2x atlas. M26: M26MaterialRules.faceCellRect(style: faceCell)
        let faceRect = M27MaterialRules.faceCellRect(style: faceCell)
        for latIndex in 0...safeLat {
            let v = Float(latIndex) / Float(safeLat)
            let lat = latMin + (latMax - latMin) * v
            let cl = cosf(lat)
            let sl = sinf(lat)
            for lonIndex in 0...safeLon {
                let u = Float(lonIndex) / Float(safeLon)
                let lon = u * 2.0 * Float.pi
                let local = SIMD3<Float>(
                    center.x + cosf(lon) * cl * radii.x,
                    center.y + sl * radii.y,
                    center.z + sinf(lon) * cl * radii.z
                )
                let nLocalRaw = SIMD3<Float>(
                    cosf(lon) * cl / max(radii.x, 0.001),
                    sl / max(radii.y, 0.001),
                    sinf(lon) * cl / max(radii.z, 0.001)
                )
                let nLength = simd_length(nLocalRaw)
                let nLocal = nLength > 0.0001 ? nLocalRaw / nLength : SIMD3<Float>(0, 1, 0)
                var uv = SIMD2<Float>(0.0, 0.0)
                if faceUV {
                    let nx = (local.x - center.x) / max(radii.x, 0.001)
                    let ny = (local.y - center.y) / max(radii.y, 0.001)
                    let nz = (local.z - center.z) / max(radii.z, 0.001)
                    if nz > 0.16 && abs(nx) < 0.94 && ny > -0.90 && ny < 0.82 {
                        let uLocal = 0.5 + atan2f(nx, nz) / (2.0 * Float.pi)
                        let vLocal = 0.5 - ny * 0.5
                        uv = SIMD2<Float>(
                            faceRect.u0 + uLocal * (faceRect.u1 - faceRect.u0),
                            faceRect.v0 + vLocal * (faceRect.v1 - faceRect.v0)
                        )
                    }
                }
                addVertex(
                    transformPoint(joint: bone, local: local),
                    normal: transformNormal(joint: bone, local: nLocal),
                    color: color,
                    params: params,
                    joints: (bone, other, 1.0 - otherWeight, otherWeight),
                    uv: uv
                )
            }
        }
        let row = safeLon + 1
        for latIndex in 0..<safeLat {
            for lonIndex in 0..<safeLon {
                let a = base + UInt32(latIndex * row + lonIndex)
                let b = base + UInt32(latIndex * row + lonIndex + 1)
                let c = base + UInt32((latIndex + 1) * row + lonIndex + 1)
                let d = base + UInt32((latIndex + 1) * row + lonIndex)
                indices.append(a)
                indices.append(b)
                indices.append(c)
                indices.append(a)
                indices.append(c)
                indices.append(d)
            }
        }
    }

    mutating func build() {
        let hipW = arch.hipWidth
        let shoulderW = arch.shoulderWidth
        let depth = arch.torsoDepth
        let armR = arch.armThickness
        let legR = arch.legThickness
        let hs = arch.headScale
        let cloth = SkinMeshBuilder.clothParams
        let skin = SkinMeshBuilder.skinParams
        let hair = SkinMeshBuilder.hairParams
        let shoe = SkinMeshBuilder.shoeParams
        // M25: quiet tonal seams keep the clothing one clean colour, never
        // loud stripes or an accent-coloured placket.
        let seamTop = arch.top * 0.84
        let seamBottom = arch.bottom * 0.82
        let seamAccent = arch.top * 0.88

        // MARK: Hips and torso
        // Hips / pelvis (joint 0), blended into the torso at the belt line.
        addEllipsoid(
            bone: 0, center: SIMD3<Float>(0, 0.015, 0),
            radii: SIMD3<Float>(hipW * 1.04, 0.135, depth * 0.92),
            latMin: -Float.pi * 0.5, latMax: Float.pi * 0.5, lonCount: 14, latCount: 6,
            color: arch.bottom, params: cloth, otherJoint: 1, otherWeight: 0.18
        )
        // M27 natural torso: chest tapers into a narrower waist and then
        // widens slightly at the hips. The shoulder line slopes down into the
        // sleeves instead of sitting under two ball joints.
        addTube(
            bone: 1, length: 0.26, radiusTop: shoulderW * 0.98, radiusBottom: hipW * 0.80,
            depthScale: depth / max(shoulderW, 0.05) * 0.86, sides: 16, rings: 6,
            color: arch.top, params: cloth, otherJoint: 0, otherWeightTop: 0.0, otherWeightBottom: 0.08,
            yOffset: 0.44
        )
        addTube(
            bone: 1, length: 0.25, radiusTop: hipW * 0.80, radiusBottom: hipW * 0.96,
            depthScale: depth / max(shoulderW, 0.05) * 0.88, sides: 16, rings: 5,
            color: arch.top, params: cloth, otherJoint: 0, otherWeightTop: 0.05, otherWeightBottom: 0.34,
            yOffset: 0.19
        )
        // Sloped trapezius and shoulder caps: smaller than M26 and tucked into
        // the sleeve top so no sphere reads at the shoulder.
        addEllipsoid(
            bone: 1, center: SIMD3<Float>(0, 0.425, -0.004),
            radii: SIMD3<Float>(shoulderW * 0.78, 0.048, depth * 0.72),
            lonCount: 14, latCount: 4, color: arch.top, params: cloth,
            otherJoint: 2, otherWeight: 0.10
        )
        for joint in [4, 7] {
            addEllipsoid(
                bone: joint, center: SIMD3<Float>(0, 0.018, 0),
                radii: SIMD3<Float>(armR * 0.94, armR * 0.86, armR * 0.96),
                lonCount: 10, latCount: 4, color: arch.top, params: cloth,
                otherJoint: 1, otherWeight: 0.55
            )
        }

        // MARK: Neck and head
        // M25: the neck starts inside the torso (y = 0.435 in torso space)
        // and ends inside the head (y = -0.025 in head space), so there is
        // no gap between the collar and the jaw.
        addTube(
            bone: 2, length: 0.095, radiusTop: 0.056 * hs, radiusBottom: 0.069 * hs,
            depthScale: 0.94, sides: 12, rings: 4, color: arch.skin, params: skin,
            otherJoint: 3, otherWeightTop: 0.55, otherWeightBottom: 0.0,
            yOffset: 0.058
        )
        // Blend the neck base into the torso as well.
        addEllipsoid(
            bone: 2, center: SIMD3<Float>(0, -0.020, 0.0),
            radii: SIMD3<Float>(0.072 * hs, 0.034, 0.066 * hs),
            lonCount: 12, latCount: 3, color: arch.skin, params: skin,
            otherJoint: 1, otherWeight: 0.55
        )
        // Head ellipsoid with face-atlas UVs on the front cap.
        addEllipsoid(
            bone: 3, center: SIMD3<Float>(0, 0.085, 0.004),
            radii: SIMD3<Float>(0.095 * hs, 0.122 * hs, 0.104 * hs),
            lonCount: 18, latCount: 12, color: arch.skin, params: skin,
            otherJoint: 2, otherWeight: 0.10, faceUV: true, faceCell: arch.id
        )
        // Jaw and chin sit just under the head shell so they give a human
        // profile without covering the face atlas with a second skin patch.
        addEllipsoid(
            bone: 3, center: SIMD3<Float>(0, 0.018, 0.006),
            radii: SIMD3<Float>(0.062 * hs, 0.042 * hs, 0.060 * hs),
            lonCount: 12, latCount: 6, color: arch.skin, params: skin,
            otherJoint: 3, otherWeight: 0.0
        )
        // M27 neutral natural face geometry: soft brow plane (same skin
        // tone, no dark bar), subtle nose bridge, small tip and wings, thin
        // skin-tone lips and flat cheek planes. The 2x atlas supplies small
        // almond eyes with iris and catchlight, soft brows and lip colour.
        // M26 face structure markers stay for source checks.
        addEllipsoid(
            bone: 3, center: SIMD3<Float>(0, 0.130, 0.086 * hs),
            radii: SIMD3<Float>(0.060 * hs, 0.008 * hs, 0.012 * hs),
            lonCount: 12, latCount: 3, color: arch.skin * 0.985, params: skin
        )
        for side in [Float(1.0), Float(-1.0)] {
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(side * 0.050 * hs, 0.074, 0.074 * hs),
                radii: SIMD3<Float>(0.024 * hs, 0.020 * hs, 0.013 * hs),
                lonCount: 8, latCount: 4, color: arch.skin * 1.01, params: skin
            )
        }
        addEllipsoid(
            bone: 3, center: SIMD3<Float>(0, 0.098, 0.097 * hs),
            radii: SIMD3<Float>(0.009 * hs, 0.032 * hs, 0.013 * hs),
            lonCount: 8, latCount: 4, color: arch.skin * 0.985, params: skin
        )
        addEllipsoid(
            bone: 3, center: SIMD3<Float>(0, 0.066, 0.106 * hs),
            radii: SIMD3<Float>(0.014 * hs, 0.012 * hs, 0.014 * hs),
            lonCount: 8, latCount: 4, color: arch.skin * 1.015, params: skin
        )
        for side in [Float(1.0), Float(-1.0)] {
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(side * 0.010 * hs, 0.061, 0.105 * hs),
                radii: SIMD3<Float>(0.0055 * hs, 0.0045 * hs, 0.005 * hs),
                lonCount: 6, latCount: 3, color: arch.skin * 0.72, params: skin
            )
        }
        // Thin lips tinted from the skin tone, never thick painted bands.
        let lipColor = arch.skin * 0.78 + SIMD3<Float>(0.11, 0.035, 0.025)
        addEllipsoid(
            bone: 3, center: SIMD3<Float>(0, 0.043, 0.098 * hs),
            radii: SIMD3<Float>(0.022 * hs, 0.0038 * hs, 0.007 * hs),
            lonCount: 10, latCount: 3, color: lipColor, params: skin
        )
        addEllipsoid(
            bone: 3, center: SIMD3<Float>(0, 0.036, 0.0975 * hs),
            radii: SIMD3<Float>(0.019 * hs, 0.0044 * hs, 0.007 * hs),
            lonCount: 10, latCount: 3, color: lipColor * 1.04, params: skin
        )
        // Ears with a softer inner fold.
        for side in [Float(1.0), Float(-1.0)] {
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(side * 0.093 * hs, 0.082, 0.002),
                radii: SIMD3<Float>(0.014 * hs, 0.028 * hs, 0.018 * hs),
                lonCount: 8, latCount: 4, color: arch.skin * 0.96, params: skin
            )
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(side * 0.098 * hs, 0.082, 0.010),
                radii: SIMD3<Float>(0.007 * hs, 0.016 * hs, 0.009 * hs),
                lonCount: 6, latCount: 3, color: arch.skin * 0.80, params: skin
            )
        }
        // M26 hair marker. M27 hair is a layered shape with a real hairline:
        // a thinner crown shell, occipital back volume, swept fringe locks
        // along the forehead and slim sideburns, never a smooth helmet cap.
        addEllipsoid(
            bone: 3, center: SIMD3<Float>(0, 0.130, -0.012),
            radii: SIMD3<Float>(0.098 * hs, 0.092 * hs, 0.104 * hs),
            latMin: 0.24, latMax: Float.pi * 0.5, lonCount: 16, latCount: 5,
            color: arch.hair, params: hair
        )
        addEllipsoid(
            bone: 3, center: SIMD3<Float>(0, 0.086, -0.058),
            radii: SIMD3<Float>(0.090 * hs, 0.090 * hs, 0.052 * hs),
            lonCount: 12, latCount: 5, color: arch.hair * 0.94, params: hair
        )
        // Front hairline: four swept locks across the forehead, with varied
        // lengths so the edge is irregular instead of a straight cap brim.
        let fringeLocks: [(Float, Float, Float)] = [
            (-0.060, 0.172, 0.054), (-0.026, 0.184, 0.074),
            (0.014, 0.186, 0.078), (0.050, 0.174, 0.058)
        ]
        for (lx, ly, lz) in fringeLocks {
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(lx * hs, ly * hs, lz * hs),
                radii: SIMD3<Float>(0.030 * hs, 0.022 * hs, 0.030 * hs),
                lonCount: 8, latCount: 4, color: arch.hair * 1.06, params: hair
            )
        }
        // Side volume over the temples and slim sideburns.
        for side in [Float(1.0), Float(-1.0)] {
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(side * 0.086 * hs, 0.128, 0.006 * hs),
                radii: SIMD3<Float>(0.026 * hs, 0.058 * hs, 0.070 * hs),
                lonCount: 8, latCount: 4, color: arch.hair * 0.97, params: hair
            )
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(side * 0.090 * hs, 0.106, 0.022 * hs),
                radii: SIMD3<Float>(0.008 * hs, 0.034 * hs, 0.016 * hs),
                lonCount: 8, latCount: 4, color: arch.hair * 0.92, params: hair
            )
        }
        switch arch.hairStyle {
        case 1:
            // Worker cap crown, short brim and a darker band.
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(0, 0.190, -0.004),
                radii: SIMD3<Float>(0.108 * hs, 0.050 * hs, 0.112 * hs),
                lonCount: 12, latCount: 4, color: arch.accent, params: cloth
            )
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(0, 0.112, 0.090), radii: SIMD3<Float>(0.105, 0.016, 0.070),
                lonCount: 10, latCount: 3, color: arch.accent, params: cloth
            )
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(0, 0.160, -0.002),
                radii: SIMD3<Float>(0.110 * hs, 0.012 * hs, 0.114 * hs),
                lonCount: 12, latCount: 2, color: arch.top * 0.62, params: cloth
            )
        case 2:
            // Tourist wide-brim sun hat above long hair.
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(0, 0.005, -0.080),
                radii: SIMD3<Float>(0.092 * hs, 0.145 * hs, 0.048 * hs),
                lonCount: 10, latCount: 4, color: arch.hair, params: hair
            )
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(0, 0.152, 0.0),
                radii: SIMD3<Float>(0.188 * hs, 0.018 * hs, 0.188 * hs),
                lonCount: 14, latCount: 3, color: arch.accent, params: cloth
            )
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(0, 0.208, 0.0),
                radii: SIMD3<Float>(0.094 * hs, 0.062 * hs, 0.094 * hs),
                lonCount: 12, latCount: 4, color: arch.accent, params: cloth
            )
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(0, 0.176, 0.0),
                radii: SIMD3<Float>(0.098 * hs, 0.013 * hs, 0.098 * hs),
                lonCount: 12, latCount: 2, color: arch.bottom * 0.70, params: cloth
            )
        case 4:
            // Athlete cap with a forward peak.
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(0, 0.178, -0.006),
                radii: SIMD3<Float>(0.104 * hs, 0.050 * hs, 0.108 * hs),
                lonCount: 12, latCount: 4, color: arch.top * 0.72, params: cloth
            )
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(0, 0.142, 0.102), radii: SIMD3<Float>(0.090, 0.015, 0.062),
                lonCount: 10, latCount: 3, color: arch.top * 0.72, params: cloth
            )
        case 3:
            // Bun.
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(0, 0.205, -0.052), radii: SIMD3<Float>(0.052, 0.050, 0.052),
                lonCount: 10, latCount: 4, color: arch.hair, params: hair
            )
        case 5:
            // Long grey hair and a low bun.
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(0, 0.02, -0.082),
                radii: SIMD3<Float>(0.090 * hs, 0.125 * hs, 0.050 * hs),
                lonCount: 10, latCount: 4, color: arch.hair, params: hair
            )
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(0, 0.150, -0.070), radii: SIMD3<Float>(0.050, 0.045, 0.045),
                lonCount: 8, latCount: 4, color: arch.hair, params: hair
            )
        case 6:
            // Police cap and gold badge.
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(0, 0.160, 0.0), radii: SIMD3<Float>(0.118, 0.048, 0.120),
                lonCount: 14, latCount: 3, color: arch.top, params: cloth
            )
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(0, 0.128, 0.105), radii: SIMD3<Float>(0.100, 0.016, 0.062),
                lonCount: 10, latCount: 3, color: SIMD3<Float>(0.03, 0.035, 0.05), params: cloth
            )
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(0, 0.170, 0.108), radii: SIMD3<Float>(0.024, 0.026, 0.012),
                lonCount: 8, latCount: 3, color: arch.accent, params: hair
            )
        default:
            break
        }

        // MARK: Arms
        // M27: fitted sleeves follow the arm taper with a rolled hem at the
        // biceps; no ball shoulder or ball elbow caps. Forearms taper to the
        // wrist and hands have a thumb plus four separate fingers with two
        // segments each and a relaxed inward curl.
        for (upper, lower, hand) in [(4, 5, 6), (7, 8, 9)] {
            // Upper sleeve starts inside the sloped shoulder and tapers down.
            addTube(
                bone: upper, length: 0.285, radiusTop: armR * 1.06, radiusBottom: armR * 0.88,
                depthScale: 0.96, sides: 12, rings: 6, color: arch.top, params: cloth,
                otherJoint: 1, otherWeightTop: 0.42, otherWeightBottom: 0.0,
                yOffset: 0.040
            )
            // Fitted sleeve hem ring at mid upper arm.
            addTube(
                bone: upper, length: 0.028, radiusTop: armR * 0.95, radiusBottom: armR * 0.90,
                depthScale: 0.96, sides: 12, rings: 2, color: seamTop, params: cloth,
                otherJoint: upper, otherWeightTop: 0.0, otherWeightBottom: 0.0,
                yOffset: -0.138
            )
            // Bare skin below the sleeve down to the elbow.
            addTube(
                bone: upper, length: 0.120, radiusTop: armR * 0.83, radiusBottom: armR * 0.78,
                depthScale: 0.94, sides: 10, rings: 4, color: arch.skin, params: skin,
                otherJoint: lower, otherWeightTop: 0.0, otherWeightBottom: 0.30,
                yOffset: -0.170
            )
            // Soft elbow blend, tucked to the joint radius.
            addEllipsoid(
                bone: lower, center: SIMD3<Float>(0, 0.0, 0.0),
                radii: SIMD3<Float>(armR * 0.82, armR * 0.84, armR * 0.82),
                lonCount: 10, latCount: 4, color: arch.skin, params: skin,
                otherJoint: upper, otherWeight: 0.45
            )
            // M26 forearm marker: tapered muscle swell near the elbow, slim
            // wrist, no bulge.
            addTube(
                bone: lower, length: 0.255, radiusTop: armR * 0.82, radiusBottom: armR * 0.58,
                depthScale: 0.92, sides: 10, rings: 6, color: arch.skin, params: skin,
                otherJoint: upper, otherWeightTop: 0.40, otherWeightBottom: 0.0
            )
            addEllipsoid(
                bone: lower, center: SIMD3<Float>(0, -0.070, 0.0),
                radii: SIMD3<Float>(armR * 0.80, 0.070, armR * 0.74),
                lonCount: 10, latCount: 4, color: arch.skin, params: skin,
                otherJoint: upper, otherWeight: 0.20
            )
            // Wrist joint blends into the palm.
            addEllipsoid(
                bone: hand, center: SIMD3<Float>(0, 0.010, 0.0),
                radii: SIMD3<Float>(armR * 0.62, 0.020, armR * 0.56),
                lonCount: 8, latCount: 3, color: arch.skin, params: skin,
                otherJoint: lower, otherWeight: 0.35
            )
            // M26 hand marker. M27 palm: flattened, slightly turned inward.
            addEllipsoid(
                bone: hand, center: SIMD3<Float>(0, -0.042, 0.0),
                radii: SIMD3<Float>(armR * 0.68, 0.054, armR * 0.40),
                lonCount: 10, latCount: 5, color: arch.skin, params: skin,
                otherJoint: lower, otherWeight: 0.18
            )
            // Four fingers: base knuckle, middle phalanx and curled tip. The
            // spread is along Z and the curl bends toward the palm (+X or -X).
            let fingerSpread: [Float] = [-0.030, -0.010, 0.010, 0.030]
            let fingerLengths: [Float] = [0.086, 0.102, 0.098, 0.084]
            let curlSign: Float = (hand == 6) ? 1.0 : -1.0
            for f in 0..<4 {
                let z = fingerSpread[f] * armR * 1.18
                let len = fingerLengths[f]
                let baseY: Float = -0.082
                addEllipsoid(
                    bone: hand, center: SIMD3<Float>(0, baseY, z),
                    radii: SIMD3<Float>(armR * 0.17, 0.024, armR * 0.145),
                    lonCount: 6, latCount: 3, color: arch.skin * 0.99, params: skin,
                    otherJoint: hand, otherWeight: 0.0
                )
                addEllipsoid(
                    bone: hand, center: SIMD3<Float>(curlSign * armR * 0.10, baseY - len * 0.42, z),
                    radii: SIMD3<Float>(armR * 0.155, len * 0.42, armR * 0.135),
                    lonCount: 6, latCount: 3, color: arch.skin * 0.97, params: skin,
                    otherJoint: hand, otherWeight: 0.0
                )
                addEllipsoid(
                    bone: hand, center: SIMD3<Float>(curlSign * armR * 0.24, baseY - len * 0.88, z),
                    radii: SIMD3<Float>(armR * 0.14, len * 0.30, armR * 0.125),
                    lonCount: 6, latCount: 3, color: arch.skin * 0.95, params: skin,
                    otherJoint: hand, otherWeight: 0.0
                )
            }
            // Thumb: two segments angled forward from the palm base.
            let thumbSide: Float = (hand == 6) ? -1.0 : 1.0
            addEllipsoid(
                bone: hand, center: SIMD3<Float>(thumbSide * armR * 0.38, -0.028, 0.018),
                radii: SIMD3<Float>(armR * 0.24, 0.030, armR * 0.24),
                lonCount: 8, latCount: 3, color: arch.skin, params: skin,
                otherJoint: hand, otherWeight: 0.0
            )
            addEllipsoid(
                bone: hand, center: SIMD3<Float>(thumbSide * armR * 0.56, -0.056, 0.050),
                radii: SIMD3<Float>(armR * 0.19, 0.026, armR * 0.19),
                lonCount: 8, latCount: 3, color: arch.skin * 0.97, params: skin,
                otherJoint: hand, otherWeight: 0.0
            )
            addEllipsoid(
                bone: hand, center: SIMD3<Float>(thumbSide * armR * 0.64, -0.082, 0.070),
                radii: SIMD3<Float>(armR * 0.15, 0.020, armR * 0.15),
                lonCount: 8, latCount: 3, color: arch.skin * 0.95, params: skin,
                otherJoint: hand, otherWeight: 0.0
            )
        }

        // MARK: Legs
        // Upper leg (10/13), knee, lower leg (11/14), ankle and foot (12/15).
        for (upper, lower, foot) in [(10, 11, 12), (13, 14, 15)] {
            addTube(
                bone: upper, length: 0.45, radiusTop: legR * 1.22, radiusBottom: legR * 1.00,
                depthScale: 1.05, sides: 12, rings: 6, color: arch.bottom, params: cloth,
                otherJoint: 0, otherWeightTop: 0.28, otherWeightBottom: 0.0
            )
            // Knee joint.
            addEllipsoid(
                bone: lower, center: SIMD3<Float>(0, 0.0, 0.0),
                radii: SIMD3<Float>(legR * 1.02, legR * 1.02, legR * 1.04),
                lonCount: 10, latCount: 4, color: arch.bottom, params: cloth,
                otherJoint: upper, otherWeight: 0.45
            )
            addTube(
                bone: lower, length: 0.45, radiusTop: legR * 1.00, radiusBottom: legR * 0.72,
                depthScale: 1.0, sides: 12, rings: 6, color: arch.bottom, params: cloth,
                otherJoint: upper, otherWeightTop: 0.40, otherWeightBottom: 0.0
            )
            // Ankle.
            addEllipsoid(
                bone: foot, center: SIMD3<Float>(0, 0.010, 0.0),
                radii: SIMD3<Float>(legR * 0.70, 0.034, legR * 0.72),
                lonCount: 8, latCount: 3, color: arch.shoes, params: shoe,
                otherJoint: lower, otherWeight: 0.35
            )
            // M26 shoe: upper, toe cap, heel counter, tongue, laces and sole.
            addEllipsoid(
                bone: foot, center: SIMD3<Float>(0, -0.058, 0.080),
                radii: SIMD3<Float>(0.057, 0.050, 0.148),
                lonCount: 12, latCount: 6, color: arch.shoes, params: shoe,
                otherJoint: lower, otherWeight: 0.16
            )
            addEllipsoid(
                bone: foot, center: SIMD3<Float>(0, -0.050, 0.188),
                radii: SIMD3<Float>(0.052, 0.036, 0.060),
                lonCount: 10, latCount: 4, color: arch.shoes * 1.14, params: shoe,
                otherJoint: foot, otherWeight: 0.0
            )
            addEllipsoid(
                bone: foot, center: SIMD3<Float>(0, -0.044, -0.046),
                radii: SIMD3<Float>(0.050, 0.046, 0.044),
                lonCount: 10, latCount: 4, color: arch.shoes * 0.84, params: shoe,
                otherJoint: foot, otherWeight: 0.0
            )
            addEllipsoid(
                bone: foot, center: SIMD3<Float>(0, -0.006, 0.058),
                radii: SIMD3<Float>(0.030, 0.020, 0.060),
                lonCount: 8, latCount: 3, color: arch.shoes * 1.08, params: shoe,
                otherJoint: foot, otherWeight: 0.0
            )
            for laceZ in [Float(0.030), Float(0.070), Float(0.110)] {
                addEllipsoid(
                    bone: foot, center: SIMD3<Float>(0, -0.002, laceZ),
                    radii: SIMD3<Float>(0.032, 0.008, 0.010),
                    lonCount: 6, latCount: 2, color: arch.shoes * 0.48, params: shoe,
                    otherJoint: foot, otherWeight: 0.0
                )
            }
            addEllipsoid(
                bone: foot, center: SIMD3<Float>(0, -0.088, 0.085),
                radii: SIMD3<Float>(0.060, 0.020, 0.152),
                lonCount: 12, latCount: 3, color: arch.shoes * 0.52, params: shoe,
                otherJoint: foot, otherWeight: 0.0
            )
        }

        // MARK: Clothing construction
        // M26 clothing detail marker. M27: a fitted shirt collar wrapped
        // around the neck base, thin pocket and seam relief in the same cloth
        // tone, a flat placket seam, waist shaping and no lump buttons.
        addTube(
            bone: 1, length: 0.050, radiusTop: 0.070, radiusBottom: 0.086,
            depthScale: 0.86, sides: 16, rings: 3, color: arch.top * 0.90, params: cloth,
            otherJoint: 2, otherWeightTop: 0.35, otherWeightBottom: 0.0,
            yOffset: 0.468
        )
        // Folded collar points follow the neck and sit flat on the chest.
        for side in [Float(1.0), Float(-1.0)] {
            addEllipsoid(
                bone: 1, center: SIMD3<Float>(side * 0.046, 0.432, depth * 0.66),
                radii: SIMD3<Float>(0.032, 0.012, 0.006),
                lonCount: 8, latCount: 2, color: arch.top * 0.86, params: cloth
            )
            // Flat chest pocket (thin relief, same cloth tone).
            addEllipsoid(
                bone: 1, center: SIMD3<Float>(side * shoulderW * 0.44, 0.300, depth * 0.84),
                radii: SIMD3<Float>(0.028, 0.034, 0.0045),
                lonCount: 8, latCount: 3, color: arch.top * 0.93, params: cloth
            )
            // Hip pocket seam.
            addEllipsoid(
                bone: 0, center: SIMD3<Float>(side * hipW * 0.72, -0.020, depth * 0.56),
                radii: SIMD3<Float>(0.026, 0.036, 0.005),
                lonCount: 8, latCount: 3, color: seamBottom, params: cloth
            )
        }
        // Flat center placket seam from collar to belt line.
        addEllipsoid(
            bone: 1, center: SIMD3<Float>(0, 0.200, depth * 0.86),
            radii: SIMD3<Float>(0.008, 0.220, 0.005),
            lonCount: 6, latCount: 3, color: seamTop, params: cloth
        )
        // Belt line at the waist.
        addEllipsoid(
            bone: 1, center: SIMD3<Float>(0, -0.030, 0.0),
            radii: SIMD3<Float>(hipW * 0.96, 0.014, depth * 0.86),
            lonCount: 14, latCount: 2, color: seamTop * 0.94, params: cloth,
            otherJoint: 0, otherWeight: 0.20
        )
        // Subtle chest fold relief, very shallow so the torso stays clean.
        for (side, y) in [(Float(1.0), Float(0.280)), (Float(-1.0), Float(0.135))] {
            addEllipsoid(
                bone: 1, center: SIMD3<Float>(side * shoulderW * 0.40, y, depth * 0.80),
                radii: SIMD3<Float>(shoulderW * 0.26, 0.007, 0.005),
                lonCount: 8, latCount: 2, color: arch.top * 0.955, params: cloth
            )
        }
        // Back yoke seam.
        addEllipsoid(
            bone: 1, center: SIMD3<Float>(0, 0.330, -depth * 0.80),
            radii: SIMD3<Float>(shoulderW * 0.72, 0.010, 0.005),
            lonCount: 10, latCount: 2, color: seamTop, params: cloth
        )
        // Trouser cuffs.
        for joint in [11, 14] {
            addEllipsoid(
                bone: joint, center: SIMD3<Float>(0, -0.412, 0.0),
                radii: SIMD3<Float>(legR * 0.80, 0.014, legR * 0.80),
                lonCount: 10, latCount: 2, color: seamBottom, params: cloth
            )
        }
        // Trouser side seams.
        for (joint, side) in [(10, Float(1.0)), (10, Float(-1.0)), (13, Float(1.0)), (13, Float(-1.0))] {
            addEllipsoid(
                bone: joint, center: SIMD3<Float>(side * legR * 1.10, -0.220, 0.0),
                radii: SIMD3<Float>(0.008, 0.200, 0.012),
                lonCount: 6, latCount: 2, color: seamBottom, params: cloth
            )
        }

        if arch.hasSkirt {
            addTube(
                bone: 0, length: 0.34, radiusTop: hipW * 1.08, radiusBottom: hipW * 1.66,
                depthScale: 0.84, sides: 14, rings: 5, color: arch.bottom, params: cloth,
                yOffset: -0.06
            )
            // Skirt hem.
            addEllipsoid(
                bone: 0, center: SIMD3<Float>(0, -0.395, 0.0),
                radii: SIMD3<Float>(hipW * 1.66, 0.012, hipW * 1.66 * 0.84),
                lonCount: 14, latCount: 2, color: seamBottom, params: cloth
            )
        }
    }
}
