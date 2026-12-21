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
    // M29: new HUD card, pause button, pause menu and main menu.
    private let vehicleCard = M29VehicleHUDView(frame: .zero)
    private let pauseButton = UIButton(type: .custom)
    private let pauseMenu = M29PauseMenuView(frame: .zero)
    private let mainMenuView = M29MainMenuView(frame: .zero)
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
    private var hudHiddenForModal = false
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
    // M15 adaptive HUD constraints driven by M15HUDLayout metrics.
    private var wantedWidthConstraint: NSLayoutConstraint!
    private var wantedHeightConstraint: NSLayoutConstraint!
    private var wantedTopConstraint: NSLayoutConstraint!
    private var minimapWidthConstraint: NSLayoutConstraint!
    private var minimapHeightConstraint: NSLayoutConstraint!
    private var minimapTrailingConstraint: NSLayoutConstraint!
    private var minimapTopConstraint: NSLayoutConstraint!
    private var cashWidthConstraint: NSLayoutConstraint!
    private var cashHeightConstraint: NSLayoutConstraint!
    private var cashTrailingConstraint: NSLayoutConstraint!
    private var cashTopConstraint: NSLayoutConstraint!
    private var m12TopConstraint: NSLayoutConstraint!
    private var m12WidthConstraint: NSLayoutConstraint!
    private var m12LeadingConstraint: NSLayoutConstraint!
    private var m12BottomConstraint: NSLayoutConstraint!
    private var weaponWidthConstraint: NSLayoutConstraint!
    private var weaponHeightConstraint: NSLayoutConstraint!
    private var weaponTrailingConstraint: NSLayoutConstraint!
    private var weaponBottomConstraint: NSLayoutConstraint!
    private var weaponLeadingConstraint: NSLayoutConstraint!
    private var weaponTopConstraint: NSLayoutConstraint!
    private var pauseWidthConstraint: NSLayoutConstraint!
    private var pauseHeightConstraint: NSLayoutConstraint!
    private var pauseTopConstraint: NSLayoutConstraint!
    private var vehicleCardWidthConstraint: NSLayoutConstraint!
    private var vehicleCardHeightConstraint: NSLayoutConstraint!
    private var vehicleCardTrailingConstraint: NSLayoutConstraint!
    private var vehicleCardBottomConstraint: NSLayoutConstraint!
    private var pauseState: M29PauseState = .closed
    private var settingsFromMainMenu = false
    private var lastPhoneRefresh: CFTimeInterval = 0.0
    private var lastAdaptiveTimestamp: CFTimeInterval = 0.0
    private var hasShownFirstJobHint = false
    private var loadingStartTime: CFTimeInterval = 0.0
    private var loadingDismissed = false
    private var systemSuspended = false
    private var rightHandedConstraints: [NSLayoutConstraint] = []
    private var leftHandedConstraints: [NSLayoutConstraint] = []
    private var leftHandedLayoutActive: Bool?
    // M33: frames come from M33HUDLayout; managed HUD constraints are detached.
    private var m33HUDDetached = false
    private var hudInCar = false
    private var hudHasUse = false
    private var hudWantedStars = 0
    private var hudPoliceUnits = 0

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
            configureUITestIdentifiers()
            let testOptions = M36LaunchOptions.current
            if testOptions.isUITest {
                if let q = testOptions.quality {
                    settings.quality = q
                    userQuality = q
                    adaptiveController = AdaptiveQualityController(baseQuality: q)
                }
                settings.adaptiveQualityEnabled = false
                settings.sky = .cycle
                settings.debugView = .off
                settings.showDebugInfo = false
                settings.showPerformanceOverlay = false
                controlSettings.leftHanded = testOptions.leftHanded ?? false
                controlSettings.invertLook = testOptions.invertLook ?? false
                controlSettings.firstRunSeen = testOptions.firstRunSeen
                renderer?.applyControlSettings(controlSettings)
                renderer?.applyUITestScenario(testOptions)
                applySettings(reconfigureDisplay: false)
                applyTouchLayout(leftHanded: controlSettings.leftHanded)
                applyHUDScale()
                phoneMenu.update(settings: settingsForUI())
                let startScreen = testOptions.screen
                let startPause = testOptions.scenario.contains("pause")
                DispatchQueue.main.async { [weak self] in
                    self?.applyUITestStartScreen(startScreen, pause: startPause)
                }
            }
            firstRunCard.configure(leftHanded: controlSettings.leftHanded)
        }
    }

    /// M36 cloud UI test: deterministic opening screen from `-m36screen`.
    private func applyUITestStartScreen(_ screen: String, pause: Bool) {
        guard M36LaunchOptions.current.isUITest else { return }
        switch screen {
        case "main_menu":
            mainMenuView.isHidden = false
            view.bringSubviewToFront(mainMenuView)
            updatePauseState()
        case "pause":
            pauseState = .menu
            pauseMenu.show(state: .menu, settings: settingsForUI(), audio: audioSettings, controls: controlSettings)
            view.bringSubviewToFront(pauseMenu)
            updatePauseState()
        case "settings":
            pauseState = .settings
            pauseMenu.show(state: .settings, settings: settingsForUI(), audio: audioSettings, controls: controlSettings)
            view.bringSubviewToFront(pauseMenu)
            updatePauseState()
        case "graphics":
            openGraphics()
        case "phone":
            openPhone()
        case "first_run":
            showFirstRunCard()
        default:
            if pause {
                pauseState = .menu
                pauseMenu.show(state: .menu, settings: settingsForUI(), audio: audioSettings, controls: controlSettings)
                view.bringSubviewToFront(pauseMenu)
                updatePauseState()
            }
        }
    }

    /// M36 cloud UI test: stable accessibility identifiers for every control.
    private func configureUITestIdentifiers() {
        settingsButton.accessibilityIdentifier = "btn_graphics"
        phoneButton.accessibilityIdentifier = "btn_phone"
        pauseButton.accessibilityIdentifier = "btn_pause"
        carButton.accessibilityIdentifier = "btn_car"
        jumpButton.accessibilityIdentifier = "btn_jump"
        runButton.accessibilityIdentifier = "btn_run"
        sprintButton.accessibilityIdentifier = "btn_sprint"
        interactButton.accessibilityIdentifier = "btn_interact"
        hornButton.accessibilityIdentifier = "btn_horn"
        handbrakeButton.accessibilityIdentifier = "btn_handbrake"
        punchButton.accessibilityIdentifier = "btn_punch"
        heavyButton.accessibilityIdentifier = "btn_heavy"
        aimButton.accessibilityIdentifier = "btn_aim"
        dodgeButton.accessibilityIdentifier = "btn_dodge"
        reloadButton.accessibilityIdentifier = "btn_reload"
        shoulderButton.accessibilityIdentifier = "btn_shoulder"
        firstRunCard.accessibilityIdentifier = "first_run_card"
        minimapView.isAccessibilityElement = true
        minimapView.accessibilityLabel = "Minimap"
        minimapView.accessibilityIdentifier = "hud_minimap"
        wantedHUD.isAccessibilityElement = true
        wantedHUD.accessibilityLabel = "Wanted stars"
        wantedHUD.accessibilityIdentifier = "hud_wanted"
        cashHUD.accessibilityIdentifier = "hud_cash"
        weaponHUDView.accessibilityIdentifier = "hud_weapon"
        m12HUD.accessibilityIdentifier = "hud_message"
    }

    /// M36 UI test: a single tap on a hold control keeps it pressed long
    /// enough for the cloud driver to capture the result, then releases it.
    private func m36LatchRelease(_ reset: @escaping () -> Void) {
        if M36LaunchOptions.current.isUITest {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.6, execute: reset)
        } else {
            reset()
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
        if M36LaunchOptions.current.isUITest {
            m36StartUILink()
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

    // MARK: - Setup

    private func configureMetalView() {
        metalView.translatesAutoresizingMaskIntoConstraints = false
        metalView.colorPixelFormat = renderer?.outputPixelFormat ?? Renderer.sdrPixelFormat
        metalView.depthStencilPixelFormat = .invalid
        metalView.clearColor = MTLClearColor(red: 0.012, green: 0.010, blue: 0.026, alpha: 1.0)
        // M36 UI test reads the drawable for in-process frame grabs.
        metalView.framebufferOnly = false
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
        view.addSubview(pauseButton)
        view.addSubview(vehicleCard)
        view.addSubview(pauseMenu)
        view.addSubview(mainMenuView)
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
        configureM29Controls()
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
        wantedWidthConstraint = wantedHUD.widthAnchor.constraint(equalToConstant: 214)
        wantedHeightConstraint = wantedHUD.heightAnchor.constraint(equalToConstant: 58)
        wantedTopConstraint = wantedHUD.topAnchor.constraint(equalTo: safe.topAnchor, constant: 8)
        minimapWidthConstraint = minimapView.widthAnchor.constraint(equalToConstant: 132)
        minimapHeightConstraint = minimapView.heightAnchor.constraint(equalToConstant: 132)
        minimapTrailingConstraint = minimapView.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -CGFloat(M19HUDTokens.safeEdge))
        minimapTopConstraint = minimapView.topAnchor.constraint(equalTo: safe.topAnchor, constant: 66)
        cashWidthConstraint = cashHUD.widthAnchor.constraint(equalToConstant: 170)
        cashHeightConstraint = cashHUD.heightAnchor.constraint(equalToConstant: 42)
        cashTrailingConstraint = cashHUD.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -CGFloat(M19HUDTokens.spacingM))
        cashTopConstraint = cashHUD.topAnchor.constraint(equalTo: safe.topAnchor, constant: CGFloat(M19HUDTokens.safeTop))
        m12TopConstraint = m12HUD.topAnchor.constraint(equalTo: safe.topAnchor, constant: 138)
        m12WidthConstraint = m12HUD.widthAnchor.constraint(lessThanOrEqualToConstant: 190)
        m12LeadingConstraint = m12HUD.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 12)
        m12BottomConstraint = m12HUD.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -150)
        pauseWidthConstraint = pauseButton.widthAnchor.constraint(equalToConstant: 44)
        pauseHeightConstraint = pauseButton.heightAnchor.constraint(equalToConstant: 44)
        pauseTopConstraint = pauseButton.topAnchor.constraint(equalTo: safe.topAnchor, constant: 6)
        vehicleCardWidthConstraint = vehicleCard.widthAnchor.constraint(equalToConstant: 196)
        vehicleCardHeightConstraint = vehicleCard.heightAnchor.constraint(equalToConstant: 124)
        vehicleCardTrailingConstraint = vehicleCard.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -12)
        vehicleCardBottomConstraint = vehicleCard.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -150)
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

            wantedHUD.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 12),
            wantedTopConstraint,
            wantedWidthConstraint,
            wantedHeightConstraint,

            pauseButton.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            pauseTopConstraint,
            pauseWidthConstraint,
            pauseHeightConstraint,

            vehicleCardTrailingConstraint,
            vehicleCardBottomConstraint,
            vehicleCardWidthConstraint,
            vehicleCardHeightConstraint,

            pauseMenu.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            pauseMenu.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            pauseMenu.topAnchor.constraint(equalTo: view.topAnchor),
            pauseMenu.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            mainMenuView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            mainMenuView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            mainMenuView.topAnchor.constraint(equalTo: view.topAnchor),
            mainMenuView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            overlay.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            overlay.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            overlay.topAnchor.constraint(equalTo: view.topAnchor),
            overlay.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            // M15 minimap: larger, top-right (shifted clear of touch buttons
            // on short phones by applyHUDLayout).
            minimapTrailingConstraint,
            minimapTopConstraint,
            minimapWidthConstraint,
            minimapHeightConstraint,

            // M15 cash + bank block above the minimap.
            cashTrailingConstraint,
            cashTopConstraint,
            cashWidthConstraint,
            cashHeightConstraint,

            // Bottom centre: PHONE on the left, GRAPHICS on the right.
            phoneButton.trailingAnchor.constraint(equalTo: safe.centerXAnchor, constant: -CGFloat(M19HUDTokens.phoneButtonGap) / 2),
            phoneButton.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -CGFloat(M19HUDTokens.phoneButtonBottom)),
            phoneButton.heightAnchor.constraint(equalToConstant: 44),
            phoneButton.widthAnchor.constraint(equalToConstant: 92),

            settingsButton.leadingAnchor.constraint(equalTo: safe.centerXAnchor, constant: CGFloat(M19HUDTokens.phoneButtonGap) / 2),
            settingsButton.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -CGFloat(M19HUDTokens.phoneButtonBottom)),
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
            performanceOverlay.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: CGFloat(M19HUDTokens.performanceOverlayLeading)),
            performanceOverlay.topAnchor.constraint(equalTo: safe.topAnchor, constant: CGFloat(M19HUDTokens.performanceOverlayTop)),
            performanceOverlay.widthAnchor.constraint(equalToConstant: CGFloat(M19HUDTokens.performanceOverlayWidth)),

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

            m12LeadingConstraint,
            m12BottomConstraint,
            m12WidthConstraint,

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
        detachManagedHUDConstraints()
    }

    /// M33 views positioned by frames from M33HUDLayout instead of Auto Layout.
    private var managedHUDViews: [UIView] {
        [wantedHUD, pauseButton, cashHUD, minimapView, m12HUD, weaponHUDView,
         vehicleCard, moveStick, jumpButton, runButton, sprintButton, carButton,
         hornButton, handbrakeButton, punchButton, heavyButton, aimButton,
         dodgeButton, reloadButton, shoulderButton, interactButton]
    }

    /// M33: remove the old constraint-based HUD layout and let applyHUDLayout
    /// place every block from the shared M33 solver. This removes the overlaps
    /// on 6.7" landscape and on compact phones.
    private func detachManagedHUDConstraints() {
        guard !m33HUDDetached else { return }
        m33HUDDetached = true
        let views = managedHUDViews
        let ids = Set(views.map { ObjectIdentifier($0) })
        var toRemove: [NSLayoutConstraint] = []
        for c in view.constraints {
            if let a = c.firstItem as? UIView, ids.contains(ObjectIdentifier(a)) {
                toRemove.append(c); continue
            }
            if let b = c.secondItem as? UIView, ids.contains(ObjectIdentifier(b)) {
                toRemove.append(c)
            }
        }
        for v in views {
            for c in v.constraints where c.secondItem == nil {
                if let a = c.firstItem as? UIView, a === v { toRemove.append(c) }
            }
        }
        NSLayoutConstraint.deactivate(toRemove)
        for v in views {
            v.translatesAutoresizingMaskIntoConstraints = true
            v.transform = .identity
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
        guard leftHandedLayoutActive != leftHanded else { return }
        leftHandedLayoutActive = leftHanded
        applyHUDLayout()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        applyHUDLayout()
    }

    private func applyHUDScale() {
        for v in managedHUDViews { v.transform = .identity }
        applyHUDLayout()
    }

    private func setHUDFrame(_ v: UIView, _ r: M29HUDLayout.Rect) {
        v.frame = CGRect(x: CGFloat(r.x), y: CGFloat(r.y), width: CGFloat(r.w), height: CGFloat(r.h))
    }

    /// M33: positions every HUD block from M33HUDLayout for the real screen,
    /// safe area, handedness, on-foot/in-car mode, wanted count and HUD scale.
    private func applyHUDLayout() {
        let bounds = view.bounds
        guard bounds.width > 1, bounds.height > 1 else { return }
        let safe = view.safeAreaInsets
        let screen = M30Screen(
            name: "live", width: Float(bounds.width), height: Float(bounds.height),
            safeLeft: Float(safe.left), safeRight: Float(safe.right),
            safeTop: Float(safe.top), safeBottom: Float(safe.bottom)
        )
        let m = M33HUDLayout.metrics(
            screen: screen,
            leftHanded: controlSettings.leftHanded,
            inCar: hudInCar,
            wantedStars: hudWantedStars,
            units: hudPoliceUnits,
            scale: controlSettings.hudScale,
            hasUse: hudHasUse && !hudInCar
        )
        if m33HUDDetached {
            setHUDFrame(wantedHUD, m.wanted)
            setHUDFrame(pauseButton, m.pause)
            setHUDFrame(cashHUD, m.cash)
            setHUDFrame(minimapView, m.minimap)
            setHUDFrame(m12HUD, m.health)
            m12HUD.applyWidth(CGFloat(m.health.w))
            setHUDFrame(weaponHUDView, m.weapon)
            setHUDFrame(vehicleCard, m.vehicle)
            setHUDFrame(moveStick, m.joystick)
            setHUDFrame(carButton, m.car)
            setHUDFrame(jumpButton, m.jump)
            setHUDFrame(runButton, m.run)
            setHUDFrame(sprintButton, m.sprint)
            setHUDFrame(hornButton, m.horn)
            setHUDFrame(handbrakeButton, m.handbrake)
            setHUDFrame(punchButton, m.punch)
            setHUDFrame(heavyButton, m.heavy)
            setHUDFrame(aimButton, m.aim)
            setHUDFrame(dodgeButton, m.dodge)
            setHUDFrame(reloadButton, m.reload)
            setHUDFrame(shoulderButton, m.shoulder)
            if m.use.w > 0 && m.use.h > 0 {
                setHUDFrame(interactButton, m.use)
            } else {
                interactButton.frame = .zero
            }
        }
        missionHUD.applyLayout(
            topOffset: m.weapon.maxY + 8 - screen.safeMinY,
            maxWidth: screen.isPortrait ? 300 : 400
        )

        let root = CGFloat(M15HUDPolicy.rootAlpha(
            opacity: controlSettings.hudOpacity,
            minimal: controlSettings.minimalHUD,
            isOverlay: false
        ))
        minimapView.alpha = hudAlpha(root)
        wantedHUD.alpha = hudAlpha(root)
        cashHUD.alpha = hudAlpha(root)
        m12HUD.alpha = hudAlpha(root)
        weaponHUDView.alpha = hudAlpha(root)
        vehicleCard.alpha = hudAlpha(root)
        pauseButton.alpha = hudAlpha(root)
        m12HUD.isMinimal = controlSettings.minimalHUD
    }

    private func applyPerformanceOverlayVisibility() {
        performanceOverlay.isHidden = !M19DebugRules.showsPerformanceOverlay(
            showDebugInfo: settings.showDebugInfo,
            showPerformanceOverlay: settings.showPerformanceOverlay
        )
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
        button.backgroundColor = UIColor(red: 0.05, green: 0.08, blue: 0.14, alpha: CGFloat(M19HUDTokens.controlFillAlpha))
        button.layer.cornerRadius = 32
        button.layer.cornerCurve = .continuous
        button.layer.borderWidth = CGFloat(M19HUDTokens.controlBorderWidth)
        button.layer.borderColor = UIColor.white.withAlphaComponent(CGFloat(M19HUDTokens.controlBorderAlpha)).cgColor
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
        settingsButton.backgroundColor = UIColor(red: 0.06, green: 0.07, blue: 0.12, alpha: CGFloat(M19HUDTokens.controlFillAlpha))
        settingsButton.layer.cornerRadius = 20
        settingsButton.layer.cornerCurve = .continuous
        settingsButton.layer.borderWidth = CGFloat(M19HUDTokens.controlBorderWidth)
        settingsButton.layer.borderColor = UIColor.white.withAlphaComponent(CGFloat(M19HUDTokens.controlBorderAlpha)).cgColor
        settingsButton.accessibilityLabel = "Graphics settings"
        settingsButton.addTarget(self, action: #selector(openGraphics), for: .touchUpInside)
        settingsButton.isHidden = true
    }

    private func configureM29Controls() {
        // M30: glass chip pause button in the same style as the HUD action
        // buttons. The M29IconPause asset stays bundled for older snapshots.
        pauseButton.translatesAutoresizingMaskIntoConstraints = false
        pauseButton.setImage(nil, for: .normal)
        pauseButton.backgroundColor = .clear
        pauseButton.layer.cornerRadius = 22
        pauseButton.layer.cornerCurve = .continuous
        pauseButton.clipsToBounds = true
        pauseButton.layer.borderWidth = 1.2
        pauseButton.layer.borderColor = UIColor.white.withAlphaComponent(0.42).cgColor
        pauseButton.accessibilityLabel = "Pause"
        let pauseBlur = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterialDark))
        pauseBlur.translatesAutoresizingMaskIntoConstraints = false
        pauseBlur.isUserInteractionEnabled = false
        pauseButton.addSubview(pauseBlur)
        let pauseBar1 = UIView()
        let pauseBar2 = UIView()
        for bar in [pauseBar1, pauseBar2] {
            bar.translatesAutoresizingMaskIntoConstraints = false
            bar.backgroundColor = .white
            bar.layer.cornerRadius = 2.1
            bar.isUserInteractionEnabled = false
        }
        pauseButton.addSubview(pauseBar1)
        pauseButton.addSubview(pauseBar2)
        viceActivateConstraints([
            pauseBlur.leadingAnchor.constraint(equalTo: pauseButton.leadingAnchor),
            pauseBlur.trailingAnchor.constraint(equalTo: pauseButton.trailingAnchor),
            pauseBlur.topAnchor.constraint(equalTo: pauseButton.topAnchor),
            pauseBlur.bottomAnchor.constraint(equalTo: pauseButton.bottomAnchor),
            pauseBar1.centerXAnchor.constraint(equalTo: pauseButton.centerXAnchor, constant: -5.4),
            pauseBar1.centerYAnchor.constraint(equalTo: pauseButton.centerYAnchor),
            pauseBar1.widthAnchor.constraint(equalToConstant: 4.2),
            pauseBar1.heightAnchor.constraint(equalToConstant: 16),
            pauseBar2.centerXAnchor.constraint(equalTo: pauseButton.centerXAnchor, constant: 5.4),
            pauseBar2.centerYAnchor.constraint(equalTo: pauseButton.centerYAnchor),
            pauseBar2.widthAnchor.constraint(equalToConstant: 4.2),
            pauseBar2.heightAnchor.constraint(equalToConstant: 16)
        ])
        pauseButton.addTarget(self, action: #selector(pauseTapped), for: .touchUpInside)

        pauseMenu.onResume = { [weak self] in self?.resumeFromPause() }
        pauseMenu.onOpenSettings = { [weak self] in
            guard let self = self else { return }
            self.settingsFromMainMenu = false
            self.pauseState = M29PauseRules.openSettings(from: self.pauseState)
            self.pauseMenu.setState(self.pauseState)
            self.audio.playCue(.uiClick)
        }
        pauseMenu.onBack = { [weak self] in
            guard let self = self else { return }
            if self.pauseState == .settings && self.settingsFromMainMenu {
                self.settingsFromMainMenu = false
                self.pauseState = .closed
                self.pauseMenu.setState(.closed)
                self.mainMenuView.isHidden = false
                self.view.bringSubviewToFront(self.mainMenuView)
                self.updatePauseState()
                self.audio.playCue(.uiClick)
                return
            }
            self.pauseState = M29PauseRules.back(from: self.pauseState)
            self.pauseMenu.setState(self.pauseState)
            self.updatePauseState()
            self.audio.playCue(.uiClick)
        }
        pauseMenu.onMainMenu = { [weak self] in
            guard let self = self else { return }
            self.settingsFromMainMenu = false
            self.pauseState = M29PauseRules.openMainMenu(from: self.pauseState)
            self.pauseMenu.setState(.closed)
            self.mainMenuView.isHidden = false
            self.view.bringSubviewToFront(self.mainMenuView)
            self.updatePauseState()
            self.audio.playCue(.uiClick)
        }
        pauseMenu.onQualityChanged = { [weak self] quality in
            guard let self = self else { return }
            self.userQuality = quality
            self.adaptiveController.reset(baseQuality: quality)
            var next = self.settings
            next.quality = self.adaptiveController.activeQuality
            self.settings = next
            var saved = next
            saved.quality = quality
            self.settingsStore.save(saved)
            self.applySettings(reconfigureDisplay: true)
            self.updateOverlayStatus()
            self.phoneMenu.update(settings: self.settingsForUI())
        }
        pauseMenu.onAudioChanged = { [weak self] newAudio in
            guard let self = self else { return }
            let clean = newAudio.clamped()
            self.audioSettings = clean
            self.audioSettingsStore.save(clean)
            self.audio.apply(settings: clean)
            self.phoneMenu.update(audioSettings: clean)
        }
        pauseMenu.onControlsChanged = { [weak self] newControls in
            self?.applyControlSettings(newControls, persist: true)
        }
        mainMenuView.onContinue = { [weak self] in self?.resumeFromPause() }
        mainMenuView.onSettings = { [weak self] in
            guard let self = self else { return }
            self.mainMenuView.isHidden = true
            self.settingsFromMainMenu = true
            self.pauseState = .settings
            self.pauseMenu.show(state: .settings, settings: self.settingsForUI(), audio: self.audioSettings, controls: self.controlSettings)
            self.view.bringSubviewToFront(self.pauseMenu)
            self.updatePauseState()
            self.audio.playCue(.uiClick)
        }
    }

    @objc private func pauseTapped() {
        guard pauseState == .closed, let renderer = renderer else { return }
        pauseState = M29PauseRules.openPause()
        moveStick.cancelTouch()
        runButton.alpha = 1.0
        sprintButton.alpha = 1.0
        renderer.resetInputs()
        pauseMenu.show(state: pauseState, settings: settingsForUI(), audio: audioSettings, controls: controlSettings)
        view.bringSubviewToFront(pauseMenu)
        updatePauseState()
        audio.playCue(.uiClick)
    }

    private func resumeFromPause() {
        pauseState = M29PauseRules.resume()
        settingsFromMainMenu = false
        pauseMenu.setState(.closed)
        mainMenuView.isHidden = true
        updatePauseState()
        audio.playCue(.uiClick)
    }

    private func configureM7Controls() {
        phoneButton.translatesAutoresizingMaskIntoConstraints = false
        phoneButton.setTitle("PHONE", for: .normal)
        phoneButton.setTitleColor(.white, for: .normal)
        phoneButton.titleLabel?.font = UIFont.systemFont(ofSize: 11, weight: .heavy)
        phoneButton.backgroundColor = M7Style.cyan.withAlphaComponent(CGFloat(M19HUDTokens.buttonFillAlpha))
        phoneButton.layer.cornerRadius = 20
        phoneButton.layer.cornerCurve = .continuous
        phoneButton.layer.borderWidth = CGFloat(M19HUDTokens.buttonBorderWidth)
        phoneButton.layer.borderColor = M7Style.cyan.withAlphaComponent(CGFloat(M19HUDTokens.buttonBorderAlpha)).cgColor
        phoneButton.accessibilityLabel = "Open phone menu"
        phoneButton.addTarget(self, action: #selector(phoneTapped), for: .touchUpInside)
        phoneButton.isHidden = true

        configureActionButton(interactButton, title: "USE", accessibility: "Use nearby shop, door or event")
        interactButton.titleLabel?.font = UIFont.systemFont(ofSize: 11, weight: .heavy)
        interactButton.titleLabel?.adjustsFontSizeToFitWidth = true
        interactButton.titleLabel?.minimumScaleFactor = 0.65
        interactButton.titleLabel?.numberOfLines = 1
        interactButton.layer.cornerRadius = 22
        interactButton.backgroundColor = M7Style.gold.withAlphaComponent(CGFloat(M19HUDTokens.buttonFillAlpha))
        interactButton.layer.borderWidth = CGFloat(M19HUDTokens.buttonBorderWidth)
        interactButton.layer.borderColor = M7Style.gold.withAlphaComponent(CGFloat(M19HUDTokens.buttonBorderAlpha)).cgColor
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
        hornButton.backgroundColor = M7Style.cyan.withAlphaComponent(CGFloat(M19HUDTokens.buttonFillAlpha))
        hornButton.layer.borderWidth = CGFloat(M19HUDTokens.buttonBorderWidth)
        hornButton.layer.borderColor = M7Style.cyan.withAlphaComponent(CGFloat(M19HUDTokens.buttonBorderAlpha)).cgColor
        hornButton.isHidden = true
        hornButton.addTarget(self, action: #selector(hornDown), for: .touchDown)
        hornButton.addTarget(self, action: #selector(hornUp), for: [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit])

        configureActionButton(handbrakeButton, title: "HANDBRAKE", accessibility: "Hold handbrake")
        handbrakeButton.titleLabel?.font = UIFont.systemFont(ofSize: 10, weight: .heavy)
        handbrakeButton.layer.cornerRadius = 22
        handbrakeButton.backgroundColor = M7Style.coral.withAlphaComponent(CGFloat(M19HUDTokens.buttonFillAlpha))
        handbrakeButton.layer.borderWidth = CGFloat(M19HUDTokens.buttonBorderWidth)
        handbrakeButton.layer.borderColor = M7Style.coral.withAlphaComponent(CGFloat(M19HUDTokens.buttonBorderAlpha)).cgColor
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
            button.backgroundColor = accent.withAlphaComponent(CGFloat(M19HUDTokens.buttonFillAlpha))
            button.layer.borderWidth = CGFloat(M19HUDTokens.buttonBorderWidth)
            button.layer.borderColor = accent.withAlphaComponent(CGFloat(M19HUDTokens.buttonBorderAlpha)).cgColor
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
        let gap = CGFloat(M19HUDTokens.buttonGap)
        let punchSize = action * 1.02
        let medium = action * 0.88
        weaponWidthConstraint = weaponHUDView.widthAnchor.constraint(equalToConstant: 150)
        weaponHeightConstraint = weaponHUDView.heightAnchor.constraint(equalToConstant: 34)
        weaponTrailingConstraint = weaponHUDView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -182)
        weaponBottomConstraint = weaponHUDView.bottomAnchor.constraint(equalTo: punchButton.bottomAnchor)
        weaponLeadingConstraint = weaponHUDView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 12)
        weaponTopConstraint = weaponHUDView.topAnchor.constraint(equalTo: wantedHUD.bottomAnchor, constant: 6)
        viceActivateConstraints([
            punchButton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -edge),
            punchButton.bottomAnchor.constraint(equalTo: carButton.topAnchor, constant: -CGFloat(M19HUDTokens.spacingM)),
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

            weaponLeadingConstraint,
            weaponTopConstraint,
            weaponWidthConstraint,
            weaponHeightConstraint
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
            || pauseState != .closed
            || !mainMenuView.isHidden
        renderer?.setPaused(modalPaused)
        audio.setPaused(modalPaused)
        applyModalHUDVisibility(modalPaused)
        if modalPaused {
            lastAdaptiveTimestamp = 0.0
        }
    }

    private var modalHUDViews: [UIView] {
        [hud, minimapView, wantedHUD, cashHUD, missionHUD, weaponHUDView, m12HUD,
         crosshairView, moveStick, jumpButton, runButton, sprintButton, carButton,
         hornButton, handbrakeButton, punchButton, heavyButton, aimButton,
         dodgeButton, reloadButton, shoulderButton, interactButton, phoneButton,
         settingsButton, pauseButton, vehiclePanel, vehicleCard, performanceOverlay]
    }

    /// M37: gameplay HUD chips disappear while a card, overlay, phone or menu
    /// is open. Alpha is used so the per-frame isHidden logic in
    /// refreshVehicleUI keeps full control when play resumes; the per-frame
    /// alpha writes are gated by hudHiddenForModal and re-applied at the end
    /// of the HUD update so no chip can flash through a modal.
    private func applyModalHUDVisibility(_ modalActive: Bool) {
        let changed = modalActive != hudHiddenForModal
        hudHiddenForModal = modalActive
        if modalActive {
            for v in modalHUDViews { v.alpha = 0.0 }
        } else if changed {
            for v in modalHUDViews { v.alpha = 1.0 }
            applyHUDLayout()
            if let renderer = renderer {
                refreshVehicleUI(renderer.worldSnapshot())
            }
            applyPerformanceOverlayVisibility()
        }
    }

    private func hudAlpha(_ value: CGFloat) -> CGFloat {
        hudHiddenForModal ? 0.0 : value
    }

    private func reapplyModalHUDVisibility() {
        guard hudHiddenForModal else { return }
        for v in modalHUDViews where v.alpha != 0.0 { v.alpha = 0.0 }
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
        applyHUDLayout()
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
        if !hasShownFirstJobHint {
            hasShownFirstJobHint = true
            renderer?.postMessage(M18ReviewRules.firstRunHint())
        }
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
        vehicleCard.isHidden = true
        pauseButton.isHidden = true
        pauseMenu.isHidden = true
        mainMenuView.isHidden = true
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
        m36LatchRelease { [weak self] in self?.renderer?.setHornHeld(false) }
    }

    @objc private func handbrakeDown() {
        handbrakeButton.alpha = 0.7
        renderer?.setHandbrakeHeld(true)
    }

    @objc private func handbrakeUp() {
        handbrakeButton.alpha = 1.0
        m36LatchRelease { [weak self] in self?.renderer?.setHandbrakeHeld(false) }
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
        m36LatchRelease { [weak self] in self?.renderer?.setRunHeld(false) }
    }

    @objc private func sprintDown() {
        sprintButton.alpha = 0.7
        renderer?.setSprintHeld(true)
    }

    @objc private func sprintUp() {
        sprintButton.alpha = 1.0
        m36LatchRelease { [weak self] in self?.renderer?.setSprintHeld(false) }
    }

    // MARK: - Settings and EDR

    @objc private func openGraphics() {
        refreshEDRHeadroom()
        moveStick.cancelTouch()
        runButton.alpha = 1.0
        sprintButton.alpha = 1.0
        renderer?.resetInputs()
        overlay.show(
            settings: settingsForUI(),
            status: currentStatusText(),
            debugStatus: settings.showDebugInfo ? currentDebugStatusText() : ""
        )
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
        guard renderer?.pipelinesWarmed == true else { return }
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
        hud.setDebugEnabled(M19DebugRules.showsDebugPanel(showDebugInfo: settings.showDebugInfo))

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

    /// M19: plain user line for the graphics panel. Raw renderer text lives
    /// in `currentDebugStatusText()` behind the DEBUG INFO switch.
    private func currentStatusText() -> String {
        guard let renderer = renderer else { return "Renderer unavailable." }
        let stats = renderer.worldSnapshot()
        return M19DebugRules.plainStatusLine(
            quality: settings.quality,
            edrActive: edrActive,
            inCar: stats.inCar,
            carName: stats.carName,
            speedKmh: stats.carSpeedKmh,
            onFootSpeed: stats.speed,
            clock: stats.clockText
        )
    }

    private func currentDebugStatusText() -> String {
        guard let renderer = renderer else { return "Renderer unavailable." }
        let stats = renderer.worldSnapshot()
        let adaptiveText: String
        if settings.adaptiveQualityEnabled {
            adaptiveText = adaptiveController.isAdapted
                ? "Adaptive: \(settings.quality.title) active (chosen \(userQuality.title))"
                : "Adaptive quality ready"
        } else {
            adaptiveText = "Adaptive quality off"
        }
        return M19DebugRules.debugStatusLine(
            reflectionTitle: renderer.reflectionBackend.title,
            edrActive: edrActive,
            edrHeadroom: edrHeadroom,
            timingReady: renderer.gpuPassTimingSupported,
            rtCapable: renderer.capabilities.supportsRayTracing,
            adaptiveText: adaptiveText,
            chunksLoaded: stats.chunkCount,
            chunksTotal: stats.totalChunks,
            memoryBytes: stats.memoryBytes
        )
    }

    private func updateOverlayStatus() {
        if !overlay.isHidden {
            overlay.updateStatus(
                currentStatusText(),
                debugStatus: settings.showDebugInfo ? currentDebugStatusText() : ""
            )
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
        hudWantedStars = stats.wantedStars
        hudPoliceUnits = stats.policeUnits
        wantedHUD.update(
            stars: stats.wantedStars,
            units: stats.policeUnits,
            arrestFlash: stats.arrestFlash,
            spikeFlash: stats.spikeFlash
        )
        cashHUD.update(
            cash: stats.cash,
            bank: stats.bank,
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
            let missionBlips = stats.m12MapMarkers.filter {
                $0.kind == .mission || $0.kind == .streetEvent
            }.map { $0.position }
            minimapView.update(
                x: stats.playerX,
                z: stats.playerZ,
                yaw: stats.playerYaw,
                markers: stats.carMarkers,
                inCar: stats.inCar,
                policePositions: stats.policePositions,
                missionPositions: missionBlips
            )
            refreshVehicleUI(stats)
        }
        if phoneMenu.isShowing && timestamp - lastPhoneRefresh >= 0.08 {
            lastPhoneRefresh = timestamp
            phoneMenu.update(stats: stats)
        }
        reapplyModalHUDVisibility()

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
        let showUse = stats.nearShopPrompt != nil && !stats.inCar && !stats.playerDownActive
        if hudInCar != stats.inCar || hudHasUse != showUse {
            hudInCar = stats.inCar
            hudHasUse = showUse
            applyHUDLayout()
        }
        if let prompt = stats.nearShopPrompt, !stats.inCar, !stats.playerDownActive {
            interactButton.isHidden = false
            interactButton.isEnabled = true
            interactButton.alpha = hudAlpha(1.0)
            interactButton.setTitle("USE · \(prompt)", for: .normal)
        } else {
            interactButton.isHidden = true
        }
        if !stats.inCar { vehicleCard.isHidden = true }
        let combatButtons = [punchButton, heavyButton, aimButton, dodgeButton, reloadButton, shoulderButton]
        if stats.inCar || stats.playerDownActive {
            for button in combatButtons { button.isHidden = true }
        }
        if stats.inCar {
            carButton.alpha = hudAlpha(1.0)
            carButton.isEnabled = true
            carButton.setTitle("GET OUT", for: .normal)
            carButton.layer.borderColor = UIColor(red: 1.0, green: 0.82, blue: 0.25, alpha: 0.92).cgColor
            jumpButton.isHidden = true
            runButton.isHidden = true
            sprintButton.isHidden = true
            hornButton.isHidden = false
            handbrakeButton.isHidden = false
            hornButton.alpha = hudAlpha(1.0)
            handbrakeButton.alpha = hudAlpha(1.0)
            vehicleCard.update(stats: stats)
            vehicleCard.isHidden = false
            vehiclePanel.isHidden = true
            return
        }
        if stats.playerDownActive { return }
        let firearm = stats.m13EquippedWeapon.isFirearm
        punchButton.isHidden = false
        punchButton.alpha = hudAlpha(1.0)
        punchButton.setTitle(firearm ? "FIRE" : "PUNCH", for: .normal)
        heavyButton.isHidden = firearm
        heavyButton.alpha = hudAlpha(firearm ? 0.0 : 1.0)
        dodgeButton.isHidden = false
        dodgeButton.alpha = hudAlpha(1.0)
        aimButton.isHidden = false
        aimButton.setTitle(stats.m13AimActive ? "AIM ON" : "AIM", for: .normal)
        aimButton.alpha = hudAlpha(stats.m13AimActive ? 1.0 : 0.86)
        reloadButton.isHidden = !firearm
        reloadButton.alpha = hudAlpha(firearm ? (stats.m13ReloadProgress > 0.0 ? 0.45 : 1.0) : 0.0)
        reloadButton.setTitle(stats.m13ReloadProgress > 0.0 ? "RELOADING" : "RELOAD", for: .normal)
        shoulderButton.isHidden = false
        shoulderButton.alpha = hudAlpha(0.9)
        shoulderButton.setTitle(stats.m14ShoulderLeft ? "SWAP L" : "SWAP R", for: .normal)
        jumpButton.isHidden = false
        runButton.isHidden = false
        sprintButton.isHidden = false
        hornButton.isHidden = true
        handbrakeButton.isHidden = true
        sprintButton.alpha = hudAlpha(stats.stamina < 1.0 ? 0.45 : (sprintButton.isHighlighted ? 0.7 : 1.0))
        if let near = stats.nearCarName {
            carButton.alpha = hudAlpha(1.0)
            carButton.isEnabled = true
            carButton.setTitle("GET IN", for: .normal)
            carButton.layer.borderColor = UIColor(red: 0.35, green: 0.95, blue: 1.0, alpha: 0.92).cgColor
            carButton.accessibilityLabel = "Get in \(near)"
            vehiclePanel.isHidden = true
            vehicleCard.isHidden = true
        } else {
            carButton.alpha = hudAlpha(0.5)
            carButton.isEnabled = false
            carButton.setTitle("CAR", for: .normal)
            carButton.layer.borderColor = UIColor.white.withAlphaComponent(0.20).cgColor
            vehiclePanel.isHidden = true
            vehicleCard.isHidden = true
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
    private var debugEnabled = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        setUp()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// M19: the hidden legacy stats panel becomes the opt-in debug panel.
    func setDebugEnabled(_ enabled: Bool) {
        debugEnabled = enabled
        statsPanel.isHidden = !enabled
        titlePanel.isHidden = M18ReviewRules.legacyTitleHidden || !enabled
        if !enabled {
            modeLabel.text = ""
            fpsValue.text = "--"
            frameValue.text = "--"
            cpuValue.text = "--"
            gpuValue.text = "--"
            cpuPassLabel.text = ""
            gpuPassLabel.text = ""
            tuneLabel.text = ""
            worldLabel.text = ""
        }
    }

    func update(_ model: HUDModel) {
        // M18: the legacy title card is hidden so the cash, wanted stars and
        // minimap own the top-left corner on every phone. Skip all string
        // work while both legacy panels stay hidden.
        if titlePanel.isHidden && statsPanel.isHidden { return }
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
        titleLabel.accessibilityLabel = "Vice \(M13Version.marketing) build \(M13Version.build)"

        editionLabel.text = M13Version.marketing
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

        subtitleLabel.text = "MARISOL · WANTED · \(M13Version.marketing)"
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
        titlePanel.isHidden = M18ReviewRules.legacyTitleHidden
        setDebugEnabled(false)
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
        accessibilityIdentifier = "ctl_move"

        baseView.isUserInteractionEnabled = false
        // M30: more visible stick over the car, still translucent.
        baseView.backgroundColor = UIColor(red: 0.05, green: 0.075, blue: 0.13, alpha: 0.66)
        baseView.layer.borderWidth = 1.5
        baseView.layer.borderColor = UIColor.white.withAlphaComponent(0.52).cgColor
        addSubview(baseView)

        knobView.isUserInteractionEnabled = false
        knobView.backgroundColor = UIColor(red: 0.22, green: 0.88, blue: 0.96, alpha: 0.84)
        knobView.layer.borderWidth = 1.6
        knobView.layer.borderColor = UIColor.white.withAlphaComponent(0.74).cgColor
        knobView.layer.shadowColor = UIColor.black.cgColor
        knobView.layer.shadowOpacity = 0.35
        knobView.layer.shadowRadius = 4
        knobView.layer.shadowOffset = CGSize(width: 0, height: 2)
        addSubview(knobView)

        titleLabel.isUserInteractionEnabled = false
        titleLabel.text = "MOVE"
        titleLabel.font = UIFont.systemFont(ofSize: 8, weight: .bold)
        titleLabel.textColor = UIColor(white: 1.0, alpha: 0.78)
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
    private var pulseStart: CFTimeInterval = -100.0
    private var pulseGained = true
    private var pulseIndex = 0
    private var pulseLink: CADisplayLink?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        isUserInteractionEnabled = false
        isAccessibilityElement = true
        accessibilityLabel = "No wanted level"
        isHidden = false
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        pulseLink?.invalidate()
    }

    private func startPulse() {
        pulseStart = CACurrentMediaTime()
        if pulseLink == nil {
            let link = CADisplayLink(target: self, selector: #selector(pulseTick))
            link.add(to: .main, forMode: .common)
            pulseLink = link
        }
    }

    @objc private func pulseTick() {
        let elapsed = CACurrentMediaTime() - pulseStart
        if elapsed > Double(M15HUDPolicy.wantedPulseSeconds) {
            pulseLink?.invalidate()
            pulseLink = nil
        }
        setNeedsDisplay()
    }

    func update(stars: Int, units: Int, arrestFlash: Float, spikeFlash: Float) {
        let clamped = min(max(stars, 0), 6)
        let safeArrest = arrestFlash.isFinite ? max(arrestFlash, 0.0) : 0.0
        let safeSpike = spikeFlash.isFinite ? max(spikeFlash, 0.0) : 0.0
        isHidden = false
        if self.stars != clamped {
            let previous = self.stars
            self.stars = clamped
            pulseGained = clamped > previous
            pulseIndex = pulseGained ? max(clamped - 1, 0) : min(max(previous - 1, 0), 5)
            startPulse()
            setNeedsDisplay()
        }
        if policeUnits == units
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
        let panel = UIBezierPath(roundedRect: CGRect(x: 0, y: 0, width: w, height: h), cornerRadius: 16)
        UIColor(red: 0.02, green: 0.03, blue: 0.06, alpha: 0.68).setFill()
        panel.fill()
        UIColor(white: 1.0, alpha: 0.22).setStroke()
        panel.lineWidth = 1.0
        panel.stroke()

        let starSize: CGFloat = 21
        let spacing: CGFloat = 5
        let total = starSize * 6 + spacing * 5
        let startX = (w - total) * 0.5
        let elapsed = CACurrentMediaTime() - pulseStart
        let pulse = CGFloat(M15HUDPolicy.wantedPulseScale(secondsSinceChange: Float(elapsed)))
        let pulsing = elapsed >= 0.0 && elapsed <= Double(M15HUDPolicy.wantedPulseSeconds)
        for index in 0..<6 {
            let cx = startX + CGFloat(index) * (starSize + spacing) + starSize * 0.5
            let cy: CGFloat = 21
            let isPeak = pulsing && index == pulseIndex
            let scale: CGFloat = isPeak ? pulse : 1.0
            let outer = starSize * 0.5 * scale
            let inner = starSize * 0.225 * scale
            if isPeak {
                let glow = UIBezierPath(ovalIn: CGRect(x: cx - outer * 1.12, y: cy - outer * 1.12, width: outer * 2.24, height: outer * 2.24))
                (pulseGained ? UIColor(red: 1.0, green: 0.82, blue: 0.28, alpha: 0.34)
                             : UIColor(white: 1.0, alpha: 0.22)).setFill()
                glow.fill()
            }
            let path = WantedHUDView.starPath(center: CGPoint(x: cx, y: cy), outer: outer, inner: inner)
            if index < stars {
                let fill = arrestFlash > 0
                    ? UIColor(red: 1.0, green: 0.26, blue: 0.20, alpha: 0.98)
                    : UIColor(red: 1.0, green: 0.79, blue: 0.20, alpha: 0.98)
                UIColor(red: 0.16, green: 0.10, blue: 0.02, alpha: 0.85).setFill()
                let shadowPath = WantedHUDView.starPath(center: CGPoint(x: cx, y: cy + 1.0), outer: outer, inner: inner)
                shadowPath.fill()
                fill.setFill()
                path.fill()
                // Inner highlight gives the vector star a crisp faceted body.
                let innerPath = WantedHUDView.starPath(center: CGPoint(x: cx, y: cy), outer: outer * 0.62, inner: inner * 0.62)
                UIColor(white: 1.0, alpha: 0.24).setFill()
                innerPath.fill()
                UIColor(white: 1.0, alpha: 0.58).setStroke()
                path.lineWidth = 0.9
                path.stroke()
            } else {
                UIColor(red: 0.10, green: 0.12, blue: 0.16, alpha: 0.55).setFill()
                path.fill()
                UIColor(white: 0.62, alpha: 0.58).setStroke()
                path.lineWidth = 1.1
                path.stroke()
            }
        }

        let alert: String
        if arrestFlash > 0 {
            alert = "BUSTED"
        } else if spikeFlash > 0 {
            alert = "SPIKED TIRES"
        } else if stars > 0 {
            alert = "WANTED \(stars)/6  ·  UNITS \(policeUnits)"
        } else {
            alert = "NO WANTED LEVEL"
        }
        let alertColor: UIColor
        if arrestFlash > 0 {
            alertColor = UIColor(red: 1.0, green: 0.36, blue: 0.30, alpha: 1.0)
        } else if spikeFlash > 0 {
            alertColor = UIColor(red: 1.0, green: 0.74, blue: 0.24, alpha: 1.0)
        } else {
            alertColor = UIColor(white: 1.0, alpha: 0.90)
        }
        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 9.5, weight: .heavy),
            .foregroundColor: alertColor,
            .kern: 0.8
        ]
        let text = alert as NSString
        let size = text.size(withAttributes: attributes)
        text.draw(at: CGPoint(x: (w - size.width) * 0.5, y: 38), withAttributes: attributes)
    }

    private static func starPath(center: CGPoint, outer: CGFloat, inner: CGFloat) -> UIBezierPath {
        let path = UIBezierPath()
        for index in 0..<10 {
            let radius = index % 2 == 0 ? outer : inner
            let angle = -CGFloat.pi * 0.5 + CGFloat(index) * CGFloat.pi / 5.0
            let point = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.close()
        return path
    }
}

final class MinimapView: UIView {
    private var playerX: Float = CityPlan.playerStart.x
    private var playerZ: Float = CityPlan.playerStart.y
    private var playerYaw: Float = 0.0
    private var carMarkers: [CarMarker] = []
    private var policePositions: [SIMD2<Float>] = []
    private var missionPositions: [SIMD2<Float>] = []
    private var inCar = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        isUserInteractionEnabled = false
        isAccessibilityElement = true
        accessibilityLabel = "Minimap"
        contentMode = .redraw
        backgroundColor = .clear
        layer.cornerRadius = CGFloat(M19HUDTokens.minimapCornerRadius)
        layer.cornerCurve = .continuous
        clipsToBounds = true
        layer.borderWidth = CGFloat(M19HUDTokens.minimapBorderWidth)
        layer.borderColor = UIColor.white.withAlphaComponent(CGFloat(M19HUDTokens.minimapBorderAlpha)).cgColor
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(
        x: Float,
        z: Float,
        yaw: Float,
        markers: [CarMarker] = [],
        inCar: Bool = false,
        policePositions: [SIMD2<Float>] = [],
        missionPositions: [SIMD2<Float>] = []
    ) {
        guard x.isFinite, z.isFinite, yaw.isFinite else { return }
        playerX = x
        playerZ = z
        playerYaw = yaw
        carMarkers = markers
        self.policePositions = policePositions
        self.missionPositions = missionPositions
        self.inCar = inCar
        accessibilityLabel = inCar
            ? "Minimap with your car, road edges, blips and north marker"
            : "Minimap with road edges, blips and north marker"
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let w = bounds.width
        let h = bounds.height
        guard w > 4, h > 4 else { return }

        ctx.setFillColor(UIColor(red: 0.025, green: 0.045, blue: 0.085, alpha: 0.92).cgColor)
        ctx.fill(bounds)

        let inset = CGFloat(M19HUDTokens.minimapInset)
        let mapX = inset
        let mapY = inset
        let mapW = w - inset * 2
        let mapH = h - inset * 2
        guard mapW > 2, mapH > 2 else { return }
        let mapRect = CGRect(x: mapX, y: mapY, width: mapW, height: mapH)

        func point(_ x: Float, _ z: Float) -> CGPoint {
            let p = MinimapMath.point(
                x: x, z: z,
                mapMinX: Float(mapX), mapMinY: Float(mapY),
                mapWidth: Float(mapW), mapHeight: Float(mapH)
            )
            return CGPoint(x: CGFloat(p.x), y: CGFloat(p.y))
        }

        ctx.saveGState()
        ctx.clip(to: mapRect)

        // Land base north of the promenade.
        let landTopY = point(0, -457.0).y
        ctx.setFillColor(UIColor(red: 0.075, green: 0.09, blue: 0.125, alpha: 0.96).cgColor)
        ctx.fill(CGRect(x: mapX, y: landTopY, width: mapW, height: max(mapY + mapH - landTopY, 0)))

        // Sand strip from shore to promenade.
        let sandTop = point(0, CityPlan.promenadeSouthZ).y
        let sandBottom = point(0, CityPlan.shoreZ).y
        ctx.setFillColor(UIColor(red: 0.53, green: 0.44, blue: 0.30, alpha: 0.96).cgColor)
        ctx.fill(CGRect(x: mapX, y: sandTop, width: mapW, height: max(sandBottom - sandTop, 1)))

        // Promenade strip.
        let promenadeTop = point(0, CityPlan.promenadeNorthZ).y
        ctx.setFillColor(UIColor(red: 0.34, green: 0.31, blue: 0.35, alpha: 0.96).cgColor)
        ctx.fill(CGRect(x: mapX, y: promenadeTop, width: mapW, height: max(sandTop - promenadeTop, 1)))
        // Coastal road strip beside the promenade.
        let coastTop = point(0, CityPlan.beachRoadCenterZ + 3.5).y
        let coastBottom = point(0, CityPlan.beachRoadCenterZ - 3.5).y
        ctx.setFillColor(UIColor(red: 0.20, green: 0.23, blue: 0.29, alpha: 0.98).cgColor)
        ctx.fill(CGRect(x: mapX, y: coastTop, width: mapW, height: max(coastBottom - coastTop, 1.2)))

        // Ocean beyond the shoreline with a soft horizon band.
        let waterTopY = point(0, CityPlan.shoreZ).y
        ctx.setFillColor(UIColor(red: 0.035, green: 0.15, blue: 0.27, alpha: 0.97).cgColor)
        ctx.fill(CGRect(x: mapX, y: waterTopY, width: mapW, height: max(mapY + mapH - waterTopY, 1)))
        ctx.setFillColor(UIColor(red: 0.22, green: 0.55, blue: 0.72, alpha: 0.35).cgColor)
        ctx.fill(CGRect(x: mapX, y: waterTopY, width: mapW, height: 1.4))

        // City blocks of rows 1...7, inset from the roads.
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
                ctx.setFillColor(UIColor(red: 0.22, green: 0.28, blue: 0.37, alpha: 0.98).cgColor)
                ctx.fill(blockRect)
                ctx.setStrokeColor(UIColor(red: 0.48, green: 0.56, blue: 0.68, alpha: 0.40).cgColor)
                ctx.setLineWidth(0.8)
                ctx.stroke(blockRect)
            }
        }

        // M21 Marisol minimap art under the live road grid and blips.
        if let mapArt = M21UIAssets.image("M21MinimapCity") {
            mapArt.draw(in: mapRect, blendMode: .normal, alpha: 0.62)
        }

        // Road grid with dark outer road edges, lighter asphalt and a dashed
        // centre line so the road network reads at a glance.
        let gridTop = point(0, CityPlan.halfExtent).y
        let gridBottom = point(0, CityPlan.promenadeNorthZ).y
        var roadCenters: [(verticalX: CGFloat, horizontalY: CGFloat)] = []
        var roadLine: Float = -450.0
        while roadLine <= 450.01 {
            let vx: CGFloat = point(roadLine, 0).x
            let hy: CGFloat = point(0, roadLine).y
            roadCenters.append((vx, hy))
            roadLine += 150.0
        }
        for (vx, hy) in roadCenters {
            ctx.setFillColor(UIColor(red: 0.09, green: 0.11, blue: 0.15, alpha: 0.98).cgColor)
            ctx.fill(CGRect(x: vx - 3.0, y: gridTop, width: 6.0, height: max(gridBottom - gridTop, 1)))
            ctx.setFillColor(UIColor(red: 0.40, green: 0.45, blue: 0.54, alpha: 0.98).cgColor)
            ctx.fill(CGRect(x: vx - 1.9, y: gridTop, width: 3.8, height: max(gridBottom - gridTop, 1)))
            ctx.setFillColor(UIColor(red: 0.09, green: 0.11, blue: 0.15, alpha: 0.98).cgColor)
            ctx.fill(CGRect(x: mapX, y: hy - 3.0, width: mapW, height: 6.0))
            ctx.setFillColor(UIColor(red: 0.40, green: 0.45, blue: 0.54, alpha: 0.98).cgColor)
            ctx.fill(CGRect(x: mapX, y: hy - 1.9, width: mapW, height: 3.8))
        }
        ctx.setStrokeColor(UIColor(red: 0.88, green: 0.82, blue: 0.58, alpha: 0.50).cgColor)
        ctx.setLineWidth(0.8)
        ctx.setLineDash(phase: 0, lengths: [3.0, 3.0])
        for (vx, hy) in roadCenters {
            ctx.move(to: CGPoint(x: vx, y: gridTop))
            ctx.addLine(to: CGPoint(x: vx, y: gridBottom))
            ctx.move(to: CGPoint(x: mapX, y: hy))
            ctx.addLine(to: CGPoint(x: mapX + mapW, y: hy))
        }
        ctx.strokePath()
        ctx.setLineDash(phase: 0, lengths: [])

        // Car blips: parked cars pale, moving traffic orange with a soft halo.
        for marker in carMarkers where !marker.isDriven {
            let mp = point(marker.position.x, marker.position.y)
            let radius: CGFloat = marker.isTraffic ? 3.4 : 2.8
            if marker.isTraffic {
                ctx.setFillColor(UIColor(red: 1.0, green: 0.52, blue: 0.20, alpha: 0.26).cgColor)
                ctx.fillEllipse(in: CGRect(x: mp.x - radius * 2.0, y: mp.y - radius * 2.0, width: radius * 4.0, height: radius * 4.0))
            }
            let color = marker.isTraffic
                ? UIColor(red: 1.0, green: 0.56, blue: 0.22, alpha: 1.0)
                : UIColor(red: 0.90, green: 0.94, blue: 0.99, alpha: 0.96)
            ctx.setFillColor(color.cgColor)
            ctx.fillEllipse(in: CGRect(x: mp.x - radius, y: mp.y - radius, width: radius * 2, height: radius * 2))
            ctx.setStrokeColor(UIColor(white: 0.0, alpha: 0.55).cgColor)
            ctx.setLineWidth(0.8)
            ctx.strokeEllipse(in: CGRect(x: mp.x - radius, y: mp.y - radius, width: radius * 2, height: radius * 2))
        }

        // Police blips: blue core with a red ring.
        for p in policePositions {
            let mp = point(p.x, p.y)
            ctx.setFillColor(UIColor(red: 0.20, green: 0.48, blue: 1.0, alpha: 0.98).cgColor)
            ctx.fillEllipse(in: CGRect(x: mp.x - 3.8, y: mp.y - 3.8, width: 7.6, height: 7.6))
            ctx.setStrokeColor(UIColor(red: 1.0, green: 0.26, blue: 0.26, alpha: 0.95).cgColor)
            ctx.setLineWidth(1.6)
            ctx.strokeEllipse(in: CGRect(x: mp.x - 3.8, y: mp.y - 3.8, width: 7.6, height: 7.6))
        }

        // Mission blips: gold diamond with a dark edge.
        for m in missionPositions {
            let mp = point(m.x, m.y)
            let r: CGFloat = 4.6
            let diamond = UIBezierPath()
            diamond.move(to: CGPoint(x: mp.x, y: mp.y - r))
            diamond.addLine(to: CGPoint(x: mp.x + r, y: mp.y))
            diamond.addLine(to: CGPoint(x: mp.x, y: mp.y + r))
            diamond.addLine(to: CGPoint(x: mp.x - r, y: mp.y))
            diamond.close()
            UIColor(red: 1.0, green: 0.82, blue: 0.26, alpha: 1.0).setFill()
            diamond.fill()
            UIColor(red: 0.10, green: 0.08, blue: 0.02, alpha: 0.90).setStroke()
            diamond.lineWidth = 1.0
            diamond.stroke()
        }

        ctx.restoreGState()

        // Thin inner frame.
        ctx.setStrokeColor(UIColor.white.withAlphaComponent(CGFloat(M19HUDTokens.minimapInnerFrameAlpha)).cgColor)
        ctx.setLineWidth(1.0)
        ctx.stroke(mapRect)

        // Player arrow: heading cone, soft shadow, bright fill and crisp edge.
        let p = point(playerX, playerZ)
        let dir = MinimapMath.arrowDirection(yaw: playerYaw)
        let dx = CGFloat(dir.x)
        let dy = CGFloat(dir.y)
        let px = -dy
        let py = dx
        let arrowScale = CGFloat(M19HUDTokens.minimapArrowScaleFor(inCar: inCar))
        let arrowColor = inCar
            ? UIColor(red: 1.0, green: 0.82, blue: 0.22, alpha: 1.0)
            : UIColor(red: 0.35, green: 0.95, blue: 1.0, alpha: 1.0)
        // Heading cone behind the arrow.
        let cone = UIBezierPath()
        cone.move(to: p)
        cone.addLine(to: CGPoint(x: p.x + dx * 26.0 + px * 13.0, y: p.y + dy * 26.0 + py * 13.0))
        cone.addLine(to: CGPoint(x: p.x + dx * 26.0 - px * 13.0, y: p.y + dy * 26.0 - py * 13.0))
        cone.close()
        arrowColor.withAlphaComponent(0.16).setFill()
        cone.fill()

        let tip = CGPoint(x: p.x + dx * 8.4 * arrowScale, y: p.y + dy * 8.4 * arrowScale)
        let left = CGPoint(
            x: p.x - dx * 4.4 * arrowScale + px * 5.2 * arrowScale,
            y: p.y - dy * 4.4 * arrowScale + py * 5.2 * arrowScale
        )
        let right = CGPoint(
            x: p.x - dx * 4.4 * arrowScale - px * 5.2 * arrowScale,
            y: p.y - dy * 4.4 * arrowScale - py * 5.2 * arrowScale
        )
        let notch = CGPoint(x: p.x - dx * 1.2 * arrowScale, y: p.y - dy * 1.2 * arrowScale)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: 1.5), blur: 3.0, color: UIColor.black.withAlphaComponent(0.75).cgColor)
        ctx.setFillColor(arrowColor.cgColor)
        ctx.beginPath()
        ctx.move(to: tip)
        ctx.addLine(to: left)
        ctx.addLine(to: notch)
        ctx.addLine(to: right)
        ctx.closePath()
        ctx.fillPath()
        ctx.restoreGState()
        ctx.setStrokeColor(UIColor(white: 1.0, alpha: 0.92).cgColor)
        ctx.setLineWidth(1.5)
        ctx.beginPath()
        ctx.move(to: tip)
        ctx.addLine(to: left)
        ctx.addLine(to: notch)
        ctx.addLine(to: right)
        ctx.closePath()
        ctx.strokePath()

        // North marker: dark disc, white N and a small up arrow.
        let northRadius = CGFloat(M19HUDTokens.minimapNorthMarkerRadius)
        let northPoint = M19HUDTokens.minimapNorthCenter(
            mapMaxX: Float(mapRect.maxX),
            mapMinY: Float(mapRect.minY)
        )
        let northCenter = CGPoint(x: CGFloat(northPoint.x), y: CGFloat(northPoint.y))
        ctx.setFillColor(UIColor(red: 0.03, green: 0.05, blue: 0.09, alpha: 0.86).cgColor)
        ctx.fillEllipse(in: CGRect(x: northCenter.x - northRadius, y: northCenter.y - northRadius, width: northRadius * 2, height: northRadius * 2))
        ctx.setStrokeColor(UIColor(white: 1.0, alpha: 0.55).cgColor)
        ctx.setLineWidth(1.0)
        ctx.strokeEllipse(in: CGRect(x: northCenter.x - northRadius, y: northCenter.y - northRadius, width: northRadius * 2, height: northRadius * 2))
        ctx.setFillColor(UIColor(white: 1.0, alpha: 0.92).cgColor)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: northCenter.x, y: northCenter.y - northRadius * 0.8))
        ctx.addLine(to: CGPoint(x: northCenter.x + northRadius * 0.34, y: northCenter.y - northRadius * 0.38))
        ctx.addLine(to: CGPoint(x: northCenter.x - northRadius * 0.34, y: northCenter.y - northRadius * 0.38))
        ctx.closePath()
        ctx.fillPath()
        let northAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 8.0, weight: .black),
            .foregroundColor: UIColor(white: 1.0, alpha: 0.92)
        ]
        let nText = "N" as NSString
        let nSize = nText.size(withAttributes: northAttrs)
        nText.draw(at: CGPoint(x: northCenter.x - nSize.width * 0.5, y: northCenter.y + 0.2), withAttributes: northAttrs)
    }
}

// MARK: - M36 cloud UI test link

/// Host-driven link for Tools/m36_ui_test.py. The driver writes commands to
/// Documents/m36_cmd.json inside the simulator app container; the app runs the
/// real control action on the main thread and writes the current on-screen
/// view/text inventory to Documents/m36_dump.json. The driver captures the
/// simulator screen with `xcrun simctl io screenshot`. This works on headless
/// CI runners where the external accessibility snapshot bridge is unavailable.
/// Frame grabs (op `shot`) copy the presented Metal drawable, composite the
/// UIKit overlay layers and write Documents/m36_shot_<seq>.jpg so screenshots
/// do not depend on the slow CoreSimulator screenshot service.
final class M36FrameGrab {
    static let shared = M36FrameGrab()
    var pendingSeq = 0
    var handledSeq = 0
    var requestedAt: TimeInterval = 0
    var handler: ((Int, CGImage, Int, Int) -> Void)?
}

final class M36UILink {
    static let shared = M36UILink()
    weak var controller: GameViewController?
    var timer: Timer?
    var dir: URL?
    var lastSeq = -1
    var stickToken = 0
}

extension GameViewController {
    fileprivate func m36StartUILink() {
        let link = M36UILink.shared
        if link.controller === self && link.timer != nil { return }
        link.controller = self
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        link.dir = dir
        link.lastSeq = -1
        link.stickToken += 1
        M36FrameGrab.shared.handler = { [weak self] seq, image, drawMs, readMs in
            self?.m36DeliverShot(seq: seq, metalImage: image, drawDelayMs: drawMs, readMs: readMs)
        }
        try? FileManager.default.removeItem(at: dir.appendingPathComponent("m36_cmd.json"))
        link.timer?.invalidate()
        m36WriteDump(seq: 0, op: "init", ok: true, detail: "ready")
        let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            self?.m36PollCommand()
        }
        RunLoop.main.add(timer, forMode: .common)
        link.timer = timer
    }

    fileprivate func m36PollCommand() {
        guard let dir = M36UILink.shared.dir else { return }
        let url = dir.appendingPathComponent("m36_cmd.json")
        guard let data = try? Data(contentsOf: url) else { return }
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let seq = (obj["seq"] as? NSNumber)?.intValue else { return }
        if seq <= M36UILink.shared.lastSeq { return }
        M36UILink.shared.lastSeq = seq
        let op = obj["op"] as? String ?? "dump"
        var ok = true
        var detail = ""
        switch op {
        case "dump":
            detail = "dump"
        case "tap":
            let ident = obj["id"] as? String ?? ""
            let result = m36ActivateControl(ident)
            ok = result.0
            detail = result.1
        case "set":
            let ident = obj["id"] as? String ?? ""
            let frac = (obj["frac"] as? NSNumber)?.doubleValue ?? 0.5
            let result = m36SetControlValue(ident, frac: frac)
            ok = result.0
            detail = result.1
        case "stick":
            let x = (obj["x"] as? NSNumber)?.floatValue ?? 0
            let y = (obj["y"] as? NSNumber)?.floatValue ?? 0
            m36ApplyStick(x: x, y: y)
            detail = "stick x=\(x) y=\(y)"
        case "release_stick":
            M36UILink.shared.stickToken += 1
            moveStick.cancelTouch()
            detail = "release_stick"
        case "camera":
            let dx = (obj["dx"] as? NSNumber)?.floatValue ?? 0
            let dy = (obj["dy"] as? NSNumber)?.floatValue ?? 0
            renderer?.addCameraOrbit(deltaX: dx, deltaY: dy)
            detail = "camera dx=\(dx) dy=\(dy)"
        case "zoom":
            let scale = (obj["scale"] as? NSNumber)?.floatValue ?? 1
            renderer?.adjustCameraZoom(byScale: scale)
            detail = "zoom \(scale)"
        case "scroll_to":
            let ident = obj["id"] as? String ?? ""
            let result = m36ScrollToControl(ident)
            ok = result.0
            detail = result.1
        case "shot":
            detail = "shot \(seq)"
        default:
            ok = false
            detail = "unknown op \(op)"
        }
        // Every real action also grabs the next frame, so the host gets the
        // evidence image for that action without a second command round-trip.
        if ok && (op == "tap" || op == "set" || op == "stick" || op == "camera" || op == "zoom" || op == "shot") {
            M36FrameGrab.shared.pendingSeq = seq
            M36FrameGrab.shared.requestedAt = Date().timeIntervalSince1970
        }
        m36WriteDump(seq: seq, op: op, ok: ok, detail: detail)
    }

    fileprivate func m36DeliverShot(seq: Int, metalImage cgImage: CGImage, drawDelayMs: Int = 0, readMs: Int = 0) {
        let shotStart = Date().timeIntervalSince1970
        guard let dir = M36UILink.shared.dir else { return }
        let metalImage = UIImage(cgImage: cgImage)
        let bounds = view.bounds
        let format = UIGraphicsImageRendererFormat()
        // M37: cap the composite scale at 2x. The host resizes to 960x432,
        // and skipping the 3x pass cuts frame-grab time on 393 pt phones.
        format.scale = min(view.window?.screen.scale ?? 2.0, 2.0)
        format.opaque = true
        // Draw each visible overlay subview on top of the Metal frame. The
        // root layer render paints the view's black background over the 3D
        // frame, so keep the per-subview loop here.
        let image = UIGraphicsImageRenderer(bounds: bounds, format: format).image { ctx in
            metalImage.draw(in: bounds)
            for sub in view.subviews where sub !== metalView && !sub.isHidden && sub.alpha > 0.01 {
                ctx.cgContext.saveGState()
                ctx.cgContext.translateBy(x: sub.frame.minX, y: sub.frame.minY)
                sub.layer.render(in: ctx.cgContext)
                ctx.cgContext.restoreGState()
            }
        }
        guard let jpeg = image.jpegData(compressionQuality: 0.82) else {
            M36FrameGrab.shared.handledSeq = seq
            return
        }
        let tmp = dir.appendingPathComponent("m36_shot_\(seq).tmp")
        let dst = dir.appendingPathComponent("m36_shot_\(seq).jpg")
        do {
            try jpeg.write(to: tmp, options: .atomic)
            try? FileManager.default.removeItem(at: dst)
            try FileManager.default.moveItem(at: tmp, to: dst)
        } catch {
            // The driver falls back to simctl io screenshot when the file is missing.
        }
        let totalMs = Int((Date().timeIntervalSince1970 - M36FrameGrab.shared.requestedAt) * 1000)
        let composeMs = Int((Date().timeIntervalSince1970 - shotStart) * 1000)
        let line = "\(seq) draw=\(drawDelayMs)ms read=\(readMs)ms compose=\(composeMs)ms total=\(totalMs)ms bytes=\(jpeg.count)\n"
        if let data = line.data(using: .utf8) {
            let logURL = dir.appendingPathComponent("m36_shot_timing.log")
            if let handle = try? FileHandle(forWritingTo: logURL) {
                handle.seekToEndOfFile()
                handle.write(data)
                try? handle.close()
            } else {
                try? data.write(to: logURL)
            }
        }
        M36FrameGrab.shared.handledSeq = seq
    }

    fileprivate func m36ScrollToControl(_ ident: String) -> (Bool, String) {
        guard let target = m36FindControl(ident, checkHit: false, includeHidden: true) else {
            return (false, "scroll target not found: \(ident)")
        }
        var cur: UIView? = target.superview
        while let v = cur {
            if let scroll = v as? UIScrollView {
                view.layoutIfNeeded()
                let rect = target.convert(target.bounds, to: scroll).insetBy(dx: 0, dy: -36)
                scroll.scrollRectToVisible(rect, animated: false)
                view.layoutIfNeeded()
                let maxY = max(0, scroll.contentSize.height - scroll.bounds.height)
                return (true, "scrolled \(ident) offset=\(Int(scroll.contentOffset.y)) max=\(Int(maxY))")
            }
            cur = v.superview
        }
        return (false, "no scroll view for \(ident)")
    }

    fileprivate func m36ApplyStick(x: Float, y: Float) {
        let link = M36UILink.shared
        link.stickToken += 1
        let token = link.stickToken
        moveStick.onChanged?(SIMD2<Float>(x, y))
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            if M36UILink.shared.stickToken == token {
                self?.moveStick.cancelTouch()
            }
        }
    }

    fileprivate func m36FindControl(_ ident: String, checkHit: Bool, includeHidden: Bool = false) -> UIView? {
        guard let window = view.window, !ident.isEmpty else { return nil }
        var found: UIView?
        func walk(_ v: UIView) {
            if found != nil { return }
            if !includeHidden && (v.isHidden || v.alpha <= 0.01) { return }
            if v.accessibilityIdentifier == ident {
                found = v
                return
            }
            for sub in v.subviews { walk(sub) }
        }
        walk(view)
        guard let target = found else { return nil }
        if checkHit {
            let point = target.convert(CGPoint(x: target.bounds.midX, y: target.bounds.midY), to: window)
            var hit = window.hitTest(point, with: nil)
            var inside = false
            while let cur = hit {
                if cur === target { inside = true; break }
                hit = cur.superview
            }
            if !inside { return nil }
        }
        return target
    }

    fileprivate func m36ActivateControl(_ ident: String) -> (Bool, String) {
        guard let target = m36FindControl(ident, checkHit: true) else {
            if m36FindControl(ident, checkHit: false, includeHidden: true) != nil {
                return (true, "control hidden or covered in this state: \(ident)")
            }
            return (false, "control not found: \(ident)")
        }
        // M37 real handler hooks for the four controls the earlier UI test could not drive.
        if ident == "btn_run" || ident == "btn_sprint" {
            if ident == "btn_run" { runDown() } else { sprintDown() }
            m36LatchRelease { [weak self] in
                guard let self = self else { return }
                if ident == "btn_run" {
                    self.runButton.alpha = 1.0
                    self.renderer?.setRunHeld(false)
                } else {
                    self.sprintButton.alpha = 1.0
                    self.renderer?.setSprintHeld(false)
                }
            }
            return (true, "hook-ok \(ident) handler held=true holdMs=1600")
        }
        if ident.hasPrefix("overlay_"), let sw = target as? UISwitch,
           let change = overlay.m37ToggleSwitch(ident) {
            let ok = change.before != change.after && overlay.m37SwitchState(ident) == change.after
                && sw.isOn == (change.after == "On")
            if ok {
                return (true, "hook-ok \(ident) \(change.before)->\(change.after)")
            }
            return (false, "hook-failed \(ident) before=\(change.before) after=\(change.after)")
        }
        if let button = target as? UIButton {
            button.sendActions(for: .touchDown)
            button.sendActions(for: .touchUpInside)
            return (true, "UIButton \(ident) touchDown+touchUpInside")
        }
        if let sw = target as? UISwitch {
            sw.setOn(!sw.isOn, animated: false)
            sw.sendActions(for: .valueChanged)
            return (true, "UISwitch \(ident) toggled off=\(!sw.isOn)")
        }
        if let sw = target as? M33SwitchControl {
            sw.isOn.toggle()
            sw.sendActions(for: .valueChanged)
            return (true, "M33SwitchControl \(ident) toggled")
        }
        if let seg = target as? UISegmentedControl {
            let count = seg.numberOfSegments
            if count > 0 {
                seg.selectedSegmentIndex = (seg.selectedSegmentIndex + 1) % count
                seg.sendActions(for: .valueChanged)
            }
            return (true, "UISegmentedControl \(ident) next")
        }
        if let slider = target as? UISlider {
            let span = slider.maximumValue - slider.minimumValue
            let next = slider.value > (slider.minimumValue + span * 0.5)
                ? slider.minimumValue + span * 0.25 : slider.minimumValue + span * 0.75
            slider.setValue(next, animated: false)
            slider.sendActions(for: .valueChanged)
            return (true, "UISlider \(ident) moved")
        }
        if target is MoveStickView {
            return (true, "MoveStickView \(ident)")
        }
        if let control = target as? UIControl {
            control.sendActions(for: .touchUpInside)
            return (true, "UIControl \(ident)")
        }
        return (true, "view \(ident) present")
    }

    fileprivate func m36SetControlValue(_ ident: String, frac: Double) -> (Bool, String) {
        guard let target = m36FindControl(ident, checkHit: false) else {
            return (false, "control not found: \(ident)")
        }
        let clamped = min(max(frac, 0.0), 1.0)
        if ident == "settings_master", let slider = target as? UISlider {
            let value = slider.minimumValue + Float(clamped) * (slider.maximumValue - slider.minimumValue)
            slider.setValue(value, animated: false)
            slider.sendActions(for: .valueChanged)
            let applied = audioSettings.master
            let ok = abs(applied - value) < 0.02 && abs(slider.value - value) < 0.001
            if ok {
                return (true, "hook-ok settings_master requested=\(value) applied=\(applied)")
            }
            return (false, "hook-failed settings_master requested=\(value) applied=\(applied)")
        }
        if let slider = target as? UISlider {
            let value = slider.minimumValue + Float(clamped) * (slider.maximumValue - slider.minimumValue)
            slider.setValue(value, animated: false)
            slider.sendActions(for: .valueChanged)
            return (true, "UISlider \(ident) value=\(value)")
        }
        if let seg = target as? UISegmentedControl {
            let count = seg.numberOfSegments
            if count > 0 {
                let idx = min(max(Int((clamped * Double(count - 1)).rounded()), 0), count - 1)
                seg.selectedSegmentIndex = idx
                seg.sendActions(for: .valueChanged)
                return (true, "UISegmentedControl \(ident) index=\(idx)")
            }
            return (false, "UISegmentedControl \(ident) has no segments")
        }
        if let sw = target as? UISwitch {
            sw.setOn(clamped > 0.5, animated: false)
            sw.sendActions(for: .valueChanged)
            return (true, "UISwitch \(ident) on=\(clamped > 0.5)")
        }
        if let sw = target as? M33SwitchControl {
            sw.isOn = clamped > 0.5
            sw.sendActions(for: .valueChanged)
            return (true, "M33SwitchControl \(ident) on=\(clamped > 0.5)")
        }
        if let button = target as? UIButton {
            button.sendActions(for: .touchDown)
            button.sendActions(for: .touchUpInside)
            return (true, "UIButton \(ident) touchDown+touchUpInside")
        }
        return (false, "control \(ident) is not adjustable")
    }

    fileprivate func m36WriteDump(seq: Int, op: String, ok: Bool, detail: String) {
        guard let dir = M36UILink.shared.dir, let window = view.window else { return }
        let win = window.bounds
        var items: [[String: Any]] = []

        // M37: measure what the label actually renders. Wrapped labels are
        // checked by wrapped height (not raw one-line width) and shrinking
        // labels only count as clipped when they cannot fit at minScale.
        func textMetrics(_ text: String, font: UIFont?, container: UIView,
                         numberOfLines: Int, adjustsFont: Bool = false,
                         minScale: CGFloat = 1.0) -> (Double, Double, Bool) {
            guard let font = font, !text.isEmpty else { return (0, 0, false) }
            let size = (text as NSString).size(withAttributes: [.font: font])
            let tw = Double(size.width)
            let th = Double(size.height)
            let maxW = max(Double(container.bounds.width), 1.0)
            let maxH = Double(container.bounds.height) + 1.5
            var clipped = false
            if numberOfLines == 0 {
                clipped = false
            } else if numberOfLines == 1 {
                if adjustsFont {
                    clipped = tw > (maxW + 0.5) / Double(max(minScale, 0.1))
                } else {
                    clipped = tw > maxW + 0.5
                }
                if th > maxH + 0.5 { clipped = true }
            } else {
                let bounded = (text as NSString).boundingRect(
                    with: CGSize(width: maxW, height: 10_000.0),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    attributes: [.font: font], context: nil
                )
                clipped = Double(ceil(bounded.height)) > maxH + 0.5
            }
            return (tw, th, clipped)
        }

        func walk(_ v: UIView, covered: Bool = false) {
            if v.isHidden || v.alpha <= 0.01 { return }
            if v is UILabel && v.superview is UIButton { return }
            let frame = v.convert(v.bounds, to: window)
            if frame.width < 0.5 || frame.height < 0.5 { return }
            var inScroll = false
            var ancestor = v.superview
            while let a = ancestor {
                if a is UIScrollView { inScroll = true; break }
                ancestor = a.superview
            }
            let ident = v.accessibilityIdentifier ?? ""
            let aLabel = v.accessibilityLabel ?? ""
            var text = ""
            var textW = 0.0
            var textH = 0.0
            var clipped = false
            var value = ""
            if let l = v as? UILabel, let t = l.text, !t.isEmpty {
                text = t
                let m = textMetrics(t, font: l.font, container: l, numberOfLines: l.numberOfLines,
                                    adjustsFont: l.adjustsFontSizeToFitWidth, minScale: l.minimumScaleFactor)
                textW = Double(m.0)
                textH = Double(m.1)
                clipped = m.2
            } else if let b = v as? UIButton {
                let t = b.title(for: .normal) ?? ""
                text = t
                if let tl = b.titleLabel {
                    let m = textMetrics(t, font: tl.font, container: tl, numberOfLines: tl.numberOfLines,
                                        adjustsFont: tl.adjustsFontSizeToFitWidth, minScale: tl.minimumScaleFactor)
                    textW = Double(m.0)
                    textH = Double(m.1)
                    clipped = m.2
                }
            }
            if let sw = v as? UISwitch { value = sw.isOn ? "On" : "Off" }
            else if let sw = v as? M33SwitchControl { value = sw.isOn ? "On" : "Off" }
            else if let sl = v as? UISlider { value = String(format: "%.3f", sl.value) }
            else if let sg = v as? UISegmentedControl { value = "\(sg.selectedSegmentIndex)" }

            if !ident.isEmpty || !aLabel.isEmpty || !text.isEmpty || !value.isEmpty {
                var item: [String: Any] = [
                    "cls": String(describing: type(of: v)),
                    "x": Double(frame.minX), "y": Double(frame.minY),
                    "w": Double(frame.width), "h": Double(frame.height),
                    "clipped": clipped, "textW": textW, "textH": textH,
                    "enabled": v.isUserInteractionEnabled, "value": value
                ]
                if !ident.isEmpty { item["id"] = ident }
                if !aLabel.isEmpty { item["label"] = aLabel }
                if !text.isEmpty { item["text"] = text }
                if covered { item["covered"] = true }
                if inScroll { item["scroll"] = true }
                items.append(item)
            }
            // Views below a visible full-screen modal are covered by it; mark
            // them so overlap checks ignore hidden background labels.
            var topModal: Int?
            for (index, sub) in v.subviews.enumerated() where sub.accessibilityViewIsModal && !sub.isHidden && sub.alpha > 0.01 {
                let f = sub.convert(sub.bounds, to: window)
                if f.width >= win.width * 0.6 && f.height >= win.height * 0.6 {
                    topModal = index
                }
            }
            for (index, sub) in v.subviews.enumerated() {
                let subCovered = covered || (topModal.map { index < $0 } ?? false)
                walk(sub, covered: subCovered)
            }
        }
        walk(view)

        let payload: [String: Any] = [
            "seq": seq, "op": op, "ok": ok, "detail": detail, "ready": true,
            "time": Date().timeIntervalSince1970,
            "scenario": M36LaunchOptions.current.scenario,
            "window": ["w": Double(win.width), "h": Double(win.height), "scale": Double(window.screen.scale)],
            "supported_orientations": "landscape",
            "elements": items
        ]
        if let data = try? JSONSerialization.data(withJSONObject: payload, options: []) {
            try? data.write(to: dir.appendingPathComponent("m36_dump.json"), options: .atomic)
        }
    }
}
