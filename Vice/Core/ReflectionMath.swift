import Foundation
import simd

/// Reflection backend chosen for a frame. The quality tier picks the preferred
/// backend; if ray tracing is missing or its setup fails, High and Ultra fall
/// back to screen-space reflections instead of failing.
enum ReflectionBackend: String, CaseIterable, Equatable {
    case rayTraced = "ray-traced"
    case screenSpace = "screen-space"
    case cubemap = "cubemap"

    /// Short label for the HUD.
    var title: String {
        switch self {
        case .rayTraced: return "RT"
        case .screenSpace: return "SSR"
        case .cubemap: return "CUBE"
        }
    }

    /// Longer label for the graphics screen status line.
    var detail: String {
        switch self {
        case .rayTraced: return "Hardware ray-traced reflections"
        case .screenSpace: return "Screen-space reflections"
        case .cubemap: return "Cubemap reflections"
        }
    }
}

/// Pure selection and shading math for reflections at reduced resolution.
/// The shaders use the same equations for Fresnel, roughness, and bilateral
/// denoise weighting.
enum ReflectionMath {
    /// Reflection targets render at half the scene width and height.
    static let resolutionScale: Float = 0.5

    /// Preferred backend before the runtime capability check.
    static func preferredBackend(for quality: GraphicsQuality) -> ReflectionBackend {
        switch quality {
        case .low: return .cubemap
        case .medium: return .screenSpace
        case .high, .ultra: return .rayTraced
        }
    }

    /// Final backend after the runtime capability check. High and Ultra use
    /// screen-space reflections when hardware ray tracing is unavailable.
    static func resolveBackend(
        quality: GraphicsQuality,
        rayTracingAvailable: Bool,
        rayTracingReady: Bool
    ) -> ReflectionBackend {
        let preferred = preferredBackend(for: quality)
        if preferred == .rayTraced {
            return (rayTracingAvailable && rayTracingReady) ? .rayTraced : .screenSpace
        }
        return preferred
    }

    /// Reflects an incident direction around a unit normal. Both inputs are
    /// normalised, and bad values fall back to the normal.
    static func reflect(_ incident: SIMD3<Float>, normal: SIMD3<Float>) -> SIMD3<Float> {
        let n = normalized(normal, fallback: SIMD3<Float>(0.0, 1.0, 0.0))
        let i = normalized(incident, fallback: SIMD3<Float>(0.0, 0.0, -1.0))
        let reflected = i - 2.0 * simd_dot(i, n) * n
        return normalized(reflected, fallback: n)
    }

    /// Schlick Fresnel. `cosTheta` is the angle between normal and view.
    static func fresnelSchlick(cosTheta: Float, f0: Float = 0.04) -> Float {
        let c = cosTheta.isFinite ? min(max(cosTheta, 0.0), 1.0) : 0.0
        let base = f0.isFinite ? min(max(f0, 0.0), 1.0) : 0.04
        let m = 1.0 - c
        let m2 = m * m
        let m5 = m2 * m2 * m
        return min(max(base + (1.0 - base) * m5, 0.0), 1.0)
    }

    /// Rough surfaces send less mirror reflection. 0.035 is a puddle mirror,
    /// 0.55 is damp asphalt.
    static func roughnessAttenuation(roughness: Float) -> Float {
        let r = roughness.isFinite ? min(max(roughness, 0.0), 1.0) : 0.5
        return min(max(1.0 - r * 0.65, 0.0), 1.0)
    }

    /// Final reflection weight for the composite: Fresnel, roughness, and
    /// puddle wetness. The result is clamped for safety.
    static func reflectionWeight(
        fresnel: Float,
        roughness: Float,
        wetness: Float,
        strength: Float = 1.35
    ) -> Float {
        let f = fresnel.isFinite ? min(max(fresnel, 0.0), 1.0) : 0.0
        let w = wetness.isFinite ? min(max(wetness, 0.0), 1.0) : 0.0
        let s = strength.isFinite ? max(strength, 0.0) : 1.35
        let weight = f * roughnessAttenuation(roughness: roughness) * (w * 1.15) * s
        return min(max(weight, 0.0), 2.0)
    }

    /// Half-resolution reflection size, never below 1x1.
    static func reflectionResolution(renderWidth: Int, renderHeight: Int) -> (width: Int, height: Int) {
        let w = max(1, renderWidth)
        let h = max(1, renderHeight)
        return (max(1, Int(Float(w) * resolutionScale)), max(1, Int(Float(h) * resolutionScale)))
    }

    /// Edge-stopping weight for the depth-aware reflection denoise.
    static func bilateralWeight(depthDifference: Float, sigma: Float) -> Float {
        let d = depthDifference.isFinite ? abs(depthDifference) : 0.0
        let s = (sigma.isFinite && sigma > 0.01) ? sigma : 2.5
        let weight = expf(-d * s)
        return weight.isFinite ? min(max(weight, 0.0), 1.0) : 0.0
    }

    private static func normalized(_ vector: SIMD3<Float>, fallback: SIMD3<Float>) -> SIMD3<Float> {
        let length = simd_length(vector)
        guard length > 0.00001, length.isFinite else { return fallback }
        return vector / length
    }
}
