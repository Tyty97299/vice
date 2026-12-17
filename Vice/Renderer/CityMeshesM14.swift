import Foundation
import simd

// M14 street and rooftop props. Every prototype is generated in code and
// shares the existing instanced mesh pipeline and material flags.

extension MeshBuilder {
    private var m14Steel: SIMD4<Float> { MeshBuilder.m12Metal }
    private var m14Matte: SIMD4<Float> { MeshBuilder.m12Matte }
    private var m14Cloth: SIMD4<Float> { MeshBuilder.m12Cloth }
    private var m14Glow: SIMD4<Float> { MeshBuilder.m12Glow }

    mutating func addM14ParkingMeter() {
        let iron = SIMD3<Float>(0.20, 0.22, 0.24)
        let steel = SIMD3<Float>(0.50, 0.53, 0.55)
        addPrism(
            sides: 10, radiusBottom: 0.07, radiusTop: 0.055, yBottom: 0.0, yTop: 0.10,
            color: SIMD3<Float>(0.15, 0.16, 0.17), params: m14Steel
        )
        addPrism(
            sides: 10, radiusBottom: 0.05, radiusTop: 0.045, yBottom: 0.10, yTop: 1.12,
            color: iron, params: m14Steel
        )
        addRoundedBox(
            center: SIMD3<Float>(0.0, 1.32, 0.0), size: SIMD3<Float>(0.24, 0.34, 0.17),
            roundness: 0.35, color: steel, params: m14Steel
        )
        addBox(
            center: SIMD3<Float>(0.0, 1.35, 0.092), size: SIMD3<Float>(0.15, 0.12, 0.015),
            color: SIMD3<Float>(0.05, 0.09, 0.10), params: m14Matte
        )
        addBox(
            center: SIMD3<Float>(0.0, 1.49, 0.085), size: SIMD3<Float>(0.11, 0.026, 0.018),
            color: SIMD3<Float>(0.16, 0.85, 0.50), params: m14Glow
        )
        addBox(
            center: SIMD3<Float>(0.0, 1.50, 0.0), size: SIMD3<Float>(0.21, 0.025, 0.16),
            color: SIMD3<Float>(0.07, 0.10, 0.22), params: m14Steel
        )
    }

    mutating func addM14TrashBag() {
        let black = SIMD3<Float>(0.045, 0.048, 0.052)
        let green = SIMD3<Float>(0.05, 0.075, 0.060)
        addEllipsoid(
            center: SIMD3<Float>(-0.10, 0.27, 0.02), radii: SIMD3<Float>(0.33, 0.29, 0.31),
            rings: 6, sectors: 12, color: black, params: m14Cloth
        )
        addEllipsoid(
            center: SIMD3<Float>(0.24, 0.22, -0.10), radii: SIMD3<Float>(0.24, 0.22, 0.23),
            rings: 5, sectors: 10, color: green, params: m14Cloth
        )
        addEllipsoid(
            center: SIMD3<Float>(-0.10, 0.56, 0.02), radii: SIMD3<Float>(0.10, 0.075, 0.10),
            rings: 4, sectors: 8, color: black, params: m14Cloth
        )
        addEllipsoid(
            center: SIMD3<Float>(0.06, 0.40, 0.20), radii: SIMD3<Float>(0.14, 0.15, 0.12),
            rings: 4, sectors: 8, color: green, params: m14Cloth
        )
        // Thin tie and a pale label on the front bag.
        addEllipsoid(
            center: SIMD3<Float>(-0.10, 0.60, 0.02), radii: SIMD3<Float>(0.045, 0.025, 0.045),
            rings: 3, sectors: 8, color: SIMD3<Float>(0.32, 0.30, 0.24), params: m14Cloth
        )
        addBox(
            center: SIMD3<Float>(-0.10, 0.30, 0.318), size: SIMD3<Float>(0.13, 0.09, 0.012),
            color: SIMD3<Float>(0.72, 0.70, 0.62), params: m14Matte
        )
    }

    mutating func addM14NewspaperBox() {
        let blue = SIMD3<Float>(0.08, 0.26, 0.46)
        let dark = SIMD3<Float>(0.06, 0.07, 0.08)
        for sx in [Float(-0.18), Float(0.18)] {
            for sz in [Float(-0.14), Float(0.14)] {
                addBox(
                    center: SIMD3<Float>(sx, 0.16, sz), size: SIMD3<Float>(0.045, 0.32, 0.045),
                    color: dark, params: m14Steel
                )
            }
        }
        addRoundedBox(
            center: SIMD3<Float>(0.0, 0.70, 0.0), size: SIMD3<Float>(0.48, 0.78, 0.42),
            roundness: 0.18, color: blue, params: m14Steel
        )
        addBox(
            center: SIMD3<Float>(0.0, 0.82, 0.216), size: SIMD3<Float>(0.36, 0.34, 0.018),
            color: SIMD3<Float>(0.58, 0.68, 0.72), params: m14Steel
        )
        addBox(
            center: SIMD3<Float>(0.0, 0.56, 0.218), size: SIMD3<Float>(0.30, 0.05, 0.02),
            color: SIMD3<Float>(0.02, 0.02, 0.025), params: m14Matte
        )
        addBox(
            center: SIMD3<Float>(0.0, 1.03, 0.215), size: SIMD3<Float>(0.32, 0.08, 0.018),
            color: SIMD3<Float>(0.86, 0.84, 0.76), params: m14Matte
        )
        addBox(
            center: SIMD3<Float>(0.0, 0.57, 0.24), size: SIMD3<Float>(0.06, 0.06, 0.03),
            color: SIMD3<Float>(0.62, 0.60, 0.54), params: m14Steel
        )
    }

    mutating func addM14Planter() {
        let concrete = SIMD3<Float>(0.48, 0.46, 0.42)
        let soil = SIMD3<Float>(0.12, 0.09, 0.065)
        let leafA = SIMD3<Float>(0.10, 0.34, 0.16)
        let leafB = SIMD3<Float>(0.16, 0.44, 0.20)
        addRoundedBox(
            center: SIMD3<Float>(0.0, 0.28, 0.0), size: SIMD3<Float>(0.76, 0.56, 0.76),
            roundness: 0.10, color: concrete, params: m14Matte
        )
        addBox(
            center: SIMD3<Float>(0.0, 0.566, 0.0), size: SIMD3<Float>(0.64, 0.035, 0.64),
            color: soil, params: m14Matte
        )
        addEllipsoid(
            center: SIMD3<Float>(-0.10, 0.80, 0.04), radii: SIMD3<Float>(0.30, 0.30, 0.28),
            rings: 6, sectors: 10, color: leafA, params: m14Cloth
        )
        addEllipsoid(
            center: SIMD3<Float>(0.16, 0.74, -0.08), radii: SIMD3<Float>(0.25, 0.24, 0.24),
            rings: 5, sectors: 9, color: leafB, params: m14Cloth
        )
        addEllipsoid(
            center: SIMD3<Float>(0.02, 1.02, 0.02), radii: SIMD3<Float>(0.18, 0.24, 0.18),
            rings: 5, sectors: 9, color: leafB, params: m14Cloth
        )
        // Small flowers break up the green mass.
        for (x, z) in [(Float(-0.18), Float(0.20)), (Float(0.20), Float(0.12)), (Float(0.0), Float(-0.18))] {
            addEllipsoid(
                center: SIMD3<Float>(x, 0.94, z), radii: SIMD3<Float>(0.055, 0.045, 0.055),
                rings: 3, sectors: 7, color: SIMD3<Float>(0.82, 0.42, 0.34), params: m14Cloth
            )
        }
    }

    mutating func addM14TrafficCone() {
        let orange = SIMD3<Float>(0.92, 0.32, 0.06)
        let white = SIMD3<Float>(0.86, 0.85, 0.80)
        addBox(
            center: SIMD3<Float>(0.0, 0.022, 0.0), size: SIMD3<Float>(0.40, 0.044, 0.40),
            color: SIMD3<Float>(0.12, 0.09, 0.07), params: m14Matte
        )
        addPrism(
            sides: 12, radiusBottom: 0.165, radiusTop: 0.026, yBottom: 0.044, yTop: 0.68,
            color: orange, params: m14Matte
        )
        addPrism(
            sides: 12, radiusBottom: 0.122, radiusTop: 0.092, yBottom: 0.30, yTop: 0.40,
            color: white, params: m14Matte
        )
        addPrism(
            sides: 12, radiusBottom: 0.078, radiusTop: 0.058, yBottom: 0.50, yTop: 0.57,
            color: white, params: m14Matte
        )
    }

    mutating func addM14RoadWorkSign() {
        let orange = SIMD3<Float>(0.96, 0.42, 0.05)
        let dark = SIMD3<Float>(0.07, 0.07, 0.075)
        let steel = SIMD3<Float>(0.34, 0.36, 0.38)
        for sx in [Float(-0.28), Float(0.28)] {
            addBox(
                center: SIMD3<Float>(sx, 0.48, 0.0), size: SIMD3<Float>(0.065, 0.96, 0.065),
                color: steel, params: m14Steel
            )
            addBox(
                center: SIMD3<Float>(sx, 0.03, 0.0), size: SIMD3<Float>(0.10, 0.06, 0.52),
                color: dark, params: m14Matte
            )
        }
        addRoundedBox(
            center: SIMD3<Float>(0.0, 1.06, 0.0), size: SIMD3<Float>(0.84, 0.78, 0.055),
            roundness: 0.10, color: orange, params: m14Matte
        )
        for row in 0..<3 {
            addBox(
                center: SIMD3<Float>(0.0, 1.26 - Float(row) * 0.18, 0.032),
                size: SIMD3<Float>(0.58 - Float(row) * 0.08, 0.075, 0.012),
                color: dark, params: m14Matte
            )
        }
        addRoundedBox(
            center: SIMD3<Float>(0.0, 1.50, -0.02), size: SIMD3<Float>(0.20, 0.16, 0.12),
            roundness: 0.3, color: SIMD3<Float>(1.0, 0.62, 0.12), params: m14Glow
        )
        addBox(
            center: SIMD3<Float>(0.0, 1.58, -0.02), size: SIMD3<Float>(0.24, 0.035, 0.16),
            color: dark, params: m14Matte
        )
    }

    mutating func addM14Umbrella() {
        let pole = SIMD3<Float>(0.34, 0.34, 0.33)
        addPrism(
            sides: 10, radiusBottom: 0.34, radiusTop: 0.26, yBottom: 0.0, yTop: 0.10,
            color: SIMD3<Float>(0.16, 0.15, 0.14), params: m14Matte
        )
        addPrism(
            sides: 10, radiusBottom: 0.032, radiusTop: 0.028, yBottom: 0.10, yTop: 2.24,
            color: pole, params: m14Steel
        )
        // Canopy cone: wide at the lower rim, narrow at the cap.
        addPrism(
            sides: 14, radiusBottom: 1.18, radiusTop: 0.06, yBottom: 2.12, yTop: 2.54,
            color: SIMD3<Float>(0.86, 0.34, 0.30), params: m14Cloth
        )
        addPrism(
            sides: 14, radiusBottom: 1.20, radiusTop: 1.05, yBottom: 2.06, yTop: 2.13,
            color: SIMD3<Float>(0.90, 0.86, 0.74), params: m14Cloth
        )
        addPrism(
            sides: 10, radiusBottom: 0.048, radiusTop: 0.02, yBottom: 2.54, yTop: 2.66,
            color: pole, params: m14Steel
        )
    }

    mutating func addM14BeachChair() {
        let wood = SIMD3<Float>(0.56, 0.40, 0.24)
        let rust = SIMD3<Float>(0.80, 0.34, 0.24)
        let cream = SIMD3<Float>(0.86, 0.80, 0.66)
        let teal = SIMD3<Float>(0.10, 0.50, 0.50)
        // Side rails and legs.
        for sx in [Float(-0.32), Float(0.32)] {
            addBox(
                center: SIMD3<Float>(sx, 0.40, 0.0), size: SIMD3<Float>(0.055, 0.055, 0.96),
                color: wood, params: m14Matte
            )
            for sz in [Float(-0.34), Float(0.34)] {
                addBox(
                    center: SIMD3<Float>(sx, 0.20, sz), size: SIMD3<Float>(0.05, 0.40, 0.05),
                    color: wood, params: m14Matte
                )
            }
            addBox(
                center: SIMD3<Float>(sx, 0.56, -0.34), size: SIMD3<Float>(0.045, 0.32, 0.045),
                color: wood, params: m14Matte
            )
        }
        // Seat sling, striped.
        for index in 0..<5 {
            let z = 0.40 - Float(index) * 0.16
            addBox(
                center: SIMD3<Float>(0.0, 0.43, z), size: SIMD3<Float>(0.60, 0.045, 0.15),
                color: index % 2 == 0 ? cream : teal, params: m14Cloth
            )
        }
        // Stepped backrest sling rising at the rear.
        for index in 0..<5 {
            let y = 0.52 + Float(index) * 0.105
            let z = -0.42 - Float(index) * 0.055
            addBox(
                center: SIMD3<Float>(0.0, y, z), size: SIMD3<Float>(0.60, 0.095, 0.05),
                color: index % 2 == 0 ? rust : cream, params: m14Cloth
            )
        }
        addBox(
            center: SIMD3<Float>(0.0, 0.64, 0.42), size: SIMD3<Float>(0.64, 0.05, 0.06),
            color: wood, params: m14Matte
        )
    }

    mutating func addM14SatelliteDish() {
        let steel = SIMD3<Float>(0.52, 0.55, 0.58)
        let dark = SIMD3<Float>(0.20, 0.22, 0.24)
        addPrism(
            sides: 8, radiusBottom: 0.26, radiusTop: 0.20, yBottom: 0.0, yTop: 0.12,
            color: dark, params: m14Steel
        )
        addPrism(
            sides: 8, radiusBottom: 0.045, radiusTop: 0.04, yBottom: 0.12, yTop: 1.05,
            color: SIMD3<Float>(0.28, 0.30, 0.32), params: m14Steel
        )
        // Shallow dish and feed horn.
        addEllipsoid(
            center: SIMD3<Float>(0.0, 1.18, 0.08), radii: SIMD3<Float>(0.50, 0.14, 0.50),
            rings: 6, sectors: 14, color: SIMD3<Float>(0.72, 0.74, 0.76), params: m14Steel
        )
        addEllipsoid(
            center: SIMD3<Float>(0.0, 1.32, 0.08), radii: SIMD3<Float>(0.40, 0.055, 0.40),
            rings: 4, sectors: 12, color: SIMD3<Float>(0.56, 0.59, 0.62), params: m14Steel
        )
        addBox(
            center: SIMD3<Float>(0.0, 1.40, 0.34), size: SIMD3<Float>(0.035, 0.035, 0.38),
            color: steel, params: m14Steel
        )
        addRoundedBox(
            center: SIMD3<Float>(0.0, 1.44, 0.53), size: SIMD3<Float>(0.11, 0.10, 0.12),
            roundness: 0.25, color: dark, params: m14Steel
        )
        addBox(
            center: SIMD3<Float>(0.0, 1.44, 0.60), size: SIMD3<Float>(0.07, 0.07, 0.02),
            color: SIMD3<Float>(0.76, 0.68, 0.44), params: m14Steel
        )
    }

    mutating func addM14RooftopUnit() {
        let shell = SIMD3<Float>(0.56, 0.58, 0.55)
        let dark = SIMD3<Float>(0.12, 0.13, 0.14)
        addRoundedBox(
            center: SIMD3<Float>(0.0, 0.55, 0.0), size: SIMD3<Float>(1.70, 1.10, 1.30),
            roundness: 0.12, color: shell, params: m14Steel
        )
        addBox(
            center: SIMD3<Float>(0.0, 0.14, 0.0), size: SIMD3<Float>(1.84, 0.28, 1.44),
            color: SIMD3<Float>(0.30, 0.31, 0.32), params: m14Steel
        )
        // Top fan rings with dark grilles.
        for sx in [Float(-0.42), Float(0.42)] {
            addPrism(
                sides: 14, radiusBottom: 0.34, radiusTop: 0.34, yBottom: 1.10, yTop: 1.15,
                color: SIMD3<Float>(0.70, 0.72, 0.70), params: m14Steel
            )
            addPrism(
                sides: 14, radiusBottom: 0.26, radiusTop: 0.26, yBottom: 1.15, yTop: 1.17,
                color: dark, params: m14Steel
            )
            for blade in 0..<4 {
                let angle = Float(blade) * Float.pi * 0.25 + 0.35
                addBox(
                    center: SIMD3<Float>(sx + cosf(angle) * 0.13, 1.18, sinf(angle) * 0.13),
                    size: SIMD3<Float>(0.10, 0.012, 0.34),
                    color: SIMD3<Float>(0.32, 0.34, 0.36), params: m14Steel
                )
            }
        }
        // Side louvres and pipe runs.
        for i in 0..<4 {
            addBox(
                center: SIMD3<Float>(0.0, 0.34 + Float(i) * 0.11, 0.656),
                size: SIMD3<Float>(1.22, 0.045, 0.018),
                color: dark, params: m14Steel
            )
        }
        addPrism(
            sides: 8, radiusBottom: 0.075, radiusTop: 0.075, yBottom: 0.28, yTop: 0.95,
            color: SIMD3<Float>(0.36, 0.38, 0.40), params: m14Steel
        )
    }

    mutating func addM14ContactShadow() {
        // Soft-edged dark ground patch. Drawn as an instanced quad under
        // vehicles and characters; capped by M14PropCatalog.
        let decal = SIMD4<Float>(0.0, 0.95, 0.0, 18.0)
        // M24 four-layer contact shadow: a dense core with stepped lighter
        // rims so the patch fades out instead of ending in a hard rectangle.
        let layers: [(half: Float, color: SIMD3<Float>, y: Float)] = [
            (0.68, SIMD3<Float>(0.115, 0.115, 0.130), 0.0),
            (0.57, SIMD3<Float>(0.062, 0.062, 0.072), 0.002),
            (0.45, SIMD3<Float>(0.027, 0.027, 0.033), 0.004),
            (0.31, SIMD3<Float>(0.008, 0.008, 0.010), 0.006)
        ]
        for layer in layers {
            addFlatQuad(
                x0: -layer.half, x1: layer.half, zNear: layer.half, zFar: -layer.half, y: layer.y,
                color: layer.color, params: decal
            )
        }
    }
}
