import Darwin
import Foundation
import simd

// M1 + M2 pure-math self-test. Runs on macOS CI with swiftc, without a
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

func checkEqual<T: Equatable>(_ value: T, _ expected: T, _ name: String) {
    totalChecks += 1
    if value != expected {
        failures.append("\(name): got \(value), expected \(expected)")
    }
}

// MARK: - Uniform layout

checkEqual(MemoryLayout<FrameUniforms>.stride, 1008, "FrameUniforms stride is 1008")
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
checkEqual(skyStates.count, 3, "three sky presets")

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

checkEqual(RenderSettings().sky, SkyPreset.night, "default sky is night for the neon street")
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

if failures.isEmpty {
    print("M1+M2 self-test passed: \(totalChecks) checks")
} else {
    print("M1+M2 self-test FAILED: \(failures.count) of \(totalChecks) checks")
    for failure in failures {
        print("  FAIL: \(failure)")
    }
    exit(1)
}
