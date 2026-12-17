import CoreGraphics
import CoreText
import Foundation

// M29 shared CoreGraphics HUD renderer. It has no UIKit dependency, so the
// macOS snapshot tool and the self-test can draw the same HUD states as the
// iOS app. The app uses UIKit views with the same M29HUDLayout tokens.

struct M29HUDState: Equatable {
    var inCar: Bool = false
    var wantedStars: Int = 0
    var policeUnits: Int = 0
    var health: Float = 100
    var armor: Float = 0
    var speedKmh: Float = 0
    var damage: Float = 0
    var zones: M29DamageZones = M29DamageZones()
    var weaponName: String = "FISTS"
    var ammo: String = "∞"
    var cash: Int = 1240
    var bank: Int = 8500
    var carName: String = "MARISOL COUPE"
    var pause: M29PauseState = .closed
    var quality: String = "High"
    var master: Float = 0.80
    var music: Float = 0.72
    var sfx: Float = 0.86
    var sensitivity: Float = 1.0
    var hudScale: Float = 1.0
    var leftHanded: Bool = false
    var hitMarker: Bool = false
    var message: String = ""

    static func forFocus(_ focus: String) -> M29HUDState {
        var s = M29HUDState()
        switch focus {
        case "hudInCar":
            s.inCar = true; s.speedKmh = 62; s.damage = 0.18
            s.zones = M29DamageZones(front: 0.22, rear: 0.05, left: 0.10, right: 0.08, roof: 0.04)
            s.carName = "MARISOL COUPE"
        case "hudWanted1":
            s.wantedStars = 1; s.policeUnits = 2; s.inCar = true; s.speedKmh = 48
        case "hudWanted3":
            s.wantedStars = 3; s.policeUnits = 5; s.inCar = true; s.speedKmh = 88
            s.damage = 0.34; s.zones = M29DamageZones(front: 0.45, rear: 0.12, left: 0.20, right: 0.15, roof: 0.08)
        case "hudWanted6":
            s.wantedStars = 6; s.policeUnits = 11; s.inCar = true; s.speedKmh = 132
            s.damage = 0.62; s.zones = M29DamageZones(front: 0.72, rear: 0.48, left: 0.55, right: 0.40, roof: 0.30)
        case "hudLowHealth":
            s.health = 22; s.armor = 35; s.wantedStars = 2; s.policeUnits = 3
        case "hudDamageFront":
            s.inCar = true; s.speedKmh = 24; s.damage = 0.46
            s.zones = M29DamageZones(front: 0.82, rear: 0.04, left: 0.08, right: 0.06, roof: 0.05)
        case "hudDamageRear":
            s.inCar = true; s.speedKmh = 31; s.damage = 0.42
            s.zones = M29DamageZones(front: 0.05, rear: 0.84, left: 0.10, right: 0.08, roof: 0.04)
        case "hudDamageLeft":
            s.inCar = true; s.speedKmh = 18; s.damage = 0.38
            s.zones = M29DamageZones(front: 0.06, rear: 0.08, left: 0.86, right: 0.05, roof: 0.04)
        case "hudDamageRight":
            s.inCar = true; s.speedKmh = 27; s.damage = 0.40
            s.zones = M29DamageZones(front: 0.05, rear: 0.06, left: 0.05, right: 0.88, roof: 0.04)
        case "hudDamageRoof":
            s.inCar = true; s.speedKmh = 15; s.damage = 0.44
            s.zones = M29DamageZones(front: 0.08, rear: 0.06, left: 0.10, right: 0.08, roof: 0.90)
        case "hudDamageAll":
            s.inCar = true; s.speedKmh = 9; s.damage = 0.88
            s.zones = M29DamageZones(front: 0.82, rear: 0.78, left: 0.74, right: 0.80, roof: 0.86)
            s.health = 46; s.armor = 12; s.wantedStars = 4; s.policeUnits = 7
        case "hudPause":
            s.inCar = true; s.speedKmh = 54; s.wantedStars = 2; s.policeUnits = 3; s.pause = .menu
        case "hudPauseSettings":
            s.inCar = true; s.speedKmh = 54; s.wantedStars = 2; s.policeUnits = 3; s.pause = .settings
        case "hudMainMenu":
            s.pause = .mainMenu
        case "hudPunchHit":
            s.weaponName = "FISTS"; s.ammo = "1/3"; s.hitMarker = true; s.wantedStars = 1; s.policeUnits = 2
            s.message = "HIT · CIVILIAN"
        case "hudPoliceChaseDay":
            s.inCar = true; s.speedKmh = 96; s.wantedStars = 3; s.policeUnits = 5; s.damage = 0.22
            s.zones = M29DamageZones(front: 0.30, rear: 0.10, left: 0.12, right: 0.10, roof: 0.05)
        case "hudPoliceChaseNight":
            s.inCar = true; s.speedKmh = 118; s.wantedStars = 5; s.policeUnits = 9; s.damage = 0.48
            s.zones = M29DamageZones(front: 0.55, rear: 0.30, left: 0.42, right: 0.36, roof: 0.20)
        default:
            s.weaponName = "FISTS"; s.ammo = "1/3"
        }
        return s
    }
}

enum M29HUDDraw {
    // MARK: - Colors

    private static let ink = CGColor(red: 0.02, green: 0.03, blue: 0.06, alpha: 0.78)
    private static let panel = CGColor(red: 0.035, green: 0.045, blue: 0.085, alpha: 0.82)
    private static let stroke = CGColor(red: 1, green: 1, blue: 1, alpha: 0.22)
    private static let white = CGColor(red: 1, green: 1, blue: 1, alpha: 0.96)
    private static let dim = CGColor(red: 0.72, green: 0.78, blue: 0.86, alpha: 0.86)
    private static let cyan = CGColor(red: 0.22, green: 0.88, blue: 0.96, alpha: 1)
    private static let mint = CGColor(red: 0.30, green: 0.95, blue: 0.66, alpha: 1)
    private static let gold = CGColor(red: 1.0, green: 0.78, blue: 0.22, alpha: 1)
    private static let coral = CGColor(red: 1.0, green: 0.36, blue: 0.30, alpha: 1)
    private static let green = CGColor(red: 0.26, green: 0.88, blue: 0.50, alpha: 1)
    private static let amber = CGColor(red: 1.0, green: 0.72, blue: 0.18, alpha: 1)
    private static let red = CGColor(red: 1.0, green: 0.24, blue: 0.20, alpha: 1)

    // MARK: - Composite

    /// Draws a HUD state over an RGBA frame (1280 x 720) and returns the new
    /// RGBA bytes. The input frame is opaque; alpha is forced to 255.
    static func composite(bytes: [UInt8], width: Int, height: Int, state: M29HUDState) -> [UInt8] {
        guard bytes.count >= width * height * 4, width > 0, height > 0 else { return bytes }
        var out = bytes
        out.withUnsafeMutableBytes { raw in
            guard let base = raw.baseAddress else { return }
            let ptr = base.bindMemory(to: UInt8.self, capacity: width * height * 4)
            for i in 0..<(width * height) { ptr[i * 4 + 3] = 255 }
            guard let ctx = CGContext(
                data: base, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return }
            ctx.translateBy(x: 0, y: CGFloat(height))
            ctx.scaleBy(x: 1, y: -1)
            draw(ctx: ctx, size: CGSize(width: width, height: height), state: state)
        }
        return out
    }

    // MARK: - Drawing

    static func draw(ctx: CGContext, size: CGSize, state: M29HUDState) {
        let w = size.width
        let h = size.height
        let scale = min(w / 1280.0, h / 720.0)
        ctx.saveGState()
        ctx.scaleBy(x: scale, y: scale)
        let sw: CGFloat = 1280.0
        let sh: CGFloat = 720.0

        drawHUD(ctx: ctx, w: sw, h: sh, state: state)

        switch state.pause {
        case .menu:
            drawPauseMenu(ctx: ctx, w: sw, h: sh)
        case .settings:
            drawPauseSettings(ctx: ctx, w: sw, h: sh, state: state)
        case .mainMenu:
            drawMainMenu(ctx: ctx, w: sw, h: sh)
        case .closed:
            break
        }
        ctx.restoreGState()
    }

    private static func drawHUD(ctx: CGContext, w: CGFloat, h: CGFloat, state: M29HUDState) {
        // Top-left wanted panel.
        let wanted = CGRect(x: 24, y: 20, width: 310, height: 78)
        fillRound(ctx, wanted, radius: 18, color: panel, stroke: stroke)
        let stars = min(max(state.wantedStars, 0), 6)
        for i in 0..<6 {
            let cx = wanted.minX + 28 + CGFloat(i) * 34
            let cy = wanted.minY + 28
            let path = starPath(center: CGPoint(x: cx, y: cy), outer: 13, inner: 5.8)
            if i < stars {
                ctx.addPath(path); ctx.setFillColor(gold); ctx.fillPath()
            } else {
                ctx.addPath(path); ctx.setFillColor(CGColor(red: 0.16, green: 0.19, blue: 0.25, alpha: 0.85)); ctx.fillPath()
                ctx.addPath(path); ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.28)); ctx.setLineWidth(1.2); ctx.strokePath()
            }
        }
        let wantedText = state.wantedStars > 0 ? "WANTED \(stars)/6  ·  UNITS \(state.policeUnits)" : "NO WANTED LEVEL"
        drawText(ctx, wantedText, x: wanted.minX + 18, y: wanted.minY + 54, size: 15, color: state.wantedStars > 0 ? gold : dim)

        // Weapon chip under wanted.
        let weapon = CGRect(x: 24, y: 108, width: 220, height: 46)
        fillRound(ctx, weapon, radius: 14, color: panel, stroke: stroke)
        drawText(ctx, state.weaponName, x: weapon.minX + 16, y: weapon.minY + 14, size: 14, color: white)
        drawText(ctx, state.ammo, x: weapon.maxX - 62, y: weapon.minY + 12, size: 18, color: gold)

        // Top-center pause button.
        let pause = CGRect(x: w * 0.5 - 30, y: 20, width: 60, height: 60)
        fillRound(ctx, pause, radius: 18, color: panel, stroke: stroke)
        ctx.setFillColor(white)
        ctx.fill(CGRect(x: pause.midX - 13, y: pause.midY - 15, width: 8, height: 30))
        ctx.fill(CGRect(x: pause.midX + 5, y: pause.midY - 15, width: 8, height: 30))

        // Top-right cash and minimap.
        let cash = CGRect(x: w - 24 - 250, y: 20, width: 250, height: 56)
        fillRound(ctx, cash, radius: 16, color: panel, stroke: stroke)
        drawText(ctx, "$\(state.cash)", x: cash.minX + 16, y: cash.minY + 12, size: 20, color: mint)
        drawText(ctx, "BANK $\(state.bank)", x: cash.minX + 118, y: cash.minY + 17, size: 13, color: dim)
        let map = CGRect(x: w - 24 - 190, y: 88, width: 190, height: 190)
        fillRound(ctx, map, radius: 20, color: CGColor(red: 0.03, green: 0.06, blue: 0.09, alpha: 0.86), stroke: stroke)
        ctx.setStrokeColor(CGColor(red: 0.20, green: 0.28, blue: 0.34, alpha: 0.9))
        ctx.setLineWidth(5)
        for i in 0..<4 {
            let y = map.minY + 34 + CGFloat(i) * 40
            ctx.move(to: CGPoint(x: map.minX + 16, y: y)); ctx.addLine(to: CGPoint(x: map.maxX - 16, y: y))
        }
        for i in 0..<4 {
            let x = map.minX + 34 + CGFloat(i) * 40
            ctx.move(to: CGPoint(x: x, y: map.minY + 16)); ctx.addLine(to: CGPoint(x: x, y: map.maxY - 16))
        }
        ctx.strokePath()
        ctx.setFillColor(cyan)
        ctx.fillEllipse(in: CGRect(x: map.midX - 7, y: map.midY - 7, width: 14, height: 14))
        if state.wantedStars > 0 {
            ctx.setFillColor(coral)
            for i in 0..<min(state.policeUnits, 5) {
                let px = map.minX + 30 + CGFloat((i * 37) % 130)
                let py = map.minY + 34 + CGFloat((i * 53) % 120)
                ctx.fillEllipse(in: CGRect(x: px - 5, y: py - 5, width: 10, height: 10))
            }
        }

        // Bottom-left health and armor, above the joystick.
        let health = CGRect(x: 24, y: h - 24 - 70 - 76 - 80, width: 236, height: 70)
        fillRound(ctx, health, radius: 16, color: panel, stroke: stroke)
        drawBar(ctx, rect: CGRect(x: health.minX + 16, y: health.minY + 18, width: 204, height: 10),
                value: state.health / 100.0, color: state.health < 30 ? red : mint)
        drawText(ctx, "HEALTH \(Int(state.health.rounded()))", x: health.minX + 16, y: health.minY + 34, size: 12, color: dim)
        drawBar(ctx, rect: CGRect(x: health.minX + 16, y: health.minY + 52, width: 204, height: 6),
                value: state.armor / 100.0, color: cyan)

        // Joystick.
        let stick = CGPoint(x: 118, y: h - 104)
        ctx.setFillColor(CGColor(red: 0.04, green: 0.05, blue: 0.09, alpha: 0.55))
        ctx.fillEllipse(in: CGRect(x: stick.x - 68, y: stick.y - 68, width: 136, height: 136))
        ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.30)); ctx.setLineWidth(2)
        ctx.strokeEllipse(in: CGRect(x: stick.x - 68, y: stick.y - 68, width: 136, height: 136))
        ctx.setFillColor(CGColor(red: 0.22, green: 0.88, blue: 0.96, alpha: 0.55))
        ctx.fillEllipse(in: CGRect(x: stick.x - 26, y: stick.y - 26, width: 52, height: 52))

        // Bottom-right vehicle card: speed, damage and five-zone diagram.
        if state.inCar {
            let card = CGRect(x: w - 24 - 310, y: h - 24 - 110 - 16 - 196, width: 310, height: 196)
            fillRound(ctx, card, radius: 20, color: panel, stroke: stroke)
            drawText(ctx, "\(Int(state.speedKmh.rounded()))", x: card.minX + 18, y: card.minY + 14, size: 46, color: white)
            drawText(ctx, "km/h", x: card.minX + 112, y: card.minY + 38, size: 15, color: dim)
            drawText(ctx, "\(state.carName)", x: card.minX + 18, y: card.minY + 68, size: 12, color: dim)
            let pct = Int((state.damage * 100).rounded())
            drawText(ctx, "DMG \(pct)%", x: card.maxX - 104, y: card.minY + 18, size: 18, color: pct >= 70 ? red : (pct >= 30 ? amber : mint))
            drawCarZones(ctx, rect: CGRect(x: card.minX + 18, y: card.minY + 92, width: 132, height: 88), zones: state.zones)
            let labels = M29DamageZones.zoneNames
            for i in 0..<5 {
                let col = i % 2
                let row = i / 2
                let lx = card.minX + 166 + CGFloat(col) * 70
                let ly = card.minY + 96 + CGFloat(row) * 26
                let v = state.zones.zoneValue(i)
                ctx.setFillColor(zoneColor(v))
                ctx.fillEllipse(in: CGRect(x: lx, y: ly + 3, width: 9, height: 9))
                drawText(ctx, labels[i], x: lx + 14, y: ly, size: 11, color: dim)
            }
        }

        // Right-side action buttons.
        if state.inCar {
            drawButton(ctx, CGRect(x: w - 24 - 112, y: h - 24 - 112, width: 112, height: 112), title: "GET OUT", color: gold)
            drawButton(ctx, CGRect(x: w - 24 - 112 - 124, y: h - 24 - 112, width: 112, height: 112), title: "HANDBRAKE", color: coral)
            drawButton(ctx, CGRect(x: w - 24 - 112 - 248, y: h - 24 - 112, width: 112, height: 112), title: "HORN", color: cyan)
        } else {
            drawButton(ctx, CGRect(x: w - 24 - 112, y: h - 24 - 112, width: 112, height: 112), title: "PUNCH", color: coral)
            drawButton(ctx, CGRect(x: w - 24 - 112 - 112, y: h - 24 - 112 + 12, width: 94, height: 94), title: "HEAVY", color: coral)
            drawButton(ctx, CGRect(x: w - 24 - 112, y: h - 24 - 112 - 112, width: 94, height: 94), title: "AIM", color: cyan)
            drawButton(ctx, CGRect(x: w - 24 - 112 - 112, y: h - 24 - 112 - 112, width: 94, height: 94), title: "DODGE", color: cyan)
            drawButton(ctx, CGRect(x: w - 24 - 112, y: h - 24 - 112 - 224, width: 94, height: 94), title: "RELOAD", color: dim)
            drawButton(ctx, CGRect(x: w - 24 - 112 - 112, y: h - 24 - 112 - 224, width: 94, height: 94), title: "SWAP", color: dim)
            drawButton(ctx, CGRect(x: 24, y: h - 24 - 56, width: 112, height: 46), title: "JUMP", color: cyan)
            drawButton(ctx, CGRect(x: 148, y: h - 24 - 56, width: 112, height: 46), title: "RUN", color: cyan)
            drawButton(ctx, CGRect(x: 272, y: h - 24 - 56, width: 112, height: 46), title: "SPRINT", color: cyan)
        }

        if state.hitMarker {
            let c = CGPoint(x: w * 0.5, y: h * 0.5)
            ctx.setStrokeColor(coral); ctx.setLineWidth(4); ctx.setLineCap(.round)
            for (sx, sy) in [(CGFloat(1), CGFloat(1)), (1, -1), (-1, 1), (-1, -1)] {
                ctx.move(to: CGPoint(x: c.x + sx * 12, y: c.y + sy * 12))
                ctx.addLine(to: CGPoint(x: c.x + sx * 28, y: c.y + sy * 28))
            }
            ctx.strokePath()
        }
        if !state.message.isEmpty {
            let box = CGRect(x: w * 0.5 - 150, y: 118, width: 300, height: 42)
            fillRound(ctx, box, radius: 14, color: panel, stroke: stroke)
            drawText(ctx, state.message, x: box.minX + 22, y: box.minY + 12, size: 15, color: white)
        }
    }

    private static func drawPauseMenu(ctx: CGContext, w: CGFloat, h: CGFloat) {
        ctx.setFillColor(CGColor(red: 0.01, green: 0.015, blue: 0.03, alpha: 0.72))
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        let card = CGRect(x: w * 0.5 - 260, y: h * 0.5 - 220, width: 520, height: 440)
        fillRound(ctx, card, radius: 30, color: CGColor(red: 0.04, green: 0.055, blue: 0.10, alpha: 0.96), stroke: stroke)
        drawText(ctx, "PAUSED", x: card.minX + 40, y: card.minY + 34, size: 34, color: white)
        drawText(ctx, "VICE · MARISOL", x: card.minX + 42, y: card.minY + 82, size: 13, color: cyan)
        let items = M29PauseRules.menuItems
        for (i, title) in items.enumerated() {
            let rect = CGRect(x: card.minX + 44, y: card.minY + 128 + CGFloat(i) * 88, width: card.width - 88, height: 68)
            drawButton(ctx, rect, title: title, color: i == 0 ? mint : (i == 1 ? cyan : coral))
        }
    }

    private static func drawPauseSettings(ctx: CGContext, w: CGFloat, h: CGFloat, state: M29HUDState) {
        ctx.setFillColor(CGColor(red: 0.01, green: 0.015, blue: 0.03, alpha: 0.78))
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        let card = CGRect(x: w * 0.5 - 390, y: h * 0.5 - 290, width: 780, height: 580)
        fillRound(ctx, card, radius: 30, color: CGColor(red: 0.04, green: 0.055, blue: 0.10, alpha: 0.97), stroke: stroke)
        drawText(ctx, "SETTINGS", x: card.minX + 40, y: card.minY + 30, size: 30, color: white)
        drawText(ctx, "GRAPHICS QUALITY", x: card.minX + 40, y: card.minY + 92, size: 14, color: cyan)
        let qualities = ["Low", "Medium", "High", "Ultra"]
        for (i, q) in qualities.enumerated() {
            let rect = CGRect(x: card.minX + 40 + CGFloat(i) * 172, y: card.minY + 118, width: 158, height: 46)
            fillRound(ctx, rect, radius: 14, color: q == state.quality ? cyan : CGColor(red: 0.08, green: 0.10, blue: 0.16, alpha: 0.95), stroke: stroke)
            drawText(ctx, q.uppercased(), x: rect.minX + 18, y: rect.minY + 14, size: 14, color: q == state.quality ? ink : white)
        }
        drawText(ctx, "AUDIO", x: card.minX + 40, y: card.minY + 194, size: 14, color: cyan)
        drawSlider(ctx, label: "MASTER", value: state.master, rect: CGRect(x: card.minX + 40, y: card.minY + 224, width: 330, height: 34))
        drawSlider(ctx, label: "MUSIC", value: state.music, rect: CGRect(x: card.minX + 410, y: card.minY + 224, width: 330, height: 34))
        drawSlider(ctx, label: "SFX", value: state.sfx, rect: CGRect(x: card.minX + 40, y: card.minY + 270, width: 330, height: 34))
        drawText(ctx, "CONTROLS", x: card.minX + 40, y: card.minY + 340, size: 14, color: cyan)
        drawSlider(ctx, label: "LOOK SENSITIVITY", value: (state.sensitivity - 0.4) / 1.6, rect: CGRect(x: card.minX + 40, y: card.minY + 370, width: 330, height: 34))
        drawSlider(ctx, label: "HUD SCALE", value: (state.hudScale - 0.85) / 0.4, rect: CGRect(x: card.minX + 410, y: card.minY + 370, width: 330, height: 34))
        drawButton(ctx, CGRect(x: card.minX + 40, y: card.maxY - 86, width: 180, height: 52), title: "BACK", color: cyan)
        drawButton(ctx, CGRect(x: card.maxX - 220, y: card.maxY - 86, width: 180, height: 52), title: "RESUME", color: mint)
    }

    private static func drawMainMenu(ctx: CGContext, w: CGFloat, h: CGFloat) {
        ctx.setFillColor(CGColor(red: 0.01, green: 0.015, blue: 0.03, alpha: 0.82))
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        drawText(ctx, "VICE", x: w * 0.5 - 150, y: 150, size: 96, color: cyan)
        drawText(ctx, "MARISOL", x: w * 0.5 - 92, y: 262, size: 26, color: gold)
        let items = M29PauseRules.mainMenuItems
        for (i, title) in items.enumerated() {
            let rect = CGRect(x: w * 0.5 - 190, y: 350 + CGFloat(i) * 86, width: 380, height: 66)
            drawButton(ctx, rect, title: title, color: i == 0 ? mint : cyan)
        }
    }

    // MARK: - Helpers

    private static func fillRound(_ ctx: CGContext, _ rect: CGRect, radius: CGFloat, color: CGColor, stroke: CGColor? = nil) {
        let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
        ctx.addPath(path); ctx.setFillColor(color); ctx.fillPath()
        if let stroke = stroke {
            ctx.addPath(path); ctx.setStrokeColor(stroke); ctx.setLineWidth(1.5); ctx.strokePath()
        }
    }

    private static func drawButton(_ ctx: CGContext, _ rect: CGRect, title: String, color: CGColor) {
        fillRound(ctx, rect, radius: min(rect.width, rect.height) * 0.28, color: CGColor(red: 0.05, green: 0.065, blue: 0.11, alpha: 0.82), stroke: color)
        let size: CGFloat = rect.height > 80 ? 15 : 12
        let approx = CGFloat(title.count) * size * 0.62
        drawText(ctx, title, x: rect.midX - approx * 0.5, y: rect.midY - size * 0.55, size: size, color: white)
    }

    private static func drawBar(_ ctx: CGContext, rect: CGRect, value: Float, color: CGColor) {
        fillRound(ctx, rect, radius: rect.height * 0.5, color: CGColor(red: 1, green: 1, blue: 1, alpha: 0.14))
        let v = CGFloat(min(max(value.isFinite ? value : 0, 0), 1))
        if v > 0.001 {
            fillRound(ctx, CGRect(x: rect.minX, y: rect.minY, width: max(rect.height, rect.width * v), height: rect.height), radius: rect.height * 0.5, color: color)
        }
    }

    private static func drawSlider(_ ctx: CGContext, label: String, value: Float, rect: CGRect) {
        drawText(ctx, label, x: rect.minX, y: rect.minY, size: 12, color: dim)
        let bar = CGRect(x: rect.minX, y: rect.minY + 20, width: rect.width, height: 8)
        drawBar(ctx, rect: bar, value: value, color: cyan)
        let knobX = bar.minX + bar.width * CGFloat(min(max(value, 0), 1))
        ctx.setFillColor(white)
        ctx.fillEllipse(in: CGRect(x: knobX - 8, y: bar.midY - 8, width: 16, height: 16))
    }

    private static func zoneColor(_ value: Float) -> CGColor {
        if value >= 0.65 { return red }
        if value >= 0.30 { return amber }
        if value >= 0.08 { return gold }
        return green
    }

    private static func drawCarZones(_ ctx: CGContext, rect: CGRect, zones: M29DamageZones) {
        let body = CGPath(roundedRect: rect, cornerWidth: 26, cornerHeight: 26, transform: nil)
        ctx.addPath(body); ctx.setFillColor(CGColor(red: 0.10, green: 0.12, blue: 0.17, alpha: 0.95)); ctx.fillPath()
        let front = CGRect(x: rect.minX + 16, y: rect.minY + 6, width: rect.width - 32, height: 22)
        let rear = CGRect(x: rect.minX + 16, y: rect.maxY - 28, width: rect.width - 32, height: 22)
        let left = CGRect(x: rect.minX + 6, y: rect.minY + 34, width: 22, height: rect.height - 68)
        let right = CGRect(x: rect.maxX - 28, y: rect.minY + 34, width: 22, height: rect.height - 68)
        let roof = CGRect(x: rect.minX + 36, y: rect.minY + 36, width: rect.width - 72, height: rect.height - 72)
        for (r, v) in [(front, zones.front), (rear, zones.rear), (left, zones.left), (right, zones.right), (roof, zones.roof)] {
            fillRound(ctx, r, radius: 8, color: zoneColor(v))
        }
        ctx.addPath(body); ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.35)); ctx.setLineWidth(2); ctx.strokePath()
    }

    private static func starPath(center: CGPoint, outer: CGFloat, inner: CGFloat) -> CGPath {
        let path = CGMutablePath()
        for i in 0..<10 {
            let r = i % 2 == 0 ? outer : inner
            let angle = -CGFloat.pi / 2 + CGFloat(i) * CGFloat.pi / 5
            let p = CGPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r)
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()
        return path
    }

    private static func drawText(_ ctx: CGContext, _ text: String, x: CGFloat, y: CGFloat, size: CGFloat, color: CGColor) {
        let font = CTFontCreateWithName("HelveticaNeue-Bold" as CFString, size, nil)
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs))
        ctx.saveGState()
        ctx.textMatrix = .identity
        // CoreText draws upward; the context is already flipped to top-left.
        ctx.translateBy(x: x, y: y + size)
        ctx.scaleBy(x: 1, y: -1)
        ctx.textPosition = .zero
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }
}
