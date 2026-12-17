import Foundation
import simd

// Every uniform struct below is uploaded with setBytes/setFragmentBytes or a
// buffer, so it must stay in lockstep with the matching struct in
// Shaders.metal. The self-test checks every stride.

/// Frame-wide uniforms for scene, shadow, and tone-map passes (1056 bytes).
struct FrameUniforms {
    var viewProjection: simd_float4x4 = matrix_identity_float4x4
    var view: simd_float4x4 = matrix_identity_float4x4
    var projection: simd_float4x4 = matrix_identity_float4x4
    var invViewProjection: simd_float4x4 = matrix_identity_float4x4
    var invProjection: simd_float4x4 = matrix_identity_float4x4
    var model: simd_float4x4 = matrix_identity_float4x4
    var lightViewProjection0: simd_float4x4 = matrix_identity_float4x4
    var lightViewProjection1: simd_float4x4 = matrix_identity_float4x4
    var lightViewProjection2: simd_float4x4 = matrix_identity_float4x4
    var cameraPosition: SIMD4<Float> = SIMD4<Float>(0, 4, 14, 1)
    var cameraRight: SIMD4<Float> = SIMD4<Float>(1, 0, 0, 0)
    var cameraUp: SIMD4<Float> = SIMD4<Float>(0, 1, 0, 0)
    var cameraForward: SIMD4<Float> = SIMD4<Float>(0, 0, -1, 0)
    var sunDirection: SIMD4<Float> = SIMD4<Float>(0, 0.16, -1, 0)
    var keyLightDirection: SIMD4<Float> = SIMD4<Float>(0, 1, 0, 0)
    var keyLightColor: SIMD4<Float> = SIMD4<Float>(3, 2, 1, 1)
    var rimLightColor: SIMD4<Float> = SIMD4<Float>(3, 1.5, 0.6, 1)
    var skyAmbient: SIMD4<Float> = SIMD4<Float>(0.2, 0.24, 0.4, 1)
    var groundAmbient: SIMD4<Float> = SIMD4<Float>(0.1, 0.055, 0.075, 1)
    /// x = elapsed seconds, y = tan(fovY / 2), z = aspect, w = frame delta seconds.
    var misc: SIMD4<Float> = SIMD4<Float>(0, 0.5, 1.9, 0.016)
    /// rgb = fog colour, a = fog density per metre.
    var fogColor: SIMD4<Float> = SIMD4<Float>(0.5, 0.2, 0.2, 0.016)
    /// x = fog height falloff, y = unused, z = debug view, w = SSAO composite strength.
    var fogParams: SIMD4<Float> = SIMD4<Float>(0.05, 0, 0, 0.9)
    var skyHorizonColor: SIMD4<Float> = SIMD4<Float>(1, 0.3, 0.15, 1)
    var skyMiddleColor: SIMD4<Float> = SIMD4<Float>(0.44, 0.075, 0.36, 1)
    var skyZenithColor: SIMD4<Float> = SIMD4<Float>(0.018, 0.028, 0.145, 1)
    var sunLowColor: SIMD4<Float> = SIMD4<Float>(4.6, 1.2, 0.46, 1)
    var sunHighColor: SIMD4<Float> = SIMD4<Float>(5.0, 3.1, 1.05, 1)
    var oceanNearColor: SIMD4<Float> = SIMD4<Float>(0.095, 0.05, 0.155, 1)
    var oceanFarColor: SIMD4<Float> = SIMD4<Float>(0.01, 0.016, 0.048, 1)
    var hazeColor: SIMD4<Float> = SIMD4<Float>(1, 0.42, 0.2, 1)
    /// x = sun/moon radius, y = star intensity, z = sun intensity, w = unused.
    var skyParams: SIMD4<Float> = SIMD4<Float>(0.108, 0, 1, 0)
    /// x, y, z = far distance per cascade, w = cascade count.
    var cascadeSplits: SIMD4<Float> = SIMD4<Float>(5, 15, 60, 3)
    /// x, y, z = 1 / shadow map resolution, w = unused.
    var cascadeTexelSizes: SIMD4<Float> = SIMD4<Float>(1.0 / 2048.0, 1.0 / 1536.0, 1.0 / 1024.0, 0)
    /// x = depth bias, y = normal bias scale, z = PCF radius in texels, w = unused.
    var shadowParams: SIMD4<Float> = SIMD4<Float>(0.00035, 1.6, 1.0, 0)
    /// x = bloom intensity, y = bloom threshold, z/w unused.
    var bloomParams: SIMD4<Float> = SIMD4<Float>(1.0, 1.05, 0, 0)
    /// x = exposure bias, y = EDR headroom, z = EDR enabled, w = auto exposure key.
    var exposureParams: SIMD4<Float> = SIMD4<Float>(1.0, 1.0, 0.0, 0.2)
    /// x = night factor (0 day, 1 night), y = time of day 0...1,
    /// z = sun elevation -1...1, w = day factor.
    var cycleParams: SIMD4<Float> = SIMD4<Float>(1.0, 0.8, -0.3, 0.0)
    /// M9: x = rain strength, y = road wetness, z = cloud cover, w = lightning flash.
    var weatherParams: SIMD4<Float> = SIMD4<Float>(0.0, 0.0, 0.2, 0.0)
    /// M9: x = film grain, y = speed motion blur, z = vignette, w = reflection strength.
    var postParams: SIMD4<Float> = SIMD4<Float>(1.0, 0.0, 0.22, 1.0)
}

/// Uniforms for the half-resolution SSAO kernel (240 bytes).
struct SSAOUniforms {
    var view: simd_float4x4 = matrix_identity_float4x4
    var projection: simd_float4x4 = matrix_identity_float4x4
    var invProjection: simd_float4x4 = matrix_identity_float4x4
    /// x = radius (metres), y = bias, z = intensity, w = sample count.
    var params0: SIMD4<Float> = SIMD4<Float>(0.55, 0.025, 1.25, 16)
    /// x = full width, y = full height, z = AO width, w = AO height.
    var params1: SIMD4<Float> = SIMD4<Float>(1920, 1080, 960, 540)
    var params2: SIMD4<Float> = SIMD4<Float>(repeating: 0)
}

/// Uniforms for the depth-aware bilateral SSAO blur (48 bytes).
struct SSAOBlurUniforms {
    /// x = AO width, y = AO height, z = full width, w = full height.
    var params0: SIMD4<Float> = SIMD4<Float>(960, 540, 1920, 1080)
    /// x = near plane, y = far plane, z = depth sigma, w = unused.
    var params1: SIMD4<Float> = SIMD4<Float>(0.1, 450.0, 2.5, 0)
    var params2: SIMD4<Float> = SIMD4<Float>(repeating: 0)
}

/// Uniforms for bloom downsample and upsample kernels (32 bytes).
struct BloomUniforms {
    /// x, y = source texel size, z = threshold, w = apply threshold (1 or 0).
    var params0: SIMD4<Float> = SIMD4<Float>(0, 0, 1.05, 0)
    /// x = base (downsample level) weight, y = tent upsample weight, z/w unused.
    var params1: SIMD4<Float> = SIMD4<Float>(1, 1, 0, 0)
}

/// Uniforms for the auto exposure kernel (32 bytes).
struct ExposureUniforms {
    /// x = dt seconds, y = key, z = min exposure, w = max exposure.
    var params0: SIMD4<Float> = SIMD4<Float>(0.016, 0.2, 0.25, 4.0)
    /// x = brighten speed, y = darken speed, z = auto enabled, w = unused.
    var params1: SIMD4<Float> = SIMD4<Float>(2.2, 1.1, 1.0, 0)
}

/// Uniforms for reflection trace and denoise kernels (384 bytes).
struct ReflectionUniforms {
    var viewProjection: simd_float4x4 = matrix_identity_float4x4
    var invViewProjection: simd_float4x4 = matrix_identity_float4x4
    var view: simd_float4x4 = matrix_identity_float4x4
    var projection: simd_float4x4 = matrix_identity_float4x4
    var invProjection: simd_float4x4 = matrix_identity_float4x4
    var cameraPosition: SIMD4<Float> = SIMD4<Float>(0, 2, 10, 1)
    /// x = full width, y = full height, z = reflection width, w = reflection height.
    var params0: SIMD4<Float> = SIMD4<Float>(1920, 1080, 960, 540)
    /// x = time seconds, y = unused, z = max ray distance, w = normal bias.
    var params1: SIMD4<Float> = SIMD4<Float>(0, 0, 120, 0.03)
    /// x = denoise depth sigma, y = debug view, z = reflection strength, w = unused.
    var params2: SIMD4<Float> = SIMD4<Float>(2.5, 0, 1.35, 0)
}

/// M23 PBR, environment and contact-shadow uniforms (64 bytes).
struct M23Uniforms {
    /// x = environment intensity, y = environment mip count, z = rotation, w = enabled.
    var envParams: SIMD4<Float> = SIMD4<Float>(1.0, 6.0, 0.0, 1.0)
    /// x = world atlas columns, y = world atlas rows, z = world atlas scale, w = character atlas columns.
    var materialParams: SIMD4<Float> = SIMD4<Float>(4.0, 4.0, 0.35, 2.0)
    /// x = road normal strength, y = sidewalk normal strength, z = props normal strength, w = character normal strength.
    var pbrParams: SIMD4<Float> = SIMD4<Float>(0.55, 0.45, 0.70, 0.55)
    /// x = contact shadow strength, y = radius, z = height, w = SSAO indirect strength.
    var contactParams: SIMD4<Float> = SIMD4<Float>(0.55, 0.90, 0.12, 0.85)
}

/// Render passes that report CPU and GPU timings.
enum PassKind: String, CaseIterable {
    case shadow = "shdw"
    case scene = "scen"
    case reflections = "refl"
    case ssao = "ssao"
    case ssaoBlur = "blur"
    case bloom = "bloom"
    case exposure = "expo"
    case toneMap = "tone"

    var shortTitle: String {
        switch self {
        case .shadow: return "SHDW"
        case .scene: return "SCEN"
        case .reflections: return "REFL"
        case .ssao: return "SSAO"
        case .ssaoBlur: return "BLUR"
        case .bloom: return "BLM"
        case .exposure: return "EXPO"
        case .toneMap: return "TONE"
        }
    }
}

struct PassTiming {
    let kind: PassKind
    var cpuMs: Double
    var gpuMs: Double?
}

/// Latest measured frame timings. CPU values describe encoding on the main
/// thread. GPU values come from Metal pass timestamps when available, and
/// `gpuMs` always includes the command buffer GPU start-to-end time.
struct FrameTimingSnapshot {
    var cpuMs: Double = 0
    var gpuMs: Double?
    var passes: [PassTiming] = []
    var gpuPassTimingAvailable: Bool = false
    var exposure: Double = 1.0
    var averageLuminance: Double = 0.0
    var targetExposure: Double = 1.0

    static let empty = FrameTimingSnapshot()
}
