import Darwin
import Foundation
import simd

// M1 pure-math self-test. Runs on macOS CI with swiftc, without a simulator or
// a Metal device. It checks the Swift/Metal uniform layouts, cascade fitting
// and texel snapping, sky presets, auto-exposure math, and the settings store.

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
checkEqual(PassKind.allCases.count, 7, "seven timed passes")
checkEqual(PassStamp.sampleCount, 14, "fourteen GPU timestamp samples")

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

if failures.isEmpty {
    print("M1 self-test passed: \(totalChecks) checks")
} else {
    print("M1 self-test FAILED: \(failures.count) of \(totalChecks) checks")
    for failure in failures {
        print("  FAIL: \(failure)")
    }
    exit(1)
}
