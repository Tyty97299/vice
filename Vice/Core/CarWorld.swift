import Foundation
import simd

enum TrafficSignalAxis {
    case eastWest
    case northSouth
}

enum TrafficSignalState {
    case green
    case yellow
    case red
}

/// One car in the world. Parked cars never move on their own; traffic cars
/// follow a fixed loop of waypoints on the inset road lanes.
struct WorldCar {
    var kind: CarKind
    var state: VehicleState
    var parked: Bool
    var routeIndex: Int
    var waypointIndex: Int
    /// M7 garage wear: 0 is factory fresh, 1 is badly damaged.
    var damage: Float = 0.0
    /// M9: active indicator while turning or cornering.
    var turnSignal: M9TurnSignal = .none
    /// M11 detailed body, glass and engine damage. `damage` mirrors `damageState.damage`.
    var damageState: VehicleDamageState = VehicleDamageState()
    // M11 traffic AI and theft state.
    var stuckTime: Float = 0.0
    var overtakeOffset: Float = 0.0
    var overtakeActive: Bool = false
    var overtakeTime: Float = 0.0
    var reaction: TrafficReaction = .none
    var reactionHold: Float = 0.0
    var theftReaction: Float = 0.0
    var theftFleeTime: Float = 0.0
    var theftPullOutReady: Bool = false
    var stolenByPlayer: Bool = false
    // M13 bullet damage: tyre bitmask (front-left, front-right, rear-left, rear-right) and lamps.
    var puncturedTyres: UInt8 = 0
    var lampBroken: Bool = false

    var definition: CarDefinition {
        CarCatalog.definition(for: kind)
    }
}

/// Data for the minimap: every car position, heading and role.
struct CarMarker: Equatable {
    let position: SIMD2<Float>
    let yaw: Float
    let kind: CarKind
    let isDriven: Bool
    let isTraffic: Bool
}

/// Deterministic Marisol car population: parked cars on the promenade, the
/// coastal road and city streets, plus a few traffic cars on road-grid loops.
struct CarWorld {
    private(set) var cars: [WorldCar]
    let routes: [[SIMD2<Float>]]
    /// Shared signal clock (seconds, 26 s full cycle).
    private(set) var trafficTime: Float = 0.0
    /// M11 traffic event counters, consumed by the renderer for honks and reports.
    private(set) var pendingTrafficHonks: Int = 0
    private(set) var pendingTrafficReports: Int = 0

    static let trafficSpeed: Float = 5.6
    static let trafficTurnRate: Float = 1.5
    static let trafficStopDistance: Float = 5.5
    static let routeInset: Float = 2.4
    static let trafficLaneOffset: Float = 3.0
    static let trafficSignalPeriod: Float = 26.0
    static let roadGridLines: [Float] = [-450.0, -300.0, -150.0, 0.0, 150.0, 300.0, 450.0]

    /// 0...10 s east-west green, 10...12 yellow, 12...13 all-red,
    /// 13...23 north-south green, 23...25 yellow, 25...26 all-red.
    static func signalState(axis: TrafficSignalAxis, time: Float) -> TrafficSignalState {
        let period = trafficSignalPeriod
        var t = time.isFinite ? time.truncatingRemainder(dividingBy: period) : 0.0
        if t < 0.0 { t += period }
        switch axis {
        case .eastWest:
            if t < 10.0 { return .green }
            if t < 12.0 { return .yellow }
            return .red
        case .northSouth:
            if t >= 13.0 && t < 23.0 { return .green }
            if t >= 23.0 && t < 25.0 { return .yellow }
            return .red
        }
    }

    static func axis(forDirection direction: SIMD2<Float>) -> TrafficSignalAxis {
        abs(direction.x) >= abs(direction.y) ? .eastWest : .northSouth
    }

    static func nearestRoadLine(_ value: Float) -> Float {
        guard value.isFinite else { return 0.0 }
        let clamped = min(max(value, -450.0), 450.0)
        return (clamped / 150.0).rounded() * 150.0
    }

    /// Waypoints for a block loop. Inset lanes keep traffic clear of parked
    /// cars on the kerb and of the far lane.
    static func routeWaypoints(
        blockMinX: Float,
        blockMaxX: Float,
        blockMinZ: Float,
        blockMaxZ: Float,
        inset: Float = 2.4
    ) -> [SIMD2<Float>] {
        let safeInset = max(min(inset, abs(blockMaxX - blockMinX) * 0.45), 0.5)
        let x0 = blockMinX + safeInset
        let x1 = blockMaxX - safeInset
        let z0 = blockMinZ + safeInset
        let z1 = blockMaxZ - safeInset
        return [
            SIMD2<Float>(x0, z0),
            SIMD2<Float>(x1, z0),
            SIMD2<Float>(x1, z1),
            SIMD2<Float>(x0, z1)
        ]
    }

    /// M6 lane loop around a 300 m city block pair. Points sit 3 m inside
    /// the road centre lines, which is the right-hand lane for each leg.
    static func laneLoop(minX: Float, maxX: Float, minZ: Float, maxZ: Float) -> [SIMD2<Float>] {
        let o = trafficLaneOffset
        return [
            SIMD2<Float>(minX + o, minZ + o),
            SIMD2<Float>(maxX - o, minZ + o),
            SIMD2<Float>(maxX - o, maxZ - o),
            SIMD2<Float>(minX + o, maxZ - o)
        ]
    }

    static func defaultRoutes() -> [[SIMD2<Float>]] {
        var result: [[SIMD2<Float>]] = []
        result.reserveCapacity(9)
        let spans: [Float] = [-450.0, -150.0, 150.0]
        for row in 0..<3 {
            for col in 0..<3 {
                let x0 = spans[col]
                let z0 = spans[row]
                result.append(laneLoop(minX: x0, maxX: x0 + 300.0, minZ: z0, maxZ: z0 + 300.0))
            }
        }
        return result
    }

    /// Parked spots: (x, z, yaw). The first spot is the coupe beside the
    /// player start point on the promenade.
    static let parkedSpots: [(x: Float, z: Float, yaw: Float)] = [
        // Promenade (four kinds, one of each).
        (-26.3, -470.0, Float.pi * 0.5),
        (18.0, -467.0, Float.pi * 0.5),
        (-4.0, -482.5, Float.pi * 0.5),
        (48.0, -466.5, Float.pi * 0.5),
        // Coastal road along the beach.
        (-120.0, -444.4, 0.0),
        (-60.0, -455.6, Float.pi),
        (25.0, -455.6, Float.pi),
        (90.0, -444.4, 0.0),
        // M9 extra beachfront parking along the coastal road.
        (-330.0, -455.6, Float.pi),
        (-280.0, -444.4, 0.0),
        (-210.0, -455.6, Float.pi),
        (-165.0, -444.4, 0.0),
        (150.0, -444.4, 0.0),
        (200.0, -455.6, Float.pi),
        (255.0, -444.4, 0.0),
        (310.0, -455.6, Float.pi),
        // City streets.
        (-262.0, -155.6, Float.pi),
        (-214.0, -144.4, 0.0),
        (38.0, -144.4, 0.0),
        (108.0, -155.6, Float.pi),
        (-262.0, -5.6, Float.pi),
        (-44.0, -5.6, Float.pi),
        (32.0, 5.6, 0.0),
        (98.0, -5.6, Float.pi),
        (-96.0, 155.6, Float.pi),
        (64.0, 144.4, 0.0),
        (218.0, 155.6, Float.pi),
        (-155.6, -230.0, 0.0),
        (-144.4, -86.0, Float.pi),
        (155.6, 232.0, 0.0),
        (144.4, 332.0, Float.pi),
        (5.6, 92.0, 0.0),
        (-5.6, 192.0, Float.pi),
        // M22 Phase 4: 27 extra parked cars along quieter city kerbs.
        (-400.0, -155.6, Float.pi),
        (-350.0, -144.4, 0.0),
        (-185.0, -144.4, 0.0),
        (-110.0, -155.6, Float.pi),
        (-45.0, -144.4, 0.0),
        (190.0, -155.6, Float.pi),
        (250.0, -144.4, 0.0),
        (345.0, -155.6, Float.pi),
        (405.0, -144.4, 0.0),
        (-400.0, 155.6, Float.pi),
        (-345.0, 144.4, 0.0),
        (-185.0, 144.4, 0.0),
        (-45.0, 155.6, Float.pi),
        (115.0, 155.6, Float.pi),
        (190.0, 144.4, 0.0),
        (260.0, 155.6, Float.pi),
        (345.0, 144.4, 0.0),
        (405.0, 155.6, Float.pi),
        (-345.0, 5.6, 0.0),
        (-185.0, -5.6, Float.pi),
        (-110.0, 5.6, 0.0),
        (190.0, 5.6, 0.0),
        (255.0, -5.6, Float.pi),
        (345.0, 5.6, 0.0),
        (-155.6, 80.0, 0.0),
        (144.4, -80.0, Float.pi),
        (5.6, -80.0, 0.0)
    ]

    static let parkedKinds: [CarKind] = [
        .coupe, .sedan, .pickup, .convertible,
        .pickup, .buggy, .convertible, .taxi,
        .motorcycle, .van, .muscle, .buggy,
        .sedan, .taxi, .convertible, .pickup,
        .muscle, .taxi, .van, .police,
        .buggy, .motorcycle, .coupe, .sedan,
        .pickup, .convertible, .police, .taxi,
        .van, .muscle, .buggy, .motorcycle,
        .sedan,
        // M22 27 extra parked cars.
        .sedan, .taxi, .van, .coupe, .pickup, .convertible, .muscle, .buggy, .police,
        .motorcycle, .sedan, .taxi, .van, .coupe, .pickup, .convertible, .muscle, .buggy,
        .police, .sedan, .taxi, .van, .coupe, .pickup, .convertible, .muscle, .buggy
    ]

    /// M6 traffic entries: (kind, route index, target waypoint, start metres
    /// along the segment before that waypoint). Eighteen cars over nine loops
    /// cover every kind; the first sedan cruises the coastal road by the start.
    static let trafficEntries: [(kind: CarKind, route: Int, waypoint: Int, along: Float)] = [
        (.sedan, 1, 1, 100.0),
        (.coupe, 1, 3, 40.0),
        (.pickup, 4, 2, 250.0),
        (.convertible, 4, 0, 40.0),
        (.pickup, 0, 1, 240.0),
        (.convertible, 0, 3, 80.0),
        (.sedan, 2, 1, 30.0),
        (.coupe, 2, 3, 120.0),
        (.pickup, 3, 1, 70.0),
        (.convertible, 3, 3, 20.0),
        (.sedan, 5, 1, 90.0),
        (.coupe, 5, 3, 50.0),
        (.sedan, 6, 1, 55.0),
        (.coupe, 6, 3, 25.0),
        (.pickup, 7, 1, 35.0),
        (.convertible, 7, 3, 65.0),
        (.sedan, 8, 1, 15.0),
        (.coupe, 8, 3, 80.0),
        // M11 traffic mix: every new class drives the same lane loops.
        (.taxi, 0, 2, 60.0),
        (.motorcycle, 2, 2, 70.0),
        (.van, 3, 2, 90.0),
        (.muscle, 5, 2, 80.0),
        (.police, 6, 2, 100.0),
        (.buggy, 7, 2, 130.0),
        (.taxi, 8, 2, 110.0),
        (.motorcycle, 4, 2, 60.0)
    ]

    init(world: CityCollisionWorld) {
        let routeList = CarWorld.defaultRoutes()
        self.routes = routeList
        self.trafficTime = 0.0
        var built: [WorldCar] = []
        built.reserveCapacity(CarWorld.parkedSpots.count + CarWorld.trafficEntries.count)

        for (index, spot) in CarWorld.parkedSpots.enumerated() {
            let kind = M16TrafficLifeRules.parkedKind(forX: spot.x, z: spot.z, index: index)
            let definition = CarCatalog.definition(for: kind)
            let state = VehiclePhysics.initialState(
                definition: definition,
                position: SIMD2<Float>(spot.x, spot.z),
                yaw: spot.yaw,
                world: world
            )
            var car = WorldCar(
                kind: kind,
                state: state,
                parked: true,
                routeIndex: -1,
                waypointIndex: 0
            )
            // Parked cars around the beach and city show varied wear: most are
            // clean, some are dented, a few have heavier panel damage.
            if index >= 4 && index % 5 == 2 {
                var wear = VehicleDamageState()
                wear.applyImpact(0.20 + Float(index % 3) * 0.07, zone: index % 2 == 0 ? .side : .front)
                if index % 10 == 7 {
                    wear.applyImpact(0.26, zone: .rear)
                }
                car.damageState = wear
                car.damage = wear.damage
            } else if index >= 4 && index % 9 == 4 {
                var wear = VehicleDamageState()
                wear.applyImpact(0.12, zone: .front)
                car.damageState = wear
                car.damage = wear.damage
            }
            built.append(car)
        }

        for entry in CarWorld.trafficEntries {
            guard entry.route >= 0, entry.route < routeList.count else { continue }
            let route = routeList[entry.route]
            guard !route.isEmpty else { continue }
            let wpIndex = ((entry.waypoint % route.count) + route.count) % route.count
            let prevIndex = (wpIndex - 1 + route.count) % route.count
            let prev = route[prevIndex]
            let next = route[wpIndex]
            let to = next - prev
            let segLength = simd_length(to)
            let dir = segLength > 0.001 ? to / segLength : SIMD2<Float>(1.0, 0.0)
            let along = min(max(entry.along.isFinite ? entry.along : 0.0, 0.0), max(segLength - 8.0, 0.0))
            let start = prev + dir * along
            let yaw: Float = segLength > 0.001 ? atan2f(dir.x, dir.y) : 0.0
            let definition = CarCatalog.definition(for: entry.kind)
            let state = VehiclePhysics.initialState(
                definition: definition,
                position: start,
                yaw: yaw,
                world: world
            )
            built.append(WorldCar(
                kind: entry.kind,
                state: state,
                parked: false,
                routeIndex: entry.route,
                waypointIndex: wpIndex
            ))
        }
        self.cars = built
    }

    var count: Int { cars.count }

    var parkedCount: Int {
        cars.filter { $0.parked }.count
    }

    var trafficCount: Int {
        cars.filter { !$0.parked }.count
    }

    /// Nearest car the player can enter. Moving traffic is skipped unless
    /// `requireStopped` is false; the driven car is always excluded.
    func nearestCar(
        to point: SIMD2<Float>,
        excluding drivenIndex: Int? = nil,
        requireStopped: Bool = true
    ) -> Int? {
        guard point.x.isFinite, point.y.isFinite else { return nil }
        var bestIndex: Int? = nil
        var bestDistance: Float = Float.greatestFiniteMagnitude
        for (index, car) in cars.enumerated() {
            if let excluded = drivenIndex, index == excluded { continue }
            if requireStopped && abs(car.state.speed) > 0.9 && !car.parked { continue }
            // A traffic driver who is still panicking cannot be pulled out yet.
            if !car.parked && requireStopped && car.theftReaction > 0.0 { continue }
            let dx = car.state.position.x - point.x
            let dz = car.state.position.z - point.y
            let distance = sqrtf(dx * dx + dz * dz)
            if distance <= car.definition.entryRange && distance < bestDistance {
                bestDistance = distance
                bestIndex = index
            }
        }
        return bestIndex
    }

    /// Entering a car zeros its motion and turns it into a parked car, so a
    /// stopped traffic car does not drive off while the player is inside.
    mutating func enterCar(_ index: Int) -> VehicleState? {
        guard index >= 0, index < cars.count else { return nil }
        let wasTraffic = !cars[index].parked
        cars[index].parked = true
        cars[index].turnSignal = .none
        cars[index].routeIndex = -1
        cars[index].state.velocity = SIMD2<Float>(0.0, 0.0)
        cars[index].state.speed = 0.0
        cars[index].state.steering = 0.0
        cars[index].state.braking = false
        cars[index].state.throttle = 0.0
        cars[index].state.handbrake = false
        cars[index].state.gear = 1
        cars[index].state.rpm = cars[index].definition.engineClass.idleRPM
        cars[index].state.slipAngle = 0.0
        cars[index].state.riderLean = 0.0
        cars[index].state.engineStalled = VehicleDamageRules.effects(for: cars[index].damageState).engineDead
        cars[index].reaction = .none
        cars[index].reactionHold = 0.0
        cars[index].theftReaction = 0.0
        cars[index].theftFleeTime = 0.0
        cars[index].theftPullOutReady = false
        cars[index].overtakeActive = false
        cars[index].overtakeOffset = 0.0
        cars[index].overtakeTime = 0.0
        cars[index].stuckTime = 0.0
        if wasTraffic {
            // Pulling the driver out of a traffic car and driving away is a
            // stolen car: the caller reports the crime for the wanted star.
            cars[index].stolenByPlayer = true
        }
        return cars[index].state
    }

    /// Leaving a car keeps it parked with no stored motion.
    mutating func leaveCar(_ index: Int, state: VehicleState) {
        guard index >= 0, index < cars.count else { return }
        var parkedState = state
        parkedState.velocity = SIMD2<Float>(0.0, 0.0)
        parkedState.speed = 0.0
        parkedState.braking = false
        parkedState.throttle = 0.0
        parkedState.bodyPitch = 0.0
        parkedState.bodyRoll = 0.0
        parkedState.suspension = 0.0
        parkedState.suspensionVelocity = 0.0
        cars[index].state = parkedState
        cars[index].parked = true
        cars[index].routeIndex = -1
    }

    mutating func setDrivenState(_ index: Int, state: VehicleState) {
        guard index >= 0, index < cars.count else { return }
        cars[index].state = state
    }

    // MARK: - M7 damage, repair and owned car spawning

    static let maxDamageSpeedLoss: Float = 0.34
    static let maxDamageAccelLoss: Float = 0.30

    static func clampedDamage(_ value: Float) -> Float {
        guard value.isFinite else { return 0.0 }
        return min(max(value, 0.0), 1.0)
    }

    static func speedScale(forDamage damage: Float) -> Float {
        1.0 - CarWorld.maxDamageSpeedLoss * clampedDamage(damage)
    }

    static func accelScale(forDamage damage: Float) -> Float {
        1.0 - CarWorld.maxDamageAccelLoss * clampedDamage(damage)
    }

    /// A damaged car keeps its body and grip but loses top speed and engine
    /// punch. At full damage it still drives at 66% top speed.
    static func performanceDefinition(_ def: CarDefinition, damage: Float) -> CarDefinition {
        let d = clampedDamage(damage)
        let speedScale = CarWorld.speedScale(forDamage: d)
        let accelScale = CarWorld.accelScale(forDamage: d)
        return CarDefinition(
            kind: def.kind, name: def.name, mass: def.mass,
            maxSpeed: def.maxSpeed * speedScale,
            reverseSpeed: def.reverseSpeed * speedScale,
            engineAccel: def.engineAccel * accelScale,
            brakeDecel: def.brakeDecel, wheelbase: def.wheelbase,
            maxSteerAngle: def.maxSteerAngle, steerRate: def.steerRate,
            steeringReturnRate: def.steeringReturnRate,
            dryLateralGrip: def.dryLateralGrip,
            wetGripMultiplier: def.wetGripMultiplier,
            aeroDrag: def.aeroDrag, rollingResistance: def.rollingResistance,
            pitchGain: def.pitchGain, rollGain: def.rollGain,
            halfLength: def.halfLength, halfWidth: def.halfWidth,
            bodyHeight: def.bodyHeight, wheelRadius: def.wheelRadius,
            openTop: def.openTop, headlightY: def.headlightY,
            taillightY: def.taillightY, collisionRadius: def.collisionRadius,
            gears: def.gears, suspensionTravel: def.suspensionTravel,
            driftTendency: def.driftTendency, engineClass: def.engineClass
        )
    }

    func driveDefinition(for index: Int) -> CarDefinition {
        guard index >= 0, index < cars.count else { return CarCatalog.definition(for: .sedan) }
        let car = cars[index]
        return CarWorld.performanceDefinition(car.definition, damage: car.damage)
    }

    mutating func addDamage(_ index: Int, amount: Float, zone: VehicleImpactZone = .front) {
        guard index >= 0, index < cars.count, amount.isFinite, amount > 0.0 else { return }
        cars[index].damageState.applyImpact(amount, zone: zone)
        cars[index].damage = cars[index].damageState.damage
    }

    /// Replaces the detailed damage state of a car (used by collision damage,
    /// fire/wreck transitions and the M11 self-test).
    mutating func setDamage(_ index: Int, state: VehicleDamageState) {
        guard index >= 0, index < cars.count else { return }
        cars[index].damageState = state
        cars[index].damage = VehicleDamageState.clamp01(state.damage)
    }

    /// Clears damage on a car. Returns the damage that was repaired.
    @discardableResult
    mutating func repair(_ index: Int) -> Float {
        guard index >= 0, index < cars.count else { return 0.0 }
        let previous = cars[index].damage
        cars[index].damage = 0.0
        cars[index].damageState = VehicleDamageState()
        return previous
    }

    /// True when a first-time theft of this car should add wanted stars.
    func theftAddsWanted(at index: Int) -> Bool {
        guard index >= 0, index < cars.count else { return false }
        return !cars[index].stolenByPlayer
    }

    /// M13 bullet hit on a car. Applies part damage and returns what changed.
    @discardableResult
    mutating func applyBulletHit(index: Int, part: CarBulletPart, seed: Int) -> CarBulletResult? {
        guard index >= 0, index < cars.count else { return nil }
        var state = cars[index].damageState
        var punctured = cars[index].puncturedTyres
        var lamp = cars[index].lampBroken
        let result = CarBulletRules.resolve(
            part: part, definition: cars[index].definition,
            state: &state, punctured: &punctured, lampBroken: &lamp, seed: seed
        )
        cars[index].damageState = state
        cars[index].damage = state.damage
        cars[index].puncturedTyres = punctured
        cars[index].lampBroken = lamp
        return result
    }

    /// Number of parked cars with visible wear from the starting population.
    var wornParkedCount: Int {
        cars.filter { $0.parked && $0.damage > 0.05 }.count
    }

    /// Candidate parking spots beside the player, then ahead and behind.
    static func spawnCandidates(near point: SIMD2<Float>, yaw: Float, definition: CarDefinition) -> [SIMD2<Float>] {
        let right = VehiclePhysics.right(yaw: yaw)
        let forward = VehiclePhysics.forward(yaw: yaw)
        let side = definition.halfWidth + 1.55
        let end = definition.halfLength + 1.9
        return [
            point + right * side,
            point - right * side,
            point + forward * end,
            point - forward * end,
            point + right * (side + 1.3),
            point - right * (side + 1.3),
            point + forward * (end + 1.6),
            point - forward * (end + 1.6)
        ]
    }

    func canPark(kind: CarKind, at candidate: SIMD2<Float>, yaw: Float, world: CityCollisionWorld, excluding: Int?) -> Bool {
        guard candidate.x.isFinite, candidate.y.isFinite else { return false }
        guard candidate.x > -CityPlan.worldLimit + 3.0, candidate.x < CityPlan.worldLimit - 3.0 else { return false }
        guard candidate.y > CityPlan.shoreMinZ + 3.0, candidate.y < CityPlan.worldLimit - 3.0 else { return false }
        let def = CarCatalog.definition(for: kind)
        let state = VehiclePhysics.initialState(definition: def, position: candidate, yaw: yaw, world: world)
        if VehiclePhysics.hasBuildingCollision(state: state, definition: def, world: world) { return false }
        if !isPointClear(point: candidate, radius: def.collisionRadius + 0.55, excluding: excluding) { return false }
        // Keep a walking gap around the driver door.
        let side = VehiclePhysics.right(yaw: yaw) * (def.halfWidth + 1.25)
        if world.isPointBlocked(
            x: candidate.x + side.x, y: state.position.y + 0.9, z: candidate.y + side.y, margin: 0.2
        ) { return false }
        if world.isPointBlocked(
            x: candidate.x - side.x, y: state.position.y + 0.9, z: candidate.y - side.y, margin: 0.2
        ) { return false }
        return true
    }

    /// Adds a new parked car near a point. Returns its index, or nil when no
    /// clear spot is found.
    mutating func spawnParkedCar(
        kind: CarKind,
        near point: SIMD2<Float>,
        yaw: Float,
        world: CityCollisionWorld
    ) -> Int? {
        guard point.x.isFinite, point.y.isFinite else { return nil }
        let def = CarCatalog.definition(for: kind)
        for candidate in CarWorld.spawnCandidates(near: point, yaw: yaw, definition: def) {
            guard canPark(kind: kind, at: candidate, yaw: yaw, world: world, excluding: nil) else { continue }
            let state = VehiclePhysics.initialState(definition: def, position: candidate, yaw: yaw, world: world)
            cars.append(WorldCar(kind: kind, state: state, parked: true, routeIndex: -1, waypointIndex: 0))
            return cars.count - 1
        }
        return nil
    }

    /// Moves an already spawned parked car to a clear spot near a point. The
    /// car keeps its damage. Returns false if no clear spot is found.
    mutating func relocateParkedCar(
        _ index: Int,
        near point: SIMD2<Float>,
        yaw: Float,
        world: CityCollisionWorld
    ) -> Bool {
        guard index >= 0, index < cars.count, point.x.isFinite, point.y.isFinite else { return false }
        let kind = cars[index].kind
        let def = CarCatalog.definition(for: kind)
        for candidate in CarWorld.spawnCandidates(near: point, yaw: yaw, definition: def) {
            guard canPark(kind: kind, at: candidate, yaw: yaw, world: world, excluding: index) else { continue }
            var state = VehiclePhysics.initialState(definition: def, position: candidate, yaw: yaw, world: world)
            state.position = SIMD3<Float>(state.position.x, state.position.y, state.position.z)
            cars[index].state = state
            cars[index].parked = true
            cars[index].routeIndex = -1
            cars[index].state.speed = 0.0
            cars[index].state.velocity = SIMD2<Float>(0.0, 0.0)
            return true
        }
        return false
    }

    /// Collision circles for every car except `excluding`, three probes per
    /// car (front, centre, rear) with the car's collision radius. The append
    /// form lets the renderer fill one reusable buffer each frame.
    func obstacles(excluding excludedIndex: Int?) -> [VehicleObstacle] {
        var result: [VehicleObstacle] = []
        result.reserveCapacity(cars.count * 3)
        appendObstacles(excluding: excludedIndex, to: &result)
        return result
    }

    func appendObstacles(excluding excludedIndex: Int?, to result: inout [VehicleObstacle]) {
        if result.capacity < cars.count * 3 {
            result.reserveCapacity(cars.count * 3)
        }
        for (index, car) in cars.enumerated() {
            if let excluded = excludedIndex, index == excluded { continue }
            let def = car.definition
            let radius = max(def.collisionRadius, 0.3)
            let center = SIMD2<Float>(car.state.position.x, car.state.position.z)
            for offset in VehiclePhysics.probeOffsets(definition: def, yaw: car.state.yaw) {
                result.append(VehicleObstacle(center: center + offset, radius: radius))
            }
        }
    }

    /// True when a point with `radius` is outside every car except `excluding`.
    func isPointClear(point: SIMD2<Float>, radius: Float = 0.4, excluding excludedIndex: Int?) -> Bool {
        guard point.x.isFinite, point.y.isFinite else { return false }
        let r = max(radius, 0.1)
        for (index, car) in cars.enumerated() {
            if let excluded = excludedIndex, index == excluded { continue }
            let def = car.definition
            let carRadius = max(def.collisionRadius, 0.3)
            let center = SIMD2<Float>(car.state.position.x, car.state.position.z)
            let minDist = r + carRadius
            for offset in VehiclePhysics.probeOffsets(definition: def, yaw: car.state.yaw) {
                let p = center + offset
                let dx = point.x - p.x
                let dz = point.y - p.y
                if dx * dx + dz * dz < minDist * minDist {
                    return false
                }
            }
        }
        return true
    }

    /// Consumes traffic honk and police-report events since the last call.
    mutating func consumeTrafficEvents() -> (honks: Int, reports: Int) {
        let result = (honks: pendingTrafficHonks, reports: pendingTrafficReports)
        pendingTrafficHonks = 0
        pendingTrafficReports = 0
        return result
    }

    /// Snaps a point onto the nearest road grid line so streamed chunks and
    /// traffic routes agree about the road edges.
    static func clampedToRoadNetwork(_ point: SIMD2<Float>) -> SIMD2<Float> {
        guard point.x.isFinite, point.y.isFinite else { return SIMD2<Float>(0.0, 0.0) }
        let limit = CityPlan.worldLimit - routeInset
        let minZ = CityPlan.shoreMinZ + routeInset
        let x = min(max(point.x, -limit), limit)
        let z = min(max(point.y, minZ), limit)
        let nx = min(max(nearestRoadLine(x), -limit), limit)
        let nz = min(max(nearestRoadLine(z), minZ), limit)
        if abs(x - nx) <= abs(z - nz) {
            return SIMD2<Float>(nx, z)
        }
        return SIMD2<Float>(x, nz)
    }

    /// Starts the traffic-driver reaction when the player stands beside a
    /// stopped traffic car. The driver panics and honks, then either gets
    /// pulled out or speeds away.
    mutating func startTrafficTheftReaction(at index: Int, seed: Int = 0) -> Bool {
        guard index >= 0, index < cars.count else { return false }
        guard !cars[index].parked, !cars[index].stolenByPlayer else { return false }
        guard cars[index].theftReaction <= 0.0, !cars[index].theftPullOutReady else { return false }
        let outcome = TrafficTheftRules.outcome(seed: seed &+ index)
        cars[index].theftReaction = TrafficTheftRules.reactionTime
        cars[index].theftFleeTime = outcome == .flee ? 3.2 : 0.0
        cars[index].theftPullOutReady = false
        cars[index].reaction = .honk
        cars[index].reactionHold = TrafficTheftRules.reactionTime
        cars[index].stuckTime = 0.0
        pendingTrafficHonks += 1
        return true
    }

    /// Marks a stopped traffic car as pulled out so the player can take it.
    mutating func markTrafficPulledOut(at index: Int) {
        guard index >= 0, index < cars.count, !cars[index].parked else { return }
        cars[index].theftReaction = 0.0
        cars[index].theftPullOutReady = true
        cars[index].theftFleeTime = 0.0
        cars[index].reaction = .none
    }

    /// True if the adjacent lane is clear for a slow overtake.
    private func laneClearForOvertake(
        index: Int,
        center: SIMD2<Float>,
        incomingDir: SIMD2<Float>,
        laneShiftDir: SIMD2<Float>,
        definition: CarDefinition
    ) -> Bool {
        let probe = center + incomingDir * max(7.0, definition.halfLength + 4.5)
            + laneShiftDir * (M11TrafficAI.overtakeLateral * 0.75)
        let probeRadius = max(definition.collisionRadius, 0.3)
        for (otherIndex, other) in cars.enumerated() where otherIndex != index {
            let oc = SIMD2<Float>(other.state.position.x, other.state.position.z)
            let otherDef = other.definition
            let otherRadius = max(otherDef.collisionRadius, 0.3)
            let minDist = probeRadius + otherRadius + 0.5
            let dx = oc.x - probe.x
            let dz = oc.y - probe.y
            if dx * dx + dz * dz < minDist * minDist { return false }
            let rel = oc - center
            let ahead = simd_dot(rel, incomingDir)
            let lateralToOvertakePath = abs(simd_dot(rel, laneShiftDir) - M11TrafficAI.overtakeLateral)
            if ahead > -2.0 && ahead < 16.0 && lateralToOvertakePath < 2.05 {
                return false
            }
        }
        return true
    }

    /// Advances traffic cars. Traffic follows lane loops, keeps distance,
    /// stops at red lights, waits when a lane is blocked and makes a slow
    /// overtake when the next lane is clear. No car can teleport or overlap
    /// another car. The driven car and parked cars are left alone by the AI.
    mutating func updateTraffic(
        drivenCarIndex: Int?,
        deltaTime: Float,
        world: CityCollisionWorld,
        raining: Bool,
        playerPosition: SIMD2<Float>? = nil,
        extraObstacles: [VehicleObstacle] = [],
        wantedStars: Int = 0,
        playerOnFoot: Bool = true,
        playerSpeed: Float = 0.0,
        updateFrame: UInt64? = nil,
        quality: GraphicsQuality = .high,
        updateFocus: SIMD2<Float>? = nil
    ) {
        let dt: Float = deltaTime.isFinite ? min(max(deltaTime, 0.0), 0.1) : 0.0
        guard dt > 0.0, count > 1 else { return }
        trafficTime += dt
        if !trafficTime.isFinite {
            trafficTime = 0.0
        } else if trafficTime >= CarWorld.trafficSignalPeriod {
            trafficTime = trafficTime.truncatingRemainder(dividingBy: CarWorld.trafficSignalPeriod)
        }
        let allObstacles = obstacles(excluding: nil) + extraObstacles
        let signalTime = trafficTime
        let laneOffset = CarWorld.trafficLaneOffset

        // Advance driver reaction and theft timers once per frame.
        for timerIndex in cars.indices where !cars[timerIndex].parked {
            if cars[timerIndex].reactionHold > 0.0 {
                cars[timerIndex].reactionHold = max(0.0, cars[timerIndex].reactionHold - dt)
                if cars[timerIndex].reactionHold == 0.0 && cars[timerIndex].theftReaction <= 0.0 {
                    cars[timerIndex].reaction = .none
                }
            }
            if cars[timerIndex].theftReaction > 0.0 {
                cars[timerIndex].theftReaction = max(0.0, cars[timerIndex].theftReaction - dt)
                if cars[timerIndex].theftReaction == 0.0 {
                    if cars[timerIndex].theftFleeTime > 0.0 {
                        cars[timerIndex].reaction = .swerve
                        cars[timerIndex].reactionHold = cars[timerIndex].theftFleeTime
                    } else {
                        cars[timerIndex].theftPullOutReady = true
                        cars[timerIndex].reaction = .none
                    }
                }
            } else if cars[timerIndex].theftFleeTime > 0.0 {
                cars[timerIndex].theftFleeTime = max(0.0, cars[timerIndex].theftFleeTime - dt)
            }
        }

        for index in cars.indices {
            if let driven = drivenCarIndex, index == driven { continue }
            if cars[index].parked { continue }
            let routeIndex = cars[index].routeIndex
            guard routeIndex >= 0, routeIndex < routes.count else { continue }
            let route = routes[routeIndex]
            guard route.count >= 2 else { continue }

            var car = cars[index]
            var loopDt = dt
            if let frame = updateFrame {
                let focus = updateFocus ?? playerPosition ?? SIMD2<Float>(car.state.position.x, car.state.position.z)
                let dx = car.state.position.x - focus.x
                let dz = car.state.position.z - focus.y
                let distanceSq = dx * dx + dz * dz
                let rawTier = M22UpdateRules.tier(distanceSq: distanceSq, quality: quality)
                let tier = M22UpdateRules.promote(tier: rawTier, distanceSq: distanceSq)
                let multiplier = M22UpdateRules.stepMultiplier(tier: tier, frame: frame, serial: index)
                if multiplier == 0 { continue }
                loopDt = M22UpdateRules.accumulatedDelta(deltaTime: dt, multiplier: multiplier)
            }
            // Inner shadow: the whole car update below uses the stepped dt.
            let dt = loopDt
            let oldState = car.state
            let oldWaypoint = car.waypointIndex
            let def = car.definition
            let center = SIMD2<Float>(car.state.position.x, car.state.position.z)
            var wpIndex = ((car.waypointIndex % route.count) + route.count) % route.count
            var target = route[wpIndex]
            var toTarget = target - center
            var distance = simd_length(toTarget)
            // Turn begins a few metres before the junction centre so the arc
            // stays inside the 14 m road width at the speed limit.
            if distance < 4.5 {
                wpIndex = (wpIndex + 1) % route.count
                target = route[wpIndex]
                toTarget = target - center
                distance = simd_length(toTarget)
            }
            let prevIndex = (wpIndex - 1 + route.count) % route.count
            let incomingVec = route[wpIndex] - route[prevIndex]
            let incomingLen = simd_length(incomingVec)
            let incomingDir: SIMD2<Float> = incomingLen > 0.001
                ? incomingVec / incomingLen
                : VehiclePhysics.forward(yaw: car.state.yaw)
            // The corner point sits 3 m from the intersection centre line.
            let intersection = SIMD2<Float>(
                CarWorld.nearestRoadLine(target.x),
                CarWorld.nearestRoadLine(target.y)
            )
            let incomingRight = SIMD2<Float>(-incomingDir.y, incomingDir.x)
            let laneShiftDir = -incomingRight
            let stopPointBase = intersection - incomingDir * (CityPlan.roadStripWidth + def.halfLength)
                + incomingRight * laneOffset
            let stopGap = simd_dot(stopPointBase - center, incomingDir)
            let lightState = CarWorld.signalState(axis: CarWorld.axis(forDirection: incomingDir), time: signalTime)
            var mustStop = M9TrafficRules.shouldQueue(red: lightState == .red, stopGap: stopGap, speed: car.state.speed)
            if lightState == .yellow && stopGap > 5.0 { mustStop = true }
            // If already across the line, clear the junction instead of stopping in it.
            if stopGap < -1.0 { mustStop = false }

            // Smooth the lateral overtake offset and steer for the shifted lane.
            let desiredOffset: Float = car.overtakeActive ? M11TrafficAI.overtakeLateral : 0.0
            car.overtakeOffset = M11TrafficAI.nextOvertakeOffset(
                current: car.overtakeOffset, target: desiredOffset, deltaTime: dt
            )
            let laneTarget = target + laneShiftDir * car.overtakeOffset
            let stopPoint = stopPointBase + laneShiftDir * car.overtakeOffset

            let steerTarget = mustStop ? stopPoint : laneTarget
            let toSteer = steerTarget - center
            let steerDistance = simd_length(toSteer)
            let targetYaw: Float = steerDistance > 0.001 ? atan2f(toSteer.x, toSteer.y) : car.state.yaw
            let yawError = VehiclePhysics.wrapAngle(targetYaw - car.state.yaw)
            // Positive yawError means the target is to the right on screen.
            // Yaw turns negative for a right turn, so steering opposes it.
            let steerInput = min(max(-yawError * 1.8, -0.85), 0.85)

            let forward = VehiclePhysics.forward(yaw: car.state.yaw)
            let right = VehiclePhysics.right(yaw: car.state.yaw)
            let radius = max(def.collisionRadius, 0.3)
            let frontProbe = center + forward * def.halfLength

            var desired = M9TrafficRules.cornerSpeed(
                distanceToCorner: distance,
                turnAmount: min(abs(yawError) / 0.75, 1.0)
            )
            if mustStop {
                if stopGap <= 0.4 {
                    desired = 0.0
                } else {
                    desired = min(desired, max(0.0, stopGap - 0.4) * 0.85)
                }
            }

            // Traffic reacts to the player on foot or in a car: brake, honk,
            // swerve, and report at high wanted levels.
            var reactionEvent: TrafficReaction = .none
            if let player = playerPosition {
                let toPlayerCentre = player - center
                let playerDistance = simd_length(toPlayerCentre)
                let playerLateral = abs(simd_dot(toPlayerCentre, right))
                if playerDistance <= M11TrafficAI.maxReportRange + def.halfLength && playerLateral < 3.2 {
                    let relSpeed = max(
                        abs(car.state.speed) - (playerOnFoot ? 0.0 : max(playerSpeed, 0.0)),
                        0.0
                    )
                    let selected = M11TrafficAI.reaction(
                        distance: max(playerDistance - def.halfLength, 0.0),
                        relativeSpeed: relSpeed,
                        wantedStars: wantedStars,
                        seed: index &+ Int(signalTime * 10.0)
                    )
                    if car.reactionHold <= 0.0 && selected != .none {
                        reactionEvent = selected
                        car.reaction = selected
                        car.reactionHold = M11TrafficAI.reactionHoldTime
                        if selected == .honk { pendingTrafficHonks += 1 }
                        if selected == .report { pendingTrafficReports += 1 }
                    }
                }
                // Always slow or stop for the player on foot in the lane ahead.
                if playerOnFoot {
                    let toPlayer = player - frontProbe
                    let ahead = simd_dot(toPlayer, forward)
                    let lateral = abs(simd_dot(toPlayer, right))
                    let safeGap = CarWorld.trafficStopDistance
                    if ahead > 0.0 && ahead < safeGap + 7.0 && lateral < 1.6 {
                        let excess = max(0.0, ahead - safeGap)
                        desired = min(desired, excess * 0.85)
                    }
                }
            }
            switch reactionEvent {
            case .brake:
                desired = min(desired, 2.0)
            case .swerve:
                desired = min(desired, 3.2)
            case .report, .honk, .none:
                break
            }

            // Keep distance from cars, police cars and roadblocks ahead in the lane.
            let selfStart = index * 3
            let selfEnd = selfStart + 3
            let lookAhead = 6.5 + max(car.state.speed, 0.0) * 0.85
            var gapAhead: Float = 999.0
            for (obsIndex, obstacle) in allObstacles.enumerated() {
                if obsIndex >= selfStart && obsIndex < selfEnd { continue }
                let toOther = obstacle.center - frontProbe
                let ahead = simd_dot(toOther, forward)
                guard ahead > 0.0, ahead < lookAhead else { continue }
                let lateral = abs(simd_dot(toOther, right))
                guard lateral < radius + obstacle.radius + 0.22 else { continue }
                let gap = ahead - (radius + obstacle.radius)
                gapAhead = min(gapAhead, gap)
                desired = min(desired, M9TrafficRules.followSpeed(gap: gap, currentSpeed: max(car.state.speed, 0.0)))
            }

            // Blocked-lane logic: wait for a moment, then make a slow overtake
            // only when the next lane is clear and the car is not at a signal.
            let carSpeed = max(car.state.speed, 0.0)
            let blockedNow = gapAhead <= M11TrafficAI.minCenterGap
            if car.theftPullOutReady {
                // The driver is out of the car; it waits to be stolen.
                desired = 0.0
                car.stuckTime = 0.0
                car.overtakeActive = false
            } else if car.theftReaction > 0.0 {
                desired = 0.0
                car.stuckTime = 0.0
                car.overtakeActive = false
            } else if car.theftFleeTime > 0.0 {
                desired = max(desired, TrafficTheftRules.fleeSpeed)
                car.stuckTime = 0.0
                car.overtakeActive = false
            } else {
                if blockedNow {
                    car.stuckTime = min(car.stuckTime + dt, 8.0)
                    let laneClear = laneClearForOvertake(
                        index: index, center: center, incomingDir: incomingDir,
                        laneShiftDir: laneShiftDir, definition: def
                    )
                    let decision = M11TrafficAI.decision(
                        blockedTime: car.stuckTime,
                        gap: gapAhead,
                        speed: carSpeed,
                        laneClear: laneClear && !mustStop
                    )
                    switch decision.maneuver {
                    case .wait:
                        desired = min(desired, max(0.0, gapAhead) * 0.8)
                        if gapAhead <= 0.4 { desired = 0.0 }
                    case .overtakeSlow:
                        if !car.overtakeActive {
                            car.overtakeActive = true
                            car.overtakeTime = 0.0
                            pendingTrafficHonks += 1
                        }
                        desired = min(max(desired, 0.6), M11TrafficAI.overtakeSpeed)
                    case .cruise:
                        break
                    }
                } else {
                    car.stuckTime = max(car.stuckTime - dt * 2.0, 0.0)
                }
                if car.overtakeActive {
                    car.overtakeTime += dt
                    if car.overtakeTime >= 3.2 {
                        car.overtakeActive = false
                        car.overtakeTime = 0.0
                    } else {
                        desired = max(desired, M11TrafficAI.overtakeSpeed)
                        desired = min(desired, 4.4)
                    }
                }
            }

            var dynamicObstacles: [VehicleObstacle] = []
            dynamicObstacles.reserveCapacity(max(allObstacles.count - 3, 0))
            for (obsIndex, obstacle) in allObstacles.enumerated() {
                if obsIndex >= selfStart && obsIndex < selfEnd { continue }
                dynamicObstacles.append(obstacle)
            }

            var input = VehicleInput()
            input.steering = steerInput
            let currentSpeed = car.state.speed
            if desired <= 0.02 {
                input.brake = currentSpeed > 0.15
                input.throttle = 0.0
            } else if currentSpeed > desired + 0.55 {
                if desired < 0.6 {
                    input.brake = true
                } else {
                    input.throttle = -min(0.75, max(0.35, (currentSpeed - desired) * 0.35))
                }
            } else if currentSpeed < desired - 0.25 {
                input.throttle = min(0.85, 0.35 + (desired - currentSpeed) * 0.25)
            } else {
                input.throttle = 0.12
            }

            let updated = VehiclePhysics.update(
                state: car.state,
                input: input,
                deltaTime: dt,
                definition: def,
                world: world,
                obstacles: dynamicObstacles,
                raining: raining,
                damage: car.damageState
            )
            // Reject any step that teleports or overlaps another car.
            let newCenter = SIMD2<Float>(updated.position.x, updated.position.z)
            let stepDistance = simd_length(newCenter - center)
            let maxStep = M11TrafficAI.maxAllowedStep(
                speed: max(abs(updated.speed), abs(oldState.speed)),
                deltaTime: dt,
                limit: max(def.maxSpeed, CarWorld.trafficSpeed)
            )
            var rejected = stepDistance > maxStep + 0.03
            if !rejected {
                for (otherIndex, other) in cars.enumerated() where otherIndex != index && otherIndex != drivenCarIndex {
                    let otherDef = other.definition
                    let oc = SIMD2<Float>(other.state.position.x, other.state.position.z)
                    if M11TrafficAI.overlaps(
                        centerA: newCenter, yawA: updated.yaw,
                        halfLengthA: def.halfLength, radiusA: def.collisionRadius,
                        centerB: oc, yawB: other.state.yaw,
                        halfLengthB: otherDef.halfLength, radiusB: otherDef.collisionRadius,
                        margin: 0.15
                    ) {
                        rejected = true
                        break
                    }
                }
            }
            if rejected {
                var safeState = oldState
                safeState.velocity = SIMD2<Float>(0.0, 0.0)
                safeState.speed = 0.0
                safeState.slipAngle = 0.0
                safeState.braking = true
                safeState.throttle = 0.0
                safeState.rpm = def.engineClass.idleRPM
                safeState.gear = 1
                car.state = safeState
                car.waypointIndex = oldWaypoint
            } else {
                car.state = updated
                car.waypointIndex = wpIndex
            }
            car.turnSignal = M9TrafficRules.turnSignal(
                yawError: yawError,
                steering: steerInput,
                speed: abs(car.state.speed)
            )
            cars[index] = car
        }
    }

    /// M9: number of moving traffic cars showing an indicator this frame.
    var turningSignalCount: Int {
        cars.filter { !$0.parked && $0.turnSignal != .none }.count
    }

    /// M9: parked cars placed along the beachfront coastal road.
    var beachfrontParkedCount: Int {
        var count = 0
        for (index, spot) in CarWorld.parkedSpots.enumerated() where spot.z < -430.0 {
            if index < cars.count && cars[index].parked { count += 1 }
        }
        return count
    }

    /// Minimap markers for all cars. The driven car is flagged.
    func markers(drivenCarIndex: Int?) -> [CarMarker] {
        var result: [CarMarker] = []
        result.reserveCapacity(cars.count)
        for (index, car) in cars.enumerated() {
            let driven = drivenCarIndex != nil && drivenCarIndex == index
            result.append(CarMarker(
                position: SIMD2<Float>(car.state.position.x, car.state.position.z),
                yaw: car.state.yaw,
                kind: car.kind,
                isDriven: driven,
                isTraffic: !car.parked && !driven
            ))
        }
        return result
    }
}
