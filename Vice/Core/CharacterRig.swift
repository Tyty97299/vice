import Foundation
import simd

// M5 procedural character rig. The lead is drawn as sixteen instanced body
// parts driven by hierarchical bone matrices. Every joint angle comes from
// code: idle breathing and weight shift, walk, jog, sprint, jump, landing and
// an enter-car pose. The lowest foot sole is planted on the ground whenever
// the character is grounded, so feet never float or sink.

struct CharacterAnimationState: Equatable {
    var idleTime: Float = 0.0
    var moveBlend: Float = 0.0
    var jogBlend: Float = 0.0
    var sprintBlend: Float = 0.0
    var airBlend: Float = 0.0
    var landingTimer: Float = 0.0
    var enterCarBlend: Float = 0.0
    var phase: Float = 0.0
    /// M6 crowd poses: raise a phone in the right hand, carry a bag in the left.
    var phoneBlend: Float = 0.0
    var carryBlend: Float = 0.0
    /// M7 cash pickup: bend the knees and reach down with the right hand.
    var pickupBlend: Float = 0.0
}

struct CharacterPartInstance {
    let prototype: Int
    let transform: simd_float4x4
}

struct CharacterPoseResult {
    let parts: [CharacterPartInstance]
    let leftFootSoleY: Float
    let rightFootSoleY: Float
    let leftHandForward: Float
    let rightHandForward: Float
    let headHeight: Float
    let hipsHeight: Float
    let rootLift: Float
    let leftHandTransform: simd_float4x4
    let rightHandTransform: simd_float4x4
}

enum CharacterRig {
    static let landingDuration: Float = 0.30
    static let enterCarDuration: Float = 0.55
    static let partCount = 16
    static let ankleHeight: Float = 0.105
    static let hipHeight: Float = 1.015

    // MARK: - Animation state

    static func updatedAnimation(
        _ current: CharacterAnimationState,
        state: PlayerState,
        deltaTime: Float,
        landed: Bool
    ) -> CharacterAnimationState {
        let dt = min(max(deltaTime.isFinite ? deltaTime : 0.0, 0.0), 0.1)
        var next = current
        next.idleTime += dt
        next.phase = state.stridePhase.isFinite ? state.stridePhase : current.phase

        let speed = state.speed.isFinite ? max(state.speed, 0.0) : 0.0
        let moveTarget: Float = state.grounded && speed > 0.25 ? 1.0 : 0.0
        let jogTarget: Float = (state.grounded && speed > 3.0) ? 1.0 : 0.0
        let sprintTarget: Float = (jogTarget > 0.5 && state.isSprinting && speed > 5.2) ? 1.0 : 0.0
        let airTarget: Float = state.grounded ? 0.0 : 1.0

        next.moveBlend = approach(current.moveBlend, moveTarget, dt: dt, rate: 8.0)
        next.jogBlend = approach(current.jogBlend, jogTarget, dt: dt, rate: 6.0)
        next.sprintBlend = approach(current.sprintBlend, sprintTarget, dt: dt, rate: 6.0)
        next.airBlend = approach(current.airBlend, airTarget, dt: dt, rate: airTarget > current.airBlend ? 14.0 : 9.0)

        if landed && state.grounded {
            next.landingTimer = landingDuration
        } else {
            next.landingTimer = max(0.0, current.landingTimer - dt)
        }
        return next
    }

    private static func approach(_ value: Float, _ target: Float, dt: Float, rate: Float) -> Float {
        let step = rate * dt
        let delta = target - value
        if abs(delta) <= step { return target }
        return value + (delta > 0.0 ? step : -step)
    }

    /// Drives one crowd pedestrian from ground speed instead of PlayerState.
    /// Reuses the lead rig animation channels so walk, jog and idle match.
    static func updatedCrowdAnimation(
        _ current: CharacterAnimationState,
        speed: Float,
        deltaTime: Float,
        hurry: Bool,
        phoneTarget: Float,
        carryTarget: Float
    ) -> CharacterAnimationState {
        let dt = min(max(deltaTime.isFinite ? deltaTime : 0.0, 0.0), 0.1)
        var next = current
        next.idleTime += dt
        let s = speed.isFinite ? max(speed, 0.0) : 0.0
        let moveTarget: Float = s > 0.18 ? 1.0 : 0.0
        let jogTarget: Float = ((hurry && s > 1.3) || s > 2.9) ? 1.0 : 0.0
        next.moveBlend = approach(current.moveBlend, moveTarget, dt: dt, rate: 8.0)
        next.jogBlend = approach(current.jogBlend, jogTarget, dt: dt, rate: 6.0)
        next.sprintBlend = approach(current.sprintBlend, 0.0, dt: dt, rate: 6.0)
        next.airBlend = approach(current.airBlend, 0.0, dt: dt, rate: 10.0)
        let strideRate = min(max(3.0 + s * 1.75, 2.2), 11.0) * (next.jogBlend > 0.5 ? 1.12 : 1.0)
        next.phase += dt * strideRate
        if !next.phase.isFinite { next.phase = 0.0 }
        let twoPi = 2.0 * Float.pi
        if next.phase > twoPi {
            next.phase = next.phase.truncatingRemainder(dividingBy: twoPi)
        }
        next.phoneBlend = approach(current.phoneBlend, clamp01(phoneTarget), dt: dt, rate: 4.0)
        next.carryBlend = approach(current.carryBlend, clamp01(carryTarget), dt: dt, rate: 4.0)
        next.pickupBlend = 0.0
        next.enterCarBlend = 0.0
        next.landingTimer = max(0.0, current.landingTimer - dt)
        return next
    }

    private static func scaleMatrix(_ scale: Float) -> simd_float4x4 {
        simd_float4x4(columns: (
            SIMD4<Float>(scale, 0, 0, 0),
            SIMD4<Float>(0, scale, 0, 0),
            SIMD4<Float>(0, 0, scale, 0),
            SIMD4<Float>(0, 0, 0, 1)
        ))
    }

    // MARK: - Matrix helpers

    private static func translation(_ x: Float, _ y: Float, _ z: Float) -> simd_float4x4 {
        simd_float4x4(columns: (
            SIMD4<Float>(1, 0, 0, 0),
            SIMD4<Float>(0, 1, 0, 0),
            SIMD4<Float>(0, 0, 1, 0),
            SIMD4<Float>(x, y, z, 1)
        ))
    }

    private static func rotX(_ angle: Float) -> simd_float4x4 {
        let c = cosf(angle)
        let s = sinf(angle)
        return simd_float4x4(columns: (
            SIMD4<Float>(1, 0, 0, 0),
            SIMD4<Float>(0, c, s, 0),
            SIMD4<Float>(0, -s, c, 0),
            SIMD4<Float>(0, 0, 0, 1)
        ))
    }

    private static func rotY(_ angle: Float) -> simd_float4x4 {
        let c = cosf(angle)
        let s = sinf(angle)
        return simd_float4x4(columns: (
            SIMD4<Float>(c, 0, -s, 0),
            SIMD4<Float>(0, 1, 0, 0),
            SIMD4<Float>(s, 0, c, 0),
            SIMD4<Float>(0, 0, 0, 1)
        ))
    }

    private static func rotZ(_ angle: Float) -> simd_float4x4 {
        let c = cosf(angle)
        let s = sinf(angle)
        return simd_float4x4(columns: (
            SIMD4<Float>(c, s, 0, 0),
            SIMD4<Float>(-s, c, 0, 0),
            SIMD4<Float>(0, 0, 1, 0),
            SIMD4<Float>(0, 0, 0, 1)
        ))
    }

    private static func transform(_ position: SIMD3<Float>, yaw: Float) -> simd_float4x4 {
        translation(position.x, position.y, position.z) * rotY(yaw)
    }

    private static func clamp01(_ value: Float) -> Float {
        guard value.isFinite else { return 0.0 }
        return min(max(value, 0.0), 1.0)
    }

    private static func smooth(_ t: Float) -> Float {
        let x = clamp01(t)
        return x * x * (3.0 - 2.0 * x)
    }

    private static func mix(_ a: Float, _ b: Float, _ t: Float) -> Float {
        a + (b - a) * t
    }

    // MARK: - Pose solver

    static func solve(
        animation: CharacterAnimationState,
        basePosition: SIMD3<Float>,
        yaw: Float,
        scale: Float = 1.0
    ) -> CharacterPoseResult {
        let safePos = SIMD3<Float>(
            basePosition.x.isFinite ? basePosition.x : 0.0,
            basePosition.y.isFinite ? basePosition.y : 0.0,
            basePosition.z.isFinite ? basePosition.z : 0.0
        )
        let safeYaw = yaw.isFinite ? yaw : 0.0
        let safeScale: Float = (scale.isFinite && scale > 0.1) ? min(max(scale, 0.6), 1.4) : 1.0
        let idleTime = animation.idleTime.isFinite ? animation.idleTime : 0.0
        let phase = animation.phase.isFinite ? animation.phase : 0.0

        let enter = smooth(animation.enterCarBlend)
        let air = clamp01(animation.airBlend)
        let move = clamp01(animation.moveBlend) * (1.0 - enter)
        let jog = clamp01(animation.jogBlend)
        let sprint = clamp01(animation.sprintBlend) * jog
        let idleW = 1.0 - move
        let walkW = move * (1.0 - jog)
        let jogW = move * jog * (1.0 - sprint)
        let sprintW = move * jog * sprint
        let landT = clamp01(animation.landingTimer / landingDuration)
        let land = smooth(landT) * (1.0 - air)

        let breath = sinf(idleTime * 1.65)
        let shift = sinf(idleTime * 0.55)
        let breathWeight = idleW + 0.25 * move

        // Stride amplitudes blend from walk to jog to sprint.
        let hipSwing = 0.46 * walkW + 0.62 * jogW + 0.88 * sprintW
        let kneeLift = 0.82 * walkW + 1.12 * jogW + 1.50 * sprintW
        let armSwing = 0.36 * walkW + 0.62 * jogW + 0.90 * sprintW
        let elbowLift = 0.25 * walkW + 0.72 * jogW + 1.12 * sprintW
        let leanMove = 0.045 * walkW + 0.11 * jogW + 0.20 * sprintW

        // Hips, torso and head.
        var hipShiftX = 0.028 * shift * breathWeight + 0.014 * move * cosf(phase)
        var hipsOffsetY = 0.010 * breath * breathWeight - 0.010 * move + 0.012 * sinf(phase * 2.0) * move
        var hipsPitch = 0.03 + 0.35 * leanMove
        var hipsRoll = -0.013 * shift * breathWeight + 0.035 * move * cosf(phase)
        var hipsYaw = 0.10 * move * sinf(phase)
        var torsoPitch = 0.035 + 0.016 * breath * breathWeight + 0.62 * leanMove
        var torsoRoll = 0.028 * shift * breathWeight - 0.032 * move * cosf(phase)
        var torsoYaw = -0.16 * move * sinf(phase)
        var torsoLift = 0.008 * breath * breathWeight + 0.004 * move * sinf(phase * 2.0)
        var headPitch = -0.03 - 0.012 * breath * breathWeight - 0.55 * leanMove
        var headYaw = 0.075 * sinf(idleTime * 0.33) * idleW - 0.04 * move * sinf(phase)
        let headRoll = 0.010 * shift * breathWeight

        // Legs.
        var thighForwardL = 0.035 + hipSwing * cosf(phase)
        var thighForwardR = 0.035 - hipSwing * cosf(phase)
        let liftL = max(0.0, -sinf(phase))
        let liftR = max(0.0, -sinf(phase + Float.pi))
        var kneeBendL = 0.105 + 0.03 * move + kneeLift * powf(liftL, 1.15)
        var kneeBendR = 0.105 + 0.03 * move + kneeLift * powf(liftR, 1.15)
        let toeL = -0.22 * liftL + 0.16 * max(0.0, -cosf(phase)) * move
        let toeR = -0.22 * liftR + 0.16 * max(0.0, cosf(phase)) * move

        // Arms swing opposite the legs.
        let armBase = 0.055 * breathWeight
        var armForwardL = armBase - armSwing * cosf(phase)
        var armForwardR = armBase + armSwing * cosf(phase)
        var elbowBendL = 0.22 + 0.025 * breath * breathWeight + elbowLift * (0.90 + 0.10 * sinf(phase))
        var elbowBendR = 0.22 + 0.025 * breath * breathWeight + elbowLift * (0.90 - 0.10 * sinf(phase))
        var armOut = mix(0.105, 0.075, clamp01(jog * 0.6 + sprint * 0.4))
        armOut = mix(armOut, 0.055, clamp01(animation.phoneBlend) * 0.8)

        // Jump pose: legs tuck, arms lift for balance.
        if air > 0.0001 {
            let a = air
            thighForwardL = mix(thighForwardL, 0.58, a)
            thighForwardR = mix(thighForwardR, 0.30, a)
            kneeBendL = mix(kneeBendL, 1.02, a)
            kneeBendR = mix(kneeBendR, 0.78, a)
            armForwardL = mix(armForwardL, -0.18, a)
            armForwardR = mix(armForwardR, -0.18, a)
            elbowBendL = mix(elbowBendL, 0.88, a)
            elbowBendR = mix(elbowBendR, 0.88, a)
            torsoPitch = mix(torsoPitch, 0.11, a)
            hipsPitch = mix(hipsPitch, 0.06, a)
            torsoLift = mix(torsoLift, 0.02, a)
        }

        // Landing pose: crouch on both feet, arms forward for balance.
        if land > 0.0001 {
            thighForwardL += 0.40 * land
            thighForwardR += 0.40 * land
            kneeBendL += 0.68 * land
            kneeBendR += 0.68 * land
            armForwardL += 0.38 * land
            armForwardR += 0.38 * land
            elbowBendL += 0.20 * land
            elbowBendR += 0.20 * land
            torsoPitch += 0.16 * land
            hipsOffsetY -= 0.22 * land
        }

        // Crowd accessory poses: right arm lifts a phone, left arm carries a bag.
        let phonePose = clamp01(animation.phoneBlend) * (1.0 - enter) * (1.0 - 0.5 * air)
        if phonePose > 0.0001 {
            armForwardR = mix(armForwardR, 0.58, phonePose)
            elbowBendR = mix(elbowBendR, 1.86, phonePose)
        }
        let carryPose = clamp01(animation.carryBlend) * (1.0 - enter)
        if carryPose > 0.0001 {
            armForwardL = mix(armForwardL, 0.07, carryPose)
            elbowBendL = mix(elbowBendL, 0.17, carryPose)
        }

        // M7 cash pickup pose: crouch, bend forward and reach down with the
        // right hand while the left arm balances.
        let pickupPose = clamp01(animation.pickupBlend) * (1.0 - enter) * (1.0 - 0.6 * air)
        if pickupPose > 0.0001 {
            let p = pickupPose
            hipsOffsetY -= 0.30 * p
            torsoPitch += 0.56 * p
            headPitch -= 0.16 * p
            thighForwardL += 0.62 * p
            thighForwardR += 0.48 * p
            kneeBendL += 0.95 * p
            kneeBendR += 0.80 * p
            armForwardR = mix(armForwardR, 0.46, p)
            elbowBendR = mix(elbowBendR, 0.18, p)
            armForwardL = mix(armForwardL, 0.22, p)
            elbowBendL = mix(elbowBendL, 0.34, p)
        }

        // Enter-car pose: duck, tuck knees and reach for the door.
        var legOutExtra = 0.022 * breathWeight
        if enter > 0.0001 {
            let e = enter
            hipShiftX = mix(hipShiftX, 0.0, e)
            hipsOffsetY = mix(hipsOffsetY, -0.28, e)
            hipsPitch = mix(hipsPitch, 0.14, e)
            hipsRoll = mix(hipsRoll, 0.0, e)
            hipsYaw = mix(hipsYaw, 0.05, e)
            torsoPitch = mix(torsoPitch, 0.40, e)
            torsoRoll = mix(torsoRoll, 0.0, e)
            torsoYaw = mix(torsoYaw, -0.10, e)
            torsoLift = mix(torsoLift, 0.0, e)
            headPitch = mix(headPitch, -0.20, e)
            headYaw = mix(headYaw, -0.08, e)
            thighForwardL = mix(thighForwardL, 1.28, e)
            thighForwardR = mix(thighForwardR, 1.12, e)
            kneeBendL = mix(kneeBendL, 1.48, e)
            kneeBendR = mix(kneeBendR, 1.34, e)
            armForwardL = mix(armForwardL, 0.78, e)
            armForwardR = mix(armForwardR, 0.58, e)
            elbowBendL = mix(elbowBendL, 0.78, e)
            elbowBendR = mix(elbowBendR, 0.68, e)
            legOutExtra = mix(legOutExtra, 0.10, e)
        }

        // Root-relative skeleton.
        let hips = translation(hipShiftX, hipHeight + hipsOffsetY, 0.0)
            * rotY(hipsYaw) * rotX(hipsPitch) * rotZ(hipsRoll)
        let torso = hips * translation(0.0, 0.055, 0.0)
            * rotY(torsoYaw) * rotX(torsoPitch) * rotZ(torsoRoll)
            * translation(0.0, torsoLift, 0.0)
        let neck = torso * translation(0.0, 0.46, 0.0)
            * rotY(headYaw * 0.4) * rotX(headPitch * 0.45) * rotZ(headRoll * 0.5)
        let head = neck * translation(0.0, 0.075, 0.0)
            * rotY(headYaw * 0.6) * rotX(headPitch * 0.55) * rotZ(headRoll * 0.5)

        // Left side is +X, right side is -X. Local +Z is forward.
        func armParts(side: Float, forward: Float, elbow: Float) -> (upper: simd_float4x4, lower: simd_float4x4, hand: simd_float4x4) {
            let shoulder = torso * translation(side * 0.205, 0.41, 0.0)
            let upper = shoulder * rotZ(side * armOut) * rotX(-forward) * rotY(side * 0.05)
            let lower = upper * translation(0.0, -0.285, 0.0) * rotX(-elbow)
            let hand = lower * translation(0.0, -0.255, 0.0) * rotX(-0.10)
            return (upper, lower, hand)
        }
        func legParts(side: Float, thigh: Float, knee: Float, toe: Float) -> (upper: simd_float4x4, lower: simd_float4x4, foot: simd_float4x4, soleY: Float) {
            let hipJoint = hips * translation(side * 0.095, -0.02, 0.0)
            let legOut = side * legOutExtra + (-hipShiftX / 0.9)
            let upper = hipJoint * rotZ(legOut) * rotX(-thigh)
            let lower = upper * translation(0.0, -0.45, 0.0) * rotX(knee)
            let footRotation = toe - (hipsPitch - thigh + knee)
            let foot = lower * translation(0.0, -0.45, 0.0) * rotX(footRotation)
            let solePoints: [SIMD3<Float>] = [
                SIMD3<Float>(0.0, -ankleHeight, -0.07),
                SIMD3<Float>(0.0, -ankleHeight, 0.23),
                SIMD3<Float>(side * 0.055, -ankleHeight, 0.23),
                SIMD3<Float>(side * 0.055, -ankleHeight, -0.07)
            ]
            var minY = Float.greatestFiniteMagnitude
            for p in solePoints {
                let w = foot * SIMD4<Float>(p.x, p.y, p.z, 1.0)
                minY = min(minY, w.y)
            }
            return (upper, lower, foot, minY)
        }

        let armL = armParts(side: 1.0, forward: armForwardL, elbow: elbowBendL)
        let armR = armParts(side: -1.0, forward: armForwardR, elbow: elbowBendR)
        let legL = legParts(side: 1.0, thigh: thighForwardL, knee: kneeBendL, toe: toeL)
        let legR = legParts(side: -1.0, thigh: thighForwardR, knee: kneeBendR, toe: toeR)

        // Plant the lowest sole on the ground when grounded.
        let lowestSole = min(legL.soleY, legR.soleY)
        let plantWeight = (1.0 - 0.85 * air) * (1.0 - 0.55 * enter)
        let rootLift = -lowestSole * plantWeight * safeScale
        let root = transform(SIMD3<Float>(safePos.x, safePos.y + rootLift, safePos.z), yaw: safeYaw)
            * scaleMatrix(safeScale)

        let parts: [CharacterPartInstance] = [
            CharacterPartInstance(prototype: CityProto.charHips, transform: root * hips),
            CharacterPartInstance(prototype: CityProto.charTorso, transform: root * torso),
            CharacterPartInstance(prototype: CityProto.charNeck, transform: root * neck),
            CharacterPartInstance(prototype: CityProto.charHead, transform: root * head),
            CharacterPartInstance(prototype: CityProto.charUpperArm, transform: root * armL.upper),
            CharacterPartInstance(prototype: CityProto.charLowerArm, transform: root * armL.lower),
            CharacterPartInstance(prototype: CityProto.charHand, transform: root * armL.hand),
            CharacterPartInstance(prototype: CityProto.charUpperArm, transform: root * armR.upper),
            CharacterPartInstance(prototype: CityProto.charLowerArm, transform: root * armR.lower),
            CharacterPartInstance(prototype: CityProto.charHand, transform: root * armR.hand),
            CharacterPartInstance(prototype: CityProto.charUpperLeg, transform: root * legL.upper),
            CharacterPartInstance(prototype: CityProto.charLowerLeg, transform: root * legL.lower),
            CharacterPartInstance(prototype: CityProto.charFoot, transform: root * legL.foot),
            CharacterPartInstance(prototype: CityProto.charUpperLeg, transform: root * legR.upper),
            CharacterPartInstance(prototype: CityProto.charLowerLeg, transform: root * legR.lower),
            CharacterPartInstance(prototype: CityProto.charFoot, transform: root * legR.foot)
        ]

        let leftHandLocal = root * armL.hand * SIMD4<Float>(0.0, -0.07, 0.0, 1.0)
        let rightHandLocal = root * armR.hand * SIMD4<Float>(0.0, -0.07, 0.0, 1.0)
        let forward = SIMD2<Float>(sinf(safeYaw), cosf(safeYaw))
        let leftForward = (leftHandLocal.x - root.columns.3.x) * forward.x + (leftHandLocal.z - root.columns.3.z) * forward.y
        let rightForward = (rightHandLocal.x - root.columns.3.x) * forward.x + (rightHandLocal.z - root.columns.3.z) * forward.y
        let headWorld = root * head * SIMD4<Float>(0.0, 0.11, 0.0, 1.0)
        let hipsWorld = root * hips * SIMD4<Float>(0.0, 0.0, 0.0, 1.0)

        return CharacterPoseResult(
            parts: parts,
            leftFootSoleY: legL.soleY * safeScale + rootLift,
            rightFootSoleY: legR.soleY * safeScale + rootLift,
            leftHandForward: leftForward,
            rightHandForward: rightForward,
            headHeight: headWorld.y,
            hipsHeight: hipsWorld.y,
            rootLift: rootLift,
            leftHandTransform: root * armL.hand,
            rightHandTransform: root * armR.hand
        )
    }
}
