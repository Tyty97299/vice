import Foundation
import simd

// MARK: - M27 version and release rules

/// M27 (v1.17.0, build 29): close-up realism pass. Characters, cars, palms,
/// night pools, storefronts, facades, skyline, shoreline and props are rebuilt
/// in shared code and assets. The snapshot harness renders the same passes.
enum M27Version {
    static let marketing = "1.17.0"
    static let build = 29
    static let label = "VICE 1.17.0 · M27"
    static let settingsLabel = "VICE 1.17.0 · BUILD 29"
    static let tag = "v1.17.0"
    static let ipaName = "Vice_v1.17.0.ipa"
    static let screenshotsName = "Vice_v1.17.0_screenshots.zip"
}

enum M27ReleaseRules {
    static let expectedBundleID = "com.tyty97299.vice"
    static let expectedMarketing = M27Version.marketing
    static let expectedBuild = String(M27Version.build)
    static let expectedIPAName = M27Version.ipaName
    static let expectedScreenshotsName = M27Version.screenshotsName
    static let minimumIPABytes = 100_000
    static let maximumIPABytes = 160 * 1024 * 1024
    static let minimumScreenshotZipBytes = 1_000_000
    static let maximumScreenshotZipBytes = 320 * 1024 * 1024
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
        [M27Version.ipaName, M27Version.screenshotsName]
    }

    static func releaseTitle() -> String {
        "Vice \(M27Version.marketing) (build \(M27Version.build), unsigned) — M27 update: 76 Swift files, 172 shots"
    }
}

// MARK: - M27 material and atlas rules

/// M27 face and cloth atlases are 2x M26 (High 2048x1024 / 1024x1024, Low
/// 1024x512 / 512x512). The natural face atlas has small iris/pupil/catchlight
/// eyes, soft brows, skin-tone lips, no cheek circles and hairline shading.
/// Lighting rules brighten the cool night fill and make lamp pools purely
/// additive with a zero-derivative edge.
enum M27MaterialRules {
    static let faceFlag: Float = 13.0
    static let poolFlag: Float = 25.0
    static let signFlag: Float = 28.0
    static let faceAtlasColumns = 4
    static let faceAtlasRows = 2
    static let faceCellCount = faceAtlasColumns * faceAtlasRows
    static let faceAtlasHighName = "M27FaceAtlasHigh"
    static let faceAtlasLowName = "M27FaceAtlasLow"
    static let clothAtlasHighName = "M27ClothAtlasHigh"
    static let clothAtlasLowName = "M27ClothAtlasLow"
    static let faceAtlasMix: Float = 0.94
    static let faceNormalStrength: Float = 0.22
    static let clothAtlasMix: Float = 0.90
    static let poolRadius: Float = 3.9
    static let poolStrength: Float = 1.24
    static let poolNightGateMin: Float = 0.08
    static let poolNightGateMax: Float = 0.42
    static let poolEdgePower: Float = 2.8
    static let signEmissive: Float = 0.95
    static let signEmissiveNightBoost: Float = 1.05
    static let storefrontEmissiveCap: Float = 0.78
    static let signEmissiveCap: Float = 1.05
    static let lampEmissiveCap: Float = 2.80
    static let windowEmissiveCap: Float = 0.72
    static let doorwayEmissiveCap: Float = 0.62
    static let concreteDarken: Float = 0.78
    static let concreteWarm: SIMD3<Float> = SIMD3<Float>(1.04, 0.99, 0.91)
    static let sidewalkConcrete: SIMD3<Float> = SIMD3<Float>(0.42, 0.40, 0.36)
    static let roadNightTint: SIMD3<Float> = SIMD3<Float>(0.72, 0.76, 0.84)
    static let shallowWaterColor: SIMD3<Float> = SIMD3<Float>(0.050, 0.40, 0.39)
    static let deepWaterColor: SIMD3<Float> = SIMD3<Float>(0.012, 0.055, 0.090)
    static let foamColor: SIMD3<Float> = SIMD3<Float>(0.66, 0.78, 0.78)
    static let wetSandColor: SIMD3<Float> = SIMD3<Float>(0.33, 0.29, 0.22)
    static let foamBandWidth: Float = 2.6
    static let foamWaveSpeed: Float = 0.55
    static let nightAmbient: SIMD3<Float> = SIMD3<Float>(0.21, 0.29, 0.50)
    static let nightAmbientStrength: Float = 1.02
    static let charNightFill: SIMD3<Float> = SIMD3<Float>(0.50, 0.41, 0.33)
    static let charNightFillStrength: Float = 0.68
    static let sunHaloStrength: Float = 0.55
    static let horizonHazeStrength: Float = 0.20
    static let hazeColorDay: SIMD3<Float> = SIMD3<Float>(0.62, 0.74, 0.86)
    static let hazeStrengthDay: Float = 0.38
    static let hazeStrengthNight: Float = 0.22
    static let skylineTowerCount = 14

    static func faceAtlasName(for quality: GraphicsQuality) -> String {
        switch quality.tier {
        case .low, .medium: return faceAtlasLowName
        case .high: return faceAtlasHighName
        }
    }

    static func faceAtlasWidth(for quality: GraphicsQuality) -> Int {
        quality.tier == .high ? 2048 : 1024
    }

    static func faceAtlasHeight(for quality: GraphicsQuality) -> Int {
        quality.tier == .high ? 1024 : 512
    }

    static func clothAtlasName(for quality: GraphicsQuality) -> String {
        switch quality.tier {
        case .low, .medium: return clothAtlasLowName
        case .high: return clothAtlasHighName
        }
    }

    static func clothAtlasSize(for quality: GraphicsQuality) -> Int {
        quality.tier == .high ? 1024 : 512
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

    static func isFaceFlag(_ flag: Float) -> Bool {
        abs(flag - faceFlag) < 0.25
    }

    static func isPoolFlag(_ flag: Float) -> Bool {
        abs(flag - poolFlag) < 0.25
    }

    static func isSignFlag(_ flag: Float) -> Bool {
        abs(flag - signFlag) < 0.25
    }

    static func poolFalloff(radius: Float) -> Float {
        let r = min(max(radius.isFinite ? radius : 1.0, 0.0), 1.0)
        let edge = 1.0 - r
        return powf(edge, poolEdgePower)
    }

    static func cappedEmissive(_ value: Float, flag: Float, night: Float) -> Float {
        let n = min(max(night.isFinite ? night : 0.0, 0.0), 1.0)
        let raw = max(value.isFinite ? value : 0.0, 0.0)
        if flag > 2.5 && flag < 3.5 {
            let cap = raw >= 1.5 ? signEmissiveCap : storefrontEmissiveCap
            return min(raw * (1.0 + 0.05 * n), cap)
        }
        if flag > 7.5 && flag < 8.5 {
            return min(raw * (1.0 + 0.08 * n), windowEmissiveCap)
        }
        if flag > 27.5 && flag < 28.5 {
            return min(raw * (1.0 + 0.05 * n), signEmissiveCap)
        }
        return raw
    }
}

// MARK: - M27 lighting rules

struct M27Lighting: Equatable {
    let goldenHour: Float
    let keyWarmth: Float
    let bloomIntensity: Float
    let bloomThreshold: Float
    let fogDensity: Float
    let fogColor: SIMD3<Float>
    let ssaoStrength: Float
    let nightFactor: Float
    let nightFill: SIMD3<Float>
    let nightFillStrength: Float
    let charFill: SIMD3<Float>
    let charFillStrength: Float
}

/// M27 lighting keeps the M26 warm/cool contrast, lifts night ambient fill a
/// little and relies on SSAO plus soft additive lamp pools (no dark quads).
enum M27LightingRules {
    static let ssaoSamplesLow = 10
    static let ssaoSamplesHigh = 20
    static let contactShadowStrength: Float = 0.0
    static let nightSkyFill: Float = M27MaterialRules.nightAmbientStrength
    static let hazeStartDistance: Float = 90.0
    static let hazeEndDistance: Float = 760.0

    static func lighting(
        timeOfDay: Float,
        nightFactor: Float,
        sunElevation: Float,
        rain: Float,
        quality: GraphicsQuality
    ) -> M27Lighting {
        let base = M26LightingRules.lighting(
            timeOfDay: timeOfDay, nightFactor: nightFactor,
            sunElevation: sunElevation, rain: rain, quality: quality
        )
        let night = min(max(nightFactor.isFinite ? nightFactor : 0.0, 0.0), 1.0)
        let fill = smoothstep(0.12, 0.55, night)
        return M27Lighting(
            goldenHour: base.goldenHour,
            keyWarmth: base.keyWarmth,
            bloomIntensity: base.bloomIntensity,
            bloomThreshold: base.bloomThreshold,
            fogDensity: base.fogDensity,
            fogColor: base.fogColor,
            ssaoStrength: base.ssaoStrength,
            nightFactor: base.nightFactor,
            nightFill: M27MaterialRules.nightAmbient,
            nightFillStrength: M27MaterialRules.nightAmbientStrength * fill,
            charFill: M27MaterialRules.charNightFill,
            charFillStrength: M27MaterialRules.charNightFillStrength * fill
        )
    }

    static func nightAmbientStrength(nightFactor: Float) -> Float {
        let n = min(max(nightFactor.isFinite ? nightFactor : 0.0, 0.0), 1.0)
        return nightSkyFill * smoothstep(0.12, 0.55, n)
    }

    static func streetPoolStrength(nightFactor: Float) -> Float {
        let n = min(max(nightFactor.isFinite ? nightFactor : 0.0, 0.0), 1.0)
        return M27MaterialRules.poolStrength * smoothstep(0.08, 0.42, n)
    }

    static func hazeStrength(nightFactor: Float) -> Float {
        let n = min(max(nightFactor.isFinite ? nightFactor : 0.0, 0.0), 1.0)
        return M27MaterialRules.hazeStrengthDay * (1.0 - n) + M27MaterialRules.hazeStrengthNight * n
    }

    static func distanceHaze(distance: Float, nightFactor: Float) -> Float {
        let d = max(distance.isFinite ? distance : 0.0, 0.0)
        let t = min(max((d - hazeStartDistance) / (hazeEndDistance - hazeStartDistance), 0.0), 1.0)
        return t * t * (3.0 - 2.0 * t) * hazeStrength(nightFactor: nightFactor)
    }

    static func smoothstep(_ edge0: Float, _ edge1: Float, _ x: Float) -> Float {
        let t = min(max((x - edge0) / max(edge1 - edge0, 0.0001), 0.0), 1.0)
        return t * t * (3.0 - 2.0 * t)
    }
}

// MARK: - M27 idle pose rules

/// Shared natural idle pose seed: the app rig and the snapshot harness both
/// call this so NPCs stand with relaxed bent arms, one foot forward, a weight
/// shift and small head turns instead of a frozen A-pose line.
enum M27IdleRules {
    static let armBentDegrees: Float = 14.0
    static let headTurnDegrees: Float = 14.0
    static let weightShift: Float = 0.022

    static func animation(seed: Float, index: Int = 0) -> CharacterAnimationState {
        let s = seed.isFinite ? seed : Float(index) * 0.73
        var anim = CharacterAnimationState()
        anim.idleTime = 0.85 + 0.73 * s + 0.31 * Float(index)
        anim.lookYaw = 0.20 * sinf(s * 2.17 + 0.4)
        anim.lookPitch = 0.045 * sinf(s * 1.31 + 1.1)
        anim.m27IdleSeed = s
        anim.m27IdleWeight = 1.0
        anim.phase = s * 0.9
        return anim
    }
}

// MARK: - M27 snapshot catalog

/// M27 catalog: 172 shots. The first 167 M26 shots keep their definitions
/// unchanged (m27_ ids), then 3 new close-ups (natural crowd at 3 m, Tide Mart
/// interior through glass at 2 m, night sidewalk pool check) and a daytime
/// downtown Low/High pair (2 shots).
enum M27SnapshotCatalog {
    static let width = 1280
    static let height = 720
    static let gridDistrictCount = M26SnapshotCatalog.gridDistrictCount
    static let gridTimeCount = M26SnapshotCatalog.gridTimeCount
    static let gridCount = M26SnapshotCatalog.gridCount
    static let materialCloseUpCount = M26SnapshotCatalog.materialCloseUpCount
    static let debugViewCount = M26SnapshotCatalog.debugViewCount
    static let qualityPairCount = M26SnapshotCatalog.qualityPairCount
    static let qualityPairShotCount = M26SnapshotCatalog.qualityPairShotCount
    static let collisionCount = M26SnapshotCatalog.collisionCount
    static let closeUpCount = M26SnapshotCatalog.closeUpCount
    static let m25CloseUpCount = M26SnapshotCatalog.m25CloseUpCount
    static let m26CloseUpCount = M26SnapshotCatalog.m26CloseUpCount
    static let m27CloseUpCount = 3
    static let m27QualityPairCount = 2
    static let totalCount = M26SnapshotCatalog.totalCount + m27CloseUpCount + m27QualityPairCount
    static let expectedShotCount = 172
    static let groups: [String] = [
        "grid", "material", "debug", "qualityPair", "collision",
        "closeUp", "m25CloseUp", "m26CloseUp", "m27CloseUp"
    ]
    static let m27CloseUpNames: [String] = [
        "naturalCrowd3m", "tideMartInterior2m", "nightPoolCheck"
    ]
    static let m27PairNames: [String] = ["downtownDay"]
    static let timesOfDay = M26SnapshotCatalog.timesOfDay
    static let timeNames = M26SnapshotCatalog.timeNames
    static let rainAmounts = M26SnapshotCatalog.rainAmounts
    static let focusNames = M26SnapshotCatalog.focusNames
    static let materialNames = M26SnapshotCatalog.materialNames
    static let debugNames = M26SnapshotCatalog.debugNames
    static let pairNames = M26SnapshotCatalog.pairNames + m27PairNames
    static let collisionNames = M26SnapshotCatalog.collisionNames
    static let closeUpNames = M26SnapshotCatalog.closeUpNames
    static let m25CloseUpNames = M26SnapshotCatalog.m25CloseUpNames
    static let m26CloseUpNames = M26SnapshotCatalog.m26CloseUpNames
    static let pedTints = M26SnapshotCatalog.pedTints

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

    static func fileName(for shot: M24SnapshotShot) -> String {
        "\(shot.id).png"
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
        let id = String(format: "m27_%03d_%@", index, name)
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
        // First 167: exact M26 definitions with m27_ ids.
        for shot in M26SnapshotCatalog.shots {
            var id = shot.id
            if id.hasPrefix("m25_") {
                id = "m27_" + id.dropFirst(4)
            } else if id.hasPrefix("m26_") {
                id = "m27_" + id.dropFirst(4)
            }
            out.append(M24SnapshotShot(
                index: shot.index, id: id, group: shot.group, district: shot.district,
                focus: shot.focus, timeOfDay: shot.timeOfDay, nightFactor: shot.nightFactor,
                sunElevation: shot.sunElevation, rain: shot.rain, camera: shot.camera,
                target: shot.target, fovDegrees: shot.fovDegrees, quality: shot.quality,
                debugView: shot.debugView, cars: shot.cars, peds: shot.peds, props: shot.props
            ))
        }
        let midday = timesOfDay[2]
        let night = timesOfDay[7]
        let tints = pedTints
        var index = out.count

        // 167. Natural crowd of four NPCs at 3 m in relaxed shared idle poses.
        let crowdPeds: [M24HeroPed] = [
            M24HeroPed(x: -31.35, z: -477.55, y: 0.16, yaw: 0.36, style: 0, tint: tints[0]),
            M24HeroPed(x: -30.45, z: -477.15, y: 0.16, yaw: -0.22, style: 2, tint: tints[2]),
            M24HeroPed(x: -29.55, z: -477.65, y: 0.16, yaw: 0.18, style: 4, tint: tints[4]),
            M24HeroPed(x: -28.68, z: -477.05, y: 0.16, yaw: -0.42, style: 5, tint: tints[5])
        ]
        out.append(makeShot(
            index: index, name: "m27Close_naturalCrowd3m", group: "m27CloseUp",
            district: "m27CloseUp", focus: "naturalCrowd3m", timeOfDay: midday, rain: 0.0,
            camera: SIMD3<Float>(-30.02, 1.44, -474.45),
            target: SIMD3<Float>(-30.02, 1.06, -477.35),
            fov: 50.0, peds: crowdPeds
        ))
        index += 1

        // 168. Tide Mart interior through the glass at 2 m (night, warm shelves).
        out.append(makeShot(
            index: index, name: "m27Close_tideMartInterior2m", group: "m27CloseUp",
            district: "m27CloseUp", focus: "tideMartInterior2m", timeOfDay: night, rain: 0.0,
            camera: SIMD3<Float>(-10.35, 1.72, -462.15),
            target: SIMD3<Float>(-10.45, 1.25, -458.95),
            fov: 56.0
        ))
        index += 1

        // 169. Night sidewalk pool check: soft warm pool, soft ground contact.
        let poolPeds: [M24HeroPed] = [
            M24HeroPed(x: -12.35, z: -462.35, y: 0.16, yaw: 0.28, style: 1, tint: tints[1]),
            M24HeroPed(x: -7.75, z: -462.95, y: 0.16, yaw: -0.34, style: 3, tint: tints[3])
        ]
        out.append(makeShot(
            index: index, name: "m27Close_nightPoolCheck", group: "m27CloseUp",
            district: "m27CloseUp", focus: "nightPoolCheck", timeOfDay: night, rain: 0.0,
            camera: SIMD3<Float>(-10.25, 1.72, -465.25),
            target: SIMD3<Float>(-10.25, 0.55, -461.95),
            fov: 54.0, peds: poolPeds
        ))
        index += 1

        // 170-171. Daytime downtown Low/High pair on the avenue.
        let downtownCars = [
            M24HeroCar(x: -1.75, z: -404.0, y: 0.0, yaw: 0.0, kind: 4),
            M24HeroCar(x: 1.75, z: -416.0, y: 0.0, yaw: 3.1416, kind: 1),
            M24HeroCar(x: -1.75, z: -428.0, y: 0.0, yaw: 0.0, kind: 6)
        ]
        let downtownCrowd: [M24HeroPed] = [
            M24HeroPed(x: 0.85, z: -396.4, y: 0.0, yaw: 0.42, style: 0, tint: tints[0]),
            M24HeroPed(x: -0.55, z: -397.1, y: 0.0, yaw: -0.28, style: 2, tint: tints[2]),
            M24HeroPed(x: 1.75, z: -397.6, y: 0.0, yaw: 0.15, style: 4, tint: tints[4])
        ]
        for quality in ["low", "high"] {
            out.append(makeShot(
                index: index, name: "m27_pair_downtownDay_\(quality)", group: "qualityPair",
                district: "downtownDay", focus: "qualityPair", timeOfDay: midday, rain: 0.0,
                camera: SIMD3<Float>(0.0, 7.5, -382.0),
                target: SIMD3<Float>(0.0, 3.0, -452.0),
                fov: 58.0, quality: quality, cars: downtownCars, peds: downtownCrowd
            ))
            index += 1
        }
        return out
    }
}

// MARK: - M27 changelog rules

enum M27ChangelogRules {
    static let requiredVersions: [String] = [
        "1.17.0", "1.16.0", "1.15.0", "1.14.0", "1.13.0", "1.12.0", "1.11.0", "1.10.0", "1.9.0", "1.8.0",
        "1.7.0", "1.6.0", "1.5.0", "1.4.0", "1.3.0", "1.2.0", "1.1.0", "1.0.0"
    ]
    static let requiredSections: [String] = ["### Added", "### Changed", "### Fixed", "### CI run"]
    static let requiredBuildToken = "build 29"
    static let requiredVersionHeading = "## [1.17.0]"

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
