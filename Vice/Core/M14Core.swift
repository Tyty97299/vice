import Foundation
import simd

// M14 look pass. Pure value types and math so every camera, viewmodel, prop
// and material rule can be checked by the headless self-test.

enum M14Version {
    static let marketing = "1.4.0"
    static let build = 16
    static let label = "VICE 1.4.0 · M14"
    static let settingsLabel = "VICE 1.4.0 · BUILD 16"
    static let tag = "v1.4.0"
    static let ipaName = "Vice_v1.4.0.ipa"
}

// MARK: - Camera rig

enum M14CameraRig {
    static let baseFovDegrees: Float = 58.0
    static let shoulderOffset: Float = 0.62
    static let aimShoulderOffset: Float = 0.46
    static let aimDistance: Float = 2.1
    static let aimFovScale: Float = 0.86
    static let maxSpeedFovBonus: Float = 5.5
    static let shoulderBlendRate: Float = 9.0
    static let aimShift: Float = 0.36
    static let smoothingRate: Float = 16.0
    static let collisionMargin: Float = 0.28
    static let minGroundClearance: Float = 0.35
    static let minDistance: Float = ThirdPersonCamera.minDistance
    static let maxDistance: Float = ThirdPersonCamera.maxDistance

    static func shoulderOffset(aiming: Bool) -> Float {
        aiming ? aimShoulderOffset : shoulderOffset
    }

    /// Smoothly moves the shoulder side from -1 (left) to +1 (right).
    static func smoothedShoulderSide(current: Float, left: Bool, deltaTime: Float) -> Float {
        let dt = deltaTime.isFinite ? min(max(deltaTime, 0.0), 0.1) : 0.0
        let target: Float = left ? -1.0 : 1.0
        let blend = 1.0 - expf(-shoulderBlendRate * dt)
        let next = current + (target - current) * blend
        return min(max(next, -1.0), 1.0)
    }

    /// FOV in radians. Aiming narrows the view; speed widens it a little.
    static func fovRadians(aiming: Bool, speedNorm: Float, sprintScale: Float = 1.0) -> Float {
        let speed = min(max(speedNorm.isFinite ? speedNorm : 0.0, 0.0), 1.0)
        let deg: Float
        if aiming {
            deg = baseFovDegrees * aimFovScale
        } else {
            let shaped = powf(speed, 1.45)
            deg = baseFovDegrees + maxSpeedFovBonus * shaped * min(max(sprintScale, 0.0), 1.0)
        }
        return deg * Float.pi / 180.0
    }

    /// Exponential smoothing that stays stable for any delta time.
    static func smoothVector(current: SIMD3<Float>, target: SIMD3<Float>, deltaTime: Float) -> SIMD3<Float> {
        let dt = deltaTime.isFinite ? min(max(deltaTime, 0.0), 0.1) : 0.0
        let blend = 1.0 - expf(-smoothingRate * dt)
        let next = current + (target - current) * blend
        guard next.x.isFinite, next.y.isFinite, next.z.isFinite else { return target }
        return next
    }

    /// Clamps a candidate eye point to a safe distance in front of a wall.
    static func collisionStep(forDistance distance: Float, minDistance: Float) -> Float {
        let d = distance.isFinite ? distance : minDistance
        let low = min(max(minDistance, 0.2), maxDistance)
        let clamped = min(max(d, low), maxDistance)
        return max(low, clamped - 0.30)
    }
}

// MARK: - First-person viewmodel

enum M14HeldWeapon: String, CaseIterable {
    case none
    case pistol
    case shotgun

    static func from(_ weapon: WeaponID) -> M14HeldWeapon {
        switch weapon {
        case .pistol: return .pistol
        case .shotgun: return .shotgun
        default: return .none
        }
    }
}

struct M14ViewModelState: Equatable {
    var visible: Bool = false
    var weapon: M14HeldWeapon = .none
    var swayX: Float = 0.0
    var swayY: Float = 0.0
    var bobX: Float = 0.0
    var bobY: Float = 0.0
    var recoil: Float = 0.0
    var reloadProgress: Float = 0.0
    var sprintLower: Float = 0.0
    var aimBlend: Float = 0.0
    var shoulderLeft: Bool = false
}

struct M14ViewModelAnimator {
    private(set) var state = M14ViewModelState()
    private var time: Float = 0.0
    private var sway = SIMD2<Float>(0.0, 0.0)
    private var sprintBlend: Float = 0.0
    private var aimBlend: Float = 0.0
    private var reloadBlend: Float = 0.0
    private var kick: Float = 0.0
    private var bobAmount: Float = 0.0

    private static func approach(_ value: Float, _ target: Float, dt: Float, rate: Float) -> Float {
        let step = max(rate, 0.0) * dt
        let delta = target - value
        if abs(delta) <= step { return target }
        return value + (delta > 0.0 ? step : -step)
    }

    mutating func reset() {
        state = M14ViewModelState()
        time = 0.0
        sway = SIMD2<Float>(0.0, 0.0)
        sprintBlend = 0.0
        aimBlend = 0.0
        reloadBlend = 0.0
        kick = 0.0
        bobAmount = 0.0
    }

    mutating func update(
        deltaTime: Float,
        weapon: M14HeldWeapon,
        onFoot: Bool,
        speed: Float,
        sprinting: Bool,
        grounded: Bool,
        aiming: Bool,
        reloadFraction: Float,
        lookDelta: SIMD2<Float>,
        shotFired: Bool
    ) -> M14ViewModelState {
        let dt = deltaTime.isFinite ? min(max(deltaTime, 0.0), 0.1) : 0.0
        let safeSpeed = speed.isFinite ? max(speed, 0.0) : 0.0
        time += dt
        let visible = onFoot && weapon != .none
        let move = grounded ? min(max(safeSpeed / 6.5, 0.0), 1.0) : 0.0
        bobAmount = M14ViewModelAnimator.approach(bobAmount, move, dt: dt, rate: 7.0)

        let lookX = lookDelta.x.isFinite ? min(max(lookDelta.x, -0.25), 0.25) : 0.0
        let lookY = lookDelta.y.isFinite ? min(max(lookDelta.y, -0.25), 0.25) : 0.0
        let targetSway = SIMD2<Float>(
            min(max(-lookX * 3.4, -1.0), 1.0),
            min(max(lookY * 2.6, -1.0), 1.0)
        )
        let swayBlend = 1.0 - expf(-10.0 * dt)
        sway += (targetSway - sway) * swayBlend
        sway.x = min(max(sway.x, -1.0), 1.0)
        sway.y = min(max(sway.y, -1.0), 1.0)

        let sprintTarget: Float = (visible && sprinting && safeSpeed > 4.2) ? 1.0 : 0.0
        sprintBlend = M14ViewModelAnimator.approach(sprintBlend, sprintTarget, dt: dt, rate: 8.0)
        let aimTarget: Float = (visible && aiming) ? 1.0 : 0.0
        aimBlend = M14ViewModelAnimator.approach(aimBlend, aimTarget, dt: dt, rate: 12.0)
        let reloadTarget = reloadFraction.isFinite ? min(max(reloadFraction, 0.0), 1.0) : 0.0
        reloadBlend = M14ViewModelAnimator.approach(
            reloadBlend, reloadTarget, dt: dt, rate: reloadTarget > reloadBlend ? 16.0 : 10.0
        )

        if shotFired {
            kick = 1.0
        } else {
            kick = M14ViewModelAnimator.approach(kick, 0.0, dt: dt, rate: weapon == .shotgun ? 7.5 : 10.5)
        }

        let bobFreq: Float = sprintBlend > 0.5 ? 10.5 : 6.8
        let phase = time * bobFreq
        // M15 calmer viewmodel sway: scaled down so walking reads smoother.
        let bobX = sinf(phase) * 0.55 * bobAmount * (1.0 - aimBlend * 0.55) * M15LookRules.viewmodelBobScale
        let bobY = abs(cosf(phase)) * 0.42 * bobAmount * (1.0 - aimBlend * 0.45) * M15LookRules.viewmodelBobScale
        let recoilScale: Float = weapon == .shotgun ? 1.0 : 0.78

        state = M14ViewModelState(
            visible: visible,
            weapon: weapon,
            swayX: sway.x,
            swayY: sway.y,
            bobX: bobX,
            bobY: bobY,
            recoil: min(max(kick * recoilScale, 0.0), 1.0),
            reloadProgress: reloadBlend,
            sprintLower: sprintBlend,
            aimBlend: aimBlend,
            shoulderLeft: state.shoulderLeft
        )
        return state
    }
}

// MARK: - Prop catalog and caps

enum M14PropKind: Int, CaseIterable {
    case parkingMeter = 0
    case trashBag
    case newspaperBox
    case planter
    case trafficCone
    case roadWorkSign
    case umbrella
    case beachChair
    case satelliteDish
    case rooftopUnit
    case contactShadow

    var prototypeIndex: Int { M14PropCatalog.base + rawValue }
    var displayName: String {
        switch self {
        case .parkingMeter: return "parking meter"
        case .trashBag: return "trash bag"
        case .newspaperBox: return "newspaper box"
        case .planter: return "planter"
        case .trafficCone: return "traffic cone"
        case .roadWorkSign: return "road work sign"
        case .umbrella: return "umbrella"
        case .beachChair: return "beach chair"
        case .satelliteDish: return "satellite dish"
        case .rooftopUnit: return "rooftop unit"
        case .contactShadow: return "contact shadow"
        }
    }
}

struct M14PropSpec: Equatable {
    let kind: M14PropKind
    let footprintRadius: Float
    let maxPerFrame: Int
    let cullDistance: Float
    let materialFlag: Float
    let isSmallDetail: Bool
    let isPooled: Bool
}

enum M14PropCatalog {
    static let base = CityProto.m13EffectBase + CityProto.m13EffectCount
    static let count = M14PropKind.allCases.count
    static let prototypeCount = base + count
    static let maxPlantedPerChunk = 34
    static let maxRooftopPerChunk = 10
    static let maxNewPropInstancesPerFrame = 192
    static let maxContactShadowsPerFrame = 48
    static let maxInstancesPerPrototype = 64
    static let highDetailCullDistance: Float = 62.0
    static let lowDetailCullDistance: Float = 30.0

    static let specs: [M14PropSpec] = [
        M14PropSpec(kind: .parkingMeter, footprintRadius: 0.16, maxPerFrame: 24, cullDistance: 62.0, materialFlag: 19.0, isSmallDetail: true, isPooled: true),
        M14PropSpec(kind: .trashBag, footprintRadius: 0.36, maxPerFrame: 20, cullDistance: 50.0, materialFlag: 0.0, isSmallDetail: true, isPooled: true),
        M14PropSpec(kind: .newspaperBox, footprintRadius: 0.30, maxPerFrame: 16, cullDistance: 55.0, materialFlag: 19.0, isSmallDetail: true, isPooled: true),
        M14PropSpec(kind: .planter, footprintRadius: 0.48, maxPerFrame: 20, cullDistance: 58.0, materialFlag: 0.0, isSmallDetail: true, isPooled: true),
        M14PropSpec(kind: .trafficCone, footprintRadius: 0.22, maxPerFrame: 24, cullDistance: 52.0, materialFlag: 0.0, isSmallDetail: true, isPooled: true),
        M14PropSpec(kind: .roadWorkSign, footprintRadius: 0.46, maxPerFrame: 10, cullDistance: 58.0, materialFlag: 0.0, isSmallDetail: true, isPooled: true),
        M14PropSpec(kind: .umbrella, footprintRadius: 1.05, maxPerFrame: 16, cullDistance: 70.0, materialFlag: 14.0, isSmallDetail: true, isPooled: true),
        M14PropSpec(kind: .beachChair, footprintRadius: 0.55, maxPerFrame: 18, cullDistance: 66.0, materialFlag: 14.0, isSmallDetail: true, isPooled: true),
        M14PropSpec(kind: .satelliteDish, footprintRadius: 0.55, maxPerFrame: 12, cullDistance: 90.0, materialFlag: 19.0, isSmallDetail: false, isPooled: true),
        M14PropSpec(kind: .rooftopUnit, footprintRadius: 0.95, maxPerFrame: 16, cullDistance: 110.0, materialFlag: 19.0, isSmallDetail: false, isPooled: true),
        M14PropSpec(kind: .contactShadow, footprintRadius: 1.20, maxPerFrame: 48, cullDistance: 58.0, materialFlag: 18.0, isSmallDetail: true, isPooled: true)
    ]

    static func spec(for kind: M14PropKind) -> M14PropSpec {
        specs[kind.rawValue]
    }

    static var frameCapSum: Int {
        specs.reduce(0) { $0 + $1.maxPerFrame }
    }

    static func isValid(prototypeCount: Int) -> Bool {
        prototypeCount >= M14PropCatalog.prototypeCount
            && prototypeCount <= CityProto.prototypeCount
            && count == M14PropKind.allCases.count
            && specs.count == count
            && base >= CityProto.m13EffectBase + CityProto.m13EffectCount
            && frameCapSum <= maxNewPropInstancesPerFrame + maxContactShadowsPerFrame + 40
    }
}

// MARK: - Look grade and material specs

struct M14LookGrade: Equatable {
    let warmth: Float
    let contrast: Float
    let filmic: Float
    let reflectionBoost: Float
    let haze: Float

    static func grade(timeOfDay: Float, nightFactor: Float, sunset: Float) -> M14LookGrade {
        let night = min(max(nightFactor.isFinite ? nightFactor : 0.0, 0.0), 1.0)
        let dusk = min(max(sunset.isFinite ? sunset : 0.0, 0.0), 1.0)
        let hour = timeOfDay.isFinite ? timeOfDay : 12.0
        let middayCool: Float = (hour > 10.5 && hour < 16.5) ? -0.10 : 0.0
        let warmth: Float = min(max(0.20 * dusk - 0.06 * night + middayCool * 0.5, -0.25), 0.25)
        let contrast: Float = min(max(0.42 + 0.22 * dusk + 0.10 * night, 0.0), 0.9)
        let filmic: Float = 0.70
        let reflectionBoost: Float = 0.30
        let haze: Float = min(max(0.28 + 0.18 * dusk + 0.10 * night, 0.0), 0.7)
        return M14LookGrade(
            warmth: warmth, contrast: contrast, filmic: filmic,
            reflectionBoost: reflectionBoost, haze: haze
        )
    }
}

struct M14MaterialSpec: Equatable {
    let name: String
    let flag: Float
    let roughness: Float
    let seamStrength: Float
    let sheen: Float
}

enum M14MaterialCatalog {
    static let specs: [M14MaterialSpec] = [
        M14MaterialSpec(name: "skin", flag: 13.0, roughness: 0.52, seamStrength: 0.0, sheen: 0.14),
        M14MaterialSpec(name: "cloth", flag: 14.0, roughness: 0.82, seamStrength: 0.22, sheen: 0.04),
        M14MaterialSpec(name: "hair", flag: 15.0, roughness: 0.58, seamStrength: 0.0, sheen: 0.10),
        M14MaterialSpec(name: "shoe", flag: 16.0, roughness: 0.66, seamStrength: 0.10, sheen: 0.08),
        M14MaterialSpec(name: "wetStreet", flag: 1.0, roughness: 0.24, seamStrength: 0.0, sheen: 0.28),
        M14MaterialSpec(name: "water", flag: 2.0, roughness: 0.08, seamStrength: 0.0, sheen: 0.42),
        M14MaterialSpec(name: "contactShadow", flag: 18.0, roughness: 0.95, seamStrength: 0.0, sheen: 0.0)
    ]

    static let minFlag: Float = 1.0
    static let maxFlag: Float = 19.0

    static func flag(for name: String) -> Float? {
        specs.first { $0.name == name }?.flag
    }

    static func contains(flag: Float) -> Bool {
        specs.contains { abs($0.flag - flag) < 0.01 }
    }
}

enum M14PerformanceGuard {
    static let maxNewPropInstances = M14PropCatalog.maxNewPropInstancesPerFrame
    static let maxContactShadows = M14PropCatalog.maxContactShadowsPerFrame
    static let maxViewModelInstances = 1
    static let maxCameraRigs = 1
    static let ipaByteLimit = 1_000_000_000
    static let maxChunkProps = M14PropCatalog.maxPlantedPerChunk

    static func isWithinPropCap(count: Int) -> Bool {
        count >= 0 && count <= maxNewPropInstances
    }

    static func isWithinContactShadowCap(count: Int) -> Bool {
        count >= 0 && count <= maxContactShadows
    }

    static func isWithinIPALimit(bytes: Int) -> Bool {
        bytes > 0 && bytes < ipaByteLimit
    }
}
