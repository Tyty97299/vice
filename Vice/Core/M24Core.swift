import Foundation
import simd

// MARK: - M24 version and release rules

/// M24 (v1.14.0, build 26): visual fidelity pass. Every fix lives in the
/// shared shaders, renderer and city meshes the iPhone app uses, and the
/// snapshot harness renders through the same passes.
enum M24Version {
    static let marketing = "1.14.0"
    static let build = 26
    static let label = "VICE 1.14.0 · M24"
    static let settingsLabel = "VICE 1.14.0 · BUILD 26"
    static let tag = "v1.14.0"
    static let ipaName = "Vice_v1.14.0.ipa"
    static let screenshotsName = "Vice_v1.14.0_screenshots.zip"
}

enum M24ReleaseRules {
    static let expectedBundleID = "com.tyty97299.vice"
    static let expectedMarketing = M24Version.marketing
    static let expectedBuild = String(M24Version.build)
    static let expectedIPAName = M24Version.ipaName
    static let expectedScreenshotsName = M24Version.screenshotsName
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
        [M24Version.ipaName, M24Version.screenshotsName]
    }

    static func releaseTitle() -> String {
        "Vice \(M24Version.marketing) (build \(M24Version.build))"
    }
}

// MARK: - M24 fog rules

/// M24 fog: thin aerial perspective only. The foreground stays crisp and only
/// the far skyline and horizon soften. Density scales with time of day, rain
/// and quality tier, and the colour follows the golden hour and night sky.
enum M24FogRules {
    static let dayDensity: Float = 0.00055
    static let nightDensity: Float = 0.00045
    static let goldenDensity: Float = 0.00035
    static let rainDensity: Float = 0.00120
    static let fogStartDistance: Float = 28.0
    static let fogDensityMin: Float = 0.0004
    static let fogDensityMax: Float = 0.0040
    static let heightFalloff: Float = 0.02
    static let dayColor = SIMD3<Float>(0.50, 0.60, 0.72)
    static let goldenColor = SIMD3<Float>(0.98, 0.56, 0.30)
    static let nightColor = SIMD3<Float>(0.045, 0.055, 0.12)

    static func qualityScale(_ quality: GraphicsQuality) -> Float {
        switch quality {
        case .low: return 0.85
        case .medium: return 0.95
        case .high, .ultra: return 1.0
        }
    }

    static func fogDensity(
        nightFactor: Float,
        goldenHour: Float,
        rain: Float,
        quality: GraphicsQuality = .high
    ) -> Float {
        let night = clamp01(nightFactor)
        let golden = clamp01(goldenHour)
        let wet = clamp01(rain)
        let raw = (dayDensity + nightDensity * night + goldenDensity * golden + rainDensity * wet)
            * qualityScale(quality)
        return min(max(raw, fogDensityMin), fogDensityMax)
    }

    static func fogColor(nightFactor: Float, goldenHour: Float) -> SIMD3<Float> {
        let night = clamp01(nightFactor)
        let golden = clamp01(goldenHour)
        let dayToGolden = mix(dayColor, goldenColor, t: golden)
        return mix(dayToGolden, nightColor, t: night)
    }

    static func fogFactor(distance: Float, height: Float, density: Float) -> Float {
        let span = max(distance - fogStartDistance, 0.0)
        let atten = expf(-max(height, 0.0) * heightFalloff)
        let factor = 1.0 - expf(-span * max(density, 0.0) * atten)
        return clamp01(factor)
    }

    static func isThin(_ density: Float) -> Bool {
        density >= fogDensityMin && density <= fogDensityMax
    }

    private static func clamp01(_ value: Float) -> Float {
        min(max(value.isFinite ? value : 0.0, 0.0), 1.0)
    }

    private static func mix(_ a: SIMD3<Float>, _ b: SIMD3<Float>, t: Float) -> SIMD3<Float> {
        a + (b - a) * t
    }
}

// MARK: - M24 cloud rules

/// M24 clouds: domain-warped soft fbm. No hard rectangular atlas patches.
enum M24CloudRules {
    static let uvScale: Float = 0.42
    static let horizonLift: Float = 0.35
    static let warpScale: Float = 0.70
    static let warpStrength: Float = 0.85
    static let baseScale: Float = 1.15
    static let detailScale: Float = 2.60
    static let baseWeight: Float = 0.78
    static let detailWeight: Float = 0.22
    static let coverageDay: Float = 0.54
    static let coverageOvercast: Float = 0.36
    static let softnessDay: Float = 0.20
    static let softnessOvercast: Float = 0.26
    static let maxOpacity: Float = 0.78
    static let horizonFadeStart: Float = 0.01
    static let horizonFadeEnd: Float = 0.30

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

// MARK: - M24 material rules

/// One material cell per ground surface. The world atlas checkerboard is
/// never mapped onto roads, sidewalks, promenades, sand, courtyards or water.
enum M24GroundFamily: String, CaseIterable {
    case asphalt
    case sidewalk
    case promenade
    case sand
    case courtyard
    case water

    var cellName: String {
        switch self {
        case .asphalt: return "M21RoadAlbedo"
        case .sidewalk: return "M21SidewalkAlbedo"
        case .promenade: return "M21SidewalkAlbedo pale stone"
        case .sand: return "warm beige sand"
        case .courtyard: return "lawn"
        case .water: return "ocean"
        }
    }

    var flag: Float {
        switch self {
        case .asphalt: return 1.0
        case .sidewalk: return 10.0
        case .promenade: return 12.0
        case .sand: return 11.0
        case .courtyard: return 23.0
        case .water: return 2.0
        }
    }
}

enum M24MaterialRules {
    static let courtyardFlag: Float = 23.0
    static let roadAlbedoScale: Float = 0.86
    static let sidewalkToneMin: Float = 0.93
    static let sidewalkToneMax: Float = 1.05
    static let promenadeTint = SIMD3<Float>(1.02, 0.98, 0.94)
    static let sandTint = SIMD3<Float>(1.06, 0.94, 0.76)
    static let facadeAtlasMix: Float = 0.78
    static let facadeGroundAO: Float = 0.62
    static let facadeGroundHeight: Float = 0.85
    static let contactAOStrength: Float = 0.58
    static let contactAOHeight: Float = 0.80
    static let litWindowNightBoost: Float = 1.60
    static let storefrontNightBoost: Float = 1.35
    static let palmBarkCell: Int = 11
    static let palmFrondCell: Int = 12
    static let worldAtlasMinEmissive: Float = 0.05

    static func groundFamily(for flag: Float) -> M24GroundFamily? {
        let rounded = flag.rounded()
        if abs(flag - rounded) > 0.25 { return nil }
        switch Int(rounded) {
        case 1: return .asphalt
        case 10: return .sidewalk
        case 12: return .promenade
        case 11: return .sand
        case 23: return .courtyard
        case 2: return .water
        default: return nil
        }
    }

    static func groundCellName(for flag: Float) -> String? {
        groundFamily(for: flag)?.cellName
    }

    static func usesDedicatedGroundMap(_ flag: Float) -> Bool {
        groundFamily(for: flag) != nil
    }

    static func isEmissiveSurface(emissive: Float) -> Bool {
        emissive > worldAtlasMinEmissive
    }

    /// World atlas cell for a surface, or nil when the surface must not sample
    /// the world atlas (dedicated ground maps, emissive lamps/neon, glass).
    static func worldCell(for flag: Float, emissive: Float = 0.0) -> Int? {
        if isEmissiveSurface(emissive: emissive) { return nil }
        if usesDedicatedGroundMap(flag) { return nil }
        return M23MaterialRules.worldCell(for: flag)
    }

    static func groundFlags() -> [Float] {
        M24GroundFamily.allCases.map { $0.flag }
    }

    static func groundFamiliesAreDistinct() -> Bool {
        Set(groundFlags()).count == M24GroundFamily.allCases.count
    }
}

// MARK: - M24 lighting rules

struct M24Lighting: Equatable {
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

/// M24 lighting: stronger SSAO and contact shadows, lower bloom threshold so
/// lamps, neon, headlights, taillights and lit shop windows bloom softly.
enum M24LightingRules {
    static let ssaoRadius: Float = 0.85
    static let ssaoBias: Float = 0.020
    static let ssaoIntensity: Float = 1.55
    static let ssaoIndirectStrength: Float = 1.0
    static let ssaoDirectStrength: Float = 0.55
    static let contactShadowStrength: Float = 0.85
    static let contactShadowRadius: Float = 1.10
    static let contactShadowHeight: Float = 0.16
    static let bloomThreshold: Float = 0.85
    static let bloomIntensityBase: Float = 0.85
    static let bloomNightBoost: Float = 0.45
    static let bloomGoldenBoost: Float = 0.20
    static let bloomRainBoost: Float = 0.15
    static let lampEmissiveNightBoost: Float = 1.45
    static let neonNightBoost: Float = 1.55
    static let headlightNightBoost: Float = 1.60
    static let litWindowNightBoost: Float = 1.60
    static let fogStartDistance: Float = M24FogRules.fogStartDistance

    static func ssaoSamples(for quality: GraphicsQuality) -> Int {
        switch quality {
        case .low: return 10
        case .medium: return 14
        case .high, .ultra: return 20
        }
    }

    static func bloomMipCount(for quality: GraphicsQuality) -> Int {
        quality.bloomMipCount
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
    ) -> M24Lighting {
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
        let contact = contactShadowStrength * (quality == .low ? 0.85 : 1.0)
        _ = timeOfDay
        return M24Lighting(
            goldenHour: golden,
            keyWarmth: keyWarmth,
            bloomIntensity: bloom,
            bloomThreshold: bloomThreshold,
            fogDensity: fogDensity,
            fogColor: fogColor,
            ssaoStrength: ssaoStrength,
            contactShadowStrength: contact,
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

// MARK: - M24 snapshot catalog

struct M24HeroCar: Equatable {
    let x: Float
    let z: Float
    let y: Float
    let yaw: Float
    let kind: Int
}

struct M24HeroPed: Equatable {
    let x: Float
    let z: Float
    let y: Float
    let yaw: Float
    let style: Int
    let tint: SIMD3<Float>
}

struct M24HeroProp: Equatable {
    let prototype: Int
    let x: Float
    let y: Float
    let z: Float
    let yaw: Float
    let scale: Float
}

struct M24SnapshotShot: Equatable {
    let index: Int
    let id: String
    let group: String
    let district: String
    let focus: String
    let timeOfDay: Float
    let nightFactor: Float
    let sunElevation: Float
    let rain: Float
    let camera: SIMD3<Float>
    let target: SIMD3<Float>
    let fovDegrees: Float
    let quality: String
    let debugView: Int
    let cars: [M24HeroCar]
    let peds: [M24HeroPed]
    let props: [M24HeroProp]
}

/// M24 catalog: 154 shots.
/// - 108 grid shots: 12 districts x 9 times of day, closer cameras.
/// - 9 material close-ups: asphalt, sidewalk, stucco, concrete, stone, glass,
///   car paint, metal, wood.
/// - 8 debug views: shadows, SSAO, bloom, reflections, environment
///   reflections, fog, ACES, Low vs High split.
/// - 16 Low/High pair shots: 8 scenes rendered at Low and High.
/// - 5 collision shots: car-building, car-prop, car-sea wall, pedestrian-prop,
///   sea wall gap.
/// - 8 close cameras: building, car at 5 m, shop front, crowd at 3 m, lamppost
///   and bench at 2 m, palm, night street, storefront.
enum M24SnapshotCatalog {
    static let width = 1280
    static let height = 720
    static let gridDistrictCount = 12
    static let gridTimeCount = 9
    static let gridCount = gridDistrictCount * gridTimeCount
    static let materialCloseUpCount = 9
    static let debugViewCount = 8
    static let qualityPairCount = 8
    static let qualityPairShotCount = qualityPairCount * 2
    static let collisionCount = 5
    static let closeUpCount = 8
    static let totalCount = gridCount + materialCloseUpCount + debugViewCount
        + qualityPairShotCount + collisionCount + closeUpCount
    static let expectedShotCount = 154
    static let groups: [String] = ["grid", "material", "debug", "qualityPair", "collision", "closeUp"]

    static let timesOfDay: [Float] = [0.27, 0.36, 0.50, 0.62, 0.71, 0.745, 0.79, 0.90, 0.95]
    static let timeNames: [String] = [
        "dawn", "morning", "midday", "afternoon", "goldenHour", "sunset", "dusk", "night", "nightRain"
    ]
    static let rainAmounts: [Float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.10, 0.25, 0.0, 0.85]
    static let focusNames: [String] = [
        "overview", "cars", "crowd", "shops", "facade", "palms", "street", "props", "skyline"
    ]
    static let materialNames: [String] = [
        "asphalt", "sidewalk", "stucco", "concrete", "stone", "glass", "carPaint", "metal", "wood"
    ]
    static let debugNames: [String] = [
        "shadows", "ssao", "bloom", "reflections", "envReflections", "fog", "aces", "lowVsHigh"
    ]
    static let pairNames: [String] = [
        "oceanDrive", "promenade", "shoreline", "coastalRoad", "coralHotel", "downtown", "courtyard", "nightStrip"
    ]
    static let collisionNames: [String] = [
        "carBuilding", "carProp", "carSeaWall", "pedProp", "seaWallGap"
    ]
    static let closeUpNames: [String] = [
        "building", "car5m", "shopFront", "crowd3m", "lampBench2m", "palm", "nightStreet", "storefront"
    ]
    static let pedTints: [SIMD3<Float>] = [
        SIMD3<Float>(0.82, 0.22, 0.20),
        SIMD3<Float>(0.18, 0.32, 0.62),
        SIMD3<Float>(0.86, 0.68, 0.22),
        SIMD3<Float>(0.22, 0.52, 0.34),
        SIMD3<Float>(0.52, 0.28, 0.58),
        SIMD3<Float>(0.80, 0.42, 0.14)
    ]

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

    // MARK: Ground and building helpers

    static func groundY(x: Float, z: Float) -> Float {
        let col = Int(floorf((x + 600.0) / 150.0))
        let row = Int(floorf((z + 600.0) / 150.0))
        if col < 0 || col > 7 || row < 0 || row > 7 { return 0.0 }
        if row == 0 {
            if z < -552.0 { return -0.06 }
            if z < -486.0 { return 0.05 }
            if z < -457.0 { return 0.16 }
            return 0.0
        }
        let center = CityPlan.chunkCenter(col: col, row: row)
        let dx = abs(x - center.x)
        let dz = abs(z - center.y)
        if dx <= CityPlan.sidewalkHalf && dz <= CityPlan.sidewalkHalf {
            return CityPlan.blockGroundY
        }
        return 0.0
    }

    static func findBuilding(style: BuildingStyle) -> (col: Int, row: Int, index: Int)? {
        let coords: [(Int, Int)] = [(3, 1), (4, 1), (3, 2), (4, 2), (2, 1), (2, 2)]
        for (col, row) in coords {
            guard let spec = CityPlan.chunk(col: col, row: row) else { continue }
            for (index, building) in spec.buildings.enumerated() where building.style == style {
                return (col: col, row: row, index: index)
            }
        }
        return nil
    }

    static func buildingFacade(
        col: Int,
        row: Int,
        buildingIndex: Int
    ) -> (point: SIMD3<Float>, normal: SIMD3<Float>, tangent: SIMD3<Float>, building: CityBuildingSpec)? {
        guard let spec = CityPlan.chunk(col: col, row: row),
              buildingIndex >= 0, buildingIndex < spec.buildings.count else { return nil }
        let b = spec.buildings[buildingIndex]
        let nx: Float
        let nz: Float
        switch b.facadeSide {
        case .positiveZ: nx = 0.0; nz = 1.0
        case .negativeZ: nx = 0.0; nz = -1.0
        case .positiveX: nx = 1.0; nz = 0.0
        case .negativeX: nx = -1.0; nz = 0.0
        }
        let half = (abs(nx) > 0.5 ? b.width : b.depth) * 0.5
        let point = SIMD3<Float>(
            b.centerX + nx * half,
            CityPlan.blockGroundY,
            b.centerZ + nz * half
        )
        let normal = SIMD3<Float>(nx, 0.0, nz)
        let tangent = SIMD3<Float>(nz, 0.0, -nx)
        return (point: point, normal: normal, tangent: tangent, building: b)
    }

    static func facadePoint(style: BuildingStyle) -> (point: SIMD3<Float>, normal: SIMD3<Float>, tangent: SIMD3<Float>, building: CityBuildingSpec)? {
        if let found = findBuilding(style: style),
           let facade = buildingFacade(col: found.col, row: found.row, buildingIndex: found.index) {
            return facade
        }
        if let facade = buildingFacade(col: 3, row: 1, buildingIndex: 0) {
            return facade
        }
        return nil
    }

    /// Returns the sunlit (+Z) front facade of a building in the chosen
    /// style, so material and close shots land on the warm side above the
    /// building sign.
    static func sunlitFacade(style: BuildingStyle) -> (point: SIMD3<Float>, normal: SIMD3<Float>, tangent: SIMD3<Float>, building: CityBuildingSpec)? {
        for (col, row) in [(3, 1), (4, 1), (3, 2), (4, 2), (2, 1), (2, 2)] {
            guard let spec = CityPlan.chunk(col: col, row: row) else { continue }
            for (index, building) in spec.buildings.enumerated()
            where building.style == style && building.facadeSide == .positiveZ {
                if let facade = buildingFacade(col: col, row: row, buildingIndex: index) {
                    return facade
                }
            }
        }
        for col in 1..<7 {
            for row in 1..<7 {
                guard let spec = CityPlan.chunk(col: col, row: row) else { continue }
                for (index, building) in spec.buildings.enumerated()
                where building.style == style && building.facadeSide == .positiveZ {
                    if let facade = buildingFacade(col: col, row: row, buildingIndex: index) {
                        return facade
                    }
                }
            }
        }
        return facadePoint(style: style)
    }

    /// Returns a sign-free side face of the same building (perpendicular to
    /// the front), so material shots never land on a building sign.
    static func sideFacade(style: BuildingStyle) -> (point: SIMD3<Float>, normal: SIMD3<Float>, tangent: SIMD3<Float>, building: CityBuildingSpec)? {
        guard let found = findBuilding(style: style),
              let front = buildingFacade(col: found.col, row: found.row, buildingIndex: found.index) else {
            return nil
        }
        let b = front.building
        let point: SIMD3<Float>
        let normal: SIMD3<Float>
        if abs(front.normal.z) > 0.5 {
            point = SIMD3<Float>(b.centerX + b.width * 0.5, CityPlan.blockGroundY, b.centerZ)
            normal = SIMD3<Float>(1.0, 0.0, 0.0)
        } else {
            point = SIMD3<Float>(b.centerX, CityPlan.blockGroundY, b.centerZ + b.depth * 0.5)
            normal = SIMD3<Float>(0.0, 0.0, 1.0)
        }
        let tangent = SIMD3<Float>(normal.z, 0.0, -normal.x)
        return (point: point, normal: normal, tangent: tangent, building: b)
    }

    // MARK: Builders

    private struct DistrictAnchor {
        let name: String
        let slug: String
        let camera: SIMD3<Float>
        let target: SIMD3<Float>
        let pedCenter: SIMD3<Float>
        let cars: [M24HeroCar]
        let fov: Float
    }

    /// Finds a courtyard block (CityPlan layout < 0.28) for the courtyard shots.
    static func courtyardCenter() -> SIMD2<Float> {
        for row in 1..<CityPlan.chunkCount {
            for col in 0..<CityPlan.chunkCount {
                if CityPlan.random(col: col, row: row, salt: 1) < 0.28 {
                    return CityPlan.chunkCenter(col: col, row: row)
                }
            }
        }
        return CityPlan.chunkCenter(col: 3, row: 1)
    }

    private static let districtAnchors: [DistrictAnchor] = {
        let cy = courtyardCenter()
        return [
            DistrictAnchor(
                name: "Ocean Drive Shops", slug: "oceanDriveShops",
                camera: SIMD3<Float>(-36.0, 2.4, -467.0), target: SIMD3<Float>(-66.0, 2.0, -459.5),
                pedCenter: SIMD3<Float>(-48.0, 0.16, -462.5), cars: [], fov: 58.0
            ),
            DistrictAnchor(
                name: "Promenade", slug: "promenade",
                camera: SIMD3<Float>(-30.0, 2.4, -469.0), target: SIMD3<Float>(-30.0, 1.4, -490.0),
                pedCenter: SIMD3<Float>(-30.0, 0.16, -479.0), cars: [], fov: 58.0
            ),
            DistrictAnchor(
                name: "Shoreline", slug: "shoreline",
                camera: SIMD3<Float>(-30.0, 2.2, -496.0), target: SIMD3<Float>(-30.0, 0.9, -515.0),
                pedCenter: SIMD3<Float>(-30.0, 0.05, -505.0), cars: [], fov: 58.0
            ),
            DistrictAnchor(
                name: "Coastal Road", slug: "coastalRoad",
                camera: SIMD3<Float>(-12.0, 4.0, -434.0), target: SIMD3<Float>(-12.0, 1.2, -472.0),
                pedCenter: SIMD3<Float>(-12.0, 0.16, -441.0),
                cars: [
                    M24HeroCar(x: -19.0, z: -453.5, y: 0.0, yaw: 1.5708, kind: 0),
                    M24HeroCar(x: -12.0, z: -453.5, y: 0.0, yaw: 1.5708, kind: 1),
                    M24HeroCar(x: -5.0, z: -453.5, y: 0.0, yaw: -1.5708, kind: 3)
                ],
                fov: 56.0
            ),
            DistrictAnchor(
                name: "Coral Hotel", slug: "coralHotel",
                camera: SIMD3<Float>(-78.0, 5.6, -436.0), target: SIMD3<Float>(-60.0, 2.0, -498.0),
                pedCenter: SIMD3<Float>(-75.2, 0.0, -445.6), cars: [], fov: 58.0
            ),
            DistrictAnchor(
                name: "Downtown", slug: "downtown",
                camera: SIMD3<Float>(0.0, 7.5, -382.0), target: SIMD3<Float>(0.0, 3.0, -452.0),
                pedCenter: SIMD3<Float>(0.0, 0.0, -396.0),
                cars: [
                    M24HeroCar(x: -1.75, z: -404.0, y: 0.0, yaw: 0.0, kind: 4),
                    M24HeroCar(x: 1.75, z: -416.0, y: 0.0, yaw: 3.1416, kind: 1),
                    M24HeroCar(x: -1.75, z: -428.0, y: 0.0, yaw: 0.0, kind: 6)
                ],
                fov: 58.0
            ),
            DistrictAnchor(
                name: "Courtyard", slug: "courtyard",
                camera: SIMD3<Float>(cy.x, 2.0, cy.y + 32.0), target: SIMD3<Float>(cy.x, 0.8, cy.y + 2.0),
                pedCenter: SIMD3<Float>(cy.x, 0.16, cy.y + 24.0), cars: [], fov: 58.0
            ),
            DistrictAnchor(
                name: "Palm Row", slug: "palmRow",
                camera: SIMD3<Float>(-48.0, 2.4, -468.0), target: SIMD3<Float>(-63.0, 3.4, -486.0),
                pedCenter: SIMD3<Float>(-56.0, 0.16, -477.0), cars: [], fov: 58.0
            ),
            DistrictAnchor(
                name: "Rooftops", slug: "rooftops",
                camera: SIMD3<Float>(0.0, 26.0, -388.0), target: SIMD3<Float>(0.0, 9.0, -430.0),
                pedCenter: SIMD3<Float>(0.0, 0.0, -400.0), cars: [], fov: 60.0
            ),
            DistrictAnchor(
                name: "Night Strip", slug: "nightStrip",
                camera: SIMD3<Float>(-10.0, 2.1, -467.0), target: SIMD3<Float>(-10.0, 1.8, -460.0),
                pedCenter: SIMD3<Float>(-10.0, 0.16, -462.8), cars: [], fov: 58.0
            ),
            DistrictAnchor(
                name: "Marina", slug: "marina",
                camera: SIMD3<Float>(120.0, 4.0, -478.0), target: SIMD3<Float>(120.0, 1.8, -524.0),
                pedCenter: SIMD3<Float>(120.0, 0.16, -485.5), cars: [], fov: 58.0
            ),
            DistrictAnchor(
                name: "Collins Corner", slug: "collinsCorner",
                camera: SIMD3<Float>(-150.0, 9.0, -370.0), target: SIMD3<Float>(-150.0, 3.0, -440.0),
                pedCenter: SIMD3<Float>(-150.0, 0.0, -384.0), cars: [], fov: 58.0
            )
        ]
    }()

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
        let id = String(format: "m24_%03d_%@", index, name)
        return M24SnapshotShot(
            index: index, id: id, group: group, district: district, focus: focus,
            timeOfDay: timeOfDay, nightFactor: night, sunElevation: elevation, rain: rain,
            camera: camera, target: target, fovDegrees: fov, quality: quality,
            debugView: debugView, cars: cars, peds: peds, props: props
        )
    }

    private static func crowd(
        center: SIMD3<Float>,
        count: Int,
        seed: Int,
        camera: SIMD3<Float>,
        radius: Float = 1.0
    ) -> [M24HeroPed] {
        var peds: [M24HeroPed] = []
        let offsets: [(Float, Float)] = [
            (-1.7, 0.5), (-0.6, -0.4), (0.7, 0.6), (1.6, -0.3), (0.1, 1.4), (-1.1, 1.3), (1.2, -1.1)
        ]
        for i in 0..<min(count, offsets.count) {
            let angle = Float(i) * 1.7 + Float(seed) * 0.9
            let px = center.x + offsets[i].0 * radius + 0.22 * sinf(angle)
            let pz = center.z + offsets[i].1 * radius + 0.22 * cosf(angle)
            let py = groundY(x: px, z: pz)
            let yaw = atan2f(camera.x - px, camera.z - pz)
            let style = (i + seed) % 6
            let tint = pedTints[(i + seed) % pedTints.count]
            peds.append(M24HeroPed(x: px, z: pz, y: py, yaw: yaw, style: style, tint: tint))
        }
        return peds
    }

    private static func buildShots() -> [M24SnapshotShot] {
        var out: [M24SnapshotShot] = []
        out.reserveCapacity(totalCount)
        var index = 0

        // 1. Grid: 12 districts x 9 times.
        for d in 0..<gridDistrictCount {
            let anchor = districtAnchors[d]
            for t in 0..<gridTimeCount {
                let time = timesOfDay[t]
                let rain = rainAmounts[t]
                let focus = focusNames[(d + t) % focusNames.count]
                let peds = crowd(
                    center: anchor.pedCenter, count: 5, seed: d * 9 + t,
                    camera: anchor.camera
                )
                let name = "grid_\(anchor.slug)_\(timeNames[t])"
                out.append(makeShot(
                    index: index, name: name, group: "grid", district: anchor.name, focus: focus,
                    timeOfDay: time, rain: rain, camera: anchor.camera, target: anchor.target,
                    fov: anchor.fov, cars: anchor.cars, peds: peds
                ))
                index += 1
            }
        }

        // 2. Material close-ups.
        let midday = timesOfDay[2]
        let golden = timesOfDay[4]
        let night = timesOfDay[7]
        let stuccoFacade = sunlitFacade(style: .artDeco)
        let concreteFacade = sunlitFacade(style: .modern)
        let glassFacade = sunlitFacade(style: .artDeco)
        let metalLamp = M24HeroProp(
            prototype: CityProto.lamp, x: -48.0, y: 0.05, z: -490.5, yaw: 0.0, scale: 1.0
        )
        let woodBench = M24HeroProp(
            prototype: CityProto.bench, x: -21.0, y: 0.16, z: -470.0, yaw: 0.3, scale: 1.0
        )
        var materialSpecs: [(String, SIMD3<Float>, SIMD3<Float>, Float, [M24HeroCar], [M24HeroPed], [M24HeroProp])] = []
        // 0 asphalt: mid-street on the x = 0 road, looking along the lane.
        materialSpecs.append(("asphalt", SIMD3<Float>(0.0, 1.35, -310.0), SIMD3<Float>(0.0, 0.0, -303.0), 55.0, [], [], []))
        // 1 sidewalk: the block-corner sidewalk strip east of the (-75, -375) block.
        materialSpecs.append(("sidewalk", SIMD3<Float>(-9.2, 1.5, -348.0), SIMD3<Float>(-9.6, 0.16, -344.0), 55.0, [], [], []))
        // 2 stucco: sunlit art deco window bay on an upper floor above the
        // building sign, seen from 5.5 m.
        if let f = stuccoFacade {
            let cam = f.point + f.normal * 5.5 + SIMD3<Float>(0.0, 12.25, 0.0)
            let tgt = f.point + f.normal * 0.05 + SIMD3<Float>(0.0, 12.25, 0.0)
            materialSpecs.append(("stucco", cam, tgt, 46.0, [], [], []))
        } else {
            materialSpecs.append(("stucco", SIMD3<Float>(0.0, 5.2, -322.0), SIMD3<Float>(0.0, 5.2, -310.0), 46.0, [], [], []))
        }
        // 3 concrete: sunlit modern window band on an upper floor above the
        // building sign, seen from 8 m.
        if let f = concreteFacade {
            let cam = f.point + f.normal * 8.0 + f.tangent * 4.6 + SIMD3<Float>(0.0, 12.25, 0.0)
            let tgt = f.point + f.normal * 0.05 + f.tangent * 4.6 + SIMD3<Float>(0.0, 12.25, 0.0)
            materialSpecs.append(("concrete", cam, tgt, 50.0, [], [], []))
        } else {
            materialSpecs.append(("concrete", SIMD3<Float>(0.0, 5.2, -330.0), SIMD3<Float>(0.0, 5.2, -318.0), 50.0, [], [], []))
        }
        // 4 stone: sunlit sea wall face seen from the promenade at 2.5 m.
        materialSpecs.append(("stone", SIMD3<Float>(-18.0, 1.05, -483.4), SIMD3<Float>(-18.0, 0.58, -485.9), 44.0, [], [], []))
        // 5 glass: sunlit upper-floor art deco window on the front facade at 3 m.
        if let f = glassFacade {
            let cam = f.point + f.normal * 3.0 + SIMD3<Float>(0.0, 12.25, 0.0)
            let tgt = f.point + f.normal * 0.05 + SIMD3<Float>(0.0, 12.25, 0.0)
            materialSpecs.append(("glass", cam, tgt, 46.0, [], [], []))
        } else {
            materialSpecs.append(("glass", SIMD3<Float>(0.0, 5.2, -330.0), SIMD3<Float>(0.0, 5.2, -318.0), 46.0, [], [], []))
        }
        // 6 car paint: deep red coupe on the beach road, lit from the north.
        let heroCar = M24HeroCar(x: -30.0, z: -453.5, y: 0.0, yaw: 1.5708, kind: 0)
        materialSpecs.append(("carPaint", SIMD3<Float>(-30.0, 1.15, -449.3), SIMD3<Float>(-30.0, 0.72, -453.5), 48.0, [heroCar], [], []))
        // 7 metal: promenade lamp post at 2 m.
        materialSpecs.append(("metal", SIMD3<Float>(-46.0, 2.3, -488.6), SIMD3<Float>(-48.0, 3.4, -490.5), 52.0, [], [], [metalLamp]))
        // 8 wood: bench at 2 m.
        materialSpecs.append(("wood", SIMD3<Float>(-19.4, 0.95, -468.4), SIMD3<Float>(-21.0, 0.55, -470.0), 50.0, [], [], [woodBench]))
        for spec in materialSpecs {
            out.append(makeShot(
                index: index, name: "material_\(spec.0)", group: "material", district: spec.0,
                focus: "material", timeOfDay: midday, rain: 0.0, camera: spec.1, target: spec.2,
                fov: spec.3, cars: spec.4, peds: spec.5, props: spec.6
            ))
            index += 1
        }

        // 3. Debug views.
        let shopCam = SIMD3<Float>(-10.0, 2.1, -467.0)
        let shopTarget = SIMD3<Float>(-10.0, 1.8, -460.0)
        let streetCam = SIMD3<Float>(0.0, 2.6, -322.0)
        let streetTarget = SIMD3<Float>(0.0, 1.4, -306.0)
        let streetCars = [
            M24HeroCar(x: 1.75, z: -308.5, y: 0.0, yaw: 0.0, kind: 0),
            M24HeroCar(x: -1.75, z: -304.0, y: 0.0, yaw: 3.1416, kind: 1),
            M24HeroCar(x: 1.75, z: -299.5, y: 0.0, yaw: 0.0, kind: 4)
        ]
        let shopCrowd3 = crowd(center: SIMD3<Float>(-10.0, 0.16, -462.8), count: 3, seed: 12, camera: shopCam, radius: 1.0)
        let shopCrowd4 = crowd(center: SIMD3<Float>(-10.0, 0.16, -462.8), count: 4, seed: 11, camera: shopCam, radius: 1.0)
        let streetCrowd3 = crowd(center: SIMD3<Float>(0.8, 0.0, -313.5), count: 3, seed: 16, camera: streetCam, radius: 0.8)
        let streetCrowd4 = crowd(center: SIMD3<Float>(0.8, 0.0, -313.5), count: 4, seed: 15, camera: streetCam, radius: 0.8)
        let debugSpecs: [(String, Float, Float, SIMD3<Float>, SIMD3<Float>, [M24HeroCar], [M24HeroPed])] = [
            ("shadows", midday, 0.0, streetCam, streetTarget, streetCars, streetCrowd4),
            ("ssao", midday, 0.0, SIMD3<Float>(-44.0, 1.65, -493.2), SIMD3<Float>(-44.0, 1.05, -497.2), [], crowd(center: SIMD3<Float>(-44.0, 0.05, -497.0), count: 6, seed: 13, camera: SIMD3<Float>(-44.0, 1.65, -493.2), radius: 1.5)),
            ("bloom", night, 0.0, shopCam, shopTarget, [], shopCrowd3),
            ("reflections", night, 0.25, streetCam, streetTarget, streetCars, streetCrowd4),
            ("envReflections", midday, 0.0, streetCam, streetTarget, streetCars, streetCrowd4),
            ("fog", golden, 0.0, streetCam, streetTarget, streetCars, streetCrowd4),
            ("aces", golden, 0.0, shopCam, shopTarget, [], shopCrowd4),
            ("lowVsHigh", midday, 0.0, streetCam, streetTarget, streetCars, streetCrowd4)
        ]
        for (i, spec) in debugSpecs.enumerated() {
            out.append(makeShot(
                index: index, name: "debug_\(debugNames[i])", group: "debug", district: "debug",
                focus: spec.0, timeOfDay: spec.1, rain: spec.2, camera: spec.3, target: spec.4,
                fov: 56.0, debugView: i + 1, cars: spec.5, peds: spec.6
            ))
            index += 1
        }

        // 4. Low/High pairs.
        let cy = courtyardCenter()
        let courtyardCam = SIMD3<Float>(cy.x, 2.0, cy.y + 32.0)
        let courtyardTarget = SIMD3<Float>(cy.x, 0.8, cy.y + 2.0)
        let courtyardCrowd = crowd(center: SIMD3<Float>(cy.x, 0.16, cy.y + 24.0), count: 4, seed: 27, camera: courtyardCam, radius: 1.0)
        let promenadeCam = SIMD3<Float>(-30.0, 2.4, -469.0)
        let promenadeTarget = SIMD3<Float>(-30.0, 1.4, -490.0)
        let promenadeCrowd = crowd(center: SIMD3<Float>(-30.0, 0.16, -479.0), count: 4, seed: 22, camera: promenadeCam, radius: 1.0)
        let shoreCam = SIMD3<Float>(-30.0, 2.2, -496.0)
        let shoreTarget = SIMD3<Float>(-30.0, 0.9, -515.0)
        let shoreCrowd = crowd(center: SIMD3<Float>(-30.0, 0.05, -505.0), count: 3, seed: 23, camera: shoreCam, radius: 1.0)
        let coralCam = SIMD3<Float>(-78.0, 5.6, -436.0)
        let coralTarget = SIMD3<Float>(-60.0, 2.0, -498.0)
        let coralCrowd = crowd(center: SIMD3<Float>(-75.2, 0.0, -445.6), count: 4, seed: 25, camera: coralCam, radius: 1.0)
        let nightCrowd = crowd(center: SIMD3<Float>(-10.0, 0.16, -462.8), count: 4, seed: 33, camera: shopCam, radius: 1.0)
        let pairSpecs: [(String, Float, Float, SIMD3<Float>, SIMD3<Float>, [M24HeroCar], [M24HeroPed])] = [
            ("oceanDrive", midday, 0.0, shopCam, shopTarget, [], shopCrowd4),
            ("promenade", golden, 0.0, promenadeCam, promenadeTarget, [], promenadeCrowd),
            ("shoreline", midday, 0.0, shoreCam, shoreTarget, [], shoreCrowd),
            ("coastalRoad", midday, 0.0, streetCam, streetTarget, streetCars, streetCrowd4),
            ("coralHotel", timesOfDay[5], 0.10, coralCam, coralTarget, [], coralCrowd),
            ("downtown", night, 0.0, streetCam, streetTarget, streetCars, streetCrowd3),
            ("courtyard", midday, 0.0, courtyardCam, courtyardTarget, [], courtyardCrowd),
            ("nightStrip", night, 0.0, shopCam, shopTarget, [], nightCrowd)
        ]
        for spec in pairSpecs {
            for quality in ["low", "high"] {
                out.append(makeShot(
                    index: index, name: "pair_\(spec.0)_\(quality)", group: "qualityPair",
                    district: spec.0, focus: "qualityPair", timeOfDay: spec.1, rain: spec.2,
                    camera: spec.3, target: spec.4, fov: 56.0, quality: quality,
                    cars: spec.5, peds: spec.6
                ))
                index += 1
            }
        }

        // 5. Collision shots.
        let sedanDef = CarCatalog.definition(for: .sedan)
        let coupeDef = CarCatalog.definition(for: .coupe)
        // 5a. Car touching a building.
        if let facade = buildingFacade(col: 3, row: 1, buildingIndex: 0) {
            let carPos = facade.point + facade.normal * (sedanDef.halfLength + 0.02)
            let yaw = atan2f(facade.normal.x, facade.normal.z)
            let car = M24HeroCar(x: carPos.x, z: carPos.z, y: facade.point.y, yaw: yaw, kind: 1)
            let cam = carPos + facade.normal * 6.0 + facade.tangent * 3.2 + SIMD3<Float>(0.0, 2.2, 0.0)
            let tgt = carPos + SIMD3<Float>(0.0, 0.8, 0.0)
            out.append(makeShot(
                index: index, name: "collision_carBuilding", group: "collision", district: "collision",
                focus: "carBuilding", timeOfDay: midday, rain: 0.0, camera: cam, target: tgt,
                fov: 50.0, cars: [car]
            ))
        } else {
            out.append(makeShot(
                index: index, name: "collision_carBuilding", group: "collision", district: "collision",
                focus: "carBuilding", timeOfDay: midday, rain: 0.0,
                camera: SIMD3<Float>(-30.0, 2.2, -440.0), target: SIMD3<Float>(-30.0, 1.0, -446.0),
                fov: 50.0, cars: [M24HeroCar(x: -30.0, z: -446.6, y: 0.0, yaw: 0.0, kind: 1)]
            ))
        }
        index += 1
        // 5b. Car touching a promenade lamp.
        let carProp = M24HeroCar(x: -25.0, z: -465.0, y: 0.16, yaw: 1.5708, kind: 0)
        let propLampZ = -465.0 - coupeDef.halfWidth - 0.37
        let propLamp = M24HeroProp(prototype: CityProto.lamp, x: -25.0, y: 0.16, z: propLampZ, yaw: 0.0, scale: 1.0)
        out.append(makeShot(
            index: index, name: "collision_carProp", group: "collision", district: "collision",
            focus: "carProp", timeOfDay: midday, rain: 0.0,
            camera: SIMD3<Float>(-28.8, 1.8, -468.9), target: SIMD3<Float>(-25.0, 0.8, propLampZ + 0.4),
            fov: 50.0, cars: [carProp], props: [propLamp]
        ))
        index += 1
        // 5c. Car touching the sea wall.
        let seaWallNorthFace: Float = -486.11
        let carWallZ = seaWallNorthFace + coupeDef.halfWidth + 0.02
        let carWall = M24HeroCar(x: -30.0, z: carWallZ, y: 0.16, yaw: 1.5708, kind: 0)
        out.append(makeShot(
            index: index, name: "collision_carSeaWall", group: "collision", district: "collision",
            focus: "carSeaWall", timeOfDay: midday, rain: 0.0,
            camera: SIMD3<Float>(-34.6, 2.0, carWallZ + 3.6), target: SIMD3<Float>(-30.0, 0.8, carWallZ - 0.3),
            fov: 50.0, cars: [carWall]
        ))
        index += 1
        // 5d. Pedestrian touching a bench.
        let benchX: Float = -18.0
        let benchZ: Float = -482.6
        let benchProp = M24HeroProp(prototype: CityProto.bench, x: benchX, y: 0.16, z: benchZ, yaw: 0.0, scale: 1.0)
        let pedZ = benchZ + 0.35 + 0.25
        let pedPropCam = SIMD3<Float>(benchX - 3.0, 1.5, benchZ + 3.1)
        let pedProp = M24HeroPed(
            x: benchX, z: pedZ, y: 0.16, yaw: 3.1416, style: 2,
            tint: pedTints[1]
        )
        out.append(makeShot(
            index: index, name: "collision_pedProp", group: "collision", district: "collision",
            focus: "pedProp", timeOfDay: midday, rain: 0.0,
            camera: pedPropCam, target: SIMD3<Float>(benchX, 0.9, benchZ + 0.1),
            fov: 50.0, peds: [pedProp], props: [benchProp]
        ))
        index += 1
        // 5e. Sea wall gap: two pedestrians beyond the wall line.
        let gapCam = SIMD3<Float>(-30.0, 2.2, -480.5)
        let gapPeds = [
            M24HeroPed(x: -30.8, z: -487.5, y: 0.05, yaw: 3.1416, style: 0, tint: pedTints[0]),
            M24HeroPed(x: -29.2, z: -488.5, y: 0.05, yaw: 3.1416, style: 4, tint: pedTints[3])
        ]
        out.append(makeShot(
            index: index, name: "collision_seaWallGap", group: "collision", district: "collision",
            focus: "seaWallGap", timeOfDay: midday, rain: 0.0,
            camera: gapCam, target: SIMD3<Float>(-30.0, 0.6, -490.0),
            fov: 55.0, peds: gapPeds
        ))
        index += 1

        // 6. Close cameras.
        // 6a. Sunlit building front with a small group at the entrance.
        if let f = stuccoFacade {
            let cam = f.point + f.normal * 12.0 + SIMD3<Float>(0.0, 4.6, 0.0)
            let tgt = f.point + f.normal * 0.05 + f.tangent * 1.5 + SIMD3<Float>(0.0, 6.2, 0.0)
            let shopFront = f.point + f.normal * 2.0
            func frontPed(_ offset: Float, _ style: Int, _ tint: SIMD3<Float>) -> M24HeroPed {
                let px = shopFront.x + f.tangent.x * offset
                let pz = shopFront.z + f.tangent.z * offset
                let yaw = atan2f(cam.x - px, cam.z - pz)
                return M24HeroPed(x: px, z: pz, y: groundY(x: px, z: pz), yaw: yaw, style: style, tint: tint)
            }
            let peds = [
                frontPed(-2.2, 1, pedTints[0]),
                frontPed(1.8, 3, pedTints[1]),
                frontPed(3.6, 5, pedTints[2])
            ]
            out.append(makeShot(
                index: index, name: "close_building", group: "closeUp", district: "closeUp",
                focus: "building", timeOfDay: midday, rain: 0.0, camera: cam, target: tgt,
                fov: 58.0, peds: peds
            ))
        } else {
            out.append(makeShot(
                index: index, name: "close_building", group: "closeUp", district: "closeUp",
                focus: "building", timeOfDay: midday, rain: 0.0,
                camera: SIMD3<Float>(0.0, 5.2, -324.0), target: SIMD3<Float>(0.0, 6.8, -312.0), fov: 55.0
            ))
        }
        index += 1
        // 6b. Car at 5 m.
        let car5 = M24HeroCar(x: -30.0, z: -453.5, y: 0.0, yaw: 1.5708, kind: 0)
        out.append(makeShot(
            index: index, name: "close_car5m", group: "closeUp", district: "closeUp",
            focus: "car5m", timeOfDay: midday, rain: 0.0,
            camera: SIMD3<Float>(-30.0, 1.35, -448.8), target: SIMD3<Float>(-30.0, 0.75, -453.5),
            fov: 48.0, cars: [car5]
        ))
        index += 1
        // 6c. Shop front.
        let shopCamFront = SIMD3<Float>(-66.0, 1.8, -468.0)
        let shopPeds = crowd(center: SIMD3<Float>(-66.0, 0.16, -463.4), count: 2, seed: 31, camera: shopCamFront, radius: 1.2)
        out.append(makeShot(
            index: index, name: "close_shopFront", group: "closeUp", district: "closeUp",
            focus: "shopFront", timeOfDay: midday, rain: 0.0,
            camera: shopCamFront, target: SIMD3<Float>(-66.0, 2.0, -459.5),
            fov: 55.0, peds: shopPeds
        ))
        index += 1
        // 6d. Crowd at about 3 m.
        let crowdCam = SIMD3<Float>(-44.0, 1.65, -493.0)
        let crowdPeds = crowd(center: SIMD3<Float>(-44.0, 0.05, -497.4), count: 6, seed: 32, camera: crowdCam, radius: 0.55)
        out.append(makeShot(
            index: index, name: "close_crowd3m", group: "closeUp", district: "closeUp",
            focus: "crowd3m", timeOfDay: midday, rain: 0.0,
            camera: crowdCam, target: SIMD3<Float>(-44.0, 1.1, -497.0),
            fov: 46.0, peds: crowdPeds
        ))
        index += 1
        // 6e. Bench at 2 m.
        let closeBench = M24HeroProp(
            prototype: CityProto.bench, x: -18.0, y: 0.16, z: -482.2, yaw: 0.15, scale: 1.0
        )
        out.append(makeShot(
            index: index, name: "close_lampBench2m", group: "closeUp", district: "closeUp",
            focus: "lampBench2m", timeOfDay: golden, rain: 0.0,
            camera: SIMD3<Float>(-19.6, 1.3, -480.4), target: SIMD3<Float>(-18.0, 0.92, -482.0),
            fov: 50.0, props: [closeBench]
        ))
        index += 1
        // 6f. Palm.
        let closePalm = M24HeroProp(
            prototype: CityProto.palm, x: -32.0, y: 0.16, z: -470.0, yaw: 0.6, scale: 1.15
        )
        out.append(makeShot(
            index: index, name: "close_palm", group: "closeUp", district: "closeUp",
            focus: "palm", timeOfDay: midday, rain: 0.0,
            camera: SIMD3<Float>(-28.6, 2.6, -474.2), target: SIMD3<Float>(-32.0, 5.0, -470.0),
            fov: 58.0, props: [closePalm]
        ))
        index += 1
        // 6g. Night street.
        out.append(makeShot(
            index: index, name: "close_nightStreet", group: "closeUp", district: "closeUp",
            focus: "nightStreet", timeOfDay: night, rain: 0.0,
            camera: shopCam, target: shopTarget, fov: 56.0, peds: nightCrowd
        ))
        index += 1
        // 6h. Storefront (garage) at night.
        let storeCam = SIMD3<Float>(56.0, 1.8, -468.0)
        let storePeds = crowd(center: SIMD3<Float>(56.0, 0.16, -463.5), count: 2, seed: 34, camera: storeCam, radius: 1.2)
        out.append(makeShot(
            index: index, name: "close_storefront", group: "closeUp", district: "closeUp",
            focus: "storefront", timeOfDay: night, rain: 0.0,
            camera: storeCam, target: SIMD3<Float>(56.0, 2.0, -459.5),
            fov: 55.0, peds: storePeds
        ))
        index += 1

        return out
    }
}

// MARK: - M24 changelog rules

enum M24ChangelogRules {
    static let requiredVersions: [String] = [
        "1.14.0", "1.13.0", "1.12.0", "1.11.0", "1.10.0", "1.9.0", "1.8.0",
        "1.7.0", "1.6.0", "1.5.0", "1.4.0", "1.3.0", "1.2.0", "1.1.0", "1.0.0"
    ]
    static let requiredSections: [String] = ["### Added", "### Changed", "### Fixed", "### CI run"]
    static let requiredBuildToken = "build 26"
    static let requiredVersionHeading = "## [1.14.0]"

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
