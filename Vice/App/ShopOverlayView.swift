import UIKit

// M7 shop panel. Opens when the player presses USE near a promenade
// storefront. The renderer is paused behind it. Each shop shows a compact
// list of real items, prices and actions.

final class ShopOverlayView: UIView {
    var onClose: (() -> Void)?
    var onBuyOutfit: ((String) -> String)?
    var onEquipOutfit: ((String?) -> String)?
    var onBuyCar: ((CarKind) -> String)?
    var onSpawnCar: ((CarKind) -> String)?
    var onRepair: (() -> String)?
    var onBuyPryBar: (() -> String)?
    var onRobCounter: (() -> String)?
    var onBuyWeapon: ((WeaponID) -> String)?
    var onBuyWeaponAmmo: ((WeaponID) -> String)?

    private let dimView = UIView()
    private let card = M7GlassCardView(frame: .zero, style: .systemMaterialDark)
    private let titleLabel = M7Style.label("", size: 19, weight: .heavy, color: .white)
    private let taglineLabel = M7Style.label("", size: 10, weight: .medium, color: M7Style.secondaryText)
    private let balanceLabel = M7Style.label("", size: 11, weight: .heavy, color: M7Style.mint, mono: true, alignment: .right)
    private let closeButton = M7Style.button("CLOSE", accent: .white, height: 32, width: 78)
    private let statusLabel = M7Style.label("", size: 11, weight: .semibold, color: M7Style.secondaryText, lines: 2)
    private let scrollView = UIScrollView()
    private let rowsStack = UIStackView()

    private var currentShop: ShopDefinition?
    private var lastStats: WorldStats?
    private var statusWorkItem: DispatchWorkItem?

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        isHidden = true
        alpha = 1.0
        backgroundColor = .clear

        dimView.translatesAutoresizingMaskIntoConstraints = false
        dimView.backgroundColor = UIColor.black.withAlphaComponent(0.42)
        addSubview(dimView)
        let tap = UITapGestureRecognizer(target: self, action: #selector(backdropTapped))
        dimView.addGestureRecognizer(tap)

        card.cornerRadius = 28
        addSubview(card)

        let titleStack = UIStackView(arrangedSubviews: [titleLabel, taglineLabel])
        titleStack.axis = .vertical
        titleStack.alignment = .leading
        titleStack.spacing = 2

        let rightStack = UIStackView(arrangedSubviews: [balanceLabel, closeButton])
        rightStack.axis = .horizontal
        rightStack.alignment = .center
        rightStack.spacing = 10
        balanceLabel.setContentHuggingPriority(.required, for: .horizontal)

        let header = UIStackView(arrangedSubviews: [titleStack, rightStack])
        header.translatesAutoresizingMaskIntoConstraints = false
        header.axis = .horizontal
        header.alignment = .center
        header.spacing = 12
        card.addSubview(header)
        card.addSubview(statusLabel)

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.showsVerticalScrollIndicator = true
        scrollView.alwaysBounceVertical = true
        scrollView.backgroundColor = .clear
        card.addSubview(scrollView)
        rowsStack.translatesAutoresizingMaskIntoConstraints = false
        rowsStack.axis = .vertical
        rowsStack.alignment = .fill
        rowsStack.spacing = 7
        scrollView.addSubview(rowsStack)

        NSLayoutConstraint.activate([
            dimView.leadingAnchor.constraint(equalTo: leadingAnchor),
            dimView.trailingAnchor.constraint(equalTo: trailingAnchor),
            dimView.topAnchor.constraint(equalTo: topAnchor),
            dimView.bottomAnchor.constraint(equalTo: bottomAnchor),

            card.centerXAnchor.constraint(equalTo: centerXAnchor),
            card.widthAnchor.constraint(lessThanOrEqualToConstant: 640),
            card.leadingAnchor.constraint(greaterThanOrEqualTo: safeAreaLayoutGuide.leadingAnchor, constant: 20),
            card.trailingAnchor.constraint(lessThanOrEqualTo: safeAreaLayoutGuide.trailingAnchor, constant: -20),
            card.topAnchor.constraint(equalTo: safeAreaLayoutGuide.topAnchor, constant: 8),
            card.bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor, constant: -8),

            header.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 18),
            header.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -18),
            header.topAnchor.constraint(equalTo: card.topAnchor, constant: 12),

            statusLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 20),
            statusLabel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -20),
            statusLabel.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 5),
            statusLabel.heightAnchor.constraint(greaterThanOrEqualToConstant: 15),

            scrollView.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            scrollView.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
            scrollView.topAnchor.constraint(equalTo: statusLabel.bottomAnchor, constant: 4),
            scrollView.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -12),

            rowsStack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            rowsStack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            rowsStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            rowsStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            rowsStack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor)
        ])
        let preferredWidth = card.widthAnchor.constraint(equalToConstant: 630)
        preferredWidth.priority = .defaultHigh
        preferredWidth.isActive = true

        closeButton.addAction(UIAction { [weak self] _ in
            self?.onClose?()
        }, for: .touchUpInside)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func backdropTapped() {
        onClose?()
    }

    func show(shop: ShopDefinition, stats: WorldStats) {
        currentShop = shop
        lastStats = stats
        statusLabel.text = idleMessage(for: shop.kind)
        statusLabel.textColor = M7Style.secondaryText
        rebuild()
        isHidden = false
        alpha = 0.0
        UIView.animate(withDuration: 0.18, delay: 0.0, options: [.curveEaseOut, .allowUserInteraction]) {
            self.alpha = 1.0
        }
    }

    func hide() {
        statusWorkItem?.cancel()
        statusWorkItem = nil
        isHidden = true
        alpha = 1.0
    }

    func refresh(stats: WorldStats) {
        guard !isHidden else { return }
        lastStats = stats
        rebuild()
    }

    private func idleMessage(for kind: ShopKind) -> String {
        switch kind {
        case .clothing: return "Buy an outfit to wear it. You can switch looks at any time."
        case .convenience: return "The register is watched. A robbery raises wanted stars."
        case .garage: return "Buy a car, park it near you, or repair your last driven car."
        case .hardware: return "Tools for the job. No firearms are sold here."
        }
    }

    private func setStatus(_ message: String, shopKind: ShopKind) {
        statusWorkItem?.cancel()
        let text = message.isEmpty ? idleMessage(for: shopKind) : message
        statusLabel.text = text
        statusLabel.textColor = statusLooksLikeFailure(message) ? M7Style.coral : M7Style.mint
        guard !message.isEmpty else {
            statusLabel.textColor = M7Style.secondaryText
            return
        }
        let work = DispatchWorkItem { [weak self] in
            guard let self = self, let shop = self.currentShop else { return }
            self.statusLabel.text = self.idleMessage(for: shop.kind)
            self.statusLabel.textColor = M7Style.secondaryText
        }
        statusWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.0, execute: work)
    }

    private func statusLooksLikeFailure(_ message: String) -> Bool {
        guard !message.isEmpty else { return false }
        let failureHints = [
            "Not enough", "costs $", "No ", "Move up", "Buy this", "does not need",
            "Wait ", "already own", "not for sale", "Step up", "Step onto", "No car"
        ]
        return failureHints.contains { message.contains($0) }
    }

    private func clearRows() {
        for view in rowsStack.arrangedSubviews {
            rowsStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
    }

    private func rebuild() {
        guard let shop = currentShop, let stats = lastStats else { return }
        titleLabel.text = shop.name
        taglineLabel.text = shop.tagline.uppercased()
        balanceLabel.text = "CASH \(HUDMoney.text(stats.cash))  ·  BANK \(HUDMoney.text(stats.bank))"
        clearRows()

        switch shop.kind {
        case .clothing:
            rebuildClothing(stats: stats)
        case .convenience:
            rebuildConvenience(stats: stats)
        case .garage:
            rebuildGarage(stats: stats)
        case .hardware:
            rebuildHardware(stats: stats)
        }
    }

    private func rebuildClothing(stats: WorldStats) {
        rowsStack.addArrangedSubview(makeInfo("Wear the default look for free, or buy one of three outfits."))
        let wearingDefault = stats.equippedOutfit == nil
        rowsStack.addArrangedSubview(makeRow(
            title: OutfitCatalog.defaultOutfitName,
            subtitle: "Original Marisol look: teal shirt, jeans and work boots.",
            price: "FREE",
            buttonTitle: wearingDefault ? "WEARING" : "WEAR",
            buttonEnabled: !wearingDefault,
            accent: M7Style.cyan
        ) { [weak self] in
            self?.onEquipOutfit?(nil) ?? ""
        })
        for outfit in OutfitCatalog.all {
            let owned = stats.ownedOutfits.contains(outfit.id)
            let equipped = stats.equippedOutfit == outfit.id
            let title: String
            let enabled: Bool
            if equipped {
                title = "WEARING"
                enabled = false
            } else if owned {
                title = "WEAR"
                enabled = true
            } else {
                title = "BUY \(HUDMoney.text(outfit.price))"
                enabled = true
            }
            rowsStack.addArrangedSubview(makeRow(
                title: outfit.name,
                subtitle: outfit.summary,
                price: HUDMoney.text(outfit.price),
                buttonTitle: title,
                buttonEnabled: enabled,
                accent: owned ? M7Style.cyan : M7Style.gold
            ) { [weak self] in
                guard let self = self else { return "" }
                if owned {
                    return self.onEquipOutfit?(outfit.id) ?? ""
                }
                return self.onBuyOutfit?(outfit.id) ?? ""
            })
        }
    }

    private func rebuildConvenience(stats: WorldStats) {
        let take = RobberyRules.baseCash + (stats.hasPryBar ? RobberyRules.pryBarBonus : 0)
        let cooling = stats.storeCooldown > 0.0
        let buttonTitle = cooling ? "WAIT \(Int(ceil(stats.storeCooldown)))s" : "ROB COUNTER"
        rowsStack.addArrangedSubview(makeInfo("Counter cash today: \(HUDMoney.text(take))\(stats.hasPryBar ? " (includes +$\(RobberyRules.pryBarBonus) pry bar bonus)" : "")."))
        rowsStack.addArrangedSubview(makeRow(
            title: "TIDE MART REGISTER",
            subtitle: "Take the cash. Wanted stars rise by two. Cash on hand is lost if you get busted; bank money is safe.",
            price: HUDMoney.text(take),
            buttonTitle: buttonTitle,
            buttonEnabled: !cooling,
            accent: M7Style.coral
        ) { [weak self] in
            self?.onRobCounter?() ?? ""
        })
        let tip = stats.hasPryBar
            ? "Pry bar equipped: every robbery pays $\(RobberyRules.pryBarBonus) more."
            : "Tip: a $35 pry bar from Palms Hardware adds $\(RobberyRules.pryBarBonus) to each robbery."
        rowsStack.addArrangedSubview(makeInfo(tip))
    }

    private func rebuildHardware(stats: WorldStats) {
        rowsStack.addArrangedSubview(makeInfo("Palms Hardware sells the Harbor 9 mm, the Palms Pump 12 and ammo boxes. No military gear."))
        let owned = stats.hasPryBar
        rowsStack.addArrangedSubview(makeRow(
            title: "Steel Pry Bar",
            subtitle: "Adds $\(RobberyRules.pryBarBonus) to every convenience store robbery. One-time buy.",
            price: HUDMoney.text(HardwareCatalog.pryBarPrice),
            buttonTitle: owned ? "OWNED" : "BUY \(HUDMoney.text(HardwareCatalog.pryBarPrice))",
            buttonEnabled: !owned,
            accent: owned ? M7Style.mint : M7Style.gold
        ) { [weak self] in
            self?.onBuyPryBar?() ?? ""
        })
        rowsStack.addArrangedSubview(makeInfo(owned ? "Pry bar is in your kit." : "Robbery base take $\(RobberyRules.baseCash). With a pry bar: $\(RobberyRules.baseCash + RobberyRules.pryBarBonus)."))
        for def in WeaponCatalog.forSale {
            let state = stats.m13Weapons.first(where: { $0.id == def.id })
            let isOwned = state?.owned ?? false
            let ammoText = state?.ammoText ?? "0 / 0"
            let kindText = def.pellets > 1 ? "Pump shotgun" : "9 mm sidearm"
            rowsStack.addArrangedSubview(makeRow(
                title: def.name,
                subtitle: isOwned
                    ? "Owned · ammo \(ammoText) · \(def.magazineSize)-round magazine. Ammo box: \(def.ammoBoxAmount) rounds."
                    : "\(kindText) · \(def.magazineSize)-round magazine · \(def.damage) damage per pellet. One full magazine comes with it.",
                price: HUDMoney.text(def.price),
                buttonTitle: isOwned ? "OWNED" : "BUY \(HUDMoney.text(def.price))",
                buttonEnabled: !isOwned,
                accent: isOwned ? M7Style.mint : M7Style.gold
            ) { [weak self] in
                self?.onBuyWeapon?(def.id) ?? ""
            })
            if isOwned {
                let reserve = state?.reserve ?? 0
                let isFull = reserve >= def.maxReserve
                rowsStack.addArrangedSubview(makeRow(
                    title: "\(def.name) Ammo Box",
                    subtitle: "\(def.ammoBoxAmount) rounds · reserve \(ammoText) · max \(def.maxReserve)",
                    price: HUDMoney.text(def.ammoBoxPrice),
                    buttonTitle: isFull ? "FULL" : "BUY AMMO",
                    buttonEnabled: !isFull,
                    accent: isFull ? M7Style.secondaryText : M7Style.cyan
                ) { [weak self] in
                    self?.onBuyWeaponAmmo?(def.id) ?? ""
                })
            } else {
                rowsStack.addArrangedSubview(makeInfo("Ammo box: $\(def.ammoBoxPrice) for \(def.ammoBoxAmount) rounds. Buy the \(def.name) first."))
            }
        }
    }

    private func rebuildGarage(stats: WorldStats) {
        let damage = stats.carDamage
        let damagePct = Int((min(max(damage, 0.0), 1.0) * 100.0).rounded())
        let needsRepair = damage > GarageCatalog.repairThreshold
        let repairSubtitle: String
        if let name = stats.garageCarName {
            repairSubtitle = needsRepair
                ? "\(name) · damage \(damagePct)%. Repairs restore full power."
                : "\(name) · no damage. Repairs cost nothing right now."
        } else {
            repairSubtitle = "No car on file yet. Drive a car, get out and come back."
        }
        rowsStack.addArrangedSubview(makeRow(
            title: "REPAIR CAR",
            subtitle: repairSubtitle,
            price: HUDMoney.text(GarageCatalog.repairCost),
            buttonTitle: needsRepair ? "REPAIR \(HUDMoney.text(GarageCatalog.repairCost))" : "NO REPAIR NEEDED",
            buttonEnabled: needsRepair,
            accent: needsRepair ? M7Style.gold : M7Style.secondaryText
        ) { [weak self] in
            self?.onRepair?() ?? ""
        })
        rowsStack.addArrangedSubview(makeInfo("Cars for sale. Owned cars can be spawned on the pavement near you."))
        for sale in GarageCatalog.carsForSale {
            let owned = stats.ownedCars.contains(sale.kind.rawValue)
            rowsStack.addArrangedSubview(makeRow(
                title: sale.name,
                subtitle: owned ? "\(sale.summary) · OWNED" : sale.summary,
                price: HUDMoney.text(sale.price),
                buttonTitle: owned ? "SPAWN NEAR YOU" : "BUY \(HUDMoney.text(sale.price))",
                buttonEnabled: true,
                accent: owned ? M7Style.cyan : M7Style.gold
            ) { [weak self] in
                guard let self = self else { return "" }
                if owned {
                    return self.onSpawnCar?(sale.kind) ?? ""
                }
                return self.onBuyCar?(sale.kind) ?? ""
            })
        }
    }

    private func makeInfo(_ text: String) -> UILabel {
        let label = M7Style.label(text, size: 10, weight: .medium, color: M7Style.secondaryText, lines: 2)
        return label
    }

    private func makeRow(
        title: String,
        subtitle: String,
        price: String,
        buttonTitle: String,
        buttonEnabled: Bool,
        accent: UIColor,
        action: @escaping () -> String
    ) -> UIView {
        let row = UIView()
        row.translatesAutoresizingMaskIntoConstraints = false
        row.backgroundColor = UIColor.white.withAlphaComponent(0.055)
        row.layer.cornerRadius = 13
        row.layer.cornerCurve = .continuous
        row.layer.borderWidth = 0.5
        row.layer.borderColor = UIColor.white.withAlphaComponent(0.12).cgColor

        let titleLabel = M7Style.label(title, size: 13, weight: .heavy, color: .white)
        let subtitleLabel = M7Style.label(subtitle, size: 9.5, weight: .medium, color: M7Style.secondaryText, lines: 2)
        subtitleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let leftStack = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        leftStack.axis = .vertical
        leftStack.alignment = .leading
        leftStack.spacing = 2

        let priceLabel = M7Style.label(price, size: 11, weight: .heavy, color: accent, mono: true, alignment: .right)
        priceLabel.setContentHuggingPriority(.required, for: .horizontal)
        priceLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        let button = M7Style.button(buttonTitle, accent: accent, height: 32, width: 126, filled: accent != M7Style.secondaryText)
        button.isEnabled = buttonEnabled
        button.addAction(UIAction { [weak self] _ in
            guard let self = self else { return }
            let message = action()
            if let shop = self.currentShop {
                self.setStatus(message, shopKind: shop.kind)
            }
        }, for: .touchUpInside)

        let rightStack = UIStackView(arrangedSubviews: [priceLabel, button])
        rightStack.axis = .horizontal
        rightStack.alignment = .center
        rightStack.spacing = 8
        rightStack.setContentHuggingPriority(.required, for: .horizontal)

        let rowStack = UIStackView(arrangedSubviews: [leftStack, rightStack])
        rowStack.translatesAutoresizingMaskIntoConstraints = false
        rowStack.axis = .horizontal
        rowStack.alignment = .center
        rowStack.spacing = 10
        row.addSubview(rowStack)
        NSLayoutConstraint.activate([
            rowStack.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 12),
            rowStack.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -10),
            rowStack.topAnchor.constraint(equalTo: row.topAnchor, constant: 7),
            rowStack.bottomAnchor.constraint(equalTo: row.bottomAnchor, constant: -7),
            row.heightAnchor.constraint(greaterThanOrEqualToConstant: 52)
        ])
        return row
    }
}
