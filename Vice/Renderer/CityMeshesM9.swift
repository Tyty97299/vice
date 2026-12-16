import Foundation
import simd

// M9 street decals and facade/street detail prototypes. All of these are
// shared, GPU-instanced prototypes appended after the M7 prototype range.

extension MeshBuilder {
    // MARK: - Decals (flag 18)

    mutating func addM9DecalCrosswalk() {
        // Six worn zebra bars (long along Z, spaced along X). Scaling the
        // prototype also gives dashes for lane markings.
        let params = SIMD4<Float>(0.0, 0.72, 0.0, 18.0)
        for index in 0..<6 {
            let x = -2.5 + Float(index) * 1.0
            let shade: Float = index % 2 == 0 ? 0.74 : 0.69
            let color = SIMD3<Float>(shade, shade * 0.985, shade * 0.93)
            addFlatQuad(
                x0: x - 0.27, x1: x + 0.27, zNear: 1.8, zFar: -1.8, y: 0.0,
                color: color, params: params
            )
            // A small dark wear patch breaks up each bar.
            let wearX = x + (index % 3 == 0 ? 0.11 : -0.09)
            addFlatQuad(
                x0: wearX - 0.13, x1: wearX + 0.13, zNear: 0.75 - Float(index % 2) * 0.9, zFar: 0.35 - Float(index % 2) * 0.9,
                y: 0.002, color: SIMD3<Float>(0.09, 0.095, 0.10), params: params
            )
        }
        // Worn stop line at the near edge.
        addFlatQuad(
            x0: -3.1, x1: 3.1, zNear: -2.05, zFar: -2.24, y: 0.001,
            color: SIMD3<Float>(0.66, 0.66, 0.61), params: params
        )
    }

    mutating func addM9DecalManhole() {
        let iron = SIMD4<Float>(0.72, 0.52, 0.0, 19.0)
        addPrism(
            sides: 18, radiusBottom: 0.44, radiusTop: 0.42, yBottom: 0.0, yTop: 0.016,
            color: SIMD3<Float>(0.075, 0.072, 0.068), params: iron
        )
        addPrism(
            sides: 16, radiusBottom: 0.33, radiusTop: 0.31, yBottom: 0.016, yTop: 0.022,
            color: SIMD3<Float>(0.11, 0.105, 0.10), params: iron
        )
        // Raised cross-hatch bars.
        for i in -2...2 {
            let offset = Float(i) * 0.13
            let half = sqrtf(max(0.085 - offset * offset * 0.55, 0.01))
            addBox(
                center: SIMD3<Float>(offset, 0.028, 0.0),
                size: SIMD3<Float>(0.035, 0.012, half * 2.2),
                color: SIMD3<Float>(0.045, 0.043, 0.04), params: iron
            )
            addBox(
                center: SIMD3<Float>(0.0, 0.028, offset),
                size: SIMD3<Float>(half * 2.2, 0.012, 0.035),
                color: SIMD3<Float>(0.045, 0.043, 0.04), params: iron
            )
        }
    }

    mutating func addM9DecalDrain() {
        let iron = SIMD4<Float>(0.65, 0.55, 0.0, 19.0)
        addBox(
            center: SIMD3<Float>(0, 0.012, 0), size: SIMD3<Float>(0.78, 0.024, 0.34),
            color: SIMD3<Float>(0.055, 0.055, 0.058), params: iron
        )
        for i in 0..<7 {
            let x = -0.30 + Float(i) * 0.10
            addBox(
                center: SIMD3<Float>(x, 0.026, 0), size: SIMD3<Float>(0.036, 0.014, 0.27),
                color: SIMD3<Float>(0.25, 0.25, 0.24), params: iron
            )
        }
        addBox(
            center: SIMD3<Float>(0, 0.021, 0.165), size: SIMD3<Float>(0.82, 0.02, 0.03),
            color: SIMD3<Float>(0.12, 0.12, 0.12), params: iron
        )
    }

    mutating func addM9DecalPatch() {
        let decal = SIMD4<Float>(0.0, 0.78, 0.0, 18.0)
        addFlatQuad(
            x0: -1.25, x1: 1.15, zNear: 1.75, zFar: -1.65, y: 0.0,
            color: SIMD3<Float>(0.033, 0.035, 0.039), params: decal
        )
        addFlatQuad(
            x0: -0.95, x1: 0.72, zNear: 0.85, zFar: -0.55, y: 0.002,
            color: SIMD3<Float>(0.028, 0.030, 0.034), params: decal
        )
        addFlatQuad(
            x0: -1.35, x1: 1.25, zNear: -1.55, zFar: -1.67, y: 0.003,
            color: SIMD3<Float>(0.015, 0.016, 0.019), params: decal
        )
        // Tar seam squiggle.
        for i in 0..<4 {
            let z0 = 1.45 - Float(i) * 0.82
            let z1 = z0 - 0.78
            let x = -0.85 + Float(i % 2) * 0.22
            addFlatQuad(
                x0: x - 0.045, x1: x + 0.045, zNear: z0, zFar: z1, y: 0.004,
                color: SIMD3<Float>(0.012, 0.012, 0.014), params: decal
            )
        }
    }

    mutating func addM9DecalStain() {
        let decal = SIMD4<Float>(0.0, 0.55, 0.0, 18.0)
        let dark = SIMD3<Float>(0.030, 0.028, 0.025)
        addFlatQuad(
            x0: -1.0, x1: 1.0, zNear: 1.0, zFar: -1.0, y: 0.0,
            color: SIMD3<Float>(0.105, 0.10, 0.092), params: decal
        )
        let rings: [(Float, Float, Float)] = [
            (0.82, 0.0, 0.0), (0.62, 0.08, 0.05), (0.45, -0.10, -0.06),
            (0.28, 0.06, -0.02), (0.16, -0.14, 0.08)
        ]
        for (index, ring) in rings.enumerated() {
            let r = ring.0
            let shade = dark * (1.0 - Float(index) * 0.12)
            addFlatQuad(
                x0: ring.1 - r, x1: ring.1 + r, zNear: ring.2 + r, zFar: ring.2 - r, y: 0.002 + Float(index) * 0.001,
                color: shade, params: decal
            )
        }
        // Small oily rainbow sheen.
        addFlatQuad(
            x0: -0.24, x1: 0.16, zNear: 0.12, zFar: -0.22, y: 0.010,
            color: SIMD3<Float>(0.09, 0.075, 0.10), params: decal
        )
    }

    // MARK: - Facade and street props

    mutating func addM9PropACUnit() {
        let metal = SIMD4<Float>(0.65, 0.42, 0.0, 19.0)
        let shell = SIMD3<Float>(0.58, 0.60, 0.55)
        addBox(
            center: SIMD3<Float>(0, 0.34, 0.18), size: SIMD3<Float>(0.92, 0.56, 0.34),
            color: shell, params: metal
        )
        // Fan grille on the front face.
        addEllipsoid(
            center: SIMD3<Float>(0.02, 0.34, 0.352), radii: SIMD3<Float>(0.21, 0.21, 0.02),
            rings: 6, sectors: 14, color: SIMD3<Float>(0.10, 0.105, 0.11), params: metal
        )
        for blade in 0..<4 {
            let angle = Float(blade) * Float.pi * 0.25 + 0.3
            let dx = cosf(angle) * 0.12
            let dy = sinf(angle) * 0.12
            addBox(
                center: SIMD3<Float>(0.02 + dx, 0.34 + dy, 0.368), size: SIMD3<Float>(0.08, 0.20, 0.015),
                color: SIMD3<Float>(0.22, 0.23, 0.24), params: metal
            )
        }
        // Side vents and mounting brackets.
        for i in 0..<4 {
            addBox(
                center: SIMD3<Float>(-0.30, 0.20 + Float(i) * 0.075, 0.352), size: SIMD3<Float>(0.20, 0.028, 0.012),
                color: SIMD3<Float>(0.16, 0.165, 0.17), params: metal
            )
        }
        for sx in [Float(-0.34), Float(0.34)] {
            addBox(
                center: SIMD3<Float>(sx, 0.02, 0.18), size: SIMD3<Float>(0.05, 0.05, 0.42),
                color: SIMD3<Float>(0.12, 0.12, 0.125), params: metal
            )
            addBox(
                center: SIMD3<Float>(sx, 0.17, 0.02), size: SIMD3<Float>(0.05, 0.36, 0.05),
                color: SIMD3<Float>(0.12, 0.12, 0.125), params: metal
            )
        }
        // Drip pipe running down the wall.
        addTrunkSegment(
            bottom: SIMD3<Float>(-0.44, -0.85, 0.08), top: SIMD3<Float>(-0.44, 0.10, 0.08),
            radiusBottom: 0.018, radiusTop: 0.018, sides: 6,
            color: SIMD3<Float>(0.15, 0.15, 0.16), params: metal
        )
    }

    mutating func addM9PropBalcony() {
        let concrete = SIMD4<Float>(0.0, 0.82, 0.0, 6.0)
        let iron = SIMD4<Float>(0.70, 0.40, 0.0, 19.0)
        let slab = SIMD3<Float>(0.42, 0.40, 0.37)
        addBox(
            center: SIMD3<Float>(0, 0.02, 0.55), size: SIMD3<Float>(2.15, 0.14, 1.12),
            color: slab, params: concrete
        )
        addBox(
            center: SIMD3<Float>(0, -0.06, 0.56), size: SIMD3<Float>(2.05, 0.08, 1.02),
            color: slab * 0.82, params: concrete
        )
        let rail = SIMD3<Float>(0.07, 0.075, 0.07)
        for x in [Float(-1.02), Float(0.0), Float(1.02)] {
            addBox(center: SIMD3<Float>(x, 0.58, 1.08), size: rail, color: slab * 0.9, params: concrete)
        }
        for z in [Float(0.42), Float(0.75)] {
            for x in [Float(-1.02), Float(1.02)] {
                addBox(center: SIMD3<Float>(x, 0.58, z), size: rail, color: slab * 0.9, params: concrete)
            }
        }
        // Top rails and slim iron balusters.
        addBox(center: SIMD3<Float>(0, 1.02, 1.08), size: SIMD3<Float>(2.14, 0.075, 0.09), color: slab, params: concrete)
        for x in [Float(-1.02), Float(1.02)] {
            addBox(center: SIMD3<Float>(x, 1.02, 0.57), size: SIMD3<Float>(0.09, 0.075, 1.08), color: slab, params: concrete)
            for z in [Float(0.38), Float(0.76)] {
                for i in 0..<5 {
                    let zz = z + 0.0
                    _ = i
                    addBox(center: SIMD3<Float>(x, 0.55, zz), size: SIMD3<Float>(0.028, 0.86, 0.028), color: SIMD3<Float>(0.08, 0.085, 0.09), params: iron)
                }
            }
        }
        for i in 0..<11 {
            let x = -0.95 + Float(i) * 0.19
            addBox(center: SIMD3<Float>(x, 0.58, 1.08), size: SIMD3<Float>(0.026, 0.84, 0.026), color: SIMD3<Float>(0.08, 0.085, 0.09), params: iron)
        }
        // Angle brackets below the slab.
        for x in [Float(-0.85), Float(0.85)] {
            addOrientedBox(
                center: SIMD3<Float>(x, -0.24, 0.20),
                axisX: SIMD3<Float>(1, 0, 0), axisY: SIMD3<Float>(0, 0.7071, 0.7071), axisZ: SIMD3<Float>(0, -0.7071, 0.7071),
                halfX: 0.035, halfY: 0.035, halfZ: 0.30, color: SIMD3<Float>(0.10, 0.10, 0.11), params: iron
            )
        }
        // A little box of plants on the slab.
        addBox(center: SIMD3<Float>(0.62, 0.22, 0.45), size: SIMD3<Float>(0.36, 0.26, 0.26), color: SIMD3<Float>(0.34, 0.13, 0.08), params: concrete)
        addEllipsoid(center: SIMD3<Float>(0.62, 0.45, 0.45), radii: SIMD3<Float>(0.24, 0.22, 0.20), rings: 5, sectors: 9, color: SIMD3<Float>(0.08, 0.26, 0.10), params: SIMD4<Float>(0.0, 0.68, 0.0, 14.0))
        // Small balcony table and chair.
        addPrism(sides: 8, radiusBottom: 0.20, radiusTop: 0.22, yBottom: 0.09, yTop: 0.56, color: SIMD3<Float>(0.20, 0.16, 0.13), params: concrete, originX: -0.48, originZ: 0.62)
        addBox(center: SIMD3<Float>(0.08, 0.36, 0.62), size: SIMD3<Float>(0.42, 0.06, 0.42), color: SIMD3<Float>(0.22, 0.18, 0.14), params: concrete)
        addBox(center: SIMD3<Float>(0.08, 0.66, 0.83), size: SIMD3<Float>(0.42, 0.44, 0.055), color: SIMD3<Float>(0.22, 0.18, 0.14), params: concrete)
    }

    mutating func addM9PropLaundry() {
        let cloth = SIMD4<Float>(0.0, 0.88, 0.0, 14.0)
        let metal = SIMD4<Float>(0.55, 0.45, 0.0, 19.0)
        // Line posts and sagging line.
        for x in [Float(-1.15), Float(1.15)] {
            addBox(center: SIMD3<Float>(x, 0.86, 0), size: SIMD3<Float>(0.045, 1.72, 0.045), color: SIMD3<Float>(0.18, 0.17, 0.16), params: metal)
            addBox(center: SIMD3<Float>(x, 0.05, 0), size: SIMD3<Float>(0.24, 0.09, 0.24), color: SIMD3<Float>(0.12, 0.12, 0.12), params: metal)
        }
        let lineColor = SIMD3<Float>(0.30, 0.29, 0.27)
        for segment in 0..<8 {
            let t0 = Float(segment) / 8.0
            let t1 = Float(segment + 1) / 8.0
            let x0 = -1.15 + t0 * 2.30
            let x1 = -1.15 + t1 * 2.30
            let y0 = 1.64 - 0.10 * sinf(t0 * Float.pi)
            let y1 = 1.64 - 0.10 * sinf(t1 * Float.pi)
            addTrunkSegment(
                bottom: SIMD3<Float>(x0, y0, 0), top: SIMD3<Float>(x1, y1, 0),
                radiusBottom: 0.012, radiusTop: 0.012, sides: 5, color: lineColor, params: metal
            )
        }
        // Hanging shirts, towels and trousers.
        let garments: [(Float, Float, SIMD3<Float>, Float)] = [
            (-0.82, 0.62, SIMD3<Float>(0.86, 0.24, 0.22), 0.48),
            (-0.38, 0.78, SIMD3<Float>(0.92, 0.90, 0.82), 0.42),
            (0.04, 0.55, SIMD3<Float>(0.24, 0.42, 0.68), 0.50),
            (0.50, 0.46, SIMD3<Float>(0.95, 0.74, 0.26), 0.44),
            (0.92, 0.60, SIMD3<Float>(0.30, 0.58, 0.46), 0.40)
        ]
        for (index, g) in garments.enumerated() {
            let x = g.0
            let top = 1.62 - 0.10 * sinf((x + 1.15) / 2.3 * Float.pi)
            let width = g.1
            let color = g.2
            let drop = g.3
            addBox(center: SIMD3<Float>(x, top - 0.035, 0.0), size: SIMD3<Float>(width * 0.95, 0.07, 0.035), color: color * 0.9, params: cloth)
            addQuad(
                SIMD3<Float>(x - width * 0.5, top - 0.07, 0.015),
                SIMD3<Float>(x + width * 0.5, top - 0.07, 0.015),
                SIMD3<Float>(x + width * 0.48, top - drop, 0.035),
                SIMD3<Float>(x - width * 0.48, top - drop, 0.035),
                normal: SIMD3<Float>(0, 0, 1), color: color, params: cloth
            )
            addQuad(
                SIMD3<Float>(x + width * 0.5, top - 0.07, -0.015),
                SIMD3<Float>(x - width * 0.5, top - 0.07, -0.015),
                SIMD3<Float>(x - width * 0.48, top - drop, -0.035),
                SIMD3<Float>(x + width * 0.48, top - drop, -0.035),
                normal: SIMD3<Float>(0, 0, -1), color: color * 0.85, params: cloth
            )
            // Sleeves on shirts.
            if index % 2 == 0 {
                for side in [Float(-1.0), Float(1.0)] {
                    addBox(
                        center: SIMD3<Float>(x + side * width * 0.62, top - 0.17, 0.0),
                        size: SIMD3<Float>(0.25, 0.22, 0.035), color: color, params: cloth
                    )
                }
            }
        }
    }

    mutating func addM9PropUtilityPole() {
        let wood = SIMD3<Float>(0.235, 0.17, 0.12)
        let woodParams = SIMD4<Float>(0.0, 0.86, 0.0, 0.0)
        let metal = SIMD4<Float>(0.55, 0.45, 0.0, 19.0)
        for baseX in [Float(-12.0), Float(12.0)] {
            addTrunkSegment(
                bottom: SIMD3<Float>(baseX, 0.0, 0.0), top: SIMD3<Float>(baseX, 7.15, 0.04),
                radiusBottom: 0.17, radiusTop: 0.095, sides: 9,
                color: wood, params: woodParams
            )
            addBox(center: SIMD3<Float>(baseX, 6.36, 0.03), size: SIMD3<Float>(0.16, 0.16, 2.15), color: wood * 0.82, params: woodParams)
            addBox(center: SIMD3<Float>(baseX, 6.78, 0.03), size: SIMD3<Float>(0.10, 0.10, 1.35), color: wood * 0.80, params: woodParams)
            addBox(center: SIMD3<Float>(baseX, 0.20, 0.0), size: SIMD3<Float>(0.42, 0.36, 0.42), color: SIMD3<Float>(0.20, 0.19, 0.17), params: woodParams)
            for z in [Float(-0.85), Float(0.0), Float(0.85)] {
                addPrism(sides: 8, radiusBottom: 0.055, radiusTop: 0.04, yBottom: 6.46, yTop: 6.60, color: SIMD3<Float>(0.70, 0.74, 0.72), params: SIMD4<Float>(0.1, 0.3, 0.0, 8.0), originX: baseX, originZ: 0.03 + z)
            }
        }
        // Three sagging wires between the pole pairs.
        let wireColor = SIMD3<Float>(0.030, 0.030, 0.036)
        let wireParams = SIMD4<Float>(0.35, 0.55, 0.0, 19.0)
        for z in [Float(-0.85), Float(0.0), Float(0.85)] {
            let segments = 10
            for segment in 0..<segments {
                let t0 = Float(segment) / Float(segments)
                let t1 = Float(segment + 1) / Float(segments)
                let x0 = -12.0 + t0 * 24.0
                let x1 = -12.0 + t1 * 24.0
                let y0 = 6.55 - 0.95 * sinf(t0 * Float.pi)
                let y1 = 6.55 - 0.95 * sinf(t1 * Float.pi)
                addTrunkSegment(
                    bottom: SIMD3<Float>(x0, y0, 0.03 + z), top: SIMD3<Float>(x1, y1, 0.03 + z),
                    radiusBottom: 0.020, radiusTop: 0.020, sides: 5,
                    color: wireColor, params: wireParams
                )
            }
        }
        // A small transformer can on one pole.
        addTrunkSegment(
            bottom: SIMD3<Float>(12.32, 5.45, 0.16), top: SIMD3<Float>(12.32, 5.95, 0.16),
            radiusBottom: 0.15, radiusTop: 0.15, sides: 10,
            color: SIMD3<Float>(0.34, 0.36, 0.36), params: metal
        )
    }

    mutating func addM9PropTrash() {
        let plastic = SIMD4<Float>(0.0, 0.58, 0.0, 14.0)
        let bags: [(SIMD3<Float>, Float, SIMD3<Float>)] = [
            (SIMD3<Float>(0.0, 0.31, 0.0), 0.34, SIMD3<Float>(0.035, 0.040, 0.042)),
            (SIMD3<Float>(0.38, 0.25, 0.12), 0.28, SIMD3<Float>(0.045, 0.052, 0.050)),
            (SIMD3<Float>(-0.26, 0.21, 0.22), 0.23, SIMD3<Float>(0.030, 0.034, 0.038))
        ]
        for bag in bags {
            addEllipsoid(
                center: bag.0, radii: SIMD3<Float>(bag.1, bag.1 * 0.95, bag.1 * 0.92),
                rings: 6, sectors: 10, color: bag.2, params: plastic
            )
            // Tied top knot.
            addEllipsoid(
                center: bag.0 + SIMD3<Float>(0, bag.1 * 0.92, 0),
                radii: SIMD3<Float>(bag.1 * 0.22, bag.1 * 0.20, bag.1 * 0.22),
                rings: 4, sectors: 7, color: bag.2 * 1.4, params: plastic
            )
        }
        // Flattened cardboard box under the pile.
        addBox(
            center: SIMD3<Float>(0.12, 0.035, -0.28), size: SIMD3<Float>(1.10, 0.07, 0.55),
            color: SIMD3<Float>(0.36, 0.27, 0.16), params: SIMD4<Float>(0.0, 0.88, 0.0, 14.0)
        )
        addBox(
            center: SIMD3<Float>(0.10, 0.085, -0.30), size: SIMD3<Float>(0.95, 0.035, 0.48),
            color: SIMD3<Float>(0.31, 0.23, 0.13), params: SIMD4<Float>(0.0, 0.90, 0.0, 14.0)
        )
    }

    mutating func addM9PropWiper() {
        let black = SIMD3<Float>(0.025, 0.026, 0.030)
        let rubber = SIMD4<Float>(0.20, 0.62, 0.0, 19.0)
        // Pivot hub.
        addPrism(sides: 8, radiusBottom: 0.035, radiusTop: 0.028, yBottom: 0.0, yTop: 0.04, color: black, params: rubber)
        // Arm from pivot toward +X.
        addBox(center: SIMD3<Float>(0.26, 0.024, 0.0), size: SIMD3<Float>(0.55, 0.028, 0.034), color: black, params: rubber)
        // Blade angled across the arm.
        addOrientedBox(
            center: SIMD3<Float>(0.52, 0.050, 0.0),
            axisX: SIMD3<Float>(0.985, 0, 0.17), axisY: SIMD3<Float>(0, 1, 0), axisZ: SIMD3<Float>(-0.17, 0, 0.985),
            halfX: 0.035, halfY: 0.028, halfZ: 0.30, color: SIMD3<Float>(0.045, 0.045, 0.05), params: rubber
        )
    }

    mutating func addM9PropSpray() {
        // Additive low-poly puff drawn by the translucent spray pipeline.
        let params = SIMD4<Float>(0.0, 1.0, 0.0, 22.0)
        let white = SIMD3<Float>(0.72, 0.76, 0.80)
        addEllipsoid(center: SIMD3<Float>(-0.28, 0.28, 0.0), radii: SIMD3<Float>(0.46, 0.30, 0.42), rings: 5, sectors: 9, color: white, params: params)
        addEllipsoid(center: SIMD3<Float>(0.18, 0.36, 0.0), radii: SIMD3<Float>(0.54, 0.38, 0.48), rings: 5, sectors: 9, color: white * 0.88, params: params)
        addEllipsoid(center: SIMD3<Float>(0.62, 0.42, 0.0), radii: SIMD3<Float>(0.42, 0.30, 0.38), rings: 4, sectors: 8, color: white * 0.76, params: params)
    }

    mutating func addM9PropNeonTube() {
        // Horizontal glass tube with emissive core, mounting clips and a
        // metal housing. Flag 17 lights up at night in meshFragment.
        let glow = SIMD4<Float>(0.0, 0.18, 6.5, 17.0)
        let housing = SIMD4<Float>(0.55, 0.42, 0.0, 19.0)
        let neon = SIMD3<Float>(1.0, 0.34, 0.52)
        addTrunkSegment(
            bottom: SIMD3<Float>(-0.82, 0.0, 0.0), top: SIMD3<Float>(0.82, 0.0, 0.0),
            radiusBottom: 0.050, radiusTop: 0.050, sides: 10, color: neon, params: glow
        )
        // Bright inner core reads as a white-hot centre under bloom.
        addTrunkSegment(
            bottom: SIMD3<Float>(-0.78, 0.0, 0.0), top: SIMD3<Float>(0.78, 0.0, 0.0),
            radiusBottom: 0.022, radiusTop: 0.022, sides: 8,
            color: SIMD3<Float>(1.0, 0.72, 0.82), params: SIMD4<Float>(0.0, 0.12, 9.0, 17.0)
        )
        addBox(center: SIMD3<Float>(0, 0.0, -0.075), size: SIMD3<Float>(1.76, 0.085, 0.055), color: SIMD3<Float>(0.075, 0.075, 0.08), params: housing)
        for x in [Float(-0.62), Float(0.0), Float(0.62)] {
            addBox(center: SIMD3<Float>(x, 0.0, -0.045), size: SIMD3<Float>(0.055, 0.15, 0.085), color: SIMD3<Float>(0.10, 0.10, 0.11), params: housing)
        }
        // Short cable drop from the left clip.
        addTrunkSegment(
            bottom: SIMD3<Float>(-0.66, -0.06, -0.08), top: SIMD3<Float>(-0.66, -0.46, -0.08),
            radiusBottom: 0.016, radiusTop: 0.016, sides: 5,
            color: SIMD3<Float>(0.035, 0.035, 0.04), params: housing
        )
    }
}
