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
    let chunksLoaded: Int
    let chunksTotal: Int
    let memoryBytes: UInt64
    let stamina: Float
    let clockText: String
    let pedestrians: Int
    let wantedStars: Int
}

final class GameViewController: UIViewController, MTKViewDelegate {
    private let metalView: MTKView
    private let cameraInputView = UIView(frame: .zero)
    private let hud = GameHUDView(frame: .zero)
    private let overlay = GraphicsSettingsOverlay(frame: .zero)
    private let settingsButton = UIButton(type: .system)
    private let phoneButton = UIButton(type: .system)
    private let interactButton = UIButton(type: .custom)
    private let moveStick = MoveStickView(frame: .zero)
    private let jumpButton = UIButton(type: .custom)
    private let runButton = UIButton(type: .custom)
    private let sprintButton = UIButton(type: .custom)
    private let carButton = UIButton(type: .custom)
    private let hornButton = UIButton(type: .custom)
    private let handbrakeButton = UIButton(type: .custom)
    // M13 combat controls and HUD.
    private let punchButton = UIButton(type: .custom)
    private let heavyButton = UIButton(type: .custom)
    private let aimButton = UIButton(type: .custom)
    private let dodgeButton = UIButton(type: .custom)
    private let reloadButton = UIButton(type: .custom)
    // M14 shoulder swap and first-person player view.
    private let shoulderButton = UIButton(type: .custom)
    private let playerView = M14PlayerView(frame: .zero)
    private let crosshairView = M13CrosshairView(frame: .zero)
    private let weaponHUDView = M13WeaponHUDView(frame: .zero)
    private let vehiclePanel = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterialDark))
    private let vehicleLabel = UILabel()
    private let minimapView = MinimapView(frame: .zero)
    private let wantedHUD = WantedHUDView(frame: .zero)
    private let cashHUD = CashHUDView(frame: .zero)
    private let missionHUD = MissionHUDView(frame: .zero)
    private let phoneMenu = PhoneMenuView(frame: .zero)
    private let shopOverlay = ShopOverlayView(frame: .zero)
    private let interiorFadeView = InteriorFadeView(frame: .zero)
    private let m12HUD = M12StatusHUDView(frame: .zero)
    private let downOverlay = M12DownOverlayView(frame: .zero)
    private let eventPicker = M12EventPickerView(frame: .zero)
    private var eventPickerEventID: Int? = nil
    private let performanceOverlay = PerformanceOverlayView(frame: .zero)
    private let loadingOverlay = LoadingOverlayView(frame: .zero)
    private let firstRunCard = FirstRunCardView(frame: .zero)
    private let metrics = FrameMetrics(reportInterval: 1.0)
    private let settingsStore: GraphicsSettingsStore
    private let audioSettingsStore: AudioSettingsStore
    private let controlStore: ControlSettingsStore
    private let deviceLogger = Logger(subsystem: "com.tyty97299.vice", category: "Device")
    private let frameLogger = Logger(subsystem: "com.tyty97299.vice", category: "Frame")

    private var settings: RenderSettings
    private var userQuality: GraphicsQuality
    private var adaptiveController: AdaptiveQualityController
    private var audioSettings: AudioSettings
    private var controlSettings: ControlSettings
    private lazy var audio = GameAudioEngine()
    private var renderer: Renderer?
    private var startupError: String?
    private weak var displayScreen: UIScreen?
    private var edrActive = false
    private var edrHeadroom: Float = 1.0
    private var lastMinimapRefresh: CFTimeInterval = 0.0
    private var lastPhoneRefresh: CFTimeInterval = 0.0
    private var lastAdaptiveTimestamp: CFTimeInterval = 0.0
    private var loadingStartTime: CFTimeInterval = 0.0
    private var loadingDismissed = false
    private var systemSuspended = false
    private var rightHandedConstraints: [NSLayoutConstraint] = []
    private var leftHandedConstraints: [NSLayoutConstraint] = []
    private var leftHandedLayoutActive: Bool?

    init() {
        let store = GraphicsSettingsStore()
        let loadedSettings = store.load()
        self.settingsStore = store
        self.settings = loadedSettings
        self.userQuality = loadedSettings.quality
        self.adaptiveController = AdaptiveQualityController(baseQuality: loadedSettings.quality)
        let audioStore = AudioSettingsStore()
        self.audioSettingsStore = audioStore
        self.audioSettings = audioStore.load()
        let controlsStore = ControlSettingsStore()
        self.controlStore = controlsStore
        self.controlSettings = controlsStore.load()

        let device = MTLCreateSystemDefaultDevice()
        self.metalView = MTKView(frame: .zero, device: device)
        super.init(nibName: nil, bundle: nil)

        guard let device = device else {
            startupError = "This device has no Metal GPU."
            return
        }

        do {
            let renderer = try Renderer(device: device, settings: loadedSettings)
            renderer.applyControlSettings(self.controlSettings)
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
        view.isMultipleTouchEnabled = true
        configureMetalView()
        configureHierarchy()
        configureLifecycleObservers()

        if let startupError = startupError {
            loadingOverlay.isHidden = true
            showStartupError(startupError)
        } else {
            audio.apply(settings: audioSettings)
            renderer?.applyControlSettings(controlSettings)
            applyTouchLayout(leftHanded: controlSettings.leftHanded)
            applyHUDScale()
            applyPerformanceOverlayVisibility()
            firstRunCard.configure(leftHanded: controlSettings.leftHanded)
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        displayScreen = view.window?.windowScene?.screen
        if loadingStartTime <= 0.0 {
            loadingStartTime = CACurrentMediaTime()
        }
        lastAdaptiveTimestamp = 0.0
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

        // Full-screen transparent input layer for camera orbit and pinch zoom.
        cameraInputView.translatesAutoresizingMaskIntoConstraints = false
        cameraInputView.backgroundColor = .clear
        cameraInputView.isMultipleTouchEnabled = true
        view.addSubview(cameraInputView)
        configureCameraGestures()
        playerView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(playerView)

        view.addSubview(hud)
        minimapView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(minimapView)
        configureMoveStick()
        configureActionButton(jumpButton, title: "JUMP", accessibility: "Jump")
        configureActionButton(runButton, title: "RUN", accessibility: "Hold to run")
        configureActionButton(sprintButton, title: "SPRINT", accessibility: "Hold to sprint")
        configureCarButton()
        configureButtonActions()
        configureVehiclePanel()
        wantedHUD.translatesAutoresizingMaskIntoConstraints = false

        // M13.1: add every subview before any configure step activates a
        // constraint. A constraint needs a common ancestor at activation time.
        view.addSubview(moveStick)
        view.addSubview(jumpButton)
        view.addSubview(runButton)
        view.addSubview(sprintButton)
        view.addSubview(carButton)
        view.addSubview(wantedHUD)
        view.addSubview(vehiclePanel)
        view.addSubview(phoneButton)
        view.addSubview(settingsButton)
        view.addSubview(interactButton)
        view.addSubview(hornButton)
        view.addSubview(handbrakeButton)
        view.addSubview(punchButton)
        view.addSubview(heavyButton)
        view.addSubview(aimButton)
        view.addSubview(dodgeButton)
        view.addSubview(reloadButton)
        view.addSubview(shoulderButton)
        view.addSubview(cashHUD)
        view.addSubview(missionHUD)
        view.addSubview(performanceOverlay)
        view.addSubview(overlay)
        view.addSubview(phoneMenu)
        view.addSubview(shopOverlay)
        view.addSubview(interiorFadeView)
        view.addSubview(m12HUD)
        view.addSubview(crosshairView)
        view.addSubview(weaponHUDView)
        view.addSubview(downOverlay)
        view.addSubview(eventPicker)
        view.addSubview(loadingOverlay)
        view.addSubview(firstRunCard)

        configureSettingsButton()
        configureM7Controls()
        configureM8Controls()
        configureM13Controls()
        configureM7Callbacks()
        eventPicker.onChoose = { [weak self] choice in self?.eventChoiceTapped(choice) }
        eventPicker.onDismiss = { [weak self] in self?.dismissEventPicker() }
        configureM8Callbacks()
        firstRunCard.onDismiss = { [weak self] in self?.dismissFirstRunCard() }

        hud.translatesAutoresizingMaskIntoConstraints = false
        overlay.translatesAutoresizingMaskIntoConstraints = false
        overlay.onSettingsChanged = { [weak self] newSettings in
            self?.userChangedSettings(newSettings)
        }
        overlay.onClose = { [weak self] in
            self?.closeGraphicsOverlay()
        }

        let safe = view.safeAreaLayoutGuide
        viceActivateConstraints([
            metalView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            metalView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            metalView.topAnchor.constraint(equalTo: view.topAnchor),
            metalView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            cameraInputView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            cameraInputView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            cameraInputView.topAnchor.constraint(equalTo: view.topAnchor),
            cameraInputView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            hud.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hud.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hud.topAnchor.constraint(equalTo: view.topAnchor),
            hud.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            wantedHUD.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            wantedHUD.topAnchor.constraint(equalTo: safe.topAnchor, constant: 6),
            wantedHUD.widthAnchor.constraint(equalToConstant: 196),
            wantedHUD.heightAnchor.constraint(equalToConstant: 56),

            overlay.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            overlay.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            overlay.topAnchor.constraint(equalTo: view.topAnchor),
            overlay.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            // Minimap: top-right below the stats panel and cash pill.
            minimapView.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -18),
            minimapView.topAnchor.constraint(equalTo: safe.topAnchor, constant: 164),
            minimapView.widthAnchor.constraint(equalToConstant: 108),
            minimapView.heightAnchor.constraint(equalToConstant: 108),

            // Cash pill above the minimap, top-right.
            cashHUD.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -18),
            cashHUD.topAnchor.constraint(equalTo: safe.topAnchor, constant: 122),
            cashHUD.widthAnchor.constraint(equalToConstant: 156),
            cashHUD.heightAnchor.constraint(equalToConstant: 34),

            // Bottom centre: PHONE on the left, GRAPHICS on the right.
            phoneButton.trailingAnchor.constraint(equalTo: safe.centerXAnchor, constant: -4),
            phoneButton.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -8),
            phoneButton.heightAnchor.constraint(equalToConstant: 44),
            phoneButton.widthAnchor.constraint(equalToConstant: 92),

            settingsButton.leadingAnchor.constraint(equalTo: safe.centerXAnchor, constant: 4),
            settingsButton.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -8),
            settingsButton.heightAnchor.constraint(equalToConstant: 44),
            settingsButton.widthAnchor.constraint(equalToConstant: 92),

            // Car name and speed panel: bottom centre above the buttons.
            vehiclePanel.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            vehiclePanel.bottomAnchor.constraint(equalTo: settingsButton.topAnchor, constant: -8),
            vehiclePanel.heightAnchor.constraint(equalToConstant: 34),

            // Shop USE prompt: centred above PHONE / GRAPHICS.
            interactButton.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            interactButton.bottomAnchor.constraint(equalTo: phoneButton.topAnchor, constant: -8),
            interactButton.widthAnchor.constraint(equalToConstant: 248),
            interactButton.heightAnchor.constraint(equalToConstant: 44),

            // Compact performance overlay: beside the mission panel, clear of
            // the wanted stars, cash, minimap and right thumb controls.
            performanceOverlay.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 316),
            performanceOverlay.topAnchor.constraint(equalTo: safe.topAnchor, constant: 104),
            performanceOverlay.widthAnchor.constraint(equalToConstant: 224),

            // Mission panel and result banner fill the screen but ignore touches.
            missionHUD.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            missionHUD.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            missionHUD.topAnchor.constraint(equalTo: view.topAnchor),
            missionHUD.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            phoneMenu.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            phoneMenu.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            phoneMenu.topAnchor.constraint(equalTo: view.topAnchor),
            phoneMenu.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            shopOverlay.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            shopOverlay.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            shopOverlay.topAnchor.constraint(equalTo: view.topAnchor),
            shopOverlay.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            interiorFadeView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            interiorFadeView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            interiorFadeView.topAnchor.constraint(equalTo: view.topAnchor),
            interiorFadeView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            m12HUD.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            m12HUD.topAnchor.constraint(equalTo: safe.topAnchor, constant: 66),
            m12HUD.widthAnchor.constraint(lessThanOrEqualToConstant: 370),

            downOverlay.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            downOverlay.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            downOverlay.topAnchor.constraint(equalTo: view.topAnchor),
            downOverlay.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            eventPicker.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            eventPicker.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            eventPicker.topAnchor.constraint(equalTo: view.topAnchor),
            eventPicker.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            loadingOverlay.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            loadingOverlay.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            loadingOverlay.topAnchor.constraint(equalTo: view.topAnchor),
            loadingOverlay.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            firstRunCard.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            firstRunCard.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            firstRunCard.topAnchor.constraint(equalTo: view.topAnchor),
            firstRunCard.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        configureTouchLayout(safe: safe)

        if let renderer = renderer {
            hud.setHardwareRayTracing(renderer.capabilities.supportsRayTracing)
        }
    }

    /// Two constraint sets: right-handed (default) and a mirrored left-handed
    /// set. Both use the same sizes and safe-area insets as M10Core's
    /// TouchLayout so the self-test checks the real geometry.
    private func configureTouchLayout(safe: UILayoutGuide) {
        let stick = CGFloat(TouchLayout.stickSize)
        let action = CGFloat(TouchLayout.actionSize)
        let carW = CGFloat(TouchLayout.carWidth)
        let carH = CGFloat(TouchLayout.carHeight)
        let gap = CGFloat(TouchLayout.clusterGap)
        let rowGap = CGFloat(TouchLayout.rowGap)
        let pedalH = CGFloat(TouchLayout.pedalHeight)
        let hornW = CGFloat(TouchLayout.hornWidth)
        let brakeW = CGFloat(TouchLayout.handbrakeWidth)
        let edge = CGFloat(TouchLayout.edgeInset)
        let bottom = CGFloat(TouchLayout.bottomInset)

        rightHandedConstraints = [
            moveStick.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: edge),
            moveStick.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -edge),
            moveStick.widthAnchor.constraint(equalToConstant: stick),
            moveStick.heightAnchor.constraint(equalToConstant: stick),

            carButton.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -edge),
            carButton.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -bottom),
            carButton.widthAnchor.constraint(equalToConstant: carW),
            carButton.heightAnchor.constraint(equalToConstant: carH),

            jumpButton.trailingAnchor.constraint(equalTo: carButton.leadingAnchor, constant: -gap),
            jumpButton.bottomAnchor.constraint(equalTo: carButton.bottomAnchor),
            jumpButton.widthAnchor.constraint(equalToConstant: action),
            jumpButton.heightAnchor.constraint(equalToConstant: action),

            runButton.leadingAnchor.constraint(equalTo: jumpButton.leadingAnchor),
            runButton.bottomAnchor.constraint(equalTo: jumpButton.topAnchor, constant: -rowGap),
            runButton.widthAnchor.constraint(equalToConstant: action),
            runButton.heightAnchor.constraint(equalToConstant: action),

            sprintButton.leadingAnchor.constraint(equalTo: jumpButton.leadingAnchor),
            sprintButton.bottomAnchor.constraint(equalTo: runButton.topAnchor, constant: -rowGap),
            sprintButton.widthAnchor.constraint(equalToConstant: action),
            sprintButton.heightAnchor.constraint(equalToConstant: action),

            handbrakeButton.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -edge),
            handbrakeButton.bottomAnchor.constraint(equalTo: carButton.topAnchor, constant: -gap),
            handbrakeButton.widthAnchor.constraint(equalToConstant: brakeW),
            handbrakeButton.heightAnchor.constraint(equalToConstant: pedalH),

            hornButton.trailingAnchor.constraint(equalTo: handbrakeButton.leadingAnchor, constant: -gap),
            hornButton.bottomAnchor.constraint(equalTo: handbrakeButton.bottomAnchor),
            hornButton.widthAnchor.constraint(equalToConstant: hornW),
            hornButton.heightAnchor.constraint(equalToConstant: pedalH)
        ]

        leftHandedConstraints = [
            moveStick.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -edge),
            moveStick.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -edge),
            moveStick.widthAnchor.constraint(equalToConstant: stick),
            moveStick.heightAnchor.constraint(equalToConstant: stick),

            carButton.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: edge),
            carButton.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -bottom),
            carButton.widthAnchor.constraint(equalToConstant: carW),
            carButton.heightAnchor.constraint(equalToConstant: carH),

            jumpButton.leadingAnchor.constraint(equalTo: carButton.trailingAnchor, constant: gap),
            jumpButton.bottomAnchor.constraint(equalTo: carButton.bottomAnchor),
            jumpButton.widthAnchor.constraint(equalToConstant: action),
            jumpButton.heightAnchor.constraint(equalToConstant: action),

            runButton.leadingAnchor.constraint(equalTo: jumpButton.leadingAnchor),
            runButton.bottomAnchor.constraint(equalTo: jumpButton.topAnchor, constant: -rowGap),
            runButton.widthAnchor.constraint(equalToConstant: action),
            runButton.heightAnchor.constraint(equalToConstant: action),

            sprintButton.leadingAnchor.constraint(equalTo: jumpButton.leadingAnchor),
            sprintButton.bottomAnchor.constraint(equalTo: runButton.topAnchor, constant: -rowGap),
            sprintButton.widthAnchor.constraint(equalToConstant: action),
            sprintButton.heightAnchor.constraint(equalToConstant: action),

            handbrakeButton.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: edge),
            handbrakeButton.bottomAnchor.constraint(equalTo: carButton.topAnchor, constant: -gap),
            handbrakeButton.widthAnchor.constraint(equalToConstant: brakeW),
            handbrakeButton.heightAnchor.constraint(equalToConstant: pedalH),

            hornButton.leadingAnchor.constraint(equalTo: handbrakeButton.trailingAnchor, constant: gap),
            hornButton.bottomAnchor.constraint(equalTo: handbrakeButton.bottomAnchor),
            hornButton.widthAnchor.constraint(equalToConstant: hornW),
            hornButton.heightAnchor.constraint(equalToConstant: pedalH)
        ]
        viceActivateConstraints(rightHandedConstraints)
        leftHandedLayoutActive = false
    }

    private func applyTouchLayout(leftHanded: Bool) {
        guard leftHandedLayoutActive != leftHanded, !leftHandedConstraints.isEmpty else { return }
        NSLayoutConstraint.deactivate(leftHanded ? rightHandedConstraints : leftHandedConstraints)
        viceActivateConstraints(leftHanded ? leftHandedConstraints : rightHandedConstraints)
        leftHandedLayoutActive = leftHanded
    }

    private func applyHUDScale() {
        let scale = CGFloat(controlSettings.hudScale)
        let transform = CGAffineTransform(scaleX: scale, y: scale)
        minimapView.transform = transform
        cashHUD.transform = transform
        wantedHUD.transform = transform
        vehiclePanel.transform = transform
    }

    private func applyPerformanceOverlayVisibility() {
        performanceOverlay.isHidden = !settings.showPerformanceOverlay
    }

    private func configureCameraGestures() {
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handleCameraPan(_:)))
        pan.minimumNumberOfTouches = 1
        pan.maximumNumberOfTouches = 1
        pan.cancelsTouchesInView = false
        pan.delegate = self
        cameraInputView.addGestureRecognizer(pan)

        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handleCameraPinch(_:)))
        pinch.cancelsTouchesInView = false
        pinch.delegate = self
        cameraInputView.addGestureRecognizer(pinch)
    }

    private func configureMoveStick() {
        moveStick.translatesAutoresizingMaskIntoConstraints = false
        moveStick.onChanged = { [weak self] vector in
            self?.renderer?.setMoveInput(vector)
        }
    }

    private func configureActionButton(_ button: UIButton, title: String, accessibility: String) {
        button.translatesAutoresizingMaskIntoConstraints = false
        button.setTitle(title, for: .normal)
        button.setTitleColor(.white, for: .normal)
        button.titleLabel?.font = UIFont.systemFont(ofSize: 11, weight: .heavy)
        button.titleLabel?.adjustsFontSizeToFitWidth = true
        button.titleLabel?.minimumScaleFactor = 0.75
        button.backgroundColor = UIColor(red: 0.05, green: 0.08, blue: 0.14, alpha: 0.62)
        button.layer.cornerRadius = 32
        button.layer.cornerCurve = .continuous
        button.layer.borderWidth = 1.0
        button.layer.borderColor = UIColor.white.withAlphaComponent(0.28).cgColor
        button.accessibilityLabel = accessibility
        button.isMultipleTouchEnabled = false
    }

    private func configureCarButton() {
        configureActionButton(carButton, title: "GET IN", accessibility: "Get in or out of car")
        carButton.titleLabel?.font = UIFont.systemFont(ofSize: 12, weight: .heavy)
        carButton.layer.cornerRadius = 22
        carButton.addTarget(self, action: #selector(carToggle), for: .touchUpInside)
    }

    private func configureVehiclePanel() {
        vehiclePanel.translatesAutoresizingMaskIntoConstraints = false
        vehiclePanel.layer.cornerRadius = 17
        vehiclePanel.layer.cornerCurve = .continuous
        vehiclePanel.clipsToBounds = true
        vehiclePanel.layer.borderWidth = 0.5
        vehiclePanel.layer.borderColor = UIColor.white.withAlphaComponent(0.24).cgColor
        vehiclePanel.isUserInteractionEnabled = false
        vehiclePanel.isHidden = true

        vehicleLabel.translatesAutoresizingMaskIntoConstraints = false
        vehicleLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 12, weight: .heavy)
        vehicleLabel.textColor = .white
        vehicleLabel.textAlignment = .center
        vehicleLabel.lineBreakMode = .byClipping
        vehicleLabel.accessibilityLabel = "Vehicle status"
        vehiclePanel.contentView.addSubview(vehicleLabel)
        viceActivateConstraints([
            vehicleLabel.leadingAnchor.constraint(equalTo: vehiclePanel.contentView.leadingAnchor, constant: 14),
            vehicleLabel.trailingAnchor.constraint(equalTo: vehiclePanel.contentView.trailingAnchor, constant: -14),
            vehicleLabel.centerYAnchor.constraint(equalTo: vehiclePanel.contentView.centerYAnchor)
        ])
    }

    private func configureButtonActions() {
        jumpButton.addTarget(self, action: #selector(jumpDown), for: .touchDown)
        jumpButton.addTarget(self, action: #selector(buttonUpVisual(_:)), for: [.touchUpInside, .touchUpOutside, .touchCancel])

        runButton.addTarget(self, action: #selector(runDown), for: [.touchDown, .touchDragEnter])
        runButton.addTarget(self, action: #selector(runUp), for: [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit])

        sprintButton.addTarget(self, action: #selector(sprintDown), for: [.touchDown, .touchDragEnter])
        sprintButton.addTarget(self, action: #selector(sprintUp), for: [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit])
    }

    private func configureSettingsButton() {
        settingsButton.translatesAutoresizingMaskIntoConstraints = false
        settingsButton.setTitle("GRAPHICS", for: .normal)
        settingsButton.setTitleColor(.white, for: .normal)
        settingsButton.titleLabel?.font = UIFont.systemFont(ofSize: 11, weight: .bold)
        settingsButton.backgroundColor = UIColor(red: 0.06, green: 0.07, blue: 0.12, alpha: 0.66)
        settingsButton.layer.cornerRadius = 20
        settingsButton.layer.cornerCurve = .continuous
        settingsButton.layer.borderWidth = 0.5
        settingsButton.layer.borderColor = UIColor.white.withAlphaComponent(0.24).cgColor
        settingsButton.accessibilityLabel = "Graphics settings"
        settingsButton.addTarget(self, action: #selector(openGraphics), for: .touchUpInside)
    }

    private func configureM7Controls() {
        phoneButton.translatesAutoresizingMaskIntoConstraints = false
        phoneButton.setTitle("PHONE", for: .normal)
        phoneButton.setTitleColor(.white, for: .normal)
        phoneButton.titleLabel?.font = UIFont.systemFont(ofSize: 11, weight: .heavy)
        phoneButton.backgroundColor = M7Style.cyan.withAlphaComponent(0.20)
        phoneButton.layer.cornerRadius = 20
        phoneButton.layer.cornerCurve = .continuous
        phoneButton.layer.borderWidth = 1.0
        phoneButton.layer.borderColor = M7Style.cyan.withAlphaComponent(0.70).cgColor
        phoneButton.accessibilityLabel = "Open phone menu"
        phoneButton.addTarget(self, action: #selector(phoneTapped), for: .touchUpInside)

        configureActionButton(interactButton, title: "USE", accessibility: "Use nearby shop, door or event")
        interactButton.titleLabel?.font = UIFont.systemFont(ofSize: 11, weight: .heavy)
        interactButton.titleLabel?.adjustsFontSizeToFitWidth = true
        interactButton.titleLabel?.minimumScaleFactor = 0.65
        interactButton.titleLabel?.numberOfLines = 1
        interactButton.layer.cornerRadius = 22
        interactButton.backgroundColor = M7Style.gold.withAlphaComponent(0.20)
        interactButton.layer.borderWidth = 1.2
        interactButton.layer.borderColor = M7Style.gold.withAlphaComponent(0.82).cgColor
        interactButton.isHidden = true
        interactButton.addTarget(self, action: #selector(interactTapped), for: .touchUpInside)

        cashHUD.translatesAutoresizingMaskIntoConstraints = false
        missionHUD.translatesAutoresizingMaskIntoConstraints = false
        phoneMenu.translatesAutoresizingMaskIntoConstraints = false
        shopOverlay.translatesAutoresizingMaskIntoConstraints = false
    }

    private func configureM8Controls() {
        configureActionButton(hornButton, title: "HORN", accessibility: "Hold to sound horn")
        hornButton.titleLabel?.font = UIFont.systemFont(ofSize: 11, weight: .heavy)
        hornButton.layer.cornerRadius = 22
        hornButton.backgroundColor = M7Style.cyan.withAlphaComponent(0.16)
        hornButton.layer.borderWidth = 1.0
        hornButton.layer.borderColor = M7Style.cyan.withAlphaComponent(0.72).cgColor
        hornButton.isHidden = true
        hornButton.addTarget(self, action: #selector(hornDown), for: .touchDown)
        hornButton.addTarget(self, action: #selector(hornUp), for: [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit])

        configureActionButton(handbrakeButton, title: "HANDBRAKE", accessibility: "Hold handbrake")
        handbrakeButton.titleLabel?.font = UIFont.systemFont(ofSize: 10, weight: .heavy)
        handbrakeButton.layer.cornerRadius = 22
        handbrakeButton.backgroundColor = M7Style.coral.withAlphaComponent(0.16)
        handbrakeButton.layer.borderWidth = 1.0
        handbrakeButton.layer.borderColor = M7Style.coral.withAlphaComponent(0.75).cgColor
        handbrakeButton.isHidden = true
        handbrakeButton.addTarget(self, action: #selector(handbrakeDown), for: .touchDown)
        handbrakeButton.addTarget(self, action: #selector(handbrakeUp), for: [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit])
    }

    private func configureM13Controls() {
        configureActionButton(punchButton, title: "PUNCH", accessibility: "Punch, heavy punch or fire equipped gun")
        configureActionButton(heavyButton, title: "HEAVY", accessibility: "Heavy punch")
        configureActionButton(aimButton, title: "AIM", accessibility: "Toggle shoulder aim")
        configureActionButton(dodgeButton, title: "DODGE", accessibility: "Dodge with brief invulnerability")
        configureActionButton(reloadButton, title: "RELOAD", accessibility: "Reload equipped firearm")
        configureActionButton(shoulderButton, title: "SWAP", accessibility: "Swap camera shoulder")
        let style: [(UIButton, UIColor, CGFloat)] = [
            (punchButton, M7Style.coral, 31),
            (heavyButton, M7Style.gold, 27),
            (aimButton, M7Style.cyan, 26),
            (dodgeButton, .white, 26),
            (reloadButton, M7Style.mint, 26),
            (shoulderButton, M7Style.cyan, 26)
        ]
        for (button, accent, radius) in style {
            button.layer.cornerRadius = radius
            button.backgroundColor = accent.withAlphaComponent(0.16)
            button.layer.borderWidth = 1.1
            button.layer.borderColor = accent.withAlphaComponent(0.75).cgColor
            button.isHidden = true
        }
        punchButton.addTarget(self, action: #selector(punchDown), for: .touchDown)
        heavyButton.addTarget(self, action: #selector(heavyDown), for: .touchDown)
        aimButton.addTarget(self, action: #selector(aimTapped), for: .touchUpInside)
        dodgeButton.addTarget(self, action: #selector(dodgeDown), for: .touchDown)
        reloadButton.addTarget(self, action: #selector(reloadTapped), for: .touchUpInside)
        shoulderButton.addTarget(self, action: #selector(shoulderTapped), for: .touchUpInside)
        for button in [punchButton, heavyButton, aimButton, dodgeButton, reloadButton, shoulderButton] {
            button.addTarget(self, action: #selector(buttonUpVisual(_:)), for: [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit])
        }
        let action = CGFloat(TouchLayout.actionSize)
        let edge = CGFloat(TouchLayout.edgeInset)
        let gap: CGFloat = 10
        let punchSize = action * 1.02
        let medium = action * 0.88
        viceActivateConstraints([
            punchButton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -edge),
            punchButton.bottomAnchor.constraint(equalTo: carButton.topAnchor, constant: -12),
            punchButton.widthAnchor.constraint(equalToConstant: punchSize),
            punchButton.heightAnchor.constraint(equalToConstant: punchSize),

            heavyButton.trailingAnchor.constraint(equalTo: punchButton.leadingAnchor, constant: -gap),
            heavyButton.bottomAnchor.constraint(equalTo: punchButton.bottomAnchor),
            heavyButton.widthAnchor.constraint(equalToConstant: medium),
            heavyButton.heightAnchor.constraint(equalToConstant: medium),

            aimButton.trailingAnchor.constraint(equalTo: punchButton.trailingAnchor),
            aimButton.bottomAnchor.constraint(equalTo: punchButton.topAnchor, constant: -gap),
            aimButton.widthAnchor.constraint(equalToConstant: medium),
            aimButton.heightAnchor.constraint(equalToConstant: medium),

            dodgeButton.trailingAnchor.constraint(equalTo: aimButton.leadingAnchor, constant: -gap),
            dodgeButton.bottomAnchor.constraint(equalTo: aimButton.bottomAnchor),
            dodgeButton.widthAnchor.constraint(equalToConstant: medium),
            dodgeButton.heightAnchor.constraint(equalToConstant: medium),

            reloadButton.trailingAnchor.constraint(equalTo: aimButton.trailingAnchor),
            reloadButton.bottomAnchor.constraint(equalTo: aimButton.topAnchor, constant: -gap),
            reloadButton.widthAnchor.constraint(equalToConstant: medium),
            reloadButton.heightAnchor.constraint(equalToConstant: medium),

            shoulderButton.trailingAnchor.constraint(equalTo: reloadButton.trailingAnchor),
            shoulderButton.bottomAnchor.constraint(equalTo: reloadButton.topAnchor, constant: -gap),
            shoulderButton.widthAnchor.constraint(equalToConstant: medium),
            shoulderButton.heightAnchor.constraint(equalToConstant: medium),

            playerView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            playerView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            playerView.topAnchor.constraint(equalTo: view.topAnchor),
            playerView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            crosshairView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            crosshairView.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            crosshairView.widthAnchor.constraint(equalToConstant: 96),
            crosshairView.heightAnchor.constraint(equalToConstant: 96),

            weaponHUDView.centerXAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerXAnchor),
            weaponHUDView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -10)
        ])
    }

    private func configureM8Callbacks() {
        phoneMenu.onUIEvent = { [weak self] in
            self?.audio.playCue(.uiClick)
        }
        phoneMenu.onChangeAudioSettings = { [weak self] newSettings in
            guard let self = self else { return }
            let clean = newSettings.clamped()
            self.audioSettings = clean
            self.audioSettingsStore.save(clean)
            self.audio.apply(settings: clean)
            self.phoneMenu.update(audioSettings: clean)
        }
    }

    private func configureM7Callbacks() {
        phoneMenu.onClose = { [weak self] in self?.closePhone() }
        phoneMenu.onStartMission = { [weak self] kind in
            guard let self = self, let renderer = self.renderer else { return "Renderer unavailable." }
            let message = renderer.startMission(kind)
            if message.isEmpty {
                self.closePhone()
            }
            return message
        }
        phoneMenu.onAbortMission = { [weak self] in
            guard let self = self, let renderer = self.renderer else { return "Renderer unavailable." }
            let message = renderer.abortMission()
            self.phoneMenu.update(stats: renderer.worldSnapshot())
            return message
        }
        phoneMenu.onDeposit = { [weak self] amount in
            guard let self = self, let renderer = self.renderer else { return "Renderer unavailable." }
            let message = renderer.deposit(amount)
            if message.hasPrefix("Deposited") { self.audio.playCue(.uiClick) }
            self.phoneMenu.update(stats: renderer.worldSnapshot())
            return message
        }
        phoneMenu.onWithdraw = { [weak self] amount in
            guard let self = self, let renderer = self.renderer else { return "Renderer unavailable." }
            let message = renderer.withdraw(amount)
            if message.hasPrefix("Withdrew") { self.audio.playCue(.uiClick) }
            self.phoneMenu.update(stats: renderer.worldSnapshot())
            return message
        }
        phoneMenu.onBuySafehouse = { [weak self] in
            guard let self = self, let renderer = self.renderer else { return "Renderer unavailable." }
            let message = renderer.buySafehouseProperty()
            self.phoneMenu.update(stats: renderer.worldSnapshot())
            return message
        }
        phoneMenu.onBuyGarageSlot = { [weak self] in
            guard let self = self, let renderer = self.renderer else { return "Renderer unavailable." }
            let message = renderer.buyGarageSlotProperty()
            self.phoneMenu.update(stats: renderer.worldSnapshot())
            return message
        }
        phoneMenu.onStashDeposit = { [weak self] in
            guard let self = self, let renderer = self.renderer else { return "Renderer unavailable." }
            let message = renderer.depositToStash()
            self.phoneMenu.update(stats: renderer.worldSnapshot())
            return message
        }
        phoneMenu.onStashWithdraw = { [weak self] in
            guard let self = self, let renderer = self.renderer else { return "Renderer unavailable." }
            let message = renderer.withdrawFromStash()
            self.phoneMenu.update(stats: renderer.worldSnapshot())
            return message
        }
        phoneMenu.onBuyOutfit = { [weak self] id in
            guard let self = self, let renderer = self.renderer else { return "Renderer unavailable." }
            let message = renderer.buyOutfit(id)
            self.phoneMenu.update(stats: renderer.worldSnapshot())
            return message
        }
        phoneMenu.onEquipOutfit = { [weak self] id in
            guard let self = self, let renderer = self.renderer else { return "Renderer unavailable." }
            let message = renderer.equipOutfit(id)
            self.phoneMenu.update(stats: renderer.worldSnapshot())
            return message
        }
        phoneMenu.onChangeSettings = { [weak self] newSettings in
            guard let self = self else { return }
            self.userChangedSettings(newSettings)
            self.phoneMenu.update(settings: self.settingsForUI())
        }
        phoneMenu.onChangeControlSettings = { [weak self] newControls in
            self?.userChangedControlSettings(newControls)
        }
        phoneMenu.onShowControls = { [weak self] in
            self?.showControlsFromSettings()
        }
        phoneMenu.onResetProgress = { [weak self] in
            guard let self = self, let renderer = self.renderer else { return "Renderer unavailable." }
            let message = renderer.resetProgress()
            self.audio.playCue(.uiClick)
            self.phoneMenu.update(stats: renderer.worldSnapshot())
            return message
        }

        shopOverlay.onClose = { [weak self] in self?.closeShop() }
        shopOverlay.onBuyOutfit = { [weak self] id in
            guard let self = self, let renderer = self.renderer else { return "Renderer unavailable." }
            let message = renderer.buyOutfit(id)
            self.shopOverlay.refresh(stats: renderer.worldSnapshot())
            return message
        }
        shopOverlay.onEquipOutfit = { [weak self] id in
            guard let self = self, let renderer = self.renderer else { return "Renderer unavailable." }
            let message = renderer.equipOutfit(id)
            self.shopOverlay.refresh(stats: renderer.worldSnapshot())
            return message
        }
        shopOverlay.onBuyCar = { [weak self] kind in
            guard let self = self, let renderer = self.renderer else { return "Renderer unavailable." }
            let message = renderer.buyCar(kind)
            self.shopOverlay.refresh(stats: renderer.worldSnapshot())
            return message
        }
        shopOverlay.onSpawnCar = { [weak self] kind in
            guard let self = self, let renderer = self.renderer else { return "Renderer unavailable." }
            let message = renderer.spawnOwnedCar(kind)
            if message.contains("parked nearby") { self.audio.playCue(.uiClick) }
            self.shopOverlay.refresh(stats: renderer.worldSnapshot())
            return message
        }
        shopOverlay.onRepair = { [weak self] in
            guard let self = self, let renderer = self.renderer else { return "Renderer unavailable." }
            let message = renderer.repairCurrentCar()
            self.shopOverlay.refresh(stats: renderer.worldSnapshot())
            return message
        }
        shopOverlay.onBuyPryBar = { [weak self] in
            guard let self = self, let renderer = self.renderer else { return "Renderer unavailable." }
            let message = renderer.buyPryBar()
            self.shopOverlay.refresh(stats: renderer.worldSnapshot())
            return message
        }
        shopOverlay.onRobCounter = { [weak self] in
            guard let self = self, let renderer = self.renderer else { return "Renderer unavailable." }
            let message = renderer.robConvenienceCounter()
            self.shopOverlay.refresh(stats: renderer.worldSnapshot())
            return message
        }
        shopOverlay.onBuyWeapon = { [weak self] id in
            guard let self = self, let renderer = self.renderer else { return "Renderer unavailable." }
            let message = renderer.buyWeapon(id)
            self.shopOverlay.refresh(stats: renderer.worldSnapshot())
            return message
        }
        shopOverlay.onBuyWeaponAmmo = { [weak self] id in
            guard let self = self, let renderer = self.renderer else { return "Renderer unavailable." }
            let message = renderer.buyWeaponAmmo(id)
            self.shopOverlay.refresh(stats: renderer.worldSnapshot())
            return message
        }
        phoneMenu.onEquipWeapon = { [weak self] id in
            guard let self = self, let renderer = self.renderer else { return "Renderer unavailable." }
            let message = renderer.equipWeapon(id)
            self.phoneMenu.update(stats: renderer.worldSnapshot())
            return message
        }
        phoneMenu.onReloadWeapon = { [weak self] in
            guard let self = self, let renderer = self.renderer else { return "Renderer unavailable." }
            let message = renderer.reloadWeapon()
            self.phoneMenu.update(stats: renderer.worldSnapshot())
            return message
        }
    }

    private func openPhone() {
        guard let renderer = renderer else { return }
        overlay.isHidden = true
        shopOverlay.hide()
        refreshEDRHeadroom()
        moveStick.cancelTouch()
        runButton.alpha = 1.0
        sprintButton.alpha = 1.0
        renderer.resetInputs()
        audio.playCue(.phoneOpen)
        phoneMenu.show(
            stats: renderer.worldSnapshot(),
            settings: settingsForUI(),
            audioSettings: audioSettings,
            controlSettings: controlSettings
        )
        view.bringSubviewToFront(phoneMenu)
        updatePauseState()
        lastPhoneRefresh = CACurrentMediaTime()
    }

    private func closePhone() {
        phoneMenu.hide()
        updatePauseState()
        audio.playCue(.phoneClose)
    }

    private func openNearbyShop() {
        guard let renderer = renderer else { return }
        let stats = renderer.worldSnapshot()
        guard let id = stats.nearShopID, let shop = ShopCatalog.shop(id: id) else { return }
        overlay.isHidden = true
        phoneMenu.hide()
        moveStick.cancelTouch()
        runButton.alpha = 1.0
        sprintButton.alpha = 1.0
        renderer.resetInputs()
        shopOverlay.show(shop: shop, stats: stats)
        view.bringSubviewToFront(shopOverlay)
        audio.playCue(.uiClick)
        updatePauseState()
    }

    private func closeShop() {
        shopOverlay.hide()
        updatePauseState()
        audio.playCue(.uiClick)
    }

    /// Single source of truth for the paused state: phone, shop, graphics
    /// panel, first-run card and system suspension all freeze simulation and
    /// audio, then resume together when the last one closes.
    private func updatePauseState() {
        let modalPaused = systemSuspended
            || phoneMenu.isShowing
            || !shopOverlay.isHidden
            || !overlay.isHidden
            || !firstRunCard.isHidden
            || eventPicker.isShowing
        renderer?.setPaused(modalPaused)
        audio.setPaused(modalPaused)
        if modalPaused {
            lastAdaptiveTimestamp = 0.0
        }
    }

    private func applyControlSettings(_ newSettings: ControlSettings, persist: Bool) {
        let safe = newSettings.clamped()
        controlSettings = safe
        if persist {
            controlStore.save(safe)
        }
        renderer?.applyControlSettings(safe)
        applyTouchLayout(leftHanded: safe.leftHanded)
        applyHUDScale()
        firstRunCard.configure(leftHanded: safe.leftHanded)
        phoneMenu.update(controlSettings: safe)
    }

    private func userChangedControlSettings(_ newSettings: ControlSettings) {
        applyControlSettings(newSettings, persist: true)
        audio.playCue(.uiClick)
    }

    private func showControlsFromSettings() {
        closePhone()
        overlay.isHidden = true
        showFirstRunCard()
    }

    private func showFirstRunCard() {
        firstRunCard.configure(leftHanded: controlSettings.leftHanded)
        firstRunCard.isHidden = false
        view.bringSubviewToFront(firstRunCard)
        moveStick.cancelTouch()
        renderer?.resetInputs()
        updatePauseState()
    }

    private func dismissFirstRunCard() {
        guard !firstRunCard.isHidden else { return }
        firstRunCard.isHidden = true
        controlSettings = controlStore.markFirstRunSeen()
        updatePauseState()
        audio.playCue(.uiClick)
    }

    // MARK: - App lifecycle and memory safety

    private func configureLifecycleObservers() {
        let center = NotificationCenter.default
        center.addObserver(
            self, selector: #selector(appWillResignActive),
            name: UIApplication.willResignActiveNotification, object: nil
        )
        center.addObserver(
            self, selector: #selector(appDidEnterBackground),
            name: UIApplication.didEnterBackgroundNotification, object: nil
        )
        center.addObserver(
            self, selector: #selector(appDidBecomeActive),
            name: UIApplication.didBecomeActiveNotification, object: nil
        )
        center.addObserver(
            self, selector: #selector(appDidReceiveMemoryWarning),
            name: UIApplication.didReceiveMemoryWarningNotification, object: nil
        )
    }

    @objc private func appWillResignActive() {
        systemSuspended = true
        renderer?.saveProgressNow()
        moveStick.cancelTouch()
        renderer?.resetInputs()
        updatePauseState()
    }

    @objc private func appDidEnterBackground() {
        systemSuspended = true
        renderer?.saveProgressNow()
        metalView.isPaused = true
        moveStick.cancelTouch()
        renderer?.resetInputs()
        updatePauseState()
    }

    @objc private func appDidBecomeActive() {
        systemSuspended = false
        metalView.isPaused = (renderer == nil)
        lastAdaptiveTimestamp = 0.0
        refreshEDRHeadroom()
        updatePauseState()
    }

    @objc private func appDidReceiveMemoryWarning() {
        renderer?.handleMemoryPressure()
        guard settings.adaptiveQualityEnabled else { return }
        let previous = settings.quality
        adaptiveController.forceLowest()
        if adaptiveController.activeQuality != previous {
            applyAdaptiveQuality(adaptiveController.activeQuality)
        }
    }

    private func showStartupError(_ message: String) {
        hud.isHidden = true
        metalView.isHidden = true
        settingsButton.isHidden = true
        cameraInputView.isHidden = true
        moveStick.isHidden = true
        jumpButton.isHidden = true
        runButton.isHidden = true
        sprintButton.isHidden = true
        carButton.isHidden = true
        vehiclePanel.isHidden = true
        minimapView.isHidden = true
        wantedHUD.isHidden = true
        phoneButton.isHidden = true
        interactButton.isHidden = true
        cashHUD.isHidden = true
        missionHUD.isHidden = true
        phoneMenu.isHidden = true
        shopOverlay.isHidden = true
        hornButton.isHidden = true
        handbrakeButton.isHidden = true
        performanceOverlay.isHidden = true
        loadingOverlay.isHidden = true
        firstRunCard.isHidden = true

        let label = UILabel()
        label.translatesAutoresizingMaskIntoConstraints = false
        label.numberOfLines = 0
        label.textAlignment = .center
        label.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        label.textColor = UIColor(white: 1.0, alpha: 0.86)
        label.text = "Vice could not start the Metal renderer.\n\(message)"
        view.addSubview(label)

        viceActivateConstraints([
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

    // MARK: - Controls

    @objc private func handleCameraPan(_ gesture: UIPanGestureRecognizer) {
        guard gesture.state == .changed || gesture.state == .began else { return }
        let translation = gesture.translation(in: cameraInputView)
        gesture.setTranslation(.zero, in: cameraInputView)
        renderer?.addCameraOrbit(deltaX: Float(translation.x), deltaY: Float(translation.y))
    }

    @objc private func handleCameraPinch(_ gesture: UIPinchGestureRecognizer) {
        guard gesture.state == .changed || gesture.state == .began else { return }
        let scale = Float(gesture.scale)
        gesture.scale = 1.0
        renderer?.adjustCameraZoom(byScale: scale)
    }

    @objc private func jumpDown() {
        jumpButton.alpha = 0.7
        renderer?.requestJump()
    }

    @objc private func punchDown() {
        punchButton.alpha = 0.7
        renderer?.requestAttack(heavy: false)
    }

    @objc private func heavyDown() {
        heavyButton.alpha = 0.7
        renderer?.requestAttack(heavy: true)
    }

    @objc private func dodgeDown() {
        dodgeButton.alpha = 0.7
        renderer?.requestDodge()
    }

    @objc private func aimTapped() {
        guard let renderer = renderer else { return }
        let stats = renderer.worldSnapshot()
        renderer.setAimHeld(!stats.m13AimActive)
        audio.playCue(.uiClick)
        refreshVehicleUI(stats)
    }

    @objc private func reloadTapped() {
        renderer?.requestReload()
    }

    @objc private func shoulderTapped() {
        renderer?.toggleShoulder()
        audio.playCue(.uiClick)
        if let renderer = renderer {
            refreshVehicleUI(renderer.worldSnapshot())
        }
    }

    @objc private func hornDown() {
        hornButton.alpha = 0.7
        renderer?.setHornHeld(true)
    }

    @objc private func hornUp() {
        hornButton.alpha = 1.0
        renderer?.setHornHeld(false)
    }

    @objc private func handbrakeDown() {
        handbrakeButton.alpha = 0.7
        renderer?.setHandbrakeHeld(true)
    }

    @objc private func handbrakeUp() {
        handbrakeButton.alpha = 1.0
        renderer?.setHandbrakeHeld(false)
    }

    @objc private func carToggle() {
        carButton.alpha = 0.7
        renderer?.requestCarToggle()
    }

    @objc private func phoneTapped() {
        openPhone()
    }

    @objc private func interactTapped() {
        guard let renderer = renderer else { return }
        let stats = renderer.worldSnapshot()
        if stats.playerDownActive { return }
        if case .streetEvent(let id)? = stats.interactKind {
            showEventPicker(eventID: id, stats: stats)
            return
        }
        if stats.nearShopID != nil {
            openNearbyShop()
            return
        }
        let message = renderer.performInteract()
        if !message.isEmpty { renderer.postMessage(message) }
        audio.playCue(.uiClick)
    }

    private func showEventPicker(eventID: Int, stats: WorldStats) {
        guard let renderer = renderer, stats.readyEventKind != nil else { return }
        eventPickerEventID = eventID
        overlay.isHidden = true
        phoneMenu.hide()
        shopOverlay.hide()
        moveStick.cancelTouch()
        runButton.alpha = 1.0
        sprintButton.alpha = 1.0
        renderer.resetInputs()
        let accent: UIColor = (stats.readyEventKind == .cashVan || stats.readyEventKind == .mugging) ? M7Style.coral : M7Style.gold
        eventPicker.show(
            title: stats.readyEventTitle, body: stats.readyEventBody,
            choices: stats.readyEventChoices, accent: accent
        )
        view.bringSubviewToFront(eventPicker)
        audio.playCue(.uiClick)
        updatePauseState()
    }

    private func eventChoiceTapped(_ choice: StreetEventChoice) {
        guard let renderer = renderer, let id = eventPickerEventID else { return }
        let message = renderer.resolveStreetEvent(id: id, choice: choice)
        eventPicker.hide()
        eventPickerEventID = nil
        if !message.isEmpty { renderer.postMessage(message) }
        updatePauseState()
        audio.playCue(.uiClick)
    }

    private func dismissEventPicker() {
        eventPicker.hide()
        eventPickerEventID = nil
        updatePauseState()
        audio.playCue(.uiClick)
    }

    @objc private func buttonUpVisual(_ sender: UIButton) {
        sender.alpha = 1.0
    }

    @objc private func runDown() {
        runButton.alpha = 0.7
        renderer?.setRunHeld(true)
    }

    @objc private func runUp() {
        runButton.alpha = 1.0
        renderer?.setRunHeld(false)
    }

    @objc private func sprintDown() {
        sprintButton.alpha = 0.7
        renderer?.setSprintHeld(true)
    }

    @objc private func sprintUp() {
        sprintButton.alpha = 1.0
        renderer?.setSprintHeld(false)
    }

    // MARK: - Settings and EDR

    @objc private func openGraphics() {
        refreshEDRHeadroom()
        moveStick.cancelTouch()
        runButton.alpha = 1.0
        sprintButton.alpha = 1.0
        renderer?.resetInputs()
        overlay.show(settings: settingsForUI(), status: currentStatusText())
        view.bringSubviewToFront(overlay)
        updatePauseState()
    }

    private func closeGraphicsOverlay() {
        overlay.isHidden = true
        updatePauseState()
    }

    /// Settings pages show the quality the user chose. The active quality can
    /// be temporarily lower while adaptive stepping protects the frame rate.
    private func settingsForUI() -> RenderSettings {
        var copy = settings
        copy.quality = userQuality
        return copy
    }

    private func userChangedSettings(_ newSettings: RenderSettings) {
        var next = newSettings.clamped()
        if next.quality != userQuality {
            userQuality = next.quality
            adaptiveController.reset(baseQuality: userQuality)
            next.quality = adaptiveController.activeQuality
        } else {
            next.quality = adaptiveController.activeQuality
        }
        settings = next
        // Save the user's chosen quality, never the temporary adaptive tier.
        var saved = next
        saved.quality = userQuality
        settingsStore.save(saved)
        applySettings(reconfigureDisplay: true)
        updateOverlayStatus()
        phoneMenu.update(settings: settingsForUI())
    }

    private func applyAdaptiveQuality(_ quality: GraphicsQuality) {
        guard settings.quality != quality else { return }
        settings.quality = quality
        applySettings(reconfigureDisplay: true)
        updateOverlayStatus()
        phoneMenu.update(settings: settingsForUI())
    }

    private func updateLoading(timestamp: CFTimeInterval, frameCount: UInt64) {
        guard !loadingDismissed else { return }
        guard loadingStartTime > 0.0 else {
            loadingStartTime = timestamp
            return
        }
        let elapsed = timestamp - loadingStartTime
        let frames = Int(min(frameCount, 10_000))
        loadingOverlay.setProgress(LoadingScreenModel.progress(elapsed: elapsed, frames: frames))
        guard LoadingScreenModel.shouldDismiss(elapsed: elapsed, frames: frames) else { return }
        loadingDismissed = true
        loadingOverlay.isHidden = true
        lastAdaptiveTimestamp = 0.0
        if !controlSettings.firstRunSeen {
            showFirstRunCard()
        } else {
            updatePauseState()
        }
    }

    private func updateAdaptiveQuality(timestamp: CFTimeInterval) {
        let delta = lastAdaptiveTimestamp > 0.0 ? timestamp - lastAdaptiveTimestamp : 0.0
        lastAdaptiveTimestamp = timestamp
        guard settings.adaptiveQualityEnabled,
              loadingDismissed,
              !systemSuspended,
              !phoneMenu.isShowing,
              shopOverlay.isHidden,
              overlay.isHidden,
              firstRunCard.isHidden,
              loadingOverlay.isHidden,
              delta > 0.0, delta < 0.25 else { return }
        if let next = adaptiveController.update(frameMs: delta * 1000.0, deltaTime: delta) {
            applyAdaptiveQuality(next)
        }
    }

    private func applySettings(reconfigureDisplay: Bool) {
        guard let renderer = renderer else { return }
        settings = settings.clamped()
        renderer.apply(settings: settings)
        applyPerformanceOverlayVisibility()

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
        let stats = renderer.worldSnapshot()
        let memMB = Double(stats.memoryBytes) / 1_048_576.0
        let modeText: String
        if stats.inCar {
            modeText = String(format: "%@: %.0f km/h", stats.carName, stats.carSpeedKmh)
        } else {
            modeText = String(format: "On foot: %.1f m/s", stats.speed)
        }
        let streamText = String(
            format: "%@ · %d/%d chunks · %.0f MB · %@",
            modeText, stats.chunkCount, stats.totalChunks, memMB, stats.clockText
        )
        let adaptiveText: String
        if settings.adaptiveQualityEnabled {
            adaptiveText = adaptiveController.isAdapted
                ? "Adaptive: \(settings.quality.title) active (chosen \(userQuality.title))"
                : "Adaptive quality ready"
        } else {
            adaptiveText = "Adaptive quality off"
        }
        return "\(streamText) · \(reflectionText) · \(edrText) · \(timingText) · \(rtText) · \(adaptiveText)"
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
        updateLoading(timestamp: timestamp, frameCount: renderer.renderedFrameCount)
        updateAdaptiveQuality(timestamp: timestamp)
        let stats = renderer.worldSnapshot()
        let cues = renderer.drainAudioCues()
        audio.update(snapshot: renderer.audioFrameSnapshot(), cues: cues)
        wantedHUD.update(
            stars: stats.wantedStars,
            units: stats.policeUnits,
            arrestFlash: stats.arrestFlash,
            spikeFlash: stats.spikeFlash
        )
        cashHUD.update(
            cash: stats.cash,
            popupSerial: stats.cashPopupSerial,
            popupAmount: stats.cashPopupAmount
        )
        missionHUD.update(stats: stats)
        let fadeTitle = stats.interiorSoundTitle.isEmpty
            ? stats.interiorFadeTitle
            : "\(stats.interiorFadeTitle)\n\(stats.interiorSoundTitle)"
        interiorFadeView.update(alpha: stats.interiorFadeAlpha, title: fadeTitle)
        m12HUD.update(stats: stats)
        crosshairView.update(stats: stats)
        weaponHUDView.update(stats: stats)
        playerView.update(stats: stats)
        downOverlay.update(stats: stats)
        if stats.playerDownActive { view.bringSubviewToFront(downOverlay) }
        if eventPicker.isShowing, stats.readyEventID == nil { dismissEventPicker() }

        if timestamp - lastMinimapRefresh >= 0.05 {
            lastMinimapRefresh = timestamp
            minimapView.update(
                x: stats.playerX,
                z: stats.playerZ,
                yaw: stats.playerYaw,
                markers: stats.carMarkers,
                inCar: stats.inCar
            )
            refreshVehicleUI(stats)
        }
        if phoneMenu.isShowing && timestamp - lastPhoneRefresh >= 0.08 {
            lastPhoneRefresh = timestamp
            phoneMenu.update(stats: stats)
        }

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
                edrHeadroom: edrHeadroom,
                chunksLoaded: stats.chunkCount,
                chunksTotal: stats.totalChunks,
                memoryBytes: stats.memoryBytes,
                stamina: stats.stamina,
                clockText: stats.clockText,
                pedestrians: stats.pedestrianCount,
                wantedStars: stats.wantedStars
            )
            hud.update(model)
            if !performanceOverlay.isHidden {
                let perfModel = PerformanceOverlayModel(
                    fps: sample.fps,
                    frameMs: sample.averageMs,
                    drawCalls: stats.drawCalls,
                    triangleCount: stats.triangleCount,
                    memoryBytes: stats.memoryBytes,
                    qualityTitle: settings.quality.title,
                    adaptiveActive: adaptiveController.isAdapted
                )
                performanceOverlay.update(perfModel)
            }
            log(sample: sample, timing: timing, stats: stats)
            updateOverlayStatus()
        }
    }

    /// Refreshes the GET IN / GET OUT button, the car name and speed panel,
    /// and hides the on-foot buttons while driving.
    private func refreshVehicleUI(_ stats: WorldStats) {
        if let prompt = stats.nearShopPrompt, !stats.inCar, !stats.playerDownActive {
            interactButton.isHidden = false
            interactButton.isEnabled = true
            interactButton.alpha = 1.0
            interactButton.setTitle("USE · \(prompt)", for: .normal)
        } else {
            interactButton.isHidden = true
        }
        let combatButtons = [punchButton, heavyButton, aimButton, dodgeButton, reloadButton, shoulderButton]
        if stats.inCar || stats.playerDownActive {
            for button in combatButtons { button.isHidden = true }
        }
        if stats.inCar {
            carButton.alpha = 1.0
            carButton.isEnabled = true
            carButton.setTitle("GET OUT", for: .normal)
            carButton.layer.borderColor = UIColor(red: 1.0, green: 0.82, blue: 0.25, alpha: 0.92).cgColor
            jumpButton.isHidden = true
            runButton.isHidden = true
            sprintButton.isHidden = true
            hornButton.isHidden = false
            handbrakeButton.isHidden = false
            hornButton.alpha = 1.0
            handbrakeButton.alpha = 1.0
            var vehicleText = "\(stats.carName.uppercased()) · \(Int(stats.carSpeedKmh.rounded())) km/h"
            if stats.carDamage > GarageCatalog.repairThreshold {
                vehicleText += " · DMG \(Int((stats.carDamage * 100.0).rounded()))%"
            }
            vehicleLabel.text = vehicleText
            vehicleLabel.textColor = .white
            vehiclePanel.isHidden = false
            return
        }
        if stats.playerDownActive { return }
        let firearm = stats.m13EquippedWeapon.isFirearm
        punchButton.isHidden = false
        punchButton.alpha = 1.0
        punchButton.setTitle(firearm ? "FIRE" : "PUNCH", for: .normal)
        heavyButton.isHidden = firearm
        heavyButton.alpha = firearm ? 0.0 : 1.0
        dodgeButton.isHidden = false
        dodgeButton.alpha = 1.0
        aimButton.isHidden = false
        aimButton.setTitle(stats.m13AimActive ? "AIM ON" : "AIM", for: .normal)
        aimButton.alpha = stats.m13AimActive ? 1.0 : 0.86
        reloadButton.isHidden = !firearm
        reloadButton.alpha = firearm ? (stats.m13ReloadProgress > 0.0 ? 0.45 : 1.0) : 0.0
        reloadButton.setTitle(stats.m13ReloadProgress > 0.0 ? "RELOADING" : "RELOAD", for: .normal)
        shoulderButton.isHidden = false
        shoulderButton.alpha = 0.9
        shoulderButton.setTitle(stats.m14ShoulderLeft ? "SWAP L" : "SWAP R", for: .normal)
        jumpButton.isHidden = false
        runButton.isHidden = false
        sprintButton.isHidden = false
        hornButton.isHidden = true
        handbrakeButton.isHidden = true
        sprintButton.alpha = stats.stamina < 1.0 ? 0.45 : (sprintButton.isHighlighted ? 0.7 : 1.0)
        if let near = stats.nearCarName {
            carButton.alpha = 1.0
            carButton.isEnabled = true
            carButton.setTitle("GET IN", for: .normal)
            carButton.layer.borderColor = UIColor(red: 0.35, green: 0.95, blue: 1.0, alpha: 0.92).cgColor
            vehicleLabel.text = "GET IN · \(near.uppercased())"
            vehicleLabel.textColor = UIColor(red: 0.78, green: 0.96, blue: 1.0, alpha: 1.0)
            // Keep the centre bottom clear for the USE prompt near a shop.
            vehiclePanel.isHidden = stats.nearShopPrompt != nil
        } else {
            carButton.alpha = 0.5
            carButton.isEnabled = false
            carButton.setTitle("CAR", for: .normal)
            carButton.layer.borderColor = UIColor.white.withAlphaComponent(0.20).cgColor
            vehiclePanel.isHidden = true
        }
    }

    private func log(sample: FrameSample, timing: FrameTimingSnapshot, stats: WorldStats) {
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
        let memoryMB = String(format: "%.1f", Double(stats.memoryBytes) / 1_048_576.0)
        let speedText = String(format: "%.2f", stats.speed)
        let nightText = String(format: "%.2f", stats.nightFactor)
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
            + "chunks_loaded=\(stats.chunkCount) chunks_total=\(stats.totalChunks) streamed_bytes=\(stats.streamedBytes) memory_mb=\(memoryMB) "
            + "player_x=\(String(format: "%.2f", stats.playerX)) player_y=\(String(format: "%.2f", stats.playerY)) "
            + "player_z=\(String(format: "%.2f", stats.playerZ)) player_speed=\(speedText) stamina=\(String(format: "%.1f", stats.stamina)) "
            + "time_of_day=\(String(format: "%.3f", stats.timeOfDay)) clock=\(stats.clockText) night_factor=\(nightText) "
            + "in_car=\(stats.inCar ? 1 : 0) car_name=\(stats.carName.replacingOccurrences(of: " ", with: "_")) "
            + "car_speed_kmh=\(String(format: "%.1f", stats.carSpeedKmh)) "
            + "near_car=\((stats.nearCarName ?? "none").replacingOccurrences(of: " ", with: "_")) "
            + "car_markers=\(stats.carMarkers.count) "
            + "draw_calls=\(stats.drawCalls) triangles=\(stats.triangleCount) "
            + "quality_active=\(settings.quality.rawValue) quality_user=\(userQuality.rawValue) "
            + "adaptive=\(adaptiveController.isAdapted ? 1 : 0) "
            + "frames=\(String(sample.frameCount))"
        frameLogger.info("\(message, privacy: .public)")
    }
}

extension GameViewController: UIGestureRecognizerDelegate {
    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        true
    }
}

/// Floating glass HUD. It shows only measured values and lets touches pass
/// through to the camera and movement controls.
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
    private let worldLabel = GameHUDView.makePassLabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        setUp()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(_ model: HUDModel) {
        // The compact performance overlay is the default debug view. The
        // large legacy stats panel stays hidden, so skip its string work.
        let outputText = model.edrActive ? String(format: "EDR %.1fx", model.edrHeadroom) : "SDR"
        modeLabel.text = "\(model.qualityTitle.uppercased())  ·  \(model.skyTitle.uppercased())  ·  \(outputText)  ·  REFL \(model.reflectionTitle)"
        if statsPanel.isHidden { return }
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

        let memMB = Double(model.memoryBytes) / 1_048_576.0
        let staminaPct = Int((model.stamina / PlayerPhysicsConstants.maxStamina * 100.0).rounded())
        worldLabel.text = "CHUNKS \(model.chunksLoaded)/\(model.chunksTotal)  ·  MEM \(String(format: "%.0f MB", memMB))  ·  STAMINA \(staminaPct)%  ·  PEDS \(model.pedestrians)  ·  WANTED \(model.wantedStars)/6  ·  \(model.clockText)"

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
        titleLabel.accessibilityLabel = "Vice \(M14Version.marketing) build \(M14Version.build)"

        editionLabel.text = M14Version.marketing
        editionLabel.font = UIFont.systemFont(ofSize: 9, weight: .heavy)
        editionLabel.textColor = UIColor(white: 1.0, alpha: 0.86)
        editionLabel.backgroundColor = M7Style.cyan.withAlphaComponent(0.22)
        editionLabel.textAlignment = .center
        editionLabel.layer.cornerRadius = 7
        editionLabel.layer.masksToBounds = true
        editionLabel.translatesAutoresizingMaskIntoConstraints = false
        viceActivateConstraints([
            editionLabel.widthAnchor.constraint(equalToConstant: 44),
            editionLabel.heightAnchor.constraint(equalToConstant: 20)
        ])

        subtitleLabel.text = "MARISOL · WANTED · \(M14Version.marketing)"
        subtitleLabel.font = UIFont.systemFont(ofSize: 9, weight: .medium)
        subtitleLabel.textColor = UIColor(white: 1.0, alpha: 0.68)

        modeLabel.text = "HIGH · DAY/NIGHT · SDR · REFL RT"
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

        viceActivateConstraints([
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

        worldLabel.textColor = UIColor(red: 0.78, green: 0.96, blue: 1.0, alpha: 0.92)

        let statsStack = UIStackView(arrangedSubviews: [metricsRow, cpuPassLabel, gpuPassLabel, tuneLabel, worldLabel])
        statsStack.axis = .vertical
        statsStack.alignment = .leading
        statsStack.spacing = 3
        statsStack.translatesAutoresizingMaskIntoConstraints = false
        statsPanel.contentView.addSubview(statsStack)

        viceActivateConstraints([
            statsStack.leadingAnchor.constraint(equalTo: statsPanel.contentView.leadingAnchor, constant: 12),
            statsStack.trailingAnchor.constraint(equalTo: statsPanel.contentView.trailingAnchor, constant: -12),
            statsStack.topAnchor.constraint(equalTo: statsPanel.contentView.topAnchor, constant: 8),
            statsStack.bottomAnchor.constraint(equalTo: statsPanel.contentView.bottomAnchor, constant: -8)
        ])

        viceActivateConstraints([
            titlePanel.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor, constant: 20),
            titlePanel.topAnchor.constraint(equalTo: safeAreaLayoutGuide.topAnchor, constant: 12),
            titlePanel.trailingAnchor.constraint(lessThanOrEqualTo: statsPanel.leadingAnchor, constant: -8),

            statsPanel.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor, constant: -20),
            statsPanel.topAnchor.constraint(equalTo: safeAreaLayoutGuide.topAnchor, constant: 12)
        ])
        statsPanel.isHidden = true
    }

    private static func makePanel() -> UIVisualEffectView {
        let panel = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterialDark))
        panel.translatesAutoresizingMaskIntoConstraints = false
        panel.layer.cornerRadius = 20
        panel.layer.cornerCurve = .continuous
        panel.clipsToBounds = true
        panel.layer.borderWidth = 0.5
        panel.layer.borderColor = UIColor.white.withAlphaComponent(0.16).cgColor
        panel.isUserInteractionEnabled = false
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
        viceActivateConstraints([
            divider.widthAnchor.constraint(equalToConstant: 1),
            divider.heightAnchor.constraint(equalToConstant: 26)
        ])
        return divider
    }
}

/// Virtual movement stick. One tracked touch gives an analog vector with
/// x = right and y = forward (up on screen), clamped to unit length.
final class MoveStickView: UIView {
    var onChanged: ((SIMD2<Float>) -> Void)?

    private let baseView = UIView()
    private let knobView = UIView()
    private let titleLabel = UILabel()
    private var activeTouch: UITouch?
    private var vector = SIMD2<Float>(0, 0)
    private let knobSize: CGFloat = 56

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
        isAccessibilityElement = true
        accessibilityLabel = "Move stick"

        baseView.isUserInteractionEnabled = false
        baseView.backgroundColor = UIColor(red: 0.05, green: 0.08, blue: 0.14, alpha: 0.50)
        baseView.layer.borderWidth = 1.0
        baseView.layer.borderColor = UIColor.white.withAlphaComponent(0.28).cgColor
        addSubview(baseView)

        knobView.isUserInteractionEnabled = false
        knobView.backgroundColor = UIColor.white.withAlphaComponent(0.26)
        knobView.layer.borderWidth = 1.0
        knobView.layer.borderColor = UIColor.white.withAlphaComponent(0.48).cgColor
        addSubview(knobView)

        titleLabel.isUserInteractionEnabled = false
        titleLabel.text = "MOVE"
        titleLabel.font = UIFont.systemFont(ofSize: 8, weight: .bold)
        titleLabel.textColor = UIColor(white: 1.0, alpha: 0.48)
        titleLabel.textAlignment = .center
        addSubview(titleLabel)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        baseView.frame = bounds
        baseView.layer.cornerRadius = min(bounds.width, bounds.height) * 0.5
        knobView.bounds = CGRect(x: 0, y: 0, width: knobSize, height: knobSize)
        knobView.layer.cornerRadius = knobSize * 0.5
        titleLabel.frame = CGRect(x: 0, y: bounds.height - 21, width: bounds.width, height: 12)
        applyKnob()
    }

    func cancelTouch() {
        reset()
    }

    private var maxTravel: CGFloat {
        max(min(bounds.width, bounds.height) * 0.5 - knobSize * 0.5 - 6, 10)
    }

    private func applyKnob() {
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let travel = maxTravel
        knobView.center = CGPoint(
            x: center.x + CGFloat(vector.x) * travel,
            y: center.y - CGFloat(vector.y) * travel
        )
    }

    private func update(touch: UITouch) {
        let location = touch.location(in: self)
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let travel = maxTravel
        var dx = location.x - center.x
        var dy = location.y - center.y
        let length = hypot(dx, dy)
        if length > travel, length > 0.001 {
            let scale = travel / length
            dx *= scale
            dy *= scale
        }
        vector = SIMD2<Float>(Float(dx / travel), Float(-dy / travel))
        applyKnob()
        onChanged?(vector)
    }

    private func reset() {
        activeTouch = nil
        vector = SIMD2<Float>(0, 0)
        applyKnob()
        onChanged?(vector)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard activeTouch == nil, let touch = touches.first else { return }
        activeTouch = touch
        update(touch: touch)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let active = activeTouch, touches.contains(active) else { return }
        update(touch: active)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let active = activeTouch, touches.contains(active) else { return }
        reset()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let active = activeTouch, touches.contains(active) else { return }
        reset()
    }
}

/// Six-star wanted HUD with arrest and spike alerts. Hidden while clean so
/// the M5 HUD stays uncluttered.
final class WantedHUDView: UIView {
    private var stars = 0
    private var policeUnits = 0
    private var arrestFlash: Float = 0.0
    private var spikeFlash: Float = 0.0

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        isUserInteractionEnabled = false
        isAccessibilityElement = true
        accessibilityLabel = "No wanted level"
        isHidden = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(stars: Int, units: Int, arrestFlash: Float, spikeFlash: Float) {
        let clamped = min(max(stars, 0), 6)
        let safeArrest = arrestFlash.isFinite ? max(arrestFlash, 0.0) : 0.0
        let safeSpike = spikeFlash.isFinite ? max(spikeFlash, 0.0) : 0.0
        let show = clamped > 0 || safeArrest > 0 || safeSpike > 0
        isHidden = !show
        if self.stars == clamped && policeUnits == units
            && abs(self.arrestFlash - safeArrest) < 0.05
            && abs(self.spikeFlash - safeSpike) < 0.05 {
            return
        }
        self.stars = clamped
        policeUnits = max(units, 0)
        self.arrestFlash = safeArrest
        self.spikeFlash = safeSpike
        if safeArrest > 0 {
            accessibilityLabel = "Busted"
        } else if safeSpike > 0 {
            accessibilityLabel = "Spiked tires"
        } else if clamped > 0 {
            accessibilityLabel = "Wanted level \(clamped) of 6, \(max(units, 0)) police units"
        } else {
            accessibilityLabel = "No wanted level"
        }
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let w = bounds.width
        let h = bounds.height
        guard w > 20, h > 20 else { return }
        _ = ctx
        let alert: String
        if arrestFlash > 0 {
            alert = "BUSTED"
        } else if spikeFlash > 0 {
            alert = "SPIKED TIRES"
        } else {
            alert = "WANTED  \(stars)/6"
        }
        let panel = UIBezierPath(roundedRect: CGRect(x: 6, y: 4, width: w - 12, height: 24), cornerRadius: 12)
        UIColor(red: 0.02, green: 0.03, blue: 0.06, alpha: 0.66).setFill()
        panel.fill()
        UIColor(white: 1.0, alpha: 0.20).setStroke()
        panel.lineWidth = 1.0
        panel.stroke()

        let starSize: CGFloat = 20
        let spacing: CGFloat = 5
        let total = starSize * 6 + spacing * 5
        let startX = (w - total) * 0.5
        let pulse = CGFloat(0.70 + 0.30 * (0.5 + 0.5 * sin(CFAbsoluteTimeGetCurrent() * 12.0)))
        for index in 0..<6 {
            let cx = startX + CGFloat(index) * (starSize + spacing) + starSize * 0.5
            let cy: CGFloat = 16
            let path = WantedHUDView.starPath(
                center: CGPoint(x: cx, y: cy), outer: starSize * 0.5, inner: starSize * 0.22
            )
            if index < stars {
                if arrestFlash > 0 {
                    UIColor(red: 1.0, green: 0.22, blue: 0.18, alpha: pulse).setFill()
                } else {
                    UIColor(red: 1.0, green: 0.78, blue: 0.18, alpha: 0.96).setFill()
                }
                path.fill()
                UIColor(white: 1.0, alpha: 0.38).setStroke()
                path.lineWidth = 0.8
                path.stroke()
            } else {
                UIColor(white: 0.42, alpha: 0.55).setStroke()
                path.lineWidth = 1.1
                path.stroke()
            }
        }

        let alertColor: UIColor
        if arrestFlash > 0 {
            alertColor = UIColor(red: 1.0, green: 0.32, blue: 0.28, alpha: 1.0)
        } else if spikeFlash > 0 {
            alertColor = UIColor(red: 1.0, green: 0.72, blue: 0.22, alpha: 1.0)
        } else {
            alertColor = UIColor(white: 1.0, alpha: 0.90)
        }
        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 10, weight: .heavy),
            .foregroundColor: alertColor,
            .kern: 1.2
        ]
        let text = alert as NSString
        let size = text.size(withAttributes: attributes)
        text.draw(at: CGPoint(x: (w - size.width) * 0.5, y: 33), withAttributes: attributes)
    }

    private static func starPath(center: CGPoint, outer: CGFloat, inner: CGFloat) -> UIBezierPath {
        let path = UIBezierPath()
        for index in 0..<10 {
            let radius = index % 2 == 0 ? outer : inner
            let angle = -CGFloat.pi * 0.5 + CGFloat(index) * CGFloat.pi / 5.0
            let point = CGPoint(
                x: center.x + cos(angle) * radius,
                y: center.y + sin(angle) * radius
            )
            if index == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }
        path.close()
        return path
    }
}

/// Corner minimap: ocean/beach strip, the 8 x 8 city blocks, the road grid,
/// parked and moving cars, and your arrow or car arrow. North is up.
final class MinimapView: UIView {
    private var playerX: Float = CityPlan.playerStart.x
    private var playerZ: Float = CityPlan.playerStart.y
    private var playerYaw: Float = 0.0
    private var carMarkers: [CarMarker] = []
    private var inCar = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        isUserInteractionEnabled = false
        isAccessibilityElement = true
        accessibilityLabel = "Minimap"
        contentMode = .redraw
        backgroundColor = .clear
        layer.cornerRadius = 16
        layer.cornerCurve = .continuous
        clipsToBounds = true
        layer.borderWidth = 1.0
        layer.borderColor = UIColor.white.withAlphaComponent(0.30).cgColor
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(x: Float, z: Float, yaw: Float, markers: [CarMarker] = [], inCar: Bool = false) {
        guard x.isFinite, z.isFinite, yaw.isFinite else { return }
        playerX = x
        playerZ = z
        playerYaw = yaw
        carMarkers = markers
        self.inCar = inCar
        accessibilityLabel = inCar
            ? "Minimap with your car and the road grid"
            : "Minimap with cars and the road grid"
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let w = bounds.width
        let h = bounds.height
        guard w > 4, h > 4 else { return }

        ctx.setFillColor(UIColor(red: 0.03, green: 0.05, blue: 0.09, alpha: 0.88).cgColor)
        ctx.fill(bounds)

        let inset: CGFloat = 7
        let mapX = inset
        let mapY = inset
        let mapW = w - inset * 2
        let mapH = h - inset * 2
        guard mapW > 2, mapH > 2 else { return }

        func point(_ x: Float, _ z: Float) -> CGPoint {
            let p = MinimapMath.point(
                x: x, z: z,
                mapMinX: Float(mapX), mapMinY: Float(mapY),
                mapWidth: Float(mapW), mapHeight: Float(mapH)
            )
            return CGPoint(x: CGFloat(p.x), y: CGFloat(p.y))
        }

        // Land base (wet roads) north of the promenade.
        let landTopY = point(0, -457.0).y
        ctx.setFillColor(UIColor(red: 0.075, green: 0.09, blue: 0.125, alpha: 0.95).cgColor)
        ctx.fill(CGRect(x: mapX, y: landTopY, width: mapW, height: max(mapY + mapH - landTopY, 0)))

        // Sand strip from shore to promenade.
        let sandTop = point(0, CityPlan.promenadeSouthZ).y
        let sandBottom = point(0, CityPlan.shoreZ).y
        ctx.setFillColor(UIColor(red: 0.52, green: 0.43, blue: 0.29, alpha: 0.95).cgColor)
        ctx.fill(CGRect(x: mapX, y: sandTop, width: mapW, height: max(sandBottom - sandTop, 1)))

        // Promenade strip.
        let promenadeTop = point(0, CityPlan.promenadeNorthZ).y
        ctx.setFillColor(UIColor(red: 0.34, green: 0.31, blue: 0.33, alpha: 0.95).cgColor)
        ctx.fill(CGRect(x: mapX, y: promenadeTop, width: mapW, height: max(sandTop - promenadeTop, 1)))

        // Ocean beyond the shoreline.
        let waterTopY = point(0, CityPlan.shoreZ).y
        ctx.setFillColor(UIColor(red: 0.04, green: 0.16, blue: 0.28, alpha: 0.95).cgColor)
        ctx.fill(CGRect(x: mapX, y: waterTopY, width: mapW, height: max(mapY + mapH - waterTopY, 1)))

        // City blocks of rows 1...7, inset from the roads.
        ctx.setFillColor(UIColor(red: 0.25, green: 0.31, blue: 0.40, alpha: 0.96).cgColor)
        for row in 1..<CityPlan.chunkCount {
            for col in 0..<CityPlan.chunkCount {
                let b = CityPlan.chunkBounds(col: col, row: row)
                let topLeft = point(b.minX + CityPlan.sidewalkInset, b.maxZ - CityPlan.sidewalkInset)
                let bottomRight = point(b.maxX - CityPlan.sidewalkInset, b.minZ + CityPlan.sidewalkInset)
                let blockRect = CGRect(
                    x: topLeft.x,
                    y: topLeft.y,
                    width: max(bottomRight.x - topLeft.x, 1),
                    height: max(bottomRight.y - topLeft.y, 1)
                )
                ctx.fill(blockRect)
            }
        }

        // Explicit road grid: coast road and city streets at 150 m spacing.
        let gridTop = point(0, CityPlan.halfExtent).y
        let gridBottom = point(0, CityPlan.promenadeNorthZ).y
        let roadWidth: CGFloat = 1.6
        ctx.setFillColor(UIColor(red: 0.36, green: 0.41, blue: 0.50, alpha: 0.95).cgColor)
        var roadLine: Float = -450.0
        while roadLine <= 450.01 {
            let lineX = point(roadLine, 0).x
            ctx.fill(CGRect(
                x: lineX - roadWidth * 0.5,
                y: gridTop,
                width: roadWidth,
                height: max(gridBottom - gridTop, 1)
            ))
            let lineY = point(0, roadLine).y
            ctx.fill(CGRect(
                x: mapX,
                y: lineY - roadWidth * 0.5,
                width: mapW,
                height: roadWidth
            ))
            roadLine += 150.0
        }

        // Car markers: parked cars pale, moving traffic orange, driven car
        // uses the large arrow below.
        for marker in carMarkers where !marker.isDriven {
            let mp = point(marker.position.x, marker.position.y)
            let radius: CGSize = marker.isTraffic
                ? CGSize(width: 4.2, height: 4.2)
                : CGSize(width: 4.6, height: 4.6)
            let color = marker.isTraffic
                ? UIColor(red: 1.0, green: 0.54, blue: 0.22, alpha: 1.0)
                : UIColor(red: 0.88, green: 0.92, blue: 0.97, alpha: 0.95)
            ctx.setFillColor(color.cgColor)
            ctx.fillEllipse(in: CGRect(
                x: mp.x - radius.width * 0.5,
                y: mp.y - radius.height * 0.5,
                width: radius.width,
                height: radius.height
            ))
        }

        // Thin inner frame.
        let mapRect = CGRect(x: mapX, y: mapY, width: mapW, height: mapH)
        ctx.setStrokeColor(UIColor.white.withAlphaComponent(0.16).cgColor)
        ctx.setLineWidth(1.0)
        ctx.stroke(mapRect)

        // Your arrow: yellow and larger in a car, cyan on foot.
        let p = point(playerX, playerZ)
        let dir = MinimapMath.arrowDirection(yaw: playerYaw)
        let dx = CGFloat(dir.x)
        let dy = CGFloat(dir.y)
        let px = -dy
        let py = dx
        let arrowScale: CGFloat = inCar ? 1.25 : 1.0
        let tip = CGPoint(x: p.x + dx * 7.0 * arrowScale, y: p.y + dy * 7.0 * arrowScale)
        let left = CGPoint(
            x: p.x - dx * 3.5 * arrowScale + px * 4.0 * arrowScale,
            y: p.y - dy * 3.5 * arrowScale + py * 4.0 * arrowScale
        )
        let right = CGPoint(
            x: p.x - dx * 3.5 * arrowScale - px * 4.0 * arrowScale,
            y: p.y - dy * 3.5 * arrowScale - py * 4.0 * arrowScale
        )
        let arrowColor = inCar
            ? UIColor(red: 1.0, green: 0.82, blue: 0.22, alpha: 1.0)
            : UIColor(red: 0.35, green: 0.95, blue: 1.0, alpha: 1.0)
        ctx.setFillColor(arrowColor.cgColor)
        ctx.beginPath()
        ctx.move(to: tip)
        ctx.addLine(to: left)
        ctx.addLine(to: right)
        ctx.closePath()
        ctx.fillPath()
        ctx.setStrokeColor(UIColor(white: 0.0, alpha: 0.65).cgColor)
        ctx.setLineWidth(1.0)
        ctx.beginPath()
        ctx.move(to: tip)
        ctx.addLine(to: left)
        ctx.addLine(to: right)
        ctx.closePath()
        ctx.strokePath()

        // Small north marker.
        let northAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 7, weight: .heavy),
            .foregroundColor: UIColor(white: 1.0, alpha: 0.75)
        ]
        ("N" as NSString).draw(at: CGPoint(x: mapRect.maxX - 10, y: mapRect.minY + 2), withAttributes: northAttrs)
    }
}
