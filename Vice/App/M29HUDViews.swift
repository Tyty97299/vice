import UIKit

// M29 HUD views: new @3x PNG art, bottom-right speed/damage card with the
// five-zone car diagram, pause menu, settings and main menu.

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

    private func color(for value: Float) -> UIColor {
        if value >= 0.65 { return UIColor(red: 1.0, green: 0.24, blue: 0.20, alpha: 1) }
        if value >= 0.30 { return UIColor(red: 1.0, green: 0.72, blue: 0.18, alpha: 1) }
        if value >= 0.08 { return UIColor(red: 1.0, green: 0.78, blue: 0.22, alpha: 1) }
        return UIColor(red: 0.26, green: 0.88, blue: 0.50, alpha: 1)
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let w = bounds.width
        let h = bounds.height
        guard w > 20, h > 20 else { return }
        let body = UIBezierPath(roundedRect: CGRect(x: 2, y: 2, width: w - 4, height: h - 4), cornerRadius: min(w, h) * 0.22)
        UIColor(red: 0.10, green: 0.12, blue: 0.17, alpha: 0.95).setFill()
        body.fill()
        let parts: [(CGRect, Float)] = [
            (CGRect(x: w * 0.16, y: 5, width: w * 0.68, height: h * 0.15), zones.front),
            (CGRect(x: w * 0.16, y: h * 0.80, width: w * 0.68, height: h * 0.15), zones.rear),
            (CGRect(x: 5, y: h * 0.22, width: w * 0.15, height: h * 0.56), zones.left),
            (CGRect(x: w * 0.80, y: h * 0.22, width: w * 0.15, height: h * 0.56), zones.right),
            (CGRect(x: w * 0.24, y: h * 0.24, width: w * 0.52, height: h * 0.52), zones.roof)
        ]
        for (r, v) in parts {
            color(for: v).setFill()
            UIBezierPath(roundedRect: r, cornerRadius: min(r.width, r.height) * 0.28).fill()
        }
        UIColor(white: 1.0, alpha: 0.35).setStroke()
        body.lineWidth = 1.2
        body.stroke()
        _ = ctx
    }
}

final class M29VehicleHUDView: UIView {
    private let card = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterialDark))
    private let speedLabel = UILabel()
    private let unitLabel = UILabel()
    private let nameLabel = UILabel()
    private let damageLabel = UILabel()
    private let diagram = M29ZoneDiagramView(frame: .zero)
    private let zoneLabels: [UILabel] = M29DamageZones.zoneNames.map { name in
        let label = UILabel()
        label.translatesAutoresizingMaskIntoConstraints = false
        label.font = UIFont.systemFont(ofSize: 8, weight: .heavy)
        label.textColor = UIColor(white: 1.0, alpha: 0.72)
        label.text = name
        return label
    }
    private var lastDamage = -1
    private var lastSpeed = -1

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        isUserInteractionEnabled = false
        isHidden = true
        card.translatesAutoresizingMaskIntoConstraints = false
        card.layer.cornerRadius = 18
        card.layer.cornerCurve = .continuous
        card.clipsToBounds = true
        card.layer.borderWidth = 0.6
        card.layer.borderColor = UIColor.white.withAlphaComponent(0.24).cgColor
        addSubview(card)

        speedLabel.translatesAutoresizingMaskIntoConstraints = false
        speedLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 30, weight: .black)
        speedLabel.textColor = .white
        speedLabel.text = "0"
        unitLabel.translatesAutoresizingMaskIntoConstraints = false
        unitLabel.font = UIFont.systemFont(ofSize: 11, weight: .bold)
        unitLabel.textColor = UIColor(white: 1.0, alpha: 0.68)
        unitLabel.text = "km/h"
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        nameLabel.font = UIFont.systemFont(ofSize: 9, weight: .heavy)
        nameLabel.textColor = UIColor(white: 1.0, alpha: 0.72)
        nameLabel.text = "MARISOL COUPE"
        damageLabel.translatesAutoresizingMaskIntoConstraints = false
        damageLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 13, weight: .black)
        damageLabel.textColor = UIColor(red: 0.30, green: 0.95, blue: 0.66, alpha: 1)
        damageLabel.text = "DMG 0%"
        diagram.translatesAutoresizingMaskIntoConstraints = false

        card.contentView.addSubview(speedLabel)
        card.contentView.addSubview(unitLabel)
        card.contentView.addSubview(nameLabel)
        card.contentView.addSubview(damageLabel)
        card.contentView.addSubview(diagram)
        let zoneStack = UIStackView(arrangedSubviews: zoneLabels)
        zoneStack.translatesAutoresizingMaskIntoConstraints = false
        zoneStack.axis = .vertical
        zoneStack.alignment = .leading
        zoneStack.spacing = 1
        card.contentView.addSubview(zoneStack)

        viceActivateConstraints([
            card.leadingAnchor.constraint(equalTo: leadingAnchor),
            card.trailingAnchor.constraint(equalTo: trailingAnchor),
            card.topAnchor.constraint(equalTo: topAnchor),
            card.bottomAnchor.constraint(equalTo: bottomAnchor),
            speedLabel.leadingAnchor.constraint(equalTo: card.contentView.leadingAnchor, constant: 12),
            speedLabel.topAnchor.constraint(equalTo: card.contentView.topAnchor, constant: 6),
            unitLabel.leadingAnchor.constraint(equalTo: speedLabel.trailingAnchor, constant: 4),
            unitLabel.lastBaselineAnchor.constraint(equalTo: speedLabel.lastBaselineAnchor, constant: -3),
            nameLabel.leadingAnchor.constraint(equalTo: card.contentView.leadingAnchor, constant: 12),
            nameLabel.topAnchor.constraint(equalTo: speedLabel.bottomAnchor, constant: -2),
            damageLabel.trailingAnchor.constraint(equalTo: card.contentView.trailingAnchor, constant: -12),
            damageLabel.topAnchor.constraint(equalTo: card.contentView.topAnchor, constant: 10),
            diagram.leadingAnchor.constraint(equalTo: card.contentView.leadingAnchor, constant: 12),
            diagram.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 5),
            diagram.widthAnchor.constraint(equalToConstant: 76),
            diagram.heightAnchor.constraint(equalToConstant: 44),
            zoneStack.leadingAnchor.constraint(equalTo: diagram.trailingAnchor, constant: 8),
            zoneStack.centerYAnchor.constraint(equalTo: diagram.centerYAnchor),
            zoneStack.trailingAnchor.constraint(lessThanOrEqualTo: card.contentView.trailingAnchor, constant: -8)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func update(stats: WorldStats) {
        let speed = Int(stats.carSpeedKmh.rounded())
        if speed != lastSpeed {
            lastSpeed = speed
            speedLabel.text = "\(speed)"
        }
        nameLabel.text = stats.carName.uppercased()
        let pct = Int((stats.carDamage * 100.0).rounded())
        if pct != lastDamage {
            lastDamage = pct
            damageLabel.text = "DMG \(pct)%"
            damageLabel.textColor = pct >= 70 ? UIColor(red: 1.0, green: 0.24, blue: 0.20, alpha: 1)
                : (pct >= 30 ? UIColor(red: 1.0, green: 0.72, blue: 0.18, alpha: 1)
                    : UIColor(red: 0.30, green: 0.95, blue: 0.66, alpha: 1))
        }
        diagram.zones = stats.carDamageZones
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
    private let menuCard = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterialDark))
    private let settingsCard = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterialDark))
    private let titleLabel = UILabel()
    private let settingsTitle = UILabel()
    private let qualityControl = UISegmentedControl(items: GraphicsQuality.allCases.map { $0.title })
    private let masterSlider = UISlider()
    private let musicSlider = UISlider()
    private let sfxSlider = UISlider()
    private let sensitivitySlider = UISlider()
    private let hudScaleSlider = UISlider()
    private let leftHandedSwitch = UISwitch()
    private let invertSwitch = UISwitch()
    private var audio = AudioSettings()
    private var controls = ControlSettings()
    private var state: M29PauseState = .closed

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        isHidden = true
        backgroundColor = .clear

        dim.translatesAutoresizingMaskIntoConstraints = false
        dim.backgroundColor = UIColor(red: 0.01, green: 0.015, blue: 0.03, alpha: 0.72)
        addSubview(dim)

        configureCard(menuCard)
        configureCard(settingsCard)
        addSubview(menuCard)
        addSubview(settingsCard)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.text = "PAUSED"
        titleLabel.font = UIFont.systemFont(ofSize: 30, weight: .black)
        titleLabel.textColor = .white
        menuCard.contentView.addSubview(titleLabel)

        let resume = makeButton("RESUME", color: UIColor(red: 0.30, green: 0.95, blue: 0.66, alpha: 1), action: #selector(resumeTapped))
        let settings = makeButton("SETTINGS", color: UIColor(red: 0.22, green: 0.88, blue: 0.96, alpha: 1), action: #selector(settingsTapped))
        let mainMenu = makeButton("MAIN MENU", color: UIColor(red: 1.0, green: 0.36, blue: 0.30, alpha: 1), action: #selector(mainMenuTapped))
        let menuStack = UIStackView(arrangedSubviews: [resume, settings, mainMenu])
        menuStack.translatesAutoresizingMaskIntoConstraints = false
        menuStack.axis = .vertical
        menuStack.spacing = 12
        menuStack.distribution = .fillEqually
        menuCard.contentView.addSubview(menuStack)

        settingsTitle.translatesAutoresizingMaskIntoConstraints = false
        settingsTitle.text = "SETTINGS"
        settingsTitle.font = UIFont.systemFont(ofSize: 26, weight: .black)
        settingsTitle.textColor = .white
        settingsCard.contentView.addSubview(settingsTitle)

        qualityControl.translatesAutoresizingMaskIntoConstraints = false
        qualityControl.selectedSegmentIndex = 2
        qualityControl.addTarget(self, action: #selector(qualityChanged), for: .valueChanged)
        settingsCard.contentView.addSubview(qualityControl)

        let audioTitle = makeSection("AUDIO")
        let controlsTitle = makeSection("CONTROLS")
        settingsCard.contentView.addSubview(audioTitle)
        settingsCard.contentView.addSubview(controlsTitle)

        for (slider, minV, maxV) in [
            (masterSlider, Float(0), Float(1)), (musicSlider, Float(0), Float(1)),
            (sfxSlider, Float(0), Float(1)), (sensitivitySlider, ControlSettings.lookSensitivityRange.lowerBound, ControlSettings.lookSensitivityRange.upperBound),
            (hudScaleSlider, ControlSettings.hudScaleRange.lowerBound, ControlSettings.hudScaleRange.upperBound)
        ] {
            slider.translatesAutoresizingMaskIntoConstraints = false
            slider.minimumValue = minV
            slider.maximumValue = maxV
            slider.addTarget(self, action: #selector(sliderChanged), for: .valueChanged)
            settingsCard.contentView.addSubview(slider)
        }
        let audioStack = UIStackView(arrangedSubviews: [
            makeRow("Master", masterSlider), makeRow("Music", musicSlider), makeRow("SFX", sfxSlider)
        ])
        audioStack.translatesAutoresizingMaskIntoConstraints = false
        audioStack.axis = .vertical
        audioStack.spacing = 4
        settingsCard.contentView.addSubview(audioStack)

        leftHandedSwitch.translatesAutoresizingMaskIntoConstraints = false
        leftHandedSwitch.addTarget(self, action: #selector(switchChanged), for: .valueChanged)
        invertSwitch.translatesAutoresizingMaskIntoConstraints = false
        invertSwitch.addTarget(self, action: #selector(switchChanged), for: .valueChanged)
        let controlsStack = UIStackView(arrangedSubviews: [
            makeRow("Look sensitivity", sensitivitySlider),
            makeRow("HUD scale", hudScaleSlider),
            makeSwitchRow("Left-handed layout", leftHandedSwitch),
            makeSwitchRow("Invert look", invertSwitch)
        ])
        controlsStack.translatesAutoresizingMaskIntoConstraints = false
        controlsStack.axis = .vertical
        controlsStack.spacing = 4
        settingsCard.contentView.addSubview(controlsStack)

        let back = makeButton("BACK", color: UIColor(red: 0.22, green: 0.88, blue: 0.96, alpha: 1), action: #selector(backTapped))
        let resume2 = makeButton("RESUME", color: UIColor(red: 0.30, green: 0.95, blue: 0.66, alpha: 1), action: #selector(resumeTapped))
        let bottomStack = UIStackView(arrangedSubviews: [back, resume2])
        bottomStack.translatesAutoresizingMaskIntoConstraints = false
        bottomStack.axis = .horizontal
        bottomStack.spacing = 12
        bottomStack.distribution = .fillEqually
        settingsCard.contentView.addSubview(bottomStack)

        viceActivateConstraints([
            dim.leadingAnchor.constraint(equalTo: leadingAnchor), dim.trailingAnchor.constraint(equalTo: trailingAnchor),
            dim.topAnchor.constraint(equalTo: topAnchor), dim.bottomAnchor.constraint(equalTo: bottomAnchor),
            menuCard.centerXAnchor.constraint(equalTo: centerXAnchor), menuCard.centerYAnchor.constraint(equalTo: centerYAnchor),
            menuCard.widthAnchor.constraint(equalToConstant: 340), menuCard.heightAnchor.constraint(equalToConstant: 320),
            titleLabel.topAnchor.constraint(equalTo: menuCard.contentView.topAnchor, constant: 24),
            titleLabel.leadingAnchor.constraint(equalTo: menuCard.contentView.leadingAnchor, constant: 26),
            menuStack.leadingAnchor.constraint(equalTo: menuCard.contentView.leadingAnchor, constant: 24),
            menuStack.trailingAnchor.constraint(equalTo: menuCard.contentView.trailingAnchor, constant: -24),
            menuStack.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 22),
            menuStack.bottomAnchor.constraint(equalTo: menuCard.contentView.bottomAnchor, constant: -24),
            settingsCard.centerXAnchor.constraint(equalTo: centerXAnchor), settingsCard.centerYAnchor.constraint(equalTo: centerYAnchor),
            settingsCard.widthAnchor.constraint(equalToConstant: 520), settingsCard.heightAnchor.constraint(equalToConstant: 560),
            settingsTitle.topAnchor.constraint(equalTo: settingsCard.contentView.topAnchor, constant: 18),
            settingsTitle.leadingAnchor.constraint(equalTo: settingsCard.contentView.leadingAnchor, constant: 22),
            qualityControl.topAnchor.constraint(equalTo: settingsTitle.bottomAnchor, constant: 12),
            qualityControl.leadingAnchor.constraint(equalTo: settingsCard.contentView.leadingAnchor, constant: 22),
            qualityControl.trailingAnchor.constraint(equalTo: settingsCard.contentView.trailingAnchor, constant: -22),
            audioTitle.topAnchor.constraint(equalTo: qualityControl.bottomAnchor, constant: 12),
            audioTitle.leadingAnchor.constraint(equalTo: qualityControl.leadingAnchor),
            audioStack.topAnchor.constraint(equalTo: audioTitle.bottomAnchor, constant: 4),
            audioStack.leadingAnchor.constraint(equalTo: qualityControl.leadingAnchor),
            audioStack.trailingAnchor.constraint(equalTo: qualityControl.trailingAnchor),
            controlsTitle.topAnchor.constraint(equalTo: audioStack.bottomAnchor, constant: 10),
            controlsTitle.leadingAnchor.constraint(equalTo: qualityControl.leadingAnchor),
            controlsStack.topAnchor.constraint(equalTo: controlsTitle.bottomAnchor, constant: 4),
            controlsStack.leadingAnchor.constraint(equalTo: qualityControl.leadingAnchor),
            controlsStack.trailingAnchor.constraint(equalTo: qualityControl.trailingAnchor),
            bottomStack.leadingAnchor.constraint(equalTo: qualityControl.leadingAnchor),
            bottomStack.trailingAnchor.constraint(equalTo: qualityControl.trailingAnchor),
            bottomStack.bottomAnchor.constraint(equalTo: settingsCard.contentView.bottomAnchor, constant: -16),
            bottomStack.heightAnchor.constraint(equalToConstant: 44)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func configureCard(_ card: UIVisualEffectView) {
        card.translatesAutoresizingMaskIntoConstraints = false
        card.layer.cornerRadius = 26
        card.layer.cornerCurve = .continuous
        card.clipsToBounds = true
        card.layer.borderWidth = 0.8
        card.layer.borderColor = UIColor.white.withAlphaComponent(0.24).cgColor
    }

    private func makeButton(_ title: String, color: UIColor, action: Selector) -> UIButton {
        let button = UIButton(type: .custom)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.setTitle(title, for: .normal)
        button.setTitleColor(.white, for: .normal)
        button.titleLabel?.font = UIFont.systemFont(ofSize: 15, weight: .heavy)
        button.backgroundColor = UIColor(red: 0.06, green: 0.08, blue: 0.14, alpha: 0.86)
        button.layer.cornerRadius = 16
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
        label.font = UIFont.systemFont(ofSize: 11, weight: .heavy)
        label.textColor = UIColor(red: 0.22, green: 0.88, blue: 0.96, alpha: 1)
        return label
    }

    private func makeRow(_ title: String, _ control: UIView) -> UIStackView {
        let label = UILabel()
        label.translatesAutoresizingMaskIntoConstraints = false
        label.text = title
        label.font = UIFont.systemFont(ofSize: 11, weight: .semibold)
        label.textColor = UIColor(white: 1.0, alpha: 0.82)
        label.widthAnchor.constraint(equalToConstant: 104).isActive = true
        let row = UIStackView(arrangedSubviews: [label, control])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 8
        return row
    }

    private func makeSwitchRow(_ title: String, _ toggle: UISwitch) -> UIStackView {
        let label = UILabel()
        label.translatesAutoresizingMaskIntoConstraints = false
        label.text = title
        label.font = UIFont.systemFont(ofSize: 11, weight: .semibold)
        label.textColor = UIColor(white: 1.0, alpha: 0.82)
        let spacer = UIView()
        let row = UIStackView(arrangedSubviews: [label, spacer, toggle])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 8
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
    }

    func setState(_ state: M29PauseState) {
        self.state = state
        applyState()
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

    @objc private func sliderChanged() {
        audio.master = masterSlider.value
        audio.music = musicSlider.value
        audio.sfx = sfxSlider.value
        onAudioChanged?(audio.clamped())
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
        titleLabel.font = UIFont.systemFont(ofSize: 72, weight: .black)
        titleLabel.textColor = UIColor(red: 0.22, green: 0.88, blue: 0.96, alpha: 1)
        titleLabel.textAlignment = .center
        addSubview(titleLabel)
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        subtitleLabel.text = "MARISOL"
        subtitleLabel.font = UIFont.systemFont(ofSize: 18, weight: .heavy)
        subtitleLabel.textColor = UIColor(red: 1.0, green: 0.78, blue: 0.22, alpha: 1)
        subtitleLabel.textAlignment = .center
        addSubview(subtitleLabel)

        let cont = makeButton("CONTINUE", color: UIColor(red: 0.30, green: 0.95, blue: 0.66, alpha: 1), action: #selector(continueTapped))
        let settings = makeButton("SETTINGS", color: UIColor(red: 0.22, green: 0.88, blue: 0.96, alpha: 1), action: #selector(settingsTapped))
        let stack = UIStackView(arrangedSubviews: [cont, settings])
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.spacing = 14
        stack.distribution = .fillEqually
        addSubview(stack)

        viceActivateConstraints([
            dim.leadingAnchor.constraint(equalTo: leadingAnchor), dim.trailingAnchor.constraint(equalTo: trailingAnchor),
            dim.topAnchor.constraint(equalTo: topAnchor), dim.bottomAnchor.constraint(equalTo: bottomAnchor),
            titleLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -110),
            subtitleLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: -8),
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.topAnchor.constraint(equalTo: subtitleLabel.bottomAnchor, constant: 34),
            stack.widthAnchor.constraint(equalToConstant: 280),
            stack.heightAnchor.constraint(equalToConstant: 124)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func makeButton(_ title: String, color: UIColor, action: Selector) -> UIButton {
        let button = UIButton(type: .custom)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.setTitle(title, for: .normal)
        button.setTitleColor(.white, for: .normal)
        button.titleLabel?.font = UIFont.systemFont(ofSize: 16, weight: .heavy)
        button.backgroundColor = UIColor(red: 0.06, green: 0.08, blue: 0.14, alpha: 0.88)
        button.layer.cornerRadius = 18
        button.layer.cornerCurve = .continuous
        button.layer.borderWidth = 1.2
        button.layer.borderColor = color.withAlphaComponent(0.85).cgColor
        button.addTarget(self, action: action, for: .touchUpInside)
        return button
    }

    @objc private func continueTapped() { onContinue?() }
    @objc private func settingsTapped() { onSettings?() }
}
