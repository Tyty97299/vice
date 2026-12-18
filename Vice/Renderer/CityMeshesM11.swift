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
        // Tall cargo box with gloss paint and rounded roof edges.
        addRoundedBox(
            center: SIMD3<Float>(0, belt + 0.44, -zNose * 0.04),
            size: SIMD3<Float>(hw * 1.72, 0.86, zNose * 1.66), roundness: 0.28,
            color: car.paint, params: car.paintParams
        )
        // Windshield and side/rear windows.
        addRoundedBox(
            center: SIMD3<Float>(0, belt + 0.47, zNose * 0.80),
            size: SIMD3<Float>(hw * 1.34, 0.48, 0.035), roundness: 0.20,
            color: car.glass, params: glassParams
        )
        for side in [Float(-1.0), Float(1.0)] {
            let x = side * (hw * 0.865 + 0.012)
            addRoundedBox(
                center: SIMD3<Float>(x, belt + 0.49, zNose * 0.33),
                size: SIMD3<Float>(0.03, 0.44, zNose * 0.62), roundness: 0.20,
                color: car.glass, params: glassParams
            )
            addRoundedBox(
                center: SIMD3<Float>(x, belt + 0.49, -zNose * 0.48),
                size: SIMD3<Float>(0.03, 0.44, zNose * 0.56), roundness: 0.20,
                color: car.glass, params: glassParams
            )
            // Chrome side rub strip and roof rail.
            addRoundedBox(
                center: SIMD3<Float>(side * (hw * 0.865 + 0.018), belt - 0.06, -zNose * 0.05),
                size: SIMD3<Float>(0.024, 0.045, zNose * 1.52), roundness: 0.4,
                color: chrome, params: chromeParams
            )
            addBeam(
                SIMD3<Float>(side * hw * 0.72, belt + 0.955, zNose * 0.68),
                SIMD3<Float>(side * hw * 0.72, belt + 0.955, -zNose * 0.78),
                width: 0.045, thickness: 0.045, color: chrome, params: chromeParams
            )
        }
        addRoundedBox(
            center: SIMD3<Float>(0, belt + 0.49, -zNose * 0.87),
            size: SIMD3<Float>(hw * 1.24, 0.42, 0.03), roundness: 0.18,
            color: car.glass, params: glassParams
        )
        // Roof panel and rear door seam.
        addRoundedBox(
            center: SIMD3<Float>(0, belt + 0.90, -zNose * 0.04),
            size: SIMD3<Float>(hw * 1.72, 0.10, zNose * 1.66), roundness: 0.34,
            color: car.paint, params: car.paintParams
        )
        addBox(
            center: SIMD3<Float>(0, belt + 0.44, -zNose * 0.875),
            size: SIMD3<Float>(0.035, 0.82, 0.025),
            color: dark, params: darkParams
        )
        // Rear door handles.
        for side in [Float(-1.0), Float(1.0)] {
            addRoundedBox(
                center: SIMD3<Float>(side * hw * 0.16, belt + 0.10, -zNose * 0.888),
                size: SIMD3<Float>(0.12, 0.035, 0.03), roundness: 0.5,
                color: chrome, params: chromeParams
            )
        }
        // Rear ladder on the tailgate.
        for side in [Float(-1.0), Float(0.0), Float(1.0)] {
            addBeam(
                SIMD3<Float>(side * hw * 0.42, belt - 0.14, -zNose * 0.90),
                SIMD3<Float>(side * hw * 0.42, belt + 0.62, -zNose * 0.90),
                width: 0.032, thickness: 0.032, color: dark, params: darkParams
            )
        }
        for rung in 0..<4 {
            let y = belt - 0.08 + Float(rung) * 0.18
            addBeam(
                SIMD3<Float>(-hw * 0.42, y, -zNose * 0.90),
                SIMD3<Float>(hw * 0.42, y, -zNose * 0.90),
                width: 0.03, thickness: 0.03, color: chrome, params: chromeParams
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
        // M31: localized crumpled panel. Faceted shallow star in the local XZ
        // plane with raised ridges, folded valleys, sharp crease lines, a
        // displaced edge skirt and bare primer scratches. Scaled thin on the
        // roof, hood, trunk or doors it hugs the sheet metal instead of
        // reading as a dark oval blob.
        // M30: small localized impact dent
        // M30 history marker: radii: SIMD3<Float>(0.34, 0.24, 0.34)
        let metal = SIMD3<Float>(0.20, 0.215, 0.245)
        let metalParams = SIMD4<Float>(0.55, 0.48, 0.0, 0.0)
        let ridgeColor = SIMD3<Float>(0.32, 0.34, 0.37)
        let ridgeParams = SIMD4<Float>(0.60, 0.42, 0.0, 0.0)
        let valleyColor = SIMD3<Float>(0.060, 0.066, 0.082)
        let valleyParams = SIMD4<Float>(0.32, 0.60, 0.0, 0.0)
        let center = addLoftVertex(
            SIMD3<Float>(0.02, -0.012, -0.01), normal: SIMD3<Float>(0.0, 1.0, 0.0),
            color: valleyColor, params: valleyParams
        )
        let count = 10
        var ringX: [Float] = []
        var ringZ: [Float] = []
        var ringIdx: [UInt32] = []
        for i in 0..<count {
            let angle = -Float(i) * (2.0 * Float.pi / Float(count)) + 0.20
            let isRidge = i % 2 == 0
            let radius: Float = isRidge ? (0.29 + Float(i % 4) * 0.010) : (0.235 + Float(i % 3) * 0.010)
            let x = cosf(angle) * radius
            let z = sinf(angle) * radius
            let y: Float = isRidge ? 0.020 + Float(i % 3) * 0.005 : -0.006
            let color = isRidge ? ridgeColor : valleyColor
            let params = isRidge ? ridgeParams : valleyParams
            let nx = -x * (isRidge ? 0.45 : 0.70)
            let nz = -z * (isRidge ? 0.45 : 0.70)
            ringX.append(x)
            ringZ.append(z)
            ringIdx.append(addLoftVertex(
                SIMD3<Float>(x, y, z), normal: simd_normalize(SIMD3<Float>(nx, 1.0, nz)),
                color: color, params: params
            ))
        }
        // Clockwise ring in XZ gives upward-facing (+Y) triangles.
        for i in 0..<count {
            addTriangle(center, ringIdx[i], ringIdx[(i + 1) % count])
        }
        // Displaced edge skirt spreads the crumple into the surrounding panel.
        var outerIdx: [UInt32] = []
        for i in 0..<count {
            let x = ringX[i] * 1.20
            let z = ringZ[i] * 1.20
            let n = simd_normalize(SIMD3<Float>(x * 0.5, 0.8, z * 0.5))
            outerIdx.append(addLoftVertex(
                SIMD3<Float>(x, -0.002, z), normal: n, color: valleyColor, params: valleyParams
            ))
        }
        for i in 0..<count {
            let j = (i + 1) % count
            let a = ringIdx[i]
            let b = ringIdx[j]
            let c = outerIdx[j]
            let d = outerIdx[i]
            addTriangle(a, b, c)
            addTriangle(a, c, d)
        }
        // Sharp fold creases radiating from the impact centre.
        let creaseColor = SIMD3<Float>(0.035, 0.039, 0.048)
        let creaseParams = SIMD4<Float>(0.28, 0.54, 0.0, 0.0)
        addBeam(SIMD3<Float>(0.02, 0.000, -0.01), SIMD3<Float>(0.235, 0.016, 0.115), width: 0.014, thickness: 0.018, color: creaseColor, params: creaseParams)
        addBeam(SIMD3<Float>(0.02, 0.000, -0.01), SIMD3<Float>(-0.195, 0.014, 0.140), width: 0.014, thickness: 0.018, color: creaseColor, params: creaseParams)
        addBeam(SIMD3<Float>(0.02, 0.000, -0.01), SIMD3<Float>(-0.100, 0.015, -0.230), width: 0.014, thickness: 0.018, color: creaseColor, params: creaseParams)
        addBeam(SIMD3<Float>(0.02, 0.002, -0.01), SIMD3<Float>(0.180, 0.012, -0.205), width: 0.011, thickness: 0.015, color: ridgeColor, params: ridgeParams)
        // Bare primer scratches catching the light across the dent.
        let scratch = SIMD3<Float>(0.50, 0.52, 0.55)
        let scratchParams = SIMD4<Float>(0.14, 0.40, 0.0, 0.0)
        let scratches: [(SIMD3<Float>, SIMD3<Float>)] = [
            (SIMD3<Float>(-0.21, 0.022, 0.04), SIMD3<Float>(0.18, 0.022, -0.05)),
            (SIMD3<Float>(-0.06, 0.024, 0.12), SIMD3<Float>(0.14, 0.024, 0.06)),
            (SIMD3<Float>(0.03, 0.022, -0.13), SIMD3<Float>(0.21, 0.022, -0.07)),
            (SIMD3<Float>(-0.18, 0.020, -0.08), SIMD3<Float>(-0.02, 0.020, -0.14)),
            (SIMD3<Float>(0.07, 0.022, 0.15), SIMD3<Float>(0.17, 0.022, 0.09))
        ]
        for line in scratches {
            addBeam(line.0, line.1, width: 0.008, thickness: 0.008, color: scratch, params: scratchParams)
        }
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
        let cover = SIMD3<Float>(0.060, 0.065, 0.076)
        let coverParams = SIMD4<Float>(0.18, 0.44, 0.0, 0.0)
        let recess = SIMD3<Float>(0.024, 0.026, 0.032)
        let recessParams = SIMD4<Float>(0.05, 0.72, 0.0, 0.0)
        let steel = SIMD3<Float>(0.095, 0.100, 0.112)
        let steelParams = SIMD4<Float>(0.55, 0.44, 0.0, 0.0)
        // Attached half of the bumper cover.
        addBeam(
            SIMD3<Float>(-0.46, 0.058, 0.0), SIMD3<Float>(-0.04, 0.046, 0.0),
            width: 0.120, thickness: 0.070, color: cover, params: coverParams
        )
        // Kinked centre section pulling away from the body.
        addBeam(
            SIMD3<Float>(-0.04, 0.046, 0.0), SIMD3<Float>(0.20, -0.030, 0.012),
            width: 0.116, thickness: 0.070, color: cover, params: coverParams
        )
        // Torn far end hanging down.
        addBeam(
            SIMD3<Float>(0.20, -0.030, 0.012), SIMD3<Float>(0.48, -0.150, 0.026),
            width: 0.110, thickness: 0.066, color: cover, params: coverParams
        )
        addRoundedBox(
            center: SIMD3<Float>(0.47, -0.155, 0.026), size: SIMD3<Float>(0.085, 0.115, 0.070),
            roundness: 0.45, color: cover, params: coverParams
        )
        addRoundedBox(
            center: SIMD3<Float>(-0.465, 0.058, 0.0), size: SIMD3<Float>(0.095, 0.125, 0.075),
            roundness: 0.45, color: cover, params: coverParams
        )
        // Dark centre intake, hanging plate and split seam on the kink.
        addRoundedBox(
            center: SIMD3<Float>(-0.22, 0.058, 0.040), size: SIMD3<Float>(0.34, 0.052, 0.022),
            roundness: 0.45, color: recess, params: recessParams
        )
        addRoundedBox(
            center: SIMD3<Float>(-0.14, 0.008, 0.048), size: SIMD3<Float>(0.17, 0.052, 0.012),
            roundness: 0.35, color: SIMD3<Float>(0.80, 0.78, 0.70),
            params: SIMD4<Float>(0.05, 0.52, 0.0, 0.0)
        )
        addBeam(
            SIMD3<Float>(0.05, 0.080, 0.038), SIMD3<Float>(0.26, -0.020, 0.040),
            width: 0.014, thickness: 0.012, color: recess, params: recessParams
        )
        // Two surviving mounting tabs clip back into the body bumper.
        addBeam(
            SIMD3<Float>(-0.36, 0.100, -0.010), SIMD3<Float>(-0.34, 0.170, -0.035),
            width: 0.052, thickness: 0.052, color: steel, params: steelParams
        )
        addBeam(
            SIMD3<Float>(-0.08, 0.090, -0.010), SIMD3<Float>(-0.10, 0.160, -0.035),
            width: 0.046, thickness: 0.046, color: steel, params: steelParams
        )
        // Bent bracket hanging loose under the torn end.
        addBeam(
            SIMD3<Float>(0.30, -0.070, -0.010), SIMD3<Float>(0.25, -0.180, -0.040),
            width: 0.040, thickness: 0.040, color: steel, params: steelParams
        )
    }

    mutating func addM11BrokenLamp() {
        // M31: dark recessed housing with an exposed reflector and glass
        // shards on both faces so front and rear broken clusters read alike.
        let dark = SIMD3<Float>(0.040, 0.045, 0.055)
        let params = SIMD4<Float>(0.20, 0.54, 0.0, 0.0)
        let reflector = SIMD3<Float>(0.24, 0.27, 0.31)
        let shard = SIMD3<Float>(0.62, 0.68, 0.74)
        let shardParams = SIMD4<Float>(0.30, 0.12, 0.0, 8.0)
        addRoundedBox(
            center: .zero, size: SIMD3<Float>(0.88, 0.62, 0.20), roundness: 0.35,
            color: dark, params: params
        )
        addRoundedBox(
            center: SIMD3<Float>(-0.16, 0.02, 0.0), size: SIMD3<Float>(0.38, 0.40, 0.24),
            roundness: 0.4, color: dark * 0.6, params: params
        )
        addRoundedBox(
            center: SIMD3<Float>(0.20, 0.04, 0.0), size: SIMD3<Float>(0.34, 0.34, 0.23),
            roundness: 0.4, color: reflector, params: SIMD4<Float>(0.45, 0.30, 0.0, 0.0)
        )
        for z in [Float(-0.095), Float(0.095)] {
            addBeam(
                SIMD3<Float>(-0.36, 0.18, z), SIMD3<Float>(-0.06, -0.10, z),
                width: 0.090, thickness: 0.035, color: shard, params: shardParams
            )
            addBeam(
                SIMD3<Float>(0.10, 0.20, z), SIMD3<Float>(0.34, -0.04, z),
                width: 0.080, thickness: 0.035, color: shard * 0.75, params: shardParams
            )
            addBeam(
                SIMD3<Float>(-0.20, -0.18, z), SIMD3<Float>(0.12, -0.06, z),
                width: 0.060, thickness: 0.030, color: shard * 0.60, params: shardParams
            )
        }
    }

    mutating func addM11Smoke() {
        addEllipsoid(
            center: .zero, radii: SIMD3<Float>(0.50, 0.42, 0.50), rings: 8, sectors: 14,
            color: SIMD3<Float>(0.20, 0.21, 0.23), params: SIMD4<Float>(0.0, 0.92, 0.0, 0.0)
        )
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
