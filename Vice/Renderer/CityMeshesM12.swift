import Foundation
import simd

// M12 interior room and prop meshes. Every prop is normalised to a unit
// footprint (x/z -0.5...0.5, y 0...1) so the renderer can scale one shared
// prototype to the exact prop size in each interior definition. Only the
// active room is drawn, so nothing inside uses draw calls while outside.

extension MeshBuilder {
    static let m12Wood = SIMD3<Float>(0.36, 0.24, 0.14)
    static let m12DarkWood = SIMD3<Float>(0.20, 0.13, 0.08)
    static let m12Steel = SIMD3<Float>(0.52, 0.56, 0.60)
    static let m12DarkSteel = SIMD3<Float>(0.20, 0.23, 0.27)
    static let m12CounterTop = SIMD3<Float>(0.78, 0.80, 0.82)
    static let m12White = SIMD3<Float>(0.86, 0.88, 0.90)
    static let m12Glass = SIMD3<Float>(0.42, 0.72, 0.86)
    static let m12Cream = SIMD3<Float>(0.86, 0.80, 0.68)
    static let m12Teal = SIMD3<Float>(0.10, 0.52, 0.52)
    static let m12Coral = SIMD3<Float>(0.86, 0.36, 0.34)
    static let m12Gold = SIMD3<Float>(0.88, 0.66, 0.22)
    static let m12Matte = SIMD4<Float>(0.05, 0.62, 0.0, 0.0)
    static let m12Metal = SIMD4<Float>(0.72, 0.28, 0.0, 0.0)
    static let m12Cloth = SIMD4<Float>(0.0, 0.86, 0.0, 0.0)
    static let m12Glow = SIMD4<Float>(0.0, 0.30, 0.9, 0.0)

    mutating func addM12InteriorProp(_ kind: InteriorPropKind) {
        switch kind {
        case .shelf: addM12Shelf()
        case .counter: addM12Counter(greyTop: true)
        case .register: addM12Register()
        case .fridge: addM12Fridge()
        case .rack: addM12Rack()
        case .mirror: addM12Mirror()
        case .changingRoom: addM12ChangingRoom()
        case .cashierDesk: addM12Counter(greyTop: false)
        case .lift: addM12Lift()
        case .carOnLift: addM12CarLiftPad()
        case .toolWall: addM12ToolWall()
        case .workbench: addM12Workbench()
        case .bed: addM12Bed()
        case .wardrobe: addM12Wardrobe()
        case .tv: addM12TV()
        case .drawer: addM12Drawer()
        case .crate: addM12Crate()
        case .plant: addM12Plant()
        case .chair: addM12Chair()
        case .clerk: addM12ClerkPlaceholder()
        }
    }

    mutating func addM12Floor() {
        addBox(
            center: SIMD3<Float>(0.0, 0.5, 0.0), size: SIMD3<Float>(1.0, 1.0, 1.0),
            color: SIMD3<Float>(0.24, 0.22, 0.20), params: MeshBuilder.m12Matte
        )
    }

    mutating func addM12Wall() {
        addBox(
            center: SIMD3<Float>(0.0, 0.5, 0.0), size: SIMD3<Float>(1.0, 1.0, 1.0),
            color: SIMD3<Float>(0.58, 0.55, 0.50), params: MeshBuilder.m12Matte
        )
    }

    mutating func addM12Ceiling() {
        addBox(
            center: SIMD3<Float>(0.0, 0.5, 0.0), size: SIMD3<Float>(1.0, 1.0, 1.0),
            color: SIMD3<Float>(0.72, 0.70, 0.66), params: MeshBuilder.m12Matte
        )
    }

    mutating func addM12LampColor(_ color: SIMD3<Float>) {
        addRoundedBox(
            center: SIMD3<Float>(0.0, 0.5, 0.0), size: SIMD3<Float>(1.0, 1.0, 1.0),
            roundness: 0.35, color: color, params: MeshBuilder.m12Glow
        )
    }

    private mutating func addM12Shelf() {
        let wood = MeshBuilder.m12Wood
        // Back panel and four uprights.
        addBox(center: SIMD3<Float>(0.0, 0.5, -0.44), size: SIMD3<Float>(0.92, 0.95, 0.08), color: MeshBuilder.m12DarkWood, params: MeshBuilder.m12Matte)
        for x in [Float(-0.45), Float(0.45)] {
            addBox(center: SIMD3<Float>(x, 0.5, 0.42), size: SIMD3<Float>(0.08, 0.98, 0.08), color: wood, params: MeshBuilder.m12Matte)
        }
        let productColors = [MeshBuilder.m12Coral, MeshBuilder.m12Teal, MeshBuilder.m12Gold, MeshBuilder.m12White, SIMD3<Float>(0.42, 0.32, 0.72)]
        for shelfIndex in 0..<4 {
            let y = 0.10 + Float(shelfIndex) * 0.26
            addBox(center: SIMD3<Float>(0.0, y, 0.0), size: SIMD3<Float>(0.94, 0.04, 0.88), color: MeshBuilder.m12CounterTop, params: MeshBuilder.m12Matte)
            for item in 0..<5 {
                let px = -0.34 + Float(item) * 0.17
                let color = productColors[(item + shelfIndex) % productColors.count]
                let h = 0.10 + Float((item * 3 + shelfIndex) % 4) * 0.022
                addBox(
                    center: SIMD3<Float>(px, y + 0.02 + h * 0.5, 0.06 + Float(item % 2) * 0.16),
                    size: SIMD3<Float>(0.11, h, 0.22), color: color, params: MeshBuilder.m12Matte
                )
            }
        }
    }

    private mutating func addM12Counter(greyTop: Bool) {
        let body = greyTop ? SIMD3<Float>(0.22, 0.42, 0.44) : MeshBuilder.m12Wood
        addRoundedBox(
            center: SIMD3<Float>(0.0, 0.46, 0.0), size: SIMD3<Float>(0.96, 0.88, 0.90),
            roundness: 0.25, color: body, params: MeshBuilder.m12Matte
        )
        addBox(
            center: SIMD3<Float>(0.0, 0.94, 0.0), size: SIMD3<Float>(1.0, 0.10, 1.0),
            color: greyTop ? MeshBuilder.m12CounterTop : MeshBuilder.m12Wood, params: MeshBuilder.m12Matte
        )
        // Front panel trim.
        addBox(center: SIMD3<Float>(0.0, 0.44, 0.46), size: SIMD3<Float>(0.84, 0.58, 0.03), color: MeshBuilder.m12DarkWood, params: MeshBuilder.m12Matte)
        addBox(center: SIMD3<Float>(0.0, 0.10, 0.47), size: SIMD3<Float>(0.90, 0.08, 0.03), color: MeshBuilder.m12Gold, params: MeshBuilder.m12Metal)
    }

    private mutating func addM12Register() {
        addBox(center: SIMD3<Float>(0.0, 0.30, 0.0), size: SIMD3<Float>(0.78, 0.55, 0.70), color: MeshBuilder.m12DarkSteel, params: MeshBuilder.m12Metal)
        addRoundedBox(center: SIMD3<Float>(0.0, 0.76, -0.14), size: SIMD3<Float>(0.72, 0.46, 0.30), roundness: 0.2, color: MeshBuilder.m12DarkSteel, params: MeshBuilder.m12Metal)
        addBox(center: SIMD3<Float>(0.0, 0.82, 0.02), size: SIMD3<Float>(0.56, 0.26, 0.04), color: SIMD3<Float>(0.30, 0.86, 0.72), params: MeshBuilder.m12Glow)
        for i in 0..<3 {
            addBox(
                center: SIMD3<Float>(-0.22 + Float(i) * 0.22, 0.22, 0.34),
                size: SIMD3<Float>(0.14, 0.08, 0.06), color: MeshBuilder.m12Gold, params: MeshBuilder.m12Metal
            )
        }
    }

    private mutating func addM12Fridge() {
        addRoundedBox(
            center: SIMD3<Float>(0.0, 0.5, 0.0), size: SIMD3<Float>(0.98, 0.98, 0.95),
            roundness: 0.12, color: MeshBuilder.m12White, params: MeshBuilder.m12Matte
        )
        addBox(center: SIMD3<Float>(0.0, 0.56, 0.46), size: SIMD3<Float>(0.86, 0.72, 0.05), color: MeshBuilder.m12Glass, params: SIMD4<Float>(0.15, 0.10, 0.25, 0.0))
        addBox(center: SIMD3<Float>(0.0, 0.56, 0.50), size: SIMD3<Float>(0.05, 0.80, 0.04), color: MeshBuilder.m12Steel, params: MeshBuilder.m12Metal)
        addBox(center: SIMD3<Float>(0.0, 0.94, 0.48), size: SIMD3<Float>(0.88, 0.09, 0.08), color: SIMD3<Float>(0.62, 0.90, 1.0), params: MeshBuilder.m12Glow)
        let colors = [MeshBuilder.m12Coral, MeshBuilder.m12Teal, MeshBuilder.m12Gold, SIMD3<Float>(0.36, 0.70, 0.34)]
        for row in 0..<3 {
            for col in 0..<4 {
                let color = colors[(row + col) % colors.count]
                addBox(
                    center: SIMD3<Float>(-0.30 + Float(col) * 0.20, 0.28 + Float(row) * 0.20, 0.42),
                    size: SIMD3<Float>(0.10, 0.15, 0.10), color: color, params: MeshBuilder.m12Matte
                )
            }
        }
    }

    private mutating func addM12Rack() {
        let metal = MeshBuilder.m12Steel
        addBox(center: SIMD3<Float>(0.0, 0.95, 0.0), size: SIMD3<Float>(0.86, 0.05, 0.05), color: metal, params: MeshBuilder.m12Metal)
        for z in [Float(-0.42), Float(0.42)] {
            addBox(center: SIMD3<Float>(0.0, 0.48, z), size: SIMD3<Float>(0.06, 0.96, 0.06), color: metal, params: MeshBuilder.m12Metal)
            addBox(center: SIMD3<Float>(0.0, 0.04, z), size: SIMD3<Float>(0.55, 0.06, 0.08), color: metal, params: MeshBuilder.m12Metal)
        }
        let colors = [MeshBuilder.m12Coral, MeshBuilder.m12Teal, MeshBuilder.m12Gold, MeshBuilder.m12White, SIMD3<Float>(0.48, 0.34, 0.72)]
        for i in 0..<5 {
            let z = -0.32 + Float(i) * 0.16
            let color = colors[i % colors.count]
            addBox(center: SIMD3<Float>(0.0, 0.86, z), size: SIMD3<Float>(0.05, 0.10, 0.03), color: metal, params: MeshBuilder.m12Metal)
            addRoundedBox(
                center: SIMD3<Float>(0.0, 0.62, z), size: SIMD3<Float>(0.72, 0.46, 0.10),
                roundness: 0.25, color: color, params: MeshBuilder.m12Cloth
            )
        }
    }

    private mutating func addM12Mirror() {
        addBox(center: SIMD3<Float>(0.0, 0.5, -0.20), size: SIMD3<Float>(0.98, 0.98, 0.30), color: MeshBuilder.m12DarkWood, params: MeshBuilder.m12Matte)
        addBox(
            center: SIMD3<Float>(0.0, 0.5, 0.42), size: SIMD3<Float>(0.86, 0.86, 0.04),
            color: SIMD3<Float>(0.72, 0.84, 0.92), params: SIMD4<Float>(0.95, 0.05, 0.22, 0.0)
        )
        // Dressing mirror bulbs.
        for i in 0..<4 {
            let x = -0.36 + Float(i) * 0.24
            addBox(center: SIMD3<Float>(x, 0.95, 0.30), size: SIMD3<Float>(0.08, 0.06, 0.08), color: MeshBuilder.m12Gold, params: MeshBuilder.m12Glow)
        }
    }

    private mutating func addM12ChangingRoom() {
        let curtain = SIMD3<Float>(0.62, 0.24, 0.38)
        addBox(center: SIMD3<Float>(-0.48, 0.5, 0.0), size: SIMD3<Float>(0.07, 0.98, 0.96), color: MeshBuilder.m12DarkWood, params: MeshBuilder.m12Matte)
        addBox(center: SIMD3<Float>(0.0, 0.5, -0.46), size: SIMD3<Float>(0.96, 0.98, 0.07), color: MeshBuilder.m12DarkWood, params: MeshBuilder.m12Matte)
        addBox(center: SIMD3<Float>(0.0, 0.98, 0.0), size: SIMD3<Float>(0.98, 0.05, 0.96), color: MeshBuilder.m12DarkWood, params: MeshBuilder.m12Matte)
        // Curtain folds on the open front.
        for i in 0..<7 {
            let x = -0.34 + Float(i) * 0.115
            addBox(center: SIMD3<Float>(x, 0.48, 0.43), size: SIMD3<Float>(0.085, 0.92, 0.05), color: curtain, params: MeshBuilder.m12Cloth)
        }
        addBox(center: SIMD3<Float>(0.36, 0.86, 0.47), size: SIMD3<Float>(0.05, 0.05, 0.05), color: MeshBuilder.m12Gold, params: MeshBuilder.m12Metal)
    }

    private mutating func addM12Lift() {
        addBox(center: SIMD3<Float>(0.0, 0.42, 0.0), size: SIMD3<Float>(0.98, 0.16, 0.98), color: MeshBuilder.m12DarkSteel, params: MeshBuilder.m12Metal)
        for x in [Float(-0.40), Float(0.40)] {
            addBox(center: SIMD3<Float>(x, 0.55, 0.0), size: SIMD3<Float>(0.07, 0.12, 0.92), color: SIMD3<Float>(0.92, 0.74, 0.14), params: MeshBuilder.m12Metal)
        }
        for z in [Float(-0.40), Float(0.40)] {
            addBox(center: SIMD3<Float>(0.0, 0.10, z), size: SIMD3<Float>(0.86, 0.20, 0.10), color: MeshBuilder.m12Steel, params: MeshBuilder.m12Metal)
        }
    }

    private mutating func addM12CarLiftPad() {
        // Kept as a small fallback pad; the renderer draws a full sedan body
        // from the existing car prototype on top of the lift.
        addBox(center: SIMD3<Float>(0.0, 0.2, 0.0), size: SIMD3<Float>(0.9, 0.4, 0.9), color: MeshBuilder.m12DarkSteel, params: MeshBuilder.m12Metal)
    }

    private mutating func addM12ToolWall() {
        addBox(center: SIMD3<Float>(0.0, 0.5, -0.35), size: SIMD3<Float>(0.98, 0.96, 0.26), color: SIMD3<Float>(0.46, 0.36, 0.24), params: MeshBuilder.m12Matte)
        // Pegboard grid strips.
        for row in 0..<4 {
            addBox(center: SIMD3<Float>(0.0, 0.18 + Float(row) * 0.22, 0.46), size: SIMD3<Float>(0.88, 0.025, 0.03), color: MeshBuilder.m12DarkWood, params: MeshBuilder.m12Matte)
        }
        // Hanging tools including the bright pry bar.
        for i in 0..<5 {
            let x = -0.36 + Float(i) * 0.18
            addBeam(
                SIMD3<Float>(x, 0.62, 0.50), SIMD3<Float>(x, 0.84, 0.50),
                width: 0.055, thickness: 0.05, color: MeshBuilder.m12Steel, params: MeshBuilder.m12Metal
            )
            addBox(
                center: SIMD3<Float>(x, 0.60, 0.50), size: SIMD3<Float>(0.09, 0.09, 0.07),
                color: i == 2 ? MeshBuilder.m12Coral : MeshBuilder.m12DarkSteel, params: MeshBuilder.m12Metal
            )
        }
        addBeam(
            SIMD3<Float>(-0.28, 0.62, 0.56), SIMD3<Float>(-0.28, 0.94, 0.56),
            width: 0.065, thickness: 0.065, color: MeshBuilder.m12Gold, params: MeshBuilder.m12Metal
        )
        addBox(center: SIMD3<Float>(-0.28, 0.94, 0.56), size: SIMD3<Float>(0.16, 0.09, 0.08), color: MeshBuilder.m12Gold, params: MeshBuilder.m12Metal)
    }

    private mutating func addM12Workbench() {
        addBox(center: SIMD3<Float>(0.0, 0.90, 0.0), size: SIMD3<Float>(0.98, 0.12, 0.96), color: MeshBuilder.m12Wood, params: MeshBuilder.m12Matte)
        for x in [Float(-0.42), Float(0.42)] {
            addBox(center: SIMD3<Float>(x, 0.43, 0.0), size: SIMD3<Float>(0.09, 0.80, 0.84), color: MeshBuilder.m12DarkWood, params: MeshBuilder.m12Matte)
        }
        addBox(center: SIMD3<Float>(0.0, 0.28, 0.44), size: SIMD3<Float>(0.76, 0.30, 0.08), color: MeshBuilder.m12DarkSteel, params: MeshBuilder.m12Metal)
        addBox(center: SIMD3<Float>(0.0, 0.28, 0.49), size: SIMD3<Float>(0.30, 0.05, 0.04), color: MeshBuilder.m12Steel, params: MeshBuilder.m12Metal)
        addBox(center: SIMD3<Float>(-0.18, 0.99, 0.0), size: SIMD3<Float>(0.24, 0.10, 0.20), color: MeshBuilder.m12Coral, params: MeshBuilder.m12Matte)
        addBox(center: SIMD3<Float>(0.20, 0.99, -0.10), size: SIMD3<Float>(0.30, 0.09, 0.12), color: MeshBuilder.m12Steel, params: MeshBuilder.m12Metal)
    }

    private mutating func addM12Bed() {
        addBox(center: SIMD3<Float>(0.0, 0.22, 0.0), size: SIMD3<Float>(0.96, 0.30, 0.98), color: MeshBuilder.m12DarkWood, params: MeshBuilder.m12Matte)
        addRoundedBox(
            center: SIMD3<Float>(0.0, 0.48, 0.02), size: SIMD3<Float>(0.90, 0.26, 0.92),
            roundness: 0.32, color: SIMD3<Float>(0.84, 0.86, 0.88), params: MeshBuilder.m12Cloth
        )
        addRoundedBox(
            center: SIMD3<Float>(0.0, 0.56, 0.18), size: SIMD3<Float>(0.90, 0.14, 0.62),
            roundness: 0.30, color: SIMD3<Float>(0.18, 0.44, 0.52), params: MeshBuilder.m12Cloth
        )
        addRoundedBox(
            center: SIMD3<Float>(0.0, 0.68, -0.38), size: SIMD3<Float>(0.64, 0.14, 0.20),
            roundness: 0.4, color: MeshBuilder.m12White, params: MeshBuilder.m12Cloth
        )
        addBox(center: SIMD3<Float>(0.0, 0.75, -0.47), size: SIMD3<Float>(0.96, 0.48, 0.07), color: MeshBuilder.m12Wood, params: MeshBuilder.m12Matte)
    }

    private mutating func addM12Wardrobe() {
        addRoundedBox(
            center: SIMD3<Float>(0.0, 0.5, -0.05), size: SIMD3<Float>(0.96, 0.98, 0.86),
            roundness: 0.12, color: MeshBuilder.m12Wood, params: MeshBuilder.m12Matte
        )
        for x in [Float(-0.24), Float(0.24)] {
            addBox(center: SIMD3<Float>(x, 0.5, 0.39), size: SIMD3<Float>(0.43, 0.86, 0.05), color: SIMD3<Float>(0.44, 0.30, 0.18), params: MeshBuilder.m12Matte)
            addBox(center: SIMD3<Float>(x > 0 ? 0.10 : -0.10, 0.52, 0.44), size: SIMD3<Float>(0.04, 0.18, 0.04), color: MeshBuilder.m12Gold, params: MeshBuilder.m12Metal)
        }
        addBox(center: SIMD3<Float>(0.0, 0.10, 0.42), size: SIMD3<Float>(0.88, 0.08, 0.05), color: MeshBuilder.m12DarkWood, params: MeshBuilder.m12Matte)
    }

    private mutating func addM12TV() {
        addBox(center: SIMD3<Float>(0.0, 0.30, 0.0), size: SIMD3<Float>(0.86, 0.58, 0.80), color: MeshBuilder.m12DarkWood, params: MeshBuilder.m12Matte)
        addRoundedBox(
            center: SIMD3<Float>(0.0, 0.76, 0.10), size: SIMD3<Float>(0.94, 0.44, 0.16),
            roundness: 0.16, color: SIMD3<Float>(0.06, 0.07, 0.09), params: MeshBuilder.m12Metal
        )
        addBox(center: SIMD3<Float>(0.0, 0.76, 0.20), size: SIMD3<Float>(0.82, 0.33, 0.035), color: SIMD3<Float>(0.22, 0.48, 0.74), params: MeshBuilder.m12Glow)
        addBox(center: SIMD3<Float>(0.0, 0.65, 0.01), size: SIMD3<Float>(0.34, 0.05, 0.14), color: MeshBuilder.m12DarkSteel, params: MeshBuilder.m12Metal)
    }

    private mutating func addM12Drawer() {
        addBox(center: SIMD3<Float>(0.0, 0.45, 0.0), size: SIMD3<Float>(0.95, 0.88, 0.94), color: MeshBuilder.m12Wood, params: MeshBuilder.m12Matte)
        for row in 0..<3 {
            let y = 0.18 + Float(row) * 0.28
            addBox(center: SIMD3<Float>(0.0, y, 0.49), size: SIMD3<Float>(0.82, 0.21, 0.05), color: SIMD3<Float>(0.44, 0.30, 0.18), params: MeshBuilder.m12Matte)
            addBox(center: SIMD3<Float>(0.0, y, 0.53), size: SIMD3<Float>(0.22, 0.04, 0.04), color: MeshBuilder.m12Gold, params: MeshBuilder.m12Metal)
        }
        addBox(center: SIMD3<Float>(0.0, 0.94, 0.0), size: SIMD3<Float>(1.0, 0.08, 1.0), color: MeshBuilder.m12CounterTop, params: MeshBuilder.m12Matte)
    }

    private mutating func addM12Crate() {
        addBox(center: SIMD3<Float>(0.0, 0.48, 0.0), size: SIMD3<Float>(0.94, 0.94, 0.94), color: MeshBuilder.m12Wood, params: MeshBuilder.m12Matte)
        for y in [Float(0.15), Float(0.84)] {
            addBox(center: SIMD3<Float>(0.0, y, 0.49), size: SIMD3<Float>(0.96, 0.12, 0.05), color: MeshBuilder.m12DarkWood, params: MeshBuilder.m12Matte)
        }
        addBeam(
            SIMD3<Float>(-0.40, 0.08, 0.50), SIMD3<Float>(0.40, 0.92, 0.50),
            width: 0.10, thickness: 0.05, color: MeshBuilder.m12DarkWood, params: MeshBuilder.m12Matte
        )
        addBox(center: SIMD3<Float>(0.0, 0.98, 0.0), size: SIMD3<Float>(0.90, 0.05, 0.90), color: MeshBuilder.m12DarkWood, params: MeshBuilder.m12Matte)
    }

    private mutating func addM12Plant() {
        addRoundedBox(
            center: SIMD3<Float>(0.0, 0.18, 0.0), size: SIMD3<Float>(0.60, 0.36, 0.60),
            roundness: 0.45, color: MeshBuilder.m12Coral, params: MeshBuilder.m12Matte
        )
        addBox(center: SIMD3<Float>(0.0, 0.42, 0.0), size: SIMD3<Float>(0.68, 0.08, 0.68), color: MeshBuilder.m12Coral, params: MeshBuilder.m12Matte)
        let leaf = SIMD3<Float>(0.14, 0.46, 0.18)
        addBeam(SIMD3<Float>(0.0, 0.40, 0.0), SIMD3<Float>(0.0, 0.82, 0.0), width: 0.08, thickness: 0.08, color: SIMD3<Float>(0.22, 0.36, 0.16), params: MeshBuilder.m12Matte)
        for i in 0..<6 {
            let angle = Float(i) * 1.047
            let x = cosf(angle) * 0.24
            let z = sinf(angle) * 0.24
            addBeam(
                SIMD3<Float>(0.0, 0.72, 0.0), SIMD3<Float>(x, 0.88 + Float(i % 2) * 0.08, z),
                width: 0.20, thickness: 0.05, color: leaf, params: MeshBuilder.m12Cloth
            )
        }
        addBox(center: SIMD3<Float>(0.0, 0.96, 0.0), size: SIMD3<Float>(0.20, 0.08, 0.20), color: SIMD3<Float>(0.20, 0.50, 0.22), params: MeshBuilder.m12Matte)
    }

    private mutating func addM12Chair() {
        addBox(center: SIMD3<Float>(0.0, 0.48, 0.0), size: SIMD3<Float>(0.82, 0.12, 0.82), color: MeshBuilder.m12Wood, params: MeshBuilder.m12Matte)
        addBox(center: SIMD3<Float>(0.0, 0.76, -0.36), size: SIMD3<Float>(0.78, 0.48, 0.10), color: MeshBuilder.m12Wood, params: MeshBuilder.m12Matte)
        addRoundedBox(
            center: SIMD3<Float>(0.0, 0.55, 0.02), size: SIMD3<Float>(0.70, 0.07, 0.66),
            roundness: 0.35, color: SIMD3<Float>(0.22, 0.44, 0.52), params: MeshBuilder.m12Cloth
        )
        for x in [Float(-0.32), Float(0.32)] {
            for z in [Float(-0.30), Float(0.30)] {
                addBox(center: SIMD3<Float>(x, 0.22, z), size: SIMD3<Float>(0.09, 0.44, 0.09), color: MeshBuilder.m12DarkWood, params: MeshBuilder.m12Matte)
            }
        }
    }

    private mutating func addM12ClerkPlaceholder() {
        // Clerk NPCs are drawn as skinned characters by the renderer. This
        // prototype keeps a tiny stand marker for completeness.
        addBox(center: SIMD3<Float>(0.0, 0.05, 0.0), size: SIMD3<Float>(0.8, 0.1, 0.8), color: MeshBuilder.m12DarkSteel, params: MeshBuilder.m12Matte)
    }

    mutating func addM12Door() {
        addBox(center: SIMD3<Float>(-0.46, 0.5, 0.0), size: SIMD3<Float>(0.08, 1.0, 1.0), color: MeshBuilder.m12DarkWood, params: MeshBuilder.m12Matte)
        addBox(center: SIMD3<Float>(0.46, 0.5, 0.0), size: SIMD3<Float>(0.08, 1.0, 1.0), color: MeshBuilder.m12DarkWood, params: MeshBuilder.m12Matte)
        addBox(center: SIMD3<Float>(0.0, 0.96, 0.0), size: SIMD3<Float>(1.0, 0.08, 1.0), color: MeshBuilder.m12DarkWood, params: MeshBuilder.m12Matte)
        addBox(center: SIMD3<Float>(0.0, 0.47, 0.0), size: SIMD3<Float>(0.82, 0.90, 0.10), color: SIMD3<Float>(0.24, 0.48, 0.50), params: MeshBuilder.m12Matte)
        addBox(center: SIMD3<Float>(0.28, 0.50, 0.09), size: SIMD3<Float>(0.08, 0.08, 0.08), color: MeshBuilder.m12Gold, params: MeshBuilder.m12Metal)
    }

    static let m12LampColors: [SIMD3<Float>] = [
        SIMD3<Float>(0.80, 0.96, 1.0),
        SIMD3<Float>(1.0, 0.76, 0.84),
        SIMD3<Float>(1.0, 0.90, 0.68),
        SIMD3<Float>(1.0, 0.94, 0.80),
        SIMD3<Float>(1.0, 0.80, 0.56)
    ]

    mutating func addM12InteriorLamp(interiorIndex: Int) {
        let index = ((interiorIndex % MeshBuilder.m12LampColors.count) + MeshBuilder.m12LampColors.count) % MeshBuilder.m12LampColors.count
        addM12LampColor(MeshBuilder.m12LampColors[index])
    }

    // MARK: - M13 combat effect meshes

    static let m13Glow = SIMD4<Float>(0.0, 0.25, 1.8, 0.0)
    static let m13Light = SIMD4<Float>(0.0, 0.5, 1.2, 0.0)

    mutating func addM13Tracer() {
        addBox(
            center: SIMD3<Float>(0.0, 0.0, 0.0), size: SIMD3<Float>(1.0, 1.0, 1.0),
            color: SIMD3<Float>(1.0, 0.82, 0.42), params: MeshBuilder.m13Glow
        )
    }

    mutating func addM13MuzzleFlash() {
        addRoundedBox(
            center: SIMD3<Float>(0.0, 0.0, 0.0), size: SIMD3<Float>(1.0, 1.0, 1.0),
            roundness: 0.35, color: SIMD3<Float>(1.0, 0.78, 0.28), params: MeshBuilder.m13Glow
        )
    }

    mutating func addM13Spark() {
        addBox(
            center: SIMD3<Float>(0.0, 0.0, 0.0), size: SIMD3<Float>(1.0, 1.0, 1.0),
            color: SIMD3<Float>(1.0, 0.62, 0.20), params: MeshBuilder.m13Glow
        )
    }

    mutating func addM13Dust() {
        addRoundedBox(
            center: SIMD3<Float>(0.0, 0.0, 0.0), size: SIMD3<Float>(1.0, 1.0, 1.0),
            roundness: 0.45, color: SIMD3<Float>(0.58, 0.55, 0.50), params: MeshBuilder.m13Light
        )
    }

    mutating func addM13Blood() {
        addBox(
            center: SIMD3<Float>(0.0, 0.0, 0.0), size: SIMD3<Float>(1.0, 1.0, 1.0),
            color: SIMD3<Float>(0.46, 0.04, 0.05), params: MeshBuilder.m12Matte
        )
    }

    mutating func addM13Casing() {
        addRoundedBox(
            center: SIMD3<Float>(0.0, 0.0, 0.0), size: SIMD3<Float>(1.0, 1.0, 1.0),
            roundness: 0.25, color: SIMD3<Float>(0.86, 0.68, 0.28), params: MeshBuilder.m12Metal
        )
    }
}
