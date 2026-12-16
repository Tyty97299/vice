import UIKit

// M14 first-person viewmodel. Core Graphics art only: detailed leather gloves,
// jacket sleeves and a held pistol or shotgun, driven by M14ViewModelState.
final class M14PlayerView: UIView {
    private var state = M14ViewModelState()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        isUserInteractionEnabled = false
        contentMode = .redraw
        isHidden = true
    }

    required init?(coder: NSCoder) {
        fatalError("M14PlayerView is created in code.")
    }

    func update(stats: WorldStats) {
        let next = stats.m14PlayerView
        guard next != state else { return }
        state = next
        isHidden = !next.visible
        if next.visible { setNeedsDisplay() }
    }

    override func draw(_ rect: CGRect) {
        guard state.visible, state.weapon != .none, let ctx = UIGraphicsGetCurrentContext() else { return }
        let w = bounds.width
        let h = bounds.height
        guard w > 1, h > 1 else { return }
        let u = max(min(w, h) / 390.0, 0.7)
        let aim = CGFloat(state.aimBlend)
        let lower = CGFloat(state.sprintLower)
        let recoil = CGFloat(state.recoil)
        let reload = CGFloat(state.reloadProgress)

        ctx.saveGState()
        if state.shoulderLeft {
            ctx.translateBy(x: w, y: 0)
            ctx.scaleBy(x: -1, y: 1)
        }
        let anchorFrac: CGFloat = (state.weapon == .pistol ? 0.74 : 0.83) - 0.20 * aim
        let baseX = w * anchorFrac
            + CGFloat(state.swayX) * 16.0 * u
            + CGFloat(state.bobX) * 10.0 * u
            - recoil * 7.0 * u
        let baseY = h * 0.97
            + CGFloat(state.swayY) * 11.0 * u
            + CGFloat(state.bobY) * 8.0 * u
            + lower * 30.0 * u
            + aim * 8.0 * u
            - recoil * 3.0 * u
        ctx.translateBy(x: baseX, y: baseY)
        ctx.rotate(by: lower * 0.14 + recoil * 0.055 - aim * 0.025 + CGFloat(state.swayX) * 0.020)
        ctx.scaleBy(x: u, y: u)

        if state.weapon == .pistol {
            drawPistol(ctx: ctx, aim: aim, recoil: recoil, reload: reload)
        } else {
            drawShotgun(ctx: ctx, aim: aim, recoil: recoil, reload: reload)
        }
        ctx.restoreGState()
    }

    // MARK: - Shared art helpers

    private func fillGradient(_ ctx: CGContext, path: CGPath, colors: [UIColor], start: CGPoint, end: CGPoint) {
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        let space = CGColorSpaceCreateDeviceRGB()
        let cgColors = colors.map { $0.cgColor } as CFArray
        if let gradient = CGGradient(colorsSpace: space, colors: cgColors, locations: nil) {
            ctx.drawLinearGradient(gradient, start: start, end: end, options: [])
        }
        ctx.restoreGState()
    }

    private func fill(_ ctx: CGContext, path: CGPath, color: UIColor) {
        ctx.addPath(path)
        ctx.setFillColor(color.cgColor)
        ctx.fillPath()
    }

    private func stroke(_ ctx: CGContext, path: CGPath, color: UIColor, width: CGFloat) {
        ctx.addPath(path)
        ctx.setStrokeColor(color.cgColor)
        ctx.setLineWidth(width)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.strokePath()
    }

    private func rrect(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ radius: CGFloat) -> CGPath {
        CGPath(
            roundedRect: CGRect(x: x, y: y, width: width, height: height),
            cornerWidth: radius, cornerHeight: radius, transform: nil
        )
    }

    private func polygon(_ points: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        guard let first = points.first else { return path }
        path.move(to: first)
        for point in points.dropFirst() { path.addLine(to: point) }
        path.closeSubpath()
        return path
    }

    private func ellipse(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> CGPath {
        CGPath(ellipseIn: CGRect(x: x - rx, y: y - ry, width: rx * 2, height: ry * 2), transform: nil)
    }

    // MARK: - Glove and sleeve

    /// Draws a leather-gloved hand with knuckle pads and finger seams.
    private func drawGlove(_ ctx: CGContext, center: CGPoint, angle: CGFloat, scale: CGFloat, palmUp: Bool = true) {
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: angle)
        ctx.scaleBy(x: scale, y: scale)
        let leatherDark = UIColor(red: 0.085, green: 0.070, blue: 0.058, alpha: 1.0)
        let leatherMid = UIColor(red: 0.185, green: 0.145, blue: 0.112, alpha: 1.0)
        let leatherLight = UIColor(red: 0.285, green: 0.225, blue: 0.172, alpha: 1.0)
        let stitch = UIColor(red: 0.56, green: 0.46, blue: 0.34, alpha: 0.85)

        // Palm and back of hand.
        let palm = polygon([
            CGPoint(x: -34, y: -22), CGPoint(x: 22, y: -30), CGPoint(x: 40, y: -8),
            CGPoint(x: 36, y: 34), CGPoint(x: 4, y: 46), CGPoint(x: -30, y: 32)
        ])
        fillGradient(ctx, path: palm, colors: [leatherLight, leatherMid, leatherDark], start: CGPoint(x: -25, y: -30), end: CGPoint(x: 30, y: 42))
        stroke(ctx, path: palm, color: UIColor(white: 0.02, alpha: 0.8), width: 2.0)

        // Four fingers curled around the grip / fore-end.
        let fingerOffsets: [CGFloat] = [-28, -10, 8, 26]
        for (index, fy) in fingerOffsets.enumerated() {
            let len: CGFloat = index == 3 ? 34 : 42
            let finger = rrect(-42, fy, len, 15.5, 7.5)
            fillGradient(
                ctx, path: finger,
                colors: [leatherLight, leatherMid, leatherDark],
                start: CGPoint(x: -40, y: fy), end: CGPoint(x: -40 + len, y: fy + 16)
            )
            stroke(ctx, path: finger, color: UIColor(white: 0.015, alpha: 0.85), width: 1.8)
            // Knuckle pad and seam.
            fill(ctx, path: rrect(-32 + (index % 2 == 0 ? 0 : 3), fy + 2.0, 13, 10.5, 5), color: leatherDark)
            stroke(ctx, path: polygon([CGPoint(x: -18, y: fy + 5), CGPoint(x: -17, y: fy + 11)]), color: stitch, width: 1.1)
        }

        // Thumb along the top edge.
        let thumb = rrect(-18, -38, 38, 17, 8.5)
        fillGradient(ctx, path: thumb, colors: [leatherLight, leatherMid, leatherDark], start: CGPoint(x: -16, y: -38), end: CGPoint(x: 18, y: -20))
        stroke(ctx, path: thumb, color: UIColor(white: 0.015, alpha: 0.85), width: 1.8)

        // Wrist strap and cuff.
        let strap = rrect(14, 28, 34, 22, 7)
        fillGradient(ctx, path: strap, colors: [leatherMid, leatherDark], start: CGPoint(x: 14, y: 28), end: CGPoint(x: 48, y: 50))
        stroke(ctx, path: strap, color: stitch, width: 1.3)
        fill(ctx, path: rrect(29, 33, 8, 12, 2.5), color: UIColor(red: 0.16, green: 0.15, blue: 0.14, alpha: 1.0))
        if palmUp {
            // A few stitched panel seams across the back of the hand.
            let seam = CGMutablePath()
            seam.move(to: CGPoint(x: -20, y: -16))
            seam.addQuadCurve(to: CGPoint(x: 10, y: 26), control: CGPoint(x: -12, y: 8))
            stroke(ctx, path: seam, color: stitch, width: 1.2)
            stroke(ctx, path: ellipse(-6, 2, 8, 10), color: UIColor(white: 0.02, alpha: 0.35), width: 1.2)
        }
        ctx.restoreGState()
    }

    /// Draws a jacket sleeve from a cuff toward a shoulder point off screen.
    private func drawSleeve(_ ctx: CGContext, cuff: CGPoint, shoulder: CGPoint, cuffWidth: CGFloat, shoulderWidth: CGFloat, angle: CGFloat) {
        ctx.saveGState()
        ctx.translateBy(x: cuff.x, y: cuff.y)
        ctx.rotate(by: angle)
        let length = hypot(shoulder.x - cuff.x, shoulder.y - cuff.y)
        let jacketLight = UIColor(red: 0.20, green: 0.24, blue: 0.30, alpha: 1.0)
        let jacketMid = UIColor(red: 0.115, green: 0.14, blue: 0.185, alpha: 1.0)
        let jacketDark = UIColor(red: 0.055, green: 0.065, blue: 0.09, alpha: 1.0)
        let sleeve = polygon([
            CGPoint(x: 0, y: -cuffWidth * 0.5),
            CGPoint(x: length, y: -shoulderWidth * 0.5),
            CGPoint(x: length, y: shoulderWidth * 0.5),
            CGPoint(x: 0, y: cuffWidth * 0.5)
        ])
        fillGradient(
            ctx, path: sleeve, colors: [jacketLight, jacketMid, jacketDark],
            start: CGPoint(x: 0, y: -cuffWidth * 0.5), end: CGPoint(x: 0, y: cuffWidth * 0.5)
        )
        // Shoulder seam and fold shadows.
        let foldA = CGMutablePath()
        foldA.move(to: CGPoint(x: length * 0.30, y: -cuffWidth * 0.36))
        foldA.addQuadCurve(to: CGPoint(x: length * 0.34, y: cuffWidth * 0.34), control: CGPoint(x: length * 0.40, y: 0))
        stroke(ctx, path: foldA, color: UIColor(white: 0.02, alpha: 0.40), width: 3.0)
        let foldB = CGMutablePath()
        foldB.move(to: CGPoint(x: length * 0.64, y: -shoulderWidth * 0.34))
        foldB.addQuadCurve(to: CGPoint(x: length * 0.58, y: shoulderWidth * 0.30), control: CGPoint(x: length * 0.70, y: 0))
        stroke(ctx, path: foldB, color: UIColor(white: 0.02, alpha: 0.30), width: 2.5)
        let highlight = CGMutablePath()
        highlight.move(to: CGPoint(x: 4, y: -cuffWidth * 0.38))
        highlight.addLine(to: CGPoint(x: length * 0.72, y: -shoulderWidth * 0.32))
        stroke(ctx, path: highlight, color: UIColor(white: 0.75, alpha: 0.16), width: 2.0)
        // Ribbed cuff band.
        let cuff = rrect(-6, -cuffWidth * 0.52, 22, cuffWidth * 1.04, 6)
        fillGradient(ctx, path: cuff, colors: [jacketDark, UIColor(red: 0.09, green: 0.10, blue: 0.12, alpha: 1.0)], start: CGPoint(x: 0, y: -cuffWidth * 0.5), end: CGPoint(x: 0, y: cuffWidth * 0.5))
        for i in 0..<5 {
            let y = -cuffWidth * 0.40 + CGFloat(i) * cuffWidth * 0.20
            stroke(ctx, path: polygon([CGPoint(x: -4, y: y), CGPoint(x: 14, y: y)]), color: UIColor(white: 0.02, alpha: 0.5), width: 1.3)
        }
        ctx.restoreGState()
    }

    // MARK: - Pistol

    private func drawPistol(ctx: CGContext, aim: CGFloat, recoil: CGFloat, reload: CGFloat) {
        let reloadCurve = sin(reload * .pi)
        // Right sleeve leaves the frame at the bottom right.
        drawSleeve(ctx, cuff: CGPoint(x: 34, y: 62), shoulder: CGPoint(x: 235, y: 240), cuffWidth: 70, shoulderWidth: 102, angle: 0.72)

        ctx.saveGState()
        ctx.rotate(by: -0.16 * (1.0 - aim * 0.65) - 0.42 * reloadCurve + 0.05 * recoil)
        ctx.translateBy(x: 0, y: 12.0 * reloadCurve)

        let steelTop = UIColor(red: 0.42, green: 0.45, blue: 0.48, alpha: 1.0)
        let steelMid = UIColor(red: 0.20, green: 0.22, blue: 0.24, alpha: 1.0)
        let steelDark = UIColor(red: 0.075, green: 0.08, blue: 0.09, alpha: 1.0)
        let polymer = UIColor(red: 0.085, green: 0.085, blue: 0.09, alpha: 1.0)
        let accent = UIColor(red: 0.56, green: 0.58, blue: 0.60, alpha: 0.9)

        // Frame.
        let frame = polygon([
            CGPoint(x: -118, y: -58), CGPoint(x: 22, y: -58), CGPoint(x: 28, y: -22),
            CGPoint(x: 2, y: -16), CGPoint(x: -22, y: -26), CGPoint(x: -118, y: -26)
        ])
        fillGradient(ctx, path: frame, colors: [steelMid, steelDark], start: CGPoint(x: 0, y: -58), end: CGPoint(x: 0, y: -16))
        stroke(ctx, path: frame, color: UIColor(white: 0.015, alpha: 0.9), width: 1.6)

        // Slide with chamfer highlight.
        let slide = rrect(-142, -96, 164, 38, 6)
        fillGradient(ctx, path: slide, colors: [steelTop, steelMid, steelDark], start: CGPoint(x: 0, y: -96), end: CGPoint(x: 0, y: -58))
        stroke(ctx, path: slide, color: UIColor(white: 0.02, alpha: 0.95), width: 1.8)
        // Serrations at the rear.
        for i in 0..<7 {
            let x = -8.0 + CGFloat(i) * 5.0
            stroke(ctx, path: polygon([CGPoint(x: x, y: -90), CGPoint(x: x - 2, y: -66)]), color: UIColor(white: 0.02, alpha: 0.55), width: 1.6)
        }
        // Muzzle and bore.
        let barrel = rrect(-152, -86, 18, 20, 4)
        fill(ctx, path: barrel, color: steelDark)
        fill(ctx, path: ellipse(-145, -76, 4.0, 5.5), color: UIColor(white: 0.01, alpha: 1.0))
        // Sights.
        fill(ctx, path: rrect(-137, -102, 12, 8, 2), color: steelDark)
        fill(ctx, path: rrect(4, -103, 14, 9, 2), color: steelDark)
        fill(ctx, path: rrect(-133, -101, 4, 3, 1), color: accent)
        // Ejection port and slide release.
        fill(ctx, path: rrect(-62, -90, 30, 13, 3), color: UIColor(red: 0.03, green: 0.032, blue: 0.035, alpha: 1.0))
        stroke(ctx, path: rrect(-18, -56, 24, 8, 3), color: steelDark, width: 2.0)
        // Accessory rail under the barrel.
        for i in 0..<3 {
            fill(ctx, path: rrect(-108 + CGFloat(i) * 20, -30, 14, 6, 2), color: polymer)
        }
        // Trigger guard and trigger.
        let triggerGuard = ellipse(-46, -12, 23, 19)
        stroke(ctx, path: triggerGuard, color: polymer, width: 6.0)
        let trigger = CGMutablePath()
        trigger.move(to: CGPoint(x: -46, y: -26))
        trigger.addQuadCurve(to: CGPoint(x: -42, y: -4), control: CGPoint(x: -35, y: -14))
        stroke(ctx, path: trigger, color: steelMid, width: 4.0)

        // Grip with checkering.
        let grip = polygon([
            CGPoint(x: -20, y: -34), CGPoint(x: 26, y: -44), CGPoint(x: 44, y: 54),
            CGPoint(x: 8, y: 68), CGPoint(x: -14, y: 58)
        ])
        fillGradient(ctx, path: grip, colors: [polymer, steelDark], start: CGPoint(x: -10, y: -30), end: CGPoint(x: 40, y: 60))
        stroke(ctx, path: grip, color: UIColor(white: 0.01, alpha: 0.95), width: 2.0)
        for row in 0..<5 {
            let y = -18.0 + CGFloat(row) * 15.0
            for col in 0..<3 {
                let x = -6.0 + CGFloat(col) * 11.0 + CGFloat(row) * 2.0
                stroke(ctx, path: polygon([CGPoint(x: x, y: y), CGPoint(x: x + 5, y: y + 4)]), color: UIColor(white: 0.28, alpha: 0.55), width: 1.4)
            }
        }
        // Magazine base plate drops slightly during reload.
        let magDrop = reloadCurve * 22.0
        fill(ctx, path: rrect(4, 62 + magDrop, 36, 9, 3), color: steelDark)

        // Left support hand cradles the grip when aiming or reloading.
        if aim > 0.15 || reloadCurve > 0.05 {
            let supportX: CGFloat = reloadCurve > 0.05 ? -56.0 : -44.0
            drawSleeve(ctx, cuff: CGPoint(x: supportX - 22, y: 44), shoulder: CGPoint(x: -20, y: 250), cuffWidth: 58, shoulderWidth: 86, angle: 0.36)
            drawGlove(ctx, center: CGPoint(x: supportX, y: 16), angle: -0.55, scale: 0.78)
        }
        // Right hand wraps the grip.
        drawGlove(ctx, center: CGPoint(x: 22, y: 8), angle: 0.20, scale: 1.0)
        ctx.restoreGState()
    }

    // MARK: - Shotgun

    private func drawShotgun(ctx: CGContext, aim: CGFloat, recoil: CGFloat, reload: CGFloat) {
        let reloadCurve = sin(reload * .pi)
        let pumpBack = reloadCurve * 54.0
        // Right sleeve and stock hand.
        drawSleeve(ctx, cuff: CGPoint(x: 46, y: 74), shoulder: CGPoint(x: 260, y: 255), cuffWidth: 74, shoulderWidth: 108, angle: 0.70)

        ctx.saveGState()
        ctx.rotate(by: -0.10 * (1.0 - aim * 0.60) - 0.26 * reloadCurve + 0.08 * recoil)
        ctx.translateBy(x: 10.0 * reloadCurve, y: 16.0 * reloadCurve)

        let woodLight = UIColor(red: 0.48, green: 0.29, blue: 0.15, alpha: 1.0)
        let woodMid = UIColor(red: 0.30, green: 0.17, blue: 0.085, alpha: 1.0)
        let woodDark = UIColor(red: 0.15, green: 0.08, blue: 0.04, alpha: 1.0)
        let steelTop = UIColor(red: 0.36, green: 0.39, blue: 0.42, alpha: 1.0)
        let steelMid = UIColor(red: 0.16, green: 0.18, blue: 0.20, alpha: 1.0)
        let steelDark = UIColor(red: 0.06, green: 0.065, blue: 0.075, alpha: 1.0)

        // Wooden stock from receiver to shoulder.
        let stock = polygon([
            CGPoint(x: 24, y: -72), CGPoint(x: 94, y: -38), CGPoint(x: 162, y: 30),
            CGPoint(x: 142, y: 76), CGPoint(x: 72, y: 26), CGPoint(x: 14, y: -12)
        ])
        fillGradient(ctx, path: stock, colors: [woodLight, woodMid, woodDark], start: CGPoint(x: 20, y: -60), end: CGPoint(x: 120, y: 70))
        stroke(ctx, path: stock, color: UIColor(white: 0.02, alpha: 0.9), width: 2.2)
        // Wood grain lines.
        for i in 0..<4 {
            let grain = CGMutablePath()
            let y0 = -42.0 + CGFloat(i) * 16.0
            grain.move(to: CGPoint(x: 38, y: y0))
            grain.addQuadCurve(to: CGPoint(x: 132, y: y0 + 44), control: CGPoint(x: 86, y: y0 + 12))
            stroke(ctx, path: grain, color: UIColor(red: 0.12, green: 0.065, blue: 0.03, alpha: 0.45), width: 1.6)
        }

        // Receiver, trigger guard and top safety.
        let receiver = rrect(-84, -98, 116, 54, 7)
        fillGradient(ctx, path: receiver, colors: [steelTop, steelMid, steelDark], start: CGPoint(x: 0, y: -98), end: CGPoint(x: 0, y: -44))
        stroke(ctx, path: receiver, color: UIColor(white: 0.015, alpha: 0.95), width: 2.0)
        fill(ctx, path: rrect(-54, -92, 30, 14, 3), color: UIColor(red: 0.028, green: 0.03, blue: 0.034, alpha: 1.0))
        fill(ctx, path: rrect(4, -104, 18, 9, 3), color: steelDark)
        let triggerGuard = ellipse(-24, -24, 27, 21)
        stroke(ctx, path: triggerGuard, color: steelDark, width: 6.5)
        let trigger = CGMutablePath()
        trigger.move(to: CGPoint(x: -24, y: -40))
        trigger.addQuadCurve(to: CGPoint(x: -19, y: -16), control: CGPoint(x: -11, y: -27))
        stroke(ctx, path: trigger, color: steelMid, width: 4.5)

        // Twin barrel tubes with rib, heat shield and bead sight.
        let barrelLen: CGFloat = 214
        let barrelX: CGFloat = -84 - barrelLen
        for (index, y) in [(-100.0 as CGFloat), (-79.0 as CGFloat)].enumerated() {
            let tube = rrect(barrelX, y, barrelLen + 6, 19, 5)
            fillGradient(ctx, path: tube, colors: [steelTop, steelMid, steelDark], start: CGPoint(x: 0, y: y), end: CGPoint(x: 0, y: y + 19))
            stroke(ctx, path: tube, color: UIColor(white: 0.015, alpha: 0.95), width: 1.8)
            fill(ctx, path: ellipse(barrelX + 1, y + 9.5, 3.4, 5.6), color: UIColor(white: 0.008, alpha: 1.0))
            if index == 0 {
                stroke(ctx, path: polygon([CGPoint(x: barrelX + 12, y: y + 3), CGPoint(x: -90, y: y + 3)]), color: UIColor(white: 0.8, alpha: 0.22), width: 1.8)
            }
        }
        fill(ctx, path: rrect(barrelX + 4, -105, barrelLen - 10, 6, 2), color: steelMid)
        fill(ctx, path: rrect(barrelX + 10, -111, 10, 8, 2), color: UIColor(red: 0.86, green: 0.78, blue: 0.42, alpha: 1.0))
        // Ventilated heat shield ribs.
        for i in 0..<7 {
            let x = barrelX + 40.0 + CGFloat(i) * 22.0
            fill(ctx, path: rrect(x, -94, 12, 4, 2), color: steelDark)
        }

        // Wooden pump fore-end around the magazine tube.
        let pumpX = -218.0 + pumpBack
        let pump = rrect(pumpX, -78, 86, 36, 10)
        fillGradient(ctx, path: pump, colors: [woodLight, woodMid, woodDark], start: CGPoint(x: 0, y: -78), end: CGPoint(x: 0, y: -42))
        stroke(ctx, path: pump, color: UIColor(white: 0.02, alpha: 0.9), width: 2.0)
        for i in 0..<7 {
            let x = pumpX + 9.0 + CGFloat(i) * 11.0
            stroke(ctx, path: polygon([CGPoint(x: x, y: -73), CGPoint(x: x, y: -47)]), color: UIColor(white: 0.02, alpha: 0.45), width: 2.2)
        }

        // Right hand on the stock wrist.
        drawSleeve(ctx, cuff: CGPoint(x: 20, y: 46), shoulder: CGPoint(x: 220, y: 250), cuffWidth: 62, shoulderWidth: 92, angle: 0.94)
        drawGlove(ctx, center: CGPoint(x: 26, y: 4), angle: 0.34, scale: 0.92)
        // Left arm reaches across to pump the fore-end.
        drawSleeve(ctx, cuff: CGPoint(x: pumpX + 46, y: 34), shoulder: CGPoint(x: -36, y: 280), cuffWidth: 64, shoulderWidth: 96, angle: 0.58)
        drawGlove(ctx, center: CGPoint(x: pumpX + 46, y: 6), angle: -0.62, scale: 0.86)
        ctx.restoreGState()
    }
}
