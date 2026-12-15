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
    let indices: [UInt16]
}

/// A text-free, original test asset: a stepped art-deco beacon with glossy
/// lacquered tiers and emissive neon belts. It is one draw call and proves the
/// PBR lighting path before the real city generator replaces it.
enum ProceduralMesh {
    static func artDecoBeacon() -> MeshData {
        var builder = MeshBuilder()
        let sides = 8

        // Stepped plinth.
        builder.addPrism(
            sides: sides,
            radiusBottom: 1.95,
            radiusTop: 1.86,
            yBottom: -0.20,
            yTop: 0.08,
            color: SIMD3<Float>(0.035, 0.060, 0.100),
            params: SIMD4<Float>(0.92, 0.14, 0.0, 0.0)
        )

        // Lower teal tier.
        builder.addPrism(
            sides: sides,
            radiusBottom: 1.28,
            radiusTop: 1.14,
            yBottom: 0.08,
            yTop: 1.46,
            color: SIMD3<Float>(0.035, 0.370, 0.420),
            params: SIMD4<Float>(0.86, 0.20, 0.0, 0.0)
        )

        // Hot-pink neon belt.
        builder.addPrism(
            sides: sides,
            radiusBottom: 1.18,
            radiusTop: 1.18,
            yBottom: 1.46,
            yTop: 1.55,
            color: SIMD3<Float>(1.000, 0.100, 0.360),
            params: SIMD4<Float>(0.0, 0.35, 5.2, 0.0)
        )

        // Middle coral tier.
        builder.addPrism(
            sides: sides,
            radiusBottom: 0.95,
            radiusTop: 0.82,
            yBottom: 1.55,
            yTop: 2.62,
            color: SIMD3<Float>(0.940, 0.330, 0.200),
            params: SIMD4<Float>(0.72, 0.25, 0.0, 0.0)
        )

        // Aqua neon belt.
        builder.addPrism(
            sides: sides,
            radiusBottom: 0.85,
            radiusTop: 0.85,
            yBottom: 2.62,
            yTop: 2.70,
            color: SIMD3<Float>(0.040, 0.850, 1.000),
            params: SIMD4<Float>(0.0, 0.30, 4.4, 0.0)
        )

        // Upper cream tier.
        builder.addPrism(
            sides: sides,
            radiusBottom: 0.68,
            radiusTop: 0.54,
            yBottom: 2.70,
            yTop: 3.55,
            color: SIMD3<Float>(0.930, 0.820, 0.640),
            params: SIMD4<Float>(0.35, 0.30, 0.0, 0.0)
        )

        // Crown light.
        builder.addPrism(
            sides: sides,
            radiusBottom: 0.56,
            radiusTop: 0.56,
            yBottom: 3.55,
            yTop: 3.63,
            color: SIMD3<Float>(1.000, 0.700, 0.280),
            params: SIMD4<Float>(0.0, 0.35, 4.8, 0.0)
        )

        // Gold spire.
        builder.addPrism(
            sides: sides,
            radiusBottom: 0.22,
            radiusTop: 0.03,
            yBottom: 3.63,
            yTop: 4.95,
            color: SIMD3<Float>(1.000, 0.720, 0.300),
            params: SIMD4<Float>(1.0, 0.10, 0.12, 0.0)
        )

        return builder.build()
    }
}

private struct MeshBuilder {
    private var vertices: [MeshVertex] = []
    private var indices: [UInt16] = []

    mutating func addPrism(
        sides: Int,
        radiusBottom: Float,
        radiusTop: Float,
        yBottom: Float,
        yTop: Float,
        color: SIMD3<Float>,
        params: SIMD4<Float>
    ) {
        let sideCount = max(3, sides)
        let step = (2.0 * Float.pi) / Float(sideCount)
        let halfStep = step * 0.5

        for side in 0..<sideCount {
            let a0 = Float(side) * step - halfStep
            let a1 = a0 + step

            let b0 = SIMD3<Float>(cosf(a0) * radiusBottom, yBottom, sinf(a0) * radiusBottom)
            let b1 = SIMD3<Float>(cosf(a1) * radiusBottom, yBottom, sinf(a1) * radiusBottom)
            let t1 = SIMD3<Float>(cosf(a1) * radiusTop, yTop, sinf(a1) * radiusTop)
            let t0 = SIMD3<Float>(cosf(a0) * radiusTop, yTop, sinf(a0) * radiusTop)

            // Outward normal for a possibly tapered side face.
            let normal = simd_normalize(simd_cross(t0 - b0, b1 - b0))
            let base = UInt16(vertices.count)
            vertices.append(MeshVertex(position: b0, normal: normal, color: color, params: params))
            vertices.append(MeshVertex(position: b1, normal: normal, color: color, params: params))
            vertices.append(MeshVertex(position: t1, normal: normal, color: color, params: params))
            vertices.append(MeshVertex(position: t0, normal: normal, color: color, params: params))
            indices.append(base)
            indices.append(base + 1)
            indices.append(base + 2)
            indices.append(base)
            indices.append(base + 2)
            indices.append(base + 3)
        }

        addCap(
            sides: sideCount,
            radius: radiusTop,
            y: yTop,
            normalY: 1.0,
            color: color,
            params: params,
            halfStep: halfStep,
            step: step
        )
        addCap(
            sides: sideCount,
            radius: radiusBottom,
            y: yBottom,
            normalY: -1.0,
            color: color,
            params: params,
            halfStep: halfStep,
            step: step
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
        step: Float
    ) {
        let normal = SIMD3<Float>(0, normalY, 0)
        let center = UInt16(vertices.count)
        vertices.append(MeshVertex(position: SIMD3<Float>(0, y, 0), normal: normal, color: color, params: params))

        let ringStart = UInt16(vertices.count)
        for side in 0..<sides {
            let angle = Float(side) * step - halfStep
            let point = SIMD3<Float>(cosf(angle) * radius, y, sinf(angle) * radius)
            vertices.append(MeshVertex(position: point, normal: normal, color: color, params: params))
        }

        for side in 0..<sides {
            let current = ringStart + UInt16(side)
            let next = ringStart + UInt16((side + 1) % sides)
            indices.append(center)
            if normalY > 0 {
                indices.append(next)
                indices.append(current)
            } else {
                indices.append(current)
                indices.append(next)
            }
        }
    }

    func build() -> MeshData {
        MeshData(vertices: vertices, indices: indices)
    }
}
