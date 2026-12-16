import Foundation
import simd

/// One car in the world. Parked cars never move on their own; traffic cars
/// follow a fixed loop of waypoints on the inset road lanes.
struct WorldCar {
    var kind: CarKind
    var state: VehicleState
    var parked: Bool
    var routeIndex: Int
    var waypointIndex: Int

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

    static let trafficSpeed: Float = 5.6
    static let trafficTurnRate: Float = 1.5
    static let trafficStopDistance: Float = 5.5
    static let routeInset: Float = 2.4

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

    static func defaultRoutes() -> [[SIMD2<Float>]] {
        [
            routeWaypoints(blockMinX: -300.0, blockMaxX: -150.0, blockMinZ: -300.0, blockMaxZ: -150.0),
            routeWaypoints(blockMinX: 0.0, blockMaxX: 150.0, blockMinZ: 0.0, blockMaxZ: 150.0),
            routeWaypoints(blockMinX: -150.0, blockMaxX: 0.0, blockMinZ: -450.0, blockMaxZ: -300.0),
            routeWaypoints(blockMinX: 150.0, blockMaxX: 300.0, blockMinZ: -300.0, blockMaxZ: -150.0)
        ]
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
        (-5.6, 192.0, Float.pi)
    ]

    static let parkedKinds: [CarKind] = [
        .coupe, .sedan, .pickup, .convertible,
        .pickup, .sedan, .convertible, .coupe,
        .coupe, .sedan, .pickup, .convertible,
        .sedan, .pickup, .coupe, .convertible,
        .pickup, .coupe, .sedan, .convertible,
        .pickup, .coupe, .sedan, .convertible,
        .sedan
    ]

    /// Traffic entries: (kind, route index, first target waypoint index).
    static let trafficEntries: [(kind: CarKind, route: Int, waypoint: Int)] = [
        (.sedan, 0, 1),
        (.coupe, 1, 1),
        (.pickup, 2, 1),
        (.convertible, 3, 1),
        (.sedan, 0, 3),
        (.coupe, 1, 3)
    ]

    init(world: CityCollisionWorld) {
        let routeList = CarWorld.defaultRoutes()
        self.routes = routeList
        var built: [WorldCar] = []
        built.reserveCapacity(CarWorld.parkedSpots.count + CarWorld.trafficEntries.count)

        for (index, spot) in CarWorld.parkedSpots.enumerated() {
            let kind = CarWorld.parkedKinds.isEmpty
                ? CarKind.coupe
                : CarWorld.parkedKinds[index % CarWorld.parkedKinds.count]
            let definition = CarCatalog.definition(for: kind)
            let state = VehiclePhysics.initialState(
                definition: definition,
                position: SIMD2<Float>(spot.x, spot.z),
                yaw: spot.yaw,
                world: world
            )
            built.append(WorldCar(
                kind: kind,
                state: state,
                parked: true,
                routeIndex: -1,
                waypointIndex: 0
            ))
        }

        for entry in CarWorld.trafficEntries {
            guard entry.route >= 0, entry.route < routeList.count else { continue }
            let route = routeList[entry.route]
            guard !route.isEmpty else { continue }
            let wpIndex = ((entry.waypoint % route.count) + route.count) % route.count
            let prevIndex = (wpIndex - 1 + route.count) % route.count
            let start = route[prevIndex]
            let next = route[wpIndex]
            let to = next - start
            let yaw: Float = simd_length(to) > 0.001 ? atan2f(to.x, to.y) : 0.0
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
        cars[index].parked = true
        cars[index].routeIndex = -1
        cars[index].state.velocity = SIMD2<Float>(0.0, 0.0)
        cars[index].state.speed = 0.0
        cars[index].state.steering = 0.0
        cars[index].state.braking = false
        cars[index].state.throttle = 0.0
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

    /// Collision circles for every car except `excluding`, three probes per
    /// car (front, centre, rear) with the car's collision radius.
    func obstacles(excluding excludedIndex: Int?) -> [VehicleObstacle] {
        var result: [VehicleObstacle] = []
        result.reserveCapacity(cars.count * 3)
        for (index, car) in cars.enumerated() {
            if let excluded = excludedIndex, index == excluded { continue }
            let def = car.definition
            let radius = max(def.collisionRadius, 0.3)
            let center = SIMD2<Float>(car.state.position.x, car.state.position.z)
            for offset in VehiclePhysics.probeOffsets(definition: def, yaw: car.state.yaw) {
                result.append(VehicleObstacle(center: center + offset, radius: radius))
            }
        }
        return result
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

    /// Advances traffic cars. Traffic follows its loop, slows for cars ahead
    /// and stops for the player on foot. The driven car and parked cars are
    /// left alone by the AI (the caller updates the driven car).
    mutating func updateTraffic(
        drivenCarIndex: Int?,
        deltaTime: Float,
        world: CityCollisionWorld,
        raining: Bool,
        playerPosition: SIMD2<Float>? = nil
    ) {
        let dt: Float = deltaTime.isFinite ? min(max(deltaTime, 0.0), 0.1) : 0.0
        guard dt > 0.0, count > 1 else { return }
        let allObstacles = obstacles(excluding: nil)

        for index in cars.indices {
            if let driven = drivenCarIndex, index == driven { continue }
            if cars[index].parked { continue }
            let routeIndex = cars[index].routeIndex
            guard routeIndex >= 0, routeIndex < routes.count else { continue }
            let route = routes[routeIndex]
            guard !route.isEmpty else { continue }

            var car = cars[index]
            let def = car.definition
            let center = SIMD2<Float>(car.state.position.x, car.state.position.z)
            var wpIndex = ((car.waypointIndex % route.count) + route.count) % route.count
            var target = route[wpIndex]
            var toTarget = target - center
            var distance = simd_length(toTarget)
            if distance < 3.2 {
                wpIndex = (wpIndex + 1) % route.count
                target = route[wpIndex]
                toTarget = target - center
                distance = simd_length(toTarget)
            }
            let targetYaw: Float = distance > 0.001 ? atan2f(toTarget.x, toTarget.y) : car.state.yaw
            let yawError = VehiclePhysics.wrapAngle(targetYaw - car.state.yaw)
            // Positive yawError means the target is to the right on screen.
            // Yaw turns negative for a right turn, so steering opposes it.
            let steerInput = min(max(-yawError * 1.8, -0.85), 0.85)

            let forward = VehiclePhysics.forward(yaw: car.state.yaw)
            let right = VehiclePhysics.right(yaw: car.state.yaw)
            let radius = max(def.collisionRadius, 0.3)
            let frontProbe = center + forward * def.halfLength

            var blocked = false
            // Slow or stop for the player on foot in the lane ahead.
            if let player = playerPosition {
                let toPlayer = player - frontProbe
                let ahead = simd_dot(toPlayer, forward)
                let lateral = abs(simd_dot(toPlayer, right))
                if ahead > 0.0 && ahead < CarWorld.trafficStopDistance && lateral < 1.5 {
                    blocked = true
                }
            }
            // Slow or stop for cars in the same lane ahead. Cars in the other
            // lane or parked at the kerb are ignored.
            for obstacle in allObstacles {
                let toOther = obstacle.center - frontProbe
                let ahead = simd_dot(toOther, forward)
                guard ahead > 0.0, ahead < 7.0 else { continue }
                let lateral = abs(simd_dot(toOther, right))
                guard lateral < radius + obstacle.radius + 0.30 else { continue }
                let gap = ahead - (radius + obstacle.radius)
                if gap < 3.8 {
                    blocked = true
                    break
                }
            }
            // Do not let AI cars overlap each other or the player's car.
            var dynamicObstacles: [VehicleObstacle] = []
            dynamicObstacles.reserveCapacity(allObstacles.count)
            for (otherIndex, other) in cars.enumerated() where otherIndex != index {
                let otherDef = other.definition
                let otherRadius = max(otherDef.collisionRadius, 0.3)
                let otherCenter = SIMD2<Float>(other.state.position.x, other.state.position.z)
                for offset in VehiclePhysics.probeOffsets(definition: otherDef, yaw: other.state.yaw) {
                    dynamicObstacles.append(VehicleObstacle(center: otherCenter + offset, radius: otherRadius))
                }
            }

            var input = VehicleInput()
            input.steering = steerInput
            let currentSpeed = car.state.speed
            let desired = CarWorld.trafficSpeed
            if blocked {
                if currentSpeed > 0.4 {
                    input.brake = true
                } else {
                    input.throttle = 0.0
                }
            } else if currentSpeed < desired - 0.3 {
                input.throttle = min(1.0, 0.45 + (desired - currentSpeed) * 0.25)
            } else if currentSpeed > desired + 0.9 {
                input.throttle = -0.45
            }

            let updated = VehiclePhysics.update(
                state: car.state,
                input: input,
                deltaTime: dt,
                definition: def,
                world: world,
                obstacles: dynamicObstacles,
                raining: raining
            )
            car.state = updated
            car.waypointIndex = wpIndex
            cars[index] = car
        }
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
