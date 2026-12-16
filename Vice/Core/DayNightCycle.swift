import Foundation
import simd

/// Six-minute day/night cycle. Time 0 is midnight, 0.25 sunrise, 0.5 noon and
/// 0.75 sunset. The cycle starts just after sunset (0.80, 19:12) so neon is lit at launch.
/// Interpolates the M1/M2 sky presets and exposes a night factor used by the
/// shader to switch city lights and neon on at night and off in daylight.
enum DayNightCycle {
    static let cycleDuration: Float = 360.0
    static let startOffset: Float = 0.80
    static let twoPi: Float = 6.283185307179586

    private static let daySky = SkyState(
        sunDirection: simd_normalize(SIMD3<Float>(0.18, 0.92, 0.35)),
        keyDirection: simd_normalize(SIMD3<Float>(0.35, 0.82, 0.45)),
        keyColor: SIMD3<Float>(3.30, 3.00, 2.65),
        rimColor: SIMD3<Float>(1.40, 1.60, 1.90),
        skyAmbient: SIMD3<Float>(0.36, 0.48, 0.68),
        groundAmbient: SIMD3<Float>(0.20, 0.17, 0.15),
        horizonColor: SIMD3<Float>(0.72, 0.86, 1.05),
        middleColor: SIMD3<Float>(0.24, 0.50, 0.92),
        zenithColor: SIMD3<Float>(0.045, 0.18, 0.52),
        sunLowColor: SIMD3<Float>(4.60, 3.60, 2.20),
        sunHighColor: SIMD3<Float>(5.40, 4.80, 3.60),
        oceanNearColor: SIMD3<Float>(0.035, 0.16, 0.22),
        oceanFarColor: SIMD3<Float>(0.012, 0.055, 0.12),
        hazeColor: SIMD3<Float>(0.95, 0.86, 0.72),
        fogColor: SIMD3<Float>(0.55, 0.68, 0.86),
        fogDensity: 0.008,
        fogHeightFalloff: 0.04,
        sunRadius: 0.085,
        starIntensity: 0.0,
        sunIntensity: 1.0,
        bloomIntensity: 0.45,
        exposureBias: 1.05,
        exposureKey: 0.22
    )

    private static let fallbackMoonDirection = simd_normalize(SIMD3<Float>(0.30, 0.48, 0.52))

    private static func clamp01(_ value: Float) -> Float {
        guard value.isFinite else { return 0.0 }
        return min(max(value, 0.0), 1.0)
    }

    private static func smooth(_ edge0: Float, _ edge1: Float, _ x: Float) -> Float {
        let span = edge1 - edge0
        guard abs(span) > 1.0e-6 else { return x >= edge1 ? 1.0 : 0.0 }
        let t = clamp01((x - edge0) / span)
        return t * t * (3.0 - 2.0 * t)
    }

    private static func fract(_ value: Float) -> Float {
        guard value.isFinite else { return startOffset }
        let f = value - floorf(value)
        return f < 0.0 ? f + 1.0 : f
    }

    private static func lerp(_ a: Float, _ b: Float, _ t: Float) -> Float {
        a + (b - a) * t
    }

    private static func lerp3(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ t: Float) -> SIMD3<Float> {
        a + (b - a) * t
    }

    private static func normalize(_ v: SIMD3<Float>, fallback: SIMD3<Float>) -> SIMD3<Float> {
        let l = simd_length(v)
        guard l.isFinite, l > 1.0e-5 else { return fallback }
        return v / l
    }

    // MARK: - Query functions

    static func timeOfDay(at elapsed: Float) -> Float {
        let e = elapsed.isFinite ? elapsed : 0.0
        return fract(e / cycleDuration + startOffset)
    }

    /// Normalised sun height: -1 at midnight, 0 at sunrise/sunset, +1 at noon.
    static func sunElevation(atTime time: Float) -> Float {
        let t = time.isFinite ? time : startOffset
        return sinf((t - 0.25) * twoPi)
    }

    /// Direction TO the sun on its east-to-west arc across the southern sky.
    static func sunDirection(atTime time: Float) -> SIMD3<Float> {
        let t = time.isFinite ? time : startOffset
        let angle = (t - 0.25) * twoPi
        let direction = SIMD3<Float>(cosf(angle) * 0.92, sinf(angle), 0.36 + 0.08 * cosf(angle))
        return normalize(direction, fallback: SIMD3<Float>(0, 1, 0))
    }

    /// 1 = full night, 0 = full daylight. Smooth across dawn and dusk.
    static func nightFactor(atTime time: Float) -> Float {
        let elevation = sunElevation(atTime: time)
        return 1.0 - smooth(-0.18, 0.22, elevation)
    }

    static func nightFactor(at elapsed: Float) -> Float {
        nightFactor(atTime: timeOfDay(at: elapsed))
    }

    private static func blendSky(_ a: SkyState, _ b: SkyState, _ amount: Float) -> SkyState {
        let t = clamp01(amount)
        return SkyState(
            sunDirection: normalize(lerp3(a.sunDirection, b.sunDirection, t), fallback: SIMD3<Float>(0, 1, 0)),
            keyDirection: normalize(lerp3(a.keyDirection, b.keyDirection, t), fallback: SIMD3<Float>(0, 1, 0)),
            keyColor: lerp3(a.keyColor, b.keyColor, t),
            rimColor: lerp3(a.rimColor, b.rimColor, t),
            skyAmbient: lerp3(a.skyAmbient, b.skyAmbient, t),
            groundAmbient: lerp3(a.groundAmbient, b.groundAmbient, t),
            horizonColor: lerp3(a.horizonColor, b.horizonColor, t),
            middleColor: lerp3(a.middleColor, b.middleColor, t),
            zenithColor: lerp3(a.zenithColor, b.zenithColor, t),
            sunLowColor: lerp3(a.sunLowColor, b.sunLowColor, t),
            sunHighColor: lerp3(a.sunHighColor, b.sunHighColor, t),
            oceanNearColor: lerp3(a.oceanNearColor, b.oceanNearColor, t),
            oceanFarColor: lerp3(a.oceanFarColor, b.oceanFarColor, t),
            hazeColor: lerp3(a.hazeColor, b.hazeColor, t),
            fogColor: lerp3(a.fogColor, b.fogColor, t),
            fogDensity: lerp(a.fogDensity, b.fogDensity, t),
            fogHeightFalloff: lerp(a.fogHeightFalloff, b.fogHeightFalloff, t),
            sunRadius: lerp(a.sunRadius, b.sunRadius, t),
            starIntensity: lerp(a.starIntensity, b.starIntensity, t),
            sunIntensity: lerp(a.sunIntensity, b.sunIntensity, t),
            bloomIntensity: lerp(a.bloomIntensity, b.bloomIntensity, t),
            exposureBias: lerp(a.exposureBias, b.exposureBias, t),
            exposureKey: lerp(a.exposureKey, b.exposureKey, t)
        )
    }

    static func state(atTime time: Float) -> SkyState {
        let t = time.isFinite ? time : startOffset
        let elevation = sunElevation(atTime: t)
        let dayWeight = smooth(0.02, 0.30, elevation)
        let twilightWeight = expf(-powf(elevation / 0.22, 2.0)) * 0.82
        let sunDir = sunDirection(atTime: t)
        let daylightDirMix = smooth(-0.12, 0.08, elevation)

        var sky = blendSky(SkyState.night, daySky, dayWeight)
        sky = blendSky(sky, SkyState.sunset, twilightWeight)

        // Sun arc drives the light during the day; a steady moon lights night.
        let dayLightRaw = SIMD3<Float>(
            sunDir.x,
            max(sunDir.y, 0.05),
            sunDir.z * 0.7
        )
        let dayLight = normalize(dayLightRaw, fallback: fallbackMoonDirection)
        let keyDir = normalize(
            lerp3(fallbackMoonDirection, dayLight, daylightDirMix),
            fallback: fallbackMoonDirection
        )
        sky.keyDirection = keyDir

        // The visible disc follows the moving sun by day and a pale moon by night.
        let moonDir = normalize(SIMD3<Float>(-sunDir.x * 0.35 + 0.15, 0.48, 0.62), fallback: fallbackMoonDirection)
        sky.sunDirection = normalize(
            lerp3(moonDir, sunDir, daylightDirMix),
            fallback: fallbackMoonDirection
        )

        // Clamp scalars so the uniform data is always finite and non-negative.
        sky.fogDensity = max(sky.fogDensity.isFinite ? sky.fogDensity : 0.01, 0.001)
        sky.fogHeightFalloff = max(sky.fogHeightFalloff.isFinite ? sky.fogHeightFalloff : 0.05, 0.0)
        sky.sunRadius = min(max(sky.sunRadius.isFinite ? sky.sunRadius : 0.08, 0.01), 0.5)
        sky.starIntensity = clamp01(sky.starIntensity)
        sky.sunIntensity = clamp01(sky.sunIntensity)
        sky.bloomIntensity = max(sky.bloomIntensity.isFinite ? sky.bloomIntensity : 0.8, 0.0)
        sky.exposureBias = max(sky.exposureBias.isFinite ? sky.exposureBias : 1.0, 0.1)
        sky.exposureKey = max(sky.exposureKey.isFinite ? sky.exposureKey : 0.18, 0.01)
        return sky
    }

    static func state(at elapsed: Float) -> SkyState {
        state(atTime: timeOfDay(at: elapsed))
    }

    /// 24-hour clock text such as "18:43".
    static func clockText(at elapsed: Float) -> String {
        let t = timeOfDay(at: elapsed)
        let totalMinutes = Int(floorf(t * 24.0 * 60.0)) % (24 * 60)
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        return String(format: "%02d:%02d", hours, minutes)
    }
}
