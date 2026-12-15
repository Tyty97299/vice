import CoreGraphics
import Metal
import MetalKit
import os
import QuartzCore
import UIKit

/// Values the HUD displays for one reporting window.
struct HUDModel {
    let fps: Double
    let frameMs: Double
    let cpuMs: Double
    let gpuMs: Double?
    let passes: [PassTiming]
    let gpuPassAvailable: Bool
    let exposure: Double
    let ssaoRadius: Float
    let bloomThreshold: Float
    let qualityTitle: String
    let skyTitle: String
    let debugTitle: String
    let reflectionTitle: String
    let edrActive: Bool
    let edrHeadroom: Float
}

final class GameViewController: UIViewController, MTKViewDelegate {
    private let metalView: MTKView
    private let hud = GameHUDView(frame: .zero)
    private let overlay = GraphicsSettingsOverlay(frame: .zero)
    private let settingsButton = UIButton(type: .system)
    private let metrics = FrameMetrics(reportInterval: 1.0)
    private let settingsStore: GraphicsSettingsStore
    private let deviceLogger = Logger(subsystem: "com.tyty97299.vice", category: "Device")
    private let frameLogger = Logger(subsystem: "com.tyty97299.vice", category: "Frame")

    private var settings: RenderSettings
    private var renderer: Renderer?
    private var startupError: String?
    private weak var displayScreen: UIScreen?
    private var edrActive = false
    private var edrHeadroom: Float = 1.0

    init() {
        let store = GraphicsSettingsStore()
        let loadedSettings = store.load()
        self.settingsStore = store
        self.settings = loadedSettings

        let device = MTLCreateSystemDefaultDevice()
        self.metalView = MTKView(frame: .zero, device: device)
        super.init(nibName: nil, bundle: nil)

        guard let device = device else {
            startupError = "This device has no Metal GPU."
            return
        }

        do {
            let renderer = try Renderer(device: device, settings: loadedSettings)
            self.renderer = renderer
            let timestampState = renderer.gpuPassTimingSupported ? "on" : "off"
            deviceLogger.notice(
                "\(renderer.capabilities.summary, privacy: .public) gpu_pass_timestamps=\(timestampState, privacy: .public)"
            )
        } catch {
            startupError = error.localizedDescription
            deviceLogger.error("Renderer setup failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        configureMetalView()
        configureHierarchy()

        if let startupError = startupError {
            showStartupError(startupError)
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        displayScreen = view.window?.windowScene?.screen
        applySettings(reconfigureDisplay: true)
        updateOverlayStatus()
    }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        .landscape
    }

    override var prefersStatusBarHidden: Bool {
        true
    }

    override var prefersHomeIndicatorAutoHidden: Bool {
        true
    }

    // MARK: - Setup

    private func configureMetalView() {
        metalView.translatesAutoresizingMaskIntoConstraints = false
        metalView.colorPixelFormat = renderer?.outputPixelFormat ?? Renderer.sdrPixelFormat
        metalView.depthStencilPixelFormat = .invalid
        metalView.clearColor = MTLClearColor(red: 0.012, green: 0.010, blue: 0.026, alpha: 1.0)
        metalView.framebufferOnly = true
        metalView.autoResizeDrawable = true
        metalView.preferredFramesPerSecond = 60
        metalView.enableSetNeedsDisplay = false
        metalView.isPaused = (renderer == nil)
        metalView.delegate = self
    }

    private func configureHierarchy() {
        view.addSubview(metalView)
        view.addSubview(hud)
        configureSettingsButton()
        view.addSubview(settingsButton)
        view.addSubview(overlay)

        hud.translatesAutoresizingMaskIntoConstraints = false
        overlay.translatesAutoresizingMaskIntoConstraints = false
        overlay.onSettingsChanged = { [weak self] newSettings in
            self?.userChangedSettings(newSettings)
        }
        overlay.onClose = { [weak self] in
            self?.overlay.isHidden = true
        }

        NSLayoutConstraint.activate([
            metalView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            metalView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            metalView.topAnchor.constraint(equalTo: view.topAnchor),
            metalView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            hud.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hud.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hud.topAnchor.constraint(equalTo: view.topAnchor),
            hud.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            overlay.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            overlay.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            overlay.topAnchor.constraint(equalTo: view.topAnchor),
            overlay.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            settingsButton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -20),
            settingsButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -14),
            settingsButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 48),
            settingsButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 116)
        ])

        if let renderer = renderer {
            hud.setHardwareRayTracing(renderer.capabilities.supportsRayTracing)
        }
    }

    private func configureSettingsButton() {
        settingsButton.translatesAutoresizingMaskIntoConstraints = false
        settingsButton.setTitle("GRAPHICS", for: .normal)
        settingsButton.setTitleColor(.white, for: .normal)
        settingsButton.titleLabel?.font = UIFont.systemFont(ofSize: 12, weight: .bold)
        settingsButton.backgroundColor = UIColor(red: 0.06, green: 0.07, blue: 0.12, alpha: 0.66)
        settingsButton.layer.cornerRadius = 22
        settingsButton.layer.cornerCurve = .continuous
        settingsButton.layer.borderWidth = 0.5
        settingsButton.layer.borderColor = UIColor.white.withAlphaComponent(0.24).cgColor
        settingsButton.accessibilityLabel = "Graphics settings"
        settingsButton.addTarget(self, action: #selector(openGraphics), for: .touchUpInside)
    }

    private func showStartupError(_ message: String) {
        hud.isHidden = true
        metalView.isHidden = true
        settingsButton.isHidden = true

        let label = UILabel()
        label.translatesAutoresizingMaskIntoConstraints = false
        label.numberOfLines = 0
        label.textAlignment = .center
        label.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        label.textColor = UIColor(white: 1.0, alpha: 0.86)
        label.text = "Vice could not start the Metal renderer.\n\(message)"
        view.addSubview(label)

        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            label.leadingAnchor.constraint(
                greaterThanOrEqualTo: view.safeAreaLayoutGuide.leadingAnchor,
                constant: 32
            ),
            label.trailingAnchor.constraint(
                lessThanOrEqualTo: view.safeAreaLayoutGuide.trailingAnchor,
                constant: -32
            )
        ])
    }

    // MARK: - Settings and EDR

    @objc private func openGraphics() {
        refreshEDRHeadroom()
        overlay.show(settings: settings, status: currentStatusText())
        view.bringSubviewToFront(overlay)
    }

    private func userChangedSettings(_ newSettings: RenderSettings) {
        settings = newSettings.clamped()
        settingsStore.save(settings)
        applySettings(reconfigureDisplay: true)
        updateOverlayStatus()
    }

    private func applySettings(reconfigureDisplay: Bool) {
        guard let renderer = renderer else { return }
        settings = settings.clamped()
        renderer.apply(settings: settings)

        let screen = displayScreen ?? view.window?.windowScene?.screen
        let potential = Float(screen?.potentialEDRHeadroom ?? 1.0)
        let current = Float(screen?.currentEDRHeadroom ?? 1.0)
        let wantsEDR = settings.quality.allowsEDR && potential > 1.05
        let targetFormat = wantsEDR ? Renderer.edrPixelFormat : Renderer.sdrPixelFormat

        if reconfigureDisplay || metalView.colorPixelFormat != targetFormat || edrActive != wantsEDR {
            configureDisplay(wantsEDR: wantsEDR, targetFormat: targetFormat, screenHeadroom: current)
        } else if edrActive {
            let clamped = current.isFinite ? min(max(current, 1.0), 4.0) : 1.0
            edrHeadroom = clamped
            renderer.setEDRHeadroom(clamped)
        }
    }

    private func configureDisplay(wantsEDR: Bool, targetFormat: MTLPixelFormat, screenHeadroom: Float) {
        guard let renderer = renderer else { return }
        // The renderer switches its tone-map pipeline first. If that fails it
        // keeps its old format, and the view follows the renderer's answer.
        _ = renderer.setOutputPixelFormat(targetFormat)
        let actualFormat = renderer.outputPixelFormat
        let finalEDR = actualFormat == Renderer.edrPixelFormat && wantsEDR

        if let layer = metalView.layer as? CAMetalLayer {
            layer.wantsExtendedDynamicRangeContent = finalEDR
            let colorSpaceName = finalEDR ? CGColorSpace.extendedLinearDisplayP3 : CGColorSpace.sRGB
            if let colorSpace = CGColorSpace(name: colorSpaceName) {
                layer.colorspace = colorSpace
            }
        }
        if metalView.colorPixelFormat != actualFormat {
            metalView.colorPixelFormat = actualFormat
        }

        edrActive = actualFormat == Renderer.edrPixelFormat
        if edrActive {
            let clamped = screenHeadroom.isFinite ? min(max(screenHeadroom, 1.0), 4.0) : 1.0
            edrHeadroom = clamped
        } else {
            edrHeadroom = 1.0
        }
        renderer.setEDRHeadroom(edrHeadroom)
    }

    private func refreshEDRHeadroom() {
        guard edrActive, let renderer = renderer else { return }
        guard let screen = displayScreen ?? view.window?.windowScene?.screen else { return }
        let raw = Float(screen.currentEDRHeadroom)
        let clamped = raw.isFinite ? min(max(raw, 1.0), 4.0) : 1.0
        edrHeadroom = clamped
        renderer.setEDRHeadroom(clamped)
    }

    private func currentStatusText() -> String {
        guard let renderer = renderer else { return "Renderer unavailable." }
        let edrText: String
        if edrActive {
            edrText = String(format: "EDR on, %.2fx headroom", edrHeadroom)
        } else if settings.quality.allowsEDR {
            edrText = "EDR off: SDR ACES fallback"
        } else {
            edrText = "SDR output on Low quality"
        }
        let reflectionText: String
        switch renderer.reflectionBackend {
        case .rayTraced:
            reflectionText = "Reflections: RT (hardware ray tracing)"
        case .screenSpace:
            reflectionText = renderer.capabilities.supportsRayTracing
                ? "Reflections: SSR fallback (RT setup failed)"
                : "Reflections: SSR fallback (no ray tracing)"
        case .cubemap:
            reflectionText = "Reflections: cubemap"
        }
        let timingText = renderer.gpuPassTimingSupported
            ? "GPU pass timestamps ready"
            : "No GPU pass timestamps: CPU encode times only"
        let rtText = renderer.capabilities.supportsRayTracing ? "HW RT capable" : "no HW RT"
        return "\(reflectionText) · \(edrText) · \(timingText) · \(rtText)"
    }

    private func updateOverlayStatus() {
        if !overlay.isHidden {
            overlay.updateStatus(currentStatusText())
        }
    }

    // MARK: - MTKViewDelegate

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        // Offscreen targets are rebuilt from the drawable size in Renderer.draw(in:).
    }

    func draw(in view: MTKView) {
        guard let renderer = renderer else { return }
        refreshEDRHeadroom()

        let timestamp = CACurrentMediaTime()
        let sample = metrics.record(at: timestamp)
        renderer.draw(in: view)

        if let sample = sample {
            let timing = renderer.latestTiming
            let model = HUDModel(
                fps: sample.fps,
                frameMs: sample.averageMs,
                cpuMs: timing.cpuMs,
                gpuMs: timing.gpuMs,
                passes: timing.passes,
                gpuPassAvailable: timing.gpuPassTimingAvailable,
                exposure: timing.exposure,
                ssaoRadius: settings.ssaoRadius,
                bloomThreshold: settings.bloomThreshold,
                qualityTitle: settings.quality.title,
                skyTitle: settings.sky.title,
                debugTitle: settings.debugView.title,
                reflectionTitle: renderer.reflectionBackend.title,
                edrActive: edrActive,
                edrHeadroom: edrHeadroom
            )
            hud.update(model)
            log(sample: sample, timing: timing)
            updateOverlayStatus()
        }
    }

    private func log(sample: FrameSample, timing: FrameTimingSnapshot) {
        func msText(_ value: Double?) -> String {
            guard let value = value, value.isFinite else { return "--" }
            return String(format: "%.2f", value)
        }
        func pass(_ kind: PassKind, gpu: Bool) -> String {
            guard let entry = timing.passes.first(where: { $0.kind == kind }) else { return "--" }
            return msText(gpu ? entry.gpuMs : entry.cpuMs)
        }

        let fpsText = String(format: "%.1f", sample.fps)
        let intervalText = String(format: "%.2f", sample.averageMs)
        let worstText = String(format: "%.2f", sample.worstMs)
        let source = timing.gpuPassTimingAvailable ? "gpu" : "cpu"
        let gpuPassText = timing.gpuPassTimingAvailable ? "on" : "off"
        guard let renderer = renderer else { return }
        let reflMode = renderer.reflectionBackend.rawValue
        let reflTitle = renderer.reflectionBackend.title
        let hwRTText = renderer.capabilities.supportsRayTracing ? "on" : "off"
        let rtReadyText = renderer.rayTracingReady ? "ready" : "fallback"
        let edrText = edrActive ? "on" : "off"
        let headroomText = String(format: "%.2f", edrHeadroom)
        let exposureText = String(format: "%.3f", timing.exposure)
        let avgLumText = String(format: "%.4f", timing.averageLuminance)
        let targetText = String(format: "%.3f", timing.targetExposure)
        let scaleText = String(format: "%.2f", settings.quality.renderScale)
        let message = "frame_stats fps=\(fpsText) interval_ms=\(intervalText) worst_ms=\(worstText) "
            + "cpu_ms=\(msText(timing.cpuMs)) gpu_ms=\(msText(timing.gpuMs)) "
            + "gpu_pass_timing=\(gpuPassText) pass_ms_source=\(source) "
            + "gpu_passes_ms shdw=\(pass(.shadow, gpu: true)) scen=\(pass(.scene, gpu: true)) refl=\(pass(.reflections, gpu: true)) "
            + "ssao=\(pass(.ssao, gpu: true)) blur=\(pass(.ssaoBlur, gpu: true)) "
            + "bloom=\(pass(.bloom, gpu: true)) expo=\(pass(.exposure, gpu: true)) tone=\(pass(.toneMap, gpu: true)) "
            + "cpu_passes_ms shdw=\(pass(.shadow, gpu: false)) scen=\(pass(.scene, gpu: false)) refl=\(pass(.reflections, gpu: false)) "
            + "ssao=\(pass(.ssao, gpu: false)) blur=\(pass(.ssaoBlur, gpu: false)) "
            + "bloom=\(pass(.bloom, gpu: false)) expo=\(pass(.exposure, gpu: false)) tone=\(pass(.toneMap, gpu: false)) "
            + "reflection_ms cpu=\(pass(.reflections, gpu: false)) gpu=\(pass(.reflections, gpu: true)) "
            + "reflection_mode=\(reflMode) reflection_label=\(reflTitle) hw_rt=\(hwRTText) rt_state=\(rtReadyText) "
            + "exposure=\(exposureText) avg_lum=\(avgLumText) target_exposure=\(targetText) "
            + "quality=\(settings.quality.rawValue) sky=\(settings.sky.rawValue) debug=\(settings.debugView.rawValue) "
            + "edr=\(edrText) edr_headroom=\(headroomText) render_scale=\(scaleText) "
            + "ssao_radius=\(String(format: "%.2f", settings.ssaoRadius)) "
            + "ssao_intensity=\(String(format: "%.2f", settings.ssaoIntensity)) "
            + "bloom_threshold=\(String(format: "%.2f", settings.bloomThreshold)) "
            + "frames=\(String(sample.frameCount))"
        frameLogger.info("\(message, privacy: .public)")
    }
}

/// Floating glass HUD. It shows only measured values and lets touches pass
/// through to the game view except for the separate Graphics button.
final class GameHUDView: UIView {
    private let titlePanel = GameHUDView.makePanel()
    private let statsPanel = GameHUDView.makePanel()
    private let titleLabel = UILabel()
    private let editionLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let modeLabel = UILabel()
    private let fpsValue = GameHUDView.makeValueLabel()
    private let frameValue = GameHUDView.makeValueLabel()
    private let cpuValue = GameHUDView.makeValueLabel()
    private let gpuValue = GameHUDView.makeValueLabel()
    private let rtValue = GameHUDView.makeValueLabel()
    private let cpuPassLabel = GameHUDView.makePassLabel()
    private let gpuPassLabel = GameHUDView.makePassLabel()
    private let tuneLabel = GameHUDView.makePassLabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        setUp()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(_ model: HUDModel) {
        fpsValue.text = "\(Int(model.fps.rounded()))"
        frameValue.text = String(format: "%.1f ms", model.frameMs)
        cpuValue.text = String(format: "%.1f ms", model.cpuMs)
        if let gpuMs = model.gpuMs, gpuMs.isFinite {
            gpuValue.text = String(format: "%.1f ms", gpuMs)
        } else {
            gpuValue.text = "--"
        }

        cpuPassLabel.text = passLine(prefix: "CPU", passes: model.passes, useGPU: false)
        if model.gpuPassAvailable {
            gpuPassLabel.text = passLine(prefix: "GPU", passes: model.passes, useGPU: true)
        } else {
            gpuPassLabel.text = "GPU  pass timestamps not available; CPU encode times above"
        }

        let exposure = String(format: "%.2f", model.exposure)
        let radius = String(format: "%.2f", model.ssaoRadius)
        let threshold = String(format: "%.2f", model.bloomThreshold)
        let reflEntry = model.passes.first(where: { $0.kind == .reflections })
        let reflRaw = model.gpuPassAvailable ? (reflEntry?.gpuMs ?? reflEntry?.cpuMs) : reflEntry?.cpuMs
        let reflCost: String
        if let reflRaw = reflRaw, reflRaw.isFinite {
            reflCost = String(format: "%.2f ms", reflRaw)
        } else {
            reflCost = "--"
        }
        tuneLabel.text = "AUTO EXP \(exposure)  ·  AO \(radius) m  ·  BLOOM \(threshold)  ·  REFL \(reflCost)  ·  \(model.debugTitle.uppercased())"

        let output = model.edrActive ? String(format: "EDR %.1fx", model.edrHeadroom) : "SDR"
        modeLabel.text = "\(model.qualityTitle.uppercased())  ·  \(model.skyTitle.uppercased())  ·  \(output)  ·  REFL \(model.reflectionTitle)"
    }

    func setHardwareRayTracing(_ available: Bool) {
        rtValue.text = available ? "READY" : "NONE"
        rtValue.textColor = available
            ? UIColor(red: 0.42, green: 1.0, blue: 0.80, alpha: 1.0)
            : UIColor(white: 1.0, alpha: 0.72)
        rtValue.accessibilityLabel = available
            ? "Hardware ray tracing available"
            : "Hardware ray tracing not available"
    }

    private func passLine(prefix: String, passes: [PassTiming], useGPU: Bool) -> String {
        var parts: [String] = [prefix]
        for kind in PassKind.allCases {
            let value = passes.first(where: { $0.kind == kind })
            let raw = useGPU ? value?.gpuMs : value?.cpuMs
            let text: String
            if let raw = raw, raw.isFinite {
                text = String(format: "%.2f", raw)
            } else {
                text = "--"
            }
            parts.append("\(kind.shortTitle) \(text)")
        }
        return parts.joined(separator: " ")
    }

    // MARK: - Layout

    private func setUp() {
        addSubview(titlePanel)
        addSubview(statsPanel)

        titleLabel.attributedText = NSAttributedString(
            string: "VICE",
            attributes: [
                .font: UIFont.systemFont(ofSize: 20, weight: .heavy),
                .foregroundColor: UIColor.white,
                .kern: 4.0
            ]
        )
        titleLabel.setContentHuggingPriority(.required, for: .horizontal)
        titleLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        titleLabel.accessibilityLabel = "Vice, M2 Night Drive build"

        editionLabel.text = "M2"
        editionLabel.font = UIFont.systemFont(ofSize: 9, weight: .bold)
        editionLabel.textColor = UIColor(white: 1.0, alpha: 0.78)
        editionLabel.backgroundColor = UIColor.white.withAlphaComponent(0.12)
        editionLabel.textAlignment = .center
        editionLabel.layer.cornerRadius = 7
        editionLabel.layer.masksToBounds = true
        editionLabel.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            editionLabel.widthAnchor.constraint(equalToConstant: 34),
            editionLabel.heightAnchor.constraint(equalToConstant: 20)
        ])

        subtitleLabel.text = "NIGHT DRIVE · OCEAN DRIVE"
        subtitleLabel.font = UIFont.systemFont(ofSize: 9, weight: .medium)
        subtitleLabel.textColor = UIColor(white: 1.0, alpha: 0.62)

        modeLabel.text = "HIGH · NIGHT · SDR · REFL RT"
        modeLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 9, weight: .semibold)
        modeLabel.textColor = UIColor(red: 0.62, green: 0.94, blue: 1.0, alpha: 0.92)
        modeLabel.adjustsFontSizeToFitWidth = true
        modeLabel.minimumScaleFactor = 0.7

        let titleRow = UIStackView(arrangedSubviews: [titleLabel, editionLabel])
        titleRow.axis = .horizontal
        titleRow.alignment = .center
        titleRow.spacing = 8

        let titleStack = UIStackView(arrangedSubviews: [titleRow, subtitleLabel, modeLabel])
        titleStack.axis = .vertical
        titleStack.alignment = .leading
        titleStack.spacing = 3
        titleStack.translatesAutoresizingMaskIntoConstraints = false
        titlePanel.contentView.addSubview(titleStack)

        NSLayoutConstraint.activate([
            titleStack.leadingAnchor.constraint(equalTo: titlePanel.contentView.leadingAnchor, constant: 14),
            titleStack.trailingAnchor.constraint(equalTo: titlePanel.contentView.trailingAnchor, constant: -14),
            titleStack.topAnchor.constraint(equalTo: titlePanel.contentView.topAnchor, constant: 8),
            titleStack.bottomAnchor.constraint(equalTo: titlePanel.contentView.bottomAnchor, constant: -9)
        ])

        // Metrics row.
        let fpsColumn = GameHUDView.makeStatColumn(caption: "FPS", valueLabel: fpsValue, minWidth: 26)
        let frameColumn = GameHUDView.makeStatColumn(caption: "FRAME", valueLabel: frameValue, minWidth: 52)
        let cpuColumn = GameHUDView.makeStatColumn(caption: "CPU", valueLabel: cpuValue, minWidth: 48)
        let gpuColumn = GameHUDView.makeStatColumn(caption: "GPU", valueLabel: gpuValue, minWidth: 48)
        let rtColumn = GameHUDView.makeStatColumn(caption: "HW RT", valueLabel: rtValue, minWidth: 40)

        let metricsRow = UIStackView(arrangedSubviews: [
            fpsColumn,
            GameHUDView.makeDivider(),
            frameColumn,
            GameHUDView.makeDivider(),
            cpuColumn,
            GameHUDView.makeDivider(),
            gpuColumn,
            GameHUDView.makeDivider(),
            rtColumn
        ])
        metricsRow.axis = .horizontal
        metricsRow.alignment = .center
        metricsRow.spacing = 8

        let statsStack = UIStackView(arrangedSubviews: [metricsRow, cpuPassLabel, gpuPassLabel, tuneLabel])
        statsStack.axis = .vertical
        statsStack.alignment = .leading
        statsStack.spacing = 3
        statsStack.translatesAutoresizingMaskIntoConstraints = false
        statsPanel.contentView.addSubview(statsStack)

        NSLayoutConstraint.activate([
            statsStack.leadingAnchor.constraint(equalTo: statsPanel.contentView.leadingAnchor, constant: 12),
            statsStack.trailingAnchor.constraint(equalTo: statsPanel.contentView.trailingAnchor, constant: -12),
            statsStack.topAnchor.constraint(equalTo: statsPanel.contentView.topAnchor, constant: 8),
            statsStack.bottomAnchor.constraint(equalTo: statsPanel.contentView.bottomAnchor, constant: -8)
        ])

        NSLayoutConstraint.activate([
            titlePanel.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor, constant: 20),
            titlePanel.topAnchor.constraint(equalTo: safeAreaLayoutGuide.topAnchor, constant: 12),
            titlePanel.trailingAnchor.constraint(lessThanOrEqualTo: statsPanel.leadingAnchor, constant: -8),

            statsPanel.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor, constant: -20),
            statsPanel.topAnchor.constraint(equalTo: safeAreaLayoutGuide.topAnchor, constant: 12)
        ])
    }

    private static func makePanel() -> UIVisualEffectView {
        let panel = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterialDark))
        panel.translatesAutoresizingMaskIntoConstraints = false
        panel.layer.cornerRadius = 20
        panel.layer.cornerCurve = .continuous
        panel.clipsToBounds = true
        panel.layer.borderWidth = 0.5
        panel.layer.borderColor = UIColor.white.withAlphaComponent(0.16).cgColor
        return panel
    }

    private static func makeValueLabel() -> UILabel {
        let label = UILabel()
        label.translatesAutoresizingMaskIntoConstraints = false
        label.text = "--"
        label.font = UIFont.monospacedDigitSystemFont(ofSize: 14, weight: .semibold)
        label.textColor = .white
        label.lineBreakMode = .byClipping
        return label
    }

    private static func makePassLabel() -> UILabel {
        let label = UILabel()
        label.translatesAutoresizingMaskIntoConstraints = false
        label.text = "--"
        label.font = UIFont.monospacedDigitSystemFont(ofSize: 8.5, weight: .medium)
        label.textColor = UIColor(white: 1.0, alpha: 0.74)
        label.lineBreakMode = .byTruncatingTail
        label.numberOfLines = 1
        return label
    }

    private static func makeStatColumn(
        caption: String,
        valueLabel: UILabel,
        minWidth: CGFloat
    ) -> UIStackView {
        let captionLabel = UILabel()
        captionLabel.attributedText = NSAttributedString(
            string: caption,
            attributes: [
                .font: UIFont.systemFont(ofSize: 8, weight: .semibold),
                .foregroundColor: UIColor(white: 1.0, alpha: 0.55),
                .kern: 0.8
            ]
        )
        valueLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: minWidth).isActive = true

        let column = UIStackView(arrangedSubviews: [captionLabel, valueLabel])
        column.axis = .vertical
        column.alignment = .leading
        column.spacing = 0
        return column
    }

    private static func makeDivider() -> UIView {
        let divider = UIView()
        divider.translatesAutoresizingMaskIntoConstraints = false
        divider.backgroundColor = UIColor.white.withAlphaComponent(0.14)
        NSLayoutConstraint.activate([
            divider.widthAnchor.constraint(equalToConstant: 1),
            divider.heightAnchor.constraint(equalToConstant: 26)
        ])
        return divider
    }
}
