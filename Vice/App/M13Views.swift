import UIKit
import simd

// M13 combat views: crosshair, weapon/ammo HUD and the phone WEAPONS page.

/// Snapshot of one firearm for the phone WEAPONS page and shop overlay.
struct WeaponHudState: Equatable {
    let id: WeaponID
    let name: String
    let owned: Bool
    let equipped: Bool
    let magazine: Int
    let reserve: Int
    let price: Int
    let ammoBoxPrice: Int
    let ammoBoxAmount: Int
    let ammoText: String
}

final class M13CrosshairView: UIView {
    private var spread: Float = 2.0
    private var hit: Float = 0.0
    private var visible: Bool = false
    private var lastSpread: Float = -99.0
    private var lastHit: Float = -99.0
    private var lastVisible = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .clear
        isOpaque = false
        isUserInteractionEnabled = false
        isHidden = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(stats: WorldStats) {
        let nowVisible = stats.m13CrosshairVisible
        if nowVisible != lastVisible {
            lastVisible = nowVisible
            isHidden = !nowVisible
        }
        let s = (stats.m13CrosshairSpread * 10.0).rounded() / 10.0
        let h = (stats.m13HitMarker * 20.0).rounded() / 20.0
        guard s != lastSpread || h != lastHit else { return }
        lastSpread = s
        lastHit = h
        spread = s
        hit = h
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let c = CGPoint(x: bounds.midX, y: bounds.midY)
        let gap = max(4.0, 5.0 + CGFloat(spread) * 3.8)
        let len: CGFloat = 8.0
        let color = UIColor(white: 1.0, alpha: 0.88)
        ctx.setStrokeColor(color.cgColor)
        ctx.setLineWidth(2.0)
        ctx.setLineCap(.round)
        for (dx, dy) in [(CGFloat(1), CGFloat(0)), (-1, 0), (0, 1), (0, -1)] {
            ctx.move(to: CGPoint(x: c.x + dx * gap, y: c.y + dy * gap))
            ctx.addLine(to: CGPoint(x: c.x + dx * (gap + len), y: c.y + dy * (gap + len)))
        }
        ctx.strokePath()
        ctx.setFillColor(color.cgColor)
        ctx.fillEllipse(in: CGRect(x: c.x - 1.6, y: c.y - 1.6, width: 3.2, height: 3.2))
        if hit > 0.03 {
            ctx.setStrokeColor(UIColor(red: 1.0, green: 0.36, blue: 0.32, alpha: CGFloat(min(max(hit, 0.0), 1.0))).cgColor)
            ctx.setLineWidth(2.2)
            let inner: CGFloat = 7.0
            let outer: CGFloat = 15.0
            for (sx, sy) in [(CGFloat(1), CGFloat(1)), (1, -1), (-1, 1), (-1, -1)] {
                ctx.move(to: CGPoint(x: c.x + sx * inner, y: c.y + sy * inner))
                ctx.addLine(to: CGPoint(x: c.x + sx * outer, y: c.y + sy * outer))
            }
            ctx.strokePath()
        }
    }
}

final class M13WeaponHUDView: UIView {
    private let card = M7GlassCardView(frame: .zero, style: .systemUltraThinMaterialDark)
    private let titleLabel = M7Style.label("FISTS", size: 10, weight: .heavy, color: .white, alignment: .center)
    private let ammoLabel = M7Style.label("MELEE", size: 15, weight: .black, color: M7Style.cyan, mono: true, alignment: .center)
    private let stateLabel = M7Style.label("", size: 8.5, weight: .semibold, color: M7Style.secondaryText, alignment: .center)
    private let reloadBar = UIProgressView(progressViewStyle: .bar)

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        isUserInteractionEnabled = false
        card.cornerRadius = 14
        addSubview(card)
        reloadBar.translatesAutoresizingMaskIntoConstraints = false
        reloadBar.trackTintColor = UIColor.white.withAlphaComponent(0.14)
        reloadBar.progressTintColor = M7Style.gold
        reloadBar.layer.cornerRadius = 2
        reloadBar.clipsToBounds = true
        reloadBar.heightAnchor.constraint(equalToConstant: 4).isActive = true
        reloadBar.widthAnchor.constraint(equalToConstant: 116).isActive = true
        let stack = UIStackView(arrangedSubviews: [titleLabel, ammoLabel, reloadBar, stateLabel])
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 3
        card.addSubview(stack)
        NSLayoutConstraint.activate([
            card.centerXAnchor.constraint(equalTo: centerXAnchor),
            card.topAnchor.constraint(equalTo: topAnchor),
            card.widthAnchor.constraint(greaterThanOrEqualToConstant: 148),
            card.widthAnchor.constraint(lessThanOrEqualToConstant: 250),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 6),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -6),
            bottomAnchor.constraint(equalTo: card.bottomAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(stats: WorldStats) {
        guard !stats.playerDownActive else {
            isHidden = true
            return
        }
        isHidden = false
        let equipped = stats.m13EquippedWeapon
        if let weapon = stats.m13Weapons.first(where: { $0.id == equipped }), equipped.isFirearm {
            titleLabel.text = weapon.name.uppercased()
            ammoLabel.text = "\(weapon.magazine) / \(weapon.reserve)"
            ammoLabel.textColor = weapon.magazine == 0 ? M7Style.coral : M7Style.cyan
        } else {
            titleLabel.text = "FISTS"
            ammoLabel.text = "MELEE \(stats.m13MeleeCombo)/\(MeleeCatalog.maxCombo)"
            ammoLabel.textColor = M7Style.gold
        }
        reloadBar.isHidden = stats.m13ReloadProgress <= 0.0
        reloadBar.progress = stats.m13ReloadProgress
        var parts: [String] = []
        if stats.m13ReloadProgress > 0.0 { parts.append("RELOADING") }
        if stats.m13AimActive { parts.append("AIM") }
        if stats.m13LayLow { parts.append("LAYING LOW") }
        if stats.m13KillHeat { parts.append("HEAT") }
        if parts.isEmpty {
            parts.append(stats.inCar ? "DRIVING" : "TAP FIRE / PUNCH")
        }
        stateLabel.text = parts.joined(separator: " · ")
    }
}

/// Phone WEAPONS page: the two firearms from Palms Hardware, ammo counts and
/// an equip button. Buying and ammo boxes stay at the hardware store.
final class PhoneWeaponsTabView: UIView {
    var onEquipWeapon: ((WeaponID) -> String)?
    var onReloadWeapon: (() -> String)?
    var onMessage: ((String) -> Void)?

    private let titleLabel = M7Style.label("WEAPONS", size: 13, weight: .heavy, color: .white)
    private let infoLabel = M7Style.label(
        "Palms Hardware sells the guns and ammo boxes. Equip an owned gun here.",
        size: 9, weight: .medium, color: M7Style.secondaryText, lines: 2
    )
    private let reloadButton = M7Style.button("RELOAD", accent: M7Style.cyan, height: 32, width: 104)
    private var cards: [(id: WeaponID, title: UILabel, subtitle: UILabel, ammo: UILabel, button: UIButton)] = []
    private var lastStats: WorldStats?

    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .clear

        reloadButton.addAction(UIAction { [weak self] _ in
            guard let self = self else { return }
            let message = self.onReloadWeapon?() ?? ""
            if !message.isEmpty { self.onMessage?(message) }
        }, for: .touchUpInside)

        let header = UIStackView(arrangedSubviews: [titleLabel, UIView(), reloadButton])
        header.axis = .horizontal
        header.alignment = .center
        header.spacing = 8

        var rows: [UIView] = [header, infoLabel]
        for def in WeaponCatalog.forSale {
            let row = UIView()
            row.translatesAutoresizingMaskIntoConstraints = false
            row.backgroundColor = UIColor.white.withAlphaComponent(0.055)
            row.layer.cornerRadius = 13
            row.layer.cornerCurve = .continuous
            row.layer.borderWidth = 0.5
            row.layer.borderColor = UIColor.white.withAlphaComponent(0.12).cgColor
            let title = M7Style.label(def.name.uppercased(), size: 12.5, weight: .heavy, color: .white)
            let subtitle = M7Style.label("", size: 9, weight: .medium, color: M7Style.secondaryText, lines: 2)
            let ammo = M7Style.label("", size: 12, weight: .heavy, color: M7Style.gold, mono: true, alignment: .right)
            let button = M7Style.button("EQUIP", accent: M7Style.cyan, height: 32, width: 88)
            let left = UIStackView(arrangedSubviews: [title, subtitle])
            left.axis = .vertical
            left.alignment = .leading
            left.spacing = 2
            let right = UIStackView(arrangedSubviews: [ammo, button])
            right.axis = .vertical
            right.alignment = .trailing
            right.spacing = 5
            let rowStack = UIStackView(arrangedSubviews: [left, right])
            rowStack.translatesAutoresizingMaskIntoConstraints = false
            rowStack.axis = .horizontal
            rowStack.alignment = .center
            rowStack.spacing = 10
            row.addSubview(rowStack)
            NSLayoutConstraint.activate([
                rowStack.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 12),
                rowStack.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -12),
                rowStack.topAnchor.constraint(equalTo: row.topAnchor, constant: 9),
                rowStack.bottomAnchor.constraint(equalTo: row.bottomAnchor, constant: -9)
            ])
            button.addAction(UIAction { [weak self] _ in
                guard let self = self else { return }
                let message = self.onEquipWeapon?(def.id) ?? ""
                if !message.isEmpty { self.onMessage?(message) }
            }, for: .touchUpInside)
            cards.append((def.id, title, subtitle, ammo, button))
            rows.append(row)
        }
        rows.append(UIView())
        let stack = UIStackView(arrangedSubviews: rows)
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 9
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -4)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(stats: WorldStats) {
        lastStats = stats
        var equippedGun: WeaponHudState? = nil
        for card in cards {
            guard let state = stats.m13Weapons.first(where: { $0.id == card.id }) else { continue }
            card.title.textColor = state.owned ? .white : M7Style.secondaryText
            card.ammo.text = state.owned ? state.ammoText : "NOT OWNED"
            card.ammo.textColor = state.owned ? (state.equipped ? M7Style.cyan : M7Style.gold) : M7Style.secondaryText
            if state.equipped {
                equippedGun = state
                card.subtitle.text = "\(state.ammoText) · EQUIPPED · ammo box $\(state.ammoBoxPrice) / \(state.ammoBoxAmount)"
            } else if state.owned {
                card.subtitle.text = "\(state.ammoText) · owned · ammo box $\(state.ammoBoxPrice) / \(state.ammoBoxAmount)"
            } else {
                card.subtitle.text = "Buy at Palms Hardware for $\(state.price). Ammo box $\(state.ammoBoxPrice) / \(state.ammoBoxAmount)."
            }
            card.button.setTitle(state.equipped ? "EQUIPPED" : (state.owned ? "EQUIP" : "LOCKED"), for: .normal)
            card.button.isEnabled = state.owned && !state.equipped
            card.button.alpha = card.button.isEnabled ? 1.0 : 0.45
        }
        if let gun = equippedGun {
            let def = WeaponCatalog.definition(for: gun.id)
            reloadButton.isEnabled = gun.magazine < def.magazineSize && gun.reserve > 0 && stats.m13ReloadProgress <= 0.0
            reloadButton.alpha = reloadButton.isEnabled ? 1.0 : 0.42
        } else {
            reloadButton.isEnabled = false
            reloadButton.alpha = 0.42
        }
    }
}
