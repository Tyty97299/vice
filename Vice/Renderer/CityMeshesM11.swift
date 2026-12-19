import Foundation
import simd

// M11 meshes: new car tops (van, buggy), the motorcycle with rider and the
// pooled damage, tire effect, lamp and repair prototypes. All geometry is
// code-built and shares the existing instanced renderer.

extension MeshBuilder {
    // MARK: - M11 new car bodies

    mutating func addM11VanTop(car: M5CarBuild) {
        let zNose = car.zHull
        let hw = car.hw
        let belt = car.belt
        let glassParams = car.glassParams
        let dark = car.dark
        let darkParams = car.darkParams
        let chrome = car.chrome
        let chromeParams = car.chromeParams
        // M35: lower cargo body with a full-length M35 closed roof shell
        // (crowned skin, roof rails, headers and lining), raked windshield,
        // curved pillars and flush side glazing. No open box top.
        let yBelt = belt + 0.43
        let yRoof = belt + 0.84
        let wB = hw * 0.89
        let wT = hw * 0.82
        addRoundedBox(
            center: SIMD3<Float>(0, belt + 0.20, -zNose * 0.04),
            size: SIMD3<Float>(hw * 1.76, 0.52, zNose * 1.70), roundness: 0.22,
            color: car.paint, params: car.paintParams
        )
        let zFront = zNose * 0.90
        let zRear = -zNose * 0.86
        let zFT = zNose * 0.66
        let zRT = -zNose * 0.84
        addM35RoofShell(car: car, zFT: zFT, zRT: zRT, wT: wT, yRoof: yRoof, yBelt: yBelt)

        // Curved windshield flush between the A pillars.
        let frontTop = M35RoofRules.roofPoint(
            u: 0.0, t: 1.0, zFT: zFT, zRT: zRT, wT: wT, yRoof: yRoof, L: car.L, variant: car.dented
        )
        let vanGlass = car.glass + (car.paint - car.glass) * 0.15
        var ws = [[SIMD3<Float>]]()
        for i in 0..<5 {
            let v = Float(i) / 4.0
            var row: [SIMD3<Float>] = []
            for j in 0..<9 {
                let xf = Float(j) / 8.0 * 2.0 - 1.0
                let bow = 1.0 - xf * xf
                let x = xf * (wB * 0.92 * (1.0 - v) + wT * 0.92 * v)
                let yBase = yBelt + 0.014
                let yTop = frontTop.y - 0.014
                let y = yBase + (yTop - yBase) * v + 0.024 * bow * sinf(Float.pi * v)
                let z = (zFront - 0.010) + ((zFT + 0.006) - (zFront - 0.010)) * v
                    + 0.030 * bow * (1.0 - 0.4 * v)
                row.append(SIMD3<Float>(x, y, z))
            }
            ws.append(row)
        }
        addM32Grid(ws, color: vanGlass, params: glassParams, hint: simd_normalize(SIMD3<Float>(0, 0.45, 1)))
        addBeam(
            SIMD3<Float>(-wT * 0.92, frontTop.y - 0.012, zFT + 0.004),
            SIMD3<Float>(wT * 0.92, frontTop.y - 0.012, zFT + 0.004),
            width: 0.034, thickness: 0.040, color: car.paint, params: car.paintParams
        )

        // Curved A/C pillars and flush side glazing in three bays.
        let rearTop = M35RoofRules.roofPoint(
            u: 0.0, t: 0.0, zFT: zFT, zRT: zRT, wT: wT, yRoof: yRoof, L: car.L, variant: car.dented
        )
        let beltFrontZ = zFront - 0.035
        let beltRearZ = zRear + 0.040
        let roofFrontZ = zFT + 0.040
        let roofRearZ = zRT - 0.040
        let paneEdges: [(Float, Float)] = [(0.025, 0.305), (0.345, 0.595), (0.635, 0.965)]
        for side in [Float(-1.0), Float(1.0)] {
            addM35Pillar(
                car: car, side: side,
                base: SIMD3<Float>(side * (wB + 0.008), yBelt + 0.004, beltFrontZ + 0.006),
                top: SIMD3<Float>(side * wT * 0.985, frontTop.y - 0.006, zFT + 0.002),
                baseWidth: 0.086, topWidth: 0.092, baseThick: 0.046, topThick: 0.034, bow: 0.008
            )
            addM35Pillar(
                car: car, side: side,
                base: SIMD3<Float>(side * (wB + 0.008), yBelt + 0.004, beltRearZ - 0.004),
                top: SIMD3<Float>(side * wT * 0.985, rearTop.y - 0.006, zRT - 0.002),
                baseWidth: 0.098, topWidth: 0.104, baseThick: 0.050, topThick: 0.038, bow: 0.006
            )
            for bf in [Float(0.325), Float(0.615)] {
                let bBase = SIMD3<Float>(
                    side * (wB + 0.006), yBelt + 0.010,
                    beltFrontZ + (beltRearZ - beltFrontZ) * bf
                )
                let bTop = SIMD3<Float>(
                    side * wT * 0.985, yRoof + 0.004,
                    roofFrontZ + (roofRearZ - roofFrontZ) * bf
                )
                addM35Pillar(
                    car: car, side: side, base: bBase, top: bTop,
                    baseWidth: 0.062, topWidth: 0.070, baseThick: 0.040, topThick: 0.030, bow: 0.003
                )
            }
            for (u0, u1) in paneEdges {
                var pane = [[SIMD3<Float>]]()
                let rows = 4
                let cols = 6
                for i in 0..<rows {
                    let v = Float(i) / Float(rows - 1)
                    var row: [SIMD3<Float>] = []
                    for j in 0..<cols {
                        let u = u0 + (u1 - u0) * Float(j) / Float(cols - 1)
                        let zb = beltFrontZ + (beltRearZ - beltFrontZ) * u
                        let zt = roofFrontZ + (roofRearZ - roofFrontZ) * u
                        let z = zb + (zt - zb) * v
                        let edgeScale = M35RoofRules.roofScale(t: 1.0 - u)
                        let yb = yBelt + 0.014
                        let yt = yRoof + 0.002
                        let y = yb + (yt - yb) * v
                        let xBase = wB * 0.985 + (wT * edgeScale - wB * 0.985) * v
                        let bow = sinf(Float.pi * min(max((u - u0) / max(u1 - u0, 0.001), 0.0), 1.0))
                            * sinf(Float.pi * v)
                        row.append(SIMD3<Float>(side * (xBase + 0.002 + 0.003 * bow), y, z))
                    }
                    pane.append(row)
                }
                addM32Grid(pane, color: vanGlass, params: glassParams, hint: SIMD3<Float>(side, 0.18, 0.0))
            }
            // Slim belt and roof rail seals.
            addBeam(
                SIMD3<Float>(side * (wB + 0.004), yBelt + 0.012, beltFrontZ + 0.010),
                SIMD3<Float>(side * (wB + 0.004), yBelt + 0.012, beltRearZ - 0.010),
                width: 0.018, thickness: 0.012, color: dark, params: darkParams
            )
            addBeam(
                SIMD3<Float>(side * (wT * 0.985 + 0.003), frontTop.y - 0.010, zFT - 0.010),
                SIMD3<Float>(side * (wT * 0.985 + 0.003), rearTop.y - 0.010, zRT + 0.010),
                width: 0.016, thickness: 0.012, color: dark, params: darkParams
            )
            // Chrome side rub strip and roof rack rail.
            addRoundedBox(
                center: SIMD3<Float>(side * (hw * 0.885 + 0.004), belt - 0.020, -zNose * 0.04),
                size: SIMD3<Float>(0.020, 0.040, zNose * 1.56), roundness: 0.4,
                color: chrome, params: chromeParams
            )
            addBeam(
                SIMD3<Float>(side * wT * 0.80, yRoof + 0.020, zFT - 0.16),
                SIMD3<Float>(side * wT * 0.80, yRoof + 0.020, zRT + 0.16),
                width: 0.036, thickness: 0.030, color: chrome, params: chromeParams
            )
        }

        // Rear doors with inset window and seam.
        addRoundedBox(
            center: SIMD3<Float>(0, belt + 0.575, -zNose * 0.862),
            size: SIMD3<Float>(hw * 1.72, 0.44, 0.050), roundness: 0.22,
            color: car.paint, params: car.paintParams
        )
        addRoundedBox(
            center: SIMD3<Float>(0, belt + 0.665, -zNose * 0.886),
            size: SIMD3<Float>(hw * 1.18, 0.245, 0.024), roundness: 0.26,
            color: vanGlass, params: glassParams
        )
        addBox(
            center: SIMD3<Float>(0, belt + 0.575, -zNose * 0.890),
            size: SIMD3<Float>(0.032, 0.42, 0.018),
            color: dark, params: darkParams
        )
        // Rear door handles.
        for side in [Float(-1.0), Float(1.0)] {
            addRoundedBox(
                center: SIMD3<Float>(side * hw * 0.16, belt + 0.46, -zNose * 0.892),
                size: SIMD3<Float>(0.12, 0.035, 0.03), roundness: 0.5,
                color: chrome, params: chromeParams
            )
        }
        // Rear ladder on the tailgate.
        for side in [Float(-1.0), Float(0.0), Float(1.0)] {
            addBeam(
                SIMD3<Float>(side * hw * 0.42, belt + 0.36, -zNose * 0.905),
                SIMD3<Float>(side * hw * 0.42, belt + 0.72, -zNose * 0.905),
                width: 0.028, thickness: 0.028, color: dark, params: darkParams
            )
        }
        for rung in 0..<2 {
            let y = belt + 0.44 + Float(rung) * 0.16
            addBeam(
                SIMD3<Float>(-hw * 0.42, y, -zNose * 0.905),
                SIMD3<Float>(hw * 0.42, y, -zNose * 0.905),
                width: 0.026, thickness: 0.026, color: chrome, params: chromeParams
            )
        }
    }

    mutating func addM11BuggyTop(car: M5CarBuild) {
        let zNose = car.zHull
        let hw = car.hw
        let belt = car.belt
        let glassParams = SIMD4<Float>(0.88, 0.05, 0.0, 8.0)
        let leather = car.leather
        let leatherParams = car.leatherParams
        // Open cockpit tub and dashboard.
        addRoundedBox(
            center: SIMD3<Float>(0, belt + 0.01, -zNose * 0.16),
            size: SIMD3<Float>(hw * 1.52, 0.09, zNose * 1.06), roundness: 0.30,
            color: car.dark, params: car.darkParams
        )
        addRoundedBox(
            center: SIMD3<Float>(0, belt + 0.10, zNose * 0.27),
            size: SIMD3<Float>(hw * 1.44, 0.16, 0.20), roundness: 0.36,
            color: car.dark, params: car.darkParams
        )
        // Two bucket seats.
        for side in [Float(-1.0), Float(1.0)] {
            addRoundedBox(
                center: SIMD3<Float>(side * hw * 0.34, belt + 0.15, -zNose * 0.28),
                size: SIMD3<Float>(hw * 0.52, 0.16, 0.46), roundness: 0.40,
                color: leather, params: leatherParams
            )
            addRoundedBox(
                center: SIMD3<Float>(side * hw * 0.34, belt + 0.38, -zNose * 0.50),
                size: SIMD3<Float>(hw * 0.52, 0.46, 0.14), roundness: 0.36,
                color: leather, params: leatherParams
            )
        }
        // Chrome roll cage.
        let barColor = car.chrome
        let barParams = car.chromeParams
        for side in [Float(-1.0), Float(1.0)] {
            let xRear = side * hw * 0.74
            let xFront = side * hw * 0.62
            addBeam(
                SIMD3<Float>(xRear, belt + 0.02, -zNose * 0.58),
                SIMD3<Float>(xRear, belt + 0.56, -zNose * 0.36),
                width: 0.055, thickness: 0.055, color: barColor, params: barParams
            )
            addBeam(
                SIMD3<Float>(xRear, belt + 0.56, -zNose * 0.36),
                SIMD3<Float>(xFront, belt + 0.50, zNose * 0.16),
                width: 0.055, thickness: 0.055, color: barColor, params: barParams
            )
            addBeam(
                SIMD3<Float>(xFront, belt + 0.50, zNose * 0.16),
                SIMD3<Float>(side * hw * 0.74, belt + 0.02, zNose * 0.34),
                width: 0.050, thickness: 0.050, color: barColor, params: barParams
            )
        }
        addBeam(
            SIMD3<Float>(-hw * 0.74, belt + 0.56, -zNose * 0.36),
            SIMD3<Float>(hw * 0.74, belt + 0.56, -zNose * 0.36),
            width: 0.058, thickness: 0.058, color: barColor, params: barParams
        )
        addBeam(
            SIMD3<Float>(-hw * 0.62, belt + 0.50, zNose * 0.16),
            SIMD3<Float>(hw * 0.62, belt + 0.50, zNose * 0.16),
            width: 0.052, thickness: 0.052, color: barColor, params: barParams
        )
        // Small angled windscreen.
        let wb = belt + 0.06
        let wt = belt + 0.48
        addCarAutoQuad(
            SIMD3<Float>(-hw * 0.78, wb, zNose * 0.52),
            SIMD3<Float>(hw * 0.78, wb, zNose * 0.52),
            SIMD3<Float>(hw * 0.66, wt, zNose * 0.25),
            SIMD3<Float>(-hw * 0.66, wt, zNose * 0.25),
            color: car.glass, params: glassParams
        )
        for side in [Float(-1.0), Float(1.0)] {
            addBeam(
                SIMD3<Float>(side * hw * 0.78, wb, zNose * 0.52),
                SIMD3<Float>(side * hw * 0.66, wt, zNose * 0.25),
                width: 0.045, thickness: 0.045, color: car.dark, params: car.darkParams
            )
        }
        // Spare wheel bolted to the rear cage.
        addEllipsoid(
            center: SIMD3<Float>(0, belt + 0.14, -(zNose + 0.03)),
            radii: SIMD3<Float>(0.32, 0.32, 0.11), rings: 9, sectors: 16,
            color: SIMD3<Float>(0.025, 0.027, 0.030), params: SIMD4<Float>(0.05, 0.82, 0.0, 0.0)
        )
        addEllipsoid(
            center: SIMD3<Float>(0, belt + 0.14, -(zNose + 0.085)),
            radii: SIMD3<Float>(0.17, 0.17, 0.065), rings: 8, sectors: 14,
            color: car.chrome, params: car.chromeParams
        )
        // Whip flag pole for a beach-buggy silhouette.
        addBeam(
            SIMD3<Float>(-hw * 0.74, belt + 0.56, -zNose * 0.36),
            SIMD3<Float>(-hw * 0.80, belt + 1.02, -zNose * 0.62),
            width: 0.025, thickness: 0.025, color: car.dark, params: car.darkParams
        )
        addBox(
            center: SIMD3<Float>(-hw * 0.82, belt + 0.93, -zNose * 0.60),
            size: SIMD3<Float>(0.26, 0.16, 0.015),
            color: SIMD3<Float>(0.95, 0.22, 0.08), params: SIMD4<Float>(0.10, 0.50, 0.0, 0.0)
        )
    }

    // MARK: - M11 motorcycle with rider

    mutating func addM11Motorcycle() {
        let def = CarCatalog.motorcycle
        let R = def.wheelRadius
        let tyre = SIMD3<Float>(0.020, 0.022, 0.026)
        let tyreParams = SIMD4<Float>(0.02, 0.86, 0.0, 0.0)
        let rim = SIMD3<Float>(0.72, 0.74, 0.78)
        let chromeParams = SIMD4<Float>(0.95, 0.10, 0.0, 0.0)
        let dark = SIMD3<Float>(0.030, 0.032, 0.038)
        let darkParams = SIMD4<Float>(0.20, 0.56, 0.0, 0.0)
        let paint = SIMD3<Float>(0.82, 0.10, 0.08)
        let paintParams = SIMD4<Float>(0.62, 0.18, 0.0, 0.0)
        let paint2 = SIMD3<Float>(0.86, 0.32, 0.06)
        let paint2Params = SIMD4<Float>(0.55, 0.22, 0.0, 0.0)
        let leather = SIMD3<Float>(0.10, 0.085, 0.075)
        let leatherParams = SIMD4<Float>(0.0, 0.62, 0.0, 0.0)
        let jacket = SIMD3<Float>(0.055, 0.16, 0.22)
        let jacketParams = SIMD4<Float>(0.05, 0.70, 0.0, 0.0)
        let skin = SIMD3<Float>(0.66, 0.45, 0.32)
        let skinParams = SIMD4<Float>(0.0, 0.60, 0.0, 0.0)
        let glassParams = SIMD4<Float>(0.88, 0.05, 0.0, 8.0)

        // Front and rear wheels (axis along X, like the car wheel).
        for axleZ in [Float(0.72), Float(-0.72)] {
            addEllipsoid(
                center: SIMD3<Float>(0, R, axleZ), radii: SIMD3<Float>(0.085, R, R),
                rings: 12, sectors: 20, color: tyre, params: tyreParams
            )
            addEllipsoid(
                center: SIMD3<Float>(0, R, axleZ), radii: SIMD3<Float>(0.095, R * 0.55, R * 0.55),
                rings: 9, sectors: 16, color: rim, params: chromeParams
            )
            addBox(
                center: SIMD3<Float>(0, R, axleZ),
                size: SIMD3<Float>(0.18, R * 0.14, R * 1.08),
                color: rim, params: chromeParams
            )
            addBox(
                center: SIMD3<Float>(0, R, axleZ),
                size: SIMD3<Float>(0.18, R * 1.08, R * 0.14),
                color: rim, params: chromeParams
            )
        }
        // Forks and fenders.
        for side in [Float(-1.0), Float(1.0)] {
            addBeam(
                SIMD3<Float>(side * 0.085, R + 0.48, 0.50),
                SIMD3<Float>(side * 0.085, R, 0.72),
                width: 0.040, thickness: 0.040, color: rim, params: chromeParams
            )
        }
        addEllipsoid(
            center: SIMD3<Float>(0, R * 1.78, 0.72), radii: SIMD3<Float>(0.085, 0.065, 0.30),
            rings: 7, sectors: 14, color: paint, params: paintParams
        )
        addEllipsoid(
            center: SIMD3<Float>(0, R * 1.72, -0.72), radii: SIMD3<Float>(0.085, 0.055, 0.26),
            rings: 7, sectors: 14, color: paint, params: paintParams
        )
        // Engine block and frame spine.
        addRoundedBox(
            center: SIMD3<Float>(0, R + 0.16, 0.04),
            size: SIMD3<Float>(0.28, 0.30, 0.46), roundness: 0.32,
            color: SIMD3<Float>(0.26, 0.27, 0.30), params: SIMD4<Float>(0.80, 0.34, 0.0, 0.0)
        )
        addBeam(
            SIMD3<Float>(0, R + 0.30, 0.50), SIMD3<Float>(0, R + 0.38, -0.42),
            width: 0.060, thickness: 0.060, color: dark, params: darkParams
        )
        addBeam(
            SIMD3<Float>(0, R + 0.10, 0.18), SIMD3<Float>(0, R + 0.22, -0.62),
            width: 0.050, thickness: 0.050, color: dark, params: darkParams
        )
        // Swingarm and exhausts.
        for side in [Float(-1.0), Float(1.0)] {
            addBeam(
                SIMD3<Float>(side * 0.11, R + 0.08, -0.08),
                SIMD3<Float>(side * 0.095, R + 0.04, -0.72),
                width: 0.045, thickness: 0.040, color: dark, params: darkParams
            )
            addBeam(
                SIMD3<Float>(side * 0.165, R + 0.10, 0.22),
                SIMD3<Float>(side * 0.185, R + 0.16, -0.78),
                width: 0.060, thickness: 0.060, color: rim, params: chromeParams
            )
            addEllipsoid(
                center: SIMD3<Float>(side * 0.19, R + 0.17, -0.80),
                radii: SIMD3<Float>(0.045, 0.045, 0.12), rings: 6, sectors: 10,
                color: dark, params: darkParams
            )
        }
        // Fuel tank and seat.
        addEllipsoid(
            center: SIMD3<Float>(0, R + 0.46, 0.16), radii: SIMD3<Float>(0.175, 0.155, 0.34),
            rings: 10, sectors: 18, color: paint2, params: paint2Params
        )
        addRoundedBox(
            center: SIMD3<Float>(0, R + 0.48, -0.32),
            size: SIMD3<Float>(0.26, 0.085, 0.46), roundness: 0.45,
            color: leather, params: leatherParams
        )
        // Handlebar, grips and mirrors.
        addBeam(
            SIMD3<Float>(-0.36, R + 0.62, 0.42), SIMD3<Float>(0.36, R + 0.62, 0.42),
            width: 0.035, thickness: 0.035, color: dark, params: darkParams
        )
        for side in [Float(-1.0), Float(1.0)] {
            addBeam(
                SIMD3<Float>(side * 0.26, R + 0.62, 0.42),
                SIMD3<Float>(side * 0.34, R + 0.80, 0.36),
                width: 0.018, thickness: 0.018, color: dark, params: darkParams
            )
            addEllipsoid(
                center: SIMD3<Float>(side * 0.35, R + 0.82, 0.35),
                radii: SIMD3<Float>(0.055, 0.045, 0.018), rings: 6, sectors: 10,
                color: rim, params: chromeParams
            )
        }
        // Headlight and taillight shells.
        addEllipsoid(
            center: SIMD3<Float>(0, R + 0.47, 0.56), radii: SIMD3<Float>(0.105, 0.105, 0.09),
            rings: 8, sectors: 14, color: SIMD3<Float>(0.92, 0.86, 0.70), params: SIMD4<Float>(0.60, 0.10, 8.0, 0.0)
        )
        addEllipsoid(
            center: SIMD3<Float>(0, R + 0.43, -0.62), radii: SIMD3<Float>(0.070, 0.050, 0.055),
            rings: 7, sectors: 12, color: SIMD3<Float>(0.70, 0.06, 0.05), params: glassParams
        )
        // Small fly screen.
        addCarAutoQuad(
            SIMD3<Float>(-0.15, R + 0.60, 0.54), SIMD3<Float>(0.15, R + 0.60, 0.54),
            SIMD3<Float>(0.12, R + 0.82, 0.42), SIMD3<Float>(-0.12, R + 0.82, 0.42),
            color: SIMD3<Float>(0.02, 0.035, 0.05), params: glassParams
        )

        // Rider: leaning-ready posture with helmet, jacket, arms and legs.
        addRoundedBox(
            center: SIMD3<Float>(0, R + 0.92, -0.16),
            size: SIMD3<Float>(0.32, 0.50, 0.26), roundness: 0.42,
            color: jacket, params: jacketParams
        )
        addRoundedBox(
            center: SIMD3<Float>(0, R + 0.72, -0.26),
            size: SIMD3<Float>(0.28, 0.20, 0.24), roundness: 0.42,
            color: leather, params: leatherParams
        )
        addEllipsoid(
            center: SIMD3<Float>(0, R + 1.28, -0.04),
            radii: SIMD3<Float>(0.145, 0.155, 0.155), rings: 10, sectors: 16,
            color: paint, params: paintParams
        )
        addEllipsoid(
            center: SIMD3<Float>(0, R + 1.27, 0.075),
            radii: SIMD3<Float>(0.105, 0.070, 0.085), rings: 7, sectors: 12,
            color: SIMD3<Float>(0.025, 0.030, 0.038), params: SIMD4<Float>(0.90, 0.05, 0.0, 8.0)
        )
        for side in [Float(-1.0), Float(1.0)] {
            let shoulder = SIMD3<Float>(side * 0.20, R + 1.06, -0.10)
            let elbow = SIMD3<Float>(side * 0.30, R + 0.83, 0.16)
            let grip = SIMD3<Float>(side * 0.31, R + 0.64, 0.41)
            addBeam(shoulder, elbow, width: 0.090, thickness: 0.090, color: jacket, params: jacketParams)
            addBeam(elbow, grip, width: 0.080, thickness: 0.080, color: jacket, params: jacketParams)
            addEllipsoid(
                center: SIMD3<Float>(side * 0.21, R + 1.06, -0.10),
                radii: SIMD3<Float>(0.085, 0.085, 0.085), rings: 7, sectors: 12,
                color: jacket, params: jacketParams
            )
            addEllipsoid(
                center: grip, radii: SIMD3<Float>(0.055, 0.055, 0.055), rings: 6, sectors: 10,
                color: leather, params: leatherParams
            )
            let hip = SIMD3<Float>(side * 0.14, R + 0.68, -0.26)
            let knee = SIMD3<Float>(side * 0.27, R + 0.52, 0.06)
            let boot = SIMD3<Float>(side * 0.24, R + 0.18, -0.02)
            addBeam(hip, knee, width: 0.110, thickness: 0.110, color: leather, params: leatherParams)
            addBeam(knee, boot, width: 0.095, thickness: 0.095, color: leather, params: leatherParams)
            addEllipsoid(
                center: knee, radii: SIMD3<Float>(0.075, 0.075, 0.075), rings: 7, sectors: 12,
                color: leather, params: leatherParams
            )
            addRoundedBox(
                center: SIMD3<Float>(side * 0.24, R + 0.12, 0.04),
                size: SIMD3<Float>(0.10, 0.10, 0.24), roundness: 0.42,
                color: dark, params: darkParams
            )
        }
        // Rider neck.
        addEllipsoid(
            center: SIMD3<Float>(0, R + 1.14, -0.08),
            radii: SIMD3<Float>(0.065, 0.09, 0.065), rings: 6, sectors: 10,
            color: skin, params: skinParams
        )
    }

    // MARK: - M11 pooled damage and effect meshes

    /// Crumpled dent unit. Renderer scales and places it on body panels.
    mutating func addM11Dent() {
        // M31: localized crumpled panel.
        // M32: smooth concave dent bowl with a graded dark primer centre and
        // a thin raised creased rim ring. No star ridges or crossing beams.
        // M33: pass 3 turns the dent into a single low matte shadow patch with
        // a slight convex crown that always sits above the panel, irregular
        // outline and no mirror bowl, so roof and hood damage reads as pressed
        // metal shadow instead of a chrome rim or round stickers.
        // M30: small localized impact dent
        // M30 history marker: radii: SIMD3<Float>(0.34, 0.24, 0.34)
        let primer = SIMD3<Float>(0.018, 0.020, 0.024)
        let edgeColor = SIMD3<Float>(0.082, 0.087, 0.100)
        let primerParams = SIMD4<Float>(0.0, 0.94, 0.0, 0.0)
        let edgeParams = SIMD4<Float>(0.0, 0.96, 0.0, 0.0)
        let rx: Float = 0.33
        let rz: Float = 0.28
        let crown: Float = 0.030
        let segments = 32
        // Ring radii as a fraction of the dent radius, centre first.
        let ringFracs: [Float] = [0.0, 0.12, 0.26, 0.42, 0.58, 0.72, 0.84, 0.93, 1.0]
        func domeY(_ r: Float) -> Float {
            let rr = min(max(r, 0.0), 1.0)
            return crown * (1.0 - rr * rr)
        }
        func domeSlope(_ r: Float) -> Float {
            let rr = min(max(r, 0.0), 1.0)
            return -2.0 * crown * rr
        }
        func colorFor(_ r: Float) -> (SIMD3<Float>, SIMD4<Float>) {
            let t = min(max(r, 0.0), 1.0)
            let tt = t * t * (3.0 - 2.0 * t)
            return (primer * (1.0 - tt) + edgeColor * tt, primerParams * (1.0 - tt) + edgeParams * tt)
        }
        var grid: [[UInt32]] = []
        for fi in 0..<ringFracs.count {
            let f = ringFracs[fi]
            var row: [UInt32] = []
            for j in 0..<segments {
                let angle = Float(j) * (2.0 * Float.pi / Float(segments))
                let cx = cosf(angle)
                let cz = sinf(angle)
                // Irregular pressed-metal outline instead of a perfect oval.
                let shape = 1.0 + 0.085 * cosf(3.0 * angle + 0.6) + 0.045 * sinf(2.0 * angle - 0.3)
                let x = cx * rx * f * shape
                let z = cz * rz * f * shape
                let y = domeY(f)
                let slope = domeSlope(f)
                var n = SIMD3<Float>(-cx * slope, 1.0, -cz * slope)
                n = simd_normalize(n)
                let (col, par) = colorFor(f)
                row.append(addLoftVertex(SIMD3<Float>(x, y, z), normal: n, color: col, params: par))
            }
            grid.append(row)
        }
        // Centre fan.
        let c0 = grid[0][0]
        for j in 0..<segments {
            let j1 = (j + 1) % segments
            addTriangle(c0, grid[1][j1], grid[1][j])
        }
        // Smooth rings from the centre to the rim.
        for fi in 1..<(grid.count - 1) {
            for j in 0..<segments {
                let j1 = (j + 1) % segments
                let a = grid[fi][j]
                let b = grid[fi][j1]
                let c = grid[fi + 1][j1]
                let d = grid[fi + 1][j]
                addTriangle(a, b, c)
                addTriangle(a, c, d)
            }
        }
        // M30 history marker: Bare primer scratches catching the light across the dent.
    }

    mutating func addM11GlassCrack() {
        let line = SIMD3<Float>(0.72, 0.80, 0.86)
        let params = SIMD4<Float>(0.25, 0.12, 0.0, 8.0)
        for index in 0..<9 {
            let angle = Float(index) * 0.70 + 0.2
            let inner = SIMD3<Float>(cosf(angle) * 0.12, sinf(angle) * 0.12, 0)
            let outer = SIMD3<Float>(cosf(angle) * (0.42 + Float(index % 3) * 0.09), sinf(angle) * (0.42 + Float(index % 3) * 0.09), 0)
            addBeam(inner, outer, width: 0.020, thickness: 0.012, color: line, params: params)
        }
        // Concentric ring segments.
        for ring in 0..<2 {
            let radius: Float = ring == 0 ? 0.22 : 0.36
            for step in 0..<5 {
                let a0 = Float(step) * 1.256 + Float(ring) * 0.3
                let a1 = a0 + 0.55
                addBeam(
                    SIMD3<Float>(cosf(a0) * radius, sinf(a0) * radius, 0),
                    SIMD3<Float>(cosf(a1) * radius, sinf(a1) * radius, 0),
                    width: 0.015, thickness: 0.012, color: line, params: params
                )
            }
        }
    }

    mutating func addM11GlassShattered() {
        let hole = SIMD3<Float>(0.016, 0.020, 0.026)
        let params = SIMD4<Float>(0.25, 0.10, 0.0, 8.0)
        addBox(center: SIMD3<Float>(0, 0, 0), size: SIMD3<Float>(0.03, 0.72, 0.84), color: hole, params: params)
        let shard = SIMD3<Float>(0.48, 0.60, 0.68)
        for index in 0..<8 {
            let angle = Float(index) * 0.785 + 0.15
            let r0: Float = 0.28
            let r1: Float = 0.46
            let p0 = SIMD3<Float>(0.03, cosf(angle) * r0, sinf(angle) * r0)
            let p1 = SIMD3<Float>(0.03, cosf(angle) * r1 + 0.04, sinf(angle) * r1 - 0.03)
            addBeam(p0, p1, width: 0.035, thickness: 0.035, color: shard, params: SIMD4<Float>(0.60, 0.10, 0.0, 8.0))
        }
    }

    mutating func addM11HangingBumper() {
        // M30: dark bumper steel with soft gloss so it reads as a bumper,
        // not a blue mirror plank.
        // M31: formed bumper cover. Attached half stays clipped to the body,
        // then kinks down and away with a torn drooping end, dark intake,
        // plate, split seam and surviving/bent brackets. No flat slab planks.
        // M32: wrap-around bent cover grid; attached left half wraps the
        // corner, the middle tears open to show the dark grille cavity and
        // brackets, and the far corner folds down. Stays inside collision bounds.
        // M33: painted bumper skin, darker torn rim and fold creases so the
        // cover reads as a bent panel with thickness, not a flat dark plank.
        // M33 pass 2: matte charcoal cover (no mirror-like blue sky reflection)
        // with a deeper bow so the torn halves read as curved bumper plastic.
        let cover = SIMD3<Float>(0.072, 0.076, 0.086)
        let coverParams = SIMD4<Float>(0.08, 0.86, 0.0, 0.0)
        let coverEdge = SIMD3<Float>(0.028, 0.030, 0.036)
        let recess = SIMD3<Float>(0.009, 0.010, 0.013)
        let recessParams = SIMD4<Float>(0.03, 0.90, 0.0, 0.0)
        let steel = SIMD3<Float>(0.15, 0.155, 0.165)
        let steelParams = SIMD4<Float>(0.40, 0.55, 0.0, 0.0)
        let plateColor = SIMD3<Float>(0.78, 0.76, 0.68)
        let plateParams = SIMD4<Float>(0.05, 0.52, 0.0, 0.0)

        // Plan-view face of the bumper cover: a shallow bow across the full
        // nose with both outer corners returning along the fenders.
        func coverZ(_ u: Float) -> Float {
            let a = min(abs(u), 1.0)
            return 0.076 - 0.008 * a * a
        }
        func leftFaceZ(_ u: Float, _ v: Float) -> Float {
            let bow = 0.003 + 0.014 * sinf(Float.pi * v) * min(max((u + 1.0) / 0.6, 0.0), 1.0)
            return coverZ(u) + bow
        }

        // Attached left half: a curved quad grid wrapping the left corner.
        let leftCols = 11
        let leftRows = 5
        var leftGrid = [[SIMD3<Float>]]()
        for i in 0..<leftRows {
            let v = Float(i) / Float(leftRows - 1)
            let y = 0.076 - 0.152 * v
            var row: [SIMD3<Float>] = []
            for j in 0..<leftCols {
                let t = Float(j) / Float(leftCols - 1)
                let tear = 0.040 * sinf(v * Float.pi * 3.0) - 0.020
                let uEnd = -0.10 + tear
                let u = -1.0 + (uEnd + 1.0) * t
                let x = u * 0.52
                let wave = 0.022 * sinf(Float.pi * 2.0 * t) * v
                let topWave = 0.012 * sinf(Float.pi * 3.0 * t) * (1.0 - v)
                let yy = y - 0.014 * t * t * t * v + wave + topWave
                row.append(SIMD3<Float>(x, yy, leftFaceZ(u, v)))
            }
            leftGrid.append(row)
        }
        addM32Grid(leftGrid, color: cover, params: coverParams, hint: SIMD3<Float>(0, 0.20, 1))

        // Torn right piece: starts at the ragged tear, curves around the
        // right corner and folds progressively down and away.
        let rightCols = 9
        let rightRows = 5
        var rightGrid = [[SIMD3<Float>]]()
        for i in 0..<rightRows {
            let v = Float(i) / Float(rightRows - 1)
            var row: [SIMD3<Float>] = []
            for j in 0..<rightCols {
                let t = Float(j) / Float(rightCols - 1)
                let tear = 0.045 * sinf(v * Float.pi * 2.5)
                let uStart = 0.27 + tear
                let u = uStart + (1.0 - uStart) * t
                let d = min(max((u - 0.26) / 0.74, 0.0), 1.0)
                let top = 0.074 - 0.050 * d - 0.025 * d * d
                let bot = -0.066 - 0.105 * d - 0.020 * d * d
                let y = top + (bot - top) * v
                let bow = 0.003 + 0.010 * sinf(Float.pi * v) * (1.0 - 0.35 * d)
                row.append(SIMD3<Float>(u * 0.52, y, coverZ(u) + bow))
            }
            rightGrid.append(row)
        }
        addM32Grid(rightGrid, color: cover, params: coverParams, hint: SIMD3<Float>(0, 0.20, 1))

        // Side returns wrap the torn cover around both fenders.
        func addBumperWing(side: Float, topY: Float, botY: Float, zStart: Float) {
            let cols = 4
            let rows = 5
            var wing = [[SIMD3<Float>]]()
            for i in 0..<rows {
                let v = Float(i) / Float(rows - 1)
                var row: [SIMD3<Float>] = []
                for c in 0..<cols {
                    let f = Float(c) / Float(cols - 1)
                    let z = zStart + (-0.085 - zStart) * f
                    let x = side * (0.522 + 0.018 * f - 0.010 * v)
                    let y = topY + (botY - topY) * v - 0.006 * f * (1.0 - v)
                    row.append(SIMD3<Float>(x, y, z))
                }
                wing.append(row)
            }
            addM32Grid(wing, color: cover, params: coverParams, hint: SIMD3<Float>(side, 0.10, 0.0))
        }
        addBumperWing(side: -1.0, topY: 0.076, botY: -0.076, zStart: 0.076)
        addBumperWing(side: 1.0, topY: -0.001, botY: -0.105, zStart: 0.076)

        // Rounded wrap caps at both corners.
        addRoundedBox(
            center: SIMD3<Float>(-0.505, -0.005, coverZ(0.98) - 0.008), size: SIMD3<Float>(0.034, 0.132, 0.036),
            roundness: 0.50, color: coverEdge, params: coverParams
        )
        addRoundedBox(
            center: SIMD3<Float>(0.505, -0.088, 0.060), size: SIMD3<Float>(0.032, 0.145, 0.036),
            roundness: 0.50, color: coverEdge, params: coverParams
        )
        // Dark grille cavity exposed where the cover tore away.
        addRoundedBox(
            center: SIMD3<Float>(0.050, 0.000, 0.065), size: SIMD3<Float>(0.340, 0.105, 0.032),
            roundness: 0.30, color: recess, params: recessParams
        )
        for gy in [Float(-0.026), Float(0.010), Float(0.046)] {
            addRoundedBox(
                center: SIMD3<Float>(0.050, gy, 0.073), size: SIMD3<Float>(0.280, 0.014, 0.012),
                roundness: 0.45, color: steel * 0.72, params: steelParams
            )
        }
        // Narrow vertical grille bars and crossmember behind the opening.
        addBeam(
            SIMD3<Float>(-0.070, -0.046, 0.070), SIMD3<Float>(-0.070, 0.046, 0.070),
            width: 0.018, thickness: 0.020, color: steel, params: steelParams
        )
        addBeam(
            SIMD3<Float>(0.170, -0.046, 0.070), SIMD3<Float>(0.170, 0.046, 0.070),
            width: 0.018, thickness: 0.020, color: steel, params: steelParams
        )
        addBeam(
            SIMD3<Float>(-0.105, -0.052, 0.064), SIMD3<Float>(0.205, -0.052, 0.064),
            width: 0.022, thickness: 0.022, color: steel, params: steelParams
        )
        // Attached mounting tabs clip back into the body bumper.
        addBeam(
            SIMD3<Float>(-0.40, 0.050, 0.070), SIMD3<Float>(-0.36, 0.072, 0.045),
            width: 0.040, thickness: 0.038, color: steel, params: steelParams
        )
        addBeam(
            SIMD3<Float>(-0.14, 0.044, 0.074), SIMD3<Float>(-0.13, 0.068, 0.050),
            width: 0.034, thickness: 0.034, color: steel, params: steelParams
        )
        // Bent bracket hanging loose under the torn right edge.
        addBeam(
            SIMD3<Float>(0.170, -0.050, 0.072), SIMD3<Float>(0.228, -0.108, 0.062),
            width: 0.030, thickness: 0.028, color: steel, params: steelParams
        )
        addBeam(
            SIMD3<Float>(0.228, -0.108, 0.062), SIMD3<Float>(0.192, -0.158, 0.048),
            width: 0.024, thickness: 0.022, color: steel, params: steelParams
        )
        // Split seam along the torn inner edge of the right piece.
        addBeam(
            SIMD3<Float>(0.162, 0.054, 0.074), SIMD3<Float>(0.166, -0.058, 0.072),
            width: 0.014, thickness: 0.010, color: recess, params: recessParams
        )
        // Recessed, slightly bent plate on the attached left half.
        let plateX: Float = -0.104
        let plateV: Float = 0.664
        let plateZ = leftFaceZ(plateX / 0.52, plateV)
        addRoundedBox(
            center: SIMD3<Float>(plateX, -0.022, plateZ + 0.001), size: SIMD3<Float>(0.178, 0.062, 0.004),
            roundness: 0.30, color: recess, params: recessParams
        )
        addRoundedBox(
            center: SIMD3<Float>(plateX, -0.022, plateZ + 0.0035), size: SIMD3<Float>(0.150, 0.046, 0.004),
            roundness: 0.28, color: plateColor, params: plateParams
        )
        // M33 torn edge rims and fold creases: give the cover visible thickness.
        addBeam(
            SIMD3<Float>(0.14, 0.070, coverZ(0.27) + 0.003),
            SIMD3<Float>(0.16, 0.020, coverZ(0.31) + 0.003),
            width: 0.024, thickness: 0.014, color: coverEdge, params: coverParams
        )
        addBeam(
            SIMD3<Float>(0.16, 0.020, coverZ(0.31) + 0.003),
            SIMD3<Float>(0.15, -0.050, coverZ(0.29) + 0.003),
            width: 0.024, thickness: 0.014, color: coverEdge, params: coverParams
        )
        addBeam(
            SIMD3<Float>(0.15, -0.050, coverZ(0.29) + 0.003),
            SIMD3<Float>(0.13, -0.078, coverZ(0.25) + 0.003),
            width: 0.022, thickness: 0.013, color: coverEdge, params: coverParams
        )
        addBeam(
            SIMD3<Float>(-0.05, 0.068, coverZ(-0.10) + 0.003),
            SIMD3<Float>(-0.07, 0.014, coverZ(-0.13) + 0.003),
            width: 0.018, thickness: 0.012, color: coverEdge, params: coverParams
        )
        addBeam(
            SIMD3<Float>(-0.07, 0.014, coverZ(-0.13) + 0.003),
            SIMD3<Float>(-0.06, -0.052, coverZ(-0.12) + 0.003),
            width: 0.018, thickness: 0.012, color: coverEdge, params: coverParams
        )
        addBeam(
            SIMD3<Float>(0.30, 0.030, coverZ(0.58) + 0.006),
            SIMD3<Float>(0.47, -0.040, coverZ(0.90) + 0.006),
            width: 0.016, thickness: 0.010, color: coverEdge, params: coverParams
        )
        // Cover fasteners along the upper attached edge.
        for fx in [Float(-0.45), Float(-0.35), Float(-0.24), Float(-0.14)] {
            let fz = leftFaceZ(fx / 0.52, 0.16) + 0.003
            addEllipsoid(
                center: SIMD3<Float>(fx, 0.052, fz), radii: SIMD3<Float>(0.012, 0.012, 0.007),
                rings: 5, sectors: 6, color: steel * 1.20, params: steelParams
            )
        }
        // Lower lip strip follows the curved attached half.
        addBeam(
            SIMD3<Float>(-0.48, -0.076, coverZ(-0.923) + 0.001),
            SIMD3<Float>(-0.27, -0.076, coverZ(-0.519) + 0.001),
            width: 0.014, thickness: 0.010, color: coverEdge, params: coverParams
        )
        addBeam(
            SIMD3<Float>(-0.27, -0.076, coverZ(-0.519) + 0.001),
            SIMD3<Float>(-0.11, -0.078, coverZ(-0.212) + 0.001),
            width: 0.014, thickness: 0.010, color: coverEdge, params: coverParams
        )
    }

    mutating func addM11BrokenLamp() {
        // M31: dark recessed housing with an exposed reflector and glass
        // shards on both faces so front and rear broken clusters read alike.
        // M33: larger clear housing and brighter reflector/shards so broken
        // lamps do not read as tiny squashed black caps. Pass 3: dull matte
        // shards and a darker reflector so the cluster reads as a smashed lens,
        // never bright crumpled foil.
        let dark = SIMD3<Float>(0.070, 0.078, 0.095)
        let params = SIMD4<Float>(0.18, 0.56, 0.0, 0.0)
        let reflector = SIMD3<Float>(0.20, 0.22, 0.26)
        let shard = SIMD3<Float>(0.42, 0.46, 0.53)
        let shardParams = SIMD4<Float>(0.04, 0.42, 0.0, 0.0)
        addRoundedBox(
            center: .zero, size: SIMD3<Float>(0.84, 0.58, 0.20), roundness: 0.35,
            color: dark, params: params
        )
        addRoundedBox(
            center: SIMD3<Float>(-0.16, 0.02, 0.0), size: SIMD3<Float>(0.36, 0.38, 0.24),
            roundness: 0.4, color: dark * 0.6, params: params
        )
        addRoundedBox(
            center: SIMD3<Float>(0.19, 0.04, 0.0), size: SIMD3<Float>(0.32, 0.32, 0.23),
            roundness: 0.4, color: reflector, params: SIMD4<Float>(0.18, 0.60, 0.0, 0.0)
        )
        for z in [Float(-0.095), Float(0.095)] {
            addBeam(
                SIMD3<Float>(-0.32, 0.14, z), SIMD3<Float>(-0.08, -0.08, z),
                width: 0.052, thickness: 0.022, color: shard, params: shardParams
            )
            addBeam(
                SIMD3<Float>(0.10, 0.15, z), SIMD3<Float>(0.29, -0.03, z),
                width: 0.046, thickness: 0.022, color: shard * 0.80, params: shardParams
            )
            addBeam(
                SIMD3<Float>(-0.18, -0.14, z), SIMD3<Float>(0.09, -0.06, z),
                width: 0.034, thickness: 0.020, color: shard * 0.68, params: shardParams
            )
        }
    }

    mutating func addM11Smoke() {
        // M33: soft billowing puff cluster instead of one dark opaque ellipsoid.
        // Pass 7: one closed lumpy puff mesh (broad angular bulges on a smooth
        // ellipsoid) with warm-white colour and material flag 31. Flag 31 is
        // the M33 soft smoke material: gentle self light day and night, no
        // detail map, no cast shadow, no received shadow and no SSAO, so the
        // puffs read as smooth cloud instead of rippled, striped spheres.
        let color = SIMD3<Float>(0.98, 0.96, 0.93)
        let params = SIMD4<Float>(0.0, 1.0, 0.74, 31.0)
        let rx: Float = 0.35
        let ry: Float = 0.30
        let rz: Float = 0.33
        let rings = 10
        let sectors = 18
        var base: [[UInt32]] = []
        for i in 0...rings {
            let phi = Float.pi * Float(i) / Float(rings)
            let sp = sinf(phi)
            let cp = cosf(phi)
            var row: [UInt32] = []
            for k in 0..<sectors {
                let theta = Float(k) * (2.0 * Float.pi / Float(sectors))
                let ct = cosf(theta)
                let st = sinf(theta)
                let nx = sp * ct
                let ny = cp
                let nz = sp * st
                // Broad low-frequency bulges give a cauliflower cloud outline
                // without internal overlapping shells or repeated rings.
                let lumps = 1.0
                    + 0.12 * sinf(3.0 * theta + 0.6) * sp
                    + 0.08 * cosf(2.0 * phi + 0.4)
                    + 0.06 * sinf(2.0 * theta - 0.5) * sp * sp
                let p = SIMD3<Float>(nx * rx * lumps, ny * ry * lumps, nz * rz * lumps)
                var n = SIMD3<Float>(nx / rx, ny / ry, nz / rz)
                n = simd_length_squared(n) < 1.0e-10 ? SIMD3<Float>(0.0, 1.0, 0.0) : simd_normalize(n)
                row.append(addLoftVertex(p, normal: n, color: color, params: params))
            }
            base.append(row)
        }
        for i in 0..<rings {
            for k in 0..<sectors {
                let k1 = (k + 1) % sectors
                let a = base[i][k]
                let b = base[i + 1][k]
                let c = base[i + 1][k1]
                let d = base[i][k1]
                if i > 0 { addTriangle(a, b, d) }
                if i < rings - 1 { addTriangle(b, c, d) }
            }
        }
    }

    mutating func addM11Fire() {
        addEllipsoid(
            center: .zero, radii: SIMD3<Float>(0.50, 0.62, 0.50), rings: 8, sectors: 14,
            color: SIMD3<Float>(1.00, 0.40, 0.05), params: SIMD4<Float>(0.0, 0.10, 26.0, 3.0)
        )
        addEllipsoid(
            center: SIMD3<Float>(0, 0.16, 0), radii: SIMD3<Float>(0.28, 0.42, 0.28), rings: 6, sectors: 12,
            color: SIMD3<Float>(1.00, 0.82, 0.22), params: SIMD4<Float>(0.0, 0.08, 32.0, 3.0)
        )
    }

    mutating func addM11SkidMark() {
        // Single flat, ground-facing quad: no side faces, normal straight up.
        addQuad(
            SIMD3<Float>(-0.5, 0.0, -0.5), SIMD3<Float>(-0.5, 0.0, 0.5),
            SIMD3<Float>(0.5, 0.0, 0.5), SIMD3<Float>(0.5, 0.0, -0.5),
            normal: SIMD3<Float>(0.0, 1.0, 0.0),
            color: SIMD3<Float>(0.012, 0.012, 0.014), params: SIMD4<Float>(0.02, 0.96, 0.0, 0.0)
        )
    }

    mutating func addM11Splash() {
        addEllipsoid(
            center: .zero, radii: SIMD3<Float>(0.50, 0.40, 0.50), rings: 7, sectors: 12,
            color: SIMD3<Float>(0.72, 0.86, 0.96), params: SIMD4<Float>(0.20, 0.16, 0.0, 0.0)
        )
    }

    mutating func addM11ReverseLamp() {
        addEllipsoid(
            center: .zero, radii: SIMD3<Float>(0.50, 0.50, 0.50), rings: 7, sectors: 14,
            color: SIMD3<Float>(1.00, 0.96, 0.86), params: SIMD4<Float>(0.0, 0.14, 17.0, 3.0)
        )
    }

    mutating func addM11IndicatorLamp() {
        addEllipsoid(
            center: .zero, radii: SIMD3<Float>(0.50, 0.50, 0.50), rings: 7, sectors: 14,
            color: SIMD3<Float>(1.00, 0.50, 0.04), params: SIMD4<Float>(0.0, 0.14, 19.0, 3.0)
        )
    }

    mutating func addM11Wiper() {
        let dark = SIMD3<Float>(0.035, 0.037, 0.042)
        let params = SIMD4<Float>(0.25, 0.50, 0.0, 0.0)
        for side in [Float(-1.0), Float(1.0)] {
            addBeam(
                SIMD3<Float>(side * 0.28, 0.0, 0.0), SIMD3<Float>(side * 0.05, 0.86, 0.10),
                width: 0.030, thickness: 0.030, color: dark, params: params
            )
            addBeam(
                SIMD3<Float>(side * 0.06, 0.62, 0.10), SIMD3<Float>(side * 0.05, 0.86, 0.10),
                width: 0.070, thickness: 0.035, color: SIMD3<Float>(0.06, 0.06, 0.07), params: params
            )
        }
    }

    mutating func addM11RepairSpark() {
        addEllipsoid(
            center: .zero, radii: SIMD3<Float>(0.50, 0.50, 0.50), rings: 6, sectors: 10,
            color: SIMD3<Float>(0.35, 1.00, 0.86), params: SIMD4<Float>(0.0, 0.10, 22.0, 3.0)
        )
    }
}

private enum M11Math {
    static let twoPi: Float = 6.283185307179586
}
