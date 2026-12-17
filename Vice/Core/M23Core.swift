import Foundation
import simd

// M23 Phase 5: full PBR materials, ACES tone mapping, multi-scale SSAO,
// runtime sky environment capture, split-sum IBL, golden-hour lighting and
// fog, the offscreen snapshot catalog, and the release/changelog rules for
// v1.13.0. Pure Swift so the headless self-test can check every rule.

enum M23Version {
    static let marketing = "1.13.0"
    static let build = 25
    static let label = "VICE 1.13.0 · M23"
    static let settingsLabel = "VICE 1.13.0 · BUILD 25"
    static let tag = "v1.13.0"
    static let ipaName = "Vice_v1.13.0.ipa"
    static let screenshotsName = "Vice_v1.13.0_screenshots.zip"
}

enum M23ReleaseRules {
    static let expectedBundleID = "com.tyty97299.vice"
    static let expectedMarketing = M23Version.marketing
    static let expectedBuild = String(M23Version.build)
    static let expectedIPAName = M23Version.ipaName
    static let expectedScreenshotsName = M23Version.screenshotsName
    static let expectedTag = M23Version.tag
    static let minimumIPABytes = 100_000
    static let targetIPABytes = 80 * 1024 * 1024
    static let maximumIPABytes = 150 * 1024 * 1024
    static let minimumScreenshotZipBytes = 250_000
    static let maximumScreenshotZipBytes = 120 * 1024 * 1024
    static let maximumAppBytes = M16PerformanceGuard.maxAppBytes

    static func ipaSizeIsHealthy(_ bytes: Int) -> Bool {
        bytes > minimumIPABytes && bytes < maximumIPABytes
    }

    static func ipaMeetsTarget(_ bytes: Int) -> Bool {
        bytes > minimumIPABytes && bytes <= targetIPABytes
    }

    static func screenshotZipIsHealthy(_ bytes: Int) -> Bool {
        bytes > minimumScreenshotZipBytes && bytes < maximumScreenshotZipBytes
    }

    static func bundleIsCurrent(identifier: String, marketing: String, build: String) -> Bool {
        identifier == expectedBundleID
            && marketing == expectedMarketing
            && build == expectedBuild
    }

    static func ipaNameMatches(_ name: String, marketing: String) -> Bool {
        name == "Vice_v\(marketing).ipa"
    }

    static func screenshotsNameMatches(_ name: String, marketing: String) -> Bool {
        name == "Vice_v\(marketing)_screenshots.zip"
    }

    static func releaseAssetNames() -> [String] {
        [expectedIPAName, expectedScreenshotsName]
    }
}

// MARK: - PBR material rules

enum M23AssetKind: String, CaseIterable {
    case worldAlbedo
    case worldNormal
    case worldORM
    case roadORM
    case sidewalkORM
    case carPaintORM
    case propsNormal
    case propsORM
    case characterAlbedo
    case characterNormal
    case characterORM
    case atlasORM
}

enum M23TextureRules {
    static let astcBlockSize = 4
    static let astcBytesPerBlock = 16
    static let ormPacking = "AO=R, roughness=G, metallic=B"

    static func isSRGB(_ kind: M23AssetKind) -> Bool {
        switch kind {
        case .worldAlbedo, .characterAlbedo:
            return true
        default:
            return false
        }
    }

    static func usesMipmaps(_ kind: M23AssetKind) -> Bool {
        true
    }

    static func usesASTC(_ kind: M23AssetKind) -> Bool {
        true
    }

    static func pixelFormatName(_ kind: M23AssetKind) -> String {
        isSRGB(kind) ? "astc4x4-srgb" : "astc4x4-linear"
    }

    static func mipCount(width: Int, height: Int) -> Int {
        let largest = max(max(width, 1), max(height, 1))
        return Int(floorf(log2f(Float(largest)))) + 1
    }

    static func textureBytes(width: Int, height: Int, astc: Bool = true, mipmaps: Bool = true) -> Int {
        let w = max(width, 0)
        let h = max(height, 0)
        guard w > 0, h > 0 else { return 0 }
        let base: Int
        if astc {
            let bw = (w + astcBlockSize - 1) / astcBlockSize
            let bh = (h + astcBlockSize - 1) / astcBlockSize
            base = bw * bh * astcBytesPerBlock
        } else {
            base = w * h * 4
        }
        return mipmaps ? base + base / 3 : base
    }
}

enum M23AssetCatalog {
    static let worldAtlasHighName = "M23WorldAlbedoHigh"
    static let worldAtlasMediumName = "M23WorldAlbedoMedium"
    static let worldAtlasLowName = "M23WorldAlbedoLow"
    static let worldNormalName = "M23WorldNormal"
    static let worldNormalLowName = "M23WorldNormalLow"
    static let worldORMName = "M23WorldORM"
    static let worldORMLowName = "M23WorldORMLow"
    static let roadORMName = "M23RoadORM"
    static let roadORMLowName = "M23RoadORMLow"
    static let sidewalkORMName = "M23SidewalkORM"
    static let sidewalkORMLowName = "M23SidewalkORMLow"
    static let carPaintORMName = "M23CarPaintORM"
    static let propsNormalName = "M23PropsNormal"
    static let propsNormalLowName = "M23PropsNormalLow"
    static let propsORMName = "M23PropsORM"
    static let propsORMLowName = "M23PropsORMLow"
    static let characterAlbedoName = "M23CharacterAlbedo"
    static let characterNormalName = "M23CharacterNormal"
    static let characterORMName = "M23CharacterORM"
    static let atlasORMName = "M23AtlasORM"
    static let atlasORMLowName = "M23AtlasORMLow"

    static let worldCellNames: [String] = [
        "stucco", "paintedConcrete", "roughConcrete", "stone",
        "terrazzo", "wood", "paintedMetal", "corrugatedMetal",
        "roofTile", "asphaltPatch", "sand", "palmBark",
        "palmFrond", "fabric", "leather", "paintedTrim"
    ]

    static let characterCellNames: [String] = ["skin", "cloth", "hair", "leather"]

    static func worldAtlasName(for quality: GraphicsQuality) -> String {
        switch quality {
        case .low: return worldAtlasLowName
        case .medium: return worldAtlasMediumName
        case .high, .ultra: return worldAtlasHighName
        }
    }

    static func worldAtlasDimension(for quality: GraphicsQuality) -> Int {
        switch quality {
        case .low: return 512
        case .medium: return 1024
        case .high, .ultra: return 2048
        }
    }

    static func worldNormalAssetName(for quality: GraphicsQuality) -> String {
        quality == .low ? worldNormalLowName : worldNormalName
    }

    static func worldORMAssetName(for quality: GraphicsQuality) -> String {
        quality == .low ? worldORMLowName : worldORMName
    }

    static func roadORMAssetName(for quality: GraphicsQuality) -> String {
        quality == .low ? roadORMLowName : roadORMName
    }

    static func sidewalkORMAssetName(for quality: GraphicsQuality) -> String {
        quality == .low ? sidewalkORMLowName : sidewalkORMName
    }

    static func propsNormalAssetName(for quality: GraphicsQuality) -> String {
        quality == .low ? propsNormalLowName : propsNormalName
    }

    static func propsORMAssetName(for quality: GraphicsQuality) -> String {
        quality == .low ? propsORMLowName : propsORMName
    }

    static func atlasORMAssetName(for quality: GraphicsQuality) -> String {
        quality == .low ? atlasORMLowName : atlasORMName
    }

    static func worldTextureNames(for quality: GraphicsQuality) -> [String] {
        [
            worldAtlasName(for: quality),
            worldNormalAssetName(for: quality),
            worldORMAssetName(for: quality),
            roadORMAssetName(for: quality),
            sidewalkORMAssetName(for: quality),
            carPaintORMName,
            propsNormalAssetName(for: quality),
            propsORMAssetName(for: quality),
            characterAlbedoName,
            characterNormalName,
            characterORMName,
            atlasORMAssetName(for: quality)
        ]
    }

    static func worldTextureBytes(for quality: GraphicsQuality) -> Int {
        let atlasDim = worldAtlasDimension(for: quality)
        let mapDim = quality == .low ? 512 : 1024
        var bytes = 0
        bytes += M23TextureRules.textureBytes(width: atlasDim, height: atlasDim) * 3
        bytes += M23TextureRules.textureBytes(width: mapDim, height: mapDim) * 6
        bytes += M23TextureRules.textureBytes(width: 512, height: 512) * 4
        return bytes
    }

    static func totalWorldTextureBytes(for quality: GraphicsQuality) -> Int {
        M22AssetCatalog.worldTextureBytes(for: quality)
            + worldTextureBytes(for: quality)
    }

    static func textureBudgetBytes(for quality: GraphicsQuality) -> Int {
        M21AssetCatalog.textureBudgetBytes(for: quality)
    }

    static func fitsBudget(_ quality: GraphicsQuality) -> Bool {
        let bytes = totalWorldTextureBytes(for: quality)
        return bytes > 0 && bytes <= textureBudgetBytes(for: quality)
            && bytes < M16PerformanceGuard.maxAppBytes
    }

    static func allNames() -> [String] {
        var names: [String] = []
        for quality in GraphicsQuality.allCases {
            names.append(contentsOf: worldTextureNames(for: quality))
        }
        return Array(Set(names)).sorted()
    }
}

enum M23MaterialRules {
    static let worldAtlasColumns = 4
    static let worldAtlasRows = 4
    static let worldAtlasCellCount = 16
    static let characterAtlasColumns = 2
    static let characterAtlasRows = 2
    static let worldAtlasScale: Float = 0.35
    static let worldNormalStrength: Float = 0.75
    static let roadNormalStrength: Float = 0.55
    static let sidewalkNormalStrength: Float = 0.45
    static let propsNormalStrength: Float = 0.70
    static let characterNormalStrength: Float = 0.55
    static let carPaintNormalStrength: Float = 0.35
    static let atlasNormalStrength: Float = 0.50

    static let roadFlag: Float = 1.0
    static let waterFlag: Float = 2.0
    static let stuccoFlag: Float = 5.0
    static let concreteFlag: Float = 6.0
    static let stoneFlag: Float = 7.0
    static let glassFlag: Float = 8.0
    static let foliageFlag: Float = 9.0
    static let sidewalkFlag: Float = 10.0
    static let sandFlag: Float = 11.0
    static let promenadeFlag: Float = 12.0
    static let skinFlag: Float = 13.0
    static let clothFlag: Float = 14.0
    static let hairFlag: Float = 15.0
    static let leatherFlag: Float = 16.0
    static let neonFlag: Float = 17.0
    static let decalFlag: Float = 18.0
    static let trimFlag: Float = 19.0
    static let atlasFlag: Float = 20.0
    static let propsFlag: Float = 22.0

    static func usesRoadORM(_ flag: Float) -> Bool {
        abs(flag - roadFlag) < 0.5 || abs(flag - decalFlag) < 0.5
    }

    static func usesSidewalkORM(_ flag: Float) -> Bool {
        abs(flag - sidewalkFlag) < 0.5 || abs(flag - promenadeFlag) < 0.5
    }

    static func usesPropsPBR(_ flag: Float) -> Bool {
        abs(flag - propsFlag) < 0.5
    }

    static func usesAtlasORM(_ flag: Float) -> Bool {
        abs(flag - atlasFlag) < 0.5
    }

    static func usesCarPaintORM(_ flag: Float, metallic: Float) -> Bool {
        abs(flag) < 0.5 && metallic > 0.25
    }

    static func characterCell(for flag: Float) -> Int? {
        let index = Int(flag.rounded()) - 13
        guard index >= 0, index < characterCellNames.count else { return nil }
        return index
    }

    static let characterCellNames = M23AssetCatalog.characterCellNames

    /// World material atlas cell for a mesh material flag. Returns nil when
    /// the flag uses a dedicated road, sidewalk, car, glass, neon, decal,
    /// character, prop or atlas path instead.
    static func worldCell(for flag: Float) -> Int? {
        let f = flag.rounded()
        if abs(flag - f) > 0.25 { return nil }
        switch Int(f) {
        case 5: return 0      // stucco
        case 6: return 2      // rough concrete
        case 7: return 3      // stone
        case 9: return 12     // palm frond
        case 11: return 10    // sand
        case 19: return 6     // painted metal trim
        case 0: return 15     // generic painted trim
        default: return nil
        }
    }

    static func cellOrigin(cell: Int, columns: Int, rows: Int) -> SIMD2<Float> {
        let count = max(columns * rows, 1)
        let c = ((cell % count) + count) % count
        let col = c % columns
        let row = c / columns
        return SIMD2<Float>(Float(col) / Float(columns), Float(row) / Float(rows))
    }

    static func cellSize(columns: Int, rows: Int) -> SIMD2<Float> {
        SIMD2<Float>(1.0 / Float(max(columns, 1)), 1.0 / Float(max(rows, 1)))
    }

    static func worldCellOrigin(_ cell: Int) -> SIMD2<Float> {
        cellOrigin(cell: cell, columns: worldAtlasColumns, rows: worldAtlasRows)
    }

    static func characterCellOrigin(_ cell: Int) -> SIMD2<Float> {
        cellOrigin(cell: cell, columns: characterAtlasColumns, rows: characterAtlasRows)
    }

    static func ormComponents(ao: Float, roughness: Float, metallic: Float) -> SIMD3<Float> {
        func clamp01(_ v: Float) -> Float { v.isFinite ? min(max(v, 0.0), 1.0) : 0.0 }
        return SIMD3<Float>(clamp01(ao), clamp01(roughness), clamp01(metallic))
    }
}

// MARK: - Lighting, fog, ACES, bloom, SSAO and environment rules

struct M23Lighting: Equatable {
    let goldenHour: Float
    let keyWarmth: Float
    let fillStrength: Float
    let bounceStrength: Float
    let bloomIntensity: Float
    let bloomThreshold: Float
    let fogDensity: Float
    let fogColor: SIMD3<Float>
    let environmentIntensity: Float
    let ssaoStrength: Float
    let contactShadowStrength: Float
}

enum M23LightingRules {
    static let acesA: Float = 2.51
    static let acesB: Float = 0.03
    static let acesC: Float = 2.43
    static let acesD: Float = 0.59
    static let acesE: Float = 0.14
    static let blackPoint: Float = 0.004
    static let contrast: Float = 1.06
    static let saturation: Float = 1.08
    static let highlightRolloff: Float = 0.90
    static let lumaWeights = SIMD3<Float>(0.2126, 0.7152, 0.0722)
    static let goldenHourCenter: Float = 0.18
    static let goldenHourWidth: Float = 0.20
    static let environmentIntensity: Float = 1.0
    static let environmentRotation: Float = 0.0
    static let ssaoRadius: Float = 0.65
    static let ssaoBias: Float = 0.025
    static let ssaoIntensity: Float = 1.15
    static let ssaoIndirectStrength: Float = 0.85
    static let contactShadowStrength: Float = 0.55
    static let contactShadowRadius: Float = 0.90
    static let contactShadowHeight: Float = 0.12
    static let bloomThreshold: Float = 1.05
    static let bloomIntensityBase: Float = 0.55
    static let fogDensityMin: Float = 0.0035
    static let fogDensityMax: Float = 0.035

    private static func clamp01(_ value: Float) -> Float {
        value.isFinite ? min(max(value, 0.0), 1.0) : 0.0
    }

    static func goldenHourWeight(sunElevation: Float) -> Float {
        let e = sunElevation.isFinite ? sunElevation : 0.0
        let t = (e - goldenHourCenter) / goldenHourWidth
        return clamp01(expf(-t * t))
    }

    static func environmentSize(for quality: GraphicsQuality) -> Int {
        switch quality {
        case .low: return 32
        case .medium: return 64
        case .high, .ultra: return 128
        }
    }

    static func environmentMipCount(for quality: GraphicsQuality) -> Int {
        switch quality {
        case .low: return 4
        case .medium: return 5
        case .high, .ultra: return 6
        }
    }

    static func ssaoSamples(for quality: GraphicsQuality) -> Int {
        switch quality {
        case .low: return 12
        case .medium: return 16
        case .high, .ultra: return 24
        }
    }

    static func fogDensity(nightFactor: Float, goldenHour: Float, rain: Float) -> Float {
        let n = clamp01(nightFactor)
        let g = clamp01(goldenHour)
        let r = clamp01(rain)
        let raw = 0.0045 + 0.0060 * n + 0.0070 * g + 0.0120 * r
        return min(max(raw, fogDensityMin), fogDensityMax)
    }

    static func fogColor(nightFactor: Float, goldenHour: Float) -> SIMD3<Float> {
        let n = clamp01(nightFactor)
        let g = clamp01(goldenHour)
        let day = SIMD3<Float>(0.46, 0.56, 0.68)
        let golden = SIMD3<Float>(0.96, 0.52, 0.28)
        let night = SIMD3<Float>(0.10, 0.11, 0.22)
        let dayGolden = day + (golden - day) * g
        return dayGolden + (night - dayGolden) * n
    }

    static func lighting(
        timeOfDay: Float,
        nightFactor: Float,
        sunElevation: Float,
        rain: Float,
        quality: GraphicsQuality
    ) -> M23Lighting {
        let night = clamp01(nightFactor)
        let golden = goldenHourWeight(sunElevation: sunElevation)
        let wet = clamp01(rain)
        let day = 1.0 - night
        let qualityScale: Float
        switch quality {
        case .low: qualityScale = 0.88
        case .medium: qualityScale = 0.94
        case .high, .ultra: qualityScale = 1.0
        }
        let fill = (0.20 + 0.10 * golden + 0.06 * day) * qualityScale
        let bounce = (0.16 + 0.14 * golden + 0.05 * day) * qualityScale
        let bloom = (bloomIntensityBase + 0.25 * golden + 0.35 * night + 0.10 * wet) * qualityScale
        let fog = fogDensity(nightFactor: night, goldenHour: golden, rain: wet)
        let ssao = ssaoIntensity * (quality == .low ? 0.85 : 1.0)
        let contact = contactShadowStrength * (quality == .low ? 0.85 : 1.0)
        return M23Lighting(
            goldenHour: golden,
            keyWarmth: 0.18 + 0.34 * golden,
            fillStrength: fill,
            bounceStrength: bounce,
            bloomIntensity: bloom,
            bloomThreshold: bloomThreshold,
            fogDensity: fog,
            fogColor: fogColor(nightFactor: night, goldenHour: golden),
            environmentIntensity: environmentIntensity,
            ssaoStrength: ssao,
            contactShadowStrength: contact
        )
    }

    /// ACES Filmic tone curve (Narkowicz fit). Input is scene-linear HDR.
    static func acesFilmic(_ value: SIMD3<Float>) -> SIMD3<Float> {
        func curve(_ v: Float) -> Float {
            let x = max(v.isFinite ? v : 0.0, 0.0)
            let num = x * (acesA * x + acesB)
            let den = x * (acesC * x + acesD) + acesE
            return min(max(num / max(den, 1.0e-6), 0.0), 1.0)
        }
        return SIMD3<Float>(curve(value.x), curve(value.y), curve(value.z))
    }

    static func grade(_ value: SIMD3<Float>) -> SIMD3<Float> {
        let bp = blackPoint
        let lifted = SIMD3<Float>(
            max(value.x - bp, 0.0) / (1.0 - bp),
            max(value.y - bp, 0.0) / (1.0 - bp),
            max(value.z - bp, 0.0) / (1.0 - bp)
        )
        let con = contrast
        let contrasted = SIMD3<Float>(
            powf(min(max(lifted.x, 0.0), 1.0), con),
            powf(min(max(lifted.y, 0.0), 1.0), con),
            powf(min(max(lifted.z, 0.0), 1.0), con)
        )
        let luma = contrasted.x * lumaWeights.x + contrasted.y * lumaWeights.y + contrasted.z * lumaWeights.z
        let sat = saturation
        let saturated = SIMD3<Float>(
            max(luma + (contrasted.x - luma) * sat, 0.0),
            max(luma + (contrasted.y - luma) * sat, 0.0),
            max(luma + (contrasted.z - luma) * sat, 0.0)
        )
        func rollOff(_ v: Float) -> Float {
            let over = max(v - 0.85, 0.0)
            return min(v / (1.0 + highlightRolloff * over), 1.0)
        }
        return SIMD3<Float>(rollOff(saturated.x), rollOff(saturated.y), rollOff(saturated.z))
    }

    static func toneMap(_ value: SIMD3<Float>, exposure: Float) -> SIMD3<Float> {
        let e = exposure.isFinite ? max(exposure, 0.0) : 1.0
        let scaled = SIMD3<Float>(value.x * e, value.y * e, value.z * e)
        return grade(acesFilmic(scaled))
    }

    static func toneMapScalar(_ value: Float, exposure: Float) -> Float {
        toneMap(SIMD3<Float>(repeating: value), exposure: exposure).x
    }

    static func applyAO(direct: SIMD3<Float>, indirect: SIMD3<Float>, ao: Float, strength: Float) -> SIMD3<Float> {
        let a = clamp01(ao)
        let s = clamp01(strength)
        return direct + indirect * (1.0 - s + s * a)
    }

    static func splitSumBRDF(f0: SIMD3<Float>, roughness: Float, nDotV: Float) -> SIMD2<Float> {
        let r = clamp01(roughness)
        let v = clamp01(nDotV)
        let c0 = SIMD4<Float>(-1.0, -0.0275, -0.572, 0.022)
        let c1 = SIMD4<Float>(1.0, 0.0425, 1.04, -0.04)
        let r0 = c0 * r + c1
        let a004 = min(r0.x * r0.x, exp2f(-9.28 * v)) * r0.x + r0.y
        let a = -1.04 * a004 + r0.z
        let b = 1.04 * a004 + r0.w
        _ = f0
        return SIMD2<Float>(a, b)
    }
}

// MARK: - Offscreen snapshot catalog

struct M23SnapshotShot: Equatable {
    let index: Int
    let id: String
    let district: String
    let focus: String
    let timeOfDay: Float
    let nightFactor: Float
    let sunElevation: Float
    let rain: Float
    let camera: SIMD3<Float>
    let target: SIMD3<Float>
    let fovDegrees: Float
}

enum M23SnapshotCatalog {
    static let shotCount = 108
    static let width = 1280
    static let height = 720
    static let warmupFrames = 4
    static let captureFrames = 1

    struct DistrictAnchor {
        let name: String
        let camera: SIMD3<Float>
        let target: SIMD3<Float>
    }

    static let districts: [DistrictAnchor] = [
        DistrictAnchor(name: "Ocean Drive", camera: SIMD3<Float>(-30, 5.2, -430), target: SIMD3<Float>(-30, 2.0, -520)),
        DistrictAnchor(name: "Palm Avenue", camera: SIMD3<Float>(18, 4.0, -455), target: SIMD3<Float>(18, 2.2, -520)),
        DistrictAnchor(name: "Collins Corner", camera: SIMD3<Float>(-78, 6.0, -440), target: SIMD3<Float>(-60, 2.0, -500)),
        DistrictAnchor(name: "Luna Boutique", camera: SIMD3<Float>(-42, 3.0, -462), target: SIMD3<Float>(-42, 2.4, -490)),
        DistrictAnchor(name: "Tide Mart", camera: SIMD3<Float>(42, 3.2, -462), target: SIMD3<Float>(42, 2.2, -492)),
        DistrictAnchor(name: "Palms Hardware", camera: SIMD3<Float>(-96, 3.4, -470), target: SIMD3<Float>(-96, 2.2, -500)),
        DistrictAnchor(name: "Marisol Garage", camera: SIMD3<Float>(84, 3.6, -468), target: SIMD3<Float>(84, 2.2, -500)),
        DistrictAnchor(name: "Coral Hotel", camera: SIMD3<Float>(-12, 7.0, -420), target: SIMD3<Float>(-12, 5.0, -480)),
        DistrictAnchor(name: "Beach Promenade", camera: SIMD3<Float>(-30, 3.0, -462), target: SIMD3<Float>(-30, 1.4, -500)),
        DistrictAnchor(name: "Shoreline", camera: SIMD3<Float>(-30, 2.4, -500), target: SIMD3<Float>(-30, 0.8, -552)),
        DistrictAnchor(name: "Marina", camera: SIMD3<Float>(120, 4.0, -480), target: SIMD3<Float>(120, 1.8, -530)),
        DistrictAnchor(name: "Downtown", camera: SIMD3<Float>(0, 8.0, -380), target: SIMD3<Float>(0, 4.0, -460))
    ]

    static let focusNames: [String] = [
        "overview", "cars", "crowds", "storefronts", "signs",
        "props", "collisions", "shoreline", "wetReflections"
    ]

    static let timeNames: [String] = [
        "dawn", "morning", "midday", "afternoon", "goldenHour",
        "sunset", "dusk", "night", "nightRain"
    ]

    static let timesOfDay: [Float] = [0.05, 0.22, 0.42, 0.55, 0.68, 0.74, 0.82, 0.92, 0.96]
    static let nightFactors: [Float] = [0.15, 0.0, 0.0, 0.0, 0.10, 0.35, 0.65, 0.95, 1.0]
    static let sunElevations: [Float] = [-0.08, 0.28, 0.78, 0.55, 0.18, 0.04, -0.10, -0.45, -0.50]
    static let rainAmounts: [Float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.10, 0.25, 0.0, 0.85]

    static func shot(districtIndex: Int, timeIndex: Int) -> M23SnapshotShot {
        let d = ((districtIndex % districts.count) + districts.count) % districts.count
        let t = ((timeIndex % timesOfDay.count) + timesOfDay.count) % timesOfDay.count
        let anchor = districts[d]
        let focus = focusNames[(d + t) % focusNames.count]
        let index = d * timesOfDay.count + t
        let id = "m23_" + String(format: "%03d", index) + "_" + slug(anchor.name) + "_" + timeNames[t] + "_" + focus
        return M23SnapshotShot(
            index: index,
            id: id,
            district: anchor.name,
            focus: focus,
            timeOfDay: timesOfDay[t],
            nightFactor: nightFactors[t],
            sunElevation: sunElevations[t],
            rain: rainAmounts[t],
            camera: anchor.camera,
            target: anchor.target,
            fovDegrees: 55.0
        )
    }

    static func slug(_ text: String) -> String {
        var out = ""
        for ch in text.lowercased() {
            if ch.isLetter || ch.isNumber {
                out.append(ch)
            } else if !out.hasSuffix("_") {
                out.append("_")
            }
        }
        return out.trimmingCharacters(in: CharacterSet(charactersIn: "_"))
    }

    static let allShots: [M23SnapshotShot] = {
        var shots: [M23SnapshotShot] = []
        shots.reserveCapacity(shotCount)
        for d in 0..<districts.count {
            for t in 0..<timesOfDay.count {
                shots.append(shot(districtIndex: d, timeIndex: t))
            }
        }
        return shots
    }()

    static func validate() -> [String] {
        var problems: [String] = []
        let shots = allShots
        if shots.count != shotCount {
            problems.append("shot count \(shots.count) != \(shotCount)")
        }
        let ids = Set(shots.map { $0.id })
        if ids.count != shots.count {
            problems.append("shot ids are not unique")
        }
        let districtSet = Set(shots.map { $0.district })
        if districtSet.count != districts.count {
            problems.append("not every district is covered")
        }
        let focusSet = Set(shots.map { $0.focus })
        if focusSet.count != focusNames.count {
            problems.append("not every focus category is covered")
        }
        let hasGolden = shots.contains { $0.timeOfDay >= 0.65 && $0.timeOfDay <= 0.76 }
        let hasNight = shots.contains { $0.nightFactor >= 0.9 }
        let hasRain = shots.contains { $0.rain >= 0.8 }
        if !hasGolden { problems.append("golden hour is missing") }
        if !hasNight { problems.append("night is missing") }
        if !hasRain { problems.append("night rain is missing") }
        for shot in shots {
            if shot.id.isEmpty || shot.id.contains(" ") {
                problems.append("bad shot id \(shot.id)")
                break
            }
            if !shot.camera.x.isFinite || !shot.camera.y.isFinite || !shot.camera.z.isFinite
                || !shot.target.x.isFinite || !shot.target.y.isFinite || !shot.target.z.isFinite {
                problems.append("non-finite camera in \(shot.id)")
                break
            }
            if simd_length(shot.target - shot.camera) < 1.0 {
                problems.append("degenerate camera in \(shot.id)")
                break
            }
        }
        return problems
    }
}

// MARK: - Changelog rules

enum M23ChangelogRules {
    static let path = "CHANGELOG.md"
    static let requiredVersions: [String] = [
        "1.13.0", "1.12.0", "1.11.0", "1.10.0", "1.9.0", "1.8.0",
        "1.7.0", "1.6.0", "1.5.0", "1.4.0", "1.3.0", "1.2.0", "1.1.0", "1.0.0"
    ]
    static let requiredCurrentSections: [String] = [
        "## [1.13.0]", "### Added", "### Changed", "### Fixed", "### CI run"
    ]
    static let ruleText = "Every CI run and every fix must add a dated line under the current version's CI run section in CHANGELOG.md."

    static func missingRequirements(in markdown: String) -> [String] {
        var missing: [String] = []
        for version in requiredVersions where !markdown.contains("## [\(version)]") {
            missing.append("version \(version)")
        }
        for section in requiredCurrentSections where !markdown.contains(section) {
            missing.append("section \(section)")
        }
        if !markdown.contains("CI run") {
            missing.append("CI run log")
        }
        if !markdown.contains("1.13.0") || !markdown.contains("build 25") {
            missing.append("v1.13.0 build 25 entry")
        }
        return missing
    }

    static func validates(_ markdown: String) -> Bool {
        missingRequirements(in: markdown).isEmpty
    }
}
