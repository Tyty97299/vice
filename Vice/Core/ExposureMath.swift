import Foundation

/// Tuning for the CPU model of eye adaptation. The GPU exposure kernel uses
/// the same equations and the same defaults.
struct ExposureConfig {
    var key: Float = 0.18
    var minExposure: Float = 0.25
    var maxExposure: Float = 4.0
    var brightenSpeed: Float = 2.2
    var darkenSpeed: Float = 1.1
}

struct ExposureStep {
    let exposure: Float
    let target: Float
    let averageLuminance: Float
}

/// Simple auto exposure model: target = key / average luminance, then an
/// exponential approach toward that target. Brightening is faster than
/// darkening. All inputs are clamped so bad values cannot produce NaN or zero.
enum ExposureMath {
    static func targetExposure(
        averageLuminance: Float,
        key: Float = 0.18,
        minExposure: Float = 0.25,
        maxExposure: Float = 4.0
    ) -> Float {
        let safeMin = max(minExposure.isFinite ? minExposure : 0.25, 0.01)
        let safeMax = max(maxExposure.isFinite ? maxExposure : 4.0, safeMin)
        let safeKey = key.isFinite ? max(key, 0.001) : 0.18
        let safeLuminance: Float
        if averageLuminance.isFinite {
            safeLuminance = max(averageLuminance, 0.00001)
        } else {
            safeLuminance = 1.0
        }
        return min(max(safeKey / safeLuminance, safeMin), safeMax)
    }

    static func adapt(
        previous: Float,
        averageLuminance: Float,
        dt: Float,
        config: ExposureConfig = ExposureConfig()
    ) -> ExposureStep {
        let safeMin = max(config.minExposure.isFinite ? config.minExposure : 0.25, 0.01)
        let safeMax = max(config.maxExposure.isFinite ? config.maxExposure : 4.0, safeMin)
        var safePrevious = previous.isFinite ? previous : 1.0
        safePrevious = min(max(safePrevious, safeMin), safeMax)

        let safeLuminance: Float
        if averageLuminance.isFinite {
            safeLuminance = max(averageLuminance, 0.00001)
        } else {
            safeLuminance = 1.0
        }
        let target = targetExposure(
            averageLuminance: safeLuminance,
            key: config.key,
            minExposure: safeMin,
            maxExposure: safeMax
        )

        let safeDt: Float = dt.isFinite ? min(max(dt, 0.0), 0.1) : 0.0
        let speed = max((target > safePrevious ? config.brightenSpeed : config.darkenSpeed), 0.01)
        let alpha = 1.0 - expf(-safeDt * speed)
        let next = min(max(safePrevious + (target - safePrevious) * alpha, safeMin), safeMax)
        return ExposureStep(exposure: next, target: target, averageLuminance: safeLuminance)
    }
}
