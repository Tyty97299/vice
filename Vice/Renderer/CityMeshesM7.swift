import Foundation
import simd

// M7 geometry: three buyable outfit prototypes (10 parts each), four
// storefronts on the promenade, a cash wad pickup and two mission beacon
// prototypes. All geometry is generated in code and shares the instanced
// prototype library; no downloaded art or network is used.

/// 5 x 7 block capitals for the M7 shop signs.
enum M7BlockFont {
    static let glyphs: [Character: [String]] = [
        "L": ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
        "U": ["10001", "10001", "10001", "10001", "10001", "10001", "01110"],
        "N": ["10001", "11001", "11001", "10101", "10011", "10011", "10001"],
        "A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
        "T": ["11111", "00100", "00100", "00100", "00100", "00100", "00100"],
        "I": ["11111", "00100", "00100", "00100", "00100", "00100", "11111"],
        "D": ["11110", "10001", "10001", "10001", "10001", "10001", "11110"],
        "E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
        "M": ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
        "R": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
        "H": ["10001", "10001", "10001", "11111", "10001", "10001", "10001"],
        "W": ["10001", "10001", "10001", "10101", "10101", "11011", "10001"],
        "G": ["01110", "10001", "10000", "10111", "10001", "10001", "01111"],
        "O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
        "P": ["11110", "10001", "10001", "11110", "10000", "10000", "10000"]
    ]
}

extension MeshBuilder {
    // MARK: - M7 outfits

    mutating func addM7OutfitPart(style: Int, part: Int) {
        let outfit = OutfitCatalog.outfit(style: style)
        switch part {
        case 0:
            addCharacterHips(
                trousers: outfit.trousers,
                beltColor: outfit.trousers * 0.42,
                buckle: SIMD3<Float>(0.80, 0.68, 0.34)
            )
        case 1:
            addCharacterTorso(shirt: outfit.shirt, skin: outfit.skin, collar: outfit.collar, badge: false)
        case 2:
            addCharacterNeck(skin: outfit.skin)
        case 3:
            addCharacterHead(skin: outfit.skin, hair: outfit.hair, hairStyle: outfit.hairStyle, cap: false)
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

    // MARK: - Signs

    /// M25: block-letter boxes are retired. Storefront signs now draw one
    /// clean atlas cell on a quad facing -Z, with clamped UVs and mipmaps.
    mutating func addM7SignText(
        _ text: String,
        centerX: Float,
        centerY: Float,
        z: Float,
        cell: Float,
        color: SIMD3<Float>,
        params: SIMD4<Float>
    ) {
        _ = (text, centerX, centerY, z, cell, color, params)
    }

    /// M25 clean storefront sign board facing -Z (the shop front plane).
    mutating func addM7SignBoard(
        _ text: String,
        centerX: Float,
        centerY: Float,
        z: Float,
        width: Float,
        height: Float,
        emissive: Float = M26MaterialRules.signEmissive,
        vInset: Float = 0.34
    ) {
        let cell = M25MaterialRules.signCellIndex(for: text) ?? 6
        addM25SignQuad(
            center: SIMD3<Float>(centerX, centerY, z),
            width: width, height: height, yaw: Float.pi,
            cell: cell, emissive: emissive, vInset: vInset
        )
    }

    // MARK: - Storefronts

    /// Shared shell: body, plinth, roof cap and corner pilasters. Returns the
    /// half depth so details can sit on the -Z front face.
    @discardableResult
    mutating func addM7StoreShell(
        halfWidth: Float,
        height: Float,
        depth: Float,
        wall: SIMD3<Float>,
        wallParams: SIMD4<Float>,
        trim: SIMD3<Float>,
        trimParams: SIMD4<Float>,
        base: SIMD3<Float>,
        baseParams: SIMD4<Float>
    ) -> Float {
        let halfDepth = depth * 0.5
        addBox(
            center: SIMD3<Float>(0.0, height * 0.5, 0.0),
            size: SIMD3<Float>(halfWidth * 2.0, height, depth),
            color: wall, params: wallParams
        )
        addBox(
            center: SIMD3<Float>(0.0, 0.22, -0.04),
            size: SIMD3<Float>(halfWidth * 2.0 + 0.10, 0.44, depth + 0.14),
            color: base, params: baseParams
        )
        addRoundedBox(
            center: SIMD3<Float>(0.0, height + 0.09, 0.0),
            size: SIMD3<Float>(halfWidth * 2.0 + 0.22, 0.22, depth + 0.22),
            roundness: 0.35, color: trim, params: trimParams
        )
        // Small roof cornice block and a rear vent.
        addRoundedBox(
            center: SIMD3<Float>(0.0, height + 0.25, 0.15),
            size: SIMD3<Float>(halfWidth * 1.1, 0.16, depth * 0.55),
            roundness: 0.35, color: trim * 0.86, params: trimParams
        )
        for side in [Float(-1.0), Float(1.0)] {
            addBox(
                center: SIMD3<Float>(side * (halfWidth - 0.16), height * 0.5, -halfDepth - 0.035),
                size: SIMD3<Float>(0.30, height, 0.14),
                color: trim, params: trimParams
            )
            addBox(
                center: SIMD3<Float>(side * (halfWidth - 0.16), height * 0.5, halfDepth + 0.035),
                size: SIMD3<Float>(0.30, height, 0.14),
                color: trim, params: trimParams
            )
        }
        // M25 rear facade: the back of every shop is a finished wall with a
        // service door, two dark windows, an awning, a sign and a cornice,
        // never a blank pale slab.
        let rearZ = halfDepth + 0.02
        let rearWall = wall * 0.86
        addBox(
            center: SIMD3<Float>(0.0, height * 0.5, rearZ + 0.015),
            size: SIMD3<Float>(halfWidth * 2.0 - 0.50, height - 0.55, 0.05),
            color: rearWall, params: wallParams
        )
        addBox(
            center: SIMD3<Float>(0.0, height - 0.34, rearZ + 0.10),
            size: SIMD3<Float>(halfWidth * 2.0 + 0.10, 0.18, 0.20),
            color: trim, params: trimParams
        )
        // Service door.
        addBox(
            center: SIMD3<Float>(0.0, 1.12, rearZ + 0.06),
            size: SIMD3<Float>(0.95, 2.05, 0.08),
            color: trim * 0.72, params: trimParams
        )
        addBox(
            center: SIMD3<Float>(0.0, 1.12, rearZ + 0.10),
            size: SIMD3<Float>(0.80, 1.88, 0.04),
            color: SIMD3<Float>(0.16, 0.18, 0.20), params: SIMD4<Float>(0.25, 0.42, 0.0, 0.0)
        )
        addBox(
            center: SIMD3<Float>(0.30, 1.08, rearZ + 0.13),
            size: SIMD3<Float>(0.05, 0.16, 0.05),
            color: SIMD3<Float>(0.62, 0.58, 0.46), params: SIMD4<Float>(0.75, 0.28, 0.0, 0.0)
        )
        // Two dark rear windows with frames.
        for side in [Float(-1.0), Float(1.0)] {
            let wx = side * min(halfWidth * 0.58, 1.55)
            addBox(
                center: SIMD3<Float>(wx, 1.62, rearZ + 0.06),
                size: SIMD3<Float>(1.05, 0.95, 0.07),
                color: trim, params: trimParams
            )
            addBox(
                center: SIMD3<Float>(wx, 1.62, rearZ + 0.10),
                size: SIMD3<Float>(0.90, 0.80, 0.04),
                color: SIMD3<Float>(0.035, 0.060, 0.085), params: SIMD4<Float>(0.55, 0.12, 0.0, 0.0)
            )
        }
        // Rear awning.
        addBox(
            center: SIMD3<Float>(0.0, 2.42, rearZ + 0.30),
            size: SIMD3<Float>(halfWidth * 1.55, 0.10, 0.62),
            color: base, params: baseParams
        )
        // Rear sign: clean MARISOL cell facing +Z.
        addM25SignQuad(
            center: SIMD3<Float>(0.0, height - 0.72, rearZ + 0.075),
            width: 1.45, height: 0.42, yaw: 0.0,
            cell: 6, emissive: 0.85, vInset: 0.34
        )
        // Rear vent and conduit.
        addBox(
            center: SIMD3<Float>(halfWidth * 0.62, height - 0.72, rearZ + 0.08),
            size: SIMD3<Float>(0.42, 0.34, 0.10),
            color: trim * 0.80, params: trimParams
        )
        addBox(
            center: SIMD3<Float>(-halfWidth * 0.78, height * 0.5, rearZ + 0.07),
            size: SIMD3<Float>(0.07, height - 0.9, 0.07),
            color: trim * 0.78, params: trimParams
        )
        return halfDepth
    }

    mutating func addM7Storefront(kind: ShopKind) {
        switch kind {
        case .clothing:
            addM7ClothingStore()
        case .convenience:
            addM7ConvenienceStore()
        case .hardware:
            addM7HardwareStore()
        case .garage:
            addM7GarageStore()
        }
    }

    private mutating func addM7ClothingStore() {
        let halfW = ShopCatalog.clothing.width * 0.5
        let height: Float = 3.55
        let wall = SIMD3<Float>(0.86, 0.77, 0.66)
        let wallParams = SIMD4<Float>(0.0, 0.82, 0.0, 5.0)
        let trim = SIMD3<Float>(0.80, 0.30, 0.34)
        let trimParams = SIMD4<Float>(0.05, 0.52, 0.0, 0.0)
        let cream = SIMD3<Float>(0.94, 0.89, 0.80)
        let creamParams = SIMD4<Float>(0.0, 0.72, 0.0, 0.0)
        let base = SIMD3<Float>(0.16, 0.12, 0.13)
        let baseParams = SIMD4<Float>(0.08, 0.42, 0.0, 0.0)
        let gold = SIMD3<Float>(0.90, 0.72, 0.30)
        let goldParams = SIMD4<Float>(0.82, 0.24, 0.0, 0.0)
        let glass = SIMD3<Float>(0.055, 0.15, 0.19)
        let glassParams = SIMD4<Float>(0.22, 0.07, 0.72, 3.0)
        let dark = SIMD3<Float>(0.035, 0.10, 0.13)
        let darkParams = SIMD4<Float>(0.10, 0.36, 0.0, 0.0)
        let hd = addM7StoreShell(
            halfWidth: halfW, height: height, depth: 2.6,
            wall: wall, wallParams: wallParams, trim: trim, trimParams: trimParams,
            base: base, baseParams: baseParams
        )
        let fz = -hd

        // Two display windows with coral frames and glowing teal glass.
        for cx in [Float(-1.95), Float(1.95)] {
            addBox(
                center: SIMD3<Float>(cx, 1.55, fz - 0.035),
                size: SIMD3<Float>(2.20, 1.95, 0.09),
                color: trim, params: trimParams
            )
            addBox(
                center: SIMD3<Float>(cx, 1.55, fz - 0.075),
                size: SIMD3<Float>(2.00, 1.75, 0.07),
                color: glass, params: glassParams
            )
            // Display silk backdrop panels and window sill.
            addBox(
                center: SIMD3<Float>(cx, 0.585, fz - 0.13),
                size: SIMD3<Float>(2.10, 0.08, 0.24),
                color: cream, params: creamParams
            )
            addBox(
                center: SIMD3<Float>(cx, 2.44, fz - 0.11),
                size: SIMD3<Float>(2.20, 0.09, 0.18),
                color: gold, params: goldParams
            )
        }
        // Mannequin display forms in the left window.
        let rose = SIMD3<Float>(0.90, 0.36, 0.42)
        let roseParams = SIMD4<Float>(0.0, 0.72, 0.0, 0.0)
        let mannequin = SIMD3<Float>(0.92, 0.84, 0.74)
        let mannequinParams = SIMD4<Float>(0.0, 0.58, 0.0, 0.0)
        for (index, cx) in [Float(-2.42), Float(-1.48)].enumerated() {
            addEllipsoid(
                center: SIMD3<Float>(cx, 2.08, fz - 0.14),
                radii: SIMD3<Float>(0.13, 0.16, 0.07), rings: 6, sectors: 10,
                color: mannequin, params: mannequinParams
            )
            addRoundedBox(
                center: SIMD3<Float>(cx, 1.72, fz - 0.14),
                size: SIMD3<Float>(0.44, 0.52, 0.07), roundness: 0.5,
                color: index == 0 ? rose : SIMD3<Float>(0.16, 0.44, 0.50),
                params: roseParams
            )
            addRoundedBox(
                center: SIMD3<Float>(cx, 1.22, fz - 0.14),
                size: SIMD3<Float>(index == 0 ? 0.56 : 0.38, 0.56, 0.07), roundness: 0.45,
                color: index == 0 ? rose * 1.05 : SIMD3<Float>(0.72, 0.66, 0.54),
                params: roseParams
            )
            addBox(
                center: SIMD3<Float>(cx, 0.82, fz - 0.14),
                size: SIMD3<Float>(0.06, 0.34, 0.06),
                color: dark, params: darkParams
            )
        }
        // Right window: handbags and a gold evening dress.
        addRoundedBox(
            center: SIMD3<Float>(1.95, 1.55, fz - 0.15),
            size: SIMD3<Float>(0.56, 0.92, 0.07), roundness: 0.48,
            color: SIMD3<Float>(0.86, 0.66, 0.20), params: roseParams
        )
        addRoundedBox(
            center: SIMD3<Float>(1.95, 1.18, fz - 0.15),
            size: SIMD3<Float>(0.72, 0.54, 0.07), roundness: 0.48,
            color: SIMD3<Float>(0.86, 0.66, 0.20), params: roseParams
        )
        for bx in [Float(1.36), Float(2.54)] {
            addRoundedBox(
                center: SIMD3<Float>(bx, 1.12, fz - 0.15),
                size: SIMD3<Float>(0.34, 0.30, 0.08), roundness: 0.4,
                color: bx < 1.9 ? SIMD3<Float>(0.86, 0.86, 0.82) : SIMD3<Float>(0.35, 0.12, 0.18),
                params: creamParams
            )
            addEllipsoid(
                center: SIMD3<Float>(bx, 1.34, fz - 0.15),
                radii: SIMD3<Float>(0.10, 0.11, 0.035), rings: 4, sectors: 8,
                color: gold, params: goldParams
            )
        }

        // Door: coral frame, teal glass and a gold pull handle.
        addBox(
            center: SIMD3<Float>(0.0, 1.24, fz - 0.035),
            size: SIMD3<Float>(1.42, 2.48, 0.10),
            color: trim, params: trimParams
        )
        addBox(
            center: SIMD3<Float>(0.0, 1.22, fz - 0.08),
            size: SIMD3<Float>(1.16, 2.26, 0.08),
            color: glass, params: glassParams
        )
        addBox(
            center: SIMD3<Float>(0.38, 1.18, fz - 0.135),
            size: SIMD3<Float>(0.07, 0.56, 0.07),
            color: gold, params: goldParams
        )
        addBox(
            center: SIMD3<Float>(0.0, 2.38, fz - 0.15),
            size: SIMD3<Float>(1.16, 0.07, 0.10),
            color: gold, params: goldParams
        )

        // Striped coral and cream awning over the windows and door.
        let stripeCount = 11
        let awningWidth = halfW * 2.0 - 0.25
        let stripeW = awningWidth / Float(stripeCount)
        for index in 0..<stripeCount {
            let x = -awningWidth * 0.5 + (Float(index) + 0.5) * stripeW
            addRoundedBox(
                center: SIMD3<Float>(x, 2.69, fz - 0.36),
                size: SIMD3<Float>(stripeW + 0.015, 0.15, 0.66), roundness: 0.25,
                color: index % 2 == 0 ? trim : cream,
                params: index % 2 == 0 ? trimParams : creamParams
            )
            addRoundedBox(
                center: SIMD3<Float>(x, 2.565, fz - 0.66),
                size: SIMD3<Float>(stripeW + 0.015, 0.22, 0.07), roundness: 0.5,
                color: index % 2 == 0 ? trim : cream,
                params: index % 2 == 0 ? trimParams : creamParams
            )
        }

        // Sign band and full LUNA BOUTIQUE neon letters.
        addRoundedBox(
            center: SIMD3<Float>(0.0, 3.14, fz - 0.07),
            size: SIMD3<Float>(5.68, 0.58, 0.12), roundness: 0.3,
            color: dark, params: darkParams
        )
        addM7SignBoard(
            "LUNA BOUTIQUE", centerX: 0.0, centerY: 3.14, z: fz - 0.155,
            width: 2.45, height: 0.56, emissive: 0.95, vInset: 0.34
        )
        for side in [Float(-1.0), Float(1.0)] {
            addEllipsoid(
                center: SIMD3<Float>(side * 2.78, 3.14, fz - 0.14),
                radii: SIMD3<Float>(0.10, 0.10, 0.06), rings: 5, sectors: 9,
                color: gold, params: SIMD4<Float>(0.0, 0.25, 1.2, 3.0)
            )
        }
    }

    private mutating func addM7ConvenienceStore() {
        let halfW = ShopCatalog.convenience.width * 0.5
        let height: Float = 3.42
        let wall = SIMD3<Float>(0.60, 0.68, 0.66)
        let wallParams = SIMD4<Float>(0.0, 0.82, 0.0, 5.0)
        let teal = SIMD3<Float>(0.055, 0.34, 0.38)
        let tealParams = SIMD4<Float>(0.08, 0.44, 0.0, 0.0)
        let white = SIMD3<Float>(0.92, 0.94, 0.91)
        let whiteParams = SIMD4<Float>(0.0, 0.62, 0.0, 0.0)
        let base = SIMD3<Float>(0.065, 0.14, 0.22)
        let baseParams = SIMD4<Float>(0.08, 0.34, 0.0, 0.0)
        let glass = SIMD3<Float>(0.92, 0.80, 0.52)
        let glassParams = SIMD4<Float>(0.0, 0.24, 0.78, 3.0)
        let steel = SIMD3<Float>(0.22, 0.25, 0.27)
        let steelParams = SIMD4<Float>(0.62, 0.36, 0.0, 0.0)
        let dark = SIMD3<Float>(0.03, 0.08, 0.10)
        let darkParams = SIMD4<Float>(0.08, 0.4, 0.0, 0.0)
        let hd = addM7StoreShell(
            halfWidth: halfW, height: height, depth: 2.6,
            wall: wall, wallParams: wallParams, trim: teal, trimParams: tealParams,
            base: base, baseParams: baseParams
        )
        let fz = -hd

        // Bright shop window with shelves, goods and a lit interior.
        addBox(
            center: SIMD3<Float>(-1.55, 1.62, fz - 0.035),
            size: SIMD3<Float>(3.0, 2.0, 0.09),
            color: teal, params: tealParams
        )
        addBox(
            center: SIMD3<Float>(-1.55, 1.62, fz - 0.075),
            size: SIMD3<Float>(2.82, 1.82, 0.07),
            color: glass, params: glassParams
        )
        // Dark shelf strips.
        for shelfY in [Float(1.08), Float(1.55), Float(2.02)] {
            addBox(
                center: SIMD3<Float>(-1.55, shelfY, fz - 0.13),
                size: SIMD3<Float>(2.74, 0.055, 0.10),
                color: dark, params: darkParams
            )
        }
        // Goods on the shelves: small colored boxes.
        let goods: [SIMD3<Float>] = [
            SIMD3<Float>(0.86, 0.20, 0.16), SIMD3<Float>(0.16, 0.46, 0.76),
            SIMD3<Float>(0.92, 0.74, 0.18), SIMD3<Float>(0.20, 0.62, 0.32),
            SIMD3<Float>(0.86, 0.86, 0.82), SIMD3<Float>(0.72, 0.30, 0.66)
        ]
        for (row, shelfY) in [Float(1.08), Float(1.55), Float(2.02)].enumerated() {
            for col in 0..<8 {
                let x = -2.72 + Float(col) * 0.33
                let color = goods[(row * 3 + col * 5) % goods.count]
                addRoundedBox(
                    center: SIMD3<Float>(x, shelfY + 0.17, fz - 0.145),
                    size: SIMD3<Float>(0.20, 0.26, 0.09), roundness: 0.3,
                    color: color, params: whiteParams
                )
            }
        }
        // Hanging OPEN sign in the window: smaller box and restrained glow so
        // it stays readable instead of clipping to a white rectangle.
        addRoundedBox(
            center: SIMD3<Float>(-0.42, 2.28, fz - 0.16),
            size: SIMD3<Float>(0.96, 0.30, 0.07), roundness: 0.28,
            color: dark, params: darkParams
        )
        addM7SignBoard(
            "OPEN", centerX: -0.42, centerY: 2.28, z: fz - 0.205,
            width: 0.62, height: 0.28, emissive: 0.85, vInset: 0.28
        )
        // Counter silhouette behind the left edge of the glass.
        addBox(
            center: SIMD3<Float>(-2.62, 0.96, fz - 0.155),
            size: SIMD3<Float>(0.42, 0.44, 0.10),
            color: SIMD3<Float>(0.30, 0.20, 0.14), params: whiteParams
        )
        addBox(
            center: SIMD3<Float>(-2.62, 1.20, fz - 0.16),
            size: SIMD3<Float>(0.24, 0.16, 0.12),
            color: SIMD3<Float>(0.10, 0.11, 0.13), params: steelParams
        )

        // Glass door on the right with teal frame and steel pull bar.
        addBox(
            center: SIMD3<Float>(1.85, 1.24, fz - 0.035),
            size: SIMD3<Float>(1.42, 2.48, 0.10),
            color: teal, params: tealParams
        )
        addBox(
            center: SIMD3<Float>(1.85, 1.22, fz - 0.08),
            size: SIMD3<Float>(1.16, 2.26, 0.08),
            color: glass * 0.72, params: glassParams
        )
        addBox(
            center: SIMD3<Float>(1.48, 1.18, fz - 0.135),
            size: SIMD3<Float>(0.06, 0.62, 0.07),
            color: steel, params: steelParams
        )
        // Open/closed door decal strip and kick plate.
        addBox(
            center: SIMD3<Float>(1.85, 0.28, fz - 0.125),
            size: SIMD3<Float>(1.12, 0.22, 0.04),
            color: steel, params: steelParams
        )

        // Small striped awning over the big window.
        for index in 0..<6 {
            let x = -2.95 + (Float(index) + 0.5) * 0.48
            addRoundedBox(
                center: SIMD3<Float>(x, 2.72, fz - 0.32),
                size: SIMD3<Float>(0.495, 0.13, 0.56), roundness: 0.25,
                color: index % 2 == 0 ? teal : white,
                params: index % 2 == 0 ? tealParams : whiteParams
            )
        }

        // Main sign band: TIDE MART in cool neon.
        addRoundedBox(
            center: SIMD3<Float>(0.0, 3.05, fz - 0.08),
            size: SIMD3<Float>(5.85, 0.62, 0.13), roundness: 0.3,
            color: base, params: baseParams
        )
        addM7SignBoard(
            "TIDE MART", centerX: 0.0, centerY: 3.05, z: fz - 0.155,
            width: 2.25, height: 0.56, emissive: 0.95, vInset: 0.34
        )
        // Rooftop edge light strip: slimmer and lower emissive.
        addBox(
            center: SIMD3<Float>(0.0, 3.345, fz - 0.13),
            size: SIMD3<Float>(5.40, 0.035, 0.055),
            color: SIMD3<Float>(1.0, 0.34, 0.62), params: SIMD4<Float>(0.0, 0.3, 1.2, 3.0)
        )

        // Red ice box on the pavement beside the door.
        addRoundedBox(
            center: SIMD3<Float>(-3.02, 0.62, fz - 0.38),
            size: SIMD3<Float>(0.62, 0.92, 0.52), roundness: 0.3,
            color: SIMD3<Float>(0.74, 0.12, 0.12), params: whiteParams
        )
        addRoundedBox(
            center: SIMD3<Float>(-3.02, 1.11, fz - 0.38),
            size: SIMD3<Float>(0.66, 0.10, 0.56), roundness: 0.35,
            color: white, params: whiteParams
        )
    }

    private mutating func addM7HardwareStore() {
        let halfW = ShopCatalog.hardware.width * 0.5
        let height: Float = 3.62
        let brick = SIMD3<Float>(0.58, 0.38, 0.24)
        let brickParams = SIMD4<Float>(0.0, 0.86, 0.0, 7.0)
        let orange = SIMD3<Float>(0.86, 0.42, 0.08)
        let orangeParams = SIMD4<Float>(0.05, 0.50, 0.0, 0.0)
        let steel = SIMD3<Float>(0.14, 0.15, 0.17)
        let steelParams = SIMD4<Float>(0.80, 0.36, 0.0, 0.0)
        let concrete = SIMD3<Float>(0.34, 0.34, 0.33)
        let concreteParams = SIMD4<Float>(0.0, 0.88, 0.0, 6.0)
        let glass = SIMD3<Float>(0.56, 0.48, 0.34)
        let glassParams = SIMD4<Float>(0.0, 0.30, 0.72, 3.0)
        let dark = SIMD3<Float>(0.035, 0.036, 0.040)
        let darkParams = SIMD4<Float>(0.12, 0.42, 0.0, 0.0)
        let hd = addM7StoreShell(
            halfWidth: halfW, height: height, depth: 2.6,
            wall: brick, wallParams: brickParams, trim: steel, trimParams: steelParams,
            base: concrete, baseParams: concreteParams
        )
        let fz = -hd

        // Window with glowing interior, tool display and security bars.
        addBox(
            center: SIMD3<Float>(-1.48, 1.62, fz - 0.035),
            size: SIMD3<Float>(2.86, 1.96, 0.09),
            color: orange, params: orangeParams
        )
        addBox(
            center: SIMD3<Float>(-1.48, 1.62, fz - 0.075),
            size: SIMD3<Float>(2.66, 1.76, 0.07),
            color: glass, params: glassParams
        )
        // Tool silhouettes: a pry bar, a hammer and a wrench.
        let toolColor = SIMD3<Float>(0.10, 0.11, 0.13)
        addOrientedBox(
            center: SIMD3<Float>(-2.20, 1.62, fz - 0.13),
            axisX: SIMD3<Float>(0.72, 0.69, 0.0), axisY: SIMD3<Float>(-0.69, 0.72, 0.0),
            axisZ: SIMD3<Float>(0.0, 0.0, 1.0),
            halfX: 0.78, halfY: 0.055, halfZ: 0.045,
            color: SIMD3<Float>(0.86, 0.34, 0.08), params: orangeParams
        )
        addRoundedBox(
            center: SIMD3<Float>(-1.45, 1.86, fz - 0.13),
            size: SIMD3<Float>(0.10, 0.86, 0.08), roundness: 0.3,
            color: SIMD3<Float>(0.60, 0.42, 0.22), params: concreteParams
        )
        addRoundedBox(
            center: SIMD3<Float>(-1.45, 2.26, fz - 0.14),
            size: SIMD3<Float>(0.62, 0.24, 0.10), roundness: 0.35,
            color: toolColor, params: steelParams
        )
        // Wrench shape: shaft and open jaw.
        addRoundedBox(
            center: SIMD3<Float>(-0.56, 1.58, fz - 0.13),
            size: SIMD3<Float>(0.11, 0.92, 0.08), roundness: 0.4,
            color: steel, params: steelParams
        )
        for jawX in [Float(-0.66), Float(-0.46)] {
            addRoundedBox(
                center: SIMD3<Float>(jawX, 2.04, fz - 0.13),
                size: SIMD3<Float>(0.11, 0.30, 0.08), roundness: 0.35,
                color: steel, params: steelParams
            )
        }
        addEllipsoid(
            center: SIMD3<Float>(-0.56, 1.12, fz - 0.13),
            radii: SIMD3<Float>(0.15, 0.15, 0.05), rings: 5, sectors: 10,
            color: steel, params: steelParams
        )
        // Paint cans on the lower sill.
        for (index, cx) in [Float(-2.55), Float(-2.24), Float(-1.93)].enumerated() {
            addRoundedBox(
                center: SIMD3<Float>(cx, 0.86, fz - 0.14),
                size: SIMD3<Float>(0.25, 0.30, 0.11), roundness: 0.28,
                color: [SIMD3<Float>(0.86, 0.26, 0.20), SIMD3<Float>(0.20, 0.48, 0.78), SIMD3<Float>(0.88, 0.78, 0.24)][index],
                params: orangeParams
            )
        }
        // Security bars across the window.
        for bar in 0..<4 {
            let x = -2.50 + Float(bar) * 0.68
            addBox(
                center: SIMD3<Float>(x, 1.62, fz - 0.155),
                size: SIMD3<Float>(0.055, 1.80, 0.055),
                color: steel, params: steelParams
            )
        }
        addBox(
            center: SIMD3<Float>(-1.48, 1.70, fz - 0.16),
            size: SIMD3<Float>(2.74, 0.05, 0.05),
            color: steel, params: steelParams
        )

        // Door on the right: steel frame, dark glass and push bar.
        addBox(
            center: SIMD3<Float>(1.78, 1.26, fz - 0.035),
            size: SIMD3<Float>(1.42, 2.52, 0.10),
            color: steel, params: steelParams
        )
        addBox(
            center: SIMD3<Float>(1.78, 1.24, fz - 0.08),
            size: SIMD3<Float>(1.14, 2.28, 0.08),
            color: SIMD3<Float>(0.16, 0.20, 0.23), params: glassParams
        )
        addBox(
            center: SIMD3<Float>(1.78, 1.16, fz - 0.135),
            size: SIMD3<Float>(0.96, 0.07, 0.07),
            color: SIMD3<Float>(0.82, 0.82, 0.80), params: steelParams
        )
        addRoundedBox(
            center: SIMD3<Float>(1.78, 2.22, fz - 0.135),
            size: SIMD3<Float>(0.70, 0.16, 0.06), roundness: 0.3,
            color: orange, params: orangeParams
        )

        // Steel canopy over the window and door.
        addRoundedBox(
            center: SIMD3<Float>(0.0, 2.71, fz - 0.30),
            size: SIMD3<Float>(halfW * 2.0 - 0.35, 0.12, 0.62), roundness: 0.25,
            color: steel, params: steelParams
        )
        // Hazard yellow strip along the canopy lip.
        addBox(
            center: SIMD3<Float>(0.0, 2.645, fz - 0.60),
            size: SIMD3<Float>(halfW * 2.0 - 0.40, 0.055, 0.05),
            color: SIMD3<Float>(0.92, 0.68, 0.10), params: orangeParams
        )

        // Sign band: PALMS HARDWARE in warm white and orange.
        addRoundedBox(
            center: SIMD3<Float>(0.0, 3.20, fz - 0.08),
            size: SIMD3<Float>(6.15, 0.60, 0.13), roundness: 0.25,
            color: dark, params: darkParams
        )
        addM7SignBoard(
            "PALMS HARDWARE", centerX: 0.0, centerY: 3.20, z: fz - 0.155,
            width: 2.65, height: 0.56, emissive: 0.95, vInset: 0.34
        )

        // Wooden crates stacked beside the door.
        let wood = SIMD3<Float>(0.55, 0.38, 0.20)
        let woodParams = SIMD4<Float>(0.0, 0.82, 0.0, 0.0)
        addRoundedBox(
            center: SIMD3<Float>(2.92, 0.33, fz - 0.42),
            size: SIMD3<Float>(0.62, 0.62, 0.56), roundness: 0.2,
            color: wood, params: woodParams
        )
        addRoundedBox(
            center: SIMD3<Float>(2.96, 0.82, fz - 0.36),
            size: SIMD3<Float>(0.46, 0.42, 0.42), roundness: 0.2,
            color: wood * 1.12, params: woodParams
        )
        for edge in [Float(-0.22), Float(0.22)] {
            addBox(
                center: SIMD3<Float>(2.92 + edge, 0.33, fz - 0.71),
                size: SIMD3<Float>(0.055, 0.60, 0.035),
                color: wood * 0.62, params: woodParams
            )
        }
    }

    private mutating func addM7GarageStore() {
        let halfW = ShopCatalog.garage.width * 0.5
        let height: Float = 3.95
        let wall = SIMD3<Float>(0.54, 0.56, 0.58)
        let wallParams = SIMD4<Float>(0.0, 0.86, 0.0, 6.0)
        let navy = SIMD3<Float>(0.055, 0.13, 0.24)
        let navyParams = SIMD4<Float>(0.14, 0.42, 0.0, 0.0)
        let red = SIMD3<Float>(0.74, 0.12, 0.11)
        let redParams = SIMD4<Float>(0.08, 0.42, 0.0, 0.0)
        let steel = SIMD3<Float>(0.20, 0.22, 0.25)
        let steelParams = SIMD4<Float>(0.72, 0.34, 0.0, 0.0)
        let concrete = SIMD3<Float>(0.30, 0.30, 0.30)
        let concreteParams = SIMD4<Float>(0.0, 0.88, 0.0, 6.0)
        let white = SIMD3<Float>(0.90, 0.91, 0.92)
        let whiteParams = SIMD4<Float>(0.0, 0.55, 0.0, 0.0)
        let dark = SIMD3<Float>(0.030, 0.034, 0.042)
        let darkParams = SIMD4<Float>(0.10, 0.46, 0.0, 0.0)
        let lamp = SIMD3<Float>(1.0, 0.86, 0.58)
        let lampParams = SIMD4<Float>(0.0, 0.26, 2.2, 3.0)
        let hd = addM7StoreShell(
            halfWidth: halfW, height: height, depth: 2.8,
            wall: wall, wallParams: wallParams, trim: navy, trimParams: navyParams,
            base: concrete, baseParams: concreteParams
        )
        let fz = -hd

        // Roll-up shutter door on the left.
        addBox(
            center: SIMD3<Float>(-1.25, 1.58, fz - 0.04),
            size: SIMD3<Float>(4.74, 2.92, 0.10),
            color: dark, params: darkParams
        )
        addBox(
            center: SIMD3<Float>(-1.25, 1.54, fz - 0.075),
            size: SIMD3<Float>(4.50, 2.76, 0.08),
            color: SIMD3<Float>(0.10, 0.15, 0.22), params: navyParams
        )
        for slat in 0..<11 {
            let y = 0.30 + Float(slat) * 0.25
            addBox(
                center: SIMD3<Float>(-1.25, y, fz - 0.125),
                size: SIMD3<Float>(4.46, 0.075, 0.05),
                color: steel * 0.92, params: steelParams
            )
        }
        // Bottom rubber seal and red handle strip.
        addBox(
            center: SIMD3<Float>(-1.25, 0.16, fz - 0.13),
            size: SIMD3<Float>(4.46, 0.11, 0.08),
            color: dark, params: darkParams
        )
        addBox(
            center: SIMD3<Float>(-1.25, 0.70, fz - 0.155),
            size: SIMD3<Float>(0.90, 0.08, 0.05),
            color: red, params: redParams
        )
        // Painted bay number blocks (3 bars) on the shutter.
        for bar in 0..<3 {
            addBox(
                center: SIMD3<Float>(-2.95 + Float(bar) * 0.16, 2.35, fz - 0.155),
                size: SIMD3<Float>(0.10, 0.32, 0.045),
                color: white, params: whiteParams
            )
        }

        // Office door and lit window on the right.
        addBox(
            center: SIMD3<Float>(2.95, 1.24, fz - 0.035),
            size: SIMD3<Float>(1.34, 2.48, 0.10),
            color: navy, params: navyParams
        )
        addBox(
            center: SIMD3<Float>(2.95, 1.22, fz - 0.08),
            size: SIMD3<Float>(1.10, 2.26, 0.08),
            color: SIMD3<Float>(0.14, 0.19, 0.24), params: navyParams
        )
        addBox(
            center: SIMD3<Float>(2.58, 1.16, fz - 0.135),
            size: SIMD3<Float>(0.06, 0.52, 0.07),
            color: steel, params: steelParams
        )
        // Lit office window above the door.
        addBox(
            center: SIMD3<Float>(2.95, 2.66, fz - 0.08),
            size: SIMD3<Float>(1.24, 0.40, 0.08),
            color: navy, params: navyParams
        )
        addBox(
            center: SIMD3<Float>(2.95, 2.66, fz - 0.125),
            size: SIMD3<Float>(1.06, 0.26, 0.05),
            color: SIMD3<Float>(0.96, 0.82, 0.48), params: SIMD4<Float>(0.0, 0.25, 0.72, 3.0)
        )

        // Two warm work lamps over the shutter.
        for lx in [Float(-2.95), Float(0.45)] {
            addRoundedBox(
                center: SIMD3<Float>(lx, 3.12, fz - 0.14),
                size: SIMD3<Float>(0.58, 0.12, 0.16), roundness: 0.4,
                color: navy, params: navyParams
            )
            addRoundedBox(
                center: SIMD3<Float>(lx, 3.055, fz - 0.20),
                size: SIMD3<Float>(0.46, 0.07, 0.12), roundness: 0.4,
                color: lamp, params: lampParams
            )
        }

        // Sign band: MARISOL GARAGE in white with a red underline. M26 trims
        // the bar and lowers emissive so the letters stay readable.
        addRoundedBox(
            center: SIMD3<Float>(0.0, 3.48, fz - 0.08),
            size: SIMD3<Float>(6.20, 0.46, 0.13), roundness: 0.25,
            color: navy, params: navyParams
        )
        addM7SignBoard(
            "MARISOL GARAGE", centerX: 0.0, centerY: 3.48, z: fz - 0.155,
            width: 2.35, height: 0.44, emissive: 0.95, vInset: 0.34
        )
        addBox(
            center: SIMD3<Float>(0.0, 3.29, fz - 0.15),
            size: SIMD3<Float>(5.20, 0.040, 0.055),
            color: red, params: SIMD4<Float>(0.0, 0.3, 1.0, 3.0)
        )

        // Tire stack outside on the right.
        for tier in 0..<3 {
            let y = 0.34 + Float(tier) * 0.28
            addEllipsoid(
                center: SIMD3<Float>(3.48, y, fz - 0.38),
                radii: SIMD3<Float>(0.34, 0.15, 0.34), rings: 6, sectors: 14,
                color: SIMD3<Float>(0.035, 0.036, 0.040), params: SIMD4<Float>(0.0, 0.86, 0.0, 0.0)
            )
            addEllipsoid(
                center: SIMD3<Float>(3.48, y + 0.09, fz - 0.38),
                radii: SIMD3<Float>(0.17, 0.075, 0.17), rings: 5, sectors: 12,
                color: steel, params: steelParams
            )
        }
        // Oil drum outside on the left.
        addYLoft([
            YLoftSection(y: 0.02, cx: -3.82, cz: fz - 0.40, rx: 0.27, rz: 0.27, exponent: 0.92),
            YLoftSection(y: 0.45, cx: -3.82, cz: fz - 0.40, rx: 0.29, rz: 0.29, exponent: 0.92),
            YLoftSection(y: 0.88, cx: -3.82, cz: fz - 0.40, rx: 0.27, rz: 0.27, exponent: 0.92),
            YLoftSection(y: 0.92, cx: -3.82, cz: fz - 0.40, rx: 0.24, rz: 0.24, exponent: 0.92)
        ], ringCount: 14, color: SIMD3<Float>(0.14, 0.34, 0.50), params: navyParams)
        for bandY in [Float(0.24), Float(0.70)] {
            addEllipsoid(
                center: SIMD3<Float>(-3.82, bandY, fz - 0.40),
                radii: SIMD3<Float>(0.295, 0.035, 0.295), rings: 4, sectors: 12,
                color: steel, params: steelParams
            )
        }
    }

    // MARK: - Cash pickup and mission beacons

    mutating func addM7CashBundle() {
        let green = SIMD3<Float>(0.11, 0.40, 0.19)
        let greenParams = SIMD4<Float>(0.0, 0.74, 0.10, 0.0)
        let lightGreen = SIMD3<Float>(0.26, 0.64, 0.32)
        let band = SIMD3<Float>(0.88, 0.82, 0.62)
        let bandParams = SIMD4<Float>(0.0, 0.66, 0.0, 0.0)
        let gold = SIMD3<Float>(0.94, 0.76, 0.28)
        let goldParams = SIMD4<Float>(0.80, 0.26, 0.25, 3.0)
        addRoundedBox(
            center: SIMD3<Float>(0.0, 0.030, 0.0),
            size: SIMD3<Float>(0.34, 0.050, 0.17), roundness: 0.3,
            color: green * 0.85, params: greenParams
        )
        addRoundedBox(
            center: SIMD3<Float>(0.012, 0.068, -0.006),
            size: SIMD3<Float>(0.32, 0.045, 0.165), roundness: 0.3,
            color: green, params: greenParams
        )
        addRoundedBox(
            center: SIMD3<Float>(-0.008, 0.108, 0.004),
            size: SIMD3<Float>(0.31, 0.040, 0.160), roundness: 0.3,
            color: lightGreen, params: greenParams
        )
        addRoundedBox(
            center: SIMD3<Float>(0.0, 0.070, 0.0),
            size: SIMD3<Float>(0.080, 0.130, 0.190), roundness: 0.25,
            color: band, params: bandParams
        )
        for side in [Float(-1.0), Float(1.0)] {
            addEllipsoid(
                center: SIMD3<Float>(0.0, 0.072, side * 0.100),
                radii: SIMD3<Float>(0.030, 0.030, 0.012), rings: 4, sectors: 8,
                color: gold, params: goldParams
            )
        }
    }

    mutating func addM7MissionBeacon(color: SIMD3<Float>) {
        let hot = SIMD3<Float>(
            min(color.x * 1.20, 1.0),
            min(color.y * 1.20, 1.0),
            min(color.z * 1.20, 1.0)
        )
        let bright = SIMD4<Float>(0.0, 0.28, 5.2, 3.0)
        let soft = SIMD4<Float>(0.0, 0.34, 3.0, 3.0)
        let twoPi = Float.pi * 2.0

        // Outer ring: radius 1.65 m.
        let outerCount = 28
        for index in 0..<outerCount {
            let angle = Float(index) * (twoPi / Float(outerCount))
            let c = cosf(angle)
            let s = sinf(angle)
            addOrientedBox(
                center: SIMD3<Float>(c * 1.65, 0.055, s * 1.65),
                axisX: SIMD3<Float>(-s, 0.0, c),
                axisY: SIMD3<Float>(0.0, 1.0, 0.0),
                axisZ: SIMD3<Float>(c, 0.0, s),
                halfX: 0.225, halfY: 0.055, halfZ: 0.070,
                color: hot, params: bright
            )
        }
        // Inner ring: radius 1.05 m.
        let innerCount = 18
        for index in 0..<innerCount {
            let angle = Float(index) * (twoPi / Float(innerCount))
            let c = cosf(angle)
            let s = sinf(angle)
            addOrientedBox(
                center: SIMD3<Float>(c * 1.05, 0.045, s * 1.05),
                axisX: SIMD3<Float>(-s, 0.0, c),
                axisY: SIMD3<Float>(0.0, 1.0, 0.0),
                axisZ: SIMD3<Float>(c, 0.0, s),
                halfX: 0.155, halfY: 0.035, halfZ: 0.050,
                color: color, params: soft
            )
        }
        // Center glow and light pillar.
        addBox(
            center: SIMD3<Float>(0.0, 0.22, 0.0),
            size: SIMD3<Float>(0.26, 0.44, 0.26),
            color: color, params: soft
        )
        addBox(
            center: SIMD3<Float>(0.0, 1.45, 0.0),
            size: SIMD3<Float>(0.065, 2.30, 0.065),
            color: color, params: soft
        )
        // Floating diamond orb and downward arrow.
        addEllipsoid(
            center: SIMD3<Float>(0.0, 3.58, 0.0),
            radii: SIMD3<Float>(0.21, 0.30, 0.21), rings: 8, sectors: 12,
            color: hot, params: bright
        )
        addBox(
            center: SIMD3<Float>(0.0, 3.06, 0.0),
            size: SIMD3<Float>(0.13, 0.50, 0.13),
            color: hot, params: bright
        )
        let tilt: Float = 0.62
        for side in [Float(-1.0), Float(1.0)] {
            let axisX = SIMD3<Float>(cosf(tilt), side * sinf(tilt), 0.0)
            let axisY = SIMD3<Float>(-side * sinf(tilt), cosf(tilt), 0.0)
            addOrientedBox(
                center: SIMD3<Float>(side * 0.21, 2.51, 0.0),
                axisX: axisX, axisY: axisY, axisZ: SIMD3<Float>(0.0, 0.0, 1.0),
                halfX: 0.27, halfY: 0.065, halfZ: 0.065,
                color: hot, params: bright
            )
        }
    }
}
