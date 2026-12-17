import Foundation
import simd

/// Matches the `MeshVertex` layout in Shaders.metal (80 bytes, 16-byte aligned).
/// M15 adds atlas UVs; the 16-byte tail padding of the old 64-byte layout is
/// reused for SIMD2<Float> uv, so every existing call site stays source-safe.
struct MeshVertex {
    var position: SIMD3<Float>
    var normal: SIMD3<Float>
    var color: SIMD3<Float>
    /// x = metallic, y = roughness, z = emissive strength,
    /// w = material flag (0 normal, 1 wet street, 2 water, 20 atlas).
    var params: SIMD4<Float>
    var uv: SIMD2<Float>

    init(
        position: SIMD3<Float>,
        normal: SIMD3<Float>,
        color: SIMD3<Float>,
        params: SIMD4<Float>,
        uv: SIMD2<Float> = SIMD2<Float>(repeating: 0)
    ) {
        self.position = position
        self.normal = normal
        self.color = color
        self.params = params
        self.uv = uv
    }
}

struct MeshData {
    let vertices: [MeshVertex]
    let indices: [UInt32]
}

/// Original, code-generated M2 scene: an art-deco street block at night with
/// five neon-signed buildings, a wet asphalt road with lane markings, palms,
/// street lamps, and an ocean strip at the end of the street. Everything is
/// generated here so the repo stays free of third-party art.
enum ProceduralMesh {
    static let buildingCount = 5
    static let signCount = 5
    static let palmCount = 8
    static let lampCount = 14

    static func nightDriveScene() -> MeshData {
        var builder = MeshBuilder()
        builder.buildNightDriveStreet()
        return builder.build()
    }
}

struct MeshBuilder {
    private var vertices: [MeshVertex] = []
    private var indices: [UInt32] = []

    init() {}

    mutating func build() -> MeshData {
        MeshData(vertices: vertices, indices: indices)
    }

    // MARK: - Primitives

    mutating func addQuad(
        _ p0: SIMD3<Float>,
        _ p1: SIMD3<Float>,
        _ p2: SIMD3<Float>,
        _ p3: SIMD3<Float>,
        normal: SIMD3<Float>,
        color: SIMD3<Float>,
        params: SIMD4<Float>
    ) {
        let base = UInt32(vertices.count)
        vertices.append(MeshVertex(position: p0, normal: normal, color: color, params: params))
        vertices.append(MeshVertex(position: p1, normal: normal, color: color, params: params))
        vertices.append(MeshVertex(position: p2, normal: normal, color: color, params: params))
        vertices.append(MeshVertex(position: p3, normal: normal, color: color, params: params))
        indices.append(base)
        indices.append(base + 1)
        indices.append(base + 2)
        indices.append(base)
        indices.append(base + 2)
        indices.append(base + 3)
    }

    /// M15 atlas-textured quad. Vertices map p0..p3 to uv0..uv3 in order;
    /// callers pass the atlas cell rect for a 2:1 PNG with no stretching.
    mutating func addAtlasQuad(
        _ p0: SIMD3<Float>,
        _ p1: SIMD3<Float>,
        _ p2: SIMD3<Float>,
        _ p3: SIMD3<Float>,
        normal: SIMD3<Float>,
        color: SIMD3<Float>,
        params: SIMD4<Float>,
        uv0: SIMD2<Float>,
        uv1: SIMD2<Float>,
        uv2: SIMD2<Float>,
        uv3: SIMD2<Float>
    ) {
        let base = UInt32(vertices.count)
        vertices.append(MeshVertex(position: p0, normal: normal, color: color, params: params, uv: uv0))
        vertices.append(MeshVertex(position: p1, normal: normal, color: color, params: params, uv: uv1))
        vertices.append(MeshVertex(position: p2, normal: normal, color: color, params: params, uv: uv2))
        vertices.append(MeshVertex(position: p3, normal: normal, color: color, params: params, uv: uv3))
        indices.append(base)
        indices.append(base + 1)
        indices.append(base + 2)
        indices.append(base)
        indices.append(base + 2)
        indices.append(base + 3)
    }

    /// M25 clean sign quad: one atlas cell, clamped UVs, facing `yaw`.
    mutating func addM25SignQuad(
        center: SIMD3<Float>,
        width: Float,
        height: Float,
        yaw: Float,
        cell: Int,
        emissive: Float,
        tint: SIMD3<Float> = SIMD3<Float>(1.0, 1.0, 1.0),
        vInset: Float = 0.0
    ) {
        let rect = M25MaterialRules.signCellRect(cell)
        let inset = min(max(vInset, 0.0), 0.46)
        let v0 = rect.v0 + (rect.v1 - rect.v0) * inset
        let v1 = rect.v1 - (rect.v1 - rect.v0) * inset
        let normal = SIMD3<Float>(sinf(yaw), 0.0, cosf(yaw))
        let right = SIMD3<Float>(cosf(yaw), 0.0, -sinf(yaw))
        let up = SIMD3<Float>(0.0, 1.0, 0.0)
        let hw = width * 0.5
        let hh = height * 0.5
        let p0 = center - right * hw - up * hh
        let p1 = center + right * hw - up * hh
        let p2 = center + right * hw + up * hh
        let p3 = center - right * hw + up * hh
        let params = SIMD4<Float>(0.02, 0.58, emissive, M26MaterialRules.signFlag)
        addAtlasQuad(
            p0, p1, p2, p3,
            normal: normal, color: tint, params: params,
            uv0: SIMD2<Float>(rect.u0, v1), uv1: SIMD2<Float>(rect.u1, v1),
            uv2: SIMD2<Float>(rect.u1, v0), uv3: SIMD2<Float>(rect.u0, v0)
        )
    }

    /// M25 soft radial light pool: one quad, UV 0..1, flag 25. The fragment
    /// shader applies the radial falloff and discards it in daylight.
    mutating func addM25PoolQuad(
        center: SIMD3<Float>,
        radius: Float,
        color: SIMD3<Float>,
        strength: Float
    ) {
        let r = max(radius, 0.2)
        let y = center.y
        let p0 = SIMD3<Float>(center.x - r, y, center.z - r)
        let p1 = SIMD3<Float>(center.x + r, y, center.z - r)
        let p2 = SIMD3<Float>(center.x + r, y, center.z + r)
        let p3 = SIMD3<Float>(center.x - r, y, center.z + r)
        let params = SIMD4<Float>(0.0, 0.90, strength, M26MaterialRules.poolFlag)
        addAtlasQuad(
            p0, p1, p2, p3,
            normal: SIMD3<Float>(0.0, 1.0, 0.0), color: color, params: params,
            uv0: SIMD2<Float>(0.0, 1.0), uv1: SIMD2<Float>(1.0, 1.0),
            uv2: SIMD2<Float>(1.0, 0.0), uv3: SIMD2<Float>(0.0, 0.0)
        )
    }

    mutating func addBox(
        center: SIMD3<Float>,
        size: SIMD3<Float>,
        color: SIMD3<Float>,
        params: SIMD4<Float>
    ) {
        let hx = max(size.x, 0.001) * 0.5
        let hy = max(size.y, 0.001) * 0.5
        let hz = max(size.z, 0.001) * 0.5
        let cx = center.x
        let cy = center.y
        let cz = center.z

        // +X
        addQuad(
            SIMD3<Float>(cx + hx, cy - hy, cz - hz),
            SIMD3<Float>(cx + hx, cy - hy, cz + hz),
            SIMD3<Float>(cx + hx, cy + hy, cz + hz),
            SIMD3<Float>(cx + hx, cy + hy, cz - hz),
            normal: SIMD3<Float>(1.0, 0.0, 0.0), color: color, params: params
        )
        // -X
        addQuad(
            SIMD3<Float>(cx - hx, cy - hy, cz + hz),
            SIMD3<Float>(cx - hx, cy - hy, cz - hz),
            SIMD3<Float>(cx - hx, cy + hy, cz - hz),
            SIMD3<Float>(cx - hx, cy + hy, cz + hz),
            normal: SIMD3<Float>(-1.0, 0.0, 0.0), color: color, params: params
        )
        // +Y
        addQuad(
            SIMD3<Float>(cx - hx, cy + hy, cz - hz),
            SIMD3<Float>(cx + hx, cy + hy, cz - hz),
            SIMD3<Float>(cx + hx, cy + hy, cz + hz),
            SIMD3<Float>(cx - hx, cy + hy, cz + hz),
            normal: SIMD3<Float>(0.0, 1.0, 0.0), color: color, params: params
        )
        // -Y
        addQuad(
            SIMD3<Float>(cx - hx, cy - hy, cz + hz),
            SIMD3<Float>(cx + hx, cy - hy, cz + hz),
            SIMD3<Float>(cx + hx, cy - hy, cz - hz),
            SIMD3<Float>(cx - hx, cy - hy, cz - hz),
            normal: SIMD3<Float>(0.0, -1.0, 0.0), color: color, params: params
        )
        // +Z
        addQuad(
            SIMD3<Float>(cx + hx, cy - hy, cz + hz),
            SIMD3<Float>(cx - hx, cy - hy, cz + hz),
            SIMD3<Float>(cx - hx, cy + hy, cz + hz),
            SIMD3<Float>(cx + hx, cy + hy, cz + hz),
            normal: SIMD3<Float>(0.0, 0.0, 1.0), color: color, params: params
        )
        // -Z
        addQuad(
            SIMD3<Float>(cx - hx, cy - hy, cz - hz),
            SIMD3<Float>(cx + hx, cy - hy, cz - hz),
            SIMD3<Float>(cx + hx, cy + hy, cz - hz),
            SIMD3<Float>(cx - hx, cy + hy, cz - hz),
            normal: SIMD3<Float>(0.0, 0.0, -1.0), color: color, params: params
        )
    }

    /// Horizontal quad on the ground. zNear must be greater than zFar.
    mutating func addFlatQuad(
        x0: Float,
        x1: Float,
        zNear: Float,
        zFar: Float,
        y: Float,
        color: SIMD3<Float>,
        params: SIMD4<Float>
    ) {
        addQuad(
            SIMD3<Float>(x0, y, zNear),
            SIMD3<Float>(x1, y, zNear),
            SIMD3<Float>(x1, y, zFar),
            SIMD3<Float>(x0, y, zFar),
            normal: SIMD3<Float>(0.0, 1.0, 0.0),
            color: color,
            params: params
        )
    }

    mutating func addPrism(
        sides: Int,
        radiusBottom: Float,
        radiusTop: Float,
        yBottom: Float,
        yTop: Float,
        color: SIMD3<Float>,
        params: SIMD4<Float>,
        originX: Float = 0.0,
        originZ: Float = 0.0
    ) {
        let sideCount = max(3, sides)
        let step = (2.0 * Float.pi) / Float(sideCount)
        let halfStep = step * 0.5

        for side in 0..<sideCount {
            let a0 = Float(side) * step - halfStep
            let a1 = a0 + step

            let b0 = SIMD3<Float>(originX + cosf(a0) * radiusBottom, yBottom, originZ + sinf(a0) * radiusBottom)
            let b1 = SIMD3<Float>(originX + cosf(a1) * radiusBottom, yBottom, originZ + sinf(a1) * radiusBottom)
            let t1 = SIMD3<Float>(originX + cosf(a1) * radiusTop, yTop, originZ + sinf(a1) * radiusTop)
            let t0 = SIMD3<Float>(originX + cosf(a0) * radiusTop, yTop, originZ + sinf(a0) * radiusTop)

            var normal = simd_cross(t0 - b0, b1 - b0)
            let normalLength = simd_length(normal)
            normal = normalLength > 0.00001 ? normal / normalLength : SIMD3<Float>(0.0, 1.0, 0.0)
            addQuad(b0, b1, t1, t0, normal: normal, color: color, params: params)
        }

        addCap(
            sides: sideCount, radius: radiusTop, y: yTop, normalY: 1.0, centerX: originX, centerZ: originZ,
            color: color, params: params, halfStep: halfStep, step: step
        )
        addCap(
            sides: sideCount, radius: radiusBottom, y: yBottom, normalY: -1.0, centerX: originX, centerZ: originZ,
            color: color, params: params, halfStep: halfStep, step: step
        )
    }

    /// Tapered cylinder segment between two arbitrary centres, used for the
    /// curved palm trunks.
    mutating func addTrunkSegment(
        bottom: SIMD3<Float>,
        top: SIMD3<Float>,
        radiusBottom: Float,
        radiusTop: Float,
        sides: Int,
        color: SIMD3<Float>,
        params: SIMD4<Float>
    ) {
        let sideCount = max(3, sides)
        let step = (2.0 * Float.pi) / Float(sideCount)
        let halfStep = step * 0.5
        for side in 0..<sideCount {
            let a0 = Float(side) * step - halfStep
            let a1 = a0 + step
            let b0 = bottom + SIMD3<Float>(cosf(a0) * radiusBottom, 0.0, sinf(a0) * radiusBottom)
            let b1 = bottom + SIMD3<Float>(cosf(a1) * radiusBottom, 0.0, sinf(a1) * radiusBottom)
            let t1 = top + SIMD3<Float>(cosf(a1) * radiusTop, 0.0, sinf(a1) * radiusTop)
            let t0 = top + SIMD3<Float>(cosf(a0) * radiusTop, 0.0, sinf(a0) * radiusTop)
            var normal = simd_cross(t0 - b0, b1 - b0)
            let normalLength = simd_length(normal)
            normal = normalLength > 0.00001 ? normal / normalLength : SIMD3<Float>(0.0, 1.0, 0.0)
            addQuad(b0, b1, t1, t0, normal: normal, color: color, params: params)
        }
    }

    private mutating func addCap(
        sides: Int,
        radius: Float,
        y: Float,
        normalY: Float,
        centerX: Float,
        centerZ: Float,
        color: SIMD3<Float>,
        params: SIMD4<Float>,
        halfStep: Float,
        step: Float
    ) {
        let normal = SIMD3<Float>(0.0, normalY, 0.0)
        let center = UInt32(vertices.count)
        vertices.append(
            MeshVertex(
                position: SIMD3<Float>(centerX, y, centerZ),
                normal: normal, color: color, params: params
            )
        )

        let ringStart = UInt32(vertices.count)
        for side in 0..<sides {
            let angle = Float(side) * step - halfStep
            let point = SIMD3<Float>(
                centerX + cosf(angle) * radius,
                y,
                centerZ + sinf(angle) * radius
            )
            vertices.append(MeshVertex(position: point, normal: normal, color: color, params: params))
        }

        for side in 0..<sides {
            let current = ringStart + UInt32(side)
            let next = ringStart + UInt32((side + 1) % sides)
            indices.append(center)
            if normalY > 0.0 {
                indices.append(next)
                indices.append(current)
            } else {
                indices.append(current)
                indices.append(next)
            }
        }
    }

    // MARK: - Night Drive street scene

    mutating func buildNightDriveStreet() {
        // Land slab under the block, stopping at the ocean edge.
        addFlatQuad(
            x0: -160.0, x1: 160.0, zNear: 55.0, zFar: -64.0, y: -0.03,
            color: SIMD3<Float>(0.045, 0.047, 0.055),
            params: SIMD4<Float>(0.05, 0.72, 0.0, 0.0)
        )

        // Ocean strip at the end of the street. Material flag 2 = animated water.
        addFlatQuad(
            x0: -170.0, x1: 170.0, zNear: -64.0, zFar: -260.0, y: -0.06,
            color: SIMD3<Float>(0.010, 0.040, 0.070),
            params: SIMD4<Float>(0.0, 0.10, 0.0, 2.0)
        )
        // Low art-deco sea wall at the promenade edge.
        addBox(
            center: SIMD3<Float>(0.0, 0.165, -64.7),
            size: SIMD3<Float>(46.0, 0.33, 0.55),
            color: SIMD3<Float>(0.78, 0.74, 0.66),
            params: SIMD4<Float>(0.08, 0.45, 0.0, 0.0)
        )

        // Wet asphalt road: material flag 1 = wet street, puddles and ripples.
        addFlatQuad(
            x0: -7.5, x1: 7.5, zNear: 52.0, zFar: -64.0, y: 0.0,
            color: SIMD3<Float>(0.050, 0.052, 0.060),
            params: SIMD4<Float>(0.0, 0.55, 0.0, 1.0)
        )

        // Sidewalks on both sides (top at y = 0.12).
        let sidewalkColor = SIMD3<Float>(0.25, 0.23, 0.235)
        let sidewalkParams = SIMD4<Float>(0.04, 0.62, 0.0, 0.0)
        for side in [Float(-1.0), Float(1.0)] {
            addBox(
                center: SIMD3<Float>(side * 8.9, 0.06, -6.0),
                size: SIMD3<Float>(2.8, 0.12, 116.0),
                color: sidewalkColor, params: sidewalkParams
            )
        }

        // Center lane markings: dashed warm yellow.
        let laneColor = SIMD3<Float>(0.95, 0.72, 0.20)
        let laneParams = SIMD4<Float>(0.0, 0.45, 0.03, 0.0)
        var dashZ: Float = 46.0
        while dashZ > -60.0 {
            addFlatQuad(
                x0: -0.10, x1: 0.10, zNear: dashZ, zFar: dashZ - 2.4, y: 0.012,
                color: laneColor, params: laneParams
            )
            dashZ -= 5.6
        }
        // Edge lines.
        let edgeColor = SIMD3<Float>(0.72, 0.72, 0.68)
        let edgeParams = SIMD4<Float>(0.0, 0.50, 0.01, 0.0)
        for side in [Float(-1.0), Float(1.0)] {
            let centerX = side * 6.73
            addFlatQuad(
                x0: centerX - 0.07, x1: centerX + 0.07, zNear: 50.0, zFar: -64.0, y: 0.010,
                color: edgeColor, params: edgeParams
            )
        }

        // Five art-deco buildings lining the street, facades at x = +/-10.3.
        // Left side (facade faces +x).
        addArtDecoBuilding(
            side: -1.0, facadeX: -10.3, centerZ: 22.0, lengthZ: 12.0, height: 16.0,
            wall: SIMD3<Float>(0.90, 0.34, 0.30), trim: SIMD3<Float>(0.95, 0.89, 0.78),
            neon: SIMD3<Float>(0.05, 0.90, 1.00),
            signText: "CORAL", signNeon: SIMD3<Float>(0.05, 0.95, 1.00), seed: 1.3
        )
        addArtDecoBuilding(
            side: -1.0, facadeX: -10.3, centerZ: 6.0, lengthZ: 12.0, height: 21.0,
            wall: SIMD3<Float>(0.55, 0.42, 0.80), trim: SIMD3<Float>(0.95, 0.90, 0.82),
            neon: SIMD3<Float>(1.00, 0.12, 0.55),
            signText: "LUNA", signNeon: SIMD3<Float>(1.00, 0.18, 0.62), seed: 2.7
        )
        addArtDecoBuilding(
            side: -1.0, facadeX: -10.3, centerZ: -11.0, lengthZ: 13.0, height: 15.0,
            wall: SIMD3<Float>(0.28, 0.66, 0.58), trim: SIMD3<Float>(0.95, 0.91, 0.80),
            neon: SIMD3<Float>(1.00, 0.55, 0.12),
            signText: "PALMS", signNeon: SIMD3<Float>(1.00, 0.62, 0.18), seed: 4.1
        )
        // Right side (facade faces -x).
        addArtDecoBuilding(
            side: 1.0, facadeX: 10.3, centerZ: 23.0, lengthZ: 12.0, height: 19.0,
            wall: SIMD3<Float>(0.92, 0.64, 0.48), trim: SIMD3<Float>(0.96, 0.92, 0.83),
            neon: SIMD3<Float>(0.05, 0.95, 0.78),
            signText: "TIDE", signNeon: SIMD3<Float>(0.08, 0.98, 0.82), seed: 5.6
        )
        addArtDecoBuilding(
            side: 1.0, facadeX: 10.3, centerZ: 6.0, lengthZ: 13.0, height: 24.0,
            wall: SIMD3<Float>(0.24, 0.34, 0.62), trim: SIMD3<Float>(0.94, 0.88, 0.80),
            neon: SIMD3<Float>(1.00, 0.10, 0.45),
            signText: "VICE", signNeon: SIMD3<Float>(1.00, 0.16, 0.52), seed: 7.2
        )

        // Palms along both sidewalks (on top of the sidewalk at y = 0.12).
        let palmData: [(Float, Float, Float, Float)] = [
            (-8.9, 30.0, 6.2, 0.35), (-8.9, 14.0, 5.6, 1.10), (-8.9, -2.0, 7.0, 2.05), (-8.9, -22.0, 6.4, 2.85),
            (8.9, 30.0, 6.0, 3.60), (8.9, 15.0, 7.2, 4.25), (8.9, -6.0, 5.8, 5.10), (8.9, -26.0, 6.6, 5.90)
        ]
        for palm in palmData {
            addPalm(
                base: SIMD3<Float>(palm.0, 0.12, palm.1),
                height: palm.2, seed: palm.3
            )
        }

        // Street lamps on the curb line, warm HDR lanterns.
        for z in stride(from: Float(30.0), through: Float(-54.0), by: -14.0) {
            addLamp(base: SIMD3<Float>(-7.9, 0.12, z), height: 4.2)
            addLamp(base: SIMD3<Float>(7.9, 0.12, z), height: 4.2)
        }
    }

    // MARK: - Art-deco building with neon sign

    mutating func addArtDecoBuilding(
        side: Float,
        facadeX: Float,
        centerZ: Float,
        lengthZ: Float,
        height: Float,
        wall: SIMD3<Float>,
        trim: SIMD3<Float>,
        neon: SIMD3<Float>,
        signText: String,
        signNeon: SIMD3<Float>,
        seed: Float
    ) {
        let baseY: Float = 0.12
        let depthX: Float = 9.0
        let centerX = facadeX + side * depthX * 0.5
        let mainHeight = height * 0.82
        let upperHeight = height * 0.14
        let crownHeight = height * 0.06
        let spireHeight = height * 0.055

        let wallParams = SIMD4<Float>(0.08, 0.52, 0.0, 0.0)
        let trimParams = SIMD4<Float>(0.12, 0.38, 0.0, 0.0)
        let neonParams = SIMD4<Float>(0.0, 0.28, 8.5, 0.0)
        let signNeonParams = SIMD4<Float>(0.0, 0.24, 10.0, 0.0)
        let borderParams = SIMD4<Float>(0.0, 0.26, 7.0, 0.0)
        let darkGlass = SIMD3<Float>(0.015, 0.032, 0.055)
        let darkGlassParams = SIMD4<Float>(0.90, 0.06, 0.0, 0.0)
        let litGlass = SIMD3<Float>(1.00, 0.72, 0.42)
        let litGlassParams = SIMD4<Float>(0.0, 0.26, 0.55, 0.0)

        // Main block.
        addBox(
            center: SIMD3<Float>(centerX, baseY + mainHeight * 0.5, centerZ),
            size: SIMD3<Float>(depthX, mainHeight, lengthZ),
            color: wall, params: wallParams
        )
        // Plinth, mid band, and roof cornice in the trim colour.
        addBox(
            center: SIMD3<Float>(centerX - side * 0.12, baseY + 0.45, centerZ),
            size: SIMD3<Float>(depthX + 0.24, 0.90, lengthZ + 0.45),
            color: trim, params: trimParams
        )
        addBox(
            center: SIMD3<Float>(centerX - side * 0.05, baseY + mainHeight * 0.52, centerZ),
            size: SIMD3<Float>(depthX + 0.10, 0.26, lengthZ + 0.30),
            color: trim, params: trimParams
        )
        addBox(
            center: SIMD3<Float>(centerX, baseY + mainHeight, centerZ),
            size: SIMD3<Float>(depthX + 0.35, 0.32, lengthZ + 0.55),
            color: trim, params: trimParams
        )
        // M25: stone belt replaces the purple wraparound neon strip.
        addBox(
            center: SIMD3<Float>(centerX - side * 0.02, baseY + mainHeight * 0.84, centerZ),
            size: SIMD3<Float>(depthX + 0.16, 0.24, lengthZ + 0.20),
            color: trim, params: trimParams
        )

        // Setback upper tier with a glowing band, then a stepped crown.
        let upperX = centerX + side * 0.9
        let upperBase = baseY + mainHeight
        addBox(
            center: SIMD3<Float>(upperX, upperBase + upperHeight * 0.5, centerZ),
            size: SIMD3<Float>(depthX * 0.68, upperHeight, lengthZ * 0.62),
            color: wall, params: wallParams
        )
        addBox(
            center: SIMD3<Float>(upperX, upperBase + upperHeight - 0.14, centerZ),
            size: SIMD3<Float>(depthX * 0.72, 0.22, lengthZ * 0.66 + 0.12),
            color: trim, params: trimParams
        )
        let crownBase = upperBase + upperHeight
        addBox(
            center: SIMD3<Float>(upperX, crownBase + crownHeight * 0.5, centerZ),
            size: SIMD3<Float>(depthX * 0.42, crownHeight, lengthZ * 0.40),
            color: trim, params: trimParams
        )
        let spireBase = crownBase + crownHeight
        addBox(
            center: SIMD3<Float>(upperX, spireBase + spireHeight * 0.5, centerZ),
            size: SIMD3<Float>(0.30, spireHeight, 0.30),
            color: trim, params: SIMD4<Float>(0.75, 0.22, 0.0, 0.0)
        )

        // Vertical fins on the street facade.
        let fins = max(5, Int(lengthZ / 1.6) + 1)
        let finSpan = lengthZ - 1.1
        for index in 0..<fins {
            let fraction = Float(index) / Float(fins - 1) - 0.5
            let z = centerZ + fraction * finSpan
            addBox(
                center: SIMD3<Float>(facadeX - side * 0.10, baseY + mainHeight * 0.5, z),
                size: SIMD3<Float>(0.24, mainHeight, 0.26),
                color: trim, params: trimParams
            )
        }

        // Window strips between the fins, deterministic lit pattern.
        let gaps = max(1, fins - 1)
        let gapWidth = finSpan / Float(gaps)
        let rows = max(1, Int((mainHeight - 7.0) / 2.6))
        let rowStep = min(2.6, (mainHeight - 7.0) / Float(rows))
        for gap in 0..<gaps {
            let zFraction = (Float(gap) + 0.5) / Float(gaps) - 0.5
            let z = centerZ + zFraction * finSpan
            for row in 0..<rows {
                let y = baseY + 5.15 + Float(row) * rowStep + 0.55
                let lit = WetStreetMath.hash21(Float(gap) + seed, Float(row) + seed * 1.7) > 0.42
                addBox(
                    center: SIMD3<Float>(facadeX - side * 0.04, y, z),
                    size: SIMD3<Float>(0.10, 1.05, max(0.42, gapWidth * 0.62)),
                    color: lit ? litGlass : darkGlass,
                    params: lit ? litGlassParams : darkGlassParams
                )
            }
        }

        // Ground-floor awning with a neon edge.
        addBox(
            center: SIMD3<Float>(facadeX - side * 0.55, baseY + 3.10, centerZ),
            size: SIMD3<Float>(1.10, 0.16, lengthZ * 0.80),
            color: trim, params: trimParams
        )
        addBox(
            center: SIMD3<Float>(facadeX - side * 1.05, baseY + 3.00, centerZ),
            size: SIMD3<Float>(0.10, 0.10, lengthZ * 0.80),
            color: trim, params: trimParams
        )

        addNeonSign(
            side: side,
            facadeX: facadeX,
            centerZ: centerZ,
            yCenter: baseY + mainHeight - 1.75,
            text: signText,
            color: signNeon,
            cellParams: signNeonParams,
            borderParams: borderParams
        )
    }

    mutating func addNeonSign(
        side: Float,
        facadeX: Float,
        centerZ: Float,
        yCenter: Float,
        text: String,
        color: SIMD3<Float>,
        cellParams: SIMD4<Float>,
        borderParams: SIMD4<Float>
    ) {
        let columns = ProceduralText.columnCount(for: text)
        guard columns > 0 else { return }
        let cell: Float = 0.34
        let textWidth = Float(columns) * cell
        let textHeight = Float(ProceduralText.glyphHeight) * cell
        let panelWidth = textWidth + 0.55
        let panelHeight = textHeight + 0.50

        // Dark backing panel just off the facade.
        let panelX = facadeX - side * 0.22
        addBox(
            center: SIMD3<Float>(panelX, yCenter, centerZ),
            size: SIMD3<Float>(0.14, panelHeight, panelWidth),
            color: SIMD3<Float>(0.025, 0.028, 0.045),
            params: SIMD4<Float>(0.25, 0.35, 0.0, 0.0)
        )

        // Neon border frame.
        let frameX = facadeX - side * 0.31
        let halfW = textWidth * 0.5 + 0.17
        let halfH = textHeight * 0.5 + 0.17
        for sign in [Float(-1.0), Float(1.0)] {
            addBox(
                center: SIMD3<Float>(frameX, yCenter + sign * halfH, centerZ),
                size: SIMD3<Float>(0.10, 0.08, textWidth + 0.34),
                color: color, params: borderParams
            )
            addBox(
                center: SIMD3<Float>(frameX, yCenter, centerZ + sign * halfW),
                size: SIMD3<Float>(0.10, textHeight + 0.34, 0.08),
                color: color, params: borderParams
            )
        }

        // Procedural text cells.
        let letterX = facadeX - side * 0.36
        let cells = ProceduralText.litCells(for: text)
        for litCell in cells {
            let columnOffset = Float(litCell.column) - Float(columns - 1) * 0.5
            let z = centerZ + side * columnOffset * cell
            let rowOffset = Float(ProceduralText.glyphHeight - 1) * 0.5 - Float(litCell.row)
            let y = yCenter + rowOffset * cell
            addBox(
                center: SIMD3<Float>(letterX, y, z),
                size: SIMD3<Float>(0.12, cell * 0.72, cell * 0.72),
                color: color, params: cellParams
            )
        }
    }

    // MARK: - Palms, lamps

    mutating func addPalm(base: SIMD3<Float>, height: Float, seed: Float) {
        let trunkColor = SIMD3<Float>(0.25, 0.165, 0.11)
        let trunkDark = SIMD3<Float>(0.16, 0.10, 0.068)
        let trunkParams = SIMD4<Float>(0.0, 0.88, 0.0, 0.0)
        let up = SIMD3<Float>(0.0, 1.0, 0.0)

        // M24: curved trunk made of seven tapered segments with raised ring
        // scars and M22 bark atlas panels over the full height. No striped
        // alternating trunk colours.
        // M26: curved tapered trunk with a thicker base, nine ringed
        // segments, a fuller crown, more arching fronds, denser solid-green
        // leaflets and a skirt of dead brown fronds under the crown.
        let segments = 9
        var previous = base
        var previousRadius: Float = 0.36
        var crown = base + SIMD3<Float>(0.0, height, 0.0)
        let barkRect = M22AssetCatalog.cellRect(0)
        let barkParams = MeshBuilder.m22Params(metallic: 0.0, roughness: 0.86, emissive: 0.0)
        // Base flare: roots widen into the ground.
        addYLoft([
            YLoftSection(y: base.y - 0.02, cx: base.x, cz: base.z, rx: 0.58, rz: 0.58, exponent: 0.92),
            YLoftSection(y: base.y + 0.16, cx: base.x, cz: base.z, rx: 0.47, rz: 0.47, exponent: 0.94),
            YLoftSection(y: base.y + 0.42, cx: base.x, cz: base.z, rx: 0.38, rz: 0.38, exponent: 0.96),
            YLoftSection(y: base.y + 0.62, cx: base.x, cz: base.z, rx: 0.34, rz: 0.34, exponent: 0.98)
        ], ringCount: 14, color: trunkColor * 0.72, params: trunkParams)
        for segment in 1...segments {
            let t = Float(segment) / Float(segments)
            let bendX = 0.55 * sinf(seed + t * 2.25) * t * t
            let bendZ = 0.46 * cosf(seed * 1.3 + t * 1.9) * t * t
            let top = SIMD3<Float>(
                base.x + bendX,
                base.y + height * t,
                base.z + bendZ
            )
            let topRadius = 0.32 * (1.0 - t * 0.52)
            addTrunkSegment(
                bottom: previous, top: top,
                radiusBottom: previousRadius, radiusTop: topRadius,
                sides: 8,
                color: trunkColor * 0.72,
                params: trunkParams
            )
            // Bark panels wrap the segment so the trunk reads as palm bark.
            for sideIndex in 0..<4 {
                let a = Float(sideIndex) * (Float.pi * 0.5) + 0.39
                let n = SIMD3<Float>(cosf(a), 0.0, sinf(a))
                let side = SIMD3<Float>(-sinf(a), 0.0, cosf(a))
                let b0 = previous + n * (previousRadius * 0.98) - side * (previousRadius * 0.70)
                let b1 = previous + n * (previousRadius * 0.98) + side * (previousRadius * 0.70)
                let t1 = top + n * (topRadius * 0.98) + side * (topRadius * 0.70)
                let t0 = top + n * (topRadius * 0.98) - side * (topRadius * 0.70)
                addAtlasQuad(
                    b0, b1, t1, t0,
                    normal: n, color: SIMD3<Float>(1.0, 1.0, 1.0), params: barkParams,
                    uv0: SIMD2<Float>(barkRect.u0, barkRect.v1), uv1: SIMD2<Float>(barkRect.u1, barkRect.v1),
                    uv2: SIMD2<Float>(barkRect.u1, barkRect.v0), uv3: SIMD2<Float>(barkRect.u0, barkRect.v0)
                )
            }
            // Two raised ring scars per segment give the trunk a ringed
            // silhouette instead of a smooth pole.
            for ring in 0..<2 {
                let ringY = top.y - 0.10 + Float(ring) * 0.11
                addYLoft([
                    YLoftSection(y: ringY - 0.035, cx: top.x, cz: top.z, rx: topRadius * 1.05, rz: topRadius * 1.05, exponent: 0.95),
                    YLoftSection(y: ringY + 0.015, cx: top.x, cz: top.z, rx: topRadius * 1.16, rz: topRadius * 1.16, exponent: 0.95),
                    YLoftSection(y: ringY + 0.055, cx: top.x, cz: top.z, rx: topRadius * 1.02, rz: topRadius * 1.02, exponent: 0.95)
                ], ringCount: 10, color: trunkColor * (ring == 0 ? 1.12 : 1.04), params: trunkParams)
            }
            previous = top
            previousRadius = topRadius
            crown = top
        }
        addYLoft([
            YLoftSection(y: crown.y - 0.05, cx: crown.x, cz: crown.z, rx: 0.21, rz: 0.21, exponent: 0.95),
            YLoftSection(y: crown.y + 0.24, cx: crown.x, cz: crown.z, rx: 0.30, rz: 0.30, exponent: 0.95),
            YLoftSection(y: crown.y + 0.42, cx: crown.x, cz: crown.z, rx: 0.22, rz: 0.22, exponent: 0.95)
        ], ringCount: 12, color: trunkDark, params: trunkParams)
        // M27 coconut cluster: six larger husked coconuts clearly visible
        // under the crown, with a lighter green-brown top on each.
        let coconut = SIMD3<Float>(0.25, 0.165, 0.070)
        let coconutTop = SIMD3<Float>(0.34, 0.27, 0.11)
        let coconutParams = SIMD4<Float>(0.0, 0.70, 0.0, 0.0)
        for k in 0..<6 {
            let a = Float(k) * 1.047 + seed
            let r: Float = (k % 2 == 0) ? 0.25 : 0.18
            let cy = crown.y + 0.04 - Float(k % 3) * 0.055
            let c = SIMD3<Float>(crown.x + cosf(a) * r, cy, crown.z + sinf(a) * r)
            addEllipsoid(
                center: c, radii: SIMD3<Float>(0.155, 0.175, 0.155), rings: 6, sectors: 12,
                color: coconut * (0.88 + 0.12 * Float(k % 2)), params: coconutParams
            )
            addEllipsoid(
                center: c + SIMD3<Float>(0, 0.105, 0.02), radii: SIMD3<Float>(0.105, 0.085, 0.105), rings: 5, sectors: 10,
                color: coconutTop, params: coconutParams
            )
        }
        crown.y += 0.34

        // M26: eighteen arching fronds with dense solid-green leaflets marker. M27 palm crown: fourteen long
        // arching fronds plus six upright centre fronds, each built from a
        // ten-segment bent stem with 34 narrow curved leaflets per side (20
        // on the short upright fronds), drooping tips, varied dark to
        // yellow-green shades and a brown dead-frond skirt. Vertex params.z
        // stores sway weight, flag 9 marks foliage.
        let outerFronds = 14
        let innerFronds = 6
        let leafletRows = 34
        let innerLeafletRows = 20
        let spineSegments = 10
        let leafDark = SIMD3<Float>(0.030, 0.185, 0.065)
        let leafMid = SIMD3<Float>(0.055, 0.270, 0.090)
        let leafLight = SIMD3<Float>(0.115, 0.375, 0.135)
        let leafYellow = SIMD3<Float>(0.235, 0.365, 0.120)
        let leafTipDry = SIMD3<Float>(0.330, 0.290, 0.120)

        func spinePoint(dir: SIMD3<Float>, length: Float, t: Float, liftScale: Float = 1.0, droopScale: Float = 1.0) -> SIMD3<Float> {
            let lift = 1.02 * liftScale * sinf(t * Float.pi * 0.78)
            let droop = 2.35 * droopScale * powf(t, 2.15)
            return crown + dir * (length * t) + up * (lift - droop)
        }

        func addFrond(angle: Float, length: Float, liftScale: Float, droopScale: Float, baseColor: SIMD3<Float>, rows: Int, dryTip: Float) {
            let cosA = cosf(angle)
            let sinA = sinf(angle)
            let dir = SIMD3<Float>(cosA, 0.0, sinA)
            let side = SIMD3<Float>(-sinA, 0.0, cosA)
            let upNormal = simd_normalize(up + dir * 0.30)
            // Bent rachis stem: tapered ribbon with a curved arch.
            for s in 0..<spineSegments {
                let t0 = Float(s) / Float(spineSegments)
                let t1 = Float(s + 1) / Float(spineSegments)
                let p0 = spinePoint(dir: dir, length: length, t: t0, liftScale: liftScale, droopScale: droopScale)
                let p1 = spinePoint(dir: dir, length: length, t: t1, liftScale: liftScale, droopScale: droopScale)
                let w0: Float = 0.050 * (1.0 - t0 * 0.78)
                let w1: Float = 0.050 * (1.0 - t1 * 0.78)
                let weight = 0.16 + 0.84 * powf(t1, 1.30)
                let stemColor = mixColor(baseColor * 0.86, leafTipDry, t1 * 0.25)
                addQuad(
                    p0 - side * w0, p0 + side * w0, p1 + side * w1, p1 - side * w1,
                    normal: upNormal, color: stemColor,
                    params: SIMD4<Float>(0.0, 0.66, weight, 9.0)
                )
            }
            // Narrow curved leaflets on both sides of the rachis. Each leaflet
            // has a base and an outer segment that bends down with the arch.
            for row in 0..<rows {
                let tf = (Float(row) + 0.5) / Float(rows)
                let t = tf * 0.94 + 0.035
                let p = spinePoint(dir: dir, length: length, t: t, liftScale: liftScale, droopScale: droopScale)
                let pBefore = spinePoint(dir: dir, length: length, t: max(t - 0.025, 0.0), liftScale: liftScale, droopScale: droopScale)
                let pAfter = spinePoint(dir: dir, length: length, t: min(t + 0.025, 1.0), liftScale: liftScale, droopScale: droopScale)
                var tangent = pAfter - pBefore
                tangent = simd_length_squared(tangent) > 1.0e-8 ? simd_normalize(tangent) : dir
                // Leaf profile: shortest near the crown, longest mid-frond,
                // tapering toward a fine drooping tip.
                let profile = sinf(min(max(tf * 1.05, 0.0), 1.0) * Float.pi * 0.92 + 0.16)
                let leafLength = (0.30 + 0.66 * profile) * (0.88 + 0.18 * sinf(seed + Float(row) * 1.7 + angle * 1.3))
                let swayWeight = min(max(0.18 + 0.82 * powf(t, 1.25), 0.0), 1.0)
                let tipMix = min(max((tf - 0.80) * 4.2, 0.0), 1.0) * dryTip
                let bendTip = (0.45 + 0.55 * tf)
                for sideSign in [Float(-1.0), Float(1.0)] {
                    let outward = side * sideSign
                    // Colour varies per leaflet from dark to yellow-green.
                    let shadeWave = 0.5 + 0.5 * sinf(Float(row) * 1.31 + sideSign * 2.1 + seed * 1.7 + angle)
                    var shade = mixColor(leafDark, leafMid, shadeWave)
                    if row % 7 == 3 { shade = mixColor(shade, leafLight, 0.60) }
                    if row > rows - 7 || (row + (sideSign > 0 ? 0 : 2)) % 11 == 0 {
                        shade = mixColor(shade, leafYellow, 0.52)
                    }
                    shade = mixColor(shade, leafTipDry, tipMix * 0.55)
                    let baseColorVar = baseColor * 0.35 + shade * 0.65
                    // Leaflet direction: mostly outward, angled forward along
                    // the rachis, drooping more toward the tip.
                    let outDir = simd_normalize(outward + tangent * 0.42 + up * 0.10)
                    let widthDir = simd_normalize(tangent - outDir * simd_dot(tangent, outDir))
                    let wBase: Float = 0.024 * (0.75 + 0.25 * profile)
                    let wMid: Float = 0.021 * (0.75 + 0.25 * profile)
                    let midPoint = p + outDir * (leafLength * 0.52) + up * (leafLength * 0.06 * (1.0 - tf)) + up * (-0.10 * leafLength * bendTip)
                    let tipPoint = p + outDir * leafLength + up * (-0.40 * leafLength * bendTip - 0.10 * leafLength)
                    let innerA = p - widthDir * wBase
                    let innerB = p + widthDir * wBase
                    let midA = midPoint - widthDir * wMid
                    let midB = midPoint + widthDir * wMid
                    let tipA = tipPoint - widthDir * 0.004
                    let tipB = tipPoint + widthDir * 0.004
                    let leafNormal = simd_normalize(up * 0.88 + outward * 0.28 + tangent * 0.22)
                    let tone = 0.90 + 0.14 * sinf(Float(row) * 1.9 + sideSign + seed)
                    let col = baseColorVar * tone
                    addQuad(
                        innerA, innerB, midB, midA,
                        normal: leafNormal, color: col,
                        params: SIMD4<Float>(0.0, 0.68, swayWeight, 9.0)
                    )
                    addQuad(
                        midA, midB, tipB, tipA,
                        normal: leafNormal, color: mixColor(col, leafTipDry, tipMix * 0.30 + 0.06),
                        params: SIMD4<Float>(0.0, 0.70, min(swayWeight + 0.08, 1.0), 9.0)
                    )
                }
            }
        }

        func mixColor(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ t: Float) -> SIMD3<Float> {
            let k = min(max(t, 0.0), 1.0)
            return a * (1.0 - k) + b * k
        }

        for frond in 0..<outerFronds {
            let angle = Float(frond) * (2.0 * Float.pi / Float(outerFronds)) + seed
            let length: Float = 3.35 + 0.42 * sinf(seed * 3.0 + Float(frond) * 1.7)
            let lift: Float = 0.95 + 0.12 * sinf(Float(frond) * 2.3 + seed)
            let droop: Float = 0.96 + 0.12 * cosf(Float(frond) * 1.9 + seed)
            let base: SIMD3<Float> = (frond % 3 == 0) ? leafLight : ((frond % 3 == 1) ? leafMid : leafDark)
            addFrond(angle: angle, length: length, liftScale: lift, droopScale: droop, baseColor: base, rows: leafletRows, dryTip: 0.55)
        }
        // Shorter upright fronds fill the centre of the crown with lighter
        // yellow-green new growth.
        for frond in 0..<innerFronds {
            let angle = Float(frond) * (2.0 * Float.pi / Float(innerFronds)) + seed * 1.7 + 0.4
            let length: Float = 1.95 + 0.26 * sinf(seed + Float(frond) * 2.1)
            addFrond(angle: angle, length: length, liftScale: 1.42, droopScale: 0.48, baseColor: leafYellow * 0.55 + leafLight * 0.45, rows: innerLeafletRows, dryTip: 0.22)
        }
        // Dead brown skirt fronds hang below the crown with narrow leaflets.
        let deadColor = SIMD3<Float>(0.32, 0.195, 0.075)
        let deadDark = SIMD3<Float>(0.22, 0.13, 0.055)
        for frond in 0..<6 {
            let angle = Float(frond) * (2.0 * Float.pi / 6.0) + seed * 0.7 + 0.9
            let length: Float = 1.55 + 0.22 * sinf(seed * 1.3 + Float(frond) * 1.9)
            addFrond(angle: angle, length: length, liftScale: 0.08, droopScale: 1.62, baseColor: frond % 2 == 0 ? deadColor : deadDark, rows: 10, dryTip: 0.0)
        }
    }

    mutating func addLamp(base: SIMD3<Float>, height: Float) {
        let poleColor = SIMD3<Float>(0.060, 0.065, 0.080)
        let poleParams = SIMD4<Float>(0.85, 0.28, 0.0, 0.0)
        // Decorative base and pole.
        addPrism(
            sides: 8, radiusBottom: 0.17, radiusTop: 0.12,
            yBottom: base.y, yTop: base.y + 0.30,
            color: poleColor, params: poleParams,
            originX: base.x, originZ: base.z
        )
        addPrism(
            sides: 6, radiusBottom: 0.085, radiusTop: 0.055,
            yBottom: base.y + 0.30, yTop: base.y + height,
            color: poleColor, params: poleParams,
            originX: base.x, originZ: base.z
        )
        // Warm HDR lantern and cap.
        let lanternY = base.y + height + 0.26
        // M24: warm lantern at a softer HDR level so bloom makes a halo
        // instead of a hard white ellipse.
        // M25: smaller lens and lower emissive so the halo stays tight.
        addBox(
            center: SIMD3<Float>(base.x, lanternY, base.z),
            size: SIMD3<Float>(0.26, 0.34, 0.26),
            color: SIMD3<Float>(1.00, 0.62, 0.30),
            params: SIMD4<Float>(0.0, 0.30, 3.0, 0.0)
        )
        addBox(
            center: SIMD3<Float>(base.x, lanternY + 0.24, base.z),
            size: SIMD3<Float>(0.40, 0.09, 0.40),
            color: poleColor, params: poleParams
        )
        addBox(
            center: SIMD3<Float>(base.x, lanternY - 0.20, base.z),
            size: SIMD3<Float>(0.34, 0.06, 0.34),
            color: poleColor, params: poleParams
        )
    }
}

// MARK: - M5 smooth geometry primitives

struct ZLoftSection {
    var z: Float
    var cx: Float
    var cy: Float
    var rx: Float
    var ry: Float
    var exponent: Float
}

struct YLoftSection {
    var y: Float
    var cx: Float
    var cz: Float
    var rx: Float
    var rz: Float
    var exponent: Float
}

struct XLoftSection {
    var x: Float
    var cy: Float
    var cz: Float
    var ry: Float
    var rz: Float
    var exponent: Float
}

extension MeshBuilder {
    mutating func addLoftVertex(
        _ position: SIMD3<Float>,
        normal: SIMD3<Float>,
        color: SIMD3<Float>,
        params: SIMD4<Float>
    ) -> UInt32 {
        let index = UInt32(vertices.count)
        vertices.append(MeshVertex(position: position, normal: normal, color: color, params: params))
        return index
    }

    mutating func addTriangle(_ a: UInt32, _ b: UInt32, _ c: UInt32) {
        indices.append(a)
        indices.append(b)
        indices.append(c)
    }

    /// Superellipse ring sample. exponent 1 = ellipse, 0.5 = rounded box.
    static func superRing(angle: Float, ra: Float, rb: Float, exponent: Float) -> (Float, Float) {
        let c = cosf(angle)
        let s = sinf(angle)
        let e = max(exponent, 0.12)
        let u = copysignf(powf(max(abs(c), 0.0001), e), c)
        let v = copysignf(powf(max(abs(s), 0.0001), e), s)
        return (ra * u, rb * v)
    }

    mutating func addZLoft(
        _ sections: [ZLoftSection],
        ringCount: Int = 20,
        color: SIMD3<Float>,
        params: SIMD4<Float>,
        exclude: ((SIMD3<Float>) -> Bool)? = nil
    ) {
        let count = sections.count
        let rings = max(ringCount, 6)
        guard count >= 2 else { return }
        var points = [[SIMD3<Float>]]()
        points.reserveCapacity(count)
        for section in sections {
            var ring: [SIMD3<Float>] = []
            ring.reserveCapacity(rings)
            for k in 0..<rings {
                let angle = Float(k) * (2.0 * Float.pi / Float(rings))
                let (u, v) = MeshBuilder.superRing(angle: angle, ra: section.rx, rb: section.ry, exponent: section.exponent)
                ring.append(SIMD3<Float>(section.cx + u, section.cy + v, section.z))
            }
            points.append(ring)
        }
        var base = [[UInt32]]()
        for i in 0..<count {
            var row: [UInt32] = []
            row.reserveCapacity(rings)
            for k in 0..<rings {
                let p = points[i][k]
                let pk = points[i][(k + 1) % rings]
                let pkPrev = points[i][(k + rings - 1) % rings]
                let tangentRing = pk - pkPrev
                let prevSection = points[max(i - 1, 0)][k]
                let nextSection = points[min(i + 1, count - 1)][k]
                let tangentLength = nextSection - prevSection
                var n = simd_cross(tangentRing, tangentLength)
                if simd_length_squared(n) < 1.0e-10 {
                    n = SIMD3<Float>(0.0, 1.0, 0.0)
                } else {
                    n = simd_normalize(n)
                }
                let radial = p - SIMD3<Float>(sections[i].cx, sections[i].cy, p.z)
                if simd_dot(n, radial) < 0.0 { n = -n }
                row.append(addLoftVertex(p, normal: n, color: color, params: params))
            }
            base.append(row)
        }
        for i in 0..<(count - 1) {
            for k in 0..<rings {
                let k1 = (k + 1) % rings
                let a = base[i][k]
                let b = base[i + 1][k]
                let c = base[i + 1][k1]
                let d = base[i][k1]
                if let exclude = exclude {
                    // M28: allow a body loft to leave clean wheel-arch openings.
                    let pa = points[i][k]
                    let pb = points[i + 1][k]
                    let pc = points[i + 1][k1]
                    let pd = points[i][k1]
                    if !exclude((pa + pb + pc) / 3.0) { addTriangle(a, b, c) }
                    if !exclude((pa + pc + pd) / 3.0) { addTriangle(a, c, d) }
                } else {
                    addTriangle(a, b, c)
                    addTriangle(a, c, d)
                }
            }
        }
        // End caps.
        let firstCenter = addLoftVertex(
            SIMD3<Float>(sections[0].cx, sections[0].cy, sections[0].z),
            normal: SIMD3<Float>(0.0, 0.0, -1.0), color: color, params: params
        )
        for k in 0..<rings {
            addTriangle(firstCenter, base[0][(k + 1) % rings], base[0][k])
        }
        let lastCenter = addLoftVertex(
            SIMD3<Float>(sections[count - 1].cx, sections[count - 1].cy, sections[count - 1].z),
            normal: SIMD3<Float>(0.0, 0.0, 1.0), color: color, params: params
        )
        for k in 0..<rings {
            addTriangle(lastCenter, base[count - 1][k], base[count - 1][(k + 1) % rings])
        }
    }

    mutating func addYLoft(
        _ sections: [YLoftSection],
        ringCount: Int = 16,
        color: SIMD3<Float>,
        params: SIMD4<Float>
    ) {
        let count = sections.count
        let rings = max(ringCount, 6)
        guard count >= 2 else { return }
        var points = [[SIMD3<Float>]]()
        for section in sections {
            var ring: [SIMD3<Float>] = []
            for k in 0..<rings {
                let angle = Float(k) * (2.0 * Float.pi / Float(rings))
                let (u, v) = MeshBuilder.superRing(angle: angle, ra: section.rx, rb: section.rz, exponent: section.exponent)
                ring.append(SIMD3<Float>(section.cx + u, section.y, section.cz + v))
            }
            points.append(ring)
        }
        var base = [[UInt32]]()
        for i in 0..<count {
            var row: [UInt32] = []
            for k in 0..<rings {
                let p = points[i][k]
                let tangentRing = points[i][(k + 1) % rings] - points[i][(k + rings - 1) % rings]
                let tangentLength = points[min(i + 1, count - 1)][k] - points[max(i - 1, 0)][k]
                var n = simd_cross(tangentRing, tangentLength)
                n = simd_length_squared(n) < 1.0e-10 ? SIMD3<Float>(1.0, 0.0, 0.0) : simd_normalize(n)
                let radial = p - SIMD3<Float>(sections[i].cx, p.y, sections[i].cz)
                if simd_dot(n, radial) < 0.0 { n = -n }
                row.append(addLoftVertex(p, normal: n, color: color, params: params))
            }
            base.append(row)
        }
        for i in 0..<(count - 1) {
            for k in 0..<rings {
                let k1 = (k + 1) % rings
                let a = base[i][k]
                let b = base[i + 1][k]
                let c = base[i + 1][k1]
                let d = base[i][k1]
                addTriangle(a, b, c)
                addTriangle(a, c, d)
            }
        }
        let bottom = addLoftVertex(
            SIMD3<Float>(sections[0].cx, sections[0].y, sections[0].cz),
            normal: SIMD3<Float>(0.0, -1.0, 0.0), color: color, params: params
        )
        for k in 0..<rings {
            addTriangle(bottom, base[0][(k + 1) % rings], base[0][k])
        }
        let top = addLoftVertex(
            SIMD3<Float>(sections[count - 1].cx, sections[count - 1].y, sections[count - 1].cz),
            normal: SIMD3<Float>(0.0, 1.0, 0.0), color: color, params: params
        )
        for k in 0..<rings {
            addTriangle(top, base[count - 1][k], base[count - 1][(k + 1) % rings])
        }
    }

    mutating func addXLoft(
        _ sections: [XLoftSection],
        ringCount: Int = 18,
        color: SIMD3<Float>,
        params: SIMD4<Float>
    ) {
        let count = sections.count
        let rings = max(ringCount, 6)
        guard count >= 2 else { return }
        var points = [[SIMD3<Float>]]()
        for section in sections {
            var ring: [SIMD3<Float>] = []
            for k in 0..<rings {
                let angle = Float(k) * (2.0 * Float.pi / Float(rings))
                let (u, v) = MeshBuilder.superRing(angle: angle, ra: section.ry, rb: section.rz, exponent: section.exponent)
                ring.append(SIMD3<Float>(section.x, section.cy + u, section.cz + v))
            }
            points.append(ring)
        }
        var base = [[UInt32]]()
        for i in 0..<count {
            var row: [UInt32] = []
            for k in 0..<rings {
                let p = points[i][k]
                let tangentRing = points[i][(k + 1) % rings] - points[i][(k + rings - 1) % rings]
                let tangentLength = points[min(i + 1, count - 1)][k] - points[max(i - 1, 0)][k]
                var n = simd_cross(tangentRing, tangentLength)
                n = simd_length_squared(n) < 1.0e-10 ? SIMD3<Float>(0.0, 1.0, 0.0) : simd_normalize(n)
                let radial = p - SIMD3<Float>(p.x, sections[i].cy, sections[i].cz)
                if simd_dot(n, radial) < 0.0 { n = -n }
                row.append(addLoftVertex(p, normal: n, color: color, params: params))
            }
            base.append(row)
        }
        for i in 0..<(count - 1) {
            for k in 0..<rings {
                let k1 = (k + 1) % rings
                let a = base[i][k]
                let b = base[i + 1][k]
                let c = base[i + 1][k1]
                let d = base[i][k1]
                addTriangle(a, b, c)
                addTriangle(a, c, d)
            }
        }
        let left = addLoftVertex(
            SIMD3<Float>(sections[0].x, sections[0].cy, sections[0].cz),
            normal: SIMD3<Float>(-1.0, 0.0, 0.0), color: color, params: params
        )
        for k in 0..<rings {
            addTriangle(left, base[0][(k + 1) % rings], base[0][k])
        }
        let right = addLoftVertex(
            SIMD3<Float>(sections[count - 1].x, sections[count - 1].cy, sections[count - 1].cz),
            normal: SIMD3<Float>(1.0, 0.0, 0.0), color: color, params: params
        )
        for k in 0..<rings {
            addTriangle(right, base[count - 1][k], base[count - 1][(k + 1) % rings])
        }
    }

    mutating func addEllipsoid(
        center: SIMD3<Float>,
        radii: SIMD3<Float>,
        rings: Int = 8,
        sectors: Int = 12,
        color: SIMD3<Float>,
        params: SIMD4<Float>
    ) {
        let r = max(rings, 2)
        let s = max(sectors, 4)
        var base = [[UInt32]]()
        for i in 0...r {
            let phi = Float.pi * Float(i) / Float(r)
            let sinPhi = sinf(phi)
            let cosPhi = cosf(phi)
            var row: [UInt32] = []
            for k in 0..<s {
                let theta = Float(k) * (2.0 * Float.pi / Float(s))
                let nx = sinPhi * cosf(theta)
                let ny = cosPhi
                let nz = sinPhi * sinf(theta)
                let p = center + SIMD3<Float>(nx * radii.x, ny * radii.y, nz * radii.z)
                var n = SIMD3<Float>(nx / max(radii.x, 0.001), ny / max(radii.y, 0.001), nz / max(radii.z, 0.001))
                n = simd_length_squared(n) < 1.0e-10 ? SIMD3<Float>(0.0, 1.0, 0.0) : simd_normalize(n)
                row.append(addLoftVertex(p, normal: n, color: color, params: params))
            }
            base.append(row)
        }
        for i in 0..<r {
            for k in 0..<s {
                let k1 = (k + 1) % s
                let a = base[i][k]
                let b = base[i + 1][k]
                let c = base[i + 1][k1]
                let d = base[i][k1]
                if i > 0 {
                    addTriangle(a, b, d)
                }
                if i < r - 1 {
                    addTriangle(b, c, d)
                }
            }
        }
    }

    mutating func addRoundedBox(
        center: SIMD3<Float>,
        size: SIMD3<Float>,
        roundness: Float = 0.5,
        color: SIMD3<Float>,
        params: SIMD4<Float>
    ) {
        let hx = max(size.x, 0.002) * 0.5
        let hy = max(size.y, 0.002) * 0.5
        let hz = max(size.z, 0.002) * 0.5
        let bevel = min(hz * 0.45, min(hx, hy) * 0.65)
        let endScale: Float = 0.86
        let sections: [ZLoftSection] = [
            ZLoftSection(z: center.z - hz, cx: center.x, cy: center.y, rx: hx * endScale, ry: hy * endScale, exponent: roundness),
            ZLoftSection(z: center.z - hz + max(bevel, 0.001), cx: center.x, cy: center.y, rx: hx, ry: hy, exponent: roundness),
            ZLoftSection(z: center.z + hz - max(bevel, 0.001), cx: center.x, cy: center.y, rx: hx, ry: hy, exponent: roundness),
            ZLoftSection(z: center.z + hz, cx: center.x, cy: center.y, rx: hx * endScale, ry: hy * endScale, exponent: roundness)
        ]
        addZLoft(sections, ringCount: 14, color: color, params: params)
    }

    mutating func addOrientedBox(
        center: SIMD3<Float>,
        axisX: SIMD3<Float>,
        axisY: SIMD3<Float>,
        axisZ: SIMD3<Float>,
        halfX: Float,
        halfY: Float,
        halfZ: Float,
        color: SIMD3<Float>,
        params: SIMD4<Float>
    ) {
        let x = simd_normalize(axisX) * halfX
        let y = simd_normalize(axisY) * halfY
        let z = simd_normalize(axisZ) * halfZ
        let p000 = center - x - y - z
        let p100 = center + x - y - z
        let p110 = center + x + y - z
        let p010 = center - x + y - z
        let p001 = center - x - y + z
        let p101 = center + x - y + z
        let p111 = center + x + y + z
        let p011 = center - x + y + z
        let nx = simd_normalize(axisX)
        let ny = simd_normalize(axisY)
        let nz = simd_normalize(axisZ)
        addQuad(p100, p110, p111, p101, normal: nx, color: color, params: params)
        addQuad(p000, p001, p011, p010, normal: -nx, color: color, params: params)
        addQuad(p010, p011, p111, p110, normal: ny, color: color, params: params)
        addQuad(p000, p100, p101, p001, normal: -ny, color: color, params: params)
        addQuad(p101, p111, p011, p001, normal: nz, color: color, params: params)
        addQuad(p000, p010, p110, p100, normal: -nz, color: color, params: params)
    }
}
