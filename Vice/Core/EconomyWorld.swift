import Foundation
import simd

// M7 economy: two balances (cash and bank), three buyable outfits, a garage
// with four cars and repairs, a hardware store pry bar, and a rob-able
// convenience counter. Pure Swift so the self-test can exercise every rule
// and the save round trip without Metal or UIKit.

enum ShopKind: String, CaseIterable, Codable {
    case clothing
    case convenience
    case garage
    case hardware
}

struct ShopDefinition: Equatable {
    let id: String
    let kind: ShopKind
    let name: String
    let tagline: String
    let center: SIMD3<Float>
    let doorPoint: SIMD2<Float>
    let facingYaw: Float
    let width: Float
    let prompt: String
}

/// Storefronts stand on the road side of the beach promenade, clear of the
/// bus stops and the walking lanes. Each one is drawn from a shared M7
/// prototype and has no collision boxes, so the v0.6.0 beach chunks stay open.
enum ShopCatalog {
    static let promptRange: Float = 2.9

    static let clothing = ShopDefinition(
        id: "clothing", kind: .clothing, name: "LUNA BOUTIQUE",
        tagline: "Beachwear, linen and after-dark looks",
        center: SIMD3<Float>(-66.0, 0.16, -459.0),
        doorPoint: SIMD2<Float>(-66.0, -462.7),
        facingYaw: 0.0, width: 7.0, prompt: "CLOTHING"
    )

    static let convenience = ShopDefinition(
        id: "convenience", kind: .convenience, name: "TIDE MART",
        tagline: "Open late. Register by the door.",
        center: SIMD3<Float>(-10.0, 0.16, -459.0),
        doorPoint: SIMD2<Float>(-10.0, -462.7),
        facingYaw: 0.0, width: 7.0, prompt: "ROB COUNTER"
    )

    static let garage = ShopDefinition(
        id: "garage", kind: .garage, name: "MARISOL GARAGE",
        tagline: "Buy a car, park it outside or fix your ride",
        center: SIMD3<Float>(56.0, 0.16, -459.0),
        doorPoint: SIMD2<Float>(56.0, -462.7),
        facingYaw: 0.0, width: 8.4, prompt: "GARAGE"
    )

    static let hardware = ShopDefinition(
        id: "hardware", kind: .hardware, name: "PALMS HARDWARE",
        tagline: "Tools, paint and a pry bar behind the counter",
        center: SIMD3<Float>(94.0, 0.16, -459.0),
        doorPoint: SIMD2<Float>(94.0, -462.7),
        facingYaw: 0.0, width: 6.8, prompt: "HARDWARE"
    )

    static let all: [ShopDefinition] = [clothing, convenience, garage, hardware]

    static func shop(id: String) -> ShopDefinition? {
        all.first { $0.id == id }
    }

    static func shop(kind: ShopKind) -> ShopDefinition {
        switch kind {
        case .clothing: return clothing
        case .convenience: return convenience
        case .garage: return garage
        case .hardware: return hardware
        }
    }

    static func nearestShop(to point: SIMD2<Float>, maxDistance: Float = promptRange) -> ShopDefinition? {
        guard point.x.isFinite, point.y.isFinite, maxDistance > 0.0 else { return nil }
        var best: ShopDefinition? = nil
        var bestDistance = maxDistance
        for shop in all {
            let dx = shop.doorPoint.x - point.x
            let dz = shop.doorPoint.y - point.y
            let distance = sqrtf(dx * dx + dz * dz)
            if distance <= bestDistance {
                bestDistance = distance
                best = shop
            }
        }
        return best
    }
}

struct OutfitDefinition: Equatable {
    let id: String
    let name: String
    let price: Int
    let style: Int
    let summary: String
    let shirt: SIMD3<Float>
    let trousers: SIMD3<Float>
    let skin: SIMD3<Float>
    let hair: SIMD3<Float>
    let shoe: SIMD3<Float>
    let collar: SIMD3<Float>
    let hairStyle: Int
}

enum OutfitCatalog {
    static let defaultOutfitName = "Marisol Lead"

    static let all: [OutfitDefinition] = [
        OutfitDefinition(
            id: "harbor", name: "Harbor Casual", price: 40, style: 0,
            summary: "Sea-green polo, stone chinos, white sneakers.",
            shirt: SIMD3<Float>(0.10, 0.46, 0.44),
            trousers: SIMD3<Float>(0.72, 0.66, 0.54),
            skin: SIMD3<Float>(0.62, 0.43, 0.31),
            hair: SIMD3<Float>(0.060, 0.042, 0.030),
            shoe: SIMD3<Float>(0.88, 0.87, 0.82),
            collar: SIMD3<Float>(0.90, 0.88, 0.80),
            hairStyle: 0
        ),
        OutfitDefinition(
            id: "neon", name: "Neon Nights", price: 120, style: 1,
            summary: "Magenta jacket, black trousers, silver collar.",
            shirt: SIMD3<Float>(0.78, 0.12, 0.44),
            trousers: SIMD3<Float>(0.045, 0.050, 0.075),
            skin: SIMD3<Float>(0.50, 0.33, 0.23),
            hair: SIMD3<Float>(0.025, 0.022, 0.028),
            shoe: SIMD3<Float>(0.92, 0.92, 0.94),
            collar: SIMD3<Float>(0.78, 0.84, 0.95),
            hairStyle: 0
        ),
        OutfitDefinition(
            id: "gold", name: "Gold Coast", price: 250, style: 2,
            summary: "Gold satin shirt, charcoal trousers, brown loafers.",
            shirt: SIMD3<Float>(0.84, 0.64, 0.18),
            trousers: SIMD3<Float>(0.10, 0.11, 0.14),
            skin: SIMD3<Float>(0.72, 0.54, 0.41),
            hair: SIMD3<Float>(0.075, 0.055, 0.040),
            shoe: SIMD3<Float>(0.30, 0.17, 0.08),
            collar: SIMD3<Float>(0.97, 0.90, 0.66),
            hairStyle: 2
        )
    ]

    static func outfit(id: String) -> OutfitDefinition? {
        all.first { $0.id == id }
    }

    static func outfit(style: Int) -> OutfitDefinition {
        if let match = all.first(where: { $0.style == style }) { return match }
        return all[0]
    }
}

struct CarSaleDefinition: Equatable {
    let kind: CarKind
    let name: String
    let price: Int
    let summary: String
}

enum GarageCatalog {
    static let repairCost = 150
    static let repairThreshold: Float = 0.04

    static let carsForSale: [CarSaleDefinition] = [
        CarSaleDefinition(
            kind: .sedan, name: "Used Harbor Sedan", price: 4000,
            summary: "Four doors, 140k miles. It runs fine."
        ),
        CarSaleDefinition(
            kind: .pickup, name: "Tide Pickup", price: 9500,
            summary: "Workhorse V8 with an open bed."
        ),
        CarSaleDefinition(
            kind: .convertible, name: "Coral Convertible", price: 16500,
            summary: "Top-down beach cruiser for the coast road."
        ),
        CarSaleDefinition(
            kind: .coupe, name: "Marisol Coupe", price: 24000,
            summary: "Fast rear-drive street coupe."
        )
    ]

    static func sale(for kind: CarKind) -> CarSaleDefinition? {
        carsForSale.first { $0.kind == kind }
    }
}

enum HardwareCatalog {
    static let pryBarPrice = 35
}

enum RobberyRules {
    static let baseCash = 120
    static let pryBarBonus = 40
    static let wantedStars = 2
    static let cooldown: Float = 45.0
}

enum PurchaseOutcome: Equatable {
    case purchased(cost: Int)
    case alreadyOwned
    case notEnoughFunds
    case unknownItem
}

/// Everything M7 to M12 keeps on the device. Cash and bank are saved with
/// outfits, owned cars, the pry bar, lifetime counters, property and upkeep.
struct GameProgress: Codable, Equatable {
    var cash: Int = 0
    var bank: Int = 0
    var ownedOutfits: [String] = []
    var equippedOutfit: String? = nil
    var ownedCars: [Int] = []
    var hasPryBar: Bool = false
    var totalEarned: Int = 0
    var totalSpent: Int = 0
    var completedMissions: Int = 0
    var failedMissions: Int = 0
    var busts: Int = 0
    var robberies: Int = 0
    // M12 property, storage and upkeep ledger.
    var ownsSafehouse: Bool = false
    var ownsGarageSlot: Bool = false
    var storedCars: [Int] = []
    var safehouseStash: Int = 0
    var lastUpkeepDay: Int = 0
    var lastUpkeepAmount: Int = 0
    var lastUpkeepClock: String = ""
    var lastUpkeepMissed: Bool = false
    var upkeepPaidTotal: Int = 0
    var upkeepChargeCount: Int = 0
    // M13 weapons and ammo.
    var loadout: WeaponLoadout = WeaponLoadout()

    init(
        cash: Int = 0, bank: Int = 0, ownedOutfits: [String] = [], equippedOutfit: String? = nil,
        ownedCars: [Int] = [], hasPryBar: Bool = false, totalEarned: Int = 0, totalSpent: Int = 0,
        completedMissions: Int = 0, failedMissions: Int = 0, busts: Int = 0, robberies: Int = 0,
        ownsSafehouse: Bool = false, ownsGarageSlot: Bool = false, storedCars: [Int] = [],
        safehouseStash: Int = 0, lastUpkeepDay: Int = 0, lastUpkeepAmount: Int = 0,
        lastUpkeepClock: String = "", lastUpkeepMissed: Bool = false,
        upkeepPaidTotal: Int = 0, upkeepChargeCount: Int = 0,
        loadout: WeaponLoadout = .empty
    ) {
        self.cash = cash
        self.bank = bank
        self.ownedOutfits = ownedOutfits
        self.equippedOutfit = equippedOutfit
        self.ownedCars = ownedCars
        self.hasPryBar = hasPryBar
        self.totalEarned = totalEarned
        self.totalSpent = totalSpent
        self.completedMissions = completedMissions
        self.failedMissions = failedMissions
        self.busts = busts
        self.robberies = robberies
        self.ownsSafehouse = ownsSafehouse
        self.ownsGarageSlot = ownsGarageSlot
        self.storedCars = storedCars
        self.safehouseStash = safehouseStash
        self.lastUpkeepDay = lastUpkeepDay
        self.lastUpkeepAmount = lastUpkeepAmount
        self.lastUpkeepClock = lastUpkeepClock
        self.lastUpkeepMissed = lastUpkeepMissed
        self.upkeepPaidTotal = upkeepPaidTotal
        self.upkeepChargeCount = upkeepChargeCount
        self.loadout = loadout
    }

    static let empty = GameProgress()
}

extension GameProgress {
    enum CodingKeys: String, CodingKey {
        case cash, bank, ownedOutfits, equippedOutfit, ownedCars, hasPryBar
        case totalEarned, totalSpent, completedMissions, failedMissions, busts, robberies
        case ownsSafehouse, ownsGarageSlot, storedCars, safehouseStash
        case lastUpkeepDay, lastUpkeepAmount, lastUpkeepClock, lastUpkeepMissed
        case upkeepPaidTotal, upkeepChargeCount, loadout
    }

    /// Old M7 to M11 saves do not contain the M12 keys, so every new field
    /// falls back to its default and the save still loads.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        cash = try c.decodeIfPresent(Int.self, forKey: .cash) ?? 0
        bank = try c.decodeIfPresent(Int.self, forKey: .bank) ?? 0
        ownedOutfits = try c.decodeIfPresent([String].self, forKey: .ownedOutfits) ?? []
        equippedOutfit = try c.decodeIfPresent(String.self, forKey: .equippedOutfit)
        ownedCars = try c.decodeIfPresent([Int].self, forKey: .ownedCars) ?? []
        hasPryBar = try c.decodeIfPresent(Bool.self, forKey: .hasPryBar) ?? false
        totalEarned = try c.decodeIfPresent(Int.self, forKey: .totalEarned) ?? 0
        totalSpent = try c.decodeIfPresent(Int.self, forKey: .totalSpent) ?? 0
        completedMissions = try c.decodeIfPresent(Int.self, forKey: .completedMissions) ?? 0
        failedMissions = try c.decodeIfPresent(Int.self, forKey: .failedMissions) ?? 0
        busts = try c.decodeIfPresent(Int.self, forKey: .busts) ?? 0
        robberies = try c.decodeIfPresent(Int.self, forKey: .robberies) ?? 0
        ownsSafehouse = try c.decodeIfPresent(Bool.self, forKey: .ownsSafehouse) ?? false
        ownsGarageSlot = try c.decodeIfPresent(Bool.self, forKey: .ownsGarageSlot) ?? false
        storedCars = try c.decodeIfPresent([Int].self, forKey: .storedCars) ?? []
        safehouseStash = try c.decodeIfPresent(Int.self, forKey: .safehouseStash) ?? 0
        lastUpkeepDay = try c.decodeIfPresent(Int.self, forKey: .lastUpkeepDay) ?? 0
        lastUpkeepAmount = try c.decodeIfPresent(Int.self, forKey: .lastUpkeepAmount) ?? 0
        lastUpkeepClock = try c.decodeIfPresent(String.self, forKey: .lastUpkeepClock) ?? ""
        lastUpkeepMissed = try c.decodeIfPresent(Bool.self, forKey: .lastUpkeepMissed) ?? false
        upkeepPaidTotal = try c.decodeIfPresent(Int.self, forKey: .upkeepPaidTotal) ?? 0
        upkeepChargeCount = try c.decodeIfPresent(Int.self, forKey: .upkeepChargeCount) ?? 0
        loadout = try c.decodeIfPresent(WeaponLoadout.self, forKey: .loadout) ?? WeaponLoadout()
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(cash, forKey: .cash)
        try c.encode(bank, forKey: .bank)
        try c.encode(ownedOutfits, forKey: .ownedOutfits)
        try c.encodeIfPresent(equippedOutfit, forKey: .equippedOutfit)
        try c.encode(ownedCars, forKey: .ownedCars)
        try c.encode(hasPryBar, forKey: .hasPryBar)
        try c.encode(totalEarned, forKey: .totalEarned)
        try c.encode(totalSpent, forKey: .totalSpent)
        try c.encode(completedMissions, forKey: .completedMissions)
        try c.encode(failedMissions, forKey: .failedMissions)
        try c.encode(busts, forKey: .busts)
        try c.encode(robberies, forKey: .robberies)
        try c.encode(ownsSafehouse, forKey: .ownsSafehouse)
        try c.encode(ownsGarageSlot, forKey: .ownsGarageSlot)
        try c.encode(storedCars, forKey: .storedCars)
        try c.encode(safehouseStash, forKey: .safehouseStash)
        try c.encode(lastUpkeepDay, forKey: .lastUpkeepDay)
        try c.encode(lastUpkeepAmount, forKey: .lastUpkeepAmount)
        try c.encode(lastUpkeepClock, forKey: .lastUpkeepClock)
        try c.encode(lastUpkeepMissed, forKey: .lastUpkeepMissed)
        try c.encode(upkeepPaidTotal, forKey: .upkeepPaidTotal)
        try c.encode(upkeepChargeCount, forKey: .upkeepChargeCount)
        try c.encode(loadout, forKey: .loadout)
    }
}

final class GameSaveStore {
    /// Version 2 envelope key. Version 1 raw `GameProgress` lived under the
    /// legacy key and is migrated on first load.
    static let storageKey = "vice.save.v2"
    static let legacyStorageKey = "vice.m7.save.v1"
    static let corruptBackupKey = "vice.save.corruptBackup"
    static let currentSaveVersion = 2
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Loads the save and reports which path was used. A missing save starts a
    /// clean game. A corrupt or unreadable save is backed up and replaced by a
    /// clean game instead of crashing. Version 1 saves are migrated to v2.
    func loadResult() -> SaveLoadResult {
        if let data = defaults.data(forKey: GameSaveStore.storageKey) {
            if let envelope = try? JSONDecoder().decode(GameSaveEnvelope.self, from: data) {
                if envelope.version > GameSaveStore.currentSaveVersion || envelope.version < 1 {
                    return recoverCorrupt(data: data, status: .unsupportedVersion)
                }
                let clean = GameSaveStore.sanitized(envelope.progress)
                if envelope.version < GameSaveStore.currentSaveVersion {
                    persistEnvelope(clean)
                    return SaveLoadResult(progress: clean, status: .migratedV1)
                }
                return SaveLoadResult(progress: clean, status: .loaded)
            }
            // Some early v1 builds may have written raw progress to this key.
            if let legacy = try? JSONDecoder().decode(GameProgress.self, from: data) {
                let clean = GameSaveStore.sanitized(legacy)
                persistEnvelope(clean)
                return SaveLoadResult(progress: clean, status: .migratedV1)
            }
            return recoverCorrupt(data: data, status: .recoveredCorrupt)
        }

        if let legacyData = defaults.data(forKey: GameSaveStore.legacyStorageKey) {
            if let legacy = try? JSONDecoder().decode(GameProgress.self, from: legacyData) {
                let clean = GameSaveStore.sanitized(legacy)
                persistEnvelope(clean)
                return SaveLoadResult(progress: clean, status: .migratedV1)
            }
            return recoverCorrupt(data: legacyData, status: .recoveredCorrupt, alsoRemoveLegacy: true)
        }
        return SaveLoadResult(progress: .empty, status: .fresh)
    }

    func load() -> GameProgress {
        loadResult().progress
    }

    func save(_ progress: GameProgress) {
        persistEnvelope(GameSaveStore.sanitized(progress))
    }

    func clear() {
        defaults.removeObject(forKey: GameSaveStore.storageKey)
        defaults.removeObject(forKey: GameSaveStore.legacyStorageKey)
        defaults.removeObject(forKey: GameSaveStore.corruptBackupKey)
    }

    private func persistEnvelope(_ progress: GameProgress) {
        let envelope = GameSaveEnvelope(version: GameSaveStore.currentSaveVersion, progress: progress)
        guard let data = try? JSONEncoder().encode(envelope) else { return }
        defaults.set(data, forKey: GameSaveStore.storageKey)
        defaults.removeObject(forKey: GameSaveStore.legacyStorageKey)
    }

    private func recoverCorrupt(data: Data, status: SaveLoadStatus, alsoRemoveLegacy: Bool = false) -> SaveLoadResult {
        // Keep one bounded copy for diagnostics, then clear the bad slot so
        // the next load starts clean without retrying the corrupt bytes.
        defaults.set(data, forKey: GameSaveStore.corruptBackupKey)
        defaults.removeObject(forKey: GameSaveStore.storageKey)
        if alsoRemoveLegacy {
            defaults.removeObject(forKey: GameSaveStore.legacyStorageKey)
        }
        return SaveLoadResult(progress: .empty, status: status)
    }

    static func sanitized(_ progress: GameProgress) -> GameProgress {
        var clean = progress
        clean.cash = min(max(clean.cash, 0), EconomyWorld.maxBalance)
        clean.bank = min(max(clean.bank, 0), EconomyWorld.maxBalance)
        let owned = Set(clean.ownedOutfits.filter { OutfitCatalog.outfit(id: $0) != nil })
        clean.ownedOutfits = OutfitCatalog.all.map { $0.id }.filter { owned.contains($0) }
        if let equipped = clean.equippedOutfit, !owned.contains(equipped) {
            clean.equippedOutfit = nil
        }
        let validKinds = Set(CarKind.allCases.map { $0.rawValue })
        clean.ownedCars = Array(Set(clean.ownedCars.filter { validKinds.contains($0) })).sorted()
        clean.totalEarned = min(max(clean.totalEarned, 0), EconomyWorld.maxBalance)
        clean.totalSpent = min(max(clean.totalSpent, 0), EconomyWorld.maxBalance)
        clean.completedMissions = max(clean.completedMissions, 0)
        clean.failedMissions = max(clean.failedMissions, 0)
        clean.busts = max(clean.busts, 0)
        clean.robberies = max(clean.robberies, 0)
        let ownedSet = Set(clean.ownedCars)
        var seenStored = Set<Int>()
        var stored: [Int] = []
        for kind in clean.storedCars where validKinds.contains(kind) && ownedSet.contains(kind) {
            if seenStored.insert(kind).inserted { stored.append(kind) }
        }
        clean.storedCars = clean.ownsGarageSlot ? stored : []
        clean.safehouseStash = min(max(clean.safehouseStash, 0), PropertyCatalog.stashCapacity)
        if !clean.ownsSafehouse { clean.safehouseStash = 0 }
        clean.lastUpkeepDay = max(clean.lastUpkeepDay, 0)
        clean.lastUpkeepAmount = max(clean.lastUpkeepAmount, 0)
        if clean.lastUpkeepClock.count > 48 { clean.lastUpkeepClock = String(clean.lastUpkeepClock.prefix(48)) }
        clean.upkeepPaidTotal = min(max(clean.upkeepPaidTotal, 0), EconomyWorld.maxBalance)
        clean.upkeepChargeCount = max(clean.upkeepChargeCount, 0)
        clean.loadout.sanitize()
        return clean
    }
}

struct EconomyWorld {
    static let maxBalance = 9_999_999

    private(set) var cash: Int
    private(set) var bank: Int
    private(set) var ownedOutfits: Set<String>
    private(set) var equippedOutfit: String?
    private(set) var ownedCars: Set<Int>
    private(set) var hasPryBar: Bool
    private(set) var totalEarned: Int
    private(set) var totalSpent: Int
    private(set) var completedMissions: Int
    private(set) var failedMissions: Int
    private(set) var busts: Int
    private(set) var robberies: Int
    // M12 property ownership, stored cars, stash and upkeep ledger.
    private(set) var ownsSafehouse: Bool
    private(set) var ownsGarageSlot: Bool
    private(set) var storedCars: [Int]
    private(set) var safehouseStash: Int
    private(set) var lastUpkeepDay: Int
    private(set) var lastUpkeepAmount: Int
    private(set) var lastUpkeepClock: String
    private(set) var lastUpkeepMissed: Bool
    private(set) var upkeepPaidTotal: Int
    private(set) var upkeepChargeCount: Int
    // M13 weapon ownership, loaded rounds, reserve ammo and equipped weapon.
    private(set) var loadout: WeaponLoadout

    init(progress: GameProgress = .empty) {
        let clean = GameSaveStore.sanitized(progress)
        cash = clean.cash
        bank = clean.bank
        ownedOutfits = Set(clean.ownedOutfits)
        equippedOutfit = clean.equippedOutfit
        ownedCars = Set(clean.ownedCars)
        hasPryBar = clean.hasPryBar
        totalEarned = clean.totalEarned
        totalSpent = clean.totalSpent
        completedMissions = clean.completedMissions
        failedMissions = clean.failedMissions
        busts = clean.busts
        robberies = clean.robberies
        ownsSafehouse = clean.ownsSafehouse
        ownsGarageSlot = clean.ownsGarageSlot
        storedCars = clean.storedCars
        safehouseStash = clean.safehouseStash
        lastUpkeepDay = clean.lastUpkeepDay
        lastUpkeepAmount = clean.lastUpkeepAmount
        lastUpkeepClock = clean.lastUpkeepClock
        lastUpkeepMissed = clean.lastUpkeepMissed
        upkeepPaidTotal = clean.upkeepPaidTotal
        upkeepChargeCount = clean.upkeepChargeCount
        loadout = clean.loadout
    }

    init(store: GameSaveStore) {
        self.init(progress: store.load())
    }

    init(store: GameSaveStore, loadResult: SaveLoadResult) {
        self.init(progress: loadResult.progress)
    }

    var progress: GameProgress {
        GameProgress(
            cash: cash, bank: bank,
            ownedOutfits: ownedOutfitIDs(), equippedOutfit: equippedOutfit,
            ownedCars: ownedCarKinds(), hasPryBar: hasPryBar,
            totalEarned: totalEarned, totalSpent: totalSpent,
            completedMissions: completedMissions, failedMissions: failedMissions,
            busts: busts, robberies: robberies,
            ownsSafehouse: ownsSafehouse, ownsGarageSlot: ownsGarageSlot,
            storedCars: storedCars, safehouseStash: safehouseStash,
            lastUpkeepDay: lastUpkeepDay, lastUpkeepAmount: lastUpkeepAmount,
            lastUpkeepClock: lastUpkeepClock, lastUpkeepMissed: lastUpkeepMissed,
            upkeepPaidTotal: upkeepPaidTotal, upkeepChargeCount: upkeepChargeCount,
            loadout: loadout
        )
    }

    var weeklyUpkeep: Int {
        PropertyCatalog.weeklyUpkeep(ownsSafehouse: ownsSafehouse, ownsGarageSlot: ownsGarageSlot)
    }

    var nextUpkeepDay: Int {
        guard ownsSafehouse || ownsGarageSlot else { return 0 }
        return lastUpkeepDay + PropertyCatalog.upkeepPeriodDays
    }

    var stashCapacityRemaining: Int {
        max(0, PropertyCatalog.stashCapacity - safehouseStash)
    }

    mutating func buySafehouse(gameDay: Int = 0) -> PurchaseOutcome {
        if ownsSafehouse { return .alreadyOwned }
        guard debit(PropertyCatalog.safehousePrice) else { return .notEnoughFunds }
        ownsSafehouse = true
        lastUpkeepDay = max(gameDay, 0)
        return .purchased(cost: PropertyCatalog.safehousePrice)
    }

    mutating func buyGarageSlot(gameDay: Int = 0) -> PurchaseOutcome {
        if ownsGarageSlot { return .alreadyOwned }
        guard debit(PropertyCatalog.garageSlotPrice) else { return .notEnoughFunds }
        ownsGarageSlot = true
        lastUpkeepDay = max(gameDay, 0)
        for kind in ownedCars.sorted() where !storedCars.contains(kind) {
            storedCars.append(kind)
        }
        return .purchased(cost: PropertyCatalog.garageSlotPrice)
    }

    func storedCarKinds() -> [Int] {
        ownsGarageSlot ? storedCars : []
    }

    @discardableResult
    mutating func storeCarInGarage(_ kind: CarKind) -> Bool {
        guard ownsGarageSlot, ownsCar(kind) else { return false }
        if !storedCars.contains(kind.rawValue) { storedCars.append(kind.rawValue) }
        return true
    }

    @discardableResult
    mutating func takeStoredCar(_ kind: CarKind) -> Bool {
        guard ownsGarageSlot, ownsCar(kind), let index = storedCars.firstIndex(of: kind.rawValue) else { return false }
        storedCars.remove(at: index)
        return true
    }

    /// Safehouse stash. Returns the amount actually moved.
    @discardableResult
    mutating func depositToStash(_ amount: Int? = nil) -> Int {
        guard ownsSafehouse else { return 0 }
        let requested = amount ?? cash
        let moved = min(max(requested, 0), min(cash, stashCapacityRemaining))
        guard moved > 0 else { return 0 }
        cash -= moved
        safehouseStash += moved
        return moved
    }

    @discardableResult
    mutating func withdrawFromStash(_ amount: Int? = nil) -> Int {
        guard ownsSafehouse else { return 0 }
        let requested = amount ?? safehouseStash
        let moved = min(max(requested, 0), safehouseStash)
        guard moved > 0 else { return 0 }
        safehouseStash -= moved
        cash = min(EconomyWorld.maxBalance, cash + moved)
        return moved
    }

    /// Charges one weekly upkeep when a full period has passed. Cash pays
    /// first, then bank. A short balance pays what is left and records a miss.
    @discardableResult
    mutating func processUpkeep(gameDay: Int, elapsed: Float? = nil) -> UpkeepCharge? {
        let due = weeklyUpkeep
        guard due > 0, gameDay >= lastUpkeepDay + PropertyCatalog.upkeepPeriodDays else { return nil }
        let available = min(totalFunds, due)
        let paid = available > 0 ? (debit(available) ? available : 0) : 0
        let missed = paid < due
        upkeepChargeCount += 1
        lastUpkeepDay = gameDay
        lastUpkeepAmount = paid
        lastUpkeepMissed = missed
        upkeepPaidTotal = min(EconomyWorld.maxBalance, upkeepPaidTotal + paid)
        let clock = elapsed.map { PropertyCatalog.clockText(elapsed: $0) } ?? "00:00"
        lastUpkeepClock = clock
        return UpkeepCharge(
            week: upkeepChargeCount, gameDay: gameDay, clockText: clock,
            due: due, paid: paid, missed: missed
        )
    }

    var totalFunds: Int { cash + bank }

    var robberyTake: Int {
        RobberyRules.baseCash + (hasPryBar ? RobberyRules.pryBarBonus : 0)
    }

    func ownsOutfit(_ id: String) -> Bool {
        ownedOutfits.contains(id)
    }

    func ownsCar(_ kind: CarKind) -> Bool {
        ownedCars.contains(kind.rawValue)
    }

    func ownedOutfitIDs() -> [String] {
        OutfitCatalog.all.map { $0.id }.filter { ownedOutfits.contains($0) }
    }

    func ownedCarKinds() -> [Int] {
        ownedCars.sorted()
    }

    @discardableResult
    mutating func addCash(_ amount: Int) -> Int {
        guard amount > 0 else { return 0 }
        let room = EconomyWorld.maxBalance - cash
        let applied = min(amount, room)
        guard applied > 0 else { return 0 }
        cash += applied
        totalEarned = min(EconomyWorld.maxBalance, totalEarned + applied)
        return applied
    }

    /// Takes money for a purchase: cash first, then bank. Returns false and
    /// changes nothing when cash plus bank cannot cover the price.
    @discardableResult
    mutating func debit(_ amount: Int) -> Bool {
        guard amount >= 0 else { return false }
        guard amount > 0 else { return true }
        guard totalFunds >= amount else { return false }
        if cash >= amount {
            cash -= amount
        } else {
            let fromBank = amount - cash
            cash = 0
            bank -= fromBank
        }
        totalSpent = min(EconomyWorld.maxBalance, totalSpent + amount)
        return true
    }

    @discardableResult
    mutating func deposit(_ amount: Int) -> Bool {
        guard amount > 0, amount <= cash else { return false }
        cash -= amount
        bank = min(EconomyWorld.maxBalance, bank + amount)
        return true
    }

    @discardableResult
    mutating func withdraw(_ amount: Int) -> Bool {
        guard amount > 0, amount <= bank else { return false }
        bank -= amount
        cash = min(EconomyWorld.maxBalance, cash + amount)
        return true
    }

    /// Busted: all cash on hand is lost; the bank balance is safe.
    @discardableResult
    mutating func registerBust() -> Int {
        let lost = cash
        cash = 0
        busts += 1
        return lost
    }

    mutating func buyOutfit(_ id: String) -> PurchaseOutcome {
        guard let outfit = OutfitCatalog.outfit(id: id) else { return .unknownItem }
        if ownedOutfits.contains(id) { return .alreadyOwned }
        guard debit(outfit.price) else { return .notEnoughFunds }
        ownedOutfits.insert(id)
        equippedOutfit = id
        return .purchased(cost: outfit.price)
    }

    @discardableResult
    mutating func equipOutfit(_ id: String?) -> Bool {
        guard let id = id else {
            equippedOutfit = nil
            return true
        }
        guard ownedOutfits.contains(id) else { return false }
        equippedOutfit = id
        return true
    }

    mutating func buyCar(_ kind: CarKind) -> PurchaseOutcome {
        guard let sale = GarageCatalog.sale(for: kind) else { return .unknownItem }
        if ownedCars.contains(kind.rawValue) { return .alreadyOwned }
        guard debit(sale.price) else { return .notEnoughFunds }
        ownedCars.insert(kind.rawValue)
        if ownsGarageSlot && !storedCars.contains(kind.rawValue) {
            storedCars.append(kind.rawValue)
        }
        return .purchased(cost: sale.price)
    }

    mutating func payRepair() -> PurchaseOutcome {
        guard debit(GarageCatalog.repairCost) else { return .notEnoughFunds }
        return .purchased(cost: GarageCatalog.repairCost)
    }

    mutating func buyPryBar() -> PurchaseOutcome {
        if hasPryBar { return .alreadyOwned }
        guard debit(HardwareCatalog.pryBarPrice) else { return .notEnoughFunds }
        hasPryBar = true
        return .purchased(cost: HardwareCatalog.pryBarPrice)
    }

    @discardableResult
    mutating func recordRobbery() -> Int {
        let take = addCash(robberyTake)
        robberies += 1
        return take
    }

    @discardableResult
    mutating func completeMission(reward: Int) -> Int {
        completedMissions += 1
        return addCash(max(reward, 0))
    }

    mutating func failMission() {
        failedMissions += 1
    }

    // MARK: - M13 weapons, ammo and hospital fees

    var equippedWeapon: WeaponID { loadout.equipped }

    func ownsWeapon(_ id: WeaponID) -> Bool { loadout.owns(id) }

    mutating func buyWeapon(_ id: WeaponID) -> WeaponPurchaseResult {
        guard id.isFirearm else { return .unknownItem }
        if loadout.owns(id) { return .alreadyOwned }
        let def = WeaponCatalog.definition(for: id)
        guard debit(def.price) else { return .notEnoughFunds }
        loadout.grant(id)
        return .purchased(cost: def.price)
    }

    mutating func buyWeaponAmmo(_ id: WeaponID) -> WeaponPurchaseResult {
        guard id.isFirearm else { return .unknownItem }
        guard loadout.owns(id) else { return .notOwned }
        let def = WeaponCatalog.definition(for: id)
        if loadout.reserve(for: id) >= def.maxReserve { return .ammoFull }
        guard debit(def.ammoBoxPrice) else { return .notEnoughFunds }
        let added = loadout.addAmmoBox(for: id)
        if added == 0 { return .ammoFull }
        return .purchased(cost: def.ammoBoxPrice)
    }

    @discardableResult
    mutating func equipWeapon(_ id: WeaponID) -> Bool {
        loadout.equip(id)
    }

    @discardableResult
    mutating func fireWeapon(aiming: Bool, state: inout WeaponFireState) -> WeaponShot? {
        WeaponRules.fire(loadout: &loadout, state: &state, aiming: aiming)
    }

    @discardableResult
    mutating func startWeaponReload(state: inout WeaponFireState) -> Bool {
        WeaponRules.startReload(loadout: &loadout, state: &state)
    }

    /// Returns true when a reload just completed and the save should persist.
    @discardableResult
    mutating func updateWeaponFire(state: inout WeaponFireState, deltaTime: Float) -> Bool {
        WeaponRules.update(state: &state, loadout: &loadout, equipped: loadout.equipped, deltaTime: deltaTime)
    }

    /// Hospital fee on a wasted respawn without a safehouse. Returns cash taken.
    @discardableResult
    mutating func chargeHospitalFee(_ amount: Int) -> Int {
        let fee = min(max(amount, 0), cash)
        guard fee > 0 else { return 0 }
        cash -= fee
        totalSpent = min(EconomyWorld.maxBalance, totalSpent + fee)
        return fee
    }
}
