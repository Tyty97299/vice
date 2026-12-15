import Metal
import MetalKit
import os
import QuartzCore
import UIKit

final class GameViewController: UIViewController, MTKViewDelegate {
    private let metalView: MTKView
    private let hud = GameHUDView(frame: .zero)
    private let metrics = FrameMetrics(reportInterval: 1.0)
    private let deviceLogger = Logger(subsystem: "com.tyty97299.vice", category: "Device")
    private let frameLogger = Logger(subsystem: "com.tyty97299.vice", category: "Frame")

    private var renderer: Renderer?
    private var startupError: String?

    init() {
        let device = MTLCreateSystemDefaultDevice()
        self.metalView = MTKView(frame: .zero, device: device)
        super.init(nibName: nil, bundle: nil)

        guard let device = device else {
            startupError = "This device has no Metal GPU."
            return
        }

        do {
            let renderer = try Renderer(device: device)
            self.renderer = renderer
            deviceLogger.notice("\(renderer.capabilities.summary, privacy: .public)")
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

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        .landscape
    }

    override var prefersStatusBarHidden: Bool {
        true
    }

    override var prefersHomeIndicatorAutoHidden: Bool {
        true
    }

    private func configureMetalView() {
        metalView.translatesAutoresizingMaskIntoConstraints = false
        metalView.colorPixelFormat = Renderer.drawablePixelFormat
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

        hud.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            metalView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            metalView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            metalView.topAnchor.constraint(equalTo: view.topAnchor),
            metalView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            hud.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hud.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hud.topAnchor.constraint(equalTo: view.topAnchor),
            hud.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        if let renderer = renderer {
            hud.setHardwareRayTracing(renderer.capabilities.supportsRayTracing)
        }
    }

    private func showStartupError(_ message: String) {
        hud.isHidden = true
        metalView.isHidden = true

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

    // MARK: - MTKViewDelegate

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        // Offscreen targets are rebuilt from the drawable size in Renderer.draw(in:).
    }

    func draw(in view: MTKView) {
        guard let renderer = renderer else { return }

        let timestamp = CACurrentMediaTime()
        if let sample = metrics.record(at: timestamp) {
            let fps = sample.fps
            let averageMs = sample.averageMs
            DispatchQueue.main.async { [weak self] in
                self?.hud.update(fps: fps, frameMs: averageMs)
            }
            log(sample: sample)
        }

        renderer.draw(in: view)
    }

    private func log(sample: FrameSample) {
        let fpsText = String(format: "%.1f", sample.fps)
        let averageText = String(format: "%.2f", sample.averageMs)
        let worstText = String(format: "%.2f", sample.worstMs)
        let frameText = String(sample.frameCount)
        frameLogger.info(
            "frame_stats fps=\(fpsText, privacy: .public) avg_ms=\(averageText, privacy: .public) worst_ms=\(worstText, privacy: .public) frames=\(frameText, privacy: .public)"
        )
    }
}

/// Small floating glass HUD that shows only measured values. It is decorative
/// for now and lets touches through to the game view.
final class GameHUDView: UIView {
    private let titlePanel = GameHUDView.makePanel()
    private let statsPanel = GameHUDView.makePanel()
    private let titleLabel = UILabel()
    private let editionLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let fpsValue = GameHUDView.makeValueLabel()
    private let frameValue = GameHUDView.makeValueLabel()
    private let rtValue = GameHUDView.makeValueLabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        setUp()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(fps: Double, frameMs: Double) {
        fpsValue.text = "\(Int(fps.rounded()))"
        frameValue.text = String(format: "%.1f ms", frameMs)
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

    private func setUp() {
        addSubview(titlePanel)
        addSubview(statsPanel)

        // Title panel.
        titleLabel.attributedText = NSAttributedString(
            string: "VICE",
            attributes: [
                .font: UIFont.systemFont(ofSize: 22, weight: .heavy),
                .foregroundColor: UIColor.white,
                .kern: 5.0
            ]
        )
        titleLabel.setContentHuggingPriority(.required, for: .horizontal)
        titleLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        titleLabel.accessibilityLabel = "Vice, first light prototype"

        editionLabel.text = "FIRST LIGHT"
        editionLabel.font = UIFont.systemFont(ofSize: 9, weight: .bold)
        editionLabel.textColor = UIColor(white: 1.0, alpha: 0.74)
        editionLabel.backgroundColor = UIColor.white.withAlphaComponent(0.12)
        editionLabel.textAlignment = .center
        editionLabel.layer.cornerRadius = 7
        editionLabel.layer.masksToBounds = true
        editionLabel.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            editionLabel.widthAnchor.constraint(equalToConstant: 86),
            editionLabel.heightAnchor.constraint(equalToConstant: 20)
        ])

        subtitleLabel.text = "MARISOL · 1987  /  RENDERER PROTOTYPE"
        subtitleLabel.font = UIFont.systemFont(ofSize: 10, weight: .medium)
        subtitleLabel.textColor = UIColor(white: 1.0, alpha: 0.62)

        let titleRow = UIStackView(arrangedSubviews: [titleLabel, editionLabel])
        titleRow.axis = .horizontal
        titleRow.alignment = .center
        titleRow.spacing = 8

        let titleStack = UIStackView(arrangedSubviews: [titleRow, subtitleLabel])
        titleStack.axis = .vertical
        titleStack.alignment = .leading
        titleStack.spacing = 4
        titleStack.translatesAutoresizingMaskIntoConstraints = false
        titlePanel.contentView.addSubview(titleStack)

        NSLayoutConstraint.activate([
            titleStack.leadingAnchor.constraint(equalTo: titlePanel.contentView.leadingAnchor, constant: 14),
            titleStack.trailingAnchor.constraint(equalTo: titlePanel.contentView.trailingAnchor, constant: -14),
            titleStack.topAnchor.constraint(equalTo: titlePanel.contentView.topAnchor, constant: 9),
            titleStack.bottomAnchor.constraint(equalTo: titlePanel.contentView.bottomAnchor, constant: -10)
        ])

        // Stats panel.
        let fpsColumn = GameHUDView.makeStatColumn(caption: "FPS", valueLabel: fpsValue, minWidth: 34)
        let frameColumn = GameHUDView.makeStatColumn(caption: "FRAME", valueLabel: frameValue, minWidth: 66)
        let rtColumn = GameHUDView.makeStatColumn(caption: "HW RT", valueLabel: rtValue, minWidth: 48)

        let statsRow = UIStackView(arrangedSubviews: [
            fpsColumn,
            GameHUDView.makeDivider(),
            frameColumn,
            GameHUDView.makeDivider(),
            rtColumn
        ])
        statsRow.axis = .horizontal
        statsRow.alignment = .center
        statsRow.spacing = 12
        statsRow.translatesAutoresizingMaskIntoConstraints = false
        statsPanel.contentView.addSubview(statsRow)

        NSLayoutConstraint.activate([
            statsRow.leadingAnchor.constraint(equalTo: statsPanel.contentView.leadingAnchor, constant: 14),
            statsRow.trailingAnchor.constraint(equalTo: statsPanel.contentView.trailingAnchor, constant: -14),
            statsRow.topAnchor.constraint(equalTo: statsPanel.contentView.topAnchor, constant: 8),
            statsRow.bottomAnchor.constraint(equalTo: statsPanel.contentView.bottomAnchor, constant: -9)
        ])

        NSLayoutConstraint.activate([
            titlePanel.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor, constant: 20),
            titlePanel.topAnchor.constraint(equalTo: safeAreaLayoutGuide.topAnchor, constant: 14),
            titlePanel.trailingAnchor.constraint(lessThanOrEqualTo: statsPanel.leadingAnchor, constant: -12),

            statsPanel.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor, constant: -20),
            statsPanel.topAnchor.constraint(equalTo: safeAreaLayoutGuide.topAnchor, constant: 14)
        ])
    }

    private static func makePanel() -> UIVisualEffectView {
        let panel = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterialDark))
        panel.translatesAutoresizingMaskIntoConstraints = false
        panel.layer.cornerRadius = 22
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
        label.font = UIFont.monospacedDigitSystemFont(ofSize: 16, weight: .semibold)
        label.textColor = .white
        label.lineBreakMode = .byClipping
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
                .font: UIFont.systemFont(ofSize: 9, weight: .semibold),
                .foregroundColor: UIColor(white: 1.0, alpha: 0.55),
                .kern: 1.1
            ]
        )
        valueLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: minWidth).isActive = true

        let column = UIStackView(arrangedSubviews: [captionLabel, valueLabel])
        column.axis = .vertical
        column.alignment = .leading
        column.spacing = 1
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
