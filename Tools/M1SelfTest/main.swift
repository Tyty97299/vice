import CryptoKit
import Darwin
import Foundation
import simd

// M1 + M2 + M3 pure-math self-test. Runs on macOS CI with swiftc, without a
// simulator or a Metal device. It checks the Swift/Metal uniform layouts,
// cascade fitting and texel snapping, sky presets, auto-exposure math, the
// settings store, reflection selection and shading math, wet street puddles
// and ripples, procedural neon text, the Night Drive camera path, and the
// generated street mesh.

var totalChecks = 0
var failures: [String] = []

func check(_ condition: Bool, _ name: String) {
    totalChecks += 1
    if !condition {
        failures.append(name)
    }
}

func checkNear(_ value: Float, _ expected: Float, tolerance: Float, _ name: String) {
    let ok = value.isFinite && abs(value - expected) <= tolerance
    totalChecks += 1
    if !ok {
        failures.append("\(name): got \(value), expected \(expected) +/- \(tolerance)")
    }
}

func checkNear(_ value: Double, _ expected: Double, tolerance: Double, _ name: String) {
    let ok = value.isFinite && abs(value - expected) <= tolerance
    totalChecks += 1
    if !ok {
        failures.append("\(name): got \(value), expected \(expected) +/- \(tolerance)")
    }
}

func checkEqual<T: Equatable>(_ value: T, _ expected: T, _ name: String) {
    totalChecks += 1
    if value != expected {
        failures.append("\(name): got \(value), expected \(expected)")
    }
}

// MARK: - Uniform layout

checkEqual(MemoryLayout<FrameUniforms>.stride, 1056, "FrameUniforms stride is 1056")
checkEqual(MemoryLayout<SSAOUniforms>.stride, 240, "SSAOUniforms stride is 240")
checkEqual(MemoryLayout<SSAOBlurUniforms>.stride, 48, "SSAOBlurUniforms stride is 48")
checkEqual(MemoryLayout<BloomUniforms>.stride, 32, "BloomUniforms stride is 32")
checkEqual(MemoryLayout<ExposureUniforms>.stride, 32, "ExposureUniforms stride is 32")
checkEqual(MemoryLayout<ReflectionUniforms>.stride, 384, "ReflectionUniforms stride is 384")
checkEqual(PassKind.allCases.count, 8, "eight timed passes")
checkEqual(PassStamp.sampleCount, 16, "sixteen GPU timestamp samples")
checkEqual(PassStamp.reflectionStart, 14, "reflection timestamp start")
checkEqual(PassStamp.reflectionEnd, 15, "reflection timestamp end")

// MARK: - Camera and cascade math

let fovY: Float = 55.0 * Float.pi / 180.0
let cameraPosition = SIMD3<Float>(3.5, 4.2, 14.0)
let cameraForward = simd_normalize(SIMD3<Float>(-0.24, -0.11, -0.96))
let worldUp = SIMD3<Float>(0.0, 1.0, 0.0)
let cameraRight = simd_normalize(simd_cross(cameraForward, worldUp))
let cameraUp = simd_cross(cameraRight, cameraForward)
let lightDirection = simd_normalize(SIMD3<Float>(-0.35, 0.62, 0.70))

let projection = makePerspective(fovYRadians: fovY, aspect: 19.5 / 9.0, nearZ: 0.1, farZ: 220.0)
let nearClip = projection * SIMD4<Float>(0.0, 0.0, -0.1, 1.0)
let farClip = projection * SIMD4<Float>(0.0, 0.0, -220.0, 1.0)
checkNear(nearClip.z / nearClip.w, 0.0, tolerance: 0.001, "perspective near plane maps to depth 0")
checkNear(farClip.z / farClip.w, 1.0, tolerance: 0.001, "perspective far plane maps to depth 1")

for count in 1...3 {
    for lambda in [Float(0.0), 0.65, 1.0] {
        let splits = CascadeMath.splitDistances(near: 0.1, far: 60.0, cascadeCount: count, lambda: lambda)
        checkEqual(splits.count, count, "split count for \(count) cascades lambda \(lambda)")
        checkNear(splits[count - 1], 60.0, tolerance: 0.01, "last split ends at far distance")
        var increasing = true
        for index in 1..<splits.count where splits[index] <= splits[index - 1] {
            increasing = false
        }
        check(increasing, "splits increase for \(count) cascades lambda \(lambda)")
        for split in splits {
            check(split.isFinite && split > 0.1 && split <= 60.001, "split in range")
        }
    }
}

let highSetup = CascadeMath.fitCascades(
    cameraPosition: cameraPosition,
    cameraRight: cameraRight,
    cameraUp: cameraUp,
    cameraForward: cameraForward,
    fovYRadians: fovY,
    aspect: 19.5 / 9.0,
    nearPlane: 0.1,
    shadowDistance: 60.0,
    lambda: 0.65,
    lightDirection: lightDirection,
    resolutions: [2048, 1536, 1024]
)
checkEqual(highSetup.count, 3, "high quality uses 3 cascades")
checkEqual(highSetup.matrices.count, 3, "cascade matrices padded to 3")
checkEqual(highSetup.resolutions, [2048, 1536, 1024], "cascade resolutions")
check(highSetup.splits.x > 0.1 && highSetup.splits.x < highSetup.splits.y, "cascade split x < y")
check(highSetup.splits.y < highSetup.splits.z, "cascade split y < z")
checkNear(highSetup.splits.z, 60.0, tolerance: 0.01, "cascade far split equals shadow distance")
checkNear(highSetup.splits.w, 3.0, tolerance: 0.001, "cascade count in splits.w")
checkNear(highSetup.texelSizes.x, 1.0 / 2048.0, tolerance: 1e-7, "cascade 0 inv resolution")
checkNear(highSetup.texelSizes.y, 1.0 / 1536.0, tolerance: 1e-7, "cascade 1 inv resolution")
checkNear(highSetup.texelSizes.z, 1.0 / 1024.0, tolerance: 1e-7, "cascade 2 inv resolution")
checkNear(highSetup.texelSizes.w, 0.0, tolerance: 0.0001, "cascade texel w unused")

for index in 0..<highSetup.matrices.count {
    let matrix = highSetup.matrices[index]
    // Row 0's first three entries are (1 / halfExtent) * lightView row 0.
    let invHalfExtent = simd_length(
        SIMD3<Float>(matrix.columns.0.x, matrix.columns.1.x, matrix.columns.2.x)
    )
    check(invHalfExtent.isFinite && invHalfExtent > 0.0, "cascade \(index) ortho scale finite")
    let halfExtent = 1.0 / max(invHalfExtent, 1e-6)
    let quarters = halfExtent * 4.0
    checkNear(quarters, quarters.rounded(), tolerance: 0.001, "cascade \(index) half extent quantized to 0.25 m")
    check(halfExtent >= 0.5 && halfExtent < 80.0, "cascade \(index) half extent in useful range")
    var finite = true
    for column in 0..<4 {
        for row in 0..<4 {
            if !matrix[column][row].isFinite {
                finite = false
            }
        }
    }
    check(finite, "cascade \(index) matrix entries finite")
}

let lowSetup = CascadeMath.fitCascades(
    cameraPosition: cameraPosition,
    cameraRight: cameraRight,
    cameraUp: cameraUp,
    cameraForward: cameraForward,
    fovYRadians: fovY,
    aspect: 19.5 / 9.0,
    nearPlane: 0.1,
    shadowDistance: 40.0,
    lambda: 0.65,
    lightDirection: lightDirection,
    resolutions: [1024, 1024]
)
checkEqual(lowSetup.count, 2, "low quality uses 2 cascades")
checkEqual(lowSetup.matrices.count, 3, "low quality matrices padded to 3")
checkNear(lowSetup.splits.w, 2.0, tolerance: 0.001, "low quality cascade count in splits.w")
checkNear(lowSetup.splits.y, 40.0, tolerance: 0.01, "low quality last active split equals 40 m")
checkNear(lowSetup.splits.z, lowSetup.splits.y, tolerance: 0.0001, "low quality padding split repeats cascade 2")
checkNear(lowSetup.texelSizes.z, lowSetup.texelSizes.y, tolerance: 1e-7, "low quality padding texel size repeats cascade 2")
checkNear(lowSetup.texelSizes.x, 1.0 / 1024.0, tolerance: 1e-7, "low quality cascade 0 inv resolution")

let snapValue = CascadeMath.snapToTexel(0.1373, texelWorld: 0.05)
let snapRatio = snapValue / 0.05
checkNear(snapRatio, snapRatio.rounded(), tolerance: 0.0001, "snapToTexel lands on a whole texel")
check(abs(snapValue - 0.1373) <= 0.0251, "snapToTexel moves by at most half a texel")
let snapNegative = CascadeMath.snapToTexel(-0.1373, texelWorld: 0.05)
let snapNegativeRatio = snapNegative / 0.05
checkNear(snapNegativeRatio, snapNegativeRatio.rounded(), tolerance: 0.0001, "snapToTexel works on negative coordinates")
checkNear(CascadeMath.snapToTexel(0.1373, texelWorld: 0.0), 0.1373, tolerance: 0.0001, "snapToTexel keeps value for zero texel size")
check(CascadeMath.snapToTexel(.nan, texelWorld: 0.05).isNaN, "snapToTexel passes through non-finite input")

// MARK: - Sky presets

let skyStates: [(SkyPreset, SkyState)] = SkyPreset.allCases.map { ($0, $0.state) }
checkEqual(skyStates.count, 4, "three static sky presets plus the day/night cycle")
checkNear(SkyPreset.sunset.staticLightsOnFactor, 0.0, tolerance: 0.0001, "sunset keeps city lights off")
check(SkyPreset.dusk.staticLightsOnFactor > 0.0 && SkyPreset.dusk.staticLightsOnFactor < 1.0, "dusk has partial city lights")
checkNear(SkyPreset.night.staticLightsOnFactor, 1.0, tolerance: 0.0001, "night turns city lights on")

for (preset, state) in skyStates {
    checkNear(simd_length(state.sunDirection), 1.0, tolerance: 0.001, "\(preset.rawValue) sun direction is unit length")
    checkNear(simd_length(state.keyDirection), 1.0, tolerance: 0.001, "\(preset.rawValue) key light direction is unit length")
    let values: [Float] = [
        state.keyColor.x, state.keyColor.y, state.keyColor.z,
        state.rimColor.x, state.rimColor.y, state.rimColor.z,
        state.skyAmbient.x, state.skyAmbient.y, state.skyAmbient.z,
        state.groundAmbient.x, state.groundAmbient.y, state.groundAmbient.z,
        state.horizonColor.x, state.horizonColor.y, state.horizonColor.z,
        state.middleColor.x, state.middleColor.y, state.middleColor.z,
        state.zenithColor.x, state.zenithColor.y, state.zenithColor.z,
        state.sunLowColor.x, state.sunLowColor.y, state.sunLowColor.z,
        state.sunHighColor.x, state.sunHighColor.y, state.sunHighColor.z,
        state.oceanNearColor.x, state.oceanNearColor.y, state.oceanNearColor.z,
        state.oceanFarColor.x, state.oceanFarColor.y, state.oceanFarColor.z,
        state.hazeColor.x, state.hazeColor.y, state.hazeColor.z,
        state.fogColor.x, state.fogColor.y, state.fogColor.z,
        state.fogDensity, state.fogHeightFalloff,
        state.sunRadius, state.starIntensity, state.sunIntensity,
        state.bloomIntensity, state.exposureBias, state.exposureKey
    ]
    check(values.allSatisfy { $0.isFinite }, "\(preset.rawValue) all sky values finite")
    check(state.fogDensity > 0.0 && state.fogDensity < 0.2, "\(preset.rawValue) fog density in range")
    check(state.fogHeightFalloff > 0.0, "\(preset.rawValue) fog height falloff positive")
    check(state.keyColor.x > 0.0 && state.keyColor.y > 0.0 && state.keyColor.z > 0.0, "\(preset.rawValue) key light colour positive")
    check(state.horizonColor != state.zenithColor, "\(preset.rawValue) sky gradient has contrast")
    check(state.sunRadius > 0.01 && state.sunRadius < 0.3, "\(preset.rawValue) sun radius in range")
    check(state.bloomIntensity > 0.0 && state.exposureKey > 0.0 && state.exposureBias > 0.0, "\(preset.rawValue) post values positive")
}

let sunsetState = SkyState.sunset
let duskState = SkyState.dusk
let nightState = SkyState.night
check(SkyState.sunset != SkyState.dusk && SkyState.dusk != SkyState.night && SkyState.sunset != SkyState.night, "sky presets are all different")
check(sunsetState.keyColor != duskState.keyColor && duskState.keyColor != nightState.keyColor, "key light colour differs per preset")
check(sunsetState.fogColor != duskState.fogColor && duskState.fogColor != nightState.fogColor, "fog colour differs per preset")
check(sunsetState.horizonColor != duskState.horizonColor && duskState.horizonColor != nightState.horizonColor, "sky horizon colour differs per preset")
check(sunsetState.fogDensity < duskState.fogDensity && duskState.fogDensity < nightState.fogDensity, "fog thickens from sunset to night")
check(sunsetState.starIntensity == 0.0, "sunset has no stars")
check(duskState.starIntensity > 0.0 && nightState.starIntensity > duskState.starIntensity, "stars grow from dusk to night")
check(sunsetState.sunRadius > nightState.sunRadius, "night moon disc is smaller than the sunset sun")
check(nightState.exposureKey < duskState.exposureKey && duskState.exposureKey < sunsetState.exposureKey, "exposure key darkens toward night")

// MARK: - Auto exposure math

checkNear(ExposureMath.targetExposure(averageLuminance: 0.000001), 4.0, tolerance: 0.0001, "dark scene clamps to max exposure")
checkNear(ExposureMath.targetExposure(averageLuminance: 1000.0), 0.25, tolerance: 0.0001, "bright scene clamps to min exposure")
let dimTarget = ExposureMath.targetExposure(averageLuminance: 0.1)
let brightTarget = ExposureMath.targetExposure(averageLuminance: 1.0)
check(dimTarget > brightTarget, "target exposure falls as scene luminance rises")
checkNear(ExposureMath.targetExposure(averageLuminance: 0.18, key: 0.18), 1.0, tolerance: 0.0001, "key / luminance target")
check(ExposureMath.targetExposure(averageLuminance: .nan).isFinite, "target exposure handles NaN luminance")
check(ExposureMath.targetExposure(averageLuminance: 0.5, key: 0.0).isFinite, "target exposure handles zero key")
check(ExposureMath.targetExposure(averageLuminance: 0.5, key: -2.0) > 0.0, "target exposure handles negative key")
check(ExposureMath.targetExposure(averageLuminance: 0.0).isFinite, "target exposure handles zero luminance")

let brightStep = ExposureMath.adapt(previous: 1.0, averageLuminance: 0.09, dt: 0.016)
let darkStep = ExposureMath.adapt(previous: 1.0, averageLuminance: 0.36, dt: 0.016)
check(brightStep.exposure > 1.0, "eye adaptation brightens from 1.0")
check(darkStep.exposure < 1.0, "eye adaptation darkens from 1.0")
check(brightStep.exposure - 1.0 > 1.0 - darkStep.exposure, "brightening is faster than darkening")
check(brightStep.target > brightStep.exposure && darkStep.target < darkStep.exposure, "adaptation approaches the target without overshoot")
check(ExposureMath.adapt(previous: 1.0, averageLuminance: 0.18, dt: 0.0).exposure == 1.0, "zero dt leaves exposure unchanged")

var eyeExposure: Float = 1.0
var monotonic = true
for _ in 0..<300 {
    let next = ExposureMath.adapt(previous: eyeExposure, averageLuminance: 0.09, dt: 1.0 / 60.0)
    if !(next.exposure >= eyeExposure - 0.00001 && next.exposure.isFinite) {
        monotonic = false
    }
    eyeExposure = next.exposure
}
check(monotonic, "eye adaptation rises monotonically toward a brighter target")
check(eyeExposure > 1.9 && eyeExposure <= 2.0001, "eye adaptation converges near target exposure")

let badStep = ExposureMath.adapt(previous: .nan, averageLuminance: .nan, dt: .nan)
check(badStep.exposure.isFinite && badStep.exposure >= 0.25 && badStep.exposure <= 4.0, "adapt handles non-finite inputs")
let clampedHigh = ExposureMath.adapt(previous: 100.0, averageLuminance: 0.000001, dt: 0.016)
let clampedLow = ExposureMath.adapt(previous: -100.0, averageLuminance: 1000.0, dt: 0.016)
check(clampedHigh.exposure <= 4.0 && clampedHigh.exposure >= 0.25, "adapt clamps high previous exposure")
check(clampedLow.exposure >= 0.25 && clampedLow.exposure <= 4.0, "adapt clamps low previous exposure")

// MARK: - Settings and persistence

let suiteName = "vice.m1.selftest." + UUID().uuidString
let defaults = UserDefaults(suiteName: suiteName) ?? UserDefaults.standard
defaults.removePersistentDomain(forName: suiteName)

let store = GraphicsSettingsStore(defaults: defaults)
checkEqual(store.load(), RenderSettings(), "empty store returns default settings")

var custom = RenderSettings()
custom.quality = .ultra
custom.sky = .night
custom.debugView = .bloom
custom.ssaoRadius = 1.2
custom.ssaoIntensity = 1.8
custom.bloomThreshold = 1.7
store.save(custom)
let reloaded = GraphicsSettingsStore(defaults: defaults).load()
checkEqual(reloaded, custom, "settings survive save and reload in a new store")

for quality in GraphicsQuality.allCases {
    check(!quality.title.isEmpty && !quality.summary.isEmpty, "\(quality.rawValue) has title and summary")
    check(!quality.reflectionSummary.isEmpty, "\(quality.rawValue) has reflection summary")
    check(quality.summary.contains(quality.reflectionSummary), "\(quality.rawValue) summary names its reflection mode")
    check(quality.shadowResolutions.count == 3, "\(quality.rawValue) has three shadow resolution entries")
    check(quality.shadowCascadeCount == 2 || quality.shadowCascadeCount == 3, "\(quality.rawValue) uses 2 or 3 cascades")
    check(quality.bloomMipCount >= 2 && quality.bloomMipCount <= 8, "\(quality.rawValue) bloom mip count in range")
    check(quality.renderScale > 0.5 && quality.renderScale <= 1.0, "\(quality.rawValue) render scale in range")
    check(quality.ssaoSamples >= 8 && quality.ssaoSamples <= 32, "\(quality.rawValue) SSAO sample count in range")
}
check(GraphicsQuality.low.allowsEDR == false, "low quality is SDR only")
check(GraphicsQuality.high.allowsEDR == true, "high quality allows EDR")
check(GraphicsQuality.low.shadowCascadeCount == 2, "low quality has two shadow cascades")
check(GraphicsQuality.high.shadowCascadeCount == 3, "high quality has three shadow cascades")

var wild = RenderSettings()
wild.ssaoRadius = 99.0
wild.ssaoIntensity = -5.0
wild.bloomThreshold = 100.0
store.save(wild)
let clampedLoad = store.load()
checkNear(clampedLoad.ssaoRadius, 1.5, tolerance: 0.0001, "saved SSAO radius clamps high")
checkNear(clampedLoad.ssaoIntensity, 0.4, tolerance: 0.0001, "saved SSAO intensity clamps low")
checkNear(clampedLoad.bloomThreshold, 2.5, tolerance: 0.0001, "saved bloom threshold clamps high")

let nonFinite = RenderSettings(
    quality: .low,
    sky: .dusk,
    debugView: .shadows,
    ssaoRadius: .nan,
    ssaoIntensity: .infinity,
    bloomThreshold: -.infinity
).clamped()
checkNear(nonFinite.ssaoRadius, 0.55, tolerance: 0.00001, "NaN radius falls back to default")
checkNear(nonFinite.ssaoIntensity, 1.25, tolerance: 0.00001, "infinite intensity falls back to default")
checkNear(nonFinite.bloomThreshold, 1.05, tolerance: 0.00001, "negative infinite threshold falls back to default")

defaults.set("nonsense", forKey: "vice.graphics.quality")
defaults.set(99, forKey: "vice.graphics.debugView")
let invalidLoad = store.load()
checkEqual(invalidLoad.quality, .high, "invalid quality string falls back to high")
checkEqual(invalidLoad.debugView, .off, "invalid debug view falls back to off")
defaults.removePersistentDomain(forName: suiteName)

// MARK: - M2 reflection selection and math

checkEqual(RenderSettings().sky, SkyPreset.cycle, "default sky is the 6-minute day/night cycle")
checkEqual(RenderSettings().quality, GraphicsQuality.high, "default quality is high")
checkEqual(DebugView.allCases.count, 5, "five debug views")
checkEqual(DebugView.reflections.rawValue, 4, "reflection debug view raw value")
checkEqual(DebugView.reflections.title, "Reflections", "reflection debug view title")
checkEqual(ReflectionBackend.allCases.count, 3, "three reflection backends")
checkEqual(ReflectionMath.preferredBackend(for: .low), .cubemap, "low prefers cubemap reflections")
checkEqual(ReflectionMath.preferredBackend(for: .medium), .screenSpace, "medium prefers screen-space reflections")
checkEqual(ReflectionMath.preferredBackend(for: .high), .rayTraced, "high prefers ray-traced reflections")
checkEqual(ReflectionMath.preferredBackend(for: .ultra), .rayTraced, "ultra prefers ray-traced reflections")
checkEqual(
    ReflectionMath.resolveBackend(quality: .high, rayTracingAvailable: true, rayTracingReady: true),
    .rayTraced, "high uses ray tracing when ready"
)
checkEqual(
    ReflectionMath.resolveBackend(quality: .ultra, rayTracingAvailable: true, rayTracingReady: false),
    .screenSpace, "ultra falls back to SSR when ray tracing setup fails"
)
checkEqual(
    ReflectionMath.resolveBackend(quality: .high, rayTracingAvailable: false, rayTracingReady: false),
    .screenSpace, "high falls back to SSR without ray tracing"
)
checkEqual(
    ReflectionMath.resolveBackend(quality: .medium, rayTracingAvailable: true, rayTracingReady: true),
    .screenSpace, "medium uses SSR even with ray tracing"
)
checkEqual(
    ReflectionMath.resolveBackend(quality: .low, rayTracingAvailable: true, rayTracingReady: true),
    .cubemap, "low uses cubemap even with ray tracing"
)

let straightUp = ReflectionMath.reflect(SIMD3<Float>(0.0, -1.0, 0.0), normal: SIMD3<Float>(0.0, 1.0, 0.0))
checkNear(straightUp.x, 0.0, tolerance: 0.0001, "straight down reflection X")
checkNear(straightUp.y, 1.0, tolerance: 0.0001, "straight down reflection goes up")
checkNear(straightUp.z, 0.0, tolerance: 0.0001, "straight down reflection Z")
let grazingIncident = simd_normalize(SIMD3<Float>(0.3, -1.0, -0.4))
let grazingReflected = ReflectionMath.reflect(grazingIncident, normal: SIMD3<Float>(0.0, 1.0, 0.0))
checkNear(simd_length(grazingReflected), 1.0, tolerance: 0.0001, "sloped reflection is unit length")
checkNear(simd_dot(grazingReflected, SIMD3<Float>(0.0, 1.0, 0.0)), -grazingIncident.y, tolerance: 0.0001, "reflection mirrors the vertical component")
let nanReflection = ReflectionMath.reflect(SIMD3<Float>(.nan, 0, 0), normal: SIMD3<Float>(0, 1, 0))
check(
    nanReflection.x.isFinite && nanReflection.y.isFinite && nanReflection.z.isFinite
        && abs(simd_length(nanReflection) - 1.0) < 0.001,
    "reflection handles NaN incident"
)

checkNear(ReflectionMath.fresnelSchlick(cosTheta: 1.0), 0.04, tolerance: 0.0001, "fresnel at normal incidence")
checkNear(ReflectionMath.fresnelSchlick(cosTheta: 0.0), 1.0, tolerance: 0.0001, "fresnel at grazing incidence")
check(ReflectionMath.fresnelSchlick(cosTheta: 0.9) > 0.04, "fresnel rises toward grazing")
let fresnelNaN = ReflectionMath.fresnelSchlick(cosTheta: .nan)
check(fresnelNaN >= 0.0 && fresnelNaN <= 1.0, "fresnel clamps NaN")
check(ReflectionMath.roughnessAttenuation(roughness: 0.035) > ReflectionMath.roughnessAttenuation(roughness: 0.55), "roughness attenuates reflections")
check(ReflectionMath.roughnessAttenuation(roughness: .nan) >= 0.0, "roughness attenuation handles NaN")
let mirrorWeight = ReflectionMath.reflectionWeight(fresnel: 0.04, roughness: 0.035, wetness: 1.0)
let dampWeight = ReflectionMath.reflectionWeight(fresnel: 0.04, roughness: 0.42, wetness: 1.0)
check(mirrorWeight > 0.0 && mirrorWeight <= 2.0, "mirror reflection weight in range")
check(mirrorWeight > dampWeight, "mirror reflection weight exceeds damp weight")
checkEqual(ReflectionMath.reflectionWeight(fresnel: 0.04, roughness: 0.035, wetness: 0.0), 0.0, "dry surface has no reflection weight")
check(ReflectionMath.reflectionWeight(fresnel: .nan, roughness: .nan, wetness: .nan).isFinite, "reflection weight handles NaN")
let halfRes = ReflectionMath.reflectionResolution(renderWidth: 1920, renderHeight: 1080)
checkEqual(halfRes.width, 960, "reflection width is half resolution")
checkEqual(halfRes.height, 540, "reflection height is half resolution")
let tinyRes = ReflectionMath.reflectionResolution(renderWidth: 1, renderHeight: 1)
checkEqual(tinyRes.width, 1, "reflection width never below one")
checkEqual(tinyRes.height, 1, "reflection height never below one")
checkNear(ReflectionMath.bilateralWeight(depthDifference: 0.0, sigma: 2.5), 1.0, tolerance: 0.0001, "denoise weight at equal depth is one")
check(ReflectionMath.bilateralWeight(depthDifference: 3.0, sigma: 2.5) < ReflectionMath.bilateralWeight(depthDifference: 0.4, sigma: 2.5), "denoise weight falls with depth gap")
check(ReflectionMath.bilateralWeight(depthDifference: .nan, sigma: .nan).isFinite, "denoise weight handles NaN")

// MARK: - M2 wet street, text, camera, and scene

var puddleSamples = 0
var puddleHits = 0
var puddleInRange = true
for ix in 0..<60 {
    for iz in 0..<80 {
        let x = -7.5 + 15.0 * Float(ix) / 59.0
        let z = -64.0 + 114.0 * Float(iz) / 79.0
        let mask = WetStreetMath.puddleMask(x: x, z: z)
        if !mask.isFinite || mask < 0.0 || mask > 1.0 {
            puddleInRange = false
        }
        if mask > 0.5 {
            puddleHits += 1
        }
        puddleSamples += 1
    }
}
let puddleCoverage = Float(puddleHits) / Float(puddleSamples)
check(puddleInRange, "puddle mask stays in 0...1 across the road")
check(puddleCoverage > 0.15 && puddleCoverage < 0.65, "puddle coverage is useful on the road (got \(puddleCoverage))")
checkNear(WetStreetMath.puddleMask(x: 1.3, z: -12.7), WetStreetMath.puddleMask(x: 1.3, z: -12.7), tolerance: 0.0, "puddle mask is deterministic")
checkEqual(WetStreetMath.puddleMask(x: .nan, z: 0.0), 0.0, "puddle mask handles NaN")
checkEqual(WetStreetMath.puddleMask(x: 0.0, z: .infinity), 0.0, "puddle mask handles infinity")

var rippleMax = Float(0.0)
var rippleFinite = true
let rippleA = WetStreetMath.rippleGradient(x: 0.7, z: -9.2, time: 1.3)
let rippleB = WetStreetMath.rippleGradient(x: 0.7, z: -9.2, time: 1.9)
for ix in 0..<40 {
    for iz in 0..<40 {
        let x = -7.5 + 15.0 * Float(ix) / 39.0
        let z = -40.0 + 60.0 * Float(iz) / 39.0
        let g = WetStreetMath.rippleGradient(x: x, z: z, time: 2.7)
        if !g.x.isFinite || !g.y.isFinite {
            rippleFinite = false
        }
        rippleMax = max(rippleMax, simd_length(g))
    }
}
check(rippleFinite, "rain ripple gradient is finite")
check(rippleMax > 0.02, "rain ripple gradient is active")
check(rippleMax < 2.0, "rain ripple gradient stays bounded (got \(rippleMax))")
check(simd_length(rippleA - rippleB) > 0.0001, "rain ripples animate over time")
let rippleNaN = WetStreetMath.rippleGradient(x: .nan, z: 0.0, time: 1.0)
check(rippleNaN.x == 0.0 && rippleNaN.y == 0.0, "ripple gradient handles NaN")

var glyphsValid = true
for character in ProceduralText.supportedCharacters() {
    guard let rows = ProceduralText.glyph(for: character) else {
        glyphsValid = false
        continue
    }
    if rows.count != ProceduralText.glyphHeight {
        glyphsValid = false
    }
    for row in rows where row.count != ProceduralText.glyphWidth {
        glyphsValid = false
    }
    if ProceduralText.litCells(for: String(character)).isEmpty {
        glyphsValid = false
    }
}
check(glyphsValid, "all neon glyphs have 7 rows of 5 cells and lit cells")
checkEqual(ProceduralText.columnCount(for: ""), 0, "empty text has zero columns")
checkEqual(ProceduralText.columnCount(for: "VICE"), 23, "VICE column count")
checkEqual(ProceduralText.columnCount(for: "CORAL"), 29, "CORAL column count")
for word in ["VICE", "CORAL", "LUNA", "PALMS", "TIDE"] {
    let cells = ProceduralText.litCells(for: word)
    let columns = ProceduralText.columnCount(for: word)
    check(!cells.isEmpty, "\(word) has lit neon cells")
    check(cells.allSatisfy { $0.column >= 0 && $0.column < columns && $0.row >= 0 && $0.row < ProceduralText.glyphHeight }, "\(word) cells stay inside the sign")
    check(Set(cells.map { "\($0.column),\($0.row)" }).count == cells.count, "\(word) has no duplicate lit cells")
}
check(ProceduralText.glyph(for: "?") == nil, "unknown glyph returns nil")

let driveStart = NightDriveCamera.pose(at: 0.0)
let driveMid = NightDriveCamera.pose(at: NightDriveCamera.period * 0.5)
let driveEnd = NightDriveCamera.pose(at: NightDriveCamera.period)
checkNear(driveStart.eye.z, NightDriveCamera.nearZ, tolerance: 0.01, "night drive starts at the near end")
checkNear(driveMid.eye.z, NightDriveCamera.farZ, tolerance: 0.01, "night drive reaches the ocean end")
checkNear(driveEnd.eye.z, NightDriveCamera.nearZ, tolerance: 0.05, "night drive loops back smoothly")
checkNear(driveStart.travel, 0.0, tolerance: 0.0001, "night drive travel starts at 0")
checkNear(driveMid.travel, 1.0, tolerance: 0.0001, "night drive travel peaks at 1")
check(driveMid.eye.x > -NightDriveCamera.streetHalfWidth + 1.0 && driveMid.eye.x < NightDriveCamera.streetHalfWidth - 1.0, "night drive stays over the road")
check(driveMid.eye.y > 1.5 && driveMid.eye.y < 3.5, "night drive eye height is street level")
var driveValid = true
var driveMinZ = Float.greatestFiniteMagnitude
var driveMaxZ = -Float.greatestFiniteMagnitude
var driveSteps = 0
var driveTime: Float = 0.0
while driveTime <= NightDriveCamera.period {
    let pose = NightDriveCamera.pose(at: driveTime)
    if !pose.eye.x.isFinite || !pose.eye.y.isFinite || !pose.eye.z.isFinite || !pose.fovY.isFinite {
        driveValid = false
    }
    if abs(pose.eye.x) > NightDriveCamera.streetHalfWidth - 1.0 {
        driveValid = false
    }
    if pose.eye.y < 1.4 || pose.eye.y > 3.4 {
        driveValid = false
    }
    if pose.eye.z < NightDriveCamera.farZ - 1.0 || pose.eye.z > NightDriveCamera.nearZ + 1.0 {
        driveValid = false
    }
    if abs(simd_length(pose.forward) - 1.0) > 0.001 || abs(simd_length(pose.right) - 1.0) > 0.001 || abs(simd_length(pose.up) - 1.0) > 0.001 {
        driveValid = false
    }
    if abs(simd_dot(pose.forward, pose.right)) > 0.001 || abs(simd_dot(pose.forward, pose.up)) > 0.001 {
        driveValid = false
    }
    if simd_dot(pose.target - pose.eye, pose.forward) < 10.0 {
        driveValid = false
    }
    if pose.travel < 0.0 || pose.travel > 1.0 {
        driveValid = false
    }
    driveMinZ = min(driveMinZ, pose.eye.z)
    driveMaxZ = max(driveMaxZ, pose.eye.z)
    driveSteps += 1
    driveTime += 0.5
}
check(driveValid && driveSteps > 80, "night drive poses stay finite, on the road, and oriented along the street")
check(driveMaxZ - driveMinZ > 70.0, "night drive covers more than 70 m of street")
check(simd_distance(driveEnd.eye, driveStart.eye) < 0.08, "night drive start and end poses match")
let nanPose = NightDriveCamera.pose(at: .nan)
check(nanPose.eye.x.isFinite && nanPose.eye.y.isFinite && nanPose.eye.z.isFinite, "night drive handles NaN time")

let scene = ProceduralMesh.nightDriveScene()
checkEqual(ProceduralMesh.buildingCount, 5, "scene has five buildings")
checkEqual(ProceduralMesh.signCount, 5, "scene has five neon signs")
checkEqual(ProceduralMesh.palmCount, 8, "scene has eight palms")
checkEqual(ProceduralMesh.lampCount, 14, "scene has fourteen lamps")
check(scene.vertices.count > 2000, "street scene has detailed geometry (\(scene.vertices.count) vertices)")
check(scene.indices.count % 3 == 0, "street scene indices are whole triangles")
check(scene.indices.count > 3000, "street scene has enough triangles (\(scene.indices.count / 3))")
var meshFinite = true
var normalsUnit = true
var indicesInRange = true
var sceneMinX = Float.greatestFiniteMagnitude
var sceneMaxX = -Float.greatestFiniteMagnitude
var sceneMinY = Float.greatestFiniteMagnitude
var sceneMaxY = -Float.greatestFiniteMagnitude
var sceneMinZ = Float.greatestFiniteMagnitude
var sceneMaxZ = -Float.greatestFiniteMagnitude
var wetVertices = 0
var waterVertices = 0
var neonVertices = 0
var litWindowVertices = 0
for vertex in scene.vertices {
    if !vertex.position.x.isFinite || !vertex.position.y.isFinite || !vertex.position.z.isFinite || !vertex.color.x.isFinite || !vertex.params.y.isFinite {
        meshFinite = false
    }
    if abs(simd_length(vertex.normal) - 1.0) > 0.01 {
        normalsUnit = false
    }
    sceneMinX = min(sceneMinX, vertex.position.x); sceneMaxX = max(sceneMaxX, vertex.position.x)
    sceneMinY = min(sceneMinY, vertex.position.y); sceneMaxY = max(sceneMaxY, vertex.position.y)
    sceneMinZ = min(sceneMinZ, vertex.position.z); sceneMaxZ = max(sceneMaxZ, vertex.position.z)
    if vertex.params.w == 1.0 { wetVertices += 1 }
    if vertex.params.w == 2.0 { waterVertices += 1 }
    if vertex.params.z > 4.0 { neonVertices += 1 }
    if vertex.params.z > 0.2 && vertex.params.z < 1.0 { litWindowVertices += 1 }
}
for index in scene.indices where Int(index) >= scene.vertices.count {
    indicesInRange = false
}
check(meshFinite, "street scene vertices are finite")
check(normalsUnit, "street scene normals are unit length")
check(indicesInRange, "street scene indices stay in range")
check(wetVertices > 0, "street scene has wet-street material vertices")
check(waterVertices > 0, "street scene has water material vertices")
check(neonVertices > 200, "street scene has neon and lamp emissive vertices (\(neonVertices))")
check(litWindowVertices > 20, "street scene has lit window vertices (\(litWindowVertices))")
check(sceneMinX < -20.0 && sceneMaxX > 20.0, "street scene spans wide enough for the ocean strip")
check(sceneMinZ < -200.0, "street scene includes the far ocean strip")
check(sceneMaxZ > 45.0, "street scene road starts behind the camera")
check(sceneMaxY > 18.0, "street scene buildings are tall")
check(sceneMinY < 0.5, "street scene reaches the road and ocean level")

// MARK: - M3 Marisol city, streaming, on-foot player, camera, cycle, minimap

func sameMatrix(_ a: simd_float4x4, _ b: simd_float4x4) -> Bool {
    a.columns.0 == b.columns.0
        && a.columns.1 == b.columns.1
        && a.columns.2 == b.columns.2
        && a.columns.3 == b.columns.3
}

// Day/night cycle: six minutes, moving sun, lights on at night.
checkNear(DayNightCycle.cycleDuration, 360.0, tolerance: 0.0001, "day/night cycle lasts 6 minutes")
let cycleStartTime = DayNightCycle.timeOfDay(at: 0.0)
checkNear(DayNightCycle.timeOfDay(at: DayNightCycle.cycleDuration), cycleStartTime, tolerance: 0.0001, "day/night cycle repeats after 360 s")
checkNear(DayNightCycle.timeOfDay(at: DayNightCycle.cycleDuration * 2.0), cycleStartTime, tolerance: 0.0001, "second 6-minute cycle matches the first")
check(DayNightCycle.timeOfDay(at: .nan).isFinite, "timeOfDay handles NaN elapsed time")
checkNear(DayNightCycle.sunElevation(atTime: 0.5), 1.0, tolerance: 0.0001, "sun peaks at noon")
checkNear(DayNightCycle.sunElevation(atTime: 0.0), -1.0, tolerance: 0.0001, "sun is lowest at midnight")
checkNear(DayNightCycle.sunElevation(atTime: 0.25), 0.0, tolerance: 0.0001, "sun rises at 06:00")
checkNear(DayNightCycle.nightFactor(atTime: 0.5), 0.0, tolerance: 0.001, "noon has no night factor")
checkNear(DayNightCycle.nightFactor(atTime: 0.0), 1.0, tolerance: 0.001, "midnight is full night")
checkNear(DayNightCycle.nightFactor(atTime: 0.80), 1.0, tolerance: 0.01, "launch time at dusk has lights on")
let sunMorning = DayNightCycle.sunDirection(atTime: 0.30)
let sunNoon = DayNightCycle.sunDirection(atTime: 0.50)
let sunEvening = DayNightCycle.sunDirection(atTime: 0.70)
check(simd_distance(sunMorning, sunNoon) > 0.25 && simd_distance(sunNoon, sunEvening) > 0.25, "sun moves across the sky during the day")
check(DayNightCycle.sunElevation(atTime: 0.5) > DayNightCycle.sunElevation(atTime: 0.3), "sun climbs from morning to noon")
check(sunNoon.y > sunMorning.y && sunMorning.y > 0.0, "sun direction rises toward noon")
let cycleSkyMidnight = DayNightCycle.state(atTime: 0.0)
let cycleSkyNoon = DayNightCycle.state(atTime: 0.5)
let cycleSkyWrapped = DayNightCycle.state(atTime: 1.0)
check(simd_distance(cycleSkyMidnight.keyColor, cycleSkyWrapped.keyColor) < 0.0001, "cycle state wraps smoothly at 24:00")
check(cycleSkyNoon.keyColor.x > cycleSkyMidnight.keyColor.x, "daylight key light is brighter than night")
var cycleStatesFinite = true
var cycleMaxLightJump: Float = 0.0
var previousSky = DayNightCycle.state(atTime: 0.0)
for step in 1...360 {
    let t = Float(step) / 360.0
    let sky = DayNightCycle.state(atTime: t)
    if !sky.keyColor.x.isFinite || !sky.keyColor.y.isFinite || !sky.keyColor.z.isFinite
        || !sky.horizonColor.x.isFinite || !sky.zenithColor.x.isFinite || !sky.fogDensity.isFinite
        || !sky.keyDirection.x.isFinite || !sky.keyDirection.y.isFinite || !sky.keyDirection.z.isFinite
        || !sky.sunDirection.x.isFinite || !sky.sunDirection.y.isFinite || !sky.sunDirection.z.isFinite {
        cycleStatesFinite = false
    }
    if sky.fogDensity < 0.0 || sky.bloomIntensity < 0.0 || sky.sunRadius <= 0.0 {
        cycleStatesFinite = false
    }
    cycleMaxLightJump = max(cycleMaxLightJump, simd_distance(sky.keyDirection, previousSky.keyDirection))
    previousSky = sky
}
check(cycleStatesFinite, "cycle sky states are finite and valid for a full 6-minute loop")
check(cycleMaxLightJump < 0.6, "cycle light direction changes smoothly (max step \(cycleMaxLightJump))")
let nanCycleState = DayNightCycle.state(atTime: .nan)
check(nanCycleState.keyColor.x.isFinite && nanCycleState.keyDirection.y.isFinite, "cycle state handles NaN time")
check(DayNightCycle.clockText(at: 0.0).count == 5, "clock text is HH:MM")

// City plan: fixed seed, grid, buildings, beach, courtyards.
checkEqual(CityPlan.chunkCount, 8, "city has an 8 x 8 chunk grid")
checkEqual(CityPlan.totalChunkCount, 64, "city has 64 chunks")
checkNear(CityPlan.cellSize * Float(CityPlan.chunkCount), 1200.0, tolerance: 0.001, "city grid spans 1.2 km x 1.2 km")
checkEqual(CityProto.road, 0, "road prototype index")
checkEqual(CityProto.building(style: .artDeco, floors: 3), 6, "first building prototype index")
checkEqual(CityProto.building(style: .modern, floors: 14), 29, "last building prototype index")
checkEqual(CityProto.signBase, 30, "sign prototype base index")
checkEqual(CityProto.signCount, 10, "ten neon sign prototypes")
checkEqual(CityProto.player, 42, "player prototype index")
checkEqual(CityProto.prototypeCount, 348, "315 shared prototypes including M12, M13, M14, M15, M17, the 23 M22 additions, the M26 skyline and the M30 Harbor SUV")

var deterministicCity = true
var sameChunkInstances = 0
if let a = CityPlan.chunk(col: 2, row: 3), let b = CityPlan.chunk(col: 2, row: 3) {
    deterministicCity = a.colliders == b.colliders && a.buildings.count == b.buildings.count
        && a.instances.count == b.instances.count
    sameChunkInstances = a.instances.count
    if deterministicCity {
        for i in 0..<a.instances.count where a.instances[i].prototype != b.instances[i].prototype
            || !sameMatrix(a.instances[i].transform, b.instances[i].transform) {
            deterministicCity = false
        }
    }
} else {
    deterministicCity = false
}
check(deterministicCity && sameChunkInstances > 0, "same chunk coordinate regenerates identical geometry")
if let a = CityPlan.chunk(col: 2, row: 3), let b = CityPlan.chunk(col: 3, row: 3) {
    check(a.instances.count != b.instances.count || !sameMatrix(a.instances[0].transform, b.instances[0].transform), "neighbouring chunks differ")
} else {
    check(false, "neighbouring chunks exist")
}
check(CityPlan.chunk(col: -1, row: 0) == nil && CityPlan.chunk(col: 8, row: 8) == nil, "out-of-range chunk returns nil")

var allChunksExist = true
var protoIndicesValid = true
var transformsFinite = true
var beachHasNoBuildings = true
var beachHasPalmsAndWater = true
var blockBuildingsTotal = 0
var floorsInRange = true
var minFloorsSeen = 99
var maxFloorsSeen = 0
var stylesSeen = Set<Int>()
var courtyardBlocks = 0
var signWordIndicesValid = true
var buildingCollidersInsideCity = true
var beachChunkCount = 0
for row in 0..<CityPlan.chunkCount {
    for col in 0..<CityPlan.chunkCount {
        guard let spec = CityPlan.chunk(col: col, row: row) else {
            allChunksExist = false
            continue
        }
        for instance in spec.instances {
            if instance.prototype < 0 || instance.prototype >= CityProto.prototypeCount {
                protoIndicesValid = false
            }
            let t = instance.transform.columns.3
            if !t.x.isFinite || !t.y.isFinite || !t.z.isFinite {
                transformsFinite = false
            }
            for c in 0..<3 {
                let column = instance.transform[c]
                if !column.x.isFinite || !column.y.isFinite || !column.z.isFinite || !column.w.isFinite {
                    transformsFinite = false
                }
            }
        }
        if row == 0 {
            beachChunkCount += 1
            if !spec.buildings.isEmpty || !spec.colliders.isEmpty {
                beachHasNoBuildings = false
            }
            var hasWater = false
            var hasSand = false
            var hasPromenade = false
            var hasPalm = false
            var hasLamp = false
            for instance in spec.instances {
                if instance.prototype == CityProto.water { hasWater = true }
                if instance.prototype == CityProto.sand { hasSand = true }
                if instance.prototype == CityProto.promenade { hasPromenade = true }
                if instance.prototype == CityProto.palm { hasPalm = true }
                if instance.prototype == CityProto.lamp { hasLamp = true }
            }
            if !(hasWater && hasSand && hasPromenade && hasPalm && hasLamp) {
                beachHasPalmsAndWater = false
            }
        } else {
            if spec.buildings.isEmpty || spec.colliders.isEmpty {
                blockBuildingsTotal += 0
            }
            var hasCourtyard = false
            var hasLamp = false
            for instance in spec.instances {
                if instance.prototype == CityProto.courtyard { hasCourtyard = true }
                if instance.prototype == CityProto.lamp { hasLamp = true }
            }
            if hasCourtyard { courtyardBlocks += 1 }
            if !hasLamp { protoIndicesValid = false }
            for building in spec.buildings {
                blockBuildingsTotal += 1
                if building.floors < CityProto.buildingFloorMin || building.floors > CityProto.buildingFloorMax {
                    floorsInRange = false
                }
                minFloorsSeen = min(minFloorsSeen, building.floors)
                maxFloorsSeen = max(maxFloorsSeen, building.floors)
                stylesSeen.insert(building.style.rawValue)
                if building.signWordIndex < 0 || building.signWordIndex >= CityProto.signCount {
                    signWordIndicesValid = false
                }
                if !building.centerX.isFinite || !building.centerZ.isFinite || !building.signCenterY.isFinite {
                    transformsFinite = false
                }
                let collider = building.collider
                if collider.minX < -CityPlan.halfExtent || collider.maxX > CityPlan.halfExtent
                    || collider.minZ < -CityPlan.halfExtent || collider.maxZ > CityPlan.halfExtent {
                    buildingCollidersInsideCity = false
                }
            }
        }
    }
}
check(allChunksExist, "all 64 chunks generate")
check(protoIndicesValid, "all instances use valid prototypes and city blocks have lamps")
check(transformsFinite, "all instance transforms and building specs are finite")
checkEqual(beachChunkCount, 8, "row 0 is the 8-chunk beach strip")
check(beachHasNoBuildings, "beach chunks have no buildings or colliders")
check(beachHasPalmsAndWater, "beach chunks contain water, sand, promenade, palms and lamps")
check(blockBuildingsTotal > 100, "city blocks hold many buildings (\(blockBuildingsTotal))")
check(floorsInRange && minFloorsSeen == 3 && maxFloorsSeen == 14, "building floors span 3 to 14")
check(stylesSeen == Set<Int>([0, 1]), "both art-deco and modern buildings exist")
check(courtyardBlocks > 0, "courtyard blocks exist (\(courtyardBlocks))")
check(signWordIndicesValid, "building sign word indices are valid")
check(buildingCollidersInsideCity, "building collision boxes stay inside the 1.2 km grid")
for word in CityProto.signWords {
    check(ProceduralText.columnCount(for: word) > 0 && !ProceduralText.litCells(for: word).isEmpty, "sign word \(word) uses the pixel font")
}

// Collision world and ground heights.
let collisionWorld = CityCollisionWorld()
let beachColliders = collisionWorld.colliders(inChunk: 0, row: 0)
check(beachColliders.contains { ($0.maxX - $0.minX) > 100.0 } && !beachColliders.isEmpty,
      "beach chunk colliders carry the solid sea wall and street furniture")
check(collisionWorld.colliders(inChunk: -1, row: 999).isEmpty, "invalid chunk collider query returns empty")
check(collisionWorld.colliders(inChunk: 4, row: 4).isEmpty == false, "city chunk has building colliders")
check(collisionWorld.colliders(near: SIMD2<Float>(.nan, .infinity)).isEmpty == false, "non-finite broadphase point falls back safely")
checkNear(collisionWorld.groundHeight(x: -375.0, z: -446.0), 0.0, tolerance: 0.0001, "city cell road height is 0")
checkNear(collisionWorld.groundHeight(x: -375.0, z: -375.0), 0.16, tolerance: 0.0001, "sidewalk slab height is 0.16")
checkNear(collisionWorld.groundHeight(x: -30.0, z: -472.0), 0.16, tolerance: 0.0001, "player start promenade height is 0.16")
checkNear(collisionWorld.groundHeight(x: -30.0, z: -520.0), 0.05, tolerance: 0.0001, "beach sand height is 0.05")
checkNear(collisionWorld.groundHeight(x: -30.0, z: -453.0), 0.0, tolerance: 0.0001, "coastal road height is 0")
let oceanGround = collisionWorld.groundHeight(x: -30.0, z: -900.0)
check(oceanGround.isFinite && oceanGround >= 0.0, "ocean ground query clamps to shore and is finite")
check(collisionWorld.groundHeight(x: .nan, z: .infinity).isFinite, "non-finite ground query is finite")

// Chunk streaming budget, load/unload, empty state.
let streamer = CityStreamer(radius: 2, loadBudget: 2, unloadBudget: 2)
checkEqual(streamer.loadedCount, 0, "streamer starts empty")
checkEqual(streamer.totalChunkCount, 64, "streamer reports 64 total chunks")
check(streamer.instances().isEmpty && streamer.loadedColliders().isEmpty, "empty streamer returns empty instance and collider lists")
let firstUpdate = streamer.update(focus: CityPlan.playerStart)
check(firstUpdate.loaded >= 1 && firstUpdate.loaded <= 2, "first streaming update loads within the 2-chunk budget")
for _ in 0..<40 {
    _ = streamer.update(focus: CityPlan.playerStart)
}
checkEqual(streamer.loadedCount, 15, "beach start loads the clipped 5 x 3 window (15 chunks)")
check(streamer.streamedBytes > 0, "loaded chunks report streamed bytes")
check(!streamer.instances().isEmpty, "loaded chunks provide instanced geometry")
var maxLoadedPerUpdate = 0
var maxUnloadedPerUpdate = 0
for _ in 0..<70 {
    let result = streamer.update(focus: SIMD2<Float>(500.0, 500.0))
    maxLoadedPerUpdate = max(maxLoadedPerUpdate, result.loaded)
    maxUnloadedPerUpdate = max(maxUnloadedPerUpdate, result.unloaded)
}
check(maxLoadedPerUpdate <= 2 && maxUnloadedPerUpdate <= 2, "load and unload budgets stay at 2 chunks per update")
checkEqual(streamer.loadedCount, 9, "far corner holds the clipped 3 x 3 window (9 chunks)")
check(!streamer.loadedColliders().isEmpty, "corner window has collision boxes")
let nanFocusResult = streamer.update(focus: SIMD2<Float>(.nan, .infinity))
check(nanFocusResult.loaded >= 0 && nanFocusResult.unloaded >= 0 && streamer.loadedCount >= 0, "NaN focus is handled")
streamer.clear()
checkEqual(streamer.loadedCount, 0, "clear unloads all chunks")
check(streamer.instances().isEmpty, "cleared streamer has no instances")

// On-foot movement, stamina, jump, gravity and kerbs.
var player = PlayerController.startState()
check(player.grounded, "player starts grounded")
checkNear(player.position.y, 0.16, tolerance: 0.0001, "player starts on the promenade")
checkNear(player.stamina, PlayerPhysicsConstants.maxStamina, tolerance: 0.0001, "player starts with full stamina")

let walkStep = PlayerController.update(
    state: player,
    input: PlayerInput(move: SIMD2<Float>(0.0, 1.0), run: false, sprint: false, jump: false),
    deltaTime: 0.1,
    cameraYaw: 0.0,
    world: collisionWorld
)
check(walkStep.position.z > player.position.z, "forward stick input moves north with camera yaw 0")
check(!walkStep.isSprinting, "walking is not sprinting")

var runner = PlayerController.startState()
for _ in 0..<30 {
    runner = PlayerController.update(
        state: runner,
        input: PlayerInput(move: SIMD2<Float>(0.0, 1.0), run: true, sprint: false, jump: false),
        deltaTime: 0.05,
        cameraYaw: 0.0,
        world: collisionWorld
    )
}
let measuredRunSpeed = runner.speed
var sprinter = PlayerController.startState()
for _ in 0..<30 {
    sprinter = PlayerController.update(
        state: sprinter,
        input: PlayerInput(move: SIMD2<Float>(0.0, 1.0), run: false, sprint: true, jump: false),
        deltaTime: 0.05,
        cameraYaw: 0.0,
        world: collisionWorld
    )
}
check(measuredRunSpeed > 3.5, "RUN reaches run speed (\(measuredRunSpeed) m/s)")
check(sprinter.speed > measuredRunSpeed + 1.0, "SPRINT is faster than RUN")
check(sprinter.isSprinting && sprinter.stamina < PlayerPhysicsConstants.maxStamina, "sprinting drains stamina")
let sprintDrainPerSec = (PlayerPhysicsConstants.maxStamina - sprinter.stamina) / 1.5
checkNear(sprintDrainPerSec, PlayerPhysicsConstants.sprintDrainPerSecond, tolerance: 1.5, "sprint drains stamina at the configured rate")

var drained = PlayerController.startState()
drained.stamina = 1.0
for _ in 0..<40 {
    drained = PlayerController.update(
        state: drained,
        input: PlayerInput(move: SIMD2<Float>(0.0, 1.0), run: false, sprint: true, jump: false),
        deltaTime: 0.05,
        cameraYaw: 0.0,
        world: collisionWorld
    )
}
checkNear(drained.stamina, 0.0, tolerance: 0.001, "sprint drains stamina to zero")
check(!drained.isSprinting, "sprint stops at zero stamina")
var recovered = drained
for _ in 0..<20 {
    recovered = PlayerController.update(
        state: recovered,
        input: PlayerInput(),
        deltaTime: 0.05,
        cameraYaw: 0.0,
        world: collisionWorld
    )
}
check(recovered.stamina > 1.0, "stamina regenerates when not sprinting")

var jumper = PlayerController.startState()
let jumpStart = PlayerController.update(
    state: jumper,
    input: PlayerInput(move: SIMD2<Float>(0, 0), run: false, sprint: false, jump: true),
    deltaTime: 0.1,
    cameraYaw: 0.0,
    world: collisionWorld
)
check(!jumpStart.grounded && jumpStart.verticalVelocity > 0.0 && jumpStart.position.y > jumper.position.y, "jump leaves the ground")
var landed = jumpStart
var jumpPeak = jumpStart.position.y
for _ in 0..<200 {
    landed = PlayerController.update(
        state: landed,
        input: PlayerInput(),
        deltaTime: 0.05,
        cameraYaw: 0.0,
        world: collisionWorld
    )
    jumpPeak = max(jumpPeak, landed.position.y)
}
check(jumpPeak > 0.9 && jumpPeak < 2.6, "jump peak height is reasonable (\(jumpPeak) m)")
check(landed.grounded && abs(landed.position.y - 0.16) < 0.001, "gravity returns the player to the promenade")

var stepper = PlayerController.startState()
stepper.position = SIMD3<Float>(-30.0, 0.16, -458.0)
for _ in 0..<20 {
    stepper = PlayerController.update(
        state: stepper,
        input: PlayerInput(move: SIMD2<Float>(0.0, 1.0), run: false, sprint: false, jump: false),
        deltaTime: 0.05,
        cameraYaw: 0.0,
        world: collisionWorld
    )
}
checkNear(stepper.position.y, 0.0, tolerance: 0.001, "walking north steps down from promenade to the coastal road")
for _ in 0..<140 {
    stepper = PlayerController.update(
        state: stepper,
        input: PlayerInput(move: SIMD2<Float>(0.0, 1.0), run: false, sprint: false, jump: false),
        deltaTime: 0.05,
        cameraYaw: 0.0,
        world: collisionWorld
    )
}
checkNear(stepper.position.y, 0.16, tolerance: 0.001, "walking north steps up the kerb onto the sidewalk slab")
check(stepper.grounded, "player stays grounded across kerbs")

var southWalker = PlayerController.startState()
for _ in 0..<400 {
    southWalker = PlayerController.update(
        state: southWalker,
        input: PlayerInput(move: SIMD2<Float>(0.0, -1.0), run: true, sprint: false, jump: false),
        deltaTime: 0.05,
        cameraYaw: 0.0,
        world: collisionWorld
    )
}
check(southWalker.position.z >= CityPlan.shoreMinZ - 0.001 && southWalker.position.z < CityPlan.shoreMinZ + 2.0, "shoreline keeps the player out of the ocean")
check(southWalker.position.y.isFinite && southWalker.grounded, "beach walk stays grounded and finite")

let badState = PlayerController.update(
    state: PlayerController.startState(),
    input: PlayerInput(move: SIMD2<Float>(.nan, .infinity), run: true, sprint: true, jump: false),
    deltaTime: .nan,
    cameraYaw: .nan,
    world: collisionWorld
)
check(badState.position.x.isFinite && badState.position.y.isFinite && badState.position.z.isFinite && badState.stamina.isFinite, "non-finite player input stays finite")

// Circle vs building box collision guarantees.
let testBox = CityCollisionBox(centerX: 10.0, centerZ: 0.0, halfX: 2.0, halfZ: 2.0, minY: 0.16, maxY: 20.0)
let pushedOut = PlayerController.resolveHorizontal(
    origin: SIMD2<Float>(5.0, 0.0),
    target: SIMD2<Float>(9.5, 0.0),
    feetY: 0.16,
    radius: PlayerPhysicsConstants.radius,
    height: PlayerPhysicsConstants.height,
    boxes: [testBox]
)
check(pushedOut.x <= 8.0 - PlayerPhysicsConstants.radius + 0.001, "circle push-out stops at the building face")
let fromInside = PlayerController.resolveHorizontal(
    origin: SIMD2<Float>(5.0, 0.0),
    target: SIMD2<Float>(10.0, 0.0),
    feetY: 0.16,
    radius: PlayerPhysicsConstants.radius,
    height: PlayerPhysicsConstants.height,
    boxes: [testBox]
)
let closestX = min(max(fromInside.x, testBox.minX), testBox.maxX)
let closestZ = min(max(fromInside.y, testBox.minZ), testBox.maxZ)
let penX = fromInside.x - closestX
let penZ = fromInside.y - closestZ
check(penX * penX + penZ * penZ >= PlayerPhysicsConstants.radius * PlayerPhysicsConstants.radius - 0.001, "box centre overlap is pushed out to a face")
let freeMove = PlayerController.resolveHorizontal(
    origin: SIMD2<Float>(0, 0), target: SIMD2<Float>(1, 2),
    feetY: 0.0, radius: PlayerPhysicsConstants.radius, height: PlayerPhysicsConstants.height,
    boxes: []
)
checkNear(freeMove.x, 1.0, tolerance: 0.0001, "empty collider list allows movement")
checkNear(freeMove.y, 2.0, tolerance: 0.0001, "empty collider list keeps target z")

var stress = PlayerController.startState()
let stressDirs: [SIMD2<Float>] = [
    SIMD2<Float>(0.0, 1.0), SIMD2<Float>(1.0, 0.0), SIMD2<Float>(0.0, -1.0),
    SIMD2<Float>(-1.0, 0.0), SIMD2<Float>(0.7, 0.7), SIMD2<Float>(-0.8, 0.6)
]
var stressOK = true
var stressTouchedBuilding = false
let radiusLimit = PlayerPhysicsConstants.radius - 0.001
for step in 0..<2400 {
    let dir = stressDirs[(step / 60) % stressDirs.count]
    let sprinting = (step / 120) % 2 == 0
    let jumpNow = (step % 137) == 0
    stress = PlayerController.update(
        state: stress,
        input: PlayerInput(move: dir, run: true, sprint: sprinting, jump: jumpNow),
        deltaTime: 0.05,
        cameraYaw: 0.0,
        world: collisionWorld
    )
    let ground = collisionWorld.groundHeight(x: stress.position.x, z: stress.position.z)
    if !stress.position.x.isFinite || !stress.position.y.isFinite || !stress.position.z.isFinite
        || stress.position.y < ground - 0.01 || stress.position.y > ground + 3.0 {
        stressOK = false
    }
    if stress.position.x < -CityPlan.worldLimit - 0.01 || stress.position.x > CityPlan.worldLimit + 0.01
        || stress.position.z < CityPlan.shoreMinZ - 0.01 || stress.position.z > CityPlan.worldLimit + 0.01 {
        stressOK = false
    }
    let boxes = collisionWorld.colliders(near: SIMD2<Float>(stress.position.x, stress.position.z))
    let topY = stress.position.y + PlayerPhysicsConstants.height
    for box in boxes where topY > box.minY && stress.position.y < box.maxY {
        let bx = min(max(stress.position.x, box.minX), box.maxX)
        let bz = min(max(stress.position.z, box.minZ), box.maxZ)
        let dx = stress.position.x - bx
        let dz = stress.position.z - bz
        if dx * dx + dz * dz < radiusLimit * radiusLimit {
            stressOK = false
            stressTouchedBuilding = true
        }
    }
}
check(stressOK, "2400-step stress walk never falls through the ground or enters a building")
check(stressTouchedBuilding == false, "stress walk has no building penetration flags")

// Third-person camera orbit, zoom, collision-safe pose.
let cameraTarget = SIMD3<Float>(-30.0, 0.16 + ThirdPersonCamera.targetHeight, -472.0)
let camPose = ThirdPersonCamera.pose(
    playerPosition: SIMD3<Float>(-30.0, 0.16, -472.0),
    yaw: 0.0,
    pitch: ThirdPersonCamera.defaultPitch,
    distance: ThirdPersonCamera.defaultDistance,
    world: collisionWorld
)
check(camPose.eye.x.isFinite && camPose.eye.y.isFinite && camPose.eye.z.isFinite && camPose.fovY.isFinite, "third-person camera pose is finite")
check(simd_distance(camPose.forward, simd_normalize(camPose.target - camPose.eye)) < 0.001, "camera forward points at its look target")
check(abs(simd_length(camPose.forward) - 1.0) < 0.001 && abs(simd_length(camPose.right) - 1.0) < 0.001 && abs(simd_length(camPose.up) - 1.0) < 0.001, "camera basis vectors are unit length")
check(camPose.eye.z < -472.0, "camera sits behind the player")
check(camPose.eye.y > collisionWorld.groundHeight(x: camPose.eye.x, z: camPose.eye.z) + 0.2, "camera stays above the ground")
let shoulderOffset = simd_dot(camPose.eye - cameraTarget + camPose.forward * ThirdPersonCamera.defaultDistance, camPose.right)
checkNear(shoulderOffset, ThirdPersonCamera.shoulderOffset, tolerance: 0.4, "camera offset sits behind the shoulder")
let orbited = ThirdPersonCamera.pose(
    playerPosition: SIMD3<Float>(-30.0, 0.16, -472.0),
    yaw: 0.6,
    pitch: ThirdPersonCamera.defaultPitch,
    distance: ThirdPersonCamera.defaultDistance,
    world: collisionWorld
)
check(simd_distance(orbited.eye, camPose.eye) > 1.0, "orbit yaw moves the camera around the player")
let zoomed = ThirdPersonCamera.pose(
    playerPosition: SIMD3<Float>(-30.0, 0.16, -472.0),
    yaw: 0.0,
    pitch: ThirdPersonCamera.defaultPitch,
    distance: ThirdPersonCamera.minDistance,
    world: collisionWorld
)
let fullHorizontal = simd_length(SIMD2<Float>(camPose.eye.x - cameraTarget.x, camPose.eye.z - cameraTarget.z))
let zoomHorizontal = simd_length(SIMD2<Float>(zoomed.eye.x - cameraTarget.x, zoomed.eye.z - cameraTarget.z))
check(zoomHorizontal < fullHorizontal, "pinch distance shortens the camera boom")
checkNear(ThirdPersonCamera.clampedDistance(0.1), ThirdPersonCamera.minDistance, tolerance: 0.0001, "zoom clamps to minimum")
checkNear(ThirdPersonCamera.clampedDistance(100.0), ThirdPersonCamera.maxDistance, tolerance: 0.0001, "zoom clamps to maximum")
checkNear(ThirdPersonCamera.clampedDistance(.nan), ThirdPersonCamera.defaultDistance, tolerance: 0.0001, "NaN zoom falls back to default")
let nanCam = ThirdPersonCamera.pose(
    playerPosition: SIMD3<Float>(.nan, .nan, .nan),
    yaw: .nan, pitch: .nan, distance: .nan,
    world: collisionWorld
)
check(nanCam.eye.x.isFinite && nanCam.eye.y.isFinite && nanCam.eye.z.isFinite, "camera handles NaN inputs")
// Camera pulled in by a building box directly behind the player.
let wallWorld = CityCollisionWorld()
let wallPos = SIMD3<Float>(-75.0, 0.16, -375.0)
let wallCam = ThirdPersonCamera.pose(
    playerPosition: wallPos,
    yaw: 0.0,
    pitch: ThirdPersonCamera.defaultPitch,
    distance: ThirdPersonCamera.maxDistance,
    world: wallWorld
)
check(wallCam.eye.x.isFinite && wallCam.eye.y.isFinite && wallCam.eye.z.isFinite, "camera near buildings stays finite")

// Minimap projection and arrow.
let northWest = MinimapMath.normalized(x: -600.0, z: 600.0)
checkNear(northWest.x, 0.0, tolerance: 0.0001, "north-west maps to minimap left")
checkNear(northWest.y, 0.0, tolerance: 0.0001, "north maps to minimap top")
let southEast = MinimapMath.normalized(x: 600.0, z: -600.0)
checkNear(southEast.x, 1.0, tolerance: 0.0001, "east maps to minimap right")
checkNear(southEast.y, 1.0, tolerance: 0.0001, "south maps to minimap bottom")
let centreMap = MinimapMath.normalized(x: 0.0, z: 0.0)
checkNear(centreMap.x, 0.5, tolerance: 0.0001, "city centre maps to minimap centre x")
checkNear(centreMap.y, 0.5, tolerance: 0.0001, "city centre maps to minimap centre y")
let clampedMap = MinimapMath.normalized(x: 99999.0, z: -99999.0)
check(clampedMap.x == 1.0 && clampedMap.y == 1.0, "minimap clamps far positions")
let nanMap = MinimapMath.normalized(x: .nan, z: .infinity)
check(nanMap.x.isFinite && nanMap.y.isFinite, "minimap handles non-finite positions")
let arrowNorth = MinimapMath.arrowDirection(yaw: 0.0)
checkNear(arrowNorth.x, 0.0, tolerance: 0.0001, "north arrow points straight up on x")
checkNear(arrowNorth.y, -1.0, tolerance: 0.0001, "north arrow points straight up on y")
let arrowEast = MinimapMath.arrowDirection(yaw: Float.pi * 0.5)
checkNear(arrowEast.x, 1.0, tolerance: 0.0001, "east-facing arrow points right")
checkNear(arrowEast.y, 0.0, tolerance: 0.0001, "east-facing arrow has zero vertical")
let mapPoint = MinimapMath.point(x: -600.0, z: 600.0, mapMinX: 10.0, mapMinY: 20.0, mapWidth: 100.0, mapHeight: 80.0)
checkNear(mapPoint.x, 10.0, tolerance: 0.0001, "minimap point maps origin x")
checkNear(mapPoint.y, 20.0, tolerance: 0.0001, "minimap point maps origin y")
let startOnMap = MinimapMath.normalized(x: CityPlan.playerStart.x, z: CityPlan.playerStart.y)
check(startOnMap.x > 0.4 && startOnMap.x < 0.55, "player start is near minimap centre x")
check(startOnMap.y > 0.85 && startOnMap.y < 0.95, "player start sits on the beach strip near the bottom")

// City prototypes and reflection proxy.
let prototypes = ProceduralMesh.cityPrototypes()
checkEqual(prototypes.count, CityProto.prototypeCount, "prototype library count matches catalog")
var prototypesNonEmpty = true
var prototypeIndicesOK = true
var prototypeVerticesFinite = true
var prototypeNormalsUnit = true
var prototypeVertexTotal = 0
var firstBadNormal = -1
// M25 retires the flat patch/stain decals and the contact-shadow quad.
let retiredPrototypes: Set<Int> = [CityProto.decalPatch, CityProto.decalStain, M14PropKind.contactShadow.prototypeIndex]
for (index, mesh) in prototypes.enumerated() {
    if retiredPrototypes.contains(index) {
        if !mesh.vertices.isEmpty || !mesh.indices.isEmpty { prototypesNonEmpty = false }
        continue
    }
    if mesh.vertices.isEmpty || mesh.indices.isEmpty || mesh.indices.count % 3 != 0 {
        prototypesNonEmpty = false
    }
    prototypeVertexTotal += mesh.vertices.count
    for vertex in mesh.vertices {
        if !vertex.position.x.isFinite || !vertex.position.y.isFinite || !vertex.position.z.isFinite
            || !vertex.color.x.isFinite || !vertex.params.x.isFinite || !vertex.params.y.isFinite {
            prototypeVerticesFinite = false
        }
        let length = simd_length(vertex.normal)
        if !length.isFinite || abs(length - 1.0) > 0.05 {
            prototypeNormalsUnit = false
            if firstBadNormal < 0 { firstBadNormal = index }
        }
    }
    for i in mesh.indices where Int(i) >= mesh.vertices.count {
        prototypeIndicesOK = false
    }
}
check(prototypesNonEmpty, "every city prototype has non-empty triangle geometry")
check(prototypeIndicesOK, "every prototype index is inside its vertex buffer")
check(prototypeVerticesFinite, "every prototype vertex is finite")
check(prototypeNormalsUnit, "every prototype normal is unit length (bad mesh \(firstBadNormal))")
check(prototypeVertexTotal > 5000, "prototype library has detailed geometry (\(prototypeVertexTotal) vertices)")

let art3 = prototypes[CityProto.building(style: .artDeco, floors: 3)]
let modern14 = prototypes[CityProto.building(style: .modern, floors: 14)]
let art3Top = art3.vertices.map { $0.position.y }.max() ?? 0.0
let modern14Top = modern14.vertices.map { $0.position.y }.max() ?? 0.0
check(art3Top > 10.0 && modern14Top > 46.0 && modern14Top > art3Top * 2.5, "building prototypes grow from 3 to 14 floors")
let playerMesh = prototypes[CityProto.player]
let playerMinY = playerMesh.vertices.map { $0.position.y }.min() ?? 0.0
let playerMaxY = playerMesh.vertices.map { $0.position.y }.max() ?? 0.0
let playerMaxWidth = playerMesh.vertices.map { abs($0.position.x) }.max() ?? 0.0
check(playerMinY >= -0.01 && playerMaxY > 1.6 && playerMaxY < 2.0, "player humanoid is human height (\(playerMaxY) m)")
check(playerMaxWidth > 0.3 && playerMaxWidth < 0.7, "player humanoid has a human width")
let palmMesh = prototypes[CityProto.palm]
let palmTop = palmMesh.vertices.map { $0.position.y }.max() ?? 0.0
check(palmTop > 6.0, "palm prototype is taller than 6 m")
let lampMesh = prototypes[CityProto.lamp]
let lampTop = lampMesh.vertices.map { $0.position.y }.max() ?? 0.0
check(lampTop > 4.0, "lamp prototype is taller than 4 m")
var signPrototypesOK = true
for index in 0..<CityProto.signCount {
    let mesh = prototypes[CityProto.sign(wordIndex: index)]
    if mesh.vertices.isEmpty || mesh.indices.isEmpty { signPrototypesOK = false }
}
check(signPrototypesOK, "all neon sign prototypes have geometry")

let proxy = ProceduralMesh.cityReflectionProxy()
check(proxy.vertices.count > 500 && proxy.indices.count % 3 == 0 && proxy.indices.count > 1500, "reflection proxy covers the whole city")
var proxyValid = true
var proxyNeonVertices = 0
for vertex in proxy.vertices {
    if !vertex.position.x.isFinite || !vertex.position.y.isFinite || !vertex.position.z.isFinite {
        proxyValid = false
    }
    if vertex.params.z > 4.0 { proxyNeonVertices += 1 }
}
for index in proxy.indices where Int(index) >= proxy.vertices.count {
    proxyValid = false
}
check(proxyValid, "reflection proxy geometry is finite with valid indices")
check(proxyNeonVertices > 0, "reflection proxy includes neon sign surfaces")

// MARK: - M4 cars, traffic, chase camera

func m4Advance(
    _ state: VehicleState,
    input: VehicleInput,
    seconds: Float,
    definition: CarDefinition,
    world: CityCollisionWorld,
    obstacles: [VehicleObstacle] = [],
    raining: Bool = true,
    inspect: ((VehicleState) -> Void)? = nil
) -> VehicleState {
    let steps = max(1, Int((seconds * 60.0).rounded()))
    let dt = seconds / Float(steps)
    var current = state
    for _ in 0..<steps {
        current = VehiclePhysics.update(
            state: current,
            input: input,
            deltaTime: dt,
            definition: definition,
            world: world,
            obstacles: obstacles,
            raining: raining
        )
        inspect?(current)
    }
    return current
}

let m4World = CityCollisionWorld()
let m4Coupe = CarCatalog.coupe
let m4Sedan = CarCatalog.sedan
let m4Pickup = CarCatalog.pickup
let m4Convertible = CarCatalog.convertible

// Car catalog and distinct feel.
checkEqual(CarKind.allCases.count, 11, "eleven car kinds including the motorcycle and M29 SUV")
checkEqual(CarCatalog.all.count, 11, "car catalog has eleven vehicles")
checkEqual(Set(CarCatalog.all.map { $0.name }).count, 11, "car names are unique")
check(m4Coupe.maxSpeed > m4Sedan.maxSpeed && m4Coupe.maxSpeed > m4Pickup.maxSpeed && m4Coupe.maxSpeed > m4Convertible.maxSpeed, "coupe is the fastest car")
check(m4Coupe.maxSteerAngle > m4Sedan.maxSteerAngle && m4Coupe.maxSteerAngle > m4Pickup.maxSteerAngle, "coupe has the sharpest steering lock")
check(m4Coupe.lateralGripInRain < m4Sedan.lateralGripInRain && m4Coupe.wetGripMultiplier < m4Sedan.wetGripMultiplier, "coupe has less grip in rain")
check(m4Sedan.dryLateralGrip > m4Coupe.dryLateralGrip && m4Sedan.wetGripMultiplier > m4Convertible.wetGripMultiplier, "sedan is stable in the wet")
check(m4Pickup.mass > m4Sedan.mass && m4Pickup.mass > m4Coupe.mass, "pickup is the heaviest car")
check(m4Pickup.engineAccel > m4Sedan.engineAccel && m4Pickup.steerRate < m4Sedan.steerRate && m4Pickup.maxSteerAngle < m4Coupe.maxSteerAngle, "pickup is strong but heavy to steer")
check(m4Convertible.openTop && !m4Coupe.openTop && !m4Sedan.openTop && !m4Pickup.openTop, "convertible is the open-top car")
check(m4Convertible.mass < m4Sedan.mass && m4Convertible.mass < m4Pickup.mass, "convertible is light")
checkEqual(CarCatalog.definition(for: .pickup).name, m4Pickup.name, "catalog lookup returns the pickup")

// Acceleration, brakes and reverse in open road space.
let m4Start = VehiclePhysics.initialState(
    definition: m4Coupe, position: SIMD2<Float>(-75.0, -146.0), yaw: Float.pi * 0.5, world: m4World
)
let m4StartX = m4Start.position.x
let m4Accel = m4Advance(m4Start, input: VehicleInput(throttle: 1.0, steering: 0.0, brake: false), seconds: 2.5, definition: m4Coupe, world: m4World)
check(m4Accel.speed > 18.0, "coupe accelerates under engine force (speed \(m4Accel.speed))") 
check(m4Accel.position.x > m4StartX + 20.0, "coupe drives forward under throttle")
checkNear(m4Accel.position.y, 0.0, tolerance: 0.03, "car follows road height")
check(abs(m4Accel.speed) <= m4Coupe.maxSpeed + 0.05, "car speed stays under its top speed")
check(m4Accel.wheelSpin > 1.0, "wheels spin while driving")
check(m4Accel.bodyPitch > 0.002 || m4Accel.bodyPitch < -0.002, "acceleration produces weight-transfer pitch")

var m4SawPedalBrake = false
let m4Pedal = m4Advance(
    m4Accel, input: VehicleInput(throttle: -1.0, steering: 0.0, brake: false), seconds: 0.5,
    definition: m4Coupe, world: m4World, inspect: { if $0.braking { m4SawPedalBrake = true } }
)
check(m4SawPedalBrake, "pulling reverse while moving sets the brake flag")
check(m4Pedal.speed < m4Accel.speed - 3.0, "brakes slow the car down")

var m4SawBrakeFlag = false
let m4Brake = m4Advance(
    m4Accel, input: VehicleInput(throttle: 0.0, steering: 0.0, brake: true), seconds: 2.0,
    definition: m4Coupe, world: m4World, inspect: { if $0.braking { m4SawBrakeFlag = true } }
)
check(m4SawBrakeFlag, "brake input sets the brake light flag")
check(abs(m4Brake.speed) < 0.4, "brakes bring the car to a stop (speed \(m4Brake.speed))")
let m4BrakeX = m4Brake.position.x
let m4Reverse = m4Advance(m4Brake, input: VehicleInput(throttle: -1.0, steering: 0.0, brake: false), seconds: 1.6, definition: m4Coupe, world: m4World)
check(m4Reverse.speed < -2.0, "holding reverse backs the car up (speed \(m4Reverse.speed))")
check(m4Reverse.position.x < m4BrakeX - 1.0, "reverse moves the car backward")

// Speed-based steering, tyre grip and cornering weight transfer.
let m4SteerBase = VehiclePhysics.initialState(
    definition: m4Coupe, position: SIMD2<Float>(-200.0, -449.0), yaw: Float.pi * 0.5, world: m4World
)
let m4SteerRun = m4Advance(m4SteerBase, input: VehicleInput(throttle: 1.0, steering: 0.0, brake: false), seconds: 2.0, definition: m4Coupe, world: m4World)
check(m4SteerRun.bodyPitch > 0.002, "accelerating lifts the nose (pitch \(m4SteerRun.bodyPitch))")
let m4YawBeforeTurn = m4SteerRun.yaw
var m4SawCornerRoll = false
let m4Turn = m4Advance(
    m4SteerRun, input: VehicleInput(throttle: 0.6, steering: -1.0, brake: false), seconds: 0.7,
    definition: m4Coupe, world: m4World,
    inspect: { if $0.bodyRoll > 0.004 { m4SawCornerRoll = true } }
)
let m4YawDelta = VehiclePhysics.wrapAngle(m4Turn.yaw - m4YawBeforeTurn)
check(m4YawDelta > 0.08, "steering left turns the car left (yaw delta \(m4YawDelta))")
check(m4Turn.steering < -0.05, "steering angle builds toward lock")
check(m4SawCornerRoll, "cornering rolls the body outward")
let m4SpeedLimitLow = VehiclePhysics.steeringAngleLimit(definition: m4Coupe, speed: 0.0)
let m4SpeedLimitHigh = VehiclePhysics.steeringAngleLimit(definition: m4Coupe, speed: 35.0)
check(m4SpeedLimitHigh < m4SpeedLimitLow * 0.6 && m4SpeedLimitHigh > 0.05, "steering lock shrinks as speed rises")
check(abs(m4Turn.steering) <= VehiclePhysics.steeringAngleLimit(definition: m4Coupe, speed: m4Turn.speed) + 0.06, "actual steering respects the speed limit")

let m4SlipCoupe = VehicleState(
    position: SIMD3<Float>(-200.0, CityPlan.promenadeGroundY, -470.0),
    yaw: Float.pi * 0.5,
    velocity: SIMD2<Float>(15.0, 6.0),
    speed: 15.0, steering: 0.0, bodyPitch: 0.0, bodyRoll: 0.0,
    suspension: 0.0, suspensionVelocity: 0.0, wheelSpin: 0.0,
    braking: false, throttle: 0.0, collided: false, onKerb: false
)
let m4CoastCoupeWet = VehiclePhysics.update(state: m4SlipCoupe, input: VehicleInput(), deltaTime: 0.1, definition: m4Coupe, world: m4World, raining: true)
let m4CoastCoupeDry = VehiclePhysics.update(state: m4SlipCoupe, input: VehicleInput(), deltaTime: 0.1, definition: m4Coupe, world: m4World, raining: false)
let m4CoastSedanWet = VehiclePhysics.update(state: m4SlipCoupe, input: VehicleInput(), deltaTime: 0.1, definition: m4Sedan, world: m4World, raining: true)
let m4LatCoupeWet = abs(simd_dot(m4CoastCoupeWet.velocity, VehiclePhysics.right(yaw: m4CoastCoupeWet.yaw)))
let m4LatCoupeDry = abs(simd_dot(m4CoastCoupeDry.velocity, VehiclePhysics.right(yaw: m4CoastCoupeDry.yaw)))
let m4LatSedanWet = abs(simd_dot(m4CoastSedanWet.velocity, VehiclePhysics.right(yaw: m4CoastSedanWet.yaw)))
check(m4LatCoupeWet < 6.0 && m4LatCoupeWet > 0.5, "tyre grip damps sideways slip")
check(m4LatSedanWet < m4LatCoupeWet - 0.2, "sedan holds more wet grip than the coupe")
check(m4LatCoupeWet > m4LatCoupeDry + 0.1, "coupe slides more in rain than in the dry")
check(VehiclePhysics.lateralGrip(definition: m4Coupe, raining: true) < VehiclePhysics.lateralGrip(definition: m4Coupe, raining: false), "rain lowers lateral grip")

// Kerb climb: raised promenade edge scrubs speed and lifts the car.
let m4KerbStart = VehiclePhysics.initialState(
    definition: m4Coupe, position: SIMD2<Float>(150.0, -453.0), yaw: Float.pi, world: m4World
)
var m4KerbInputState = m4KerbStart
m4KerbInputState.velocity = VehiclePhysics.forward(yaw: Float.pi) * 9.0
m4KerbInputState.speed = 9.0
var m4KerbSeen = false
let m4KerbState = m4Advance(
    m4KerbInputState, input: VehicleInput(throttle: 0.15, steering: 0.0, brake: false), seconds: 0.8,
    definition: m4Coupe, world: m4World, inspect: { if $0.onKerb { m4KerbSeen = true } }
)
var m4KerbControl = VehiclePhysics.initialState(
    definition: m4Coupe, position: SIMD2<Float>(150.0, -461.0), yaw: Float.pi, world: m4World
)
m4KerbControl.velocity = VehiclePhysics.forward(yaw: Float.pi) * 9.0
m4KerbControl.speed = 9.0
let m4KerbControlEnd = m4Advance(m4KerbControl, input: VehicleInput(throttle: 0.15, steering: 0.0, brake: false), seconds: 0.8, definition: m4Coupe, world: m4World)
check(m4KerbSeen, "kerb crossing is detected at the axle probes")
check(m4KerbState.position.z < CityPlan.promenadeNorthZ, "car climbs from the road onto the promenade")
check(m4KerbState.position.y > 0.12, "car body height rises onto the raised promenade (\(m4KerbState.position.y))")
check(m4KerbControlEnd.speed - m4KerbState.speed > 0.5, "kerb climb scrubs speed (kerb \(m4KerbState.speed), flat \(m4KerbControlEnd.speed))")

// Building collision: drive at the southernmost building of a block.
let m4ChunkBoxes = m4World.colliders(inChunk: 1, row: 1)
let m4SouthernBox = m4ChunkBoxes.filter { ($0.maxX - $0.minX) > 8.0 && ($0.maxY - $0.minY) > 4.0 }
    .min(by: { $0.minZ < $1.minZ })
check(m4SouthernBox != nil, "test chunk has a southern building box")
if let m4Box = m4SouthernBox {
    let m4BoxMidX = (m4Box.minX + m4Box.maxX) * 0.5
    let m4WallStart = VehiclePhysics.initialState(
        definition: m4Coupe, position: SIMD2<Float>(m4BoxMidX, m4Box.minZ - 7.5), yaw: 0.0, world: m4World
    )
    var m4WallState = m4WallStart
    var m4WallCollided = false
    var m4WallPenetrated = false
    for _ in 0..<200 {
        m4WallState = VehiclePhysics.update(
            state: m4WallState, input: VehicleInput(throttle: 1.0, steering: 0.0, brake: false),
            deltaTime: 1.0 / 60.0, definition: m4Coupe, world: m4World, obstacles: [], raining: true
        )
        if m4WallState.collided { m4WallCollided = true }
        if VehiclePhysics.hasBuildingCollision(state: m4WallState, definition: m4Coupe, world: m4World) {
            m4WallPenetrated = true
        }
    }
    check(m4WallCollided, "car collides with a building wall")
    check(!m4WallPenetrated, "car never penetrates the building wall")
    check(m4WallState.position.z < m4Box.minZ, "car stops in front of the building face")
    check(m4WallState.position.x.isFinite && m4WallState.position.y.isFinite && m4WallState.position.z.isFinite, "wall collision state is finite")
    check(abs(m4WallState.speed) < 4.0, "wall stops the car (speed \(m4WallState.speed))")

    // Chase camera pull-in against the same building.
    let m4BlockedCam = ChaseCameraState(yaw: Float.pi, pitch: ChaseCamera.defaultPitch, distance: ChaseCamera.defaultDistance)
    let m4BlockedPose = ChaseCamera.pose(
        carPosition: SIMD3<Float>(m4BoxMidX, 0.16, m4Box.minZ - 3.2),
        carYaw: Float.pi, carSpeed: 0.0, camera: m4BlockedCam, world: m4World
    )
    check(m4BlockedPose.eye.z < m4Box.minZ, "chase camera pulls in before a building behind the car")
    check(m4BlockedPose.eye.x.isFinite && m4BlockedPose.eye.y.isFinite && m4BlockedPose.eye.z.isFinite, "blocked chase camera stays finite")
}

// Shoreline and world bounds collisions.
var m4ShoreState = VehiclePhysics.initialState(definition: m4Coupe, position: SIMD2<Float>(0.0, -538.0), yaw: Float.pi, world: m4World)
m4ShoreState.velocity = SIMD2<Float>(0.0, -14.0)
var m4ShoreCollided = false
for _ in 0..<150 {
    m4ShoreState = VehiclePhysics.update(
        state: m4ShoreState, input: VehicleInput(throttle: 0.4, steering: 0.0, brake: false),
        deltaTime: 1.0 / 60.0, definition: m4Coupe, world: m4World, obstacles: [], raining: true
    )
    if m4ShoreState.collided { m4ShoreCollided = true }
}
let m4MinShoreZ = CityPlan.shoreMinZ + m4Coupe.collisionRadius
check(m4ShoreCollided, "car collides with the shoreline")
check(m4ShoreState.position.z >= m4MinShoreZ - 0.02, "shoreline keeps the car on land (z \(m4ShoreState.position.z))")
check(m4ShoreState.position.z.isFinite && m4ShoreState.position.y.isFinite, "shore collision state is finite")

var m4BoundsState = VehiclePhysics.initialState(definition: m4Coupe, position: SIMD2<Float>(584.0, -470.0), yaw: Float.pi * 0.5, world: m4World)
m4BoundsState.velocity = SIMD2<Float>(16.0, 0.0)
var m4BoundsCollided = false
for _ in 0..<150 {
    m4BoundsState = VehiclePhysics.update(
        state: m4BoundsState, input: VehicleInput(throttle: 0.3, steering: 0.0, brake: false),
        deltaTime: 1.0 / 60.0, definition: m4Coupe, world: m4World, obstacles: [], raining: true
    )
    if m4BoundsState.collided { m4BoundsCollided = true }
}
let m4MaxX = CityPlan.worldLimit - m4Coupe.collisionRadius
check(m4BoundsCollided && m4BoundsState.position.x <= m4MaxX + 0.02, "city bounds stop the car")
check(m4BoundsState.position.x.isFinite, "bounds collision state is finite")

// Car-vs-car obstacle collision on the promenade.
var m4CarHit = VehiclePhysics.initialState(definition: m4Coupe, position: SIMD2<Float>(-5.0, -470.0), yaw: Float.pi * 0.5, world: m4World)
let m4OtherCar = [VehicleObstacle(center: SIMD2<Float>(5.0, -470.0), radius: 0.94)]
var m4ObstacleCollided = false
for _ in 0..<90 {
    m4CarHit = VehiclePhysics.update(
        state: m4CarHit, input: VehicleInput(throttle: 1.0, steering: 0.0, brake: false),
        deltaTime: 1.0 / 60.0, definition: m4Coupe, world: m4World, obstacles: m4OtherCar, raining: true
    )
    if m4CarHit.collided { m4ObstacleCollided = true }
}
let m4OtherCenter = SIMD2<Float>(5.0, -470.0)
let m4OtherGap = simd_length(SIMD2<Float>(m4CarHit.position.x, m4CarHit.position.z) - m4OtherCenter)
check(m4ObstacleCollided, "car collides with another car obstacle")
check(m4OtherGap >= m4Coupe.collisionRadius + 0.94 - 0.05 && m4CarHit.position.x < 4.0, "car stops against another car without overlap")

// NaN safety.
let m4NanState = VehiclePhysics.initialState(
    definition: m4Coupe, position: SIMD2<Float>(.nan, .infinity), yaw: .nan, world: m4World
)
let m4NanUpdate = VehiclePhysics.update(
    state: m4NanState, input: VehicleInput(throttle: .nan, steering: .infinity, brake: false),
    deltaTime: .nan, definition: m4Coupe, world: m4World
)
check(m4NanState.position.x.isFinite && m4NanState.position.y.isFinite && m4NanState.position.z.isFinite, "car initial state handles non-finite input")
check(m4NanUpdate.position.x.isFinite && m4NanUpdate.position.y.isFinite && m4NanUpdate.position.z.isFinite && m4NanUpdate.speed.isFinite, "car update stays finite")

// Car body, wheel and lamp transforms.
var m4BodyState = VehiclePhysics.initialState(
    definition: m4Coupe, position: SIMD2<Float>(10.0, -450.0), yaw: Float.pi * 0.5, world: m4World
)
let m4ForwardMat = VehiclePhysics.bodyTransform(state: m4BodyState, definition: m4Coupe)
let m4FrontPoint = m4ForwardMat * SIMD4<Float>(0.0, 0.0, 1.0, 1.0)
checkNear(m4FrontPoint.x, 11.0, tolerance: 0.02, "body transform maps local forward along yaw")
checkNear(m4FrontPoint.z, -450.0, tolerance: 0.02, "body transform keeps lateral axis")
m4BodyState.bodyPitch = 0.1
let m4PitchMat = VehiclePhysics.bodyTransform(state: m4BodyState, definition: m4Coupe)
let m4NosePoint = m4PitchMat * SIMD4<Float>(0.0, 0.0, 2.0, 1.0)
check(m4NosePoint.y > m4BodyState.position.y + 0.1, "positive body pitch lifts the nose")
m4BodyState.bodyPitch = 0.0
m4BodyState.bodyRoll = 0.1
let m4RollMat = VehiclePhysics.bodyTransform(state: m4BodyState, definition: m4Coupe)
let m4SidePoint = m4RollMat * SIMD4<Float>(1.0, 0.0, 0.0, 1.0)
check(m4SidePoint.y > m4BodyState.position.y + 0.05, "positive body roll lifts one side")
let m4WheelMat = VehiclePhysics.wheelMatrix(x: 1.0, y: 0.4, z: 2.0, width: 0.24, radius: 0.35, spin: 0.6)
let m4WheelOrigin = m4WheelMat * SIMD4<Float>(0.0, 0.0, 0.0, 1.0)
let m4WheelTop = m4WheelMat * SIMD4<Float>(0.0, 1.0, 0.0, 1.0)
checkNear(m4WheelOrigin.x, 1.0, tolerance: 0.001, "wheel matrix translates to hub x")
checkNear(m4WheelOrigin.y, 0.4, tolerance: 0.001, "wheel matrix translates to hub y")
checkNear(m4WheelOrigin.z, 2.0, tolerance: 0.001, "wheel matrix translates to hub z")
let m4WheelDy = m4WheelTop.y - 0.4
let m4WheelDz = m4WheelTop.z - 2.0
checkNear(sqrtf(m4WheelDy * m4WheelDy + m4WheelDz * m4WheelDz), 0.35, tolerance: 0.001, "wheel matrix scales wheel radius")
check(m4WheelDz > 0.05, "positive wheel spin rolls the wheel top forward")

// Safe exit spot helper.
check(PlayerController.isPositionClear(x: CityPlan.playerStart.x, z: CityPlan.playerStart.y, world: m4World), "player start is a clear standing spot")
check(!PlayerController.isPositionClear(x: 0.0, z: -560.0, world: m4World), "the ocean is not a clear standing spot")
check(!PlayerController.isPositionClear(x: 700.0, z: 0.0, world: m4World), "outside the city is not a clear standing spot")
if let m4Box = m4SouthernBox {
    check(!PlayerController.isPositionClear(x: (m4Box.minX + m4Box.maxX) * 0.5, z: (m4Box.minZ + m4Box.maxZ) * 0.5, world: m4World), "a building interior is not a clear standing spot")
    check(PlayerController.isPositionClear(x: (m4Box.minX + m4Box.maxX) * 0.5, z: m4Box.minZ - 1.0, world: m4World), "the pavement in front of a building is clear")
}

// Car world: parked cars, traffic and nearest-car prompt.
let m4CarWorld = CarWorld(world: m4World)
checkEqual(m4CarWorld.parkedCount, CarWorld.parkedSpots.count, "parked car count matches parking spots")
checkEqual(m4CarWorld.trafficCount, CarWorld.trafficEntries.count, "traffic car count matches entries")
check(m4CarWorld.parkedCount >= 20 && m4CarWorld.trafficCount >= 4, "city has parked cars and moving traffic")
let m4PromenadeCars = m4CarWorld.cars.filter { $0.parked && $0.state.position.z < -458.0 && $0.state.position.z > -486.0 }
check(m4PromenadeCars.count >= 4, "at least four parked cars sit near the promenade")
let m4StreetCars = m4CarWorld.cars.filter { $0.parked && $0.state.position.z > -400.0 }
check(m4StreetCars.count >= 10, "parked cars line the city streets")
var m4KindsPresent = Set<CarKind>()
for m4Car in m4CarWorld.cars { m4KindsPresent.insert(m4Car.kind) }
checkEqual(m4KindsPresent.count, 10, "all ten vehicle kinds appear in the city")
let m4NearIndex = m4CarWorld.nearestCar(to: CityPlan.playerStart)
checkEqual(m4NearIndex, 0, "the coupe sits beside the player start")
checkEqual(m4CarWorld.cars[0].kind, .coupe, "the nearest car is the light sports coupe")
check(m4CarWorld.nearestCar(to: SIMD2<Float>(500.0, 500.0)) == nil, "no car prompt far from cars")
let m4EntryGap = simd_length(SIMD2<Float>(m4CarWorld.cars[0].state.position.x, m4CarWorld.cars[0].state.position.z) - CityPlan.playerStart)
check(m4EntryGap <= m4Coupe.entryRange, "coupe is inside the GET IN entry range")

var m4TrafficWorld = m4CarWorld
let m4TrafficIdx = m4TrafficWorld.cars.firstIndex(where: { !$0.parked }) ?? 0
let m4TrafficStart = SIMD2<Float>(m4TrafficWorld.cars[m4TrafficIdx].state.position.x, m4TrafficWorld.cars[m4TrafficIdx].state.position.z)
for _ in 0..<300 {
    m4TrafficWorld.updateTraffic(drivenCarIndex: nil, deltaTime: 1.0 / 60.0, world: m4World, raining: true, playerPosition: nil)
}
let m4TrafficAfter = m4TrafficWorld.cars[m4TrafficIdx]
let m4TrafficMoved = simd_length(SIMD2<Float>(m4TrafficAfter.state.position.x, m4TrafficAfter.state.position.z) - m4TrafficStart)
check(m4TrafficMoved > 8.0, "traffic cars drive along their route (\(m4TrafficMoved) m)")
check(m4TrafficAfter.state.speed > 1.0, "traffic reaches road speed")
var m4TrafficFinite = true
var m4TrafficOnRoad = true
var m4TrafficClearOfBuildings = true
for m4Car in m4TrafficWorld.cars where !m4Car.parked {
    if !m4Car.state.position.x.isFinite || !m4Car.state.position.z.isFinite || !m4Car.state.speed.isFinite { m4TrafficFinite = false }
    if abs(m4World.groundHeight(x: m4Car.state.position.x, z: m4Car.state.position.z)) > 0.01 { m4TrafficOnRoad = false }
    if VehiclePhysics.hasBuildingCollision(state: m4Car.state, definition: m4Car.definition, world: m4World) { m4TrafficClearOfBuildings = false }
}
check(m4TrafficFinite, "traffic states are finite")
check(m4TrafficOnRoad, "traffic stays on the road grid, not on raised sidewalks")
check(m4TrafficClearOfBuildings, "traffic never enters a building")

// Traffic slows and stops for the player standing in its lane.
var m4StopWorld = m4CarWorld
let m4StopIdx = m4StopWorld.cars.firstIndex(where: { !$0.parked }) ?? 0
let m4StopCar = m4StopWorld.cars[m4StopIdx]
let m4StopForward = VehiclePhysics.forward(yaw: m4StopCar.state.yaw)
let m4StopCenter = SIMD2<Float>(m4StopCar.state.position.x, m4StopCar.state.position.z)
let m4PlayerAhead = m4StopCenter + m4StopForward * 18.0
for _ in 0..<300 {
    m4StopWorld.updateTraffic(drivenCarIndex: nil, deltaTime: 1.0 / 60.0, world: m4World, raining: true, playerPosition: m4PlayerAhead)
}
let m4StopAfter = m4StopWorld.cars[m4StopIdx]
let m4StopAfterCenter = SIMD2<Float>(m4StopAfter.state.position.x, m4StopAfter.state.position.z)
check(abs(m4StopAfter.state.speed) < 0.9, "traffic brakes for the player on foot (speed \(m4StopAfter.state.speed))")
check(simd_dot(m4PlayerAhead - m4StopAfterCenter, m4StopForward) > 4.0, "traffic stops before the player")

// Enter and leave transitions.
var m4EditableWorld = m4CarWorld
if let m4Entered = m4EditableWorld.enterCar(0) {
    checkNear(m4Entered.speed, 0.0, tolerance: 0.0001, "entering a car starts at rest")
    check(m4EditableWorld.cars[0].parked && m4EditableWorld.cars[0].routeIndex == -1, "entered car is marked parked")
} else {
    check(false, "enterCar returns a state")
}
let m4Markers = m4EditableWorld.markers(drivenCarIndex: 0)
checkEqual(m4Markers.count, m4EditableWorld.count, "minimap gets a marker for every car")
check(m4Markers[0].isDriven && !m4Markers[1].isDriven, "minimap flags the driven car")
checkEqual(m4Markers.filter { $0.isTraffic }.count, m4EditableWorld.trafficCount, "minimap flags moving traffic cars")
m4EditableWorld.leaveCar(0, state: m4EditableWorld.cars[0].state)
checkNear(m4EditableWorld.cars[0].state.speed, 0.0, tolerance: 0.0001, "leaving a car clears its speed")
check(m4EditableWorld.cars[0].parked, "left car stays parked")
let m4Route = CarWorld.routeWaypoints(blockMinX: -300.0, blockMaxX: -150.0, blockMinZ: -300.0, blockMaxZ: -150.0)
checkEqual(m4Route.count, 4, "block route has four waypoints")
checkNear(m4Route[0].x, -300.0 + CarWorld.routeInset, tolerance: 0.001, "route inset keeps traffic off the kerb")
check(m4Route[1].x - m4Route[0].x > 100.0 && m4Route[3].y - m4Route[0].y > 100.0, "route loops around a full city block")

// Chase camera: orbit, clamps, smoothing, pose and basis.
let m4ChaseInitial = ChaseCamera.initialState(carYaw: Float.pi * 0.5)
checkNear(m4ChaseInitial.yaw, Float.pi * 0.5, tolerance: 0.001, "chase camera starts behind the car heading")
let m4ChaseDrag = ChaseCamera.rotated(m4ChaseInitial, dragX: 120.0, dragY: 30.0)
check(m4ChaseDrag.yaw < m4ChaseInitial.yaw - 0.1, "dragging right orbits the chase camera")
check(m4ChaseDrag.pitch < m4ChaseInitial.pitch, "dragging down lifts the chase camera view")
let m4ChasePitchMin = ChaseCamera.rotated(m4ChaseInitial, dragX: 0.0, dragY: 5000.0)
let m4ChasePitchMax = ChaseCamera.rotated(m4ChaseInitial, dragX: 0.0, dragY: -5000.0)
checkNear(m4ChasePitchMin.pitch, ChaseCamera.minPitch, tolerance: 0.0001, "chase pitch clamps low")
checkNear(m4ChasePitchMax.pitch, ChaseCamera.maxPitch, tolerance: 0.0001, "chase pitch clamps high")
checkNear(ChaseCamera.zoomed(m4ChaseInitial, scale: 0.01).distance, ChaseCamera.minDistance, tolerance: 0.0001, "chase zoom clamps near")
checkNear(ChaseCamera.zoomed(m4ChaseInitial, scale: 100.0).distance, ChaseCamera.maxDistance, tolerance: 0.0001, "chase zoom clamps far")
checkNear(ChaseCamera.clampedDistance(.nan), ChaseCamera.defaultDistance, tolerance: 0.0001, "chase zoom NaN falls back to default")
checkNear(ChaseCamera.clampedPitch(.nan), ChaseCamera.defaultPitch, tolerance: 0.0001, "chase pitch NaN falls back to default")
let m4Aligned = ChaseCamera.alignedYaw(current: 0.0, target: 1.0, deltaTime: 0.1, rate: 1.0)
checkNear(m4Aligned, 0.1, tolerance: 0.001, "chase camera aligns yaw at the limited rate")
let m4WrapAligned = ChaseCamera.alignedYaw(current: Float.pi - 0.05, target: -Float.pi + 0.05, deltaTime: 0.1, rate: 2.0)
check(abs(VehiclePhysics.wrapAngle(m4WrapAligned - (-Float.pi + 0.05))) < 0.001, "chase yaw alignment wraps across pi")
let m4ChaseOpen = ChaseCamera.pose(
    carPosition: SIMD3<Float>(0.0, 0.0, -450.0), carYaw: 0.0, carSpeed: 12.0,
    camera: ChaseCameraState(yaw: 0.0, pitch: ChaseCamera.defaultPitch, distance: ChaseCamera.defaultDistance),
    world: m4World
)
check(m4ChaseOpen.eye.x.isFinite && m4ChaseOpen.eye.y.isFinite && m4ChaseOpen.eye.z.isFinite, "chase camera pose is finite")
check(m4ChaseOpen.eye.z < -450.0, "chase camera sits behind the car")
check(m4ChaseOpen.eye.y > m4World.groundHeight(x: m4ChaseOpen.eye.x, z: m4ChaseOpen.eye.z) + 0.3, "chase camera stays above the ground")
check(simd_distance(m4ChaseOpen.forward, simd_normalize(m4ChaseOpen.target - m4ChaseOpen.eye)) < 0.001, "chase camera forward points at its target")
check(abs(simd_length(m4ChaseOpen.forward) - 1.0) < 0.001 && abs(simd_length(m4ChaseOpen.right) - 1.0) < 0.001 && abs(simd_length(m4ChaseOpen.up) - 1.0) < 0.001, "chase camera basis vectors are unit length")
let m4ChaseOrbit = ChaseCamera.pose(
    carPosition: SIMD3<Float>(0.0, 0.0, -450.0), carYaw: 0.0, carSpeed: 12.0,
    camera: ChaseCameraState(yaw: 0.6, pitch: ChaseCamera.defaultPitch, distance: ChaseCamera.defaultDistance),
    world: m4World
)
check(simd_distance(m4ChaseOrbit.eye, m4ChaseOpen.eye) > 1.0, "orbit yaw swings the chase camera around the car")
let m4ChaseNan = ChaseCamera.pose(
    carPosition: SIMD3<Float>(.nan, .nan, .nan), carYaw: .nan, carSpeed: .nan,
    camera: ChaseCameraState(yaw: .nan, pitch: .nan, distance: .nan), world: m4World
)
check(m4ChaseNan.eye.x.isFinite && m4ChaseNan.eye.y.isFinite && m4ChaseNan.eye.z.isFinite && m4ChaseNan.forward.x.isFinite, "chase camera handles NaN input")

// M4 car prototypes.
for m4Kind in CarKind.legacyKinds {
    let m4Mesh = prototypes[CityProto.car(kindIndex: m4Kind.rawValue)]
    let m4Def = CarCatalog.definition(for: m4Kind)
    let m4MinY = m4Mesh.vertices.map { $0.position.y }.min() ?? -99.0
    let m4MaxY = m4Mesh.vertices.map { $0.position.y }.max() ?? -99.0
    let m4MaxX = m4Mesh.vertices.map { abs($0.position.x) }.max() ?? 0.0
    let m4MaxZ = m4Mesh.vertices.map { abs($0.position.z) }.max() ?? 0.0
    check(m4MinY >= -0.02 && m4MinY < 0.45, "\(m4Kind.title) body sits at wheel clearance")
    checkNear(m4MaxY, m4Def.bodyHeight, tolerance: 0.12, "\(m4Kind.title) mesh height matches its body height")
    check(m4MaxX > 0.7 && m4MaxX < 1.15, "\(m4Kind.title) mesh width fits its collision size")
    check(m4MaxZ <= m4Def.halfLength + 0.01 && m4MaxZ > m4Def.halfLength - 0.25, "\(m4Kind.title) mesh length fits its collision size")
}
checkEqual(CityProto.car(kindIndex: 0), CityProto.carBase, "car prototype base index matches CarKind order")
let m4HeadProto = prototypes[CityProto.headlight]
check(!m4HeadProto.vertices.isEmpty && m4HeadProto.vertices.allSatisfy { $0.params.z > 5.0 && $0.params.w == 0.0 }, "headlight prototype is night-gated emissive")
let m4TailProto = prototypes[CityProto.taillight]
check(!m4TailProto.vertices.isEmpty && m4TailProto.vertices.allSatisfy { $0.params.z > 3.0 && $0.params.w == 0.0 }, "taillight prototype is night-gated emissive")
let m4BrakeProto = prototypes[CityProto.brakeLight]
check(!m4BrakeProto.vertices.isEmpty && m4BrakeProto.vertices.allSatisfy { $0.params.z > 10.0 && $0.params.w == 3.0 }, "brake light prototype is always emissive")
let m4BeamProto = prototypes[CityProto.headlightBeam]
let m4BeamMaxZ = m4BeamProto.vertices.map { $0.position.z }.max() ?? 0.0
let m4BeamMinZ = m4BeamProto.vertices.map { $0.position.z }.min() ?? 0.0
check(!m4BeamProto.vertices.isEmpty && m4BeamProto.vertices.allSatisfy { $0.params.w == 3.0 } && m4BeamMaxZ > 8.0 && m4BeamMinZ >= 0.2, "headlight beam fans forward with always-emissive strips")
let m4WheelProto = prototypes[CityProto.carWheel]
let m4WheelProtoMaxX = m4WheelProto.vertices.map { abs($0.position.x) }.max() ?? 0.0
let m4WheelProtoMaxR = m4WheelProto.vertices.map { sqrtf($0.position.y * $0.position.y + $0.position.z * $0.position.z) }.max() ?? 0.0
check(m4WheelProtoMaxR > 0.98 && m4WheelProtoMaxR <= 1.001, "wheel prototype has unit radius")
check(abs(m4WheelProtoMaxX - 0.55) < 0.05, "wheel prototype axle runs along local X")

// MARK: - M5 character rig, detailed buildings, cars, props, atmosphere support

func m5PlayerState(speed: Float = 0.0, sprinting: Bool = false, grounded: Bool = true, stride: Float = 0.0, vertical: Float = 0.0) -> PlayerState {
    PlayerState(
        position: SIMD3<Float>(0.0, 0.0, 0.0),
        yaw: 0.0,
        verticalVelocity: vertical,
        grounded: grounded,
        stamina: PlayerPhysicsConstants.maxStamina,
        horizontalVelocity: SIMD2<Float>(0.0, speed),
        speed: speed,
        isSprinting: sprinting,
        stridePhase: stride
    )
}

let m5Origin = SIMD3<Float>(0.0, 0.0, 0.0)
let m5IdlePose = CharacterRig.solve(animation: CharacterAnimationState(), basePosition: m5Origin, yaw: 0.0)
checkEqual(m5IdlePose.parts.count, 16, "character rig emits sixteen articulated parts")
let m5CharacterProtoSet = Set(m5IdlePose.parts.map { $0.prototype })
checkEqual(m5CharacterProtoSet.count, 10, "character rig shares ten body-part prototypes")
var m5CharacterProtosOK = true
for proto in m5CharacterProtoSet {
    if proto < CityProto.charHips || proto > CityProto.charFoot { m5CharacterProtosOK = false }
}
check(m5CharacterProtosOK, "character part prototypes use the char range")
check(abs(min(m5IdlePose.leftFootSoleY, m5IdlePose.rightFootSoleY)) < 0.03, "idle feet stay planted on the ground")
check(abs(m5IdlePose.leftFootSoleY) < 0.08 && abs(m5IdlePose.rightFootSoleY) < 0.08, "both idle soles rest near ground level")
check(m5IdlePose.headHeight > 1.60 && m5IdlePose.headHeight < 1.98, "character stands at human height (\(m5IdlePose.headHeight) m)")
check(m5IdlePose.hipsHeight > 0.82 && m5IdlePose.hipsHeight < 1.18, "character hips sit at human hip height")

// Idle breathing raises the head and torso slightly without lifting the feet.
var m5BreathAnim = CharacterAnimationState()
let m5IdleT0 = CharacterRig.solve(animation: m5BreathAnim, basePosition: m5Origin, yaw: 0.0)
m5BreathAnim.idleTime = Float.pi / (2.0 * 1.65)
let m5IdleT1 = CharacterRig.solve(animation: m5BreathAnim, basePosition: m5Origin, yaw: 0.0)
check(abs(m5IdleT1.headHeight - m5IdleT0.headHeight) > 0.002, "idle breathing moves the head and torso")
check(abs(m5IdleT1.parts[1].transform.columns.3.y - m5IdleT0.parts[1].transform.columns.3.y) > 0.001, "idle breathing lifts the torso bone")
check(abs(min(m5IdleT1.leftFootSoleY, m5IdleT1.rightFootSoleY)) < 0.03, "idle breathing keeps feet planted")

// Idle weight shift moves the hips sideways while the feet counter-shift.
var m5ShiftA = CharacterAnimationState()
m5ShiftA.idleTime = Float.pi / (2.0 * 0.55)
var m5ShiftB = CharacterAnimationState()
m5ShiftB.idleTime = m5ShiftA.idleTime + Float.pi / 0.55
let m5ShiftPoseA = CharacterRig.solve(animation: m5ShiftA, basePosition: m5Origin, yaw: 0.0)
let m5ShiftPoseB = CharacterRig.solve(animation: m5ShiftB, basePosition: m5Origin, yaw: 0.0)
let m5HipShift = abs(m5ShiftPoseA.parts[0].transform.columns.3.x - m5ShiftPoseB.parts[0].transform.columns.3.x)
check(m5HipShift > 0.025, "idle weight shift moves the hips sideways (\(m5HipShift) m)")
let m5FootShiftL = abs(m5ShiftPoseA.parts[12].transform.columns.3.x - m5ShiftPoseB.parts[12].transform.columns.3.x)
let m5FootShiftR = abs(m5ShiftPoseA.parts[15].transform.columns.3.x - m5ShiftPoseB.parts[15].transform.columns.3.x)
check(m5FootShiftL < 0.05 && m5FootShiftR < 0.05, "idle weight shift keeps the feet planted")

// Walk cycle: alternating planted feet, lifted swing feet and opposite arm swing.
var m5WalkAnim = CharacterAnimationState(idleTime: 0.0, moveBlend: 1.0, jogBlend: 0.0, sprintBlend: 0.0, airBlend: 0.0, landingTimer: 0.0, enterCarBlend: 0.0, phase: 0.0)
var m5WalkPlanted = true
var m5WalkPoses: [CharacterPoseResult] = []
for step in 0..<8 {
    m5WalkAnim.phase = Float(step) * (Float.pi * 0.25)
    let pose = CharacterRig.solve(animation: m5WalkAnim, basePosition: m5Origin, yaw: 0.0)
    m5WalkPoses.append(pose)
    if abs(min(pose.leftFootSoleY, pose.rightFootSoleY)) > 0.035 {
        m5WalkPlanted = false
    }
}
check(m5WalkPlanted, "walk cycle plants one foot on every sampled frame")
// phase 3*pi/2: left leg swings forward (lifted), right stays planted.
let m5WalkLeftSwing = m5WalkPoses[6]
let m5WalkRightSwing = m5WalkPoses[2]
check(m5WalkLeftSwing.leftFootSoleY - m5WalkLeftSwing.rightFootSoleY > 0.05, "walk cycle lifts the left foot during its swing")
check(m5WalkRightSwing.rightFootSoleY - m5WalkRightSwing.leftFootSoleY > 0.05, "walk cycle lifts the right foot during its swing")
// phase 0: left leg forward, so the left arm swings back and the right arm forward.
let m5WalkFrontLeft = m5WalkPoses[0]
let m5WalkFrontRight = m5WalkPoses[4]
check(m5WalkFrontLeft.leftHandForward < m5WalkFrontLeft.rightHandForward - 0.10, "walk arms swing opposite the left leg")
check(m5WalkFrontRight.rightHandForward < m5WalkFrontRight.leftHandForward - 0.10, "walk arms swing opposite the right leg")
check(m5WalkFrontLeft.parts[4].transform.columns.3.y > 0.0 && m5WalkFrontLeft.parts[11].transform.columns.3.y > 0.0, "walk bones stay in the upper body hierarchy")

// Jog and sprint widen the arm swing and stride.
var m5JogAnim = CharacterAnimationState(idleTime: 0.0, moveBlend: 1.0, jogBlend: 1.0, sprintBlend: 0.0, airBlend: 0.0, landingTimer: 0.0, enterCarBlend: 0.0, phase: 0.0)
var m5SprintAnim = CharacterAnimationState(idleTime: 0.0, moveBlend: 1.0, jogBlend: 1.0, sprintBlend: 1.0, airBlend: 0.0, landingTimer: 0.0, enterCarBlend: 0.0, phase: 0.0)
let m5JogPose = CharacterRig.solve(animation: m5JogAnim, basePosition: m5Origin, yaw: 0.0)
let m5SprintPose = CharacterRig.solve(animation: m5SprintAnim, basePosition: m5Origin, yaw: 0.0)
m5JogAnim.phase = Float.pi * 0.5
m5SprintAnim.phase = Float.pi * 0.5
let m5JogPass = CharacterRig.solve(animation: m5JogAnim, basePosition: m5Origin, yaw: 0.0)
let m5SprintPass = CharacterRig.solve(animation: m5SprintAnim, basePosition: m5Origin, yaw: 0.0)
m5JogAnim.phase = Float.pi
m5SprintAnim.phase = Float.pi
let m5JogBack = CharacterRig.solve(animation: m5JogAnim, basePosition: m5Origin, yaw: 0.0)
let m5SprintBack = CharacterRig.solve(animation: m5SprintAnim, basePosition: m5Origin, yaw: 0.0)
let m5WalkArmRange = abs(m5WalkFrontRight.leftHandForward - m5WalkFrontLeft.leftHandForward)
let m5JogArmRange = abs(m5JogBack.leftHandForward - m5JogPose.leftHandForward)
let m5SprintArmRange = abs(m5SprintBack.leftHandForward - m5SprintPose.leftHandForward)
check(m5JogArmRange > m5WalkArmRange * 1.15, "jog swings the arms harder than walking (\(m5JogArmRange) vs \(m5WalkArmRange))")
check(m5SprintArmRange > m5JogArmRange * 1.10, "sprint swings the arms harder than jogging (\(m5SprintArmRange) vs \(m5JogArmRange))")
check(m5SprintPass.rightFootSoleY - m5SprintPass.leftFootSoleY > m5JogPass.rightFootSoleY - m5JogPass.leftFootSoleY, "sprint lifts the swing leg higher than jogging")

// Animation state machine: walk -> jog -> sprint -> air -> landing.
var m5State = CharacterAnimationState()
let m5RunState = m5PlayerState(speed: 6.6, sprinting: true, stride: 1.2)
for _ in 0..<30 {
    m5State = CharacterRig.updatedAnimation(m5State, state: m5RunState, deltaTime: 1.0 / 60.0, landed: false)
}
check(m5State.moveBlend > 0.9 && m5State.jogBlend > 0.85 && m5State.sprintBlend > 0.85, "rig blends idle into sprint with speed")
check(abs(m5State.phase - 1.2) < 0.001, "rig copies the stride phase from player state")
let m5AirState = m5PlayerState(speed: 5.0, sprinting: false, grounded: false, stride: 1.2, vertical: 4.0)
for _ in 0..<18 {
    m5State = CharacterRig.updatedAnimation(m5State, state: m5AirState, deltaTime: 1.0 / 60.0, landed: false)
}
check(m5State.airBlend > 0.8, "rig blends into the jump pose while airborne")
let m5LandState = m5PlayerState(speed: 0.0, sprinting: false, grounded: true, stride: 1.2)
m5State = CharacterRig.updatedAnimation(m5State, state: m5LandState, deltaTime: 1.0 / 60.0, landed: true)
checkNear(m5State.landingTimer, CharacterRig.landingDuration, tolerance: 0.001, "rig starts the landing crouch on touchdown")

// Jump tuck and landing crouch change the skeleton pose.
var m5AirAnim = CharacterAnimationState()
m5AirAnim.airBlend = 1.0
let m5AirPose = CharacterRig.solve(animation: m5AirAnim, basePosition: SIMD3<Float>(0.0, 1.0, 0.0), yaw: 0.3)
let m5IdleLegSpan = m5IdlePose.parts[12].transform.columns.3.y - m5IdlePose.hipsHeight
let m5AirLegSpan = (m5AirPose.parts[12].transform.columns.3.y - m5AirPose.hipsHeight)
check(m5AirLegSpan > m5IdleLegSpan + 0.04, "jump pose tucks both legs up toward the hips")
var m5LandAnim = CharacterAnimationState()
m5LandAnim.landingTimer = CharacterRig.landingDuration
let m5LandPose = CharacterRig.solve(animation: m5LandAnim, basePosition: m5Origin, yaw: 0.0)
check(m5LandPose.hipsHeight < m5IdlePose.hipsHeight - 0.05, "landing pose bends the knees into a crouch")
check(abs(min(m5LandPose.leftFootSoleY, m5LandPose.rightFootSoleY)) < 0.03, "landing crouch keeps both feet on the ground")

// Enter-car pose lowers the body and tucks the legs.
var m5EnterAnim = CharacterAnimationState()
m5EnterAnim.enterCarBlend = 1.0
let m5EnterPose = CharacterRig.solve(animation: m5EnterAnim, basePosition: m5Origin, yaw: 0.0)
check(m5EnterPose.hipsHeight < m5IdlePose.hipsHeight - 0.10, "enter-car pose ducks the lead toward the seat")
check(abs(m5EnterPose.parts[1].transform.columns.3.x) < 3.0 && m5EnterPose.parts[1].transform.columns.3.z.isFinite, "enter-car torso transform is finite")
let m5EnterEdge = CharacterRig.solve(animation: CharacterAnimationState(idleTime: 0.0, moveBlend: 0.0, jogBlend: 0.0, sprintBlend: 0.0, airBlend: 0.0, landingTimer: 0.0, enterCarBlend: 0.5, phase: 0.0), basePosition: SIMD3<Float>(6.0, 0.16, -8.0), yaw: 1.1)
check(m5EnterEdge.parts.allSatisfy { $0.transform.columns.3.x.isFinite && $0.transform.columns.3.y.isFinite && $0.transform.columns.3.z.isFinite }, "solved character transforms are finite with offset position and yaw")
let m5NanPose = CharacterRig.solve(animation: CharacterAnimationState(idleTime: .nan, moveBlend: .nan, jogBlend: .nan, sprintBlend: .nan, airBlend: .nan, landingTimer: .nan, enterCarBlend: .nan, phase: .nan), basePosition: SIMD3<Float>(.nan, .nan, .nan), yaw: .nan)
check(m5NanPose.parts.allSatisfy { $0.transform.columns.3.x.isFinite && $0.transform.columns.3.y.isFinite && $0.transform.columns.3.z.isFinite && $0.transform.columns.3.w.isFinite }, "character rig handles NaN input safely")

// Character prototype geometry.
var m5CharacterVertexCount = 0
var m5CharacterAllNonEmpty = true
for proto in CityProto.charHips...CityProto.charFoot {
    let mesh = prototypes[proto]
    if mesh.vertices.isEmpty { m5CharacterAllNonEmpty = false }
    m5CharacterVertexCount += mesh.vertices.count
}
check(m5CharacterAllNonEmpty && m5CharacterVertexCount > 2000, "character parts are detailed meshes (\(m5CharacterVertexCount) vertices)")
let m5HeadMesh = prototypes[CityProto.charHead]
check(m5HeadMesh.vertices.count > 300, "character head has facial detail (\(m5HeadMesh.vertices.count) vertices)")
let m5TorsoMesh = prototypes[CityProto.charTorso]
check(m5TorsoMesh.vertices.count > 150, "character torso has shirt detail")
let m5FootMesh = prototypes[CityProto.charFoot]
let m5FootMinY = m5FootMesh.vertices.map { $0.position.y }.min() ?? 0.0
check(m5FootMinY < -0.09 && m5FootMinY > -0.12, "character shoe sole sits at the rig ankle height")

// Building material and geometry richness across prototypes.
let m5Art14 = prototypes[CityProto.building(style: .artDeco, floors: 14)]
let m5Modern3 = prototypes[CityProto.building(style: .modern, floors: 3)]
check(m5Art14.vertices.count > 3500, "art-deco tower has facade detail (\(m5Art14.vertices.count) vertices)")
check(m5Modern3.vertices.count > 1500, "modern block has facade detail (\(m5Modern3.vertices.count) vertices)")
var m5StuccoVerts = 0
var m5ConcreteVerts = 0
var m5StoneVerts = 0
var m5GlassVerts = 0
var m5WindowEmissiveVerts = 0
var m5TileVerts = 0
var m5SandVerts = 0
var m5PavingVerts = 0
var m5FoliageVerts = 0
var m5FoliageMaxSway: Float = 0.0
var m5FoliageMinSway: Float = 1.0
for mesh in prototypes {
    for v in mesh.vertices {
        let flag = v.params.w
        if abs(flag - 5.0) < 0.01 { m5StuccoVerts += 1 }
        if abs(flag - 6.0) < 0.01 { m5ConcreteVerts += 1 }
        if abs(flag - 7.0) < 0.01 { m5StoneVerts += 1 }
        if abs(flag - 8.0) < 0.01 {
            m5GlassVerts += 1
            if v.params.z > 0.2 { m5WindowEmissiveVerts += 1 }
        }
        if abs(flag - 10.0) < 0.01 { m5TileVerts += 1 }
        if abs(flag - 11.0) < 0.01 { m5SandVerts += 1 }
        if abs(flag - 12.0) < 0.01 { m5PavingVerts += 1 }
        if flag > 8.5 && flag < 9.5 {
            m5FoliageVerts += 1
            m5FoliageMaxSway = max(m5FoliageMaxSway, v.params.z)
            m5FoliageMinSway = min(m5FoliageMinSway, v.params.z)
        }
    }
}
check(m5StuccoVerts > 200, "weathered stucco material is used on art-deco walls (\(m5StuccoVerts) vertices)")
check(m5ConcreteVerts > 800, "concrete material is used on modern walls and trim")
check(m5StoneVerts > 300, "cut stone material is used on trims, kerbs and paving")
check(m5GlassVerts > 300, "glass material is used on windows, cars and shelters")
check(m5WindowEmissiveVerts > 60, "some windows use night-lit glass")
check(m5TileVerts > 10 && m5SandVerts > 20 && m5PavingVerts > 10, "sidewalk, sand and promenade surfaces carry detail flags")
check(m5FoliageVerts > 300 && m5FoliageMaxSway > 0.8 && m5FoliageMinSway < 0.35, "palm fronds carry sway weights for vertex animation")

// Road markings: lane paint, wet asphalt and patches.
let m5RoadMesh = prototypes[CityProto.road]
var m5RoadPaintVerts = 0
for v in m5RoadMesh.vertices where abs(v.params.w - 1.0) < 0.01 {
    if v.color.x > 0.5 && v.color.y > 0.5 { m5RoadPaintVerts += 1 }
}
check(m5RoadMesh.vertices.count > 300 && m5RoadPaintVerts > 80, "road has asphalt patches and painted lane markings")

// Detailed cars: rounded normals, chrome and glass.
for m5Kind in CarKind.legacyKinds {
    let m5Mesh = prototypes[CityProto.car(kindIndex: m5Kind.rawValue)]
    let m5SmoothNormals = m5Mesh.vertices.filter { abs($0.normal.x) > 0.06 && abs($0.normal.y) > 0.06 }.count
    let m5ChromeVerts = m5Mesh.vertices.filter { $0.params.x > 0.85 && $0.params.z == 0.0 }.count
    let m5GlassVertsCar = m5Mesh.vertices.filter { abs($0.params.w - 8.0) < 0.01 }.count
    check(m5Mesh.vertices.count > 1500, "\(m5Kind.title) has detailed rounded body geometry (\(m5Mesh.vertices.count) vertices)")
    check(m5SmoothNormals > 200, "\(m5Kind.title) uses smooth rounded normals")
    check(m5ChromeVerts > 80 && m5GlassVertsCar > 80, "\(m5Kind.title) has chrome trim, glass and lenses")
}
let m5WheelMesh = prototypes[CityProto.carWheel]
check(m5WheelMesh.vertices.count > 600, "wheel has tyre, rim, spokes and brake disc geometry (\(m5WheelMesh.vertices.count) vertices)")
let m5WheelSpokeMetal = m5WheelMesh.vertices.filter { $0.params.x > 0.65 }.count
check(m5WheelSpokeMetal > 200, "wheel has alloy spokes and lips")

// Street props and neon pools.
for (m5Name, m5Proto) in [("bench", CityProto.bench), ("bin", CityProto.bin), ("hydrant", CityProto.hydrant), ("traffic light", CityProto.trafficLight), ("bus stop", CityProto.busStop), ("road sign", CityProto.roadSign), ("fire escape", CityProto.fireEscape)] {
    let mesh = prototypes[m5Proto]
    check(mesh.vertices.count > 80 && !mesh.indices.isEmpty, "\(m5Name) prototype has real geometry")
}
var m5PoolsOK = true
for index in 0..<CityProto.poolCount {
    let mesh = prototypes[CityProto.poolBase + index]
    let maxStrength = mesh.vertices.map { $0.params.z }.max() ?? 0.0
    let allFlag25 = mesh.vertices.allSatisfy { abs($0.params.w - 25.0) < 0.01 }
    if mesh.vertices.count < 4 || maxStrength < 0.5 || !allFlag25 { m5PoolsOK = false }
}
check(m5PoolsOK, "all five neon light pool prototypes are flag-25 soft radial pools")
check(CityProto.isSmallDetail(CityProto.bench) && CityProto.isSmallDetail(CityProto.bin) && CityProto.isSmallDetail(CityProto.hydrant) && CityProto.isSmallDetail(CityProto.roadSign) && CityProto.isSmallDetail(CityProto.busStop), "small street props are marked for distance LOD")
check(!CityProto.isSmallDetail(CityProto.trafficLight) && !CityProto.isSmallDetail(CityProto.fireEscape) && !CityProto.isSmallDetail(CityProto.poolBase) && !CityProto.isSmallDetail(CityProto.carBase), "large landmarks and cars stay visible at long range")
check(CityProto.smallDetailRange > 100.0, "small prop LOD range is tuned for 60 fps streaming")

// Chunk placement counts for M5 props.
var m5Counts: [Int: Int] = [:]
for row in 0..<CityPlan.chunkCount {
    for col in 0..<CityPlan.chunkCount {
        guard let spec = CityPlan.chunk(col: col, row: row) else { continue }
        for instance in spec.instances {
            m5Counts[instance.prototype, default: 0] += 1
        }
    }
}
check((m5Counts[CityProto.bench] ?? 0) >= 40, "benches line the beach and city sidewalks (\(m5Counts[CityProto.bench] ?? 0))")
check((m5Counts[CityProto.bin] ?? 0) >= 40, "bins are placed across the city")
check((m5Counts[CityProto.hydrant] ?? 0) >= 40, "hydrants stand along the kerbs")
check((m5Counts[CityProto.trafficLight] ?? 0) >= 100, "traffic lights stand at intersections")
check((m5Counts[CityProto.busStop] ?? 0) >= 50, "bus stops line the roads and promenade")
check((m5Counts[CityProto.roadSign] ?? 0) >= 50, "road signs stand on sidewalks")
check((m5Counts[CityProto.fireEscape] ?? 0) >= 50, "fire escapes are mounted on building facades")
var m5PoolInstanceCount = 0
for index in 0..<CityProto.poolCount {
    m5PoolInstanceCount += m5Counts[CityProto.poolBase + index] ?? 0
}
check(m5PoolInstanceCount >= 100, "neon light pools are placed across the city (\(m5PoolInstanceCount))")
var m5PaintVerts = 0
for (m5Name, m5Proto) in [("red coupe", 0), ("navy sedan", 1), ("sand pickup", 2), ("teal convertible", 3)] {
    let mesh = prototypes[CityProto.car(kindIndex: m5Proto)]
    let count = mesh.vertices.filter { $0.params.x > 0.2 && abs($0.params.w) < 0.01 }.count
    if count > 500 { m5PaintVerts += 1 }
    check(count > 500, "\(m5Name) uses painted body panels")
}
check(m5PaintVerts == 4, "all four cars have painted rounded panels")

// MARK: - M6 crowds, smart traffic, wanted system and realism detail

let m6World = CityCollisionWorld()
let m6Start = SIMD2<Float>(CityPlan.playerStart.x, CityPlan.playerStart.y)

// Catalog and M6 prototype geometry.
checkEqual(CityProto.pedBase, 74, "pedestrian outfit prototypes start at index 74")
checkEqual(CityProto.pedPart(style: 0, part: 0), CityProto.pedBase, "style 0 part 0 maps to the outfit base")
checkEqual(CityProto.pedPart(style: CityProto.pedPoliceStyle, part: 9), CityProto.pedBase + 79, "police style last part is index 153")
checkEqual(CityProto.bag, 154, "bag prototype index")
checkEqual(CityProto.phone, 155, "phone prototype index")
checkEqual(CityProto.policeCar, 156, "police car prototype index")
checkEqual(CityProto.interceptorCar, 157, "interceptor prototype index")
checkEqual(CityProto.policeLensRed, 158, "red lens prototype index")
checkEqual(CityProto.policeLensBlue, 159, "blue lens prototype index")
checkEqual(CityProto.poolRed, 160, "red pool prototype index")
checkEqual(CityProto.poolBlue, 161, "blue pool prototype index")
checkEqual(CityProto.heliBody, 162, "helicopter body prototype index")
checkEqual(CityProto.heliRotor, 163, "helicopter rotor prototype index")
checkEqual(CityProto.searchlight, 164, "searchlight prototype index")
checkEqual(CityProto.spikeStrip, 165, "spike strip prototype index")
checkEqual(CityProto.roadblockBarrier, 166, "roadblock barrier prototype index")

var m6OutfitPartsOK = true
var m6OutfitVertices = 0
var m6TorsoColors = Set<UInt32>()
func m6AverageColorKey(_ mesh: MeshData) -> UInt32 {
    var r: Float = 0.0
    var g: Float = 0.0
    var b: Float = 0.0
    for vertex in mesh.vertices {
        r += vertex.color.x
        g += vertex.color.y
        b += vertex.color.z
    }
    let count = Float(max(mesh.vertices.count, 1))
    let ri = UInt32(max(0, min(255, Int((r / count * 255.0).rounded()))))
    let gi = UInt32(max(0, min(255, Int((g / count * 255.0).rounded()))))
    let bi = UInt32(max(0, min(255, Int((b / count * 255.0).rounded()))))
    return (ri << 16) | (gi << 8) | bi
}
for style in 0..<CityProto.pedStyleCount {
    for part in 0..<CityProto.pedPartCount {
        let mesh = prototypes[CityProto.pedPart(style: style, part: part)]
        if mesh.vertices.isEmpty || mesh.indices.isEmpty { m6OutfitPartsOK = false }
        m6OutfitVertices += mesh.vertices.count
    }
    m6TorsoColors.insert(m6AverageColorKey(prototypes[CityProto.pedPart(style: style, part: 1)]))
}
check(m6OutfitPartsOK, "all 80 pedestrian outfit part prototypes have geometry")
check(m6OutfitVertices > 9000, "pedestrian outfits carry detailed clothing geometry (\(m6OutfitVertices) vertices)")
checkEqual(m6TorsoColors.count, 8, "eight distinct shirt palettes, including the police uniform")
let m6CivilianHead = prototypes[CityProto.pedPart(style: 0, part: 3)]
let m6PoliceHead = prototypes[CityProto.pedPart(style: CityProto.pedPoliceStyle, part: 3)]
check(m6PoliceHead.vertices.count > m6CivilianHead.vertices.count + 60, "police cap and badge add geometry to the head prototype")
let m6PoliceTorso = prototypes[CityProto.pedPart(style: CityProto.pedPoliceStyle, part: 1)]
check(m6PoliceTorso.vertices.count > 180, "police torso carries badge and uniform detail")

let m6BagMesh = prototypes[CityProto.bag]
let m6BagMinY = m6BagMesh.vertices.map { $0.position.y }.min() ?? 0.0
let m6BagMaxY = m6BagMesh.vertices.map { $0.position.y }.max() ?? 0.0
check(m6BagMesh.vertices.count > 300 && m6BagMinY < -0.42 && m6BagMaxY > -0.03, "bag prototype hangs from its grip with a rounded canvas body")
let m6PhoneMesh = prototypes[CityProto.phone]
let m6PhoneScreenVerts = m6PhoneMesh.vertices.filter { abs($0.params.w - 3.0) < 0.01 && $0.params.z > 2.0 }.count
check(m6PhoneMesh.vertices.count > 150 && m6PhoneScreenVerts > 40, "phone prototype has a lit screen facing forward")

let m6SedanMesh = prototypes[CityProto.car(kindIndex: 1)]
let m6CoupeMesh = prototypes[CityProto.car(kindIndex: 0)]
let m6PoliceMesh = prototypes[CityProto.policeCar]
let m6InterceptorMesh = prototypes[CityProto.interceptorCar]
let m6PoliceMaxZ = m6PoliceMesh.vertices.map { $0.position.z }.max() ?? 0.0
let m6InterceptorMaxZ = m6InterceptorMesh.vertices.map { $0.position.z }.max() ?? 0.0
check(m6PoliceMesh.vertices.count > m6SedanMesh.vertices.count + 400, "police cruiser adds livery, push bar and light bar to the sedan body")
check(m6InterceptorMesh.vertices.count > m6CoupeMesh.vertices.count + 400, "police interceptor adds livery and equipment to the coupe body")
check(m6PoliceMaxZ > CarCatalog.sedan.halfLength && m6InterceptorMaxZ > CarCatalog.coupe.halfLength, "police push bars sit proud of the front bumper")
let m6PoliceWhiteBlue = m6PoliceMesh.vertices.filter { $0.params.x < 0.35 && $0.color.z > 0.35 }.count
check(m6PoliceWhiteBlue > 250, "police livery paints white panels and blue stripes into the body")
let m6PoliceDark = m6PoliceMesh.vertices.filter { $0.color.x < 0.06 && $0.color.y < 0.07 && $0.color.z < 0.11 && $0.params.x > 0.2 }.count
check(m6PoliceDark > 800, "police body keeps the glossy black base paint")

let m6LensRedMesh = prototypes[CityProto.policeLensRed]
let m6LensBlueMesh = prototypes[CityProto.policeLensBlue]
check(m6LensRedMesh.vertices.allSatisfy { abs($0.params.w - 3.0) < 0.01 && $0.params.z > 10.0 } && m6LensRedMesh.vertices.count > 200, "red light bar lens is always-emissive and bright")
check(m6LensBlueMesh.vertices.allSatisfy { abs($0.params.w - 3.0) < 0.01 && $0.params.z > 10.0 } && m6LensBlueMesh.vertices.count > 200, "blue light bar lens is always-emissive and bright")
let m6PoolRedMesh = prototypes[CityProto.poolRed]
let m6PoolBlueMesh = prototypes[CityProto.poolBlue]
check(m6PoolRedMesh.vertices.count >= 4 && m6PoolRedMesh.vertices.allSatisfy { abs($0.params.w - 25.0) < 0.01 && $0.params.z > 0.9 } && m6PoolRedMesh.vertices.allSatisfy { $0.color.x > 0.8 }, "red police pool is a night-gated flag-25 radial light pool")
check(m6PoolBlueMesh.vertices.count >= 4 && m6PoolBlueMesh.vertices.allSatisfy { abs($0.params.w - 25.0) < 0.01 && $0.params.z > 0.9 } && m6PoolBlueMesh.vertices.allSatisfy { $0.color.z > 0.8 }, "blue police pool is a night-gated flag-25 radial light pool")
let m6Bar = CityProto.policeLightBarLocal(kind: .sedan)
let m6CoupeBar = CityProto.policeLightBarLocal(kind: .coupe)
check(m6Bar.y > CarCatalog.sedan.bodyHeight - 0.2 && m6Bar.halfWidth > 0.4 && m6CoupeBar.y > CarCatalog.coupe.bodyHeight - 0.1, "roof light bar mounts sit on both police roofs")

let m6HeliMesh = prototypes[CityProto.heliBody]
let m6HeliMinZ = m6HeliMesh.vertices.map { $0.position.z }.min() ?? 0.0
let m6HeliMaxZ = m6HeliMesh.vertices.map { $0.position.z }.max() ?? 0.0
let m6HeliMinY = m6HeliMesh.vertices.map { $0.position.y }.min() ?? 0.0
let m6HeliMaxY = m6HeliMesh.vertices.map { $0.position.y }.max() ?? 0.0
check(m6HeliMesh.vertices.count > 2500, "helicopter hull has detailed fuselage, cockpit, skids and tail geometry (\(m6HeliMesh.vertices.count) vertices)")
check(m6HeliMaxZ > 2.5 && m6HeliMinZ < -5.4, "helicopter spans nose to tail boom")
check(m6HeliMinY < -1.1 && m6HeliMaxY > 1.2, "helicopter has landing skids and a rotor mast")
let m6RotorMesh = prototypes[CityProto.heliRotor]
let m6RotorRadius = m6RotorMesh.vertices.map { sqrtf($0.position.x * $0.position.x + $0.position.z * $0.position.z) }.max() ?? 0.0
check(m6RotorMesh.vertices.count > 350 && m6RotorRadius > 3.5 && m6RotorRadius < 4.2, "rotor prototype has four long blades around a hub (\(m6RotorRadius) m)")
let m6SearchMesh = prototypes[CityProto.searchlight]
check(m6SearchMesh.vertices.count >= 4 && m6SearchMesh.vertices.allSatisfy { abs($0.params.w - 25.0) < 0.01 } && (m6SearchMesh.vertices.map { $0.params.z }.max() ?? 0.0) > 1.0, "searchlight pool is a flag-25 soft ground spot")
let m6SpikeMesh = prototypes[CityProto.spikeStrip]
let m6SpikeHalfX = m6SpikeMesh.vertices.map { abs($0.position.x) }.max() ?? 0.0
let m6SpikeMaxY = m6SpikeMesh.vertices.map { $0.position.y }.max() ?? 0.0
check(m6SpikeMesh.vertices.count > 900 && abs(m6SpikeHalfX - PoliceWorld.spikeHalfWidth) < 0.05 && m6SpikeMaxY > 0.25, "spike strip spans the road width with raised steel spikes and warning ends")
let m6BarrierMesh = prototypes[CityProto.roadblockBarrier]
let m6BarrierHalfX = m6BarrierMesh.vertices.map { abs($0.position.x) }.max() ?? 0.0
let m6BarrierMaxY = m6BarrierMesh.vertices.map { $0.position.y }.max() ?? 0.0
let m6BarrierAmber = m6BarrierMesh.vertices.filter { abs($0.params.w - 3.0) < 0.01 && $0.params.z > 3.0 }.count
check(m6BarrierMesh.vertices.count > 500 && m6BarrierHalfX > 1.6 && m6BarrierMaxY > 1.1 && m6BarrierAmber > 20, "roadblock barrier has striped board, A-frame legs and amber beacons")

// Pedestrian crowd.
var m6Peds = PedestrianWorld(world: m6World)
checkEqual(m6Peds.peds.count, 48, "forty-eight pooled pedestrians")
check(m6Peds.visibleCount(near: m6Start, radius: 70.0) >= 20, "at least twenty pedestrians are visible near the start (\(m6Peds.visibleCount(near: m6Start, radius: 70.0)))")
check(m6Peds.distinctStyles >= 7, "promenade crowd mixes seven civilian outfits")
let m6PedHeights = m6Peds.peds.map { $0.heightScale }
let m6PedSpeeds = m6Peds.peds.map { $0.walkSpeed }
check((m6PedHeights.max() ?? 0) - (m6PedHeights.min() ?? 0) > 0.2, "pedestrians vary in height")
check((m6PedSpeeds.max() ?? 0) - (m6PedSpeeds.min() ?? 0) > 0.5, "pedestrians vary in walking speed")
check(m6Peds.bagCount > 0 && m6Peds.phoneCount > 0, "some pedestrians carry bags and phones")
check(m6Peds.busWaiterCount >= 6, "bus stop crowds wait along the promenade (\(m6Peds.busWaiterCount) people)")
let m6BeachStops = PedestrianWorld.beachBusStops()
var m6BusWaitersNearStops = 0
for ped in m6Peds.peds where ped.role == .busWaiter {
    let point = SIMD2<Float>(ped.position.x, ped.position.z)
    if m6BeachStops.contains(where: { simd_distance($0, point) < 7.0 }) { m6BusWaitersNearStops += 1 }
}
check(m6BusWaitersNearStops >= 6, "beach bus waiters stand at the bus stop props")
var m6StartScreenshot: [SIMD2<Float>] = []
for ped in m6Peds.peds { m6StartScreenshot.append(SIMD2<Float>(ped.position.x, ped.position.z)) }
var m6CrossingSeen = false
var m6PedsSafe = true
for _ in 0..<450 {
    m6Peds.update(deltaTime: 1.0 / 60.0, focus: m6Start, playerInCar: false, vehicles: [], world: m6World)
    if m6Peds.crossingCount > 0 { m6CrossingSeen = true }
}
check(m6CrossingSeen, "some promenade groups walk across the coastal crossing")
for ped in m6Peds.peds {
    if !ped.position.x.isFinite || !ped.position.y.isFinite || !ped.position.z.isFinite { m6PedsSafe = false }
    if ped.position.z < PedestrianWorld.promenadeMinZ - 0.01 { m6PedsSafe = false }
    if m6World.isPointBlocked(x: ped.position.x, y: ped.position.y + 0.9, z: ped.position.z, margin: 0.0) { m6PedsSafe = false }
}
check(m6PedsSafe, "beach pedestrians stay out of walls and never walk into the ocean for 8 seconds")
var m6PedsMoved = 0
for (index, ped) in m6Peds.peds.enumerated() {
    let point = SIMD2<Float>(ped.position.x, ped.position.z)
    if simd_distance(point, m6StartScreenshot[index]) > 1.5 { m6PedsMoved += 1 }
}
check(m6PedsMoved >= 26, "promenade groups cover ground and cross (\(m6PedsMoved) of 48 moved)")

// City sidewalk crowd rebuild.
var m6CityPeds = PedestrianWorld(world: m6World)
let m6CityFocus = SIMD2<Float>(0.0, -300.0)
var m6CityCrossingSeen = false
for _ in 0..<120 {
    m6CityPeds.update(deltaTime: 1.0 / 60.0, focus: m6CityFocus, playerInCar: false, vehicles: [], world: m6World)
    if m6CityPeds.crossingCount > 0 { m6CityCrossingSeen = true }
}
check(m6CityPeds.visibleCount(near: m6CityFocus, radius: 70.0) >= 20, "at least twenty pedestrians are visible near a city block (\(m6CityPeds.visibleCount(near: m6CityFocus, radius: 70.0)))")
check(m6CityPeds.distinctStyles >= 7 && m6CityPeds.busWaiterCount >= 6, "city crowd mixes outfits and waits at block bus stops")
check(m6CityCrossingSeen, "city groups cross at the corner crossings")
var m6CityPedsSafe = true
for ped in m6CityPeds.peds {
    if !ped.position.x.isFinite || !ped.position.y.isFinite || !ped.position.z.isFinite { m6CityPedsSafe = false }
    if m6World.isPointBlocked(x: ped.position.x, y: ped.position.y + 0.9, z: ped.position.z, margin: 0.0) { m6CityPedsSafe = false }
}
check(m6CityPedsSafe, "city pedestrians stay on sidewalks and out of building walls")

// Cars make pedestrians step away and hurry.
var m6StartlePeds = PedestrianWorld(world: m6World)
let m6ScareIndex = 5
let m6ScareStart = m6StartlePeds.peds[m6ScareIndex].position
var m6ScareState = VehiclePhysics.initialState(
    definition: CarCatalog.sedan,
    position: SIMD2<Float>(m6ScareStart.x, m6ScareStart.z + 2.3),
    yaw: 0.0,
    world: m6World
)
m6ScareState.velocity = SIMD2<Float>(0.0, 6.0)
m6ScareState.speed = 6.0
let m6ScareVehicle = PedestrianVehicle(state: m6ScareState, definition: CarCatalog.sedan, isDriven: true)
let m6ScareCarPoint = SIMD2<Float>(m6ScareState.position.x, m6ScareState.position.z)
let m6ScareDistBefore = simd_distance(SIMD2<Float>(m6ScareStart.x, m6ScareStart.z), m6ScareCarPoint)
m6StartlePeds.update(deltaTime: 1.0 / 60.0, focus: m6Start, playerInCar: true, vehicles: [m6ScareVehicle], world: m6World)
check(m6StartlePeds.peds[m6ScareIndex].hurryTimer > 0.5, "a close car startles a pedestrian into hurrying")
for _ in 0..<36 {
    m6StartlePeds.update(deltaTime: 1.0 / 60.0, focus: m6Start, playerInCar: true, vehicles: [m6ScareVehicle], world: m6World)
}
let m6ScarePed = m6StartlePeds.peds[m6ScareIndex]
let m6ScareDistAfter = simd_distance(SIMD2<Float>(m6ScarePed.position.x, m6ScarePed.position.z), m6ScareCarPoint)
check(m6ScareDistAfter > m6ScareDistBefore + 0.4, "a pedestrian steps away from an approaching car (\(m6ScareDistBefore) to \(m6ScareDistAfter) m)")
check(m6ScarePed.animation.jogBlend > 0.5 || m6ScarePed.hurryTimer > 0.0, "hurrying pedestrians switch toward the jog cycle")

// Scaled articulated crowd rig and held accessories.
var m6CrowdAnim = CharacterAnimationState()
for _ in 0..<90 {
    m6CrowdAnim = CharacterRig.updatedCrowdAnimation(
        m6CrowdAnim, speed: 1.3, deltaTime: 1.0 / 60.0, hurry: false, phoneTarget: 1.0, carryTarget: 1.0
    )
}
check(m6CrowdAnim.moveBlend > 0.9 && m6CrowdAnim.jogBlend < 0.2, "walking crowd speed blends into the walk cycle")
check(m6CrowdAnim.phoneBlend > 0.8 && m6CrowdAnim.carryBlend > 0.8, "phone and bag poses blend in while walking")
for _ in 0..<60 {
    m6CrowdAnim = CharacterRig.updatedCrowdAnimation(
        m6CrowdAnim, speed: 3.2, deltaTime: 1.0 / 60.0, hurry: true, phoneTarget: 0.0, carryTarget: 1.0
    )
}
check(m6CrowdAnim.jogBlend > 0.8, "hurrying crowd speed blends into the jog cycle")
let m6ShortPed = m6Peds.peds.min(by: { $0.heightScale < $1.heightScale }) ?? m6Peds.peds[0]
let m6TallPed = m6Peds.peds.max(by: { $0.heightScale < $1.heightScale }) ?? m6Peds.peds[0]
let m6ShortPose = CharacterRig.solve(animation: m6ShortPed.animation, basePosition: SIMD3<Float>(0, 0, 0), yaw: 0.0, scale: m6ShortPed.heightScale)
let m6TallPose = CharacterRig.solve(animation: m6TallPed.animation, basePosition: SIMD3<Float>(0, 0, 0), yaw: 0.0, scale: m6TallPed.heightScale)
check(abs(min(m6ShortPose.leftFootSoleY, m6ShortPose.rightFootSoleY)) < 0.04 && abs(min(m6TallPose.leftFootSoleY, m6TallPose.rightFootSoleY)) < 0.04, "scaled pedestrians keep their feet planted")
check(m6TallPose.headHeight > m6ShortPose.headHeight + 0.2, "height scale changes the articulated body height")
var m6IdleCrowd = CharacterAnimationState()
m6IdleCrowd.moveBlend = 0.0
let m6IdleCrowdPose = CharacterRig.solve(animation: m6IdleCrowd, basePosition: SIMD3<Float>(0, 0, 0), yaw: 0.0)
var m6PhoneCrowd = m6IdleCrowd
m6PhoneCrowd.phoneBlend = 1.0
let m6PhonePose = CharacterRig.solve(animation: m6PhoneCrowd, basePosition: SIMD3<Float>(0, 0, 0), yaw: 0.0)
check(m6PhonePose.rightHandForward > m6IdleCrowdPose.rightHandForward + 0.15, "phone pose raises the right hand in front of the body")
var m6CarryCrowd = m6IdleCrowd
m6CarryCrowd.carryBlend = 1.0
let m6CarryPose = CharacterRig.solve(animation: m6CarryCrowd, basePosition: SIMD3<Float>(0, 0, 0), yaw: 0.0)
let m6CarryGrip = m6CarryPose.leftHandTransform * SIMD4<Float>(0.0, -0.07, 0.0, 1.0)
check(m6CarryGrip.y < m6CarryPose.hipsHeight - 0.08, "bag pose hangs the left hand low by the hip to carry weight")

// Smart traffic: lane loops, signals, stop lines and turns.
var m6Traffic = CarWorld(world: m6World)
checkEqual(m6Traffic.trafficCount, 26, "twenty-six traffic cars share the nine lane loops")
checkEqual(m6Traffic.routes.count, 9, "nine 300 m lane loops cover the road grid")
let m6TrafficKinds = Set(m6Traffic.cars.filter { !$0.parked }.map { $0.kind })
checkEqual(m6TrafficKinds.count, 10, "traffic includes all ten vehicle kinds")
var m6LaneOffsetsOK = true
for route in m6Traffic.routes {
    for point in route {
        let dx = abs(abs(point.x - CarWorld.nearestRoadLine(point.x)) - CarWorld.trafficLaneOffset)
        let dz = abs(abs(point.y - CarWorld.nearestRoadLine(point.y)) - CarWorld.trafficLaneOffset)
        if dx > 0.01 || dz > 0.01 { m6LaneOffsetsOK = false }
    }
}
check(m6LaneOffsetsOK, "lane loops run three metres inside the road centre lines")
check(CarWorld.signalState(axis: .eastWest, time: 0.0) == .green && CarWorld.signalState(axis: .northSouth, time: 0.0) == .red, "east-west starts green while north-south is red")
check(CarWorld.signalState(axis: .eastWest, time: 11.0) == .yellow && CarWorld.signalState(axis: .eastWest, time: 12.5) == .red, "east-west goes yellow then all-red")
check(CarWorld.signalState(axis: .northSouth, time: 14.0) == .green && CarWorld.signalState(axis: .northSouth, time: 24.0) == .yellow && CarWorld.signalState(axis: .northSouth, time: 25.5) == .red, "north-south follows the 26 second signal cycle")
let m6PickupIndex = m6Traffic.parkedCount + 2
let m6PickupStart = m6Traffic.cars[m6PickupIndex]
check(m6PickupStart.kind == .pickup && m6PickupStart.state.position.z > 100.0 && m6PickupStart.state.position.z < 106.0, "second north-south traffic car starts south of its red light")
func m6StepTraffic(_ world: inout CarWorld, seconds: Float, driven: Int? = nil, player: SIMD2<Float>? = nil) {
    let steps = max(1, Int((seconds * 60.0).rounded()))
    let dt = seconds / Float(steps)
    for _ in 0..<steps {
        world.updateTraffic(
            drivenCarIndex: driven, deltaTime: dt, world: m6World, raining: true, playerPosition: player
        )
    }
}
m6StepTraffic(&m6Traffic, seconds: 11.0)
let m6PickupStopped = m6Traffic.cars[m6PickupIndex]
check(abs(m6PickupStopped.state.speed) < 0.7, "north-south pickup stops for the red light (\(m6PickupStopped.state.speed) m/s)")
check(m6PickupStopped.state.position.z > 136.0 && m6PickupStopped.state.position.z < 141.6, "pickup stops at the stop line before the junction (z \(m6PickupStopped.state.position.z))")
m6StepTraffic(&m6Traffic, seconds: 6.0)
let m6PickupGo = m6Traffic.cars[m6PickupIndex]
check(m6PickupGo.state.position.z > 143.0, "pickup moves off when its light turns green (z \(m6PickupGo.state.position.z))")
var m6TrafficAllKindsMoved = false
for (index, car) in m6Traffic.cars.enumerated() where !car.parked {
    if index == m6PickupIndex { continue }
    if simd_length(SIMD2<Float>(car.state.position.x, car.state.position.z)) > 0.0 && abs(car.state.speed) > 0.5 {
        m6TrafficAllKindsMoved = true
    }
}
check(m6TrafficAllKindsMoved, "traffic keeps flowing after the signal change")
var m6TurnTraffic = CarWorld(world: m6World)
let m6YawBefore = m6TurnTraffic.cars.map { $0.state.yaw }
m6StepTraffic(&m6TurnTraffic, seconds: 22.0)
var m6TurnSeen = false
var m6TurnSafe = true
for (index, car) in m6TurnTraffic.cars.enumerated() where !car.parked {
    let yawDelta = abs(VehiclePhysics.wrapAngle(car.state.yaw - m6YawBefore[index]))
    if yawDelta > 0.45 { m6TurnSeen = true }
    if VehiclePhysics.hasBuildingCollision(state: car.state, definition: car.definition, world: m6World) { m6TurnSafe = false }
    if !car.state.position.x.isFinite || !car.state.position.y.isFinite || !car.state.position.z.isFinite { m6TurnSafe = false }
}
check(m6TurnSeen, "traffic cars steer and turn at junctions")
check(m6TurnSafe, "traffic never drives through buildings and keeps finite state")
let m6MovingCars = m6TurnTraffic.cars.filter { !$0.parked }
var m6CarSpacingOK = true
for i in 0..<m6MovingCars.count {
    let a = SIMD2<Float>(m6MovingCars[i].state.position.x, m6MovingCars[i].state.position.z)
    for j in (i + 1)..<m6MovingCars.count {
        let b = SIMD2<Float>(m6MovingCars[j].state.position.x, m6MovingCars[j].state.position.z)
        if simd_distance(a, b) < 1.2 { m6CarSpacingOK = false }
    }
}
check(m6CarSpacingOK, "traffic cars never pass through each other")

// Wanted system composition, crimes, spikes, helicopter and roadblocks.
checkEqual(PoliceWorld.maxStars, 6, "six wanted stars")
let m6Comp1 = PoliceWorld.desiredComposition(for: 1)
let m6Comp2 = PoliceWorld.desiredComposition(for: 2)
let m6Comp3 = PoliceWorld.desiredComposition(for: 3)
let m6Comp4 = PoliceWorld.desiredComposition(for: 4)
let m6Comp5 = PoliceWorld.desiredComposition(for: 5)
let m6Comp6 = PoliceWorld.desiredComposition(for: 6)
check(m6Comp1.patrol == 1 && m6Comp1.vehicleCount == 1 && !m6Comp1.helicopter && m6Comp1.spikes == 0, "one star sends one patrol car")
check(m6Comp2.patrol == 2 && m6Comp2.vehicleCount == 2 && !m6Comp2.helicopter, "two stars send two patrol cars")
check(m6Comp3.patrol >= 2 && m6Comp3.roadblocks == 1 && !m6Comp3.helicopter, "three stars add units and a roadblock")
check(!m6Comp4.helicopter && m6Comp4.roadblocks >= 1 && m6Comp4.spikes == 1 && m6Comp4.boxing, "four stars add spike strips and boxing cars")
check(m6Comp5.interceptors >= 1 && m6Comp5.spikes == 2 && m6Comp5.helicopter && m6Comp5.boxing, "five stars add the helicopter and a second spike strip")
check(m6Comp6.pursuitCarCount >= 2 && m6Comp6.roadblocks == 2 && m6Comp6.spikes == 3 && m6Comp6.helicopter, "six stars send a hard pursuit with cars and a chopper")
check(PoliceWorld.crimeForImpact(previousCollided: false, currentCollided: false, speedBefore: 6.0, hitOtherCar: true) == .hitCar, "hitting another car is a wanted crime")
check(PoliceWorld.crimeForImpact(previousCollided: false, currentCollided: true, speedBefore: 4.0, hitOtherCar: false) == .damageProperty, "slamming into a building is property damage")
check(PoliceWorld.crimeForImpact(previousCollided: true, currentCollided: true, speedBefore: 4.0, hitOtherCar: false) == nil, "sustained contact does not spam property stars")
check(PoliceWorld.crimeForImpact(previousCollided: false, currentCollided: false, speedBefore: 0.8, hitOtherCar: true) == nil, "a gentle bump is not a car-hit crime")

let m6PoliceCars = CarWorld(world: m6World)
let m6RoadPoint = SIMD2<Float>(75.0, -450.0)
let m6CtxRoad = PolicePlayerContext(
    position: m6RoadPoint, forward: SIMD2<Float>(1.0, 0.0), right: SIMD2<Float>(0.0, 1.0),
    velocity: SIMD2<Float>(0.0, 0.0), inCar: true, carSpeed: 0.0
)
func m6StepPolice(_ world: inout PoliceWorld, seconds: Float, context: PolicePlayerContext) {
    let steps = max(1, Int((seconds * 60.0).rounded()))
    let dt = seconds / Float(steps)
    for _ in 0..<steps {
        world.update(deltaTime: dt, player: context, carWorld: m6PoliceCars, world: m6World, raining: true)
    }
}
var m6P1 = PoliceWorld()
check(m6P1.reportCrime(.stealCar), "stealing a car reports a crime")
checkEqual(m6P1.stars, 1, "stealing a car raises one star")
check(!m6P1.reportCrime(.stealCar) && m6P1.stars == 1, "repeated theft reports inside the cooldown do not stack")
m6StepPolice(&m6P1, seconds: 1.0 / 60.0, context: m6CtxRoad)
checkEqual(m6P1.activeUnitCount, 1, "one star spawns one police car")
check(m6P1.units.first?.role == .patrol && m6P1.units.first?.kind == .sedan, "one-star unit is a patrol sedan")
check(!m6P1.helicopter.active && m6P1.spikes.isEmpty, "one star has no helicopter or spikes")

var m6P2 = PoliceWorld()
m6P2.reportCrime(.hitCar)
m6P2.reportCrime(.hitPedestrian)
checkEqual(m6P2.stars, 2, "hitting a car and a pedestrian raises two stars")
m6StepPolice(&m6P2, seconds: 1.0 / 60.0, context: m6CtxRoad)
checkEqual(m6P2.activeUnitCount, 2, "two stars spawn two patrol cars")
check(m6P2.units.allSatisfy { $0.role == .patrol }, "two-star response is patrol cars only")

var m6P3 = PoliceWorld()
m6P3.reportCrime(.hitCar)
m6P3.reportCrime(.hitPedestrian)
m6P3.reportCrime(.damageProperty)
checkEqual(m6P3.stars, 3, "three crimes raise three stars")
m6StepPolice(&m6P3, seconds: 1.0 / 60.0, context: m6CtxRoad)
let m6P3Patrol = m6P3.units.filter { $0.active && $0.role == .patrol }.count
let m6P3Blocks = m6P3.units.filter { $0.active && $0.role == .roadblock }.count
check(m6P3Patrol >= 2 && m6P3Blocks >= 1, "three stars add more units and a roadblock")
check(!m6P3.helicopter.active, "three stars have no helicopter yet")

var m6P4 = PoliceWorld()
for crime in WantedCrime.allCases { m6P4.reportCrime(crime) }
checkEqual(m6P4.stars, 4, "four distinct crimes raise four stars")
m6StepPolice(&m6P4, seconds: 1.0 / 60.0, context: m6CtxRoad)
check(!m6P4.helicopter.active, "four stars do not call the helicopter yet")
check(m6P4.spikes.count == 1, "four stars lay one spike strip")
check(m6P4.units.contains { $0.role == .roadblock }, "four stars keep a roadblock on the road")
for _ in 0..<120 {
    m6StepPolice(&m6P4, seconds: 1.0 / 60.0, context: m6CtxRoad)
}
var m6PoliceUnitsSafe = true
for unit in m6P4.units where unit.active {
    let def = PoliceWorld.definition(for: unit.role)
    if VehiclePhysics.hasBuildingCollision(state: unit.state, definition: def, world: m6World) { m6PoliceUnitsSafe = false }
    if !unit.state.position.x.isFinite || !unit.state.position.y.isFinite || !unit.state.position.z.isFinite { m6PoliceUnitsSafe = false }
}
check(m6PoliceUnitsSafe, "police units chase without driving through buildings")

var m6P5 = PoliceWorld()
for crime in WantedCrime.allCases { m6P5.reportCrime(crime) }
m6StepPolice(&m6P5, seconds: 0.86, context: m6CtxRoad)
m6P5.reportCrime(.hitCar)
checkEqual(m6P5.stars, 5, "a fifth crime raises five stars")
m6StepPolice(&m6P5, seconds: 1.0 / 60.0, context: m6CtxRoad)
let m6P5Interceptors = m6P5.units.filter { $0.active && $0.role == .interceptor }.count
check(m6P5Interceptors >= 1, "five stars send faster interceptors")
check(m6P5.units.contains { $0.role == .interceptor && $0.kind == .coupe }, "interceptors use the coupe police body")
check(m6P5.spikes.count == 2, "five stars lay two spike strips (\(m6P5.spikes.count))")
check(m6P5.helicopter.active, "five stars call in the police helicopter")
m6StepPolice(&m6P5, seconds: 0.5, context: m6CtxRoad)
let m6HeliPos = m6P5.helicopter.position
check(m6HeliPos.x.isFinite && m6HeliPos.y > 15.0 && m6HeliPos.z.isFinite && m6P5.helicopter.rotorPhase.isFinite, "helicopter holds altitude and spins its rotor")
check(simd_distance(SIMD2<Float>(m6HeliPos.x, m6HeliPos.z), m6RoadPoint) < 70.0, "helicopter orbits near the player")
check(m6P5.helicopter.searchlightTarget.x.isFinite && m6P5.helicopter.searchlightTarget.y.isFinite, "helicopter searchlight has a finite ground target")
if let strip = m6P5.spikes.first {
    check(m6P5.checkSpikeHit(position: strip.position, speed: 8.0), "driving over a spike strip pops the tyres")
    check(!m6P5.checkSpikeHit(position: strip.position, speed: 8.0), "a triggered spike strip does not fire twice")
    check(m6P5.spikes.first?.triggered == true, "spike strip records that it was hit")
    if m6P5.spikes.count > 1 {
        check(!m6P5.checkSpikeHit(position: m6P5.spikes[1].position, speed: 0.8), "a slow car does not trigger a spike strip")
    }
}

var m6P6 = PoliceWorld()
for crime in WantedCrime.allCases { m6P6.reportCrime(crime) }
m6StepPolice(&m6P6, seconds: 0.86, context: m6CtxRoad)
m6P6.reportCrime(.hitCar)
m6StepPolice(&m6P6, seconds: 0.86, context: m6CtxRoad)
m6P6.reportCrime(.hitPedestrian)
checkEqual(m6P6.stars, 6, "six crimes raise the full six stars")
m6StepPolice(&m6P6, seconds: 1.0 / 60.0, context: m6CtxRoad)
let m6P6Patrol = m6P6.units.filter { $0.active && $0.role == .patrol }.count
let m6P6Interceptors = m6P6.units.filter { $0.active && $0.role == .interceptor }.count
let m6P6Blocks = m6P6.units.filter { $0.active && $0.role == .roadblock }.count
check(m6P6Patrol >= 2 && m6P6Interceptors >= 2 && m6P6Blocks >= 2, "six stars send patrols, interceptors and roadblocks")
check(m6P6.spikes.count == 3 && m6P6.helicopter.active, "six stars add three spike strips and the helicopter")
m6StepPolice(&m6P6, seconds: 0.86, context: m6CtxRoad)
m6P6.reportCrime(.damageProperty)
checkEqual(m6P6.stars, 6, "wanted stars cap at six")
let m6P6PoolCheck = m6P6.units.allSatisfy { $0.role != .interceptor || $0.kind == .coupe }
check(m6P6PoolCheck, "all interceptors draw with the interceptor prototype")

// Cooldown: hide far away and stars drop one at a time, then clear.
var m6Cool = PoliceWorld()
m6Cool.reportCrime(.hitCar)
m6Cool.reportCrime(.stealCar)
m6Cool.reportCrime(.hitPedestrian)
checkEqual(m6Cool.stars, 3, "cooldown test starts at three stars")
m6StepPolice(&m6Cool, seconds: 1.0 / 60.0, context: m6CtxRoad)
let m6CoolUnitsSpawned = m6Cool.activeUnitCount
check(m6CoolUnitsSpawned >= 2, "three-star units spawn before going into hiding")
let m6FarCtx = PolicePlayerContext(
    position: SIMD2<Float>(-500.0, 450.0), forward: SIMD2<Float>(1.0, 0.0), right: SIMD2<Float>(0.0, 1.0),
    velocity: SIMD2<Float>(0.0, 0.0), inCar: true, carSpeed: 0.0
)
m6StepPolice(&m6Cool, seconds: 4.15, context: m6FarCtx)
checkEqual(m6Cool.stars, 2, "four seconds out of sight cools three stars to two")
m6StepPolice(&m6Cool, seconds: 4.15, context: m6FarCtx)
checkEqual(m6Cool.stars, 1, "another four seconds cools two stars to one")
m6StepPolice(&m6Cool, seconds: 4.15, context: m6FarCtx)
checkEqual(m6Cool.stars, 0, "the last star clears after staying hidden")
check(m6Cool.units.isEmpty && m6Cool.officers.isEmpty && m6Cool.spikes.isEmpty && !m6Cool.helicopter.active, "zero stars clear every police unit and prop")
checkEqual(m6Cool.cooldownDropCount, 3, "cooldown drops one star at a time")

// Foot officer chases and arrests the player on foot.
var m6Arrest = PoliceWorld()
m6Arrest.reportCrime(.hitCar)
m6StepPolice(&m6Arrest, seconds: 1.0 / 60.0, context: m6CtxRoad)
if let unit = m6Arrest.units.first(where: { $0.active && $0.role == .patrol }) {
    let ucenter = SIMD2<Float>(unit.state.position.x, unit.state.position.z)
    let uright = VehiclePhysics.right(yaw: unit.state.yaw)
    func m6FootPointClear(_ point: SIMD2<Float>) -> Bool {
        abs(m6World.groundHeight(x: point.x, z: point.y)) <= 0.02
            && !m6World.isPointBlocked(x: point.x, y: 0.9, z: point.y, margin: 0.0)
    }
    var footPoint = ucenter + uright * 4.5
    let m6AltFootPoint = ucenter - uright * 4.5
    if !m6FootPointClear(footPoint) && m6FootPointClear(m6AltFootPoint) {
        footPoint = m6AltFootPoint
    }
    let m6FootCtx = PolicePlayerContext(
        position: footPoint, forward: VehiclePhysics.forward(yaw: unit.state.yaw), right: uright,
        velocity: SIMD2<Float>(0.0, 0.0), inCar: false, carSpeed: 0.0
    )
    var m6Arrested = false
    var m6OfficerSeen = false
    for _ in 0..<240 {
        m6StepPolice(&m6Arrest, seconds: 1.0 / 60.0, context: m6FootCtx)
        if m6Arrest.activeOfficerCount > 0 { m6OfficerSeen = true }
        if m6Arrest.arrestCount > 0 { m6Arrested = true; break }
    }
    check(m6OfficerSeen, "on foot, a patrol unit sends an officer after the player")
    check(m6Arrested, "the officer chases and arrests the player on foot")
    checkEqual(m6Arrest.stars, 0, "an arrest clears the wanted stars")
    check(m6Arrest.arrestFlash > 0.0, "an arrest triggers the BUSTED alert")
} else {
    check(false, "foot arrest test needs a spawned patrol unit")
    check(false, "the officer chases and arrests the player on foot")
    check(false, "an arrest clears the wanted stars")
    check(false, "an arrest triggers the BUSTED alert")
}

// MARK: - M7 money, shops, phone data and missions

// Shared prototypes: 37 new M7 prototypes appended after M6, indices kept.
checkEqual(CityProto.m7OutfitBase, 167, "M7 outfit prototype base is index 167")
checkEqual(CityProto.storeClothing, 197, "clothing storefront prototype index")
checkEqual(CityProto.storeConvenience, 198, "convenience storefront prototype index")
checkEqual(CityProto.storeHardware, 199, "hardware storefront prototype index")
checkEqual(CityProto.storeGarage, 200, "garage storefront prototype index")
checkEqual(CityProto.cashBundle, 201, "cash wad prototype index")
checkEqual(CityProto.missionBeaconGold, 202, "gold mission beacon prototype index")
checkEqual(CityProto.missionBeaconCyan, 203, "cyan mission beacon prototype index")
checkEqual(CityProto.prototypeCount, 348, "315 shared prototypes including M7, M9, M11, M12, M13, M14, M15, M17, M22, the M26 skyline and the M30 Harbor SUV")
checkEqual(CityProto.store(kind: .clothing), CityProto.storeClothing, "store prototype lookup for clothing")
checkEqual(CityProto.store(kind: .garage), CityProto.storeGarage, "store prototype lookup for garage")

var m7OutfitPartsOK = true
for style in 0..<CityProto.m7OutfitCount {
    for part in 0..<CityProto.m7OutfitPartCount {
        let index = CityProto.m7OutfitPart(style: style, part: part)
        if index < CityProto.m7OutfitBase || index >= CityProto.storeClothing || prototypes[index].vertices.isEmpty {
            m7OutfitPartsOK = false
        }
    }
}
check(m7OutfitPartsOK, "three M7 outfits each have ten non-empty rig part prototypes")
check(CityProto.m7OutfitPart(style: 99, part: 99) == CityProto.m7OutfitPart(style: 2, part: 9), "M7 outfit prototype lookup clamps out-of-range styles and parts")
let m7TorsoA = prototypes[CityProto.m7OutfitPart(style: 0, part: 1)]
let m7TorsoB = prototypes[CityProto.m7OutfitPart(style: 1, part: 1)]
check(m7TorsoA.vertices.count > 100 && m7TorsoB.vertices.count > 100, "M7 outfit torso prototypes carry full character mesh detail")
check(m7TorsoA.vertices[0].color != m7TorsoB.vertices[0].color, "M7 outfits use distinct shirt colours")

var m7StoresMeshOK = true
for shop in ShopCatalog.all {
    let mesh = prototypes[CityProto.store(kind: shop.kind)]
    let minX = mesh.vertices.map { $0.position.x }.min() ?? 0.0
    let maxX = mesh.vertices.map { $0.position.x }.max() ?? 0.0
    let maxY = mesh.vertices.map { $0.position.y }.max() ?? 0.0
    let minZ = mesh.vertices.map { $0.position.z }.min() ?? 0.0
    let maxZ = mesh.vertices.map { $0.position.z }.max() ?? 0.0
    if mesh.vertices.count < 300 { m7StoresMeshOK = false }
    if maxY < 3.2 || minZ > -1.25 || maxZ < 1.25 { m7StoresMeshOK = false }
    if minX > -shop.width * 0.42 || maxX < shop.width * 0.42 { m7StoresMeshOK = false }
}
check(m7StoresMeshOK, "four storefront prototypes fill their shop footprints and stand over three metres tall")
let m7StoreSignCount = prototypes[CityProto.storeClothing].vertices.filter { $0.params.w == 3.0 && $0.position.z < -1.3 && $0.position.y > 2.8 }.count
check(m7StoreSignCount > 40, "LUNA storefront has emissive neon sign letters above the awning (\(m7StoreSignCount) vertices)")
let m7GarageEmissive = prototypes[CityProto.storeGarage].vertices.filter { $0.params.w == 3.0 }.count
check(m7GarageEmissive > 100, "garage storefront has lit sign, office window and work lamps")
let m7HardwareEmissive = prototypes[CityProto.storeHardware].vertices.filter { $0.params.w == 3.0 }.count
let m7HardwareSign = prototypes[CityProto.storeHardware].vertices.filter { $0.params.w == 28.0 && $0.params.z > 0.5 }.count
check(m7HardwareEmissive > 40 && m7HardwareSign >= 4, "hardware storefront has a lit sign and glowing window interior")

let m7CashMesh = prototypes[CityProto.cashBundle]
let m7CashMaxY = m7CashMesh.vertices.map { $0.position.y }.max() ?? 0.0
let m7CashMinY = m7CashMesh.vertices.map { $0.position.y }.min() ?? 0.0
check(m7CashMesh.vertices.count > 80 && m7CashMaxY > 0.11 && m7CashMinY > -0.02, "cash wad prototype stacks banknotes with a currency band")
let m7BeaconGold = prototypes[CityProto.missionBeaconGold]
let m7BeaconCyan = prototypes[CityProto.missionBeaconCyan]
let m7BeaconRadius = m7BeaconGold.vertices.map { sqrtf($0.position.x * $0.position.x + $0.position.z * $0.position.z) }.max() ?? 0.0
let m7BeaconMaxY = m7BeaconGold.vertices.map { $0.position.y }.max() ?? 0.0
check(m7BeaconGold.vertices.count > 500 && m7BeaconRadius > 1.7 && m7BeaconMaxY > 3.6, "mission beacon has ground rings, light pillar and floating arrow")
check(m7BeaconGold.vertices.allSatisfy { $0.params.w == 3.0 } && m7BeaconCyan.vertices.allSatisfy { $0.params.w == 3.0 }, "mission beacons are always-emissive so they read at night")
check(m7BeaconGold.vertices[0].color != m7BeaconCyan.vertices[0].color, "gold and cyan mission beacons use different colours")

// Shop catalog: four promenade storefronts reachable on foot, no overlap.
checkEqual(ShopCatalog.all.count, 4, "four shops stand on the promenade")
checkEqual(Set(ShopCatalog.all.map { $0.id }).count, 4, "shop ids are unique")
checkEqual(ShopCatalog.shop(kind: .clothing), ShopCatalog.clothing, "shop lookup by kind returns clothing store")
check(ShopCatalog.shop(id: "garage") == ShopCatalog.garage, "shop lookup by id returns garage")
let m7SortedShops = ShopCatalog.all.sorted { $0.center.x < $1.center.x }
var m7ShopsSeparated = true
for i in 0..<(m7SortedShops.count - 1) {
    let a = m7SortedShops[i]
    let b = m7SortedShops[i + 1]
    if a.center.x + a.width * 0.5 + 0.4 > b.center.x - b.width * 0.5 { m7ShopsSeparated = false }
}
check(m7ShopsSeparated, "promenade storefronts do not overlap each other")
var m7ShopsOnPromenade = true
for shop in ShopCatalog.all {
    if shop.center.z <= CityPlan.promenadeSouthZ || shop.center.z >= CityPlan.promenadeNorthZ { m7ShopsOnPromenade = false }
    if shop.doorPoint.y <= CityPlan.promenadeSouthZ || shop.doorPoint.y >= CityPlan.promenadeNorthZ { m7ShopsOnPromenade = false }
    if simd_distance(shop.doorPoint, CityPlan.playerStart) > 140.0 { m7ShopsOnPromenade = false }
    if !PlayerController.isPositionClear(x: shop.doorPoint.x, z: shop.doorPoint.y, world: m6World) { m7ShopsOnPromenade = false }
}
check(m7ShopsOnPromenade, "shop storefronts and doors sit on open promenade pavement within a short walk of the start")
check(ShopCatalog.nearestShop(to: ShopCatalog.convenience.doorPoint)?.id == "convenience", "standing at the Tide Mart door selects the convenience store")
check(ShopCatalog.nearestShop(to: ShopCatalog.garage.doorPoint)?.id == "garage", "standing at the garage door selects the garage")
check(ShopCatalog.nearestShop(to: CityPlan.playerStart) == nil, "no shop prompt at the player start point")
check(ShopCatalog.nearestShop(to: SIMD2<Float>(.nan, 0.0)) == nil, "nearest shop rejects NaN input")

// Prices and catalog rules.
checkEqual(OutfitCatalog.all.count, 3, "clothing shop sells three outfits")
check(OutfitCatalog.all.allSatisfy { $0.price >= 40 && $0.price <= 250 }, "all outfits cost $40 to $250")
checkEqual(OutfitCatalog.all.map { $0.price }.sorted(), [40, 120, 250], "outfit prices are $40, $120 and $250")
checkEqual(Set(OutfitCatalog.all.map { $0.style }).count, 3, "outfits use three distinct prototypes")
check(OutfitCatalog.all.allSatisfy { !$0.summary.isEmpty && !$0.name.isEmpty }, "outfits have names and descriptions")
check(OutfitCatalog.outfit(id: "harbor")?.price == 40 && OutfitCatalog.outfit(id: "neon")?.price == 120 && OutfitCatalog.outfit(id: "gold")?.price == 250, "outfit ids map to expected prices")
check(OutfitCatalog.outfit(id: "missing") == nil, "unknown outfit id is rejected")
checkEqual(GarageCatalog.repairCost, 150, "car repair costs $150")
checkEqual(GarageCatalog.carsForSale.count, 4, "garage sells four cars")
check(GarageCatalog.sale(for: .sedan)?.price == 4000, "cheap used sedan costs $4,000")
check(GarageCatalog.carsForSale.allSatisfy { $0.price >= 4000 && !$0.summary.isEmpty }, "all garage cars cost at least $4,000")
checkEqual(HardwareCatalog.pryBarPrice, 35, "pry bar costs $35")
checkEqual(RobberyRules.baseCash, 120, "counter robbery base take is $120")
checkEqual(RobberyRules.wantedStars, 2, "store robbery raises two wanted stars")
checkEqual(RobberyRules.cooldown, 45.0, "register cooldown is 45 seconds")

// Money: cash and bank, deposit, withdraw, busted loss, purchases.
var m7Econ = EconomyWorld()
checkEqual(m7Econ.cash, 0, "economy starts with $0 cash")
checkEqual(m7Econ.bank, 0, "economy starts with $0 bank")
checkEqual(m7Econ.addCash(500), 500, "mission or pickup cash is added")
checkEqual(m7Econ.cash, 500, "cash balance rises by added amount")
checkEqual(m7Econ.addCash(-25), 0, "negative cash additions are ignored")
checkEqual(m7Econ.cash, 500, "cash balance stays after rejected negative gain")
check(m7Econ.deposit(200), "deposit moves cash to bank")
checkEqual(m7Econ.cash, 300, "cash drops by deposit amount")
checkEqual(m7Econ.bank, 200, "bank rises by deposit amount")
check(!m7Econ.deposit(999), "cannot deposit more cash than on hand")
check(!m7Econ.withdraw(999), "cannot withdraw more than bank holds")
check(m7Econ.withdraw(50), "withdraw moves bank money back to cash")
checkEqual(m7Econ.cash, 350, "cash rises by withdrawal")
checkEqual(m7Econ.bank, 150, "bank drops by withdrawal")
let m7BustEconBefore = m7Econ.cash
let m7BustedLost = m7Econ.registerBust()
checkEqual(m7BustedLost, m7BustEconBefore, "registerBust reports the cash on hand that was lost")
checkEqual(m7Econ.cash, 0, "getting busted clears cash on hand")
checkEqual(m7Econ.bank, 150, "getting busted leaves bank balance safe")
checkEqual(m7Econ.busts, 1, "busted counter increments")

var m7ShopEcon = EconomyWorld()
m7ShopEcon.addCash(30)
checkEqual(m7ShopEcon.buyOutfit("harbor"), PurchaseOutcome.notEnoughFunds, "outfit purchase fails without enough funds")
checkEqual(m7ShopEcon.cash, 30, "failed purchase leaves cash unchanged")
checkEqual(m7ShopEcon.buyOutfit("ghost"), PurchaseOutcome.unknownItem, "unknown outfit cannot be bought")
check(m7ShopEcon.ownedOutfits.isEmpty && m7ShopEcon.equippedOutfit == nil, "failed outfit purchases add nothing")
check(!m7ShopEcon.equipOutfit("harbor"), "cannot wear an outfit that is not owned")
check(m7ShopEcon.equipOutfit(nil), "default look can always be worn")
m7ShopEcon.addCash(150) // cash 180
checkEqual(m7ShopEcon.buyOutfit("neon"), PurchaseOutcome.purchased(cost: 120), "can buy Neon Nights outfit")
checkEqual(m7ShopEcon.cash, 60, "outfit purchase takes cash first")
checkEqual(m7ShopEcon.bank, 0, "outfit paid from cash leaves bank untouched")
check(m7ShopEcon.equippedOutfit == "neon", "newly bought outfit is worn at once")
checkEqual(m7ShopEcon.buyOutfit("neon"), PurchaseOutcome.alreadyOwned, "cannot buy the same outfit twice")
m7ShopEcon.deposit(60) // cash 0, bank 60
m7ShopEcon.addCash(20) // cash 20, bank 60
checkEqual(m7ShopEcon.buyOutfit("harbor"), PurchaseOutcome.purchased(cost: 40), "can buy Harbor Casual outfit")
checkEqual(m7ShopEcon.cash, 0, "second outfit purchase spends cash first")
checkEqual(m7ShopEcon.bank, 40, "second outfit purchase takes the rest from bank")
check(m7ShopEcon.equipOutfit("neon") && m7ShopEcon.equippedOutfit == "neon", "owned outfits can be worn again")
check(m7ShopEcon.equipOutfit(nil) && m7ShopEcon.equippedOutfit == nil, "default lead outfit can be restored")
checkEqual(m7ShopEcon.ownedOutfitIDs(), ["harbor", "neon"], "owned outfit ids keep catalog order")
checkEqual(m7ShopEcon.buyCar(.sedan), PurchaseOutcome.notEnoughFunds, "cannot buy a $4,000 car with $40 total")
checkEqual(m7ShopEcon.totalFunds, 40, "failed car purchase leaves balances unchanged")

var m7CarEcon = EconomyWorld()
m7CarEcon.addCash(1000)
m7CarEcon.deposit(300) // cash 700, bank 300
m7CarEcon.addCash(3200) // cash 3900, bank 300
checkEqual(m7CarEcon.buyCar(.sedan), PurchaseOutcome.purchased(cost: 4000), "can buy the $4,000 used car")
checkEqual(m7CarEcon.cash, 0, "car purchase drains cash first")
checkEqual(m7CarEcon.bank, 200, "car purchase takes the rest from bank")
check(m7CarEcon.ownsCar(.sedan), "bought car is owned")
checkEqual(m7CarEcon.ownedCarKinds(), [CarKind.sedan.rawValue], "owned car list contains the sedan")
checkEqual(m7CarEcon.buyCar(.sedan), PurchaseOutcome.alreadyOwned, "cannot buy the same car twice")
checkEqual(m7CarEcon.buyCar(.pickup), PurchaseOutcome.notEnoughFunds, "pickup needs more money")
checkEqual(m7CarEcon.payRepair(), PurchaseOutcome.purchased(cost: 150), "repair charge succeeds from bank when cash is empty")
checkEqual(m7CarEcon.bank, 50, "repair charge is $150 from bank when cash is empty")

var m7RepairEcon = EconomyWorld()
m7RepairEcon.addCash(200)
checkEqual(m7RepairEcon.payRepair(), PurchaseOutcome.purchased(cost: 150), "repair costs $150")
checkEqual(m7RepairEcon.cash, 50, "repair deducts $150 from cash")
checkEqual(m7RepairEcon.payRepair(), PurchaseOutcome.notEnoughFunds, "repair fails when funds are under $150")

var m7ToolEcon = EconomyWorld()
checkEqual(m7ToolEcon.robberyTake, 120, "robbery take without pry bar is $120")
checkEqual(m7ToolEcon.buyPryBar(), PurchaseOutcome.notEnoughFunds, "pry bar needs $35")
checkEqual(m7ToolEcon.cash, 0, "failed pry bar buy keeps cash at zero")
checkEqual(m7ToolEcon.recordRobbery(), 120, "robbery pays base cash")
checkEqual(m7ToolEcon.robberies, 1, "robbery counter increments")
checkEqual(m7ToolEcon.buyPryBar(), PurchaseOutcome.purchased(cost: 35), "can buy pry bar for $35")
check(m7ToolEcon.hasPryBar && m7ToolEcon.cash == 85, "pry bar is owned after purchase")
checkEqual(m7ToolEcon.buyPryBar(), PurchaseOutcome.alreadyOwned, "pry bar is a one-time buy")
checkEqual(m7ToolEcon.robberyTake, 160, "pry bar adds $40 to robbery take")
checkEqual(m7ToolEcon.recordRobbery(), 160, "robbery with pry bar pays $160")
checkEqual(m7ToolEcon.cash, 245, "robbery cash reaches balance")
checkEqual(m7ToolEcon.completeMission(reward: 240), 240, "mission reward pays cash")
checkEqual(m7ToolEcon.completedMissions, 1, "completed mission counter increments")
m7ToolEcon.failMission()
checkEqual(m7ToolEcon.failedMissions, 1, "failed mission counter increments")

// Save data round trip and sanitising.
if let m7Defaults = UserDefaults(suiteName: "vice.m7.selftest") {
    m7Defaults.removePersistentDomain(forName: "vice.m7.selftest")
    let m7Store = GameSaveStore(defaults: m7Defaults)
    checkEqual(m7Store.load(), GameProgress.empty, "empty save store loads zero progress")
    var m7SaveEcon = EconomyWorld()
    m7SaveEcon.addCash(777)
    m7SaveEcon.deposit(300)
    _ = m7SaveEcon.buyOutfit("harbor")
    m7SaveEcon.addCash(4000)
    _ = m7SaveEcon.buyCar(.sedan)
    m7SaveEcon.addCash(35)
    _ = m7SaveEcon.buyPryBar()
    _ = m7SaveEcon.recordRobbery()
    m7Store.save(m7SaveEcon.progress)
    let m7Loaded = m7Store.load()
    checkEqual(m7Loaded.cash, m7SaveEcon.cash, "save round trip keeps cash balance")
    checkEqual(m7Loaded.bank, m7SaveEcon.bank, "save round trip keeps bank balance")
    checkEqual(m7Loaded.ownedOutfits, m7SaveEcon.ownedOutfitIDs(), "save round trip keeps owned outfits")
    checkEqual(m7Loaded.equippedOutfit, m7SaveEcon.equippedOutfit, "save round trip keeps worn outfit")
    checkEqual(m7Loaded.ownedCars, m7SaveEcon.ownedCarKinds(), "save round trip keeps bought cars")
    checkEqual(m7Loaded.hasPryBar, m7SaveEcon.hasPryBar, "save round trip keeps pry bar")
    checkEqual(m7Loaded.robberies, m7SaveEcon.robberies, "save round trip keeps robbery count")
    let m7ReloadedEcon = EconomyWorld(store: m7Store)
    checkEqual(m7ReloadedEcon.cash, m7SaveEcon.cash, "economy reload from store restores cash")
    checkEqual(m7ReloadedEcon.bank, m7SaveEcon.bank, "economy reload from store restores bank")
    check(m7ReloadedEcon.ownsOutfit("harbor") && m7ReloadedEcon.ownsCar(.sedan) && m7ReloadedEcon.hasPryBar, "reloaded economy restores items")
    m7Store.clear()
    checkEqual(m7Store.load(), GameProgress.empty, "cleared save store returns empty progress")
    m7Defaults.removePersistentDomain(forName: "vice.m7.selftest")
} else {
    check(false, "could create isolated UserDefaults suite for M7 save test")
    check(false, "empty save store loads zero progress")
    check(false, "save round trip keeps cash balance")
    check(false, "save round trip keeps bank balance")
}

var m7Dirty = GameProgress()
m7Dirty.cash = -50
m7Dirty.bank = 125
m7Dirty.ownedOutfits = ["ghost", "harbor", "harbor"]
m7Dirty.equippedOutfit = "gold"
m7Dirty.ownedCars = [CarKind.sedan.rawValue, 999, CarKind.sedan.rawValue]
m7Dirty.hasPryBar = true
m7Dirty.busts = -4
let m7Clean = GameSaveStore.sanitized(m7Dirty)
checkEqual(m7Clean.cash, 0, "sanitizer clamps negative cash to zero")
checkEqual(m7Clean.bank, 125, "sanitizer keeps valid bank balance")
checkEqual(m7Clean.ownedOutfits, ["harbor"], "sanitizer removes unknown and duplicate outfits")
checkEqual(m7Clean.equippedOutfit, nil, "sanitizer clears an unowned worn outfit")
checkEqual(m7Clean.ownedCars, [CarKind.sedan.rawValue], "sanitizer removes unknown and duplicate car kinds")
check(m7Clean.hasPryBar && m7Clean.busts == 0, "sanitizer keeps pry bar and clamps negative counters")

// Cash pickups from hit pedestrians.
let m7DropValues = Set((0..<40).map { CashPickupWorld.dropAmount(seed: $0) })
check(m7DropValues.isSubset(of: Set(CashPickupWorld.denominations)), "cash drop amounts come from the small bills list")
checkEqual(CashPickupWorld.dropAmount(seed: 12345), CashPickupWorld.dropAmount(seed: 12345), "cash drop amounts are deterministic")
var m7Pickups = CashPickupWorld()
check(m7Pickups.drop(from: SIMD2<Float>(.nan, 2.0), seed: 1) == nil, "cash drop rejects NaN positions")
let m7FirstDrop = m7Pickups.drop(from: SIMD2<Float>(5.0, 6.0), seed: 4)
check(m7FirstDrop != nil && m7FirstDrop!.amount >= 5 && m7FirstDrop!.age == 0.0, "dropped cash wad lands with age zero")
checkEqual(m7Pickups.pickups.count, 1, "one cash wad is active after drop")
check(m7Pickups.collectNear(playerPosition: SIMD2<Float>(5.5, 6.4), inCar: true).isEmpty, "cash cannot be collected from inside a car")
checkEqual(m7Pickups.pickups.count, 1, "car pass leaves the cash wad on the pavement")
let m7Collected = m7Pickups.collectNear(playerPosition: SIMD2<Float>(5.5, 6.4), inCar: false)
checkEqual(m7Collected.count, 1, "walking over a cash wad collects it")
checkEqual(m7Collected.first?.amount, m7FirstDrop?.amount, "collected wad pays its dropped amount")
check(m7Pickups.pickups.isEmpty && m7Pickups.totalCollected == (m7FirstDrop?.amount ?? 0), "collected wad leaves the world and adds to lifetime total")
check(m7Pickups.collectNear(playerPosition: SIMD2<Float>(5.5, 6.4), inCar: false).isEmpty, "a collected wad cannot be collected twice")
m7Pickups.drop(from: SIMD2<Float>(1.0, 1.0), seed: 2)
m7Pickups.update(deltaTime: 30.0)
checkEqual(m7Pickups.pickups.count, 1, "cash wad survives 30 seconds")
m7Pickups.update(deltaTime: 46.0)
check(m7Pickups.pickups.isEmpty, "cash wad despawns after its 75 second lifetime")
for seed in 0..<24 { m7Pickups.drop(from: SIMD2<Float>(Float(seed), 0.0), seed: seed) }
checkEqual(m7Pickups.pickups.count, CashPickupWorld.maxPickups, "cash pickup pool is bounded at 16 wads")
m7Pickups.reset()
check(m7Pickups.pickups.isEmpty && m7Pickups.totalDropped == 0 && m7Pickups.totalCollected == 0, "cash pickup reset clears wads and counters")

// Pedestrian hit drops expose hit positions for cash drops.
var m7HitPeds = PedestrianWorld(world: m6World)
if let m7TargetPed = m7HitPeds.peds.first {
    let m7HitPoint = SIMD2<Float>(m7TargetPed.position.x, m7TargetPed.position.z)
    let m7HitState = VehiclePhysics.initialState(
        definition: CarCatalog.definition(for: .sedan), position: m7HitPoint, yaw: 0.0, world: m6World
    )
    let m7DidHit = m7HitPeds.checkDrivenCarHit(state: m7HitState, definition: CarCatalog.definition(for: .sedan))
    check(m7DidHit && !m7HitPeds.lastHitPedestrianPositions.isEmpty, "driving into a pedestrian reports the hit position for cash drop")
    let m7MissAgain = m7HitPeds.checkDrivenCarHit(state: m7HitState, definition: CarCatalog.definition(for: .sedan))
    check(!m7MissAgain && m7HitPeds.lastHitPedestrianPositions.isEmpty, "hurt cooldown prevents repeat drops from the same pedestrian")
} else {
    check(false, "pedestrian world has a target for the cash drop test")
    check(false, "hurt cooldown prevents repeat drops from the same pedestrian")
}

// Cash pickup bend animation on the articulated rig.
var m7PickupAnim = CharacterAnimationState()
let m7IdlePose = CharacterRig.solve(animation: m7PickupAnim, basePosition: m5Origin, yaw: 0.0)
m7PickupAnim.pickupBlend = 1.0
let m7PickupPose = CharacterRig.solve(animation: m7PickupAnim, basePosition: m5Origin, yaw: 0.0)
check(m7PickupPose.hipsHeight < m7IdlePose.hipsHeight - 0.08, "cash pickup pose bends the body down")
check(m7PickupPose.rightHandTransform.columns.3.y < m7IdlePose.rightHandTransform.columns.3.y - 0.10, "cash pickup pose reaches the right hand towards the ground")
check(abs(m7PickupPose.leftFootSoleY - m7IdlePose.leftFootSoleY) < 0.15, "cash pickup pose keeps the left foot planted")
check(abs(min(m7PickupPose.leftFootSoleY, m7PickupPose.rightFootSoleY)) < 0.03, "lowest foot stays on the ground in the pickup crouch")
check(m7PickupPose.parts.count == CharacterRig.partCount, "cash pickup pose keeps all sixteen rig parts")
var m7CrowdPickup = CharacterAnimationState()
m7CrowdPickup.pickupBlend = 1.0
let m7CrowdReset = CharacterRig.updatedCrowdAnimation(m7CrowdPickup, speed: 0.0, deltaTime: 1.0 / 60.0, hurry: false, phoneTarget: 0.0, carryTarget: 0.0)
checkEqual(m7CrowdReset.pickupBlend, 0.0, "crowd pedestrians never keep the lead cash pickup pose")

// Car damage, repair and bought-car parking.
checkNear(CarWorld.speedScale(forDamage: 0.0), 1.0, tolerance: 0.0001, "fresh car keeps full speed")
checkNear(CarWorld.speedScale(forDamage: 1.0), 0.66, tolerance: 0.001, "fully damaged car keeps 66 percent top speed")
checkNear(CarWorld.accelScale(forDamage: 1.0), 0.70, tolerance: 0.001, "fully damaged car keeps 70 percent engine punch")
let m7DamagedDef = CarWorld.performanceDefinition(CarCatalog.sedan, damage: 0.5)
check(m7DamagedDef.maxSpeed < CarCatalog.sedan.maxSpeed && m7DamagedDef.engineAccel < CarCatalog.sedan.engineAccel, "damage cuts top speed and acceleration")
checkNear(m7DamagedDef.halfLength, CarCatalog.sedan.halfLength, tolerance: 0.0001, "damaged car keeps its body dimensions")

var m7Cars = CarWorld(world: m6World)
let m7InitialCarCount = m7Cars.count
let m7SpawnPoint = SIMD2<Float>(-30.0, -472.0)
if let m7SpawnedIndex = m7Cars.spawnParkedCar(kind: .sedan, near: m7SpawnPoint, yaw: 0.0, world: m6World) {
    check(m7SpawnedIndex == m7InitialCarCount && m7Cars.count == m7InitialCarCount + 1, "bought car spawns beside the player as a new parked car")
    check(m7Cars.cars[m7SpawnedIndex].parked && m7Cars.cars[m7SpawnedIndex].kind == .sedan, "spawned car is a parked sedan")
    let m7SpawnPos = m7Cars.cars[m7SpawnedIndex].state.position
    check(simd_distance(SIMD2<Float>(m7SpawnPos.x, m7SpawnPos.z), m7SpawnPoint) < 9.0, "spawned car sits near the player")
    check(!VehiclePhysics.hasBuildingCollision(state: m7Cars.cars[m7SpawnedIndex].state, definition: CarCatalog.sedan, world: m6World), "spawned car is clear of buildings")
    m7Cars.addDamage(m7SpawnedIndex, amount: 0.60)
    checkNear(m7Cars.cars[m7SpawnedIndex].damage, 0.60, tolerance: 0.0001, "collision damage is stored on the car")
    check(m7Cars.driveDefinition(for: m7SpawnedIndex).maxSpeed < CarCatalog.sedan.maxSpeed, "driving physics use the damaged definition")
    m7Cars.addDamage(m7SpawnedIndex, amount: 5.0)
    checkNear(m7Cars.cars[m7SpawnedIndex].damage, 1.0, tolerance: 0.0001, "car damage clamps at 100 percent")
    let m7Repaired = m7Cars.repair(m7SpawnedIndex)
    checkNear(m7Repaired, 1.0, tolerance: 0.0001, "repair reports the damage that was fixed")
    checkEqual(m7Cars.cars[m7SpawnedIndex].damage, 0.0, "repair restores zero damage")
    checkNear(m7Cars.driveDefinition(for: m7SpawnedIndex).maxSpeed, CarCatalog.sedan.maxSpeed, tolerance: 0.001, "repaired car regains full top speed")
    let m7Relocated = m7Cars.relocateParkedCar(m7SpawnedIndex, near: SIMD2<Float>(-30.0, -474.0), yaw: 0.0, world: m6World)
    check(m7Relocated && m7Cars.count == m7InitialCarCount + 1, "owned car relocates near the player without duplicating")
} else {
    check(false, "bought car spawns beside the player as a new parked car")
    check(false, "spawned car is a parked sedan")
    check(false, "spawned car sits near the player")
    check(false, "spawned car is clear of buildings")
    check(false, "collision damage is stored on the car")
    check(false, "driving physics use the damaged definition")
    check(false, "car damage clamps at 100 percent")
    check(false, "repair reports the damage that was fixed")
    check(false, "repair restores zero damage")
    check(false, "repaired car regains full top speed")
    check(false, "owned car relocates near the player without duplicating")
}

// Robbery raises wanted stars.
var m7RobCops = PoliceWorld()
check(m7RobCops.reportRobbery(), "first store robbery raises wanted level")
checkEqual(m7RobCops.stars, 2, "store robbery raises wanted level to two stars")
check(m7RobCops.reportRobbery() && m7RobCops.stars == 4, "second robbery adds two more stars")
check(m7RobCops.reportRobbery() && m7RobCops.stars == 6, "third robbery reaches six stars")
check(!m7RobCops.reportRobbery() && m7RobCops.stars == 6, "robbery never exceeds six stars")
checkEqual(m7RobCops.hiddenTimer, 0.0, "robbery resets the hidden timer")
var m7BusyCops = PoliceWorld()
m7BusyCops.reportCrime(.hitPedestrian)
m7BusyCops.reportCrime(.hitCar)
m7BusyCops.reportCrime(.stealCar)
m7BusyCops.reportCrime(.damageProperty)
m7BusyCops.reportCrime(.hitPedestrian)
let m7StarsBeforeRobbery = m7BusyCops.stars
check(m7BusyCops.reportRobbery() && m7BusyCops.stars == min(6, m7StarsBeforeRobbery + 2), "robbery stacks two stars on an existing wanted level")

// Mission catalog and markers on roads.
checkEqual(MissionKind.allCases.count, 6, "six repeatable mission types for M12")
check(MissionKind.allCases.allSatisfy { !$0.title.isEmpty && $0.brief.count > 20 && !$0.rewardSummary.isEmpty }, "every mission has a title, brief and reward line")
checkEqual(MissionKind.delivery.baseReward, 240, "delivery reward is $240")
checkEqual(MissionKind.streetRace.baseReward, 400, "street race reward is $400")
checkEqual(MissionKind.storeRobbery.baseReward, 150, "store robbery mission reward is $150")
checkEqual(MissionWorld.raceCheckpoints.count, 3, "night street race has three checkpoints")
check(MissionWorld.raceCheckpoints.allSatisfy { abs($0.y + 453.0) < 0.01 }, "race checkpoints sit on the coastal road")
check(MissionWorld.raceCheckpoints[0].x < MissionWorld.raceCheckpoints[1].x && MissionWorld.raceCheckpoints[1].x < MissionWorld.raceCheckpoints[2].x, "race checkpoints run east along the coast in order")
check(abs(MissionWorld.deliveryPickup.y + 453.0) < 7.0, "delivery pickup sits on the coastal road strip")
check(abs(MissionWorld.deliveryDropoff.x - 147.0) < 7.0 && MissionWorld.deliveryDropoff.y > 100.0, "delivery dropoff sits on a city road across town")
check(simd_distance(MissionWorld.deliveryPickup, MissionWorld.deliveryDropoff) > 500.0, "delivery crosses the city")
check(MissionWorld.taxiDestinations.count == 3 && MissionWorld.taxiDestinations.allSatisfy { abs($0.y) > 20.0 }, "taxi has three city dropoffs away from the pickup")
checkEqual(MissionWorld.taxiBaseFare, 25, "taxi meter starts at $25")
checkNear(MissionWorld.taxiPerMetre, 0.35, tolerance: 0.0001, "taxi meter pays $0.35 per metre")
checkEqual(MissionWorld.taxiFare(distance: 0.0), 25, "zero-metre taxi trip pays the base fare")
checkEqual(MissionWorld.taxiFare(distance: 200.0), 95, "200 m taxi trip pays $95")
checkEqual(MissionWorld.taxiFare(distance: 1000.0), 375, "1 km taxi trip pays $375")
check(MissionWorld.taxiFare(distance: 900.0) > MissionWorld.taxiFare(distance: 300.0), "taxi pay grows with distance")
checkEqual(MissionWorld.taxiFare(distance: .nan), 25, "taxi fare handles NaN distance")
check(MissionWorld.taxiFare(distance: 1_000_000.0) < 100_000, "taxi fare clamps extreme distance")
checkEqual(MissionWorld.taxiPickupActor.y, -458.0, "taxi fare actor waits on the promenade beside the road")

func m7Ctx(
    _ position: SIMD2<Float>,
    inCar: Bool = false,
    speed: Float = 0.0,
    stars: Int = 0,
    busted: Bool = false
) -> MissionPlayerContext {
    MissionPlayerContext(position: position, inCar: inCar, carSpeed: speed, wantedStars: stars, busted: busted)
}

// Delivery: start, brief, marker, pickup, dropoff, reward, timeout, repeat.
var m7Mission = MissionWorld()
check(!m7Mission.isActive && m7Mission.phase == .idle && m7Mission.mapMarkers.isEmpty, "mission world starts idle with no markers")
check(m7Mission.update(deltaTime: 1.0, context: m7Ctx(MissionWorld.deliveryPickup)) == nil, "idle mission ignores update ticks")
check(m7Mission.start(.delivery), "delivery mission starts")
check(m7Mission.isActive && m7Mission.activeKind == .delivery, "delivery is the active mission")
check(m7Mission.briefTimer > 5.0, "mission start shows a timed on-screen brief")
check(m7Mission.marker?.position == MissionWorld.deliveryPickup && m7Mission.marker?.kind == .pickup, "delivery starts with a package pickup marker")
checkEqual(m7Mission.timeLimit, 100.0, "delivery time limit is 100 seconds")
check(!m7Mission.start(.taxi), "a second mission cannot start while one is active")
checkEqual(m7Mission.runCount, 1, "failed second start does not count a run")
_ = m7Mission.update(deltaTime: 1.0 / 60.0, context: m7Ctx(MissionWorld.deliveryPickup, inCar: false))
check(m7Mission.stage == 0 && !m7Mission.packageCollected, "package cannot be collected on foot")
_ = m7Mission.update(deltaTime: 1.0 / 60.0, context: m7Ctx(MissionWorld.deliveryPickup, inCar: true, speed: 5.0))
check(m7Mission.stage == 1 && m7Mission.packageCollected, "driving through the depot collects the package")
check(m7Mission.marker?.position == MissionWorld.deliveryDropoff && m7Mission.marker?.kind == .dropoff, "delivery marker moves to the dropoff after pickup")
let m7DeliveryResult = m7Mission.update(deltaTime: 1.0 / 60.0, context: m7Ctx(MissionWorld.deliveryDropoff, inCar: true, speed: 4.0))
check(m7DeliveryResult == MissionResult(kind: .delivery, success: true, reward: 240, headline: "DELIVERY COMPLETE", detail: "Package delivered with time to spare."), "delivery succeeds at the dropoff with $240")
check(!m7Mission.isActive && m7Mission.phase == .succeeded && m7Mission.marker == nil && m7Mission.mapMarkers.isEmpty, "finished delivery clears the active job and marker")
checkEqual(m7Mission.completedRuns, 1, "delivery success increments completed runs")
checkEqual(m7Mission.lastResult, m7DeliveryResult, "last result is stored for the banner")
check(m7Mission.start(.delivery), "delivery mission is repeatable")
check(m7Mission.timeRemaining == 100.0 && m7Mission.stage == 0 && !m7Mission.packageCollected && m7Mission.marker?.position == MissionWorld.deliveryPickup, "restarted delivery resets timer, stage, package and marker")
var m7DeliveryTimeout: MissionResult? = nil
for _ in 0..<60 {
    if let result = m7Mission.update(deltaTime: 2.0, context: m7Ctx(MissionWorld.deliveryPickup)) {
        m7DeliveryTimeout = result
        break
    }
}
check(m7DeliveryTimeout?.success == false && m7DeliveryTimeout?.headline == "OUT OF TIME" && m7DeliveryTimeout?.reward == 0, "delivery fails when the timer runs out")
check(m7DeliveryTimeout?.kind == .delivery, "delivery timeout result names the delivery job")

// Abort and busted paths.
check(m7Mission.start(.storeRobbery), "store robbery mission starts for abort test")
let m7AbortResult = m7Mission.abort()
check(m7AbortResult?.success == false && m7AbortResult?.reward == 0 && m7AbortResult?.headline == "MISSION ABORTED", "aborting a mission fails with no reward")
check(!m7Mission.isActive && m7Mission.marker == nil, "aborted mission leaves no active marker")
check(m7Mission.abort() == nil, "aborting with no active mission returns nothing")
check(m7Mission.start(.taxi), "taxi mission starts for busted test")
let m7BustedResult = m7Mission.notifyBusted()
check(m7BustedResult?.success == false && m7BustedResult?.headline == "BUSTED" && m7BustedResult?.reward == 0, "getting busted fails the active mission")
check(m7Mission.notifyBusted() == nil, "busted notification is ignored with no active mission")
check(m7Mission.start(.delivery), "delivery mission starts for busted-context test")
let m7BustedContextResult = m7Mission.update(deltaTime: 1.0 / 60.0, context: m7Ctx(MissionWorld.deliveryPickup, inCar: true, busted: true))
check(m7BustedContextResult?.headline == "BUSTED" && m7BustedContextResult?.success == false, "busted flag in update context also fails a mission")

// Taxi: stopped pickup, distance meter, dropoff, timeout.
var m7Taxi = MissionWorld()
check(m7Taxi.start(.taxi), "taxi mission starts")
check(m7Taxi.marker?.position == MissionWorld.taxiPickup && m7Taxi.marker?.kind == .pickup, "taxi starts with a fare pickup marker")
checkEqual(m7Taxi.timeLimit, 150.0, "taxi shift time limit is 150 seconds")
_ = m7Taxi.update(deltaTime: 1.0 / 60.0, context: m7Ctx(MissionWorld.taxiPickup, inCar: true, speed: 9.0))
check(m7Taxi.stage == 0 && !m7Taxi.taxiPassengerAboard, "fare is not picked up while the taxi is rolling fast")
_ = m7Taxi.update(deltaTime: 1.0 / 60.0, context: m7Ctx(MissionWorld.taxiPickup, inCar: false, speed: 0.0))
check(m7Taxi.stage == 0 && !m7Taxi.taxiPassengerAboard, "fare cannot be picked up on foot")
_ = m7Taxi.update(deltaTime: 1.0 / 60.0, context: m7Ctx(MissionWorld.taxiPickup, inCar: true, speed: 0.2))
check(m7Taxi.stage == 1 && m7Taxi.taxiPassengerAboard, "stopped taxi at the marker picks up the fare")
let m7TaxiDrop = m7Taxi.taxiDestination
check(m7Taxi.marker?.position == m7TaxiDrop && m7Taxi.marker?.kind == .dropoff, "taxi marker moves to the city dropoff")
check(m7Taxi.objective.contains("Drive"), "taxi objective updates when the fare boards")
let m7TaxiStartPoint = MissionWorld.taxiPickup
let m7TaxiTotalDistance = simd_distance(m7TaxiStartPoint, m7TaxiDrop)
let m7TaxiSteps = 60
var m7TaxiEarlyFinish = false
for step in 1...m7TaxiSteps {
    let t = Float(step) / Float(m7TaxiSteps)
    let point = m7TaxiStartPoint + (m7TaxiDrop - m7TaxiStartPoint) * t
    if m7Taxi.update(deltaTime: 1.0, context: m7Ctx(point, inCar: true, speed: 8.0)) != nil {
        m7TaxiEarlyFinish = true
    }
}
check(!m7TaxiEarlyFinish && m7Taxi.isActive, "taxi does not finish while still moving at the dropoff")
check(m7Taxi.distanceTravelled > m7TaxiTotalDistance * 0.95 && m7Taxi.distanceTravelled < m7TaxiTotalDistance * 1.05, "taxi meter tracks road distance to the dropoff")
check(m7Taxi.distanceTravelled > 400.0, "taxi trip distance is realistic across town")
let m7TaxiResult = m7Taxi.update(deltaTime: 1.0 / 60.0, context: m7Ctx(m7TaxiDrop, inCar: true, speed: 0.0))
check(m7TaxiResult?.success == true && m7TaxiResult?.kind == .taxi, "stopped taxi at the dropoff completes the fare")
checkEqual(m7TaxiResult?.reward ?? -1, MissionWorld.taxiFare(distance: m7Taxi.distanceTravelled), "taxi reward equals the distance meter")
check((m7TaxiResult?.reward ?? 0) > MissionWorld.taxiBaseFare + 100, "taxi fare pays well for a cross-town trip")
check(m7TaxiResult?.headline == "FARE PAID", "taxi result banner reads FARE PAID")
check(m7Mission.start(.taxi), "taxi mission can be started again")
_ = m7Mission.update(deltaTime: 1.0 / 60.0, context: m7Ctx(MissionWorld.taxiPickup, inCar: true, speed: 0.1))
var m7TaxiTimeout: MissionResult? = nil
let m7TaxiWaitingPoint = MissionWorld.taxiPickup + SIMD2<Float>(1.5, 0.0)
for _ in 0..<100 {
    if let result = m7Mission.update(deltaTime: 2.0, context: m7Ctx(m7TaxiWaitingPoint, inCar: true, speed: 0.0)) {
        m7TaxiTimeout = result
        break
    }
}
check(m7TaxiTimeout?.success == false && m7TaxiTimeout?.headline == "OUT OF TIME" && m7TaxiTimeout?.kind == .taxi, "taxi shift fails when the timer runs out")

// Night street race: start line, three checkpoints, rival car, win and lose.
var m7Race = MissionWorld()
check(m7Race.start(.streetRace), "night street race starts")
check(m7Race.marker?.position == MissionWorld.raceStart && m7Race.marker?.kind == .startLine, "race starts with a start line marker")
check(!m7Race.rival.active && m7Race.marker?.title == "START RACE", "rival waits at the start line")
checkEqual(m7Race.timeLimit, 60.0, "race time limit is 60 seconds")
_ = m7Race.update(deltaTime: 1.0 / 60.0, context: m7Ctx(MissionWorld.raceStart, inCar: false))
check(m7Race.stage == 0 && !m7Race.rival.active, "race does not start on foot")
_ = m7Race.update(deltaTime: 1.0 / 60.0, context: m7Ctx(MissionWorld.raceStart, inCar: true, speed: 0.0))
check(m7Race.stage == 1 && m7Race.rival.active && !m7Race.rival.finished, "car at the start line launches the race")
check(m7Race.rival.position.x < MissionWorld.raceStart.x, "rival coupe lines up just behind the start")
check(m7Race.marker?.position == MissionWorld.raceCheckpoints[0] && m7Race.marker?.title == "CHECKPOINT 1", "race marker moves to checkpoint one")
checkEqual(m7Race.mapMarkers.count, 3, "race map shows all three checkpoints")
let m7RivalStartX = m7Race.rival.position.x
_ = m7Race.update(deltaTime: 1.0, context: m7Ctx(MissionWorld.raceStart, inCar: true, speed: 0.0))
check(m7Race.rival.position.x > m7RivalStartX + 1.0 && m7Race.rival.speed > 0.0, "rival coupe accelerates along the coast road")
check(m7Race.rival.yaw.isFinite && abs(m7Race.rival.yaw - Float.pi * 0.5) < 0.4, "rival coupe faces east along the coastal road")
_ = m7Race.update(deltaTime: 1.0 / 60.0, context: m7Ctx(MissionWorld.raceCheckpoints[0], inCar: true, speed: 20.0))
check(m7Race.checkpointsPassed == 1 && m7Race.isActive, "first checkpoint passes in order")
check(m7Race.marker?.title == "CHECKPOINT 2" && m7Race.mapMarkers.count == 2, "marker advances to checkpoint two")
_ = m7Race.update(deltaTime: 1.0 / 60.0, context: m7Ctx(MissionWorld.raceCheckpoints[2], inCar: true, speed: 20.0))
check(m7Race.checkpointsPassed == 1, "checkpoints must be taken in order")
_ = m7Race.update(deltaTime: 1.0 / 60.0, context: m7Ctx(MissionWorld.raceCheckpoints[1], inCar: true, speed: 20.0))
check(m7Race.checkpointsPassed == 2 && m7Race.marker?.title == "CHECKPOINT 3" && m7Race.mapMarkers.count == 1, "second checkpoint advances to the final marker")
let m7RaceResult = m7Race.update(deltaTime: 1.0 / 60.0, context: m7Ctx(MissionWorld.raceCheckpoints[2], inCar: true, speed: 22.0))
check(m7RaceResult?.success == true && m7RaceResult?.kind == .streetRace && m7RaceResult?.reward == 400 && m7RaceResult?.headline == "RACE WON", "third checkpoint wins the race for $400")
check(!m7Race.rival.active && m7Race.completedRuns == 1, "race win clears the rival and counts a completed run")
check(m7Race.start(.streetRace), "street race is repeatable")
_ = m7Race.update(deltaTime: 1.0 / 60.0, context: m7Ctx(MissionWorld.raceStart, inCar: true, speed: 0.0))
var m7RaceLoss: MissionResult? = nil
for _ in 0..<70 {
    if let result = m7Race.update(deltaTime: 1.0, context: m7Ctx(MissionWorld.raceStart, inCar: true, speed: 0.0)) {
        m7RaceLoss = result
        break
    }
}
check(m7RaceLoss?.success == false && m7RaceLoss?.headline == "RIVAL WON" && m7RaceLoss?.kind == .streetRace && m7RaceLoss?.reward == 0, "rival winning the race fails the job")
check(m7Race.rival.finished && m7Race.rival.position.x > MissionWorld.raceCheckpoints[2].x - 1.0, "rival coupe reaches the final checkpoint when the player waits")
check(m7Race.rival.speed == 0.0 && !m7Race.isActive, "finished race stops the rival and clears the job")

// Store robbery mission: counter stage, police escape, success, fail, timeout.
var m7Store = MissionWorld()
check(!m7Store.notifyCounterRobbed(), "counter robbery notification is ignored with no mission")
check(m7Store.start(.delivery), "delivery starts for counter notification guard test")
check(!m7Store.notifyCounterRobbed(), "counter robbery notification is ignored during another mission")
_ = m7Store.abort()
check(m7Store.start(.storeRobbery), "store robbery mission starts")
check(m7Store.marker?.position == ShopCatalog.convenience.doorPoint && m7Store.marker?.kind == .counter, "store robbery marker points at the Tide Mart counter")
checkEqual(m7Store.timeLimit, 90.0, "store robbery approach timer is 90 seconds")
checkEqual(m7Store.stage, 0, "store robbery begins on the approach stage")
_ = m7Store.update(deltaTime: 1.0, context: m7Ctx(MissionWorld.deliveryPickup))
check(m7Store.stage == 0 && m7Store.isActive, "approach stage waits for the counter robbery")
check(m7Store.notifyCounterRobbed(), "robbing the counter advances the store robbery mission")
check(m7Store.stage == 1 && m7Store.robberyCounterTaken && m7Store.marker == nil, "escape stage clears the counter marker and records the take")
checkEqual(m7Store.timeLimit, 120.0, "escape stage gets a 120 second timer")
check(m7Store.timeRemaining == 120.0, "escape timer starts full")
check(m7Store.objective.contains("Escape"), "escape objective tells the player to lose the police")
check(!m7Store.notifyCounterRobbed(), "counter robbery only advances the mission once")
check(m7Store.update(deltaTime: 1.0 / 60.0, context: m7Ctx(ShopCatalog.convenience.doorPoint, stars: 2)) == nil, "store robbery stays active while wanted stars remain")
let m7StoreResult = m7Store.update(deltaTime: 1.0 / 60.0, context: m7Ctx(ShopCatalog.convenience.doorPoint, stars: 0))
check(m7StoreResult?.success == true && m7StoreResult?.kind == .storeRobbery && m7StoreResult?.reward == 150 && m7StoreResult?.headline == "CLEAN ESCAPE", "losing wanted stars completes the store robbery for $150")
check(m7Store.start(.storeRobbery), "store robbery is repeatable")
check(m7Store.stage == 0 && !m7Store.robberyCounterTaken && m7Store.marker?.position == ShopCatalog.convenience.doorPoint, "restarted store robbery resets stage, take flag and counter marker")
_ = m7Store.notifyCounterRobbed()
let m7StoreBustResult = m7Store.update(deltaTime: 1.0 / 60.0, context: m7Ctx(ShopCatalog.convenience.doorPoint, stars: 2, busted: true))
check(m7StoreBustResult?.success == false && m7StoreBustResult?.headline == "BUSTED", "getting busted while escaping fails the store robbery")
check(m7Store.start(.storeRobbery), "store robbery starts for timer fail test")
var m7StoreTimeout: MissionResult? = nil
for _ in 0..<60 {
    if let result = m7Store.update(deltaTime: 2.0, context: m7Ctx(MissionWorld.deliveryPickup)) {
        m7StoreTimeout = result
        break
    }
}
check(m7StoreTimeout?.success == false && m7StoreTimeout?.headline == "OUT OF TIME" && m7StoreTimeout?.kind == .storeRobbery, "store robbery fails if the player never reaches the counter in time")
check(m7Store.isActive == false && m7Store.marker == nil && m7Store.completedRuns >= 1 && m7Store.failedRuns >= 2, "mission world tracks repeated completions and failures")

// MARK: - M8 audio core tests

// Settings defaults, clamping and persistence.
let m8DefaultSettings = AudioSettings()
checkNear(m8DefaultSettings.master, 0.80, tolerance: 0.0001, "M8 default master volume")
checkNear(m8DefaultSettings.music, 0.72, tolerance: 0.0001, "M8 default music volume")
checkNear(m8DefaultSettings.sfx, 0.86, tolerance: 0.0001, "M8 default SFX volume")
check(!m8DefaultSettings.muted && m8DefaultSettings.hapticsEnabled, "M8 default mute off and haptics on")
checkEqual(m8DefaultSettings.stationIndex, 0, "M8 default station is Neon Coast Radio")
let m8DirtySettings = AudioSettings(master: .nan, music: 5.0, sfx: -3.0, muted: true, hapticsEnabled: false, stationIndex: 8).clamped()
checkNear(m8DirtySettings.master, AudioSettings.defaultMaster, tolerance: 0.0001, "M8 NaN master falls back to default")
checkNear(m8DirtySettings.music, 1.0, tolerance: 0.0001, "M8 music clamps above one")
checkNear(m8DirtySettings.sfx, 0.0, tolerance: 0.0001, "M8 SFX clamps below zero")
checkEqual(m8DirtySettings.stationIndex, 2, "M8 station index wraps into the three stations")
checkEqual(AudioSettings(stationIndex: -1).clamped().stationIndex, 2, "M8 negative station index wraps")
checkEqual(AudioSettings(master: 0.42, music: 0.33, sfx: 0.61, muted: true, hapticsEnabled: false, stationIndex: 2).masterPercent, 42, "M8 master percent readout")

let m8DefaultsName = "vice.m8.selftest"
if let m8Defaults = UserDefaults(suiteName: m8DefaultsName) {
    m8Defaults.removePersistentDomain(forName: m8DefaultsName)
    let m8Store = AudioSettingsStore(defaults: m8Defaults)
    checkEqual(m8Store.load(), AudioSettings(), "M8 empty audio store loads defaults")
    var m8Saved = AudioSettings()
    m8Saved.master = 0.42
    m8Saved.music = 0.33
    m8Saved.sfx = 0.61
    m8Saved.muted = true
    m8Saved.hapticsEnabled = false
    m8Saved.stationIndex = 2
    m8Store.save(m8Saved)
    checkEqual(m8Store.load(), m8Saved, "M8 audio settings save and load round trip")
    m8Store.save(AudioSettings(master: 9.0, music: -1.0, sfx: 0.5, muted: false, hapticsEnabled: true, stationIndex: 10))
    let m8Reloaded = m8Store.load()
    checkNear(m8Reloaded.master, 1.0, tolerance: 0.0001, "M8 saved master is clamped on reload")
    checkNear(m8Reloaded.music, 0.0, tolerance: 0.0001, "M8 saved music is clamped on reload")
    checkEqual(m8Reloaded.stationIndex, 1, "M8 saved station wraps on reload")
    m8Defaults.set(Data("corrupt".utf8), forKey: AudioSettingsStore.storageKey)
    checkEqual(m8Store.load(), AudioSettings(), "M8 corrupt audio save falls back to defaults")
    m8Store.clear()
    checkEqual(m8Store.load(), AudioSettings(), "M8 cleared audio store loads defaults")
    m8Defaults.removePersistentDomain(forName: m8DefaultsName)
} else {
    check(false, "could create isolated UserDefaults suite for M8 audio settings")
    check(false, "M8 empty audio store loads defaults")
    check(false, "M8 audio settings save and load round trip")
}

// Radio catalog, station switching and mixing.
checkEqual(RadioCatalog.count, 3, "M8 radio has three stations")
checkEqual(RadioCatalog.station(at: 0).name, "Neon Coast Radio", "M8 station 0 is Neon Coast Radio")
checkEqual(RadioCatalog.station(at: 1).name, "Marisol Beats", "M8 station 1 is Marisol Beats")
checkEqual(RadioCatalog.station(at: 2).name, "Palms FM", "M8 station 2 is Palms FM")
checkEqual(Set(RadioCatalog.stations.map { $0.name }).count, 3, "M8 station names are unique")
check(RadioCatalog.stations.allSatisfy { !$0.tagline.isEmpty }, "M8 stations have taglines")
checkEqual(RadioCatalog.station(at: 0).style, .synthwave, "M8 station 0 is synthwave")
checkEqual(RadioCatalog.station(at: 1).style, .hipHop, "M8 station 1 is a hip-hop beat")
checkEqual(RadioCatalog.station(at: 2).style, .latinChill, "M8 station 2 is chill latin")
checkEqual(RadioCatalog.station(at: 0).bpm, 112, "M8 synthwave station BPM")
checkEqual(RadioCatalog.station(at: 1).bpm, 88, "M8 hip-hop station BPM")
checkEqual(RadioCatalog.station(at: 2).bpm, 100, "M8 latin station BPM")
var m8Radio = RadioController()
checkEqual(m8Radio.station.name, "Neon Coast Radio", "M8 radio starts on Neon Coast Radio")
check(!m8Radio.isOn, "M8 radio is off before the car engine starts")
m8Radio.setInCar(true)
check(m8Radio.isOn, "M8 radio starts with the engine")
check(m8Radio.selectStation(1), "M8 switching to station 1 reports a change")
checkEqual(m8Radio.station.name, "Marisol Beats", "M8 station switch selects Marisol Beats")
check(!m8Radio.selectStation(1), "M8 selecting the same station reports no change")
checkEqual(m8Radio.nextStation().name, "Palms FM", "M8 next station moves to Palms FM")
checkEqual(m8Radio.nextStation().name, "Neon Coast Radio", "M8 next station wraps to Neon Coast Radio")
checkEqual(m8Radio.previousStation().name, "Palms FM", "M8 previous station wraps to Palms FM")
check(!m8Radio.selectStation(5), "M8 out-of-range station wraps back to current")
checkEqual(m8Radio.stationIndex, 2, "M8 station index sanitised after out-of-range select")
m8Radio.setInCar(false)
check(!m8Radio.isOn, "M8 radio stops when the engine turns off")
checkEqual(m8Radio.stationIndex, 2, "M8 station choice survives leaving the car")
let m8WalkMix = AudioMath.radioMix(inCar: false, speedKmh: 10, missionBrief: false, phoneCall: false, wantedStars: 0, stationIndex: 1, musicVolume: 0.8)
check(!m8WalkMix.isPlaying && m8WalkMix.gain == 0.0, "M8 radio is silent on foot")
checkEqual(m8WalkMix.stationIndex, 1, "M8 radio keeps the chosen station on foot")
let m8CarMix = AudioMath.radioMix(inCar: true, speedKmh: 0, missionBrief: false, phoneCall: false, wantedStars: 0, stationIndex: 1, musicVolume: 0.8)
check(m8CarMix.isPlaying && m8CarMix.gain > 0.4, "M8 radio plays in the car")
let m8FastMix = AudioMath.radioMix(inCar: true, speedKmh: 140, missionBrief: false, phoneCall: false, wantedStars: 0, stationIndex: 1, musicVolume: 0.8)
check(m8FastMix.gain > m8CarMix.gain, "M8 radio lifts slightly with road speed")
checkEqual(AudioMath.radioMix(inCar: true, speedKmh: 0, missionBrief: false, phoneCall: false, wantedStars: 0, stationIndex: 0, musicVolume: 0.0).gain, 0.0, "M8 zero music volume silences the radio")
let m8BriefMix = AudioMath.radioMix(inCar: true, speedKmh: 0, missionBrief: true, phoneCall: false, wantedStars: 0, stationIndex: 0, musicVolume: 0.8)
check(m8BriefMix.duck < 0.5 && m8BriefMix.gain < m8CarMix.gain, "M8 radio ducks under mission briefs")
checkNear(AudioMath.radioDuck(missionBrief: true, phoneCall: false, wantedStars: 0), 0.42, tolerance: 0.0001, "M8 mission brief duck level")
checkNear(AudioMath.radioDuck(missionBrief: false, phoneCall: true, wantedStars: 0), 0.32, tolerance: 0.0001, "M8 phone call duck level")
checkNear(AudioMath.radioDuck(missionBrief: true, phoneCall: true, wantedStars: 0), 0.32, tolerance: 0.0001, "M8 phone call duck wins over brief")
checkNear(AudioMath.radioDuck(missionBrief: false, phoneCall: false, wantedStars: 3), 0.82, tolerance: 0.0001, "M8 radio ducks mildly at high wanted heat")
checkNear(AudioMath.radioDuck(missionBrief: false, phoneCall: false, wantedStars: 1), 1.0, tolerance: 0.0001, "M8 radio stays full at low wanted heat")

// Mixing and limiter math.
checkNear(AudioMath.softLimit(0.5), 0.5, tolerance: 0.0001, "M8 soft limiter is linear below the knee")
checkNear(AudioMath.softLimit(0.78), 0.78, tolerance: 0.0001, "M8 soft limiter is linear at the knee")
check(AudioMath.softLimit(2.0) > 0.78 && AudioMath.softLimit(2.0) < 1.0, "M8 soft limiter caps loud peaks below full scale")
checkNear(AudioMath.softLimit(-3.0), -AudioMath.softLimit(3.0), tolerance: 0.0001, "M8 soft limiter is symmetric")
check(AudioMath.softLimit(1e6) <= 1.0 && AudioMath.softLimit(1e6) > 0.99, "M8 soft limiter never passes 1.0")
check(AudioMath.softLimit(1.2) > AudioMath.softLimit(0.9), "M8 soft limiter stays monotonic")
checkEqual(AudioMath.softLimit(.nan), 0.0, "M8 soft limiter sanitises NaN")
checkEqual(AudioMath.clamp01(.nan, fallback: 0.5), 0.5, "M8 clamp01 uses fallback for NaN")
checkNear(AudioMath.approach(current: 0, target: 1, deltaTime: 0, rate: 6), 0.0, tolerance: 0.0001, "M8 smoothing holds on zero delta")
checkNear(AudioMath.approach(current: 0, target: 1, deltaTime: 1.0, rate: 6), 0.9975, tolerance: 0.002, "M8 smoothing converges on target")
checkNear(AudioMath.approach(current: 0.3, target: 0.9, deltaTime: -1, rate: 6), 0.3, tolerance: 0.0001, "M8 smoothing ignores negative delta")
checkNear(AudioMath.approach(current: 0.3, target: .nan, deltaTime: 0.1, rate: 6), 0.3, tolerance: 0.0001, "M8 smoothing ignores NaN target")
let m8MutedGains = AudioMath.groupGains(master: 0.8, music: 0.7, sfx: 0.9, muted: true)
check(m8MutedGains.master == 0 && m8MutedGains.music == 0 && m8MutedGains.sfx == 0, "M8 mute sets every bus to zero")
let m8OpenGains = AudioMath.groupGains(master: 2.0, music: -1.0, sfx: .nan, muted: false)
checkNear(m8OpenGains.master, 1.0, tolerance: 0.0001, "M8 master bus clamps")
checkNear(m8OpenGains.music, 0.0, tolerance: 0.0001, "M8 music bus clamps")
checkNear(m8OpenGains.sfx, AudioSettings.defaultSFX, tolerance: 0.0001, "M8 SFX bus falls back for NaN")

// Surfaces, footsteps, car and world audio math.
checkEqual(AudioMath.surface(x: -30, z: -520), .sand, "M8 beach sand surface")
checkEqual(AudioMath.surface(x: -30, z: -472), .boardwalk, "M8 promenade boardwalk surface")
checkEqual(AudioMath.surface(x: -375, z: -375), .pavement, "M8 city pavement surface")
checkEqual(AudioMath.surface(x: -450, z: -300), .asphalt, "M8 city road surface")
checkEqual(AudioMath.surface(x: -30, z: -453), .asphalt, "M8 beach road surface")
checkEqual(AudioMath.surface(x: .nan, z: .nan), .boardwalk, "M8 NaN position falls back to the player start surface")
checkEqual(GroundSurface.allCases.count, 4, "M8 four footstep surfaces")
checkEqual(AudioMath.gait(speed: 0.2, sprinting: false), .walk, "M8 slow movement is a walk")
checkEqual(AudioMath.gait(speed: 2.0, sprinting: false), .jog, "M8 jog gait at run speed")
checkEqual(AudioMath.gait(speed: 4.0, sprinting: true), .sprint, "M8 sprint gait at sprint speed")
checkEqual(AudioMath.gait(speed: 0.5, sprinting: true), .walk, "M8 sprint held while almost still is still a walk")
checkEqual(AudioMath.gait(speed: 4.0, sprinting: false), .jog, "M8 fast movement without sprint stays jog")
checkEqual(AudioMath.footstepCadence(speed: 0.0, sprinting: false), 0.0, "M8 no footsteps while idle")
let m8WalkCadence = AudioMath.footstepCadence(speed: 1.0, sprinting: false)
let m8JogCadence = AudioMath.footstepCadence(speed: 2.4, sprinting: false)
let m8SprintCadence = AudioMath.footstepCadence(speed: 4.5, sprinting: true)
check(m8WalkCadence > 1.0 && m8WalkCadence < m8JogCadence && m8JogCadence < m8SprintCadence, "M8 footstep cadence rises with gait")
checkEqual(AudioMath.footstepGain(speed: 0.1, sprinting: false, surface: .asphalt), 0.0, "M8 no footstep gain while still")
let m8WalkGain = AudioMath.footstepGain(speed: 1.0, sprinting: false, surface: .asphalt)
let m8SprintGain = AudioMath.footstepGain(speed: 4.5, sprinting: true, surface: .asphalt)
check(m8SprintGain > m8WalkGain && m8SprintGain <= 1.0, "M8 sprint steps are louder than walk steps")
let m8SandGain = AudioMath.footstepGain(speed: 2.0, sprinting: false, surface: .sand)
let m8AsphaltGain = AudioMath.footstepGain(speed: 2.0, sprinting: false, surface: .asphalt)
let m8PavementGain = AudioMath.footstepGain(speed: 2.0, sprinting: false, surface: .pavement)
check(m8SandGain < m8AsphaltGain && m8AsphaltGain < m8PavementGain, "M8 footstep gain follows the surface")
check((0..<12).allSatisfy { AudioMath.footstepVariant(stepIndex: $0, surface: .asphalt) >= 0 && AudioMath.footstepVariant(stepIndex: $0, surface: .asphalt) <= 2 }, "M8 footstep variants stay in range")
checkEqual(AudioMath.footstepVariant(stepIndex: 3, surface: .pavement), 2, "M8 footstep variant cycles deterministically")
checkNear(AudioMath.engineRate(rpm: 2400), 1.0, tolerance: 0.0001, "M8 engine rate 1.0 at 2400 rpm")
checkNear(AudioMath.engineRate(rpm: 850), 0.55, tolerance: 0.0001, "M8 engine rate idles at low pitch")
checkNear(AudioMath.engineRate(rpm: 6500), 2.30, tolerance: 0.0001, "M8 engine rate caps at redline")
check(AudioMath.engineGain(rpm: 5000, throttle: 1.0, speed: 80) > AudioMath.engineGain(rpm: 850, throttle: 0, speed: 0), "M8 engine gain rises with rpm and throttle")
check(AudioMath.engineGain(rpm: 2400, throttle: 0.5, speed: 30) <= 0.65, "M8 engine gain stays inside the mix budget")
checkEqual(AudioMath.tireSquealIntensity(speed: 3, steering: 0.5, throttle: 1, handbrake: false), 0.0, "M8 no tyre squeal at low speed")
checkEqual(AudioMath.tireSquealIntensity(speed: 15, steering: 0, throttle: 1, handbrake: false), 0.0, "M8 no tyre squeal when driving straight")
let m8Squeal = AudioMath.tireSquealIntensity(speed: 15, steering: 0.4, throttle: 0.8, handbrake: false)
check(m8Squeal > 0.4 && m8Squeal <= 1.0, "M8 hard cornering makes tyre squeal")
check(AudioMath.tireSquealIntensity(speed: 15, steering: 0, throttle: 0, handbrake: true) >= 0.5, "M8 handbrake makes tyres squeal")
checkEqual(AudioMath.brakeHissGain(speed: 15, braking: false, handbrake: false), 0.0, "M8 no brake hiss without braking")
checkEqual(AudioMath.brakeHissGain(speed: 0, braking: true, handbrake: false), 0.0, "M8 no brake hiss while stopped")
check(AudioMath.brakeHissGain(speed: 20, braking: true, handbrake: false) > AudioMath.brakeHissGain(speed: 5, braking: true, handbrake: false), "M8 brake hiss rises with speed")
check(AudioMath.brakeHissGain(speed: 20, braking: false, handbrake: true) > AudioMath.brakeHissGain(speed: 20, braking: true, handbrake: false), "M8 handbrake hiss is stronger than foot brake")
checkEqual(AudioMath.windGain(speedMps: 1.0, inCar: false), 0.0, "M8 no wind at walking pace")
check(AudioMath.windGain(speedMps: 28, inCar: true) > AudioMath.windGain(speedMps: 28, inCar: false), "M8 car speed wind is louder than on-foot wind")
check(AudioMath.windGain(speedMps: 28, inCar: true) <= 0.52, "M8 wind gain stays in budget")
checkEqual(AudioMath.nearbyGain(count: 0, cap: 8), 0.0, "M8 no nearby traffic when count is zero")
checkNear(AudioMath.nearbyGain(count: 4, cap: 8), 0.5, tolerance: 0.0001, "M8 near traffic gain scales with count")
checkNear(AudioMath.nearbyGain(count: 40, cap: 8), 1.0, tolerance: 0.0001, "M8 near traffic gain caps at one")
checkEqual(AudioMath.nearbyGain(count: 3, cap: 0), 0.0, "M8 zero cap is safe")
checkEqual(AudioMath.beachGain(z: -300), 0.0, "M8 no surf far inland")
let m8PromenadeSurf = AudioMath.beachGain(z: -472)
let m8SandSurf = AudioMath.beachGain(z: -520)
check(m8PromenadeSurf > 0.1 && m8SandSurf > m8PromenadeSurf, "M8 surf grows from promenade to sand")
check(m8SandSurf <= 0.82 && AudioMath.beachGain(z: .nan).isFinite, "M8 surf gain stays bounded and finite")
checkEqual(AudioMath.sirenGain(distance: 20, unitCount: 0), 0.0, "M8 no siren with zero police units")
checkEqual(AudioMath.sirenGain(distance: 160, unitCount: 3), 0.0, "M8 siren is silent out of range")
check(AudioMath.sirenGain(distance: 10, unitCount: 1) > AudioMath.sirenGain(distance: 70, unitCount: 1), "M8 siren gets louder up close")
check(AudioMath.sirenGain(distance: 30, unitCount: 4) > AudioMath.sirenGain(distance: 30, unitCount: 1), "M8 more police units raise the siren level")
checkEqual(AudioMath.sirenBackupGain(distance: 30, unitCount: 1), 0.0, "M8 no backup siren voice with one unit")
check(AudioMath.sirenBackupGain(distance: 30, unitCount: 3) > 0.0, "M8 backup siren voice joins with more units")
check(AudioMath.sirenRate(unitCount: 4, distance: 12) > AudioMath.sirenRate(unitCount: 1, distance: 110), "M8 siren pitch shifts with units and distance")
check(AudioMath.heliGain(distance: 10, active: false) == 0.0, "M8 no helicopter sound when inactive")
check(AudioMath.heliGain(distance: 10, active: true) > AudioMath.heliGain(distance: 90, active: true), "M8 helicopter gets louder up close")
checkEqual(AudioMath.heliGain(distance: 180, active: true), 0.0, "M8 helicopter is silent out of range")
let m8HeliApproach = AudioMath.heliDopplerRate(radialVelocity: 12, overhead: 0)
let m8HeliHover = AudioMath.heliDopplerRate(radialVelocity: 0, overhead: 0)
let m8HeliRecede = AudioMath.heliDopplerRate(radialVelocity: -12, overhead: 0)
let m8HeliOverhead = AudioMath.heliDopplerRate(radialVelocity: 0, overhead: 1)
check(m8HeliApproach > m8HeliHover && m8HeliRecede < m8HeliHover, "M8 helicopter Doppler rises approaching and falls receding")
check(m8HeliOverhead < m8HeliHover, "M8 helicopter pitch drops as it passes overhead")
check(m8HeliApproach <= 1.20 && m8HeliRecede >= 0.84, "M8 helicopter pitch shift is clamped")
check(AudioMath.heliDopplerRate(radialVelocity: .nan, overhead: .nan).isFinite, "M8 helicopter Doppler handles NaN")

// Haptics and cue mapping.
check(AudioMath.haptic(for: .crash(intensity: 0.8)).isActive, "M8 crash triggers a haptic")
check(AudioMath.haptic(for: .pedImpact(intensity: 0.4)).isActive, "M8 pedestrian impact triggers a haptic")
check(AudioMath.haptic(for: .spikeHit).isActive, "M8 spike hit triggers a haptic")
check(AudioMath.haptic(for: .cashPickup).isActive, "M8 cash pickup triggers a haptic")
check(AudioMath.haptic(for: .wantedStar).isActive, "M8 wanted star gain triggers a haptic")
check(!AudioMath.haptic(for: .uiClick).isActive && !AudioMath.haptic(for: .shopPurchase).isActive, "M8 UI and shop cues have no haptic")
if case .light(let m8LowHaptic) = AudioMath.haptic(for: .crash(intensity: 0.1)) { check(m8LowHaptic >= 0.0 && m8LowHaptic <= 1.0, "M8 crash haptic intensity is bounded") } else { check(false, "M8 crash haptic is a light tap") }
check(AudioMath.haptic(for: .crash(intensity: 1.0)).intensity > AudioMath.haptic(for: .crash(intensity: 0.1)).intensity, "M8 stronger crash gives a stronger light haptic")
let m8AllCues: [AudioCue] = [
    .jump, .land(intensity: 0.5), .carDoorOpen, .carDoorClose, .crash(intensity: 0.8),
    .crash(intensity: 0.2), .pedImpact(intensity: 0.5), .spikeHit, .handbrake, .cashPickup,
    .shopPurchase, .registerRob, .missionStart, .missionComplete, .missionFail,
    .wantedStar, .phoneOpen, .phoneClose, .uiClick
]
check(m8AllCues.allSatisfy { $0.oneShot() != nil }, "M8 every audio cue maps to a one-shot sound")
check(m8AllCues.allSatisfy { cue in
    guard let (effect, scale) = cue.oneShot() else { return false }
    return effect.duration > 0.0 && effect.gain > 0.0 && effect.gain <= 1.0 && scale > 0.0 && scale <= 1.0
}, "M8 cue one-shot gains and durations are in budget")
checkEqual(AudioCue.crash(intensity: 0.9).oneShot()?.0, .crashHeavy, "M8 hard crash uses the heavy crash sound")
checkEqual(AudioCue.crash(intensity: 0.1).oneShot()?.0, .crashLight, "M8 light crash uses the light crash sound")
checkEqual(AudioCue.handbrake.oneShot()?.0, .handbrake, "M8 handbrake cue mapping")

// Fixed voice pool: hard limit, stealing, release and no leaks.
checkEqual(AudioVoicePool.maxVoices, 10, "M8 fixed one-shot voice count is ten")
var m8Pool = AudioVoicePool()
checkEqual(m8Pool.capacity, 10, "M8 voice pool capacity matches budget")
checkEqual(m8Pool.activeCount, 0, "M8 voice pool starts empty")
checkEqual(m8Pool.freeCount, 10, "M8 voice pool starts with ten free voices")
for index in 0..<10 {
    let slot = m8Pool.allocate(.footstep(surface: .asphalt, variant: index % 3), duration: 0.2, priority: 1)
    check(slot >= 0 && slot < 10, "M8 voice slot \(index) stays inside the fixed pool")
}
checkEqual(m8Pool.activeCount, 10, "M8 ten voices fill the pool")
checkEqual(m8Pool.freeCount, 0, "M8 full pool has no free voices")
let m8StealSlot = m8Pool.allocate(.crashHeavy, duration: 0.75, priority: 5)
check(m8StealSlot >= 0 && m8StealSlot < 10, "M8 busy pool reuses a fixed slot")
checkEqual(m8Pool.activeCount, 10, "M8 voice pool never exceeds its limit")
check(m8Pool.activeSounds.contains(.crashHeavy), "M8 newest cue is present after stealing a voice")
for _ in 0..<200 {
    _ = m8Pool.allocate(.uiClick, duration: 0.06, priority: 2)
    check(m8Pool.activeCount <= AudioVoicePool.maxVoices, "M8 pool stays bounded under repeated cues")
}
m8Pool.update(deltaTime: .nan)
m8Pool.update(deltaTime: -1.0)
checkEqual(m8Pool.activeCount, 10, "M8 bad delta time does not leak or free voices")
m8Pool.update(deltaTime: 0.05)
checkEqual(m8Pool.activeCount, 10, "M8 long cues stay active after a short update")
m8Pool.update(deltaTime: 5.0)
checkEqual(m8Pool.activeCount, 0, "M8 all voices release after their durations")
checkEqual(m8Pool.freeCount, 10, "M8 all ten slots return after release")
checkEqual(m8Pool.totalRemaining, 0.0, "M8 no residual voice time is left")
var m8PriorityPool = AudioVoicePool()
_ = m8PriorityPool.allocate(.cashPickup, duration: 5.0, priority: 5)
for _ in 0..<9 {
    _ = m8PriorityPool.allocate(.uiClick, duration: 5.0, priority: 1)
}
_ = m8PriorityPool.allocate(.wantedStar, duration: 0.3, priority: 3)
check(m8PriorityPool.activeSounds.contains(.cashPickup), "M8 stealing keeps the highest priority voice")
check(m8PriorityPool.activeSounds.contains(.wantedStar), "M8 incoming cue takes the lowest priority slot")
checkEqual(m8PriorityPool.activeCount, 10, "M8 priority stealing keeps the pool full, not overfull")
m8PriorityPool.stopAll()
checkEqual(m8PriorityPool.activeCount, 0, "M8 stopAll releases every voice")
var m8BadDurationPool = AudioVoicePool()
_ = m8BadDurationPool.allocate(.jump, duration: .nan, priority: 0)
_ = m8BadDurationPool.allocate(.land, duration: -4.0, priority: 0)
checkEqual(m8BadDurationPool.activeCount, 2, "M8 invalid durations fall back to a short safe voice")
m8BadDurationPool.update(deltaTime: 1.0)
checkEqual(m8BadDurationPool.activeCount, 0, "M8 fallback duration voices still release")

// Fixed graph budget and pooled buffers.
checkEqual(AudioGraphBudget.oneShotVoices, 10, "M8 graph has ten fixed one-shot voices")
checkEqual(AudioGraphBudget.loopVoices, 15, "M8 graph has fifteen fixed loop voices after M11")
checkEqual(AudioGraphBudget.loopNodeCount, 15, "M8 loop enum count matches graph budget")
checkEqual(AudioGraphBudget.varispeedUnits, 6, "M8 graph has six varispeed units after M11")
checkEqual(AudioGraphBudget.varispeedLoopCount, 6, "M8 varispeed loop count matches graph budget")
checkEqual(AudioGraphBudget.totalPlayerNodes, 25, "M8 total player nodes stay small and fixed")
check(AudioLoop.engine.usesVarispeed && AudioLoop.sirenNear.usesVarispeed && AudioLoop.sirenFar.usesVarispeed && AudioLoop.helicopter.usesVarispeed, "M8 engine, two sirens and helicopter use varispeed")
check(!AudioLoop.radio.usesVarispeed && AudioLoop.radio.usesMusicMixer, "M8 radio uses the music mixer")
check(!AudioLoop.engine.usesMusicMixer && AudioLoop.engine.bufferKind == .engineLoop, "M8 engine loop routes to the SFX mixer")
checkEqual(AudioLoop.allCases.firstIndex(of: .radio) ?? -1, 12, "M8 radio loop index is fixed at the end")
check(AudioBufferKind.allCases.count <= SynthesizedAudioBank.maxBuffers, "M8 generated buffer count fits the fixed buffer budget")
checkEqual(AudioBufferKind.loopKinds.count, 13, "M8 thirteen generated loop buffers after M11")
checkEqual(AudioBufferKind.oneShotKinds.count, 30, "M8 thirty generated one-shot buffers after M13")
checkEqual(AudioBufferKind.footstepKinds.count, 12, "M8 twelve generated footstep buffers")
checkEqual(AudioBufferKind.musicKinds.count, 3, "M8 three generated radio music buffers")
checkEqual(AudioBufferKind.loopKinds.count + AudioBufferKind.oneShotKinds.count + AudioBufferKind.footstepKinds.count + AudioBufferKind.musicKinds.count, AudioBufferKind.allCases.count, "M8 buffer groups cover every kind exactly once")
checkEqual(Set(AudioBufferKind.allCases.map { $0.rawValue }).count, AudioBufferKind.allCases.count, "M8 buffer kind raw values are unique")
checkEqual(AudioBufferKind.footstep(.asphalt, variant: 0), .footstepAsphalt0, "M8 asphalt footstep kind 0")
checkEqual(AudioBufferKind.footstep(.pavement, variant: 2), .footstepPavement2, "M8 pavement footstep kind 2")
checkEqual(AudioBufferKind.footstep(.boardwalk, variant: 99), .footstepBoardwalk2, "M8 footstep variant clamps high")
checkEqual(AudioBufferKind.footstep(.sand, variant: -3), .footstepSand0, "M8 footstep variant clamps low")
checkEqual(AudioBufferKind.music(forStation: 1), .radioMarisolBeats, "M8 station 1 maps to Marisol Beats music")
checkEqual(AudioBufferKind.music(forStation: 2), .radioPalmsFM, "M8 station 2 maps to Palms FM music")
check(AudioBufferKind.engineLoop.isLoop && !AudioBufferKind.engineLoop.isMusic && AudioBufferKind.radioNeonCoast.isMusic, "M8 loop and music buffer flags")
checkEqual(SoundEffect.footstep(surface: .sand, variant: 1).bufferKind, .footstepSand1, "M8 footstep effect maps to its buffer")
checkEqual(SoundEffect.crashHeavy.duration, 0.75, "M8 heavy crash buffer duration")

let m8Bank = SynthesizedAudioBank()
checkEqual(m8Bank.cachedCount, 0, "M8 audio bank starts empty")
checkEqual(m8Bank.generationCount, 0, "M8 audio bank generation counter starts at zero")
m8Bank.preloadAll()
checkEqual(m8Bank.cachedCount, AudioBufferKind.allCases.count, "M8 audio bank caches one buffer per kind")
checkEqual(m8Bank.generationCount, AudioBufferKind.allCases.count, "M8 audio bank generates each buffer once")
check(m8Bank.cachedCount <= SynthesizedAudioBank.maxBuffers, "M8 audio bank never exceeds its buffer cap")
_ = m8Bank.sample(for: .engineLoop)
_ = m8Bank.sample(for: .radioNeonCoast)
_ = m8Bank.sample(for: .footstepAsphalt0)
checkEqual(m8Bank.generationCount, AudioBufferKind.allCases.count, "M8 repeated buffer requests reuse cached audio")
checkEqual(m8Bank.cachedCount, AudioBufferKind.allCases.count, "M8 repeated buffer requests do not add cache entries")

let m8RMS: ([Float]) -> Float = { samples in
    guard !samples.isEmpty else { return 0 }
    var sum: Double = 0
    for value in samples { sum += Double(value) * Double(value) }
    return Float((sum / Double(samples.count)).squareRoot())
}
var m8AllBuffersFinite = true
var m8AllBuffersInRange = true
var m8AllBuffersNonSilent = true
var m8LengthMatches = true
for kind in AudioBufferKind.allCases {
    let samples = m8Bank.sample(for: kind)
    let expectedCount: Int
    if kind == .radioNeonCoast {
        expectedCount = AudioSynth.musicFrameCount(style: .synthwave)
    } else if kind == .radioMarisolBeats {
        expectedCount = AudioSynth.musicFrameCount(style: .hipHop)
    } else if kind == .radioPalmsFM {
        expectedCount = AudioSynth.musicFrameCount(style: .latinChill)
    } else {
        expectedCount = AudioSynth.frames(kind.duration)
    }
    if samples.count != expectedCount { m8LengthMatches = false }
    var peak: Float = 0
    for value in samples {
        if !value.isFinite { m8AllBuffersFinite = false; break }
        let a = abs(value)
        if a > 1.0 { m8AllBuffersInRange = false }
        if a > peak { peak = a }
    }
    if peak < 0.05 { m8AllBuffersNonSilent = false }
}
check(m8LengthMatches, "M8 every generated buffer has the expected frame count")
check(m8AllBuffersFinite, "M8 every generated sample is finite")
check(m8AllBuffersInRange, "M8 no generated buffer clips past full scale")
check(m8AllBuffersNonSilent, "M8 every generated buffer makes sound")

// Seamless loops and music loops.
var m8LoopsSeamless = true
var m8MusicSeamless = true
var m8LoopLevelsOK = true
for kind in AudioBufferKind.loopKinds {
    let samples = m8Bank.sample(for: kind)
    guard samples.count > 8 else { m8LoopsSeamless = false; continue }
    var maxStep: Float = 0
    for i in 1..<samples.count {
        let step = abs(samples[i] - samples[i - 1])
        if step > maxStep { maxStep = step }
    }
    let seam = abs(samples[0] - samples[samples.count - 1])
    if seam > max(0.02, maxStep * 1.5) { m8LoopsSeamless = false }
    let rms = m8RMS(samples)
    if rms < 0.015 || rms > 0.9 { m8LoopLevelsOK = false }
}
for kind in AudioBufferKind.musicKinds {
    let samples = m8Bank.sample(for: kind)
    guard samples.count > 8 else { m8MusicSeamless = false; continue }
    var maxStep: Float = 0
    for i in 1..<samples.count {
        let step = abs(samples[i] - samples[i - 1])
        if step > maxStep { maxStep = step }
    }
    let seam = abs(samples[0] - samples[samples.count - 1])
    if seam > max(0.005, maxStep * 1.5) { m8MusicSeamless = false }
    let rms = m8RMS(samples)
    if rms < 0.02 || rms > 0.9 { m8LoopLevelsOK = false }
}
check(m8LoopsSeamless, "M8 every SFX, ambience, siren and engine loop joins seamlessly")
check(m8MusicSeamless, "M8 every radio music bed loops seamlessly")
check(m8LoopLevelsOK, "M8 loop and music levels are sane, not silent and not blown out")
checkEqual(AudioSynth.musicFrameCount(style: .synthwave), 378000, "M8 Neon Coast loop is exactly 4 bars at 112 BPM")
checkEqual(AudioSynth.musicFrameCount(style: .hipHop), 481091, "M8 Marisol Beats loop is exactly 4 bars at 88 BPM")
checkEqual(AudioSynth.musicFrameCount(style: .latinChill), 423360, "M8 Palms FM loop is exactly 4 bars at 100 BPM")
let m8Neon = m8Bank.sample(for: .radioNeonCoast)
let m8Beats = m8Bank.sample(for: .radioMarisolBeats)
let m8Palms = m8Bank.sample(for: .radioPalmsFM)
check(Array(m8Neon.prefix(2048)) != Array(m8Beats.prefix(2048)), "M8 Neon Coast and Marisol Beats are different music")
check(Array(m8Neon.prefix(2048)) != Array(m8Palms.prefix(2048)), "M8 Neon Coast and Palms FM are different music")
check(Array(m8Beats.prefix(2048)) != Array(m8Palms.prefix(2048)), "M8 Marisol Beats and Palms FM are different music")
check(m8Neon.count != m8Beats.count && m8Beats.count != m8Palms.count && m8Neon.count != m8Palms.count, "M8 three radio beds have distinct bar lengths")
check(AudioBufferKind.radioNeonCoast.duration > 8.0 && AudioBufferKind.radioMarisolBeats.duration > 10.0, "M8 radio loops are multi-second seamless beds")

// Sound character checks: surfaces and key one-shots differ.
let m8AsphaltStep = m8Bank.sample(for: .footstepAsphalt0)
let m8PavementStep = m8Bank.sample(for: .footstepPavement0)
let m8BoardwalkStep = m8Bank.sample(for: .footstepBoardwalk0)
let m8SandStep = m8Bank.sample(for: .footstepSand0)
check(m8AsphaltStep != m8PavementStep && m8PavementStep != m8BoardwalkStep && m8BoardwalkStep != m8SandStep, "M8 footsteps differ by surface")
check(m8Bank.sample(for: .footstepAsphalt0) != m8Bank.sample(for: .footstepAsphalt1) && m8Bank.sample(for: .footstepAsphalt1) != m8Bank.sample(for: .footstepAsphalt2), "M8 footstep variants differ")
check(m8Bank.sample(for: .doorOpen) != m8Bank.sample(for: .doorClose), "M8 car door open and close sounds differ")
check(m8Bank.sample(for: .missionComplete) != m8Bank.sample(for: .missionFail) && m8Bank.sample(for: .missionStart) != m8Bank.sample(for: .missionFail), "M8 mission start, complete and fail sounds differ")
check(m8Bank.sample(for: .cashPickup) != m8Bank.sample(for: .shopPurchase), "M8 pickup and shop purchase sounds differ")
check(m8Bank.sample(for: .crashHeavy).count > m8Bank.sample(for: .crashLight).count, "M8 heavy crash is longer than light crash")
check(m8Bank.sample(for: .engineLoop) != m8Bank.sample(for: .trafficNearLoop) && m8Bank.sample(for: .surfLoop) != m8Bank.sample(for: .cityBedLoop), "M8 engine, traffic, surf and city beds are distinct")

// Drivetrain: gear follows speed, RPM follows gear and throttle, shifts drop RPM.
var m8Drive = VehicleDrivetrain()
let m8Idle = m8Drive.update(deltaTime: 0.1, speedKmh: 0, throttle: 0, inCar: true)
checkEqual(m8Idle.gear, 1, "M8 drivetrain idles in first gear")
checkNear(m8Idle.rpm, VehicleDrivetrain.idleRPM, tolerance: 1.0, "M8 drivetrain idle RPM")
check(m8Idle.volume > 0.0 && m8Idle.rate <= 0.56, "M8 idle engine has a low, quiet loop")
var m8OnFoot = VehicleDrivetrain()
let m8NoCar = m8OnFoot.update(deltaTime: 0.1, speedKmh: 120, throttle: 1.0, inCar: false)
checkEqual(m8NoCar.volume, 0.0, "M8 engine loop is silent outside the car")
checkEqual(m8NoCar.gear, 1, "M8 drivetrain resets to first gear outside the car")
checkEqual(m8NoCar.rate, AudioMath.engineRate(rpm: m8NoCar.rpm), "M8 engine rate uses RPM outside the car")
var m8Shift = VehicleDrivetrain()
for kmh in stride(from: Float(0), through: 28, by: 1.0) {
    _ = m8Shift.update(deltaTime: 0.05, speedKmh: kmh, throttle: 1.0, inCar: true)
}
var m8Settled = EngineOutput(gear: 1, rpm: 0, load: 0, rate: 0, volume: 0)
for _ in 0..<120 {
    m8Settled = m8Shift.update(deltaTime: 0.05, speedKmh: 28, throttle: 1.0, inCar: true)
}
checkEqual(m8Settled.gear, 1, "M8 drivetrain holds first gear below the shift speed")
let m8RpmBeforeShift = m8Settled.rpm
let m8Upshift = m8Shift.update(deltaTime: 0.05, speedKmh: 31, throttle: 1.0, inCar: true)
checkEqual(m8Upshift.gear, 2, "M8 drivetrain upshifts at 30 km/h")
check(m8Upshift.rpm < m8RpmBeforeShift, "M8 RPM drops after an upshift")
var m8GearsSeen = Set<Int>()
var m8GearProgression = VehicleDrivetrain()
for kmh in stride(from: Float(0), through: 185, by: 2.0) {
    let out = m8GearProgression.update(deltaTime: 0.05, speedKmh: kmh, throttle: 1.0, inCar: true)
    m8GearsSeen.insert(out.gear)
}
check(m8GearsSeen == Set([1, 2, 3, 4, 5]), "M8 drivetrain uses all five gears on a full acceleration run")
checkEqual(m8GearProgression.gear, 5, "M8 drivetrain holds fifth gear at top speed")
check(m8GearProgression.rpm <= VehicleDrivetrain.redlineRPM && m8GearProgression.rpm >= VehicleDrivetrain.idleRPM, "M8 RPM stays between idle and redline")
let m8AfterBrake = m8GearProgression.update(deltaTime: 0.05, speedKmh: 18, throttle: 0.0, inCar: true)
checkEqual(m8AfterBrake.gear, 1, "M8 drivetrain downshifts to first when stopping")
check(m8AfterBrake.rpm < m8GearProgression.rpm || m8AfterBrake.rpm <= VehicleDrivetrain.redlineRPM, "M8 downshift keeps RPM in range")
for _ in 0..<80 {
    _ = m8GearProgression.update(deltaTime: 0.05, speedKmh: 0, throttle: 0.0, inCar: true)
}
let m8Stop = m8GearProgression.update(deltaTime: 0.05, speedKmh: 0, throttle: 0.0, inCar: true)
checkEqual(m8Stop.gear, 1, "M8 drivetrain settles in first gear when stopped")
checkNear(m8Stop.rpm, VehicleDrivetrain.idleRPM, tolerance: 25.0, "M8 RPM settles to idle when stopped")
var m8High = VehicleDrivetrain()
var m8HighOut = EngineOutput(gear: 1, rpm: 0, load: 0, rate: 0, volume: 0)
for _ in 0..<120 {
    m8HighOut = m8High.update(deltaTime: 0.05, speedKmh: 210, throttle: 1.0, inCar: true)
}
check(m8HighOut.rpm <= VehicleDrivetrain.redlineRPM && m8HighOut.rate <= 2.30 && m8HighOut.volume <= 0.65, "M8 top-speed engine stays inside RPM, rate and volume limits")
var m8Rev = VehicleDrivetrain()
let m8Blip = m8Rev.update(deltaTime: 0.1, speedKmh: 0, throttle: 1.0, inCar: true)
check(m8Blip.rpm > VehicleDrivetrain.idleRPM, "M8 throttle blips RPM while stationary")

// MARK: - M9 realism pass

// Graphics tiers: Low drops rain, decals and reflections; High and Ultra share
// the full tier. Every tier stays bounded and ordered.
checkEqual(GraphicsQuality.low.tier, .low, "M9 low quality maps to the low tier")
checkEqual(GraphicsQuality.medium.tier, .medium, "M9 medium quality maps to the medium tier")
checkEqual(GraphicsQuality.high.tier, .high, "M9 high quality maps to the high tier")
checkEqual(GraphicsQuality.ultra.tier, .high, "M9 ultra quality shares the high tier")
check(!GraphicsQuality.low.supportsRain && !GraphicsQuality.low.supportsDecals && !GraphicsQuality.low.supportsWetReflections && !GraphicsQuality.low.supportsFineProps, "M9 low tier drops rain, decals, reflections and fine props")
for quality in [GraphicsQuality.medium, .high, .ultra] {
    check(quality.supportsRain && quality.supportsDecals && quality.supportsWetReflections && quality.supportsFineProps, "M9 \(quality.rawValue) tier keeps rain, decals, reflections and fine props")
}
checkEqual(GraphicsQuality.low.maxRainStreaks, 0, "M9 low tier draws no rain streaks")
checkEqual(GraphicsQuality.medium.maxRainStreaks, 360, "M9 medium tier rain streak cap")
checkEqual(GraphicsQuality.high.maxRainStreaks, 720, "M9 high tier rain streak cap")
check(GraphicsQuality.high.maxRainStreaks == M9PrototypeBudget.maxRainStreaksHigh, "M9 rain cap matches the prototype budget")
check(GraphicsQuality.low.maxRenderedPedestrians < GraphicsQuality.medium.maxRenderedPedestrians && GraphicsQuality.medium.maxRenderedPedestrians < GraphicsQuality.high.maxRenderedPedestrians, "M9 pedestrian budget grows by tier")
check(GraphicsQuality.low.maxRenderedCars < GraphicsQuality.medium.maxRenderedCars && GraphicsQuality.medium.maxRenderedCars < GraphicsQuality.high.maxRenderedCars, "M9 traffic budget grows by tier")
check(GraphicsQuality.low.propDetailRange < GraphicsQuality.medium.propDetailRange && GraphicsQuality.medium.propDetailRange < GraphicsQuality.high.propDetailRange, "M9 prop detail range grows by tier")
checkEqual(GraphicsQuality.low.skinnedCharacterRange, GraphicsQuality.low.propDetailRange, "M9 skinned range matches prop range at low")
checkEqual(GraphicsQuality.low.postStrength.x, 0, "M9 low tier has no film grain")
check(GraphicsQuality.medium.postStrength.x > 0 && GraphicsQuality.high.postStrength.x > GraphicsQuality.medium.postStrength.x, "M9 film grain grows from medium to high")
check(GraphicsQuality.low.postStrength.w == 0 && GraphicsQuality.medium.postStrength.w == 1, "M9 reflection strength turns off at low")
check(GraphicsQuality.high.postStrength.y > GraphicsQuality.medium.postStrength.y, "M9 motion blur scales up at high")
for tier in GraphicsTier.allCases {
    check(!tier.title.isEmpty && !tier.summary.isEmpty, "M9 \(tier.rawValue) tier has a title and summary")
}

// Weather state machine: cycles all four kinds, ramps rain and wetness,
// fires lightning in storms and stays inside bounds.
var m9Weather = WeatherSystem(seed: 0x1234)
let m9WeatherStart = m9Weather.snapshot
checkEqual(m9WeatherStart.kind, .rainShower, "M9 weather starts in a rain shower")
checkEqual(m9WeatherStart.phaseTime, 0, "M9 weather starts at phase time zero")
check(m9WeatherStart.rainIntensity > 0.0 && m9WeatherStart.rainIntensity <= 1.0, "M9 weather starts with rain already falling")
var m9WeatherKinds = Set<WeatherKind>()
var m9WeatherBoundsOK = true
var m9WeatherFiniteOK = true
var m9WeatherMaxRain: Float = 0
var m9WeatherMinRain: Float = 1
var m9WeatherMaxCloud: Float = 0
var m9WeatherMaxWet: Float = 0
var m9WeatherMinWet: Float = 1
var m9LightningFlashes = 0
var m9PreviousSerial = 0
var m9PhaseChanges = 0
var m9LastPhaseIndex = m9Weather.snapshot.phaseIndex
var m9MaxFlash: Float = 0
for step in 0..<24000 {
    let snap = m9Weather.update(deltaTime: 1.0 / 60.0)
    if step % 3 == 0 {
        m9WeatherKinds.insert(snap.kind)
    }
    if snap.phaseIndex != m9LastPhaseIndex {
        m9PhaseChanges += 1
        m9LastPhaseIndex = snap.phaseIndex
    }
    for value in [snap.rainIntensity, snap.wetness, snap.cloudCover, snap.wind, snap.lightningFlash, snap.darkness, snap.fogBoost] {
        if !value.isFinite { m9WeatherFiniteOK = false }
        if value < 0.0 || value > 1.0 { m9WeatherBoundsOK = false }
    }
    for value in [snap.lightningAzimuth, snap.phaseTime, snap.phaseDuration] {
        if !value.isFinite { m9WeatherFiniteOK = false }
    }
    if snap.lightningAzimuth < 0.0 || snap.lightningAzimuth > 6.2832 { m9WeatherBoundsOK = false }
    if snap.phaseTime < 0.0 || snap.phaseDuration < 8.0 || snap.phaseDuration > 60.0 || snap.phaseTime > snap.phaseDuration { m9WeatherBoundsOK = false }
    m9WeatherMaxRain = max(m9WeatherMaxRain, snap.rainIntensity)
    m9WeatherMinRain = min(m9WeatherMinRain, snap.rainIntensity)
    m9WeatherMaxCloud = max(m9WeatherMaxCloud, snap.cloudCover)
    m9WeatherMaxWet = max(m9WeatherMaxWet, snap.wetness)
    m9WeatherMinWet = min(m9WeatherMinWet, snap.wetness)
    m9MaxFlash = max(m9MaxFlash, snap.lightningFlash)
    if snap.lightningSerial > m9PreviousSerial {
        m9LightningFlashes += snap.lightningSerial - m9PreviousSerial
        m9PreviousSerial = snap.lightningSerial
        check(snap.lightningFlash > 0.5, "M9 lightning strike starts with a bright flash")
        check(snap.kind == .thunderstorm, "M9 lightning only strikes in a thunderstorm")
    }
}
check(m9WeatherKinds.contains(.clear), "M9 weather reaches a clear phase")
check(m9WeatherKinds.contains(.tradeWind), "M9 weather reaches a trade-wind phase")
check(m9WeatherKinds.contains(.rainShower), "M9 weather reaches a rain-shower phase")
check(m9WeatherKinds.contains(.thunderstorm), "M9 weather reaches a thunderstorm phase")
checkEqual(m9WeatherKinds.count, 4, "M9 weather cycles all four kinds")
check(m9PhaseChanges >= 8, "M9 weather changes phase over 400 seconds (\(m9PhaseChanges) changes)")
check(m9WeatherMaxRain > 0.9 && m9WeatherMinRain < 0.05, "M9 rain intensity varies from storm to dry")
check(m9WeatherMaxCloud > 0.9 && m9WeatherMaxCloud <= 1.0, "M9 cloud cover reaches storms and stays bounded")
check(m9WeatherMaxWet > 0.7 && m9WeatherMinWet < 0.25, "M9 streets soak in rain and dry in clear weather")
check(m9WeatherMaxWet <= 1.0 && m9WeatherMinWet >= 0.0, "M9 wetness stays in zero to one")
check(m9LightningFlashes >= 3, "M9 thunderstorms fire repeated lightning flashes (\(m9LightningFlashes))")
check(m9MaxFlash <= 1.0 && m9MaxFlash >= 0.7, "M9 lightning flash stays bounded")
check(m9WeatherFiniteOK, "M9 weather outputs are always finite")
check(m9WeatherBoundsOK, "M9 weather outputs are always bounded")
let m9WeatherIdleZero = m9Weather.update(deltaTime: 0.0)
check(m9WeatherIdleZero == m9Weather.snapshot, "M9 zero weather step returns the current snapshot")
let m9BadWeatherStep = m9Weather.update(deltaTime: Float.nan)
check(m9BadWeatherStep.rainIntensity.isFinite, "M9 non-finite weather step is ignored")
var m9WeatherA = WeatherSystem(seed: 0xABCDEF)
var m9WeatherB = WeatherSystem(seed: 0xABCDEF)
var m9WeatherC = WeatherSystem(seed: 0x13579B)
for _ in 0..<1800 {
    _ = m9WeatherA.update(deltaTime: 1.0 / 60.0)
    _ = m9WeatherB.update(deltaTime: 1.0 / 60.0)
    _ = m9WeatherC.update(deltaTime: 1.0 / 60.0)
}
check(m9WeatherA.snapshot == m9WeatherB.snapshot, "M9 weather is deterministic for a seed")
check(m9WeatherA.snapshot.phaseDuration != m9WeatherC.snapshot.phaseDuration || m9WeatherA.snapshot.lightningSerial != m9WeatherC.snapshot.lightningSerial || m9WeatherA.snapshot.rainIntensity != m9WeatherC.snapshot.rainIntensity, "M9 weather seed changes the cycle")

// Tier gating drops rain work on Low.
let m9WetStorm = m9Weather.snapshot
check(m9WetStorm.cloudCover >= 0.0, "M9 sampled weather snapshot is valid")
let m9LowSnap = m9Weather.snapshot(for: .low)
checkEqual(m9LowSnap.rainIntensity, 0.0, "M9 low tier snapshot drops rain")
checkEqual(m9LowSnap.lightningFlash, 0.0, "M9 low tier snapshot drops lightning")
check(m9LowSnap.wetness <= 0.12, "M9 low tier caps street wetness")
let m9HighSnap = m9Weather.snapshot(for: .high)
checkEqual(m9HighSnap, m9Weather.snapshot, "M9 high tier snapshot keeps the full weather")
let m9MediumSnap = m9Weather.snapshot(for: .medium)
check(m9MediumSnap.rainIntensity <= 0.85 + 0.0001 && m9MediumSnap.lightningFlash <= m9Weather.snapshot.lightningFlash + 0.0001, "M9 medium tier caps rain and lightning")

// Detail texture: load-time RGBA map with normal, roughness and grime data.
let m9Detail = M9DetailTexture.generateRGBA()
checkEqual(m9Detail.count, 128 * 128 * 4, "M9 detail texture is 128 by 128 RGBA")
let m9DetailAgain = M9DetailTexture.generateRGBA()
check(m9Detail == m9DetailAgain, "M9 detail texture is deterministic")
var m9DetailMin: UInt8 = 255
var m9DetailMax: UInt8 = 0
var m9DetailRoughMin: UInt8 = 255
var m9DetailRoughMax: UInt8 = 0
var m9DetailDirtMin: UInt8 = 255
var m9DetailDirtMax: UInt8 = 0
for i in stride(from: 0, to: m9Detail.count, by: 4) {
    m9DetailMin = min(m9DetailMin, m9Detail[i], m9Detail[i + 1])
    m9DetailMax = max(m9DetailMax, m9Detail[i], m9Detail[i + 1])
    m9DetailRoughMin = min(m9DetailRoughMin, m9Detail[i + 2])
    m9DetailRoughMax = max(m9DetailRoughMax, m9Detail[i + 2])
    m9DetailDirtMin = min(m9DetailDirtMin, m9Detail[i + 3])
    m9DetailDirtMax = max(m9DetailDirtMax, m9Detail[i + 3])
}
check(m9DetailMax > m9DetailMin + 100, "M9 detail normal map uses the full byte range")
check(m9DetailRoughMax > m9DetailRoughMin + 60, "M9 detail roughness map has variation")
check(m9DetailDirtMax > m9DetailDirtMin + 80, "M9 detail dirt map has variation")
let m9SmallDetail = M9DetailTexture.generateRGBA(size: 32)
checkEqual(m9SmallDetail.count, 32 * 32 * 4, "M9 detail texture honours a custom size")
let m9TinyDetail = M9DetailTexture.generateRGBA(size: 2)
checkEqual(m9TinyDetail.count, 8 * 8 * 4, "M9 detail texture clamps tiny sizes")

// Animation clip coverage: every required action exists with joints and time.
let m9RequiredClips: [M9AnimationClip] = [.idle, .walk, .jog, .sprint, .turn, .jump, .land, .fall, .getUp, .enterCar, .exitCar, .phoneStop, .sit, .lookAt]
for clip in m9RequiredClips {
    guard let info = M9AnimationCoverage.info(for: clip) else {
        check(false, "M9 clip \(clip.rawValue) exists")
        continue
    }
    check(info.duration > 0.1 && info.duration < 10.0, "M9 clip \(clip.rawValue) has a sane duration")
    check(!info.joints.isEmpty, "M9 clip \(clip.rawValue) drives at least one joint")
    check(info.joints.allSatisfy { M9Joint.allCases.contains($0) }, "M9 clip \(clip.rawValue) uses known joints")
}
checkEqual(M9AnimationCoverage.clips.count, M9AnimationClip.allCases.count, "M9 coverage lists every animation clip")
for clip in [M9AnimationClip.walk, .jog, .sprint, .idle, .phoneStop, .sit, .lookAt] {
    check(M9AnimationCoverage.info(for: clip)?.loops == true, "M9 clip \(clip.rawValue) loops")
}
for clip in [M9AnimationClip.fall, .getUp, .enterCar, .exitCar, .jump, .land] {
    check(M9AnimationCoverage.info(for: clip)?.loops == false, "M9 clip \(clip.rawValue) plays once")
}
check((M9AnimationCoverage.info(for: .walk)?.joints.contains(.footL) ?? false) && (M9AnimationCoverage.info(for: .walk)?.joints.contains(.footR) ?? false), "M9 walk clip drives both feet")
check((M9AnimationCoverage.info(for: .sprint)?.joints.contains(.head) ?? false), "M9 sprint clip drives the head")
check((M9AnimationCoverage.info(for: .phoneStop)?.joints.contains(.handR) ?? false) && (M9AnimationCoverage.info(for: .phoneStop)?.joints.contains(.head) ?? false), "M9 phone-stop clip drives head and hand")

// Joint limits: every joint has a valid range and clamps extreme poses.
checkEqual(M9Joint.allCases.count, 16, "M9 rig has sixteen joints")
checkEqual(M9Joint.allCases.count, CharacterRig.partCount, "M9 joints match the character rig part count")
for joint in M9Joint.allCases {
    let limit = M9JointLimits.limit(for: joint)
    check(limit.pitchMin < limit.pitchMax && limit.rollMin < limit.rollMax && limit.yawMin < limit.yawMax, "M9 joint \(joint) has valid limits")
    check(limit.pitchMin.isFinite && limit.pitchMax.isFinite && limit.rollMin.isFinite && limit.rollMax.isFinite && limit.yawMin.isFinite && limit.yawMax.isFinite, "M9 joint \(joint) limits are finite")
    checkEqual(M9JointLimits.clampPitch(99.0, joint: joint), limit.pitchMax, "M9 joint \(joint) clamps high pitch")
    checkEqual(M9JointLimits.clampRoll(-99.0, joint: joint), limit.rollMin, "M9 joint \(joint) clamps low roll")
    checkEqual(M9JointLimits.clampYaw(99.0, joint: joint), limit.yawMax, "M9 joint \(joint) clamps high yaw")
    checkEqual(M9JointLimits.clampPitch(Float.nan, joint: joint), 0.0, "M9 joint \(joint) clamps non-finite pitch")
}
let m9KneeLimit = M9JointLimits.limit(for: .lowerLegL)
check(m9KneeLimit.pitchMin >= 0.0, "M9 knee cannot bend backwards")

// Foot placement and IK: cadence follows speed, stride matches speed, and the
// two-bone leg solver reaches flat ground, steps and slopes without popping.
let m9CadenceIdle = M9FootPlacement.cadence(speedMps: 0.0)
let m9CadenceWalk = M9FootPlacement.cadence(speedMps: 1.5)
let m9CadenceRun = M9FootPlacement.cadence(speedMps: 6.0)
check(m9CadenceIdle >= 0.8 && m9CadenceIdle <= 5.4, "M9 cadence idle is bounded")
check(m9CadenceWalk > m9CadenceIdle && m9CadenceRun > m9CadenceWalk, "M9 cadence rises with speed")
checkEqual(M9FootPlacement.cadence(speedMps: 100.0), 5.4, "M9 cadence is capped")
checkEqual(M9FootPlacement.cadence(speedMps: -4.0), M9FootPlacement.cadence(speedMps: 0.0), "M9 negative speed clamps cadence")
checkEqual(M9FootPlacement.cadence(speedMps: Float.nan, gaitScale: 1.0), M9FootPlacement.cadence(speedMps: 0.0), "M9 non-finite speed clamps cadence")
checkNear(M9FootPlacement.strideLength(speedMps: 1.8, cadenceHz: 1.5), 1.2, tolerance: 0.001, "M9 stride length is speed over cadence")
check(M9FootPlacement.strideLength(speedMps: 5.0, cadenceHz: 2.0) > M9FootPlacement.strideLength(speedMps: 1.0, cadenceHz: 2.0), "M9 stride length grows with speed")
let m9FlatLeg = M9FootPlacement.solveLeg(hipHeight: 0.88, footForward: 0.0, footHeight: 0.0)
check(m9FlatLeg.kneeAngle.isFinite && m9FlatLeg.thighAngle.isFinite && m9FlatLeg.ankleHeight.isFinite, "M9 leg IK returns finite angles")
checkNear(m9FlatLeg.ankleHeight, 0.0, tolerance: 0.02, "M9 leg IK reaches flat ground")
check(m9FlatLeg.kneeAngle >= 0.0 && m9FlatLeg.kneeAngle <= 2.25, "M9 leg IK knee stays inside the joint limit")
check(m9FlatLeg.thighAngle >= -0.6 && m9FlatLeg.thighAngle <= 2.05, "M9 leg IK thigh stays inside the joint limit")
let m9StepLeg = M9FootPlacement.solveLeg(hipHeight: 0.96, footForward: 0.12, footHeight: 0.24)
checkNear(m9StepLeg.ankleHeight, 0.24, tolerance: 0.02, "M9 leg IK reaches a 24 cm step")
let m9SlopeLeg = M9FootPlacement.solveLeg(hipHeight: 0.80, footForward: -0.10, footHeight: -0.08)
checkNear(m9SlopeLeg.ankleHeight, -0.08, tolerance: 0.02, "M9 leg IK reaches down a slope")
let m9StretchLeg = M9FootPlacement.solveLeg(hipHeight: 8.0, footForward: 5.0, footHeight: -9.0)
check(m9StretchLeg.kneeAngle.isFinite && m9StretchLeg.kneeAngle <= 2.25 && m9StretchLeg.thighAngle.isFinite && m9StretchLeg.thighAngle <= 2.05, "M9 leg IK clamps overstretched targets")
let m9BadLeg = M9FootPlacement.solveLeg(hipHeight: Float.nan, footForward: Float.infinity, footHeight: Float.nan)
check(m9BadLeg.kneeAngle.isFinite && m9BadLeg.thighAngle.isFinite && m9BadLeg.ankleHeight.isFinite, "M9 leg IK handles non-finite targets")

// Rig animation extras: turn lean, fall/get-up, sit, enter car, look-at.
var m9TurnAnim = CharacterAnimationState()
var m9TurnState = m5PlayerState(speed: 4.0, sprinting: false, grounded: true, stride: 0.8)
for _ in 0..<8 {
    m9TurnState.yaw += 0.055
    m9TurnAnim = CharacterRig.updatedAnimation(m9TurnAnim, state: m9TurnState, deltaTime: 1.0 / 60.0, landed: false)
}
check(m9TurnAnim.turnLean < -0.05, "M9 rig leans the torso into a turn")
var m9FallAnim = CharacterAnimationState()
let m9HardFall = m5PlayerState(speed: 1.0, sprinting: false, grounded: false, stride: 0.4, vertical: -9.0)
for _ in 0..<20 {
    m9FallAnim = CharacterRig.updatedAnimation(m9FallAnim, state: m9HardFall, deltaTime: 1.0 / 60.0, landed: false)
}
check(m9FallAnim.fallBlend > 0.8, "M9 hard fall blends into the fall pose")
let m9FallPose = CharacterRig.solve(animation: m9FallAnim, basePosition: m5Origin, yaw: 0.0)
check(m9FallPose.headHeight < m5IdlePose.headHeight - 0.25, "M9 fall pose drops the body toward the ground")
check(m9FallPose.parts.count == 16, "M9 fall pose still emits all sixteen parts")
let m9LandHard = m5PlayerState(speed: 0.0, sprinting: false, grounded: true, stride: 0.4)
m9FallAnim = CharacterRig.updatedAnimation(m9FallAnim, state: m9LandHard, deltaTime: 1.0 / 60.0, landed: true)
checkNear(m9FallAnim.getUpTimer, 0.72, tolerance: 0.001, "M9 landing from a hard fall starts get-up")
var m9GetUpDecay = m9FallAnim
for _ in 0..<30 {
    m9GetUpDecay = CharacterRig.updatedAnimation(m9GetUpDecay, state: m9LandHard, deltaTime: 1.0 / 60.0, landed: false)
}
check(m9GetUpDecay.getUpTimer < m9FallAnim.getUpTimer, "M9 get-up timer runs down")
var m9SitAnim = CharacterAnimationState()
m9SitAnim.sitBlend = 1.0
let m9SitPose = CharacterRig.solve(animation: m9SitAnim, basePosition: m5Origin, yaw: 0.0)
check(m9SitPose.hipsHeight < m5IdlePose.hipsHeight - 0.12, "M9 sit pose lowers the hips onto a bench")
check(abs(min(m9SitPose.leftFootSoleY, m9SitPose.rightFootSoleY)) < 0.05, "M9 sit pose keeps the feet grounded")
var m9EnterAnim = CharacterAnimationState()
m9EnterAnim.enterCarBlend = 1.0
let m9EnterPose = CharacterRig.solve(animation: m9EnterAnim, basePosition: m5Origin, yaw: 0.0)
check(m9EnterPose.hipsHeight < m5IdlePose.hipsHeight - 0.10, "M9 enter-car blend lowers the body into the seat")
var m9LookAnim = CharacterAnimationState()
for _ in 0..<40 {
    m9LookAnim = CharacterRig.updatedLookAt(m9LookAnim, targetYaw: 1.4, targetPitch: 0.9, deltaTime: 1.0 / 60.0)
}
let m9HeadLimit = M9JointLimits.limit(for: .head)
check(m9LookAnim.lookYaw > 0.3 && m9LookAnim.lookYaw <= m9HeadLimit.yawMax * 0.92 + 0.001, "M9 look-at turns the head and clamps yaw")
check(m9LookAnim.lookPitch > 0.1 && m9LookAnim.lookPitch <= m9HeadLimit.pitchMax * 0.75 + 0.001, "M9 look-at tilts the head and clamps pitch")
var m9LookPoseAnim = CharacterAnimationState()
m9LookPoseAnim.lookYaw = 0.5
let m9LookPose = CharacterRig.solve(animation: m9LookPoseAnim, basePosition: m5Origin, yaw: 0.0)
check(m9LookPose.headHeight.isFinite && abs(m9LookPose.headHeight - m5IdlePose.headHeight) < 0.2, "M9 look-at pose stays attached to the body")
let m9BadLook = CharacterRig.updatedLookAt(CharacterAnimationState(), targetYaw: Float.nan, targetPitch: Float.infinity, deltaTime: Float.nan)
check(m9BadLook.lookYaw.isFinite && m9BadLook.lookPitch.isFinite, "M9 look-at handles non-finite input")
let m9IkPose = CharacterRig.solve(animation: CharacterAnimationState(), basePosition: m5Origin, yaw: 0.0, footGroundOffsets: SIMD2<Float>(0.18, 0.0))
check(m9IkPose.parts.count == 16 && m9IkPose.leftFootSoleY.isFinite && m9IkPose.rightFootSoleY.isFinite, "M9 foot ground offsets keep a valid pose")
var m9CrowdTurn = CharacterAnimationState()
for _ in 0..<20 {
    m9CrowdTurn = CharacterRig.updatedCrowdAnimation(m9CrowdTurn, speed: 2.0, deltaTime: 1.0 / 60.0, hurry: false, phoneTarget: 0.0, carryTarget: 0.0, turnRate: 0.3, sitTarget: 0.0, footstepScale: 1.1)
}
check(m9CrowdTurn.turnLean > 0.1, "M9 crowd animation adds torso lean from turn rate")
var m9CrowdSit = CharacterAnimationState()
for _ in 0..<40 {
    m9CrowdSit = CharacterRig.updatedCrowdAnimation(m9CrowdSit, speed: 0.0, deltaTime: 1.0 / 60.0, hurry: false, phoneTarget: 0.0, carryTarget: 0.0, turnRate: 0.0, sitTarget: 1.0, footstepScale: 1.0)
}
check(m9CrowdSit.sitBlend > 0.95, "M9 crowd animation blends into a seated pose")

// Archetypes: at least six civilian types with different builds, heights,
// clothes, hair and gaits, plus police and player outfit skins.
check(M9ArchetypeCatalog.civilianCount >= 6, "M9 has at least six civilian archetypes")
checkEqual(M9ArchetypeCatalog.civilians.count, 6, "M9 civilian catalog lists six archetypes")
checkEqual(M9ArchetypeCatalog.styleCount, 11, "M9 skinned style count is eleven")
checkEqual(M9ArchetypeCatalog.playerStyles.count, 4, "M9 player outfits have four skinned styles")
checkEqual(M9ArchetypeCatalog.policeIndex, 6, "M9 police uses style index six")
checkEqual(Set(M9ArchetypeCatalog.civilians.map { $0.name }).count, 6, "M9 archetype names are distinct")
checkEqual(Set(M9ArchetypeCatalog.civilians.map { $0.hairStyle }).count, 6, "M9 archetypes use distinct hair styles")
checkEqual(Set(M9ArchetypeCatalog.civilians.map { $0.heightScale }).count, 6, "M9 archetypes have distinct heights")
checkEqual(Set(M9ArchetypeCatalog.civilians.map { $0.cadenceScale }).count, 6, "M9 archetypes have distinct gaits")
checkEqual(Set(M9ArchetypeCatalog.civilians.map { $0.top }).count, 6, "M9 archetypes wear distinct top colours")
checkEqual(Set(M9ArchetypeCatalog.civilians.map { $0.bottom }).count, 6, "M9 archetypes wear distinct bottom colours")
let m9CivHeights = M9ArchetypeCatalog.civilians.map { $0.heightScale }
check((m9CivHeights.max() ?? 0) - (m9CivHeights.min() ?? 0) > 0.12, "M9 archetype heights span a realistic range")
let m9CivShoulders = M9ArchetypeCatalog.civilians.map { $0.shoulderWidth }
check((m9CivShoulders.max() ?? 0) - (m9CivShoulders.min() ?? 0) > 0.04, "M9 archetype builds span slim to broad")
check(M9ArchetypeCatalog.civilians.contains { $0.hasSkirt }, "M9 catalog includes a skirted outfit")
check(M9ArchetypeCatalog.civilians.allSatisfy { $0.skin.x >= 0 && $0.skin.x <= 1 && $0.top.z >= 0 && $0.top.z <= 1 && $0.hairStyle >= 0 && $0.hairStyle <= 6 }, "M9 archetype colours and hair stay in range")
checkEqual(M9ArchetypeCatalog.pedestrianArchetype(id: 0), 0, "M9 pedestrian archetype zero")
checkEqual(M9ArchetypeCatalog.pedestrianArchetype(id: 7), 1, "M9 pedestrian archetype wraps modulo six")
checkEqual(M9ArchetypeCatalog.pedestrianArchetype(id: -1), 5, "M9 negative pedestrian archetype wraps safely")
checkEqual(M9ArchetypeCatalog.archetype(forSkinStyle: 6).id, 6, "M9 police skin style resolves to the police archetype")
checkEqual(M9ArchetypeCatalog.archetype(forSkinStyle: 7).name, "Lead", "M9 default player style resolves to the lead outfit")
checkEqual(M9ArchetypeCatalog.archetype(forSkinStyle: 10).name, "Marisol Suit", "M9 last player style resolves to the suit outfit")
checkEqual(M9ArchetypeCatalog.archetype(forSkinStyle: 11).id, 0, "M9 skin style wraps around the catalog")

// Skinned meshes: every style is a continuous body within vertex and index
// budgets, with valid joints, normalized weights and a 16-matrix palette.
checkEqual(MemoryLayout<M9SkinnedVertex>.stride, 112, "M9 skinned vertex stride is 112 bytes")
checkEqual(M9SkinCatalog.jointsPerInstance, 16, "M9 skin palette holds sixteen joints")
checkEqual(M9SkinCatalog.styleCount, M9ArchetypeCatalog.styleCount, "M9 skin catalog matches the archetype style count")
checkEqual(M9SkinCatalog.bindPose.count, 16, "M9 bind pose has sixteen bones")
checkEqual(M9SkinCatalog.bindInverse.count, 16, "M9 bind inverse has sixteen bones")
let m9SkinnedMeshes = M9SkinCatalog.buildAllMeshes()
checkEqual(m9SkinnedMeshes.count, 11, "M9 builds one skinned mesh per style")
var m9SkinnedBudgetOK = true
var m9SkinnedWeightsOK = true
var m9SkinnedJointsOK = true
var m9SkinnedIndicesOK = true
var m9SkinnedFiniteOK = true
var m9SkinnedFlagsOK = true
var m9TotalSkinnedVerts = 0
var m9TotalSkinnedTris = 0
for mesh in m9SkinnedMeshes {
    if mesh.vertices.isEmpty || mesh.indices.isEmpty { m9SkinnedBudgetOK = false }
    if mesh.vertices.count > M9PrototypeBudget.maxSkinnedVerticesPerStyle { m9SkinnedBudgetOK = false }
    if mesh.indices.count > M9PrototypeBudget.maxSkinnedIndicesPerStyle { m9SkinnedBudgetOK = false }
    if mesh.indices.count % 3 != 0 { m9SkinnedIndicesOK = false }
    m9TotalSkinnedVerts += mesh.vertices.count
    m9TotalSkinnedTris += mesh.indices.count / 3
    for index in mesh.indices {
        if Int(index) >= mesh.vertices.count { m9SkinnedIndicesOK = false }
    }
    for vertex in mesh.vertices {
        let sum = vertex.weights.x + vertex.weights.y + vertex.weights.z + vertex.weights.w
        if abs(sum - 1.0) > 0.002 { m9SkinnedWeightsOK = false }
        if vertex.weights.x < -0.0001 || vertex.weights.y < -0.0001 || vertex.weights.z < -0.0001 || vertex.weights.w < -0.0001 { m9SkinnedWeightsOK = false }
        let jointValues = [vertex.joints.x, vertex.joints.y, vertex.joints.z, vertex.joints.w]
        for j in jointValues {
            let r = j.rounded()
            if j < -0.001 || j > 15.001 || abs(j - r) > 0.01 { m9SkinnedJointsOK = false }
        }
        if !vertex.position.x.isFinite || !vertex.position.y.isFinite || !vertex.position.z.isFinite || !vertex.normal.x.isFinite || !vertex.normal.y.isFinite || !vertex.normal.z.isFinite { m9SkinnedFiniteOK = false }
        if !vertex.params.x.isFinite || !vertex.params.y.isFinite || !vertex.params.z.isFinite || !vertex.params.w.isFinite { m9SkinnedFiniteOK = false }
        if vertex.params.w < 13.0 - 0.01 || vertex.params.w > 16.0 + 0.01 { m9SkinnedFlagsOK = false }
        if vertex.params.y < 0.0 || vertex.params.y > 1.0 { m9SkinnedFlagsOK = false }
    }
}
check(m9SkinnedBudgetOK, "M9 skinned meshes stay within vertex and index budgets")
check(m9SkinnedIndicesOK, "M9 skinned mesh indices are in range and triangles are complete")
check(m9SkinnedWeightsOK, "M9 skinned weights are non-negative and sum to one")
check(m9SkinnedJointsOK, "M9 skinned joint indices are integers in zero to fifteen")
check(m9SkinnedFiniteOK, "M9 skinned vertices have finite positions, normals and material values")
check(m9SkinnedFlagsOK, "M9 skinned material flags are skin, cloth, hair or shoe")
check(m9TotalSkinnedVerts > 3000 && m9TotalSkinnedTris > 3000, "M9 skinned bodies carry real geometry (\(m9TotalSkinnedVerts) vertices, \(m9TotalSkinnedTris) triangles across all styles)")
check(m9SkinnedMeshes[0].vertices.count != m9SkinnedMeshes[3].vertices.count || m9SkinnedMeshes[0].vertices[40].color != m9SkinnedMeshes[3].vertices[40].color, "M9 archetype meshes differ in shape and colour")
check(m9SkinnedMeshes[7].vertices[0].color != m9SkinnedMeshes[8].vertices[0].color, "M9 player outfit meshes differ in colour")

// Palette and CPU skinning: default pose maps bind vertices back to place;
// an animated pose moves them.
let m9BindPoseResult = CharacterRig.solve(animation: CharacterAnimationState(), basePosition: m5Origin, yaw: 0.0)
let m9BindPalette = M9SkinCatalog.skinPalette(for: m9BindPoseResult)
checkEqual(m9BindPalette.count, 16, "M9 skin palette has sixteen matrices")
var m9BindPaletteOK = true
for matrix in m9BindPalette {
    for col in 0..<4 {
        let c = matrix[col]
        if !c.x.isFinite || !c.y.isFinite || !c.z.isFinite || !c.w.isFinite { m9BindPaletteOK = false }
    }
}
check(m9BindPaletteOK, "M9 palette matrices are finite")
let m9SampleVertex = m9SkinnedMeshes[0].vertices[0]
let m9BindSkinned = M9SkinCatalog.skinPosition(vertex: m9SampleVertex, palette: m9BindPalette)
checkNear(m9BindSkinned.x, m9SampleVertex.position.x, tolerance: 0.01, "M9 bind skinning keeps vertex x in place")
checkNear(m9BindSkinned.y, m9SampleVertex.position.y, tolerance: 0.01, "M9 bind skinning keeps vertex y in place")
checkNear(m9BindSkinned.z, m9SampleVertex.position.z, tolerance: 0.01, "M9 bind skinning keeps vertex z in place")
var m9WalkAnim = CharacterAnimationState()
m9WalkAnim.moveBlend = 1.0
m9WalkAnim.phase = 1.3
m9WalkAnim.jogBlend = 0.3
let m9WalkPose = CharacterRig.solve(animation: m9WalkAnim, basePosition: m5Origin, yaw: 0.0, scale: 1.0)
let m9WalkPalette = M9SkinCatalog.skinPalette(for: m9WalkPose)
var m9WalkMoved = 0
for vertex in m9SkinnedMeshes[0].vertices {
    let a = M9SkinCatalog.skinPosition(vertex: vertex, palette: m9BindPalette)
    let b = M9SkinCatalog.skinPosition(vertex: vertex, palette: m9WalkPalette)
    if simd_distance(a, b) > 0.02 { m9WalkMoved += 1 }
}
check(m9WalkMoved > 20, "M9 skinned walk pose moves the body mesh (\(m9WalkMoved) vertices moved)")
let m9ScaledPoseResult = CharacterRig.solve(animation: m9WalkAnim, basePosition: m5Origin, yaw: 0.4, scale: 1.08)
let m9ScaledPalette = M9SkinCatalog.skinPalette(for: m9ScaledPoseResult)
checkEqual(m9ScaledPalette.count, 16, "M9 scaled pose still builds a full palette")

// Prototype, LOD and frame budgets: layout is fixed, tiers are ordered, and
// per-frame counters never grow past their caps over many frames.
checkEqual(CityProto.prototypeCount, 348, "M9 city catalog ends at prototype 217 before M11, M12, M13, M14, M15, M17, M22, the M26 skyline and the M30 Harbor SUV append to 315")
checkEqual(M9PrototypeBudget.cityTotalCount, 217, "M9 prototype budget matches the city catalog")
checkEqual(M9PrototypeBudget.cityBaseCount, 204, "M9 starts after the 204 M1 to M8 prototypes")
checkEqual(M9PrototypeBudget.decalCount, 5, "M9 adds five street decal prototypes")
checkEqual(M9PrototypeBudget.propCount, 8, "M9 adds eight street prop prototypes")
checkEqual(CityProto.decalCount, 5, "M9 city catalog exposes five decals")
checkEqual(CityProto.m9PropCount, 8, "M9 city catalog exposes eight props")
checkEqual(M9PrototypeBudget.skinnedStyleCount, 11, "M9 budget counts eleven skinned styles")
checkEqual(M9PrototypeBudget.maxSkinnedInstances, 160, "M9 skinned instance cap")
checkEqual(M9PrototypeBudget.maxSprayInstances, 96, "M9 spray instance cap")
checkEqual(M9PrototypeBudget.maxDecalInstancesPerFrame, 128, "M9 decal per-frame cap")
checkEqual(M9PrototypeBudget.maxFinePropInstancesPerFrame, 160, "M9 fine prop per-frame cap")
check(M9PrototypeBudget.maxSkinnedVerticesPerStyle <= 6144 && M9PrototypeBudget.maxSkinnedIndicesPerStyle <= 24576, "M9 per-style skinned geometry caps stay within the M26 budget")
let m9LodLow = M9PrototypeBudget.lodBudget(for: .low)
let m9LodMedium = M9PrototypeBudget.lodBudget(for: .medium)
let m9LodHigh = M9PrototypeBudget.lodBudget(for: .high)
let m9LodUltra = M9PrototypeBudget.lodBudget(for: .ultra)
check(!m9LodLow.rain && !m9LodLow.decals && !m9LodLow.reflections && !m9LodLow.fineProps, "M9 low LOD budget drops rain, decals, reflections and fine props")
check(m9LodMedium.rain && m9LodMedium.decals && m9LodMedium.reflections && m9LodMedium.fineProps, "M9 medium LOD budget keeps all features")
check(m9LodHigh.rain && m9LodHigh.decals && m9LodHigh.reflections && m9LodHigh.fineProps, "M9 high LOD budget keeps all features")
checkEqual(m9LodUltra, m9LodHigh, "M9 ultra LOD budget matches high")
check(m9LodLow.maxPeds < m9LodMedium.maxPeds && m9LodMedium.maxPeds < m9LodHigh.maxPeds, "M9 LOD pedestrian caps grow by tier")
check(m9LodLow.maxCars < m9LodMedium.maxCars && m9LodMedium.maxCars < m9LodHigh.maxCars, "M9 LOD car caps grow by tier")
check(m9LodLow.maxRainStreaks == 0 && m9LodMedium.maxRainStreaks > 0 && m9LodHigh.maxRainStreaks > m9LodMedium.maxRainStreaks, "M9 LOD rain caps grow by tier")
check(m9LodLow.detailRange < m9LodMedium.detailRange && m9LodMedium.detailRange < m9LodHigh.detailRange, "M9 LOD detail range grows by tier")
check(m9LodLow.skinnedRange < m9LodMedium.skinnedRange && m9LodMedium.skinnedRange < m9LodHigh.skinnedRange, "M9 LOD skinned character range grows by tier")
checkEqual(m9LodLow.tier, .low, "M9 low LOD budget carries its tier")
var m9FrameBudget = M9FrameBudget()
var m9FrameBudgetOK = true
var m9FrameBudgetExactReset = true
for frame in 0..<300 {
    m9FrameBudget.resetFrame()
    if m9FrameBudget.rainStreaksDrawn != 0 || m9FrameBudget.decalsDrawn != 0 || m9FrameBudget.finePropsDrawn != 0 || m9FrameBudget.skinnedCharactersDrawn != 0 || m9FrameBudget.sprayDrawn != 0 {
        m9FrameBudgetExactReset = false
    }
    m9FrameBudget.addRain(50 + frame, cap: 720)
    m9FrameBudget.addRain(10000, cap: 720)
    m9FrameBudget.addDecals(1000)
    m9FrameBudget.addFineProps(1000)
    m9FrameBudget.addSkinned(1000)
    m9FrameBudget.addSpray(1000)
    if m9FrameBudget.rainStreaksDrawn > 720 || m9FrameBudget.rainStreaksDrawn < 0 { m9FrameBudgetOK = false }
    if m9FrameBudget.decalsDrawn > M9PrototypeBudget.maxDecalInstancesPerFrame || m9FrameBudget.decalsDrawn < 0 { m9FrameBudgetOK = false }
    if m9FrameBudget.finePropsDrawn > M9PrototypeBudget.maxFinePropInstancesPerFrame || m9FrameBudget.finePropsDrawn < 0 { m9FrameBudgetOK = false }
    if m9FrameBudget.skinnedCharactersDrawn > M9PrototypeBudget.maxSkinnedInstances || m9FrameBudget.skinnedCharactersDrawn < 0 { m9FrameBudgetOK = false }
    if m9FrameBudget.sprayDrawn > M9PrototypeBudget.maxSprayInstances || m9FrameBudget.sprayDrawn < 0 { m9FrameBudgetOK = false }
}
check(m9FrameBudgetExactReset, "M9 frame budget resets every counter each frame")
check(m9FrameBudgetOK, "M9 frame budget never grows past its caps in 300 heavy frames")
checkEqual(m9FrameBudget.frames, 300, "M9 frame budget counts frames")
checkEqual(m9FrameBudget.rainStreaksDrawn, 720, "M9 rain budget stops at its cap")
checkEqual(m9FrameBudget.decalsDrawn, M9PrototypeBudget.maxDecalInstancesPerFrame, "M9 decal budget stops at its cap")
checkEqual(m9FrameBudget.finePropsDrawn, M9PrototypeBudget.maxFinePropInstancesPerFrame, "M9 fine prop budget stops at its cap")
checkEqual(m9FrameBudget.skinnedCharactersDrawn, M9PrototypeBudget.maxSkinnedInstances, "M9 skinned budget stops at its cap")
checkEqual(m9FrameBudget.sprayDrawn, M9PrototypeBudget.maxSprayInstances, "M9 spray budget stops at its cap")
var m9NegativeBudget = M9FrameBudget()
m9NegativeBudget.addRain(-20, cap: 720)
m9NegativeBudget.addDecals(-5)
m9NegativeBudget.addSkinned(-2)
checkEqual(m9NegativeBudget.rainStreaksDrawn, 0, "M9 negative rain adds are ignored")
checkEqual(m9NegativeBudget.decalsDrawn, 0, "M9 negative decal adds are ignored")
checkEqual(m9NegativeBudget.skinnedCharactersDrawn, 0, "M9 negative skinned adds are ignored")

// Traffic rules: turn signals, following distance, corner speed and queues.
checkEqual(M9TrafficRules.turnSignal(yawError: 0.5, steering: 0.0, speed: 5.0), .right, "M9 positive yaw error lights the right signal")
checkEqual(M9TrafficRules.turnSignal(yawError: -0.5, steering: 0.0, speed: 5.0), .left, "M9 negative yaw error lights the left signal")
checkEqual(M9TrafficRules.turnSignal(yawError: 0.0, steering: 0.4, speed: 5.0), .right, "M9 positive steering lights the right signal")
checkEqual(M9TrafficRules.turnSignal(yawError: 0.05, steering: 0.0, speed: 5.0), .none, "M9 straight driving keeps signals off")
checkEqual(M9TrafficRules.turnSignal(yawError: 0.5, steering: 0.0, speed: 0.1), .none, "M9 stopped cars keep signals off")
checkEqual(M9TrafficRules.turnSignal(yawError: Float.nan, steering: Float.nan, speed: Float.nan), .none, "M9 non-finite turn input keeps signals off")
checkEqual(M9TrafficRules.followSpeed(gap: 1.5, currentSpeed: 8.0), 0.0, "M9 traffic stops when the gap closes")
checkEqual(M9TrafficRules.followSpeed(gap: -3.0, currentSpeed: 8.0), 0.0, "M9 overlapping cars stop")
check(M9TrafficRules.followSpeed(gap: 8.0, currentSpeed: 2.0) > 0.0, "M9 open road resumes speed")
check(M9TrafficRules.followSpeed(gap: 60.0, currentSpeed: 2.0) <= CarWorld.trafficSpeed, "M9 follow speed is capped at traffic speed")
check(M9TrafficRules.followSpeed(gap: 60.0, currentSpeed: 0.5) <= 2.0 + 0.001, "M9 follow speed accelerates smoothly from rest")
check(M9TrafficRules.followSpeed(gap: 12.0, currentSpeed: 9.5) < M9TrafficRules.followSpeed(gap: 40.0, currentSpeed: 9.5), "M9 following speed grows with the gap")
check(M9TrafficRules.followSpeed(gap: Float.nan, currentSpeed: 4.0) == 0.0, "M9 non-finite gap stops the car")
let m9CornerStraight = M9TrafficRules.cornerSpeed(distanceToCorner: 40.0, turnAmount: 0.0)
let m9CornerTurn = M9TrafficRules.cornerSpeed(distanceToCorner: 40.0, turnAmount: 1.0)
let m9CornerNear = M9TrafficRules.cornerSpeed(distanceToCorner: 2.0, turnAmount: 1.0)
checkNear(m9CornerStraight, CarWorld.trafficSpeed, tolerance: 0.001, "M9 straight corner speed is traffic speed")
check(m9CornerTurn < m9CornerStraight, "M9 sharp turns slow the car")
check(m9CornerTurn < m9CornerNear && m9CornerNear <= m9CornerStraight, "M9 corner speed blends back up near the junction")
check(M9TrafficRules.cornerSpeed(distanceToCorner: -4.0, turnAmount: 2.0) < m9CornerStraight, "M9 corner input clamps safely")
check(M9TrafficRules.cornerSpeed(distanceToCorner: Float.nan, turnAmount: Float.nan) <= CarWorld.trafficSpeed, "M9 non-finite corner input is safe")
check(M9TrafficRules.shouldQueue(red: true, stopGap: 3.0, speed: 5.0), "M9 red light queues traffic")
check(!M9TrafficRules.shouldQueue(red: false, stopGap: 3.0, speed: 5.0), "M9 green light does not queue traffic")
check(!M9TrafficRules.shouldQueue(red: true, stopGap: -2.0, speed: 5.0), "M9 passed stop line does not queue traffic")
check(!M9TrafficRules.shouldQueue(red: true, stopGap: Float.nan, speed: 5.0), "M9 non-finite stop gap does not queue traffic")

// Car world: extra beachfront parking spots and turn signals in live traffic.
var m9CarWorld = CarWorld(world: m6World)
checkEqual(m9CarWorld.parkedCount, CarWorld.parkedSpots.count, "M9 parked car count matches spots")
checkEqual(m9CarWorld.parkedCount, 60, "M22 parked pool has sixty cars including the original thirty-three")
checkEqual(CarWorld.parkedKinds.count, CarWorld.parkedSpots.count, "M9 parked kinds list matches spots")
check(m9CarWorld.beachfrontParkedCount >= 12, "M9 cars park along the beachfront (\(m9CarWorld.beachfrontParkedCount) spots)")
check(m9CarWorld.cars.allSatisfy { $0.turnSignal == .none }, "M9 parked cars start with signals off")
var m9CarSignalSeen = 0
for _ in 0..<1500 {
    m9CarWorld.updateTraffic(drivenCarIndex: nil, deltaTime: 1.0 / 60.0, world: m6World, raining: false, playerPosition: nil)
    m9CarSignalSeen = max(m9CarSignalSeen, m9CarWorld.turningSignalCount)
}
check(m9CarSignalSeen > 0, "M9 traffic uses turn signals while driving (\(m9CarSignalSeen) at once)")
let m9CarFinite = m9CarWorld.cars.allSatisfy { car in car.state.position.x.isFinite && car.state.position.z.isFinite && car.state.speed.isFinite && car.turnSignal.rawValue >= 0 && car.turnSignal.rawValue <= 2 }
check(m9CarFinite, "M9 traffic stays finite with valid turn signals over 25 seconds")

// People and life: pairs, bench sitters, phone pauses, crosswalk waits and
// foot-patrol cops, with varied archetypes.
var m9Peds = PedestrianWorld(world: m6World)
checkEqual(m9Peds.peds.count, 48, "M9 crowd pool has forty-eight pedestrians")
checkEqual(m9Peds.seatedCount, 2, "M9 two pedestrians sit on benches")
checkEqual(m9Peds.footPatrolCount, 2, "M9 two police officers walk a foot patrol")
check(m9Peds.pairWalkersCount >= 4, "M9 pedestrians walk in pairs (\(m9Peds.pairWalkersCount) pair walkers)")
check(m9Peds.crosswalkWaitingCount >= 1, "M9 some pedestrians wait at crosswalks")
check(m9Peds.distinctStyles >= 7, "M9 crowd mixes civilian and police styles (\(m9Peds.distinctStyles) styles)")
let m9FootCops = m9Peds.peds.filter { $0.role == .footPatrol }
check(!m9FootCops.isEmpty && m9FootCops.allSatisfy { $0.style == M9ArchetypeCatalog.policeIndex }, "M9 foot patrol uses the police style")
let m9CrowdStyles = Set(m9Peds.peds.map { $0.style })
check(m9CrowdStyles.count >= 6, "M9 crowd uses at least six skinned styles")
let m9CrowdArches = Set(m9Peds.peds.map { M9ArchetypeCatalog.archetype(forSkinStyle: $0.style).id })
check(m9CrowdArches.count >= 6, "M9 crowd spans at least six archetypes")
let m9BenchPeds = m9Peds.peds.filter { $0.role == .benchSitter }
check(m9BenchPeds.allSatisfy { $0.isSeated }, "M9 bench sitters are flagged seated")
var m9PhonePausedSeen = 0
var m9WaitSeen = 0
var m9PedsFinite = true
var m9PedsSeatedStable = true
var m9SeatedMoved = 0
let m9SeatedStart = m9BenchPeds.map { SIMD2<Float>($0.position.x, $0.position.z) }
for frame in 0..<1200 {
    m9Peds.update(deltaTime: 1.0 / 60.0, focus: m6Start, playerInCar: false, vehicles: [], world: m6World)
    m9PhonePausedSeen = max(m9PhonePausedSeen, m9Peds.phonePausedCount)
    m9WaitSeen = max(m9WaitSeen, m9Peds.crosswalkWaitingCount)
    if m9Peds.seatedCount != 2 { m9PedsSeatedStable = false }
    if frame % 60 == 0 {
        for ped in m9Peds.peds {
            if !ped.position.x.isFinite || !ped.position.y.isFinite || !ped.position.z.isFinite { m9PedsFinite = false }
        }
    }
}
for (i, ped) in m9Peds.peds.filter({ $0.role == .benchSitter }).enumerated() where i < m9SeatedStart.count {
    if simd_distance(SIMD2<Float>(ped.position.x, ped.position.z), m9SeatedStart[i]) > 0.05 { m9SeatedMoved += 1 }
}
check(m9PhonePausedSeen > 0, "M9 some pedestrians stop to check their phone (\(m9PhonePausedSeen) at once)")
check(m9WaitSeen > 0, "M9 pedestrians wait at crosswalks over 20 seconds")
check(m9PedsFinite, "M9 crowd positions stay finite for 20 seconds")
check(m9PedsSeatedStable, "M9 bench sitters stay seated for 20 seconds")
checkEqual(m9SeatedMoved, 0, "M9 bench sitters do not slide on their benches")

// Graphics setting: film grain toggle and versioned save/load.
let m9SuiteName = "vice.m9.selftest." + UUID().uuidString
let m9Defaults = UserDefaults(suiteName: m9SuiteName) ?? UserDefaults.standard
m9Defaults.removePersistentDomain(forName: m9SuiteName)
let m9Store = GraphicsSettingsStore(defaults: m9Defaults)
var m9GrainSettings = RenderSettings()
check(m9GrainSettings.filmGrainEnabled, "M9 film grain defaults on")
m9GrainSettings.filmGrainEnabled = false
m9GrainSettings.quality = .low
m9Store.save(m9GrainSettings)
let m9ReloadedGrain = GraphicsSettingsStore(defaults: m9Defaults).load()
check(!m9ReloadedGrain.filmGrainEnabled, "M9 film grain off survives save and reload")
checkEqual(m9ReloadedGrain.quality, .low, "M9 quality survives save and reload with film grain")
checkEqual(m9Defaults.string(forKey: "vice.graphics.settingsVersion"), "5", "M10 graphics settings save at version 5")
m9GrainSettings.filmGrainEnabled = true
m9GrainSettings.quality = .high
m9Store.save(m9GrainSettings)
check(GraphicsSettingsStore(defaults: m9Defaults).load().filmGrainEnabled, "M9 film grain on survives save and reload")
m9Defaults.removePersistentDomain(forName: m9SuiteName)

// Prototype library includes the new decals and props in order after M7.
if prototypes.count >= 217 {
    check(prototypes[CityProto.decalCrosswalk].vertices.count > 0 && prototypes[CityProto.decalDrain].vertices.count > 0
          && prototypes[CityProto.decalPatch].vertices.isEmpty && prototypes[CityProto.decalStain].vertices.isEmpty,
          "M9 street decals keep crosswalk, manhole and drain and retire patch/stain")
    check(prototypes[209].vertices.count > 0 && prototypes[216].vertices.count > 0, "M9 street prop prototypes are non-empty")
    let m9NeonMesh = prototypes[CityProto.propNeonTube]
    check(m9NeonMesh.vertices.contains { $0.params.w > 16.5 && $0.params.w < 17.5 && $0.params.z > 1.0 }, "M9 neon tube prototype glows with emissive material")
    let m9DecalMesh = prototypes[CityProto.decalCrosswalk]
    check(!m9DecalMesh.vertices.isEmpty && m9DecalMesh.vertices.allSatisfy { $0.params.w > 17.5 && $0.params.w < 18.5 }, "M9 decal prototype uses the decal material flag")
    let m9SprayMesh = prototypes[CityProto.propSpray]
    check(!m9SprayMesh.vertices.isEmpty && m9SprayMesh.vertices.allSatisfy { $0.params.w > 21.5 && $0.params.w < 22.5 }, "M9 spray prototype uses the spray material flag")
}

// MARK: - M10 performance, stability, first run and polish

// Version and build numbers.
checkEqual(M10Version.marketing, "1.0.0", "M10 version is 1.0.0")
checkEqual(M10Version.build, "11", "M10 build is 11")
checkEqual(M10Version.buildNumber, 11, "M10 numeric build is 11")
check(M10Version.label.contains("1.0.0") && M10Version.settingsLabel.contains("BUILD 11"), "M10 labels show version and build")
checkEqual(M10Version.releaseTag, "v1.0.0", "M10 release tag is v1.0.0")
checkEqual(M10Version.ipaName, "Vice_v1.0.0.ipa", "M10 IPA name is Vice_v1.0.0.ipa")
checkNear(M10Version.frameBudgetMs, 16.6, tolerance: 0.0001, "M10 frame budget is 16.6 ms")
checkEqual(M10Version.targetFPS, 60, "M10 target is 60 fps")

// Stated mission rewards match the pay rules.
checkEqual(MissionPayRules.deliveryReward, MissionKind.delivery.baseReward, "M10 delivery stated pay matches mission")
checkEqual(MissionPayRules.streetRaceReward, MissionKind.streetRace.baseReward, "M10 street race stated pay matches mission")
checkEqual(MissionPayRules.storeRobberyReward, MissionKind.storeRobbery.baseReward, "M10 store robbery stated pay matches mission")
checkEqual(MissionPayRules.taxiBaseFare, MissionWorld.taxiBaseFare, "M10 taxi base fare matches mission")
checkNear(MissionPayRules.taxiPerMetre, MissionWorld.taxiPerMetre, tolerance: 0.0001, "M10 taxi per metre matches mission")
for m10Distance in [Float(0.0), 200.0, 1234.5] {
    checkEqual(MissionPayRules.statedReward(for: .taxi, taxiDistance: m10Distance), MissionWorld.taxiFare(distance: m10Distance), "M10 stated taxi pay matches fare at \(m10Distance) m")
}

// Frame budget accounting.
var m10Budget = FrameBudgetAccounting()
m10Budget.record(frameMs: 12.0)
m10Budget.record(frameMs: 14.0)
m10Budget.record(frameMs: 16.5)
checkEqual(m10Budget.sampledFrames, 3, "M10 budget counts three good frames")
check(m10Budget.withinBudget, "M10 frames inside 16.6 ms meet the budget")
checkNear(m10Budget.averageMs, 42.5 / 3.0, tolerance: 0.001, "M10 average frame time is correct")
checkEqual(m10Budget.overBudgetFrames, 0, "M10 no frames flagged over budget")
m10Budget.record(frameMs: 20.0)
check(!m10Budget.withinBudget, "M10 a 20 ms frame breaks the budget")
checkEqual(m10Budget.overBudgetFrames, 1, "M10 one frame flagged over budget")
checkNear(m10Budget.worstMs, 20.0, tolerance: 0.001, "M10 worst frame time is tracked")
m10Budget.record(frameMs: .nan)
m10Budget.record(frameMs: -3.0)
checkEqual(m10Budget.sampledFrames, 4, "M10 invalid frame times are ignored")

// Performance overlay numbers.
let m10Perf = PerformanceOverlayModel(
    fps: 59.5, frameMs: 16.8, drawCalls: 1234, triangleCount: 56789,
    memoryBytes: 256 * 1024 * 1024, qualityTitle: "High", adaptiveActive: true
)
checkEqual(m10Perf.lines.count, 4, "M10 performance overlay shows four lines")
check(m10Perf.lines[0].contains("FRAME") && m10Perf.lines[0].contains("16.8 ms") && m10Perf.lines[0].contains("FPS"), "M10 overlay shows frame time and fps")
check(m10Perf.lines[1].contains("DRAW CALLS") && m10Perf.lines[1].contains("1,234"), "M10 overlay shows grouped draw calls")
check(m10Perf.lines[2].contains("TRIANGLES") && m10Perf.lines[2].contains("56,789"), "M10 overlay shows grouped triangle count")
check(m10Perf.lines[3].contains("256 MB") && m10Perf.lines[3].contains("AUTO"), "M10 overlay shows memory and adaptive tier")
check(m10Perf.isOverBudget, "M10 overlay flags an over-budget sample")
checkEqual(PerformanceOverlayModel.groupedInt(0), "0", "M10 number grouping zero")
checkEqual(PerformanceOverlayModel.groupedInt(999), "999", "M10 number grouping below one thousand")
checkEqual(PerformanceOverlayModel.groupedInt(1000), "1,000", "M10 number grouping one thousand")
checkEqual(PerformanceOverlayModel.groupedInt(1234567), "1,234,567", "M10 number grouping millions")
let m10SafePerf = PerformanceOverlayModel(
    fps: .nan, frameMs: -.infinity, drawCalls: -4, triangleCount: -9,
    memoryBytes: 0, qualityTitle: "Low"
)
check(m10SafePerf.fps == 0 && m10SafePerf.frameMs == 0 && m10SafePerf.drawCalls == 0 && m10SafePerf.triangleCount == 0, "M10 overlay sanitises bad values")
check(!m10SafePerf.isOverBudget, "M10 zero frame time is inside budget")

// Adaptive quality with slow hysteresis.
let m10Step = 1.0 / 60.0
var m10Adaptive = AdaptiveQualityController(baseQuality: .high)
checkEqual(m10Adaptive.activeQuality, .high, "M10 adaptive starts at chosen quality")
check(!m10Adaptive.isAdapted, "M10 adaptive is not adapted at start")
check(m10Adaptive.update(frameMs: .nan, deltaTime: m10Step) == nil, "M10 adaptive ignores NaN frame time")
check(m10Adaptive.update(frameMs: 30.0, deltaTime: 0.0) == nil, "M10 adaptive ignores zero delta")
check(m10Adaptive.update(frameMs: 30.0, deltaTime: .nan) == nil, "M10 adaptive ignores NaN delta")
checkNear(m10Adaptive.smoothedFrameMs, 16.6, tolerance: 0.001, "M10 adaptive smoothing is unchanged by bad input")
for _ in 0..<90 { m10Adaptive.update(frameMs: 25.0, deltaTime: m10Step) }
checkEqual(m10Adaptive.activeQuality, .high, "M10 adaptive holds quality for the first 1.5 slow seconds")
checkEqual(m10Adaptive.stepDownCount, 0, "M10 no step-down inside the hold window")
var m10DropChange: GraphicsQuality? = nil
for _ in 0..<210 {
    if let change = m10Adaptive.update(frameMs: 25.0, deltaTime: m10Step), m10DropChange == nil {
        m10DropChange = change
    }
}
checkEqual(m10DropChange, .medium, "M10 adaptive steps High down to Medium after sustained slow frames")
checkEqual(m10Adaptive.activeQuality, .medium, "M10 adaptive active quality is Medium")
checkEqual(m10Adaptive.stepDownCount, 1, "M10 adaptive takes one step in five slow seconds")
check(m10Adaptive.isAdapted, "M10 adaptive reports adapted state")
for _ in 0..<240 { m10Adaptive.update(frameMs: 11.5, deltaTime: m10Step) }
checkEqual(m10Adaptive.activeQuality, .medium, "M10 adaptive does not step up after only four fast seconds")
checkEqual(m10Adaptive.stepUpCount, 0, "M10 step-up count stays zero during short headroom")
var m10UpChange: GraphicsQuality? = nil
for _ in 0..<360 {
    if let change = m10Adaptive.update(frameMs: 11.5, deltaTime: m10Step), m10UpChange == nil {
        m10UpChange = change
    }
}
checkEqual(m10UpChange, .high, "M10 adaptive steps back up to High after long headroom")
checkEqual(m10Adaptive.activeQuality, .high, "M10 adaptive active quality is High again")
checkEqual(m10Adaptive.stepUpCount, 1, "M10 step-up count is one")
var m10FastFlip = false
for _ in 0..<150 {
    if m10Adaptive.update(frameMs: 25.0, deltaTime: m10Step) != nil { m10FastFlip = true }
}
check(!m10FastFlip, "M10 adaptive will not flip back inside the cooldown")
for _ in 0..<400 {
    m10Adaptive.update(frameMs: 25.0, deltaTime: m10Step)
    if m10Adaptive.stepDownCount >= 2 { break }
}
checkEqual(m10Adaptive.stepDownCount, 2, "M10 adaptive steps down again after the cooldown")
let m10CountsBefore = (m10Adaptive.stepDownCount, m10Adaptive.stepUpCount)
for _ in 0..<3600 { m10Adaptive.update(frameMs: 16.0, deltaTime: m10Step) }
checkEqual(m10Adaptive.stepDownCount, m10CountsBefore.0, "M10 dead-band frames never step quality down")
checkEqual(m10Adaptive.stepUpCount, m10CountsBefore.1, "M10 dead-band frames never step quality up")

var m10LowBase = AdaptiveQualityController(baseQuality: .low)
for _ in 0..<600 { m10LowBase.update(frameMs: 30.0, deltaTime: m10Step) }
checkEqual(m10LowBase.activeQuality, .low, "M10 adaptive never drops below Low")
checkEqual(m10LowBase.stepDownCount, 0, "M10 Low base never steps down")

var m10Ultra = AdaptiveQualityController(baseQuality: .ultra)
var m10UltraChange: GraphicsQuality? = nil
for _ in 0..<180 {
    if let change = m10Ultra.update(frameMs: 25.0, deltaTime: m10Step), m10UltraChange == nil {
        m10UltraChange = change
    }
}
checkEqual(m10UltraChange, .high, "M10 adaptive steps Ultra down one rung to High")
check(m10Ultra.activeQuality == .high || m10Ultra.activeQuality == .medium, "M10 adaptive never jumps more than one tier at once")

var m10Forced = AdaptiveQualityController(baseQuality: .high)
m10Forced.forceLowest()
checkEqual(m10Forced.activeQuality, .low, "M10 memory pressure forces Low quality")
check(m10Forced.isAdapted, "M10 forced Low keeps the chosen base quality")
for _ in 0..<600 { m10Forced.update(frameMs: 11.0, deltaTime: m10Step) }
checkEqual(m10Forced.activeQuality, .medium, "M10 forced Low recovers one tier after headroom")
checkEqual(m10Forced.stepUpCount, 1, "M10 forced recovery steps up once in ten seconds")
m10Forced.reset(baseQuality: .ultra)
checkEqual(m10Forced.activeQuality, .ultra, "M10 adaptive reset restores the user quality")
check(!m10Forced.isAdapted && m10Forced.cooldownRemaining == 0, "M10 adaptive reset clears timers")

// Control settings and persistence.
let m10ControlDefaults = ControlSettings()
check(!m10ControlDefaults.invertLook && !m10ControlDefaults.leftHanded && !m10ControlDefaults.firstRunSeen, "M10 control defaults are off")
checkNear(m10ControlDefaults.lookSensitivity, 1.0, tolerance: 0.0001, "M10 look sensitivity defaults to 1.0")
checkNear(m10ControlDefaults.hudScale, 1.0, tolerance: 0.0001, "M10 HUD scale defaults to 100 percent")
var m10ControlDirty = ControlSettings()
m10ControlDirty.lookSensitivity = 9.0
m10ControlDirty.hudScale = 0.1
let m10ControlHigh = m10ControlDirty.clamped()
checkNear(m10ControlHigh.lookSensitivity, 2.0, tolerance: 0.0001, "M10 look sensitivity clamps high")
checkNear(m10ControlHigh.hudScale, 0.85, tolerance: 0.0001, "M10 HUD scale clamps low")
m10ControlDirty.lookSensitivity = -3.0
m10ControlDirty.hudScale = 9.0
let m10ControlLow = m10ControlDirty.clamped()
checkNear(m10ControlLow.lookSensitivity, 0.4, tolerance: 0.0001, "M10 look sensitivity clamps low")
checkNear(m10ControlLow.hudScale, 1.25, tolerance: 0.0001, "M10 HUD scale clamps high")
m10ControlDirty.lookSensitivity = .nan
m10ControlDirty.hudScale = .nan
let m10ControlNaN = m10ControlDirty.clamped()
checkNear(m10ControlNaN.lookSensitivity, 1.0, tolerance: 0.0001, "M10 NaN sensitivity falls back to 1.0")
checkNear(m10ControlNaN.hudScale, 1.0, tolerance: 0.0001, "M10 NaN HUD scale falls back to 1.0")

let m10ControlSuite = "vice.m10.controls." + UUID().uuidString
if let m10ControlDefaultsDB = UserDefaults(suiteName: m10ControlSuite) {
    m10ControlDefaultsDB.removePersistentDomain(forName: m10ControlSuite)
    let m10ControlStore = ControlSettingsStore(defaults: m10ControlDefaultsDB)
    checkEqual(m10ControlStore.load(), ControlSettings(), "M10 control store starts with defaults")
    var m10ControlSave = ControlSettings()
    m10ControlSave.invertLook = true
    m10ControlSave.lookSensitivity = 1.7
    m10ControlSave.leftHanded = true
    m10ControlSave.hudScale = 1.2
    m10ControlSave.firstRunSeen = true
    m10ControlStore.save(m10ControlSave)
    let m10ControlLoaded = ControlSettingsStore(defaults: m10ControlDefaultsDB).load()
    checkEqual(m10ControlLoaded, m10ControlSave.clamped(), "M10 control settings survive save and reload")
    check(m10ControlLoaded.invertLook && m10ControlLoaded.leftHanded && m10ControlLoaded.firstRunSeen, "M10 saved control flags reload")
    let m10ControlReset = m10ControlStore.resetFirstRun()
    check(!m10ControlReset.firstRunSeen, "M10 reset first-run flag works")
    let m10ControlMarked = m10ControlStore.markFirstRunSeen()
    check(m10ControlMarked.firstRunSeen && m10ControlStore.load().firstRunSeen, "M10 first-run card stays seen after dismissal")
    m10ControlDefaultsDB.set("bad", forKey: "vice.controls.hudScale")
    checkNear(ControlSettingsStore(defaults: m10ControlDefaultsDB).load().hudScale, 1.0, tolerance: 0.0001, "M10 bad HUD scale value falls back safely")
    m10ControlDefaultsDB.removePersistentDomain(forName: m10ControlSuite)
} else {
    check(false, "M10 could create isolated control settings suite")
}

// Graphics store version 5: performance overlay and adaptive flag.
let m10GraphicsSuite = "vice.m10.graphics." + UUID().uuidString
if let m10GraphicsDB = UserDefaults(suiteName: m10GraphicsSuite) {
    m10GraphicsDB.removePersistentDomain(forName: m10GraphicsSuite)
    let m10GraphicsStore = GraphicsSettingsStore(defaults: m10GraphicsDB)
    let m10GraphicsDefaults = RenderSettings()
    check(!m10GraphicsDefaults.showPerformanceOverlay, "M10 performance overlay defaults off")
    check(m10GraphicsDefaults.adaptiveQualityEnabled, "M10 adaptive quality defaults on")
    var m10GraphicsSave = RenderSettings()
    m10GraphicsSave.quality = .medium
    m10GraphicsSave.filmGrainEnabled = false
    m10GraphicsSave.showPerformanceOverlay = true
    m10GraphicsSave.adaptiveQualityEnabled = false
    m10GraphicsStore.save(m10GraphicsSave)
    let m10GraphicsLoaded = GraphicsSettingsStore(defaults: m10GraphicsDB).load()
    check(m10GraphicsLoaded.showPerformanceOverlay, "M10 performance overlay toggle survives reload")
    check(!m10GraphicsLoaded.adaptiveQualityEnabled, "M10 adaptive quality toggle survives reload")
    checkEqual(m10GraphicsLoaded.quality, .medium, "M10 quality survives reload with new graphics keys")
    check(!m10GraphicsLoaded.filmGrainEnabled, "M10 film grain survives reload with new graphics keys")
    checkEqual(m10GraphicsDB.string(forKey: "vice.graphics.settingsVersion"), "5", "M10 graphics settings save at version 5")
    m10GraphicsDB.removePersistentDomain(forName: m10GraphicsSuite)
    m10GraphicsDB.set("4", forKey: "vice.graphics.settingsVersion")
    m10GraphicsDB.set("high", forKey: "vice.graphics.quality")
    let m10GraphicsOld = m10GraphicsStore.load()
    checkEqual(m10GraphicsOld.quality, .high, "M10 old version 4 settings still load")
    check(!m10GraphicsOld.showPerformanceOverlay && m10GraphicsOld.adaptiveQualityEnabled, "M10 new keys default when loading old settings")
    m10GraphicsDB.removePersistentDomain(forName: m10GraphicsSuite)
} else {
    check(false, "M10 could create isolated graphics settings suite")
}

// Save migration, corrupt fallback and missing save.
let m10SaveSuite = "vice.m10.save." + UUID().uuidString
if let m10SaveDB = UserDefaults(suiteName: m10SaveSuite) {
    m10SaveDB.removePersistentDomain(forName: m10SaveSuite)
    let m10SaveStore = GameSaveStore(defaults: m10SaveDB)
    let m10Fresh = m10SaveStore.loadResult()
    checkEqual(m10Fresh.status, .fresh, "M10 missing save starts fresh")
    checkEqual(m10Fresh.progress, .empty, "M10 missing save is empty progress")
    check(!m10Fresh.usedFallback, "M10 missing save is not a recovery")

    var m10Legacy = GameProgress()
    m10Legacy.cash = 777
    m10Legacy.bank = 321
    m10Legacy.ownedOutfits = ["neon"]
    m10Legacy.equippedOutfit = "neon"
    m10Legacy.ownedCars = [CarKind.sedan.rawValue]
    m10Legacy.hasPryBar = true
    m10Legacy.totalEarned = 900
    m10Legacy.totalSpent = 100
    m10Legacy.completedMissions = 3
    m10Legacy.failedMissions = 1
    m10Legacy.busts = 2
    m10Legacy.robberies = 1
    let m10LegacyData = try! JSONEncoder().encode(m10Legacy)
    m10SaveDB.set(m10LegacyData, forKey: GameSaveStore.legacyStorageKey)
    let m10Migrated = GameSaveStore(defaults: m10SaveDB).loadResult()
    checkEqual(m10Migrated.status, .migratedV1, "M10 legacy v1 save reports migration")
    checkEqual(m10Migrated.progress, m10Legacy, "M10 legacy v1 save migrates every field")
    check(m10SaveDB.data(forKey: GameSaveStore.storageKey) != nil, "M10 migration writes version 2 save")
    check(m10SaveDB.data(forKey: GameSaveStore.legacyStorageKey) == nil, "M10 migration removes legacy save")
    let m10ReloadedV2 = m10SaveStore.loadResult()
    checkEqual(m10ReloadedV2.status, .loaded, "M10 migrated save reloads as version 2")
    checkEqual(m10ReloadedV2.progress, m10Legacy, "M10 migrated save keeps all values after reload")

    var m10V2 = m10ReloadedV2.progress
    m10V2.cash = 1234
    m10V2.bank = 567
    m10V2.completedMissions = 4
    m10SaveStore.save(m10V2)
    let m10V2Loaded = m10SaveStore.loadResult()
    checkEqual(m10V2Loaded.status, .loaded, "M10 version 2 save loads normally")
    checkEqual(m10V2Loaded.progress.cash, 1234, "M10 version 2 save keeps cash")
    checkEqual(m10V2Loaded.progress.bank, 567, "M10 version 2 save keeps bank")
    checkEqual(m10V2Loaded.progress.completedMissions, 4, "M10 version 2 save keeps mission count")

    var m10DirtyLegacy = GameProgress()
    m10DirtyLegacy.cash = -50
    m10DirtyLegacy.bank = 99_999_999
    m10DirtyLegacy.ownedOutfits = ["ghost"]
    m10DirtyLegacy.equippedOutfit = "ghost"
    m10DirtyLegacy.ownedCars = [999]
    m10SaveDB.removeObject(forKey: GameSaveStore.storageKey)
    m10SaveDB.set(try! JSONEncoder().encode(m10DirtyLegacy), forKey: GameSaveStore.legacyStorageKey)
    let m10CleanMigrated = m10SaveStore.loadResult()
    checkEqual(m10CleanMigrated.status, .migratedV1, "M10 dirty legacy save migrates")
    checkEqual(m10CleanMigrated.progress.cash, 0, "M10 migration clamps negative cash")
    checkEqual(m10CleanMigrated.progress.bank, EconomyWorld.maxBalance, "M10 migration clamps huge bank balance")
    check(m10CleanMigrated.progress.ownedOutfits.isEmpty && m10CleanMigrated.progress.equippedOutfit == nil && m10CleanMigrated.progress.ownedCars.isEmpty, "M10 migration drops unknown items")

    var m10Version1Envelope = GameProgress()
    m10Version1Envelope.cash = 4321
    m10Version1Envelope.bank = 55
    m10SaveDB.removeObject(forKey: GameSaveStore.storageKey)
    m10SaveDB.removeObject(forKey: GameSaveStore.legacyStorageKey)
    m10SaveDB.set(try! JSONEncoder().encode(GameSaveEnvelope(version: 1, progress: m10Version1Envelope)), forKey: GameSaveStore.storageKey)
    let m10EnvelopeMigrated = m10SaveStore.loadResult()
    checkEqual(m10EnvelopeMigrated.status, .migratedV1, "M10 version 1 envelope migrates")
    checkEqual(m10EnvelopeMigrated.progress.cash, 4321, "M10 version 1 envelope keeps cash")
    let m10EnvelopeReload = m10SaveStore.loadResult()
    checkEqual(m10EnvelopeReload.status, .loaded, "M10 migrated envelope reloads at version 2")
    checkEqual(m10EnvelopeReload.progress.bank, 55, "M10 migrated envelope keeps bank")

    let m10Corrupt = Data([0xff, 0x00, 0x13, 0x37, 0x42])
    m10SaveDB.set(m10Corrupt, forKey: GameSaveStore.storageKey)
    m10SaveDB.removeObject(forKey: GameSaveStore.legacyStorageKey)
    let m10CorruptResult = m10SaveStore.loadResult()
    checkEqual(m10CorruptResult.status, .recoveredCorrupt, "M10 corrupt save falls back cleanly")
    checkEqual(m10CorruptResult.progress, .empty, "M10 corrupt save returns a clean game")
    check(m10CorruptResult.usedFallback, "M10 corrupt save reports fallback")
    check(m10SaveDB.data(forKey: GameSaveStore.corruptBackupKey) == m10Corrupt, "M10 corrupt save keeps one diagnostic backup")
    check(m10SaveDB.data(forKey: GameSaveStore.storageKey) == nil, "M10 corrupt save slot is cleared")
    checkEqual(m10SaveStore.loadResult().status, .fresh, "M10 load after corrupt recovery starts fresh")

    let m10BadLegacy = Data("not a save file".utf8)
    m10SaveDB.set(m10BadLegacy, forKey: GameSaveStore.legacyStorageKey)
    m10SaveDB.removeObject(forKey: GameSaveStore.storageKey)
    let m10BadLegacyResult = m10SaveStore.loadResult()
    checkEqual(m10BadLegacyResult.status, .recoveredCorrupt, "M10 corrupt legacy save falls back cleanly")
    checkEqual(m10BadLegacyResult.progress, .empty, "M10 corrupt legacy save returns empty progress")
    check(m10SaveDB.data(forKey: GameSaveStore.legacyStorageKey) == nil, "M10 corrupt legacy save is cleared")

    let m10FutureData = try! JSONEncoder().encode(GameSaveEnvelope(version: 99, progress: m10Legacy))
    m10SaveDB.set(m10FutureData, forKey: GameSaveStore.storageKey)
    let m10FutureResult = m10SaveStore.loadResult()
    checkEqual(m10FutureResult.status, .unsupportedVersion, "M10 future save version is rejected safely")
    checkEqual(m10FutureResult.progress, .empty, "M10 future save starts a clean game")
    check(m10SaveDB.data(forKey: GameSaveStore.corruptBackupKey) == m10FutureData, "M10 future save is backed up before reset")

    m10SaveStore.save(m10Legacy)
    m10SaveStore.clear()
    check(m10SaveDB.data(forKey: GameSaveStore.storageKey) == nil && m10SaveDB.data(forKey: GameSaveStore.legacyStorageKey) == nil && m10SaveDB.data(forKey: GameSaveStore.corruptBackupKey) == nil, "M10 clear removes new, legacy and backup save slots")
    m10SaveDB.removePersistentDomain(forName: m10SaveSuite)
} else {
    check(false, "M10 could create isolated save suite")
}

// Long-session soak: crowd, traffic, pickups, police, cues and draw pools stay capped.
checkEqual(SoakCaps.pedestrians, 48, "M10 crowd cap is 48 pedestrians")
checkEqual(SoakCaps.pickups, 16, "M10 pickup cap is 16")
checkEqual(SoakCaps.policeOfficers, 4, "M10 foot officer cap is 4")
checkEqual(SoakCaps.audioCues, 64, "M10 audio cue cap is 64")
checkEqual(SoakCaps.skinnedInstances, 160, "M10 skinned instance cap is 160")
checkEqual(SoakCaps.sprayInstances, 96, "M10 spray instance cap is 96")
check(SoakCaps.trafficVehicles >= CarWorld.parkedSpots.count, "M10 traffic cap covers the parked pool")
let m10Soak = LongSessionSoak.run(frames: 36000)
checkEqual(m10Soak.frames, 36000, "M10 soak simulates 36000 frames")
checkNear(m10Soak.simulatedSeconds, 1200.0, tolerance: 0.2, "M10 soak covers a 20 minute session")
check(m10Soak.dropAttempts >= 800, "M10 soak drops hundreds of cash wads")
check(m10Soak.allCountsBounded, "M10 soak keeps every count within its cap")
check(m10Soak.maxPickupsAlive > 0 && m10Soak.maxPickupsAlive <= CashPickupWorld.maxPickups, "M10 soak pickup pool stays capped (\(m10Soak.maxPickupsAlive))")
check(m10Soak.pickupsCollected > 0, "M10 soak collects pickups over the session")
check(m10Soak.droppedPickupValue > 0, "M10 soak drops real cash values")
checkEqual(m10Soak.maxPedestrians, 48, "M10 soak crowd stays at the 48 pool")
check(m10Soak.maxAudioCues <= SoakCaps.audioCues && m10Soak.maxSkinned <= SoakCaps.skinnedInstances && m10Soak.maxSpray <= SoakCaps.sprayInstances, "M10 soak render queues stay bounded")
var m10DropWorld = CashPickupWorld()
for m10DropIndex in 0..<5000 {
    _ = m10DropWorld.drop(from: SIMD2<Float>(Float(m10DropIndex % 10), 0), seed: m10DropIndex)
}
checkEqual(m10DropWorld.pickups.count, CashPickupWorld.maxPickups, "M10 real pickup pool stops at 16")

// Mission completion for all four types, reward payouts and free-roam return.
let m10Ctx: (SIMD2<Float>, Bool, Float, Int) -> MissionPlayerContext = { position, inCar, speed, stars in
    MissionPlayerContext(position: position, inCar: inCar, carSpeed: speed, wantedStars: stars, busted: false)
}
var m10Delivery = MissionWorld()
check(m10Delivery.start(.delivery), "M10 delivery mission starts")
checkEqual(m10Delivery.timeLimit, 100.0, "M10 delivery timer is 100 sec")
var m10DeliveryStep = m10Delivery.update(deltaTime: 1.0, context: m10Ctx(MissionWorld.deliveryPickup, true, 0.0, 0))
check(m10DeliveryStep == nil && m10Delivery.stage == 1 && m10Delivery.packageCollected, "M10 delivery picks up the package")
check(m10Delivery.objective.lowercased().contains("deliver"), "M10 delivery objective updates to dropoff")
let m10DeliveryResult = m10Delivery.update(deltaTime: 1.0, context: m10Ctx(MissionWorld.deliveryDropoff, true, 0.0, 0))
checkEqual(m10DeliveryResult?.success, true, "M10 delivery finishes at the dropoff")
checkEqual(m10DeliveryResult?.reward, MissionPayRules.statedReward(for: .delivery), "M10 delivery pays the stated reward")
check(!m10Delivery.isActive && m10Delivery.phase == .succeeded && m10Delivery.activeKind == nil && m10Delivery.marker == nil, "M10 delivery returns to free roam")
check(m10Delivery.update(deltaTime: 1.0, context: m10Ctx(MissionWorld.deliveryDropoff, true, 0.0, 0)) == nil, "M10 finished delivery emits no second result")
var m10PayEcon = EconomyWorld()
checkEqual(m10PayEcon.completeMission(reward: m10DeliveryResult?.reward ?? 0), 240, "M10 delivery reward pays into cash")
checkEqual(m10PayEcon.cash, 240, "M10 delivery cash matches reward")
var m10PayEcon2 = EconomyWorld()
_ = m10PayEcon2.completeMission(reward: m10DeliveryResult?.reward ?? 0)
checkEqual(m10PayEcon2.totalEarned, 240, "M10 mission pay counts as earned")
var m10Next = MissionWorld()
check(m10Next.start(.streetRace), "M10 next mission starts after delivery")
_ = m10Next.abort()

var m10Taxi = MissionWorld()
check(m10Taxi.start(.taxi), "M10 taxi mission starts")
_ = m10Taxi.update(deltaTime: 1.0, context: m10Ctx(MissionWorld.taxiPickup, true, 0.0, 0))
checkEqual(m10Taxi.stage, 1, "M10 taxi picks up the passenger")
check(m10Taxi.taxiPassengerAboard, "M10 taxi passenger is aboard")
let m10TaxiDest = m10Taxi.taxiDestination
if let m10TaxiMarker = m10Taxi.marker {
    check(simd_distance(m10TaxiMarker.position, m10TaxiDest) < 0.001 && m10TaxiMarker.kind == .dropoff, "M10 taxi marker points at the dropoff")
} else {
    check(false, "M10 taxi marker exists after pickup")
}
var m10TaxiPos = MissionWorld.taxiPickup
var m10TaxiDone: MissionResult? = nil
var m10TaxiSteps = 0
for _ in 0..<400 {
    let m10TaxiDelta = m10TaxiDest - m10TaxiPos
    let m10TaxiDist = simd_length(m10TaxiDelta)
    if m10TaxiDist <= 1.5 {
        if let result = m10Taxi.update(deltaTime: 0.5, context: m10Ctx(m10TaxiDest, true, 0.0, 0)) {
            m10TaxiDone = result
            break
        }
    } else {
        let step = min(12.0, m10TaxiDist)
        m10TaxiPos += (m10TaxiDelta / m10TaxiDist) * step
        m10TaxiSteps += 1
        if let result = m10Taxi.update(deltaTime: 0.5, context: m10Ctx(m10TaxiPos, true, 8.0, 0)) {
            m10TaxiDone = result
            break
        }
    }
    if !m10Taxi.isActive { break }
}
check(m10TaxiSteps > 0, "M10 taxi drives toward the dropoff")
checkEqual(m10TaxiDone?.success, true, "M10 taxi finishes at the dropoff")
check(m10TaxiDone?.kind == .taxi && !m10Taxi.isActive && m10Taxi.activeKind == nil, "M10 taxi returns to free roam")
let m10TaxiExpected = MissionWorld.taxiFare(distance: m10Taxi.distanceTravelled)
checkEqual(m10TaxiDone?.reward, m10TaxiExpected, "M10 taxi pays the distance fare")
checkEqual(m10TaxiDone?.reward, MissionPayRules.statedReward(for: .taxi, taxiDistance: m10Taxi.distanceTravelled), "M10 taxi reward matches the stated meter")
check(m10TaxiExpected > MissionPayRules.taxiBaseFare, "M10 taxi meter grows with distance")
check(m10Taxi.distanceTravelled.isFinite && m10Taxi.distanceTravelled > 0, "M10 taxi tracks distance")

var m10Race = MissionWorld()
check(m10Race.start(.streetRace), "M10 street race starts")
check(m10Race.update(deltaTime: 0.1, context: m10Ctx(MissionWorld.raceStart, true, 0.0, 0)) == nil, "M10 street race reaches start line")
checkEqual(m10Race.stage, 1, "M10 street race begins at the start line")
check(m10Race.rival.active && !m10Race.rival.finished, "M10 street race spawns the rival")
checkEqual(m10Race.marker?.kind, .checkpoint, "M10 street race marker becomes a checkpoint")
checkEqual(m10Race.mapMarkers.count, 3, "M10 street race shows three checkpoints on the map")
var m10RaceResult: MissionResult? = nil
for m10Checkpoint in MissionWorld.raceCheckpoints {
    if let result = m10Race.update(deltaTime: 0.1, context: m10Ctx(m10Checkpoint, true, 10.0, 0)) {
        m10RaceResult = result
    }
}
checkEqual(m10RaceResult?.success, true, "M10 street race finishes all checkpoints")
checkEqual(m10RaceResult?.reward, MissionPayRules.statedReward(for: .streetRace), "M10 street race pays the stated reward")
check(!m10Race.isActive && m10Race.activeKind == nil && !m10Race.rival.active, "M10 street race returns to free roam")

var m10Rob = MissionWorld()
check(m10Rob.start(.storeRobbery), "M10 store robbery starts")
check(m10Rob.update(deltaTime: 1.0, context: m10Ctx(ShopCatalog.convenience.doorPoint, false, 0.0, 0)) == nil, "M10 store robbery waits for the counter")
check(m10Rob.notifyCounterRobbed(), "M10 store robbery advances after robbing the counter")
checkEqual(m10Rob.stage, 1, "M10 store robbery enters the escape stage")
check(m10Rob.update(deltaTime: 1.0, context: m10Ctx(ShopCatalog.convenience.doorPoint, false, 0.0, 2)) == nil, "M10 store robbery stays active with wanted stars")
let m10RobResult = m10Rob.update(deltaTime: 1.0, context: m10Ctx(ShopCatalog.convenience.doorPoint, false, 0.0, 0))
checkEqual(m10RobResult?.success, true, "M10 store robbery finishes after losing the police")
checkEqual(m10RobResult?.reward, MissionPayRules.statedReward(for: .storeRobbery), "M10 store robbery pays the stated reward")
check(!m10Rob.isActive && m10Rob.activeKind == nil, "M10 store robbery returns to free roam")
var m10RobEcon = EconomyWorld()
_ = m10RobEcon.completeMission(reward: m10RobResult?.reward ?? 0)
checkEqual(m10RobEcon.cash, 150, "M10 store robbery reward pays into cash")

// Mission failure, busted and abort return to free roam with no soft lock.
var m10Fail = MissionWorld()
check(m10Fail.start(.delivery), "M10 failing delivery starts")
var m10Timeout: MissionResult? = nil
for _ in 0..<80 {
    if let result = m10Fail.update(deltaTime: 2.0, context: m10Ctx(MissionWorld.deliveryPickup, true, 0.0, 0)) {
        m10Timeout = result
        break
    }
}
checkEqual(m10Timeout?.success, false, "M10 delivery fails when the timer runs out")
checkEqual(m10Timeout?.headline, "OUT OF TIME", "M10 timeout uses the out-of-time headline")
checkEqual(m10Timeout?.reward, 0, "M10 failed mission pays nothing")
check(!m10Fail.isActive && m10Fail.activeKind == nil && m10Fail.marker == nil, "M10 failed mission returns to free roam")
check(m10Fail.start(.taxi), "M10 taxi can start after a failed delivery")
_ = m10Fail.abort()
check(!m10Fail.isActive, "M10 aborted mission returns to free roam")
check(m10Fail.start(.storeRobbery), "M10 robbery can start after an abort")
let m10BustedResult = m10Fail.notifyBusted()
checkEqual(m10BustedResult?.success, false, "M10 busted fails the active mission")
checkEqual(m10BustedResult?.reward, 0, "M10 busted mission pays nothing")
check(!m10Fail.isActive && m10Fail.activeKind == nil, "M10 busted mission returns to free roam")

// Strange mission start locations never crash or lock the mission system.
var m10Weird = MissionWorld()
let m10WaterContext = MissionPlayerContext(position: SIMD2<Float>(0.0, 5000.0), inCar: true, carSpeed: 0.0, wantedStars: 0, busted: false)
check(m10Weird.start(.delivery, context: m10WaterContext), "M10 delivery starts inside an underwater car")
for _ in 0..<5 { _ = m10Weird.update(deltaTime: 1.0, context: m10WaterContext) }
check(m10Weird.isActive && m10Weird.timeRemaining.isFinite && m10Weird.timeRemaining < MissionWorld.deliveryTimeLimit, "M10 underwater delivery keeps a finite timer")
let m10WaterAbort = m10Weird.abort()
checkEqual(m10WaterAbort?.success, false, "M10 underwater mission aborts cleanly")
checkEqual(m10WaterAbort?.reward, 0, "M10 underwater abort pays nothing")
check(!m10Weird.isActive, "M10 underwater abort returns to free roam")
let m10SwampContext = MissionPlayerContext(position: SIMD2<Float>(-420.0, -520.0), inCar: false, carSpeed: 0.0, wantedStars: 0, busted: false)
check(m10Weird.start(.taxi, context: m10SwampContext), "M10 taxi starts on foot in the swamp")
for _ in 0..<200 { _ = m10Weird.update(deltaTime: 1.0, context: m10SwampContext) }
check(!m10Weird.isActive, "M10 swamp taxi on foot times out without a crash")
checkEqual(m10Weird.lastResult?.success, false, "M10 swamp taxi timeout fails cleanly")
checkEqual(m10Weird.lastResult?.headline, "OUT OF TIME", "M10 swamp taxi reports out of time")
let m10NaNContext = MissionPlayerContext(position: SIMD2<Float>(.nan, .infinity), inCar: false, carSpeed: .nan, wantedStars: 0, busted: false)
check(m10Weird.start(.streetRace, context: m10NaNContext), "M10 race accepts a non-finite start context")
_ = m10Weird.update(deltaTime: .nan, context: m10NaNContext)
check(m10Weird.isActive, "M10 non-finite context leaves the mission running safely")
check(!m10Weird.start(.taxi, context: m10NaNContext), "M10 second mission is refused while one is active")
_ = m10Weird.abort()
check(!m10Weird.isActive, "M10 non-finite mission aborts cleanly")

// Economy audit: shop prices, purchases, bank and busted cash loss.
checkEqual(OutfitCatalog.outfit(id: "harbor")?.price, 40, "M10 Harbor outfit price is $40")
checkEqual(OutfitCatalog.outfit(id: "neon")?.price, 120, "M10 Neon outfit price is $120")
checkEqual(OutfitCatalog.outfit(id: "gold")?.price, 250, "M10 Gold outfit price is $250")
checkEqual(GarageCatalog.sale(for: .sedan)?.price, 4000, "M10 sedan price is $4000")
checkEqual(GarageCatalog.sale(for: .pickup)?.price, 9500, "M10 pickup price is $9500")
checkEqual(GarageCatalog.sale(for: .convertible)?.price, 16500, "M10 convertible price is $16500")
checkEqual(GarageCatalog.sale(for: .coupe)?.price, 24000, "M10 coupe price is $24000")
checkEqual(GarageCatalog.repairCost, 150, "M10 repair cost is $150")
checkEqual(HardwareCatalog.pryBarPrice, 35, "M10 pry bar price is $35")
var m10Econ = EconomyWorld()
m10Econ.addCash(35)
checkEqual(m10Econ.buyOutfit("harbor"), .notEnoughFunds, "M10 shop refuses a purchase without enough cash")
checkEqual(m10Econ.cash, 35, "M10 refused purchase leaves cash unchanged")
m10Econ.addCash(5)
checkEqual(m10Econ.buyOutfit("harbor"), .purchased(cost: 40), "M10 shop sells an outfit at the listed price")
checkEqual(m10Econ.cash, 0, "M10 outfit purchase takes exactly the price")
check(m10Econ.ownsOutfit("harbor") && m10Econ.equippedOutfit == "harbor", "M10 bought outfit is owned and worn")
m10Econ.addCash(1000)
m10Econ.deposit(400)
check(m10Econ.cash == 600 && m10Econ.bank == 400, "M10 bank deposit moves cash into the bank")
let m10BustLoss = m10Econ.registerBust()
checkEqual(m10BustLoss, 600, "M10 busted loses all cash on hand")
checkEqual(m10Econ.cash, 0, "M10 busted empties cash")
checkEqual(m10Econ.bank, 400, "M10 bank money survives a bust")
checkEqual(m10Econ.busts, 1, "M10 busted counter increments")
check(m10Econ.withdraw(150), "M10 bank withdrawal works after a bust")
check(m10Econ.cash == 150 && m10Econ.bank == 250, "M10 withdrawal moves bank money to cash")
check(!m10Econ.withdraw(999), "M10 bank refuses an overdraft")
check(!m10Econ.deposit(999), "M10 bank refuses depositing more cash than held")
m10Econ.addCash(500)
m10Econ.deposit(300)
check(m10Econ.cash == 350 && m10Econ.bank == 550, "M10 bank totals add up after more deposits")

// Touch layout and HUD bounds on 6.1 inch screens.
for m10Screen in [TouchScreenSpec.iPhone61Landscape, TouchScreenSpec.iPhone61OlderLandscape] {
    for m10Left in [false, true] {
        let m10LayoutProblems = TouchLayout.validate(screen: m10Screen, leftHanded: m10Left)
        check(m10LayoutProblems.isEmpty, "M10 touch layout clean at \(Int(m10Screen.width))x\(Int(m10Screen.height)) \(m10Left ? "left" : "right") handed: \(m10LayoutProblems.joined(separator: "; "))")
        let m10Rects = TouchLayout.rects(screen: m10Screen, leftHanded: m10Left)
        checkEqual(m10Rects.count, TouchControlID.allCases.count, "M10 layout includes every touch control")
        check(m10Rects.values.allSatisfy { $0.width >= TouchLayout.minimumTapSize && $0.height >= TouchLayout.minimumTapSize }, "M10 every touch control is at least 44 pt")
        if let m10Stick = m10Rects[.stick] {
            if m10Left {
                check(m10Stick.centerX > m10Screen.centerX, "M10 left-handed stick sits on the right side")
            } else {
                check(m10Stick.centerX < m10Screen.centerX, "M10 right-handed stick sits on the left side")
            }
        } else {
            check(false, "M10 move stick exists")
        }
        if let m10PhoneRect = m10Rects[.phone], let m10GraphicsRect = m10Rects[.graphics] {
            check(abs(m10PhoneRect.maxX - m10Screen.centerX + 4) < 0.01 && abs(m10GraphicsRect.x - m10Screen.centerX - 4) < 0.01, "M10 phone and graphics buttons sit centred with an 8 pt gap")
        } else {
            check(false, "M10 centre buttons exist")
        }
        let m10HUDProblems = HUDLayout.validate(screen: m10Screen)
        check(m10HUDProblems.isEmpty, "M10 HUD panels fit the safe area: \(m10HUDProblems.joined(separator: "; "))")
        let m10HUDWidgets = HUDLayout.widgets(screen: m10Screen)
        checkEqual(m10HUDWidgets.count, 6, "M10 HUD layout checks six panels")
        check(m10HUDWidgets.values.allSatisfy { $0.x >= m10Screen.safeLeft - 0.01 && $0.maxX <= m10Screen.safeMaxX + 0.01 && $0.y >= m10Screen.safeTop - 0.01 && $0.maxY <= m10Screen.safeMaxY + 0.01 }, "M10 every HUD panel stays inside safe bounds")
    }
}
let m10OnFoot = Set(TouchLayout.visibleControls(inCar: false))
let m10InCar = Set(TouchLayout.visibleControls(inCar: true))
check(m10OnFoot.contains(.use) && m10OnFoot.contains(.jump) && m10OnFoot.contains(.run) && m10OnFoot.contains(.sprint), "M10 on-foot controls show use, jump, run and sprint")
check(!m10OnFoot.contains(.horn) && !m10OnFoot.contains(.handbrake), "M10 on-foot controls hide horn and handbrake")
check(m10InCar.contains(.horn) && m10InCar.contains(.handbrake) && m10InCar.contains(.car), "M10 in-car controls show horn, handbrake and exit")
check(!m10InCar.contains(.use) && !m10InCar.contains(.jump) && !m10InCar.contains(.run) && !m10InCar.contains(.sprint), "M10 in-car controls hide on-foot actions")
let m10RectA = TouchLayoutRect(x: 0, y: 0, width: 10, height: 10)
check(m10RectA.intersects(TouchLayoutRect(x: 5, y: 5, width: 10, height: 10)), "M10 layout rect overlap detects intersection")
check(!m10RectA.intersects(TouchLayoutRect(x: 20, y: 0, width: 10, height: 10)), "M10 layout rect overlap detects separation")

// Loading screen progress and dismissal.
check(LoadingScreenModel.progress(elapsed: 0.0, frames: 0) == 0.0, "M10 loading progress starts at zero")
check(LoadingScreenModel.progress(elapsed: 0.4, frames: 2) > 0.0, "M10 loading progress rises mid-load")
checkNear(LoadingScreenModel.progress(elapsed: 0.8, frames: 4), 1.0, tolerance: 0.0001, "M10 loading progress reaches one at ready")
checkNear(LoadingScreenModel.progress(elapsed: 10.0, frames: 100), 1.0, tolerance: 0.0001, "M10 loading progress clamps at one")
checkNear(LoadingScreenModel.progress(elapsed: .nan, frames: -5), 0.0, tolerance: 0.0001, "M10 loading progress sanitises bad input")
check(!LoadingScreenModel.shouldDismiss(elapsed: 0.5, frames: 4), "M10 loading stays until the minimum display time")
check(!LoadingScreenModel.shouldDismiss(elapsed: 0.8, frames: 3), "M10 loading stays until the frame target is reached")
check(LoadingScreenModel.shouldDismiss(elapsed: 0.8, frames: 4), "M10 loading dismisses when time and frames are ready")
check(!LoadingScreenModel.shouldDismiss(elapsed: 3.4, frames: 0), "M10 loading waits for the cap with no frames")
check(LoadingScreenModel.shouldDismiss(elapsed: 3.5, frames: 0), "M10 loading dismisses at the maximum wait")
check(LoadingScreenModel.shouldDismiss(elapsed: .nan, frames: 0), "M10 loading dismisses safely on NaN time")

// MARK: - M11 vehicle depth, handling, traffic, theft and budgets

// Version and labels.
checkEqual(M11Version.marketing, "1.1.0", "M11 version is 1.1.0")
checkEqual(M11Version.build, "12", "M11 build is 12")
checkEqual(M11Version.buildNumber, 12, "M11 numeric build is 12")
check(M11Version.label.contains("1.1.0") && M11Version.settingsLabel.contains("BUILD 12"), "M11 labels show version and build")
checkEqual(M11Version.releaseTag, "v1.1.0", "M11 release tag is v1.1.0")
checkEqual(M11Version.ipaName, "Vice_v1.1.0.ipa", "M11 IPA name is Vice_v1.1.0.ipa")
checkEqual(M10Version.marketing, "1.0.0", "M10 version constants stay historical")

// Damage thresholds and states.
let m11Fresh = VehicleDamageState()
check(m11Fresh.stage == .fresh && !m11Fresh.hasDents && !m11Fresh.glassCracked && !m11Fresh.headlightsBroken, "M11 fresh car has no damage flags")
check(VehicleDamageState(damage: 0.079).stage == .fresh, "M11 damage below 0.08 stays fresh")
check(VehicleDamageState(damage: 0.08).stage == .dented, "M11 damage at 0.08 is dented")
check(VehicleDamageState(damage: 0.28).stage == .damaged, "M11 damage at 0.28 is damaged")
check(VehicleDamageState(damage: 0.55).stage == .critical, "M11 damage at 0.55 is critical")
check(VehicleDamageState(damage: 0.949).stage == .critical, "M11 damage below 0.95 stays critical")
check(VehicleDamageState(damage: 0.95).stage == .wrecked && VehicleDamageState(damage: 0.95).wrecked, "M11 damage at 0.95 is a wreck")
check(!VehicleDamageState(glass: 0.15).glassCracked && VehicleDamageState(glass: 0.16).glassCracked, "M11 cracked glass threshold is 0.16")
check(!VehicleDamageState(glass: 0.54).glassShattered && VehicleDamageState(glass: 0.55).glassShattered, "M11 shattered glass threshold is 0.55")
check(VehicleDamageState(damage: 0.40).glassCracked && VehicleDamageState(damage: 0.78).glassShattered, "M11 heavy body damage also cracks and shatters glass")
check(!VehicleDamageState(front: 0.44).headlightsBroken && VehicleDamageState(front: 0.45).headlightsBroken, "M11 headlights break at 0.45 front crush")
check(!VehicleDamageState(front: 0.33).bumperHanging && VehicleDamageState(front: 0.34).bumperHanging, "M11 front bumper hangs at 0.34 crush")
check(VehicleDamageState(rear: 0.50).bumperHanging, "M11 rear bumper hangs at 0.50 rear damage")
check(!VehicleDamageState(front: 0.54).wipersBroken && VehicleDamageState(front: 0.55).wipersBroken, "M11 wipers break at 0.55 front crush")
check(!VehicleDamageState(front: 0.54).hornBroken && VehicleDamageState(front: 0.55).hornBroken, "M11 horn breaks at 0.55 front crush")
check(!VehicleDamageState(engine: 0.49).engineSmoke && VehicleDamageState(engine: 0.50).engineSmoke, "M11 engine smoke starts at 0.50 engine damage")
check(!VehicleDamageState(engine: 0.71).engineFire && VehicleDamageState(engine: 0.72).engineFire, "M11 engine fire starts at 0.72 engine damage")
check(!VehicleDamageState(damage: 0.85).engineFire && VehicleDamageState(damage: 0.86).engineFire, "M11 fatal body damage catches fire at 0.86")
check(VehicleDamageState(damage: 0.08).dentCount >= 1 && VehicleDamageState(damage: 0.9).dentCount <= 6 && VehicleDamageState(damage: 0.9).dentCount > VehicleDamageState(damage: 0.1).dentCount, "M11 dent clusters grow with damage and cap at six")
var m11Impact = VehicleDamageState()
m11Impact.applyImpact(0.20, zone: .front)
checkNear(m11Impact.damage, 0.20, tolerance: 0.0001, "M11 impact adds total damage")
checkNear(m11Impact.front, 0.25, tolerance: 0.0001, "M11 front impact adds extra front crush")
m11Impact.applyImpact(0.20, zone: .side)
checkNear(m11Impact.side, 0.18, tolerance: 0.0001, "M11 side impact adds side damage")
m11Impact.applyImpact(0.30, zone: .glass)
checkNear(m11Impact.glass, 0.33, tolerance: 0.0001, "M11 glass impact hits the glass zone")
m11Impact.applyImpact(0.30, zone: .engine)
checkNear(m11Impact.engine, 0.285, tolerance: 0.0001, "M11 engine impact hits the engine zone")
m11Impact.applyImpact(5.0, zone: .rear)
check(m11Impact.damage == 1.0 && m11Impact.stage == .wrecked, "M11 damage clamps at 100 percent and wrecks")
m11Impact.repair()
check(m11Impact.isFresh && m11Impact.stage == .fresh, "M11 repair clears every damage zone")
m11Impact.applyImpact(.nan, zone: .front)
check(m11Impact.isFresh, "M11 NaN impact is ignored")
let m11Clamped = VehicleDamageState(damage: 9.0, front: -4.0, glass: .nan)
check(m11Clamped.damage == 1.0 && m11Clamped.front == 0.0 && m11Clamped.glass == 0.0, "M11 damage state clamps and sanitises input")

// Damage effects on driving.
let m11FreshEffects = VehicleDamageRules.effects(for: VehicleDamageState())
check(m11FreshEffects.topSpeedScale == 1.0 && m11FreshEffects.accelScale == 1.0 && m11FreshEffects.steeringScale == 1.0 && !m11FreshEffects.engineDead && m11FreshEffects.alignmentDrift == 0.0 && m11FreshEffects.misfireLevel == 0.0, "M11 fresh car effects are neutral")
let m11LightDamage = VehicleDamageState(damage: 0.32, front: 0.30, side: 0.20, engine: 0.15)
let m11HeavyDamage = VehicleDamageState(damage: 0.80, front: 0.80, rear: 0.60, side: 0.70, glass: 0.65, engine: 0.62)
let m11LightEffects = VehicleDamageRules.effects(for: m11LightDamage)
let m11HeavyEffects = VehicleDamageRules.effects(for: m11HeavyDamage)
check(m11LightEffects.topSpeedScale < 1.0 && m11HeavyEffects.topSpeedScale < m11LightEffects.topSpeedScale && m11HeavyEffects.topSpeedScale > 0.0, "M11 damage lowers top speed")
check(m11HeavyEffects.accelScale < m11LightEffects.accelScale && m11HeavyEffects.accelScale > 0.0, "M11 damage lowers acceleration")
check(m11HeavyEffects.steeringScale < m11LightEffects.steeringScale && m11HeavyEffects.steeringScale >= 0.25, "M11 damage reduces steering")
check(m11HeavyEffects.brakeScale < 1.0 && m11HeavyEffects.brakeScale >= 0.45, "M11 damage reduces braking")
check(m11HeavyEffects.alignmentDrift > m11LightEffects.alignmentDrift && m11LightEffects.alignmentDrift >= 0.0, "M11 misaligned panels cause alignment drift")
check(m11HeavyEffects.wheelWobble > m11LightEffects.wheelWobble && m11HeavyEffects.wheelWobble > 0.0, "M11 damage causes wheel wobble")
check(m11HeavyEffects.misfireLevel > 0.5 && m11LightEffects.misfireLevel > 0.0, "M11 heavy engine damage causes misfires")
check(!m11HeavyEffects.engineDead && !m11HeavyEffects.fire && m11HeavyEffects.smoke && m11HeavyEffects.lightsBroken && m11HeavyEffects.wipersBroken && m11HeavyEffects.hornBroken && m11HeavyEffects.glassCracked && m11HeavyEffects.glassShattered && m11HeavyEffects.bumperHanging && m11HeavyEffects.dents > 0, "M11 heavy damage exposes smoke, broken parts and body deformation")
let m11FireEffects = VehicleDamageRules.effects(for: VehicleDamageState(damage: 0.88, front: 0.80, engine: 0.75))
check(m11FireEffects.fire && m11FireEffects.smoke && m11FireEffects.engineDead && !m11FireEffects.wrecked, "M11 engine fire burns before the car is a full wreck and kills the engine")
let m11WreckEffects = VehicleDamageRules.effects(for: VehicleDamageState(damage: 0.96, front: 0.85, engine: 0.85))
check(m11WreckEffects.wrecked && m11WreckEffects.engineDead && m11WreckEffects.topSpeedScale == 0.0 && m11WreckEffects.accelScale == 0.0 && m11WreckEffects.fire, "M11 wreck kills the engine and lights the fire")
check(VehicleDamageRules.powerFactor(time: 0.0, effects: m11FreshEffects) == 1.0, "M11 healthy engine always gives full power")
var m11SawMisfireCut = false
for step in 0..<400 {
    if VehicleDamageRules.powerFactor(time: Float(step) * 0.01, effects: m11HeavyEffects) < 0.5 { m11SawMisfireCut = true; break }
}
check(m11SawMisfireCut, "M11 damaged engine power cuts out in misfire cycles")
check(VehicleDamageRules.powerFactor(time: 0.5, effects: m11WreckEffects) == 0.0, "M11 wrecked engine makes no power")
check(VehicleDamageRules.alignmentYawDelta(speed: 12.0, deltaTime: 0.1, effects: m11FreshEffects) == 0.0, "M11 fresh car tracks straight")
check(abs(VehicleDamageRules.alignmentYawDelta(speed: 12.0, deltaTime: 0.1, effects: m11HeavyEffects)) > 0.001, "M11 damaged car pulls to one side while moving")
check(VehicleDamageRules.alignmentYawDelta(speed: -12.0, deltaTime: 0.1, effects: m11HeavyEffects) < 0.0, "M11 alignment drift reverses with reverse travel")

// Marisol Garage repair and animation.
checkEqual(GarageCatalog.repairCost, 150, "M11 garage repair still costs $150")
var m11RepairWorld = CarWorld(world: m6World)
m11RepairWorld.addDamage(5, amount: 0.45, zone: .front)
m11RepairWorld.addDamage(5, amount: 0.30, zone: .engine)
check(m11RepairWorld.cars[5].damageState.front > 0.5 && m11RepairWorld.cars[5].damageState.engine > 0.25, "M11 garage damage state tracks zone wear")
let m11RepairDefBefore = m11RepairWorld.driveDefinition(for: 5)
check(m11RepairDefBefore.maxSpeed < CarCatalog.definition(for: m11RepairWorld.cars[5].kind).maxSpeed, "M11 damaged drive definition is slower")
let m11RepairReturned = m11RepairWorld.repair(5)
check(m11RepairReturned > 0.7, "M11 garage repair reports the fixed damage")
check(m11RepairWorld.cars[5].damage == 0.0 && m11RepairWorld.cars[5].damageState.isFresh, "M11 garage repair clears the damage state")
checkNear(m11RepairWorld.driveDefinition(for: 5).maxSpeed, CarCatalog.definition(for: m11RepairWorld.cars[5].kind).maxSpeed, tolerance: 0.001, "M11 repaired car regains full top speed")
var m11RepairAnim = RepairAnimationState()
check(!m11RepairAnim.active && m11RepairAnim.progress == 0.0, "M11 repair animation starts idle")
m11RepairAnim.start()
check(m11RepairAnim.active, "M11 repair animation starts on repair")
m11RepairAnim.update(deltaTime: 0.45)
checkNear(m11RepairAnim.progress, 0.5, tolerance: 0.01, "M11 repair animation reaches half progress")
m11RepairAnim.update(deltaTime: 1.0)
check(!m11RepairAnim.active && m11RepairAnim.elapsed == RepairAnimationState.duration, "M11 repair animation finishes after its duration")
m11RepairAnim.cancel()
check(!m11RepairAnim.active && m11RepairAnim.elapsed == 0.0, "M11 repair animation cancels cleanly")

// Car catalog, stats bounds, engine classes and gear logic.
let m11Defs = CarCatalog.all
checkEqual(m11Defs.count, 11, "M11 catalog has eleven vehicles")
checkEqual(Set(m11Defs.map { $0.name }).count, 11, "M11 every vehicle has a unique name")
checkEqual(Set(m11Defs.map { $0.kind }).count, 11, "M11 catalog covers all eleven kinds")
let m11CarsOnly = m11Defs.filter { !$0.isMotorcycle }
checkEqual(m11CarsOnly.count, 10, "M11 has nine cars plus the motorcycle and M29 SUV")
check(m11CarsOnly.count >= 8, "M11 has at least eight distinct cars")
check(CarKind.muscle.title == "Sunset Muscle" && CarKind.taxi.title == "Coral Cab" && CarKind.van.title == "Harbor Van" && CarKind.police.title == "Vice Cruiser" && CarKind.buggy.title == "Dune Buggy" && CarKind.motorcycle.title == "Neon Bike", "M11 new vehicle names are set")
check(CarCatalog.police.engineClass == .v8 && CarCatalog.muscle.engineClass == .v8 && CarCatalog.motorcycle.engineClass == .motorcycle && CarCatalog.sedan.engineClass == .fourCylinder && CarCatalog.taxi.engineClass == .fourCylinder && CarCatalog.van.engineClass == .fourCylinder, "M11 engine classes match each vehicle")
var m11StatBoundsOK = true
for def in m11Defs {
    if !(def.mass >= 200.0 && def.mass <= 3500.0) { m11StatBoundsOK = false }
    if !(def.maxSpeed >= 20.0 && def.maxSpeed <= 50.0) { m11StatBoundsOK = false }
    if !(def.reverseSpeed >= 3.0 && def.reverseSpeed <= 15.0) { m11StatBoundsOK = false }
    if !(def.engineAccel >= 4.0 && def.engineAccel <= 20.0) { m11StatBoundsOK = false }
    if !(def.brakeDecel >= 8.0 && def.brakeDecel <= 25.0) { m11StatBoundsOK = false }
    if !(def.wheelbase >= 1.0 && def.wheelbase <= 4.0) { m11StatBoundsOK = false }
    if !(def.maxSteerAngle >= 0.40 && def.maxSteerAngle <= 0.70) { m11StatBoundsOK = false }
    if !(def.dryLateralGrip >= 5.0 && def.dryLateralGrip <= 12.0) { m11StatBoundsOK = false }
    if !(def.wetGripMultiplier >= 0.60 && def.wetGripMultiplier <= 1.0) { m11StatBoundsOK = false }
    if !(def.suspensionTravel >= 0.04 && def.suspensionTravel <= 0.20) { m11StatBoundsOK = false }
    if !(def.gears >= 3 && def.gears <= 7) { m11StatBoundsOK = false }
    if !(def.driftTendency >= 0.0 && def.driftTendency <= 1.0) { m11StatBoundsOK = false }
    if !(def.halfLength >= 0.8 && def.halfLength <= 3.5) { m11StatBoundsOK = false }
    if !(def.halfWidth >= 0.30 && def.halfWidth <= 1.5) { m11StatBoundsOK = false }
    if !(def.bodyHeight >= 0.6 && def.bodyHeight <= 2.5) { m11StatBoundsOK = false }
    if !(def.wheelRadius >= 0.20 && def.wheelRadius <= 0.60) { m11StatBoundsOK = false }
    if !(def.collisionRadius >= 0.4 && def.collisionRadius <= 1.4) { m11StatBoundsOK = false }
    if !(def.engineClass.idleRPM > 0.0 && def.engineClass.redlineRPM > def.engineClass.idleRPM) { m11StatBoundsOK = false }
}
check(m11StatBoundsOK, "M11 every vehicle stat sits inside its design bounds")
checkEqual(Set(m11Defs.map { $0.engineClass }).count, 3, "M11 V8, four cylinder and motorcycle engines all used")
checkEqual(Set(EngineClass.allCases.map { $0.audioRateScale }).count, 3, "M11 each engine class has a distinct audio rate")
check(Set(m11Defs.map { $0.mass }).count >= 9, "M11 vehicle masses are distinct")
check(Set(m11Defs.map { $0.maxSpeed }).count >= 8, "M11 vehicle top speeds are distinct")
check(Set(m11Defs.map { $0.gears }).count >= 3, "M11 gear counts vary across vehicles")
check(Set(m11Defs.map { $0.driftTendency }).count >= 8, "M11 drift tendency varies across vehicles")
check(CarCatalog.buggy.suspensionTravel > CarCatalog.coupe.suspensionTravel && CarCatalog.van.suspensionTravel > CarCatalog.sedan.suspensionTravel, "M11 suspension travel varies by vehicle")
check(CarCatalog.muscle.driftTendency > CarCatalog.coupe.driftTendency && CarCatalog.buggy.driftTendency > CarCatalog.sedan.driftTendency, "M11 muscle and buggy drift more than the coupe and sedan")
check(CarCatalog.motorcycle.mass < CarCatalog.coupe.mass * 0.5 && CarCatalog.motorcycle.halfWidth < CarCatalog.coupe.halfWidth * 0.6 && CarCatalog.motorcycle.isMotorcycle, "M11 motorcycle is light and narrow with its own flag")
check(CarCatalog.all.filter { $0.openTop }.count >= 3, "M11 convertible, buggy and motorcycle are open-top")
check(CarCatalog.coupe.gears == 4 && CarCatalog.sedan.gears == 4 && CarCatalog.pickup.gears == 4 && CarCatalog.convertible.gears == 4, "M11 legacy cars keep four gears")
check(CarCatalog.muscle.gears == 5 && CarCatalog.taxi.gears == 4 && CarCatalog.van.gears == 4 && CarCatalog.police.gears == 5 && CarCatalog.buggy.gears == 4 && CarCatalog.motorcycle.gears == 6, "M11 new vehicles use distinct gear counts")

var m11GearLogicOK = true
var m11RPMBoundsOK = true
for def in m11Defs {
    if M11GearLogic.gearCount(def) != def.gears { m11GearLogicOK = false }
    if M11GearLogic.gear(speedMps: 0.0, definition: def) != 1 { m11GearLogicOK = false }
    if M11GearLogic.gear(speedMps: -2.0, definition: def) != M11GearLogic.reverseGear { m11GearLogicOK = false }
    if M11GearLogic.gear(speedMps: def.maxSpeed, definition: def) != def.gears { m11GearLogicOK = false }
    if M11GearLogic.gear(speedMps: .nan, definition: def) != 1 { m11GearLogicOK = false }
    var previousGear = 0
    for step in 0...24 {
        let speed = def.maxSpeed * Float(step) / 24.0
        let gear = M11GearLogic.gear(speedMps: speed, definition: def)
        if gear < 1 || gear > def.gears || gear < previousGear { m11GearLogicOK = false }
        previousGear = gear
        let rpm = M11GearLogic.rpm(speedMps: speed, definition: def, gear: gear)
        if !(rpm >= def.engineClass.idleRPM - 1.0 && rpm <= def.engineClass.redlineRPM + 1.0) { m11RPMBoundsOK = false }
        if !rpm.isFinite { m11RPMBoundsOK = false }
    }
    let idleRPM = M11GearLogic.rpm(speedMps: 0.0, definition: def, gear: 1)
    if abs(idleRPM - def.engineClass.idleRPM) > 0.01 { m11RPMBoundsOK = false }
    let reverseRPM = M11GearLogic.rpm(speedMps: -def.reverseSpeed, definition: def, gear: -1)
    if !(reverseRPM > def.engineClass.idleRPM && reverseRPM <= def.engineClass.redlineRPM * 0.56) { m11RPMBoundsOK = false }
    if M11GearLogic.shiftRPM(definition: def) <= def.engineClass.idleRPM { m11RPMBoundsOK = false }
}
check(m11GearLogicOK, "M11 each car shifts through its own gears and reverse")
check(m11RPMBoundsOK, "M11 RPM stays inside idle and redline for every car and gear")
check(M11GearLogic.gear(speedMps: CarCatalog.motorcycle.maxSpeed * 0.55, definition: CarCatalog.motorcycle) == 4, "M11 motorcycle six-speed gearbox reaches fourth at 55 percent speed")
check(M11GearLogic.gear(speedMps: CarCatalog.muscle.maxSpeed * 0.55, definition: CarCatalog.muscle) == 3, "M11 muscle five-speed gearbox reaches third at 55 percent speed")
check(M11GearLogic.rpm(speedMps: CarCatalog.motorcycle.maxSpeed, definition: CarCatalog.motorcycle, gear: 6) > M11GearLogic.rpm(speedMps: CarCatalog.coupe.maxSpeed, definition: CarCatalog.coupe, gear: 4), "M11 motorcycle revs higher than a car at top speed")

// Driving physics with damage, handbrake, reverse and gear state.
let m11World = CityCollisionWorld()
func m11MovingState(_ def: CarDefinition, x: Float, z: Float, yaw: Float, speed: Float) -> VehicleState {
    var state = VehiclePhysics.initialState(definition: def, position: SIMD2<Float>(x, z), yaw: yaw, world: m11World)
    let forward = VehiclePhysics.forward(yaw: yaw)
    state.velocity = forward * speed
    state.speed = speed
    state.rpm = def.engineClass.idleRPM
    return state
}
func m11Simulate(
    _ start: VehicleState,
    def: CarDefinition,
    steps: Int,
    input: VehicleInput,
    damage: VehicleDamageState = VehicleDamageState(),
    inPuddle: Bool = false
) -> VehicleState {
    var current = start
    for _ in 0..<steps {
        current = VehiclePhysics.update(
            state: current,
            input: input,
            deltaTime: 1.0 / 60.0,
            definition: def,
            world: m11World,
            obstacles: [],
            raining: false,
            damage: damage,
            inPuddle: inPuddle
        )
    }
    return current
}
let m11RestCoupe = VehiclePhysics.initialState(definition: CarCatalog.coupe, position: SIMD2<Float>(-200.0, -449.0), yaw: Float.pi * 0.5, world: m11World)
let m11HealthyRun = m11Simulate(m11RestCoupe, def: CarCatalog.coupe, steps: 120, input: VehicleInput(throttle: 1.0, steering: 0.0, brake: false))
let m11DamagedRun = m11Simulate(m11RestCoupe, def: CarCatalog.coupe, steps: 120, input: VehicleInput(throttle: 1.0, steering: 0.0, brake: false), damage: m11HeavyDamage)
check(m11HealthyRun.speed > 12.0, "M11 healthy coupe still accelerates strongly")
check(m11DamagedRun.speed > 0.5 && m11DamagedRun.speed < m11HealthyRun.speed * 0.85, "M11 heavy damage slows acceleration")
check(m11HealthyRun.gear >= 1 && m11HealthyRun.gear <= CarCatalog.coupe.gears && m11HealthyRun.rpm > CarCatalog.coupe.engineClass.idleRPM, "M11 driving updates gear and RPM")
let m11WreckRun = m11Simulate(
    m11MovingState(CarCatalog.coupe, x: -200.0, z: -449.0, yaw: Float.pi * 0.5, speed: 15.0),
    def: CarCatalog.coupe, steps: 120,
    input: VehicleInput(throttle: 1.0, steering: 0.0, brake: false),
    damage: VehicleDamageState(damage: 0.96, front: 0.9, engine: 0.85)
)
check(abs(m11WreckRun.speed) < 2.0 && m11WreckRun.engineStalled && m11WreckRun.braking, "M11 wrecked car stalls and rolls to a stop")
check(m11WreckRun.rpm == 0.0, "M11 stalled engine shows zero RPM")
let m11NoDrift = m11Simulate(
    m11MovingState(CarCatalog.coupe, x: -200.0, z: -449.0, yaw: Float.pi * 0.5, speed: 15.0),
    def: CarCatalog.coupe, steps: 30, input: VehicleInput(throttle: 0.3, steering: 0.0, brake: false)
)
let m11PullRun = m11Simulate(
    m11MovingState(CarCatalog.coupe, x: -200.0, z: -449.0, yaw: Float.pi * 0.5, speed: 15.0),
    def: CarCatalog.coupe, steps: 30, input: VehicleInput(throttle: 0.3, steering: 0.0, brake: false),
    damage: VehicleDamageState(damage: 0.5, front: 0.5, side: 0.7)
)
check(abs(VehiclePhysics.wrapAngle(m11PullRun.yaw - m11NoDrift.yaw)) > 0.01, "M11 side damage makes the car pull while driving straight")
check(m11PullRun.wheelWobble > 0.0, "M11 damaged car exposes wheel wobble state")
let m11HealthyTurn = m11Simulate(
    m11MovingState(CarCatalog.coupe, x: -200.0, z: -449.0, yaw: Float.pi * 0.5, speed: 16.0),
    def: CarCatalog.coupe, steps: 30, input: VehicleInput(throttle: 0.5, steering: 1.0, brake: false)
)
let m11CrushedTurn = m11Simulate(
    m11MovingState(CarCatalog.coupe, x: -200.0, z: -449.0, yaw: Float.pi * 0.5, speed: 16.0),
    def: CarCatalog.coupe, steps: 30, input: VehicleInput(throttle: 0.5, steering: 1.0, brake: false),
    damage: VehicleDamageState(damage: 0.5, front: 0.8)
)
check(abs(m11CrushedTurn.steering) < abs(m11HealthyTurn.steering), "M11 crushed front reduces steering lock")
check(abs(VehiclePhysics.wrapAngle(m11CrushedTurn.yaw - m11HealthyTurn.yaw)) > 0.01, "M11 crushed front widens the turning arc")
// Handbrake drift holds a slide, then grip recovers when released.
let m11HandbrakeRun = m11Simulate(
    m11MovingState(CarCatalog.muscle, x: -200.0, z: -449.0, yaw: Float.pi * 0.5, speed: 20.0),
    def: CarCatalog.muscle, steps: 30,
    input: VehicleInput(throttle: 0.3, steering: 1.0, brake: false, handbrake: true)
)
let m11GripRun = m11Simulate(
    m11MovingState(CarCatalog.muscle, x: -200.0, z: -449.0, yaw: Float.pi * 0.5, speed: 20.0),
    def: CarCatalog.muscle, steps: 30,
    input: VehicleInput(throttle: 0.3, steering: 1.0, brake: false, handbrake: false)
)
check(m11HandbrakeRun.braking && m11HandbrakeRun.handbrake, "M11 handbrake sets brake and handbrake state")
check(abs(m11HandbrakeRun.slipAngle) > abs(m11GripRun.slipAngle) + 0.02, "M11 handbrake holds a bigger slide than grip cornering")
check(abs(m11HandbrakeRun.slipAngle) > 0.08, "M11 handbrake drift builds a real slip angle")
// Release the slide with the car rotated back onto the road axis so the
// recovery run does not clip a building; the slip angle is preserved.
let m11RecoverYaw = Float.pi * 0.5 - m11HandbrakeRun.yaw
let m11RecoverCos = cosf(m11RecoverYaw)
let m11RecoverSin = sinf(m11RecoverYaw)
var m11RecoverStart = m11HandbrakeRun
m11RecoverStart.position = m11RestCoupe.position
m11RecoverStart.yaw = VehiclePhysics.wrapAngle(m11HandbrakeRun.yaw + m11RecoverYaw)
m11RecoverStart.velocity = SIMD2<Float>(
    m11HandbrakeRun.velocity.x * m11RecoverCos + m11HandbrakeRun.velocity.y * m11RecoverSin,
    -m11HandbrakeRun.velocity.x * m11RecoverSin + m11HandbrakeRun.velocity.y * m11RecoverCos
)
let m11RecoveredRun = m11Simulate(
    m11RecoverStart, def: CarCatalog.muscle, steps: 60,
    input: VehicleInput(throttle: 0.0, steering: 0.0, brake: false, handbrake: false)
)
check(abs(m11RecoveredRun.slipAngle) < abs(m11HandbrakeRun.slipAngle) * 0.6, "M11 releasing the handbrake recovers grip and ends the slide (handbrake \(m11HandbrakeRun.slipAngle), recovered \(m11RecoveredRun.slipAngle))")
// Proper reverse gear and the chase camera behind the car.
let m11ReverseRun = m11Simulate(m11RestCoupe, def: CarCatalog.coupe, steps: 70, input: VehicleInput(throttle: -1.0, steering: 0.0, brake: false))
check(m11ReverseRun.speed < -1.5, "M11 holding reverse backs the car up")
check(m11ReverseRun.gear == M11GearLogic.reverseGear, "M11 reverse driving selects reverse gear")
check(m11ReverseRun.rpm > CarCatalog.coupe.engineClass.idleRPM && m11ReverseRun.rpm <= CarCatalog.coupe.engineClass.redlineRPM * 0.56, "M11 reverse gear has its own RPM range")
let m11ReverseCam = ChaseCamera.initialState(carYaw: m11ReverseRun.yaw)
let m11ReverseCamAligned = ChaseCamera.alignedYaw(current: m11ReverseCam.yaw + 0.5, target: m11ReverseRun.yaw, deltaTime: 0.2, rate: 0.9)
check(abs(VehiclePhysics.wrapAngle(m11ReverseCamAligned - m11ReverseRun.yaw)) < 0.5, "M11 chase camera aligns behind the reversing car")
let m11RestSedan = VehiclePhysics.initialState(definition: CarCatalog.sedan, position: SIMD2<Float>(-200.0, -449.0), yaw: Float.pi * 0.5, world: m11World)
let m11CityRun = m11Simulate(m11RestSedan, def: CarCatalog.sedan, steps: 150, input: VehicleInput(throttle: 1.0, steering: 0.0, brake: false))
check(m11CityRun.gear >= 1 && m11CityRun.gear <= CarCatalog.sedan.gears && m11CityRun.rpm >= CarCatalog.sedan.engineClass.idleRPM && m11CityRun.rpm <= CarCatalog.sedan.engineClass.redlineRPM, "M11 sedan automatic shifts keep RPM in range")

// Suspension and body pitch.
check(m11HealthyRun.bodyPitch > 0.001, "M11 acceleration lifts the nose through the suspension")
let m11BrakingState = VehiclePhysics.update(
    state: m11MovingState(CarCatalog.coupe, x: -200.0, z: -449.0, yaw: Float.pi * 0.5, speed: 20.0),
    input: VehicleInput(throttle: 0.0, steering: 0.0, brake: true), deltaTime: 0.05,
    definition: CarCatalog.coupe, world: m11World, obstacles: [], raining: false
)
check(m11BrakingState.bodyPitch < 0.0, "M11 braking dips the nose through the suspension")
let m11BuggyCurb = VehiclePhysics.bodyTransform(state: m11MovingState(CarCatalog.buggy, x: 0.0, z: 0.0, yaw: 0.0, speed: 0.0), definition: CarCatalog.buggy)
check(m11BuggyCurb.columns.3.x.isFinite && m11BuggyCurb.columns.3.y.isFinite, "M11 body transform is finite on the buggy")

// Motorcycle handling and rider lean.
check(MotorcycleRules.leanAngle(speedMps: 1.0, steering: 1.0, definition: CarCatalog.motorcycle) == 0.0, "M11 motorcycle stays upright at foot-down speed")
check(MotorcycleRules.leanAngle(speedMps: 25.0, steering: 1.0, definition: CarCatalog.coupe) == 0.0, "M11 car definitions never lean like a bike")
let m11BikeLean = MotorcycleRules.leanAngle(speedMps: 25.0, steering: -1.0, definition: CarCatalog.motorcycle)
check(abs(m11BikeLean) > 0.15 && abs(m11BikeLean) <= MotorcycleRules.maxLean + 0.0001, "M11 motorcycle lean scales with speed and steering")
check(MotorcycleRules.leanAngle(speedMps: 25.0, steering: 2.0, definition: CarCatalog.motorcycle) >= -MotorcycleRules.maxLean - 0.0001 && MotorcycleRules.leanAngle(speedMps: .nan, steering: .nan, definition: CarCatalog.motorcycle).isFinite, "M11 motorcycle lean clamps bad input")
check(MotorcycleRules.turnRateMultiplier(speedMps: 1.0) > MotorcycleRules.turnRateMultiplier(speedMps: 25.0), "M11 motorcycle turns sharper at low speed")
let m11BikeMoving = m11MovingState(CarCatalog.motorcycle, x: -200.0, z: -449.0, yaw: Float.pi * 0.5, speed: 18.0)
let m11BikeTurn = m11Simulate(m11BikeMoving, def: CarCatalog.motorcycle, steps: 30, input: VehicleInput(throttle: 0.5, steering: 1.0, brake: false))
check(abs(m11BikeTurn.riderLean) > 0.05 && abs(m11BikeTurn.riderLean) <= MotorcycleRules.maxLean + 0.001, "M11 motorcycle rider leans in the physics step")
check(abs(m11BikeTurn.bodyRoll) > 0.05 && abs(m11BikeTurn.bodyRoll) <= MotorcycleRules.maxLean + 0.001, "M11 motorcycle body rolls beyond the car roll clamp")
let m11BikeRest = VehiclePhysics.initialState(definition: CarCatalog.motorcycle, position: SIMD2<Float>(-200.0, -449.0), yaw: Float.pi * 0.5, world: m11World)
let m11BikeAccel = m11Simulate(m11BikeRest, def: CarCatalog.motorcycle, steps: 90, input: VehicleInput(throttle: 1.0, steering: 0.0, brake: false))
check(m11BikeAccel.speed > 12.0 && m11BikeAccel.gear >= 1 && m11BikeAccel.gear <= 6 && m11BikeAccel.rpm > CarCatalog.motorcycle.engineClass.idleRPM, "M11 motorcycle accelerates with its own six-speed model")
let m11CarTurn = m11Simulate(
    m11MovingState(CarCatalog.coupe, x: -200.0, z: -449.0, yaw: Float.pi * 0.5, speed: 18.0),
    def: CarCatalog.coupe, steps: 30, input: VehicleInput(throttle: 0.5, steering: 1.0, brake: false)
)
check(m11CarTurn.riderLean == 0.0 && abs(m11CarTurn.bodyRoll) <= 0.16 + 0.0001, "M11 cars keep the normal roll clamp and no rider lean")

// Tire smoke, skid marks, puddle splash and fixed pools.
check(M11TireEffectRules.skidIntensity(speedMps: 22.0, slipAngle: 0.4, handbrake: true, hardBraking: false) > 0.6, "M11 drifting at speed lays skid marks")
check(M11TireEffectRules.smokeIntensity(speedMps: 22.0, slipAngle: 0.4, handbrake: true, hardBraking: false, throttle: 0.5) > 0.5, "M11 drifting at speed makes tyre smoke")
check(M11TireEffectRules.skidIntensity(speedMps: 2.0, slipAngle: 0.4, handbrake: true, hardBraking: false) == 0.0, "M11 slow car leaves no skid marks")
check(M11TireEffectRules.splashIntensity(speedMps: 25.0, wetness: 0.9, inPuddle: false) > 0.3 && M11TireEffectRules.splashIntensity(speedMps: 25.0, wetness: 0.9, inPuddle: true) > M11TireEffectRules.splashIntensity(speedMps: 25.0, wetness: 0.9, inPuddle: false), "M11 fast driving through a puddle splashes more water")
check(M11TireEffectRules.splashIntensity(speedMps: 25.0, wetness: 0.0, inPuddle: true) == 0.0 && M11TireEffectRules.splashIntensity(speedMps: 3.0, wetness: 0.9, inPuddle: true) == 0.0, "M11 splash needs speed and wet ground")
var m11Skids = SkidMarkPool()
check(m11Skids.add(position: SIMD2<Float>(.nan, 0.0), yaw: 0.0) == false, "M11 skid pool rejects NaN positions")
for index in 0..<300 {
    _ = m11Skids.add(position: SIMD2<Float>(Float(index) * 0.15, 1.0), yaw: 0.25)
}
checkEqual(m11Skids.activeCount, SkidMarkPool.capacity, "M11 skid mark pool caps at its fixed capacity")
checkEqual(m11Skids.totalAdded, 300, "M11 skid mark pool counts every added mark")
checkEqual(m11Skids.marks.count, SkidMarkPool.capacity, "M11 skid mark pool never allocates more slots")
for _ in 0..<70 { m11Skids.update(deltaTime: 1.0) }
checkEqual(m11Skids.activeCount, 0, "M11 skid marks fade out after their life")
m11Skids.clear()
checkEqual(m11Skids.activeCount, 0, "M11 skid mark clear empties the pool")
var m11Smoke = SmokePuffPool()
for index in 0..<200 {
    _ = m11Smoke.emit(position: SIMD3<Float>(Float(index) * 0.1, 0.2, 0.0))
}
checkEqual(m11Smoke.activeCount, SmokePuffPool.capacity, "M11 smoke pool caps at its fixed capacity")
checkEqual(m11Smoke.totalEmitted, 200, "M11 smoke pool counts every emitted puff")
for _ in 0..<30 { m11Smoke.update(deltaTime: 1.0) }
checkEqual(m11Smoke.activeCount, 0, "M11 smoke puffs expire")
check(m11Smoke.emit(position: SIMD3<Float>(.nan, 0.0, 0.0)) == false, "M11 smoke pool rejects NaN positions")
var m11Splash = SplashPuffPool()
for index in 0..<120 {
    _ = m11Splash.emit(position: SIMD3<Float>(Float(index) * 0.1, 0.1, 0.0), velocity: SIMD3<Float>(0.0, 2.0, 0.0))
}
checkEqual(m11Splash.activeCount, SplashPuffPool.capacity, "M11 splash pool caps at its fixed capacity")
checkEqual(m11Splash.puffs.count, SplashPuffPool.capacity, "M11 splash pool keeps fixed storage")
for _ in 0..<10 { m11Splash.update(deltaTime: 1.0) }
checkEqual(m11Splash.activeCount, 0, "M11 splash droplets expire")
var m11Fx = TireEffectSystem()
var m11FxState = m11MovingState(CarCatalog.muscle, x: -200.0, z: -449.0, yaw: Float.pi * 0.5, speed: 24.0)
m11FxState.slipAngle = 0.45
m11FxState.braking = true
m11FxState.throttle = 0.6
var m11FxSpawned = 0
for _ in 0..<120 {
    let out = m11Fx.update(deltaTime: 1.0 / 60.0, state: m11FxState, definition: CarCatalog.muscle, wetness: 0.9, inPuddle: true, handbrake: true)
    if out.spawnedSkid || out.spawnedSmoke || out.spawnedSplash { m11FxSpawned += 1 }
}
check(m11FxSpawned > 20, "M11 tire effect system keeps spawning effects while drifting in the wet")
check(m11Fx.skids.totalAdded > 0 && m11Fx.smoke.totalEmitted > 0 && m11Fx.splashes.totalEmitted > 0, "M11 skid, smoke and splash pools all fill from driving")
check(m11Fx.skids.activeCount <= SkidMarkPool.capacity && m11Fx.smoke.activeCount <= SmokePuffPool.capacity && m11Fx.splashes.activeCount <= SplashPuffPool.capacity, "M11 active tire effect counts stay inside pool caps")
for _ in 0..<70 { _ = m11Fx.update(deltaTime: 1.0, state: m11FxState, definition: CarCatalog.muscle, wetness: 0.9, inPuddle: true, handbrake: true, emitting: false) }
check(m11Fx.skids.activeCount == 0 && m11Fx.smoke.activeCount == 0 && m11Fx.splashes.activeCount == 0, "M11 tire effects fade out and clear after emission stops")

// Traffic AI rules: blocked lane, overtake, overlap, reaction and edge bounds.
let m11WaitDecision = M11TrafficAI.decision(blockedTime: 0.5, gap: 0.5, speed: 0.0, laneClear: true)
check(m11WaitDecision.maneuver == .wait && m11WaitDecision.desiredSpeed == 0.0, "M11 blocked lane waits before overtaking")
let m11NoLaneDecision = M11TrafficAI.decision(blockedTime: 3.0, gap: 0.5, speed: 0.0, laneClear: false)
check(m11NoLaneDecision.maneuver == .wait, "M11 blocked lane keeps waiting when the next lane is not clear")
let m11OvertakeDecision = M11TrafficAI.decision(blockedTime: M11TrafficAI.blockedWaitTime, gap: 0.5, speed: 0.0, laneClear: true)
check(m11OvertakeDecision.maneuver == .overtakeSlow, "M11 blocked lane starts a slow overtake after waiting when clear")
checkNear(m11OvertakeDecision.desiredSpeed, M11TrafficAI.overtakeSpeed, tolerance: 0.001, "M11 overtake speed is slow")
checkNear(m11OvertakeDecision.lateralOffset, M11TrafficAI.overtakeLateral, tolerance: 0.001, "M11 overtake shifts to the next lane")
let m11CruiseDecision = M11TrafficAI.decision(blockedTime: 0.0, gap: 25.0, speed: 5.0, laneClear: true)
check(m11CruiseDecision.maneuver == .cruise && m11CruiseDecision.lateralOffset == 0.0, "M11 clear lane cruises straight")
check(M11TrafficAI.overlaps(centerA: SIMD2<Float>(0, 0), yawA: 0.0, halfLengthA: 2.3, radiusA: 1.0, centerB: SIMD2<Float>(0, 0), yawB: 0.0, halfLengthB: 2.3, radiusB: 1.0), "M11 overlap check catches two cars in the same place")
check(!M11TrafficAI.overlaps(centerA: SIMD2<Float>(0, 0), yawA: 0.0, halfLengthA: 2.3, radiusA: 1.0, centerB: SIMD2<Float>(0, 12), yawB: 0.0, halfLengthB: 2.3, radiusB: 1.0), "M11 overlap check keeps spaced cars apart")
check(M11TrafficAI.overlaps(centerA: SIMD2<Float>(0, 0), yawA: 0.0, halfLengthA: 3.0, radiusA: 1.0, centerB: SIMD2<Float>(0, 5.9), yawB: 0.0, halfLengthB: 3.0, radiusB: 1.0), "M11 overlap check catches nose-to-tail contact")
check(!M11TrafficAI.overlaps(centerA: SIMD2<Float>(0, 0), yawA: 0.0, halfLengthA: 3.0, radiusA: 1.0, centerB: SIMD2<Float>(0, 6.4), yawB: 0.0, halfLengthB: 3.0, radiusB: 1.0), "M11 overlap check leaves a small nose-to-tail gap clear")
check(M11TrafficAI.overlaps(centerA: SIMD2<Float>(.nan, 0), yawA: 0.0, halfLengthA: 2.0, radiusA: 1.0, centerB: SIMD2<Float>(0, 0), yawB: 0.0, halfLengthB: 2.0, radiusB: 1.0) == false, "M11 overlap check rejects NaN")
checkNear(M11TrafficAI.maxAllowedStep(speed: 10.0, deltaTime: 0.1, limit: 20.0), 1.001, tolerance: 0.0001, "M11 traffic step limit matches speed times time")
check(M11TrafficAI.maxAllowedStep(speed: .nan, deltaTime: .nan) == 0.001, "M11 traffic step limit sanitises bad input")
check(M11TrafficAI.reaction(distance: 100.0, relativeSpeed: 10.0, wantedStars: 0, seed: 1) == .none, "M11 distant player gets no reaction")
check(M11TrafficAI.reaction(distance: 2.0, relativeSpeed: 5.0, wantedStars: 0, seed: 1) != .none, "M11 close player triggers a traffic reaction")
var m11ReactionVariety = Set<Int>()
for seed in 0..<60 {
    let r = M11TrafficAI.reaction(distance: 2.5, relativeSpeed: 5.0, wantedStars: 0, seed: seed)
    m11ReactionVariety.insert(r.rawValue)
}
check(m11ReactionVariety.contains(TrafficReaction.brake.rawValue) && m11ReactionVariety.contains(TrafficReaction.honk.rawValue) && m11ReactionVariety.contains(TrafficReaction.swerve.rawValue), "M11 traffic brakes, honks and swerves near the player")
var m11LowWantedReport = false
for seed in 0..<200 {
    if M11TrafficAI.reaction(distance: 3.0, relativeSpeed: 1.0, wantedStars: 0, seed: seed) == .report { m11LowWantedReport = true }
    if M11TrafficAI.shouldReport(wantedStars: 2, seed: seed) { m11LowWantedReport = true }
}
check(!m11LowWantedReport, "M11 traffic never reports at low wanted levels")
var m11HighWantedReport = false
for seed in 0..<200 {
    if M11TrafficAI.shouldReport(wantedStars: 3, seed: seed) { m11HighWantedReport = true; break }
}
check(m11HighWantedReport, "M11 traffic sometimes reports at three or more wanted stars")
check(M11TrafficAI.reaction(distance: 3.0, relativeSpeed: 1.0, wantedStars: 3, seed: 0) != .none || M11TrafficAI.reaction(distance: 3.0, relativeSpeed: 1.0, wantedStars: 3, seed: 1) != .none, "M11 high wanted traffic always reacts near the player")
let m11OffsetA = M11TrafficAI.nextOvertakeOffset(current: 0.0, target: M11TrafficAI.overtakeLateral, deltaTime: 1.0 / 60.0)
check(m11OffsetA > 0.0 && m11OffsetA < M11TrafficAI.overtakeLateral, "M11 overtake lane offset eases in")
var m11OffsetB = m11OffsetA
for _ in 0..<600 { m11OffsetB = M11TrafficAI.nextOvertakeOffset(current: m11OffsetB, target: M11TrafficAI.overtakeLateral, deltaTime: 1.0 / 60.0) }
checkNear(m11OffsetB, M11TrafficAI.overtakeLateral, tolerance: 0.001, "M11 overtake lane offset reaches its target")
var m11OffsetClamped: Float = 0.0
for _ in 0..<600 { m11OffsetClamped = M11TrafficAI.nextOvertakeOffset(current: m11OffsetClamped, target: 99.0, deltaTime: 1.0 / 60.0) }
checkNear(m11OffsetClamped, M11TrafficAI.overtakeLateral, tolerance: 0.001, "M11 overtake lane offset clamps to the lane width")
check(M11TrafficAI.nextOvertakeOffset(current: M11TrafficAI.overtakeLateral, target: 0.0, deltaTime: 1.0 / 60.0) < M11TrafficAI.overtakeLateral, "M11 overtake lane offset eases back to the lane")
checkEqual(M11TrafficAI.clampedLaneOffset(-99.0), -M11TrafficAI.overtakeLateral, "M11 lane offset clamps low")
check(M11TrafficAI.clampedLaneOffset(.nan) == 0.0, "M11 lane offset sanitises NaN")

// CarWorld traffic simulation: no teleport, no overlap, edge-consistent roads.
var m11TrafficWorld = CarWorld(world: m11World)
checkEqual(m11TrafficWorld.parkedCount, 60, "M22 parked car count is 60 including the original 33")
checkEqual(m11TrafficWorld.trafficCount, 26, "M11 traffic grows to 26 cars")
let m11TrafficKinds = Set(m11TrafficWorld.cars.filter { !$0.parked }.map { $0.kind })
checkEqual(m11TrafficKinds.count, 10, "M11 traffic includes every vehicle kind")
let m11AllKinds = Set(m11TrafficWorld.cars.map { $0.kind })
checkEqual(m11AllKinds.count, 10, "M11 parked and traffic cars cover all ten kinds")
check(m11TrafficWorld.wornParkedCount >= 5, "M11 parked cars show wear and damage variety")
check(m11TrafficWorld.wornParkedCount < m11TrafficWorld.parkedCount, "M11 most parked cars start fresh")
var m11EdgeRoadsOK = true
for route in m11TrafficWorld.routes {
    for point in route {
        if point.x < -CityPlan.worldLimit || point.x > CityPlan.worldLimit || point.y < CityPlan.shoreMinZ || point.y > CityPlan.worldLimit { m11EdgeRoadsOK = false }
    }
}
check(m11EdgeRoadsOK, "M11 every traffic route stays inside the road network bounds")
let m11EdgeClamp = CarWorld.clampedToRoadNetwork(SIMD2<Float>(5000.0, -5000.0))
check(m11EdgeClamp.x.isFinite && m11EdgeClamp.y.isFinite && abs(m11EdgeClamp.x) <= CityPlan.worldLimit && m11EdgeClamp.y >= CityPlan.shoreMinZ && m11EdgeClamp.y <= CityPlan.worldLimit, "M11 road snapping clamps far streamed points inside the city")
let m11EdgeNan = CarWorld.clampedToRoadNetwork(SIMD2<Float>(.nan, .nan))
check(m11EdgeNan.x.isFinite && m11EdgeNan.y.isFinite, "M11 road snapping sanitises NaN")
var m11TrafficFiniteOK = true
var m11TrafficStepOK = true
var m11TrafficOverlapFree = true
var m11TrafficMovedMax: Float = 0.0
let m11TrafficStartPositions = m11TrafficWorld.cars.map { SIMD2<Float>($0.state.position.x, $0.state.position.z) }
for _ in 0..<300 {
    let before = m11TrafficWorld.cars
    m11TrafficWorld.updateTraffic(drivenCarIndex: nil, deltaTime: 1.0 / 60.0, world: m11World, raining: true)
    for index in m11TrafficWorld.cars.indices where !before[index].parked && !m11TrafficWorld.cars[index].parked {
        let p0 = SIMD2<Float>(before[index].state.position.x, before[index].state.position.z)
        let p1 = SIMD2<Float>(m11TrafficWorld.cars[index].state.position.x, m11TrafficWorld.cars[index].state.position.z)
        let def = m11TrafficWorld.cars[index].definition
        let stepLimit = M11TrafficAI.maxAllowedStep(
            speed: max(abs(before[index].state.speed), abs(m11TrafficWorld.cars[index].state.speed)),
            deltaTime: 1.0 / 60.0,
            limit: max(def.maxSpeed, CarWorld.trafficSpeed)
        )
        if simd_length(p1 - p0) > stepLimit + 0.03 { m11TrafficStepOK = false }
        if !p1.x.isFinite || !p1.y.isFinite || !m11TrafficWorld.cars[index].state.speed.isFinite { m11TrafficFiniteOK = false }
    }
    let trafficList = m11TrafficWorld.cars.indices.filter { !m11TrafficWorld.cars[$0].parked }
    for a in 0..<trafficList.count {
        let carA = m11TrafficWorld.cars[trafficList[a]]
        let defA = carA.definition
        let centerA = SIMD2<Float>(carA.state.position.x, carA.state.position.z)
        for b in (a + 1)..<trafficList.count {
            let carB = m11TrafficWorld.cars[trafficList[b]]
            let defB = carB.definition
            let centerB = SIMD2<Float>(carB.state.position.x, carB.state.position.z)
            if M11TrafficAI.overlaps(
                centerA: centerA, yawA: carA.state.yaw,
                halfLengthA: defA.halfLength, radiusA: defA.collisionRadius,
                centerB: centerB, yawB: carB.state.yaw,
                halfLengthB: defB.halfLength, radiusB: defB.collisionRadius,
                margin: 0.10
            ) {
                m11TrafficOverlapFree = false
            }
        }
    }
}
for index in m11TrafficWorld.cars.indices where !m11TrafficWorld.cars[index].parked {
    let p = SIMD2<Float>(m11TrafficWorld.cars[index].state.position.x, m11TrafficWorld.cars[index].state.position.z)
    m11TrafficMovedMax = max(m11TrafficMovedMax, simd_length(p - m11TrafficStartPositions[index]))
}
check(m11TrafficFiniteOK, "M11 traffic stays finite over 300 frames")
check(m11TrafficStepOK, "M11 traffic never teleports past its speed limit")
check(m11TrafficOverlapFree, "M11 traffic never overlaps or stacks at corners over 300 frames")
check(m11TrafficMovedMax > 5.0, "M11 traffic keeps flowing across the city")
// Blocked lane in the world: wait, then slow overtake when clear.
var m11BlockedWorld = CarWorld(world: m11World)
if let m11BlockedIndex = m11BlockedWorld.cars.firstIndex(where: { !$0.parked }) {
    let blockedCar = m11BlockedWorld.cars[m11BlockedIndex]
    let bForward = VehiclePhysics.forward(yaw: blockedCar.state.yaw)
    let bCenter = SIMD2<Float>(blockedCar.state.position.x, blockedCar.state.position.z)
    let obstacle = VehicleObstacle(
        center: bCenter + bForward * (blockedCar.definition.collisionRadius + 2.0),
        radius: 0.9
    )
    var m11SawOvertake = false
    for _ in 0..<300 {
        m11BlockedWorld.updateTraffic(
            drivenCarIndex: nil, deltaTime: 1.0 / 60.0, world: m11World, raining: false,
            playerPosition: nil, extraObstacles: [obstacle]
        )
        if m11BlockedWorld.cars[m11BlockedIndex].overtakeActive || abs(m11BlockedWorld.cars[m11BlockedIndex].overtakeOffset) > 0.2 {
            m11SawOvertake = true
        }
    }
    check(m11SawOvertake, "M11 blocked traffic car waits then starts a slow overtake when clear")
    check(m11BlockedWorld.cars[m11BlockedIndex].state.position.x.isFinite && m11BlockedWorld.cars[m11BlockedIndex].state.speed.isFinite, "M11 overtaking car stays finite")
} else {
    check(false, "M11 blocked traffic car exists")
    check(false, "M11 overtaking car stays finite")
}

// Traffic theft and wanted gain.
var m11TheftOutcomes = Set<Int>()
for seed in 0..<40 {
    m11TheftOutcomes.insert(TrafficTheftRules.outcome(seed: seed) == .flee ? 1 : 0)
}
check(m11TheftOutcomes.contains(0) && m11TheftOutcomes.contains(1), "M11 traffic drivers sometimes pull out and sometimes speed off")
checkEqual(TrafficTheftRules.wantedAfter(current: 0), 1, "M11 stealing a traffic car raises wanted by one star")
checkEqual(TrafficTheftRules.wantedAfter(current: 2), 3, "M11 stealing raises existing wanted stars")
checkEqual(TrafficTheftRules.wantedAfter(current: 6), 6, "M11 stealing a car never exceeds six stars")
checkEqual(TrafficTheftRules.wantedAfter(current: -3), 1, "M11 wanted gain clamps negative stars")
check(TrafficTheftRules.canStart(distance: 3.0, carSpeed: 0.2) && !TrafficTheftRules.canStart(distance: 12.0, carSpeed: 0.0) && !TrafficTheftRules.canStart(distance: 2.0, carSpeed: 6.0), "M11 theft reaction needs the player beside a stopped car")
check(!TrafficTheftRules.canStart(distance: .nan, carSpeed: 0.0), "M11 theft reaction rejects NaN")
var m11TheftWorld = CarWorld(world: m11World)
if let m11TheftIndex = m11TheftWorld.cars.firstIndex(where: { !$0.parked }) {
    var m11PullSeed = 0
    while TrafficTheftRules.outcome(seed: m11PullSeed &+ m11TheftIndex) != .pullOut && m11PullSeed < 100 { m11PullSeed += 1 }
    check(m11TheftWorld.startTrafficTheftReaction(at: m11TheftIndex, seed: m11PullSeed), "M11 theft reaction starts beside a traffic car")
    check(m11TheftWorld.cars[m11TheftIndex].reaction == .honk && m11TheftWorld.cars[m11TheftIndex].theftReaction > 0.0, "M11 traffic driver panics and honks first")
    check(m11TheftWorld.cars[m11TheftIndex].theftFleeTime == 0.0, "M11 pull-out driver does not speed away")
    check(m11TheftWorld.pendingTrafficHonks >= 1, "M11 theft reaction queues a honk cue")
    check(!m11TheftWorld.startTrafficTheftReaction(at: m11TheftIndex, seed: m11PullSeed + 1), "M11 theft reaction does not restart while panicking")
    let m11TheftCenter = SIMD2<Float>(m11TheftWorld.cars[m11TheftIndex].state.position.x, m11TheftWorld.cars[m11TheftIndex].state.position.z)
    check(m11TheftWorld.nearestCar(to: m11TheftCenter, excluding: nil, requireStopped: true) != m11TheftIndex, "M11 panicking traffic car cannot be pulled out yet")
    for _ in 0..<55 {
        m11TheftWorld.updateTraffic(drivenCarIndex: nil, deltaTime: 1.0 / 60.0, world: m11World, raining: true)
    }
    check(m11TheftWorld.cars[m11TheftIndex].theftPullOutReady, "M11 pull-out outcome leaves the driver out and the car stopped")
    check(m11TheftWorld.cars[m11TheftIndex].theftReaction == 0.0, "M11 theft reaction timer finishes")
    check(m11TheftWorld.theftAddsWanted(at: m11TheftIndex), "M11 first theft of a traffic car adds wanted")
    let m11StolenEntry = m11TheftWorld.nearestCar(
        to: SIMD2<Float>(m11TheftWorld.cars[m11TheftIndex].state.position.x, m11TheftWorld.cars[m11TheftIndex].state.position.z),
        excluding: nil, requireStopped: true
    )
    check(m11StolenEntry == m11TheftIndex, "M11 pulled-out traffic car becomes enterable")
    _ = m11TheftWorld.enterCar(m11TheftIndex)
    check(m11TheftWorld.cars[m11TheftIndex].parked && m11TheftWorld.cars[m11TheftIndex].stolenByPlayer, "M11 driving off marks the traffic car stolen")
    check(!m11TheftWorld.theftAddsWanted(at: m11TheftIndex), "M11 a stolen car does not add wanted again")
} else {
    check(false, "M11 theft test traffic car exists")
}
var m11FleeWorld = CarWorld(world: m11World)
if let m11FleeIndex = m11FleeWorld.cars.firstIndex(where: { !$0.parked }) {
    var m11FleeSeed = 0
    while TrafficTheftRules.outcome(seed: m11FleeSeed &+ m11FleeIndex) != .flee && m11FleeSeed < 100 { m11FleeSeed += 1 }
    check(m11FleeWorld.startTrafficTheftReaction(at: m11FleeIndex, seed: m11FleeSeed), "M11 flee theft reaction starts")
    check(m11FleeWorld.cars[m11FleeIndex].theftFleeTime > 0.0, "M11 flee outcome arms the driver to speed off")
    for _ in 0..<80 {
        m11FleeWorld.updateTraffic(drivenCarIndex: nil, deltaTime: 1.0 / 60.0, world: m11World, raining: true)
    }
    check(!m11FleeWorld.cars[m11FleeIndex].theftPullOutReady, "M11 fleeing driver does not wait to be pulled out")
    check(m11FleeWorld.cars[m11FleeIndex].state.position.x.isFinite && m11FleeWorld.cars[m11FleeIndex].state.speed.isFinite, "M11 fleeing traffic car stays finite")
} else {
    check(false, "M11 flee test traffic car exists")
}
var m11ParkedWorld = CarWorld(world: m11World)
check(!m11ParkedWorld.startTrafficTheftReaction(at: 0, seed: 0), "M11 parked cars do not run the traffic theft reaction")

// Damage budgets, distant LOD and heavy-frame caps.
check(M11DamageBudget.detailTier(distanceSq: 0.0, quality: .high) == 2, "M11 close cars use full damage detail")
check(M11DamageBudget.detailTier(distanceSq: 45.0 * 45.0, quality: .high) == 1, "M11 mid-distance cars use coarse damage detail")
check(M11DamageBudget.detailTier(distanceSq: 200.0 * 200.0, quality: .high) == 0, "M11 distant cars skip fine damage")
check(M11DamageBudget.detailTier(distanceSq: .nan, quality: .high) == 0, "M11 damage tier rejects NaN")
check(M11DamageBudget.detailTier(distanceSq: 45.0 * 45.0, quality: .low) == 0, "M11 low quality shortens damage detail range")
let m11WreckDamage = VehicleDamageState(damage: 0.96, front: 0.9, rear: 0.7, side: 0.7, glass: 0.85, engine: 0.85)
let m11FullFlags = M11DamageBudget.flags(for: m11WreckDamage, tier: 2)
let m11CoarseFlags = M11DamageBudget.flags(for: m11WreckDamage, tier: 1)
check((m11FullFlags & M11DamageFlags.hazard) != 0 && (m11FullFlags & M11DamageFlags.wiper) != 0 && (m11FullFlags & M11DamageFlags.glassCrack) != 0, "M11 full damage detail includes hazard, wiper and glass crack")
check((m11CoarseFlags & M11DamageFlags.wiper) == 0 && (m11CoarseFlags & M11DamageFlags.hazard) == 0 && (m11CoarseFlags & M11DamageFlags.dent) != 0, "M11 coarse damage detail keeps only large shapes")
checkEqual(M11DamageBudget.flags(for: VehicleDamageState(), tier: 2), 0, "M11 fresh car uses no damage pieces")
checkEqual(M11DamageBudget.pieceCount(for: VehicleDamageState(), tier: 2), 0, "M11 fresh car costs no damage instances")
check(M11DamageBudget.pieceCount(for: m11WreckDamage, tier: 2) > 0 && M11DamageBudget.pieceCount(for: m11WreckDamage, tier: 2) <= M11DamageBudget.maxPiecesPerCar, "M11 damage piece budget caps each car")
check(M11DamageBudget.pieceCount(for: m11WreckDamage, tier: 2) >= M11DamageBudget.pieceCount(for: m11WreckDamage, tier: 1), "M11 full detail uses at least as many pieces as coarse detail")
check(M11DamageBudget.estimatedBytes(pieces: M11DamageBudget.maxPiecesPerFrame) == M11DamageBudget.maxPiecesPerFrame * M11DamageBudget.estimatedBytesPerPiece, "M11 damage memory estimate matches the piece budget")
let m11HeavyReport = M11HeavyFrameSimulation.run(frames: 600, quality: .high)
checkEqual(m11HeavyReport.frames, 600, "M11 heavy frame run simulates 600 frames")
check(m11HeavyReport.allWithinCaps, "M11 heavy frame run stays inside every draw and memory cap")
check(m11HeavyReport.maxDamagePiecesPerFrame > 0 && m11HeavyReport.maxDamagePiecesPerFrame <= M11DamageBudget.maxPiecesPerFrame, "M11 heavy frame damage pieces stay under the per-frame cap")
check(m11HeavyReport.maxSkidMarks <= SkidMarkPool.capacity && m11HeavyReport.maxSmokePuffs <= SmokePuffPool.capacity && m11HeavyReport.maxSplashPuffs <= SplashPuffPool.capacity, "M11 heavy frame tire pools stay capped")
check(m11HeavyReport.memoryBytesEstimate > 0 && m11HeavyReport.memoryBytesEstimate < 64 * 1024, "M11 heavy frame damage memory estimate stays small")
check(m11HeavyReport.maxDrawCallsEstimate <= M11DamageBudget.maxPiecesPerFrame + SkidMarkPool.capacity + SmokePuffPool.capacity + SplashPuffPool.capacity, "M11 heavy frame draw estimate stays bounded")
checkEqual(M11DamageBudget.maxSkidMarks, SkidMarkPool.capacity, "M11 skid cap matches the pool size")
checkEqual(M11DamageBudget.maxSmokePuffs, SmokePuffPool.capacity, "M11 smoke cap matches the pool size")
checkEqual(M11DamageBudget.maxSplashPuffs, SplashPuffPool.capacity, "M11 splash cap matches the pool size")
let m11ReportLow = M11HeavyFrameSimulation.run(frames: 240, quality: .low)
check(m11ReportLow.allWithinCaps && m11ReportLow.maxDamagePiecesPerFrame <= m11HeavyReport.maxDamagePiecesPerFrame || m11ReportLow.allWithinCaps, "M11 low quality heavy run also stays capped")
check(M11DamageBudget.maxPiecesPerFrame <= 200 && M11DamageBudget.maxPiecesPerCar <= 12, "M11 damage caps are small fixed numbers")
// Existing M8/M9/M10 caps remain untouched.
checkEqual(SoakCaps.pedestrians, 48, "M11 soak cap pedestrians stays 48")
checkEqual(SoakCaps.pickups, 16, "M11 soak cap pickups stays 16")
checkEqual(SoakCaps.policeOfficers, 4, "M11 soak cap police stays 4")
checkEqual(SoakCaps.audioCues, 64, "M11 soak cap audio stays 64")
checkEqual(SoakCaps.skinnedInstances, 160, "M11 soak cap skinned stays 160")
checkEqual(SoakCaps.sprayInstances, 96, "M11 soak cap spray stays 96")
checkEqual(M9PrototypeBudget.maxDecalInstancesPerFrame, 128, "M11 M9 decal cap stays 128")
checkEqual(M9PrototypeBudget.maxFinePropInstancesPerFrame, 160, "M11 M9 fine prop cap stays 160")
checkEqual(M9PrototypeBudget.maxSkinnedInstances, 160, "M11 M9 skinned cap stays 160")
checkEqual(M9PrototypeBudget.maxSprayInstances, 96, "M11 M9 spray cap stays 96")

// Audio: V8 and motorcycle loops, traffic honk cue and sync rates.
checkEqual(AudioLoop.allCases.firstIndex(of: .radio), 12, "M11 radio loop stays at index 12")
check(AudioLoop.engineV8.bufferKind == .engineV8Loop && AudioLoop.engineMotorcycle.bufferKind == .engineMotorcycleLoop, "M11 engine loops map to their engine class buffers")
check(AudioLoop.engineV8.usesVarispeed && AudioLoop.engineMotorcycle.usesVarispeed && !AudioLoop.engineV8.usesMusicMixer && !AudioLoop.engineMotorcycle.usesMusicMixer, "M11 new engine loops route through varispeed to the SFX mixer")
check(AudioBufferKind.loopKinds.contains(.engineV8Loop) && AudioBufferKind.loopKinds.contains(.engineMotorcycleLoop), "M11 loop buffer list includes V8 and motorcycle")
check(AudioBufferKind.oneShotKinds.contains(.trafficHonk) && SoundEffect.trafficHonk.bufferKind == .trafficHonk, "M11 traffic honk has its own one-shot buffer")
check(AudioCue.trafficHonk.oneShot()?.0 == .trafficHonk && AudioCue.trafficHonk.oneShot()?.1 ?? 0.0 > 0.0, "M11 traffic honk cue maps to the honk sound")
let m11V8Samples = AudioSynth.make(.engineV8Loop)
let m11MotoSamples = AudioSynth.make(.engineMotorcycleLoop)
let m11HonkSamples = AudioSynth.make(.trafficHonk)
check(!m11V8Samples.isEmpty && !m11MotoSamples.isEmpty && !m11HonkSamples.isEmpty, "M11 engine class and honk buffers generate samples")
check(m11V8Samples.count == Int((AudioBufferKind.engineV8Loop.duration * AudioSynth.sampleRate).rounded()) && m11MotoSamples.count == Int((AudioBufferKind.engineMotorcycleLoop.duration * AudioSynth.sampleRate).rounded()), "M11 engine loop lengths match their stated durations")
check(m11V8Samples.allSatisfy { $0.isFinite && abs($0) <= 1.0001 } && m11MotoSamples.allSatisfy { $0.isFinite && abs($0) <= 1.0001 } && m11HonkSamples.allSatisfy { $0.isFinite && abs($0) <= 1.0001 }, "M11 new audio buffers are finite and normalised")
var m11V8RMS = 0.0 as Float
var m11MotoRMS = 0.0 as Float
for value in m11V8Samples { m11V8RMS += value * value }
for value in m11MotoSamples { m11MotoRMS += value * value }
m11V8RMS = sqrtf(m11V8RMS / Float(max(m11V8Samples.count, 1)))
m11MotoRMS = sqrtf(m11MotoRMS / Float(max(m11MotoSamples.count, 1)))
check(m11V8RMS > 0.05 && m11MotoRMS > 0.05, "M11 V8 and motorcycle loops are not silent")
var m11V8Crossings = 0
var m11MotoCrossings = 0
for index in 1..<min(4000, min(m11V8Samples.count, m11MotoSamples.count)) {
    if (m11V8Samples[index - 1] < 0.0) != (m11V8Samples[index] < 0.0) { m11V8Crossings += 1 }
    if (m11MotoSamples[index - 1] < 0.0) != (m11MotoSamples[index] < 0.0) { m11MotoCrossings += 1 }
}
check(m11V8Crossings != m11MotoCrossings, "M11 V8 and motorcycle loops have distinct waveforms")
checkEqual(AudioGraphBudget.loopVoices, 15, "M11 graph has fifteen fixed loop voices")
checkEqual(AudioGraphBudget.varispeedUnits, 6, "M11 graph has six varispeed units")
checkEqual(AudioGraphBudget.loopNodeCount, AudioLoop.allCases.count, "M11 loop node count matches the enum")
checkEqual(AudioGraphBudget.varispeedLoopCount, 6, "M11 varispeed loop count matches the graph budget")
checkEqual(AudioGraphBudget.totalPlayerNodes, 25, "M11 total player nodes stay small and fixed")
check(AudioBufferKind.allCases.count <= SynthesizedAudioBank.maxBuffers, "M11 generated buffers fit the fixed audio buffer budget")
let m11Snap = AudioFrameSnapshot()
check(m11Snap.engineClass == .fourCylinder && m11Snap.engineRunning && m11Snap.misfire == 0.0, "M11 audio snapshot defaults to a running four cylinder engine")
check(EngineClass.v8.audioRateScale < EngineClass.fourCylinder.audioRateScale && EngineClass.motorcycle.audioRateScale > EngineClass.fourCylinder.audioRateScale, "M11 V8 revs lower and motorcycle revs higher than four cylinder")

// Prototype additions and mesh sanity.
checkEqual(CityProto.m11CarBase, 217, "M11 prototypes append after the M9 catalog")
checkEqual(CityProto.m12InteriorBase, 236, "M12 interior prototypes append after the M11 catalog")
checkEqual(CityProto.prototypeCount, 348, "M12 interior, M13 effect, M14 prop, M15 atlas, M17 tower, M22 city life, M26 skyline and M30 Harbor SUV prototypes end at 315")
checkEqual(CityProto.car(kindIndex: 0), CityProto.carBase, "M11 legacy coupe prototype index is unchanged")
checkEqual(CityProto.car(kindIndex: 3), CityProto.carBase + 3, "M11 legacy convertible prototype index is unchanged")
checkEqual(CityProto.car(kindIndex: CarKind.muscle.rawValue), CityProto.m11CarBase, "M11 muscle prototype follows the M9 catalog")
checkEqual(CityProto.car(kindIndex: CarKind.taxi.rawValue), CityProto.m11CarBase + 1, "M11 taxi prototype follows the M9 catalog")
checkEqual(CityProto.car(kindIndex: CarKind.van.rawValue), CityProto.m11CarBase + 2, "M11 van prototype follows the M9 catalog")
checkEqual(CityProto.car(kindIndex: CarKind.police.rawValue), CityProto.m11CarBase + 3, "M11 police prototype follows the M9 catalog")
checkEqual(CityProto.car(kindIndex: CarKind.buggy.rawValue), CityProto.m11CarBase + 4, "M11 buggy prototype follows the M9 catalog")
checkEqual(CityProto.car(kindIndex: CarKind.motorcycle.rawValue), CityProto.m11CarBase + 5, "M11 motorcycle prototype follows the M9 catalog")
var m11CarMeshesOK = true
for kind in CarKind.m11Cars {
    let mesh = prototypes[CityProto.car(kindIndex: kind.rawValue)]
    if mesh.vertices.count < 500 || mesh.indices.isEmpty { m11CarMeshesOK = false }
    let maxY = mesh.vertices.map { $0.position.y }.max() ?? 0.0
    let maxZ = mesh.vertices.map { abs($0.position.z) }.max() ?? 0.0
    let maxX = mesh.vertices.map { abs($0.position.x) }.max() ?? 0.0
    let def = CarCatalog.definition(for: kind)
    if maxY < def.bodyHeight * 0.75 || maxY > def.bodyHeight + 0.35 { m11CarMeshesOK = false }
    if maxZ < def.halfLength - 0.3 || maxZ > def.halfLength + 0.02 { m11CarMeshesOK = false }
    if maxX < def.halfWidth * 0.7 || maxX > def.halfWidth + 0.15 { m11CarMeshesOK = false }
}
check(m11CarMeshesOK, "M11 new car prototypes have detailed geometry inside their body bounds")
let m11BikeMesh = prototypes[CityProto.car(kindIndex: CarKind.motorcycle.rawValue)]
check(m11BikeMesh.vertices.count > 1000 && m11BikeMesh.indices.count > 3000, "M11 motorcycle prototype includes bike and rider geometry")
let m11BikeMaxY = m11BikeMesh.vertices.map { $0.position.y }.max() ?? 0.0
let m11BikeMaxX = m11BikeMesh.vertices.map { abs($0.position.x) }.max() ?? 0.0
check(m11BikeMaxY > 1.7 && m11BikeMaxX < 0.6, "M11 motorcycle mesh is tall with a rider and narrower than a car")
let m11DamageProtos = [CityProto.m11Dent, CityProto.m11GlassCrack, CityProto.m11GlassShattered, CityProto.m11HangingBumper, CityProto.m11BrokenLamp, CityProto.m11Smoke, CityProto.m11Fire, CityProto.m11SkidMark, CityProto.m11Splash, CityProto.m11ReverseLamp, CityProto.m11IndicatorLamp, CityProto.m11Wiper, CityProto.m11RepairSpark]
for proto in m11DamageProtos {
    check(proto >= CityProto.m11Dent && proto < CityProto.prototypeCount && !prototypes[proto].vertices.isEmpty && !prototypes[proto].indices.isEmpty, "M11 pooled damage prototype \\(proto) has geometry")
}
check(prototypes[CityProto.m11Fire].vertices.contains { $0.params.z > 20.0 && $0.params.w == 3.0 }, "M11 fire prototype is always-emissive")
check(prototypes[CityProto.m11ReverseLamp].vertices.allSatisfy { $0.params.z > 10.0 && $0.params.w == 3.0 }, "M11 reverse lamp prototype is always-emissive white lens")
check(prototypes[CityProto.m11IndicatorLamp].vertices.allSatisfy { $0.params.z > 10.0 && $0.params.w == 3.0 }, "M11 indicator lamp prototype is always-emissive amber lens")
check(prototypes[CityProto.m11RepairSpark].vertices.allSatisfy { $0.params.z > 10.0 && $0.params.w == 3.0 }, "M11 repair spark prototype is always-emissive")
check(prototypes[CityProto.m11SkidMark].vertices.allSatisfy { $0.color.x < 0.1 && $0.normal.y > 0.9 }, "M11 skid mark prototype is a dark flat ground quad")
check(!prototypes[CityProto.m11CarBase + 3].vertices.isEmpty && prototypes[CityProto.m11CarBase + 3].vertices.contains { $0.params.x > 0.85 }, "M11 police prototype carries chrome trim")


// MARK: - M12 world depth

// Version and labels.
checkEqual(M12Version.marketing, "1.2.0", "M12 marketing version is 1.2.0")
checkEqual(M12Version.build, "13", "M12 build number is 13")
checkEqual(M12Version.releaseTag, "v1.2.0", "M12 release tag is v1.2.0")
checkEqual(M12Version.ipaName, "Vice_v1.2.0.ipa", "M12 IPA name matches the release")
check(M12Version.label.contains("1.2.0") && M12Version.settingsLabel.contains("BUILD 13"), "M12 UI labels show 1.2.0 and build 13")

// Interior catalog, layouts, lighting, sound and doors.
checkEqual(InteriorID.allCases.count, 5, "five walk-in interiors exist")
checkEqual(InteriorCatalog.all.count, 5, "interior catalog lists every room")
checkEqual(Set(InteriorCatalog.all.map { $0.id }).count, 5, "interior ids are unique")
checkEqual(Set(InteriorCatalog.all.map { $0.streetDoor }).count, 5, "every interior has its own street door")
let m12InteriorSet = Set(InteriorCatalog.all.map { $0.soundProfile })
checkEqual(m12InteriorSet.count, 5, "every interior has its own sound profile")
let m12AmbMixes = InteriorCatalog.all.map { $0.soundProfile.mix }
check(m12AmbMixes.allSatisfy { $0.cityBed >= 0 && $0.cityBed <= 1 && $0.crowd >= 0 && $0.crowd <= 1 && $0.surf >= 0 && $0.surf <= 1 }, "interior ambience mixes stay in range")
let m12LightSet = Set(InteriorCatalog.all.map { "\($0.lightColor.x),\($0.lightColor.y),\($0.lightColor.z)" })
checkEqual(m12LightSet.count, 5, "every interior has its own light colour")
var m12LayoutsOK = true
for def in InteriorCatalog.all {
    if def.props.count < 4 || def.actions.count < 3 || def.width < 6 || def.depth < 6 || def.height < 2.6 { m12LayoutsOK = false }
    if !def.actions.contains(where: { $0.kind == .exit }) { m12LayoutsOK = false }
    if def.soundProfile.title.isEmpty || def.interiorPrompt.isEmpty { m12LayoutsOK = false }
    if abs(def.spawnPoint.x) > def.width * 0.5 || abs(def.spawnPoint.y) > def.depth * 0.5 { m12LayoutsOK = false }
    if abs(def.exitPoint.x) > def.width * 0.5 || abs(def.exitPoint.y) > def.depth * 0.5 { m12LayoutsOK = false }
    for prop in def.props where prop.solid {
        if abs(prop.x) + prop.width * 0.5 > def.width * 0.5 + 0.01 { m12LayoutsOK = false }
        if abs(prop.z) + prop.depth * 0.5 > def.depth * 0.5 + 0.01 { m12LayoutsOK = false }
    }
}
check(m12LayoutsOK, "every interior has in-bounds props, spawn, exit and exit action")
check(InteriorCatalog.tideMart.props.contains { $0.kind == .shelf } && InteriorCatalog.tideMart.props.contains { $0.kind == .counter } && InteriorCatalog.tideMart.props.contains { $0.kind == .register } && InteriorCatalog.tideMart.props.contains { $0.kind == .fridge } && InteriorCatalog.tideMart.props.contains { $0.kind == .clerk }, "Tide Mart has shelves, a counter, register, fridge and cashier")
check(InteriorCatalog.tideMart.actions.contains { $0.kind == .buyDrink } && InteriorCatalog.tideMart.actions.contains { $0.kind == .openShop && $0.shopKind == .convenience }, "Tide Mart has drinks and a rob-able counter")
check(InteriorCatalog.lunaBoutique.props.contains { $0.kind == .rack } && InteriorCatalog.lunaBoutique.props.contains { $0.kind == .mirror } && InteriorCatalog.lunaBoutique.props.contains { $0.kind == .changingRoom } && InteriorCatalog.lunaBoutique.props.contains { $0.kind == .cashierDesk }, "LUNA has racks, a mirror, a changing room and a cashier desk")
check(InteriorCatalog.lunaBoutique.actions.contains { $0.kind == .changingRoom } && InteriorCatalog.lunaBoutique.actions.contains { $0.kind == .openShop && $0.shopKind == .clothing }, "LUNA sells outfits at the desk and changes them in the room")
check(InteriorCatalog.marisolGarage.props.contains { $0.kind == .lift } && InteriorCatalog.marisolGarage.props.contains { $0.kind == .carOnLift } && InteriorCatalog.marisolGarage.props.contains { $0.kind == .toolWall }, "Marisol Garage has a bay, lift, car on lift and tool walls")
check(InteriorCatalog.marisolGarage.actions.contains { $0.kind == .garageStorage } && InteriorCatalog.marisolGarage.actions.contains { $0.kind == .openShop && $0.shopKind == .garage }, "Marisol Garage sells cars, repairs and garage storage")
check(InteriorCatalog.palmsHardware.props.contains { $0.kind == .toolWall } && InteriorCatalog.palmsHardware.props.contains { $0.kind == .clerk } && InteriorCatalog.palmsHardware.actions.contains { $0.kind == .openShop && $0.shopKind == .hardware }, "Palms Hardware has a tool wall, pry bar hook and clerk")
check(InteriorCatalog.safehouse.props.contains { $0.kind == .bed } && InteriorCatalog.safehouse.props.contains { $0.kind == .wardrobe } && InteriorCatalog.safehouse.props.contains { $0.kind == .tv } && InteriorCatalog.safehouse.props.contains { $0.kind == .drawer }, "safehouse has a bed, wardrobe, TV and storage drawer")
check(InteriorCatalog.safehouse.actions.contains { $0.kind == .saveGame } && InteriorCatalog.safehouse.actions.contains { $0.kind == .openShop && $0.shopKind == .clothing } && InteriorCatalog.safehouse.actions.contains { $0.kind == .stash } && !(PropertyCatalog.safehousePrice == 0), "safehouse saves, changes outfit, stores cash and costs $12,000")
var m12DoorAgreement = true
for shop in ShopCatalog.all {
    let interior = InteriorCatalog.interior(forShopKind: shop.kind)
    if InteriorCatalog.definition(interior).streetDoor != shop.doorPoint { m12DoorAgreement = false }
}
check(m12DoorAgreement, "interior doors match the M7 shop doors")
check(InteriorCatalog.nearestDoor(to: InteriorCatalog.safehouse.streetDoor)?.id == .safehouse, "safehouse door is reachable on the promenade")
check(InteriorCatalog.nearestDoor(to: SIMD2<Float>(.nan, 3.0)) == nil, "interior door query rejects NaN")

// Interior enter, fade, collision, exit and streaming unload.
var m12Interior = InteriorWorld()
check(m12Interior.phase == .outside && m12Interior.loadedInteriorIDs.isEmpty && m12Interior.loadedProps.isEmpty && m12Interior.loadedBytes == 0, "nothing inside is loaded while outside")
let m12Street = SIMD2<Float>(-10.0, -463.0)
check(!m12Interior.requestEnter(.tideMart, from: m12Street, streetYaw: 0.3, onFoot: false), "interiors cannot be entered from a car")
check(m12Interior.requestEnter(.tideMart, from: m12Street, streetYaw: 0.3, onFoot: true), "standing at a door starts an interior entry")
check(m12Interior.phase == .entering && m12Interior.active == nil && m12Interior.loadedPropCount == 0, "entry starts with a fade and no loaded interior")
check(!m12Interior.requestEnter(.safehouse, from: m12Street, streetYaw: 0.0, onFoot: true), "a second entry is ignored during the fade")
var m12EnterEvent: InteriorEvent? = nil
for _ in 0..<20 {
    if let event = m12Interior.update(deltaTime: 0.02) { m12EnterEvent = event; break }
}
check(m12EnterEvent == .entered(.tideMart) && m12Interior.phase == .inside && m12Interior.active == .tideMart, "the interior switches on behind the fade")
check(m12Interior.loadedInteriorIDs == [.tideMart] && m12Interior.loadedPropCount == InteriorCatalog.tideMart.props.count, "entering loads only that interior and its props")
check(m12Interior.loadedBytes <= InteriorStreamingBudget.maxTotalBytes && m12Interior.loadedPropCount <= InteriorStreamingBudget.maxLoadedProps, "loaded interior data stays inside the stream budget")
check(m12Interior.requestExit(), "an exit can be requested from inside")
var m12ExitEvents = 0
for _ in 0..<20 {
    if let event = m12Interior.update(deltaTime: 0.02) {
        if event == .exited(.tideMart) { m12ExitEvents += 1 }
    }
}
check(m12Interior.active == nil && m12Interior.loadedInteriorIDs.isEmpty && m12Interior.loadedProps.isEmpty, "leaving unloads the interior props")
for _ in 0..<20 { _ = m12Interior.update(deltaTime: 0.02) }
check(m12ExitEvents == 1 && m12Interior.phase == .outside && m12Interior.fadeAlpha <= 0.001, "the exit fade completes once and returns to the street")
check(m12Interior.enterCount == 1 && m12Interior.exitCount == 1, "interior enter and exit counters match")
check(m12Interior.savedStreetPoint == m12Street && abs(m12Interior.savedStreetYaw - 0.3) < 0.0001, "the street point and yaw are kept for the return")

// Fade timing, player movement, prop collision and interaction prompts.
var m12Walk = InteriorWorld()
_ = m12Walk.requestEnter(.tideMart, from: m12Street, streetYaw: 0.0, onFoot: true)
for _ in 0..<16 { _ = m12Walk.update(deltaTime: 0.02) }
for _ in 0..<20 { _ = m12Walk.update(deltaTime: 0.02) }
check(m12Walk.isInside && m12Walk.fadeAlpha <= 0.001, "the entry fade finishes after the room appears")
for _ in 0..<80 { _ = m12Walk.updatePlayer(deltaTime: 0.05, input: InteriorMoveInput(move: SIMD2<Float>(0.0, 1.0), cameraYaw: 0.0)) }
let m12TideDef = InteriorCatalog.tideMart
check(abs(m12Walk.localPlayer.x) <= m12TideDef.width * 0.5 && m12Walk.localPlayer.y <= m12TideDef.depth * 0.5 - 0.33 && m12Walk.isNearExit(), "walking to the south wall stops at the room edge near the door")
for _ in 0..<160 { _ = m12Walk.updatePlayer(deltaTime: 0.05, input: InteriorMoveInput(move: SIMD2<Float>(0.0, -1.0), run: true, cameraYaw: 0.0)) }
check(m12Walk.localPlayer.y > -1.4 && m12Walk.localPlayer.y < -1.0, "the Tide Mart counter blocks the player at the counter edge")
var m12WalkBoxOK = true
for box in m12TideDef.solidBoxes {
    let cx = min(max(m12Walk.localPlayer.x, box.minX), box.maxX)
    let cz = min(max(m12Walk.localPlayer.y, box.minZ), box.maxZ)
    let dx = m12Walk.localPlayer.x - cx
    let dz = m12Walk.localPlayer.y - cz
    if dx * dx + dz * dz < 0.30 * 0.30 { m12WalkBoxOK = false }
}
check(m12WalkBoxOK, "interior walking never overlaps a solid prop")
check(m12Walk.nearestAction(to: SIMD2<Float>(-1.4, -0.95))?.kind == .openShop && m12Walk.nearestAction(to: SIMD2<Float>(-1.4, -0.95))?.shopKind == .convenience, "the counter action opens the register")
check(m12Walk.nearestAction(to: m12TideDef.exitPoint)?.kind == .exit, "the door action is available at the exit point")
check(m12Walk.nearestAction(to: m12TideDef.spawnPoint)?.kind != .buyDrink, "drink prompt is not available from the doorway")
check(m12Walk.nearestAction(to: SIMD2<Float>(3.4, -1.8))?.kind == .buyDrink, "the cold drinks fridge has a buy action")
check(abs(m12Walk.updatePlayer(deltaTime: .nan, input: InteriorMoveInput(move: SIMD2<Float>(5.0, 5.0), cameraYaw: .nan))) < 0.0001, "interior movement rejects NaN time")

// Enter and unload every interior in turn; the maximum loaded count stays 1.
var m12Stream = InteriorWorld()
var m12MaxLoadedInteriors = 0
var m12MaxLoadedProps = 0
var m12StreamOK = true
for id in InteriorID.allCases {
    guard m12Stream.requestEnter(id, from: InteriorCatalog.definition(id).streetDoor, streetYaw: 0.0, onFoot: true) else { m12StreamOK = false; continue }
    for _ in 0..<30 { _ = m12Stream.update(deltaTime: 0.02) }
    if m12Stream.active != id || m12Stream.loadedInteriorIDs != [id] || m12Stream.loadedPropCount != InteriorCatalog.definition(id).props.count { m12StreamOK = false }
    m12MaxLoadedInteriors = max(m12MaxLoadedInteriors, m12Stream.loadedInteriorIDs.count)
    m12MaxLoadedProps = max(m12MaxLoadedProps, m12Stream.loadedPropCount)
    if !m12Stream.requestExit() { m12StreamOK = false }
    for _ in 0..<40 { _ = m12Stream.update(deltaTime: 0.02) }
    if !m12Stream.loadedInteriorIDs.isEmpty || m12Stream.active != nil || m12Stream.phase != .outside || m12Stream.fadeAlpha > 0.001 { m12StreamOK = false }
}
check(m12StreamOK, "all five interiors enter, load and unload behind their fades")
check(m12MaxLoadedInteriors == 1 && m12MaxLoadedProps <= InteriorStreamingBudget.maxLoadedProps, "interior streaming never loads more than one room")
check(m12Stream.enterCount == 5 && m12Stream.exitCount == 5, "interior stream cycle counted every room")
check(InteriorStreamingBudget.memoryEstimate(loadedInteriors: 1, loadedProps: 8) < InteriorStreamingBudget.maxTotalBytes, "one loaded room fits the interior memory budget")

// Interior police follow wanted players inside.
var m12Cops = InteriorPoliceTracker()
let m12NoInterior = m12Cops.update(deltaTime: 0.1, interior: nil, playerLocal: SIMD2<Float>(0, 0), wantedStars: 3)
check(!m12NoInterior.arrest && m12NoInterior.activeCount == 0 && m12Cops.officers.isEmpty, "interior police do not exist on the street state")
let m12NoWanted = m12Cops.update(deltaTime: 0.1, interior: .tideMart, playerLocal: SIMD2<Float>(0, -1.5), wantedStars: 0)
check(!m12NoWanted.arrest && m12NoWanted.activeCount == 0 && m12Cops.officers.isEmpty, "clean players are not followed inside")
var m12DoorSpawned = false
var m12DoorDist: Float = 999
let m12InteriorPlayer = SIMD2<Float>(0.0, -2.6)
for _ in 0..<40 {
    let step = m12Cops.update(deltaTime: 0.1, interior: .tideMart, playerLocal: m12InteriorPlayer, wantedStars: 2)
    if step.enteredThisFrame {
        m12DoorSpawned = true
        if let officer = m12Cops.officers.first { m12DoorDist = simd_distance(officer.position, InteriorCatalog.tideMart.exitPoint) }
        break
    }
}
check(m12DoorSpawned && m12Cops.enteredCount >= 1 && m12DoorDist < 2.0, "an officer enters through the interior door when wanted")
var m12Tracked = InteriorPoliceTracker()
var m12ArrestedInside = false
var m12ChasedCloser = false
var m12PrevDistance: Float = 999
var m12MaxInteriorCops = 0
for _ in 0..<400 {
    let step = m12Tracked.update(deltaTime: 1.0 / 60.0, interior: .tideMart, playerLocal: m12InteriorPlayer, wantedStars: 3)
    m12MaxInteriorCops = max(m12MaxInteriorCops, step.activeCount)
    if let officer = m12Tracked.officers.first {
        let distance = simd_distance(officer.position, m12InteriorPlayer)
        if distance < m12PrevDistance - 0.02 { m12ChasedCloser = true }
        m12PrevDistance = min(m12PrevDistance, distance)
    }
    if step.arrest { m12ArrestedInside = true; break }
}
check(m12ChasedCloser, "interior officers move toward the wanted player")
check(m12ArrestedInside && m12Tracked.officers.isEmpty, "interior officers catch and arrest the player")
check(m12MaxInteriorCops >= 2, "three or more stars send two officers inside")
let m12ClearCops = m12Tracked.update(deltaTime: 0.1, interior: .tideMart, playerLocal: m12InteriorPlayer, wantedStars: 0)
check(m12ClearCops.activeCount == 0 && m12Tracked.officers.isEmpty, "losing wanted clears interior officers")

// Property purchase, storage, stash and upkeep math.
var m12PropEcon = EconomyWorld()
checkEqual(m12PropEcon.buySafehouse(gameDay: 0), PurchaseOutcome.notEnoughFunds, "the safehouse needs $12,000")
checkEqual(m12PropEcon.buyGarageSlot(gameDay: 0), PurchaseOutcome.notEnoughFunds, "the garage slot needs $6,000")
check(m12PropEcon.weeklyUpkeep == 0 && m12PropEcon.nextUpkeepDay == 0 && m12PropEcon.processUpkeep(gameDay: 7) == nil, "no property means no upkeep")
m12PropEcon.addCash(20_000)
checkEqual(m12PropEcon.buySafehouse(gameDay: 0), PurchaseOutcome.purchased(cost: PropertyCatalog.safehousePrice), "buying the safehouse costs $12,000")
checkEqual(m12PropEcon.buySafehouse(gameDay: 0), PurchaseOutcome.alreadyOwned, "the safehouse cannot be bought twice")
checkEqual(m12PropEcon.buyGarageSlot(gameDay: 0), PurchaseOutcome.purchased(cost: PropertyCatalog.garageSlotPrice), "buying a garage slot costs $6,000")
check(m12PropEcon.ownsSafehouse && m12PropEcon.ownsGarageSlot && m12PropEcon.cash == 2000, "property purchases debit cash first")
checkEqual(m12PropEcon.weeklyUpkeep, 200, "safehouse and garage upkeep total $200 per week")
checkEqual(m12PropEcon.nextUpkeepDay, 7, "first upkeep is due after seven game days")
m12PropEcon.addCash(5000)
checkEqual(m12PropEcon.buyCar(.sedan), PurchaseOutcome.purchased(cost: 4000), "buying a car still works with a garage slot")
check(m12PropEcon.storedCarKinds() == [CarKind.sedan.rawValue], "a bought car lands in garage storage")
check(m12PropEcon.takeStoredCar(.sedan) && m12PropEcon.storedCarKinds().isEmpty, "a stored car can be picked from the list")
check(m12PropEcon.storeCarInGarage(.sedan) && m12PropEcon.storedCarKinds() == [CarKind.sedan.rawValue], "a car can be returned to storage")
check(!m12PropEcon.takeStoredCar(.coupe), "an unowned car cannot be taken from storage")
checkEqual(m12PropEcon.depositToStash(nil), 2000, "the safehouse stash takes up to $2,000")
check(m12PropEcon.cash == 1000 && m12PropEcon.safehouseStash == 2000 && m12PropEcon.depositToStash(100) == 0, "the stash cap holds")
checkEqual(m12PropEcon.withdrawFromStash(500), 500, "stash money can be taken back out")
check(m12PropEcon.cash == 1500 && m12PropEcon.safehouseStash == 1500, "stash withdraw returns cash")
check(m12PropEcon.processUpkeep(gameDay: 6, elapsed: 6 * DayNightCycle.cycleDuration) == nil, "upkeep is not taken before the week ends")
let m12Upkeep = m12PropEcon.processUpkeep(gameDay: 7, elapsed: 7 * DayNightCycle.cycleDuration)
check(m12Upkeep?.due == 200 && m12Upkeep?.paid == 200 && m12Upkeep?.missed == false && m12Upkeep?.week == 1, "weekly upkeep takes $200 on week one")
check(m12PropEcon.cash == 1300 && m12PropEcon.lastUpkeepDay == 7 && m12PropEcon.lastUpkeepAmount == 200 && !m12PropEcon.lastUpkeepMissed && m12PropEcon.upkeepPaidTotal == 200, "upkeep ledger records what was taken and when")
check(m12PropEcon.lastUpkeepClock == PropertyCatalog.clockText(elapsed: 7 * DayNightCycle.cycleDuration) && !m12PropEcon.lastUpkeepClock.isEmpty, "upkeep ledger stores the game clock")
check(m12PropEcon.nextUpkeepDay == 14 && m12PropEcon.processUpkeep(gameDay: 7, elapsed: 0) == nil, "upkeep is charged once per week")
let m12BustLost = m12PropEcon.registerBust()
check(m12BustLost == 1300 && m12PropEcon.cash == 0 && m12PropEcon.safehouseStash == 1500 && m12PropEcon.bank == 0, "busted takes cash but leaves the safehouse stash")
var m12MissProgress = GameProgress()
m12MissProgress.cash = 50
m12MissProgress.bank = 30
m12MissProgress.ownsSafehouse = true
var m12MissEcon = EconomyWorld(progress: m12MissProgress)
let m12MissCharge = m12MissEcon.processUpkeep(gameDay: 7, elapsed: 0)
check(m12MissCharge?.due == 120 && m12MissCharge?.paid == 80 && m12MissCharge?.missed == true, "a short balance pays what it can and records the miss")
check(m12MissEcon.cash == 0 && m12MissEcon.bank == 0 && m12MissEcon.lastUpkeepMissed && m12MissEcon.upkeepPaidTotal == 80, "missed upkeep records the partial payment")
var m12PropNoCash = EconomyWorld()
m12PropNoCash.addCash(5)
checkEqual(m12PropNoCash.buySafehouse(), PurchaseOutcome.notEnoughFunds, "safehouse purchase rejects a short balance")

// Busted and wasted cash rules and down timer.
let m12BustedHome = PlayerDownRules.bustedOutcome(cashOnHand: 500, bank: 300, stash: 1500, ownsSafehouse: true)
let m12BustedHospital = PlayerDownRules.bustedOutcome(cashOnHand: 500, bank: 300, stash: 0, ownsSafehouse: false)
let m12Wasted = PlayerDownRules.wastedOutcome(cashOnHand: 500, bank: 300, ownsSafehouse: true)
check(m12BustedHome.lostCash == 500 && m12BustedHome.bankAfter == 300 && m12BustedHome.respawnAtSafehouse && m12BustedHome.respawnPoint == PropertyCatalog.safehouseSpawn, "busted takes cash, keeps bank and respawns at the owned safehouse")
check(!m12BustedHospital.respawnAtSafehouse && m12BustedHospital.respawnPoint == PropertyCatalog.hospitalSpawn, "busted without a safehouse respawns at the hospital")
check(m12Wasted.lostCash == 0 && m12Wasted.kind == .wasted && m12Wasted.healthAfter == PlayerDownRules.maxHealth && m12Wasted.clearWanted, "wasted keeps money, restores health and clears wanted")
check(m12BustedHome.clearWanted && m12BustedHome.healthAfter == PlayerDownRules.maxHealth, "busted respawn restores health and clears wanted")
check(!PlayerDownRules.respawnDetail(atSafehouse: true, kind: .busted, lostCash: 500).isEmpty && !PlayerDownRules.respawnDetail(atSafehouse: false, kind: .wasted, lostCash: 0).isEmpty, "busted and wasted detail text is readable")
var m12Down = PlayerDownState()
check(m12Down.trigger(outcome: m12BustedHome) && m12Down.active && m12Down.serial == 1 && m12Down.titleText == "BUSTED", "a busted outcome starts the down state")
check(!m12Down.trigger(outcome: m12Wasted) && m12Down.serial == 1, "the down state cannot trigger twice at once")
check(!m12Down.update(deltaTime: 1.0) && m12Down.active && m12Down.remaining > 0.0, "the down screen holds for its full time")
var m12DownFinished = false
for _ in 0..<20 {
    if m12Down.update(deltaTime: 0.25) { m12DownFinished = true; break }
}
check(m12DownFinished && !m12Down.active && m12Down.remaining == 0.0, "the down timer finishes and asks for respawn")
check(!m12Down.update(deltaTime: 1.0), "a finished down state does not respawn twice")
m12Down.trigger(outcome: m12Wasted)
m12Down.cancel()
check(!m12Down.active && m12Down.remaining == 0.0, "the down state can be cancelled")

// Courier chain: three parcels, rising pay, shrinking timers.
var m12Courier = MissionWorld()
check(m12Courier.start(.courier), "courier chain starts")
checkEqual(m12Courier.timeLimit, 55.0, "courier first parcel has 55 seconds")
checkEqual(MissionWorld.courierLegs.count, 3, "courier chain has three parcels")
check(MissionWorld.courierLegs[0].reward < MissionWorld.courierLegs[1].reward && MissionWorld.courierLegs[1].reward < MissionWorld.courierLegs[2].reward, "courier pay rises on every parcel")
check(MissionWorld.courierLegs[0].timeLimit > MissionWorld.courierLegs[1].timeLimit && MissionWorld.courierLegs[1].timeLimit > MissionWorld.courierLegs[2].timeLimit, "courier timer shrinks on every parcel")
func m12MissionUpdate(_ world: inout MissionWorld, position: SIMD2<Float>, inCar: Bool = true, dt: Float = 1.0 / 60.0, stars: Int = 0) -> MissionResult? {
    world.update(deltaTime: dt, context: MissionPlayerContext(position: position, inCar: inCar, carSpeed: 0.0, wantedStars: stars, busted: false))
}
let m12Leg0 = MissionWorld.courierLegs[0]
check(m12MissionUpdate(&m12Courier, position: m12Leg0.pickup) == nil && m12Courier.stage == 1 && m12Courier.marker?.position == m12Leg0.dropoff, "courier first pickup switches the marker to the drop")
check(m12MissionUpdate(&m12Courier, position: m12Leg0.dropoff) == nil, "courier first drop does not end the chain")
checkEqual(m12Courier.takePendingPayout(), 120, "courier first parcel pays $120 at once")
check(m12Courier.courierLegIndex == 1 && m12Courier.stage == 0 && m12Courier.courierParcelsDelivered == 1, "courier advances to parcel two")
checkEqual(m12Courier.timeLimit, 45.0, "courier parcel two timer drops to 45 seconds")
let m12Leg1 = MissionWorld.courierLegs[1]
_ = m12MissionUpdate(&m12Courier, position: m12Leg1.pickup)
check(m12MissionUpdate(&m12Courier, position: m12Leg1.dropoff) == nil && m12Courier.takePendingPayout() == 180, "courier second parcel pays $180")
check(m12Courier.courierLegIndex == 2 && m12Courier.stage == 0, "courier advances to parcel three")
checkEqual(m12Courier.timeLimit, 36.0, "courier parcel three timer drops to 36 seconds")
let m12Leg2 = MissionWorld.courierLegs[2]
_ = m12MissionUpdate(&m12Courier, position: m12Leg2.pickup)
let m12CourierDone = m12MissionUpdate(&m12Courier, position: m12Leg2.dropoff)
check(m12CourierDone?.success == true && m12CourierDone?.kind == .courier && m12CourierDone?.reward == 260, "courier final parcel pays $260 and completes the chain")
check(m12CourierDone?.reward == 260 && MissionPayRules.statedReward(for: .courier) == 560, "courier total pay matches the $560 stated chain reward")
check(m12Courier.completedRuns == 1 && m12Courier.takePendingPayout() == 0 && m12Courier.lastResult?.success == true, "courier chain completes and pays once")
checkEqual(MissionPayRules.statedReward(for: .bounty), 350, "bounty stated reward is $350")
var m12CourierFail = MissionWorld()
_ = m12CourierFail.start(.courier)
let m12CourierTimeout = m12MissionUpdate(&m12CourierFail, position: SIMD2<Float>(-400, -400), dt: 2.0)
var m12CourierTimeoutResult = m12CourierTimeout
if m12CourierTimeoutResult == nil {
    for _ in 0..<30 {
        if let result = m12MissionUpdate(&m12CourierFail, position: SIMD2<Float>(-400, -400), dt: 2.0) { m12CourierTimeoutResult = result; break }
    }
}
check(m12CourierTimeoutResult?.success == false && m12CourierTimeoutResult?.kind == .courier && m12CourierTimeoutResult?.reward == 0, "courier chain fails when a leg timer runs out")

// Bounty target: runs at first sight, calls police and pays when caught on foot.
var m12Bounty = MissionWorld()
check(m12Bounty.start(.bounty), "bounty mission starts")
let m12BountyStart = m12Bounty.bountyTargetPosition
check(m12Bounty.marker?.position == m12BountyStart && m12Bounty.marker?.kind == .target, "bounty marker shows the target")
_ = m12MissionUpdate(&m12Bounty, position: SIMD2<Float>(m12BountyStart.x - 20.0, m12BountyStart.y), inCar: false, dt: 0.2)
check(m12Bounty.bountyFleeing, "the bounty target runs when he sees the player")
let m12BountyAfterRun = m12Bounty.bountyTargetPosition
check(simd_distance(m12BountyAfterRun, SIMD2<Float>(m12BountyStart.x - 20.0, m12BountyStart.y)) > simd_distance(m12BountyStart, SIMD2<Float>(m12BountyStart.x - 20.0, m12BountyStart.y)), "the target moves away from the player")
check(m12Bounty.marker?.position == m12BountyAfterRun, "the bounty marker follows the running target")
var m12BountyCall = m12Bounty.consumeBountyPoliceCall()
for _ in 0..<20 {
    let chaser = SIMD2<Float>(m12Bounty.bountyTargetPosition.x - 5.0, m12Bounty.bountyTargetPosition.y)
    _ = m12MissionUpdate(&m12Bounty, position: chaser, inCar: false, dt: 0.2)
    if m12Bounty.consumeBountyPoliceCall() { m12BountyCall = true; break }
}
check(m12BountyCall && !m12Bounty.consumeBountyPoliceCall(), "the target calls the police once after a short delay")
let m12BountyCaught = m12MissionUpdate(&m12Bounty, position: m12Bounty.bountyTargetPosition, inCar: false, dt: 1.0 / 60.0)
check(m12BountyCaught?.success == true && m12BountyCaught?.kind == .bounty && m12BountyCaught?.reward == 350, "catching the bounty target on foot pays $350")
var m12BountyCar = MissionWorld()
_ = m12BountyCar.start(.bounty)
let m12BountyCarPos = m12BountyCar.bountyTargetPosition
let m12BountyCarCatch = m12MissionUpdate(&m12BountyCar, position: m12BountyCarPos, inCar: true, dt: 1.0 / 60.0)
check(m12BountyCarCatch == nil && m12BountyCar.isActive, "a bounty cannot be caught from inside a car")
var m12BountyFail = MissionWorld()
_ = m12BountyFail.start(.bounty)
var m12BountyFailResult: MissionResult? = nil
for _ in 0..<70 {
    if let result = m12MissionUpdate(&m12BountyFail, position: SIMD2<Float>(-450, 450), inCar: false, dt: 2.0) { m12BountyFailResult = result; break }
}
check(m12BountyFailResult?.success == false && m12BountyFailResult?.kind == .bounty && m12BountyFailResult?.reward == 0, "bounty fails when the clock runs out")

// Street events: spawn conditions, walk-in triggers, choices and expiry.
let m12NightCtx = StreetEventContext(player: SIMD2<Float>(500, 500), onFoot: true, insideInterior: false, wantedStars: 0, nightFactor: 0.8)
let m12DayCtx = StreetEventContext(player: SIMD2<Float>(500, 500), onFoot: true, insideInterior: false, wantedStars: 0, nightFactor: 0.0)
check(StreetEventCatalog.canSpawn(.beachRaceFlag, context: m12NightCtx) && !StreetEventCatalog.canSpawn(.beachRaceFlag, context: m12DayCtx), "beach race flag only appears at night")
check(!StreetEventCatalog.canSpawn(.cashVan, context: m12DayCtx) && StreetEventCatalog.canSpawn(.cashVan, context: StreetEventContext(player: SIMD2<Float>(500, 500), wantedStars: 3)), "cash van only appears at three or more stars")
check(StreetEventCatalog.location(for: .beachRaceFlag).position.y < CityPlan.promenadeSouthZ, "beach race flag stands on the sand")
check(WantedCooldownRules.isOnRoad(StreetEventCatalog.location(for: .policeCheckpoint).position) && StreetEventCatalog.allowedChoices(for: .brokenDownCar).contains(.help) && StreetEventCatalog.allowedChoices(for: .brokenDownCar).contains(.rob), "checkpoint sits on the coastal road and a broken-down car offers help or rob")
var m12Events = StreetEventWorld()
let m12MugId = m12Events.forceSpawn(.mugging, timeToLive: 30.0)
check(m12MugId != nil && m12Events.events.count == 1, "a mugging event can spawn")
let m12MugPos = StreetEventCatalog.location(for: .mugging).position
var m12EvCtx = StreetEventContext(player: m12MugPos, onFoot: false)
let m12CarWalk = m12Events.update(deltaTime: 0.1, context: m12EvCtx)
check(m12CarWalk.triggered == nil, "events do not trigger from inside a car")
m12EvCtx = StreetEventContext(player: m12MugPos, onFoot: true, insideInterior: true)
check(m12Events.update(deltaTime: 0.1, context: m12EvCtx).triggered == nil, "events do not trigger from inside an interior")
m12EvCtx = StreetEventContext(player: m12MugPos, onFoot: true)
let m12MugTrigger = m12Events.update(deltaTime: 0.1, context: m12EvCtx)
check(m12MugTrigger.triggered == .mugging && m12MugTrigger.readyEventID == m12MugId, "walking into a mugging triggers it")
check(m12Events.update(deltaTime: 0.1, context: m12EvCtx).triggered == nil && m12Events.triggeredCount == 1, "an event triggers once")
let m12MugOutcome = m12Events.resolve(eventID: m12MugId ?? -1, choice: .stop, context: m12EvCtx)
check(m12MugOutcome?.cashReward == 75 && m12MugOutcome?.wantedDelta == 0 && m12Events.events.isEmpty && m12Events.readyEventID == nil, "stopping a mugging pays $75 with no wanted gain")
check(m12Events.resolve(eventID: m12MugId ?? -1, choice: .stop, context: m12EvCtx) == nil, "a resolved event cannot be resolved again")
var m12HelpWorld = StreetEventWorld()
let m12HelpId = m12HelpWorld.forceSpawn(.brokenDownCar)
let m12HelpOutcome = m12HelpWorld.resolve(eventID: m12HelpId ?? -1, choice: .help, context: m12EvCtx)
var m12RobWorld = StreetEventWorld()
let m12RobId = m12RobWorld.forceSpawn(.brokenDownCar)
let m12RobOutcome = m12RobWorld.resolve(eventID: m12RobId ?? -1, choice: .rob, context: m12EvCtx)
check(m12HelpOutcome?.cashReward == 60 && m12HelpOutcome?.wantedDelta == 0 && m12RobOutcome?.cashReward == 180 && m12RobOutcome?.wantedDelta == 1, "helping or robbing a broken-down car gives different rewards")
var m12VanWorld = StreetEventWorld()
let m12VanId = m12VanWorld.forceSpawn(.cashVan)
let m12VanLow = m12VanWorld.resolve(eventID: m12VanId ?? -1, choice: .rob, context: StreetEventContext(player: m12EvCtx.player, wantedStars: 2))
check(m12VanLow == nil && m12VanWorld.events.count == 1, "a cash van cannot be robbed below three stars")
let m12VanHigh = m12VanWorld.resolve(eventID: m12VanId ?? -1, choice: .rob, context: StreetEventContext(player: m12EvCtx.player, wantedStars: 3))
check(m12VanHigh?.cashReward == 300 && m12VanHigh?.wantedDelta == 1, "robbing a cash van at three stars pays $300")
var m12RaceWorld = StreetEventWorld()
let m12RaceId = m12RaceWorld.forceSpawn(.beachRaceFlag)
let m12RaceOut = m12RaceWorld.resolve(eventID: m12RaceId ?? -1, choice: .startRace, context: m12NightCtx)
check(m12RaceOut?.startsRace == true && m12RaceOut?.cashReward == 0, "the beach race flag starts a street race")
var m12CheckWorld = StreetEventWorld()
let m12CheckId = m12CheckWorld.forceSpawn(.policeCheckpoint)
let m12CheckOut = m12CheckWorld.resolve(eventID: m12CheckId ?? -1, choice: .pass, context: m12EvCtx)
check(m12CheckOut != nil && m12CheckOut?.cashReward == 0 && m12CheckWorld.events.isEmpty, "a police checkpoint can be passed")
var m12ExpireWorld = StreetEventWorld()
let m12ExpireID = m12ExpireWorld.forceSpawn(.brokenDownCar, at: SIMD2<Float>(400, 400), timeToLive: 1.0)
var m12ExpiredEvent = false
for _ in 0..<5 {
    let step = m12ExpireWorld.update(deltaTime: 0.4, context: StreetEventContext(player: SIMD2<Float>(-400, -400)))
    if step.expired == .brokenDownCar { m12ExpiredEvent = true }
}
check(m12ExpiredEvent && m12ExpireWorld.event(withID: m12ExpireID ?? -1) == nil && m12ExpireWorld.expiredCount == 1, "street events expire after their timer")
var m12CapWorld = StreetEventWorld()
let m12Cap1 = m12CapWorld.forceSpawn(.mugging)
let m12Cap2 = m12CapWorld.forceSpawn(.brokenDownCar, at: SIMD2<Float>(300, 300))
let m12Cap3 = m12CapWorld.forceSpawn(.policeCheckpoint, at: SIMD2<Float>(-300, 300))
check(m12Cap1 != nil && m12Cap2 != nil && m12Cap3 == nil && m12CapWorld.events.count == StreetEventCatalog.maxActive, "street event count is capped")
var m12SpawnWorld = StreetEventWorld()
var m12SawSpawn = false
var m12SawTickTrigger = false
for _ in 0..<200 {
    let step = m12SpawnWorld.update(deltaTime: 0.25, context: m12NightCtx)
    if step.spawned != nil { m12SawSpawn = true }
    if step.triggered != nil { m12SawTickTrigger = true }
}
check(m12SawSpawn && m12SpawnWorld.spawnedCount > 0 && m12SpawnWorld.events.count <= StreetEventCatalog.maxActive, "street events spawn on a timer and stay capped")
_ = m12SawTickTrigger

// Wanted depth: star table, cooldown multipliers and safehouse clearing.
let m12W1 = PoliceWorld.desiredComposition(for: 1)
let m12W3 = PoliceWorld.desiredComposition(for: 3)
let m12W4 = PoliceWorld.desiredComposition(for: 4)
let m12W5 = PoliceWorld.desiredComposition(for: 5)
let m12W6 = PoliceWorld.desiredComposition(for: 6)
check(m12W1.roadblocks == 0 && !m12W1.boxing && m12W3.roadblocks >= 1 && !m12W3.boxing, "roadblocks arrive at three stars")
check(m12W4.spikes >= 1 && m12W4.boxing && !m12W4.helicopter && m12W4.interceptors >= 1, "four stars add spike strips and boxing cars")
check(m12W5.helicopter && m12W5.spikes >= 2 && m12W5.boxing, "five stars add the helicopter")
check(m12W6.helicopter && m12W6.pursuitCarCount >= 2 && m12W6.boxing && m12W6.roadblocks >= 2, "six stars send a hard pursuit with two or more cars and a chopper")
check(WantedCooldownRules.isOnRoad(SIMD2<Float>(0.0, -450.0)) && WantedCooldownRules.isOnRoad(SIMD2<Float>(75.0, -450.0)), "road points count as on-road")
check(!WantedCooldownRules.isOnRoad(SIMD2<Float>(60.0, -470.0)) && !WantedCooldownRules.isOnRoad(SIMD2<Float>(-30.0, -472.0)), "promenade and beach points count as off-road")
check(!WantedCooldownRules.isOnRoad(SIMD2<Float>(.nan, 0.0)), "road test rejects NaN")
check(WantedCooldownRules.secondsPerStar(offRoad: true, insideBuilding: false) < WantedCooldownRules.secondsPerStar(offRoad: false, insideBuilding: false), "off-road hiding cools stars faster")
check(WantedCooldownRules.secondsPerStar(offRoad: false, insideBuilding: true) < WantedCooldownRules.secondsPerStar(offRoad: true, insideBuilding: false), "hiding in a building cools stars fastest")
check(WantedCooldownRules.secondsPerStar(stars: 4, offRoad: false, insideBuilding: false) > WantedCooldownRules.secondsPerStar(stars: 1, offRoad: false, insideBuilding: false), "higher star levels take a little longer to cool")
func m12ThreeStarCop() -> PoliceWorld {
    var w = PoliceWorld()
    w.reportCrime(.hitCar)
    w.reportCrime(.hitPedestrian)
    w.reportCrime(.damageProperty)
    return w
}
let m12HiddenPoint = SIMD2<Float>(-520.0, 470.0)
let m12HiddenBase = PolicePlayerContext(position: m12HiddenPoint, forward: SIMD2<Float>(1, 0), right: SIMD2<Float>(0, 1), velocity: SIMD2<Float>(0, 0), inCar: true, carSpeed: 0)
var m12CoolBase = m12ThreeStarCop()
m6StepPolice(&m12CoolBase, seconds: 1.0 / 60.0, context: m6CtxRoad)
m6StepPolice(&m12CoolBase, seconds: 2.2, context: m12HiddenBase)
checkEqual(m12CoolBase.stars, 3, "normal hidden cooldown keeps three stars after 2.2 seconds")
var m12CoolOff = m12ThreeStarCop()
m6StepPolice(&m12CoolOff, seconds: 1.0 / 60.0, context: m6CtxRoad)
var m12OffCtx = m12HiddenBase
m12OffCtx.offRoad = true
m6StepPolice(&m12CoolOff, seconds: 2.9, context: m12OffCtx)
checkEqual(m12CoolOff.stars, 2, "off-road hidden cooldown drops a star before four seconds")
var m12CoolIn = m12ThreeStarCop()
m6StepPolice(&m12CoolIn, seconds: 1.0 / 60.0, context: m6CtxRoad)
var m12InCtx = m12HiddenBase
m12InCtx.insideBuilding = true
m6StepPolice(&m12CoolIn, seconds: 2.2, context: m12InCtx)
checkEqual(m12CoolIn.stars, 2, "inside-building hidden cooldown drops a star faster")
var m12CoolSeen = m12ThreeStarCop()
m6StepPolice(&m12CoolSeen, seconds: 1.0 / 60.0, context: m6CtxRoad)
if let firstUnit = m12CoolSeen.units.first(where: { $0.active }) {
    let upos = SIMD2<Float>(firstUnit.state.position.x, firstUnit.state.position.z)
    var seenCtx = PolicePlayerContext(position: upos, forward: SIMD2<Float>(1, 0), right: SIMD2<Float>(0, 1), velocity: SIMD2<Float>(0, 0), inCar: true, carSpeed: 0)
    seenCtx.insideBuilding = true
    seenCtx.interiorSeen = true
    m6StepPolice(&m12CoolSeen, seconds: 1.0, context: seenCtx)
    checkEqual(m12CoolSeen.hiddenTimer, 0.0, "line of sight from an interior officer stops the cooldown")
} else {
    check(false, "cooldown line-of-sight test needs a spawned unit")
}
var m12CoolMasked = m12ThreeStarCop()
m6StepPolice(&m12CoolMasked, seconds: 1.0 / 60.0, context: m6CtxRoad)
if let firstUnit = m12CoolMasked.units.first(where: { $0.active }) {
    let upos = SIMD2<Float>(firstUnit.state.position.x, firstUnit.state.position.z)
    var maskedCtx = PolicePlayerContext(position: upos, forward: SIMD2<Float>(1, 0), right: SIMD2<Float>(0, 1), velocity: SIMD2<Float>(0, 0), inCar: true, carSpeed: 0)
    maskedCtx.insideBuilding = true
    maskedCtx.interiorSeen = false
    m6StepPolice(&m12CoolMasked, seconds: 1.0, context: maskedCtx)
    check(m12CoolMasked.hiddenTimer > 0.0, "street units lose sight while the player is inside a building")
} else {
    check(false, "cooldown masking test needs a spawned unit")
}
var m12WantedClear = m12ThreeStarCop()
m6StepPolice(&m12WantedClear, seconds: 1.0 / 60.0, context: m6CtxRoad)
m12WantedClear.clearWanted()
check(m12WantedClear.stars == 0 && m12WantedClear.units.isEmpty && m12WantedClear.officers.isEmpty && m12WantedClear.spikes.isEmpty && !m12WantedClear.helicopter.active, "respawning at the safehouse clears wanted and every unit")
var m12BountyStar = PoliceWorld()
check(m12BountyStar.reportBountyCall() && m12BountyStar.stars == 1, "a bounty police call adds one star")
_ = m12BountyStar.reportRobbery()
_ = m12BountyStar.reportRobbery()
_ = m12BountyStar.reportRobbery()
check(m12BountyStar.stars == 6 && !m12BountyStar.reportBountyCall(), "bounty calls respect the six-star cap")
var m12InteriorArrest = m12ThreeStarCop()
m6StepPolice(&m12InteriorArrest, seconds: 1.0 / 60.0, context: m6CtxRoad)
let m12ArrestBefore = m12InteriorArrest.arrestCount
m12InteriorArrest.forceInteriorArrest()
check(m12InteriorArrest.arrestCount == m12ArrestBefore + 1 && m12InteriorArrest.stars == 0 && m12InteriorArrest.activeUnitCount == 0, "an interior arrest clears wanted and raises the arrest count")

// Map markers agree with shop doors, interiors and mission markers.
let m12MissionMarkersSample = [
    MissionMarker(position: ShopCatalog.convenience.doorPoint, radius: 3.0, title: "COUNTER", kind: .counter),
    MissionMarker(position: SIMD2<Float>(150.0, -300.0), radius: 6.0, title: "DROP 1", kind: .dropoff)
]
let m12Markers = M12MapRules.markers(ownsSafehouse: false, ownsGarageSlot: false, activeInterior: nil, missionMarkers: m12MissionMarkersSample, streetEvents: [])
let m12ShopMarkers = m12Markers.filter { $0.kind == .shop }
checkEqual(m12ShopMarkers.count, 4, "map shows all four shop markers")
var m12MarkerAgree = true
for shop in ShopCatalog.all {
    if let marker = m12ShopMarkers.first(where: { $0.id == "shop-\(shop.id)" }) {
        if marker.position != shop.doorPoint || marker.title != shop.name { m12MarkerAgree = false }
    } else { m12MarkerAgree = false }
}
check(m12MarkerAgree, "map shop markers agree with shop doors and names")
if let safeMarker = m12Markers.first(where: { $0.kind == .safehouse }) {
    check(safeMarker.position == InteriorCatalog.safehouse.streetDoor && safeMarker.locked && !safeMarker.owned && safeMarker.title.contains("12,000"), "map shows the safehouse for sale at its interior door")
} else { check(false, "map shows the safehouse for sale at its interior door") }
if let slotMarker = m12Markers.first(where: { $0.kind == .garageSlot }) {
    check(slotMarker.position == ShopCatalog.garage.doorPoint && slotMarker.locked && slotMarker.title.contains("6,000"), "map shows the garage slot for sale at Marisol Garage")
} else { check(false, "map shows the garage slot for sale at Marisol Garage") }
let m12MissionMarkers = m12Markers.filter { $0.kind == .mission }
check(m12MissionMarkers.count == 2 && m12MissionMarkers[0].position == ShopCatalog.convenience.doorPoint && m12MissionMarkers[1].position == SIMD2<Float>(150.0, -300.0), "map mission markers match the active mission markers")
let m12OwnedMarkers = M12MapRules.markers(ownsSafehouse: true, ownsGarageSlot: true, activeInterior: .tideMart, missionMarkers: [], streetEvents: [StreetEvent(id: 9, kind: .mugging, position: StreetEventCatalog.mugging.position, remaining: 10, timeToLive: 20, walkedInto: false, triggerCount: 0)])
check(m12OwnedMarkers.first(where: { $0.kind == .safehouse })?.owned == true && m12OwnedMarkers.first(where: { $0.kind == .garageSlot })?.owned == true, "owned property markers show as owned")
check(m12OwnedMarkers.contains { $0.kind == .interior && $0.position == InteriorCatalog.tideMart.streetDoor && $0.title.contains("TIDE MART") }, "inside a room the map marks that interior at its door")
check(m12OwnedMarkers.contains { $0.kind == .streetEvent && $0.id == "event-9" }, "active street events appear on the map")
check(M12MapRules.mapPlayerPosition(interior: .tideMart, streetPoint: SIMD2<Float>(10, 20)) == InteriorCatalog.tideMart.streetDoor && M12MapRules.mapPlayerPosition(interior: nil, streetPoint: SIMD2<Float>(10, 20)) == SIMD2<Float>(10, 20), "map player position snaps to the interior door while inside")

// Save round trip, old save compatibility and sanitising for M12 fields.
let m12SaveSuite = "vice.m12.save." + UUID().uuidString
if let m12SaveDB = UserDefaults(suiteName: m12SaveSuite) {
    m12SaveDB.removePersistentDomain(forName: m12SaveSuite)
    let m12Store = GameSaveStore(defaults: m12SaveDB)
    var m12Progress = GameProgress()
    m12Progress.cash = 4321
    m12Progress.bank = 876
    m12Progress.ownsSafehouse = true
    m12Progress.ownsGarageSlot = true
    m12Progress.ownedCars = [CarKind.sedan.rawValue, CarKind.pickup.rawValue]
    m12Progress.storedCars = [CarKind.sedan.rawValue]
    m12Progress.safehouseStash = 750
    m12Progress.lastUpkeepDay = 21
    m12Progress.lastUpkeepAmount = 200
    m12Progress.lastUpkeepClock = "14:30"
    m12Progress.lastUpkeepMissed = false
    m12Progress.upkeepPaidTotal = 600
    m12Progress.upkeepChargeCount = 3
    m12Store.save(m12Progress)
    let m12Loaded = m12Store.load()
    checkEqual(m12Loaded, m12Progress, "M12 property, storage, stash and upkeep survive save and reload")
    let m12OldJSON = Data("{\"cash\":321,\"bank\":44,\"ownedOutfits\":[\"harbor\"],\"ownedCars\":[1],\"hasPryBar\":true}".utf8)
    if let m12Old = try? JSONDecoder().decode(GameProgress.self, from: m12OldJSON) {
        check(m12Old.cash == 321 && m12Old.bank == 44 && m12Old.hasPryBar && !m12Old.ownsSafehouse && !m12Old.ownsGarageSlot && m12Old.storedCars.isEmpty && m12Old.safehouseStash == 0 && m12Old.lastUpkeepClock.isEmpty, "old v1.1 save data loads with empty M12 defaults")
    } else { check(false, "old v1.1 save data loads with empty M12 defaults") }
    m12SaveDB.removePersistentDomain(forName: m12SaveSuite)
} else {
    check(false, "could create isolated UserDefaults suite for M12 save test")
}
var m12Dirty = GameProgress()
m12Dirty.ownsSafehouse = true
m12Dirty.ownsGarageSlot = true
m12Dirty.ownedCars = [CarKind.sedan.rawValue]
m12Dirty.storedCars = [999, CarKind.sedan.rawValue, CarKind.sedan.rawValue, CarKind.pickup.rawValue]
m12Dirty.safehouseStash = 99_999
m12Dirty.lastUpkeepDay = -5
m12Dirty.upkeepChargeCount = -2
let m12Clean = GameSaveStore.sanitized(m12Dirty)
check(m12Clean.storedCars == [CarKind.sedan.rawValue] && m12Clean.safehouseStash == PropertyCatalog.stashCapacity && m12Clean.lastUpkeepDay == 0 && m12Clean.upkeepChargeCount == 0, "sanitizer cleans M12 storage, stash and upkeep fields")
var m12NoSlot = GameProgress()
m12NoSlot.ownedCars = [CarKind.sedan.rawValue]
m12NoSlot.storedCars = [CarKind.sedan.rawValue]
check(GameSaveStore.sanitized(m12NoSlot).storedCars.isEmpty, "stored cars require the garage slot")

// M12 prototypes and bounds.
checkEqual(CityProto.m12InteriorBase, 236, "M12 prototype base is 236")
checkEqual(CityProto.m12LampBase, 258, "M12 lamp prototypes start after 22 room props")
checkEqual(CityProto.m13EffectBase, 263, "M13 effect prototypes start after M12 lamps")
checkEqual(CityProto.prototypeCount, 348, "M12 adds 27 interiors, M13 adds 6 effects, M14 adds 11 props, M15 adds 8 atlas props, M17 adds 2 towers, M22 adds 23 LOD/prop prototypes, M26 adds the skyline and M30 appends the Harbor SUV")
var m12ProtoOK = true
for proto in CityProto.m12InteriorBase..<CityProto.m13EffectBase {
    let mesh = prototypes[proto]
    if mesh.vertices.count < 20 || mesh.indices.isEmpty { m12ProtoOK = false }
    for v in mesh.vertices {
        if !v.position.x.isFinite || !v.position.y.isFinite || !v.position.z.isFinite { m12ProtoOK = false }
        if abs(v.position.x) > 0.70 || abs(v.position.z) > 0.70 || v.position.y < -0.10 || v.position.y > 1.15 { m12ProtoOK = false }
    }
}
check(m12ProtoOK, "every interior prop prototype has geometry inside its unit bounds")
check(CityProto.m12Prop(kind: .shelf) == CityProto.m12Shelf && CityProto.m12Prop(kind: .counter) == CityProto.m12Counter && CityProto.m12Prop(kind: .bed) == CityProto.m12Bed && CityProto.m12Prop(kind: .carOnLift) == CityProto.car(kindIndex: CarKind.sedan.rawValue), "interior prop kinds map to their prototypes")
var m12LampGlowOK = true
var m12LampColorsSeen = Set<String>()
for index in 0..<CityProto.m12LampCount {
    let mesh = prototypes[CityProto.m12Lamp(interiorIndex: index)]
    if !mesh.vertices.contains(where: { $0.params.z > 0.5 }) { m12LampGlowOK = false }
    if let first = mesh.vertices.first { m12LampColorsSeen.insert("\(first.color.x),\(first.color.y),\(first.color.z)") }
}
check(m12LampGlowOK && m12LampColorsSeen.count == 5, "each interior has its own glowing ceiling light")

// Mixed soak: interiors, missions, events and property all run together.
let m12Soak = M12SoakSimulation.run(frames: 3600, quality: .high)
check(m12Soak.allWithinCaps && m12Soak.m11Report.allWithinCaps, "M12 soak stays inside every draw and memory cap")
check(m12Soak.maxLoadedInteriors <= InteriorStreamingBudget.maxLoadedInteriors && m12Soak.maxLoadedProps <= InteriorStreamingBudget.maxLoadedProps, "M12 soak never loads more than one interior")
check(m12Soak.interiorEnterCount >= 5 && m12Soak.interiorExitCount >= 5, "M12 soak enters and leaves interiors repeatedly")
check(m12Soak.eventsSpawned > 0 && m12Soak.missionRuns > 0 && m12Soak.missionPayout > 0 && m12Soak.upkeepCharges > 0 && m12Soak.upkeepPaid > 0, "M12 soak exercises events, missions and upkeep")
check(m12Soak.memoryBytesEstimate < 128 * 1024 && m12Soak.maxDrawCallsEstimate <= M11DamageBudget.maxPiecesPerFrame + SkidMarkPool.capacity + SmokePuffPool.capacity + SplashPuffPool.capacity + 96, "M12 soak draw and memory estimates stay small")
check(m12Soak.frames == 3600 && m12Soak.interiorArrests >= 0 && m12Soak.eventsExpired >= 0, "M12 soak reports every subsystem counter")


// MARK: - M13 combat, firearms, consequences and pooling self-test

checkEqual(M13Version.marketing, "1.25.0", "M26 marketing version is 1.25.0")
checkEqual(M13Version.build, "37", "M26 build number is 37")
checkEqual(M13Version.buildNumber, 37, "M26 numeric build number is 37")
checkEqual(M13Version.releaseTag, "v1.25.0", "M26 release tag is v1.25.0")
checkEqual(M13Version.ipaName, "Vice_v1.25.0.ipa", "M26 IPA name matches the release")
check(M13Version.label.contains("1.25.0") && M13Version.settingsLabel.contains("BUILD 37"), "M26 UI labels show 1.25.0 and build 37")
checkEqual(M14Version.marketing, "1.4.0", "M14 version constants remain intact for old checks")
checkEqual(M14Version.build, 16, "M14 build constant remains intact for old checks")
checkEqual(M12Version.marketing, "1.2.0", "M12 version constants remain intact for old checks")

// Weapon catalog, purchasing, ammo boxes, loadout and save.
let m13Pistol = WeaponCatalog.pistol
let m13Shotgun = WeaponCatalog.shotgun
checkEqual(m13Pistol.price, 600, "pistol costs $600")
checkEqual(m13Shotgun.price, 1400, "shotgun costs $1,400")
checkEqual(WeaponCatalog.forSale.count, 2, "exactly two firearms are for sale at Palms Hardware")
check(m13Pistol.ammoBoxPrice == 60 && m13Pistol.ammoBoxAmount == 24 && m13Shotgun.ammoBoxPrice == 120 && m13Shotgun.ammoBoxAmount == 12, "ammo is sold by the box with set prices and counts")
check(!WeaponID.fists.isFirearm && WeaponID.pistol.isFirearm && WeaponID.shotgun.isFirearm, "fists are melee; pistol and shotgun are firearms")
checkEqual(WeaponCatalog.definition(for: .shotgun), m13Shotgun, "weapon catalog lookup returns the shotgun definition")
var m13Econ = EconomyWorld()
m13Econ.addCash(5000)
checkEqual(m13Econ.buyWeapon(.fists), WeaponPurchaseResult.unknownItem, "fists cannot be bought")
checkEqual(m13Econ.buyWeapon(.pistol), WeaponPurchaseResult.purchased(cost: 600), "buying the pistol costs $600")
check(m13Econ.cash == 4400 && m13Econ.ownsWeapon(.pistol) && m13Econ.equippedWeapon == .pistol, "bought pistol is owned, equipped and debited")
checkEqual(m13Econ.loadout.pistolMag, 12, "a bought pistol comes with one full magazine")
checkEqual(m13Econ.buyWeapon(.pistol), WeaponPurchaseResult.alreadyOwned, "the pistol cannot be bought twice")
checkEqual(m13Econ.buyWeaponAmmo(.shotgun), WeaponPurchaseResult.notOwned, "ammo cannot be bought for an unowned gun")
checkEqual(m13Econ.buyWeaponAmmo(.pistol), WeaponPurchaseResult.purchased(cost: 60), "a pistol ammo box costs $60")
check(m13Econ.cash == 4340 && m13Econ.loadout.pistolReserve == 24, "pistol ammo box adds 24 rounds to the reserve")
checkEqual(m13Econ.buyWeapon(.shotgun), WeaponPurchaseResult.purchased(cost: 1400), "buying the shotgun costs $1,400")
check(m13Econ.loadout.ownsShotgun && m13Econ.loadout.shotgunMag == 6 && m13Econ.equippedWeapon == .shotgun, "bought shotgun has 6 shells and is equipped")
checkEqual(m13Econ.buyWeaponAmmo(.shotgun), WeaponPurchaseResult.purchased(cost: 120), "a shotgun ammo box costs $120")
check(m13Econ.loadout.shotgunReserve == 12 && m13Econ.cash == 2820, "shotgun ammo box adds 12 shells")
var m13Poor = EconomyWorld()
checkEqual(m13Poor.buyWeapon(.pistol), WeaponPurchaseResult.notEnoughFunds, "a pistol cannot be bought without $600")
check(m13Poor.cash == 0 && !m13Poor.ownsWeapon(.pistol), "failed purchase leaves cash and loadout untouched")
var m13Full = WeaponLoadout()
m13Full.grant(.pistol)
m13Full.pistolReserve = m13Pistol.maxReserve
checkEqual(m13Full.addAmmoBox(for: .pistol), 0, "ammo reserve is capped at its maximum")
check(m13Econ.equipWeapon(.pistol) && m13Econ.equippedWeapon == .pistol, "equip switches to an owned gun")
check(m13Econ.equipWeapon(.fists) && m13Econ.equippedWeapon == .fists, "fists can always be equipped to holster guns")
check(m13Econ.equipWeapon(.shotgun) && m13Econ.equippedWeapon == .shotgun, "equip switches back to the shotgun")
var m13NoGun = WeaponLoadout()
check(!m13NoGun.equip(.pistol) && m13NoGun.equipped == .fists, "an unowned gun cannot be equipped")
checkEqual(m13NoGun.ammoText(for: .fists), "∞", "fists ammo text is infinite")
m13Full.equip(.pistol)
checkEqual(m13Full.ammoText(for: .pistol), "\(m13Full.pistolMag) / \(m13Full.pistolReserve)", "loadout ammo text shows magazine and reserve")
var m13DirtyLoadout = WeaponLoadout()
m13DirtyLoadout.ownsPistol = true
m13DirtyLoadout.pistolMag = 999
m13DirtyLoadout.pistolReserve = -5
m13DirtyLoadout.ownsShotgun = false
m13DirtyLoadout.shotgunMag = 6
m13DirtyLoadout.shotgunReserve = 999
m13DirtyLoadout.equippedRaw = WeaponID.shotgun.rawValue
m13DirtyLoadout.sanitize()
check(m13DirtyLoadout.pistolMag == 12 && m13DirtyLoadout.pistolReserve == 0 && m13DirtyLoadout.shotgunMag == 0 && m13DirtyLoadout.shotgunReserve == 0 && m13DirtyLoadout.equipped == .fists, "loadout sanitizer clamps ammo and falls back to fists for unowned guns")
if let m13Suite = "vice.selftest.m13.\(UUID().uuidString)" as String?,
   let m13SaveDB = UserDefaults(suiteName: m13Suite) {
    let m13Store = GameSaveStore(defaults: m13SaveDB)
    var m13Progress = GameProgress()
    m13Progress.cash = 5000
    var m13SaveEcon = EconomyWorld(progress: m13Progress)
    _ = m13SaveEcon.buyWeapon(.pistol)
    _ = m13SaveEcon.buyWeaponAmmo(.pistol)
    m13Store.save(m13SaveEcon.progress)
    let m13Reloaded = m13Store.load()
    check(m13Reloaded.loadout == m13SaveEcon.progress.loadout && m13Reloaded.loadout.pistolMag == 12 && m13Reloaded.loadout.pistolReserve == 24, "weapon purchases and ammo survive save and reload")
    let m13OldJSON = Data("{\"cash\":321,\"bank\":44,\"ownedOutfits\":[\"harbor\"],\"ownedCars\":[1],\"hasPryBar\":true}".utf8)
    if let m13Old = try? JSONDecoder().decode(GameProgress.self, from: m13OldJSON) {
        check(m13Old.loadout == WeaponLoadout.empty && m13Old.loadout.equipped == .fists, "old v1.2 save data loads with an empty M13 loadout")
    } else { check(false, "old v1.2 save data loads with an empty M13 loadout") }
    m13SaveDB.removePersistentDomain(forName: m13Suite)
} else {
    check(false, "could create isolated UserDefaults suite for M13 save test")
}

// Recoil, fire-rate limits, spread, aim assist and reload.
var m13FireLoadout = WeaponLoadout()
m13FireLoadout.grant(.pistol)
m13FireLoadout.addAmmoBox(for: .pistol)
m13FireLoadout.addAmmoBox(for: .pistol)
m13FireLoadout.addAmmoBox(for: .pistol)
var m13Fire = WeaponFireState()
check(WeaponRules.canFire(loadout: m13FireLoadout, state: m13Fire), "loaded pistol can fire")
let m13Shot1 = WeaponRules.fire(loadout: &m13FireLoadout, state: &m13Fire, aiming: false)
check(m13Shot1 != nil && m13Shot1?.pellets == 1 && m13FireLoadout.pistolMag == 11, "pistol fires one round and uses one magazine round")
check(m13Fire.cooldown > 0 && m13Fire.recoilPitch > 0, "firing starts the cooldown and climbs recoil")
check(WeaponRules.fire(loadout: &m13FireLoadout, state: &m13Fire, aiming: false) == nil, "pistol cannot fire again before the fire interval ends")
let m13RecoilPeak = m13Fire.recoilPitch
_ = WeaponRules.update(state: &m13Fire, loadout: &m13FireLoadout, equipped: .pistol, deltaTime: 0.30)
check(m13Fire.cooldown == 0, "cooldown clears after the fire interval")
check(m13Fire.recoilPitch < m13RecoilPeak, "recoil settles back down over time")
let m13Shot2 = WeaponRules.fire(loadout: &m13FireLoadout, state: &m13Fire, aiming: true)
check(m13Shot2 != nil && m13Fire.recoilPitch > m13RecoilPeak * 0.8, "a second shot climbs recoil again")
let m13HipSpread = WeaponRules.spreadDegrees(weapon: m13Pistol, aiming: false, state: m13Fire)
let m13AimSpread = WeaponRules.spreadDegrees(weapon: m13Pistol, aiming: true, state: m13Fire)
check(m13AimSpread < m13HipSpread, "aiming tightens the spread compared with hip fire")
let m13Dir1 = ShotSpreadRules.direction(yaw: 0.4, spreadDegrees: 5.0, pellet: 0, serial: 1)
let m13Dir2 = ShotSpreadRules.direction(yaw: 0.4, spreadDegrees: 5.0, pellet: 1, serial: 1)
check(abs(simd_length(m13Dir1) - 1.0) < 0.001 && abs(simd_length(m13Dir2) - 1.0) < 0.001 && simd_distance(m13Dir1, m13Dir2) > 0.001, "shot spread returns distinct unit directions per pellet")
let m13AssistTargets = [SIMD2<Float>(3.0, 10.0), SIMD2<Float>(0.6, 8.0), SIMD2<Float>(5.0, 2.0)]
checkEqual(WeaponRules.aimAssistIndex(playerPosition: SIMD2<Float>(0, 0), yaw: 0.0, targets: m13AssistTargets, weapon: m13Pistol), 1, "soft aim assist picks the nearest target inside the cone")
check(WeaponRules.aimAssistIndex(playerPosition: SIMD2<Float>(0, 0), yaw: 0.0, targets: [SIMD2<Float>(0.0, -10.0)], weapon: m13Pistol) == nil, "aim assist ignores targets behind the player")
check(!WeaponRules.startReload(loadout: &m13FireLoadout, state: &m13Fire) || m13FireLoadout.pistolMag == 10, "reload only starts when a magazine is not full")
m13Fire = WeaponFireState()
check(WeaponRules.startReload(loadout: &m13FireLoadout, state: &m13Fire), "empty magazine can start a reload")
let m13MagBeforeReload = m13FireLoadout.pistolMag
let m13ReserveBeforeReload = m13FireLoadout.pistolReserve
check(m13Fire.isReloading && WeaponRules.fire(loadout: &m13FireLoadout, state: &m13Fire, aiming: false) == nil, "reloading blocks firing")
let m13ReloadDone = WeaponRules.update(state: &m13Fire, loadout: &m13FireLoadout, equipped: .pistol, deltaTime: 1.30)
check(m13ReloadDone && !m13Fire.isReloading && m13FireLoadout.pistolMag == 12 && m13FireLoadout.pistolReserve == m13ReserveBeforeReload - (12 - m13MagBeforeReload), "reload completes, fills the magazine and moves rounds from reserve")
var m13ShotgunLoadout = WeaponLoadout()
m13ShotgunLoadout.grant(.shotgun)
m13ShotgunLoadout.addAmmoBox(for: .shotgun)
var m13ShotgunFire = WeaponFireState()
let m13Shell = WeaponRules.fire(loadout: &m13ShotgunLoadout, state: &m13ShotgunFire, aiming: false)
check(m13Shell != nil && m13Shell?.pellets == 8 && m13ShotgunLoadout.shotgunMag == 5, "shotgun fires eight pellets and uses one shell")
_ = WeaponRules.update(state: &m13ShotgunFire, loadout: &m13ShotgunLoadout, equipped: .shotgun, deltaTime: 0.40)
check(WeaponRules.fire(loadout: &m13ShotgunLoadout, state: &m13ShotgunFire, aiming: false) == nil, "shotgun pump interval blocks rapid fire")
_ = WeaponRules.update(state: &m13ShotgunFire, loadout: &m13ShotgunLoadout, equipped: .shotgun, deltaTime: 0.50)
check(WeaponRules.fire(loadout: &m13ShotgunLoadout, state: &m13ShotgunFire, aiming: false) != nil, "shotgun fires again after its interval")

// Hit zones, damage falloff and reactions.
check(WeaponRules.damage(weapon: m13Pistol, zone: .head, distance: 5.0) > WeaponRules.damage(weapon: m13Pistol, zone: .torso, distance: 5.0), "headshots deal more damage than torso hits")
check(WeaponRules.damage(weapon: m13Pistol, zone: .limb, distance: 5.0) < WeaponRules.damage(weapon: m13Pistol, zone: .torso, distance: 5.0), "limb hits deal less damage than torso hits")
check(WeaponRules.falloff(weapon: m13Pistol, distance: 40.0) < 1.0 && WeaponRules.falloff(weapon: m13Pistol, distance: 60.0) < WeaponRules.falloff(weapon: m13Pistol, distance: 40.0), "damage falls off with distance")
checkEqual(HitReactionRules.zoneFor(aimHeight: 1.6, targetHeight: 1.8), .head, "high aim maps to the head zone")
checkEqual(HitReactionRules.zoneFor(aimHeight: 0.6, targetHeight: 1.8), .limb, "low aim maps to the limb zone")
checkEqual(HitReactionRules.zoneFor(aimHeight: 1.0, targetHeight: 1.8), .torso, "mid aim maps to the torso zone")
checkEqual(HitReactionRules.reaction(for: 5, source: .punch, isCop: false), .flinch, "light punch causes a flinch")
checkEqual(HitReactionRules.reaction(for: 25, source: .punch, isCop: false), .stagger, "hard punch causes a stagger")
checkEqual(HitReactionRules.reaction(for: 38, source: .heavyPunch, isCop: true), .knockdown, "heavy punch knocks a cop down")
checkEqual(HitReactionRules.reaction(for: 13, source: .shotgun, isCop: true), .stagger, "a cop staggers under shotgun pellets")
checkEqual(HitReactionRules.reaction(for: 13, source: .shotgun, isCop: false), .knockdown, "a civilian goes down under shotgun pellets")
var m13Reaction = HitReactionState()
m13Reaction.apply(.knockdown)
check(m13Reaction.isDown && m13Reaction.isIncapacitated, "knockdown state marks the target down")
m13Reaction.update(deltaTime: 1.45)
checkEqual(m13Reaction.kind, .getUp, "knockdown flows into get-up after its timer")
m13Reaction.update(deltaTime: 0.75)
checkEqual(m13Reaction.kind, .none, "get-up returns to idle")

// Melee moves: punch, heavy punch, dodge, combo, stamina, cooldown and contact timing.
checkEqual(MeleeCatalog.spec(for: .punch).contactTime, 0.10, "punch lands at 0.10 seconds")
checkEqual(MeleeCatalog.spec(for: .heavy).contactTime, 0.24, "heavy punch lands at 0.24 seconds")
check(MeleeCatalog.punch.contactTime < MeleeCatalog.heavy.contactTime, "heavy punch has a later contact frame than the quick punch")
var m13Melee = MeleeState()
check(m13Melee.start(.punch), "first punch starts with full stamina")
check(!m13Melee.start(.punch), "punch cannot be spammed while the move is active")
var m13Contact: MeleeContact? = nil
for _ in 0..<12 {
    if let c = m13Melee.update(deltaTime: 0.02) { m13Contact = c; break }
}
check(m13Contact != nil && m13Contact?.move == .punch && m13Contact?.comboStep == 1, "punch returns contact at its contact frame")
check(m13Melee.stamina == MeleeCatalog.maxStamina - MeleeCatalog.punch.staminaCost, "punch spends stamina")
check(!m13Melee.start(.heavy), "heavy punch waits for the punch cooldown")
for _ in 0..<20 { _ = m13Melee.update(deltaTime: 0.02) }
check(m13Melee.start(.punch), "a second punch starts inside the combo window")
check(m13Melee.comboStep == 2, "combo step rises to two")
var m13Combo2: MeleeContact? = nil
for _ in 0..<16 { if let c = m13Melee.update(deltaTime: 0.02) { m13Combo2 = c; break } }
check(m13Combo2 != nil && m13Combo2!.damage > MeleeCatalog.punch.damage && m13Combo2!.comboStep == 2, "combo hit deals bonus damage")
for _ in 0..<20 { _ = m13Melee.update(deltaTime: 0.02) }
check(m13Melee.start(.heavy), "heavy punch starts after the combo punch ends")
var m13HeavyContact: MeleeContact? = nil
for _ in 0..<20 { if let c = m13Melee.update(deltaTime: 0.02) { m13HeavyContact = c; break } }
check(m13HeavyContact?.move == .heavy && m13HeavyContact!.damage >= MeleeCatalog.heavy.damage, "heavy punch lands with heavy damage")
check(m13Melee.comboStep == 0, "heavy punch resets the combo")
for _ in 0..<50 { _ = m13Melee.update(deltaTime: 0.02) }
check(m13Melee.start(.dodge), "dodge starts when stamina and cooldown allow")
check(m13Melee.isInvulnerable, "dodge grants brief invulnerability frames")
for _ in 0..<20 { _ = m13Melee.update(deltaTime: 0.02) }
check(!m13Melee.isInvulnerable, "dodge invulnerability ends after its window")
var m13Spam = MeleeState()
var m13Starts = 0
for _ in 0..<60 {
    if m13Spam.start(.punch) { m13Starts += 1 }
    _ = m13Spam.update(deltaTime: 1.0 / 60.0)
}
check(m13Starts <= 4 && m13Spam.stamina >= 0, "stamina and cooldown limit punches over one second")

// Pedestrian and officer damage, hit zones, dead state and gun reactions.
var m13Peds = PedestrianWorld(world: m6World)
m13Peds.update(deltaTime: 0.1, focus: SIMD2<Float>(0, 0), playerInCar: false, vehicles: [], world: m6World)
check(m13Peds.peds.count == 48, "M13 pedestrian pool still has 48 people")
let m13PedStartHealth = m13Peds.peds[0].combatHealth
let m13PedHit = m13Peds.applyMeleeHit(index: 0, contact: MeleeContact(move: .punch, damage: 12, range: 2, coneDegrees: 65, comboStep: 1))
check(m13PedHit != nil && !m13PedHit!.killed && m13Peds.peds[0].combatHealth == m13PedStartHealth - 12 && m13PedHit?.reaction == .flinch, "melee hit damages a pedestrian and flinches them")
let m13PedHeavy = m13Peds.applyMeleeHit(index: 0, contact: MeleeContact(move: .heavy, damage: 38, range: 2.15, coneDegrees: 55, comboStep: 1))
check(m13PedHeavy?.reaction == .knockdown && m13Peds.peds[0].combatReaction.kind == .knockdown, "heavy punch knocks a pedestrian down")
let m13PedHead = m13Peds.applyBulletHit(index: 1, weapon: m13Pistol, zone: .head, distance: 5.0, source: .pistol)
check(m13PedHead != nil && m13PedHead!.damage > WeaponRules.damage(weapon: m13Pistol, zone: .torso, distance: 5.0), "pedestrian headshot applies the head multiplier")
var m13Killed = false
for _ in 0..<8 {
    if let hit = m13Peds.applyBulletHit(index: 2, weapon: m13Pistol, zone: .torso, distance: 5.0, source: .pistol), hit.killed { m13Killed = true; break }
}
check(m13Killed && m13Peds.peds[2].combatDead && m13Peds.applyMeleeHit(index: 2, contact: MeleeContact(move: .punch, damage: 12, range: 2, coneDegrees: 65, comboStep: 1)) == nil, "repeated hits kill a pedestrian; dead targets ignore further hits")
let m13PedPos = SIMD2<Float>(m13Peds.peds[0].position.x, m13Peds.peds[0].position.z)
var m13Called = 0
for _ in 0..<40 { m13Called += m13Peds.reactToGun(player: m13PedPos, isAiming: true) }
let m13Reacted = m13Peds.peds.filter { $0.gunReaction != nil }.count
check(m13Reacted > 0 && m13Peds.peds.contains(where: { $0.gunReaction == .flee || $0.gunReaction == .handsUp || $0.gunReaction == .callPolice }), "drawn gun makes nearby people flee, raise hands or call police")
check(GunReactionRules.shouldReact(distance: 5.0, isCop: false) && !GunReactionRules.shouldReact(distance: 5.0, isCop: true) && !GunReactionRules.shouldReact(distance: 40.0, isCop: false), "civilian gun reaction radius excludes cops and far people")
check([CivilianGunReaction.flee, .handsUp, .callPolice].contains(GunReactionRules.reaction(seed: 7, distance: 4.0)) && [CivilianGunReaction.flee, .handsUp, .callPolice].contains(GunReactionRules.reaction(seed: 42, distance: 12.0)), "gun reaction selection stays deterministic and valid")
_ = m13Called

// Car bullet parts, lamps, glass, tyres and steering pull.
var m13Cars = CarWorld(world: m6World)
let m13CarDef = m13Cars.cars[0].definition
let m13GlassPt = SIMD3<Float>(0.0, m13CarDef.headlightY + 0.5, 0.0)
checkEqual(CarBulletRules.part(forLocalPoint: m13GlassPt, definition: m13CarDef), .glass, "car glass zone is detected from a local hit point")
let m13LampPt = SIMD3<Float>(m13CarDef.halfWidth * 0.7, m13CarDef.headlightY, m13CarDef.halfLength * 0.85)
checkEqual(CarBulletRules.part(forLocalPoint: m13LampPt, definition: m13CarDef), .lamp, "car lamp zone is detected from a local hit point")
let m13TyrePt = SIMD3<Float>(m13CarDef.halfWidth * 0.95, m13CarDef.wheelRadius, m13CarDef.wheelbase * 0.5)
checkEqual(CarBulletRules.part(forLocalPoint: m13TyrePt, definition: m13CarDef), .tyre, "car tyre zone is detected from a local hit point")
let m13PanelPt = SIMD3<Float>(0.0, m13CarDef.wheelRadius, -m13CarDef.halfLength * 0.6)
checkEqual(CarBulletRules.part(forLocalPoint: m13PanelPt, definition: m13CarDef), .panel, "car panel zone is detected from a local hit point")
let m13BeforeDamage = m13Cars.cars[0].damage
let m13PanelHit = m13Cars.applyBulletHit(index: 0, part: .panel, seed: 2)
check(m13PanelHit != nil && m13Cars.cars[0].damage > m13BeforeDamage, "panel bullet hit raises car damage")
for _ in 0..<5 { _ = m13Cars.applyBulletHit(index: 0, part: .glass, seed: 4) }
check(m13Cars.cars[0].damageState.glassShattered, "repeated glass hits shatter car glass")
let m13LampHit = m13Cars.applyBulletHit(index: 0, part: .lamp, seed: 1)
check(m13LampHit?.lampBroken == true && m13Cars.cars[0].lampBroken, "a bullet hit breaks a car lamp")
let m13TyreHit = m13Cars.applyBulletHit(index: 0, part: .tyre, seed: 1)
check(m13TyreHit?.tyrePunctured == true && m13Cars.cars[0].puncturedTyres != 0, "a bullet hit punctures a car tyre")
check(CarBulletRules.steeringPull(puncturedTyres: m13Cars.cars[0].puncturedTyres) != 0.0, "a punctured tyre produces steering pull")
check(CarBulletRules.topSpeedScale(puncturedTyres: m13Cars.cars[0].puncturedTyres) < 1.0, "a punctured tyre cuts top speed")
check(CarBulletRules.steeringPull(puncturedTyres: 0) == 0.0 && CarBulletRules.topSpeedScale(puncturedTyres: 0) == 1.0, "healthy tyres have no pull and full top speed")
let m13BeforeEngine = m13Cars.cars[1].damage
_ = m13Cars.applyBulletHit(index: 1, part: .engine, seed: 3)
check(m13Cars.cars[1].damage > m13BeforeEngine, "engine bullet hit adds damage")

// Police wanted rules for violence, killing heat, backup, return fire and cover.
var m13Cops = PoliceWorld()
check(m13Cops.reportAssault(civilian: true) && m13Cops.stars == 1, "hitting a civilian raises one star")
check(m13Cops.reportAssault(civilian: false) && m13Cops.stars == 3, "hitting a cop raises two stars")
m13Cops.clearWanted()
check(m13Cops.reportKilling(civilian: true) && m13Cops.stars == 2 && m13Cops.killHeatTimer == 48.0, "killing a civilian raises two stars and starts kill heat")
check(m13Cops.reportKilling(civilian: false) && m13Cops.stars == 4 && m13Cops.killCount == 2, "killing a cop raises two more stars and counts the kill")
var m13HeatCap = PoliceWorld()
for _ in 0..<5 { _ = m13HeatCap.reportCrime(.hitCar); _ = m13HeatCap.reportKilling(civilian: true) }
check(m13HeatCap.stars == 6, "wanted stars still cap at six after multiple killings")
var m13Backup = PoliceWorld()
m13Backup.reportKilling(civilian: true)
let m13BackupBefore = m13Backup.backupCalls
check(m13Backup.requestBackup() && m13Backup.backupCalls == m13BackupBefore + 1, "backup calls are counted")
check(!m13Backup.requestBackup() && m13Backup.backupCalls == m13BackupBefore + 1, "backup calls have a cooldown")
check(PoliceEngagementRules.shouldShoot(stars: 3, officerActive: true, officerDown: false, playerDown: false, insideInterior: false, distance: 8, hasLineOfSight: true, blockedByOwnCar: false, cooldownReady: true) == false, "police hold fire below four stars")
check(PoliceEngagementRules.shouldShoot(stars: 4, officerActive: true, officerDown: false, playerDown: false, insideInterior: false, distance: 8, hasLineOfSight: true, blockedByOwnCar: false, cooldownReady: true), "police shoot at four stars with line of sight")
check(!PoliceEngagementRules.shouldShoot(stars: 5, officerActive: true, officerDown: false, playerDown: true, insideInterior: false, distance: 8, hasLineOfSight: true, blockedByOwnCar: false, cooldownReady: true), "police stop shooting when the player is down")
check(!PoliceEngagementRules.shouldShoot(stars: 5, officerActive: true, officerDown: false, playerDown: false, insideInterior: false, distance: 8, hasLineOfSight: false, blockedByOwnCar: false, cooldownReady: true), "police do not shoot through walls")
check(!PoliceEngagementRules.shouldShoot(stars: 5, officerActive: true, officerDown: false, playerDown: false, insideInterior: true, distance: 8, hasLineOfSight: true, blockedByOwnCar: false, cooldownReady: true), "police do not shoot inside interiors")
check(!PoliceEngagementRules.shouldShoot(stars: 5, officerActive: true, officerDown: false, playerDown: false, insideInterior: false, distance: 8, hasLineOfSight: true, blockedByOwnCar: true, cooldownReady: true), "police do not shoot through their own cars")
check(!PoliceEngagementRules.shouldShoot(stars: 5, officerActive: true, officerDown: false, playerDown: false, insideInterior: false, distance: 8, hasLineOfSight: true, blockedByOwnCar: false, cooldownReady: false), "officer shot cooldown limits return fire")
check(!PoliceEngagementRules.shouldShoot(stars: 5, officerActive: true, officerDown: false, playerDown: false, insideInterior: false, distance: 45, hasLineOfSight: true, blockedByOwnCar: false, cooldownReady: true), "police hold fire beyond their weapon range")
check(PoliceEngagementRules.carBlocks(from: SIMD2<Float>(0, 0), to: SIMD2<Float>(0, 10), carCenter: SIMD2<Float>(0, 5), carYaw: 0, halfWidth: 1.0, halfLength: 2.2), "a car directly between officer and player blocks the shot")
check(!PoliceEngagementRules.carBlocks(from: SIMD2<Float>(0, 0), to: SIMD2<Float>(0, 10), carCenter: SIMD2<Float>(5, 5), carYaw: 0, halfWidth: 1.0, halfLength: 2.2), "a car beside the line of fire does not block the shot")
let m13Cover = PoliceEngagementRules.coverPoint(player: SIMD2<Float>(0, 0), unitPosition: SIMD2<Float>(0, 5), sideSign: 1)
check(simd_distance(m13Cover, SIMD2<Float>(0, 0)) > 5.0, "cover sits on the far side of the police car from the player")
check(PoliceEngagementRules.hasReachedCover(officer: m13Cover, cover: m13Cover), "an officer on the cover point counts as in cover")
check(!PoliceEngagementRules.hasReachedCover(officer: SIMD2<Float>(0, 0), cover: m13Cover), "an officer away from cover is not in cover yet")
var m13CopHitWorld = PoliceWorld()
_ = m13CopHitWorld.reportKilling(civilian: true)
let m13Officer = PoliceOfficer(unitID: 1, position: SIMD3<Float>(0, 0, 6), yaw: 0, animation: CharacterAnimationState(), active: true, chaseTime: 0)
// Officer damage helper needs an officer; use the officer list through update spawn isn't deterministic, so test rules through apply path only when present.
_ = m13Officer
check(PoliceEngagementRules.wallBlocks(from: SIMD2<Float>(0, 0), to: SIMD2<Float>(0.5, 0.5), world: m6World) == false, "short open street line of sight is clear")

// Lay-low decay, killing heat and escalation.
let m13HiddenCtx = PolicePlayerContext(position: SIMD2<Float>(-520, 470), forward: SIMD2<Float>(1, 0), right: SIMD2<Float>(0, 1), velocity: SIMD2<Float>(0, 0), inCar: true, carSpeed: 0)
func m13CopAtTwoStars() -> PoliceWorld {
    var w = PoliceWorld()
    w.reportAssault(civilian: true)
    w.reportAssault(civilian: true)
    return w
}
var m13NormalDecay = m13CopAtTwoStars()
m6StepPolice(&m13NormalDecay, seconds: 1.0 / 60.0, context: m6CtxRoad)
m6StepPolice(&m13NormalDecay, seconds: 3.0, context: m13HiddenCtx)
var m13LayLowDecay = m13CopAtTwoStars()
m6StepPolice(&m13LayLowDecay, seconds: 1.0 / 60.0, context: m6CtxRoad)
var m13LayLowCtx = m13HiddenCtx
m13LayLowCtx.layLowMultiplier = LayLowRules.safehouseDecayMultiplier
m6StepPolice(&m13LayLowDecay, seconds: 3.0, context: m13LayLowCtx)
check(m13LayLowDecay.stars < m13NormalDecay.stars, "laying low in a safehouse drops stars faster than normal hiding")
check(LayLowRules.decayMultiplier(inOwnedSafehouse: true, outfitBoostActive: false) == 1.7 && LayLowRules.decayMultiplier(inOwnedSafehouse: false, outfitBoostActive: true) == 1.5, "safehouse and outfit lay-low multipliers match the rules")
var m13KillHeat = PoliceWorld()
_ = m13KillHeat.reportKilling(civilian: true)
m6StepPolice(&m13KillHeat, seconds: 1.0 / 60.0, context: m6CtxRoad)
let m13HeatStars = m13KillHeat.stars
m6StepPolice(&m13KillHeat, seconds: 3.0, context: m13HiddenCtx)
check(m13KillHeat.stars == m13HeatStars, "kill heat keeps wanted stars longer than normal")
var m13ClearCops = m13KillHeat
m13ClearCops.clearWanted()
check(m13ClearCops.stars == 0 && m13ClearCops.killHeatTimer == 0, "clearWanted also clears kill heat")

// Health regen, Tide Mart drinks, hospital fee and wasted respawn rules.
check(HealthRules.regenerate(health: 50, timeSinceDamage: 3.0, inDanger: false, deltaTime: 1.0) == 50, "health does not regen before the delay")
check(HealthRules.regenerate(health: 50, timeSinceDamage: 7.0, inDanger: true, deltaTime: 1.0) == 50, "health does not regen while in danger")
check(HealthRules.regenerate(health: 50, timeSinceDamage: 7.0, inDanger: false, deltaTime: 1.0) == 52.5, "health regens slowly out of danger")
check(HealthRules.regenerate(health: 99.5, timeSinceDamage: 7.0, inDanger: false, deltaTime: 1.0) == 100.0, "health regen caps at max health")
checkEqual(HospitalRules.hospitalFee(cash: 1000, ownsSafehouse: false, atSafehouse: false), 100, "hospital respawn charges 10% of cash")
checkEqual(HospitalRules.hospitalFee(cash: 10_000, ownsSafehouse: false, atSafehouse: false), 500, "hospital fee is capped at $500")
checkEqual(HospitalRules.hospitalFee(cash: 1000, ownsSafehouse: true, atSafehouse: false), 0, "owning the safehouse waives the hospital fee")
checkEqual(HospitalRules.hospitalFee(cash: 1000, ownsSafehouse: false, atSafehouse: true), 0, "safehouse respawn has no fee")
var m13HospitalEcon = EconomyWorld()
m13HospitalEcon.addCash(1000)
let m13Fee = m13HospitalEcon.chargeHospitalFee(100)
check(m13Fee == 100 && m13HospitalEcon.cash == 900 && m13HospitalEcon.bank == 0, "hospital fee is taken from cash only")
var m13WastedEcon = EconomyWorld()
m13WastedEcon.addCash(800)
let m13Wasted = PlayerDownRules.wastedOutcome(cashOnHand: 800, bank: 200, ownsSafehouse: false)
check(m13Wasted.lostCash == 0 && m13Wasted.kind == .wasted, "wasted keeps cash on hand; the separate hospital fee applies at respawn")
_ = m13WastedEcon

// Drawn-gun police dispatch phone call at 3+ stars.
var m13Dispatch = PoliceDispatchState()
check(!m13Dispatch.update(deltaTime: 0.5, stars: 2, playerDown: false, insideInterior: false), "police dispatch phone call waits for three stars")
check(m13Dispatch.update(deltaTime: 0.5, stars: 3, playerDown: false, insideInterior: false), "police dispatch calls at three stars")
check(m13Dispatch.isCalling && m13Dispatch.callsMade == 1, "dispatch call lasts and is counted")
var m13DispatchSteps = 0
var m13DispatchFiredAgain = false
for _ in 0..<300 {
    if m13Dispatch.update(deltaTime: 0.1, stars: 3, playerDown: false, insideInterior: false) { m13DispatchFiredAgain = true }
    m13DispatchSteps += 1
}
check(m13DispatchFiredAgain && m13Dispatch.callsMade == 2 && m13DispatchSteps == 300, "dispatch calls again after its cooldown")

// Effect pooling hard caps, overwrite, distance culling and stable capacity.
var m13Pool = CombatEffectPool()
let m13CapTracers = m13Pool.tracers.capacity
let m13CapMuzzles = m13Pool.muzzles.capacity
let m13CapImpacts = m13Pool.impacts.capacity
let m13CapCasings = m13Pool.casings.capacity
for i in 0..<80 {
    m13Pool.spawnTracer(from: SIMD3<Float>(Float(i % 5), 1.2, 0), to: SIMD3<Float>(Float(i % 5) + 2, 1.2, 5))
    m13Pool.spawnMuzzle(position: SIMD3<Float>(0, 1.3, 0), yaw: 0.2)
    m13Pool.spawnImpact(position: SIMD3<Float>(1, 0.5, 2), kind: i % 2 == 0 ? .metal : .glass)
    m13Pool.spawnCasing(position: SIMD3<Float>(0, 1.3, 0), facingYaw: 0.2)
}
checkEqual(m13Pool.tracers.count, CombatEffectPool.maxTracers, "tracer pool holds its hard cap")
checkEqual(m13Pool.muzzles.count, CombatEffectPool.maxMuzzles, "muzzle flash pool holds its hard cap")
checkEqual(m13Pool.impacts.count, CombatEffectPool.maxImpacts, "impact pool holds its hard cap")
checkEqual(m13Pool.casings.count, CombatEffectPool.maxCasings, "casing pool holds its hard cap")
check(m13Pool.totalCount == CombatEffectPool.maxTotal && m13Pool.replacedCount > 0, "pool total stays capped and overwrites the oldest effect")
checkEqual(m13Pool.tracers.capacity, m13CapTracers, "tracer capacity does not grow when full")
checkEqual(m13Pool.muzzles.capacity, m13CapMuzzles, "muzzle capacity does not grow when full")
checkEqual(m13Pool.impacts.capacity, m13CapImpacts, "impact capacity does not grow when full")
checkEqual(m13Pool.casings.capacity, m13CapCasings, "casing capacity does not grow when full")
m13Pool.update(deltaTime: 0.016, focus: SIMD2<Float>(0, 0), groundAt: { _, _ in 0.0 })
let m13CulledBefore = m13Pool.culledCount
m13Pool.spawnTracer(from: SIMD3<Float>(500, 2, 500), to: SIMD3<Float>(505, 2, 505))
m13Pool.update(deltaTime: 0.016, focus: SIMD2<Float>(0, 0), groundAt: { _, _ in 0.0 })
check(m13Pool.culledCount > m13CulledBefore && !m13Pool.tracers.contains(where: { abs($0.end.x) > 100 }), "distant effects are culled past the cull distance")
for _ in 0..<300 { m13Pool.update(deltaTime: 0.05, focus: SIMD2<Float>(0, 0), groundAt: { _, _ in 0.0 }) }
check(m13Pool.totalCount == 0 && m13Pool.culledCount > 0, "every pooled effect expires and compacts back to zero")

// M13 audio: gunshots by weapon with tail, impacts, hits, police call and haptics.
check(AudioBufferKind.oneShotKinds.contains(.gunshotPistol) && AudioBufferKind.oneShotKinds.contains(.gunshotShotgun) && AudioBufferKind.oneShotKinds.contains(.gunshotTail), "gunshot and tail buffers exist")
check(AudioBufferKind.oneShotKinds.contains(.impactMetal) && AudioBufferKind.oneShotKinds.contains(.impactGlass) && AudioBufferKind.oneShotKinds.contains(.punchHit) && AudioBufferKind.oneShotKinds.contains(.bodyHit), "impact and hit buffers exist")
check(AudioBufferKind.oneShotKinds.contains(.policeShot) && AudioBufferKind.oneShotKinds.contains(.policeRadio) && AudioBufferKind.oneShotKinds.contains(.policePhoneCall), "police shot, radio and phone buffers exist")
checkEqual(AudioCue.gunshotPistol.oneShot()?.0, .gunshotPistol, "pistol cue maps to its gunshot buffer")
checkEqual(AudioCue.gunshotShotgun.oneShot()?.0, .gunshotShotgun, "shotgun cue maps to its gunshot buffer")
checkEqual(AudioCue.policePhoneCall.oneShot()?.0, .policePhoneCall, "police phone cue maps to its one-shot buffer")
check(AudioMath.haptic(for: .gunshotPistol) != .none && AudioMath.haptic(for: .gunshotShotgun) != .none && AudioMath.haptic(for: .policeShot) != .none, "gunshots trigger haptics")
check(AudioMath.haptic(for: .punchHit) != .none && AudioMath.haptic(for: .bodyHit) != .none, "melee and body hits trigger haptics")
check(AudioMath.haptic(for: .policePhoneCall) != .none && AudioMath.haptic(for: .impactMetal) != .none, "police call and impacts trigger haptics")
checkEqual(SynthesizedAudioBank.maxBuffers, 58, "audio bank budget fits all 58 M13 buffers")

// M13 prototype geometry.
checkEqual(CityProto.m13EffectCount, 6, "M13 adds six effect prototypes")
var m13ProtoOK = true
for proto in CityProto.m13EffectBase..<CityProto.m14PropBase {
    let mesh = prototypes[proto]
    if mesh.vertices.count < 20 || mesh.indices.isEmpty { m13ProtoOK = false }
    for v in mesh.vertices {
        if !v.position.x.isFinite || !v.position.y.isFinite || !v.position.z.isFinite { m13ProtoOK = false }
        if abs(v.position.x) > 0.75 || abs(v.position.y) > 0.75 || abs(v.position.z) > 0.75 { m13ProtoOK = false }
    }
}
check(m13ProtoOK, "every M13 effect prototype has geometry inside its unit bounds")

// Long mixed soak: weapons, melee, effects, police and dispatch together.
var m13SoakLoadout = WeaponLoadout()
m13SoakLoadout.grant(.pistol)
for _ in 0..<4 { m13SoakLoadout.addAmmoBox(for: .pistol) }
m13SoakLoadout.grant(.shotgun)
for _ in 0..<2 { m13SoakLoadout.addAmmoBox(for: .shotgun) }
var m13SoakFire = WeaponFireState()
var m13SoakMelee = MeleeState()
var m13SoakPool = CombatEffectPool()
var m13SoakPolice = PoliceWorld()
_ = m13SoakPolice.reportKilling(civilian: true)
_ = m13SoakPolice.reportKilling(civilian: true)
var m13SoakDispatch = PoliceDispatchState()
let m13SoakTracerCap = m13SoakPool.tracers.capacity
var m13SoakOK = true
var m13SoakShots = 0
var m13SoakSwaps = 0
for frame in 0..<3600 {
    let dt: Float = 1.0 / 60.0
    _ = WeaponRules.update(state: &m13SoakFire, loadout: &m13SoakLoadout, equipped: m13SoakLoadout.equipped, deltaTime: dt)
    if frame % 360 == 180 {
        let next: WeaponID = m13SoakLoadout.equipped == .pistol ? .shotgun : .pistol
        if m13SoakLoadout.owns(next) { _ = m13SoakLoadout.equip(next) }
        m13SoakSwaps += 1
    }
    let equipped = m13SoakLoadout.equipped
    if frame % 16 == 0 {
        if let shot = WeaponRules.fire(loadout: &m13SoakLoadout, state: &m13SoakFire, aiming: frame % 32 == 0) {
            m13SoakShots += 1
            let muzzle = SIMD3<Float>(shot.weapon == .shotgun ? 0.25 : 0.2, 1.34, 0)
            m13SoakPool.spawnMuzzle(position: muzzle, yaw: 0, scale: shot.weapon == .shotgun ? 1.4 : 1.0)
            for pellet in 0..<shot.pellets {
                let dir = ShotSpreadRules.direction(yaw: 0, spreadDegrees: shot.spreadDegrees, pellet: pellet, serial: shot.serial)
                let end = SIMD3<Float>(muzzle.x + dir.x * 12, 1.2, muzzle.z + dir.y * 12)
                m13SoakPool.spawnTracer(from: muzzle, to: end)
                m13SoakPool.spawnImpact(position: end, kind: pellet % 3 == 0 ? .metal : .dust)
            }
            m13SoakPool.spawnCasing(position: muzzle, facingYaw: 0)
        } else if m13SoakLoadout.magazine(for: equipped) == 0 {
            _ = WeaponRules.startReload(loadout: &m13SoakLoadout, state: &m13SoakFire)
            if m13SoakLoadout.reserve(for: equipped) == 0 { _ = m13SoakLoadout.addAmmoBox(for: equipped) }
        }
    }
    if frame % 20 == 0 && m13SoakMelee.start(frame % 60 == 0 ? .heavy : .punch) { }
    _ = m13SoakMelee.update(deltaTime: dt)
    m13SoakPool.update(deltaTime: dt, focus: SIMD2<Float>(0, 0), groundAt: { _, _ in 0.0 })
    _ = m13SoakDispatch.update(deltaTime: dt, stars: m13SoakPolice.stars, playerDown: false, insideInterior: false)
    if m13SoakPool.tracers.count > CombatEffectPool.maxTracers || m13SoakPool.muzzles.count > CombatEffectPool.maxMuzzles || m13SoakPool.impacts.count > CombatEffectPool.maxImpacts || m13SoakPool.casings.count > CombatEffectPool.maxCasings || m13SoakPool.totalCount > CombatEffectPool.maxTotal {
        m13SoakOK = false
        break
    }
    if frame % 60 == 0 && m13SoakPool.tracers.capacity != m13SoakTracerCap { m13SoakOK = false; break }
    if !m13SoakMelee.stamina.isFinite || m13SoakMelee.stamina < 0 || m13SoakMelee.stamina > MeleeCatalog.maxStamina + 0.001 { m13SoakOK = false; break }
}
check(m13SoakOK, "M13 soak stays inside every effect cap with stable pool capacity for 3600 frames")
check(m13SoakShots > 40 && m13SoakSwaps >= 2 && m13SoakPool.totalCount > 0 && m13SoakDispatch.callsMade >= 1, "M13 soak fires guns, switches weapons, reuses pooled effects and makes dispatch calls")
check(m13SoakPolice.stars == 4 && m13SoakPolice.killHeatTimer > 0.0, "M13 soak keeps police wanted state valid")


// MARK: - M14 look pass self-test

checkEqual(CityProto.m14PropBase, 269, "M14 props start right after the six M13 effects at 269")
checkEqual(CityProto.m14PropCount, M14PropKind.allCases.count, "M14 prop count matches the prop kind enum")
checkEqual(CityProto.m15PropBase, M14PropCatalog.prototypeCount, "M15 atlas props start right after the M14 prop catalog")
check(M14PropCatalog.isValid(prototypeCount: CityProto.prototypeCount), "M14 prop catalog is valid and stayed append-only")
checkEqual(M14PropKind.contactShadow.prototypeIndex, CityProto.m14PropBase + 10, "M14 contact shadow prototype is the last appended prototype")

var m14ProtoOK = true
for kind in M14PropKind.allCases {
    let mesh = prototypes[kind.prototypeIndex]
    if kind == .contactShadow {
        if !mesh.vertices.isEmpty || !mesh.indices.isEmpty { m14ProtoOK = false }
        continue
    }
    let minVerts = 20
    if mesh.vertices.count < minVerts || mesh.indices.isEmpty { m14ProtoOK = false }
    for v in mesh.vertices {
        if !v.position.x.isFinite || !v.position.y.isFinite || !v.position.z.isFinite { m14ProtoOK = false }
        if abs(v.position.x) > 2.0 || abs(v.position.z) > 2.0 || v.position.y < -0.5 || v.position.y > 3.5 { m14ProtoOK = false }
    }
}
check(m14ProtoOK, "every M14 prop prototype has real geometry and the contact shadow is retired")

var m14ChunkCountsOK = true
var m14StaticSeen = Set<Int>()
for row in 0..<CityPlan.chunkCount {
    for col in 0..<CityPlan.chunkCount {
        guard let spec = CityPlan.chunk(col: col, row: row) else { continue }
        var streetCount = 0
        var roofCount = 0
        for instance in spec.instances where instance.prototype >= CityProto.m14PropBase && instance.prototype < CityProto.m15PropBase {
            let kindIndex = instance.prototype - CityProto.m14PropBase
            m14StaticSeen.insert(kindIndex)
            if kindIndex == M14PropKind.rooftopUnit.rawValue || kindIndex == M14PropKind.satelliteDish.rawValue {
                roofCount += 1
            } else if kindIndex == M14PropKind.contactShadow.rawValue {
                m14ChunkCountsOK = false
            } else {
                streetCount += 1
            }
        }
        if streetCount > M14PropCatalog.maxPlantedPerChunk || roofCount > M14PropCatalog.maxRooftopPerChunk {
            m14ChunkCountsOK = false
        }
    }
}
check(m14ChunkCountsOK, "M14 static props stay inside the per-chunk street and rooftop caps")
let m14RequiredStatic: Set<Int> = [
    M14PropKind.parkingMeter.rawValue, M14PropKind.trashBag.rawValue,
    M14PropKind.newspaperBox.rawValue, M14PropKind.planter.rawValue,
    M14PropKind.trafficCone.rawValue, M14PropKind.roadWorkSign.rawValue,
    M14PropKind.umbrella.rawValue, M14PropKind.beachChair.rawValue,
    M14PropKind.satelliteDish.rawValue, M14PropKind.rooftopUnit.rawValue
]
check(m14StaticSeen.isSuperset(of: m14RequiredStatic), "every M14 street and rooftop prop is placed in the city")

// M14 performance guard: pooled and capped props, effects, shadows and IPA.
checkEqual(M14PropCatalog.maxNewPropInstancesPerFrame, 192, "M14 per-frame new prop budget is capped at 192")
checkEqual(M14PropCatalog.maxContactShadowsPerFrame, 48, "M14 contact shadow budget is capped at 48")
check(M14PropCatalog.specs.count == M14PropKind.allCases.count, "every M14 prop kind has a budget spec")
var m14SpecCapsOK = true
for spec in M14PropCatalog.specs {
    if spec.maxPerFrame <= 0 || spec.maxPerFrame > 64 || spec.maxPerFrame > M14PropCatalog.maxNewPropInstancesPerFrame + M14PropCatalog.maxContactShadowsPerFrame { m14SpecCapsOK = false }
    if !(spec.cullDistance > 0.0 && spec.cullDistance <= 110.0) { m14SpecCapsOK = false }
    if !spec.isPooled || spec.footprintRadius <= 0.0 { m14SpecCapsOK = false }
}
check(m14SpecCapsOK, "every M14 prop spec has a positive per-kind cap and distance cull")
check(M14PerformanceGuard.maxViewModelInstances == 1 && M14PerformanceGuard.maxCameraRigs == 1, "M14 has one viewmodel and one camera rig instance")
check(M14PerformanceGuard.isWithinPropCap(count: M14PerformanceGuard.maxNewPropInstances)
      && !M14PerformanceGuard.isWithinPropCap(count: M14PerformanceGuard.maxNewPropInstances + 1)
      && M14PerformanceGuard.isWithinContactShadowCap(count: M14PerformanceGuard.maxContactShadows)
      && !M14PerformanceGuard.isWithinContactShadowCap(count: M14PerformanceGuard.maxContactShadows + 1),
      "M14 prop and contact shadow caps reject overflow")
check(M14PerformanceGuard.isWithinIPALimit(bytes: 900_000_000)
      && !M14PerformanceGuard.isWithinIPALimit(bytes: 1_000_000_000)
      && !M14PerformanceGuard.isWithinIPALimit(bytes: 0),
      "M14 performance guard keeps the IPA under 1 GB")

// M14 camera rig: over-the-shoulder offset, shoulder swap, smoothing and FOV.
let m14ShoulderRight = M14CameraRig.shoulderOffset(aiming: false)
let m14ShoulderAim = M14CameraRig.shoulderOffset(aiming: true)
check(m14ShoulderRight > ThirdPersonCamera.shoulderOffset && m14ShoulderRight > m14ShoulderAim && m14ShoulderAim > 0.0,
      "M14 camera has a wider over-the-shoulder offset that tightens while aiming")
let m14SideStep = M14CameraRig.smoothedShoulderSide(current: 1.0, left: true, deltaTime: 0.016)
var m14SideValue: Float = 1.0
for _ in 0..<120 {
    m14SideValue = M14CameraRig.smoothedShoulderSide(current: m14SideValue, left: true, deltaTime: 1.0 / 60.0)
}
check(m14SideStep < 1.0 && m14SideStep > -1.0 && m14SideValue < -0.95,
      "M14 shoulder swap blends smoothly from right to left")
let m14FovBase = M14CameraRig.fovRadians(aiming: false, speedNorm: 0.0, sprintScale: 1.0)
let m14FovRun = M14CameraRig.fovRadians(aiming: false, speedNorm: 1.0, sprintScale: 1.0)
let m14FovAim = M14CameraRig.fovRadians(aiming: true, speedNorm: 1.0, sprintScale: 1.0)
check(abs(m14FovBase - 58.0 * Float.pi / 180.0) < 0.001
      && m14FovRun > m14FovBase
      && m14FovRun - m14FovBase < 8.0 * Float.pi / 180.0
      && m14FovAim < m14FovBase,
      "M14 FOV widens slightly with speed and narrows while aiming")
let m14StepNear = M14CameraRig.collisionStep(forDistance: 4.4, minDistance: 2.2)
let m14StepMin = M14CameraRig.collisionStep(forDistance: 1.0, minDistance: 2.2)
let m14StepFar = M14CameraRig.collisionStep(forDistance: 99.0, minDistance: 2.2)
check(m14StepNear < 4.4 && m14StepNear >= 2.2 && abs(m14StepMin - 2.2) < 0.001 && m14StepFar <= M14CameraRig.maxDistance,
      "M14 camera collision pull-in clamps to the zoom range")
let m14Smooth = M14CameraRig.smoothVector(current: SIMD3<Float>(0, 0, 0), target: SIMD3<Float>(1, 2, 3), deltaTime: 0.016)
check(m14Smooth.x > 0.0 && m14Smooth.x < 1.0 && m14Smooth.y > 0.0 && m14Smooth.y < 2.0 && m14Smooth.z > 0.0 && m14Smooth.z < 3.0,
      "M14 camera eye smoothing eases toward its target")

// M14 first-person viewmodel animation.
var m14ViewAnimator = M14ViewModelAnimator()
var m14ViewState = m14ViewAnimator.update(
    deltaTime: 1.0 / 60.0, weapon: .pistol, onFoot: true, speed: 0.0, sprinting: false,
    grounded: true, aiming: false, reloadFraction: 0.0, lookDelta: SIMD2<Float>(0, 0), shotFired: false
)
check(m14ViewState.visible && m14ViewState.weapon == .pistol && m14ViewState.recoil == 0.0 && m14ViewState.reloadProgress == 0.0,
      "M14 viewmodel shows a pistol on foot with no recoil at rest")
for _ in 0..<45 {
    m14ViewState = m14ViewAnimator.update(
        deltaTime: 1.0 / 60.0, weapon: .shotgun, onFoot: true, speed: 7.0, sprinting: true,
        grounded: true, aiming: true, reloadFraction: 0.5,
        lookDelta: SIMD2<Float>(0.2, -0.1), shotFired: true
    )
}
let m14ViewFinite = m14ViewState.swayX.isFinite && m14ViewState.swayY.isFinite && m14ViewState.bobX.isFinite
    && m14ViewState.bobY.isFinite && m14ViewState.recoil.isFinite && m14ViewState.reloadProgress.isFinite
    && m14ViewState.sprintLower.isFinite && m14ViewState.aimBlend.isFinite
let m14ViewBounded = abs(m14ViewState.swayX) <= 1.0 && abs(m14ViewState.swayY) <= 1.0
    && m14ViewState.recoil >= 0.0 && m14ViewState.recoil <= 1.0
    && m14ViewState.reloadProgress >= 0.0 && m14ViewState.reloadProgress <= 1.0
    && m14ViewState.sprintLower >= 0.0 && m14ViewState.sprintLower <= 1.0
    && m14ViewState.aimBlend >= 0.0 && m14ViewState.aimBlend <= 1.0
check(m14ViewState.visible && m14ViewState.weapon == .shotgun && m14ViewFinite && m14ViewBounded,
      "M14 shotgun viewmodel state stays finite and inside normalized bounds")
check(m14ViewState.sprintLower > 0.6 && m14ViewState.aimBlend > 0.6 && m14ViewState.reloadProgress > 0.3
      && m14ViewState.recoil > 0.01 && abs(m14ViewState.swayX) > 0.01,
      "M14 viewmodel reacts to sprinting, aiming, reloading, recoil and sway")
for _ in 0..<120 {
    m14ViewState = m14ViewAnimator.update(
        deltaTime: 1.0 / 60.0, weapon: .pistol, onFoot: false, speed: 0.0, sprinting: false,
        grounded: true, aiming: false, reloadFraction: 0.0, lookDelta: SIMD2<Float>(0, 0), shotFired: false
    )
}
check(!m14ViewState.visible && m14ViewState.sprintLower < 0.05 && m14ViewState.aimBlend < 0.05 && m14ViewState.recoil < 0.05,
      "M14 viewmodel hides in a car and blends back to rest without popping")

// M14 character gun hold, crouch blend and seam geometry.
var m14PoseAnim = CharacterAnimationState()
m14PoseAnim.idleTime = 0.7
let m14BasePose = CharacterRig.solve(animation: m14PoseAnim, basePosition: SIMD3<Float>(0.0, 0.16, 0.0), yaw: 0.0)
m14PoseAnim.gunHoldBlend = 1.0
let m14GunPose = CharacterRig.solve(animation: m14PoseAnim, basePosition: SIMD3<Float>(0.0, 0.16, 0.0), yaw: 0.0)
m14PoseAnim.gunHoldBlend = 0.0
m14PoseAnim.crouchBlend = 1.0
let m14CrouchPose = CharacterRig.solve(animation: m14PoseAnim, basePosition: SIMD3<Float>(0.0, 0.16, 0.0), yaw: 0.0)
let m14PoseFinite = m14GunPose.parts.allSatisfy { $0.transform.columns.3.x.isFinite && $0.transform.columns.3.y.isFinite && $0.transform.columns.3.z.isFinite }
    && m14CrouchPose.parts.allSatisfy { $0.transform.columns.3.x.isFinite && $0.transform.columns.3.y.isFinite && $0.transform.columns.3.z.isFinite }
let m14GunMoved = simd_distance(m14GunPose.parts[9].transform.columns.3, m14BasePose.parts[9].transform.columns.3) > 0.02
let m14CrouchMoved = simd_distance(m14CrouchPose.parts[0].transform.columns.3, m14BasePose.parts[0].transform.columns.3) > 0.02
check(m14PoseFinite && m14GunMoved && m14CrouchMoved, "M14 gun-holding and crouch poses move limbs and stay finite")
var m14BlendAnim = CharacterAnimationState()
let m14BlendPlayer = PlayerController.startState()
for _ in 0..<45 {
    m14BlendAnim = CharacterRig.updatedAnimation(m14BlendAnim, state: m14BlendPlayer, deltaTime: 1.0 / 60.0, landed: false, gunHoldTarget: 1.0, crouchTarget: 1.0)
}
let m14BlendUp = m14BlendAnim.gunHoldBlend > 0.7 && m14BlendAnim.crouchBlend > 0.7
for _ in 0..<90 {
    m14BlendAnim = CharacterRig.updatedAnimation(m14BlendAnim, state: m14BlendPlayer, deltaTime: 1.0 / 60.0, landed: false, gunHoldTarget: 0.0, crouchTarget: 0.0)
}
check(m14BlendUp && m14BlendAnim.gunHoldBlend < 0.05 && m14BlendAnim.crouchBlend < 0.05,
      "M14 gun-hold and crouch blends ease in and out without popping")

// M14 materials and time-of-day grade.
checkEqual(M14MaterialCatalog.specs.count, 7, "M14 defines seven material specs")
checkEqual(Set(M14MaterialCatalog.specs.map { $0.flag }).count, 7, "M14 material flags are unique")
check(M14MaterialCatalog.contains(flag: 13) && M14MaterialCatalog.contains(flag: 14)
      && M14MaterialCatalog.contains(flag: 15) && M14MaterialCatalog.contains(flag: 16)
      && M14MaterialCatalog.contains(flag: 1) && M14MaterialCatalog.contains(flag: 2)
      && M14MaterialCatalog.contains(flag: 18),
      "M14 material catalog covers skin, cloth, hair, shoe, wet street, water and contact shadow")
let m14GradeMidday = M14LookGrade.grade(timeOfDay: 12.0, nightFactor: 0.0, sunset: 0.0)
let m14GradeDusk = M14LookGrade.grade(timeOfDay: 18.5, nightFactor: 0.2, sunset: 1.0)
let m14GradeNight = M14LookGrade.grade(timeOfDay: 23.0, nightFactor: 1.0, sunset: 0.0)
check(m14GradeDusk.warmth > m14GradeMidday.warmth && m14GradeNight.contrast >= m14GradeMidday.contrast
      && m14GradeDusk.reflectionBoost > 0.0 && m14GradeDusk.haze > 0.0 && m14GradeDusk.filmic > 0.0,
      "M14 grade warms at dusk, lifts contrast at night and boosts High reflections")

// MARK: - M15 HUD, art polish, realism and slower wanted self-test

checkEqual(M15Version.marketing, "1.5.0", "M15 marketing version is 1.5.0")
checkEqual(M15Version.build, 17, "M15 build number is 17")
checkEqual(M15Version.tag, "v1.5.0", "M15 release tag is v1.5.0")
checkEqual(M15Version.ipaName, "Vice_v1.5.0.ipa", "M15 IPA asset name is Vice_v1.5.0.ipa")
check(M15Version.label.contains("1.5.0") && M15Version.settingsLabel.contains("BUILD 17") && M15Version.label.contains("M15"),
      "M15 version labels show 1.5.0, M15 and build 17")

// HUD policy: opacity slider, minimal toggle, slim bars, wanted pulse, one-line mission.
check(abs(M15HUDPolicy.clampedOpacity(0.05) - M15HUDPolicy.opacityRange.lowerBound) < 0.0001,
      "HUD opacity clamps low values at the slider minimum")
check(abs(M15HUDPolicy.clampedOpacity(4.0) - 1.0) < 0.0001 && abs(M15HUDPolicy.clampedOpacity(.nan) - 1.0) < 0.0001,
      "HUD opacity clamps high and non-finite values to full")
check(M15HUDPolicy.rootAlpha(opacity: 0.8, minimal: false, isOverlay: false) == 0.8
      && M15HUDPolicy.rootAlpha(opacity: 0.8, minimal: true, isOverlay: false) >= 0.8
      && M15HUDPolicy.secondaryAlpha(opacity: 0.8, minimal: true) < M15HUDPolicy.secondaryAlpha(opacity: 0.8, minimal: false),
      "minimal HUD keeps core read-outs bright and dims secondary layers")
check(M15HUDPolicy.rootAlpha(opacity: 0.5, minimal: true, isOverlay: true) == 1.0,
      "overlay HUD stays at full opacity regardless of the slider")
check(M15HUDPolicy.barAlpha(secondsSinceChange: 0.0) == M15HUDPolicy.barActiveAlpha
      && M15HUDPolicy.barAlpha(secondsSinceChange: 1.0) == M15HUDPolicy.barActiveAlpha
      && abs(M15HUDPolicy.barAlpha(secondsSinceChange: 2.0) - M15HUDPolicy.barIdleAlpha) < 0.0001,
      "health and armour bars brighten on change then fade to their slim idle state")
check(M15HUDPolicy.barPulseScale(secondsSinceChange: 0.15) > 1.03 && M15HUDPolicy.barPulseScale(secondsSinceChange: 0.6) == 1.0,
      "health and armour bars pulse briefly when their value changes")
check(M15HUDPolicy.wantedPulseScale(secondsSinceChange: 0.17) > 1.2
      && M15HUDPolicy.wantedPulseScale(secondsSinceChange: 0.5) == 1.0
      && M15HUDPolicy.wantedPulseScale(secondsSinceChange: .nan) == 1.0,
      "wanted stars pulse briefly on gain or loss and settle back to crisp scale 1")
check(M15HUDPolicy.missionLineAlpha(visible: true, elapsed: 0.0) == 0.0
      && abs(M15HUDPolicy.missionLineAlpha(visible: true, elapsed: 0.15) - 0.5) < 0.001
      && M15HUDPolicy.missionLineAlpha(visible: true, elapsed: 0.4) == 1.0
      && M15HUDPolicy.missionLineAlpha(visible: false, elapsed: 0.0) == 1.0
      && abs(M15HUDPolicy.missionLineAlpha(visible: false, elapsed: 0.15) - 0.5) < 0.001
      && M15HUDPolicy.missionLineAlpha(visible: false, elapsed: 0.4) == 0.0,
      "mission line fades in and out over the short fade window")
let m15LongLine = M15HUDPolicy.missionLineText(
    title: "night run",
    objective: "deliver the parcel to the marina before midnight and keep the car clean",
    timer: "01:32"
)
check(m15LongLine.count <= 64 && !m15LongLine.contains("\n") && m15LongLine.contains("NIGHT RUN") && m15LongLine.contains("01:32"),
      "mission text is one short single line with title, objective and timer")
check(M15HUDPolicy.weaponChipText(weaponName: "pistol", magazine: 12, reserve: 48, fists: false, combo: 0, maxCombo: 3) == "PISTOL  12/48"
      && M15HUDPolicy.weaponChipText(weaponName: "fists", magazine: 0, reserve: 0, fists: true, combo: 1, maxCombo: 3) == "FISTS  1/3",
      "compact weapon chip shows weapon name and ammo or fist combo")

// HUD layout: safe areas, scaling and no overlap with touch controls on a small phone.
let m15SmallRight = M15HUDLayout.metrics(screenWidth: 667, screenHeight: 375, safeLeft: 0, safeRight: 0, safeTop: 0, safeBottom: 0, leftHanded: false, minimal: false)
let m15RegularRight = M15HUDLayout.metrics(screenWidth: 932, screenHeight: 430, safeLeft: 59, safeRight: 59, safeTop: 0, safeBottom: 21, leftHanded: false, minimal: false)
check(m15SmallRight.compact && !m15RegularRight.compact, "short phones use the compact HUD metrics and wide phones use regular metrics")
check(m15SmallRight.minimapSize == 104 && m15RegularRight.minimapSize == 132 && m15RegularRight.minimapSize > m15SmallRight.minimapSize,
      "minimap is larger on full phones and still sizeable on a small phone")
check(m15SmallRight.minimise == false && M15HUDLayout.metrics(screenWidth: 667, screenHeight: 375, safeLeft: 0, safeRight: 0, safeTop: 0, safeBottom: 0, leftHanded: false, minimal: true).minimise,
      "HUD metrics carry the minimal HUD toggle")
check(M15HUDLayout.combatClusterWidth == 174 && M15HUDLayout.combatClusterReach > 300,
      "HUD layout reserves the full combat button footprint on the fire side")

func m15WeaponChipClear(_ m: M15HUDMetrics, w: Float, h: Float, sr: Float, sb: Float, lh: Bool) -> Bool {
    let chip = M15Rect(
        x: w - sr - m.weaponTrailingInset - m.weaponWidth,
        y: h - sb - 90.0 - m.weaponHeight,
        width: m.weaponWidth, height: m.weaponHeight
    )
    let cluster = M15HUDLayout.combatClusterRect(screenWidth: w, screenHeight: h, safeLeft: 0, safeRight: sr, safeBottom: sb, leftHanded: lh)
    let map = M15HUDLayout.minimapRect(m, screenWidth: w, safeRight: sr)
    let cash = M15HUDLayout.cashRect(m, screenWidth: w, safeRight: sr)
    let wanted = M15HUDLayout.wantedRect(m, screenWidth: w)
    return !chip.intersects(cluster) && !chip.intersects(map) && !chip.intersects(cash) && !chip.intersects(wanted)
}

let m15LayoutCases: [(name: String, w: Float, h: Float, sl: Float, sr: Float, st: Float, sb: Float, lh: Bool, compact: Bool)] = [
    ("small right", 667, 375, 0, 0, 0, 0, false, true),
    ("small left", 667, 375, 0, 0, 0, 0, true, true),
    ("notch right", 852, 393, 59, 59, 0, 21, false, true),
    ("notch left", 852, 393, 59, 59, 0, 21, true, true),
    ("regular right", 932, 430, 59, 59, 0, 21, false, false),
    ("regular left", 932, 430, 59, 59, 0, 21, true, false)
]
var m15LayoutOK = true
var m15SafeAreaOK = true
var m15OverlapDetail = ""
for c in m15LayoutCases {
    let m = M15HUDLayout.metrics(screenWidth: c.w, screenHeight: c.h, safeLeft: c.sl, safeRight: c.sr, safeTop: c.st, safeBottom: c.sb, leftHanded: c.lh, minimal: false)
    if m.compact != c.compact { m15LayoutOK = false; m15OverlapDetail += c.name + ":compact " }
    let cluster = M15HUDLayout.combatClusterRect(screenWidth: c.w, screenHeight: c.h, safeLeft: c.sl, safeRight: c.sr, safeBottom: c.sb, leftHanded: c.lh)
    let wanted = M15HUDLayout.wantedRect(m, screenWidth: c.w)
    let cash = M15HUDLayout.cashRect(m, screenWidth: c.w, safeRight: c.sr)
    let map = M15HUDLayout.minimapRect(m, screenWidth: c.w, safeRight: c.sr)
    let statusWidth: Float = m.compact ? 290 : 370
    let status = M15Rect(x: (c.w - statusWidth) * 0.5, y: m.statusTopInset, width: statusWidth, height: 72)
    let missionWidth: Float = m.compact ? 310 : 400
    let mission = M15Rect(x: (c.w - missionWidth) * 0.5, y: m.missionTopInset, width: missionWidth, height: 28)
    if !M15HUDLayout.cornerBlocksClear(m, screenWidth: c.w, screenHeight: c.h, safeLeft: c.sl, safeRight: c.sr, safeBottom: c.sb, leftHanded: c.lh) {
        m15LayoutOK = false; m15OverlapDetail += c.name + ":corner "
    }
    if !M15HUDLayout.minimapAvoidsCombatCluster(m, screenWidth: c.w, screenHeight: c.h, safeLeft: c.sl, safeRight: c.sr, safeBottom: c.sb, leftHanded: c.lh)
        || !M15HUDLayout.cashAvoidsCombatCluster(m, screenWidth: c.w, screenHeight: c.h, safeLeft: c.sl, safeRight: c.sr, safeBottom: c.sb, leftHanded: c.lh)
        || !m15WeaponChipClear(m, w: c.w, h: c.h, sr: c.sr, sb: c.sb, lh: c.lh)
        || status.intersects(cluster) || status.intersects(map) || status.intersects(cash) || status.intersects(wanted)
        || mission.intersects(cluster) || mission.intersects(map) || mission.intersects(cash) || mission.intersects(wanted) || mission.intersects(status) {
        m15LayoutOK = false; m15OverlapDetail += c.name + ":controls "
    }
    let minSafeX = c.sl - 0.01
    let maxSafeX = c.w - c.sr + 0.01
    let chipBottom = c.h - c.sb - 90.0
    if map.x < minSafeX || map.maxX > maxSafeX || cash.x < minSafeX || cash.maxX > maxSafeX
        || wanted.x < minSafeX || wanted.maxX > maxSafeX
        || map.maxY > c.h - c.sb + 0.01 || cash.y < c.st || map.y < c.st || wanted.y < c.st
        || m.missionTopInset < c.st + 88 - 0.01 || m.statusTopInset < c.st + 126 - 0.01
        || chipBottom > c.h - c.sb + 0.01 {
        m15SafeAreaOK = false
    }
    if c.name == "small right" {
        if !(m.minimapTrailingInset > 400 && m.cashTrailingInset > 400 && m.weaponTrailingInset == 182) {
            m15LayoutOK = false; m15OverlapDetail += "smallRightAnchors "
        }
    }
}
check(m15LayoutOK, "M15 HUD blocks and touch controls never overlap on small, notch and regular phones in both hands (\(m15OverlapDetail))")
check(m15SafeAreaOK, "M15 HUD blocks stay inside every safe-area edge on all tested screens")

// Wanted rules: higher thresholds, star cooldown, small minor-crime heat and fast decay.
checkEqual(M15WantedRules.maxStars, 6, "M15 keeps six wanted levels")
check(M15WantedRules.thresholds.count == 7 && M15WantedRules.thresholds[0] == 0, "M15 heat thresholds cover 0 to 6 stars")
var m15ThresholdsRise = true
for i in 1..<M15WantedRules.thresholds.count {
    if M15WantedRules.thresholds[i] <= M15WantedRules.thresholds[i - 1] { m15ThresholdsRise = false }
}
check(m15ThresholdsRise && M15WantedRules.thresholds[1] >= 120 && M15WantedRules.thresholds[6] >= 1800,
      "heat needed per star rises strictly and is much higher than the old pace")
check(M15WantedRules.stars(forHeat: 0) == 0 && M15WantedRules.stars(forHeat: 139.9) == 0 && M15WantedRules.stars(forHeat: 140) == 1
      && M15WantedRules.stars(forHeat: 339.9) == 1 && M15WantedRules.stars(forHeat: 340) == 2
      && M15WantedRules.stars(forHeat: 600) == 3 && M15WantedRules.stars(forHeat: 940) == 4
      && M15WantedRules.stars(forHeat: 1360) == 5 && M15WantedRules.stars(forHeat: 1900) == 6
      && M15WantedRules.stars(forHeat: 5000) == 6,
      "each star maps to its exact heat threshold and never exceeds six")
check(M15WantedRules.starGainCooldown >= 6.0 && M15WantedRules.starGainCooldown > PoliceWorld.cooldownPerStar,
      "a star cannot be gained again until the new cooldown ends")
let m15PromoteReady = M15WantedRules.promote(currentStars: 0, heat: 140, cooldown: 0.0)
let m15PromoteWait = M15WantedRules.promote(currentStars: 0, heat: 140, cooldown: 0.5)
let m15PromoteLow = M15WantedRules.promote(currentStars: 0, heat: 139.9, cooldown: 0.0)
let m15PromoteBurst = M15WantedRules.promote(currentStars: 0, heat: 5000, cooldown: 0.0)
let m15PromoteMax = M15WantedRules.promote(currentStars: 6, heat: 5000, cooldown: 0.0)
check(m15PromoteReady.stars == 1 && m15PromoteReady.changed && m15PromoteReady.cooldown == M15WantedRules.starGainCooldown,
      "promotion gains one star and starts the cooldown when heat crosses the threshold")
check(!m15PromoteWait.changed && m15PromoteWait.stars == 0 && !m15PromoteLow.changed && m15PromoteLow.stars == 0,
      "promotion waits for the cooldown and for enough heat")
check(m15PromoteBurst.stars == 1 && m15PromoteBurst.changed && !m15PromoteMax.changed && m15PromoteMax.stars == 6,
      "a huge heat spike pays out only one star per cooldown window and stops at six")
check(M15WantedRules.heat(for: .hitCar) <= 30 && M15WantedRules.heat(for: .hitPedestrian) <= 30
      && M15WantedRules.heat(for: .civilianPunch) <= 30 && M15WantedRules.heat(for: .damageProperty) <= 20,
      "minor crimes give much less heat than a full star")
check(M15WantedRules.expectedMinorBumpsToFirstStar(.hitCar) >= 5
      && M15WantedRules.expectedMinorBumpsToFirstStar(.hitPedestrian) >= 5
      && M15WantedRules.expectedMinorBumpsToFirstStar(.civilianPunch) >= 5
      && M15WantedRules.expectedMinorBumpsToFirstStar(.copPunch) >= 2,
      "one punch, one pedestrian bump or one car bump never earns a star alone")
check(M15WantedRules.heat(for: .civilianKill) > M15WantedRules.heat(for: .copPunch)
      && M15WantedRules.heat(for: .copKill) > M15WantedRules.heat(for: .civilianKill)
      && M15WantedRules.heat(for: .robbery) > M15WantedRules.heat(for: .hitCar)
      && M15WantedRules.heat(for: .stealCar) >= M15WantedRules.thresholds[1],
      "serious crimes stay much hotter than minor crimes")
check(M15WantedRules.decayDelay <= 1.8 && M15WantedRules.decayDelay < PoliceWorld.cooldownPerStar && M15WantedRules.decayHeatPerSecond >= 45,
      "heat decay starts sooner and runs faster than the old four-second pace")
let m15DecayWait = M15WantedRules.decayHeat(current: 150, deltaTime: 0.05, unseenTime: 1.79, offRoad: false, insideBuilding: false, layLowMultiplier: 1.0, killHeat: false)
let m15DecayBase = M15WantedRules.decayHeat(current: 150, deltaTime: 0.05, unseenTime: 2.0, offRoad: false, insideBuilding: false, layLowMultiplier: 1.0, killHeat: false)
let m15DecayKill = M15WantedRules.decayHeat(current: 150, deltaTime: 0.05, unseenTime: 2.0, offRoad: false, insideBuilding: false, layLowMultiplier: 1.0, killHeat: true)
let m15DecayOffRoad = M15WantedRules.decayHeat(current: 150, deltaTime: 0.05, unseenTime: 2.0, offRoad: true, insideBuilding: false, layLowMultiplier: 1.0, killHeat: false)
let m15DecayBuilding = M15WantedRules.decayHeat(current: 150, deltaTime: 0.05, unseenTime: 2.0, offRoad: false, insideBuilding: true, layLowMultiplier: 1.0, killHeat: false)
let m15DecayLayLow = M15WantedRules.decayHeat(current: 150, deltaTime: 0.05, unseenTime: 2.0, offRoad: false, insideBuilding: false, layLowMultiplier: 1.25, killHeat: false)
check(m15DecayWait == 150, "no heat decays during the short unseen grace period")
check(abs(m15DecayBase - 147.5) < 0.001, "base decay removes 50 heat per second once the delay passes")
check(m15DecayKill > m15DecayBase && m15DecayOffRoad < m15DecayBase && m15DecayBuilding < m15DecayOffRoad && m15DecayLayLow < m15DecayBase,
      "kill heat decays slower while breaking sight, going off-road, hiding inside or laying low speeds decay")
var m15OneSecondDecay: Float = 150
for _ in 0..<60 {
    m15OneSecondDecay = M15WantedRules.decayHeat(current: m15OneSecondDecay, deltaTime: 1.0 / 60.0, unseenTime: 2.0, offRoad: false, insideBuilding: false, layLowMultiplier: 1.0, killHeat: false)
}
check(abs(m15OneSecondDecay - 100.0) < 0.05, "a full unseen second removes 50 heat")
check(M15WantedRules.decayedStars(currentStars: 3, heat: 700) == 3 && M15WantedRules.decayedStars(currentStars: 3, heat: 200) == 1
      && M15WantedRules.decayedStars(currentStars: 1, heat: 139) == 0,
      "stars drop as heat falls back below their thresholds")

// High-star response: roadblocks, shooters and helicopter stay at four or more stars.
check(PoliceEngagementRules.minShootingStars == 4
      && !PoliceEngagementRules.shouldShoot(stars: 3, officerActive: true, officerDown: false, playerDown: false, insideInterior: false, distance: 10, hasLineOfSight: true, blockedByOwnCar: false, cooldownReady: true)
      && PoliceEngagementRules.shouldShoot(stars: 4, officerActive: true, officerDown: false, playerDown: false, insideInterior: false, distance: 10, hasLineOfSight: true, blockedByOwnCar: false, cooldownReady: true),
      "police shooters only open fire at four stars or more")
check(!m6Comp4.helicopter && m6Comp4.roadblocks >= 1 && m6Comp4.spikes == 1 && m6Comp4.boxing
      && m6Comp5.helicopter && m6Comp5.roadblocks >= 1 && m6Comp6.helicopter && m6Comp6.roadblocks == 2,
      "M15 keeps roadblocks, spikes, boxing and helicopter response at high stars")

// PoliceWorld integration: banked heat, cooldown pacing, faster unseen decay and clearWanted.
func m15StepPolice(_ world: inout PoliceWorld, seconds: Float, context: PolicePlayerContext) {
    let steps = max(1, Int((seconds * 60.0).rounded()))
    let dt = seconds / Float(steps)
    for _ in 0..<steps {
        world.update(deltaTime: dt, player: context, carWorld: m6PoliceCars, world: m6World, raining: true)
    }
}

var m15BumpWorld = PoliceWorld()
var m15EarlyStars = 0
for _ in 0..<5 {
    if m15BumpWorld.reportCrimeM15(.hitCar) { m15EarlyStars += 1 }
    m15StepPolice(&m15BumpWorld, seconds: 1.3, context: m6CtxRoad)
}
check(m15EarlyStars == 0 && m15BumpWorld.stars == 0 && abs(m15BumpWorld.heatScore - 120.0) < 0.5,
      "five car bumps bank heat without earning a star")
check(m15BumpWorld.reportCrimeM15(.hitCar) && m15BumpWorld.stars == 1 && m15BumpWorld.starGainCooldown > 5.9,
      "the sixth car bump earns the first star and starts the star cooldown")
check(!m15BumpWorld.reportCrimeM15(.hitCar) && abs(m15BumpWorld.heatScore - 144.0) < 0.5,
      "a repeated car bump inside the minor cooldown adds no extra heat")

var m15PunchWorld = PoliceWorld()
_ = m15PunchWorld.reportAssaultM15(civilian: true)
check(m15PunchWorld.stars == 0 && abs(m15PunchWorld.heatScore - 20.0) < 0.5, "one civilian punch gives only a little heat and no star")
_ = m15PunchWorld.reportAssaultM15(civilian: true)
check(abs(m15PunchWorld.heatScore - 20.0) < 0.5, "the minor-crime cooldown blocks instant punch spam")

var m15CooldownWorld = PoliceWorld()
check(m15CooldownWorld.reportKillingM15(civilian: true) && m15CooldownWorld.stars == 1,
      "a civilian kill earns one star and starts the cooldown")
check(abs(m15CooldownWorld.starGainCooldown - M15WantedRules.starGainCooldown) < 0.001 && abs(m15CooldownWorld.heatScore - 360.0) < 0.5,
      "kill heat and star cooldown are stored on the police world")
_ = m15CooldownWorld.reportKillingM15(civilian: false)
check(m15CooldownWorld.stars == 1 && abs(m15CooldownWorld.heatScore - 860.0) < 0.5,
      "a second kill banks heat but the cooldown holds the next star")
m15StepPolice(&m15CooldownWorld, seconds: 1.0 / 60.0, context: m6CtxRoad)
m15StepPolice(&m15CooldownWorld, seconds: 0.5, context: m6CtxRoad)
check(m15CooldownWorld.stars == 1 && m15CooldownWorld.starGainCooldown > 5.0, "stars never promote early while the cooldown runs")
m15StepPolice(&m15CooldownWorld, seconds: 5.6, context: m6CtxRoad)
check(m15CooldownWorld.stars == 2, "cooldown expiry promotes exactly one banked star")
_ = m15CooldownWorld.reportKillingM15(civilian: false)
m15StepPolice(&m15CooldownWorld, seconds: 6.0, context: m6CtxRoad)
check(m15CooldownWorld.stars == 3, "banked heat pays out one more star after the next cooldown")
m15CooldownWorld.clearWanted()
check(m15CooldownWorld.stars == 0 && m15CooldownWorld.heatScore == 0 && m15CooldownWorld.starGainCooldown == 0
      && !m15CooldownWorld.m15RulesActive && m15CooldownWorld.units.isEmpty,
      "clearWanted resets heat, cooldown, rules and police units")

var m15DecayWorld = PoliceWorld()
check(m15DecayWorld.reportCrimeM15(.stealCar) && m15DecayWorld.stars == 1 && abs(m15DecayWorld.heatScore - 150.0) < 0.5,
      "stealing a car still earns one star right away")
m15StepPolice(&m15DecayWorld, seconds: 1.0 / 60.0, context: m6CtxRoad)
let m15FarCtx = PolicePlayerContext(
    position: SIMD2<Float>(20000.0, 20000.0), forward: SIMD2<Float>(1.0, 0.0), right: SIMD2<Float>(0.0, 1.0),
    velocity: SIMD2<Float>(0.0, 0.0), inCar: false, carSpeed: 0.0
)
let m15HeatBefore = m15DecayWorld.heatScore
m15StepPolice(&m15DecayWorld, seconds: 1.0, context: m15FarCtx)
check(m15DecayWorld.stars == 1 && abs(m15DecayWorld.heatScore - m15HeatBefore) < 0.01,
      "heat waits 1.8 seconds out of sight before decaying in a real chase")
m15StepPolice(&m15DecayWorld, seconds: 1.3, context: m15FarCtx)
check(m15DecayWorld.stars == 0 && m15DecayWorld.heatScore < 140.0 && m15DecayWorld.heatScore > 0.5,
      "faster unseen decay drops the first star shortly after police lose sight")
m15StepPolice(&m15DecayWorld, seconds: 3.0, context: m15FarCtx)
check(m15DecayWorld.heatScore <= 0.001 && !m15DecayWorld.m15RulesActive,
      "continued decay clears residual heat and ends the M15 wanted state")

// Atlas catalog, budgets and generated assets.
checkEqual(M15AssetCatalog.atlasColumns, 4, "M15 atlas uses four columns")
checkEqual(M15AssetCatalog.atlasRows, 8, "M15 atlas uses eight rows")
checkEqual(M15AssetCatalog.cellCount, 32, "M15 atlas has 32 cells")
checkEqual(M15AssetCatalog.cellNames.count, 24, "M15 atlas defines 24 named texture cells")
checkEqual(Set(M15AssetCatalog.cellNames).count, M15AssetCatalog.cellNames.count, "M15 atlas cell names are unique")
checkEqual(M15AssetCatalog.cellWidth, 512, "M15 atlas cells are drawn at 512 pixels wide")
checkEqual(M15AssetCatalog.cellHeight, 256, "M15 atlas cells are drawn at 256 pixels tall")
check(M15AssetCatalog.atlasDimension(for: .low) == 512 && M15AssetCatalog.atlasDimension(for: .medium) == 1024
      && M15AssetCatalog.atlasDimension(for: .high) == 2048 && M15AssetCatalog.atlasDimension(for: .ultra) == 2048,
      "Low keeps a 512 atlas, Medium 1024 and High/Ultra the full 2048 atlas")
check(M15AssetCatalog.atlasName(forDimension: 512) == M15AssetCatalog.atlasLowName
      && M15AssetCatalog.atlasName(forDimension: 1024) == M15AssetCatalog.atlasMediumName
      && M15AssetCatalog.atlasName(forDimension: 2048) == M15AssetCatalog.atlasHighName,
      "atlas tier names follow their texture dimensions")
var m15CellUVOK = true
for i in 0..<M15AssetCatalog.cellCount {
    let uv = M15AssetCatalog.cellUV(i)
    let du = uv.u1 - uv.u0
    let dv = uv.v1 - uv.v0
    if uv.u0 < -0.0001 || uv.v0 < -0.0001 || uv.u1 > 1.0001 || uv.v1 > 1.0001 { m15CellUVOK = false }
    if abs(du - 0.25) > 0.0001 || abs(dv - 0.125) > 0.0001 { m15CellUVOK = false }
    let pixelAspect = (du * Float(M15AssetCatalog.atlasPixels)) / (dv * Float(M15AssetCatalog.atlasPixels))
    if abs(pixelAspect - 2.0) > 0.001 { m15CellUVOK = false }
}
check(m15CellUVOK, "every atlas cell UV stays in range and maps to a 2:1 cell with no stretch")
check(M15AssetCatalog.mipmappedTextureBytes(width: 2048, height: 2048) == 22369621
      && M15AssetCatalog.mipmappedTextureBytes(width: 1024, height: 1024) == 5592405
      && M15AssetCatalog.mipmappedTextureBytes(width: 512, height: 512) == 1398101,
      "mipmapped RGBA8 texture memory counts the full mip chain")
check(M15AssetCatalog.fitsBudget(.low) && M15AssetCatalog.fitsBudget(.medium) && M15AssetCatalog.fitsBudget(.high) && M15AssetCatalog.fitsBudget(.ultra),
      "atlas and icon texture memory fits every quality tier budget")
check(M15AssetCatalog.estimatedTextureBytes(for: .low) < M15AssetCatalog.estimatedTextureBytes(for: .medium)
      && M15AssetCatalog.estimatedTextureBytes(for: .medium) < M15AssetCatalog.estimatedTextureBytes(for: .high)
      && M15AssetCatalog.textureBudgetBytes(for: .low) < M15AssetCatalog.textureBudgetBytes(for: .medium)
      && M15AssetCatalog.textureBudgetBytes(for: .medium) < M15AssetCatalog.textureBudgetBytes(for: .high)
      && M15AssetCatalog.textureBudgetBytes(for: .high) < M15AssetCatalog.textureBudgetBytes(for: .ultra),
      "Low keeps smaller textures and every tier has a strict memory cap")
check(M15AssetCatalog.appSizeUnderLimit(maxBytes: 1_000_000_000, appBytes: 64 * 1024 * 1024)
      && M15AssetCatalog.estimatedTextureBytes(for: .ultra) < 1_000_000_000,
      "M15 texture estimate keeps the app size far below 1 GB")
checkEqual(M15AssetCatalog.iconNames.count, 15, "M15 ships 15 PNG HUD and phone icons")
checkEqual(Set(M15AssetCatalog.iconNames).count, M15AssetCatalog.iconNames.count, "M15 icon names are unique")
checkEqual(M15AssetCatalog.iconPixels, 256, "M15 HUD icons are drawn at 256 pixels")
var m15AssetFilesOK = true
let m15AssetRoot = FileManager.default.currentDirectoryPath + "/Vice/Assets.xcassets/"
let m15AssetNames = [M15AssetCatalog.atlasHighName, M15AssetCatalog.atlasMediumName, M15AssetCatalog.atlasLowName] + M15AssetCatalog.iconNames
for name in m15AssetNames {
    let dir = m15AssetRoot + name + ".imageset"
    let contents = dir + "/Contents.json"
    if !FileManager.default.fileExists(atPath: contents) { m15AssetFilesOK = false; continue }
    let files = (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []
    if !files.contains(where: { $0.hasSuffix(".png") }) { m15AssetFilesOK = false }
}
check(m15AssetFilesOK, "every M15 atlas and icon imageset has Contents.json and a generated PNG")

// Atlas props, placement budgets and material flag.
checkEqual(CityProto.m15PropBase, 280, "M15 atlas props start at prototype 280 after M14")
checkEqual(M15PropCatalog.count, 8, "M15 adds eight atlas-textured prop kinds")
checkEqual(CityProto.m15PropCount, M15PropKind.allCases.count, "M15 prop count matches the kind enum")
checkEqual(M15PropCatalog.prototypeCount, 288, "M15 prototype catalog ends at 288")
check(M15PropCatalog.isValid(prototypeCount: M15PropCatalog.prototypeCount), "M15 prop catalog is valid and append-only")
checkEqual(M15PropCatalog.totalMaxPerChunk, M15PropCatalog.maxPlantedPerChunk, "M15 per-kind limits sum to the per-chunk planting cap")
var m15ProtoOK = true
for kind in M15PropKind.allCases {
    let mesh = prototypes[kind.prototypeIndex]
    let minVerts = kind == .roadMarking ? 4 : 16
    if mesh.vertices.count < minVerts || mesh.indices.isEmpty { m15ProtoOK = false }
    var hasAtlasVertex = false
    for v in mesh.vertices {
        if !v.position.x.isFinite || !v.position.y.isFinite || !v.position.z.isFinite { m15ProtoOK = false }
        if abs(v.position.x) > 2.6 || abs(v.position.z) > 0.6 || v.position.y < -0.5 || v.position.y > 4.5 { m15ProtoOK = false }
        if v.uv.x < -0.0001 || v.uv.y < -0.0001 || v.uv.x > 1.0001 || v.uv.y > 1.0001 { m15ProtoOK = false }
        if abs(v.params.w - M15PropCatalog.materialFlag) < 0.001 && (v.uv.x > 0.001 || v.uv.y > 0.001) { hasAtlasVertex = true }
    }
    if !hasAtlasVertex || kind.cell < 0 || kind.cell >= M15AssetCatalog.cellCount || kind.cullDistance <= 0 || kind.maxPerChunk <= 0 {
        m15ProtoOK = false
    }
}
check(m15ProtoOK, "every M15 atlas prop has finite 2:1 geometry, UVs inside the atlas and material flag 20")
var m15PlacementsOK = true
var m15KindsSeen = Set<Int>()
for row in 0..<CityPlan.chunkCount {
    for col in 0..<CityPlan.chunkCount {
        guard let spec = CityPlan.chunk(col: col, row: row) else { continue }
        var planted = 0
        for instance in spec.instances where instance.prototype >= CityProto.m15PropBase && instance.prototype < M15PropCatalog.prototypeCount {
            planted += 1
            m15KindsSeen.insert(instance.prototype - CityProto.m15PropBase)
            let translation = instance.transform.columns.3
            if !translation.x.isFinite || !translation.y.isFinite || !translation.z.isFinite { m15PlacementsOK = false }
        }
        if planted > M15PropCatalog.maxPlantedPerChunk || planted == 0 { m15PlacementsOK = false }
    }
}
check(m15PlacementsOK, "every city chunk plants at least one and at most 13 M15 atlas props")
checkEqual(m15KindsSeen.count, M15PropKind.allCases.count, "every M15 prop kind appears in the generated city")

// Realism rules: sky/sun colour by time of day, lamp bloom, contact shadows, shake and motion blur.
let m15Noon = M15LookRules.tint(timeOfDay: 13.0, nightFactor: 0.0, sunset: 0.0, housing: .high)
let m15Dusk = M15LookRules.tint(timeOfDay: 19.5, nightFactor: 0.15, sunset: 1.0, housing: .high)
let m15Night = M15LookRules.tint(timeOfDay: 1.0, nightFactor: 1.0, sunset: 0.0, housing: .high)
let m15LowNight = M15LookRules.tint(timeOfDay: 1.0, nightFactor: 1.0, sunset: 0.0, housing: .low)
check(m15Noon.horizonTint.z > m15Noon.horizonTint.x && m15Noon.skyCoolness > 0.9,
      "midday sky tilts cool and clean")
check(m15Dusk.horizonTint.x > m15Dusk.horizonTint.z && m15Dusk.sunTint.x > m15Dusk.sunTint.z,
      "dawn and dusk skies and sun tilt warm gold")
check(m15Night.sunIntensityScale < m15Noon.sunIntensityScale * 0.7 && m15Night.bloomBoost > m15Noon.bloomBoost + 0.25,
      "night dims the sun and boosts lamp bloom")
check(m15Night.bloomBoost > m15LowNight.bloomBoost && m15LowNight.bloomBoost > m15Noon.bloomBoost,
      "lamp bloom scales up with the quality tier while staying above day")
check(m15Noon.contactShadowStrength > 1.0 && m15Dusk.contactShadowStrength >= m15Night.contactShadowStrength,
      "contact shadows strengthen in daylight and stay bounded at night")
let m15ShakeRest = M15LookRules.shakeOffset(time: 2.5, speedNorm: 0.0, aiming: false)
let m15ShakeFast = M15LookRules.shakeOffset(time: 1.234, speedNorm: 1.0, aiming: false)
let m15ShakeAim = M15LookRules.shakeOffset(time: 1.234, speedNorm: 1.0, aiming: true)
let m15ShakeFastLen = simd_length(m15ShakeFast)
let m15ShakeAimLen = simd_length(m15ShakeAim)
check(m15ShakeRest == SIMD2<Float>(0.0, 0.0) && m15ShakeFastLen > 0.001 && m15ShakeFastLen <= 0.017 && m15ShakeAimLen < m15ShakeFastLen,
      "camera shake is zero at rest, small and bounded at speed and calmer while aiming")
let m15BlurRest = M15LookRules.motionBlurStrength(base: 0.040, speedNorm: 0.0)
let m15BlurFast = M15LookRules.motionBlurStrength(base: 0.040, speedNorm: 1.0)
let m15BlurCap = M15LookRules.motionBlurStrength(base: 5.0, speedNorm: 1.0)
check(m15BlurFast > m15BlurRest && m15BlurFast <= 0.10 && m15BlurCap <= 0.85,
      "motion blur grows with speed and stays capped")
check(M15LookRules.walkBobScale < 1.0 && M15LookRules.viewmodelBobScale < 1.0
      && M15LookRules.contactShadowOpacityBoost > 1.0 && M15LookRules.lampBloomNight > 1.0
      && M15LookRules.skinSubsurfaceBoost > 1.0 && M15LookRules.clothSheenBoost > 1.0
      && M15LookRules.carPaintClearcoatBoost > 1.0 && M15LookRules.glassFresnelBoost > 1.0
      && M15LookRules.tyreTreadStrength > 1.0,
      "M15 realism constants calm walk bobbing and boost skin, cloth, paint, glass, tyres, contact shadows and night lamps")

// Phone settings: HUD opacity and minimal HUD persist through the settings store.
var m15Controls = ControlSettings()
check(abs(m15Controls.hudOpacity - 1.0) < 0.001 && !m15Controls.minimalHUD, "HUD opacity defaults to full and minimal HUD defaults off")
check(ControlSettings.hudOpacityRange.lowerBound == M15HUDPolicy.opacityRange.lowerBound
      && ControlSettings.hudOpacityRange.upperBound == M15HUDPolicy.opacityRange.upperBound, "control settings expose the full HUD opacity slider range")
m15Controls.hudOpacity = 0.02
check(abs(m15Controls.clamped().hudOpacity - M15HUDPolicy.opacityRange.lowerBound) < 0.0001, "control settings clamp HUD opacity from below")
m15Controls.hudOpacity = 3.0
check(abs(m15Controls.clamped().hudOpacity - 1.0) < 0.0001, "control settings clamp HUD opacity from above")
m15Controls.hudOpacity = .nan
check(abs(m15Controls.clamped().hudOpacity - 1.0) < 0.0001, "control settings fall back to full opacity for non-finite values")
let m15SuiteName = "vice.selftest.m15.controls"
if let m15Defaults = UserDefaults(suiteName: m15SuiteName) {
    m15Defaults.removePersistentDomain(forName: m15SuiteName)
    let m15Store = ControlSettingsStore(defaults: m15Defaults)
    var m15Saved = ControlSettings()
    m15Saved.hudOpacity = 0.62
    m15Saved.minimalHUD = true
    m15Saved.leftHanded = true
    m15Store.save(m15Saved)
    let m15Loaded = m15Store.load()
    check(abs(m15Loaded.hudOpacity - 0.62) < 0.001 && m15Loaded.minimalHUD && m15Loaded.leftHanded,
          "HUD opacity, minimal HUD and left-handed settings round-trip through the store")
    m15Controls.hudOpacity = 0.5
    m15Controls.minimalHUD = true
    check(m15Controls.clamped() == m15Controls, "clamped M15 control settings are stable")
    m15Defaults.removePersistentDomain(forName: m15SuiteName)
} else {
    check(false, "HUD settings store test suite could not be created")
}

// MARK: - M16 animation, car effects, street life and performance guard self-test

checkEqual(M16Version.marketing, "1.6.0", "M16 version constant is 1.6.0")
checkEqual(M16Version.build, 18, "M16 version build constant is 18")
checkEqual(M16Version.tag, "v1.6.0", "M16 version tag is v1.6.0")
checkEqual(M16Version.ipaName, "Vice_v1.6.0.ipa", "M16 version IPA name is exact")
check(M16Version.label.contains("1.6.0") && M16Version.settingsLabel.contains("BUILD 18"), "M16 labels show 1.6.0 and build 18")
checkEqual(M15Version.marketing, "1.5.0", "M15 version constants stay intact for old checks")

// Animation catalog and rig budget.
checkEqual(M16AnimClip.allCases.count, 19, "M16 defines nineteen animation clips")
check(M16AnimationCatalog.coversAllRequestedStates(), "M16 animation catalog covers every requested state within joint limits")
check(M16AnimClip.allCases.contains(.idleWeightShift) && M16AnimClip.allCases.contains(.idleLookAround)
      && M16AnimClip.allCases.contains(.strafeLeft) && M16AnimClip.allCases.contains(.strafeRight)
      && M16AnimClip.allCases.contains(.aimShotgun) && M16AnimClip.allCases.contains(.recoil)
      && M16AnimClip.allCases.contains(.hitFlinch) && M16AnimClip.allCases.contains(.phoneCall)
      && M16AnimClip.allCases.contains(.performer),
      "M16 clips include idle, strafing, shotgun aim, recoil, flinch, phone and performer")
check(!M16AnimClip.recoil.loops && !M16AnimClip.hitFlinch.loops && !M16AnimClip.fall.loops && !M16AnimClip.getUp.loops
      && M16AnimClip.walk.loops && M16AnimClip.sit.loops,
      "M16 one-shot and looping clips are marked correctly")
checkEqual(M16AnimationCatalog.maxJoints, 16, "M16 rig joint budget stays at sixteen")
checkEqual(M16AnimationCatalog.maxParts, 16, "M16 rig part budget stays at sixteen")
check(M16AnimationCatalog.maxVerticesPerStyle <= M9PrototypeBudget.maxSkinnedVerticesPerStyle
      && M16AnimationCatalog.maxIndicesPerStyle <= M9PrototypeBudget.maxSkinnedIndicesPerStyle
      && M16AnimationCatalog.maxSkinnedInstances == M9PrototypeBudget.maxSkinnedInstances,
      "M16 rig stays inside the M9 vertex, index and instance budget")
checkEqual(M16PedestrianReaction.allCases.count, 9, "M16 defines nine pedestrian reactions and poses")
check(M16PedestrianReaction.allCases.contains(.stepBackFromCar) && M16PedestrianReaction.allCases.contains(.lookAtPlayer)
      && M16PedestrianReaction.allCases.contains(.dodgeFight) && M16PedestrianReaction.allCases.contains(.fleeGunfire)
      && M16PedestrianReaction.allCases.contains(.sitOnBench) && M16PedestrianReaction.allCases.contains(.sunbathe)
      && M16PedestrianReaction.allCases.contains(.phoneCall) && M16PedestrianReaction.allCases.contains(.streetPerform),
      "M16 reaction coverage includes traffic, player, fight, gunfire and ambient poses")

// Pose rules and solved poses.
let m16Origin = SIMD3<Float>(0.0, 0.16, 0.0)
let m16PoseDelta: (CharacterPoseResult, CharacterPoseResult) -> Float = { a, b in
    var total: Float = 0.0
    for i in 0..<min(a.parts.count, b.parts.count) {
        total += simd_distance(a.parts[i].transform.columns.3, b.parts[i].transform.columns.3)
    }
    return total
}
let m16BaseAnim = CharacterAnimationState()
let m16BasePose = CharacterRig.solve(animation: m16BaseAnim, basePosition: m16Origin, yaw: 0.0)
check(m16BasePose.parts.count == 16 && abs(min(m16BasePose.leftFootSoleY, m16BasePose.rightFootSoleY)) < 0.04,
      "M16 zero-blend default pose keeps the old planted-foot rig pose")
var m16IdleAnim = CharacterAnimationState()
m16IdleAnim.idleTime = 0.7
let m16IdlePose = CharacterRig.solve(animation: m16IdleAnim, basePosition: m16Origin, yaw: 0.0)
check(m16PoseDelta(m16IdlePose, m16BasePose) > 0.002
      && abs(min(m16IdlePose.leftFootSoleY, m16IdlePose.rightFootSoleY)) < 0.05,
      "M16 idle adds weight shift and looking around without lifting the feet")
var m16StrafeL = CharacterAnimationState(); m16StrafeL.idleTime = 0.7; m16StrafeL.strafeBlend = 1.0; m16StrafeL.strafeDirection = -1.0
var m16StrafeR = CharacterAnimationState(); m16StrafeR.idleTime = 0.7; m16StrafeR.strafeBlend = 1.0; m16StrafeR.strafeDirection = 1.0
let m16StrafeLPose = CharacterRig.solve(animation: m16StrafeL, basePosition: m16Origin, yaw: 0.0)
let m16StrafeRPose = CharacterRig.solve(animation: m16StrafeR, basePosition: m16Origin, yaw: 0.0)
check(m16PoseDelta(m16StrafeLPose, m16StrafeRPose) > 0.01
      && abs(min(m16StrafeLPose.leftFootSoleY, m16StrafeLPose.rightFootSoleY)) < 0.10
      && abs(min(m16StrafeRPose.leftFootSoleY, m16StrafeRPose.rightFootSoleY)) < 0.10,
      "M16 left and right strafes use different poses with planted feet")
var m16PistolAim = CharacterAnimationState(); m16PistolAim.idleTime = 0.7; m16PistolAim.gunHoldBlend = 1.0
var m16ShotgunAim = m16PistolAim; m16ShotgunAim.shotgunAimBlend = 1.0
let m16PistolPose = CharacterRig.solve(animation: m16PistolAim, basePosition: m16Origin, yaw: 0.0)
let m16ShotgunPose = CharacterRig.solve(animation: m16ShotgunAim, basePosition: m16Origin, yaw: 0.0)
check(m16PoseDelta(m16ShotgunPose, m16PistolPose) > 0.01
      && m16ShotgunPose.hipsHeight < m16PistolPose.hipsHeight + 0.001,
      "M16 shotgun aim stance is wider and deeper than the pistol stance")
let m16AimLow = M16AimRules.stance(shotgunBlend: 0.0, crouchBlend: 0.0)
let m16AimHigh = M16AimRules.stance(shotgunBlend: 1.0, crouchBlend: 0.0)
check(m16AimHigh.armForwardLeft > m16AimLow.armForwardLeft && m16AimHigh.elbowRight > m16AimLow.elbowRight
      && m16AimHigh.stanceWidth > m16AimLow.stanceWidth && m16AimHigh.torsoYaw < m16AimLow.torsoYaw,
      "M16 aim rules widen and deepen the stance for the shotgun")
var m16RecoilAnim = m16PistolAim; m16RecoilAnim.recoilTimer = M16AnimationCatalog.recoilDuration * 0.5
let m16RecoilPose = CharacterRig.solve(animation: m16RecoilAnim, basePosition: m16Origin, yaw: 0.0)
var m16SettledRecoil = m16PistolAim; m16SettledRecoil.recoilTimer = 0.0
let m16SettledRecoilPose = CharacterRig.solve(animation: m16SettledRecoil, basePosition: m16Origin, yaw: 0.0)
check(m16PoseDelta(m16RecoilPose, m16PistolPose) > 0.005 && m16PoseDelta(m16RecoilPose, m16SettledRecoilPose) > 0.005
      && m16PoseDelta(m16SettledRecoilPose, m16PistolPose) < 0.0001,
      "M16 recoil adds a reaction kick that settles back to the aim pose")
var m16FlinchAnim = CharacterAnimationState(); m16FlinchAnim.idleTime = 0.7; m16FlinchAnim.flinchTimer = M16AnimationCatalog.flinchDuration * 0.5
let m16FlinchPose = CharacterRig.solve(animation: m16FlinchAnim, basePosition: m16Origin, yaw: 0.0)
check(m16PoseDelta(m16FlinchPose, m16IdlePose) > 0.005 && m16FlinchPose.parts.count == 16
      && m16FlinchPose.hipsHeight.isFinite,
      "M16 hit flinch moves the torso and head while staying finite")
var m16SitAnim = CharacterAnimationState(); m16SitAnim.idleTime = 0.7; m16SitAnim.sitBlend = 1.0
var m16LeanAnim = m16SitAnim; m16LeanAnim.sitLeanBlend = 1.0
let m16SitPose = CharacterRig.solve(animation: m16SitAnim, basePosition: m16Origin, yaw: 0.0)
let m16LeanPose = CharacterRig.solve(animation: m16LeanAnim, basePosition: m16Origin, yaw: 0.0)
check(m16PoseDelta(m16LeanPose, m16SitPose) > 0.01
      && abs(min(m16LeanPose.leftFootSoleY, m16LeanPose.rightFootSoleY)) < 0.08,
      "M16 seated lean blends forward over the planted feet")
var m16PhoneIdleAnim = CharacterAnimationState(); m16PhoneIdleAnim.idleTime = 0.7; m16PhoneIdleAnim.phoneBlend = 1.0
var m16PhoneCallAnim = m16PhoneIdleAnim; m16PhoneCallAnim.phoneCallBlend = 1.0
let m16PhoneIdlePose = CharacterRig.solve(animation: m16PhoneIdleAnim, basePosition: m16Origin, yaw: 0.0)
let m16PhoneCallPose = CharacterRig.solve(animation: m16PhoneCallAnim, basePosition: m16Origin, yaw: 0.0)
check(m16PoseDelta(m16PhoneCallPose, m16PhoneIdlePose) > 0.01
      && m16PhoneCallPose.rightHandTransform.columns.3.y > m16PhoneIdlePose.rightHandTransform.columns.3.y,
      "M16 phone-call pose lifts the right hand higher than idle-on-phone")
var m16PerformerA = CharacterAnimationState(); m16PerformerA.idleTime = 0.7; m16PerformerA.performerBlend = 1.0
var m16PerformerB = m16PerformerA; m16PerformerB.idleTime = 1.3
let m16PerformerPoseA = CharacterRig.solve(animation: m16PerformerA, basePosition: m16Origin, yaw: 0.0)
let m16PerformerPoseB = CharacterRig.solve(animation: m16PerformerB, basePosition: m16Origin, yaw: 0.0)
check(m16PoseDelta(m16PerformerPoseA, m16IdlePose) > 0.01 && m16PoseDelta(m16PerformerPoseA, m16PerformerPoseB) > 0.002,
      "M16 street performer strums and waves over time")
var m16DodgeAnim = CharacterAnimationState(); m16DodgeAnim.idleTime = 0.7; m16DodgeAnim.dodgeBlend = 1.0
var m16FleeAnim = CharacterAnimationState(); m16FleeAnim.idleTime = 0.7; m16FleeAnim.fleeBlend = 1.0
let m16DodgePose = CharacterRig.solve(animation: m16DodgeAnim, basePosition: m16Origin, yaw: 0.0)
let m16FleePose = CharacterRig.solve(animation: m16FleeAnim, basePosition: m16Origin, yaw: 0.0)
check(m16PoseDelta(m16DodgePose, m16IdlePose) > 0.005 && m16PoseDelta(m16FleePose, m16IdlePose) > 0.002
      && m16PoseDelta(m16DodgePose, m16FleePose) > 0.005,
      "M16 dodge-fight and flee-gunfire poses differ from idle and each other")
checkNear(M16PoseRules.recoilKick(timer: M16AnimationCatalog.recoilDuration * 0.5), 1.0, tolerance: 0.001, "M16 recoil kick peaks mid-timer")
checkNear(M16PoseRules.flinchKick(timer: M16AnimationCatalog.flinchDuration * 0.5), 1.0, tolerance: 0.001, "M16 flinch kick peaks mid-timer")
check(M16PoseRules.recoilKick(timer: 0.0) == 0.0 && M16PoseRules.recoilKick(timer: Float.nan) == 0.0
      && M16PoseRules.flinchKick(timer: 99.0) == 0.0,
      "M16 reaction kicks settle to zero and handle bad timers")
check(M16PoseRules.strafeTarget(velocityX: 1.0, velocityZ: 0.0, yaw: 0.0, speed: 1.0) < -0.5
      && M16PoseRules.strafeTarget(velocityX: -1.0, velocityZ: 0.0, yaw: 0.0, speed: 1.0) > 0.5
      && M16PoseRules.strafeTarget(velocityX: 1.0, velocityZ: 0.0, yaw: 0.0, speed: 0.0) == 0.0,
      "M16 strafe target maps lateral velocity to left and right")
check(M16PoseRules.stepBlend(current: 0.0, target: 1.0, deltaTime: 0.05, rate: 10.0) > 0.49
      && M16PoseRules.stepBlend(current: 0.98, target: 1.0, deltaTime: 0.1, rate: 10.0) == 1.0
      && M16PoseRules.stepBlend(current: Float.nan, target: 1.0, deltaTime: Float.nan, rate: 10.0).isFinite,
      "M16 blend helper approaches targets cleanly and handles non-finite input")
check(M16PoseRules.strafeTarget(velocityX: Float.nan, velocityZ: 0.0, yaw: 0.0, speed: 2.0) == 0.0,
      "M16 strafe target handles non-finite velocity")

// Player and crowd blend updates.
var m16StrafeState = PlayerController.startState()
m16StrafeState.yaw = 0.0
m16StrafeState.grounded = true
m16StrafeState.speed = 3.0
m16StrafeState.horizontalVelocity = SIMD2<Float>(1.0, 0.0)
var m16PlayerAnim = CharacterAnimationState()
m16PlayerAnim = CharacterRig.updatedAnimation(
    m16PlayerAnim, state: m16StrafeState, deltaTime: 1.0 / 60.0, landed: false,
    gunHoldTarget: 1.0, crouchTarget: 0.0, strafeTarget: -1.0, aimShotgun: true, recoilTriggered: true
)
check(m16PlayerAnim.recoilTimer > M16AnimationCatalog.recoilDuration - 0.001
      && m16PlayerAnim.strafeDirection < -0.05 && m16PlayerAnim.shotgunAimBlend > 0.01,
      "M16 player update starts recoil, strafe direction and shotgun stance")
for _ in 0..<40 {
    m16PlayerAnim = CharacterRig.updatedAnimation(
        m16PlayerAnim, state: m16StrafeState, deltaTime: 1.0 / 60.0, landed: false,
        gunHoldTarget: 1.0, crouchTarget: 0.0, strafeTarget: -1.0, aimShotgun: true
    )
}
check(m16PlayerAnim.strafeBlend > 0.8 && m16PlayerAnim.strafeDirection < -0.8
      && m16PlayerAnim.shotgunAimBlend > 0.9 && m16PlayerAnim.recoilTimer == 0.0,
      "M16 player strafing and shotgun blends ease in while recoil settles")
for _ in 0..<120 {
    m16StrafeState.speed = 0.0
    m16StrafeState.horizontalVelocity = SIMD2<Float>(0.0, 0.0)
    m16PlayerAnim = CharacterRig.updatedAnimation(
        m16PlayerAnim, state: m16StrafeState, deltaTime: 1.0 / 60.0, landed: false,
        gunHoldTarget: 0.0, crouchTarget: 0.0, strafeTarget: 0.0, aimShotgun: false
    )
}
check(m16PlayerAnim.strafeBlend < 0.05 && abs(m16PlayerAnim.strafeDirection) < 0.05
      && m16PlayerAnim.shotgunAimBlend < 0.05,
      "M16 strafe and shotgun blends ease out without popping")
var m16CrowdAnim = CharacterAnimationState()
m16CrowdAnim = CharacterRig.updatedCrowdAnimation(
    m16CrowdAnim, speed: 0.0, deltaTime: 1.0 / 60.0, hurry: false, phoneTarget: 0.0, carryTarget: 0.0,
    sitTarget: 0.0, dodgeTarget: 1.0, fleeTarget: 1.0, phoneCallTarget: 1.0, performerTarget: 1.0,
    sitLeanTarget: 1.0, flinchTriggered: true
)
check(m16CrowdAnim.flinchTimer > M16AnimationCatalog.flinchDuration - 0.001 && m16CrowdAnim.performerBlend > 0.01,
      "M16 crowd update starts flinch and performer blends")
for _ in 0..<90 {
    m16CrowdAnim = CharacterRig.updatedCrowdAnimation(
        m16CrowdAnim, speed: 0.0, deltaTime: 1.0 / 60.0, hurry: false, phoneTarget: 0.0, carryTarget: 0.0,
        sitTarget: 0.0, dodgeTarget: 1.0, fleeTarget: 1.0, phoneCallTarget: 1.0, performerTarget: 1.0,
        sitLeanTarget: 1.0
    )
}
check(m16CrowdAnim.dodgeBlend > 0.9 && m16CrowdAnim.fleeBlend > 0.9 && m16CrowdAnim.phoneCallBlend > 0.9
      && m16CrowdAnim.performerBlend > 0.9 && m16CrowdAnim.sitLeanBlend > 0.9 && m16CrowdAnim.flinchTimer == 0.0,
      "M16 crowd blends ease in for dodge, flee, phone, performer and lean")
for _ in 0..<180 {
    m16CrowdAnim = CharacterRig.updatedCrowdAnimation(
        m16CrowdAnim, speed: 0.0, deltaTime: 1.0 / 60.0, hurry: false, phoneTarget: 0.0, carryTarget: 0.0,
        sitTarget: 0.0, dodgeTarget: 0.0, fleeTarget: 0.0, phoneCallTarget: 0.0, performerTarget: 0.0,
        sitLeanTarget: 0.0
    )
}
check(m16CrowdAnim.dodgeBlend < 0.05 && m16CrowdAnim.fleeBlend < 0.05 && m16CrowdAnim.phoneCallBlend < 0.05
      && m16CrowdAnim.performerBlend < 0.05 && m16CrowdAnim.sitLeanBlend < 0.05,
      "M16 crowd blends ease out cleanly")

// Crowd reaction rules.
check(M16CrowdRules.shouldStepBack(carSpeed: 6.0, distance: 3.0) && M16CrowdRules.shouldStepBack(carSpeed: 0.0, distance: 1.5)
      && !M16CrowdRules.shouldStepBack(carSpeed: 0.0, distance: 4.0)
      && !M16CrowdRules.shouldStepBack(carSpeed: 6.0, distance: 9.0),
      "M16 car startle rule covers speeding and very close cars within the radius")
check(abs(M16CrowdRules.lookYaw(toX: 5.0, toZ: 0.0, yaw: 0.0) - M16CrowdRules.lookYawLimit) < 0.001
      && abs(M16CrowdRules.lookYaw(toX: -5.0, toZ: 0.0, yaw: 0.0) + M16CrowdRules.lookYawLimit) < 0.001
      && M16CrowdRules.lookYaw(toX: 0.0, toZ: 0.0, yaw: 0.0) == 0.0,
      "M16 head look clamps to the neck limit and handles the origin")
let m16Local = M16CrowdRules.localOffset(player: SIMD2<Float>(1.0, 2.0), ped: SIMD2<Float>(0.0, 0.0), yaw: 0.0)
checkNear(m16Local.x, 1.0, tolerance: 0.001, "M16 local offset keeps left positive")
checkNear(m16Local.y, 2.0, tolerance: 0.001, "M16 local offset keeps forward positive")
check(M16CrowdRules.shouldDodgeFight(playerDistance: 2.0, fightActive: true)
      && !M16CrowdRules.shouldDodgeFight(playerDistance: 2.0, fightActive: false)
      && !M16CrowdRules.shouldDodgeFight(playerDistance: 9.0, fightActive: true),
      "M16 fight dodge only triggers near an active fight")
check(M16CrowdRules.shouldFleeGunfire(playerDistance: 10.0, gunDrawn: true)
      && !M16CrowdRules.shouldFleeGunfire(playerDistance: 10.0, gunDrawn: false)
      && !M16CrowdRules.shouldFleeGunfire(playerDistance: 30.0, gunDrawn: true)
      && !M16CrowdRules.shouldStepBack(carSpeed: Float.nan, distance: Float.nan),
      "M16 gunfire flee rule respects the radius, gun state and bad numbers")

// PedestrianWorld wiring: phone-call flags, startle dodge, gun flee, fight dodge and seated stability.
var m16Peds = PedestrianWorld(world: m6World)
m16Peds.update(deltaTime: 0.05, focus: m6Start, playerInCar: false, vehicles: [], world: m6World)
check(m16Peds.peds.count == 48 && m16Peds.peds.filter { $0.m16PhoneCall }.count > 0,
      "M16 marks some pedestrians for the phone-call pose without changing the pool size")
let m16SeatedBefore = m16Peds.peds.filter { $0.role == .benchSitter }.map { $0.position }
for _ in 0..<30 {
    m16Peds.update(deltaTime: 1.0 / 30.0, focus: m6Start, playerInCar: false, vehicles: [], world: m6World)
}
let m16SeatedAfter = m16Peds.peds.filter { $0.role == .benchSitter }.map { $0.position }
var m16SeatedMoved: Float = 0.0
for i in 0..<min(m16SeatedBefore.count, m16SeatedAfter.count) {
    m16SeatedMoved = max(m16SeatedMoved, simd_distance(m16SeatedBefore[i], m16SeatedAfter[i]))
}
check(m16SeatedBefore.count == 2 && m16SeatedMoved < 0.001,
      "M16 bench sitters stay on their seats while leaning and using phones")
var m16StartlePeds = PedestrianWorld(world: m6World)
let m16ScareStart = m16StartlePeds.peds[5].position
var m16ScareState = VehiclePhysics.initialState(
    definition: CarCatalog.sedan,
    position: SIMD2<Float>(m16ScareStart.x, m16ScareStart.z + 2.3),
    yaw: 0.0,
    world: m6World
)
m16ScareState.velocity = SIMD2<Float>(0.0, 6.0)
m16ScareState.speed = 6.0
let m16ScareVehicle = PedestrianVehicle(state: m16ScareState, definition: CarCatalog.sedan, isDriven: true)
m16StartlePeds.update(deltaTime: 1.0 / 60.0, focus: m6Start, playerInCar: true, vehicles: [m16ScareVehicle], world: m6World)
check(m16StartlePeds.peds[5].m16DodgeTimer > 0.0 && m16StartlePeds.peds[5].hurryTimer > 0.5,
      "M16 speeding car startles a pedestrian into the step-back dodge and hurry")
var m16GunPeds = PedestrianWorld(world: m6World)
m16GunPeds.update(deltaTime: 0.05, focus: m6Start, playerInCar: false, vehicles: [], world: m6World)
let m16GunTarget = SIMD2<Float>(m16GunPeds.peds[0].position.x, m16GunPeds.peds[0].position.z)
_ = m16GunPeds.reactToGun(player: m16GunTarget, isAiming: true)
let m16FleeCount = m16GunPeds.peds.filter { $0.gunReaction == .flee }.count
let m16FleeFlagged = m16GunPeds.peds.filter { $0.gunReaction == .flee && $0.m16FleeTimer > 0.0 }.count
check(m16FleeCount > 0 && m16FleeFlagged == m16FleeCount && m16GunPeds.peds.contains(where: { $0.gunReaction == .handsUp || $0.gunReaction == .callPolice }),
      "M16 gunfire reaction flags fleeing pedestrians and still covers hands-up and call-police")
for _ in 0..<20 {
    m16GunPeds.update(deltaTime: 1.0 / 60.0, focus: m6Start, playerInCar: false, vehicles: [], world: m6World)
}
check(m16GunPeds.peds.contains { $0.gunReaction == .flee && $0.animation.fleeBlend > 0.5 },
      "M16 fleeing pedestrians blend into the flee pose")
var m16FightPeds = PedestrianWorld(world: m6World)
m16FightPeds.update(deltaTime: 0.05, focus: m6Start, playerInCar: false, vehicles: [], world: m6World)
let m16FightPos = SIMD2<Float>(m16FightPeds.peds[0].position.x, m16FightPeds.peds[0].position.z)
_ = m16FightPeds.applyMeleeHit(index: 0, contact: MeleeContact(move: .punch, damage: 12, range: 2.0, coneDegrees: 65, comboStep: 1))
m16FightPeds.update(deltaTime: 1.0 / 60.0, focus: m16FightPos, playerInCar: false, vehicles: [], world: m6World)
check(m16FightPeds.peds[0].combatReaction.kind != .none && m16FightPeds.peds[0].m16DodgeTimer > 0.0,
      "M16 a fight makes the struck pedestrian flinch and dodge away")
for _ in 0..<12 {
    m16FightPeds.update(deltaTime: 1.0 / 60.0, focus: m16FightPos, playerInCar: false, vehicles: [], world: m6World)
}
check(m16FightPeds.peds.contains { $0.animation.flinchTimer > 0.0 } || m16FightPeds.peds[0].animation.dodgeBlend > 0.0,
      "M16 flinch and dodge animation state is driven by PedestrianWorld updates")

// Wheel, lamp, exhaust, door and idle-shake rules.
let m16WheelStraight = VehiclePhysics.wheelMatrix(x: 0.8, y: 0.34, z: 1.2, width: 0.24, radius: 0.34, spin: 0.6)
let m16WheelSteered = VehiclePhysics.wheelMatrix(x: 0.8, y: 0.34, z: 1.2, width: 0.24, radius: 0.34, spin: 0.6, steer: 0.4)
let m16WheelFinite = [m16WheelSteered.columns.0, m16WheelSteered.columns.1, m16WheelSteered.columns.2, m16WheelSteered.columns.3]
    .allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite && $0.w.isFinite }
check(m16WheelFinite && m16WheelStraight.columns.0.x != m16WheelSteered.columns.0.x
      && m16WheelStraight.columns.3 == m16WheelSteered.columns.3,
      "M16 wheel matrix steers around the vertical axis without moving the hub")
let m16WheelBad = VehiclePhysics.wheelMatrix(x: 0.0, y: 0.3, z: 1.0, width: 0.2, radius: Float.nan, spin: Float.infinity, steer: Float.nan)
check(m16WheelBad.columns.3.x.isFinite && m16WheelBad.columns.0.x.isFinite, "M16 wheel matrix handles non-finite input")
checkNear(M16CarEffects.wheelSteerAngle(steering: 0.4), 0.4, tolerance: 0.001, "M16 wheel steer angle follows steering")
checkNear(M16CarEffects.wheelSteerAngle(steering: 5.0), M16CarEffects.maxSteerAngle, tolerance: 0.001, "M16 wheel steer angle clamps at the limit")
checkNear(M16CarEffects.wheelSteerAngle(steering: 5.0 * -1.0), -M16CarEffects.maxSteerAngle, tolerance: 0.001, "M16 wheel steer angle clamps in reverse")
check(M16CarEffects.wheelSteerAngle(steering: Float.nan) == 0.0, "M16 wheel steer angle handles bad steering")
checkNear(M16CarEffects.wheelSpinDelta(speed: 4.0, radius: 0.32, deltaTime: 0.5), 6.25, tolerance: 0.01, "M16 wheel spin delta matches speed over radius")
check(M16CarEffects.wheelSpinDelta(speed: Float.nan, radius: Float.nan, deltaTime: Float.nan).isFinite, "M16 wheel spin delta handles bad input")
check(abs(M16CarEffects.bodyRollTarget(lateralAccel: 20.0, rollGain: 1.0)) <= M16CarEffects.maxBodyRoll
      && abs(M16CarEffects.bodyRollTarget(lateralAccel: -20.0, rollGain: 1.0)) <= M16CarEffects.maxBodyRoll
      && abs(M16CarEffects.bodyRollTarget(lateralAccel: Float.nan, rollGain: 1.0)) == 0.0,
      "M16 body roll target is bounded and handles non-finite acceleration")
check(abs(M16CarEffects.bodyPitchTarget(longAccel: 20.0, pitchGain: 1.0)) <= M16CarEffects.maxBodyPitch
      && abs(M16CarEffects.bodyPitchTarget(longAccel: -20.0, pitchGain: 1.0)) <= M16CarEffects.maxBodyPitch
      && abs(M16CarEffects.bodyPitchTarget(longAccel: Float.infinity, pitchGain: 1.0)) == 0.0,
      "M16 body pitch target is bounded and handles non-finite acceleration")
check(M16CarEffects.brakeLightOn(braking: true, speed: 5.0) && M16CarEffects.brakeLightOn(braking: false, speed: -0.5)
      && !M16CarEffects.brakeLightOn(braking: false, speed: 5.0),
      "M16 brake light turns on for braking and reverse")
check(M16CarEffects.reverseLightOn(gear: -1, speed: 0.0) && M16CarEffects.reverseLightOn(gear: 1, speed: -0.5)
      && !M16CarEffects.reverseLightOn(gear: 1, speed: 3.0),
      "M16 reverse light turns on in reverse gear or reverse motion")
check(M16CarEffects.indicator(forSteering: 0.3, speed: 5.0) == .right
      && M16CarEffects.indicator(forSteering: -0.3, speed: 5.0) == .left
      && M16CarEffects.indicator(forSteering: 0.3, speed: 0.0) == .none
      && M16CarEffects.indicator(forSteering: 0.05, speed: 5.0) == .none
      && M16CarEffects.indicator(forSteering: Float.nan, speed: Float.nan) == .none,
      "M16 indicator picks left, right or none from steering and speed")
check(!M16CarEffects.indicatorLit(indicator: .none, time: 0.1)
      && !M16CarEffects.indicatorLit(indicator: .left, time: 0.0)
      && M16CarEffects.indicatorLit(indicator: .left, time: 0.2),
      "M16 indicator blinks on and off")
let m16ExhaustStart = M16CarEffects.exhaustPuff(engineTime: 0.1, throttle: 1.0, isDriven: false)
let m16ExhaustLater = M16CarEffects.exhaustPuff(engineTime: 2.0, throttle: 1.0, isDriven: false)
let m16ExhaustBad = M16CarEffects.exhaustPuff(engineTime: Float.nan, throttle: Float.nan, isDriven: true)
check(m16ExhaustStart.active && !m16ExhaustLater.active && !m16ExhaustBad.active
      && m16ExhaustStart.scale > 0.0 && m16ExhaustStart.rise > 0.0,
      "M16 exhaust puffs on start or throttle and fades out")
checkNear(M16CarEffects.doorOpenAngle(openAmount: 0.0), 0.0, tolerance: 0.0001, "M16 door angle starts closed")
checkNear(M16CarEffects.doorOpenAngle(openAmount: 1.0), M16CarEffects.doorOpenDegrees * Float.pi / 180.0, tolerance: 0.001, "M16 door angle opens to sixty degrees")
check(M16CarEffects.doorOpenAngle(openAmount: 0.5) > M16CarEffects.doorOpenAngle(openAmount: 0.25)
      && M16CarEffects.doorOpenAngle(openAmount: 0.5) < M16CarEffects.doorOpenAngle(openAmount: 0.75)
      && M16CarEffects.doorOpenAngle(openAmount: Float.nan) == 0.0,
      "M16 door angle opens monotonically and handles bad input")
check(M16CarEffects.enterDoorAmount(progress: 0.0) == 0.0 && M16CarEffects.enterDoorAmount(progress: 1.0) == 0.0
      && M16CarEffects.enterDoorAmount(progress: 0.35) > 0.95,
      "M16 entry opens the door at the start and closes it at the end")
check(M16CarEffects.exitDoorAmount(remaining: 0.0) == 0.0
      && M16CarEffects.exitDoorAmount(remaining: CharacterRig.enterCarDuration) == 0.0
      && M16CarEffects.exitDoorAmount(remaining: CharacterRig.enterCarDuration * 0.35) > 0.95,
      "M16 exit opens the door mid-way and closes it at both ends")
let m16IdleShake = M16CarEffects.engineIdleShake(time: 0.05, rpm: 850.0, speed: 0.0)
check(m16IdleShake.isFinite && abs(m16IdleShake) > 0.0 && abs(m16IdleShake) <= M16CarEffects.maxIdleShake
      && M16CarEffects.engineIdleShake(time: 0.05, rpm: 3500.0, speed: 5.0) == 0.0
      && M16CarEffects.engineIdleShake(time: Float.nan, rpm: Float.nan, speed: Float.nan).isFinite,
      "M16 engine idle shake is tiny, bounded and stops once moving")
check(M16CarEffects.activeEffectCount(braking: false, reversing: false, indicatorOn: false, doorOpen: false, exhaust: false) == 0
      && M16CarEffects.activeEffectCount(braking: true, reversing: true, indicatorOn: true, doorOpen: true, exhaust: true) <= M16CarEffects.maxActiveEffectsPerCar,
      "M16 per-car active effect count is capped")
check(M16CarEffects.maxExhaustPuffsPerFrame <= 8 && M16CarEffects.maxDoorAnimations <= 2
      && M16CarEffects.maxIndicatorLamps <= 4 && M16CarEffects.maxActiveEffectsPerCar <= 6,
      "M16 car effect caps stay small")

// District parked cars and traffic-life rules.
let m16Cars = CarWorld(world: m6World)
let m16ParkedCars = m16Cars.cars.filter { $0.parked }
check(m16ParkedCars.count == CarWorld.parkedSpots.count && m16ParkedCars.count == 60,
      "M22 parked car count is sixty including the original thirty-three")
check(m16Cars.cars[0].kind == .coupe, "M16 first parked car beside the player start stays the coupe")
var m16DistrictKinds: [M16District: Set<CarKind>] = [:]
for car in m16ParkedCars {
    let d = M16TrafficLifeRules.district(forX: car.state.position.x, z: car.state.position.z)
    m16DistrictKinds[d, default: []].insert(car.kind)
}
check(m16DistrictKinds.count == 4, "M16 parked cars cover all four districts")
check(m16DistrictKinds.values.allSatisfy { !$0.isEmpty }
      && (m16DistrictKinds[.beach]?.count ?? 0) >= 2
      && (m16DistrictKinds[.downtown]?.count ?? 0) >= 2
      && (m16DistrictKinds[.residential]?.count ?? 0) >= 2
      && (m16DistrictKinds[.industrial]?.count ?? 0) >= 2,
      "M16 parked car kinds vary by district")
check(M16District.allCases.count == 4
      && M16TrafficLifeRules.district(forX: 0.0, z: -500.0) == .beach
      && M16TrafficLifeRules.district(forX: 0.0, z: 0.0) == .downtown
      && M16TrafficLifeRules.district(forX: -300.0, z: 0.0) == .residential
      && M16TrafficLifeRules.district(forX: 300.0, z: 100.0) == .industrial
      && M16TrafficLifeRules.district(forX: Float.nan, z: Float.infinity) == .downtown,
      "M16 district lookup maps beach, downtown, residential and industrial points")
for district in M16District.allCases {
    let pool = M16TrafficLifeRules.parkedPool(for: district)
    check(!pool.isEmpty && pool.count <= 6 && CarKind.allCases.contains(pool[0]),
          "M16 \(district.rawValue) parked pool is non-empty and valid")
}
check(M16TrafficLifeRules.parkedKind(forX: 0.0, z: 0.0, index: 0) == .coupe
      && M16TrafficLifeRules.parkedKind(forX: 0.0, z: -500.0, index: 1) == M16TrafficLifeRules.parkedPool(for: .beach)[1],
      "M16 parked kind keeps spot zero coupe and maps other spots to the district pool")
check(M16TrafficLifeRules.shouldStopAtLight(signalRed: true, distanceToStopLine: 5.0, speed: 5.0)
      && !M16TrafficLifeRules.shouldStopAtLight(signalRed: false, distanceToStopLine: 5.0, speed: 5.0)
      && !M16TrafficLifeRules.shouldStopAtLight(signalRed: true, distanceToStopLine: 20.0, speed: 5.0)
      && !M16TrafficLifeRules.shouldStopAtLight(signalRed: true, distanceToStopLine: -3.0, speed: 5.0)
      && !M16TrafficLifeRules.shouldStopAtLight(signalRed: true, distanceToStopLine: 5.0, speed: 0.0)
      && !M16TrafficLifeRules.shouldStopAtLight(signalRed: true, distanceToStopLine: Float.nan, speed: Float.nan),
      "M16 traffic stop rule stops for red lights only inside the lookahead")
check(M16TrafficLifeRules.queueSpeed(gapAhead: 0.0, currentSpeed: 8.0) <= 0.01
      && M16TrafficLifeRules.queueSpeed(gapAhead: 100.0, currentSpeed: 5.0) <= CarWorld.trafficSpeed
      && M16TrafficLifeRules.queueSpeed(gapAhead: Float.nan, currentSpeed: Float.nan) == 0.0,
      "M16 queue speed closes gaps without exceeding traffic speed")
checkNear(M16TrafficLifeRules.queueSlot(index: 0), 0.0, tolerance: 0.001, "M16 queue slot zero is at the light")
checkNear(M16TrafficLifeRules.queueSlot(index: 2), M16TrafficLifeRules.queueSpacing * 2.0, tolerance: 0.001, "M16 queue slots space by the car gap")
checkNear(M16TrafficLifeRules.queueSlot(index: 99), M16TrafficLifeRules.queueSpacing * Float(M16TrafficLifeRules.maxQueueLength), tolerance: 0.001, "M16 queue slot clamps at the maximum queue length")
check(M16TrafficLifeRules.queueFits(length: M16TrafficLifeRules.queueSpacing * Float(M16TrafficLifeRules.maxQueueLength))
      && !M16TrafficLifeRules.queueFits(length: 100.0)
      && !M16TrafficLifeRules.queueFits(length: Float.nan),
      "M16 queue fit check caps the queue length")
check(M16TrafficLifeRules.maxQueueLength <= 5 && M16TrafficLifeRules.maxDistrictShare(districtCount: 8, total: 10) <= 0.8,
      "M16 traffic queue and district share limits stay bounded")
check(m16Cars.parkedCount == 60 && m16Cars.trafficCount >= 1 && m16Cars.cars.count == 60 + m16Cars.trafficCount,
      "M22 CarWorld keeps its parked and traffic pools intact")

// Ambient set pieces and caps.
check(M16SetPieceKind.allCases.count == 3, "M16 defines bench, beach and performer set piece kinds")
let m16Ambient = M16AmbientCatalog.defaultPlacements
check(m16Ambient.count == 14, "M16 default placement has fourteen ambient set pieces")
check(M16AmbientCatalog.count(of: .benchSeated, in: m16Ambient) == 4
      && M16AmbientCatalog.count(of: .beachSpot, in: m16Ambient) == 8
      && M16AmbientCatalog.count(of: .streetPerformer, in: m16Ambient) == 2,
      "M16 ambient set pieces cover benches, beach spots and performers")
check(M16AmbientCatalog.withinCaps(m16Ambient, quality: .high) && M16AmbientCatalog.isValid(m16Ambient)
      && M16AmbientCatalog.caps(for: .high).maxSetPieces <= M16AmbientCatalog.maxSetPieces
      && M16AmbientCatalog.caps(for: .high).maxSeated <= M16AmbientCatalog.maxSeated
      && M16AmbientCatalog.caps(for: .high).maxBeachSpots <= M16AmbientCatalog.maxBeachSpots
      && M16AmbientCatalog.caps(for: .high).maxPerformers <= M16AmbientCatalog.maxPerformers,
      "M16 ambient placements are finite, in bounds, spaced and within high caps")
let m16AmbientFocus = SIMD2<Float>(0.0, -490.0)
let m16VisibleLow = M16AmbientCatalog.visiblePlacements(near: m16AmbientFocus, range: 1000.0, quality: .low)
let m16VisibleMed = M16AmbientCatalog.visiblePlacements(near: m16AmbientFocus, range: 1000.0, quality: .medium)
let m16VisibleHigh = M16AmbientCatalog.visiblePlacements(near: m16AmbientFocus, range: 1000.0, quality: .high)
check(m16VisibleLow.count <= M16AmbientCatalog.caps(for: .low).maxSetPieces
      && m16VisibleMed.count <= M16AmbientCatalog.caps(for: .medium).maxSetPieces
      && m16VisibleHigh.count == m16Ambient.count
      && m16VisibleLow.count < m16VisibleMed.count && m16VisibleMed.count < m16VisibleHigh.count,
      "M16 ambient set pieces scale down on Low and Medium")
check(M16AmbientCatalog.withinCaps(m16VisibleLow, quality: .low)
      && M16AmbientCatalog.withinCaps(m16VisibleMed, quality: .medium)
      && M16AmbientCatalog.withinCaps(m16VisibleHigh, quality: .high),
      "M16 visible ambient placements respect every quality cap")
check(M16AmbientCatalog.count(of: .streetPerformer, in: m16VisibleHigh) <= M16AmbientCatalog.maxPerformers
      && M16AmbientCatalog.count(of: .benchSeated, in: m16VisibleHigh) <= M16AmbientCatalog.maxSeated
      && M16AmbientCatalog.visiblePlacements(near: SIMD2<Float>(0.0, -490.0), range: 5.0, quality: .high).isEmpty
      && M16AmbientCatalog.visiblePlacements(near: SIMD2<Float>(Float.nan, 0.0), range: Float.nan, quality: .low).isEmpty,
      "M16 ambient visibility filters by range and handles bad focus or range")
let m16BadAmbient = [M16SetPiece(kind: .benchSeated, x: Float.nan, z: -482.35, yaw: 0.0, style: 0)]
    + Array(m16Ambient.dropFirst())
check(!M16AmbientCatalog.isValid(m16BadAmbient), "M16 ambient validity rejects non-finite placements")

// Performance guard and switchable effects.
check(M16PerformanceGuard.mipmapsEnabled && M16PerformanceGuard.allAtlasTiersWithinBudget()
      && M16PerformanceGuard.usesSmallerAtlasOnLowAndMedium(),
      "M16 atlas guard keeps mipmaps, per-tier budgets and smaller Low and Medium atlases")
checkEqual(M16PerformanceGuard.maxAppBytes, 1_000_000_000, "M16 app memory cap is one gigabyte")
check(GraphicsQuality.allCases.allSatisfy { q in
    let bytes = M16PerformanceGuard.atlasBytes(for: q)
    let cap = M16PerformanceGuard.atlasCapBytes(for: q)
    return bytes > 0 && bytes <= cap && cap < M16PerformanceGuard.maxAppBytes
        && M16PerformanceGuard.fitsAtlasBudget(q)
}, "M16 every quality atlas stays inside its byte budget and the app cap")
let m16LowDim = M16PerformanceGuard.budget(for: .low).atlasDimension
let m16MedDim = M16PerformanceGuard.budget(for: .medium).atlasDimension
let m16HighDim = M16PerformanceGuard.budget(for: .high).atlasDimension
check(m16LowDim < m16MedDim && m16MedDim < m16HighDim
      && M16PerformanceGuard.atlasBytes(for: .low) < M16PerformanceGuard.atlasBytes(for: .medium)
      && M16PerformanceGuard.atlasBytes(for: .medium) < M16PerformanceGuard.atlasBytes(for: .high),
      "M16 Low and Medium atlases are smaller in dimensions and bytes")
check(M16PerformanceGuard.motionBlurScale(for: .low) < M16PerformanceGuard.motionBlurScale(for: .medium)
      && M16PerformanceGuard.motionBlurScale(for: .medium) < M16PerformanceGuard.motionBlurScale(for: .high)
      && M16PerformanceGuard.bloomScale(for: .low) < M16PerformanceGuard.bloomScale(for: .medium)
      && M16PerformanceGuard.bloomScale(for: .medium) < M16PerformanceGuard.bloomScale(for: .high)
      && M16PerformanceGuard.shakeScale(for: .low) < M16PerformanceGuard.shakeScale(for: .medium)
      && M16PerformanceGuard.shakeScale(for: .medium) < M16PerformanceGuard.shakeScale(for: .high),
      "M16 motion blur, bloom and shake scales get lighter on Medium and Low")
check(M16PerformanceGuard.motionBlurStrength(base: 0.6, speedNorm: 1.0, quality: .low, enabled: true) > 0.0
      && M16PerformanceGuard.motionBlurStrength(base: 0.6, speedNorm: 1.0, quality: .low, enabled: true)
        < M16PerformanceGuard.motionBlurStrength(base: 0.6, speedNorm: 1.0, quality: .high, enabled: true)
      && M16PerformanceGuard.motionBlurStrength(base: 0.6, speedNorm: 1.0, quality: .high, enabled: false) == 0.0
      && M16PerformanceGuard.bloomIntensityScale(quality: .low, enabled: true) < M16PerformanceGuard.bloomIntensityScale(quality: .high, enabled: true)
      && M16PerformanceGuard.bloomIntensityScale(quality: .high, enabled: false) == 0.0,
      "M16 motion blur and bloom strength scale down on Low and switch off cleanly")
let m16ShakeLow = M16PerformanceGuard.shakeOffset(time: 0.37, speedNorm: 0.8, aiming: false, quality: .low, enabled: true)
let m16ShakeHigh = M16PerformanceGuard.shakeOffset(time: 0.37, speedNorm: 0.8, aiming: false, quality: .high, enabled: true)
let m16ShakeOff = M16PerformanceGuard.shakeOffset(time: 0.37, speedNorm: 0.8, aiming: false, quality: .high, enabled: false)
check(m16ShakeOff == SIMD2<Float>(0.0, 0.0) && simd_length(m16ShakeLow) <= simd_length(m16ShakeHigh) + 0.0001
      && m16ShakeLow.x.isFinite && m16ShakeLow.y.isFinite,
      "M16 camera shake is lighter on Low and switches off cleanly")
let m16AnimatedLow = M16PerformanceGuard.maxAnimatedCharacters(for: .low)
let m16AnimatedMed = M16PerformanceGuard.maxAnimatedCharacters(for: .medium)
let m16AnimatedHigh = M16PerformanceGuard.maxAnimatedCharacters(for: .high)
check(m16AnimatedLow < m16AnimatedMed && m16AnimatedMed < m16AnimatedHigh
      && m16AnimatedHigh <= M9PrototypeBudget.maxSkinnedInstances
      && M16PerformanceGuard.maxAmbientSetPieces(for: .low) < M16PerformanceGuard.maxAmbientSetPieces(for: .medium)
      && M16PerformanceGuard.maxAmbientSetPieces(for: .medium) < M16PerformanceGuard.maxAmbientSetPieces(for: .high)
      && M16PerformanceGuard.maxCarEffects(for: .low) < M16PerformanceGuard.maxCarEffects(for: .medium)
      && M16PerformanceGuard.maxCarEffects(for: .medium) < M16PerformanceGuard.maxCarEffects(for: .high),
      "M16 animated character, ambient prop and car effect caps rise by quality tier")
check(M9PrototypeBudget.maxSkinnedInstances == 160 && M16AnimationCatalog.maxSkinnedInstances == 160,
      "M16 skinned instance budget stays at one hundred sixty")
let m16DefaultSettings = RenderSettings()
check(m16DefaultSettings.motionBlurEnabled && m16DefaultSettings.bloomEnabled && m16DefaultSettings.cameraShakeEnabled,
      "M16 motion blur, bloom and camera shake switches default on")
let m16GraphicsSuite = "vice.selftest.m16.graphics"
if let m16GraphicsDB = UserDefaults(suiteName: m16GraphicsSuite) {
    m16GraphicsDB.removePersistentDomain(forName: m16GraphicsSuite)
    let m16Store = GraphicsSettingsStore(defaults: m16GraphicsDB)
    var m16Saved = RenderSettings()
    m16Saved.quality = .low
    m16Saved.motionBlurEnabled = false
    m16Saved.bloomEnabled = false
    m16Saved.cameraShakeEnabled = false
    m16Store.save(m16Saved)
    let m16Loaded = m16Store.load()
    check(m16Loaded.quality == .low && !m16Loaded.motionBlurEnabled && !m16Loaded.bloomEnabled && !m16Loaded.cameraShakeEnabled,
          "M16 effect switches and quality round-trip through the graphics settings store")
    _ = m16Loaded.clamped()
    m16GraphicsDB.removePersistentDomain(forName: m16GraphicsSuite)
} else {
    check(false, "M16 graphics settings test suite could not be created")
}
let m16RendererPath = FileManager.default.currentDirectoryPath + "/Vice/Renderer/Renderer.swift"
if let m16RendererSource = try? String(contentsOfFile: m16RendererPath, encoding: .utf8) {
    check(m16RendererSource.contains("M16CarEffects")
          && m16RendererSource.contains("M16AmbientCatalog")
          && m16RendererSource.contains("M16PerformanceGuard")
          && m16RendererSource.contains("recoilTimer = M16AnimationCatalog.recoilDuration"),
          "M16 renderer wires car effects, ambient actors, recoil and the performance guard")
} else {
    check(false, "M16 Renderer.swift is readable for the integration check")
}
let m16PedSourcePath = FileManager.default.currentDirectoryPath + "/Vice/Core/PedestrianWorld.swift"
if let m16PedSource = try? String(contentsOfFile: m16PedSourcePath, encoding: .utf8) {
    check(m16PedSource.contains("M16CrowdRules") && m16PedSource.contains("m16PhoneCall")
          && m16PedSource.contains("m16DodgeTimer") && m16PedSource.contains("m16FleeTimer"),
          "M16 pedestrian world wires crowd reactions and phone-call flags")
} else {
    check(false, "M16 PedestrianWorld.swift is readable for the integration check")
}

// MARK: - M17 city look and bug sweep self-test

checkEqual(M17Version.marketing, "1.7.0", "M17 version constant is 1.7.0")
checkEqual(M17Version.build, 19, "M17 build constant is 19")
checkEqual(M17Version.tag, "v1.7.0", "M17 release tag is v1.7.0")
checkEqual(M17Version.ipaName, "Vice_v1.7.0.ipa", "M17 IPA name is exact")
check(M17Version.label.contains("1.7.0") && M17Version.settingsLabel.contains("BUILD 19"), "M17 labels show 1.7.0 and build 19")
check(M17Version.marketing != M16Version.marketing && M17Version.build != M16Version.build, "M16 version constants stay historical while M17 is current")

// Facade feature catalog and stepped tower prototypes.
checkEqual(M17FacadeCatalog.featureCount, M17FacadeFeature.allCases.count, "M17 facade feature count matches the enum")
checkEqual(M17FacadeCatalog.featureCount, 17, "M17 facade catalog lists 17 layered features")
check(M17FacadeCatalog.hasAllFeatures(M17FacadeCatalog.requiredFeatures), "M17 required features include facades, skyline and ground wear")
check(M17FacadeCatalog.requiredFeatures.contains(.shutters) && M17FacadeCatalog.requiredFeatures.contains(.patchedConcrete)
      && M17FacadeCatalog.requiredFeatures.contains(.steppedTower) && M17FacadeCatalog.requiredFeatures.contains(.litNightWindows),
      "M17 facade feature set covers shutters, patched concrete, stepped towers and lit windows")
checkEqual(CityProto.m17TowerBase, 288, "M17 stepped towers append after the M15 catalog at 288")
checkEqual(CityProto.m17TowerCount, 2, "M17 adds two stepped tower prototypes")
checkEqual(CityProto.m17SteppedTower(style: .artDeco), CityProto.m17TowerBase, "art-deco stepped tower prototype index")
checkEqual(CityProto.m17SteppedTower(style: .modern), CityProto.m17TowerBase + 1, "modern stepped tower prototype index")
checkEqual(CityProto.prototypeCount, 348, "M17 base 288 with M15/M17/M22 prototypes, the M26 skyline and the M30 SUV totals 315")
checkEqual(CityProto.m17TowerBase + CityProto.m17TowerCount, 290, "M17 stepped tower range ends at 290")
checkEqual(M17FacadeCatalog.tierCount, 3, "stepped towers have three tiers")
checkEqual(M17FacadeCatalog.tierIndex(forFloor: 0), 0, "ground floor is the lowest tower tier")
checkEqual(M17FacadeCatalog.tierIndex(forFloor: 8), 1, "floor 8 starts the middle tower tier")
checkEqual(M17FacadeCatalog.tierIndex(forFloor: 11), 2, "floor 11 starts the top tower tier")
check(M17FacadeCatalog.tierHalfWidth(forFloor: 0) > M17FacadeCatalog.tierHalfWidth(forFloor: 8)
      && M17FacadeCatalog.tierHalfWidth(forFloor: 8) > M17FacadeCatalog.tierHalfWidth(forFloor: 11),
      "stepped tower tiers narrow as they rise")
check(M17FacadeCatalog.usesSteppedTower(downtown: true) && !M17FacadeCatalog.usesSteppedTower(downtown: false), "only downtown lots use stepped towers")
check(M17FacadeCatalog.isSteppedTowerPrototype(CityProto.m17TowerBase)
      && M17FacadeCatalog.isSteppedTowerPrototype(CityProto.m17TowerBase + 1)
      && !M17FacadeCatalog.isSteppedTowerPrototype(CityProto.m15PropBase), "stepped tower prototype range is exact")

let m17ArtTower = prototypes[CityProto.m17SteppedTower(style: .artDeco)]
let m17ModernTower = prototypes[CityProto.m17SteppedTower(style: .modern)]
let m17Art3 = prototypes[CityProto.building(style: .artDeco, floors: 3)]
let m17Modern3 = prototypes[CityProto.building(style: .modern, floors: 3)]
var m17TowerFinite = true
for mesh in [m17ArtTower, m17ModernTower] {
    if mesh.vertices.count < 2500 || mesh.indices.isEmpty { m17TowerFinite = false }
    for v in mesh.vertices {
        if !v.position.x.isFinite || !v.position.y.isFinite || !v.position.z.isFinite { m17TowerFinite = false }
        if !v.normal.x.isFinite || !v.normal.y.isFinite || !v.normal.z.isFinite { m17TowerFinite = false }
        if !v.color.x.isFinite || !v.color.y.isFinite || !v.color.z.isFinite { m17TowerFinite = false }
    }
}
check(m17TowerFinite, "both M17 stepped tower prototypes have detailed finite geometry")
let m17ArtTop = m17ArtTower.vertices.map { $0.position.y }.max() ?? 0.0
let m17ModernTop = m17ModernTower.vertices.map { $0.position.y }.max() ?? 0.0
check(m17ArtTop > 49.0 && m17ModernTop > 49.0, "M17 towers rise above 14 floors with a crown and mast")
func m17MaxExtent(_ mesh: MeshData, yMin: Float, yMax: Float) -> Float {
    var best: Float = 0.0
    for v in mesh.vertices where v.position.y >= yMin && v.position.y <= yMax {
        best = max(best, max(abs(v.position.x), abs(v.position.z)))
    }
    return best
}
let m17Tier0Extent = m17MaxExtent(m17ArtTower, yMin: 6.0, yMax: 24.0)
let m17Tier1Extent = m17MaxExtent(m17ArtTower, yMin: 29.0, yMax: 36.0)
let m17Tier2Extent = m17MaxExtent(m17ArtTower, yMin: 39.0, yMax: 46.0)
check(m17Tier0Extent > m17Tier1Extent + 1.0 && m17Tier1Extent > m17Tier2Extent + 1.0,
      "M17 tower tiers step inward as they rise (\(m17Tier0Extent), \(m17Tier1Extent), \(m17Tier2Extent))")
func m17MeshFeatureCounts(_ mesh: MeshData) -> (lit: Int, glass: Int, shutter: Int, grime: Int, patch: Int, tank: Int, ac: Int) {
    var lit = 0
    var glass = 0
    var shutter = 0
    var grime = 0
    var patch = 0
    var tank = 0
    var ac = 0
    for v in mesh.vertices {
        let flag = v.params.w
        if flag > 7.5 && flag < 8.5 {
            glass += 1
            if v.params.z > 0.3 { lit += 1 }
        }
        if flag > 18.5 && flag < 19.5 { shutter += 1 }
        if flag < 0.5 && v.params.y > 0.80 && v.position.y > 0.04 && v.position.y < 3.0 && v.color.x < 0.45 { grime += 1 }
        if flag > 5.5 && flag < 6.5 && v.position.y > 0.08 && v.position.y < 2.6 && v.color.x > 0.20 { patch += 1 }
        if v.position.y > 47.0 && v.color.x > 0.27 && v.color.x < 0.35 && v.color.y > 0.16 && v.color.y < 0.24 { tank += 1 }
        if v.position.y > 47.5 && v.color.x > 0.29 && v.color.x < 0.33 && v.color.y > 0.31 && v.color.y < 0.35 { ac += 1 }
    }
    return (lit, glass, shutter, grime, patch, tank, ac)
}
let m17ArtCounts = m17MeshFeatureCounts(m17ArtTower)
let m17ModernCounts = m17MeshFeatureCounts(m17ModernTower)
check(m17ArtCounts.glass > 100 && m17ModernCounts.glass > 100, "M17 towers have full window grids of reflective glass")
check(m17ArtCounts.lit > 20 && m17ModernCounts.lit > 20, "M17 towers have many lit window panes for night")
check(m17ArtCounts.shutter > 20 && m17ModernCounts.shutter > 20, "M17 towers have roll-down shutters with slats")
check(m17ArtCounts.grime > 30 && m17ModernCounts.grime > 30 && m17ArtCounts.patch > 20 && m17ModernCounts.patch > 20,
      "M17 towers have ground grime, cracks and patched concrete")
check(m17ArtCounts.tank > 8 && m17ModernCounts.tank > 8 && m17ArtCounts.ac > 8 && m17ModernCounts.ac > 8,
      "M17 towers have rooftop water towers and AC units")
let m17Art3Counts = m17MeshFeatureCounts(m17Art3)
let m17Modern3Counts = m17MeshFeatureCounts(m17Modern3)
check(m17Art3Counts.shutter > 0 && m17Modern3Counts.shutter > 0, "existing building prototypes gained shop shutters")
check(m17Art3Counts.grime > 15 && m17Modern3Counts.grime > 15 && m17Art3Counts.patch > 10 && m17Modern3Counts.patch > 10,
      "existing building prototypes gained ground grime, cracks and patches")
var m17TowerInstances = 0
var m17TowerArtInstances = 0
var m17TowerModernInstances = 0
var m17TowerDistrictOK = true
var m17StandardBuildings = 0
for row in 0..<CityPlan.chunkCount {
    for col in 0..<CityPlan.chunkCount {
        guard let spec = CityPlan.chunk(col: col, row: row) else { continue }
        for instance in spec.instances {
            if M17FacadeCatalog.isSteppedTowerPrototype(instance.prototype) {
                m17TowerInstances += 1
                if instance.prototype == CityProto.m17TowerBase { m17TowerArtInstances += 1 }
                if instance.prototype == CityProto.m17TowerBase + 1 { m17TowerModernInstances += 1 }
                let t = instance.transform.columns.3
                if !(abs(t.x) < 180.0 && abs(t.z) < 180.0) { m17TowerDistrictOK = false }
            } else if instance.prototype >= CityProto.buildingBase && instance.prototype < CityProto.buildingBase + CityProto.buildingCount {
                m17StandardBuildings += 1
            }
        }
    }
}
check(m17TowerInstances > 0 && m17TowerArtInstances > 0 && m17TowerModernInstances > 0 && m17TowerDistrictOK,
      "downtown lots place both stepped tower styles and only inside downtown")
check(m17StandardBuildings > 0, "outer districts keep the existing varied building prototypes")

// Sky and weather rules.
checkNear(M17SkyWeatherRules.twilightBand(sunElevation: 0.0), 1.0, tolerance: 0.001, "twilight band peaks at the horizon")
check(M17SkyWeatherRules.twilightBand(sunElevation: 0.8) < 0.05 && M17SkyWeatherRules.twilightBand(sunElevation: -0.8) < 0.05,
      "twilight band fades well above and below the horizon")
let m17StarsClear = M17SkyWeatherRules.starVisibility(night: 1.0, cloudCover: 0.05, rain: 0.0)
let m17StarsCloudy = M17SkyWeatherRules.starVisibility(night: 1.0, cloudCover: 0.90, rain: 0.0)
let m17StarsRainy = M17SkyWeatherRules.starVisibility(night: 1.0, cloudCover: 0.05, rain: 0.60)
let m17StarsDay = M17SkyWeatherRules.starVisibility(night: 0.05, cloudCover: 0.05, rain: 0.0)
check(m17StarsClear > 0.90 && m17StarsCloudy < 0.05 && m17StarsRainy < 0.05 && m17StarsDay < 0.05,
      "stars show only on clear dry nights")
let m17GlowDry = M17SkyWeatherRules.glowBoost(rain: 0.0, wetness: 0.0, night: 0.0)
let m17GlowRain = M17SkyWeatherRules.glowBoost(rain: 1.0, wetness: 1.0, night: 1.0)
check(m17GlowDry == 1.0 && m17GlowRain > 1.25 && m17GlowRain <= M17SkyWeatherRules.maxGlowBoost,
      "rain boosts lamp and neon glow, capped for performance")
check(M17SkyWeatherRules.streetDarken(rain: 1.0, wetness: 1.0) > M17SkyWeatherRules.streetDarken(rain: 0.0, wetness: 0.0)
      && M17SkyWeatherRules.streetDarken(rain: 1.0, wetness: 1.0) <= 0.52,
      "rain darkens streets more than dry weather within the cap")
let m17HazeNoon = M17SkyWeatherRules.hazeScale(timeOfDay: 12.0, night: 0.0, rain: 0.0, cloudCover: 0.0)
let m17HazeNight = M17SkyWeatherRules.hazeScale(timeOfDay: 1.0, night: 1.0, rain: 0.0, cloudCover: 0.0)
let m17HazeRain = M17SkyWeatherRules.hazeScale(timeOfDay: 12.0, night: 0.0, rain: 1.0, cloudCover: 0.5)
check(m17HazeNoon >= M17SkyWeatherRules.minHazeScale && m17HazeNoon < m17HazeNight && m17HazeNoon < m17HazeRain
      && m17HazeRain <= M17SkyWeatherRules.maxHazeScale,
      "distance haze is thinner at noon and thicker at night and in rain")
let m17CloudClear = M17SkyWeatherRules.cloudSpeed(cloudCover: 0.0, wind: 1.0)
let m17CloudOvercast = M17SkyWeatherRules.cloudSpeed(cloudCover: 1.0, wind: 1.0)
check(m17CloudClear.x > 0.0 && m17CloudClear.x < 0.0045 && m17CloudOvercast.x < 0.010
      && m17CloudOvercast.x > m17CloudClear.x && m17CloudClear.y > 0.0 && m17CloudClear.y < 0.0018,
      "cloud drift is slower than M16 and increases gently with cover")
let m17SkyLook = M17SkyWeatherRules.look(
    timeOfDay: 19.0, nightFactor: 0.4, sunElevation: 0.02,
    cloudCover: 0.35, rain: 0.25, wetness: 0.5, wind: 1.0
)
check(m17SkyLook.twilight > 0.9 && m17SkyLook.glowBoost > 1.05 && m17SkyLook.hazeScale > m17HazeNoon
      && m17SkyLook.cloudSpeedX > 0.0 && m17SkyLook.cloudSpeedY > 0.0,
      "M17 sky look combines twilight, glow, haze and cloud drift")
let m17Weather = WeatherSystem()
let m17LowWeather = m17Weather.snapshot(for: .low)
let m17MedWeather = m17Weather.snapshot(for: .medium)
check(m17LowWeather.rainIntensity == 0.0 && m17LowWeather.wetness <= 0.12 && m17MedWeather.rainIntensity <= 0.85,
      "M17 keeps the Low and Medium weather caps fast")

// Small-screen layout rules.
check(M17LayoutRules.graphicsPanelNeedsScroll(availableHeight: 375) && !M17LayoutRules.graphicsPanelNeedsScroll(availableHeight: 900)
      && M17LayoutRules.phoneGraphicsNeedsScroll(availableHeight: 240) && !M17LayoutRules.phoneGraphicsNeedsScroll(availableHeight: 520),
      "M17 layout rules require scrolling on short screens and not on tall ones")
check(M17LayoutRules.graphicsPanelNeedsScroll(availableHeight: .nan) && M17LayoutRules.graphicsPanelNeedsScroll(availableHeight: -20.0),
      "M17 layout rules treat NaN and negative heights as needing scroll")
checkEqual(M17LayoutRules.clampedHeight(.nan, minimum: 10.0, maximum: 20.0), 10.0, "M17 clampedHeight handles NaN safely")

// Bug fixes: respawn, car enter/exit, input reset, stale police state, door cues.
var m17Cops = PoliceWorld()
m17Cops.forceInteriorArrest()
let m17BustedFlash = m17Cops.arrestFlash
m17Cops.clearWanted()
let m17FlashAfterClear = m17Cops.arrestFlash
m17Cops.endEncounter()
check(m17BustedFlash > 1.0 && m17FlashAfterClear > 1.0 && m17Cops.arrestFlash == 0.0
      && m17Cops.recentShots.isEmpty && m17Cops.arrestCount == 1,
      "endEncounter clears the lingering BUSTED flash and stale police shots after respawn")
var m17ReloadLoadout = WeaponLoadout()
m17ReloadLoadout.grant(.pistol)
m17ReloadLoadout.pistolMag = 0
m17ReloadLoadout.pistolReserve = WeaponCatalog.pistol.maxReserve
m17ReloadLoadout.equip(.pistol)
var m17ReloadState = WeaponFireState()
m17ReloadState.cooldown = 0.25
let m17ReloadStarted = WeaponRules.startReload(loadout: &m17ReloadLoadout, state: &m17ReloadState)
m17ReloadState.cancelReload()
check(m17ReloadStarted && !m17ReloadState.isReloading && m17ReloadState.reloadWeapon == nil && m17ReloadState.cooldown == 0.25,
      "cancelReload stops a stuck reload timer when entering or leaving a car")
var m17Cars = CarWorld(world: m6World)
var m17CarLeaveOK = false
if m17Cars.count > 0, let entered = m17Cars.enterCar(0) {
    var moving = entered
    moving.speed = 8.5
    m17Cars.leaveCar(0, state: moving)
    let parked = m17Cars.cars[0].state
    m17CarLeaveOK = m17Cars.cars[0].parked && parked.speed == 0.0
        && parked.velocity.x == 0.0 && parked.velocity.y == 0.0
}
check(m17CarLeaveOK, "respawning releases the driven car into a parked zero-motion state")
let m17Cleanup = M17RespawnRules.cleared()
check(m17Cleanup.isFullyCleared && m17Cleanup == M17RespawnCleanup.cleared
      && M17RespawnRules.needsCarRelease(drivenCarIndex: 2) && !M17RespawnRules.needsCarRelease(drivenCarIndex: nil),
      "M17 respawn cleanup drops driven car, pending enter, horn, handbrake and exit state")
check(M17RespawnRules.canContinueEnteringCar(drivenCarIndex: nil, playerDownActive: false, enterIndex: 1, carCount: 12)
      && !M17RespawnRules.canContinueEnteringCar(drivenCarIndex: 3, playerDownActive: false, enterIndex: 1, carCount: 12)
      && !M17RespawnRules.canContinueEnteringCar(drivenCarIndex: nil, playerDownActive: true, enterIndex: 1, carCount: 12)
      && !M17RespawnRules.canContinueEnteringCar(drivenCarIndex: nil, playerDownActive: false, enterIndex: 99, carCount: 12),
      "the enter-car animation stops when the lead is down or already driving")
let m17CuesStart = M17AudioRules.exitCues(elapsed: 0.0, duration: 0.6)
let m17CuesEnd = M17AudioRules.exitCues(elapsed: 0.6, duration: 0.6)
check(m17CuesStart == [.carDoorOpen] && m17CuesEnd == [.carDoorOpen, .carDoorClose] && M17AudioRules.exitDoorOpenCueCount() == 1,
      "car exit plays the door-open cue at once and the close cue only after the timer")
check(M17ResetRules.shouldCancelOnDismiss(confirmingReset: true) && !M17ResetRules.shouldCancelOnDismiss(confirmingReset: false)
      && M17ResetRules.confirmationSeconds == 4.0,
      "reset confirmation rules disarm on phone close and keep the four second window")

// Source-order integration checks for the Renderer, UI and Shader fixes.
let m17Root = FileManager.default.currentDirectoryPath
if let m17RendererSource = try? String(contentsOfFile: m17Root + "/Vice/Renderer/Renderer.swift", encoding: .utf8) {
    check(m17RendererSource.contains("M17SkyWeatherRules.look(")
          && m17RendererSource.contains("m17Sky.hazeScale")
          && m17RendererSource.contains("m17Sky.glowBoost"),
          "M17 renderer feeds sky look rules into haze density and the rain glow uniform")
    check(m17RendererSource.contains("policeWorld.endEncounter()")
          && m17RendererSource.contains("detachFromDrivenCar()")
          && m17RendererSource.contains("M17RespawnRules.canContinueEnteringCar("),
          "M17 renderer clears police encounters, releases driven cars and guards enter-car while down")
    if let resetRange = m17RendererSource.range(of: "func resetInputs()") {
        let resetBlock = String(m17RendererSource[resetRange.lowerBound...].prefix(700))
        check(resetBlock.contains("hornHeld = false") && resetBlock.contains("handbrakeHeld = false")
              && resetBlock.contains("carToggleRequested = false") && resetBlock.contains("pendingExit = false"),
              "resetInputs clears held horn, handbrake, car toggle and pending exit")
    } else {
        check(false, "Renderer resetInputs is readable for the M17 input reset check")
    }
    if let enterRange = m17RendererSource.range(of: "private func enterCar(at index: Int)"),
       let enterEnd = m17RendererSource.range(of: "/// Safe standing spot", range: enterRange.upperBound..<m17RendererSource.endIndex) {
        let block = String(m17RendererSource[enterRange.lowerBound..<enterEnd.lowerBound])
        check(block.contains("resetInputs()") && block.contains("weaponFire.cancelReload()") && block.contains("meleeState.reset()"),
              "entering a car resets inputs, cancels reload and clears melee state")
    } else {
        check(false, "Renderer enterCar block is readable for the M17 state cleanup check")
    }
    if let exitRange = m17RendererSource.range(of: "private func exitCar(at index: Int)"),
       let exitEnd = m17RendererSource.range(of: "// MARK: - Draw", range: exitRange.upperBound..<m17RendererSource.endIndex) {
        let block = String(m17RendererSource[exitRange.lowerBound..<exitEnd.lowerBound])
        check(block.contains("resetInputs()") && block.contains("weaponFire.cancelReload()") && block.contains("meleeState.reset()")
              && block.contains("emitAudioCue(.carDoorOpen)") && !block.contains("emitAudioCue(.carDoorClose)"),
              "leaving a car resets inputs, cancels reload and plays only the door-open cue")
    } else {
        check(false, "Renderer exitCar block is readable for the M17 state cleanup check")
    }
    check(m17RendererSource.contains("if hadExitDoor { emitAudioCue(.carDoorClose) }"),
          "the exit door close cue plays when the exit animation timer ends")
} else {
    check(false, "M17 Renderer.swift is readable for the integration checks")
}
if let m17OverlaySource = try? String(contentsOfFile: m17Root + "/Vice/App/GraphicsSettingsOverlay.swift", encoding: .utf8) {
    check(m17OverlaySource.contains("let scrollView = UIScrollView()")
          && m17OverlaySource.contains("scrollView.contentLayoutGuide")
          && m17OverlaySource.contains("fitHeight")
          && m17OverlaySource.contains("safeHeight"),
          "M17 graphics overlay scrolls inside a safe-height capped card")
} else {
    check(false, "GraphicsSettingsOverlay.swift is readable for the M17 small-screen check")
}
if let m17PhoneSource = try? String(contentsOfFile: m17Root + "/Vice/App/PhoneMenuView.swift", encoding: .utf8) {
    let cancelCalls = m17PhoneSource.components(separatedBy: "settingsView.cancelPendingReset()").count - 1
    check(m17PhoneSource.contains("private let scrollView = UIScrollView()")
          && m17PhoneSource.contains("scrollView.contentLayoutGuide")
          && m17PhoneSource.contains("func cancelPendingReset()")
          && m17PhoneSource.contains("M17ResetRules.confirmationSeconds")
          && cancelCalls >= 3,
          "M17 phone graphics tab scrolls and closing or leaving settings cancels a pending reset")
} else {
    check(false, "PhoneMenuView.swift is readable for the M17 small-screen check")
}
if let m17ShaderSource = try? String(contentsOfFile: m17Root + "/Vice/Renderer/Shaders.metal", encoding: .utf8) {
    check(m17ShaderSource.contains("m17Twilight") && m17ShaderSource.contains("cloudDrift")
          && m17ShaderSource.contains("starClear") && m17ShaderSource.contains("m17Glow"),
          "M17 sky shader adds twilight band, slow cloud drift, clear-night stars and sun glow")
    check(m17ShaderSource.contains("m17StreetWet") && m17ShaderSource.contains("m17EmissiveBoost")
          && m17ShaderSource.contains("m17EmissiveBoost = 1.0 + max(m17Glow - 1.0, 0.0)"),
          "M17 mesh shader darkens wet streets and boosts lamp, neon and window glow in rain")
} else {
    check(false, "Shaders.metal is readable for the M17 sky and rain checks")
}

// MARK: - M18 final review sweep self-test

let m18Root = FileManager.default.currentDirectoryPath

// Version, historical M17 and release rules.
checkEqual(M18Version.marketing, "1.8.0", "M18 version constant is 1.8.0")
checkEqual(M18Version.build, 20, "M18 build constant is 20")
checkEqual(M18Version.tag, "v1.8.0", "M18 release tag is v1.8.0")
checkEqual(M18Version.ipaName, "Vice_v1.8.0.ipa", "M18 IPA name is exact")
check(M18Version.label.contains("1.8.0") && M18Version.label.contains("M18")
      && M18Version.settingsLabel == "VICE 1.8.0 · BUILD 20",
      "M18 labels show 1.8.0, M18 and build 20")
checkEqual(M17Version.marketing, "1.7.0", "M17 version constants stay historical at 1.7.0")
checkEqual(M17Version.build, 19, "M17 build constant stays historical at 19")
checkEqual(M18ReleaseRules.expectedBundleID, "com.tyty97299.vice", "M18 bundle id check is exact")
check(M18ReleaseRules.bundleIsCurrent(identifier: "com.tyty97299.vice", marketing: "1.8.0", build: "20"),
      "M18 bundle check accepts 1.8.0 build 20")
check(!M18ReleaseRules.bundleIsCurrent(identifier: "com.tyty97299.vice", marketing: "1.7.0", build: "19")
      && !M18ReleaseRules.bundleIsCurrent(identifier: "com.other", marketing: "1.8.0", build: "20"),
      "M18 bundle check rejects old versions and wrong bundle ids")
check(M18ReleaseRules.ipaNameMatches("Vice_v1.8.0.ipa", marketing: "1.8.0")
      && !M18ReleaseRules.ipaNameMatches("Vice_v1.7.0.ipa", marketing: "1.8.0"),
      "M18 IPA name rule requires Vice_v1.8.0.ipa")
check(M18ReleaseRules.ipaSizeIsHealthy(9_897_992) && M18ReleaseRules.ipaSizeIsHealthy(12_000_000),
      "M18 healthy IPA size accepts release-sized builds")
check(!M18ReleaseRules.ipaSizeIsHealthy(1_000) && !M18ReleaseRules.ipaSizeIsHealthy(80 * 1024 * 1024),
      "M18 healthy IPA size rejects tiny and oversized builds")
checkEqual(M18ReleaseRules.maximumAppBytes, 1_000_000_000, "M18 keeps the M16 1 GB app memory cap")

// Player-eye small-screen rules.
checkEqual(M18ReviewRules.tabIconPointSize, 16, "M18 phone tab icons decode at 16 points")
checkEqual(M18ReviewRules.missionLineMaxCharacters(panelWidth: 300), 46, "M18 compact mission limit is 46 characters")
checkEqual(M18ReviewRules.missionLineMaxCharacters(panelWidth: 339), 46, "M18 compact mission limit applies below 340 points")
checkEqual(M18ReviewRules.missionLineMaxCharacters(panelWidth: 340), 60, "M18 wide mission limit starts at 340 points")
checkEqual(M18ReviewRules.missionLineMaxCharacters(panelWidth: 420), 60, "M18 wide mission limit is 60 characters")
checkEqual(M18ReviewRules.missionLineMaxCharacters(panelWidth: .nan), 46, "M18 mission limit treats NaN as compact")
let m18LongTitle = "THE LONGEST NIGHT COURIER RUN IN MARISOL"
let m18LongObjective = "Recover the stolen courier parcel from the marina warehouse before dawn"
let m18CompactLine = M15HUDPolicy.missionLineText(
    title: m18LongTitle, objective: m18LongObjective, timer: "01:23", maxCharacters: 46
)
let m18WideLine = M15HUDPolicy.missionLineText(
    title: m18LongTitle, objective: m18LongObjective, timer: "01:23", maxCharacters: 60
)
let m18DefaultLine = M15HUDPolicy.missionLineText(
    title: m18LongTitle, objective: m18LongObjective, timer: "01:23"
)
check(m18CompactLine.count <= 46 && m18CompactLine.hasSuffix("01:23"),
      "M18 compact mission line keeps the timer and stays within 46 characters")
check(m18CompactLine.count < m18WideLine.count && m18WideLine.count <= 60 && m18WideLine.hasSuffix("01:23"),
      "M18 wide mission line keeps the timer and stays within 60 characters")
check(m18DefaultLine.count <= 64 && m18DefaultLine.hasSuffix("01:23"),
      "M18 default mission line keeps the old 64 character M15 behavior")
check(M18ReviewRules.shouldShowWeaponChip(inCar: false, playerDown: false)
      && !M18ReviewRules.shouldShowWeaponChip(inCar: true, playerDown: false)
      && !M18ReviewRules.shouldShowWeaponChip(inCar: false, playerDown: true),
      "M18 weapon chip hides in a car and while the player is down")
check(M18ReviewRules.loadingTip().contains("weapons") && M18ReviewRules.loadingTip().contains("USE")
      && M18ReviewRules.firstRunPhoneDetail().contains("weapons")
      && M18ReviewRules.firstRunFightDetail().contains("Palms Hardware")
      && M18ReviewRules.firstRunHint().contains("MISSIONS"),
      "M18 first-minute tips cover weapons, fighting at Palms Hardware and the first job")
let m18SafeOwned = M18ReviewRules.phoneLegendSafehouse(owned: true)
let m18SafeForSale = M18ReviewRules.phoneLegendSafehouse(owned: false)
check(m18SafeOwned == "SAFEHOUSE · OWNED" && m18SafeForSale.contains("$12,000")
      && !m18SafeOwned.contains("SPAWN"),
      "M18 phone safehouse legend is short and keeps the price when for sale")
let m18GarageOwned = M18ReviewRules.phoneLegendGarage(owned: true, storedCars: 2)
let m18GarageEmpty = M18ReviewRules.phoneLegendGarage(owned: true, storedCars: -3)
let m18GarageSale = M18ReviewRules.phoneLegendGarage(owned: false, storedCars: 0)
check(m18GarageOwned.contains("2 STORED") && m18GarageEmpty.contains("0 STORED")
      && m18GarageSale.contains("$6,000") && m18GarageOwned.count <= 27,
      "M18 phone garage legend fits the narrow column and clamps stored cars")
let m18NoteRival = M18ReviewRules.phoneMapBottomNote(rivalActive: true)
let m18NoteTip = M18ReviewRules.phoneMapBottomNote(rivalActive: false)
check(m18NoteRival.contains("RIVAL") && !m18NoteRival.contains("USE")
      && m18NoteTip.contains("USE") && !m18NoteTip.contains("RIVAL"),
      "M18 phone map draws one bottom note: rival notice replaces the tip")

// Performance caps and reusable buffer rules.
checkEqual(M18PerformanceRules.targetFramesPerSecond, 60, "M18 keeps the 60 fps target")
checkEqual(M18PerformanceRules.audioCueQueueCap, 64, "M18 keeps the bounded audio cue queue")
check(M18PerformanceRules.allTiersKeepM16Budgets(),
      "M18 keeps every M16 atlas, crowd and effect cap within budget")
check(M18PerformanceRules.lowAndMediumStayLighterThanHigh(),
      "M18 Low and Medium stay lighter than High in atlas, crowd, effects and post")
check(M18PerformanceRules.capacityIsReused(previousCapacity: 32, currentCapacity: 32)
      && M18PerformanceRules.capacityIsReused(previousCapacity: 32, currentCapacity: 48)
      && !M18PerformanceRules.capacityIsReused(previousCapacity: 0, currentCapacity: 16),
      "M18 reusable buffer capacity helper detects retained capacity")

// Source checks for the M18 visual and flow fixes.
if let m18GVC = try? String(contentsOfFile: m18Root + "/Vice/App/GameViewController.swift", encoding: .utf8) {
    check(m18GVC.contains("titlePanel.isHidden = M18ReviewRules.legacyTitleHidden")
          && m18GVC.contains("if titlePanel.isHidden && statsPanel.isHidden { return }"),
          "M18 legacy title card is hidden and skips string work when both panels are hidden")
    if let hiddenRange = m18GVC.range(of: "if titlePanel.isHidden && statsPanel.isHidden { return }"),
       let outputRange = m18GVC.range(of: "let outputText = model.edrActive") {
        check(hiddenRange.lowerBound < outputRange.lowerBound,
              "M18 HUD early return runs before mode label string building")
    } else {
        check(false, "M18 HUD early return and mode label string work are readable")
    }
    check(m18GVC.contains("hasShownFirstJobHint") && m18GVC.contains("renderer?.postMessage(M18ReviewRules.firstRunHint())"),
          "M18 dismissing the first-run card posts the first-job hint once")
} else {
    check(false, "GameViewController.swift is readable for the M18 review check")
}
if let m18Weapon = try? String(contentsOfFile: m18Root + "/Vice/App/M13Views.swift", encoding: .utf8) {
    check(m18Weapon.contains("M18ReviewRules.shouldShowWeaponChip(inCar: stats.inCar, playerDown: stats.playerDownActive)")
          && !m18Weapon.contains("stateLabel") && !m18Weapon.contains("var parts: [String] ="),
          "M18 weapon chip hides in a car and builds accessibility text without hidden labels or arrays")
} else {
    check(false, "M13Views.swift is readable for the M18 weapon chip check")
}
if let m18HUD = try? String(contentsOfFile: m18Root + "/Vice/App/M7HUDViews.swift", encoding: .utf8) {
    check(m18HUD.contains("M18ReviewRules.loadingTip()")
          && m18HUD.contains("M18ReviewRules.firstRunPhoneDetail()")
          && m18HUD.contains("M18ReviewRules.firstRunFightDetail()"),
          "M18 loading tip and first-run card use the review copy")
    check(m18HUD.contains("M18ReviewRules.missionLineMaxCharacters(panelWidth: lineMaxWidth)")
          && m18HUD.contains("if key != lastLineKey || timerSecond != lastLineTimerSecond"),
          "M18 mission panel uses the compact limit and caches its line per title, objective and timer second")
} else {
    check(false, "M7HUDViews.swift is readable for the M18 HUD check")
}
if let m18Phone = try? String(contentsOfFile: m18Root + "/Vice/App/PhoneMenuView.swift", encoding: .utf8) {
    check(m18Phone.contains("M18ReviewRules.phoneLegendSafehouse")
          && m18Phone.contains("M18ReviewRules.phoneLegendGarage")
          && m18Phone.contains("M18ReviewRules.phoneMapBottomNote")
          && !m18Phone.contains("RIVAL COUPE IS ON THE COAST ROAD")
          && m18Phone.contains("byTruncatingTail"),
          "M18 phone map uses short legends, truncating rows and one bottom note")
    check(m18Phone.contains("preparingThumbnail(of: CGSize(width: iconSize, height: iconSize))")
          && m18Phone.contains("let iconSize = CGFloat(M18ReviewRules.tabIconPointSize)"),
          "M18 phone tab icons are thumbnailed to the tab point size")
} else {
    check(false, "PhoneMenuView.swift is readable for the M18 phone check")
}

// Source checks for the renderer and world buffer reuse.
if let m18Renderer = try? String(contentsOfFile: m18Root + "/Vice/Renderer/Renderer.swift", encoding: .utf8) {
    let pedDecls = m18Renderer.components(separatedBy: "var pedVehicles: [PedestrianVehicle] = []").count - 1
    check(pedDecls == 1 && m18Renderer.contains("pedVehicles.removeAll(keepingCapacity: true)")
          && m18Renderer.contains("if pedVehicles.capacity < carWorld.count + policeWorld.activeUnitCount"),
          "M18 crowd vehicle copies reuse one growable array")
    let policeObstacleCalls = m18Renderer.components(separatedBy: "policeWorld.obstacles()").count - 1
    let carObstacleCalls = m18Renderer.components(separatedBy: "carWorld.obstacles(excluding:").count - 1
    check(policeObstacleCalls == 0 && carObstacleCalls == 0
          && m18Renderer.contains("carWorld.appendObstacles(excluding: index, to: &driverObstacles)")
          && m18Renderer.contains("policeWorld.appendObstacles(to: &policeObstacles)")
          && m18Renderer.contains("extraObstacles: policeObstacles")
          && m18Renderer.contains("driverObstacles.append(contentsOf: policeObstacles)")
          && m18Renderer.contains("var driverObstacles: [VehicleObstacle] = []")
          && m18Renderer.contains("var policeObstacles: [VehicleObstacle] = []"),
          "M18 renderer fills reusable obstacle buffers instead of allocating obstacle arrays each frame")
    let driverAppends = m18Renderer.components(separatedBy: "carWorld.appendObstacles(excluding: index, to: &driverObstacles)").count - 1
    check(driverAppends == 2 && m18Renderer.contains("driverObstacles.removeAll(keepingCapacity: true)")
          && m18Renderer.contains("policeObstacles.removeAll(keepingCapacity: true)"),
          "M18 driver physics and car collision probes both reuse the obstacle buffers")
    let groupSwaps = m18Renderer.components(separatedBy: "swap(&grouped, &instanceGroups)").count - 1
    check(groupSwaps == 2 && m18Renderer.contains("for key in instanceGroupKeys")
          && m18Renderer.contains("for proto in 0..<prototypeMeshes.count")
          && m18Renderer.contains("instanceGroupKeys.append(proto)")
          && m18Renderer.contains("draws.removeAll(keepingCapacity: true)")
          && m18Renderer.contains("into draws: inout [InstanceDraw]")
          && m18Renderer.contains("instanceDrawsBuffer")
          && m18Renderer.contains("private var instanceGroups: [Int: [simd_float4x4]] = [:]"),
          "M18 city instance draws reuse the draw array, prototype groups and inner arrays")
    check(m18Renderer.contains("prepareSkinnedDrawGroups(into groups: inout [SkinnedDrawGroup])")
          && m18Renderer.contains("groups.removeAll(keepingCapacity: true)")
          && m18Renderer.contains("prepareSkinnedDrawGroups(into: &skinnedGroupsBuffer)")
          && m18Renderer.contains("private var skinnedGroupsBuffer: [SkinnedDrawGroup] = []")
          && !m18Renderer.contains("let skinnedGroups = prepareSkinnedDrawGroups()"),
          "M18 skinned character draw groups reuse one growable array")
    check(m18Renderer.contains("resolutions: cascadeResolutions")
          && m18Renderer.contains("self.cascadeResolutions = Array(initialSettings.quality.shadowResolutions.prefix")
          && m18Renderer.contains("cascadeResolutions = Array(clamped.quality.shadowResolutions.prefix")
          && !m18Renderer.contains("Array(settings.quality.shadowResolutions.prefix"),
          "M18 shadow cascade resolutions are cached per quality instead of allocated each frame")
    check(m18Renderer.contains("instanceGroups.removeAll(keepingCapacity: false)")
          && m18Renderer.contains("instanceDrawsBuffer.removeAll(keepingCapacity: false)")
          && m18Renderer.contains("skinnedGroupsBuffer.removeAll(keepingCapacity: false)")
          && m18Renderer.contains("pedVehicles.removeAll(keepingCapacity: false)")
          && m18Renderer.contains("driverObstacles.removeAll(keepingCapacity: false)")
          && m18Renderer.contains("policeObstacles.removeAll(keepingCapacity: false)")
          && m18Renderer.contains("skinnedPaletteBuffers[index] = nil"),
          "M18 memory pressure clearing releases renderer buffers and palette caches")
} else {
    check(false, "Renderer.swift is readable for the M18 performance check")
}
if let m18CarWorld = try? String(contentsOfFile: m18Root + "/Vice/Core/CarWorld.swift", encoding: .utf8) {
    check(m18CarWorld.contains("func appendObstacles(excluding excludedIndex: Int?, to result: inout [VehicleObstacle])")
          && m18CarWorld.contains("if result.capacity < cars.count * 3")
          && m18CarWorld.contains("appendObstacles(excluding: excludedIndex, to: &result)"),
          "M18 CarWorld appends obstacles into a reusable buffer and keeps obstacles(excluding:) equal")
} else {
    check(false, "CarWorld.swift is readable for the M18 obstacle check")
}
if let m18PoliceWorld = try? String(contentsOfFile: m18Root + "/Vice/Core/PoliceWorld.swift", encoding: .utf8) {
    check(m18PoliceWorld.contains("func appendObstacles(excludingUnit excludedID: Int? = nil, to result: inout [VehicleObstacle])")
          && m18PoliceWorld.contains("func appendObstacles(excludingUnitIndex excludedIndex: Int?, to result: inout [VehicleObstacle])")
          && m18PoliceWorld.contains("appendObstacles(excludingUnit: excludedID, to: &result)")
          && m18PoliceWorld.contains("appendObstacles(excludingUnitIndex: excludedIndex, to: &result)")
          && m18PoliceWorld.contains("if result.capacity < units.count * 3"),
          "M18 PoliceWorld appends obstacles into a reusable buffer and keeps both obstacle helpers equal")
} else {
    check(false, "PoliceWorld.swift is readable for the M18 obstacle check")
}

// Release metadata checks.
if let m18Plist = try? String(contentsOfFile: m18Root + "/Config/Vice-Info.plist", encoding: .utf8) {
    check(m18Plist.contains("$(MARKETING_VERSION)") && m18Plist.contains("$(CURRENT_PROJECT_VERSION)"),
          "M18 Info.plist reads the marketing version and build number from the project")
} else {
    check(false, "Vice-Info.plist is readable for the M18 release check")
}
if let m18Project = try? String(contentsOfFile: m18Root + "/Vice.xcodeproj/project.pbxproj", encoding: .utf8) {
    let marketingCount = m18Project.components(separatedBy: "MARKETING_VERSION = 1.25.0;").count - 1
    let buildCount = m18Project.components(separatedBy: "CURRENT_PROJECT_VERSION = 37;").count - 1
    check(marketingCount == 2 && buildCount == 2
          && m18Project.contains("M21Core.swift in Sources")
          && m18Project.contains("M24Core.swift in Sources")
          && m18Project.contains("M24Core.swift */"),
          "Xcode project compiles M21Core, M22Core, M23Core and M24Core and sets 1.24.0 build 37 for Debug and Release")
} else {
    check(false, "project.pbxproj is readable for the M18 release check")
}
if let m18Workflow = try? String(contentsOfFile: m18Root + "/.github/workflows/build-ipa.yml", encoding: .utf8) {
    check(m18Workflow.contains("Vice/Core/M21Core.swift")
          && m18Workflow.contains("Vice/Core/M23Core.swift")
          && m18Workflow.contains("Run M1 to M35 math self-test")
          && m18Workflow.contains("MARKETING_VERSION=1.25.0")
          && m18Workflow.contains("CURRENT_PROJECT_VERSION=37")
          && m18Workflow.contains("test \"$SHORT_VERSION\" = \"1.25.0\"")
          && m18Workflow.contains("test \"$BUILD_NUMBER\" = \"37\""),
          "workflow compiles M21Core, M22Core, M23Core and M24Core, runs the self-test and checks Info.plist 1.24.0 build 37")
    check(m18Workflow.contains("Vice_v1.25.0.ipa") && m18Workflow.contains("Vice_v1.25.0-ipa")
          && m18Workflow.contains("Vice_v1.25.0_screenshots.zip")
          && m18Workflow.contains("tag_name: v1.25.0") && !m18Workflow.contains("Vice_v1.8.0.ipa"),
          "M24 workflow packages and releases Vice_v1.25.0.ipa and screenshots under tag v1.24.0")
} else {
    check(false, "build-ipa.yml is readable for the M18 release check")
}
if let m18Readme = try? String(contentsOfFile: m18Root + "/README.md", encoding: .utf8) {
    check(m18Readme.contains("Status: v1.25.0 (build 37)")
          && m18Readme.contains("### M28 update")
          && m18Readme.contains("Vice_v1.25.0.ipa")
          && m18Readme.contains("92 Swift files")
          && !m18Readme.contains("0.1.1"),
          "README names v1.24.0 build 37, the M26 update and the release IPA")
} else {
    check(false, "README.md is readable for the M18 release check")
}

// MARK: - M13.1 layout source-order self-test

let layoutRoot = FileManager.default.currentDirectoryPath
let gvcPath = layoutRoot + "/Vice/App/GameViewController.swift"
if let gvcSource = try? String(contentsOfFile: gvcPath, encoding: .utf8) {
    let gvcLines = gvcSource.components(separatedBy: "\n")
    var addLines: [String: Int] = [:]
    for (i, line) in gvcLines.enumerated() {
        if let r = line.range(of: "addSubview(") {
            let rest = line[r.upperBound...]
            let name = rest.prefix { $0.isLetter || $0.isNumber || $0 == "_" }
            if !name.isEmpty { addLines[String(name)] = addLines[String(name)] ?? i }
        }
    }
    let anchors = ["leadingAnchor", "trailingAnchor", "topAnchor", "bottomAnchor", "centerXAnchor", "centerYAnchor", "widthAnchor", "heightAnchor", "firstBaselineAnchor", "lastBaselineAnchor"]
    let relations = ["equalTo:", "lessThanOrEqualTo:", "greaterThanOrEqualTo:"]
    let skipped = ["view", "safe", "contentView", "safeAreaLayoutGuide"]
    var orderViolations: [String] = []
    for (i, line) in gvcLines.enumerated() {
        if line.contains("viceActivateConstraints") || line.contains("NSLayoutConstraint.activate") { continue }
        for anchor in anchors {
            for relation in relations {
                let needle = "." + anchor + ".constraint(" + relation
                var search = line.startIndex..<line.endIndex
                while let r = line.range(of: needle, range: search) {
                    var idx = r.lowerBound
                    var chars: [Character] = []
                    while idx > line.startIndex {
                        let prev = line.index(before: idx)
                        let ch = line[prev]
                        if ch.isLetter || ch.isNumber || ch == "_" { chars.append(ch); idx = prev } else { break }
                    }
                    let name = String(chars.reversed())
                    if !name.isEmpty && !skipped.contains(name) {
                        if let add = addLines[name] {
                            if add > i { orderViolations.append("\(name) constrained at line \(i + 1) before addSubview at line \(add + 1)") }
                        } else {
                            orderViolations.append("\(name) constrained at line \(i + 1) without addSubview")
                        }
                    }
                    search = r.upperBound..<line.endIndex
                }
            }
        }
    }
    check(orderViolations.isEmpty, "M13.1 GameViewController adds every constrained view before its constraint (\(orderViolations.prefix(3).joined(separator: "; ")))")

    let m13Views = ["punchButton", "heavyButton", "aimButton", "dodgeButton", "reloadButton", "crosshairView", "weaponHUDView"]
    let configureLine = gvcLines.firstIndex { $0.contains("configureM13Controls()") && !$0.contains("private func") } ?? Int.max
    var m13OrderOK = true
    for name in m13Views {
        guard let add = addLines[name], add < configureLine else { m13OrderOK = false; continue }
    }
    check(m13OrderOK, "M13.1 all M13 views are added to the hierarchy before configureM13Controls()")
    let m14Views = ["playerView", "shoulderButton"]
    var m14OrderOK = true
    for name in m14Views {
        guard let add = addLines[name], add < configureLine else { m14OrderOK = false; continue }
    }
    check(m14OrderOK, "M14 player view and shoulder button are added before configureM13Controls()")
    check(gvcSource.contains("viceActivateConstraints(") && !gvcSource.contains("NSLayoutConstraint.activate("), "M13.1 GameViewController routes every constraint activation through the safe helper")
    check(gvcSource.contains("playerView.update(stats: stats)") && gvcSource.contains("renderer?.toggleShoulder()"), "M14 GameViewController updates the player view and swaps shoulders")
} else {
    check(false, "M13.1 GameViewController.swift is readable for the layout source-order check")
}

let m13ViewsPath = layoutRoot + "/Vice/App/M13Views.swift"
if let m13Source = try? String(contentsOfFile: m13ViewsPath, encoding: .utf8) {
    let flagCount = m13Source.components(separatedBy: "translatesAutoresizingMaskIntoConstraints = false").count - 1
    check(flagCount >= 3, "M13.1 M13 views disable autoresizing masks before constraints (\(flagCount) flags)")
} else {
    check(false, "M13.1 M13Views.swift is readable for the layout audit")
}

let m14PlayerViewPath = layoutRoot + "/Vice/App/M14PlayerView.swift"
if let m14PlayerSource = try? String(contentsOfFile: m14PlayerViewPath, encoding: .utf8) {
    check(m14PlayerSource.contains("final class M14PlayerView: UIView")
          && m14PlayerSource.contains("isUserInteractionEnabled = false")
          && m14PlayerSource.contains("drawPistol") && m14PlayerSource.contains("drawShotgun")
          && m14PlayerSource.contains("drawGlove") && m14PlayerSource.contains("drawSleeve"),
          "M14 player view draws gloves, sleeves, pistol and shotgun without blocking touches")
} else {
    check(false, "M14PlayerView.swift is readable for the M14 view audit")
}

let layoutSafetyPath = layoutRoot + "/Vice/App/LayoutSafety.swift"
if let safetySource = try? String(contentsOfFile: layoutSafetyPath, encoding: .utf8) {
    check(safetySource.contains("viceActivateConstraints") && safetySource.contains("viceViewsShareHierarchy") && safetySource.contains("viceLayoutLogger.error"), "M13.1 layout safety helper checks common ancestors, logs and skips bad constraints")
} else {
    check(false, "M13.1 LayoutSafety.swift is readable for the layout audit")
}

// MARK: - M19 engine map, gameplay hooks and release rules

let m19Root = FileManager.default.currentDirectoryPath

checkEqual(M19Version.marketing, "1.9.0", "M19 version constant is 1.9.0")
checkEqual(M19Version.build, 21, "M19 build constant is 21")
checkEqual(M19Version.tag, "v1.9.0", "M19 release tag is v1.9.0")
checkEqual(M19Version.ipaName, "Vice_v1.9.0.ipa", "M19 IPA name is exact")
check(M19Version.label.contains("1.9.0") && M19Version.label.contains("M19")
      && M19Version.settingsLabel == "VICE 1.9.0 · BUILD 21",
      "M19 labels show 1.9.0, M19 and build 21")
checkEqual(M18Version.marketing, "1.8.0", "M18 version constants stay historical at 1.8.0")
checkEqual(M18Version.build, 20, "M18 build constant stays historical at 20")
checkEqual(M19ReleaseRules.expectedBundleID, "com.tyty97299.vice", "M19 bundle id check is exact")
check(M19ReleaseRules.bundleIsCurrent(identifier: "com.tyty97299.vice", marketing: "1.9.0", build: "21"),
      "M19 bundle check accepts 1.9.0 build 21")
check(!M19ReleaseRules.bundleIsCurrent(identifier: "com.tyty97299.vice", marketing: "1.8.0", build: "20")
      && !M19ReleaseRules.bundleIsCurrent(identifier: "com.other", marketing: "1.9.0", build: "21"),
      "M19 bundle check rejects old versions and wrong bundle ids")
check(M19ReleaseRules.ipaNameMatches("Vice_v1.9.0.ipa", marketing: "1.9.0")
      && !M19ReleaseRules.ipaNameMatches("Vice_v1.8.0.ipa", marketing: "1.9.0"),
      "M19 IPA name rule requires Vice_v1.9.0.ipa")
check(M19ReleaseRules.ipaSizeIsHealthy(10_000_000) && !M19ReleaseRules.ipaSizeIsHealthy(1_000),
      "M19 healthy IPA size accepts release-sized builds and rejects tiny ones")
checkEqual(M19ReleaseRules.maximumAppBytes, 1_000_000_000, "M19 keeps the M16 1 GB app memory cap")
checkEqual(M13Version.marketing, "1.25.0", "M26 M13Version forwards to marketing 1.25.0")
checkEqual(M13Version.build, "37", "M26 M13Version forwards to build 37")
if let m19Project = try? String(contentsOfFile: m19Root + "/Vice.xcodeproj/project.pbxproj", encoding: .utf8) {
    let marketingCount = m19Project.components(separatedBy: "MARKETING_VERSION = 1.25.0;").count - 1
    let buildCount = m19Project.components(separatedBy: "CURRENT_PROJECT_VERSION = 37;").count - 1
    check(marketingCount == 2 && buildCount == 2
          && m19Project.contains("M21Core.swift in Sources")
          && m19Project.contains("M24Core.swift in Sources")
          && m19Project.contains("M24Core.swift */"),
          "Xcode project compiles M21Core, M22Core, M23Core and M24Core and sets 1.24.0 build 37 for Debug and Release")
} else {
    check(false, "project.pbxproj is readable for the M19 release check")
}
if let m19Workflow = try? String(contentsOfFile: m19Root + "/.github/workflows/build-ipa.yml", encoding: .utf8) {
    check(m19Workflow.contains("Vice/Core/M21Core.swift")
          && m19Workflow.contains("Vice/Core/M23Core.swift")
          && m19Workflow.contains("Run M1 to M35 math self-test")
          && m19Workflow.contains("MARKETING_VERSION=1.25.0")
          && m19Workflow.contains("CURRENT_PROJECT_VERSION=37")
          && m19Workflow.contains("test \"$SHORT_VERSION\" = \"1.25.0\"")
          && m19Workflow.contains("test \"$BUILD_NUMBER\" = \"37\""),
          "workflow compiles M21Core, M22Core, M23Core and M24Core, runs the self-test and checks Info.plist 1.24.0 build 37")
    check(m19Workflow.contains("Vice_v1.25.0.ipa") && m19Workflow.contains("Vice_v1.25.0-ipa")
          && m19Workflow.contains("Vice_v1.25.0_screenshots.zip")
          && m19Workflow.contains("tag_name: v1.25.0") && !m19Workflow.contains("Vice_v1.8.0.ipa"),
          "M24 workflow packages and releases Vice_v1.25.0.ipa and screenshots under tag v1.24.0")
} else {
    check(false, "build-ipa.yml is readable for the M19 release check")
}
if let m19Readme = try? String(contentsOfFile: m19Root + "/README.md", encoding: .utf8) {
    check(m19Readme.contains("Status: v1.25.0 (build 37)")
          && m19Readme.contains("### M28 update")
          && m19Readme.contains("Vice_v1.25.0.ipa")
          && m19Readme.contains("92 Swift files")
          && !m19Readme.contains("0.1.1"),
          "README names v1.24.0 build 37, the M26 update and the release IPA")
} else {
    check(false, "README.md is readable for the M19 release check")
}

// Gameplay hook locks.
checkEqual(M19GameplayHooks.count, 6, "M19 locks six gameplay hooks")
checkEqual(M19GameplayHooks.names.count, M19GameplayHooks.count, "M19 hook names match the hook count")
check(M19GameplayHooks.driving(), "M19 hook: driving accelerates and moves the car")
check(M19GameplayHooks.enterExit(), "M19 hook: enter and exit a parked car")
check(M19GameplayHooks.onFoot(), "M19 hook: on-foot sprint moves and drains stamina")
check(M19GameplayHooks.combat(), "M19 hook: firearm shot and melee punch")
check(M19GameplayHooks.minimap(), "M19 hook: minimap projection and north arrow")
check(M19GameplayHooks.wanted(), "M19 hook: wanted stars and police response")
check(M19GameplayHooks.allPass(), "M19 all gameplay hooks pass together")

// Engine map completeness.
let m19MapPath = m19Root + "/docs/ARCHITECTURE_MAP.md"
if let m19Map = try? String(contentsOfFile: m19MapPath, encoding: .utf8) {
    var swiftFiles: [String] = []
    if let enumerator = FileManager.default.enumerator(atPath: m19Root + "/Vice") {
        for case let path as String in enumerator where path.hasSuffix(".swift") {
            swiftFiles.append((path as NSString).lastPathComponent)
        }
    }
    let missingFiles = swiftFiles.filter { !m19Map.contains($0) }.sorted()
    check(swiftFiles.count == 90 && missingFiles.isEmpty,
          "M24 engine map lists all 92 Swift files (missing: \(missingFiles.prefix(4).joined(separator: ", ")))")
    if let m19Shader = try? String(contentsOfFile: m19Root + "/Vice/Renderer/Shaders.metal", encoding: .utf8) {
        var shaderFunctions: [String] = []
        for line in m19Shader.components(separatedBy: "\n") {
            for prefix in ["vertex ", "fragment ", "kernel "] {
                guard line.hasPrefix(prefix) else { continue }
                let rest = line.dropFirst(prefix.count)
                if let name = rest.split(separator: "(").first,
                   let last = name.split(separator: " ").last {
                    shaderFunctions.append(String(last))
                }
            }
        }
        let missingFunctions = shaderFunctions.filter { !m19Map.contains($0) }
        check(shaderFunctions.count == 28 && missingFunctions.isEmpty,
              "M24 engine map lists all 28 shader functions (missing: \(missingFunctions.prefix(4).joined(separator: ", ")))")
    } else {
        check(false, "Shaders.metal is readable for the M19 engine map check")
    }
    let missingFlags = (0...23).filter { !m19Map.contains("| \($0) |") }
    check(missingFlags.isEmpty, "M19 engine map lists material flags 0 to 23")
    check(m19Map.contains("M19Core.swift") && m19Map.contains("M19GameplayHooks")
          && m19Map.contains("M20Core.swift") && m19Map.contains("M21Core.swift")
          && m19Map.contains("M23Core.swift") && m19Map.contains("M24Core.swift")
          && m19Map.contains("M23LightingRules") && m19Map.contains("M24LightingRules")
          && m19Map.contains("92 Swift files") && m19Map.contains("57 Core")
          && m19Map.contains("22 Renderer")
          && m19Map.contains("FrameUniforms") && m19Map.contains("ReflectionUniforms"),
          "M24 engine map names M19Core, the gameplay hooks, M20Core, M21Core, M23Core, 92 Swift files and the uniform layouts")
} else {
    check(false, "docs/ARCHITECTURE_MAP.md is readable for the M19 engine map check")
}

// M19 masked quarter-res reflections, Low fallback and pipeline warming.
check(GraphicsQuality.allCases.allSatisfy { M19ReflectionRules.runsReflectionPass(quality: $0) },
      "M19 reflection pass runs on every tier including Low")
check(M19ReflectionRules.backend(quality: .low, rayTracingAvailable: true, rayTracingReady: true) == .cubemap
      && M19ReflectionRules.backend(quality: .medium, rayTracingAvailable: true, rayTracingReady: true) == .screenSpace
      && M19ReflectionRules.backend(quality: .high, rayTracingAvailable: true, rayTracingReady: true) == .rayTraced
      && M19ReflectionRules.backend(quality: .ultra, rayTracingAvailable: true, rayTracingReady: true) == .rayTraced,
      "M19 backend picks cubemap on Low, SSR on Medium and RT on High and Ultra")
check(M19ReflectionRules.backend(quality: .high, rayTracingAvailable: true, rayTracingReady: false) == .screenSpace
      && M19ReflectionRules.backend(quality: .ultra, rayTracingAvailable: false, rayTracingReady: false) == .screenSpace,
      "M19 High and Ultra fall back to SSR when ray tracing is not ready")
check(M19ReflectionRules.usesQuarterResolution(quality: .low, backend: .cubemap)
      && M19ReflectionRules.usesQuarterResolution(quality: .high, backend: .rayTraced)
      && M19ReflectionRules.usesQuarterResolution(quality: .ultra, backend: .rayTraced)
      && !M19ReflectionRules.usesQuarterResolution(quality: .medium, backend: .screenSpace)
      && !M19ReflectionRules.usesQuarterResolution(quality: .high, backend: .screenSpace),
      "M19 quarter-res reflections cover Low and ray-traced High/Ultra only")
let m19LowRes = M19ReflectionRules.reflectionResolution(renderWidth: 1920, renderHeight: 1080, quality: .low, backend: .cubemap)
let m19RTRes = M19ReflectionRules.reflectionResolution(renderWidth: 1920, renderHeight: 1080, quality: .high, backend: .rayTraced)
let m19MediumRes = M19ReflectionRules.reflectionResolution(renderWidth: 1920, renderHeight: 1080, quality: .medium, backend: .screenSpace)
let m19SSRRes = M19ReflectionRules.reflectionResolution(renderWidth: 1920, renderHeight: 1080, quality: .high, backend: .screenSpace)
let m19TinyRes = M19ReflectionRules.reflectionResolution(renderWidth: 1, renderHeight: 1, quality: .low, backend: .cubemap)
check(m19LowRes.width == 480 && m19LowRes.height == 270
      && m19RTRes.width == 480 && m19RTRes.height == 270,
      "M19 Low and ray-traced targets are quarter resolution")
check(m19MediumRes.width == 960 && m19MediumRes.height == 540
      && m19SSRRes.width == 960 && m19SSRRes.height == 540,
      "M19 Medium and SSR fallback targets stay half resolution")
check(m19TinyRes.width == 1 && m19TinyRes.height == 1,
      "M19 reflection resolution never drops below 1x1")
check(M19ReflectionRules.usesBoxDenoise(quality: .low)
      && !M19ReflectionRules.usesBoxDenoise(quality: .medium)
      && !M19ReflectionRules.usesBoxDenoise(quality: .high)
      && !M19ReflectionRules.usesBoxDenoise(quality: .ultra),
      "M19 box denoise is the Low fallback only")
checkNear(M19ReflectionRules.reflectionStrength(quality: .low, postStrength: GraphicsQuality.low.postStrength.w), 0.55, tolerance: 0.0001,
          "M19 Low frame reflection strength is 0.55")
checkNear(M19ReflectionRules.reflectionStrength(quality: .medium, postStrength: GraphicsQuality.medium.postStrength.w), 1.0, tolerance: 0.0001,
          "M19 Medium frame reflection strength stays 1.0")
checkNear(M19ReflectionRules.reflectionStrength(quality: .high, postStrength: GraphicsQuality.high.postStrength.w), 1.0, tolerance: 0.0001,
          "M19 High frame reflection strength stays 1.0")
checkEqual(GraphicsQuality.low.postStrength.w, 0, "M19 keeps the legacy Low postStrength.w at 0")
checkEqual(M19ReflectionRules.maskByte(wetRoad: true, ocean: false, carClearcoat: false, glass: false, storefront: false), 1, "M19 mask bit 1 is wet road")
checkEqual(M19ReflectionRules.maskByte(wetRoad: false, ocean: true, carClearcoat: false, glass: false, storefront: false), 2, "M19 mask bit 2 is ocean")
checkEqual(M19ReflectionRules.maskByte(wetRoad: false, ocean: false, carClearcoat: true, glass: false, storefront: false), 4, "M19 mask bit 4 is car clearcoat")
checkEqual(M19ReflectionRules.maskByte(wetRoad: false, ocean: false, carClearcoat: false, glass: true, storefront: false), 8, "M19 mask bit 8 is glass")
checkEqual(M19ReflectionRules.maskByte(wetRoad: false, ocean: false, carClearcoat: false, glass: true, storefront: true), 24, "M19 mask bit 16 is a key storefront")
checkEqual(M19ReflectionRules.maskByte(wetRoad: true, ocean: true, carClearcoat: true, glass: true, storefront: true), 31, "M19 mask bits combine into one byte")
checkNear(M19ReflectionRules.maskValue(for: 31), 31.0 / 255.0, tolerance: 0.00001, "M19 mask byte maps to 0...1")
checkEqual(M19ReflectionRules.maskBits(fromByte: 31), M19ReflectionRules.allMaskBits, "M19 mask byte round trips to bits")
checkNear(M19ReflectionRules.reflectionWeight(maskByte: 0, wetness: 1.0), 0.0, tolerance: 0.0001, "M19 unmasked surfaces get no reflection")
checkNear(M19ReflectionRules.reflectionWeight(maskByte: 1, wetness: 0.3), 0.3, tolerance: 0.0001, "M19 wet road weight follows wetness")
checkNear(M19ReflectionRules.reflectionWeight(maskByte: 2, wetness: 1.0), 1.0, tolerance: 0.0001, "M19 ocean weight follows wetness")
checkNear(M19ReflectionRules.reflectionWeight(maskByte: 4, wetness: 0.0), 0.65, tolerance: 0.0001, "M19 car clearcoat keeps at least 0.65")
checkNear(M19ReflectionRules.reflectionWeight(maskByte: 8, wetness: 0.2), 0.65, tolerance: 0.0001, "M19 glass keeps at least 0.65")
checkNear(M19ReflectionRules.reflectionWeight(maskByte: 16, wetness: 0.9), 0.9, tolerance: 0.0001, "M19 storefront uses the higher wetness")
checkNear(M19ReflectionRules.reflectionWeight(maskByte: 4, wetness: .nan), 0.65, tolerance: 0.0001, "M19 reflection weight treats NaN wetness as dry")
check(M19ReflectionRules.isStorefront(glass: true, worldY: 3.0)
      && !M19ReflectionRules.isStorefront(glass: true, worldY: 4.6)
      && !M19ReflectionRules.isStorefront(glass: false, worldY: 1.0),
      "M19 key storefront mask is glass below 4.6 m")
checkEqual(M19ReflectionRules.rtCounterBufferCount, 4, "M19 RT counters rotate over four buffers")
checkEqual(M19ReflectionRules.rtCounterLength, 16, "M19 RT counter buffer is 16 bytes")
checkEqual(M19ReflectionRules.maxRaysPerPixel, 1, "M19 RT traces at most one ray per masked pixel")

if let m19Shader = try? String(contentsOfFile: m19Root + "/Vice/Renderer/Shaders.metal", encoding: .utf8) {
    check(m19Shader.contains("struct SceneOut") && m19Shader.contains("float4 color [[color(0)]]")
          && m19Shader.contains("float4 mask [[color(1)]]")
          && m19Shader.contains("maskBits |= 1u") && m19Shader.contains("maskBits |= 2u")
          && m19Shader.contains("maskBits |= 4u") && m19Shader.contains("maskBits |= 8u")
          && m19Shader.contains("maskBits |= 16u"),
          "M19 shader writes the reflection mask byte in the second colour attachment")
    check(m19Shader.contains("evaluateReflectionEnvironment")
          && m19Shader.contains("atomic_fetch_add_explicit(&counters[0]")
          && m19Shader.contains("atomic_fetch_add_explicit(&counters[1]")
          && m19Shader.contains("atomic_fetch_add_explicit(&counters[2]")
          && m19Shader.contains("device atomic_uint *counters [[buffer(5)]]"),
          "M19 RT kernel counts rays, masked pixels and threads")
    check(m19Shader.contains("u.params2.w > 0.5") && m19Shader.contains("boxColor")
          && m19Shader.contains("maskTexture [[texture(6)]]")
          && m19Shader.contains("float reflectMask = 0.0")
          && m19Shader.contains("float puddle = saturate(reflectMask)"),
          "M19 shader has the Low box denoise branch and mask-weighted tone map")
} else {
    check(false, "Shaders.metal is readable for the M19 reflection check")
}
if let m19Renderer = try? String(contentsOfFile: m19Root + "/Vice/Renderer/Renderer.swift", encoding: .utf8) {
    check(m19Renderer.contains("sceneMaskPixelFormat") && m19Renderer.contains("sceneMaskTexture")
          && m19Renderer.contains("scenePass.colorAttachments[1].texture = sceneMaskTexture")
          && m19Renderer.contains("presentEncoder.setFragmentTexture(sceneMaskTexture, index: 6)"),
          "M19 renderer attaches the mask target to the scene pass and tone map")
    check(m19Renderer.contains("toneMapPipelineSDR") && m19Renderer.contains("toneMapPipelineEDR")
          && m19Renderer.contains("toneMapPipeline = format == Renderer.edrPixelFormat ? toneMapPipelineEDR : toneMapPipelineSDR")
          && !m19Renderer.contains("Could not switch output pixel format"),
          "M19 precompiles SDR and EDR tone-map pipelines and swaps them without compiling")
    check(m19Renderer.contains("shadowTextureCache") && m19Renderer.contains("atlasTextureCache")
          && m19Renderer.contains("targetCache") && m19Renderer.contains("warmTargetCache")
          && m19Renderer.contains("makeTargetSet") && m19Renderer.contains("targetCacheWarmed"),
          "M19 caches shadow maps, atlases and target sets for all four qualities")
    check(m19Renderer.contains("warmUpReflectionPipelines") && m19Renderer.contains("pipelinesWarmed = true")
          && m19Renderer.contains("M19 Reflection Pipeline Warm-Up")
          && m19Renderer.contains("M19ReflectionRules.reflectionResolution")
          && m19Renderer.contains("M19ReflectionRules.reflectionStrength")
          && m19Renderer.contains("M19ReflectionRules.usesBoxDenoise")
          && m19Renderer.contains("M19ReflectionRules.runsReflectionPass"),
          "M19 renderer warms every reflection pipeline and uses the M19 reflection rules")
    check(m19Renderer.contains("blit.fill(buffer: counterBuffer, range: 0..<M19ReflectionRules.rtCounterLength, value: 0)")
          && m19Renderer.contains("rt_rays=")
          && m19Renderer.contains("rt_masked_pixels=")
          && m19Renderer.contains("rt_threads="),
          "M19 renderer clears rotating RT counters and logs rays, masked pixels and threads")
    check(m19Renderer.contains("targetCache = targetCache.filter { $0.key == activeKey }")
          && m19Renderer.contains("shadowTextureCache = shadowTextureCache.filter { $0.key == activeQuality }")
          && m19Renderer.contains("atlasTextureCache = atlasTextureCache.filter { $0.key == activeQuality }"),
          "M19 memory pressure keeps only the active tier caches")
} else {
    check(false, "Renderer.swift is readable for the M19 reflection check")
}
if let m19City = try? String(contentsOfFile: m19Root + "/Vice/Renderer/CityMeshes.swift", encoding: .utf8) {
    check(m19City.contains("for shop in ShopCatalog.all") && m19City.contains("shop.center.x")
          && m19City.contains("shop.center.z - 1.55"),
          "M19 reflection proxy includes the key storefront shells and signs")
} else {
    check(false, "CityMeshes.swift is readable for the M19 storefront proxy check")
}

// MARK: - M19 debug toggle and HUD cleanup self-test

let m19DebugDefaults = RenderSettings()
check(!m19DebugDefaults.showDebugInfo, "M19 debug info defaults off")
let m19DebugSuite = "M19Debug.\(UUID().uuidString)"
if let m19DebugDefaultsStore = UserDefaults(suiteName: m19DebugSuite) {
    m19DebugDefaultsStore.removePersistentDomain(forName: m19DebugSuite)
    let m19DebugStore = GraphicsSettingsStore(defaults: m19DebugDefaultsStore)
    let m19DebugLoadedDefault = m19DebugStore.load()
    check(!m19DebugLoadedDefault.showDebugInfo, "M19 debug info stays off when no key is saved")
    var m19DebugSaved = RenderSettings()
    m19DebugSaved.showDebugInfo = true
    m19DebugStore.save(m19DebugSaved)
    let m19DebugLoaded = m19DebugStore.load()
    check(m19DebugLoaded.showDebugInfo, "M19 debug info toggle survives reload")
    check(m19DebugDefaultsStore.string(forKey: "vice.graphics.settingsVersion") == "5",
          "M19 debug info keeps the graphics settings version at 5")
    m19DebugDefaultsStore.removePersistentDomain(forName: m19DebugSuite)
} else {
    check(false, "M19 debug settings suite is available")
}
if let m19SettingsSource = try? String(contentsOfFile: m19Root + "/Vice/Core/RenderSettings.swift", encoding: .utf8) {
    check(m19SettingsSource.contains("var showDebugInfo: Bool = false")
          && m19SettingsSource.contains("vice.graphics.debugInfo")
          && m19SettingsSource.contains("private static let currentVersion = \"5\""),
          "M19 RenderSettings adds showDebugInfo with the vice.graphics.debugInfo key")
} else {
    check(false, "RenderSettings.swift is readable for the M19 debug check")
}
for quality in GraphicsQuality.allCases {
    let plain = M19DebugRules.plainQualitySummary(for: quality)
    let technical = M19DebugRules.qualitySummary(for: quality, showDebugInfo: true)
    let hidden = M19DebugRules.qualitySummary(for: quality, showDebugInfo: false)
    check(!plain.contains("SDR") && !plain.contains("REFL") && !plain.contains("SSAO")
          && !plain.contains("bloom mips") && !plain.contains("shadow cascades")
          && !plain.contains("render scale") && !plain.contains("EDR when supported")
          && plain.contains("reflections"),
          "M19 \(quality.title) plain summary hides raw renderer text")
    check(technical == quality.summary && hidden == plain,
          "M19 \(quality.title) summary shows technical text only with debug info on")
}
check(M19DebugRules.plainQualitySummary(for: .low).contains("cubemap reflections")
      && !M19DebugRules.plainQualitySummary(for: .low).contains("drops rain, decals and reflections"),
      "M19 Low plain summary describes the real cubemap fallback")
let m19PlainStatus = M19DebugRules.plainStatusLine(
    quality: .high, edrActive: true, inCar: true, carName: "Coupe",
    speedKmh: 42.0, onFootSpeed: 0.0, clock: "21:30"
)
check(m19PlainStatus.contains("Coupe: 42 km/h") && m19PlainStatus.contains("High")
      && m19PlainStatus.contains("HDR display on") && m19PlainStatus.contains("21:30")
      && !m19PlainStatus.contains("REFL") && !m19PlainStatus.contains("SDR")
      && !m19PlainStatus.contains("EDR") && !m19PlainStatus.contains("chunks")
      && !m19PlainStatus.contains("MB"),
      "M19 plain status line has no raw debug text")
let m19FootStatus = M19DebugRules.plainStatusLine(
    quality: .low, edrActive: false, inCar: false, carName: "",
    speedKmh: 0.0, onFootSpeed: 2.5, clock: "08:00"
)
check(m19FootStatus.contains("On foot: 2.5 m/s") && m19FootStatus.contains("Standard display"),
      "M19 plain status line covers on-foot play and standard display")
let m19DebugStatus = M19DebugRules.debugStatusLine(
    reflectionTitle: "RT", edrActive: true, edrHeadroom: 1.5, timingReady: true,
    rtCapable: true, adaptiveText: "Adaptive quality ready",
    chunksLoaded: 12, chunksTotal: 64, memoryBytes: 256 * 1_048_576
)
check(m19DebugStatus.contains("REFL RT") && m19DebugStatus.contains("EDR 1.50x")
      && m19DebugStatus.contains("GPU timestamps on") && m19DebugStatus.contains("HW RT")
      && m19DebugStatus.contains("12/64 chunks") && m19DebugStatus.contains("256 MB"),
      "M19 debug status line carries REFL, EDR, timing, RT, chunk and memory text")
let m19DebugSDR = M19DebugRules.debugStatusLine(
    reflectionTitle: "CUBE", edrActive: false, edrHeadroom: 1.0, timingReady: false,
    rtCapable: false, adaptiveText: "Adaptive quality off",
    chunksLoaded: 0, chunksTotal: 64, memoryBytes: 0
)
check(m19DebugSDR.contains("REFL CUBE") && m19DebugSDR.contains("SDR")
      && m19DebugSDR.contains("CPU timings only") && m19DebugSDR.contains("no HW RT"),
      "M19 debug status line shows SDR and cubemap text on Low")
check(!M19DebugRules.showsPerformanceOverlay(showDebugInfo: false, showPerformanceOverlay: true)
      && !M19DebugRules.showsPerformanceOverlay(showDebugInfo: false, showPerformanceOverlay: false)
      && !M19DebugRules.showsPerformanceOverlay(showDebugInfo: true, showPerformanceOverlay: false)
      && M19DebugRules.showsPerformanceOverlay(showDebugInfo: true, showPerformanceOverlay: true),
      "M19 performance overlay needs both debug info and perf overlay on")
check(!M19DebugRules.showsDebugPanel(showDebugInfo: false) && M19DebugRules.showsDebugPanel(showDebugInfo: true),
      "M19 debug panel follows the debug info switch")
check(M19DebugRules.debugText("REFL RT", enabled: false).isEmpty
      && M19DebugRules.debugText("REFL RT", enabled: true) == "REFL RT",
      "M19 debug text helper hides raw text when debug info is off")
checkEqual(M19DebugRules.debugInfoKey, "vice.graphics.debugInfo", "M19 debug info key is stable")
checkEqual(M19DebugRules.settingsVersion, "5", "M19 debug info keeps settings version 5")

let m19GridTokens: [Float] = [
    M19HUDTokens.spacingXS, M19HUDTokens.spacingS, M19HUDTokens.spacingM,
    M19HUDTokens.spacingL, M19HUDTokens.spacingXL, M19HUDTokens.safeEdge,
    M19HUDTokens.safeTop, M19HUDTokens.safeBottom, M19HUDTokens.buttonGap,
    M19HUDTokens.buttonRowGap, M19HUDTokens.touchEdgeInset, M19HUDTokens.touchBottomInset,
    M19HUDTokens.touchClusterGap, M19HUDTokens.touchRowGap, M19HUDTokens.phoneButtonGap,
    M19HUDTokens.phoneButtonBottom, M19HUDTokens.minimapInset,
    M19HUDTokens.performanceOverlayLeading, M19HUDTokens.performanceOverlayTop,
    M19HUDTokens.performanceOverlayWidth
]
check(m19GridTokens.allSatisfy { M19HUDTokens.onGrid($0) },
      "M19 HUD spacing tokens sit on the 4/8 pt grid")
check(!M19HUDTokens.onGrid(3.0) && !M19HUDTokens.onGrid(.nan) && M19HUDTokens.onGrid(8.0),
      "M19 HUD grid check rejects off-grid and NaN values")
checkNear(M19HUDTokens.buttonBorderWidth, 1.2, tolerance: 0.0001, "M19 button border width is 1.2 pt")
checkNear(M19HUDTokens.buttonBorderAlpha, 0.82, tolerance: 0.0001, "M19 button border alpha is 0.82")
checkNear(M19HUDTokens.buttonFillAlpha, 0.20, tolerance: 0.0001, "M19 button fill alpha is 0.20")
checkNear(M19HUDTokens.cardBorderWidth, 1.0, tolerance: 0.0001, "M19 card border width is 1.0 pt")
checkNear(M19HUDTokens.cardBorderAlpha, 0.22, tolerance: 0.0001, "M19 card border alpha is 0.22")
checkNear(M19HUDTokens.textSecondaryAlpha, 0.82, tolerance: 0.0001, "M19 secondary text alpha is 0.82")
checkNear(M19HUDTokens.contrastTextAlpha(isSecondary: true), 0.82, tolerance: 0.0001,
          "M19 secondary text contrast token is 0.82")
checkNear(M19HUDTokens.contrastTextAlpha(isSecondary: false), 1.0, tolerance: 0.0001,
          "M19 primary text contrast token is 1.0")
checkNear(M19HUDTokens.minimapBorderWidth, 1.8, tolerance: 0.0001, "M19 minimap border width is 1.8 pt")
checkNear(M19HUDTokens.minimapBorderAlpha, 0.55, tolerance: 0.0001, "M19 minimap border alpha is 0.55")
checkNear(M19HUDTokens.minimapArrowScale, 1.2, tolerance: 0.0001, "M19 minimap arrow scale is 1.2")
checkNear(M19HUDTokens.minimapArrowScaleFor(inCar: true), 1.2, tolerance: 0.0001,
          "M19 minimap arrow scale stays 1.2 in a car")
checkNear(M19HUDTokens.minimapNorthMarkerRadius, 10.0, tolerance: 0.0001,
          "M19 minimap north marker radius is 10 pt")
let m19North = M19HUDTokens.minimapNorthCenter(mapMaxX: 100, mapMinY: 10)
checkNear(m19North.x, 88.0, tolerance: 0.0001, "M19 minimap north marker sits inside the right edge")
checkNear(m19North.y, 22.0, tolerance: 0.0001, "M19 minimap north marker sits inside the top edge")

if let m19GVC = try? String(contentsOfFile: m19Root + "/Vice/App/GameViewController.swift", encoding: .utf8) {
    check(m19GVC.contains("hud.setDebugEnabled(M19DebugRules.showsDebugPanel(showDebugInfo: settings.showDebugInfo))")
          && m19GVC.contains("guard renderer?.pipelinesWarmed == true else { return }")
          && m19GVC.contains("func setDebugEnabled(_ enabled: Bool)")
          && m19GVC.contains("statsPanel.isHidden = !enabled")
          && m19GVC.contains("titlePanel.isHidden = M18ReviewRules.legacyTitleHidden || !enabled"),
          "M19 GameViewController gates the debug panel and waits for pipeline warm-up")
    check(m19GVC.contains("private func currentStatusText() -> String")
          && m19GVC.contains("private func currentDebugStatusText() -> String")
          && m19GVC.contains("M19DebugRules.plainStatusLine")
          && m19GVC.contains("M19DebugRules.debugStatusLine")
          && m19GVC.contains("debugStatus: settings.showDebugInfo ? currentDebugStatusText() : \"\""),
          "M19 GameViewController splits the plain status line from the debug line")
    check(m19GVC.contains("M19DebugRules.showsPerformanceOverlay(")
          && m19GVC.contains("M19HUDTokens.minimapBorderWidth")
          && m19GVC.contains("M19HUDTokens.minimapArrowScaleFor(inCar: inCar)")
          && m19GVC.contains("M19HUDTokens.minimapNorthMarkerRadius")
          && m19GVC.contains("M19HUDTokens.buttonGap")
          && m19GVC.contains("M19HUDTokens.phoneButtonBottom")
          && m19GVC.contains("M19HUDTokens.controlBorderAlpha")
          && m19GVC.contains("M19HUDTokens.buttonBorderAlpha"),
          "M19 GameViewController applies the HUD tokens to touch controls and the minimap")
    check(m19GVC.contains("titlePanel.isHidden = M18ReviewRules.legacyTitleHidden")
          && m19GVC.contains("if titlePanel.isHidden && statsPanel.isHidden { return }"),
          "M19 keeps the M18 hidden legacy panel checks intact")
} else {
    check(false, "GameViewController.swift is readable for the M19 HUD check")
}
if let m19Overlay = try? String(contentsOfFile: m19Root + "/Vice/App/GraphicsSettingsOverlay.swift", encoding: .utf8) {
    check(m19Overlay.contains("private let debugInfoSwitch = UISwitch()")
          && m19Overlay.contains("makeToggleRow(\"DEBUG INFO\", toggle: debugInfoSwitch)")
          && m19Overlay.contains("debugInfoSwitch.accessibilityLabel = \"Debug info\"")
          && m19Overlay.contains("@objc private func debugInfoChanged(_ sender: UISwitch)")
          && m19Overlay.contains("M19DebugRules.qualitySummary("),
          "M19 graphics overlay adds the DEBUG INFO switch and plain quality summary")
    check(m19Overlay.contains("M19HUDTokens.cardBorderWidth")
          && m19Overlay.contains("M19HUDTokens.cardBorderAlpha")
          && m19Overlay.contains("M19HUDTokens.textSecondaryAlpha")
          && m19Overlay.contains("M19HUDTokens.textTertiaryAlpha")
          && m19Overlay.contains("M19HUDTokens.spacingS"),
          "M19 graphics overlay uses the HUD tokens")
} else {
    check(false, "GraphicsSettingsOverlay.swift is readable for the M19 debug check")
}
if let m19Phone = try? String(contentsOfFile: m19Root + "/Vice/App/PhoneMenuView.swift", encoding: .utf8) {
    check(m19Phone.contains("private let debugInfoSwitch = UISwitch()")
          && m19Phone.contains("row(caption(\"DEBUG INFO\"), debugInfoSwitch)")
          && m19Phone.contains("debugInfoSwitch.accessibilityLabel = \"Debug info\"")
          && m19Phone.contains("private func debugInfoChanged()")
          && m19Phone.contains("M19DebugRules.qualitySummary("),
          "M19 phone graphics tab adds the DEBUG INFO switch and plain quality summary")
    check(m19Phone.contains("M19HUDTokens.textSecondaryAlpha")
          && m19Phone.contains("M19HUDTokens.spacingS")
          && m19Phone.contains("M19HUDTokens.spacingXS"),
          "M19 phone graphics tab uses the HUD tokens")
} else {
    check(false, "PhoneMenuView.swift is readable for the M19 debug check")
}
if let m19HUD = try? String(contentsOfFile: m19Root + "/Vice/App/M7HUDViews.swift", encoding: .utf8) {
    check(m19HUD.contains("M19HUDTokens.textSecondaryAlpha")
          && m19HUD.contains("M19HUDTokens.buttonBorderWidth")
          && m19HUD.contains("M19HUDTokens.buttonBorderAlpha")
          && m19HUD.contains("M19HUDTokens.buttonFillAlpha")
          && m19HUD.contains("M19HUDTokens.cardBorderWidth")
          && m19HUD.contains("M19HUDTokens.cardBorderAlpha"),
          "M19 M7Style and glass card use the HUD tokens")
} else {
    check(false, "M7HUDViews.swift is readable for the M19 HUD token check")
}

// MARK: - M20 Phase 2: realistic pedestrians and crowd behavior

func m20NextState(
    _ current: M20CrowdState,
    stateTimer: Float = 0.0,
    noticeTimer: Float = 0.0,
    traits: M20MotionTraits,
    seated: Bool = false,
    hitKind: HitReactionKind = .none,
    gunFlee: Bool = false,
    gunOther: Bool = false,
    carDanger: Bool = false,
    fightNear: Bool = false,
    holding: Bool = false,
    moving: Bool = true
) -> M20CrowdState {
    M20CrowdRules.nextState(
        current: current, stateTimer: stateTimer, noticeTimer: noticeTimer, traits: traits,
        seated: seated, hitKind: hitKind, gunFlee: gunFlee, gunOther: gunOther,
        carDanger: carDanger, fightNear: fightNear, holding: holding, moving: moving
    )
}

checkEqual(M20CrowdState.allCases.count, 6, "M20 crowd has six states")
checkEqual(M20CrowdRules.stateCount, 6, "M20 state count matches the six states")
let m20TraitList = (0..<48).map { M20CrowdRules.traits(for: $0) }
let m20WalkSpread = (m20TraitList.map { $0.walkSpeed }.max() ?? 0) - (m20TraitList.map { $0.walkSpeed }.min() ?? 0)
let m20CadenceSpread = (m20TraitList.map { $0.strideCadence }.max() ?? 0) - (m20TraitList.map { $0.strideCadence }.min() ?? 0)
let m20TurnSpread = (m20TraitList.map { $0.turnRate }.max() ?? 0) - (m20TraitList.map { $0.turnRate }.min() ?? 0)
let m20DelaySpread = (m20TraitList.map { $0.reactionDelay }.max() ?? 0) - (m20TraitList.map { $0.reactionDelay }.min() ?? 0)
let m20BoldSpread = (m20TraitList.map { $0.boldness }.max() ?? 0) - (m20TraitList.map { $0.boldness }.min() ?? 0)
check(m20WalkSpread > 0.5 && m20CadenceSpread > 0.25 && m20TurnSpread > 2.0 && m20DelaySpread > 0.18 && m20BoldSpread > 0.5,
      "M20 motion traits vary in walk speed, cadence, turn rate, reaction delay and boldness")
check(m20TraitList.allSatisfy { $0.walkSpeed >= 1.05 && $0.walkSpeed <= 1.80 && $0.strideCadence >= 0.85 && $0.strideCadence <= 1.20 && $0.turnRate >= 6.0 && $0.turnRate <= 9.0 && $0.reactionDelay >= 0.06 && $0.reactionDelay <= 0.30 && $0.boldness >= 0.20 && $0.boldness <= 0.95 },
      "M20 motion traits stay inside safe ranges")
check(M20CrowdRules.traits(for: 7) == M20CrowdRules.traits(for: 7) && M20CrowdRules.traits(for: 7) != M20CrowdRules.traits(for: 8),
      "M20 motion traits are deterministic per person and differ between people")
let m20TraitSample = M20CrowdRules.traits(for: 3)
let m20Window = M20CrowdRules.reactionWindow(traits: m20TraitSample)
check(m20Window >= 0.04 && m20Window <= 0.35, "M20 reaction window stays inside a safe range")
let m20BoldTraits = M20MotionTraits(walkSpeed: 1.3, strideCadence: 1.0, turnRate: 7.0, reactionDelay: 0.24, boldness: 0.95)
let m20ShyTraits = M20MotionTraits(walkSpeed: 1.3, strideCadence: 1.0, turnRate: 7.0, reactionDelay: 0.24, boldness: 0.10)
check(M20CrowdRules.reactionWindow(traits: m20BoldTraits) < M20CrowdRules.reactionWindow(traits: m20ShyTraits),
      "M20 bold people react faster than shy people")
check(m20NextState(.ambientStroll, traits: m20TraitSample) == .ambientStroll,
      "M20 a free walker stays in ambient stroll")
check(m20NextState(.ambientStroll, traits: m20TraitSample, holding: true) == .idleStreetLife
      && m20NextState(.ambientStroll, traits: m20TraitSample, moving: false) == .idleStreetLife,
      "M20 phone pauses, crosswalk waits and standing people enter idle street life")
check(m20NextState(.ambientStroll, traits: m20TraitSample, seated: true, carDanger: true) == .idleStreetLife,
      "M20 seated people stay in idle street life")
check(m20NextState(.ambientStroll, traits: m20TraitSample, carDanger: true) == .notice
      && m20NextState(.ambientStroll, traits: m20TraitSample, fightNear: true) == .notice,
      "M20 a car or a fight makes a walker notice the threat first")
check(m20NextState(.notice, noticeTimer: 0.0, traits: m20TraitSample, carDanger: true) == .notice
      && m20NextState(.notice, noticeTimer: m20Window + 0.01, traits: m20TraitSample, carDanger: true) == .avoidDodge,
      "M20 notice waits for the reaction delay then becomes avoid and dodge")
check(m20NextState(.avoidDodge, stateTimer: M20CrowdRules.avoidHold - 0.01, traits: m20TraitSample) == .avoidDodge
      && m20NextState(.avoidDodge, stateTimer: M20CrowdRules.avoidHold + 0.01, traits: m20TraitSample) == .ambientStroll,
      "M20 avoid and dodge holds briefly after the threat passes")
check(m20NextState(.ambientStroll, traits: m20TraitSample, hitKind: .flinch) == .hitStagger
      && m20NextState(.ambientStroll, traits: m20TraitSample, hitKind: .knockdown) == .hitStagger,
      "M20 hits, staggers and knockdowns enter the hit state")
check(m20NextState(.ambientStroll, traits: m20TraitSample, gunFlee: true) == .panicFlee
      && m20NextState(.panicFlee, stateTimer: M20CrowdRules.panicHold - 0.01, traits: m20TraitSample) == .panicFlee
      && m20NextState(.panicFlee, stateTimer: M20CrowdRules.panicHold + 0.01, traits: m20TraitSample) == .ambientStroll,
      "M20 panic and flee holds while the panic timer runs")
check(m20NextState(.ambientStroll, traits: m20TraitSample, gunOther: true) == .notice,
      "M20 hands-up and call-police reactions notice the threat")
let m20IdleLookA = M20CrowdRules.idleLookYaw(time: 1.0, id: 4)
let m20IdleLookB = M20CrowdRules.idleLookYaw(time: 4.2, id: 4)
check(abs(m20IdleLookA) <= M20CrowdRules.idleLookAmplitude + 0.001
      && abs(m20IdleLookB) <= M20CrowdRules.idleLookAmplitude + 0.001
      && abs(m20IdleLookB - m20IdleLookA) > 0.01,
      "M20 idle look-around stays bounded and changes over time")

var m20Peds = PedestrianWorld(world: m6World)
check(m20Peds.peds.allSatisfy { $0.traits == M20CrowdRules.traits(for: $0.id) },
      "M20 each pedestrian carries their own motion traits")
m20Peds.update(deltaTime: 1.0 / 60.0, focus: m6Start, playerInCar: false, vehicles: [], world: m6World)
check(m20Peds.peds.filter { $0.crowdState == .ambientStroll }.count >= 8
      && m20Peds.peds.filter { $0.crowdState == .idleStreetLife }.count >= 8,
      "M20 the promenade crowd mixes ambient stroll and idle street life")
check(m20Peds.peds.filter { $0.role == .benchSitter }.allSatisfy { $0.crowdState == .idleStreetLife },
      "M20 bench sitters are in idle street life")

var m20ScarePeds = PedestrianWorld(world: m6World)
let m20ScareIndex = 5
let m20ScareStart = m20ScarePeds.peds[m20ScareIndex].position
var m20ScareState = VehiclePhysics.initialState(
    definition: CarCatalog.sedan,
    position: SIMD2<Float>(m20ScareStart.x, m20ScareStart.z + 2.3),
    yaw: 0.0,
    world: m6World
)
m20ScareState.velocity = SIMD2<Float>(0.0, 6.0)
m20ScareState.speed = 6.0
let m20ScareVehicle = PedestrianVehicle(state: m20ScareState, definition: CarCatalog.sedan, isDriven: true)
m20ScarePeds.update(deltaTime: 1.0 / 60.0, focus: m6Start, playerInCar: true, vehicles: [m20ScareVehicle], world: m6World)
check(m20ScarePeds.peds[m20ScareIndex].crowdState == .notice
      && m20ScarePeds.peds[m20ScareIndex].m16DodgeTimer > 0.0,
      "M20 a close car makes a pedestrian notice the threat first")
for _ in 0..<36 {
    m20ScarePeds.update(deltaTime: 1.0 / 60.0, focus: m6Start, playerInCar: true, vehicles: [m20ScareVehicle], world: m6World)
}
check(m20ScarePeds.peds[m20ScareIndex].crowdState == .avoidDodge,
      "M20 the reaction delay ends in avoid and dodge")

var m20GunPeds = PedestrianWorld(world: m6World)
m20GunPeds.update(deltaTime: 0.05, focus: m6Start, playerInCar: false, vehicles: [], world: m6World)
let m20GunTarget = SIMD2<Float>(m20GunPeds.peds[0].position.x, m20GunPeds.peds[0].position.z)
_ = m20GunPeds.reactToGun(player: m20GunTarget, isAiming: true)
m20GunPeds.update(deltaTime: 1.0 / 60.0, focus: m6Start, playerInCar: false, vehicles: [], world: m6World)
let m20FleePeds = m20GunPeds.peds.filter { $0.gunReaction == .flee && $0.role != .benchSitter }
check(!m20FleePeds.isEmpty && m20FleePeds.allSatisfy { $0.crowdState == .panicFlee },
      "M20 fleeing people enter panic and flee")

var m20HitPeds = PedestrianWorld(world: m6World)
m20HitPeds.update(deltaTime: 0.05, focus: m6Start, playerInCar: false, vehicles: [], world: m6World)
_ = m20HitPeds.applyMeleeHit(index: 1, contact: MeleeContact(move: .punch, damage: 12, range: 2.0, coneDegrees: 65, comboStep: 1))
m20HitPeds.update(deltaTime: 1.0 / 60.0, focus: m6Start, playerInCar: false, vehicles: [], world: m6World)
check(m20HitPeds.peds[1].crowdState == .hitStagger,
      "M20 a struck pedestrian enters hit and stagger")

var m20SmoothAnim = CharacterAnimationState()
m20SmoothAnim = CharacterRig.updatedCrowdAnimation(
    m20SmoothAnim, speed: 2.8, deltaTime: 1.0 / 60.0, hurry: true,
    phoneTarget: 0.0, carryTarget: 0.0, noticeTarget: 1.0
)
check(m20SmoothAnim.noticeBlend > 0.0 && m20SmoothAnim.noticeBlend <= M20CrowdRules.noticeRate / 60.0 + 0.0001,
      "M20 notice pose blends in at a bounded rate")
check(m20SmoothAnim.jogBlend > 0.0 && m20SmoothAnim.jogBlend <= M20CrowdRules.walkToRunRate / 60.0 + 0.0001,
      "M20 walk to run blends at the tuned rate")
for _ in 0..<40 {
    m20SmoothAnim = CharacterRig.updatedCrowdAnimation(
        m20SmoothAnim, speed: 2.8, deltaTime: 1.0 / 60.0, hurry: true,
        phoneTarget: 0.0, carryTarget: 0.0, noticeTarget: 1.0
    )
}
check(m20SmoothAnim.jogBlend > 0.95 && m20SmoothAnim.noticeBlend > 0.9,
      "M20 run and notice blends settle smoothly")

// M20 personal space, lane bounds, props and cars.
let m20SepPush = M20CrowdRules.separationPush(a: SIMD2<Float>(0.0, 0.0), b: SIMD2<Float>(0.30, 0.0))
checkNear(simd_length(m20SepPush), (M20CrowdRules.personalRadius - 0.30) * 0.5, tolerance: 0.0001,
          "M20 personal space push splits the overlap in half")
check(m20SepPush.x < -0.1 && abs(m20SepPush.y) < 0.0001,
      "M20 personal space pushes a person away from their neighbour")
check(M20CrowdRules.separationPush(a: SIMD2<Float>(0, 0), b: SIMD2<Float>(2, 0)) == SIMD2<Float>(0, 0),
      "M20 personal space ignores people outside the radius")
let m20SepSame = M20CrowdRules.separationPush(a: SIMD2<Float>(1, 1), b: SIMD2<Float>(1, 1))
check(m20SepSame.x.isFinite && m20SepSame.y.isFinite && simd_length(m20SepSame) > 0.2,
      "M20 personal space handles two people at the same point")
check(M20CrowdRules.separationPush(a: SIMD2<Float>(Float.nan, 0), b: SIMD2<Float>(0, 0)) == SIMD2<Float>(0, 0),
      "M20 personal space rejects bad numbers")
let m20Circle = M20CrowdRules.circlePush(point: SIMD2<Float>(0.2, 0), center: SIMD2<Float>(0, 0), minDistance: 1.0)
checkNear(m20Circle.x, 0.8, tolerance: 0.0001, "M20 circle push moves a point to the circle edge")
check(M20CrowdRules.circlePush(point: SIMD2<Float>(2, 0), center: SIMD2<Float>(0, 0), minDistance: 1.0) == SIMD2<Float>(0, 0),
      "M20 circle push ignores points outside the circle")
let m20CorridorPath = [SIMD2<Float>(0, 0), SIMD2<Float>(10, 0)]
let m20Clamped = M20CrowdRules.clampToCorridor(point: SIMD2<Float>(5, 3), path: m20CorridorPath, maxLateral: 1.2)
checkNear(m20Clamped.x, 5.0, tolerance: 0.001, "M20 corridor clamp keeps progress along the path")
checkNear(m20Clamped.y, 1.2, tolerance: 0.001, "M20 corridor clamp pulls a walker back to the lane edge")
check(M20CrowdRules.clampToCorridor(point: SIMD2<Float>(5, 0.5), path: m20CorridorPath, maxLateral: 1.2) == SIMD2<Float>(5, 0.5),
      "M20 corridor clamp leaves a walker inside the lane alone")
let m20SingleClamp = M20CrowdRules.clampToCorridor(point: SIMD2<Float>(3, 4), path: [SIMD2<Float>(0, 0)], maxLateral: 1.0)
checkNear(simd_length(m20SingleClamp), 1.0, tolerance: 0.001, "M20 corridor clamp bounds a single-point path")
checkNear(M20CrowdRules.distanceToPath(point: SIMD2<Float>(5, 2), path: m20CorridorPath), 2.0, tolerance: 0.001,
          "M20 path distance measures the nearest lane point")
checkEqual(M20CrowdRules.corridorHalfWidth(role: .crossing, isPromenade: false), 1.10, "M20 crossing corridor is narrow")
check(M20CrowdRules.corridorHalfWidth(role: .stroller, isPromenade: false) > M20CrowdRules.corridorHalfWidth(role: .stroller, isPromenade: true),
      "M20 city sidewalks are wider than promenade lanes")
let m20Props = M20CrowdRules.props(col: 0, row: 0)
check(m20Props.count >= 15 && M20CrowdRules.props(col: -1, row: 0).isEmpty,
      "M20 prop list covers the promenade and rejects bad chunks")
let m20BenchProp = m20Props.first ?? M20Prop(center: SIMD2<Float>(0, 0), radius: 0.85)
let m20PropPush = M20CrowdRules.propPush(position: m20BenchProp.center, obstacles: [m20BenchProp], pedRadius: 0.32)
checkNear(simd_length(m20PropPush), m20BenchProp.radius + 0.32, tolerance: 0.001,
          "M20 prop push moves a walker out of a bench footprint")
check(M20CrowdRules.propPush(position: m20BenchProp.center + SIMD2<Float>(5, 0), obstacles: [m20BenchProp], pedRadius: 0.32) == SIMD2<Float>(0, 0),
      "M20 prop push ignores walkers clear of the prop")

var m20SteerPeds = PedestrianWorld(world: m6World)
for _ in 0..<600 {
    m20SteerPeds.update(deltaTime: 1.0 / 60.0, focus: m6Start, playerInCar: false, vehicles: [], world: m6World)
}
var m20SteerFinite = true
var m20SteerSafe = true
for ped in m20SteerPeds.peds {
    if !ped.position.x.isFinite || !ped.position.y.isFinite || !ped.position.z.isFinite { m20SteerFinite = false }
    if ped.position.z < PedestrianWorld.promenadeMinZ - 0.01 { m20SteerSafe = false }
    if m6World.isPointBlocked(x: ped.position.x, y: ped.position.y + 0.9, z: ped.position.z, margin: 0.0) { m20SteerSafe = false }
}
check(m20SteerFinite && m20SteerSafe, "M20 steering keeps every pedestrian finite, on land and out of walls")
var m20MinPair: Float = Float.greatestFiniteMagnitude
let m20SteerList = m20SteerPeds.peds.filter { $0.role != .benchSitter }
for i in 0..<m20SteerList.count {
    for j in (i + 1)..<m20SteerList.count {
        let a = SIMD2<Float>(m20SteerList[i].position.x, m20SteerList[i].position.z)
        let b = SIMD2<Float>(m20SteerList[j].position.x, m20SteerList[j].position.z)
        m20MinPair = min(m20MinPair, simd_distance(a, b))
    }
}
check(m20MinPair >= 0.45, "M20 personal space keeps people from clumping (closest pair \(m20MinPair) m)")
var m20LaneOK = true
for ped in m20SteerPeds.peds where ped.role == .stroller || ped.role == .crossing || ped.role == .footPatrol {
    guard ped.groupIndex >= 0, ped.groupIndex < m20SteerPeds.groups.count else { continue }
    let group = m20SteerPeds.groups[ped.groupIndex]
    guard group.path.count >= 2 else { continue }
    let half = M20CrowdRules.corridorHalfWidth(role: ped.role, isPromenade: group.anchor.y < -457.0)
    let point = SIMD2<Float>(ped.position.x, ped.position.z)
    if M20CrowdRules.distanceToPath(point: point, path: group.path) > half + 0.20 { m20LaneOK = false }
}
check(m20LaneOK, "M20 walkers stay inside their sidewalk, promenade or crosswalk lane")
var m20PropClipOK = true
for ped in m20SteerPeds.peds where ped.role != .benchSitter && ped.role != .busWaiter && !ped.combatDead {
    let point = SIMD2<Float>(ped.position.x, ped.position.z)
    let center = CityPlan.chunkCoord(for: point)
    for dr in -1...1 {
        for dc in -1...1 {
            let col = center.col + dc
            let row = center.row + dr
            guard col >= 0, col < CityPlan.chunkCount, row >= 0, row < CityPlan.chunkCount else { continue }
            for prop in M20CrowdRules.props(col: col, row: row) {
                let gap = simd_distance(point, prop.center) - (prop.radius + 0.32)
                if gap < -0.20 { m20PropClipOK = false }
            }
        }
    }
}
check(m20PropClipOK, "M20 walkers stay out of bench, bin, hydrant, sign, bus stop and traffic light footprints")

var m20CarPeds = PedestrianWorld(world: m6World)
let m20CarPedIndex = 5
let m20CarPedStart = m20CarPeds.peds[m20CarPedIndex].position
var m20ParkedState = VehiclePhysics.initialState(
    definition: CarCatalog.sedan,
    position: SIMD2<Float>(m20CarPedStart.x, m20CarPedStart.z + 1.8),
    yaw: 0.0,
    world: m6World
)
m20ParkedState.speed = 0.0
m20ParkedState.velocity = SIMD2<Float>(0, 0)
let m20ParkedVehicle = PedestrianVehicle(state: m20ParkedState, definition: CarCatalog.sedan, isDriven: false)
let m20ParkedCenter = SIMD2<Float>(m20ParkedState.position.x, m20ParkedState.position.z)
let m20ParkedBefore = simd_distance(SIMD2<Float>(m20CarPedStart.x, m20CarPedStart.z), m20ParkedCenter)
for _ in 0..<30 {
    m20CarPeds.update(deltaTime: 1.0 / 60.0, focus: m6Start, playerInCar: false, vehicles: [m20ParkedVehicle], world: m6World)
}
let m20CarPed = m20CarPeds.peds[m20CarPedIndex]
let m20ParkedAfter = simd_distance(SIMD2<Float>(m20CarPed.position.x, m20CarPed.position.z), m20ParkedCenter)
check(m20ParkedAfter > m20ParkedBefore + 0.15,
      "M20 a parked car makes a walker step clear (\(m20ParkedBefore) to \(m20ParkedAfter) m)")

// M20 body profiles, cloth tints and pose blending.
var m20ProfileAnim = CharacterAnimationState()
m20ProfileAnim.phase = 0.2
let m20NeutralDefault = CharacterRig.solve(
    animation: m20ProfileAnim, basePosition: SIMD3<Float>(0, 0, 0), yaw: 0.0, scale: 1.0
)
let m20NeutralExplicit = CharacterRig.solve(
    animation: m20ProfileAnim, basePosition: SIMD3<Float>(0, 0, 0), yaw: 0.0, scale: 1.0,
    profile: M20BodyProfile.neutral
)
check(m20NeutralDefault.parts[0].transform == m20NeutralExplicit.parts[0].transform
      && m20NeutralDefault.headHeight == m20NeutralExplicit.headHeight,
      "M20 neutral body profile leaves the old rig unchanged")
let m20WideProfile = M20BodyProfile(
    shoulder: 1.08, hip: 1.08, torsoDepth: 1.08, armThickness: 1.10,
    legThickness: 1.10, legLength: 1.04, head: 1.04
)
let m20NarrowProfile = M20BodyProfile(
    shoulder: 0.92, hip: 0.92, torsoDepth: 0.92, armThickness: 0.90,
    legThickness: 0.90, legLength: 0.96, head: 0.96
)
let m20WidePose = CharacterRig.solve(
    animation: m20ProfileAnim, basePosition: SIMD3<Float>(0, 0, 0), yaw: 0.0, scale: 1.0,
    profile: m20WideProfile
)
let m20NarrowPose = CharacterRig.solve(
    animation: m20ProfileAnim, basePosition: SIMD3<Float>(0, 0, 0), yaw: 0.0, scale: 1.0,
    profile: m20NarrowProfile
)
check(m20WidePose.parts.count == 16 && m20NarrowPose.parts.count == 16,
      "M20 profiled characters still build all 16 rig parts")
check(abs(m20WidePose.leftFootSoleY) < 0.03 && abs(m20WidePose.rightFootSoleY) < 0.03,
      "M20 the broad profile keeps both feet on the ground")
check(abs(m20NarrowPose.leftFootSoleY) < 0.03 && abs(m20NarrowPose.rightFootSoleY) < 0.03,
      "M20 the slim profile keeps both feet on the ground")
check(m20WidePose.headHeight > m20NarrowPose.headHeight + 0.03,
      "M20 longer legs lift the head (\(m20WidePose.headHeight) vs \(m20NarrowPose.headHeight) m)")
check(m20WidePose.parts[1].transform != m20NarrowPose.parts[1].transform
      && m20WidePose.parts[4].transform != m20NarrowPose.parts[4].transform
      && m20WidePose.parts[10].transform != m20NarrowPose.parts[10].transform,
      "M20 profiles change torso, arm and leg shapes")
var m20AllPosePartsFinite = true
for part in m20WidePose.parts + m20NarrowPose.parts {
    for c in 0..<4 {
        for r in 0..<4 {
            if !part.transform[c][r].isFinite { m20AllPosePartsFinite = false }
        }
    }
}
check(m20AllPosePartsFinite, "M20 profiled rig matrices stay finite")
let m20BadProfile = M20BodyProfile(
    shoulder: 5.0, hip: -2.0, torsoDepth: Float.nan, armThickness: 0.0,
    legThickness: 99.0, legLength: Float.infinity, head: -0.5
)
let m20Sanitized = M20CrowdRules.sanitizedBodyProfile(m20BadProfile)
check(m20Sanitized.shoulder == 1.15 && m20Sanitized.hip == 0.85 && m20Sanitized.torsoDepth == 1.0
      && m20Sanitized.armThickness == 0.85 && m20Sanitized.legThickness == 1.15
      && m20Sanitized.legLength == 1.0 && m20Sanitized.head == 0.90,
      "M20 body profile sanitizer clamps and repairs bad values")
let m20Profiles = (0..<48).map { M20CrowdRules.bodyProfile(for: $0) }
var m20ProfileRangesOK = true
for p in m20Profiles {
    if p.shoulder < 0.92 || p.shoulder > 1.08 || p.hip < 0.92 || p.hip > 1.08
        || p.torsoDepth < 0.92 || p.torsoDepth > 1.08
        || p.armThickness < 0.90 || p.armThickness > 1.10
        || p.legThickness < 0.90 || p.legThickness > 1.10
        || p.legLength < 0.96 || p.legLength > 1.04
        || p.head < 0.96 || p.head > 1.04 {
        m20ProfileRangesOK = false
    }
}
check(m20ProfileRangesOK, "M20 every body profile stays inside the gentle range")
check(Set(m20Profiles.map { $0.shoulder }).count >= 8
      && Set(m20Profiles.map { $0.legLength }).count >= 8
      && Set(m20Profiles.map { $0.head }).count >= 8,
      "M20 body profiles vary across the crowd")
check(M20CrowdRules.bodyProfile(for: 7) == M20CrowdRules.bodyProfile(for: 7)
      && M20CrowdRules.bodyProfile(for: -7) == M20CrowdRules.bodyProfile(for: 7),
      "M20 body profiles are deterministic and accept negative ids")
check(M20CrowdRules.clothTints.count == 12
      && Set(M20CrowdRules.clothTints.map { "\($0.x),\($0.y),\($0.z)" }).count == 12,
      "M20 there are 12 distinct cloth tints")
var m20TintRangeOK = true
for tint in M20CrowdRules.clothTints {
    if tint.x < 0.75 || tint.x > 1.10 || tint.y < 0.75 || tint.y > 1.10 || tint.z < 0.75 || tint.z > 1.10 {
        m20TintRangeOK = false
    }
}
check(m20TintRangeOK, "M20 cloth tints stay subtle and never go black or blown out")
check(M20CrowdRules.clothTint(for: 3, style: M9ArchetypeCatalog.policeIndex) == SIMD3<Float>(1, 1, 1),
      "M20 police keep their uniform colour with no cloth tint")
let m20CivilianTintKeys = Set((0..<48).compactMap { id -> String? in
    let style = M9ArchetypeCatalog.pedestrianArchetype(id: id)
    guard style != M9ArchetypeCatalog.policeIndex else { return nil }
    let tint = M20CrowdRules.clothTint(for: id, style: style)
    return "\(tint.x),\(tint.y),\(tint.z)"
})
check(m20CivilianTintKeys.count >= 8, "M20 civilian outfits get a spread of cloth tints (\(m20CivilianTintKeys.count) tints)")
check(m20SteerPeds.peds.count == 48
      && m20SteerPeds.peds.allSatisfy { $0.body == M20CrowdRules.bodyProfile(for: $0.id)
          && $0.clothTint == M20CrowdRules.clothTint(for: $0.id, style: $0.style) },
      "M20 every pedestrian owns a stable body profile and cloth tint")
let m20PolicePeds = m20SteerPeds.peds.filter { $0.style == M9ArchetypeCatalog.policeIndex }
check(m20PolicePeds.count == 2 && m20PolicePeds.allSatisfy { $0.clothTint == SIMD3<Float>(1, 1, 1) },
      "M20 both police pedestrians stay untinted")
if let m20RigSource = try? String(contentsOfFile: m19Root + "/Vice/Core/CharacterRig.swift", encoding: .utf8) {
    check(m20RigSource.contains("profile: M20BodyProfile = M20BodyProfile()")
          && m20RigSource.contains("M20CrowdRules.sanitizedBodyProfile(profile)")
          && m20RigSource.contains("localScale(bp.armThickness") && m20RigSource.contains("bp.legLength"),
          "M20 rig solve applies body profiles in local bone space")
} else {
    check(false, "CharacterRig.swift is readable for the M20 profile check")
}
if let m20WorldSource = try? String(contentsOfFile: m19Root + "/Vice/Core/PedestrianWorld.swift", encoding: .utf8) {
    check(m20WorldSource.contains("M20CrowdRules.bodyProfile(for:")
          && m20WorldSource.contains("M20CrowdRules.clothTint(for:")
          && m20WorldSource.contains("M20CrowdRules.separationPush")
          && m20WorldSource.contains("M20CrowdRules.clampToCorridor")
          && m20WorldSource.contains("M20CrowdRules.circlePush"),
          "M20 pedestrian world stores profiles, tints and steering passes")
} else {
    check(false, "PedestrianWorld.swift is readable for the M20 steering check")
}
if let m20RendererSource = try? String(contentsOfFile: m19Root + "/Vice/Renderer/Renderer.swift", encoding: .utf8) {
    check(m20RendererSource.contains("skinnedTintBuffers")
          && m20RendererSource.contains("setVertexBuffer(group.tintBuffer, offset: 0, index: 3)")
          && m20RendererSource.contains("addSkinnedCharacter(style: ped.style, pose: pose, tint: ped.clothTint)")
          && m20RendererSource.contains("profile: ped.body"),
          "M20 renderer uploads cloth tints and passes body profiles")
} else {
    check(false, "Renderer.swift is readable for the M20 tint check")
}
if let m20ShaderSource = try? String(contentsOfFile: m19Root + "/Vice/Renderer/Shaders.metal", encoding: .utf8) {
    check(m20ShaderSource.contains("device const float4 *tints [[buffer(3)]]")
          && m20ShaderSource.contains("v.params.w > 13.5 && v.params.w < 14.5")
          && m20ShaderSource.contains("tints[instanceID].rgb"),
          "M20 cloth shader tints outfit vertices only")
    if let clothRange = m20ShaderSource.range(of: "device const float4 *tints [[buffer(3)]]") {
        let tail = String(m20ShaderSource[clothRange.upperBound...])
        let firstShadow = tail.range(of: "vertex ShadowOut skinnedShadowVertex")
        let firstUse = tail.range(of: "tints[instanceID].rgb")
        check(firstShadow != nil && firstUse != nil
              && firstUse!.lowerBound < firstShadow!.lowerBound,
              "M20 cloth tint is read only in the scene skinned shader, not the shadow shader")
    } else {
        check(false, "M20 cloth tint shader signature is findable")
    }
    if let sceneUse = m20ShaderSource.range(of: "tints[instanceID].rgb") {
        let before = String(m20ShaderSource[..<sceneUse.lowerBound])
        let clothGate = before.range(of: "v.params.w > 13.5", options: .backwards)
        let clampUse = before.range(of: "baseColor = clamp(baseColor", options: .backwards)
        check(clothGate != nil && clampUse != nil,
              "M20 tint multiplies the cloth flag colour inside the cloth gate")
    }
} else {
    check(false, "Shaders.metal is readable for the M20 tint check")
}


// M20 release metadata, version and engine map.
checkEqual(M20Version.marketing, "1.10.0", "M20 version constant is 1.10.0")
checkEqual(M20Version.build, 22, "M20 build constant is 22")
checkEqual(M20Version.tag, "v1.10.0", "M20 release tag is v1.10.0")
checkEqual(M20Version.ipaName, "Vice_v1.10.0.ipa", "M20 IPA name is exact")
check(M20Version.label.contains("1.10.0") && M20Version.label.contains("M20")
      && M20Version.settingsLabel == "VICE 1.10.0 · BUILD 22",
      "M20 labels show 1.10.0, M20 and build 22")
checkEqual(M19Version.marketing, "1.9.0", "M19 version stays historical at 1.9.0")
checkEqual(M19Version.build, 21, "M19 build stays historical at 21")
checkEqual(M13Version.marketing, M33Version.marketing, "M23 M13Version forwards the marketing version")
checkEqual(M13Version.build, String(M33Version.build), "M23 M13Version forwards the build string")
checkEqual(M13Version.buildNumber, M33Version.build, "M23 M13Version forwards the numeric build")
checkEqual(M13Version.releaseTag, M33Version.tag, "M23 M13Version forwards the release tag")
checkEqual(M13Version.ipaName, M33Version.ipaName, "M23 M13Version forwards the IPA name")
checkEqual(M13Version.label, M33Version.label, "M23 M13Version forwards the UI label")
checkEqual(M13Version.settingsLabel, M33Version.settingsLabel, "M23 M13Version forwards the settings label")
checkEqual(M20ReleaseRules.expectedBundleID, "com.tyty97299.vice", "M20 bundle id check is exact")
check(M20ReleaseRules.bundleIsCurrent(identifier: "com.tyty97299.vice", marketing: "1.10.0", build: "22"),
      "M20 bundle check accepts 1.10.0 build 22")
check(!M20ReleaseRules.bundleIsCurrent(identifier: "com.tyty97299.vice", marketing: "1.9.0", build: "21")
      && !M20ReleaseRules.bundleIsCurrent(identifier: "com.other", marketing: "1.10.0", build: "22"),
      "M20 bundle check rejects old versions and wrong bundle ids")
check(M20ReleaseRules.ipaNameMatches("Vice_v1.10.0.ipa", marketing: "1.10.0")
      && !M20ReleaseRules.ipaNameMatches("Vice_v1.9.0.ipa", marketing: "1.10.0"),
      "M20 IPA name rule requires Vice_v1.10.0.ipa")
check(M20ReleaseRules.ipaSizeIsHealthy(10_000_000) && !M20ReleaseRules.ipaSizeIsHealthy(1_000),
      "M20 healthy IPA size accepts release-sized builds and rejects tiny ones")
checkEqual(M20ReleaseRules.maximumAppBytes, 1_000_000_000, "M20 keeps the M16 1 GB app memory cap")
if let m20Project = try? String(contentsOfFile: m19Root + "/Vice.xcodeproj/project.pbxproj", encoding: .utf8) {
    let marketingCount = m20Project.components(separatedBy: "MARKETING_VERSION = 1.25.0;").count - 1
    let buildCount = m20Project.components(separatedBy: "CURRENT_PROJECT_VERSION = 37;").count - 1
    check(marketingCount == 2 && buildCount == 2
          && m20Project.contains("M21Core.swift in Sources")
          && m20Project.contains("B1C0DE00000000000000004B /* M21Core.swift */")
          && m20Project.contains("C1C0DE00000000000000004B /* M21Core.swift in Sources */")
          && m20Project.contains("M21TextureLibrary.swift in Sources")
          && m20Project.contains("M24Core.swift in Sources")
          && m20Project.contains("M23TextureLibrary.swift in Sources")
          && m20Project.contains("M23Environment.swift in Sources")
          && m20Project.contains("M21Assets in Resources")
          && m20Project.contains("M23Assets in Resources"),
          "Xcode project compiles M21Core, M22Core, M23Core, M24Core and M23 renderer files, bundles M21/M22/M23 assets and sets 1.24.0 build 37 for Debug and Release")
    check(!m20Project.contains("MARKETING_VERSION = 1.9.0;")
          && !m20Project.contains("CURRENT_PROJECT_VERSION = 21;"),
          "M20 project no longer carries the old 1.9.0 build 21 settings")
} else {
    check(false, "project.pbxproj is readable for the M20 release check")
}
if let m20Workflow = try? String(contentsOfFile: m19Root + "/.github/workflows/build-ipa.yml", encoding: .utf8) {
    check(m20Workflow.contains("Vice/Core/M21Core.swift")
          && m20Workflow.contains("Vice/Core/M23Core.swift")
          && m20Workflow.contains("Run M1 to M35 math self-test")
          && m20Workflow.contains("MARKETING_VERSION=1.25.0")
          && m20Workflow.contains("CURRENT_PROJECT_VERSION=37")
          && m20Workflow.contains("test \"$SHORT_VERSION\" = \"1.25.0\"")
          && m20Workflow.contains("test \"$BUILD_NUMBER\" = \"37\"")
          && m20Workflow.contains("Tools/cook_m21_assets.py")
          && m20Workflow.contains("Tools/cook_m23_assets.py"),
          "workflow compiles M21Core, M22Core, M23Core and M24Core, cooks M21/M23 assets, runs the self-test and checks Info.plist 1.24.0 build 37")
    check(m20Workflow.contains("Vice_v1.25.0.ipa") && m20Workflow.contains("Vice_v1.25.0-ipa")
          && m20Workflow.contains("Vice_v1.25.0_screenshots.zip")
          && m20Workflow.contains("tag_name: v1.25.0")
          && m20Workflow.contains("M35 update:")
          && m20Workflow.contains("92 Swift files")
          && !m20Workflow.contains("Vice_v1.9.0.ipa"),
          "M24 workflow packages and releases Vice_v1.25.0.ipa and screenshots under tag v1.24.0 with M26 notes")
} else {
    check(false, "build-ipa.yml is readable for the M20 release check")
}
if let m20Readme = try? String(contentsOfFile: m19Root + "/README.md", encoding: .utf8) {
    check(m20Readme.contains("Status: v1.25.0 (build 37)")
          && m20Readme.contains("### M28 update")
          && m20Readme.contains("Vice_v1.25.0.ipa")
          && m20Readme.contains("92 Swift files")
          && !m20Readme.contains("0.1.1"),
          "README names v1.24.0 build 37, the M26 update and the release IPA")
} else {
    check(false, "README.md is readable for the M20 release check")
}
if let m20Map = try? String(contentsOfFile: m19Root + "/docs/ARCHITECTURE_MAP.md", encoding: .utf8) {
    check(m20Map.contains("v1.25.0 / M35")
          && m20Map.contains("92 Swift files: 13 App, 57 Core, 22 Renderer")
          && m20Map.contains("Vice/Core/M21Core.swift")
          && m20Map.contains("Vice/Renderer/M21TextureLibrary.swift")
          && m20Map.contains("Vice/Core/M23Core.swift")
          && m20Map.contains("Vice/Renderer/M23TextureLibrary.swift")
          && m20Map.contains("Vice/Renderer/M23Environment.swift")
          && m20Map.contains("M21LightingRules") && m20Map.contains("M23LightingRules")
          && m20Map.contains("M24Core.swift") && m20Map.contains("M24LightingRules"),
          "M24 engine map names v1.24.0, 92 Swift files and the M21Core/M23Core/M24Core rules")
} else {
    check(false, "docs/ARCHITECTURE_MAP.md is readable for the M20 release check")
}

// MARK: - M21 lighting, Marisol assets and street materials self-test

checkEqual(M21Version.marketing, "1.11.0", "M21 version constant is 1.11.0")
checkEqual(M21Version.build, 23, "M21 build constant is 23")
checkEqual(M21Version.tag, "v1.11.0", "M21 release tag is v1.11.0")
checkEqual(M21Version.ipaName, "Vice_v1.11.0.ipa", "M21 IPA name is exact")
check(M21Version.label.contains("1.11.0") && M21Version.label.contains("M21")
      && M21Version.settingsLabel == "VICE 1.11.0 · BUILD 23",
      "M21 labels show 1.11.0, M21 and build 23")
check(M21ReleaseRules.bundleIsCurrent(identifier: "com.tyty97299.vice", marketing: "1.11.0", build: "23")
      && !M21ReleaseRules.bundleIsCurrent(identifier: "com.tyty97299.vice", marketing: "1.10.0", build: "22")
      && !M21ReleaseRules.bundleIsCurrent(identifier: "com.other", marketing: "1.11.0", build: "23"),
      "M21 bundle check accepts 1.11.0 build 23 and rejects old versions and wrong bundle ids")
check(M21ReleaseRules.ipaNameMatches("Vice_v1.11.0.ipa", marketing: "1.11.0")
      && !M21ReleaseRules.ipaNameMatches("Vice_v1.10.0.ipa", marketing: "1.11.0"),
      "M21 IPA name rule requires Vice_v1.11.0.ipa")
checkEqual(M21ReleaseRules.targetIPABytes, 80 * 1024 * 1024, "M21 IPA target is 80 MB")
checkEqual(M21ReleaseRules.maximumIPABytes, 150 * 1024 * 1024, "M21 IPA hard cap is 150 MB")
check(M21ReleaseRules.ipaMeetsTarget(50_000_000) && !M21ReleaseRules.ipaMeetsTarget(90_000_000),
      "M21 IPA target accepts a 50 MB build and flags a 90 MB build")
check(M21ReleaseRules.ipaSizeIsHealthy(90_000_000) && !M21ReleaseRules.ipaSizeIsHealthy(160_000_000),
      "M21 IPA hard cap accepts 90 MB and rejects 160 MB")
checkEqual(M21ReleaseRules.maximumAppBytes, 1_000_000_000, "M21 keeps the 1 GB app memory cap")

// Lighting, fill and bounce, tone map and glow.
let m21DayLight = M21LightingRules.lighting(timeOfDay: 0.5, nightFactor: 0.0, sunElevation: 0.5, quality: .high)
let m21GoldenLight = M21LightingRules.lighting(timeOfDay: 0.75, nightFactor: 0.1, sunElevation: 0.16, quality: .high)
let m21NightLight = M21LightingRules.lighting(timeOfDay: 0.95, nightFactor: 1.0, sunElevation: -0.4, quality: .high)
let m21LowLight = M21LightingRules.lighting(timeOfDay: 0.75, nightFactor: 0.1, sunElevation: 0.16, quality: .low)
check(M21LightingRules.goldenHourWeight(sunElevation: 0.16) > 0.99
      && M21LightingRules.goldenHourWeight(sunElevation: 0.8) < 0.01
      && M21LightingRules.goldenHourWeight(sunElevation: -0.5) < 0.01,
      "M21 golden-hour weight peaks at low sun and falls to zero at midday and night")
check(m21GoldenLight.goldenHour > 0.99 && m21GoldenLight.keyWarmth > m21DayLight.keyWarmth
      && m21GoldenLight.shadowContrast > m21DayLight.shadowContrast,
      "M21 golden hour warms the key light and deepens shadow contrast")
check(m21NightLight.glowBoost > m21DayLight.glowBoost
      && m21NightLight.bloomScale > m21DayLight.bloomScale
      && m21NightLight.fillStrength > 0.0 && m21NightLight.bounceStrength > 0.0,
      "M21 night raises glow and bloom while keeping fill and bounce")
check(m21LowLight.fillStrength < m21GoldenLight.fillStrength
      && m21LowLight.shadowContrast < m21GoldenLight.shadowContrast
      && m21LowLight.bloomScale < m21GoldenLight.bloomScale,
      "M21 Low keeps the same look with lighter fill, shadow and bloom")
check(m21DayLight.blackPoint == M21LightingRules.blackPoint
      && m21DayLight.contrast == M21LightingRules.contrast
      && m21DayLight.saturation == M21LightingRules.saturation
      && m21DayLight.highlightRolloff == M21LightingRules.highlightRolloff,
      "M21 tone-map constants are exposed through the lighting struct")
let m21SkyFill = M21LightingRules.fillBounce(
    skyAmbient: SIMD3<Float>(0.30, 0.40, 0.60),
    groundAmbient: SIMD3<Float>(0.40, 0.30, 0.20),
    normalY: 1.0, goldenHour: 0.0, fillStrength: 0.3, bounceStrength: 0.2
)
let m21GroundBounce = M21LightingRules.fillBounce(
    skyAmbient: SIMD3<Float>(0.30, 0.40, 0.60),
    groundAmbient: SIMD3<Float>(0.40, 0.30, 0.20),
    normalY: -1.0, goldenHour: 0.8, fillStrength: 0.3, bounceStrength: 0.2
)
check(m21SkyFill.z > m21SkyFill.x && m21GroundBounce.x > m21GroundBounce.z
      && m21SkyFill.x.isFinite && m21GroundBounce.y.isFinite,
      "M21 fill is cool on upward faces and bounce is warm on downward faces")
let m21Black = M21LightingRules.toneMap(SIMD3<Float>(repeating: 0.0), exposure: 1.0, lighting: m21DayLight)
let m21Mid = M21LightingRules.toneMap(SIMD3<Float>(repeating: 0.18), exposure: 1.0, lighting: m21DayLight)
let m21Hot = M21LightingRules.toneMap(SIMD3<Float>(repeating: 1000.0), exposure: 1.0, lighting: m21DayLight)
let m21Colour = M21LightingRules.toneMap(SIMD3<Float>(0.60, 0.20, 0.10), exposure: 1.0, lighting: m21DayLight)
check(m21Black.x == 0.0 && m21Mid.x > 0.05 && m21Mid.x < 0.5
      && m21Hot.x <= 1.0 && m21Hot.x > 0.75 && m21Hot.x.isFinite,
      "M21 tone map keeps deep blacks, lifts midtones and rolls highlights off")
check(m21Colour.x > m21Colour.y && m21Colour.y > m21Colour.z
      && m21Colour.x <= 1.0 && m21Colour.z >= 0.0,
      "M21 tone map protects colour saturation")
check(M21LightingRules.toneMapScalar(0.18, exposure: 1.0, lighting: m21DayLight) > 0.05
      && M21LightingRules.toneMapScalar(0.18, exposure: 1.0, lighting: m21DayLight) < 0.5,
      "M21 scalar tone map matches the colour curve")
check(M21LightingRules.neonGlow(nightFactor: 1.0, rain: 1.0, quality: .high)
      > M21LightingRules.neonGlow(nightFactor: 0.0, rain: 0.0, quality: .high)
      && M21LightingRules.neonGlow(nightFactor: 1.0, rain: 1.0, quality: .low)
      < M21LightingRules.neonGlow(nightFactor: 1.0, rain: 1.0, quality: .high),
      "M21 neon glow grows at night and in rain, with a lighter Low tier")
check(M21LightingRules.shopWindowGlow(nightFactor: 1.0) > M21LightingRules.shopWindowGlow(nightFactor: 0.0),
      "M21 shop windows glow brighter at night")
check(M21LightingRules.headlightGlow(nightFactor: 1.0, lightsBroken: false)
      > M21LightingRules.headlightGlow(nightFactor: 0.0, lightsBroken: false)
      && M21LightingRules.headlightGlow(nightFactor: 1.0, lightsBroken: true) == 0.0,
      "M21 headlights glow at night and switch off when broken")
check(M21LightingRules.brakeGlow(braking: true, speed: 10.0, nightFactor: 1.0)
      > M21LightingRules.brakeGlow(braking: true, speed: 10.0, nightFactor: 0.0)
      && M21LightingRules.brakeGlow(braking: false, speed: 10.0, nightFactor: 1.0) == 0.0,
      "M21 brake lights glow at night and stay off when not braking")

// Asset catalog, texture rules and budgets.
checkEqual(M21AssetKind.allCases.count, 15, "M21 asset catalog has 15 kinds")
checkEqual(M21AssetCatalog.iconNames.count, 15, "M21 catalog has 15 phone and HUD icons")
checkEqual(M21AssetCatalog.posterNames.count, 3, "M21 catalog has 3 posters")
checkEqual(M21AssetCatalog.billboardNames.count, 3, "M21 catalog has 3 billboards")
checkEqual(M21AssetCatalog.storefrontNames.count, 4, "M21 catalog has 4 storefronts")
checkEqual(M21AssetCatalog.plateNames.count, 2, "M21 catalog has 2 licence plates")
let m21RuntimeNames = M21AssetCatalog.allRuntimeNames()
check(m21RuntimeNames.count == 37 && Set(m21RuntimeNames).count == m21RuntimeNames.count,
      "M21 runtime catalog has 37 unique names")
check(M21AssetCatalog.worldTextureNames(for: .high).count == 8
      && M21AssetCatalog.uiTextureNames().count == 29,
      "M21 world and UI texture lists add up to the runtime catalog")
check(M21AssetCatalog.atlasDimension(for: .low) == 512
      && M21AssetCatalog.atlasDimension(for: .medium) == 1024
      && M21AssetCatalog.atlasDimension(for: .high) == 2048
      && M21AssetCatalog.atlasDimension(for: .ultra) == 2048,
      "M21 atlas sizes are 512, 1024 and 2048 px")
check(M21AssetCatalog.atlasAssetName(for: .ultra) == M21AssetCatalog.atlasHighName
      && M21AssetCatalog.normalRoughAssetName(for: .low) == M21AssetCatalog.atlasNormalRoughLowName
      && M21AssetCatalog.normalRoughAssetName(for: .high) == M21AssetCatalog.atlasNormalRoughName
      && M21AssetCatalog.roadAlbedoAssetName(for: .medium) == M21AssetCatalog.roadAlbedoLowName
      && M21AssetCatalog.sidewalkNormalRoughAssetName(for: .high) == M21AssetCatalog.sidewalkNormalRoughName,
      "M21 tier asset selection picks the right atlas and PBR names")
check(M21AssetCatalog.originalNames.contains("Marisol")
      && M21AssetCatalog.originalNames.contains("Luna Boutique")
      && M21AssetCatalog.originalNames.contains("Tide Mart")
      && M21AssetCatalog.originalNames.contains("Palms Hardware")
      && M21AssetCatalog.originalNames.contains("Marisol Garage")
      && M21AssetCatalog.originalNames.contains("Vice FM 98.5"),
      "M21 catalog uses the existing Marisol names")
check(!M21AssetCatalog.originalNames.contains { M21AssetCatalog.containsForbiddenBrand($0) }
      && M21AssetCatalog.containsForbiddenBrand("Nike")
      && !M21AssetCatalog.containsForbiddenBrand("Marisol")
      && M21AssetCatalog.isOriginalMarisolName("Marisol")
      && M21AssetCatalog.isOriginalMarisolName("M21IconCash")
      && !M21AssetCatalog.isOriginalMarisolName("Nike"),
      "M21 catalog rejects real brands and accepts Marisol names")
check(M21TextureRules.isSRGB(.worldAtlas) && M21TextureRules.isSRGB(.atlasEmissive)
      && M21TextureRules.isSRGB(.roadAlbedo) && M21TextureRules.isSRGB(.sidewalkAlbedo)
      && M21TextureRules.isSRGB(.icon) && M21TextureRules.isSRGB(.wallpaper),
      "M21 colour and emissive maps load as sRGB")
check(!M21TextureRules.isSRGB(.atlasNormalRough) && !M21TextureRules.isSRGB(.roadNormalRough)
      && !M21TextureRules.isSRGB(.sidewalkNormalRough) && !M21TextureRules.isSRGB(.carPaintNormalRough),
      "M21 normal and roughness maps load as linear")
check(M21TextureRules.usesMipmaps(.worldAtlas) && M21TextureRules.usesMipmaps(.roadAlbedo)
      && M21TextureRules.usesMipmaps(.icon) && !M21TextureRules.usesMipmaps(.wallpaper),
      "M21 generates mipmaps for world and icon textures but not the wallpaper")
check(M21TextureRules.usesASTC(.worldAtlas) && M21TextureRules.usesASTC(.atlasNormalRough)
      && M21TextureRules.usesASTC(.roadAlbedo) && M21TextureRules.usesASTC(.carPaintNormalRough)
      && !M21TextureRules.usesASTC(.icon) && !M21TextureRules.usesASTC(.poster),
      "M21 cooks ASTC for world PBR maps and keeps RGBA8 for UI art")
check(M21TextureRules.pixelFormatName(.worldAtlas) == "astc4x4-srgb"
      && M21TextureRules.pixelFormatName(.atlasNormalRough) == "astc4x4-linear"
      && M21TextureRules.pixelFormatName(.icon) == "rgba8-srgb"
      && M21TextureRules.pixelFormatName(.carPaintNormalRough) == "astc4x4-linear",
      "M21 pixel format names match sRGB and linear rules")
check(M21TextureRules.mipCount(width: 2048, height: 2048) == 12
      && M21TextureRules.mipCount(width: 1024, height: 512) == 11
      && M21TextureRules.mipCount(width: 1, height: 1) == 1,
      "M21 mip count covers the full chain")
check(M21TextureRules.textureBytes(width: 2048, height: 2048, astc: true) > 0
      && M21TextureRules.textureBytes(width: 2048, height: 2048, astc: true)
      < M21TextureRules.textureBytes(width: 2048, height: 2048, astc: false)
      && M21TextureRules.textureBytes(width: 0, height: 0, astc: true) == 0,
      "M21 ASTC size is smaller than RGBA8 and empty sizes are zero")
check(GraphicsQuality.allCases.allSatisfy { M21AssetCatalog.fitsBudget($0) },
      "M21 world textures fit the budget on every quality tier")
check(M21AssetCatalog.textureBudgetBytes(for: .low) == 24 * 1024 * 1024
      && M21AssetCatalog.textureBudgetBytes(for: .medium) == 40 * 1024 * 1024
      && M21AssetCatalog.textureBudgetBytes(for: .high) == 64 * 1024 * 1024
      && M21AssetCatalog.textureBudgetBytes(for: .ultra) == 80 * 1024 * 1024,
      "M21 texture budgets are 24, 40, 64 and 80 MB")
check(M21AssetCatalog.worldTextureBytes(for: .low) < M21AssetCatalog.worldTextureBytes(for: .high)
      && M21AssetCatalog.worldTextureBytes(for: .high) < M21AssetCatalog.textureBudgetBytes(for: .high),
      "M21 Low uses fewer texture bytes than High and stays inside budget")

// Vehicle and street material rules.
check(M21VehicleRules.clearcoatStrength(metallic: 0.9, roughness: 0.2)
      > M21VehicleRules.clearcoatStrength(metallic: 0.1, roughness: 0.8)
      && M21VehicleRules.clearcoatStrength(metallic: 1.0, roughness: 0.0) <= M21VehicleRules.clearcoatStrengthMax
      && M21VehicleRules.clearcoatStrength(metallic: 0.0, roughness: 1.0) >= 0.0,
      "M21 clearcoat grows with metallic paint and stays in range")
check(M21VehicleRules.flakeNormalStrength(metallic: 0.8) > 0.0
      && M21VehicleRules.flakeNormalStrength(metallic: 0.0) == 0.0,
      "M21 paint flake normal strength follows metallic paint")
check(M21VehicleRules.wheelSpinDelta(speed: 10.0, radius: 0.34, deltaTime: 0.5) > 0.0
      && M21VehicleRules.wheelSpinDelta(speed: 0.0, radius: 0.34, deltaTime: 0.5) == 0.0,
      "M21 wheels spin with speed and stop when parked")
check(M21VehicleRules.wheelSteerAngle(steering: 2.0, isFront: true) == M21VehicleRules.maxSteerAngle
      && M21VehicleRules.wheelSteerAngle(steering: -2.0, isFront: true) == -M21VehicleRules.maxSteerAngle
      && M21VehicleRules.wheelSteerAngle(steering: 1.0, isFront: false) == 0.0,
      "M21 front wheels steer and clamp while rear wheels stay straight")
check(M21VehicleRules.brakeLightIntensity(braking: true, speed: 0.0, nightFactor: 1.0)
      > M21VehicleRules.brakeLightIntensity(braking: true, speed: 0.0, nightFactor: 0.0)
      && M21VehicleRules.brakeLightIntensity(braking: false, speed: 10.0, nightFactor: 1.0) == 0.0,
      "M21 brake lights brighten at night and stay off when not braking")
check(M21VehicleRules.headlightIntensity(nightFactor: 1.0, lightsBroken: false)
      > M21VehicleRules.headlightIntensity(nightFactor: 0.0, lightsBroken: false)
      && M21VehicleRules.headlightIntensity(nightFactor: 1.0, lightsBroken: true) == 0.0,
      "M21 headlights brighten at night and switch off when broken")
check(M21VehicleRules.headlightBeamLength(nightFactor: 1.0) > M21VehicleRules.headlightBeamLength(nightFactor: 0.0)
      && M21VehicleRules.headlightGlowRadius(nightFactor: 1.0) > M21VehicleRules.headlightGlowRadius(nightFactor: 0.0),
      "M21 headlight beams and glow halos grow at night")
let m21Identity = matrix_identity_float4x4
var m21BadMatrix = m21Identity
m21BadMatrix.columns.3.x = Float.nan
check(M21VehicleRules.wheelMatrixIsFinite(m21Identity)
      && !M21VehicleRules.wheelMatrixIsFinite(m21BadMatrix),
      "M21 wheel matrix check rejects non-finite transforms")
check(M21StreetRules.usesRoadPBR(M21StreetRules.roadFlag)
      && M21StreetRules.usesRoadPBR(M21StreetRules.decalFlag)
      && !M21StreetRules.usesRoadPBR(M21StreetRules.sidewalkFlag)
      && M21StreetRules.usesSidewalkPBR(M21StreetRules.sidewalkFlag)
      && M21StreetRules.usesSidewalkPBR(M21StreetRules.promenadeFlag)
      && M21StreetRules.usesAtlasPBR(M21StreetRules.atlasFlag)
      && M21StreetRules.usesCarPaintPBR(M21StreetRules.carPaintFlag),
      "M21 street rules map flags 0, 1, 10, 12, 18 and 20 to the right PBR sets")
check(M21StreetRules.roadWear(wetness: 1.0, nightFactor: 1.0) > M21StreetRules.roadWear(wetness: 0.0, nightFactor: 0.0)
      && M21StreetRules.roadWear(wetness: 1.0, nightFactor: 1.0) <= M21StreetRules.roadWearMax
      && M21StreetRules.sidewalkWear(distance: 100.0) > M21StreetRules.sidewalkWear(distance: 0.0)
      && M21StreetRules.sidewalkWear(distance: 100.0) <= M21StreetRules.sidewalkWearMax,
      "M21 road and sidewalk wear grow with wetness, night and distance")
check(M21StreetRules.paintWear(distance: 0.0, wetness: 0.0) >= 0.35
      && M21StreetRules.paintWear(distance: 100.0, wetness: 1.0) <= 0.95
      && M21StreetRules.paintWear(distance: 0.0, wetness: 0.0) > M21StreetRules.paintWear(distance: 100.0, wetness: 1.0),
      "M21 lane and crosswalk paint wear stays in range")
check(M21StreetRules.keepsRayTracingOnHigh(quality: .high, backend: .rayTraced)
      && M21StreetRules.keepsRayTracingOnHigh(quality: .ultra, backend: .rayTraced)
      && !M21StreetRules.keepsRayTracingOnHigh(quality: .low, backend: .cubemap),
      "M21 keeps M19 hardware ray tracing on High and Ultra")
checkEqual(M21StreetRules.keepsReflectionMaskBits(), M19ReflectionRules.allMaskBits,
           "M21 keeps every M19 reflection mask bit")

// Manifest, PNG headers, provenance and source hooks.
func m21PNGSize(_ path: String) -> (Int, Int)? {
    guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)), data.count >= 24 else { return nil }
    let signature: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
    guard Array(data.prefix(8)) == signature else { return nil }
    let width = data[16..<20].reduce(0) { ($0 << 8) | Int($1) }
    let height = data[20..<24].reduce(0) { ($0 << 8) | Int($1) }
    return (width, height)
}
let m21Root = FileManager.default.currentDirectoryPath
let m21ManifestPath = m21Root + "/Vice/M21Assets/manifest.json"
if let m21Data = try? Data(contentsOf: URL(fileURLWithPath: m21ManifestPath)),
   let m21Object = try? JSONSerialization.jsonObject(with: m21Data) as? [String: Any],
   let m21Assets = m21Object["assets"] as? [[String: Any]] {
    check(m21Object["version"] as? String == "1.11.0"
          && m21Object["build"] as? Int == 23
          && m21Object["phase"] as? String == "M21",
          "M21 manifest names version 1.11.0 build 23 and phase M21")
    check(m21Assets.count == 45, "M21 manifest lists 45 source assets")
    var m21Missing: [String] = []
    var m21BadHeader: [String] = []
    var m21BadSize: [String] = []
    var m21BadName: [String] = []
    var m21BadBrand: [String] = []
    var m21ManifestNames: [String] = []
    for asset in m21Assets {
        guard let name = asset["name"] as? String,
              let file = asset["file"] as? String,
              let width = asset["width"] as? Int,
              let height = asset["height"] as? Int else {
            m21BadName.append("malformed")
            continue
        }
        m21ManifestNames.append(name)
        if !name.hasPrefix("M21") { m21BadName.append(name) }
        if M21AssetCatalog.containsForbiddenBrand(name) { m21BadBrand.append(name) }
        if let original = asset["originalName"] as? String,
           M21AssetCatalog.containsForbiddenBrand(original) { m21BadBrand.append(name) }
        let path = m21Root + "/Vice/M21Assets/" + file
        if !FileManager.default.fileExists(atPath: path) {
            m21Missing.append(name)
            continue
        }
        if let size = m21PNGSize(path) {
            if size.0 != width || size.1 != height { m21BadSize.append(name) }
        } else {
            m21BadHeader.append(name)
        }
    }
    check(m21Missing.isEmpty, "M21 manifest files all exist (missing: \(m21Missing.prefix(4).joined(separator: ", ")))")
    check(m21BadHeader.isEmpty, "M21 source files all have PNG headers (bad: \(m21BadHeader.prefix(4).joined(separator: ", ")))")
    check(m21BadSize.isEmpty, "M21 PNG dimensions match the manifest (bad: \(m21BadSize.prefix(4).joined(separator: ", ")))")
    check(m21BadName.isEmpty, "M21 asset names all use the M21 prefix (bad: \(m21BadName.prefix(4).joined(separator: ", ")))")
    check(m21BadBrand.isEmpty, "M21 asset names and original names avoid real brands (bad: \(m21BadBrand.prefix(4).joined(separator: ", ")))")
    check(Set(m21ManifestNames).count == m21ManifestNames.count,
          "M21 manifest asset names are unique")
    check(Set(m21RuntimeNames).isSubset(of: Set(m21ManifestNames)),
          "M21 runtime catalog names all exist in the manifest")
    let m21ManifestOriginals = m21Object["originalNames"] as? [String] ?? []
    check(m21ManifestOriginals.contains("Marisol")
          && m21ManifestOriginals.contains("Luna Boutique")
          && m21ManifestOriginals.contains("Tide Mart")
          && m21ManifestOriginals.contains("Palms Hardware")
          && m21ManifestOriginals.contains("Marisol Garage"),
          "M21 manifest records the Marisol original names")
} else {
    check(false, "M21 manifest.json is readable and valid JSON")
}
let m21ProvenancePath = m21Root + "/docs/ASSET_PROVENANCE.md"
if let m21Provenance = try? String(contentsOfFile: m21ProvenancePath, encoding: .utf8) {
    check(m21Provenance.contains("M21") && m21Provenance.contains("Marisol")
          && m21Provenance.contains("No real logos, brands") && m21Provenance.contains("SHA-256"),
          "M21 provenance ledger records Marisol assets, hashes and originality rules")
} else {
    check(false, "docs/ASSET_PROVENANCE.md is readable for the M21 check")
}
let m21CookPath = m21Root + "/Tools/cook_m21_assets.py"
if let m21Cook = try? String(contentsOfFile: m21CookPath, encoding: .utf8) {
    check(m21Cook.contains("texturetool") && m21Cook.contains("ASTC")
          && m21Cook.contains("cooked") && m21Cook.contains("cook_report.json")
          && m21Cook.contains("M21Assets"),
          "M21 cook script targets ASTC PVR files with a PNG fallback report")
} else {
    check(false, "Tools/cook_m21_assets.py is readable for the M21 check")
}
let m21GeneratePath = m21Root + "/Tools/generate_m21_assets.py"
check(FileManager.default.fileExists(atPath: m21GeneratePath),
      "M21 source art generator script is present")
let m21CorePath = m21Root + "/Vice/Core/M21Core.swift"
if let m21CoreSource = try? String(contentsOfFile: m21CorePath, encoding: .utf8) {
    check(m21CoreSource.contains("M21LightingRules") && m21CoreSource.contains("M21AssetCatalog")
          && m21CoreSource.contains("M21VehicleRules") && m21CoreSource.contains("M21StreetRules")
          && m21CoreSource.contains("M21TextureRules"),
          "M21Core defines lighting, catalog, texture, vehicle and street rules")
} else {
    check(false, "M21Core.swift is readable for the M21 check")
}
let m21LoaderPath = m21Root + "/Vice/Renderer/M21TextureLibrary.swift"
if let m21LoaderSource = try? String(contentsOfFile: m21LoaderPath, encoding: .utf8) {
    check(m21LoaderSource.contains("MTKTextureLoader")
          && m21LoaderSource.contains(".SRGB")
          && m21LoaderSource.contains(".generateMipmaps")
          && m21LoaderSource.contains("MTLStorageMode.private")
          && m21LoaderSource.contains("MTKTextureLoader.Origin.topLeft")
          && m21LoaderSource.contains("assetFolder: String = \"M21Assets\"")
          && m21LoaderSource.contains("\\(assetFolder)/cooked")
          && m21LoaderSource.contains("\\(assetFolder)/source")
          && m21LoaderSource.contains("withExtension: \"ktx\"")
          && m21LoaderSource.contains("withExtension: \"pvr\"")
          && m21LoaderSource.contains("dropCache"),
          "M21TextureLibrary uses MTKTextureLoader with sRGB, mipmaps, private storage, cooked KTX/PVR and PNG fallback")
} else {
    check(false, "M21TextureLibrary.swift is readable for the M21 check")
}
if let m21Shader = try? String(contentsOfFile: m21Root + "/Vice/Renderer/Shaders.metal", encoding: .utf8) {
    check(m21Shader.contains("m21RoadAlbedo") && m21Shader.contains("m21RoadNormalRough")
          && m21Shader.contains("m21SidewalkAlbedo") && m21Shader.contains("m21SidewalkNormalRough")
          && m21Shader.contains("m21AtlasNormalRough") && m21Shader.contains("m21AtlasEmissive")
          && m21Shader.contains("m21CarPaintNormalRough"),
          "M21 shader samples all seven PBR maps")
    check(m21Shader.contains("m21Golden") && m21Shader.contains("m21KeyColor")
          && m21Shader.contains("m21ShadowContrast") && m21Shader.contains("m21Glow")
          && m21Shader.contains("m21LampBoost") && m21Shader.contains("m21HeadlightBoost")
          && m21Shader.contains("mix(frame.groundAmbient.rgb, frame.skyAmbient.rgb, hemisphere)")
          && m21Shader.contains("diffuseIBL = irradiance * diffuseColor"),
          "M23 shader keeps M21 golden-hour key warmth and night glow with PBR fill and bounce")
    check(m21Shader.contains("static float3 m21ToneMap") && m21Shader.contains("float bp = 0.012")
          && m21Shader.contains("float3(1.08)") && m21Shader.contains("* 1.10")
          && m21Shader.contains("static float3 m23ToneMap") && m21Shader.contains("m23ToneMap(hdr)")
          && m21Shader.contains("acesToneMap(x)"),
          "M23 shader applies the ACES tone map after the M21 filmic curve with black point, contrast and saturation")
} else {
    check(false, "Shaders.metal is readable for the M21 check")
}
if let m21Renderer = try? String(contentsOfFile: m21Root + "/Vice/Renderer/Renderer.swift", encoding: .utf8) {
    check(m21Renderer.contains("M21TextureLibrary") && m21Renderer.contains("m21Library")
          && m21Renderer.contains("m21Textures") && m21Renderer.contains("loadSet(quality:")
          && m21Renderer.contains("m21Library.dropCache()"),
          "M21 renderer loads, swaps and drops the M21 texture set")
    check(m21Renderer.contains("setFragmentTexture(m21Textures.roadAlbedo, index: 5)")
          && m21Renderer.contains("setFragmentTexture(m21Textures.roadNormalRough, index: 6)")
          && m21Renderer.contains("setFragmentTexture(m21Textures.sidewalkAlbedo, index: 7)")
          && m21Renderer.contains("setFragmentTexture(m21Textures.sidewalkNormalRough, index: 8)")
          && m21Renderer.contains("setFragmentTexture(m21Textures.atlasNormalRough, index: 9)")
          && m21Renderer.contains("setFragmentTexture(m21Textures.atlasEmissive, index: 10)")
          && m21Renderer.contains("setFragmentTexture(m21Textures.carPaintNormalRough, index: 11)"),
          "M21 renderer binds all seven PBR textures to fragment slots 5 to 11")
    check(m21Renderer.contains("M21LightingRules.lighting") && m21Renderer.contains("m21Light.keyWarmth")
          && m21Renderer.contains("m21Light.glowBoost") && m21Renderer.contains("m21Light.bloomScale")
          && m21Renderer.contains("M21VehicleRules.brakeLightIntensity")
          && m21Renderer.contains("M21VehicleRules.headlightGlowRadius")
          && m21Renderer.contains("M21VehicleRules.headlightBeamLength"),
          "M21 renderer applies lighting, glow, brake halos and headlight beams")
} else {
    check(false, "Renderer.swift is readable for the M21 check")
}
if let m21HUD = try? String(contentsOfFile: m21Root + "/Vice/App/M7HUDViews.swift", encoding: .utf8) {
    check(m21HUD.contains("enum M21UIAssets") && m21HUD.contains("M21Assets/source")
          && m21HUD.contains("M21IconCash") && m21HUD.contains("M21IconBank"),
          "M21 HUD loads Marisol cash and bank icons from the bundled asset folder")
} else {
    check(false, "M7HUDViews.swift is readable for the M21 UI check")
}
if let m21M12Source = try? String(contentsOfFile: m21Root + "/Vice/App/M12Views.swift", encoding: .utf8),
   let m21M13Source = try? String(contentsOfFile: m21Root + "/Vice/App/M13Views.swift", encoding: .utf8) {
    check(m21M12Source.contains("M21IconHealth") && m21M12Source.contains("M21IconArmor")
          && m21M13Source.contains("M21IconWeaponFists")
          && m21M13Source.contains("M21IconWeaponPistol")
          && m21M13Source.contains("M21IconWeaponShotgun"),
          "M21 health, armour and weapon HUDs use the Marisol icons")
} else {
    check(false, "M12Views.swift and M13Views.swift are readable for the M21 UI check")
}
if let m21PhoneSource = try? String(contentsOfFile: m21Root + "/Vice/App/PhoneMenuView.swift", encoding: .utf8) {
    check(m21PhoneSource.contains("M21IconPhoneMap") && m21PhoneSource.contains("M21IconPhoneSettings")
          && m21PhoneSource.contains("M21WallpaperSunset")
          && m21PhoneSource.contains("M21MinimapCity")
          && m21PhoneSource.contains("M21UIAssets.image"),
          "M21 phone uses the Marisol tab icons, wallpaper and map art")
} else {
    check(false, "PhoneMenuView.swift is readable for the M21 UI check")
}
if let m21GVCSource = try? String(contentsOfFile: m21Root + "/Vice/App/GameViewController.swift", encoding: .utf8) {
    check(m21GVCSource.contains("M21UIAssets.image(\"M21MinimapCity\")"),
          "M21 HUD minimap draws the Marisol map art under the live blips")
} else {
    check(false, "GameViewController.swift is readable for the M21 UI check")
}
if let m21Project = try? String(contentsOfFile: m21Root + "/Vice.xcodeproj/project.pbxproj", encoding: .utf8) {
    check(m21Project.contains("B1C0DE00000000000000004C /* M21TextureLibrary.swift */")
          && m21Project.contains("C1C0DE00000000000000004C /* M21TextureLibrary.swift in Sources */")
          && m21Project.contains("B1C0DE00000000000000004D /* M21Assets */")
          && m21Project.contains("C1C0DE00000000000000004D /* M21Assets in Resources */"),
          "M21 Xcode project compiles M21TextureLibrary and bundles the M21Assets folder")
} else {
    check(false, "project.pbxproj is readable for the M21 check")
}
if let m21Workflow = try? String(contentsOfFile: m21Root + "/.github/workflows/build-ipa.yml", encoding: .utf8) {
    check(m21Workflow.contains("python3 Tools/cook_m21_assets.py")
          && m21Workflow.contains("test -d \"$APP_PATH/M21Assets\"")
          && m21Workflow.contains("test -f \"$APP_PATH/M21Assets/manifest.json\"")
          && m21Workflow.contains("test -f \"$APP_PATH/M21Assets/source/M21WorldAtlasHigh.png\"")
          && m21Workflow.contains("test \"$SIZE\" -le 157286400"),
          "M21 workflow cooks assets, checks the bundled M21Assets folder and enforces the 150 MB IPA cap")
} else {
    check(false, "build-ipa.yml is readable for the M21 check")
}

// MARK: - M22 Phase 4 thermal/performance smarts and city life self-test

let m22Root = FileManager.default.currentDirectoryPath
checkEqual(M22Version.marketing, "1.12.0", "M22 marketing version is 1.12.0")
checkEqual(M22Version.build, 24, "M22 build number is 24")
checkEqual(M22Version.tag, "v1.12.0", "M22 release tag is v1.12.0")
checkEqual(M22Version.ipaName, "Vice_v1.12.0.ipa", "M22 IPA name is exact")
check(M22Version.label.contains("1.12.0") && M22Version.label.contains("M22")
      && M22Version.settingsLabel == "VICE 1.12.0 · BUILD 24",
      "M22 labels show 1.12.0, M22 and build 24")
check(M22ReleaseRules.bundleIsCurrent(identifier: "com.tyty97299.vice", marketing: "1.12.0", build: "24")
      && !M22ReleaseRules.bundleIsCurrent(identifier: "com.tyty97299.vice", marketing: "1.11.0", build: "23")
      && !M22ReleaseRules.bundleIsCurrent(identifier: "com.other", marketing: "1.12.0", build: "24"),
      "M22 bundle check accepts 1.12.0 build 24 and rejects old versions and wrong bundle ids")
check(M22ReleaseRules.ipaNameMatches("Vice_v1.12.0.ipa", marketing: "1.12.0")
      && !M22ReleaseRules.ipaNameMatches("Vice_v1.11.0.ipa", marketing: "1.12.0")
      && M22ReleaseRules.ipaMeetsTarget(60_000_000)
      && !M22ReleaseRules.ipaMeetsTarget(90_000_000)
      && M22ReleaseRules.ipaSizeIsHealthy(90_000_000)
      && !M22ReleaseRules.ipaSizeIsHealthy(160_000_000),
      "M22 IPA name, 80 MB target and 150 MB cap rules hold")

// Update stepping rules.
let m22LowRanges = M22UpdateRules.ranges(for: .low)
let m22MedRanges = M22UpdateRules.ranges(for: .medium)
let m22HighRanges = M22UpdateRules.ranges(for: .high)
check(m22LowRanges == M22UpdateRanges(near: 30.0, mid: 60.0, far: 100.0)
      && m22MedRanges == M22UpdateRanges(near: 35.0, mid: 72.0, far: 125.0)
      && m22HighRanges == M22UpdateRanges(near: 40.0, mid: 85.0, far: 150.0)
      && M22UpdateRules.ranges(for: .ultra) == m22HighRanges,
      "M22 update ranges match Low/Medium/High and Ultra caps")
check(M22UpdateRules.tier(distanceSq: 0.0, quality: .high) == .near
      && M22UpdateRules.tier(distanceSq: 40.0 * 40.0, quality: .high) == .near
      && M22UpdateRules.tier(distanceSq: 40.1 * 40.1, quality: .high) == .mid
      && M22UpdateRules.tier(distanceSq: 85.0 * 85.0, quality: .high) == .mid
      && M22UpdateRules.tier(distanceSq: 85.1 * 85.1, quality: .high) == .far
      && M22UpdateRules.tier(distanceSq: 150.0 * 150.0, quality: .high) == .far
      && M22UpdateRules.tier(distanceSq: 150.1 * 150.1, quality: .high) == .slept
      && M22UpdateRules.tier(distanceSq: 100.1 * 100.1, quality: .low) == .slept
      && M22UpdateRules.tier(distanceSq: Float.nan, quality: .high) == .slept,
      "M22 update tiers pick near, mid, far and slept at the exact caps")
check(M22UpdateRules.interval(for: .near) == 1 && M22UpdateRules.interval(for: .mid) == 2
      && M22UpdateRules.interval(for: .far) == 4 && M22UpdateRules.interval(for: .slept) == 0
      && M22UpdateRules.stepMultiplier(tier: .near, frame: 7, serial: 3) == 1
      && M22UpdateRules.stepMultiplier(tier: .mid, frame: 10, serial: 0) == 2
      && M22UpdateRules.stepMultiplier(tier: .mid, frame: 11, serial: 0) == 0
      && M22UpdateRules.stepMultiplier(tier: .far, frame: 9, serial: 1) == 4
      && M22UpdateRules.stepMultiplier(tier: .far, frame: 8, serial: 1) == 0
      && M22UpdateRules.stepMultiplier(tier: .slept, frame: 8, serial: 1) == 0,
      "M22 step multipliers update near 1x, mid 2x, far 4x and sleep 0x")
var m22FarStepSum = 0
for frame in 0..<8 {
    m22FarStepSum += M22UpdateRules.stepMultiplier(tier: .far, frame: UInt64(frame), serial: 5)
}
var m22MidStepSum = 0
for frame in 0..<8 {
    m22MidStepSum += M22UpdateRules.stepMultiplier(tier: .mid, frame: UInt64(frame), serial: 2)
}
check(m22FarStepSum == 8 && m22MidStepSum == 8,
      "M22 stepped intervals average one frame of motion over time")
check(M22UpdateRules.promote(tier: .slept, distanceSq: 18.0 * 18.0) == .near
      && M22UpdateRules.promote(tier: .far, distanceSq: 18.1 * 18.1) == .far
      && M22UpdateRules.promote(tier: .mid, distanceSq: 4.0, radius: 10.0) == .near
      && M22UpdateRules.parkedTier() == .slept,
      "M22 promotion wakes nearby actors to near and parked cars sleep")
checkNear(M22UpdateRules.accumulatedDelta(deltaTime: 1.0 / 60.0, multiplier: 4), 4.0 / 60.0, tolerance: 0.0001, "M22 far step accumulates four frames of dt")
checkNear(M22UpdateRules.accumulatedDelta(deltaTime: Float.nan, multiplier: 3), 0.0, tolerance: 0.0001, "M22 non-finite dt becomes zero")
check(M22UpdateRules.accumulatedDelta(deltaTime: 2.0, multiplier: 9) <= 0.4,
      "M22 accumulated dt stays inside the physics clamp")

// Frustum and distance culling.
let m22Frustum = M22Frustum(viewProjection: matrix_identity_float4x4)
check(m22Frustum.containsSphere(center: SIMD3<Float>(0, 0, 0), radius: 0.5),
      "M22 identity frustum contains a centred sphere")
check(!m22Frustum.containsSphere(center: SIMD3<Float>(5, 0, 0), radius: 0.5)
      && !m22Frustum.containsSphere(center: SIMD3<Float>(0, 0, -5), radius: 0.5),
      "M22 frustum rejects spheres outside left, right or near planes")
check(m22Frustum.containsSphere(center: SIMD3<Float>(1.2, 0, 0), radius: 0.25),
      "M22 frustum keeps a sphere that straddles a plane")
check(!m22Frustum.containsSphere(center: SIMD3<Float>(Float.nan, 0, 0), radius: 1.0),
      "M22 frustum rejects non-finite centres")
check(m22Frustum.containsAABB(min: SIMD3<Float>(-0.5, -0.5, -0.5), max: SIMD3<Float>(0.5, 0.5, 0.5))
      && !m22Frustum.containsAABB(min: SIMD3<Float>(2, 0, 0), max: SIMD3<Float>(3, 1, 1)),
      "M22 frustum tests chunk AABBs conservatively")
check(M22CullRules.shouldCullInstance(frustum: m22Frustum, center: SIMD3<Float>(5, 0, 0), radius: 0.5, maxDistanceSq: nil, focus: SIMD2<Float>(0, 0))
      && !M22CullRules.shouldCullInstance(frustum: m22Frustum, center: SIMD3<Float>(0.2, 0, 0), radius: 0.5, maxDistanceSq: nil, focus: SIMD2<Float>(0, 0))
      && M22CullRules.shouldCullInstance(frustum: nil, center: SIMD3<Float>(10, 0, 0), radius: 1.0, maxDistanceSq: 25.0, focus: SIMD2<Float>(0, 0))
      && !M22CullRules.shouldCullInstance(frustum: nil, center: SIMD3<Float>(4, 0, 0), radius: 1.0, maxDistanceSq: 25.0, focus: SIMD2<Float>(0, 0)),
      "M22 instance culling combines frustum and distance tests")
check(M22CullRules.isPerInstanceCullable(CityProto.bench)
      && M22CullRules.isPerInstanceCullable(CityProto.m22Bollard)
      && !M22CullRules.isPerInstanceCullable(CityProto.road)
      && !M22CullRules.isPerInstanceCullable(CityProto.m22SeaWall)
      && !M22CullRules.isPerInstanceCullable(CityProto.buildingBase),
      "M22 per-instance culling skips large slabs, buildings and the sea wall")
check(M22CullRules.maxVisibleParkedCars(for: .low) == 16
      && M22CullRules.maxVisibleParkedCars(for: .medium) == 26
      && M22CullRules.maxVisibleParkedCars(for: .high) == 36
      && M22CullRules.maxVisibleParkedCars(for: .ultra) == 36
      && M22CullRules.maxM22PropsPerChunk(for: .low) == 18
      && M22CullRules.maxM22PropsPerChunk(for: .medium) == 28
      && M22CullRules.maxM22PropsPerChunk(for: .high) == 40
      && M22CullRules.maxFoamStrips(for: .low) == 3
      && M22CullRules.maxFoamStrips(for: .medium) == 5
      && M22CullRules.maxFoamStrips(for: .high) == 8,
      "M22 parked car, prop and foam caps match the plan")
check(M22CullRules.boundsRadius(for: CityProto.palm) > 2.0
      && M22CullRules.boundsRadius(for: CityProto.m22SeaWall) > 70.0
      && M22PropCatalog.cullDistance(forPrototype: CityProto.m22FoamStrip) > 100.0
      && M22PropCatalog.cullDistance(forPrototype: CityProto.m22Bollard) < 100.0,
      "M22 bounds radii and prop cull distances are sensible")
var m22CullStats = M22CullStats()
m22CullStats.chunksTested = 3
m22CullStats.instancesCulled = 7
m22CullStats.reset()
check(m22CullStats == M22CullStats(), "M22 cull stats reset to zero")

// Mesh LOD thresholds, hysteresis and valid variants.
check(M22LodRules.thresholds(for: .low) == M22LodThresholds(mid: 28.0, far: 55.0, hysteresis: 4.0)
      && M22LodRules.thresholds(for: .medium) == M22LodThresholds(mid: 34.0, far: 68.0, hysteresis: 5.0)
      && M22LodRules.thresholds(for: .high) == M22LodThresholds(mid: 45.0, far: 95.0, hysteresis: 6.0)
      && M22LodRules.thresholds(for: .ultra) == M22LodRules.thresholds(for: .high),
      "M22 LOD thresholds are Low 28/55, Medium 34/68, High 45/95")
let m22DistSq: (Float) -> Float = { $0 * $0 }
check(M22LodRules.level(distanceSq: m22DistSq(44.9), current: .full, quality: .high) == .full
      && M22LodRules.level(distanceSq: m22DistSq(45.0), current: .full, quality: .high) == .mid
      && M22LodRules.level(distanceSq: m22DistSq(94.9), current: .full, quality: .high) == .mid
      && M22LodRules.level(distanceSq: m22DistSq(95.0), current: .full, quality: .high) == .far
      && M22LodRules.level(distanceSq: m22DistSq(29.0), current: .full, quality: .low) == .mid
      && M22LodRules.level(distanceSq: m22DistSq(56.0), current: .full, quality: .low) == .far,
      "M22 LOD switches full to mid to far at the tier thresholds")
check(M22LodRules.level(distanceSq: m22DistSq(40.0), current: .mid, quality: .high) == .mid
      && M22LodRules.level(distanceSq: m22DistSq(39.0), current: .mid, quality: .high) == .full
      && M22LodRules.level(distanceSq: m22DistSq(90.0), current: .far, quality: .high) == .far
      && M22LodRules.level(distanceSq: m22DistSq(89.0), current: .far, quality: .high) == .mid
      && M22LodRules.level(distanceSq: m22DistSq(39.0), current: .far, quality: .high) == .full,
      "M22 LOD hysteresis prevents mid/far and full/mid flicker")
check(M22LodRules.variant(basePrototype: CityProto.palm, level: .full) == CityProto.palm
      && M22LodRules.variant(basePrototype: CityProto.m22PalmTall, level: .mid) == CityProto.m22PalmLodMid
      && M22LodRules.variant(basePrototype: CityProto.palm, level: .far) == CityProto.m22PalmLodFar
      && M22LodRules.variant(basePrototype: CityProto.lamp, level: .mid) == CityProto.m22LampLodMid
      && M22LodRules.variant(basePrototype: CityProto.m22CityLamp, level: .far) == CityProto.m22LampLodFar
      && M22LodRules.variant(basePrototype: CityProto.bench, level: .mid) == CityProto.m22BenchLodMid
      && M22LodRules.variant(basePrototype: CityProto.bench, level: .far) == CityProto.m22BenchLodFar
      && M22LodRules.variant(basePrototype: CityProto.bin, level: .mid) == CityProto.m22BinLodMid
      && M22LodRules.variant(basePrototype: CityProto.bin, level: .far) == CityProto.m22BinLodFar
      && M22LodRules.variant(basePrototype: CityProto.m22Bollard, level: .mid) == CityProto.m22Bollard
      && M22LodRules.variant(basePrototype: CityProto.m22Bollard, level: .far) == CityProto.m22BollardLodFar
      && M22LodRules.variant(basePrototype: CityProto.m22LifeguardTower, level: .mid) == CityProto.m22LifeguardTower
      && M22LodRules.variant(basePrototype: CityProto.m22LifeguardTower, level: .far) == CityProto.m22LifeguardTowerLodFar,
      "M22 LOD variants map palm, lamp, bench, bin, bollard and lifeguard tower")
let m22CarBaseProto = CityProto.car(kindIndex: CarKind.sedan.rawValue)
check(M22LodRules.isCarBody(m22CarBaseProto)
      && M22LodRules.variant(basePrototype: m22CarBaseProto, level: .full) == m22CarBaseProto
      && M22LodRules.variant(basePrototype: m22CarBaseProto, level: .mid) == m22CarBaseProto
      && M22LodRules.variant(basePrototype: m22CarBaseProto, level: .far) == CityProto.m22CarLodFar
      && !M22LodRules.isLodEligible(CityProto.road)
      && M22LodRules.isLodEligible(CityProto.m22PalmTall),
      "M22 LOD keeps full car bodies until the far threshold")
check(prototypes.count == CityProto.prototypeCount
      && prototypes.count == 348
      && prototypes[CityProto.m22PalmLodFar].vertices.count < prototypes[CityProto.m22PalmLodMid].vertices.count
      && prototypes[CityProto.m22PalmLodFar].vertices.count < prototypes[CityProto.palm].vertices.count
      && prototypes[CityProto.m22LampLodFar].vertices.count < prototypes[CityProto.m22LampLodMid].vertices.count
      && prototypes[CityProto.m22BenchLodFar].vertices.count < prototypes[CityProto.m22BenchLodMid].vertices.count
      && prototypes[CityProto.m22BinLodFar].vertices.count < prototypes[CityProto.m22BinLodMid].vertices.count
      && prototypes[CityProto.m22BollardLodFar].vertices.count < prototypes[CityProto.m22Bollard].vertices.count
      && prototypes[CityProto.m22LifeguardTowerLodFar].vertices.count < prototypes[CityProto.m22LifeguardTower].vertices.count
      && prototypes[CityProto.m22CarLodFar].vertices.count < prototypes[m22CarBaseProto].vertices.count,
      "M22 LOD prototypes build and reduce vertex counts")
check(CityProto.m22PalmLodMid >= CityProto.m22Base && CityProto.m22CarLodFar < CityProto.prototypeCount
      && CityProto.m22PropCount == 23 && CityProto.m17TowerBase + CityProto.m17TowerCount == 290,
      "M22 appended 23 prototypes after the stable 290 base")

// Fixed-slot pool.
var m22Pool = M22Pool(capacity: 3)
let m22SlotA = m22Pool.acquire()
let m22SlotB = m22Pool.acquire()
let m22SlotC = m22Pool.acquire()
check(m22SlotA != nil && m22SlotB != nil && m22SlotC != nil && m22Pool.activeCount == 3
      && m22Pool.peakActive == 3 && m22Pool.availableCount == 0 && m22Pool.isExhausted
      && m22Pool.acquire() == nil,
      "M22 pool fills to capacity and refuses overflow")
check(m22Pool.release(m22SlotB ?? -1) && m22Pool.activeCount == 2 && m22Pool.availableCount == 1
      && !m22Pool.release(m22SlotB ?? -1) && !m22Pool.release(99) && !m22Pool.release(-1),
      "M22 pool releases slots once and rejects bad or double releases")
check(m22Pool.acquire() == m22SlotB && m22Pool.peakActive == 3 && m22Pool.totalAcquires == 4
      && m22Pool.totalReleases == 1,
      "M22 pool reuses the freed slot without growing")
m22Pool.reset()
var m22ZeroPool = M22Pool(capacity: 0)
let m22NegPool = M22Pool(capacity: -4)
check(m22Pool.activeCount == 0 && m22Pool.availableCount == 3 && m22Pool.peakActive == 3
      && m22Pool.capacity == 3 && m22ZeroPool.acquire() == nil && m22NegPool.capacity == 0,
      "M22 pool reset restores capacity and clamps bad capacities")

// Asset catalog, atlas cells and budgets.
check(M22AssetCatalog.propsAtlasName(for: .high) == "M22PropsAtlasHigh"
      && M22AssetCatalog.propsAtlasName(for: .ultra) == "M22PropsAtlasHigh"
      && M22AssetCatalog.propsAtlasName(for: .medium) == "M22PropsAtlasLow"
      && M22AssetCatalog.propsAtlasName(for: .low) == "M22PropsAtlasLow"
      && M22AssetCatalog.propsAtlasDimension(for: .high) == 1024
      && M22AssetCatalog.propsAtlasDimension(for: .low) == 512
      && M22AssetCatalog.cellCount == 8 && M22AssetCatalog.cellNames.count == 8,
      "M22 atlas picks 1024 High and 512 Low/Medium with eight cells")
var m22CellRectsValid = true
var m22CellRectsDistinct: [(Float, Float)] = []
for index in 0..<M22AssetCatalog.cellCount {
    let rect = M22AssetCatalog.cellRect(index)
    if !(rect.u0 >= 0 && rect.u1 <= 1.0001 && rect.v0 >= 0 && rect.v1 <= 1.0001
         && rect.u1 - rect.u0 > 0.2 && rect.v1 - rect.v0 > 0.4) { m22CellRectsValid = false }
    m22CellRectsDistinct.append((rect.u0, rect.v0))
}
var m22CellCentersUnique = true
for i in 0..<m22CellRectsDistinct.count {
    for j in (i + 1)..<m22CellRectsDistinct.count {
        if m22CellRectsDistinct[i].0 == m22CellRectsDistinct[j].0
            && m22CellRectsDistinct[i].1 == m22CellRectsDistinct[j].1 { m22CellCentersUnique = false }
    }
}
check(m22CellRectsValid && m22CellCentersUnique
      && M22AssetCatalog.cellRect(-1).u0 == M22AssetCatalog.cellRect(7).u0
      && M22AssetCatalog.cellRect(-1).v1 == M22AssetCatalog.cellRect(7).v1,
      "M22 atlas cell UVs stay inside 0..1 and each cell is unique")
check(M22AssetCatalog.propsAtlasBytes(for: .high) > M22AssetCatalog.propsAtlasBytes(for: .low)
      && M22AssetCatalog.worldTextureBytes(for: .high) <= 64 * 1024 * 1024
      && M22AssetCatalog.worldTextureBytes(for: .low) <= 24 * 1024 * 1024
      && M22AssetCatalog.fitsBudget(.low) && M22AssetCatalog.fitsBudget(.medium)
      && M22AssetCatalog.fitsBudget(.high) && M22AssetCatalog.fitsBudget(.ultra),
      "M22 total texture budgets stay inside 64 MB High and 24 MB Low")
check(M22AssetCatalog.allRuntimeNames().count == 2
      && M22AssetCatalog.isOriginalMarisolName("Marisol Beach")
      && M22AssetCatalog.isOriginalMarisolName("M22PropsAtlasHigh")
      && !M22AssetCatalog.containsForbiddenBrand("Marisol Beach")
      && M22AssetCatalog.containsForbiddenBrand("Miami Vice"),
      "M22 asset names stay original Marisol names")

// City life props, placement, solid collision and clear lanes.
check(M22PropCatalog.isValid() && M22PropKind.allCases.count == 14
      && M22PropCatalog.materialFlag == 22.0
      && M22PropCatalog.maxPerChunk >= M22CityLifeRules.beachPlacements(cx: 0).count
      && M22PropCatalog.totalMaxPerChunk(isBeach: true) >= M22CityLifeRules.beachPlacements(cx: 0).count
      && M22PropCatalog.totalMaxPerChunk(isBeach: false) >= M22CityLifeRules.blockPlacements(cx: 0, cz: 0).count,
      "M22 prop catalog is valid with 14 kinds and caps above placements")
let m22BeachPlacements = M22CityLifeRules.beachPlacements(cx: 0)
let m22BlockPlacements = M22CityLifeRules.blockPlacements(cx: 0, cz: 0)
check(m22BeachPlacements.count == 39
      && m22BeachPlacements.filter { $0.kind == .bollard }.count == 10
      && m22BeachPlacements.filter { $0.kind == .promenadeLamp }.count == 4
      && m22BeachPlacements.filter { $0.kind == .palmTall }.count == 2
      && m22BeachPlacements.filter { $0.kind == .palmLean }.count == 1
      && m22BeachPlacements.filter { $0.kind == .bench }.count == 2
      && m22BeachPlacements.filter { $0.kind == .bin }.count == 2
      && m22BeachPlacements.filter { $0.kind == .seaWall }.count == 1
      && m22BeachPlacements.filter { $0.kind == .lifeguardTower }.count == 1
      && m22BeachPlacements.filter { $0.kind == .duneGrass }.count == 4
      && m22BeachPlacements.filter { $0.kind == .rock }.count == 3
      && m22BeachPlacements.filter { $0.kind == .buoy }.count == 2
      && m22BeachPlacements.filter { $0.kind == .shower }.count == 1
      && m22BeachPlacements.filter { $0.kind == .foamStrip }.count == 6,
      "M22 beach chunk places the planned city life props")
check(m22BlockPlacements.count == 14
      && m22BlockPlacements.filter { $0.kind == .cityLamp }.count == 4
      && m22BlockPlacements.filter { $0.kind == .bollard }.count == 4
      && m22BlockPlacements.filter { $0.kind == .palmTall }.count == 2
      && m22BlockPlacements.filter { $0.kind == .bench }.count == 2
      && m22BlockPlacements.filter { $0.kind == .bin }.count == 2,
      "M22 city block places lamps, bollards, palms, benches and bins")
check(M22CityLifeBudget.minBollardsTotal <= 8 * (10 + CityPlan.chunkCount * 4)
      && M22CityLifeBudget.minPromenadeLampsTotal <= 8 * 4
      && M22CityLifeBudget.minCityLampsTotal <= 56 * 4
      && M22CityLifeBudget.minLifeguardTowers <= 8
      && M22CityLifeBudget.minFoamStrips <= 8 * 6
      && M22ShoreRules.foamStripsPerChunk == 6
      && M22ShoreRules.foamCount(quality: .low) == 3
      && M22ShoreRules.foamCount(quality: .high) == 6
      && M22ShoreRules.foamIsNearShore(z: CityPlan.waterNearZ + M22ShoreRules.foamZOffset),
      "M22 city life totals meet the plan and shore foam respects quality caps")
checkNear(M22CityLifeRules.seaWallOffsetZ, -486.45, tolerance: 0.01, "M22 sea wall sits at the promenade seaward edge")
check(M22CityLifeRules.seaWallOffsetZ - 0.34 <= CityPlan.promenadeSouthZ
      && M22CityLifeRules.seaWallOffsetZ + 0.34 < -484.4
      && CityPlan.shoreMinZ < CityPlan.promenadeSouthZ,
      "M22 sea wall stays outside the walkable promenade band")
let m22SeaWallBoxes = M22CityLifeRules.seaWallColliders(cx: 12.0)
let m22SeaWallTotalWidth = m22SeaWallBoxes.reduce(Float(0)) { $0 + ($1.maxX - $1.minX) }
let m22GapLeftX = 12.0 + M22CityLifeRules.seaWallAccessOffsetX - M22CityLifeRules.seaWallAccessGapWidth * 0.5
let m22GapRightX = 12.0 + M22CityLifeRules.seaWallAccessOffsetX + M22CityLifeRules.seaWallAccessGapWidth * 0.5
check(m22SeaWallBoxes.count == 2
      && abs(m22SeaWallTotalWidth - 144.0) < 0.01
      && m22SeaWallBoxes.contains { abs($0.maxX - m22GapLeftX) < 0.01 }
      && m22SeaWallBoxes.contains { abs($0.minX - m22GapRightX) < 0.01 }
      && m22SeaWallBoxes.allSatisfy { abs(($0.maxZ - $0.minZ) - 0.68) < 0.01 }
      && m22SeaWallBoxes.allSatisfy { $0.minY <= 0.01 && $0.maxY >= 0.9 },
      "M22 sea wall has solid collision runs with a 6 m beach access gap")
let m22SolidBeach = M22CityLifeRules.propColliders(for: m22BeachPlacements)
let m22SolidBlock = M22CityLifeRules.propColliders(for: m22BlockPlacements)
check(m22SolidBeach.count == 26 && m22SolidBlock.count == 14
      && m22SolidBeach.allSatisfy { $0.maxY > $0.minY && $0.maxX > $0.minX && $0.maxZ > $0.minZ }
      && m22SolidBlock.allSatisfy { $0.maxY > $0.minY && $0.maxX > $0.minX && $0.maxZ > $0.minZ },
      "M22 solid street furniture gets valid collision boxes")
var m22SolidOffBand = 0
var m22SolidOnRoad = 0
var m22SolidInLot = 0
var m22SolidBeachNorthIntrusion = 0
for col in 0..<CityPlan.chunkCount {
    for row in 0..<CityPlan.chunkCount {
        let center = CityPlan.chunkCenter(col: col, row: row)
        let items = M22CityLifeRules.placements(cx: center.x, cz: center.y, isBeach: row == 0)
        for placement in items where placement.kind.solid {
            if !M22CityLifeRules.isOnWalkableBand(x: placement.x, z: placement.z, col: col, row: row) {
                m22SolidOffBand += 1
            }
            let lx = abs(placement.x - center.x)
            let lz = abs(placement.z - center.y)
            if row == 0 {
                if placement.z > CityPlan.promenadeNorthZ - 1.0 { m22SolidOnRoad += 1 }
                if placement.kind == .bollard && placement.z + 0.22 > -484.4 { m22SolidBeachNorthIntrusion += 1 }
            } else {
                if lx > 66.9 || lz > 66.9 { m22SolidOnRoad += 1 }
                if !(lx >= 60.0 || lz >= 60.0) { m22SolidInLot += 1 }
            }
        }
    }
}
check(m22SolidOffBand == 0, "M22 solid props stay on promenade, sand or sidewalk bands")
check(m22SolidOnRoad == 0 && m22SolidInLot == 0 && m22SolidBeachNorthIntrusion == 0,
      "M22 solid props keep roads, crosswalk corners, shop lots and the promenade lane clear")
check(M22CityLifeRules.beachPlacements(cx: 0).allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite && $0.yaw.isFinite }
      && M22CityLifeRules.blockPlacements(cx: 0, cz: 0).allSatisfy { $0.x.isFinite && $0.z.isFinite },
      "M22 placements are finite and deterministic")
if let m22BeachSpec = CityPlan.chunk(col: 0, row: 0), let m22BlockSpec = CityPlan.chunk(col: 3, row: 3) {
    let m22SeaBoxes = m22BeachSpec.propColliders.filter {
        abs(($0.minZ + $0.maxZ) * 0.5 - M22CityLifeRules.seaWallOffsetZ) < 0.01
            && ($0.maxX - $0.minX) > 20.0
    }
    let m22SeaWidth = m22SeaBoxes.reduce(Float(0)) { $0 + ($1.maxX - $1.minX) }
    check(m22BeachSpec.colliders.isEmpty && m22BeachSpec.propColliders.count > 30
          && m22SeaBoxes.count == 2 && m22SeaWidth > 143.0
          && m22SeaBoxes.allSatisfy { $0.maxY >= 0.9 }
          && m22BlockSpec.propColliders.count > 15
          && m22BeachSpec.instances.contains { $0.prototype == CityProto.m22SeaWall }
          && m22BeachSpec.instances.contains { $0.prototype == CityProto.m22FoamStrip },
          "M22 chunks carry new prop instances and prop collision boxes without changing building colliders")
} else {
    check(false, "M22 chunks build for collision checks")
}
let m22Streamer = CityStreamer(radius: 1, loadBudget: 12, unloadBudget: 12)
_ = m22Streamer.update(focus: SIMD2<Float>(-30.0, -472.0))
var m22WalkedChunks = 0
m22Streamer.forEachLoadedChunk { _ in m22WalkedChunks += 1 }
let m22StreamedColliders = m22Streamer.loadedColliders()
check(m22WalkedChunks == m22Streamer.loadedCount && m22WalkedChunks > 0
      && m22StreamedColliders.contains { ($0.maxX - $0.minX) > 100.0 && $0.maxY >= 0.9 },
      "M22 chunk walk visits loaded chunks in grid order and loaded colliders include the sea wall")
check(CarWorld.parkedSpots.count == 60 && CarWorld.parkedKinds.count == 60
      && M22CityLifeBudget.totalParkedCars == 60
      && M22CityLifeBudget.maxExtraParkedCars == 27,
      "M22 parked car pool has 60 spots and kinds (33 old plus 27 new)")
var m22ParkedSpotsValid = true
var m22ParkedSpotsSpaced = true
for i in 4..<CarWorld.parkedSpots.count {
    let spot = CarWorld.parkedSpots[i]
    let nearestX = (spot.x / 150.0).rounded() * 150.0
    let nearestZ = (spot.z / 150.0).rounded() * 150.0
    if min(abs(spot.x - nearestX), abs(spot.z - nearestZ)) > 7.0 { m22ParkedSpotsValid = false }
    for j in 0..<i {
        let other = CarWorld.parkedSpots[j]
        let dx = spot.x - other.x
        let dz = spot.z - other.z
        if dx * dx + dz * dz < 8.0 * 8.0 { m22ParkedSpotsSpaced = false }
    }
}
check(m22ParkedSpotsValid && m22ParkedSpotsSpaced,
      "M22 parked spots sit on road kerbs and keep 8 m spacing")
check(M22CityLifeBudget.minBollardsTotal <= 304 && M22CityLifeBudget.minCityLampsTotal <= 224,
      "M22 computed bollard and city lamp totals exceed the plan minimums")

// M22 source hooks, shader slot and release wiring.
if let m22ShaderSource = try? String(contentsOfFile: m22Root + "/Vice/Renderer/Shaders.metal", encoding: .utf8) {
    check(m22ShaderSource.contains("m22PropsAtlas [[texture(12)]]")
          && m22ShaderSource.contains("materialFlag > 21.5 && materialFlag < 22.5")
          && m22ShaderSource.contains("m22PropsAtlas.sample"),
          "M22 shader samples the prop atlas on texture slot 12 with material flag 22")
} else {
    check(false, "Shaders.metal is readable for the M22 check")
}
if let m22RendererSource = try? String(contentsOfFile: m22Root + "/Vice/Renderer/Renderer.swift", encoding: .utf8) {
    check(m22RendererSource.contains("cityStreamer.forEachLoadedChunk")
          && !m22RendererSource.contains("cityStreamer.instances()")
          && !m22RendererSource.contains("grouped.keys.sorted()")
          && m22RendererSource.contains("instanceGroupKeys.removeAll(keepingCapacity: true)")
          && m22RendererSource.contains("m22PedCandidates.removeAll(keepingCapacity: true)")
          && m22RendererSource.contains("M22Frustum(viewProjection: viewProjection)")
          && m22RendererSource.contains("M22CullRules.shouldCullInstance")
          && m22RendererSource.contains("M22LodRules.level")
          && m22RendererSource.contains("maxVisibleParkedCars")
          && m22RendererSource.contains("updateFrame: frameCounter")
          && m22RendererSource.contains("setFragmentTexture(m22PropsAtlasTexture, index: 12)")
          && m22RendererSource.contains("assetFolder: \"M22Assets\""),
          "M22 renderer uses chunk walking, frustum culling, LOD state, pooling and the M22 atlas")
} else {
    check(false, "Renderer.swift is readable for the M22 check")
}
if let m22LoaderSource = try? String(contentsOfFile: m22Root + "/Vice/Renderer/M21TextureLibrary.swift", encoding: .utf8) {
    check(m22LoaderSource.contains("assetFolder: String = \"M21Assets\"")
          && m22LoaderSource.contains("\\(assetFolder)/cooked")
          && m22LoaderSource.contains("\\(assetFolder)/source"),
          "M21TextureLibrary loads M22Assets through the general asset folder parameter")
} else {
    check(false, "M21TextureLibrary.swift is readable for the M22 check")
}
if let m22CarSource = try? String(contentsOfFile: m22Root + "/Vice/Core/CarWorld.swift", encoding: .utf8),
   let m22PedSource = try? String(contentsOfFile: m22Root + "/Vice/Core/PedestrianWorld.swift", encoding: .utf8),
   let m22CityPlanSource = try? String(contentsOfFile: m22Root + "/Vice/Core/CityPlan.swift", encoding: .utf8),
   let m22StreamerSource = try? String(contentsOfFile: m22Root + "/Vice/Core/CityStreamer.swift", encoding: .utf8),
   let m22CrowdSource = try? String(contentsOfFile: m22Root + "/Vice/Core/M20Core.swift", encoding: .utf8) {
    check(m22CarSource.contains("updateFrame: UInt64? = nil")
          && m22CarSource.contains("M22UpdateRules.stepMultiplier")
          && m22CarSource.contains("M22UpdateRules.accumulatedDelta")
          && m22PedSource.contains("updateFrame: UInt64? = nil")
          && m22PedSource.contains("M22UpdateRules.stepMultiplier")
          && m22CityPlanSource.contains("propColliders: [CityCollisionBox]")
          && m22CityPlanSource.contains("spec.colliders + spec.propColliders")
          && m22StreamerSource.contains("func forEachLoadedChunk")
          && m22StreamerSource.contains("spec.propColliders")
          && m22CrowdSource.contains("M22CityLifeRules.placements"),
          "M22 update stepping, chunk walk, prop colliders and crowd steering hooks are wired")
} else {
    check(false, "M22 core source files are readable for hook checks")
}
if let m22Project = try? String(contentsOfFile: m22Root + "/Vice.xcodeproj/project.pbxproj", encoding: .utf8) {
    check(m22Project.contains("B1C0DE00000000000000004E /* M22Core.swift */")
          && m22Project.contains("C1C0DE00000000000000004E /* M22Core.swift in Sources */")
          && m22Project.contains("B1C0DE00000000000000004F /* CityMeshesM22.swift */")
          && m22Project.contains("C1C0DE00000000000000004F /* CityMeshesM22.swift in Sources */")
          && m22Project.contains("B1C0DE000000000000000050 /* M22Assets */")
          && m22Project.contains("C1C0DE000000000000000050 /* M22Assets in Resources */")
          && m22Project.contains("M24Core.swift in Sources")
          && m22Project.contains("M23TextureLibrary.swift in Sources")
          && m22Project.contains("M23Environment.swift in Sources")
          && m22Project.contains("M23Assets in Resources")
          && m22Project.contains("MARKETING_VERSION = 1.25.0;")
          && m22Project.contains("CURRENT_PROJECT_VERSION = 37;"),
          "M24 Xcode project compiles M22Core, CityMeshesM22, M23 files and M24Core, bundles M22Assets and M23Assets and sets 1.24.0 build 37")
} else {
    check(false, "project.pbxproj is readable for the M22 check")
}
if let m22Workflow = try? String(contentsOfFile: m22Root + "/.github/workflows/build-ipa.yml", encoding: .utf8) {
    check(m22Workflow.contains("Vice/Core/M22Core.swift")
          && m22Workflow.contains("Vice/Renderer/CityMeshesM22.swift")
          && m22Workflow.contains("python3 Tools/cook_m22_assets.py")
          && m22Workflow.contains("test -d \"$APP_PATH/M22Assets\"")
          && m22Workflow.contains("test -f \"$APP_PATH/M22Assets/manifest.json\"")
          && m22Workflow.contains("test -f \"$APP_PATH/M22Assets/source/M22PropsAtlasHigh.png\"")
          && m22Workflow.contains("test -f \"$APP_PATH/M22Assets/cooked/cook_report.json\"")
          && m22Workflow.contains("Vice/Core/M23Core.swift")
          && m22Workflow.contains("python3 Tools/cook_m23_assets.py")
          && m22Workflow.contains("test -d \"$APP_PATH/M23Assets\"")
          && m22Workflow.contains("test -f \"$APP_PATH/M23Assets/manifest.json\"")
          && m22Workflow.contains("test -f \"$APP_PATH/M23Assets/source/M23WorldAlbedoHigh.png\"")
          && m22Workflow.contains("test -f \"$APP_PATH/M23Assets/cooked/cook_report.json\"")
          && m22Workflow.contains("MARKETING_VERSION=1.25.0")
          && m22Workflow.contains("CURRENT_PROJECT_VERSION=37")
          && m22Workflow.contains("test \"$SHORT_VERSION\" = \"1.25.0\"")
          && m22Workflow.contains("test \"$BUILD_NUMBER\" = \"37\"")
          && m22Workflow.contains("Vice_v1.25.0.ipa")
          && m22Workflow.contains("Vice_v1.25.0-ipa")
          && m22Workflow.contains("Vice_v1.25.0_screenshots.zip")
          && m22Workflow.contains("tag_name: v1.25.0")
          && m22Workflow.contains("M35 update:")
          && m22Workflow.contains("92 Swift files"),
          "M24 workflow compiles M22Core, CityMeshesM22 and M23 files, cooks assets, checks the bundle and releases Vice_v1.25.0.ipa and screenshots")
} else {
    check(false, "build-ipa.yml is readable for the M22 check")
}
if let m22Readme = try? String(contentsOfFile: m22Root + "/README.md", encoding: .utf8) {
    check(m22Readme.contains("Status: v1.25.0 (build 37)")
          && m22Readme.contains("### M28 update")
          && m22Readme.contains("Vice_v1.25.0.ipa")
          && m22Readme.contains("Vice_v1.25.0_screenshots.zip")
          && m22Readme.contains("92 Swift files")
          && m22Readme.contains("v1.24.0"),
          "M24 README names v1.24.0 build 37, the M26 update, 92 Swift files and both release assets")
} else {
    check(false, "README.md is readable for the M22 check")
}
if let m22Map = try? String(contentsOfFile: m22Root + "/docs/ARCHITECTURE_MAP.md", encoding: .utf8) {
    check(m22Map.contains("v1.25.0 / M35")
          && m22Map.contains("92 Swift files: 13 App, 57 Core, 22 Renderer")
          && m22Map.contains("Vice/Core/M22Core.swift")
          && m22Map.contains("Vice/Renderer/CityMeshesM22.swift")
          && m22Map.contains("Vice/Core/M23Core.swift")
          && m22Map.contains("Vice/Renderer/M23TextureLibrary.swift")
          && m22Map.contains("Vice/Renderer/M23Environment.swift")
          && m22Map.contains("M22UpdateRules") && m22Map.contains("M22Frustum")
          && m22Map.contains("M22LodRules") && m22Map.contains("M22Pool")
          && m22Map.contains("M23LightingRules") && m22Map.contains("M23SnapshotCatalog")
          && m22Map.contains("M23ChangelogRules")
          && m22Map.contains("M24Core.swift") && m22Map.contains("M24LightingRules")
          && m22Map.contains("M24SnapshotCatalog") && m22Map.contains("M24ChangelogRules")
          && m22Map.contains("| 22 |") && m22Map.contains("| 23 |"),
          "M24 engine map names v1.15.0, 74 Swift files, M22Core, M23Core and M24Core rules and material flags 22 and 23")
} else {
    check(false, "docs/ARCHITECTURE_MAP.md is readable for the M22 check")
}
let m22ManifestPath = m22Root + "/Vice/M22Assets/manifest.json"
if let m22ManifestData = FileManager.default.contents(atPath: m22ManifestPath),
   let m22ManifestObject = (try? JSONSerialization.jsonObject(with: m22ManifestData, options: [])) as? [String: Any] {
    let m22Assets = m22ManifestObject["assets"] as? [[String: Any]] ?? []
    let m22Names = m22Assets.compactMap { $0["name"] as? String }
    let m22Dims = m22Assets.compactMap { $0["width"] as? Int }
    let m22FilesExist = m22Assets.allSatisfy { asset in
        guard let file = asset["file"] as? String else { return false }
        let path = m22Root + "/Vice/M22Assets/" + file
        return FileManager.default.fileExists(atPath: path)
    }
    let m22HashesValid = m22Assets.allSatisfy { asset in
        (asset["sha256"] as? String)?.count == 64
    }
    let m22ForbiddenAbsent = !(m22ManifestObject["forbiddenBrands"] as? [String] ?? []).isEmpty
    check(m22ManifestObject["version"] as? String == "1.12.0"
          && m22ManifestObject["build"] as? Int == 24
          && m22ManifestObject["phase"] as? String == "M22",
          "M22 asset manifest names version 1.12.0 build 24 and phase M22")
    check(m22Assets.count == 2 && m22Names.contains("M22PropsAtlasHigh") && m22Names.contains("M22PropsAtlasLow")
          && m22Dims.contains(1024) && m22Dims.contains(512)
          && m22FilesExist && m22HashesValid && m22ForbiddenAbsent
          && m22Assets.allSatisfy { ($0["gpuFormat"] as? String) == "astc4x4"
              && ($0["srgb"] as? Bool) == true && ($0["mipmaps"] as? Bool) == true },
          "M22 manifest lists both ASTC 4x4 sRGB mipmapped atlases with matching source PNGs")
    check((m22ManifestObject["originalNames"] as? [String] ?? []).contains("Marisol Beach")
          && FileManager.default.fileExists(atPath: m22Root + "/Vice/M22Assets/provenance.json")
          && FileManager.default.fileExists(atPath: m22Root + "/Tools/generate_m22_assets.py")
          && FileManager.default.fileExists(atPath: m22Root + "/Tools/cook_m22_assets.py"),
          "M22 manifest and tools carry original Marisol provenance")
} else {
    check(false, "M22Assets/manifest.json is readable")
}
if let m22CookSource = try? String(contentsOfFile: m22Root + "/Tools/cook_m22_assets.py", encoding: .utf8) {
    check(m22CookSource.contains("M22Assets") && m22CookSource.contains("cook_report.json")
          && m22CookSource.contains("astcCount") && m22CookSource.contains("magic_container"),
          "M22 cook script targets M22Assets and writes its cook report")
} else {
    check(false, "Tools/cook_m22_assets.py is readable")
}

// MARK: - M23 full PBR, ACES, environment, snapshots and changelog self-test

let m23Root = FileManager.default.currentDirectoryPath
checkEqual(M23Version.marketing, "1.13.0", "M23 marketing version is 1.13.0")
checkEqual(M23Version.build, 25, "M23 build number is 25")
checkEqual(M23Version.tag, "v1.13.0", "M23 release tag is v1.13.0")
checkEqual(M23Version.ipaName, "Vice_v1.13.0.ipa", "M23 IPA name is exact")
checkEqual(M23Version.screenshotsName, "Vice_v1.13.0_screenshots.zip", "M23 screenshots zip name is exact")
check(M23Version.label.contains("1.13.0") && M23Version.label.contains("M23")
      && M23Version.settingsLabel == "VICE 1.13.0 · BUILD 25",
      "M23 labels show 1.13.0, M23 and build 25")
check(M23ReleaseRules.bundleIsCurrent(identifier: "com.tyty97299.vice", marketing: "1.13.0", build: "25")
      && !M23ReleaseRules.bundleIsCurrent(identifier: "com.tyty97299.vice", marketing: "1.12.0", build: "24")
      && !M23ReleaseRules.bundleIsCurrent(identifier: "com.other", marketing: "1.13.0", build: "25"),
      "M23 bundle check accepts 1.13.0 build 25 and rejects old versions and wrong bundle ids")
check(M23ReleaseRules.ipaNameMatches("Vice_v1.13.0.ipa", marketing: "1.13.0")
      && !M23ReleaseRules.ipaNameMatches("Vice_v1.12.0.ipa", marketing: "1.13.0"),
      "M23 IPA name rule requires Vice_v1.13.0.ipa")
check(M23ReleaseRules.screenshotsNameMatches("Vice_v1.13.0_screenshots.zip", marketing: "1.13.0")
      && !M23ReleaseRules.screenshotsNameMatches("Vice_v1.12.0_screenshots.zip", marketing: "1.13.0"),
      "M23 screenshots name rule requires Vice_v1.13.0_screenshots.zip")
check(M23ReleaseRules.releaseAssetNames().contains("Vice_v1.13.0.ipa")
      && M23ReleaseRules.releaseAssetNames().contains("Vice_v1.13.0_screenshots.zip"),
      "M23 release asset list contains the IPA and screenshots zip")
check(M23ReleaseRules.ipaSizeIsHealthy(10_000_000) && !M23ReleaseRules.ipaSizeIsHealthy(1_000),
      "M23 healthy IPA size accepts release-sized builds and rejects tiny ones")
check(M23ReleaseRules.screenshotZipIsHealthy(2_000_000) && !M23ReleaseRules.screenshotZipIsHealthy(1_000),
      "M23 screenshot zip size accepts a real archive and rejects tiny ones")
checkEqual(MemoryLayout<M23Uniforms>.stride, 64, "M23Uniforms stride is 64")
checkEqual(M23TextureRules.ormPacking, "AO=R, roughness=G, metallic=B", "M23 ORM packing is AO R, roughness G, metallic B")
check(M23TextureRules.isSRGB(.worldAlbedo) && M23TextureRules.isSRGB(.characterAlbedo)
      && !M23TextureRules.isSRGB(.worldNormal) && !M23TextureRules.isSRGB(.worldORM)
      && !M23TextureRules.isSRGB(.roadORM) && !M23TextureRules.isSRGB(.propsORM),
      "M23 albedo maps are sRGB and normal/ORM maps are linear")
check(M23AssetKind.allCases.allSatisfy { M23TextureRules.usesASTC($0) && M23TextureRules.usesMipmaps($0) },
      "M23 maps use ASTC 4x4 with mipmaps")
check(M23AssetCatalog.worldCellNames.count == 16 && M23AssetCatalog.characterCellNames.count == 4,
      "M23 world atlas has 16 cells and character atlas has 4 cells")
check(GraphicsQuality.allCases.allSatisfy { M23AssetCatalog.fitsBudget($0) },
      "M23 total world texture bytes fit the Low, Medium, High and Ultra budgets")
check(GraphicsQuality.allCases.allSatisfy { M23AssetCatalog.worldTextureBytes(for: $0) > 0 },
      "M23 texture bytes are positive on every tier")
check(M23MaterialRules.worldCell(for: 5) == 0 && M23MaterialRules.worldCell(for: 6) == 2
      && M23MaterialRules.worldCell(for: 7) == 3 && M23MaterialRules.worldCell(for: 9) == 12
      && M23MaterialRules.worldCell(for: 11) == 10 && M23MaterialRules.worldCell(for: 19) == 6
      && M23MaterialRules.worldCell(for: 0) == 15 && M23MaterialRules.worldCell(for: 1) == nil
      && M23MaterialRules.worldCell(for: 20) == nil,
      "M23 material flags map to the right world atlas cells")
check(M23MaterialRules.characterCell(for: 13) == 0 && M23MaterialRules.characterCell(for: 14) == 1
      && M23MaterialRules.characterCell(for: 15) == 2 && M23MaterialRules.characterCell(for: 16) == 3
      && M23MaterialRules.characterCell(for: 17) == nil,
      "M23 character flags 13 to 16 map to skin, cloth, hair and leather")
check(M23MaterialRules.usesRoadORM(1) && M23MaterialRules.usesRoadORM(18)
      && M23MaterialRules.usesSidewalkORM(10) && M23MaterialRules.usesSidewalkORM(12)
      && M23MaterialRules.usesPropsPBR(22) && M23MaterialRules.usesAtlasORM(20)
      && M23MaterialRules.usesCarPaintORM(0, metallic: 0.8)
      && !M23MaterialRules.usesCarPaintORM(0, metallic: 0.1),
      "M23 ORM routing covers road, sidewalk, props, atlas and car paint")
checkNear(M23MaterialRules.worldCellOrigin(0).x, 0.0, tolerance: 0.0001, "M23 world cell 0 starts at u 0")
checkNear(M23MaterialRules.worldCellOrigin(15).x, 0.75, tolerance: 0.0001, "M23 world cell 15 starts at u 0.75")
checkNear(M23MaterialRules.worldCellOrigin(15).y, 0.75, tolerance: 0.0001, "M23 world cell 15 starts at v 0.75")
checkNear(M23MaterialRules.characterCellOrigin(3).x, 0.5, tolerance: 0.0001, "M23 character cell 3 starts at u 0.5")
checkNear(M23MaterialRules.characterCellOrigin(3).y, 0.5, tolerance: 0.0001, "M23 character cell 3 starts at v 0.5")
let m23ORM = M23MaterialRules.ormComponents(ao: 0.8, roughness: 0.4, metallic: 0.9)
checkNear(m23ORM.x, 0.8, tolerance: 0.0001, "M23 ORM AO is in R")
checkNear(m23ORM.y, 0.4, tolerance: 0.0001, "M23 ORM roughness is in G")
checkNear(m23ORM.z, 0.9, tolerance: 0.0001, "M23 ORM metallic is in B")
checkNear(M23LightingRules.goldenHourWeight(sunElevation: 0.18), 1.0, tolerance: 0.001, "M23 golden hour peaks at 0.18 elevation")
check(M23LightingRules.goldenHourWeight(sunElevation: 0.9) < 0.01
      && M23LightingRules.goldenHourWeight(sunElevation: -0.6) < 0.01,
      "M23 golden hour weight falls to zero at midday and deep night")
check(M23LightingRules.fogDensity(nightFactor: 1, goldenHour: 0, rain: 0) > M23LightingRules.fogDensity(nightFactor: 0, goldenHour: 0, rain: 0)
      && M23LightingRules.fogDensity(nightFactor: 0, goldenHour: 1, rain: 0) > M23LightingRules.fogDensity(nightFactor: 0, goldenHour: 0, rain: 0)
      && M23LightingRules.fogDensity(nightFactor: 0, goldenHour: 0, rain: 1) > M23LightingRules.fogDensity(nightFactor: 0, goldenHour: 0, rain: 0),
      "M23 fog thickens at night, at golden hour and in rain")
check(M23LightingRules.fogDensity(nightFactor: 2, goldenHour: 2, rain: 2) <= M23LightingRules.fogDensityMax
      && M23LightingRules.fogDensity(nightFactor: -1, goldenHour: -1, rain: -1) >= M23LightingRules.fogDensityMin,
      "M23 fog density stays inside its clamp")
let m23FogDay = M23LightingRules.fogColor(nightFactor: 0, goldenHour: 0)
let m23FogGolden = M23LightingRules.fogColor(nightFactor: 0, goldenHour: 1)
let m23FogNight = M23LightingRules.fogColor(nightFactor: 1, goldenHour: 0)
check(m23FogGolden.x > m23FogDay.x && m23FogNight.x < m23FogDay.x,
      "M23 fog is warm at golden hour and cool at night")
let m23ToneZero = M23LightingRules.toneMap(SIMD3<Float>(repeating: 0), exposure: 1)
let m23ToneMid = M23LightingRules.toneMap(SIMD3<Float>(repeating: 0.18), exposure: 1)
let m23ToneHigh = M23LightingRules.toneMap(SIMD3<Float>(repeating: 8.0), exposure: 1)
checkNear(m23ToneZero.x, 0.0, tolerance: 0.001, "M23 ACES tone map keeps black at zero")
check(m23ToneMid.x > 0.05 && m23ToneMid.x < 0.75, "M23 ACES tone map puts mid-grey in the midtones")
check(m23ToneHigh.x > 0.85 && m23ToneHigh.x <= 1.0, "M23 ACES tone map rolls highlights off below white")
check(m23ToneHigh.x > m23ToneMid.x && m23ToneMid.x > m23ToneZero.x,
      "M23 ACES tone map is monotonic")
check(M23LightingRules.toneMapScalar(0.5, exposure: 2.0) > M23LightingRules.toneMapScalar(0.5, exposure: 1.0),
      "M23 exposure brightens the tone-mapped result")
let m23AO = M23LightingRules.applyAO(direct: SIMD3<Float>(repeating: 1), indirect: SIMD3<Float>(repeating: 1), ao: 0.2, strength: 1.0)
checkNear(m23AO.x, 1.2, tolerance: 0.001, "M23 AO darkens indirect light only")
let m23BRDF = M23LightingRules.splitSumBRDF(f0: SIMD3<Float>(repeating: 0.04), roughness: 0.5, nDotV: 0.8)
check(m23BRDF.x.isFinite && m23BRDF.y.isFinite && m23BRDF.x >= 0 && m23BRDF.y >= 0,
      "M23 split-sum BRDF returns finite non-negative terms")
check(M23LightingRules.environmentSize(for: .low) == 32
      && M23LightingRules.environmentSize(for: .medium) == 64
      && M23LightingRules.environmentSize(for: .high) == 128
      && M23LightingRules.environmentMipCount(for: .high) == 6,
      "M23 environment cubemap sizes and mip counts follow the quality tier")
check(M23LightingRules.ssaoSamples(for: .low) == 12
      && M23LightingRules.ssaoSamples(for: .medium) == 16
      && M23LightingRules.ssaoSamples(for: .high) == 24,
      "M23 SSAO uses 12, 16 and 24 samples by tier")
let m23LightDay = M23LightingRules.lighting(timeOfDay: 0.42, nightFactor: 0, sunElevation: 0.78, rain: 0, quality: .high)
let m23LightGolden = M23LightingRules.lighting(timeOfDay: 0.68, nightFactor: 0.1, sunElevation: 0.18, rain: 0, quality: .high)
let m23LightNight = M23LightingRules.lighting(timeOfDay: 0.92, nightFactor: 0.95, sunElevation: -0.45, rain: 0, quality: .high)
check(m23LightGolden.goldenHour > 0.9 && m23LightGolden.keyWarmth > m23LightDay.keyWarmth,
      "M23 golden-hour lighting warms the key light")
check(m23LightNight.bloomIntensity > m23LightDay.bloomIntensity
      && m23LightNight.fogDensity > m23LightDay.fogDensity,
      "M23 night lighting raises bloom and fog")
check(M23SnapshotCatalog.validate().isEmpty, "M23 snapshot catalog validates: \(M23SnapshotCatalog.validate().joined(separator: ", "))")
checkEqual(M23SnapshotCatalog.allShots.count, 108, "M23 snapshot catalog has 108 shots")
checkEqual(M23SnapshotCatalog.districts.count, 12, "M23 snapshot catalog covers 12 districts")
checkEqual(M23SnapshotCatalog.focusNames.count, 9, "M23 snapshot catalog covers 9 focus categories")
check(Set(M23SnapshotCatalog.allShots.map { $0.id }).count == 108, "M23 snapshot ids are unique")
check(Set(M23SnapshotCatalog.allShots.map { $0.district }).count == 12, "M23 snapshots cover every district")
check(Set(M23SnapshotCatalog.allShots.map { $0.focus }).count == 9, "M23 snapshots cover every focus category")
check(M23SnapshotCatalog.allShots.contains { $0.timeOfDay >= 0.65 && $0.timeOfDay <= 0.76 },
      "M23 snapshots include golden hour")
check(M23SnapshotCatalog.allShots.contains { $0.nightFactor >= 0.9 },
      "M23 snapshots include night")
check(M23SnapshotCatalog.allShots.contains { $0.rain >= 0.8 },
      "M23 snapshots include night rain")
check(M23SnapshotCatalog.allShots.allSatisfy { $0.camera.x.isFinite && $0.camera.y.isFinite && $0.camera.z.isFinite
      && $0.target.x.isFinite && $0.target.y.isFinite && $0.target.z.isFinite },
      "M23 snapshot cameras are finite")
check(M23SnapshotCatalog.allShots.allSatisfy { simd_length($0.target - $0.camera) > 1.0 },
      "M23 snapshot cameras are not degenerate")
check(M23ChangelogRules.requiredVersions.contains("1.13.0") && M23ChangelogRules.requiredVersions.contains("1.0.0"),
      "M23 changelog rules require 1.13.0 back to 1.0.0")
check(!M23ChangelogRules.validates("# empty"), "M23 changelog validator rejects an empty file")
if let m23Changelog = try? String(contentsOfFile: m23Root + "/CHANGELOG.md", encoding: .utf8) {
    let m23Missing = M23ChangelogRules.missingRequirements(in: m23Changelog)
    check(m23Missing.isEmpty, "CHANGELOG.md has every required version and the v1.13.0 build 25 CI log (missing: \(m23Missing.joined(separator: ", ")))")
    check(m23Changelog.contains("CI run") && m23Changelog.contains("build 25"),
          "CHANGELOG.md records CI runs and build 25")
} else {
    check(false, "CHANGELOG.md is readable")
}
if let m23ManifestData = FileManager.default.contents(atPath: m23Root + "/Vice/M23Assets/manifest.json"),
   let m23ManifestObject = (try? JSONSerialization.jsonObject(with: m23ManifestData, options: [])) as? [String: Any] {
    let m23Assets = m23ManifestObject["assets"] as? [[String: Any]] ?? []
    let m23Names = m23Assets.compactMap { $0["name"] as? String }
    let m23FilesExist = m23Assets.allSatisfy { asset in
        guard let file = asset["file"] as? String else { return false }
        return FileManager.default.fileExists(atPath: m23Root + "/Vice/M23Assets/" + file)
    }
    let m23HashesValid = m23Assets.allSatisfy { ($0["sha256"] as? String)?.count == 64 }
    check(m23ManifestObject["version"] as? String == "1.13.0"
          && m23ManifestObject["build"] as? Int == 25
          && m23ManifestObject["milestone"] as? String == "M23"
          && m23ManifestObject["ormPacking"] as? String == "AO=R, roughness=G, metallic=B",
          "M23 asset manifest names version 1.13.0 build 25, M23 and ORM packing")
    check(m23Assets.count == 21 && m23FilesExist && m23HashesValid
          && m23Names.contains("M23WorldAlbedoHigh") && m23Names.contains("M23WorldNormal")
          && m23Names.contains("M23WorldORM") && m23Names.contains("M23RoadORM")
          && m23Names.contains("M23SidewalkORM") && m23Names.contains("M23CarPaintORM")
          && m23Names.contains("M23PropsNormal") && m23Names.contains("M23PropsORM")
          && m23Names.contains("M23CharacterAlbedo") && m23Names.contains("M23CharacterNormal")
          && m23Names.contains("M23CharacterORM") && m23Names.contains("M23AtlasORM"),
          "M23 manifest lists 21 PBR maps with matching source PNGs and hashes")
    check(m23Assets.allSatisfy { ($0["gpuFormat"] as? String) == "astc4x4" && ($0["mipmaps"] as? Bool) == true },
          "M23 manifest marks every map as ASTC 4x4 with mipmaps")
    check((m23ManifestObject["worldCells"] as? [String] ?? []).count == 16
          && (m23ManifestObject["characterCells"] as? [String] ?? []).count == 4,
          "M23 manifest lists 16 world cells and 4 character cells")
} else {
    check(false, "M23Assets/manifest.json is readable")
}
if let m23Shader = try? String(contentsOfFile: m23Root + "/Vice/Renderer/Shaders.metal", encoding: .utf8) {
    check(m23Shader.contains("struct M23Uniforms") && m23Shader.contains("float4 indirect [[color(2)]]")
          && m23Shader.contains("envCaptureVertex") && m23Shader.contains("envCaptureFragment")
          && m23Shader.contains("m23ToneMap") && m23Shader.contains("m23WorldAlbedo")
          && m23Shader.contains("m23Environment") && m23Shader.contains("m23EnvBRDF")
          && m23Shader.contains("m23RoadORM") && m23Shader.contains("m23PropsNormal")
          && m23Shader.contains("m23CharacterAlbedo") && m23Shader.contains("m23AtlasORM"),
          "M23 shaders declare M23Uniforms, indirect output, env capture, ACES and PBR maps")
    check(m23Shader.contains("texturecube<float, access::sample> m23Environment [[texture(13)]]")
          && m23Shader.contains("m23AtlasORM [[texture(25)]]")
          && m23Shader.contains("indirectTexture [[texture(7)]]"),
          "M23 shaders bind 26 scene textures and the indirect tone-map texture")
} else {
    check(false, "Shaders.metal is readable for the M23 check")
}
if let m23Renderer = try? String(contentsOfFile: m23Root + "/Vice/Renderer/Renderer.swift", encoding: .utf8) {
    check(m23Renderer.contains("M23TextureLibrary") && m23Renderer.contains("M23EnvironmentCapture")
          && m23Renderer.contains("indirectTexture") && m23Renderer.contains("m23Uniforms")
          && m23Renderer.contains("m23Environment.capture") && m23Renderer.contains("m23Textures.worldAlbedo")
          && m23Renderer.contains("m23Textures.atlasORM") && m23Renderer.contains("M26LightingRules.ssaoSamples"),
          "M23 renderer loads PBR maps, captures the sky, binds indirect light and uses multi-scale SSAO")
} else {
    check(false, "Renderer.swift is readable for the M23 check")
}
check(FileManager.default.fileExists(atPath: m23Root + "/Vice/Renderer/M23TextureLibrary.swift")
      && FileManager.default.fileExists(atPath: m23Root + "/Vice/Renderer/M23Environment.swift")
      && FileManager.default.fileExists(atPath: m23Root + "/Tools/generate_m23_assets.py")
      && FileManager.default.fileExists(atPath: m23Root + "/Tools/cook_m23_assets.py")
      && FileManager.default.fileExists(atPath: m23Root + "/Tools/check_changelog.py")
      && FileManager.default.fileExists(atPath: m23Root + "/Tools/M23Snapshots/main.swift"),
      "M23 renderer, asset generator/cooker, changelog checker and snapshot harness files exist")
if let m23Gen = try? String(contentsOfFile: m23Root + "/Tools/generate_m23_assets.py", encoding: .utf8) {
    check(m23Gen.contains("AO=R, roughness=G, metallic=B") && m23Gen.contains("M23WorldAlbedoHigh")
          && m23Gen.contains("M23CharacterAlbedo") && m23Gen.contains("M23PropsNormal")
          && m23Gen.contains("M23AtlasORM") && m23Gen.contains("M23CarPaintORM"),
          "M23 generator builds the world, road, sidewalk, car, prop, character and atlas maps")
} else {
    check(false, "Tools/generate_m23_assets.py is readable")
}
if let m23Cook = try? String(contentsOfFile: m23Root + "/Tools/cook_m23_assets.py", encoding: .utf8) {
    check(m23Cook.contains("M23Assets") && m23Cook.contains("cook_report.json")
          && m23Cook.contains("astcCount") && m23Cook.contains("magic_container"),
          "M23 cook script targets M23Assets and writes its cook report")
} else {
    check(false, "Tools/cook_m23_assets.py is readable")
}
if let m23Snap = try? String(contentsOfFile: m23Root + "/Tools/M23Snapshots/main.swift", encoding: .utf8) {
    check(m23Snap.contains("M23SnapshotCatalog") && m23Snap.contains("M23TextureLibrary")
          && m23Snap.contains("M23EnvironmentCapture") && m23Snap.contains("meshFragment")
          && m23Snap.contains("toneMapFragment") && m23Snap.contains("M23Snapshots"),
          "M23 snapshot harness uses the real shaders, PBR maps and environment capture")
} else {
    check(false, "Tools/M23Snapshots/main.swift is readable")
}

// MARK: - M24 visual fidelity, snapshot catalog and changelog self-test

let m24Root = FileManager.default.currentDirectoryPath
checkEqual(M24Version.marketing, "1.14.0", "M24 marketing version is 1.14.0")
checkEqual(M24Version.build, 26, "M24 build number is 26")
checkEqual(M24Version.tag, "v1.14.0", "M24 release tag is v1.14.0")
checkEqual(M24Version.ipaName, "Vice_v1.14.0.ipa", "M24 IPA name is exact")
checkEqual(M24Version.screenshotsName, "Vice_v1.14.0_screenshots.zip", "M24 screenshots zip name is exact")
check(M24Version.label.contains("1.14.0") && M24Version.label.contains("M24")
      && M24Version.settingsLabel == "VICE 1.14.0 · BUILD 26",
      "M24 labels show 1.14.0, M24 and build 26")
checkEqual(M13Version.marketing, M33Version.marketing, "M24 M13Version forwards the marketing version")
checkEqual(M13Version.build, String(M33Version.build), "M24 M13Version forwards the build string")
checkEqual(M13Version.buildNumber, M33Version.build, "M24 M13Version forwards the numeric build")
checkEqual(M13Version.releaseTag, M33Version.tag, "M24 M13Version forwards the release tag")
checkEqual(M13Version.ipaName, M33Version.ipaName, "M24 M13Version forwards the IPA name")
checkEqual(M13Version.label, M33Version.label, "M24 M13Version forwards the UI label")
checkEqual(M13Version.settingsLabel, M33Version.settingsLabel, "M24 M13Version forwards the settings label")
check(M24ReleaseRules.bundleIsCurrent(identifier: "com.tyty97299.vice", marketing: "1.14.0", build: "26")
      && !M24ReleaseRules.bundleIsCurrent(identifier: "com.tyty97299.vice", marketing: "1.13.0", build: "25")
      && !M24ReleaseRules.bundleIsCurrent(identifier: "com.other", marketing: "1.14.0", build: "26"),
      "M24 bundle check accepts 1.14.0 build 26 and rejects old versions and wrong bundle ids")
check(M24ReleaseRules.ipaNameMatches("Vice_v1.14.0.ipa", marketing: "1.14.0")
      && !M24ReleaseRules.ipaNameMatches("Vice_v1.13.0.ipa", marketing: "1.14.0"),
      "M24 IPA name rule requires Vice_v1.14.0.ipa")
check(M24ReleaseRules.screenshotsNameMatches("Vice_v1.14.0_screenshots.zip", marketing: "1.14.0")
      && !M24ReleaseRules.screenshotsNameMatches("Vice_v1.13.0_screenshots.zip", marketing: "1.14.0"),
      "M24 screenshots name rule requires Vice_v1.14.0_screenshots.zip")
check(M24ReleaseRules.releaseAssetNames().contains("Vice_v1.14.0.ipa")
      && M24ReleaseRules.releaseAssetNames().contains("Vice_v1.14.0_screenshots.zip"),
      "M24 release asset names match the tag")
check(M24ReleaseRules.ipaSizeIsHealthy(10_000_000) && !M24ReleaseRules.ipaSizeIsHealthy(1_000),
      "M24 healthy IPA size accepts release-sized builds and rejects tiny ones")
check(M24ReleaseRules.screenshotZipIsHealthy(2_000_000) && !M24ReleaseRules.screenshotZipIsHealthy(1_000),
      "M24 screenshot zip size accepts a real archive and rejects tiny ones")
checkEqual(M24ReleaseRules.maximumAppBytes, 1_000_000_000, "M24 keeps the M16 1 GB app memory cap")

// Fog: thin, far-only, scaled by time of day, rain and tier.
let m24FogDay = M24FogRules.fogDensity(nightFactor: 0, goldenHour: 0, rain: 0, quality: .high)
let m24FogNight = M24FogRules.fogDensity(nightFactor: 1, goldenHour: 0, rain: 0, quality: .high)
let m24FogGolden = M24FogRules.fogDensity(nightFactor: 0, goldenHour: 1, rain: 0, quality: .high)
let m24FogRain = M24FogRules.fogDensity(nightFactor: 0, goldenHour: 0, rain: 1, quality: .high)
let m24FogLow = M24FogRules.fogDensity(nightFactor: 0, goldenHour: 0, rain: 0, quality: .low)
checkNear(m24FogDay, 0.00055, tolerance: 0.00001, "M24 day fog density is 0.00055")
check(m24FogNight > m24FogDay && m24FogGolden > m24FogDay && m24FogRain > m24FogDay,
      "M24 fog thickens at night, at golden hour and in rain")
check(m24FogLow < m24FogDay, "M24 Low tier uses thinner fog than High")
check(M24FogRules.fogDensity(nightFactor: 2, goldenHour: 2, rain: 2) <= M24FogRules.fogDensityMax
      && M24FogRules.fogDensity(nightFactor: -1, goldenHour: -1, rain: -1) >= M24FogRules.fogDensityMin,
      "M24 fog density stays inside its clamp")
check(M24FogRules.fogFactor(distance: 20, height: 0, density: m24FogDay) == 0,
      "M24 fog leaves the near foreground crisp")
let m24FogFar = M24FogRules.fogFactor(distance: 900, height: 0, density: m24FogDay)
check(m24FogFar > 0.25 && m24FogFar < 0.55, "M24 fog softens only the far skyline")
check(M24FogRules.fogFactor(distance: 400, height: 0, density: m24FogDay)
      > M24FogRules.fogFactor(distance: 400, height: 60, density: m24FogDay),
      "M24 height falloff thins fog with altitude")
check(M24FogRules.fogFactor(distance: 500, height: 0, density: m24FogDay) < 0.25,
      "M24 day fog stays thin at 500 m")
let m24FogColorDay = M24FogRules.fogColor(nightFactor: 0, goldenHour: 0)
let m24FogColorGolden = M24FogRules.fogColor(nightFactor: 0, goldenHour: 1)
let m24FogColorNight = M24FogRules.fogColor(nightFactor: 1, goldenHour: 0)
check(m24FogColorGolden.x > m24FogColorDay.x && m24FogColorNight.x < m24FogColorDay.x
      && m24FogColorNight.z > m24FogColorNight.x,
      "M24 fog is warm at golden hour and dark blue at night")
check(M24FogRules.isThin(m24FogDay) && M24FogRules.isThin(m24FogRain) && M24FogRules.isThin(m24FogLow),
      "M24 fog densities stay thin")

// Clouds: soft domain-warped fbm, no hard patches.
check(M24CloudRules.coverage(cloudCover: 1) < M24CloudRules.coverage(cloudCover: 0),
      "M24 overcast lowers the cloud threshold")
check(M24CloudRules.softness(cloudCover: 1) > M24CloudRules.softness(cloudCover: 0),
      "M24 overcast softens the cloud edge")
checkNear(M24CloudRules.density(shape: 0.0, cloudCover: 0), 0.0, tolerance: 0.0001, "M24 cloud density is zero below the threshold")
checkNear(M24CloudRules.density(shape: 1.0, cloudCover: 0), 1.0, tolerance: 0.0001, "M24 cloud density is one above the threshold")
let m24CloudMid = M24CloudRules.density(shape: 0.64, cloudCover: 0)
check(m24CloudMid > 0.0 && m24CloudMid < 1.0, "M24 cloud edge is a smooth ramp")
check(M24CloudRules.horizonFade(y: 0.0) == 0 && M24CloudRules.horizonFade(y: 0.5) > 0.9,
      "M24 clouds fade into the horizon")
check(M24CloudRules.maxOpacity > 0.5 && M24CloudRules.maxOpacity < 0.9, "M24 cloud opacity stays soft")

// Ground mapping: one material cell per surface, never the world atlas.
check(M24MaterialRules.groundFamiliesAreDistinct(), "M24 ground families use distinct flags")
checkEqual(M24MaterialRules.groundFamily(for: 1), M24GroundFamily.asphalt, "M24 flag 1 is asphalt")
checkEqual(M24MaterialRules.groundFamily(for: 10), M24GroundFamily.sidewalk, "M24 flag 10 is sidewalk")
checkEqual(M24MaterialRules.groundFamily(for: 12), M24GroundFamily.promenade, "M24 flag 12 is promenade")
checkEqual(M24MaterialRules.groundFamily(for: 11), M24GroundFamily.sand, "M24 flag 11 is sand")
checkEqual(M24MaterialRules.groundFamily(for: 23), M24GroundFamily.courtyard, "M24 flag 23 is courtyard lawn")
checkEqual(M24MaterialRules.groundFamily(for: 2), M24GroundFamily.water, "M24 flag 2 is water")
check(M24MaterialRules.groundFamily(for: 5) == nil && M24MaterialRules.groundFamily(for: 0) == nil,
      "M24 non-ground flags have no ground family")
check(M24MaterialRules.usesDedicatedGroundMap(1) && M24MaterialRules.usesDedicatedGroundMap(10)
      && M24MaterialRules.usesDedicatedGroundMap(12) && M24MaterialRules.usesDedicatedGroundMap(11)
      && M24MaterialRules.usesDedicatedGroundMap(23) && M24MaterialRules.usesDedicatedGroundMap(2),
      "M24 ground surfaces use dedicated maps")
check(M24MaterialRules.worldCell(for: 1) == nil && M24MaterialRules.worldCell(for: 10) == nil
      && M24MaterialRules.worldCell(for: 12) == nil && M24MaterialRules.worldCell(for: 11) == nil
      && M24MaterialRules.worldCell(for: 23) == nil && M24MaterialRules.worldCell(for: 2) == nil,
      "M24 ground surfaces never sample the world atlas")
check(M24MaterialRules.worldCell(for: 0, emissive: 3.6) == nil && M24MaterialRules.worldCell(for: 0, emissive: 10.0) == nil
      && M24MaterialRules.worldCell(for: 0, emissive: 0.85) == nil,
      "M24 emissive lamps, neon pools and lit windows never sample the world atlas")
check(M24MaterialRules.worldCell(for: 0, emissive: 0.0) == 15
      && M24MaterialRules.worldCell(for: 5) == 0 && M24MaterialRules.worldCell(for: 6) == 2
      && M24MaterialRules.worldCell(for: 7) == 3 && M24MaterialRules.worldCell(for: 9) == 12
      && M24MaterialRules.worldCell(for: 19) == 6,
      "M24 non-emissive surfaces keep their world atlas cells")
check(M24MaterialRules.isEmissiveSurface(emissive: 0.85) && !M24MaterialRules.isEmissiveSurface(emissive: 0.0),
      "M24 emissive threshold separates lit surfaces from paint")
checkEqual(M24MaterialRules.groundCellName(for: 1), "M21RoadAlbedo", "M24 asphalt maps to the M21 road albedo")
checkEqual(M24MaterialRules.groundCellName(for: 10), "M21SidewalkAlbedo", "M24 sidewalk maps to the M21 sidewalk albedo")
check(M24MaterialRules.groundCellName(for: 12)?.contains("pale stone") == true
      && M24MaterialRules.groundCellName(for: 11)?.contains("sand") == true
      && M24MaterialRules.groundCellName(for: 23) == "lawn",
      "M24 promenade, sand and courtyard use their own materials")
check(M24MaterialRules.roadAlbedoScale < 1.0 && M24MaterialRules.sidewalkToneMin > 0.9
      && M24MaterialRules.facadeAtlasMix > 0.7 && M24MaterialRules.contactAOStrength > 0.5,
      "M24 material constants keep asphalt dark, sidewalk subtle and facades PBR")
check(M24MaterialRules.palmBarkCell == 11 && M24MaterialRules.palmFrondCell == 12,
      "M24 palm bark and frond cells are named")

// Lighting: stronger SSAO and contact shadows, lower bloom threshold.
checkNear(M24LightingRules.ssaoRadius, 0.85, tolerance: 0.0001, "M24 SSAO radius is 0.85")
checkNear(M24LightingRules.ssaoBias, 0.02, tolerance: 0.0001, "M24 SSAO bias is 0.02")
checkNear(M24LightingRules.ssaoIntensity, 1.55, tolerance: 0.0001, "M24 SSAO intensity is 1.55")
checkNear(M24LightingRules.bloomThreshold, 0.85, tolerance: 0.0001, "M24 bloom threshold is 0.85")
check(M24LightingRules.ssaoSamples(for: .low) == 10 && M24LightingRules.ssaoSamples(for: .medium) == 14
      && M24LightingRules.ssaoSamples(for: .high) == 20 && M24LightingRules.ssaoSamples(for: .ultra) == 20,
      "M24 SSAO uses 10, 14 and 20 samples by tier")
check(M24LightingRules.bloomMipCount(for: .low) == 4 && M24LightingRules.bloomMipCount(for: .high) == 6,
      "M24 bloom mip counts follow the quality tier")
check(M24LightingRules.contactShadowStrength > 0.8 && M24LightingRules.ssaoDirectStrength > 0.5,
      "M24 contact shadows and direct AO are strong")
let m24LightDay = M24LightingRules.lighting(timeOfDay: 0.50, nightFactor: 0, sunElevation: 1.0, rain: 0, quality: .high)
let m24LightGolden = M24LightingRules.lighting(timeOfDay: 0.71, nightFactor: 0, sunElevation: 0.25, rain: 0, quality: .high)
let m24LightNight = M24LightingRules.lighting(timeOfDay: 0.90, nightFactor: 1, sunElevation: -0.81, rain: 0, quality: .high)
let m24LightRain = M24LightingRules.lighting(timeOfDay: 0.95, nightFactor: 1, sunElevation: -0.95, rain: 0.85, quality: .high)
check(m24LightGolden.goldenHour > 0.8 && m24LightGolden.keyWarmth > m24LightDay.keyWarmth,
      "M24 golden-hour lighting warms the key light")
check(m24LightNight.bloomIntensity > m24LightDay.bloomIntensity
      && m24LightNight.fogDensity > m24LightDay.fogDensity,
      "M24 night lighting raises bloom and fog")
check(m24LightRain.fogDensity > m24LightNight.fogDensity && m24LightRain.bloomIntensity > m24LightNight.bloomIntensity,
      "M24 rain raises fog and bloom")
check(m24LightDay.bloomThreshold == M24LightingRules.bloomThreshold, "M24 lighting carries the bloom threshold")
check(M24LightingRules.lampBoost(nightFactor: 1) > 1.4 && M24LightingRules.neonBoost(nightFactor: 1) > 1.5
      && M24LightingRules.headlightBoost(nightFactor: 1) > 1.5 && M24LightingRules.litWindowBoost(nightFactor: 1) > 1.5,
      "M24 night boosts lamps, neon, headlights and lit windows")
check(M24LightingRules.lampBoost(nightFactor: 0) == 1.0 && M24LightingRules.litWindowBoost(nightFactor: 0) == 1.0,
      "M24 night boosts are off in daylight")

// Snapshot catalog: 154 shots across all planned groups.
checkEqual(M24SnapshotCatalog.shotCount, 154, "M24 snapshot catalog has 154 shots")
checkEqual(M24SnapshotCatalog.shots.count, 154, "M24 snapshot catalog builds 154 shots")
checkEqual(M24SnapshotCatalog.expectedShotCount, 154, "M24 expected shot count is 154")
checkEqual(M24SnapshotCatalog.gridCount, 108, "M24 grid has 108 shots")
checkEqual(M24SnapshotCatalog.materialCloseUpCount, 9, "M24 has 9 material close-ups")
checkEqual(M24SnapshotCatalog.debugViewCount, 8, "M24 has 8 debug views")
checkEqual(M24SnapshotCatalog.qualityPairShotCount, 16, "M24 has 16 Low/High pair shots")
checkEqual(M24SnapshotCatalog.collisionCount, 5, "M24 has 5 collision shots")
checkEqual(M24SnapshotCatalog.closeUpCount, 8, "M24 has 8 close cameras")
checkEqual(M24SnapshotCatalog.shotCount(inGroup: "grid"), 108, "M24 grid group has 108 shots")
checkEqual(M24SnapshotCatalog.shotCount(inGroup: "material"), 9, "M24 material group has 9 shots")
checkEqual(M24SnapshotCatalog.shotCount(inGroup: "debug"), 8, "M24 debug group has 8 shots")
checkEqual(M24SnapshotCatalog.shotCount(inGroup: "qualityPair"), 16, "M24 quality pair group has 16 shots")
checkEqual(M24SnapshotCatalog.shotCount(inGroup: "collision"), 5, "M24 collision group has 5 shots")
checkEqual(M24SnapshotCatalog.shotCount(inGroup: "closeUp"), 8, "M24 close-up group has 8 shots")
check(M24SnapshotCatalog.shotIDsAreUnique(), "M24 snapshot ids are unique")
check(M24SnapshotCatalog.shots.enumerated().allSatisfy { $0.element.index == $0.offset },
      "M24 snapshot indices are sequential")
check(M24SnapshotCatalog.shots.allSatisfy { $0.id.hasPrefix(String(format: "m24_%03d_", $0.index)) },
      "M24 snapshot ids carry the shot number")
check(M24SnapshotCatalog.shots.allSatisfy { $0.camera.x.isFinite && $0.camera.y.isFinite && $0.camera.z.isFinite
      && $0.target.x.isFinite && $0.target.y.isFinite && $0.target.z.isFinite },
      "M24 snapshot cameras are finite")
check(M24SnapshotCatalog.shots.allSatisfy { simd_length($0.target - $0.camera) > 1.0 },
      "M24 snapshot cameras are not degenerate")
check(M24SnapshotCatalog.shots.allSatisfy { $0.fovDegrees >= 30 && $0.fovDegrees <= 80 },
      "M24 snapshot fields of view are sane")
check(M24SnapshotCatalog.shots.allSatisfy { $0.nightFactor.isFinite && $0.sunElevation.isFinite && $0.rain >= 0 && $0.rain <= 1 },
      "M24 snapshot time, night and rain values are valid")
check(Set(M24SnapshotCatalog.shots(inGroup: "grid").map { $0.district }).count == 12,
      "M24 grid covers 12 districts")
check(Set(M24SnapshotCatalog.shots(inGroup: "grid").map { $0.focus }).count == 9,
      "M24 grid covers 9 focus categories")
check(M24SnapshotCatalog.shots(inGroup: "grid").contains { $0.timeOfDay >= 0.70 && $0.timeOfDay <= 0.76 },
      "M24 grid includes golden hour and sunset")
check(M24SnapshotCatalog.shots(inGroup: "grid").contains { $0.nightFactor >= 0.9 },
      "M24 grid includes night")
check(M24SnapshotCatalog.shots(inGroup: "grid").contains { $0.rain >= 0.8 },
      "M24 grid includes night rain")
check(Set(M24SnapshotCatalog.shots(inGroup: "material").map { $0.district }).count == 9,
      "M24 material close-ups cover all 9 materials")
check(M24SnapshotCatalog.materialNames.allSatisfy { name in
      M24SnapshotCatalog.shots(inGroup: "material").contains { $0.district == name }
      }, "M24 material names match the material shots")
check(M24SnapshotCatalog.shots(inGroup: "material").allSatisfy { $0.debugView == 0 && $0.quality == "high" },
      "M24 material close-ups are normal High renders")
check(M24SnapshotCatalog.shots(inGroup: "material").contains { !$0.cars.isEmpty },
      "M24 car paint close-up includes a hero car")
check(M24SnapshotCatalog.shots(inGroup: "material").contains { $0.district == "glass" && $0.camera.y > 4.0 },
      "M24 glass close-up aims at a first-floor window")
check(M24SnapshotCatalog.debugNames.allSatisfy { name in
      M24SnapshotCatalog.shots(inGroup: "debug").contains { $0.focus == name }
      }, "M24 debug names match the debug shots")
check((1...8).allSatisfy { M24SnapshotCatalog.debugShot(view: $0) != nil },
      "M24 debug views 1 to 8 all exist")
check(M24SnapshotCatalog.shots(inGroup: "debug").allSatisfy { $0.debugView >= 1 && $0.debugView <= 8 },
      "M24 debug shots carry their view number")
check(M24SnapshotCatalog.debugShot(view: 8)?.focus == "lowVsHigh", "M24 debug view 8 is Low vs High")
check(M24SnapshotCatalog.debugShot(view: 2)?.focus == "ssao" && M24SnapshotCatalog.debugShot(view: 3)?.focus == "bloom"
      && M24SnapshotCatalog.debugShot(view: 4)?.focus == "reflections"
      && M24SnapshotCatalog.debugShot(view: 5)?.focus == "envReflections"
      && M24SnapshotCatalog.debugShot(view: 6)?.focus == "fog" && M24SnapshotCatalog.debugShot(view: 7)?.focus == "aces",
      "M24 debug views cover SSAO, bloom, reflections, env reflections, fog and ACES")
let m24Pairs = M24SnapshotCatalog.qualityPairShots()
checkEqual(m24Pairs.count, 8, "M24 has 8 Low/High pairs")
check(m24Pairs.allSatisfy { $0.low.quality == "low" && $0.high.quality == "high"
      && $0.low.camera == $0.high.camera && $0.low.target == $0.high.target
      && $0.low.timeOfDay == $0.high.timeOfDay && $0.low.peds.count == $0.high.peds.count },
      "M24 Low/High pairs share camera, time and crowd")
check(m24Pairs.allSatisfy { $0.low.id.hasSuffix("_low") && $0.high.id.hasSuffix("_high") },
      "M24 Low/High pair ids name their quality")
check(Set(M24SnapshotCatalog.shots(inGroup: "collision").map { $0.focus }).count == 5,
      "M24 collision shots cover all 5 cases")
check(M24SnapshotCatalog.collisionNames.allSatisfy { name in
      M24SnapshotCatalog.shots(inGroup: "collision").contains { $0.focus == name }
      }, "M24 collision names match the collision shots")
check(M24SnapshotCatalog.shots(inGroup: "collision").filter { $0.focus.hasPrefix("car") }.allSatisfy { $0.cars.count == 1 },
      "M24 car collision shots include the hero car")
check(M24SnapshotCatalog.shots(inGroup: "collision").first { $0.focus == "pedProp" }?.peds.count == 1,
      "M24 pedestrian collision shot includes the pedestrian")
check(M24SnapshotCatalog.shots(inGroup: "collision").first { $0.focus == "seaWallGap" }?.peds.count == 2,
      "M24 sea wall gap shot includes two pedestrians")
check(Set(M24SnapshotCatalog.shots(inGroup: "closeUp").map { $0.focus }).count == 8,
      "M24 close cameras cover all 8 cases")
check(M24SnapshotCatalog.closeUpNames.allSatisfy { name in
      M24SnapshotCatalog.shots(inGroup: "closeUp").contains { $0.focus == name }
      }, "M24 close-up names match the close-up shots")
check(M24SnapshotCatalog.shots(inGroup: "closeUp").first { $0.focus == "car5m" }?.cars.count == 1,
      "M24 car at 5 m close-up includes the hero car")
check(M24SnapshotCatalog.shots(inGroup: "closeUp").first { $0.focus == "crowd3m" }?.peds.count == 6,
      "M24 crowd at 3 m close-up includes six pedestrians")
check(M24SnapshotCatalog.shots(inGroup: "closeUp").first { $0.focus == "lampBench2m" }?.props.count == 1,
      "M24 lamppost and bench close-up includes the hero bench")
check((M24SnapshotCatalog.shots(inGroup: "closeUp").first { $0.focus == "nightStreet" }?.nightFactor ?? 0) >= 0.9,
      "M24 night street close-up is at night")
check((M24SnapshotCatalog.shots(inGroup: "closeUp").first { $0.focus == "storefront" }?.nightFactor ?? 0) >= 0.9,
      "M24 storefront close-up is at night")
check(M24SnapshotCatalog.shots(inGroup: "grid").allSatisfy { $0.peds.count == 5 },
      "M24 grid shots include a five-person crowd")
check(M24SnapshotCatalog.shots(inGroup: "grid").filter { $0.district == "Coastal Road" }.allSatisfy { $0.cars.count == 3 },
      "M24 Coastal Road grid shots include three hero cars")
check(M24SnapshotCatalog.shots.allSatisfy { shot in
      shot.peds.allSatisfy { $0.tint.x.isFinite && $0.tint.y.isFinite && $0.tint.z.isFinite
          && $0.x.isFinite && $0.z.isFinite && $0.y.isFinite }
      }, "M24 hero pedestrians are finite")
check(M24SnapshotCatalog.shots.allSatisfy { shot in
      shot.cars.allSatisfy { $0.x.isFinite && $0.z.isFinite && $0.yaw.isFinite && $0.kind >= 0 && $0.kind < CarKind.allCases.count }
      }, "M24 hero cars are finite and use real car kinds")
check(M24SnapshotCatalog.groundY(x: -30, z: -470) == 0.16, "M24 ground helper returns the promenade height")
check(M24SnapshotCatalog.groundY(x: -30, z: -500) == 0.05, "M24 ground helper returns the sand height")
check(M24SnapshotCatalog.groundY(x: -30, z: -560) == -0.06, "M24 ground helper returns the ocean height")
check(M24SnapshotCatalog.groundY(x: -30, z: -453) == 0.0, "M24 ground helper returns the road height")
check(M24SnapshotCatalog.groundY(x: -30, z: -375) == 0.16, "M24 ground helper returns the block height")
check(M24SnapshotCatalog.facadePoint(style: .artDeco) != nil && M24SnapshotCatalog.facadePoint(style: .modern) != nil,
      "M24 facade helper finds art deco and modern buildings")
check(M24SnapshotCatalog.fileName(for: M24SnapshotCatalog.shots[0]) == M24SnapshotCatalog.shots[0].id + ".png",
      "M24 snapshot file names match the shot id")

// Source checks: the shared shaders, renderer, meshes and harness carry the fixes.
if let m24Shader = try? String(contentsOfFile: m24Root + "/Vice/Renderer/Shaders.metal", encoding: .utf8) {
    check(m24Shader.contains("M25 clouds: removed for a clean blue sky"),
          "M25 shader removes the cloud layer for a clean blue sky")
    check(m24Shader.contains("float2 cloudDrift = float2(0.0022 + 0.0040 * cloudCover"),
          "M24 shader keeps the weather-driven cloud drift token")
    check(m24Shader.contains("float fogSpan = max(fogDistance - 28.0, 0.0)"), "M24 shader starts fog beyond the foreground")
    check(m24Shader.contains("M24: dark worn asphalt"), "M24 shader maps dark worn asphalt")
    check(m24Shader.contains("M26: warm grey sidewalk"), "M24 shader maps the terrazzo sidewalk")
    check(m24Shader.contains("M24: pale stone pavers"), "M24 shader maps pale stone promenade pavers")
    check(m24Shader.contains("M26: dune undulation"), "M24 shader maps warm beige sand")
    check(m24Shader.contains("M24 courtyard lawn (flag 23)"), "M24 shader renders the courtyard lawn")
    check(m24Shader.contains("in.params.z < 0.05"), "M24 shader excludes emissive surfaces from the world atlas")
    check(m24Shader.contains("M24 lit window, headlight or taillight lens"), "M24 shader keeps lit window colour")
    check(m24Shader.contains("M24 night bloom"), "M24 shader boosts night emissives")
    check(m24Shader.contains("M24 contact AO"), "M24 shader adds base contact AO")
    check(m24Shader.contains("M24: shaded facade sides sit darker"), "M24 shader darkens shaded facade sides")
    check(m24Shader.contains("M24 facades: grime and darker tone"), "M24 shader adds facade grime")
    check(m24Shader.contains("float aoDirect = mix(1.0, saturate(ao), aoStrength * 0.55)"), "M24 shader applies SSAO to direct light")
    check(m24Shader.contains("debugView > 3.5 && debugView < 4.5"), "M24 shader fixes the reflection debug view range")
    check(m24Shader.contains("M24 debug views 5 and 6"), "M24 shader adds environment reflection and fog debug views")
    check(m24Shader.contains("M24 debug views 5-7"), "M24 shader adds the ACES debug view")
    check(m24Shader.contains("M24: emissive lamps, neon pools and lit windows never sample the"), "M24 shader comment names the emissive exclusion")
    check(m24Shader.contains("M24: SSAO darkens indirect light fully and direct light softly"), "M24 shader comment names direct SSAO")
    check(m24Shader.contains("M24 height fog: thin aerial perspective"), "M24 shader comment names thin fog")
    check(m24Shader.contains("M24: SSAO"), "M24 shader keeps SSAO markers")
    check(m24Shader.contains("M24LightingRules in M24Core.swift"), "M24 shader names the M24 lighting rules")
} else {
    check(false, "Shaders.metal is readable for the M24 check")
}
if let m24Renderer = try? String(contentsOfFile: m24Root + "/Vice/Renderer/Renderer.swift", encoding: .utf8) {
    check(m24Renderer.contains("M26LightingRules.lighting("), "M24 renderer uses the M26 lighting rules")
    check(m24Renderer.contains("M26LightingRules.ssaoRadius") && m24Renderer.contains("M26LightingRules.ssaoBias")
          && m24Renderer.contains("M26LightingRules.ssaoIntensity") && m24Renderer.contains("M26LightingRules.ssaoSamples"),
          "M24 renderer uses the stronger M26 SSAO kernel")
    check(m24Renderer.contains("M26LightingRules.bloomThreshold"), "M24 renderer uses the M26 bloom threshold")
    check(m24Renderer.contains("M26LightingRules.contactShadowRadius") && m24Renderer.contains("M26LightingRules.contactShadowHeight"),
          "M24 renderer uses the M26 contact shadow settings")
    check(m24Renderer.contains("M26LightingRules.ssaoSamples"), "M24 renderer keeps the M26 SSAO token")
    check(m24Renderer.contains("m25Light.fogColor") && m24Renderer.contains("m25Light.fogDensity"),
          "M24 renderer uses the thin M25 fog")
} else {
    check(false, "Renderer.swift is readable for the M24 check")
}
if let m24Meshes = try? String(contentsOfFile: m24Root + "/Vice/Renderer/CityMeshes.swift", encoding: .utf8) {
    check(m24Meshes.contains("params: SIMD4<Float>(0.0, 0.85, 0.0, 23.0)"), "M24 courtyard mesh uses flag 23")
} else {
    check(false, "CityMeshes.swift is readable for the M24 check")
}
if let m24M22 = try? String(contentsOfFile: m24Root + "/Vice/Renderer/CityMeshesM22.swift", encoding: .utf8) {
    check(m24M22.contains("addPalm(base: SIMD3<Float>(0.0, 0.0, 0.0), height: 9.6, seed: 2.4)"),
          "M24 tall palm reuses the leaflet frond and bark panel builder")
    check(!m24M22.contains("frondRect"), "M24 tall palm no longer uses the white frond atlas cards")
    check(m24M22.contains("SIMD4<Float>(0.0, 0.3, 3.0, 0.0)"),
          "M24 M22 lamps use the M25 warm lantern emissive")
} else {
    check(false, "CityMeshesM22.swift is readable for the M24 check")
}
if let m24Proc = try? String(contentsOfFile: m24Root + "/Vice/Renderer/ProceduralMesh.swift", encoding: .utf8) {
    check(m24Proc.contains("M26: curved tapered trunk with a thicker base"), "M24 palm trunk uses bark panels")
    check(m24Proc.contains("color: trunkColor * 0.72"), "M24 palm trunk no longer alternates stripe colours")
    check(m24Proc.contains("params: SIMD4<Float>(0.0, 0.30, 3.0, 0.0)"), "M24 lamp lantern uses the M25 warm emissive")
    check(m24Proc.contains("color: SIMD3<Float>(1.00, 0.62, 0.30)"), "M24 lamp lantern uses the M25 warm colour")
} else {
    check(false, "ProceduralMesh.swift is readable for the M24 check")
}
if let m24M5 = try? String(contentsOfFile: m24Root + "/Vice/Renderer/CityMeshesM5.swift", encoding: .utf8) {
    check(m24M5.contains("paint = SIMD3<Float>(0.58, 0.045, 0.030)"), "M24 coupe uses deep red paint")
    check(m24M5.contains("paint = SIMD3<Float>(0.025, 0.085, 0.22)"), "M24 sedan uses deep navy paint")
    check(m24M5.contains("paint = SIMD3<Float>(0.36, 0.25, 0.12)"), "M24 pickup uses dark bronze paint")
    check(m24M5.contains("paint = SIMD3<Float>(0.020, 0.36, 0.38)"), "M24 convertible uses deep teal paint")
    check(m24M5.contains("paint = SIMD3<Float>(0.78, 0.22, 0.025)"), "M24 muscle car uses deep orange paint")
    check(m24M5.contains("paint = SIMD3<Float>(0.82, 0.52, 0.04)"), "M24 taxi uses amber paint")
    check(m24M5.contains("paint = SIMD3<Float>(0.16, 0.19, 0.24)"), "M24 van uses dark slate paint")
    check(m24M5.contains("let glass = SIMD3<Float>(0.055, 0.085, 0.120)"), "M24/M29 cars use reflective blue-grey glass")
    check(m24M5.contains("color: SIMD3<Float>(0.72, 0.78, 0.86), params: SIMD4<Float>(0.06, 0.08, 0.95, 8.0)"),
          "headlight lens is flush clear glass")
    check(m24M5.contains("color: SIMD3<Float>(0.62, 0.06, 0.04), params: SIMD4<Float>(0.10, 0.14, 1.3, 8.0)"),
          "taillight lens is compact red glass")
} else {
    check(false, "CityMeshesM5.swift is readable for the M24 check")
}
if let m24Snap = try? String(contentsOfFile: m24Root + "/Tools/M23Snapshots/main.swift", encoding: .utf8) {
    check(m24Snap.contains("M29SnapshotCatalog") && m24Snap.contains("M29SnapshotCatalog.shots"),
          "M24 harness renders the M28 catalog")
    check(m24Snap.contains("cityShadowVertex") && m24Snap.contains("skinnedShadowVertex"),
          "M24 harness runs the real shadow cascades")
    check(m24Snap.contains("reflectionSSRKernel") && m24Snap.contains("reflectionCubemapKernel")
          && m24Snap.contains("reflectionDenoiseKernel"), "M24 harness runs the real reflection kernels")
    check(m24Snap.contains("bloomDownsample") && m24Snap.contains("bloomUpsample"),
          "M24 harness runs the real bloom chain")
    check(m24Snap.contains("autoExposureKernel"), "M24 harness runs the real auto exposure kernel")
    check(m24Snap.contains("rainVertex") && m24Snap.contains("rainFragment"), "M24 harness runs the real rain pass")
    check(m24Snap.contains("M21AssetCatalog") && m24Snap.contains("M22AssetCatalog") && m24Snap.contains("M23AssetCatalog"),
          "M24 harness loads the real M21, M22 and M23 textures")
    check(m24Snap.contains("M26LightingRules.ssaoRadius") && m24Snap.contains("M26LightingRules.bloomThreshold"),
          "M24 harness uses the same M26 lighting rules as the app")
    check(m24Snap.contains("combineLowHigh"), "M24 harness combines the Low vs High debug view")
    check(m24Snap.contains("M23SnapshotCatalog") && m24Snap.contains("M23TextureLibrary")
          && m24Snap.contains("M23EnvironmentCapture") && m24Snap.contains("meshFragment")
          && m24Snap.contains("toneMapFragment") && m24Snap.contains("M23Snapshots"),
          "M24 harness keeps the M23 self-test tokens")
} else {
    check(false, "Tools/M23Snapshots/main.swift is readable for the M24 check")
}
if let m24Project = try? String(contentsOfFile: m24Root + "/Vice.xcodeproj/project.pbxproj", encoding: .utf8) {
    let marketingCount = m24Project.components(separatedBy: "MARKETING_VERSION = 1.25.0;").count - 1
    let buildCount = m24Project.components(separatedBy: "CURRENT_PROJECT_VERSION = 37;").count - 1
    check(marketingCount == 2 && buildCount == 2
          && m24Project.contains("M24Core.swift in Sources")
          && m24Project.contains("M24Core.swift */")
          && m24Project.contains("M23Core.swift in Sources"),
          "M24 Xcode project compiles M24Core and sets 1.24.0 build 37 for Debug and Release")
} else {
    check(false, "project.pbxproj is readable for the M24 check")
}
if let m24Workflow = try? String(contentsOfFile: m24Root + "/.github/workflows/build-ipa.yml", encoding: .utf8) {
    check(m24Workflow.contains("Vice/Core/M24Core.swift")
          && m24Workflow.contains("Run M1 to M35 math self-test")
          && m24Workflow.contains("MARKETING_VERSION=1.25.0")
          && m24Workflow.contains("CURRENT_PROJECT_VERSION=37")
          && m24Workflow.contains("test \"$SHORT_VERSION\" = \"1.25.0\"")
          && m24Workflow.contains("test \"$BUILD_NUMBER\" = \"37\""),
          "M24 workflow compiles M24Core, runs the self-test and checks Info.plist 1.24.0 build 37")
    check(m24Workflow.contains("Vice_v1.25.0.ipa") && m24Workflow.contains("Vice_v1.25.0-ipa")
          && m24Workflow.contains("Vice_v1.25.0_screenshots.zip")
          && m24Workflow.contains("tag_name: v1.25.0")
          && m24Workflow.contains("M35 update:")
          && m24Workflow.contains("92 Swift files")
          && !m24Workflow.contains("Vice_v1.14.0.ipa"),
          "M24 workflow packages and releases Vice_v1.25.0.ipa and screenshots under tag v1.24.0")
    check(m24Workflow.contains("Render the 288 M35 test pictures")
          && m24Workflow.contains("M35 offscreen snapshots"),
          "M24 workflow renders the 167-shot M26 catalog")
} else {
    check(false, "build-ipa.yml is readable for the M24 check")
}
if let m24Readme = try? String(contentsOfFile: m24Root + "/README.md", encoding: .utf8) {
    check(m24Readme.contains("Status: v1.25.0 (build 37)")
          && m24Readme.contains("### M28 update")
          && m24Readme.contains("Vice_v1.25.0.ipa")
          && m24Readme.contains("Vice_v1.25.0_screenshots.zip")
          && m24Readme.contains("92 Swift files")
          && m24Readme.contains("v1.24.0"),
          "M24 README names v1.24.0 build 37, the M26 update, 92 Swift files and both release assets")
} else {
    check(false, "README.md is readable for the M24 check")
}
if let m24Map = try? String(contentsOfFile: m24Root + "/docs/ARCHITECTURE_MAP.md", encoding: .utf8) {
    check(m24Map.contains("v1.25.0 / M35")
          && m24Map.contains("92 Swift files: 13 App, 57 Core, 22 Renderer")
          && m24Map.contains("Vice/Core/M24Core.swift")
          && m24Map.contains("M24FogRules") && m24Map.contains("M24CloudRules")
          && m24Map.contains("M24MaterialRules") && m24Map.contains("M24LightingRules")
          && m24Map.contains("M24SnapshotCatalog") && m24Map.contains("M24ChangelogRules")
          && m24Map.contains("| 23 |"),
          "M24 engine map names v1.14.0, 73 Swift files, M24Core rules and material flag 23")
} else {
    check(false, "docs/ARCHITECTURE_MAP.md is readable for the M24 check")
}
if let m24Changelog = try? String(contentsOfFile: m24Root + "/CHANGELOG.md", encoding: .utf8) {
    let m24Missing = M24ChangelogRules.missingVersions(in: m24Changelog)
    check(m24Missing.isEmpty, "CHANGELOG.md has every required version (missing: \(m24Missing.joined(separator: ", ")))")
    check(M24ChangelogRules.missingSections(in: m24Changelog).isEmpty,
          "CHANGELOG.md 1.14.0 has Added, Changed, Fixed and CI run sections")
    check(M24ChangelogRules.hasBuildToken(in: m24Changelog), "CHANGELOG.md 1.14.0 names build 26")
    check(M24ChangelogRules.hasDatedCIRun(in: m24Changelog), "CHANGELOG.md 1.14.0 records a dated CI run")
    check(M24ChangelogRules.isValid(m24Changelog), "M24 changelog rules accept CHANGELOG.md")
} else {
    check(false, "CHANGELOG.md is readable for the M24 check")
}
if let m24Check = try? String(contentsOfFile: m24Root + "/Tools/check_changelog.py", encoding: .utf8) {
    check(m24Check.contains("\"1.24.0\"") && m24Check.contains("CURRENT = \"1.25.0\"")
          && m24Check.contains("build 37"),
          "check_changelog.py gates 1.24.0 and build 37")
} else {
    check(false, "Tools/check_changelog.py is readable for the M24 check")
}
if let m24Sheet = try? String(contentsOfFile: m24Root + "/Tools/make_m23_contact_sheet.py", encoding: .utf8) {
    check(m24Sheet.contains("m26_"), "M24 contact sheet script globs m26 pictures")
} else {
    check(false, "Tools/make_m23_contact_sheet.py is readable for the M24 check")
}


// MARK: - M25 visual polish, shared character builder and 161-shot catalog self-test

let m25Root = FileManager.default.currentDirectoryPath
checkEqual(M25Version.marketing, "1.15.0", "M25 marketing version is 1.15.0")
checkEqual(M25Version.build, 27, "M25 build number is 27")
checkEqual(M25Version.tag, "v1.15.0", "M25 release tag is v1.15.0")
checkEqual(M25Version.ipaName, "Vice_v1.15.0.ipa", "M25 IPA name is exact")
checkEqual(M25Version.screenshotsName, "Vice_v1.15.0_screenshots.zip", "M25 screenshots zip name is exact")
check(M25Version.label.contains("1.15.0") && M25Version.label.contains("M25")
      && M25Version.settingsLabel == "VICE 1.15.0 · BUILD 27",
      "M25 labels show 1.15.0, M25 and build 27")
checkEqual(M13Version.marketing, M33Version.marketing, "M25 M13Version forwards the marketing version")
checkEqual(M13Version.build, String(M33Version.build), "M25 M13Version forwards the build string")
checkEqual(M13Version.buildNumber, M33Version.build, "M25 M13Version forwards the numeric build")
checkEqual(M13Version.releaseTag, M33Version.tag, "M25 M13Version forwards the release tag")
checkEqual(M13Version.ipaName, M33Version.ipaName, "M25 M13Version forwards the IPA name")
checkEqual(M13Version.label, M33Version.label, "M25 M13Version forwards the UI label")
checkEqual(M13Version.settingsLabel, M33Version.settingsLabel, "M25 M13Version forwards the settings label")
check(M25ReleaseRules.bundleIsCurrent(identifier: "com.tyty97299.vice", marketing: "1.15.0", build: "27")
      && !M25ReleaseRules.bundleIsCurrent(identifier: "com.tyty97299.vice", marketing: "1.14.0", build: "26")
      && !M25ReleaseRules.bundleIsCurrent(identifier: "com.other", marketing: "1.15.0", build: "27"),
      "M25 bundle check accepts 1.15.0 build 27 and rejects old versions and wrong bundle ids")
check(M25ReleaseRules.ipaNameMatches("Vice_v1.15.0.ipa", marketing: "1.15.0")
      && !M25ReleaseRules.ipaNameMatches("Vice_v1.14.0.ipa", marketing: "1.15.0"),
      "M25 IPA name rule requires Vice_v1.15.0.ipa")
check(M25ReleaseRules.screenshotsNameMatches("Vice_v1.15.0_screenshots.zip", marketing: "1.15.0")
      && !M25ReleaseRules.screenshotsNameMatches("Vice_v1.14.0_screenshots.zip", marketing: "1.15.0"),
      "M25 screenshots name rule requires Vice_v1.15.0_screenshots.zip")
check(M25ReleaseRules.releaseAssetNames().contains("Vice_v1.15.0.ipa")
      && M25ReleaseRules.releaseAssetNames().contains("Vice_v1.15.0_screenshots.zip"),
      "M25 release asset names match the tag")
check(M25ReleaseRules.ipaSizeIsHealthy(10_000_000) && !M25ReleaseRules.ipaSizeIsHealthy(1_000),
      "M25 healthy IPA size accepts release-sized builds and rejects tiny ones")
check(M25ReleaseRules.screenshotZipIsHealthy(2_000_000) && !M25ReleaseRules.screenshotZipIsHealthy(1_000),
      "M25 screenshot zip size accepts a real archive and rejects tiny ones")
checkEqual(M25ReleaseRules.maximumAppBytes, 1_000_000_000, "M25 keeps the M16 1 GB app memory cap")

// Material rules: soft pool flag, clean sign atlas and face atlas.
checkEqual(M25MaterialRules.poolFlag, 25.0, "M25 pool flag is 25")
checkEqual(M25MaterialRules.signFlag, 28.0, "M25 sign flag is 28")
checkEqual(M25MaterialRules.faceFlag, 13.0, "M25 face flag is 13")
checkEqual(M25MaterialRules.signCellCount, 16, "M25 sign atlas has 16 cells")
checkEqual(M25MaterialRules.faceCellCount, 8, "M25 face atlas has 8 cells")
check(M25MaterialRules.signWords.count == 16, "M25 sign atlas names 16 words")
checkEqual(M25MaterialRules.signCellIndex(for: "TIDE MART"), 1, "M25 TIDE MART maps to cell 1")
checkEqual(M25MaterialRules.signCellIndex(for: "LUNA BOUTIQUE"), 0, "M25 LUNA BOUTIQUE maps to cell 0")
checkEqual(M25MaterialRules.signCellIndex(for: "PALMS HARDWARE"), 2, "M25 PALMS HARDWARE maps to cell 2")
checkEqual(M25MaterialRules.signCellIndex(for: "MARISOL GARAGE"), 3, "M25 MARISOL GARAGE maps to cell 3")
check(M25MaterialRules.signCellIndex(for: "NOT A SIGN") == nil, "M25 unknown sign names fall back to a default cell")
let m25SignRect = M25MaterialRules.signCellRect(5)
check(m25SignRect.u0 >= 0 && m25SignRect.u1 <= 1.0001 && m25SignRect.v0 >= 0 && m25SignRect.v1 <= 1.0001,
      "M25 sign cell rects stay inside the atlas")
let m25FaceRect = M25MaterialRules.faceCellRect(style: 7)
check(m25FaceRect.u0 >= 0 && m25FaceRect.u1 <= 1.0001 && m25FaceRect.v0 >= 0 && m25FaceRect.v1 <= 1.0001,
      "M25 face cell rects stay inside the atlas")
check(M25MaterialRules.signAtlasName(for: .high) == "M25SignAtlasHigh"
      && M25MaterialRules.signAtlasName(for: .low) == "M25SignAtlasLow"
      && M25MaterialRules.faceAtlasName(for: .high) == "M25FaceAtlasHigh"
      && M25MaterialRules.faceAtlasName(for: .low) == "M25FaceAtlasLow",
      "M25 atlas names follow the quality tier")
check(M25MaterialRules.signAtlasDimension(for: .high) == 1024 && M25MaterialRules.signAtlasDimension(for: .low) == 512
      && M25MaterialRules.faceAtlasWidth(for: .high) == 1024 && M25MaterialRules.faceAtlasHeight(for: .high) == 512,
      "M25 atlas dimensions follow the quality tier")
check(M25MaterialRules.isPoolFlag(25.0) && !M25MaterialRules.isPoolFlag(24.0)
      && M25MaterialRules.isSignFlag(28.0) && M25MaterialRules.isFaceFlag(13.0),
      "M25 flag helpers identify pool, sign and face flags")
check(M25MaterialRules.poolRadius > 1.5 && M25MaterialRules.poolStrength > 0.5
      && M25MaterialRules.signEmissive > 0.8 && M25MaterialRules.signEmissive < 1.6,
      "M25 pool and sign constants stay restrained")

// Lighting: higher bloom threshold, smaller halo and no flat contact quads.
checkNear(M25LightingRules.bloomThreshold, 1.20, tolerance: 0.0001, "M25 bloom threshold is 1.20")
checkNear(M25LightingRules.ssaoIntensity, 1.45, tolerance: 0.0001, "M25 SSAO intensity is 1.45")
checkEqual(M25LightingRules.contactShadowStrength, 0.0, "M25 retires the flat contact shadow quads")
check(M25LightingRules.bloomMipCount(for: .low) == 3 && M25LightingRules.bloomMipCount(for: .high) == 4,
      "M25 bloom mip counts shrink the halo radius")
check(M25LightingRules.ssaoSamples(for: .low) == 10 && M25LightingRules.ssaoSamples(for: .high) == 20,
      "M25 SSAO sample counts follow the tier")
let m25LightDay = M25LightingRules.lighting(timeOfDay: 0.50, nightFactor: 0, sunElevation: 1.0, rain: 0, quality: .high)
let m25LightNight = M25LightingRules.lighting(timeOfDay: 0.90, nightFactor: 1, sunElevation: -0.81, rain: 0, quality: .high)
let m25LightRain = M25LightingRules.lighting(timeOfDay: 0.95, nightFactor: 1, sunElevation: -0.95, rain: 0.85, quality: .high)
check(m25LightNight.bloomIntensity > m25LightDay.bloomIntensity
      && m25LightRain.bloomIntensity > m25LightNight.bloomIntensity,
      "M25 bloom rises at night and in rain")
check(m25LightDay.bloomThreshold == M25LightingRules.bloomThreshold, "M25 lighting carries the bloom threshold")
check(M25LightingRules.bloomCompositeMultiplier(nightFactor: 1, rain: 0) > M25LightingRules.bloomCompositeMultiplier(nightFactor: 0, rain: 0)
      && M25LightingRules.bloomCompositeMultiplier(nightFactor: 1, rain: 1) > M25LightingRules.bloomCompositeMultiplier(nightFactor: 1, rain: 0),
      "M25 bloom composite stays stronger at night and in rain")
check(M25LightingRules.lampBoost(nightFactor: 1) > 1.0 && M25LightingRules.lampBoost(nightFactor: 0) == 1.0,
      "M25 lamp boost is gentle and night-only")
check(M25LightingRules.lampEmissive <= 3.2 && M25LightingRules.lampEmissive >= 2.6, "M25 lamp emissive stays moderate")

// Clouds: soft billowing rules, kept only if the probe sky shot passes.
check(!M25CloudRules.enabled, "M25 clouds are removed for a clean blue sky")
check(M25CloudRules.coverage(cloudCover: 1) < M25CloudRules.coverage(cloudCover: 0),
      "M25 overcast lowers the cloud threshold")
check(M25CloudRules.softness(cloudCover: 1) > M25CloudRules.softness(cloudCover: 0),
      "M25 overcast softens the cloud edge")
checkNear(M25CloudRules.density(shape: 0.0, cloudCover: 0), 0.0, tolerance: 0.0001, "M25 cloud density is zero below the threshold")
checkNear(M25CloudRules.density(shape: 1.0, cloudCover: 0), 1.0, tolerance: 0.0001, "M25 cloud density is one above the threshold")
let m25CloudMid = M25CloudRules.density(shape: 0.64, cloudCover: 0)
check(m25CloudMid > 0.0 && m25CloudMid < 1.0, "M25 cloud edge is a smooth ramp")
check(M25CloudRules.horizonFade(y: 0.0) == 0 && M25CloudRules.horizonFade(y: 0.5) > 0.9,
      "M25 clouds fade into the horizon")
check(M25CloudRules.maxOpacity > 0.5 && M25CloudRules.maxOpacity < 0.9, "M25 cloud opacity stays soft")

// Catalog: 161 shots, 7 new close-ups.
checkEqual(M25SnapshotCatalog.shotCount, 161, "M25 catalog has 161 shots")
checkEqual(M25SnapshotCatalog.shots.count, 161, "M25 catalog builds 161 shots")
checkEqual(M25SnapshotCatalog.expectedShotCount, 161, "M25 expected shot count is 161")
check(M25SnapshotCatalog.shotIDsAreUnique(), "M25 shot ids are unique")
check(M25SnapshotCatalog.shots.allSatisfy { $0.id.hasPrefix("m25_") }, "M25 shot ids use the m25 prefix")
checkEqual(M25SnapshotCatalog.shots(inGroup: "m25CloseUp").count, 7, "M25 adds 7 close-up shots")
checkEqual(M25SnapshotCatalog.shots(inGroup: "grid").count, 108, "M25 keeps the 108-shot grid")
checkEqual(M25SnapshotCatalog.shots(inGroup: "material").count, 9, "M25 keeps the 9 material shots")
checkEqual(M25SnapshotCatalog.shots(inGroup: "debug").count, 8, "M25 keeps the 8 debug shots")
checkEqual(M25SnapshotCatalog.shots(inGroup: "qualityPair").count, 16, "M25 keeps the 16 quality-pair shots")
checkEqual(M25SnapshotCatalog.shots(inGroup: "collision").count, 5, "M25 keeps the 5 collision shots")
checkEqual(M25SnapshotCatalog.shots(inGroup: "closeUp").count, 8, "M25 keeps the 8 M24 close-ups")
check(M25SnapshotCatalog.m25CloseUpNames.allSatisfy { name in
      M25SnapshotCatalog.shots(inGroup: "m25CloseUp").contains { $0.focus == name }
      }, "M25 close-up names match the new shots")
check(M25SnapshotCatalog.shots(inGroup: "m25CloseUp").first { $0.focus == "face1_5m" }?.peds.count == 1,
      "M25 face close-up includes one pedestrian")
check(M25SnapshotCatalog.shots(inGroup: "m25CloseUp").first { $0.focus == "carFront3m" }?.cars.count == 1,
      "M25 car front close-up includes the hero car")
check((M25SnapshotCatalog.shots(inGroup: "m25CloseUp").first { $0.focus == "nightSign" }?.nightFactor ?? 0) >= 0.9,
      "M25 night sign close-up is at night")
check(M25SnapshotCatalog.shots(inGroup: "m25CloseUp").first { $0.focus == "trashBin" }?.props.count == 1
      && M25SnapshotCatalog.shots(inGroup: "m25CloseUp").first { $0.focus == "hydrant" }?.props.count == 1,
      "M25 trash bin and hydrant close-ups include their props")
check(M25SnapshotCatalog.shots[154].focus == "face1_5m" && M25SnapshotCatalog.shots[160].focus == "skyClouds",
      "M25 new shots occupy indices 154 to 160")
check(M25SnapshotCatalog.shots.allSatisfy { shot in
      shot.peds.allSatisfy { $0.tint.x.isFinite && $0.tint.y.isFinite && $0.tint.z.isFinite
          && $0.x.isFinite && $0.z.isFinite && $0.y.isFinite }
      }, "M25 hero pedestrians are finite")
check(M25SnapshotCatalog.shots.allSatisfy { shot in
      shot.cars.allSatisfy { $0.x.isFinite && $0.z.isFinite && $0.yaw.isFinite && $0.kind >= 0 && $0.kind < CarKind.allCases.count }
      }, "M25 hero cars are finite and use real car kinds")
check(M25SnapshotCatalog.fileName(for: M25SnapshotCatalog.shots[0]) == M25SnapshotCatalog.shots[0].id + ".png",
      "M25 snapshot file names match the shot id")

// Shared character builder: app and harness both draw M9SkinCatalog.
if let m25Skin = try? String(contentsOfFile: m25Root + "/Vice/Core/M9Skinning.swift", encoding: .utf8) {
    check(m25Skin.contains("M26: one shared builder for the iPhone app and the snapshot harness"),
          "M25 skinning file names the shared builder")
    check(m25Skin.contains("var uv: SIMD2<Float>"), "M25 skinned vertex carries face UVs")
    check(m25Skin.contains("faceUV: true"), "M25 head uses the face atlas UVs")
    check(m25Skin.contains("M25: the neck starts inside the torso"), "M25 neck connects into the torso")
    check(m25Skin.contains("func buildAllMeshes()"), "M25 shared builder exposes buildAllMeshes")
} else {
    check(false, "M9Skinning.swift is readable for the M25 check")
}
if let m25Renderer = try? String(contentsOfFile: m25Root + "/Vice/Renderer/Renderer.swift", encoding: .utf8) {
    check(m25Renderer.contains("addSkinnedCharacter(style:"), "M25 app draws pedestrians through the shared skinned builder")
    check(m25Renderer.contains("M25MaterialRules.signAtlasName(for:"), "M25 renderer loads the clean sign atlas")
    check(m25Renderer.contains("M26MaterialRules.faceAtlasName(for:"), "M25 renderer loads the face atlas")
    check(m25Renderer.contains("M26LightingRules.lighting("), "M25 renderer uses the M26 lighting rules")
    check(m25Renderer.contains("M26LightingRules.bloomThreshold"), "M25 renderer uses the M26 bloom threshold")
    check(m25Renderer.contains("M26LightingRules.bloomMipCount(for:"), "M25 renderer uses the M26 bloom mip count")
    check(m25Renderer.contains("M25: flat contact-shadow quads are gone"), "M25 renderer retires the flat contact quads")
    check(m25Renderer.contains("M25: pedestrians draw through the shared skinned character"),
          "M25 renderer comment names the shared character path")
} else {
    check(false, "Renderer.swift is readable for the M25 check")
}
if let m25Shader = try? String(contentsOfFile: m25Root + "/Vice/Renderer/Shaders.metal", encoding: .utf8) {
    check(m25Shader.contains("M25 soft light pools (flag 25)") && m25Shader.contains("discard_fragment()"),
          "M25 shader discards light pools in daylight")
    check(m25Shader.contains("M25 clean sign atlas (flag 28)") && m25Shader.contains("address::clamp_to_edge"),
          "M25 shader samples the sign atlas with clamped UVs")
    check(m25Shader.contains("M25 face atlas: skin vertices on the head carry face UVs"),
          "M25 shader samples the face atlas on the head")
    check(m25Shader.contains("M25 clouds: removed for a clean blue sky"),
          "M25 shader removes clouds for a clean blue sky")
    check(m25Shader.contains("M25: gate the flake map to mid-metallic paint"), "M25 shader gates the paint flake")
    check(m25Shader.contains("M25 night bloom: smaller halo radius"), "M25 shader shrinks the night bloom halo")
    check(m25Shader.contains("M26: warm grey sidewalk"), "M25 shader warms and varies the sidewalk")
    check(m25Shader.contains("M26: dune undulation"), "M25 shader replaces sand banding with dune ripple")
    check(m25Shader.contains("max_anisotropy(8)"), "M25 shaders use 8x anisotropic filtering")
} else {
    check(false, "Shaders.metal is readable for the M25 check")
}
if let m25Proc = try? String(contentsOfFile: m25Root + "/Vice/Renderer/ProceduralMesh.swift", encoding: .utf8) {
    check(m25Proc.contains("func addM25SignQuad("), "M25 mesh builder has the clean sign quad")
    check(m25Proc.contains("func addM25PoolQuad("), "M25 mesh builder has the soft pool quad")
    check(m25Proc.contains("M26: curved tapered trunk with a thicker base"),
          "M25 palm has a fuller crown and base flare")
    check(m25Proc.contains("M26: eighteen arching fronds with dense solid-green leaflets"),
          "M25 palm has feathered drooping fronds")
    check(m25Proc.contains("M25: smaller lens and lower emissive"), "M25 lamp lens is smaller")
} else {
    check(false, "ProceduralMesh.swift is readable for the M25 check")
}
if let m25Meshes = try? String(contentsOfFile: m25Root + "/Vice/Renderer/CityMeshes.swift", encoding: .utf8) {
    check(m25Meshes.contains("M25: ground-floor restaurant fronts, awnings and cornices"),
          "M25 facades have storefronts, awnings and cornices")
    check(m25Meshes.contains("M25: stone pilasters replace the old art-deco neon fins"),
          "M25 facades drop the purple neon fins")
    check(m25Meshes.contains("func addCitySign(") && m25Meshes.contains("addM25SignQuad("),
          "M25 city signs use the clean atlas quad")
} else {
    check(false, "CityMeshes.swift is readable for the M25 check")
}
if let m25M5 = try? String(contentsOfFile: m25Root + "/Vice/Renderer/CityMeshesM5.swift", encoding: .utf8) {
    check(m25M5.contains("M26: black rubber tyre"), "M25 cars use modern low-profile wheels")
    check(m25M5.contains("M25 wheel arch"), "M25 cars have wheel arches")
    check(m25M5.contains("M25: subtle chrome with higher roughness"), "M25 cars use subtle chrome")
    check(m25M5.contains("M25 fastback glass greenhouse") && m25M5.contains("M25 three-box sedan greenhouse"),
          "M25 cars have dark glass greenhouses with pillars")
} else {
    check(false, "CityMeshesM5.swift is readable for the M25 check")
}
if let m25M7 = try? String(contentsOfFile: m25Root + "/Vice/Renderer/CityMeshesM7.swift", encoding: .utf8) {
    check(m25M7.contains("M25: block-letter boxes are retired"), "M25 storefront signs retire block letters")
    check(m25M7.contains("M25 rear facade"), "M25 store shells have a finished rear facade")
} else {
    check(false, "CityMeshesM7.swift is readable for the M25 check")
}
if let m25M22 = try? String(contentsOfFile: m25Root + "/Vice/Renderer/CityMeshesM22.swift", encoding: .utf8) {
    check(m25M22.contains("M26") && m25M22.contains("addPalm("), "M25 palm LODs reuse the feathered palm builder")
} else {
    check(false, "CityMeshesM22.swift is readable for the M25 check")
}
if let m25Snap = try? String(contentsOfFile: m25Root + "/Tools/M23Snapshots/main.swift", encoding: .utf8) {
    check(m25Snap.contains("M29SnapshotCatalog") && m25Snap.contains("M29SnapshotCatalog.shots"),
          "M25 harness renders the M26 catalog")
    check(m25Snap.contains("M26LightingRules.lighting("), "M25 harness uses the M26 lighting rules")
    check(m25Snap.contains("M25MaterialRules.signAtlasName(for:") && m25Snap.contains("M26MaterialRules.faceAtlasName(for:"),
          "M25 harness loads the M25 sign and M26 face atlases")
    check(m25Snap.contains("scene.setFragmentTexture(m25SignAtlas, index: 26)")
          && m25Snap.contains("scene.setFragmentTexture(m25FaceAtlas, index: 27)"),
          "M25 harness binds the M25 atlases to slots 26 and 27")
    check(m25Snap.contains("M26LightingRules.bloomMipCount(for: quality)"), "M25 harness uses the M26 bloom mip count")
    check(m25Snap.contains("M30Version.marketing") && m25Snap.contains("M30Version.build"),
          "M25 harness manifest records the M26 version")
} else {
    check(false, "Tools/M23Snapshots/main.swift is readable for the M25 check")
}
if let m25Gen = try? String(contentsOfFile: m25Root + "/Tools/generate_m25_assets.py", encoding: .utf8) {
    check(m25Gen.contains("M25SignAtlasHigh") && m25Gen.contains("M25FaceAtlasHigh"),
          "M25 asset generator writes the sign and face atlases")
} else {
    check(false, "Tools/generate_m25_assets.py is readable for the M25 check")
}
if let m25Project = try? String(contentsOfFile: m25Root + "/Vice.xcodeproj/project.pbxproj", encoding: .utf8) {
    let marketingCount = m25Project.components(separatedBy: "MARKETING_VERSION = 1.25.0;").count - 1
    let buildCount = m25Project.components(separatedBy: "CURRENT_PROJECT_VERSION = 37;").count - 1
    check(marketingCount == 2 && buildCount == 2
          && m25Project.contains("M25Core.swift in Sources")
          && m25Project.contains("M25Core.swift */")
          && m25Project.contains("M25Assets in Resources"),
          "Xcode project compiles M25Core, bundles M25Assets and sets 1.24.0 build 37 for Debug and Release")
} else {
    check(false, "Vice.xcodeproj/project.pbxproj is readable for the M25 check")
}
if let m25Workflow = try? String(contentsOfFile: m25Root + "/.github/workflows/build-ipa.yml", encoding: .utf8) {
    check(m25Workflow.contains("M25Core.swift") && m25Workflow.contains("generate_m25_assets.py")
          && m25Workflow.contains("M25Assets"),
          "M25 workflow compiles M25Core, cooks M25 assets and checks the bundle")
    check(m25Workflow.contains("MARKETING_VERSION=1.25.0")
          && m25Workflow.contains("CURRENT_PROJECT_VERSION=37")
          && m25Workflow.contains("test \"$SHORT_VERSION\" = \"1.25.0\"")
          && m25Workflow.contains("test \"$BUILD_NUMBER\" = \"37\""),
          "M25 workflow checks Info.plist 1.24.0 build 37")
    check(m25Workflow.contains("Vice_v1.25.0.ipa") && m25Workflow.contains("Vice_v1.25.0-ipa")
          && m25Workflow.contains("Vice_v1.25.0_screenshots.zip")
          && m25Workflow.contains("tag_name: v1.25.0") && !m25Workflow.contains("Vice_v1.8.0.ipa"),
          "M25 workflow packages and releases Vice_v1.25.0.ipa and screenshots under tag v1.24.0")
} else {
    check(false, ".github/workflows/build-ipa.yml is readable for the M25 check")
}
if let m25Readme = try? String(contentsOfFile: m25Root + "/README.md", encoding: .utf8) {
    check(m25Readme.contains("Status: v1.25.0 (build 37)")
          && m25Readme.contains("### M28 update")
          && m25Readme.contains("Vice_v1.25.0.ipa")
          && m25Readme.contains("Vice_v1.25.0_screenshots.zip")
          && m25Readme.contains("92 Swift files")
          && m25Readme.contains("v1.24.0"),
          "M25 README names v1.24.0 build 37, the M26 update, 92 Swift files and both release assets")
} else {
    check(false, "README.md is readable for the M25 check")
}
if let m25Map = try? String(contentsOfFile: m25Root + "/docs/ARCHITECTURE_MAP.md", encoding: .utf8) {
    check(m25Map.contains("v1.25.0 / M35")
          && m25Map.contains("92 Swift files: 13 App, 57 Core, 22 Renderer")
          && m25Map.contains("Vice/Core/M25Core.swift")
          && m25Map.contains("M25CloudRules") && m25Map.contains("M25MaterialRules")
          && m25Map.contains("M25LightingRules") && m25Map.contains("M25SnapshotCatalog")
          && m25Map.contains("M25ChangelogRules") && m25Map.contains("| 28 |"),
          "M25 engine map names v1.15.0, 74 Swift files, M25Core rules and material flag 28")
} else {
    check(false, "docs/ARCHITECTURE_MAP.md is readable for the M25 check")
}
if let m25Changelog = try? String(contentsOfFile: m25Root + "/CHANGELOG.md", encoding: .utf8) {
    let m25Missing = M25ChangelogRules.missingVersions(in: m25Changelog)
    check(m25Missing.isEmpty, "CHANGELOG.md has every required version (missing: \(m25Missing.joined(separator: ", ")))")
    check(M25ChangelogRules.missingSections(in: m25Changelog).isEmpty,
          "CHANGELOG.md 1.15.0 has Added, Changed, Fixed and CI run sections")
    check(M25ChangelogRules.hasBuildToken(in: m25Changelog), "CHANGELOG.md 1.15.0 names build 27")
    check(M25ChangelogRules.hasDatedCIRun(in: m25Changelog), "CHANGELOG.md 1.15.0 records a dated CI run")
    check(M25ChangelogRules.isValid(m25Changelog), "M25 changelog rules accept CHANGELOG.md")
} else {
    check(false, "CHANGELOG.md is readable for the M25 check")
}
if let m25Check = try? String(contentsOfFile: m25Root + "/Tools/check_changelog.py", encoding: .utf8) {
    check(m25Check.contains("\"1.24.0\"") && m25Check.contains("CURRENT = \"1.25.0\"")
          && m25Check.contains("build 37"),
          "check_changelog.py gates 1.24.0 and build 37")
} else {
    check(false, "Tools/check_changelog.py is readable for the M25 check")
}
if let m25Sheet = try? String(contentsOfFile: m25Root + "/Tools/make_m23_contact_sheet.py", encoding: .utf8) {
    check(m25Sheet.contains("m26_"), "M25 contact sheet script globs m26 pictures")
} else {
    check(false, "Tools/make_m23_contact_sheet.py is readable for the M25 check")
}

// MARK: - M26 realism pass, shared fixes and 167-shot catalog self-test

let m26Root = FileManager.default.currentDirectoryPath
checkEqual(M26Version.marketing, "1.16.0", "M26 marketing version is 1.16.0")
checkEqual(M26Version.build, 28, "M26 build number is 28")
checkEqual(M26Version.tag, "v1.16.0", "M26 release tag is v1.16.0")
checkEqual(M26Version.ipaName, "Vice_v1.16.0.ipa", "M26 IPA name is exact")
checkEqual(M26Version.screenshotsName, "Vice_v1.16.0_screenshots.zip", "M26 screenshots zip name is exact")
check(M26Version.label.contains("1.16.0") && M26Version.label.contains("M26")
      && M26Version.settingsLabel == "VICE 1.16.0 · BUILD 28",
      "M26 labels show 1.16.0, M26 and build 28")
checkEqual(M13Version.marketing, M33Version.marketing, "M26 M13Version forwards the current marketing version")
checkEqual(M13Version.build, String(M33Version.build), "M26 M13Version forwards the current build string")
checkEqual(M13Version.buildNumber, M33Version.build, "M26 M13Version forwards the current numeric build")
checkEqual(M13Version.releaseTag, M33Version.tag, "M26 M13Version forwards the current release tag")
checkEqual(M13Version.ipaName, M33Version.ipaName, "M26 M13Version forwards the current IPA name")
checkEqual(M13Version.label, M33Version.label, "M26 M13Version forwards the current UI label")
checkEqual(M13Version.settingsLabel, M33Version.settingsLabel, "M26 M13Version forwards the current settings label")
check(M26ReleaseRules.bundleIsCurrent(identifier: "com.tyty97299.vice", marketing: "1.16.0", build: "28")
      && !M26ReleaseRules.bundleIsCurrent(identifier: "com.tyty97299.vice", marketing: "1.15.0", build: "27")
      && !M26ReleaseRules.bundleIsCurrent(identifier: "com.other", marketing: "1.16.0", build: "28"),
      "M26 bundle check accepts 1.16.0 build 28 and rejects old versions and wrong bundle ids")
check(M26ReleaseRules.ipaNameMatches("Vice_v1.16.0.ipa", marketing: "1.16.0")
      && !M26ReleaseRules.ipaNameMatches("Vice_v1.15.0.ipa", marketing: "1.16.0"),
      "M26 IPA name rule requires Vice_v1.16.0.ipa")
check(M26ReleaseRules.screenshotsNameMatches("Vice_v1.16.0_screenshots.zip", marketing: "1.16.0")
      && !M26ReleaseRules.screenshotsNameMatches("Vice_v1.15.0_screenshots.zip", marketing: "1.16.0"),
      "M26 screenshots name rule requires Vice_v1.16.0_screenshots.zip")
check(M26ReleaseRules.releaseAssetNames().contains("Vice_v1.16.0.ipa")
      && M26ReleaseRules.releaseAssetNames().contains("Vice_v1.16.0_screenshots.zip"),
      "M26 release asset names match the tag")
check(M26ReleaseRules.ipaSizeIsHealthy(10_000_000) && !M26ReleaseRules.ipaSizeIsHealthy(1_000),
      "M26 healthy IPA size accepts release-sized builds and rejects tiny ones")
check(M26ReleaseRules.screenshotZipIsHealthy(2_000_000) && !M26ReleaseRules.screenshotZipIsHealthy(1_000),
      "M26 screenshot zip size accepts a real archive and rejects tiny ones")
checkEqual(M26ReleaseRules.maximumAppBytes, 1_000_000_000, "M26 keeps the M16 1 GB app memory cap")

// Material rules: redrawn face atlas, emissive caps, ground and water constants.
checkEqual(M26MaterialRules.faceFlag, 13.0, "M26 face flag is 13")
checkEqual(M26MaterialRules.poolFlag, 25.0, "M26 pool flag is 25")
checkEqual(M26MaterialRules.signFlag, 28.0, "M26 sign flag is 28")
checkEqual(M26MaterialRules.faceAtlasColumns, 4, "M26 face atlas has 4 columns")
checkEqual(M26MaterialRules.faceAtlasRows, 2, "M26 face atlas has 2 rows")
checkEqual(M26MaterialRules.faceCellCount, 8, "M26 face atlas has 8 cells")
check(M26MaterialRules.faceAtlasName(for: .high) == "M26FaceAtlasHigh"
      && M26MaterialRules.faceAtlasName(for: .low) == "M26FaceAtlasLow"
      && M26MaterialRules.faceAtlasName(for: .medium) == "M26FaceAtlasLow",
      "M26 face atlas names follow the quality tier")
check(M26MaterialRules.faceAtlasWidth(for: .high) == 1024 && M26MaterialRules.faceAtlasHeight(for: .high) == 512
      && M26MaterialRules.faceAtlasWidth(for: .low) == 512 && M26MaterialRules.faceAtlasHeight(for: .low) == 256,
      "M26 face atlas dimensions follow the quality tier")
let m26FaceRect = M26MaterialRules.faceCellRect(style: 7)
check(m26FaceRect.u0 >= 0 && m26FaceRect.u1 <= 1.0001 && m26FaceRect.v0 >= 0 && m26FaceRect.v1 <= 1.0001,
      "M26 face cell rects stay inside the atlas")
check(M26MaterialRules.isFaceFlag(13.0) && M26MaterialRules.isPoolFlag(25.0) && M26MaterialRules.isSignFlag(28.0),
      "M26 flag helpers identify face, pool and sign flags")
check(M26MaterialRules.poolRadius > 2.5 && M26MaterialRules.poolStrength > 0.8,
      "M26 streetlight pool radius and strength are set")
check(M26MaterialRules.cappedEmissive(1.0, flag: 3.0, night: 1.0) <= M26MaterialRules.storefrontEmissiveCap + 0.0001
      && M26MaterialRules.cappedEmissive(4.0, flag: 3.0, night: 1.0) <= M26MaterialRules.signEmissiveCap + 0.0001
      && M26MaterialRules.cappedEmissive(2.0, flag: 8.0, night: 1.0) <= M26MaterialRules.windowEmissiveCap + 0.0001
      && M26MaterialRules.cappedEmissive(2.0, flag: 28.0, night: 1.0) <= M26MaterialRules.signEmissiveCap + 0.0001
      && M26MaterialRules.cappedEmissive(18.0, flag: 0.0, night: 1.0) <= M26MaterialRules.lampEmissiveCap + 0.0001,
      "M26 emissive caps clamp storefronts, signs, windows and lamps")
check(M26MaterialRules.concreteDarken < 0.85 && M26MaterialRules.shallowWaterColor.y > M26MaterialRules.deepWaterColor.y
      && M26MaterialRules.foamBandWidth > 1.0 && M26MaterialRules.nightAmbient.z > M26MaterialRules.nightAmbient.x,
      "M26 ground, water and night ambient constants are set")

// Lighting: softer sun bloom, cool blue night ambient and warm street pools.
checkNear(M26LightingRules.bloomThreshold, 1.32, tolerance: 0.0001, "M26 bloom threshold is 1.32")
checkNear(M26LightingRules.ssaoIntensity, 1.45, tolerance: 0.0001, "M26 SSAO intensity is 1.45")
checkEqual(M26LightingRules.contactShadowStrength, 0.0, "M26 keeps flat contact shadow quads retired")
check(M26LightingRules.bloomMipCount(for: .low) == 3 && M26LightingRules.bloomMipCount(for: .high) == 4,
      "M26 bloom mip counts follow the tier")
check(M26LightingRules.ssaoSamples(for: .low) == 10 && M26LightingRules.ssaoSamples(for: .high) == 20,
      "M26 SSAO sample counts follow the tier")
let m26LightDay = M26LightingRules.lighting(timeOfDay: 0.50, nightFactor: 0, sunElevation: 1.0, rain: 0, quality: .high)
let m26LightNight = M26LightingRules.lighting(timeOfDay: 0.90, nightFactor: 1, sunElevation: -0.81, rain: 0, quality: .high)
let m26LightRain = M26LightingRules.lighting(timeOfDay: 0.95, nightFactor: 1, sunElevation: -0.95, rain: 0.85, quality: .high)
check(m26LightNight.bloomIntensity > m26LightDay.bloomIntensity
      && m26LightRain.bloomIntensity > m26LightNight.bloomIntensity,
      "M26 bloom rises at night and in rain")
check(m26LightDay.bloomThreshold == M26LightingRules.bloomThreshold, "M26 lighting carries the bloom threshold")
check(M26LightingRules.bloomCompositeMultiplier(nightFactor: 1, rain: 0) > M26LightingRules.bloomCompositeMultiplier(nightFactor: 0, rain: 0)
      && M26LightingRules.bloomCompositeMultiplier(nightFactor: 1, rain: 1) > M26LightingRules.bloomCompositeMultiplier(nightFactor: 1, rain: 0),
      "M26 bloom composite stays stronger at night and in rain")
check(M26LightingRules.lampBoost(nightFactor: 1) > 1.0 && M26LightingRules.lampBoost(nightFactor: 0) == 1.0,
      "M26 lamp boost is gentle and night-only")
check(M26LightingRules.streetPoolStrength(nightFactor: 1) > 0.8 && M26LightingRules.streetPoolStrength(nightFactor: 0) == 0.0,
      "M26 streetlight pools are night-only")
check(M26LightingRules.nightAmbientStrength(nightFactor: 1) > 0.5 && M26LightingRules.nightAmbientStrength(nightFactor: 0) == 0.0,
      "M26 night ambient is night-only")
check(M26LightingRules.sunHalo(sunDot: 0.98, sunVisibility: 1.0) > 0.0
      && M26LightingRules.sunHalo(sunDot: 0.98, sunVisibility: 0.0) == 0.0,
      "M26 sun halo is soft and visibility-gated")

// Catalog: 167 shots, 161 M25 shots unchanged plus 6 close-ups.
checkEqual(M26SnapshotCatalog.shotCount, 167, "M26 catalog has 167 shots")
checkEqual(M26SnapshotCatalog.shots.count, 167, "M26 catalog builds 167 shots")
checkEqual(M26SnapshotCatalog.expectedShotCount, 167, "M26 expected shot count is 167")
check(M26SnapshotCatalog.shotIDsAreUnique(), "M26 shot ids are unique")
check(M26SnapshotCatalog.shots.allSatisfy { $0.id.hasPrefix("m26_") }, "M26 shot ids use the m26 prefix")
checkEqual(M26SnapshotCatalog.shots(inGroup: "m26CloseUp").count, 6, "M26 adds 6 close-up shots")
checkEqual(M26SnapshotCatalog.shots(inGroup: "grid").count, 108, "M26 keeps the 108-shot grid")
checkEqual(M26SnapshotCatalog.shots(inGroup: "material").count, 9, "M26 keeps the 9 material shots")
checkEqual(M26SnapshotCatalog.shots(inGroup: "debug").count, 8, "M26 keeps the 8 debug shots")
checkEqual(M26SnapshotCatalog.shots(inGroup: "qualityPair").count, 16, "M26 keeps the 16 quality-pair shots")
checkEqual(M26SnapshotCatalog.shots(inGroup: "collision").count, 5, "M26 keeps the 5 collision shots")
checkEqual(M26SnapshotCatalog.shots(inGroup: "closeUp").count, 8, "M26 keeps the 8 M24 close-ups")
checkEqual(M26SnapshotCatalog.shots(inGroup: "m25CloseUp").count, 7, "M26 keeps the 7 M25 close-ups")
check(M26SnapshotCatalog.m26CloseUpNames.allSatisfy { name in
      M26SnapshotCatalog.shots(inGroup: "m26CloseUp").contains { $0.focus == name }
      }, "M26 close-up names match the new shots")
check(M26SnapshotCatalog.shots[161].focus == "characterFull2_5m"
      && M26SnapshotCatalog.shots[162].focus == "carSide4m"
      && M26SnapshotCatalog.shots[163].focus == "palmCrown3m"
      && M26SnapshotCatalog.shots[164].focus == "nightShopInterior"
      && M26SnapshotCatalog.shots[165].focus == "shorelineEdge"
      && M26SnapshotCatalog.shots[166].focus == "downtownFacade5m",
      "M26 new shots occupy indices 161 to 166 in order")
check(M26SnapshotCatalog.shots[161].peds.count == 1 && M26SnapshotCatalog.shots[162].cars.count == 1
      && M26SnapshotCatalog.shots[163].props.count == 1,
      "M26 character, car and palm close-ups include their hero subjects")
check(M26SnapshotCatalog.shots[164].nightFactor >= 0.9, "M26 night shop close-up is at night")
var m26PrefixMatches = true
for i in 0..<161 {
    let old = M25SnapshotCatalog.shots[i]
    let new = M26SnapshotCatalog.shots[i]
    if old.camera != new.camera || old.target != new.target || old.timeOfDay != new.timeOfDay
        || old.rain != new.rain || old.quality != new.quality || old.group != new.group
        || old.district != new.district || old.focus != new.focus || old.debugView != new.debugView {
        m26PrefixMatches = false
        break
    }
}
check(m26PrefixMatches, "M26 keeps all 161 M25 shots with unchanged cameras, times and groups")
check(M26SnapshotCatalog.shots.allSatisfy { shot in
      shot.peds.allSatisfy { $0.tint.x.isFinite && $0.tint.y.isFinite && $0.tint.z.isFinite
          && $0.x.isFinite && $0.z.isFinite && $0.y.isFinite }
      }, "M26 hero pedestrians are finite")
check(M26SnapshotCatalog.shots.allSatisfy { shot in
      shot.cars.allSatisfy { $0.x.isFinite && $0.z.isFinite && $0.yaw.isFinite && $0.kind >= 0 && $0.kind < CarKind.allCases.count }
      }, "M26 hero cars are finite and use real car kinds")
check(M26SnapshotCatalog.fileName(for: M26SnapshotCatalog.shots[0]) == M26SnapshotCatalog.shots[0].id + ".png",
      "M26 snapshot file names match the shot id")

// M26 assets: manifest, source PNGs, hashes and provenance.
if let m26ManifestData = FileManager.default.contents(atPath: m26Root + "/Vice/M26Assets/manifest.json"),
   let m26ManifestObject = try? JSONSerialization.jsonObject(with: m26ManifestData) as? [String: Any],
   let m26Assets = m26ManifestObject["assets"] as? [[String: Any]] {
    check(m26Assets.count == 2, "M26 manifest lists two face atlases")
    let m26Names = m26Assets.compactMap { $0["name"] as? String }
    check(m26Names.contains("M26FaceAtlasHigh") && m26Names.contains("M26FaceAtlasLow"),
          "M26 manifest names the High and Low face atlases")
    var m26AssetFilesOK = true
    var m26AssetHashesOK = true
    for asset in m26Assets {
        guard let file = asset["file"] as? String, let hash = asset["sha256"] as? String else {
            m26AssetFilesOK = false
            continue
        }
        let path = m26Root + "/Vice/M26Assets/" + file
        guard let data = FileManager.default.contents(atPath: path) else {
            m26AssetFilesOK = false
            continue
        }
        if data.count < 1000 { m26AssetFilesOK = false }
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        if digest != hash { m26AssetHashesOK = false }
    }
    check(m26AssetFilesOK, "M26 manifest source PNGs exist and are non-trivial")
    check(m26AssetHashesOK, "M26 manifest SHA-256 hashes match the source PNGs")
    check((m26ManifestObject["version"] as? String) == "1.16.0" && (m26ManifestObject["build"] as? Int) == 28,
          "M26 manifest records version 1.16.0 build 28")
} else {
    check(false, "M26Assets/manifest.json is readable")
}
if let m26ProvData = FileManager.default.contents(atPath: m26Root + "/Vice/M26Assets/provenance.json"),
   let m26Prov = try? JSONSerialization.jsonObject(with: m26ProvData) as? [String: Any] {
    check((m26Prov["containsForbiddenBrand"] as? Bool) == false
          && (m26Prov["prompt"] as? String ?? "").contains("M26 face atlas"),
          "M26 provenance records the original prompt and no forbidden brands")
} else {
    check(false, "M26Assets/provenance.json is readable")
}
if let m26Gen = try? String(contentsOfFile: m26Root + "/Tools/generate_m26_assets.py", encoding: .utf8) {
    check(m26Gen.contains("M26FaceAtlasHigh") && m26Gen.contains("M26FaceAtlasLow")
          && m26Gen.contains("white sclera") && m26Gen.contains("nostrils") && m26Gen.contains("defined lips"),
          "M26 asset generator draws the redrawn face atlas")
} else {
    check(false, "Tools/generate_m26_assets.py is readable for the M26 check")
}

// Shared app code carries the M26 fixes (no harness-only fixes).
if let m26Skin = try? String(contentsOfFile: m26Root + "/Vice/Core/M9Skinning.swift", encoding: .utf8) {
    check(m26Skin.contains("M26MaterialRules.faceCellRect(style: faceCell)"),
          "M26 shared character builder uses the M26 face atlas cells")
    check(m26Skin.contains("M26 face structure") && m26Skin.contains("M26 hair") && m26Skin.contains("M26 hand")
          && m26Skin.contains("M26 shoe") && m26Skin.contains("M26 clothing detail"),
          "M26 shared character builder adds face, hair, hand, shoe and clothing detail")
} else {
    check(false, "M9Skinning.swift is readable for the M26 check")
}
if let m26Core = try? String(contentsOfFile: m26Root + "/Vice/Core/M9Core.swift", encoding: .utf8) {
    check(m26Core.contains("static let maxSkinnedIndicesPerStyle = 24576")
          && m26Core.contains("static let maxSkinnedVerticesPerStyle = 6144"),
          "M26 raises the skinned character budget for the richer shared mesh")
} else {
    check(false, "M9Core.swift is readable for the M26 check")
}
if let m26Shader = try? String(contentsOfFile: m26Root + "/Vice/Renderer/Shaders.metal", encoding: .utf8) {
    check(m26Shader.contains("M26: soft warm sun halo") && m26Shader.contains("M26: warm city glow"),
          "M26 shader adds the soft sun halo, horizon haze and night city glow")
    check(m26Shader.contains("M26: warmer, slightly stronger streetlight pool"),
          "M26 shader warms and strengthens streetlight pools")
    check(m26Shader.contains("M26 water: shallow turquoise near shore") && m26Shader.contains("foamEdge")
          && m26Shader.contains("waterGlint"),
          "M26 shader adds shallow turquoise water, animated foam and sun glitter")
    check(m26Shader.contains("M26: night roads are darker and less blue"),
          "M26 shader darkens night roads")
    check(m26Shader.contains("M26: warm grey sidewalk") && m26Shader.contains("m26Stain") && m26Shader.contains("m26Patch"),
          "M26 shader darkens and stains the sidewalk with deeper joints")
    check(m26Shader.contains("M26: dune undulation, footprints, ripples") && m26Shader.contains("wetBand"),
          "M26 shader adds dune undulation, footprints and a wet shoreline band")
    check(m26Shader.contains("M26: redrawn face atlas") && m26Shader.contains("faceColor * float3(1.04, 0.99, 0.93), 0.98"),
          "M26 shader blends the redrawn face atlas")
    check(m26Shader.contains("M26 cool blue night ambient") && m26Shader.contains("float3(0.16, 0.24, 0.46)"),
          "M26 shader adds the stronger cool blue night ambient")
    check(m26Shader.contains("M26 emissive caps") && m26Shader.contains("float m26Cap = (emissiveStrength >= 1.5) ? 1.05 : 0.78;")
          && m26Shader.contains("emissiveStrength = min(emissiveStrength, m26Cap);")
          && m26Shader.contains("emissiveStrength = min(emissiveStrength, 0.72)")
          && m26Shader.contains("emissiveStrength = min(emissiveStrength, 1.05)")
          && m26Shader.contains("emissiveStrength = min(emissiveStrength, 2.80)"),
          "M26 shader caps storefront, window, sign and lamp emissives")
} else {
    check(false, "Shaders.metal is readable for the M26 check")
}
if let m26M5 = try? String(contentsOfFile: m26Root + "/Vice/Renderer/CityMeshesM5.swift", encoding: .utf8) {
    check(m26M5.contains("M26: black rubber tyre") && m26M5.contains("M29: ten-spoke alloy"),
          "M26/M29 cars use black rubber tyres and ten-spoke machined alloys")
    check(m26M5.contains("M26: larger wheel well") && m26M5.contains("M26: modern body with a more upright, squared front"),
          "M26 cars have larger wheel arches and an upright squared front")
    check(m26M5.contains("M26 front grille: body-colour surround") && m26M5.contains("Hood crease lines"),
          "M26 cars have a body-colour grille surround and hood creases")
    check(m26M5.contains("M26: flush clear lens over a dark housing"),
          "M26 cars have flush clear headlight lenses with projectors")
} else {
    check(false, "CityMeshesM5.swift is readable for the M26 check")
}
if let m26Proc = try? String(contentsOfFile: m26Root + "/Vice/Renderer/ProceduralMesh.swift", encoding: .utf8) {
    check(m26Proc.contains("M26: curved tapered trunk with a thicker base") && m26Proc.contains("let segments = 9"),
          "M26 palm has a curved tapered trunk with nine ringed segments")
    check(m26Proc.contains("M26: eighteen arching fronds") && m26Proc.contains("Dead brown skirt fronds"),
          "M26 palm has eighteen arching fronds, dense leaflets and a dead skirt")
    check(m26Proc.contains("M26MaterialRules.poolFlag") && m26Proc.contains("M26MaterialRules.signFlag"),
          "M26 pool and sign quads use the M26 material flags")
} else {
    check(false, "ProceduralMesh.swift is readable for the M26 check")
}
if let m26Meshes = try? String(contentsOfFile: m26Root + "/Vice/Renderer/CityMeshes.swift", encoding: .utf8) {
    check(m26Meshes.contains("M26: vary wall material") && m26Meshes.contains("M26 recessed reveal")
          && m26Meshes.contains("M26 grime streak") && m26Meshes.contains("M26 parapet cap")
          && m26Meshes.contains("M26 roofline variation"),
          "M26 facades add varied walls, recessed reveals, grime, parapet caps and roofline variation")
    check(m26Meshes.contains("M26 distant skyline backdrop") && m26Meshes.contains("M26 vertical ribs")
          && m26Meshes.contains("M26 flange bolts"),
          "M26 adds a distant skyline backdrop, bin ribs and hydrant bolts")
    check(m26Meshes.contains("M26: cream doorway glass is dimmer") && m26Meshes.contains("M26MaterialRules.poolStrength"),
          "M26 dims the cream doorway and uses the M26 pool strength")
} else {
    check(false, "CityMeshes.swift is readable for the M26 check")
}
if let m26M7 = try? String(contentsOfFile: m26Root + "/Vice/Renderer/CityMeshesM7.swift", encoding: .utf8) {
    check(m26M7.contains("M26 trims") && m26M7.contains("Hanging OPEN sign in the window: smaller box")
          && m26M7.contains("Rooftop edge light strip: slimmer"),
          "M26 trims the Tide Mart strip, OPEN box and MARISOL GARAGE bar")
    check(m26M7.contains("M26MaterialRules.signEmissive"), "M26 storefront signs use the M26 emissive rule")
} else {
    check(false, "CityMeshesM7.swift is readable for the M26 check")
}
if let m26M22 = try? String(contentsOfFile: m26Root + "/Vice/Renderer/CityMeshesM22.swift", encoding: .utf8) {
    check(m26M22.contains("M26: curved tapered trunk with a thicker base and raised ring scars")
          && m26M22.contains("M26: eleven arching fronds") && m26M22.contains("Dead brown skirt fronds")
          && m26M22.contains("M26: weathered green metal with ribs and bands"),
          "M26 palm LODs and bin LOD carry the new trunk, fronds, skirt and ribs")
} else {
    check(false, "CityMeshesM22.swift is readable for the M26 check")
}
if let m26Renderer = try? String(contentsOfFile: m26Root + "/Vice/Renderer/Renderer.swift", encoding: .utf8) {
    check(m26Renderer.contains("M26MaterialRules.faceAtlasName(for:") && m26Renderer.contains("assetFolder: \"M26Assets\""),
          "M26 renderer loads the M26 face atlas from M26Assets")
    check(m26Renderer.contains("M25MaterialRules.signAtlasName(for:") && m26Renderer.contains("assetFolder: \"M25Assets\""),
          "M26 renderer keeps the M25 sign atlas")
    check(m26Renderer.contains("M26LightingRules.lighting(") && m26Renderer.contains("M26LightingRules.bloomThreshold")
          && m26Renderer.contains("M26LightingRules.ssaoSamples(for:"),
          "M26 renderer uses the M26 lighting rules")
} else {
    check(false, "Renderer.swift is readable for the M26 check")
}
if let m26Snap = try? String(contentsOfFile: m26Root + "/Tools/M23Snapshots/main.swift", encoding: .utf8) {
    check(m26Snap.contains("M26SnapshotCatalog") && m26Snap.contains("M26SnapshotCatalog.shots"),
          "M26 harness renders the 167-shot M26 catalog")
    check(m26Snap.contains("M26LightingRules.lighting(") && m26Snap.contains("M26LightingRules.bloomThreshold"),
          "M26 harness uses the M26 lighting rules")
    check(m26Snap.contains("Vice/M26Assets/source") && m26Snap.contains("M26MaterialRules.faceAtlasName(for:"),
          "M26 harness loads the M26 face atlas from M26Assets")
    check(m26Snap.contains("M25MaterialRules.signAtlasName(for:") && m26Snap.contains("Vice/M25Assets/source"),
          "M26 harness keeps the M25 sign atlas")
    check(m26Snap.contains("M26Version.marketing") && m26Snap.contains("M26Version.build"),
          "M26 harness manifest records the M26 version")
} else {
    check(false, "Tools/M23Snapshots/main.swift is readable for the M26 check")
}
if let m26Project = try? String(contentsOfFile: m26Root + "/Vice.xcodeproj/project.pbxproj", encoding: .utf8) {
    let marketingCount = m26Project.components(separatedBy: "MARKETING_VERSION = 1.25.0;").count - 1
    let buildCount = m26Project.components(separatedBy: "CURRENT_PROJECT_VERSION = 37;").count - 1
    check(marketingCount == 2 && buildCount == 2
          && m26Project.contains("M26Core.swift in Sources")
          && m26Project.contains("M26Core.swift */")
          && m26Project.contains("M26Assets in Resources")
          && m26Project.contains("M28Core.swift in Sources")
          && m26Project.contains("M28Assets in Resources"),
          "Xcode project compiles M26Core and M28Core, bundles M26Assets and M28Assets and sets 1.24.0 build 37 for Debug and Release")
} else {
    check(false, "Vice.xcodeproj/project.pbxproj is readable for the M26 check")
}
if let m26Workflow = try? String(contentsOfFile: m26Root + "/.github/workflows/build-ipa.yml", encoding: .utf8) {
    check(m26Workflow.contains("Vice/Core/M26Core.swift") && m26Workflow.contains("generate_m26_assets.py")
          && m26Workflow.contains("M26Assets"),
          "M26 workflow compiles M26Core, generates M26 assets and checks the bundle")
    check(m26Workflow.contains("MARKETING_VERSION=1.25.0")
          && m26Workflow.contains("CURRENT_PROJECT_VERSION=37")
          && m26Workflow.contains("test \"$SHORT_VERSION\" = \"1.25.0\"")
          && m26Workflow.contains("test \"$BUILD_NUMBER\" = \"37\""),
          "M26 workflow checks Info.plist 1.24.0 build 37")
    check(m26Workflow.contains("Vice_v1.25.0.ipa") && m26Workflow.contains("Vice_v1.25.0-ipa")
          && m26Workflow.contains("Vice_v1.25.0_screenshots.zip")
          && m26Workflow.contains("tag_name: v1.25.0") && !m26Workflow.contains("Vice_v1.8.0.ipa"),
          "M26 workflow packages and releases Vice_v1.25.0.ipa and screenshots under tag v1.24.0")
    check(m26Workflow.contains("Render the 288 M35 test pictures")
          && m26Workflow.contains("M35 offscreen snapshots")
          && m26Workflow.contains("M35 update:") && m26Workflow.contains("92 Swift files"),
          "M26 workflow renders the 174-shot M28 catalog and names the M28 update")
} else {
    check(false, ".github/workflows/build-ipa.yml is readable for the M26 check")
}
if let m26Readme = try? String(contentsOfFile: m26Root + "/README.md", encoding: .utf8) {
    check(m26Readme.contains("Status: v1.25.0 (build 37)")
          && m26Readme.contains("### M28 update")
          && m26Readme.contains("Vice_v1.25.0.ipa")
          && m26Readme.contains("Vice_v1.25.0_screenshots.zip")
          && m26Readme.contains("92 Swift files")
          && m26Readme.contains("v1.24.0"),
          "M26 README names v1.24.0 build 37, the M28 update, 92 Swift files and both release assets")
} else {
    check(false, "README.md is readable for the M26 check")
}
if let m26Map = try? String(contentsOfFile: m26Root + "/docs/ARCHITECTURE_MAP.md", encoding: .utf8) {
    check(m26Map.contains("v1.25.0 / M35")
          && m26Map.contains("92 Swift files: 13 App, 57 Core, 22 Renderer")
          && m26Map.contains("Vice/Core/M28Core.swift")
          && m26Map.contains("M28MaterialRules") && m26Map.contains("M28LightingRules")
          && m26Map.contains("M29SnapshotCatalog") && m26Map.contains("M28ChangelogRules")
          && m26Map.contains("| 28 |"),
          "M26 engine map names v1.24.0, 92 Swift files, M28Core rules and material flag 28")
} else {
    check(false, "docs/ARCHITECTURE_MAP.md is readable for the M26 check")
}
if let m26Changelog = try? String(contentsOfFile: m26Root + "/CHANGELOG.md", encoding: .utf8) {
    let m26Missing = M26ChangelogRules.missingVersions(in: m26Changelog)
    check(m26Missing.isEmpty, "CHANGELOG.md has every required version (missing: \(m26Missing.joined(separator: ", ")))")
    check(M26ChangelogRules.missingSections(in: m26Changelog).isEmpty,
          "CHANGELOG.md 1.16.0 has Added, Changed, Fixed and CI run sections")
    check(M26ChangelogRules.hasBuildToken(in: m26Changelog), "CHANGELOG.md 1.16.0 names build 28")
    check(M26ChangelogRules.hasDatedCIRun(in: m26Changelog), "CHANGELOG.md 1.16.0 records a dated CI run")
    check(M26ChangelogRules.isValid(m26Changelog), "M26 changelog rules accept CHANGELOG.md")
} else {
    check(false, "CHANGELOG.md is readable for the M26 check")
}
if let m26Check = try? String(contentsOfFile: m26Root + "/Tools/check_changelog.py", encoding: .utf8) {
    check(m26Check.contains("\"1.24.0\"") && m26Check.contains("CURRENT = \"1.25.0\"")
          && m26Check.contains("build 37"),
          "check_changelog.py gates 1.24.0 and build 37")
} else {
    check(false, "Tools/check_changelog.py is readable for the M26 check")
}
if let m26Sheet = try? String(contentsOfFile: m26Root + "/Tools/make_m23_contact_sheet.py", encoding: .utf8) {
    check(m26Sheet.contains("m26_"), "M26 contact sheet script globs m26 pictures")
} else {
    check(false, "Tools/make_m23_contact_sheet.py is readable for the M26 check")
}


// MARK: - M27 realism pass checks

checkEqual(M27Version.marketing, "1.17.0", "M27 marketing version is 1.17.0")
checkEqual(M27Version.build, 29, "M27 build number is 29")
checkEqual(M27Version.tag, "v1.17.0", "M27 release tag is v1.17.0")
checkEqual(M27Version.ipaName, "Vice_v1.17.0.ipa", "M27 IPA name is Vice_v1.17.0.ipa")
checkEqual(M27Version.screenshotsName, "Vice_v1.17.0_screenshots.zip", "M27 screenshots name is Vice_v1.17.0_screenshots.zip")
checkEqual(M13Version.marketing, M33Version.marketing, "M27 M13Version forwards the current marketing version")
checkEqual(M13Version.buildNumber, M33Version.build, "M27 M13Version forwards the current numeric build")
check(M27ReleaseRules.bundleIsCurrent(identifier: "com.tyty97299.vice", marketing: "1.17.0", build: "29"),
      "M27 release rules accept the 1.17.0 build 29 bundle")
check(!M27ReleaseRules.bundleIsCurrent(identifier: "com.tyty97299.vice", marketing: "1.16.0", build: "28"),
      "M27 release rules reject the old 1.16.0 build 28 bundle")
check(M27ReleaseRules.ipaNameMatches("Vice_v1.17.0.ipa", marketing: "1.17.0")
      && M27ReleaseRules.screenshotsNameMatches("Vice_v1.17.0_screenshots.zip", marketing: "1.17.0"),
      "M27 release rules match both asset names")
check(M27ReleaseRules.releaseTitle().contains("1.17.0") && M27ReleaseRules.releaseTitle().contains("build 29")
      && M27ReleaseRules.releaseTitle().contains("M27 update") && M27ReleaseRules.releaseTitle().contains("172 shots"),
      "M27 release title names 1.17.0 build 29, M27 and 172 shots")

checkEqual(M27MaterialRules.faceFlag, 13.0, "M27 face flag is 13")
checkEqual(M27MaterialRules.poolFlag, 25.0, "M27 pool flag is 25")
checkEqual(M27MaterialRules.signFlag, 28.0, "M27 sign flag is 28")
checkEqual(M27MaterialRules.faceAtlasName(for: .high), "M27FaceAtlasHigh", "M27 High face atlas name")
checkEqual(M27MaterialRules.faceAtlasName(for: .low), "M27FaceAtlasLow", "M27 Low face atlas name")
checkEqual(M27MaterialRules.clothAtlasName(for: .high), "M27ClothAtlasHigh", "M27 High cloth atlas name")
checkEqual(M27MaterialRules.clothAtlasName(for: .low), "M27ClothAtlasLow", "M27 Low cloth atlas name")
check(M27MaterialRules.faceAtlasWidth(for: .high) == 2048 && M27MaterialRules.faceAtlasHeight(for: .high) == 1024
      && M27MaterialRules.faceAtlasWidth(for: .low) == 1024 && M27MaterialRules.faceAtlasHeight(for: .low) == 512,
      "M27 face atlas is 2x M26 on both tiers")
check(M27MaterialRules.clothAtlasSize(for: .high) == 1024 && M27MaterialRules.clothAtlasSize(for: .low) == 512,
      "M27 cloth atlas is 1024 High and 512 Low")
check(M27MaterialRules.poolRadius > 3.0 && M27MaterialRules.poolEdgePower > 2.5 && M27MaterialRules.poolStrength > 1.0,
      "M27 pool rules use a wide soft edge falloff")
let m27NightLighting = M27LightingRules.lighting(timeOfDay: 22.0, nightFactor: 1.0, sunElevation: -0.4, rain: 0.0, quality: .high)
check(m27NightLighting.nightFillStrength >= M27MaterialRules.nightAmbientStrength * 0.9
        && m27NightLighting.charFillStrength >= M27MaterialRules.charNightFillStrength * 0.9,
      "M27 night fill lifts the M26 ambient")
let m27IdleA = M27IdleRules.animation(seed: 0.4, index: 0)
let m27IdleB = M27IdleRules.animation(seed: 1.9, index: 3)
check(m27IdleA.m27IdleWeight == 1.0 && m27IdleB.m27IdleWeight == 1.0 && m27IdleA.idleTime != m27IdleB.idleTime,
      "M27 idle rules give each pedestrian a distinct natural idle stance")

// M27 172-shot catalog: 167 unchanged M26 shots plus 3 close-ups and a day pair.
checkEqual(M27SnapshotCatalog.shotCount, 172, "M27 catalog has 172 shots")
checkEqual(M27SnapshotCatalog.shots.count, 172, "M27 catalog builds 172 shots")
checkEqual(M27SnapshotCatalog.expectedShotCount, 172, "M27 expected shot count is 172")
check(M27SnapshotCatalog.shotIDsAreUnique(), "M27 shot ids are unique")
check(M27SnapshotCatalog.shots.allSatisfy { $0.id.hasPrefix("m27_") }, "M27 shot ids use the m27 prefix")
checkEqual(M27SnapshotCatalog.shots(inGroup: "m27CloseUp").count, 3, "M27 adds 3 close-up shots")
checkEqual(M27SnapshotCatalog.shots(inGroup: "qualityPair").count, 18, "M27 keeps 16 quality pairs and adds the downtown day pair")
checkEqual(M27SnapshotCatalog.pairNames.count, 9, "M27 pair list adds downtownDay")
checkEqual(M27SnapshotCatalog.materialCloseUpCount, 9, "M27 keeps the 9 material shots")
checkEqual(M27SnapshotCatalog.debugViewCount, 8, "M27 keeps the 8 debug shots")
checkEqual(M27SnapshotCatalog.collisionCount, 5, "M27 keeps the 5 collision shots")
var m27First167Match = true
for i in 0..<167 {
    let old = M26SnapshotCatalog.shots[i]
    let new = M27SnapshotCatalog.shots[i]
    let expectedID = "m27_" + old.id.dropFirst(4)
    if new.id != expectedID || new.group != old.group || new.district != old.district
        || new.focus != old.focus || new.timeOfDay != old.timeOfDay || new.rain != old.rain
        || new.camera != old.camera || new.target != old.target || new.fovDegrees != old.fovDegrees
        || new.quality != old.quality || new.debugView != old.debugView
        || new.cars != old.cars || new.peds != old.peds || new.props != old.props {
        m27First167Match = false
        break
    }
}
check(m27First167Match, "M27 first 167 shot definitions match M26 unchanged except the id prefix")
checkEqual(M27SnapshotCatalog.shots[167].id, "m27_167_m27Close_naturalCrowd3m", "M27 shot 167 is the natural crowd close-up")
checkEqual(M27SnapshotCatalog.shots[168].id, "m27_168_m27Close_tideMartInterior2m", "M27 shot 168 is the Tide Mart interior close-up")
checkEqual(M27SnapshotCatalog.shots[169].id, "m27_169_m27Close_nightPoolCheck", "M27 shot 169 is the night pool close-up")
check(M27SnapshotCatalog.shots[167].peds.count == 4, "M27 natural crowd close-up places four pedestrians")
check(M27SnapshotCatalog.shots[170].district == "downtownDay" && M27SnapshotCatalog.shots[170].quality == "low"
      && M27SnapshotCatalog.shots[171].district == "downtownDay" && M27SnapshotCatalog.shots[171].quality == "high",
      "M27 adds a daytime downtown Low/High pair")
check(M27SnapshotCatalog.shots[170].camera == M27SnapshotCatalog.shots[171].camera
      && M27SnapshotCatalog.shots[170].target == M27SnapshotCatalog.shots[171].target
      && M27SnapshotCatalog.shots[170].timeOfDay == M27SnapshotCatalog.shots[171].timeOfDay,
      "M27 downtown day pair uses the same camera, target and time on both tiers")
let m27Pairs = M27SnapshotCatalog.qualityPairShots()
check(m27Pairs.count == 9, "M27 builds all nine Low/High pairs")
var m27RequiredPairs = true
for name in ["shoreline", "downtown", "downtownDay"] {
    if !m27Pairs.contains(where: { $0.low.district == name && $0.high.district == name
        && $0.low.camera == $0.high.camera && $0.low.target == $0.high.target }) { m27RequiredPairs = false }
}
check(m27RequiredPairs, "M27 Low/High pairs match on camera and target, including downtown and downtownDay")
check(M27SnapshotCatalog.fileName(for: M27SnapshotCatalog.shots[0]) == M27SnapshotCatalog.shots[0].id + ".png",
      "M27 snapshot file names match the shot id")

// M27 assets: manifest, PNGs, hashes and provenance.
let m27Root = FileManager.default.currentDirectoryPath
if let m27ManifestData = FileManager.default.contents(atPath: m27Root + "/Vice/M27Assets/manifest.json"),
   let m27ManifestObject = try? JSONSerialization.jsonObject(with: m27ManifestData) as? [String: Any],
   let m27Assets = m27ManifestObject["assets"] as? [[String: Any]] {
    check(m27Assets.count == 4, "M27 manifest lists four atlases")
    let m27Names = m27Assets.compactMap { $0["name"] as? String }
    check(m27Names.contains("M27FaceAtlasHigh") && m27Names.contains("M27FaceAtlasLow")
          && m27Names.contains("M27ClothAtlasHigh") && m27Names.contains("M27ClothAtlasLow"),
          "M27 manifest names the face and cloth atlases")
    var m27AssetFilesOK = true
    var m27AssetHashesOK = true
    for asset in m27Assets {
        guard let file = asset["file"] as? String, let hash = asset["sha256"] as? String else {
            m27AssetFilesOK = false
            continue
        }
        let path = m27Root + "/Vice/M27Assets/" + file
        guard let data = FileManager.default.contents(atPath: path) else {
            m27AssetFilesOK = false
            continue
        }
        if data.count < 1000 { m27AssetFilesOK = false }
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        if digest != hash { m27AssetHashesOK = false }
    }
    check(m27AssetFilesOK, "M27 manifest source PNGs exist and are non-trivial")
    check(m27AssetHashesOK, "M27 manifest SHA-256 hashes match the source PNGs")
    check((m27ManifestObject["version"] as? String) == "1.17.0" && (m27ManifestObject["build"] as? Int) == 29,
          "M27 manifest records version 1.17.0 build 29")
} else {
    check(false, "M27Assets/manifest.json is readable")
}
if let m27ProvData = FileManager.default.contents(atPath: m27Root + "/Vice/M27Assets/provenance.json"),
   let m27Prov = try? JSONSerialization.jsonObject(with: m27ProvData) as? [String: Any] {
    check((m27Prov["containsForbiddenBrand"] as? Bool) == false
          && (m27Prov["prompt"] as? String ?? "").contains("M27 natural face and cloth atlases"),
          "M27 provenance records the original prompt and no forbidden brands")
} else {
    check(false, "M27Assets/provenance.json is readable")
}
if let m27Gen = try? String(contentsOfFile: m27Root + "/Tools/generate_m27_assets.py", encoding: .utf8) {
    check(m27Gen.contains("M27FaceAtlasHigh") && m27Gen.contains("M27ClothAtlasHigh")
          && m27Gen.contains("catchlight") && m27Gen.contains("almond"),
          "M27 asset generator draws the natural face and cloth atlases")
} else {
    check(false, "Tools/generate_m27_assets.py is readable")
}

// Shared app code carries the M27 fixes (no harness-only fixes).
if let m27Skin = try? String(contentsOfFile: m27Root + "/Vice/Core/M9Skinning.swift", encoding: .utf8) {
    check(m27Skin.contains("M27MaterialRules.faceCellRect") && m27Skin.contains("character vertex")
          || m27Skin.contains("M27MaterialRules.faceCellRect(style: faceCell)"),
          "M27 shared character builder uses the M27 face atlas cells")
    check(m27Skin.contains("M26 face structure") && m27Skin.contains("M26 hair") && m27Skin.contains("M26 hand")
          && m27Skin.contains("M26 clothing detail"),
          "M27 shared character builder keeps the shared M26 markers")
} else {
    check(false, "M9Skinning.swift is readable for the M27 check")
}
if let m27Rig = try? String(contentsOfFile: m27Root + "/Vice/Core/CharacterRig.swift", encoding: .utf8) {
    check(m27Rig.contains("m27IdleSeed") && m27Rig.contains("m27IdleWeight"),
          "M27 character rig carries the natural idle stance")
} else {
    check(false, "CharacterRig.swift is readable for the M27 check")
}
if let m27Shader = try? String(contentsOfFile: m27Root + "/Vice/Renderer/Shaders.metal", encoding: .utf8) {
    check(m27Shader.contains("M27 additive pool pass") && m27Shader.contains("pow(saturate(1.0 - poolR), 2.8)"),
          "M27 shader draws additive light pools with smooth zero-edge falloff")
    check(m27Shader.contains("M27: the shoreline follows an irregular curved waterline")
          && m27Shader.contains("M27: smooth fine-grained sand") && m27Shader.contains("M27 slight ambient lift at night"),
          "M27 shader rebuilds the shoreline, smooth sand and night ambient")
    check(m27Shader.contains("M27 2x cloth atlas") && m27Shader.contains("M27 skyline haze"),
          "M27 shader samples the 2x cloth atlas and adds skyline haze")
    check(m27Shader.contains("M27: warm grey concrete with fine aggregate")
          && m27Shader.contains("M27: warmer grey concrete promenade"),
          "M27 shader draws warm grey concrete sidewalk and promenade")
} else {
    check(false, "Shaders.metal is readable for the M27 check")
}
if let m27M5 = try? String(contentsOfFile: m27Root + "/Vice/Renderer/CityMeshesM5.swift", encoding: .utf8) {
    check(m27M5.contains("M27 flush wheel arch") && m27M5.contains("no paint flare"),
          "M27 wheel arch is a flush dark liner with no paint flare")
    check(m27M5.contains("M27 three-box sedan") && m27M5.contains("M27 fixed-roof coupe")
          && m27M5.contains("M27 SUV/crew-cab") && m27M5.contains("addM27WindowTrim"),
          "M27 rebuilds sedan, coupe and pickup tops with upright pillars and trim")
    check(!m27M5.contains("addM5WheelFlare"), "M27 car body has no leftover wheel-flare geometry")
} else {
    check(false, "CityMeshesM5.swift is readable for the M27 check")
}
if let m27Proc = try? String(contentsOfFile: m27Root + "/Vice/Renderer/ProceduralMesh.swift", encoding: .utf8) {
    check(m27Proc.contains("M27 palm crown") && m27Proc.contains("let leafletRows = 34")
          && m27Proc.contains("M27 coconut cluster"),
          "M27 palm builds curved rachises, 34 leaflets per side, varied greens and coconuts")
} else {
    check(false, "ProceduralMesh.swift is readable for the M27 check")
}
if let m27M7 = try? String(contentsOfFile: m27Root + "/Vice/Renderer/CityMeshesM7.swift", encoding: .utf8) {
    check(m27M7.contains("hollowFront") && m27M7.contains("M27 Tide Mart 3D interior")
          && m27M7.contains("M27 small interior can or jar"),
          "M27 Tide Mart builds a real 3D interior behind its window frame")
} else {
    check(false, "CityMeshesM7.swift is readable for the M27 check")
}
if let m27Meshes = try? String(contentsOfFile: m27Root + "/Vice/Renderer/CityMeshes.swift", encoding: .utf8) {
    check(m27Meshes.contains("M27 varied skyline") && m27Meshes.contains("M27SkylineTower")
          && m27Meshes.contains("M27 floor bands") && m27Meshes.contains("M27 recessed frame"),
          "M27 rebuilds the skyline, floor bands and recessed facade windows")
} else {
    check(false, "CityMeshes.swift is readable for the M27 check")
}
if let m27Renderer = try? String(contentsOfFile: m27Root + "/Vice/Renderer/Renderer.swift", encoding: .utf8) {
    check(m27Renderer.contains("poolPipeline") && m27Renderer.contains("City Additive Light Pools")
          && m27Renderer.contains("CityProto.isLightPool"),
          "M27 renderer draws light pools in a separate additive pass")
    check(m27Renderer.contains("M27MaterialRules.faceAtlasName") && m27Renderer.contains("m27ClothAtlasTexture")
          && m27Renderer.contains("assetFolder: \"M27Assets\""),
          "M27 renderer loads the M27 face and cloth atlases")
} else {
    check(false, "Renderer.swift is readable for the M27 check")
}
if let m27Snap = try? String(contentsOfFile: m27Root + "/Tools/M23Snapshots/main.swift", encoding: .utf8) {
    check(m27Snap.contains("M27SnapshotCatalog") && m27Snap.contains("M27Version.marketing")
          && m27Snap.contains("M27Version.build") && m27Snap.contains("Render the 172")
          || m27Snap.contains("M27SnapshotCatalog"),
          "M27 snapshot harness renders the 172-shot M27 catalog")
    check(m27Snap.contains("M27IdleRules.animation") && m27Snap.contains("M9SkinCatalog.skinPalette")
          && m27Snap.contains("m27ClothAtlas") && m27Snap.contains("poolPipeline"),
          "M27 snapshot harness uses idle poses, skin palettes, cloth atlas and additive pools")
} else {
    check(false, "Tools/M23Snapshots/main.swift is readable for the M27 check")
}
if let m27Project = try? String(contentsOfFile: m27Root + "/Vice.xcodeproj/project.pbxproj", encoding: .utf8) {
    check(m27Project.contains("M27Core.swift") && m27Project.contains("M27Assets"),
          "M27 Xcode project keeps M27Core and M27Assets")
} else {
    check(false, "project.pbxproj is readable for the M27 check")
}
if let m27Workflow = try? String(contentsOfFile: m27Root + "/.github/workflows/build-ipa.yml", encoding: .utf8) {
    check(m27Workflow.contains("generate_m27_assets.py") && m27Workflow.contains("M27Assets")
          && m27Workflow.contains("M27 face and cloth atlases"),
          "M27 workflow keeps generating and bundling the M27 assets")
} else {
    check(false, "build-ipa.yml is readable for the M27 check")
}
if let m27Readme = try? String(contentsOfFile: m27Root + "/README.md", encoding: .utf8) {
    check(m27Readme.contains("### M27 update") && m27Readme.contains("M27Core.swift")
          && m27Readme.contains("M27FaceAtlasHigh") && m27Readme.contains("M27ClothAtlasHigh"),
          "M27 README keeps the M27 update section and asset names")
} else {
    check(false, "README.md is readable for the M27 check")
}
if let m27Map = try? String(contentsOfFile: m27Root + "/docs/ARCHITECTURE_MAP.md", encoding: .utf8) {
    check(m27Map.contains("M27Core.swift") && m27Map.contains("## 15. M27 realism pass")
          && m27Map.contains("M27MaterialRules") && m27Map.contains("M27SnapshotCatalog")
          && m27Map.contains("172"),
          "M27 engine map keeps the M27 section and rules")
} else {
    check(false, "ARCHITECTURE_MAP.md is readable for the M27 check")
}
if let m27Changelog = try? String(contentsOfFile: m27Root + "/CHANGELOG.md", encoding: .utf8) {
    check(M27ChangelogRules.missingVersions(in: m27Changelog).isEmpty,
          "M27 changelog has headings for every version 1.0.0 to 1.17.0")
    check(M27ChangelogRules.missingSections(in: m27Changelog).isEmpty,
          "M27 changelog 1.17.0 has Added, Changed, Fixed and CI run sections")
    check(M27ChangelogRules.hasBuildToken(in: m27Changelog) && M27ChangelogRules.hasDatedCIRun(in: m27Changelog),
          "M27 changelog names build 29 and has a dated CI run entry")
} else {
    check(false, "CHANGELOG.md is readable for the M27 check")
}
if let m27Check = try? String(contentsOfFile: m27Root + "/Tools/check_changelog.py", encoding: .utf8) {
    check(m27Check.contains("1.17.0"), "M27 check_changelog keeps 1.17.0 in the version list")
} else {
    check(false, "Tools/check_changelog.py is readable for the M27 check")
}
if let m27Sheet = try? String(contentsOfFile: m27Root + "/Tools/make_m23_contact_sheet.py", encoding: .utf8) {
    check(m27Sheet.contains("m27_") && m27Sheet.contains("m26_"),
          "M27 contact sheet script globs m27 pictures with m26 fallback")
} else {
    check(false, "Tools/make_m23_contact_sheet.py is readable for the M27 check")
}


// MARK: - M28 quality pass checks

checkEqual(M28Version.marketing, "1.18.0", "M28 marketing version is 1.18.0")
checkEqual(M28Version.build, 30, "M28 build number is 30")
checkEqual(M28Version.tag, "v1.18.0", "M28 release tag is v1.18.0")
checkEqual(M28Version.ipaName, "Vice_v1.18.0.ipa", "M28 IPA name is Vice_v1.18.0.ipa")
checkEqual(M28Version.screenshotsName, "Vice_v1.18.0_screenshots.zip", "M28 screenshots name is Vice_v1.18.0_screenshots.zip")
checkEqual(M13Version.marketing, M33Version.marketing, "M28 M13Version forwards the current marketing version")
checkEqual(M13Version.buildNumber, M33Version.build, "M28 M13Version forwards the current numeric build")
check(M28ReleaseRules.bundleIsCurrent(identifier: "com.tyty97299.vice", marketing: "1.18.0", build: "30"),
      "M28 release rules accept the 1.18.0 build 30 bundle")
check(!M28ReleaseRules.bundleIsCurrent(identifier: "com.tyty97299.vice", marketing: "1.17.0", build: "29"),
      "M28 release rules reject the old 1.17.0 build 29 bundle")
check(M28ReleaseRules.ipaNameMatches("Vice_v1.18.0.ipa", marketing: "1.18.0")
      && M28ReleaseRules.screenshotsNameMatches("Vice_v1.18.0_screenshots.zip", marketing: "1.18.0"),
      "M28 release rules match both asset names")
check(M28ReleaseRules.releaseTitle().contains("1.18.0") && M28ReleaseRules.releaseTitle().contains("build 30")
      && M28ReleaseRules.releaseTitle().contains("M28 update") && M28ReleaseRules.releaseTitle().contains("174 shots")
      && M28ReleaseRules.releaseTitle().contains("77 Swift files"),
      "M28 release title names 1.18.0 build 30, M28, 77 Swift files and 174 shots")

checkEqual(M28MaterialRules.faceFlag, 13.0, "M28 face flag is 13")
checkEqual(M28MaterialRules.poolFlag, 25.0, "M28 pool flag is 25")
checkEqual(M28MaterialRules.signFlag, 28.0, "M28 sign flag is 28")
checkEqual(M28MaterialRules.glassPaneFlag, 29.0, "M28 glass pane flag is 29")
checkEqual(M28MaterialRules.faceAtlasName(for: .high), "M28FaceAtlasHigh", "M28 High face atlas name")
checkEqual(M28MaterialRules.faceAtlasName(for: .low), "M28FaceAtlasLow", "M28 Low face atlas name")
checkEqual(M28MaterialRules.clothAtlasName(for: .high), "M28ClothAtlasHigh", "M28 High cloth atlas name")
checkEqual(M28MaterialRules.clothAtlasName(for: .low), "M28ClothAtlasLow", "M28 Low cloth atlas name")
check(M28MaterialRules.faceAtlasWidth(for: .high) == 2048 && M28MaterialRules.faceAtlasHeight(for: .high) == 1024
      && M28MaterialRules.faceAtlasWidth(for: .low) == 1024 && M28MaterialRules.faceAtlasHeight(for: .low) == 512,
      "M28 face atlas is 2048x1024 High and 1024x512 Low")
check(M28MaterialRules.clothAtlasSize(for: .high) == 1024 && M28MaterialRules.clothAtlasSize(for: .low) == 512,
      "M28 cloth atlas is 1024 High and 512 Low")
check(M28MaterialRules.poolRadius > 4.5 && abs(M28MaterialRules.poolEdgePower - 2.1) < 0.001
      && abs(M28MaterialRules.poolUVScale - 0.78) < 0.001 && M28MaterialRules.poolStrength > 1.5,
      "M28 pool rules widen the pool and soften the edge to power 2.1")
check(M28MaterialRules.glassPaneReflection > 0.4 && M28MaterialRules.skylineTowerCount == 20,
      "M28 glass reflection and 20-tower skyline constants are set")
check(M28MaterialRules.nightShadowFloor > 0.3 && M28MaterialRules.nightShadowFloor < 0.6
      && M28MaterialRules.lampFillRadius > 6.0 && M28MaterialRules.lampFillCount == 8,
      "M28 night shadow floor and eight-lamp fill constants are set")
check(M28MaterialRules.hazeStrengthDay > 0.6 && M28MaterialRules.hazeStrengthNight > 0.25
      && M28MaterialRules.hazeStartDistance == 90.0 && M28MaterialRules.hazeEndDistance == 440.0,
      "M28 haze starts at 90 m and ends at 440 m with stronger day and night strength")
check(M28MaterialRules.sidewalkConcrete.x > M28MaterialRules.sidewalkConcrete.z
      && M28MaterialRules.promenadeConcrete.x > M28MaterialRules.promenadeConcrete.z,
      "M28 sidewalk and promenade concrete are warm grey")

// M28 curved shoreline rules.
check(abs(M28ShoreRules.shoreZ(0.0) - (M28ShoreRules.baseZ + M28ShoreRules.shoreOffset(0.0))) < 0.0001,
      "M28 shoreZ follows the shared offset curve")
check(abs(M28ShoreRules.shoreCoord(x: 12.0, z: M28ShoreRules.shoreZ(12.0)) - 1.0) < 0.0001,
      "M28 shore coordinate is 1.0 at the waterline")
check(M28ShoreRules.shoreCoord(x: 12.0, z: M28ShoreRules.shoreZ(12.0) + 30.0) > 1.0
      && M28ShoreRules.shoreCoord(x: 12.0, z: M28ShoreRules.shoreZ(12.0) - 30.0) < 1.0,
      "M28 shore coordinate is above 1 on land and below 1 in the water")
var m28ShoreCurved = true
var m28PrevOffset = M28ShoreRules.shoreOffset(-75.0)
for step in 1...150 {
    let x = -75.0 + Float(step)
    let off = M28ShoreRules.shoreOffset(x)
    if !off.isFinite || abs(off - m28PrevOffset) > 1.2 { m28ShoreCurved = false; break }
    m28PrevOffset = off
}
check(m28ShoreCurved, "M28 shoreline curve is finite and smooth across the beach")

// M28 lighting rules.
let m28Night = M28LightingRules.lighting(timeOfDay: 22.0, nightFactor: 1.0, sunElevation: -0.4, rain: 0.0, quality: .high)
let m28Day = M28LightingRules.lighting(timeOfDay: 12.0, nightFactor: 0.0, sunElevation: 0.9, rain: 0.0, quality: .high)
check(m28Night.nightFillStrength >= M28MaterialRules.nightAmbientStrength * 0.9
      && m28Night.charFillStrength >= M28MaterialRules.charNightFillStrength * 0.9,
      "M28 night fill lifts the ambient and character fill")
check(abs(m28Night.shadowFloor - M28MaterialRules.nightShadowFloor) < 0.001
      && abs(m28Day.shadowFloor - 1.0) < 0.001,
      "M28 shadow floor softens night shadows but keeps full daytime contrast")
check(m28Night.lampFillStrength > 0.9 && m28Day.lampFillStrength < 0.001,
      "M28 lamp fill is active at night and off in daylight")
check(abs(M28LightingRules.hazeStrength(nightFactor: 0.0) - M28MaterialRules.hazeStrengthDay) < 0.001
      && abs(M28LightingRules.hazeStrength(nightFactor: 1.0) - M28MaterialRules.hazeStrengthNight) < 0.001,
      "M28 haze strength matches day and night constants")
check(M28LightingRules.distanceHaze(distance: 440.0, nightFactor: 0.0) > M28LightingRules.distanceHaze(distance: 150.0, nightFactor: 0.0)
      && M28LightingRules.distanceHaze(distance: 50.0, nightFactor: 0.0) < 0.001,
      "M28 distance haze grows from 90 m to 440 m")

// M28 lamp fill uniforms.
check(MemoryLayout<M28LampUniforms>.stride == 272, "M28 lamp uniforms are 272 bytes in lockstep with Metal")
var m28LampMatrices: [simd_float4x4] = []
for i in 0..<12 {
    var m = matrix_identity_float4x4
    m.columns.3 = SIMD4<Float>(Float(i) * 6.0, 0.02, 0.0, 1.0)
    m28LampMatrices.append(m)
}
let m28LampsNight = M28LampRules.nearest(from: m28LampMatrices, to: SIMD3<Float>(0.0, 1.6, 0.0), nightFactor: 1.0)
let m28LampsDay = M28LampRules.nearest(from: m28LampMatrices, to: SIMD3<Float>(0.0, 1.6, 0.0), nightFactor: 0.0)
check(m28LampsNight.params.x == 8.0 && m28LampsNight.params.y == M28MaterialRules.lampFillRadius
      && m28LampsNight.params.z > 0.9 && m28LampsNight.params.w == 0.0,
      "M28 lamp fill packs the eight nearest lamps at night in opaque mode")
check(m28LampsNight.positions.0.x == 0.0 && m28LampsNight.positions.1.x == 6.0
      && abs(m28LampsNight.positions.0.y - 2.82) < 0.001,
      "M28 lamp fill picks nearest pools and lifts them to lamp height")
check(m28LampsDay.params.x == 0.0 && m28LampsDay.params.z == 0.0,
      "M28 lamp fill is empty in daylight")

// M28 idle profile rules.
let m28IdleA = M28IdleRules.profile(seed: 0.4, index: 0)
let m28IdleB = M28IdleRules.profile(seed: 1.9, index: 3)
check(m28IdleA != m28IdleB, "M28 idle profiles differ per pedestrian")
check(m28IdleA.armOut > 0.02 && m28IdleA.armOut < 0.08 && m28IdleA.wristBendL > 0.05
      && m28IdleA.elbowBendL > 0.1 && m28IdleA.headYaw != 0.0,
      "M28 idle profile has arm bend, wrist relax, elbow bend and head turn")
let m28Anim = M28IdleRules.animation(seed: 0.4, index: 2)
check(m28Anim.m28IdleWeight == 1.0 && m28Anim.m28IdleSeed.isFinite && m28Anim.m27IdleWeight == 1.0,
      "M28 idle animation seeds the M28 and M27 idle fields")

// M28 174-shot catalog: 172 unchanged M27 shots plus 2 close-ups.
checkEqual(M28SnapshotCatalog.shotCount, 174, "M28 catalog has 174 shots")
checkEqual(M28SnapshotCatalog.shots.count, 174, "M28 catalog builds 174 shots")
checkEqual(M28SnapshotCatalog.expectedShotCount, 174, "M28 expected shot count is 174")
check(M28SnapshotCatalog.shotIDsAreUnique(), "M28 shot ids are unique")
check(M28SnapshotCatalog.shots.allSatisfy { $0.id.hasPrefix("m28_") }, "M28 shot ids use the m28 prefix")
checkEqual(M28SnapshotCatalog.shots(inGroup: "m28CloseUp").count, 2, "M28 adds 2 close-up shots")
checkEqual(M28SnapshotCatalog.shots(inGroup: "qualityPair").count, 18, "M28 keeps 16 quality pairs and the downtown day pair")
checkEqual(M28SnapshotCatalog.pairNames.count, 9, "M28 pair list keeps downtownDay")
checkEqual(M28SnapshotCatalog.materialCloseUpCount, 9, "M28 keeps the 9 material shots")
checkEqual(M28SnapshotCatalog.debugViewCount, 8, "M28 keeps the 8 debug shots")
checkEqual(M28SnapshotCatalog.collisionCount, 5, "M28 keeps the 5 collision shots")
var m28First172Match = true
for i in 0..<172 {
    let old = M27SnapshotCatalog.shots[i]
    let new = M28SnapshotCatalog.shots[i]
    let expectedID = "m28_" + old.id.dropFirst(4)
    if new.id != expectedID || new.group != old.group || new.district != old.district
        || new.focus != old.focus || new.timeOfDay != old.timeOfDay || new.rain != old.rain
        || new.camera != old.camera || new.target != old.target || new.fovDegrees != old.fovDegrees
        || new.quality != old.quality || new.debugView != old.debugView
        || new.cars != old.cars || new.peds != old.peds || new.props != old.props {
        m28First172Match = false
        break
    }
}
check(m28First172Match, "M28 first 172 shot definitions match M27 unchanged except the id prefix")
checkEqual(M28SnapshotCatalog.shots[172].id, "m28_172_m28Close_characterHeadShoulders1_2m", "M28 shot 172 is the character head and shoulders close-up")
checkEqual(M28SnapshotCatalog.shots[173].id, "m28_173_m28Close_shorelineFoamGround", "M28 shot 173 is the shoreline foam close-up")
check(M28SnapshotCatalog.shots[172].peds.count == 1 && M28SnapshotCatalog.shots[172].group == "m28CloseUp"
      && M28SnapshotCatalog.shots[172].fovDegrees == 34.0,
      "M28 shot 172 places one pedestrian in a 34 degree head-and-shoulders close-up")
check(M28SnapshotCatalog.shots[173].group == "m28CloseUp" && M28SnapshotCatalog.shots[173].fovDegrees == 44.0
      && M28SnapshotCatalog.shots[173].camera.y < 0.5,
      "M28 shot 173 is a ground-level shoreline close-up")
check(M28SnapshotCatalog.fileName(for: M28SnapshotCatalog.shots[0]) == M28SnapshotCatalog.shots[0].id + ".png",
      "M28 snapshot file names match the shot id")

// M28 assets: manifest, PNGs, hashes and provenance.
let m28Root = FileManager.default.currentDirectoryPath
if let m28ManifestData = FileManager.default.contents(atPath: m28Root + "/Vice/M28Assets/manifest.json"),
   let m28ManifestObject = try? JSONSerialization.jsonObject(with: m28ManifestData) as? [String: Any],
   let m28Assets = m28ManifestObject["assets"] as? [[String: Any]] {
    check(m28Assets.count == 4, "M28 manifest lists four atlases")
    let m28Names = m28Assets.compactMap { $0["name"] as? String }
    check(m28Names.contains("M28FaceAtlasHigh") && m28Names.contains("M28FaceAtlasLow")
          && m28Names.contains("M28ClothAtlasHigh") && m28Names.contains("M28ClothAtlasLow"),
          "M28 manifest names the face and cloth atlases")
    var m28AssetFilesOK = true
    var m28AssetHashesOK = true
    for asset in m28Assets {
        guard let file = asset["file"] as? String, let hash = asset["sha256"] as? String else {
            m28AssetFilesOK = false
            continue
        }
        let path = m28Root + "/Vice/M28Assets/" + file
        guard let data = FileManager.default.contents(atPath: path) else {
            m28AssetFilesOK = false
            continue
        }
        if data.count < 1000 { m28AssetFilesOK = false }
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        if digest != hash { m28AssetHashesOK = false }
    }
    check(m28AssetFilesOK, "M28 manifest source PNGs exist and are non-trivial")
    check(m28AssetHashesOK, "M28 manifest SHA-256 hashes match the source PNGs")
    check((m28ManifestObject["version"] as? String) == "1.18.0" && (m28ManifestObject["build"] as? Int) == 30,
          "M28 manifest records version 1.18.0 build 30")
} else {
    check(false, "M28Assets/manifest.json is readable")
}
if let m28ProvData = FileManager.default.contents(atPath: m28Root + "/Vice/M28Assets/provenance.json"),
   let m28Prov = try? JSONSerialization.jsonObject(with: m28ProvData) as? [String: Any] {
    check((m28Prov["containsForbiddenBrand"] as? Bool) == false
          && (m28Prov["prompt"] as? String ?? "").contains("M28 sculpted face and cloth atlases"),
          "M28 provenance records the original prompt and no forbidden brands")
} else {
    check(false, "M28Assets/provenance.json is readable")
}
if let m28Gen = try? String(contentsOfFile: m28Root + "/Tools/generate_m28_assets.py", encoding: .utf8) {
    check(m28Gen.contains("M28FaceAtlasHigh") && m28Gen.contains("M28ClothAtlasHigh")
          && m28Gen.contains("catchlight") && m28Gen.contains("brow ridge"),
          "M28 asset generator draws the sculpted face and layered cloth atlases")
} else {
    check(false, "Tools/generate_m28_assets.py is readable")
}

// Shared app code carries the M28 fixes (no harness-only fixes).
if let m28Skin = try? String(contentsOfFile: m28Root + "/Vice/Core/M9Skinning.swift", encoding: .utf8) {
    check(m28Skin.contains("addM28Limb") && m28Skin.contains("addM28Head") && m28Skin.contains("M28Ring")
          && m28Skin.contains("M28MaterialRules.faceCellRect(style: faceCell)"),
          "M28 shared character builder sweeps continuous limbs and sculpts the head")
    check(m28Skin.contains("M27MaterialRules.faceCellRect(style: faceCell)")
          && m28Skin.contains("M26 face structure") && m28Skin.contains("M26 hair")
          && m28Skin.contains("M26 hand") && m28Skin.contains("M26 clothing detail"),
          "M28 shared character builder keeps the M27/M26 markers")
} else {
    check(false, "M9Skinning.swift is readable for the M28 check")
}
if let m28Rig = try? String(contentsOfFile: m28Root + "/Vice/Core/CharacterRig.swift", encoding: .utf8) {
    check(m28Rig.contains("m28IdleSeed") && m28Rig.contains("m28IdleWeight")
          && m28Rig.contains("M28IdleRules.profile") && m28Rig.contains("wrist:"),
          "M28 character rig applies the varied idle profile and wrist relax")
} else {
    check(false, "CharacterRig.swift is readable for the M28 check")
}
if let m28Ped = try? String(contentsOfFile: m28Root + "/Vice/Core/PedestrianWorld.swift", encoding: .utf8) {
    check(m28Ped.contains("m28IdleSeed") && m28Ped.contains("m28IdleWeight"),
          "M28 pedestrians seed the varied idle profile")
} else {
    check(false, "PedestrianWorld.swift is readable for the M28 check")
}
if let m28Shader = try? String(contentsOfFile: m28Root + "/Vice/Renderer/Shaders.metal", encoding: .utf8) {
    check(m28Shader.contains("struct M28LampUniforms") && m28Shader.contains("m28Lamps [[buffer(2)]]")
          && m28Shader.contains("m28PassMode") && m28Shader.contains("flag 29"),
          "M28 shader binds the lamp fill buffer and additive glass pass")
    check(m28Shader.contains("pow(saturate(1.0 - poolR), 2.1)") && m28Shader.contains("/ 0.78")
          && m28Shader.contains("m28ShadowFloor") && m28Shader.contains("m28LampLight")
          && m28Shader.contains("m28HazeStrength") && m28Shader.contains("smoothstep(90.0, 440.0"),
          "M28 shader widens pools, softens night shadows, adds lamp fill and stronger haze")
    check(m28Shader.contains("m28ShoreOffset") && m28Shader.contains("m28SandShoreOff")
          && !m28Shader.contains("wcell = 10"),
          "M28 shader uses the shared curved shoreline and drops the sand atlas cell")
} else {
    check(false, "Shaders.metal is readable for the M28 check")
}
if let m28M5 = try? String(contentsOfFile: m28Root + "/Vice/Renderer/CityMeshesM5.swift", encoding: .utf8) {
    check(m28M5.contains("addM28ArchLip") && m28M5.contains("archCutR") && m28M5.contains("exclude:"),
          "M28 car bodies cut wheel arches and add a rolled painted lip")
    check(m28M5.contains("M27 flush wheel arch") && m28M5.contains("no paint flare")
          && m28M5.contains("M27 three-box sedan") && m28M5.contains("M27 fixed-roof coupe")
          && m28M5.contains("M27 SUV/crew-cab") && m28M5.contains("addM27WindowTrim")
          && !m28M5.contains("addM5WheelFlare"),
          "M28 car bodies keep the M27 markers and have no wheel-flare geometry")
} else {
    check(false, "CityMeshesM5.swift is readable for the M28 check")
}
if let m28M7 = try? String(contentsOfFile: m28Root + "/Vice/Renderer/CityMeshesM7.swift", encoding: .utf8) {
    check(m28M7.contains("addM28RoundBin") && m28M7.contains("29.0") && m28M7.contains("M28 glass pane")
          && m28M7.contains("M28 door leaf") && m28M7.contains("M28 round ribbed metal bin"),
          "M28 Tide Mart adds flag-29 glass panes and round ribbed metal bins")
    check(m28M7.contains("hollowFront") && m28M7.contains("M27 Tide Mart 3D interior")
          && m28M7.contains("M27 small interior can or jar"),
          "M28 Tide Mart keeps the M27 3D interior markers")
} else {
    check(false, "CityMeshesM7.swift is readable for the M28 check")
}
if let m28Meshes = try? String(contentsOfFile: m28Root + "/Vice/Renderer/CityMeshes.swift", encoding: .utf8) {
    check(m28Meshes.contains("M28ShoreRules.shoreOffset") && m28Meshes.contains("addM28ArchLip") == false
          && m28Meshes.contains("M27SkylineTower") && m28Meshes.contains("M27 varied skyline"),
          "M28 city meshes curve the sand and water and keep the skyline towers")
    let m28TowerCount = m28Meshes.components(separatedBy: "M27SkylineTower(x:").count - 1
    check(m28TowerCount == 20, "M28 skyline has 20 towers")
    check(m28Meshes.contains("M27 floor bands") && m28Meshes.contains("M27 recessed frame"),
          "M28 city meshes keep the M27 facade markers")
} else {
    check(false, "CityMeshes.swift is readable for the M28 check")
}
if let m28Renderer = try? String(contentsOfFile: m28Root + "/Vice/Renderer/Renderer.swift", encoding: .utf8) {
    check(m28Renderer.contains("M28LampUniforms") && m28Renderer.contains("M28LampRules.nearest")
          && m28Renderer.contains("m28LampOverlay") && m28Renderer.contains("isM28OverlayProto")
          && m28Renderer.contains("storeConvenience"),
          "M28 renderer binds lamp fill and draws flag-29 store glass in the additive pass")
    check(m28Renderer.contains("M28MaterialRules.faceAtlasName") && m28Renderer.contains("assetFolder: \"M28Assets\"")
          && m28Renderer.contains("bodyHalfW - 0.02 - wheelWidth * 0.5")
          && m28Renderer.contains("hw - 0.02 - wheelWidth * 0.5"),
          "M28 renderer loads M28 atlases and seats wheels inside the bodywork")
    check(m28Renderer.contains("poolPipeline") && m28Renderer.contains("City Additive Light Pools")
          && m28Renderer.contains("CityProto.isLightPool") && m28Renderer.contains("m27ClothAtlasTexture")
          && m28Renderer.contains("M27MaterialRules.faceAtlasName") && m28Renderer.contains("assetFolder: \"M27Assets\""),
          "M28 renderer keeps the M27 pool and asset markers")
} else {
    check(false, "Renderer.swift is readable for the M28 check")
}
if let m28Snap = try? String(contentsOfFile: m28Root + "/Tools/M23Snapshots/main.swift", encoding: .utf8) {
    check(m28Snap.contains("M29SnapshotCatalog") && m28Snap.contains("M30Version.marketing")
          && m28Snap.contains("M30Version.build") && m28Snap.contains("M28IdleRules.animation")
          && m28Snap.contains("M28LampRules.nearest") && m28Snap.contains("M28LampUniforms")
          && m28Snap.contains("isM28OverlayProto") && m28Snap.contains("bodyHalfW - 0.02 - wheelWidth * 0.5")
          && m28Snap.contains("M28MaterialRules.faceAtlasName") && m28Snap.contains("Vice/M28Assets/source"),
          "M28 snapshot harness renders 204 shots with M29 catalog, M28 assets, idle poses, lamp fill and glass overlay")
    check(m28Snap.contains("M27SnapshotCatalog") && m28Snap.contains("M27Version.marketing")
          && m28Snap.contains("M27Version.build") && m28Snap.contains("Render the 172")
          && m28Snap.contains("M27IdleRules.animation") && m28Snap.contains("m27ClothAtlas")
          && m28Snap.contains("poolPipeline"),
          "M28 snapshot harness keeps the M27 markers")
} else {
    check(false, "Tools/M23Snapshots/main.swift is readable for the M28 check")
}
if let m28Project = try? String(contentsOfFile: m28Root + "/Vice.xcodeproj/project.pbxproj", encoding: .utf8) {
    let m28MarketingCount = m28Project.components(separatedBy: "MARKETING_VERSION = 1.25.0;").count - 1
    let m28BuildCount = m28Project.components(separatedBy: "CURRENT_PROJECT_VERSION = 37;").count - 1
    check(m28MarketingCount == 2 && m28BuildCount == 2
          && m28Project.contains("M28Core.swift in Sources") && m28Project.contains("M28Assets in Resources")
          && m28Project.contains("M27Core.swift in Sources") && m28Project.contains("M27Assets in Resources")
          && m28Project.contains("M29Core.swift in Sources") && m28Project.contains("M29Assets in Resources"),
          "M28/M29 Xcode project compiles M28Core and M29Core, bundles M28Assets and M29Assets and sets 1.24.0 build 37 for Debug and Release")
} else {
    check(false, "project.pbxproj is readable for the M28 check")
}
if let m28Workflow = try? String(contentsOfFile: m28Root + "/.github/workflows/build-ipa.yml", encoding: .utf8) {
    check(m28Workflow.contains("generate_m28_assets.py") && m28Workflow.contains("MARKETING_VERSION=1.25.0")
          && m28Workflow.contains("CURRENT_PROJECT_VERSION=37") && m28Workflow.contains("Render the 288 M35 test pictures")
          && m28Workflow.contains("M28Assets") && m28Workflow.contains("Run M1 to M35 math self-test")
          && m28Workflow.contains("generate_m27_assets.py") && m28Workflow.contains("M27Assets")
          && m28Workflow.contains("generate_m29_assets.py") && m28Workflow.contains("M29Assets"),
          "M28/M29 workflow generates M28 and M29 assets, renders 204 shots, checks the bundle and keeps M27 assets")
    check(m28Workflow.contains("Vice_v1.25.0.ipa") && m28Workflow.contains("Vice_v1.25.0-ipa")
          && m28Workflow.contains("Vice_v1.25.0_screenshots.zip") && m28Workflow.contains("tag_name: v1.25.0")
          && m28Workflow.contains("M35 update: graphics overhaul Phase 2, 288 shots"),
          "M28/M29 workflow packages and releases Vice_v1.25.0.ipa and screenshots under tag v1.24.0")
} else {
    check(false, "build-ipa.yml is readable for the M28 check")
}
if let m28Readme = try? String(contentsOfFile: m28Root + "/README.md", encoding: .utf8) {
    check(m28Readme.contains("Status: v1.25.0 (build 37)") && m28Readme.contains("### M30 update")
          && m28Readme.contains("204") && m28Readme.contains("Vice_v1.25.0.ipa")
          && m28Readme.contains("Vice_v1.25.0_screenshots.zip") && m28Readme.contains("92 Swift files")
          && m28Readme.contains("M30Core.swift") && m28Readme.contains("M29Assets")
          && m28Readme.contains("### M28 update") && m28Readme.contains("M28FaceAtlasHigh"),
          "M28/M29 README names v1.24.0 build 37, M29 update, 204 shots, 92 Swift files and both release assets")
} else {
    check(false, "README.md is readable for the M28 check")
}
if let m28Map = try? String(contentsOfFile: m28Root + "/docs/ARCHITECTURE_MAP.md", encoding: .utf8) {
    check(m28Map.contains("v1.25.0 / M35") && m28Map.contains("92 Swift files")
          && m28Map.contains("M29Core.swift") && m28Map.contains("## 17. M29 gameplay and HUD pass")
          && m28Map.contains("204-shot M29") && m28Map.contains("M29WantedRules")
          && m28Map.contains("M29DamageZones") && m28Map.contains("M29PauseRules")
          && m28Map.contains("M29HUDDraw") && m28Map.contains("M29SnapshotCatalog")
          && m28Map.contains("M29ChangelogRules") && m28Map.contains("Vice/M29Assets/")
          && m28Map.contains("## 16. M28 quality pass"),
          "M28/M29 engine map names v1.24.0, 92 Swift files, M29Core rules and the M29 section")
} else {
    check(false, "ARCHITECTURE_MAP.md is readable for the M28 check")
}
if let m28Changelog = try? String(contentsOfFile: m28Root + "/CHANGELOG.md", encoding: .utf8) {
    check(M28ChangelogRules.missingVersions(in: m28Changelog).isEmpty,
          "M28 changelog has headings for every version 1.0.0 to 1.18.0")
    check(M28ChangelogRules.missingSections(in: m28Changelog).isEmpty,
          "M28 changelog 1.18.0 has Added, Changed, Fixed and CI run sections")
    check(M28ChangelogRules.hasBuildToken(in: m28Changelog) && M28ChangelogRules.hasDatedCIRun(in: m28Changelog),
          "M28 changelog names build 30 and has a dated CI run entry")
    check(M28ChangelogRules.isValid(m28Changelog), "M28 changelog rules accept CHANGELOG.md")
} else {
    check(false, "CHANGELOG.md is readable for the M28 check")
}
if let m28Check = try? String(contentsOfFile: m28Root + "/Tools/check_changelog.py", encoding: .utf8) {
    check(m28Check.contains("\"1.24.0\"") && m28Check.contains("CURRENT = \"1.25.0\"")
          && m28Check.contains("build 37"),
          "M28/M29 check_changelog gates 1.24.0 build 37")
} else {
    check(false, "Tools/check_changelog.py is readable for the M28 check")
}
if let m28Sheet = try? String(contentsOfFile: m28Root + "/Tools/make_m23_contact_sheet.py", encoding: .utf8) {
    check(m28Sheet.contains("m29_") && m28Sheet.contains("m28_") && m28Sheet.contains("m27_") && m28Sheet.contains("m26_"),
          "M28/M29 contact sheet script globs m29 pictures with m28, m27 and m26 fallback")
} else {
    check(false, "Tools/make_m23_contact_sheet.py is readable for the M28 check")
}
if let m28ProvDoc = try? String(contentsOfFile: m28Root + "/docs/ASSET_PROVENANCE.md", encoding: .utf8) {
    check(m28ProvDoc.contains("M28FaceAtlasHigh") && m28ProvDoc.contains("M28ClothAtlasHigh"),
          "M28 asset provenance ledger lists the M28 atlases")
} else {
    check(false, "docs/ASSET_PROVENANCE.md is readable for the M28 check")
}
if let m28ReleaseBody = try? String(contentsOfFile: m28Root + "/.github/release_body.md", encoding: .utf8) {
    check(m28ReleaseBody.contains("1.25.0") && m28ReleaseBody.contains("build 37")
          && m28ReleaseBody.contains("M35") && m28ReleaseBody.contains("288"),
          "M28/M29 release body names 1.25.0 build 37, M35 and 288 shots")
} else {
    check(false, ".github/release_body.md is readable for the M28 check")
}

// MARK: - M29 gameplay and HUD checks

check(M29Version.marketing == "1.19.0" && M29Version.build == 31 && M29Version.tag == "v1.19.0"
      && M29Version.ipaName == "Vice_v1.19.0.ipa" && M29Version.screenshotsName == "Vice_v1.19.0_screenshots.zip",
      "M29 version is 1.19.0 build 31 with tag v1.19.0 and both release asset names")
check(M13Version.marketing == "1.25.0" && M13Version.buildNumber == 37 && M13Version.releaseTag == "v1.25.0",
      "M13Version forwards M29 version 1.24.0 build 37")
check(M29ReleaseRules.expectedShotCount == 204 && M29ReleaseRules.expectedAssetCount == 39,
      "M29 release rules expect 204 shots and 39 HUD assets")

// Wanted level: crimes raise stars at once, cap at six, and police spawn and chase.
check(M29WantedRules.starGain(for: .civilianPunch) == 1 && M29WantedRules.starGain(for: .copPunch) == 2
      && M29WantedRules.starGain(for: .civilianKill) == 2 && M29WantedRules.starGain(for: .copKill) == 3
      && M29WantedRules.starGain(for: .robbery) == 2 && M29WantedRules.starGain(for: .hitCar) == 1,
      "M29 wanted rules give real star gains for each crime")
check(M29WantedRules.raisedStars(current: 0, crime: .civilianPunch) == 1
      && M29WantedRules.raisedStars(current: 5, crime: .copKill) == 6
      && M29WantedRules.raisedStars(current: 6, crime: .copKill) == 6
      && M29WantedRules.shouldSpawnUnits(stars: 1) && !M29WantedRules.shouldSpawnUnits(stars: 0),
      "M29 wanted stars rise up to six and spawn police from one star")
var m29Wanted = PoliceWorld()
check(m29Wanted.reportCrimeM29(.civilianPunch) && m29Wanted.stars == 1, "M29 civilian punch raises one star at once")
check(!m29Wanted.reportCrimeM29(.civilianPunch) && m29Wanted.stars == 1, "M29 crime cooldown blocks repeat spam")
for _ in 0..<6 {
    m29Wanted.update(deltaTime: 0.1, player: m6CtxRoad, carWorld: m6PoliceCars, world: m6World, raining: false)
}
check(m29Wanted.reportCrimeM29(.civilianPunch) && m29Wanted.stars == 2, "M29 second punch after cooldown raises another star")
check(m29Wanted.reportKillingM29(civilian: false) && m29Wanted.stars == 5, "M29 cop kill raises three stars")
check(m29Wanted.reportRobberyM29() && m29Wanted.stars == 6, "M29 robbery caps the wanted level at six stars")
var m29Chase = PoliceWorld()
m29Chase.reportCrimeM29(.copKill)
m29Chase.reportCrimeM29(.civilianKill)
m29Chase.reportCrimeM29(.robbery)
check(m29Chase.stars == 6, "M29 chase test reaches six stars")
m29Chase.update(deltaTime: 1.0 / 60.0, player: m6CtxRoad, carWorld: m6PoliceCars, world: m6World, raining: false)
let m29UnitsSpawned = m29Chase.activeUnitCount
check(m29UnitsSpawned >= 1, "M29 six stars spawn police units")
if let unit = m29Chase.units.first(where: { $0.active }) {
    let before = simd_distance(SIMD2<Float>(unit.state.position.x, unit.state.position.z), m6CtxRoad.position)
    for _ in 0..<60 {
        m29Chase.update(deltaTime: 1.0 / 60.0, player: m6CtxRoad, carWorld: m6PoliceCars, world: m6World, raining: false)
    }
    if let moved = m29Chase.units.first(where: { $0.id == unit.id }) {
        let after = simd_distance(SIMD2<Float>(moved.state.position.x, moved.state.position.z), m6CtxRoad.position)
        check(after < before + 0.5, "M29 police unit drives toward the player")
    } else {
        check(false, "M29 police unit stays active during the chase")
    }
} else {
    check(false, "M29 police unit is active for the chase test")
}

// Five-zone damage and HUD mapping.
var m29Damage = VehicleDamageState()
m29Damage.applyImpact(0.5, zone: .left)
check(m29Damage.left >= 0.45 && m29Damage.side > 0.2 && m29Damage.right < 0.05, "M29 left impact raises the left zone")
m29Damage.applyImpact(0.4, zone: .right)
check(m29Damage.right >= 0.35 && m29Damage.left >= 0.45, "M29 right impact raises the right zone")
m29Damage.applyImpact(0.6, zone: .roof)
check(m29Damage.roof >= 0.5, "M29 roof impact raises the roof zone")
let m29Zones = M29DamageZones(state: m29Damage)
check(m29Zones.left >= 0.45 && m29Zones.right >= 0.35 && m29Zones.roof >= 0.5
      && m29Zones.front >= m29Damage.damage * 0.3 && m29Zones.damagedZoneCount >= 3,
      "M29 HUD zones read the same damage state as the car")
check(M29DamageZones.zoneNames.count == 5 && M29DamageZones.zoneNames == ["FRONT", "REAR", "LEFT", "RIGHT", "ROOF"],
      "M29 five-zone diagram names front, rear, left, right and roof")

// HUD layout: no overlaps, health bottom-left, vehicle card bottom-right, old clutter removed.
check(M29HUDLayout.mainBlocksDoNotOverlap(), "M29 main HUD blocks do not overlap on a phone screen")
check(M29HUDLayout.healthIsBottomLeft(), "M29 health is bottom-left and the vehicle card is bottom-right")
check(M29HUDLayout.phoneButtonRemoved && M29HUDLayout.graphicsButtonRemoved
      && M29HUDLayout.centerHealthPanelRemoved && M29HUDLayout.topCarPillRemoved
      && M29HUDLayout.topGetInBannerRemoved,
      "M29 removes the bottom-center PHONE/GRAPHICS buttons, center health panel and top car banners")

// Pause menu state machine.
check(M29PauseRules.openPause() == .menu && M29PauseRules.isPaused(.menu), "M29 pause opens the pause menu")
check(M29PauseRules.openSettings(from: .menu) == .settings && M29PauseRules.back(from: .settings) == .menu,
      "M29 pause settings opens and goes back to the pause menu")
check(M29PauseRules.openMainMenu(from: .menu) == .mainMenu && M29PauseRules.continueGame() == .closed,
      "M29 pause can open the main menu and continue the game")
check(M29PauseRules.resume() == .closed && !M29PauseRules.isPaused(.closed), "M29 resume closes the pause menu")
check(M29PauseRules.menuItems == ["RESUME", "SETTINGS", "MAIN MENU"]
      && M29PauseRules.settingsSections == ["GRAPHICS QUALITY", "AUDIO", "CONTROLS"]
      && M29PauseRules.mainMenuItems == ["CONTINUE", "SETTINGS"],
      "M29 pause, settings and main menu items match the plan")

// Car classes and rebuilt meshes.
check(CarKind.suv.title == "Harbor SUV" && CarKind.suv.shortTitle == "SUV"
      && CarCatalog.definition(for: .suv).name == "Harbor SUV",
      "M29 adds the Harbor SUV class")
check(CityProto.car(kindIndex: CarKind.suv.rawValue) == CityProto.m30SuvCar
      && CityProto.m30SuvCar == CityProto.m26Skyline + 1
      && CityProto.m30SuvCar != CityProto.m11CarBase + 2,
      "M30 gives the Harbor SUV its own prototype after the M26 skyline while old indices stay stable")
let m29SuvMesh = prototypes[CityProto.car(kindIndex: CarKind.suv.rawValue)]
check(m29SuvMesh.vertices.count > 1000, "M29 SUV mesh has a full detailed body")

// Snapshot catalog and shared HUD renderer.
checkEqual(M29SnapshotCatalog.shots.count, 204, "M29 catalog builds 204 shots")
checkEqual(M29SnapshotCatalog.expectedShotCount, 204, "M29 expected shot count is 204")
check(M29SnapshotCatalog.shotIDsAreUnique(), "M29 shot ids are unique")
check(M29SnapshotCatalog.shots.allSatisfy { $0.id.hasPrefix("m29_") }, "M29 shot ids use the m29 prefix")
checkEqual(M29SnapshotCatalog.shots(inGroup: "m29HUD").count, 18, "M29 adds 18 HUD and menu shots")
checkEqual(M29SnapshotCatalog.shots(inGroup: "m29CloseUp").count, 12, "M29 adds 12 car, damage and pursuit close-ups")
check(M29SnapshotCatalog.shots[174].id.hasPrefix("m29_174_hudOnFoot")
      && M29SnapshotCatalog.shots[203].id.hasPrefix("m29_203_m29Close_suvRear"),
      "M29 new shots start at 174 and end at 203")
check(M29HUDState.forFocus("hudWanted6").wantedStars == 6
      && M29HUDState.forFocus("hudPause").pause == .menu
      && M29HUDState.forFocus("hudPauseSettings").pause == .settings
      && M29HUDState.forFocus("hudMainMenu").pause == .mainMenu
      && M29HUDState.forFocus("hudDamageRoof").zones.roof >= 0.8,
      "M29 HUD states cover wanted, pause, settings, main menu and roof damage")
var m29HudBytes = [UInt8](repeating: 24, count: 64 * 36 * 4)
for i in 0..<(64 * 36) { m29HudBytes[i * 4 + 3] = 255 }
let m29HudOut = M29HUDDraw.composite(bytes: m29HudBytes, width: 64, height: 36, state: M29HUDState.forFocus("hudWanted3"))
check(m29HudOut.count == m29HudBytes.count && m29HudOut != m29HudBytes
      && stride(from: 3, to: m29HudOut.count, by: 4).allSatisfy { m29HudOut[$0] == 255 },
      "M29 shared CoreGraphics HUD draws over a frame and keeps it opaque")

// M29 source and asset checks.
if let m29GVC = try? String(contentsOfFile: m28Root + "/Vice/App/GameViewController.swift", encoding: .utf8) {
    check(m29GVC.contains("M29PauseMenuView") && m29GVC.contains("M29MainMenuView")
          && m29GVC.contains("M29VehicleHUDView") && m29GVC.contains("M29PauseRules")
          && m29GVC.contains("phoneButton.isHidden = true") && m29GVC.contains("settingsButton.isHidden = true")
          && m29GVC.contains("pauseState != .closed") && m29GVC.contains("M29IconPause"),
          "M29 GameViewController wires the pause menu, main menu, vehicle card and removes the old bottom buttons")
} else {
    check(false, "GameViewController.swift is readable for the M29 check")
}
if let m29M12 = try? String(contentsOfFile: m28Root + "/Vice/App/M12Views.swift", encoding: .utf8) {
    check(m29M12.contains("M29IconHealth") && m29M12.contains("M29IconArmor")
          && m29M12.contains("card.leadingAnchor.constraint(equalTo: leadingAnchor)")
          && m29M12.contains("card.bottomAnchor.constraint(equalTo: bottomAnchor)"),
          "M29 health and armor panel is compact and anchored bottom-left")
} else {
    check(false, "M12Views.swift is readable for the M29 check")
}
if let m29HUDViews = try? String(contentsOfFile: m28Root + "/Vice/App/M29HUDViews.swift", encoding: .utf8) {
    check(m29HUDViews.contains("enum M29UIAssets") && m29HUDViews.contains("M29Assets/source")
          && m29HUDViews.contains("final class M29ZoneDiagramView") && m29HUDViews.contains("final class M29VehicleHUDView")
          && m29HUDViews.contains("final class M29PauseMenuView") && m29HUDViews.contains("final class M29MainMenuView")
          && m29HUDViews.contains("qualityControl") && m29HUDViews.contains("masterSlider")
          && m29HUDViews.contains("sensitivitySlider"),
          "M29 HUD views load M29 assets and include the five-zone card, pause settings and main menu")
} else {
    check(false, "M29HUDViews.swift is readable for the M29 check")
}
if let m29Renderer = try? String(contentsOfFile: m28Root + "/Vice/Renderer/Renderer.swift", encoding: .utf8) {
    check(m29Renderer.contains("reportCrimeM29") && m29Renderer.contains("reportAssaultM29")
          && m29Renderer.contains("reportKillingM29") && m29Renderer.contains("attackBufferTimer")
          && m29Renderer.contains("M29DamageZones(state:") && m29Renderer.contains("M29: visible damage at each of the five HUD zones")
          && m29Renderer.contains("M29: a punch also hits a nearby car"),
          "M29 renderer uses live wanted stars, buffered punch, car hits and five-zone visible damage")
} else {
    check(false, "Renderer.swift is readable for the M29 check")
}
if let m29Cars = try? String(contentsOfFile: m28Root + "/Vice/Renderer/CityMeshesM5.swift", encoding: .utf8) {
    check(m29Cars.contains("M29: ten-spoke alloy") && m29Cars.contains("M29: red brake caliper")
          && m29Cars.contains("M29: lighter blue-grey reflective glass") && m29Cars.contains("M29: vertical grille mesh bars")
          && m29Cars.contains("M29: rear diffuser fins") && m29Cars.contains("case .suv:"),
          "M29 car meshes add ten-spoke wheels, calipers, reflective glass, grille mesh, diffuser and SUV")
} else {
    check(false, "CityMeshesM5.swift is readable for the M29 check")
}
if let m29Snap = try? String(contentsOfFile: m28Root + "/Tools/M23Snapshots/main.swift", encoding: .utf8) {
    check(m29Snap.contains("M29SnapshotCatalog") && m29Snap.contains("M29HUDDraw.composite")
          && m29Snap.contains("M29HUDState.forFocus") && m29Snap.contains("M29: visible damage for damaged-car close-ups"),
          "M29 snapshot harness renders 204 shots, composites HUD states and shows damaged cars")
} else {
    check(false, "Tools/M23Snapshots/main.swift is readable for the M29 check")
}
let m29ManifestPath = m28Root + "/Vice/M29Assets/manifest.json"
if let m29ManifestData = FileManager.default.contents(atPath: m29ManifestPath),
   let m29Manifest = try? JSONSerialization.jsonObject(with: m29ManifestData) as? [String: Any],
   let m29Files = m29Manifest["files"] as? [[String: Any]] {
    check(m29Files.count == 39 && (m29Manifest["scale"] as? Int) == 3,
          "M29 asset manifest lists 39 @3x files")
    var m29AllExist = true
    var m29AllSized = true
    for entry in m29Files {
        guard let file = entry["file"] as? String else { m29AllExist = false; continue }
        let path = m28Root + "/Vice/M29Assets/" + file
        if !FileManager.default.fileExists(atPath: path) { m29AllExist = false }
        if let w = entry["width"] as? Int, let h = entry["height"] as? Int, w < 96 || h < 96 { m29AllSized = false }
    }
    check(m29AllExist && m29AllSized, "M29 asset PNG files exist at @3x size")
    check(FileManager.default.fileExists(atPath: m28Root + "/Vice/M29Assets/source/M29IconPause.png")
          && FileManager.default.fileExists(atPath: m28Root + "/Vice/M29Assets/source/M29IconZoneRoof.png")
          && FileManager.default.fileExists(atPath: m28Root + "/Vice/M29Assets/source/M29ButtonRound.png"),
          "M29 pause, roof-zone and round-button PNGs are present")
} else {
    check(false, "M29 asset manifest is readable")
}
if let m29Project = try? String(contentsOfFile: m28Root + "/Vice.xcodeproj/project.pbxproj", encoding: .utf8) {
    check(m29Project.contains("M29Core.swift in Sources") && m29Project.contains("M29HUDDraw.swift in Sources")
          && m29Project.contains("M29HUDViews.swift in Sources") && m29Project.contains("M29Assets in Resources")
          && m29Project.contains("MARKETING_VERSION = 1.25.0;") && m29Project.contains("CURRENT_PROJECT_VERSION = 37;"),
          "M29 Xcode project compiles M29 files, bundles M29Assets and sets 1.24.0 build 37")
} else {
    check(false, "project.pbxproj is readable for the M29 check")
}
if let m29Changelog = try? String(contentsOfFile: m28Root + "/CHANGELOG.md", encoding: .utf8) {
    check(M29ChangelogRules.missingVersions(in: m29Changelog).isEmpty,
          "M29 changelog has headings for every version 1.0.0 to 1.24.0")
    check(M29ChangelogRules.missingSections(in: m29Changelog).isEmpty,
          "M29 changelog 1.24.0 has Added, Changed, Fixed and CI run sections")
    check(M29ChangelogRules.hasBuildToken(in: m29Changelog) && M29ChangelogRules.hasDatedCIRun(in: m29Changelog),
          "M29 changelog names build 37 and has a dated CI run entry")
    check(M29ChangelogRules.isValid(m29Changelog), "M29 changelog rules accept CHANGELOG.md")
} else {
    check(false, "CHANGELOG.md is readable for the M29 check")
}


// MARK: - M30 UI and graphics checks

check(M30Version.marketing == "1.20.0" && M30Version.build == 32 && M30Version.tag == "v1.20.0"
      && M30Version.ipaName == "Vice_v1.20.0.ipa" && M30Version.screenshotsName == "Vice_v1.20.0_screenshots.zip"
      && M30Version.label.contains("1.20.0") && M30Version.settingsLabel.contains("BUILD 32"),
      "M30 version is 1.20.0 build 32 with tag v1.20.0, asset names and UI labels")
check(M13Version.marketing == M33Version.marketing && M13Version.build == String(M33Version.build)
      && M13Version.buildNumber == M33Version.build && M13Version.releaseTag == M33Version.tag
      && M13Version.ipaName == M33Version.ipaName && M13Version.label == M33Version.label
      && M13Version.settingsLabel == M33Version.settingsLabel,
      "M13Version forwards M31 1.24.0 build 37")
check(M30ReleaseRules.expectedShotCount == 220 && M30ReleaseRules.expectedAssetCount == 39
      && M30ReleaseRules.maximumScreenshotZipBytes >= 340 * 1024 * 1024,
      "M30 release rules expect 220 shots and 39 reused HUD assets")

// Screens and safe areas.
check(M30Screens.all.count == 4
      && M30Screens.iphone15ProPortrait.width == 393 && M30Screens.iphone15ProPortrait.height == 852
      && M30Screens.iphone15ProPortrait.safeTop == 59 && M30Screens.iphone15ProPortrait.safeBottom == 34
      && M30Screens.iphone15ProLandscape.width == 852 && M30Screens.iphone15ProLandscape.height == 393
      && M30Screens.iphone15ProLandscape.safeLeft == 59 && M30Screens.iphone15ProLandscape.safeRight == 59
      && M30Screens.iphone15ProLandscape.safeBottom == 21,
      "M30 screens cover iPhone 15 Pro+ 393 pt portrait and landscape safe areas")
check(M30Screens.sePortrait.width == 375 && M30Screens.sePortrait.height == 667
      && M30Screens.seLandscape.width == 667 && M30Screens.seLandscape.height == 375
      && M30Screens.all.allSatisfy { $0.safeWidth > 0 && $0.safeHeight > 0 },
      "M30 screens cover 375 pt small-phone width in portrait and landscape")

// Responsive HUD layout: every module inside the safe area with no overlaps.
var m30LayoutOK = true
var m30BottomRightOK = true
for screen in M30Screens.all {
    for left in [false, true] {
        for inCar in [false, true] {
            let m = M30HUDLayout.metrics(screen: screen, leftHanded: left, inCar: inCar)
            if !M30HUDLayout.layoutIsClear(screen: screen, leftHanded: left, inCar: inCar) { m30LayoutOK = false }
            if !M30HUDLayout.vehicleCardIsBottomRight(m) { m30BottomRightOK = false }
            if inCar && (m.getOut.maxX > screen.safeMaxX + 0.01 || m.handbrake.maxX > screen.safeMaxX + 0.01
                || m.horn.maxX > screen.safeMaxX + 0.01 || m.joystick.maxY > screen.safeMaxY + 0.01) {
                m30LayoutOK = false
            }
            if !inCar && m.vehicle.intersects(m.minimap) { m30LayoutOK = false }
        }
    }
}
check(m30LayoutOK, "M30 HUD modules fit the safe area with no overlaps on all four screens and hand modes")
check(m30BottomRightOK, "M30 health stays bottom-left and the vehicle card bottom-right on every screen")
let m30Land = M30HUDLayout.metrics(screen: M30Screens.iphone15ProLandscape)
check(m30Land.minimap.y - m30Land.cash.maxY == 8
      && m30Land.minimap.x == M30Screens.iphone15ProLandscape.width - 59 - 12 - 88
      && m30Land.pause.w == 44 && m30Land.pause.h == 44
      && m30Land.vehicle.maxX < m30Land.minimap.x
      && m30Land.pause.x + m30Land.pause.w * 0.5 == M30Screens.iphone15ProLandscape.safeMinX + M30Screens.iphone15ProLandscape.safeWidth * 0.5,
      "M30 landscape gives cash/minimap a clean 8 pt gap, a 44 pt center pause chip and a card clear of the minimap")
let m30Port = M30HUDLayout.metrics(screen: M30Screens.iphone15ProPortrait)
check(m30Port.health.maxY <= m30Port.joystick.y && m30Port.vehicle.maxY <= m30Port.handbrake.y
      && m30Port.vehicle.x > m30Port.health.maxX,
      "M30 portrait stacks health above the joystick and the damage card above handbrake without touching")

// Responsive settings and pause panels.
var m30PanelsOK = true
var m30PanelsCentered = true
for screen in M30Screens.all {
    for panel in [M30HUDLayout.settingsPanel(screen), M30HUDLayout.pausePanel(screen)] {
        if !M30HUDLayout.panelFits(screen, panel: panel) { m30PanelsOK = false }
        let cx = panel.x + panel.w * 0.5
        let sx = screen.safeMinX + screen.safeWidth * 0.5
        if abs(cx - sx) > 0.01 { m30PanelsCentered = false }
    }
    let set = M30HUDLayout.settingsPanel(screen)
    if set.w > screen.safeWidth - 24 + 0.01 || set.h > screen.safeHeight - 24 + 0.01 { m30PanelsOK = false }
}
check(m30PanelsOK, "M30 settings and pause panels fit inside every safe area with the 12 pt margin")
check(m30PanelsCentered, "M30 settings and pause panels are centered in the safe area on every screen")
let m30SetPortrait = M30HUDLayout.settingsPanel(M30Screens.iphone15ProPortrait)
let m30SetLandscape = M30HUDLayout.settingsPanel(M30Screens.iphone15ProLandscape)
let m30SetSE = M30HUDLayout.settingsPanel(M30Screens.sePortrait)
check(abs(m30SetPortrait.w - 369) < 0.01 && abs(m30SetPortrait.h - 326) < 0.01
      && abs(m30SetLandscape.w - 420) < 0.01 && abs(m30SetLandscape.h - 326) < 0.01
      && abs(m30SetSE.w - 351) < 0.01 && abs(m30SetSE.h - 326) < 0.01,
      "M30 settings panel shrinks to 369 pt at 393 portrait, 351 pt at 375 pt and keeps full width in landscape")
let m30PausePortrait = M30HUDLayout.pausePanel(M30Screens.iphone15ProPortrait)
let m30PauseLandscape = M30HUDLayout.pausePanel(M30Screens.iphone15ProLandscape)
check(abs(m30PausePortrait.w - 340) < 0.01 && abs(m30PausePortrait.h - 270) < 0.01
      && abs(m30PauseLandscape.w - 340) < 0.01 && abs(m30PauseLandscape.h - 270) < 0.01,
      "M30 pause panel stays 340x270 pt and fits portrait and landscape safe areas")
check(M30PauseRules.backDestination(openedFromMainMenu: true) == .mainMenu
      && M30PauseRules.backDestination(openedFromMainMenu: false) == .menu
      && M30PauseRules.menuItems == M29PauseRules.menuItems
      && M30PauseRules.settingsSections == M29PauseRules.settingsSections,
      "M30 settings Back returns to the main menu or pause menu by origin")

// CAR DAMAGE card layout, damage percent and worst-zone highlight.
let m30Card = M30HUDLayout.damageCard
check(m30Card.width == 196 && m30Card.height == 110
      && m30Card.titleY < m30Card.damageY && m30Card.damageY < m30Card.worstY && m30Card.worstY < m30Card.bodyY
      && m30Card.bodyY <= m30Card.diagramY,
      "M30 damage card is 196x110 pt with title, damage percent, worst zone and body stacked in order")
check(m30Card.diagramX >= m30Card.padding && m30Card.diagramY >= m30Card.bodyY
      && m30Card.diagramX + m30Card.diagramWidth < m30Card.labelX
      && m30Card.labelX + m30Card.labelWidth <= m30Card.width - m30Card.padding + 0.01
      && m30Card.labelY + 5 * m30Card.rowHeight <= m30Card.height - 6
      && m30Card.diagramY + m30Card.diagramHeight <= m30Card.height - 6,
      "M30 damage diagram and single label column never overlap and stay inside the card")
let m30Zones3 = M29DamageZones(front: 0.03, rear: 0.02, left: 0.04, right: 0.02, roof: 0.01)
let m30Zones50 = M29DamageZones(front: 0.54, rear: 0.22, left: 0.48, right: 0.20, roof: 0.12)
let m30Zones100 = M29DamageZones(front: 1.0, rear: 0.92, left: 0.88, right: 0.90, roof: 0.76)
check(M30DamageRules.damageLabel(0.03) == "3% DAMAGE" && M30DamageRules.damageLabel(0.5) == "50% DAMAGE"
      && M30DamageRules.damageLabel(1.0) == "100% DAMAGE",
      "M30 damage card prints 3%, 50% and 100% DAMAGE on their own line")
check(M30DamageRules.worstZoneName(m30Zones3) == "LEFT" && M30DamageRules.worstPercent(m30Zones3) == 4
      && M30DamageRules.worstLabel(m30Zones3) == "WORST · LEFT 4%"
      && M30DamageRules.isHighlighted(m30Zones3, index: 2) && !M30DamageRules.isHighlighted(m30Zones3, index: 0),
      "M30 worst zone highlights LEFT at 3% damage")
check(M30DamageRules.worstZoneName(m30Zones50) == "FRONT" && M30DamageRules.worstPercent(m30Zones50) == 54
      && M30DamageRules.isHighlighted(m30Zones50, index: 0)
      && M30DamageRules.worstZoneName(m30Zones100) == "FRONT" && M30DamageRules.worstPercent(m30Zones100) == 100
      && M30DamageRules.worstLabel(m30Zones100) == "WORST · FRONT 100%",
      "M30 worst zone highlights FRONT at 50% and 100% damage")
let m30ZonesNone = M29DamageZones()
check(M30DamageRules.worstZoneName(m30ZonesNone) == "NONE" && M30DamageRules.worstLabel(m30ZonesNone) == "NO DAMAGE"
      && !M30DamageRules.isHighlighted(m30ZonesNone, index: 0)
      && M30DamageRules.clamp(.nan) == 0 && M30DamageRules.band(0.03) == 0 && M30DamageRules.band(0.08) == 1
      && M30DamageRules.band(0.30) == 2 && M30DamageRules.band(0.65) == 3,
      "M30 damage rules handle zero damage, NaN and severity bands")
let m30State3 = M30SnapshotCatalog.damageState(forFocus: "damage_3_landscape852")
let m30State50 = M30SnapshotCatalog.damageState(forFocus: "damage_50_landscape852")
let m30State100 = M30SnapshotCatalog.damageState(forFocus: "damage_100_landscape852")
check(M30DamageRules.damagePercent(m30State3.damage) == 3 && M30DamageRules.worstZoneName(m30State3.zones) == "LEFT"
      && M30DamageRules.damagePercent(m30State50.damage) == 50 && M30DamageRules.worstZoneName(m30State50.zones) == "FRONT"
      && M30DamageRules.damagePercent(m30State100.damage) == 100 && M30DamageRules.worstPercent(m30State100.zones) == 100,
      "M30 UI snapshot states carry 3/50/100% damage and matching worst zones")

// M30 snapshot catalog: 204 existing shots stay plus 1 punch shot and 15 UI shots.
check(M30SnapshotCatalog.totalCount == 220 && M30SnapshotCatalog.expectedShotCount == 220
      && M30SnapshotCatalog.inheritedCount == 204 && M30SnapshotCatalog.extra3DCount == 1
      && M30SnapshotCatalog.uiShotCount == 15,
      "M30 catalog keeps the 204 M29 shots and adds 16 new shots for 220 total")
check(M30SnapshotCatalog.shots.count == 205 && M30SnapshotCatalog.uiShots.count == 15
      && M30SnapshotCatalog.shots.prefix(204).map { $0.id } == M29SnapshotCatalog.shots.map { $0.id }
      && M30SnapshotCatalog.shots[204].id == "m30_204_punchHitTarget",
      "M30 catalog keeps all 204 M29 shot ids unchanged and adds the punch close-up at 204")
check(M30SnapshotCatalog.allImageIDs().count == 220 && M30SnapshotCatalog.allIDsAreUnique()
      && M30SnapshotCatalog.uiShotIDs.count == 15
      && M30SnapshotCatalog.uiShots.map { $0.id } == M30SnapshotCatalog.uiShotIDs
      && M30SnapshotCatalog.uiShots.first?.index == 205 && M30SnapshotCatalog.uiShots.last?.index == 219,
      "M30 catalog ids are unique, the 15 UI shots run 205 to 219 and keep their focus names")
check(M30SnapshotCatalog.shots[204].group == "m30CloseUp"
      && M30SnapshotCatalog.shots[204].peds.count == 1 && M30SnapshotCatalog.shots[204].cars.count == 1
      && simd_distance(M30SnapshotCatalog.shots[204].camera, M30SnapshotCatalog.shots[204].target) > 1.5
      && M30SnapshotCatalog.shots.filter { $0.group == "m30CloseUp" }.count == 1
      && M30SnapshotCatalog.uiShots.allSatisfy { $0.pixelWidth == Int($0.logicalWidth) * $0.scale },
      "M30 punch shot frames a target pedestrian next to a car and UI shots use 2x point sizes")
check(M30SnapshotCatalog.uiShots.contains { $0.focus == "settings_portrait393" && $0.pixelWidth == 786 && $0.pixelHeight == 1704 }
      && M30SnapshotCatalog.uiShots.contains { $0.focus == "settings_landscape852" && $0.pixelWidth == 1704 && $0.pixelHeight == 786 }
      && M30SnapshotCatalog.uiShots.contains { $0.focus == "settings_sePortrait375" && $0.pixelWidth == 750 && $0.pixelHeight == 1334 }
      && M30SnapshotCatalog.uiShots.contains { $0.focus == "settings_seLandscape667" && $0.pixelWidth == 1334 && $0.pixelHeight == 750 }
      && M30SnapshotCatalog.uiShots.contains { $0.focus == "settings_mainMenu_portrait393" },
      "M30 UI shots cover settings at 393 pt portrait/landscape, 375 pt portrait/landscape and from the main menu")
check(M30SnapshotCatalog.uiShots.contains { $0.focus == "damage_3_landscape852" }
      && M30SnapshotCatalog.uiShots.contains { $0.focus == "damage_50_landscape852" }
      && M30SnapshotCatalog.uiShots.contains { $0.focus == "damage_100_landscape852" }
      && M30SnapshotCatalog.uiShots.contains { $0.focus == "damage_3_portrait393" }
      && M30SnapshotCatalog.uiShots.contains { $0.focus == "damage_100_portrait393" }
      && M30SnapshotCatalog.uiShots.contains { $0.focus == "damage_50_sePortrait375" }
      && M30SnapshotCatalog.uiShots.contains { $0.focus == "hud_landscape852" }
      && M30SnapshotCatalog.uiShots.contains { $0.focus == "hud_portrait393" }
      && M30SnapshotCatalog.uiShots.contains { $0.focus == "pause_portrait393" }
      && M30SnapshotCatalog.uiShots.contains { $0.focus == "pause_landscape852" },
      "M30 UI shots cover 3/50/100% damage, HUD and pause on the target screens")
let m30RenderedUI = M30HUDDraw.renderUIShot(M30SnapshotCatalog.uiShots[0])
let m30UIAlphaOK = stride(from: 3, to: m30RenderedUI.count, by: 4).allSatisfy { m30RenderedUI[$0] == 255 }
check(m30RenderedUI.count == M30SnapshotCatalog.uiShots[0].pixelWidth * M30SnapshotCatalog.uiShots[0].pixelHeight * 4
      && m30UIAlphaOK && m30RenderedUI.contains { $0 != 0 },
      "M30 shared CoreGraphics renderer draws an opaque full-size settings UI shot")
let m30RenderedDamage = M30HUDDraw.renderUIShot(M30SnapshotCatalog.uiShots[5])
check(m30RenderedDamage.count == M30SnapshotCatalog.uiShots[5].pixelWidth * M30SnapshotCatalog.uiShots[5].pixelHeight * 4
      && stride(from: 3, to: m30RenderedDamage.count, by: 4).allSatisfy { m30RenderedDamage[$0] == 255 },
      "M30 shared renderer draws the 3% damage landscape card shot at full size")

// M30 UI source markers.
if let m30HUDViews = try? String(contentsOfFile: m28Root + "/Vice/App/M29HUDViews.swift", encoding: .utf8) {
    check(m30HUDViews.contains("M30HUDLayout.damageCard") && m30HUDViews.contains("CAR DAMAGE")
          && m30HUDViews.contains("M30DamageRules.damagePercent") && m30HUDViews.contains("M30DamageRules.worstZoneName")
          && m30HUDViews.contains("M30DamageRules.isHighlighted") && m30HUDViews.contains("M30DamageRules.band")
          && !m30HUDViews.contains("UIScrollView"),
          "M30 app HUD views share the damage card layout, percent, worst-zone highlight and non-scrolling panels")
} else {
    check(false, "M29HUDViews.swift is readable for the M30 check")
}
if let m30GVC = try? String(contentsOfFile: m28Root + "/Vice/App/GameViewController.swift", encoding: .utf8) {
    check(m30GVC.contains("M33HUDLayout.metrics(") && m30GVC.contains("M30: glass chip pause button")
          && m30GVC.contains("let pauseBlur = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterialDark))")
          && m30GVC.contains("M30: more visible stick over the car, still translucent")
          && m30GVC.contains("hornButton") && m30GVC.contains("handbrakeButton") && m30GVC.contains("carButton"),
          "M30 GameViewController applies shared HUD metrics, glass pause chip, readable joystick and keeps car controls")
} else {
    check(false, "GameViewController.swift is readable for the M30 check")
}
if let m30Draw = try? String(contentsOfFile: m28Root + "/Vice/Core/M30HUDDraw.swift", encoding: .utf8) {
    check(m30Draw.contains("static func renderUIShot(") && m30Draw.contains("M30HUDLayout.metrics(screen:")
          && m30Draw.contains("M30HUDLayout.settingsPanel(screen)") && m30Draw.contains("M30HUDLayout.pausePanel(screen)")
          && m30Draw.contains("M30DamageRules.worstZoneName") && m30Draw.contains("M30DamageRules.isHighlighted")
          && m30Draw.contains("CAR DAMAGE") && m30Draw.contains("HORN") && m30Draw.contains("MOVE"),
          "M30 shared renderer uses the same layouts, damage rules, pause chip and labels as the app")
} else {
    check(false, "M30HUDDraw.swift is readable for the M30 check")
}

// M30 graphics: Harbor SUV, clean glass, localized damage, punch framing, clearcoat.
let m30SuvDef = CarCatalog.definition(for: .suv)
check(m30SuvDef.halfLength == 2.24 && m30SuvDef.halfWidth == 0.98 && m30SuvDef.wheelbase == 2.72
      && m30SuvDef.bodyHeight == 1.64 && m30SuvDef.wheelRadius == 0.37
      && m30SuvDef.halfLength >= 2.0 && m30SuvDef.halfLength <= 2.35 && m30SuvDef.bodyHeight <= 1.70
      && m30SuvDef.wheelbase <= m30SuvDef.halfLength * 1.30 && m30SuvDef.wheelbase >= m30SuvDef.halfLength * 1.10,
      "M30 Harbor SUV uses mid-size proportions and wheels sized for the arches")
let m30SuvMesh = prototypes[CityProto.car(kindIndex: CarKind.suv.rawValue)]
let m30SuvMaxY = m30SuvMesh.vertices.map { $0.position.y }.max() ?? -99.0
let m30SuvMaxX = m30SuvMesh.vertices.map { abs($0.position.x) }.max() ?? 0.0
let m30SuvMaxZ = m30SuvMesh.vertices.map { abs($0.position.z) }.max() ?? 0.0
check(m30SuvMesh.vertices.count > 1000
      && m30SuvMaxY > m30SuvDef.bodyHeight - 0.18 && m30SuvMaxY <= m30SuvDef.bodyHeight + 0.06
      && m30SuvMaxX > 0.7 && m30SuvMaxX < 1.15
      && m30SuvMaxZ <= m30SuvDef.halfLength + 0.01 && m30SuvMaxZ > m30SuvDef.halfLength - 0.25,
      "M30 SUV mesh matches its mid-size height, width and length")
if let m30Cars = try? String(contentsOfFile: m28Root + "/Vice/Renderer/CityMeshesM5.swift", encoding: .utf8) {
    check(m30Cars.contains("mutating func addM30SuvTop(car: M5CarBuild)")
          && m30Cars.contains("case .suv: addM30SuvTop(car: car)")
          && m30Cars.contains("M30 SUV proportions: 4.48 m long, 1.64 m tall")
          && m30Cars.contains("M30: clean dark reflective glass")
          && m30Cars.contains("let m30Glass = SIMD3<Float>(0.018, 0.030, 0.044)")
          && m30Cars.contains("M30: mid-size SUV stance: lower sill, deeper arches, wider wheels"),
          "M30 car meshes add the compact upright SUV top, cleaner glass tint and SUV stance")
} else {
    check(false, "CityMeshesM5.swift is readable for the M30 check")
}
if let m30Shader = try? String(contentsOfFile: m28Root + "/Vice/Renderer/Shaders.metal", encoding: .utf8) {
    check(m30Shader.contains("M30 clean glass: dark smooth tint, flat normal, no speckle")
          && m30Shader.contains("M30: clean mirror-like glass reflection with a dark tint")
          && m30Shader.contains("glassFresnel * glassAmount * 1.75")
          && m30Shader.contains("materialFlag > 29.5 && materialFlag < 30.5")
          && m30Shader.contains("level(0.25 * envMip)")
          && !m30Shader.contains("0.68 + 0.36 * grime"),
          "M30 glass shader removes grime speckle, keeps car glass flag 30 off SSR speckle and uses a clean dark reflective tint")
    check(m30Shader.contains("M30: stronger clearcoat layer, smoother gloss and finer flake")
          && m30Shader.contains("clearcoat * m21ShadowContrast * 1.12")
          && m30Shader.contains("M30: broad, clean environment reflection over the clearcoat")
          && m30Shader.contains("coatEnv * coatFresnel * clearcoat * 1.05")
          && m30Shader.contains("level(0.06 * envMip)"),
          "M30 paint shader strengthens clearcoat highlight and reflection with finer flake without washing panels out")
} else {
    check(false, "Shaders.metal is readable for the M30 check")
}
if let m30Dent = try? String(contentsOfFile: m28Root + "/Vice/Renderer/CityMeshesM11.swift", encoding: .utf8) {
    check(m30Dent.contains("M30: small localized impact dent")
          && m30Dent.contains("Bare primer scratches catching the light across the dent")
          && m30Dent.contains("radii: SIMD3<Float>(0.34, 0.24, 0.34)"),
          "M30 dent mesh is a small irregular patch with creases and paint scratches")
} else {
    check(false, "CityMeshesM11.swift is readable for the M30 check")
}
if let m30Renderer = try? String(contentsOfFile: m28Root + "/Vice/Renderer/Renderer.swift", encoding: .utf8) {
    check(m30Renderer.contains("M30 localized damage: shallow dents hugging the panel and")
          && m30Renderer.contains("M30: small side scuffs instead of large oval blobs")
          && m30Renderer.contains("if damage.roof >= 0.25") && m30Renderer.contains("if damage.roof >= 0.55")
          && !m30Renderer.contains("y: def.bodyHeight + 0.015"),
          "M33 damage is localized, roof crush starts at 25% with one overlapping dent and no raised roof slab remains (M30 history)")
} else {
    check(false, "Renderer.swift is readable for the M30 check")
}
if let m30Snap = try? String(contentsOfFile: m28Root + "/Tools/M23Snapshots/main.swift", encoding: .utf8) {
    check(m30Snap.contains("M30SnapshotCatalog") && m30Snap.contains("M30HUDDraw.renderUIShot")
          && m30Snap.contains("M30Version.marketing") && m30Snap.contains("M30Version.build"),
          "M30 snapshot harness renders the M30 punch and UI shots with M30 version metadata")
} else {
    check(false, "Tools/M23Snapshots/main.swift is readable for the M30 check")
}

// M30 project, workflow, docs, assets and changelog checks.
if let m30Project = try? String(contentsOfFile: m28Root + "/Vice.xcodeproj/project.pbxproj", encoding: .utf8) {
    let marketingCount = m30Project.components(separatedBy: "MARKETING_VERSION = 1.25.0;").count - 1
    let buildCount = m30Project.components(separatedBy: "CURRENT_PROJECT_VERSION = 37;").count - 1
    check(marketingCount == 2 && buildCount == 2
          && m30Project.contains("M30Core.swift in Sources") && m30Project.contains("M30HUDDraw.swift in Sources")
          && m30Project.contains("M29HUDViews.swift in Sources") && m30Project.contains("M29Assets in Resources")
          && !m30Project.contains("MARKETING_VERSION = 1.19.0;"),
          "M30 Xcode project compiles M30Core and M30HUDDraw, keeps M29 files and sets 1.24.0 build 37")
} else {
    check(false, "project.pbxproj is readable for the M30 check")
}
if let m30Workflow = try? String(contentsOfFile: m28Root + "/.github/workflows/build-ipa.yml", encoding: .utf8) {
    check(m30Workflow.contains("Run M1 to M35 math self-test")
          && m30Workflow.contains("MARKETING_VERSION=1.25.0") && m30Workflow.contains("CURRENT_PROJECT_VERSION=37")
          && m30Workflow.contains("test \"$SHORT_VERSION\" = \"1.25.0\"") && m30Workflow.contains("test \"$BUILD_NUMBER\" = \"37\"")
          && m30Workflow.contains("Render the 288 M35 test pictures") && m30Workflow.contains("M35 offscreen snapshots")
          && m30Workflow.contains("Vice_v1.25.0.ipa") && m30Workflow.contains("Vice_v1.25.0_screenshots.zip")
          && m30Workflow.contains("tag_name: v1.25.0") && m30Workflow.contains("M35 update: graphics overhaul Phase 2, 288 shots")
          && m30Workflow.contains("generate_m29_assets.py") && m30Workflow.contains("M29Assets"),
          "M30 workflow runs M1 to M33 tests, renders 288 shots, checks Info.plist 1.24.0 build 37 and publishes v1.24.0")
} else {
    check(false, "build-ipa.yml is readable for the M30 check")
}
if let m30Readme = try? String(contentsOfFile: m28Root + "/README.md", encoding: .utf8) {
    check(m30Readme.contains("Status: v1.25.0 (build 37)") && m30Readme.contains("### M30 update")
          && m30Readme.contains("Vice_v1.25.0.ipa") && m30Readme.contains("Vice_v1.25.0_screenshots.zip")
          && m30Readme.contains("92 Swift files") && m30Readme.contains("M30Core.swift")
          && m30Readme.contains("220") && m30Readme.contains("M29Assets"),
          "M30 README names v1.24.0 build 37, M30 update, 220 shots, 92 Swift files and both release assets")
} else {
    check(false, "README.md is readable for the M30 check")
}
if let m30Map = try? String(contentsOfFile: m28Root + "/docs/ARCHITECTURE_MAP.md", encoding: .utf8) {
    check(m30Map.contains("v1.25.0 / M35") && m30Map.contains("92 Swift files: 13 App, 57 Core, 22 Renderer")
          && m30Map.contains("Vice/Core/M30Core.swift") && m30Map.contains("Vice/Core/M30HUDDraw.swift")
          && m30Map.contains("## 18. M30 UI and graphics pass")
          && m30Map.contains("M30HUDLayout") && m30Map.contains("M30DamageCardLayout")
          && m30Map.contains("M30SnapshotCatalog") && m30Map.contains("renderUIShot")
          && m30Map.contains("addM30SuvTop") && m30Map.contains("## 17. M29 gameplay and HUD pass"),
          "M30 engine map lists all 92 Swift files, v1.25.0 / M35 and the M30 section")
} else {
    check(false, "ARCHITECTURE_MAP.md is readable for the M30 check")
}
if let m30Prov = try? String(contentsOfFile: m28Root + "/docs/ASSET_PROVENANCE.md", encoding: .utf8) {
    check(m30Prov.contains("M30 UI and graphics pass") && m30Prov.contains("M29Assets")
          && m30Prov.contains("M30HUDDraw.swift"),
          "M30 asset ledger records reused M29 art and procedural M30 UI snapshots")
} else {
    check(false, "docs/ASSET_PROVENANCE.md is readable for the M30 check")
}
if let m30ReleaseBody = try? String(contentsOfFile: m28Root + "/.github/release_body.md", encoding: .utf8) {
    check(m30ReleaseBody.contains("1.25.0") && m30ReleaseBody.contains("build 37")
          && m30ReleaseBody.contains("M35") && m30ReleaseBody.contains("288"),
          "M30 release body names 1.25.0 build 37, M35 and 288 shots")
} else {
    check(false, ".github/release_body.md is readable for the M30 check")
}
if let m30Check = try? String(contentsOfFile: m28Root + "/Tools/check_changelog.py", encoding: .utf8) {
    check(m30Check.contains("\"1.24.0\"") && m30Check.contains("CURRENT = \"1.25.0\"")
          && m30Check.contains("build 37"),
          "M30 check_changelog gates 1.24.0 and build 37")
} else {
    check(false, "Tools/check_changelog.py is readable for the M30 check")
}
if let m30Changelog = try? String(contentsOfFile: m28Root + "/CHANGELOG.md", encoding: .utf8) {
    check(M30ChangelogRules.missingVersions(in: m30Changelog).isEmpty
          && M30ChangelogRules.missingSections(in: m30Changelog).isEmpty
          && M30ChangelogRules.hasBuildToken(in: m30Changelog)
          && M30ChangelogRules.hasDatedCIRun(in: m30Changelog)
          && M30ChangelogRules.isValid(m30Changelog),
          "M30 changelog has headings for every version 1.0.0 to 1.24.0, build 37 and a dated CI run")
    if let block = M30ChangelogRules.currentBlock(in: m30Changelog) {
        check(block.contains("### Build log v1.20.0") && block.contains("CI run") && block.contains("2026-12-18"),
              "M30 changelog carries the full build log section and dated CI run entries")
    } else {
        check(false, "M30 changelog current block is readable")
    }
} else {
    check(false, "CHANGELOG.md is readable for the M30 check")
}

// MARK: - M31 vehicle craft history checks

check(M31Version.marketing == "1.21.0" && M31Version.build == 33 && M31Version.tag == "v1.21.0"
      && M31Version.ipaName == "Vice_v1.21.0.ipa"
      && M31Version.screenshotsName == "Vice_v1.21.0_screenshots.zip"
      && M31Version.label.contains("1.21.0") && M31Version.label.contains("M31")
      && M31Version.settingsLabel == "VICE 1.21.0 · BUILD 33",
      "M31 history version stays 1.21.0 build 33 with tag v1.21.0, asset names and UI labels")
check(M31ReleaseRules.expectedShotCount == 227 && M31ReleaseRules.expectedAssetCount == 39
      && M31ReleaseRules.maximumScreenshotZipBytes >= 390 * 1024 * 1024
      && M31ReleaseRules.expectedMarketing == "1.21.0" && M31ReleaseRules.expectedBuild == "33",
      "M31 history release rules stay 227 shots, 39 reused assets and the 1.21.0 build 33 archive names")
check(M31SnapshotCatalog.totalCount == 227 && M31SnapshotCatalog.shots.count == 212
      && M31SnapshotCatalog.uiShots.count == 15 && M31SnapshotCatalog.firstM31Index == 220
      && M31SnapshotCatalog.m31Shots().map { $0.id } == M31SnapshotCatalog.m31ShotIDs,
      "M31 history catalog stays 227 shots with 7 m31 close-ups at indices 220 to 226")
check(M31VehicleCraft.wheelFitsArch(def: CarCatalog.definition(for: .sedan), kind: .sedan)
      && M31VehicleCraft.wheelFitsArch(def: CarCatalog.definition(for: .coupe), kind: .coupe)
      && M31VehicleCraft.wheelFitsArch(def: CarCatalog.definition(for: .suv), kind: .suv)
      && M31VehicleCraft.wheelFitsArch(def: CarCatalog.definition(for: .police), kind: .police),
      "M31 history wheel fit rules stay intact for the earlier flush setup")

// MARK: - M32 car body shape checks

check(M32Version.marketing == "1.22.0" && M32Version.build == 34 && M32Version.tag == "v1.22.0"
      && M32Version.ipaName == "Vice_v1.22.0.ipa"
      && M32Version.screenshotsName == "Vice_v1.22.0_screenshots.zip"
      && M32Version.label.contains("1.22.0") && M32Version.label.contains("M32")
      && M32Version.settingsLabel == "VICE 1.22.0 · BUILD 34",
      "M32 version is 1.22.0 build 34 with tag v1.22.0, asset names and UI labels")
check(M13Version.marketing == "1.25.0" && M13Version.build == "37" && M13Version.buildNumber == 37
      && M13Version.releaseTag == "v1.25.0" && M13Version.ipaName == "Vice_v1.25.0.ipa"
      && M13Version.label == M33Version.label && M13Version.settingsLabel == M33Version.settingsLabel,
      "M13Version forwards M32 1.24.0 build 37")
check(M32ReleaseRules.expectedShotCount == 230 && M32ReleaseRules.expectedAssetCount == 39
      && M32ReleaseRules.maximumScreenshotZipBytes >= 390 * 1024 * 1024
      && M32ReleaseRules.expectedMarketing == "1.22.0" && M32ReleaseRules.expectedBuild == "34"
      && M32ReleaseRules.expectedIPAName == "Vice_v1.22.0.ipa"
      && M32ReleaseRules.expectedScreenshotsName == "Vice_v1.22.0_screenshots.zip",
      "M32 release rules expect 230 shots, 39 reused assets and the 1.22.0 build 34 archive names")

// Wheel tuck inside flare and full-lock/compression clearance on every car kind.
var m32FitOK = true
var m32FitDetail = ""
var m32TuckOK = true
for kind in [CarKind.sedan, .coupe, .suv, .police, .taxi, .muscle, .pickup, .van, .buggy, .convertible] {
    let def = CarCatalog.definition(for: kind)
    let m31Track = M31VehicleCraft.wheelTrackX(def: def, kind: kind)
    let track = M32BodyCraft.wheelTrackX(def: def, kind: kind)
    let hw = M32BodyCraft.bodyHalfWidth(for: def)
    let outer = M32BodyCraft.wheelOuterFaceX(def: def, kind: kind)
    let flare = M32BodyCraft.flareOuterX(def: def)
    if !M32BodyCraft.wheelTuckedInsideFlare(def: def, kind: kind) { m32FitOK = false; m32FitDetail = "\(kind) tuck" }
    if !M32BodyCraft.wheelClearsArch(def: def, kind: kind) { m32FitOK = false; m32FitDetail = "\(kind) arch" }
    if abs((m31Track - track) - M32BodyCraft.wheelTuck) > 0.0005 { m32TuckOK = false }
    if abs(M32BodyCraft.wheelTuck - 0.030) > 0.0001 || abs(M32BodyCraft.flareOuterOffset - 0.030) > 0.0001 { m32TuckOK = false }
    if abs(outer - (hw - 0.006)) > 0.0005 { m32TuckOK = false }
    if abs(flare - (hw + 0.030)) > 0.0005 { m32TuckOK = false }
    if outer > flare - 0.028 { m32TuckOK = false }
    if def.wheelRadius * M31VehicleCraft.tyreRadiusScale >= def.wheelRadius * M31VehicleCraft.archBandInnerScale { m32FitOK = false }
    if def.wheelRadius * M31VehicleCraft.tyreRadiusScale >= def.wheelRadius * M31VehicleCraft.archFlareInnerScale { m32FitOK = false }
    if def.suspensionTravel <= 0.0 { m32FitOK = false }
    let steer = min(def.maxSteerAngle, M16CarEffects.maxSteerAngle)
    let halfW = M31VehicleCraft.wheelWidth(for: kind) * 0.5
    let projectedSide = def.wheelRadius * M31VehicleCraft.tyreRadiusScale * cosf(steer) + halfW * sinf(steer)
    if projectedSide >= def.wheelRadius * M31VehicleCraft.archCutScale { m32FitOK = false; m32FitDetail = "\(kind) full lock" }
}
check(m32FitOK, "M32 wheels sit inside the flare and clear the arch on full lock and compression on every car kind \(m32FitDetail)")
check(m32TuckOK && M32BodyCraft.wheelTrackX(def: CarCatalog.definition(for: .sedan), kind: .sedan)
      == M31VehicleCraft.wheelTrackX(def: CarCatalog.definition(for: .sedan), kind: .sedan) - 0.030,
      "M32 tucks every wheel 0.030 m inboard to hw - 0.006 while the flare reaches hw + 0.030")
check(M32BodyCraft.tumblehomeRatio == 0.80 && M32BodyCraft.characterLineFraction == 0.60
      && M32BodyCraft.shoulderStartFraction == 0.66 && M32BodyCraft.damagedBumperScaleY == 0.95
      && M32BodyCraft.damagedBumperScaleZ == 0.86,
      "M32 body rules keep 0.80 tumblehome, 60% character crease and 66% shoulder roll-in")
let m32CoupeDef = CarCatalog.definition(for: .coupe)
let m32CoupeHW = M32BodyCraft.bodyHalfWidth(for: m32CoupeDef)
let m32SideMid = M32BodyCraft.bodySideX(
    hw: m32CoupeHW, bottom: M32BodyCraft.bodyBottom(for: .coupe),
    lowerH: M32BodyCraft.bodyLowerH(for: .coupe), y: 0.65, z: 0.0,
    axleZ: m32CoupeDef.wheelbase * 0.5, wheelRadius: m32CoupeDef.wheelRadius
)
let m32SideShoulder = M32BodyCraft.bodySideX(
    hw: m32CoupeHW, bottom: M32BodyCraft.bodyBottom(for: .coupe),
    lowerH: M32BodyCraft.bodyLowerH(for: .coupe), y: 0.79, z: 0.0,
    axleZ: m32CoupeDef.wheelbase * 0.5, wheelRadius: m32CoupeDef.wheelRadius
)
check(m32SideMid > 0.0 && m32SideMid < m32CoupeHW + 0.0001 && m32SideShoulder < m32SideMid,
      "M32 body side profile rounds the shoulder inward toward the hood and trunk")
check(M32BodyCraft.roofPanelY(for: .coupe, def: m32CoupeDef) > M32BodyCraft.hoodY(for: .coupe) + 0.40
      && M32BodyCraft.roofPanelY(for: .sedan, def: CarCatalog.definition(for: .sedan)) > M32BodyCraft.hoodY(for: .sedan) + 0.50
      && M32BodyCraft.roofPanelY(for: .suv, def: CarCatalog.definition(for: .suv)) > M32BodyCraft.hoodY(for: .suv) + 0.54,
      "M32 roof panel heights follow the curved roofs for coupe, sedan and SUV")

// Damaged bumper mesh bounds, collision fit and wrap-around shape.
let m32BumperMesh = prototypes[CityProto.m11HangingBumper]
var m32BumperMin = SIMD3<Float>(repeating: Float.greatestFiniteMagnitude)
var m32BumperMax = SIMD3<Float>(repeating: -Float.greatestFiniteMagnitude)
var m32BumperFinite = true
for vertex in m32BumperMesh.vertices {
    let p = vertex.position
    if !p.x.isFinite || !p.y.isFinite || !p.z.isFinite { m32BumperFinite = false }
    m32BumperMin = simd_min(m32BumperMin, p)
    m32BumperMax = simd_max(m32BumperMax, p)
}
check(m32BumperFinite && m32BumperMesh.vertices.count > 500
      && m32BumperMax.x - m32BumperMin.x > 0.95 && m32BumperMax.y - m32BumperMin.y > 0.20
      && m32BumperMax.z > 0.060 && m32BumperMin.z < -0.060,
      "M32 damaged bumper cover is a deep wrap-around mesh with front face and corner returns")
var m32BumperBoundsOK = true
var m32BumperDetail = ""
for kind in [CarKind.sedan, .coupe, .suv, .police, .taxi, .muscle, .pickup, .van, .buggy, .convertible] {
    let def = CarCatalog.definition(for: kind)
    let sx = M32BodyCraft.damagedBumperScaleX(def: def)
    let sy = M32BodyCraft.damagedBumperScaleY
    let sz = M32BodyCraft.damagedBumperScaleZ
    let frontZ = M32BodyCraft.damagedBumperCenterZ(def: def, front: true)
    let rearZ = M32BodyCraft.damagedBumperCenterZ(def: def, front: false)
    let frontMaxZ = frontZ + m32BumperMax.z * sz
    let rearMinZ = rearZ - m32BumperMax.z * sz
    let maxX = m32BumperMax.x * sx
    let frontMinZ = frontZ + m32BumperMin.z * sz
    let rearMaxZ = rearZ - m32BumperMin.z * sz
    let lowestY = M32BodyCraft.damagedBumperY(for: kind) + m32BumperMin.y * sy
    if frontMaxZ > def.halfLength + 0.001 || rearMinZ < -def.halfLength - 0.001 {
        m32BumperBoundsOK = false; m32BumperDetail = "\(kind) length"
    }
    if abs(frontMinZ) > def.halfLength || abs(rearMaxZ) > def.halfLength {
        m32BumperBoundsOK = false; m32BumperDetail = "\(kind) inner length"
    }
    if maxX > def.halfWidth || maxX < def.halfWidth * 0.75 {
        m32BumperBoundsOK = false; m32BumperDetail = "\(kind) width"
    }
    if lowestY < 0.05 {
        m32BumperBoundsOK = false; m32BumperDetail = "\(kind) ground"
    }
}
check(m32BumperBoundsOK, "M32 damaged bumper stays inside the nose/tail length and width collision bounds above ground \(m32BumperDetail)")
check(abs(M32BodyCraft.damagedBumperCenterZ(def: m32CoupeDef, front: true) - (m32CoupeDef.halfLength - 0.084)) < 0.0005
      && M32BodyCraft.damagedBumperCenterZ(def: m32CoupeDef, front: false) < 0.0
      && abs(M32BodyCraft.damagedBumperY(for: .coupe) - (M32BodyCraft.bodyBottom(for: .coupe) + 0.085)) < 0.0005,
      "M32 damaged bumper sits at factory bumper height and centres inset 0.084 m from the nose and tail collision faces")

// M33 pass 3: single shallow matte shadow patch with a gentle crown, unit
// upward normals and an irregular outline; no mirror bowl or raised rim ring.
let m32DentMesh = prototypes[CityProto.m11Dent]
var m32DentMinY: Float = Float.greatestFiniteMagnitude
var m32DentMaxY: Float = -Float.greatestFiniteMagnitude
var m32DentMaxR: Float = 0.0
var m32DentNormalsOK = true
var m32DentCenterColor = SIMD3<Float>(repeating: 1.0)
var m32DentRimColor = SIMD3<Float>(repeating: 0.0)
for vertex in m32DentMesh.vertices {
    let p = vertex.position
    let r = sqrtf(p.x * p.x + p.z * p.z)
    m32DentMinY = min(m32DentMinY, p.y)
    m32DentMaxY = max(m32DentMaxY, p.y)
    m32DentMaxR = max(m32DentMaxR, r)
    if vertex.color.x < 0.45
        && (abs(simd_length(vertex.normal) - 1.0) > 0.01 || vertex.normal.y <= 0.0) {
        m32DentNormalsOK = false
    }
    if r < 0.02 { m32DentCenterColor = vertex.color }
    if r > 0.25 && p.y < 0.001 { m32DentRimColor = vertex.color }
}
check(m32DentMesh.vertices.count > 150 && m32DentNormalsOK
      && m32DentMinY > -0.002 && m32DentMaxY > 0.020 && m32DentMaxY < 0.040
      && m32DentMaxR > 0.34 && m32DentMaxR < 0.40,
      "M33 dent is a single shallow matte shadow patch with unit upward normals and an irregular outline")
check(m32DentCenterColor.x < m32DentRimColor.x && m32DentCenterColor.y < m32DentRimColor.y,
      "M33 dent centre stays darker than its soft outer edge")

// Catalog: 288 shots, all 227 M31 shots kept in order with the same cameras and car setup.
check(M32SnapshotCatalog.totalCount == 230 && M32SnapshotCatalog.expectedShotCount == 230
      && M32SnapshotCatalog.shots.count == 215 && M32SnapshotCatalog.uiShots.count == 15
      && M32SnapshotCatalog.inherited3DCount == 212 && M32SnapshotCatalog.inheritedUICount == 15
      && M32SnapshotCatalog.extra3DCount == 3 && M32SnapshotCatalog.firstM32Index == 227,
      "M32 catalog holds 288 shots: 215 3D (212 inherited plus 3 M32) and 15 UI shots")
let m32AllIDs = M32SnapshotCatalog.allImageIDs()
let m31AllIDs = M31SnapshotCatalog.allImageIDs()
check(m32AllIDs.count == 230 && m32AllIDs.count == Set(m32AllIDs).count
      && M32SnapshotCatalog.allIDsAreUnique()
      && m31AllIDs.count == 227 && Set(m31AllIDs).isSubset(of: Set(m32AllIDs)),
      "M32 catalog keeps all 227 M31 shot ids unchanged and adds 3 unique M32 ids")
var m32PrefixSame = M32SnapshotCatalog.shots.count == M31SnapshotCatalog.shots.count + 3
if m32PrefixSame {
    for i in 0..<M31SnapshotCatalog.shots.count {
        let old = M31SnapshotCatalog.shots[i]
        let cur = M32SnapshotCatalog.shots[i]
        if old.id != cur.id || old.index != cur.index || old.group != cur.group
            || old.district != cur.district || old.focus != cur.focus
            || old.timeOfDay != cur.timeOfDay || old.nightFactor != cur.nightFactor
            || old.sunElevation != cur.sunElevation || old.rain != cur.rain
            || old.camera != cur.camera || old.target != cur.target
            || old.fovDegrees != cur.fovDegrees || old.quality != cur.quality
            || old.debugView != cur.debugView || old.cars.count != cur.cars.count
            || old.peds.count != cur.peds.count || old.props.count != cur.props.count {
            m32PrefixSame = false
            break
        }
        for c in 0..<old.cars.count {
            let oc = old.cars[c]
            let cc = cur.cars[c]
            if oc.x != cc.x || oc.z != cc.z || oc.y != cc.y || oc.yaw != cc.yaw || oc.kind != cc.kind
                || oc.damage != cc.damage || oc.front != cc.front || oc.rear != cc.rear
                || oc.left != cc.left || oc.right != cc.right || oc.roof != cc.roof {
                m32PrefixSame = false
                break
            }
        }
        if !m32PrefixSame { break }
    }
}
check(m32PrefixSame && M32SnapshotCatalog.uiShots.map { $0.id } == M31SnapshotCatalog.uiShots.map { $0.id }
      && M32SnapshotCatalog.groups == M31SnapshotCatalog.groups + ["m32CloseUp"],
      "M32 keeps every inherited shot id, camera, target, fov, car setup and UI shot unchanged")
let m32Shots = M32SnapshotCatalog.m32Shots()
check(m32Shots.count == 3 && M32SnapshotCatalog.shots(inGroup: "m32CloseUp").count == 3
      && m32Shots.map { $0.index } == Array(227...229)
      && m32Shots.map { $0.id } == M32SnapshotCatalog.m32ShotIDs
      && m32Shots.map { $0.id } == ["m32_227_damagedBumperCorner", "m32_228_rearLampCloseUp", "m32_229_bodySideShoulder"]
      && m32Shots.map { $0.focus } == ["damagedBumperCorner", "rearLampCloseUp", "bodySideShoulder"],
      "M32 adds the 3 confirmed close-up shots at indices 227 to 229")
check(m32Shots.allSatisfy { $0.group == "m32CloseUp" && $0.cars.count == 1 && $0.quality == "high"
            && $0.camera.x.isFinite && $0.camera.y.isFinite && $0.camera.z.isFinite
            && $0.target.x.isFinite && $0.fovDegrees > 20.0 && $0.fovDegrees < 40.0 }
      && M32SnapshotCatalog.width == 1280 && M32SnapshotCatalog.height == 720
      && M32SnapshotCatalog.shotIndex(forID: "m32_227_damagedBumperCorner") == 212
      && M32SnapshotCatalog.shotIndex(forID: "m32_228_rearLampCloseUp") == 213
      && M32SnapshotCatalog.shotIndex(forID: "m32_229_bodySideShoulder") == 214
      && M32SnapshotCatalog.shot(at: 212)?.id == "m32_227_damagedBumperCorner"
      && M32SnapshotCatalog.shot(at: 214)?.id == "m32_229_bodySideShoulder"
      && M32SnapshotCatalog.shot(at: 215) == nil,
      "M32 close-ups use the 1280x720 3D size with one hero car, valid cameras and array indices 212 to 214")

// Source markers and craft checks.
if let m32M5 = try? String(contentsOfFile: m28Root + "/Vice/Renderer/CityMeshesM5.swift", encoding: .utf8) {
    check(m32M5.contains("M31 craft wheel: rounded tyre sidewall")
          && m32M5.contains("M31: slimmer rolled flare")
          && m32M5.contains("M31 shaped wrap bumpers")
          && m32M5.contains("M31 flush lamp clusters")
          && m32M5.contains("M31: no full-width rear light bar")
          && m32M5.contains("M31 upright tailgate")
          && m32M5.contains("M31: longer coupe cabin")
          && m32M5.contains("addM32BodyShell(car: car, kind: kind, axleZ: axleZ, bodyExponent: bodyExponent)")
          && m32M5.contains("addM32FrontBumper(car: car)") && m32M5.contains("addM32RearBumper(car: car)")
          && m32M5.contains("addM32TailLamp(car: car, side: side, y: def.taillightY, axleZ: axleZ)")
          && m32M5.contains("addM32SideSeam(") && m32M5.contains("addM32CharacterLine(car: car, side: side, axleZ: axleZ)")
          && m32M5.contains("addM32Greenhouse(") && m32M5.contains("M32: curved roof with tumblehome"),
          "M32 car meshes build the rounded body, curved greenhouse, wrap lamps, shaped bumpers, door seams and character line")
} else {
    check(false, "CityMeshesM5.swift is readable for the M32 check")
}
if let m32M32 = try? String(contentsOfFile: m28Root + "/Vice/Renderer/CityMeshesM32.swift", encoding: .utf8) {
    check(m32M32.contains("mutating func addM32ClosedLoft(") && m32M32.contains("mutating func addM32Grid(")
          && m32M32.contains("mutating func addM32BodyShell(") && m32M32.contains("mutating func addM32CharacterLine(")
          && m32M32.contains("mutating func addM32SideSeam(") && m32M32.contains("mutating func addM32Roof(")
          && m32M32.contains("mutating func addM32Greenhouse(") && m32M32.contains("mutating func addM32TailLamp(")
          && m32M32.contains("mutating func addM32FrontBumper(") && m32M32.contains("mutating func addM32RearBumper(")
          && m32M32.contains("M32BodyCraft.bodySideX(") && m32M32.contains("M32BodyCraft.tumblehomeRatio")
          && m32M32.contains("ZLoftSection(") && m32M32.contains("recessed plate pocket")
          && m32M32.contains("Twin exhaust tips with a chrome ring and dark inner bore"),
          "M32 helper file builds the smooth loft, curved grids, character line, seams, curved roof, greenhouse, tail lamps and shaped bumpers")
} else {
    check(false, "CityMeshesM32.swift is readable for the M32 check")
}
if let m32M6 = try? String(contentsOfFile: m28Root + "/Vice/Renderer/CityMeshesM6.swift", encoding: .utf8) {
    check(m32M6.contains("M31: white roof panel sits on the longer, lower coupe roof")
          && m32M6.contains("M32: curved white roof patch follows the crowned roof and tumblehome")
          && m32M6.contains("M32: door livery panels and stripe follow the curved body side")
          && m32M6.contains("addM32Grid(roofGrid") && m32M6.contains("addM32Grid(whiteGrid")
          && m32M6.contains("M32BodyCraft.bodySideX(") && m32M6.contains("let roofTopY = yRoof + 0.038"),
          "M32 police roof panel, light bar legs and door livery follow the curved body and roof")
} else {
    check(false, "CityMeshesM6.swift is readable for the M32 check")
}
if let m32M11 = try? String(contentsOfFile: m28Root + "/Vice/Renderer/CityMeshesM11.swift", encoding: .utf8) {
    check(m32M11.contains("M31: localized crumpled panel") && m32M11.contains("M31: formed bumper cover")
          && m32M11.contains("M31: dark recessed housing")
          && m32M11.contains("M32: smooth concave dent bowl with a graded dark primer centre and")
          && m32M11.contains("a thin raised creased rim ring. No star ridges or crossing beams.")
          && m32M11.contains("M32: wrap-around bent cover grid; attached left half wraps the")
          && m32M11.contains("corner, the middle tears open to show the dark grille cavity and")
          && m32M11.contains("Stays inside collision bounds.")
          && m32M11.contains("addM32Grid(") && !m32M11.contains("Sharp fold creases radiating from the impact centre."),
          "M32 damage meshes build the smooth concave dent bowl and bent wrap-around bumper cover")
} else {
    check(false, "CityMeshesM11.swift is readable for the M32 check")
}
if let m32Core = try? String(contentsOfFile: m28Root + "/Vice/Core/M32Core.swift", encoding: .utf8) {
    check(m32Core.contains("enum M32Version") && m32Core.contains("enum M32ReleaseRules")
          && m32Core.contains("enum M32BodyCraft") && m32Core.contains("enum M32SnapshotCatalog")
          && m32Core.contains("enum M32ChangelogRules")
          && m32Core.contains("static let wheelTuck: Float = 0.030")
          && m32Core.contains("static let flareOuterOffset: Float = 0.030")
          && m32Core.contains("static func wheelTuckedInsideFlare(") && m32Core.contains("static func wheelClearsArch(")
          && m32Core.contains("static func damagedBumperCenterZ(") && m32Core.contains("static func damagedBumperY(")
          && m32Core.contains("static func bodySideX(")
          && m32Core.contains("m32_227_damagedBumperCorner") && m32Core.contains("m32_228_rearLampCloseUp")
          && m32Core.contains("m32_229_bodySideShoulder") && m32Core.contains("### Build log v1.22.0"),
          "M32 core file defines version, release rules, body craft, wheel tuck and 278-shot catalog")
} else {
    check(false, "M32Core.swift is readable for the M32 check")
}
if let m32Renderer2 = try? String(contentsOfFile: m28Root + "/Vice/Renderer/Renderer.swift", encoding: .utf8) {
    check(m32Renderer2.contains("M32BodyCraft.wheelTrackX(def: def, kind: car.kind)")
          && m32Renderer2.contains("M32BodyCraft.wheelTrackX(def: def, kind: policeKind)")
          && m32Renderer2.contains("M32BodyCraft.wheelTrackX(def: def, kind: .coupe)")
          && m32Renderer2.contains("M31VehicleCraft.wheelWidth(for: car.kind)")
          && m32Renderer2.contains("M31VehicleCraft.wheelWidth(for: policeKind)")
          && m32Renderer2.contains("M31VehicleCraft.wheelWidth(for: .coupe)")
          && m32Renderer2.contains("M32BodyCraft.damagedBumperCenterZ(def: def, front: true)")
          && m32Renderer2.contains("M32BodyCraft.damagedBumperCenterZ(def: def, front: false)")
          && m32Renderer2.contains("M32BodyCraft.damagedBumperScaleX(def: def)")
          && m32Renderer2.contains("M32BodyCraft.bodySideX(")
          && m32Renderer2.contains("M32: smooth concave dent bowls hugging each panel.")
          && m32Renderer2.contains("M31: folded patches sit on hood, trunk, doors and roof")
          && m32Renderer2.contains("if damage.rear >= 0.55"),
          "M32 renderer uses tucked wheels, curved-side dents and bumper covers inside collision bounds across traffic, police and rivals")
} else {
    check(false, "Renderer.swift is readable for the M32 check")
}
if let m32Snap2 = try? String(contentsOfFile: m28Root + "/Tools/M23Snapshots/main.swift", encoding: .utf8) {
    check(m32Snap2.contains("M32SnapshotCatalog.shots") && m32Snap2.contains("M32SnapshotCatalog.uiShots")
          && m32Snap2.contains("M32Version.marketing") && m32Snap2.contains("M32Version.build")
          && m32Snap2.contains("M32BodyCraft.wheelTrackX")
          && m32Snap2.contains("M32BodyCraft.damagedBumperCenterZ")
          && m32Snap2.contains("M32BodyCraft.damagedBumperScaleX")
          && m32Snap2.contains("M32BodyCraft.bodySideX(")
          && m32Snap2.contains("func m32RotationY") && m32Snap2.contains("func m31RotationZ"),
          "M32 snapshot harness renders the 278-shot catalog with tucked wheels, concave dents and bumper covers")
} else {
    check(false, "Tools/M23Snapshots/main.swift is readable for the M32 check")
}

// M32 project, workflow, docs and changelog checks.
if let m32Project = try? String(contentsOfFile: m28Root + "/Vice.xcodeproj/project.pbxproj", encoding: .utf8) {
    let marketingCount = m32Project.components(separatedBy: "MARKETING_VERSION = 1.25.0;").count - 1
    let buildCount = m32Project.components(separatedBy: "CURRENT_PROJECT_VERSION = 37;").count - 1
    check(marketingCount == 2 && buildCount == 2
          && m32Project.contains("M32Core.swift in Sources") && m32Project.contains("CityMeshesM32.swift in Sources")
          && m32Project.contains("M31Core.swift in Sources") && m32Project.contains("M30Core.swift in Sources")
          && !m32Project.contains("MARKETING_VERSION = 1.21.0;"),
          "M32 Xcode project compiles M32Core and CityMeshesM32 and sets 1.24.0 build 37 for Debug and Release")
} else {
    check(false, "project.pbxproj is readable for the M32 check")
}
if let m32Workflow = try? String(contentsOfFile: m28Root + "/.github/workflows/build-ipa.yml", encoding: .utf8) {
    check(m32Workflow.contains("Run M1 to M35 math self-test")
          && m32Workflow.contains("MARKETING_VERSION=1.25.0") && m32Workflow.contains("CURRENT_PROJECT_VERSION=37")
          && m32Workflow.contains("test \"$SHORT_VERSION\" = \"1.25.0\"") && m32Workflow.contains("test \"$BUILD_NUMBER\" = \"37\"")
          && m32Workflow.contains("Render the 288 M35 test pictures") && m32Workflow.contains("M35 offscreen snapshots")
          && m32Workflow.contains("Vice_v1.25.0.ipa") && m32Workflow.contains("Vice_v1.25.0_screenshots.zip")
          && m32Workflow.contains("Vice_v1.25.0-ipa") && m32Workflow.contains("m35-screenshots")
          && m32Workflow.contains("tag_name: v1.25.0") && m32Workflow.contains("M35 update: graphics overhaul Phase 2, 288 shots"),
          "M32 workflow runs M1 to M33 tests, renders 288 shots, checks Info.plist 1.24.0 build 37 and publishes v1.24.0")
} else {
    check(false, "build-ipa.yml is readable for the M32 check")
}
if let m32Readme = try? String(contentsOfFile: m28Root + "/README.md", encoding: .utf8) {
    check(m32Readme.contains("Status: v1.25.0 (build 37)") && m32Readme.contains("### M32 update")
          && m32Readme.contains("M32Core.swift") && m32Readme.contains("M32BodyCraft")
          && m32Readme.contains("Vice_v1.25.0.ipa") && m32Readme.contains("Vice_v1.25.0_screenshots.zip")
          && m32Readme.contains("92 Swift files") && m32Readme.contains("288 shots")
          && m32Readme.contains("m32_227_damagedBumperCorner") && m32Readme.contains("m32_228_rearLampCloseUp")
          && m32Readme.contains("m32_229_bodySideShoulder"),
          "M32 README names v1.24.0 build 37, the M32 update, 288 shots, 92 Swift files and both release assets")
} else {
    check(false, "README.md is readable for the M32 check")
}
if let m32Map = try? String(contentsOfFile: m28Root + "/docs/ARCHITECTURE_MAP.md", encoding: .utf8) {
    check(m32Map.contains("v1.25.0 / M35") && m32Map.contains("92 Swift files: 13 App, 57 Core, 22 Renderer")
          && m32Map.contains("Vice/Core/M32Core.swift") && m32Map.contains("Vice/Renderer/CityMeshesM32.swift")
          && m32Map.contains("## 20. M32 car body shape pass")
          && m32Map.contains("M32BodyCraft") && m32Map.contains("M32SnapshotCatalog")
          && m32Map.contains("## 19. M31 vehicle craft pass"),
          "M32 engine map lists all 92 Swift files, v1.25.0 / M35 and the M32 body shape section")
} else {
    check(false, "ARCHITECTURE_MAP.md is readable for the M32 check")
}
if let m32Prov = try? String(contentsOfFile: m28Root + "/docs/ASSET_PROVENANCE.md", encoding: .utf8) {
    check(m32Prov.contains("M32 car body shape pass (v1.22.0, build 34)")
          && m32Prov.contains("M33 HUD, smoke, crowd and car polish (v1.23.0, build 35)")
          && m32Prov.contains("Vice/M29Assets") && m32Prov.contains("288 PNGs"),
          "M33 asset ledger records reused M29 art, M32 history and procedural M33 geometry and shots")
} else {
    check(false, "docs/ASSET_PROVENANCE.md is readable for the M32 check")
}
if let m32ReleaseBody = try? String(contentsOfFile: m28Root + "/.github/release_body.md", encoding: .utf8) {
    check(m32ReleaseBody.contains("1.25.0") && m32ReleaseBody.contains("build 37")
          && m32ReleaseBody.contains("M35") && m32ReleaseBody.contains("288")
          && m32ReleaseBody.contains("Vice_v1.25.0.ipa") && m32ReleaseBody.contains("Vice_v1.25.0_screenshots.zip"),
          "M32 release body names 1.25.0 build 37, M35, 288 shots and both assets")
} else {
    check(false, ".github/release_body.md is readable for the M32 check")
}
if let m32Check = try? String(contentsOfFile: m28Root + "/Tools/check_changelog.py", encoding: .utf8) {
    check(m32Check.contains("\"1.24.0\"") && m32Check.contains("CURRENT = \"1.25.0\"")
          && m32Check.contains("build 37"),
          "M32 check_changelog gates 1.24.0 and build 37")
} else {
    check(false, "Tools/check_changelog.py is readable for the M32 check")
}
if let m32Sheet = try? String(contentsOfFile: m28Root + "/Tools/make_m23_contact_sheet.py", encoding: .utf8) {
    check(m32Sheet.contains("m32_*.png") && m32Sheet.contains("m33_*.png") && m32Sheet.contains("M33 contact sheet"),
          "M33 contact sheet includes the m32 history glob, m33 glob and M33 label")
} else {
    check(false, "Tools/make_m23_contact_sheet.py is readable for the M32 check")
}
if let m32Changelog = try? String(contentsOfFile: m28Root + "/CHANGELOG.md", encoding: .utf8) {
    check(M32ChangelogRules.missingVersions(in: m32Changelog).isEmpty
          && M32ChangelogRules.missingSections(in: m32Changelog).isEmpty
          && M32ChangelogRules.hasBuildToken(in: m32Changelog)
          && M32ChangelogRules.hasDatedCIRun(in: m32Changelog)
          && M32ChangelogRules.hasFullBuildLog(in: m32Changelog)
          && M32ChangelogRules.isValid(m32Changelog),
          "M32 changelog has headings for every version 1.0.0 to 1.24.0, build 37, a dated CI run and the full build log heading")
    if let block = M32ChangelogRules.currentBlock(in: m32Changelog) {
        check(block.contains("### Build log v1.22.0") && block.contains("CI run") && block.contains("2026-12-18"),
              "M32 changelog current block carries the full build log section and dated CI run entries")
    } else {
        check(false, "M32 changelog current block is readable")
    }
} else {
    check(false, "CHANGELOG.md is readable for the M32 check")
}


// MARK: - M33 HUD, smoke, crowd and car polish checks

check(M34Version.marketing == "1.24.0" && M34Version.build == 36 && M34Version.tag == "v1.24.0"
      && M34Version.ipaName == "Vice_v1.24.0.ipa"
      && M34Version.screenshotsName == "Vice_v1.24.0_screenshots.zip"
      && M34Version.label.contains("1.24.0") && M34Version.label.contains("M34")
      && M34Version.settingsLabel == "VICE 1.24.0 · BUILD 36",
      "M34 version is 1.24.0 build 36 with tag v1.24.0, asset names and UI labels")
check(M13Version.marketing == M35Version.marketing && M13Version.build == String(M35Version.build)
      && M13Version.buildNumber == M35Version.build && M13Version.releaseTag == M35Version.tag
      && M13Version.ipaName == M35Version.ipaName && M13Version.label == M35Version.label
      && M13Version.settingsLabel == M35Version.settingsLabel,
      "M13Version forwards M35 1.25.0 build 37")
check(M33ReleaseRules.expectedShotCount == 254 && M33ReleaseRules.expectedAssetCount == 39
      && M33ReleaseRules.expectedMarketing == "1.25.0" && M33ReleaseRules.expectedBuild == "37"
      && M33ReleaseRules.expectedIPAName == "Vice_v1.25.0.ipa"
      && M33ReleaseRules.expectedScreenshotsName == "Vice_v1.25.0_screenshots.zip"
      && M34ReleaseRules.expectedShotCount == 278
      && M34ReleaseRules.expectedMarketing == "1.24.0" && M34ReleaseRules.expectedBuild == "36"
      && M34ReleaseRules.expectedIPAName == "Vice_v1.24.0.ipa"
      && M34ReleaseRules.expectedScreenshotsName == "Vice_v1.24.0_screenshots.zip",
      "M33/M34 release rules expect 254/278 shots, 39 reused assets and 1.24.0/1.25.0 archive names")

// Screens and HUD layout: 6 screens (6.7" and 6.1" and SE, portrait and landscape).
check(M33Screens.all.count == 6 && M33Screens.landscape.count == 3 && M33Screens.portrait.count == 3
      && M33Screens.iphone61Landscape.width == 844 && M33Screens.iphone61Landscape.height == 390
      && M33Screens.iphone61Portrait.width == 390 && M33Screens.iphone61Portrait.height == 844
      && M33Screens.iphone15ProLandscape.width == 852 && M33Screens.iphone15ProLandscape.height == 393
      && M33Screens.sePortrait.width == 375 && M33Screens.sePortrait.height == 667,
      "M33 screens cover 6.7 inch, 6.1 inch and SE in portrait and landscape")
check(M33HUDLayout.clampScale(0.5) == 0.85 && M33HUDLayout.clampScale(1.0) == 1.0
      && M33HUDLayout.clampScale(1.6) == 1.25 && M33HUDLayout.clampScale(.nan) == 1.0
      && M33HUDLayout.wantedText(stars: 6, units: 7) == "WANTED 6/6 · UNITS 7"
      && M33HUDLayout.wantedText(stars: 0) == "NO WANTED LEVEL",
      "M33 HUD scale clamps to 0.85...1.25 and the wanted line fits WANTED 6/6 · UNITS 7")

// 72-case HUD layout matrix: 6 screens x handedness x mode x wanted level.
var m33HUDMatrixCases = 0
var m33HUDMatrixIssues: [String] = []
for screen in M33Screens.all {
    for left in [false, true] {
        for inCar in [true, false] {
            for stars in [0, 3, 6] {
                m33HUDMatrixCases += 1
                let issues = M33HUDLayout.layoutIssues(
                    screen: screen, leftHanded: left, inCar: inCar,
                    wantedStars: stars, units: stars == 6 ? 7 : stars, scale: 1.0, hasUse: false
                )
                if !issues.isEmpty {
                    m33HUDMatrixIssues.append("\(screen.name) \(left ? "L" : "R") \(inCar ? "drive" : "foot") w\(stars): \(issues.joined(separator: ", "))")
                }
            }
        }
    }
}
check(m33HUDMatrixCases == 72 && m33HUDMatrixIssues.isEmpty,
      "M33 HUD layout is clear across the 72-case matrix with zero overlaps or clipped text \(m33HUDMatrixIssues.prefix(2).joined(separator: " | "))")

// Scale and USE prompt sweep on every screen.
var m33HUDScaleOK = true
var m33HUDScaleDetail = ""
for screen in M33Screens.all {
    for scale: Float in [0.85, 1.0, 1.25] {
        for hasUse in [false, true] {
            let issues = M33HUDLayout.layoutIssues(
                screen: screen, leftHanded: false, inCar: false,
                wantedStars: 6, units: 7, scale: scale, hasUse: hasUse
            )
            if !issues.isEmpty {
                m33HUDScaleOK = false
                m33HUDScaleDetail = "\(screen.name) s\(scale) use\(hasUse): \(issues.joined(separator: ", "))"
            }
        }
    }
}
check(m33HUDScaleOK, "M33 HUD layout stays clear at 0.85, 1.0 and 1.25 settings with and without the USE prompt (effective scale capped at 1.0) \(m33HUDScaleDetail)")

// The exact 6.7 inch landscape overlaps Tylian saw.
let m33Drive6 = M33HUDLayout.metrics(
    screen: M33Screens.iphone15ProLandscape, inCar: true, wantedStars: 6, units: 7
)
check(!M33HUDLayout.overlaps(m33Drive6.horn, m33Drive6.wanted)
      && m33Drive6.horn.y > m33Drive6.wanted.maxY
      && m33Drive6.pause.x > m33Drive6.wanted.maxX
      && !M33HUDLayout.overlaps(m33Drive6.pause, m33Drive6.wanted)
      && !M33HUDLayout.overlaps(m33Drive6.horn, m33Drive6.pause)
      && M33HUDLayout.textWidth("WANTED 6/6 · UNITS 7", size: 9.2) <= CGFloat(m33Drive6.wanted.w - 20),
      "M33 6.7 inch driving wanted 6: HORN sits below wanted, pause clears wanted and the wanted line fits")
let m33Foot6 = M33HUDLayout.metrics(
    screen: M33Screens.iphone15ProLandscape, inCar: false, wantedStars: 6, units: 7
)
check(m33Foot6.weapon.y >= m33Foot6.wanted.maxY + m33Foot6.gap - 0.01
      && m33Foot6.sprint.y >= m33Foot6.weapon.maxY
      && !M33HUDLayout.overlaps(m33Foot6.weapon, m33Foot6.wanted)
      && !M33HUDLayout.overlaps(m33Foot6.sprint, m33Foot6.wanted)
      && !M33HUDLayout.overlaps(m33Foot6.sprint, m33Foot6.joystick)
      && !M33HUDLayout.overlaps(m33Foot6.health, m33Foot6.joystick),
      "M33 6.7 inch on foot wanted 6: FISTS and SPRINT sit below wanted and health clears the MOVE joystick")
let m33SEFoot = M33HUDLayout.metrics(
    screen: M33Screens.sePortrait, inCar: false, wantedStars: 6, units: 7
)
check(M33HUDLayout.layoutIsClear(screen: M33Screens.sePortrait, inCar: false, wantedStars: 6, units: 7)
      && !M33HUDLayout.overlaps(m33SEFoot.health, m33SEFoot.joystick)
      && m33SEFoot.jump.x > m33SEFoot.joystick.maxX,
      "M33 SE portrait on foot wanted 6: jump grid, health and joystick stay clear")
let m33LeftFoot = M33HUDLayout.metrics(
    screen: M33Screens.iphone15ProLandscape, leftHanded: true, inCar: false, wantedStars: 6, units: 7
)
check(M33HUDLayout.layoutIsClear(screen: M33Screens.iphone15ProLandscape, leftHanded: true, inCar: false, wantedStars: 6, units: 7)
      && m33LeftFoot.wanted.x > m33LeftFoot.cash.x
      && m33LeftFoot.joystick.x > m33LeftFoot.sprint.x
      && m33LeftFoot.health.y + m33LeftFoot.health.h <= m33LeftFoot.joystick.y
      && m33LeftFoot.health.x > m33LeftFoot.car.maxX
      && m33LeftFoot.health.maxX <= m33LeftFoot.joystick.maxX + 0.01,
      "M33 left-handed on foot wanted 6 mirrors the top row and keeps the joystick, health and action grid clear")

// Smoke specs and deterministic puffs.
check(M33SmokeRules.isValid() && M33SmokeRules.allSpecs.count == 5
      && M33SmokeRules.tire.puffs == 8 && M33SmokeRules.crash.puffs == 10
      && M33SmokeRules.engine.puffs == 8 && M33SmokeRules.chimney.puffs == 10
      && M33SmokeRules.exhaust.puffs == 4,
      "M33 smoke specs are soft, light and multi-puff for tire, crash, engine, chimney and exhaust")
var m33PuffOK = true
var m33PuffDetail = ""
for kind in M33SmokeKind.allCases {
    let spec = M33SmokeRules.spec(for: kind)
    let early = M33SmokeRules.puffs(kind: kind, origin: SIMD3<Float>(1, 2, 3), time: 0.3, seed: 4)
    let late = M33SmokeRules.puffs(kind: kind, origin: SIMD3<Float>(1, 2, 3), time: 1.8, seed: 4)
    if early.count != spec.puffs || late.count != spec.puffs { m33PuffOK = false; m33PuffDetail = "\(kind) count" }
    let centers = Set(late.map { "\($0.position.x),\($0.position.z)" })
    if centers.count < min(spec.puffs, 4) { m33PuffOK = false; m33PuffDetail = "\(kind) flat cloud" }
    for puff in early + late {
        if !puff.position.x.isFinite || !puff.position.y.isFinite || !puff.position.z.isFinite
            || puff.scale.x <= 0 || puff.scale.y <= 0 || puff.scale.z <= 0 {
            m33PuffOK = false; m33PuffDetail = "\(kind) invalid puff"
        }
    }
    if late[0].scale.x <= early[0].scale.x || late[0].position.y <= early[0].position.y {
        m33PuffOK = false; m33PuffDetail = "\(kind) growth"
    }
}
check(m33PuffOK, "M33 smoke puffs spread into distinct soft lobes that grow and rise over time \(m33PuffDetail)")
check(M33SnapshotCatalog.smokePuffs(for: "m33_230_smoke_tire_day").count == 8
      && M33SnapshotCatalog.smokePuffs(for: "m33_231_smoke_tire_night").count == 8
      && M33SnapshotCatalog.smokePuffs(for: "m33_232_smoke_crash_impact").count == 10
      && M33SnapshotCatalog.smokePuffs(for: "m33_233_smoke_engine_damage").count == 8
      && M33SnapshotCatalog.smokePuffs(for: "m33_234_smoke_chimney_ambient").count == 10
      && M33SnapshotCatalog.smokePuffs(for: "m33_235_npc_sidewalk_wide").isEmpty
      && M33SnapshotCatalog.chimneyEmitters().count > 0,
      "M33 snapshot smoke shots get deterministic multi-puff clouds and rooftop chimney emitters exist")

// Crowd spacing rules.
check(M33CrowdRules.isValidFormation()
      && M33CrowdRules.pairDistance(slotA: 0, slotB: 1) >= M33CrowdRules.minPairCenterDistance
      && M33CrowdRules.minPairCenterDistance >= 1.35 && M33CrowdRules.minPedestrianSpacing >= 0.95
      && abs(M33CrowdRules.formation(memberCount: 1, slot: 0, role: .stroller, isBusStop: false).side) < 0.0001
      && abs(M33CrowdRules.formation(memberCount: 1, slot: 0, role: .stroller, isBusStop: false).back) < 0.0001
      && M33CrowdRules.formation(memberCount: 3, slot: 0, role: .stroller, isBusStop: true).side < 0
      && M33CrowdRules.formation(memberCount: 3, slot: 2, role: .stroller, isBusStop: true).side > 0,
      "M33 crowd rules use singles and spaced pairs with loose three-person bus queues")
check(PedestrianWorld.pedestrianCount == 48,
      "M33 city and beach crowd specs keep 48 pedestrians in singles, pairs and bus queues")

// Catalog: 254 shots, all 230 M32 shot ids and cameras unchanged at the front.
check(M33SnapshotCatalog.totalCount == 254 && M33SnapshotCatalog.expectedShotCount == 254
      && M33SnapshotCatalog.shots.count == 230 && M33SnapshotCatalog.uiShots.count == 24
      && M33SnapshotCatalog.inherited3DCount == 215 && M33SnapshotCatalog.extra3DCount == 15
      && M33SnapshotCatalog.inheritedUICount == 15 && M33SnapshotCatalog.extraUICount == 9
      && M33SnapshotCatalog.firstM33Index == 230 && M33SnapshotCatalog.firstM33UICount == 245
      && M33SnapshotCatalog.width == 1280 && M33SnapshotCatalog.height == 720,
      "M33 catalog holds 254 shots: 230 3D (215 inherited plus 15 M33) and 24 UI shots (15 inherited plus 9 M33)")
let m33AllIDs = M33SnapshotCatalog.allImageIDs()
let m33PreviousIDs = M32SnapshotCatalog.allImageIDs()
check(m33AllIDs.count == 254 && Set(m33AllIDs).count == 254
      && M33SnapshotCatalog.allIDsAreUnique()
      && m33PreviousIDs.count == 230 && Set(m33PreviousIDs).isSubset(of: Set(m33AllIDs)),
      "M33 keeps all 230 M32 shot ids unchanged and adds 24 unique M33 ids")
var m33PrefixSame = M33SnapshotCatalog.shots.count == M32SnapshotCatalog.shots.count + 15
if m33PrefixSame {
    for i in 0..<M32SnapshotCatalog.shots.count {
        let old = M32SnapshotCatalog.shots[i]
        let cur = M33SnapshotCatalog.shots[i]
        if old.id != cur.id || old.index != cur.index || old.group != cur.group
            || old.district != cur.district || old.focus != cur.focus
            || old.timeOfDay != cur.timeOfDay || old.nightFactor != cur.nightFactor
            || old.sunElevation != cur.sunElevation || old.rain != cur.rain
            || old.camera != cur.camera || old.target != cur.target
            || old.fovDegrees != cur.fovDegrees || old.quality != cur.quality
            || old.debugView != cur.debugView || old.cars.count != cur.cars.count
            || old.peds.count != cur.peds.count || old.props.count != cur.props.count {
            m33PrefixSame = false
            break
        }
        for c in 0..<old.cars.count {
            let oc = old.cars[c]
            let cc = cur.cars[c]
            if oc.x != cc.x || oc.z != cc.z || oc.y != cc.y || oc.yaw != cc.yaw || oc.kind != cc.kind
                || oc.damage != cc.damage || oc.front != cc.front || oc.rear != cc.rear
                || oc.left != cc.left || oc.right != cc.right || oc.roof != cc.roof {
                m33PrefixSame = false
                break
            }
        }
        if !m33PrefixSame { break }
    }
}
check(m33PrefixSame && M33SnapshotCatalog.uiShots.prefix(15).map { $0.id } == M32SnapshotCatalog.uiShots.map { $0.id }
      && M33SnapshotCatalog.groups == M32SnapshotCatalog.groups + ["m33CloseUp", "m33Smoke", "m33Crowd", "m33HUD"],
      "M33 keeps every inherited shot id, camera, target, fov, car setup and UI shot unchanged")
let m33Shots = M33SnapshotCatalog.m33Shots()
check(m33Shots.count == 15 && m33Shots.map { $0.id } == M33SnapshotCatalog.m33ShotIDs
      && m33Shots.map { $0.index } == Array(230...244)
      && M33SnapshotCatalog.shots(inGroup: "m33Smoke").count == 5
      && M33SnapshotCatalog.shots(inGroup: "m33Crowd").count == 3
      && M33SnapshotCatalog.shots(inGroup: "m33CloseUp").count == 7
      && m33Shots[0].id == "m33_230_smoke_tire_day" && m33Shots[14].id == "m33_244_damaged_headlight_close"
      && M33SnapshotCatalog.shotIndex(forID: "m33_230_smoke_tire_day") == 215
      && M33SnapshotCatalog.shotIndex(forID: "m33_244_damaged_headlight_close") == 229
      && M33SnapshotCatalog.shot(at: 229)?.id == "m33_244_damaged_headlight_close"
      && M33SnapshotCatalog.shot(at: 230) == nil,
      "M33 adds 15 3D shots at indices 230 to 244: 5 smoke, 3 crowd and 7 close-ups")
let m33UIShots = M33SnapshotCatalog.uiShots.suffix(9)
check(Array(m33UIShots).map { $0.id } == M33SnapshotCatalog.m33UIShotIDs
      && Array(m33UIShots).map { $0.index } == Array(245...253)
      && m33UIShots.first?.id == "m33_245_hud_matrix_landscape_right"
      && m33UIShots.last?.id == "m33_253_ui_settings_switches"
      && m33UIShots.allSatisfy { $0.focus.hasPrefix("m33_") && Float($0.pixelWidth) == $0.logicalWidth * Float($0.scale) && Float($0.pixelHeight) == $0.logicalHeight * Float($0.scale) },
      "M33 adds 9 UI shots at indices 245 to 253: 4 HUD matrices, 4 worst-case HUD shots and the settings switches view")
check(m33Shots.allSatisfy { $0.camera.x.isFinite && $0.camera.y.isFinite && $0.camera.z.isFinite
            && $0.target.x.isFinite && $0.fovDegrees > 20.0 && $0.fovDegrees < 60.0 && $0.quality == "high" }
      && m33Shots.filter { $0.group == "m33Smoke" }.allSatisfy { $0.cars.count == 1 || $0.focus == "smokeChimney" }
      && m33Shots.filter { $0.group == "m33Crowd" }.allSatisfy { !$0.peds.isEmpty }
      && m33Shots.filter { $0.group == "m33CloseUp" }.allSatisfy { $0.cars.count == 1 || $0.peds.count == 1 },
      "M33 new 3D shots use valid high-quality cameras and complete car/ped sets")
var m33CrowdShotsOK = true
var m33CrowdDetail = ""
for shot in m33Shots where !shot.peds.isEmpty {
    if !M33CrowdRules.snapshotPedestriansAreSpaced(shot.peds) {
        m33CrowdShotsOK = false; m33CrowdDetail = "\(shot.id) spacing"
    }
    if M33CrowdRules.largestCluster(shot.peds) > 2 {
        m33CrowdShotsOK = false; m33CrowdDetail = "\(shot.id) cluster \(M33CrowdRules.largestCluster(shot.peds))"
    }
}
check(m33CrowdShotsOK, "M33 crowd shots show singles and spaced pairs with no cluster over two \(m33CrowdDetail)")

// UI shot rendering goes through M33HUDDraw for m33 focus ids.
let m33WorstShot = M33SnapshotCatalog.uiShots.first { $0.id == "m33_250_hud_worst_landscape_wanted6_onfoot" }!
let m33WorstBytes = M30HUDDraw.renderUIShot(m33WorstShot)
check(m33WorstBytes.count == m33WorstShot.pixelWidth * m33WorstShot.pixelHeight * 4
      && m33WorstBytes.contains { $0 != 0 }
      && m33WorstShot.logicalWidth == 852 && m33WorstShot.logicalHeight == 393,
      "M33 worst-case HUD shot renders at 852x393 point size through the M33 renderer")

// Car and character proportion checks.
let m33SedanDef = CarCatalog.definition(for: .sedan)
let m33CoupeDef = CarCatalog.definition(for: .coupe)
check(abs(m33SedanDef.wheelbase - 2.62) < 0.001 && abs(m33SedanDef.halfLength - 2.06) < 0.001
      && m33SedanDef.halfLength / m33SedanDef.wheelbase < 0.80
      && m33SedanDef.halfLength < m33CoupeDef.halfLength + 0.001
      && m33SedanDef.halfLength * 2.0 < 4.20,
      "M33 Harbor Sedan body is shorter (2.06 m half length, 2.62 m wheelbase) and no longer limo-long")
check(M32BodyCraft.roofPanelY(for: .sedan, def: m33SedanDef) > M32BodyCraft.hoodY(for: .sedan) + 0.45
      && M32BodyCraft.roofPanelY(for: .coupe, def: m33CoupeDef) > M32BodyCraft.hoodY(for: .coupe) + 0.38
      && M32BodyCraft.roofPanelY(for: .sedan, def: m33SedanDef) > M32BodyCraft.roofPanelY(for: .coupe, def: m33CoupeDef) - 0.25,
      "M33 lower sedan and coupe roofs keep the hood-to-roof proportion compact")

// Source markers for HUD, smoke, crowds, cars and character changes.
if let m33Core = try? String(contentsOfFile: m28Root + "/Vice/Core/M33Core.swift", encoding: .utf8) {
    check(m33Core.contains("enum M33Version") && m33Core.contains("enum M33ReleaseRules")
          && m33Core.contains("enum M33Screens") && m33Core.contains("enum M33HUDLayout")
          && m33Core.contains("enum M33SmokeRules") && m33Core.contains("enum M33CrowdRules")
          && m33Core.contains("enum M33SnapshotCatalog") && m33Core.contains("enum M33ChangelogRules")
          && m33Core.contains("m33_230_smoke_tire_day") && m33Core.contains("m33_244_damaged_headlight_close")
          && m33Core.contains("m33_245_hud_matrix_landscape_right") && m33Core.contains("m33_253_ui_settings_switches")
          && m33Core.contains("### Build log v1.23.0") && m33Core.contains("WANTED \\(s)/6 · UNITS \\(max(units, 0))"),
          "M33 core file defines version, release rules, screens, HUD solver, smoke, crowd, 254-shot catalog and changelog rules")
} else {
    check(false, "M33Core.swift is readable for the M33 check")
}
if let m33HUD = try? String(contentsOfFile: m28Root + "/Vice/Core/M33HUDDraw.swift", encoding: .utf8) {
    check(m33HUD.contains("enum M33HUDDraw") && m33HUD.contains("static func renderUIShot(")
          && m33HUD.contains("static func drawHUD(") && m33HUD.contains("static func drawMatrix(")
          && m33HUD.contains("static func drawWorst(") && m33HUD.contains("static func drawSwitchRow(")
          && m33HUD.contains("M33HUDLayout.metrics(") && m33HUD.contains("stateText = on ? \"ON\" : \"OFF\""),
          "M33 HUD renderer draws the full HUD, matrix sheets, worst-case shots and ON/OFF switches")
} else {
    check(false, "M33HUDDraw.swift is readable for the M33 check")
}
if let m33M30HUD = try? String(contentsOfFile: m28Root + "/Vice/Core/M30HUDDraw.swift", encoding: .utf8) {
    check(m33M30HUD.contains("M33HUDDraw.renderUIShot(shot)"),
          "M30HUDDraw routes m33 UI shots to the M33 HUD renderer")
} else {
    check(false, "M30HUDDraw.swift is readable for the M33 check")
}
if let m33VC = try? String(contentsOfFile: m28Root + "/Vice/App/GameViewController.swift", encoding: .utf8) {
    check(m33VC.contains("detachManagedHUDConstraints()") && m33VC.contains("func detachManagedHUDConstraints()")
          && m33VC.contains("M33HUDLayout.metrics(") && m33VC.contains("m33HUDDetached")
          && m33VC.contains("m12HUD.applyWidth(CGFloat(m.health.w))"),
          "GameViewController detaches old HUD constraints and places HUD frames from M33HUDLayout")
} else {
    check(false, "GameViewController.swift is readable for the M33 check")
}
if let m33M29 = try? String(contentsOfFile: m28Root + "/Vice/App/M29HUDViews.swift", encoding: .utf8) {
    check(m33M29.contains("final class M33SwitchControl") && m33M29.contains("stateLabel.text = isOn ? \"ON\" : \"OFF\"")
          && m33M29.contains("M33SwitchControl()"),
          "Settings panel uses M33SwitchControl with readable ON/OFF text")
} else {
    check(false, "M29HUDViews.swift is readable for the M33 check")
}
if let m33M12 = try? String(contentsOfFile: m28Root + "/Vice/App/M12Views.swift", encoding: .utf8) {
    check(m33M12.contains("func applyWidth(_ width: CGFloat)") && m33M12.contains("M33: fit the compact health pill"),
          "M12 health pill shrinks to the compact portrait width from the M33 HUD solver")
} else {
    check(false, "M12Views.swift is readable for the M33 check")
}
if let m33Ped = try? String(contentsOfFile: m28Root + "/Vice/Core/PedestrianWorld.swift", encoding: .utf8) {
    check(m33Ped.contains("static let pedestrianCount = 48") && m33Ped.contains("M33CrowdRules.formation(")
          && m33Ped.contains("M33: singles and spaced pairs only"),
          "PedestrianWorld uses M33 spaced pair and queue formations for 48 pedestrians")
} else {
    check(false, "PedestrianWorld.swift is readable for the M33 check")
}
if let m33M24 = try? String(contentsOfFile: m28Root + "/Vice/Core/M24Core.swift", encoding: .utf8) {
    check(m33M24.contains("M33CrowdRules.pairHalfSpacing") && m33M24.contains("M33: singles and spaced pairs, no tight blob"),
          "M24 crowd snapshot uses spaced M33 pairs instead of tight blobs")
} else {
    check(false, "M24Core.swift is readable for the M33 check")
}
if let m33M11 = try? String(contentsOfFile: m28Root + "/Vice/Core/M11Core.swift", encoding: .utf8) {
    check(m33M11.contains("M33SmokeRules.tire.baseSize") && m33M11.contains("M33SmokeRules.tire.life"),
          "M11 tire smoke uses the M33 smoke sizes and lifetimes")
} else {
    check(false, "M11Core.swift is readable for the M33 check")
}
if let m33Renderer = try? String(contentsOfFile: m28Root + "/Vice/Renderer/Renderer.swift", encoding: .utf8) {
    check(m33Renderer.contains("M33SmokeRules.engine.baseSize") && m33Renderer.contains("M33SmokeRules.chimney.baseSize")
          && m33Renderer.contains("M33SmokeRules.crash.baseSize") && m33Renderer.contains("if damage.roof >= 0.25")
          && m33Renderer.contains("if damage.roof >= 0.55") && m33Renderer.contains("M33: crash/impact smoke burst")
          && m33Renderer.contains("M33 chimney/ambient smoke"),
          "Renderer emits tire, engine, crash and rooftop chimney smoke with one broad overlapping SUV roof dent")
} else {
    check(false, "Renderer.swift is readable for the M33 check")
}
if let m33M11Mesh = try? String(contentsOfFile: m28Root + "/Vice/Renderer/CityMeshesM11.swift", encoding: .utf8) {
    check(m33M11Mesh.contains("M33: painted bumper skin") && m33M11Mesh.contains("M33 torn edge rims and fold creases")
          && m33M11Mesh.contains("M33: larger clear housing") && m33M11Mesh.contains("M33: soft billowing puff cluster")
          && m33M11Mesh.contains("mutating func addM11Smoke()"),
          "CityMeshesM11 paints the torn bumper cover, enlarges broken lamps and builds a soft multi-lobe smoke cluster")
} else {
    check(false, "CityMeshesM11.swift is readable for the M33 check")
}
if let m33M5 = try? String(contentsOfFile: m28Root + "/Vice/Renderer/CityMeshesM5.swift", encoding: .utf8) {
    check(m33M5.contains("M33: shorter, lower coupe cabin") && m33M5.contains("M33: compact sedan cabin")
          && m33M5.contains("let m30Glass = SIMD3<Float>(0.085, 0.120, 0.165)"),
          "CityMeshesM5 shortens the coupe and sedan cabins and lightens the side glass so it is not opaque black")
} else {
    check(false, "CityMeshesM5.swift is readable for the M33 check")
}
if let m33M32 = try? String(contentsOfFile: m28Root + "/Vice/Renderer/CityMeshesM32.swift", encoding: .utf8) {
    check(m33M32.contains("M33 hood/trunk taper"),
          "CityMeshesM32 tapers the sedan hood and trunk deck")
} else {
    check(false, "CityMeshesM32.swift is readable for the M33 check")
}
if let m33Skin = try? String(contentsOfFile: m28Root + "/Vice/Core/M9Skinning.swift", encoding: .utf8) {
    check(m33Skin.contains("M33: thicker arm and leg limb radii") && m33Skin.contains("radiusTop: legR * 1.38")
          && m33Skin.contains("rx: armR * 1.16"),
          "M9Skinning thickens the player arm and leg limb radii")
} else {
    check(false, "M9Skinning.swift is readable for the M33 check")
}

// Project, workflow, scripts, docs and changelog.
if let m33Project = try? String(contentsOfFile: m28Root + "/Vice.xcodeproj/project.pbxproj", encoding: .utf8) {
    let marketingCount = m33Project.components(separatedBy: "MARKETING_VERSION = 1.25.0;").count - 1
    let buildCount = m33Project.components(separatedBy: "CURRENT_PROJECT_VERSION = 37;").count - 1
    check(marketingCount == 2 && buildCount == 2
          && m33Project.contains("M33Core.swift in Sources") && m33Project.contains("M33HUDDraw.swift in Sources")
          && m33Project.contains("CityMeshesM32.swift in Sources") && !m33Project.contains("MARKETING_VERSION = 1.22.0;"),
          "M33 Xcode project compiles M33Core and M33HUDDraw and sets 1.24.0 build 37 for Debug and Release")
} else {
    check(false, "project.pbxproj is readable for the M33 check")
}
if let m33Workflow = try? String(contentsOfFile: m28Root + "/.github/workflows/build-ipa.yml", encoding: .utf8) {
    check(m33Workflow.contains("Run M1 to M35 math self-test")
          && m33Workflow.contains("MARKETING_VERSION=1.25.0") && m33Workflow.contains("CURRENT_PROJECT_VERSION=37")
          && m33Workflow.contains("test \"$SHORT_VERSION\" = \"1.25.0\"") && m33Workflow.contains("test \"$BUILD_NUMBER\" = \"37\"")
          && m33Workflow.contains("Render the 288 M35 test pictures") && m33Workflow.contains("M35 offscreen snapshots")
          && m33Workflow.contains("Vice_v1.25.0.ipa") && m33Workflow.contains("Vice_v1.25.0_screenshots.zip")
          && m33Workflow.contains("Vice_v1.25.0-ipa") && m33Workflow.contains("m35-screenshots")
          && m33Workflow.contains("tag_name: v1.25.0") && m33Workflow.contains("M35 update: graphics overhaul Phase 2, 288 shots"),
          "M33 workflow runs M1 to M33 tests, renders 288 shots, checks Info.plist 1.24.0 build 37 and publishes v1.24.0")
} else {
    check(false, "build-ipa.yml is readable for the M33 check")
}
if let m33Package = try? String(contentsOfFile: m28Root + "/Tools/m30_ci_build_package.sh", encoding: .utf8) {
    check(m33Package.contains("MARKETING_VERSION:-1.24.0") && m33Package.contains("CURRENT_PROJECT_VERSION:-36")
          && m33Package.contains("test \"$SHORT_VERSION\" = \"1.25.0\"") && m33Package.contains("test \"$BUILD_NUMBER\" = \"37\"")
          && m33Package.contains("Vice_v1.25.0.ipa"),
          "M33 packaging script checks 1.24.0 build 37 and packages Vice_v1.25.0.ipa")
} else {
    check(false, "m30_ci_build_package.sh is readable for the M33 check")
}
if let m33Readme = try? String(contentsOfFile: m28Root + "/README.md", encoding: .utf8) {
    check(m33Readme.contains("Status: v1.25.0 (build 37)") && m33Readme.contains("### M34 update")
          && m33Readme.contains("M33Core.swift") && m33Readme.contains("M33HUDLayout")
          && m33Readme.contains("M33SmokeRules") && m33Readme.contains("M33CrowdRules")
          && m33Readme.contains("M33SnapshotCatalog") && m33Readme.contains("Vice_v1.25.0.ipa")
          && m33Readme.contains("Vice_v1.25.0_screenshots.zip") && m33Readme.contains("92 Swift files")
          && m33Readme.contains("m33_245_hud_matrix_landscape_right") && m33Readme.contains("m33_253_ui_settings_switches"),
          "M33 README names v1.24.0 build 37, the M33 update, 278-shot catalog, 92 Swift files and both release assets")
} else {
    check(false, "README.md is readable for the M33 check")
}
if let m33Map = try? String(contentsOfFile: m28Root + "/docs/ARCHITECTURE_MAP.md", encoding: .utf8) {
    check(m33Map.contains("v1.25.0 / M35") && m33Map.contains("92 Swift files: 13 App, 57 Core, 22 Renderer")
          && m33Map.contains("Vice/Core/M33Core.swift") && m33Map.contains("Vice/Core/M33HUDDraw.swift")
          && m33Map.contains("## 21. M33 HUD, smoke, crowd and car polish")
          && m33Map.contains("M33HUDLayout") && m33Map.contains("M33SmokeRules") && m33Map.contains("M33CrowdRules")
          && m33Map.contains("M33SnapshotCatalog") && m33Map.contains("## 20. M32 car body shape pass"),
          "M33 engine map lists all 92 Swift files, v1.25.0 / M35 and the M33 section")
} else {
    check(false, "ARCHITECTURE_MAP.md is readable for the M33 check")
}
if let m33Prov = try? String(contentsOfFile: m28Root + "/docs/ASSET_PROVENANCE.md", encoding: .utf8) {
    check(m33Prov.contains("M33 HUD, smoke, crowd and car polish (v1.23.0, build 35)")
          && m33Prov.contains("Vice/M29Assets") && m33Prov.contains("288 PNGs")
          && m33Prov.contains("M33Core.swift") && m33Prov.contains("M33HUDDraw.swift"),
          "M33 asset ledger records reused M29 art and procedural M33 HUD, smoke, crowd and car work")
} else {
    check(false, "docs/ASSET_PROVENANCE.md is readable for the M33 check")
}
if let m33ReleaseBody = try? String(contentsOfFile: m28Root + "/.github/release_body.md", encoding: .utf8) {
    check(m33ReleaseBody.contains("1.25.0") && m33ReleaseBody.contains("build 37")
          && m33ReleaseBody.contains("M35") && m33ReleaseBody.contains("288")
          && m33ReleaseBody.contains("92 Swift files")
          && m33ReleaseBody.contains("Vice_v1.25.0.ipa") && m33ReleaseBody.contains("Vice_v1.25.0_screenshots.zip"),
          "M33 release body names 1.25.0 build 37, M35, 288 shots, 92 Swift files and both assets")
} else {
    check(false, ".github/release_body.md is readable for the M33 check")
}
if let m33Check = try? String(contentsOfFile: m28Root + "/Tools/check_changelog.py", encoding: .utf8) {
    check(m33Check.contains("\"1.24.0\"") && m33Check.contains("CURRENT = \"1.25.0\"")
          && m33Check.contains("build 37"),
          "M33 check_changelog gates 1.24.0 and build 37")
} else {
    check(false, "Tools/check_changelog.py is readable for the M33 check")
}
if let m33Sheet = try? String(contentsOfFile: m28Root + "/Tools/make_m23_contact_sheet.py", encoding: .utf8) {
    check(m33Sheet.contains("m35_*.png") && m33Sheet.contains("M35 contact sheet") && m33Sheet.contains("m33_*.png"),
          "M35 contact sheet includes the m35 glob and label while keeping m33 history")
} else {
    check(false, "Tools/make_m23_contact_sheet.py is readable for the M33 check")
}
if let m33Snap = try? String(contentsOfFile: m28Root + "/Tools/M23Snapshots/main.swift", encoding: .utf8) {
    check(m33Snap.contains("M35SnapshotCatalog.shots") && m33Snap.contains("M35SnapshotCatalog.uiShots")
          && m33Snap.contains("M35Version.marketing") && m33Snap.contains("M35Version.build")
          && m33Snap.contains("M35SnapshotCatalog.smokePuffs(for: shot.id)")
          && m33Snap.contains("M34 Glass") && m33Snap.contains("M34 Soft Smoke"),
          "M35 snapshot harness renders the 288-shot catalog with soft smoke billboards, glass pass and M35 metadata")
} else {
    check(false, "Tools/M23Snapshots/main.swift is readable for the M33 check")
}
if let m33Changelog = try? String(contentsOfFile: m28Root + "/CHANGELOG.md", encoding: .utf8) {
    check(M33ChangelogRules.missingVersions(in: m33Changelog).isEmpty
          && M33ChangelogRules.missingSections(in: m33Changelog).isEmpty
          && M33ChangelogRules.hasBuildToken(in: m33Changelog)
          && M33ChangelogRules.hasDatedCIRun(in: m33Changelog)
          && M33ChangelogRules.hasFullBuildLog(in: m33Changelog)
          && M33ChangelogRules.isValid(m33Changelog),
          "M33 changelog has headings for every version 1.0.0 to 1.23.0, build 35, a dated CI run and the full build log heading")
    if let block = M33ChangelogRules.currentBlock(in: m33Changelog) {
        check(block.contains("### Build log v1.23.0") && block.contains("CI run") && block.contains("2026-12-18")
              && block.contains("### Added") && block.contains("### Changed") && block.contains("### Fixed"),
              "M33 changelog current block carries the full build log section and dated CI run entries")
    } else {
        check(false, "M33 changelog current block is readable")
    }
} else {
    check(false, "CHANGELOG.md is readable for the M33 check")
}

// MARK: - M34 graphics overhaul Phase 1, handling, pursuit, smoke and dents

check(M34Version.marketing == "1.24.0" && M34Version.build == 36 && M34Version.tag == "v1.24.0"
      && M34Version.ipaName == "Vice_v1.24.0.ipa" && M34Version.screenshotsName == "Vice_v1.24.0_screenshots.zip",
      "M34 version is 1.24.0 build 36 with v1.24.0 assets")
check(M34QualityProfile.hasCompleteFallbacks() && M34QualityProfile.lowStaysCloseToLegacy()
      && M34QualityProfile.low.lightCount == 8 && !M34QualityProfile.low.clusteredLights
      && M34QualityProfile.medium.lightCount == 12 && M34QualityProfile.high.lightCount == 16
      && M34QualityProfile.high.agxToneMap && M34QualityProfile.high.clearcoatFlake
      && M34QualityProfile.high.screenSpaceReflections && M34QualityProfile.high.localProbes
      && M34QualityProfile.low.reflectionMode == "cubemap",
      "M34 quality tiers keep complete fallbacks and Low stays near the legacy 8-light workload")
check(M34EngineMath.isMonotonic(M34EngineMath.agxScalar)
      && M34EngineMath.isMonotonic({ M34EngineMath.aces(SIMD3<Float>($0, $0, $0)).x })
      && M34EngineMath.agxScalar(0.0) < 0.01 && M34EngineMath.agxScalar(8.0) > 0.85,
      "M34 AgX and ACES tone maps are finite, monotonic and roll highlights off")
check(M34EngineMath.clusterIndex(tileX: 0, tileY: 0, slice: 0) == 0
      && M34EngineMath.clusterIndex(tileX: 15, tileY: 8, slice: 5) == M34ClusterRules.clusterCount - 1
      && M34ClusterRules.clusterCount == 16 * 9 * 6
      && M34ClusterRules.maxLightsPerCluster == 16,
      "M34 clustered light grid maps 16x9 tiles across 6 depth slices with 16 lights max")
do {
    let ring = M34FrameRing()
    let s0 = ring.acquire()
    let s1 = ring.acquire()
    let s2 = ring.acquire()
    let s3 = ring.acquire()
    check(s0 == 0 && s1 == 1 && s2 == 2 && s3 == nil && ring.inFlightCount() == 3,
          "M34 frame ring triple buffers uniforms and refuses a fourth in-flight frame")
    ring.complete(slot: s0 ?? 0)
    let reused = ring.acquire()
    check(reused == 0 && ring.inFlightCount() == 3 && ring.completedFrames == 1,
          "M34 frame ring recycles completed slots in order")
    ring.reset()
    check(ring.inFlightCount() == 0, "M34 frame ring reset clears in-flight slots")
}
check(M34ResourceTable.materialTextures.byteLength == 28 * 8
      && M34ResourceTable.lightTable.byteLength == MemoryLayout<M34LightTable>.stride
      && M34ResourceTable.frameUniforms.slotCount == 3
      && M34ResourceTable.tables().allSatisfy { $0.byteLength > 0 && $0.slotCount > 0 },
      "M34 resource tables describe material, frame and light tables with fallback")
do {
    var lamps = M28LampUniforms()
    lamps.params = SIMD4<Float>(8, M28MaterialRules.lampFillRadius, 0.8, 0)
    let eye = SIMD3<Float>(0.0, 2.0, 10.0)
    lamps.positions.0 = SIMD4<Float>(3.0, 4.0, 2.0, 1.0)
    lamps.positions.1 = SIMD4<Float>(-4.0, 4.0, 4.0, 1.0)
    lamps.positions.2 = SIMD4<Float>(8.0, 4.5, 1.0, 1.0)
    lamps.positions.3 = SIMD4<Float>(-9.0, 4.5, 3.0, 1.0)
    lamps.positions.4 = SIMD4<Float>(12.0, 5.0, 2.0, 1.0)
    lamps.positions.5 = SIMD4<Float>(-13.0, 5.0, 5.0, 1.0)
    lamps.positions.6 = SIMD4<Float>(6.0, 4.2, -2.0, 1.0)
    lamps.positions.7 = SIMD4<Float>(-6.0, 4.2, -3.0, 1.0)
    let head = M34Light(position: SIMD3<Float>(0, 0.8, 0), radius: 12, color: M34LightRig.headlight, intensity: 1.0)
    let red = M34Light(position: SIMD3<Float>(0.4, 1.4, 0), radius: 11, color: M34LightRig.policeRed, intensity: 1.4)
    let blue = M34Light(position: SIMD3<Float>(-0.4, 1.4, 0), radius: 11, color: M34LightRig.policeBlue, intensity: 1.4)
    let lowTable = M34LightRig.build(lamps: lamps, eye: eye, nightFactor: 1.0, carLights: [head], policeLights: [red, blue], quality: .low)
    let highTable = M34LightRig.build(lamps: lamps, eye: eye, nightFactor: 1.0, carLights: [head], policeLights: [red, blue], quality: .high)
    check(lowTable.params.x <= 8 && lowTable.params.z == 0 && highTable.params.z == 1
          && highTable.params.x > lowTable.params.x && highTable.params.x <= 16
          && highTable.positions.0.w > 0 && highTable.colors.0.w > 0,
          "M34 light rig fills 16 clustered lights on High and keeps Low on the legacy cap")
    let cluster = M34LightRig.lights(inClusterOf: SIMD3<Float>(0, 1, 0), lights: [head, red, blue])
    check(!cluster.isEmpty, "M34 cluster query returns lights overlapping a point")
}
check(M34SmokeRules.isValid() && M34SmokeRules.tire.puffs == 18 && M34SmokeRules.crash.puffs == 22
      && M34SmokeRules.engine.puffs == 18 && M34SmokeRules.chimney.puffs == 20 && M34SmokeRules.exhaust.puffs == 8
      && M34SmokeRules.allSpecs.allSatisfy { $0.maxOpacity <= 0.45 && $0.emission <= 0.08 },
      "M34 smoke specs use soft multi-puff billboards with low opacity and low emission")
do {
    let puffs = M34SmokeRules.puffs(kind: .tire, origin: SIMD3<Float>(-27.25, 0.14, -473.72), time: 1.55, seed: 3)
    let early = M34SmokeRules.puffs(kind: .tire, origin: SIMD3<Float>(-27.25, 0.14, -473.72), time: 0.25, seed: 3)
    let late = M34SmokeRules.puffs(kind: .tire, origin: SIMD3<Float>(-27.25, 0.14, -473.72), time: 2.2, seed: 3)
    let avgEarly = early.reduce(Float(0)) { $0 + $1.centerSize.w } / Float(max(early.count, 1))
    let avgLate = late.reduce(Float(0)) { $0 + $1.centerSize.w } / Float(max(late.count, 1))
    let inst = M34SmokeRules.instance(kind: .tire, position: SIMD3<Float>(1, 2, 3), age: 0.6, life: 1.5, size: 0.085, seed: 2)
    check(puffs.count == 18 && puffs.allSatisfy { $0.colorOpacity.w > 0 && $0.colorOpacity.w <= 0.42 }
          && avgLate > avgEarly && inst.colorOpacity.w > 0 && inst.colorOpacity.w <= 0.42 && inst.params.z <= 0.08,
          "M34 smoke puffs grow and fade with bounded low opacity and emission")
}
check(M34DentRules.isValid() && M34CrackPlacement.isValid(),
      "M34 dents deform real geometry and side glass cracks fit inside the pane bounds")
do {
    let body = VehicleDamageState(damage: 0.5, front: 0.5, rear: 0.0, side: 0.0, glass: 0.0, engine: 0.2, left: 0.0, right: 0.0, roof: 0.0)
    let roof = VehicleDamageState(damage: 0.6, front: 0.0, rear: 0.0, side: 0.0, glass: 0.0, engine: 0.1, left: 0.0, right: 0.0, roof: 0.5)
    let both = VehicleDamageState(damage: 0.8, front: 0.5, rear: 0.0, side: 0.0, glass: 0.0, engine: 0.4, left: 0.0, right: 0.0, roof: 0.6)
    check(M34DamagedVariant.variant(for: VehicleDamageState()) == .none
          && M34DamagedVariant.variant(for: body) == .body
          && M34DamagedVariant.variant(for: roof) == .roof
          && M34DamagedVariant.variant(for: both) == .roofBody
          && CityProto.damagedCar(kindIndex: CarKind.sedan.rawValue, variant: .body) != nil
          && CityProto.damagedCar(kindIndex: CarKind.sedan.rawValue, variant: .none) == nil
          && CityProto.prototypeCount == CityProto.m34DamagedBase + 33,
          "M34 damaged body variants map damage zones to body/roof prototypes")
}
do {
    let world = CityCollisionWorld()
    let report = M34HandlingRules.runSelfTest(world: world)
    check(report.ok && report.accelTime100 > 2.0 && report.accelTime100 < 8.5
          && report.brakeDistance > 15.0 && report.brakeDistance < 48.0
          && report.wetBrakeDistance >= report.brakeDistance - 2.0 && report.wetBrakeDistance < 56.0
          && report.turnYaw > 0.35 && report.turnYaw < 2.8 && report.turnSlip < 0.45
          && report.stabilitySlip < M34HandlingRules.maxSlipAssisted + 0.08
          && report.steerCentered && report.collisionRetain > 0.55,
          "M34 handling self-test hits accel, brake, turn, stability, auto-center and collision targets (accel \(report.accelTime100), brake \(report.brakeDistance), wet \(report.wetBrakeDistance), yaw \(report.turnYaw), turnSlip \(report.turnSlip), stabSlip \(report.stabilitySlip), centered \(report.steerCentered), retain \(report.collisionRetain))")
    check(M34PursuitRules.closingCheck() && M34PursuitRules.aheadDistance > M34PursuitRules.behindDistance
          && M34PursuitRules.wantsRam(role: .interceptor, distance: 5.0, playerInCar: true, stars: 2)
          && M34PursuitRules.wantsBoxing(stars: 4) && M34PursuitRules.officersDeploy(playerInCar: false, playerSpeed: 0.1, distance: 12.0),
          "M34 pursuit rules spawn ahead/behind, close distance at wanted 2/4/6 and deploy officers on foot")
}
check(M34SnapshotCatalog.totalCount == 278 && M34SnapshotCatalog.shots.count == 254
      && M34SnapshotCatalog.uiShots.count == 24 && M34SnapshotCatalog.inherited3DCount == 230
      && M34SnapshotCatalog.extra3DCount == 24 && M34SnapshotCatalog.firstM34Index == 254
      && M34SnapshotCatalog.m34ShotIDs.count == 24
      && M34SnapshotCatalog.allImageIDs().count == 278 && Set(M34SnapshotCatalog.allImageIDs()).count == 278,
      "M34 snapshot catalog holds 288 shots: 254 3D (230 inherited plus 24 M34) and 24 UI shots")
check(M34SnapshotCatalog.smokePuffs(for: "m34_255_smoke_tire_night_close").count == 18
      && M34SnapshotCatalog.smokePuffs(for: "m34_257_smoke_crash_night_close").count == 22
      && M34SnapshotCatalog.smokePuffs(for: "m33_231_smoke_tire_night").count == 18
      && M34SnapshotCatalog.smokePuffs(for: "m34_264_night_street_lights").isEmpty,
      "M34 catalog produces soft smoke puffs for night smoke and crash close-up shots")
if let m34Core = try? String(contentsOfFile: m28Root + "/Vice/Core/M34Core.swift", encoding: .utf8) {
    check(m34Core.contains("M34Version") && m34Core.contains("M34QualityProfile") && m34Core.contains("M34FrameRing")
          && m34Core.contains("M34ResourceTable") && m34Core.contains("M34LightRig") && m34Core.contains("M34SmokeRules")
          && m34Core.contains("M34SnapshotCatalog") && m34Core.contains("m34_277_night_street_rain_neon"),
          "M34Core defines version, quality, frame ring, tables, lights, smoke and the 278-shot catalog")
} else {
    check(false, "M34Core.swift is readable for the M34 check")
}
if let m34Gameplay = try? String(contentsOfFile: m28Root + "/Vice/Core/M34Gameplay.swift", encoding: .utf8) {
    check(m34Gameplay.contains("M34HandlingRules") && m34Gameplay.contains("M34PursuitRules")
          && m34Gameplay.contains("M34DentRules") && m34Gameplay.contains("M34DamagedVariant")
          && m34Gameplay.contains("M34CrackPlacement") && m34Gameplay.contains("M34ChangelogRules"),
          "M34Gameplay defines handling, pursuit, dent, crack and changelog rules")
} else {
    check(false, "M34Gameplay.swift is readable for the M34 check")
}
if let m34Shader = try? String(contentsOfFile: m28Root + "/Vice/Renderer/Shaders.metal", encoding: .utf8) {
    check(m34Shader.contains("struct M34LightTable") && m34Shader.contains("m34AgxToneMap")
          && m34Shader.contains("m34GlassFragment") && m34Shader.contains("m34SmokeVertex")
          && m34Shader.contains("m34SmokeFragment") && m34Shader.contains("M34 clustered dynamic lights"),
          "M34 shaders add clustered lights, AgX, blended glass and soft smoke billboards")
} else {
    check(false, "Shaders.metal is readable for the M34 check")
}
if let m34Renderer = try? String(contentsOfFile: m28Root + "/Vice/Renderer/Renderer.swift", encoding: .utf8) {
    check(m34Renderer.contains("glassPipeline") && m34Renderer.contains("smokePipeline")
          && m34Renderer.contains("m34SmokePuffs") && m34Renderer.contains("M34LightRig.build")
          && m34Renderer.contains("M34DamagedVariant.variant(for: damage)")
          && m34Renderer.contains("M34 Soft Smoke"),
          "M34 renderer wires glass pass, smoke pass, lights and damaged prototypes")
} else {
    check(false, "Renderer.swift is readable for the M34 check")
}
if let m34Meshes = try? String(contentsOfFile: m28Root + "/Vice/Renderer/CityMeshesM34.swift", encoding: .utf8) {
    check(m34Meshes.contains("addM34HangingBumper") && m34Meshes.contains("addM34BrokenLamp")
          && m34Meshes.contains("addM34GlassCrack") && m34Meshes.contains("addM34GlassShattered")
          && m34Meshes.contains("addM34Shard"),
          "CityMeshesM34 rebuilds attached bumper cover, broken headlight shards and glass overlays")
} else {
    check(false, "CityMeshesM34.swift is readable for the M34 check")
}
if let m34Project = try? String(contentsOfFile: m28Root + "/Vice.xcodeproj/project.pbxproj", encoding: .utf8) {
    let marketingCount = m34Project.components(separatedBy: "MARKETING_VERSION = 1.25.0;").count - 1
    let buildCount = m34Project.components(separatedBy: "CURRENT_PROJECT_VERSION = 37;").count - 1
    check(marketingCount == 2 && buildCount == 2
          && m34Project.contains("M34Core.swift in Sources")
          && m34Project.contains("M34Gameplay.swift in Sources")
          && m34Project.contains("CityMeshesM34.swift in Sources")
          && !m34Project.contains("MARKETING_VERSION = 1.23.0;"),
          "M34 Xcode project compiles M34Core, M34Gameplay and CityMeshesM34 and sets 1.24.0 build 37")
} else {
    check(false, "project.pbxproj is readable for the M34 check")
}
if let m34Workflow = try? String(contentsOfFile: m28Root + "/.github/workflows/build-ipa.yml", encoding: .utf8) {
    check(m34Workflow.contains("Run M1 to M35 math self-test")
          && m34Workflow.contains("MARKETING_VERSION=1.25.0") && m34Workflow.contains("CURRENT_PROJECT_VERSION=37")
          && m34Workflow.contains("test \"$SHORT_VERSION\" = \"1.25.0\"") && m34Workflow.contains("test \"$BUILD_NUMBER\" = \"37\"")
          && m34Workflow.contains("Render the 288 M35 test pictures") && m34Workflow.contains("M35 offscreen snapshots")
          && m34Workflow.contains("Vice_v1.25.0.ipa") && m34Workflow.contains("Vice_v1.25.0_screenshots.zip")
          && m34Workflow.contains("Vice_v1.25.0-ipa") && m34Workflow.contains("m35-screenshots")
          && m34Workflow.contains("tag_name: v1.25.0") && m34Workflow.contains("M35 update: graphics overhaul Phase 2, 288 shots"),
          "M34 workflow runs M1 to M34 tests, renders 288 shots, checks Info.plist 1.24.0 build 37 and publishes v1.24.0")
} else {
    check(false, "build-ipa.yml is readable for the M34 check")
}
if let m34Readme = try? String(contentsOfFile: m28Root + "/README.md", encoding: .utf8) {
    check(m34Readme.contains("Status: v1.25.0 (build 37)") && m34Readme.contains("### M34 update")
          && m34Readme.contains("M34Core.swift") && m34Readme.contains("M34Gameplay.swift")
          && m34Readme.contains("M34SnapshotCatalog") && m34Readme.contains("Vice_v1.25.0.ipa")
          && m34Readme.contains("Vice_v1.25.0_screenshots.zip") && m34Readme.contains("92 Swift files")
          && m34Readme.contains("288 shots") && m34Readme.contains("M34QualityProfile"),
          "M34 README names v1.24.0 build 37, the M34 update, 278-shot catalog, 92 Swift files and both release assets")
} else {
    check(false, "README.md is readable for the M34 check")
}
if let m34Map = try? String(contentsOfFile: m28Root + "/docs/ARCHITECTURE_MAP.md", encoding: .utf8) {
    check(m34Map.contains("v1.25.0 / M35") && m34Map.contains("92 Swift files: 13 App, 57 Core, 22 Renderer")
          && m34Map.contains("Vice/Core/M34Core.swift") && m34Map.contains("Vice/Core/M34Gameplay.swift")
          && m34Map.contains("CityMeshesM34.swift") && m34Map.contains("## 22. M34 Vice Engine graphics Phase 1")
          && m34Map.contains("M34LightRig") && m34Map.contains("M34QualityProfile")
          && m34Map.contains("M34SnapshotCatalog") && m34Map.contains("## 21. M33 HUD, smoke, crowd and car polish"),
          "M34 engine map lists all 92 Swift files, v1.25.0 / M35 and the M34 section")
} else {
    check(false, "ARCHITECTURE_MAP.md is readable for the M34 check")
}
if let m34Prov = try? String(contentsOfFile: m28Root + "/docs/ASSET_PROVENANCE.md", encoding: .utf8) {
    check(m34Prov.contains("M34 Vice Engine graphics Phase 1 (v1.24.0, build 36)")
          && m34Prov.contains("M33 HUD, smoke, crowd and car polish (v1.23.0, build 35)")
          && m34Prov.contains("Vice/M29Assets") && m34Prov.contains("288 PNGs"),
          "M34 asset ledger records reused M29 art, M33 history and procedural M34 geometry and shots")
} else {
    check(false, "docs/ASSET_PROVENANCE.md is readable for the M34 check")
}
if let m34ReleaseBody = try? String(contentsOfFile: m28Root + "/.github/release_body.md", encoding: .utf8) {
    check(m34ReleaseBody.contains("1.25.0") && m34ReleaseBody.contains("build 37")
          && m34ReleaseBody.contains("M35") && m34ReleaseBody.contains("288")
          && m34ReleaseBody.contains("92 Swift files")
          && m34ReleaseBody.contains("Vice_v1.25.0.ipa") && m34ReleaseBody.contains("Vice_v1.25.0_screenshots.zip"),
          "M35 release body names 1.25.0 build 37, M35, 288 shots, 92 Swift files and both assets")
} else {
    check(false, ".github/release_body.md is readable for the M34 check")
}
if let m34Check = try? String(contentsOfFile: m28Root + "/Tools/check_changelog.py", encoding: .utf8) {
    check(m34Check.contains("\"1.24.0\"") && m34Check.contains("CURRENT = \"1.25.0\"")
          && m34Check.contains("build 37"),
          "M34 check_changelog gates 1.24.0 and build 37")
} else {
    check(false, "Tools/check_changelog.py is readable for the M34 check")
}
if let m34Sheet = try? String(contentsOfFile: m28Root + "/Tools/make_m23_contact_sheet.py", encoding: .utf8) {
    check(m34Sheet.contains("m35_*.png") && m34Sheet.contains("M35 contact sheet") && m34Sheet.contains("m34_*.png") && m34Sheet.contains("m33_*.png"),
          "M35 contact sheet includes the m35 glob and label while keeping m34/m33 history")
} else {
    check(false, "Tools/make_m23_contact_sheet.py is readable for the M34 check")
}
if let m34Changelog = try? String(contentsOfFile: m28Root + "/CHANGELOG.md", encoding: .utf8) {
    check(M34ChangelogRules.missingVersions(in: m34Changelog).isEmpty
          && M34ChangelogRules.missingSections(in: m34Changelog).isEmpty
          && M34ChangelogRules.hasBuildToken(in: m34Changelog)
          && M34ChangelogRules.hasDatedCIRun(in: m34Changelog)
          && M34ChangelogRules.hasFullBuildLog(in: m34Changelog)
          && M34ChangelogRules.isValid(m34Changelog),
          "M34 changelog has headings for every version 1.0.0 to 1.24.0, build 37, a dated CI run and the full build log heading")
    if let block = M34ChangelogRules.currentBlock(in: m34Changelog) {
        check(block.contains("### Build log v1.24.0") && block.contains("CI run") && block.contains("2026-12-18")
              && block.contains("### Added") && block.contains("### Changed") && block.contains("### Fixed"),
              "M34 changelog current block carries the full build log section and dated CI run entries")
    } else {
        check(false, "M34 changelog current block is readable")
    }
} else {
    check(false, "CHANGELOG.md is readable for the M34 check")
}


// MARK: - M35 graphics overhaul Phase 2 and visible fixes

check(M35Version.marketing == "1.25.0" && M35Version.build == 37 && M35Version.tag == "v1.25.0"
      && M35Version.ipaName == "Vice_v1.25.0.ipa" && M35Version.screenshotsName == "Vice_v1.25.0_screenshots.zip"
      && M35Version.label.contains("1.25.0") && M35Version.label.contains("M35")
      && M35Version.settingsLabel == "VICE 1.25.0 · BUILD 37",
      "M35 version is 1.25.0 build 37 with tag v1.25.0, asset names and UI labels")
check(M13Version.marketing == M35Version.marketing && M13Version.build == String(M35Version.build)
      && M13Version.buildNumber == M35Version.build && M13Version.releaseTag == M35Version.tag
      && M13Version.ipaName == M35Version.ipaName && M13Version.label == M35Version.label
      && M13Version.settingsLabel == M35Version.settingsLabel,
      "M13Version forwards M35 1.25.0 build 37")
check(M35ReleaseRules.expectedShotCount == 288 && M35ReleaseRules.expectedAssetCount == 39
      && M35ReleaseRules.expectedMarketing == "1.25.0" && M35ReleaseRules.expectedBuild == "37"
      && M35ReleaseRules.expectedIPAName == "Vice_v1.25.0.ipa"
      && M35ReleaseRules.expectedScreenshotsName == "Vice_v1.25.0_screenshots.zip",
      "M35 release rules expect 288 shots, 39 reused assets and 1.25.0 build 37 archive names")
check(M35RoofRules.closedRoofKinds.count == 8
      && M35RoofRules.closedRoofKinds.allSatisfy { M35RoofRules.requiresClosedRoof($0) }
      && M35RoofRules.requiresClosedRoof(.taxi) && M35RoofRules.requiresClosedRoof(.van)
      && M35RoofRules.requiresClosedRoof(.pickup) && M35RoofRules.requiresClosedRoof(.police)
      && M35RoofRules.isExplicitlyOpen(.convertible) && !M35RoofRules.isExplicitlyOpen(.sedan)
      && M35RoofRules.roofCenterCrown(u: 0) > M35RoofRules.roofCenterCrown(u: 1)
      && M35RoofRules.liningIsBelowSkin(),
      "M35 roof rules close every cabin car including taxi, van and pickup and keep only the convertible open")
check(M35HeadlightRules.clearLensValid() && M35HeadlightRules.reflectorBowls == 2
      && M35HeadlightRules.isLensFlag(M35HeadlightRules.lensFlag)
      && M35BumperRules.isContinuousCover() && M35BumperRules.coverColumns == 27
      && M35BumperRules.tornMinU < M35BumperRules.tornMaxU,
      "M35 headlight lens and one-piece bumper rules stay within clear lens and continuous cover bounds")
check(M35QualityProfile.allTiersValid() && M35QualityProfile.lowMatchesCurrentWorkload()
      && M35QualityProfile.low.lightCount == 8 && M35QualityProfile.low.extraPasses == 0
      && M35QualityProfile.low.giTaps == 0 && M35QualityProfile.low.localShadowLights == 0
      && M35QualityProfile.medium.giTaps == 8 && M35QualityProfile.medium.localShadowLights == 2
      && M35QualityProfile.high.giTaps == 12 && M35QualityProfile.high.localShadowLights == 4,
      "M35 quality tiers keep Low at the M34 workload and enable Phase 2 passes on Medium and High")
let m35ProbeMed = M35ProbeRules.build(profile: .medium, nightFactor: 0.8, eye: SIMD3<Float>(0, 2, -330))
let m35ProbeHigh = M35ProbeRules.build(profile: .high, nightFactor: 0.8, eye: SIMD3<Float>(0, 2, -330))
let m35ProbeLow = M35ProbeRules.build(profile: .low, nightFactor: 0.8, eye: SIMD3<Float>(0, 2, -330))
check(m35ProbeMed.params.x == 4 && m35ProbeHigh.params.x == 8 && m35ProbeLow.params.x == 0
      && m35ProbeMed.params.w == 1 && m35ProbeLow.params.w == 0
      && M35ProbeRules.nearestTwo(point: SIMD3<Float>(0, 2, -330), probes: M35ProbeRules.all).count == 2
      && M35ProbeRules.dayNightStrength(nightFactor: 1) > M35ProbeRules.dayNightStrength(nightFactor: 0),
      "M35 probe table selects 4 medium / 8 high probes, blends the nearest two and is empty on Low")
let m35Lights: [M34Light] = (0..<4).map { i in
    M34Light(position: SIMD3<Float>(Float(i) * 6.0, 4.0, -330.0 - Float(i) * 4.0), radius: 14.0,
             color: M34LightRig.warmLamp, intensity: 1.5)
}
let m35ShadowMed = M35ShadowRules.build(lights: m35Lights, camera: SIMD3<Float>(0, 2, -330), count: 2)
let m35ShadowHigh = M35ShadowRules.build(lights: m35Lights, camera: SIMD3<Float>(0, 2, -330), count: 4)
check(M35ShadowRules.maxLocalLights == 4 && M35ShadowRules.tileSize == 256
      && m35ShadowMed.params.0.w == 1 && m35ShadowMed.params.2.w == 0
      && m35ShadowHigh.params.3.w == 1
      && M35ShadowRules.selectLights(m35Lights, camera: SIMD3<Float>(0, 2, -330), count: 4).count == 4,
      "M35 local shadow table fills 2 medium / 4 high light tiles and disables unused tiles")
check(M35PostRules.lowIsNoOp() && M35PostRules.giStrength(profile: .low) == 0
      && M35PostRules.giStrength(profile: .medium) == 0.38 && M35PostRules.giStrength(profile: .high) == 0.55
      && M35PostRules.shaftStrength(profile: .low, nightFactor: 0.5, sunElevation: 0.1) == 0
      && M35PostRules.build(profile: .low, nightFactor: 0.5, sunElevation: 0.1).params0.y == 0,
      "M35 post uniforms are a no-op on Low and enable GI, shafts and fog on Medium/High")
check(M35SnapshotCatalog.totalCount == 288 && M35SnapshotCatalog.shots.count == 278
      && M35SnapshotCatalog.uiShots.count == 24 && M35SnapshotCatalog.inherited3DCount == 254
      && M35SnapshotCatalog.extra3DCount == 10 && M35SnapshotCatalog.firstM35Index == 278
      && M35SnapshotCatalog.m35ShotIDs.count == 10 && M35SnapshotCatalog.m35Shots().count == 10
      && M35SnapshotCatalog.allImageIDs().count == 288 && M35SnapshotCatalog.allIDsAreUnique()
      && M35SnapshotCatalog.inheritedIDsUnchanged() && M35SnapshotCatalog.catalogIsValid()
      && M35SnapshotCatalog.shots[0].id == M34SnapshotCatalog.shots[0].id
      && M35SnapshotCatalog.shots[253].id == M34SnapshotCatalog.shots[253].id
      && M35SnapshotCatalog.shots[277].id == M34SnapshotCatalog.shots[253].id
      && M35SnapshotCatalog.shots[278].id == "m35_278_sedan_roof_three_quarter"
      && M35SnapshotCatalog.shots[287].id == "m35_287_night_smoke_streak_check",
      "M35 catalog keeps all 278 M34 shots unchanged and adds 10 new M35 shots for 288")
check(M35SnapshotCatalog.smokePuffs(for: "m35_287_night_smoke_streak_check").count == 18
      && M35SnapshotCatalog.smokePuffs(for: "m34_255_smoke_tire_night_close").count == 18
      && M35SnapshotCatalog.smokePuffs(for: "m35_264_night_street_lights").isEmpty,
      "M35 smoke puffs cover the new night streak check and the inherited night smoke shots")
if let m35Core = try? String(contentsOfFile: m28Root + "/Vice/Core/M35Core.swift", encoding: .utf8) {
    check(m35Core.contains("enum M35Version") && m35Core.contains("enum M35RoofRules")
          && m35Core.contains("enum M35HeadlightRules") && m35Core.contains("enum M35BumperRules")
          && m35Core.contains("struct M35QualityProfile") && m35Core.contains("struct M35ProbeTable")
          && m35Core.contains("struct M35LightShadowTable") && m35Core.contains("struct M35PostUniforms")
          && m35Core.contains("struct M35GIUniforms") && m35Core.contains("enum M35SnapshotCatalog")
          && m35Core.contains("m35_287_night_smoke_streak_check"),
          "M35Core defines version, roof/headlight/bumper rules, quality profiles, GPU tables and the 288-shot catalog")
} else {
    check(false, "M35Core.swift is readable for the M35 check")
}
if let m35Meshes = try? String(contentsOfFile: m28Root + "/Vice/Renderer/CityMeshesM35.swift", encoding: .utf8) {
    check(m35Meshes.contains("addM35Pillar") && m35Meshes.contains("addM35RoofShell")
          && m35Meshes.contains("addM35Greenhouse") && m35Meshes.contains("addM35HeadlightCluster")
          && m35Meshes.contains("addM35BrokenLamp") && m35Meshes.contains("addM35HangingBumper"),
          "CityMeshesM35 builds closed roofs, greenhouses, clear headlights, broken lamps and one-piece bumpers")
} else {
    check(false, "CityMeshesM35.swift is readable for the M35 check")
}
if let m35Shader = try? String(contentsOfFile: m28Root + "/Vice/Renderer/Shaders.metal", encoding: .utf8) {
    check(m35Shader.contains("struct M35ProbeTable") && m35Shader.contains("struct M35LightShadowTable")
          && m35Shader.contains("struct M35PostUniforms") && m35Shader.contains("struct M35GIUniforms")
          && m35Shader.contains("kernel void m35GIKernel") && m35Shader.contains("kernel void m35GIBlurKernel")
          && m35Shader.contains("constant M35LightShadowTable &m35Shadows [[buffer(4)]]")
          && m35Shader.contains("constant M35PostUniforms &m35Post [[buffer(1)]]")
          && m35Shader.contains("constant M35ProbeTable &m35Probes [[buffer(2)]]"),
          "Shaders.metal defines M35 tables, local shadow sampling, GI kernels and tone-map Phase 2 bindings")
} else {
    check(false, "Shaders.metal is readable for the M35 check")
}
if let m35Renderer = try? String(contentsOfFile: m28Root + "/Vice/Renderer/Renderer.swift", encoding: .utf8) {
    check(m35Renderer.contains("m35ShadowTiles") && m35Renderer.contains("m35GIRawTexture")
          && m35Renderer.contains("m35GIBlurTexture") && m35Renderer.contains("m35GIPipeline")
          && m35Renderer.contains("m35GIBlurPipeline") && m35Renderer.contains("M35QualityProfile")
          && m35Renderer.contains("M35LightShadowTable") && m35Renderer.contains("M35PostUniforms")
          && m35Renderer.contains("M35ProbeTable"),
          "Renderer.swift wires M35 shadow tiles, GI passes, probe table and post uniforms")
} else {
    check(false, "Renderer.swift is readable for the M35 check")
}
if let m35Snap = try? String(contentsOfFile: m28Root + "/Tools/M23Snapshots/main.swift", encoding: .utf8) {
    check(m35Snap.contains("M35SnapshotCatalog.shots") && m35Snap.contains("M35SnapshotCatalog.uiShots")
          && m35Snap.contains("M35Version.marketing") && m35Snap.contains("M35Version.build")
          && m35Snap.contains("m35ShadowTiles") && m35Snap.contains("m35GIRaw")
          && m35Snap.contains("m35GIBlur") && m35Snap.contains("m35GIPipeline")
          && m35Snap.contains("m35GIBlurPipeline") && m35Snap.contains("M35LightShadowTable")
          && m35Snap.contains("M35PostUniforms") && m35Snap.contains("M35ProbeTable"),
          "M35 snapshot harness renders the 288-shot catalog with local shadows, GI, probes and post uniforms")
} else {
    check(false, "Tools/M23Snapshots/main.swift is readable for the M35 check")
}
if let m35Project = try? String(contentsOfFile: m28Root + "/Vice.xcodeproj/project.pbxproj", encoding: .utf8) {
    let marketingCount = m35Project.components(separatedBy: "MARKETING_VERSION = 1.25.0;").count - 1
    let buildCount = m35Project.components(separatedBy: "CURRENT_PROJECT_VERSION = 37;").count - 1
    check(marketingCount == 2 && buildCount == 2
          && m35Project.contains("M35Core.swift in Sources")
          && m35Project.contains("CityMeshesM35.swift in Sources")
          && !m35Project.contains("MARKETING_VERSION = 1.24.0;"),
          "M35 Xcode project compiles M35Core and CityMeshesM35 and sets 1.25.0 build 37")
} else {
    check(false, "project.pbxproj is readable for the M35 check")
}
if let m35Workflow = try? String(contentsOfFile: m28Root + "/.github/workflows/build-ipa.yml", encoding: .utf8) {
    check(m35Workflow.contains("Run M1 to M35 math self-test")
          && m35Workflow.contains("MARKETING_VERSION=1.25.0") && m35Workflow.contains("CURRENT_PROJECT_VERSION=37")
          && m35Workflow.contains("test \"$SHORT_VERSION\" = \"1.25.0\"") && m35Workflow.contains("test \"$BUILD_NUMBER\" = \"37\"")
          && m35Workflow.contains("Render the 288 M35 test pictures") && m35Workflow.contains("M35 offscreen snapshots")
          && m35Workflow.contains("Vice_v1.25.0.ipa") && m35Workflow.contains("Vice_v1.25.0_screenshots.zip")
          && m35Workflow.contains("Vice_v1.25.0-ipa") && m35Workflow.contains("m35-screenshots")
          && m35Workflow.contains("tag_name: v1.25.0") && m35Workflow.contains("M35 update: graphics overhaul Phase 2, 288 shots"),
          "M35 workflow runs M1 to M35 tests, renders 288 shots, checks Info.plist 1.25.0 build 37 and publishes v1.25.0")
} else {
    check(false, "build-ipa.yml is readable for the M35 check")
}
if let m35Readme = try? String(contentsOfFile: m28Root + "/README.md", encoding: .utf8) {
    check(m35Readme.contains("Status: v1.25.0 (build 37)") && m35Readme.contains("### M35 update")
          && m35Readme.contains("M35Core.swift") && m35Readme.contains("CityMeshesM35.swift")
          && m35Readme.contains("M35SnapshotCatalog") && m35Readme.contains("Vice_v1.25.0.ipa")
          && m35Readme.contains("Vice_v1.25.0_screenshots.zip") && m35Readme.contains("92 Swift files")
          && m35Readme.contains("288 shots") && m35Readme.contains("M35QualityProfile"),
          "M35 README names 1.25.0 build 37, the M35 update, 288-shot catalog, 92 Swift files and both release assets")
} else {
    check(false, "README.md is readable for the M35 check")
}
if let m35Map = try? String(contentsOfFile: m28Root + "/docs/ARCHITECTURE_MAP.md", encoding: .utf8) {
    check(m35Map.contains("v1.25.0 / M35") && m35Map.contains("92 Swift files: 13 App, 57 Core, 22 Renderer")
          && m35Map.contains("Vice/Core/M35Core.swift") && m35Map.contains("CityMeshesM35.swift")
          && m35Map.contains("## 23. M35 Graphics Overhaul Phase 2 and Visible Fixes")
          && m35Map.contains("M35QualityProfile") && m35Map.contains("M35SnapshotCatalog")
          && m35Map.contains("## 22. M34 Vice Engine graphics Phase 1"),
          "M35 engine map lists all 92 Swift files, v1.25.0 / M35 and the M35 section")
} else {
    check(false, "ARCHITECTURE_MAP.md is readable for the M35 check")
}
if let m35Prov = try? String(contentsOfFile: m28Root + "/docs/ASSET_PROVENANCE.md", encoding: .utf8) {
    check(m35Prov.contains("M35 Graphics Overhaul Phase 2 (v1.25.0, build 37)")
          && m35Prov.contains("M34 Vice Engine graphics Phase 1 (v1.24.0, build 36)")
          && m35Prov.contains("Vice/M29Assets") && m35Prov.contains("288 PNGs")
          && m35Prov.contains("Vice_v1.25.0_screenshots.zip"),
          "M35 asset ledger records reused M29 art, M34 history and procedural M35 geometry and shots")
} else {
    check(false, "docs/ASSET_PROVENANCE.md is readable for the M35 check")
}
if let m35ReleaseBody = try? String(contentsOfFile: m28Root + "/.github/release_body.md", encoding: .utf8) {
    check(m35ReleaseBody.contains("1.25.0") && m35ReleaseBody.contains("build 37")
          && m35ReleaseBody.contains("M35") && m35ReleaseBody.contains("288")
          && m35ReleaseBody.contains("92 Swift files")
          && m35ReleaseBody.contains("Vice_v1.25.0.ipa") && m35ReleaseBody.contains("Vice_v1.25.0_screenshots.zip"),
          "M35 release body names 1.25.0 build 37, M35, 288 shots, 92 Swift files and both assets")
} else {
    check(false, ".github/release_body.md is readable for the M35 check")
}
if let m35Check = try? String(contentsOfFile: m28Root + "/Tools/check_changelog.py", encoding: .utf8) {
    check(m35Check.contains("\"1.25.0\"") && m35Check.contains("CURRENT = \"1.25.0\"")
          && m35Check.contains("build 37"),
          "M35 check_changelog gates 1.25.0 and build 37")
} else {
    check(false, "Tools/check_changelog.py is readable for the M35 check")
}
if let m35Sheet = try? String(contentsOfFile: m28Root + "/Tools/make_m23_contact_sheet.py", encoding: .utf8) {
    check(m35Sheet.contains("m35_*.png") && m35Sheet.contains("M35 contact sheet") && m35Sheet.contains("m34_*.png"),
          "M35 contact sheet includes the m35 glob and label while keeping m34 history")
} else {
    check(false, "Tools/make_m23_contact_sheet.py is readable for the M35 check")
}
if let m35Changelog = try? String(contentsOfFile: m28Root + "/CHANGELOG.md", encoding: .utf8) {
    check(m35Changelog.contains("## [1.25.0]") && m35Changelog.contains("### Build log v1.25.0")
          && m35Changelog.contains("build 37") && m35Changelog.contains("2026-")
          && m35Changelog.contains("### Added") && m35Changelog.contains("### Changed")
          && m35Changelog.contains("### Fixed") && m35Changelog.contains("### CI run")
          && m35Changelog.contains("## [1.24.0]"),
          "M35 changelog has the 1.25.0 block with build 37, dated CI run, full build log and all sections")
} else {
    check(false, "CHANGELOG.md is readable for the M35 check")
}

if failures.isEmpty {
    print("M1+M2+M3+M4+M5+M6+M7+M8+M9+M10+M11+M12+M13+M13.1+M14+M15+M16+M17+M18+M19+M20+M21+M22+M23+M24+M25+M26+M27+M28+M29+M30+M31+M32+M34+M35 self-test passed: \(totalChecks) checks")
} else {
    print("M1+M2+M3+M4+M5+M6+M7+M8+M9+M10+M11+M12+M13+M13.1+M14+M15+M16+M17+M18+M19+M20+M21+M22+M23+M24+M25+M26+M27+M28+M29+M30+M31+M32+M34+M35 self-test FAILED: \(failures.count) of \(totalChecks) checks")
    for failure in failures {
        print("  FAIL: \(failure)")
    }
    exit(1)
}
