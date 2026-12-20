import Foundation
import simd

// M6 geometry: pedestrian outfit prototypes, held accessories, police cars,
// flashing lenses and light pools, helicopter hull and rotor, searchlight
// pool, spike strips and roadblock barriers. Everything is generated in code
// and share GPU-instanced prototypes; no downloaded art or network is used.

struct M6PedOutfit {
    let shirt: SIMD3<Float>
    let trousers: SIMD3<Float>
    let skin: SIMD3<Float>
    let hair: SIMD3<Float>
    let shoe: SIMD3<Float>
    let collar: SIMD3<Float>
    let hairStyle: Int
    let cap: Bool
    let badge: Bool

    static let all: [M6PedOutfit] = [
        // 0: teal shirt, navy trousers, tan skin, short dark hair.
        M6PedOutfit(
            shirt: SIMD3<Float>(0.09, 0.43, 0.48), trousers: SIMD3<Float>(0.070, 0.085, 0.140),
            skin: SIMD3<Float>(0.60, 0.41, 0.29), hair: SIMD3<Float>(0.055, 0.038, 0.028),
            shoe: SIMD3<Float>(0.22, 0.115, 0.060), collar: SIMD3<Float>(0.84, 0.82, 0.74),
            hairStyle: 0, cap: false, badge: false
        ),
        // 1: coral shirt, denim trousers, brown skin, long black hair.
        M6PedOutfit(
            shirt: SIMD3<Float>(0.74, 0.22, 0.16), trousers: SIMD3<Float>(0.10, 0.17, 0.29),
            skin: SIMD3<Float>(0.38, 0.25, 0.17), hair: SIMD3<Float>(0.025, 0.022, 0.020),
            shoe: SIMD3<Float>(0.78, 0.78, 0.76), collar: SIMD3<Float>(0.92, 0.88, 0.80),
            hairStyle: 1, cap: false, badge: false
        ),
        // 2: cream shirt, khaki trousers, pale skin, short blond hair.
        M6PedOutfit(
            shirt: SIMD3<Float>(0.86, 0.80, 0.62), trousers: SIMD3<Float>(0.48, 0.40, 0.25),
            skin: SIMD3<Float>(0.78, 0.60, 0.48), hair: SIMD3<Float>(0.62, 0.48, 0.25),
            shoe: SIMD3<Float>(0.28, 0.17, 0.10), collar: SIMD3<Float>(0.95, 0.93, 0.88),
            hairStyle: 0, cap: false, badge: false
        ),
        // 3: yellow shirt, charcoal trousers, deep brown skin, bun.
        M6PedOutfit(
            shirt: SIMD3<Float>(0.86, 0.66, 0.12), trousers: SIMD3<Float>(0.075, 0.080, 0.090),
            skin: SIMD3<Float>(0.24, 0.15, 0.10), hair: SIMD3<Float>(0.020, 0.018, 0.016),
            shoe: SIMD3<Float>(0.82, 0.82, 0.80), collar: SIMD3<Float>(0.95, 0.90, 0.68),
            hairStyle: 2, cap: false, badge: false
        ),
        // 4: forest green shirt, olive trousers, medium skin, long brown hair.
        M6PedOutfit(
            shirt: SIMD3<Float>(0.14, 0.36, 0.20), trousers: SIMD3<Float>(0.30, 0.31, 0.17),
            skin: SIMD3<Float>(0.52, 0.35, 0.24), hair: SIMD3<Float>(0.20, 0.12, 0.06),
            shoe: SIMD3<Float>(0.12, 0.09, 0.06), collar: SIMD3<Float>(0.82, 0.86, 0.74),
            hairStyle: 1, cap: false, badge: false
        ),
        // 5: violet shirt, slate trousers, olive skin, dark bun.
        M6PedOutfit(
            shirt: SIMD3<Float>(0.38, 0.22, 0.52), trousers: SIMD3<Float>(0.22, 0.24, 0.28),
            skin: SIMD3<Float>(0.55, 0.41, 0.27), hair: SIMD3<Float>(0.030, 0.025, 0.022),
            shoe: SIMD3<Float>(0.32, 0.08, 0.07), collar: SIMD3<Float>(0.86, 0.82, 0.90),
            hairStyle: 2, cap: false, badge: false
        ),
        // 6: white shirt, blue trousers, light brown skin, auburn curls.
        M6PedOutfit(
            shirt: SIMD3<Float>(0.86, 0.86, 0.84), trousers: SIMD3<Float>(0.11, 0.20, 0.38),
            skin: SIMD3<Float>(0.68, 0.50, 0.36), hair: SIMD3<Float>(0.36, 0.16, 0.07),
            shoe: SIMD3<Float>(0.42, 0.28, 0.15), collar: SIMD3<Float>(0.95, 0.93, 0.88),
            hairStyle: 3, cap: false, badge: false
        ),
        // 7: police officer: navy uniform, peaked cap and gold badge.
        M6PedOutfit(
            shirt: SIMD3<Float>(0.040, 0.065, 0.125), trousers: SIMD3<Float>(0.030, 0.045, 0.085),
            skin: SIMD3<Float>(0.60, 0.41, 0.29), hair: SIMD3<Float>(0.050, 0.036, 0.028),
            shoe: SIMD3<Float>(0.035, 0.035, 0.040), collar: SIMD3<Float>(0.050, 0.080, 0.150),
            hairStyle: 0, cap: true, badge: true
        )
    ]

    static func outfit(style: Int) -> M6PedOutfit {
        let index = min(max(style, 0), all.count - 1)
        return all[index]
    }
}

/// 5 x 7 block capitals used for POLICE door and hull lettering.
enum M6BlockFont {
    static let glyphs: [Character: [String]] = [
        "P": ["11110", "10001", "10001", "11110", "10000", "10000", "10000"],
        "O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
        "L": ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
        "I": ["11111", "00100", "00100", "00100", "00100", "00100", "11111"],
        "C": ["01110", "10001", "10000", "10000", "10000", "10001", "01110"],
        "E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"]
    ]
}

extension MeshBuilder {
    // MARK: - M6 pedestrian outfits

    mutating func addM6CharacterOutfit(style: Int, part: Int) {
        let outfit = M6PedOutfit.outfit(style: style)
        switch part {
        case 0:
            addCharacterHips(
                trousers: outfit.trousers, beltColor: outfit.trousers * 0.42,
                buckle: outfit.badge ? SIMD3<Float>(0.86, 0.69, 0.24) : SIMD3<Float>(0.72, 0.62, 0.34)
            )
        case 1:
            addCharacterTorso(shirt: outfit.shirt, skin: outfit.skin, collar: outfit.collar, badge: outfit.badge)
        case 2:
            addCharacterNeck(skin: outfit.skin)
        case 3:
            addCharacterHead(skin: outfit.skin, hair: outfit.hair, hairStyle: outfit.hairStyle, cap: outfit.cap)
        case 4:
            addCharacterUpperArm(shirt: outfit.shirt, skin: outfit.skin)
        case 5:
            addCharacterLowerArm(skin: outfit.skin)
        case 6:
            addCharacterHand(skin: outfit.skin)
        case 7:
            addCharacterUpperLeg(trousers: outfit.trousers)
        case 8:
            addCharacterLowerLeg(trousers: outfit.trousers)
        default:
            addCharacterFoot(shoe: outfit.shoe)
        }
    }

    // MARK: - Held accessories

    /// Shopping bag / tote. Origin is the grip at the top of the straps; the
    /// bag hangs down -Y so it can be attached to the left hand transform.
    mutating func addM6Bag() {
        let canvas = SIMD3<Float>(0.54, 0.38, 0.22)
        let canvasParams = SIMD4<Float>(0.0, 0.84, 0.0, 0.0)
        let canvasDark = canvas * 0.72
        let strap = SIMD3<Float>(0.20, 0.13, 0.08)
        let strapParams = SIMD4<Float>(0.0, 0.76, 0.0, 0.0)
        let printColor = SIMD3<Float>(0.86, 0.78, 0.62)
        let printParams = SIMD4<Float>(0.0, 0.70, 0.0, 0.0)
        // Two handle loops from the grip down to the bag mouth.
        for z in [Float(-1.0), Float(1.0)] {
            addBeam(SIMD3<Float>(0.0, 0.0, z * 0.036), SIMD3<Float>(0.0, -0.085, z * 0.105), width: 0.022, thickness: 0.018, color: strap, params: strapParams)
            addBeam(SIMD3<Float>(0.0, 0.0, z * 0.036), SIMD3<Float>(0.0, -0.085, z * 0.012), width: 0.022, thickness: 0.018, color: strap, params: strapParams)
            addBeam(SIMD3<Float>(0.0, -0.085, z * 0.105), SIMD3<Float>(0.0, -0.145, z * 0.150), width: 0.024, thickness: 0.018, color: strap, params: strapParams)
            addBeam(SIMD3<Float>(0.0, -0.085, z * 0.012), SIMD3<Float>(0.0, -0.145, z * 0.012), width: 0.024, thickness: 0.018, color: strap, params: strapParams)
        }
        // Soft canvas body with rounded bottom corners.
        addRoundedBox(
            center: SIMD3<Float>(0.0, -0.315, 0.0), size: SIMD3<Float>(0.145, 0.350, 0.365),
            roundness: 0.28, color: canvas, params: canvasParams
        )
        // Side gussets, dark bottom panel and top hem.
        for side in [Float(-1.0), Float(1.0)] {
            addRoundedBox(
                center: SIMD3<Float>(side * 0.070, -0.320, 0.0), size: SIMD3<Float>(0.018, 0.300, 0.315),
                roundness: 0.30, color: canvasDark, params: canvasParams
            )
            addBeam(
                SIMD3<Float>(side * 0.074, -0.150, -0.150), SIMD3<Float>(side * 0.074, -0.150, 0.150),
                width: 0.022, thickness: 0.020, color: canvasDark, params: canvasParams
            )
        }
        addRoundedBox(
            center: SIMD3<Float>(0.0, -0.470, 0.0), size: SIMD3<Float>(0.150, 0.085, 0.370),
            roundness: 0.34, color: canvasDark, params: canvasParams
        )
        addRoundedBox(
            center: SIMD3<Float>(0.0, -0.128, 0.0), size: SIMD3<Float>(0.152, 0.036, 0.372),
            roundness: 0.30, color: canvasDark, params: canvasParams
        )
        // Front printed panel and zip seam.
        for face in [Float(1.0), Float(-1.0)] {
            addRoundedBox(
                center: SIMD3<Float>(face * 0.075, -0.330, 0.0), size: SIMD3<Float>(0.014, 0.185, 0.235),
                roundness: 0.28, color: printColor, params: printParams
            )
            addRoundedBox(
                center: SIMD3<Float>(face * 0.083, -0.330, 0.0), size: SIMD3<Float>(0.010, 0.060, 0.150),
                roundness: 0.30, color: canvas, params: canvasParams
            )
            addRoundedBox(
                center: SIMD3<Float>(face * 0.082, -0.168, 0.0), size: SIMD3<Float>(0.012, 0.018, 0.330),
                roundness: 0.40, color: SIMD3<Float>(0.72, 0.66, 0.54), params: printParams
            )
        }
        // Small metal ring at the grip.
        addEllipsoid(
            center: SIMD3<Float>(0.0, -0.006, 0.0), radii: SIMD3<Float>(0.026, 0.020, 0.026),
            rings: 5, sectors: 10, color: SIMD3<Float>(0.78, 0.80, 0.82),
            params: SIMD4<Float>(0.9, 0.18, 0.0, 0.0)
        )
    }

    /// Smartphone held in the right hand. Origin at palm; screen faces +Z.
    mutating func addM6Phone() {
        let frame = SIMD3<Float>(0.022, 0.025, 0.032)
        let frameParams = SIMD4<Float>(0.55, 0.28, 0.0, 0.0)
        let screen = SIMD3<Float>(0.10, 0.58, 0.88)
        let screenParams = SIMD4<Float>(0.0, 0.16, 2.6, 3.0)
        addRoundedBox(
            center: SIMD3<Float>(0.0, 0.0, 0.0), size: SIMD3<Float>(0.078, 0.152, 0.014),
            roundness: 0.36, color: frame, params: frameParams
        )
        addRoundedBox(
            center: SIMD3<Float>(0.0, 0.004, 0.0085), size: SIMD3<Float>(0.064, 0.126, 0.004),
            roundness: 0.28, color: screen, params: screenParams
        )
        addRoundedBox(
            center: SIMD3<Float>(0.0, 0.066, 0.011), size: SIMD3<Float>(0.022, 0.006, 0.004),
            roundness: 0.40, color: frame, params: frameParams
        )
        addEllipsoid(
            center: SIMD3<Float>(0.0, -0.062, 0.011), radii: SIMD3<Float>(0.014, 0.014, 0.003),
            rings: 4, sectors: 8, color: frame * 1.5, params: frameParams
        )
        addEllipsoid(
            center: SIMD3<Float>(0.022, 0.060, -0.009), radii: SIMD3<Float>(0.009, 0.009, 0.004),
            rings: 4, sectors: 8, color: SIMD3<Float>(0.03, 0.035, 0.045), params: frameParams
        )
    }

    // MARK: - M6 police cars

    /// Draws block-capital text on a YZ plane at a given X (car doors/hull).
    mutating func addM6SideText(
        _ text: String,
        x: Float,
        yCenter: Float,
        zCenter: Float,
        cell: Float,
        thickness: Float,
        color: SIMD3<Float>,
        params: SIMD4<Float>
    ) {
        let characters = Array(text)
        guard !characters.isEmpty else { return }
        let glyphWidth = 5
        let glyphHeight = 7
        let gap = max(cell * 0.45, 0.004)
        let totalWidth = Float(characters.count * glyphWidth) * cell + Float(max(characters.count - 1, 0)) * gap
        let startZ = zCenter - totalWidth * 0.5
        let topY = yCenter + Float(glyphHeight) * cell * 0.5
        for (charIndex, character) in characters.enumerated() {
            guard let rows = M6BlockFont.glyphs[character] else { continue }
            let charZ = startZ + Float(charIndex) * (Float(glyphWidth) * cell + gap)
            for (rowIndex, row) in rows.enumerated() {
                let cells = Array(row)
                for (columnIndex, bit) in cells.enumerated() where bit == "1" {
                    let cz = charZ + (Float(columnIndex) + 0.5) * cell
                    let cy = topY - (Float(rowIndex) + 0.5) * cell
                    addBox(
                        center: SIMD3<Float>(x, cy, cz),
                        size: SIMD3<Float>(thickness, cell * 0.94, cell * 0.94),
                        color: color, params: params
                    )
                }
            }
        }
    }

    /// Black-and-white police cruiser or interceptor built on the M5 car
    /// body: white roof and doors, blue stripe, gold shield, POLICE door
    /// lettering, push bar, spotlight, antenna and roof light bar mount.
    mutating func addM6PoliceCar(kind: CarKind) {
        addM5CarBody(kind: kind, livery: .police)
        let def = CarCatalog.definition(for: kind)
        let L = def.halfLength
        let W = def.halfWidth
        let hw = W * 0.86
        let zHull = L - 0.21
        let bottom: Float = kind == .coupe ? 0.29 : 0.31
        let lowerH: Float = kind == .coupe ? 0.50 : 0.55
        let belt = bottom + lowerH * 0.96
        let white = SIMD3<Float>(0.87, 0.88, 0.89)
        let whiteParams = SIMD4<Float>(0.10, 0.34, 0.0, 0.0)
        let blue = SIMD3<Float>(0.055, 0.20, 0.56)
        let blueParams = SIMD4<Float>(0.25, 0.34, 0.0, 0.0)
        let gold = SIMD3<Float>(0.88, 0.69, 0.24)
        let goldParams = SIMD4<Float>(0.86, 0.22, 0.0, 0.0)
        let steel = SIMD3<Float>(0.10, 0.11, 0.13)
        let steelParams = SIMD4<Float>(0.82, 0.34, 0.0, 0.0)
        let dark = SIMD3<Float>(0.020, 0.022, 0.028)
        let darkParams = SIMD4<Float>(0.20, 0.52, 0.0, 0.0)
        let textInk = SIMD3<Float>(0.025, 0.040, 0.080)
        let textParams = SIMD4<Float>(0.0, 0.48, 0.0, 0.0)

        // M31: white roof panel sits on the coupe/sedan roof.
        // M32: curved white roof patch follows the crowned roof and tumblehome.
        // M35: matches the closed M35 roof shell exactly (same roof plane,
        // roof edge and tumblehome) so the white panel never floats.
        let yRoof = belt + (kind == .coupe ? 0.39 : 0.50)
        let zNose = zHull
        let zFront = kind == .coupe ? zNose * 0.25 : zNose * 0.30
        let zRear = kind == .coupe ? -zNose * 0.61 : -zNose * 0.58
        let insetFront: Float = kind == .coupe ? 0.48 : 0.34
        let insetRear: Float = kind == .coupe ? 0.52 : 0.30
        let zFT = zFront - insetFront
        let zRT = zRear + insetRear
        let wT = hw * (kind == .coupe ? 0.70 : 0.78)
        var roofGrid = [[SIMD3<Float>]]()
        let roofRows = 9
        let roofCols = 13
        for i in 0..<roofRows {
            let t = 0.02 + 0.96 * Float(i) / Float(roofRows - 1)
            var row: [SIMD3<Float>] = []
            for j in 0..<roofCols {
                let u = (Float(j) / Float(roofCols - 1) * 2.0 - 1.0) * 0.96
                row.append(M35RoofRules.roofPoint(
                    u: u, t: t, zFT: zFT, zRT: zRT, wT: wT, yRoof: yRoof,
                    L: L, variant: .none
                ) + SIMD3<Float>(0, 0.0025, 0))
            }
            roofGrid.append(row)
        }
        addM32Grid(roofGrid, color: white, params: whiteParams, hint: SIMD3<Float>(0, 1, 0))

        // White doors, blue belt stripe, gold shield and POLICE lettering.
        // M32: door livery panels and stripe follow the curved body side.
        let doorTop = belt + 0.085
        let doorBottom = belt - 0.395
        let doorHeight = doorTop - doorBottom
        let doorLength = zHull * 0.84
        for side in [Float(-1.0), Float(1.0)] {
            var whiteGrid = [[SIMD3<Float>]]()
            for i in 0..<7 {
                let v = Float(i) / 6.0
                let y = doorTop + (doorBottom - doorTop) * v
                var row: [SIMD3<Float>] = []
                for j in 0..<11 {
                    let u = (Float(j) / 10.0 - 0.5) * doorLength
                    let z = u + 0.015
                    let sx = M32BodyCraft.bodySideX(
                        kind: kind, def: def, y: y, z: z, axleZ: def.wheelbase * 0.5
                    )
                    let panelZ = 0.004 + 0.004 * (1.0 - v)
                    row.append(SIMD3<Float>(side * (sx + panelZ), y, z))
                }
                whiteGrid.append(row)
            }
            addM32Grid(whiteGrid, color: white, params: whiteParams, hint: SIMD3<Float>(side, 0.0, 0.0))
            let stripeY = belt - 0.245
            var stripeGrid = [[SIMD3<Float>]]()
            for i in 0..<3 {
                let y = stripeY + (0.036 - 0.072 * Float(i) / 2.0)
                var row: [SIMD3<Float>] = []
                for j in 0..<11 {
                    let z = (Float(j) / 10.0 - 0.5) * doorLength * 0.96 + 0.015
                    let sx = M32BodyCraft.bodySideX(
                        kind: kind, def: def, y: y, z: z, axleZ: def.wheelbase * 0.5
                    )
                    row.append(SIMD3<Float>(side * (sx + 0.011), y, z))
                }
                stripeGrid.append(row)
            }
            addM32Grid(stripeGrid, color: blue, params: blueParams, hint: SIMD3<Float>(side, 0.0, 0.0))
            let shieldZ = zHull * 0.25
            let shieldY = belt - 0.030
            let shieldX = M32BodyCraft.bodySideX(
                kind: kind, def: def, y: shieldY, z: shieldZ, axleZ: def.wheelbase * 0.5
            )
            addRoundedBox(
                center: SIMD3<Float>(side * (shieldX + 0.015), shieldY, shieldZ),
                size: SIMD3<Float>(0.016, 0.105, 0.090), roundness: 0.36,
                color: gold, params: goldParams
            )
            addEllipsoid(
                center: SIMD3<Float>(side * (shieldX + 0.024), shieldY, shieldZ),
                radii: SIMD3<Float>(0.010, 0.034, 0.028), rings: 5, sectors: 9,
                color: gold * 1.08, params: goldParams
            )
            let textZ = -zHull * 0.22
            let textY = belt - 0.088
            let textX = M32BodyCraft.bodySideX(
                kind: kind, def: def, y: textY, z: textZ, axleZ: def.wheelbase * 0.5
            )
            addM6SideText(
                "POLICE", x: side * (textX + 0.011), yCenter: textY, zCenter: textZ,
                cell: 0.024, thickness: 0.012, color: textInk, params: textParams
            )
            // Small unit number plate on the front fender.
            let plateZ = zHull * 0.66
            let plateY = belt - 0.12
            let plateX = M32BodyCraft.bodySideX(
                kind: kind, def: def, y: plateY, z: plateZ, axleZ: def.wheelbase * 0.5
            )
            addRoundedBox(
                center: SIMD3<Float>(side * (plateX + 0.008), plateY, plateZ),
                size: SIMD3<Float>(0.014, 0.070, 0.16), roundness: 0.3,
                color: white, params: whiteParams
            )
        }

        // Push bar: uprights, three cross bars, braces and frame mounts.
        let barZ = L - 0.04
        for side in [Float(-1.0), Float(1.0)] {
            addBeam(
                SIMD3<Float>(side * hw * 0.56, bottom + 0.02, barZ),
                SIMD3<Float>(side * hw * 0.56, belt + 0.02, barZ),
                width: 0.066, thickness: 0.066, color: steel, params: steelParams
            )
            addBeam(
                SIMD3<Float>(side * hw * 0.44, bottom + 0.11, L - 0.10),
                SIMD3<Float>(side * hw * 0.56, bottom + 0.20, barZ),
                width: 0.055, thickness: 0.055, color: steel, params: steelParams
            )
            addRoundedBox(
                center: SIMD3<Float>(side * hw * 0.56, bottom + 0.012, barZ),
                size: SIMD3<Float>(0.10, 0.045, 0.10), roundness: 0.4,
                color: dark, params: darkParams
            )
        }
        for barY in [bottom + 0.17, bottom + 0.37, belt - 0.015] {
            addBeam(
                SIMD3<Float>(-hw * 0.82, barY, barZ), SIMD3<Float>(hw * 0.82, barY, barZ),
                width: 0.062, thickness: 0.062, color: steel, params: steelParams
            )
        }
        addBeam(
            SIMD3<Float>(0.0, bottom + 0.09, barZ), SIMD3<Float>(0.0, belt + 0.0, barZ),
            width: 0.055, thickness: 0.055, color: steel, params: steelParams
        )

        // Roof light bar mount. The flashing red/blue lenses are separate
        // prototypes placed from the shared `policeLightBarLocal` constants.
        let bar = CityProto.policeLightBarLocal(kind: kind)
        let barY = bar.y
        let lightZ = bar.z
        let halfBar = bar.halfWidth
        let roofTopY = yRoof + 0.030
        // M36: near-black matte roof bar with permanent red and blue lenses.
        let m36BarColor = SIMD3<Float>(0.018, 0.020, 0.025)
        let m36BarParams = SIMD4<Float>(0.08, 0.62, 0.0, 0.0)
        addRoundedBox(
            center: SIMD3<Float>(0.0, barY, lightZ),
            size: SIMD3<Float>(halfBar * 2.0 + 0.20, 0.052, 0.25), roundness: 0.34,
            color: m36BarColor, params: m36BarParams
        )
        let m36LensY = barY + 0.046
        addRoundedBox(
            center: SIMD3<Float>(-halfBar * 0.50 - 0.145, m36LensY, lightZ),
            size: SIMD3<Float>(0.40, 0.105, 0.21), roundness: 0.34,
            color: SIMD3<Float>(0.86, 0.045, 0.035),
            params: SIMD4<Float>(0.10, 0.22, 0.42, 0.0)
        )
        addRoundedBox(
            center: SIMD3<Float>(halfBar * 0.50 + 0.145, m36LensY, lightZ),
            size: SIMD3<Float>(0.40, 0.105, 0.21), roundness: 0.34,
            color: SIMD3<Float>(0.04, 0.16, 0.86),
            params: SIMD4<Float>(0.10, 0.22, 0.42, 0.0)
        )
        for side in [Float(-1.0), Float(1.0)] {
            let legH = max(barY - roofTopY + 0.020, 0.060)
            addRoundedBox(
                center: SIMD3<Float>(side * halfBar * 0.72, (roofTopY + barY) * 0.5 - 0.004, lightZ),
                size: SIMD3<Float>(0.090, legH, 0.140), roundness: 0.35,
                color: m36BarColor, params: m36BarParams
            )
            addRoundedBox(
                center: SIMD3<Float>(side * (halfBar + 0.045), barY + 0.010, lightZ),
                size: SIMD3<Float>(0.11, 0.090, 0.22), roundness: 0.40,
                color: m36BarColor, params: m36BarParams
            )
        }
        // Centre siren controller / clear lamp block.
        addRoundedBox(
            center: SIMD3<Float>(0.0, barY + 0.036, lightZ),
            size: SIMD3<Float>(0.20, 0.078, 0.205), roundness: 0.40,
            color: m36BarColor, params: m36BarParams
        )

        // Driver spotlight, whip antenna and extra radio dome.
        addEllipsoid(
            center: SIMD3<Float>(hw * 0.78, belt + 0.155, zHull * 0.22),
            radii: SIMD3<Float>(0.078, 0.072, 0.090), rings: 6, sectors: 12,
            color: steel, params: steelParams
        )
        addBeam(
            SIMD3<Float>(hw * 0.70, belt + 0.105, zHull * 0.22),
            SIMD3<Float>(hw * 0.78, belt + 0.155, zHull * 0.22),
            width: 0.042, thickness: 0.042, color: steel, params: steelParams
        )
        addEllipsoid(
            center: SIMD3<Float>(hw * 0.78, belt + 0.155, zHull * 0.22 + 0.078),
            radii: SIMD3<Float>(0.055, 0.052, 0.022), rings: 5, sectors: 10,
            color: SIMD3<Float>(0.86, 0.89, 0.91), params: SIMD4<Float>(0.7, 0.10, 0.0, 8.0)
        )
        addBeam(
            SIMD3<Float>(-hw * 0.50, belt + 0.02, -zHull * 0.70),
            SIMD3<Float>(-hw * 0.54, belt + 0.54, -zHull * 0.78),
            width: 0.018, thickness: 0.018, color: steel, params: steelParams
        )
        addEllipsoid(
            center: SIMD3<Float>(hw * 0.30, belt + 0.035, -zHull * 0.60),
            radii: SIMD3<Float>(0.040, 0.036, 0.045), rings: 5, sectors: 8,
            color: dark, params: darkParams
        )
    }

    // MARK: - Police lenses and light pools

    mutating func addM6PoliceLens(color: SIMD3<Float>, strength: Float) {
        let params = SIMD4<Float>(0.0, 0.16, strength, 3.0)
        addRoundedBox(
            center: SIMD3<Float>(0.0, 0.0, 0.0), size: SIMD3<Float>(0.42, 0.125, 0.19),
            roundness: 0.42, color: color, params: params
        )
        addRoundedBox(
            center: SIMD3<Float>(0.0, 0.012, 0.0), size: SIMD3<Float>(0.33, 0.100, 0.205),
            roundness: 0.45, color: color * 1.18, params: params
        )
        for z in [Float(-0.062), Float(0.0), Float(0.062)] {
            addRoundedBox(
                center: SIMD3<Float>(0.0, 0.050, z), size: SIMD3<Float>(0.29, 0.018, 0.022),
                roundness: 0.4, color: color * 0.55, params: params
            )
        }
    }

    /// M25 soft radial police light pool: one quad, flag 25, discarded by day.
    mutating func addM6PolicePool(color: SIMD3<Float>) {
        addM25PoolQuad(
            center: SIMD3<Float>(0.0, 0.0, 0.0),
            radius: 1.0,
            color: color,
            strength: 1.05
        )
    }

    // MARK: - Police helicopter

    mutating func addM6HelicopterBody() {
        let navy = SIMD3<Float>(0.030, 0.050, 0.090)
        let navyParams = SIMD4<Float>(0.46, 0.22, 0.0, 0.0)
        let white = SIMD3<Float>(0.86, 0.87, 0.89)
        let whiteParams = SIMD4<Float>(0.10, 0.32, 0.0, 0.0)
        let glass = SIMD3<Float>(0.020, 0.036, 0.052)
        let glassParams = SIMD4<Float>(0.88, 0.05, 0.0, 8.0)
        let steel = SIMD3<Float>(0.16, 0.17, 0.19)
        let steelParams = SIMD4<Float>(0.82, 0.30, 0.0, 0.0)
        let dark = SIMD3<Float>(0.025, 0.028, 0.034)
        let darkParams = SIMD4<Float>(0.2, 0.55, 0.0, 0.0)
        let gold = SIMD3<Float>(0.88, 0.69, 0.24)
        let goldParams = SIMD4<Float>(0.86, 0.22, 0.0, 0.0)

        // Main cabin, tapering toward the tail boom.
        addZLoft([
            ZLoftSection(z: -2.60, cx: 0, cy: 0.10, rx: 0.30, ry: 0.30, exponent: 0.72),
            ZLoftSection(z: -2.00, cx: 0, cy: 0.10, rx: 0.64, ry: 0.62, exponent: 0.72),
            ZLoftSection(z: -1.10, cx: 0, cy: 0.10, rx: 0.90, ry: 0.86, exponent: 0.72),
            ZLoftSection(z: 0.10, cx: 0, cy: 0.10, rx: 0.98, ry: 0.92, exponent: 0.72),
            ZLoftSection(z: 1.35, cx: 0, cy: 0.06, rx: 0.94, ry: 0.86, exponent: 0.72)
        ], ringCount: 24, color: navy, params: navyParams)
        // Dark glass cockpit nose.
        addZLoft([
            ZLoftSection(z: 1.30, cx: 0, cy: 0.04, rx: 0.925, ry: 0.84, exponent: 0.72),
            ZLoftSection(z: 1.85, cx: 0, cy: -0.02, rx: 0.80, ry: 0.70, exponent: 0.72),
            ZLoftSection(z: 2.30, cx: 0, cy: -0.10, rx: 0.58, ry: 0.50, exponent: 0.72),
            ZLoftSection(z: 2.58, cx: 0, cy: -0.16, rx: 0.30, ry: 0.28, exponent: 0.76)
        ], ringCount: 22, color: glass, params: glassParams)
        // Cabin roof spine, windshield frame and door glass.
        addRoundedBox(
            center: SIMD3<Float>(0.0, 0.92, 0.35), size: SIMD3<Float>(1.10, 0.20, 2.35),
            roundness: 0.42, color: navy, params: navyParams
        )
        for side in [Float(-1.0), Float(1.0)] {
            addRoundedBox(
                center: SIMD3<Float>(side * 0.950, 0.36, 0.42), size: SIMD3<Float>(0.035, 0.44, 1.12),
                roundness: 0.24, color: glass, params: glassParams
            )
            addBeam(
                SIMD3<Float>(side * 0.55, 0.86, 1.45), SIMD3<Float>(side * 0.52, 0.25, 2.40),
                width: 0.07, thickness: 0.07, color: navy, params: navyParams
            )
            // White livery stripe and POLICE hull lettering.
            addRoundedBox(
                center: SIMD3<Float>(side * 0.962, -0.08, 0.05), size: SIMD3<Float>(0.032, 0.16, 2.85),
                roundness: 0.30, color: white, params: whiteParams
            )
            addM6SideText(
                "POLICE", x: side * 0.982, yCenter: 0.28, zCenter: 0.02,
                cell: 0.034, thickness: 0.012, color: white, params: whiteParams
            )
            addRoundedBox(
                center: SIMD3<Float>(side * 0.975, 0.20, -0.90), size: SIMD3<Float>(0.022, 0.14, 0.13),
                roundness: 0.36, color: gold, params: goldParams
            )
        }
        // Engine and transmission cowling behind the rotor mast.
        addRoundedBox(
            center: SIMD3<Float>(0.0, 0.80, -0.85), size: SIMD3<Float>(1.06, 0.44, 1.95),
            roundness: 0.40, color: navy, params: navyParams
        )
        addRoundedBox(
            center: SIMD3<Float>(0.0, 1.03, -0.55), size: SIMD3<Float>(0.62, 0.10, 0.86),
            roundness: 0.40, color: dark, params: darkParams
        )
        for k in 0..<5 {
            addRoundedBox(
                center: SIMD3<Float>(0.0, 1.07, -0.22 - Float(k) * 0.16), size: SIMD3<Float>(0.46, 0.025, 0.07),
                roundness: 0.4, color: steel, params: steelParams
            )
        }
        for side in [Float(-1.0), Float(1.0)] {
            // Twin exhaust stacks.
            addZLoft([
                ZLoftSection(z: -1.75, cx: side * 0.42, cy: 0.78, rx: 0.090, ry: 0.090, exponent: 0.95),
                ZLoftSection(z: -2.20, cx: side * 0.42, cy: 0.82, rx: 0.105, ry: 0.105, exponent: 0.95)
            ], ringCount: 12, color: steel, params: steelParams)
            addZLoft([
                ZLoftSection(z: -2.205, cx: side * 0.42, cy: 0.82, rx: 0.075, ry: 0.075, exponent: 0.95),
                ZLoftSection(z: -2.24, cx: side * 0.42, cy: 0.82, rx: 0.075, ry: 0.075, exponent: 0.95)
            ], ringCount: 12, color: dark, params: darkParams)
        }
        // Rotor mast and hub base.
        addYLoft([
            YLoftSection(y: 0.98, cx: 0.0, cz: 0.15, rx: 0.16, rz: 0.16, exponent: 0.9),
            YLoftSection(y: 1.20, cx: 0.0, cz: 0.15, rx: 0.11, rz: 0.11, exponent: 0.9),
            YLoftSection(y: 1.32, cx: 0.0, cz: 0.15, rx: 0.17, rz: 0.17, exponent: 0.9)
        ], ringCount: 14, color: steel, params: steelParams)
        // Tail boom, fin, stabiliser and small tail rotor.
        addZLoft([
            ZLoftSection(z: -2.30, cx: 0, cy: 0.14, rx: 0.24, ry: 0.24, exponent: 0.85),
            ZLoftSection(z: -3.40, cx: 0, cy: 0.18, rx: 0.17, ry: 0.18, exponent: 0.85),
            ZLoftSection(z: -4.60, cx: 0, cy: 0.24, rx: 0.12, ry: 0.13, exponent: 0.85),
            ZLoftSection(z: -5.55, cx: 0, cy: 0.28, rx: 0.075, ry: 0.085, exponent: 0.85)
        ], ringCount: 16, color: navy, params: navyParams)
        addRoundedBox(
            center: SIMD3<Float>(0.0, 0.74, -5.25), size: SIMD3<Float>(0.11, 1.25, 0.60),
            roundness: 0.38, color: navy, params: navyParams
        )
        addRoundedBox(
            center: SIMD3<Float>(0.0, 1.30, -4.98), size: SIMD3<Float>(0.12, 0.16, 0.44),
            roundness: 0.36, color: white, params: whiteParams
        )
        addRoundedBox(
            center: SIMD3<Float>(0.0, 0.26, -4.55), size: SIMD3<Float>(2.05, 0.065, 0.36),
            roundness: 0.35, color: navy, params: navyParams
        )
        for side in [Float(-1.0), Float(1.0)] {
            addRoundedBox(
                center: SIMD3<Float>(side * 0.96, 0.26, -4.55), size: SIMD3<Float>(0.08, 0.24, 0.30),
                roundness: 0.35, color: white, params: whiteParams
            )
        }
        addZLoft([
            ZLoftSection(z: -5.42, cx: 0, cy: 0.74, rx: 0.05, ry: 0.05, exponent: 0.9),
            ZLoftSection(z: -5.62, cx: 0, cy: 0.74, rx: 0.05, ry: 0.05, exponent: 0.9)
        ], ringCount: 10, color: steel, params: steelParams)
        for k in 0..<2 {
            let angle = Float(k) * Float.pi * 0.5 + 0.3
            addBeam(
                SIMD3<Float>(0.07, 0.74, -5.58),
                SIMD3<Float>(0.07 + cosf(angle) * 0.62, 0.74 + sinf(angle) * 0.62, -5.58),
                width: 0.10, thickness: 0.035, color: dark, params: darkParams
            )
        }
        // Landing skids with curved front tips and struts.
        for side in [Float(-1.0), Float(1.0)] {
            let x = side * 0.90
            addZLoft([
                ZLoftSection(z: -1.45, cx: x, cy: -1.12, rx: 0.065, ry: 0.065, exponent: 0.92),
                ZLoftSection(z: 0.20, cx: x, cy: -1.14, rx: 0.070, ry: 0.070, exponent: 0.92),
                ZLoftSection(z: 1.55, cx: x, cy: -1.12, rx: 0.065, ry: 0.065, exponent: 0.92)
            ], ringCount: 12, color: steel, params: steelParams)
            addBeam(
                SIMD3<Float>(x, -1.12, 1.55), SIMD3<Float>(x, -0.96, 2.02),
                width: 0.11, thickness: 0.11, color: steel, params: steelParams
            )
            for z in [Float(-0.70), Float(0.85)] {
                addBeam(
                    SIMD3<Float>(side * 0.58, -0.62, z), SIMD3<Float>(x, -1.12, z),
                    width: 0.075, thickness: 0.075, color: steel, params: steelParams
                )
            }
            addBeam(
                SIMD3<Float>(side * 0.58, -0.62, -0.70), SIMD3<Float>(side * 0.58, -0.62, 0.85),
                width: 0.065, thickness: 0.065, color: steel, params: steelParams
            )
        }
        // Searchlight housing under the nose.
        addRoundedBox(
            center: SIMD3<Float>(0.0, -0.55, 1.90), size: SIMD3<Float>(0.36, 0.30, 0.36),
            roundness: 0.40, color: dark, params: darkParams
        )
        addBeam(
            SIMD3<Float>(0.0, -0.40, 1.80), SIMD3<Float>(0.0, -0.62, 0.25),
            width: 0.06, thickness: 0.06, color: steel, params: steelParams
        )
        addEllipsoid(
            center: SIMD3<Float>(0.0, -0.55, 2.085), radii: SIMD3<Float>(0.135, 0.135, 0.030),
            rings: 6, sectors: 12, color: SIMD3<Float>(0.94, 0.92, 0.84),
            params: SIMD4<Float>(0.2, 0.12, 2.2, 3.0)
        )
    }

    mutating func addM6HelicopterRotor() {
        let hub = SIMD3<Float>(0.11, 0.12, 0.14)
        let hubParams = SIMD4<Float>(0.82, 0.30, 0.0, 0.0)
        let blade = SIMD3<Float>(0.045, 0.050, 0.060)
        let bladeParams = SIMD4<Float>(0.25, 0.46, 0.0, 0.0)
        let tipColor = SIMD3<Float>(0.88, 0.70, 0.12)
        let tipParams = SIMD4<Float>(0.15, 0.40, 0.0, 0.0)
        addYLoft([
            YLoftSection(y: -0.12, cx: 0, cz: 0, rx: 0.17, rz: 0.17, exponent: 0.9),
            YLoftSection(y: 0.06, cx: 0, cz: 0, rx: 0.21, rz: 0.21, exponent: 0.9),
            YLoftSection(y: 0.16, cx: 0, cz: 0, rx: 0.10, rz: 0.10, exponent: 0.9)
        ], ringCount: 14, color: hub, params: hubParams)
        for k in 0..<4 {
            let angle = Float(k) * Float.pi * 0.5 + 0.18
            let dir = SIMD3<Float>(cosf(angle), 0.0, sinf(angle))
            // Root collar, broad blade with slight coning and yellow tip.
            addBeam(dir * 0.16, dir * 0.48, width: 0.23, thickness: 0.070, color: hub, params: hubParams)
            addBeam(dir * 0.42, dir * 3.36, width: 0.31, thickness: 0.048, color: blade, params: bladeParams)
            addBeam(dir * 3.24, dir * 3.76, width: 0.27, thickness: 0.050, color: tipColor, params: tipParams)
            addBeam(dir * 1.60 + SIMD3<Float>(0, 0.024, 0), dir * 2.30 + SIMD3<Float>(0, 0.024, 0), width: 0.20, thickness: 0.014, color: blade * 1.35, params: bladeParams)
        }
        // Rotor head pitch links.
        for k in 0..<4 {
            let angle = Float(k) * Float.pi * 0.5 + 0.18 + Float.pi * 0.25
            let dir = SIMD3<Float>(cosf(angle), 0.0, sinf(angle))
            addBeam(SIMD3<Float>(0, -0.10, 0), dir * 0.28 + SIMD3<Float>(0, 0.10, 0), width: 0.035, thickness: 0.035, color: hub, params: hubParams)
        }
    }

    /// M25 soft radial searchlight pool: one quad, flag 25, discarded by day.
    mutating func addM6SearchlightPool() {
        addM25PoolQuad(
            center: SIMD3<Float>(0.0, 0.0, 0.0),
            radius: 1.0,
            color: SIMD3<Float>(1.0, 0.94, 0.78),
            strength: 1.15
        )
    }

    // MARK: - Spike strip and roadblock barrier

    mutating func addM6SpikeStrip() {
        let halfW: Float = PoliceWorld.spikeHalfWidth
        let rubber = SIMD3<Float>(0.035, 0.038, 0.045)
        let rubberParams = SIMD4<Float>(0.05, 0.86, 0.0, 0.0)
        let hazard = SIMD3<Float>(0.88, 0.64, 0.10)
        let hazardParams = SIMD4<Float>(0.0, 0.55, 0.0, 0.0)
        let steel = SIMD3<Float>(0.62, 0.65, 0.69)
        let steelParams = SIMD4<Float>(0.92, 0.24, 0.0, 0.0)
        let amber = SIMD3<Float>(1.0, 0.62, 0.10)
        let amberParams = SIMD4<Float>(0.0, 0.25, 3.4, 3.0)
        // Rubber mat with hazard ramps at both ends.
        addRoundedBox(
            center: SIMD3<Float>(0.0, 0.032, 0.0), size: SIMD3<Float>(halfW * 2.0, 0.064, 0.86),
            roundness: 0.18, color: rubber, params: rubberParams
        )
        for side in [Float(-1.0), Float(1.0)] {
            addRoundedBox(
                center: SIMD3<Float>(side * (halfW - 0.30), 0.078, 0.0),
                size: SIMD3<Float>(0.52, 0.058, 0.84), roundness: 0.30,
                color: hazard, params: hazardParams
            )
            addRoundedBox(
                center: SIMD3<Float>(side * (halfW - 0.10), 0.120, 0.0),
                size: SIMD3<Float>(0.20, 0.070, 0.60), roundness: 0.30,
                color: rubber, params: rubberParams
            )
            for z in [Float(-0.32), Float(0.32)] {
                addEllipsoid(
                    center: SIMD3<Float>(side * (halfW - 0.10), 0.175, z),
                    radii: SIMD3<Float>(0.060, 0.070, 0.060), rings: 5, sectors: 8,
                    color: amber, params: amberParams
                )
            }
        }
        // Yellow centre warning bars.
        for k in 0..<9 {
            let x = -halfW + 0.95 + Float(k) * ((halfW * 2.0 - 1.9) / 8.0)
            addBox(
                center: SIMD3<Float>(x, 0.067, 0.0), size: SIMD3<Float>(0.16, 0.012, 0.80),
                color: hazard, params: hazardParams
            )
        }
        // Rows of steel spikes.
        for ix in 0..<18 {
            let x = -halfW + 0.72 + Float(ix) * ((halfW * 2.0 - 1.44) / 17.0)
            for z in [Float(-0.27), Float(0.0), Float(0.27)] {
                addYLoft([
                    YLoftSection(y: 0.070, cx: x, cz: z, rx: 0.058, rz: 0.058, exponent: 0.9),
                    YLoftSection(y: 0.19, cx: x, cz: z, rx: 0.030, rz: 0.030, exponent: 0.95),
                    YLoftSection(y: 0.275, cx: x, cz: z, rx: 0.008, rz: 0.008, exponent: 0.98)
                ], ringCount: 8, color: steel, params: steelParams)
            }
        }
    }

    mutating func addM6RoadblockBarrier() {
        let orange = SIMD3<Float>(0.92, 0.34, 0.06)
        let orangeParams = SIMD4<Float>(0.05, 0.48, 0.0, 0.0)
        let white = SIMD3<Float>(0.88, 0.88, 0.85)
        let whiteParams = SIMD4<Float>(0.05, 0.46, 0.0, 0.0)
        let steel = SIMD3<Float>(0.13, 0.14, 0.16)
        let steelParams = SIMD4<Float>(0.80, 0.34, 0.0, 0.0)
        let rubber = SIMD3<Float>(0.035, 0.038, 0.045)
        let rubberParams = SIMD4<Float>(0.05, 0.86, 0.0, 0.0)
        let amber = SIMD3<Float>(1.0, 0.58, 0.08)
        let amberParams = SIMD4<Float>(0.0, 0.25, 4.0, 3.0)
        // A-frame legs and foot pads.
        for side in [Float(-1.0), Float(1.0)] {
            addBeam(
                SIMD3<Float>(side * 1.30, 0.03, 0.42), SIMD3<Float>(side * 1.30, 1.10, 0.0),
                width: 0.085, thickness: 0.070, color: steel, params: steelParams
            )
            addBeam(
                SIMD3<Float>(side * 1.30, 0.03, -0.42), SIMD3<Float>(side * 1.30, 1.10, 0.0),
                width: 0.085, thickness: 0.070, color: steel, params: steelParams
            )
            addRoundedBox(
                center: SIMD3<Float>(side * 1.30, 0.038, 0.0), size: SIMD3<Float>(0.16, 0.075, 1.02),
                roundness: 0.30, color: rubber, params: rubberParams
            )
            // Amber warning beacon on a small bracket.
            addRoundedBox(
                center: SIMD3<Float>(side * 1.30, 1.075, 0.0), size: SIMD3<Float>(0.17, 0.10, 0.19),
                roundness: 0.35, color: steel, params: steelParams
            )
            addEllipsoid(
                center: SIMD3<Float>(side * 1.30, 1.165, 0.0), radii: SIMD3<Float>(0.078, 0.085, 0.078),
                rings: 6, sectors: 10, color: amber, params: amberParams
            )
        }
        // Main board and diagonal orange/white stripes on both faces.
        addBox(
            center: SIMD3<Float>(0.0, 0.80, 0.0), size: SIMD3<Float>(3.24, 0.44, 0.09),
            color: white, params: whiteParams
        )
        for face in [Float(1.0), Float(-1.0)] {
            for k in 0..<8 {
                let x = -1.26 + Float(k) * 0.36
                let angle: Float = 0.64
                let axisX = SIMD3<Float>(cosf(angle), sinf(angle), 0.0)
                let axisY = SIMD3<Float>(-sinf(angle), cosf(angle), 0.0)
                addOrientedBox(
                    center: SIMD3<Float>(x, 0.80, face * 0.055),
                    axisX: axisX, axisY: axisY, axisZ: SIMD3<Float>(0.0, 0.0, 1.0),
                    halfX: 0.075, halfY: 0.205, halfZ: 0.012,
                    color: orange, params: orangeParams
                )
            }
        }
        // Lower orange rail, top edge trim and cross brace.
        addBeam(
            SIMD3<Float>(-1.48, 0.37, 0.0), SIMD3<Float>(1.48, 0.37, 0.0),
            width: 0.11, thickness: 0.09, color: orange, params: orangeParams
        )
        addBeam(
            SIMD3<Float>(-1.50, 1.03, 0.0), SIMD3<Float>(1.50, 1.03, 0.0),
            width: 0.085, thickness: 0.085, color: steel, params: steelParams
        )
        addBeam(
            SIMD3<Float>(-1.22, 0.34, -0.26), SIMD3<Float>(1.22, 0.60, 0.22),
            width: 0.05, thickness: 0.05, color: steel, params: steelParams
        )
        addBeam(
            SIMD3<Float>(-1.22, 0.34, 0.26), SIMD3<Float>(1.22, 0.60, -0.22),
            width: 0.05, thickness: 0.05, color: steel, params: steelParams
        )
    }
}
