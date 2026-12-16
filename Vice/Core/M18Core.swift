import Foundation
import simd

// M18: final review sweep. Pure rules for the release, small-screen player
// review fixes and the M16 performance caps that must stay intact.

enum M18Version {
    static let marketing = "1.8.0"
    static let build = 20
    static let label = "VICE 1.8.0 · M18"
    static let settingsLabel = "VICE 1.8.0 · BUILD 20"
    static let tag = "v1.8.0"
    static let ipaName = "Vice_v1.8.0.ipa"
}

enum M18ReleaseRules {
    static let expectedBundleID = "com.tyty97299.vice"
    static let expectedMarketing = M18Version.marketing
    static let expectedBuild = String(M18Version.build)
    static let expectedIPAName = M18Version.ipaName
    /// The IPA stays small and well below the 1 GB app limit.
    static let minimumIPABytes = 100_000
    static let maximumIPABytes = 64 * 1024 * 1024
    static let maximumAppBytes = M16PerformanceGuard.maxAppBytes

    static func ipaSizeIsHealthy(_ bytes: Int) -> Bool {
        bytes > minimumIPABytes && bytes < maximumIPABytes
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

// MARK: - Player-eye review rules

enum M18ReviewRules {
    /// The old debug title card stays hidden so the player HUD (cash, minimap,
    /// wanted stars) never shares its top-left corner with debug text.
    static let legacyTitleHidden = true
    static let tabIconPointSize: Float = 16
    static let missionLineLimitCompact = 46
    static let missionLineLimitWide = 60
    static let phoneLegendColumnMinimum: Float = 120
    static let bottomNoteHeight: Float = 28

    static func missionLineMaxCharacters(panelWidth: Float) -> Int {
        let width = panelWidth.isFinite ? panelWidth : 310.0
        return width < 340.0 ? missionLineLimitCompact : missionLineLimitWide
    }

    static func shouldShowWeaponChip(inCar: Bool, playerDown: Bool) -> Bool {
        !inCar && !playerDown
    }

    static func loadingTip() -> String {
        "Drag to look. PHONE opens jobs, money, weapons and settings. Tap USE at doors."
    }

    static func firstRunHint() -> String {
        "Open PHONE → MISSIONS to start a job."
    }

    static func firstRunPhoneDetail() -> String {
        "Tap PHONE for map, missions, money, weapons, outfits, audio and settings."
    }

    static func firstRunFightDetail() -> String {
        "PUNCH and HEAVY fight on foot. Buy guns and ammo at Palms Hardware."
    }

    /// Short phone-map legend rows that fit the narrow right column on an
    /// iPhone 15 Pro or a 667 pt wide phone without running off the card.
    static func phoneLegendSafehouse(owned: Bool) -> String {
        owned ? "SAFEHOUSE · OWNED" : "SAFEHOUSE · $12,000"
    }

    static func phoneLegendGarage(owned: Bool, storedCars: Int) -> String {
        let stored = max(storedCars, 0)
        return owned ? "GARAGE · OWNED · \(stored) STORED" : "GARAGE SLOT · $6,000"
    }

    /// One note sits at the bottom of the phone map right column. A race
    /// notice replaces the tip instead of drawing on top of it.
    static func phoneMapBottomNote(rivalActive: Bool) -> String {
        rivalActive
            ? "RIVAL COUPE IS ON THE COAST ROAD"
            : "Walk into a door and tap USE. Doors match the storefronts.\nUpkeep and property buying live in the MONEY tab."
    }
}

// MARK: - Performance review rules

enum M18PerformanceRules {
    static let targetFramesPerSecond = 60
    static let audioCueQueueCap = 64

    /// Low, Medium and High keep their M16 atlas, crowd and effect caps.
    static func allTiersKeepM16Budgets() -> Bool {
        GraphicsQuality.allCases.allSatisfy { quality in
            let budget = M16PerformanceGuard.budget(for: quality)
            return budget.atlasBytes > 0
                && budget.atlasBytes <= budget.atlasCapBytes
                && budget.atlasBytes < M16PerformanceGuard.maxAppBytes
                && budget.mipmaps
                && budget.maxAmbientSetPieces > 0
                && budget.maxAnimatedCharacters > 0
                && budget.maxCarEffects > 0
                && quality.renderScale > 0.0 && quality.renderScale <= 1.0
        }
    }

    /// Low and Medium stay lighter than High in atlas size, crowd, effects
    /// and post strength, so the review changes never raise their cost.
    static func lowAndMediumStayLighterThanHigh() -> Bool {
        let low = M16PerformanceGuard.budget(for: .low)
        let medium = M16PerformanceGuard.budget(for: .medium)
        let high = M16PerformanceGuard.budget(for: .high)
        return low.atlasDimension < medium.atlasDimension
            && medium.atlasDimension < high.atlasDimension
            && low.maxAnimatedCharacters <= medium.maxAnimatedCharacters
            && medium.maxAnimatedCharacters <= high.maxAnimatedCharacters
            && low.maxCarEffects <= medium.maxCarEffects
            && medium.maxCarEffects <= high.maxCarEffects
            && low.motionBlurScale <= medium.motionBlurScale
            && medium.motionBlurScale <= high.motionBlurScale
            && low.bloomScale <= medium.bloomScale
            && medium.bloomScale <= high.bloomScale
            && low.maxAmbientSetPieces <= medium.maxAmbientSetPieces
            && medium.maxAmbientSetPieces <= high.maxAmbientSetPieces
    }

    /// A reusable buffer keeps its capacity after removeAll(keepingCapacity:).
    static func capacityIsReused(previousCapacity: Int, currentCapacity: Int) -> Bool {
        previousCapacity > 0 && currentCapacity >= previousCapacity
    }
}
