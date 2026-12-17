import Foundation
import simd

// M9 skinned character meshes. Each archetype is one continuous body mesh
// with four joint influences per vertex. The mesh is stored in bind pose and
// deformed by the M5/M9 16-joint rig through a palette of skin matrices.
//
// M26: one shared builder for the iPhone app and the snapshot harness.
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
        let faceRect = M26MaterialRules.faceCellRect(style: faceCell)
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
        // Chest / torso (joint 1): spans from the belt line to the shoulders.
        // The rig puts the shoulder joints at torso y = 0.41 and the hips at
        // y = -0.055, so the torso runs 0.44 down to -0.06.
        addTube(
            bone: 1, length: 0.50, radiusTop: shoulderW * 1.02, radiusBottom: hipW * 0.92,
            depthScale: depth / max(shoulderW, 0.05) * 0.82, sides: 14, rings: 7,
            color: arch.top, params: cloth, otherJoint: 0, otherWeightTop: 0.0, otherWeightBottom: 0.30,
            yOffset: 0.44
        )
        // Upper chest cap rounds the shoulders into the collar.
        addEllipsoid(
            bone: 1, center: SIMD3<Float>(0, 0.405, 0.0),
            radii: SIMD3<Float>(shoulderW * 0.89, 0.070, depth * 0.75),
            lonCount: 14, latCount: 4, color: arch.top, params: cloth,
            otherJoint: 2, otherWeight: 0.10
        )
        // Shoulder caps smooth the sleeve into the torso.
        for joint in [4, 7] {
            addEllipsoid(
                bone: joint, center: SIMD3<Float>(0, 0.0, 0),
                radii: SIMD3<Float>(armR * 1.14, armR * 1.10, armR * 1.12),
                lonCount: 10, latCount: 5, color: arch.top, params: cloth,
                otherJoint: 1, otherWeight: 0.35
            )
        }

        // MARK: Neck and head
        // M25: the neck starts inside the torso (y = 0.435 in torso space)
        // and ends inside the head (y = -0.025 in head space), so there is
        // no gap between the collar and the jaw.
        addTube(
            bone: 2, length: 0.085, radiusTop: 0.050 * hs, radiusBottom: 0.062 * hs,
            depthScale: 0.95, sides: 10, rings: 3, color: arch.skin, params: skin,
            otherJoint: 3, otherWeightTop: 0.55, otherWeightBottom: 0.0,
            yOffset: 0.060
        )
        // Blend the neck base into the torso as well.
        addEllipsoid(
            bone: 2, center: SIMD3<Float>(0, -0.020, 0.0),
            radii: SIMD3<Float>(0.064 * hs, 0.030, 0.060 * hs),
            lonCount: 10, latCount: 3, color: arch.skin, params: skin,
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
        // M26 face structure: brow ridge, cheekbones, nose bridge, tip,
        // nostrils, lips and inner ears give the face real depth.
        addEllipsoid(
            bone: 3, center: SIMD3<Float>(0, 0.128, 0.090 * hs),
            radii: SIMD3<Float>(0.070 * hs, 0.012 * hs, 0.020 * hs),
            lonCount: 12, latCount: 3, color: arch.skin * 0.94, params: skin
        )
        for side in [Float(1.0), Float(-1.0)] {
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(side * 0.052 * hs, 0.070, 0.078 * hs),
                radii: SIMD3<Float>(0.034 * hs, 0.028 * hs, 0.030 * hs),
                lonCount: 8, latCount: 4, color: arch.skin * 1.03, params: skin
            )
        }
        addEllipsoid(
            bone: 3, center: SIMD3<Float>(0, 0.095, 0.100 * hs),
            radii: SIMD3<Float>(0.012 * hs, 0.036 * hs, 0.018 * hs),
            lonCount: 8, latCount: 4, color: arch.skin * 0.97, params: skin
        )
        addEllipsoid(
            bone: 3, center: SIMD3<Float>(0, 0.066, 0.112 * hs),
            radii: SIMD3<Float>(0.019 * hs, 0.016 * hs, 0.018 * hs),
            lonCount: 8, latCount: 4, color: arch.skin * 1.02, params: skin
        )
        for side in [Float(1.0), Float(-1.0)] {
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(side * 0.012 * hs, 0.058, 0.112 * hs),
                radii: SIMD3<Float>(0.007 * hs, 0.006 * hs, 0.006 * hs),
                lonCount: 6, latCount: 3, color: arch.skin * 0.45, params: skin
            )
        }
        let lipColor = SIMD3<Float>(0.58, 0.28, 0.25)
        addEllipsoid(
            bone: 3, center: SIMD3<Float>(0, 0.048, 0.100 * hs),
            radii: SIMD3<Float>(0.026 * hs, 0.006 * hs, 0.010 * hs),
            lonCount: 10, latCount: 3, color: lipColor, params: skin
        )
        addEllipsoid(
            bone: 3, center: SIMD3<Float>(0, 0.036, 0.100 * hs),
            radii: SIMD3<Float>(0.022 * hs, 0.007 * hs, 0.010 * hs),
            lonCount: 10, latCount: 3, color: lipColor * 1.12, params: skin
        )
        // Ears with a darker inner fold.
        for side in [Float(1.0), Float(-1.0)] {
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(side * 0.094 * hs, 0.082, 0.002),
                radii: SIMD3<Float>(0.016 * hs, 0.030 * hs, 0.020 * hs),
                lonCount: 8, latCount: 4, color: arch.skin * 0.94, params: skin
            )
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(side * 0.100 * hs, 0.082, 0.010),
                radii: SIMD3<Float>(0.008 * hs, 0.018 * hs, 0.010 * hs),
                lonCount: 6, latCount: 3, color: arch.skin * 0.72, params: skin
            )
        }
        // M26 hair: a layered volume with a hairline, sideburns and a quiff
        // instead of a smooth swim-cap shell.
        addEllipsoid(
            bone: 3, center: SIMD3<Float>(0, 0.112, -0.010),
            radii: SIMD3<Float>(0.101 * hs, 0.108 * hs, 0.108 * hs),
            latMin: 0.06, latMax: Float.pi * 0.5, lonCount: 16, latCount: 5,
            color: arch.hair, params: hair
        )
        addEllipsoid(
            bone: 3, center: SIMD3<Float>(0, 0.070, -0.070),
            radii: SIMD3<Float>(0.092 * hs, 0.090 * hs, 0.050 * hs),
            lonCount: 12, latCount: 5, color: arch.hair, params: hair
        )
        addEllipsoid(
            bone: 3, center: SIMD3<Float>(0, 0.176, 0.066 * hs),
            radii: SIMD3<Float>(0.078 * hs, 0.026 * hs, 0.040 * hs),
            lonCount: 12, latCount: 4, color: arch.hair, params: hair
        )
        addEllipsoid(
            bone: 3, center: SIMD3<Float>(0, 0.206, 0.026 * hs),
            radii: SIMD3<Float>(0.070 * hs, 0.040 * hs, 0.060 * hs),
            lonCount: 12, latCount: 4, color: arch.hair * 1.08, params: hair
        )
        for side in [Float(1.0), Float(-1.0)] {
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(side * 0.090 * hs, 0.108, 0.028 * hs),
                radii: SIMD3<Float>(0.012 * hs, 0.040 * hs, 0.022 * hs),
                lonCount: 8, latCount: 4, color: arch.hair, params: hair
            )
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(side * 0.088 * hs, 0.138, -0.016 * hs),
                radii: SIMD3<Float>(0.022 * hs, 0.050 * hs, 0.060 * hs),
                lonCount: 8, latCount: 4, color: arch.hair * 0.94, params: hair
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
        // Upper arm (4/7), elbow, forearm (5/8), wrist and hand (6/9).
        for (upper, lower, hand) in [(4, 5, 6), (7, 8, 9)] {
            addTube(
                bone: upper, length: 0.285, radiusTop: armR * 1.18, radiusBottom: armR * 0.98,
                sides: 10, rings: 5, color: arch.top, params: cloth,
                otherJoint: 1, otherWeightTop: 0.35, otherWeightBottom: 0.0
            )
            // Sleeve hem at mid upper arm.
            addEllipsoid(
                bone: upper, center: SIMD3<Float>(0, -0.150, 0.0),
                radii: SIMD3<Float>(armR * 1.06, 0.010, armR * 1.04),
                lonCount: 10, latCount: 2, color: seamTop, params: cloth
            )
            // Elbow joint fills the bend between upper and lower arm.
            addEllipsoid(
                bone: lower, center: SIMD3<Float>(0, 0.0, 0.0),
                radii: SIMD3<Float>(armR * 1.02, armR * 1.02, armR * 1.02),
                lonCount: 10, latCount: 4, color: arch.top, params: cloth,
                otherJoint: upper, otherWeight: 0.45
            )
            // M26 forearm: a slight taper from elbow to wrist and a muscle
            // swell near the elbow.
            addTube(
                bone: lower, length: 0.255, radiusTop: armR * 1.02, radiusBottom: armR * 0.72,
                depthScale: 0.95, sides: 10, rings: 5, color: arch.skin, params: skin,
                otherJoint: upper, otherWeightTop: 0.45, otherWeightBottom: 0.0
            )
            addEllipsoid(
                bone: lower, center: SIMD3<Float>(0, -0.070, 0.0),
                radii: SIMD3<Float>(armR * 0.98, 0.070, armR * 0.92),
                lonCount: 10, latCount: 4, color: arch.skin, params: skin,
                otherJoint: upper, otherWeight: 0.20
            )
            // Rolled sleeve cuff at the elbow.
            addEllipsoid(
                bone: lower, center: SIMD3<Float>(0, -0.030, 0.0),
                radii: SIMD3<Float>(armR * 1.02, 0.016, armR * 0.99),
                lonCount: 10, latCount: 2, color: arch.top * 0.88, params: cloth,
                otherJoint: upper, otherWeight: 0.30
            )
            // Wrist.
            addEllipsoid(
                bone: hand, center: SIMD3<Float>(0, 0.010, 0.0),
                radii: SIMD3<Float>(armR * 0.80, 0.024, armR * 0.72),
                lonCount: 8, latCount: 3, color: arch.skin, params: skin,
                otherJoint: lower, otherWeight: 0.35
            )
            // M26 hand: palm, knuckle ridge, a finger block with four finger
            // ridges and a thumb on the inner side. Never a sleeve stub.
            addEllipsoid(
                bone: hand, center: SIMD3<Float>(0, -0.050, 0.0),
                radii: SIMD3<Float>(armR * 0.84, 0.066, armR * 0.56),
                lonCount: 10, latCount: 5, color: arch.skin, params: skin,
                otherJoint: lower, otherWeight: 0.18
            )
            addEllipsoid(
                bone: hand, center: SIMD3<Float>(0, -0.092, 0.0),
                radii: SIMD3<Float>(armR * 0.76, 0.030, armR * 0.52),
                lonCount: 10, latCount: 4, color: arch.skin * 0.98, params: skin,
                otherJoint: hand, otherWeight: 0.0
            )
            addEllipsoid(
                bone: hand, center: SIMD3<Float>(0, -0.126, 0.0),
                radii: SIMD3<Float>(armR * 0.70, 0.044, armR * 0.48),
                lonCount: 10, latCount: 4, color: arch.skin, params: skin,
                otherJoint: hand, otherWeight: 0.0
            )
            for fingerZ in [Float(-0.030), Float(-0.010), Float(0.010), Float(0.030)] {
                addEllipsoid(
                    bone: hand, center: SIMD3<Float>(0, -0.150, fingerZ * armR * 1.2),
                    radii: SIMD3<Float>(armR * 0.15, 0.032, armR * 0.13),
                    lonCount: 6, latCount: 3, color: arch.skin * 0.96, params: skin,
                    otherJoint: hand, otherWeight: 0.0
                )
            }
            let thumbSide: Float = (hand == 6) ? -1.0 : 1.0
            addEllipsoid(
                bone: hand, center: SIMD3<Float>(thumbSide * armR * 0.62, -0.036, 0.018),
                radii: SIMD3<Float>(armR * 0.30, 0.034, armR * 0.30),
                lonCount: 8, latCount: 3, color: arch.skin, params: skin,
                otherJoint: hand, otherWeight: 0.0
            )
            addEllipsoid(
                bone: hand, center: SIMD3<Float>(thumbSide * armR * 0.74, -0.074, 0.024),
                radii: SIMD3<Float>(armR * 0.22, 0.030, armR * 0.22),
                lonCount: 8, latCount: 3, color: arch.skin * 0.96, params: skin,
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
        // M26 clothing detail: collar, lapel points, front placket, chest
        // pockets, waist belt, hip pockets, chest folds, back yoke and cuffs.
        addEllipsoid(
            bone: 1, center: SIMD3<Float>(0, 0.438, 0.0),
            radii: SIMD3<Float>(shoulderW * 0.44, 0.022, depth * 0.60),
            lonCount: 14, latCount: 2, color: arch.top * 0.88, params: cloth,
            otherJoint: 2, otherWeight: 0.15
        )
        for side in [Float(1.0), Float(-1.0)] {
            addEllipsoid(
                bone: 1, center: SIMD3<Float>(side * shoulderW * 0.22, 0.424, depth * 0.62),
                radii: SIMD3<Float>(0.032, 0.018, 0.012),
                lonCount: 8, latCount: 2, color: arch.top * 0.82, params: cloth
            )
            addEllipsoid(
                bone: 1, center: SIMD3<Float>(side * shoulderW * 0.42, 0.300, depth * 0.82),
                radii: SIMD3<Float>(0.030, 0.036, 0.010),
                lonCount: 8, latCount: 3, color: arch.top * 0.86, params: cloth
            )
            addEllipsoid(
                bone: 0, center: SIMD3<Float>(side * hipW * 0.72, -0.020, depth * 0.55),
                radii: SIMD3<Float>(0.030, 0.040, 0.012),
                lonCount: 8, latCount: 3, color: seamBottom, params: cloth
            )
        }
        // Waist shaping between chest and hips.
        addEllipsoid(
            bone: 1, center: SIMD3<Float>(0, 0.020, 0.0),
            radii: SIMD3<Float>(hipW * 0.86, 0.060, depth * 0.80),
            lonCount: 14, latCount: 4, color: arch.top * 0.94, params: cloth,
            otherJoint: 0, otherWeight: 0.25
        )
        addEllipsoid(
            bone: 1, center: SIMD3<Float>(0, 0.200, depth * 0.80),
            radii: SIMD3<Float>(0.010, 0.220, 0.014),
            lonCount: 6, latCount: 3, color: seamTop, params: cloth
        )
        addEllipsoid(
            bone: 1, center: SIMD3<Float>(0, -0.030, 0.0),
            radii: SIMD3<Float>(hipW * 0.96, 0.014, depth * 0.86),
            lonCount: 14, latCount: 2, color: seamTop * 0.94, params: cloth,
            otherJoint: 0, otherWeight: 0.20
        )
        // Chest folds: two soft diagonal ridges on the front.
        for (side, y, tilt) in [(Float(1.0), Float(0.285), Float(0.22)), (Float(-1.0), Float(0.130), Float(-0.20))] {
            addEllipsoid(
                bone: 1, center: SIMD3<Float>(side * shoulderW * 0.42, y, depth * 0.74),
                radii: SIMD3<Float>(shoulderW * 0.32, 0.010, 0.012),
                lonCount: 8, latCount: 2, color: arch.top * 0.94, params: cloth
            )
            _ = tilt
        }
        // Back yoke seam.
        addEllipsoid(
            bone: 1, center: SIMD3<Float>(0, 0.330, -depth * 0.78),
            radii: SIMD3<Float>(shoulderW * 0.72, 0.012, 0.016),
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
