import Foundation
import simd

/// M4 cars plus the M11 additions. Raw values 0...3 match the legacy car
/// prototype order in `CityProto`; M11 prototypes are appended after all M9
/// prototypes so no legacy prototype index changes.
enum CarKind: Int, CaseIterable, Hashable {
    case coupe = 0
    case sedan = 1
    case pickup = 2
    case convertible = 3
    case muscle = 4
    case taxi = 5
    case van = 6
    case police = 7
    case buggy = 8
    case motorcycle = 9
    // M29 SUV class. It reuses the van prototype mesh so old prototype
    // indices stay stable.
    case suv = 10

    static let legacyKinds: [CarKind] = [.coupe, .sedan, .pickup, .convertible]
    static let m11Cars: [CarKind] = [.muscle, .taxi, .van, .police, .buggy]

    var title: String {
        switch self {
        case .coupe: return "Marisol Coupe"
        case .sedan: return "Harbor Sedan"
        case .pickup: return "Tide Pickup"
        case .convertible: return "Coral Convertible"
        case .muscle: return "Sunset Muscle"
        case .taxi: return "Coral Cab"
        case .van: return "Harbor Van"
        case .police: return "Vice Cruiser"
        case .buggy: return "Dune Buggy"
        case .motorcycle: return "Neon Bike"
        case .suv: return "Harbor SUV"
        }
    }

    var shortTitle: String {
        switch self {
        case .coupe: return "COUPE"
        case .sedan: return "SEDAN"
        case .pickup: return "PICKUP"
        case .convertible: return "CONVERTIBLE"
        case .muscle: return "MUSCLE"
        case .taxi: return "TAXI"
        case .van: return "VAN"
        case .police: return "POLICE"
        case .buggy: return "BUGGY"
        case .motorcycle: return "BIKE"
        case .suv: return "SUV"
        }
    }

    var isMotorcycle: Bool { self == .motorcycle }
}

enum EngineClass: Int, CaseIterable, Hashable {
    case fourCylinder = 0
    case v8 = 1
    case motorcycle = 2

    var title: String {
        switch self {
        case .fourCylinder: return "FOUR CYLINDER"
        case .v8: return "V8"
        case .motorcycle: return "MOTORCYCLE"
        }
    }

    var idleRPM: Float {
        switch self {
        case .fourCylinder: return 850.0
        case .v8: return 700.0
        case .motorcycle: return 1200.0
        }
    }

    var redlineRPM: Float {
        switch self {
        case .fourCylinder: return 6500.0
        case .v8: return 6200.0
        case .motorcycle: return 12000.0
        }
    }

    var audioRateScale: Float {
        switch self {
        case .fourCylinder: return 1.0
        case .v8: return 0.82
        case .motorcycle: return 1.45
        }
    }
}

/// Handling data for one car. Units are metres, kilograms, seconds and radians.
struct CarDefinition {
    let kind: CarKind
    let name: String
    let mass: Float
    let maxSpeed: Float
    let reverseSpeed: Float
    let engineAccel: Float
    let brakeDecel: Float
    let wheelbase: Float
    let maxSteerAngle: Float
    let steerRate: Float
    let steeringReturnRate: Float
    let dryLateralGrip: Float
    let wetGripMultiplier: Float
    let aeroDrag: Float
    let rollingResistance: Float
    let pitchGain: Float
    let rollGain: Float
    let halfLength: Float
    let halfWidth: Float
    let bodyHeight: Float
    let wheelRadius: Float
    let openTop: Bool
    let headlightY: Float
    let taillightY: Float
    let collisionRadius: Float
    // M11 handling detail, defaulted so legacy definitions stay valid.
    var gears: Int = 4
    var suspensionTravel: Float = 0.09
    var driftTendency: Float = 0.35
    var engineClass: EngineClass = .fourCylinder

    var isMotorcycle: Bool { kind.isMotorcycle }

    /// Press GET IN when the player is this close to the car centre.
    var entryRange: Float {
        halfLength + 2.4
    }

    var lateralGripInRain: Float {
        dryLateralGrip * wetGripMultiplier
    }
}

enum CarCatalog {
    static let coupe = CarDefinition(
        kind: .coupe,
        name: "Marisol Coupe",
        mass: 1180.0,
        maxSpeed: 43.0,
        reverseSpeed: 10.0,
        engineAccel: 12.5,
        brakeDecel: 17.0,
        wheelbase: 2.55,
        maxSteerAngle: 0.62,
        steerRate: 5.2,
        steeringReturnRate: 6.0,
        dryLateralGrip: 7.2,
        wetGripMultiplier: 0.72,
        aeroDrag: 0.00075,
        rollingResistance: 0.25,
        pitchGain: 0.0045,
        rollGain: 0.0050,
        halfLength: 2.15,
        halfWidth: 0.92,
        bodyHeight: 1.20,
        wheelRadius: 0.34,
        openTop: false,
        headlightY: 0.62,
        taillightY: 0.72,
        collisionRadius: 0.94,
        driftTendency: 0.36
    )

    static let sedan = CarDefinition(
        kind: .sedan,
        name: "Harbor Sedan",
        mass: 1850.0,
        maxSpeed: 33.0,
        reverseSpeed: 8.5,
        engineAccel: 7.2,
        brakeDecel: 13.0,
        wheelbase: 2.62,
        maxSteerAngle: 0.52,
        steerRate: 3.3,
        steeringReturnRate: 4.5,
        dryLateralGrip: 8.6,
        wetGripMultiplier: 0.94,
        aeroDrag: 0.00105,
        rollingResistance: 0.35,
        pitchGain: 0.0032,
        rollGain: 0.0036,
        halfLength: 2.06,
        halfWidth: 0.98,
        bodyHeight: 1.45,
        wheelRadius: 0.36,
        openTop: false,
        headlightY: 0.70,
        taillightY: 0.80,
        collisionRadius: 1.00,
        driftTendency: 0.34
    )

    static let pickup = CarDefinition(
        kind: .pickup,
        name: "Tide Pickup",
        mass: 2300.0,
        maxSpeed: 30.0,
        reverseSpeed: 8.0,
        engineAccel: 8.0,
        brakeDecel: 12.0,
        wheelbase: 3.25,
        maxSteerAngle: 0.50,
        steerRate: 2.7,
        steeringReturnRate: 4.0,
        dryLateralGrip: 6.6,
        wetGripMultiplier: 0.90,
        aeroDrag: 0.00130,
        rollingResistance: 0.42,
        pitchGain: 0.0038,
        rollGain: 0.0052,
        halfLength: 2.65,
        halfWidth: 1.02,
        bodyHeight: 1.65,
        wheelRadius: 0.42,
        openTop: false,
        headlightY: 0.86,
        taillightY: 0.94,
        collisionRadius: 1.04,
        driftTendency: 0.37
    )

    // Legacy definitions keep the M4 handling numbers. New M11 fields are
    // appended so every existing M4 self-test value stays valid.
    static let muscle = CarDefinition(
        kind: .muscle,
        name: "Sunset Muscle",
        mass: 1680.0,
        maxSpeed: 41.0,
        reverseSpeed: 10.5,
        engineAccel: 13.6,
        brakeDecel: 15.5,
        wheelbase: 2.75,
        maxSteerAngle: 0.56,
        steerRate: 4.6,
        steeringReturnRate: 5.4,
        dryLateralGrip: 7.0,
        wetGripMultiplier: 0.74,
        aeroDrag: 0.00090,
        rollingResistance: 0.30,
        pitchGain: 0.0050,
        rollGain: 0.0060,
        halfLength: 2.35,
        halfWidth: 0.98,
        bodyHeight: 1.22,
        wheelRadius: 0.36,
        openTop: false,
        headlightY: 0.66,
        taillightY: 0.78,
        collisionRadius: 1.00,
        gears: 5,
        suspensionTravel: 0.11,
        driftTendency: 0.78,
        engineClass: .v8
    )

    static let taxi = CarDefinition(
        kind: .taxi,
        name: "Coral Cab",
        mass: 1820.0,
        maxSpeed: 31.5,
        reverseSpeed: 8.0,
        engineAccel: 6.9,
        brakeDecel: 12.8,
        wheelbase: 2.95,
        maxSteerAngle: 0.50,
        steerRate: 3.4,
        steeringReturnRate: 4.4,
        dryLateralGrip: 8.4,
        wetGripMultiplier: 0.92,
        aeroDrag: 0.00110,
        rollingResistance: 0.35,
        pitchGain: 0.0032,
        rollGain: 0.0038,
        halfLength: 2.40,
        halfWidth: 0.98,
        bodyHeight: 1.48,
        wheelRadius: 0.36,
        openTop: false,
        headlightY: 0.72,
        taillightY: 0.82,
        collisionRadius: 1.00,
        gears: 4,
        suspensionTravel: 0.09,
        driftTendency: 0.30,
        engineClass: .fourCylinder
    )

    static let van = CarDefinition(
        kind: .van,
        name: "Harbor Van",
        mass: 2700.0,
        maxSpeed: 26.5,
        reverseSpeed: 7.0,
        engineAccel: 5.6,
        brakeDecel: 11.0,
        wheelbase: 3.40,
        maxSteerAngle: 0.48,
        steerRate: 2.4,
        steeringReturnRate: 3.6,
        dryLateralGrip: 6.4,
        wetGripMultiplier: 0.88,
        aeroDrag: 0.00155,
        rollingResistance: 0.48,
        pitchGain: 0.0040,
        rollGain: 0.0062,
        halfLength: 2.85,
        halfWidth: 1.08,
        bodyHeight: 2.05,
        wheelRadius: 0.40,
        openTop: false,
        headlightY: 0.92,
        taillightY: 1.05,
        collisionRadius: 1.10,
        gears: 4,
        suspensionTravel: 0.12,
        driftTendency: 0.25,
        engineClass: .fourCylinder
    )

    static let police = CarDefinition(
        kind: .police,
        name: "Vice Cruiser",
        mass: 1920.0,
        maxSpeed: 39.0,
        reverseSpeed: 9.5,
        engineAccel: 11.8,
        brakeDecel: 16.0,
        wheelbase: 3.00,
        maxSteerAngle: 0.53,
        steerRate: 3.9,
        steeringReturnRate: 4.8,
        dryLateralGrip: 8.8,
        wetGripMultiplier: 0.90,
        aeroDrag: 0.00095,
        rollingResistance: 0.30,
        pitchGain: 0.0040,
        rollGain: 0.0042,
        halfLength: 2.45,
        halfWidth: 1.00,
        bodyHeight: 1.48,
        wheelRadius: 0.37,
        openTop: false,
        headlightY: 0.74,
        taillightY: 0.84,
        collisionRadius: 1.02,
        gears: 5,
        suspensionTravel: 0.10,
        driftTendency: 0.42,
        engineClass: .v8
    )

    static let buggy = CarDefinition(
        kind: .buggy,
        name: "Dune Buggy",
        mass: 860.0,
        maxSpeed: 31.0,
        reverseSpeed: 8.5,
        engineAccel: 10.8,
        brakeDecel: 13.5,
        wheelbase: 2.25,
        maxSteerAngle: 0.60,
        steerRate: 4.8,
        steeringReturnRate: 5.6,
        dryLateralGrip: 6.9,
        wetGripMultiplier: 0.80,
        aeroDrag: 0.00100,
        rollingResistance: 0.40,
        pitchGain: 0.0055,
        rollGain: 0.0075,
        halfLength: 1.95,
        halfWidth: 0.95,
        bodyHeight: 1.60,
        wheelRadius: 0.38,
        openTop: true,
        headlightY: 0.82,
        taillightY: 0.86,
        collisionRadius: 0.95,
        gears: 4,
        suspensionTravel: 0.17,
        driftTendency: 0.82,
        engineClass: .fourCylinder
    )

    static let motorcycle = CarDefinition(
        kind: .motorcycle,
        name: "Neon Bike",
        mass: 240.0,
        maxSpeed: 41.0,
        reverseSpeed: 3.2,
        engineAccel: 15.0,
        brakeDecel: 16.5,
        wheelbase: 1.45,
        maxSteerAngle: 0.58,
        steerRate: 5.8,
        steeringReturnRate: 6.5,
        dryLateralGrip: 8.8,
        wetGripMultiplier: 0.70,
        aeroDrag: 0.00050,
        rollingResistance: 0.22,
        pitchGain: 0.0060,
        rollGain: 0.0100,
        halfLength: 1.05,
        halfWidth: 0.36,
        bodyHeight: 1.45,
        wheelRadius: 0.31,
        openTop: true,
        headlightY: 0.78,
        taillightY: 0.68,
        collisionRadius: 0.48,
        gears: 6,
        suspensionTravel: 0.08,
        driftTendency: 0.22,
        engineClass: .motorcycle
    )

    static let convertible = CarDefinition(
        kind: .convertible,
        name: "Coral Convertible",
        mass: 1250.0,
        maxSpeed: 36.0,
        reverseSpeed: 9.0,
        engineAccel: 9.8,
        brakeDecel: 14.5,
        wheelbase: 2.70,
        maxSteerAngle: 0.58,
        steerRate: 4.2,
        steeringReturnRate: 5.2,
        dryLateralGrip: 7.4,
        wetGripMultiplier: 0.86,
        aeroDrag: 0.00090,
        rollingResistance: 0.28,
        pitchGain: 0.0040,
        rollGain: 0.0044,
        halfLength: 2.25,
        halfWidth: 0.94,
        bodyHeight: 1.26,
        wheelRadius: 0.33,
        openTop: true,
        headlightY: 0.58,
        taillightY: 0.68,
        collisionRadius: 0.96,
        driftTendency: 0.39
    )

    // M30: normal mid-size SUV proportions. Shorter body and cabin, wider
    // track stance and bigger wheels seated inside the arches.
    static let suv = CarDefinition(
        kind: .suv,
        name: "Harbor SUV",
        mass: 1880.0,
        maxSpeed: 33.5,
        reverseSpeed: 9.0,
        engineAccel: 8.2,
        brakeDecel: 13.2,
        wheelbase: 2.72,
        maxSteerAngle: 0.54,
        steerRate: 3.9,
        steeringReturnRate: 4.8,
        dryLateralGrip: 7.2,
        wetGripMultiplier: 0.85,
        aeroDrag: 0.00100,
        rollingResistance: 0.30,
        pitchGain: 0.0045,
        rollGain: 0.0048,
        halfLength: 2.24,
        halfWidth: 0.98,
        bodyHeight: 1.64,
        wheelRadius: 0.37,
        openTop: false,
        headlightY: 0.80,
        taillightY: 0.92,
        collisionRadius: 1.00,
        gears: 5,
        suspensionTravel: 0.11,
        driftTendency: 0.28,
        engineClass: .v8
    )

    static let all: [CarDefinition] = [coupe, sedan, pickup, convertible, muscle, taxi, van, police, buggy, motorcycle, suv]

    static func definition(for kind: CarKind) -> CarDefinition {
        switch kind {
        case .coupe: return coupe
        case .sedan: return sedan
        case .pickup: return pickup
        case .convertible: return convertible
        case .muscle: return muscle
        case .taxi: return taxi
        case .van: return van
        case .police: return police
        case .buggy: return buggy
        case .motorcycle: return motorcycle
        case .suv: return suv
        }
    }
}

struct VehicleInput {
    /// +1 = forward throttle, -1 = brake then reverse.
    var throttle: Float = 0.0
    /// +1 = steer right on screen, -1 = steer left on screen.
    var steering: Float = 0.0
    /// Explicit strong brake, used while stopping to get out.
    var brake: Bool = false
    /// M11 handbrake: locks the rear tyres for slides.
    var handbrake: Bool = false
}

struct VehicleState {
    /// Car centre at ground level. y follows the road, kerb or sand height.
    var position: SIMD3<Float>
    var yaw: Float
    var velocity: SIMD2<Float>
    /// Signed forward speed in m/s. Negative means reverse.
    var speed: Float
    /// Front wheel steering angle in radians.
    var steering: Float
    /// Visual body pitch: positive lifts the nose, negative dips it.
    var bodyPitch: Float
    /// Visual body roll: positive lifts the left side in a left turn.
    var bodyRoll: Float
    var suspension: Float
    var suspensionVelocity: Float
    var wheelSpin: Float
    var braking: Bool
    var throttle: Float
    var collided: Bool
    var onKerb: Bool
    // M11 gear, engine and drift state (defaulted for legacy initialisers).
    var gear: Int = 1
    var rpm: Float = 850.0
    var slipAngle: Float = 0.0
    var wheelWobble: Float = 0.0
    var riderLean: Float = 0.0
    var engineTime: Float = 0.0
    var handbrake: Bool = false
    var engineStalled: Bool = false
    var onPuddle: Bool = false
}

struct VehicleObstacle {
    let center: SIMD2<Float>
    let radius: Float
}

/// Arcade-sim car physics: engine force, brake/reverse, speed-based bicycle
/// steering, lateral tyre grip, visual weight transfer, kerb bumps and
/// capsule-vs-box collision with buildings, cars, the shoreline and city bounds.
enum VehiclePhysics {
    static let twoPi: Float = 6.283185307179586
    static let stepHeight: Float = 0.32

    static func forward(yaw: Float) -> SIMD2<Float> {
        let y = yaw.isFinite ? yaw : 0.0
        return SIMD2<Float>(sinf(y), cosf(y))
    }

    static func right(yaw: Float) -> SIMD2<Float> {
        let y = yaw.isFinite ? yaw : 0.0
        return SIMD2<Float>(-cosf(y), sinf(y))
    }

    static func wrapAngle(_ angle: Float) -> Float {
        guard angle.isFinite else { return 0.0 }
        return atan2f(sinf(angle), cosf(angle))
    }

    static func moveTowardAngle(current: Float, target: Float, maxStep: Float) -> Float {
        let delta = wrapAngle(target - current)
        let step = max(maxStep, 0.0)
        if abs(delta) <= step {
            return wrapAngle(target)
        }
        return wrapAngle(current + (delta > 0.0 ? step : -step))
    }

    static func speedKmh(_ signedSpeed: Float) -> Float {
        guard signedSpeed.isFinite else { return 0.0 }
        return abs(signedSpeed) * 3.6
    }

    /// Steering lock shrinks as speed rises so the car is calm at high speed.
    static func steeringAngleLimit(definition: CarDefinition, speed: Float) -> Float {
        M34HandlingRules.steeringLock(definition: definition, speed: speed)
    }

    static func lateralGrip(definition: CarDefinition, raining: Bool) -> Float {
        let wet = raining ? definition.wetGripMultiplier : 1.0
        return max(definition.dryLateralGrip * wet, 0.5)
    }

    static func initialState(
        definition: CarDefinition,
        position: SIMD2<Float>,
        yaw: Float,
        world: CityCollisionWorld
    ) -> VehicleState {
        let px = position.x.isFinite ? position.x : CityPlan.playerStart.x
        let pz = position.y.isFinite ? position.y : CityPlan.playerStart.y
        let angle = yaw.isFinite ? yaw : 0.0
        return VehicleState(
            position: SIMD3<Float>(px, world.groundHeight(x: px, z: pz), pz),
            yaw: angle,
            velocity: SIMD2<Float>(0.0, 0.0),
            speed: 0.0,
            steering: 0.0,
            bodyPitch: 0.0,
            bodyRoll: 0.0,
            suspension: 0.0,
            suspensionVelocity: 0.0,
            wheelSpin: 0.0,
            braking: false,
            throttle: 0.0,
            collided: false,
            onKerb: false,
            gear: 1,
            rpm: definition.engineClass.idleRPM,
            slipAngle: 0.0,
            wheelWobble: 0.0,
            riderLean: 0.0,
            engineTime: 0.0,
            handbrake: false,
            engineStalled: false,
            onPuddle: false
        )
    }

    /// Model matrix for the car body at its ground position with yaw, body
    /// pitch/roll and suspension offset. Local +Z is the front of the car.
    static func bodyTransform(state: VehicleState, definition: CarDefinition) -> simd_float4x4 {
        let px = state.position.x.isFinite ? state.position.x : 0.0
        let pz = state.position.z.isFinite ? state.position.z : 0.0
        let py = state.position.y.isFinite ? state.position.y : 0.0
        let travel = min(max(definition.suspensionTravel.isFinite ? definition.suspensionTravel : 0.09, 0.04), 0.20)
        let suspension = state.suspension.isFinite ? min(max(state.suspension, -travel), travel) : 0.0
        let yaw = state.yaw.isFinite ? state.yaw : 0.0
        let pitchValue = state.bodyPitch.isFinite ? min(max(state.bodyPitch, -0.16), 0.16) : 0.0
        let rollLimit: Float = definition.isMotorcycle ? MotorcycleRules.maxLean : 0.16
        let rollValue = state.bodyRoll.isFinite ? min(max(state.bodyRoll, -rollLimit), rollLimit) : 0.0

        let base = CityPlan.yawTransform(
            position: SIMD3<Float>(px, py + suspension, pz),
            yaw: yaw
        )
        // Positive bodyPitch lifts the nose (+Z), so rotate around X by -pitch.
        let pitch = -pitchValue
        let cp = cosf(pitch)
        let sp = sinf(pitch)
        let rx = simd_float4x4(columns: (
            SIMD4<Float>(1.0, 0.0, 0.0, 0.0),
            SIMD4<Float>(0.0, cp, sp, 0.0),
            SIMD4<Float>(0.0, -sp, cp, 0.0),
            SIMD4<Float>(0.0, 0.0, 0.0, 1.0)
        ))
        // Positive bodyRoll lifts the local +X side.
        let cr = cosf(rollValue)
        let sr = sinf(rollValue)
        let rz = simd_float4x4(columns: (
            SIMD4<Float>(cr, sr, 0.0, 0.0),
            SIMD4<Float>(-sr, cr, 0.0, 0.0),
            SIMD4<Float>(0.0, 0.0, 1.0, 0.0),
            SIMD4<Float>(0.0, 0.0, 0.0, 1.0)
        ))
        _ = definition
        return base * rx * rz
    }

    /// Local translate + scale matrix. Multiply on the right of a body matrix.
    static func localMatrix(
        x: Float,
        y: Float,
        z: Float,
        scaleX: Float,
        scaleY: Float,
        scaleZ: Float
    ) -> simd_float4x4 {
        let sx = scaleX.isFinite ? scaleX : 1.0
        let sy = scaleY.isFinite ? scaleY : 1.0
        let sz = scaleZ.isFinite ? scaleZ : 1.0
        return simd_float4x4(columns: (
            SIMD4<Float>(sx, 0.0, 0.0, 0.0),
            SIMD4<Float>(0.0, sy, 0.0, 0.0),
            SIMD4<Float>(0.0, 0.0, sz, 0.0),
            SIMD4<Float>(x, y, z, 1.0)
        ))
    }

    /// Local wheel matrix: translate to the hub, steer around the vertical
    /// axis, spin around the local X axle, then scale the unit wheel prototype
    /// (width, radius, radius). M16 adds the optional steering angle.
    static func wheelMatrix(
        x: Float,
        y: Float,
        z: Float,
        width: Float,
        radius: Float,
        spin: Float,
        steer: Float = 0.0
    ) -> simd_float4x4 {
        let w = width.isFinite ? max(width, 0.01) : 0.24
        let r = radius.isFinite ? max(radius, 0.05) : 0.34
        let angle = spin.isFinite ? spin : 0.0
        let steerAngle = steer.isFinite ? steer : 0.0
        let c = cosf(angle)
        let s = sinf(angle)
        let cs = cosf(steerAngle)
        let ss = sinf(steerAngle)
        return simd_float4x4(columns: (
            SIMD4<Float>(w * cs, 0.0, -w * ss, 0.0),
            SIMD4<Float>(0.0, c * r, s * r, 0.0),
            SIMD4<Float>(ss * c * r, -s * r, cs * c * r, 0.0),
            SIMD4<Float>(x, y, z, 1.0)
        ))
    }
    static func probeOffsets(definition: CarDefinition, yaw: Float) -> [SIMD2<Float>] {
        let r = max(definition.collisionRadius, 0.3)
        let reach = max(definition.halfLength - r, 0.0)
        let f = forward(yaw: yaw)
        return [f * reach, SIMD2<Float>(0.0, 0.0), f * -reach]
    }

    /// True if any of the three collision probes overlaps a building box.
    static func hasBuildingCollision(
        state: VehicleState,
        definition: CarDefinition,
        world: CityCollisionWorld
    ) -> Bool {
        let px = state.position.x.isFinite ? state.position.x : 0.0
        let pz = state.position.z.isFinite ? state.position.z : 0.0
        let r = max(definition.collisionRadius, 0.3)
        let center = SIMD2<Float>(px, pz)
        let boxes = world.colliders(near: center)
        for offset in probeOffsets(definition: definition, yaw: state.yaw) {
            let p = center + offset
            for box in boxes {
                let closestX = min(max(p.x, box.minX), box.maxX)
                let closestZ = min(max(p.y, box.minZ), box.maxZ)
                let dx = p.x - closestX
                let dz = p.y - closestZ
                if dx * dx + dz * dz < r * r - 1.0e-4 {
                    return true
                }
            }
        }
        return false
    }

    private static func clampFinite(_ value: Float, _ fallback: Float) -> Float {
        value.isFinite ? value : fallback
    }

    private static func pushCircleOutOfBox(
        _ point: SIMD2<Float>,
        radius: Float,
        box: CityCollisionBox
    ) -> SIMD2<Float> {
        let closestX = min(max(point.x, box.minX), box.maxX)
        let closestZ = min(max(point.y, box.minZ), box.maxZ)
        let dx = point.x - closestX
        let dz = point.y - closestZ
        let distSq = dx * dx + dz * dz
        if distSq >= radius * radius {
            return point
        }
        var result = point
        if distSq > 1.0e-9 {
            let dist = sqrtf(distSq)
            let push = radius - dist
            result.x += (dx / dist) * push
            result.y += (dz / dist) * push
        } else {
            let pushLeft = point.x - box.minX
            let pushRight = box.maxX - point.x
            let pushSouth = point.y - box.minZ
            let pushNorth = box.maxZ - point.y
            let minPen = min(min(pushLeft, pushRight), min(pushSouth, pushNorth))
            if minPen == pushLeft {
                result.x = box.minX - radius
            } else if minPen == pushRight {
                result.x = box.maxX + radius
            } else if minPen == pushSouth {
                result.y = box.minZ - radius
            } else {
                result.y = box.maxZ + radius
            }
        }
        return result
    }

    private static func pushCircleOutOfCircle(
        _ point: SIMD2<Float>,
        radius: Float,
        center: SIMD2<Float>,
        otherRadius: Float
    ) -> SIMD2<Float> {
        let dx = point.x - center.x
        let dz = point.y - center.y
        let minDist = radius + max(otherRadius, 0.1)
        let distSq = dx * dx + dz * dz
        if distSq >= minDist * minDist {
            return point
        }
        if distSq > 1.0e-8 {
            let dist = sqrtf(distSq)
            let push = minDist - dist
            return SIMD2<Float>(point.x + (dx / dist) * push, point.y + (dz / dist) * push)
        }
        return SIMD2<Float>(point.x + minDist, point.y)
    }

    /// Resolves the three car probe circles against city bounds, building
    /// boxes and other cars. If anything still overlaps, the move is rejected
    /// and the origin is returned, so the car can never enter a wall.
    static func resolveVehicleMotion(
        origin: SIMD2<Float>,
        target: SIMD2<Float>,
        yaw: Float,
        definition: CarDefinition,
        world: CityCollisionWorld,
        obstacles: [VehicleObstacle]
    ) -> (position: SIMD2<Float>, collided: Bool) {
        guard origin.x.isFinite, origin.y.isFinite, target.x.isFinite, target.y.isFinite else {
            return (origin, true)
        }
        let r = max(definition.collisionRadius, 0.3)
        let limit = CityPlan.worldLimit - r
        let minZ = CityPlan.shoreMinZ + r
        var center = SIMD2<Float>(
            min(max(target.x, -limit), limit),
            min(max(target.y, minZ), limit)
        )
        var collided = center.x != target.x || center.y != target.y
        let boxes = world.colliders(near: center)
        let offsets = probeOffsets(definition: definition, yaw: yaw)

        func overlaps(_ candidate: SIMD2<Float>) -> Bool {
            for offset in offsets {
                let p = candidate + offset
                for box in boxes {
                    let closestX = min(max(p.x, box.minX), box.maxX)
                    let closestZ = min(max(p.y, box.minZ), box.maxZ)
                    let dx = p.x - closestX
                    let dz = p.y - closestZ
                    if dx * dx + dz * dz < r * r - 1.0e-4 {
                        return true
                    }
                }
                for obstacle in obstacles {
                    let dx = p.x - obstacle.center.x
                    let dz = p.y - obstacle.center.y
                    let minDist = r + max(obstacle.radius, 0.1)
                    if dx * dx + dz * dz < minDist * minDist - 1.0e-4 {
                        return true
                    }
                }
            }
            return false
        }

        for _ in 0..<5 {
            var moved = false
            for offset in offsets {
                var p = center + offset
                for box in boxes {
                    let q = pushCircleOutOfBox(p, radius: r, box: box)
                    if q.x != p.x || q.y != p.y {
                        center.x += q.x - p.x
                        center.y += q.y - p.y
                        p = q
                        moved = true
                        collided = true
                    }
                }
                for obstacle in obstacles {
                    let q = pushCircleOutOfCircle(
                        p,
                        radius: r,
                        center: obstacle.center,
                        otherRadius: obstacle.radius
                    )
                    if q.x != p.x || q.y != p.y {
                        center.x += q.x - p.x
                        center.y += q.y - p.y
                        p = q
                        moved = true
                        collided = true
                    }
                }
            }
            if !moved { break }
        }

        // Keep the final centre inside the same bounds even after push-out.
        center.x = min(max(center.x, -limit), limit)
        center.y = min(max(center.y, minZ), limit)
        if !center.x.isFinite || !center.y.isFinite || overlaps(center) {
            return (origin, true)
        }
        return (center, collided)
    }

    static func update(
        state: VehicleState,
        input: VehicleInput,
        deltaTime: Float,
        definition: CarDefinition,
        world: CityCollisionWorld,
        obstacles: [VehicleObstacle] = [],
        raining: Bool = true,
        damage: VehicleDamageState = VehicleDamageState(),
        inPuddle: Bool = false
    ) -> VehicleState {
        var next = state
        let effects = VehicleDamageRules.effects(for: damage)
        let totalTime: Float = deltaTime.isFinite ? min(max(deltaTime, 0.0), 0.1) : 0.0
        let throttleInput: Float = input.throttle.isFinite ? min(max(input.throttle, -1.0), 1.0) : 0.0
        let steerInput: Float = input.steering.isFinite ? min(max(input.steering, -1.0), 1.0) : 0.0
        next.position.x = clampFinite(next.position.x, CityPlan.playerStart.x)
        next.position.z = clampFinite(next.position.z, CityPlan.playerStart.y)
        next.position.y = clampFinite(next.position.y, world.groundHeight(x: next.position.x, z: next.position.z))
        next.yaw = wrapAngle(next.yaw)
        if !next.velocity.x.isFinite || !next.velocity.y.isFinite {
            next.velocity = SIMD2<Float>(0.0, 0.0)
        }
        if !next.steering.isFinite { next.steering = 0.0 }
        if !next.speed.isFinite { next.speed = 0.0 }
        if !next.bodyPitch.isFinite { next.bodyPitch = 0.0 }
        if !next.bodyRoll.isFinite { next.bodyRoll = 0.0 }
        if !next.suspension.isFinite { next.suspension = 0.0 }
        if !next.suspensionVelocity.isFinite { next.suspensionVelocity = 0.0 }
        if !next.wheelSpin.isFinite { next.wheelSpin = 0.0 }
        if !next.slipAngle.isFinite { next.slipAngle = 0.0 }
        if !next.engineTime.isFinite || next.engineTime < 0.0 { next.engineTime = 0.0 }
        if !next.riderLean.isFinite { next.riderLean = 0.0 }
        let travel = min(max(definition.suspensionTravel.isFinite ? definition.suspensionTravel : 0.09, 0.04), 0.20)
        let driftTendency = min(max(definition.driftTendency.isFinite ? definition.driftTendency : 0.35, 0.0), 1.0)

        if totalTime <= 0.0 {
            next.braking = input.brake || input.handbrake
            next.handbrake = input.handbrake
            next.throttle = throttleInput
            next.collided = false
            next.speed = simd_dot(next.velocity, forward(yaw: next.yaw))
            return next
        }

        let substeps = max(1, min(6, Int(ceilf(totalTime / 0.0125))))
        let h = totalTime / Float(substeps)
        // M34 forgiving handling: more grip, speed downforce, gentle throttle
        // and a stability assist that keeps the car from spinning.
        let gripValue = max(lateralGrip(definition: definition, raining: raining), 0.5)
        let maxYawRate: Float = 2.4
        let maxSpeedNow = max(definition.maxSpeed * effects.topSpeedScale, 0.0)
        let maxReverseNow = max(definition.reverseSpeed * max(effects.topSpeedScale, 0.35), 0.1)
        let accelPower = definition.engineAccel * effects.accelScale
        let handbrakeOn = input.handbrake
        var smoothedThrottle = state.throttle.isFinite ? min(max(state.throttle, -1.0), 1.0) : 0.0
        let motorcycle = definition.isMotorcycle
        var anyCollision = false
        var kerbTouched = false
        var frameBraking = input.brake || handbrakeOn

        for _ in 0..<substeps {
            let oldYaw = next.yaw
            let oldForward = forward(yaw: oldYaw)
            let vLongBefore = simd_dot(next.velocity, oldForward)
            let speedAbs = abs(vLongBefore)
            let powerFactor = VehicleDamageRules.powerFactor(time: next.engineTime, effects: effects)
            let engineLoaded = !effects.engineDead && powerFactor > 0.01
            smoothedThrottle = M34HandlingRules.throttleResponse(
                current: smoothedThrottle, target: throttleInput, dt: h
            )
            let assistGrip = handbrakeOn ? gripValue : gripValue * M34HandlingRules.downforceGrip(definition: definition, speed: vLongBefore) * (1.0 - 0.10 * driftTendency)
            let brakePower = M34HandlingRules.brakePower(
                definition: definition, effects: effects, speed: vLongBefore, steering: steerInput
            )

            var braking = input.brake || handbrakeOn
            var accel: Float = 0.0
            if effects.engineDead {
                // A wrecked or burning engine is dead: the car only rolls to a stop.
                // Keep the brake flag on so a stopped wreck holds its place.
                braking = true
                if speedAbs > 0.05 {
                    let dir: Float = vLongBefore > 0.0 ? -1.0 : 1.0
                    accel = dir * brakePower * 0.9
                    braking = true
                }
            } else if input.brake {
                if speedAbs > 0.05 {
                    let dir: Float = vLongBefore > 0.0 ? -1.0 : 1.0
                    accel = dir * brakePower * 1.08
                }
            } else if handbrakeOn {
                if speedAbs > 0.05 {
                    let dir: Float = vLongBefore > 0.0 ? -1.0 : 1.0
                    accel = dir * brakePower * 0.26
                    braking = true
                }
            } else if smoothedThrottle > 0.02 {
                if vLongBefore < -0.35 {
                    accel = brakePower * smoothedThrottle
                    braking = true
                } else if engineLoaded {
                    let ratio = min(max(vLongBefore / max(maxSpeedNow, 0.5), 0.0), 1.0)
                    let pull = max(1.0 - ratio * ratio * 0.86, 0.12)
                    accel = accelPower * smoothedThrottle * pull * powerFactor
                }
            } else if smoothedThrottle < -0.02 {
                if vLongBefore > 0.35 {
                    accel = brakePower * smoothedThrottle
                    braking = true
                } else if engineLoaded {
                    let revRatio = min(max(-vLongBefore / max(maxReverseNow, 0.1), 0.0), 1.0)
                    accel = accelPower * 0.58 * smoothedThrottle * max(1.0 - revRatio * revRatio * 0.85, 0.10) * powerFactor
                }
            }

            // Rolling resistance, aero drag and a small stop assist when coasting.
            let signV: Float = vLongBefore > 0.0 ? 1.0 : (vLongBefore < 0.0 ? -1.0 : 0.0)
            if speedAbs > 0.001 && signV != 0.0 {
                let dragDecel = definition.rollingResistance + definition.aeroDrag * vLongBefore * vLongBefore
                accel -= signV * min(dragDecel, speedAbs / h)
                if abs(throttleInput) < 0.02 && !input.brake && !handbrakeOn && speedAbs < 0.5 {
                    accel -= signV * min(1.8, speedAbs / h)
                }
            }
            if braking { frameBraking = true }

            // Steering lock depends on speed and shrinks with front damage.
            var steerLimit = steeringAngleLimit(definition: definition, speed: vLongBefore) * effects.steeringScale
            if motorcycle {
                steerLimit *= MotorcycleRules.turnRateMultiplier(speedMps: vLongBefore)
            }
            let targetSteer = steerInput * steerLimit
            let releasingSteer = abs(steerInput) < 0.04
            let returning = releasingSteer || abs(targetSteer) < abs(next.steering) || targetSteer * next.steering < 0.0
            let steerRate = returning
                ? definition.steeringReturnRate * (releasingSteer ? M34HandlingRules.steerAutoCenterRate : 1.0)
                : definition.steerRate * 0.92
            let steerDelta = min(max(targetSteer - next.steering, -steerRate * h), steerRate * h)
            next.steering += steerDelta

            // Stability assist uses the current slip angle to counter-steer
            // before the tail steps out; handbrake slides stay available.
            let preForward = forward(yaw: next.yaw)
            let preRight = right(yaw: next.yaw)
            let preLong = simd_dot(next.velocity, preForward)
            let preLat = simd_dot(next.velocity, preRight)
            let preSlip = atan2f(preLat, max(abs(preLong), 0.8))
            let stability = M34HandlingRules.stabilityAssist(
                slipAngle: preSlip, yawRate: 0.0, speed: preLong, handbrake: handbrakeOn
            )
            if stability > 0.001 {
                // Counter-steer against the slip: if velocity points to the
                // right of the heading (negative slip), yaw is nudged back
                // toward the velocity so the tail does not step out.
                next.yaw = wrapAngle(next.yaw - preSlip * stability * h * 2.2)
            }

            // Bicycle model yaw rate. Positive steering input turns right, which
            // is a negative yaw change in this coordinate system.
            var yawRate: Float = 0.0
            if abs(vLongBefore) > 0.25 {
                var raw = -(vLongBefore / max(definition.wheelbase, 0.5)) * tanf(next.steering)
                if motorcycle {
                    raw *= MotorcycleRules.turnRateMultiplier(speedMps: vLongBefore)
                }
                if handbrakeOn && abs(vLongBefore) > 2.0 {
                    // Rear grip is broken: steering swings the tail and holds
                    // the slide instead of gripping back to a straight line.
                    let slideFactor = min(abs(vLongBefore) / 12.0, 1.0)
                    raw -= steerInput * (1.05 + 1.65 * driftTendency) * slideFactor
                }
                yawRate = min(max(raw, -maxYawRate), maxYawRate)
                next.yaw = wrapAngle(oldYaw + yawRate * h)
            }
            // Bent suspension pulls the car to one side.
            if effects.alignmentDrift > 0.0 && speedAbs > 0.3 {
                next.yaw = wrapAngle(next.yaw + VehicleDamageRules.alignmentYawDelta(
                    speed: vLongBefore, deltaTime: h, effects: effects
                ))
            }

            let newForward = forward(yaw: next.yaw)
            let newRight = right(yaw: next.yaw)
            var longSpeed = simd_dot(next.velocity, newForward) + accel * h
            var lateralSpeed = simd_dot(next.velocity, newRight)
            let gripNow = handbrakeOn ? max(0.75, gripValue * 0.24) : assistGrip * (1.0 + stability * 0.9)
            lateralSpeed *= expf(-gripNow * h)
            if stability > 0.001 {
                let maxLat = max(abs(longSpeed) * tanf(M34HandlingRules.maxSlipAssisted), 0.6)
                lateralSpeed = min(max(lateralSpeed, -maxLat), maxLat)
            }
            if handbrakeOn && speedAbs > 3.0 {
                // Keep some of the old sideways momentum so the car slides.
                let oldLateral = simd_dot(next.velocity, newRight)
                lateralSpeed += (oldLateral - lateralSpeed) * 0.42
            }

            // Stop small sign crossings from oscillating around zero.
            if abs(longSpeed) < 0.06 && abs(throttleInput) < 0.02 {
                longSpeed = 0.0
            }
            if effects.engineDead {
                longSpeed *= expf(-3.5 * h)
                if abs(longSpeed) < 0.08 { longSpeed = 0.0 }
            } else if longSpeed > maxSpeedNow {
                longSpeed = maxSpeedNow
            }
            if longSpeed < -maxReverseNow { longSpeed = -maxReverseNow }
            if !longSpeed.isFinite { longSpeed = 0.0 }
            if !lateralSpeed.isFinite { lateralSpeed = 0.0 }
            next.velocity = newForward * longSpeed + newRight * lateralSpeed
            next.slipAngle = min(max(atan2f(lateralSpeed, max(abs(longSpeed), 0.8)), -1.2), 1.2)

            // Weight transfer: accelerate -> nose up, brake -> nose down,
            // corner -> body rolls outward.
            let longAccelRaw = (longSpeed - vLongBefore) / h
            let longAccel = longAccelRaw.isFinite ? min(max(longAccelRaw, -35.0), 35.0) : 0.0
            let lateralAccelRaw = longSpeed * yawRate
            let lateralAccel = lateralAccelRaw.isFinite ? min(max(lateralAccelRaw, -35.0), 35.0) : 0.0
            let targetPitch = min(max(longAccel * definition.pitchGain, -0.09), 0.09)
            if motorcycle {
                let lean = MotorcycleRules.leanAngle(speedMps: longSpeed, steering: steerInput, definition: definition)
                next.riderLean = lean
                let rollBlend = min(1.0, h * 9.0)
                next.bodyRoll += (lean - next.bodyRoll) * rollBlend
                if !next.bodyRoll.isFinite { next.bodyRoll = 0.0 }
                next.bodyRoll = min(max(next.bodyRoll, -MotorcycleRules.maxLean), MotorcycleRules.maxLean)
            } else {
                let wobble = speedAbs > 1.0 ? effects.wheelWobble * sinf(next.engineTime * 17.0) * 0.25 : 0.0
                let targetRoll = min(max(lateralAccel * definition.rollGain + wobble, -0.11), 0.11)
                let rollBlend = min(1.0, h * 7.5)
                next.bodyRoll += (targetRoll - next.bodyRoll) * rollBlend
                if !next.bodyRoll.isFinite { next.bodyRoll = 0.0 }
                next.bodyRoll = min(max(next.bodyRoll, -0.16), 0.16)
                next.riderLean = 0.0
            }
            let bodyBlend = min(1.0, h * 7.5)
            next.bodyPitch += (targetPitch - next.bodyPitch) * bodyBlend
            if !next.bodyPitch.isFinite { next.bodyPitch = 0.0 }
            next.wheelWobble = speedAbs > 1.0 ? effects.wheelWobble : 0.0

            // Suspension spring for kerbs, bumps and hills.
            next.suspensionVelocity += (-next.suspension * 70.0 - next.suspensionVelocity * 10.0) * h
            next.suspension += next.suspensionVelocity * h
            if !next.suspension.isFinite || !next.suspensionVelocity.isFinite {
                next.suspension = 0.0
                next.suspensionVelocity = 0.0
            }
            next.suspension = min(max(next.suspension, -travel), travel)

            // Move and resolve against buildings, other cars, shore and bounds.
            let oldPos = SIMD2<Float>(next.position.x, next.position.z)
            let targetPos = oldPos + next.velocity * h
            let resolved = resolveVehicleMotion(
                origin: oldPos,
                target: targetPos,
                yaw: next.yaw,
                definition: definition,
                world: world,
                obstacles: obstacles
            )
            if resolved.collided {
                anyCollision = true
                let delta = resolved.position - targetPos
                let deltaLen = simd_length(delta)
                if deltaLen > 1.0e-4 && deltaLen.isFinite {
                    let normal = delta / deltaLen
                    next.velocity = M34HandlingRules.collisionVelocity(velocity: next.velocity, normal: normal)
                } else {
                    next.velocity *= 0.35
                }
                if !next.velocity.x.isFinite || !next.velocity.y.isFinite {
                    next.velocity = SIMD2<Float>(0.0, 0.0)
                }
            }
            let newPos = resolved.position

            // Kerb check at front axle, centre and rear axle.
            let axleOffset = max(definition.wheelbase * 0.5, 0.2)
            let offsets = [newForward * axleOffset, SIMD2<Float>(0.0, 0.0), newForward * -axleOffset]
            var maxRise: Float = 0.0
            var maxDrop: Float = 0.0
            var groundSum: Float = 0.0
            for offset in offsets {
                let oldSample = oldPos + offset
                let newSample = newPos + offset
                let oldG = world.groundHeight(x: oldSample.x, z: oldSample.y)
                let newG = world.groundHeight(x: newSample.x, z: newSample.y)
                if newG - oldG > maxRise { maxRise = newG - oldG }
                if oldG - newG > maxDrop { maxDrop = oldG - newG }
                groundSum += newG
            }
            if maxRise > stepHeight {
                // Too tall to climb: reject the move like a wall.
                anyCollision = true
                next.position.x = oldPos.x
                next.position.z = oldPos.y
                next.velocity = SIMD2<Float>(0.0, 0.0)
            } else {
                next.position.x = newPos.x
                next.position.z = newPos.y
                if maxRise > 0.04 {
                    kerbTouched = true
                    next.velocity *= 0.82
                    next.suspensionVelocity += 0.85
                    next.bodyPitch -= 0.018
                } else if maxDrop > 0.04 {
                    kerbTouched = true
                    next.velocity *= 0.94
                    next.suspensionVelocity -= 0.35
                }
            }

            let groundNow = groundSum / 3.0
            let safeGround = groundNow.isFinite
                ? groundNow
                : world.groundHeight(x: next.position.x, z: next.position.z)
            let yBlend = min(1.0, h * 14.0)
            next.position.y += (safeGround - next.position.y) * yBlend
            if !next.position.y.isFinite { next.position.y = safeGround }

            let effectiveLong = simd_dot(next.velocity, forward(yaw: next.yaw))
            if effectiveLong.isFinite {
                next.speed = effectiveLong
                next.wheelSpin += effectiveLong / max(definition.wheelRadius, 0.15) * h
                if !next.wheelSpin.isFinite || abs(next.wheelSpin) > 10000.0 {
                    next.wheelSpin = 0.0
                }
            }
            next.engineTime += h
            if next.engineTime > 600.0 {
                next.engineTime = next.engineTime.truncatingRemainder(dividingBy: 100.0)
            }
        }

        next.braking = frameBraking
        next.handbrake = handbrakeOn
        next.throttle = throttleInput
        next.collided = anyCollision
        next.onKerb = kerbTouched
        next.engineStalled = effects.engineDead
        next.onPuddle = inPuddle
        next.speed = simd_dot(next.velocity, forward(yaw: next.yaw))
        if !next.speed.isFinite { next.speed = 0.0 }
        next.gear = M11GearLogic.gear(speedMps: next.speed, definition: definition)
        next.rpm = effects.engineDead ? 0.0 : M11GearLogic.rpm(speedMps: next.speed, definition: definition, gear: next.gear)
        if !next.rpm.isFinite { next.rpm = definition.engineClass.idleRPM }
        return next
    }
}
