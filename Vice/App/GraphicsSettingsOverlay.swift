import UIKit

/// In-game graphics panel. Changing a control updates the renderer live and
/// saves the choice through the owning view controller.
final class GraphicsSettingsOverlay: UIView {
    var onSettingsChanged: ((RenderSettings) -> Void)?
    var onClose: (() -> Void)?

    private var settings = RenderSettings()

    private let dimView = UIView()
    private let card = UIVisualEffectView(effect: UIBlurEffect(style: .systemThickMaterialDark))
    private let qualityControl = UISegmentedControl(items: GraphicsQuality.allCases.map { $0.title })
    private let skyControl = UISegmentedControl(items: SkyPreset.allCases.map { $0.title })
    private let debugControl = UISegmentedControl(items: DebugView.allCases.map { $0.title })
    private let radiusSlider = UISlider()
    private let intensitySlider = UISlider()
    private let thresholdSlider = UISlider()
    private let grainSwitch = UISwitch()
    private let perfSwitch = UISwitch()
    private let debugInfoSwitch = UISwitch()
    private let motionBlurSwitch = UISwitch()
    private let bloomSwitch = UISwitch()
    private let shakeSwitch = UISwitch()
    private let radiusValue = UILabel()
    private let intensityValue = UILabel()
    private let thresholdValue = UILabel()
    private let qualitySummary = UILabel()
    private let statusLabel = UILabel()
    private let noteLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        setUp()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Public

    func show(settings: RenderSettings, status: String, debugStatus: String = "") {
        let safe = settings.clamped()
        self.settings = safe

        qualityControl.selectedSegmentIndex = GraphicsQuality.allCases.firstIndex(of: safe.quality) ?? 0
        skyControl.selectedSegmentIndex = SkyPreset.allCases.firstIndex(of: safe.sky) ?? 0
        debugControl.selectedSegmentIndex = DebugView.allCases.firstIndex(of: safe.debugView) ?? 0
        radiusSlider.value = safe.ssaoRadius
        intensitySlider.value = safe.ssaoIntensity
        thresholdSlider.value = safe.bloomThreshold
        grainSwitch.isOn = safe.filmGrainEnabled
        perfSwitch.isOn = safe.showPerformanceOverlay
        debugInfoSwitch.isOn = safe.showDebugInfo
        motionBlurSwitch.isOn = safe.motionBlurEnabled
        bloomSwitch.isOn = safe.bloomEnabled
        shakeSwitch.isOn = safe.cameraShakeEnabled

        refreshLabels()
        statusLabel.text = debugStatus.isEmpty ? status : status + "\n" + debugStatus
        isHidden = false
    }

    func updateStatus(_ status: String, debugStatus: String = "") {
        statusLabel.text = debugStatus.isEmpty ? status : status + "\n" + debugStatus
    }

    // MARK: - Layout

    private func setUp() {
        isHidden = true
        accessibilityViewIsModal = true
        backgroundColor = .clear

        dimView.translatesAutoresizingMaskIntoConstraints = false
        dimView.backgroundColor = UIColor.black.withAlphaComponent(0.72)
        addSubview(dimView)

        card.translatesAutoresizingMaskIntoConstraints = false
        card.layer.cornerRadius = 26
        card.layer.cornerCurve = .continuous
        card.clipsToBounds = true
        card.layer.borderWidth = CGFloat(M19HUDTokens.cardBorderWidth)
        card.layer.borderColor = UIColor.white.withAlphaComponent(CGFloat(M19HUDTokens.cardBorderAlpha)).cgColor
        addSubview(card)

        viceActivateConstraints([
            dimView.leadingAnchor.constraint(equalTo: leadingAnchor),
            dimView.trailingAnchor.constraint(equalTo: trailingAnchor),
            dimView.topAnchor.constraint(equalTo: topAnchor),
            dimView.bottomAnchor.constraint(equalTo: bottomAnchor),

            card.centerXAnchor.constraint(equalTo: centerXAnchor),
            card.centerYAnchor.constraint(equalTo: centerYAnchor),
            card.leadingAnchor.constraint(greaterThanOrEqualTo: safeAreaLayoutGuide.leadingAnchor, constant: CGFloat(M19HUDTokens.safeEdge)),
            card.trailingAnchor.constraint(lessThanOrEqualTo: safeAreaLayoutGuide.trailingAnchor, constant: -CGFloat(M19HUDTokens.safeEdge)),
            card.topAnchor.constraint(greaterThanOrEqualTo: safeAreaLayoutGuide.topAnchor, constant: CGFloat(M19HUDTokens.safeTop)),
            card.bottomAnchor.constraint(lessThanOrEqualTo: safeAreaLayoutGuide.bottomAnchor, constant: -CGFloat(M19HUDTokens.safeBottom))
        ])

        let preferredWidth = card.widthAnchor.constraint(equalToConstant: 720)
        preferredWidth.priority = UILayoutPriority(750)
        preferredWidth.isActive = true

        // M37: hard-cap the card to the safe area. The scroll view inside fills
        // the card, so every control is reachable on 375 pt screens.
        card.widthAnchor.constraint(lessThanOrEqualToConstant: 720).isActive = true
        card.widthAnchor.constraint(lessThanOrEqualTo: safeAreaLayoutGuide.widthAnchor, constant: -24).isActive = true
        let safeWidth = card.widthAnchor.constraint(equalTo: safeAreaLayoutGuide.widthAnchor, constant: -32)
        safeWidth.priority = UILayoutPriority(750)
        safeWidth.isActive = true
        card.heightAnchor.constraint(lessThanOrEqualTo: safeAreaLayoutGuide.heightAnchor, constant: -20).isActive = true
        let safeHeight = card.heightAnchor.constraint(equalTo: safeAreaLayoutGuide.heightAnchor, constant: -20)
        safeHeight.priority = UILayoutPriority(999)
        safeHeight.isActive = true

        configureControls()
        configureContent()
    }

    private func configureControls() {
        qualityControl.addTarget(self, action: #selector(qualityChanged(_:)), for: .valueChanged)
        skyControl.addTarget(self, action: #selector(skyChanged(_:)), for: .valueChanged)
        debugControl.addTarget(self, action: #selector(debugChanged(_:)), for: .valueChanged)
        qualityControl.accessibilityLabel = "Graphics quality"
        skyControl.accessibilityLabel = "Time of day"
        debugControl.accessibilityLabel = "Debug view"
        qualityControl.accessibilityIdentifier = "overlay_quality"
        skyControl.accessibilityIdentifier = "overlay_sky"
        debugControl.accessibilityIdentifier = "overlay_debug"
        radiusSlider.accessibilityIdentifier = "overlay_radius"
        intensitySlider.accessibilityIdentifier = "overlay_intensity"
        thresholdSlider.accessibilityIdentifier = "overlay_threshold"
        grainSwitch.accessibilityIdentifier = "overlay_grain"
        perfSwitch.accessibilityIdentifier = "overlay_perf"
        debugInfoSwitch.accessibilityIdentifier = "overlay_debuginfo"
        motionBlurSwitch.accessibilityIdentifier = "overlay_motionblur"
        bloomSwitch.accessibilityIdentifier = "overlay_bloom"
        shakeSwitch.accessibilityIdentifier = "overlay_shake"

        for control in [qualityControl, skyControl, debugControl] {
            control.selectedSegmentTintColor = UIColor.white.withAlphaComponent(0.22)
            control.setTitleTextAttributes([
                .foregroundColor: UIColor.white,
                .font: UIFont.systemFont(ofSize: 12, weight: .semibold)
            ], for: .normal)
            control.setTitleTextAttributes([
                .foregroundColor: UIColor.white,
                .font: UIFont.systemFont(ofSize: 12, weight: .bold)
            ], for: .selected)
            control.heightAnchor.constraint(equalToConstant: 30).isActive = true
        }

        radiusSlider.minimumValue = RenderSettings.ssaoRadiusRange.lowerBound
        radiusSlider.maximumValue = RenderSettings.ssaoRadiusRange.upperBound
        intensitySlider.minimumValue = RenderSettings.ssaoIntensityRange.lowerBound
        intensitySlider.maximumValue = RenderSettings.ssaoIntensityRange.upperBound
        thresholdSlider.minimumValue = RenderSettings.bloomThresholdRange.lowerBound
        thresholdSlider.maximumValue = RenderSettings.bloomThresholdRange.upperBound

        let sliderTint = UIColor(red: 0.42, green: 0.88, blue: 1.0, alpha: 1.0)
        radiusSlider.minimumTrackTintColor = sliderTint
        intensitySlider.minimumTrackTintColor = sliderTint
        thresholdSlider.minimumTrackTintColor = sliderTint
        radiusSlider.addTarget(self, action: #selector(sliderChanged(_:)), for: .valueChanged)
        intensitySlider.addTarget(self, action: #selector(sliderChanged(_:)), for: .valueChanged)
        thresholdSlider.addTarget(self, action: #selector(sliderChanged(_:)), for: .valueChanged)
        grainSwitch.addTarget(self, action: #selector(grainChanged(_:)), for: .valueChanged)
        grainSwitch.onTintColor = sliderTint
        grainSwitch.accessibilityLabel = "Film grain"
        perfSwitch.addTarget(self, action: #selector(perfOverlayChanged(_:)), for: .valueChanged)
        perfSwitch.onTintColor = sliderTint
        perfSwitch.accessibilityLabel = "Performance overlay"
        debugInfoSwitch.addTarget(self, action: #selector(debugInfoChanged(_:)), for: .valueChanged)
        debugInfoSwitch.onTintColor = sliderTint
        debugInfoSwitch.accessibilityLabel = "Debug info"
        motionBlurSwitch.addTarget(self, action: #selector(motionBlurChanged(_:)), for: .valueChanged)
        motionBlurSwitch.onTintColor = sliderTint
        motionBlurSwitch.accessibilityLabel = "Motion blur"
        bloomSwitch.addTarget(self, action: #selector(bloomChanged(_:)), for: .valueChanged)
        bloomSwitch.onTintColor = sliderTint
        bloomSwitch.accessibilityLabel = "Bloom"
        shakeSwitch.addTarget(self, action: #selector(cameraShakeChanged(_:)), for: .valueChanged)
        shakeSwitch.onTintColor = sliderTint
        shakeSwitch.accessibilityLabel = "Camera shake"
        radiusSlider.accessibilityLabel = "SSAO radius in metres"
        intensitySlider.accessibilityLabel = "SSAO intensity"
        thresholdSlider.accessibilityLabel = "Bloom threshold"
        for slider in [radiusSlider, intensitySlider, thresholdSlider] {
            slider.heightAnchor.constraint(equalToConstant: 24).isActive = true
            slider.isContinuous = true
        }

        for label in [radiusValue, intensityValue, thresholdValue] {
            label.font = UIFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
            label.textColor = .white
            label.textAlignment = .right
            label.numberOfLines = 1
            label.adjustsFontSizeToFitWidth = true
            label.minimumScaleFactor = 0.8
            label.setContentHuggingPriority(.required, for: .horizontal)
            label.setContentCompressionResistancePriority(.required, for: .horizontal)
            label.heightAnchor.constraint(greaterThanOrEqualToConstant: 15).isActive = true
        }

        qualitySummary.numberOfLines = 0
        qualitySummary.font = UIFont.systemFont(ofSize: 10, weight: .regular)
        qualitySummary.textColor = UIColor(white: 1.0, alpha: CGFloat(M19HUDTokens.textSecondaryAlpha))

        statusLabel.numberOfLines = 0
        statusLabel.font = UIFont.systemFont(ofSize: 10, weight: .medium)
        statusLabel.textColor = UIColor(red: 0.62, green: 0.94, blue: 1.0, alpha: CGFloat(M19HUDTokens.textPrimaryAlpha))

        noteLabel.numberOfLines = 0
        noteLabel.font = UIFont.systemFont(ofSize: 10, weight: .regular)
        noteLabel.textColor = UIColor(white: 1.0, alpha: CGFloat(M19HUDTokens.textTertiaryAlpha))
        noteLabel.text = "Low drops rain and decals, lightens motion blur, bloom and camera shake, and uses cubemap reflections. Adaptive quality steps down when frames run long and recovers slowly. Debug info shows raw renderer text. Choices save automatically."
    }

    private func configureContent() {
        let titleLabel = UILabel()
        titleLabel.attributedText = NSAttributedString(
            string: "GRAPHICS",
            attributes: [
                .font: UIFont.systemFont(ofSize: 20, weight: .heavy),
                .foregroundColor: UIColor.white,
                .kern: 2.5
            ]
        )
        titleLabel.setContentHuggingPriority(.required, for: .horizontal)

        let doneButton = UIButton(type: .system)
        doneButton.setTitle("DONE", for: .normal)
        doneButton.setTitleColor(.white, for: .normal)
        doneButton.titleLabel?.font = UIFont.systemFont(ofSize: 12, weight: .bold)
        doneButton.backgroundColor = UIColor.white.withAlphaComponent(CGFloat(M19HUDTokens.cardFillAlpha))
        doneButton.layer.cornerRadius = 16
        doneButton.layer.cornerCurve = .continuous
        doneButton.layer.borderWidth = CGFloat(M19HUDTokens.cardBorderWidth)
        doneButton.layer.borderColor = UIColor.white.withAlphaComponent(0.30).cgColor
        doneButton.heightAnchor.constraint(equalToConstant: 44).isActive = true
        doneButton.widthAnchor.constraint(equalToConstant: 88).isActive = true
        doneButton.accessibilityLabel = "Close graphics settings"
        doneButton.accessibilityIdentifier = "overlay_done"
        doneButton.addTarget(self, action: #selector(doneTapped), for: .touchUpInside)

        let headerSpacer = UIView()
        headerSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let header = UIStackView(arrangedSubviews: [titleLabel, headerSpacer, doneButton])
        header.translatesAutoresizingMaskIntoConstraints = false
        header.axis = .horizontal
        header.alignment = .center
        header.spacing = CGFloat(M19HUDTokens.spacingS)
        titleLabel.adjustsFontSizeToFitWidth = true
        titleLabel.minimumScaleFactor = 0.75
        titleLabel.numberOfLines = 1

        // Left column: quality, sky preset, debug view.
        let leftColumn = UIStackView(arrangedSubviews: [
            makeSectionLabel("QUALITY"),
            qualityControl,
            qualitySummary,
            makeSectionLabel("TIME OF DAY"),
            skyControl,
            makeSectionLabel("DEBUG VIEW"),
            debugControl
        ])
        leftColumn.axis = .vertical
        leftColumn.alignment = .fill
        leftColumn.spacing = CGFloat(M19HUDTokens.spacingXS)
        leftColumn.setCustomSpacing(2, after: leftColumn.arrangedSubviews[1])
        leftColumn.setCustomSpacing(CGFloat(M19HUDTokens.spacingS), after: leftColumn.arrangedSubviews[2])

        // Right column: SSAO and bloom tuning.
        let rightColumn = UIStackView(arrangedSubviews: [
            makeSliderHeader("SSAO RADIUS", valueLabel: radiusValue),
            radiusSlider,
            makeSliderHeader("SSAO INTENSITY", valueLabel: intensityValue),
            intensitySlider,
            makeSliderHeader("BLOOM THRESHOLD", valueLabel: thresholdValue),
            thresholdSlider,
            makeToggleRow("FILM GRAIN", toggle: grainSwitch),
            makeToggleRow("PERF OVERLAY", toggle: perfSwitch),
            makeToggleRow("DEBUG INFO", toggle: debugInfoSwitch),
            makeToggleRow("MOTION BLUR", toggle: motionBlurSwitch),
            makeToggleRow("BLOOM", toggle: bloomSwitch),
            makeToggleRow("CAMERA SHAKE", toggle: shakeSwitch),
            noteLabel
        ])
        rightColumn.axis = .vertical
        rightColumn.alignment = .fill
        rightColumn.spacing = CGFloat(M19HUDTokens.spacingXS) / 2
        rightColumn.setCustomSpacing(4, after: rightColumn.arrangedSubviews[1])
        rightColumn.setCustomSpacing(4, after: rightColumn.arrangedSubviews[3])

        // M17: stack the columns vertically on narrow widths and scroll the
        // whole panel so nothing clips on short screens.
        let columns = UIStackView(arrangedSubviews: [leftColumn, rightColumn])
        columns.axis = .vertical
        columns.alignment = .fill
        columns.spacing = 12

        // M37: the header (with DONE) stays pinned at the top of the card, and
        // the controls scroll in a real scroll view below it.
        let content = UIStackView(arrangedSubviews: [statusLabel, columns])
        content.axis = .vertical
        content.alignment = .fill
        content.spacing = CGFloat(M19HUDTokens.spacingS)
        content.translatesAutoresizingMaskIntoConstraints = false

        let scrollView = UIScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.showsVerticalScrollIndicator = true
        scrollView.alwaysBounceVertical = true
        scrollView.isScrollEnabled = true
        scrollView.delaysContentTouches = false
        scrollView.canCancelContentTouches = true
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.backgroundColor = .clear
        // M37: header and scroll view live in one vertical stack. The layout
        // safety helper only activates constraints between a view and its own
        // ancestor, so sibling constraints would be skipped; a stack view
        // keeps the header pinned without them and lets the scroll view fill
        // the rest of the card.
        let rootStack = UIStackView(arrangedSubviews: [header, scrollView])
        rootStack.translatesAutoresizingMaskIntoConstraints = false
        rootStack.axis = .vertical
        rootStack.alignment = .fill
        rootStack.spacing = 8
        card.contentView.addSubview(rootStack)
        scrollView.addSubview(content)

        viceActivateConstraints([
            rootStack.leadingAnchor.constraint(equalTo: card.contentView.leadingAnchor, constant: 20),
            rootStack.trailingAnchor.constraint(equalTo: card.contentView.trailingAnchor, constant: -20),
            rootStack.topAnchor.constraint(equalTo: card.contentView.topAnchor, constant: 14),
            rootStack.bottomAnchor.constraint(equalTo: card.contentView.bottomAnchor, constant: -14),
            content.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            content.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 4),
            content.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -18),
            content.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor)
        ])
    }

    private func makeSectionLabel(_ text: String) -> UILabel {
        let label = UILabel()
        label.attributedText = NSAttributedString(
            string: text,
            attributes: [
                .font: UIFont.systemFont(ofSize: 9, weight: .bold),
                .foregroundColor: UIColor(white: 1.0, alpha: CGFloat(M19HUDTokens.textTertiaryAlpha)),
                .kern: 1.1
            ]
        )
        return label
    }

    private func makeToggleRow(_ title: String, toggle: UISwitch) -> UIStackView {
        let label = makeSectionLabel(title)
        label.numberOfLines = 1
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.75
        label.isUserInteractionEnabled = false
        let spacer = UIView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        spacer.isUserInteractionEnabled = false
        let row = UIStackView(arrangedSubviews: [label, spacer, toggle])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 8
        row.isLayoutMarginsRelativeArrangement = true
        row.layoutMargins = UIEdgeInsets(top: 0, left: 2, bottom: 0, right: 2)
        row.heightAnchor.constraint(equalToConstant: 44).isActive = true
        let tap = UITapGestureRecognizer(target: self, action: #selector(toggleRowTapped(_:)))
        tap.cancelsTouchesInView = false
        row.addGestureRecognizer(tap)
        return row
    }

    @objc private func toggleRowTapped(_ gesture: UITapGestureRecognizer) {
        guard let row = gesture.view as? UIStackView,
              let sw = row.arrangedSubviews.compactMap({ $0 as? UISwitch }).first else { return }
        sw.setOn(!sw.isOn, animated: false)
        sw.sendActions(for: .valueChanged)
    }

    // MARK: - M37 host test hooks

    func m37SwitchState(_ ident: String) -> String {
        let on: Bool
        switch ident {
        case "overlay_grain": on = settings.filmGrainEnabled
        case "overlay_perf": on = settings.showPerformanceOverlay
        case "overlay_debuginfo": on = settings.showDebugInfo
        case "overlay_motionblur": on = settings.motionBlurEnabled
        case "overlay_bloom": on = settings.bloomEnabled
        case "overlay_shake": on = settings.cameraShakeEnabled
        default: return "unknown"
        }
        return on ? "On" : "Off"
    }

    /// Toggles one real graphics switch through its valueChanged handler and
    /// returns the before/after values read back from the saved settings.
    func m37ToggleSwitch(_ ident: String) -> (before: String, after: String)? {
        let sw: UISwitch
        switch ident {
        case "overlay_grain": sw = grainSwitch
        case "overlay_perf": sw = perfSwitch
        case "overlay_debuginfo": sw = debugInfoSwitch
        case "overlay_motionblur": sw = motionBlurSwitch
        case "overlay_bloom": sw = bloomSwitch
        case "overlay_shake": sw = shakeSwitch
        default: return nil
        }
        let before = m37SwitchState(ident)
        sw.setOn(!sw.isOn, animated: false)
        sw.sendActions(for: .valueChanged)
        let after = m37SwitchState(ident)
        return (before, after)
    }

    private func makeSliderHeader(_ title: String, valueLabel: UILabel) -> UIStackView {
        let titleLabel = makeSectionLabel(title)
        let spacer = UIView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let row = UIStackView(arrangedSubviews: [titleLabel, spacer, valueLabel])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 8
        return row
    }

    private func refreshLabels() {
        radiusValue.text = String(format: "%.2f m", settings.ssaoRadius)
        intensityValue.text = String(format: "%.2f", settings.ssaoIntensity)
        thresholdValue.text = String(format: "%.2f", settings.bloomThreshold)
        qualitySummary.text = M19DebugRules.qualitySummary(
            for: settings.quality,
            showDebugInfo: settings.showDebugInfo
        )
    }

    // MARK: - Actions

    @objc private func qualityChanged(_ sender: UISegmentedControl) {
        let cases = GraphicsQuality.allCases
        guard sender.selectedSegmentIndex >= 0, sender.selectedSegmentIndex < cases.count else { return }
        settings.quality = cases[sender.selectedSegmentIndex]
        pushSettings()
    }

    @objc private func skyChanged(_ sender: UISegmentedControl) {
        let cases = SkyPreset.allCases
        guard sender.selectedSegmentIndex >= 0, sender.selectedSegmentIndex < cases.count else { return }
        settings.sky = cases[sender.selectedSegmentIndex]
        pushSettings()
    }

    @objc private func debugChanged(_ sender: UISegmentedControl) {
        let cases = DebugView.allCases
        guard sender.selectedSegmentIndex >= 0, sender.selectedSegmentIndex < cases.count else { return }
        settings.debugView = cases[sender.selectedSegmentIndex]
        pushSettings()
    }

    @objc private func sliderChanged(_ sender: UISlider) {
        settings.ssaoRadius = radiusSlider.value
        settings.ssaoIntensity = intensitySlider.value
        settings.bloomThreshold = thresholdSlider.value
        pushSettings()
    }

    @objc private func grainChanged(_ sender: UISwitch) {
        settings.filmGrainEnabled = sender.isOn
        pushSettings()
    }

    @objc private func perfOverlayChanged(_ sender: UISwitch) {
        settings.showPerformanceOverlay = sender.isOn
        pushSettings()
    }

    @objc private func debugInfoChanged(_ sender: UISwitch) {
        settings.showDebugInfo = sender.isOn
        pushSettings()
    }

    @objc private func motionBlurChanged(_ sender: UISwitch) {
        settings.motionBlurEnabled = sender.isOn
        pushSettings()
    }

    @objc private func bloomChanged(_ sender: UISwitch) {
        settings.bloomEnabled = sender.isOn
        pushSettings()
    }

    @objc private func cameraShakeChanged(_ sender: UISwitch) {
        settings.cameraShakeEnabled = sender.isOn
        pushSettings()
    }

    @objc private func doneTapped() {
        onClose?()
    }

    private func pushSettings() {
        let safe = settings.clamped()
        settings = safe
        refreshLabels()
        onSettingsChanged?(safe)
    }
}
