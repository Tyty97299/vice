import Foundation
import simd

// M17: city look and bug sweep. Pure value types so the headless self-test can
// check every facade rule, sky/weather factor, layout threshold and bug-fix
// invariant without Metal or UIKit.

enum M17Version {
    static let marketing = "1.7.0"
    static let build = 19
    static let label = "VICE 1.7.0 · M17"
    static let settingsLabel = "VICE 1.7.0 · BUILD 19"
    static let tag = "v1.7.0"
    static let ipaName = "Vice_v1.7.0.ipa"
}

// MARK: - Facade catalog

enum M17FacadeFeature: String, CaseIterable, Hashable {
    case layeredFacade
    case windowFrames
    case reflectiveGlass
    case balconies
    case ledges
    case cornices
    case storefrontAwnings
    case shutters
    case doors
    case roofParapets
    case waterTowers
    case acUnits
    case groundGrime
    case groundCracks
    case patchedConcrete
    case steppedTower
    case litNightWindows
}

enum M17FacadeCatalog {
    /// Every layered feature the M17 building and skyline generators carry.
    static let requiredFeatures = Set(M17FacadeFeature.allCases)
    static let featureCount = M17FacadeFeature.allCases.count

    /// M17 appends two stepped downtown tower prototypes after the M15 props.
    static let towerPrototypeCount = 2
    static let towerFloors = CityProto.buildingFloorMax
    static let tierStartFloors: [Int] = [0, 8, 11]
    static let tierHalfWidths: [Float] = [9.85, 7.90, 5.80]
    static let tierCount = 3

    /// Ground-level wear is placed only on free wall or plinth strips so it
    /// never covers a shop window, door or awning.
    static let wearLayersPerSide = 8
    static let plinthFaceOffset: Float = 0.222
    static let wallWearOffset: Float = 0.060
    static let shutterSlatCount = 8
    static let roofUnitCap = 4

    static func hasAllFeatures(_ features: Set<M17FacadeFeature>) -> Bool {
        requiredFeatures.isSubset(of: features)
    }

    static func tierIndex(forFloor floor: Int) -> Int {
        if floor >= tierStartFloors[2] { return 2 }
        if floor >= tierStartFloors[1] { return 1 }
        return 0
    }

    static func tierHalfWidth(forFloor floor: Int) -> Float {
        tierHalfWidths[tierIndex(forFloor: floor)]
    }

    /// Downtown lots rise in three stepped tiers; outer districts keep the
    /// existing 3...14 floor prototypes.
    static func usesSteppedTower(downtown: Bool) -> Bool {
        downtown
    }

    static func isSteppedTowerPrototype(_ prototype: Int) -> Bool {
        prototype >= CityProto.m17TowerBase && prototype < CityProto.m17TowerBase + CityProto.m17TowerCount
    }

    static func towerPrototypeFloors() -> Int {
        towerFloors
    }
}

// MARK: - Sky and weather rules

struct M17SkyLook: Equatable {
    let twilight: Float
    let starVisibility: Float
    let glowBoost: Float
    let hazeScale: Float
    let streetDarken: Float
    let cloudSpeedX: Float
    let cloudSpeedY: Float
}

enum M17SkyWeatherRules {
    /// Slow cloud drift: the shader advances the deck by these UV speeds per
    /// second. Overcast weather moves a little faster but stays gentle.
    static let baseCloudSpeed = SIMD2<Float>(0.0028, 0.0011)
    static let overcastCloudSpeed = SIMD2<Float>(0.0052, 0.0020)
    static let cloudUVScale: Float = 0.62
    static let twilightWidth: Float = 0.20
    static let minHazeScale: Float = 0.65
    static let maxHazeScale: Float = 1.85
    static let maxGlowBoost: Float = 1.75

    private static func clamp01(_ value: Float) -> Float {
        value.isFinite ? min(max(value, 0.0), 1.0) : 0.0
    }

    private static func smoothstep(_ edge0: Float, _ edge1: Float, _ x: Float) -> Float {
        let t = clamp01((x - edge0) / max(edge1 - edge0, 0.0001))
        return t * t * (3.0 - 2.0 * t)
    }

    /// Gaussian warm band centred on the horizon (sun elevation zero).
    static func twilightBand(sunElevation: Float) -> Float {
        let e = sunElevation.isFinite ? sunElevation : 0.0
        let t = e / twilightWidth
        return expf(-t * t)
    }

    /// Stars fade out under cloud cover or rain and only show on clear nights.
    static func starVisibility(night: Float, cloudCover: Float, rain: Float) -> Float {
        let n = clamp01(night)
        let clouds = clamp01(cloudCover)
        let wet = clamp01(rain)
        let clearSky = 1.0 - smoothstep(0.15, 0.65, clouds)
        let drySky = 1.0 - smoothstep(0.05, 0.35, wet)
        return clamp01(smoothstep(0.35, 0.80, n) * clearSky * drySky)
    }

    /// Rain makes lamps, neon and lit windows glow harder, strongest at night.
    static func glowBoost(rain: Float, wetness: Float, night: Float) -> Float {
        let wet = clamp01(rain)
        let soaked = clamp01(wetness)
        let n = clamp01(night)
        let raw = 1.0 + (wet * 0.50 + soaked * 0.25) * (0.35 + 0.65 * n)
        return min(max(raw, 1.0), maxGlowBoost)
    }

    /// Extra darkening applied to wet asphalt in the shader.
    static func streetDarken(rain: Float, wetness: Float) -> Float {
        let wet = clamp01(rain)
        let soaked = clamp01(wetness)
        return min(max(0.30 + 0.14 * soaked + 0.12 * wet, 0.0), 0.52)
    }

    /// Distance haze fits the time of day and weather: thinner at midday,
    /// thicker at dawn, dusk, night and in rain.
    static func hazeScale(timeOfDay: Float, night: Float, rain: Float, cloudCover: Float) -> Float {
        let hour = timeOfDay.isFinite ? timeOfDay.truncatingRemainder(dividingBy: 24.0) : 12.0
        let wrapped = hour < 0 ? hour + 24.0 : hour
        let dawn = min(abs(wrapped - 6.5), abs(wrapped - 30.5)) / 2.5
        let dusk = min(abs(wrapped - 18.5), abs(wrapped - 42.5)) / 2.5
        let twilight = max(expf(-dawn * dawn), expf(-dusk * dusk))
        let n = clamp01(night)
        let w = clamp01(rain)
        let c = clamp01(cloudCover)
        let raw = 0.80 + 0.24 * twilight + 0.16 * n + 0.22 * w + 0.14 * c
        return min(max(raw, minHazeScale), maxHazeScale)
    }

    static func cloudSpeed(cloudCover: Float, wind: Float) -> SIMD2<Float> {
        let c = clamp01(cloudCover)
        let w = (wind.isFinite ? min(max(wind, 0.5), 1.5) : 1.0)
        return (baseCloudSpeed + overcastCloudSpeed * c) * w
    }

    static func look(
        timeOfDay: Float,
        nightFactor: Float,
        sunElevation: Float,
        cloudCover: Float,
        rain: Float,
        wetness: Float,
        wind: Float = 1.0
    ) -> M17SkyLook {
        let speed = cloudSpeed(cloudCover: cloudCover, wind: wind)
        return M17SkyLook(
            twilight: twilightBand(sunElevation: sunElevation),
            starVisibility: starVisibility(night: nightFactor, cloudCover: cloudCover, rain: rain),
            glowBoost: glowBoost(rain: rain, wetness: wetness, night: nightFactor),
            hazeScale: hazeScale(timeOfDay: timeOfDay, night: nightFactor, rain: rain, cloudCover: cloudCover),
            streetDarken: streetDarken(rain: rain, wetness: wetness),
            cloudSpeedX: speed.x,
            cloudSpeedY: speed.y
        )
    }
}

// MARK: - Small-screen layout rules

enum M17LayoutRules {
    /// Below this visible height the graphics panel cannot show its controls
    /// without scrolling (for example a 375 pt tall split-screen or landscape
    /// phone with safe-area insets).
    static let graphicsPanelMinUnscrolledHeight: Float = 580.0
    static let phoneGraphicsMinUnscrolledHeight: Float = 320.0

    static func graphicsPanelNeedsScroll(availableHeight: Float) -> Bool {
        guard availableHeight.isFinite else { return true }
        return availableHeight < graphicsPanelMinUnscrolledHeight
    }

    static func phoneGraphicsNeedsScroll(availableHeight: Float) -> Bool {
        guard availableHeight.isFinite else { return true }
        return availableHeight < phoneGraphicsMinUnscrolledHeight
    }

    static func clampedHeight(_ height: Float, minimum: Float, maximum: Float) -> Float {
        guard height.isFinite, minimum.isFinite, maximum.isFinite, maximum >= minimum else {
            return max(0.0, minimum)
        }
        return min(max(height, minimum), maximum)
    }
}

// MARK: - Bug-fix invariants

struct M17RespawnCleanup: Equatable {
    var drivenCarIndex: Int?
    var pendingEnterCarIndex: Int?
    var pendingExit: Bool
    var carToggleRequested: Bool
    var hornHeld: Bool
    var handbrakeHeld: Bool
    var enterProgress: Float
    var exitDoorCarIndex: Int?
    var exitDoorTimer: Float

    static let cleared = M17RespawnCleanup(
        drivenCarIndex: nil,
        pendingEnterCarIndex: nil,
        pendingExit: false,
        carToggleRequested: false,
        hornHeld: false,
        handbrakeHeld: false,
        enterProgress: 0.0,
        exitDoorCarIndex: nil,
        exitDoorTimer: 0.0
    )

    var isFullyCleared: Bool {
        drivenCarIndex == nil && pendingEnterCarIndex == nil
            && !pendingExit && !carToggleRequested && !hornHeld && !handbrakeHeld
            && enterProgress == 0.0 && exitDoorCarIndex == nil && exitDoorTimer == 0.0
    }
}

enum M17RespawnRules {
    static func needsCarRelease(drivenCarIndex: Int?) -> Bool {
        drivenCarIndex != nil
    }

    static func canContinueEnteringCar(
        drivenCarIndex: Int?,
        playerDownActive: Bool,
        enterIndex: Int,
        carCount: Int
    ) -> Bool {
        drivenCarIndex == nil && !playerDownActive && enterIndex >= 0 && enterIndex < carCount
    }

    /// Every car/input link is dropped when the lead respawns or resets the
    /// save, so the hospital/safehouse spawn is always on foot.
    static func cleared() -> M17RespawnCleanup {
        .cleared
    }
}

enum M17AudioRules {
    /// Exit plays the door-open cue immediately and the close cue once the
    /// door animation finishes, never both in the same frame.
    static func exitDoorOpenCueCount() -> Int { 1 }
    static func exitCues(elapsed: Float, duration: Float) -> [AudioCue] {
        var cues: [AudioCue] = [.carDoorOpen]
        if elapsed.isFinite, duration.isFinite, duration > 0.0, elapsed >= duration {
            cues.append(.carDoorClose)
        }
        return cues
    }
}

enum M17ResetRules {
    static let confirmationSeconds: Double = 4.0
    static func shouldCancelOnDismiss(confirmingReset: Bool) -> Bool {
        confirmingReset
    }
}
