import Foundation
import Metal
import MetalKit
import os
import QuartzCore
import simd
import UIKit

enum RendererError: LocalizedError {
    case libraryUnavailable
    case commandQueueUnavailable
    case functionMissing(String)
    case pipelineFailed(String)
    case depthStateUnavailable
    case bufferAllocationFailed(String)
    case targetAllocationFailed(String)
    case geometryEmpty

    var errorDescription: String? {
        switch self {
        case .libraryUnavailable:
            return "The compiled Metal shader library could not be loaded."
        case .commandQueueUnavailable:
            return "Metal could not create a command queue."
        case .functionMissing(let name):
            return "The shader function '\(name)' is missing."
        case .pipelineFailed(let detail):
            return "A pipeline could not be created: \(detail)"
        case .depthStateUnavailable:
            return "Metal could not create a depth-stencil state."
        case .bufferAllocationFailed(let name):
            return "The \(name) buffer could not be allocated."
        case .targetAllocationFailed(let name):
            return "The \(name) texture could not be allocated."
        case .geometryEmpty:
            return "The procedural showcase scene is empty."
        }
    }
}

private struct CameraState {
    let eye: Float3
    let target: Float3
    let forward: Float3
    let right: Float3
    let up: Float3
    let fovY: Float
}

private struct PrototypeMesh {
    let vertexBuffer: MTLBuffer
    let indexBuffer: MTLBuffer
    let indexCount: Int
}

private struct InstanceDraw {
    let prototype: Int
    let count: Int
    let buffer: MTLBuffer
}

/// Snapshot for the HUD, minimap and frame log.
struct WorldStats {
    let chunkCount: Int
    let totalChunks: Int
    let streamedBytes: Int
    let memoryBytes: UInt64
    let drawCalls: Int
    let triangleCount: Int
    let playerX: Float
    let playerY: Float
    let playerZ: Float
    let playerYaw: Float
    let stamina: Float
    let speed: Float
    let isSprinting: Bool
    let timeOfDay: Float
    let nightFactor: Float
    let clockText: String
    let inCar: Bool
    let carName: String
    let carSpeedKmh: Float
    let nearCarName: String?
    let carMarkers: [CarMarker]
    let wantedStars: Int
    let policeUnits: Int
    let policePositions: [SIMD2<Float>]
    let heatScore: Float
    let pedestrianCount: Int
    let arrestFlash: Float
    let spikeFlash: Float
    // M7 money, shops, outfits, phone menu and missions.
    let cash: Int
    let bank: Int
    let equippedOutfit: String?
    let ownedOutfits: [String]
    let ownedCars: [Int]
    let hasPryBar: Bool
    let totalEarned: Int
    let totalSpent: Int
    let completedMissions: Int
    let failedMissions: Int
    let busts: Int
    let robberies: Int
    let nearShopID: String?
    let nearShopPrompt: String?
    let storeCooldown: Float
    let missionActiveKind: MissionKind?
    let missionStage: Int
    let missionObjective: String
    let missionBrief: String
    let missionBriefTimer: Float
    let missionTimeRemaining: Float
    let missionTimeLimit: Float
    let missionMarker: MissionMarker?
    let missionMapMarkers: [MissionMarker]
    let taxiPassengerAboard: Bool
    let packageCollected: Bool
    let missionRivalActive: Bool
    let missionRivalPosition: SIMD2<Float>
    let missionRivalYaw: Float
    let missionBannerTitle: String
    let missionBannerDetail: String
    let missionBannerSerial: Int
    let missionBannerSuccess: Bool
    let cashPopupSerial: Int
    let cashPopupAmount: Int
    let garageCarName: String?
    let carDamage: Float
    let carDamageZones: M29DamageZones
    let yourCarPosition: SIMD2<Float>?
    let yourCarYaw: Float
    // M12 interiors, property, street events, health and down screens.
    let interactKind: M12InteractKind?
    let interiorActiveID: InteriorID?
    let interiorName: String
    let interiorPhase: InteriorPhase
    let interiorFadeAlpha: Float
    let interiorFadeTitle: String
    let interiorSoundTitle: String
    let playerHealth: Float
    let playerArmor: Float
    let playerDownActive: Bool
    let playerDownKind: PlayerDownKind
    let playerDownTitle: String
    let playerDownSubtitle: String
    let playerDownDetail: String
    let playerDownRemaining: Float
    let playerDownFraction: Float
    let playerDownSerial: Int
    let playerDownLostCash: Int
    let m12Message: String
    let readyEventID: Int?
    let readyEventKind: StreetEventKind?
    let readyEventTitle: String
    let readyEventBody: String
    let readyEventChoices: [StreetEventChoice]
    let ownsSafehouse: Bool
    let ownsGarageSlot: Bool
    let storedCars: [Int]
    let safehouseStash: Int
    let weeklyUpkeep: Int
    let currentGameDay: Int
    let nextUpkeepDay: Int
    let lastUpkeepDay: Int
    let lastUpkeepAmount: Int
    let lastUpkeepClock: String
    let lastUpkeepMissed: Bool
    let upkeepPaidTotal: Int
    let m12MapMarkers: [M12MapMarker]
    // M13 combat, weapons, aim and lay-low state.
    let m13EquippedWeapon: WeaponID
    let m13Weapons: [WeaponHudState]
    let m13CrosshairVisible: Bool
    let m13CrosshairSpread: Float
    let m13AimActive: Bool
    let m13ReloadProgress: Float
    let m13MeleeCombo: Int
    let m13MeleeStamina: Float
    let m13HitMarker: Float
    let m13LayLow: Bool
    let m13KillHeat: Bool
    // M14 viewmodel, shoulder swap and look-pass state.
    let m14PlayerView: M14ViewModelState
    let m14ShoulderLeft: Bool
}

/// M3 renderer frame graph, in encoder order:
///   1. Shadow cascades (2 or 3 depth maps, texel snapped), instanced city.
///   2. HDR scene pass: day/night sky + instanced city prototypes + player
///      humanoid + rain streaks.
///   3. Half-resolution reflections: hardware ray tracing, screen-space
///      fallback, or cubemap fallback, then a depth-aware bilateral denoise.
///   4. SSAO at half resolution from scene depth.
///   5. Depth-aware bilateral SSAO blur at half resolution.
///   6. Bloom: 13-tap prefiltered downsample chain, then 9-tap tent upsample chain.
///   7. Auto exposure: 64x64 log-luminance reduction with eye adaptation.
///   8. Tone map + composite (AO, wet reflections with Fresnel/roughness, bloom,
///      ACES, optional EDR) into the drawable.
/// Every pass reports CPU encode time and, when supported, GPU pass timestamps.
private struct SkinnedPrototypeMesh {
    let vertexBuffer: MTLBuffer
    let indexBuffer: MTLBuffer
    let indexCount: Int
}

private struct SkinnedDrawGroup {
    let style: Int
    let count: Int
    let buffer: MTLBuffer
    let tintBuffer: MTLBuffer
}

final class Renderer {
    static let sdrPixelFormat: MTLPixelFormat = .bgra8Unorm_srgb
    static let edrPixelFormat: MTLPixelFormat = .rgba16Float
    private static let scenePixelFormat: MTLPixelFormat = .rgba16Float
    private static let sceneMaskPixelFormat: MTLPixelFormat = .r8Unorm
    private static let depthPixelFormat: MTLPixelFormat = .depth32Float
    private static let shadowPixelFormat: MTLPixelFormat = .depth32Float
    private static let aoPixelFormat: MTLPixelFormat = .r16Float
    private static let bloomPixelFormat: MTLPixelFormat = .rgba16Float
    private static let reflectionPixelFormat: MTLPixelFormat = .rgba16Float
    private static let maxCascades = CascadeMath.maxCascades
    private static let telemetryBufferCount = 4
    private static let rainStreakCount = 720
    static let farZ: Float = 450.0

    let device: MTLDevice
    let capabilities: DeviceCapabilities
    let gpuPassTimingSupported: Bool
    private(set) var reflectionBackend: ReflectionBackend = .cubemap
    private(set) var rayTracingReady = false
    /// M19: true after the first frame has warmed every reflection pipeline.
    private(set) var pipelinesWarmed = false
    private(set) var lastReflectionRays = 0
    private(set) var lastReflectionMaskedPixels = 0
    private(set) var lastReflectionThreads = 0
    private(set) var outputPixelFormat: MTLPixelFormat
    private(set) var settings: RenderSettings
    private(set) var latestTiming = FrameTimingSnapshot.empty
    private(set) var edrHeadroom: Float = 1.0
    private(set) var lastDrawCalls: Int = 0
    private(set) var lastTriangleCount: Int = 0
    private(set) var renderedFrameCount: UInt64 = 0
    private var cameraInvertLook = false
    private var cameraLookSensitivity: Float = 1.0

    private let library: MTLLibrary
    private let commandQueue: MTLCommandQueue
    private let cityShadowPipeline: MTLRenderPipelineState
    private let skyPipeline: MTLRenderPipelineState
    private let cityPipeline: MTLRenderPipelineState
    private let poolPipeline: MTLRenderPipelineState
    private let glassPipeline: MTLRenderPipelineState
    private let smokePipeline: MTLRenderPipelineState
    private var m34SmokePuffs: [M34SmokePuffInstance] = []
    private let skinnedPipeline: MTLRenderPipelineState
    private let skinnedShadowPipeline: MTLRenderPipelineState
    private let sprayPipeline: MTLRenderPipelineState
    private let detailTexture: MTLTexture
    private let m21Library: M21TextureLibrary
    private var m21Textures: M21TextureSet
    private let m23Library: M23TextureLibrary
    private var m23Textures: M23TextureSet
    private var m23Environment: M23EnvironmentCapture
    private var m22PropsAtlasTexture: MTLTexture
    private var m25SignAtlasTexture: MTLTexture
    private var m25FaceAtlasTexture: MTLTexture
    private var m27ClothAtlasTexture: MTLTexture
    private var worldAtlasTexture: MTLTexture
    private let skinnedMeshes: [SkinnedPrototypeMesh?]
    private var skinnedPaletteBuffers: [MTLBuffer?]
    private var skinnedPalettes: [[simd_float4x4]]
    private var skinnedCounts: [Int]
    private var skinnedTints: [[SIMD4<Float>]]
    private var skinnedTintBuffers: [MTLBuffer?]
    private var skinnedGroupsBuffer: [SkinnedDrawGroup] = []
    private var skinnedBudgetCount = 0
    private var sprayInstanceBuffer: MTLBuffer?
    private var sprayMatrices: [simd_float4x4] = []
    // M18 reusable per-frame buffers: obstacles, crowd vehicle copies, draw
    // groups and grouped city instances keep their capacity between frames.
    private var driverObstacles: [VehicleObstacle] = []
    private var policeObstacles: [VehicleObstacle] = []
    private var pedVehicles: [PedestrianVehicle] = []
    private var instanceGroups: [Int: [simd_float4x4]] = [:]
    private var instanceGroupKeys: [Int] = []
    private var instanceDrawsBuffer: [InstanceDraw] = []
    // M22 reusable crowd candidates, per-instance LOD hysteresis and cull stats.
    private var m22PedCandidates: [(index: Int, distSq: Float)] = []
    private var m22LodStates: [Int: M22LodLevel] = [:]
    private var m22CullStats = M22CullStats()
    private var cascadeResolutions: [Int] = []
    private var weatherSystem = WeatherSystem()
    private var frameWeather = WeatherSnapshot()
    private var frameBudget = M9FrameBudget()
    private let toneMapPipelineSDR: MTLRenderPipelineState
    private let toneMapPipelineEDR: MTLRenderPipelineState
    private var toneMapPipeline: MTLRenderPipelineState
    // M37: FXAA pipelines and offscreen LDR target for Medium/High/Ultra.
    private let fxaaPipelineSDR: MTLRenderPipelineState
    private let fxaaPipelineEDR: MTLRenderPipelineState
    private var fxaaPipeline: MTLRenderPipelineState
    private var aaColorTexture: MTLTexture?
    private var aaTargetWidth = 0
    private var aaTargetHeight = 0
    private var aaTargetFormat: MTLPixelFormat = Renderer.sdrPixelFormat
    private let ssaoPipeline: MTLComputePipelineState
    private let ssaoBlurPipeline: MTLComputePipelineState
    private let bloomDownsamplePipeline: MTLComputePipelineState
    private let bloomUpsamplePipeline: MTLComputePipelineState
    private let autoExposurePipeline: MTLComputePipelineState
    private let reflectionSSRPipeline: MTLComputePipelineState
    private let reflectionCubemapPipeline: MTLComputePipelineState
    private let reflectionDenoisePipeline: MTLComputePipelineState
    private let m35GIPipeline: MTLComputePipelineState
    private let m35GIBlurPipeline: MTLComputePipelineState
    private let m35ShadowTiles: [MTLTexture]
    private var m35GIRaw: MTLTexture?
    private var m35GIBlur: MTLTexture?
    private let rainPipeline: MTLRenderPipelineState
    private let skyDepthState: MTLDepthStencilState
    private let meshDepthState: MTLDepthStencilState
    private let shadowDepthState: MTLDepthStencilState
    private let rainDepthState: MTLDepthStencilState
    private var reflectionRTPipeline: MTLComputePipelineState?
    private var reflectionAccelerationStructure: MTLAccelerationStructure?
    private let reflectionVertexBuffer: MTLBuffer?
    private let reflectionIndexBuffer: MTLBuffer?
    private let reflectionIndexCount: Int
    private var prototypeMeshes: [PrototypeMesh?] = []
    private var instanceBuffers: [MTLBuffer?] = []
    private let collisionWorld = CityCollisionWorld()
    private let cityStreamer = CityStreamer()
    private lazy var carWorld = CarWorld(world: collisionWorld)
    private lazy var pedestrians = PedestrianWorld(world: collisionWorld)
    private var policeWorld = PoliceWorld()
    private let saveStore: GameSaveStore
    private var economy: EconomyWorld
    private var missionWorld = MissionWorld()
    private var cashPickups = CashPickupWorld()
    private var ownedCarIndices: [Int: Int] = [:]
    private var registerCooldown: Float = 0.0
    private var nearShop: ShopDefinition? = nil
    private var paused = false
    private var cashPickupAnimationTimer: Float = 0.0
    private var lastArrestCount: Int = 0
    private var lastDrivenCarIndex: Int? = nil
    private var cashPopupSerial: Int = 0
    private var cashPopupAmount: Int = 0
    private var missionBannerTitle: String = ""
    private var missionBannerDetail: String = ""
    private var missionBannerSerial: Int = 0
    private var missionBannerSuccess: Bool = true
    private var m7DropSeed: Int = 1
    private var stolenCarIndices: Set<Int> = []
    private static let maxQueuedAudioCues = 64
    private var audioCues: [AudioCue] = []
    private var hornHeld = false
    private var handbrakeHeld = false
    // M11 tire effects, repair animation and per-frame damage budget counters.
    private var tireEffects = TireEffectSystem()
    private var repairAnimation = RepairAnimationState()
    private var frameDamagePieces = 0
    private var lastM11SmokeTick = -1
    private var lastM33ChimneyTick = -1
    private var lastAudioWantedStars = 0
    private var lastHeliDistance: Float = 0.0
    private var hadHeliDistance = false
    private var lastSimulationDeltaTime: Float = 0.0
    private var wasDrivenCollided = false
    private var spikeFlashTimer: Float = 0.0
    // M12 world depth: interiors, property upkeep, street events, health.
    private var interiorWorld = InteriorWorld()
    private var interiorPolice = InteriorPoliceTracker()
    private var streetEvents = StreetEventWorld()
    private var playerHealth: Float = PlayerDownRules.maxHealth
    private var playerArmor: Float = 50.0
    private var playerDown = PlayerDownState()
    private var pendingInteriorArrest = false
    private var m12Message: String = ""
    private var m12MessageTimer: Float = 0.0
    private var lastPlayerDamageTime: Float = -100.0
    private var drivenCarIndex: Int? = nil
    private var pendingExit = false
    private var pendingEnterCarIndex: Int? = nil
    private var enterCarProgress: Float = 0.0
    private var exitDoorCarIndex: Int? = nil
    private var exitDoorTimer: Float = 0.0
    private var enterCarStartPosition = SIMD3<Float>(0.0, 0.0, 0.0)
    // M13 combat, weapons, pooled effects and lay-low state.
    private var meleeState = MeleeState()
    private var weaponFire = WeaponFireState()
    private var combatEffects = CombatEffectPool()
    private var dispatchState = PoliceDispatchState()
    private var layLowOutfitTimer: Float = 0.0
    private var gunAlertTimer: Float = 0.0
    private var gunCallCooldown: Float = 0.0
    private var hitMarkerTimer: Float = 0.0
    private var pendingAttack = false
    private var attackBufferTimer: Float = 0.0
    private var pendingHeavy = false
    private var pendingReload = false
    private var pendingDodge = false
    private var characterAnimation = CharacterAnimationState()
    private var nearCarIndex: Int? = nil
    private var carToggleRequested = false
    // M14 first-person viewmodel, shoulder camera and contact-shadow budget.
    private var m14ViewModelAnimator = M14ViewModelAnimator()
    private var m14ViewModelState = M14ViewModelState()
    private var m14ShotSerial = 0
    private var m14LastOrbitYaw: Float = 0.0
    private var m14LastOrbitPitch: Float = ThirdPersonCamera.defaultPitch
    private var cameraShoulderLeft = false
    private var cameraSmoothShoulderSide: Float = 1.0
    private var cameraSmoothDistance: Float = ThirdPersonCamera.defaultDistance
    private var cameraSmoothEye: SIMD3<Float>? = nil
    private var m14ContactShadowCount = 0
    private var chaseCamera = ChaseCameraState(yaw: 0.0, pitch: ChaseCamera.defaultPitch, distance: ChaseCamera.defaultDistance)
    private var lastCameraDragTime: CFTimeInterval = -10.0
    private var playerState = PlayerController.startState()
    private var orbitYaw: Float = 0.0
    private var orbitPitch: Float = ThirdPersonCamera.defaultPitch
    private var cameraDistance: Float = ThirdPersonCamera.defaultDistance
    private var moveInput = SIMD2<Float>(0, 0)
    private var runHeld = false
    private var sprintHeld = false
    private var jumpRequested = false
    private var lastElapsed: Float = 0.0
    // M36 UI test hook: fixed time of day for repeatable evidence shots.
    private var testTimeOfDayOverride: Float? = nil
    private let timestampRecorder: PassTimestampRecorder
    private let startTime: CFTimeInterval
    private let logger = Logger(subsystem: "com.tyty97299.vice", category: "Renderer")

    private var shadowTextures: [MTLTexture] = []
    private var shadowTextureCache: [GraphicsQuality: [MTLTexture]] = [:]
    private var atlasTextureCache: [GraphicsQuality: MTLTexture] = [:]
    private var targetCache: [String: RenderTargets] = [:]
    private var activeTargetKey = ""
    private var targetCacheWarmed = false
    private var reflectionCounterBuffers: [MTLBuffer] = []
    private var reflectionCounterIndex = 0
    private var lastRTLogTime: CFTimeInterval = 0.0
    private var sceneTexture: MTLTexture?
    private var sceneMaskTexture: MTLTexture?
    private var indirectTexture: MTLTexture?
    private var depthTexture: MTLTexture?
    private var reflectionRawTexture: MTLTexture?
    private var reflectionBlurTexture: MTLTexture?
    private var ssaoRawTexture: MTLTexture?
    private var ssaoBlurTexture: MTLTexture?
    private var bloomResultTexture: MTLTexture?
    private var bloomDownTextures: [MTLTexture] = []
    private var bloomUpTextures: [MTLTexture] = []
    private var exposureTextures: [MTLTexture] = []
    private var exposureReadIndex = 0
    private var exposureTelemetryBuffers: [MTLBuffer] = []
    private var latestExposureTelemetry = SIMD4<Float>(1.0, 0.0, 1.0, 0.0)
    private var lastAppliedGPUFameID: UInt64 = 0
    private var targetWidth = 0
    private var targetHeight = 0
    private var targetsDirty = true

    /// M19 cached render targets for one quality and drawable size.
    private struct RenderTargets {
        let scene: MTLTexture
        let depth: MTLTexture
        let mask: MTLTexture
        let indirect: MTLTexture
        let reflectionRaw: MTLTexture
        let reflectionBlur: MTLTexture
        let ssaoRaw: MTLTexture
        let ssaoBlur: MTLTexture
        let bloomDown: [MTLTexture]
        let bloomUp: [MTLTexture]
        let bloomResult: MTLTexture
    }
    private var lastFrameTime: CFTimeInterval
    private var frameCounter: UInt64 = 0

    init(device: MTLDevice, settings: RenderSettings = RenderSettings()) throws {
        let store = GameSaveStore()
        self.saveStore = store
        self.economy = EconomyWorld(progress: store.load())
        self.device = device
        self.capabilities = DeviceCapabilities(device: device)
        let initialSettings = settings.clamped()
        self.settings = initialSettings
        self.cascadeResolutions = Array(initialSettings.quality.shadowResolutions.prefix(initialSettings.quality.shadowCascadeCount))
        self.outputPixelFormat = Renderer.sdrPixelFormat
        let now = CACurrentMediaTime()
        self.startTime = now
        self.lastFrameTime = now

        guard let queue = device.makeCommandQueue() else {
            throw RendererError.commandQueueUnavailable
        }
        self.commandQueue = queue

        guard let library = device.makeDefaultLibrary() else {
            throw RendererError.libraryUnavailable
        }
        self.library = library

        guard let detail = Renderer.makeDetailTexture(device: device) else {
            throw RendererError.targetAllocationFailed("detail texture")
        }
        self.detailTexture = detail
        // M21: load the original Marisol atlas and PBR maps through
        // MTKTextureLoader. Cooked ASTC PVR files win; source PNGs fall back.
        let m21Library = M21TextureLibrary(device: device)
        let m21Set = m21Library.loadSet(quality: initialSettings.quality)
        self.m21Library = m21Library
        self.m21Textures = m21Set
        self.m22PropsAtlasTexture = m21Library.texture(
            named: M22AssetCatalog.propsAtlasName(for: initialSettings.quality),
            kind: .worldAtlas,
            quality: initialSettings.quality,
            assetFolder: "M22Assets"
        )
        // M26: M25 clean sign atlas plus the redrawn M26 face atlas,
        // mipmapped and sRGB. Both bind to the same shader slots (26, 27).
        self.m25SignAtlasTexture = m21Library.texture(
            named: M25MaterialRules.signAtlasName(for: initialSettings.quality),
            kind: .worldAtlas,
            quality: initialSettings.quality,
            assetFolder: "M25Assets"
        )
        // M28: sculpted face atlas and layered cloth/hair atlas from
        // M28Assets. M27 history marker: M27MaterialRules.faceAtlasName(for:)
        // and M27MaterialRules.clothAtlasName(for:) loaded from
        // assetFolder: "M27Assets"; M26 history used "M26Assets".
        self.m25FaceAtlasTexture = m21Library.texture(
            named: M28MaterialRules.faceAtlasName(for: initialSettings.quality),
            kind: .worldAtlas,
            quality: initialSettings.quality,
            assetFolder: "M28Assets"
        )
        self.m27ClothAtlasTexture = m21Library.texture(
            named: M28MaterialRules.clothAtlasName(for: initialSettings.quality),
            kind: .worldAtlas,
            quality: initialSettings.quality,
            assetFolder: "M28Assets"
        )
        // M26 history marker: M26MaterialRules.faceAtlasName(for: quality) with
        // assetFolder: "M26Assets".
        // M23: full PBR maps (albedo, normal, ORM) and runtime sky capture.
        let m23Library = M23TextureLibrary(device: device)
        self.m23Library = m23Library
        self.m23Textures = m23Library.loadSet(quality: initialSettings.quality)
        self.m23Environment = try M23EnvironmentCapture(
            device: device, library: library, quality: initialSettings.quality
        )
        // M19: cache the M15 atlas for every tier at init so a quality switch
        // swaps a texture instead of decoding the PNG again.
        var atlasCache: [GraphicsQuality: MTLTexture] = [:]
        for quality in GraphicsQuality.allCases {
            if let atlas = Renderer.makeWorldAtlasTexture(device: device, quality: quality) {
                atlasCache[quality] = atlas
            }
        }
        self.atlasTextureCache = atlasCache
        self.worldAtlasTexture = m21Set.worldAtlas

        let shadowPipeline = try Renderer.makeDepthOnlyPipeline(
            device: device, library: library, label: "City Shadow Depth", vertexFunction: "cityShadowVertex"
        )
        let skyPipeline = try Renderer.makeRenderPipeline(
            device: device, library: library, label: "Sky",
            vertexFunction: "skyVertex", fragmentFunction: "skyFragment",
            colorPixelFormat: Renderer.scenePixelFormat, depthPixelFormat: Renderer.depthPixelFormat,
            maskPixelFormat: Renderer.sceneMaskPixelFormat,
            indirectPixelFormat: Renderer.scenePixelFormat
        )
        let meshPipeline = try Renderer.makeRenderPipeline(
            device: device, library: library, label: "City Instanced PBR",
            vertexFunction: "cityVertex", fragmentFunction: "meshFragment",
            colorPixelFormat: Renderer.scenePixelFormat, depthPixelFormat: Renderer.depthPixelFormat,
            maskPixelFormat: Renderer.sceneMaskPixelFormat,
            indirectPixelFormat: Renderer.scenePixelFormat
        )
        // M27 additive lamp pools: flag-25 pool quads draw after the opaque
        // city with one/one RGB blending and zero alpha write.
        let poolPipeline = try Renderer.makeRenderPipeline(
            device: device, library: library, label: "City Additive Light Pools",
            vertexFunction: "cityVertex", fragmentFunction: "meshFragment",
            colorPixelFormat: Renderer.scenePixelFormat, depthPixelFormat: Renderer.depthPixelFormat,
            blending: true, maskPixelFormat: Renderer.sceneMaskPixelFormat,
            indirectPixelFormat: Renderer.scenePixelFormat
        )
        // M34 blended glass pass and soft alpha smoke billboards.
        let glassPipeline = try Renderer.makeRenderPipeline(
            device: device, library: library, label: "M34 Glass Pass",
            vertexFunction: "cityVertex", fragmentFunction: "m34GlassFragment",
            colorPixelFormat: Renderer.scenePixelFormat, depthPixelFormat: Renderer.depthPixelFormat,
            alphaBlend: true, maskPixelFormat: Renderer.sceneMaskPixelFormat,
            indirectPixelFormat: Renderer.scenePixelFormat
        )
        let smokePipeline = try Renderer.makeRenderPipeline(
            device: device, library: library, label: "M34 Soft Smoke",
            vertexFunction: "m34SmokeVertex", fragmentFunction: "m34SmokeFragment",
            colorPixelFormat: Renderer.scenePixelFormat, depthPixelFormat: Renderer.depthPixelFormat,
            alphaBlend: true, maskPixelFormat: Renderer.sceneMaskPixelFormat,
            indirectPixelFormat: Renderer.scenePixelFormat
        )
        let skinnedMeshPipeline = try Renderer.makeRenderPipeline(
            device: device, library: library, label: "Skinned Character PBR",
            vertexFunction: "skinnedVertex", fragmentFunction: "meshFragment",
            colorPixelFormat: Renderer.scenePixelFormat, depthPixelFormat: Renderer.depthPixelFormat,
            maskPixelFormat: Renderer.sceneMaskPixelFormat,
            indirectPixelFormat: Renderer.scenePixelFormat
        )
        let skinnedShadow = try Renderer.makeDepthOnlyPipeline(
            device: device, library: library, label: "Skinned Character Shadow",
            vertexFunction: "skinnedShadowVertex"
        )
        let sprayPipeline = try Renderer.makeRenderPipeline(
            device: device, library: library, label: "Tyre Spray",
            vertexFunction: "cityVertex", fragmentFunction: "sprayFragment",
            colorPixelFormat: Renderer.scenePixelFormat, depthPixelFormat: Renderer.depthPixelFormat,
            blending: true, maskPixelFormat: Renderer.sceneMaskPixelFormat,
            indirectPixelFormat: Renderer.scenePixelFormat
        )
        let rainPipeline = try Renderer.makeRenderPipeline(
            device: device, library: library, label: "Rain",
            vertexFunction: "rainVertex", fragmentFunction: "rainFragment",
            colorPixelFormat: Renderer.scenePixelFormat, depthPixelFormat: Renderer.depthPixelFormat,
            blending: true, maskPixelFormat: Renderer.sceneMaskPixelFormat,
            indirectPixelFormat: Renderer.scenePixelFormat
        )
        // M19: precompile both tone-map variants at init. Switching SDR/EDR
        // only swaps the pipeline, so the graphics menu never stalls.
        let toneMapSDR = try Renderer.makeRenderPipeline(
            device: device, library: library, label: "Tone Map SDR",
            vertexFunction: "toneMapVertex", fragmentFunction: "toneMapFragment",
            colorPixelFormat: Renderer.sdrPixelFormat, depthPixelFormat: nil
        )
        let toneMapEDR = try Renderer.makeRenderPipeline(
            device: device, library: library, label: "Tone Map EDR",
            vertexFunction: "toneMapVertex", fragmentFunction: "toneMapFragment",
            colorPixelFormat: Renderer.edrPixelFormat, depthPixelFormat: nil
        )
        let fxaaSDR = try Renderer.makeRenderPipeline(
            device: device, library: library, label: "M37 FXAA SDR",
            vertexFunction: "fxaaVertex", fragmentFunction: "fxaaFragment",
            colorPixelFormat: Renderer.sdrPixelFormat, depthPixelFormat: nil
        )
        let fxaaEDR = try Renderer.makeRenderPipeline(
            device: device, library: library, label: "M37 FXAA EDR",
            vertexFunction: "fxaaVertex", fragmentFunction: "fxaaFragment",
            colorPixelFormat: Renderer.edrPixelFormat, depthPixelFormat: nil
        )
        self.fxaaPipelineSDR = fxaaSDR
        self.fxaaPipelineEDR = fxaaEDR
        self.fxaaPipeline = fxaaSDR
        self.cityShadowPipeline = shadowPipeline
        self.skyPipeline = skyPipeline
        self.cityPipeline = meshPipeline
        self.poolPipeline = poolPipeline
        self.glassPipeline = glassPipeline
        self.smokePipeline = smokePipeline
        self.skinnedPipeline = skinnedMeshPipeline
        self.skinnedShadowPipeline = skinnedShadow
        self.sprayPipeline = sprayPipeline
        self.rainPipeline = rainPipeline
        self.toneMapPipelineSDR = toneMapSDR
        self.toneMapPipelineEDR = toneMapEDR
        self.toneMapPipeline = toneMapSDR
        self.skinnedPalettes = [[simd_float4x4]](
            repeating: [], count: M9ArchetypeCatalog.styleCount
        )
        self.skinnedCounts = [Int](repeating: 0, count: M9ArchetypeCatalog.styleCount)
        self.skinnedTints = [[SIMD4<Float>]](
            repeating: [], count: M9ArchetypeCatalog.styleCount
        )
        self.skinnedTintBuffers = [MTLBuffer?](
            repeating: nil, count: M9ArchetypeCatalog.styleCount
        )
        self.skinnedPaletteBuffers = [MTLBuffer?](
            repeating: nil, count: M9ArchetypeCatalog.styleCount
        )
        let skinData = M9SkinCatalog.buildAllMeshes()
        var builtSkinned: [SkinnedPrototypeMesh?] = []
        builtSkinned.reserveCapacity(skinData.count)
        for (index, mesh) in skinData.enumerated() {
            let valid = mesh.vertices.count >= 3 && mesh.indices.count >= 3
                && mesh.indices.count % 3 == 0
                && mesh.indices.allSatisfy { Int($0) < mesh.vertices.count }
            guard valid,
                  let vertexBuffer = Renderer.makeBuffer(
                    device: device, values: mesh.vertices, label: "Skinned Style \(index) Vertices"
                  ),
                  let indexBuffer = Renderer.makeBuffer(
                    device: device, values: mesh.indices, label: "Skinned Style \(index) Indices"
                  ) else {
                builtSkinned.append(nil)
                continue
            }
            builtSkinned.append(SkinnedPrototypeMesh(
                vertexBuffer: vertexBuffer,
                indexBuffer: indexBuffer,
                indexCount: mesh.indices.count
            ))
        }
        self.skinnedMeshes = builtSkinned
        self.sprayMatrices.reserveCapacity(M9PrototypeBudget.maxSprayInstances)

        self.ssaoPipeline = try Renderer.makeComputePipeline(
            device: device, library: library, function: "ssaoKernel", label: "SSAO"
        )
        self.ssaoBlurPipeline = try Renderer.makeComputePipeline(
            device: device, library: library, function: "ssaoBlurKernel", label: "SSAO Blur"
        )
        self.bloomDownsamplePipeline = try Renderer.makeComputePipeline(
            device: device, library: library, function: "bloomDownsample", label: "Bloom Downsample"
        )
        self.bloomUpsamplePipeline = try Renderer.makeComputePipeline(
            device: device, library: library, function: "bloomUpsample", label: "Bloom Upsample"
        )
        self.autoExposurePipeline = try Renderer.makeComputePipeline(
            device: device, library: library, function: "autoExposureKernel", label: "Auto Exposure"
        )
        self.reflectionSSRPipeline = try Renderer.makeComputePipeline(
            device: device, library: library, function: "reflectionSSRKernel", label: "Reflection SSR"
        )
        self.reflectionCubemapPipeline = try Renderer.makeComputePipeline(
            device: device, library: library, function: "reflectionCubemapKernel", label: "Reflection Cubemap"
        )
        self.reflectionDenoisePipeline = try Renderer.makeComputePipeline(
            device: device, library: library, function: "reflectionDenoiseKernel", label: "Reflection Denoise"
        )
        self.m35GIPipeline = try Renderer.makeComputePipeline(
            device: device, library: library, function: "m35GIKernel", label: "M35 SSGI"
        )
        self.m35GIBlurPipeline = try Renderer.makeComputePipeline(
            device: device, library: library, function: "m35GIBlurKernel", label: "M35 SSGI Denoise"
        )
        var m35Tiles: [MTLTexture] = []
        for tile in 0..<M35ShadowRules.maxLocalLights {
            let desc = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: Renderer.depthPixelFormat,
                width: M35ShadowRules.tileSize, height: M35ShadowRules.tileSize, mipmapped: false
            )
            desc.usage = [.renderTarget, .shaderRead]
            desc.storageMode = .private
            guard let tex = device.makeTexture(descriptor: desc) else {
                throw RendererError.targetAllocationFailed("M35 local shadow")
            }
            tex.label = "M35 Local Shadow \(tile)"
            m35Tiles.append(tex)
        }
        self.m35ShadowTiles = m35Tiles

        self.skyDepthState = try Renderer.makeDepthState(
            device: device, label: "Sky Depth (test, no write)", compare: .always, write: false
        )
        self.meshDepthState = try Renderer.makeDepthState(
            device: device, label: "Mesh Depth (less, write)", compare: .less, write: true
        )
        self.shadowDepthState = try Renderer.makeDepthState(
            device: device, label: "Shadow Depth (less, write)", compare: .less, write: true
        )
        self.rainDepthState = try Renderer.makeDepthState(
            device: device, label: "Rain Depth (lessEqual, no write)", compare: .lessEqual, write: false
        )

        // M3: shared instanced city prototypes. Missing or empty prototypes
        // are skipped at draw time, so empty chunks never trap.
        let prototypeData = ProceduralMesh.cityPrototypes()
        var builtPrototypes: [PrototypeMesh?] = []
        builtPrototypes.reserveCapacity(CityProto.prototypeCount)
        for index in 0..<CityProto.prototypeCount {
            let mesh = index < prototypeData.count
                ? prototypeData[index]
                : MeshData(vertices: [], indices: [])
            builtPrototypes.append(
                Renderer.makePrototypeMesh(device: device, mesh: mesh, label: "City Proto \(index)")
            )
        }
        self.prototypeMeshes = builtPrototypes
        self.instanceBuffers = [MTLBuffer?](repeating: nil, count: CityProto.prototypeCount)

        // Static reflection proxy for the whole district; used only for the
        // ray-traced reflection acceleration structure built once below.
        let proxy = ProceduralMesh.cityReflectionProxy()
        let reflectionVertexBuffer = Renderer.makeBuffer(
            device: device, values: proxy.vertices, label: "Reflection Proxy Vertices"
        )
        let reflectionIndexBuffer = Renderer.makeBuffer(
            device: device, values: proxy.indices, label: "Reflection Proxy Indices"
        )
        self.reflectionVertexBuffer = reflectionVertexBuffer
        self.reflectionIndexBuffer = reflectionIndexBuffer
        self.reflectionIndexCount = proxy.indices.count

        let recorder = PassTimestampRecorder(device: device)
        self.timestampRecorder = recorder
        self.gpuPassTimingSupported = recorder.isAvailable

        // M19: cache shadow maps for every tier at init.
        var shadowCache: [GraphicsQuality: [MTLTexture]] = [:]
        for quality in GraphicsQuality.allCases {
            guard let shadows = Renderer.makeShadowTextures(device: device, quality: quality) else {
                throw RendererError.targetAllocationFailed("shadow maps")
            }
            shadowCache[quality] = shadows
        }
        self.shadowTextureCache = shadowCache
        self.shadowTextures = shadowCache[initialSettings.quality] ?? []

        guard let exposureA = Renderer.makeExposureTexture(device: device, label: "Exposure A"),
              let exposureB = Renderer.makeExposureTexture(device: device, label: "Exposure B") else {
            throw RendererError.targetAllocationFailed("exposure state")
        }
        self.exposureTextures = [exposureA, exposureB]

        let telemetryLength = MemoryLayout<SIMD4<Float>>.stride
        var telemetryBuffers: [MTLBuffer] = []
        for index in 0..<Renderer.telemetryBufferCount {
            guard let buffer = device.makeBuffer(length: telemetryLength, options: .storageModeShared) else {
                throw RendererError.bufferAllocationFailed("exposure telemetry \(index)")
            }
            buffer.label = "Exposure Telemetry \(index)"
            telemetryBuffers.append(buffer)
        }
        self.exposureTelemetryBuffers = telemetryBuffers

        // M19: rotating shared counter buffers for RT rays, masked pixels and
        // threads. Each frame clears the slot it uses with a blit fill.
        var counterBuffers: [MTLBuffer] = []
        for index in 0..<M19ReflectionRules.rtCounterBufferCount {
            guard let buffer = device.makeBuffer(
                length: M19ReflectionRules.rtCounterLength, options: .storageModeShared
            ) else {
                throw RendererError.bufferAllocationFailed("reflection counters \(index)")
            }
            buffer.label = "Reflection RT Counters \(index)"
            counterBuffers.append(buffer)
        }
        self.reflectionCounterBuffers = counterBuffers

        // M2: build the reflection acceleration structure once when hardware
        // ray tracing exists. Any failure falls back cleanly to SSR.
        if capabilities.supportsRayTracing,
           let rtKernel = library.makeFunction(name: "reflectionRTKernel"),
           let rtPipeline = try? device.makeComputePipelineState(function: rtKernel),
           let proxyVertexBuffer = reflectionVertexBuffer,
           let proxyIndexBuffer = reflectionIndexBuffer,
           reflectionIndexCount >= 3 {
            self.reflectionRTPipeline = rtPipeline
            let accelerationStructure = Renderer.buildAccelerationStructure(
                device: device,
                commandQueue: queue,
                vertexBuffer: proxyVertexBuffer,
                indexBuffer: proxyIndexBuffer,
                indexCount: reflectionIndexCount
            )
            self.reflectionAccelerationStructure = accelerationStructure
            self.rayTracingReady = accelerationStructure != nil
        } else {
            self.rayTracingReady = false
        }
        self.reflectionBackend = ReflectionMath.resolveBackend(
            quality: initialSettings.quality,
            rayTracingAvailable: capabilities.supportsRayTracing,
            rayTracingReady: self.rayTracingReady
        )
        logger.notice(
            "Reflection backend=\(self.reflectionBackend.rawValue, privacy: .public) hw_rt=\(self.capabilities.supportsRayTracing, privacy: .public) rt_ready=\(self.rayTracingReady, privacy: .public)"
        )
    }

    // MARK: - Pipeline helpers

    /// Builds a primitive acceleration structure over the whole static scene.
    /// Returns nil if any Metal resource or command fails, so callers keep the
    /// screen-space fallback instead of crashing.
    private static func buildAccelerationStructure(
        device: MTLDevice,
        commandQueue: MTLCommandQueue,
        vertexBuffer: MTLBuffer,
        indexBuffer: MTLBuffer,
        indexCount: Int
    ) -> MTLAccelerationStructure? {
        guard indexCount >= 3 else { return nil }
        let geometry = MTLAccelerationStructureTriangleGeometryDescriptor()
        geometry.vertexBuffer = vertexBuffer
        geometry.vertexBufferOffset = 0
        geometry.vertexStride = MemoryLayout<MeshVertex>.stride
        geometry.vertexFormat = .float3
        geometry.indexBuffer = indexBuffer
        geometry.indexBufferOffset = 0
        geometry.indexType = .uint32
        geometry.triangleCount = indexCount / 3

        let descriptor = MTLPrimitiveAccelerationStructureDescriptor()
        descriptor.geometryDescriptors = [geometry]
        let sizes = device.accelerationStructureSizes(descriptor: descriptor)
        guard sizes.accelerationStructureSize > 0 else { return nil }
        guard let accelerationStructure = device.makeAccelerationStructure(
            size: sizes.accelerationStructureSize
        ) else {
            return nil
        }
        let scratchLength = max(sizes.buildScratchBufferSize, 256)
        guard let scratchBuffer = device.makeBuffer(length: scratchLength, options: .storageModePrivate),
              let commandBuffer = commandQueue.makeCommandBuffer(),
              let encoder = commandBuffer.makeAccelerationStructureCommandEncoder() else {
            return nil
        }
        encoder.label = "Vice Scene Acceleration Structure"
        encoder.build(
            accelerationStructure: accelerationStructure,
            descriptor: descriptor,
            scratchBuffer: scratchBuffer,
            scratchBufferOffset: 0
        )
        encoder.endEncoding()
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()
        guard commandBuffer.status == .completed else { return nil }
        return accelerationStructure
    }

    private static func makeBuffer<T>(device: MTLDevice, values: [T], label: String) -> MTLBuffer? {
        guard !values.isEmpty else { return nil }
        let length = values.count * MemoryLayout<T>.stride
        guard length > 0 else { return nil }
        return values.withUnsafeBufferPointer { buffer -> MTLBuffer? in
            guard let base = buffer.baseAddress else { return nil }
            guard let created = device.makeBuffer(
                bytes: UnsafeRawPointer(base),
                length: length,
                options: .storageModeShared
            ) else {
                return nil
            }
            created.label = label
            return created
        }
    }

    /// M15: loads the tier's PNG atlas from Assets.xcassets and generates the
    /// full mip chain so signs stay sharp up close and calm at distance.
    private static func makeWorldAtlasTexture(device: MTLDevice, quality: GraphicsQuality) -> MTLTexture? {
        let candidates = [M15AssetCatalog.atlasAssetName(for: quality), M15AssetCatalog.atlasFallbackName]
        var cgImage: CGImage?
        for name in candidates {
            if let image = UIImage(named: name)?.cgImage {
                cgImage = image
                break
            }
        }
        guard let cg = cgImage else { return nil }
        let width = cg.width
        let height = cg.height
        guard width > 0, height > 0 else { return nil }
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
        let ok: Bool = pixels.withUnsafeMutableBytes { raw in
            guard let base = raw.baseAddress,
                  let ctx = CGContext(
                      data: base, width: width, height: height,
                      bitsPerComponent: 8, bytesPerRow: width * 4,
                      space: colorSpace, bitmapInfo: bitmapInfo
                  ) else { return false }
            ctx.interpolationQuality = .none
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard ok else { return nil }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm, width: width, height: height, mipmapped: true
        )
        descriptor.usage = [.shaderRead]
        descriptor.storageMode = .shared
        guard let texture = device.makeTexture(descriptor: descriptor) else { return nil }
        pixels.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            texture.replace(
                region: MTLRegionMake2D(0, 0, width, height),
                mipmapLevel: 0,
                withBytes: base,
                bytesPerRow: width * 4
            )
        }
        if let commandBuffer = device.makeCommandQueue()?.makeCommandBuffer(),
           let blit = commandBuffer.makeBlitCommandEncoder() {
            blit.generateMipmaps(for: texture)
            blit.endEncoding()
            commandBuffer.commit()
            commandBuffer.waitUntilCompleted()
        }
        texture.label = "M15 World Atlas \(width)"
        return texture
    }

    private static func makeDetailTexture(device: MTLDevice) -> MTLTexture? {
        let size = M9DetailTexture.defaultSize
        let pixels = M9DetailTexture.generateRGBA(size: size)
        guard pixels.count == size * size * 4 else { return nil }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm,
            width: size,
            height: size,
            mipmapped: false
        )
        descriptor.usage = [.shaderRead]
        descriptor.storageMode = .shared
        guard let texture = device.makeTexture(descriptor: descriptor) else { return nil }
        texture.label = "M9 Detail Normal Rough Dirt"
        pixels.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            texture.replace(
                region: MTLRegionMake2D(0, 0, size, size),
                mipmapLevel: 0,
                withBytes: base,
                bytesPerRow: size * 4
            )
        }
        return texture
    }

    private static func makePrototypeMesh(device: MTLDevice, mesh: MeshData, label: String) -> PrototypeMesh? {
        guard mesh.vertices.count >= 3, mesh.indices.count >= 3, mesh.indices.count % 3 == 0 else {
            return nil
        }
        for index in mesh.indices where Int(index) >= mesh.vertices.count {
            return nil
        }
        guard let vertexBuffer = makeBuffer(device: device, values: mesh.vertices, label: "\(label) Vertices"),
              let indexBuffer = makeBuffer(device: device, values: mesh.indices, label: "\(label) Indices") else {
            return nil
        }
        return PrototypeMesh(vertexBuffer: vertexBuffer, indexBuffer: indexBuffer, indexCount: mesh.indices.count)
    }

    private static func makeRenderPipeline(
        device: MTLDevice,
        library: MTLLibrary,
        label: String,
        vertexFunction: String,
        fragmentFunction: String,
        colorPixelFormat: MTLPixelFormat,
        depthPixelFormat: MTLPixelFormat?,
        blending: Bool = false,
        alphaBlend: Bool = false,
        maskPixelFormat: MTLPixelFormat? = nil,
        indirectPixelFormat: MTLPixelFormat? = nil
    ) throws -> MTLRenderPipelineState {
        guard let vertex = library.makeFunction(name: vertexFunction) else {
            throw RendererError.functionMissing(vertexFunction)
        }
        guard let fragment = library.makeFunction(name: fragmentFunction) else {
            throw RendererError.functionMissing(fragmentFunction)
        }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = label
        descriptor.vertexFunction = vertex
        descriptor.fragmentFunction = fragment
        descriptor.colorAttachments[0].pixelFormat = colorPixelFormat
        if let maskPixelFormat = maskPixelFormat {
            descriptor.colorAttachments[1].pixelFormat = maskPixelFormat
        }
        if let indirectPixelFormat = indirectPixelFormat {
            descriptor.colorAttachments[2].pixelFormat = indirectPixelFormat
        }
        if alphaBlend {
            // M34 straight alpha blending for glass and smoke; mask and
            // indirect attachments stay untouched (zero/one blend).
            descriptor.colorAttachments[0].isBlendingEnabled = true
            descriptor.colorAttachments[0].rgbBlendOperation = .add
            descriptor.colorAttachments[0].alphaBlendOperation = .add
            descriptor.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
            descriptor.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
            descriptor.colorAttachments[0].sourceAlphaBlendFactor = .zero
            descriptor.colorAttachments[0].destinationAlphaBlendFactor = .one
            if maskPixelFormat != nil {
                descriptor.colorAttachments[1].isBlendingEnabled = true
                descriptor.colorAttachments[1].rgbBlendOperation = .add
                descriptor.colorAttachments[1].alphaBlendOperation = .add
                descriptor.colorAttachments[1].sourceRGBBlendFactor = .zero
                descriptor.colorAttachments[1].destinationRGBBlendFactor = .one
                descriptor.colorAttachments[1].sourceAlphaBlendFactor = .zero
                descriptor.colorAttachments[1].destinationAlphaBlendFactor = .one
            }
            if indirectPixelFormat != nil {
                descriptor.colorAttachments[2].isBlendingEnabled = true
                descriptor.colorAttachments[2].rgbBlendOperation = .add
                descriptor.colorAttachments[2].alphaBlendOperation = .add
                descriptor.colorAttachments[2].sourceRGBBlendFactor = .zero
                descriptor.colorAttachments[2].destinationRGBBlendFactor = .one
                descriptor.colorAttachments[2].sourceAlphaBlendFactor = .zero
                descriptor.colorAttachments[2].destinationAlphaBlendFactor = .one
            }
        }
        if blending {
            // Additive RGB for rain streaks; keep the destination alpha so the
            // wetness mask written by the mesh pass stays intact.
            descriptor.colorAttachments[0].isBlendingEnabled = true
            descriptor.colorAttachments[0].rgbBlendOperation = .add
            descriptor.colorAttachments[0].alphaBlendOperation = .add
            descriptor.colorAttachments[0].sourceRGBBlendFactor = .one
            descriptor.colorAttachments[0].destinationRGBBlendFactor = .one
            descriptor.colorAttachments[0].sourceAlphaBlendFactor = .zero
            descriptor.colorAttachments[0].destinationAlphaBlendFactor = .one
            if maskPixelFormat != nil {
                // M19: rain and spray never change the reflection mask byte.
                descriptor.colorAttachments[1].isBlendingEnabled = true
                descriptor.colorAttachments[1].rgbBlendOperation = .add
                descriptor.colorAttachments[1].alphaBlendOperation = .add
                descriptor.colorAttachments[1].sourceRGBBlendFactor = .zero
                descriptor.colorAttachments[1].destinationRGBBlendFactor = .one
                descriptor.colorAttachments[1].sourceAlphaBlendFactor = .zero
                descriptor.colorAttachments[1].destinationAlphaBlendFactor = .one
            }
            if indirectPixelFormat != nil {
                // M23: rain and spray never overwrite the indirect light buffer.
                descriptor.colorAttachments[2].isBlendingEnabled = true
                descriptor.colorAttachments[2].rgbBlendOperation = .add
                descriptor.colorAttachments[2].alphaBlendOperation = .add
                descriptor.colorAttachments[2].sourceRGBBlendFactor = .zero
                descriptor.colorAttachments[2].destinationRGBBlendFactor = .one
                descriptor.colorAttachments[2].sourceAlphaBlendFactor = .zero
                descriptor.colorAttachments[2].destinationAlphaBlendFactor = .one
            }
        }
        if let depthPixelFormat = depthPixelFormat {
            descriptor.depthAttachmentPixelFormat = depthPixelFormat
        }
        do {
            return try device.makeRenderPipelineState(descriptor: descriptor)
        } catch {
            throw RendererError.pipelineFailed("\(label): \(error.localizedDescription)")
        }
    }

    private static func makeDepthOnlyPipeline(
        device: MTLDevice,
        library: MTLLibrary,
        label: String,
        vertexFunction: String
    ) throws -> MTLRenderPipelineState {
        guard let vertex = library.makeFunction(name: vertexFunction) else {
            throw RendererError.functionMissing(vertexFunction)
        }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = label
        descriptor.vertexFunction = vertex
        descriptor.fragmentFunction = nil
        descriptor.depthAttachmentPixelFormat = shadowPixelFormat
        do {
            return try device.makeRenderPipelineState(descriptor: descriptor)
        } catch {
            throw RendererError.pipelineFailed("\(label): \(error.localizedDescription)")
        }
    }

    private static func makeComputePipeline(
        device: MTLDevice,
        library: MTLLibrary,
        function: String,
        label: String
    ) throws -> MTLComputePipelineState {
        guard let kernel = library.makeFunction(name: function) else {
            throw RendererError.functionMissing(function)
        }
        do {
            return try device.makeComputePipelineState(function: kernel)
        } catch {
            throw RendererError.pipelineFailed("\(label): \(error.localizedDescription)")
        }
    }

    private static func makeDepthState(
        device: MTLDevice,
        label: String,
        compare: MTLCompareFunction,
        write: Bool
    ) throws -> MTLDepthStencilState {
        let descriptor = MTLDepthStencilDescriptor()
        descriptor.label = label
        descriptor.depthCompareFunction = compare
        descriptor.isDepthWriteEnabled = write
        guard let state = device.makeDepthStencilState(descriptor: descriptor) else {
            throw RendererError.depthStateUnavailable
        }
        return state
    }

    private static func makeShadowTextures(device: MTLDevice, quality: GraphicsQuality) -> [MTLTexture]? {
        let count = max(1, min(quality.shadowCascadeCount, quality.shadowResolutions.count))
        var textures: [MTLTexture] = []
        textures.reserveCapacity(count)
        for index in 0..<count {
            let resolution = max(256, quality.shadowResolutions[index])
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: shadowPixelFormat,
                width: resolution,
                height: resolution,
                mipmapped: false
            )
            descriptor.usage = [.renderTarget, .shaderRead]
            descriptor.storageMode = .private
            guard let texture = device.makeTexture(descriptor: descriptor) else {
                return nil
            }
            texture.label = "Shadow Cascade \(index) \(resolution)x\(resolution)"
            textures.append(texture)
        }
        return textures.isEmpty ? nil : textures
    }

    private static func makeExposureTexture(device: MTLDevice, label: String) -> MTLTexture? {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .r32Float,
            width: 1,
            height: 1,
            mipmapped: false
        )
        descriptor.usage = [.shaderRead, .shaderWrite]
        descriptor.storageMode = .shared
        guard let texture = device.makeTexture(descriptor: descriptor) else {
            return nil
        }
        texture.label = label
        var initial: Float = 1.0
        withUnsafeBytes(of: &initial) { raw in
            if let base = raw.baseAddress {
                texture.replace(
                    region: MTLRegionMake2D(0, 0, 1, 1),
                    mipmapLevel: 0,
                    withBytes: base,
                    bytesPerRow: MemoryLayout<Float>.stride
                )
            }
        }
        return texture
    }

    // MARK: - Live settings and output format

    /// Switches the drawable format between SDR (sRGB, ACES fallback) and EDR
    /// (RGBA16F, linear extended range). Returns false and keeps the old format
    /// if the new pipeline cannot be created.
    func setOutputPixelFormat(_ format: MTLPixelFormat) -> Bool {
        guard format == Renderer.sdrPixelFormat || format == Renderer.edrPixelFormat else {
            return false
        }
        if format == outputPixelFormat {
            return true
        }
        // M19: both tone-map pipelines are precompiled at init, so this is a
        // pointer swap with no shader compile and no frame hitch.
        toneMapPipeline = format == Renderer.edrPixelFormat ? toneMapPipelineEDR : toneMapPipelineSDR
        fxaaPipeline = format == Renderer.edrPixelFormat ? fxaaPipelineEDR : fxaaPipelineSDR
        aaTargetWidth = 0
        aaTargetHeight = 0
        outputPixelFormat = format
        return true
    }

    /// Applies new settings live. Resolution-dependent targets are rebuilt on
    /// the next draw; uniform-only settings take effect immediately.
    func apply(settings: RenderSettings) {
        let clamped = settings.clamped()
        let qualityChanged = clamped.quality != self.settings.quality
        self.settings = clamped
        reflectionBackend = ReflectionMath.resolveBackend(
            quality: clamped.quality,
            rayTracingAvailable: capabilities.supportsRayTracing,
            rayTracingReady: rayTracingReady
        )
        if qualityChanged {
            if let shadows = shadowTextureCache[clamped.quality] {
                shadowTextures = shadows
            } else if let shadows = Renderer.makeShadowTextures(device: device, quality: clamped.quality) {
                shadowTextureCache[clamped.quality] = shadows
                shadowTextures = shadows
            } else {
                logger.error("Could not rebuild shadow maps for quality \(clamped.quality.rawValue, privacy: .public).")
            }
            if let atlas = atlasTextureCache[clamped.quality] {
                worldAtlasTexture = atlas
            } else if let atlas = Renderer.makeWorldAtlasTexture(device: device, quality: clamped.quality) {
                atlasTextureCache[clamped.quality] = atlas
                worldAtlasTexture = atlas
            }
            // M21: swap the Marisol atlas and PBR maps for the new tier.
            m21Textures = m21Library.loadSet(quality: clamped.quality)
            worldAtlasTexture = m21Textures.worldAtlas
            m22PropsAtlasTexture = m21Library.texture(
                named: M22AssetCatalog.propsAtlasName(for: clamped.quality),
                kind: .worldAtlas,
                quality: clamped.quality,
                assetFolder: "M22Assets"
            )
            m25SignAtlasTexture = m21Library.texture(
                named: M25MaterialRules.signAtlasName(for: clamped.quality),
                kind: .worldAtlas,
                quality: clamped.quality,
                assetFolder: "M25Assets"
            )
            // M28 face and cloth atlases on both tiers; M27 history marker:
            // M27MaterialRules.faceAtlasName / clothAtlasName in "M27Assets".
            m25FaceAtlasTexture = m21Library.texture(
                named: M28MaterialRules.faceAtlasName(for: clamped.quality),
                kind: .worldAtlas,
                quality: clamped.quality,
                assetFolder: "M28Assets"
            )
            m27ClothAtlasTexture = m21Library.texture(
                named: M28MaterialRules.clothAtlasName(for: clamped.quality),
                kind: .worldAtlas,
                quality: clamped.quality,
                assetFolder: "M28Assets"
            )
            // M23: swap the PBR maps and rebuild the sky cubemap for the tier.
            m23Textures = m23Library.loadSet(quality: clamped.quality)
            m23Environment.updateQuality(clamped.quality)
            cascadeResolutions = Array(clamped.quality.shadowResolutions.prefix(clamped.quality.shadowCascadeCount))
            targetsDirty = true
        }
    }

    func setEDRHeadroom(_ value: Float) {
        edrHeadroom = value.isFinite ? min(max(value, 1.0), 4.0) : 1.0
    }

    /// Applies look inversion and sensitivity from the control settings page.
    func applyControlSettings(_ controls: ControlSettings) {
        let safe = controls.clamped()
        cameraInvertLook = safe.invertLook
        cameraLookSensitivity = safe.lookSensitivity
    }

    /// Called when the app moves to the background so progress is on disk.
    func saveProgressNow() {
        persistEconomy()
    }

    /// Releases transient GPU instance buffers on a memory warning. The next
    /// frame rebuilds them as needed, so no gameplay state is lost.
    func handleMemoryPressure() {
        for index in instanceBuffers.indices {
            instanceBuffers[index] = nil
        }
        for index in skinnedPaletteBuffers.indices {
            skinnedPaletteBuffers[index] = nil
        }
        sprayInstanceBuffer = nil
        instanceGroups.removeAll(keepingCapacity: false)
        instanceGroupKeys.removeAll(keepingCapacity: false)
        m22LodStates.removeAll(keepingCapacity: true)
        m22CullStats.reset()
        instanceDrawsBuffer.removeAll(keepingCapacity: false)
        skinnedGroupsBuffer.removeAll(keepingCapacity: false)
        pedVehicles.removeAll(keepingCapacity: false)
        driverObstacles.removeAll(keepingCapacity: false)
        policeObstacles.removeAll(keepingCapacity: false)
        audioCues.removeAll(keepingCapacity: true)
        // M19: drop cached targets, shadow maps and atlases for other tiers;
        // the active tier stays ready so the next frame does not reallocate.
        let activeKey = activeTargetKey
        targetCache = targetCache.filter { $0.key == activeKey }
        let activeQuality = settings.quality
        shadowTextureCache = shadowTextureCache.filter { $0.key == activeQuality }
        atlasTextureCache = atlasTextureCache.filter { $0.key == activeQuality }
        m21Library.dropCache()
        m23Library.dropCache()
        targetCacheWarmed = true
    }

    // MARK: - M7 pause, money, shops and missions

    /// Freezes the whole simulation while the phone or a shop panel is open.
    // MARK: - M36 UI test scenario hooks

    /// M36 UI test hook: seeds world state from launch arguments so the cloud
    /// UI test can capture deterministic district, time, weather, damage and
    /// police evidence through the real app controls. Never runs in normal use.
    func applyUITestScenario(_ options: M36LaunchOptions) {
        guard options.isUITest else { return }
        let timeMap: [String: Float] = ["day": 0.50, "sunset": 0.745, "night": 0.90, "rain": 0.90]
        let targetTime = timeMap[options.time] ?? 0.50
        testTimeOfDayOverride = targetTime
        var offset = targetTime - DayNightCycle.startOffset
        if offset < 0.0 { offset += 1.0 }
        lastElapsed = offset * DayNightCycle.cycleDuration
        switch options.time {
        case "rain":
            weatherSystem.hold(rain: 0.85, wetness: 0.95, cloud: 0.90, darkness: 0.18, wind: 0.60)
        case "night":
            weatherSystem.hold(rain: 0.0, wetness: 0.30, cloud: 0.25, darkness: 0.10, wind: 0.30)
        default:
            weatherSystem.hold(rain: 0.0, wetness: 0.08, cloud: 0.15, darkness: 0.0, wind: 0.25)
        }
        let centers: [String: SIMD2<Float>] = [
            "beach": SIMD2<Float>(-30.0, -472.0),
            "downtown": SIMD2<Float>(0.0, -96.0),
            "residential": SIMD2<Float>(-240.0, 260.0),
            "industrial": SIMD2<Float>(220.0, 80.0)
        ]
        let center = centers[options.district] ?? SIMD2<Float>(-30.0, -472.0)
        let spawnPoint = uiTestClearPoint(near: center)
        placePlayerOnStreet(spawnPoint, yaw: 0.0)
        let enterTestCar = options.inCar || options.damage > 0.0 || options.wanted >= 2 || options.roadblock
        let wantsCar = enterTestCar || options.nearCar
        if wantsCar {
            let near = spawnPoint + SIMD2<Float>(0.0, 2.5)
            if let index = carWorld.spawnParkedCar(kind: .coupe, near: near, yaw: 0.0, world: collisionWorld) {
                if enterTestCar {
                    enterCar(at: index)
                    stolenCarIndices.remove(index)
                }
                if options.damage > 0.0 {
                    let d = options.damage
                    carWorld.setDamage(index, state: VehicleDamageState(
                        damage: d, front: min(1.0, d * 1.15), rear: d * 0.35,
                        side: d * 0.40, glass: d * 0.55, engine: d * 0.60,
                        left: d * 0.35, right: d * 0.35, roof: d * 0.20
                    ))
                }
            }
        }
        if options.wanted > 0 {
            policeWorld.setWantedForTest(options.roadblock ? max(options.wanted, 6) : options.wanted)
        } else {
            policeWorld.clearWanted()
        }
        dispatchState.reset()
    }

    private func uiTestClearPoint(near center: SIMD2<Float>) -> SIMD2<Float> {
        let limit = CityPlan.worldLimit - 2.0
        let shore = CityPlan.shoreMinZ + 2.0
        if PlayerController.isPositionClear(x: center.x, z: center.y, world: collisionWorld) {
            return center
        }
        for radius in stride(from: 4.0, through: 80.0, by: 4.0) {
            for step in 0..<16 {
                let angle = Float(step) * (Float.pi * 2.0 / 16.0)
                let p = center + SIMD2<Float>(cosf(angle), sinf(angle)) * Float(radius)
                let x = min(max(p.x, -limit), limit)
                let z = min(max(p.y, shore), limit)
                if PlayerController.isPositionClear(x: x, z: z, world: collisionWorld) {
                    return SIMD2<Float>(x, z)
                }
            }
        }
        return center
    }

    func setPaused(_ value: Bool) {
        guard paused != value else { return }
        paused = value
        if paused {
            resetInputs()
            carToggleRequested = false
            hornHeld = false
            handbrakeHeld = false
            lastSimulationDeltaTime = 0.0
            hadHeliDistance = false
        } else {
            lastFrameTime = CACurrentMediaTime()
        }
    }

    // MARK: - M8 audio snapshot and cue queue

    func setHornHeld(_ held: Bool) {
        hornHeld = held
    }

    func setHandbrakeHeld(_ held: Bool) {
        handbrakeHeld = held
    }

    private func emitAudioCue(_ cue: AudioCue) {
        if audioCues.count >= Renderer.maxQueuedAudioCues {
            audioCues.removeFirst(audioCues.count - Renderer.maxQueuedAudioCues + 1)
        }
        audioCues.append(cue)
    }

    /// Bounded cue drain: at most `maxQueuedAudioCues` items per frame.
    func drainAudioCues() -> [AudioCue] {
        guard !audioCues.isEmpty else { return [] }
        let drained = audioCues
        audioCues.removeAll(keepingCapacity: true)
        return drained
    }

    func audioFrameSnapshot() -> AudioFrameSnapshot {
        var snap = AudioFrameSnapshot()
        let point: SIMD2<Float>
        let focusY: Float
        if let index = drivenCarIndex, index >= 0, index < carWorld.count {
            let state = carWorld.cars[index].state
            let speed = state.speed.isFinite ? abs(state.speed) : 0.0
            snap.inCar = true
            snap.speedMps = speed
            snap.speedKmh = speed * 3.6
            let rawThrottle = moveInput.y.isFinite ? moveInput.y : 0.0
            snap.throttle = AudioMath.clamp(rawThrottle, -1.0, 1.0)
            snap.steering = state.steering.isFinite ? state.steering : 0.0
            snap.braking = pendingExit || handbrakeHeld || state.braking
                || (snap.throttle < -0.05 && speed > 0.5)
            snap.handbrake = handbrakeHeld
            let carEffects = VehicleDamageRules.effects(for: carWorld.cars[index].damageState)
            snap.horn = hornHeld && !carEffects.hornBroken
            snap.engineClass = carWorld.cars[index].definition.engineClass
            snap.engineRunning = !carEffects.engineDead && !state.engineStalled
            snap.misfire = carEffects.misfireLevel
            snap.grounded = true
            snap.isSprinting = false
            snap.x = state.position.x
            snap.z = state.position.z
            snap.footSurface = AudioMath.surface(x: snap.x, z: snap.z)
            point = SIMD2<Float>(state.position.x, state.position.z)
            focusY = state.position.y
        } else {
            let speed = playerState.speed.isFinite ? abs(playerState.speed) : 0.0
            snap.inCar = false
            snap.speedMps = speed
            snap.speedKmh = speed * 3.6
            snap.throttle = 0.0
            snap.steering = 0.0
            snap.braking = false
            snap.handbrake = false
            snap.horn = false
            snap.grounded = playerState.grounded
            snap.isSprinting = playerState.isSprinting
            snap.x = playerState.position.x
            snap.z = playerState.position.z
            snap.footSurface = AudioMath.surface(x: snap.x, z: snap.z)
            point = SIMD2<Float>(playerState.position.x, playerState.position.z)
            focusY = playerState.position.y
        }

        // Near traffic ambience: one bounded pass over the fixed car list.
        var trafficCount = 0
        let trafficRadiusSq: Float = 42.0 * 42.0
        for car in carWorld.cars where !car.parked {
            let dx = car.state.position.x - point.x
            let dz = car.state.position.z - point.y
            if dx * dx + dz * dz <= trafficRadiusSq {
                trafficCount += 1
            }
        }
        snap.nearbyTrafficCount = min(trafficCount, 16)
        snap.nearbyPedestrianCount = pedestrians.visibleCount(near: point, radius: 28.0)
        snap.wantedStars = policeWorld.stars
        snap.policeUnitCount = policeWorld.stars > 0 ? policeWorld.activeUnitCount : 0
        let nearest = policeWorld.nearestPoliceDistance(to: point)
        snap.nearestPoliceDistance = nearest.isFinite ? nearest : 999.0

        let heli = policeWorld.helicopter
        let hdx = heli.position.x - point.x
        let hdz = heli.position.z - point.y
        let horizontal = sqrtf(hdx * hdx + hdz * hdz)
        let altitude = max(heli.position.y - focusY, 0.0)
        let distance = sqrtf(horizontal * horizontal + altitude * altitude)
        snap.helicopterActive = heli.active
        snap.helicopterDistance = (heli.active && distance.isFinite) ? distance : 999.0
        snap.helicopterOverhead = heli.active ? AudioMath.clamp01(1.0 - horizontal / 28.0) : 0.0
        let dt = lastSimulationDeltaTime
        if heli.active && hadHeliDistance && dt > 0.0001 {
            let radial = (lastHeliDistance - distance) / dt
            snap.helicopterRadialVelocity = radial.isFinite ? AudioMath.clamp(radial, -40.0, 40.0) : 0.0
        }
        if heli.active {
            lastHeliDistance = distance
            hadHeliDistance = true
        } else {
            hadHeliDistance = false
        }
        snap.missionBriefActive = missionWorld.isActive && missionWorld.briefTimer > 0.0
        snap.phoneCallActive = false
        if let def = interiorWorld.activeDefinition { snap.interiorAmbienceRaw = def.soundProfile.rawValue } else { snap.interiorAmbienceRaw = -1 }
        snap.interiorLevel = interiorWorld.phase == .inside || interiorWorld.phase == .exiting ? 1.0 : 0.0
        return snap
    }

    private func persistEconomy() {
        saveStore.save(economy.progress)
    }

    private func recordCashPopup(_ amount: Int) {
        guard amount != 0 else { return }
        cashPopupAmount = amount
        cashPopupSerial &+= 1
    }

    private func handleMissionResult(_ result: MissionResult) {
        if result.success {
            let paid = economy.completeMission(reward: result.reward)
            if paid > 0 { recordCashPopup(paid) }
        } else {
            economy.failMission()
        }
        persistEconomy()
        missionBannerTitle = result.headline
        missionBannerDetail = result.detail
        missionBannerSuccess = result.success
        missionBannerSerial &+= 1
        emitAudioCue(result.success ? .missionComplete : .missionFail)
    }

    private func handlePlayerBusted() {
        guard !playerDown.active else { return }
        let outcome = PlayerDownRules.bustedOutcome(
            cashOnHand: economy.cash, bank: economy.bank,
            stash: economy.safehouseStash, ownsSafehouse: economy.ownsSafehouse
        )
        let lost = economy.registerBust()
        guard playerDown.trigger(outcome: outcome) else { return }
        persistEconomy()
        if lost > 0 { recordCashPopup(-lost) }
        if let result = missionWorld.notifyBusted() {
            handleMissionResult(result)
        }
        playerHealth = PlayerDownRules.maxHealth
        playerArmor = 50.0
        resetInputs()
        weaponFire.cancelReload()
        pendingEnterCarIndex = nil
        enterCarProgress = 0.0
        meleeState.reset()
        emitAudioCue(.missionFail)
    }

    private func triggerWasted() {
        guard !playerDown.active else { return }
        let outcome = PlayerDownRules.wastedOutcome(
            cashOnHand: economy.cash, bank: economy.bank,
            ownsSafehouse: economy.ownsSafehouse
        )
        guard playerDown.trigger(outcome: outcome) else { return }
        if missionWorld.isActive, let result = missionWorld.abort() {
            handleMissionResult(result)
        }
        resetInputs()
        weaponFire.cancelReload()
        pendingEnterCarIndex = nil
        enterCarProgress = 0.0
        meleeState.activeMove = nil
        combatEffects.clear()
        emitAudioCue(.missionFail)
    }

    /// M17: drops every link to a driven or pending car and clears held drive
    /// inputs, so respawns, save resets and interior exits always land on foot.
    private func detachFromDrivenCar() {
        if let index = drivenCarIndex, index >= 0, index < carWorld.count {
            let car = carWorld.cars[index]
            carWorld.leaveCar(index, state: car.state)
            lastDrivenCarIndex = index
        }
        let cleanup = M17RespawnRules.cleared()
        drivenCarIndex = cleanup.drivenCarIndex
        pendingEnterCarIndex = cleanup.pendingEnterCarIndex
        pendingExit = cleanup.pendingExit
        carToggleRequested = cleanup.carToggleRequested
        hornHeld = cleanup.hornHeld
        handbrakeHeld = cleanup.handbrakeHeld
        enterCarProgress = cleanup.enterProgress
        exitDoorCarIndex = cleanup.exitDoorCarIndex
        exitDoorTimer = cleanup.exitDoorTimer
        resetInputs()
        weaponFire.cancelReload()
    }

    private func placePlayerOnStreet(_ point: SIMD2<Float>, yaw: Float) {
        detachFromDrivenCar()
        let px = point.x.isFinite ? point.x : 0.0
        let pz = point.y.isFinite ? point.y : 0.0
        let ground = collisionWorld.groundHeight(x: px, z: pz)
        playerState = PlayerController.startState()
        playerState.position = SIMD3<Float>(px, ground, pz)
        playerState.yaw = yaw.isFinite ? yaw : 0.0
        playerState.horizontalVelocity = SIMD2<Float>(0, 0)
        playerState.verticalVelocity = 0.0
        playerState.speed = 0.0
        playerState.grounded = true
        playerState.isSprinting = false
        orbitYaw = playerState.yaw
        orbitPitch = ThirdPersonCamera.defaultPitch
        cameraDistance = ThirdPersonCamera.defaultDistance
        var anim = CharacterAnimationState()
        anim.idleTime = lastElapsed
        characterAnimation = anim
        pendingEnterCarIndex = nil
        enterCarProgress = 0.0
        exitDoorCarIndex = nil
        exitDoorTimer = 0.0
        nearCarIndex = nil
    }

    private func finishRespawn() {
        let atSafehouse = playerDown.respawnAtSafehouse
        let point = atSafehouse ? PropertyCatalog.safehouseSpawn : PropertyCatalog.hospitalSpawn
        detachFromDrivenCar()
        interiorWorld.reset()
        interiorPolice.reset()
        pendingInteriorArrest = false
        policeWorld.clearWanted()
        policeWorld.endEncounter()
        lastArrestCount = policeWorld.arrestCount
        lastAudioWantedStars = 0
        playerHealth = PlayerDownRules.maxHealth
        playerArmor = 50.0
        lastPlayerDamageTime = -100.0
        layLowOutfitTimer = 0.0
        dispatchState.reset()
        weaponFire.aimHeld = false
        meleeState.reset()
        combatEffects.clear()
        hitMarkerTimer = 0.0
        pendingAttack = false
        pendingHeavy = false
        pendingReload = false
        pendingDodge = false
        var hospitalFee = 0
        if !atSafehouse {
            let due = HospitalRules.hospitalFee(cash: economy.cash, ownsSafehouse: economy.ownsSafehouse, atSafehouse: false)
            hospitalFee = economy.chargeHospitalFee(due)
            if hospitalFee > 0 {
                persistEconomy()
                recordCashPopup(-hospitalFee)
            }
        }
        placePlayerOnStreet(point, yaw: 0.0)
        let feeText = hospitalFee > 0 ? " Hospital fee $\(hospitalFee)." : ""
        postMessage(atSafehouse ? "Respawned at your safehouse. Wanted level cleared." : "Respawned at the hospital.\(feeText) Wanted level cleared.")
    }

    func startMission(_ kind: MissionKind) -> String {
        if missionWorld.isActive { return "Finish or abort the current mission first." }
        var carSpeed: Float = 0.0
        if let index = drivenCarIndex, index >= 0, index < carWorld.count {
            let speed = abs(carWorld.cars[index].state.speed)
            carSpeed = speed.isFinite ? speed : 0.0
        }
        let context = MissionPlayerContext(
            position: currentFocusPoint(),
            inCar: drivenCarIndex != nil || pendingEnterCarIndex != nil,
            carSpeed: carSpeed,
            wantedStars: policeWorld.stars,
            busted: false
        )
        guard missionWorld.start(kind, context: context) else { return "Could not start that mission." }
        emitAudioCue(.missionStart)
        return ""
    }

    func abortMission() -> String {
        if let result = missionWorld.abort() {
            handleMissionResult(result)
            return "Mission aborted."
        }
        return "No mission is active."
    }

    func buyOutfit(_ id: String) -> String {
        guard let outfit = OutfitCatalog.outfit(id: id) else { return "Outfit not found." }
        switch economy.buyOutfit(id) {
        case .purchased(let cost):
            persistEconomy()
            recordCashPopup(-cost)
            emitAudioCue(.shopPurchase)
            return "Bought \(outfit.name) for $\(cost). Now wearing it."
        case .alreadyOwned:
            return "You already own \(outfit.name)."
        case .notEnoughFunds:
            return "\(outfit.name) costs $\(outfit.price). Not enough funds."
        case .unknownItem:
            return "Outfit not found."
        }
    }

    func equipOutfit(_ id: String?) -> String {
        let previous = economy.equippedOutfit
        guard economy.equipOutfit(id) else { return "Buy that outfit first." }
        persistEconomy()
        if previous != id && policeWorld.stars > 0 {
            layLowOutfitTimer = LayLowRules.outfitBoostDuration
            let name = id.flatMap { OutfitCatalog.outfit(id: $0)?.name } ?? OutfitCatalog.defaultOutfitName
            return "Now wearing \(name). Changed clothes: laying low, stars drop faster for 30s."
        }
        if let id = id, let outfit = OutfitCatalog.outfit(id: id) {
            return "Now wearing \(outfit.name)."
        }
        return "Now wearing the \(OutfitCatalog.defaultOutfitName) look."
    }

    // MARK: - M13 weapons and ammo

    func buyWeapon(_ id: WeaponID) -> String {
        let def = WeaponCatalog.definition(for: id)
        switch economy.buyWeapon(id) {
        case .purchased(let cost):
            persistEconomy()
            recordCashPopup(-cost)
            emitAudioCue(.shopPurchase)
            return "Bought \(def.name) for $\(cost). One full magazine loaded and equipped."
        case .alreadyOwned:
            return "You already own the \(def.name)."
        case .notEnoughFunds:
            return "\(def.name) costs $\(def.price). Not enough funds."
        case .notOwned, .ammoFull, .unknownItem:
            return "That weapon is not for sale."
        }
    }

    func buyWeaponAmmo(_ id: WeaponID) -> String {
        let def = WeaponCatalog.definition(for: id)
        switch economy.buyWeaponAmmo(id) {
        case .purchased(let cost):
            persistEconomy()
            recordCashPopup(-cost)
            emitAudioCue(.shopPurchase)
            return "Bought \(def.ammoBoxAmount) rounds for the \(def.name) at $\(cost)."
        case .notOwned:
            return "Buy the \(def.name) before buying ammo."
        case .ammoFull:
            return "Your \(def.name) reserve is full."
        case .notEnoughFunds:
            return "Ammo box costs $\(def.ammoBoxPrice). Not enough funds."
        case .alreadyOwned, .unknownItem:
            return "That ammo is not for sale."
        }
    }

    func equipWeapon(_ id: WeaponID) -> String {
        guard economy.equipWeapon(id) else {
            return "Own that gun first. Palms Hardware sells it."
        }
        weaponFire.aimHeld = false
        persistEconomy()
        return id == .fists ? "Holstered firearms. Fists equipped." : "Equipped \(WeaponCatalog.definition(for: id).name)."
    }

    func reloadWeapon() -> String {
        let id = economy.equippedWeapon
        guard id.isFirearm else { return "No firearm equipped." }
        guard economy.startWeaponReload(state: &weaponFire) else {
            return "Magazine is full or there is no spare ammo."
        }
        return "Reloading \(WeaponCatalog.definition(for: id).name)."
    }

    func buyCar(_ kind: CarKind) -> String {
        guard let sale = GarageCatalog.sale(for: kind) else { return "That car is not for sale." }
        switch economy.buyCar(kind) {
        case .purchased(let cost):
            persistEconomy()
            recordCashPopup(-cost)
            emitAudioCue(.shopPurchase)
            if economy.ownsGarageSlot {
                return "Bought \(sale.name) for $\(cost). Stored in your garage slot."
            }
            return "Bought \(sale.name) for $\(cost). Use SPAWN to park it near you."
        case .alreadyOwned:
            return "You already own \(sale.name)."
        case .notEnoughFunds:
            return "\(sale.name) costs $\(sale.price). Not enough funds."
        case .unknownItem:
            return "That car is not for sale."
        }
    }

    func spawnOwnedCar(_ kind: CarKind) -> String {
        guard economy.ownsCar(kind), let sale = GarageCatalog.sale(for: kind) else {
            return "Buy this car before you spawn it."
        }
        var yaw = playerState.yaw.isFinite ? playerState.yaw : 0.0
        var point = SIMD2<Float>(playerState.position.x, playerState.position.z)
        var insideGarage = false
        if interiorWorld.active != nil {
            guard interiorWorld.active == .marisolGarage, economy.ownsGarageSlot else {
                return "Step outside to park a car."
            }
            insideGarage = true
            yaw = InteriorCatalog.marisolGarage.streetYaw
            point = ShopCatalog.garage.doorPoint
        }
        if let existing = ownedCarIndices[kind.rawValue], existing >= 0, existing < carWorld.count,
           carWorld.cars[existing].kind == kind {
            if carWorld.relocateParkedCar(existing, near: point, yaw: yaw, world: collisionWorld) {
                _ = economy.takeStoredCar(kind)
                persistEconomy()
                return insideGarage ? "\(sale.name) is parked outside Marisol Garage." : "\(sale.name) is parked nearby."
            }
            return "No clear parking spot near you."
        }
        if insideGarage {
            guard economy.takeStoredCar(kind) else {
                return "\(sale.name) is already out on the street."
            }
        } else {
            _ = economy.takeStoredCar(kind)
        }
        if let index = carWorld.spawnParkedCar(kind: kind, near: point, yaw: yaw, world: collisionWorld) {
            ownedCarIndices[kind.rawValue] = index
            persistEconomy()
            return insideGarage ? "\(sale.name) is parked outside Marisol Garage." : "\(sale.name) is parked nearby."
        }
        _ = economy.storeCarInGarage(kind)
        persistEconomy()
        return "No clear parking spot near you. Step onto open pavement."
    }

    func repairCurrentCar() -> String {
        guard let index = drivenCarIndex ?? lastDrivenCarIndex, index >= 0, index < carWorld.count else {
            return "No car to repair. Drive a car first, then come back."
        }
        guard carWorld.cars[index].damage > GarageCatalog.repairThreshold else {
            return "This car does not need a repair."
        }
        switch economy.payRepair() {
        case .purchased(let cost):
            _ = carWorld.repair(index)
            repairAnimation.start()
            persistEconomy()
            recordCashPopup(-cost)
            emitAudioCue(.shopPurchase)
            return "Repaired \(carWorld.cars[index].definition.name) for $\(cost)."
        case .notEnoughFunds:
            return "Repair costs $\(GarageCatalog.repairCost). Not enough funds."
        default:
            return "Repair could not be done."
        }
    }

    func buyPryBar() -> String {
        switch economy.buyPryBar() {
        case .purchased(let cost):
            persistEconomy()
            recordCashPopup(-cost)
            emitAudioCue(.shopPurchase)
            return "Bought a pry bar for $\(cost). Robberies now pay $\(economy.robberyTake)."
        case .alreadyOwned:
            return "You already own a pry bar."
        case .notEnoughFunds:
            return "The pry bar costs $\(HardwareCatalog.pryBarPrice). Not enough funds."
        default:
            return "Could not buy the pry bar."
        }
    }

    func robConvenienceCounter() -> String {
        guard drivenCarIndex == nil else { return "Step up to the counter on foot." }
        let point = SIMD2<Float>(playerState.position.x, playerState.position.z)
        let insideTideMart = interiorWorld.active == .tideMart && (interiorWorld.phase == .inside || interiorWorld.phase == .exiting)
        let atCounter: Bool
        if insideTideMart {
            atCounter = simd_distance(interiorWorld.localPlayer, SIMD2<Float>(-1.4, -0.95)) <= 2.3
        } else {
            atCounter = ShopCatalog.nearestShop(to: point, maxDistance: ShopCatalog.promptRange)?.id == ShopCatalog.convenience.id && interiorWorld.phase == .outside
        }
        guard atCounter else {
            return "Move up to the Tide Mart counter."
        }
        if registerCooldown > 0.0 {
            return "The register is empty. Wait \(Int(ceilf(registerCooldown))) sec."
        }
        let take = economy.recordRobbery()
        registerCooldown = RobberyRules.cooldown
        policeWorld.reportRobberyM29()
        _ = missionWorld.notifyCounterRobbed()
        persistEconomy()
        recordCashPopup(take)
        emitAudioCue(.registerRob)
        return "Took $\(take) from the register. Wanted stars raised. Lose the police!"
    }

    func deposit(_ amount: Int?) -> String {
        let requested = amount ?? economy.cash
        guard requested > 0 else { return "No cash to deposit." }
        guard economy.deposit(requested) else { return "Not enough cash on hand." }
        persistEconomy()
        return "Deposited $\(requested) into the bank."
    }

    func withdraw(_ amount: Int?) -> String {
        let requested = amount ?? economy.bank
        guard requested > 0 else { return "No bank balance to withdraw." }
        guard economy.withdraw(requested) else { return "Not enough money in the bank." }
        persistEconomy()
        return "Withdrew $\(requested) from the bank."
    }

    func resetProgress() -> String {
        _ = missionWorld.abort()
        detachFromDrivenCar()
        resetInputs()
        economy = EconomyWorld(progress: .empty)
        persistEconomy()
        ownedCarIndices.removeAll()
        lastDrivenCarIndex = nil
        registerCooldown = 0.0
        cashPickups.reset()
        cashPickupAnimationTimer = 0.0
        characterAnimation.pickupBlend = 0.0
        missionBannerTitle = ""
        missionBannerDetail = ""
        lastAudioWantedStars = 0
        lastArrestCount = 0
        hornHeld = false
        handbrakeHeld = false
        hadHeliDistance = false
        audioCues.removeAll(keepingCapacity: true)
        if interiorWorld.active != nil {
            let savedPoint = interiorWorld.savedStreetPoint
            let savedYaw = interiorWorld.savedStreetYaw
            interiorWorld.reset()
            placePlayerOnStreet(abs(savedPoint.x) + abs(savedPoint.y) > 0.01 ? savedPoint : SIMD2<Float>(-10.0, -464.0), yaw: savedYaw)
        } else {
            interiorWorld.reset()
        }
        interiorPolice.reset()
        streetEvents.reset()
        playerDown.cancel()
        pendingInteriorArrest = false
        playerHealth = PlayerDownRules.maxHealth
        playerArmor = 50.0
        lastPlayerDamageTime = -100.0
        layLowOutfitTimer = 0.0
        dispatchState.reset()
        weaponFire = WeaponFireState()
        meleeState.reset()
        combatEffects.clear()
        hitMarkerTimer = 0.0
        pendingAttack = false
        pendingHeavy = false
        pendingReload = false
        pendingDodge = false
        lastArrestCount = policeWorld.arrestCount
        lastAudioWantedStars = policeWorld.stars
        m12Message = ""
        m12MessageTimer = 0.0
        return "Save data reset. Cash, bank, outfits, cars and property are cleared."
    }

    // MARK: - M12 interactions, property, events and messages

    func postMessage(_ text: String) {
        guard !text.isEmpty else { return }
        m12Message = text
        m12MessageTimer = 3.8
    }

    /// What the USE button offers right now, from the exact player state.
    private func currentInteraction() -> (kind: M12InteractKind?, prompt: String?, shopID: String?) {
        if playerDown.active || paused { return (nil, nil, nil) }
        if interiorWorld.isInside, let def = interiorWorld.activeDefinition {
            guard let action = interiorWorld.nearestAction(to: interiorWorld.localPlayer) else {
                return (nil, nil, nil)
            }
            switch action.kind {
            case .exit:
                return (.exitInterior, action.prompt, nil)
            case .openShop:
                let shopKind = action.shopKind ?? .convenience
                if def.id == .safehouse && shopKind == .clothing {
                    return (.changingRoom, action.prompt, nil)
                }
                return (.shop(shopKind), action.prompt, ShopCatalog.shop(id: shopKind.rawValue)?.id)
            case .buyDrink:
                return (.buyDrink, action.prompt, nil)
            case .changingRoom:
                return (.changingRoom, action.prompt, nil)
            case .garageStorage:
                if economy.ownsGarageSlot {
                    return (.shop(.garage), action.prompt, ShopCatalog.garage.id)
                }
                return (.buyGarageSlot, "BUY GARAGE SLOT · $6,000", nil)
            case .saveGame:
                return (.saveGame, action.prompt, nil)
            case .stash:
                return (.stash, action.prompt, nil)
            case .watchTV:
                return (.watchTV, action.prompt, nil)
            }
        }
        guard drivenCarIndex == nil, pendingEnterCarIndex == nil else { return (nil, nil, nil) }
        let px = playerState.position.x
        let pz = playerState.position.z
        guard px.isFinite, pz.isFinite else { return (nil, nil, nil) }
        let point = SIMD2<Float>(px, pz)
        if let readyID = streetEvents.readyEventID, let event = streetEvents.event(withID: readyID) {
            let loc = StreetEventCatalog.location(for: event.kind)
            if simd_distance(event.position, point) <= loc.radius + 0.5 {
                return (.streetEvent(readyID), StreetEventCatalog.prompt(for: event.kind), nil)
            }
        }
        if interiorWorld.phase == .outside, let door = InteriorCatalog.nearestDoor(to: point) {
            if door.id == .safehouse && !economy.ownsSafehouse {
                return (.buySafehouse, "BUY SAFEHOUSE · $12,000", nil)
            }
            return (.enter(door.id), "ENTER \(door.name)", nil)
        }
        return (nil, nil, nil)
    }

    func performInteract() -> String {
        guard !playerDown.active else { return "" }
        let interaction = currentInteraction()
        guard let kind = interaction.kind else { return "" }
        switch kind {
        case .enter(let id):
            let px = playerState.position.x.isFinite ? playerState.position.x : 0.0
            let pz = playerState.position.z.isFinite ? playerState.position.z : 0.0
            guard interiorWorld.requestEnter(
                id, from: SIMD2<Float>(px, pz), streetYaw: playerState.yaw, onFoot: true
            ) else { return "You cannot enter right now." }
            moveInput = SIMD2<Float>(0, 0)
            runHeld = false
            sprintHeld = false
            jumpRequested = false
            return ""
        case .exitInterior:
            guard interiorWorld.requestExit() else { return "You cannot leave right now." }
            moveInput = SIMD2<Float>(0, 0)
            runHeld = false
            sprintHeld = false
            jumpRequested = false
            return ""
        case .buySafehouse:
            return buySafehouseProperty()
        case .buyGarageSlot:
            return buyGarageSlotProperty()
        case .buyDrink:
            return buyColdDrink()
        case .changingRoom:
            return cycleOwnedOutfit()
        case .saveGame:
            persistEconomy()
            playerHealth = min(PlayerDownRules.maxHealth, playerHealth + 25.0)
            return "Game saved at the safehouse. Health +25."
        case .stash:
            if economy.cash > 0 { return depositToStash() }
            return withdrawFromStash()
        case .watchTV:
            playerHealth = min(PlayerDownRules.maxHealth, playerHealth + 10.0)
            return "TV break. Health +10."
        case .shop, .streetEvent:
            return ""
        }
    }

    func resolveStreetEvent(id: Int, choice: StreetEventChoice) -> String {
        guard let event = streetEvents.event(withID: id) else { return "That event is over." }
        let px = playerState.position.x.isFinite ? playerState.position.x : 0.0
        let pz = playerState.position.z.isFinite ? playerState.position.z : 0.0
        let context = StreetEventContext(
            player: SIMD2<Float>(px, pz), onFoot: drivenCarIndex == nil,
            insideInterior: interiorWorld.active != nil, wantedStars: policeWorld.stars,
            nightFactor: effectiveNightFactor(at: DayNightCycle.timeOfDay(at: lastElapsed))
        )
        guard let outcome = streetEvents.resolve(eventID: id, choice: choice, context: context) else {
            return choice == .rob && event.kind == .cashVan && policeWorld.stars < 3
                ? "The cash van needs 3 stars before you can rob it."
                : "That choice is not available now."
        }
        var parts: [String] = [outcome.message]
        if outcome.cashReward > 0 {
            economy.addCash(outcome.cashReward)
            persistEconomy()
            recordCashPopup(outcome.cashReward)
            emitAudioCue(.cashPickup)
        }
        if outcome.wantedDelta > 0 {
            for _ in 0..<outcome.wantedDelta { _ = policeWorld.reportBountyCallM29() }
            emitAudioCue(.wantedStar)
        }
        if outcome.startsRace {
            let result = startMission(.streetRace)
            if !result.isEmpty { parts.append(result) }
        }
        return parts.joined(separator: " ")
    }

    func buySafehouseProperty() -> String {
        let day = PropertyCatalog.gameDay(elapsed: lastElapsed)
        switch economy.buySafehouse(gameDay: day) {
        case .purchased(let cost):
            persistEconomy()
            recordCashPopup(-cost)
            emitAudioCue(.shopPurchase)
            return "Bought the safehouse for $\(cost). It is now your spawn point and stash."
        case .alreadyOwned:
            return "You already own the safehouse."
        case .notEnoughFunds:
            return "The safehouse costs $12,000. Not enough funds."
        case .unknownItem:
            return "The safehouse cannot be bought right now."
        }
    }

    func buyGarageSlotProperty() -> String {
        let day = PropertyCatalog.gameDay(elapsed: lastElapsed)
        switch economy.buyGarageSlot(gameDay: day) {
        case .purchased(let cost):
            persistEconomy()
            recordCashPopup(-cost)
            emitAudioCue(.shopPurchase)
            return "Bought a garage slot for $\(cost). Bought cars are stored there."
        case .alreadyOwned:
            return "You already own the garage slot."
        case .notEnoughFunds:
            return "The garage slot costs $6,000. Not enough funds."
        case .unknownItem:
            return "The garage slot cannot be bought right now."
        }
    }

    func depositToStash() -> String {
        guard economy.ownsSafehouse else { return "Buy the safehouse first." }
        let moved = economy.depositToStash(nil)
        if moved > 0 {
            persistEconomy()
            recordCashPopup(-moved)
            return "Stashed $\(moved). Stash: $\(economy.safehouseStash) / $\(PropertyCatalog.stashCapacity)."
        }
        if economy.cash <= 0 { return "No cash on hand to stash." }
        return "The stash is full ($\(PropertyCatalog.stashCapacity))."
    }

    func withdrawFromStash() -> String {
        guard economy.ownsSafehouse else { return "Buy the safehouse first." }
        let moved = economy.withdrawFromStash(nil)
        if moved > 0 {
            persistEconomy()
            recordCashPopup(moved)
            return "Took $\(moved) from the stash."
        }
        return "The stash is empty."
    }

    private func cycleOwnedOutfit() -> String {
        let ids = economy.ownedOutfitIDs()
        let order: [String?] = [nil] + ids.map { Optional($0) }
        let current = economy.equippedOutfit
        let index = order.firstIndex(of: current) ?? 0
        let next = order[(index + 1) % order.count]
        guard economy.equipOutfit(next) else { return "Buy an outfit at LUNA first." }
        persistEconomy()
        if let id = next, let outfit = OutfitCatalog.outfit(id: id) {
            return "Now wearing \(outfit.name)."
        }
        return "Now wearing the \(OutfitCatalog.defaultOutfitName) look."
    }

    private func buyColdDrink() -> String {
        guard economy.totalFunds >= 5 else { return "A cold drink costs $5. Not enough funds." }
        guard playerHealth < PlayerDownRules.maxHealth - 0.5 else { return "Health is already full." }
        guard economy.debit(5) else { return "A cold drink costs $5. Not enough funds." }
        playerHealth = min(PlayerDownRules.maxHealth, playerHealth + 35.0)
        persistEconomy()
        recordCashPopup(-5)
        emitAudioCue(.shopPurchase)
        return "Cold drink: health +35."
    }

    // MARK: - Player input and world snapshot

    func setMoveInput(_ vector: SIMD2<Float>) {
        moveInput = vector
    }

    func setRunHeld(_ held: Bool) {
        runHeld = held
    }

    func setSprintHeld(_ held: Bool) {
        sprintHeld = held
    }

    func requestJump() {
        jumpRequested = true
    }

    // M13 combat controls. Inputs are queued and consumed in the simulation
    // step so pausing or opening the phone never loses or double-fires them.
    func requestAttack(heavy: Bool = false) {
        pendingAttack = true
        pendingHeavy = heavy
    }

    func requestReload() {
        pendingReload = true
    }

    func requestDodge() {
        pendingDodge = true
    }

    func setAimHeld(_ held: Bool) {
        weaponFire.aimHeld = held && economy.equippedWeapon.isFirearm
    }

    /// M14 shoulder swap: moves the third-person camera to the other shoulder.
    func toggleShoulder() {
        cameraShoulderLeft.toggle()
        m14ViewModelState.shoulderLeft = cameraShoulderLeft
    }

    /// GET IN / GET OUT button. Entering uses the nearest stopped car. Getting
    /// out brakes the car to a stop first, then places the player on a safe side.
    func requestCarToggle() {
        carToggleRequested = true
    }

    func addCameraOrbit(deltaX: Float, deltaY: Float) {
        guard deltaX.isFinite, deltaY.isFinite else { return }
        let sensitivity = cameraLookSensitivity.isFinite
            ? min(max(cameraLookSensitivity, ControlSettings.lookSensitivityRange.lowerBound), ControlSettings.lookSensitivityRange.upperBound)
            : 1.0
        let dx = deltaX * sensitivity
        let dy = deltaY * sensitivity * (cameraInvertLook ? -1.0 : 1.0)
        if drivenCarIndex != nil {
            chaseCamera = ChaseCamera.rotated(chaseCamera, dragX: dx, dragY: dy)
            lastCameraDragTime = CACurrentMediaTime()
            return
        }
        orbitYaw = PlayerController.wrapAngle(orbitYaw - dx * 0.0052)
        orbitPitch = min(
            max(orbitPitch - dy * 0.0040, ThirdPersonCamera.minPitch),
            ThirdPersonCamera.maxPitch
        )
    }

    func adjustCameraZoom(byScale scale: Float) {
        guard scale.isFinite, scale > 0.05 else { return }
        if drivenCarIndex != nil {
            chaseCamera = ChaseCamera.zoomed(chaseCamera, scale: scale)
            return
        }
        cameraDistance = ThirdPersonCamera.clampedDistance(cameraDistance / scale)
    }

    func resetInputs() {
        moveInput = SIMD2<Float>(0, 0)
        runHeld = false
        sprintHeld = false
        jumpRequested = false
        pendingAttack = false
        pendingHeavy = false
        pendingReload = false
        pendingDodge = false
        // M17: also drop held drive controls and pending car toggles so touches
        // that were down when the game paused or the lead left a car cannot stick.
        hornHeld = false
        handbrakeHeld = false
        carToggleRequested = false
        pendingExit = false
        weaponFire.aimHeld = false
    }

    private func currentFocusPoint() -> SIMD2<Float> {
        if let index = drivenCarIndex, index >= 0, index < carWorld.count {
            let carPos = carWorld.cars[index].state.position
            return SIMD2<Float>(carPos.x.isFinite ? carPos.x : 0.0, carPos.z.isFinite ? carPos.z : 0.0)
        }
        let p = playerState.position
        return SIMD2<Float>(p.x.isFinite ? p.x : 0.0, p.z.isFinite ? p.z : 0.0)
    }

    func worldSnapshot() -> WorldStats {
        let streamBytes = cityStreamer.streamedBytes
        let gpuBytes = max(device.currentAllocatedSize, 0)
        let totalBytes = UInt64(gpuBytes) &+ UInt64(max(streamBytes, 0))
        let time = DayNightCycle.timeOfDay(at: lastElapsed)
        var playerX = playerState.position.x
        var playerY = playerState.position.y
        var playerZ = playerState.position.z
        var playerYaw = playerState.yaw
        var inCar = false
        var carName = ""
        var carSpeedKmh: Float = 0.0
        if let index = drivenCarIndex, index >= 0, index < carWorld.count {
            let car = carWorld.cars[index]
            playerX = car.state.position.x
            playerY = car.state.position.y + 1.0
            playerZ = car.state.position.z
            playerYaw = car.state.yaw
            inCar = true
            carName = car.definition.name
            carSpeedKmh = VehiclePhysics.speedKmh(car.state.speed)
        }
        let interaction = currentInteraction()
        let interiorDef = interiorWorld.activeDefinition
        if let def = interiorDef {
            // The map and minimap keep showing the street door while inside.
            playerX = def.streetDoor.x
            playerZ = def.streetDoor.y
            playerY = 0.0
            playerYaw = interiorWorld.savedStreetYaw
        }
        var fadeTitle = interiorDef?.name ?? ""
        if interiorWorld.phase == .entering {
            fadeTitle = InteriorCatalog.nearestDoor(to: SIMD2<Float>(playerState.position.x, playerState.position.z))?.name ?? "ENTERING"
        }
        let readyEvent = streetEvents.readyEventID.flatMap { streetEvents.event(withID: $0) }
        let isDown = playerDown.active
        let equippedWeapon = economy.equippedWeapon
        let weaponDef = WeaponCatalog.definition(for: equippedWeapon)
        let weaponHud: [WeaponHudState] = WeaponCatalog.forSale.map { def in
            let owned = economy.loadout.owns(def.id)
            return WeaponHudState(
                id: def.id, name: def.name, owned: owned, equipped: economy.loadout.equipped == def.id,
                magazine: economy.loadout.magazine(for: def.id),
                reserve: economy.loadout.reserve(for: def.id),
                price: def.price, ammoBoxPrice: def.ammoBoxPrice,
                ammoBoxAmount: def.ammoBoxAmount,
                ammoText: economy.loadout.ammoText(for: def.id)
            )
        }
        let reloadProgress: Float
        if weaponFire.isReloading && weaponFire.reloadWeapon == equippedWeapon {
            reloadProgress = min(max(1.0 - weaponFire.reloadTimer / max(weaponDef.reloadTime, 0.01), 0.0), 1.0)
        } else {
            reloadProgress = 0.0
        }
        let layLowActive = LayLowRules.decayMultiplier(
            inOwnedSafehouse: interiorWorld.active == .safehouse && economy.ownsSafehouse,
            outfitBoostActive: layLowOutfitTimer > 0.0
        ) > 1.0
        var nearCarName: String? = nil
        if !inCar {
            if let near = carWorld.nearestCar(
                to: SIMD2<Float>(playerState.position.x, playerState.position.z),
                excluding: nil,
                requireStopped: true
            ) {
                nearCarName = carWorld.cars[near].definition.name
            }
        }
        let repairIndex = drivenCarIndex ?? lastDrivenCarIndex
        var garageCarName: String? = nil
        var carDamage: Float = 0.0
        var carDamageZones = M29DamageZones()
        var yourCarPosition: SIMD2<Float>? = nil
        var yourCarYaw: Float = 0.0
        if let index = repairIndex, index >= 0, index < carWorld.count {
            garageCarName = carWorld.cars[index].definition.name
            carDamage = carWorld.cars[index].damage
            carDamageZones = M29DamageZones(state: carWorld.cars[index].damageState)
            let carPos = carWorld.cars[index].state.position
            if carPos.x.isFinite && carPos.z.isFinite {
                yourCarPosition = SIMD2<Float>(carPos.x, carPos.z)
            }
            yourCarYaw = carWorld.cars[index].state.yaw
        }
        return WorldStats(
            chunkCount: cityStreamer.loadedCount,
            totalChunks: cityStreamer.totalChunkCount,
            streamedBytes: streamBytes,
            memoryBytes: totalBytes,
            drawCalls: lastDrawCalls,
            triangleCount: lastTriangleCount,
            playerX: playerX,
            playerY: playerY,
            playerZ: playerZ,
            playerYaw: playerYaw,
            stamina: playerState.stamina,
            speed: playerState.speed,
            isSprinting: playerState.isSprinting,
            timeOfDay: time,
            nightFactor: effectiveNightFactor(at: time),
            clockText: DayNightCycle.clockText(at: lastElapsed),
            inCar: inCar,
            carName: carName,
            carSpeedKmh: carSpeedKmh,
            nearCarName: nearCarName,
            carMarkers: carWorld.markers(drivenCarIndex: drivenCarIndex),
            wantedStars: policeWorld.stars,
            policeUnits: policeWorld.activeUnitCount + (policeWorld.helicopter.active ? 1 : 0) + policeWorld.activeOfficerCount,
            policePositions: policeWorld.unitPositions,
            heatScore: policeWorld.heatScore,
            pedestrianCount: pedestrians.visibleCount(near: SIMD2<Float>(playerX, playerZ), radius: 70.0),
            arrestFlash: policeWorld.arrestFlash,
            spikeFlash: spikeFlashTimer,
            cash: economy.cash,
            bank: economy.bank,
            equippedOutfit: economy.equippedOutfit,
            ownedOutfits: economy.ownedOutfitIDs(),
            ownedCars: economy.ownedCarKinds(),
            hasPryBar: economy.hasPryBar,
            totalEarned: economy.totalEarned,
            totalSpent: economy.totalSpent,
            completedMissions: economy.completedMissions,
            failedMissions: economy.failedMissions,
            busts: economy.busts,
            robberies: economy.robberies,
            nearShopID: interaction.shopID,
            nearShopPrompt: interaction.prompt,
            storeCooldown: registerCooldown,
            missionActiveKind: missionWorld.activeKind,
            missionStage: missionWorld.stage,
            missionObjective: missionWorld.objective,
            missionBrief: missionWorld.activeKind?.brief ?? "",
            missionBriefTimer: missionWorld.briefTimer,
            missionTimeRemaining: missionWorld.timeRemaining,
            missionTimeLimit: missionWorld.timeLimit,
            missionMarker: missionWorld.marker,
            missionMapMarkers: missionWorld.mapMarkers,
            taxiPassengerAboard: missionWorld.taxiPassengerAboard,
            packageCollected: missionWorld.packageCollected,
            missionRivalActive: missionWorld.rival.active && !missionWorld.rival.finished,
            missionRivalPosition: missionWorld.rival.position,
            missionRivalYaw: missionWorld.rival.yaw,
            missionBannerTitle: missionBannerTitle,
            missionBannerDetail: missionBannerDetail,
            missionBannerSerial: missionBannerSerial,
            missionBannerSuccess: missionBannerSuccess,
            cashPopupSerial: cashPopupSerial,
            cashPopupAmount: cashPopupAmount,
            garageCarName: garageCarName,
            carDamage: carDamage,
            carDamageZones: carDamageZones,
            yourCarPosition: yourCarPosition,
            yourCarYaw: yourCarYaw,
            interactKind: interaction.kind,
            interiorActiveID: interiorWorld.active,
            interiorName: interiorDef?.name ?? "",
            interiorPhase: interiorWorld.phase,
            interiorFadeAlpha: interiorWorld.fadeAlpha,
            interiorFadeTitle: fadeTitle,
            interiorSoundTitle: interiorDef?.soundProfile.title ?? "",
            playerHealth: playerHealth,
            playerArmor: playerArmor,
            playerDownActive: isDown,
            playerDownKind: playerDown.kind,
            playerDownTitle: playerDown.titleText,
            playerDownSubtitle: playerDown.subtitleText,
            playerDownDetail: playerDown.detailText,
            playerDownRemaining: playerDown.remaining,
            playerDownFraction: playerDown.fraction,
            playerDownSerial: playerDown.serial,
            playerDownLostCash: playerDown.lostCash,
            m12Message: m12Message,
            readyEventID: readyEvent?.id,
            readyEventKind: readyEvent?.kind,
            readyEventTitle: readyEvent.map { StreetEventCatalog.location(for: $0.kind).title } ?? "",
            readyEventBody: readyEvent.map { StreetEventCatalog.body(for: $0.kind) } ?? "",
            readyEventChoices: readyEvent.map { StreetEventCatalog.allowedChoices(for: $0.kind) } ?? [],
            ownsSafehouse: economy.ownsSafehouse,
            ownsGarageSlot: economy.ownsGarageSlot,
            storedCars: economy.storedCarKinds(),
            safehouseStash: economy.safehouseStash,
            weeklyUpkeep: economy.weeklyUpkeep,
            currentGameDay: PropertyCatalog.gameDay(elapsed: lastElapsed),
            nextUpkeepDay: economy.nextUpkeepDay,
            lastUpkeepDay: economy.lastUpkeepDay,
            lastUpkeepAmount: economy.lastUpkeepAmount,
            lastUpkeepClock: economy.lastUpkeepClock,
            lastUpkeepMissed: economy.lastUpkeepMissed,
            upkeepPaidTotal: economy.upkeepPaidTotal,
            m12MapMarkers: M12MapRules.markers(
                ownsSafehouse: economy.ownsSafehouse,
                ownsGarageSlot: economy.ownsGarageSlot,
                activeInterior: interiorWorld.active,
                missionMarkers: missionWorld.mapMarkers,
                streetEvents: streetEvents.events
            ),
            m13EquippedWeapon: equippedWeapon,
            m13Weapons: weaponHud,
            m13CrosshairVisible: !inCar && !isDown && equippedWeapon.isFirearm,
            m13CrosshairSpread: WeaponRules.spreadDegrees(weapon: weaponDef, aiming: weaponFire.aimHeld, state: weaponFire),
            m13AimActive: weaponFire.aimHeld && equippedWeapon.isFirearm,
            m13ReloadProgress: reloadProgress,
            m13MeleeCombo: meleeState.comboStep,
            m13MeleeStamina: meleeState.stamina,
            m13HitMarker: hitMarkerTimer,
            m13LayLow: layLowActive,
            m13KillHeat: policeWorld.killHeatTimer > 0.0,
            m14PlayerView: m14ViewModelState,
            m14ShoulderLeft: cameraShoulderLeft
        )
    }

    /// Cycle mode follows the clock; static M1/M2 presets use fixed emissive
    /// factors so Night turns city lights on and Sunset keeps them off.
    private func effectiveNightFactor(at time: Float) -> Float {
        if settings.sky == .cycle {
            return DayNightCycle.nightFactor(atTime: time)
        }
        return settings.sky.staticLightsOnFactor
    }

    private func buildInstanceDraws(
        into draws: inout [InstanceDraw],
        nightFactor: Float, focus: SIMD2<Float>, weather: WeatherSnapshot,
        frustum: M22Frustum?, cameraPosition: SIMD3<Float>
    ) {
        frameBudget.resetFrame()
        m22CullStats.reset()
        frameDamagePieces = 0
        m14ContactShadowCount = 0
        skinnedBudgetCount = 0
        for style in 0..<M9ArchetypeCatalog.styleCount {
            skinnedPalettes[style].removeAll(keepingCapacity: true)
            skinnedTints[style].removeAll(keepingCapacity: true)
            skinnedCounts[style] = 0
        }
        sprayMatrices.removeAll(keepingCapacity: true)
        // M18: reuse the prototype dictionary and every inner matrix array.
        var grouped: [Int: [simd_float4x4]] = [:]
        swap(&grouped, &instanceGroups)
        for key in instanceGroupKeys {
            grouped[key]?.removeAll(keepingCapacity: true)
        }
        if interiorWorld.active != nil {
            // Only the active room is drawn. No city chunk, traffic, crowd or
            // street prop enters the batch while the player is inside.
            appendInteriorDraws(into: &grouped, nightFactor: nightFactor)
            appendInteriorSkinnedCharacters(into: &grouped)
        } else {
            // M9 distance LOD and graphics tier gates: Low drops decals and fine
            // facade props and shortens the small-detail range.
            let quality = settings.quality
            let lodRange = quality.propDetailRange
            let lodRangeSq = lodRange * lodRange
            let decalStart = CityProto.decalCrosswalk
            let decalEnd = CityProto.decalStain
            let fineStart = CityProto.propACUnit
            let fineEnd = CityProto.propNeonTube
            let m14Start = CityProto.m14PropBase
            let m14End = CityProto.m14PropBase + CityProto.m14PropCount - 1
            var decalCount = 0
            var finePropCount = 0
            var m14PropCount = 0
            var m14PerKind = [Int](repeating: 0, count: M14PropCatalog.count)
            let m22PropCap = M22CullRules.maxM22PropsPerChunk(for: quality)
            let m22FoamCap = M22CullRules.maxFoamStrips(for: quality)
            cityStreamer.forEachLoadedChunk { chunkSpec in
                m22CullStats.chunksTested += 1
                if let f = frustum {
                    let chunkMin = SIMD3<Float>(chunkSpec.center.x - 75.0, -1.0, chunkSpec.center.y - 75.0)
                    let chunkMax = SIMD3<Float>(chunkSpec.center.x + 75.0, 64.0, chunkSpec.center.y + 75.0)
                    if !f.containsAABB(min: chunkMin, max: chunkMax) {
                        m22CullStats.chunksCulled += 1
                        return
                    }
                }
                let chunkLinear = chunkSpec.coord.row * CityPlan.chunkCount + chunkSpec.coord.col
                var m22ChunkProps = 0
                var m22ChunkFoam = 0
                for (instanceIndex, inst) in chunkSpec.instances.enumerated() {
                    let proto = inst.prototype
                    guard proto >= 0, proto < prototypeMeshes.count,
                          prototypeMeshes[proto] != nil else { continue }
                    let isM22Prop = proto >= CityProto.m22Base
                    let origin = inst.transform.columns.3
                    if isM22Prop && proto == CityProto.m22FoamStrip && m22ChunkFoam >= m22FoamCap { continue }
                    if isM22Prop && proto != CityProto.m22SeaWall && proto != CityProto.m22FoamStrip
                        && m22ChunkProps >= m22PropCap { continue }
                    if M22CullRules.isPerInstanceCullable(proto) {
                        let radius = M22CullRules.boundsRadius(for: proto)
                        let cullDistanceSq: Float?
                        if isM22Prop {
                            let range = M22PropCatalog.cullDistance(forPrototype: proto) + radius
                            cullDistanceSq = range * range
                        } else {
                            cullDistanceSq = nil
                        }
                        m22CullStats.instancesTested += 1
                        let center = SIMD3<Float>(origin.x, origin.y + min(radius, 2.0), origin.z)
                        if M22CullRules.shouldCullInstance(
                            frustum: frustum, center: center, radius: radius,
                            maxDistanceSq: cullDistanceSq, focus: focus
                        ) {
                            m22CullStats.instancesCulled += 1
                            continue
                        }
                    }
                    let isDecal = proto >= decalStart && proto <= decalEnd
                    let isFineProp = proto >= fineStart && proto <= fineEnd
                    let isM14Prop = proto >= m14Start && proto <= m14End
                    if isDecal && (!quality.supportsDecals || decalCount >= M9PrototypeBudget.maxDecalInstancesPerFrame) { continue }
                    if isFineProp && (!quality.supportsFineProps || finePropCount >= M9PrototypeBudget.maxFinePropInstancesPerFrame) { continue }
                    if isM14Prop {
                        let kindIndex = proto - m14Start
                        guard kindIndex >= 0, kindIndex < M14PropCatalog.specs.count else { continue }
                        let propSpec = M14PropCatalog.specs[kindIndex]
                        if propSpec.kind == .contactShadow { continue }
                        if quality.tier == .low && propSpec.isSmallDetail { continue }
                        let dx = origin.x - focus.x
                        let dz = origin.z - focus.y
                        let range = propSpec.cullDistance * (quality.tier == .high ? 1.0 : 0.82)
                        if dx * dx + dz * dz > range * range { continue }
                        if m14PropCount >= M14PropCatalog.maxNewPropInstancesPerFrame { continue }
                        if m14PerKind[kindIndex] >= propSpec.maxPerFrame { continue }
                        m14PerKind[kindIndex] += 1
                        m14PropCount += 1
                        grouped[proto, default: []].append(inst.transform)
                        continue
                    }
                    if CityProto.isSmallDetail(proto) {
                        let dx = origin.x - focus.x
                        let dz = origin.z - focus.y
                        if dx * dx + dz * dz > lodRangeSq { continue }
                    }
                    if isM22Prop && proto != CityProto.m22SeaWall {
                        if proto == CityProto.m22FoamStrip {
                            m22ChunkFoam += 1
                        } else {
                            m22ChunkProps += 1
                        }
                    }
                    var drawProto = proto
                    if M22LodRules.isLodEligible(proto) {
                        let cdx = origin.x - cameraPosition.x
                        let cdz = origin.z - cameraPosition.z
                        let camDistSq = cdx * cdx + cdz * cdz
                        let stateKey = (chunkLinear << 16) | (instanceIndex & 0xFFFF)
                        let current = m22LodStates[stateKey] ?? .full
                        let next = M22LodRules.level(distanceSq: camDistSq, current: current, quality: quality)
                        m22LodStates[stateKey] = next
                        switch next {
                        case .full: m22CullStats.lodFull += 1
                        case .mid: m22CullStats.lodMid += 1
                        case .far: m22CullStats.lodFar += 1
                        }
                        let variant = M22LodRules.variant(basePrototype: proto, level: next)
                        if variant >= 0, variant < prototypeMeshes.count, prototypeMeshes[variant] != nil {
                            drawProto = variant
                        }
                    }
                    if isDecal { decalCount += 1 }
                    if isFineProp { finePropCount += 1 }
                    grouped[drawProto, default: []].append(inst.transform)
                }
            }
            frameBudget.addDecals(decalCount)
            frameBudget.addFineProps(finePropCount)
            appendSkinnedCharacters(into: &grouped, focus: focus)
            appendCarDraws(into: &grouped, nightFactor: nightFactor, weather: weather, focus: focus)
            appendPoliceDraws(into: &grouped, nightFactor: nightFactor, focus: focus)
            appendM7Draws(into: &grouped, nightFactor: nightFactor, focus: focus)
            appendM13EffectDraws(into: &grouped, focus: focus)
            appendSprayMatrices(weather: weather)
        }
        // M34: convert pooled smoke placements into soft billboard puffs for
        // this frame, replacing the old opaque smoke mesh draw.
        m34SmokePuffs.removeAll(keepingCapacity: true)
        if let smokeMatrices = grouped[CityProto.m11Smoke], !smokeMatrices.isEmpty {
            for (i, matrix) in smokeMatrices.prefix(8).enumerated() {
                let origin = SIMD3<Float>(matrix.columns.3.x, matrix.columns.3.y, matrix.columns.3.z)
                let kind: M33SmokeKind = (i % 2 == 0) ? .engine : .crash
                m34SmokePuffs.append(contentsOf: M34SmokeRules.puffs(kind: kind, origin: origin, time: lastElapsed, seed: i))
            }
        }
        if m34SmokePuffs.count > 120 {
            m34SmokePuffs = Array(m34SmokePuffs.prefix(120))
        }
        grouped[CityProto.m11Smoke] = []
        draws.removeAll(keepingCapacity: true)
        // M22: deterministic prototype order without sorting dictionary keys.
        instanceGroupKeys.removeAll(keepingCapacity: true)
        for proto in 0..<prototypeMeshes.count {
            if let matrices = grouped[proto], !matrices.isEmpty {
                instanceGroupKeys.append(proto)
            }
        }
        for proto in instanceGroupKeys {
            guard proto >= 0, proto < prototypeMeshes.count, proto < instanceBuffers.count,
                  prototypeMeshes[proto] != nil,
                  let matrices = grouped[proto], !matrices.isEmpty else { continue }
            let length = matrices.count * MemoryLayout<simd_float4x4>.stride
            guard length > 0 else { continue }
            var chosen: MTLBuffer?
            if let existing = instanceBuffers[proto], existing.length >= length {
                chosen = existing
            } else if let created = device.makeBuffer(length: length, options: .storageModeShared) {
                created.label = "City Instances \(proto)"
                instanceBuffers[proto] = created
                chosen = created
            }
            guard let buffer = chosen else { continue }
            matrices.withUnsafeBufferPointer { pointer in
                guard let base = pointer.baseAddress else { return }
                buffer.contents().copyMemory(from: UnsafeRawPointer(base), byteCount: length)
            }
            draws.append(InstanceDraw(prototype: proto, count: matrices.count, buffer: buffer))
        }
        swap(&grouped, &instanceGroups)
    }

    /// Adds every car body, wheels, lamps, pooled damage detail, skid marks,
    /// smoke, splashes and repair sparks to the instance batch. Parked cars
    /// keep their lights off. Damage detail is capped per frame and skipped
    /// on distant cars by distance tier.
    private func appendCarDraws(into grouped: inout [Int: [simd_float4x4]], nightFactor: Float, weather: WeatherSnapshot, focus: SIMD2<Float>) {
        let lightsOn = nightFactor > 0.35
        let quality = settings.quality
        let blinkOn = sinf(lastElapsed * 9.0) > 0.0
        var damagePiecesThisFrame = 0
        var exhaustDrawn = 0
        // M34: damaged cars use deformed body/roof prototypes and skip the old
        // pasted m11Dent patches so dents show shading from geometry.
        var suppressDentOverlays = false
        let maxParkedCars = M22CullRules.maxVisibleParkedCars(for: quality)
        var parkedDrawn = 0

        func addDamage(_ proto: Int, _ matrix: simd_float4x4) {
            if proto == CityProto.m11Dent && suppressDentOverlays { return }
            guard damagePiecesThisFrame < M11DamageBudget.maxPiecesPerFrame else { return }
            grouped[proto, default: []].append(matrix)
            damagePiecesThisFrame += 1
        }

        for (index, car) in carWorld.cars.enumerated() {
            if car.parked {
                // M22 parked cars sleep: no lamps, damage, wheels or exhaust.
                if parkedDrawn >= maxParkedCars { continue }
                parkedDrawn += 1
            }
            let def = car.definition
            let state = car.state
            let damage = car.damageState
            let effects = VehicleDamageRules.effects(for: damage)
            let carDx = state.position.x - focus.x
            let carDz = state.position.z - focus.y
            let carDistanceSq = carDx * carDx + carDz * carDz
            let carLod = M22LodRules.level(distanceSq: carDistanceSq, current: .full, quality: quality)
            let dentVariant = M34DamagedVariant.variant(for: damage)
            suppressDentOverlays = dentVariant != .none && !car.parked
            let baseBodyProto: Int
            if !car.parked, let damagedProto = CityProto.damagedCar(kindIndex: car.kind.rawValue, variant: dentVariant) {
                baseBodyProto = damagedProto
            } else {
                baseBodyProto = CityProto.car(kindIndex: car.kind.rawValue)
            }
            let bodyProto = M22LodRules.variant(basePrototype: baseBodyProto, level: carLod)
            let isDriven = drivenCarIndex != nil && drivenCarIndex == index
            var body = VehiclePhysics.bodyTransform(state: state, definition: def)
            if isDriven {
                let idleShake = M16CarEffects.engineIdleShake(
                    time: lastElapsed, rpm: state.rpm, speed: state.speed
                )
                if abs(idleShake) > 0.00001 {
                    body = body * VehiclePhysics.localMatrix(
                        x: 0.0, y: idleShake, z: 0.0, scaleX: 1.0, scaleY: 1.0, scaleZ: 1.0
                    )
                }
            }
            grouped[bodyProto, default: []].append(body)
            addM14ContactShadow(
                into: &grouped, x: state.position.x, z: state.position.z,
                groundY: collisionWorld.groundHeight(x: state.position.x, z: state.position.z),
                yaw: state.yaw, width: def.halfWidth * 2.15, length: def.halfLength * 2.05, focus: focus
            )
            // Parked cars sleep after their body; far traffic keeps only the
            // light silhouette and its contact shadow.
            if car.parked || carLod == .far { continue }

            let bodyHalfW = def.halfWidth * 0.86
            // M30: wheels sit flush in the arches; wider SUV tyres.
            // M28 history marker: bodyHalfW - 0.02 - wheelWidth * 0.5
            // M31: shared wheel fit rules keep the tyre flush with the flare
            // and clear of the arch on every car kind.
            let wheelWidth = M31VehicleCraft.wheelWidth(for: car.kind)
            let wheelX = M32BodyCraft.wheelTrackX(def: def, kind: car.kind)
            let axleZ = def.wheelbase * 0.5
            let wobble = state.wheelWobble.isFinite ? state.wheelWobble : 0.0
            if def.isMotorcycle {
                for sz in [Float(-1.0), Float(1.0)] {
                    let wob = wobble > 0.0 ? sinf(lastElapsed * 31.0 + sz * 2.0) * wobble * 0.5 : 0.0
                    let wheel = VehiclePhysics.wheelMatrix(
                        x: 0.0, y: def.wheelRadius + abs(wob), z: sz * axleZ,
                        width: wheelWidth, radius: def.wheelRadius, spin: state.wheelSpin + wob,
                        steer: sz > 0.0 ? M16CarEffects.wheelSteerAngle(steering: state.steering) : 0.0
                    )
                    grouped[CityProto.carWheel, default: []].append(body * wheel)
                }
            } else {
                for sx in [Float(-1.0), Float(1.0)] {
                    for sz in [Float(-1.0), Float(1.0)] {
                        let wob = wobble > 0.0 ? sinf(lastElapsed * 29.0 + sx * 1.7 + sz * 2.3) * wobble * 0.35 : 0.0
                        let wheel = VehiclePhysics.wheelMatrix(
                            x: sx * wheelX + wob * 0.5, y: def.wheelRadius + abs(wob) * 0.4, z: sz * axleZ,
                            width: wheelWidth, radius: def.wheelRadius, spin: state.wheelSpin + wob,
                            steer: sz > 0.0 ? M16CarEffects.wheelSteerAngle(steering: state.steering) : 0.0
                        )
                        grouped[CityProto.carWheel, default: []].append(body * wheel)
                    }
                }
            }

            // Lamps: driven car and moving traffic only.
            let isLit = isDriven || !car.parked
            let lampX = bodyHalfW * 0.66
            let lampZ = def.halfLength - 0.20
            let reversing = isDriven && M16CarEffects.reverseLightOn(gear: state.gear, speed: state.speed)
            let brakeLit = M16CarEffects.brakeLightOn(braking: state.braking, speed: state.speed)
            let m21Brake = M21VehicleRules.brakeLightIntensity(
                braking: state.braking, speed: state.speed, nightFactor: nightFactor
            )
            let m21HeadGlow = M21VehicleRules.headlightGlowRadius(nightFactor: nightFactor)
            if isLit {
                for sx in [Float(-1.0), Float(1.0)] {
                    if !effects.lightsBroken {
                        let headLocal = VehiclePhysics.localMatrix(
                            x: sx * lampX, y: def.headlightY, z: lampZ,
                            scaleX: def.isMotorcycle ? 0.18 : 0.36,
                            scaleY: def.isMotorcycle ? 0.12 : 0.16,
                            scaleZ: 0.10
                        )
                        grouped[CityProto.headlight, default: []].append(body * headLocal)
                        if lightsOn {
                            let haloLocal = VehiclePhysics.localMatrix(
                                x: sx * lampX, y: def.headlightY, z: lampZ + 0.025,
                                scaleX: (def.isMotorcycle ? 0.18 : 0.36) * (1.0 + 0.55 * m21HeadGlow),
                                scaleY: (def.isMotorcycle ? 0.12 : 0.16) * (1.0 + 0.55 * m21HeadGlow),
                                scaleZ: 0.055
                            )
                            grouped[CityProto.headlight, default: []].append(body * haloLocal)
                        }
                    }
                    if !effects.rearLightsBroken {
                        let tailLocal = VehiclePhysics.localMatrix(
                            x: sx * lampX, y: def.taillightY, z: -lampZ,
                            scaleX: def.isMotorcycle ? 0.20 : 0.42,
                            scaleY: def.isMotorcycle ? 0.11 : 0.14,
                            scaleZ: 0.09
                        )
                        grouped[CityProto.taillight, default: []].append(body * tailLocal)
                        if brakeLit {
                            let brakeLocal = VehiclePhysics.localMatrix(
                                x: sx * lampX, y: def.taillightY, z: -(lampZ + 0.015),
                                scaleX: def.isMotorcycle ? 0.22 : 0.47,
                                scaleY: def.isMotorcycle ? 0.12 : 0.17,
                                scaleZ: 0.10
                            )
                            grouped[CityProto.brakeLight, default: []].append(body * brakeLocal)
                            if m21Brake > 0.01 {
                                let haloLocal = VehiclePhysics.localMatrix(
                                    x: sx * lampX, y: def.taillightY, z: -(lampZ + 0.04),
                                    scaleX: (def.isMotorcycle ? 0.22 : 0.47) * (1.0 + 0.30 * min(m21Brake, 1.6)),
                                    scaleY: (def.isMotorcycle ? 0.12 : 0.17) * (1.0 + 0.30 * min(m21Brake, 1.6)),
                                    scaleZ: 0.06
                                )
                                grouped[CityProto.brakeLight, default: []].append(body * haloLocal)
                            }
                        }
                        if reversing {
                            let reverseLocal = VehiclePhysics.localMatrix(
                                x: sx * lampX * 0.82, y: def.taillightY - 0.015, z: -(lampZ + 0.03),
                                scaleX: 0.15, scaleY: 0.11, scaleZ: 0.05
                            )
                            grouped[CityProto.m11ReverseLamp, default: []].append(body * reverseLocal)
                        }
                    }
                }
                if lightsOn && !effects.lightsBroken {
                    let beamBase = CityPlan.yawTransform(
                        position: SIMD3<Float>(state.position.x, state.position.y + 0.022, state.position.z),
                        yaw: state.yaw
                    )
                    for sx in [Float(-1.0), Float(1.0)] {
                        let beamLocal = VehiclePhysics.localMatrix(
                            x: sx * bodyHalfW * 0.56, y: 0.0, z: def.halfLength + 0.04,
                            scaleX: 1.0, scaleY: 1.0,
                            scaleZ: M21VehicleRules.headlightBeamLength(nightFactor: nightFactor) / 9.2
                        )
                        grouped[CityProto.headlightBeam, default: []].append(beamBase * beamLocal)
                    }
                }
            }

            // M11 pooled damage detail: budgeted meshes, skipped on far cars.
            let tier = M11DamageBudget.detailTier(distanceSq: carDistanceSq, quality: quality)
            if tier > 0 && !damage.isFresh {
                let flags = M11DamageBudget.flags(for: damage, tier: tier)
                let hoodTopY = M32BodyCraft.hoodY(for: car.kind)
                let roofY = M32BodyCraft.roofPanelY(for: car.kind, def: def)
                if tier >= 2 && (flags & M11DamageFlags.dent) != 0 {
                    // M30: small side scuffs instead of large oval blobs.
                    let dentTotal = min(damage.dentCount, 4)
                    for dent in 0..<dentTotal {
                        let side: Float = dent % 2 == 0 ? 1.0 : -1.0
                        let along: Float = (dent / 2) % 2 == 0 ? 0.28 : -0.26
                        let scuff = VehiclePhysics.localMatrix(
                            x: side * (bodyHalfW + 0.004),
                            y: def.wheelRadius * 0.95 + def.bodyHeight * 0.22 + Float(dent % 2) * 0.05,
                            z: along * def.halfLength,
                            scaleX: 0.40, scaleY: 0.055, scaleZ: 0.55
                        ) * Renderer.rotationZ(side > 0 ? -Float.pi * 0.5 : Float.pi * 0.5)
                        addDamage(CityProto.m11Dent, body * scuff)
                    }
                }
                // M29: visible damage at each of the five HUD zones.
                if tier >= 2 {
                    // M30 localized damage: shallow dents hugging the panel and
                    // matching crease patches, no hood bulge and no roof slab.
                    // M31: folded patches sit on hood, trunk, doors and roof
                    // with the correct surface normal; hanging bumpers use the
                    // formed cover at solution bounds.
                    // M32: smooth concave dent bowls hugging each panel.
                    if damage.front >= 0.08 {
                        let hoodDent = VehiclePhysics.localMatrix(
                            x: bodyHalfW * 0.28, y: hoodTopY + 0.004, z: def.halfLength * 0.74,
                            scaleX: 0.74, scaleY: 0.085, scaleZ: 0.66
                        )
                        addDamage(CityProto.m11Dent, body * hoodDent)
                        let cornerDent = VehiclePhysics.localMatrix(
                            x: bodyHalfW * 0.66, y: hoodTopY + 0.003, z: def.halfLength * 0.55,
                            scaleX: 0.40, scaleY: 0.065, scaleZ: 0.38
                        )
                        addDamage(CityProto.m11Dent, body * cornerDent)
                    }
                    if damage.rear >= 0.08 {
                        let deckDent = VehiclePhysics.localMatrix(
                            x: -bodyHalfW * 0.26, y: hoodTopY + 0.004, z: -def.halfLength * 0.74,
                            scaleX: 0.78, scaleY: 0.085, scaleZ: 0.66
                        )
                        addDamage(CityProto.m11Dent, body * deckDent)
                        let cornerDent = VehiclePhysics.localMatrix(
                            x: bodyHalfW * 0.64, y: hoodTopY + 0.003, z: -def.halfLength * 0.57,
                            scaleX: 0.40, scaleY: 0.065, scaleZ: 0.36
                        )
                        addDamage(CityProto.m11Dent, body * cornerDent)
                    }
                    let sideDentY = def.wheelRadius * 1.20 + def.bodyHeight * 0.20
                    if damage.left >= 0.08 {
                        for sz in [Float(-1.0), Float(1.0)] {
                            let sideZ = sz * def.halfLength * 0.20
                            let sideX = M32BodyCraft.bodySideX(
                                kind: car.kind, def: def, y: sideDentY, z: sideZ, axleZ: axleZ
                            )
                            let sideDent = VehiclePhysics.localMatrix(
                                x: -(sideX + 0.003), y: sideDentY, z: sideZ,
                                scaleX: 0.085, scaleY: 0.72, scaleZ: 0.92
                            ) * Renderer.rotationZ(Float.pi * 0.5)
                            addDamage(CityProto.m11Dent, body * sideDent)
                        }
                    }
                    if damage.right >= 0.08 {
                        for sz in [Float(-1.0), Float(1.0)] {
                            let sideZ = sz * def.halfLength * 0.20
                            let sideX = M32BodyCraft.bodySideX(
                                kind: car.kind, def: def, y: sideDentY, z: sideZ, axleZ: axleZ
                            )
                            let sideDent = VehiclePhysics.localMatrix(
                                x: sideX + 0.003, y: sideDentY, z: sideZ,
                                scaleX: 0.085, scaleY: 0.72, scaleZ: 0.92
                            ) * Renderer.rotationZ(-Float.pi * 0.5)
                            addDamage(CityProto.m11Dent, body * sideDent)
                        }
                    }
                    if damage.roof >= 0.25 {
                        // M33: one broad, elongated SUV roof dent instead of
                        // three separate round patches that read as stickers.
                        // Pass 3: one irregular matte shadow patch above the
                        // roof skin; heavy damage only widens that same patch.
                        let dentStrength = min(max((damage.roof - 0.25) / 0.55, 0.0), 1.0)
                        var creaseBoost: Float = 1.0
                        if damage.roof >= 0.55 {
                            creaseBoost = 1.08
                        }
                        let roofDent = VehiclePhysics.localMatrix(
                            x: 0.02, y: roofY + 0.004, z: -0.52,
                            scaleX: (1.05 + 0.15 * dentStrength) * creaseBoost,
                            scaleY: 0.075 + 0.035 * dentStrength,
                            scaleZ: (1.55 + 0.20 * dentStrength) * creaseBoost
                        ) * Renderer.rotationY(0.06)
                        addDamage(CityProto.m11Dent, body * roofDent)
                    }
                    if damage.rear >= 0.50 && M36FixRules.drawSeparateDamagedBumper {
                        let bumperLocal = VehiclePhysics.localMatrix(
                            x: 0.0, y: M32BodyCraft.damagedBumperY(for: car.kind),
                            z: M32BodyCraft.damagedBumperCenterZ(def: def, front: false),
                            scaleX: M32BodyCraft.damagedBumperScaleX(def: def),
                            scaleY: M32BodyCraft.damagedBumperScaleY,
                            scaleZ: M32BodyCraft.damagedBumperScaleZ
                        ) * Renderer.rotationY(Float.pi)
                        addDamage(CityProto.m11HangingBumper, body * bumperLocal)
                    }
                    if damage.rear >= 0.55 {
                        for sx in [Float(-1.0), Float(1.0)] {
                            let brokenLocal = VehiclePhysics.localMatrix(
                                x: sx * bodyHalfW * 0.68, y: def.taillightY, z: -(def.halfLength + 0.008),
                                scaleX: 0.48, scaleY: 0.34, scaleZ: 0.11
                            )
                            addDamage(CityProto.m11BrokenLamp, body * brokenLocal)
                        }
                    }
                }
                if (flags & M11DamageFlags.glassCrack) != 0 {
                    let crackLocal = VehiclePhysics.localMatrix(
                        x: bodyHalfW * 0.90, y: def.headlightY + 0.34, z: -0.18,
                        scaleX: 0.5, scaleY: 0.62, scaleZ: 1.0
                    )
                    addDamage(CityProto.m11GlassCrack, body * crackLocal * Renderer.rotationY(Float.pi * 0.5))
                }
                if (flags & M11DamageFlags.glassShattered) != 0 {
                    let glassLocal = VehiclePhysics.localMatrix(
                        x: -bodyHalfW * 0.90, y: def.headlightY + 0.34, z: -0.18,
                        scaleX: 0.5, scaleY: 0.62, scaleZ: 1.0
                    )
                    addDamage(CityProto.m11GlassShattered, body * glassLocal * Renderer.rotationY(Float.pi * 0.5))
                }
                if (flags & M11DamageFlags.hangingBumper) != 0 && M36FixRules.drawSeparateDamagedBumper {
                    let bumperLocal = VehiclePhysics.localMatrix(
                        x: 0.0, y: M32BodyCraft.damagedBumperY(for: car.kind),
                        z: M32BodyCraft.damagedBumperCenterZ(def: def, front: true),
                        scaleX: M32BodyCraft.damagedBumperScaleX(def: def),
                        scaleY: M32BodyCraft.damagedBumperScaleY,
                        scaleZ: M32BodyCraft.damagedBumperScaleZ
                    )
                    addDamage(CityProto.m11HangingBumper, body * bumperLocal)
                }
                if (flags & M11DamageFlags.brokenHeadlight) != 0 {
                    for sx in [Float(-1.0), Float(1.0)] {
                        let brokenLocal = VehiclePhysics.localMatrix(
                            x: sx * bodyHalfW * 0.70, y: def.headlightY, z: def.halfLength + 0.006,
                            scaleX: 0.48, scaleY: 0.36, scaleZ: 0.11
                        )
                        addDamage(CityProto.m11BrokenLamp, body * brokenLocal)
                    }
                }
                if (flags & M11DamageFlags.engineSmoke) != 0 {
                    let puff = 1.0 + 0.15 * sinf(lastElapsed * 6.0 + Float(index))
                    let smokeLocal = VehiclePhysics.localMatrix(
                        x: 0.0,
                        y: def.headlightY + 0.18 + 0.14 * sinf(lastElapsed * 4.0 + Float(index)),
                        z: def.halfLength * 0.64,
                        scaleX: 0.78 * puff, scaleY: 0.66 * puff, scaleZ: 0.78 * puff
                    )
                    addDamage(CityProto.m11Smoke, body * smokeLocal)
                }
                if (flags & M11DamageFlags.engineFire) != 0 {
                    let flame = 0.82 + 0.22 * sinf(lastElapsed * 15.0 + Float(index) * 1.7)
                    let fireLocal = VehiclePhysics.localMatrix(
                        x: 0.0, y: def.headlightY + 0.06, z: def.halfLength * 0.62,
                        scaleX: 0.58 * flame, scaleY: 0.78 * flame, scaleZ: 0.58 * flame
                    )
                    addDamage(CityProto.m11Fire, body * fireLocal)
                }
                if (flags & M11DamageFlags.wiper) != 0 && tier >= 2 {
                    let wiperLocal = VehiclePhysics.localMatrix(
                        x: 0.0, y: def.headlightY + 0.24, z: def.halfLength * 0.32,
                        scaleX: 0.42, scaleY: 0.22, scaleZ: 0.30
                    )
                    addDamage(CityProto.m11Wiper, body * wiperLocal * Renderer.rotationX(1.24))
                }
                if (flags & M11DamageFlags.hazard) != 0 && blinkOn {
                    for sx in [Float(-1.0), Float(1.0)] {
                        for sz in [Float(-1.0), Float(1.0)] {
                            let lampLocal = VehiclePhysics.localMatrix(
                                x: sx * lampX,
                                y: sz > 0.0 ? def.headlightY : def.taillightY,
                                z: sz * (def.halfLength - 0.16),
                                scaleX: 0.20, scaleY: 0.14, scaleZ: 0.11
                            )
                            addDamage(CityProto.m11IndicatorLamp, body * lampLocal)
                        }
                    }
                }
            }

            // Turn signals: blinking amber corner lamps on traffic and the driven car.
            let m16Signal = M16CarEffects.indicator(forSteering: state.steering, speed: state.speed)
            let drivenSignal: M9TurnSignal = m16Signal == .left ? .left : (m16Signal == .right ? .right : .none)
            let signal: M9TurnSignal = isDriven ? drivenSignal : car.turnSignal
            let signalLit = isDriven
                ? M16CarEffects.indicatorLit(indicator: m16Signal, time: lastElapsed)
                : blinkOn
            if isLit && signalLit && !effects.wrecked {
                if signal != .none {
                    let side: Float = signal == .left ? -1.0 : 1.0
                    for sz in [Float(-1.0), Float(1.0)] {
                        let sigLocal = VehiclePhysics.localMatrix(
                            x: side * (bodyHalfW + 0.01),
                            y: sz > 0.0 ? def.headlightY : def.taillightY,
                            z: sz * (def.halfLength - 0.155),
                            scaleX: 0.19, scaleY: 0.13, scaleZ: 0.11
                        )
                        addDamage(CityProto.m11IndicatorLamp, body * sigLocal)
                    }
                }
            }

            // M16 exhaust puff on start and throttle, capped per frame.
            if isDriven && exhaustDrawn < M16CarEffects.maxExhaustPuffsPerFrame {
                let puff = M16CarEffects.exhaustPuff(
                    engineTime: state.engineTime, throttle: state.throttle, isDriven: true
                )
                if puff.active {
                    let exhaustLocal = VehiclePhysics.localMatrix(
                        x: -bodyHalfW * 0.55,
                        y: 0.18 + puff.rise * 0.25,
                        z: -def.halfLength - 0.10 - puff.rise * 0.15,
                        scaleX: puff.scale, scaleY: puff.scale, scaleZ: puff.scale
                    )
                    addDamage(CityProto.m11Smoke, body * exhaustLocal)
                    exhaustDrawn += 1
                }
            }

            // M16 door-open animation while entering or leaving the car.
            if !def.isMotorcycle {
                var doorAmount: Float = 0.0
                if pendingEnterCarIndex == index {
                    doorAmount = M16CarEffects.enterDoorAmount(progress: enterCarProgress)
                } else if exitDoorCarIndex == index, exitDoorTimer > 0.0 {
                    doorAmount = M16CarEffects.exitDoorAmount(remaining: exitDoorTimer)
                }
                if doorAmount > 0.001 {
                    let angle = M16CarEffects.doorOpenAngle(openAmount: doorAmount)
                    let side: Float = -1.0
                    let hinge = VehiclePhysics.localMatrix(
                        x: side * (def.halfWidth * 0.86 + 0.01),
                        y: 0.44,
                        z: def.halfLength * 0.10,
                        scaleX: 1.0, scaleY: 1.0, scaleZ: 1.0
                    )
                    let doorLocal = VehiclePhysics.localMatrix(
                        x: 0.0, y: 0.0, z: -0.45,
                        scaleX: 0.07, scaleY: 0.62, scaleZ: 0.90
                    )
                    let swing = Renderer.rotationY(-side * angle)
                    grouped[CityProto.m12Door, default: []].append(body * hinge * swing * doorLocal)
                }
            }
        }
        frameDamagePieces = damagePiecesThisFrame

        // M9/M11 wipers on the driven car screen while it rains. Crushed fronts
        // break the wipers, so the blades stop.
        if let drivenIndex = drivenCarIndex, drivenIndex >= 0, drivenIndex < carWorld.count,
           settings.quality.supportsRain, weather.rainIntensity > 0.08 {
            let car = carWorld.cars[drivenIndex]
            let wiperEffects = VehicleDamageRules.effects(for: car.damageState)
            if !wiperEffects.wipersBroken {
                let def = car.definition
                let state = car.state
                let body = VehiclePhysics.bodyTransform(state: state, definition: def)
                let hw = def.halfWidth * 0.86
                let sweepSpeed = 5.0 + 5.0 * weather.rainIntensity
                let wiperY = def.headlightY + (car.kind == .convertible || car.kind == .motorcycle || car.kind == .buggy ? 0.30 : 0.56)
                for (wiperIndex, sx) in [Float(-1.0), Float(1.0)].enumerated() {
                    let phase = lastElapsed * sweepSpeed + Float(wiperIndex) * Float.pi * 0.85
                    let sweep = sinf(phase) * 0.62
                    let base = VehiclePhysics.localMatrix(
                        x: sx * hw * 0.34, y: wiperY, z: def.halfLength * 0.16,
                        scaleX: 0.92, scaleY: 0.92, scaleZ: 0.92
                    )
                    let tilt = Renderer.rotationX(-1.02)
                    let arm = Renderer.rotationZ(sx * (0.35 + sweep))
                    grouped[CityProto.propWiper, default: []].append(body * base * tilt * arm)
                }
            }
        }
        appendM11TireDraws(into: &grouped, focus: focus)
        appendM11RepairDraws(into: &grouped)
    }

    /// Pooled skid marks, tyre smoke and puddle splashes. Pool sizes are fixed
    /// so this never allocates and never exceeds the M11 caps.
    private func appendM11TireDraws(into grouped: inout [Int: [simd_float4x4]], focus: SIMD2<Float>) {
        let cullSq: Float = 85.0 * 85.0
        if settings.quality.supportsDecals {
            for mark in tireEffects.skids.marks where mark.active {
                let dx = mark.position.x - focus.x
                let dz = mark.position.y - focus.y
                guard dx * dx + dz * dz <= cullSq else { continue }
                let y = collisionWorld.groundHeight(x: mark.position.x, z: mark.position.y) + 0.022
                let matrix = CityPlan.yawTransform(
                    position: SIMD3<Float>(mark.position.x, y, mark.position.y),
                    yaw: mark.yaw,
                    scale: SIMD3<Float>(mark.width, 1.0, mark.length)
                )
                grouped[CityProto.m11SkidMark, default: []].append(matrix)
            }
        }
        for puff in tireEffects.smoke.puffs where puff.active {
            let dx = puff.position.x - focus.x
            let dz = puff.position.z - focus.y
            guard dx * dx + dz * dz <= cullSq else { continue }
            let progress = min(max(puff.age / max(puff.life, 0.1), 0.0), 1.0)
            let scale = puff.size * (1.0 + progress * 1.35)
            let matrix = CityPlan.yawTransform(
                position: puff.position,
                yaw: lastElapsed * 0.35 + puff.size * 4.0,
                scale: SIMD3<Float>(scale * 1.20, scale, scale * 1.20)
            )
            grouped[CityProto.m11Smoke, default: []].append(matrix)
        }
        if settings.quality.supportsRain || frameWeather.wetness > 0.1 {
            for puff in tireEffects.splashes.puffs where puff.active {
                let dx = puff.position.x - focus.x
                let dz = puff.position.z - focus.y
                guard dx * dx + dz * dz <= cullSq else { continue }
                let progress = min(max(puff.age / max(puff.life, 0.05), 0.0), 1.0)
                let scale = puff.size * (1.0 + progress * 1.6) * 2.2
                let matrix = CityPlan.yawTransform(
                    position: puff.position,
                    yaw: lastElapsed * 1.5,
                    scale: SIMD3<Float>(scale, scale * 1.4, scale)
                )
                grouped[CityProto.m11Splash, default: []].append(matrix)
            }
        }
    }

    /// Small cyan spark orbit around a car while the garage repair animation runs.
    private func appendM11RepairDraws(into grouped: inout [Int: [simd_float4x4]]) {
        guard repairAnimation.active else { return }
        guard let index = drivenCarIndex ?? lastDrivenCarIndex,
              index >= 0, index < carWorld.count else { return }
        let car = carWorld.cars[index]
        let def = car.definition
        let base = CityPlan.yawTransform(position: car.state.position, yaw: car.state.yaw)
        let progress = repairAnimation.progress
        let rise = 0.25 + progress * def.bodyHeight * 0.55
        for spark in 0..<8 {
            let angle = lastElapsed * 11.0 + Float(spark) * 0.7853982
            let radius = def.halfLength * 0.78
            let local = VehiclePhysics.localMatrix(
                x: cosf(angle) * def.halfWidth * 0.85,
                y: rise + 0.16 * sinf(angle * 2.0 + Float(spark)),
                z: sinf(angle) * radius,
                scaleX: 0.11, scaleY: 0.11, scaleZ: 0.11
            )
            grouped[CityProto.m11RepairSpark, default: []].append(base * local)
        }
    }

    // MARK: - M9 skinned characters

    /// M14 contact shadow: one soft dark ground quad under a car or character,
    /// distance culled and capped per frame.
    private func addM14ContactShadow(
        into grouped: inout [Int: [simd_float4x4]],
        x: Float, z: Float, groundY: Float, yaw: Float,
        width: Float, length: Float, focus: SIMD2<Float>
    ) {
        // M25: flat contact-shadow quads are gone. SSAO and the shadow
        // cascades ground cars and characters without visible geometry.
        _ = (grouped, x, z, groundY, yaw, width, length, focus)
    }

    /// Adds one skinned character to its style bucket. Returns false when the
    /// hard per-frame skinned instance budget is full.
    private func addSkinnedCharacter(
        style: Int,
        pose: CharacterPoseResult,
        tint: SIMD3<Float> = SIMD3<Float>(1, 1, 1)
    ) {
        guard skinnedBudgetCount < M9PrototypeBudget.maxSkinnedInstances else { return }
        let count = M9ArchetypeCatalog.styleCount
        let s = ((style % count) + count) % count
        guard s < skinnedPalettes.count else { return }
        let palette = M9SkinCatalog.skinPalette(for: pose)
        skinnedPalettes[s].append(contentsOf: palette)
        let safeTint: SIMD3<Float> = SIMD3<Float>(
            tint.x.isFinite ? tint.x : 1.0,
            tint.y.isFinite ? tint.y : 1.0,
            tint.z.isFinite ? tint.z : 1.0
        )
        skinnedTints[s].append(SIMD4<Float>(safeTint.x, safeTint.y, safeTint.z, 1.0))
        skinnedCounts[s] += 1
        skinnedBudgetCount += 1
        frameBudget.addSkinned(1)
    }

    /// M12 room geometry: floor, ceiling, four walls, door, ceiling lamp and
    /// every loaded prop of the active interior. Nothing here runs outside.
    private func appendInteriorDraws(into grouped: inout [Int: [simd_float4x4]], nightFactor: Float) {
        guard let def = interiorWorld.activeDefinition else { return }
        let origin = def.origin
        let base = SIMD3<Float>(origin.x, 0.0, origin.y)
        func place(_ proto: Int, local: SIMD3<Float>, scale: SIMD3<Float>, yaw: Float = 0.0) {
            grouped[proto, default: []].append(CityPlan.yawTransform(
                position: base + local, yaw: yaw, scale: scale
            ))
        }
        place(CityProto.m12Floor, local: SIMD3<Float>(0.0, -0.06, 0.0), scale: SIMD3<Float>(def.width, 0.12, def.depth))
        place(CityProto.m12Ceiling, local: SIMD3<Float>(0.0, def.height - 0.06, 0.0), scale: SIMD3<Float>(def.width, 0.12, def.depth))
        place(CityProto.m12Wall, local: SIMD3<Float>(0.0, 0.0, -def.depth * 0.5), scale: SIMD3<Float>(def.width + 0.3, def.height, 0.18))
        place(CityProto.m12Wall, local: SIMD3<Float>(0.0, 0.0, def.depth * 0.5), scale: SIMD3<Float>(def.width + 0.3, def.height, 0.18))
        place(CityProto.m12Wall, local: SIMD3<Float>(-def.width * 0.5, 0.0, 0.0), scale: SIMD3<Float>(0.18, def.height, def.depth))
        place(CityProto.m12Wall, local: SIMD3<Float>(def.width * 0.5, 0.0, 0.0), scale: SIMD3<Float>(0.18, def.height, def.depth))
        place(CityProto.m12Door, local: SIMD3<Float>(0.0, 0.0, def.depth * 0.5 - 0.10), scale: SIMD3<Float>(1.7, 2.3, 0.14))
        let interiorIndex = InteriorID.allCases.firstIndex(of: def.id) ?? 0
        place(
            CityProto.m12Lamp(interiorIndex: interiorIndex),
            local: SIMD3<Float>(0.0, def.height - 0.22, 0.0),
            scale: SIMD3<Float>(max(def.width * 0.22, 1.6), 0.16, max(def.depth * 0.18, 1.0))
        )
        for prop in def.props {
            let local = SIMD3<Float>(prop.x, prop.baseY, prop.z)
            switch prop.kind {
            case .clerk:
                continue
            case .carOnLift:
                grouped[CityProto.m12Prop(kind: .carOnLift), default: []].append(CityPlan.yawTransform(
                    position: base + local, yaw: 0.0, scale: SIMD3<Float>(1.0, 1.0, 1.0)
                ))
            default:
                grouped[CityProto.m12Prop(kind: prop.kind), default: []].append(CityPlan.yawTransform(
                    position: base + local, yaw: 0.0,
                    scale: SIMD3<Float>(prop.width, prop.height, prop.depth)
                ))
            }
        }
    }

    private func appendInteriorSkinnedCharacters(into grouped: inout [Int: [simd_float4x4]]) {
        guard let def = interiorWorld.activeDefinition else { return }
        let origin = def.origin
        if drivenCarIndex == nil {
            let playerStyle: Int
            if let style = economy.equippedOutfit.flatMap({ OutfitCatalog.outfit(id: $0)?.style }) {
                playerStyle = M9ArchetypeCatalog.playerStyleBase + 1 + min(max(style, 0), 2)
            } else {
                playerStyle = M9ArchetypeCatalog.playerStyleBase
            }
            let local = interiorWorld.localPlayer
            let pose = CharacterRig.solve(
                animation: characterAnimation,
                basePosition: SIMD3<Float>(origin.x + local.x, 0.0, origin.y + local.y),
                yaw: playerState.yaw,
                scale: 1.0
            )
            addSkinnedCharacter(style: playerStyle, pose: pose)
        }
        for prop in def.props where prop.kind == .clerk {
            var anim = CharacterAnimationState()
            anim.idleTime = lastElapsed + Float(prop.style) * 1.37
            let pose = CharacterRig.solve(
                animation: anim,
                basePosition: SIMD3<Float>(origin.x + prop.x, prop.baseY, origin.y + prop.z),
                yaw: 0.0,
                scale: 1.0
            )
            addSkinnedCharacter(style: min(max(prop.style + 1, 0), M9ArchetypeCatalog.civilianCount - 1), pose: pose)
        }
        for officer in interiorPolice.officers {
            var anim = CharacterAnimationState()
            anim.idleTime = lastElapsed
            anim.moveBlend = 1.0
            anim.jogBlend = 1.0
            anim.phase = lastElapsed * 9.0
            let pose = CharacterRig.solve(
                animation: anim,
                basePosition: SIMD3<Float>(origin.x + officer.position.x, 0.0, origin.y + officer.position.y),
                yaw: officer.yaw,
                scale: 1.0
            )
            addSkinnedCharacter(style: M9ArchetypeCatalog.policeIndex, pose: pose)
        }
        _ = grouped
    }

    /// Poses the player, nearest pooled pedestrians, active police officers
    /// and the mission taxi actor as skinned meshes. Bags and phones are
    /// attached from the solved hand transforms.
    private func appendSkinnedCharacters(into grouped: inout [Int: [simd_float4x4]], focus: SIMD2<Float>) {
        let quality = settings.quality
        let rangeSq = quality.skinnedCharacterRange * quality.skinnedCharacterRange
        let bagLocal = CityPlan.yawTransform(position: SIMD3<Float>(0.0, -0.075, 0.0), yaw: 0.0)
        let phoneLocal = Renderer.rotationX(1.30)
            * CityPlan.yawTransform(position: SIMD3<Float>(0.0, -0.055, 0.035), yaw: 0.0)

        // Player character with simple foot IK offsets from the ground under
        // each foot, so kerbs and slopes do not slide or clip.
        if drivenCarIndex == nil {
            let playerStyle: Int
            if let style = economy.equippedOutfit.flatMap({ OutfitCatalog.outfit(id: $0)?.style }) {
                playerStyle = M9ArchetypeCatalog.playerStyleBase + 1 + min(max(style, 0), 2)
            } else {
                playerStyle = M9ArchetypeCatalog.playerStyleBase
            }
            let right = SIMD2<Float>(-cosf(playerState.yaw), sinf(playerState.yaw))
            let forward = SIMD2<Float>(sinf(playerState.yaw), cosf(playerState.yaw))
            let baseGround = playerState.position.y
            let leftGround = collisionWorld.groundHeight(
                x: playerState.position.x + right.x * 0.16 + forward.x * 0.05,
                z: playerState.position.z + right.y * 0.16 + forward.y * 0.05
            )
            let rightGround = collisionWorld.groundHeight(
                x: playerState.position.x - right.x * 0.16 - forward.x * 0.05,
                z: playerState.position.z - right.y * 0.16 - forward.y * 0.05
            )
            let leftOffset = min(max(leftGround - baseGround, -0.20), 0.20)
            let rightOffset = min(max(rightGround - baseGround, -0.20), 0.20)
            let pose = CharacterRig.solve(
                animation: characterAnimation,
                basePosition: playerState.position,
                yaw: playerState.yaw,
                scale: 1.0,
                footGroundOffsets: SIMD2<Float>(leftOffset, rightOffset)
            )
            addSkinnedCharacter(style: playerStyle, pose: pose)
            addM14ContactShadow(
                into: &grouped, x: playerState.position.x, z: playerState.position.z,
                groundY: baseGround, yaw: playerState.yaw, width: 0.95, length: 1.05, focus: focus
            )
        }

        // Nearest pooled pedestrians, capped by the graphics tier.
        let maxPeds = quality.maxRenderedPedestrians
        // M22: reuse the candidate buffer instead of allocating per frame.
        m22PedCandidates.removeAll(keepingCapacity: true)
        if m22PedCandidates.capacity < pedestrians.peds.count {
            m22PedCandidates.reserveCapacity(pedestrians.peds.count)
        }
        for (index, ped) in pedestrians.peds.enumerated() {
            let dx = ped.position.x - focus.x
            let dz = ped.position.z - focus.y
            let distSq = dx * dx + dz * dz
            if distSq <= rangeSq {
                m22PedCandidates.append((index, distSq))
            }
        }
        m22PedCandidates.sort { $0.distSq < $1.distSq }
        let pedDrawCap = max(4, maxPeds - 4)
        var drawnPeds = 0
        for candidate in m22PedCandidates {
            if drawnPeds >= pedDrawCap { break }
            let ped = pedestrians.peds[candidate.index]
            let basePose = CharacterRig.solve(
                animation: ped.animation,
                basePosition: ped.position,
                yaw: ped.yaw,
                scale: ped.heightScale,
                profile: ped.body
            )
            let angle = fallAngle(dead: ped.combatDead, reaction: ped.combatReaction.kind)
            let pose = tiltedPose(basePose, base: ped.position, yaw: ped.yaw, angle: angle)
            let before = skinnedBudgetCount
            addSkinnedCharacter(style: ped.style, pose: pose, tint: ped.clothTint)
            if skinnedBudgetCount == before { break }
            addM14ContactShadow(
                into: &grouped, x: ped.position.x, z: ped.position.z,
                groundY: collisionWorld.groundHeight(x: ped.position.x, z: ped.position.z),
                yaw: ped.yaw, width: 0.88, length: 0.98, focus: focus
            )
            drawnPeds += 1
            if ped.hasBag {
                grouped[CityProto.bag, default: []].append(pose.leftHandTransform * bagLocal)
            }
            if ped.hasPhone {
                grouped[CityProto.phone, default: []].append(pose.rightHandTransform * phoneLocal)
            }
        }

        // M16 ambient set-piece actors: bench and beach sitters and street
        // performers. Capped per quality tier and by the skinned budget.
        let ambientPieces = M16AmbientCatalog.visiblePlacements(
            near: focus, range: quality.skinnedCharacterRange, quality: quality
        )
        for (ambientIndex, piece) in ambientPieces.enumerated() {
            let ground = collisionWorld.groundHeight(x: piece.x, z: piece.z)
            var anim = CharacterAnimationState()
            anim.idleTime = lastElapsed + Float(ambientIndex) * 1.37
            let style = min(max(piece.style, 0), max(M9ArchetypeCatalog.civilianCount - 1, 0))
            let scale = M9ArchetypeCatalog.civilians.isEmpty
                ? 1.0
                : M9ArchetypeCatalog.civilians[style % M9ArchetypeCatalog.civilians.count].heightScale
            switch piece.kind {
            case .benchSeated:
                anim.sitBlend = 1.0
                anim.sitLeanBlend = 0.12 + 0.10 * Float(ambientIndex % 2)
                anim.phoneCallBlend = ambientIndex % 3 == 0 ? 1.0 : 0.0
                anim.phoneBlend = anim.phoneCallBlend
                anim.lookYaw = 0.18 * sinf(lastElapsed * 0.31 + Float(ambientIndex))
            case .beachSpot:
                anim.sitBlend = 1.0
                anim.sitLeanBlend = 0.55
                anim.lookYaw = 0.22 * sinf(lastElapsed * 0.27 + Float(ambientIndex) * 1.3)
            case .streetPerformer:
                anim.performerBlend = 1.0
                anim.idleTime = lastElapsed + Float(ambientIndex) * 0.7
            }
            let pose = CharacterRig.solve(
                animation: anim,
                basePosition: SIMD3<Float>(piece.x, ground, piece.z),
                yaw: piece.yaw,
                scale: scale
            )
            let before = skinnedBudgetCount
            addSkinnedCharacter(style: style, pose: pose)
            if skinnedBudgetCount == before { break }
            addM14ContactShadow(
                into: &grouped, x: piece.x, z: piece.z,
                groundY: ground, yaw: piece.yaw, width: 0.86, length: 0.96, focus: focus
            )
            if anim.phoneBlend > 0.5 {
                grouped[CityProto.phone, default: []].append(pose.rightHandTransform * phoneLocal)
            }
        }

        // Active police officers on foot.
        for officer in policeWorld.officers where officer.active {
            let dx = officer.position.x - focus.x
            let dz = officer.position.z - focus.y
            if dx * dx + dz * dz > rangeSq { continue }
            let basePose = CharacterRig.solve(
                animation: officer.animation,
                basePosition: officer.position,
                yaw: officer.yaw,
                scale: 1.0
            )
            let angle = fallAngle(dead: officer.combatDead, reaction: officer.combatReaction.kind)
            let pose = tiltedPose(basePose, base: officer.position, yaw: officer.yaw, angle: angle)
            addSkinnedCharacter(style: M9ArchetypeCatalog.policeIndex, pose: pose)
            addM14ContactShadow(
                into: &grouped, x: officer.position.x, z: officer.position.z,
                groundY: collisionWorld.groundHeight(x: officer.position.x, z: officer.position.z),
                yaw: officer.yaw, width: 0.92, length: 1.02, focus: focus
            )
        }

        // Mission taxi pickup actor.
        if missionWorld.isActive, missionWorld.activeKind == .taxi, missionWorld.stage == 0 {
            let actor = MissionWorld.taxiPickupActor
            let ground = collisionWorld.groundHeight(x: actor.x, z: actor.y)
            var anim = CharacterAnimationState()
            anim.idleTime = lastElapsed
            let pose = CharacterRig.solve(
                animation: anim,
                basePosition: SIMD3<Float>(actor.x, ground, actor.y),
                yaw: 0.0,
                scale: 0.98
            )
            addSkinnedCharacter(style: 2, pose: pose)
        }

        // M12 bounty target: a marked man on foot in the city.
        if missionWorld.isActive, missionWorld.activeKind == .bounty {
            let target = missionWorld.bountyTargetPosition
            let ground = collisionWorld.groundHeight(x: target.x, z: target.y)
            var anim = CharacterAnimationState()
            anim.idleTime = lastElapsed
            if missionWorld.bountyFleeing {
                anim.moveBlend = 1.0
                anim.jogBlend = 1.0
                anim.phase = lastElapsed * 9.0
            }
            let dx = target.x - playerState.position.x
            let dz = target.y - playerState.position.z
            let yaw = missionWorld.bountyFleeing ? atan2f(dx, dz) : 0.0
            let pose = CharacterRig.solve(
                animation: anim,
                basePosition: SIMD3<Float>(target.x, ground, target.y),
                yaw: yaw,
                scale: 1.02
            )
            addSkinnedCharacter(style: 1, pose: pose)
        }
    }

    /// Uploads each used style's palette matrices to a reused buffer.
    private func prepareSkinnedDrawGroups(into groups: inout [SkinnedDrawGroup]) {
        groups.removeAll(keepingCapacity: true)
        if groups.capacity < M9ArchetypeCatalog.styleCount {
            groups.reserveCapacity(M9ArchetypeCatalog.styleCount)
        }
        for style in 0..<min(M9ArchetypeCatalog.styleCount, skinnedMeshes.count) {
            let count = skinnedCounts[style]
            guard count > 0, skinnedMeshes[style] != nil else { continue }
            let matrixCount = min(skinnedPalettes[style].count, count * M9PrototypeBudget.skinnedJointsPerInstance)
            let length = matrixCount * MemoryLayout<simd_float4x4>.stride
            guard length > 0 else { continue }
            var buffer = skinnedPaletteBuffers[style]
            if buffer == nil || buffer!.length < length {
                let created = device.makeBuffer(length: length, options: .storageModeShared)
                created?.label = "Skinned Palettes \(style)"
                skinnedPaletteBuffers[style] = created
                buffer = created
            }
            guard let paletteBuffer = buffer else { continue }
            skinnedPalettes[style].withUnsafeBufferPointer { pointer in
                guard let base = pointer.baseAddress else { return }
                paletteBuffer.contents().copyMemory(from: UnsafeRawPointer(base), byteCount: length)
            }
            let tintCount = min(skinnedTints[style].count, count)
            let tintLength = tintCount * MemoryLayout<SIMD4<Float>>.stride
            guard tintLength > 0 else { continue }
            var tintBuffer = skinnedTintBuffers[style]
            if tintBuffer == nil || tintBuffer!.length < tintLength {
                let created = device.makeBuffer(length: tintLength, options: .storageModeShared)
                created?.label = "Skinned Tints \(style)"
                skinnedTintBuffers[style] = created
                tintBuffer = created
            }
            guard let tintMTL = tintBuffer else { continue }
            skinnedTints[style].withUnsafeBufferPointer { pointer in
                guard let base = pointer.baseAddress else { return }
                tintMTL.contents().copyMemory(from: UnsafeRawPointer(base), byteCount: tintLength)
            }
            groups.append(SkinnedDrawGroup(
                style: style, count: count, buffer: paletteBuffer, tintBuffer: tintMTL
            ))
        }
    }

    /// Builds additive tyre-spray instances behind fast moving cars. The
    /// array is capped at `M9PrototypeBudget.maxSprayInstances`.
    private func appendSprayMatrices(weather: WeatherSnapshot) {
        guard settings.quality.supportsRain else { return }
        let wet = weather.wetness
        guard weather.rainIntensity > 0.08 || wet > 0.18 else { return }
        let cap = M9PrototypeBudget.maxSprayInstances
        func addPuffs(state: VehicleState, definition: CarDefinition, seed: Float) {
            guard sprayMatrices.count + 2 <= cap else { return }
            let speed = abs(state.speed)
            guard speed > 3.2 else { return }
            let strength = min(max(speed / 16.0, 0.0), 1.0)
            let body = VehiclePhysics.bodyTransform(state: state, definition: definition)
            let hw = definition.halfWidth
            for (sideIndex, sx) in [Float(-1.0), Float(1.0)].enumerated() {
                let wobble = 0.12 * sinf(lastElapsed * 21.0 + seed * 3.1 + Float(sideIndex) * 1.7)
                let scale = 0.75 + strength * 0.65
                let local = VehiclePhysics.localMatrix(
                    x: sx * hw * 0.72,
                    y: 0.22,
                    z: -definition.wheelbase * 0.5 - 0.55 - strength * 0.6,
                    scaleX: scale,
                    scaleY: 0.72 + strength * 0.35,
                    scaleZ: scale * (1.05 + strength * 0.35)
                )
                let rotation = CityPlan.yawTransform(
                    position: SIMD3<Float>(0.0, 0.0, 0.0),
                    yaw: Float.pi + wobble
                )
                sprayMatrices.append(body * local * rotation)
                frameBudget.addSpray(1)
            }
        }
        for (index, car) in carWorld.cars.enumerated() {
            if car.parked && drivenCarIndex != index { continue }
            addPuffs(state: car.state, definition: car.definition, seed: Float(index) * 0.37)
        }
        for unit in policeWorld.units where unit.active {
            addPuffs(
                state: unit.state,
                definition: PoliceWorld.definition(for: unit.role),
                seed: Float(unit.id) * 0.41 + 5.0
            )
        }
    }

    /// Uploads the capped spray matrix array into a reused buffer.
    private func prepareSprayDraw() -> (buffer: MTLBuffer, count: Int)? {
        let count = min(sprayMatrices.count, M9PrototypeBudget.maxSprayInstances)
        guard count >= 1 else { return nil }
        let length = count * MemoryLayout<simd_float4x4>.stride
        var buffer = sprayInstanceBuffer
        if buffer == nil || buffer!.length < length {
            let created = device.makeBuffer(length: length, options: .storageModeShared)
            created?.label = "M9 Tyre Spray Instances"
            sprayInstanceBuffer = created
            buffer = created
        }
        guard let sprayBuffer = buffer else { return nil }
        sprayMatrices.withUnsafeBufferPointer { pointer in
            guard let base = pointer.baseAddress else { return }
            sprayBuffer.contents().copyMemory(from: UnsafeRawPointer(base), byteCount: length)
        }
        return (sprayBuffer, count)
    }

    // MARK: - M6 crowd and police draws

    /// CharacterRig pose part order [hips, torso, neck, head, armL x3,
    /// armR x3, legL x3, legR x3] mapped to the ten outfit prototypes.
    private static let posePartType: [Int] = [0, 1, 2, 3, 4, 5, 6, 4, 5, 6, 7, 8, 9, 7, 8, 9]

    private static func rotationX(_ angle: Float) -> simd_float4x4 {
        let c = cosf(angle)
        let s = sinf(angle)
        return simd_float4x4(columns: (
            SIMD4<Float>(1.0, 0.0, 0.0, 0.0),
            SIMD4<Float>(0.0, c, s, 0.0),
            SIMD4<Float>(0.0, -s, c, 0.0),
            SIMD4<Float>(0.0, 0.0, 0.0, 1.0)
        ))
    }

    private static func rotationY(_ angle: Float) -> simd_float4x4 {
        let c = cosf(angle)
        let s = sinf(angle)
        return simd_float4x4(columns: (
            SIMD4<Float>(c, 0.0, -s, 0.0),
            SIMD4<Float>(0.0, 1.0, 0.0, 0.0),
            SIMD4<Float>(s, 0.0, c, 0.0),
            SIMD4<Float>(0.0, 0.0, 0.0, 1.0)
        ))
    }

    private static func rotationZ(_ angle: Float) -> simd_float4x4 {
        let c = cosf(angle)
        let s = sinf(angle)
        return simd_float4x4(columns: (
            SIMD4<Float>(c, s, 0.0, 0.0),
            SIMD4<Float>(-s, c, 0.0, 0.0),
            SIMD4<Float>(0.0, 0.0, 1.0, 0.0),
            SIMD4<Float>(0.0, 0.0, 0.0, 1.0)
        ))
    }

    /// Draws pooled pedestrians and police officers with the shared lead rig,
    /// swapping in each outfit's ten prototypes. Bags hang from the left hand
    /// grip and phones sit in the raised right hand.
    private func appendPedestrianDraws(into grouped: inout [Int: [simd_float4x4]], focus: SIMD2<Float>) {
        let cullRange: Float = 135.0
        let cullSq = cullRange * cullRange
        let bagLocal = CityPlan.yawTransform(position: SIMD3<Float>(0.0, -0.075, 0.0), yaw: 0.0)
        let phoneLocal = Renderer.rotationX(1.30)
            * CityPlan.yawTransform(position: SIMD3<Float>(0.0, -0.055, 0.035), yaw: 0.0)
        for ped in pedestrians.peds {
            let dx = ped.position.x - focus.x
            let dz = ped.position.z - focus.y
            if dx * dx + dz * dz > cullSq { continue }
            let pose = CharacterRig.solve(
                animation: ped.animation,
                basePosition: ped.position,
                yaw: ped.yaw,
                scale: ped.heightScale
            )
            // M25: pedestrians draw through the shared skinned character
            // builder, the same mesh path the snapshot harness uses.
            addSkinnedCharacter(
                style: ped.style,
                pose: pose,
                tint: M20CrowdRules.clothTint(for: ped.id, style: ped.style)
            )
            if ped.hasBag {
                grouped[CityProto.bag, default: []].append(pose.leftHandTransform * bagLocal)
            }
            if ped.hasPhone {
                grouped[CityProto.phone, default: []].append(pose.rightHandTransform * phoneLocal)
            }
        }
        for officer in policeWorld.officers where officer.active {
            let dx = officer.position.x - focus.x
            let dz = officer.position.z - focus.y
            if dx * dx + dz * dz > cullSq { continue }
            let pose = CharacterRig.solve(
                animation: officer.animation,
                basePosition: officer.position,
                yaw: officer.yaw,
                scale: 1.0
            )
            addSkinnedCharacter(style: CityProto.pedPoliceStyle, pose: pose, tint: SIMD3<Float>(1, 1, 1))
        }
    }

    /// Draws police cruisers, interceptors and roadblocks with flashing red/blue
    /// lenses and coloured light pools, spike strips, and the helicopter with
    /// its spinning rotor and ground searchlight.
    private func appendPoliceDraws(
        into grouped: inout [Int: [simd_float4x4]],
        nightFactor: Float,
        focus: SIMD2<Float>
    ) {
        let lightsOn = nightFactor > 0.35
        for unit in policeWorld.units where unit.active {
            let def = PoliceWorld.definition(for: unit.role)
            let state = unit.state
            let bodyProto = unit.kind == .coupe ? CityProto.interceptorCar : CityProto.policeCar
            let body = VehiclePhysics.bodyTransform(state: state, definition: def)
            grouped[bodyProto, default: []].append(body)
            addM14ContactShadow(
                into: &grouped, x: state.position.x, z: state.position.z,
                groundY: collisionWorld.groundHeight(x: state.position.x, z: state.position.z),
                yaw: state.yaw, width: def.halfWidth * 2.15, length: def.halfLength * 2.05, focus: focus
            )

            let bodyHalfW = def.halfWidth * 0.86
            // M30: police wheels sit flush with the fender.
            // M31: use the shared coupe/sedan wheel fit rules.
            let policeKind: CarKind = unit.kind == .coupe ? .coupe : .sedan
            let wheelWidth = M31VehicleCraft.wheelWidth(for: policeKind)
            let wheelX = M32BodyCraft.wheelTrackX(def: def, kind: policeKind)
            let axleZ = def.wheelbase * 0.5
            for sx in [Float(-1.0), Float(1.0)] {
                for sz in [Float(-1.0), Float(1.0)] {
                    let wheel = VehiclePhysics.wheelMatrix(
                        x: sx * wheelX, y: def.wheelRadius, z: sz * axleZ,
                        width: wheelWidth, radius: def.wheelRadius, spin: state.wheelSpin
                    )
                    grouped[CityProto.carWheel, default: []].append(body * wheel)
                }
            }

            let lampX = bodyHalfW * 0.66
            let lampZ = def.halfLength - 0.20
            for sx in [Float(-1.0), Float(1.0)] {
                let headLocal = VehiclePhysics.localMatrix(
                    x: sx * lampX, y: def.headlightY, z: lampZ,
                    scaleX: 0.36, scaleY: 0.16, scaleZ: 0.10
                )
                grouped[CityProto.headlight, default: []].append(body * headLocal)
                let tailLocal = VehiclePhysics.localMatrix(
                    x: sx * lampX, y: def.taillightY, z: -lampZ,
                    scaleX: 0.42, scaleY: 0.14, scaleZ: 0.09
                )
                grouped[CityProto.taillight, default: []].append(body * tailLocal)
                if state.braking {
                    let brakeLocal = VehiclePhysics.localMatrix(
                        x: sx * lampX, y: def.taillightY, z: -(lampZ + 0.015),
                        scaleX: 0.47, scaleY: 0.17, scaleZ: 0.10
                    )
                    grouped[CityProto.brakeLight, default: []].append(body * brakeLocal)
                    let m21Brake = M21VehicleRules.brakeLightIntensity(
                        braking: true, speed: state.speed, nightFactor: nightFactor
                    )
                    let haloLocal = VehiclePhysics.localMatrix(
                        x: sx * lampX, y: def.taillightY, z: -(lampZ + 0.04),
                        scaleX: 0.47 * (1.0 + 0.30 * min(m21Brake, 1.6)),
                        scaleY: 0.17 * (1.0 + 0.30 * min(m21Brake, 1.6)),
                        scaleZ: 0.06
                    )
                    grouped[CityProto.brakeLight, default: []].append(body * haloLocal)
                }
            }
            if lightsOn {
                let beamBase = CityPlan.yawTransform(
                    position: SIMD3<Float>(state.position.x, state.position.y + 0.022, state.position.z),
                    yaw: state.yaw
                )
                for sx in [Float(-1.0), Float(1.0)] {
                    let beamLocal = VehiclePhysics.localMatrix(
                        x: sx * bodyHalfW * 0.56, y: 0.0, z: def.halfLength + 0.04,
                        scaleX: 1.0, scaleY: 1.0,
                        scaleZ: M21VehicleRules.headlightBeamLength(nightFactor: nightFactor) / 9.2
                    )
                    grouped[CityProto.headlightBeam, default: []].append(beamBase * beamLocal)
                }
            }

            // Roof light bar: alternating red and blue double flashes.
            let bar = CityProto.policeLightBarLocal(kind: unit.kind)
            let phase = lastElapsed * 2.7 + Float(unit.id) * 0.41
            let frac = phase - floorf(phase)
            let redOn = frac < 0.42
            let blueOn = frac >= 0.50 && frac < 0.92
            let lensY = bar.y + 0.036
            let lensX = bar.halfWidth * 0.50
            if redOn {
                let local = VehiclePhysics.localMatrix(
                    x: lensX, y: lensY, z: bar.z, scaleX: 0.92, scaleY: 1.0, scaleZ: 1.0
                )
                grouped[CityProto.policeLensRed, default: []].append(body * local)
            }
            if blueOn {
                let local = VehiclePhysics.localMatrix(
                    x: -lensX, y: lensY, z: bar.z, scaleX: 0.92, scaleY: 1.0, scaleZ: 1.0
                )
                grouped[CityProto.policeLensBlue, default: []].append(body * local)
            }
            if nightFactor > 0.2 && (redOn || blueOn) {
                let sideOffset = VehiclePhysics.right(yaw: state.yaw) * (redOn ? 0.42 : -0.42)
                let ground = collisionWorld.groundHeight(
                    x: state.position.x + sideOffset.x, z: state.position.z + sideOffset.y
                ) + 0.04
                let poolMatrix = CityPlan.yawTransform(
                    position: SIMD3<Float>(state.position.x + sideOffset.x, ground, state.position.z + sideOffset.y),
                    yaw: state.yaw,
                    scale: SIMD3<Float>(4.8, 1.0, 3.5)
                )
                if redOn {
                    grouped[CityProto.poolRed, default: []].append(poolMatrix)
                } else {
                    grouped[CityProto.poolBlue, default: []].append(poolMatrix)
                }
            }

            // Roadblock: two striped barriers flank the blocking car.
            if unit.role == .roadblock {
                let forward = VehiclePhysics.forward(yaw: state.yaw)
                for side in [Float(-1.0), Float(1.0)] {
                    let bx = state.position.x + forward.x * 3.55 * side
                    let bz = state.position.z + forward.y * 3.55 * side
                    let gy = collisionWorld.groundHeight(x: bx, z: bz)
                    if abs(gy) <= 0.01 {
                        let barrier = CityPlan.yawTransform(
                            position: SIMD3<Float>(bx, gy + 0.02, bz),
                            yaw: state.yaw + Float.pi * 0.5
                        )
                        grouped[CityProto.roadblockBarrier, default: []].append(barrier)
                    }
                }
            }
        }

        let detailRangeSq: Float = 150.0 * 150.0
        for strip in policeWorld.spikes where strip.active {
            let dx = strip.position.x - focus.x
            let dz = strip.position.y - focus.y
            if dx * dx + dz * dz > detailRangeSq { continue }
            let ground = collisionWorld.groundHeight(x: strip.position.x, z: strip.position.y) + 0.015
            let matrix = CityPlan.yawTransform(
                position: SIMD3<Float>(strip.position.x, ground, strip.position.y), yaw: strip.yaw
            )
            grouped[CityProto.spikeStrip, default: []].append(matrix)
        }

        let heli = policeWorld.helicopter
        if heli.active {
            let bodyMatrix = CityPlan.yawTransform(position: heli.position, yaw: heli.yaw)
                * Renderer.rotationX(0.055) * Renderer.rotationZ(heli.bank)
            grouped[CityProto.heliBody, default: []].append(bodyMatrix)
            let rotorLocal = CityPlan.yawTransform(
                position: SIMD3<Float>(0.0, CityProto.heliRotorLocalY, CityProto.heliRotorLocalZ),
                yaw: heli.rotorPhase
            )
            grouped[CityProto.heliRotor, default: []].append(bodyMatrix * rotorLocal)
            let lensLocal = VehiclePhysics.localMatrix(
                x: 0.0, y: -0.55, z: 2.11, scaleX: 0.36, scaleY: 0.36, scaleZ: 0.30
            )
            grouped[CityProto.headlight, default: []].append(bodyMatrix * lensLocal)
            let target = heli.searchlightTarget
            let ground = collisionWorld.groundHeight(x: target.x, z: target.y) + 0.06
            let poolMatrix = CityPlan.yawTransform(
                position: SIMD3<Float>(target.x, ground, target.y),
                yaw: heli.rotorPhase * 0.15,
                scale: SIMD3<Float>(5.8, 1.0, 5.8)
            )
            grouped[CityProto.searchlight, default: []].append(poolMatrix)
        }
    }

    // MARK: - M7 money, shop and mission draws

    /// Storefronts, dropped cash wads, mission beacons, the waiting taxi fare
    /// and the race rival. Everything reuses the shared prototype library and
    /// stays out of the chunk collision grid.
    private func appendM7Draws(into grouped: inout [Int: [simd_float4x4]], nightFactor: Float, focus: SIMD2<Float>) {
        let storeCullSq: Float = 190.0 * 190.0
        for shop in ShopCatalog.all {
            let dx = shop.center.x - focus.x
            let dz = shop.center.z - focus.y
            if dx * dx + dz * dz > storeCullSq { continue }
            let matrix = CityPlan.yawTransform(position: shop.center, yaw: shop.facingYaw)
            grouped[CityProto.store(kind: shop.kind), default: []].append(matrix)
        }
        let pickupCullSq: Float = 90.0 * 90.0
        for pickup in cashPickups.pickups {
            let dx = pickup.position.x - focus.x
            let dz = pickup.position.y - focus.y
            if dx * dx + dz * dz > pickupCullSq { continue }
            let ground = collisionWorld.groundHeight(x: pickup.position.x, z: pickup.position.y)
            let bob = 0.045 * sinf(pickup.age * 4.2 + Float(pickup.id) * 0.9)
            let scale = 1.55 + 0.08 * sinf(pickup.age * 5.0)
            let matrix = CityPlan.yawTransform(
                position: SIMD3<Float>(pickup.position.x, ground + 0.07 + bob, pickup.position.y),
                yaw: pickup.age * 1.7 + Float(pickup.id) * 0.6,
                scale: SIMD3<Float>(scale, scale, scale)
            )
            grouped[CityProto.cashBundle, default: []].append(matrix)
        }
        appendM12StreetEventDraws(into: &grouped, nightFactor: nightFactor, focus: focus)
        appendM7MissionDraws(into: &grouped, nightFactor: nightFactor, focus: focus)
    }

    /// M12 street events: distinct beacons and vehicles so the owner can spot
    /// a mugging, broken-down car, race flag, checkpoint or cash van.
    private func appendM12StreetEventDraws(into grouped: inout [Int: [simd_float4x4]], nightFactor: Float, focus: SIMD2<Float>) {
        guard interiorWorld.active == nil else { return }
        let cullSq: Float = 170.0 * 170.0
        for event in streetEvents.events {
            let dx = event.position.x - focus.x
            let dz = event.position.y - focus.y
            if dx * dx + dz * dz > cullSq { continue }
            let ground = collisionWorld.groundHeight(x: event.position.x, z: event.position.y)
            let pulse = 1.0 + 0.06 * sinf(lastElapsed * 4.6 + Float(event.id))
            let pos = SIMD3<Float>(event.position.x, ground, event.position.y)
            func beacon(_ proto: Int, offset: SIMD3<Float> = SIMD3<Float>(0, 0.04, 0), scale: SIMD3<Float> = SIMD3<Float>(1, 1, 1)) {
                grouped[proto, default: []].append(CityPlan.yawTransform(
                    position: pos + offset, yaw: lastElapsed * 0.5 + Float(event.id) * 0.7,
                    scale: SIMD3<Float>(pulse, 1.0, pulse) * scale
                ))
            }
            switch event.kind {
            case .mugging:
                beacon(CityProto.missionBeaconGold, scale: SIMD3<Float>(1.2, 1.45, 1.2))
            case .brokenDownCar:
                grouped[CityProto.car(kindIndex: CarKind.coupe.rawValue), default: []].append(CityPlan.yawTransform(
                    position: pos, yaw: 0.62
                ))
                beacon(CityProto.missionBeaconCyan, offset: SIMD3<Float>(0, 2.1, 0), scale: SIMD3<Float>(0.7, 0.8, 0.7))
            case .beachRaceFlag:
                beacon(CityProto.missionBeaconCyan, scale: SIMD3<Float>(0.85, 2.3, 0.85))
                beacon(CityProto.missionBeaconGold, offset: SIMD3<Float>(0, 1.5, 0), scale: SIMD3<Float>(0.5, 0.7, 0.5))
            case .policeCheckpoint:
                beacon(CityProto.missionBeaconGold, scale: SIMD3<Float>(0.85, 1.2, 0.85))
                beacon(CityProto.missionBeaconCyan, offset: SIMD3<Float>(3.0, 0.04, 0.0), scale: SIMD3<Float>(0.85, 1.2, 0.85))
            case .cashVan:
                grouped[CityProto.car(kindIndex: CarKind.van.rawValue), default: []].append(CityPlan.yawTransform(
                    position: pos, yaw: 1.1
                ))
                beacon(CityProto.missionBeaconGold, offset: SIMD3<Float>(0, 2.3, 0), scale: SIMD3<Float>(0.8, 0.9, 0.8))
            }
        }
    }

    private func appendM7MissionDraws(into grouped: inout [Int: [simd_float4x4]], nightFactor: Float, focus: SIMD2<Float>) {
        guard missionWorld.isActive else { return }
        let pulse = 1.0 + 0.045 * sinf(lastElapsed * 4.2)
        let beaconScale = SIMD3<Float>(pulse, 1.0, pulse)
        let markerCullSq: Float = 220.0 * 220.0
        for (index, marker) in missionWorld.mapMarkers.enumerated() {
            let dx = marker.position.x - focus.x
            let dz = marker.position.y - focus.y
            if dx * dx + dz * dz > markerCullSq { continue }
            let ground = collisionWorld.groundHeight(x: marker.position.x, z: marker.position.y)
            let proto = index == 0 ? CityProto.missionBeaconGold : CityProto.missionBeaconCyan
            let matrix = CityPlan.yawTransform(
                position: SIMD3<Float>(marker.position.x, ground + 0.03, marker.position.y),
                yaw: lastElapsed * 0.55 + Float(index) * 0.8,
                scale: beaconScale
            )
            grouped[proto, default: []].append(matrix)
        }
        let kind = missionWorld.activeKind
        // Rival coupe during the night street race.
        let rival = missionWorld.rival
        if kind == .streetRace && missionWorld.stage >= 1 && rival.active && !rival.finished {
            let ground = collisionWorld.groundHeight(x: rival.position.x, z: rival.position.y)
            let def = CarCatalog.definition(for: .coupe)
            let body = CityPlan.yawTransform(
                position: SIMD3<Float>(rival.position.x, ground, rival.position.y),
                yaw: rival.yaw
            )
            grouped[CityProto.car(kindIndex: CarKind.coupe.rawValue), default: []].append(body)
            let hw = def.halfWidth * 0.86
            // M30: rival wheels sit flush with the fender.
            // M28 history marker: hw - 0.02 - wheelWidth * 0.5
            // M31: shared wheel fit rules.
            let wheelWidth = M31VehicleCraft.wheelWidth(for: .coupe)
            let wheelX = M32BodyCraft.wheelTrackX(def: def, kind: .coupe)
            let axleZ = def.wheelbase * 0.5
            let spin = rival.elapsed * rival.speed / max(def.wheelRadius, 0.1)
            for sx in [Float(-1.0), Float(1.0)] {
                for sz in [Float(-1.0), Float(1.0)] {
                    let wheel = VehiclePhysics.wheelMatrix(
                        x: sx * wheelX, y: def.wheelRadius, z: sz * axleZ,
                        width: wheelWidth, radius: def.wheelRadius, spin: spin
                    )
                    grouped[CityProto.carWheel, default: []].append(body * wheel)
                }
            }
            let lampX = hw * 0.66
            let lampZ = def.halfLength - 0.20
            for sx in [Float(-1.0), Float(1.0)] {
                let headLocal = VehiclePhysics.localMatrix(
                    x: sx * lampX, y: def.headlightY, z: lampZ,
                    scaleX: 0.36, scaleY: 0.16, scaleZ: 0.10
                )
                grouped[CityProto.headlight, default: []].append(body * headLocal)
                let tailLocal = VehiclePhysics.localMatrix(
                    x: sx * lampX, y: def.taillightY, z: -lampZ,
                    scaleX: 0.42, scaleY: 0.14, scaleZ: 0.09
                )
                grouped[CityProto.taillight, default: []].append(body * tailLocal)
            }
            if nightFactor > 0.35 {
                let beamBase = CityPlan.yawTransform(
                    position: SIMD3<Float>(rival.position.x, ground + 0.022, rival.position.y),
                    yaw: rival.yaw
                )
                for sx in [Float(-1.0), Float(1.0)] {
                    let beamLocal = VehiclePhysics.localMatrix(
                        x: sx * hw * 0.56, y: 0.0, z: def.halfLength + 0.04,
                        scaleX: 1.0, scaleY: 1.0, scaleZ: 1.0
                    )
                    grouped[CityProto.headlightBeam, default: []].append(beamBase * beamLocal)
                }
            }
        }
    }

    /// One simulation step for the M7 layer: store prompt, cash pickups and
    /// pickup bend, busted cash loss, mission progress and cooldown timers.
    private func updateM7Simulation(deltaTime: Float, playerPoint: SIMD2<Float>, focusPoint: SIMD2<Float>) {
        if policeWorld.stars > lastAudioWantedStars {
            emitAudioCue(.wantedStar)
        }
        lastAudioWantedStars = policeWorld.stars
        registerCooldown = max(0.0, registerCooldown - deltaTime)
        if policeWorld.arrestCount > lastArrestCount {
            lastArrestCount = policeWorld.arrestCount
            handlePlayerBusted()
        }
        if drivenCarIndex == nil && pendingEnterCarIndex == nil {
            nearShop = ShopCatalog.nearestShop(to: playerPoint, maxDistance: ShopCatalog.promptRange)
        } else {
            nearShop = nil
        }
        cashPickups.update(deltaTime: deltaTime)
        let playerInCar = drivenCarIndex != nil || pendingEnterCarIndex != nil
        let collected = cashPickups.collectNear(playerPosition: playerPoint, inCar: playerInCar)
        if !collected.isEmpty {
            let amount = collected.reduce(0) { $0 + $1.amount }
            economy.addCash(amount)
            persistEconomy()
            recordCashPopup(amount)
            emitAudioCue(.cashPickup)
            cashPickupAnimationTimer = 0.46
        }
        if cashPickupAnimationTimer > 0.0 {
            cashPickupAnimationTimer = max(0.0, cashPickupAnimationTimer - deltaTime)
            let phase = min(max(cashPickupAnimationTimer / 0.46, 0.0), 1.0)
            characterAnimation.pickupBlend = playerInCar ? 0.0 : sinf(phase * Float.pi)
        } else if characterAnimation.pickupBlend != 0.0 {
            characterAnimation.pickupBlend = 0.0
        }
        var drivenCarSpeed: Float = 0.0
        if let index = drivenCarIndex, index >= 0, index < carWorld.count {
            drivenCarSpeed = abs(carWorld.cars[index].state.speed)
        }
        let missionContext = MissionPlayerContext(
            position: focusPoint,
            inCar: drivenCarIndex != nil,
            carSpeed: drivenCarSpeed.isFinite ? drivenCarSpeed : 0.0,
            wantedStars: policeWorld.stars,
            busted: false
        )
        if let result = missionWorld.update(deltaTime: deltaTime, context: missionContext) {
            handleMissionResult(result)
        }
        let courierPayout = missionWorld.takePendingPayout()
        if courierPayout > 0 {
            economy.addCash(courierPayout)
            persistEconomy()
            recordCashPopup(courierPayout)
            emitAudioCue(.cashPickup)
            postMessage("Courier parcel delivered: +$\(courierPayout).")
        }
        if missionWorld.consumeBountyPoliceCall() {
            _ = policeWorld.reportBountyCallM29()
            emitAudioCue(.wantedStar)
            postMessage("Bounty target called the police! Wanted +1.")
        }
    }

    private func damagePlayer(_ amount: Float) {
        guard amount.isFinite, amount > 0.0, !playerDown.active else { return }
        lastPlayerDamageTime = lastElapsed
        let absorbed = min(playerArmor, amount * 0.45)
        playerArmor = max(0.0, playerArmor - absorbed)
        playerHealth = max(0.0, playerHealth - (amount - absorbed))
        if playerHealth <= 0.0 { triggerWasted() }
    }

    /// One simulation step for M12: interior fades and teleports, street
    /// events, property upkeep, health regen, traffic damage and respawn.
    private func updateM12Simulation(deltaTime: Float, playerPoint: SIMD2<Float>, focusPoint: SIMD2<Float>) {
        if m12MessageTimer > 0.0 {
            m12MessageTimer = max(0.0, m12MessageTimer - deltaTime)
            if m12MessageTimer <= 0.0 { m12Message = "" }
        }
        if playerDown.active {
            if playerDown.update(deltaTime: deltaTime) {
                finishRespawn()
            }
            return
        }
        if let event = interiorWorld.update(deltaTime: deltaTime) {
            switch event {
            case .entered(let id):
                let def = InteriorCatalog.definition(id)
                let origin = def.origin
                let spawn = def.spawnPoint
                playerState.position = SIMD3<Float>(origin.x + spawn.x, 0.0, origin.y + spawn.y)
                playerState.yaw = Float.pi
                playerState.horizontalVelocity = SIMD2<Float>(0, 0)
                playerState.verticalVelocity = 0.0
                playerState.speed = 0.0
                playerState.grounded = true
                playerState.isSprinting = false
                orbitYaw = Float.pi
                orbitPitch = ThirdPersonCamera.defaultPitch
                cameraDistance = min(ThirdPersonCamera.defaultDistance, 4.4)
                interiorPolice.reset()
                pendingInteriorArrest = false
                moveInput = SIMD2<Float>(0, 0)
                runHeld = false
                sprintHeld = false
                jumpRequested = false
                m12Message = "\(def.name) · \(def.soundProfile.title)"
                m12MessageTimer = 2.6
            case .exited(let id):
                let saved = interiorWorld.savedStreetPoint
                let yaw = interiorWorld.savedStreetYaw
                placePlayerOnStreet(saved, yaw: yaw)
                interiorPolice.reset()
                pendingInteriorArrest = false
                _ = id
            }
        }
        let streetPoint = interiorWorld.activeDefinition?.streetDoor ?? playerPoint
        let nightNow = effectiveNightFactor(at: DayNightCycle.timeOfDay(at: lastElapsed))
        let eventContext = StreetEventContext(
            player: streetPoint,
            onFoot: drivenCarIndex == nil && pendingEnterCarIndex == nil,
            insideInterior: interiorWorld.active != nil || interiorWorld.phase != .outside,
            wantedStars: policeWorld.stars,
            nightFactor: nightNow
        )
        let eventUpdate = streetEvents.update(deltaTime: deltaTime, context: eventContext)
        if let kind = eventUpdate.triggered {
            postMessage("\(StreetEventCatalog.location(for: kind).title) · TAP USE")
        }
        if let readyID = streetEvents.readyEventID, let event = streetEvents.event(withID: readyID) {
            let loc = StreetEventCatalog.location(for: event.kind)
            if simd_distance(event.position, streetPoint) > loc.radius + 4.5 && interiorWorld.active == nil {
                _ = readyID
            }
        }
        let gameDay = PropertyCatalog.gameDay(elapsed: lastElapsed)
        if let charge = economy.processUpkeep(gameDay: gameDay, elapsed: lastElapsed) {
            persistEconomy()
            if charge.paid > 0 { recordCashPopup(-charge.paid) }
            if charge.missed {
                postMessage("Upkeep missed: paid $\(charge.paid) of $\(charge.due).")
            } else {
                postMessage("Weekly upkeep paid: $\(charge.paid).")
            }
        }
        if interiorWorld.phase == .outside && drivenCarIndex == nil && pendingEnterCarIndex == nil {
            var hitByCar = false
            for car in carWorld.cars where !car.parked && abs(car.state.speed) > 3.0 {
                let dx = car.state.position.x - playerPoint.x
                let dz = car.state.position.z - playerPoint.y
                let reach = max(car.definition.halfWidth, 1.1) + 0.65
                if dx * dx + dz * dz < reach * reach { hitByCar = true; break }
            }
            if hitByCar && lastElapsed - lastPlayerDamageTime > 1.1 {
                damagePlayer(24.0)
                emitAudioCue(.crash(intensity: 0.4))
            }
        }
        // M13 health: slow regen only out of danger, using the shared rules.
        var inDanger = policeWorld.stars > 0 || policeWorld.killHeatTimer > 0.0 || !policeWorld.recentShots.isEmpty
        if !inDanger {
            let dangerSq = HealthRules.dangerRadius * HealthRules.dangerRadius
            for officer in policeWorld.officers where officer.active {
                let dx = officer.position.x - playerPoint.x
                let dz = officer.position.z - playerPoint.y
                if dx * dx + dz * dz <= dangerSq { inDanger = true; break }
            }
        }
        if playerHealth < HealthRules.maxHealth && lastElapsed - lastPlayerDamageTime > HealthRules.regenDelay {
            playerHealth = HealthRules.regenerate(
                health: playerHealth,
                timeSinceDamage: lastElapsed - lastPlayerDamageTime,
                inDanger: inDanger,
                deltaTime: deltaTime
            )
        }
        _ = focusPoint
    }


    // MARK: - M14 first-person viewmodel

    private func updateM14ViewModel(deltaTime dt: Float, onFoot: Bool, equipped: WeaponID) {
        let held = onFoot ? M14HeldWeapon.from(equipped) : .none
        let yawDelta = PlayerController.wrapAngle(orbitYaw - m14LastOrbitYaw)
        let pitchDelta = orbitPitch - m14LastOrbitPitch
        m14LastOrbitYaw = orbitYaw
        m14LastOrbitPitch = orbitPitch
        let look = SIMD2<Float>(
            yawDelta.isFinite ? min(max(yawDelta, -0.25), 0.25) : 0.0,
            pitchDelta.isFinite ? min(max(pitchDelta, -0.25), 0.25) : 0.0
        )
        let shotFired = weaponFire.shotSerial != m14ShotSerial
        m14ShotSerial = weaponFire.shotSerial
        let reloadFraction: Float
        if weaponFire.reloadTimer > 0.0, let reloadWeapon = weaponFire.reloadWeapon {
            let total = max(WeaponCatalog.definition(for: reloadWeapon).reloadTime, 0.01)
            reloadFraction = 1.0 - min(max(weaponFire.reloadTimer / total, 0.0), 1.0)
        } else {
            reloadFraction = 0.0
        }
        var next = m14ViewModelAnimator.update(
            deltaTime: dt,
            weapon: held,
            onFoot: onFoot,
            speed: playerState.speed,
            sprinting: playerState.isSprinting,
            grounded: playerState.grounded,
            aiming: weaponFire.aimHeld && equipped.isFirearm && onFoot,
            reloadFraction: reloadFraction,
            lookDelta: look,
            shotFired: shotFired
        )
        next.shoulderLeft = cameraShoulderLeft
        m14ViewModelState = next
    }

    // MARK: - M13 combat simulation

    private func updateM13Simulation(deltaTime dt: Float, playerPoint: SIMD2<Float>, focusPoint: SIMD2<Float>) {
        layLowOutfitTimer = max(0.0, layLowOutfitTimer - dt)
        gunCallCooldown = max(0.0, gunCallCooldown - dt)
        gunAlertTimer = max(0.0, gunAlertTimer - dt)
        hitMarkerTimer = max(0.0, hitMarkerTimer - dt * 3.5)
        // Police phone calls at 3+ stars.
        if dispatchState.update(
            deltaTime: dt, stars: policeWorld.stars,
            playerDown: playerDown.active, insideInterior: interiorWorld.active != nil
        ) {
            emitAudioCue(.policePhoneCall)
            emitAudioCue(.policeRadio)
            postMessage(PoliceDispatchState.message())
        }
        // Weapon fire timers: reload completion and recoil settle.
        if economy.updateWeaponFire(state: &weaponFire, deltaTime: dt) {
            persistEconomy()
            postMessage("Reload complete.")
        }
        // Police shots: pooled visuals and hit damage. A down player is skipped.
        if !playerDown.active && !policeWorld.recentShots.isEmpty {
            var playedShot = false
            for shot in policeWorld.recentShots {
                let dx = shot.target.x - shot.origin.x
                let dz = shot.target.z - shot.origin.z
                combatEffects.spawnMuzzle(position: shot.origin, yaw: atan2f(dx, dz), scale: 0.92)
                combatEffects.spawnTracer(from: shot.origin, to: shot.target)
                if shot.hit && !meleeState.isInvulnerable {
                    damagePlayer(shot.damage)
                }
                if !playedShot {
                    playedShot = true
                    emitAudioCue(.policeShot)
                }
            }
        }
        combatEffects.update(deltaTime: dt, focus: focusPoint, groundAt: { x, z in
            self.collisionWorld.groundHeight(x: x, z: z)
        })
        guard !playerDown.active else {
            pendingAttack = false
            pendingHeavy = false
            pendingReload = false
            pendingDodge = false
            weaponFire.aimHeld = false
            updateM14ViewModel(deltaTime: dt, onFoot: false, equipped: economy.equippedWeapon)
            return
        }
        let equipped = economy.equippedWeapon
        let onFoot = drivenCarIndex == nil && pendingEnterCarIndex == nil
            && interiorWorld.phase == .outside && interiorWorld.active == nil
        updateM14ViewModel(deltaTime: dt, onFoot: onFoot, equipped: equipped)
        if let contact = meleeState.update(deltaTime: dt), onFoot {
            resolveMeleeContact(contact, playerPoint: playerPoint)
        }
        if pendingReload {
            pendingReload = false
            if onFoot && equipped.isFirearm {
                if economy.startWeaponReload(state: &weaponFire) {
                    emitAudioCue(.uiClick)
                } else {
                    emitAudioCue(.uiClick)
                    postMessage("Magazine is full or there is no spare ammo.")
                }
            }
        }
        if pendingAttack {
            pendingAttack = false
            let heavy = pendingHeavy
            pendingHeavy = false
            if onFoot {
                if equipped.isFirearm {
                    if weaponFire.reloadTimer > 0.0 {
                        postMessage("RELOADING...")
                    } else if economy.loadout.magazine(for: equipped) <= 0 {
                        if economy.loadout.reserve(for: equipped) > 0 {
                            if economy.startWeaponReload(state: &weaponFire) { emitAudioCue(.uiClick) }
                        } else {
                            emitAudioCue(.uiClick)
                            postMessage("OUT OF AMMO · Palms Hardware sells ammo boxes.")
                        }
                    } else {
                        fireCurrentWeapon(playerPoint: playerPoint)
                    }
                } else {
                    playerState.yaw = orbitYaw
                    if !meleeState.start(heavy ? .heavy : .punch) {
                        // M29: buffer a tap that lands during cooldown so PUNCH feels responsive.
                        attackBufferTimer = 0.30
                    }
                }
            }
        } else {
            pendingHeavy = false
        }
        if attackBufferTimer > 0.0 {
            attackBufferTimer = max(0.0, attackBufferTimer - dt)
            if onFoot && !equipped.isFirearm && meleeState.activeMove == nil && meleeState.start(.punch) {
                attackBufferTimer = 0.0
            }
        }
        if pendingDodge {
            pendingDodge = false
            if onFoot && meleeState.start(.dodge) {
                let forward = SIMD2<Float>(sinf(playerState.yaw), cosf(playerState.yaw))
                playerState.horizontalVelocity += forward * 3.2
            }
        }
        if weaponFire.aimHeld && onFoot && meleeState.activeMove == nil {
            playerState.yaw = orbitYaw
        }
        // Drawn firearm: nearby people react. Callers raise one star when the
        // police are told, with a cooldown so one report is enough.
        if onFoot && equipped.isFirearm && gunAlertTimer <= 0.0 {
            gunAlertTimer = 1.2
            let called = pedestrians.reactToGun(player: playerPoint, isAiming: weaponFire.aimHeld)
            if called > 0 && gunCallCooldown <= 0.0 {
                gunCallCooldown = 20.0
                let before = policeWorld.stars
                _ = policeWorld.reportAssaultM29(civilian: true)
                if policeWorld.stars > before {
                    emitAudioCue(.policePhoneCall)
                    emitAudioCue(.wantedStar)
                    postMessage("A witness called the police about the gun.")
                }
            }
        }
    }

    private func resolveMeleeContact(_ contact: MeleeContact, playerPoint: SIMD2<Float>) {
        let forward = SIMD2<Float>(sinf(playerState.yaw), cosf(playerState.yaw))
        let minDot = cosf(contact.coneDegrees * 0.5 * Float.pi / 180.0)
        let reach = contact.range + 0.45
        var bestPed: Int? = nil
        var bestPedDist = Float.greatestFiniteMagnitude
        for (index, ped) in pedestrians.peds.enumerated() where !ped.combatDead {
            let pos = SIMD2<Float>(ped.position.x, ped.position.z)
            let delta = pos - playerPoint
            let d = simd_length(delta)
            guard d > 0.001, d <= reach, simd_dot(delta / d, forward) >= minDot else { continue }
            if d < bestPedDist { bestPedDist = d; bestPed = index }
        }
        var bestOfficer: Int? = nil
        var bestOfficerDist = Float.greatestFiniteMagnitude
        var bestOfficerPos = SIMD2<Float>(0, 0)
        for (index, officer) in policeWorld.officers.enumerated() where officer.active && !officer.combatDead {
            let pos = SIMD2<Float>(officer.position.x, officer.position.z)
            let delta = pos - playerPoint
            let d = simd_length(delta)
            guard d > 0.001, d <= reach, simd_dot(delta / d, forward) >= minDot else { continue }
            if d < bestOfficerDist {
                bestOfficerDist = d
                bestOfficer = index
                bestOfficerPos = pos
            }
        }
        let heavy = contact.move == .heavy
        if let index = bestPed, bestPedDist <= bestOfficerDist {
            let isCop = pedestrians.peds[index].role == .footPatrol
            guard let outcome = pedestrians.applyMeleeHit(index: index, contact: contact) else { return }
            emitAudioCue(heavy ? .bodyHit : .punchHit)
            combatEffects.spawnImpact(
                position: SIMD3<Float>(outcome.position.x, collisionWorld.groundHeight(x: outcome.position.x, z: outcome.position.y) + 1.15, outcome.position.y),
                kind: .blood
            )
            hitMarkerTimer = 1.0
            let before = policeWorld.stars
            if outcome.killed {
                _ = policeWorld.reportKillingM29(civilian: !isCop)
            } else {
                _ = policeWorld.reportAssaultM29(civilian: !isCop)
            }
            if policeWorld.stars > before {
                emitAudioCue(.wantedStar)
                emitAudioCue(.policeRadio)
            }
        } else if let index = bestOfficer, index < policeWorld.officers.count {
            let source: DamageSource = heavy ? .heavyPunch : .punch
            guard let outcome = policeWorld.applyOfficerDamage(index: index, damage: contact.damage, source: source) else { return }
            emitAudioCue(heavy ? .bodyHit : .punchHit)
            combatEffects.spawnImpact(
                position: SIMD3<Float>(bestOfficerPos.x, collisionWorld.groundHeight(x: bestOfficerPos.x, z: bestOfficerPos.y) + 1.15, bestOfficerPos.y),
                kind: .blood
            )
            hitMarkerTimer = 1.0
            let before = policeWorld.stars
            if outcome.killed {
                _ = policeWorld.reportKillingM29(civilian: false)
            } else {
                _ = policeWorld.reportAssaultM29(civilian: false)
            }
            if policeWorld.stars > before {
                emitAudioCue(.wantedStar)
                emitAudioCue(.policeRadio)
            }
        } else {
            // M29: a punch also hits a nearby car and damages the zone in front of the player.
            var bestCar: Int? = nil
            var bestCarDist = Float.greatestFiniteMagnitude
            var bestCarPos = SIMD2<Float>(0, 0)
            for (index, car) in carWorld.cars.enumerated() where index != drivenCarIndex {
                let pos = SIMD2<Float>(car.state.position.x, car.state.position.z)
                let delta = pos - playerPoint
                let d = simd_length(delta)
                let carReach = reach + car.definition.collisionRadius + 0.55
                guard d > 0.001, d <= carReach, simd_dot(delta / d, forward) >= minDot - 0.15 else { continue }
                if d < bestCarDist { bestCarDist = d; bestCar = index; bestCarPos = pos }
            }
            if let index = bestCar {
                let car = carWorld.cars[index]
                let dx = playerPoint.x - car.state.position.x
                let dz = playerPoint.y - car.state.position.z
                let c = cosf(-car.state.yaw), sn = sinf(-car.state.yaw)
                let localX = dx * c - dz * sn
                let localZ = dx * sn + dz * c
                let zone: VehicleImpactZone
                if localZ > car.definition.halfLength * 0.42 { zone = .front }
                else if localZ < -car.definition.halfLength * 0.42 { zone = .rear }
                else if localX >= 0 { zone = .right }
                else { zone = .left }
                carWorld.addDamage(index, amount: contact.damage * 0.35, zone: zone)
                emitAudioCue(heavy ? .bodyHit : .punchHit)
                combatEffects.spawnImpact(
                    position: SIMD3<Float>(bestCarPos.x, collisionWorld.groundHeight(x: bestCarPos.x, z: bestCarPos.y) + 0.85, bestCarPos.y),
                    kind: .metal
                )
                hitMarkerTimer = 1.0
                let before = policeWorld.stars
                _ = policeWorld.reportCrimeM29(.damageProperty)
                if policeWorld.stars > before {
                    emitAudioCue(.wantedStar)
                    emitAudioCue(.policeRadio)
                }
            }
        }
    }

    private func fireCurrentWeapon(playerPoint: SIMD2<Float>) {
        guard let shot = economy.fireWeapon(aiming: weaponFire.aimHeld, state: &weaponFire) else { return }
        persistEconomy()
        playerState.yaw = orbitYaw
        let weapon = WeaponCatalog.definition(for: shot.weapon)
        let yaw = orbitYaw
        let fwd = SIMD2<Float>(sinf(yaw), cosf(yaw))
        let right = SIMD2<Float>(cosf(yaw), -sinf(yaw))
        let ground = playerState.position.y
        let muzzle = SIMD3<Float>(
            playerState.position.x + right.x * 0.22 + fwd.x * 0.55,
            ground + 1.34,
            playerState.position.z + right.y * 0.22 + fwd.y * 0.55
        )
        characterAnimation.recoilTimer = M16AnimationCatalog.recoilDuration
        combatEffects.spawnMuzzle(position: muzzle, yaw: yaw, scale: shot.weapon == .shotgun ? 1.45 : 1.0)
        emitAudioCue(shot.weapon == .shotgun ? .gunshotShotgun : .gunshotPistol)
        let seedBase = shot.serial &* 13 &+ Int(lastElapsed * 1000.0)
        var wantedReported = false
        for pellet in 0..<shot.pellets {
            let dir = ShotSpreadRules.direction(
                yaw: yaw, spreadDegrees: shot.spreadDegrees, pellet: pellet, serial: seedBase
            )
            resolveBullet(
                weapon: weapon, shot: shot, direction: dir, muzzle: muzzle,
                pellet: pellet, serial: seedBase, wantedReported: &wantedReported
            )
        }
        let casing = SIMD3<Float>(muzzle.x - right.x * 0.10, muzzle.y + 0.06, muzzle.z - right.y * 0.10)
        combatEffects.spawnCasing(position: casing, facingYaw: yaw)
        _ = playerPoint
    }

    private func resolveBullet(
        weapon: WeaponDefinition,
        shot: WeaponShot,
        direction dir: SIMD2<Float>,
        muzzle: SIMD3<Float>,
        pellet: Int,
        serial: Int,
        wantedReported: inout Bool
    ) {
        let origin2 = SIMD2<Float>(muzzle.x, muzzle.z)
        let maxRange = weapon.range
        // First wall along the shot by coarse sampling and binary refine.
        var wallT = maxRange
        var previousT: Float = 0.0
        let steps = 7
        for step in 1...steps {
            let t = maxRange * Float(step) / Float(steps)
            let point = origin2 + dir * t
            if PoliceEngagementRules.wallBlocks(from: origin2, to: point, world: collisionWorld) {
                var lo = previousT
                var hi = t
                for _ in 0..<5 {
                    let mid = (lo + hi) * 0.5
                    let pm = origin2 + dir * mid
                    if PoliceEngagementRules.wallBlocks(from: origin2, to: pm, world: collisionWorld) {
                        hi = mid
                    } else {
                        lo = mid
                    }
                }
                wallT = hi
                break
            }
            previousT = t
        }
        var bestT = wallT
        var targetKind = 0
        var targetIndex = -1
        for (index, ped) in pedestrians.peds.enumerated() where !ped.combatDead {
            let pos = SIMD2<Float>(ped.position.x, ped.position.z)
            let to = pos - origin2
            let along = simd_dot(to, dir)
            guard along > 0.3, along < bestT else { continue }
            let lateral = abs(to.x * dir.y - to.y * dir.x)
            guard lateral <= 0.50 else { continue }
            bestT = along
            targetKind = 1
            targetIndex = index
        }
        for (index, officer) in policeWorld.officers.enumerated() where officer.active && !officer.combatDead {
            let pos = SIMD2<Float>(officer.position.x, officer.position.z)
            let to = pos - origin2
            let along = simd_dot(to, dir)
            guard along > 0.3, along < bestT else { continue }
            let lateral = abs(to.x * dir.y - to.y * dir.x)
            guard lateral <= 0.50 else { continue }
            bestT = along
            targetKind = 2
            targetIndex = index
        }
        for (index, car) in carWorld.cars.enumerated() {
            let def = car.definition
            let center = SIMD2<Float>(car.state.position.x, car.state.position.z)
            let fwd = SIMD2<Float>(sinf(car.state.yaw), cosf(car.state.yaw))
            let right = SIMD2<Float>(cosf(car.state.yaw), -sinf(car.state.yaw))
            let relO = origin2 - center
            let oLocal = SIMD2<Float>(simd_dot(relO, right), simd_dot(relO, fwd))
            let dLocal = SIMD2<Float>(simd_dot(dir, right), simd_dot(dir, fwd))
            var tMin: Float = 0.0
            var tMax: Float = bestT
            var ok = true
            for axis in 0..<2 {
                let o = axis == 0 ? oLocal.x : oLocal.y
                let d = axis == 0 ? dLocal.x : dLocal.y
                let h = (axis == 0 ? def.halfWidth : def.halfLength) + 0.08
                if abs(d) < 0.0001 {
                    if abs(o) > h { ok = false; break }
                } else {
                    var t1 = (-h - o) / d
                    var t2 = (h - o) / d
                    if t1 > t2 { swap(&t1, &t2) }
                    tMin = max(tMin, t1)
                    tMax = min(tMax, t2)
                    if tMin > tMax { ok = false; break }
                }
            }
            if ok && tMin > 0.2 && tMin < bestT {
                bestT = tMin
                targetKind = 3
                targetIndex = index
            }
        }
        let hitPoint2 = origin2 + dir * bestT
        let hitY = muzzle.y - 0.06
        let hitPos = SIMD3<Float>(hitPoint2.x, hitY, hitPoint2.y)
        switch targetKind {
        case 1:
            let ped = pedestrians.peds[targetIndex]
            let isCop = ped.role == .footPatrol
            let aimOffset = Float(abs((serial + pellet * 17) % 21) - 10) / 10.0 * 0.55
            let zone = HitReactionRules.zoneFor(aimHeight: 0.95 + aimOffset, targetHeight: 1.8)
            let source: DamageSource = weapon.id == .shotgun ? .shotgun : .pistol
            if let outcome = pedestrians.applyBulletHit(
                index: targetIndex, weapon: weapon, zone: zone, distance: bestT, source: source
            ) {
                let effectPos = SIMD3<Float>(ped.position.x, ped.position.y + 1.05, ped.position.z)
                combatEffects.spawnImpact(position: effectPos, kind: .blood)
                hitMarkerTimer = 1.0
                emitAudioCue(.bodyHit)
                if !wantedReported {
                    wantedReported = true
                    let before = policeWorld.stars
                    if outcome.killed {
                        _ = policeWorld.reportKillingM29(civilian: !isCop)
                    } else {
                        _ = policeWorld.reportAssaultM29(civilian: !isCop)
                    }
                    if policeWorld.stars > before {
                        emitAudioCue(.wantedStar)
                        emitAudioCue(.policeRadio)
                    }
                }
            }
        case 2:
            let officer = policeWorld.officers[targetIndex]
            let aimOffset = Float(abs((serial + pellet * 13) % 21) - 10) / 10.0 * 0.55
            let zone = HitReactionRules.zoneFor(aimHeight: 0.95 + aimOffset, targetHeight: 1.8)
            let damage = WeaponRules.damage(weapon: weapon, zone: zone, distance: bestT)
            let source: DamageSource = weapon.id == .shotgun ? .shotgun : .pistol
            let effectPos = SIMD3<Float>(officer.position.x, officer.position.y + 1.05, officer.position.z)
            combatEffects.spawnImpact(position: effectPos, kind: .blood)
            hitMarkerTimer = 1.0
            emitAudioCue(.bodyHit)
            if let outcome = policeWorld.applyOfficerDamage(index: targetIndex, damage: damage, source: source), !wantedReported {
                wantedReported = true
                let before = policeWorld.stars
                if outcome.killed {
                    _ = policeWorld.reportKillingM29(civilian: false)
                } else {
                    _ = policeWorld.reportAssaultM29(civilian: false)
                }
                if policeWorld.stars > before {
                    emitAudioCue(.wantedStar)
                    emitAudioCue(.policeRadio)
                }
            }
        case 3:
            let car = carWorld.cars[targetIndex]
            let def = car.definition
            let center = SIMD2<Float>(car.state.position.x, car.state.position.z)
            let fwd = SIMD2<Float>(sinf(car.state.yaw), cosf(car.state.yaw))
            let right = SIMD2<Float>(cosf(car.state.yaw), -sinf(car.state.yaw))
            let rel = hitPoint2 - center
            let lx = simd_dot(rel, right)
            let lz = simd_dot(rel, fwd)
            let roll = abs((serial + pellet * 7 + targetIndex * 3) % 10)
            let localY: Float
            if roll < 2 {
                localY = def.wheelRadius + 0.04
            } else if roll < 6 {
                localY = def.headlightY + 0.42
            } else if roll < 8 {
                localY = def.headlightY + 0.02
            } else {
                localY = def.headlightY + 0.26
            }
            let part = CarBulletRules.part(forLocalPoint: SIMD3<Float>(lx, localY, lz), definition: def)
            if let result = carWorld.applyBulletHit(index: targetIndex, part: part, seed: serial + pellet) {
                let effectPos = SIMD3<Float>(hitPoint2.x, max(hitY, def.headlightY), hitPoint2.y)
                switch part {
                case .glass:
                    combatEffects.spawnImpact(position: effectPos, kind: .glass)
                    emitAudioCue(.impactGlass)
                case .tyre:
                    combatEffects.spawnImpact(position: effectPos, kind: .dust)
                    emitAudioCue(.impactMetal)
                default:
                    combatEffects.spawnImpact(position: effectPos, kind: .metal)
                    emitAudioCue(.impactMetal)
                }
                if result.glassShattered || result.part == .lamp {
                    emitAudioCue(.impactGlass)
                }
            }
        default:
            if wallT < maxRange {
                let ground = collisionWorld.groundHeight(x: hitPoint2.x, z: hitPoint2.y)
                let pos = SIMD3<Float>(hitPoint2.x, max(hitY, ground + 0.3), hitPoint2.y)
                combatEffects.spawnImpact(position: pos, kind: .dust)
            } else {
                let ground = collisionWorld.groundHeight(x: hitPoint2.x, z: hitPoint2.y)
                combatEffects.spawnImpact(position: SIMD3<Float>(hitPoint2.x, ground + 0.05, hitPoint2.y), kind: .dust)
            }
        }
        combatEffects.spawnTracer(from: muzzle, to: hitPos)
    }

    private func appendM13EffectDraws(into grouped: inout [Int: [simd_float4x4]], focus: SIMD2<Float>) {
        _ = focus
        for tracer in combatEffects.tracers {
            let progress = min(max(tracer.age / max(tracer.life, 0.001), 0.0), 1.0)
            let head = tracer.start + (tracer.end - tracer.start) * min(progress * 1.6, 1.0)
            let mid = (tracer.start + head) * 0.5
            let dx = tracer.end.x - tracer.start.x
            let dz = tracer.end.z - tracer.start.z
            let len = max(sqrtf(dx * dx + dz * dz) * min(progress * 1.6, 1.0), 0.08)
            let yaw = atan2f(dx, dz)
            let thick: Float = 0.028 * (1.0 - progress * 0.45)
            grouped[CityProto.m13Tracer, default: []].append(
                CityPlan.yawTransform(position: mid, yaw: yaw, scale: SIMD3<Float>(thick, thick, len))
            )
        }
        for muzzle in combatEffects.muzzles {
            let progress = min(max(muzzle.age / max(muzzle.life, 0.001), 0.0), 1.0)
            let s = muzzle.scale * max(0.16, 0.42 - progress * 0.24)
            grouped[CityProto.m13MuzzleFlash, default: []].append(
                CityPlan.yawTransform(position: muzzle.position, yaw: muzzle.yaw, scale: SIMD3<Float>(s, s, s * 1.4))
            )
        }
        for impact in combatEffects.impacts {
            let progress = min(max(impact.age / max(impact.life, 0.001), 0.0), 1.0)
            let proto: Int
            let base: Float
            switch impact.kind {
            case .spark, .metal:
                proto = CityProto.m13Spark
                base = 0.11
            case .glass:
                proto = CityProto.m13Spark
                base = 0.07
            case .dust:
                proto = CityProto.m13Dust
                base = 0.22
            case .blood:
                proto = CityProto.m13Blood
                base = 0.10
            }
            let s = max(0.01, base * (0.6 + progress * 1.7) * (1.0 - progress * 0.35))
            grouped[proto, default: []].append(
                CityPlan.yawTransform(position: impact.position, yaw: Float(impact.age * 9.0), scale: SIMD3<Float>(repeating: s))
            )
        }
        for casing in combatEffects.casings {
            let s: Float = 0.045
            grouped[CityProto.m13Casing, default: []].append(
                CityPlan.yawTransform(position: casing.position, yaw: casing.yaw + casing.age * 14.0, scale: SIMD3<Float>(s, s * 0.7, s * 1.5))
            )
        }
    }

    private func fallAngle(dead: Bool, reaction: HitReactionKind) -> Float {
        if dead { return 1.45 }
        switch reaction {
        case .knockdown: return 1.35
        case .getUp: return 0.65
        case .stagger: return 0.20
        case .flinch: return 0.07
        case .none: return 0.0
        }
    }

    private func tiltedPose(_ pose: CharacterPoseResult, base: SIMD3<Float>, yaw: Float, angle: Float) -> CharacterPoseResult {
        guard abs(angle) > 0.005 else { return pose }
        let pivot = CityPlan.yawTransform(position: base, yaw: yaw)
        let tiltWorld = pivot * Renderer.rotationX(-angle) * simd_inverse(pivot)
        let parts = pose.parts.map { CharacterPartInstance(prototype: $0.prototype, transform: tiltWorld * $0.transform) }
        return CharacterPoseResult(
            parts: parts,
            leftFootSoleY: pose.leftFootSoleY, rightFootSoleY: pose.rightFootSoleY,
            leftHandForward: pose.leftHandForward, rightHandForward: pose.rightHandForward,
            headHeight: pose.headHeight, hipsHeight: pose.hipsHeight, rootLift: pose.rootLift,
            leftHandTransform: tiltWorld * pose.leftHandTransform,
            rightHandTransform: tiltWorld * pose.rightHandTransform
        )
    }

    /// True when a position falls in a deterministic puddle cell while it is
    /// raining or the roads are still wet.
    private func isInPuddle(x: Float, z: Float) -> Bool {
        guard frameWeather.wetness > 0.25 || frameWeather.rainIntensity > 0.15 else { return false }
        guard x.isFinite, z.isFinite else { return false }
        let cellX = Int(floorf(x / 11.0))
        let cellZ = Int(floorf(z / 11.0))
        let hash = (cellX &* 73856093) ^ (cellZ &* 19349663)
        return ((hash & 0x7fffffff) % 5) == 0
    }

    /// Advances M11 tire effects, repair animation and pooled engine smoke.
    /// No allocations: every pool is a fixed-size ring buffer.
    private func updateM11Effects(deltaTime: Float) {
        repairAnimation.update(deltaTime: deltaTime)
        if let index = drivenCarIndex, index >= 0, index < carWorld.count {
            let car = carWorld.cars[index]
            let def = carWorld.driveDefinition(for: index)
            let inPuddle = isInPuddle(x: car.state.position.x, z: car.state.position.z)
            _ = tireEffects.update(
                deltaTime: deltaTime,
                state: car.state,
                definition: def,
                wetness: frameWeather.wetness,
                inPuddle: inPuddle,
                handbrake: handbrakeHeld,
                emitting: deltaTime > 0.0
            )
        } else if deltaTime > 0.0 {
            tireEffects.skids.update(deltaTime: deltaTime)
            tireEffects.smoke.update(deltaTime: deltaTime)
            tireEffects.splashes.update(deltaTime: deltaTime)
        }
        // Heavy-damage engine smoke for every car, staggered across frames.
        let tick = Int(lastElapsed * 5.0)
        if tick != lastM11SmokeTick && deltaTime > 0.0 {
            lastM11SmokeTick = tick
            for (carIndex, car) in carWorld.cars.enumerated()
            where VehicleDamageRules.effects(for: car.damageState).smoke && (tick + carIndex) % 3 == 0 {
                let def = car.definition
                let forward = VehiclePhysics.forward(yaw: car.state.yaw)
                let pos = SIMD3<Float>(
                    car.state.position.x + forward.x * def.halfLength * 0.62,
                    car.state.position.y + def.headlightY + 0.10,
                    car.state.position.z + forward.y * def.halfLength * 0.62
                )
                _ = tireEffects.smoke.emit(
                    position: pos,
                    velocity: SIMD3<Float>(forward.x * 0.4 + 0.25, 1.0, forward.y * 0.4 + 0.10),
                    size: M33SmokeRules.engine.baseSize,
                    life: M33SmokeRules.engine.life
                )
            }
        }
        // M33 chimney/ambient smoke from nearby rooftops, capped and throttled.
        let chimneyTick = Int(lastElapsed * 2.0)
        if chimneyTick != lastM33ChimneyTick && deltaTime > 0.0 {
            lastM33ChimneyTick = chimneyTick
            let center = CityPlan.chunkCoord(for: SIMD2<Float>(playerState.position.x, playerState.position.z))
            var emitted = 0
            let rowLow = max(0, center.row - 1)
            let rowHigh = min(CityPlan.chunkCount - 1, center.row + 1)
            let colLow = max(0, center.col - 1)
            let colHigh = min(CityPlan.chunkCount - 1, center.col + 1)
            if rowLow <= rowHigh && colLow <= colHigh {
                for row in rowLow...rowHigh {
                    for col in colLow...colHigh {
                        guard let spec = CityPlan.chunk(col: col, row: row) else { continue }
                        for (buildingIndex, building) in spec.buildings.enumerated()
                        where (buildingIndex + col + row) % 3 == 0 {
                            if emitted >= 3 { break }
                            let dx = building.centerX - playerState.position.x
                            let dz = building.centerZ - playerState.position.z
                            if dx * dx + dz * dz > 72.0 * 72.0 { continue }
                            let roofY = CityPlan.blockGroundY + Float(building.floors) * CityPlan.floorHeight + building.roofExtra
                            let origin = SIMD3<Float>(building.centerX + 1.0, roofY + 0.45, building.centerZ - 0.8)
                            _ = tireEffects.smoke.emit(
                                position: origin,
                                velocity: SIMD3<Float>(0.28 + 0.10 * sinf(lastElapsed + Float(buildingIndex)), M33SmokeRules.chimney.rise, 0.10),
                                size: M33SmokeRules.chimney.baseSize,
                                life: M33SmokeRules.chimney.life
                            )
                            emitted += 1
                        }
                        if emitted >= 3 { break }
                    }
                    if emitted >= 3 { break }
                }
            }
        }
    }

    // MARK: - Car enter, exit and toggle

    private func handleCarToggle() {
        if let index = drivenCarIndex, index >= 0, index < carWorld.count {
            // First press brakes to a stop; the car leaves once it is slow.
            pendingExit = true
            return
        }
        guard pendingEnterCarIndex == nil else { return }
        let point = SIMD2<Float>(playerState.position.x, playerState.position.z)
        guard let index = carWorld.nearestCar(to: point, excluding: nil, requireStopped: true) else {
            return
        }
        beginEnteringCar(at: index)
    }

    /// Starts the visible enter-car animation: the lead turns toward the car,
    /// ducks and climbs into the driver seat before the car becomes drivable.
    private func beginEnteringCar(at index: Int) {
        guard index >= 0, index < carWorld.count else { return }
        pendingEnterCarIndex = index
        enterCarProgress = 0.0
        enterCarStartPosition = playerState.position
        moveInput = SIMD2<Float>(0, 0)
        runHeld = false
        sprintHeld = false
        jumpRequested = false
        characterAnimation.jogBlend = 0.0
        characterAnimation.sprintBlend = 0.0
        characterAnimation.airBlend = 0.0
        characterAnimation.pickupBlend = 0.0
        cashPickupAnimationTimer = 0.0
        emitAudioCue(.carDoorOpen)
    }

    private func enterCarSeatPosition(for index: Int) -> SIMD3<Float> {
        guard index >= 0, index < carWorld.count else { return playerState.position }
        let car = carWorld.cars[index]
        let c = cosf(car.state.yaw)
        let s = sinf(car.state.yaw)
        let local = SIMD3<Float>(0.33, 0.20, -0.10)
        return SIMD3<Float>(
            car.state.position.x + local.x * c + local.z * s,
            car.state.position.y + local.y,
            car.state.position.z - local.x * s + local.z * c
        )
    }

    private func enterCar(at index: Int) {
        guard index >= 0, index < carWorld.count, let state = carWorld.enterCar(index) else { return }
        drivenCarIndex = index
        lastDrivenCarIndex = index
        pendingExit = false
        pendingEnterCarIndex = nil
        enterCarProgress = 0.0
        exitDoorCarIndex = nil
        exitDoorTimer = 0.0
        characterAnimation.enterCarBlend = 0.0
        nearCarIndex = nil
        resetInputs()
        weaponFire.cancelReload()
        meleeState.reset()
        chaseCamera = ChaseCamera.initialState(carYaw: state.yaw)
        lastCameraDragTime = -10.0
        wasDrivenCollided = false
        if !stolenCarIndices.contains(index) {
            stolenCarIndices.insert(index)
            policeWorld.reportCrimeM29(.stealCar)
        }
        emitAudioCue(.carDoorClose)
    }

    /// Safe standing spot beside the car: left side, right side, wider side
    /// offsets, then rear and front. Falls back to the car side clamped inside
    /// the city bounds when every candidate is blocked.
    private func findExitPosition(carIndex: Int) -> SIMD2<Float> {
        let car = carWorld.cars[carIndex]
        let def = car.definition
        let center = SIMD2<Float>(car.state.position.x, car.state.position.z)
        let right = VehiclePhysics.right(yaw: car.state.yaw)
        let forward = VehiclePhysics.forward(yaw: car.state.yaw)
        let side = def.halfWidth + PlayerPhysicsConstants.radius + 0.55
        let end = def.halfLength + PlayerPhysicsConstants.radius + 0.75
        let candidates: [SIMD2<Float>] = [
            center + right * side,
            center - right * side,
            center + right * (side + 0.55),
            center - right * (side + 0.55),
            center - forward * end,
            center + forward * end
        ]
        for candidate in candidates {
            if PlayerController.isPositionClear(x: candidate.x, z: candidate.y, world: collisionWorld)
                && carWorld.isPointClear(point: candidate, radius: PlayerPhysicsConstants.radius, excluding: carIndex) {
                return candidate
            }
        }
        let fallback = center - right * side
        return SIMD2<Float>(
            min(max(fallback.x, -CityPlan.worldLimit + 0.6), CityPlan.worldLimit - 0.6),
            min(max(fallback.y, CityPlan.shoreMinZ + 0.6), CityPlan.worldLimit - 0.6)
        )
    }

    private func exitCar(at index: Int) {
        guard index >= 0, index < carWorld.count else {
            drivenCarIndex = nil
            pendingExit = false
            return
        }
        let car = carWorld.cars[index]
        let target = findExitPosition(carIndex: index)
        let ground = collisionWorld.groundHeight(x: target.x, z: target.y)
        carWorld.leaveCar(index, state: car.state)
        lastDrivenCarIndex = index
        drivenCarIndex = nil
        wasDrivenCollided = false
        cashPickupAnimationTimer = 0.0
        pendingExit = false
        pendingEnterCarIndex = nil
        enterCarProgress = 0.0
        exitDoorCarIndex = index
        exitDoorTimer = CharacterRig.enterCarDuration
        nearCarIndex = nil
        var resetAnimation = CharacterAnimationState()
        resetAnimation.idleTime = characterAnimation.idleTime
        resetAnimation.landingTimer = 0.10
        characterAnimation = resetAnimation
        playerState.position = SIMD3<Float>(target.x, ground, target.y)
        playerState.yaw = car.state.yaw
        playerState.verticalVelocity = 0.0
        playerState.grounded = true
        playerState.horizontalVelocity = SIMD2<Float>(0, 0)
        playerState.speed = 0.0
        playerState.isSprinting = false
        playerState.stridePhase = 0.0
        resetInputs()
        weaponFire.cancelReload()
        meleeState.reset()
        orbitYaw = car.state.yaw
        orbitPitch = ThirdPersonCamera.defaultPitch
        cameraDistance = ThirdPersonCamera.defaultDistance
        // M17: the open cue plays now; the close cue plays when the exit door
        // animation timer finishes in the draw loop, not on the same frame.
        emitAudioCue(.carDoorOpen)
    }

    // MARK: - Draw

    private var m36GrabTexture: MTLTexture?

    func draw(in view: MTKView) {
        guard let drawable = view.currentDrawable,
              let presentPass = view.currentRenderPassDescriptor else {
            return
        }
        let outputWidth = Int(view.drawableSize.width.rounded())
        let outputHeight = Int(view.drawableSize.height.rounded())
        guard outputWidth > 0, outputHeight > 0 else { return }

        let renderWidth = max(1, Int((Float(outputWidth) * settings.quality.renderScale).rounded()))
        let renderHeight = max(1, Int((Float(outputHeight) * settings.quality.renderScale).rounded()))
        guard ensureTargets(width: renderWidth, height: renderHeight) else { return }
        let useFXAA = settings.quality.usesFXAA
        if useFXAA {
            if aaColorTexture == nil || aaTargetWidth != outputWidth || aaTargetHeight != outputHeight
                || aaTargetFormat != outputPixelFormat {
                let aaDesc = MTLTextureDescriptor.texture2DDescriptor(
                    pixelFormat: outputPixelFormat, width: outputWidth, height: outputHeight, mipmapped: false
                )
                aaDesc.usage = [.renderTarget, .shaderRead]
                aaDesc.storageMode = .private
                aaColorTexture = device.makeTexture(descriptor: aaDesc)
                aaColorTexture?.label = "M37 FXAA Color"
                aaTargetWidth = outputWidth
                aaTargetHeight = outputHeight
                aaTargetFormat = outputPixelFormat
            }
        }
        let m35GIW = max(1, renderWidth / 2)
        let m35GIH = max(1, renderHeight / 2)
        if m35GIRaw == nil || m35GIRaw?.width != m35GIW || m35GIRaw?.height != m35GIH {
            let desc = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: Renderer.reflectionPixelFormat, width: m35GIW, height: m35GIH, mipmapped: false
            )
            desc.usage = [.shaderRead, .shaderWrite]
            desc.storageMode = .private
            let raw = device.makeTexture(descriptor: desc)
            let blur = device.makeTexture(descriptor: desc)
            raw?.label = "M35 GI Raw"
            blur?.label = "M35 GI Blur"
            m35GIRaw = raw
            m35GIBlur = blur
        }

        guard let sceneTexture = sceneTexture,
              let sceneMaskTexture = sceneMaskTexture,
              let indirectTexture = indirectTexture,
              let depthTexture = depthTexture,
              let reflectionRawTexture = reflectionRawTexture,
              let reflectionBlurTexture = reflectionBlurTexture,
              let ssaoRawTexture = ssaoRawTexture,
              let ssaoBlurTexture = ssaoBlurTexture,
              let bloomResultTexture = bloomResultTexture,
              !shadowTextures.isEmpty,
              exposureTextures.count == 2,
              !exposureTelemetryBuffers.isEmpty,
              let m35GIRawTexture = m35GIRaw,
              let m35GIBlurTexture = m35GIBlur,
              let commandBuffer = commandQueue.makeCommandBuffer() else {
            return
        }

        let drawStart = CACurrentMediaTime()
        let rawDelta = drawStart - lastFrameTime
        lastFrameTime = drawStart
        if !paused {
            let step = Float(min(max(rawDelta, 0.0), 0.1))
            if step.isFinite { lastElapsed += step }
        }
        let elapsed = lastElapsed
        let deltaTime: Float = paused ? 0.0 : Float(min(max(rawDelta, 0.0), 0.1))
        if deltaTime > 0.0 {
            _ = weatherSystem.update(deltaTime: deltaTime)
        }
        frameWeather = weatherSystem.snapshot(for: settings.quality)
        lastSimulationDeltaTime = deltaTime
        frameCounter &+= 1
        let frameID = frameCounter
        let timeOfDay = testTimeOfDayOverride ?? DayNightCycle.timeOfDay(at: elapsed)
        let nightFactor = effectiveNightFactor(at: timeOfDay)
        var focusPoint = currentFocusPoint()
        if !paused {
            if exitDoorTimer > 0.0 {
                let hadExitDoor = exitDoorCarIndex != nil
                exitDoorTimer = max(0.0, exitDoorTimer - deltaTime)
                if exitDoorTimer <= 0.0 {
                    if hadExitDoor { emitAudioCue(.carDoorClose) }
                    exitDoorCarIndex = nil
                }
            }
        // M4 simulation: driving or on-foot player, traffic, chunk streaming.
        let jumpNow = jumpRequested
        jumpRequested = false
        let downActive = playerDown.active
        if carToggleRequested {
            carToggleRequested = false
            if !downActive { handleCarToggle() }
        }
        var drivenSpeedBefore: Float = 0.0
        if let index = drivenCarIndex, index >= 0, index < carWorld.count {
            let car = carWorld.cars[index]
            let def = carWorld.driveDefinition(for: index)
            drivenSpeedBefore = abs(car.state.speed)
            // M13: a punctured tyre pulls the steering and cuts top speed.
            let pull = CarBulletRules.steeringPull(puncturedTyres: car.puncturedTyres)
            let steerTotal = (downActive ? 0.0 : moveInput.x) + (abs(car.state.speed) > 0.6 ? pull : 0.0)
            let input = VehicleInput(
                throttle: downActive ? 0.0 : moveInput.y,
                steering: min(max(steerTotal, -1.0), 1.0),
                brake: pendingExit || downActive,
                handbrake: handbrakeHeld
            )
            let inPuddle = isInPuddle(x: car.state.position.x, z: car.state.position.z)
            driverObstacles.removeAll(keepingCapacity: true)
            carWorld.appendObstacles(excluding: index, to: &driverObstacles)
            policeWorld.appendObstacles(to: &driverObstacles)
            var updated = VehiclePhysics.update(
                state: car.state,
                input: input,
                deltaTime: deltaTime,
                definition: def,
                world: collisionWorld,
                obstacles: driverObstacles,
                raining: frameWeather.isRaining || frameWeather.wetness > 0.2,
                damage: car.damageState,
                inPuddle: inPuddle
            )
            let tyreSpeedScale = CarBulletRules.topSpeedScale(puncturedTyres: car.puncturedTyres)
            if tyreSpeedScale < 1.0 {
                let maxAllowed = def.maxSpeed * tyreSpeedScale
                if abs(updated.speed) > maxAllowed {
                    let ratio = maxAllowed / max(abs(updated.speed), 0.001)
                    updated.speed *= ratio
                    updated.velocity *= ratio
                }
            }
            carWorld.setDrivenState(index, state: updated)
            characterAnimation.enterCarBlend = 0.0
            if pendingExit && abs(updated.speed) < 0.7 {
                exitCar(at: index)
            }
        } else if let enterIndex = pendingEnterCarIndex,
                  M17RespawnRules.canContinueEnteringCar(
                      drivenCarIndex: drivenCarIndex, playerDownActive: downActive,
                      enterIndex: enterIndex, carCount: carWorld.count
                  ) {
            // M5 enter-car animation. Movement locks while the lead climbs in.
            // M17: a down player never finishes climbing into a car.
            enterCarProgress = min(enterCarProgress + deltaTime / CharacterRig.enterCarDuration, 1.0)
            let t = enterCarProgress
            let blend = t * t * (3.0 - 2.0 * t)
            characterAnimation.enterCarBlend = blend
            characterAnimation.moveBlend = max(0.0, characterAnimation.moveBlend - 10.0 * deltaTime)
            characterAnimation.jogBlend = 0.0
            characterAnimation.sprintBlend = 0.0
            characterAnimation.airBlend = max(0.0, characterAnimation.airBlend - 12.0 * deltaTime)
            let car = carWorld.cars[enterIndex]
            let seat = enterCarSeatPosition(for: enterIndex)
            let newX = enterCarStartPosition.x + (seat.x - enterCarStartPosition.x) * blend
            let newZ = enterCarStartPosition.z + (seat.z - enterCarStartPosition.z) * blend
            let ground = collisionWorld.groundHeight(x: newX, z: newZ)
            let newY = ground + max(0.0, seat.y - ground) * blend
            playerState.position = SIMD3<Float>(newX, newY, newZ)
            playerState.yaw = PlayerController.moveTowardAngle(
                current: playerState.yaw, target: car.state.yaw, maxStep: 5.5 * deltaTime
            )
            playerState.verticalVelocity = 0.0
            playerState.grounded = true
            playerState.horizontalVelocity = SIMD2<Float>(0, 0)
            playerState.speed = 0.0
            playerState.isSprinting = false
            if enterCarProgress >= 1.0 {
                pendingEnterCarIndex = nil
                enterCarProgress = 0.0
                enterCar(at: enterIndex)
            }
        } else if interiorWorld.isInside {
            let interiorInput = InteriorMoveInput(
                move: downActive ? SIMD2<Float>(0, 0) : moveInput,
                run: runHeld, sprint: sprintHeld, cameraYaw: orbitYaw
            )
            let localSpeed = downActive ? 0.0 : interiorWorld.updatePlayer(deltaTime: deltaTime, input: interiorInput)
            let origin = interiorWorld.activeDefinition?.origin ?? SIMD2<Float>(0, 0)
            let local = interiorWorld.localPlayer
            playerState.position = SIMD3<Float>(origin.x + local.x, 0.0, origin.y + local.y)
            playerState.yaw = interiorWorld.localYaw
            playerState.horizontalVelocity = downActive ? SIMD2<Float>(0, 0) : interiorWorld.localVelocity
            playerState.verticalVelocity = 0.0
            playerState.speed = localSpeed
            playerState.grounded = true
            playerState.isSprinting = sprintHeld && localSpeed > 0.1
            characterAnimation = CharacterRig.updatedAnimation(
                characterAnimation, state: playerState, deltaTime: deltaTime, landed: false
            )
            characterAnimation.enterCarBlend = 0.0
        } else if interiorWorld.isTransitioning {
            playerState.horizontalVelocity = SIMD2<Float>(0, 0)
            playerState.speed = 0.0
            playerState.isSprinting = false
            characterAnimation = CharacterRig.updatedAnimation(
                characterAnimation, state: playerState, deltaTime: deltaTime, landed: false
            )
        } else {
            let wasGrounded = playerState.grounded
            let wasAirborne = !playerState.grounded
            let fallSpeed = -playerState.verticalVelocity
            let playerInput = PlayerInput(
                move: downActive ? SIMD2<Float>(0, 0) : moveInput,
                run: runHeld && !downActive, sprint: sprintHeld && !downActive, jump: jumpNow && !downActive
            )
            playerState = PlayerController.update(
                state: playerState,
                input: playerInput,
                deltaTime: deltaTime,
                cameraYaw: orbitYaw,
                world: collisionWorld
            )
            let landed = wasAirborne && playerState.grounded && fallSpeed > 1.2
            let holdingFirearm = economy.equippedWeapon.isFirearm && !downActive
            let gunTarget: Float = holdingFirearm ? 1.0 : 0.0
            let crouchTarget: Float = (holdingFirearm && weaponFire.aimHeld && playerState.grounded) ? 0.85 : 0.0
            let strafeTarget = M16PoseRules.strafeTarget(
                velocityX: playerState.horizontalVelocity.x,
                velocityZ: playerState.horizontalVelocity.y,
                yaw: playerState.yaw,
                speed: playerState.speed
            )
            characterAnimation = CharacterRig.updatedAnimation(
                characterAnimation, state: playerState, deltaTime: deltaTime, landed: landed,
                gunHoldTarget: gunTarget, crouchTarget: crouchTarget,
                strafeTarget: strafeTarget,
                aimShotgun: economy.equippedWeapon == .shotgun
            )
            characterAnimation.enterCarBlend = 0.0
            if jumpNow && wasGrounded && !playerState.grounded && !downActive {
                emitAudioCue(.jump)
            }
            if landed {
                emitAudioCue(.land(intensity: AudioMath.clamp01(fallSpeed / 9.0)))
                if fallSpeed > 13.0 { damagePlayer((fallSpeed - 12.0) * 7.0) }
            }
        }
        let playerPoint = SIMD2<Float>(playerState.position.x, playerState.position.z)
        if let index = drivenCarIndex, index >= 0, index < carWorld.count {
            let carPos = carWorld.cars[index].state.position
            focusPoint = SIMD2<Float>(carPos.x, carPos.z)
        } else {
            focusPoint = playerPoint
        }
        // M11 traffic theft: standing beside a stopped traffic car starts the
        // driver reaction (panic, honk, then pull out or speed off).
        if drivenCarIndex == nil && pendingEnterCarIndex == nil {
            for (carIndex, trafficCar) in carWorld.cars.enumerated()
            where !trafficCar.parked && !trafficCar.stolenByPlayer
                && trafficCar.theftReaction <= 0.0 && !trafficCar.theftPullOutReady {
                let dx = trafficCar.state.position.x - playerPoint.x
                let dz = trafficCar.state.position.z - playerPoint.y
                let distSq = dx * dx + dz * dz
                let reach = trafficCar.definition.halfWidth + 2.1
                if distSq <= reach * reach && abs(trafficCar.state.speed) < 1.2 {
                    _ = carWorld.startTrafficTheftReaction(at: carIndex, seed: Int(lastElapsed * 10.0) &+ m7DropSeed)
                    break
                }
            }
        }
        let trafficPlayerPoint = drivenCarIndex != nil ? focusPoint : playerPoint
        policeObstacles.removeAll(keepingCapacity: true)
        policeWorld.appendObstacles(to: &policeObstacles)
        carWorld.updateTraffic(
            drivenCarIndex: drivenCarIndex,
            deltaTime: deltaTime,
            world: collisionWorld,
            raining: frameWeather.isRaining || frameWeather.wetness > 0.2,
            playerPosition: trafficPlayerPoint,
            extraObstacles: policeObstacles,
            wantedStars: policeWorld.stars,
            playerOnFoot: drivenCarIndex == nil,
            playerSpeed: drivenSpeedBefore,
            updateFrame: frameCounter,
            quality: settings.quality,
            updateFocus: focusPoint
        )
        let trafficEvents = carWorld.consumeTrafficEvents()
        if trafficEvents.honks > 0 {
            emitAudioCue(.trafficHonk)
        }
        if trafficEvents.reports > 0 && policeWorld.stars >= M11TrafficAI.reportMinWanted {
            policeWorld.reportCrimeM29(.hitCar)
        }
        updateM11Effects(deltaTime: deltaTime)
        if drivenCarIndex == nil && pendingEnterCarIndex == nil {
            nearCarIndex = carWorld.nearestCar(to: playerPoint, excluding: nil, requireStopped: true)
        } else {
            nearCarIndex = nil
        }

        // M6 crowd simulation: traffic, the driven car and active police units
        // are visible as moving vehicles so pedestrians step clear and hurry.
        pedVehicles.removeAll(keepingCapacity: true)
        if pedVehicles.capacity < carWorld.count + policeWorld.activeUnitCount {
            pedVehicles.reserveCapacity(carWorld.count + policeWorld.activeUnitCount)
        }
        for (index, car) in carWorld.cars.enumerated() {
            pedVehicles.append(PedestrianVehicle(
                state: car.state, definition: car.definition, isDriven: drivenCarIndex == index
            ))
        }
        for unit in policeWorld.units where unit.active {
            pedVehicles.append(PedestrianVehicle(
                state: unit.state, definition: PoliceWorld.definition(for: unit.role), isDriven: false
            ))
        }
        pedestrians.update(
            deltaTime: deltaTime,
            focus: focusPoint,
            playerInCar: drivenCarIndex != nil,
            vehicles: pedVehicles,
            world: collisionWorld,
            updateFrame: frameCounter,
            quality: settings.quality
        )

        // M6 crimes: hitting a pedestrian, hitting another car, and damaging
        // property. Stealing a car is reported from enterCar(at:).
        if let index = drivenCarIndex, index >= 0, index < carWorld.count {
            let car = carWorld.cars[index]
            let carSpeed = abs(car.state.speed)
            if carSpeed > 0.7 && pedestrians.checkDrivenCarHit(state: car.state, definition: car.definition) {
                policeWorld.reportCrimeM29(.hitPedestrian)
                emitAudioCue(.pedImpact(intensity: AudioMath.clamp01(carSpeed / 16.0)))
                for hitPoint in pedestrians.lastHitPedestrianPositions.prefix(3) {
                    cashPickups.drop(from: hitPoint, seed: m7DropSeed)
                    m7DropSeed += 1
                }
            }
            let center = SIMD2<Float>(car.state.position.x, car.state.position.z)
            let forward = VehiclePhysics.forward(yaw: car.state.yaw)
            let reach = max(car.definition.halfLength - car.definition.collisionRadius, 0.0)
            let myRadius = max(car.definition.collisionRadius, 0.3)
            let probes = [center + forward * reach, center, center - forward * reach]
            driverObstacles.removeAll(keepingCapacity: true)
            carWorld.appendObstacles(excluding: index, to: &driverObstacles)
            driverObstacles.append(contentsOf: policeObstacles)
            let otherObstacles = driverObstacles
            var hitOtherCar = false
            if max(carSpeed, drivenSpeedBefore) > 1.8 {
                for probe in probes {
                    for obstacle in otherObstacles {
                        let limit = myRadius + obstacle.radius - 0.06
                        let delta = obstacle.center - probe
                        if simd_dot(delta, delta) < limit * limit {
                            hitOtherCar = true
                            break
                        }
                    }
                    if hitOtherCar { break }
                }
            }
            let wasCollidedBefore = wasDrivenCollided
            if let crime = PoliceWorld.crimeForImpact(
                previousCollided: wasDrivenCollided,
                currentCollided: car.state.collided,
                speedBefore: max(drivenSpeedBefore, carSpeed),
                hitOtherCar: hitOtherCar
            ) {
                policeWorld.reportCrimeM29(M15WantedRules.crime(for: crime))
            }
            if !wasCollidedBefore && car.state.collided && max(drivenSpeedBefore, carSpeed) > 3.0 {
                let impactSpeed = max(drivenSpeedBefore, carSpeed)
                let impactDamage = min(0.22, max(0.05, impactSpeed * 0.006))
                let impactZone: VehicleImpactZone
                if car.state.speed < -0.5 {
                    impactZone = .rear
                } else if abs(car.state.steering) > 0.25 {
                    impactZone = car.state.steering > 0 ? .right : .left
                } else {
                    impactZone = .front
                }
                carWorld.addDamage(index, amount: impactDamage, zone: impactZone)
                // M33: crash/impact smoke burst at the damaged corner.
                let crashDef = car.definition
                let crashForward = VehiclePhysics.forward(yaw: car.state.yaw)
                let crashRight = VehiclePhysics.right(yaw: car.state.yaw)
                let crashAlong: Float = impactZone == .rear ? -crashDef.halfLength * 0.78 : crashDef.halfLength * 0.78
                let crashSide: Float = impactZone == .left ? -crashDef.halfWidth * 0.72 : (impactZone == .right ? crashDef.halfWidth * 0.72 : 0.0)
                let crashBase = SIMD3<Float>(
                    car.state.position.x + crashForward.x * crashAlong + crashRight.x * crashSide,
                    car.state.position.y + 0.56,
                    car.state.position.z + crashForward.y * crashAlong + crashRight.y * crashSide
                )
                for k in 0..<5 {
                    let spread: Float = Float(k) * 0.16 - 0.32
                    _ = tireEffects.smoke.emit(
                        position: crashBase + SIMD3<Float>(crashRight.x * spread, Float(k) * 0.09, crashRight.y * spread),
                        velocity: SIMD3<Float>(crashForward.x * 0.55 + crashRight.x * spread, M33SmokeRules.crash.rise * (0.82 + Float(k) * 0.08), crashForward.y * 0.55 + crashRight.y * spread),
                        size: M33SmokeRules.crash.baseSize * (0.88 + Float(k) * 0.06),
                        life: M33SmokeRules.crash.life * (0.82 + Float(k) * 0.08)
                    )
                }
                emitAudioCue(.crash(intensity: AudioMath.clamp01(impactSpeed / 28.0)))
            }
            wasDrivenCollided = car.state.collided
        } else {
            wasDrivenCollided = false
        }

        // M6 wanted response: patrol units, interceptors, roadblocks, spike
        // strips, helicopter and arresting officers. M12: police can follow
        // the player into an interior and arrest there.
        let activeInteriorDef = interiorWorld.activeDefinition
        if interiorWorld.isInside && !playerDown.active && policeWorld.stars > 0 {
            let insideStep = interiorPolice.update(
                deltaTime: deltaTime, interior: interiorWorld.active,
                playerLocal: interiorWorld.localPlayer, wantedStars: policeWorld.stars
            )
            if insideStep.arrest { pendingInteriorArrest = true }
        } else if interiorWorld.phase != .inside && !playerDown.active && policeWorld.stars <= 0 {
            _ = interiorPolice.update(
                deltaTime: deltaTime, interior: interiorWorld.active,
                playerLocal: interiorWorld.localPlayer, wantedStars: 0
            )
        }
        let layLowMultiplier = LayLowRules.decayMultiplier(
            inOwnedSafehouse: interiorWorld.active == .safehouse && economy.ownsSafehouse,
            outfitBoostActive: layLowOutfitTimer > 0.0
        )
        let policePlayer: PolicePlayerContext
        if let index = drivenCarIndex, index >= 0, index < carWorld.count {
            let car = carWorld.cars[index]
            var ctx = PolicePlayerContext(
                position: SIMD2<Float>(car.state.position.x, car.state.position.z),
                forward: VehiclePhysics.forward(yaw: car.state.yaw),
                right: VehiclePhysics.right(yaw: car.state.yaw),
                velocity: car.state.velocity,
                inCar: true,
                carSpeed: abs(car.state.speed)
            )
            ctx.isDown = playerDown.active
            ctx.layLowMultiplier = layLowMultiplier
            policePlayer = ctx
        } else if let def = activeInteriorDef {
            let seen = policeWorld.stars > 0 && interiorPolice.officers.contains {
                simd_distance($0.position, interiorWorld.localPlayer) <= InteriorPoliceTracker.sightRange
            }
            let yaw = interiorWorld.savedStreetYaw
            var context = PolicePlayerContext(
                position: def.streetDoor,
                forward: SIMD2<Float>(sinf(yaw), cosf(yaw)),
                right: SIMD2<Float>(-cosf(yaw), sinf(yaw)),
                velocity: SIMD2<Float>(0, 0),
                inCar: false,
                carSpeed: 0.0
            )
            context.insideBuilding = true
            context.offRoad = false
            context.interiorSeen = seen
            context.isDown = playerDown.active
            context.layLowMultiplier = layLowMultiplier
            policePlayer = context
        } else {
            var context = PolicePlayerContext(
                position: playerPoint,
                forward: SIMD2<Float>(sinf(playerState.yaw), cosf(playerState.yaw)),
                right: SIMD2<Float>(-cosf(playerState.yaw), sinf(playerState.yaw)),
                velocity: playerState.horizontalVelocity,
                inCar: false,
                carSpeed: 0.0
            )
            context.offRoad = drivenCarIndex == nil && !WantedCooldownRules.isOnRoad(playerPoint)
            context.isDown = playerDown.active
            context.layLowMultiplier = layLowMultiplier
            policePlayer = context
        }
        if !playerDown.active {
            policeWorld.update(
                deltaTime: deltaTime,
                player: policePlayer,
                carWorld: carWorld,
                world: collisionWorld,
                raining: frameWeather.isRaining || frameWeather.wetness > 0.2
            )
            if pendingInteriorArrest {
                pendingInteriorArrest = false
                policeWorld.forceInteriorArrest()
            }
        }
        spikeFlashTimer = max(0.0, spikeFlashTimer - deltaTime)
        if let index = drivenCarIndex, index >= 0, index < carWorld.count {
            let car = carWorld.cars[index]
            let point = SIMD2<Float>(car.state.position.x, car.state.position.z)
            if policeWorld.checkSpikeHit(position: point, speed: abs(car.state.speed)) {
                var slowed = car.state
                slowed.velocity *= 0.46
                slowed.speed *= 0.46
                slowed.braking = true
                carWorld.setDrivenState(index, state: slowed)
                carWorld.addDamage(index, amount: 0.08)
                spikeFlashTimer = 2.2
                emitAudioCue(.spikeHit)
            }
        }
        // M9 head look-at: on foot, the player's head tracks the nearest
        // police threat or close vehicle.
        if drivenCarIndex == nil && pendingEnterCarIndex == nil {
            var bestYaw: Float = 0.0
            var bestPitch: Float = 0.0
            var bestDistSq: Float = 14.0 * 14.0
            let playerPos = SIMD2<Float>(playerState.position.x, playerState.position.z)
            func considerThreat(_ point: SIMD2<Float>, eyeHeight: Float) {
                let dx = point.x - playerPos.x
                let dz = point.y - playerPos.y
                let distSq = dx * dx + dz * dz
                guard distSq > 0.01, distSq < bestDistSq else { return }
                bestDistSq = distSq
                let worldYaw = atan2f(dx, dz)
                bestYaw = PlayerController.wrapAngle(worldYaw - playerState.yaw)
                let dy = eyeHeight - (playerState.position.y + 1.55)
                bestPitch = atan2f(dy, max(sqrtf(distSq), 0.5))
            }
            for officer in policeWorld.officers where officer.active {
                considerThreat(SIMD2<Float>(officer.position.x, officer.position.z), eyeHeight: officer.position.y + 1.5)
            }
            for unit in policeWorld.units where unit.active {
                considerThreat(SIMD2<Float>(unit.state.position.x, unit.state.position.z), eyeHeight: unit.state.position.y + 0.9)
            }
            for (carIndex, car) in carWorld.cars.enumerated() where !car.parked || drivenCarIndex == carIndex {
                considerThreat(SIMD2<Float>(car.state.position.x, car.state.position.z), eyeHeight: car.state.position.y + 0.8)
            }
            characterAnimation = CharacterRig.updatedLookAt(
                characterAnimation,
                targetYaw: bestYaw,
                targetPitch: bestPitch,
                deltaTime: deltaTime
            )
        } else {
            characterAnimation = CharacterRig.updatedLookAt(
                characterAnimation, targetYaw: 0.0, targetPitch: 0.0, deltaTime: deltaTime
            )
        }

        // M8 sirens and helicopter are driven from audioFrameSnapshot() and
        // GameAudioEngine (distance, unit count, radial velocity).
        // Chase camera stays behind the car when moving; drag can orbit it at
        // any time and auto-align resumes after a short pause.
        if let index = drivenCarIndex, index >= 0, index < carWorld.count {
            let car = carWorld.cars[index]
            let dragging = CACurrentMediaTime() - lastCameraDragTime < 1.1
            // M11: keep the camera behind the car in reverse too, using the
            // absolute speed for both alignment and rate.
            let absCarSpeed = abs(car.state.speed)
            if !dragging && absCarSpeed > 1.0 {
                let rate = 0.7 + min(absCarSpeed / 26.0, 1.0) * 1.1
                chaseCamera.yaw = ChaseCamera.alignedYaw(
                    current: chaseCamera.yaw,
                    target: car.state.yaw,
                    deltaTime: deltaTime,
                    rate: rate
                )
            }
            chaseCamera.pitch = ChaseCamera.clampedPitch(chaseCamera.pitch)
            chaseCamera.distance = ChaseCamera.clampedDistance(chaseCamera.distance)
        }
        if interiorWorld.active == nil {
            cityStreamer.update(focus: focusPoint)
        }
        updateM7Simulation(deltaTime: deltaTime, playerPoint: playerPoint, focusPoint: focusPoint)
        updateM12Simulation(deltaTime: deltaTime, playerPoint: playerPoint, focusPoint: focusPoint)
        updateM13Simulation(deltaTime: deltaTime, playerPoint: playerPoint, focusPoint: focusPoint)
        }
        // M22: build the camera and view-projection before instance draws so
        // chunk and per-instance frustum culling can run on the same matrices.
        let aspect = Float(outputWidth) / Float(max(outputHeight, 1))
        let camera = makeCamera()
        let viewMatrix = makeLookAt(eye: camera.eye, target: camera.target, up: Float3(0.0, 1.0, 0.0))
        let projectionMatrix = makePerspective(
            fovYRadians: camera.fovY,
            aspect: aspect,
            nearZ: 0.1,
            farZ: Renderer.farZ
        )
        let viewProjection = projectionMatrix * viewMatrix
        let invViewProjection = simd_inverse(viewProjection)
        let invProjection = simd_inverse(projectionMatrix)
        let m22Frustum = interiorWorld.active == nil ? M22Frustum(viewProjection: viewProjection) : nil
        buildInstanceDraws(
            into: &instanceDrawsBuffer,
            nightFactor: nightFactor,
            focus: focusPoint,
            weather: frameWeather,
            frustum: m22Frustum,
            cameraPosition: camera.eye
        )
        prepareSkinnedDrawGroups(into: &skinnedGroupsBuffer)
        // M28: gather the nearest lamp pool instances for the warm lamp fill
        // shared by the opaque city, skinned characters and additive overlay.
        var m28LampMatrices: [simd_float4x4] = []
        for draw in instanceDrawsBuffer where CityProto.isLightPool(draw.prototype) && draw.count > 0 {
            let ptr = draw.buffer.contents().bindMemory(to: simd_float4x4.self, capacity: draw.count)
            for i in 0..<draw.count {
                m28LampMatrices.append(ptr[i])
            }
        }
        var m28LampUniforms = M28LampRules.nearest(from: m28LampMatrices, to: camera.eye, nightFactor: nightFactor)
        var m28LampOverlay = m28LampUniforms
        m28LampOverlay.params.w = 1.0
        // M34 dynamic light table: nearby car headlights plus red/blue police
        // light bars. Clustered only on medium/high; Low ignores the table.
        var m34CarLights: [M34Light] = []
        var m34PoliceLights: [M34Light] = []
        if settings.quality != .low {
            var addedCars = 0
            for car in carWorld.cars where !car.parked && addedCars < 4 {
                let dx = car.state.position.x - camera.eye.x
                let dz = car.state.position.z - camera.eye.z
                guard dx * dx + dz * dz < 3600.0 else { continue }
                let fwd = VehiclePhysics.forward(yaw: car.state.yaw)
                let base = SIMD3<Float>(car.state.position.x, car.state.position.y + 0.72, car.state.position.z)
                let f3 = SIMD3<Float>(fwd.x, 0.0, fwd.y)
                m34CarLights.append(M34Light(
                    position: base + f3 * 2.0, radius: 13.0,
                    color: M34LightRig.headlight, intensity: 0.55 + 0.85 * nightFactor
                ))
                if car.kind == .police {
                    let bar = SIMD3<Float>(base.x, car.state.position.y + 2.12, base.z)
                    m34PoliceLights.append(M34Light(position: bar + SIMD3<Float>(-0.42, 0, 0), radius: 11.0, color: M34LightRig.policeRed, intensity: 1.20 + 0.65 * nightFactor))
                    m34PoliceLights.append(M34Light(position: bar + SIMD3<Float>(0.42, 0, 0), radius: 11.0, color: M34LightRig.policeBlue, intensity: 1.20 + 0.65 * nightFactor))
                }
                addedCars += 1
            }
        }
        var m34Lights = M34LightRig.build(
            lamps: m28LampUniforms, eye: camera.eye, nightFactor: nightFactor,
            carLights: m34CarLights, policeLights: m34PoliceLights, quality: settings.quality
        )
        let sprayDraw = prepareSprayDraw()
        let cascadeCount = min(shadowTextures.count, settings.quality.shadowCascadeCount)
        let m35Profile = M35QualityProfile.profile(for: settings.quality)
        var m35ShadowTable = M35ShadowRules.build(
            lights: m34CarLights + m34PoliceLights, camera: camera.eye, count: m35Profile.localShadowLights
        )
        let m35ShadowMatrices = [
            m35ShadowTable.matrices.0, m35ShadowTable.matrices.1,
            m35ShadowTable.matrices.2, m35ShadowTable.matrices.3
        ]
        let m35ShadowParams = [
            m35ShadowTable.params.0, m35ShadowTable.params.1,
            m35ShadowTable.params.2, m35ShadowTable.params.3
        ]
        let rainStreaks = (interiorWorld.active == nil && settings.quality.supportsRain && frameWeather.rainIntensity > 0.02)
            ? min(M9PrototypeBudget.maxRainStreaksHigh,
                  Int(Float(settings.quality.maxRainStreaks) * max(frameWeather.rainIntensity, 0.25)))
            : 0
        updateFrameCounters(
            instanceDraws: instanceDrawsBuffer,
            skinnedGroups: skinnedGroupsBuffer,
            sprayDraw: sprayDraw,
            cascadeCount: cascadeCount,
            rainStreaks: rainStreaks
        )

        let timestampSlot = timestampRecorder.acquire()
        let stampBuffer = timestampSlot?.buffer
        var didCommit = false
        defer {
            // If an encoder fails before commit, return the timestamp slot.
            if !didCommit, let slot = timestampSlot {
                timestampRecorder.release(slot.index)
            }
        }

        let sky = settings.sky == .cycle ? DayNightCycle.state(atTime: timeOfDay) : settings.sky.state
        let keyDirection = simd_normalize(
            interiorWorld.activeDefinition != nil ? SIMD3<Float>(0.16, -1.0, 0.10) : sky.keyDirection
        )
        let sunDirection = simd_normalize(sky.sunDirection)
        let cascadeSetup = CascadeMath.fitCascades(
            cameraPosition: camera.eye,
            cameraRight: camera.right,
            cameraUp: camera.up,
            cameraForward: camera.forward,
            fovYRadians: camera.fovY,
            aspect: aspect,
            nearPlane: 0.1,
            shadowDistance: settings.quality.shadowDistance,
            lambda: 0.65,
            lightDirection: keyDirection,
            resolutions: cascadeResolutions
        )

        // M9 weather lighting: overcast dims key/rim light, cools ambient and
        // thickens fog; lightning lifts key and ambient for a frame.
        let ws = frameWeather
        let m17SunElevation = DayNightCycle.sunElevation(atTime: timeOfDay)
        let m17Sky = M17SkyWeatherRules.look(
            timeOfDay: timeOfDay,
            nightFactor: nightFactor,
            sunElevation: m17SunElevation,
            cloudCover: ws.cloudCover,
            rain: ws.rainIntensity,
            wetness: ws.wetness,
            wind: ws.wind
        )
        let overcast = min(max(ws.cloudCover * 0.42 + ws.darkness * 0.55, 0.0), 1.0)
        let dim = 1.0 - 0.42 * overcast
        let flash = ws.lightningFlash
        let fogOvercast = SIMD3<Float>(0.30, 0.34, 0.43)
        let keyLit: SIMD3<Float>
        let rimLit: SIMD3<Float>
        let skyAmbLit: SIMD3<Float>
        let groundAmbLit: SIMD3<Float>
        let fogLit: SIMD3<Float>
        let fogDensity: Float
        let m23Light = M23LightingRules.lighting(
            timeOfDay: timeOfDay,
            nightFactor: nightFactor,
            sunElevation: m17SunElevation,
            rain: ws.rainIntensity,
            quality: settings.quality
        )
        // M25: thin far-only fog, SSAO grounding, higher bloom threshold and
        // a smaller halo. Shared with the snapshot harness.
        let m25Light = M26LightingRules.lighting(
            timeOfDay: timeOfDay,
            nightFactor: nightFactor,
            sunElevation: m17SunElevation,
            rain: ws.rainIntensity,
            quality: settings.quality
        )
        if let def = interiorWorld.activeDefinition {
            // M12: each room lights itself from its own ceiling lamp colour.
            keyLit = def.lightColor * def.lightStrength
            rimLit = def.lightColor * 0.55
            skyAmbLit = def.ambientColor * 1.35
            groundAmbLit = def.ambientColor * 0.75
            fogLit = def.ambientColor * 0.85
            fogDensity = 0.0025
        } else {
            keyLit = sky.keyColor * dim + SIMD3<Float>(0.55, 0.62, 0.86) * flash * 0.85
            rimLit = sky.rimColor * dim
            skyAmbLit = sky.skyAmbient * (1.0 - 0.26 * overcast) + SIMD3<Float>(0.08, 0.10, 0.16) * flash
            groundAmbLit = sky.groundAmbient * (1.0 - 0.20 * overcast)
            // M24 golden-hour and night fog: thin far-only aerial haze,
            // warm at golden hour, dark blue at night, a little thicker in
            // rain, with a small overcast tint.
            fogLit = m25Light.fogColor + (fogOvercast - m25Light.fogColor) * (overcast * 0.22)
            fogDensity = m25Light.fogDensity * (1.0 + ws.fogBoost * 0.45) * m17Sky.hazeScale
        }

        let m14SunElevation = m17SunElevation
        let m15Sunset = max(0.0, 1.0 - abs(m14SunElevation) * 2.2)
        let m14Grade = M14LookGrade.grade(
            timeOfDay: timeOfDay,
            nightFactor: nightFactor,
            sunset: m15Sunset
        )
        let m15Tint = M15LookRules.tint(
            timeOfDay: timeOfDay,
            nightFactor: nightFactor,
            sunset: m15Sunset,
            housing: settings.quality
        )
        let m21Light = M21LightingRules.lighting(
            timeOfDay: timeOfDay,
            nightFactor: nightFactor,
            sunElevation: m14SunElevation,
            quality: settings.quality
        )
        let m21KeyLit = keyLit * SIMD3<Float>(
            1.0 + 0.16 * m21Light.keyWarmth,
            1.0 + 0.03 * m21Light.keyWarmth,
            1.0 - 0.12 * m21Light.keyWarmth
        )
        var m35Post = M35PostRules.build(
            profile: m35Profile, nightFactor: nightFactor, sunElevation: m14SunElevation
        )
        var m35Probes = M35ProbeRules.build(profile: m35Profile, nightFactor: nightFactor, eye: camera.eye)
        var frameUniforms = FrameUniforms()
        frameUniforms.viewProjection = viewProjection
        frameUniforms.view = viewMatrix
        frameUniforms.projection = projectionMatrix
        frameUniforms.invViewProjection = invViewProjection
        frameUniforms.invProjection = invProjection
        frameUniforms.model = matrix_identity_float4x4
        frameUniforms.lightViewProjection0 = cascadeSetup.matrices[0]
        frameUniforms.lightViewProjection1 = cascadeSetup.matrices[1]
        frameUniforms.lightViewProjection2 = cascadeSetup.matrices[2]
        frameUniforms.cameraPosition = SIMD4<Float>(camera.eye.x, camera.eye.y, camera.eye.z, 1.0)
        frameUniforms.cameraRight = SIMD4<Float>(camera.right.x, camera.right.y, camera.right.z, 0.0)
        frameUniforms.cameraUp = SIMD4<Float>(camera.up.x, camera.up.y, camera.up.z, 0.0)
        frameUniforms.cameraForward = SIMD4<Float>(camera.forward.x, camera.forward.y, camera.forward.z, 0.0)
        frameUniforms.sunDirection = SIMD4<Float>(sunDirection.x, sunDirection.y, sunDirection.z, 0.0)
        frameUniforms.keyLightDirection = SIMD4<Float>(keyDirection.x, keyDirection.y, keyDirection.z, 0.0)
        frameUniforms.keyLightColor = SIMD4<Float>(m21KeyLit, 1.0)
        frameUniforms.rimLightColor = SIMD4<Float>(rimLit, 1.0)
        frameUniforms.skyAmbient = SIMD4<Float>(skyAmbLit, 1.0)
        frameUniforms.groundAmbient = SIMD4<Float>(groundAmbLit, 1.0)
        frameUniforms.misc = SIMD4<Float>(elapsed, tanf(camera.fovY * 0.5), aspect, deltaTime)
        frameUniforms.fogColor = SIMD4<Float>(fogLit, fogDensity * (1.0 + 0.10 * m14Grade.haze))
        frameUniforms.fogParams = SIMD4<Float>(
            sky.fogHeightFalloff,
            settings.quality.tier == .high ? m14Grade.reflectionBoost : 0.0,
            Float(settings.debugView.rawValue),
            M26LightingRules.ssaoIndirectStrength
        )
        let m15MiddleTint = SIMD3<Float>(repeating: 1.0) + (m15Tint.horizonTint - SIMD3<Float>(repeating: 1.0)) * 0.35
        frameUniforms.skyHorizonColor = SIMD4<Float>(sky.horizonColor * m15Tint.horizonTint, 1.0)
        frameUniforms.skyMiddleColor = SIMD4<Float>(sky.middleColor * m15MiddleTint, 1.0)
        frameUniforms.skyZenithColor = SIMD4<Float>(sky.zenithColor, 1.0)
        frameUniforms.sunLowColor = SIMD4<Float>(sky.sunLowColor * m15Tint.horizonTint, 1.0)
        frameUniforms.sunHighColor = SIMD4<Float>(sky.sunHighColor * m15Tint.sunTint, 1.0)
        frameUniforms.oceanNearColor = SIMD4<Float>(sky.oceanNearColor, 1.0)
        frameUniforms.oceanFarColor = SIMD4<Float>(sky.oceanFarColor, 1.0)
        frameUniforms.hazeColor = SIMD4<Float>(sky.hazeColor * m15MiddleTint, 1.0)
        frameUniforms.skyParams = SIMD4<Float>(sky.sunRadius, sky.starIntensity, sky.sunIntensity * m15Tint.sunIntensityScale, m17Sky.glowBoost * m21Light.glowBoost)
        frameUniforms.cascadeSplits = cascadeSetup.splits
        frameUniforms.cascadeTexelSizes = cascadeSetup.texelSizes
        // shadowParams.w = 1 on medium/high enables AgX, wider soft PCF,
        // clustered lights and glass/paint reflection composite. Low stays 0
        // (ACES and the legacy 8-lamp path) to keep its workload unchanged.
        frameUniforms.shadowParams = SIMD4<Float>(0.00035, 1.6, 1.0, settings.quality == .low ? 0.0 : 1.0)
        let bloomScale = M16PerformanceGuard.bloomIntensityScale(
            quality: settings.quality, enabled: settings.bloomEnabled
        )
        // M25: the saved threshold slider keeps its range, shifted so the
        // default 1.05 lands on the M25 threshold of 1.20.
        let m25BloomThreshold = min(
            max(M26LightingRules.bloomThreshold + (settings.bloomThreshold - 1.05), RenderSettings.bloomThresholdRange.lowerBound),
            RenderSettings.bloomThresholdRange.upperBound
        )
        let m25BloomIntensity = M26LightingRules.bloomIntensity(
            nightFactor: nightFactor,
            goldenHour: m25Light.goldenHour,
            rain: ws.rainIntensity,
            quality: settings.quality
        )
        frameUniforms.bloomParams = SIMD4<Float>(
            m25BloomIntensity * m15Tint.bloomBoost * m21Light.bloomScale,
            m25BloomThreshold,
            m14Grade.warmth,
            m14Grade.filmic
        )
        frameUniforms.exposureParams = SIMD4<Float>(
            sky.exposureBias,
            edrHeadroom,
            outputPixelFormat == Renderer.edrPixelFormat ? 1.0 : 0.0,
            sky.exposureKey
        )
        frameUniforms.cycleParams = SIMD4<Float>(
            nightFactor,
            timeOfDay,
            DayNightCycle.sunElevation(atTime: timeOfDay),
            1.0 - nightFactor
        )
        let postStrength = settings.quality.postStrength
        let speedNorm: Float
        if let index = drivenCarIndex, index >= 0, index < carWorld.count {
            speedNorm = min(max(abs(carWorld.cars[index].state.speed) / 26.0, 0.0), 1.0)
        } else {
            speedNorm = min(max(simd_length(playerState.horizontalVelocity) / 9.0, 0.0), 1.0) * 0.35
        }
        frameUniforms.weatherParams = SIMD4<Float>(
            ws.rainIntensity,
            ws.wetness,
            ws.cloudCover,
            ws.lightningFlash
        )
        frameUniforms.postParams = SIMD4<Float>(
            settings.filmGrainEnabled ? postStrength.x * 1.08 : 0.0,
            M16PerformanceGuard.motionBlurStrength(
                base: postStrength.y, speedNorm: speedNorm,
                quality: settings.quality, enabled: settings.motionBlurEnabled
            ),
            postStrength.z,
            M19ReflectionRules.reflectionStrength(quality: settings.quality, postStrength: postStrength.w)
        )

        let uniformStride = MemoryLayout<FrameUniforms>.stride
        var m23Uniforms = M23Uniforms()
        m23Uniforms.envParams = SIMD4<Float>(
            m23Light.environmentIntensity,
            Float(m23Environment.mipCount),
            M23LightingRules.environmentRotation,
            1.0
        )
        m23Uniforms.materialParams = SIMD4<Float>(
            Float(M23MaterialRules.worldAtlasColumns),
            Float(M23MaterialRules.worldAtlasRows),
            M23MaterialRules.worldAtlasScale,
            Float(M23MaterialRules.characterAtlasColumns)
        )
        m23Uniforms.pbrParams = SIMD4<Float>(
            M23MaterialRules.roadNormalStrength,
            M23MaterialRules.sidewalkNormalStrength,
            M23MaterialRules.propsNormalStrength,
            M23MaterialRules.characterNormalStrength
        )
        m23Uniforms.contactParams = SIMD4<Float>(
            M26LightingRules.contactShadowStrength,
            M26LightingRules.contactShadowRadius,
            M26LightingRules.contactShadowHeight,
            M26LightingRules.ssaoIndirectStrength
        )
        // M23: capture the current sky before the scene pass so IBL and
        // reflections sample this frame's golden-hour or night environment.
        m23Environment.capture(commandBuffer: commandBuffer, frameUniforms: &frameUniforms)
        var cpuTimes: [PassKind: Double] = [:]

        // 1. Shadow cascades.
        let shadowCPUStart = CACurrentMediaTime()
        for cascadeIndex in 0..<cascadeCount {
            let shadowTexture = shadowTextures[cascadeIndex]
            let pass = MTLRenderPassDescriptor()
            pass.depthAttachment.texture = shadowTexture
            pass.depthAttachment.loadAction = .clear
            pass.depthAttachment.storeAction = .store
            pass.depthAttachment.clearDepth = 1.0
            if let stampBuffer = stampBuffer {
                var startIndex = MTLCounterDontSample
                var endIndex = MTLCounterDontSample
                if cascadeIndex == 0 {
                    startIndex = PassStamp.shadowStart
                }
                if cascadeIndex == cascadeCount - 1 {
                    endIndex = PassStamp.shadowEnd
                }
                Renderer.attachRenderTimestamps(
                    pass, buffer: stampBuffer, start: startIndex, end: endIndex, useVertexEnd: true
                )
            }
            guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else { return }
            encoder.label = "Shadow Cascade \(cascadeIndex)"
            encoder.setViewport(MTLViewport(
                originX: 0.0, originY: 0.0,
                width: Double(shadowTexture.width), height: Double(shadowTexture.height),
                znear: 0.0, zfar: 1.0
            ))
            encoder.setScissorRect(MTLScissorRect(
                x: 0, y: 0, width: shadowTexture.width, height: shadowTexture.height
            ))
            encoder.setDepthStencilState(shadowDepthState)
            encoder.setRenderPipelineState(cityShadowPipeline)
            encoder.setVertexBytes(&frameUniforms, length: uniformStride, index: 2)
            var cascadeIndexValue = UInt32(cascadeIndex)
            encoder.setVertexBytes(&cascadeIndexValue, length: MemoryLayout<UInt32>.stride, index: 3)
            for draw in instanceDrawsBuffer {
                // M33 pass 5: smoke and fire never cast shadows; keeping the
                // soft translucent puffs out of the cascades removes shadow-map
                // self-acne stripes and heavy blue underside banding.
                if draw.prototype == CityProto.m11Smoke || draw.prototype == CityProto.m11Fire { continue }
                guard draw.prototype >= 0, draw.prototype < prototypeMeshes.count,
                      let mesh = prototypeMeshes[draw.prototype] else { continue }
                encoder.setVertexBuffer(mesh.vertexBuffer, offset: 0, index: 0)
                encoder.setVertexBuffer(draw.buffer, offset: 0, index: 1)
                encoder.drawIndexedPrimitives(
                    type: .triangle,
                    indexCount: mesh.indexCount,
                    indexType: .uint32,
                    indexBuffer: mesh.indexBuffer,
                    indexBufferOffset: 0,
                    instanceCount: draw.count
                )
            }
            // M9 skinned character shadows share the same cascades.
            if !skinnedGroupsBuffer.isEmpty {
                encoder.setRenderPipelineState(skinnedShadowPipeline)
                encoder.setVertexBytes(&frameUniforms, length: uniformStride, index: 2)
                encoder.setVertexBytes(&cascadeIndexValue, length: MemoryLayout<UInt32>.stride, index: 3)
                for group in skinnedGroupsBuffer {
                    guard group.style >= 0, group.style < skinnedMeshes.count,
                          let mesh = skinnedMeshes[group.style] else { continue }
                    encoder.setVertexBuffer(mesh.vertexBuffer, offset: 0, index: 0)
                    encoder.setVertexBuffer(group.buffer, offset: 0, index: 1)
                    encoder.drawIndexedPrimitives(
                        type: .triangle,
                        indexCount: mesh.indexCount,
                        indexType: .uint32,
                        indexBuffer: mesh.indexBuffer,
                        indexBufferOffset: 0,
                        instanceCount: group.count
                    )
                }
                encoder.setRenderPipelineState(cityShadowPipeline)
            }
            encoder.endEncoding()
        }
        // 1b. M35 Phase 2 local light shadow tiles (medium/high only).
        if m35Profile.localShadowLights > 0 {
            for tile in 0..<M35ShadowRules.maxLocalLights {
                let param = m35ShadowParams[tile]
                if param.w < 0.5 { continue }
                let tileTexture = m35ShadowTiles[tile]
                let pass = MTLRenderPassDescriptor()
                pass.depthAttachment.texture = tileTexture
                pass.depthAttachment.loadAction = .clear
                pass.depthAttachment.storeAction = .store
                pass.depthAttachment.clearDepth = 1.0
                guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else { return }
                encoder.label = "M35 Local Shadow \(tile)"
                encoder.setViewport(MTLViewport(originX: 0, originY: 0, width: Double(tileTexture.width), height: Double(tileTexture.height), znear: 0, zfar: 1))
                encoder.setScissorRect(MTLScissorRect(x: 0, y: 0, width: tileTexture.width, height: tileTexture.height))
                encoder.setDepthStencilState(shadowDepthState)
                encoder.setRenderPipelineState(cityShadowPipeline)
                var localFrame = frameUniforms
                localFrame.lightViewProjection0 = m35ShadowMatrices[tile]
                encoder.setVertexBytes(&localFrame, length: uniformStride, index: 2)
                var cascadeZero = UInt32(0)
                encoder.setVertexBytes(&cascadeZero, length: MemoryLayout<UInt32>.stride, index: 3)
                for draw in instanceDrawsBuffer {
                    if draw.prototype == CityProto.m11Smoke || draw.prototype == CityProto.m11Fire || CityProto.isLightPool(draw.prototype) { continue }
                    guard draw.prototype >= 0, draw.prototype < prototypeMeshes.count,
                          let mesh = prototypeMeshes[draw.prototype] else { continue }
                    encoder.setVertexBuffer(mesh.vertexBuffer, offset: 0, index: 0)
                    encoder.setVertexBuffer(draw.buffer, offset: 0, index: 1)
                    encoder.drawIndexedPrimitives(
                        type: .triangle, indexCount: mesh.indexCount, indexType: .uint32,
                        indexBuffer: mesh.indexBuffer, indexBufferOffset: 0, instanceCount: draw.count
                    )
                }
                encoder.endEncoding()
            }
        }
        cpuTimes[.shadow] = (CACurrentMediaTime() - shadowCPUStart) * 1000.0

        // 2. HDR scene pass: sky first, then the lit PBR mesh with shadows.
        let sceneCPUStart = CACurrentMediaTime()
        let scenePass = MTLRenderPassDescriptor()
        scenePass.colorAttachments[0].texture = sceneTexture
        scenePass.colorAttachments[0].loadAction = .clear
        scenePass.colorAttachments[0].storeAction = .store
        scenePass.colorAttachments[0].clearColor = MTLClearColor(red: 0.012, green: 0.010, blue: 0.026, alpha: 1.0)
        scenePass.colorAttachments[1].texture = sceneMaskTexture
        scenePass.colorAttachments[1].loadAction = .clear
        scenePass.colorAttachments[1].storeAction = .store
        scenePass.colorAttachments[1].clearColor = MTLClearColor(red: 0.0, green: 0.0, blue: 0.0, alpha: 0.0)
        scenePass.colorAttachments[2].texture = indirectTexture
        scenePass.colorAttachments[2].loadAction = .clear
        scenePass.colorAttachments[2].storeAction = .store
        scenePass.colorAttachments[2].clearColor = MTLClearColor(red: 0.0, green: 0.0, blue: 0.0, alpha: 1.0)
        scenePass.depthAttachment.texture = depthTexture
        scenePass.depthAttachment.loadAction = .clear
        scenePass.depthAttachment.storeAction = .store
        scenePass.depthAttachment.clearDepth = 1.0
        if let stampBuffer = stampBuffer {
            Renderer.attachRenderTimestamps(
                scenePass,
                buffer: stampBuffer,
                start: PassStamp.sceneStart,
                end: PassStamp.sceneEnd,
                useVertexEnd: false
            )
        }
        guard let sceneEncoder = commandBuffer.makeRenderCommandEncoder(descriptor: scenePass) else { return }
        sceneEncoder.label = "Scene HDR"
        sceneEncoder.setViewport(MTLViewport(
            originX: 0.0, originY: 0.0,
            width: Double(renderWidth), height: Double(renderHeight),
            znear: 0.0, zfar: 1.0
        ))
        sceneEncoder.setScissorRect(MTLScissorRect(x: 0, y: 0, width: renderWidth, height: renderHeight))

        sceneEncoder.setDepthStencilState(skyDepthState)
        sceneEncoder.setRenderPipelineState(skyPipeline)
        sceneEncoder.setFragmentBytes(&frameUniforms, length: uniformStride, index: 0)
        sceneEncoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

        sceneEncoder.setDepthStencilState(meshDepthState)
        sceneEncoder.setRenderPipelineState(cityPipeline)
        sceneEncoder.setVertexBytes(&frameUniforms, length: uniformStride, index: 2)
        sceneEncoder.setFragmentBytes(&frameUniforms, length: uniformStride, index: 0)
        sceneEncoder.setFragmentBytes(&m23Uniforms, length: MemoryLayout<M23Uniforms>.stride, index: 1)
        sceneEncoder.setFragmentBytes(&m28LampUniforms, length: MemoryLayout<M28LampUniforms>.stride, index: 2)
        sceneEncoder.setFragmentBytes(&m34Lights, length: MemoryLayout<M34LightTable>.stride, index: 3)
        sceneEncoder.setFragmentBytes(&m35ShadowTable, length: MemoryLayout<M35LightShadowTable>.stride, index: 4)
        // M36: keep the mesh pass inside the 31-texture iOS simulator limit.
        for tile in 0..<3 {
            sceneEncoder.setFragmentTexture(m35ShadowTiles[tile], index: 28 + tile)
        }
        let fallbackShadow = shadowTextures[cascadeCount - 1]
        for index in 0..<Renderer.maxCascades {
            let texture = index < cascadeCount ? shadowTextures[index] : fallbackShadow
            sceneEncoder.setFragmentTexture(texture, index: index)
        }
        sceneEncoder.setFragmentTexture(detailTexture, index: 3)
        sceneEncoder.setFragmentTexture(worldAtlasTexture, index: 4)
        // M21 PBR maps: road, sidewalk, atlas normal/roughness/emissive and car paint.
        sceneEncoder.setFragmentTexture(m21Textures.roadAlbedo, index: 5)
        sceneEncoder.setFragmentTexture(m21Textures.roadNormalRough, index: 6)
        sceneEncoder.setFragmentTexture(m21Textures.sidewalkAlbedo, index: 7)
        sceneEncoder.setFragmentTexture(m21Textures.sidewalkNormalRough, index: 8)
        sceneEncoder.setFragmentTexture(m21Textures.atlasNormalRough, index: 9)
        sceneEncoder.setFragmentTexture(m21Textures.atlasEmissive, index: 10)
        sceneEncoder.setFragmentTexture(m21Textures.carPaintNormalRough, index: 11)
        // M22 original city life prop atlas.
        sceneEncoder.setFragmentTexture(m22PropsAtlasTexture, index: 12)
        // M23 environment cubemap and full PBR maps (26 fragment textures total).
        sceneEncoder.setFragmentTexture(m23Environment.cubemap, index: 13)
        sceneEncoder.setFragmentTexture(m23Textures.worldAlbedo, index: 14)
        sceneEncoder.setFragmentTexture(m23Textures.worldNormal, index: 15)
        sceneEncoder.setFragmentTexture(m23Textures.worldORM, index: 16)
        sceneEncoder.setFragmentTexture(m23Textures.roadORM, index: 17)
        sceneEncoder.setFragmentTexture(m23Textures.sidewalkORM, index: 18)
        sceneEncoder.setFragmentTexture(m23Textures.carPaintORM, index: 19)
        sceneEncoder.setFragmentTexture(m23Textures.propsNormal, index: 20)
        sceneEncoder.setFragmentTexture(m23Textures.propsORM, index: 21)
        // M27: 2x cloth atlas replaces the M23 character albedo at slot 22.
        sceneEncoder.setFragmentTexture(m27ClothAtlasTexture, index: 22)
        sceneEncoder.setFragmentTexture(m23Textures.characterNormal, index: 23)
        sceneEncoder.setFragmentTexture(m23Textures.characterORM, index: 24)
        sceneEncoder.setFragmentTexture(m23Textures.atlasORM, index: 25)
        // M25 clean sign atlas and face atlas.
        sceneEncoder.setFragmentTexture(m25SignAtlasTexture, index: 26)
        sceneEncoder.setFragmentTexture(m25FaceAtlasTexture, index: 27)
        for draw in instanceDrawsBuffer {
            // M27: lamp pools are deferred to the additive pass below.
            if CityProto.isLightPool(draw.prototype) { continue }
            guard draw.prototype >= 0, draw.prototype < prototypeMeshes.count,
                  let mesh = prototypeMeshes[draw.prototype] else { continue }
            sceneEncoder.setVertexBuffer(mesh.vertexBuffer, offset: 0, index: 0)
            sceneEncoder.setVertexBuffer(draw.buffer, offset: 0, index: 1)
            sceneEncoder.drawIndexedPrimitives(
                type: .triangle,
                indexCount: mesh.indexCount,
                indexType: .uint32,
                indexBuffer: mesh.indexBuffer,
                indexBufferOffset: 0,
                instanceCount: draw.count
            )
        }
        // M9 skinned characters use the 96-byte skinned vertex stream and a
        // 16-bone palette per instance. Fragment state (shadows + detail map)
        // is shared with the city pipeline.
        if !skinnedGroupsBuffer.isEmpty {
            sceneEncoder.setRenderPipelineState(skinnedPipeline)
            sceneEncoder.setVertexBytes(&frameUniforms, length: uniformStride, index: 2)
            for group in skinnedGroupsBuffer {
                guard group.style >= 0, group.style < skinnedMeshes.count,
                      let mesh = skinnedMeshes[group.style] else { continue }
                sceneEncoder.setVertexBuffer(mesh.vertexBuffer, offset: 0, index: 0)
                sceneEncoder.setVertexBuffer(group.buffer, offset: 0, index: 1)
                sceneEncoder.setVertexBuffer(group.tintBuffer, offset: 0, index: 3)
                sceneEncoder.drawIndexedPrimitives(
                    type: .triangle,
                    indexCount: mesh.indexCount,
                    indexType: .uint32,
                    indexBuffer: mesh.indexBuffer,
                    indexBufferOffset: 0,
                    instanceCount: group.count
                )
            }
            sceneEncoder.setRenderPipelineState(cityPipeline)
        }
        // M27 additive lamp pools: flag-25 quads draw after every opaque city,
        // skinned and character instance, with depth test but no depth write.
        // M28: the same additive overlay pass also re-draws the storefront
        // prototypes so flag-29 Tide Mart glass panes add subtle fresnel
        // reflection while the opaque interior stays visible underneath.
        func isM28OverlayProto(_ proto: Int) -> Bool {
            CityProto.isLightPool(proto)
                || proto == CityProto.storeConvenience
                || proto == CityProto.storeHardware
                || proto == CityProto.storeClothing
                || proto == CityProto.storeGarage
        }
        var hasPoolDraws = false
        for draw in instanceDrawsBuffer where isM28OverlayProto(draw.prototype) {
            hasPoolDraws = true
            break
        }
        if hasPoolDraws {
            sceneEncoder.setDepthStencilState(rainDepthState)
            sceneEncoder.setRenderPipelineState(poolPipeline)
            sceneEncoder.setVertexBytes(&frameUniforms, length: uniformStride, index: 2)
            sceneEncoder.setFragmentBytes(&frameUniforms, length: uniformStride, index: 0)
            sceneEncoder.setFragmentBytes(&m28LampOverlay, length: MemoryLayout<M28LampUniforms>.stride, index: 2)
            sceneEncoder.setFragmentBytes(&m34Lights, length: MemoryLayout<M34LightTable>.stride, index: 3)
            sceneEncoder.setFragmentBytes(&m35ShadowTable, length: MemoryLayout<M35LightShadowTable>.stride, index: 4)
            for tile in 0..<3 {
                sceneEncoder.setFragmentTexture(m35ShadowTiles[tile], index: 28 + tile)
            }
            for draw in instanceDrawsBuffer where isM28OverlayProto(draw.prototype) {
                guard draw.prototype >= 0, draw.prototype < prototypeMeshes.count,
                      let mesh = prototypeMeshes[draw.prototype] else { continue }
                sceneEncoder.setVertexBuffer(mesh.vertexBuffer, offset: 0, index: 0)
                sceneEncoder.setVertexBuffer(draw.buffer, offset: 0, index: 1)
                sceneEncoder.drawIndexedPrimitives(
                    type: .triangle,
                    indexCount: mesh.indexCount,
                    indexType: .uint32,
                    indexBuffer: mesh.indexBuffer,
                    indexBufferOffset: 0,
                    instanceCount: draw.count
                )
            }
            sceneEncoder.setFragmentBytes(&m28LampUniforms, length: MemoryLayout<M28LampUniforms>.stride, index: 2)
            sceneEncoder.setFragmentBytes(&m34Lights, length: MemoryLayout<M34LightTable>.stride, index: 3)
            sceneEncoder.setDepthStencilState(meshDepthState)
            sceneEncoder.setRenderPipelineState(cityPipeline)
        }
        // M34 blended glass pass (medium/high only; Low draws flag-32 glass in
        // the opaque pass to keep its workload close to the legacy frame).
        if settings.quality != .low {
            sceneEncoder.setDepthStencilState(rainDepthState)
            sceneEncoder.setRenderPipelineState(glassPipeline)
            sceneEncoder.setVertexBytes(&frameUniforms, length: uniformStride, index: 2)
            sceneEncoder.setFragmentBytes(&frameUniforms, length: uniformStride, index: 0)
            sceneEncoder.setFragmentBytes(&m34Lights, length: MemoryLayout<M34LightTable>.stride, index: 1)
            sceneEncoder.setFragmentTexture(m23Environment.cubemap, index: 0)
            for draw in instanceDrawsBuffer {
                if CityProto.isLightPool(draw.prototype) || draw.prototype == CityProto.m11Smoke { continue }
                guard draw.prototype >= 0, draw.prototype < prototypeMeshes.count,
                      let mesh = prototypeMeshes[draw.prototype] else { continue }
                sceneEncoder.setVertexBuffer(mesh.vertexBuffer, offset: 0, index: 0)
                sceneEncoder.setVertexBuffer(draw.buffer, offset: 0, index: 1)
                sceneEncoder.drawIndexedPrimitives(
                    type: .triangle,
                    indexCount: mesh.indexCount,
                    indexType: .uint32,
                    indexBuffer: mesh.indexBuffer,
                    indexBufferOffset: 0,
                    instanceCount: draw.count
                )
            }
            sceneEncoder.setDepthStencilState(meshDepthState)
            sceneEncoder.setRenderPipelineState(cityPipeline)
        }
        // M9 tyre spray: additive puffs behind moving traffic in wet weather.
        if let spray = sprayDraw,
           let sprayMesh = prototypeMeshes[CityProto.propSpray] {
            sceneEncoder.setDepthStencilState(rainDepthState)
            sceneEncoder.setRenderPipelineState(sprayPipeline)
            sceneEncoder.setVertexBytes(&frameUniforms, length: uniformStride, index: 2)
            sceneEncoder.setFragmentBytes(&frameUniforms, length: uniformStride, index: 0)
            sceneEncoder.setVertexBuffer(sprayMesh.vertexBuffer, offset: 0, index: 0)
            sceneEncoder.setVertexBuffer(spray.buffer, offset: 0, index: 1)
            sceneEncoder.drawIndexedPrimitives(
                type: .triangle,
                indexCount: sprayMesh.indexCount,
                indexType: .uint32,
                indexBuffer: sprayMesh.indexBuffer,
                indexBufferOffset: 0,
                instanceCount: spray.count
            )
        }
        // Light rain streaks in the same HDR pass (additive, depth tested).
        // Low quality and dry weather skip the rain draw completely.
        if rainStreaks > 0 {
            frameBudget.addRain(rainStreaks)
            sceneEncoder.setDepthStencilState(rainDepthState)
            sceneEncoder.setRenderPipelineState(rainPipeline)
            sceneEncoder.setVertexBytes(&frameUniforms, length: uniformStride, index: 0)
            sceneEncoder.setFragmentBytes(&frameUniforms, length: uniformStride, index: 0)
            sceneEncoder.drawPrimitives(
                type: .triangle,
                vertexStart: 0,
                vertexCount: rainStreaks * 6
            )
        }
        // M34 soft smoke: alpha-blended billboards drawn inside the opaque
        // scene pass after glass and rain. Depth test handles occlusion, and
        // the puffs stay out of the bloom pass so night smoke never blows out.
        if !m34SmokePuffs.isEmpty,
           let smokeBuffer = device.makeBuffer(
               bytes: m34SmokePuffs,
               length: MemoryLayout<M34SmokePuffInstance>.stride * m34SmokePuffs.count,
               options: .storageModeShared
           ) {
            sceneEncoder.setDepthStencilState(rainDepthState)
            sceneEncoder.setRenderPipelineState(smokePipeline)
            sceneEncoder.setVertexBytes(&frameUniforms, length: uniformStride, index: 0)
            sceneEncoder.setVertexBuffer(smokeBuffer, offset: 0, index: 1)
            sceneEncoder.setFragmentBytes(&frameUniforms, length: uniformStride, index: 0)
            sceneEncoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: m34SmokePuffs.count)
            sceneEncoder.setDepthStencilState(meshDepthState)
        }
        sceneEncoder.endEncoding()
        cpuTimes[.scene] = (CACurrentMediaTime() - sceneCPUStart) * 1000.0

        // 2b. M35 Phase 2 SSGI: half-res gather and denoise, medium/high only.
        if m35Profile.giTaps > 0 {
            var giU = M35GIUniforms()
            giU.invViewProjection = invViewProjection
            giU.viewProjection = viewProjection
            giU.cameraPosition = SIMD4<Float>(camera.eye.x, camera.eye.y, camera.eye.z, 1.0)
            giU.params0 = SIMD4<Float>(Float(renderWidth), Float(renderHeight), Float(m35GIRawTexture.width), Float(m35GIRawTexture.height))
            giU.params1 = SIMD4<Float>(elapsed, 3.5, M35PostRules.giStrength(profile: m35Profile), Float(m35Profile.giTaps))
            giU.params2 = SIMD4<Float>(0.1, Renderer.farZ, 0.02, 0.0)
            guard let giEnc = commandBuffer.makeComputeCommandEncoder() else { return }
            giEnc.label = "M35 SSGI"
            giEnc.setComputePipelineState(m35GIPipeline)
            giEnc.setTexture(sceneTexture, index: 0)
            giEnc.setTexture(depthTexture, index: 1)
            giEnc.setTexture(m35GIRawTexture, index: 2)
            giEnc.setBytes(&giU, length: MemoryLayout<M35GIUniforms>.stride, index: 0)
            giEnc.dispatchThreadgroups(
                MTLSize(width: (m35GIRawTexture.width + 7) / 8, height: (m35GIRawTexture.height + 7) / 8, depth: 1),
                threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1)
            )
            giEnc.endEncoding()
            guard let blurEnc = commandBuffer.makeComputeCommandEncoder() else { return }
            blurEnc.label = "M35 SSGI Denoise"
            blurEnc.setComputePipelineState(m35GIBlurPipeline)
            blurEnc.setTexture(m35GIRawTexture, index: 0)
            blurEnc.setTexture(m35GIBlurTexture, index: 1)
            blurEnc.setBytes(&giU, length: MemoryLayout<M35GIUniforms>.stride, index: 0)
            blurEnc.dispatchThreadgroups(
                MTLSize(width: (m35GIBlurTexture.width + 7) / 8, height: (m35GIBlurTexture.height + 7) / 8, depth: 1),
                threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1)
            )
            blurEnc.endEncoding()
        }

        // 3. Reflections: trace (RT, SSR, or cubemap) then denoise. M19 runs
        // this pass on every tier; Low uses the quarter-res cubemap fallback,
        // High/Ultra ray tracing is masked and quarter-res, SSR stays half-res.
        let reflectionCPUStart = CACurrentMediaTime()
        let reflectionWidth = reflectionRawTexture.width
        let reflectionHeight = reflectionRawTexture.height
        var reflectionUniforms = ReflectionUniforms()
        reflectionUniforms.viewProjection = viewProjection
        reflectionUniforms.invViewProjection = invViewProjection
        reflectionUniforms.view = viewMatrix
        reflectionUniforms.projection = projectionMatrix
        reflectionUniforms.invProjection = invProjection
        reflectionUniforms.cameraPosition = SIMD4<Float>(camera.eye.x, camera.eye.y, camera.eye.z, 1.0)
        reflectionUniforms.params0 = SIMD4<Float>(
            Float(renderWidth), Float(renderHeight), Float(reflectionWidth), Float(reflectionHeight)
        )
        reflectionUniforms.params1 = SIMD4<Float>(elapsed, 0.0, 120.0, 0.03)
        reflectionUniforms.params2 = SIMD4<Float>(
            2.5,
            Float(settings.debugView.rawValue),
            1.35,
            M19ReflectionRules.usesBoxDenoise(quality: settings.quality) ? 1.0 : 0.0
        )

        // M19: one small dispatch per reflection pipeline on the first frame
        // warms every variant the graphics menu can pick before loading ends.
        if !pipelinesWarmed {
            warmUpReflectionPipelines(
                commandBuffer: commandBuffer,
                scene: sceneTexture,
                depth: depthTexture,
                mask: sceneMaskTexture,
                raw: reflectionRawTexture,
                blur: reflectionBlurTexture,
                reflectionUniforms: &reflectionUniforms,
                frameUniforms: &frameUniforms,
                m23Environment: m23Environment.cubemap,
                m23Uniforms: &m23Uniforms,
                uniformStride: uniformStride
            )
            pipelinesWarmed = true
        }

        let counterCount = max(reflectionCounterBuffers.count, 1)
        let counterSlot = reflectionCounterIndex % counterCount
        let counterBuffer = reflectionCounterBuffers.isEmpty ? nil : reflectionCounterBuffers[counterSlot]
        reflectionCounterIndex = (counterSlot + 1) % counterCount
        let usesRT = reflectionBackend == .rayTraced
            && reflectionRTPipeline != nil
            && reflectionAccelerationStructure != nil
            && reflectionVertexBuffer != nil
            && reflectionIndexBuffer != nil
            && counterBuffer != nil
        if usesRT, let counterBuffer = counterBuffer,
           let blit = commandBuffer.makeBlitCommandEncoder() {
            blit.label = "Clear Reflection RT Counters"
            blit.fill(buffer: counterBuffer, range: 0..<M19ReflectionRules.rtCounterLength, value: 0)
            blit.endEncoding()
        }

        let traceDescriptor = MTLComputePassDescriptor()
        if let stampBuffer = stampBuffer {
            Renderer.attachComputeTimestamps(
                traceDescriptor, buffer: stampBuffer, start: PassStamp.reflectionStart, end: MTLCounterDontSample
            )
        }
        guard let traceEncoder = commandBuffer.makeComputeCommandEncoder(descriptor: traceDescriptor) else {
            return
        }
        traceEncoder.setTexture(sceneTexture, index: 0)
        traceEncoder.setTexture(depthTexture, index: 1)
        traceEncoder.setTexture(reflectionRawTexture, index: 2)
        traceEncoder.setTexture(sceneMaskTexture, index: 3)
        traceEncoder.setTexture(m23Environment.cubemap, index: 4)
        traceEncoder.setBytes(&reflectionUniforms, length: MemoryLayout<ReflectionUniforms>.stride, index: 0)
        if usesRT,
           let rtPipeline = reflectionRTPipeline,
           let accelerationStructure = reflectionAccelerationStructure,
           let proxyVertexBuffer = reflectionVertexBuffer,
           let proxyIndexBuffer = reflectionIndexBuffer,
           let counterBuffer = counterBuffer {
            traceEncoder.label = "Reflections RT"
            traceEncoder.setComputePipelineState(rtPipeline)
            traceEncoder.setAccelerationStructure(accelerationStructure, bufferIndex: 1)
            traceEncoder.setBuffer(proxyVertexBuffer, offset: 0, index: 2)
            traceEncoder.setBuffer(proxyIndexBuffer, offset: 0, index: 3)
            traceEncoder.setBytes(&frameUniforms, length: uniformStride, index: 4)
            traceEncoder.setBuffer(counterBuffer, offset: 0, index: 5)
            traceEncoder.setBytes(&m23Uniforms, length: MemoryLayout<M23Uniforms>.stride, index: 6)
        } else if reflectionBackend == .cubemap {
            traceEncoder.label = "Reflections Cubemap"
            traceEncoder.setComputePipelineState(reflectionCubemapPipeline)
            traceEncoder.setBytes(&frameUniforms, length: uniformStride, index: 1)
            traceEncoder.setBytes(&m23Uniforms, length: MemoryLayout<M23Uniforms>.stride, index: 2)
        } else {
            // Medium, or High/Ultra without a ready ray-tracing setup.
            traceEncoder.label = "Reflections SSR"
            traceEncoder.setComputePipelineState(reflectionSSRPipeline)
            traceEncoder.setBytes(&frameUniforms, length: uniformStride, index: 1)
            traceEncoder.setBytes(&m23Uniforms, length: MemoryLayout<M23Uniforms>.stride, index: 2)
            reflectionBackend = .screenSpace
        }
        traceEncoder.dispatchThreadgroups(
            MTLSize(width: (reflectionWidth + 7) / 8, height: (reflectionHeight + 7) / 8, depth: 1),
            threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1)
        )
        traceEncoder.endEncoding()

        let denoiseDescriptor = MTLComputePassDescriptor()
        if let stampBuffer = stampBuffer {
            Renderer.attachComputeTimestamps(
                denoiseDescriptor, buffer: stampBuffer, start: MTLCounterDontSample, end: PassStamp.reflectionEnd
            )
        }
        guard let denoiseEncoder = commandBuffer.makeComputeCommandEncoder(descriptor: denoiseDescriptor) else {
            return
        }
        denoiseEncoder.label = M19ReflectionRules.usesBoxDenoise(quality: settings.quality)
            ? "Reflection Box Denoise"
            : "Reflection Bilateral Denoise"
        denoiseEncoder.setComputePipelineState(reflectionDenoisePipeline)
        denoiseEncoder.setTexture(reflectionRawTexture, index: 0)
        denoiseEncoder.setTexture(depthTexture, index: 1)
        denoiseEncoder.setTexture(reflectionBlurTexture, index: 2)
        denoiseEncoder.setBytes(&reflectionUniforms, length: MemoryLayout<ReflectionUniforms>.stride, index: 0)
        denoiseEncoder.dispatchThreadgroups(
            MTLSize(width: (reflectionWidth + 7) / 8, height: (reflectionHeight + 7) / 8, depth: 1),
            threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1)
        )
        denoiseEncoder.endEncoding()
        cpuTimes[.reflections] = (CACurrentMediaTime() - reflectionCPUStart) * 1000.0

        // 4. SSAO at half resolution.
        let ssaoCPUStart = CACurrentMediaTime()
        let halfWidth = ssaoRawTexture.width
        let halfHeight = ssaoRawTexture.height
        let ssaoDescriptor = MTLComputePassDescriptor()
        if let stampBuffer = stampBuffer {
            Renderer.attachComputeTimestamps(
                ssaoDescriptor, buffer: stampBuffer, start: PassStamp.ssaoStart, end: PassStamp.ssaoEnd
            )
        }
        guard let ssaoEncoder = commandBuffer.makeComputeCommandEncoder(descriptor: ssaoDescriptor) else { return }
        ssaoEncoder.label = "SSAO Half-Res"
        ssaoEncoder.setComputePipelineState(ssaoPipeline)
        ssaoEncoder.setTexture(depthTexture, index: 0)
        ssaoEncoder.setTexture(ssaoRawTexture, index: 1)
        var ssaoUniforms = SSAOUniforms()
        ssaoUniforms.view = viewMatrix
        ssaoUniforms.projection = projectionMatrix
        ssaoUniforms.invProjection = invProjection
        // M25: SSAO kernel shared with the snapshot harness.
        ssaoUniforms.params0 = SIMD4<Float>(
            M26LightingRules.ssaoRadius,
            M26LightingRules.ssaoBias,
            max(settings.ssaoIntensity, M26LightingRules.ssaoIntensity),
            Float(M26LightingRules.ssaoSamples(for: settings.quality))
        )
        ssaoUniforms.params1 = SIMD4<Float>(
            Float(renderWidth), Float(renderHeight), Float(halfWidth), Float(halfHeight)
        )
        ssaoEncoder.setBytes(&ssaoUniforms, length: MemoryLayout<SSAOUniforms>.stride, index: 0)
        ssaoEncoder.dispatchThreadgroups(
            MTLSize(width: (halfWidth + 7) / 8, height: (halfHeight + 7) / 8, depth: 1),
            threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1)
        )
        ssaoEncoder.endEncoding()
        cpuTimes[.ssao] = (CACurrentMediaTime() - ssaoCPUStart) * 1000.0

        // 4. Depth-aware bilateral blur.
        let blurCPUStart = CACurrentMediaTime()
        let blurDescriptor = MTLComputePassDescriptor()
        if let stampBuffer = stampBuffer {
            Renderer.attachComputeTimestamps(
                blurDescriptor, buffer: stampBuffer, start: PassStamp.blurStart, end: PassStamp.blurEnd
            )
        }
        guard let blurEncoder = commandBuffer.makeComputeCommandEncoder(descriptor: blurDescriptor) else { return }
        blurEncoder.label = "SSAO Depth-Aware Blur"
        blurEncoder.setComputePipelineState(ssaoBlurPipeline)
        blurEncoder.setTexture(ssaoRawTexture, index: 0)
        blurEncoder.setTexture(depthTexture, index: 1)
        blurEncoder.setTexture(ssaoBlurTexture, index: 2)
        var blurUniforms = SSAOBlurUniforms()
        blurUniforms.params0 = SIMD4<Float>(
            Float(halfWidth), Float(halfHeight), Float(renderWidth), Float(renderHeight)
        )
        blurUniforms.params1 = SIMD4<Float>(0.1, Renderer.farZ, 2.5, 0.0)
        blurEncoder.setBytes(&blurUniforms, length: MemoryLayout<SSAOBlurUniforms>.stride, index: 0)
        blurEncoder.dispatchThreadgroups(
            MTLSize(width: (halfWidth + 7) / 8, height: (halfHeight + 7) / 8, depth: 1),
            threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1)
        )
        blurEncoder.endEncoding()
        cpuTimes[.ssaoBlur] = (CACurrentMediaTime() - blurCPUStart) * 1000.0

        // 5. Bloom: 13-tap downsample chain, then 9-tap tent upsample chain.
        let bloomCPUStart = CACurrentMediaTime()
        let mipCount = bloomDownTextures.count
        if mipCount >= 2, bloomUpTextures.count == mipCount - 1 {
            let downDescriptor = MTLComputePassDescriptor()
            if let stampBuffer = stampBuffer {
                Renderer.attachComputeTimestamps(
                    downDescriptor, buffer: stampBuffer, start: PassStamp.bloomStart, end: MTLCounterDontSample
                )
            }
            guard let downEncoder = commandBuffer.makeComputeCommandEncoder(descriptor: downDescriptor) else { return }
            downEncoder.label = "Bloom Downsample 13-tap"
            downEncoder.setComputePipelineState(bloomDownsamplePipeline)
            for level in 0..<mipCount {
                let source = (level == 0) ? sceneTexture : bloomDownTextures[level - 1]
                let destination = bloomDownTextures[level]
                var uniforms = BloomUniforms()
                uniforms.params0 = SIMD4<Float>(
                    1.0 / Float(max(source.width, 1)),
                    1.0 / Float(max(source.height, 1)),
                    m25BloomThreshold,
                    level == 0 ? 1.0 : 0.0
                )
                uniforms.params1 = SIMD4<Float>(0.0, 0.0, 0.0, 0.0)
                downEncoder.setTexture(source, index: 0)
                downEncoder.setTexture(destination, index: 1)
                downEncoder.setBytes(&uniforms, length: MemoryLayout<BloomUniforms>.stride, index: 0)
                downEncoder.dispatchThreadgroups(
                    MTLSize(width: (destination.width + 7) / 8, height: (destination.height + 7) / 8, depth: 1),
                    threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1)
                )
                if level < mipCount - 1 {
                    downEncoder.memoryBarrier(scope: .textures)
                }
            }
            downEncoder.endEncoding()

            let upDescriptor = MTLComputePassDescriptor()
            if let stampBuffer = stampBuffer {
                Renderer.attachComputeTimestamps(
                    upDescriptor, buffer: stampBuffer, start: MTLCounterDontSample, end: PassStamp.bloomEnd
                )
            }
            guard let upEncoder = commandBuffer.makeComputeCommandEncoder(descriptor: upDescriptor) else { return }
            upEncoder.label = "Bloom Upsample Tent 9-tap"
            upEncoder.setComputePipelineState(bloomUpsamplePipeline)
            for level in stride(from: mipCount - 2, through: 0, by: -1) {
                let source = (level == mipCount - 2) ? bloomDownTextures[mipCount - 1] : bloomUpTextures[level + 1]
                let base = bloomDownTextures[level]
                let destination = bloomUpTextures[level]
                var uniforms = BloomUniforms()
                uniforms.params0 = SIMD4<Float>(
                    1.0 / Float(max(source.width, 1)),
                    1.0 / Float(max(source.height, 1)),
                    0.0, 0.0
                )
                uniforms.params1 = SIMD4<Float>(1.0, 1.0, 0.0, 0.0)
                upEncoder.setTexture(source, index: 0)
                upEncoder.setTexture(base, index: 1)
                upEncoder.setTexture(destination, index: 2)
                upEncoder.setBytes(&uniforms, length: MemoryLayout<BloomUniforms>.stride, index: 0)
                upEncoder.dispatchThreadgroups(
                    MTLSize(width: (destination.width + 7) / 8, height: (destination.height + 7) / 8, depth: 1),
                    threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1)
                )
                if level > 0 {
                    upEncoder.memoryBarrier(scope: .textures)
                }
            }
            upEncoder.endEncoding()
        }
        cpuTimes[.bloom] = (CACurrentMediaTime() - bloomCPUStart) * 1000.0

        // 6. Auto exposure: average log luminance and eye adaptation.
        let exposureCPUStart = CACurrentMediaTime()
        let exposureWriteIndex = 1 - exposureReadIndex
        let exposureReadTexture = exposureTextures[exposureReadIndex]
        let exposureWriteTexture = exposureTextures[exposureWriteIndex]
        let telemetryIndex = timestampSlot?.index ?? Int(frameID % UInt64(exposureTelemetryBuffers.count))
        let telemetryBuffer = exposureTelemetryBuffers[telemetryIndex]
        let exposureDescriptor = MTLComputePassDescriptor()
        if let stampBuffer = stampBuffer {
            Renderer.attachComputeTimestamps(
                exposureDescriptor, buffer: stampBuffer, start: PassStamp.exposureStart, end: PassStamp.exposureEnd
            )
        }
        guard let exposureEncoder = commandBuffer.makeComputeCommandEncoder(descriptor: exposureDescriptor) else {
            return
        }
        exposureEncoder.label = "Auto Exposure"
        exposureEncoder.setComputePipelineState(autoExposurePipeline)
        exposureEncoder.setTexture(sceneTexture, index: 0)
        exposureEncoder.setTexture(exposureReadTexture, index: 1)
        exposureEncoder.setTexture(exposureWriteTexture, index: 2)
        var exposureUniforms = ExposureUniforms()
        exposureUniforms.params0 = SIMD4<Float>(deltaTime, sky.exposureKey, 0.25, 4.0)
        exposureUniforms.params1 = SIMD4<Float>(2.2, 1.1, 1.0, 0.0)
        exposureEncoder.setBytes(&exposureUniforms, length: MemoryLayout<ExposureUniforms>.stride, index: 0)
        exposureEncoder.setBuffer(telemetryBuffer, offset: 0, index: 1)
        exposureEncoder.dispatchThreadgroups(
            MTLSize(width: 1, height: 1, depth: 1),
            threadsPerThreadgroup: MTLSize(width: 256, height: 1, depth: 1)
        )
        exposureEncoder.endEncoding()
        cpuTimes[.exposure] = (CACurrentMediaTime() - exposureCPUStart) * 1000.0
        exposureReadIndex = exposureWriteIndex

        // 7. Tone map, composite, FXAA (Medium+) and present.
        let toneCPUStart = CACurrentMediaTime()
        let runFXAA = useFXAA && aaColorTexture != nil
        var tonePass = presentPass
        if runFXAA, let aaTexture = aaColorTexture {
            let aaPass = MTLRenderPassDescriptor()
            aaPass.colorAttachments[0].texture = aaTexture
            aaPass.colorAttachments[0].loadAction = .dontCare
            aaPass.colorAttachments[0].storeAction = .store
            tonePass = aaPass
        }
        if let stampBuffer = stampBuffer {
            Renderer.attachRenderTimestamps(
                tonePass,
                buffer: stampBuffer,
                start: PassStamp.toneStart,
                end: PassStamp.toneEnd,
                useVertexEnd: false
            )
        } else {
            Renderer.clearRenderTimestamps(tonePass)
        }
        guard let presentEncoder = commandBuffer.makeRenderCommandEncoder(descriptor: tonePass) else { return }
        presentEncoder.label = "Tone Map"
        presentEncoder.setRenderPipelineState(toneMapPipeline)
        presentEncoder.setFragmentBytes(&frameUniforms, length: uniformStride, index: 0)
        presentEncoder.setFragmentTexture(sceneTexture, index: 0)
        presentEncoder.setFragmentTexture(ssaoBlurTexture, index: 1)
        presentEncoder.setFragmentTexture(bloomResultTexture, index: 2)
        presentEncoder.setFragmentTexture(exposureWriteTexture, index: 3)
        presentEncoder.setFragmentTexture(reflectionBlurTexture, index: 4)
        presentEncoder.setFragmentTexture(depthTexture, index: 5)
        presentEncoder.setFragmentTexture(sceneMaskTexture, index: 6)
        presentEncoder.setFragmentTexture(indirectTexture, index: 7)
        presentEncoder.setFragmentTexture(m35GIBlurTexture, index: 8)
        presentEncoder.setFragmentBytes(&m35Post, length: MemoryLayout<M35PostUniforms>.stride, index: 1)
        presentEncoder.setFragmentBytes(&m35Probes, length: MemoryLayout<M35ProbeTable>.stride, index: 2)
        presentEncoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        presentEncoder.endEncoding()
        if runFXAA, let aaTexture = aaColorTexture {
            guard let fxaaEncoder = commandBuffer.makeRenderCommandEncoder(descriptor: presentPass) else { return }
            fxaaEncoder.label = "M37 FXAA"
            fxaaEncoder.setRenderPipelineState(fxaaPipeline)
            fxaaEncoder.setFragmentTexture(aaTexture, index: 0)
            var fxaaParams = SIMD4<Float>(
                1.0 / Float(max(outputWidth, 1)), 1.0 / Float(max(outputHeight, 1)), 1.0, 0.0
            )
            fxaaEncoder.setFragmentBytes(&fxaaParams, length: MemoryLayout<SIMD4<Float>>.stride, index: 0)
            fxaaEncoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            fxaaEncoder.endEncoding()
        }
        cpuTimes[.toneMap] = (CACurrentMediaTime() - toneCPUStart) * 1000.0

        // M36 UI test: when a frame grab is pending, copy the finished drawable
        // to a shared texture so the app can write a JPEG on the next callback.
        var m36GrabSeq = 0
        var m36GrabDrawDelayMs = 0
        let m36PendingSeq = M36FrameGrab.shared.pendingSeq
        if m36PendingSeq > 0 && M36FrameGrab.shared.handledSeq != m36PendingSeq {
            let sourceTexture = drawable.texture
            if m36GrabTexture == nil || m36GrabTexture?.width != sourceTexture.width
                || m36GrabTexture?.height != sourceTexture.height
                || m36GrabTexture?.pixelFormat != sourceTexture.pixelFormat {
                let grabDescriptor = MTLTextureDescriptor.texture2DDescriptor(
                    pixelFormat: sourceTexture.pixelFormat,
                    width: sourceTexture.width,
                    height: sourceTexture.height,
                    mipmapped: false
                )
                grabDescriptor.usage = [.shaderRead]
                grabDescriptor.storageMode = .shared
                m36GrabTexture = device.makeTexture(descriptor: grabDescriptor)
            }
            if let destinationTexture = m36GrabTexture, let blit = commandBuffer.makeBlitCommandEncoder() {
                blit.copy(
                    from: sourceTexture, sourceSlice: 0, sourceLevel: 0,
                    sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
                    sourceSize: MTLSize(width: sourceTexture.width, height: sourceTexture.height, depth: 1),
                    to: destinationTexture, destinationSlice: 0, destinationLevel: 0,
                    destinationOrigin: MTLOrigin(x: 0, y: 0, z: 0)
                )
                blit.endEncoding()
                m36GrabSeq = m36PendingSeq
                m36GrabDrawDelayMs = max(0, Int((Date().timeIntervalSince1970 - M36FrameGrab.shared.requestedAt) * 1000))
                M36FrameGrab.shared.handledSeq = m36PendingSeq
            }
        }

        let totalCPU = (CACurrentMediaTime() - drawStart) * 1000.0
        let passes = PassKind.allCases.map { kind in
            PassTiming(kind: kind, cpuMs: cpuTimes[kind] ?? 0.0, gpuMs: nil)
        }
        latestTiming = FrameTimingSnapshot(
            cpuMs: max(totalCPU, 0.0),
            gpuMs: latestTiming.gpuMs,
            passes: passes,
            gpuPassTimingAvailable: stampBuffer != nil,
            exposure: Double(latestExposureTelemetry.x),
            averageLuminance: Double(latestExposureTelemetry.y),
            targetExposure: Double(latestExposureTelemetry.z)
        )

        commandBuffer.addCompletedHandler { [weak self] completed in
            let gpuStart = completed.gpuStartTime
            let gpuEnd = completed.gpuEndTime
            var gpuTotalMs: Double? = nil
            if gpuStart > 0.0, gpuEnd > gpuStart {
                let ms = (gpuEnd - gpuStart) * 1000.0
                if ms.isFinite, ms >= 0.0 {
                    gpuTotalMs = ms
                }
            }
            let stamps: [UInt64]?
            if let stampBuffer = stampBuffer {
                stamps = PassTimestampRecorder.resolveTimestamps(stampBuffer)
            } else {
                stamps = nil
            }
            var rtCounters = SIMD4<UInt32>(repeating: 0)
            if usesRT, let counterBuffer = counterBuffer {
                let counters = counterBuffer.contents().bindMemory(to: UInt32.self, capacity: 4)
                rtCounters = SIMD4<UInt32>(counters[0], counters[1], counters[2], counters[3])
            }
            DispatchQueue.main.async {
                self?.finishFrame(
                    frameID: frameID,
                    slotIndex: timestampSlot?.index,
                    stamps: stamps,
                    gpuTotalMs: gpuTotalMs,
                    telemetryBuffer: telemetryBuffer,
                    rtCounters: rtCounters
                )
            }
        }
        if m36GrabSeq > 0, let grabTexture = m36GrabTexture {
            commandBuffer.addCompletedHandler { completed in
                guard completed.status == .completed else { return }
                let m36ReadStart = Date().timeIntervalSince1970
                let width = grabTexture.width
                let height = grabTexture.height
                let bytesPerRow = width * 4
                var pixels = [UInt8](repeating: 0, count: bytesPerRow * height)
                pixels.withUnsafeMutableBytes { raw in
                    if let base = raw.baseAddress {
                        grabTexture.getBytes(
                            base, bytesPerRow: bytesPerRow,
                            from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0
                        )
                    }
                }
                let colorSpace = CGColorSpaceCreateDeviceRGB()
                let bitmapInfo = CGBitmapInfo(
                    rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
                )
                guard let provider = CGDataProvider(data: Data(pixels) as CFData),
                      let image = CGImage(
                        width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                        bytesPerRow: bytesPerRow, space: colorSpace, bitmapInfo: bitmapInfo,
                        provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
                      ) else { return }
                let m36ReadMs = max(0, Int((Date().timeIntervalSince1970 - m36ReadStart) * 1000))
                DispatchQueue.main.async {
                    M36FrameGrab.shared.handler?(m36GrabSeq, image, m36GrabDrawDelayMs, m36ReadMs)
                }
            }
        }
        renderedFrameCount &+= 1
        commandBuffer.present(drawable)
        commandBuffer.commit()
        didCommit = true
    }

    /// Counts real geometry draws and triangles for the performance overlay.
    private func updateFrameCounters(
        instanceDraws: [InstanceDraw],
        skinnedGroups: [SkinnedDrawGroup],
        sprayDraw: (buffer: MTLBuffer, count: Int)?,
        cascadeCount: Int,
        rainStreaks: Int
    ) {
        var draws = 0
        var triangles = 0
        let cascadePasses = max(cascadeCount, 0)

        for draw in instanceDraws {
            guard draw.prototype >= 0, draw.prototype < prototypeMeshes.count,
                  let mesh = prototypeMeshes[draw.prototype] else { continue }
            let tris = (mesh.indexCount / 3) * max(draw.count, 0)
            triangles += tris * (1 + cascadePasses)
            draws += 1 + cascadePasses
        }
        for group in skinnedGroups {
            guard group.style >= 0, group.style < skinnedMeshes.count,
                  let mesh = skinnedMeshes[group.style] else { continue }
            let tris = (mesh.indexCount / 3) * max(group.count, 0)
            triangles += tris * (1 + cascadePasses)
            draws += 1 + cascadePasses
        }
        // Sky full-screen triangle.
        draws += 1
        triangles += 1
        if let spray = sprayDraw, CityProto.propSpray < prototypeMeshes.count,
           let mesh = prototypeMeshes[CityProto.propSpray] {
            draws += 1
            triangles += (mesh.indexCount / 3) * max(spray.count, 0)
        }
        if rainStreaks > 0 {
            draws += 1
            triangles += rainStreaks * 2
        }
        if M19ReflectionRules.runsReflectionPass(quality: settings.quality) {
            draws += 2 // reflection trace + denoise
        }
        draws += 2 // SSAO + blur
        let mipCount = bloomDownTextures.count
        if mipCount >= 2 {
            draws += mipCount + (mipCount - 1)
        }
        draws += 2 // auto exposure + tone map/world composite
        lastDrawCalls = max(draws, 0)
        lastTriangleCount = max(triangles, 0)
    }

    // MARK: - Targets

    /// M19: dispatches one tiny threadgroup through every reflection kernel
    /// variant so the first quality switch never compiles a pipeline.
    private func warmUpReflectionPipelines(
        commandBuffer: MTLCommandBuffer,
        scene: MTLTexture,
        depth: MTLTexture,
        mask: MTLTexture,
        raw: MTLTexture,
        blur: MTLTexture,
        reflectionUniforms: inout ReflectionUniforms,
        frameUniforms: inout FrameUniforms,
        m23Environment: MTLTexture,
        m23Uniforms: inout M23Uniforms,
        uniformStride: Int
    ) {
        guard let encoder = commandBuffer.makeComputeCommandEncoder() else { return }
        encoder.label = "M19 Reflection Pipeline Warm-Up"
        let groups = MTLSize(
            width: M19ReflectionRules.warmupThreadgroups,
            height: M19ReflectionRules.warmupThreadgroups,
            depth: 1
        )
        let threads = MTLSize(width: 8, height: 8, depth: 1)
        let reflectionStride = MemoryLayout<ReflectionUniforms>.stride

        // SSR variant.
        encoder.setComputePipelineState(reflectionSSRPipeline)
        encoder.setTexture(scene, index: 0)
        encoder.setTexture(depth, index: 1)
        encoder.setTexture(raw, index: 2)
        encoder.setTexture(mask, index: 3)
        encoder.setBytes(&reflectionUniforms, length: reflectionStride, index: 0)
        encoder.setBytes(&frameUniforms, length: uniformStride, index: 1)
        encoder.setTexture(m23Environment, index: 4)
        encoder.setBytes(&m23Uniforms, length: MemoryLayout<M23Uniforms>.stride, index: 2)
        encoder.dispatchThreadgroups(groups, threadsPerThreadgroup: threads)

        // Cubemap variant (Low fallback).
        encoder.setComputePipelineState(reflectionCubemapPipeline)
        encoder.setTexture(scene, index: 0)
        encoder.setTexture(depth, index: 1)
        encoder.setTexture(raw, index: 2)
        encoder.setTexture(mask, index: 3)
        encoder.setBytes(&reflectionUniforms, length: reflectionStride, index: 0)
        encoder.setBytes(&frameUniforms, length: uniformStride, index: 1)
        encoder.setTexture(m23Environment, index: 4)
        encoder.setBytes(&m23Uniforms, length: MemoryLayout<M23Uniforms>.stride, index: 2)
        encoder.dispatchThreadgroups(groups, threadsPerThreadgroup: threads)

        // Ray-traced variant when the device has it.
        if let rtPipeline = reflectionRTPipeline,
           let accelerationStructure = reflectionAccelerationStructure,
           let proxyVertexBuffer = reflectionVertexBuffer,
           let proxyIndexBuffer = reflectionIndexBuffer,
           let counterBuffer = reflectionCounterBuffers.first {
            encoder.setComputePipelineState(rtPipeline)
            encoder.setTexture(scene, index: 0)
            encoder.setTexture(depth, index: 1)
            encoder.setTexture(raw, index: 2)
            encoder.setTexture(mask, index: 3)
            encoder.setBytes(&reflectionUniforms, length: reflectionStride, index: 0)
            encoder.setAccelerationStructure(accelerationStructure, bufferIndex: 1)
            encoder.setBuffer(proxyVertexBuffer, offset: 0, index: 2)
            encoder.setBuffer(proxyIndexBuffer, offset: 0, index: 3)
            encoder.setBytes(&frameUniforms, length: uniformStride, index: 4)
            encoder.setBuffer(counterBuffer, offset: 0, index: 5)
            encoder.setTexture(m23Environment, index: 4)
            encoder.setBytes(&m23Uniforms, length: MemoryLayout<M23Uniforms>.stride, index: 6)
            encoder.dispatchThreadgroups(groups, threadsPerThreadgroup: threads)
        }

        // Denoise variant (bilateral and box branches share one pipeline).
        encoder.setComputePipelineState(reflectionDenoisePipeline)
        encoder.setTexture(raw, index: 0)
        encoder.setTexture(depth, index: 1)
        encoder.setTexture(blur, index: 2)
        encoder.setBytes(&reflectionUniforms, length: reflectionStride, index: 0)
        encoder.dispatchThreadgroups(groups, threadsPerThreadgroup: threads)
        encoder.endEncoding()
    }

    private func targetKey(width: Int, height: Int, quality: GraphicsQuality, backend: ReflectionBackend) -> String {
        "\(width)x\(height)-\(quality.rawValue)-\(backend.rawValue)"
    }

    private func makeTargetSet(
        width: Int,
        height: Int,
        quality: GraphicsQuality,
        backend: ReflectionBackend
    ) -> RenderTargets? {
        let colorDescriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: Renderer.scenePixelFormat, width: width, height: height, mipmapped: false
        )
        colorDescriptor.usage = [.renderTarget, .shaderRead]
        colorDescriptor.storageMode = .private

        let maskDescriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: Renderer.sceneMaskPixelFormat, width: width, height: height, mipmapped: false
        )
        maskDescriptor.usage = [.renderTarget, .shaderRead]
        maskDescriptor.storageMode = .private

        let indirectDescriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: Renderer.scenePixelFormat, width: width, height: height, mipmapped: false
        )
        indirectDescriptor.usage = [.renderTarget, .shaderRead]
        indirectDescriptor.storageMode = .private

        let depthDescriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: Renderer.depthPixelFormat, width: width, height: height, mipmapped: false
        )
        depthDescriptor.usage = [.renderTarget, .shaderRead]
        depthDescriptor.storageMode = .private

        let aoDescriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: Renderer.aoPixelFormat,
            width: max(1, width / 2), height: max(1, height / 2), mipmapped: false
        )
        aoDescriptor.usage = [.shaderRead, .shaderWrite]
        aoDescriptor.storageMode = .private

        // M19: Low and ray-traced High/Ultra use quarter resolution; Medium
        // and the SSR fallback stay at half resolution.
        let reflectionSize = M19ReflectionRules.reflectionResolution(
            renderWidth: width, renderHeight: height, quality: quality, backend: backend
        )
        let reflectionDescriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: Renderer.reflectionPixelFormat,
            width: reflectionSize.width, height: reflectionSize.height, mipmapped: false
        )
        reflectionDescriptor.usage = [.shaderRead, .shaderWrite]
        reflectionDescriptor.storageMode = .private

        guard let newScene = device.makeTexture(descriptor: colorDescriptor),
              let newMask = device.makeTexture(descriptor: maskDescriptor),
              let newIndirect = device.makeTexture(descriptor: indirectDescriptor),
              let newDepth = device.makeTexture(descriptor: depthDescriptor),
              let newRawAO = device.makeTexture(descriptor: aoDescriptor),
              let newBlurAO = device.makeTexture(descriptor: aoDescriptor),
              let newRawReflection = device.makeTexture(descriptor: reflectionDescriptor),
              let newBlurReflection = device.makeTexture(descriptor: reflectionDescriptor) else {
            logger.error("Could not allocate scene, mask, depth, AO, or reflection targets at \(width)x\(height).")
            return nil
        }
        newScene.label = "Scene Direct HDR RGBA16F"
        newMask.label = "Scene Reflection Mask R8"
        newIndirect.label = "Scene Indirect HDR RGBA16F"
        newDepth.label = "Scene Depth32F"
        newRawAO.label = "SSAO Raw Half-Res"
        newBlurAO.label = "SSAO Blurred Half-Res"
        newRawReflection.label = "Reflection Raw \(reflectionSize.width)x\(reflectionSize.height)"
        newBlurReflection.label = "Reflection Denoised \(reflectionSize.width)x\(reflectionSize.height)"

        let mipCount = max(2, min(M26LightingRules.bloomMipCount(for: quality), 8))
        var newDown: [MTLTexture] = []
        var newUp: [MTLTexture] = []
        newDown.reserveCapacity(mipCount)
        newUp.reserveCapacity(mipCount - 1)
        var bloomWidth = max(1, width / 2)
        var bloomHeight = max(1, height / 2)
        for level in 0..<mipCount {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: Renderer.bloomPixelFormat, width: bloomWidth, height: bloomHeight, mipmapped: false
            )
            descriptor.usage = [.shaderRead, .shaderWrite]
            descriptor.storageMode = .private
            guard let texture = device.makeTexture(descriptor: descriptor) else {
                logger.error("Could not allocate bloom level \(level).")
                return nil
            }
            texture.label = "Bloom Down \(level) \(bloomWidth)x\(bloomHeight)"
            newDown.append(texture)
            if level < mipCount - 1 {
                guard let upTexture = device.makeTexture(descriptor: descriptor) else {
                    logger.error("Could not allocate bloom upsample level \(level).")
                    return nil
                }
                upTexture.label = "Bloom Up \(level) \(bloomWidth)x\(bloomHeight)"
                newUp.append(upTexture)
            }
            bloomWidth = max(1, bloomWidth / 2)
            bloomHeight = max(1, bloomHeight / 2)
        }
        guard let firstUp = newUp.first else { return nil }
        return RenderTargets(
            scene: newScene,
            depth: newDepth,
            mask: newMask,
            indirect: newIndirect,
            reflectionRaw: newRawReflection,
            reflectionBlur: newBlurReflection,
            ssaoRaw: newRawAO,
            ssaoBlur: newBlurAO,
            bloomDown: newDown,
            bloomUp: newUp,
            bloomResult: firstUp
        )
    }

    private func applyTargets(_ set: RenderTargets) {
        sceneTexture = set.scene
        depthTexture = set.depth
        sceneMaskTexture = set.mask
        indirectTexture = set.indirect
        reflectionRawTexture = set.reflectionRaw
        reflectionBlurTexture = set.reflectionBlur
        ssaoRawTexture = set.ssaoRaw
        ssaoBlurTexture = set.ssaoBlur
        bloomDownTextures = set.bloomDown
        bloomUpTextures = set.bloomUp
        bloomResultTexture = set.bloomResult
    }

    /// M19: builds target sets for all four qualities once so a quality switch
    /// swaps cached textures instead of allocating on the frame.
    private func warmTargetCache(width: Int, height: Int) {
        guard !targetCacheWarmed else { return }
        targetCacheWarmed = true
        for quality in GraphicsQuality.allCases {
            let backend = M19ReflectionRules.backend(
                quality: quality,
                rayTracingAvailable: capabilities.supportsRayTracing,
                rayTracingReady: rayTracingReady
            )
            let key = targetKey(width: width, height: height, quality: quality, backend: backend)
            if targetCache[key] == nil,
               let set = makeTargetSet(width: width, height: height, quality: quality, backend: backend) {
                targetCache[key] = set
            }
        }
    }

    private func ensureTargets(width: Int, height: Int) -> Bool {
        guard width > 0, height > 0 else { return false }
        if width != targetWidth || height != targetHeight {
            targetCache.removeAll(keepingCapacity: true)
            targetCacheWarmed = false
        }
        let key = targetKey(width: width, height: height, quality: settings.quality, backend: reflectionBackend)
        if !targetsDirty,
           width == targetWidth, height == targetHeight,
           key == activeTargetKey,
           sceneTexture != nil, sceneMaskTexture != nil, indirectTexture != nil, depthTexture != nil,
           reflectionRawTexture != nil, reflectionBlurTexture != nil,
           ssaoRawTexture != nil, ssaoBlurTexture != nil, bloomResultTexture != nil {
            return true
        }
        if let cached = targetCache[key] {
            applyTargets(cached)
            activeTargetKey = key
            targetWidth = width
            targetHeight = height
            targetsDirty = false
            warmTargetCache(width: width, height: height)
            return true
        }
        guard let built = makeTargetSet(
            width: width, height: height, quality: settings.quality, backend: reflectionBackend
        ) else {
            return false
        }
        targetCache[key] = built
        applyTargets(built)
        activeTargetKey = key
        targetWidth = width
        targetHeight = height
        targetsDirty = false
        warmTargetCache(width: width, height: height)
        return true
    }

    // MARK: - Frame completion

    private func finishFrame(
        frameID: UInt64,
        slotIndex: Int?,
        stamps: [UInt64]?,
        gpuTotalMs: Double?,
        telemetryBuffer: MTLBuffer,
        rtCounters: SIMD4<UInt32>
    ) {
        defer {
            if let slotIndex = slotIndex {
                timestampRecorder.release(slotIndex)
            }
        }
        guard frameID >= lastAppliedGPUFameID else { return }
        lastAppliedGPUFameID = frameID

        // Shared-memory telemetry written by the exposure kernel.
        let telemetry = telemetryBuffer.contents().load(as: SIMD4<Float>.self)
        if telemetry.x.isFinite, telemetry.x > 0.0 {
            latestExposureTelemetry = telemetry
        }
        // M19: RT counters from the rotating shared buffer (rays, masked
        // pixels, threads). Log at most once per second to keep the log calm.
        if rtCounters.x > 0 || rtCounters.y > 0 || rtCounters.z > 0 {
            lastReflectionRays = Int(rtCounters.x)
            lastReflectionMaskedPixels = Int(rtCounters.y)
            lastReflectionThreads = Int(rtCounters.z)
            let now = CACurrentMediaTime()
            if now - lastRTLogTime >= 1.0 {
                lastRTLogTime = now
                logger.notice(
                    "rt_rays=\(self.lastReflectionRays, privacy: .public) rt_masked_pixels=\(self.lastReflectionMaskedPixels, privacy: .public) rt_threads=\(self.lastReflectionThreads, privacy: .public)"
                )
            }
        }

        var timing = latestTiming
        timing.gpuMs = gpuTotalMs
        if let stamps = stamps {
            let ranges: [(PassKind, Int, Int)] = [
                (.shadow, PassStamp.shadowStart, PassStamp.shadowEnd),
                (.scene, PassStamp.sceneStart, PassStamp.sceneEnd),
                (.reflections, PassStamp.reflectionStart, PassStamp.reflectionEnd),
                (.ssao, PassStamp.ssaoStart, PassStamp.ssaoEnd),
                (.ssaoBlur, PassStamp.blurStart, PassStamp.blurEnd),
                (.bloom, PassStamp.bloomStart, PassStamp.bloomEnd),
                (.exposure, PassStamp.exposureStart, PassStamp.exposureEnd),
                (.toneMap, PassStamp.toneStart, PassStamp.toneEnd)
            ]
            var anyGPU = false
            for index in timing.passes.indices {
                let kind = timing.passes[index].kind
                if let range = ranges.first(where: { $0.0 == kind }) {
                    let measured = PassTimestampRecorder.milliseconds(stamps, from: range.1, to: range.2)
                    timing.passes[index].gpuMs = measured
                    if measured != nil {
                        anyGPU = true
                    }
                }
            }
            timing.gpuPassTimingAvailable = anyGPU
        } else {
            timing.gpuPassTimingAvailable = false
        }

        if latestExposureTelemetry.x.isFinite, latestExposureTelemetry.x > 0.0 {
            timing.exposure = Double(latestExposureTelemetry.x)
            if latestExposureTelemetry.y.isFinite {
                timing.averageLuminance = Double(latestExposureTelemetry.y)
            }
            if latestExposureTelemetry.z.isFinite {
                timing.targetExposure = Double(latestExposureTelemetry.z)
            }
        }
        latestTiming = timing
    }

    // MARK: - Camera

    private func makeCamera() -> CameraState {
        // M12: room camera. Same shoulder feel, clamped inside the room walls.
        if let def = interiorWorld.activeDefinition, interiorWorld.phase == .inside || interiorWorld.phase == .exiting {
            let origin = def.origin
            let local = interiorWorld.localPlayer
            let ppos = SIMD3<Float>(origin.x + local.x, 0.0, origin.y + local.y)
            let pose = ThirdPersonCamera.pose(
                playerPosition: ppos,
                yaw: orbitYaw,
                pitch: orbitPitch,
                distance: min(cameraDistance, 4.2),
                world: collisionWorld
            )
            var eye = pose.eye
            let margin: Float = 0.32
            eye.x = min(max(eye.x, origin.x - def.width * 0.5 + margin), origin.x + def.width * 0.5 - margin)
            eye.z = min(max(eye.z, origin.y - def.depth * 0.5 + margin), origin.y + def.depth * 0.5 - margin)
            eye.y = min(max(eye.y, 0.45), def.height - 0.22)
            let target = ppos + SIMD3<Float>(0.0, 1.45, 0.0)
            let dir = simd_normalize(target - eye)
            let right = simd_length(simd_cross(dir, SIMD3<Float>(0.0, 1.0, 0.0))) > 0.001
                ? simd_normalize(simd_cross(dir, SIMD3<Float>(0.0, 1.0, 0.0)))
                : SIMD3<Float>(1.0, 0.0, 0.0)
            let up = simd_normalize(simd_cross(right, dir))
            return CameraState(eye: eye, target: target, forward: dir, right: right, up: up, fovY: pose.fovY)
        }
        // M4: chase camera while driving, shoulder camera on foot.
        if let index = drivenCarIndex, index >= 0, index < carWorld.count {
            let car = carWorld.cars[index]
            let pose = ChaseCamera.pose(
                carPosition: car.state.position,
                carYaw: car.state.yaw,
                carSpeed: car.state.speed,
                camera: chaseCamera,
                world: collisionWorld
            )
            let driveSpeed = abs(car.state.speed)
            let shakeNorm = Float(min(max(driveSpeed / 28.0, 0.0), 1.0))
            let shake = M16PerformanceGuard.shakeOffset(
                time: lastElapsed, speedNorm: shakeNorm, aiming: false,
                quality: settings.quality, enabled: settings.cameraShakeEnabled
            )
            let shakenEye = pose.eye + pose.right * shake.x + pose.up * shake.y
            let shakenTarget = pose.target + pose.right * shake.x * 1.6 + pose.up * shake.y * 1.6
            return CameraState(
                eye: shakenEye,
                target: shakenTarget,
                forward: pose.forward,
                right: pose.right,
                up: pose.up,
                fovY: pose.fovY
            )
        }
        // M14 over-the-shoulder rig: wide offset, shoulder swap, collision,
        // distance and eye smoothing, plus a small speed-driven FOV widening.
        let aimingFirearm = weaponFire.aimHeld && economy.equippedWeapon.isFirearm && drivenCarIndex == nil
            && interiorWorld.active == nil
        let camDt = lastSimulationDeltaTime > 0.0 ? lastSimulationDeltaTime : (1.0 / 60.0)
        cameraSmoothShoulderSide = M14CameraRig.smoothedShoulderSide(
            current: cameraSmoothShoulderSide, left: cameraShoulderLeft, deltaTime: camDt
        )
        var aimYaw = orbitYaw
        var aimPitch = orbitPitch
        if aimingFirearm {
            aimYaw = PlayerController.wrapAngle(orbitYaw + weaponFire.recoilYaw * 0.008)
            aimPitch = min(
                max(orbitPitch + weaponFire.recoilPitch * Float.pi / 180.0 * 0.55, ThirdPersonCamera.minPitch),
                ThirdPersonCamera.maxPitch
            )
        }
        let wantedDistance = aimingFirearm
            ? min(cameraDistance, M14CameraRig.aimDistance)
            : cameraDistance
        let distanceBlend = 1.0 - expf(-10.0 * min(max(camDt, 0.0), 0.1))
        cameraSmoothDistance += (wantedDistance - cameraSmoothDistance) * distanceBlend
        if !cameraSmoothDistance.isFinite {
            cameraSmoothDistance = wantedDistance
        }
        let poseDistance = max(cameraSmoothDistance, ThirdPersonCamera.minDistance)
        let shoulderMagnitude = M14CameraRig.shoulderOffset(aiming: aimingFirearm)
            + (aimingFirearm ? M14CameraRig.aimShift : 0.0)
        let pose = ThirdPersonCamera.pose(
            playerPosition: playerState.position,
            yaw: aimYaw,
            pitch: aimPitch,
            distance: poseDistance,
            world: collisionWorld,
            shoulderOffset: cameraSmoothShoulderSide * shoulderMagnitude
        )
        var eye = pose.eye
        if let previous = cameraSmoothEye, simd_distance(previous, pose.eye) <= 3.0 {
            let candidate = M14CameraRig.smoothVector(current: previous, target: pose.eye, deltaTime: camDt)
            if !collisionWorld.isPointBlocked(x: candidate.x, y: candidate.y, z: candidate.z, margin: 0.20) {
                eye = candidate
            }
        }
        cameraSmoothEye = eye
        let speedNorm = min(max(playerState.speed / 8.0, 0.0), 1.0)
        let footShake = M16PerformanceGuard.shakeOffset(
            time: lastElapsed, speedNorm: speedNorm * 0.55, aiming: aimingFirearm,
            quality: settings.quality, enabled: settings.cameraShakeEnabled
        )
        eye = eye + pose.right * footShake.x + pose.up * footShake.y
        let fov = M14CameraRig.fovRadians(
            aiming: aimingFirearm,
            speedNorm: speedNorm,
            sprintScale: playerState.isSprinting ? 1.0 : 0.55
        )
        let target = eye + pose.forward * ThirdPersonCamera.lookAhead
        return CameraState(
            eye: eye,
            target: target,
            forward: pose.forward,
            right: pose.right,
            up: pose.up,
            fovY: fov
        )
    }

    // MARK: - Timestamp attachments

    private static func attachRenderTimestamps(
        _ descriptor: MTLRenderPassDescriptor,
        buffer: MTLCounterSampleBuffer,
        start: Int,
        end: Int,
        useVertexEnd: Bool
    ) {
        guard let attachment = descriptor.sampleBufferAttachments[0] else { return }
        attachment.sampleBuffer = buffer
        if useVertexEnd {
            attachment.startOfVertexSampleIndex = start
            attachment.endOfVertexSampleIndex = end
            attachment.startOfFragmentSampleIndex = MTLCounterDontSample
            attachment.endOfFragmentSampleIndex = MTLCounterDontSample
        } else {
            attachment.startOfVertexSampleIndex = start
            attachment.endOfVertexSampleIndex = MTLCounterDontSample
            attachment.startOfFragmentSampleIndex = MTLCounterDontSample
            attachment.endOfFragmentSampleIndex = end
        }
    }

    private static func clearRenderTimestamps(_ descriptor: MTLRenderPassDescriptor) {
        guard let attachment = descriptor.sampleBufferAttachments[0] else { return }
        attachment.sampleBuffer = nil
        attachment.startOfVertexSampleIndex = MTLCounterDontSample
        attachment.endOfVertexSampleIndex = MTLCounterDontSample
        attachment.startOfFragmentSampleIndex = MTLCounterDontSample
        attachment.endOfFragmentSampleIndex = MTLCounterDontSample
    }

    private static func attachComputeTimestamps(
        _ descriptor: MTLComputePassDescriptor,
        buffer: MTLCounterSampleBuffer,
        start: Int,
        end: Int
    ) {
        guard let attachment = descriptor.sampleBufferAttachments[0] else { return }
        attachment.sampleBuffer = buffer
        attachment.startOfEncoderSampleIndex = start
        attachment.endOfEncoderSampleIndex = end
    }
}
