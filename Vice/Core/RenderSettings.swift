import Foundation

/// Quality tiers for the renderer. Each tier changes work that is visible on
/// screen and can be switched live from the graphics screen.
enum GraphicsQuality: String, CaseIterable {
    case low
    case medium
    case high
    case ultra

    var title: String {
        switch self {
        case .low: return "Low"
        case .medium: return "Medium"
        case .high: return "High"
        case .ultra: return "Ultra"
        }
    }

    /// Shadow cascades rendered each frame. Low keeps two; the others use three.
    var shadowCascadeCount: Int {
        switch self {
        case .low: return 2
        case .medium, .high, .ultra: return 3
        }
    }

    /// Shadow map sizes in pixels. Always three entries; the renderer uses the
    /// first `shadowCascadeCount` entries.
    var shadowResolutions: [Int] {
        switch self {
        case .low: return [1024, 1024, 1024]
        case .medium: return [1024, 1024, 1024]
        case .high: return [2048, 1536, 1024]
        case .ultra: return [2048, 2048, 1536]
        }
    }

    /// Furthest distance covered by the shadow cascades, in metres.
    var shadowDistance: Float {
        switch self {
        case .low: return 40.0
        case .medium: return 50.0
        case .high: return 60.0
        case .ultra: return 68.0
        }
    }

    /// Hemisphere samples per SSAO pixel.
    var ssaoSamples: Int {
        switch self {
        case .low: return 8
        case .medium: return 12
        case .high: return 16
        case .ultra: return 24
        }
    }

    /// Number of downsampled levels in the bloom chain.
    var bloomMipCount: Int {
        switch self {
        case .low: return 4
        case .medium: return 5
        case .high: return 6
        case .ultra: return 7
        }
    }

    /// M37: Medium and above run the FXAA pass; Low stays single-pass.
    var usesFXAA: Bool { self != .low }

    /// Internal scene resolution relative to the drawable size.
    var renderScale: Float {
        switch self {
        case .low: return 0.75
        case .medium: return 0.85
        case .high: return 1.0
        case .ultra: return 1.0
        }
    }

    /// Whether this tier uses the extended dynamic range output path when the
    /// display reports EDR headroom. Low always uses the SDR ACES fallback.
    var allowsEDR: Bool {
        switch self {
        case .low: return false
        case .medium, .high, .ultra: return true
        }
    }

    /// Reflection backend this tier picks when hardware ray tracing exists.
    var reflectionSummary: String {
        switch self {
        case .low: return "cubemap reflections"
        case .medium: return "screen-space reflections"
        case .high, .ultra: return "ray-traced reflections with SSR fallback"
        }
    }

    /// One-line description shown in the graphics screen.
    var summary: String {
        let sizes = shadowResolutions.prefix(shadowCascadeCount).map { String($0) }.joined(separator: "/")
        let output = allowsEDR ? "EDR when supported" : "SDR output"
        let scale = Int((renderScale * 100.0).rounded())
        return "\(shadowCascadeCount) shadow cascades (\(sizes) px), \(ssaoSamples) SSAO samples, \(bloomMipCount) bloom mips, \(scale)% render scale, \(output), \(reflectionSummary). Shadow range \(Int(shadowDistance)) m."
    }
}

/// Debug views shown by the final pass.
enum DebugView: Int, CaseIterable {
    case off = 0
    case shadows = 1
    case ambientOcclusion = 2
    case bloom = 3
    case reflections = 4

    var title: String {
        switch self {
        case .off: return "Off"
        case .shadows: return "Shadows"
        case .ambientOcclusion: return "SSAO"
        case .bloom: return "Bloom"
        case .reflections: return "Reflections"
        }
    }
}

/// All live-tunable renderer values. Saved in UserDefaults by
/// `GraphicsSettingsStore`.
struct RenderSettings: Equatable {
    var quality: GraphicsQuality = .high
    var sky: SkyPreset = .cycle
    var debugView: DebugView = .off
    var ssaoRadius: Float = 0.55
    var ssaoIntensity: Float = 1.25
    var bloomThreshold: Float = 1.05
    /// M9: subtle film grain post pass, switchable in Graphics settings.
    var filmGrainEnabled: Bool = true
    /// M10: compact on-screen performance numbers behind a Graphics toggle.
    var showPerformanceOverlay: Bool = false
    /// M19: opt-in raw debug text (SDR, REFL, timings, chunks). Off by default.
    var showDebugInfo: Bool = false
    /// M10: slow adaptive quality stepping (can be turned off for testing).
    var adaptiveQualityEnabled: Bool = true
    /// M16: switchable post effects. Low and Medium scale them down further.
    var motionBlurEnabled: Bool = true
    var bloomEnabled: Bool = true
    var cameraShakeEnabled: Bool = true

    static let ssaoRadiusRange: ClosedRange<Float> = 0.20...1.50
    static let ssaoIntensityRange: ClosedRange<Float> = 0.40...2.20
    static let bloomThresholdRange: ClosedRange<Float> = 0.50...2.50

    /// Returns a copy with every tunable value inside its supported range.
    func clamped() -> RenderSettings {
        var copy = self
        copy.ssaoRadius = RenderSettings.clamp(ssaoRadius, to: RenderSettings.ssaoRadiusRange, fallback: 0.55)
        copy.ssaoIntensity = RenderSettings.clamp(ssaoIntensity, to: RenderSettings.ssaoIntensityRange, fallback: 1.25)
        copy.bloomThreshold = RenderSettings.clamp(bloomThreshold, to: RenderSettings.bloomThresholdRange, fallback: 1.05)
        return copy
    }

    private static func clamp(_ value: Float, to range: ClosedRange<Float>, fallback: Float) -> Float {
        guard value.isFinite else { return fallback }
        return min(max(value, range.lowerBound), range.upperBound)
    }
}

/// Loads and saves `RenderSettings` in UserDefaults so choices survive relaunch.
final class GraphicsSettingsStore {
    private let defaults: UserDefaults

    private enum Key {
        static let quality = "vice.graphics.quality"
        static let sky = "vice.graphics.sky"
        static let debugView = "vice.graphics.debugView"
        static let ssaoRadius = "vice.graphics.ssaoRadius"
        static let ssaoIntensity = "vice.graphics.ssaoIntensity"
        static let bloomThreshold = "vice.graphics.bloomThreshold"
        static let filmGrain = "vice.graphics.filmGrain"
        static let performanceOverlay = "vice.graphics.performanceOverlay"
        static let debugInfo = "vice.graphics.debugInfo"
        static let adaptiveQuality = "vice.graphics.adaptiveQuality"
        static let motionBlur = "vice.graphics.motionBlur"
        static let bloom = "vice.graphics.bloom"
        static let cameraShake = "vice.graphics.cameraShake"
        static let version = "vice.graphics.settingsVersion"
    }

    private static let currentVersion = "5"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load() -> RenderSettings {
        var settings = RenderSettings()

        if let raw = defaults.string(forKey: Key.quality),
           let quality = GraphicsQuality(rawValue: raw) {
            settings.quality = quality
        }
        // M3 migration: an M2-saved static sky does not disable the cycle;
        // only choices saved by the current settings version restore the sky.
        let isCurrentVersion = defaults.string(forKey: Key.version) == GraphicsSettingsStore.currentVersion
        if isCurrentVersion,
           let raw = defaults.string(forKey: Key.sky),
           let sky = SkyPreset(rawValue: raw) {
            settings.sky = sky
        }
        if let number = defaults.object(forKey: Key.debugView) as? NSNumber,
           let debugView = DebugView(rawValue: number.intValue) {
            settings.debugView = debugView
        }

        settings.ssaoRadius = float(forKey: Key.ssaoRadius, fallback: settings.ssaoRadius)
        settings.ssaoIntensity = float(forKey: Key.ssaoIntensity, fallback: settings.ssaoIntensity)
        settings.bloomThreshold = float(forKey: Key.bloomThreshold, fallback: settings.bloomThreshold)
        if let number = defaults.object(forKey: Key.filmGrain) as? NSNumber {
            settings.filmGrainEnabled = number.boolValue
        }
        if let number = defaults.object(forKey: Key.performanceOverlay) as? NSNumber {
            settings.showPerformanceOverlay = number.boolValue
        }
        if let number = defaults.object(forKey: Key.debugInfo) as? NSNumber {
            settings.showDebugInfo = number.boolValue
        }
        if let number = defaults.object(forKey: Key.adaptiveQuality) as? NSNumber {
            settings.adaptiveQualityEnabled = number.boolValue
        }
        if let number = defaults.object(forKey: Key.motionBlur) as? NSNumber {
            settings.motionBlurEnabled = number.boolValue
        }
        if let number = defaults.object(forKey: Key.bloom) as? NSNumber {
            settings.bloomEnabled = number.boolValue
        }
        if let number = defaults.object(forKey: Key.cameraShake) as? NSNumber {
            settings.cameraShakeEnabled = number.boolValue
        }
        return settings.clamped()
    }

    func save(_ settings: RenderSettings) {
        let safe = settings.clamped()
        defaults.set(safe.quality.rawValue, forKey: Key.quality)
        defaults.set(safe.sky.rawValue, forKey: Key.sky)
        defaults.set(safe.debugView.rawValue, forKey: Key.debugView)
        defaults.set(safe.ssaoRadius, forKey: Key.ssaoRadius)
        defaults.set(safe.ssaoIntensity, forKey: Key.ssaoIntensity)
        defaults.set(safe.bloomThreshold, forKey: Key.bloomThreshold)
        defaults.set(safe.filmGrainEnabled, forKey: Key.filmGrain)
        defaults.set(safe.showPerformanceOverlay, forKey: Key.performanceOverlay)
        defaults.set(safe.showDebugInfo, forKey: Key.debugInfo)
        defaults.set(safe.adaptiveQualityEnabled, forKey: Key.adaptiveQuality)
        defaults.set(safe.motionBlurEnabled, forKey: Key.motionBlur)
        defaults.set(safe.bloomEnabled, forKey: Key.bloom)
        defaults.set(safe.cameraShakeEnabled, forKey: Key.cameraShake)
        defaults.set(GraphicsSettingsStore.currentVersion, forKey: Key.version)
    }

    private func float(forKey key: String, fallback: Float) -> Float {
        guard let number = defaults.object(forKey: key) as? NSNumber else {
            return fallback
        }
        return Float(number.doubleValue)
    }
}
