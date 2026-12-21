import Foundation
import simd

/// Sky choices. `.cycle` runs the M3 six-minute day/night cycle; the other
/// cases keep the static M1/M2 presets.
enum SkyPreset: String, CaseIterable {
    case sunset
    case goldenHour
    case dusk
    case night
    case cycle

    var title: String {
        switch self {
        case .sunset: return "Sunset"
        case .goldenHour: return "Golden"
        case .dusk: return "Dusk"
        case .night: return "Night"
        case .cycle: return "Cycle"
        }
    }

    var state: SkyState {
        switch self {
        case .sunset: return SkyState.sunset
        case .goldenHour: return SkyState.goldenHour
        case .dusk: return SkyState.dusk
        case .night: return SkyState.night
        case .cycle: return SkyState.night
        }
    }

    /// Emissive gate for static presets: neon and lamps off at sunset, mostly on
    /// at dusk, fully on at night. The cycle preset uses the clock instead.
    var staticLightsOnFactor: Float {
        switch self {
        case .sunset: return 0.0
        case .goldenHour: return 0.18
        case .dusk: return 0.65
        case .night: return 1.0
        case .cycle: return 1.0
        }
    }
}

/// Everything that changes with the time of day. Colours are scene-linear HDR
/// values; light colours can exceed 1.0.
struct SkyState: Equatable {
    // Direction TO the sky sun/moon disc, and TO the key directional light.
    var sunDirection: SIMD3<Float>
    var keyDirection: SIMD3<Float>
    var keyColor: SIMD3<Float>
    var rimColor: SIMD3<Float>
    var skyAmbient: SIMD3<Float>
    var groundAmbient: SIMD3<Float>

    // Sky gradient and sun/moon disc.
    var horizonColor: SIMD3<Float>
    var middleColor: SIMD3<Float>
    var zenithColor: SIMD3<Float>
    var sunLowColor: SIMD3<Float>
    var sunHighColor: SIMD3<Float>
    var oceanNearColor: SIMD3<Float>
    var oceanFarColor: SIMD3<Float>
    var hazeColor: SIMD3<Float>

    // Fog and sky details.
    var fogColor: SIMD3<Float>
    var fogDensity: Float
    var fogHeightFalloff: Float
    var sunRadius: Float
    var starIntensity: Float
    var sunIntensity: Float

    // Post and exposure hints.
    var bloomIntensity: Float
    var exposureBias: Float
    var exposureKey: Float

    private static func normalize(_ vector: SIMD3<Float>) -> SIMD3<Float> {
        let length = simd_length(vector)
        return length > 0.0001 ? vector / length : SIMD3<Float>(0.0, 1.0, 0.0)
    }

    static let sunset = SkyState(
        sunDirection: normalize(SIMD3<Float>(-0.42, 0.15, -0.90)),
        keyDirection: normalize(SIMD3<Float>(-0.35, 0.62, 0.70)),
        keyColor: SIMD3<Float>(3.10, 1.85, 1.08),
        rimColor: SIMD3<Float>(3.60, 1.35, 0.55),
        skyAmbient: SIMD3<Float>(0.22, 0.26, 0.42),
        groundAmbient: SIMD3<Float>(0.11, 0.06, 0.075),
        horizonColor: SIMD3<Float>(1.14, 0.32, 0.15),
        middleColor: SIMD3<Float>(0.44, 0.075, 0.36),
        zenithColor: SIMD3<Float>(0.018, 0.028, 0.145),
        sunLowColor: SIMD3<Float>(4.6, 1.20, 0.46),
        sunHighColor: SIMD3<Float>(5.0, 3.10, 1.05),
        oceanNearColor: SIMD3<Float>(0.095, 0.050, 0.155),
        oceanFarColor: SIMD3<Float>(0.010, 0.016, 0.048),
        hazeColor: SIMD3<Float>(1.0, 0.42, 0.20),
        fogColor: SIMD3<Float>(0.62, 0.24, 0.22),
        fogDensity: 0.016,
        fogHeightFalloff: 0.05,
        sunRadius: 0.108,
        starIntensity: 0.0,
        sunIntensity: 1.0,
        bloomIntensity: 0.95,
        exposureBias: 1.0,
        exposureKey: 0.22
    )

    /// M37 golden hour: low warm sun, amber horizon, soft blue-violet zenith.
    static let goldenHour = SkyState(
        sunDirection: normalize(SIMD3<Float>(-0.50, 0.12, -0.85)),
        keyDirection: normalize(SIMD3<Float>(-0.42, 0.50, 0.75)),
        keyColor: SIMD3<Float>(3.45, 2.20, 1.22),
        rimColor: SIMD3<Float>(3.90, 1.65, 0.68),
        skyAmbient: SIMD3<Float>(0.26, 0.28, 0.42),
        groundAmbient: SIMD3<Float>(0.14, 0.085, 0.065),
        horizonColor: SIMD3<Float>(1.32, 0.58, 0.22),
        middleColor: SIMD3<Float>(0.55, 0.22, 0.32),
        zenithColor: SIMD3<Float>(0.030, 0.060, 0.205),
        sunLowColor: SIMD3<Float>(5.6, 2.10, 0.72),
        sunHighColor: SIMD3<Float>(5.4, 3.65, 1.45),
        oceanNearColor: SIMD3<Float>(0.115, 0.070, 0.150),
        oceanFarColor: SIMD3<Float>(0.014, 0.024, 0.060),
        hazeColor: SIMD3<Float>(1.05, 0.62, 0.28),
        fogColor: SIMD3<Float>(0.72, 0.42, 0.28),
        fogDensity: 0.019,
        fogHeightFalloff: 0.052,
        sunRadius: 0.118,
        starIntensity: 0.12,
        sunIntensity: 0.95,
        bloomIntensity: 1.05,
        exposureBias: 0.98,
        exposureKey: 0.20
    )

    static let dusk = SkyState(
        sunDirection: normalize(SIMD3<Float>(-0.25, 0.035, -0.97)),
        keyDirection: normalize(SIMD3<Float>(-0.30, 0.45, 0.84)),
        keyColor: SIMD3<Float>(1.30, 0.78, 1.12),
        rimColor: SIMD3<Float>(2.20, 0.62, 0.95),
        skyAmbient: SIMD3<Float>(0.12, 0.12, 0.28),
        groundAmbient: SIMD3<Float>(0.05, 0.04, 0.09),
        horizonColor: SIMD3<Float>(0.55, 0.16, 0.38),
        middleColor: SIMD3<Float>(0.16, 0.05, 0.32),
        zenithColor: SIMD3<Float>(0.012, 0.014, 0.085),
        sunLowColor: SIMD3<Float>(2.40, 0.45, 0.55),
        sunHighColor: SIMD3<Float>(1.70, 0.75, 1.05),
        oceanNearColor: SIMD3<Float>(0.060, 0.035, 0.115),
        oceanFarColor: SIMD3<Float>(0.008, 0.012, 0.040),
        hazeColor: SIMD3<Float>(0.65, 0.22, 0.42),
        fogColor: SIMD3<Float>(0.24, 0.13, 0.32),
        fogDensity: 0.024,
        fogHeightFalloff: 0.055,
        sunRadius: 0.090,
        starIntensity: 0.45,
        sunIntensity: 0.70,
        bloomIntensity: 1.15,
        exposureBias: 0.95,
        exposureKey: 0.16
    )

    static let night = SkyState(
        sunDirection: normalize(SIMD3<Float>(0.35, 0.42, -0.84)),
        keyDirection: normalize(SIMD3<Float>(0.25, 0.55, 0.80)),
        keyColor: SIMD3<Float>(0.42, 0.55, 1.00),
        rimColor: SIMD3<Float>(0.80, 0.88, 1.40),
        skyAmbient: SIMD3<Float>(0.035, 0.055, 0.12),
        groundAmbient: SIMD3<Float>(0.015, 0.020, 0.045),
        horizonColor: SIMD3<Float>(0.035, 0.060, 0.12),
        middleColor: SIMD3<Float>(0.012, 0.020, 0.07),
        zenithColor: SIMD3<Float>(0.003, 0.006, 0.028),
        sunLowColor: SIMD3<Float>(1.20, 1.35, 1.60),
        sunHighColor: SIMD3<Float>(1.60, 1.75, 2.00),
        oceanNearColor: SIMD3<Float>(0.020, 0.035, 0.075),
        oceanFarColor: SIMD3<Float>(0.003, 0.006, 0.020),
        hazeColor: SIMD3<Float>(0.18, 0.28, 0.50),
        fogColor: SIMD3<Float>(0.04, 0.075, 0.15),
        fogDensity: 0.032,
        fogHeightFalloff: 0.06,
        sunRadius: 0.036,
        starIntensity: 1.0,
        sunIntensity: 0.65,
        bloomIntensity: 1.35,
        exposureBias: 0.90,
        exposureKey: 0.10
    )
}
