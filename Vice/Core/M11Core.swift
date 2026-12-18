import Foundation
import simd

// M11 vehicle depth: version constants, damage state and effects, per-car
// gear logic, motorcycle lean, tire effect pools, traffic AI rules, theft
// rules, damage draw budgets and a heavy-frame simulation.
// Pure Swift so the macOS self-test can exercise every rule.

enum M11Version {
    static let marketing = "1.1.0"
    static let build = "12"
    static let buildNumber = 12
    static let label = "VICE 1.1.0 · M11"
    static let settingsLabel = "VICE 1.1.0 · BUILD 12"
    static let releaseTag = "v1.1.0"
    static let ipaName = "Vice_v1.1.0.ipa"
}

// MARK: - Vehicle damage

enum VehicleImpactZone: Int, CaseIterable, Equatable {
    case front
    case rear
    case side
    case engine
    case glass
    // M29 five-zone HUD additions.
    case left
    case right
    case roof
}

enum VehicleDamageStage: Int, CaseIterable, Equatable {
    case fresh = 0
    case dented
    case damaged
    case critical
    case wrecked

    var title: String {
        switch self {
        case .fresh: return "FRESH"
        case .dented: return "DENTED"
        case .damaged: return "DAMAGED"
        case .critical: return "CRITICAL"
        case .wrecked: return "WRECKED"
        }
    }
}

/// Per-car body, glass and mechanical wear. `damage` is the over-all damage
/// from 0 to 1; the zone values drive visible panels, glass, bumpers and
/// engine effects. A wrecked car cannot drive until it is repaired.
struct VehicleDamageState: Equatable {
    static let dentsThreshold: Float = 0.08
    static let damagedThreshold: Float = 0.28
    static let criticalThreshold: Float = 0.55
    static let wreckThreshold: Float = 0.95
    static let glassCrackThreshold: Float = 0.16
    static let glassShatterThreshold: Float = 0.55
    static let frontCrushThreshold: Float = 0.45
    static let bumperHangThreshold: Float = 0.34
    static let controlsBreakThreshold: Float = 0.55
    static let engineSmokeThreshold: Float = 0.50
    static let engineFireThreshold: Float = 0.72

    var damage: Float = 0.0
    var front: Float = 0.0
    var rear: Float = 0.0
    var side: Float = 0.0
    var glass: Float = 0.0
    var engine: Float = 0.0
    // M29: left, right and roof zones for the five-zone HUD diagram.
    var left: Float = 0.0
    var right: Float = 0.0
    var roof: Float = 0.0

    init(
        damage: Float = 0.0,
        front: Float = 0.0,
        rear: Float = 0.0,
        side: Float = 0.0,
        glass: Float = 0.0,
        engine: Float = 0.0,
        left: Float = 0.0,
        right: Float = 0.0,
        roof: Float = 0.0
    ) {
        self.damage = VehicleDamageState.clamp01(damage)
        self.front = VehicleDamageState.clamp01(front)
        self.rear = VehicleDamageState.clamp01(rear)
        self.side = VehicleDamageState.clamp01(side)
        self.glass = VehicleDamageState.clamp01(glass)
        self.engine = VehicleDamageState.clamp01(engine)
        self.left = VehicleDamageState.clamp01(left)
        self.right = VehicleDamageState.clamp01(right)
        self.roof = VehicleDamageState.clamp01(roof)
    }

    static func clamp01(_ value: Float) -> Float {
        guard value.isFinite else { return 0.0 }
        return min(max(value, 0.0), 1.0)
    }

    var stage: VehicleDamageStage {
        if damage >= VehicleDamageState.wreckThreshold { return .wrecked }
        if damage >= VehicleDamageState.criticalThreshold { return .critical }
        if damage >= VehicleDamageState.damagedThreshold { return .damaged }
        if damage >= VehicleDamageState.dentsThreshold { return .dented }
        return .fresh
    }

    var hasDents: Bool {
        damage >= VehicleDamageState.dentsThreshold
            || front >= VehicleDamageState.dentsThreshold
            || rear >= VehicleDamageState.dentsThreshold
            || side >= VehicleDamageState.dentsThreshold
            || left >= VehicleDamageState.dentsThreshold
            || right >= VehicleDamageState.dentsThreshold
            || roof >= VehicleDamageState.dentsThreshold
    }

    /// Number of visible dent clusters, 0...6.
    var dentCount: Int {
        guard hasDents else { return 0 }
        let value = min(max(damage, max(front, max(rear, max(side, max(left, max(right, roof)))))), 1.0)
        return min(6, max(1, Int((value * 7.0).rounded(.up))))
    }

    var glassCracked: Bool {
        glass >= VehicleDamageState.glassCrackThreshold || damage >= 0.40
    }

    var glassShattered: Bool {
        glass >= VehicleDamageState.glassShatterThreshold || damage >= 0.78
    }

    var headlightsBroken: Bool {
        front >= VehicleDamageState.frontCrushThreshold || damage >= 0.72
    }

    var bumperHanging: Bool {
        front >= VehicleDamageState.bumperHangThreshold || rear >= 0.50
    }

    var wipersBroken: Bool {
        front >= VehicleDamageState.controlsBreakThreshold || damage >= 0.82
    }

    var hornBroken: Bool {
        front >= VehicleDamageState.controlsBreakThreshold || damage >= 0.82
    }

    var engineSmoke: Bool {
        engine >= VehicleDamageState.engineSmokeThreshold || damage >= 0.62
    }

    var engineFire: Bool {
        engine >= VehicleDamageState.engineFireThreshold || damage >= 0.86
    }

    var wrecked: Bool {
        damage >= VehicleDamageState.wreckThreshold
    }

    var isFresh: Bool {
        damage <= 0.0001 && front <= 0.0001 && rear <= 0.0001
            && side <= 0.0001 && glass <= 0.0001 && engine <= 0.0001
            && left <= 0.0001 && right <= 0.0001 && roof <= 0.0001
    }

    @discardableResult
    mutating func applyImpact(_ amount: Float, zone: VehicleImpactZone = .front) -> VehicleDamageStage {
        guard amount.isFinite, amount > 0.0 else { return stage }
        let applied = min(amount, 1.0)
        damage = VehicleDamageState.clamp01(damage + applied)
        switch zone {
        case .front:
            front = VehicleDamageState.clamp01(front + applied * 1.25)
        case .rear:
            rear = VehicleDamageState.clamp01(rear + applied)
        case .side:
            side = VehicleDamageState.clamp01(side + applied * 0.90)
            left = VehicleDamageState.clamp01(left + applied * 0.45)
            right = VehicleDamageState.clamp01(right + applied * 0.45)
        case .left:
            left = VehicleDamageState.clamp01(left + applied * 0.95)
            side = VehicleDamageState.clamp01(side + applied * 0.45)
        case .right:
            right = VehicleDamageState.clamp01(right + applied * 0.95)
            side = VehicleDamageState.clamp01(side + applied * 0.45)
        case .roof:
            roof = VehicleDamageState.clamp01(roof + applied * 0.90)
        case .engine:
            engine = VehicleDamageState.clamp01(engine + applied * 0.95)
        case .glass:
            glass = VehicleDamageState.clamp01(glass + applied * 1.10)
        }
        return stage
    }

    mutating func repair() {
        self = VehicleDamageState()
    }
}

/// Driving consequences of damage. Values are finite and bounded.
struct VehicleDamageEffects: Equatable {
    let topSpeedScale: Float
    let accelScale: Float
    let brakeScale: Float
    let steeringScale: Float
    let alignmentDrift: Float
    let wheelWobble: Float
    let misfireLevel: Float
    let engineDead: Bool
    let lightsBroken: Bool
    let rearLightsBroken: Bool
    let wipersBroken: Bool
    let hornBroken: Bool
    let smoke: Bool
    let fire: Bool
    let wrecked: Bool
    let dents: Int
    let glassCracked: Bool
    let glassShattered: Bool
    let bumperHanging: Bool
}

enum VehicleDamageRules {
    static func effects(for state: VehicleDamageState) -> VehicleDamageEffects {
        let d = VehicleDamageState.clamp01(state.damage)
        let engine = VehicleDamageState.clamp01(state.engine)
        let front = VehicleDamageState.clamp01(state.front)
        let side = VehicleDamageState.clamp01(state.side)
        let wrecked = state.wrecked
        let fire = state.engineFire
        let engineDead = wrecked || fire
        let topSpeed: Float = wrecked ? 0.0 : max(0.32, 1.0 - 0.42 * d - 0.18 * engine)
        let accel: Float = engineDead ? 0.0 : max(0.18, 1.0 - 0.34 * d - 0.26 * engine)
        let steering: Float = wrecked ? 0.25 : max(0.48, 1.0 - 0.28 * d - 0.12 * front)
        let brake: Float = max(0.45, 1.0 - 0.25 * d)
        let drift = min(0.12, max(0.0, (front * 0.55 + side * 0.65 + d * 0.25) * 0.11))
        let wobble = min(0.16, max(0.0, d * 0.06 + side * 0.05 + front * 0.03))
        let misfire = min(1.0, max(0.0, (engine - 0.10) / 0.55 + max(0.0, d - 0.45) / 0.55))
        return VehicleDamageEffects(
            topSpeedScale: topSpeed,
            accelScale: accel,
            brakeScale: brake,
            steeringScale: steering,
            alignmentDrift: drift,
            wheelWobble: wobble,
            misfireLevel: misfire,
            engineDead: engineDead,
            lightsBroken: state.headlightsBroken,
            rearLightsBroken: state.rear >= 0.55 || d >= 0.88,
            wipersBroken: state.wipersBroken,
            hornBroken: state.hornBroken,
            smoke: state.engineSmoke,
            fire: fire,
            wrecked: wrecked,
            dents: state.dentCount,
            glassCracked: state.glassCracked,
            glassShattered: state.glassShattered,
            bumperHanging: state.bumperHanging
        )
    }

    /// Engine power multiplier from misfires. A healthy engine returns 1.0;
    /// damaged engines cut power briefly in a deterministic cycle.
    static func powerFactor(time: Float, effects: VehicleDamageEffects) -> Float {
        if effects.engineDead { return 0.0 }
        guard effects.misfireLevel > 0.05 else { return 1.0 }
        let t = time.isFinite ? max(time, 0.0) : 0.0
        let cycle = max(0.35, 1.30 - 0.80 * effects.misfireLevel)
        let phase = t.truncatingRemainder(dividingBy: cycle)
        let cutWindow = cycle * 0.24 * effects.misfireLevel
        if phase < cutWindow { return 0.16 }
        return 1.0
    }

    /// Yaw drift in radians per second. Positive drift pulls one way.
    static func alignmentYawDelta(speed: Float, deltaTime: Float, effects: VehicleDamageEffects) -> Float {
        guard speed.isFinite, deltaTime.isFinite, effects.alignmentDrift > 0.0 else { return 0.0 }
        let dt = min(max(deltaTime, 0.0), 0.1)
        let sign: Float = speed >= 0.0 ? 1.0 : -1.0
        return effects.alignmentDrift * sign * dt
    }
}

// MARK: - Gear logic

enum M11GearLogic {
    static let reverseGear = -1

    static func gearCount(_ definition: CarDefinition) -> Int {
        max(definition.gears, 1)
    }

    static func gear(speedMps: Float, definition: CarDefinition) -> Int {
        let s = speedMps.isFinite ? speedMps : 0.0
        if s < -0.25 { return reverseGear }
        guard s > 0.05 else { return 1 }
        let count = gearCount(definition)
        let ratio = min(max(s / max(definition.maxSpeed, 1.0), 0.0), 1.0)
        let raw = Int(ceilf(ratio * Float(count) - 0.0001))
        return min(count, max(1, raw))
    }

    static func rpm(speedMps: Float, definition: CarDefinition, gear: Int) -> Float {
        let idle = definition.engineClass.idleRPM
        let redline = definition.engineClass.redlineRPM
        let s = speedMps.isFinite ? speedMps : 0.0
        if gear < 0 {
            let ratio = min(max(abs(s) / max(definition.reverseSpeed, 0.1), 0.0), 1.0)
            return idle + ratio * (redline * 0.55 - idle)
        }
        let count = gearCount(definition)
        let clampedGear = min(max(gear, 1), count)
        let ratio = min(max(s / max(definition.maxSpeed, 1.0), 0.0), 1.0)
        let band = 1.0 / Float(count)
        let low = Float(clampedGear - 1) * band
        let within = min(max((ratio - low) / max(band, 0.05), 0.0), 1.0)
        return idle + within * (redline - idle)
    }

    static func shiftRPM(definition: CarDefinition) -> Float {
        definition.engineClass.redlineRPM * 0.86
    }
}

// MARK: - Motorcycle handling

enum MotorcycleRules {
    static let maxLean: Float = 0.52
    static let footDownSpeed: Float = 2.2

    static func leanAngle(speedMps: Float, steering: Float, definition: CarDefinition) -> Float {
        guard definition.isMotorcycle else { return 0.0 }
        let s = speedMps.isFinite ? speedMps : 0.0
        guard abs(s) > footDownSpeed else { return 0.0 }
        let speedFactor = min(max(abs(s) / max(definition.maxSpeed, 1.0), 0.0), 1.0)
        let steer = steering.isFinite ? min(max(steering, -1.0), 1.0) : 0.0
        return -steer * (0.12 + 0.40 * speedFactor) * min(1.0, maxLean / 0.52)
    }

    static func turnRateMultiplier(speedMps: Float) -> Float {
        let s = speedMps.isFinite ? abs(speedMps) : 0.0
        return s < footDownSpeed ? 1.35 : 1.12
    }
}

// MARK: - Tire effects and pools

enum M11TireEffectRules {
    static func smokeIntensity(
        speedMps: Float,
        slipAngle: Float,
        handbrake: Bool,
        hardBraking: Bool,
        throttle: Float
    ) -> Float {
        let s = speedMps.isFinite ? abs(speedMps) : 0.0
        guard s > 3.5 else { return 0.0 }
        let slip = slipAngle.isFinite ? abs(slipAngle) : 0.0
        var value = min(max((slip - 0.08) / 0.34, 0.0), 1.0)
        if handbrake && s > 4.0 { value = max(value, 0.72) }
        if hardBraking && s > 7.0 { value = max(value, min(0.85, s / 26.0)) }
        let load = 0.75 + 0.25 * min(max(throttle.isFinite ? throttle : 0.0, 0.0), 1.0)
        return min(max(value * load, 0.0), 1.0)
    }

    static func skidIntensity(
        speedMps: Float,
        slipAngle: Float,
        handbrake: Bool,
        hardBraking: Bool
    ) -> Float {
        let s = speedMps.isFinite ? abs(speedMps) : 0.0
        guard s > 2.5 else { return 0.0 }
        let slip = slipAngle.isFinite ? abs(slipAngle) : 0.0
        var value = min(max((slip - 0.06) / 0.30, 0.0), 1.0)
        if handbrake && s > 3.0 { value = max(value, 0.65) }
        if hardBraking && s > 6.0 { value = max(value, min(0.80, (s - 6.0) / 22.0 + 0.35)) }
        return min(max(value, 0.0), 1.0)
    }

    static func splashIntensity(speedMps: Float, wetness: Float, inPuddle: Bool) -> Float {
        let s = speedMps.isFinite ? abs(speedMps) : 0.0
        let wet = wetness.isFinite ? min(max(wetness, 0.0), 1.0) : 0.0
        guard s > 6.0, wet > 0.15 else { return 0.0 }
        let base = min(max((s - 6.0) / 20.0, 0.0), 1.0)
        let wetFactor = 0.35 + 0.65 * wet
        return min(max(base * wetFactor * (inPuddle ? 1.0 : 0.62), 0.0), 1.0)
    }
}

struct SkidMark: Equatable {
    var position = SIMD2<Float>(0.0, 0.0)
    var yaw: Float = 0.0
    var age: Float = 0.0
    var life: Float = 16.0
    var width: Float = 0.24
    var length: Float = 0.65
    var active: Bool = false
}

struct SkidMarkPool {
    static let capacity = 96
    private(set) var marks: [SkidMark]
    private(set) var activeCount: Int = 0
    private(set) var totalAdded: Int = 0
    private var cursor: Int = 0

    init() {
        marks = Array(repeating: SkidMark(), count: SkidMarkPool.capacity)
    }

    @discardableResult
    mutating func add(
        position: SIMD2<Float>,
        yaw: Float,
        width: Float = 0.24,
        length: Float = 0.65,
        life: Float = 16.0
    ) -> Bool {
        guard position.x.isFinite, position.y.isFinite, yaw.isFinite else { return false }
        let index = cursor
        marks[index] = SkidMark(
            position: position,
            yaw: yaw,
            age: 0.0,
            life: min(max(life.isFinite ? life : 16.0, 0.5), 60.0),
            width: min(max(width.isFinite ? width : 0.24, 0.08), 0.6),
            length: min(max(length.isFinite ? length : 0.65, 0.2), 2.0),
            active: true
        )
        cursor = (cursor + 1) % SkidMarkPool.capacity
        totalAdded += 1
        activeCount = min(activeCount + 1, SkidMarkPool.capacity)
        return true
    }

    mutating func update(deltaTime: Float) {
        let dt = deltaTime.isFinite ? min(max(deltaTime, 0.0), 0.25) : 0.0
        guard dt > 0.0 else { return }
        var alive = 0
        for index in marks.indices where marks[index].active {
            marks[index].age += dt
            if marks[index].age >= marks[index].life {
                marks[index].active = false
            } else {
                alive += 1
            }
        }
        activeCount = alive
    }

    mutating func clear() {
        for index in marks.indices { marks[index].active = false }
        activeCount = 0
        totalAdded = 0
        cursor = 0
    }
}

struct SmokePuff: Equatable {
    var position = SIMD3<Float>(0.0, 0.0, 0.0)
    var velocity = SIMD3<Float>(0.0, 0.0, 0.0)
    var age: Float = 0.0
    var life: Float = 1.5
    var size: Float = 0.35
    var active: Bool = false
}

struct SmokePuffPool {
    static let capacity = 48
    private(set) var puffs: [SmokePuff]
    private(set) var activeCount: Int = 0
    private(set) var totalEmitted: Int = 0
    private var cursor: Int = 0

    init() {
        puffs = Array(repeating: SmokePuff(), count: SmokePuffPool.capacity)
    }

    @discardableResult
    mutating func emit(
        position: SIMD3<Float>,
        velocity: SIMD3<Float> = SIMD3<Float>(0.0, 0.8, 0.0),
        size: Float = 0.35,
        life: Float = 1.5
    ) -> Bool {
        guard position.x.isFinite, position.y.isFinite, position.z.isFinite else { return false }
        let safeSize = size.isFinite ? min(max(size, 0.08), 2.0) : 0.35
        let safeLife = life.isFinite ? min(max(life, 0.1), 6.0) : 1.5
        let safeVelocity = SIMD3<Float>(
            velocity.x.isFinite ? velocity.x : 0.0,
            velocity.y.isFinite ? velocity.y : 0.8,
            velocity.z.isFinite ? velocity.z : 0.0
        )
        puffs[cursor] = SmokePuff(
            position: position, velocity: safeVelocity, age: 0.0,
            life: safeLife, size: safeSize, active: true
        )
        cursor = (cursor + 1) % SmokePuffPool.capacity
        totalEmitted += 1
        activeCount = min(activeCount + 1, SmokePuffPool.capacity)
        return true
    }

    mutating func update(deltaTime: Float) {
        let dt = deltaTime.isFinite ? min(max(deltaTime, 0.0), 0.25) : 0.0
        guard dt > 0.0 else { return }
        var alive = 0
        for index in puffs.indices where puffs[index].active {
            puffs[index].age += dt
            puffs[index].position += puffs[index].velocity * dt
            puffs[index].velocity.y = min(puffs[index].velocity.y + 0.35 * dt, 1.8)
            if puffs[index].age >= puffs[index].life {
                puffs[index].active = false
            } else {
                alive += 1
            }
        }
        activeCount = alive
    }

    mutating func clear() {
        for index in puffs.indices { puffs[index].active = false }
        activeCount = 0
        totalEmitted = 0
        cursor = 0
    }
}

struct SplashPuff: Equatable {
    var position = SIMD3<Float>(0.0, 0.0, 0.0)
    var velocity = SIMD3<Float>(0.0, 0.0, 0.0)
    var age: Float = 0.0
    var life: Float = 0.45
    var size: Float = 0.18
    var active: Bool = false
}

struct SplashPuffPool {
    static let capacity = 36
    private(set) var puffs: [SplashPuff]
    private(set) var activeCount: Int = 0
    private(set) var totalEmitted: Int = 0
    private var cursor: Int = 0

    init() {
        puffs = Array(repeating: SplashPuff(), count: SplashPuffPool.capacity)
    }

    @discardableResult
    mutating func emit(position: SIMD3<Float>, velocity: SIMD3<Float>, size: Float = 0.18, life: Float = 0.45) -> Bool {
        guard position.x.isFinite, position.y.isFinite, position.z.isFinite else { return false }
        puffs[cursor] = SplashPuff(
            position: position,
            velocity: SIMD3<Float>(
                velocity.x.isFinite ? velocity.x : 0.0,
                velocity.y.isFinite ? velocity.y : 1.6,
                velocity.z.isFinite ? velocity.z : 0.0
            ),
            age: 0.0,
            life: life.isFinite ? min(max(life, 0.08), 2.0) : 0.45,
            size: size.isFinite ? min(max(size, 0.05), 1.0) : 0.18,
            active: true
        )
        cursor = (cursor + 1) % SplashPuffPool.capacity
        totalEmitted += 1
        activeCount = min(activeCount + 1, SplashPuffPool.capacity)
        return true
    }

    mutating func update(deltaTime: Float) {
        let dt = deltaTime.isFinite ? min(max(deltaTime, 0.0), 0.25) : 0.0
        guard dt > 0.0 else { return }
        var alive = 0
        for index in puffs.indices where puffs[index].active {
            puffs[index].age += dt
            puffs[index].position += puffs[index].velocity * dt
            puffs[index].velocity.y -= 5.5 * dt
            if puffs[index].age >= puffs[index].life || puffs[index].position.y < -0.2 {
                puffs[index].active = false
            } else {
                alive += 1
            }
        }
        activeCount = alive
    }

    mutating func clear() {
        for index in puffs.indices { puffs[index].active = false }
        activeCount = 0
        totalEmitted = 0
        cursor = 0
    }
}

/// Per-frame tire effect emitter. Pools are fixed-size ring buffers; no new
/// arrays are allocated while driving.
struct TireEffectSystem {
    var skids = SkidMarkPool()
    var smoke = SmokePuffPool()
    var splashes = SplashPuffPool()
    private var skidTimer: Float = 0.0
    private var smokeTimer: Float = 0.0
    private var splashTimer: Float = 0.0

    struct FrameOutput: Equatable {
        var smokeIntensity: Float = 0.0
        var skidIntensity: Float = 0.0
        var splashIntensity: Float = 0.0
        var spawnedSkid: Bool = false
        var spawnedSmoke: Bool = false
        var spawnedSplash: Bool = false
    }

    mutating func update(
        deltaTime: Float,
        state: VehicleState,
        definition: CarDefinition,
        wetness: Float,
        inPuddle: Bool,
        handbrake: Bool,
        emitting: Bool = true
    ) -> FrameOutput {
        let dt = deltaTime.isFinite ? min(max(deltaTime, 0.0), 0.25) : 0.0
        skids.update(deltaTime: dt)
        smoke.update(deltaTime: dt)
        splashes.update(deltaTime: dt)
        var out = FrameOutput()
        guard emitting, dt > 0.0 else { return out }
        let speed = state.speed.isFinite ? abs(state.speed) : 0.0
        let hardBraking = state.braking && speed > 4.0
        let slip = abs(state.slipAngle.isFinite ? state.slipAngle : 0.0)
        let smokeValue = M11TireEffectRules.smokeIntensity(
            speedMps: speed, slipAngle: slip, handbrake: handbrake,
            hardBraking: hardBraking, throttle: state.throttle
        )
        let skidValue = M11TireEffectRules.skidIntensity(
            speedMps: speed, slipAngle: slip, handbrake: handbrake, hardBraking: hardBraking
        )
        let splashValue = M11TireEffectRules.splashIntensity(
            speedMps: speed, wetness: wetness, inPuddle: inPuddle
        )
        out.smokeIntensity = smokeValue
        out.skidIntensity = skidValue
        out.splashIntensity = splashValue

        let forward = VehiclePhysics.forward(yaw: state.yaw)
        let right = VehiclePhysics.right(yaw: state.yaw)
        let rear = SIMD2<Float>(state.position.x, state.position.z) - forward * (definition.wheelbase * 0.5)
        let wheelOffset = right * (definition.halfWidth * 0.72)
        let groundY = state.position.y

        if skidValue > 0.35 {
            skidTimer += dt * (0.45 + skidValue * 1.2)
            if skidTimer >= 0.09 {
                skidTimer = 0.0
                let yaw = state.yaw
                let leftPos = rear + wheelOffset
                let rightPos = rear - wheelOffset
                let a = skids.add(position: leftPos, yaw: yaw, width: 0.24 * definition.halfWidth + 0.10, length: 0.62)
                let b = skids.add(position: rightPos, yaw: yaw, width: 0.24 * definition.halfWidth + 0.10, length: 0.62)
                out.spawnedSkid = a || b
            }
        } else {
            skidTimer = 0.0
        }

        if smokeValue > 0.20 {
            smokeTimer += dt * (2.2 + smokeValue * 2.0)
            if smokeTimer >= 0.12 {
                smokeTimer = 0.0
                let wheelPos = rear + wheelOffset * (smoke.totalEmitted % 2 == 0 ? 1.0 : -1.0)
                let pos = SIMD3<Float>(wheelPos.x, groundY + 0.14, wheelPos.y)
                out.spawnedSmoke = smoke.emit(
                    position: pos,
                    velocity: SIMD3<Float>(-forward.x * 0.4, 0.9 + smokeValue * 0.8, -forward.y * 0.4),
                    size: M33SmokeRules.tire.baseSize + smokeValue * 0.20,
                    life: M33SmokeRules.tire.life + smokeValue * 0.35
                )
            }
        } else {
            smokeTimer = 0.0
        }

        if splashValue > 0.12 {
            splashTimer += dt * (3.0 + splashValue * 3.0)
            if splashTimer >= 0.07 {
                splashTimer = 0.0
                let wheelPos = rear + wheelOffset * (splashes.totalEmitted % 2 == 0 ? 1.0 : -1.0)
                let pos = SIMD3<Float>(wheelPos.x, groundY + 0.06, wheelPos.y)
                let sideKick = right * (splashes.totalEmitted % 2 == 0 ? 1.0 : -1.0) * (0.6 + splashValue)
                out.spawnedSplash = splashes.emit(
                    position: pos,
                    velocity: SIMD3<Float>(sideKick.x - forward.x * 0.8, 1.2 + splashValue * 1.4, sideKick.y - forward.y * 0.8),
                    size: 0.10 + splashValue * 0.14,
                    life: 0.34 + splashValue * 0.25
                )
            }
        } else {
            splashTimer = 0.0
        }
        return out
    }

    mutating func clear() {
        skids.clear()
        smoke.clear()
        splashes.clear()
        skidTimer = 0.0
        smokeTimer = 0.0
        splashTimer = 0.0
    }
}

// MARK: - Traffic AI rules

enum TrafficReaction: Int, Equatable {
    case none = 0
    case brake
    case honk
    case swerve
    case report
}

enum TrafficManeuver: Equatable {
    case cruise
    case wait
    case overtakeSlow
}

struct TrafficDecision: Equatable {
    let maneuver: TrafficManeuver
    let desiredSpeed: Float
    let lateralOffset: Float
}

enum M11TrafficAI {
    static let minCenterGap: Float = 2.1
    static let blockedWaitTime: Float = 2.2
    static let overtakeSpeed: Float = 2.8
    static let overtakeLateral: Float = 2.35
    static let reactionRange: Float = 16.0
    static let maxReportRange: Float = 24.0
    static let reportMinWanted: Int = 3

    static func decision(blockedTime: Float, gap: Float, speed: Float, laneClear: Bool) -> TrafficDecision {
        let g = gap.isFinite ? gap : 0.0
        let t = blockedTime.isFinite ? max(blockedTime, 0.0) : 0.0
        let v = speed.isFinite ? max(speed, 0.0) : 0.0
        if g <= minCenterGap {
            if t >= blockedWaitTime && laneClear {
                return TrafficDecision(maneuver: .overtakeSlow, desiredSpeed: overtakeSpeed, lateralOffset: overtakeLateral)
            }
            return TrafficDecision(maneuver: .wait, desiredSpeed: 0.0, lateralOffset: 0.0)
        }
        if g < 7.0 || v > M9TrafficRules.followSpeed(gap: g - minCenterGap, currentSpeed: v) + 0.5 {
            let follow = M9TrafficRules.followSpeed(gap: max(g - minCenterGap, 0.0), currentSpeed: v)
            return TrafficDecision(maneuver: .cruise, desiredSpeed: min(follow, CarWorld.trafficSpeed), lateralOffset: 0.0)
        }
        return TrafficDecision(maneuver: .cruise, desiredSpeed: CarWorld.trafficSpeed, lateralOffset: 0.0)
    }

    /// True if two cars' three collision circles overlap beyond `margin`.
    static func overlaps(
        centerA: SIMD2<Float>,
        yawA: Float,
        halfLengthA: Float,
        radiusA: Float,
        centerB: SIMD2<Float>,
        yawB: Float,
        halfLengthB: Float,
        radiusB: Float,
        margin: Float = 0.04
    ) -> Bool {
        guard centerA.x.isFinite, centerA.y.isFinite, centerB.x.isFinite, centerB.y.isFinite else { return false }
        let rA = max(radiusA, 0.2)
        let rB = max(radiusB, 0.2)
        let reachA = max(halfLengthA - rA, 0.0)
        let reachB = max(halfLengthB - rB, 0.0)
        let fA = VehiclePhysics.forward(yaw: yawA)
        let fB = VehiclePhysics.forward(yaw: yawB)
        let minDist = max(rA + rB - max(margin, 0.0), 0.1)
        let minSq = minDist * minDist
        for ia in -1...1 {
            let pa = centerA + fA * (Float(ia) * reachA)
            for ib in -1...1 {
                let pb = centerB + fB * (Float(ib) * reachB)
                let dx = pa.x - pb.x
                let dz = pa.y - pb.y
                if dx * dx + dz * dz < minSq { return true }
            }
        }
        return false
    }

    /// A single physics step must never move a car further than its speed
    /// limit allows. Used to reject any teleport or overlapping move.
    static func maxAllowedStep(speed: Float, deltaTime: Float, limit: Float = CarWorld.trafficSpeed) -> Float {
        let s = speed.isFinite ? min(max(abs(speed), 0.0), max(limit, 0.0)) : 0.0
        let dt = deltaTime.isFinite ? min(max(deltaTime, 0.0), 0.1) : 0.0
        return s * dt + 0.001
    }

    static func reaction(distance: Float, relativeSpeed: Float, wantedStars: Int, seed: Int) -> TrafficReaction {
        let d = distance.isFinite ? max(distance, 0.0) : 999.0
        let rel = relativeSpeed.isFinite ? max(relativeSpeed, 0.0) : 0.0
        let stars = min(max(wantedStars, 0), 6)
        if stars >= reportMinWanted, d <= maxReportRange, shouldReport(wantedStars: stars, seed: seed) {
            return .report
        }
        guard d <= reactionRange else { return .none }
        let mixed = UInt32(truncatingIfNeeded: seed &* 2654435761) >> 16
        if d < 4.2 && rel > 2.0 && mixed % 3 != 0 { return .swerve }
        if d < 6.0 && mixed % 2 == 0 { return .honk }
        return .brake
    }

    static func shouldReport(wantedStars: Int, seed: Int) -> Bool {
        guard wantedStars >= reportMinWanted else { return false }
        let mixed = UInt64(truncatingIfNeeded: seed) &* 6364136223846793005 &+ 1442695040888963407
        return ((mixed >> 33) % 4) == 0
    }

    static let reactionHoldTime: Float = 1.2
    static let overtakeReturnRate: Float = 1.4

    /// Keeps a lane-change offset within the 14 m road corridor and smoothly
    /// returns it to zero when the overtake finishes.
    static func nextOvertakeOffset(current: Float, target: Float, deltaTime: Float) -> Float {
        let c = current.isFinite ? current : 0.0
        let t = target.isFinite ? min(max(target, -overtakeLateral), overtakeLateral) : 0.0
        let dt = deltaTime.isFinite ? min(max(deltaTime, 0.0), 0.1) : 0.0
        let rate: Float = abs(t) > 0.01 ? 2.4 : overtakeReturnRate
        let step = rate * dt
        if abs(t - c) <= step { return t }
        return c + (t > c ? step : -step)
    }

    static func clampedLaneOffset(_ offset: Float) -> Float {
        guard offset.isFinite else { return 0.0 }
        return min(max(offset, -overtakeLateral), overtakeLateral)
    }
}

enum TrafficTheftOutcome: Equatable {
    case pullOut
    case flee
}

enum TrafficTheftRules {
    static let reactionTime: Float = 0.70
    static let wantedGain: Int = 1
    static let maxStartRange: Float = 7.5
    static let fleeSpeed: Float = 9.0

    static func outcome(seed: Int) -> TrafficTheftOutcome {
        // SplitMix finalizer: low seeds still give a well-mixed 3-way split.
        var z = UInt64(truncatingIfNeeded: seed) &+ 0x9E3779B97F4A7C15
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        z = z ^ (z >> 31)
        return (z % 3) == 0 ? .flee : .pullOut
    }

    static func wantedAfter(current: Int) -> Int {
        min(6, max(0, current) + wantedGain)
    }

    static func canStart(distance: Float, carSpeed: Float) -> Bool {
        let d = distance.isFinite ? distance : 999.0
        let s = carSpeed.isFinite ? abs(carSpeed) : 999.0
        return d <= maxStartRange && s <= 0.9
    }
}

// MARK: - Repair animation

struct RepairAnimationState: Equatable {
    static let duration: Float = 0.9
    var active: Bool = false
    var elapsed: Float = 0.0

    var progress: Float {
        guard active else { return 0.0 }
        return min(max(elapsed / RepairAnimationState.duration, 0.0), 1.0)
    }

    mutating func start() {
        active = true
        elapsed = 0.0
    }

    mutating func update(deltaTime: Float) {
        guard active else { return }
        let dt = deltaTime.isFinite ? max(deltaTime, 0.0) : 0.0
        elapsed += dt
        if elapsed >= RepairAnimationState.duration {
            elapsed = RepairAnimationState.duration
            active = false
        }
    }

    mutating func cancel() {
        active = false
        elapsed = 0.0
    }
}

// MARK: - Damage visual budget

enum M11DamageFlags {
    static let dent: UInt32 = 1 << 0
    static let glassCrack: UInt32 = 1 << 1
    static let glassShattered: UInt32 = 1 << 2
    static let hangingBumper: UInt32 = 1 << 3
    static let brokenHeadlight: UInt32 = 1 << 4
    static let engineSmoke: UInt32 = 1 << 5
    static let engineFire: UInt32 = 1 << 6
    static let wiper: UInt32 = 1 << 7
    static let hazard: UInt32 = 1 << 8
    static let all: UInt32 = dent | glassCrack | glassShattered | hangingBumper | brokenHeadlight
        | engineSmoke | engineFire | wiper | hazard
}

enum M11DamageBudget {
    static let maxPiecesPerCar = 10
    static let maxPiecesPerFrame = 144
    static let closeDetailRangeSq: Float = 28.0 * 28.0
    static let mediumDetailRangeSq: Float = 58.0 * 58.0
    static let maxSmokePuffs = SmokePuffPool.capacity
    static let maxSkidMarks = SkidMarkPool.capacity
    static let maxSplashPuffs = SplashPuffPool.capacity
    static let estimatedBytesPerPiece = MemoryLayout<simd_float4x4>.stride

    static func detailTier(distanceSq: Float, quality: GraphicsQuality) -> Int {
        guard distanceSq.isFinite, distanceSq >= 0.0 else { return 0 }
        let scale: Float
        switch quality {
        case .low: scale = 0.55
        case .medium: scale = 0.92
        case .high: scale = 1.10
        case .ultra: scale = 1.30
        }
        if distanceSq <= closeDetailRangeSq * scale { return 2 }
        if distanceSq <= mediumDetailRangeSq * scale { return 1 }
        return 0
    }

    static func flags(for state: VehicleDamageState, tier: Int) -> UInt32 {
        guard tier > 0, !state.isFresh else { return 0 }
        var flags: UInt32 = 0
        if state.hasDents { flags |= M11DamageFlags.dent }
        if state.glassCracked { flags |= M11DamageFlags.glassCrack }
        if state.glassShattered { flags |= M11DamageFlags.glassShattered }
        if state.bumperHanging { flags |= M11DamageFlags.hangingBumper }
        if state.headlightsBroken { flags |= M11DamageFlags.brokenHeadlight }
        if state.engineSmoke { flags |= M11DamageFlags.engineSmoke }
        if state.engineFire { flags |= M11DamageFlags.engineFire }
        if state.wipersBroken { flags |= M11DamageFlags.wiper }
        if state.wrecked { flags |= M11DamageFlags.hazard }
        if tier == 1 {
            // Distant cars keep only the largest shapes: dents, shattered
            // glass, hanging bumper, engine smoke and fire.
            flags &= M11DamageFlags.dent | M11DamageFlags.glassShattered
                | M11DamageFlags.hangingBumper | M11DamageFlags.engineSmoke | M11DamageFlags.engineFire
        }
        return flags
    }

    static func pieceCount(for state: VehicleDamageState, tier: Int) -> Int {
        let flags = flags(for: state, tier: tier)
        guard flags != 0 else { return 0 }
        var count = flags.nonzeroBitCount
        if tier >= 2 && state.hasDents {
            count += min(max(state.dentCount - 1, 0), 4)
        }
        return min(count, maxPiecesPerCar)
    }

    static func estimatedBytes(pieces: Int) -> Int {
        max(pieces, 0) * estimatedBytesPerPiece
    }
}

// MARK: - Heavy frame simulation

struct M11HeavyFrameReport: Equatable {
    let frames: Int
    let maxDamagePiecesPerFrame: Int
    let totalDamagePieces: Int
    let maxSkidMarks: Int
    let maxSmokePuffs: Int
    let maxSplashPuffs: Int
    let maxDrawCallsEstimate: Int
    let memoryBytesEstimate: Int
    let allWithinCaps: Bool
}

enum M11HeavyFrameSimulation {
    static func run(frames: Int = 3600, quality: GraphicsQuality = .high) -> M11HeavyFrameReport {
        let count = max(frames, 0)
        let dt: Float = 1.0 / 60.0
        var effects = TireEffectSystem()
        var maxPieces = 0
        var totalPieces = 0
        var maxDrawCalls = 0
        let states: [VehicleDamageState] = [
            VehicleDamageState(),
            VehicleDamageState(damage: 0.14, front: 0.10, side: 0.05),
            VehicleDamageState(damage: 0.42, front: 0.38, glass: 0.28, engine: 0.20),
            VehicleDamageState(damage: 0.74, front: 0.65, rear: 0.40, side: 0.35, glass: 0.62, engine: 0.58),
            VehicleDamageState(damage: 0.98, front: 0.90, rear: 0.70, side: 0.65, glass: 0.90, engine: 0.86)
        ]
        var state = VehicleState(
            position: SIMD3<Float>(0.0, 0.0, 0.0),
            yaw: 0.0,
            velocity: SIMD2<Float>(0.0, 24.0),
            speed: 24.0,
            steering: 0.3,
            bodyPitch: 0.0,
            bodyRoll: 0.0,
            suspension: 0.0,
            suspensionVelocity: 0.0,
            wheelSpin: 0.0,
            braking: true,
            throttle: 0.6,
            collided: false,
            onKerb: false
        )
        state.slipAngle = 0.32
        let def = CarCatalog.sedan
        for frame in 0..<count {
            var framePieces = 0
            for (carIndex, damage) in states.enumerated() {
                let distance = Float((frame + carIndex * 37) % 120)
                let tier = M11DamageBudget.detailTier(distanceSq: distance * distance, quality: quality)
                framePieces += M11DamageBudget.pieceCount(for: damage, tier: tier)
            }
            if framePieces > M11DamageBudget.maxPiecesPerFrame {
                // The renderer stops adding damage instances at the cap.
                framePieces = M11DamageBudget.maxPiecesPerFrame
            }
            maxPieces = max(maxPieces, framePieces)
            totalPieces += framePieces
            maxDrawCalls = max(maxDrawCalls, framePieces + Int(effects.skids.activeCount) + Int(effects.smoke.activeCount) + Int(effects.splashes.activeCount))

            let emitting = frame % 180 < 160
            _ = effects.update(
                deltaTime: dt,
                state: state,
                definition: def,
                wetness: 0.85,
                inPuddle: frame % 90 < 45,
                handbrake: frame % 600 > 480,
                emitting: emitting
            )
            state.position.x += sinf(Float(frame) * 0.05) * 0.2
            state.position.z += cosf(Float(frame) * 0.05) * 0.2
            state.speed = 20.0 + sinf(Float(frame) * 0.03) * 6.0
        }
        let memory = M11DamageBudget.estimatedBytes(pieces: maxPieces)
            + SkidMarkPool.capacity * MemoryLayout<SkidMark>.stride
            + SmokePuffPool.capacity * MemoryLayout<SmokePuff>.stride
            + SplashPuffPool.capacity * MemoryLayout<SplashPuff>.stride
        let bounded = maxPieces <= M11DamageBudget.maxPiecesPerFrame
            && effects.skids.activeCount <= SkidMarkPool.capacity
            && effects.smoke.activeCount <= SmokePuffPool.capacity
            && effects.splashes.activeCount <= SplashPuffPool.capacity
            && maxDrawCalls <= M11DamageBudget.maxPiecesPerFrame + SkidMarkPool.capacity + SmokePuffPool.capacity + SplashPuffPool.capacity
            && memory < 64 * 1024
        return M11HeavyFrameReport(
            frames: count,
            maxDamagePiecesPerFrame: maxPieces,
            totalDamagePieces: totalPieces,
            maxSkidMarks: effects.skids.activeCount,
            maxSmokePuffs: effects.smoke.activeCount,
            maxSplashPuffs: effects.splashes.activeCount,
            maxDrawCallsEstimate: maxDrawCalls,
            memoryBytesEstimate: memory,
            allWithinCaps: bounded
        )
    }
}
