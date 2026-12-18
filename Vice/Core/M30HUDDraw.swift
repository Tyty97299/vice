import CoreGraphics
import CoreText
import Foundation

// M30 shared CoreGraphics UI renderer. It draws the HUD, the rebuilt CAR
// DAMAGE card, the responsive pause/settings panels and the synthetic UI
// snapshot backgrounds at real phone point sizes. The UIKit app uses the same
// M30HUDLayout tokens and the same card/panel geometry.

enum M30HUDDraw {
    private static let ink = CGColor(red: 0.02, green: 0.03, blue: 0.06, alpha: 0.78)
    private static let panel = CGColor(red: 0.035, green: 0.045, blue: 0.085, alpha: 0.86)
    private static let panelSolid = CGColor(red: 0.040, green: 0.052, blue: 0.095, alpha: 0.97)
    private static let stroke = CGColor(red: 1, green: 1, blue: 1, alpha: 0.24)
    private static let white = CGColor(red: 1, green: 1, blue: 1, alpha: 0.96)
    private static let dim = CGColor(red: 0.72, green: 0.78, blue: 0.86, alpha: 0.92)
    private static let cyan = CGColor(red: 0.22, green: 0.88, blue: 0.96, alpha: 1)
    private static let mint = CGColor(red: 0.30, green: 0.95, blue: 0.66, alpha: 1)
    private static let gold = CGColor(red: 1.0, green: 0.78, blue: 0.22, alpha: 1)
    private static let coral = CGColor(red: 1.0, green: 0.36, blue: 0.30, alpha: 1)
    private static let green = CGColor(red: 0.30, green: 0.90, blue: 0.55, alpha: 1)
    private static let amber = CGColor(red: 1.0, green: 0.62, blue: 0.18, alpha: 1)
    private static let red = CGColor(red: 1.0, green: 0.28, blue: 0.24, alpha: 1)

    // MARK: - UI snapshot rendering

    /// Returns an opaque RGBA buffer for a UI snapshot shot. The background
    /// is a simple original sky/street gradient; the HUD and panels above it
    /// use the shared M30 layout and CoreGraphics drawing.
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
            drawBackground(ctx, w: w, h: h)
            let focus = shot.focus
            let screen = shot.screen
            if focus.contains("settings") {
                if focus.contains("mainMenu") {
                    drawMainMenuBackdrop(ctx, w: w, h: h, screen: screen)
                }
                ctx.setFillColor(CGColor(red: 0.01, green: 0.015, blue: 0.03, alpha: 0.78))
                ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
                drawSettingsPanel(ctx, screen: screen)
            } else if focus.contains("pause") {
                let state = pauseState()
                drawHUD(ctx, w: w, h: h, screen: screen, state: state)
                ctx.setFillColor(CGColor(red: 0.01, green: 0.015, blue: 0.03, alpha: 0.72))
                ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
                drawPausePanel(ctx, screen: screen)
            } else {
                let state = M30SnapshotCatalog.damageState(forFocus: focus)
                drawHUD(ctx, w: w, h: h, screen: screen, state: state)
            }
        }
        return out
    }

    private static func pauseState() -> M29HUDState {
        var s = M29HUDState()
        s.inCar = true
        s.speedKmh = 54
        s.damage = 0.0
        s.zones = M29DamageZones()
        s.wantedStars = 2
        s.policeUnits = 3
        s.carName = "MARISOL COUPE"
        return s
    }

    private static func drawBackground(_ ctx: CGContext, w: CGFloat, h: CGFloat) {
        // Simple original skyline silhouettes and road bands so the panels
        // are readable against a scene-like backdrop in UI shots.
        let horizon = h * 0.50
        ctx.setFillColor(CGColor(red: 0.72, green: 0.78, blue: 0.84, alpha: 0.55))
        var x: CGFloat = 0
        var seed: CGFloat = 0.37
        while x < w {
            seed = (seed * 1.73 + 0.19).truncatingRemainder(dividingBy: 1.0)
            let bw = w * (0.035 + seed * 0.055)
            let bh = h * (0.07 + seed * 0.14)
            ctx.fill(CGRect(x: x, y: horizon - bh, width: bw, height: bh))
            x += bw + w * 0.012
        }
        ctx.setFillColor(CGColor(red: 0.19, green: 0.21, blue: 0.25, alpha: 0.75))
        ctx.fill(CGRect(x: 0, y: horizon, width: w, height: h * 0.035))
        ctx.setFillColor(CGColor(red: 0.62, green: 0.64, blue: 0.68, alpha: 0.35))
        let laneW = w * 0.02
        var lx = w * 0.10
        while lx < w * 0.90 {
            ctx.fill(CGRect(x: lx, y: horizon + h * 0.18, width: laneW, height: h * 0.02))
            ctx.fill(CGRect(x: lx + w * 0.01, y: horizon + h * 0.32, width: laneW * 1.6, height: h * 0.03))
            lx += w * 0.14
        }
    }

    private static func drawMainMenuBackdrop(_ ctx: CGContext, w: CGFloat, h: CGFloat, screen: M30Screen) {
        let safeMinY = CGFloat(screen.safeMinY)
        let safeH = CGFloat(screen.safeHeight)
        drawCentered(ctx, "VICE", centerX: w * 0.5, y: safeMinY + safeH * 0.18, size: 58, color: cyan)
        drawCentered(ctx, "MARISOL", centerX: w * 0.5, y: safeMinY + safeH * 0.18 + 70, size: 15, color: gold)
        let bw = min(CGFloat(300), w - 64)
        let bx = (w - bw) * 0.5
        let by = safeMinY + safeH * 0.18 + 116
        drawButton(ctx, CGRect(x: bx, y: by, width: bw, height: 46), title: "CONTINUE", color: mint, size: 14)
        drawButton(ctx, CGRect(x: bx, y: by + 58, width: bw, height: 46), title: "SETTINGS", color: cyan, size: 14)
    }

    // MARK: - HUD

    private static func drawHUD(_ ctx: CGContext, w: CGFloat, h: CGFloat, screen: M30Screen, state: M29HUDState) {
        let m = M30HUDLayout.metrics(screen: screen, leftHanded: false, inCar: state.inCar)
        let wanted = rect(m.wanted)
        let pause = rect(m.pause)
        let weapon = rect(m.weapon)
        let cash = rect(m.cash)
        let minimap = rect(m.minimap)
        let health = rect(m.health)
        let vehicle = rect(m.vehicle)

        // Wanted panel.
        fillRound(ctx, wanted, radius: 15, color: panel, stroke: stroke)
        let starCount = min(max(state.wantedStars, 0), 6)
        let spacing: CGFloat = m.compactPortrait ? 21.5 : 24.0
        let radius: CGFloat = m.compactPortrait ? 6.2 : 7.2
        let startX = wanted.minX + (m.compactPortrait ? 15 : 18)
        let starY = wanted.minY + 15.5
        for i in 0..<6 {
            let cx = startX + CGFloat(i) * spacing
            let path = starPath(center: CGPoint(x: cx, y: starY), outer: radius, inner: radius * 0.44)
            if i < starCount {
                ctx.addPath(path); ctx.setFillColor(gold); ctx.fillPath()
            } else {
                ctx.addPath(path); ctx.setFillColor(CGColor(red: 0.16, green: 0.19, blue: 0.25, alpha: 0.85)); ctx.fillPath()
                ctx.addPath(path); ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.28)); ctx.setLineWidth(0.8); ctx.strokePath()
            }
        }
        let wantedText = state.wantedStars > 0
            ? "WANTED \(starCount)/6 · UNITS \(state.policeUnits)" : "NO WANTED LEVEL"
        drawText(ctx, wantedText, x: wanted.minX + 10, y: wanted.minY + 26,
                 size: m.compactPortrait ? 8.6 : 9.8, color: state.wantedStars > 0 ? gold : dim)

        // Weapon chip below wanted.
        fillRound(ctx, weapon, radius: 11, color: panel, stroke: stroke)
        drawText(ctx, state.weaponName, x: weapon.minX + 11, y: weapon.minY + 10, size: 10.5, color: white)
        drawTextRight(ctx, state.ammo, x: weapon.maxX - 11, y: weapon.minY + 9, size: 12.5, color: gold)

        // Top-center glass pause chip, same family as the action buttons.
        fillRound(ctx, pause, radius: 22, color: CGColor(red: 0.07, green: 0.09, blue: 0.15, alpha: 0.58), stroke: CGColor(red: 1, green: 1, blue: 1, alpha: 0.42))
        ctx.setFillColor(white)
        fillRound(ctx, CGRect(x: pause.midX - 7.5, y: pause.midY - 8, width: 4.2, height: 16), radius: 2, color: white)
        fillRound(ctx, CGRect(x: pause.midX + 3.3, y: pause.midY - 8, width: 4.2, height: 16), radius: 2, color: white)

        // Cash pill.
        fillRound(ctx, cash, radius: 12, color: panel, stroke: stroke)
        drawText(ctx, "$\(state.cash)", x: cash.minX + 9, y: cash.minY + 11, size: m.compactPortrait ? 12.5 : 13.5, color: mint)
        drawTextRight(ctx, "BANK $\(state.bank)", x: cash.maxX - 9, y: cash.minY + 15, size: m.compactPortrait ? 7.4 : 8.2, color: dim)

        // Minimap.
        fillRound(ctx, minimap, radius: 16, color: CGColor(red: 0.03, green: 0.06, blue: 0.09, alpha: 0.88), stroke: stroke)
        ctx.setStrokeColor(CGColor(red: 0.20, green: 0.28, blue: 0.34, alpha: 0.9))
        ctx.setLineWidth(2.2)
        for i in 1...3 {
            let y = minimap.minY + minimap.height * CGFloat(i) / 4.0
            ctx.move(to: CGPoint(x: minimap.minX + 10, y: y)); ctx.addLine(to: CGPoint(x: minimap.maxX - 10, y: y))
            let x = minimap.minX + minimap.width * CGFloat(i) / 4.0
            ctx.move(to: CGPoint(x: x, y: minimap.minY + 10)); ctx.addLine(to: CGPoint(x: x, y: minimap.maxY - 10))
        }
        ctx.strokePath()
        ctx.setFillColor(cyan)
        ctx.fillEllipse(in: CGRect(x: minimap.midX - 5, y: minimap.midY - 5, width: 10, height: 10))
        if state.wantedStars > 0 {
            ctx.setFillColor(coral)
            for i in 0..<min(state.policeUnits, 5) {
                let px = minimap.minX + 16 + CGFloat((i * 31) % 56)
                let py = minimap.minY + 18 + CGFloat((i * 41) % 52)
                ctx.fillEllipse(in: CGRect(x: px - 3.2, y: py - 3.2, width: 6.4, height: 6.4))
            }
        }

        // Bottom-left health and armor.
        fillRound(ctx, health, radius: 13, color: panel, stroke: stroke)
        drawBar(ctx, CGRect(x: health.minX + 10, y: health.minY + 11, width: health.width - 20, height: 6),
                value: state.health / 100.0, color: state.health < 30 ? red : mint)
        drawText(ctx, "HEALTH \(Int(state.health.rounded()))", x: health.minX + 10, y: health.minY + 23, size: 8.6, color: dim)
        drawBar(ctx, CGRect(x: health.minX + 10, y: health.minY + 35, width: health.width - 20, height: 3.2),
                value: state.armor / 100.0, color: cyan)

        // MOVE joystick: readable over the car, still translucent.
        let stick = rect(m.joystick)
        let center = CGPoint(x: stick.midX, y: stick.midY)
        let r = stick.width * 0.5
        ctx.setFillColor(CGColor(red: 0.05, green: 0.07, blue: 0.12, alpha: 0.66))
        ctx.fillEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
        ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.52)); ctx.setLineWidth(2.0)
        ctx.strokeEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
        ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.22)); ctx.setLineWidth(1.0)
        ctx.strokeEllipse(in: CGRect(x: center.x - r + 8, y: center.y - r + 8, width: r * 2 - 16, height: r * 2 - 16))
        let kr: CGFloat = 26
        ctx.setFillColor(CGColor(red: 0.22, green: 0.88, blue: 0.96, alpha: 0.84))
        ctx.fillEllipse(in: CGRect(x: center.x - kr, y: center.y - kr, width: kr * 2, height: kr * 2))
        ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.72)); ctx.setLineWidth(1.6)
        ctx.strokeEllipse(in: CGRect(x: center.x - kr, y: center.y - kr, width: kr * 2, height: kr * 2))
        drawCentered(ctx, "MOVE", centerX: center.x, y: stick.maxY - 19, size: 7.6, color: CGColor(red: 1, green: 1, blue: 1, alpha: 0.78))

        if state.inCar {
            let go = rect(m.getOut)
            let hb = rect(m.handbrake)
            let horn = rect(m.horn)
            drawButton(ctx, horn, title: "HORN", color: cyan, size: 10.5)
            drawButton(ctx, hb, title: "HANDBRAKE", color: coral, size: 9.2)
            drawButton(ctx, go, title: "GET OUT", color: gold, size: 11)
            drawDamageCard(ctx, card: vehicle, state: state)
        }
        _ = w
        _ = h
    }

    private static func drawDamageCard(_ ctx: CGContext, card: CGRect, state: M29HUDState) {
        let L = M30HUDLayout.damageCard
        fillRound(ctx, card, radius: 15, color: panel, stroke: stroke)
        let x = card.minX
        let y = card.minY
        let pct = M30DamageRules.damagePercent(state.damage)
        let pctColor = damageColor(state.damage)
        let zones = state.zones
        let worst = M30DamageRules.worstZoneName(zones)
        let worstColor = worst == "NONE" ? dim : zoneColor(zones.worst)

        // Row 1: title left, speed right.
        drawText(ctx, "CAR DAMAGE", x: x + CGFloat(L.padding), y: y + CGFloat(L.titleY), size: 9.6, color: white)
        drawTextRight(ctx, "\(Int(state.speedKmh.rounded())) km/h", x: card.maxX - CGFloat(L.padding), y: y + CGFloat(L.titleY), size: 9.6, color: white)

        // Row 2: damage percent on its own line with worst zone named.
        let pctText = "\(pct)%"
        drawText(ctx, pctText, x: x + CGFloat(L.padding), y: y + CGFloat(L.damageY), size: 19.5, color: pctColor)
        let pctW = textWidth(pctText, size: 19.5)
        drawText(ctx, "DAMAGE", x: x + CGFloat(L.padding) + pctW + 4, y: y + CGFloat(L.worstY) + 3, size: 7.6, color: dim)
        let worstText = worst == "NONE" ? "NO DAMAGE" : "WORST · \(worst)"
        drawTextRight(ctx, worstText, x: card.maxX - CGFloat(L.padding), y: y + CGFloat(L.worstY), size: 7.4, color: worstColor)

        // Diagram in its own area.
        let dRect = CGRect(
            x: x + CGFloat(L.diagramX), y: y + CGFloat(L.diagramY),
            width: CGFloat(L.diagramWidth), height: CGFloat(L.diagramHeight)
        )
        drawZoneDiagram(ctx, rect: dRect, zones: zones)

        // Single non-overlapping column of five labels with values.
        let lx = x + CGFloat(L.labelX)
        let ly = y + CGFloat(L.labelY)
        let lw = CGFloat(L.labelWidth)
        let rowH = CGFloat(L.rowHeight)
        for i in 0..<5 {
            let rowY = ly + CGFloat(i) * rowH
            let value = zones.zoneValue(i)
            let highlighted = M30DamageRules.isHighlighted(zones, index: i)
            if highlighted {
                fillRound(ctx, CGRect(x: lx - 3, y: rowY, width: lw + 6, height: rowH - 1.0), radius: 3.5,
                          color: zoneColor(value).copy(alpha: 0.28) ?? zoneColor(value),
                          stroke: zoneColor(value).copy(alpha: 0.75))
            }
            let dot = CGRect(x: lx + 1, y: rowY + 3.6, width: 4.6, height: 4.6)
            ctx.setFillColor(zoneColor(value))
            ctx.fillEllipse(in: dot)
            let nameColor = highlighted ? white : dim
            drawText(ctx, M29DamageZones.zoneNames[i], x: lx + 8.5, y: rowY + 1.0, size: 7.8, color: nameColor)
            drawTextRight(ctx, "\(Int((value * 100).rounded()))%", x: lx + lw, y: rowY + 1.0, size: 7.8,
                          color: highlighted ? white : zoneColor(value))
        }
    }

    private static func drawZoneDiagram(_ ctx: CGContext, rect: CGRect, zones: M29DamageZones) {
        let body = rect.insetBy(dx: 1, dy: 1)
        fillRound(ctx, body, radius: 10, color: CGColor(red: 0.08, green: 0.10, blue: 0.15, alpha: 0.96), stroke: CGColor(red: 1, green: 1, blue: 1, alpha: 0.32))
        let front = CGRect(x: body.minX + 14, y: body.minY + 3, width: body.width - 28, height: 8)
        let rear = CGRect(x: body.minX + 14, y: body.maxY - 11, width: body.width - 28, height: 8)
        let left = CGRect(x: body.minX + 3, y: body.minY + 15, width: 8, height: body.height - 30)
        let right = CGRect(x: body.maxX - 11, y: body.minY + 15, width: 8, height: body.height - 30)
        let roof = CGRect(x: body.minX + 16, y: body.minY + 17, width: body.width - 32, height: body.height - 34)
        let parts: [(CGRect, Float, Int)] = [
            (front, zones.front, 0), (rear, zones.rear, 1), (left, zones.left, 2),
            (right, zones.right, 3), (roof, zones.roof, 4)
        ]
        for (r, v, idx) in parts {
            fillRound(ctx, r, radius: 3.5, color: zoneColor(v))
            if M30DamageRules.isHighlighted(zones, index: idx) {
                fillRound(ctx, r.insetBy(dx: -0.8, dy: -0.8), radius: 4.2,
                          color: CGColor(red: 0, green: 0, blue: 0, alpha: 0), stroke: white)
            }
        }
        // Small windshield / rear glass hints so the car reads top-down.
        fillRound(ctx, CGRect(x: body.minX + 21, y: body.minY + 22, width: body.width - 42, height: 5), radius: 2,
                  color: CGColor(red: 0.03, green: 0.05, blue: 0.08, alpha: 0.72))
        fillRound(ctx, CGRect(x: body.minX + 21, y: body.maxY - 27, width: body.width - 42, height: 5), radius: 2,
                  color: CGColor(red: 0.03, green: 0.05, blue: 0.08, alpha: 0.72))
    }

    // MARK: - Pause and settings panels

    private static func drawPausePanel(_ ctx: CGContext, screen: M30Screen) {
        let panelRect = rect(M30HUDLayout.pausePanel(screen))
        fillRound(ctx, panelRect, radius: 24, color: panelSolid, stroke: CGColor(red: 1, green: 1, blue: 1, alpha: 0.30))
        let x = panelRect.minX + 20
        let w = panelRect.width - 40
        drawText(ctx, "PAUSED", x: x, y: panelRect.minY + 16, size: 24, color: white)
        drawText(ctx, "VICE · MARISOL", x: x + 1, y: panelRect.minY + 47, size: 9, color: cyan)
        let items = M29PauseRules.menuItems
        let colors: [CGColor] = [mint, cyan, coral]
        for (i, title) in items.enumerated() {
            let r = CGRect(x: x, y: panelRect.minY + 74 + CGFloat(i) * 56, width: w, height: 46)
            drawButton(ctx, r, title: title, color: colors[i % colors.count], size: 13)
        }
    }

    private static func drawSettingsPanel(_ ctx: CGContext, screen: M30Screen) {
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
        drawSliderCell(ctx, x: x, y: y0 + 98, w: colW, label: "Master", value: 0.80)
        drawSliderCell(ctx, x: col2, y: y0 + 98, w: colW, label: "Music", value: 0.72)
        drawSliderCell(ctx, x: x, y: y0 + 126, w: colW, label: "SFX", value: 0.86)

        drawText(ctx, "CONTROLS", x: x, y: y0 + 160, size: 8.4, color: cyan)
        drawSliderCell(ctx, x: x, y: y0 + 172, w: colW, label: "Look sensitivity", value: 0.55)
        drawSliderCell(ctx, x: col2, y: y0 + 172, w: colW, label: "HUD scale", value: 0.40)
        drawSwitchRow(ctx, x: x, y: y0 + 200, w: w, label: "Left-handed layout", on: false)
        drawSwitchRow(ctx, x: x, y: y0 + 228, w: w, label: "Invert look", on: false)

        let buttonY = panelRect.maxY - 48
        drawButton(ctx, CGRect(x: x, y: buttonY, width: colW, height: 36), title: "BACK", color: cyan, size: 11.5)
        drawButton(ctx, CGRect(x: col2, y: buttonY, width: colW, height: 36), title: "RESUME", color: mint, size: 11.5)
    }

    private static func drawSliderCell(_ ctx: CGContext, x: CGFloat, y: CGFloat, w: CGFloat, label: String, value: CGFloat) {
        drawText(ctx, label, x: x, y: y, size: 8.6, color: dim)
        let bar = CGRect(x: x, y: y + 14, width: w, height: 5)
        fillRound(ctx, bar, radius: 2.5, color: CGColor(red: 1, green: 1, blue: 1, alpha: 0.16))
        let v = max(0, min(1, value))
        if v > 0.001 {
            fillRound(ctx, CGRect(x: bar.minX, y: bar.minY, width: max(bar.height, bar.width * v), height: bar.height),
                      radius: 2.5, color: cyan)
        }
        let kx = bar.minX + bar.width * v
        ctx.setFillColor(white)
        ctx.fillEllipse(in: CGRect(x: kx - 5, y: bar.midY - 5, width: 10, height: 10))
    }

    private static func drawSwitchRow(_ ctx: CGContext, x: CGFloat, y: CGFloat, w: CGFloat, label: String, on: Bool) {
        drawText(ctx, label, x: x, y: y + 6, size: 10, color: white)
        let sw = CGRect(x: x + w - 38, y: y + 3, width: 38, height: 21)
        fillRound(ctx, sw, radius: 10.5, color: on ? cyan : CGColor(red: 0.14, green: 0.17, blue: 0.24, alpha: 0.98), stroke: stroke)
        let knobX = on ? sw.maxX - 18 : sw.minX + 2
        ctx.setFillColor(white)
        ctx.fillEllipse(in: CGRect(x: knobX, y: sw.minY + 2.5, width: 16, height: 16))
    }

    // MARK: - Drawing helpers

    private static func rect(_ r: M29HUDLayout.Rect) -> CGRect {
        CGRect(x: CGFloat(r.x), y: CGFloat(r.y), width: CGFloat(r.w), height: CGFloat(r.h))
    }

    private static func damageColor(_ value: Float) -> CGColor {
        switch M30DamageRules.band(value) {
        case 3: return red
        case 2: return amber
        case 1: return gold
        default: return green
        }
    }

    private static func zoneColor(_ value: Float) -> CGColor {
        switch M30DamageRules.band(value) {
        case 3: return red
        case 2: return amber
        case 1: return gold
        default: return green
        }
    }

    private static func fillRound(_ ctx: CGContext, _ rect: CGRect, radius: CGFloat, color: CGColor, stroke: CGColor? = nil) {
        let r = max(0, min(radius, min(rect.width, rect.height) * 0.5))
        let path = CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil)
        ctx.addPath(path); ctx.setFillColor(color); ctx.fillPath()
        if let stroke = stroke {
            ctx.addPath(path); ctx.setStrokeColor(stroke); ctx.setLineWidth(1.0); ctx.strokePath()
        }
    }

    private static func drawButton(_ ctx: CGContext, _ rect: CGRect, title: String, color: CGColor, size: CGFloat) {
        fillRound(ctx, rect, radius: min(rect.width, rect.height) * 0.28,
                  color: CGColor(red: 0.05, green: 0.065, blue: 0.11, alpha: 0.84), stroke: color.copy(alpha: 0.85) ?? color)
        let tw = textWidth(title, size: size)
        drawText(ctx, title, x: rect.midX - tw * 0.5, y: rect.midY - size * 0.55, size: size, color: white)
    }

    private static func drawBar(_ ctx: CGContext, _ rect: CGRect, value: Float, color: CGColor) {
        fillRound(ctx, rect, radius: rect.height * 0.5, color: CGColor(red: 1, green: 1, blue: 1, alpha: 0.16))
        let v = CGFloat(min(max(value.isFinite ? value : 0, 0), 1))
        if v > 0.001 {
            fillRound(ctx, CGRect(x: rect.minX, y: rect.minY, width: max(rect.height, rect.width * v), height: rect.height),
                      radius: rect.height * 0.5, color: color)
        }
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

    private static func makeLine(_ text: String, size: CGFloat, color: CGColor) -> CTLine {
        let font = CTFontCreateWithName("HelveticaNeue-Bold" as CFString, size, nil)
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color
        ]
        return CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs))
    }

    private static func textWidth(_ text: String, size: CGFloat) -> CGFloat {
        let line = makeLine(text, size: size, color: white)
        return CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
    }

    private static func drawText(_ ctx: CGContext, _ text: String, x: CGFloat, y: CGFloat, size: CGFloat, color: CGColor) {
        let line = makeLine(text, size: size, color: color)
        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.translateBy(x: x, y: y + size)
        ctx.scaleBy(x: 1, y: -1)
        ctx.textPosition = .zero
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }

    private static func drawTextRight(_ ctx: CGContext, _ text: String, x: CGFloat, y: CGFloat, size: CGFloat, color: CGColor) {
        let w = textWidth(text, size: size)
        drawText(ctx, text, x: x - w, y: y, size: size, color: color)
    }

    private static func drawCentered(_ ctx: CGContext, _ text: String, centerX: CGFloat, y: CGFloat, size: CGFloat, color: CGColor) {
        let w = textWidth(text, size: size)
        drawText(ctx, text, x: centerX - w * 0.5, y: y, size: size, color: color)
    }
}
