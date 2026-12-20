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
    /// M16: strafing, shotgun stance, recoil, flinch and crowd reactions.
    var strafeBlend: Float = 0.0
    var strafeDirection: Float = 0.0
    var shotgunAimBlend: Float = 0.0
    var recoilTimer: Float = 0.0
    var flinchTimer: Float = 0.0
    var dodgeBlend: Float = 0.0
    var fleeBlend: Float = 0.0
    var phoneCallBlend: Float = 0.0
    var performerBlend: Float = 0.0
    var sitLeanBlend: Float = 0.0
    /// M20: notice a car or threat before stepping away.
    var noticeBlend: Float = 0.0
    /// M27: seeded natural idle stance (weight shift, bent arms, one foot
    /// forward and a relaxed head turn). Shared by the app and the harness.
    var m27IdleSeed: Float = 0.0
    var m27IdleWeight: Float = 0.0
    /// M28: per-NPC idle pose profile (arm bend, wrist relax, foot placement,
    /// hip shift, torso and head turn). Shared by the app and the harness.
    var m28IdleSeed: Float = 0.0
    var m28IdleWeight: Float = 0.0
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
        crouchTarget: Float = 0.0,
        strafeTarget: Float = 0.0,
        aimShotgun: Bool = false,
        recoilTriggered: Bool = false,
        flinchTriggered: Bool = false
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
        // M16: strafing only while grounded and moving; shotgun stance follows
        // the equipped firearm; recoil and flinch are short one-shot kicks.
        let strafeTargetValue = state.grounded ? clamp(strafeTarget.isFinite ? strafeTarget : 0.0, min: -1.0, max: 1.0) : 0.0
        next.strafeDirection = approach(current.strafeDirection, strafeTargetValue, dt: dt, rate: M16AnimationCatalog.strafeRate)
        let strafeAmount: Float = abs(strafeTargetValue) > 0.05 && speed > 0.25 ? abs(strafeTargetValue) : 0.0
        next.strafeBlend = approach(current.strafeBlend, strafeAmount, dt: dt, rate: M16AnimationCatalog.strafeRate)
        let shotgunTarget: Float = (aimShotgun && gunHoldTarget > 0.5) ? 1.0 : 0.0
        next.shotgunAimBlend = approach(current.shotgunAimBlend, shotgunTarget, dt: dt, rate: 7.0)
        next.recoilTimer = recoilTriggered ? M16AnimationCatalog.recoilDuration : max(0.0, current.recoilTimer - dt)
        next.flinchTimer = flinchTriggered ? M16AnimationCatalog.flinchDuration : max(0.0, current.flinchTimer - dt)
        next.dodgeBlend = approach(current.dodgeBlend, 0.0, dt: dt, rate: 9.0)
        next.fleeBlend = approach(current.fleeBlend, 0.0, dt: dt, rate: 7.0)
        next.phoneCallBlend = approach(current.phoneCallBlend, 0.0, dt: dt, rate: 5.0)
        next.performerBlend = approach(current.performerBlend, 0.0, dt: dt, rate: 5.0)
        next.sitLeanBlend = approach(current.sitLeanBlend, 0.0, dt: dt, rate: 4.0)
        next.noticeBlend = approach(current.noticeBlend, 0.0, dt: dt, rate: 6.0)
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
        footstepScale: Float = 1.0,
        dodgeTarget: Float = 0.0,
        fleeTarget: Float = 0.0,
        phoneCallTarget: Float = 0.0,
        performerTarget: Float = 0.0,
        sitLeanTarget: Float = 0.0,
        flinchTriggered: Bool = false,
        noticeTarget: Float = 0.0
    ) -> CharacterAnimationState {
        let dt = min(max(deltaTime.isFinite ? deltaTime : 0.0, 0.0), 0.1)
        var next = current
        next.idleTime += dt
        let s = speed.isFinite ? max(speed, 0.0) : 0.0
        let moveTarget: Float = s > 0.18 ? 1.0 : 0.0
        let jogTarget: Float = ((hurry && s > 1.3) || s > 2.9) ? 1.0 : 0.0
        next.moveBlend = approach(current.moveBlend, moveTarget, dt: dt, rate: M20CrowdRules.idleToWalkRate)
        next.jogBlend = approach(current.jogBlend, jogTarget, dt: dt, rate: M20CrowdRules.walkToRunRate)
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
        next.turnLean = approach(current.turnLean, clamp(turnRate, min: -0.35, max: 0.35), dt: dt, rate: M20CrowdRules.panicTurnRate)
        next.strafeBlend = approach(current.strafeBlend, 0.0, dt: dt, rate: M16AnimationCatalog.strafeRate)
        next.strafeDirection = approach(current.strafeDirection, 0.0, dt: dt, rate: M16AnimationCatalog.strafeRate)
        next.shotgunAimBlend = approach(current.shotgunAimBlend, 0.0, dt: dt, rate: 7.0)
        next.recoilTimer = max(0.0, current.recoilTimer - dt)
        next.flinchTimer = flinchTriggered ? M16AnimationCatalog.flinchDuration : max(0.0, current.flinchTimer - dt)
        next.dodgeBlend = approach(current.dodgeBlend, clamp01(dodgeTarget), dt: dt, rate: M20CrowdRules.avoidRate)
        next.fleeBlend = approach(current.fleeBlend, clamp01(fleeTarget), dt: dt, rate: M20CrowdRules.panicTurnRate)
        next.phoneCallBlend = approach(current.phoneCallBlend, clamp01(phoneCallTarget), dt: dt, rate: 5.0)
        next.performerBlend = approach(current.performerBlend, clamp01(performerTarget), dt: dt, rate: 5.0)
        next.sitLeanBlend = approach(current.sitLeanBlend, clamp01(sitLeanTarget), dt: dt, rate: 4.0)
        next.noticeBlend = approach(current.noticeBlend, clamp01(noticeTarget), dt: dt, rate: M20CrowdRules.noticeRate)
        // M28: every crowd pedestrian keeps a stable idle profile seed so a
        // standing row has different arm bends, wrist relax and foot placement.
        if !next.m28IdleSeed.isFinite || next.m28IdleWeight < 0.001 {
            next.m28IdleSeed = (current.idleTime * 0.73 + next.phase * 1.31 + Float(current.phoneBlend) * 0.0).truncatingRemainder(dividingBy: 7.0) + 0.17
            next.m27IdleSeed = next.m28IdleSeed
            next.m28IdleWeight = 1.0
            next.m27IdleWeight = 1.0
        }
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

    /// M20 local bone scale for per-person body and limb proportions.
    private static func localScale(_ x: Float, _ y: Float, _ z: Float) -> simd_float4x4 {
        simd_float4x4(columns: (
            SIMD4<Float>(x, 0, 0, 0),
            SIMD4<Float>(0, y, 0, 0),
            SIMD4<Float>(0, 0, z, 0),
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
        footGroundOffsets: SIMD2<Float> = SIMD2<Float>(0.0, 0.0),
        profile: M20BodyProfile = M20BodyProfile()
    ) -> CharacterPoseResult {
        let safePos = SIMD3<Float>(
            basePosition.x.isFinite ? basePosition.x : 0.0,
            basePosition.y.isFinite ? basePosition.y : 0.0,
            basePosition.z.isFinite ? basePosition.z : 0.0
        )
        let safeYaw = yaw.isFinite ? yaw : 0.0
        let safeScale: Float = (scale.isFinite && scale > 0.1) ? min(max(scale, 0.6), 1.4) : 1.0
        let bp = M20CrowdRules.sanitizedBodyProfile(profile)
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
        // M16 reaction and ambient pose weights.
        let strafe = clamp01(animation.strafeBlend) * (1.0 - enter) * (1.0 - sit) * (1.0 - 0.7 * fall)
        let strafeDir = clamp(animation.strafeDirection, min: -1.0, max: 1.0)
        let shotgun = clamp01(animation.shotgunAimBlend) * gun
        let recoil = M16PoseRules.recoilKick(timer: animation.recoilTimer) * (1.0 - enter) * (1.0 - sit)
        let flinch = M16PoseRules.flinchKick(timer: animation.flinchTimer) * (1.0 - enter) * (1.0 - 0.5 * sit)
        let dodge = clamp01(animation.dodgeBlend) * (1.0 - enter) * (1.0 - sit)
        let flee = clamp01(animation.fleeBlend) * (1.0 - enter) * (1.0 - sit)
        let phoneCall = clamp01(animation.phoneCallBlend) * (1.0 - enter) * (1.0 - 0.5 * sit)
        let performer = clamp01(animation.performerBlend) * (1.0 - enter) * (1.0 - sit)
        let notice = clamp01(animation.noticeBlend) * (1.0 - enter) * (1.0 - sit)
        let sitLean = clamp01(animation.sitLeanBlend) * sit
        // M27: natural standing pose for idle pedestrians. Only applies while
        // grounded and not moving, sitting, entering a car or falling.
        let m27Idle = clamp01(animation.m27IdleWeight) * (1.0 - move) * (1.0 - enter) * (1.0 - sit) * (1.0 - fall) * (1.0 - air)
        let m27Seed = animation.m27IdleSeed.isFinite ? animation.m27IdleSeed : 0.0
        let m27Stance = sinf(m27Seed * 1.93 + 0.4)
        let m27WeightSide = cosf(m27Seed * 2.31 + 0.7)
        let m27ArmAsym = sinf(m27Seed * 3.17 + 1.2)
        // M28: per-NPC idle profile on top of the M27 stance.
        let m28Idle = clamp01(animation.m28IdleWeight) * (1.0 - move) * (1.0 - enter) * (1.0 - sit) * (1.0 - fall) * (1.0 - air)
        let m28Seed = animation.m28IdleSeed.isFinite ? animation.m28IdleSeed : 0.0
        let m28Profile = M28IdleRules.profile(seed: m28Seed)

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
        // M16 idle life: slow weight shifts and looking around while standing.
        let idleLook = sinf(idleTime * 0.41) * sinf(idleTime * 0.17 + 0.6) * idleW
        let idleSway = sinf(idleTime * 0.23) * idleW
        headYaw += M16AnimationCatalog.idleLookAmplitude * idleLook
        headPitch += 0.025 * sinf(idleTime * 0.29) * idleW
        hipShiftX += M16AnimationCatalog.idleWeightShiftAmplitude * idleSway
        hipsOffsetY += 0.004 * sinf(idleTime * 0.71) * idleW
        torsoRoll += 0.012 * idleSway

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
        // M27 relaxed stance: one foot forward, soft knees and a weight shift
        // onto one hip. Seeded per NPC so rows do not stand in the same pose.
        thighForwardL += 0.070 * m27Idle * m27Stance
        thighForwardR -= 0.060 * m27Idle * m27Stance
        kneeBendL += 0.055 * m27Idle * max(0.0, m27Stance)
        kneeBendR += 0.055 * m27Idle * max(0.0, -m27Stance)
        hipShiftX += 0.026 * m27Idle * m27WeightSide
        hipsRoll += 0.026 * m27Idle * m27WeightSide
        torsoRoll -= 0.020 * m27Idle * m27WeightSide
        torsoYaw += 0.035 * m27Idle * sinf(m27Seed * 1.37 + 0.5)
        headYaw += 0.10 * m27Idle * sinf(m27Seed * 2.07 + 0.9)
        headPitch += 0.025 * m27Idle * sinf(m27Seed * 1.57 + 0.2)
        // M28 varied natural idle: one foot forward, bent knees, hip shift,
        // torso turn and a relaxed head turn per NPC.
        thighForwardL += m28Profile.footForwardL * m28Idle
        thighForwardR += m28Profile.footForwardR * m28Idle
        kneeBendL += m28Profile.kneeBendL * m28Idle
        kneeBendR += m28Profile.kneeBendR * m28Idle
        hipShiftX += m28Profile.hipShift * m28Idle
        hipsRoll += m28Profile.hipRoll * m28Idle
        torsoRoll -= 0.55 * m28Profile.hipRoll * m28Idle
        torsoYaw += m28Profile.torsoYaw * m28Idle
        headYaw += m28Profile.headYaw * m28Idle
        headPitch += m28Profile.headPitch * m28Idle
        headRoll += m28Profile.headRoll * m28Idle
        let toeL = -0.22 * liftL + 0.16 * max(0.0, -cosf(phase)) * move
        let toeR = -0.22 * liftR + 0.16 * max(0.0, cosf(phase)) * move

        // Arms swing opposite the legs.
        // M27: arms hang closer to the body with a relaxed elbow bend instead
        // of the old straight A-pose, with a small seeded asymmetry.
        let armBase = 0.055 * breathWeight + 0.045 * m27Idle * m27ArmAsym
        var armForwardL = armBase - armSwing * cosf(phase) + m28Profile.armForwardL * m28Idle
        var armForwardR = armBase + armSwing * cosf(phase) + m28Profile.armForwardR * m28Idle
        // M36: relaxed elbows carry a readable bend at idle.
        let m27ElbowBase = 0.30 + 0.115 * m27Idle
        let m36ArmSway = sinf(idleTime * 0.37) * idleW
        var elbowBendL = m27ElbowBase + 0.025 * breath * breathWeight + elbowLift * (0.90 + 0.10 * sinf(phase)) + 0.06 * m27Idle * m27ArmAsym + m28Profile.elbowBendL * m28Idle + 0.026 * m36ArmSway
        var elbowBendR = m27ElbowBase + 0.025 * breath * breathWeight + elbowLift * (0.90 - 0.10 * sinf(phase)) - 0.06 * m27Idle * m27ArmAsym + m28Profile.elbowBendR * m28Idle - 0.026 * sinf(idleTime * 0.37 + 0.4) * idleW
        var armOut = mix(0.105, 0.075, clamp01(jog * 0.6 + sprint * 0.4))
        armOut = mix(armOut, 0.062, m27Idle)
        armOut = mix(armOut, m28Profile.armOut, m28Idle)
        armOut = mix(armOut, 0.055, clamp01(animation.phoneBlend) * 0.8)
        armOut += 0.018 * sinf(idleTime * 0.41 + 0.6) * idleW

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
            headPitch += 0.10 * phonePose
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
        // M16 seated lean: lean forward or back on a bench or beach chair.
        if sitLean > 0.0001 {
            torsoPitch = mix(torsoPitch, 0.10 + 0.24 * sitLean, sitLean)
            torsoRoll += 0.07 * sitLean * sinf(idleTime * 0.5)
            headPitch -= 0.06 * sitLean
            armForwardL = mix(armForwardL, 0.05, sitLean * 0.6)
            elbowBendL = mix(elbowBendL, 0.82, sitLean * 0.6)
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
        // M14 gun-holding pose with M16 pistol and shotgun stances.
        if gun > 0.0001 {
            let g = gun
            let sgBlend: Float = g > 0.0001 ? min(max(shotgun / g, 0.0), 1.0) : 0.0
            let aim = M16AimRules.stance(shotgunBlend: sgBlend, crouchBlend: 0.0)
            torsoYaw = mix(torsoYaw, aim.torsoYaw, g)
            armForwardL = mix(armForwardL, aim.armForwardLeft, g)
            armForwardR = mix(armForwardR, aim.armForwardRight, g)
            elbowBendL = mix(elbowBendL, aim.elbowLeft, g)
            elbowBendR = mix(elbowBendR, aim.elbowRight, g)
            armOut = mix(armOut, 0.18, g)
            headPitch = mix(headPitch, -0.04, g)
            hipsOffsetY -= aim.hipDrop * g * 0.75
            legOutExtra += aim.stanceWidth * g
            thighForwardL += 0.08 * shotgun
            thighForwardR += 0.05 * shotgun
            kneeBendL += 0.10 * shotgun
            kneeBendR += 0.10 * shotgun
        }
        // M16 pistol or shotgun recoil reaction: short kick back through the arms.
        if recoil > 0.0001 {
            let r = recoil
            torsoPitch -= 0.10 * r * (0.4 + 0.6 * gun)
            headPitch += 0.045 * r
            armForwardL = mix(armForwardL, armForwardL - 0.12, r)
            armForwardR = mix(armForwardR, armForwardR - 0.16, r)
            elbowBendL = mix(elbowBendL, elbowBendL - 0.08, r)
            elbowBendR = mix(elbowBendR, elbowBendR - 0.10, r)
            hipsOffsetY += 0.008 * r
        }
        // M16 hit flinch: torso and head jerk sideways and knees soften.
        if flinch > 0.0001 {
            let f = flinch
            torsoPitch += 0.10 * f
            torsoRoll += 0.16 * f
            headRoll += 0.14 * f
            torsoYaw += 0.08 * f
            hipsOffsetY -= 0.035 * f
            thighForwardL += 0.12 * f
            thighForwardR += 0.12 * f
            kneeBendL += 0.20 * f
            kneeBendR += 0.20 * f
            armForwardL -= 0.10 * f
            armForwardR -= 0.08 * f
            elbowBendL += 0.18 * f
            elbowBendR += 0.16 * f
        }
        // M16 strafe: lead leg reaches sideways, torso and arms counterbalance.
        if strafe > 0.0001 {
            let sWeight = strafe
            let leadLeft = (1.0 - strafeDir) * 0.5 * sWeight
            let leadRight = (1.0 + strafeDir) * 0.5 * sWeight
            legOutExtra += 0.10 * sWeight
            hipsRoll += 0.06 * strafeDir * sWeight
            torsoRoll -= 0.05 * strafeDir * sWeight
            torsoYaw += 0.10 * strafeDir * sWeight
            armOut += 0.13 * sWeight
            thighForwardL += 0.10 * leadLeft + 0.03 * leadRight
            thighForwardR += 0.10 * leadRight + 0.03 * leadLeft
            kneeBendL += 0.16 * leadLeft + 0.06 * leadRight
            kneeBendR += 0.16 * leadRight + 0.06 * leadLeft
        }
        // M16 phone call: right hand at the ear with a slight head tilt.
        if phoneCall > 0.0001 {
            let pc = phoneCall
            armForwardR = mix(armForwardR, 1.10, pc)
            elbowBendR = mix(elbowBendR, 2.20, pc)
            armOut = mix(armOut, 0.02, pc)
            headRoll += 0.10 * pc
            headYaw += 0.05 * pc
        }
        // M16 street performer: strumming and waving arms with a sway.
        if performer > 0.0001 {
            let pf = performer
            let strum = sinf(idleTime * 5.2)
            armForwardL = mix(armForwardL, 0.95 + 0.12 * strum, pf)
            elbowBendL = mix(elbowBendL, 1.55 + 0.25 * strum, pf)
            armForwardR = mix(armForwardR, 0.80 - 0.10 * strum, pf)
            elbowBendR = mix(elbowBendR, 1.35 - 0.20 * strum, pf)
            torsoYaw += 0.10 * strum * pf
            hipsRoll += 0.05 * strum * pf
            headPitch += 0.06 * sinf(idleTime * 2.6) * pf
        }
        // M16 dodging a fight or fleeing gunfire.
        if dodge > 0.0001 {
            let d = dodge
            torsoRoll += 0.22 * d
            hipsOffsetY -= 0.08 * d
            thighForwardL += 0.20 * d
            thighForwardR += 0.16 * d
            kneeBendL += 0.30 * d
            kneeBendR += 0.24 * d
            armForwardL = mix(armForwardL, 0.55, d)
            armForwardR = mix(armForwardR, 0.42, d)
            elbowBendL = mix(elbowBendL, 1.15, d)
            elbowBendR = mix(elbowBendR, 1.05, d)
            armOut += 0.14 * d
        }
        if flee > 0.0001 {
            let fl = flee
            torsoPitch += 0.12 * fl
            headYaw += 0.22 * fl
            armOut += 0.08 * fl
        }
        // M20 noticing a car or threat: a small torso lean and head turn
        // before the full avoid or flee pose takes over.
        if notice > 0.0001 {
            let n = notice
            torsoPitch += 0.05 * n
            torsoRoll += 0.05 * n
            headYaw += 0.10 * n
            headPitch -= 0.04 * n
            armOut += 0.06 * n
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
        func armParts(side: Float, forward: Float, elbow: Float, wrist: Float) -> (upper: simd_float4x4, lower: simd_float4x4, hand: simd_float4x4) {
            let shoulder = torso * translation(side * 0.205 * bp.shoulder, 0.41, 0.0)
            let upper = shoulder * rotZ(side * armOut) * rotX(-forward) * rotY(side * 0.05)
            let lower = upper * translation(0.0, -0.285, 0.0) * rotX(-elbow)
            let hand = lower * translation(0.0, -0.255, 0.0) * rotX(-(0.10 + wrist))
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
            let hipJoint = hips * translation(side * 0.095 * bp.hip, -0.02, 0.0)
            let legOut = side * legOutExtra + (-hipShiftX / 0.9)
            let upper = hipJoint * rotZ(legOut) * rotX(-thighAdj)
            let lower = upper * translation(0.0, -0.45 * bp.legLength, 0.0) * rotX(kneeAdj)
            let footRotation = toe - (hipsPitch - thighAdj + kneeAdj)
            let foot = lower * translation(0.0, -0.45 * bp.legLength, 0.0) * rotX(footRotation)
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

        let wristL = m28Profile.wristBendL * m28Idle
        let wristR = m28Profile.wristBendR * m28Idle
        let armL = armParts(side: 1.0, forward: armForwardL, elbow: elbowBendL, wrist: wristL)
        let armR = armParts(side: -1.0, forward: armForwardR, elbow: elbowBendR, wrist: wristR)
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

        // M20 body profile: scale each bone in its own local space so limb
        // thickness, torso width and leg length vary without moving joints.
        let armScale = localScale(bp.armThickness, 1.0, bp.armThickness)
        let legScale = localScale(bp.legThickness, bp.legLength, bp.legThickness)
        let parts: [CharacterPartInstance] = [
            CharacterPartInstance(prototype: CityProto.charHips, transform: root * hips * localScale(bp.hip, 1.0, bp.torsoDepth)),
            CharacterPartInstance(prototype: CityProto.charTorso, transform: root * torso * localScale(bp.shoulder, 1.0, bp.torsoDepth)),
            CharacterPartInstance(prototype: CityProto.charNeck, transform: root * neck * localScale(bp.head, 1.0, bp.head)),
            CharacterPartInstance(prototype: CityProto.charHead, transform: root * head * localScale(bp.head, bp.head, bp.head)),
            CharacterPartInstance(prototype: CityProto.charUpperArm, transform: root * armL.upper * armScale),
            CharacterPartInstance(prototype: CityProto.charLowerArm, transform: root * armL.lower * armScale),
            CharacterPartInstance(prototype: CityProto.charHand, transform: root * armL.hand * armScale),
            CharacterPartInstance(prototype: CityProto.charUpperArm, transform: root * armR.upper * armScale),
            CharacterPartInstance(prototype: CityProto.charLowerArm, transform: root * armR.lower * armScale),
            CharacterPartInstance(prototype: CityProto.charHand, transform: root * armR.hand * armScale),
            CharacterPartInstance(prototype: CityProto.charUpperLeg, transform: root * legL.upper * legScale),
            CharacterPartInstance(prototype: CityProto.charLowerLeg, transform: root * legL.lower * legScale),
            CharacterPartInstance(prototype: CityProto.charFoot, transform: root * legL.foot),
            CharacterPartInstance(prototype: CityProto.charUpperLeg, transform: root * legR.upper * legScale),
            CharacterPartInstance(prototype: CityProto.charLowerLeg, transform: root * legR.lower * legScale),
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
