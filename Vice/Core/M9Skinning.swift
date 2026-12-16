import Foundation
import simd

// M9 skinned character meshes. Each archetype is one continuous body mesh
// with four joint influences per vertex. The mesh is stored in bind pose and
// deformed by the M5/M9 16-joint rig through a palette of skin matrices.

/// Matches `SkinnedVertex` in Shaders.metal (96 bytes, 16-byte aligned).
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
        joints: (Int, Int, Float, Float)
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
            weights: SIMD4<Float>(a, b, 0.0, 0.0)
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
        sides: Int = 8,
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
    /// longitude runs around the local Y axis.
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
        otherWeight: Float = 0.0
    ) {
        let safeLon = max(lonCount, 3)
        let safeLat = max(latCount, 2)
        let base = UInt32(vertices.count)
        let other = otherJoint ?? bone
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
                addVertex(
                    transformPoint(joint: bone, local: local),
                    normal: transformNormal(joint: bone, local: nLocal),
                    color: color,
                    params: params,
                    joints: (bone, other, 1.0 - otherWeight, otherWeight)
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

        // Hips / pelvis (joint 0), blended into the torso at the belt line.
        addEllipsoid(
            bone: 0, center: SIMD3<Float>(0, 0.015, 0), radii: SIMD3<Float>(hipW * 1.06, 0.135, depth * 0.92),
            latMin: -Float.pi * 0.5, latMax: Float.pi * 0.5, lonCount: 12, latCount: 5,
            color: arch.bottom, params: cloth, otherJoint: 1, otherWeight: 0.18
        )
        // Chest / torso (joint 1). Narrower waist, wider shoulders.
        addTube(
            bone: 1, length: 0.47, radiusTop: shoulderW * 1.12, radiusBottom: hipW * 0.96,
            depthScale: depth / max(shoulderW, 0.05) * 0.78, sides: 12, rings: 6,
            color: arch.top, params: cloth, otherJoint: 0, otherWeightTop: 0.38, otherWeightBottom: 0.0,
            yOffset: 0.015
        )
        // Shoulder caps smooth the sleeve into the torso.
        for (side, joint, parent) in [(Float(1.0), 4, 1), (Float(-1.0), 7, 1)] {
            addEllipsoid(
                bone: joint, center: SIMD3<Float>(0, 0.0, 0), radii: SIMD3<Float>(armR * 1.25, armR * 1.18, armR * 1.25),
                lonCount: 8, latCount: 4, color: arch.top, params: cloth,
                otherJoint: parent, otherWeight: 0.35
            )
            _ = side
        }
        // Neck and head.
        addTube(
            bone: 2, length: 0.105, radiusTop: 0.052 * hs, radiusBottom: 0.064 * hs,
            depthScale: 0.95, sides: 8, rings: 2, color: arch.skin, params: skin,
            otherJoint: 1, otherWeightTop: 0.35, otherWeightBottom: 0.0
        )
        addEllipsoid(
            bone: 3, center: SIMD3<Float>(0, 0.085, 0.004),
            radii: SIMD3<Float>(0.095 * hs, 0.122 * hs, 0.104 * hs),
            lonCount: 12, latCount: 7, color: arch.skin, params: skin,
            otherJoint: 2, otherWeight: 0.12
        )
        // Hair cap. Styles change the cap and add a bun, long back or cap.
        addEllipsoid(
            bone: 3, center: SIMD3<Float>(0, 0.115, -0.008),
            radii: SIMD3<Float>(0.102 * hs, 0.106 * hs, 0.108 * hs),
            latMin: 0.10, latMax: Float.pi * 0.5, lonCount: 12, latCount: 4,
            color: arch.hair, params: hair
        )
        switch arch.hairStyle {
        case 1:
            // Worker cap crown, short brim and a darker band.
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(0, 0.190, -0.004),
                radii: SIMD3<Float>(0.108 * hs, 0.050 * hs, 0.112 * hs),
                lonCount: 10, latCount: 4, color: arch.accent, params: cloth
            )
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(0, 0.112, 0.085), radii: SIMD3<Float>(0.105, 0.018, 0.075),
                lonCount: 8, latCount: 3, color: arch.accent, params: cloth
            )
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(0, 0.160, -0.002),
                radii: SIMD3<Float>(0.110 * hs, 0.012 * hs, 0.114 * hs),
                lonCount: 10, latCount: 2, color: arch.top * 0.62, params: cloth
            )
        case 2:
            // Tourist wide-brim sun hat above long hair.
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(0, 0.005, -0.080),
                radii: SIMD3<Float>(0.092 * hs, 0.145 * hs, 0.048 * hs),
                lonCount: 8, latCount: 4, color: arch.hair, params: hair
            )
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(0, 0.152, 0.0),
                radii: SIMD3<Float>(0.188 * hs, 0.018 * hs, 0.188 * hs),
                lonCount: 12, latCount: 3, color: arch.accent, params: cloth
            )
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(0, 0.208, 0.0),
                radii: SIMD3<Float>(0.094 * hs, 0.062 * hs, 0.094 * hs),
                lonCount: 10, latCount: 4, color: arch.accent, params: cloth
            )
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(0, 0.176, 0.0),
                radii: SIMD3<Float>(0.098 * hs, 0.013 * hs, 0.098 * hs),
                lonCount: 10, latCount: 2, color: arch.bottom * 0.70, params: cloth
            )
        case 4:
            // Athlete cap with a forward peak.
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(0, 0.178, -0.006),
                radii: SIMD3<Float>(0.104 * hs, 0.050 * hs, 0.108 * hs),
                lonCount: 10, latCount: 4, color: arch.top * 0.72, params: cloth
            )
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(0, 0.142, 0.102), radii: SIMD3<Float>(0.090, 0.015, 0.062),
                lonCount: 8, latCount: 3, color: arch.top * 0.72, params: cloth
            )
        case 3:
            // Bun.
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(0, 0.205, -0.052), radii: SIMD3<Float>(0.052, 0.050, 0.052),
                lonCount: 8, latCount: 4, color: arch.hair, params: hair
            )
        case 5:
            // Long grey hair and a low bun.
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(0, 0.02, -0.082),
                radii: SIMD3<Float>(0.090 * hs, 0.125 * hs, 0.050 * hs),
                lonCount: 8, latCount: 4, color: arch.hair, params: hair
            )
        case 6:
            // Police cap and gold badge.
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(0, 0.160, 0.0), radii: SIMD3<Float>(0.118, 0.048, 0.120),
                lonCount: 12, latCount: 3, color: arch.top, params: cloth
            )
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(0, 0.128, 0.105), radii: SIMD3<Float>(0.100, 0.016, 0.062),
                lonCount: 8, latCount: 3, color: SIMD3<Float>(0.03, 0.035, 0.05), params: cloth
            )
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(0, 0.170, 0.108), radii: SIMD3<Float>(0.024, 0.026, 0.012),
                lonCount: 6, latCount: 3, color: arch.accent, params: hair
            )
        default:
            break
        }

        // Arms: upper (4/7), lower (5/8), hand (6/9).
        addTube(
            bone: 4, length: 0.285, radiusTop: armR * 1.16, radiusBottom: armR * 1.0,
            sides: 8, rings: 4, color: arch.top, params: cloth,
            otherJoint: 1, otherWeightTop: 0.40, otherWeightBottom: 0.0
        )
        addTube(
            bone: 5, length: 0.255, radiusTop: armR * 1.0, radiusBottom: armR * 0.88,
            depthScale: 0.95, sides: 8, rings: 4, color: arch.skin, params: skin,
            otherJoint: 4, otherWeightTop: 0.45, otherWeightBottom: 0.0
        )
        addEllipsoid(
            bone: 6, center: SIMD3<Float>(0, -0.050, 0.0),
            radii: SIMD3<Float>(armR * 0.86, 0.062, armR * 0.64),
            lonCount: 8, latCount: 4, color: arch.skin, params: skin,
            otherJoint: 5, otherWeight: 0.22
        )
        addTube(
            bone: 7, length: 0.285, radiusTop: armR * 1.16, radiusBottom: armR * 1.0,
            sides: 8, rings: 4, color: arch.top, params: cloth,
            otherJoint: 1, otherWeightTop: 0.40, otherWeightBottom: 0.0
        )
        addTube(
            bone: 8, length: 0.255, radiusTop: armR * 1.0, radiusBottom: armR * 0.88,
            depthScale: 0.95, sides: 8, rings: 4, color: arch.skin, params: skin,
            otherJoint: 7, otherWeightTop: 0.45, otherWeightBottom: 0.0
        )
        addEllipsoid(
            bone: 9, center: SIMD3<Float>(0, -0.050, 0.0),
            radii: SIMD3<Float>(armR * 0.86, 0.062, armR * 0.64),
            lonCount: 8, latCount: 4, color: arch.skin, params: skin,
            otherJoint: 8, otherWeight: 0.22
        )

        // Legs: upper (10/13), lower (11/14), foot (12/15).
        addTube(
            bone: 10, length: 0.45, radiusTop: legR * 1.22, radiusBottom: legR * 1.02,
            depthScale: 1.05, sides: 10, rings: 5, color: arch.bottom, params: cloth,
            otherJoint: 0, otherWeightTop: 0.28, otherWeightBottom: 0.0
        )
        addTube(
            bone: 11, length: 0.45, radiusTop: legR * 1.0, radiusBottom: legR * 0.78,
            depthScale: 1.0, sides: 10, rings: 5, color: arch.bottom, params: cloth,
            otherJoint: 10, otherWeightTop: 0.40, otherWeightBottom: 0.0
        )
        addEllipsoid(
            bone: 12, center: SIMD3<Float>(0, -0.058, 0.080),
            radii: SIMD3<Float>(0.057, 0.050, 0.148),
            lonCount: 10, latCount: 5, color: arch.shoes, params: shoe,
            otherJoint: 11, otherWeight: 0.16
        )
        addTube(
            bone: 13, length: 0.45, radiusTop: legR * 1.22, radiusBottom: legR * 1.02,
            depthScale: 1.05, sides: 10, rings: 5, color: arch.bottom, params: cloth,
            otherJoint: 0, otherWeightTop: 0.28, otherWeightBottom: 0.0
        )
        addTube(
            bone: 14, length: 0.45, radiusTop: legR * 1.0, radiusBottom: legR * 0.78,
            depthScale: 1.0, sides: 10, rings: 5, color: arch.bottom, params: cloth,
            otherJoint: 13, otherWeightTop: 0.40, otherWeightBottom: 0.0
        )
        addEllipsoid(
            bone: 15, center: SIMD3<Float>(0, -0.058, 0.080),
            radii: SIMD3<Float>(0.057, 0.050, 0.148),
            lonCount: 10, latCount: 5, color: arch.shoes, params: shoe,
            otherJoint: 14, otherWeight: 0.16
        )

        // M14 cloth seams: collar, front placket, waist, sleeve cuffs and
        // trouser cuffs give the clothing readable construction lines.
        let seamTop = arch.top * 0.68
        let seamBottom = arch.bottom * 0.70
        let seamAccent = arch.accent * 0.82
        addEllipsoid(
            bone: 1, center: SIMD3<Float>(0, 0.452, 0.0),
            radii: SIMD3<Float>(shoulderW * 0.46, 0.024, depth * 0.60),
            lonCount: 12, latCount: 2, color: seamAccent, params: cloth,
            otherJoint: 2, otherWeight: 0.15
        )
        addEllipsoid(
            bone: 1, center: SIMD3<Float>(0, -0.150, depth * 0.60),
            radii: SIMD3<Float>(0.014, 0.250, 0.022),
            lonCount: 6, latCount: 3, color: seamAccent, params: cloth
        )
        addEllipsoid(
            bone: 1, center: SIMD3<Float>(0, -0.315, 0.0),
            radii: SIMD3<Float>(hipW * 0.98, 0.011, depth * 0.78),
            lonCount: 12, latCount: 2, color: seamTop, params: cloth
        )
        for joint in [5, 8] {
            addEllipsoid(
                bone: joint, center: SIMD3<Float>(0, -0.232, 0.0),
                radii: SIMD3<Float>(armR * 0.92, 0.012, armR * 0.90 * 0.95),
                lonCount: 8, latCount: 2, color: seamTop, params: cloth
            )
        }
        for joint in [11, 14] {
            addEllipsoid(
                bone: joint, center: SIMD3<Float>(0, -0.412, 0.0),
                radii: SIMD3<Float>(legR * 0.82, 0.013, legR * 0.82),
                lonCount: 10, latCount: 2, color: seamBottom, params: cloth
            )
        }

        if arch.hasSkirt {
            addTube(
                bone: 0, length: 0.34, radiusTop: hipW * 1.10, radiusBottom: hipW * 1.72,
                depthScale: 0.82, sides: 12, rings: 4, color: arch.bottom, params: cloth,
                yOffset: -0.06
            )
        }
    }
}
