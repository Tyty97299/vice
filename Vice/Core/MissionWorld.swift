import Foundation
import simd

// M7 mission layer: four repeatable jobs (delivery, taxi, night street race,
// store robbery). Each job has a start marker, an objective, a timer or
// condition, a reward and a fail state. Pure Swift for the self-test.

enum MissionKind: String, CaseIterable, Codable {
    case delivery
    case taxi
    case streetRace
    case storeRobbery

    var title: String {
        switch self {
        case .delivery: return "CITY DELIVERY"
        case .taxi: return "TAXI SHIFT"
        case .streetRace: return "NIGHT STREET RACE"
        case .storeRobbery: return "STORE ROBBERY"
        }
    }

    var brief: String {
        switch self {
        case .delivery:
            return "Drive to the depot, grab the package and deliver it across town before time runs out."
        case .taxi:
            return "Pick up a fare on the beach road and drive them to the drop. The meter pays by distance."
        case .streetRace:
            return "Meet the rival at the start line. Beat them through all three coastal checkpoints."
        case .storeRobbery:
            return "Get to the Tide Mart counter, rob it, then lose the police to make a clean escape."
        }
    }

    var rewardSummary: String {
        switch self {
        case .delivery: return "Reward $240 · 100 sec"
        case .taxi: return "Meter $25 + $0.35/m · 150 sec"
        case .streetRace: return "Reward $400 · beat the rival"
        case .storeRobbery: return "Reward $150 · lose the cops"
        }
    }

    var baseReward: Int {
        switch self {
        case .delivery: return 240
        case .taxi: return 0
        case .streetRace: return 400
        case .storeRobbery: return 150
        }
    }

    var accent: SIMD3<Float> {
        switch self {
        case .delivery: return SIMD3<Float>(1.0, 0.72, 0.20)
        case .taxi: return SIMD3<Float>(1.0, 0.86, 0.25)
        case .streetRace: return SIMD3<Float>(0.20, 0.82, 1.0)
        case .storeRobbery: return SIMD3<Float>(1.0, 0.36, 0.42)
        }
    }
}

enum MissionPhase: String, Equatable {
    case idle
    case running
    case succeeded
    case failed
}

enum MissionMarkerKind: String, Equatable {
    case pickup
    case dropoff
    case startLine
    case checkpoint
    case counter
    case escape
}

struct MissionMarker: Equatable {
    let position: SIMD2<Float>
    let radius: Float
    let title: String
    let kind: MissionMarkerKind
}

struct MissionPlayerContext: Equatable {
    var position: SIMD2<Float>
    var inCar: Bool = false
    var carSpeed: Float = 0.0
    var wantedStars: Int = 0
    var busted: Bool = false
}

struct MissionResult: Equatable {
    let kind: MissionKind
    let success: Bool
    let reward: Int
    let headline: String
    let detail: String
}

struct MissionRivalState: Equatable {
    var active: Bool = false
    var finished: Bool = false
    var position: SIMD2<Float> = SIMD2<Float>(0.0, 0.0)
    var yaw: Float = 0.0
    var waypointIndex: Int = 0
    var speed: Float = 0.0
    var elapsed: Float = 0.0
}

struct MissionWorld {
    // Fixed road positions. All coordinates sit inside the 14 m road strips.
    static let deliveryPickup = SIMD2<Float>(-90.0, -453.0)
    static let deliveryDropoff = SIMD2<Float>(147.0, 150.0)
    static let taxiPickup = SIMD2<Float>(-30.0, -453.0)
    static let taxiPickupActor = SIMD2<Float>(-33.8, -458.0)
    static let taxiDestinations: [SIMD2<Float>] = [
        SIMD2<Float>(147.0, 60.0),
        SIMD2<Float>(-147.0, 180.0),
        SIMD2<Float>(300.0, 147.0)
    ]
    static let raceStart = SIMD2<Float>(-150.0, -453.0)
    static let raceCheckpoints: [SIMD2<Float>] = [
        SIMD2<Float>(20.0, -453.0),
        SIMD2<Float>(180.0, -453.0),
        SIMD2<Float>(340.0, -453.0)
    ]

    static let deliveryTimeLimit: Float = 100.0
    static let taxiTimeLimit: Float = 150.0
    static let raceTimeLimit: Float = 60.0
    static let robberyApproachTimeLimit: Float = 90.0
    static let robberyEscapeTimeLimit: Float = 120.0
    static let briefDuration: Float = 6.5

    static let deliveryRadius: Float = 6.0
    static let taxiRadius: Float = 6.0
    static let taxiStopSpeed: Float = 2.4
    static let raceStartRadius: Float = 8.0
    static let checkpointRadius: Float = 7.5

    static let taxiBaseFare = 25
    static let taxiPerMetre: Float = 0.35

    static let raceRivalSpeed: Float = 13.8
    static let raceRivalAccel: Float = 3.0
    static let raceRivalLane: Float = 4.0

    private(set) var activeKind: MissionKind? = nil
    private(set) var phase: MissionPhase = .idle
    private(set) var stage: Int = 0
    private(set) var marker: MissionMarker? = nil
    private(set) var briefTimer: Float = 0.0
    private(set) var timeLimit: Float = 0.0
    private(set) var timeRemaining: Float = 0.0
    private(set) var objective: String = ""
    private(set) var packageCollected: Bool = false
    private(set) var taxiPassengerAboard: Bool = false
    private(set) var taxiDestination: SIMD2<Float> = SIMD2<Float>(0.0, 0.0)
    private(set) var taxiDestinationIndex: Int = 0
    private(set) var distanceTravelled: Float = 0.0
    private(set) var checkpointsPassed: Int = 0
    private(set) var robberyCounterTaken: Bool = false
    private(set) var rival = MissionRivalState()
    private(set) var lastResult: MissionResult? = nil
    private(set) var completedRuns: Int = 0
    private(set) var failedRuns: Int = 0
    private(set) var runCount: Int = 0

    private var lastPlayerPosition: SIMD2<Float> = SIMD2<Float>(0.0, 0.0)
    private var lastPlayerPositionValid: Bool = false
    private var nextTaxiDestinationCursor: Int = 0

    var isActive: Bool {
        activeKind != nil && phase == .running
    }

    var timeFraction: Float {
        guard isActive, timeLimit > 0.0 else { return 0.0 }
        return min(max(timeRemaining / timeLimit, 0.0), 1.0)
    }

    var activeTitle: String? {
        activeKind?.title
    }

    /// Every marker the phone map should show for the active mission.
    var mapMarkers: [MissionMarker] {
        guard isActive, let kind = activeKind else { return [] }
        if kind == .streetRace && stage >= 1 {
            var result: [MissionMarker] = []
            for index in checkpointsPassed..<MissionWorld.raceCheckpoints.count {
                result.append(MissionMarker(
                    position: MissionWorld.raceCheckpoints[index],
                    radius: MissionWorld.checkpointRadius,
                    title: "CHECKPOINT \(index + 1)",
                    kind: .checkpoint
                ))
            }
            return result
        }
        if let marker = marker { return [marker] }
        return []
    }

    static func taxiFare(distance: Float) -> Int {
        let safeDistance = distance.isFinite ? min(max(distance, 0.0), 100_000.0) : 0.0
        return taxiBaseFare + Int((safeDistance * taxiPerMetre).rounded())
    }

    static func taxiDropMarker(at position: SIMD2<Float>) -> MissionMarker {
        MissionMarker(position: position, radius: taxiRadius, title: "DROPOFF", kind: .dropoff)
    }

    // MARK: - Mission control

    @discardableResult
    mutating func start(_ kind: MissionKind) -> Bool {
        guard !isActive else { return false }
        phase = .running
        activeKind = kind
        lastResult = nil
        stage = 0
        runCount += 1
        briefTimer = MissionWorld.briefDuration
        packageCollected = false
        taxiPassengerAboard = false
        distanceTravelled = 0.0
        checkpointsPassed = 0
        robberyCounterTaken = false
        rival = MissionRivalState()
        lastPlayerPositionValid = false
        taxiDestination = SIMD2<Float>(0.0, 0.0)
        taxiDestinationIndex = 0

        switch kind {
        case .delivery:
            timeLimit = MissionWorld.deliveryTimeLimit
            timeRemaining = timeLimit
            marker = MissionMarker(
                position: MissionWorld.deliveryPickup,
                radius: MissionWorld.deliveryRadius,
                title: "PACKAGE",
                kind: .pickup
            )
            objective = "Drive to the depot and collect the package"
        case .taxi:
            timeLimit = MissionWorld.taxiTimeLimit
            timeRemaining = timeLimit
            let count = MissionWorld.taxiDestinations.count
            let cursor = ((nextTaxiDestinationCursor % count) + count) % count
            nextTaxiDestinationCursor += 1
            taxiDestinationIndex = cursor
            taxiDestination = MissionWorld.taxiDestinations[cursor]
            marker = MissionMarker(
                position: MissionWorld.taxiPickup,
                radius: MissionWorld.taxiRadius,
                title: "FARE",
                kind: .pickup
            )
            objective = "Pick up the fare on the beach road"
        case .streetRace:
            timeLimit = MissionWorld.raceTimeLimit
            timeRemaining = timeLimit
            marker = MissionMarker(
                position: MissionWorld.raceStart,
                radius: MissionWorld.raceStartRadius,
                title: "START RACE",
                kind: .startLine
            )
            objective = "Get in a car and reach the start line"
        case .storeRobbery:
            timeLimit = MissionWorld.robberyApproachTimeLimit
            timeRemaining = timeLimit
            marker = MissionMarker(
                position: ShopCatalog.convenience.doorPoint,
                radius: ShopCatalog.promptRange,
                title: "COUNTER",
                kind: .counter
            )
            objective = "Go to Tide Mart and rob the counter"
        }
        return true
    }

    /// Starts a job from any world state, including a car in deep water or on
    /// foot at the shoreline. The context only resets distance tracking, so a
    /// strange start position can never block or crash a mission start.
    @discardableResult
    mutating func start(_ kind: MissionKind, context: MissionPlayerContext) -> Bool {
        guard start(kind) else { return false }
        lastPlayerPositionValid = false
        if !context.position.x.isFinite || !context.position.y.isFinite {
            taxiDestination = SIMD2<Float>(0.0, 0.0)
        }
        return true
    }

    /// Ends the active job with no reward and a result banner.
    @discardableResult
    mutating func abort() -> MissionResult? {
        guard isActive, let kind = activeKind else { return nil }
        return finish(kind: kind, success: false, reward: 0, headline: "MISSION ABORTED", detail: "No reward paid.")
    }

    /// Called when the player robs the convenience counter. Advances the store
    /// robbery job from the approach stage to the police escape stage.
    @discardableResult
    mutating func notifyCounterRobbed() -> Bool {
        guard isActive, activeKind == .storeRobbery, stage == 0 else { return false }
        stage = 1
        robberyCounterTaken = true
        timeLimit = MissionWorld.robberyEscapeTimeLimit
        timeRemaining = timeLimit
        marker = nil
        objective = "Escape the police: lose your wanted stars"
        briefTimer = max(briefTimer, 4.0)
        return true
    }

    /// Called when the player is arrested inside the driving loop.
    @discardableResult
    mutating func notifyBusted() -> MissionResult? {
        guard isActive, let kind = activeKind else { return nil }
        return finish(
            kind: kind, success: false, reward: 0,
            headline: "BUSTED", detail: "The job failed. Cash on hand was lost."
        )
    }

    // MARK: - Per-frame update

    /// Advances the active mission. Returns a result exactly once, on the
    /// frame the job succeeds or fails. Safe with dt 0 and non-finite values.
    mutating func update(deltaTime: Float, context: MissionPlayerContext) -> MissionResult? {
        guard isActive, let kind = activeKind else { return nil }
        let dt: Float = deltaTime.isFinite ? min(max(deltaTime, 0.0), 2.0) : 0.0
        briefTimer = max(0.0, briefTimer - dt)

        if context.busted {
            return finish(
                kind: kind, success: false, reward: 0,
                headline: "BUSTED", detail: "The job failed. Cash on hand was lost."
            )
        }

        if timeRemaining.isFinite {
            timeRemaining = max(0.0, timeRemaining - dt)
        } else {
            timeRemaining = 0.0
        }
        if timeRemaining <= 0.0 {
            return finish(kind: kind, success: false, reward: 0, headline: "OUT OF TIME", detail: "The clock ran out.")
        }

        guard context.position.x.isFinite, context.position.y.isFinite else { return nil }
        let pos = context.position

        switch kind {
        case .delivery:
            updateDelivery(pos: pos, inCar: context.inCar)
            return finishIfNeeded(kind: kind, pos: pos, inCar: context.inCar, speed: 0.0)
        case .taxi:
            let speed = context.carSpeed.isFinite ? abs(context.carSpeed) : 0.0
            updateTaxi(pos: pos, inCar: context.inCar, speed: speed)
            return finishIfNeeded(kind: kind, pos: pos, inCar: context.inCar, speed: speed)
        case .streetRace:
            return updateRace(pos: pos, inCar: context.inCar, dt: dt)
        case .storeRobbery:
            if stage == 1 && context.wantedStars <= 0 {
                return finish(
                    kind: kind, success: true, reward: kind.baseReward,
                    headline: "CLEAN ESCAPE", detail: "You lost the police and kept the take."
                )
            }
            return nil
        }
    }

    private mutating func updateDelivery(pos: SIMD2<Float>, inCar: Bool) {
        guard inCar else { return }
        if stage == 0 {
            if simd_distance(pos, MissionWorld.deliveryPickup) <= MissionWorld.deliveryRadius {
                stage = 1
                packageCollected = true
                marker = MissionMarker(
                    position: MissionWorld.deliveryDropoff,
                    radius: MissionWorld.deliveryRadius,
                    title: "DROPOFF",
                    kind: .dropoff
                )
                objective = "Deliver the package before time runs out"
            }
        }
    }

    private mutating func updateTaxi(pos: SIMD2<Float>, inCar: Bool, speed: Float) {
        guard inCar else { return }
        if stage == 0 {
            if simd_distance(pos, MissionWorld.taxiPickup) <= MissionWorld.taxiRadius
                && speed <= MissionWorld.taxiStopSpeed {
                stage = 1
                taxiPassengerAboard = true
                distanceTravelled = 0.0
                lastPlayerPosition = pos
                lastPlayerPositionValid = true
                marker = MissionWorld.taxiDropMarker(at: taxiDestination)
                objective = "Drive the passenger to the dropoff"
            }
        } else if stage == 1 {
            if lastPlayerPositionValid {
                let step = simd_distance(pos, lastPlayerPosition)
                if step.isFinite {
                    distanceTravelled += min(step, 80.0)
                }
            }
            lastPlayerPosition = pos
            lastPlayerPositionValid = true
        }
    }

    private mutating func updateRace(pos: SIMD2<Float>, inCar: Bool, dt: Float) -> MissionResult? {
        guard inCar else { return nil }
        if stage == 0 {
            if simd_distance(pos, MissionWorld.raceStart) <= MissionWorld.raceStartRadius {
                stage = 1
                checkpointsPassed = 0
                let rivalStart = SIMD2<Float>(
                    MissionWorld.raceStart.x - MissionWorld.raceRivalLane,
                    MissionWorld.raceStart.y
                )
                rival = MissionRivalState(
                    active: true, finished: false,
                    position: rivalStart, yaw: Float.pi * 0.5,
                    waypointIndex: 0, speed: 0.0, elapsed: 0.0
                )
                marker = MissionMarker(
                    position: MissionWorld.raceCheckpoints[0],
                    radius: MissionWorld.checkpointRadius,
                    title: "CHECKPOINT 1",
                    kind: .checkpoint
                )
                objective = "Beat the rival through three checkpoints"
            }
            return nil
        }

        guard stage == 1 else { return nil }
        if checkpointsPassed < MissionWorld.raceCheckpoints.count {
            let checkpoint = MissionWorld.raceCheckpoints[checkpointsPassed]
            if simd_distance(pos, checkpoint) <= MissionWorld.checkpointRadius {
                checkpointsPassed += 1
                if checkpointsPassed >= MissionWorld.raceCheckpoints.count {
                    return finish(
                        kind: .streetRace, success: true, reward: MissionKind.streetRace.baseReward,
                        headline: "RACE WON", detail: "You beat the rival to the coast finish."
                    )
                }
                marker = MissionMarker(
                    position: MissionWorld.raceCheckpoints[checkpointsPassed],
                    radius: MissionWorld.checkpointRadius,
                    title: "CHECKPOINT \(checkpointsPassed + 1)",
                    kind: .checkpoint
                )
            }
        }
        updateRival(dt: dt)
        if rival.finished {
            return finish(
                kind: .streetRace, success: false, reward: 0,
                headline: "RIVAL WON", detail: "The rival reached the finish first."
            )
        }
        return nil
    }

    private mutating func updateRival(dt: Float) {
        guard rival.active, !rival.finished, dt > 0.0 else { return }
        rival.elapsed += dt
        rival.speed = min(MissionWorld.raceRivalSpeed, rival.speed + MissionWorld.raceRivalAccel * dt)
        var remaining = dt
        var guardCount = 0
        let count = MissionWorld.raceCheckpoints.count
        while remaining > 0.0001 && guardCount < 6 && !rival.finished {
            guardCount += 1
            let index = min(max(rival.waypointIndex, 0), count - 1)
            let target = MissionWorld.raceCheckpoints[index]
            let delta = target - rival.position
            let dist = simd_length(delta)
            if dist <= 0.0001 || !dist.isFinite {
                rival.waypointIndex += 1
                if rival.waypointIndex >= count {
                    rival.finished = true
                    rival.active = false
                    rival.speed = 0.0
                }
                continue
            }
            let dir = delta / dist
            rival.yaw = atan2f(dir.x, dir.y)
            let travel = rival.speed * remaining
            if travel >= dist {
                rival.position = target
                rival.waypointIndex += 1
                remaining -= dist / max(rival.speed, 0.001)
                if rival.waypointIndex >= count {
                    rival.finished = true
                    rival.active = false
                    rival.speed = 0.0
                }
            } else {
                rival.position += dir * travel
                remaining = 0.0
            }
        }
        if !rival.position.x.isFinite || !rival.position.y.isFinite {
            rival.active = false
            rival.finished = true
        }
    }

    // Delivery and taxi finish checks need the shared result path, so they are
    // evaluated here after movement updates.
    private mutating func finishIfNeeded(kind: MissionKind, pos: SIMD2<Float>, inCar: Bool, speed: Float) -> MissionResult? {
        guard isActive, inCar else { return nil }
        switch kind {
        case .delivery:
            if stage == 1 && simd_distance(pos, MissionWorld.deliveryDropoff) <= MissionWorld.deliveryRadius {
                return finish(
                    kind: .delivery, success: true, reward: MissionKind.delivery.baseReward,
                    headline: "DELIVERY COMPLETE", detail: "Package delivered with time to spare."
                )
            }
        case .taxi:
            if stage == 1 && simd_distance(pos, taxiDestination) <= MissionWorld.taxiRadius
                && speed <= MissionWorld.taxiStopSpeed {
                let fare = MissionWorld.taxiFare(distance: distanceTravelled)
                return finish(
                    kind: .taxi, success: true, reward: fare,
                    headline: "FARE PAID", detail: "\(Int(distanceTravelled.rounded())) m trip · $\(fare) meter"
                )
            }
        default:
            break
        }
        return nil
    }

    private mutating func finish(
        kind: MissionKind,
        success: Bool,
        reward: Int,
        headline: String,
        detail: String
    ) -> MissionResult {
        let paid = success ? max(reward, 0) : 0
        let result = MissionResult(kind: kind, success: success, reward: paid, headline: headline, detail: detail)
        if success {
            completedRuns += 1
        } else {
            failedRuns += 1
        }
        phase = success ? .succeeded : .failed
        activeKind = nil
        marker = nil
        rival.active = false
        rival.speed = 0.0
        briefTimer = 0.0
        timeRemaining = max(timeRemaining, 0.0)
        lastResult = result
        return result
    }
}
