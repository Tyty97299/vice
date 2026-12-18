import CoreGraphics
import CoreText
import Foundation

// M33 HUD and panel renderer. Uses the M33HUDLayout solver and draws the full
// in-car and on-foot clusters, HUD matrix sheets, worst-case HUD shots and
// settings switches with clear ON/OFF labels.

enum M33HUDDraw {
    private static let ink = M30HUDDraw.ink
    private static let panel = M30HUDDraw.panel
    private static let panelSolid = M30HUDDraw.panelSolid
    private static let stroke = M30HUDDraw.stroke
    private static let white = M30HUDDraw.white
    private static let dim = M30HUDDraw.dim
    private static let cyan = M30HUDDraw.cyan
    private static let mint = M30HUDDraw.mint
    private static let gold = M30HUDDraw.gold
    private static let coral = M30HUDDraw.coral
    private static let green = M30HUDDraw.green
    private static let amber = M30HUDDraw.amber
    private static let red = M30HUDDraw.red

    static func renderUIShot(_ shot: M30UIShot) -> [UInt8] {
        let pw = max(shot.pixelWidth, 1)
        let ph = max(shot.pixelHeight, 1)
        var out = [UInt8](repeating: 0, count: pw * ph * 4)
        for y in 0..<ph {
            let t = Float(y) / Float(max(ph - 1, 1))
            let rgb: (Float, Float, Float)
            if t < 0.44 {
                let k = t / 0.44
                rgb = (0.22 + 0.34 * k, 0.43 + 0.30 * k, 0.66 + 0.20 * k)
            } else if t < 0.50 {
                let k = (t - 0.44) / 0.06
                rgb = (0.75 - 0.10 * k, 0.80 - 0.08 * k, 0.86 - 0.05 * k)
            } else {
                let k = (t - 0.50) / 0.50
                rgb = (0.50 - 0.13 * k, 0.52 - 0.12 * k, 0.56 - 0.12 * k)
            }
            let r = UInt8(max(0, min(1, rgb.0)) * 255)
            let g = UInt8(max(0, min(1, rgb.1)) * 255)
            let b = UInt8(max(0, min(1, rgb.2)) * 255)
            for x in 0..<pw {
                let i = (y * pw + x) * 4
                out[i] = r; out[i + 1] = g; out[i + 2] = b; out[i + 3] = 255
            }
        }
        out.withUnsafeMutableBytes { raw in
            guard let base = raw.baseAddress else { return }
            guard let ctx = CGContext(
                data: base, width: pw, height: ph, bitsPerComponent: 8,
                bytesPerRow: pw * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return }
            ctx.translateBy(x: 0, y: CGFloat(ph))
            ctx.scaleBy(x: CGFloat(shot.scale), y: -CGFloat(shot.scale))
            let w = CGFloat(shot.logicalWidth)
            let h = CGFloat(shot.logicalHeight)
            let focus = shot.focus
            if focus.contains("hudMatrix") {
                drawMatrix(ctx, w: w, h: h, focus: focus)
            } else if focus.contains("worst") {
                drawWorst(ctx, w: w, h: h, focus: focus)
            } else if focus.contains("settings") {
                ctx.setFillColor(CGColor(red: 0.01, green: 0.015, blue: 0.03, alpha: 0.78))
                ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
                drawSettingsPanel(ctx, screen: screenForWorst(focus))
            } else {
                drawSceneBackdrop(ctx, w: w, h: h)
                let screen = M33Screens.iphone15ProLandscape
                drawHUD(ctx, screen: screen, leftHanded: false, inCar: true, wantedStars: 2, units: 3, state: defaultState(inCar: true, wanted: 2, units: 3), scale: 1.0)
            }
        }
        return out
    }

    // MARK: - Full HUD

    static func drawHUD(
        _ ctx: CGContext,
        screen: M30Screen,
        leftHanded: Bool,
        inCar: Bool,
        wantedStars: Int,
        units: Int,
        state: M29HUDState,
        scale: Float
    ) {
        let m = M33HUDLayout.metrics(
            screen: screen, leftHanded: leftHanded, inCar: inCar,
            wantedStars: wantedStars, units: units, scale: scale,
            hasUse: state.message.hasPrefix("USE")
        )
        let s = CGFloat(m.scale)
        let wanted = rect(m.wanted)
        let pause = rect(m.pause)
        let weapon = rect(m.weapon)
        let cash = rect(m.cash)
        let minimap = rect(m.minimap)
        let health = rect(m.health)

        // Wanted panel: stars and a single line that fits at wanted 6/6.
        fillRound(ctx, wanted, radius: 15 * s, color: panel, stroke: stroke)
        let stars = min(max(wantedStars, 0), 6)
        let radius: CGFloat = (screen.isPortrait ? 5.8 : 6.8) * s
        let spacing: CGFloat = (screen.isPortrait ? 19.0 : 23.5) * s
        let startX = wanted.minX + 13 * s
        let starY = wanted.minY + 15 * s
        for i in 0..<6 {
            let cx = startX + CGFloat(i) * spacing
            let path = M30HUDDraw.starPath(center: CGPoint(x: cx, y: starY), outer: radius, inner: radius * 0.44)
            if i < stars {
                ctx.addPath(path); ctx.setFillColor(gold); ctx.fillPath()
            } else {
                ctx.addPath(path); ctx.setFillColor(CGColor(red: 0.16, green: 0.19, blue: 0.25, alpha: 0.85)); ctx.fillPath()
                ctx.addPath(path); ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.28)); ctx.setLineWidth(0.8); ctx.strokePath()
            }
        }
        let wantedText = M33HUDLayout.wantedText(stars: stars, units: units)
        let wantedSize = (screen.isPortrait ? 8.4 : 9.2) * s
        let wantedColor: CGColor = stars > 0 ? gold : dim
        let wantedTW = M30HUDDraw.textWidth(wantedText, size: wantedSize)
        drawText(ctx, wantedText, x: wanted.minX + 10 * s, y: wanted.minY + 27 * s, size: wantedSize, color: wantedColor)
        if wantedTW > wanted.width - 18 * s {
            // Keep the line inside the panel even on the smallest phone.
            drawText(ctx, stars > 0 ? "WANTED \(stars)/6" : "NO WANTED LEVEL", x: wanted.minX + 10 * s, y: wanted.minY + 27 * s, size: wantedSize, color: wantedColor)
        }

        // Weapon chip below wanted (on foot only, matching the app).
        if !inCar {
            fillRound(ctx, weapon, radius: 11 * s, color: panel, stroke: stroke)
            drawText(ctx, state.weaponName, x: weapon.minX + 11 * s, y: weapon.minY + 10 * s, size: 10.5 * s, color: white)
            drawTextRight(ctx, state.ammo, x: weapon.maxX - 11 * s, y: weapon.minY + 9 * s, size: 12.5 * s, color: gold)
        }

        // Pause chip.
        fillRound(ctx, pause, radius: pause.width * 0.5, color: CGColor(red: 0.07, green: 0.09, blue: 0.15, alpha: 0.58), stroke: CGColor(red: 1, green: 1, blue: 1, alpha: 0.42))
        fillRound(ctx, CGRect(x: pause.midX - 7.5 * s, y: pause.midY - 8 * s, width: 4.2 * s, height: 16 * s), radius: 2 * s, color: white)
        fillRound(ctx, CGRect(x: pause.midX + 3.3 * s, y: pause.midY - 8 * s, width: 4.2 * s, height: 16 * s), radius: 2 * s, color: white)

        // Cash pill.
        fillRound(ctx, cash, radius: 12 * s, color: panel, stroke: stroke)
        let cashText = "$\(state.cash)"
        let bankText = "BANK $\(state.bank)"
        let cashSize = (screen.isPortrait ? 12.2 : 13.2) * s
        let bankSize = (screen.isPortrait ? 7.2 : 8.0) * s
        drawText(ctx, cashText, x: cash.minX + 9 * s, y: cash.minY + 11 * s, size: cashSize, color: mint)
        drawTextRight(ctx, bankText, x: cash.maxX - 9 * s, y: cash.minY + 15 * s, size: bankSize, color: dim)

        // Minimap.
        fillRound(ctx, minimap, radius: 16 * s, color: CGColor(red: 0.03, green: 0.06, blue: 0.09, alpha: 0.88), stroke: stroke)
        ctx.setStrokeColor(CGColor(red: 0.20, green: 0.28, blue: 0.34, alpha: 0.9))
        ctx.setLineWidth(2.0 * s)
        for i in 1...3 {
            let y = minimap.minY + minimap.height * CGFloat(i) / 4.0
            ctx.move(to: CGPoint(x: minimap.minX + 10 * s, y: y)); ctx.addLine(to: CGPoint(x: minimap.maxX - 10 * s, y: y))
            let x = minimap.minX + minimap.width * CGFloat(i) / 4.0
            ctx.move(to: CGPoint(x: x, y: minimap.minY + 10 * s)); ctx.addLine(to: CGPoint(x: x, y: minimap.maxY - 10 * s))
        }
        ctx.strokePath()
        ctx.setFillColor(cyan)
        let dot = 8 * s
        ctx.fillEllipse(in: CGRect(x: minimap.midX - dot * 0.5, y: minimap.midY - dot * 0.5, width: dot, height: dot))
        if wantedStars > 0 {
            ctx.setFillColor(coral)
            for i in 0..<min(max(units, 1), 5) {
                let px = minimap.minX + 16 * s + CGFloat((i * 31) % 56) * s
                let py = minimap.minY + 18 * s + CGFloat((i * 41) % 52) * s
                let r = 3.0 * s
                ctx.fillEllipse(in: CGRect(x: px - r, y: py - r, width: r * 2, height: r * 2))
            }
        }

        // Health and armor pill above the joystick.
        fillRound(ctx, health, radius: 13 * s, color: panel, stroke: stroke)
        M30HUDDraw.drawBar(ctx, CGRect(x: health.minX + 10 * s, y: health.minY + 10 * s, width: health.width - 20 * s, height: 6 * s),
                           value: state.health / 100.0, color: state.health < 30 ? red : mint)
        drawText(ctx, "HEALTH \(Int(state.health.rounded()))", x: health.minX + 10 * s, y: health.minY + 22 * s, size: 8.6 * s, color: dim)
        M30HUDDraw.drawBar(ctx, CGRect(x: health.minX + 10 * s, y: health.minY + 35 * s, width: health.width - 20 * s, height: 3.0 * s),
                           value: state.armor / 100.0, color: cyan)

        // MOVE joystick.
        let stick = rect(m.joystick)
        let center = CGPoint(x: stick.midX, y: stick.midY)
        let r = stick.width * 0.5
        ctx.setFillColor(CGColor(red: 0.05, green: 0.07, blue: 0.12, alpha: 0.66))
        ctx.fillEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
        ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.52)); ctx.setLineWidth(2.0 * s)
        ctx.strokeEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
        ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.22)); ctx.setLineWidth(1.0 * s)
        ctx.strokeEllipse(in: CGRect(x: center.x - r + 8 * s, y: center.y - r + 8 * s, width: r * 2 - 16 * s, height: r * 2 - 16 * s))
        let kr: CGFloat = 26 * s
        ctx.setFillColor(CGColor(red: 0.22, green: 0.88, blue: 0.96, alpha: 0.84))
        ctx.fillEllipse(in: CGRect(x: center.x - kr, y: center.y - kr, width: kr * 2, height: kr * 2))
        ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.72)); ctx.setLineWidth(1.6 * s)
        ctx.strokeEllipse(in: CGRect(x: center.x - kr, y: center.y - kr, width: kr * 2, height: kr * 2))
        drawCentered(ctx, "MOVE", centerX: center.x, y: stick.maxY - 19 * s, size: 7.6 * s, color: CGColor(red: 1, green: 1, blue: 1, alpha: 0.78))

        let car = rect(m.car)
        if inCar {
            drawButton(ctx, rect(m.horn), title: "HORN", color: cyan, size: 10.0 * s)
            drawButton(ctx, rect(m.handbrake), title: "HANDBRAKE", color: coral, size: 8.2 * s)
            drawButton(ctx, car, title: "GET OUT", color: gold, size: 10.5 * s)
            M30HUDDraw.drawDamageCard(ctx, card: rect(m.vehicle), state: state)
        } else {
            drawButton(ctx, rect(m.shoulder), title: "SWAP", color: cyan, size: 8.6 * s)
            drawButton(ctx, rect(m.reload), title: "RELOAD", color: mint, size: 8.0 * s)
            drawButton(ctx, rect(m.aim), title: "AIM", color: cyan, size: 9.0 * s)
            drawButton(ctx, rect(m.dodge), title: "DODGE", color: white, size: 8.2 * s)
            drawButton(ctx, rect(m.sprint), title: "SPRINT", color: mint, size: 8.2 * s)
            drawButton(ctx, rect(m.run), title: "RUN", color: cyan, size: 9.0 * s)
            drawButton(ctx, rect(m.heavy), title: "HEAVY", color: gold, size: 8.8 * s)
            drawButton(ctx, rect(m.punch), title: state.weaponName == "FISTS" ? "PUNCH" : "FIRE", color: coral, size: 8.8 * s)
            drawButton(ctx, rect(m.jump), title: "JUMP", color: gold, size: 9.0 * s)
            let canEnter = state.message.contains("GET IN")
            drawButton(ctx, car, title: canEnter ? "GET IN" : "CAR", color: canEnter ? cyan : CGColor(red: 0.55, green: 0.58, blue: 0.64, alpha: 1), size: 10.5 * s)
            if m.hasUse {
                drawButton(ctx, rect(m.use), title: state.message, color: gold, size: 10.0 * s)
            }
        }
    }

    // MARK: - Matrix and worst-case sheets

    private static func drawMatrix(_ ctx: CGContext, w: CGFloat, h: CGFloat, focus: String) {
        let portrait = focus.contains("Portrait")
        let left = focus.contains("Left")
        let screens = portrait ? M33Screens.portrait : M33Screens.landscape
        let rows = screens.count * 2
        let cols = 3
        let cellW = w / CGFloat(cols)
        let cellH = h / CGFloat(rows)
        let wantedValues = [0, 3, 6]
        for (row, _) in (0..<rows).enumerated() {
            let screen = screens[row / 2]
            let inCar = row % 2 == 0
            for col in 0..<cols {
                let wanted = wantedValues[col]
                let x0 = CGFloat(col) * cellW
                let y0 = CGFloat(row) * cellH
                let label = "\(screen.name) · \(inCar ? "DRIVE" : "ON FOOT") · WANTED \(wanted)/6"
                drawText(ctx, label, x: x0 + 10, y: y0 + 6, size: 10, color: white)
                let availW = cellW - 20
                let availH = cellH - 40
                let sc = min(availW / CGFloat(screen.width), availH / CGFloat(screen.height))
                let fw = CGFloat(screen.width) * sc
                let fh = CGFloat(screen.height) * sc
                let fx = x0 + (cellW - fw) * 0.5
                let fy = y0 + 26 + (availH - fh) * 0.5
                let frame = CGRect(x: fx, y: fy, width: fw, height: fh)
                fillRound(ctx, frame.insetBy(dx: -2, dy: -2), radius: 8, color: CGColor(red: 0.02, green: 0.025, blue: 0.04, alpha: 1), stroke: stroke)
                ctx.saveGState()
                ctx.clip(to: frame)
                ctx.translateBy(x: frame.minX, y: frame.minY)
                ctx.scaleBy(x: sc, y: sc)
                M30HUDDraw.drawBackground(ctx, w: CGFloat(screen.width), h: CGFloat(screen.height))
                let state = defaultState(inCar: inCar, wanted: wanted, units: wanted == 0 ? 0 : (wanted == 3 ? 4 : 7))
                drawHUD(ctx, screen: screen, leftHanded: left, inCar: inCar, wantedStars: wanted, units: state.policeUnits, state: state, scale: 1.0)
                ctx.restoreGState()
            }
        }
    }

    private static func drawWorst(_ ctx: CGContext, w: CGFloat, h: CGFloat, focus: String) {
        let screen: M30Screen
        let left: Bool
        let inCar: Bool
        let wanted: Int
        let units: Int
        if focus.contains("SEPortrait") {
            screen = M33Screens.sePortrait
            left = false
            inCar = false
            wanted = 3
            units = 4
        } else if focus.contains("LeftHanded") {
            screen = M33Screens.iphone15ProLandscape
            left = true
            inCar = false
            wanted = 6
            units = 7
        } else if focus.contains("Driving") {
            screen = M33Screens.iphone15ProLandscape
            left = false
            inCar = true
            wanted = 6
            units = 7
        } else {
            screen = M33Screens.iphone15ProLandscape
            left = false
            inCar = false
            wanted = 6
            units = 7
        }
        drawSceneBackdrop(ctx, w: w, h: h)
        let state = defaultState(inCar: inCar, wanted: wanted, units: units)
        drawHUD(ctx, screen: screen, leftHanded: left, inCar: inCar, wantedStars: wanted, units: units, state: state, scale: 1.0)
    }

    private static func drawSceneBackdrop(_ ctx: CGContext, w: CGFloat, h: CGFloat) {
        M30HUDDraw.drawBackground(ctx, w: w, h: h)
    }

    private static func defaultState(inCar: Bool, wanted: Int, units: Int) -> M29HUDState {
        var s = M29HUDState()
        s.inCar = inCar
        s.wantedStars = wanted
        s.policeUnits = units
        s.speedKmh = inCar ? 62 : 0
        s.damage = 0.18
        s.zones = M29DamageZones(front: 0.22, rear: 0.05, left: 0.10, right: 0.08, roof: 0.04)
        s.weaponName = "FISTS"
        s.ammo = "0/3"
        s.cash = 48250
        s.bank = 120000
        s.health = 100
        s.armor = 50
        s.carName = "HARBOR SEDAN"
        s.message = inCar ? "" : (wanted == 6 ? "USE · SHOP" : "")
        return s
    }

    private static func screenForWorst(_ focus: String) -> M30Screen {
        if focus.contains("SEPortrait") { return M33Screens.sePortrait }
        return M33Screens.iphone15ProLandscape
    }

    // MARK: - Settings with clear switches

    static func drawSettingsPanel(_ ctx: CGContext, screen: M30Screen) {
        let panelRect = rect(M30HUDLayout.settingsPanel(screen))
        fillRound(ctx, panelRect, radius: 24, color: panelSolid, stroke: CGColor(red: 1, green: 1, blue: 1, alpha: 0.30))
        let x = panelRect.minX + 16
        let w = panelRect.width - 32
        let y0 = panelRect.minY
        let colW = (w - 10) * 0.5
        let col2 = x + colW + 10

        drawText(ctx, "SETTINGS", x: x, y: y0 + 10, size: 20, color: white)

        drawText(ctx, "GRAPHICS QUALITY", x: x, y: y0 + 40, size: 8.4, color: cyan)
        let qualities = ["LOW", "MEDIUM", "HIGH", "ULTRA"]
        let segGap: CGFloat = 6
        let segW = (w - segGap * 3) / 4
        for (i, q) in qualities.enumerated() {
            let r = CGRect(x: x + CGFloat(i) * (segW + segGap), y: y0 + 52, width: segW, height: 24)
            let selected = q == "HIGH"
            fillRound(ctx, r, radius: 7,
                      color: selected ? cyan : CGColor(red: 0.08, green: 0.10, blue: 0.16, alpha: 0.95),
                      stroke: stroke)
            drawCentered(ctx, q, centerX: r.midX, y: r.minY + 7, size: 8.6, color: selected ? ink : white)
        }

        drawText(ctx, "AUDIO", x: x, y: y0 + 86, size: 8.4, color: cyan)
        M30HUDDraw.drawSliderCell(ctx, x: x, y: y0 + 98, w: colW, label: "Master", value: 0.80)
        M30HUDDraw.drawSliderCell(ctx, x: col2, y: y0 + 98, w: colW, label: "Music", value: 0.72)
        M30HUDDraw.drawSliderCell(ctx, x: x, y: y0 + 126, w: colW, label: "SFX", value: 0.86)

        drawText(ctx, "CONTROLS", x: x, y: y0 + 160, size: 8.4, color: cyan)
        M30HUDDraw.drawSliderCell(ctx, x: x, y: y0 + 172, w: colW, label: "Look sensitivity", value: 0.55)
        M30HUDDraw.drawSliderCell(ctx, x: col2, y: y0 + 172, w: colW, label: "HUD scale", value: 0.40)

        drawSwitchRow(ctx, x: x, y: y0 + 200, w: w, label: "Left-handed layout", on: true)
        drawSwitchRow(ctx, x: x, y: y0 + 234, w: w, label: "Invert look", on: false)

        let buttonY = panelRect.maxY - 48
        drawButton(ctx, CGRect(x: x, y: buttonY, width: colW, height: 36), title: "BACK", color: cyan, size: 11.5)
        drawButton(ctx, CGRect(x: col2, y: buttonY, width: colW, height: 36), title: "RESUME", color: mint, size: 11.5)
    }

    /// Switch row with an explicit ON/OFF text badge inside the pill. The
    /// state is readable without relying on colour or knob position alone.
    static func drawSwitchRow(_ ctx: CGContext, x: CGFloat, y: CGFloat, w: CGFloat, label: String, on: Bool) {
        drawText(ctx, label, x: x, y: y + 5, size: 10, color: white)
        let sw = CGRect(x: x + w - 64, y: y + 2, width: 64, height: 26)
        let fill = on ? cyan : CGColor(red: 0.12, green: 0.14, blue: 0.20, alpha: 0.98)
        fillRound(ctx, sw, radius: 13, color: fill, stroke: on ? cyan : CGColor(red: 1, green: 1, blue: 1, alpha: 0.28))
        let stateText = on ? "ON" : "OFF"
        let stateX = on ? sw.minX + 9 : sw.minX + 25
        drawText(ctx, stateText, x: stateX, y: sw.minY + 7, size: 8.6, color: on ? ink : white)
        let knobR: CGFloat = 10
        let knobX = on ? sw.maxX - knobR - 3 : sw.minX + 3
        ctx.setFillColor(white)
        ctx.fillEllipse(in: CGRect(x: knobX, y: sw.minY + 3, width: knobR * 2, height: knobR * 2))
    }

    // MARK: - Helpers

    private static func rect(_ r: M29HUDLayout.Rect) -> CGRect {
        CGRect(x: CGFloat(r.x), y: CGFloat(r.y), width: CGFloat(r.w), height: CGFloat(r.h))
    }

    private static func fillRound(_ ctx: CGContext, _ rect: CGRect, radius: CGFloat, color: CGColor, stroke: CGColor? = nil) {
        M30HUDDraw.fillRound(ctx, rect, radius: radius, color: color, stroke: stroke)
    }

    private static func drawButton(_ ctx: CGContext, _ rect: CGRect, title: String, color: CGColor, size: CGFloat) {
        M30HUDDraw.drawButton(ctx, rect, title: title, color: color, size: size)
    }

    private static func drawText(_ ctx: CGContext, _ text: String, x: CGFloat, y: CGFloat, size: CGFloat, color: CGColor) {
        M30HUDDraw.drawText(ctx, text, x: x, y: y, size: size, color: color)
    }

    private static func drawTextRight(_ ctx: CGContext, _ text: String, x: CGFloat, y: CGFloat, size: CGFloat, color: CGColor) {
        M30HUDDraw.drawTextRight(ctx, text, x: x, y: y, size: size, color: color)
    }

    private static func drawCentered(_ ctx: CGContext, _ text: String, centerX: CGFloat, y: CGFloat, size: CGFloat, color: CGColor) {
        M30HUDDraw.drawCentered(ctx, text, centerX: centerX, y: y, size: size, color: color)
    }
}
