import Foundation
import simd

// M6 six-star wanted system. Pure Swift so the self-test can drive crimes,
// police waves, roadblocks, spikes, the helicopter, foot arrests and cooldown
// without Metal. Rendering draws these states with shared M6 prototypes.

enum WantedCrime: String, CaseIterable, Hashable {
    case hitPedestrian
    case hitCar
    case stealCar
    case damageProperty
}

enum PoliceUnitRole: String {
    case patrol
    case interceptor
    case roadblock
}

struct PoliceComposition: Equatable {
    let patrol: Int
    let interceptors: Int
    let roadblocks: Int
    let helicopter: Bool
    let spikes: Int
    let boxing: Bool

    var vehicleCount: Int { patrol + interceptors + roadblocks }
    var pursuitCarCount: Int { patrol + interceptors }
}

struct PoliceUnit {
    var id: Int
    var role: PoliceUnitRole
    var kind: CarKind
    var state: VehicleState
    var active: Bool
    var siren: Bool
    var stuckTimer: Float
    var reverseTimer: Float
    var officerSpawned: Bool
}

struct PoliceOfficer {
    var unitID: Int
    var position: SIMD3<Float>
    var yaw: Float
    var animation: CharacterAnimationState
    var active: Bool
    var chaseTime: Float
    // M13 combat: health, hit reaction, return fire timer and cover state.
    var combatHealth: Float = 100.0
    var combatDead: Bool = false
    var combatReaction: HitReactionState = HitReactionState()
    var shootCooldown: Float = 0.0
    var inCover: Bool = false
}

struct PoliceOfficerHitOutcome: Equatable {
    let damage: Float
    let killed: Bool
    let reaction: HitReactionKind
    let position: SIMD2<Float>
}

struct SpikeStrip {
    var position: SIMD2<Float>
    var yaw: Float
    var active: Bool
    var triggered: Bool
}

struct PoliceHelicopter {
    var active: Bool = false
    var position: SIMD3<Float> = SIMD3<Float>(0.0, 24.0, 0.0)
    var yaw: Float = 0.0
    var rotorPhase: Float = 0.0
    var searchlightTarget: SIMD2<Float> = SIMD2<Float>(0.0, 0.0)
    var orbitAngle: Float = 0.0
    var bank: Float = 0.0
}

/// Player pose mirrored from the renderer for police targeting.
struct PolicePlayerContext {
    var position: SIMD2<Float>
    var forward: SIMD2<Float>
    var right: SIMD2<Float>
    var velocity: SIMD2<Float>
    var inCar: Bool
    var carSpeed: Float
    // M12 cooldown context. Defaults keep older callers on the 4 s base pace.
    var offRoad: Bool = false
    var insideBuilding: Bool = false
    var interiorSeen: Bool = false
    // M13: down players are not shot at, and lay-low hideouts cool stars faster.
    var isDown: Bool = false
    var layLowMultiplier: Float = 1.0
}

struct PoliceWorld {
    static let maxStars = 6
    static let cooldownPerStar: Float = 4.0
    static let sightRange: Float = 65.0
    static let officerSightRange: Float = 52.0
    static let helicopterSightRange: Float = 85.0
    static let patrolSpeed: Float = 13.5
    static let interceptorSpeed: Float = 19.5
    static let helicopterSpeed: Float = 15.0
    static let maxOfficers = 4
    static let arrestRange: Float = 1.45
    static let spikeHalfWidth: Float = 5.4
    static let spikeHalfDepth: Float = 0.95

    private(set) var stars: Int = 0
    private(set) var units: [PoliceUnit] = []
    private(set) var officers: [PoliceOfficer] = []
    private(set) var spikes: [SpikeStrip] = []
    private(set) var helicopter = PoliceHelicopter()
    private(set) var hiddenTimer: Float = 0.0
    private(set) var simulationTime: Float = 0.0
    private(set) var arrestCount: Int = 0
    private(set) var arrestFlash: Float = 0.0
    private(set) var totalCrimesReported: Int = 0
    private(set) var cooldownDropCount: Int = 0
    // M13 violence response, return fire and backup.
    private(set) var killHeatTimer: Float = 0.0
    private(set) var killCount: Int = 0
    // M15 slower wanted level: banked heat, star cooldown and faster decay.
    private(set) var heatScore: Float = 0.0
    private(set) var m15RulesActive: Bool = false
    private(set) var starGainCooldown: Float = 0.0
    private(set) var m15HiddenTimer: Float = 0.0
    private(set) var m15StarGains: Int = 0
    private(set) var m15StarLosses: Int = 0
    private var m15CrimeCooldowns: [M15WantedCrime: Float] = [:]
    // M29 direct star gain cooldowns.
    private var m29CrimeCooldowns: [M15WantedCrime: Float] = [:]
    private(set) var shotsFired: Int = 0
    private(set) var backupCalls: Int = 0
    private(set) var recentShots: [PoliceShot] = []

    private var crimeCooldowns: [WantedCrime: Float] = [:]
    private var nextUnitID: Int = 1
    private var spawnSalt: Int = 0
    private var shotSerial: Int = 0
    private var backupTimer: Float = 0.0

    init() {
        recentShots.reserveCapacity(PoliceWorld.maxOfficers * 2)
    }

    // MARK: - Composition and rules

    static func desiredComposition(for stars: Int) -> PoliceComposition {
        let s = min(max(stars, 0), maxStars)
        switch s {
        case 0:
            return PoliceComposition(patrol: 0, interceptors: 0, roadblocks: 0, helicopter: false, spikes: 0, boxing: false)
        case 1:
            return PoliceComposition(patrol: 1, interceptors: 0, roadblocks: 0, helicopter: false, spikes: 0, boxing: false)
        case 2:
            return PoliceComposition(patrol: 2, interceptors: 0, roadblocks: 0, helicopter: false, spikes: 0, boxing: false)
        case 3:
            // Roadblocks arrive at three stars.
            return PoliceComposition(patrol: 2, interceptors: 0, roadblocks: 1, helicopter: false, spikes: 0, boxing: false)
        case 4:
            // Spike strips and boxing cars arrive at four stars.
            return PoliceComposition(patrol: 2, interceptors: 1, roadblocks: 1, helicopter: false, spikes: 1, boxing: true)
        case 5:
            // The helicopter joins at five stars.
            return PoliceComposition(patrol: 2, interceptors: 1, roadblocks: 1, helicopter: true, spikes: 2, boxing: true)
        default:
            // Six stars: hard pursuit with multiple cars, roadblocks,
            // spikes and the chopper.
            return PoliceComposition(patrol: 2, interceptors: 2, roadblocks: 2, helicopter: true, spikes: 3, boxing: true)
        }
    }

    static func definition(for role: PoliceUnitRole) -> CarDefinition {
        switch role {
        case .interceptor: return CarCatalog.coupe
        case .patrol, .roadblock: return CarCatalog.sedan
        }
    }

    static func vehicleKind(for role: PoliceUnitRole) -> CarKind {
        switch role {
        case .interceptor: return .coupe
        case .patrol, .roadblock: return .sedan
        }
    }

    static func chaseSpeed(for role: PoliceUnitRole) -> Float {
        switch role {
        case .interceptor: return interceptorSpeed
        case .patrol: return patrolSpeed
        case .roadblock: return 0.0
        }
    }

    /// Decides whether a forward collision is a car hit or property damage.
    static func crimeForImpact(
        previousCollided: Bool,
        currentCollided: Bool,
        speedBefore: Float,
        hitOtherCar: Bool
    ) -> WantedCrime? {
        let speed = speedBefore.isFinite ? abs(speedBefore) : 0.0
        if hitOtherCar && speed > 1.8 { return .hitCar }
        if !previousCollided && currentCollided && speed > 2.2 { return .damageProperty }
        return nil
    }

    // MARK: - Crimes and wanted level

    /// Adds one star for a crime. Repeated reports of the same kind inside the
    /// short cooldown are ignored so one crash cannot fill the meter.
    @discardableResult
    mutating func reportCrime(_ crime: WantedCrime) -> Bool {
        if let remaining = crimeCooldowns[crime], remaining > 0.0 {
            return false
        }
        crimeCooldowns[crime] = crime == .stealCar ? 1.5 : 0.8
        totalCrimesReported += 1
        if stars < PoliceWorld.maxStars {
            stars += 1
        }
        hiddenTimer = 0.0
        return true
    }

    var crimeCooldownValues: [Float] {
        WantedCrime.allCases.map { max(0.0, crimeCooldowns[$0] ?? 0.0) }
    }

    /// M7 convenience store robbery: always raises the heat by two stars (at
    /// least two stars total) and does not use the per-crime cooldown.
    @discardableResult
    mutating func reportRobbery() -> Bool {
        let next = min(PoliceWorld.maxStars, max(stars + RobberyRules.wantedStars, RobberyRules.wantedStars))
        let raised = next > stars
        stars = next
        hiddenTimer = 0.0
        if raised {
            totalCrimesReported += 1
        }
        return raised
    }

    /// M12 bounty call: the target calls the police and adds one star.
    @discardableResult
    mutating func reportBountyCall() -> Bool {
        guard stars < PoliceWorld.maxStars else { return false }
        stars += 1
        hiddenTimer = 0.0
        totalCrimesReported += 1
        return true
    }

    /// M17: clears transient encounter state after a respawn or save reset,
    /// including stale officer shots and the lingering BUSTED alert flash.
    mutating func endEncounter() {
        recentShots.removeAll(keepingCapacity: true)
        arrestFlash = 0.0
        crimeCooldowns.removeAll(keepingCapacity: true)
        m15CrimeCooldowns.removeAll(keepingCapacity: true)
        m29CrimeCooldowns.removeAll(keepingCapacity: true)
        backupTimer = 0.0
        killHeatTimer = 0.0
        hiddenTimer = 0.0
        m15HiddenTimer = 0.0
    }

    /// Drops every star and police unit at once. Used when a player respawns
    /// at the safehouse.
    /// M36 UI test hook: set a wanted level directly without waiting for crimes.
    mutating func setWantedForTest(_ target: Int) {
        let s = min(max(target, 0), PoliceWorld.maxStars)
        if s == 0 {
            clearWanted()
            return
        }
        m15RulesActive = true
        stars = s
        heatScore = max(heatScore, M29WantedRules.heatFloor(forStars: s))
        starGainCooldown = 0.0
        hiddenTimer = 0.0
        m15HiddenTimer = 0.0
        m29CrimeCooldowns.removeAll()
    }

    mutating func clearWanted() {
        stars = 0
        hiddenTimer = 0.0
        killHeatTimer = 0.0
        heatScore = 0.0
        starGainCooldown = 0.0
        m15HiddenTimer = 0.0
        m15RulesActive = false
        m15CrimeCooldowns.removeAll()
        m29CrimeCooldowns.removeAll()
        clearAllForZeroStars()
    }

    // MARK: - M15 slower wanted rules

    @discardableResult
    private mutating func addM15Heat(_ crime: M15WantedCrime, repeatCooldown: Float = 0.0) -> Bool {
        if repeatCooldown > 0.0 {
            if let remaining = m15CrimeCooldowns[crime], remaining > 0.0 {
                return false
            }
            m15CrimeCooldowns[crime] = repeatCooldown
        }
        let before = stars
        m15RulesActive = true
        heatScore = min(heatScore + M15WantedRules.heat(for: crime), 4200.0)
        hiddenTimer = 0.0
        m15HiddenTimer = 0.0
        totalCrimesReported += 1
        _ = promoteM15Stars()
        return stars > before
    }

    @discardableResult
    private mutating func promoteM15Stars() -> Bool {
        let result = M15WantedRules.promote(currentStars: stars, heat: heatScore, cooldown: starGainCooldown)
        if result.changed {
            stars = result.stars
            starGainCooldown = result.cooldown
            m15StarGains += 1
            _ = result
        } else {
            starGainCooldown = result.cooldown
        }
        return result.changed
    }

    // MARK: - M29 live wanted level

    /// M29: a crime raises the wanted level at once, up to six stars. The
    /// HUD reads `stars` every frame, so the stars refresh on the same frame.
    @discardableResult
    mutating func reportCrimeM29(_ crime: M15WantedCrime) -> Bool {
        if let remaining = m29CrimeCooldowns[crime], remaining > 0.0 {
            return false
        }
        m29CrimeCooldowns[crime] = M29WantedRules.cooldown(for: crime)
        let before = stars
        m15RulesActive = true
        stars = M29WantedRules.raisedStars(current: stars, crime: crime)
        heatScore = max(heatScore, M29WantedRules.heatFloor(forStars: stars))
        starGainCooldown = 0.0
        hiddenTimer = 0.0
        m15HiddenTimer = 0.0
        totalCrimesReported += 1
        if stars > before { m15StarGains += 1 }
        return stars > before
    }

    @discardableResult
    mutating func reportAssaultM29(civilian: Bool) -> Bool {
        reportCrimeM29(civilian ? .civilianPunch : .copPunch)
    }

    @discardableResult
    mutating func reportKillingM29(civilian: Bool) -> Bool {
        let before = stars
        let raised = reportCrimeM29(civilian ? .civilianKill : .copKill)
        killHeatTimer = 48.0
        killCount += 1
        if !civilian { _ = requestBackup() }
        return raised || stars > before
    }

    @discardableResult
    mutating func reportRobberyM29() -> Bool {
        reportCrimeM29(.robbery)
    }

    @discardableResult
    mutating func reportBountyCallM29() -> Bool {
        reportCrimeM29(.bountyCall)
    }

    @discardableResult
    mutating func reportCrimeM15(_ crime: WantedCrime) -> Bool {
        let kind = M15WantedRules.crime(for: crime)
        let cooldown = kind == .stealCar ? M15WantedRules.stealCarCooldown : M15WantedRules.minorCrimeCooldown
        return addM15Heat(kind, repeatCooldown: cooldown)
    }

    @discardableResult
    mutating func reportAssaultM15(civilian: Bool) -> Bool {
        return addM15Heat(civilian ? .civilianPunch : .copPunch, repeatCooldown: 0.35)
    }

    @discardableResult
    mutating func reportKillingM15(civilian: Bool) -> Bool {
        let before = stars
        _ = addM15Heat(civilian ? .civilianKill : .copKill)
        killHeatTimer = 48.0
        killCount += 1
        if !civilian { _ = requestBackup() }
        return stars > before
    }

    @discardableResult
    mutating func reportRobberyM15() -> Bool {
        return addM15Heat(.robbery, repeatCooldown: 1.5)
    }

    @discardableResult
    mutating func reportBountyCallM15() -> Bool {
        return addM15Heat(.bountyCall)
    }

    /// Advances heat decay and star promotion. Returns true when the wanted
    /// state has fully cleared and the caller should stop the police update.
    private mutating func updateM15Heat(dt: Float, player: PolicePlayerContext) -> Bool {
        starGainCooldown = max(0.0, starGainCooldown - dt)
        for crime in M15WantedCrime.allCases {
            if let remaining = m15CrimeCooldowns[crime] {
                m15CrimeCooldowns[crime] = max(0.0, remaining - dt)
            }
            if let remaining = m29CrimeCooldowns[crime] {
                m29CrimeCooldowns[crime] = max(0.0, remaining - dt)
            }
        }
        let streetSees = isPlayerSeen(player)
        let seen = streetSees && !(player.insideBuilding && !player.interiorSeen)
        if seen {
            m15HiddenTimer = 0.0
            hiddenTimer = 0.0
        } else {
            m15HiddenTimer += dt
            let decayed = M15WantedRules.decayHeat(
                current: heatScore,
                deltaTime: dt,
                unseenTime: m15HiddenTimer,
                offRoad: player.offRoad,
                insideBuilding: player.insideBuilding,
                layLowMultiplier: player.layLowMultiplier,
                killHeat: killHeatTimer > 0.0
            )
            heatScore = decayed
            let nextStars = M15WantedRules.decayedStars(currentStars: stars, heat: decayed)
            if nextStars < stars {
                let lost = stars - nextStars
                stars = nextStars
                cooldownDropCount += lost
                m15StarLosses += lost
                trimUnits(for: stars)
            }
        }
        if stars == 0 && heatScore <= 0.001 {
            heatScore = 0.0
            starGainCooldown = 0.0
            m15HiddenTimer = 0.0
            m15RulesActive = false
            clearAllForZeroStars()
            return true
        }
        _ = promoteM15Stars()
        return false
    }

    /// World positions of active ground police units, used for minimap blips.
    var unitPositions: [SIMD2<Float>] {
        var out: [SIMD2<Float>] = []
        for unit in units where unit.active {
            out.append(SIMD2<Float>(unit.state.position.x, unit.state.position.z))
        }
        for officer in officers where officer.active {
            out.append(SIMD2<Float>(officer.position.x, officer.position.z))
        }
        if helicopter.active {
            out.append(SIMD2<Float>(helicopter.position.x, helicopter.position.z))
        }
        return out
    }

    /// M13 assault: hitting a civilian raises one star, hitting a cop raises two.
    @discardableResult
    mutating func reportAssault(civilian: Bool) -> Bool {
        let add = civilian ? 1 : 2
        let next = min(PoliceWorld.maxStars, stars + add)
        let raised = next > stars
        stars = next
        hiddenTimer = 0.0
        totalCrimesReported += 1
        return raised
    }

    /// M13 killing: adds two stars, keeps them longer and speeds up escalation.
    @discardableResult
    mutating func reportKilling(civilian: Bool) -> Bool {
        stars = min(PoliceWorld.maxStars, stars + 2)
        hiddenTimer = 0.0
        killHeatTimer = 48.0
        killCount += 1
        totalCrimesReported += 1
        if !civilian { _ = requestBackup() }
        return true
    }

    /// Calls extra units to the scene. Cools down so one fight cannot spam it.
    @discardableResult
    mutating func requestBackup() -> Bool {
        guard backupTimer <= 0.0 else { return false }
        backupCalls += 1
        backupTimer = 12.0
        for index in units.indices where units[index].active && units[index].role != .roadblock {
            units[index].officerSpawned = false
            break
        }
        return true
    }

    /// M13 bullet or melee damage on a foot officer.
    mutating func applyOfficerDamage(index: Int, damage: Float, source: DamageSource) -> PoliceOfficerHitOutcome? {
        guard index >= 0, index < officers.count, officers[index].active, !officers[index].combatDead else { return nil }
        let amount = damage.isFinite ? max(damage, 0.0) : 0.0
        officers[index].combatHealth = max(0.0, officers[index].combatHealth - amount)
        let killed = officers[index].combatHealth <= 0.0
        let reaction: HitReactionKind
        let hitPosition = SIMD2<Float>(officers[index].position.x, officers[index].position.z)
        if killed {
            reaction = .knockdown
            officers[index].combatDead = true
            officers[index].active = false
            officers.remove(at: index)
            _ = requestBackup()
            return PoliceOfficerHitOutcome(damage: amount, killed: true, reaction: reaction, position: hitPosition)
        } else {
            reaction = HitReactionRules.reaction(for: amount, source: source, isCop: true)
            officers[index].combatReaction.apply(reaction)
            _ = requestBackup()
            let pos = SIMD2<Float>(officers[index].position.x, officers[index].position.z)
            return PoliceOfficerHitOutcome(damage: amount, killed: false, reaction: reaction, position: pos)
        }
    }

    /// Foot officers inside an interior make the arrest.
    mutating func forceInteriorArrest() {
        arrestCount += 1
        arrestFlash = 2.5
        clearWanted()
    }

    var cooldownMultiplier: Float {
        WantedCooldownRules.decayMultiplier(offRoad: false, insideBuilding: false)
    }

    // MARK: - Queries

    var activeUnitCount: Int {
        units.filter { $0.active }.count
    }

    var activeOfficerCount: Int {
        officers.filter { $0.active }.count
    }

    func nearestUnitDistance(to point: SIMD2<Float>) -> Float {
        var best = Float.greatestFiniteMagnitude
        for unit in units where unit.active {
            let p = SIMD2<Float>(unit.state.position.x, unit.state.position.z)
            best = min(best, simd_distance(p, point))
        }
        return best
    }

    func nearestPoliceDistance(to point: SIMD2<Float>) -> Float {
        var best = nearestUnitDistance(to: point)
        for officer in officers where officer.active {
            let p = SIMD2<Float>(officer.position.x, officer.position.z)
            best = min(best, simd_distance(p, point))
        }
        if helicopter.active {
            let p = SIMD2<Float>(helicopter.position.x, helicopter.position.z)
            // Horizontal distance dominates the sight check; subtract altitude
            // only loosely so the result stays useful for audio distance.
            best = min(best, simd_distance(p, point))
        }
        return best
    }

    func obstacles(excludingUnit excludedID: Int? = nil) -> [VehicleObstacle] {
        var result: [VehicleObstacle] = []
        result.reserveCapacity(units.count * 3)
        appendObstacles(excludingUnit: excludedID, to: &result)
        return result
    }

    func obstacles(excludingUnitIndex excludedIndex: Int?) -> [VehicleObstacle] {
        var result: [VehicleObstacle] = []
        result.reserveCapacity(units.count * 3)
        appendObstacles(excludingUnitIndex: excludedIndex, to: &result)
        return result
    }

    /// Append form used by the renderer's reusable per-frame obstacle buffer.
    func appendObstacles(excludingUnit excludedID: Int? = nil, to result: inout [VehicleObstacle]) {
        if result.capacity < units.count * 3 {
            result.reserveCapacity(units.count * 3)
        }
        for unit in units where unit.active {
            if let excluded = excludedID, unit.id == excluded { continue }
            let def = PoliceWorld.definition(for: unit.role)
            let radius = max(def.collisionRadius, 0.3)
            let center = SIMD2<Float>(unit.state.position.x, unit.state.position.z)
            for offset in VehiclePhysics.probeOffsets(definition: def, yaw: unit.state.yaw) {
                result.append(VehicleObstacle(center: center + offset, radius: radius + 0.04))
            }
        }
    }

    func appendObstacles(excludingUnitIndex excludedIndex: Int?, to result: inout [VehicleObstacle]) {
        if result.capacity < units.count * 3 {
            result.reserveCapacity(units.count * 3)
        }
        for (index, unit) in units.enumerated() where unit.active {
            if let excluded = excludedIndex, index == excluded { continue }
            let def = PoliceWorld.definition(for: unit.role)
            let radius = max(def.collisionRadius, 0.3)
            let center = SIMD2<Float>(unit.state.position.x, unit.state.position.z)
            for offset in VehiclePhysics.probeOffsets(definition: def, yaw: unit.state.yaw) {
                result.append(VehicleObstacle(center: center + offset, radius: radius + 0.04))
            }
        }
    }

    // MARK: - Spike strips

    mutating func checkSpikeHit(position: SIMD2<Float>, speed: Float) -> Bool {
        guard position.x.isFinite, position.y.isFinite, speed.isFinite, speed > 1.5 else { return false }
        for index in spikes.indices where spikes[index].active && !spikes[index].triggered {
            let strip = spikes[index]
            let delta = position - strip.position
            let axisX = SIMD2<Float>(cosf(strip.yaw), -sinf(strip.yaw))
            let axisZ = SIMD2<Float>(sinf(strip.yaw), cosf(strip.yaw))
            let localX = simd_dot(delta, axisX)
            let localZ = simd_dot(delta, axisZ)
            if abs(localX) <= PoliceWorld.spikeHalfWidth && abs(localZ) <= PoliceWorld.spikeHalfDepth {
                spikes[index].triggered = true
                return true
            }
        }
        return false
    }

    // MARK: - Main update

    mutating func update(
        deltaTime: Float,
        player: PolicePlayerContext,
        carWorld: CarWorld,
        world: CityCollisionWorld,
        raining: Bool = true
    ) {
        let dt = deltaTime.isFinite ? min(max(deltaTime, 0.0), 0.1) : 0.0
        guard dt > 0.0 else { return }
        simulationTime += dt
        arrestFlash = max(0.0, arrestFlash - dt)
        killHeatTimer = max(0.0, killHeatTimer - dt)
        backupTimer = max(0.0, backupTimer - dt)
        for crime in WantedCrime.allCases {
            if let remaining = crimeCooldowns[crime] {
                crimeCooldowns[crime] = max(0.0, remaining - dt)
            }
        }
        if m15RulesActive {
            if updateM15Heat(dt: dt, player: player) {
                return
            }
        }

        // Cooldown when the player is out of sight and away from every unit.
        // M12: breaking line of sight, going off-road or hiding inside a
        // building speeds the decay. Interior officers can still see you.
        if stars > 0 && !m15RulesActive {
            let streetSees = isPlayerSeen(player)
            let seen = streetSees && !(player.insideBuilding && !player.interiorSeen)
            if seen {
                hiddenTimer = 0.0
            } else {
                let multiplier = WantedCooldownRules.decayMultiplier(
                    offRoad: player.offRoad, insideBuilding: player.insideBuilding
                ) * max(player.layLowMultiplier, 0.1)
                // M13 killing heat makes stars stick around 1.75x longer.
                let hiddenThreshold = PoliceWorld.cooldownPerStar * (killHeatTimer > 0.0 ? 1.75 : 1.0)
                hiddenTimer += dt * multiplier
                if hiddenTimer >= hiddenThreshold {
                    hiddenTimer -= hiddenThreshold
                    stars = max(0, stars - 1)
                    cooldownDropCount += 1
                    trimUnits(for: stars)
                    if stars == 0 {
                        clearAllForZeroStars()
                        return
                    }
                }
            }
        }
        if stars == 0 {
            return
        }

        // M13: after a killing the police answer one star stronger for a while.
        let responseStars = killHeatTimer > 0.0 ? min(PoliceWorld.maxStars, stars + 1) : stars
        let comp = PoliceWorld.desiredComposition(for: responseStars)
        trimUnits(for: responseStars)
        ensureUnits(composition: comp, player: player, carWorld: carWorld, world: world)
        updateUnits(deltaTime: dt, player: player, carWorld: carWorld, world: world, raining: raining)
        updateOfficers(deltaTime: dt, player: player, world: world)
        if stars == 0 { return }
        updateOfficerFire(deltaTime: dt, player: player, carWorld: carWorld, world: world)
        updateHelicopter(deltaTime: dt, player: player)
    }

    private func isPlayerSeen(_ player: PolicePlayerContext) -> Bool {
        for unit in units where unit.active {
            let p = SIMD2<Float>(unit.state.position.x, unit.state.position.z)
            if simd_distance(p, player.position) <= PoliceWorld.sightRange { return true }
        }
        for officer in officers where officer.active {
            let p = SIMD2<Float>(officer.position.x, officer.position.z)
            if simd_distance(p, player.position) <= PoliceWorld.officerSightRange { return true }
        }
        if helicopter.active {
            let p = SIMD2<Float>(helicopter.position.x, helicopter.position.z)
            if simd_distance(p, player.position) <= PoliceWorld.helicopterSightRange { return true }
        }
        return false
    }

    private mutating func clearAllForZeroStars() {
        units.removeAll()
        officers.removeAll()
        spikes.removeAll()
        helicopter.active = false
        helicopter.bank = 0.0
        hiddenTimer = 0.0
    }

    private mutating func trimUnits(for stars: Int) {
        if stars <= 0 {
            clearAllForZeroStars()
            return
        }
        let comp = PoliceWorld.desiredComposition(for: stars)
        let roles: [(PoliceUnitRole, Int)] = [
            (.interceptor, comp.interceptors),
            (.roadblock, comp.roadblocks),
            (.patrol, comp.patrol)
        ]
        for (role, limit) in roles {
            var count = units.filter { $0.role == role }.count
            var index = units.count - 1
            while index >= 0 && count > limit {
                if units[index].role == role {
                    let removedID = units[index].id
                    units.remove(at: index)
                    officers.removeAll { $0.unitID == removedID }
                    count -= 1
                }
                index -= 1
            }
        }
        if !comp.helicopter {
            helicopter.active = false
            helicopter.bank = 0.0
        }
        if spikes.count > comp.spikes {
            spikes.removeLast(spikes.count - comp.spikes)
        }
        if comp.spikes == 0 {
            spikes.removeAll()
        }
    }

    // MARK: - Spawning

    private mutating func ensureUnits(
        composition comp: PoliceComposition,
        player: PolicePlayerContext,
        carWorld: CarWorld,
        world: CityCollisionWorld
    ) {
        let patrolHave = units.filter { $0.active && $0.role == .patrol }.count
        let interceptorHave = units.filter { $0.active && $0.role == .interceptor }.count
        let roadblockHave = units.filter { $0.active && $0.role == .roadblock }.count
        var occupied: [SIMD2<Float>] = []
        occupied.reserveCapacity(units.count + 1)
        occupied.append(player.position)
        for unit in units where unit.active {
            occupied.append(SIMD2<Float>(unit.state.position.x, unit.state.position.z))
        }
        for _ in 0..<max(0, comp.patrol - patrolHave) {
            if spawnUnit(role: .patrol, player: player, carWorld: carWorld, world: world, occupied: &occupied) == nil { break }
        }
        for _ in 0..<max(0, comp.interceptors - interceptorHave) {
            if spawnUnit(role: .interceptor, player: player, carWorld: carWorld, world: world, occupied: &occupied) == nil { break }
        }
        for _ in 0..<max(0, comp.roadblocks - roadblockHave) {
            if spawnRoadblock(player: player, world: world, occupied: &occupied) == nil { break }
        }
        if comp.spikes > spikes.count {
            let needed = comp.spikes - spikes.count
            for index in 0..<needed {
                if let strip = PoliceWorld.makeSpikeStrip(player: player, index: spikes.count + index, world: world) {
                    spikes.append(strip)
                }
            }
        }
        if comp.helicopter && !helicopter.active {
            helicopter.active = true
            helicopter.orbitAngle = Float((spawnSalt % 17)) * 0.37
            helicopter.position = SIMD3<Float>(player.position.x + 17.0, 24.0, player.position.y + 17.0)
            helicopter.yaw = 0.0
            helicopter.rotorPhase = 0.0
            helicopter.bank = 0.0
            helicopter.searchlightTarget = player.position
        }
    }

    private func spawnCandidate(
        salt: Int,
        role: PoliceUnitRole,
        player: PolicePlayerContext,
        attempt: Int
    ) -> (point: SIMD2<Float>, yaw: Float) {
        // M34: explicit ahead/behind pursuit spawns relative to the player's
        // heading. Interceptors alternate ahead and behind; patrol units join
        // from behind. Positions snap to the nearest road axis.
        let fwdLen = simd_length(player.forward)
        let pf: SIMD2<Float> = fwdLen > 0.01 ? player.forward / fwdLen : SIMD2<Float>(0.0, 1.0)
        let slot = (salt + attempt / 4) % 4
        let aheadSlot = role == .interceptor ? (slot == 0 || attempt % 4 == 0) : (slot == 2 && attempt % 3 == 0)
        let lead: Float = aheadSlot ? 1.0 : -1.0
        let baseOffset = aheadSlot
            ? M34PursuitRules.aheadDistance + Float(attempt % 4) * 3.0
            : M34PursuitRules.behindDistance + Float(attempt % 4) * 3.0
        let target = player.position + pf * (lead * baseOffset)
        let zH = CarWorld.nearestRoadLine(target.y)
        let xV = CarWorld.nearestRoadLine(target.x)
        let horizontal = abs(pf.x) >= abs(pf.y)
        let laneShift = Float((salt + attempt) % 2 == 0 ? 1.0 : -1.0) * CarWorld.trafficLaneOffset
        if horizontal {
            let x = min(max(player.position.x + pf.x * lead * baseOffset, -535.0), 535.0)
            // Face the player: a unit behind (lead -1) drives along +forward,
            // a unit ahead (lead +1) drives back along -forward.
            let yaw: Float = pf.x * -lead >= 0.0 ? Float.pi * 0.5 : -Float.pi * 0.5
            return (SIMD2<Float>(x, zH + laneShift), yaw)
        } else {
            let z = min(max(player.position.y + pf.y * lead * baseOffset, -444.0), 535.0)
            let yaw: Float = pf.y * -lead >= 0.0 ? 0.0 : Float.pi
            return (SIMD2<Float>(xV + laneShift, z), yaw)
        }
    }

    private mutating func spawnUnit(
        role: PoliceUnitRole,
        player: PolicePlayerContext,
        carWorld: CarWorld,
        world: CityCollisionWorld,
        occupied: inout [SIMD2<Float>]
    ) -> Int? {
        let def = PoliceWorld.definition(for: role)
        for attempt in 0..<32 {
            let salt = spawnSalt
            spawnSalt += 1
            let cand = spawnCandidate(salt: salt, role: role, player: player, attempt: attempt)
            guard cand.point.x.isFinite, cand.point.y.isFinite else { continue }
            let ground = world.groundHeight(x: cand.point.x, z: cand.point.y)
            guard abs(ground) <= 0.01 else { continue }
            let state = VehiclePhysics.initialState(
                definition: def, position: cand.point, yaw: cand.yaw, world: world
            )
            if VehiclePhysics.hasBuildingCollision(state: state, definition: def, world: world) { continue }
            if !carWorld.isPointClear(point: cand.point, radius: 1.7, excluding: nil) { continue }
            if simd_distance(cand.point, player.position) < 28.0 && attempt < 20 { continue }
            var clear = true
            for other in occupied {
                if simd_distance(other, cand.point) < 6.0 {
                    clear = false
                    break
                }
            }
            guard clear else { continue }
            let id = nextUnitID
            nextUnitID += 1
            let unit = PoliceUnit(
                id: id,
                role: role,
                kind: PoliceWorld.vehicleKind(for: role),
                state: state,
                active: true,
                siren: true,
                stuckTimer: 0.0,
                reverseTimer: 0.0,
                officerSpawned: false
            )
            units.append(unit)
            occupied.append(cand.point)
            return units.count - 1
        }
        return nil
    }

    private mutating func spawnRoadblock(
        player: PolicePlayerContext,
        world: CityCollisionWorld,
        occupied: inout [SIMD2<Float>]
    ) -> Int? {
        let existingRoadblocks = units.filter { $0.active && $0.role == .roadblock }.count
        guard let loc = PoliceWorld.roadblockLocation(
            player: player, index: existingRoadblocks, world: world
        ) else { return nil }
        let def = CarCatalog.sedan
        var state = VehiclePhysics.initialState(
            definition: def, position: loc.point, yaw: loc.yaw, world: world
        )
        state.braking = true
        let id = nextUnitID
        nextUnitID += 1
        let unit = PoliceUnit(
            id: id,
            role: .roadblock,
            kind: .sedan,
            state: state,
            active: true,
            siren: true,
            stuckTimer: 0.0,
            reverseTimer: 0.0,
            officerSpawned: true
        )
        units.append(unit)
        occupied.append(loc.point)
        _ = existingRoadblocks
        return units.count - 1
    }

    private static func roadblockLocation(
        player: PolicePlayerContext,
        index: Int,
        world: CityCollisionWorld
    ) -> (point: SIMD2<Float>, yaw: Float)? {
        let ahead: SIMD2<Float>
        let len = simd_length(player.forward)
        ahead = len > 0.01 ? player.forward / len : SIMD2<Float>(0.0, 1.0)
        let base = player.position + ahead * (52.0 + Float(index) * 14.0)
        let zH = CarWorld.nearestRoadLine(base.y)
        let xV = CarWorld.nearestRoadLine(base.x)
        let dH = abs(base.y - zH)
        let dV = abs(base.x - xV)
        let horizontal = (
            point: SIMD2<Float>(min(max(base.x + Float(index) * 6.0, -535.0), 535.0), zH),
            yaw: Float(0.0)
        )
        let vertical = (
            point: SIMD2<Float>(xV, min(max(base.y, -444.0), 530.0)),
            yaw: Float.pi * 0.5
        )
        let candidates = dH <= dV ? [horizontal, vertical] : [vertical, horizontal]
        let def = CarCatalog.sedan
        for cand in candidates {
            let ground = world.groundHeight(x: cand.point.x, z: cand.point.y)
            guard abs(ground) <= 0.01 else { continue }
            let state = VehiclePhysics.initialState(
                definition: def, position: cand.point, yaw: cand.yaw, world: world
            )
            if !VehiclePhysics.hasBuildingCollision(state: state, definition: def, world: world) {
                return cand
            }
        }
        return nil
    }

    private static func makeSpikeStrip(
        player: PolicePlayerContext,
        index: Int,
        world: CityCollisionWorld
    ) -> SpikeStrip? {
        let aheadLen = simd_length(player.forward)
        let ahead: SIMD2<Float> = aheadLen > 0.01 ? player.forward / aheadLen : SIMD2<Float>(0.0, 1.0)
        let target = player.position + ahead * (44.0 + Float(index) * 9.0)
        let zH = CarWorld.nearestRoadLine(target.y)
        let xV = CarWorld.nearestRoadLine(target.x)
        let dH = abs(target.y - zH)
        let dV = abs(target.x - xV)
        let alongOffset = Float(index) * 16.0 - 8.0
        let horizontal = (
            point: SIMD2<Float>(
                min(max(player.position.x + alongOffset, -535.0), 535.0),
                zH
            ),
            yaw: Float.pi * 0.5
        )
        let vertical = (
            point: SIMD2<Float>(
                xV,
                min(max(player.position.y + alongOffset, -444.0), 530.0)
            ),
            yaw: Float(0.0)
        )
        let candidates = dH <= dV ? [horizontal, vertical] : [vertical, horizontal]
        for cand in candidates {
            guard cand.point.x.isFinite, cand.point.y.isFinite else { continue }
            let ground = world.groundHeight(x: cand.point.x, z: cand.point.y)
            if abs(ground) <= 0.01 {
                return SpikeStrip(position: cand.point, yaw: cand.yaw, active: true, triggered: false)
            }
        }
        return nil
    }

    // MARK: - Unit movement

    private mutating func updateUnits(
        deltaTime dt: Float,
        player: PolicePlayerContext,
        carWorld: CarWorld,
        world: CityCollisionWorld,
        raining: Bool
    ) {
        for unitIndex in units.indices where units[unitIndex].active {
            var unit = units[unitIndex]
            if unit.role == .roadblock {
                unit.state.velocity = SIMD2<Float>(0.0, 0.0)
                unit.state.speed = 0.0
                unit.state.throttle = 0.0
                unit.state.braking = true
                unit.siren = stars > 0
                units[unitIndex] = unit
                continue
            }
            let def = PoliceWorld.definition(for: unit.role)
            let center = SIMD2<Float>(unit.state.position.x, unit.state.position.z)
            let playerCenter = player.position
            let dist = simd_distance(playerCenter, center)
            var target = playerCenter
            if player.inCar && player.carSpeed > 2.0 {
                target = playerCenter + player.velocity * M34PursuitRules.interceptLead(playerSpeed: player.carSpeed)
                // M12/M34 boxing: at four stars and above, patrol cars take the
                // left and right flanks ahead of the player while interceptors
                // keep the direct pressure on.
                if M34PursuitRules.wantsBoxing(stars: stars) && unit.role == .patrol && dist > 8.0 {
                    let side: Float = (unit.id % 2 == 0) ? 1.0 : -1.0
                    target = playerCenter + player.forward * 5.0 + player.right * (3.2 * side) + player.velocity * 0.25
                }
            }
            // M34 ram/PIT: close units aim at the player's quarter panel.
            if M34PursuitRules.wantsRam(role: unit.role, distance: dist, playerInCar: player.inCar, stars: stars) {
                let side: Float = (unit.id % 2 == 0) ? 1.0 : -1.0
                target = playerCenter + player.right * (0.9 * side) + player.forward * (unit.role == .interceptor ? -0.4 : 0.2)
            }
            let toTarget = target - center
            let targetDist = simd_length(toTarget)
            let targetYaw: Float = targetDist > 0.001 ? atan2f(toTarget.x, toTarget.y) : unit.state.yaw
            let yawError = VehiclePhysics.wrapAngle(targetYaw - unit.state.yaw)
            let speedGain: Float = M34PursuitRules.closingSpeed(
                unitSpeed: abs(unit.state.speed), playerSpeed: player.inCar ? player.carSpeed : 0.0
            ) > 0 ? 2.35 : 1.9
            let steerInput = min(max(-yawError * speedGain, -0.95), 0.95)

            var desired = M34PursuitRules.desiredSpeed(
                role: unit.role, distance: dist, playerSpeed: player.inCar ? player.carSpeed : 0.0,
                playerInCar: player.inCar, stars: stars
            )
            if unit.officerSpawned && !player.inCar { desired = 0.0 }

            let activeOfficers = officers.filter { $0.active }.count
            if M34PursuitRules.officersDeploy(
                playerInCar: player.inCar, playerSpeed: player.carSpeed, distance: dist
            ) && activeOfficers < PoliceWorld.maxOfficers
                && !unit.officerSpawned && stars > 0 {
                let right = VehiclePhysics.right(yaw: unit.state.yaw)
                let side = center + right * 1.35 - VehiclePhysics.forward(yaw: unit.state.yaw) * 0.3
                let feetY = world.groundHeight(x: center.x, z: center.y)
                let boxes = world.colliders(near: side)
                let resolved = PlayerController.resolveHorizontal(
                    origin: center, target: side, feetY: feetY, radius: 0.32, height: 1.70, boxes: boxes
                )
                let sx = min(max(resolved.x, -CityPlan.worldLimit + 0.8), CityPlan.worldLimit - 0.8)
                let sz = min(max(resolved.y, CityPlan.shoreMinZ + 0.8), CityPlan.worldLimit - 0.8)
                let gy = world.groundHeight(x: sx, z: sz)
                let toPlayer = playerCenter - SIMD2<Float>(sx, sz)
                var animation = CharacterAnimationState()
                animation.idleTime = Float(unit.id) * 0.31
                officers.append(PoliceOfficer(
                    unitID: unit.id,
                    position: SIMD3<Float>(sx, gy, sz),
                    yaw: simd_length(toPlayer) > 0.001 ? atan2f(toPlayer.x, toPlayer.y) : unit.state.yaw,
                    animation: animation,
                    active: true,
                    chaseTime: 0.0
                ))
                unit.officerSpawned = true
                desired = 0.0
            }

            var input = VehicleInput()
            input.steering = steerInput
            if unit.reverseTimer > 0.0 {
                unit.reverseTimer -= dt
                input.throttle = -0.85
                input.steering = -steerInput
                input.brake = false
            } else {
                let currentSpeed = unit.state.speed
                if desired <= 0.02 {
                    input.brake = currentSpeed > 0.2
                    input.throttle = 0.0
                    if abs(currentSpeed) < 0.35 { unit.stuckTimer = 0.0 }
                } else if currentSpeed > desired + 0.8 {
                    input.brake = true
                } else if currentSpeed < desired - 0.4 {
                    input.throttle = 1.0
                } else {
                    input.throttle = 0.15
                }
                if abs(currentSpeed) < 0.35 && desired > 1.5 && dist > 7.0 {
                    unit.stuckTimer += dt
                    if unit.stuckTimer > 1.05 {
                        unit.reverseTimer = 0.9
                        unit.stuckTimer = 0.0
                    }
                } else {
                    unit.stuckTimer = max(0.0, unit.stuckTimer - dt * 2.0)
                }
            }

            var unitObstacles = carWorld.obstacles(excluding: nil)
            unitObstacles.append(contentsOf: obstacles(excludingUnitIndex: unitIndex))
            let updated = VehiclePhysics.update(
                state: unit.state,
                input: input,
                deltaTime: dt,
                definition: def,
                world: world,
                obstacles: unitObstacles,
                raining: raining
            )
            unit.state = updated
            unit.siren = stars > 0
            units[unitIndex] = unit
        }
    }

    // MARK: - Foot officers and arrest

    private mutating func updateOfficers(
        deltaTime dt: Float,
        player: PolicePlayerContext,
        world: CityCollisionWorld
    ) {
        for officerIndex in officers.indices where officers[officerIndex].active {
            var officer = officers[officerIndex]
            officer.combatReaction.update(deltaTime: dt)
            if officer.combatDead {
                officers[officerIndex] = officer
                continue
            }
            officer.shootCooldown = max(0.0, officer.shootCooldown - dt)
            if officer.combatReaction.isIncapacitated {
                officers[officerIndex] = officer
                continue
            }
            officer.chaseTime += dt
            if player.inCar {
                officer.active = false
                officers[officerIndex] = officer
                continue
            }
            let from = SIMD2<Float>(officer.position.x, officer.position.z)
            let to = player.position
            let delta = to - from
            let dist = simd_length(delta)
            if dist > 78.0 {
                officer.active = false
                officers[officerIndex] = officer
                continue
            }
            if dist < PoliceWorld.arrestRange {
                arrestCount += 1
                arrestFlash = 2.5
                stars = 0
                hiddenTimer = 0.0
                killHeatTimer = 0.0
                units.removeAll()
                officers.removeAll()
                spikes.removeAll()
                helicopter.active = false
                helicopter.bank = 0.0
                return
            }
            // M13: at 4+ stars officers take cover behind a police car when they can.
            var moveTarget = to
            var stopDistance: Float = 0.9
            if stars >= PoliceEngagementRules.minShootingStars && dist > 9.0 {
                var nearestUnit: PoliceUnit? = nil
                var nearestDist = Float.greatestFiniteMagnitude
                for unit in units where unit.active && unit.role != .roadblock {
                    let up = SIMD2<Float>(unit.state.position.x, unit.state.position.z)
                    let d = simd_distance(up, from)
                    if d < nearestDist {
                        nearestDist = d
                        nearestUnit = unit
                    }
                }
                if let unit = nearestUnit, nearestDist < 34.0 {
                    let up = SIMD2<Float>(unit.state.position.x, unit.state.position.z)
                    let side: Float = (officer.unitID % 2 == 0) ? 1.0 : -1.0
                    let cover = PoliceEngagementRules.coverPoint(player: to, unitPosition: up, sideSign: side)
                    officer.inCover = PoliceEngagementRules.hasReachedCover(officer: from, cover: cover)
                    moveTarget = cover
                    stopDistance = 0.15
                }
            } else {
                officer.inCover = false
            }
            let moveDelta = moveTarget - from
            let moveDist = simd_length(moveDelta)
            let dir = moveDist > 0.001 ? moveDelta / moveDist : SIMD2<Float>(0.0, 1.0)
            let speed: Float = officer.inCover ? 0.0 : 4.7
            let stepTarget = from + dir * min(max(moveDist - stopDistance, 0.0), speed * dt)
            let feet = world.groundHeight(x: from.x, z: from.y)
            let boxes = world.colliders(near: stepTarget)
            let resolved = PlayerController.resolveHorizontal(
                origin: from, target: stepTarget, feetY: feet, radius: 0.32, height: 1.70, boxes: boxes
            )
            let clamped = SIMD2<Float>(
                min(max(resolved.x, -CityPlan.worldLimit + 0.8), CityPlan.worldLimit - 0.8),
                min(max(resolved.y, CityPlan.shoreMinZ + 0.8), CityPlan.worldLimit - 0.8)
            )
            let gy = world.groundHeight(x: clamped.x, z: clamped.y)
            let moved = clamped - from
            if simd_length(moved) > 0.001 {
                officer.yaw = VehiclePhysics.moveTowardAngle(
                    current: officer.yaw, target: atan2f(dir.x, dir.y), maxStep: 10.0 * dt
                )
            }
            officer.position = SIMD3<Float>(clamped.x, gy, clamped.y)
            officer.animation = CharacterRig.updatedCrowdAnimation(
                officer.animation,
                speed: speed,
                deltaTime: dt,
                hurry: true,
                phoneTarget: 0.0,
                carryTarget: 0.0
            )
            officers[officerIndex] = officer
        }
    }

    // MARK: - M13 officer return fire

    /// Foot officers open fire at four stars. They respect walls, their own
    /// cars, range, cover and a down player, and stop for backup calls.
    private mutating func updateOfficerFire(
        deltaTime dt: Float,
        player: PolicePlayerContext,
        carWorld: CarWorld,
        world: CityCollisionWorld
    ) {
        recentShots.removeAll(keepingCapacity: true)
        guard stars >= PoliceEngagementRules.minShootingStars else { return }
        for index in officers.indices where officers[index].active {
            var officer = officers[index]
            officer.shootCooldown = max(0.0, officer.shootCooldown - dt)
            let from = SIMD2<Float>(officer.position.x, officer.position.z)
            let to = player.position
            let dist = simd_distance(from, to)
            let wall = PoliceEngagementRules.wallBlocks(from: from, to: to, world: world)
            var carBlocked = false
            for unit in units where unit.active {
                let def = PoliceWorld.definition(for: unit.role)
                let center = SIMD2<Float>(unit.state.position.x, unit.state.position.z)
                if PoliceEngagementRules.carBlocks(
                    from: from, to: to, carCenter: center, carYaw: unit.state.yaw,
                    halfWidth: def.halfWidth, halfLength: def.halfLength
                ) {
                    carBlocked = true
                    break
                }
            }
            let allowed = PoliceEngagementRules.shouldShoot(
                stars: stars,
                officerActive: officer.active,
                officerDown: officer.combatReaction.isIncapacitated,
                playerDown: player.isDown,
                insideInterior: player.insideBuilding,
                distance: dist,
                hasLineOfSight: !wall,
                blockedByOwnCar: carBlocked,
                cooldownReady: officer.shootCooldown <= 0.0
            )
            if allowed {
                shotSerial &+= 1
                let roll = abs((shotSerial * 47 + 13) % 100)
                let hit = Float(roll) < Float(PoliceEngagementRules.officerHitChance * 100.0)
                officer.shootCooldown = PoliceEngagementRules.officerShotInterval
                shotsFired += 1
                recentShots.append(PoliceShot(
                    officerUnitID: officer.unitID, hit: hit,
                    damage: PoliceEngagementRules.officerShotDamage,
                    origin: SIMD3<Float>(officer.position.x, officer.position.y + 1.35, officer.position.z),
                    target: SIMD3<Float>(to.x, player.position.y + 1.2, to.y),
                    serial: shotSerial
                ))
                if backupTimer <= 0.0 { _ = requestBackup() }
            }
            officers[index] = officer
        }
        _ = carWorld
    }

    // MARK: - Helicopter

    private mutating func updateHelicopter(deltaTime dt: Float, player: PolicePlayerContext) {
        if !helicopter.active {
            return
        }
        helicopter.orbitAngle += dt * 0.42
        let radius: Float = 22.0
        let desired = SIMD2<Float>(
            player.position.x + cosf(helicopter.orbitAngle) * radius,
            player.position.y + sinf(helicopter.orbitAngle) * radius
        )
        let current = SIMD2<Float>(helicopter.position.x, helicopter.position.z)
        let toDesired = desired - current
        let desiredDist = simd_length(toDesired)
        let maxStep = PoliceWorld.helicopterSpeed * dt
        let next: SIMD2<Float>
        if desiredDist > maxStep && desiredDist > 0.001 {
            next = current + (toDesired / desiredDist) * maxStep
        } else {
            next = desired
        }
        let altitudeTarget: Float = 23.0 + sinf(simulationTime * 0.6) * 0.8
        let altitudeBlend = 1.0 - expf(-2.0 * dt)
        var nextY = helicopter.position.y + (altitudeTarget - helicopter.position.y) * altitudeBlend
        if !nextY.isFinite { nextY = 23.0 }
        helicopter.position = SIMD3<Float>(next.x, nextY, next.y)
        let lookX = player.position.x - next.x
        let lookZ = player.position.y - next.y
        let yawTarget = atan2f(lookX, lookZ)
        helicopter.yaw = VehiclePhysics.moveTowardAngle(current: helicopter.yaw, target: yawTarget, maxStep: 1.6 * dt)
        helicopter.bank = sinf(simulationTime * 0.7) * 0.12
        helicopter.rotorPhase += dt * 31.0
        if !helicopter.rotorPhase.isFinite { helicopter.rotorPhase = 0.0 }
        let twoPi = 2.0 * Float.pi
        if helicopter.rotorPhase > twoPi {
            helicopter.rotorPhase = helicopter.rotorPhase.truncatingRemainder(dividingBy: twoPi)
        }
        let heliDist = simd_distance(next, player.position)
        if heliDist <= PoliceWorld.helicopterSightRange {
            let sweep = simulationTime * 1.6
            let target = player.position + SIMD2<Float>(cosf(sweep) * 2.4, sinf(sweep) * 1.8)
            helicopter.searchlightTarget = SIMD2<Float>(
                min(max(target.x, -CityPlan.worldLimit + 4.0), CityPlan.worldLimit - 4.0),
                min(max(target.y, CityPlan.shoreMinZ + 2.0), CityPlan.worldLimit - 4.0)
            )
        }
    }
}
