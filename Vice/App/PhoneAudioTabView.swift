import UIKit

/// M8 phone Audio page: master / music / SFX sliders, mute and haptics toggles,
/// and the three original Marisol radio stations. Settings save on device.
final class PhoneAudioTabView: UIView {
    var onChangeSettings: ((AudioSettings) -> Void)?
    var onUIEvent: (() -> Void)?

    private var settings = AudioSettings()
    private let masterSlider = UISlider()
    private let musicSlider = UISlider()
    private let sfxSlider = UISlider()
    private let muteSwitch = UISwitch()
    private let hapticsSwitch = UISwitch()
    private let masterValue = M7Style.label("", size: 10, weight: .heavy, color: M7Style.cyan, mono: true, alignment: .right)
    private let musicValue = M7Style.label("", size: 10, weight: .heavy, color: M7Style.cyan, mono: true, alignment: .right)
    private let sfxValue = M7Style.label("", size: 10, weight: .heavy, color: M7Style.cyan, mono: true, alignment: .right)
    private let summaryLabel = M7Style.label("", size: 8.5, weight: .medium, color: M7Style.secondaryText, lines: 2)
    private var stationButtons: [UIButton] = []
    private let stationFrame = UIStackView()
    private let scrollView = UIScrollView()

    init() {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .clear

        func configureSlider(_ slider: UISlider) {
            slider.translatesAutoresizingMaskIntoConstraints = false
            slider.minimumValue = 0.0
            slider.maximumValue = 1.0
            slider.minimumTrackTintColor = M7Style.cyan
            slider.maximumTrackTintColor = UIColor.white.withAlphaComponent(0.18)
        }
        configureSlider(masterSlider)
        configureSlider(musicSlider)
        configureSlider(sfxSlider)
        muteSwitch.translatesAutoresizingMaskIntoConstraints = false
        muteSwitch.onTintColor = M7Style.cyan
        hapticsSwitch.translatesAutoresizingMaskIntoConstraints = false
        hapticsSwitch.onTintColor = M7Style.cyan

        func caption(_ text: String) -> UILabel {
            let label = M7Style.label(text, size: 9.5, weight: .heavy, color: UIColor(white: 1.0, alpha: 0.80))
            label.widthAnchor.constraint(equalToConstant: 92).isActive = true
            return label
        }
        func valueLabel(_ label: UILabel) -> UILabel {
            label.widthAnchor.constraint(equalToConstant: 42).isActive = true
            return label
        }
        func sliderRow(_ title: String, _ slider: UISlider, _ value: UILabel) -> UIStackView {
            let stack = UIStackView(arrangedSubviews: [caption(title), slider, valueLabel(value)])
            stack.axis = .horizontal
            stack.alignment = .center
            stack.spacing = 10
            return stack
        }
        func toggleRow(_ title: String, _ toggle: UISwitch, note: String) -> UIStackView {
            let noteLabel = M7Style.label(note, size: 8.5, weight: .medium, color: M7Style.secondaryText, lines: 1)
            let stack = UIStackView(arrangedSubviews: [caption(title), noteLabel, toggle])
            stack.axis = .horizontal
            stack.alignment = .center
            stack.spacing = 10
            return stack
        }

        let sliderStack = UIStackView(arrangedSubviews: [
            sliderRow("MASTER", masterSlider, masterValue),
            sliderRow("MUSIC", musicSlider, musicValue),
            sliderRow("SFX", sfxSlider, sfxValue)
        ])
        sliderStack.axis = .vertical
        sliderStack.alignment = .fill
        sliderStack.spacing = 4

        let toggleStack = UIStackView(arrangedSubviews: [
            toggleRow("MUTE", muteSwitch, note: "Silence all game audio"),
            toggleRow("HAPTICS", hapticsSwitch, note: "Light taps on impacts and pickups")
        ])
        toggleStack.axis = .vertical
        toggleStack.alignment = .fill
        toggleStack.spacing = 2

        let stationTitle = M7Style.label("RADIO STATIONS · IN CAR", size: 9.5, weight: .heavy, color: M7Style.cyan)
        stationFrame.axis = .vertical
        stationFrame.alignment = .fill
        stationFrame.spacing = 5
        for (index, station) in RadioCatalog.stations.enumerated() {
            let button = UIButton(type: .system)
            button.translatesAutoresizingMaskIntoConstraints = false
            button.contentHorizontalAlignment = .left
            button.titleLabel?.numberOfLines = 2
            button.layer.cornerRadius = 11
            button.layer.cornerCurve = .continuous
            button.layer.borderWidth = 0.8
            let title = NSMutableAttributedString(
                string: "\(station.name)  ·  \(station.styleTitle) \(station.bpm) BPM\n",
                attributes: [
                    .font: UIFont.systemFont(ofSize: 11, weight: .heavy),
                    .foregroundColor: UIColor.white
                ]
            )
            title.append(NSAttributedString(
                string: station.tagline,
                attributes: [
                    .font: UIFont.systemFont(ofSize: 9, weight: .medium),
                    .foregroundColor: UIColor(white: 1.0, alpha: 0.72)
                ]
            ))
            button.setAttributedTitle(title, for: .normal)
            button.contentEdgeInsets = UIEdgeInsets(top: 5, left: 12, bottom: 5, right: 10)
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: 42).isActive = true
            button.addAction(UIAction { [weak self] _ in
                self?.stationTapped(index)
            }, for: .touchUpInside)
            stationButtons.append(button)
            stationFrame.addArrangedSubview(button)
        }

        let stack = UIStackView(arrangedSubviews: [
            sliderStack, toggleStack, stationTitle, stationFrame, summaryLabel
        ])
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 7

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.showsVerticalScrollIndicator = true
        scrollView.alwaysBounceVertical = false
        scrollView.backgroundColor = .clear
        addSubview(scrollView)
        scrollView.addSubview(stack)
        NSLayoutConstraint.activate([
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

        masterSlider.addAction(UIAction { [weak self] _ in self?.slidersChanged() }, for: .valueChanged)
        musicSlider.addAction(UIAction { [weak self] _ in self?.slidersChanged() }, for: .valueChanged)
        sfxSlider.addAction(UIAction { [weak self] _ in self?.slidersChanged() }, for: .valueChanged)
        muteSwitch.addAction(UIAction { [weak self] _ in self?.togglesChanged() }, for: .valueChanged)
        hapticsSwitch.addAction(UIAction { [weak self] _ in self?.togglesChanged() }, for: .valueChanged)
        paint(settings)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func slidersChanged() {
        var next = settings
        next.master = masterSlider.value
        next.music = musicSlider.value
        next.sfx = sfxSlider.value
        apply(next)
    }

    private func togglesChanged() {
        onUIEvent?()
        var next = settings
        next.muted = muteSwitch.isOn
        next.hapticsEnabled = hapticsSwitch.isOn
        apply(next)
    }

    private func stationTapped(_ index: Int) {
        onUIEvent?()
        var next = settings
        next.stationIndex = index
        apply(next)
    }

    private func apply(_ newSettings: AudioSettings) {
        let clamped = newSettings.clamped()
        settings = clamped
        paint(clamped)
        onChangeSettings?(clamped)
    }

    func update(settings newSettings: AudioSettings) {
        let clean = newSettings.clamped()
        guard clean != settings else { return }
        settings = clean
        paint(clean)
    }

    private func paint(_ value: AudioSettings) {
        masterSlider.value = value.master
        musicSlider.value = value.music
        sfxSlider.value = value.sfx
        masterValue.text = "\(value.masterPercent)%"
        musicValue.text = "\(value.musicPercent)%"
        sfxValue.text = "\(value.sfxPercent)%"
        if muteSwitch.isOn != value.muted { muteSwitch.isOn = value.muted }
        if hapticsSwitch.isOn != value.hapticsEnabled { hapticsSwitch.isOn = value.hapticsEnabled }
        for (index, button) in stationButtons.enumerated() {
            let selected = index == value.stationIndex
            button.backgroundColor = selected
                ? M7Style.cyan.withAlphaComponent(0.24)
                : UIColor.white.withAlphaComponent(0.055)
            button.layer.borderColor = (selected
                ? M7Style.cyan
                : UIColor.white.withAlphaComponent(0.15)).cgColor
        }
        let station = RadioCatalog.station(at: value.stationIndex)
        summaryLabel.text = "SAVED · Radio: \(station.name) · \(value.muted ? "MUTED" : "SOUND ON") · \(value.hapticsEnabled ? "HAPTICS ON" : "HAPTICS OFF"). Audio settings save on this device."
    }
}
