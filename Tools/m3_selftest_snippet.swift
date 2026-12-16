// MARK: - M3 Marisol city, streaming, on-foot player, camera, cycle, minimap

func sameMatrix(_ a: simd_float4x4, _ b: simd_float4x4) -> Bool {
    a.columns.0 == b.columns.0
        && a.columns.1 == b.columns.1
        && a.columns.2 == b.columns.2
        && a.columns.3 == b.columns.3
}

// Day/night cycle: six minutes, moving sun, lights on at night.
checkNear(DayNightCycle.cycleDuration, 360.0, tolerance: 0.0001, "day/night cycle lasts 6 minutes")
let cycleStartTime = DayNightCycle.timeOfDay(at: 0.0)
checkNear(DayNightCycle.timeOfDay(at: DayNightCycle.cycleDuration), cycleStartTime, tolerance: 0.0001, "day/night cycle repeats after 360 s")
checkNear(DayNightCycle.timeOfDay(at: DayNightCycle.cycleDuration * 2.0), cycleStartTime, tolerance: 0.0001, "second 6-minute cycle matches the first")
check(DayNightCycle.timeOfDay(at: .nan).isFinite, "timeOfDay handles NaN elapsed time")
checkNear(DayNightCycle.sunElevation(atTime: 0.5), 1.0, tolerance: 0.0001, "sun peaks at noon")
checkNear(DayNightCycle.sunElevation(atTime: 0.0), -1.0, tolerance: 0.0001, "sun is lowest at midnight")
checkNear(DayNightCycle.sunElevation(atTime: 0.25), 0.0, tolerance: 0.0001, "sun rises at 06:00")
checkNear(DayNightCycle.nightFactor(atTime: 0.5), 0.0, tolerance: 0.001, "noon has no night factor")
checkNear(DayNightCycle.nightFactor(atTime: 0.0), 1.0, tolerance: 0.001, "midnight is full night")
checkNear(DayNightCycle.nightFactor(atTime: 0.80), 1.0, tolerance: 0.01, "launch time at dusk has lights on")
let sunMorning = DayNightCycle.sunDirection(atTime: 0.30)
let sunNoon = DayNightCycle.sunDirection(atTime: 0.50)
let sunEvening = DayNightCycle.sunDirection(atTime: 0.70)
check(simd_distance(sunMorning, sunNoon) > 0.25 && simd_distance(sunNoon, sunEvening) > 0.25, "sun moves across the sky during the day")
check(DayNightCycle.sunElevation(atTime: 0.5) > DayNightCycle.sunElevation(atTime: 0.3), "sun climbs from morning to noon")
check(sunNoon.y > sunMorning.y && sunMorning.y > 0.0, "sun direction rises toward noon")
let cycleSkyMidnight = DayNightCycle.state(atTime: 0.0)
let cycleSkyNoon = DayNightCycle.state(atTime: 0.5)
let cycleSkyWrapped = DayNightCycle.state(atTime: 1.0)
check(simd_distance(cycleSkyMidnight.keyColor, cycleSkyWrapped.keyColor) < 0.0001, "cycle state wraps smoothly at 24:00")
check(cycleSkyNoon.keyColor.x > cycleSkyMidnight.keyColor.x, "daylight key light is brighter than night")
var cycleStatesFinite = true
var cycleMaxLightJump: Float = 0.0
var previousSky = DayNightCycle.state(atTime: 0.0)
for step in 1...360 {
    let t = Float(step) / 360.0
    let sky = DayNightCycle.state(atTime: t)
    if !sky.keyColor.x.isFinite || !sky.keyColor.y.isFinite || !sky.keyColor.z.isFinite
        || !sky.horizonColor.x.isFinite || !sky.zenithColor.x.isFinite || !sky.fogDensity.isFinite
        || !sky.keyDirection.x.isFinite || !sky.keyDirection.y.isFinite || !sky.keyDirection.z.isFinite
        || !sky.sunDirection.x.isFinite || !sky.sunDirection.y.isFinite || !sky.sunDirection.z.isFinite {
        cycleStatesFinite = false
    }
    if sky.fogDensity < 0.0 || sky.bloomIntensity < 0.0 || sky.sunRadius <= 0.0 {
        cycleStatesFinite = false
    }
    cycleMaxLightJump = max(cycleMaxLightJump, simd_distance(sky.keyDirection, previousSky.keyDirection))
    previousSky = sky
}
check(cycleStatesFinite, "cycle sky states are finite and valid for a full 6-minute loop")
check(cycleMaxLightJump < 0.6, "cycle light direction changes smoothly (max step \(cycleMaxLightJump))")
let nanCycleState = DayNightCycle.state(atTime: .nan)
check(nanCycleState.keyColor.x.isFinite && nanCycleState.keyDirection.y.isFinite, "cycle state handles NaN time")
check(DayNightCycle.clockText(at: 0.0).count == 5, "clock text is HH:MM")

// City plan: fixed seed, grid, buildings, beach, courtyards.
checkEqual(CityPlan.chunkCount, 8, "city has an 8 x 8 chunk grid")
checkEqual(CityPlan.totalChunkCount, 64, "city has 64 chunks")
checkNear(CityPlan.cellSize * Float(CityPlan.chunkCount), 1200.0, tolerance: 0.001, "city grid spans 1.2 km x 1.2 km")
checkEqual(CityProto.road, 0, "road prototype index")
checkEqual(CityProto.building(style: .artDeco, floors: 3), 6, "first building prototype index")
checkEqual(CityProto.building(style: .modern, floors: 14), 29, "last building prototype index")
checkEqual(CityProto.signBase, 30, "sign prototype base index")
checkEqual(CityProto.signCount, 10, "ten neon sign prototypes")
checkEqual(CityProto.player, 42, "player prototype index")
checkEqual(CityProto.prototypeCount, 43, "43 shared prototypes")

var deterministicCity = true
var sameChunkInstances = 0
if let a = CityPlan.chunk(col: 2, row: 3), let b = CityPlan.chunk(col: 2, row: 3) {
    deterministicCity = a.colliders == b.colliders && a.buildings.count == b.buildings.count
        && a.instances.count == b.instances.count
    sameChunkInstances = a.instances.count
    if deterministicCity {
        for i in 0..<a.instances.count where a.instances[i].prototype != b.instances[i].prototype
            || !sameMatrix(a.instances[i].transform, b.instances[i].transform) {
            deterministicCity = false
        }
    }
} else {
    deterministicCity = false
}
check(deterministicCity && sameChunkInstances > 0, "same chunk coordinate regenerates identical geometry")
if let a = CityPlan.chunk(col: 2, row: 3), let b = CityPlan.chunk(col: 3, row: 3) {
    check(a.instances.count != b.instances.count || !sameMatrix(a.instances[0].transform, b.instances[0].transform), "neighbouring chunks differ")
} else {
    check(false, "neighbouring chunks exist")
}
check(CityPlan.chunk(col: -1, row: 0) == nil && CityPlan.chunk(col: 8, row: 8) == nil, "out-of-range chunk returns nil")

var allChunksExist = true
var protoIndicesValid = true
var transformsFinite = true
var beachHasNoBuildings = true
var beachHasPalmsAndWater = true
var blockBuildingsTotal = 0
var floorsInRange = true
var minFloorsSeen = 99
var maxFloorsSeen = 0
var stylesSeen = Set<Int>()
var courtyardBlocks = 0
var signWordIndicesValid = true
var buildingCollidersInsideCity = true
var beachChunkCount = 0
for row in 0..<CityPlan.chunkCount {
    for col in 0..<CityPlan.chunkCount {
        guard let spec = CityPlan.chunk(col: col, row: row) else {
            allChunksExist = false
            continue
        }
        for instance in spec.instances {
            if instance.prototype < 0 || instance.prototype >= CityProto.prototypeCount {
                protoIndicesValid = false
            }
            let t = instance.transform.columns.3
            if !t.x.isFinite || !t.y.isFinite || !t.z.isFinite {
                transformsFinite = false
            }
            for c in 0..<3 {
                let column = instance.transform[c]
                if !column.x.isFinite || !column.y.isFinite || !column.z.isFinite || !column.w.isFinite {
                    transformsFinite = false
                }
            }
        }
        if row == 0 {
            beachChunkCount += 1
            if !spec.buildings.isEmpty || !spec.colliders.isEmpty {
                beachHasNoBuildings = false
            }
            var hasWater = false
            var hasSand = false
            var hasPromenade = false
            var hasPalm = false
            var hasLamp = false
            for instance in spec.instances {
                if instance.prototype == CityProto.water { hasWater = true }
                if instance.prototype == CityProto.sand { hasSand = true }
                if instance.prototype == CityProto.promenade { hasPromenade = true }
                if instance.prototype == CityProto.palm { hasPalm = true }
                if instance.prototype == CityProto.lamp { hasLamp = true }
            }
            if !(hasWater && hasSand && hasPromenade && hasPalm && hasLamp) {
                beachHasPalmsAndWater = false
            }
        } else {
            if spec.buildings.isEmpty || spec.colliders.isEmpty {
                blockBuildingsTotal += 0
            }
            var hasCourtyard = false
            var hasLamp = false
            for instance in spec.instances {
                if instance.prototype == CityProto.courtyard { hasCourtyard = true }
                if instance.prototype == CityProto.lamp { hasLamp = true }
            }
            if hasCourtyard { courtyardBlocks += 1 }
            if !hasLamp { protoIndicesValid = false }
            for building in spec.buildings {
                blockBuildingsTotal += 1
                if building.floors < CityProto.buildingFloorMin || building.floors > CityProto.buildingFloorMax {
                    floorsInRange = false
                }
                minFloorsSeen = min(minFloorsSeen, building.floors)
                maxFloorsSeen = max(maxFloorsSeen, building.floors)
                stylesSeen.insert(building.style.rawValue)
                if building.signWordIndex < 0 || building.signWordIndex >= CityProto.signCount {
                    signWordIndicesValid = false
                }
                if !building.centerX.isFinite || !building.centerZ.isFinite || !building.signCenterY.isFinite {
                    transformsFinite = false
                }
                let collider = building.collider
                if collider.minX < -CityPlan.halfExtent || collider.maxX > CityPlan.halfExtent
                    || collider.minZ < -CityPlan.halfExtent || collider.maxZ > CityPlan.halfExtent {
                    buildingCollidersInsideCity = false
                }
            }
        }
    }
}
check(allChunksExist, "all 64 chunks generate")
check(protoIndicesValid, "all instances use valid prototypes and city blocks have lamps")
check(transformsFinite, "all instance transforms and building specs are finite")
checkEqual(beachChunkCount, 8, "row 0 is the 8-chunk beach strip")
check(beachHasNoBuildings, "beach chunks have no buildings or colliders")
check(beachHasPalmsAndWater, "beach chunks contain water, sand, promenade, palms and lamps")
check(blockBuildingsTotal > 100, "city blocks hold many buildings (\(blockBuildingsTotal))")
check(floorsInRange && minFloorsSeen == 3 && maxFloorsSeen == 14, "building floors span 3 to 14")
check(stylesSeen == Set<Int>([0, 1]), "both art-deco and modern buildings exist")
check(courtyardBlocks > 0, "courtyard blocks exist (\(courtyardBlocks))")
check(signWordIndicesValid, "building sign word indices are valid")
check(buildingCollidersInsideCity, "building collision boxes stay inside the 1.2 km grid")
for word in CityProto.signWords {
    check(ProceduralText.columnCount(for: word) > 0 && !ProceduralText.litCells(for: word).isEmpty, "sign word \(word) uses the pixel font")
}

// Collision world and ground heights.
let collisionWorld = CityCollisionWorld()
check(collisionWorld.colliders(inChunk: 0, row: 0).isEmpty, "beach chunk colliders are empty")
check(collisionWorld.colliders(inChunk: -1, row: 999).isEmpty, "invalid chunk collider query returns empty")
check(collisionWorld.colliders(inChunk: 4, row: 4).isEmpty == false, "city chunk has building colliders")
check(collisionWorld.colliders(near: SIMD2<Float>(.nan, .infinity)).isEmpty == false, "non-finite broadphase point falls back safely")
checkNear(collisionWorld.groundHeight(x: -375.0, z: -446.0), 0.0, tolerance: 0.0001, "city cell road height is 0")
checkNear(collisionWorld.groundHeight(x: -375.0, z: -375.0), 0.16, tolerance: 0.0001, "sidewalk slab height is 0.16")
checkNear(collisionWorld.groundHeight(x: -30.0, z: -472.0), 0.16, tolerance: 0.0001, "player start promenade height is 0.16")
checkNear(collisionWorld.groundHeight(x: -30.0, z: -520.0), 0.05, tolerance: 0.0001, "beach sand height is 0.05")
checkNear(collisionWorld.groundHeight(x: -30.0, z: -453.0), 0.0, tolerance: 0.0001, "coastal road height is 0")
let oceanGround = collisionWorld.groundHeight(x: -30.0, z: -900.0)
check(oceanGround.isFinite && oceanGround >= 0.0, "ocean ground query clamps to shore and is finite")
check(collisionWorld.groundHeight(x: .nan, z: .infinity).isFinite, "non-finite ground query is finite")

// Chunk streaming budget, load/unload, empty state.
let streamer = CityStreamer(radius: 2, loadBudget: 2, unloadBudget: 2)
checkEqual(streamer.loadedCount, 0, "streamer starts empty")
checkEqual(streamer.totalChunkCount, 64, "streamer reports 64 total chunks")
check(streamer.instances().isEmpty && streamer.loadedColliders().isEmpty, "empty streamer returns empty instance and collider lists")
let firstUpdate = streamer.update(focus: CityPlan.playerStart)
check(firstUpdate.loaded >= 1 && firstUpdate.loaded <= 2, "first streaming update loads within the 2-chunk budget")
for _ in 0..<40 {
    _ = streamer.update(focus: CityPlan.playerStart)
}
checkEqual(streamer.loadedCount, 15, "beach start loads the clipped 5 x 3 window (15 chunks)")
check(streamer.streamedBytes > 0, "loaded chunks report streamed bytes")
check(!streamer.instances().isEmpty, "loaded chunks provide instanced geometry")
var maxLoadedPerUpdate = 0
var maxUnloadedPerUpdate = 0
for _ in 0..<70 {
    let result = streamer.update(focus: SIMD2<Float>(500.0, 500.0))
    maxLoadedPerUpdate = max(maxLoadedPerUpdate, result.loaded)
    maxUnloadedPerUpdate = max(maxUnloadedPerUpdate, result.unloaded)
}
check(maxLoadedPerUpdate <= 2 && maxUnloadedPerUpdate <= 2, "load and unload budgets stay at 2 chunks per update")
checkEqual(streamer.loadedCount, 9, "far corner holds the clipped 3 x 3 window (9 chunks)")
check(!streamer.loadedColliders().isEmpty, "corner window has collision boxes")
let nanFocusResult = streamer.update(focus: SIMD2<Float>(.nan, .infinity))
check(nanFocusResult.loaded >= 0 && nanFocusResult.unloaded >= 0 && streamer.loadedCount >= 0, "NaN focus is handled")
streamer.clear()
checkEqual(streamer.loadedCount, 0, "clear unloads all chunks")
check(streamer.instances().isEmpty, "cleared streamer has no instances")

// On-foot movement, stamina, jump, gravity and kerbs.
var player = PlayerController.startState()
check(player.grounded, "player starts grounded")
checkNear(player.position.y, 0.16, tolerance: 0.0001, "player starts on the promenade")
checkNear(player.stamina, PlayerPhysicsConstants.maxStamina, tolerance: 0.0001, "player starts with full stamina")

let walkStep = PlayerController.update(
    state: player,
    input: PlayerInput(move: SIMD2<Float>(0.0, 1.0), run: false, sprint: false, jump: false),
    deltaTime: 0.1,
    cameraYaw: 0.0,
    world: collisionWorld
)
check(walkStep.position.z > player.position.z, "forward stick input moves north with camera yaw 0")
check(!walkStep.isSprinting, "walking is not sprinting")

var runner = PlayerController.startState()
for _ in 0..<30 {
    runner = PlayerController.update(
        state: runner,
        input: PlayerInput(move: SIMD2<Float>(0.0, 1.0), run: true, sprint: false, jump: false),
        deltaTime: 0.05,
        cameraYaw: 0.0,
        world: collisionWorld
    )
}
let measuredRunSpeed = runner.speed
var sprinter = PlayerController.startState()
for _ in 0..<30 {
    sprinter = PlayerController.update(
        state: sprinter,
        input: PlayerInput(move: SIMD2<Float>(0.0, 1.0), run: false, sprint: true, jump: false),
        deltaTime: 0.05,
        cameraYaw: 0.0,
        world: collisionWorld
    )
}
check(measuredRunSpeed > 3.5, "RUN reaches run speed (\(measuredRunSpeed) m/s)")
check(sprinter.speed > measuredRunSpeed + 1.0, "SPRINT is faster than RUN")
check(sprinter.isSprinting && sprinter.stamina < PlayerPhysicsConstants.maxStamina, "sprinting drains stamina")
let sprintDrainPerSec = (PlayerPhysicsConstants.maxStamina - sprinter.stamina) / 1.5
checkNear(sprintDrainPerSec, PlayerPhysicsConstants.sprintDrainPerSecond, tolerance: 1.5, "sprint drains stamina at the configured rate")

var drained = PlayerController.startState()
drained.stamina = 1.0
for _ in 0..<40 {
    drained = PlayerController.update(
        state: drained,
        input: PlayerInput(move: SIMD2<Float>(0.0, 1.0), run: false, sprint: true, jump: false),
        deltaTime: 0.05,
        cameraYaw: 0.0,
        world: collisionWorld
    )
}
checkNear(drained.stamina, 0.0, tolerance: 0.001, "sprint drains stamina to zero")
check(!drained.isSprinting, "sprint stops at zero stamina")
var recovered = drained
for _ in 0..<20 {
    recovered = PlayerController.update(
        state: recovered,
        input: PlayerInput(),
        deltaTime: 0.05,
        cameraYaw: 0.0,
        world: collisionWorld
    )
}
check(recovered.stamina > 1.0, "stamina regenerates when not sprinting")

var jumper = PlayerController.startState()
let jumpStart = PlayerController.update(
    state: jumper,
    input: PlayerInput(move: SIMD2<Float>(0, 0), run: false, sprint: false, jump: true),
    deltaTime: 0.1,
    cameraYaw: 0.0,
    world: collisionWorld
)
check(!jumpStart.grounded && jumpStart.verticalVelocity > 0.0 && jumpStart.position.y > jumper.position.y, "jump leaves the ground")
var landed = jumpStart
var jumpPeak = jumpStart.position.y
for _ in 0..<200 {
    landed = PlayerController.update(
        state: landed,
        input: PlayerInput(),
        deltaTime: 0.05,
        cameraYaw: 0.0,
        world: collisionWorld
    )
    jumpPeak = max(jumpPeak, landed.position.y)
}
check(jumpPeak > 0.9 && jumpPeak < 2.6, "jump peak height is reasonable (\(jumpPeak) m)")
check(landed.grounded && abs(landed.position.y - 0.16) < 0.001, "gravity returns the player to the promenade")

var stepper = PlayerController.startState()
stepper.position = SIMD3<Float>(-30.0, 0.16, -458.0)
for _ in 0..<20 {
    stepper = PlayerController.update(
        state: stepper,
        input: PlayerInput(move: SIMD2<Float>(0.0, 1.0), run: false, sprint: false, jump: false),
        deltaTime: 0.05,
        cameraYaw: 0.0,
        world: collisionWorld
    )
}
checkNear(stepper.position.y, 0.0, tolerance: 0.001, "walking north steps down from promenade to the coastal road")
for _ in 0..<140 {
    stepper = PlayerController.update(
        state: stepper,
        input: PlayerInput(move: SIMD2<Float>(0.0, 1.0), run: false, sprint: false, jump: false),
        deltaTime: 0.05,
        cameraYaw: 0.0,
        world: collisionWorld
    )
}
checkNear(stepper.position.y, 0.16, tolerance: 0.001, "walking north steps up the kerb onto the sidewalk slab")
check(stepper.grounded, "player stays grounded across kerbs")

var southWalker = PlayerController.startState()
for _ in 0..<240 {
    southWalker = PlayerController.update(
        state: southWalker,
        input: PlayerInput(move: SIMD2<Float>(0.0, -1.0), run: true, sprint: false, jump: false),
        deltaTime: 0.05,
        cameraYaw: 0.0,
        world: collisionWorld
    )
}
check(southWalker.position.z >= CityPlan.shoreMinZ - 0.001, "shoreline keeps the player out of the ocean")
check(southWalker.position.y.isFinite && southWalker.grounded, "beach walk stays grounded and finite")

let badState = PlayerController.update(
    state: PlayerController.startState(),
    input: PlayerInput(move: SIMD2<Float>(.nan, .infinity), run: true, sprint: true, jump: false),
    deltaTime: .nan,
    cameraYaw: .nan,
    world: collisionWorld
)
check(badState.position.x.isFinite && badState.position.y.isFinite && badState.position.z.isFinite && badState.stamina.isFinite, "non-finite player input stays finite")

// Circle vs building box collision guarantees.
let testBox = CityCollisionBox(centerX: 10.0, centerZ: 0.0, halfX: 2.0, halfZ: 2.0, minY: 0.16, maxY: 20.0)
let pushedOut = PlayerController.resolveHorizontal(
    origin: SIMD2<Float>(5.0, 0.0),
    target: SIMD2<Float>(9.5, 0.0),
    feetY: 0.16,
    radius: PlayerPhysicsConstants.radius,
    height: PlayerPhysicsConstants.height,
    boxes: [testBox]
)
check(pushedOut.x <= 8.0 - PlayerPhysicsConstants.radius + 0.001, "circle push-out stops at the building face")
let fromInside = PlayerController.resolveHorizontal(
    origin: SIMD2<Float>(5.0, 0.0),
    target: SIMD2<Float>(10.0, 0.0),
    feetY: 0.16,
    radius: PlayerPhysicsConstants.radius,
    height: PlayerPhysicsConstants.height,
    boxes: [testBox]
)
let closestX = min(max(fromInside.x, testBox.minX), testBox.maxX)
let closestZ = min(max(fromInside.y, testBox.minZ), testBox.maxZ)
let penX = fromInside.x - closestX
let penZ = fromInside.y - closestZ
check(penX * penX + penZ * penZ >= PlayerPhysicsConstants.radius * PlayerPhysicsConstants.radius - 0.001, "box centre overlap is pushed out to a face")
let freeMove = PlayerController.resolveHorizontal(
    origin: SIMD2<Float>(0, 0), target: SIMD2<Float>(1, 2),
    feetY: 0.0, radius: PlayerPhysicsConstants.radius, height: PlayerPhysicsConstants.height,
    boxes: []
)
checkNear(freeMove.x, 1.0, tolerance: 0.0001, "empty collider list allows movement")
checkNear(freeMove.y, 2.0, tolerance: 0.0001, "empty collider list keeps target z")

var stress = PlayerController.startState()
let stressDirs: [SIMD2<Float>] = [
    SIMD2<Float>(0.0, 1.0), SIMD2<Float>(1.0, 0.0), SIMD2<Float>(0.0, -1.0),
    SIMD2<Float>(-1.0, 0.0), SIMD2<Float>(0.7, 0.7), SIMD2<Float>(-0.8, 0.6)
]
var stressOK = true
var stressTouchedBuilding = false
let radiusLimit = PlayerPhysicsConstants.radius - 0.001
for step in 0..<2400 {
    let dir = stressDirs[(step / 60) % stressDirs.count]
    let sprinting = (step / 120) % 2 == 0
    let jumpNow = (step % 137) == 0
    stress = PlayerController.update(
        state: stress,
        input: PlayerInput(move: dir, run: true, sprint: sprinting, jump: jumpNow),
        deltaTime: 0.05,
        cameraYaw: 0.0,
        world: collisionWorld
    )
    let ground = collisionWorld.groundHeight(x: stress.position.x, z: stress.position.z)
    if !stress.position.x.isFinite || !stress.position.y.isFinite || !stress.position.z.isFinite
        || stress.position.y < ground - 0.01 || stress.position.y > ground + 3.0 {
        stressOK = false
    }
    if stress.position.x < -CityPlan.worldLimit - 0.01 || stress.position.x > CityPlan.worldLimit + 0.01
        || stress.position.z < CityPlan.shoreMinZ - 0.01 || stress.position.z > CityPlan.worldLimit + 0.01 {
        stressOK = false
    }
    let boxes = collisionWorld.colliders(near: SIMD2<Float>(stress.position.x, stress.position.z))
    let topY = stress.position.y + PlayerPhysicsConstants.height
    for box in boxes where topY > box.minY && stress.position.y < box.maxY {
        let bx = min(max(stress.position.x, box.minX), box.maxX)
        let bz = min(max(stress.position.z, box.minZ), box.maxZ)
        let dx = stress.position.x - bx
        let dz = stress.position.z - bz
        if dx * dx + dz * dz < radiusLimit * radiusLimit {
            stressOK = false
            stressTouchedBuilding = true
        }
    }
}
check(stressOK, "2400-step stress walk never falls through the ground or enters a building")
check(stressTouchedBuilding == false, "stress walk has no building penetration flags")

// Third-person camera orbit, zoom, collision-safe pose.
let cameraTarget = SIMD3<Float>(-30.0, 0.16 + ThirdPersonCamera.targetHeight, -472.0)
let camPose = ThirdPersonCamera.pose(
    playerPosition: SIMD3<Float>(-30.0, 0.16, -472.0),
    yaw: 0.0,
    pitch: ThirdPersonCamera.defaultPitch,
    distance: ThirdPersonCamera.defaultDistance,
    world: collisionWorld
)
check(camPose.eye.x.isFinite && camPose.eye.y.isFinite && camPose.eye.z.isFinite && camPose.fovY.isFinite, "third-person camera pose is finite")
check(simd_distance(camPose.forward, simd_normalize(camPose.target - camPose.eye)) < 0.001, "camera forward points at its look target")
check(abs(simd_length(camPose.forward) - 1.0) < 0.001 && abs(simd_length(camPose.right) - 1.0) < 0.001 && abs(simd_length(camPose.up) - 1.0) < 0.001, "camera basis vectors are unit length")
check(camPose.eye.z < -472.0, "camera sits behind the player")
check(camPose.eye.y > collisionWorld.groundHeight(x: camPose.eye.x, z: camPose.eye.z) + 0.2, "camera stays above the ground")
let shoulderOffset = simd_dot(camPose.eye - cameraTarget + camPose.forward * ThirdPersonCamera.defaultDistance, camPose.right)
checkNear(shoulderOffset, ThirdPersonCamera.shoulderOffset, tolerance: 0.4, "camera offset sits behind the shoulder")
let orbited = ThirdPersonCamera.pose(
    playerPosition: SIMD3<Float>(-30.0, 0.16, -472.0),
    yaw: 0.6,
    pitch: ThirdPersonCamera.defaultPitch,
    distance: ThirdPersonCamera.defaultDistance,
    world: collisionWorld
)
check(simd_distance(orbited.eye, camPose.eye) > 1.0, "orbit yaw moves the camera around the player")
let zoomed = ThirdPersonCamera.pose(
    playerPosition: SIMD3<Float>(-30.0, 0.16, -472.0),
    yaw: 0.0,
    pitch: ThirdPersonCamera.defaultPitch,
    distance: ThirdPersonCamera.minDistance,
    world: collisionWorld
)
let fullHorizontal = simd_length(SIMD2<Float>(camPose.eye.x - cameraTarget.x, camPose.eye.z - cameraTarget.z))
let zoomHorizontal = simd_length(SIMD2<Float>(zoomed.eye.x - cameraTarget.x, zoomed.eye.z - cameraTarget.z))
check(zoomHorizontal < fullHorizontal, "pinch distance shortens the camera boom")
checkNear(ThirdPersonCamera.clampedDistance(0.1), ThirdPersonCamera.minDistance, tolerance: 0.0001, "zoom clamps to minimum")
checkNear(ThirdPersonCamera.clampedDistance(100.0), ThirdPersonCamera.maxDistance, tolerance: 0.0001, "zoom clamps to maximum")
checkNear(ThirdPersonCamera.clampedDistance(.nan), ThirdPersonCamera.defaultDistance, tolerance: 0.0001, "NaN zoom falls back to default")
let nanCam = ThirdPersonCamera.pose(
    playerPosition: SIMD3<Float>(.nan, .nan, .nan),
    yaw: .nan, pitch: .nan, distance: .nan,
    world: collisionWorld
)
check(nanCam.eye.x.isFinite && nanCam.eye.y.isFinite && nanCam.eye.z.isFinite, "camera handles NaN inputs")
// Camera pulled in by a building box directly behind the player.
let wallWorld = CityCollisionWorld()
let wallPos = SIMD3<Float>(-75.0, 0.16, -375.0)
let wallCam = ThirdPersonCamera.pose(
    playerPosition: wallPos,
    yaw: 0.0,
    pitch: ThirdPersonCamera.defaultPitch,
    distance: ThirdPersonCamera.maxDistance,
    world: wallWorld
)
check(wallCam.eye.x.isFinite && wallCam.eye.y.isFinite && wallCam.eye.z.isFinite, "camera near buildings stays finite")

// Minimap projection and arrow.
let northWest = MinimapMath.normalized(x: -600.0, z: 600.0)
checkNear(northWest.x, 0.0, tolerance: 0.0001, "north-west maps to minimap left")
checkNear(northWest.y, 0.0, tolerance: 0.0001, "north maps to minimap top")
let southEast = MinimapMath.normalized(x: 600.0, z: -600.0)
checkNear(southEast.x, 1.0, tolerance: 0.0001, "east maps to minimap right")
checkNear(southEast.y, 1.0, tolerance: 0.0001, "south maps to minimap bottom")
let centreMap = MinimapMath.normalized(x: 0.0, z: 0.0)
checkNear(centreMap.x, 0.5, tolerance: 0.0001, "city centre maps to minimap centre x")
checkNear(centreMap.y, 0.5, tolerance: 0.0001, "city centre maps to minimap centre y")
let clampedMap = MinimapMath.normalized(x: 99999.0, z: -99999.0)
check(clampedMap.x == 1.0 && clampedMap.y == 1.0, "minimap clamps far positions")
let nanMap = MinimapMath.normalized(x: .nan, z: .infinity)
check(nanMap.x.isFinite && nanMap.y.isFinite, "minimap handles non-finite positions")
let arrowNorth = MinimapMath.arrowDirection(yaw: 0.0)
checkNear(arrowNorth.x, 0.0, tolerance: 0.0001, "north arrow points straight up on x")
checkNear(arrowNorth.y, -1.0, tolerance: 0.0001, "north arrow points straight up on y")
let arrowEast = MinimapMath.arrowDirection(yaw: Float.pi * 0.5)
checkNear(arrowEast.x, 1.0, tolerance: 0.0001, "east-facing arrow points right")
checkNear(arrowEast.y, 0.0, tolerance: 0.0001, "east-facing arrow has zero vertical")
let mapPoint = MinimapMath.point(x: -600.0, z: 600.0, mapMinX: 10.0, mapMinY: 20.0, mapWidth: 100.0, mapHeight: 80.0)
checkNear(mapPoint.x, 10.0, tolerance: 0.0001, "minimap point maps origin x")
checkNear(mapPoint.y, 20.0, tolerance: 0.0001, "minimap point maps origin y")
let startOnMap = MinimapMath.normalized(x: CityPlan.playerStart.x, z: CityPlan.playerStart.y)
check(startOnMap.x > 0.4 && startOnMap.x < 0.55, "player start is near minimap centre x")
check(startOnMap.y > 0.85 && startOnMap.y < 0.95, "player start sits on the beach strip near the bottom")

// City prototypes and reflection proxy.
let prototypes = ProceduralMesh.cityPrototypes()
checkEqual(prototypes.count, CityProto.prototypeCount, "prototype library count matches catalog")
var prototypesNonEmpty = true
var prototypeIndicesOK = true
var prototypeVerticesFinite = true
var prototypeNormalsUnit = true
var prototypeVertexTotal = 0
var firstBadNormal = -1
for (index, mesh) in prototypes.enumerated() {
    if mesh.vertices.isEmpty || mesh.indices.isEmpty || mesh.indices.count % 3 != 0 {
        prototypesNonEmpty = false
    }
    prototypeVertexTotal += mesh.vertices.count
    for vertex in mesh.vertices {
        if !vertex.position.x.isFinite || !vertex.position.y.isFinite || !vertex.position.z.isFinite
            || !vertex.color.x.isFinite || !vertex.params.x.isFinite || !vertex.params.y.isFinite {
            prototypeVerticesFinite = false
        }
        let length = simd_length(vertex.normal)
        if !length.isFinite || abs(length - 1.0) > 0.05 {
            prototypeNormalsUnit = false
            if firstBadNormal < 0 { firstBadNormal = index }
        }
    }
    for i in mesh.indices where Int(i) >= mesh.vertices.count {
        prototypeIndicesOK = false
    }
}
check(prototypesNonEmpty, "every city prototype has non-empty triangle geometry")
check(prototypeIndicesOK, "every prototype index is inside its vertex buffer")
check(prototypeVerticesFinite, "every prototype vertex is finite")
check(prototypeNormalsUnit, "every prototype normal is unit length (bad mesh \(firstBadNormal))")
check(prototypeVertexTotal > 5000, "prototype library has detailed geometry (\(prototypeVertexTotal) vertices)")

let art3 = prototypes[CityProto.building(style: .artDeco, floors: 3)]
let modern14 = prototypes[CityProto.building(style: .modern, floors: 14)]
let art3Top = art3.vertices.map { $0.position.y }.max() ?? 0.0
let modern14Top = modern14.vertices.map { $0.position.y }.max() ?? 0.0
check(art3Top > 10.0 && modern14Top > 46.0 && modern14Top > art3Top * 2.5, "building prototypes grow from 3 to 14 floors")
let playerMesh = prototypes[CityProto.player]
let playerMinY = playerMesh.vertices.map { $0.position.y }.min() ?? 0.0
let playerMaxY = playerMesh.vertices.map { $0.position.y }.max() ?? 0.0
let playerMaxWidth = playerMesh.vertices.map { abs($0.position.x) }.max() ?? 0.0
check(playerMinY >= -0.01 && playerMaxY > 1.6 && playerMaxY < 2.0, "player humanoid is human height (\(playerMaxY) m)")
check(playerMaxWidth > 0.3 && playerMaxWidth < 0.7, "player humanoid has a human width")
let palmMesh = prototypes[CityProto.palm]
let palmTop = palmMesh.vertices.map { $0.position.y }.max() ?? 0.0
check(palmTop > 6.0, "palm prototype is taller than 6 m")
let lampMesh = prototypes[CityProto.lamp]
let lampTop = lampMesh.vertices.map { $0.position.y }.max() ?? 0.0
check(lampTop > 4.0, "lamp prototype is taller than 4 m")
var signPrototypesOK = true
for index in 0..<CityProto.signCount {
    let mesh = prototypes[CityProto.sign(wordIndex: index)]
    if mesh.vertices.isEmpty || mesh.indices.isEmpty { signPrototypesOK = false }
}
check(signPrototypesOK, "all neon sign prototypes have geometry")

let proxy = ProceduralMesh.cityReflectionProxy()
check(proxy.vertices.count > 500 && proxy.indices.count % 3 == 0 && proxy.indices.count > 1500, "reflection proxy covers the whole city")
var proxyValid = true
var proxyNeonVertices = 0
for vertex in proxy.vertices {
    if !vertex.position.x.isFinite || !vertex.position.y.isFinite || !vertex.position.z.isFinite {
        proxyValid = false
    }
    if vertex.params.z > 4.0 { proxyNeonVertices += 1 }
}
for index in proxy.indices where Int(index) >= proxy.vertices.count {
    proxyValid = false
}
check(proxyValid, "reflection proxy geometry is finite with valid indices")
check(proxyNeonVertices > 0, "reflection proxy includes neon sign surfaces")
