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
    mutating func addM34HangingBumper() {
        let cover = SIMD3<Float>(0.075, 0.080, 0.090)
        let coverParams = SIMD4<Float>(0.10, 0.84, 0.0, 0.0)
        let edge = SIMD3<Float>(0.030, 0.032, 0.038)
        let recess = SIMD3<Float>(0.009, 0.010, 0.013)
        let recessParams = SIMD4<Float>(0.03, 0.92, 0.0, 0.0)
        let steel = SIMD3<Float>(0.14, 0.145, 0.155)
        let steelParams = SIMD4<Float>(0.38, 0.58, 0.0, 0.0)
        let plateColor = SIMD3<Float>(0.74, 0.72, 0.66)
        let plateParams = SIMD4<Float>(0.05, 0.56, 0.0, 0.0)

        // Single face function: shallow nose bow + crumpled ripples. Both
        // fender corners return toward the body, so the skin is attached all
        // the way around the nose.
        func faceZ(_ u: Float, _ y: Float) -> Float {
            let a = min(abs(u), 1.0)
            let wrap = 0.076 - 0.060 * a * a
            let crease = 0.007 * sinf(u * 11.0 + y * 26.0) * (1.0 - 0.4 * a)
            let crush = -0.020 * expf(-powf((u - 0.34) / 0.28, 2.0) - powf((y + 0.01) / 0.075, 2.0))
            return wrap + crease + crush
        }
        // One continuous cover grid: columns run across the full nose and
        // wrap around both corners (u -1.08...1.08). Rows run top to bottom.
        let cols = 25
        let rows = 9
        var grid = [[SIMD3<Float>]]()
        for i in 0..<rows {
            let v = Float(i) / Float(rows - 1)
            let yBase = 0.074 - 0.148 * v
            var row: [SIMD3<Float>] = []
            for j in 0..<cols {
                let t = Float(j) / Float(cols - 1)
                let u = -1.08 + 2.16 * t
                let au = min(abs(u), 1.0)
                // Corners sweep back along the fender.
                let x = u * 0.505
                let z = faceZ(u, yBase)
                var y = yBase
                // Crumple near the hit corner (positive u).
                let hit = expf(-powf((u - 0.38) / 0.30, 2.0))
                y -= 0.026 * hit * (0.35 + v)
                y += 0.010 * sinf(u * 7.0 + v * 5.0) * hit
                // Rolled top edge tucks into the body bumper.
                if i == 0 { y += 0.008; }
                if i == rows - 1 { y -= 0.012 * hit; }
                _ = au
                row.append(SIMD3<Float>(x, y, z))
            }
            grid.append(row)
        }
        // Build triangles, skipping a ragged torn opening around u=0.60..0.92
        // so the dark grille cavity and steel crossmember show through while
        // the cover stays one connected piece around it.
        var base: UInt32 = 0
        for i in 0..<rows {
            for j in 0..<cols {
                let p = grid[i][j]
                let nrm = simd_normalize(SIMD3<Float>(p.x * 0.25, 0.12, 1.0))
                let vertexIndex = addLoftVertex(p, normal: nrm, color: cover, params: coverParams)
                if i == 0 && j == 0 { base = vertexIndex }
            }
        }
        func torn(_ i: Int, _ j: Int) -> Bool {
            let v = Float(i) / Float(rows - 1)
            let t = Float(j) / Float(cols - 1)
            let u = -1.08 + 2.16 * t
            let edgeV = 0.28 + 0.22 * sinf(u * 13.0 + 0.7)
            return u > 0.52 + 0.08 * sinf(v * 9.0) && u < 0.92 && v > 0.30 + 0.06 * sinf(u * 17.0) && v < 0.82 + 0.05 * sinf(u * 9.0)
        }
        for i in 0..<(rows - 1) {
            for j in 0..<(cols - 1) {
                if torn(i, j) || torn(i + 1, j) || torn(i, j + 1) || torn(i + 1, j + 1) { continue }
                let a = base + UInt32(i * cols + j)
                let b = base + UInt32(i * cols + j + 1)
                let c = base + UInt32((i + 1) * cols + j + 1)
                let d = base + UInt32((i + 1) * cols + j)
                // Face +Z; select winding so the visible front faces the camera.
                addTriangle(a, c, b)
                addTriangle(a, d, c)
            }
        }
        // Side returns wrap the cover around both fenders and stay attached.
        for side in [Float(-1.0), Float(1.0)] {
            let xOuter = side * 0.505
            let zFront = faceZ(side * 1.0, 0.0)
            var wing = [[SIMD3<Float>]]()
            for i in 0..<5 {
                let v = Float(i) / 4.0
                var row: [SIMD3<Float>] = []
                for c in 0..<3 {
                    let f = Float(c) / 2.0
                    let z = zFront + (-0.070 - zFront) * f
                    let x = xOuter + side * (0.018 * f - 0.012 * v)
                    let y = 0.074 - 0.148 * v - 0.008 * f
                    row.append(SIMD3<Float>(x, y, z))
                }
                wing.append(row)
            }
            addM32Grid(wing, color: cover, params: coverParams, hint: SIMD3<Float>(side, 0.10, 0.0))
        }
        // Rolled torn edge rim: follows the ragged cut-out boundary so the
        // cover reads as a thick panel, not paper.
        let rimPts: [(Float, Float)] = [(0.60, 0.30), (0.78, 0.29), (0.90, 0.34), (0.92, 0.52), (0.90, 0.74), (0.80, 0.82), (0.60, 0.80)]
        for k in 0..<(rimPts.count - 1) {
            let p0 = rimPts[k]
            let p1 = rimPts[k + 1]
            let y0 = 0.074 - 0.148 * p0.1
            let y1 = 0.074 - 0.148 * p1.1
            addBeam(
                SIMD3<Float>(p0.0 * 0.505, y0 - 0.022, faceZ(p0.0, y0) + 0.002),
                SIMD3<Float>(p1.0 * 0.505, y1 - 0.022, faceZ(p1.0, y1) + 0.002),
                width: 0.020, thickness: 0.014, color: edge, params: coverParams
            )
        }
        // Dark grille cavity sits behind the torn opening and joins the body.
        addRoundedBox(
            center: SIMD3<Float>(0.170, -0.006, 0.030), size: SIMD3<Float>(0.430, 0.115, 0.045),
            roundness: 0.28, color: recess, params: recessParams
        )
        for gy in [Float(-0.034), Float(0.0), Float(0.034)] {
            addRoundedBox(
                center: SIMD3<Float>(0.170, gy, 0.056), size: SIMD3<Float>(0.360, 0.012, 0.014),
                roundness: 0.45, color: recess * 2.2 + steel * 0.25, params: steelParams
            )
        }
        addBeam(
            SIMD3<Float>(-0.10, 0.068, faceZ(-0.20, 0.06) - 0.012),
            SIMD3<Float>(-0.02, 0.070, faceZ(-0.04, 0.06) - 0.012),
            width: 0.020, thickness: 0.016, color: steel * 0.55, params: steelParams
        )
        // Recessed, slightly bent plate on the attached left half.
        let plateU: Float = -0.30
        let plateY: Float = -0.024
        let plateZ = faceZ(plateU, plateY) + 0.004
        addRoundedBox(
            center: SIMD3<Float>(plateU * 0.505, plateY, plateZ - 0.004),
            size: SIMD3<Float>(0.220, 0.074, 0.006), roundness: 0.30, color: recess, params: recessParams
        )
        addRoundedBox(
            center: SIMD3<Float>(plateU * 0.505, plateY, plateZ + 0.001),
            size: SIMD3<Float>(0.186, 0.056, 0.005), roundness: 0.28, color: plateColor, params: plateParams
        )
        // Fold creases on the hit side: shallow ribs in the same cover colour.
        for k in 0..<3 {
            let fy = 0.040 - Float(k) * 0.042
            addBeam(
                SIMD3<Float>(0.16 * 0.505, fy, faceZ(0.16, fy) + 0.004),
                SIMD3<Float>(0.38 * 0.505, fy - 0.014, faceZ(0.38, fy - 0.014) + 0.004),
                width: 0.012, thickness: 0.008, color: cover * 0.70, params: coverParams
            )
        }
        // Short mounting tabs clip back into the body at the top edge.
        for fx in [Float(-0.34), Float(0.08)] {
            addBeam(
                SIMD3<Float>(fx * 0.505, 0.070, 0.030), SIMD3<Float>(fx * 0.505, 0.082, 0.008),
                width: 0.036, thickness: 0.020, color: steel * 0.65, params: steelParams
            )
        }
    }

    /// M34 cracked headlight: dark housing, two dull reflector bowls, a broken
    /// lens ring and separate angular glass shards. No chrome blob.
    mutating func addM34BrokenLamp() {
        let housing = SIMD3<Float>(0.035, 0.039, 0.047)
        let housingParams = SIMD4<Float>(0.16, 0.72, 0.0, 0.0)
        let black = SIMD3<Float>(0.012, 0.014, 0.018)
        let blackParams = SIMD4<Float>(0.05, 0.90, 0.0, 0.0)
        let reflector = SIMD3<Float>(0.20, 0.225, 0.26)
        let reflectorParams = SIMD4<Float>(0.55, 0.36, 0.0, 0.0)
        let lens = SIMD3<Float>(0.34, 0.40, 0.46)
        let lensParams = SIMD4<Float>(0.18, 0.22, 0.02, 0.0)
        // Housing and dark inner recess.
        addRoundedBox(
            center: SIMD3<Float>(0.0, 0.0, -0.004), size: SIMD3<Float>(0.82, 0.56, 0.18),
            roundness: 0.28, color: housing, params: housingParams
        )
        addRoundedBox(
            center: SIMD3<Float>(0.0, 0.0, 0.070), size: SIMD3<Float>(0.74, 0.48, 0.07),
            roundness: 0.20, color: black, params: blackParams
        )
        // Two reflector bowls behind the broken lens.
        for sx in [Float(-0.18), Float(0.19)] {
            addEllipsoid(
                center: SIMD3<Float>(sx, 0.02, 0.090), radii: SIMD3<Float>(0.16, 0.16, 0.055),
                rings: 6, sectors: 12, color: reflector, params: reflectorParams
            )
            addEllipsoid(
                center: SIMD3<Float>(sx, 0.02, 0.112), radii: SIMD3<Float>(0.060, 0.060, 0.018),
                rings: 5, sectors: 10, color: black * 1.8, params: blackParams
            )
        }
        // Broken lens outer frame: four thin edge strips around the housing.
        addBeam(SIMD3<Float>(-0.36, 0.24, 0.115), SIMD3<Float>(0.36, 0.24, 0.115), width: 0.030, thickness: 0.030, color: lens, params: lensParams)
        addBeam(SIMD3<Float>(-0.36, -0.24, 0.115), SIMD3<Float>(-0.06, -0.24, 0.115), width: 0.030, thickness: 0.030, color: lens, params: lensParams)
        addBeam(SIMD3<Float>(0.12, -0.24, 0.115), SIMD3<Float>(0.36, -0.24, 0.115), width: 0.030, thickness: 0.030, color: lens * 0.85, params: lensParams)
        // Angular surviving lens shards (left corner and upper edge).
        let shardA = SIMD3<Float>(0.60, 0.46, 0.60)
        let shardB = SIMD3<Float>(0.44, 0.50, 0.56)
        let shardC = SIMD3<Float>(0.36, 0.42, 0.50)
        let shardParams = SIMD4<Float>(0.10, 0.20, 0.03, 0.0)
        addM34Shard(
            SIMD3<Float>(-0.35, 0.21, 0.122), SIMD3<Float>(-0.22, 0.23, 0.126), SIMD3<Float>(-0.30, 0.10, 0.124),
            thickness: 0.016, color: shardA, params: shardParams
        )
        addM34Shard(
            SIMD3<Float>(-0.20, 0.22, 0.126), SIMD3<Float>(-0.07, 0.09, 0.124), SIMD3<Float>(-0.17, 0.06, 0.123),
            thickness: 0.015, color: shardB, params: shardParams
        )
        addM34Shard(
            SIMD3<Float>(-0.34, -0.20, 0.122), SIMD3<Float>(-0.20, -0.22, 0.122), SIMD3<Float>(-0.26, -0.08, 0.124),
            thickness: 0.014, color: shardC, params: shardParams
        )
        addM34Shard(
            SIMD3<Float>(0.20, 0.21, 0.122), SIMD3<Float>(0.34, 0.20, 0.122), SIMD3<Float>(0.29, 0.10, 0.124),
            thickness: 0.014, color: shardB * 0.92, params: shardParams
        )
        // Small dark fragment inside the opening: the broken lens hole.
        addM34Shard(
            SIMD3<Float>(-0.02, 0.04, 0.120), SIMD3<Float>(0.12, 0.07, 0.120), SIMD3<Float>(0.05, -0.06, 0.120),
            thickness: 0.010, color: black * 1.6, params: blackParams
        )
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
