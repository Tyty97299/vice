import Foundation
import simd

// MARK: - M26 version and release rules

/// M26 (v1.16.0, build 28): realism pass. Every fix lives in the shared
/// shaders, renderer, character builder, city meshes and M26 assets the
/// iPhone app uses, and the snapshot harness renders through the same passes.
enum M26Version {
    static let marketing = "1.16.0"
    static let build = 28
    static let label = "VICE 1.16.0 · M26"
    static let settingsLabel = "VICE 1.16.0 · BUILD 28"
    static let tag = "v1.16.0"
    static let ipaName = "Vice_v1.16.0.ipa"
    static let screenshotsName = "Vice_v1.16.0_screenshots.zip"
}

enum M26ReleaseRules {
    static let expectedBundleID = "com.tyty97299.vice"
    static let expectedMarketing = M26Version.marketing
    static let expectedBuild = String(M26Version.build)
    static let expectedIPAName = M26Version.ipaName
    static let expectedScreenshotsName = M26Version.screenshotsName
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
        [M26Version.ipaName, M26Version.screenshotsName]
    }

    static func releaseTitle() -> String {
        "Vice \(M26Version.marketing) (build \(M26Version.build))"
    }
}

// MARK: - M26 material and atlas rules

/// M26 keeps the M25 sign atlas and adds a redrawn face atlas with visible
/// eyes, brows, nose shading and lips. It also caps emissive surfaces so
/// night signs, shop glass and doorways stay below white clip.
enum M26MaterialRules {
    static let faceFlag: Float = 13.0
    static let poolFlag: Float = 25.0
    static let signFlag: Float = 28.0
    static let faceAtlasColumns = 4
    static let faceAtlasRows = 2
    static let faceCellCount = faceAtlasColumns * faceAtlasRows
    static let faceAtlasHighName = "M26FaceAtlasHigh"
    static let faceAtlasLowName = "M26FaceAtlasLow"
    static let faceAtlasMix: Float = 0.98
    static let faceNormalStrength: Float = 0.30
    static let poolRadius: Float = 3.4
    static let poolStrength: Float = 1.15
    static let poolNightGateMin: Float = 0.08
    static let poolNightGateMax: Float = 0.42
    static let signEmissive: Float = 0.95
    static let signEmissiveNightBoost: Float = 1.05
    static let storefrontEmissiveCap: Float = 0.78
    static let signEmissiveCap: Float = 1.05
    static let lampEmissiveCap: Float = 2.80
    static let windowEmissiveCap: Float = 0.72
    static let doorwayEmissiveCap: Float = 0.62
    static let concreteDarken: Float = 0.78
    static let concreteWarm: SIMD3<Float> = SIMD3<Float>(1.04, 0.99, 0.91)
    static let roadNightTint: SIMD3<Float> = SIMD3<Float>(0.72, 0.76, 0.84)
    static let shallowWaterColor: SIMD3<Float> = SIMD3<Float>(0.055, 0.42, 0.40)
    static let deepWaterColor: SIMD3<Float> = SIMD3<Float>(0.010, 0.045, 0.085)
    static let foamColor: SIMD3<Float> = SIMD3<Float>(0.62, 0.76, 0.77)
    static let foamBandWidth: Float = 2.6
    static let foamWaveSpeed: Float = 0.55
    static let nightAmbient: SIMD3<Float> = SIMD3<Float>(0.16, 0.24, 0.46)
    static let nightAmbientStrength: Float = 0.78
    static let sunHaloStrength: Float = 0.55
    static let horizonHazeStrength: Float = 0.20

    static func faceAtlasName(for quality: GraphicsQuality) -> String {
        switch quality.tier {
        case .low, .medium: return faceAtlasLowName
        case .high: return faceAtlasHighName
        }
    }

    static func faceAtlasWidth(for quality: GraphicsQuality) -> Int {
        quality.tier == .high ? 1024 : 512
    }

    static func faceAtlasHeight(for quality: GraphicsQuality) -> Int {
        quality.tier == .high ? 512 : 256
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
        if flag < 0.5 && raw > 5.0 {
            return min(raw * (1.0 + 0.10 * n), lampEmissiveCap)
        }
        return raw
    }
}

// MARK: - M26 lighting rules

struct M26Lighting: Equatable {
    let goldenHour: Float
    let keyWarmth: Float
    let bloomIntensity: Float
    let bloomThreshold: Float
    let fogDensity: Float
    let fogColor: SIMD3<Float>
    let ssaoStrength: Float
    let nightFactor: Float
}

/// M26 lighting: softer sun bloom, cool blue night ambient, warm streetlight
/// pools and restrained emissive caps so signs and doorways do not clip.
enum M26LightingRules {
    static let ssaoRadius: Float = 0.85
    static let ssaoBias: Float = 0.020
    static let ssaoIntensity: Float = 1.45
    static let ssaoIndirectStrength: Float = 1.0
    static let ssaoDirectStrength: Float = 0.50
    static let contactShadowStrength: Float = 0.0
    static let contactShadowRadius: Float = 1.0
    static let contactShadowHeight: Float = 0.12
    static let bloomThreshold: Float = 1.32
    static let bloomIntensityBase: Float = 0.62
    static let bloomNightBoost: Float = 0.24
    static let bloomGoldenBoost: Float = 0.16
    static let bloomRainBoost: Float = 0.10
    static let bloomCompositeBase: Float = 0.72
    static let bloomCompositeNight: Float = 0.08
    static let bloomCompositeNightSq: Float = 0.03
    static let bloomCompositeRain: Float = 0.10
    static let lampEmissive: Float = 2.80
    static let lampEmissiveNightBoost: Float = 1.08
    static let neonNightBoost: Float = 1.05
    static let headlightNightBoost: Float = 1.18
    static let litWindowNightBoost: Float = 1.12
    static let streetPoolStrength: Float = 1.15
    static let nightSkyFill: Float = 0.78
    static let sunHaloStrength: Float = 0.55
    static let horizonHazeStrength: Float = 0.20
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
    ) -> M26Lighting {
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
        return M26Lighting(
            goldenHour: golden,
            keyWarmth: keyWarmth,
            bloomIntensity: bloom,
            bloomThreshold: bloomThreshold,
            fogDensity: fogDensity,
            fogColor: fogColor,
            ssaoStrength: ssaoStrength,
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

    static func streetPoolStrength(nightFactor: Float) -> Float {
        let n = min(max(nightFactor.isFinite ? nightFactor : 0.0, 0.0), 1.0)
        return streetPoolStrength * smoothstep(0.08, 0.42, n)
    }

    static func nightAmbientStrength(nightFactor: Float) -> Float {
        let n = min(max(nightFactor.isFinite ? nightFactor : 0.0, 0.0), 1.0)
        return nightSkyFill * smoothstep(0.12, 0.55, n)
    }

    static func sunHalo(sunDot: Float, sunVisibility: Float) -> Float {
        let d = min(max(sunDot, 0.0), 1.0)
        let v = min(max(sunVisibility, 0.0), 1.0)
        return (powf(d, 6.0) * 0.26 + powf(d, 36.0) * 0.42 + powf(d, 140.0) * 0.55) * v * sunHaloStrength
    }

    private static func smoothstep(_ edge0: Float, _ edge1: Float, _ x: Float) -> Float {
        let t = min(max((x - edge0) / max(edge1 - edge0, 0.0001), 0.0), 1.0)
        return t * t * (3.0 - 2.0 * t)
    }
}

// MARK: - M26 snapshot catalog

/// M26 catalog: 167 shots. All 161 M25 shots keep their cameras and times
/// with m26_ ids, plus 6 new close-ups: character full body at 2.5 m, car
/// side profile at 4 m, palm crown at 3 m, night shopfront with interior,
/// shoreline water edge and downtown facade at 5 m.
enum M26SnapshotCatalog {
    static let width = 1280
    static let height = 720
    static let gridDistrictCount = M25SnapshotCatalog.gridDistrictCount
    static let gridTimeCount = M25SnapshotCatalog.gridTimeCount
    static let gridCount = M25SnapshotCatalog.gridCount
    static let materialCloseUpCount = M25SnapshotCatalog.materialCloseUpCount
    static let debugViewCount = M25SnapshotCatalog.debugViewCount
    static let qualityPairCount = M25SnapshotCatalog.qualityPairCount
    static let qualityPairShotCount = M25SnapshotCatalog.qualityPairShotCount
    static let collisionCount = M25SnapshotCatalog.collisionCount
    static let closeUpCount = M25SnapshotCatalog.closeUpCount
    static let m25CloseUpCount = M25SnapshotCatalog.m25CloseUpCount
    static let m26CloseUpCount = 6
    static let totalCount = M25SnapshotCatalog.totalCount + m26CloseUpCount
    static let expectedShotCount = 167
    static let groups: [String] = ["grid", "material", "debug", "qualityPair", "collision", "closeUp", "m25CloseUp", "m26CloseUp"]
    static let m26CloseUpNames: [String] = [
        "characterFull2_5m", "carSide4m", "palmCrown3m",
        "nightShopInterior", "shorelineEdge", "downtownFacade5m"
    ]
    static let timesOfDay = M25SnapshotCatalog.timesOfDay
    static let timeNames = M25SnapshotCatalog.timeNames
    static let rainAmounts = M25SnapshotCatalog.rainAmounts
    static let focusNames = M25SnapshotCatalog.focusNames
    static let materialNames = M25SnapshotCatalog.materialNames
    static let debugNames = M25SnapshotCatalog.debugNames
    static let pairNames = M25SnapshotCatalog.pairNames
    static let collisionNames = M25SnapshotCatalog.collisionNames
    static let closeUpNames = M25SnapshotCatalog.closeUpNames
    static let m25CloseUpNames = M25SnapshotCatalog.m25CloseUpNames
    static let pedTints = M25SnapshotCatalog.pedTints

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
        M25SnapshotCatalog.groundY(x: x, z: z)
    }

    static func facadePoint(style: BuildingStyle) -> (point: SIMD3<Float>, normal: SIMD3<Float>, tangent: SIMD3<Float>, building: CityBuildingSpec)? {
        M25SnapshotCatalog.facadePoint(style: style)
    }

    static func sunlitFacade(style: BuildingStyle) -> (point: SIMD3<Float>, normal: SIMD3<Float>, tangent: SIMD3<Float>, building: CityBuildingSpec)? {
        M25SnapshotCatalog.sunlitFacade(style: style)
    }

    /// Picks a sunlit downtown stepped-tower facade (art deco first), with the
    /// daytime hour that lights that side, so the facade close-up frames upper
    /// floor windows, stone sills and pilasters instead of a service bay.
    private static func downtownTowerFacade() -> (point: SIMD3<Float>, normal: SIMD3<Float>, tangent: SIMD3<Float>, building: CityBuildingSpec, timeOfDay: Float)? {
        // Prefer the east and west faces: the low midday sun leaves +Z faces
        // in the shadow of the next block, while morning lights +X and
        // afternoon lights -X across the open avenue.
        let sides: [(CityFacadeSide, Float)] = [
            (.positiveX, 0.36), (.negativeX, 0.64), (.positiveZ, 0.50), (.negativeZ, 0.50)
        ]
        for style in [BuildingStyle.artDeco, BuildingStyle.modern] {
            for (side, litTime) in sides {
                for col in 3...4 {
                    for row in 3...4 {
                        guard let spec = CityPlan.chunk(col: col, row: row) else { continue }
                        for (buildingIndex, building) in spec.buildings.enumerated() where building.style == style {
                            let downtown = M16TrafficLifeRules.district(forX: building.centerX, z: building.centerZ) == .downtown
                            guard M17FacadeCatalog.usesSteppedTower(downtown: downtown),
                                  building.facadeSide == side,
                                  let facade = M24SnapshotCatalog.buildingFacade(col: col, row: row, buildingIndex: buildingIndex) else { continue }
                            return (point: facade.point, normal: facade.normal, tangent: facade.tangent, building: facade.building, timeOfDay: litTime)
                        }
                    }
                }
            }
        }
        return nil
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
        let id = String(format: "m26_%03d_%@", index, name)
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
        for (index, shot) in M25SnapshotCatalog.shots.enumerated() {
            var id = shot.id
            if id.hasPrefix("m25_") {
                id = "m26_" + id.dropFirst(4)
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

        // 161. Character full body at 2.5 m.
        let fullPos = SIMD3<Float>(-44.0, 0.05, -497.4)
        let fullPed = M24HeroPed(
            x: fullPos.x, z: fullPos.z, y: fullPos.y, yaw: 0.0, style: 0, tint: pedTints[0]
        )
        out.append(makeShot(
            index: index, name: "m26Close_characterFull2_5m", group: "m26CloseUp", district: "m26CloseUp",
            focus: "characterFull2_5m", timeOfDay: midday, rain: 0.0,
            camera: SIMD3<Float>(-44.0, 1.05, -494.9), target: SIMD3<Float>(-44.0, 1.0, -497.4),
            fov: 46.0, peds: [fullPed]
        ))
        index += 1

        // 162. Car side profile at 4 m.
        let sideCar = M24HeroCar(x: -30.0, z: -453.5, y: 0.0, yaw: 0.0, kind: 1)
        out.append(makeShot(
            index: index, name: "m26Close_carSide4m", group: "m26CloseUp", district: "m26CloseUp",
            focus: "carSide4m", timeOfDay: midday, rain: 0.0,
            camera: SIMD3<Float>(-25.6, 0.95, -453.5), target: SIMD3<Float>(-30.0, 0.68, -453.5),
            fov: 46.0, cars: [sideCar]
        ))
        index += 1

        // 163. Palm crown at 3 m.
        let crownPalm = M24HeroProp(
            prototype: CityProto.palm, x: -38.0, y: 0.16, z: -470.0, yaw: 0.6, scale: 1.0
        )
        out.append(makeShot(
            index: index, name: "m26Close_palmCrown3m", group: "m26CloseUp", district: "m26CloseUp",
            focus: "palmCrown3m", timeOfDay: midday, rain: 0.0,
            camera: SIMD3<Float>(-32.4, 8.4, -466.9), target: SIMD3<Float>(-37.84, 7.5, -470.41),
            fov: 44.0, props: [crownPalm]
        ))
        index += 1

        // 164. Night shopfront with lit interior.
        out.append(makeShot(
            index: index, name: "m26Close_nightShopInterior", group: "m26CloseUp", district: "m26CloseUp",
            focus: "nightShopInterior", timeOfDay: night, rain: 0.0,
            camera: SIMD3<Float>(-10.0, 1.95, -466.8), target: SIMD3<Float>(-10.0, 1.65, -459.5),
            fov: 50.0
        ))
        index += 1

        // 165. Shoreline water edge.
        out.append(makeShot(
            index: index, name: "m26Close_shorelineEdge", group: "m26CloseUp", district: "m26CloseUp",
            focus: "shorelineEdge", timeOfDay: midday, rain: 0.0,
            camera: SIMD3<Float>(-20.0, 2.4, -544.0), target: SIMD3<Float>(-20.0, 0.15, -556.0),
            fov: 55.0
        ))
        index += 1

        // 166. Downtown facade at 5 m: sunlit upper floors of a stepped tower,
        // framed across a window bay edge, stone sills and wall pilasters.
        let tower = downtownTowerFacade()
        let fallback = sunlitFacade(style: .artDeco) ?? facadePoint(style: .artDeco)
        let fPoint = tower?.point ?? fallback?.point ?? SIMD3<Float>(0.0, 0.16, 0.0)
        let fNormal = tower?.normal ?? fallback?.normal ?? SIMD3<Float>(0.0, 0.0, 1.0)
        let fTangent = tower?.tangent ?? fallback?.tangent ?? SIMD3<Float>(1.0, 0.0, 0.0)
        let facadeY = fPoint.y + 12.2
        let along: Float = 3.8
        let sideStep: Float = 1.4
        out.append(makeShot(
            index: index, name: "m26Close_downtownFacade5m", group: "m26CloseUp", district: "m26CloseUp",
            focus: "downtownFacade5m", timeOfDay: tower?.timeOfDay ?? midday, rain: 0.0,
            camera: SIMD3<Float>(
                fPoint.x + fNormal.x * 5.2 + fTangent.x * (along + sideStep), facadeY + 0.15,
                fPoint.z + fNormal.z * 5.2 + fTangent.z * (along + sideStep)
            ),
            target: SIMD3<Float>(fPoint.x + fTangent.x * along, facadeY, fPoint.z + fTangent.z * along),
            fov: 48.0
        ))
        index += 1

        return out
    }
}

// MARK: - M26 changelog rules

enum M26ChangelogRules {
    static let requiredVersions: [String] = [
        "1.16.0", "1.15.0", "1.14.0", "1.13.0", "1.12.0", "1.11.0", "1.10.0", "1.9.0", "1.8.0",
        "1.7.0", "1.6.0", "1.5.0", "1.4.0", "1.3.0", "1.2.0", "1.1.0", "1.0.0"
    ]
    static let requiredSections: [String] = ["### Added", "### Changed", "### Fixed", "### CI run"]
    static let requiredBuildToken = "build 28"
    static let requiredVersionHeading = "## [1.16.0]"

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
