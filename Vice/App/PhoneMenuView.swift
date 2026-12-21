import UIKit
import simd

// M7 liquid-glass phone menu. Opens from the PHONE button, pauses the game
// behind it and switches between Map, Missions, Money, Outfits, Graphics and
// Settings tabs. All data comes from the renderer's on-device snapshot.

final class PhoneMapView: UIView {
    private var stats: WorldStats?

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .clear
        isOpaque = false
        contentMode = .redraw
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(_ stats: WorldStats) {
        self.stats = stats
        setNeedsDisplay()
    }

    private func shopColor(_ kind: ShopKind) -> UIColor {
        switch kind {
        case .clothing: return M7Style.coral
        case .convenience: return M7Style.cyan
        case .garage: return M7Style.gold
        case .hardware: return UIColor(red: 1.0, green: 0.56, blue: 0.22, alpha: 1.0)
        }
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext(), let s = stats else { return }
        let boundsRect = bounds.insetBy(dx: 0.5, dy: 0.5)
        let panelPath = UIBezierPath(roundedRect: boundsRect, cornerRadius: 18)
        ctx.saveGState()
        panelPath.addClip()
        UIColor(red: 0.035, green: 0.070, blue: 0.125, alpha: 0.94).setFill()
        panelPath.fill()

        let mapSize = max(120.0, min(bounds.height - 14.0, bounds.width * 0.50))
        let mapRect = CGRect(x: 8.0, y: (bounds.height - mapSize) * 0.5, width: mapSize, height: mapSize)

        func mapPoint(_ wx: Float, _ wz: Float) -> CGPoint {
            let n = MinimapMath.normalized(x: wx, z: wz)
            return CGPoint(
                x: mapRect.minX + CGFloat(n.x) * mapRect.width,
                y: mapRect.minY + CGFloat(n.y) * mapRect.height
            )
        }

        // Land base.
        ctx.setFillColor(UIColor(red: 0.060, green: 0.105, blue: 0.165, alpha: 1.0).cgColor)
        ctx.fill(mapRect)
        // M21 Marisol minimap art under the live roads and markers.
        if let mapArt = M21UIAssets.image("M21MinimapCity") {
            mapArt.draw(in: mapRect, blendMode: .normal, alpha: 0.58)
        }

        // Ocean, sand and promenade bands along the south edge.
        let yOcean = mapPoint(0.0, CityPlan.shoreMinZ).y
        let ySand = mapPoint(0.0, CityPlan.promenadeSouthZ).y
        let yProm = mapPoint(0.0, CityPlan.promenadeNorthZ).y
        ctx.setFillColor(UIColor(red: 0.045, green: 0.22, blue: 0.38, alpha: 1.0).cgColor)
        ctx.fill(CGRect(x: mapRect.minX, y: yOcean, width: mapRect.width, height: mapRect.maxY - yOcean))
        ctx.setFillColor(UIColor(red: 0.44, green: 0.36, blue: 0.22, alpha: 1.0).cgColor)
        ctx.fill(CGRect(x: mapRect.minX, y: ySand, width: mapRect.width, height: max(yOcean - ySand, 1.5)))
        ctx.setFillColor(UIColor(red: 0.32, green: 0.36, blue: 0.38, alpha: 1.0).cgColor)
        ctx.fill(CGRect(x: mapRect.minX, y: yProm, width: mapRect.width, height: max(ySand - yProm, 2.0)))

        // Road grid: horizontal lines span the city; vertical lines stop at
        // the coastal road.
        let roadWidth = max(1.6, mapSize * 0.012)
        let roadColor = UIColor(red: 0.25, green: 0.32, blue: 0.43, alpha: 1.0)
        ctx.setStrokeColor(roadColor.cgColor)
        ctx.setLineWidth(roadWidth)
        let coastY = mapPoint(0.0, -450.0).y
        for line in CarWorld.roadGridLines {
            let left = mapPoint(-600.0, line)
            let right = mapPoint(600.0, line)
            ctx.move(to: left)
            ctx.addLine(to: right)
        }
        for line in CarWorld.roadGridLines {
            let top = mapPoint(line, 600.0)
            let bottom = mapPoint(line, -450.0)
            ctx.move(to: top)
            ctx.addLine(to: bottom)
        }
        ctx.strokePath()

        // Coast road highlight.
        ctx.setStrokeColor(UIColor(red: 0.42, green: 0.56, blue: 0.74, alpha: 1.0).cgColor)
        ctx.setLineWidth(roadWidth + 1.2)
        ctx.move(to: CGPoint(x: mapRect.minX, y: coastY))
        ctx.addLine(to: CGPoint(x: mapRect.maxX, y: coastY))
        ctx.strokePath()

        // Ocean label.
        let oceanAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 7, weight: .heavy),
            .foregroundColor: UIColor(red: 0.55, green: 0.82, blue: 0.98, alpha: 0.85),
            .kern: 1.2
        ]
        ("PACIFIC" as NSString).draw(at: CGPoint(x: mapRect.minX + 5, y: mapRect.maxY - 11), withAttributes: oceanAttrs)

        // Shops on the promenade.
        for shop in ShopCatalog.all {
            let p = mapPoint(shop.center.x, shop.center.z)
            let color = shopColor(shop.kind)
            let dot = UIBezierPath(ovalIn: CGRect(x: p.x - 4.0, y: p.y - 4.0, width: 8.0, height: 8.0))
            color.setFill()
            dot.fill()
            UIColor(white: 1.0, alpha: 0.85).setStroke()
            dot.lineWidth = 1.0
            dot.stroke()
        }

        // M12 places: owned property, locked property, street events and the
        // room the player is standing in. Shop and mission dots are already
        // drawn above from the same door and marker data.
        for marker in s.m12MapMarkers {
            let p = mapPoint(marker.position.x, marker.position.y)
            switch marker.kind {
            case .shop, .mission:
                continue
            case .safehouse:
                let color = marker.owned ? M7Style.mint : M7Style.gold
                let path = UIBezierPath()
                path.move(to: CGPoint(x: p.x, y: p.y - 6.0))
                path.addLine(to: CGPoint(x: p.x + 6.0, y: p.y))
                path.addLine(to: CGPoint(x: p.x, y: p.y + 6.0))
                path.addLine(to: CGPoint(x: p.x - 6.0, y: p.y))
                path.close()
                if marker.locked {
                    color.setStroke()
                    path.lineWidth = 1.8
                    path.stroke()
                } else {
                    color.setFill()
                    path.fill()
                    UIColor(white: 1.0, alpha: 0.85).setStroke()
                    path.lineWidth = 1.0
                    path.stroke()
                }
            case .garageSlot:
                let color = marker.owned ? M7Style.mint : M7Style.gold
                let box = UIBezierPath(roundedRect: CGRect(x: p.x - 5.5, y: p.y - 5.5, width: 11, height: 11), cornerRadius: 2.5)
                if marker.locked {
                    color.setStroke()
                    box.lineWidth = 1.6
                    box.stroke()
                } else {
                    color.setFill()
                    box.fill()
                }
            case .streetEvent:
                let dot = UIBezierPath(ovalIn: CGRect(x: p.x - 5.0, y: p.y - 5.0, width: 10, height: 10))
                M7Style.coral.withAlphaComponent(0.95).setFill()
                dot.fill()
                UIColor(white: 1.0, alpha: 0.9).setStroke()
                dot.lineWidth = 1.0
                dot.stroke()
            case .interior:
                let ring = UIBezierPath(ovalIn: CGRect(x: p.x - 8.5, y: p.y - 8.5, width: 17, height: 17))
                M7Style.cyan.setStroke()
                ring.lineWidth = 2.0
                ring.stroke()
            }
        }

        // Mission markers: first is the active target (gold), the rest are
        // future checkpoints (cyan).
        for (index, marker) in s.missionMapMarkers.enumerated() {
            let p = mapPoint(marker.position.x, marker.position.y)
            let color = index == 0 ? M7Style.gold : M7Style.cyan
            let ring = UIBezierPath(ovalIn: CGRect(x: p.x - 7.5, y: p.y - 7.5, width: 15.0, height: 15.0))
            color.withAlphaComponent(0.95).setStroke()
            ring.lineWidth = 2.0
            ring.stroke()
            let dot = UIBezierPath(ovalIn: CGRect(x: p.x - 2.6, y: p.y - 2.6, width: 5.2, height: 5.2))
            color.setFill()
            dot.fill()
        }

        // Rival car during the street race.
        if s.missionRivalActive {
            let p = mapPoint(s.missionRivalPosition.x, s.missionRivalPosition.y)
            let dot = UIBezierPath(ovalIn: CGRect(x: p.x - 3.6, y: p.y - 3.6, width: 7.2, height: 7.2))
            M7Style.violet.setFill()
            dot.fill()
            UIColor(white: 1.0, alpha: 0.85).setStroke()
            dot.lineWidth = 1.0
            dot.stroke()
        }

        // Traffic and parked cars.
        for marker in s.carMarkers where !marker.isDriven {
            let p = mapPoint(marker.position.x, marker.position.y)
            let radius: CGFloat = marker.isTraffic ? 1.4 : 2.1
            let alpha: CGFloat = marker.isTraffic ? 0.28 : 0.62
            let dot = UIBezierPath(ovalIn: CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2.0, height: radius * 2.0))
            UIColor(white: 1.0, alpha: alpha).setFill()
            dot.fill()
        }

        func drawArrow(at point: CGPoint, direction: SIMD2<Float>, size: CGFloat, fill: UIColor, strokeAlpha: CGFloat = 0.85) {
            var dir = CGPoint(x: CGFloat(direction.x), y: CGFloat(direction.y))
            let length = sqrt(dir.x * dir.x + dir.y * dir.y)
            if length < 0.01 {
                dir = CGPoint(x: 0.0, y: -1.0)
            } else {
                dir = CGPoint(x: dir.x / length, y: dir.y / length)
            }
            let perp = CGPoint(x: -dir.y, y: dir.x)
            let tip = CGPoint(x: point.x + dir.x * size, y: point.y + dir.y * size)
            let back = CGPoint(x: point.x - dir.x * size * 0.62, y: point.y - dir.y * size * 0.62)
            let left = CGPoint(x: back.x + perp.x * size * 0.62, y: back.y + perp.y * size * 0.62)
            let right = CGPoint(x: back.x - perp.x * size * 0.62, y: back.y - perp.y * size * 0.62)
            let path = UIBezierPath()
            path.move(to: tip)
            path.addLine(to: left)
            path.addLine(to: right)
            path.close()
            fill.setFill()
            path.fill()
            UIColor(white: 0.0, alpha: strokeAlpha).setStroke()
            path.lineWidth = 1.0
            path.stroke()
        }

        // Your last driven car (gold) and the player (cyan).
        if let carPosition = s.yourCarPosition {
            let p = mapPoint(carPosition.x, carPosition.y)
            drawArrow(
                at: p,
                direction: MinimapMath.arrowDirection(yaw: s.yourCarYaw),
                size: s.inCar ? 8.2 : 6.2,
                fill: M7Style.gold
            )
        }
        let playerPoint = mapPoint(s.playerX, s.playerZ)
        drawArrow(
            at: playerPoint,
            direction: MinimapMath.arrowDirection(yaw: s.playerYaw),
            size: s.inCar ? 6.0 : 7.4,
            fill: M7Style.cyan
        )

        // Map frame.
        UIColor(white: 1.0, alpha: 0.20).setStroke()
        let framePath = UIBezierPath(rect: mapRect)
        framePath.lineWidth = 1.0
        framePath.stroke()

        // Legend.
        let legendX = mapRect.maxX + 16.0
        let legendW = bounds.maxX - legendX - 10.0
        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 12, weight: .heavy),
            .foregroundColor: UIColor.white,
            .kern: 1.4
        ]
        ("MARISOL ISLAND" as NSString).draw(at: CGPoint(x: legendX, y: 8), withAttributes: titleAttrs)
        let subAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.monospacedDigitSystemFont(ofSize: 8, weight: .bold),
            .foregroundColor: M7Style.cyan.withAlphaComponent(0.9),
            .kern: 0.6
        ]
        let subText = "PHONE MAP · PAUSED"
        let subWidth = (subText as NSString).size(withAttributes: subAttrs).width
        (subText as NSString).draw(at: CGPoint(x: bounds.maxX - 10.0 - subWidth, y: 11), withAttributes: subAttrs)
        ctx.setStrokeColor(UIColor.white.withAlphaComponent(0.14).cgColor)
        ctx.setLineWidth(1.0)
        ctx.move(to: CGPoint(x: legendX, y: 28))
        ctx.addLine(to: CGPoint(x: bounds.maxX - 10.0, y: 28))
        ctx.strokePath()

        let leftColumnW = legendW * 0.50
        let rightX = legendX + legendW * 0.54
        let rightColumnW = bounds.maxX - rightX - 10.0

        let rowAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 9, weight: .semibold),
            .foregroundColor: UIColor.white.withAlphaComponent(0.86)
        ]
        let iconX = legendX + 7.0
        var rowY: CGFloat = 35.0
        // YOU
        drawArrow(at: CGPoint(x: iconX, y: rowY + 6), direction: SIMD2<Float>(0.0, -1.0), size: 5.2, fill: M7Style.cyan)
        ("YOU" as NSString).draw(at: CGPoint(x: legendX + 20.0, y: rowY), withAttributes: rowAttrs)
        rowY += 16.0
        // YOUR CAR
        drawArrow(at: CGPoint(x: iconX, y: rowY + 6), direction: SIMD2<Float>(0.0, -1.0), size: 5.2, fill: M7Style.gold)
        ("YOUR CAR" as NSString).draw(at: CGPoint(x: legendX + 20.0, y: rowY), withAttributes: rowAttrs)
        rowY += 16.0
        // Mission target
        let targetIcon = UIBezierPath(ovalIn: CGRect(x: iconX - 4.5, y: rowY + 1.5, width: 9, height: 9))
        M7Style.gold.setStroke()
        targetIcon.lineWidth = 1.8
        targetIcon.stroke()
        ("MISSION TARGET" as NSString).draw(at: CGPoint(x: legendX + 20.0, y: rowY), withAttributes: rowAttrs)
        rowY += 16.0
        // Checkpoint / marker
        let cpIcon = UIBezierPath(ovalIn: CGRect(x: iconX - 4.5, y: rowY + 1.5, width: 9, height: 9))
        M7Style.cyan.setStroke()
        cpIcon.lineWidth = 1.8
        cpIcon.stroke()
        ("NEXT CHECKPOINT" as NSString).draw(at: CGPoint(x: legendX + 20.0, y: rowY), withAttributes: rowAttrs)
        rowY += 20.0

        // Active job block.
        let jobTitleAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 10, weight: .heavy),
            .foregroundColor: M7Style.gold
        ]
        let jobBodyAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 9, weight: .medium),
            .foregroundColor: UIColor.white.withAlphaComponent(0.82)
        ]
        if let kind = s.missionActiveKind {
            (kind.title as NSString).draw(at: CGPoint(x: legendX, y: rowY), withAttributes: jobTitleAttrs)
            rowY += 14.0
            (s.missionObjective as NSString).draw(
                in: CGRect(x: legendX, y: rowY, width: leftColumnW - 4.0, height: 28.0),
                withAttributes: jobBodyAttrs
            )
        } else {
            ("NO ACTIVE MISSION" as NSString).draw(at: CGPoint(x: legendX, y: rowY), withAttributes: jobTitleAttrs)
            rowY += 14.0
            ("Open Missions to start a job. Rewards pay in cash." as NSString).draw(
                in: CGRect(x: legendX, y: rowY, width: leftColumnW - 4.0, height: 28.0),
                withAttributes: jobBodyAttrs
            )
        }

        // Coordinates along the bottom of the left column.
        let coordAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.monospacedDigitSystemFont(ofSize: 8, weight: .semibold),
            .foregroundColor: UIColor.white.withAlphaComponent(0.55)
        ]
        let coordText = String(format: "X %d  Z %d · CASH %@", Int(s.playerX.rounded()), Int(s.playerZ.rounded()), HUDMoney.text(s.cash))
        (coordText as NSString).draw(at: CGPoint(x: legendX, y: bounds.maxY - 20.0), withAttributes: coordAttrs)

        // Right column: shops and tips.
        let captionAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 8, weight: .heavy),
            .foregroundColor: UIColor.white.withAlphaComponent(0.52),
            .kern: 1.0
        ]
        ("SHOPS · ON FOOT · USE BUTTON" as NSString).draw(at: CGPoint(x: rightX, y: 35), withAttributes: captionAttrs)
        var shopY: CGFloat = 49.0
        for shop in ShopCatalog.all {
            let dot = UIBezierPath(ovalIn: CGRect(x: rightX, y: shopY + 3.0, width: 7.0, height: 7.0))
            shopColor(shop.kind).setFill()
            dot.fill()
            let nameAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 9, weight: .bold),
                .foregroundColor: UIColor.white.withAlphaComponent(0.90)
            ]
            (shop.name as NSString).draw(at: CGPoint(x: rightX + 12.0, y: shopY), withAttributes: nameAttrs)
            shopY += 16.0
        }
        ("PLACES · PROPERTY · EVENTS" as NSString).draw(at: CGPoint(x: rightX, y: shopY + 4.0), withAttributes: captionAttrs)
        var placeY = shopY + 17.0
        let placeAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 8.5, weight: .semibold),
            .foregroundColor: UIColor.white.withAlphaComponent(0.86)
        ]
        func drawPlaceRow(_ text: String, color: UIColor, hollow: Bool) {
            let dot = UIBezierPath(ovalIn: CGRect(x: rightX, y: placeY + 2.5, width: 7.0, height: 7.0))
            if hollow {
                color.setStroke()
                dot.lineWidth = 1.2
                dot.stroke()
            } else {
                color.setFill()
                dot.fill()
            }
            // M18: constrain the row and truncate the tail so long labels
            // never spill past the right card edge on small phones.
            let paragraph = NSMutableParagraphStyle()
            paragraph.lineBreakMode = .byTruncatingTail
            var rowAttrs = placeAttrs
            rowAttrs[.paragraphStyle] = paragraph
            (text as NSString).draw(
                in: CGRect(x: rightX + 12.0, y: placeY, width: max(rightColumnW - 12.0, 40.0), height: 13.0),
                withAttributes: rowAttrs
            )
            placeY += 14.0
        }
        if let safehouse = s.m12MapMarkers.first(where: { $0.kind == .safehouse }) {
            drawPlaceRow(M18ReviewRules.phoneLegendSafehouse(owned: safehouse.owned), color: safehouse.owned ? M7Style.mint : M7Style.gold, hollow: safehouse.locked)
        }
        if let slot = s.m12MapMarkers.first(where: { $0.kind == .garageSlot }) {
            drawPlaceRow(M18ReviewRules.phoneLegendGarage(owned: slot.owned, storedCars: s.storedCars.count), color: slot.owned ? M7Style.mint : M7Style.gold, hollow: slot.locked)
        }
        let walkIns = s.m12MapMarkers.filter { $0.kind == .shop }.map { $0.title }.joined(separator: " · ")
        if !walkIns.isEmpty {
            let walkAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 8.0, weight: .medium),
                .foregroundColor: UIColor.white.withAlphaComponent(0.68)
            ]
            (("WALK-IN DOORS · " + walkIns) as NSString).draw(
                in: CGRect(x: rightX, y: placeY, width: rightColumnW, height: 24.0),
                withAttributes: walkAttrs
            )
            placeY += 24.0
        }
        let eventMarkers = s.m12MapMarkers.filter { $0.kind == .streetEvent }
        for marker in eventMarkers.prefix(2) {
            drawPlaceRow("EVENT · \(marker.title)", color: M7Style.coral, hollow: false)
        }
        if let inside = s.m12MapMarkers.first(where: { $0.kind == .interior }) {
            drawPlaceRow(inside.title, color: M7Style.cyan, hollow: true)
        }
        // M18: one bottom note only. The rival notice replaces the tip so the
        // two never draw on top of each other when a race is live.
        let noteParagraph = NSMutableParagraphStyle()
        noteParagraph.lineBreakMode = .byWordWrapping
        var noteAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 8.0, weight: .medium),
            .foregroundColor: UIColor.white.withAlphaComponent(0.60),
            .paragraphStyle: noteParagraph
        ]
        if s.missionRivalActive {
            noteAttrs[.font] = UIFont.systemFont(ofSize: 8.5, weight: .heavy)
            noteAttrs[.foregroundColor] = M7Style.violet
        }
        let noteText = M18ReviewRules.phoneMapBottomNote(rivalActive: s.missionRivalActive)
        (noteText as NSString).draw(
            in: CGRect(x: rightX, y: bounds.maxY - 34.0, width: rightColumnW, height: 28.0),
            withAttributes: noteAttrs
        )

        ctx.restoreGState()
        UIColor(white: 1.0, alpha: 0.16).setStroke()
        panelPath.lineWidth = 1.0
        panelPath.stroke()
    }
}

private final class MissionCardView: UIView {
    let kind: MissionKind
    var onAction: (() -> Void)?
    private let accent: UIColor
    private let statusLabel = M7Style.label("", size: 8.5, weight: .semibold, color: M7Style.gold)
    private let actionButton: UIButton
    private(set) var isActiveMission = false

    init(kind: MissionKind) {
        self.kind = kind
        self.accent = M7Style.color(for: kind.accent)
        self.actionButton = M7Style.button("START", accent: M7Style.color(for: kind.accent), height: 24, filled: true)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = UIColor.white.withAlphaComponent(0.055)
        layer.cornerRadius = 14
        layer.cornerCurve = .continuous
        layer.borderWidth = 0.5
        layer.borderColor = UIColor.white.withAlphaComponent(0.13).cgColor

        let titleLabel = M7Style.label(kind.title, size: 11.5, weight: .heavy, color: .white)
        let rewardLabel = M7Style.label(shortReward, size: 9.5, weight: .heavy, color: accent, mono: true, alignment: .right)
        rewardLabel.setContentHuggingPriority(.required, for: .horizontal)
        rewardLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        let header = UIStackView(arrangedSubviews: [titleLabel, rewardLabel])
        header.axis = .horizontal
        header.alignment = .firstBaseline
        header.spacing = 6

        let briefLabel = M7Style.label(kind.brief, size: 8.0, weight: .medium, color: M7Style.secondaryText, lines: 1)
        briefLabel.adjustsFontSizeToFitWidth = true
        briefLabel.minimumScaleFactor = 0.72
        briefLabel.setContentCompressionResistancePriority(.defaultLow, for: .vertical)

        let stack = UIStackView(arrangedSubviews: [header, briefLabel, statusLabel, actionButton])
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 2
        addSubview(stack)
        viceActivateConstraints([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6)
        ])
        actionButton.addAction(UIAction { [weak self] _ in
            self?.onAction?()
        }, for: .touchUpInside)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private var shortReward: String {
        switch kind {
        case .delivery: return "$240"
        case .taxi: return "$0.35/m"
        case .streetRace: return "$400"
        case .storeRobbery: return "$150"
        case .courier: return "$560"
        case .bounty: return "$350"
        }
    }

    func update(stats: WorldStats) {
        let active = stats.missionActiveKind == kind
        isActiveMission = active
        let busy = stats.missionActiveKind != nil && !active
        actionButton.setTitle(active ? "ABORT" : (busy ? "BUSY" : "START"), for: .normal)
        actionButton.isEnabled = active || !busy
        actionButton.alpha = actionButton.isEnabled ? 1.0 : 0.42
        let buttonAccent = active ? M7Style.coral : accent
        actionButton.backgroundColor = buttonAccent.withAlphaComponent(0.90)
        actionButton.layer.borderColor = buttonAccent.withAlphaComponent(0.65).cgColor
        if active {
            statusLabel.text = "\(stats.missionObjective) · \(M7Style.timeText(stats.missionTimeRemaining))"
            statusLabel.textColor = accent
        } else {
            statusLabel.text = kind.rewardSummary
            statusLabel.textColor = busy ? M7Style.secondaryText : accent.withAlphaComponent(0.88)
        }
    }
}

final class PhoneMissionsTabView: UIView {
    var onStartMission: ((MissionKind) -> Void)?
    var onAbortMission: (() -> Void)?
    private var cards: [MissionCardView] = []

    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .clear
        for kind in MissionKind.allCases {
            let card = MissionCardView(kind: kind)
            card.onAction = { [weak self] in
                guard let self = self else { return }
                if card.isActiveMission {
                    self.onAbortMission?()
                } else {
                    self.onStartMission?(kind)
                }
            }
            cards.append(card)
        }
        // Two columns, one row per pair of mission kinds (four in M10, six in M12).
        var rows: [UIStackView] = []
        var index = 0
        while index < cards.count {
            let left = cards[index]
            let right = index + 1 < cards.count ? cards[index + 1] : nil
            let row = UIStackView(arrangedSubviews: right.map { [left, $0] } ?? [left])
            row.axis = .horizontal
            row.distribution = .fillEqually
            row.alignment = .fill
            row.spacing = 8
            rows.append(row)
            index += 2
        }
        let grid = UIStackView(arrangedSubviews: rows)
        grid.translatesAutoresizingMaskIntoConstraints = false
        grid.axis = .vertical
        grid.distribution = .fillEqually
        grid.alignment = .fill
        grid.spacing = 6
        addSubview(grid)
        viceActivateConstraints([
            grid.leadingAnchor.constraint(equalTo: leadingAnchor),
            grid.trailingAnchor.constraint(equalTo: trailingAnchor),
            grid.topAnchor.constraint(equalTo: topAnchor),
            grid.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(stats: WorldStats) {
        for card in cards { card.update(stats: stats) }
    }
}

final class PhoneMoneyTabView: UIView {
    var onDeposit: ((Int?) -> String)?
    var onWithdraw: ((Int?) -> String)?
    var onBuySafehouse: (() -> String)?
    var onBuyGarageSlot: (() -> String)?
    var onStashDeposit: (() -> String)?
    var onStashWithdraw: (() -> String)?
    var onMessage: ((String) -> Void)?

    private let cashValue = M7Style.label("$0", size: 29, weight: .heavy, color: M7Style.mint, mono: true)
    private let bankValue = M7Style.label("$0", size: 29, weight: .heavy, color: M7Style.cyan, mono: true)
    private let countersLabel = M7Style.label("", size: 10, weight: .semibold, color: UIColor(white: 1.0, alpha: 0.82))
    private let detailLabel = M7Style.label("", size: 9.5, weight: .medium, color: M7Style.secondaryText)
    private let propertyLabel = M7Style.label("", size: 10, weight: .bold, color: M7Style.gold, lines: 2)
    private let upkeepLabel = M7Style.label("", size: 9.5, weight: .medium, color: UIColor(white: 1.0, alpha: 0.82), lines: 3)
    private let stashLabel = M7Style.label("", size: 9.5, weight: .semibold, color: M7Style.mint, lines: 2)
    private var deposit100: UIButton!
    private var withdraw100: UIButton!
    private var depositAll: UIButton!
    private var withdrawAll: UIButton!
    private var buySafehouse: UIButton!
    private var buyGarageSlot: UIButton!
    private var stashDeposit: UIButton!
    private var stashWithdraw: UIButton!

    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .clear

        func makeBalancePanel(caption: String, note: String, value: UILabel) -> UIView {
            let panel = UIView()
            panel.translatesAutoresizingMaskIntoConstraints = false
            panel.backgroundColor = UIColor.white.withAlphaComponent(0.055)
            panel.layer.cornerRadius = 14
            panel.layer.cornerCurve = .continuous
            panel.layer.borderWidth = 0.5
            panel.layer.borderColor = UIColor.white.withAlphaComponent(0.12).cgColor
            let captionLabel = M7Style.label(caption, size: 8.5, weight: .heavy, color: M7Style.secondaryText)
            let noteLabel = M7Style.label(note, size: 9, weight: .medium, color: M7Style.secondaryText, lines: 2)
            let stack = UIStackView(arrangedSubviews: [captionLabel, value, noteLabel])
            stack.translatesAutoresizingMaskIntoConstraints = false
            stack.axis = .vertical
            stack.alignment = .leading
            stack.spacing = 2
            panel.addSubview(stack)
            viceActivateConstraints([
                stack.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 14),
                stack.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -10),
                stack.topAnchor.constraint(equalTo: panel.topAnchor, constant: 10),
                stack.bottomAnchor.constraint(equalTo: panel.bottomAnchor, constant: -10)
            ])
            return panel
        }

        let cashPanel = makeBalancePanel(
            caption: "CASH ON HAND", note: "Lost when you get busted.", value: cashValue
        )
        let bankPanel = makeBalancePanel(
            caption: "BANK ACCOUNT", note: "Safe from police. Pays after cash.", value: bankValue
        )
        let panelsRow = UIStackView(arrangedSubviews: [cashPanel, bankPanel])
        panelsRow.axis = .horizontal
        panelsRow.distribution = .fillEqually
        panelsRow.alignment = .fill
        panelsRow.spacing = 8

        let leftStack = UIStackView(arrangedSubviews: [
            panelsRow, countersLabel, detailLabel, propertyLabel, upkeepLabel, stashLabel
        ])
        leftStack.axis = .vertical
        leftStack.alignment = .fill
        leftStack.spacing = 5

        deposit100 = M7Style.button("DEPOSIT $100", accent: M7Style.mint, height: 32, filled: true)
        withdraw100 = M7Style.button("WITHDRAW $100", accent: M7Style.cyan, height: 32, filled: true)
        depositAll = M7Style.button("DEPOSIT ALL", accent: M7Style.mint, height: 32)
        withdrawAll = M7Style.button("WITHDRAW ALL", accent: M7Style.cyan, height: 32)
        let row1 = UIStackView(arrangedSubviews: [deposit100, withdraw100])
        let row2 = UIStackView(arrangedSubviews: [depositAll, withdrawAll])
        buySafehouse = M7Style.button("BUY SAFEHOUSE $12K", accent: M7Style.gold, height: 32, filled: true)
        buyGarageSlot = M7Style.button("BUY GARAGE SLOT $6K", accent: M7Style.gold, height: 32, filled: true)
        stashDeposit = M7Style.button("STASH CASH", accent: M7Style.mint, height: 32)
        stashWithdraw = M7Style.button("TAKE STASH", accent: M7Style.cyan, height: 32)
        let row3 = UIStackView(arrangedSubviews: [buySafehouse, buyGarageSlot])
        let row4 = UIStackView(arrangedSubviews: [stashDeposit, stashWithdraw])
        for row in [row1, row2, row3, row4] {
            row.axis = .horizontal
            row.distribution = .fillEqually
            row.alignment = .fill
            row.spacing = 6
        }
        for button in [buySafehouse, buyGarageSlot] {
            button?.titleLabel?.adjustsFontSizeToFitWidth = true
            button?.titleLabel?.minimumScaleFactor = 0.72
        }
        let moneyCaption = M7Style.label("MOVE MONEY · INSTANT · NO FEE", size: 8.5, weight: .heavy, color: M7Style.secondaryText)
        let propertyCaption = M7Style.label("PROPERTY · SAFEHOUSE & GARAGE SLOT", size: 8.5, weight: .heavy, color: M7Style.secondaryText)
        let moneyNote = M7Style.label(
            "Weekly upkeep takes cash first, then bank. Stash money is safe from busted.",
            size: 8.5, weight: .medium, color: M7Style.secondaryText, lines: 2
        )
        let rightStack = UIStackView(arrangedSubviews: [
            moneyCaption, row1, row2, propertyCaption, row3, row4, moneyNote
        ])
        rightStack.axis = .vertical
        rightStack.alignment = .fill
        rightStack.spacing = 6
        rightStack.widthAnchor.constraint(equalToConstant: 300).isActive = true

        let root = UIStackView(arrangedSubviews: [leftStack, rightStack])
        root.translatesAutoresizingMaskIntoConstraints = false
        root.axis = .horizontal
        root.alignment = .top
        root.spacing = 12
        addSubview(root)
        viceActivateConstraints([
            root.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            root.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2),
            root.topAnchor.constraint(equalTo: topAnchor, constant: 2),
            root.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor)
        ])

        deposit100.addAction(UIAction { [weak self] _ in
            guard let self = self else { return }
            self.onMessage?(self.onDeposit?(100) ?? "")
        }, for: .touchUpInside)
        withdraw100.addAction(UIAction { [weak self] _ in
            guard let self = self else { return }
            self.onMessage?(self.onWithdraw?(100) ?? "")
        }, for: .touchUpInside)
        depositAll.addAction(UIAction { [weak self] _ in
            guard let self = self else { return }
            self.onMessage?(self.onDeposit?(nil) ?? "")
        }, for: .touchUpInside)
        withdrawAll.addAction(UIAction { [weak self] _ in
            guard let self = self else { return }
            self.onMessage?(self.onWithdraw?(nil) ?? "")
        }, for: .touchUpInside)
        buySafehouse.addAction(UIAction { [weak self] _ in
            guard let self = self else { return }
            self.onMessage?(self.onBuySafehouse?() ?? "")
        }, for: .touchUpInside)
        buyGarageSlot.addAction(UIAction { [weak self] _ in
            guard let self = self else { return }
            self.onMessage?(self.onBuyGarageSlot?() ?? "")
        }, for: .touchUpInside)
        stashDeposit.addAction(UIAction { [weak self] _ in
            guard let self = self else { return }
            self.onMessage?(self.onStashDeposit?() ?? "")
        }, for: .touchUpInside)
        stashWithdraw.addAction(UIAction { [weak self] _ in
            guard let self = self else { return }
            self.onMessage?(self.onStashWithdraw?() ?? "")
        }, for: .touchUpInside)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(stats: WorldStats) {
        cashValue.text = HUDMoney.text(stats.cash)
        bankValue.text = HUDMoney.text(stats.bank)
        countersLabel.text = "Missions \(stats.completedMissions) done · \(stats.failedMissions) failed · Robberies \(stats.robberies) · Busted \(stats.busts)"
        detailLabel.text = "Lifetime earned \(HUDMoney.text(stats.totalEarned)) · spent \(HUDMoney.text(stats.totalSpent))"
        let safehouseText = stats.ownsSafehouse ? "SAFEHOUSE OWNED" : "SAFEHOUSE $12,000"
        let garageText = stats.ownsGarageSlot ? "GARAGE SLOT OWNED" : "GARAGE SLOT $6,000"
        propertyLabel.text = "\(safehouseText) · \(garageText) · STORED CARS \(stats.storedCars.count)"
        if stats.weeklyUpkeep > 0 {
            var text = "UPKEEP $\(stats.weeklyUpkeep)/WEEK · NEXT DAY \(stats.nextUpkeepDay) · TODAY DAY \(stats.currentGameDay) · PAID \(HUDMoney.text(stats.upkeepPaidTotal))"
            if stats.lastUpkeepDay > 0 || stats.lastUpkeepAmount > 0 || stats.lastUpkeepMissed {
                let tag = stats.lastUpkeepMissed ? "MISSED" : "PAID"
                text += " · LAST \(tag) \(HUDMoney.text(stats.lastUpkeepAmount)) AT \(stats.lastUpkeepClock)"
            }
            upkeepLabel.text = text
            upkeepLabel.textColor = stats.lastUpkeepMissed ? M7Style.coral : UIColor(white: 1.0, alpha: 0.82)
        } else {
            upkeepLabel.text = "NO PROPERTY UPKEEP · BUY THE SAFEHOUSE OR GARAGE SLOT"
            upkeepLabel.textColor = M7Style.secondaryText
        }
        if stats.ownsSafehouse {
            stashLabel.text = "STASH \(HUDMoney.text(stats.safehouseStash)) / \(HUDMoney.text(PropertyCatalog.stashCapacity)) · SAFE FROM BUSTED"
        } else {
            stashLabel.text = "STASH LOCKED · COMES WITH THE SAFEHOUSE"
        }
        deposit100.isEnabled = stats.cash > 0
        depositAll.isEnabled = stats.cash > 0
        withdraw100.isEnabled = stats.bank > 0
        withdrawAll.isEnabled = stats.bank > 0
        buySafehouse.isEnabled = !stats.ownsSafehouse
        buyGarageSlot.isEnabled = !stats.ownsGarageSlot
        stashDeposit.isEnabled = stats.ownsSafehouse && stats.cash > 0 && stats.safehouseStash < PropertyCatalog.stashCapacity
        stashWithdraw.isEnabled = stats.ownsSafehouse && stats.safehouseStash > 0
        for button in [deposit100, withdraw100, depositAll, withdrawAll, buySafehouse, buyGarageSlot, stashDeposit, stashWithdraw] {
            button?.alpha = (button?.isEnabled ?? false) ? 1.0 : 0.4
        }
    }
}

private final class OutfitCardView: UIView {
    var onAction: (() -> Void)?
    let outfitID: String?
    var isOwned: Bool = false
    private let priceLabel = M7Style.label("", size: 9, weight: .heavy, color: M7Style.gold, mono: true)
    private let actionButton: UIButton
    private let swatch = UIView()

    init(outfit: OutfitDefinition?) {
        self.outfitID = outfit?.id
        self.actionButton = M7Style.button("BUY", accent: M7Style.gold, height: 30, filled: true)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = UIColor.white.withAlphaComponent(0.055)
        layer.cornerRadius = 14
        layer.cornerCurve = .continuous
        layer.borderWidth = 0.5
        layer.borderColor = UIColor.white.withAlphaComponent(0.13).cgColor

        swatch.translatesAutoresizingMaskIntoConstraints = false
        swatch.layer.cornerRadius = 16
        swatch.layer.cornerCurve = .continuous
        swatch.layer.borderWidth = 1.0
        swatch.layer.borderColor = UIColor.white.withAlphaComponent(0.40).cgColor
        let swatchColor: UIColor
        if let outfit = outfit {
            swatchColor = M7Style.color(for: outfit.shirt)
        } else {
            swatchColor = UIColor(red: 0.08, green: 0.42, blue: 0.46, alpha: 1.0)
        }
        swatch.backgroundColor = swatchColor
        swatch.widthAnchor.constraint(equalToConstant: 32).isActive = true
        swatch.heightAnchor.constraint(equalToConstant: 32).isActive = true

        let name = outfit?.name ?? OutfitCatalog.defaultOutfitName
        let summary = outfit?.summary ?? "Original look: teal shirt, jeans and work boots."
        let nameLabel = M7Style.label(name, size: 11.5, weight: .heavy, color: .white)
        let summaryLabel = M7Style.label(summary, size: 8.5, weight: .medium, color: M7Style.secondaryText, lines: 3)
        let swatchRow = UIStackView(arrangedSubviews: [swatch, priceLabel])
        swatchRow.axis = .horizontal
        swatchRow.alignment = .center
        swatchRow.spacing = 6

        let spacer = UIView()
        spacer.translatesAutoresizingMaskIntoConstraints = false
        spacer.setContentHuggingPriority(.defaultLow, for: .vertical)

        let stack = UIStackView(arrangedSubviews: [swatchRow, nameLabel, summaryLabel, spacer, actionButton])
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 3
        addSubview(stack)
        viceActivateConstraints([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10)
        ])
        actionButton.addAction(UIAction { [weak self] _ in
            self?.onAction?()
        }, for: .touchUpInside)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(stats: WorldStats) {
        if let id = outfitID, let outfit = OutfitCatalog.outfit(id: id) {
            let owned = stats.ownedOutfits.contains(id)
            let equipped = stats.equippedOutfit == id
            isOwned = owned
            priceLabel.text = "\(HUDMoney.text(outfit.price)) · \(equipped ? "WEARING" : (owned ? "OWNED" : "FOR SALE"))"
            priceLabel.textColor = owned ? M7Style.cyan : M7Style.gold
            actionButton.setTitle(equipped ? "WEARING" : (owned ? "WEAR" : "BUY \(HUDMoney.text(outfit.price))"), for: .normal)
            actionButton.isEnabled = !equipped
            actionButton.alpha = equipped ? 0.5 : 1.0
            let accent = owned ? M7Style.cyan : M7Style.gold
            actionButton.backgroundColor = (equipped ? M7Style.secondaryText : accent).withAlphaComponent(0.90)
            actionButton.layer.borderColor = accent.withAlphaComponent(0.62).cgColor
        } else {
            let equipped = stats.equippedOutfit == nil
            isOwned = true
            priceLabel.text = "FREE · \(equipped ? "WEARING" : "OWNED")"
            priceLabel.textColor = M7Style.cyan
            actionButton.setTitle(equipped ? "WEARING" : "WEAR", for: .normal)
            actionButton.isEnabled = !equipped
            actionButton.alpha = equipped ? 0.5 : 1.0
            actionButton.backgroundColor = (equipped ? M7Style.secondaryText : M7Style.cyan).withAlphaComponent(0.90)
            actionButton.layer.borderColor = M7Style.cyan.withAlphaComponent(0.62).cgColor
        }
    }
}

final class PhoneOutfitsTabView: UIView {
    var onBuyOutfit: ((String) -> String)?
    var onEquipOutfit: ((String?) -> String)?
    var onMessage: ((String) -> Void)?
    private var cards: [OutfitCardView] = []

    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .clear

        let defaultCard = OutfitCardView(outfit: nil)
        defaultCard.onAction = { [weak self] in
            guard let self = self else { return }
            self.onMessage?(self.onEquipOutfit?(nil) ?? "")
        }
        cards.append(defaultCard)
        for outfit in OutfitCatalog.all {
            let card = OutfitCardView(outfit: outfit)
            card.onAction = { [weak self] in
                guard let self = self, let id = card.outfitID else { return }
                let message: String
                if card.isOwned {
                    message = self.onEquipOutfit?(id) ?? ""
                } else {
                    message = self.onBuyOutfit?(id) ?? ""
                }
                self.onMessage?(message)
            }
            cards.append(card)
        }
        let row = UIStackView(arrangedSubviews: cards)
        row.translatesAutoresizingMaskIntoConstraints = false
        row.axis = .horizontal
        row.distribution = .fillEqually
        row.alignment = .fill
        row.spacing = 8
        addSubview(row)
        viceActivateConstraints([
            row.leadingAnchor.constraint(equalTo: leadingAnchor),
            row.trailingAnchor.constraint(equalTo: trailingAnchor),
            row.topAnchor.constraint(equalTo: topAnchor),
            row.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(stats: WorldStats) {
        for card in cards { card.update(stats: stats) }
    }
}

final class PhoneGraphicsTabView: UIView {
    var onChangeSettings: ((RenderSettings) -> Void)?

    private var settings = RenderSettings()
    private let scrollView = UIScrollView()
    private let qualityControl = UISegmentedControl(items: GraphicsQuality.allCases.map { $0.title })
    private let skyControl = UISegmentedControl(items: SkyPreset.allCases.map { $0.title })
    private let ssaoSlider = UISlider()
    private let intensitySlider = UISlider()
    private let bloomSlider = UISlider()
    private let grainSwitch = UISwitch()
    private let debugInfoSwitch = UISwitch()
    private let motionBlurSwitch = UISwitch()
    private let bloomSwitch = UISwitch()
    private let shakeSwitch = UISwitch()
    private let ssaoValue = M7Style.label("", size: 10, weight: .heavy, color: M7Style.cyan, mono: true, alignment: .right)
    private let intensityValue = M7Style.label("", size: 10, weight: .heavy, color: M7Style.cyan, mono: true, alignment: .right)
    private let bloomValue = M7Style.label("", size: 10, weight: .heavy, color: M7Style.cyan, mono: true, alignment: .right)
    private let summaryLabel = M7Style.label("", size: 8.5, weight: .medium, color: M7Style.secondaryText, lines: 2)

    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .clear

        qualityControl.selectedSegmentTintColor = M7Style.cyan.withAlphaComponent(0.85)
        qualityControl.setTitleTextAttributes([.foregroundColor: UIColor.white, .font: UIFont.systemFont(ofSize: 10, weight: .bold)], for: .normal)
        qualityControl.setTitleTextAttributes([.foregroundColor: M7Style.ink, .font: UIFont.systemFont(ofSize: 10, weight: .heavy)], for: .selected)
        skyControl.selectedSegmentTintColor = M7Style.cyan.withAlphaComponent(0.85)
        skyControl.setTitleTextAttributes([.foregroundColor: UIColor.white, .font: UIFont.systemFont(ofSize: 10, weight: .bold)], for: .normal)
        skyControl.setTitleTextAttributes([.foregroundColor: M7Style.ink, .font: UIFont.systemFont(ofSize: 10, weight: .heavy)], for: .selected)

        func configureSlider(_ slider: UISlider) {
            slider.translatesAutoresizingMaskIntoConstraints = false
            slider.minimumTrackTintColor = M7Style.cyan
            slider.maximumTrackTintColor = UIColor.white.withAlphaComponent(0.18)
        }
        configureSlider(ssaoSlider)
        configureSlider(intensitySlider)
        configureSlider(bloomSlider)
        ssaoSlider.minimumValue = RenderSettings.ssaoRadiusRange.lowerBound
        ssaoSlider.maximumValue = RenderSettings.ssaoRadiusRange.upperBound
        intensitySlider.minimumValue = RenderSettings.ssaoIntensityRange.lowerBound
        intensitySlider.maximumValue = RenderSettings.ssaoIntensityRange.upperBound
        bloomSlider.minimumValue = RenderSettings.bloomThresholdRange.lowerBound
        bloomSlider.maximumValue = RenderSettings.bloomThresholdRange.upperBound
        for toggle in [grainSwitch, debugInfoSwitch, motionBlurSwitch, bloomSwitch, shakeSwitch] {
            toggle.translatesAutoresizingMaskIntoConstraints = false
            toggle.onTintColor = M7Style.cyan
            toggle.transform = CGAffineTransform(scaleX: 0.82, y: 0.82)
        }
        grainSwitch.accessibilityLabel = "Film grain"
        debugInfoSwitch.accessibilityLabel = "Debug info"
        motionBlurSwitch.accessibilityLabel = "Motion blur"
        bloomSwitch.accessibilityLabel = "Bloom"
        shakeSwitch.accessibilityLabel = "Camera shake"
        qualityControl.accessibilityIdentifier = "phone_quality"
        skyControl.accessibilityIdentifier = "phone_sky"
        ssaoSlider.accessibilityIdentifier = "phone_ssao"
        intensitySlider.accessibilityIdentifier = "phone_intensity"
        bloomSlider.accessibilityIdentifier = "phone_bloom_threshold"
        grainSwitch.accessibilityIdentifier = "phone_grain"
        debugInfoSwitch.accessibilityIdentifier = "phone_debuginfo"
        motionBlurSwitch.accessibilityIdentifier = "phone_motionblur"
        bloomSwitch.accessibilityIdentifier = "phone_bloom"
        shakeSwitch.accessibilityIdentifier = "phone_shake"

        func caption(_ text: String) -> UILabel {
            let label = M7Style.label(
                text,
                size: 9.5,
                weight: .heavy,
                color: UIColor(white: 1.0, alpha: CGFloat(M19HUDTokens.textSecondaryAlpha))
            )
            label.widthAnchor.constraint(equalToConstant: 104).isActive = true
            return label
        }
        func valueLabel(_ label: UILabel) -> UILabel {
            label.widthAnchor.constraint(equalToConstant: 44).isActive = true
            return label
        }
        func row(_ captionLabel: UILabel, _ control: UIView, _ value: UILabel? = nil) -> UIStackView {
            var views: [UIView] = [captionLabel, control]
            if let value = value { views.append(value) }
            let stack = UIStackView(arrangedSubviews: views)
            stack.axis = .horizontal
            stack.alignment = .center
            stack.spacing = CGFloat(M19HUDTokens.spacingS)
            return stack
        }
        qualityControl.heightAnchor.constraint(equalToConstant: 28).isActive = true
        skyControl.heightAnchor.constraint(equalToConstant: 28).isActive = true

        let stack = UIStackView(arrangedSubviews: [
            row(caption("QUALITY"), qualityControl),
            row(caption("SKY"), skyControl),
            row(caption("SSAO RADIUS"), ssaoSlider, valueLabel(ssaoValue)),
            row(caption("SSAO INTENSITY"), intensitySlider, valueLabel(intensityValue)),
            row(caption("BLOOM THRESHOLD"), bloomSlider, valueLabel(bloomValue)),
            row(caption("FILM GRAIN"), grainSwitch),
            row(caption("DEBUG INFO"), debugInfoSwitch),
            row(caption("MOTION BLUR"), motionBlurSwitch),
            row(caption("BLOOM"), bloomSwitch),
            row(caption("CAMERA SHAKE"), shakeSwitch),
            summaryLabel
        ])
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = CGFloat(M19HUDTokens.spacingXS)
        // M17: scroll the graphics tab so rows cannot clip on short screens.
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.showsVerticalScrollIndicator = true
        scrollView.alwaysBounceVertical = false
        scrollView.backgroundColor = .clear
        addSubview(scrollView)
        scrollView.addSubview(stack)
        viceActivateConstraints([
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: 4),
            stack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -4),
            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 2),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -4),
            stack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -8)
        ])

        qualityControl.addAction(UIAction { [weak self] _ in self?.qualityChanged() }, for: .valueChanged)
        skyControl.addAction(UIAction { [weak self] _ in self?.skyChanged() }, for: .valueChanged)
        ssaoSlider.addAction(UIAction { [weak self] _ in self?.slidersChanged() }, for: .valueChanged)
        intensitySlider.addAction(UIAction { [weak self] _ in self?.slidersChanged() }, for: .valueChanged)
        bloomSlider.addAction(UIAction { [weak self] _ in self?.slidersChanged() }, for: .valueChanged)
        grainSwitch.addAction(UIAction { [weak self] _ in self?.grainChanged() }, for: .valueChanged)
        debugInfoSwitch.addAction(UIAction { [weak self] _ in self?.debugInfoChanged() }, for: .valueChanged)
        motionBlurSwitch.addAction(UIAction { [weak self] _ in self?.motionBlurChanged() }, for: .valueChanged)
        bloomSwitch.addAction(UIAction { [weak self] _ in self?.bloomChanged() }, for: .valueChanged)
        shakeSwitch.addAction(UIAction { [weak self] _ in self?.shakeChanged() }, for: .valueChanged)
        update(settings: RenderSettings())
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func qualityChanged() {
        let index = qualityControl.selectedSegmentIndex
        guard index >= 0, index < GraphicsQuality.allCases.count else { return }
        var next = settings
        next.quality = GraphicsQuality.allCases[index]
        apply(next)
    }

    private func skyChanged() {
        let index = skyControl.selectedSegmentIndex
        guard index >= 0, index < SkyPreset.allCases.count else { return }
        var next = settings
        next.sky = SkyPreset.allCases[index]
        apply(next)
    }

    private func slidersChanged() {
        var next = settings
        next.ssaoRadius = ssaoSlider.value
        next.ssaoIntensity = intensitySlider.value
        next.bloomThreshold = bloomSlider.value
        apply(next)
    }

    private func grainChanged() {
        var next = settings
        next.filmGrainEnabled = grainSwitch.isOn
        apply(next)
    }

    private func debugInfoChanged() {
        var next = settings
        next.showDebugInfo = debugInfoSwitch.isOn
        apply(next)
    }

    private func motionBlurChanged() {
        var next = settings
        next.motionBlurEnabled = motionBlurSwitch.isOn
        apply(next)
    }

    private func bloomChanged() {
        var next = settings
        next.bloomEnabled = bloomSwitch.isOn
        apply(next)
    }

    private func shakeChanged() {
        var next = settings
        next.cameraShakeEnabled = shakeSwitch.isOn
        apply(next)
    }

    private func apply(_ newSettings: RenderSettings) {
        let clamped = newSettings.clamped()
        settings = clamped
        paint(clamped)
        onChangeSettings?(clamped)
    }

    func update(settings newSettings: RenderSettings) {
        guard newSettings != settings else { return }
        settings = newSettings
        paint(newSettings)
    }

    private func paint(_ value: RenderSettings) {
        if let qIndex = GraphicsQuality.allCases.firstIndex(of: value.quality), qualityControl.selectedSegmentIndex != qIndex {
            qualityControl.selectedSegmentIndex = qIndex
        }
        if let sIndex = SkyPreset.allCases.firstIndex(of: value.sky), skyControl.selectedSegmentIndex != sIndex {
            skyControl.selectedSegmentIndex = sIndex
        }
        ssaoSlider.value = value.ssaoRadius
        intensitySlider.value = value.ssaoIntensity
        bloomSlider.value = value.bloomThreshold
        ssaoValue.text = String(format: "%.2f m", value.ssaoRadius)
        intensityValue.text = String(format: "%.2f", value.ssaoIntensity)
        bloomValue.text = String(format: "%.2f", value.bloomThreshold)
        grainSwitch.isOn = value.filmGrainEnabled
        debugInfoSwitch.isOn = value.showDebugInfo
        motionBlurSwitch.isOn = value.motionBlurEnabled
        bloomSwitch.isOn = value.bloomEnabled
        shakeSwitch.isOn = value.cameraShakeEnabled
        let summary = M19DebugRules.qualitySummary(
            for: value.quality,
            showDebugInfo: value.showDebugInfo
        )
        summaryLabel.text = "LIVE · \(summary) Changes save on this device."
    }
}

final class PhoneSettingsTabView: UIView {
    var onClose: (() -> Void)?
    var onResetProgress: (() -> String)?
    var onMessage: ((String) -> Void)?
    var onControlSettingsChanged: ((ControlSettings) -> Void)?
    var onShowControls: (() -> Void)?

    private let statsLabel = M7Style.label("", size: 9.5, weight: .semibold, color: M7Style.cyan)
    private let invertSwitch = UISwitch()
    private let leftHandedSwitch = UISwitch()
    private let minimalHUDSwitch = UISwitch()
    private let sensitivitySlider = UISlider()
    private let hudScaleSlider = UISlider()
    private let hudOpacitySlider = UISlider()
    private let sensitivityValue = M7Style.label("1.00x", size: 9.5, weight: .heavy, color: M7Style.cyan, mono: true, alignment: .right)
    private let hudScaleValue = M7Style.label("100%", size: 9.5, weight: .heavy, color: M7Style.cyan, mono: true, alignment: .right)
    private let hudOpacityValue = M7Style.label("100%", size: 9.5, weight: .heavy, color: M7Style.cyan, mono: true, alignment: .right)
    private let howToButton = M7Style.button("HOW TO PLAY", accent: M7Style.cyan, height: 38)
    private let resetButton = M7Style.button("RESET SAVE", accent: M7Style.coral, height: 38)
    private let closeButton = M7Style.button("CLOSE PHONE", accent: M7Style.cyan, height: 38, filled: true)
    private var controlSettings = ControlSettings()
    private var confirmingReset = false
    private var resetWorkItem: DispatchWorkItem?

    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .clear

        let titleLabel = M7Style.label(M13Version.settingsLabel, size: 13, weight: .heavy, color: .white)
        let saveLabel = M7Style.label(
            "Saved on this device. Cash on hand drops when busted; bank money is safe. No network connection.",
            size: 9, weight: .medium, color: M7Style.secondaryText, lines: 2
        )

        for toggle in [invertSwitch, leftHandedSwitch, minimalHUDSwitch] {
            toggle.translatesAutoresizingMaskIntoConstraints = false
            toggle.onTintColor = M7Style.cyan
            toggle.transform = CGAffineTransform(scaleX: 0.72, y: 0.72)
        }
        invertSwitch.accessibilityLabel = "Invert look"
        leftHandedSwitch.accessibilityLabel = "Left-handed touch layout"
        minimalHUDSwitch.accessibilityLabel = "Minimal HUD"
        invertSwitch.accessibilityIdentifier = "phone_invert"
        leftHandedSwitch.accessibilityIdentifier = "phone_left_handed"
        minimalHUDSwitch.accessibilityIdentifier = "phone_minimal_hud"
        sensitivitySlider.accessibilityIdentifier = "phone_sensitivity"
        hudScaleSlider.accessibilityIdentifier = "phone_hud_scale"
        hudOpacitySlider.accessibilityIdentifier = "phone_hud_opacity"
        closeButton.accessibilityIdentifier = "phone_settings_close"
        howToButton.accessibilityIdentifier = "phone_how_to"
        resetButton.accessibilityIdentifier = "phone_reset_save"
        invertSwitch.addAction(UIAction { [weak self] _ in self?.controlChanged() }, for: .valueChanged)
        leftHandedSwitch.addAction(UIAction { [weak self] _ in self?.controlChanged() }, for: .valueChanged)
        minimalHUDSwitch.addAction(UIAction { [weak self] _ in self?.controlChanged() }, for: .valueChanged)

        for slider in [sensitivitySlider, hudScaleSlider, hudOpacitySlider] {
            slider.translatesAutoresizingMaskIntoConstraints = false
            slider.minimumTrackTintColor = M7Style.cyan
            slider.maximumTrackTintColor = UIColor.white.withAlphaComponent(0.18)
            slider.isContinuous = true
        }
        sensitivitySlider.minimumValue = ControlSettings.lookSensitivityRange.lowerBound
        sensitivitySlider.maximumValue = ControlSettings.lookSensitivityRange.upperBound
        hudScaleSlider.minimumValue = ControlSettings.hudScaleRange.lowerBound
        hudScaleSlider.maximumValue = ControlSettings.hudScaleRange.upperBound
        hudOpacitySlider.minimumValue = ControlSettings.hudOpacityRange.lowerBound
        hudOpacitySlider.maximumValue = ControlSettings.hudOpacityRange.upperBound
        sensitivitySlider.accessibilityLabel = "Look sensitivity"
        hudScaleSlider.accessibilityLabel = "HUD scale"
        hudOpacitySlider.accessibilityLabel = "HUD opacity"
        sensitivitySlider.addAction(UIAction { [weak self] _ in self?.controlChanged() }, for: .valueChanged)
        hudScaleSlider.addAction(UIAction { [weak self] _ in self?.controlChanged() }, for: .valueChanged)
        hudOpacitySlider.addAction(UIAction { [weak self] _ in self?.controlChanged() }, for: .valueChanged)

        func caption(_ text: String) -> UILabel {
            M7Style.label(text, size: 9, weight: .heavy, color: UIColor(white: 1.0, alpha: 0.80))
        }

        func switchCell(_ text: String, _ toggle: UISwitch) -> UIStackView {
            let spacer = UIView()
            spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
            let row = UIStackView(arrangedSubviews: [caption(text), spacer, toggle])
            row.axis = .horizontal
            row.alignment = .center
            row.spacing = 6
            return row
        }

        func sliderCell(_ text: String, _ slider: UISlider, _ value: UILabel) -> UIStackView {
            value.widthAnchor.constraint(equalToConstant: 42).isActive = true
            let row = UIStackView(arrangedSubviews: [caption(text), slider, value])
            row.axis = .horizontal
            row.alignment = .center
            row.spacing = 6
            return row
        }

        let toggleRow = UIStackView(arrangedSubviews: [
            switchCell("INVERT LOOK", invertSwitch),
            switchCell("LEFT-HANDED", leftHandedSwitch),
            switchCell("MINIMAL HUD", minimalHUDSwitch)
        ])
        toggleRow.axis = .horizontal
        toggleRow.distribution = .fillEqually
        toggleRow.alignment = .center
        toggleRow.spacing = 10

        let sliderRow = UIStackView(arrangedSubviews: [
            sliderCell("LOOK SENS", sensitivitySlider, sensitivityValue),
            sliderCell("HUD SCALE", hudScaleSlider, hudScaleValue),
            sliderCell("HUD OPACITY", hudOpacitySlider, hudOpacityValue)
        ])
        sliderRow.axis = .horizontal
        sliderRow.distribution = .fillEqually
        sliderRow.alignment = .center
        sliderRow.spacing = 10

        let buttons = UIStackView(arrangedSubviews: [howToButton, resetButton, closeButton])
        buttons.axis = .horizontal
        buttons.distribution = .fillEqually
        buttons.alignment = .fill
        buttons.spacing = 8

        let stack = UIStackView(arrangedSubviews: [titleLabel, toggleRow, sliderRow, saveLabel, statsLabel, buttons])
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 6
        addSubview(stack)
        viceActivateConstraints([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor)
        ])

        howToButton.addAction(UIAction { [weak self] _ in self?.onShowControls?() }, for: .touchUpInside)
        resetButton.addAction(UIAction { [weak self] _ in self?.resetTapped() }, for: .touchUpInside)
        closeButton.addAction(UIAction { [weak self] _ in self?.onClose?() }, for: .touchUpInside)
        update(controlSettings: ControlSettings())
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func controlChanged() {
        var next = controlSettings
        next.invertLook = invertSwitch.isOn
        next.leftHanded = leftHandedSwitch.isOn
        next.lookSensitivity = sensitivitySlider.value
        next.hudScale = hudScaleSlider.value
        next.hudOpacity = hudOpacitySlider.value
        next.minimalHUD = minimalHUDSwitch.isOn
        let safe = next.clamped()
        controlSettings = safe
        updateValueLabels(safe)
        onControlSettingsChanged?(safe)
    }

    private func updateValueLabels(_ value: ControlSettings) {
        sensitivityValue.text = String(format: "%.2fx", value.lookSensitivity)
        hudScaleValue.text = "\(Int((value.hudScale * 100.0).rounded()))%"
        hudOpacityValue.text = "\(Int((value.hudOpacity * 100.0).rounded()))%"
    }

    func update(controlSettings newSettings: ControlSettings) {
        let safe = newSettings.clamped()
        controlSettings = safe
        if invertSwitch.isOn != safe.invertLook { invertSwitch.isOn = safe.invertLook }
        if leftHandedSwitch.isOn != safe.leftHanded { leftHandedSwitch.isOn = safe.leftHanded }
        if minimalHUDSwitch.isOn != safe.minimalHUD { minimalHUDSwitch.isOn = safe.minimalHUD }
        sensitivitySlider.value = safe.lookSensitivity
        hudScaleSlider.value = safe.hudScale
        hudOpacitySlider.value = safe.hudOpacity
        updateValueLabels(safe)
        leftHandedSwitch.accessibilityLabel = safe.leftHanded ? "Left-handed touch layout on" : "Left-handed touch layout off"
        minimalHUDSwitch.accessibilityLabel = safe.minimalHUD ? "Minimal HUD on" : "Minimal HUD off"
    }

    private func resetTapped() {
        if !confirmingReset {
            confirmingReset = true
            resetButton.setTitle("CONFIRM RESET", for: .normal)
            resetButton.backgroundColor = M7Style.coral.withAlphaComponent(0.85)
            onMessage?("Tap CONFIRM RESET to erase cash, bank, outfits and cars.")
            resetWorkItem?.cancel()
            let work = DispatchWorkItem { [weak self] in
                self?.cancelPendingReset()
            }
            resetWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + M17ResetRules.confirmationSeconds, execute: work)
            return
        }
        cancelPendingReset()
        let message = onResetProgress?() ?? ""
        onMessage?(message)
    }

    /// M17: closing the phone or leaving the settings tab disarms a pending
    /// CONFIRM RESET so the next tap cannot erase the save by surprise.
    func cancelPendingReset() {
        resetWorkItem?.cancel()
        resetWorkItem = nil
        confirmingReset = false
        resetButton.setTitle("RESET SAVE", for: .normal)
        resetButton.backgroundColor = M7Style.coral.withAlphaComponent(0.15)
    }

    func update(stats: WorldStats) {
        statsLabel.text = "Jobs \(stats.completedMissions) done · \(stats.failedMissions) failed · Busts \(stats.busts) · Robberies \(stats.robberies) · Bank \(HUDMoney.text(stats.bank))"
    }
}

final class PhoneMenuView: UIView {
    var onClose: (() -> Void)?
    var onStartMission: ((MissionKind) -> String)?
    var onAbortMission: (() -> String)?
    var onDeposit: ((Int?) -> String)?
    var onWithdraw: ((Int?) -> String)?
    var onBuySafehouse: (() -> String)?
    var onBuyGarageSlot: (() -> String)?
    var onStashDeposit: (() -> String)?
    var onStashWithdraw: (() -> String)?
    var onBuyOutfit: ((String) -> String)?
    var onEquipOutfit: ((String?) -> String)?
    var onChangeSettings: ((RenderSettings) -> Void)?
    var onChangeAudioSettings: ((AudioSettings) -> Void)?
    var onChangeControlSettings: ((ControlSettings) -> Void)?
    var onShowControls: (() -> Void)?
    var onUIEvent: (() -> Void)?
    var onResetProgress: (() -> String)?
    var onEquipWeapon: ((WeaponID) -> String)?
    var onReloadWeapon: (() -> String)?

    private(set) var isShowing = false

    private let dimView = UIView()
    private let phoneCard = M7GlassCardView(frame: .zero, style: .systemUltraThinMaterialDark)
    private let wallpaperView = UIImageView(image: M21UIAssets.image("M21WallpaperSunset"))
    private let titleLabel = M7Style.label("", size: 17, weight: .heavy, color: .white)
    private let clockLabel = M7Style.label("PAUSED · 00:00", size: 8.5, weight: .heavy, color: M7Style.cyan, mono: true)
    private let statusLabel = M7Style.label("", size: 10, weight: .semibold, color: M7Style.mint, alignment: .right)
    private let closeButton = M7Style.button("CLOSE", accent: .white, height: 30, width: 72)
    private let tabBar = UIStackView()
    private let contentContainer = UIView()
    private var tabButtons: [UIButton] = []
    private let mapView = PhoneMapView(frame: .zero)
    private let missionsView = PhoneMissionsTabView()
    private let moneyView = PhoneMoneyTabView()
    private let weaponsView = PhoneWeaponsTabView()
    private let outfitsView = PhoneOutfitsTabView()
    private let graphicsView = PhoneGraphicsTabView()
    private let audioView = PhoneAudioTabView()
    private let settingsView = PhoneSettingsTabView()
    private var tabViews: [UIView] = []
    private var selectedTabIndex = 0
    private var statusWorkItem: DispatchWorkItem?

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        isHidden = true
        alpha = 1.0
        backgroundColor = .clear

        dimView.translatesAutoresizingMaskIntoConstraints = false
        dimView.backgroundColor = UIColor.black.withAlphaComponent(0.66)
        addSubview(dimView)

        phoneCard.cornerRadius = 32
        addSubview(phoneCard)
        wallpaperView.translatesAutoresizingMaskIntoConstraints = false
        wallpaperView.contentMode = .scaleAspectFill
        wallpaperView.clipsToBounds = true
        wallpaperView.alpha = 0.18
        wallpaperView.isUserInteractionEnabled = false
        wallpaperView.layer.cornerRadius = 32
        wallpaperView.layer.cornerCurve = .continuous
        phoneCard.addSubview(wallpaperView)

        titleLabel.attributedText = NSAttributedString(
            string: "VICE PHONE",
            attributes: [
                .font: UIFont.systemFont(ofSize: 17, weight: .heavy),
                .foregroundColor: UIColor.white,
                .kern: 2.2
            ]
        )
        titleLabel.numberOfLines = 1
        titleLabel.adjustsFontSizeToFitWidth = true
        titleLabel.minimumScaleFactor = 0.65
        titleLabel.lineBreakMode = .byClipping
        titleLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        let titleStack = UIStackView(arrangedSubviews: [titleLabel, clockLabel])
        titleStack.axis = .vertical
        titleStack.alignment = .leading
        titleStack.spacing = 1
        titleStack.setContentHuggingPriority(.required, for: .horizontal)
        titleStack.setContentCompressionResistancePriority(.required, for: .horizontal)
        let headerSpacer = UIView()
        headerSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let header = UIStackView(arrangedSubviews: [titleStack, headerSpacer, closeButton])
        header.translatesAutoresizingMaskIntoConstraints = false
        header.axis = .horizontal
        header.alignment = .center
        header.spacing = 12
        phoneCard.addSubview(header)
        // M37: status messages sit on their own row between the header and the
        // tab bar, so the tabs can never cover the VICE PHONE title.
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        statusLabel.numberOfLines = 1
        statusLabel.adjustsFontSizeToFitWidth = true
        statusLabel.minimumScaleFactor = 0.7
        statusLabel.lineBreakMode = .byTruncatingTail
        statusLabel.textAlignment = .left
        phoneCard.addSubview(statusLabel)
        closeButton.accessibilityIdentifier = "phone_close"

        tabBar.translatesAutoresizingMaskIntoConstraints = false
        tabBar.axis = .horizontal
        tabBar.distribution = .fillEqually
        tabBar.alignment = .fill
        tabBar.spacing = 6
        phoneCard.addSubview(tabBar)

        let tabTitles = ["MAP", "MISSIONS", "MONEY", "WEAPONS", "OUTFITS", "GRAPHICS", "AUDIO", "SETTINGS"]
        // M37: short visible labels fit eight tabs at 375 pt; the full name is
        // kept as the accessibility label and identifier.
        let tabDisplayTitles = ["MAP", "JOBS", "MONEY", "GUNS", "OUTFITS", "GFX", "AUDIO", "SETUP"]
        let tabIcons = [
            "M21IconPhoneMap", "M21IconPhoneMissions", "M21IconPhoneMoney", "M21IconPhoneWeapons",
            "M21IconPhoneOutfits", "M21IconPhoneGraphics", "M21IconPhoneAudio", "M21IconPhoneSettings"
        ]
        for (index, title) in tabTitles.enumerated() {
            let button = UIButton(type: .system)
            button.translatesAutoresizingMaskIntoConstraints = false
            button.setTitle(tabDisplayTitles[index], for: .normal)
            button.titleLabel?.numberOfLines = 1
            button.titleLabel?.lineBreakMode = .byClipping
            let iconSize = CGFloat(M18ReviewRules.tabIconPointSize)
            let tabIcon = M21UIAssets.image(tabIcons[index])?.preparingThumbnail(of: CGSize(width: iconSize, height: iconSize))?.withRenderingMode(.alwaysOriginal)
            button.setImage(tabIcon, for: .normal)
            button.imageView?.contentMode = .scaleAspectFit
            button.titleLabel?.font = UIFont.systemFont(ofSize: 9, weight: .heavy)
            button.titleLabel?.adjustsFontSizeToFitWidth = true
            button.titleLabel?.minimumScaleFactor = 0.6
            button.accessibilityLabel = title.capitalized
            button.accessibilityIdentifier = "phone_tab_\(title.lowercased())"
            button.layer.cornerRadius = 12
            button.layer.cornerCurve = .continuous
            button.layer.borderWidth = 0.8
            button.heightAnchor.constraint(equalToConstant: 34).isActive = true
            button.addAction(UIAction { [weak self] _ in
                guard let self = self else { return }
                if self.selectedTabIndex != index {
                    self.onUIEvent?()
                }
                self.selectTab(index)
            }, for: .touchUpInside)
            tabButtons.append(button)
            tabBar.addArrangedSubview(button)
        }

        contentContainer.translatesAutoresizingMaskIntoConstraints = false
        contentContainer.backgroundColor = .clear
        phoneCard.addSubview(contentContainer)

        tabViews = [mapView, missionsView, moneyView, weaponsView, outfitsView, graphicsView, audioView, settingsView]
        for view in tabViews {
            contentContainer.addSubview(view)
            viceActivateConstraints([
                view.leadingAnchor.constraint(equalTo: contentContainer.leadingAnchor),
                view.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor),
                view.topAnchor.constraint(equalTo: contentContainer.topAnchor),
                view.bottomAnchor.constraint(equalTo: contentContainer.bottomAnchor)
            ])
        }

        viceActivateConstraints([
            wallpaperView.leadingAnchor.constraint(equalTo: phoneCard.leadingAnchor),
            wallpaperView.trailingAnchor.constraint(equalTo: phoneCard.trailingAnchor),
            wallpaperView.topAnchor.constraint(equalTo: phoneCard.topAnchor),
            wallpaperView.bottomAnchor.constraint(equalTo: phoneCard.bottomAnchor),

            dimView.leadingAnchor.constraint(equalTo: leadingAnchor),
            dimView.trailingAnchor.constraint(equalTo: trailingAnchor),
            dimView.topAnchor.constraint(equalTo: topAnchor),
            dimView.bottomAnchor.constraint(equalTo: bottomAnchor),

            phoneCard.centerXAnchor.constraint(equalTo: centerXAnchor),
            phoneCard.widthAnchor.constraint(lessThanOrEqualToConstant: 780),
            phoneCard.leadingAnchor.constraint(greaterThanOrEqualTo: safeAreaLayoutGuide.leadingAnchor, constant: 22),
            phoneCard.trailingAnchor.constraint(lessThanOrEqualTo: safeAreaLayoutGuide.trailingAnchor, constant: -22),
            phoneCard.topAnchor.constraint(equalTo: safeAreaLayoutGuide.topAnchor, constant: 6),
            phoneCard.bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor, constant: -6),

            header.leadingAnchor.constraint(equalTo: phoneCard.leadingAnchor, constant: 18),
            header.trailingAnchor.constraint(equalTo: phoneCard.trailingAnchor, constant: -18),
            header.topAnchor.constraint(equalTo: phoneCard.topAnchor, constant: 12),

            statusLabel.leadingAnchor.constraint(equalTo: phoneCard.leadingAnchor, constant: 18),
            statusLabel.trailingAnchor.constraint(equalTo: phoneCard.trailingAnchor, constant: -18),
            statusLabel.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 2),
            statusLabel.heightAnchor.constraint(equalToConstant: 14),

            tabBar.leadingAnchor.constraint(equalTo: phoneCard.leadingAnchor, constant: 14),
            tabBar.trailingAnchor.constraint(equalTo: phoneCard.trailingAnchor, constant: -14),
            tabBar.topAnchor.constraint(equalTo: statusLabel.bottomAnchor, constant: 4),

            contentContainer.leadingAnchor.constraint(equalTo: phoneCard.leadingAnchor, constant: 14),
            contentContainer.trailingAnchor.constraint(equalTo: phoneCard.trailingAnchor, constant: -14),
            contentContainer.topAnchor.constraint(equalTo: tabBar.bottomAnchor, constant: 8),
            contentContainer.bottomAnchor.constraint(equalTo: phoneCard.bottomAnchor, constant: -12)
        ])
        let preferredWidth = phoneCard.widthAnchor.constraint(equalToConstant: 760)
        preferredWidth.priority = .defaultHigh
        preferredWidth.isActive = true

        closeButton.addAction(UIAction { [weak self] _ in
            self?.onUIEvent?()
            self?.onClose?()
        }, for: .touchUpInside)

        missionsView.onStartMission = { [weak self] kind in
            guard let self = self else { return }
            let message = self.onStartMission?(kind) ?? ""
            if !message.isEmpty { self.setStatus(message) }
        }
        missionsView.onAbortMission = { [weak self] in
            guard let self = self else { return }
            let message = self.onAbortMission?() ?? ""
            if !message.isEmpty { self.setStatus(message) }
        }
        moneyView.onDeposit = { [weak self] amount in
            self?.onDeposit?(amount) ?? ""
        }
        moneyView.onWithdraw = { [weak self] amount in
            self?.onWithdraw?(amount) ?? ""
        }
        moneyView.onBuySafehouse = { [weak self] in
            let message = self?.onBuySafehouse?() ?? ""
            if message.hasPrefix("Bought") { self?.onUIEvent?() }
            return message
        }
        moneyView.onBuyGarageSlot = { [weak self] in
            let message = self?.onBuyGarageSlot?() ?? ""
            if message.hasPrefix("Bought") { self?.onUIEvent?() }
            return message
        }
        moneyView.onStashDeposit = { [weak self] in
            self?.onStashDeposit?() ?? ""
        }
        moneyView.onStashWithdraw = { [weak self] in
            self?.onStashWithdraw?() ?? ""
        }
        moneyView.onMessage = { [weak self] message in
            if !message.isEmpty { self?.setStatus(message) }
        }
        weaponsView.onEquipWeapon = { [weak self] id in
            let message = self?.onEquipWeapon?(id) ?? ""
            if message.hasPrefix("Equipped") || message.hasPrefix("Holstered") { self?.onUIEvent?() }
            return message
        }
        weaponsView.onReloadWeapon = { [weak self] in
            self?.onReloadWeapon?() ?? ""
        }
        weaponsView.onMessage = { [weak self] message in
            if !message.isEmpty { self?.setStatus(message) }
        }
        outfitsView.onBuyOutfit = { [weak self] id in
            let message = self?.onBuyOutfit?(id) ?? ""
            if message.hasPrefix("Bought") { self?.onUIEvent?() }
            return message
        }
        outfitsView.onEquipOutfit = { [weak self] id in
            let message = self?.onEquipOutfit?(id) ?? ""
            if message.hasPrefix("Now wearing") { self?.onUIEvent?() }
            return message
        }
        outfitsView.onMessage = { [weak self] message in
            if !message.isEmpty { self?.setStatus(message) }
        }
        graphicsView.onChangeSettings = { [weak self] newSettings in
            self?.onChangeSettings?(newSettings)
        }
        audioView.onChangeSettings = { [weak self] newSettings in
            self?.onChangeAudioSettings?(newSettings)
        }
        audioView.onUIEvent = { [weak self] in
            self?.onUIEvent?()
        }
        settingsView.onClose = { [weak self] in
            self?.onClose?()
        }
        settingsView.onResetProgress = { [weak self] in
            self?.onResetProgress?() ?? ""
        }
        settingsView.onControlSettingsChanged = { [weak self] newControls in
            self?.onChangeControlSettings?(newControls)
        }
        settingsView.onShowControls = { [weak self] in
            self?.onUIEvent?()
            self?.onShowControls?()
        }
        settingsView.onMessage = { [weak self] message in
            if !message.isEmpty { self?.setStatus(message) }
        }
        selectTab(0)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show(
        stats: WorldStats,
        settings: RenderSettings,
        audioSettings: AudioSettings,
        controlSettings: ControlSettings = ControlSettings()
    ) {
        statusWorkItem?.cancel()
        statusWorkItem = nil
        statusLabel.text = ""
        settingsView.cancelPendingReset()
        graphicsView.update(settings: settings)
        audioView.update(settings: audioSettings)
        settingsView.update(controlSettings: controlSettings)
        update(stats: stats)
        selectTab(0)
        isHidden = false
        isShowing = true
        alpha = 0.0
        phoneCard.transform = CGAffineTransform(scaleX: 1.02, y: 1.02)
        UIView.animate(
            withDuration: 0.20, delay: 0.0,
            options: [.curveEaseOut, .allowUserInteraction]
        ) {
            self.alpha = 1.0
            self.phoneCard.transform = .identity
        }
    }

    func hide() {
        statusWorkItem?.cancel()
        statusWorkItem = nil
        settingsView.cancelPendingReset()
        isShowing = false
        isHidden = true
        alpha = 1.0
        phoneCard.transform = .identity
    }

    func update(stats: WorldStats) {
        clockLabel.text = "PAUSED · \(stats.clockText)"
        mapView.update(stats)
        missionsView.update(stats: stats)
        moneyView.update(stats: stats)
        weaponsView.update(stats: stats)
        outfitsView.update(stats: stats)
        settingsView.update(stats: stats)
    }

    func update(settings: RenderSettings) {
        graphicsView.update(settings: settings)
    }

    func update(audioSettings: AudioSettings) {
        audioView.update(settings: audioSettings)
    }

    func update(controlSettings: ControlSettings) {
        settingsView.update(controlSettings: controlSettings)
    }

    private func setStatus(_ message: String) {
        statusWorkItem?.cancel()
        statusLabel.text = message
        statusLabel.textColor = statusLooksLikeFailure(message) ? M7Style.coral : M7Style.mint
        let work = DispatchWorkItem { [weak self] in
            self?.statusLabel.text = ""
        }
        statusWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.5, execute: work)
    }

    private func statusLooksLikeFailure(_ message: String) -> Bool {
        let hints = ["Not enough", "costs $", "No ", "Move up", "Buy this", "does not need", "already own", "Finish or abort", "not active"]
        return hints.contains { message.contains($0) }
    }

    private func selectTab(_ index: Int) {
        guard index >= 0, index < tabViews.count else { return }
        if index != 7 { settingsView.cancelPendingReset() }
        selectedTabIndex = index
        for (i, button) in tabButtons.enumerated() {
            let selected = i == index
            button.setTitleColor(selected ? M7Style.ink : UIColor(white: 1.0, alpha: 0.84), for: .normal)
            button.backgroundColor = selected ? M7Style.cyan.withAlphaComponent(0.88) : UIColor.white.withAlphaComponent(0.06)
            button.layer.borderColor = (selected ? M7Style.cyan : UIColor.white.withAlphaComponent(0.16)).cgColor
        }
        for (i, view) in tabViews.enumerated() {
            view.isHidden = i != index
        }
        if index == 0 { mapView.setNeedsDisplay() }
    }
}
