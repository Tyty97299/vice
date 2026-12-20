import Foundation
import simd

// M9 realism pass core. Pure Swift so the self-test can exercise weather,
// animation coverage, graphics tiers, texture generation, traffic rules and
// frame budgets on any machine.

// MARK: - Graphics tiers

enum GraphicsTier: String, CaseIterable {
    case low
    case medium
    case high

    var title: String {
        switch self {
        case .low: return "Low"
        case .medium: return "Medium"
        case .high: return "High"
        }
    }

    var summary: String {
        switch self {
        case .low:
            return "Low: no rain, decals or wet reflections. Shorter detail range and smaller crowd."
        case .medium:
            return "Medium: rain, decals, SSR/cubemap reflections, medium crowd and bloom."
        case .high:
            return "High: full weather, decals, fine props, reflections, largest crowd and bloom."
        }
    }
}

extension GraphicsQuality {
    /// M9 drops expensive work in a clean three-step tier while keeping the
    /// existing quality presets and saved settings.
    var tier: GraphicsTier {
        switch self {
        case .low: return .low
        case .medium: return .medium
        case .high, .ultra: return .high
        }
    }

    var supportsRain: Bool { tier != .low }
    var supportsDecals: Bool { tier != .low }
    var supportsWetReflections: Bool { tier != .low }
    var supportsFineProps: Bool { tier != .low }
    var maxRainStreaks: Int {
        switch tier {
        case .low: return 0
        case .medium: return 360
        case .high: return 720
        }
    }
    var maxRenderedPedestrians: Int {
        switch tier {
        case .low: return 26
        case .medium: return 38
        case .high: return 48
        }
    }
    var maxRenderedCars: Int {
        switch tier {
        case .low: return 14
        case .medium: return 22
        case .high: return 32
        }
    }
    var propDetailRange: Float {
        switch tier {
        case .low: return 70.0
        case .medium: return 105.0
        case .high: return 135.0
        }
    }
    var skinnedCharacterRange: Float {
        switch tier {
        case .low: return 70.0
        case .medium: return 105.0
        case .high: return 135.0
        }
    }
    /// Film grain, vignette and motion blur strength for this tier.
    var postStrength: SIMD4<Float> {
        switch tier {
        case .low: return SIMD4<Float>(0.0, 0.0, 0.10, 0.0)
        case .medium: return SIMD4<Float>(0.030, 0.30, 0.20, 1.0)
        case .high: return SIMD4<Float>(0.045, 0.55, 0.26, 1.0)
        }
    }
}

// MARK: - Weather state machine

enum WeatherKind: String, CaseIterable {
    case clear
    case tradeWind
    case rainShower
    case thunderstorm

    var title: String {
        switch self {
        case .clear: return "Clear"
        case .tradeWind: return "Trade Wind"
        case .rainShower: return "Rain Shower"
        case .thunderstorm: return "Thunderstorm"
        }
    }

    var rainTarget: Float {
        switch self {
        case .clear: return 0.0
        case .tradeWind: return 0.0
        case .rainShower: return 0.82
        case .thunderstorm: return 1.0
        }
    }

    var cloudTarget: Float {
        switch self {
        case .clear: return 0.10
        case .tradeWind: return 0.52
        case .rainShower: return 0.86
        case .thunderstorm: return 0.98
        }
    }

    var windTarget: Float {
        switch self {
        case .clear: return 0.22
        case .tradeWind: return 0.56
        case .rainShower: return 0.72
        case .thunderstorm: return 0.95
        }
    }

    var darknessTarget: Float {
        switch self {
        case .clear: return 0.0
        case .tradeWind: return 0.07
        case .rainShower: return 0.22
        case .thunderstorm: return 0.34
        }
    }

    var fogBoostTarget: Float {
        switch self {
        case .clear: return 0.0
        case .tradeWind: return 0.15
        case .rainShower: return 0.55
        case .thunderstorm: return 0.85
        }
    }

    var baseDuration: Float {
        switch self {
        case .clear: return 42.0
        case .tradeWind: return 30.0
        case .rainShower: return 30.0
        case .thunderstorm: return 26.0
        }
    }
}

/// Per-frame weather output. All values are finite and bounded so the shader
/// and gameplay code can use them directly.
struct WeatherSnapshot: Equatable {
    var kind: WeatherKind = .rainShower
    var phaseTime: Float = 0.0
    var phaseDuration: Float = 30.0
    var phaseIndex: Int = 0
    /// 0...1 falling rain strength.
    var rainIntensity: Float = 0.55
    /// 0...1 how soaked roads and roofs are.
    var wetness: Float = 0.35
    /// 0...1 cloud coverage.
    var cloudCover: Float = 0.55
    /// 0...1 wind strength.
    var wind: Float = 0.45
    /// 0...1 lightning brightness, decays fast.
    var lightningFlash: Float = 0.0
    /// Direction of the lightning flash in radians on the sky dome.
    var lightningAzimuth: Float = 1.0
    var darkness: Float = 0.10
    var fogBoost: Float = 0.20
    var lightningSerial: Int = 0

    var isRaining: Bool { rainIntensity > 0.22 }
    var rainIntensityForHigh: Float { min(max(rainIntensity, 0.0), 1.0) }
}

/// Deterministic weather cycle. The machine walks clear sky, trade-wind
/// cloud, rain shower and thunderstorm phases, ramps rain and wetness, and
/// emits distant lightning during storms.
struct WeatherSystem: Equatable {
    private(set) var snapshot = WeatherSnapshot()
    private var rngState: UInt64 = 0x4D39574541544852
    private var phaseOrder: [WeatherKind] = [.rainShower, .tradeWind, .clear, .thunderstorm, .tradeWind, .rainShower, .clear, .thunderstorm]
    private var phaseCursor: Int = 0
    private var lightningTimer: Float = 3.2
    private var wetness: Float = 0.34
    private var rain: Float = 0.62
    private var cloud: Float = 0.55
    private var wind: Float = 0.42
    private var darkness: Float = 0.10
    private var fogBoost: Float = 0.20
    private var flash: Float = 0.0
    private var azimuth: Float = 1.0
    private var serial: Int = 0
    private var elapsed: Float = 0.0
    // M36 UI test hook: hold a fixed weather state for repeatable shots.
    private var forced: Bool = false

    init(seed: UInt64 = 0x4D39574541544852) {
        rngState = seed == 0 ? 0x4D39574541544852 : seed
        startPhase(0)
    }

    private mutating func nextRandom() -> Float {
        rngState &+= 0x9E3779B97F4A7C15
        var z = rngState
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        z = z ^ (z >> 31)
        return Float(z & 0x00FF_FFFF) / Float(0x0100_0000)
    }

    private static func approach(_ value: Float, _ target: Float, rate: Float, dt: Float) -> Float {
        let step = rate * dt
        let delta = target - value
        if abs(delta) <= step { return target }
        return value + (delta > 0.0 ? step : -step)
    }

    /// M36 UI test hook: hold rain, wetness, cloud, darkness and wind fixed.
    mutating func hold(rain: Float, wetness: Float, cloud: Float, darkness: Float, wind: Float = 0.35) {
        forced = true
        self.rain = min(max(rain, 0.0), 1.0)
        self.wetness = min(max(wetness, 0.0), 1.0)
        self.cloud = min(max(cloud, 0.0), 1.0)
        self.darkness = min(max(darkness, 0.0), 1.0)
        self.wind = min(max(wind, 0.0), 1.0)
        self.flash = 0.0
        publish()
    }

    private mutating func startPhase(_ index: Int) {
        phaseCursor = ((index % phaseOrder.count) + phaseOrder.count) % phaseOrder.count
        let kind = phaseOrder[phaseCursor]
        let jitter = 0.86 + nextRandom() * 0.28
        snapshot.kind = kind
        snapshot.phaseDuration = max(8.0, kind.baseDuration * jitter)
        snapshot.phaseTime = 0.0
        snapshot.phaseIndex = phaseCursor
        if kind == .thunderstorm {
            lightningTimer = 1.4 + nextRandom() * 2.2
        }
    }

    mutating func update(deltaTime: Float) -> WeatherSnapshot {
        let raw = deltaTime.isFinite ? deltaTime : 0.0
        let dt = min(max(raw, 0.0), 0.25)
        guard dt > 0.0 else {
            publish()
            return snapshot
        }
        if forced {
            publish()
            return snapshot
        }
        elapsed += dt
        snapshot.phaseTime += dt
        if snapshot.phaseTime >= snapshot.phaseDuration {
            let overflow = snapshot.phaseTime - snapshot.phaseDuration
            startPhase(phaseCursor + 1)
            snapshot.phaseTime = overflow
        }
        let kind = snapshot.kind
        rain = WeatherSystem.approach(rain, kind.rainTarget, rate: rain > kind.rainTarget ? 0.30 : 0.45, dt: dt)
        cloud = WeatherSystem.approach(cloud, kind.cloudTarget, rate: 0.075, dt: dt)
        wind = WeatherSystem.approach(wind, kind.windTarget, rate: 0.12, dt: dt)
        darkness = WeatherSystem.approach(darkness, kind.darknessTarget, rate: 0.09, dt: dt)
        fogBoost = WeatherSystem.approach(fogBoost, kind.fogBoostTarget, rate: 0.16, dt: dt)

        // Wetting follows falling rain; dry spells slowly evaporate puddles.
        if rain > 0.05 {
            wetness += rain * 0.045 * dt
        } else {
            let drying = 0.030 + cloud * 0.045
            wetness -= drying * dt
        }
        wetness = min(max(wetness, 0.0), 1.0)

        // Lightning only in thunderstorms: a short timer, a bright flash and
        // an exponential decay over a few frames.
        if kind == .thunderstorm {
            lightningTimer -= dt
            if lightningTimer <= 0.0 {
                lightningTimer = 2.2 + nextRandom() * 4.2
                flash = 0.75 + nextRandom() * 0.25
                azimuth = nextRandom() * 6.2831853
                serial &+= 1
            }
        } else {
            lightningTimer = max(lightningTimer, 0.8)
        }
        flash *= expf(-dt * 6.5)
        if flash < 0.002 { flash = 0.0 }
        publish()
        return snapshot
    }

    private mutating func publish() {
        snapshot.rainIntensity = min(max(rain, 0.0), 1.0)
        snapshot.wetness = min(max(wetness, 0.0), 1.0)
        snapshot.cloudCover = min(max(cloud, 0.0), 1.0)
        snapshot.wind = min(max(wind, 0.0), 1.0)
        snapshot.lightningFlash = min(max(flash, 0.0), 1.0)
        snapshot.lightningAzimuth = azimuth
        snapshot.darkness = min(max(darkness, 0.0), 1.0)
        snapshot.fogBoost = min(max(fogBoost, 0.0), 1.0)
        snapshot.lightningSerial = serial
    }

    /// Applies the graphics tier: Low drops rain and lightning work.
    func snapshot(for quality: GraphicsQuality) -> WeatherSnapshot {
        var out = snapshot
        switch quality.tier {
        case .low:
            out.rainIntensity = 0.0
            out.lightningFlash = 0.0
            out.wetness = min(out.wetness, 0.12)
        case .medium:
            out.rainIntensity = min(out.rainIntensity, 0.85)
            out.lightningFlash *= 0.6
        case .high:
            break
        }
        return out
    }
}

// MARK: - Character archetypes and animation clips

struct M9Archetype: Equatable {
    let id: Int
    let name: String
    let heightScale: Float
    let shoulderWidth: Float
    let hipWidth: Float
    let torsoDepth: Float
    let armThickness: Float
    let legThickness: Float
    let headScale: Float
    let skin: SIMD3<Float>
    let hair: SIMD3<Float>
    let top: SIMD3<Float>
    let bottom: SIMD3<Float>
    let shoes: SIMD3<Float>
    let accent: SIMD3<Float>
    let hairStyle: Int
    let hasSkirt: Bool
    let cadenceScale: Float
    let strideScale: Float
    let armSwingScale: Float
    let bounceScale: Float
}

enum M9ArchetypeCatalog {
    static let civilianCount = 6
    static let policeIndex = 6
    static let playerStyleBase = 7
    static let playerOutfitCount = 4
    static let styleCount = playerStyleBase + playerOutfitCount

    /// Six civilian archetypes with different builds, heights, clothes, hair
    /// and walking gaits.
    static let civilians: [M9Archetype] = [
        M9Archetype(
            id: 0, name: "Runner", heightScale: 1.02, shoulderWidth: 0.225, hipWidth: 0.175,
            torsoDepth: 0.115, armThickness: 0.047, legThickness: 0.060, headScale: 0.96,
            skin: SIMD3<Float>(0.68, 0.46, 0.33), hair: SIMD3<Float>(0.035, 0.028, 0.025),
            top: SIMD3<Float>(0.08, 0.62, 0.72), bottom: SIMD3<Float>(0.07, 0.085, 0.13),
            shoes: SIMD3<Float>(0.84, 0.84, 0.86), accent: SIMD3<Float>(0.95, 0.95, 0.82),
            hairStyle: 0, hasSkirt: false,
            cadenceScale: 1.12, strideScale: 1.10, armSwingScale: 1.08, bounceScale: 1.05
        ),
        M9Archetype(
            id: 1, name: "Worker", heightScale: 0.96, shoulderWidth: 0.275, hipWidth: 0.205,
            torsoDepth: 0.155, armThickness: 0.064, legThickness: 0.078, headScale: 1.03,
            skin: SIMD3<Float>(0.56, 0.36, 0.24), hair: SIMD3<Float>(0.06, 0.045, 0.035),
            top: SIMD3<Float>(0.86, 0.48, 0.08), bottom: SIMD3<Float>(0.16, 0.18, 0.22),
            shoes: SIMD3<Float>(0.20, 0.15, 0.10), accent: SIMD3<Float>(0.95, 0.86, 0.22),
            hairStyle: 1, hasSkirt: false,
            cadenceScale: 0.92, strideScale: 0.94, armSwingScale: 0.82, bounceScale: 0.88
        ),
        M9Archetype(
            id: 2, name: "Tourist", heightScale: 1.08, shoulderWidth: 0.195, hipWidth: 0.165,
            torsoDepth: 0.105, armThickness: 0.043, legThickness: 0.056, headScale: 0.94,
            skin: SIMD3<Float>(0.80, 0.59, 0.45), hair: SIMD3<Float>(0.55, 0.36, 0.16),
            top: SIMD3<Float>(0.93, 0.86, 0.70), bottom: SIMD3<Float>(0.22, 0.44, 0.50),
            shoes: SIMD3<Float>(0.86, 0.72, 0.54), accent: SIMD3<Float>(0.95, 0.34, 0.30),
            hairStyle: 2, hasSkirt: false,
            cadenceScale: 0.96, strideScale: 1.06, armSwingScale: 1.02, bounceScale: 0.94
        ),
        M9Archetype(
            id: 3, name: "Local", heightScale: 0.90, shoulderWidth: 0.190, hipWidth: 0.190,
            torsoDepth: 0.125, armThickness: 0.048, legThickness: 0.064, headScale: 1.02,
            skin: SIMD3<Float>(0.62, 0.39, 0.26), hair: SIMD3<Float>(0.02, 0.018, 0.018),
            top: SIMD3<Float>(0.72, 0.13, 0.36), bottom: SIMD3<Float>(0.84, 0.78, 0.66),
            shoes: SIMD3<Float>(0.32, 0.22, 0.16), accent: SIMD3<Float>(0.98, 0.78, 0.28),
            hairStyle: 3, hasSkirt: true,
            cadenceScale: 1.06, strideScale: 0.88, armSwingScale: 0.94, bounceScale: 1.10
        ),
        M9Archetype(
            id: 4, name: "Athlete", heightScale: 1.04, shoulderWidth: 0.255, hipWidth: 0.185,
            torsoDepth: 0.132, armThickness: 0.056, legThickness: 0.070, headScale: 0.97,
            skin: SIMD3<Float>(0.42, 0.26, 0.17), hair: SIMD3<Float>(0.03, 0.03, 0.04),
            top: SIMD3<Float>(0.10, 0.20, 0.44), bottom: SIMD3<Float>(0.12, 0.13, 0.16),
            shoes: SIMD3<Float>(0.90, 0.24, 0.20), accent: SIMD3<Float>(0.30, 0.86, 0.96),
            hairStyle: 4, hasSkirt: false,
            cadenceScale: 1.08, strideScale: 1.08, armSwingScale: 1.12, bounceScale: 1.08
        ),
        M9Archetype(
            id: 5, name: "Elder", heightScale: 0.93, shoulderWidth: 0.215, hipWidth: 0.180,
            torsoDepth: 0.128, armThickness: 0.045, legThickness: 0.060, headScale: 1.0,
            skin: SIMD3<Float>(0.72, 0.51, 0.38), hair: SIMD3<Float>(0.62, 0.62, 0.64),
            top: SIMD3<Float>(0.42, 0.30, 0.48), bottom: SIMD3<Float>(0.32, 0.30, 0.27),
            shoes: SIMD3<Float>(0.18, 0.16, 0.15), accent: SIMD3<Float>(0.86, 0.82, 0.72),
            hairStyle: 5, hasSkirt: false,
            cadenceScale: 0.76, strideScale: 0.80, armSwingScale: 0.72, bounceScale: 0.70
        )
    ]

    static let police = M9Archetype(
        id: 6, name: "Police", heightScale: 1.02, shoulderWidth: 0.250, hipWidth: 0.185,
        torsoDepth: 0.135, armThickness: 0.058, legThickness: 0.072, headScale: 0.98,
        skin: SIMD3<Float>(0.58, 0.38, 0.27), hair: SIMD3<Float>(0.04, 0.035, 0.03),
        top: SIMD3<Float>(0.09, 0.14, 0.28), bottom: SIMD3<Float>(0.07, 0.10, 0.20),
        shoes: SIMD3<Float>(0.04, 0.04, 0.05), accent: SIMD3<Float>(0.86, 0.78, 0.34),
        hairStyle: 6, hasSkirt: false,
        cadenceScale: 1.02, strideScale: 1.0, armSwingScale: 1.04, bounceScale: 0.96
    )

    /// Player outfit skins: default plus three buyable outfit colours.
    static let playerStyles: [M9Archetype] = [
        M9Archetype(
            id: 7, name: "Lead", heightScale: 1.0, shoulderWidth: 0.238, hipWidth: 0.180,
            torsoDepth: 0.125, armThickness: 0.052, legThickness: 0.066, headScale: 1.0,
            skin: SIMD3<Float>(0.64, 0.42, 0.30), hair: SIMD3<Float>(0.03, 0.025, 0.022),
            top: SIMD3<Float>(0.08, 0.17, 0.24), bottom: SIMD3<Float>(0.12, 0.14, 0.18),
            shoes: SIMD3<Float>(0.90, 0.90, 0.92), accent: SIMD3<Float>(0.18, 0.86, 0.95),
            hairStyle: 0, hasSkirt: false,
            cadenceScale: 1.0, strideScale: 1.0, armSwingScale: 1.0, bounceScale: 1.0
        ),
        M9Archetype(
            id: 8, name: "Neon Jacket", heightScale: 1.0, shoulderWidth: 0.240, hipWidth: 0.182,
            torsoDepth: 0.128, armThickness: 0.054, legThickness: 0.067, headScale: 1.0,
            skin: SIMD3<Float>(0.64, 0.42, 0.30), hair: SIMD3<Float>(0.03, 0.025, 0.022),
            top: SIMD3<Float>(0.92, 0.16, 0.52), bottom: SIMD3<Float>(0.08, 0.09, 0.14),
            shoes: SIMD3<Float>(0.93, 0.93, 0.95), accent: SIMD3<Float>(1.0, 0.82, 0.28),
            hairStyle: 0, hasSkirt: false,
            cadenceScale: 1.0, strideScale: 1.0, armSwingScale: 1.0, bounceScale: 1.0
        ),
        M9Archetype(
            id: 9, name: "Harbor Coat", heightScale: 1.0, shoulderWidth: 0.245, hipWidth: 0.180,
            torsoDepth: 0.132, armThickness: 0.055, legThickness: 0.066, headScale: 1.0,
            skin: SIMD3<Float>(0.64, 0.42, 0.30), hair: SIMD3<Float>(0.03, 0.025, 0.022),
            top: SIMD3<Float>(0.82, 0.74, 0.58), bottom: SIMD3<Float>(0.16, 0.20, 0.26),
            shoes: SIMD3<Float>(0.24, 0.17, 0.11), accent: SIMD3<Float>(0.20, 0.62, 0.72),
            hairStyle: 0, hasSkirt: false,
            cadenceScale: 1.0, strideScale: 1.0, armSwingScale: 1.0, bounceScale: 1.0
        ),
        M9Archetype(
            id: 10, name: "Marisol Suit", heightScale: 1.02, shoulderWidth: 0.240, hipWidth: 0.178,
            torsoDepth: 0.125, armThickness: 0.050, legThickness: 0.063, headScale: 1.0,
            skin: SIMD3<Float>(0.64, 0.42, 0.30), hair: SIMD3<Float>(0.03, 0.025, 0.022),
            top: SIMD3<Float>(0.93, 0.93, 0.94), bottom: SIMD3<Float>(0.10, 0.10, 0.12),
            shoes: SIMD3<Float>(0.05, 0.05, 0.06), accent: SIMD3<Float>(0.80, 0.12, 0.28),
            hairStyle: 0, hasSkirt: false,
            cadenceScale: 1.0, strideScale: 1.0, armSwingScale: 1.0, bounceScale: 1.0
        )
    ]

    static func archetype(forSkinStyle style: Int) -> M9Archetype {
        let s = ((style % styleCount) + styleCount) % styleCount
        if s < civilianCount { return civilians[s] }
        if s == policeIndex { return police }
        let outfit = min(max(s - playerStyleBase, 0), playerStyles.count - 1)
        return playerStyles[outfit]
    }

    static func pedestrianArchetype(id: Int) -> Int {
        let n = ((id % civilianCount) + civilianCount) % civilianCount
        return n
    }
}

enum M9Joint: Int, CaseIterable {
    case hips = 0
    case torso
    case neck
    case head
    case upperArmL
    case lowerArmL
    case handL
    case upperArmR
    case lowerArmR
    case handR
    case upperLegL
    case lowerLegL
    case footL
    case upperLegR
    case lowerLegR
    case footR
}

struct M9JointLimit: Equatable {
    let pitchMin: Float
    let pitchMax: Float
    let rollMin: Float
    let rollMax: Float
    let yawMin: Float
    let yawMax: Float
}

enum M9JointLimits {
    static func limit(for joint: M9Joint) -> M9JointLimit {
        switch joint {
        case .hips: return M9JointLimit(pitchMin: -0.25, pitchMax: 0.55, rollMin: -0.30, rollMax: 0.30, yawMin: -0.35, yawMax: 0.35)
        case .torso: return M9JointLimit(pitchMin: -0.15, pitchMax: 0.70, rollMin: -0.45, rollMax: 0.45, yawMin: -0.45, yawMax: 0.45)
        case .neck: return M9JointLimit(pitchMin: -0.45, pitchMax: 0.40, rollMin: -0.30, rollMax: 0.30, yawMin: -0.55, yawMax: 0.55)
        case .head: return M9JointLimit(pitchMin: -0.50, pitchMax: 0.45, rollMin: -0.32, rollMax: 0.32, yawMin: -0.65, yawMax: 0.65)
        case .upperArmL, .upperArmR: return M9JointLimit(pitchMin: -2.20, pitchMax: 1.45, rollMin: -1.35, rollMax: 1.35, yawMin: -1.10, yawMax: 1.10)
        case .lowerArmL, .lowerArmR: return M9JointLimit(pitchMin: -0.15, pitchMax: 2.35, rollMin: -0.35, rollMax: 0.35, yawMin: -0.75, yawMax: 0.75)
        case .handL, .handR: return M9JointLimit(pitchMin: -0.55, pitchMax: 0.65, rollMin: -0.45, rollMax: 0.45, yawMin: -0.45, yawMax: 0.45)
        case .upperLegL, .upperLegR: return M9JointLimit(pitchMin: -0.60, pitchMax: 2.05, rollMin: -0.42, rollMax: 0.42, yawMin: -0.35, yawMax: 0.35)
        case .lowerLegL, .lowerLegR: return M9JointLimit(pitchMin: 0.0, pitchMax: 2.25, rollMin: -0.25, rollMax: 0.25, yawMin: -0.20, yawMax: 0.20)
        case .footL, .footR: return M9JointLimit(pitchMin: -0.70, pitchMax: 0.75, rollMin: -0.30, rollMax: 0.30, yawMin: -0.35, yawMax: 0.35)
        }
    }

    static func clamp(_ value: Float, _ low: Float, _ high: Float) -> Float {
        guard value.isFinite else { return 0.0 }
        return min(max(value, low), high)
    }

    static func clampPitch(_ value: Float, joint: M9Joint) -> Float {
        let l = limit(for: joint)
        return clamp(value, l.pitchMin, l.pitchMax)
    }

    static func clampRoll(_ value: Float, joint: M9Joint) -> Float {
        let l = limit(for: joint)
        return clamp(value, l.rollMin, l.rollMax)
    }

    static func clampYaw(_ value: Float, joint: M9Joint) -> Float {
        let l = limit(for: joint)
        return clamp(value, l.yawMin, l.yawMax)
    }
}

enum M9AnimationClip: String, CaseIterable {
    case idle
    case walk
    case jog
    case sprint
    case turn
    case jump
    case land
    case fall
    case getUp
    case enterCar
    case exitCar
    case phoneStop
    case sit
    case lookAt
}

struct M9AnimationClipInfo: Equatable {
    let clip: M9AnimationClip
    let duration: Float
    let loops: Bool
    let joints: [M9Joint]
}

enum M9AnimationCoverage {
    static let clips: [M9AnimationClipInfo] = [
        M9AnimationClipInfo(clip: .idle, duration: 4.2, loops: true, joints: [.hips, .torso, .neck, .head, .upperArmL, .upperArmR]),
        M9AnimationClipInfo(clip: .walk, duration: 1.08, loops: true, joints: [.hips, .torso, .upperLegL, .lowerLegL, .footL, .upperLegR, .lowerLegR, .footR, .upperArmL, .lowerArmL, .upperArmR, .lowerArmR]),
        M9AnimationClipInfo(clip: .jog, duration: 0.78, loops: true, joints: [.hips, .torso, .upperLegL, .lowerLegL, .footL, .upperLegR, .lowerLegR, .footR, .upperArmL, .lowerArmL, .upperArmR, .lowerArmR]),
        M9AnimationClipInfo(clip: .sprint, duration: 0.62, loops: true, joints: [.hips, .torso, .head, .upperLegL, .lowerLegL, .footL, .upperLegR, .lowerLegR, .footR, .upperArmL, .lowerArmL, .upperArmR, .lowerArmR]),
        M9AnimationClipInfo(clip: .turn, duration: 0.55, loops: false, joints: [.hips, .torso, .head, .upperLegL, .upperLegR]),
        M9AnimationClipInfo(clip: .jump, duration: 0.50, loops: false, joints: [.hips, .torso, .upperLegL, .lowerLegL, .upperLegR, .lowerLegR, .upperArmL, .upperArmR]),
        M9AnimationClipInfo(clip: .land, duration: 0.30, loops: false, joints: [.hips, .torso, .upperLegL, .lowerLegL, .upperLegR, .lowerLegR, .upperArmL, .upperArmR]),
        M9AnimationClipInfo(clip: .fall, duration: 0.55, loops: false, joints: [.hips, .torso, .head, .upperArmL, .upperArmR, .upperLegL, .lowerLegL, .upperLegR, .lowerLegR]),
        M9AnimationClipInfo(clip: .getUp, duration: 0.72, loops: false, joints: [.hips, .torso, .head, .upperArmL, .upperArmR, .upperLegL, .lowerLegL, .upperLegR, .lowerLegR]),
        M9AnimationClipInfo(clip: .enterCar, duration: 0.55, loops: false, joints: [.hips, .torso, .upperArmL, .upperArmR, .upperLegL, .lowerLegL, .upperLegR, .lowerLegR]),
        M9AnimationClipInfo(clip: .exitCar, duration: 0.55, loops: false, joints: [.hips, .torso, .upperArmL, .upperArmR, .upperLegL, .lowerLegL, .upperLegR, .lowerLegR]),
        M9AnimationClipInfo(clip: .phoneStop, duration: 2.4, loops: true, joints: [.head, .upperArmR, .lowerArmR, .handR, .hips]),
        M9AnimationClipInfo(clip: .sit, duration: 5.0, loops: true, joints: [.hips, .upperLegL, .lowerLegL, .upperLegR, .lowerLegR, .torso, .upperArmL, .upperArmR]),
        M9AnimationClipInfo(clip: .lookAt, duration: 1.2, loops: true, joints: [.neck, .head])
    ]

    static func info(for clip: M9AnimationClip) -> M9AnimationClipInfo? {
        clips.first { $0.clip == clip }
    }
}

// MARK: - Foot placement and IK

enum M9FootPlacement {
    /// Stride length from speed and cadence. Used to check that animation
    /// playback speed matches ground speed and feet do not slide.
    static func strideLength(speedMps: Float, cadenceHz: Float) -> Float {
        let s = speedMps.isFinite ? max(speedMps, 0.0) : 0.0
        let c = cadenceHz.isFinite ? max(cadenceHz, 0.1) : 1.0
        return s / c
    }

    /// Animation cadence that keeps feet planted: step frequency scales with
    /// speed instead of running at a fixed clock.
    static func cadence(speedMps: Float, gaitScale: Float = 1.0) -> Float {
        let s = speedMps.isFinite ? max(speedMps, 0.0) : 0.0
        let g = gaitScale.isFinite ? min(max(gaitScale, 0.5), 1.6) : 1.0
        return min(max((1.25 + s * 1.18) * g, 0.8), 5.4)
    }

    /// Analytic two-bone IK in a vertical plane. Returns knee offset and the
    /// reachable ankle height for a requested foot target.
    static func solveLeg(hipHeight: Float, footForward: Float, footHeight: Float, upper: Float = 0.45, lower: Float = 0.45) -> (kneeAngle: Float, thighAngle: Float, ankleHeight: Float) {
        let h = hipHeight.isFinite ? max(hipHeight, 0.3) : 1.0
        let f = footForward.isFinite ? footForward : 0.0
        let targetY = footHeight.isFinite ? footHeight : 0.0
        let l1 = max(upper, 0.05)
        let l2 = max(lower, 0.05)
        let dy = targetY - h
        let d = min(max(sqrtf(f * f + dy * dy), 0.08), l1 + l2 - 0.002)
        let cosKnee = min(max((l1 * l1 + l2 * l2 - d * d) / (2.0 * l1 * l2), -1.0), 1.0)
        let knee = Float.pi - acosf(cosKnee)
        let baseAngle = atan2f(f, max(h - targetY, 0.001))
        let cosThigh = min(max((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0), 1.0)
        let thigh = baseAngle + acosf(cosThigh)
        let clampedKnee = min(max(knee, 0.0), 2.25)
        let clampedThigh = min(max(thigh, -0.6), 2.05)
        // Knee sits below the hip; the shin folds back by the knee bend, so
        // its absolute angle from straight down is thigh - knee.
        let reachableAnkle = h - l1 * cosf(clampedThigh) - l2 * cosf(clampedThigh - clampedKnee)
        return (clampedKnee, clampedThigh, reachableAnkle)
    }
}

// MARK: - Traffic realism rules

enum M9TurnSignal: Int, Equatable {
    case none = 0
    case left = 1
    case right = 2
}

enum M9TrafficRules {
    static func turnSignal(yawError: Float, steering: Float, speed: Float) -> M9TurnSignal {
        let y = yawError.isFinite ? yawError : 0.0
        let s = steering.isFinite ? steering : 0.0
        let v = speed.isFinite ? speed : 0.0
        let turn = abs(y) > 0.16 ? y : s
        guard v > 0.4, abs(turn) > 0.14 else { return .none }
        // Positive yaw error means the target is to the right; steering is
        // negative for a right turn.
        return turn > 0.0 ? .right : .left
    }

    /// Desired speed from the gap to the car in front: keeps a two-car gap,
    /// slows smoothly and stops before contact.
    static func followSpeed(gap: Float, currentSpeed: Float, stopGap: Float = 2.2) -> Float {
        let g = gap.isFinite ? gap : 0.0
        let v = currentSpeed.isFinite ? max(currentSpeed, 0.0) : 0.0
        if g <= stopGap { return 0.0 }
        let desired = min(CarWorld.trafficSpeed, (g - stopGap) * 0.5)
        return min(desired, max(v + 1.5, 0.0))
    }

    /// Corner speed limit: slow down for a turn and for a short distance to
    /// the junction.
    static func cornerSpeed(distanceToCorner: Float, turnAmount: Float, baseSpeed: Float = CarWorld.trafficSpeed) -> Float {
        let d = distanceToCorner.isFinite ? max(distanceToCorner, 0.0) : 0.0
        let t = turnAmount.isFinite ? min(max(abs(turnAmount), 0.0), 1.0) : 0.0
        let cornerLimit = baseSpeed * (1.0 - 0.58 * t)
        if d < 16.0 {
            let blend = d / 16.0
            return min(baseSpeed, cornerLimit + (baseSpeed - cornerLimit) * blend)
        }
        return min(baseSpeed, cornerLimit)
    }

    /// Queue rule at a red light or a blocked junction.
    static func shouldQueue(red: Bool, stopGap: Float, speed: Float) -> Bool {
        red && stopGap.isFinite && stopGap > -0.5 && speed.isFinite
    }
}

// MARK: - Generated detail texture

enum M9DetailTexture {
    static let defaultSize = 128

    /// Tileable RGBA detail map generated at load time: RG = normal XY,
    /// B = roughness variation, A = dirt/grime. All samples come from periodic
    /// sums so the map wraps without seams.
    static func generateRGBA(size: Int = defaultSize) -> [UInt8] {
        let n = min(max(size, 8), 512)
        var pixels = [UInt8](repeating: 0, count: n * n * 4)
        let twoPi = 2.0 * Float.pi
        func periodic(x: Float, y: Float) -> (nx: Float, ny: Float, rough: Float, dirt: Float) {
            let u = x / Float(n)
            let v = y / Float(n)
            let a1 = sinf(twoPi * (u * 3.0 + v * 2.0) + 0.4)
            let a2 = sinf(twoPi * (u * 7.0 - v * 5.0) + 1.7)
            let a3 = sinf(twoPi * (u * 13.0 + v * 11.0) + 2.3)
            let b1 = cosf(twoPi * (u * 5.0 + v * 4.0) + 0.9)
            let b2 = cosf(twoPi * (u * 11.0 - v * 9.0) + 2.8)
            let nx = (a1 * 0.55 + a2 * 0.30 + a3 * 0.15) * 0.5
            let ny = (b1 * 0.60 + b2 * 0.40) * 0.5
            let rough = 0.5 + 0.25 * sinf(twoPi * (u * 4.0 - v * 6.0)) + 0.14 * sinf(twoPi * (u * 9.0 + v * 8.0) + 1.1)
            let dirt = 0.5 + 0.5 * (0.55 * sinf(twoPi * (u * 2.0 + v * 3.0) + 2.0) + 0.45 * cosf(twoPi * (u * 6.0 - v * 5.0)))
            return (nx, ny, min(max(rough, 0.0), 1.0), min(max(dirt, 0.0), 1.0))
        }
        for y in 0..<n {
            for x in 0..<n {
                let p = periodic(x: Float(x), y: Float(y))
                let index = (y * n + x) * 4
                pixels[index] = UInt8(min(max(p.nx * 0.5 + 0.5, 0.0), 1.0) * 255.0)
                pixels[index + 1] = UInt8(min(max(p.ny * 0.5 + 0.5, 0.0), 1.0) * 255.0)
                pixels[index + 2] = UInt8(p.rough * 255.0)
                pixels[index + 3] = UInt8(p.dirt * 255.0)
            }
        }
        return pixels
    }
}

// MARK: - Prototype, LOD and frame budgets

enum M9PrototypeBudget {
    /// Existing M1-M8 city prototypes end at index 203.
    static let cityBaseCount = 204
    static let decalCount = 5
    static let propCount = 8
    static let cityTotalCount = cityBaseCount + decalCount + propCount

    static let skinnedStyleCount = M9ArchetypeCatalog.styleCount
    static let skinnedJointsPerInstance = 16
    static let maxSkinnedVerticesPerStyle = 6144
    // M26: the shared continuous body (face structure, layered hair, hands
    // with fingers, detailed shoes and clothing seams) needs about 23k indices
    // at most per style; 24k keeps the cap small.
    static let maxSkinnedIndicesPerStyle = 24576
    static let maxSkinnedInstances = 160
    static let maxSprayInstances = 96
    static let maxRainStreaksHigh = 720
    static let maxDecalInstancesPerFrame = 128
    static let maxFinePropInstancesPerFrame = 160

    static func lodBudget(for quality: GraphicsQuality) -> M9LodBudget {
        M9LodBudget(
            tier: quality.tier,
            rain: quality.supportsRain,
            decals: quality.supportsDecals,
            reflections: quality.supportsWetReflections,
            fineProps: quality.supportsFineProps,
            maxPeds: quality.maxRenderedPedestrians,
            maxCars: quality.maxRenderedCars,
            maxRainStreaks: quality.maxRainStreaks,
            detailRange: quality.propDetailRange,
            skinnedRange: quality.skinnedCharacterRange
        )
    }
}

struct M9LodBudget: Equatable {
    let tier: GraphicsTier
    let rain: Bool
    let decals: Bool
    let reflections: Bool
    let fineProps: Bool
    let maxPeds: Int
    let maxCars: Int
    let maxRainStreaks: Int
    let detailRange: Float
    let skinnedRange: Float
}

/// Bounded per-frame scratch counters used by the renderer and tests. No
/// arrays grow in steady state: counters stop at their caps.
struct M9FrameBudget: Equatable {
    var rainStreaksDrawn: Int = 0
    var decalsDrawn: Int = 0
    var finePropsDrawn: Int = 0
    var skinnedCharactersDrawn: Int = 0
    var sprayDrawn: Int = 0
    var maxCascades: Int = 3
    var frames: UInt64 = 0

    mutating func resetFrame() {
        rainStreaksDrawn = 0
        decalsDrawn = 0
        finePropsDrawn = 0
        skinnedCharactersDrawn = 0
        sprayDrawn = 0
        frames &+= 1
    }

    mutating func addRain(_ count: Int, cap: Int = M9PrototypeBudget.maxRainStreaksHigh) { rainStreaksDrawn = min(max(rainStreaksDrawn, 0) + max(count, 0), max(cap, 0)) }
    mutating func addDecals(_ count: Int, cap: Int = M9PrototypeBudget.maxDecalInstancesPerFrame) { decalsDrawn = min(max(decalsDrawn, 0) + max(count, 0), cap) }
    mutating func addFineProps(_ count: Int, cap: Int = M9PrototypeBudget.maxFinePropInstancesPerFrame) { finePropsDrawn = min(max(finePropsDrawn, 0) + max(count, 0), cap) }
    mutating func addSkinned(_ count: Int, cap: Int = M9PrototypeBudget.maxSkinnedInstances) { skinnedCharactersDrawn = min(max(skinnedCharactersDrawn, 0) + max(count, 0), cap) }
    mutating func addSpray(_ count: Int, cap: Int = M9PrototypeBudget.maxSprayInstances) { sprayDrawn = min(max(sprayDrawn, 0) + max(count, 0), cap) }
}
