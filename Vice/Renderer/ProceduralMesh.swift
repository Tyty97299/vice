import Foundation
import simd

/// Matches the `MeshVertex` layout in Shaders.metal (64 bytes, 16-byte aligned).
struct MeshVertex {
    var position: SIMD3<Float>
    var normal: SIMD3<Float>
    var color: SIMD3<Float>
    /// x = metallic, y = roughness, z = emissive strength, w = reserved.
    var params: SIMD4<Float>
}

struct MeshData {
    let vertices: [MeshVertex]
    let indices: [UInt32]
}

/// Original, text-free M1 test scene: a terrazzo plaza with the stepped
/// art-deco beacon, four pastel hotels, palms, and street lamps. Everything is
/// generated from code so the repo stays free of third-party art.
enum ProceduralMesh {
    static func showcaseScene() -> MeshData {
        var builder = MeshBuilder()

        // Plaza floor: 160 m square, 4 m tiles in two warm terrazzo tones.
        builder.addGroundGrid(
            size: 160.0,
            cells: 40,
            center: SIMD3<Float>(0.0, 0.0, 0.0),
            colorA: SIMD3<Float>(0.190, 0.165, 0.190),
            colorB: SIMD3<Float>(0.235, 0.200, 0.220),
            params: SIMD4<Float>(0.05, 0.32, 0.0, 0.0)
        )

        // Central hero object from the first pass.
        builder.addBeacon(origin: SIMD2<Float>(0.0, 0.0))

        // Pastel art-deco hotels around the plaza (positions are centre x, z).
        builder.addHotel(
            center: SIMD2<Float>(0.0, -26.0), width: 13.0, depth: 7.0, height: 15.0,
            wall: SIMD3<Float>(0.86, 0.27, 0.24),
            trim: SIMD3<Float>(0.93, 0.84, 0.68),
            neon: SIMD3<Float>(0.05, 0.85, 1.00)
        )
        builder.addHotel(
            center: SIMD2<Float>(24.0, 2.0), width: 7.0, depth: 11.0, height: 18.0,
            wall: SIMD3<Float>(0.30, 0.72, 0.60),
            trim: SIMD3<Float>(0.94, 0.90, 0.80),
            neon: SIMD3<Float>(1.00, 0.10, 0.55)
        )
        builder.addHotel(
            center: SIMD2<Float>(-24.0, 3.0), width: 7.0, depth: 10.0, height: 12.0,
            wall: SIMD3<Float>(0.93, 0.70, 0.55),
            trim: SIMD3<Float>(0.96, 0.93, 0.84),
            neon: SIMD3<Float>(1.00, 0.38, 0.10)
        )
        builder.addHotel(
            center: SIMD2<Float>(2.0, 25.0), width: 10.0, depth: 6.0, height: 8.5,
            wall: SIMD3<Float>(0.62, 0.52, 0.82),
            trim: SIMD3<Float>(0.96, 0.93, 0.84),
            neon: SIMD3<Float>(0.10, 0.95, 0.75)
        )

        // Palms inside the camera orbit.
        builder.addPalm(base: SIMD3<Float>(7.5, 0.0, 4.5), height: 5.4, seed: 0.35)
        builder.addPalm(base: SIMD3<Float>(-8.0, 0.0, 3.5), height: 6.0, seed: 1.10)
        builder.addPalm(base: SIMD3<Float>(5.0, 0.0, -7.5), height: 5.0, seed: 2.05)
        builder.addPalm(base: SIMD3<Float>(-6.0, 0.0, -7.0), height: 5.8, seed: 2.85)
        builder.addPalm(base: SIMD3<Float>(10.0, 0.0, -2.5), height: 4.8, seed: 3.60)

        // Warm street lamps. Their lanterns are HDR emissive so bloom picks them up.
        builder.addLamp(base: SIMD3<Float>(8.4, 0.0, 8.4), height: 3.3)
        builder.addLamp(base: SIMD3<Float>(-8.4, 0.0, 8.4), height: 3.3)
        builder.addLamp(base: SIMD3<Float>(-8.4, 0.0, -8.4), height: 3.3)
        builder.addLamp(base: SIMD3<Float>(8.4, 0.0, -8.4), height: 3.3)

        return builder.build()
    }
}

private struct MeshBuilder {
    private var vertices: [MeshVertex] = []
    private var indices: [UInt32] = []

    mutating func build() -> MeshData {
        MeshData(vertices: vertices, indices: indices)
    }

    // MARK: Primitives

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

    mutating func addGroundGrid(
        size: Float,
        cells: Int,
        center: SIMD3<Float>,
        colorA: SIMD3<Float>,
        colorB: SIMD3<Float>,
        params: SIMD4<Float>
    ) {
        let count = max(1, min(cells, 96))
        let step = size / Float(count)
        let half = size * 0.5
        let y = center.y
        let normal = SIMD3<Float>(0.0, 1.0, 0.0)
        for gx in 0..<count {
            let x0 = center.x - half + Float(gx) * step
            let x1 = x0 + step
            for gz in 0..<count {
                let z0 = center.z - half + Float(gz) * step
                let z1 = z0 + step
                var color = ((gx + gz) & 1) == 0 ? colorA : colorB
                // Deterministic per-tile variation, about +/- 4%.
                let hash = Float((gx &* 73856093) ^ (gz &* 19349663)) * 0.00001
                let variation = 1.0 + (hash - floor(hash) - 0.5) * 0.08
                color *= variation
                addQuad(
                    SIMD3<Float>(x0, y, z1),
                    SIMD3<Float>(x1, y, z1),
                    SIMD3<Float>(x1, y, z0),
                    SIMD3<Float>(x0, y, z0),
                    normal: normal, color: color, params: params
                )
            }
        }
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
            sides: sideCount, radius: radiusTop, y: yTop, normalY: 1.0,
            color: color, params: params, halfStep: halfStep, step: step,
            originX: originX, originZ: originZ
        )
        addCap(
            sides: sideCount, radius: radiusBottom, y: yBottom, normalY: -1.0,
            color: color, params: params, halfStep: halfStep, step: step,
            originX: originX, originZ: originZ
        )
    }

    private mutating func addCap(
        sides: Int,
        radius: Float,
        y: Float,
        normalY: Float,
        color: SIMD3<Float>,
        params: SIMD4<Float>,
        halfStep: Float,
        step: Float,
        originX: Float,
        originZ: Float
    ) {
        let normal = SIMD3<Float>(0.0, normalY, 0.0)
        let center = UInt32(vertices.count)
        vertices.append(
            MeshVertex(
                position: SIMD3<Float>(originX, y, originZ),
                normal: normal, color: color, params: params
            )
        )

        let ringStart = UInt32(vertices.count)
        for side in 0..<sides {
            let angle = Float(side) * step - halfStep
            let point = SIMD3<Float>(
                originX + cosf(angle) * radius,
                y,
                originZ + sinf(angle) * radius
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

    // MARK: Showcase pieces

    mutating func addBeacon(origin: SIMD2<Float>) {
        let ox = origin.x
        let oz = origin.y

        // Stepped plinth.
        addPrism(
            sides: 8, radiusBottom: 1.95, radiusTop: 1.86, yBottom: -0.20, yTop: 0.08,
            color: SIMD3<Float>(0.035, 0.060, 0.100),
            params: SIMD4<Float>(0.92, 0.14, 0.0, 0.0), originX: ox, originZ: oz
        )
        // Lower teal lacquer tier.
        addPrism(
            sides: 8, radiusBottom: 1.28, radiusTop: 1.14, yBottom: 0.08, yTop: 1.46,
            color: SIMD3<Float>(0.035, 0.370, 0.420),
            params: SIMD4<Float>(0.86, 0.20, 0.0, 0.0), originX: ox, originZ: oz
        )
        // Hot-pink neon belt.
        addPrism(
            sides: 8, radiusBottom: 1.18, radiusTop: 1.18, yBottom: 1.46, yTop: 1.55,
            color: SIMD3<Float>(1.000, 0.100, 0.360),
            params: SIMD4<Float>(0.0, 0.35, 5.2, 0.0), originX: ox, originZ: oz
        )
        // Middle coral tier.
        addPrism(
            sides: 8, radiusBottom: 0.95, radiusTop: 0.82, yBottom: 1.55, yTop: 2.62,
            color: SIMD3<Float>(0.940, 0.330, 0.200),
            params: SIMD4<Float>(0.72, 0.25, 0.0, 0.0), originX: ox, originZ: oz
        )
        // Aqua neon belt.
        addPrism(
            sides: 8, radiusBottom: 0.85, radiusTop: 0.85, yBottom: 2.62, yTop: 2.70,
            color: SIMD3<Float>(0.040, 0.850, 1.000),
            params: SIMD4<Float>(0.0, 0.30, 4.4, 0.0), originX: ox, originZ: oz
        )
        // Upper cream tier.
        addPrism(
            sides: 8, radiusBottom: 0.68, radiusTop: 0.54, yBottom: 2.70, yTop: 3.55,
            color: SIMD3<Float>(0.930, 0.820, 0.640),
            params: SIMD4<Float>(0.35, 0.30, 0.0, 0.0), originX: ox, originZ: oz
        )
        // Crown light.
        addPrism(
            sides: 8, radiusBottom: 0.56, radiusTop: 0.56, yBottom: 3.55, yTop: 3.63,
            color: SIMD3<Float>(1.000, 0.700, 0.280),
            params: SIMD4<Float>(0.0, 0.35, 4.8, 0.0), originX: ox, originZ: oz
        )
        // Gold spire.
        addPrism(
            sides: 8, radiusBottom: 0.22, radiusTop: 0.03, yBottom: 3.63, yTop: 4.95,
            color: SIMD3<Float>(1.000, 0.720, 0.300),
            params: SIMD4<Float>(1.0, 0.10, 0.12, 0.0), originX: ox, originZ: oz
        )
    }

    mutating func addHotel(
        center: SIMD2<Float>,
        width: Float,
        depth: Float,
        height: Float,
        wall: SIMD3<Float>,
        trim: SIMD3<Float>,
        neon: SIMD3<Float>
    ) {
        let cx = center.x
        let cz = center.y
        let wallParams = SIMD4<Float>(0.05, 0.58, 0.0, 0.0)
        let trimParams = SIMD4<Float>(0.10, 0.42, 0.0, 0.0)
        let glassParams = SIMD4<Float>(0.80, 0.09, 0.06, 0.0)
        let neonParams = SIMD4<Float>(0.0, 0.30, 6.5, 0.0)
        let glassColor = SIMD3<Float>(0.02, 0.05, 0.09)

        // Main block.
        addBox(
            center: SIMD3<Float>(cx, height * 0.5, cz),
            size: SIMD3<Float>(width, height, depth),
            color: wall, params: wallParams
        )
        // Base, mid, and roof bands in the trim colour.
        addBox(
            center: SIMD3<Float>(cx, 0.30, cz),
            size: SIMD3<Float>(width + 0.35, 0.60, depth + 0.35),
            color: trim, params: trimParams
        )
        let ledgeHeight = height * 0.58
        addBox(
            center: SIMD3<Float>(cx, ledgeHeight, cz),
            size: SIMD3<Float>(width + 0.50, 0.24, depth + 0.50),
            color: trim, params: trimParams
        )
        addBox(
            center: SIMD3<Float>(cx, height, cz),
            size: SIMD3<Float>(width + 0.45, 0.30, depth + 0.45),
            color: trim, params: trimParams
        )
        // Wraparound neon belt.
        addBox(
            center: SIMD3<Float>(cx, height * 0.84, cz),
            size: SIMD3<Float>(width + 0.32, 0.28, depth + 0.32),
            color: neon, params: neonParams
        )
        // Stepped crown with a glowing band.
        let crownHeight = height * 0.10
        let roofY = height + 0.15
        addBox(
            center: SIMD3<Float>(cx, roofY + crownHeight * 0.5, cz),
            size: SIMD3<Float>(width * 0.58, crownHeight, depth * 0.58),
            color: wall, params: wallParams
        )
        addBox(
            center: SIMD3<Float>(cx, roofY + crownHeight * 0.78, cz),
            size: SIMD3<Float>(width * 0.62, 0.22, depth * 0.62),
            color: neon, params: neonParams
        )
        let towerHeight = height * 0.09
        addBox(
            center: SIMD3<Float>(cx, roofY + crownHeight + towerHeight * 0.5, cz),
            size: SIMD3<Float>(width * 0.26, towerHeight, depth * 0.26),
            color: trim, params: trimParams
        )

        // Tall glossy window strips on the four walls.
        let stripCount = 3
        let stripHeight = height * 0.44
        let stripY = ledgeHeight + stripHeight * 0.5 + 0.2
        for index in 0..<stripCount {
            let fraction = (Float(index) + 0.5) / Float(stripCount) - 0.5
            let x = cx + fraction * width * 0.72
            let stripW = max(0.45, width * 0.055)
            addBox(
                center: SIMD3<Float>(x, stripY, cz + depth * 0.5 + 0.04),
                size: SIMD3<Float>(stripW, stripHeight, 0.12),
                color: glassColor, params: glassParams
            )
            addBox(
                center: SIMD3<Float>(x, stripY, cz - depth * 0.5 - 0.04),
                size: SIMD3<Float>(stripW, stripHeight, 0.12),
                color: glassColor, params: glassParams
            )
        }
        for index in 0..<2 {
            let fraction = (Float(index) + 0.5) / 2.0 - 0.5
            let z = cz + fraction * depth * 0.64
            let stripW = max(0.45, depth * 0.06)
            addBox(
                center: SIMD3<Float>(cx + width * 0.5 + 0.04, stripY, z),
                size: SIMD3<Float>(0.12, stripHeight, stripW),
                color: glassColor, params: glassParams
            )
            addBox(
                center: SIMD3<Float>(cx - width * 0.5 - 0.04, stripY, z),
                size: SIMD3<Float>(0.12, stripHeight, stripW),
                color: glassColor, params: glassParams
            )
        }

        // Glowing rooftop sign on the roof edge that faces the plaza centre.
        let signY = roofY + crownHeight + towerHeight + 0.75
        if abs(cz) >= abs(cx) {
            let direction: Float = cz > 0.0 ? -1.0 : 1.0
            let signZ = cz + direction * (depth * 0.5 - 1.3)
            addBox(
                center: SIMD3<Float>(cx, signY, signZ),
                size: SIMD3<Float>(width * 0.50, 1.10, 0.22),
                color: neon, params: neonParams
            )
        } else {
            let direction: Float = cx > 0.0 ? -1.0 : 1.0
            let signX = cx + direction * (width * 0.5 - 1.2)
            addBox(
                center: SIMD3<Float>(signX, signY, cz),
                size: SIMD3<Float>(0.22, 1.10, depth * 0.50),
                color: neon, params: neonParams
            )
        }
    }

    mutating func addPalm(base: SIMD3<Float>, height: Float, seed: Float) {
        let trunkColor = SIMD3<Float>(0.20, 0.13, 0.09)
        let leafColor = SIMD3<Float>(0.05, 0.21, 0.09)
        addPrism(
            sides: 6, radiusBottom: 0.24, radiusTop: 0.14,
            yBottom: base.y, yTop: base.y + height,
            color: trunkColor, params: SIMD4<Float>(0.0, 0.90, 0.0, 0.0),
            originX: base.x, originZ: base.z
        )

        let crown = SIMD3<Float>(base.x, base.y + height, base.z)
        let fronds = 8
        let segments = 3
        let length: Float = 2.6
        let droop: Float = 1.15
        let leafParams = SIMD4<Float>(0.0, 0.70, 0.0, 0.0)

        for frond in 0..<fronds {
            let angle = Float(frond) * (2.0 * Float.pi / Float(fronds)) + seed
            let cosA = cosf(angle)
            let sinA = sinf(angle)
            let dir = SIMD3<Float>(cosA, 0.0, sinA)
            let side = SIMD3<Float>(-sinA, 0.0, cosA)
            let leafNormal = simd_normalize(SIMD3<Float>(cosA * 0.25, 0.92, sinA * 0.25))

            var previousCenter = crown
            var previousWidth: Float = 0.22
            for segment in 1...segments {
                let t = Float(segment) / Float(segments)
                let center = crown + dir * (length * t) + SIMD3<Float>(0.0, -droop * t * t, 0.0)
                let width = 0.34 * (1.0 - t * 0.82)
                let lift = SIMD3<Float>(0.0, 0.10 * (1.0 - t), 0.0)
                let prevLeft = previousCenter - side * previousWidth + SIMD3<Float>(0.0, 0.04, 0.0)
                let prevRight = previousCenter + side * previousWidth + SIMD3<Float>(0.0, 0.04, 0.0)
                let left = center - side * width + lift
                let right = center + side * width + lift
                addQuad(prevLeft, prevRight, right, left, normal: leafNormal, color: leafColor, params: leafParams)
                previousCenter = center
                previousWidth = width
            }
        }
    }

    mutating func addLamp(base: SIMD3<Float>, height: Float) {
        let poleColor = SIMD3<Float>(0.060, 0.065, 0.080)
        addPrism(
            sides: 6, radiusBottom: 0.075, radiusTop: 0.050,
            yBottom: base.y, yTop: base.y + height,
            color: poleColor, params: SIMD4<Float>(0.85, 0.28, 0.0, 0.0),
            originX: base.x, originZ: base.z
        )
        let lanternY = base.y + height + 0.22
        addBox(
            center: SIMD3<Float>(base.x, lanternY, base.z),
            size: SIMD3<Float>(0.34, 0.42, 0.34),
            color: SIMD3<Float>(1.0, 0.62, 0.28),
            params: SIMD4<Float>(0.0, 0.30, 8.0, 0.0)
        )
        addBox(
            center: SIMD3<Float>(base.x, lanternY + 0.27, base.z),
            size: SIMD3<Float>(0.46, 0.10, 0.46),
            color: poleColor, params: SIMD4<Float>(0.85, 0.28, 0.0, 0.0)
        )
    }
}
