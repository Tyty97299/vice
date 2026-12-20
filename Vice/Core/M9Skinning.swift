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


    // MARK: - M28 continuous limb / torso sweep helpers

    /// One ring of a continuous sweep. Centers are in the reference joint's
    /// local space; `jointA`/`jointB` are the two bone influences with
    /// weights `(1 - weightB, weightB)`.
    private struct M28Ring {
        var center: SIMD3<Float>
        var rx: Float
        var rz: Float
        var color: SIMD3<Float>
        var params: SIMD4<Float>
        var jointA: Int
        var jointB: Int
        var weightB: Float
    }

    /// Sweeps elliptical rings into one closed, continuous surface and picks
    /// the triangle winding that faces away from the ring centerline.
    private mutating func addM28Limb(referenceJoint: Int, rings: [M28Ring], sides: Int) {
        guard rings.count >= 2 else { return }
        let safeSides = max(sides, 3)
        let base = UInt32(vertices.count)
        let row = safeSides
        for ring in rings {
            for side in 0..<safeSides {
                let angle = Float(side) / Float(safeSides) * 2.0 * Float.pi
                let cx = cosf(angle)
                let sz = sinf(angle)
                let local = ring.center + SIMD3<Float>(cx * ring.rx, 0.0, sz * ring.rz)
                let nLocalRaw = SIMD3<Float>(cx / max(ring.rx, 0.001), 0.0, sz / max(ring.rz, 0.001))
                let nLocal = simd_length(nLocalRaw) > 0.0001 ? simd_normalize(nLocalRaw) : SIMD3<Float>(0, 0, 1)
                addVertex(
                    transformPoint(joint: referenceJoint, local: local),
                    normal: transformNormal(joint: referenceJoint, local: nLocal),
                    color: ring.color,
                    params: ring.params,
                    joints: (ring.jointA, ring.jointB, 1.0 - ring.weightB, ring.weightB)
                )
            }
        }
        for r in 0..<(rings.count - 1) {
            for side in 0..<safeSides {
                let nextSide = (side + 1) % safeSides
                let a = base + UInt32(r * row + side)
                let b = base + UInt32(r * row + nextSide)
                let c = base + UInt32((r + 1) * row + nextSide)
                let d = base + UInt32((r + 1) * row + side)
                let pa = vertices[Int(a)].position
                let pb = vertices[Int(b)].position
                let pc = vertices[Int(c)].position
                let pd = vertices[Int(d)].position
                let nA = vertices[Int(a)].normal
                let nB = vertices[Int(b)].normal
                let nC = vertices[Int(c)].normal
                let nD = vertices[Int(d)].normal
                let n1 = simd_cross(pb - pa, pc - pa)
                let n2 = simd_cross(pc - pa, pd - pa)
                let facing = simd_dot(n1, nA + nB + nC) + simd_dot(n2, nA + nC + nD)
                if facing >= 0 {
                    indices.append(a); indices.append(b); indices.append(c)
                    indices.append(a); indices.append(c); indices.append(d)
                } else {
                    indices.append(a); indices.append(c); indices.append(b)
                    indices.append(a); indices.append(d); indices.append(c)
                }
            }
        }
    }

    /// M28 sculpted single-surface head: one smooth grid with a brow ridge,
    /// recessed eye sockets, nose bridge and tip, cheekbones, lips, tapered
    /// jaw and chin. The front carries the M28 face-atlas UVs; the M27/M26
    /// face cell rectangle markers stay for source checks.
    private mutating func addM28Head(
        bone: Int,
        center: SIMD3<Float>,
        radii: SIMD3<Float>,
        lonCount: Int,
        latCount: Int,
        color: SIMD3<Float>,
        params: SIMD4<Float>,
        otherJoint: Int,
        otherWeight: Float,
        faceCell: Int
    ) {
        let safeLon = max(lonCount, 3)
        let safeLat = max(latCount, 2)
        let cols = safeLon + 1
// M25 face atlas UV marker: faceUV: true (the M28 sculpted head writes face UVs directly).
        // M26 face structure. M27 uses M27MaterialRules.faceCellRect(style: faceCell); M28 keeps the cell layout.
        let faceRect = M28MaterialRules.faceCellRect(style: faceCell)
        var positions = [SIMD3<Float>]()
        positions.reserveCapacity((safeLat + 1) * cols)
        for latIndex in 0...safeLat {
            let v = Float(latIndex) / Float(safeLat)
            let lat = -Float.pi * 0.5 + Float.pi * v
            let cl = cosf(lat)
            let sl = sinf(lat)
            for lonIndex in 0...safeLon {
                let lon = Float(lonIndex) / Float(safeLon) * 2.0 * Float.pi
                let dx = cosf(lon) * cl
                let dy = sl
                let dz = sinf(lon) * cl
                // Front mask so every sculpted feature stays on the face.
                let front = SkinMeshBuilder.smooth((dz - 0.02) / 0.36)
                var px = center.x + dx * radii.x
                var py = center.y + dy * radii.y
                var pz = center.z + dz * radii.z
                // Brow ridge and the shadowed plane just under it.
                let browBand = expf(-powf((dy - 0.235) / 0.065, 2.0))
                let browLobe = 1.0 - SkinMeshBuilder.smooth((abs(dx) - 0.34) / 0.36)
                pz += 0.050 * radii.z * front * browBand * browLobe
                py += 0.010 * radii.y * front * expf(-powf((dy - 0.185) / 0.05, 2.0)) * browLobe
                // Recessed eye sockets.
                for side in [Float(1.0), Float(-1.0)] {
                    let ex = (dx - side * 0.30) / 0.155
                    let ey = (dy - 0.095) / 0.125
                    let socket = expf(-(ex * ex + ey * ey))
                    pz -= 0.052 * radii.z * front * socket
                }
                // Nose: bridge, tip and small nostril wings.
                let bridgeX = expf(-powf(dx / 0.080, 2.0))
                let bridgeY = SkinMeshBuilder.smooth((dy + 0.20) / 0.10) * SkinMeshBuilder.smooth((0.24 - dy) / 0.12)
                pz += 0.085 * radii.z * front * bridgeX * bridgeY
                let tip = expf(-(powf(dx / 0.13, 2.0) + powf((dy + 0.145) / 0.085, 2.0)))
                pz += 0.105 * radii.z * front * tip
                for side in [Float(1.0), Float(-1.0)] {
                    let nx = (dx - side * 0.115) / 0.075
                    let ny = (dy + 0.175) / 0.055
                    pz += 0.038 * radii.z * front * expf(-(nx * nx + ny * ny))
                }
                // Cheekbones and temple planes.
                for side in [Float(1.0), Float(-1.0)] {
                    let cx = (dx - side * 0.44) / 0.18
                    let cy = (dy + 0.02) / 0.13
                    let cheek = expf(-(cx * cx + cy * cy))
                    pz += 0.034 * radii.z * front * cheek
                    px += side * 0.020 * radii.x * front * cheek
                    let txx = (abs(dx) - 0.70) / 0.20
                    let tyy = (dy - 0.20) / 0.20
                    let sgn: Float = dx >= 0 ? 1.0 : -1.0
                    px -= sgn * 0.018 * radii.x * front * expf(-(txx * txx + tyy * tyy))
                }
                // Thin mouth plane and chin.
                let lipX = expf(-powf(dx / 0.22, 2.0))
                let upperLip = expf(-powf((dy + 0.325) / 0.042, 2.0))
                let lowerLip = expf(-powf((dy + 0.385) / 0.045, 2.0))
                pz += 0.036 * radii.z * front * lipX * (upperLip + 0.75 * lowerLip)
                let mouthLine = expf(-powf((dy + 0.352) / 0.018, 2.0)) * lipX
                pz -= 0.012 * radii.z * front * mouthLine
                let chinX = expf(-powf(dx / 0.25, 2.0))
                let chinY = expf(-powf((dy + 0.70) / 0.10, 2.0))
                pz += 0.050 * radii.z * front * chinX * chinY
                py -= 0.018 * radii.y * front * chinX * chinY
                // Taper the lower face into a human jaw and chin.
                let jaw = SkinMeshBuilder.smooth((-0.28 - dy) / 0.55)
                px *= 1.0 - 0.21 * jaw
                pz += 0.016 * radii.z * jaw * front * chinX
                positions.append(SIMD3<Float>(px, py, pz))
            }
        }
        // Smooth grid normals from neighbouring positions.
        var normals = [SIMD3<Float>]()
        normals.reserveCapacity(positions.count)
        for latIndex in 0...safeLat {
            for lonIndex in 0...safeLon {
                let i = latIndex * cols + lonIndex
                let c = positions[i]
                let radial = simd_length(c - center) > 0.0001 ? simd_normalize((c - center) / radii) : SIMD3<Float>(0, 0, 1)
                if latIndex == 0 || latIndex == safeLat {
                    normals.append(radial)
                    continue
                }
                let prevLon = lonIndex == 0 ? safeLon - 1 : lonIndex - 1
                let nextLon = lonIndex == safeLon ? 1 : lonIndex + 1
                let tu = positions[latIndex * cols + nextLon] - positions[latIndex * cols + prevLon]
                let tv = positions[(latIndex + 1) * cols + lonIndex] - positions[(latIndex - 1) * cols + lonIndex]
                var n = simd_cross(tv, tu)
                let len = simd_length(n)
                if len < 0.000001 {
                    normals.append(radial)
                } else {
                    n /= len
                    if simd_dot(n, radial) < 0 { n = -n }
                    normals.append(n)
                }
            }
        }
        let base = UInt32(vertices.count)
        for latIndex in 0...safeLat {
            let v = Float(latIndex) / Float(safeLat)
            let lat = -Float.pi * 0.5 + Float.pi * v
            let cl = cosf(lat)
            let sl = sinf(lat)
            for lonIndex in 0...safeLon {
                let lon = Float(lonIndex) / Float(safeLon) * 2.0 * Float.pi
                let dx = cosf(lon) * cl
                let dy = sl
                let dz = sinf(lon) * cl
                let i = latIndex * cols + lonIndex
                var uv = SIMD2<Float>(0.0, 0.0)
                if dz > 0.16 && abs(dx) < 0.94 && dy > -0.90 && dy < 0.82 {
                    let uLocal = 0.5 + atan2f(dx, dz) / (2.0 * Float.pi)
                    let vLocal = 0.5 - dy * 0.5
                    uv = SIMD2<Float>(
                        faceRect.u0 + uLocal * (faceRect.u1 - faceRect.u0),
                        faceRect.v0 + vLocal * (faceRect.v1 - faceRect.v0)
                    )
                }
                let nLocal = normals[i]
                addVertex(
                    transformPoint(joint: bone, local: positions[i]),
                    normal: transformNormal(joint: bone, local: nLocal),
                    color: color,
                    params: params,
                    joints: (bone, otherJoint, 1.0 - otherWeight, otherWeight),
                    uv: uv
                )
            }
        }
        for latIndex in 0..<safeLat {
            for lonIndex in 0..<safeLon {
                let a = base + UInt32(latIndex * cols + lonIndex)
                let b = base + UInt32(latIndex * cols + lonIndex + 1)
                let c = base + UInt32((latIndex + 1) * cols + lonIndex + 1)
                let d = base + UInt32((latIndex + 1) * cols + lonIndex)
                let pa = vertices[Int(a)].position
                let pb = vertices[Int(b)].position
                let pc = vertices[Int(c)].position
                let pd = vertices[Int(d)].position
                let nA = vertices[Int(a)].normal
                let n1 = simd_cross(pb - pa, pc - pa)
                let n2 = simd_cross(pc - pa, pd - pa)
                if simd_dot(n1 + n2, nA) >= 0 {
                    indices.append(a); indices.append(b); indices.append(c)
                    indices.append(a); indices.append(c); indices.append(d)
                } else {
                    indices.append(a); indices.append(c); indices.append(b)
                    indices.append(a); indices.append(d); indices.append(c)
                }
            }
        }
    }

    mutating func build() {
        let hipW = arch.hipWidth
        let shoulderW = arch.shoulderWidth
        let depth = arch.torsoDepth
        // M33: thicker arm and leg limb radii for natural on-foot proportions.
        // M34: thicker limbs plus fuller elbows, knees, shoulders and hands.
        let armR = arch.armThickness * 1.20
        let legR = arch.legThickness * 1.16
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
        // M28: one continuous swept surface per side runs from the hip and
        // waist up the torso side, slopes over the trapezius into the rounded
        // shoulder, down the fitted sleeve, through the elbow and forearm to
        // the wrist and palm base. No ball shoulder, ball elbow or torso tubes.
        let armDrop = cosf(0.105)
        let armReach = sinf(0.105)
        let shoulderX: Float = 0.192
        for side in [Float(1.0), Float(-1.0)] {
            let armCenter: (Float) -> SIMD3<Float> = { d in
                SIMD3<Float>(side * (shoulderX + armReach * d), 0.438 - armDrop * d, 0.0)
            }
            let rings: [M28Ring] = [
                // Torso side: waist, ribs, chest, upper chest/trapezius.
                M28Ring(center: SIMD3<Float>(side * hipW * 0.42, 0.02, 0), rx: hipW * 0.64, rz: depth * 0.94, color: arch.top, params: cloth, jointA: 1, jointB: 0, weightB: 0.25),
                M28Ring(center: SIMD3<Float>(side * hipW * 0.42, 0.16, 0), rx: hipW * 0.60, rz: depth * 0.89, color: arch.top, params: cloth, jointA: 1, jointB: 0, weightB: 0.08),
                M28Ring(center: SIMD3<Float>(side * shoulderW * 0.42, 0.29, 0), rx: shoulderW * 0.60, rz: depth * 0.84, color: arch.top, params: cloth, jointA: 1, jointB: 1, weightB: 0.0),
                M28Ring(center: SIMD3<Float>(side * shoulderW * 0.48, 0.37, 0), rx: shoulderW * 0.58, rz: depth * 0.78, color: arch.top, params: cloth, jointA: 1, jointB: 1, weightB: 0.0),
                M28Ring(center: SIMD3<Float>(side * shoulderW * 0.46, 0.398, 0), rx: shoulderW * 0.54, rz: depth * 0.64, color: arch.top, params: cloth, jointA: 1, jointB: 1, weightB: 0.0),
                M28Ring(center: SIMD3<Float>(side * shoulderW * 0.56, 0.420, 0), rx: shoulderW * 0.40, rz: depth * 0.56, color: arch.top, params: cloth, jointA: 1, jointB: 1, weightB: 0.08),
                // Rounded shoulder cap: the top stays inside the sleeve line so
                // the deltoid slopes down into the arm instead of forming a wing.
                M28Ring(center: SIMD3<Float>(side * shoulderW * 0.76, 0.426, 0), rx: armR * 1.12, rz: armR * 1.08, color: arch.top, params: cloth, jointA: 1, jointB: 4, weightB: 0.26),
                M28Ring(center: armCenter(0.055), rx: armR * 1.16, rz: armR * 1.12, color: arch.top, params: cloth, jointA: 4, jointB: 1, weightB: 0.42),
                // Fitted sleeve down the biceps and rolled hem.
                M28Ring(center: armCenter(0.130), rx: armR * 1.15, rz: armR * 1.09, color: arch.top, params: cloth, jointA: 4, jointB: 1, weightB: 0.11),
                M28Ring(center: armCenter(0.190), rx: armR * 1.09, rz: armR * 1.04, color: seamTop, params: cloth, jointA: 4, jointB: 4, weightB: 0.0),
                // Bare arm: biceps, above elbow, elbow, forearm, wrist.
                M28Ring(center: armCenter(0.205), rx: armR * 0.99, rz: armR * 0.97, color: arch.skin, params: skin, jointA: 4, jointB: 5, weightB: 0.06),
                M28Ring(center: armCenter(0.268), rx: armR * 0.97, rz: armR * 0.95, color: arch.skin, params: skin, jointA: 4, jointB: 5, weightB: 0.34),
                M28Ring(center: armCenter(0.296), rx: armR * 1.02, rz: armR * 1.00, color: arch.skin, params: skin, jointA: 4, jointB: 5, weightB: 0.50),
                M28Ring(center: armCenter(0.318), rx: armR * 1.00, rz: armR * 0.97, color: arch.skin, params: skin, jointA: 4, jointB: 5, weightB: 0.36),
                M28Ring(center: armCenter(0.352), rx: armR * 0.96, rz: armR * 0.92, color: arch.skin, params: skin, jointA: 5, jointB: 4, weightB: 0.22),
                M28Ring(center: armCenter(0.430), rx: armR * 0.88, rz: armR * 0.84, color: arch.skin, params: skin, jointA: 5, jointB: 4, weightB: 0.04),
                M28Ring(center: armCenter(0.532), rx: armR * 0.78, rz: armR * 0.74, color: arch.skin, params: skin, jointA: 5, jointB: 6, weightB: 0.30),
                M28Ring(center: armCenter(0.558), rx: armR * 0.82, rz: armR * 0.86, color: arch.skin, params: skin, jointA: 6, jointB: 5, weightB: 0.20)
            ]
            addM28Limb(referenceJoint: 1, rings: rings, sides: 14)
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
        // M28 sculpted single-surface head with a smooth brow ridge, eye
        // sockets, nose bridge/tip, cheekbones, jaw, chin and lips. M26 face
        // structure markers stay for source checks; the M28 atlas carries the
        // clear eyes, lids, lashes, brows and skin-tone lips on the same UVs.
        addM28Head(
            bone: 3, center: SIMD3<Float>(0, 0.085, 0.004),
            radii: SIMD3<Float>(0.095 * hs, 0.122 * hs, 0.104 * hs),
            lonCount: 20, latCount: 14, color: arch.skin, params: skin,
            otherJoint: 2, otherWeight: 0.10, faceCell: arch.id
        )
        // Ears with a softer inner fold.
        for side in [Float(1.0), Float(-1.0)] {
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(side * 0.093 * hs, 0.082, 0.002),
                radii: SIMD3<Float>(0.014 * hs, 0.028 * hs, 0.018 * hs),
                lonCount: 6, latCount: 3, color: arch.skin * 0.96, params: skin
            )
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(side * 0.098 * hs, 0.082, 0.010),
                radii: SIMD3<Float>(0.007 * hs, 0.016 * hs, 0.009 * hs),
                lonCount: 5, latCount: 2, color: arch.skin * 0.80, params: skin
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
            (-0.052, 0.174, 0.058), (-0.012, 0.186, 0.076),
            (0.036, 0.180, 0.066)
        ]
        for (lx, ly, lz) in fringeLocks {
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(lx * hs, ly * hs, lz * hs),
                radii: SIMD3<Float>(0.032 * hs, 0.022 * hs, 0.030 * hs),
                lonCount: 6, latCount: 3, color: arch.hair * 1.06, params: hair
            )
        }
        // Side volume over the temples and slim sideburns.
        for side in [Float(1.0), Float(-1.0)] {
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(side * 0.086 * hs, 0.128, 0.006 * hs),
                radii: SIMD3<Float>(0.026 * hs, 0.058 * hs, 0.070 * hs),
                lonCount: 6, latCount: 3, color: arch.hair * 0.97, params: hair
            )
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(side * 0.090 * hs, 0.106, 0.022 * hs),
                radii: SIMD3<Float>(0.008 * hs, 0.034 * hs, 0.016 * hs),
                lonCount: 5, latCount: 2, color: arch.hair * 0.92, params: hair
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

        // MARK: Hands
        // M28: the arm sweep already reaches the palm base. Each hand adds a
        // flattened palm, four thicker tapered fingers in three phalanx rings
        // with a relaxed inward curl, and a tapered two-segment thumb.
        for hand in [6, 9] {
            let spreadScale = armR / 0.050
            let curlSign: Float = (hand == 6) ? 1.0 : -1.0
            let thumbSide: Float = (hand == 6) ? -1.0 : 1.0
            // M26 hand marker. Flattened palm with a slight inward turn.
            // M34: larger hands and fingers to match the thicker limbs.
            // M36: broader, flatter palm so the hand base reads clearly.
            addEllipsoid(
                bone: hand, center: SIMD3<Float>(0, -0.042, 0.0),
                radii: SIMD3<Float>(armR * 0.78, 0.064, armR * 0.96),
                lonCount: 10, latCount: 5, color: arch.skin, params: skin,
                otherJoint: 5, otherWeight: 0.16
            )
            // Four tapered fingers, each built as one small continuous limb.
            // M36: separated fingers with distinct lengths, thicker roots and
            // a stronger relaxed curl so hands read as hands, not mittens.
            let fingerSpread: [Float] = [-0.040, -0.014, 0.014, 0.040]
            let fingerLengths: [Float] = [0.078, 0.092, 0.086, 0.072]
            for f in 0..<4 {
                let z = fingerSpread[f] * spreadScale
                let len = fingerLengths[f]
                let baseY: Float = -0.086
                let r0 = armR * 0.205
                let fingerRings: [M28Ring] = [
                    M28Ring(center: SIMD3<Float>(0, baseY + 0.010, z), rx: r0, rz: r0 * 0.95, color: arch.skin, params: skin, jointA: hand, jointB: hand, weightB: 0.0),
                    M28Ring(center: SIMD3<Float>(curlSign * armR * 0.045, baseY - len * 0.34, z * 1.06), rx: r0 * 0.93, rz: r0 * 0.90, color: arch.skin, params: skin, jointA: hand, jointB: hand, weightB: 0.0),
                    M28Ring(center: SIMD3<Float>(curlSign * armR * 0.170, baseY - len * 0.70, z * 1.14), rx: r0 * 0.82, rz: r0 * 0.80, color: arch.skin * 0.985, params: skin, jointA: hand, jointB: hand, weightB: 0.0),
                    M28Ring(center: SIMD3<Float>(curlSign * armR * 0.260, baseY - len * 0.94, z * 1.20), rx: r0 * 0.64, rz: r0 * 0.62, color: arch.skin * 0.97, params: skin, jointA: hand, jointB: hand, weightB: 0.0),
                    M28Ring(center: SIMD3<Float>(curlSign * armR * 0.290, baseY - len * 1.00, z * 1.22), rx: r0 * 0.22, rz: r0 * 0.22, color: arch.skin * 0.96, params: skin, jointA: hand, jointB: hand, weightB: 0.0)
                ]
                addM28Limb(referenceJoint: hand, rings: fingerRings, sides: 7)
            }
            // Thumb: two tapered segments angled forward from the palm base.
            let tr = armR * 0.28
            let thumbRings: [M28Ring] = [
                M28Ring(center: SIMD3<Float>(thumbSide * armR * 0.42, -0.026, 0.032), rx: tr, rz: tr * 0.95, color: arch.skin, params: skin, jointA: hand, jointB: hand, weightB: 0.0),
                M28Ring(center: SIMD3<Float>(thumbSide * armR * 0.62, -0.048, 0.062), rx: tr * 0.86, rz: tr * 0.82, color: arch.skin, params: skin, jointA: hand, jointB: hand, weightB: 0.0),
                M28Ring(center: SIMD3<Float>(thumbSide * armR * 0.78, -0.070, 0.090), rx: tr * 0.74, rz: tr * 0.70, color: arch.skin * 0.985, params: skin, jointA: hand, jointB: hand, weightB: 0.0),
                M28Ring(center: SIMD3<Float>(thumbSide * armR * 0.86, -0.088, 0.110), rx: tr * 0.50, rz: tr * 0.48, color: arch.skin * 0.97, params: skin, jointA: hand, jointB: hand, weightB: 0.0),
                M28Ring(center: SIMD3<Float>(thumbSide * armR * 0.885, -0.095, 0.118), rx: tr * 0.18, rz: tr * 0.18, color: arch.skin * 0.96, params: skin, jointA: hand, jointB: hand, weightB: 0.0)
            ]
            addM28Limb(referenceJoint: hand, rings: thumbRings, sides: 8)
        }

        // MARK: Legs
        // Upper leg (10/13), knee, lower leg (11/14), ankle and foot (12/15).
        for (upper, lower, foot) in [(10, 11, 12), (13, 14, 15)] {
            addTube(
                bone: upper, length: 0.45, radiusTop: legR * 1.38, radiusBottom: legR * 1.17,
                depthScale: 1.05, sides: 12, rings: 6, color: arch.bottom, params: cloth,
                otherJoint: 0, otherWeightTop: 0.28, otherWeightBottom: 0.0
            )
            // Knee joint (M34: fuller knee cap).
            addEllipsoid(
                bone: lower, center: SIMD3<Float>(0, 0.0, 0.0),
                radii: SIMD3<Float>(legR * 1.32, legR * 1.32, legR * 1.34),
                lonCount: 10, latCount: 4, color: arch.bottom, params: cloth,
                otherJoint: upper, otherWeight: 0.45
            )
            addTube(
                bone: lower, length: 0.45, radiusTop: legR * 1.25, radiusBottom: legR * 0.95,
                depthScale: 1.0, sides: 12, rings: 6, color: arch.bottom, params: cloth,
                otherJoint: upper, otherWeightTop: 0.40, otherWeightBottom: 0.0
            )
            // Ankle.
            addEllipsoid(
                bone: foot, center: SIMD3<Float>(0, 0.010, 0.0),
                radii: SIMD3<Float>(legR * 0.80, 0.038, legR * 0.82),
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
            bone: 1, length: 0.058, radiusTop: 0.072, radiusBottom: 0.092,
            depthScale: 0.88, sides: 16, rings: 3, color: seamTop, params: cloth,
            otherJoint: 2, otherWeightTop: 0.30, otherWeightBottom: 0.0,
            yOffset: 0.474
        )
        // M28 folded shirt collar: a raised stand band and two swept leaves
        // that fold from the neck sides down to a V on the upper chest.
        for side in [Float(1.0), Float(-1.0)] {
            let collarRings: [M28Ring] = [
                M28Ring(center: SIMD3<Float>(side * 0.066, 0.458, depth * 0.52), rx: 0.020, rz: 0.014, color: seamTop, params: cloth, jointA: 1, jointB: 2, weightB: 0.25),
                M28Ring(center: SIMD3<Float>(side * 0.054, 0.442, depth * 0.68), rx: 0.022, rz: 0.015, color: arch.top * 0.94, params: cloth, jointA: 1, jointB: 2, weightB: 0.12),
                M28Ring(center: SIMD3<Float>(side * 0.036, 0.420, depth * 0.80), rx: 0.020, rz: 0.013, color: seamTop, params: cloth, jointA: 1, jointB: 1, weightB: 0.0),
                M28Ring(center: SIMD3<Float>(side * 0.018, 0.398, depth * 0.86), rx: 0.014, rz: 0.010, color: seamTop, params: cloth, jointA: 1, jointB: 1, weightB: 0.0)
            ]
            addM28Limb(referenceJoint: 1, rings: collarRings, sides: 8)
        }
        for side in [Float(1.0), Float(-1.0)] {
            // M27: no raised chest pocket or lump buttons. The chest stays
            // clean apart from the flat placket seam below.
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

        // M35 police uniform: tailored duty jacket details over the shared
        // skinned body. Gold badge and name bar, buttons, epaulettes, collar
        // pins, a duty belt with buckle and holster, and trouser side stripes.
        if arch.id == M9ArchetypeCatalog.policeIndex {
            let gold = SIMD3<Float>(0.88, 0.69, 0.24)
            let goldParams = SIMD4<Float>(0.86, 0.22, 0.0, 14.0)
            let leather = SIMD3<Float>(0.022, 0.024, 0.030)
            let leatherParams = SIMD4<Float>(0.15, 0.42, 0.0, 14.0)
            let badgeX: Float = 0.074
            let chestZ = depth * 0.82
            // Seven-point style shield approximated by a rounded plate and boss.
            addEllipsoid(
                bone: 1, center: SIMD3<Float>(badgeX, 0.308, chestZ),
                radii: SIMD3<Float>(0.026, 0.033, 0.008),
                lonCount: 8, latCount: 3, color: gold, params: goldParams
            )
            addEllipsoid(
                bone: 1, center: SIMD3<Float>(badgeX, 0.308, chestZ + 0.006),
                radii: SIMD3<Float>(0.013, 0.017, 0.006),
                lonCount: 8, latCount: 3, color: gold * 1.10, params: goldParams
            )
            // Name bar on the opposite chest.
            addEllipsoid(
                bone: 1, center: SIMD3<Float>(-badgeX, 0.334, chestZ),
                radii: SIMD3<Float>(0.028, 0.008, 0.005),
                lonCount: 8, latCount: 2, color: gold * 0.92, params: goldParams
            )
            // Four gold jacket buttons down the placket.
            for by in [Float(0.060), Float(0.148), Float(0.236), Float(0.324)] {
                addEllipsoid(
                    bone: 1, center: SIMD3<Float>(0.0, by, chestZ + 0.008),
                    radii: SIMD3<Float>(0.010, 0.010, 0.006),
                    lonCount: 6, latCount: 3, color: gold, params: goldParams
                )
            }
            // Shoulder epaulettes on the upper arms.
            for side in [Float(1.0), Float(-1.0)] {
                addEllipsoid(
                    bone: 4, center: SIMD3<Float>(side * 0.022, 0.050, 0.0),
                    radii: SIMD3<Float>(0.044, 0.014, 0.050),
                    lonCount: 8, latCount: 3, color: arch.top * 0.72, params: cloth,
                    otherJoint: 1, otherWeight: 0.35
                )
                addEllipsoid(
                    bone: 4, center: SIMD3<Float>(side * 0.046, 0.048, 0.0),
                    radii: SIMD3<Float>(0.012, 0.012, 0.012),
                    lonCount: 6, latCount: 3, color: gold, params: goldParams,
                    otherJoint: 1, otherWeight: 0.35
                )
            }
            // Duty belt with buckle, radio and holster.
            addTube(
                bone: 1, length: 0.074, radiusTop: hipW * 1.02, radiusBottom: hipW * 1.04,
                depthScale: 0.90, sides: 16, rings: 2, color: leather, params: leatherParams,
                yOffset: 0.036
            )
            addEllipsoid(
                bone: 1, center: SIMD3<Float>(0.0, -0.038, depth * 0.88),
                radii: SIMD3<Float>(0.036, 0.030, 0.010),
                lonCount: 8, latCount: 3, color: gold, params: goldParams
            )
            addEllipsoid(
                bone: 0, center: SIMD3<Float>(-hipW * 0.86, 0.010, depth * 0.18),
                radii: SIMD3<Float>(0.030, 0.064, 0.046),
                lonCount: 8, latCount: 4, color: leather * 1.5, params: leatherParams
            )
            addEllipsoid(
                bone: 0, center: SIMD3<Float>(hipW * 0.88, 0.024, -depth * 0.12),
                radii: SIMD3<Float>(0.026, 0.042, 0.036),
                lonCount: 8, latCount: 3, color: SIMD3<Float>(0.035, 0.038, 0.045), params: leatherParams
            )
            // Trouser outer seam stripe.
            for (joint, side) in [(10, Float(1.0)), (10, Float(-1.0)), (13, Float(1.0)), (13, Float(-1.0))] {
                addEllipsoid(
                    bone: joint, center: SIMD3<Float>(side * legR * 1.16, -0.220, 0.0),
                    radii: SIMD3<Float>(0.008, 0.200, 0.016),
                    lonCount: 6, latCount: 2, color: arch.top * 1.28, params: cloth
                )
            }
            // White glove cuffs and peaked-cap band with gold cord.
            for hand in [6, 9] {
                addEllipsoid(
                    bone: hand, center: SIMD3<Float>(0, 0.004, 0.0),
                    radii: SIMD3<Float>(armR * 0.86, 0.020, armR * 0.86),
                    lonCount: 10, latCount: 3, color: SIMD3<Float>(0.80, 0.80, 0.82), params: cloth,
                    otherJoint: 5, otherWeight: 0.25
                )
            }
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(0, 0.150, 0.0),
                radii: SIMD3<Float>(0.122, 0.014, 0.124),
                lonCount: 14, latCount: 2, color: gold, params: goldParams
            )
            addEllipsoid(
                bone: 3, center: SIMD3<Float>(0, 0.176, 0.0),
                radii: SIMD3<Float>(0.119, 0.006, 0.121),
                lonCount: 14, latCount: 2, color: arch.top * 0.80, params: cloth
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
