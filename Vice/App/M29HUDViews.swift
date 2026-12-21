import UIKit

// M30 HUD views: original @3x PNG access, rebuilt CAR DAMAGE card with
// worst-zone highlight, responsive safe-area pause/settings panels and the
// main menu. Geometry comes from M30HUDLayout so the app and snapshots agree.

enum M29UIAssets {
    static func image(_ name: String) -> UIImage? {
        if let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "M29Assets/source"),
           let image = UIImage(contentsOfFile: url.path) {
            return image
        }
        if let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "M29Assets"),
           let image = UIImage(contentsOfFile: url.path) {
            return image
        }
        return UIImage(named: name)
    }
}

private func m30ZoneColor(_ value: Float) -> UIColor {
    switch M30DamageRules.band(value) {
    case 3: return UIColor(red: 1.0, green: 0.28, blue: 0.24, alpha: 1)
    case 2: return UIColor(red: 1.0, green: 0.62, blue: 0.18, alpha: 1)
    case 1: return UIColor(red: 1.0, green: 0.78, blue: 0.22, alpha: 1)
    default: return UIColor(red: 0.30, green: 0.90, blue: 0.55, alpha: 1)
    }
}

final class M29ZoneDiagramView: UIView {
    var zones = M29DamageZones() {
        didSet { setNeedsDisplay() }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let b = bounds
        guard b.width > 10, b.height > 10 else { return }
        let body = UIBezierPath(roundedRect: b.insetBy(dx: 1, dy: 1), cornerRadius: 10)
        UIColor(red: 0.08, green: 0.10, blue: 0.15, alpha: 0.96).setFill()
        body.fill()
        UIColor(white: 1.0, alpha: 0.32).setStroke()
        body.lineWidth = 1.0
        body.stroke()

        let front = CGRect(x: b.minX + 15, y: b.minY + 4, width: b.width - 30, height: 8)
        let rear = CGRect(x: b.minX + 15, y: b.maxY - 12, width: b.width - 30, height: 8)
        let left = CGRect(x: b.minX + 4, y: b.minY + 16, width: 8, height: b.height - 32)
        let right = CGRect(x: b.maxX - 12, y: b.minY + 16, width: 8, height: b.height - 32)
        let roof = CGRect(x: b.minX + 17, y: b.minY + 18, width: b.width - 34, height: b.height - 36)
        let parts: [(CGRect, Float, Int)] = [
            (front, zones.front, 0), (rear, zones.rear, 1), (left, zones.left, 2),
            (right, zones.right, 3), (roof, zones.roof, 4)
        ]
        for (r, v, idx) in parts {
            let path = UIBezierPath(roundedRect: r, cornerRadius: 3.2)
            m30ZoneColor(v).setFill()
            path.fill()
            if M30DamageRules.isHighlighted(zones, index: idx) {
                UIColor.white.withAlphaComponent(0.95).setStroke()
                path.lineWidth = 1.6
                path.stroke()
            }
        }
        UIColor(red: 0.03, green: 0.05, blue: 0.08, alpha: 0.72).setFill()
        UIBezierPath(roundedRect: CGRect(x: b.minX + 22, y: b.minY + 23, width: b.width - 44, height: 5), cornerRadius: 2).fill()
        UIBezierPath(roundedRect: CGRect(x: b.minX + 22, y: b.maxY - 28, width: b.width - 44, height: 5), cornerRadius: 2).fill()
        _ = ctx
    }
}

private final class M29ZoneRowView: UIView {
    private let dot = UIView()
    private let nameLabel = UILabel()
    private let valueLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.cornerRadius = 3.5
        layer.cornerCurve = .continuous
        dot.isUserInteractionEnabled = false
        nameLabel.font = UIFont.systemFont(ofSize: 8.0, weight: .heavy)
        nameLabel.textColor = UIColor(white: 1, alpha: 0.74)
        valueLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 8.0, weight: .heavy)
        valueLabel.textAlignment = .right
        addSubview(dot)
        addSubview(nameLabel)
        addSubview(valueLabel)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func update(name: String, value: Float, highlighted: Bool, color: UIColor) {
        nameLabel.text = name
        valueLabel.text = "\(Int((M30DamageRules.clamp(value) * 100).rounded()))%"
        backgroundColor = highlighted ? color.withAlphaComponent(0.26) : .clear
        layer.borderWidth = highlighted ? 0.8 : 0
        layer.borderColor = highlighted ? color.withAlphaComponent(0.85).cgColor : UIColor.clear.cgColor
        dot.backgroundColor = color
        nameLabel.textColor = highlighted ? .white : UIColor(white: 1, alpha: 0.74)
        valueLabel.textColor = highlighted ? .white : color
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        dot.frame = CGRect(x: 4, y: (bounds.height - 4.6) * 0.5, width: 4.6, height: 4.6)
        dot.layer.cornerRadius = 2.3
        nameLabel.frame = CGRect(x: 11, y: 0, width: 44, height: bounds.height)
        valueLabel.frame = CGRect(x: bounds.width - 36, y: 0, width: 33, height: bounds.height)
    }
}

final class M29VehicleHUDView: UIView {
    private let titleLabel = UILabel()
    private let speedLabel = UILabel()
    private let damageLabel = UILabel()
    private let damageWordLabel = UILabel()
    private let worstLabel = UILabel()
    private let diagram = M29ZoneDiagramView(frame: .zero)
    private let zoneRows: [M29ZoneRowView] = (0..<5).map { _ in M29ZoneRowView(frame: .zero) }
    private var lastDamage = -1
    private var lastSpeed = -1
    private let cardLayout = M30HUDLayout.damageCard

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        isUserInteractionEnabled = false
        isHidden = true
        backgroundColor = UIColor(red: 0.035, green: 0.045, blue: 0.085, alpha: 0.88)
        layer.cornerRadius = 15
        layer.cornerCurve = .continuous
        layer.borderWidth = 0.8
        layer.borderColor = UIColor.white.withAlphaComponent(0.24).cgColor
        clipsToBounds = true

        titleLabel.text = "CAR DAMAGE"
        titleLabel.font = UIFont.systemFont(ofSize: 9.6, weight: .heavy)
        titleLabel.textColor = UIColor(white: 1, alpha: 0.90)
        speedLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 9.6, weight: .heavy)
        speedLabel.textColor = .white
        speedLabel.textAlignment = .right
        speedLabel.text = "0 km/h"
        damageLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 19.5, weight: .black)
        damageLabel.textColor = UIColor(red: 0.30, green: 0.90, blue: 0.55, alpha: 1)
        damageLabel.text = "0%"
        damageWordLabel.text = "DAMAGE"
        damageWordLabel.font = UIFont.systemFont(ofSize: 7.6, weight: .heavy)
        damageWordLabel.textColor = UIColor(white: 1, alpha: 0.72)
        worstLabel.font = UIFont.systemFont(ofSize: 7.2, weight: .heavy)
        worstLabel.textColor = UIColor(white: 1, alpha: 0.72)
        worstLabel.textAlignment = .right
        worstLabel.text = "NO DAMAGE"
        for v in [titleLabel, speedLabel, damageLabel, damageWordLabel, worstLabel, diagram] {
            addSubview(v)
        }
        for row in zoneRows { addSubview(row) }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width
        // M30: card layout metrics are Float in shared M30Core; convert once
        // here so every CoreGraphics rect uses CGFloat.
        let L = cardLayout
        let padding = CGFloat(L.padding)
        let titleY = CGFloat(L.titleY)
        let damageY = CGFloat(L.damageY)
        let worstY = CGFloat(L.worstY)
        let rowHeight = CGFloat(L.rowHeight)
        titleLabel.frame = CGRect(x: padding, y: titleY, width: 96, height: 12)
        speedLabel.frame = CGRect(x: w - padding - 92, y: titleY, width: 92, height: 12)
        damageLabel.sizeToFit()
        damageLabel.frame.origin = CGPoint(x: padding, y: damageY - 2)
        damageWordLabel.sizeToFit()
        damageWordLabel.frame.origin = CGPoint(
            x: min(damageLabel.frame.maxX + 4, w - padding - 84),
            y: worstY + 3
        )
        worstLabel.frame = CGRect(x: w - padding - 82, y: worstY, width: 82, height: 11)
        diagram.frame = CGRect(
            x: CGFloat(L.diagramX), y: CGFloat(L.diagramY),
            width: CGFloat(L.diagramWidth), height: CGFloat(L.diagramHeight)
        )
        for (i, row) in zoneRows.enumerated() {
            row.frame = CGRect(
                x: CGFloat(L.labelX), y: CGFloat(L.labelY) + CGFloat(i) * rowHeight,
                width: CGFloat(L.labelWidth), height: rowHeight - 1
            )
        }
    }

    func update(stats: WorldStats) {
        let speed = Int(stats.carSpeedKmh.rounded())
        if speed != lastSpeed {
            lastSpeed = speed
            speedLabel.text = "\(speed) km/h"
        }
        let pct = M30DamageRules.damagePercent(stats.carDamage)
        if pct != lastDamage {
            lastDamage = pct
            damageLabel.text = "\(pct)%"
            damageLabel.textColor = m30ZoneColor(stats.carDamage)
            setNeedsLayout()
        }
        let zones = stats.carDamageZones
        let worstName = M30DamageRules.worstZoneName(zones)
        worstLabel.text = worstName == "NONE" ? "NO DAMAGE" : "WORST · \(worstName)"
        worstLabel.textColor = worstName == "NONE" ? UIColor(white: 1, alpha: 0.72) : m30ZoneColor(zones.worst)
        diagram.zones = zones
        for i in 0..<5 {
            let v = zones.zoneValue(i)
            zoneRows[i].update(
                name: M29DamageZones.zoneNames[i], value: v,
                highlighted: M30DamageRules.isHighlighted(zones, index: i),
                color: m30ZoneColor(v)
            )
        }
    }
}

final class M29PauseMenuView: UIView {
    var onResume: (() -> Void)?
    var onOpenSettings: (() -> Void)?
    var onBack: (() -> Void)?
    var onMainMenu: (() -> Void)?
    var onQualityChanged: ((GraphicsQuality) -> Void)?
    var onAudioChanged: ((AudioSettings) -> Void)?
    var onControlsChanged: ((ControlSettings) -> Void)?

    private let dim = UIView(frame: .zero)
    private let menuCard = UIView(frame: .zero)
    private let settingsCard = UIView(frame: .zero)
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let settingsTitle = UILabel()
    private let qualityControl = UISegmentedControl(items: GraphicsQuality.allCases.map { $0.title })
    private let masterSlider = UISlider()
    private let musicSlider = UISlider()
    private let sfxSlider = UISlider()
    private let sensitivitySlider = UISlider()
    private let hudScaleSlider = UISlider()
    // M33: labelled ON/OFF switch so the state is readable without colour alone.
    private let leftHandedSwitch = M33SwitchControl()
    private let invertSwitch = M33SwitchControl()
    private var audio = AudioSettings()
    private var controls = ControlSettings()
    private var state: M29PauseState = .closed
    private var menuWidth: NSLayoutConstraint!
    private var menuHeight: NSLayoutConstraint!
    private var settingsWidth: NSLayoutConstraint!
    private var settingsHeight: NSLayoutConstraint!

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        isHidden = true
        backgroundColor = .clear

        dim.translatesAutoresizingMaskIntoConstraints = false
        dim.backgroundColor = UIColor(red: 0.01, green: 0.015, blue: 0.03, alpha: 0.74)
        addSubview(dim)
        configureCard(menuCard)
        configureCard(settingsCard)
        addSubview(menuCard)
        addSubview(settingsCard)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.text = "PAUSED"
        titleLabel.font = UIFont.systemFont(ofSize: 25, weight: .black)
        titleLabel.textColor = .white
        menuCard.addSubview(titleLabel)
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        subtitleLabel.text = "VICE · MARISOL"
        subtitleLabel.font = UIFont.systemFont(ofSize: 10, weight: .heavy)
        subtitleLabel.textColor = UIColor(red: 0.22, green: 0.88, blue: 0.96, alpha: 1)
        menuCard.addSubview(subtitleLabel)

        let resume = makeButton("RESUME", color: UIColor(red: 0.30, green: 0.95, blue: 0.66, alpha: 1), action: #selector(resumeTapped))
        resume.accessibilityIdentifier = "pause_resume"
        let settings = makeButton("SETTINGS", color: UIColor(red: 0.22, green: 0.88, blue: 0.96, alpha: 1), action: #selector(settingsTapped))
        settings.accessibilityIdentifier = "pause_settings"
        let mainMenu = makeButton("MAIN MENU", color: UIColor(red: 1.0, green: 0.36, blue: 0.30, alpha: 1), action: #selector(mainMenuTapped))
        mainMenu.accessibilityIdentifier = "pause_main_menu"
        let menuStack = UIStackView(arrangedSubviews: [resume, settings, mainMenu])
        menuStack.translatesAutoresizingMaskIntoConstraints = false
        menuStack.axis = .vertical
        menuStack.spacing = 10
        menuStack.distribution = .fillEqually
        menuCard.addSubview(menuStack)

        settingsTitle.translatesAutoresizingMaskIntoConstraints = false
        settingsTitle.text = "SETTINGS"
        settingsTitle.font = UIFont.systemFont(ofSize: 21, weight: .black)
        settingsTitle.textColor = .white
        settingsTitle.heightAnchor.constraint(equalToConstant: 24).isActive = true
        settingsCard.addSubview(settingsTitle)

        qualityControl.translatesAutoresizingMaskIntoConstraints = false
        qualityControl.selectedSegmentIndex = 2
        qualityControl.addTarget(self, action: #selector(qualityChanged), for: .valueChanged)
        qualityControl.heightAnchor.constraint(equalToConstant: 24).isActive = true
        qualityControl.accessibilityIdentifier = "settings_quality"

        let audioTitle = makeSection("AUDIO")
        let controlsTitle = makeSection("CONTROLS")
        let qualityTitle = makeSection("GRAPHICS QUALITY")
        audioTitle.heightAnchor.constraint(equalToConstant: 11).isActive = true
        controlsTitle.heightAnchor.constraint(equalToConstant: 11).isActive = true
        qualityTitle.heightAnchor.constraint(equalToConstant: 11).isActive = true

        configureSlider(masterSlider, minV: 0, maxV: 1, action: #selector(audioSliderChanged))
        configureSlider(musicSlider, minV: 0, maxV: 1, action: #selector(audioSliderChanged))
        configureSlider(sfxSlider, minV: 0, maxV: 1, action: #selector(audioSliderChanged))
        configureSlider(sensitivitySlider, minV: ControlSettings.lookSensitivityRange.lowerBound, maxV: ControlSettings.lookSensitivityRange.upperBound, action: #selector(controlSliderChanged))
        configureSlider(hudScaleSlider, minV: ControlSettings.hudScaleRange.lowerBound, maxV: ControlSettings.hudScaleRange.upperBound, action: #selector(controlSliderChanged))
        masterSlider.accessibilityIdentifier = "settings_master"
        musicSlider.accessibilityIdentifier = "settings_music"
        sfxSlider.accessibilityIdentifier = "settings_sfx"
        sensitivitySlider.accessibilityIdentifier = "settings_sensitivity"
        hudScaleSlider.accessibilityIdentifier = "settings_hud_scale"
        leftHandedSwitch.accessibilityIdentifier = "settings_left_handed"
        invertSwitch.accessibilityIdentifier = "settings_invert"

        for sw in [leftHandedSwitch, invertSwitch] {
            sw.addTarget(self, action: #selector(switchChanged), for: .valueChanged)
            sw.widthAnchor.constraint(equalToConstant: 62).isActive = true
            sw.heightAnchor.constraint(equalToConstant: 24).isActive = true
        }

        let masterCell = makeSliderCell("Master", masterSlider)
        let musicCell = makeSliderCell("Music", musicSlider)
        let sfxCell = makeSliderCell("SFX", sfxSlider)
        let sensitivityCell = makeSliderCell("Look sensitivity", sensitivitySlider)
        let hudScaleCell = makeSliderCell("HUD scale", hudScaleSlider)
        let audioRow1 = makePairRow(masterCell, musicCell, height: 29)
        let audioRow2 = makePairRow(sfxCell, UIView(), height: 29)
        let controlsRow = makePairRow(sensitivityCell, hudScaleCell, height: 29)
        let leftHandedRow = makeSwitchRow("Left-handed layout", leftHandedSwitch, height: 26)
        let invertRow = makeSwitchRow("Invert look", invertSwitch, height: 26)

        let back = makeButton("BACK", color: UIColor(red: 0.22, green: 0.88, blue: 0.96, alpha: 1), action: #selector(backTapped))
        back.accessibilityIdentifier = "settings_back"
        let resume2 = makeButton("RESUME", color: UIColor(red: 0.30, green: 0.95, blue: 0.66, alpha: 1), action: #selector(resumeTapped))
        resume2.accessibilityIdentifier = "settings_resume"
        let bottomStack = UIStackView(arrangedSubviews: [back, resume2])
        bottomStack.axis = .horizontal
        bottomStack.spacing = 8
        bottomStack.distribution = .fillEqually
        bottomStack.heightAnchor.constraint(equalToConstant: 36).isActive = true
        for b in [back, resume2] { b.titleLabel?.font = UIFont.systemFont(ofSize: 11.5, weight: .heavy) }

        let spacer = UIView()
        spacer.setContentHuggingPriority(.defaultLow, for: .vertical)
        spacer.heightAnchor.constraint(greaterThanOrEqualToConstant: 4).isActive = true
        let settingsStack = UIStackView(arrangedSubviews: [
            settingsTitle, qualityTitle, qualityControl, audioTitle, audioRow1, audioRow2,
            controlsTitle, controlsRow, leftHandedRow, invertRow, spacer, bottomStack
        ])
        settingsStack.translatesAutoresizingMaskIntoConstraints = false
        settingsStack.axis = .vertical
        settingsStack.alignment = .fill
        settingsStack.spacing = 0
        settingsStack.setCustomSpacing(8, after: settingsTitle)
        settingsStack.setCustomSpacing(3, after: qualityTitle)
        settingsStack.setCustomSpacing(7, after: qualityControl)
        settingsStack.setCustomSpacing(3, after: audioTitle)
        settingsStack.setCustomSpacing(2, after: audioRow1)
        settingsStack.setCustomSpacing(7, after: audioRow2)
        settingsStack.setCustomSpacing(3, after: controlsTitle)
        settingsStack.setCustomSpacing(3, after: controlsRow)
        settingsStack.setCustomSpacing(8, after: invertRow)
        settingsCard.addSubview(settingsStack)

        menuWidth = menuCard.widthAnchor.constraint(equalToConstant: CGFloat(M30HUDLayout.pausePanelWidth))
        menuHeight = menuCard.heightAnchor.constraint(equalToConstant: CGFloat(M30HUDLayout.pausePanelHeight))
        settingsWidth = settingsCard.widthAnchor.constraint(equalToConstant: CGFloat(M30HUDLayout.settingsWidth))
        settingsHeight = settingsCard.heightAnchor.constraint(equalToConstant: CGFloat(M30HUDLayout.settingsHeight))
        viceActivateConstraints([
            dim.leadingAnchor.constraint(equalTo: leadingAnchor), dim.trailingAnchor.constraint(equalTo: trailingAnchor),
            dim.topAnchor.constraint(equalTo: topAnchor), dim.bottomAnchor.constraint(equalTo: bottomAnchor),

            menuCard.centerXAnchor.constraint(equalTo: safeAreaLayoutGuide.centerXAnchor),
            menuCard.centerYAnchor.constraint(equalTo: safeAreaLayoutGuide.centerYAnchor),
            menuWidth, menuHeight,
            titleLabel.topAnchor.constraint(equalTo: menuCard.topAnchor, constant: 16),
            titleLabel.leadingAnchor.constraint(equalTo: menuCard.leadingAnchor, constant: 20),
            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 2),
            subtitleLabel.leadingAnchor.constraint(equalTo: menuCard.leadingAnchor, constant: 21),
            menuStack.topAnchor.constraint(equalTo: subtitleLabel.bottomAnchor, constant: 14),
            menuStack.leadingAnchor.constraint(equalTo: menuCard.leadingAnchor, constant: 20),
            menuStack.trailingAnchor.constraint(equalTo: menuCard.trailingAnchor, constant: -20),
            menuStack.bottomAnchor.constraint(equalTo: menuCard.bottomAnchor, constant: -18),

            settingsCard.centerXAnchor.constraint(equalTo: safeAreaLayoutGuide.centerXAnchor),
            settingsCard.centerYAnchor.constraint(equalTo: safeAreaLayoutGuide.centerYAnchor),
            settingsWidth, settingsHeight,
            settingsStack.topAnchor.constraint(equalTo: settingsCard.topAnchor, constant: 10),
            settingsStack.leadingAnchor.constraint(equalTo: settingsCard.leadingAnchor, constant: 16),
            settingsStack.trailingAnchor.constraint(equalTo: settingsCard.trailingAnchor, constant: -16),
            settingsStack.bottomAnchor.constraint(equalTo: settingsCard.bottomAnchor, constant: -12)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let insets = safeAreaInsets
        let safeW = bounds.width - insets.left - insets.right
        let safeH = bounds.height - insets.top - insets.bottom
        guard safeW > 1, safeH > 1 else { return }
        let mw = min(CGFloat(M30HUDLayout.pausePanelWidth), max(safeW - 24, 200))
        let mh = min(CGFloat(M30HUDLayout.pausePanelHeight), max(safeH - 16, 160))
        let sw = min(CGFloat(M30HUDLayout.settingsWidth), max(safeW - 24, 200))
        let sh = min(CGFloat(M30HUDLayout.settingsHeight), max(safeH - 16, 160))
        if abs(menuWidth.constant - mw) > 0.5 { menuWidth.constant = mw }
        if abs(menuHeight.constant - mh) > 0.5 { menuHeight.constant = mh }
        if abs(settingsWidth.constant - sw) > 0.5 { settingsWidth.constant = sw }
        if abs(settingsHeight.constant - sh) > 0.5 { settingsHeight.constant = sh }
    }

    private func configureCard(_ card: UIView) {
        card.translatesAutoresizingMaskIntoConstraints = false
        card.backgroundColor = UIColor(red: 0.040, green: 0.052, blue: 0.095, alpha: 0.97)
        card.layer.cornerRadius = 24
        card.layer.cornerCurve = .continuous
        card.clipsToBounds = true
        card.layer.borderWidth = 0.8
        card.layer.borderColor = UIColor.white.withAlphaComponent(0.28).cgColor
    }

    private func makeButton(_ title: String, color: UIColor, action: Selector) -> UIButton {
        let button = UIButton(type: .custom)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.setTitle(title, for: .normal)
        button.setTitleColor(.white, for: .normal)
        button.titleLabel?.font = UIFont.systemFont(ofSize: 13, weight: .heavy)
        button.backgroundColor = UIColor(red: 0.06, green: 0.08, blue: 0.14, alpha: 0.86)
        button.layer.cornerRadius = 14
        button.layer.cornerCurve = .continuous
        button.layer.borderWidth = 1.2
        button.layer.borderColor = color.withAlphaComponent(0.85).cgColor
        button.addTarget(self, action: action, for: .touchUpInside)
        return button
    }

    private func makeSection(_ text: String) -> UILabel {
        let label = UILabel()
        label.translatesAutoresizingMaskIntoConstraints = false
        label.text = text
        label.font = UIFont.systemFont(ofSize: 8.6, weight: .heavy)
        label.textColor = UIColor(red: 0.22, green: 0.88, blue: 0.96, alpha: 1)
        return label
    }

    private func configureSlider(_ slider: UISlider, minV: Float, maxV: Float, action: Selector) {
        slider.translatesAutoresizingMaskIntoConstraints = false
        slider.minimumValue = minV
        slider.maximumValue = maxV
        slider.heightAnchor.constraint(equalToConstant: 18).isActive = true
        slider.addTarget(self, action: action, for: .valueChanged)
    }

    private func makeSliderCell(_ title: String, _ slider: UISlider) -> UIView {
        let label = UILabel()
        label.translatesAutoresizingMaskIntoConstraints = false
        label.text = title
        label.font = UIFont.systemFont(ofSize: 8.6, weight: .semibold)
        label.textColor = UIColor(white: 1.0, alpha: 0.82)
        label.heightAnchor.constraint(equalToConstant: 9).isActive = true
        let stack = UIStackView(arrangedSubviews: [label, slider])
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 2
        return stack
    }

    private func makePairRow(_ left: UIView, _ right: UIView, height: CGFloat) -> UIStackView {
        left.translatesAutoresizingMaskIntoConstraints = false
        right.translatesAutoresizingMaskIntoConstraints = false
        let row = UIStackView(arrangedSubviews: [left, right])
        row.axis = .horizontal
        row.alignment = .fill
        row.distribution = .fillEqually
        row.spacing = 10
        row.heightAnchor.constraint(equalToConstant: height).isActive = true
        return row
    }

    private func makeSwitchRow(_ title: String, _ toggle: M33SwitchControl, height: CGFloat) -> UIStackView {
        let label = UILabel()
        label.translatesAutoresizingMaskIntoConstraints = false
        label.text = title
        label.font = UIFont.systemFont(ofSize: 10.5, weight: .semibold)
        label.textColor = UIColor(white: 1.0, alpha: 0.88)
        let spacer = UIView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let row = UIStackView(arrangedSubviews: [label, spacer, toggle])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 8
        row.heightAnchor.constraint(equalToConstant: height).isActive = true
        return row
    }

    func show(state: M29PauseState, settings: RenderSettings, audio: AudioSettings, controls: ControlSettings) {
        self.state = state
        self.audio = audio
        self.controls = controls
        isHidden = false
        qualityControl.selectedSegmentIndex = GraphicsQuality.allCases.firstIndex(of: settings.quality) ?? 2
        masterSlider.value = audio.master
        musicSlider.value = audio.music
        sfxSlider.value = audio.sfx
        sensitivitySlider.value = controls.lookSensitivity
        hudScaleSlider.value = controls.hudScale
        leftHandedSwitch.isOn = controls.leftHanded
        invertSwitch.isOn = controls.invertLook
        applyState()
        setNeedsLayout()
    }

    func setState(_ state: M29PauseState) {
        self.state = state
        applyState()
        setNeedsLayout()
    }

    private func applyState() {
        menuCard.isHidden = state != .menu
        settingsCard.isHidden = state != .settings
        dim.isHidden = state == .closed
        isHidden = state == .closed
    }

    @objc private func resumeTapped() { onResume?() }
    @objc private func settingsTapped() { onOpenSettings?() }
    @objc private func backTapped() { onBack?() }
    @objc private func mainMenuTapped() { onMainMenu?() }

    @objc private func qualityChanged() {
        let all = GraphicsQuality.allCases
        let index = min(max(qualityControl.selectedSegmentIndex, 0), all.count - 1)
        onQualityChanged?(all[index])
    }

    @objc private func audioSliderChanged() {
        audio.master = masterSlider.value
        audio.music = musicSlider.value
        audio.sfx = sfxSlider.value
        onAudioChanged?(audio.clamped())
    }

    @objc private func controlSliderChanged() {
        controls.lookSensitivity = sensitivitySlider.value
        controls.hudScale = hudScaleSlider.value
        onControlsChanged?(controls.clamped())
    }

    @objc private func switchChanged() {
        controls.leftHanded = leftHandedSwitch.isOn
        controls.invertLook = invertSwitch.isOn
        onControlsChanged?(controls.clamped())
    }
}

/// M33 labelled pill switch. Shows ON/OFF text and moves a white knob, so the
/// state stays clear in screenshots and for colour-blind players.
final class M33SwitchControl: UIControl {
    var isOn: Bool = false {
        didSet { applyState() }
    }
    private let stateLabel = UILabel()
    private let knob = UIView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        layer.cornerRadius = 12
        layer.cornerCurve = .continuous
        layer.borderWidth = 1
        clipsToBounds = true
        stateLabel.font = UIFont.systemFont(ofSize: 8.6, weight: .heavy)
        stateLabel.textAlignment = .center
        stateLabel.isUserInteractionEnabled = false
        knob.backgroundColor = .white
        knob.layer.cornerRadius = 9
        knob.isUserInteractionEnabled = false
        addSubview(stateLabel)
        addSubview(knob)
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
        isAccessibilityElement = true
        accessibilityTraits = .button
        applyState()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var intrinsicContentSize: CGSize {
        CGSize(width: 68, height: 26)
    }

    private func applyState() {
        let onColor = UIColor(red: 0.22, green: 0.88, blue: 0.96, alpha: 1)
        let offColor = UIColor(red: 0.12, green: 0.14, blue: 0.20, alpha: 0.98)
        backgroundColor = isOn ? onColor : offColor
        layer.borderColor = (isOn ? onColor : UIColor.white.withAlphaComponent(0.28)).cgColor
        stateLabel.text = isOn ? "ON" : "OFF"
        stateLabel.textColor = isOn ? UIColor(red: 0.03, green: 0.07, blue: 0.12, alpha: 1) : .white
        accessibilityLabel = isOn ? "On" : "Off"
        accessibilityValue = isOn ? "On" : "Off"
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let h = bounds.height
        let w = bounds.width
        stateLabel.frame = CGRect(x: isOn ? 8 : w - 42, y: 0, width: 34, height: h)
        knob.frame = CGRect(x: isOn ? w - 22 : 3, y: (h - 18) * 0.5, width: 18, height: 18)
    }

    @objc private func tapped() {
        isOn.toggle()
        sendActions(for: .valueChanged)
    }
}

final class M29MainMenuView: UIView {
    var onContinue: (() -> Void)?
    var onSettings: (() -> Void)?

    private let dim = UIView(frame: .zero)
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        isHidden = true
        backgroundColor = .clear
        dim.translatesAutoresizingMaskIntoConstraints = false
        dim.backgroundColor = UIColor(red: 0.01, green: 0.015, blue: 0.03, alpha: 0.82)
        addSubview(dim)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.text = "VICE"
        titleLabel.font = UIFont.systemFont(ofSize: 68, weight: .black)
        titleLabel.textColor = UIColor(red: 0.22, green: 0.88, blue: 0.96, alpha: 1)
        titleLabel.textAlignment = .center
        titleLabel.adjustsFontSizeToFitWidth = true
        titleLabel.minimumScaleFactor = 0.7
        titleLabel.numberOfLines = 1
        addSubview(titleLabel)
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        subtitleLabel.text = "MARISOL"
        subtitleLabel.font = UIFont.systemFont(ofSize: 17, weight: .heavy)
        subtitleLabel.textColor = UIColor(red: 1.0, green: 0.78, blue: 0.22, alpha: 1)
        subtitleLabel.textAlignment = .center
        addSubview(subtitleLabel)

        let cont = makeButton("CONTINUE", color: UIColor(red: 0.30, green: 0.95, blue: 0.66, alpha: 1), action: #selector(continueTapped))
        cont.accessibilityIdentifier = "main_continue"
        let settings = makeButton("SETTINGS", color: UIColor(red: 0.22, green: 0.88, blue: 0.96, alpha: 1), action: #selector(settingsTapped))
        settings.accessibilityIdentifier = "main_settings"
        let stack = UIStackView(arrangedSubviews: [cont, settings])
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.spacing = 12
        stack.distribution = .fillEqually
        // M37: logo and buttons live in one vertical stack with a real gap, so
        // the title can never sit on top of CONTINUE or SETTINGS.
        let logoStack = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        logoStack.translatesAutoresizingMaskIntoConstraints = false
        logoStack.axis = .vertical
        logoStack.alignment = .center
        logoStack.spacing = -2
        let root = UIStackView(arrangedSubviews: [logoStack, stack])
        root.translatesAutoresizingMaskIntoConstraints = false
        root.axis = .vertical
        root.alignment = .center
        root.spacing = 26
        addSubview(root)

        viceActivateConstraints([
            dim.leadingAnchor.constraint(equalTo: leadingAnchor), dim.trailingAnchor.constraint(equalTo: trailingAnchor),
            dim.topAnchor.constraint(equalTo: topAnchor), dim.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.widthAnchor.constraint(equalToConstant: 280),
            stack.heightAnchor.constraint(equalToConstant: 116),
            root.centerXAnchor.constraint(equalTo: safeAreaLayoutGuide.centerXAnchor),
            root.centerYAnchor.constraint(equalTo: safeAreaLayoutGuide.centerYAnchor, constant: -6),
            root.leadingAnchor.constraint(greaterThanOrEqualTo: safeAreaLayoutGuide.leadingAnchor, constant: 24),
            root.trailingAnchor.constraint(lessThanOrEqualTo: safeAreaLayoutGuide.trailingAnchor, constant: -24),
            root.topAnchor.constraint(greaterThanOrEqualTo: safeAreaLayoutGuide.topAnchor, constant: 10),
            root.bottomAnchor.constraint(lessThanOrEqualTo: safeAreaLayoutGuide.bottomAnchor, constant: -10)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func makeButton(_ title: String, color: UIColor, action: Selector) -> UIButton {
        let button = UIButton(type: .custom)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.setTitle(title, for: .normal)
        button.setTitleColor(.white, for: .normal)
        button.titleLabel?.font = UIFont.systemFont(ofSize: 15, weight: .heavy)
        button.backgroundColor = UIColor(red: 0.06, green: 0.08, blue: 0.14, alpha: 0.88)
        button.layer.cornerRadius = 16
        button.layer.cornerCurve = .continuous
        button.layer.borderWidth = 1.2
        button.layer.borderColor = color.withAlphaComponent(0.85).cgColor
        button.addTarget(self, action: action, for: .touchUpInside)
        return button
    }

    @objc private func continueTapped() { onContinue?() }
    @objc private func settingsTapped() { onSettings?() }
}
