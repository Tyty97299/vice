import Foundation
import simd

// M6/M9 crowd simulation. Pure Swift so the self-test can run it on any machine.
// Forty-eight pooled pedestrians use six skinned civilian archetypes and a
// police archetype. Groups stroll the promenade and sidewalks, wait at bus
// stops, cross at crosswalks, sit on benches, stop to check phones, and cops
// patrol on foot near downtown.

enum PedestrianRole {
    case stroller
    case crossing
    case busWaiter
    case benchSitter
    case footPatrol
}

/// Snapshot of one car used by the crowd avoidance check.
struct PedestrianVehicle {
    let state: VehicleState
    let definition: CarDefinition
    let isDriven: Bool
}

struct Pedestrian {
    var id: Int
    var style: Int
    var heightScale: Float
    var walkSpeed: Float
    var position: SIMD3<Float>
    var yaw: Float
    var animation: CharacterAnimationState
    var role: PedestrianRole
    var groupIndex: Int
    var formationSide: Float
    var formationBack: Float
    var hasBag: Bool
    var hasPhone: Bool
    var isCrossing: Bool
    var currentSpeed: Float
    var hurryTimer: Float
    var hurtCooldown: Float
    var sidestep: SIMD2<Float>
    var sidestepTimer: Float
    var homeYaw: Float
    /// M9 behaviour timers and state.
    var pauseTimer: Float
    var nextPauseTimer: Float
    var waitTimer: Float
    var isSeated: Bool
    /// M13 combat state: health, death, hit reaction and reaction to a drawn gun.
    var combatHealth: Float = 100.0
    var combatDead: Bool = false
    var combatReaction: HitReactionState = HitReactionState()
    var gunReaction: CivilianGunReaction? = nil
    var gunReactionTimer: Float = 0.0
    /// M16 reaction timers and phone-call pose flag.
    var m16DodgeTimer: Float = 0.0
    var m16FleeTimer: Float = 0.0
    var m16LastHitSerial: Int = 0
    var m16PhoneCall: Bool = false
    /// M20 crowd state, state timers and per-person motion traits.
    var crowdState: M20CrowdState = .ambientStroll
    var crowdStateTimer: Float = 0.0
    var noticeTimer: Float = 0.0
    var traits: M20MotionTraits = M20MotionTraits.neutral
    /// M20 body proportions and cloth tint.
    var body: M20BodyProfile = M20BodyProfile()
    var clothTint: SIMD3<Float> = SIMD3<Float>(1, 1, 1)
}

struct PedestrianCombatOutcome: Equatable {
    let damage: Float
    let killed: Bool
    let reaction: HitReactionKind
    let position: SIMD2<Float>
}

struct PedestrianGroup {
    var members: [Int]
    var path: [SIMD2<Float>]
    var pathIndex: Int
    var pathDirection: Int
    var closed: Bool
    var anchor: SIMD2<Float>
    var yaw: Float
    var speed: Float
    var isBusStop: Bool
    var crossingSegment: Int
}

struct PedestrianWorld {
    static let pedestrianCount = 48
    static let maxVisibleDistance: Float = 120.0
    static let beachBusStopZ: Float = -461.7
    static let promenadeMinZ: Float = -484.4

    private(set) var peds: [Pedestrian] = []
    private(set) var groups: [PedestrianGroup] = []
    private(set) var simulationTime: Float = 0.0
    private(set) var populationAnchor = SIMD2<Float>(CityPlan.playerStart.x, CityPlan.playerStart.y)
    /// M7: world positions of pedestrians hit by the driven car this frame.
    private(set) var lastHitPedestrianPositions: [SIMD2<Float>] = []

    private var rngState: UInt64 = 0x4D36504544455354
    private var zoneBeach = true
    /// M20 steering: prop footprints per chunk and a reused per-frame push buffer.
    private var propGrid: [[M20Prop]] = []
    private var steeringPush: [SIMD2<Float>] = []

    private struct GroupSpec {
        let memberCount: Int
        let role: PedestrianRole
        let path: [SIMD2<Float>]
        let startAnchor: SIMD2<Float>
        let pathIndex: Int
        let closed: Bool
        let speed: Float
        let crossingSegment: Int
        let isBusStop: Bool
        let homeYaw: Float
    }

    // MARK: - Deterministic helpers

    private mutating func nextRandom() -> Float {
        rngState &+= 0x9E3779B97F4A7C15
        var z = rngState
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        z = z ^ (z >> 31)
        return Float(z & 0x00FF_FFFF) / Float(0x0100_0000)
    }

    private static func clampValue(_ value: Float, _ low: Float, _ high: Float) -> Float {
        min(max(value, low), high)
    }

    static func beachBusStops() -> [SIMD2<Float>] {
        var stops: [SIMD2<Float>] = []
        for col in 0..<CityPlan.chunkCount {
            let cx = CityPlan.chunkCenter(col: col, row: 0).x
            stops.append(SIMD2<Float>(cx - 43.0, beachBusStopZ))
            stops.append(SIMD2<Float>(cx + 44.0, beachBusStopZ))
        }
        return stops
    }

    /// Matches the bus stop prop placed by `CityPlan.blockChunk`.
    static func blockBusStop(col: Int, row: Int) -> SIMD2<Float>? {
        guard col >= 0, col < CityPlan.chunkCount, row >= 1, row < CityPlan.chunkCount else { return nil }
        let center = CityPlan.chunkCenter(col: col, row: row)
        let busSideEast = CityPlan.random(col: col, row: row, salt: 140) < 0.5
        let along = (CityPlan.random(col: col, row: row, salt: 141) - 0.5) * 34.0
        return SIMD2<Float>(
            center.x + (busSideEast ? 65.85 : -65.85),
            center.y + along
        )
    }

    private static func beachCrosswalks() -> [(x: Float, blockCx: Float, sideSign: Float)] {
        var result: [(x: Float, blockCx: Float, sideSign: Float)] = []
        for col in 0..<CityPlan.chunkCount {
            let cx = CityPlan.chunkCenter(col: col, row: 1).x
            result.append((cx + 67.5, cx, 1.0))
            result.append((cx - 67.5, cx, -1.0))
        }
        return result
    }

    private static func formationPosition(anchor: SIMD2<Float>, yaw: Float, side: Float, back: Float) -> SIMD2<Float> {
        let forward = SIMD2<Float>(sinf(yaw), cosf(yaw))
        let right = SIMD2<Float>(-cosf(yaw), sinf(yaw))
        return anchor + right * side - forward * back
    }

    private static func nearestPointOnSegment(
        _ point: SIMD2<Float>,
        _ a: SIMD2<Float>,
        _ b: SIMD2<Float>
    ) -> (point: SIMD2<Float>, distance: Float, t: Float) {
        let ab = b - a
        let lengthSq = simd_dot(ab, ab)
        let t: Float = lengthSq > 1.0e-6 ? clampValue(simd_dot(point - a, ab) / lengthSq, 0.0, 1.0) : 0.0
        let projected = a + ab * t
        return (projected, simd_length(point - projected), t)
    }

    // MARK: - Init

    init(world: CityCollisionWorld) {
        var built: [Pedestrian] = []
        built.reserveCapacity(PedestrianWorld.pedestrianCount)
        for i in 0..<PedestrianWorld.pedestrianCount {
            let style = M9ArchetypeCatalog.pedestrianArchetype(id: i)
            let arch = M9ArchetypeCatalog.archetype(forSkinStyle: style)
            let height = arch.heightScale * (0.94 + Float((i * 7 + 3) % 11) / 10.0 * 0.12)
            let traits = M20CrowdRules.traits(for: i)
            let body = M20CrowdRules.bodyProfile(for: i)
            let tint = M20CrowdRules.clothTint(for: i, style: style)
            let hasBag = (i % 5 == 0) || (i % 8 == 3)
            let hasPhone = (i % 4 == 1) || (i % 9 == 4)
            var animation = CharacterAnimationState()
            animation.idleTime = Float(i) * 0.37
            animation.phase = Float(i) * 0.61
            // M28: stable per-pedestrian idle seed so a standing crowd shows
            // varied arm bends, wrist relax, foot placement and head turns.
            animation.m27IdleSeed = Float(i) * 0.73 + 0.19
            animation.m27IdleWeight = 1.0
            animation.m28IdleSeed = Float(i) * 0.73 + 0.19
            animation.m28IdleWeight = 1.0
            built.append(Pedestrian(
                id: i,
                style: style,
                heightScale: height,
                walkSpeed: traits.walkSpeed,
                position: SIMD3<Float>(CityPlan.playerStart.x, CityPlan.promenadeGroundY, CityPlan.playerStart.y),
                yaw: 0.0,
                animation: animation,
                role: .stroller,
                groupIndex: 0,
                formationSide: 0.0,
                formationBack: 0.0,
                hasBag: hasBag,
                hasPhone: hasPhone,
                isCrossing: false,
                currentSpeed: 0.0,
                hurryTimer: 0.0,
                hurtCooldown: 0.0,
                sidestep: SIMD2<Float>(0.0, 0.0),
                sidestepTimer: 0.0,
                homeYaw: 0.0,
                pauseTimer: 0.0,
                nextPauseTimer: 4.0 + Float((i * 3) % 7),
                waitTimer: 0.0,
                isSeated: false,
                traits: traits,
                body: body,
                clothTint: tint
            ))
        }
        self.peds = built
        self.groups = []
        self.rngState = 0x4D36504544455354
        self.simulationTime = 0.0
        self.zoneBeach = true
        self.populationAnchor = SIMD2<Float>(CityPlan.playerStart.x, CityPlan.playerStart.y)
        self.propGrid = PedestrianWorld.buildPropGrid()
        self.steeringPush = []
        rebuildPopulation(around: SIMD2<Float>(CityPlan.playerStart.x, CityPlan.playerStart.y), world: world)
    }

    private static func buildPropGrid() -> [[M20Prop]] {
        var grid = [[M20Prop]](repeating: [], count: CityPlan.totalChunkCount)
        for row in 0..<CityPlan.chunkCount {
            for col in 0..<CityPlan.chunkCount {
                grid[row * CityPlan.chunkCount + col] = M20CrowdRules.props(col: col, row: row)
            }
        }
        return grid
    }

    private func propPushNear(_ point: SIMD2<Float>, pedRadius: Float) -> SIMD2<Float> {
        guard point.x.isFinite, point.y.isFinite else { return SIMD2<Float>(0, 0) }
        let center = CityPlan.chunkCoord(for: point)
        var push = SIMD2<Float>(0, 0)
        for dr in -1...1 {
            for dc in -1...1 {
                let col = center.col + dc
                let row = center.row + dr
                guard col >= 0, col < CityPlan.chunkCount, row >= 0, row < CityPlan.chunkCount else { continue }
                let index = row * CityPlan.chunkCount + col
                guard index >= 0, index < propGrid.count else { continue }
                for obstacle in propGrid[index] {
                    push += M20CrowdRules.circlePush(
                        point: point, center: obstacle.center,
                        minDistance: obstacle.radius + pedRadius
                    )
                }
            }
        }
        return push
    }

    // MARK: - Population layout

    private mutating func rebuildPopulation(around focus: SIMD2<Float>, world: CityCollisionWorld) {
        let beach = focus.y < -438.0
        zoneBeach = beach
        populationAnchor = focus
        let specs = beach ? beachSpecs(around: focus) : citySpecs(around: focus)
        groups.removeAll(keepingCapacity: true)
        var cursor = 0
        for (groupIndex, spec) in specs.enumerated() {
            var members: [Int] = []
            members.reserveCapacity(spec.memberCount)
            let startYaw: Float
            if spec.isBusStop || spec.role == .benchSitter {
                startYaw = spec.homeYaw
            } else if spec.path.count >= 2 {
                let dir = spec.path[spec.pathIndex] - spec.startAnchor
                startYaw = simd_length(dir) > 0.001 ? atan2f(dir.x, dir.y) : 0.0
            } else {
                startYaw = 0.0
            }
            let group = PedestrianGroup(
                members: [],
                path: spec.path,
                pathIndex: spec.pathIndex,
                pathDirection: 1,
                closed: spec.closed,
                anchor: spec.startAnchor,
                yaw: startYaw,
                speed: spec.speed,
                isBusStop: spec.isBusStop,
                crossingSegment: spec.crossingSegment
            )
            for slot in 0..<spec.memberCount {
                guard cursor < peds.count else { break }
                let pedIndex = cursor
                cursor += 1
                members.append(pedIndex)
                let side: Float
                let back: Float
                if spec.isBusStop {
                    side = (Float(slot) - Float(spec.memberCount - 1) * 0.5) * 1.10
                    back = 0.35 + Float(slot % 2) * 0.55
                } else if spec.role == .benchSitter {
                    side = 0.0
                    back = 0.0
                } else if spec.role == .footPatrol {
                    side = (Float(slot) - Float(spec.memberCount - 1) * 0.5) * 0.52
                    back = 0.0
                } else if spec.memberCount == 2 {
                    side = (Float(slot) - 0.5) * 0.62
                    back = Float(slot % 2) * 0.22
                } else {
                    side = (Float(slot) - Float(spec.memberCount - 1) * 0.5) * 0.68
                    back = Float(slot % 2) * 0.95 + abs(side) * 0.15
                }
                var ped = peds[pedIndex]
                ped.role = spec.role
                ped.isSeated = spec.role == .benchSitter
                ped.style = spec.role == .footPatrol
                    ? M9ArchetypeCatalog.policeIndex
                    : M9ArchetypeCatalog.pedestrianArchetype(id: pedIndex)
                let arch = M9ArchetypeCatalog.archetype(forSkinStyle: ped.style)
                ped.heightScale = arch.heightScale * (0.94 + Float((pedIndex * 7 + 3) % 11) / 10.0 * 0.12)
                ped.traits = M20CrowdRules.traits(for: pedIndex)
                ped.walkSpeed = ped.traits.walkSpeed
                ped.body = M20CrowdRules.bodyProfile(for: pedIndex)
                ped.clothTint = M20CrowdRules.clothTint(for: pedIndex, style: ped.style)
                ped.crowdState = .ambientStroll
                ped.crowdStateTimer = 0.0
                ped.noticeTimer = 0.0
                ped.pauseTimer = 0.0
                ped.nextPauseTimer = 4.0 + Float((pedIndex * 3) % 7)
                ped.waitTimer = spec.role == .crossing ? 0.45 + Float(pedIndex % 3) * 0.4 : 0.0
                ped.groupIndex = groupIndex
                ped.formationSide = side
                ped.formationBack = back
                ped.homeYaw = spec.homeYaw
                ped.hurryTimer = 0.0
                ped.hurtCooldown = 0.0
                ped.sidestep = SIMD2<Float>(0.0, 0.0)
                ped.sidestepTimer = 0.0
                ped.currentSpeed = 0.0
                ped.isCrossing = false
                ped.m16DodgeTimer = 0.0
                ped.m16FleeTimer = 0.0
                ped.m16LastHitSerial = 0
                ped.m16PhoneCall = ped.hasPhone && (pedIndex % 7 == 1)
                var start = PedestrianWorld.formationPosition(
                    anchor: spec.startAnchor, yaw: startYaw, side: side, back: back
                )
                start.x = PedestrianWorld.clampValue(start.x, -CityPlan.worldLimit + 1.0, CityPlan.worldLimit - 1.0)
                start.y = PedestrianWorld.clampValue(start.y, PedestrianWorld.promenadeMinZ, CityPlan.worldLimit - 1.0)
                let ground = world.groundHeight(x: start.x, z: start.y)
                let boxes = world.colliders(near: start)
                let resolved = PlayerController.resolveHorizontal(
                    origin: start, target: start, feetY: ground, radius: 0.32, height: 1.70, boxes: boxes
                )
                let safeX = PedestrianWorld.clampValue(resolved.x, -CityPlan.worldLimit + 0.8, CityPlan.worldLimit - 0.8)
                let safeZ = PedestrianWorld.clampValue(resolved.y, PedestrianWorld.promenadeMinZ, CityPlan.worldLimit - 0.8)
                let finalGround = world.groundHeight(x: safeX, z: safeZ)
                ped.position = SIMD3<Float>(safeX, finalGround, safeZ)
                ped.yaw = startYaw
                ped.animation.phase = Float((pedIndex * 7) % 19) * 0.33
                peds[pedIndex] = ped
            }
            var builtGroup = group
            builtGroup.members = members
            groups.append(builtGroup)
        }
    }

    private mutating func beachSpecs(around focus: SIMD2<Float>) -> [GroupSpec] {
        var specs: [GroupSpec] = []
        let sizes = [4, 4, 4, 3, 3, 3, 3]
        let laneCount = sizes.count
        for i in 0..<laneCount {
            let z = -479.4 + Float(i) * (14.8 / Float(max(laneCount - 1, 1)))
            let spanLeft = 22.0 + nextRandom() * 12.0
            let spanRight = 22.0 + nextRandom() * 12.0
            let rawX0 = max(focus.x - spanLeft, -540.0)
            let rawX1 = min(focus.x + spanRight, 540.0)
            let x0 = min(rawX0, rawX1 - 10.0)
            let x1 = max(rawX1, x0 + 10.0)
            let p0 = SIMD2<Float>(x0, z)
            let p1 = SIMD2<Float>(x1, z)
            let start = p0 + (p1 - p0) * (0.18 + nextRandom() * 0.26)
            specs.append(GroupSpec(
                memberCount: sizes[i],
                role: .stroller,
                path: [p0, p1],
                startAnchor: start,
                pathIndex: 1,
                closed: false,
                speed: 1.08 + nextRandom() * 0.62,
                crossingSegment: -1,
                isBusStop: false,
                homeYaw: 0.0
            ))
        }

        // Two crossing groups at the nearest coastal crosswalks. The
        // crosswalk bars sit roughly 67.5 m from each block centre.
        let crosswalks = PedestrianWorld.beachCrosswalks()
        let sorted = crosswalks.sorted {
            abs($0.x - focus.x) < abs($1.x - focus.x)
        }
        for chosen in sorted.prefix(2) {
            let crossX = chosen.x
            let sign = chosen.sideSign
            let promenadeZ = -476.5 + nextRandom() * 2.5
            let a = SIMD2<Float>(crossX, promenadeZ)
            let b = SIMD2<Float>(crossX, -458.3)
            let c = SIMD2<Float>(crossX, -441.6)
            let d = SIMD2<Float>(crossX - sign * 12.0, -440.6)
            let start = b + (a - b) * 0.16
            specs.append(GroupSpec(
                memberCount: 3,
                role: .crossing,
                path: [a, b, c, d],
                startAnchor: start,
                pathIndex: 1,
                closed: false,
                speed: 1.12 + nextRandom() * 0.34,
                crossingSegment: 1,
                isBusStop: false,
                homeYaw: 0.0
            ))
        }

        // Two bus stop crowds on the nearest beach chunk.
        let col = min(max(Int(floorf((focus.x + 600.0) / 150.0)), 0), CityPlan.chunkCount - 1)
        let cx = CityPlan.chunkCenter(col: col, row: 0).x
        var stops = [SIMD2<Float>(cx - 43.0, PedestrianWorld.beachBusStopZ), SIMD2<Float>(cx + 44.0, PedestrianWorld.beachBusStopZ)]
        stops.sort { abs($0.x - focus.x) < abs($1.x - focus.x) }
        for stop in stops {
            let anchor = SIMD2<Float>(stop.x, stop.y - 0.2)
            specs.append(GroupSpec(
                memberCount: 5,
                role: .busWaiter,
                path: [anchor],
                startAnchor: anchor,
                pathIndex: 0,
                closed: false,
                speed: 0.0,
                crossingSegment: -1,
                isBusStop: true,
                homeYaw: 0.0
            ))
        }

        // M9 pairs walk side by side along the promenade.
        for pairIndex in 0..<2 {
            let z: Float = -477.0 + Float(pairIndex) * 7.5
            let x0 = max(focus.x - 20.0 - Float(pairIndex) * 4.0, -535.0)
            let x1 = min(focus.x + 24.0 + Float(pairIndex) * 5.0, 535.0)
            let p0 = SIMD2<Float>(min(x0, x1 - 12.0), z)
            let p1 = SIMD2<Float>(max(x1, p0.x + 12.0), z)
            let start = p0 + (p1 - p0) * (0.25 + nextRandom() * 0.2)
            specs.append(GroupSpec(
                memberCount: 2,
                role: .stroller,
                path: [p0, p1],
                startAnchor: start,
                pathIndex: 1,
                closed: false,
                speed: 1.20 + nextRandom() * 0.22,
                crossingSegment: -1,
                isBusStop: false,
                homeYaw: 0.0
            ))
        }
        // M9 bench sitters face the ocean on two promenade benches.
        for (seatIndex, benchK) in [2, 4].enumerated() {
            let bx = cx - 57.0 + Float(benchK) * 22.5
            let anchor = SIMD2<Float>(bx, -482.35)
            specs.append(GroupSpec(
                memberCount: 1,
                role: .benchSitter,
                path: [anchor],
                startAnchor: anchor + SIMD2<Float>(seatIndex == 0 ? -0.22 : 0.22, 0),
                pathIndex: 0,
                closed: false,
                speed: 0.0,
                crossingSegment: -1,
                isBusStop: false,
                homeYaw: Float.pi
            ))
        }
        // M9 police foot patrol near the promenade.
        for patrolIndex in 0..<2 {
            let z: Float = patrolIndex == 0 ? -474.6 : -468.2
            let p0 = SIMD2<Float>(max(cx - 34.0, -540.0), z)
            let p1 = SIMD2<Float>(min(cx + 34.0, 540.0), z)
            let start = p0 + (p1 - p0) * (0.22 + Float(patrolIndex) * 0.28)
            specs.append(GroupSpec(
                memberCount: 1,
                role: .footPatrol,
                path: [p0, p1],
                startAnchor: start,
                pathIndex: 1,
                closed: false,
                speed: 1.18 + Float(patrolIndex) * 0.08,
                crossingSegment: -1,
                isBusStop: false,
                homeYaw: 0.0
            ))
        }
        return specs
    }

    private mutating func citySpecs(around focus: SIMD2<Float>) -> [GroupSpec] {
        var specs: [GroupSpec] = []
        let col = min(max(Int(roundf((focus.x + 525.0) / 150.0)), 0), CityPlan.chunkCount - 1)
        let row = min(max(Int(roundf((focus.y + 525.0) / 150.0)), 1), CityPlan.chunkCount - 1)
        let center = CityPlan.chunkCenter(col: col, row: row)
        let cx = center.x
        let cz = center.y
        let ring: Float = 65.2

        // Nearest sidewalk edge to the player.
        let sA = SIMD2<Float>(cx - ring, cz - ring)
        let sB = SIMD2<Float>(cx + ring, cz - ring)
        let nA = SIMD2<Float>(cx + ring, cz + ring)
        let nB = SIMD2<Float>(cx - ring, cz + ring)
        let wA = SIMD2<Float>(cx - ring, cz + ring)
        let wB = SIMD2<Float>(cx - ring, cz - ring)
        let eA = SIMD2<Float>(cx + ring, cz - ring)
        let eB = SIMD2<Float>(cx + ring, cz + ring)
        let edges: [(a: SIMD2<Float>, b: SIMD2<Float>, tangent: SIMD2<Float>, inward: SIMD2<Float>)] = [
            (sA, sB, SIMD2<Float>(1, 0), SIMD2<Float>(0, 1)),
            (nA, nB, SIMD2<Float>(-1, 0), SIMD2<Float>(0, -1)),
            (wA, wB, SIMD2<Float>(0, -1), SIMD2<Float>(1, 0)),
            (eA, eB, SIMD2<Float>(0, 1), SIMD2<Float>(-1, 0))
        ]
        var bestEdge = 0
        var bestDist = Float.greatestFiniteMagnitude
        var bestProjection = sA
        for (edgeIndex, edge) in edges.enumerated() {
            let near = PedestrianWorld.nearestPointOnSegment(focus, edge.a, edge.b)
            if near.distance < bestDist {
                bestDist = near.distance
                bestEdge = edgeIndex
                bestProjection = near.point
            }
        }
        let edge = edges[bestEdge]
        let alongMinX = cx - ring + 1.0
        let alongMaxX = cx + ring - 1.0
        func clampEdgePoint(_ p: SIMD2<Float>) -> SIMD2<Float> {
            SIMD2<Float>(
                min(max(p.x, alongMinX), alongMaxX),
                min(max(p.y, cz - ring + 1.0), cz + ring - 1.0)
            )
        }

        let sizes = [4, 4, 4, 3, 3, 3]
        for i in 0..<sizes.count {
            let lateral = -1.05 + Float(i % 3) * 1.05
            let halfLength = 22.0 + nextRandom() * 6.0
            let p0raw = bestProjection - edge.tangent * halfLength + edge.inward * lateral
            let p1raw = bestProjection + edge.tangent * halfLength + edge.inward * lateral
            var p0 = clampEdgePoint(p0raw)
            var p1 = clampEdgePoint(p1raw)
            if simd_length(p1 - p0) < 10.0 {
                p0 = clampEdgePoint(bestProjection - edge.tangent * 14.0 + edge.inward * lateral)
                p1 = clampEdgePoint(bestProjection + edge.tangent * 14.0 + edge.inward * lateral)
            }
            let start = p0 + (p1 - p0) * (0.18 + nextRandom() * 0.26)
            specs.append(GroupSpec(
                memberCount: sizes[i],
                role: .stroller,
                path: [p0, p1],
                startAnchor: start,
                pathIndex: 1,
                closed: false,
                speed: 1.08 + nextRandom() * 0.62,
                crossingSegment: -1,
                isBusStop: false,
                homeYaw: 0.0
            ))
        }

        // A group that turns the nearest sidewalk corner.
        let sxCorner: Float = focus.x >= cx ? 1.0 : -1.0
        let szCorner: Float = focus.y >= cz ? 1.0 : -1.0
        let corner = SIMD2<Float>(cx + sxCorner * ring, cz + szCorner * ring)
        let c0 = corner + SIMD2<Float>(-sxCorner * 24.0, 0.0)
        let c2 = corner + SIMD2<Float>(0.0, -szCorner * 24.0)
        let cornerStart = c0 + (corner - c0) * 0.3
        specs.append(GroupSpec(
            memberCount: 3,
            role: .stroller,
            path: [c0, corner, c2],
            startAnchor: cornerStart,
            pathIndex: 1,
            closed: false,
            speed: 1.10 + nextRandom() * 0.42,
            crossingSegment: -1,
            isBusStop: false,
            homeYaw: 0.0
        ))

        // Two groups that cross the road on the nearest corner crosswalks.
        var corners: [SIMD2<Float>] = [
            SIMD2<Float>(cx + ring, cz + ring),
            SIMD2<Float>(cx - ring, cz + ring),
            SIMD2<Float>(cx - ring, cz - ring),
            SIMD2<Float>(cx + ring, cz - ring)
        ]
        corners.sort { simd_length($0 - focus) < simd_length($1 - focus) }
        var crossingSpecs = 0
        for cornerPoint in corners where crossingSpecs < 2 {
            let cornerSx: Float = cornerPoint.x >= cx ? 1.0 : -1.0
            let cornerSz: Float = cornerPoint.y >= cz ? 1.0 : -1.0
            var path: [SIMD2<Float>]? = nil
            // Prefer crossing the north or south road along the corner's x.
            let neighborRow = row + (cornerSz > 0 ? 1 : -1)
            let zNeighborValid = (neighborRow >= 1 && neighborRow < CityPlan.chunkCount)
                || (row == 1 && cornerSz < 0)
            if zNeighborValid {
                let b = SIMD2<Float>(cornerPoint.x, cz + cornerSz * 84.8)
                let c = b + SIMD2<Float>(-cornerSx * 10.0, 0.0)
                path = [cornerPoint, b, c]
            } else {
                let neighborCol = col + (cornerSx > 0 ? 1 : -1)
                if neighborCol >= 0 && neighborCol < CityPlan.chunkCount {
                    let b = SIMD2<Float>(cx + cornerSx * 84.8, cornerPoint.y)
                    let c = b + SIMD2<Float>(0.0, -cornerSz * 10.0)
                    path = [cornerPoint, b, c]
                }
            }
            guard let crossingPath = path else { continue }
            crossingSpecs += 1
            specs.append(GroupSpec(
                memberCount: 3,
                role: .crossing,
                path: crossingPath,
                startAnchor: cornerPoint,
                pathIndex: 1,
                closed: false,
                speed: 1.12 + nextRandom() * 0.34,
                crossingSegment: 0,
                isBusStop: false,
                homeYaw: 0.0
            ))
        }
        // Fallback if both corners were on the map edge.
        while crossingSpecs < 2 {
            crossingSpecs += 1
            let a = SIMD2<Float>(cx + ring, cz - 20.0 + Float(crossingSpecs) * 8.0)
            let p0 = a + SIMD2<Float>(0.0, 18.0)
            specs.append(GroupSpec(
                memberCount: 3,
                role: .stroller,
                path: [a, p0],
                startAnchor: a,
                pathIndex: 1,
                closed: false,
                speed: 1.2,
                crossingSegment: -1,
                isBusStop: false,
                homeYaw: 0.0
            ))
        }

        // Bus stop crowds: nearest block stop and a second block stop.
        var stopBlocks: [(col: Int, row: Int)] = [(col, row)]
        if col + 1 < CityPlan.chunkCount {
            stopBlocks.append((col + 1, row))
        } else if col - 1 >= 0 {
            stopBlocks.append((col - 1, row))
        }
        for block in stopBlocks {
            guard let stop = PedestrianWorld.blockBusStop(col: block.col, row: block.row) else { continue }
            let bx = CityPlan.chunkCenter(col: block.col, row: block.row).x
            let east = stop.x > bx
            let anchor = SIMD2<Float>(bx + (east ? 64.7 : -64.7), stop.y)
            specs.append(GroupSpec(
                memberCount: 5,
                role: .busWaiter,
                path: [anchor],
                startAnchor: anchor,
                pathIndex: 0,
                closed: false,
                speed: 0.0,
                crossingSegment: -1,
                isBusStop: true,
                homeYaw: east ? Float.pi * 0.5 : -Float.pi * 0.5
            ))
        }

        // M9 pairs walk side by side along the nearest sidewalk edge.
        for pairIndex in 0..<2 {
            let lateral: Float = (pairIndex == 0 ? -1.55 : 1.55) + (pairIndex == 0 ? 0.0 : 0.35)
            let half: Float = 16.0 + nextRandom() * 4.0
            let p0t = bestProjection - edge.tangent * half + edge.inward * lateral
            let p1t = bestProjection + edge.tangent * half + edge.inward * lateral
            var pa = clampEdgePoint(p0t)
            var pb = clampEdgePoint(p1t)
            if simd_length(pb - pa) < 8.0 {
                pa = clampEdgePoint(bestProjection - edge.tangent * Float(12.0) + edge.inward * lateral)
                pb = clampEdgePoint(bestProjection + edge.tangent * Float(12.0) + edge.inward * lateral)
            }
            let startT: Float = 0.22 + nextRandom() * 0.2
            let start = pa + (pb - pa) * startT
            specs.append(GroupSpec(
                memberCount: 2,
                role: .stroller,
                path: [pa, pb],
                startAnchor: start,
                pathIndex: 1,
                closed: false,
                speed: 1.22 + nextRandom() * 0.20,
                crossingSegment: -1,
                isBusStop: false,
                homeYaw: 0.0
            ))
        }
        // M9 bench sitters on the two nearest block benches.
        let cityBenchSpots: [(Float, Float, Float)] = [
            (-28.0, -66.0, 0.0), (30.0, 66.0, Float.pi),
            (66.0, -18.0, -Float.pi * 0.5), (-66.0, 24.0, Float.pi * 0.5)
        ]
        let sortedBenches = cityBenchSpots.sorted {
            let da = simd_length(SIMD2<Float>(cx + $0.0, cz + $0.1) - focus)
            let db = simd_length(SIMD2<Float>(cx + $1.0, cz + $1.1) - focus)
            return da < db
        }
        for (seatIndex, spot) in sortedBenches.prefix(2).enumerated() {
            let yaw = spot.2
            let right = SIMD2<Float>(-cosf(yaw), sinf(yaw))
            let seat = SIMD2<Float>(cx + spot.0, cz + spot.1) + right * (seatIndex == 0 ? -0.22 : 0.22)
            specs.append(GroupSpec(
                memberCount: 1,
                role: .benchSitter,
                path: [seat],
                startAnchor: seat,
                pathIndex: 0,
                closed: false,
                speed: 0.0,
                crossingSegment: -1,
                isBusStop: false,
                homeYaw: yaw
            ))
        }
        // M9 cops on foot near downtown: two officers patrol the nearest edge.
        for patrolIndex in 0..<2 {
            let lateral: Float = patrolIndex == 0 ? 2.0 : -2.0
            let half: Float = 15.0
            let p0 = clampEdgePoint(bestProjection - edge.tangent * half + edge.inward * lateral)
            let p1 = clampEdgePoint(bestProjection + edge.tangent * half + edge.inward * lateral)
            let start = p0 + (p1 - p0) * (0.3 + Float(patrolIndex) * 0.35)
            specs.append(GroupSpec(
                memberCount: 1,
                role: .footPatrol,
                path: [p0, p1],
                startAnchor: start,
                pathIndex: 1,
                closed: false,
                speed: 1.24 + Float(patrolIndex) * 0.06,
                crossingSegment: -1,
                isBusStop: false,
                homeYaw: 0.0
            ))
        }
        return specs
    }

    private mutating func ensurePopulation(_ focus: SIMD2<Float>, world: CityCollisionWorld) {
        guard focus.x.isFinite, focus.y.isFinite else { return }
        let safeFocus = SIMD2<Float>(
            min(max(focus.x, -560.0), 560.0),
            min(max(focus.y, -548.0), 560.0)
        )
        let beachNow = safeFocus.y < -438.0
        if beachNow != zoneBeach || simd_distance(safeFocus, populationAnchor) > 55.0 {
            rebuildPopulation(around: safeFocus, world: world)
            return
        }
        for group in groups where !group.isBusStop && group.speed > 0.0 {
            if simd_distance(group.anchor, safeFocus) > 88.0 {
                rebuildPopulation(around: safeFocus, world: world)
                return
            }
        }
    }

    // MARK: - Simulation

    private mutating func advanceGroup(_ group: inout PedestrianGroup, dt: Float) {
        guard group.path.count >= 2, group.speed > 0.0 else { return }
        var target = group.path[group.pathIndex]
        var to = target - group.anchor
        var dist = simd_length(to)
        if dist < 0.5 {
            if group.closed {
                group.pathIndex = (group.pathIndex + 1) % group.path.count
            } else if group.pathDirection > 0 {
                if group.pathIndex >= group.path.count - 1 {
                    group.pathDirection = -1
                    group.pathIndex = max(group.path.count - 2, 0)
                } else {
                    group.pathIndex += 1
                }
            } else {
                if group.pathIndex <= 0 {
                    group.pathDirection = 1
                    group.pathIndex = min(1, group.path.count - 1)
                } else {
                    group.pathIndex -= 1
                }
            }
            target = group.path[group.pathIndex]
            to = target - group.anchor
            dist = simd_length(to)
        }
        guard dist > 0.001 else { return }
        let dir = to / dist
        let targetYaw = atan2f(dir.x, dir.y)
        group.yaw = PlayerController.moveTowardAngle(current: group.yaw, target: targetYaw, maxStep: 6.0 * dt)
        group.anchor += dir * min(dist, group.speed * dt)
    }

    mutating func update(
        deltaTime: Float,
        focus: SIMD2<Float>,
        playerInCar: Bool,
        vehicles: [PedestrianVehicle],
        world: CityCollisionWorld,
        updateFrame: UInt64? = nil,
        quality: GraphicsQuality = .high
    ) {
        let dt = deltaTime.isFinite ? min(max(deltaTime, 0.0), 0.1) : 0.0
        guard dt > 0.0 else { return }
        simulationTime += dt
        ensurePopulation(focus, world: world)
        for groupIndex in groups.indices {
            if groups[groupIndex].isBusStop { continue }
            var group = groups[groupIndex]
            advanceGroup(&group, dt: dt)
            groups[groupIndex] = group
        }
        for pedIndex in peds.indices {
            var ped = peds[pedIndex]
            var loopDt = dt
            if let frame = updateFrame {
                let dx = ped.position.x - focus.x
                let dz = ped.position.z - focus.y
                let distanceSq = dx * dx + dz * dz
                let rawTier = M22UpdateRules.tier(distanceSq: distanceSq, quality: quality)
                let tier = M22UpdateRules.promote(tier: rawTier, distanceSq: distanceSq)
                let multiplier = M22UpdateRules.stepMultiplier(tier: tier, frame: frame, serial: pedIndex)
                if multiplier == 0 { continue }
                loopDt = M22UpdateRules.accumulatedDelta(deltaTime: dt, multiplier: multiplier)
            }
            // Inner shadow: the whole pedestrian update uses the stepped dt.
            let dt = loopDt
            ped.hurtCooldown = max(0.0, ped.hurtCooldown - dt)
            ped.combatReaction.update(deltaTime: dt)
            ped.m16DodgeTimer = max(0.0, ped.m16DodgeTimer - dt)
            ped.m16FleeTimer = max(0.0, ped.m16FleeTimer - dt)
            let m16FlinchNow = ped.combatReaction.serial != ped.m16LastHitSerial
            if m16FlinchNow { ped.m16LastHitSerial = ped.combatReaction.serial }
            if ped.gunReactionTimer > 0.0 {
                ped.gunReactionTimer = max(0.0, ped.gunReactionTimer - dt)
                if ped.gunReactionTimer <= 0.0 { ped.gunReaction = nil }
            }
            if ped.combatDead {
                peds[pedIndex] = ped
                continue
            }
            if ped.groupIndex < 0 || ped.groupIndex >= groups.count { continue }
            let group = groups[ped.groupIndex]
            let arch = M9ArchetypeCatalog.archetype(forSkinStyle: ped.style)
            if ped.role == .benchSitter {
                // M9 seated pedestrians hold the bench, face outward and
                // breathe/check their phone while seated.
                ped.isSeated = true
                ped.crowdState = .idleStreetLife
                ped.crowdStateTimer += dt
                ped.noticeTimer = 0.0
                ped.pauseTimer = 0.0
                ped.currentSpeed = 0.0
                ped.yaw = PlayerController.moveTowardAngle(current: ped.yaw, target: ped.homeYaw, maxStep: 5.0 * dt)
                let ground = world.groundHeight(x: ped.position.x, z: ped.position.z)
                ped.position = SIMD3<Float>(ped.position.x, ground, ped.position.z)
                let sitPhone: Float = ped.hasPhone ? 0.55 : 0.0
                ped.animation = CharacterRig.updatedCrowdAnimation(
                    ped.animation,
                    speed: 0.0,
                    deltaTime: dt,
                    hurry: false,
                    phoneTarget: sitPhone,
                    carryTarget: ped.hasBag ? 1.0 : 0.0,
                    turnRate: 0.0,
                    sitTarget: 1.0,
                    footstepScale: arch.cadenceScale,
                    phoneCallTarget: (ped.hasPhone && ped.m16PhoneCall) ? 1.0 : 0.0,
                    sitLeanTarget: ped.hasPhone ? 0.25 : 0.10,
                    flinchTriggered: m16FlinchNow
                )
                ped.isCrossing = false
                peds[pedIndex] = ped
                continue
            }
            let groupForward = SIMD2<Float>(sinf(group.yaw), cosf(group.yaw))
            let groupRight = SIMD2<Float>(-cosf(group.yaw), sinf(group.yaw))
            let target = group.anchor + groupRight * ped.formationSide - groupForward * ped.formationBack
            let prev = SIMD2<Float>(ped.position.x, ped.position.z)

            var startle = false
            var pushDir = SIMD2<Float>(0.0, 0.0)
            for vehicle in vehicles {
                let carCenter = SIMD2<Float>(vehicle.state.position.x, vehicle.state.position.z)
                let carForward = VehiclePhysics.forward(yaw: vehicle.state.yaw)
                let carRight = VehiclePhysics.right(yaw: vehicle.state.yaw)
                let carSpeed = abs(vehicle.state.speed)
                let reach = max(vehicle.definition.halfLength - vehicle.definition.collisionRadius, 0.0)
                let carRadius = max(vehicle.definition.collisionRadius, 0.3)
                let probeOffsets = [carForward * reach, SIMD2<Float>(0.0, 0.0), carForward * -reach]
                for offset in probeOffsets {
                    let probe = carCenter + offset
                    let delta = prev - probe
                    let dist = simd_length(delta)
                    let danger = carRadius + M16CrowdRules.carDangerRadius
                    guard dist < danger else { continue }
                    guard M16CrowdRules.shouldStepBack(carSpeed: carSpeed, distance: dist - carRadius) else { continue }
                    startle = true
                    let away: SIMD2<Float>
                    if dist > 0.001 {
                        away = delta / dist
                    } else {
                        away = carRight
                    }
                    let sideSign: Float = simd_dot(delta, carRight) >= 0.0 ? 1.0 : -1.0
                    let sideDir = carRight * sideSign
                    let closing: Float = simd_dot(vehicle.state.velocity, away)
                    let aheadKick = carForward * (closing > 0.0 ? 0.4 : -0.2)
                    let blend = sideDir * 0.72 + away * 0.64 + aheadKick
                    let strength = 0.55 + max(0.0, (danger - dist) / danger) * 1.35
                    pushDir += (simd_length(blend) > 0.001 ? simd_normalize(blend) : sideDir) * strength
                }
            }
            if startle {
                let bold = min(max(ped.traits.boldness, 0.0), 1.0)
                ped.hurryTimer = max(ped.hurryTimer, 1.15 + 0.55 * (1.0 - bold))
                ped.m16DodgeTimer = max(ped.m16DodgeTimer, M16CrowdRules.dodgeDuration)
                if simd_length(pushDir) > 0.001 {
                    let dir = simd_normalize(pushDir)
                    ped.sidestep = ped.sidestep * 0.5 + dir * M16CrowdRules.stepBackSpeed
                    ped.sidestepTimer = max(ped.sidestepTimer, M16CrowdRules.stepBackDuration)
                }
            } else {
                ped.hurryTimer = max(0.0, ped.hurryTimer - dt)
                ped.sidestepTimer = max(0.0, ped.sidestepTimer - dt)
                if ped.sidestepTimer <= 0.0 {
                    ped.sidestep *= expf(-6.0 * dt)
                }
            }

            // M16: dodge away from a nearby fight and turn the head toward
            // the player when close enough to notice them.
            let playerDelta = focus - prev
            let playerDist = simd_length(playerDelta)
            let fightActive = ped.combatReaction.kind != .none || ped.hurtCooldown > 0.0
            let fightNear = M16CrowdRules.shouldDodgeFight(playerDistance: playerDist, fightActive: fightActive)
            if fightNear {
                let away: SIMD2<Float> = playerDist > 0.001 ? playerDelta / playerDist : -groupForward
                ped.sidestep = ped.sidestep * 0.6 - away * M16CrowdRules.dodgeSpeed
                ped.sidestepTimer = max(ped.sidestepTimer, 0.50)
                ped.m16DodgeTimer = max(ped.m16DodgeTimer, M16CrowdRules.dodgeDuration)
            }

            // M9 phone stops and crosswalk waits. Hurrying cancels both.
            if ped.hurryTimer > 0.0 {
                ped.pauseTimer = 0.0
                ped.waitTimer = 0.0
            } else {
                if ped.role == .crossing && ped.waitTimer > 0.0 {
                    ped.waitTimer = max(0.0, ped.waitTimer - dt)
                }
                if ped.pauseTimer > 0.0 {
                    ped.pauseTimer = max(0.0, ped.pauseTimer - dt)
                    if ped.pauseTimer <= 0.0 {
                        ped.nextPauseTimer = 6.0 + Float((ped.id * 5) % 9)
                    }
                } else if ped.hasPhone && !group.isBusStop && ped.role != .footPatrol && ped.role != .crossing {
                    ped.nextPauseTimer -= dt
                    if ped.nextPauseTimer <= 0.0 {
                        ped.pauseTimer = 1.8 + Float((ped.id * 3) % 5) * 0.35
                    }
                }
            }
            let phonePause = ped.pauseTimer > 0.0
            let crossWait = ped.role == .crossing && ped.waitTimer > 0.0
            let holding = phonePause || crossWait

            // M20 crowd state: seated, hit, panic flee, notice, avoid, idle or
            // stroll, with a per-person reaction delay and hold timers.
            let gunFleeNow = ped.gunReaction == .flee || ped.m16FleeTimer > 0.0
            let gunOtherNow = ped.gunReaction != nil && !gunFleeNow
            let movingNow = group.speed > 0.0 && !holding
            let nextCrowdState = M20CrowdRules.nextState(
                current: ped.crowdState,
                stateTimer: ped.crowdStateTimer,
                noticeTimer: ped.noticeTimer,
                traits: ped.traits,
                seated: false,
                hitKind: ped.combatReaction.kind,
                gunFlee: gunFleeNow,
                gunOther: gunOtherNow,
                carDanger: startle,
                fightNear: fightNear,
                holding: holding,
                moving: movingNow
            )
            if nextCrowdState != ped.crowdState {
                ped.crowdState = nextCrowdState
                ped.crowdStateTimer = 0.0
                ped.noticeTimer = 0.0
            } else {
                ped.crowdStateTimer += dt
                if nextCrowdState == .notice { ped.noticeTimer += dt }
            }
            var next = prev
            let toTarget = target - prev
            let targetDist = simd_length(toTarget)
            if targetDist > 0.001 && !holding {
                let pace = min(max((ped.traits.walkSpeed - 1.05) / 0.75, 0.0), 1.0)
                let followRate: Float = group.isBusStop ? 2.6 : 5.5 * (0.90 + 0.15 * pace)
                let baseStep = targetDist * (1.0 - expf(-followRate * dt))
                let extra = ped.hurryTimer > 0.0 ? 0.45 * dt : 0.0
                next += (toTarget / targetDist) * min(targetDist, baseStep + extra)
            }
            if simd_length(ped.sidestep) > 0.01 {
                next += ped.sidestep * dt
                ped.sidestep *= expf(-3.2 * dt)
            }
            if ped.hurryTimer > 0.0 && simd_length(pushDir) > 0.001 {
                next += simd_normalize(pushDir) * 1.9 * dt
            }

            next.x = min(max(next.x, -CityPlan.worldLimit + 1.0), CityPlan.worldLimit - 1.0)
            next.y = min(max(next.y, PedestrianWorld.promenadeMinZ), CityPlan.worldLimit - 1.0)
            let targetGround = world.groundHeight(x: next.x, z: next.y)
            let boxes = world.colliders(near: next)
            let resolved = PlayerController.resolveHorizontal(
                origin: prev, target: next, feetY: targetGround, radius: 0.32, height: 1.70, boxes: boxes
            )
            var finalPoint = SIMD2<Float>(
                min(max(resolved.x, -CityPlan.worldLimit + 0.8), CityPlan.worldLimit - 0.8),
                min(max(resolved.y, PedestrianWorld.promenadeMinZ), CityPlan.worldLimit - 0.8)
            )
            var finalGround = world.groundHeight(x: finalPoint.x, z: finalPoint.y)
            if world.isPointBlocked(x: finalPoint.x, y: finalGround + 0.9, z: finalPoint.y, margin: 0.04) {
                // Never accept a position inside a building box; hold ground.
                finalPoint = prev
                finalGround = world.groundHeight(x: finalPoint.x, z: finalPoint.y)
            }
            let moved = finalPoint - prev
            let instSpeed = simd_length(moved) / dt
            ped.currentSpeed = ped.currentSpeed * 0.68 + instSpeed * 0.32
            let yawBefore = ped.yaw
            if simd_length(moved) > 0.001 {
                let moveYaw = atan2f(moved.x, moved.y)
                ped.yaw = PlayerController.moveTowardAngle(current: ped.yaw, target: moveYaw, maxStep: ped.traits.turnRate * dt)
            } else if group.isBusStop {
                ped.yaw = PlayerController.moveTowardAngle(current: ped.yaw, target: ped.homeYaw, maxStep: min(4.0, ped.traits.turnRate * 0.6) * dt)
            }
            let yawDelta = PlayerController.wrapAngle(ped.yaw - yawBefore)
            let turnRate = min(max(yawDelta / max(dt, 0.001) * 0.24, -1.0), 1.0)
            ped.position = SIMD3<Float>(finalPoint.x, finalGround, finalPoint.y)
            if ped.role == .crossing && group.crossingSegment >= 0 {
                let activeSegment = group.pathDirection > 0 ? group.pathIndex - 1 : group.pathIndex
                ped.isCrossing = activeSegment == group.crossingSegment
            } else {
                ped.isCrossing = false
            }
            let hurried = ped.hurryTimer > 0.0
            let phoneTarget: Float = ((ped.hasPhone && !hurried) || (phonePause && ped.hasPhone)) ? 1.0 : 0.0
            let carryTarget: Float = ped.hasBag ? 1.0 : 0.0
            let animSpeed = holding ? 0.0 : max(ped.currentSpeed, hurried ? 2.9 : 0.0)
            let playerLook: Float = (!hurried && playerDist < M16CrowdRules.lookRadius)
                ? M16CrowdRules.lookYaw(toX: playerDelta.x, toZ: playerDelta.y, yaw: ped.yaw)
                : 0.0
            var lookTarget = playerLook
            var lookPitch: Float = 0.02
            if ped.crowdState == .idleStreetLife {
                if phonePause {
                    lookTarget = 0.0
                    lookPitch = 0.24
                } else if playerLook == 0.0 {
                    lookTarget = M20CrowdRules.idleLookYaw(
                        time: simulationTime + ped.crowdStateTimer, id: ped.id
                    )
                    lookPitch = 0.0
                }
            } else if ped.crowdState == .notice && simd_length(pushDir) > 0.001 {
                let threatYaw = atan2f(-pushDir.x, -pushDir.y)
                let deltaYaw = PlayerController.wrapAngle(threatYaw - ped.yaw)
                lookTarget = min(max(deltaYaw, -M16CrowdRules.lookYawLimit), M16CrowdRules.lookYawLimit)
                lookPitch = 0.02
            }
            ped.animation = CharacterRig.updatedLookAt(ped.animation, targetYaw: lookTarget, targetPitch: lookPitch, deltaTime: dt)
            let phoneCallTarget: Float = (ped.hasPhone && ped.m16PhoneCall && (phonePause || group.isBusStop)) ? 1.0 : 0.0
            let fleeTarget: Float = (ped.gunReaction == .flee || ped.m16FleeTimer > 0.0) ? 1.0 : 0.0
            let noticeTarget: Float = ped.crowdState == .notice ? 1.0 : 0.0
            ped.animation = CharacterRig.updatedCrowdAnimation(
                ped.animation,
                speed: animSpeed,
                deltaTime: dt,
                hurry: hurried,
                phoneTarget: phoneTarget,
                carryTarget: carryTarget,
                turnRate: turnRate,
                sitTarget: 0.0,
                footstepScale: arch.cadenceScale * (0.9 + 0.1 * arch.strideScale) * ped.traits.strideCadence,
                dodgeTarget: ped.m16DodgeTimer > 0.0 ? 1.0 : 0.0,
                fleeTarget: fleeTarget,
                phoneCallTarget: phoneCallTarget,
                performerTarget: 0.0,
                sitLeanTarget: 0.0,
                flinchTriggered: m16FlinchNow,
                noticeTarget: noticeTarget
            )
            peds[pedIndex] = ped
        }

        // M20 steering pass: personal space, lane bounds, cars and props.
        // Seated people and bus waiters hold their spots.
        steeringPush.removeAll(keepingCapacity: true)
        for _ in peds.indices { steeringPush.append(SIMD2<Float>(0, 0)) }
        for i in peds.indices {
            let a = peds[i]
            guard a.role != .benchSitter, !a.combatDead else { continue }
            let aSteer = a.role != .busWaiter
            let pa = SIMD2<Float>(a.position.x, a.position.z)
            for j in (i + 1)..<peds.count {
                let b = peds[j]
                guard b.role != .benchSitter, !b.combatDead else { continue }
                let bSteer = b.role != .busWaiter
                if !aSteer && !bSteer { continue }
                let pb = SIMD2<Float>(b.position.x, b.position.z)
                let dx = pa.x - pb.x
                let dz = pa.y - pb.y
                if abs(dx) > M20CrowdRules.personalRadius || abs(dz) > M20CrowdRules.personalRadius { continue }
                let push = M20CrowdRules.separationPush(a: pa, b: pb)
                if push.x != 0.0 || push.y != 0.0 {
                    if aSteer { steeringPush[i] += push }
                    if bSteer { steeringPush[j] -= push }
                }
            }
        }
        for pedIndex in peds.indices {
            var ped = peds[pedIndex]
            guard ped.role != .benchSitter, ped.role != .busWaiter, !ped.combatDead else { continue }
            let origin = SIMD2<Float>(ped.position.x, ped.position.z)
            var next = origin + steeringPush[pedIndex]
            let sepLen = simd_length(steeringPush[pedIndex])
            if sepLen > M20CrowdRules.maxSeparationStep {
                next = origin + steeringPush[pedIndex] / sepLen * M20CrowdRules.maxSeparationStep
            }
            if ped.groupIndex >= 0, ped.groupIndex < groups.count {
                let group = groups[ped.groupIndex]
                if group.path.count >= 2 {
                    let isPromenade = group.anchor.y < -457.0
                    let halfWidth = M20CrowdRules.corridorHalfWidth(role: ped.role, isPromenade: isPromenade)
                    if halfWidth > 0.0 {
                        next = M20CrowdRules.clampToCorridor(point: next, path: group.path, maxLateral: halfWidth)
                    }
                }
            }
            for vehicle in vehicles {
                let carCenter = SIMD2<Float>(vehicle.state.position.x, vehicle.state.position.z)
                let carForward = VehiclePhysics.forward(yaw: vehicle.state.yaw)
                let reach = max(vehicle.definition.halfLength - vehicle.definition.collisionRadius, 0.0)
                let carRadius = max(vehicle.definition.collisionRadius, 0.3)
                let probes = [carCenter + carForward * reach, carCenter, carCenter - carForward * reach]
                for probe in probes {
                    let push = M20CrowdRules.circlePush(
                        point: next, center: probe,
                        minDistance: carRadius + M20CrowdRules.carBodyRadius
                    )
                    if push.x != 0.0 || push.y != 0.0 {
                        let len = simd_length(push)
                        next += len > 0.30 ? push / len * 0.30 : push
                    }
                }
            }
            let propPush = propPushNear(next, pedRadius: M20CrowdRules.bodyRadius)
            if propPush.x != 0.0 || propPush.y != 0.0 {
                let len = simd_length(propPush)
                next += len > 0.25 ? propPush / len * 0.25 : propPush
            }
            next.x = min(max(next.x, -CityPlan.worldLimit + 1.0), CityPlan.worldLimit - 1.0)
            next.y = min(max(next.y, PedestrianWorld.promenadeMinZ), CityPlan.worldLimit - 1.0)
            let targetGround = world.groundHeight(x: next.x, z: next.y)
            let boxes = world.colliders(near: next)
            let resolved = PlayerController.resolveHorizontal(
                origin: origin, target: next, feetY: targetGround, radius: 0.32, height: 1.70, boxes: boxes
            )
            var finalPoint = SIMD2<Float>(
                min(max(resolved.x, -CityPlan.worldLimit + 0.8), CityPlan.worldLimit - 0.8),
                min(max(resolved.y, PedestrianWorld.promenadeMinZ), CityPlan.worldLimit - 0.8)
            )
            var finalGround = world.groundHeight(x: finalPoint.x, z: finalPoint.y)
            if world.isPointBlocked(x: finalPoint.x, y: finalGround + 0.9, z: finalPoint.y, margin: 0.04) {
                finalPoint = origin
                finalGround = world.groundHeight(x: finalPoint.x, z: finalPoint.y)
            }
            ped.position = SIMD3<Float>(finalPoint.x, finalGround, finalPoint.y)
            peds[pedIndex] = ped
        }
    }

    // MARK: - Queries and impacts

    func visibleCount(near point: SIMD2<Float>, radius: Float) -> Int {
        guard point.x.isFinite, point.y.isFinite, radius.isFinite, radius > 0.0 else { return 0 }
        let rSq = radius * radius
        var count = 0
        for ped in peds {
            let dx = ped.position.x - point.x
            let dz = ped.position.z - point.y
            if dx * dx + dz * dz <= rSq { count += 1 }
        }
        return count
    }

    var crossingCount: Int {
        peds.filter { $0.isCrossing }.count
    }

    var busWaiterCount: Int {
        peds.filter { $0.role == .busWaiter }.count
    }

    var bagCount: Int {
        peds.filter { $0.hasBag }.count
    }

    var phoneCount: Int {
        peds.filter { $0.hasPhone }.count
    }

    var distinctStyles: Int {
        Set(peds.map { $0.style }).count
    }

    var seatedCount: Int {
        peds.filter { $0.role == .benchSitter }.count
    }

    var footPatrolCount: Int {
        peds.filter { $0.role == .footPatrol }.count
    }

    var pairWalkersCount: Int {
        peds.filter { ped in
            guard ped.groupIndex >= 0, ped.groupIndex < groups.count else { return false }
            return groups[ped.groupIndex].members.count == 2 && ped.role == .stroller
        }.count
    }

    var phonePausedCount: Int {
        peds.filter { $0.pauseTimer > 0.0 && $0.role != .benchSitter }.count
    }

    var crosswalkWaitingCount: Int {
        peds.filter { $0.role == .crossing && $0.waitTimer > 0.0 }.count
    }

    // MARK: - M13 combat

    var alivePedestrianCount: Int {
        peds.filter { !$0.combatDead && $0.role != .footPatrol }.count
    }

    /// Applies one bullet or pellet hit. Returns nil for invalid or dead targets.
    mutating func applyBulletHit(
        index: Int,
        weapon: WeaponDefinition,
        zone: HitZone,
        distance: Float,
        source: DamageSource
    ) -> PedestrianCombatOutcome? {
        guard index >= 0, index < peds.count, !peds[index].combatDead else { return nil }
        let damage = WeaponRules.damage(weapon: weapon, zone: zone, distance: distance)
        return applyCombatDamage(index: index, damage: damage, source: source)
    }

    /// Applies a melee contact. Returns nil for invalid or dead targets.
    mutating func applyMeleeHit(index: Int, contact: MeleeContact) -> PedestrianCombatOutcome? {
        guard index >= 0, index < peds.count, !peds[index].combatDead else { return nil }
        let source: DamageSource = contact.move == .heavy ? .heavyPunch : .punch
        return applyCombatDamage(index: index, damage: contact.damage, source: source)
    }

    private mutating func applyCombatDamage(index: Int, damage: Float, source: DamageSource) -> PedestrianCombatOutcome {
        let isCop = peds[index].role == .footPatrol
        let amount = damage.isFinite ? max(damage, 0.0) : 0.0
        peds[index].combatHealth = max(0.0, peds[index].combatHealth - amount)
        let killed = peds[index].combatHealth <= 0.0
        let reaction: HitReactionKind
        if killed {
            reaction = .knockdown
            peds[index].combatDead = true
            peds[index].gunReaction = .flee
            peds[index].gunReactionTimer = 0.0
        } else {
            reaction = HitReactionRules.reaction(for: amount, source: source, isCop: isCop)
        }
        peds[index].combatReaction.apply(reaction)
        peds[index].hurtCooldown = max(peds[index].hurtCooldown, 1.5)
        let pos = SIMD2<Float>(peds[index].position.x, peds[index].position.z)
        return PedestrianCombatOutcome(damage: amount, killed: killed, reaction: reaction, position: pos)
    }

    /// Civilians near a drawn gun run, put their hands up or call the police.
    /// Returns the number who called the police.
    mutating func reactToGun(player: SIMD2<Float>, isAiming: Bool) -> Int {
        var called = 0
        for i in peds.indices where !peds[i].combatDead && peds[i].gunReaction == nil {
            let point = SIMD2<Float>(peds[i].position.x, peds[i].position.z)
            let dist = simd_distance(point, player)
            if peds[i].role == .footPatrol {
                guard dist <= GunReactionRules.radius else { continue }
                peds[i].gunReaction = .callPolice
                peds[i].gunReactionTimer = 5.0
                called += 1
                continue
            }
            guard GunReactionRules.shouldReact(distance: dist, isCop: false) else { continue }
            let reaction = GunReactionRules.reaction(seed: peds[i].id, distance: dist)
            if reaction == .callPolice { called += 1 }
            peds[i].gunReaction = reaction
            peds[i].gunReactionTimer = 7.0
            if reaction == .flee {
                peds[i].m16FleeTimer = M16CrowdRules.fleeHurryTime
                peds[i].hurryTimer = max(peds[i].hurryTimer, M16CrowdRules.fleeHurryTime)
            }
        }
        return called
    }

    /// Marks pedestrians touched by the driven car and makes them jump clear.
    /// Returns true when at least one new impact happened this frame.
    mutating func checkDrivenCarHit(state: VehicleState, definition: CarDefinition) -> Bool {
        let center = SIMD2<Float>(state.position.x, state.position.z)
        let forward = VehiclePhysics.forward(yaw: state.yaw)
        let right = VehiclePhysics.right(yaw: state.yaw)
        let reach = max(definition.halfLength - definition.collisionRadius, 0.0)
        let radius = max(definition.collisionRadius, 0.3)
        let probes = [center + forward * reach, center, center - forward * reach]
        var hit = false
        lastHitPedestrianPositions.removeAll(keepingCapacity: true)
        for i in peds.indices where peds[i].hurtCooldown <= 0.0 {
            let point = SIMD2<Float>(peds[i].position.x, peds[i].position.z)
            for probe in probes {
                let delta = point - probe
                let limit = radius + 0.36
                if simd_dot(delta, delta) < limit * limit {
                    hit = true
                    lastHitPedestrianPositions.append(point)
                    peds[i].hurtCooldown = 2.5
                    peds[i].hurryTimer = 2.0
                    let dir = simd_length(delta) > 0.001 ? simd_normalize(delta) : right
                    peds[i].sidestep = dir * 3.0
                    peds[i].sidestepTimer = 0.85
                    break
                }
            }
        }
        return hit
    }
}
