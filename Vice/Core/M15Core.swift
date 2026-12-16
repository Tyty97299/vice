import Foundation
import simd

// M15: HUD rework, PNG texture atlas, look polish and slower wanted rules.
// Pure value types so the headless self-test can check every threshold,
// cooldown, decay rate, atlas budget and HUD layout.

enum M15Version {
    static let marketing = "1.5.0"
    static let build = 17
    static let label = "VICE 1.5.0 · M15"
    static let settingsLabel = "VICE 1.5.0 · BUILD 17"
    static let tag = "v1.5.0"
    static let ipaName = "Vice_v1.5.0.ipa"
}

// MARK: - HUD policy

enum M15HUDPolicy {
    static let opacityRange: ClosedRange<Float> = 0.35...1.0
    static let defaultOpacity: Float = 1.0
    static let barIdleAlpha: Float = 0.55
    static let barActiveAlpha: Float = 1.0
    static let barBrightenSeconds: Float = 1.15
    static let barFadeSeconds: Float = 0.35
    static let missionFadeSeconds: Float = 0.30
    static let missionMinShowSeconds: Float = 1.4
    static let wantedPulseSeconds: Float = 0.34
    static let minimalSecondaryAlpha: Float = 0.62

    static func clampedOpacity(_ value: Float) -> Float {
        guard value.isFinite else { return defaultOpacity }
        return min(max(value, opacityRange.lowerBound), opacityRange.upperBound)
    }

    /// Root HUD alpha. Minimal HUD keeps the core read-outs (money, wanted,
    /// minimap, health/armour, weapon) at full slider opacity and dims the
    /// secondary layers (interior name, status message, secondary labels).
    static func rootAlpha(opacity: Float, minimal: Bool, isOverlay: Bool) -> Float {
        if isOverlay { return 1.0 }
        let value = clampedOpacity(opacity)
        return minimal ? min(1.0, value + 0.10) : value
    }

    static func secondaryAlpha(opacity: Float, minimal: Bool) -> Float {
        let value = clampedOpacity(opacity)
        return minimal ? value * minimalSecondaryAlpha : value
    }

    static func barAlpha(secondsSinceChange: Float) -> Float {
        let t = secondsSinceChange.isFinite ? max(secondsSinceChange, 0.0) : 999.0
        if t <= barBrightenSeconds { return barActiveAlpha }
        let fade = min(max((t - barBrightenSeconds) / barFadeSeconds, 0.0), 1.0)
        return barActiveAlpha + (barIdleAlpha - barActiveAlpha) * fade
    }

    static func barPulseScale(secondsSinceChange: Float) -> Float {
        let t = secondsSinceChange.isFinite ? max(secondsSinceChange, 0.0) : 999.0
        guard t < 0.30 else { return 1.0 }
        let u = t / 0.30
        return 1.0 + 0.08 * sinf(u * Float.pi)
    }

    static func missionLineAlpha(visible: Bool, elapsed: Float) -> Float {
        let t = elapsed.isFinite ? max(elapsed, 0.0) : 0.0
        guard visible else {
            return max(0.0, 1.0 - t / missionFadeSeconds)
        }
        return min(1.0, t / missionFadeSeconds)
    }

    static func missionLineText(
        title: String, objective: String, timer: String, maxCharacters: Int = 64
    ) -> String {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let cleanObjective = objective.trimmingCharacters(in: .whitespacesAndNewlines)
        let suffix = timer.isEmpty ? "" : "  " + timer
        let limit = max(maxCharacters, 24)
        let maxBody = max(12, limit - suffix.count)
        var body = cleanTitle
        if !cleanObjective.isEmpty {
            body += body.isEmpty ? cleanObjective : " · " + cleanObjective
        }
        if body.count > maxBody {
            body = String(body.prefix(max(0, maxBody - 3))) + "..."
        }
        return body + suffix
    }

    static func wantedPulseScale(secondsSinceChange: Float) -> Float {
        let t = secondsSinceChange.isFinite ? max(secondsSinceChange, 0.0) : 999.0
        guard t < wantedPulseSeconds else { return 1.0 }
        let u = t / wantedPulseSeconds
        return 1.0 + 0.34 * sinf(u * Float.pi)
    }

    static func weaponChipText(weaponName: String, magazine: Int, reserve: Int, fists: Bool, combo: Int, maxCombo: Int) -> String {
        if fists {
            return "FISTS  \(combo)/\(maxCombo)"
        }
        return "\(weaponName.uppercased())  \(magazine)/\(reserve)"
    }
}

// MARK: - HUD layout

struct M15Rect: Equatable {
    let x: Float
    let y: Float
    let width: Float
    let height: Float

    var maxX: Float { x + width }
    var maxY: Float { y + height }

    func intersects(_ other: M15Rect) -> Bool {
        maxX > other.x && other.maxX > x && maxY > other.y && other.maxY > y
    }
}

struct M15HUDMetrics: Equatable {
    let compact: Bool
    let minimise: Bool
    let minimapSize: Float
    let minimapTrailingInset: Float
    let minimapTopInset: Float
    let cashWidth: Float
    let cashHeight: Float
    let cashTrailingInset: Float
    let cashTopInset: Float
    let wantedWidth: Float
    let wantedHeight: Float
    let wantedTopInset: Float
    let statusTopInset: Float
    let missionTopInset: Float
    let weaponWidth: Float
    let weaponHeight: Float
    let weaponTrailingInset: Float
    let topPadding: Float
    let sidePadding: Float
    let bottomPadding: Float
}

enum M15HUDLayout {
    static let smallPhoneWidth: Float = 667
    static let smallPhoneHeight: Float = 375
    static let notchPhoneWidth: Float = 852
    static let notchPhoneHeight: Float = 393
    /// Width reserved on the fire side for the M13/M10 touch clusters.
    static let combatClusterWidth: Float = 174
    /// Distance from the bottom safe edge to the highest combat button
    /// (reload / shoulder stack above the punch and heavy buttons).
    static let combatClusterReach: Float = 332.28

    /// Safe-area aware layout. On short phones the HUD blocks move to the
    /// opposite safe edge from the touch controls: minimap and money go left
    /// for right-handed players, and stay right for left-handed players.
    static func metrics(
        screenWidth: Float,
        screenHeight: Float,
        safeLeft: Float,
        safeRight: Float,
        safeTop: Float,
        safeBottom: Float,
        leftHanded: Bool,
        minimal: Bool
    ) -> M15HUDMetrics {
        let w = max(screenWidth.isFinite ? screenWidth : 667, 320)
        let h = max(screenHeight.isFinite ? screenHeight : 375, 240)
        let sl = max(safeLeft.isFinite ? safeLeft : 0, 0)
        let sr = max(safeRight.isFinite ? safeRight : 0, 0)
        let st = max(safeTop.isFinite ? safeTop : 0, 0)
        let sb = max(safeBottom.isFinite ? safeBottom : 0, 0)
        let compact = h - st - sb < 400 || w - sl - sr < 720
        let lh = leftHanded
        let minimapSize: Float = compact ? 104 : 132
        let leftX = sl + 16
        // Right-handed keeps the minimap on the left safe edge, away from the
        // fire buttons; left-handed mirrors it to the right safe edge.
        let minimapTrailing: Float = lh ? 16 : max(0, w - sr - minimapSize - leftX)
        let minimapTop: Float = st + (compact ? 58 : 66)
        let cashWidth: Float = compact ? 150 : 170
        let cashHeight: Float = 42
        let cashTrailing: Float
        if compact && !lh {
            cashTrailing = max(0, w - sr - cashWidth - leftX)
        } else if lh {
            cashTrailing = 16
        } else {
            cashTrailing = 12
        }
        let cashTop: Float = st + 8
        let wantedWidth: Float = compact ? 178 : 204
        let wantedHeight: Float = compact ? 42 : 46
        let wantedTop: Float = st + 6
        let missionTop: Float = st + (compact ? 88 : 100)
        let statusTop: Float = st + (compact ? 126 : 138)
        let weaponWidth: Float = compact ? 124 : 144
        let weaponHeight: Float = 34
        let weaponTrailing: Float = lh ? 16 : (combatClusterWidth + 8)
        return M15HUDMetrics(
            compact: compact,
            minimise: minimal,
            minimapSize: minimapSize,
            minimapTrailingInset: minimapTrailing,
            minimapTopInset: minimapTop,
            cashWidth: cashWidth,
            cashHeight: cashHeight,
            cashTrailingInset: cashTrailing,
            cashTopInset: cashTop,
            wantedWidth: wantedWidth,
            wantedHeight: wantedHeight,
            wantedTopInset: wantedTop,
            statusTopInset: statusTop,
            missionTopInset: missionTop,
            weaponWidth: weaponWidth,
            weaponHeight: weaponHeight,
            weaponTrailingInset: weaponTrailing,
            topPadding: st + 8,
            sidePadding: max(max(sl, sr), 16),
            bottomPadding: sb + 8
        )
    }

    /// Conservative rectangle of the fire / combat controls on the unsafe side.
    static func combatClusterRect(
        screenWidth: Float, screenHeight: Float,
        safeLeft: Float, safeRight: Float, safeBottom: Float,
        leftHanded: Bool
    ) -> M15Rect {
        let w = max(screenWidth, 320)
        let h = max(screenHeight, 240)
        let sl = max(safeLeft, 0)
        let sr = max(safeRight, 0)
        let sb = max(safeBottom, 0)
        let x = leftHanded ? sl : w - sr - combatClusterWidth
        let y = h - sb - combatClusterReach
        return M15Rect(x: x, y: min(y, h - 44), width: combatClusterWidth, height: min(combatClusterReach, h - 44))
    }

    static func wantedRect(_ m: M15HUDMetrics, screenWidth: Float) -> M15Rect {
        M15Rect(x: (screenWidth - m.wantedWidth) * 0.5, y: m.wantedTopInset, width: m.wantedWidth, height: m.wantedHeight)
    }

    static func minimapRect(_ m: M15HUDMetrics, screenWidth: Float, safeRight: Float) -> M15Rect {
        M15Rect(
            x: screenWidth - safeRight - m.minimapTrailingInset - m.minimapSize,
            y: m.minimapTopInset, width: m.minimapSize, height: m.minimapSize
        )
    }

    static func cashRect(_ m: M15HUDMetrics, screenWidth: Float, safeRight: Float) -> M15Rect {
        M15Rect(
            x: screenWidth - safeRight - m.cashTrailingInset - m.cashWidth,
            y: m.cashTopInset, width: m.cashWidth, height: m.cashHeight
        )
    }

    /// True when the minimap does not touch the fire / combat buttons.
    static func minimapAvoidsCombatCluster(
        _ m: M15HUDMetrics, screenWidth: Float, screenHeight: Float,
        safeLeft: Float = 0, safeRight: Float, safeBottom: Float, leftHanded: Bool
    ) -> Bool {
        let rect = minimapRect(m, screenWidth: screenWidth, safeRight: safeRight)
        let cluster = combatClusterRect(
            screenWidth: screenWidth, screenHeight: screenHeight,
            safeLeft: safeLeft, safeRight: safeRight, safeBottom: safeBottom,
            leftHanded: leftHanded
        )
        return !rect.intersects(cluster)
    }

    /// True when the money block does not touch the fire / combat buttons.
    static func cashAvoidsCombatCluster(
        _ m: M15HUDMetrics, screenWidth: Float, screenHeight: Float,
        safeLeft: Float = 0, safeRight: Float, safeBottom: Float, leftHanded: Bool
    ) -> Bool {
        let rect = cashRect(m, screenWidth: screenWidth, safeRight: safeRight)
        let cluster = combatClusterRect(
            screenWidth: screenWidth, screenHeight: screenHeight,
            safeLeft: safeLeft, safeRight: safeRight, safeBottom: safeBottom,
            leftHanded: leftHanded
        )
        return !rect.intersects(cluster)
    }

    /// Full HUD overlap check for the persistent corner blocks.
    static func cornerBlocksClear(
        _ m: M15HUDMetrics, screenWidth: Float, screenHeight: Float,
        safeLeft: Float, safeRight: Float, safeBottom: Float, leftHanded: Bool
    ) -> Bool {
        let wanted = wantedRect(m, screenWidth: screenWidth)
        let cash = cashRect(m, screenWidth: screenWidth, safeRight: safeRight)
        let map = minimapRect(m, screenWidth: screenWidth, safeRight: safeRight)
        let cluster = combatClusterRect(
            screenWidth: screenWidth, screenHeight: screenHeight,
            safeLeft: safeLeft, safeRight: safeRight, safeBottom: safeBottom,
            leftHanded: leftHanded
        )
        return !wanted.intersects(cash) && !wanted.intersects(map)
            && !cash.intersects(map) && !cash.intersects(cluster) && !map.intersects(cluster)
    }
}

// MARK: - Slower wanted rules

enum M15WantedCrime: String, CaseIterable {
    case hitCar
    case hitPedestrian
    case damageProperty
    case stealCar
    case civilianPunch
    case copPunch
    case civilianKill
    case copKill
    case robbery
    case bountyCall
}

enum M15WantedRules {
    static let maxStars = 6
    /// Heat needed for 1...6 stars. Much higher than the old one-crime-one-star
    /// pace so minor crimes do not shoot the meter up.
    static let thresholds: [Float] = [0, 140, 340, 600, 940, 1360, 1900]
    static let starGainCooldown: Float = 6.0
    static let minorCrimeCooldown: Float = 1.2
    static let stealCarCooldown: Float = 1.6
    /// Decay starts after 1.8 s out of sight (old path waited 4 s).
    static let decayDelay: Float = 1.8
    /// Base heat lost per second once decay starts (old path effectively took
    /// one star every 4 s; a 140-heat first star now takes about 2.8 s).
    static let decayHeatPerSecond: Float = 50.0
    static let killDecayScale: Float = 0.70
    static let unseenDecayBoost: Float = 1.0

    static func heat(for crime: M15WantedCrime) -> Float {
        switch crime {
        case .hitCar: return 24.0
        case .hitPedestrian: return 20.0
        case .damageProperty: return 14.0
        case .stealCar: return 150.0
        case .civilianPunch: return 20.0
        case .copPunch: return 85.0
        case .civilianKill: return 360.0
        case .copKill: return 500.0
        case .robbery: return 310.0
        case .bountyCall: return 95.0
        }
    }

    static func crime(for legacy: WantedCrime) -> M15WantedCrime {
        switch legacy {
        case .hitPedestrian: return .hitPedestrian
        case .hitCar: return .hitCar
        case .stealCar: return .stealCar
        case .damageProperty: return .damageProperty
        }
    }

    static func threshold(forStars stars: Int) -> Float {
        let s = min(max(stars, 0), maxStars)
        return thresholds[s]
    }

    static func nextThreshold(afterStars stars: Int) -> Float {
        let s = min(max(stars, 0), maxStars)
        return s >= maxStars ? thresholds[maxStars] : thresholds[s + 1]
    }

    static func stars(forHeat heat: Float) -> Int {
        let h = heat.isFinite ? max(heat, 0.0) : 0.0
        var result = 0
        for star in 1...maxStars where h >= thresholds[star] {
            result = star
        }
        return result
    }

    /// Promotes at most one star when the cooldown is ready. Extra heat stays
    /// banked, so a huge spike still pays out over several cooldown windows.
    static func promote(currentStars: Int, heat: Float, cooldown: Float) -> (stars: Int, cooldown: Float, changed: Bool) {
        let s = min(max(currentStars, 0), maxStars)
        let cd = cooldown.isFinite ? max(cooldown, 0.0) : 0.0
        let h = heat.isFinite ? max(heat, 0.0) : 0.0
        guard s < maxStars, cd <= 0.0, h >= thresholds[s + 1] else {
            return (s, cd, false)
        }
        return (s + 1, starGainCooldown, true)
    }

    static func decayMultiplier(offRoad: Bool, insideBuilding: Bool, layLow: Float) -> Float {
        let base = WantedCooldownRules.decayMultiplier(offRoad: offRoad, insideBuilding: insideBuilding)
        let lay = layLow.isFinite ? max(layLow, 0.1) : 1.0
        return base * lay * unseenDecayBoost
    }

    static func decayHeat(
        current: Float,
        deltaTime: Float,
        unseenTime: Float,
        offRoad: Bool,
        insideBuilding: Bool,
        layLowMultiplier: Float,
        killHeat: Bool
    ) -> Float {
        let h = current.isFinite ? max(current, 0.0) : 0.0
        let dt = deltaTime.isFinite ? min(max(deltaTime, 0.0), 0.1) : 0.0
        let unseen = unseenTime.isFinite ? max(unseenTime, 0.0) : 0.0
        guard unseen >= decayDelay, dt > 0.0 else { return h }
        let multiplier = decayMultiplier(offRoad: offRoad, insideBuilding: insideBuilding, layLow: layLowMultiplier)
        let killScale: Float = killHeat ? killDecayScale : 1.0
        let drop = decayHeatPerSecond * multiplier * killScale * dt
        return max(0.0, h - drop)
    }

    static func decayedStars(currentStars: Int, heat: Float) -> Int {
        let s = min(max(currentStars, 0), maxStars)
        let heatStars = stars(forHeat: heat)
        return min(s, heatStars)
    }

    static func expectedMinorBumpsToFirstStar(_ crime: M15WantedCrime) -> Int {
        let h = max(heat(for: crime), 0.001)
        return Int(ceil(thresholds[1] / h))
    }
}

// MARK: - Atlas catalog and texture memory

enum M15AssetCatalog {
    static let atlasColumns = 4
    static let atlasRows = 8
    static let cellCount = atlasColumns * atlasRows
    static let cellWidth = 512
    static let cellHeight = 256
    static let atlasPixels = 2048

    static let atlasHighName = "M15WorldAtlasHigh"
    static let atlasMediumName = "M15WorldAtlasMedium"
    static let atlasLowName = "M15WorldAtlasLow"
    static let atlasFallbackName = "M15WorldAtlasMedium"

    /// Low keeps a 512 px atlas, Medium 1024 px, High/Ultra the full 2048 px.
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

    static func atlasName(forDimension dimension: Int) -> String {
        switch dimension {
        case 512: return atlasLowName
        case 1024: return atlasMediumName
        default: return atlasHighName
        }
    }

    /// RGBA8 base + full mip pyramid (4/3 of base).
    static func mipmappedTextureBytes(width: Int, height: Int) -> Int {
        let base = max(width, 0) * max(height, 0) * 4
        return base + base / 3
    }

    static let iconNames: [String] = [
        "M15IconCash", "M15IconBank", "M15IconHealth", "M15IconArmor",
        "M15IconWeaponFists", "M15IconWeaponPistol", "M15IconWeaponShotgun",
        "M15IconPhoneMap", "M15IconPhoneMissions", "M15IconPhoneMoney",
        "M15IconPhoneWeapons", "M15IconPhoneOutfits", "M15IconPhoneGraphics",
        "M15IconPhoneAudio", "M15IconPhoneSettings"
    ]

    static let iconPixels = 256

    static func cellName(_ index: Int) -> String {
        index >= 0 && index < cellNames.count ? cellNames[index] : "EMPTY"
    }

    static let cellNames: [String] = [
        "LUNA BOUTIQUE", "TIDE MART", "PALMS HARDWARE", "MARISOL GARAGE",
        "CORAL HOTEL", "VICE BEACH", "VISIT MARISOL", "VICE FM 98.5",
        "LIVE ON THE STRIP", "BEACH CLEANUP DAY", "OCEAN DR", "PALM AVE",
        "ROAD ARROW", "BUS LANE", "STOP LINE", "CROSSWALK",
        "VICE PLATE 01", "VICE PLATE 02", "COLD DRINKS", "CASH MACHINE",
        "CAFE CORAL", "TAXI 24H", "PARKING", "VALET"
    ]

    /// UV rect for one cell. V grows downward to match the PNG and Metal
    /// texture space; callers flip when building quad UVs if needed.
    static func cellUV(_ index: Int) -> (u0: Float, v0: Float, u1: Float, v1: Float) {
        let i = min(max(index, 0), cellCount - 1)
        let col = i % atlasColumns
        let row = i / atlasColumns
        let cw = 1.0 / Float(atlasColumns)
        let ch = 1.0 / Float(atlasRows)
        let u0 = Float(col) * cw
        let v0 = Float(row) * ch
        return (u0, v0, u0 + cw, v0 + ch)
    }

    /// Per-tier cap covering the world atlas plus the 15 small icon PNGs
    /// (256x256 RGBA8, generated at 2x and 3x sizes in the asset catalog).
    static func textureBudgetBytes(for quality: GraphicsQuality) -> Int {
        let iconBytes: Int = iconNames.count * mipmappedTextureBytes(width: iconPixels, height: iconPixels) / 4
        let atlasCap: Int
        switch quality {
        case .low: atlasCap = 2 * 1024 * 1024
        case .medium: atlasCap = 8 * 1024 * 1024
        case .high: atlasCap = 32 * 1024 * 1024
        case .ultra: atlasCap = 48 * 1024 * 1024
        }
        return atlasCap + iconBytes
    }

    static func estimatedTextureBytes(for quality: GraphicsQuality) -> Int {
        let dim = atlasDimension(for: quality)
        return mipmappedTextureBytes(width: dim, height: dim) + iconNames.count * mipmappedTextureBytes(width: iconPixels, height: iconPixels) / 4
    }

    static func fitsBudget(_ quality: GraphicsQuality) -> Bool {
        estimatedTextureBytes(for: quality) <= textureBudgetBytes(for: quality)
    }

    static func appSizeUnderLimit(maxBytes: Int = 1_000_000_000, appBytes: Int = 64 * 1024 * 1024) -> Bool {
        appBytes > 0 && appBytes < maxBytes && estimatedTextureBytes(for: .ultra) < maxBytes
    }
}

// MARK: - M15 atlas props

enum M15PropKind: Int, CaseIterable {
    case billboard = 0
    case poster
    case streetSign
    case roadMarking
    case licensePlate
    case vendingFront
    case atmFront
    case shopBanner

    var prototypeIndex: Int { CityProto.m15PropBase + rawValue }

    var cell: Int {
        switch self {
        case .billboard: return 6
        case .poster: return 8
        case .streetSign: return 10
        case .roadMarking: return 12
        case .licensePlate: return 16
        case .vendingFront: return 18
        case .atmFront: return 19
        case .shopBanner: return 0
        }
    }

    var cullDistance: Float {
        switch self {
        case .billboard: return 95.0
        case .poster: return 52.0
        case .streetSign: return 62.0
        case .roadMarking: return 46.0
        case .licensePlate: return 36.0
        case .vendingFront, .atmFront: return 48.0
        case .shopBanner: return 66.0
        }
    }

    var maxPerChunk: Int {
        switch self {
        case .billboard: return 1
        case .poster: return 2
        case .streetSign: return 2
        case .roadMarking: return 3
        case .licensePlate: return 2
        case .vendingFront: return 1
        case .atmFront: return 1
        case .shopBanner: return 1
        }
    }
}

enum M15PropCatalog {
    static let base = CityProto.m15PropBase
    static let count = M15PropKind.allCases.count
    static let prototypeCount = base + count
    static let maxPlantedPerChunk = 13
    static let materialFlag: Float = 20.0
    static let atlasBudgetUnchanged = true

    static var totalMaxPerChunk: Int {
        M15PropKind.allCases.reduce(0) { $0 + $1.maxPerChunk }
    }

    static func isValid(prototypeCount: Int) -> Bool {
        prototypeCount == M15PropCatalog.prototypeCount
            && count == M15PropKind.allCases.count
            && base >= M14PropCatalog.prototypeCount
            && totalMaxPerChunk <= maxPlantedPerChunk
            && M15PropKind.allCases.allSatisfy { $0.cell >= 0 && $0.cell < M15AssetCatalog.cellCount }
    }
}

// MARK: - M15 look polish rules

struct M15LookTint: Equatable {
    let horizonTint: SIMD3<Float>
    let sunTint: SIMD3<Float>
    let sunIntensityScale: Float
    let bloomBoost: Float
    let contactShadowStrength: Float
    let skyCoolness: Float
}

enum M15LookRules {
    /// Natural sky/sun colour by time of day: cool clean midday, warm golden
    /// dawn/dusk, dimmer blue night with stronger lamp bloom.
    static func tint(timeOfDay: Float, nightFactor: Float, sunset: Float, housing: GraphicsQuality) -> M15LookTint {
        let hour = timeOfDay.isFinite ? timeOfDay : 12.0
        let night = min(max(nightFactor.isFinite ? nightFactor : 0.0, 0.0), 1.0)
        let dusk = min(max(sunset.isFinite ? sunset : 0.0, 0.0), 1.0)
        let noonDistance: Float = abs(hour - 13.0) / 5.0
        let noonCloseness: Float = 1.0 - min(noonDistance, 1.0)
        let midday: Float = max(0.0, noonCloseness) * (1.0 - night)
        let dawnDistance: Float = abs(hour - 7.0) / 2.5
        let dawnCloseness: Float = max(0.0, 1.0 - dawnDistance)
        let warmDusk: Float = dusk * 0.20
        let warmDawn: Float = dawnCloseness * 0.12
        let horizonWarm: Float = min(warmDusk + warmDawn, 0.26)
        let horizon = SIMD3<Float>(
            1.0 + horizonWarm - 0.055 * midday,
            1.0 + horizonWarm * 0.42 - 0.015 * midday,
            1.0 - horizonWarm * 0.72 + 0.065 * midday
        )
        let sun = SIMD3<Float>(
            1.0 + 0.10 * dusk - 0.04 * midday - 0.18 * night,
            1.0 + 0.03 * dusk + 0.015 * midday - 0.22 * night,
            1.0 - 0.08 * dusk + 0.06 * midday - 0.05 * night
        )
        let sunScale = (0.88 + 0.14 * (1.0 - night) - 0.05 * dusk) * (1.0 - 0.35 * night)
        let qualityBoost: Float
        switch housing {
        case .low: qualityBoost = 0.18
        case .medium: qualityBoost = 0.30
        case .high, .ultra: qualityBoost = 0.42
        }
        let bloom = 1.0 + qualityBoost * night + 0.10 * dusk
        let shadow = min(1.0 + 0.18 * (1.0 - night) + 0.10 * (1.0 - dusk), 1.35)
        return M15LookTint(
            horizonTint: horizon,
            sunTint: sun,
            sunIntensityScale: max(sunScale, 0.08),
            bloomBoost: max(bloom, 0.5),
            contactShadowStrength: shadow,
            skyCoolness: midday
        )
    }

    /// Subtle camera shake at speed; zero at rest, capped so it never distracts.
    static func shakeOffset(time: Float, speedNorm: Float, aiming: Bool) -> SIMD2<Float> {
        let t = time.isFinite ? time : 0.0
        let raw = speedNorm.isFinite ? min(max(speedNorm, 0.0), 1.0) : 0.0
        let speed = raw * raw
        let aimScale: Float = aiming ? 0.35 : 1.0
        let amp = 0.016 * speed * aimScale
        let x = sinf(t * 31.0) * 0.55 + sinf(t * 47.0 + 1.3) * 0.30 + sinf(t * 19.0 + 0.4) * 0.15
        let y = sinf(t * 37.0 + 0.7) * 0.55 + sinf(t * 53.0 + 2.1) * 0.30 + sinf(t * 23.0 + 1.7) * 0.15
        return SIMD2<Float>(x * amp, y * amp)
    }

    static func motionBlurStrength(base: Float, speedNorm: Float) -> Float {
        let b = base.isFinite ? max(base, 0.0) : 0.0
        let s = speedNorm.isFinite ? min(max(speedNorm, 0.0), 1.0) : 0.0
        return min(b * (0.55 + 0.90 * powf(s, 1.25)), 0.85)
    }

    static let walkBobScale: Float = 0.72
    static let viewmodelBobScale: Float = 0.68
    static let cameraSmoothRate: Float = 13.5
    static let chaseCameraSmoothRate: Float = 12.0
    static let contactShadowOpacityBoost: Float = 1.30
    static let lampBloomNight: Float = 1.35
    static let skinSubsurfaceBoost: Float = 1.25
    static let clothSheenBoost: Float = 1.20
    static let carPaintClearcoatBoost: Float = 1.28
    static let glassFresnelBoost: Float = 1.18
    static let tyreTreadStrength: Float = 1.15
}
