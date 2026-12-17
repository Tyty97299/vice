import Foundation
import simd

// MARK: - M25 version and release rules

/// M25 (v1.15.0, build 27): visual polish pass. Every fix lives in the
/// shared shaders, renderer, character builder and city meshes the iPhone
/// app uses, and the snapshot harness renders through the same passes.
enum M25Version {
    static let marketing = "1.15.0"
    static let build = 27
    static let label = "VICE 1.15.0 · M25"
    static let settingsLabel = "VICE 1.15.0 · BUILD 27"
    static let tag = "v1.15.0"
    static let ipaName = "Vice_v1.15.0.ipa"
    static let screenshotsName = "Vice_v1.15.0_screenshots.zip"
}

enum M25ReleaseRules {
    static let expectedBundleID = "com.tyty97299.vice"
    static let expectedMarketing = M25Version.marketing
    static let expectedBuild = String(M25Version.build)
    static let expectedIPAName = M25Version.ipaName
    static let expectedScreenshotsName = M25Version.screenshotsName
    static let minimumIPABytes = 100_000
    static let maximumIPABytes = 150 * 1024 * 1024
    static let minimumScreenshotZipBytes = 1_000_000
    static let maximumScreenshotZipBytes = 300 * 1024 * 1024
    static let maximumAppBytes = M16PerformanceGuard.maxAppBytes

    static func ipaSizeIsHealthy(_ bytes: Int) -> Bool {
        bytes > minimumIPABytes && bytes < maximumIPABytes
    }

    static func screenshotZipIsHealthy(_ bytes: Int) -> Bool {
        bytes > minimumScreenshotZipBytes && bytes < maximumScreenshotZipBytes
    }

    static func bundleIsCurrent(identifier: String, marketing: String, build: String) -> Bool {
        identifier == expectedBundleID && marketing == expectedMarketing && build == expectedBuild
    }

    static func ipaNameMatches(_ name: String, marketing: String) -> Bool {
        name == "Vice_v\(marketing).ipa"
    }

    static func screenshotsNameMatches(_ name: String, marketing: String) -> Bool {
        name == "Vice_v\(marketing)_screenshots.zip"
    }

    static func releaseAssetNames() -> [String] {
        [M25Version.ipaName, M25Version.screenshotsName]
    }

    static func releaseTitle() -> String {
        "Vice \(M25Version.marketing) (build \(M25Version.build))"
    }
}

// MARK: - M25 material and atlas rules

/// M25 adds two clean atlases and one soft light-pool flag:
/// - flag 25: soft radial light pool, discarded in daylight.
/// - flag 28: clean sign atlas (one word/logo per cell, clamped UVs).
/// - flag 13: skin, with face atlas UVs on the head.
enum M25MaterialRules {
    static let poolFlag: Float = 25.0
    static let signFlag: Float = 28.0
    static let faceFlag: Float = 13.0
    static let signAtlasColumns = 4
    static let signAtlasRows = 4
    static let signCellCount = signAtlasColumns * signAtlasRows
    static let faceAtlasColumns = 4
    static let faceAtlasRows = 2
    static let faceCellCount = faceAtlasColumns * faceAtlasRows
    static let signAtlasHighName = "M25SignAtlasHigh"
    static let signAtlasLowName = "M25SignAtlasLow"
    static let faceAtlasHighName = "M25FaceAtlasHigh"
    static let faceAtlasLowName = "M25FaceAtlasLow"
    static let signWords: [String] = [
        "LUNA BOUTIQUE", "TIDE MART", "PALMS HARDWARE", "MARISOL GARAGE",
        "OPEN", "MARISOL BEACH", "MARISOL", "VICE", "CORAL", "LUNA",
        "PALMS", "TIDE", "OCEAN", "DECO", "SOLAR", "AURA"
    ]
    static let poolRadius: Float = 2.4
    static let poolStrength: Float = 0.85
    static let poolNightGateMin: Float = 0.08
    static let poolNightGateMax: Float = 0.42
    static let signEmissive: Float = 1.15
    static let signEmissiveNightBoost: Float = 1.20
    static let signWearStrength: Float = 0.08
    static let faceAtlasMix: Float = 1.0
    static let faceNormalStrength: Float = 0.35

    static func signAtlasName(for quality: GraphicsQuality) -> String {
        switch quality.tier {
        case .low, .medium: return signAtlasLowName
        case .high: return signAtlasHighName
        }
    }

    static func faceAtlasName(for quality: GraphicsQuality) -> String {
        switch quality.tier {
        case .low, .medium: return faceAtlasLowName
        case .high: return faceAtlasHighName
        }
    }

    static func signAtlasDimension(for quality: GraphicsQuality) -> Int {
        quality.tier == .high ? 1024 : 512
    }

    static func faceAtlasWidth(for quality: GraphicsQuality) -> Int {
        quality.tier == .high ? 1024 : 512
    }

    static func faceAtlasHeight(for quality: GraphicsQuality) -> Int {
        quality.tier == .high ? 512 : 256
    }

    static func signCellRect(_ index: Int) -> (u0: Float, v0: Float, u1: Float, v1: Float) {
        let clamped = ((index % signCellCount) + signCellCount) % signCellCount
        let col = clamped % signAtlasColumns
        let row = clamped / signAtlasColumns
        let du = 1.0 / Float(signAtlasColumns)
        let dv = 1.0 / Float(signAtlasRows)
        let u0 = Float(col) * du
        let v0 = Float(row) * dv
        return (u0, v0, u0 + du, v0 + dv)
    }

    static func faceCellRect(style: Int) -> (u0: Float, v0: Float, u1: Float, v1: Float) {
        let clamped = ((style % faceCellCount) + faceCellCount) % faceCellCount
        let col = clamped % faceAtlasColumns
        let row = clamped / faceAtlasColumns
        let du = 1.0 / Float(faceAtlasColumns)
        let dv = 1.0 / Float(faceAtlasRows)
        let u0 = Float(col) * du
        let v0 = Float(row) * dv
        return (u0, v0, u0 + du, v0 + dv)
    }

    static func signCellIndex(for text: String) -> Int? {
        let upper = text.uppercased()
        return signWords.firstIndex(of: upper)
    }

    static func signCellIndex(forWordIndex wordIndex: Int) -> Int {
        // CityProto.signWords starts at cell 6 (MARISOL) and runs to cell 15 (AURA).
        let base = 6
        let count = CityProto.signWords.count
        let clamped = ((wordIndex % count) + count) % count
        return min(base + clamped, signCellCount - 1)
    }

    static func isPoolFlag(_ flag: Float) -> Bool {
        abs(flag - poolFlag) < 0.25
    }

    static func isSignFlag(_ flag: Float) -> Bool {
        abs(flag - signFlag) < 0.25
    }

    static func isFaceFlag(_ flag: Float) -> Bool {
        abs(flag - faceFlag) < 0.25
    }
}

// MARK: - M25 lighting rules

struct M25Lighting: Equatable {
    let goldenHour: Float
    let keyWarmth: Float
    let bloomIntensity: Float
    let bloomThreshold: Float
    let fogDensity: Float
    let fogColor: SIMD3<Float>
    let ssaoStrength: Float
    let contactShadowStrength: Float
    let nightFactor: Float
}

/// M25 lighting: raise the bloom threshold, shrink the halo radius and keep
/// lamp lenses small so signs and lit text stay readable at night.
enum M25LightingRules {
    static let ssaoRadius: Float = 0.85
    static let ssaoBias: Float = 0.020
    static let ssaoIntensity: Float = 1.45
    static let ssaoIndirectStrength: Float = 1.0
    static let ssaoDirectStrength: Float = 0.50
    static let contactShadowStrength: Float = 0.0
    static let contactShadowRadius: Float = 1.0
    static let contactShadowHeight: Float = 0.12
    static let bloomThreshold: Float = 1.20
    static let bloomIntensityBase: Float = 0.55
    static let bloomNightBoost: Float = 0.25
    static let bloomGoldenBoost: Float = 0.10
    static let bloomRainBoost: Float = 0.12
    static let bloomCompositeBase: Float = 0.70
    static let bloomCompositeNight: Float = 0.10
    static let bloomCompositeNightSq: Float = 0.04
    static let bloomCompositeRain: Float = 0.12
    static let lampEmissive: Float = 3.0
    static let lampEmissiveNightBoost: Float = 1.15
    static let neonNightBoost: Float = 1.10
    static let headlightNightBoost: Float = 1.25
    static let litWindowNightBoost: Float = 1.20
    static let fogStartDistance: Float = M24FogRules.fogStartDistance

    static func ssaoSamples(for quality: GraphicsQuality) -> Int {
        switch quality {
        case .low: return 10
        case .medium: return 14
        case .high, .ultra: return 20
        }
    }

    static func bloomMipCount(for quality: GraphicsQuality) -> Int {
        switch quality.tier {
        case .low, .medium: return 3
        case .high: return 4
        }
    }

    static func goldenWeight(sunElevation: Float) -> Float {
        let d = (sunElevation - 0.18) / 0.20
        return expf(-d * d)
    }

    static func lighting(
        timeOfDay: Float,
        nightFactor: Float,
        sunElevation: Float,
        rain: Float,
        quality: GraphicsQuality
    ) -> M25Lighting {
        let night = min(max(nightFactor.isFinite ? nightFactor : 0.0, 0.0), 1.0)
        let golden = goldenWeight(sunElevation: sunElevation)
        let wet = min(max(rain.isFinite ? rain : 0.0, 0.0), 1.0)
        let fogDensity = M24FogRules.fogDensity(
            nightFactor: night, goldenHour: golden, rain: wet, quality: quality
        )
        let fogColor = M24FogRules.fogColor(nightFactor: night, goldenHour: golden)
        let bloom = bloomIntensity(nightFactor: night, goldenHour: golden, rain: wet, quality: quality)
        let keyWarmth = min(max(0.55 * golden + 0.15 * (1.0 - night) - 0.10 * night, 0.0), 1.0)
        let ssaoStrength = ssaoIntensity * (quality == .low ? 0.85 : 1.0)
        _ = timeOfDay
        return M25Lighting(
            goldenHour: golden,
            keyWarmth: keyWarmth,
            bloomIntensity: bloom,
            bloomThreshold: bloomThreshold,
            fogDensity: fogDensity,
            fogColor: fogColor,
            ssaoStrength: ssaoStrength,
            contactShadowStrength: contactShadowStrength,
            nightFactor: night
        )
    }

    static func bloomIntensity(
        nightFactor: Float,
        goldenHour: Float,
        rain: Float,
        quality: GraphicsQuality
    ) -> Float {
        let night = min(max(nightFactor.isFinite ? nightFactor : 0.0, 0.0), 1.0)
        let golden = min(max(goldenHour.isFinite ? goldenHour : 0.0, 0.0), 1.0)
        let wet = min(max(rain.isFinite ? rain : 0.0, 0.0), 1.0)
        let raw = bloomIntensityBase
            + bloomNightBoost * night
            + bloomGoldenBoost * golden
            + bloomRainBoost * wet
        let scale = M16PerformanceGuard.bloomIntensityScale(quality: quality, enabled: true)
        return raw * scale
    }

    static func bloomCompositeMultiplier(nightFactor: Float, rain: Float) -> Float {
        let night = min(max(nightFactor.isFinite ? nightFactor : 0.0, 0.0), 1.0)
        let wet = min(max(rain.isFinite ? rain : 0.0, 0.0), 1.0)
        return bloomCompositeBase
            + bloomCompositeNight * night
            + bloomCompositeNightSq * night * night
            + bloomCompositeRain * wet
    }

    static func lampBoost(nightFactor: Float) -> Float {
        1.0 + (lampEmissiveNightBoost - 1.0) * min(max(nightFactor, 0.0), 1.0)
    }

    static func neonBoost(nightFactor: Float) -> Float {
        1.0 + (neonNightBoost - 1.0) * min(max(nightFactor, 0.0), 1.0)
    }

    static func headlightBoost(nightFactor: Float) -> Float {
        1.0 + (headlightNightBoost - 1.0) * min(max(nightFactor, 0.0), 1.0)
    }

    static func litWindowBoost(nightFactor: Float) -> Float {
        1.0 + (litWindowNightBoost - 1.0) * min(max(nightFactor, 0.0), 1.0)
    }
}

// MARK: - M25 cloud rules

/// M25 clouds: soft billowing fbm with a low, wide shape and a gentle rim.
/// Kept in lockstep with the sky fragment shader. If the probe sky shot does
/// not read as soft clouds, `enabled` is set to false and the shader removes
/// the cloud layer entirely for a clean blue sky.
enum M25CloudRules {
    static let enabled = true
    static let uvScale: Float = 0.36
    static let warpScale: Float = 0.55
    static let warpStrength: Float = 0.65
    static let baseScale: Float = 0.95
    static let detailScale: Float = 2.10
    static let baseWeight: Float = 0.72
    static let detailWeight: Float = 0.28
    static let coverageDay: Float = 0.44
    static let coverageOvercast: Float = 0.30
    static let softnessDay: Float = 0.22
    static let softnessOvercast: Float = 0.28
    static let maxOpacity: Float = 0.72
    static let horizonFadeStart: Float = 0.02
    static let horizonFadeEnd: Float = 0.32

    static func coverage(cloudCover: Float) -> Float {
        let c = clamp01(cloudCover)
        return coverageDay + (coverageOvercast - coverageDay) * c
    }

    static func softness(cloudCover: Float) -> Float {
        let c = clamp01(cloudCover)
        return softnessDay + (softnessOvercast - softnessDay) * c
    }

    static func density(shape: Float, cloudCover: Float) -> Float {
        let lo = coverage(cloudCover: cloudCover)
        let hi = lo + softness(cloudCover: cloudCover)
        let t = clamp01((shape - lo) / max(hi - lo, 0.001))
        return t * t * (3.0 - 2.0 * t)
    }

    static func horizonFade(y: Float) -> Float {
        let up = smoothstep(horizonFadeStart, horizonFadeEnd, y)
        let top = 1.0 - smoothstep(0.85, 1.0, y) * 0.35
        return up * top
    }

    private static func clamp01(_ value: Float) -> Float {
        min(max(value.isFinite ? value : 0.0, 0.0), 1.0)
    }

    private static func smoothstep(_ edge0: Float, _ edge1: Float, _ x: Float) -> Float {
        let t = clamp01((x - edge0) / max(edge1 - edge0, 0.0001))
        return t * t * (3.0 - 2.0 * t)
    }
}

// MARK: - M25 snapshot catalog

/// M25 catalog: 161 shots. The 154 M24 shots keep their cameras and times
/// with m25_ ids, plus 7 new close-ups: face at 1.5 m, car front 3/4 at 3 m,
/// readable night sign, trash bin, hydrant, sidewalk artifact check and sky.
enum M25SnapshotCatalog {
    static let width = 1280
    static let height = 720
    static let gridDistrictCount = M24SnapshotCatalog.gridDistrictCount
    static let gridTimeCount = M24SnapshotCatalog.gridTimeCount
    static let gridCount = M24SnapshotCatalog.gridCount
    static let materialCloseUpCount = M24SnapshotCatalog.materialCloseUpCount
    static let debugViewCount = M24SnapshotCatalog.debugViewCount
    static let qualityPairCount = M24SnapshotCatalog.qualityPairCount
    static let qualityPairShotCount = M24SnapshotCatalog.qualityPairShotCount
    static let collisionCount = M24SnapshotCatalog.collisionCount
    static let closeUpCount = M24SnapshotCatalog.closeUpCount
    static let m25CloseUpCount = 7
    static let totalCount = M24SnapshotCatalog.totalCount + m25CloseUpCount
    static let expectedShotCount = 161
    static let groups: [String] = ["grid", "material", "debug", "qualityPair", "collision", "closeUp", "m25CloseUp"]
    static let m25CloseUpNames: [String] = [
        "face1_5m", "carFront3m", "nightSign", "trashBin", "hydrant", "sidewalkCheck", "skyClouds"
    ]
    static let timesOfDay = M24SnapshotCatalog.timesOfDay
    static let timeNames = M24SnapshotCatalog.timeNames
    static let rainAmounts = M24SnapshotCatalog.rainAmounts
    static let focusNames = M24SnapshotCatalog.focusNames
    static let materialNames = M24SnapshotCatalog.materialNames
    static let debugNames = M24SnapshotCatalog.debugNames
    static let pairNames = M24SnapshotCatalog.pairNames
    static let collisionNames = M24SnapshotCatalog.collisionNames
    static let closeUpNames = M24SnapshotCatalog.closeUpNames
    static let pedTints = M24SnapshotCatalog.pedTints

    static let shots: [M24SnapshotShot] = buildShots()
    static let shotCount = totalCount

    static func shot(at index: Int) -> M24SnapshotShot? {
        guard index >= 0 && index < shots.count else { return nil }
        return shots[index]
    }

    static func shots(inGroup group: String) -> [M24SnapshotShot] {
        shots.filter { $0.group == group }
    }

    static func shotCount(inGroup group: String) -> Int {
        shots(inGroup: group).count
    }

    static func shotIDs() -> [String] {
        shots.map { $0.id }
    }

    static func shotIDsAreUnique() -> Bool {
        Set(shotIDs()).count == shots.count
    }

    static func debugShot(view: Int) -> M24SnapshotShot? {
        shots.first { $0.group == "debug" && $0.debugView == view }
    }

    static func qualityPairShots() -> [(low: M24SnapshotShot, high: M24SnapshotShot)] {
        var pairs: [(low: M24SnapshotShot, high: M24SnapshotShot)] = []
        for name in pairNames {
            guard let low = shots.first(where: { $0.group == "qualityPair" && $0.quality == "low" && $0.district == name }),
                  let high = shots.first(where: { $0.group == "qualityPair" && $0.quality == "high" && $0.district == name }) else {
                continue
            }
            pairs.append((low: low, high: high))
        }
        return pairs
    }

    static func fileName(for shot: M24SnapshotShot) -> String {
        "\(shot.id).png"
    }

    static func groundY(x: Float, z: Float) -> Float {
        M24SnapshotCatalog.groundY(x: x, z: z)
    }

    static func facadePoint(style: BuildingStyle) -> (point: SIMD3<Float>, normal: SIMD3<Float>, tangent: SIMD3<Float>, building: CityBuildingSpec)? {
        M24SnapshotCatalog.facadePoint(style: style)
    }

    static func sunlitFacade(style: BuildingStyle) -> (point: SIMD3<Float>, normal: SIMD3<Float>, tangent: SIMD3<Float>, building: CityBuildingSpec)? {
        M24SnapshotCatalog.sunlitFacade(style: style)
    }

    static func sideFacade(style: BuildingStyle) -> (point: SIMD3<Float>, normal: SIMD3<Float>, tangent: SIMD3<Float>, building: CityBuildingSpec)? {
        M24SnapshotCatalog.sideFacade(style: style)
    }

    private static func makeShot(
        index: Int,
        name: String,
        group: String,
        district: String,
        focus: String,
        timeOfDay: Float,
        rain: Float,
        camera: SIMD3<Float>,
        target: SIMD3<Float>,
        fov: Float = 55.0,
        quality: String = "high",
        debugView: Int = 0,
        cars: [M24HeroCar] = [],
        peds: [M24HeroPed] = [],
        props: [M24HeroProp] = []
    ) -> M24SnapshotShot {
        let night = DayNightCycle.nightFactor(atTime: timeOfDay)
        let elevation = DayNightCycle.sunElevation(atTime: timeOfDay)
        let id = String(format: "m25_%03d_%@", index, name)
        return M24SnapshotShot(
            index: index, id: id, group: group, district: district, focus: focus,
            timeOfDay: timeOfDay, nightFactor: night, sunElevation: elevation, rain: rain,
            camera: camera, target: target, fovDegrees: fov, quality: quality,
            debugView: debugView, cars: cars, peds: peds, props: props
        )
    }

    private static func buildShots() -> [M24SnapshotShot] {
        var out: [M24SnapshotShot] = []
        out.reserveCapacity(totalCount)
        for (index, shot) in M24SnapshotCatalog.shots.enumerated() {
            var id = shot.id
            if id.hasPrefix("m24_") {
                id = "m25_" + id.dropFirst(4)
            }
            out.append(M24SnapshotShot(
                index: index, id: id, group: shot.group, district: shot.district,
                focus: shot.focus, timeOfDay: shot.timeOfDay, nightFactor: shot.nightFactor,
                sunElevation: shot.sunElevation, rain: shot.rain, camera: shot.camera,
                target: shot.target, fovDegrees: shot.fovDegrees, quality: shot.quality,
                debugView: shot.debugView, cars: shot.cars, peds: shot.peds, props: shot.props
            ))
        }
        let midday = timesOfDay[2]
        let night = timesOfDay[7]
        var index = out.count

        // 154. Character face at 1.5 m.
        let facePos = SIMD3<Float>(-44.0, 0.05, -497.4)
        let faceCam = SIMD3<Float>(-44.0, 1.62, -495.9)
        let facePed = M24HeroPed(
            x: facePos.x, z: facePos.z, y: facePos.y, yaw: 0.0, style: 0, tint: pedTints[0]
        )
        out.append(makeShot(
            index: index, name: "m25Close_face1_5m", group: "m25CloseUp", district: "m25CloseUp",
            focus: "face1_5m", timeOfDay: midday, rain: 0.0,
            camera: faceCam, target: SIMD3<Float>(-44.0, 1.60, -497.4),
            fov: 38.0, peds: [facePed]
        ))
        index += 1

        // 155. Car front 3/4 at 3 m.
        let carFront = M24HeroCar(x: -30.0, z: -453.5, y: 0.0, yaw: 1.5708, kind: 0)
        out.append(makeShot(
            index: index, name: "m25Close_carFront3m", group: "m25CloseUp", district: "m25CloseUp",
            focus: "carFront3m", timeOfDay: midday, rain: 0.0,
            camera: SIMD3<Float>(-26.6, 1.25, -451.9), target: SIMD3<Float>(-29.0, 0.72, -453.5),
            fov: 42.0, cars: [carFront]
        ))
        index += 1

        // 156. Night sign close-up, readable.
        out.append(makeShot(
            index: index, name: "m25Close_nightSign", group: "m25CloseUp", district: "m25CloseUp",
            focus: "nightSign", timeOfDay: night, rain: 0.0,
            camera: SIMD3<Float>(-10.0, 2.70, -464.2), target: SIMD3<Float>(-10.0, 3.05, -460.5),
            fov: 36.0
        ))
        index += 1

        // 157. Trash bin close-up.
        let binProp = M24HeroProp(
            prototype: CityProto.m22BinLodMid, x: -32.4, y: 0.16, z: -470.0, yaw: 0.4, scale: 1.0
        )
        out.append(makeShot(
            index: index, name: "m25Close_trashBin", group: "m25CloseUp", district: "m25CloseUp",
            focus: "trashBin", timeOfDay: midday, rain: 0.0,
            camera: SIMD3<Float>(-30.9, 1.05, -468.9), target: SIMD3<Float>(-32.4, 0.55, -470.0),
            fov: 42.0, props: [binProp]
        ))
        index += 1

        // 158. Hydrant close-up.
        let hydrantProp = M24HeroProp(
            prototype: CityProto.hydrant, x: -66.2, y: 0.16, z: -470.0, yaw: 0.3, scale: 1.0
        )
        out.append(makeShot(
            index: index, name: "m25Close_hydrant", group: "m25CloseUp", district: "m25CloseUp",
            focus: "hydrant", timeOfDay: midday, rain: 0.0,
            camera: SIMD3<Float>(-64.8, 0.85, -468.8), target: SIMD3<Float>(-66.2, 0.45, -470.0),
            fov: 42.0, props: [hydrantProp]
        ))
        index += 1

        // 159. Sidewalk check for disc/quad artifacts.
        out.append(makeShot(
            index: index, name: "m25Close_sidewalkCheck", group: "m25CloseUp", district: "m25CloseUp",
            focus: "sidewalkCheck", timeOfDay: midday, rain: 0.0,
            camera: SIMD3<Float>(-10.0, 1.35, -466.5), target: SIMD3<Float>(-10.0, 0.16, -460.5),
            fov: 55.0
        ))
        index += 1

        // 160. Sky shot for clouds.
        out.append(makeShot(
            index: index, name: "m25Close_skyClouds", group: "m25CloseUp", district: "m25CloseUp",
            focus: "skyClouds", timeOfDay: midday, rain: 0.0,
            camera: SIMD3<Float>(-30.0, 2.0, -470.0), target: SIMD3<Float>(-30.0, 55.0, -540.0),
            fov: 70.0
        ))
        index += 1

        return out
    }
}

// MARK: - M25 changelog rules

enum M25ChangelogRules {
    static let requiredVersions: [String] = [
        "1.15.0", "1.14.0", "1.13.0", "1.12.0", "1.11.0", "1.10.0", "1.9.0", "1.8.0",
        "1.7.0", "1.6.0", "1.5.0", "1.4.0", "1.3.0", "1.2.0", "1.1.0", "1.0.0"
    ]
    static let requiredSections: [String] = ["### Added", "### Changed", "### Fixed", "### CI run"]
    static let requiredBuildToken = "build 27"
    static let requiredVersionHeading = "## [1.15.0]"

    static func missingVersions(in text: String) -> [String] {
        requiredVersions.filter { !text.contains("## [\($0)]") }
    }

    static func currentBlock(in text: String) -> String? {
        guard let start = text.range(of: requiredVersionHeading) else { return nil }
        let rest = text[start.lowerBound...]
        if let next = rest.range(of: "\n## [", range: rest.index(after: start.lowerBound)..<rest.endIndex) {
            return String(rest[..<next.lowerBound])
        }
        return String(rest)
    }

    static func missingSections(in text: String) -> [String] {
        guard let block = currentBlock(in: text) else { return requiredSections }
        return requiredSections.filter { !block.contains($0) }
    }

    static func hasBuildToken(in text: String) -> Bool {
        guard let block = currentBlock(in: text) else { return false }
        return block.contains(requiredBuildToken)
    }

    static func hasDatedCIRun(in text: String) -> Bool {
        guard let block = currentBlock(in: text) else { return false }
        guard let ciStart = block.range(of: "### CI run") else { return false }
        let ciBlock = block[ciStart.lowerBound...]
        let entries = ciBlock.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.hasPrefix("- ") }
        return entries.contains { $0.contains("2026-") }
    }

    static func isValid(_ text: String) -> Bool {
        missingVersions(in: text).isEmpty
            && missingSections(in: text).isEmpty
            && hasBuildToken(in: text)
            && hasDatedCIRun(in: text)
    }
}
