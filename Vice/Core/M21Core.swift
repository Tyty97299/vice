import Foundation
import simd

// M21 Phase 3: lighting and colour, original Marisol PNG/PBR assets, and
// vehicle and street materials for v1.11.0. Pure rules so the headless
// self-test can check every value without Metal or UIKit.

enum M21Version {
    static let marketing = "1.11.0"
    static let build = 23
    static let label = "VICE 1.11.0 · M21"
    static let settingsLabel = "VICE 1.11.0 · BUILD 23"
    static let tag = "v1.11.0"
    static let ipaName = "Vice_v1.11.0.ipa"
}

enum M21ReleaseRules {
    static let expectedBundleID = "com.tyty97299.vice"
    static let expectedMarketing = M21Version.marketing
    static let expectedBuild = String(M21Version.build)
    static let expectedIPAName = M21Version.ipaName
    static let minimumIPABytes = 100_000
    /// Target IPA size. The build stays far below the 1 GB app limit.
    static let targetIPABytes = 80 * 1024 * 1024
    static let maximumIPABytes = 150 * 1024 * 1024
    static let maximumAppBytes = M16PerformanceGuard.maxAppBytes

    static func ipaSizeIsHealthy(_ bytes: Int) -> Bool {
        bytes > minimumIPABytes && bytes < maximumIPABytes
    }

    static func ipaMeetsTarget(_ bytes: Int) -> Bool {
        bytes > minimumIPABytes && bytes <= targetIPABytes
    }

    static func bundleIsCurrent(identifier: String, marketing: String, build: String) -> Bool {
        identifier == expectedBundleID
            && marketing == expectedMarketing
            && build == expectedBuild
    }

    static func ipaNameMatches(_ name: String, marketing: String) -> Bool {
        name == "Vice_v\(marketing).ipa"
    }
}

// MARK: - Lighting and colour rules

struct M21Lighting: Equatable {
    let goldenHour: Float
    let keyWarmth: Float
    let fillStrength: Float
    let bounceStrength: Float
    let shadowContrast: Float
    let bloomScale: Float
    let glowBoost: Float
    let blackPoint: Float
    let contrast: Float
    let saturation: Float
    let highlightRolloff: Float
}

enum M21LightingRules {
    static let blackPoint: Float = 0.012
    static let contrast: Float = 1.08
    static let saturation: Float = 1.10
    static let highlightRolloff: Float = 0.92
    static let lumaWeights = SIMD3<Float>(0.2126, 0.7152, 0.0722)
    static let fillFloor: Float = 0.20
    static let bounceFloor: Float = 0.16
    static let shadowContrastFloor: Float = 1.04
    static let shadowContrastCeiling: Float = 1.42
    static let maxGlowBoost: Float = 1.85

    private static func clamp01(_ value: Float) -> Float {
        value.isFinite ? min(max(value, 0.0), 1.0) : 0.0
    }

    /// Golden-hour weight: a smooth band around a low sun, strongest at 0.16
    /// elevation. Midday and deep night fall back to zero.
    static func goldenHourWeight(sunElevation: Float) -> Float {
        let e = sunElevation.isFinite ? sunElevation : 0.0
        let t = (e - 0.16) / 0.20
        return clamp01(expf(-t * t))
    }

    static func lighting(
        timeOfDay: Float,
        nightFactor: Float,
        sunElevation: Float,
        quality: GraphicsQuality
    ) -> M21Lighting {
        let night = clamp01(nightFactor)
        let golden = goldenHourWeight(sunElevation: sunElevation)
        let day = 1.0 - night
        let fillQuality: Float
        let shadowQuality: Float
        let bloomQuality: Float
        switch quality {
        case .low:
            fillQuality = 0.88
            shadowQuality = 0.94
            bloomQuality = 0.88
        case .medium:
            fillQuality = 0.94
            shadowQuality = 0.97
            bloomQuality = 0.94
        case .high, .ultra:
            fillQuality = 1.0
            shadowQuality = 1.0
            bloomQuality = 1.0
        }
        let fill = (fillFloor + 0.10 * golden + 0.06 * day) * fillQuality
        let bounce = (bounceFloor + 0.14 * golden + 0.05 * day) * fillQuality
        let shadow = min(max((1.0 + 0.18 * golden + 0.08 * day) * shadowQuality, shadowContrastFloor), shadowContrastCeiling)
        let bloom = (0.90 + 0.20 * golden + 0.18 * night) * bloomQuality
        let glow = min(1.0 + 0.35 * night + 0.15 * golden, maxGlowBoost)
        return M21Lighting(
            goldenHour: golden,
            keyWarmth: 0.18 + 0.32 * golden,
            fillStrength: fill,
            bounceStrength: bounce,
            shadowContrast: shadow,
            bloomScale: bloom,
            glowBoost: glow,
            blackPoint: blackPoint,
            contrast: contrast,
            saturation: saturation,
            highlightRolloff: highlightRolloff
        )
    }

    /// Cool sky fill on upward faces and warm ground bounce on downward faces.
    /// Shadowed sides stay readable and keep a colour difference.
    static func fillBounce(
        skyAmbient: SIMD3<Float>,
        groundAmbient: SIMD3<Float>,
        normalY: Float,
        goldenHour: Float,
        fillStrength: Float,
        bounceStrength: Float
    ) -> SIMD3<Float> {
        let h = clamp01(normalY * 0.5 + 0.5)
        let sky = skyAmbient * max(fillStrength, 0.0)
        let warm = SIMD3<Float>(1.22, 1.04, 0.84)
        let bounceScale = max(bounceStrength, 0.0)
        let ground = SIMD3<Float>(
            groundAmbient.x * bounceScale * warm.x,
            groundAmbient.y * bounceScale * warm.y,
            groundAmbient.z * bounceScale * warm.z
        )
        let golden = clamp01(goldenHour)
        let bounce = SIMD3<Float>(0.055, 0.032, 0.018) * golden * (1.0 - h)
        return sky * h + ground * (1.0 - h) + bounce
    }

    /// Filmic tone curve. Deep blacks stay near zero, midtones gain contrast,
    /// highlights roll off and colour keeps its saturation.
    static func toneMap(_ value: SIMD3<Float>, exposure: Float, lighting: M21Lighting) -> SIMD3<Float> {
        let e = exposure.isFinite ? max(exposure, 0.0) : 1.0
        let x = SIMD3<Float>(
            max(value.x.isFinite ? value.x : 0.0, 0.0) * e,
            max(value.y.isFinite ? value.y : 0.0, 0.0) * e,
            max(value.z.isFinite ? value.z : 0.0, 0.0) * e
        )
        let a: Float = 2.51
        let b: Float = 0.03
        let c: Float = 2.43
        let d: Float = 0.59
        let f: Float = 0.14
        let numerator = SIMD3<Float>(
            x.x * (a * x.x + b),
            x.y * (a * x.y + b),
            x.z * (a * x.z + b)
        )
        let denominator = SIMD3<Float>(
            x.x * (c * x.x + d) + f,
            x.y * (c * x.y + d) + f,
            x.z * (c * x.z + d) + f
        )
        let base = SIMD3<Float>(
            numerator.x / denominator.x,
            numerator.y / denominator.y,
            numerator.z / denominator.z
        )
        let bp = min(max(lighting.blackPoint, 0.0), 0.2)
        let lifted = SIMD3<Float>(
            max(base.x - bp, 0.0) / (1.0 - bp),
            max(base.y - bp, 0.0) / (1.0 - bp),
            max(base.z - bp, 0.0) / (1.0 - bp)
        )
        let con = max(lighting.contrast, 0.5)
        let contrasted = SIMD3<Float>(
            powf(min(lifted.x, 1.0), con),
            powf(min(lifted.y, 1.0), con),
            powf(min(lifted.z, 1.0), con)
        )
        let luma = contrasted.x * lumaWeights.x + contrasted.y * lumaWeights.y + contrasted.z * lumaWeights.z
        let sat = max(lighting.saturation, 0.0)
        let saturated = SIMD3<Float>(
            max(luma + (contrasted.x - luma) * sat, 0.0),
            max(luma + (contrasted.y - luma) * sat, 0.0),
            max(luma + (contrasted.z - luma) * sat, 0.0)
        )
        let roll = max(lighting.highlightRolloff, 0.0)
        func rollOff(_ v: Float) -> Float {
            let over = max(v - 0.75, 0.0)
            return min(v / (1.0 + roll * over), 1.0)
        }
        return SIMD3<Float>(rollOff(saturated.x), rollOff(saturated.y), rollOff(saturated.z))
    }

    static func toneMapScalar(_ value: Float, exposure: Float, lighting: M21Lighting) -> Float {
        let out = toneMap(SIMD3<Float>(repeating: value), exposure: exposure, lighting: lighting)
        return out.x
    }

    static func neonGlow(nightFactor: Float, rain: Float, quality: GraphicsQuality) -> Float {
        let n = clamp01(nightFactor)
        let r = clamp01(rain)
        let q: Float = quality == .low ? 0.88 : 1.0
        return min((0.55 + 0.85 * n + 0.22 * r) * q, maxGlowBoost)
    }

    static func shopWindowGlow(nightFactor: Float) -> Float {
        let n = clamp01(nightFactor)
        return 0.18 + 0.82 * n
    }

    static func headlightGlow(nightFactor: Float, lightsBroken: Bool) -> Float {
        if lightsBroken { return 0.0 }
        let n = clamp01(nightFactor)
        return 0.22 + 0.78 * n
    }

    static func brakeGlow(braking: Bool, speed: Float, nightFactor: Float) -> Float {
        let on = braking || (speed.isFinite && speed < -0.25)
        guard on else { return 0.0 }
        let n = clamp01(nightFactor)
        return 1.0 + 0.55 * n
    }
}

// MARK: - Asset catalog, texture rules and budgets

enum M21AssetKind: String, CaseIterable {
    case worldAtlas
    case atlasNormalRough
    case atlasEmissive
    case roadAlbedo
    case roadNormalRough
    case sidewalkAlbedo
    case sidewalkNormalRough
    case carPaintNormalRough
    case icon
    case wallpaper
    case minimap
    case poster
    case billboard
    case storefront
    case plate
}

enum M21TextureRules {
    static let astcBlockSize = 4
    static let astcBytesPerBlock = 16

    static func isSRGB(_ kind: M21AssetKind) -> Bool {
        switch kind {
        case .atlasNormalRough, .roadNormalRough, .sidewalkNormalRough, .carPaintNormalRough:
            return false
        default:
            return true
        }
    }

    static func usesMipmaps(_ kind: M21AssetKind) -> Bool {
        switch kind {
        case .wallpaper:
            return false
        default:
            return true
        }
    }

    static func usesASTC(_ kind: M21AssetKind) -> Bool {
        switch kind {
        case .worldAtlas, .atlasNormalRough, .atlasEmissive,
             .roadAlbedo, .roadNormalRough, .sidewalkAlbedo, .sidewalkNormalRough,
             .carPaintNormalRough:
            return true
        default:
            return false
        }
    }

    static func pixelFormatName(_ kind: M21AssetKind) -> String {
        if usesASTC(kind) {
            return isSRGB(kind) ? "astc4x4-srgb" : "astc4x4-linear"
        }
        return isSRGB(kind) ? "rgba8-srgb" : "rgba8-linear"
    }

    static func mipCount(width: Int, height: Int) -> Int {
        let w = max(width, 1)
        let h = max(height, 1)
        let largest = max(w, h)
        return Int(floorf(log2f(Float(largest)))) + 1
    }

    /// Full mip chain size. ASTC 4x4 uses one byte per pixel at level 0;
    /// RGBA8 uses four bytes per pixel.
    static func textureBytes(width: Int, height: Int, astc: Bool, mipmaps: Bool = true) -> Int {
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

enum M21AssetCatalog {
    static let atlasHighName = "M21WorldAtlasHigh"
    static let atlasMediumName = "M21WorldAtlasMedium"
    static let atlasLowName = "M21WorldAtlasLow"
    static let atlasNormalRoughName = "M21AtlasNormalRough"
    static let atlasNormalRoughLowName = "M21AtlasNormalRoughLow"
    static let atlasEmissiveName = "M21AtlasEmissive"
    static let atlasEmissiveLowName = "M21AtlasEmissiveLow"
    static let roadAlbedoName = "M21RoadAlbedo"
    static let roadAlbedoLowName = "M21RoadAlbedoLow"
    static let roadNormalRoughName = "M21RoadNormalRough"
    static let roadNormalRoughLowName = "M21RoadNormalRoughLow"
    static let sidewalkAlbedoName = "M21SidewalkAlbedo"
    static let sidewalkAlbedoLowName = "M21SidewalkAlbedoLow"
    static let sidewalkNormalRoughName = "M21SidewalkNormalRough"
    static let sidewalkNormalRoughLowName = "M21SidewalkNormalRoughLow"
    static let carPaintNormalRoughName = "M21CarPaintNormalRough"
    static let wallpaperName = "M21WallpaperSunset"
    static let minimapName = "M21MinimapCity"

    static let iconNames: [String] = [
        "M21IconCash", "M21IconBank", "M21IconHealth", "M21IconArmor",
        "M21IconWeaponFists", "M21IconWeaponPistol", "M21IconWeaponShotgun",
        "M21IconPhoneMap", "M21IconPhoneMissions", "M21IconPhoneMoney",
        "M21IconPhoneWeapons", "M21IconPhoneOutfits", "M21IconPhoneGraphics",
        "M21IconPhoneAudio", "M21IconPhoneSettings"
    ]
    static let posterNames: [String] = [
        "M21PosterBoxing", "M21PosterCarShow", "M21PosterBeachCleanup"
    ]
    static let billboardNames: [String] = [
        "M21BillboardVisitMarisol", "M21BillboardViceFM", "M21BillboardColdDrinks"
    ]
    static let storefrontNames: [String] = [
        "M21StorefrontLuna", "M21StorefrontTideMart",
        "M21StorefrontPalmsHardware", "M21StorefrontMarisolGarage"
    ]
    static let plateNames: [String] = ["M21Plate01", "M21Plate02"]

    static func atlasAssetName(for quality: GraphicsQuality) -> String {
        switch quality {
        case .low: return atlasLowName
        case .medium: return atlasMediumName
        case .high, .ultra: return atlasHighName
        }
    }

    static func atlasDimension(for quality: GraphicsQuality) -> Int {
        switch quality {
        case .low: return 512
        case .medium: return 1024
        case .high, .ultra: return 2048
        }
    }

    static func normalRoughAssetName(for quality: GraphicsQuality) -> String {
        quality == .low || quality == .medium ? atlasNormalRoughLowName : atlasNormalRoughName
    }

    static func emissiveAssetName(for quality: GraphicsQuality) -> String {
        quality == .low || quality == .medium ? atlasEmissiveLowName : atlasEmissiveName
    }

    static func roadAlbedoAssetName(for quality: GraphicsQuality) -> String {
        quality == .low || quality == .medium ? roadAlbedoLowName : roadAlbedoName
    }

    static func roadNormalRoughAssetName(for quality: GraphicsQuality) -> String {
        quality == .low || quality == .medium ? roadNormalRoughLowName : roadNormalRoughName
    }

    static func sidewalkAlbedoAssetName(for quality: GraphicsQuality) -> String {
        quality == .low || quality == .medium ? sidewalkAlbedoLowName : sidewalkAlbedoName
    }

    static func sidewalkNormalRoughAssetName(for quality: GraphicsQuality) -> String {
        quality == .low || quality == .medium ? sidewalkNormalRoughLowName : sidewalkNormalRoughName
    }

    static func worldTextureNames(for quality: GraphicsQuality) -> [String] {
        [
            atlasAssetName(for: quality),
            normalRoughAssetName(for: quality),
            emissiveAssetName(for: quality),
            roadAlbedoAssetName(for: quality),
            roadNormalRoughAssetName(for: quality),
            sidewalkAlbedoAssetName(for: quality),
            sidewalkNormalRoughAssetName(for: quality),
            carPaintNormalRoughName
        ]
    }

    static func uiTextureNames() -> [String] {
        iconNames + [wallpaperName, minimapName] + posterNames + billboardNames + storefrontNames + plateNames
    }

    static func allRuntimeNames() -> [String] {
        worldTextureNames(for: .high) + uiTextureNames()
    }

    static func worldTextureBytes(for quality: GraphicsQuality) -> Int {
        let atlasDim = atlasDimension(for: quality)
        let pbrDim = (quality == .low || quality == .medium) ? 512 : 1024
        var bytes = 0
        bytes += M21TextureRules.textureBytes(width: atlasDim, height: atlasDim, astc: true)
        bytes += M21TextureRules.textureBytes(width: pbrDim, height: pbrDim, astc: true) * 2
        bytes += M21TextureRules.textureBytes(width: pbrDim, height: pbrDim, astc: true) * 4
        bytes += M21TextureRules.textureBytes(width: 512, height: 512, astc: true)
        bytes += iconNames.count * M21TextureRules.textureBytes(width: 256, height: 256, astc: false)
        return bytes
    }

    static func uiTextureBytes() -> Int {
        var bytes = 0
        bytes += M21TextureRules.textureBytes(width: 1179, height: 2556, astc: false, mipmaps: false)
        bytes += M21TextureRules.textureBytes(width: 1024, height: 1024, astc: false)
        bytes += posterNames.count * M21TextureRules.textureBytes(width: 512, height: 683, astc: false)
        bytes += billboardNames.count * M21TextureRules.textureBytes(width: 1024, height: 512, astc: false)
        bytes += storefrontNames.count * M21TextureRules.textureBytes(width: 1024, height: 512, astc: false)
        bytes += plateNames.count * M21TextureRules.textureBytes(width: 512, height: 256, astc: false)
        return bytes
    }

    static func textureBudgetBytes(for quality: GraphicsQuality) -> Int {
        switch quality {
        case .low: return 24 * 1024 * 1024
        case .medium: return 40 * 1024 * 1024
        case .high: return 64 * 1024 * 1024
        case .ultra: return 80 * 1024 * 1024
        }
    }

    static func fitsBudget(_ quality: GraphicsQuality) -> Bool {
        let bytes = worldTextureBytes(for: quality)
        return bytes > 0 && bytes <= textureBudgetBytes(for: quality)
            && bytes < M16PerformanceGuard.maxAppBytes
    }

    static let originalNames: [String] = [
        "Marisol", "Luna Boutique", "Tide Mart", "Palms Hardware", "Marisol Garage",
        "Coral Hotel", "Vice Beach", "Vice FM 98.5", "Cafe Coral", "Ocean Dr", "Palm Ave"
    ]

    static let forbiddenBrands: [String] = [
        "Nike", "Adidas", "Coca-Cola", "Pepsi", "McDonald's", "Starbucks",
        "Ferrari", "Lamborghini", "Porsche", "BMW", "Mercedes", "Apple",
        "Samsung", "Sony", "Netflix", "Disney", "Miami Vice"
    ]

    static func containsForbiddenBrand(_ text: String) -> Bool {
        let lower = text.lowercased()
        return forbiddenBrands.contains { lower.contains($0.lowercased()) }
    }

    static func isOriginalMarisolName(_ name: String) -> Bool {
        originalNames.contains(name) || name.hasPrefix("M21") || name.hasPrefix("VICE")
    }
}

// MARK: - Vehicle and street material rules

enum M21VehicleRules {
    static let clearcoatRoughness: Float = 0.045
    static let clearcoatStrengthMax: Float = 1.0
    static let flakeScale: Float = 28.0
    static let flakeStrength: Float = 0.22
    static let maxSteerAngle: Float = 0.75
    static let wheelRadiusFallback: Float = 0.34
    static let headlightBeamLengthDay: Float = 5.0
    static let headlightBeamLengthNight: Float = 13.0
    static let headlightGlowRadiusDay: Float = 0.25
    static let headlightGlowRadiusNight: Float = 0.85
    static let brakeGlowBoost: Float = 1.55

    private static func clamp01(_ value: Float) -> Float {
        value.isFinite ? min(max(value, 0.0), 1.0) : 0.0
    }

    /// Clearcoat grows with metallic paint and tight roughness. Matte and
    /// non-metallic panels keep a small coat so they never look plastic.
    static func clearcoatStrength(metallic: Float, roughness: Float) -> Float {
        let m = clamp01(metallic)
        let r = clamp01(roughness)
        let raw = (m - 0.18) * 2.8 * (1.0 - r * 1.8) + 0.18
        return min(max(raw, 0.0), clearcoatStrengthMax)
    }

    static func flakeNormalStrength(metallic: Float) -> Float {
        clamp01(metallic) * flakeStrength
    }

    static func wheelSpinDelta(speed: Float, radius: Float, deltaTime: Float) -> Float {
        let v = speed.isFinite ? speed : 0.0
        let r = radius.isFinite ? max(radius, 0.1) : wheelRadiusFallback
        let dt = deltaTime.isFinite ? max(deltaTime, 0.0) : 0.0
        return v / r * dt
    }

    static func wheelSteerAngle(steering: Float, isFront: Bool) -> Float {
        guard isFront else { return 0.0 }
        let s = steering.isFinite ? steering : 0.0
        return min(max(s, -maxSteerAngle), maxSteerAngle)
    }

    static func brakeLightIntensity(braking: Bool, speed: Float, nightFactor: Float) -> Float {
        let on = braking || (speed.isFinite && speed < -0.25)
        guard on else { return 0.0 }
        return 1.0 + (brakeGlowBoost - 1.0) * clamp01(nightFactor)
    }

    static func headlightIntensity(nightFactor: Float, lightsBroken: Bool) -> Float {
        if lightsBroken { return 0.0 }
        return 0.22 + 0.78 * clamp01(nightFactor)
    }

    static func headlightBeamLength(nightFactor: Float) -> Float {
        let n = clamp01(nightFactor)
        return headlightBeamLengthDay + (headlightBeamLengthNight - headlightBeamLengthDay) * n
    }

    static func headlightGlowRadius(nightFactor: Float) -> Float {
        let n = clamp01(nightFactor)
        return headlightGlowRadiusDay + (headlightGlowRadiusNight - headlightGlowRadiusDay) * n
    }

    static func wheelMatrixIsFinite(_ matrix: simd_float4x4) -> Bool {
        let columns = [matrix.columns.0, matrix.columns.1, matrix.columns.2, matrix.columns.3]
        for column in columns {
            if !column.x.isFinite || !column.y.isFinite || !column.z.isFinite || !column.w.isFinite {
                return false
            }
        }
        return true
    }
}

enum M21StreetRules {
    static let roadTextureScale: Float = 0.12
    static let sidewalkTextureScale: Float = 0.50
    static let curbHeight: Float = 0.14
    static let crosswalkWear: Float = 0.72
    static let laneMarkingWear: Float = 0.78
    static let roadWearMax: Float = 0.85
    static let sidewalkWearMax: Float = 0.65
    static let wetReflectionMaskPreserved = true
    static let roadFlag: Float = 1.0
    static let sidewalkFlag: Float = 10.0
    static let promenadeFlag: Float = 12.0
    static let decalFlag: Float = 18.0
    static let atlasFlag: Float = 20.0
    static let carPaintFlag: Float = 0.0

    static func roadWear(wetness: Float, nightFactor: Float) -> Float {
        let w = wetness.isFinite ? min(max(wetness, 0.0), 1.0) : 0.0
        let n = nightFactor.isFinite ? min(max(nightFactor, 0.0), 1.0) : 0.0
        return min(max(0.55 + 0.20 * w + 0.10 * n, 0.0), roadWearMax)
    }

    static func sidewalkWear(distance: Float) -> Float {
        let d = distance.isFinite ? max(distance, 0.0) : 0.0
        return min(0.25 + 0.40 * (1.0 - expf(-d * 0.08)), sidewalkWearMax)
    }

    static func paintWear(distance: Float, wetness: Float) -> Float {
        let d = distance.isFinite ? max(distance, 0.0) : 0.0
        let w = wetness.isFinite ? min(max(wetness, 0.0), 1.0) : 0.0
        let base = laneMarkingWear + (crosswalkWear - laneMarkingWear) * min(d / 40.0, 1.0)
        return min(max(base - 0.12 * w, 0.35), 0.95)
    }

    static func usesRoadPBR(_ flag: Float) -> Bool {
        abs(flag - roadFlag) < 0.5 || abs(flag - decalFlag) < 0.5
    }

    static func usesSidewalkPBR(_ flag: Float) -> Bool {
        abs(flag - sidewalkFlag) < 0.5 || abs(flag - promenadeFlag) < 0.5
    }

    static func usesAtlasPBR(_ flag: Float) -> Bool {
        abs(flag - atlasFlag) < 0.5
    }

    static func usesCarPaintPBR(_ flag: Float) -> Bool {
        abs(flag - carPaintFlag) < 0.5
    }

    static func keepsRayTracingOnHigh(quality: GraphicsQuality, backend: ReflectionBackend) -> Bool {
        M19ReflectionRules.usesRayTracing(quality: quality, backend: backend)
    }

    static func keepsReflectionMaskBits() -> UInt32 {
        M19ReflectionRules.allMaskBits
    }
}
