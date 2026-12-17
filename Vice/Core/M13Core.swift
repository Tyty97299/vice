import Foundation
import simd

// M13 combat and consequences: weapons, ammo, recoil, melee, hit reactions,
// police return fire and cover, health/wanted rules and pooled combat effects.
// Pure Swift so the self-test can drive every rule without Metal or UIKit.

enum M13Version {
    static let marketing = M29Version.marketing
    static let build = String(M29Version.build)
    static let buildNumber = M29Version.build
    static let label = M29Version.label
    static let settingsLabel = M29Version.settingsLabel
    static let releaseTag = M29Version.tag
    static let ipaName = M29Version.ipaName
}

// MARK: - Weapons

enum WeaponID: String, CaseIterable, Codable, Equatable {
    case fists
    case pistol
    case shotgun

    var title: String {
        switch self {
        case .fists: return "FISTS"
        case .pistol: return "PISTOL"
        case .shotgun: return "SHOTGUN"
        }
    }

    var isFirearm: Bool { self != .fists }
}

struct WeaponDefinition: Equatable {
    let id: WeaponID
    let name: String
    let price: Int
    let magazineSize: Int
    let maxReserve: Int
    let ammoBoxPrice: Int
    let ammoBoxAmount: Int
    let damage: Float
    let headMultiplier: Float
    let limbMultiplier: Float
    let fireInterval: Float
    let reloadTime: Float
    let pellets: Int
    let hipSpreadDegrees: Float
    let aimSpreadDegrees: Float
    let recoilPitchDegrees: Float
    let recoilYawDegrees: Float
    let recoilRecoveryPerSecond: Float
    let range: Float
    let falloffStart: Float
    let falloffEnd: Float
    let aimAssistDegrees: Float
    let aimAssistRange: Float
    let noiseRadius: Float
}

enum WeaponCatalog {
    static let fists = WeaponDefinition(
        id: .fists, name: "Fists", price: 0, magazineSize: 0, maxReserve: 0,
        ammoBoxPrice: 0, ammoBoxAmount: 0, damage: 12, headMultiplier: 1.0,
        limbMultiplier: 0.8, fireInterval: 0.42, reloadTime: 0, pellets: 1,
        hipSpreadDegrees: 0, aimSpreadDegrees: 0, recoilPitchDegrees: 0,
        recoilYawDegrees: 0, recoilRecoveryPerSecond: 0, range: 2.0,
        falloffStart: 1.2, falloffEnd: 2.2, aimAssistDegrees: 0,
        aimAssistRange: 0, noiseRadius: 0
    )

    static let pistol = WeaponDefinition(
        id: .pistol, name: "Harbor 9 mm", price: 600, magazineSize: 12,
        maxReserve: 96, ammoBoxPrice: 60, ammoBoxAmount: 24, damage: 34,
        headMultiplier: 2.2, limbMultiplier: 0.75, fireInterval: 0.26,
        reloadTime: 1.25, pellets: 1, hipSpreadDegrees: 2.6,
        aimSpreadDegrees: 0.55, recoilPitchDegrees: 2.6,
        recoilYawDegrees: 0.7, recoilRecoveryPerSecond: 16.0, range: 55.0,
        falloffStart: 20.0, falloffEnd: 55.0, aimAssistDegrees: 7.0,
        aimAssistRange: 30.0, noiseRadius: 45.0
    )

    static let shotgun = WeaponDefinition(
        id: .shotgun, name: "Palms Pump 12", price: 1400, magazineSize: 6,
        maxReserve: 48, ammoBoxPrice: 120, ammoBoxAmount: 12, damage: 13,
        headMultiplier: 1.6, limbMultiplier: 0.7, fireInterval: 0.82,
        reloadTime: 1.8, pellets: 8, hipSpreadDegrees: 6.2,
        aimSpreadDegrees: 3.4, recoilPitchDegrees: 6.8,
        recoilYawDegrees: 1.6, recoilRecoveryPerSecond: 12.0, range: 26.0,
        falloffStart: 6.0, falloffEnd: 24.0, aimAssistDegrees: 5.0,
        aimAssistRange: 18.0, noiseRadius: 65.0
    )

    static let all: [WeaponDefinition] = [fists, pistol, shotgun]
    static let forSale: [WeaponDefinition] = [pistol, shotgun]

    static func definition(for id: WeaponID) -> WeaponDefinition {
        switch id {
        case .fists: return fists
        case .pistol: return pistol
        case .shotgun: return shotgun
        }
    }
}

enum WeaponPurchaseResult: Equatable {
    case purchased(cost: Int)
    case alreadyOwned
    case notEnoughFunds
    case notOwned
    case ammoFull
    case unknownItem
}

struct WeaponLoadout: Codable, Equatable {
    var ownsPistol: Bool = false
    var ownsShotgun: Bool = false
    var pistolMag: Int = 0
    var pistolReserve: Int = 0
    var shotgunMag: Int = 0
    var shotgunReserve: Int = 0
    var equippedRaw: String = WeaponID.fists.rawValue

    static let empty = WeaponLoadout()

    var equipped: WeaponID {
        guard let id = WeaponID(rawValue: equippedRaw), owns(id) else { return .fists }
        return id
    }

    func owns(_ id: WeaponID) -> Bool {
        switch id {
        case .fists: return true
        case .pistol: return ownsPistol
        case .shotgun: return ownsShotgun
        }
    }

    func magazine(for id: WeaponID) -> Int {
        switch id {
        case .fists: return 0
        case .pistol: return pistolMag
        case .shotgun: return shotgunMag
        }
    }

    func reserve(for id: WeaponID) -> Int {
        switch id {
        case .fists: return 0
        case .pistol: return pistolReserve
        case .shotgun: return shotgunReserve
        }
    }

    func ammoText(for id: WeaponID) -> String {
        switch id {
        case .fists: return "∞"
        case .pistol: return "\(pistolMag) / \(pistolReserve)"
        case .shotgun: return "\(shotgunMag) / \(shotgunReserve)"
        }
    }

    @discardableResult
    mutating func equip(_ id: WeaponID) -> Bool {
        guard owns(id) else { return false }
        equippedRaw = id.rawValue
        return true
    }

    /// Grants a bought weapon with one full magazine and selects it.
    mutating func grant(_ id: WeaponID) {
        switch id {
        case .fists: break
        case .pistol:
            if !ownsPistol { pistolMag = WeaponCatalog.pistol.magazineSize }
            ownsPistol = true
        case .shotgun:
            if !ownsShotgun { shotgunMag = WeaponCatalog.shotgun.magazineSize }
            ownsShotgun = true
        }
        equippedRaw = id.rawValue
    }

    /// Adds one ammo box to the reserve. Returns how many rounds were added.
    @discardableResult
    mutating func addAmmoBox(for id: WeaponID) -> Int {
        let def = WeaponCatalog.definition(for: id)
        guard owns(id), def.ammoBoxAmount > 0 else { return 0 }
        switch id {
        case .fists: return 0
        case .pistol:
            let room = max(0, def.maxReserve - pistolReserve)
            let added = min(room, def.ammoBoxAmount)
            pistolReserve += added
            return added
        case .shotgun:
            let room = max(0, def.maxReserve - shotgunReserve)
            let added = min(room, def.ammoBoxAmount)
            shotgunReserve += added
            return added
        }
    }

    @discardableResult
    mutating func consumeRound(_ id: WeaponID) -> Bool {
        guard owns(id), id.isFirearm else { return false }
        switch id {
        case .fists: return false
        case .pistol:
            guard pistolMag > 0 else { return false }
            pistolMag -= 1
            return true
        case .shotgun:
            guard shotgunMag > 0 else { return false }
            shotgunMag -= 1
            return true
        }
    }

    @discardableResult
    mutating func completeReload(_ id: WeaponID) -> Int {
        let def = WeaponCatalog.definition(for: id)
        guard owns(id), id.isFirearm else { return 0 }
        switch id {
        case .fists: return 0
        case .pistol:
            let take = min(max(0, def.magazineSize - pistolMag), pistolReserve)
            pistolMag += take
            pistolReserve -= take
            return take
        case .shotgun:
            let take = min(max(0, def.magazineSize - shotgunMag), shotgunReserve)
            shotgunMag += take
            shotgunReserve -= take
            return take
        }
    }

    mutating func sanitize() {
        let pistol = WeaponCatalog.pistol
        let shotgun = WeaponCatalog.shotgun
        pistolMag = min(max(pistolMag, 0), pistol.magazineSize)
        pistolReserve = min(max(pistolReserve, 0), pistol.maxReserve)
        shotgunMag = min(max(shotgunMag, 0), shotgun.magazineSize)
        shotgunReserve = min(max(shotgunReserve, 0), shotgun.maxReserve)
        if !ownsPistol { pistolMag = 0; pistolReserve = 0 }
        if !ownsShotgun { shotgunMag = 0; shotgunReserve = 0 }
        if let id = WeaponID(rawValue: equippedRaw), owns(id) {
            equippedRaw = id.rawValue
        } else {
            equippedRaw = WeaponID.fists.rawValue
        }
    }
}

struct WeaponShot: Equatable {
    let weapon: WeaponID
    let pellets: Int
    let spreadDegrees: Float
    let recoilKick: Float
    let serial: Int
}

struct WeaponFireState: Equatable {
    var cooldown: Float = 0.0
    var reloadTimer: Float = 0.0
    var reloadWeaponRaw: String? = nil
    var recoilPitch: Float = 0.0
    var recoilYaw: Float = 0.0
    var bloom: Float = 0.0
    var aimHeld: Bool = false
    var shotSerial: Int = 0

    var isReloading: Bool { reloadTimer > 0.0 }
    var reloadWeapon: WeaponID? { reloadWeaponRaw.flatMap { WeaponID(rawValue: $0) } }

    /// M17: getting into or out of a car cancels an in-progress reload so the
    /// reload timer and view-model reload blend cannot stick across the switch.
    mutating func cancelReload() {
        reloadTimer = 0.0
        reloadWeaponRaw = nil
    }
}

enum WeaponRules {
    static let petalBloomPerShot: Float = 0.45
    static let maxBloom: Float = 2.6

    static func spreadDegrees(weapon: WeaponDefinition, aiming: Bool, state: WeaponFireState) -> Float {
        let base = aiming ? weapon.aimSpreadDegrees : weapon.hipSpreadDegrees
        return max(0.0, base + state.bloom)
    }

    static func update(
        state: inout WeaponFireState,
        loadout: inout WeaponLoadout,
        equipped: WeaponID,
        deltaTime: Float
    ) -> Bool {
        let dt = deltaTime.isFinite ? max(deltaTime, 0.0) : 0.0
        let def = WeaponCatalog.definition(for: equipped)
        var reloadFinished = false
        state.cooldown = max(0.0, state.cooldown - dt)
        if state.reloadTimer > 0.0 {
            state.reloadTimer = max(0.0, state.reloadTimer - dt)
            if state.reloadTimer <= 0.0 {
                if let id = state.reloadWeapon {
                    _ = loadout.completeReload(id)
                    reloadFinished = true
                }
                state.reloadWeaponRaw = nil
            }
        }
        if state.recoilPitch > 0.0 {
            state.recoilPitch = max(0.0, state.recoilPitch - def.recoilRecoveryPerSecond * dt)
        }
        if abs(state.recoilYaw) > 0.0001 {
            let step = def.recoilRecoveryPerSecond * 0.65 * dt
            state.recoilYaw = abs(state.recoilYaw) <= step ? 0.0 : state.recoilYaw - (state.recoilYaw > 0 ? step : -step)
        }
        if state.bloom > 0.0 {
            state.bloom = max(0.0, state.bloom - def.recoilRecoveryPerSecond * 0.14 * dt)
        }
        return reloadFinished
    }

    static func canFire(loadout: WeaponLoadout, state: WeaponFireState) -> Bool {
        let id = loadout.equipped
        guard id.isFirearm, loadout.owns(id) else { return false }
        return state.cooldown <= 0.0 && state.reloadTimer <= 0.0 && loadout.magazine(for: id) > 0
    }

    @discardableResult
    static func fire(
        loadout: inout WeaponLoadout,
        state: inout WeaponFireState,
        aiming: Bool
    ) -> WeaponShot? {
        let id = loadout.equipped
        guard id.isFirearm else { return nil }
        let def = WeaponCatalog.definition(for: id)
        guard canFire(loadout: loadout, state: state) else { return nil }
        guard loadout.consumeRound(id) else { return nil }
        let spread = spreadDegrees(weapon: def, aiming: aiming, state: state)
        state.shotSerial &+= 1
        let yawSign: Float = (state.shotSerial % 2 == 0) ? 1.0 : -1.0
        state.cooldown = def.fireInterval
        state.recoilPitch = min(14.0, state.recoilPitch + def.recoilPitchDegrees)
        state.recoilYaw = min(max(state.recoilYaw + def.recoilYawDegrees * yawSign, -4.0), 4.0)
        state.bloom = min(maxBloom, state.bloom + petalBloomPerShot * (aiming ? 0.7 : 1.0))
        return WeaponShot(
            weapon: id, pellets: def.pellets, spreadDegrees: spread,
            recoilKick: def.recoilPitchDegrees, serial: state.shotSerial
        )
    }

    @discardableResult
    static func startReload(loadout: inout WeaponLoadout, state: inout WeaponFireState) -> Bool {
        let id = loadout.equipped
        guard id.isFirearm, loadout.owns(id), state.reloadTimer <= 0.0 else { return false }
        let def = WeaponCatalog.definition(for: id)
        guard loadout.magazine(for: id) < def.magazineSize, loadout.reserve(for: id) > 0 else { return false }
        state.reloadTimer = def.reloadTime
        state.reloadWeaponRaw = id.rawValue
        return true
    }

    static func zoneMultiplier(weapon: WeaponDefinition, zone: HitZone) -> Float {
        switch zone {
        case .head: return weapon.headMultiplier
        case .torso: return 1.0
        case .limb: return weapon.limbMultiplier
        }
    }

    static func falloff(weapon: WeaponDefinition, distance: Float) -> Float {
        let d = distance.isFinite ? max(distance, 0.0) : 0.0
        if d <= weapon.falloffStart { return 1.0 }
        if d >= weapon.falloffEnd { return 0.35 }
        let span = max(weapon.falloffEnd - weapon.falloffStart, 0.001)
        let t = (d - weapon.falloffStart) / span
        return 1.0 - 0.65 * t
    }

    /// Damage of one pellet or bullet at a distance and hit zone.
    static func damage(weapon: WeaponDefinition, zone: HitZone, distance: Float) -> Float {
        guard weapon.id.isFirearm else { return 0.0 }
        return max(0.0, weapon.damage * zoneMultiplier(weapon: weapon, zone: zone) * falloff(weapon: weapon, distance: distance))
    }

    /// Target index inside the aim-assist cone nearest to the current facing.
    static func aimAssistIndex(
        playerPosition: SIMD2<Float>,
        yaw: Float,
        targets: [SIMD2<Float>],
        weapon: WeaponDefinition
    ) -> Int? {
        guard weapon.aimAssistDegrees > 0.0, weapon.aimAssistRange > 0.0 else { return nil }
        let forward = SIMD2<Float>(sinf(yaw), cosf(yaw))
        let cosLimit = cosf(weapon.aimAssistDegrees * Float.pi / 180.0)
        var bestIndex: Int? = nil
        var bestCos: Float = cosLimit
        for (index, target) in targets.enumerated() {
            let delta = target - playerPosition
            let dist = simd_length(delta)
            guard dist > 0.2, dist <= weapon.aimAssistRange else { continue }
            let dot = simd_dot(delta / dist, forward)
            if dot >= bestCos {
                bestCos = dot
                bestIndex = index
            }
        }
        return bestIndex
    }
}

// MARK: - Hit zones, reactions and melee

enum HitZone: String, CaseIterable, Equatable {
    case head
    case torso
    case limb
}

enum DamageSource: String, Equatable {
    case punch
    case heavyPunch
    case pistol
    case shotgun
    case policeShot
}

enum HitReactionKind: String, Equatable {
    case none
    case flinch
    case stagger
    case knockdown
    case getUp
}

struct HitReactionState: Equatable {
    private(set) var kind: HitReactionKind = .none
    private(set) var timer: Float = 0.0
    private(set) var serial: Int = 0

    var isDown: Bool { kind == .knockdown }
    var isIncapacitated: Bool { kind != .none }

    mutating func apply(_ reaction: HitReactionKind) {
        guard reaction != .none else { return }
        if kind == .knockdown && timer > 0.2 && reaction != .knockdown {
            return
        }
        kind = reaction
        timer = HitReactionState.duration(for: reaction)
        serial &+= 1
    }

    /// Advances the reaction timer. Knockdown flows into get-up, then idle.
    mutating func update(deltaTime: Float) {
        let dt = deltaTime.isFinite ? max(deltaTime, 0.0) : 0.0
        guard kind != .none else { return }
        timer -= dt
        while timer <= 0.0 && kind != .none {
            switch kind {
            case .knockdown:
                let overflow = -timer
                kind = .getUp
                timer = HitReactionState.duration(for: .getUp) - overflow
            case .getUp, .flinch, .stagger:
                kind = .none
                timer = 0.0
            case .none:
                timer = 0.0
            }
        }
    }

    static func duration(for kind: HitReactionKind) -> Float {
        switch kind {
        case .none: return 0.0
        case .flinch: return 0.28
        case .stagger: return 0.55
        case .knockdown: return 1.40
        case .getUp: return 0.70
        }
    }
}

enum HitReactionRules {
    static let flinchThreshold: Float = 18.0
    static let knockdownThreshold: Float = 30.0

    static func reaction(for damage: Float, source: DamageSource, isCop: Bool) -> HitReactionKind {
        let amount = damage.isFinite ? max(damage, 0.0) : 0.0
        switch source {
        case .heavyPunch: return .knockdown
        case .punch:
            return amount >= 20.0 ? .stagger : .flinch
        case .shotgun:
            return isCop ? .stagger : .knockdown
        case .pistol, .policeShot:
            return amount >= knockdownThreshold ? .knockdown : .stagger
        }
    }

    static func zoneFor(aimHeight: Float, targetHeight: Float) -> HitZone {
        let h = targetHeight.isFinite && targetHeight > 0.5 ? targetHeight : 1.8
        let y = aimHeight.isFinite ? aimHeight : 1.0
        let ratio = y / h
        if ratio >= 0.80 { return .head }
        if ratio <= 0.42 { return .limb }
        return .torso
    }
}

enum MeleeMove: String, CaseIterable, Equatable {
    case punch
    case heavy
    case dodge
}

struct MeleeMoveSpec: Equatable {
    let move: MeleeMove
    let contactTime: Float
    let duration: Float
    let damage: Float
    let staminaCost: Float
    let cooldown: Float
    let range: Float
    let coneDegrees: Float
}

enum MeleeCatalog {
    static let maxStamina: Float = 100.0
    static let staminaRegenPerSecond: Float = 24.0
    static let staminaRegenDelay: Float = 0.85
    static let maxCombo: Int = 3
    static let comboWindow: Float = 0.75
    static let comboDamageBonus: Float = 0.15
    static let dodgeInvulnerableTime: Float = 0.32

    static let punch = MeleeMoveSpec(
        move: .punch, contactTime: 0.10, duration: 0.34, damage: 12,
        staminaCost: 10, cooldown: 0.26, range: 2.0, coneDegrees: 65
    )
    static let heavy = MeleeMoveSpec(
        move: .heavy, contactTime: 0.24, duration: 0.62, damage: 38,
        staminaCost: 26, cooldown: 0.55, range: 2.15, coneDegrees: 55
    )
    static let dodge = MeleeMoveSpec(
        move: .dodge, contactTime: 0.02, duration: 0.38, damage: 0,
        staminaCost: 16, cooldown: 0.70, range: 0, coneDegrees: 0
    )

    static func spec(for move: MeleeMove) -> MeleeMoveSpec {
        switch move {
        case .punch: return punch
        case .heavy: return heavy
        case .dodge: return dodge
        }
    }
}

struct MeleeContact: Equatable {
    let move: MeleeMove
    let damage: Float
    let range: Float
    let coneDegrees: Float
    let comboStep: Int
}

struct MeleeState: Equatable {
    var stamina: Float = MeleeCatalog.maxStamina
    var cooldown: Float = 0.0
    var comboStep: Int = 0
    var comboTimer: Float = 0.0
    var dodgeTimer: Float = 0.0
    var dodgeCooldown: Float = 0.0
    var activeMove: MeleeMove? = nil
    var moveTimer: Float = 0.0
    var didContact: Bool = false
    var serial: Int = 0
    private var staminaDelay: Float = 0.0

    var isInvulnerable: Bool { dodgeTimer > 0.0 }
    var isBusy: Bool { activeMove != nil }

    @discardableResult
    mutating func start(_ move: MeleeMove) -> Bool {
        let spec = MeleeCatalog.spec(for: move)
        guard activeMove == nil, cooldown <= 0.0, stamina >= spec.staminaCost else { return false }
        if move == .dodge {
            guard dodgeCooldown <= 0.0 else { return false }
            dodgeTimer = MeleeCatalog.dodgeInvulnerableTime
            dodgeCooldown = spec.cooldown
            comboStep = 0
            comboTimer = 0.0
        } else if move == .punch {
            if comboTimer > 0.0 && comboStep > 0 {
                comboStep = min(MeleeCatalog.maxCombo, comboStep + 1)
            } else {
                comboStep = 1
            }
            comboTimer = 0.0
        } else {
            comboStep = 0
            comboTimer = 0.0
        }
        stamina = max(0.0, stamina - spec.staminaCost)
        cooldown = spec.cooldown
        activeMove = move
        moveTimer = 0.0
        didContact = false
        serial &+= 1
        staminaDelay = MeleeCatalog.staminaRegenDelay
        return true
    }

    /// Returns a contact at the exact contact frame, or nil.
    mutating func update(deltaTime: Float) -> MeleeContact? {
        let dt = deltaTime.isFinite ? min(max(deltaTime, 0.0), 0.1) : 0.0
        cooldown = max(0.0, cooldown - dt)
        dodgeCooldown = max(0.0, dodgeCooldown - dt)
        dodgeTimer = max(0.0, dodgeTimer - dt)
        if comboTimer > 0.0 {
            comboTimer = max(0.0, comboTimer - dt)
            if comboTimer <= 0.0 { comboStep = 0 }
        }
        if staminaDelay > 0.0 {
            staminaDelay = max(0.0, staminaDelay - dt)
        } else if stamina < MeleeCatalog.maxStamina {
            stamina = min(MeleeCatalog.maxStamina, stamina + MeleeCatalog.staminaRegenPerSecond * dt)
        }
        guard let move = activeMove else { return nil }
        let spec = MeleeCatalog.spec(for: move)
        moveTimer += dt
        var contact: MeleeContact? = nil
        if !didContact && moveTimer >= spec.contactTime {
            didContact = true
            if move != .dodge {
                let step = max(comboStep, 1)
                let bonus = 1.0 + MeleeCatalog.comboDamageBonus * Float(step - 1)
                contact = MeleeContact(
                    move: move, damage: spec.damage * bonus, range: spec.range,
                    coneDegrees: spec.coneDegrees, comboStep: step
                )
            }
        }
        if moveTimer >= spec.duration {
            activeMove = nil
            moveTimer = 0.0
            if move == .punch {
                comboTimer = MeleeCatalog.comboWindow
            } else if move == .heavy {
                comboStep = 0
                comboTimer = 0.0
            }
        }
        return contact
    }

    mutating func reset() {
        self = MeleeState()
    }
}

// MARK: - Geometry: walls, cars and cover

enum PoliceEngagementRules {
    static let minShootingStars = 4
    static let officerShotDamage: Float = 9.0
    static let officerShotInterval: Float = 0.95
    static let officerRange: Float = 30.0
    static let officerHitChance: Float = 0.46
    static let coverRadius: Float = 2.6

    static func shouldShoot(
        stars: Int,
        officerActive: Bool,
        officerDown: Bool,
        playerDown: Bool,
        insideInterior: Bool,
        distance: Float,
        hasLineOfSight: Bool,
        blockedByOwnCar: Bool,
        cooldownReady: Bool
    ) -> Bool {
        guard stars >= minShootingStars else { return false }
        guard officerActive, !officerDown, !playerDown, !insideInterior else { return false }
        guard cooldownReady, hasLineOfSight, !blockedByOwnCar else { return false }
        return distance.isFinite && distance <= officerRange && distance >= 1.2
    }

    /// 2D segment against an axis-aligned box.
    static func segmentBlocked(
        from a: SIMD2<Float>,
        to b: SIMD2<Float>,
        minX: Float, maxX: Float, minZ: Float, maxZ: Float
    ) -> Bool {
        let dx = b.x - a.x
        let dz = b.y - a.y
        var tMin: Float = 0.0
        var tMax: Float = 1.0
        func clip(_ origin: Float, _ direction: Float, _ lo: Float, _ hi: Float) -> Bool {
            if abs(direction) < 0.000001 {
                return origin >= lo && origin <= hi
            }
            var t1 = (lo - origin) / direction
            var t2 = (hi - origin) / direction
            if t1 > t2 { swap(&t1, &t2) }
            tMin = max(tMin, t1)
            tMax = min(tMax, t2)
            return tMin <= tMax
        }
        guard clip(a.x, dx, minX, maxX), clip(a.y, dz, minZ, maxZ) else { return false }
        return tMax >= 0.0 && tMin <= 1.0
    }

    /// True when a building blocks the shot. Building walls are solid.
    static func wallBlocks(from: SIMD2<Float>, to: SIMD2<Float>, world: CityCollisionWorld) -> Bool {
        let mid = (from + to) * 0.5
        let boxes = world.colliders(near: mid)
        for box in boxes {
            if segmentBlocked(
                from: from, to: to,
                minX: box.minX - 0.10, maxX: box.maxX + 0.10,
                minZ: box.minZ - 0.10, maxZ: box.maxZ + 0.10
            ) {
                return true
            }
        }
        return false
    }

    /// Oriented car body slab test in the car's local frame.
    static func carBlocks(
        from a: SIMD2<Float>,
        to b: SIMD2<Float>,
        carCenter: SIMD2<Float>,
        carYaw: Float,
        halfWidth: Float,
        halfLength: Float
    ) -> Bool {
        let forward = SIMD2<Float>(sinf(carYaw), cosf(carYaw))
        let right = SIMD2<Float>(cosf(carYaw), -sinf(carYaw))
        let relA = a - carCenter
        let relB = b - carCenter
        let localA = SIMD2<Float>(simd_dot(relA, right), simd_dot(relA, forward))
        let localB = SIMD2<Float>(simd_dot(relB, right), simd_dot(relB, forward))
        return segmentBlocked(
            from: localA, to: localB,
            minX: -halfWidth - 0.12, maxX: halfWidth + 0.12,
            minZ: -halfLength - 0.12, maxZ: halfLength + 0.12
        )
    }

    /// Cover spot on the far side of a police car from the player.
    static func coverPoint(player: SIMD2<Float>, unitPosition: SIMD2<Float>, sideSign: Float = 1.0) -> SIMD2<Float> {
        let away = unitPosition - player
        let len = simd_length(away)
        let dir = len > 0.01 ? away / len : SIMD2<Float>(0.0, 1.0)
        let right = SIMD2<Float>(dir.y, -dir.x)
        let side: Float = sideSign >= 0 ? 1.0 : -1.0
        return unitPosition + dir * 2.05 + right * (0.75 * side)
    }

    static func hasReachedCover(officer: SIMD2<Float>, cover: SIMD2<Float>, radius: Float = 0.85) -> Bool {
        simd_distance(officer, cover) <= radius
    }
}

struct PoliceShot: Equatable {
    let officerUnitID: Int
    let hit: Bool
    let damage: Float
    let origin: SIMD3<Float>
    let target: SIMD3<Float>
    let serial: Int
}

struct PoliceDispatchState: Equatable {
    static let minStars = 3
    static let callDuration: Float = 4.5
    static let callCooldown: Float = 26.0

    private(set) var isCalling: Bool = false
    private(set) var callTimer: Float = 0.0
    private(set) var cooldown: Float = 0.0
    private(set) var callsMade: Int = 0

    /// Starts a police phone call at 3+ stars. Returns true on the trigger frame.
    @discardableResult
    mutating func update(deltaTime: Float, stars: Int, playerDown: Bool, insideInterior: Bool) -> Bool {
        let dt = deltaTime.isFinite ? max(deltaTime, 0.0) : 0.0
        cooldown = max(0.0, cooldown - dt)
        if isCalling {
            callTimer = max(0.0, callTimer - dt)
            if callTimer <= 0.0 { isCalling = false }
            return false
        }
        guard stars >= PoliceDispatchState.minStars, !playerDown, !insideInterior, cooldown <= 0.0 else { return false }
        isCalling = true
        callTimer = PoliceDispatchState.callDuration
        cooldown = PoliceDispatchState.callCooldown
        callsMade += 1
        return true
    }

    static func message() -> String {
        "POLICE DISPATCH: Stop now. Units are moving to your location."
    }

    mutating func reset() {
        isCalling = false
        callTimer = 0.0
        cooldown = 0.0
    }
}

// MARK: - Car bullet damage

enum CarBulletPart: String, CaseIterable, Equatable {
    case glass
    case panel
    case tyre
    case lamp
    case engine
}

struct CarBulletResult: Equatable {
    let part: CarBulletPart
    let damageAdded: Float
    let glassShattered: Bool
    let tyrePunctured: Bool
    let lampBroken: Bool
    let wheelBit: UInt8
}

enum CarBulletRules {
    /// Which car part sits under a local hit point (car local: +z forward).
    static func part(forLocalPoint p: SIMD3<Float>, definition: CarDefinition) -> CarBulletPart {
        let halfLength = definition.halfLength
        let halfWidth = definition.halfWidth
        let wheelZ = definition.wheelbase * 0.5
        // Wheels: low near the axles.
        if abs(p.y - definition.wheelRadius) <= 0.26 &&
            abs(abs(p.z) - wheelZ) <= definition.wheelRadius + 0.28 &&
            abs(p.x) >= halfWidth * 0.55 {
            return .tyre
        }
        // Windshield / side glass band.
        if p.y >= definition.headlightY + 0.28 && p.y <= definition.headlightY + 1.05 &&
            abs(p.x) <= halfWidth * 0.92 &&
            abs(p.z) <= halfLength * (abs(p.x) > halfWidth * 0.62 ? 0.82 : 0.46) {
            return .glass
        }
        // Front lamps.
        if p.z >= halfLength * 0.72 && abs(p.x) >= halfWidth * 0.38 &&
            abs(p.x) <= halfWidth * 0.92 && abs(p.y - definition.headlightY) <= 0.20 {
            return .lamp
        }
        // Engine bay / panel.
        if p.z >= halfLength * 0.40 { return .engine }
        return .panel
    }

    static func resolve(
        part: CarBulletPart,
        definition: CarDefinition,
        state: inout VehicleDamageState,
        punctured: inout UInt8,
        lampBroken: inout Bool,
        seed: Int
    ) -> CarBulletResult {
        var added: Float = 0.0
        var wheelBit: UInt8 = 0
        switch part {
        case .glass:
            state.applyImpact(0.26, zone: .glass)
            added = 0.26
        case .panel:
            let amount: Float = (seed % 2 == 0) ? 0.07 : 0.09
            let zone: VehicleImpactZone = (seed % 3 == 0) ? .side : ((seed % 3 == 1) ? .rear : .front)
            state.applyImpact(amount, zone: zone)
            added = amount
        case .engine:
            state.applyImpact(0.12, zone: .engine)
            added = 0.12
        case .lamp:
            state.applyImpact(0.08, zone: .front)
            state.front = max(state.front, VehicleDamageState.frontCrushThreshold + 0.05)
            state.damage = max(state.damage, VehicleDamageState.dentsThreshold)
            added = 0.08
            lampBroken = true
        case .tyre:
            let wheel = seed % 4
            wheelBit = UInt8(1 << wheel)
            punctured |= wheelBit
            let zone: VehicleImpactZone = wheel < 2 ? .front : .rear
            state.applyImpact(0.06, zone: zone)
            added = 0.06
        }
        return CarBulletResult(
            part: part, damageAdded: added, glassShattered: state.glassShattered,
            tyrePunctured: part == .tyre, lampBroken: lampBroken, wheelBit: wheelBit
        )
    }

    /// Steering pull from a punctured tyre. Positive pulls right.
    static func steeringPull(puncturedTyres: UInt8) -> Float {
        guard puncturedTyres != 0 else { return 0.0 }
        let front = (puncturedTyres & 0b0011) != 0
        let rear = (puncturedTyres & 0b1100) != 0
        let base: Float = front ? 0.16 : 0.09
        let side: Float = (puncturedTyres & 0b0101) != 0 ? 1.0 : -1.0
        return base * side * (rear && front ? 1.25 : 1.0)
    }

    static func topSpeedScale(puncturedTyres: UInt8) -> Float {
        puncturedTyres == 0 ? 1.0 : (puncturedTyres & 0b0011) != 0 ? 0.78 : 0.86
    }
}

// MARK: - Health, hospital and lay-low rules

enum HealthRules {
    static let maxHealth: Float = PlayerDownRules.maxHealth
    static let regenDelay: Float = 6.0
    static let regenPerSecond: Float = 2.5
    static let dangerRadius: Float = 18.0

    static func regenerate(health: Float, timeSinceDamage: Float, inDanger: Bool, deltaTime: Float) -> Float {
        let current = health.isFinite ? min(max(health, 0.0), maxHealth) : 0.0
        guard current > 0.0, current < maxHealth, !inDanger else { return current }
        guard timeSinceDamage >= regenDelay else { return current }
        let dt = deltaTime.isFinite ? max(deltaTime, 0.0) : 0.0
        return min(maxHealth, current + regenPerSecond * dt)
    }
}

enum HospitalRules {
    static let feeFraction: Float = 0.10
    static let feeCap: Int = 500

    /// Wasted at the hospital costs a cash fee. A safehouse respawn is free.
    static func hospitalFee(cash: Int, ownsSafehouse: Bool, atSafehouse: Bool) -> Int {
        if atSafehouse || ownsSafehouse { return 0 }
        let safeCash = max(cash, 0)
        let raw = Int((Float(safeCash) * feeFraction).rounded())
        return min(max(raw, 0), min(feeCap, safeCash))
    }
}

enum LayLowRules {
    static let safehouseDecayMultiplier: Float = 1.7
    static let outfitBoostDuration: Float = 30.0
    static let outfitDecayMultiplier: Float = 1.5

    static func decayMultiplier(inOwnedSafehouse: Bool, outfitBoostActive: Bool) -> Float {
        var value: Float = 1.0
        if inOwnedSafehouse { value = max(value, safehouseDecayMultiplier) }
        if outfitBoostActive { value = max(value, outfitDecayMultiplier) }
        return value
    }
}

// MARK: - Drawn gun civilian reactions

enum CivilianGunReaction: String, CaseIterable, Equatable {
    case flee
    case handsUp
    case callPolice
}

enum GunReactionRules {
    static let radius: Float = 22.0

    static func reaction(seed: Int, distance: Float) -> CivilianGunReaction {
        let roll = abs((seed * 37 + 11) % 10)
        if roll < 3 { return .callPolice }
        if roll < 6 { return .handsUp }
        return .flee
    }

    static func shouldReact(distance: Float, isCop: Bool) -> Bool {
        !isCop && distance.isFinite && distance <= radius && distance >= 0.0
    }
}

// MARK: - Pooled combat effects

struct TracerEffect: Equatable {
    var start: SIMD3<Float>
    var end: SIMD3<Float>
    var age: Float
    var life: Float
}

struct MuzzleEffect: Equatable {
    var position: SIMD3<Float>
    var yaw: Float
    var age: Float
    var life: Float
    var scale: Float
}

struct ImpactEffect: Equatable {
    var position: SIMD3<Float>
    var kind: CombatImpactKind
    var age: Float
    var life: Float
}

enum CombatImpactKind: String, Equatable {
    case spark
    case metal
    case glass
    case dust
    case blood
}

struct CasingEffect: Equatable {
    var position: SIMD3<Float>
    var velocity: SIMD3<Float>
    var age: Float
    var life: Float
    var yaw: Float
}

/// Fixed-cap effect pool. Arrays reserve once and compact in place, so there
/// is no per-frame heap growth. Distant effects are culled.
struct CombatEffectPool: Equatable {
    static let maxTracers = 24
    static let maxMuzzles = 8
    static let maxImpacts = 48
    static let maxCasings = 32
    static let maxTotal = maxTracers + maxMuzzles + maxImpacts + maxCasings
    static let cullDistance: Float = 110.0

    private(set) var tracers: [TracerEffect] = []
    private(set) var muzzles: [MuzzleEffect] = []
    private(set) var impacts: [ImpactEffect] = []
    private(set) var casings: [CasingEffect] = []
    private(set) var replacedCount: Int = 0
    private(set) var culledCount: Int = 0
    private var tracerCursor = 0
    private var muzzleCursor = 0
    private var impactCursor = 0
    private var casingCursor = 0

    init() {
        tracers.reserveCapacity(CombatEffectPool.maxTracers)
        muzzles.reserveCapacity(CombatEffectPool.maxMuzzles)
        impacts.reserveCapacity(CombatEffectPool.maxImpacts)
        casings.reserveCapacity(CombatEffectPool.maxCasings)
    }

    var totalCount: Int { tracers.count + muzzles.count + impacts.count + casings.count }

    mutating func spawnMuzzle(position: SIMD3<Float>, yaw: Float, scale: Float = 1.0) {
        let effect = MuzzleEffect(position: position, yaw: yaw, age: 0.0, life: 0.055, scale: max(scale, 0.2))
        if muzzles.count < CombatEffectPool.maxMuzzles {
            muzzles.append(effect)
        } else {
            muzzles[muzzleCursor % CombatEffectPool.maxMuzzles] = effect
            muzzleCursor += 1
            replacedCount += 1
        }
    }

    mutating func spawnTracer(from: SIMD3<Float>, to: SIMD3<Float>) {
        let effect = TracerEffect(start: from, end: to, age: 0.0, life: 0.09)
        if tracers.count < CombatEffectPool.maxTracers {
            tracers.append(effect)
        } else {
            tracers[tracerCursor % CombatEffectPool.maxTracers] = effect
            tracerCursor += 1
            replacedCount += 1
        }
    }

    mutating func spawnImpact(position: SIMD3<Float>, kind: CombatImpactKind) {
        let life: Float
        switch kind {
        case .spark: life = 0.16
        case .metal: life = 0.22
        case .glass: life = 0.30
        case .dust: life = 0.42
        case .blood: life = 0.24
        }
        let effect = ImpactEffect(position: position, kind: kind, age: 0.0, life: life)
        if impacts.count < CombatEffectPool.maxImpacts {
            impacts.append(effect)
        } else {
            impacts[impactCursor % CombatEffectPool.maxImpacts] = effect
            impactCursor += 1
            replacedCount += 1
        }
    }

    mutating func spawnCasing(position: SIMD3<Float>, facingYaw: Float) {
        let right = SIMD3<Float>(cosf(facingYaw), 0.0, -sinf(facingYaw))
        let up = SIMD3<Float>(0.0, 2.2, 0.0)
        let effect = CasingEffect(
            position: position, velocity: right * 2.4 + up,
            age: 0.0, life: 1.2, yaw: facingYaw
        )
        if casings.count < CombatEffectPool.maxCasings {
            casings.append(effect)
        } else {
            casings[casingCursor % CombatEffectPool.maxCasings] = effect
            casingCursor += 1
            replacedCount += 1
        }
    }

    mutating func update(deltaTime: Float, focus: SIMD2<Float>, groundAt: ((Float, Float) -> Float)? = nil) {
        let dt = deltaTime.isFinite ? min(max(deltaTime, 0.0), 0.1) : 0.0
        let cullSq = CombatEffectPool.cullDistance * CombatEffectPool.cullDistance
        func far(_ p: SIMD3<Float>) -> Bool {
            let dx = p.x - focus.x
            let dz = p.z - focus.y
            return dx * dx + dz * dz > cullSq
        }
        // Tracers
        var write = 0
        for i in 0..<tracers.count {
            var t = tracers[i]
            t.age += dt
            if t.age < t.life && !far(t.end) {
                tracers[write] = t
                write += 1
            } else {
                culledCount += 1
            }
        }
        if write < tracers.count { tracers.removeLast(tracers.count - write) }
        // Muzzles
        write = 0
        for i in 0..<muzzles.count {
            var m = muzzles[i]
            m.age += dt
            if m.age < m.life && !far(m.position) {
                muzzles[write] = m
                write += 1
            } else {
                culledCount += 1
            }
        }
        if write < muzzles.count { muzzles.removeLast(muzzles.count - write) }
        // Impacts
        write = 0
        for i in 0..<impacts.count {
            var imp = impacts[i]
            imp.age += dt
            if imp.age < imp.life && !far(imp.position) {
                impacts[write] = imp
                write += 1
            } else {
                culledCount += 1
            }
        }
        if write < impacts.count { impacts.removeLast(impacts.count - write) }
        // Casings fall and bounce once on the ground.
        write = 0
        for i in 0..<casings.count {
            var c = casings[i]
            c.age += dt
            c.velocity.y -= 9.8 * dt
            c.position += c.velocity * dt
            let ground = groundAt?(c.position.x, c.position.z) ?? max(0.0, c.position.y - 0.02)
            if c.position.y <= ground + 0.025 {
                c.position.y = ground + 0.025
                c.velocity.y = abs(c.velocity.y) > 0.8 ? -c.velocity.y * 0.28 : 0.0
                c.velocity.x *= 0.55
                c.velocity.z *= 0.55
            }
            if c.age < c.life && !far(c.position) {
                casings[write] = c
                write += 1
            } else {
                culledCount += 1
            }
        }
        if write < casings.count { casings.removeLast(casings.count - write) }
    }

    mutating func clear() {
        tracers.removeAll(keepingCapacity: true)
        muzzles.removeAll(keepingCapacity: true)
        impacts.removeAll(keepingCapacity: true)
        casings.removeAll(keepingCapacity: true)
    }
}

/// Deterministic pellet spread helper for pistol and shotgun shots.
enum ShotSpreadRules {
    static func direction(yaw: Float, spreadDegrees: Float, pellet: Int, serial: Int) -> SIMD2<Float> {
        var angle = yaw
        if spreadDegrees > 0.0 {
            let seed = serial &* 73 &+ pellet &* 37 &+ 11
            let rx = Float(abs((seed * 29 + 7) % 200) - 100) / 100.0
            let ry = Float(abs((seed * 53 + 17) % 200) - 100) / 100.0
            let spread = spreadDegrees * Float.pi / 180.0
            angle += rx * spread
            _ = ry
        }
        return SIMD2<Float>(sinf(angle), cosf(angle))
    }
}
