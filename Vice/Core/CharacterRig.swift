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
    /// M9: torso lean into turns, -1 (left) ... +1 (right).
    var turnLean: Float = 0.0
    /// M9: head look-at offsets in radians. Yaw is right positive.
    var lookYaw: Float = 0.0
    var lookPitch: Float = 0.0
    /// M9: fall and get-up blends/timers.
    var fallBlend: Float = 0.0
    var getUpTimer: Float = 0.0
    /// M9: exit-car and seated blends.
    var exitCarBlend: Float = 0.0
    var sitBlend: Float = 0.0
    /// M9: previous yaw for turn-rate lean estimation.
    var lastYaw: Float = 0.0
    /// M14: firearm hold and crouched aiming blends.
    var gunHoldBlend: Float = 0.0
    var crouchBlend: Float = 0.0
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
        landed: Bool,
        gunHoldTarget: Float = 0.0,
        crouchTarget: Float = 0.0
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

        // M9 turn lean: yaw rate fills a small torso lean into the turn.
        let yawDelta = PlayerController.wrapAngle(state.yaw - current.lastYaw)
        next.lastYaw = state.yaw
        let yawRate = dt > 0.0001 ? yawDelta / dt : 0.0
        let movingWeight = min(max(speed / 3.0, 0.0), 1.0)
        let rawLean: Float = -yawRate * 0.30
        let clampedLean: Float = clamp(rawLean, min: -0.35, max: 0.35)
        let leanTarget: Float = clampedLean * movingWeight
        next.turnLean = approach(current.turnLean, leanTarget, dt: dt, rate: 6.0)

        // M9 fall/get-up: only a hard fall (faster than a normal jump) uses
        // the fall pose. Landing from it starts a short get-up.
        let hardFall = !state.grounded && state.verticalVelocity < -6.0
        next.fallBlend = approach(current.fallBlend, hardFall ? 1.0 : 0.0, dt: dt, rate: hardFall ? 10.0 : 6.0)
        if landed && current.fallBlend > 0.30 && state.grounded {
            next.getUpTimer = 0.72
        } else {
            next.getUpTimer = max(0.0, current.getUpTimer - dt)
        }
        next.exitCarBlend = approach(current.exitCarBlend, 0.0, dt: dt, rate: 3.2)
        next.gunHoldBlend = approach(current.gunHoldBlend, clamp01(gunHoldTarget), dt: dt, rate: 7.5)
        next.crouchBlend = approach(current.crouchBlend, clamp01(crouchTarget), dt: dt, rate: 7.0)
        if landed && state.grounded {
            next.landingTimer = landingDuration
        } else {
            next.landingTimer = max(0.0, current.landingTimer - dt)
        }
        return next
    }

    /// M9 head look-at helper: smoothly turns the head toward a threat.
    static func updatedLookAt(
        _ current: CharacterAnimationState,
        targetYaw: Float,
        targetPitch: Float,
        deltaTime: Float
    ) -> CharacterAnimationState {
        let dt = min(max(deltaTime.isFinite ? deltaTime : 0.0, 0.0), 0.1)
        var next = current
        let yawLimit = M9JointLimits.limit(for: .head).yawMax * 0.92
        let pitchLimit = M9JointLimits.limit(for: .head).pitchMax * 0.75
        let yawTarget = clamp(targetYaw.isFinite ? targetYaw : 0.0, min: -yawLimit, max: yawLimit)
        let pitchTarget = clamp(targetPitch.isFinite ? targetPitch : 0.0, min: -pitchLimit, max: pitchLimit)
        next.lookYaw = approach(current.lookYaw, yawTarget, dt: dt, rate: 5.0)
        next.lookPitch = approach(current.lookPitch, pitchTarget, dt: dt, rate: 4.0)
        next.lookYaw = M9JointLimits.clamp(next.lookYaw, -yawLimit, yawLimit)
        next.lookPitch = M9JointLimits.clamp(next.lookPitch, -pitchLimit, pitchLimit)
        return next
    }

    private static func clamp(_ value: Float, min low: Float, max high: Float) -> Float {
        Swift.min(Swift.max(value, low), high)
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
        carryTarget: Float,
        turnRate: Float = 0.0,
        sitTarget: Float = 0.0,
        footstepScale: Float = 1.0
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
        next.sitBlend = approach(current.sitBlend, clamp01(sitTarget), dt: dt, rate: 4.5)
        let scale = clamp(footstepScale.isFinite ? footstepScale : 1.0, min: 0.55, max: 1.6)
        let strideRate = min(max(3.0 + s * 1.75, 2.2), 11.0) * (next.jogBlend > 0.5 ? 1.12 : 1.0)
        next.phase += dt * strideRate * scale * (next.sitBlend > 0.5 ? 0.0 : 1.0)
        if !next.phase.isFinite { next.phase = 0.0 }
        let twoPi = 2.0 * Float.pi
        if next.phase > twoPi {
            next.phase = next.phase.truncatingRemainder(dividingBy: twoPi)
        }
        next.phoneBlend = approach(current.phoneBlend, clamp01(phoneTarget), dt: dt, rate: 4.0)
        next.carryBlend = approach(current.carryBlend, clamp01(carryTarget), dt: dt, rate: 4.0)
        next.pickupBlend = 0.0
        next.enterCarBlend = 0.0
        next.exitCarBlend = 0.0
        next.landingTimer = max(0.0, current.landingTimer - dt)
        next.gunHoldBlend = approach(current.gunHoldBlend, 0.0, dt: dt, rate: 6.0)
        next.crouchBlend = approach(current.crouchBlend, 0.0, dt: dt, rate: 6.0)
        next.fallBlend = approach(current.fallBlend, 0.0, dt: dt, rate: 6.0)
        next.getUpTimer = max(0.0, current.getUpTimer - dt)
        next.turnLean = approach(current.turnLean, clamp(turnRate, min: -0.35, max: 0.35), dt: dt, rate: 5.0)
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
        scale: Float = 1.0,
        footGroundOffsets: SIMD2<Float> = SIMD2<Float>(0.0, 0.0)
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

        let enter = smooth(max(animation.enterCarBlend, animation.exitCarBlend))
        let sit = clamp01(animation.sitBlend) * (1.0 - enter)
        let fall = clamp01(animation.fallBlend)
        let crouch = clamp01(animation.crouchBlend) * (1.0 - enter) * (1.0 - sit)
        let gun = clamp01(animation.gunHoldBlend) * (1.0 - enter) * (1.0 - sit)
        let getUp = clamp01(animation.getUpTimer / 0.72) * (1.0 - enter) * (1.0 - sit)
        let air = clamp01(animation.airBlend) * (1.0 - 0.65 * fall)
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
        var headRoll = 0.010 * shift * breathWeight

        // M9 torso lean into turns and head look-at offsets.
        let lean = clamp(animation.turnLean, min: -0.45, max: 0.45)
        torsoRoll += 0.22 * lean * (0.35 + 0.65 * move)
        hipsRoll += 0.075 * lean * (0.35 + 0.65 * move)
        headYaw += clamp(animation.lookYaw, min: -0.95, max: 0.95)
        headPitch += clamp(animation.lookPitch, min: -0.5, max: 0.5)
        headRoll -= 0.04 * lean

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

        var legOutExtra = 0.022 * breathWeight

        // M9 seated pose: hips lower to bench height, thighs level, feet down.
        if sit > 0.0001 {
            let st = sit
            hipsOffsetY = mix(hipsOffsetY, -0.50, st)
            torsoPitch = mix(torsoPitch, 0.10, st)
            thighForwardL = mix(thighForwardL, 1.42, st)
            thighForwardR = mix(thighForwardR, 1.42, st)
            kneeBendL = mix(kneeBendL, 1.30, st)
            kneeBendR = mix(kneeBendR, 1.30, st)
            armForwardL = mix(armForwardL, 0.22, st)
            armForwardR = mix(armForwardR, 0.22, st)
            elbowBendL = mix(elbowBendL, 0.52, st)
            elbowBendR = mix(elbowBendR, 0.52, st)
            legOutExtra = mix(legOutExtra, 0.08, st)
        }

        // M9 fall pose: torso rocks back, arms spread, knees bend.
        if fall > 0.0001 {
            let f = fall
            hipsOffsetY = mix(hipsOffsetY, -0.55, f)
            hipsPitch = mix(hipsPitch, -0.22, f)
            torsoPitch = mix(torsoPitch, -0.42, f)
            torsoRoll = mix(torsoRoll, 0.12 * (idleTime > 0.0 ? 1.0 : -1.0), f * 0.35)
            headPitch = mix(headPitch, 0.22, f)
            thighForwardL = mix(thighForwardL, 0.78, f)
            thighForwardR = mix(thighForwardR, 0.56, f)
            kneeBendL = mix(kneeBendL, 1.10, f)
            kneeBendR = mix(kneeBendR, 0.92, f)
            armForwardL = mix(armForwardL, -0.34, f)
            armForwardR = mix(armForwardR, -0.28, f)
            elbowBendL = mix(elbowBendL, 1.05, f)
            elbowBendR = mix(elbowBendR, 0.98, f)
            armOut = mix(armOut, 0.42, f)
        }

        // M9 get-up pose: push up from one knee, then stand.
        if getUp > 0.0001 {
            let g = getUp
            hipsOffsetY -= 0.34 * g
            torsoPitch += 0.34 * g
            thighForwardL = mix(thighForwardL, 1.05, g)
            thighForwardR = mix(thighForwardR, 0.62, g)
            kneeBendL = mix(kneeBendL, 1.52, g)
            kneeBendR = mix(kneeBendR, 1.05, g)
            armForwardL = mix(armForwardL, 0.54, g)
            armForwardR = mix(armForwardR, 0.38, g)
            elbowBendL = mix(elbowBendL, 0.42, g)
            elbowBendR = mix(elbowBendR, 0.50, g)
        }

        // Enter/exit-car pose: duck, tuck knees and reach for the door.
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

        // M14 crouched aiming: knees bend, hips drop and the torso leans in.
        if crouch > 0.0001 {
            let c = crouch
            hipsOffsetY -= 0.20 * c
            torsoPitch = mix(torsoPitch, 0.26, c)
            headPitch = mix(headPitch, -0.10, c)
            thighForwardL += 0.34 * c
            thighForwardR += 0.34 * c
            kneeBendL += 0.52 * c
            kneeBendR += 0.52 * c
        }
        // M14 gun-holding pose: both arms forward, elbows bent, torso turned.
        if gun > 0.0001 {
            let g = gun
            torsoYaw = mix(torsoYaw, -0.10, g)
            armForwardL = mix(armForwardL, 0.78, g)
            armForwardR = mix(armForwardR, 0.86, g)
            elbowBendL = mix(elbowBendL, 1.05, g)
            elbowBendR = mix(elbowBendR, 1.18, g)
            armOut = mix(armOut, 0.18, g)
            headPitch = mix(headPitch, -0.04, g)
        }

        // M9 joint limits: every joint stays inside its authored range so
        // blended poses never hyper-extend or pop.
        hipsPitch = M9JointLimits.clampPitch(hipsPitch, joint: .hips)
        hipsRoll = M9JointLimits.clampRoll(hipsRoll, joint: .hips)
        hipsYaw = M9JointLimits.clampYaw(hipsYaw, joint: .hips)
        torsoPitch = M9JointLimits.clampPitch(torsoPitch, joint: .torso)
        torsoRoll = M9JointLimits.clampRoll(torsoRoll, joint: .torso)
        torsoYaw = M9JointLimits.clampYaw(torsoYaw, joint: .torso)
        headPitch = M9JointLimits.clampPitch(headPitch, joint: .head)
        headYaw = M9JointLimits.clampYaw(headYaw, joint: .head)
        headRoll = M9JointLimits.clampRoll(headRoll, joint: .head)
        armForwardL = M9JointLimits.clampPitch(armForwardL, joint: .upperArmL)
        armForwardR = M9JointLimits.clampPitch(armForwardR, joint: .upperArmR)
        elbowBendL = M9JointLimits.clampPitch(elbowBendL, joint: .lowerArmL)
        elbowBendR = M9JointLimits.clampPitch(elbowBendR, joint: .lowerArmR)
        thighForwardL = M9JointLimits.clampPitch(thighForwardL, joint: .upperLegL)
        thighForwardR = M9JointLimits.clampPitch(thighForwardR, joint: .upperLegR)
        kneeBendL = M9JointLimits.clampPitch(kneeBendL, joint: .lowerLegL)
        kneeBendR = M9JointLimits.clampPitch(kneeBendR, joint: .lowerLegR)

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
        func legParts(side: Float, thigh: Float, knee: Float, toe: Float, groundLift: Float = 0.0) -> (upper: simd_float4x4, lower: simd_float4x4, foot: simd_float4x4, soleY: Float) {
            // M9 foot IK approximation: lift a swinging/planted foot toward a
            // kerb or slope target by bending the knee and thigh together.
            let lift = groundLift.isFinite ? min(max(groundLift, -0.25), 0.25) : 0.0
            let thighAdj: Float
            let kneeAdj: Float
            if lift > 0.0005 {
                let ik = M9FootPlacement.solveLeg(
                    hipHeight: 0.90 + lift, footForward: 0.0, footHeight: lift
                )
                thighAdj = thigh + min(lift * 1.35 + ik.kneeAngle * 0.05, 0.55)
                kneeAdj = knee + min(lift * 2.20 + ik.kneeAngle * 0.12, 0.95)
            } else if lift < -0.0005 {
                thighAdj = thigh + max(lift * 0.80, -0.20)
                kneeAdj = knee + max(lift * 0.60, -0.12)
            } else {
                thighAdj = thigh
                kneeAdj = knee
            }
            let hipJoint = hips * translation(side * 0.095, -0.02, 0.0)
            let legOut = side * legOutExtra + (-hipShiftX / 0.9)
            let upper = hipJoint * rotZ(legOut) * rotX(-thighAdj)
            let lower = upper * translation(0.0, -0.45, 0.0) * rotX(kneeAdj)
            let footRotation = toe - (hipsPitch - thighAdj + kneeAdj)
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
        let leftLift = footGroundOffsets.x.isFinite ? footGroundOffsets.x : 0.0
        let rightLift = footGroundOffsets.y.isFinite ? footGroundOffsets.y : 0.0
        let legL = legParts(side: 1.0, thigh: thighForwardL, knee: kneeBendL, toe: toeL, groundLift: leftLift)
        let legR = legParts(side: -1.0, thigh: thighForwardR, knee: kneeBendR, toe: toeR, groundLift: rightLift)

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
        let headWorld = root * (head * SIMD4<Float>(0.0, 0.11, 0.0, 1.0))
        let hipsWorld = root * (hips * SIMD4<Float>(0.0, 0.0, 0.0, 1.0))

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
