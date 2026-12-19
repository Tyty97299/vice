import Foundation
import simd

// M34 damage and glass meshes shared by the app renderer and snapshot harness.

extension MeshBuilder {
    /// Flat triangular lens shard (two-sided via thin prism beam) used by the
    /// cracked headlight. Shards sit in the lens plane, not as a chrome blob.
    mutating func addM34Shard(
        _ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>,
        thickness: Float, color: SIMD3<Float>, params: SIMD4<Float>
    ) {
        let centroid = (a + b + c) / 3.0
        let n = simd_cross(b - a, c - a)
        let front = simd_length_squared(n) > 1.0e-10 ? simd_normalize(n) : SIMD3<Float>(0, 0, 1)
        let off = front * max(thickness, 0.002)
        let va = addLoftVertex(a, normal: front, color: color, params: params)
        let vb = addLoftVertex(b, normal: front, color: color, params: params)
        let vc = addLoftVertex(c, normal: front, color: color, params: params)
        addTriangle(va, vb, vc)
        let ba = addLoftVertex(a - off, normal: -front, color: color * 0.82, params: params)
        let bb = addLoftVertex(b - off, normal: -front, color: color * 0.82, params: params)
        let bc = addLoftVertex(c - off, normal: -front, color: color * 0.82, params: params)
        addTriangle(ba, bc, bb)
        _ = centroid
    }

    /// M34 attached crumpled bumper cover: one continuous wrap-around shell
    /// with a ragged torn cut-out near one corner, a rolled torn rim and a
    /// dark recessed grille cavity. No separate planks, no hanging brackets.
    /// M35: delegates to the one-piece cover without wings, rim beams or tabs.
    mutating func addM34HangingBumper() {
        addM35HangingBumper()
    }

    /// M34 cracked headlight: dark housing, two dull reflector bowls, a broken
    /// lens ring and separate angular glass shards. No chrome blob.
    /// M35: delegates to the clear-lens cluster with chipped shards, exposed
    /// bowls and crack lines.
    mutating func addM34BrokenLamp() {
        addM35BrokenLamp()
    }

    /// M34 small crack overlay that fits inside the side glass pane bounds.
    mutating func addM34GlassCrack() {
        let line = SIMD3<Float>(0.74, 0.80, 0.86)
        let params = SIMD4<Float>(0.12, 0.16, 0.02, 0.0)
        // Impact point off-center; radial spokes stay inside radius 0.62 of the
        // prototype plane so scaling to the pane keeps every line on glass.
        let origin = SIMD2<Float>(-0.10, 0.04)
        for index in 0..<7 {
            let angle = Float(index) * 0.86 + 0.25
            let len = 0.34 + 0.14 * M34EngineMath.hash11(Float(index) * 3.1)
            let inner = SIMD3<Float>(origin.x + cosf(angle) * 0.07, origin.y + sinf(angle) * 0.07, 0.0)
            let outer = SIMD3<Float>(origin.x + cosf(angle) * len, origin.y + sinf(angle) * len, 0.0)
            addBeam(inner, outer, width: 0.014, thickness: 0.008, color: line, params: params)
        }
        for ring in 0..<2 {
            let radius: Float = ring == 0 ? 0.19 : 0.31
            for step in 0..<4 {
                let a0 = Float(step) * 1.45 + Float(ring) * 0.38 + 0.2
                let a1 = a0 + 0.52
                addBeam(
                    SIMD3<Float>(origin.x + cosf(a0) * radius, origin.y + sinf(a0) * radius, 0.0),
                    SIMD3<Float>(origin.x + cosf(a1) * radius, origin.y + sinf(a1) * radius, 0.0),
                    width: 0.011, thickness: 0.007, color: line * 0.92, params: params
                )
            }
        }
    }

    /// M34 shattered pane overlay sized to the window, not the whole door.
    mutating func addM34GlassShattered() {
        let hole = SIMD3<Float>(0.016, 0.020, 0.026)
        let params = SIMD4<Float>(0.12, 0.20, 0.0, 0.0)
        addRoundedBox(
            center: SIMD3<Float>(0, 0, 0), size: SIMD3<Float>(0.050, 0.90, 1.10),
            roundness: 0.2, color: hole, params: params
        )
        let shard = SIMD3<Float>(0.48, 0.60, 0.68)
        for index in 0..<7 {
            let angle = Float(index) * 0.897 + 0.15
            let r0: Float = 0.34
            let r1: Float = 0.62
            let p0 = SIMD3<Float>(0.028, cosf(angle) * r0, sinf(angle) * r0)
            let p1 = SIMD3<Float>(0.028, cosf(angle) * r1 + 0.04, sinf(angle) * r1 - 0.03)
            addBeam(p0, p1, width: 0.030, thickness: 0.020, color: shard, params: SIMD4<Float>(0.30, 0.22, 0.02, 0.0))
        }
    }
}

// MARK: - Glass pane placement and M34 damaged body variants

extension M32BodyCraft {
    /// Side glass pane center and extents used by the crack overlay.
    static func sideGlassCrackPlacement(kind: CarKind, def: CarDefinition) -> M34CrackPlacement {
        M34CrackPlacement.sideGlass(kind: kind, def: def)
    }
}
