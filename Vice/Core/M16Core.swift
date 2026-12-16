import Foundation
import simd

// M16: animation variety, car effects, ambient street life and performance
// guard. Pure value types so the headless self-test can check every pose rule,
// effect cap, ambient placement and texture budget on any machine.

enum M16Version {
    static let marketing = "1.6.0"
    static let build = 18
    static let label = "VICE 1.6.0 · M16"
    static let settingsLabel = "VICE 1.6.0 · BUILD 18"
    static let tag = "v1.6.0"
    static let ipaName = "Vice_v1.6.0.ipa"
}

// MARK: - Character animation catalog

enum M16AnimClip: String, CaseIterable {
    case idleWeightShift
    case idleLookAround
    case walk
    case jog
    case sprint
    case strafeLeft
    case strafeRight
    case aimPistol
    case aimShotgun
    case recoil
    case hitFlinch
    case fall
    case getUp
    case sit
    case lean
    case crouch
    case phoneCall
    case phoneIdle
    case performer

    var loops: Bool {
        switch self {
        case .recoil, .hitFlinch, .fall, .getUp:
            return false
        default:
            return true
        }
    }

    var duration: Float {
        switch self {
        case .idleWeightShift: return 4.6
        case .idleLookAround: return 5.2
        case .walk: return 1.08
        case .jog: return 0.78
        case .sprint: return 0.62
        case .strafeLeft, .strafeRight: return 0.86
        case .aimPistol: return 1.6
        case .aimShotgun: return 1.9
        case .recoil: return 0.22
        case .hitFlinch: return 0.32
        case .fall: return 0.55
        case .getUp: return 0.72
        case .sit: return 5.0
        case .lean: return 4.0
        case .crouch: return 1.8
        case .phoneCall: return 3.4
        case .phoneIdle: return 2.4
        case .performer: return 2.8
        }
    }

    var joints: [M9Joint] {
        switch self {
        case .idleWeightShift:
            return [.hips, .torso, .head, .upperLegL, .upperLegR]
        case .idleLookAround:
            return [.hips, .torso, .neck, .head]
        case .walk, .jog, .sprint, .strafeLeft, .strafeRight:
            return [.hips, .torso, .head, .upperArmL, .lowerArmL, .upperArmR, .lowerArmR, .upperLegL, .lowerLegL, .footL, .upperLegR, .lowerLegR, .footR]
        case .aimPistol, .aimShotgun:
            return [.hips, .torso, .neck, .head, .upperArmL, .lowerArmL, .handL, .upperArmR, .lowerArmR, .handR, .upperLegL, .upperLegR]
        case .recoil:
            return [.hips, .torso, .neck, .head, .upperArmL, .lowerArmL, .upperArmR, .lowerArmR]
        case .hitFlinch:
            return [.hips, .torso, .head, .upperArmL, .upperArmR]
        case .fall, .getUp:
            return [.hips, .torso, .head, .upperArmL, .upperArmR, .upperLegL, .lowerLegL, .upperLegR, .lowerLegR]
        case .sit, .lean:
            return [.hips, .torso, .head, .upperArmL, .upperArmR, .upperLegL, .lowerLegL, .upperLegR, .lowerLegR]
        case .crouch:
            return [.hips, .torso, .head, .upperLegL, .lowerLegL, .upperLegR, .lowerLegR]
        case .phoneCall, .phoneIdle:
            return [.torso, .neck, .head, .upperArmR, .lowerArmR, .handR]
        case .performer:
            return [.hips, .torso, .head, .upperArmL, .lowerArmL, .upperArmR, .lowerArmR]
        }
    }
}

struct M16AnimClipInfo: Equatable {
    let clip: M16AnimClip
    let duration: Float
    let loops: Bool
    let joints: [M9Joint]
}

enum M16AnimationCatalog {
    static let clips: [M16AnimClipInfo] = M16AnimClip.allCases.map { clip in
        M16AnimClipInfo(clip: clip, duration: clip.duration, loops: clip.loops, joints: clip.joints)
    }

    static func info(for clip: M16AnimClip) -> M16AnimClipInfo? {
        clips.first { $0.clip == clip }
    }

    /// The rig keeps the M9 16-joint skeleton and per-style mesh budget.
    static let maxJoints: Int = M9Joint.allCases.count
    static let maxParts: Int = 16
    static let maxVerticesPerStyle: Int = M9PrototypeBudget.maxSkinnedVerticesPerStyle
    static let maxIndicesPerStyle: Int = M9PrototypeBudget.maxSkinnedIndicesPerStyle
    static let maxSkinnedInstances: Int = M9PrototypeBudget.maxSkinnedInstances
    static let recoilDuration: Float = 0.22
    static let flinchDuration: Float = 0.32
    static let blendRate: Float = 9.0
    static let strafeRate: Float = 8.0
    static let maxStrafeBlend: Float = 1.0
    static let idleLookAmplitude: Float = 0.22
    static let idleWeightShiftAmplitude: Float = 0.018

    static func coversAllRequestedStates() -> Bool {
        clips.count == M16AnimClip.allCases.count
            && clips.allSatisfy { info in
                info.duration > 0.1 && info.duration <= 6.0
                    && !info.joints.isEmpty
                    && info.joints.allSatisfy { M9Joint.allCases.contains($0) }
                    && info.joints.count <= maxJoints
            }
            && maxJoints == maxParts
    }
}

// MARK: - Pose and reaction rules

enum M16PoseRules {
    /// Signed strafe target in -1 (left) ... +1 (right) from world velocity.
    static func strafeTarget(velocityX: Float, velocityZ: Float, yaw: Float, speed: Float) -> Float {
        let vx = velocityX.isFinite ? velocityX : 0.0
        let vz = velocityZ.isFinite ? velocityZ : 0.0
        let y = yaw.isFinite ? yaw : 0.0
        let s = speed.isFinite ? max(speed, 0.0) : 0.0
        guard s > 0.25 else { return 0.0 }
        // World right vector for a rig whose local +Z is forward and +X is left.
        let rightX = -cosf(y)
        let rightZ = sinf(y)
        let lateral = vx * rightX + vz * rightZ
        let norm = min(max(lateral / max(s, 0.5), -1.0), 1.0)
        return norm
    }

    static func recoilKick(timer: Float) -> Float {
        let d = M16AnimationCatalog.recoilDuration
        guard timer.isFinite, timer > 0.0, timer < d else { return 0.0 }
        return sinf((timer / d) * Float.pi)
    }

    static func flinchKick(timer: Float) -> Float {
        let d = M16AnimationCatalog.flinchDuration
        guard timer.isFinite, timer > 0.0, timer < d else { return 0.0 }
        return sinf((timer / d) * Float.pi)
    }

    static func stepBlend(current: Float, target: Float, deltaTime: Float, rate: Float) -> Float {
        let c = current.isFinite ? current : 0.0
        let t = target.isFinite ? target : 0.0
        let dt = deltaTime.isFinite ? min(max(deltaTime, 0.0), 0.1) : 0.0
        let step = max(rate, 0.0) * dt
        let delta = t - c
        if abs(delta) <= step { return t }
        return c + (delta > 0.0 ? step : -step)
    }
}

struct M16AimPose: Equatable {
    let armForwardLeft: Float
    let armForwardRight: Float
    let elbowLeft: Float
    let elbowRight: Float
    let torsoYaw: Float
    let hipDrop: Float
    let stanceWidth: Float
}

enum M16AimRules {
    static func stance(shotgunBlend: Float, crouchBlend: Float) -> M16AimPose {
        let sg = shotgunBlend.isFinite ? min(max(shotgunBlend, 0.0), 1.0) : 0.0
        let cr = crouchBlend.isFinite ? min(max(crouchBlend, 0.0), 1.0) : 0.0
        return M16AimPose(
            armForwardLeft: 0.78 + 0.10 * sg,
            armForwardRight: 0.88 + 0.12 * sg,
            elbowLeft: 1.02 + 0.12 * sg,
            elbowRight: 1.18 + 0.06 * sg,
            torsoYaw: -0.10 - 0.14 * sg,
            hipDrop: 0.04 * sg + 0.20 * cr,
            stanceWidth: 0.07 * sg + 0.03 * cr
        )
    }
}

enum M16PedestrianReaction: String, CaseIterable {
    case stepBackFromCar
    case lookAtPlayer
    case dodgeFight
    case fleeGunfire
    case sitOnBench
    case leanOnRail
    case sunbathe
    case phoneCall
    case streetPerform
}

enum M16CrowdRules {
    static let carDangerRadius: Float = 5.2
    static let stepBackSpeed: Float = 2.4
    static let stepBackDuration: Float = 0.55
    static let lookRadius: Float = 8.0
    static let lookYawLimit: Float = 0.85
    static let lookPitchLimit: Float = 0.32
    static let fightDodgeRadius: Float = 3.4
    static let dodgeSpeed: Float = 2.2
    static let dodgeDuration: Float = 0.70
    static let gunFleeRadius: Float = 18.0
    static let fleeHurryTime: Float = 2.0
    static let maxReactionRadius: Float = 24.0

    static func shouldStepBack(carSpeed: Float, distance: Float) -> Bool {
        let s = carSpeed.isFinite ? abs(carSpeed) : 0.0
        let d = distance.isFinite ? max(distance, 0.0) : Float.greatestFiniteMagnitude
        return (s > 0.5 || d < 2.2) && d < carDangerRadius
    }

    /// Head yaw offset in radians toward a point, clamped to the neck limit.
    static func lookYaw(toX: Float, toZ: Float, yaw: Float) -> Float {
        let dx = toX.isFinite ? toX : 0.0
        let dz = toZ.isFinite ? toZ : 0.0
        guard dx * dx + dz * dz > 0.0001 else { return 0.0 }
        let desired = atan2f(dx, dz)
        let delta = atan2f(sinf(desired - yaw), cosf(desired - yaw))
        return min(max(delta, -lookYawLimit), lookYawLimit)
    }

    /// Relative player offset converted into the pedestrian's local frame.
    static func localOffset(player: SIMD2<Float>, ped: SIMD2<Float>, yaw: Float) -> SIMD2<Float> {
        let dx = (player.x - ped.x).isFinite ? player.x - ped.x : 0.0
        let dz = (player.y - ped.y).isFinite ? player.y - ped.y : 0.0
        let c = cosf(yaw.isFinite ? yaw : 0.0)
        let s = sinf(yaw.isFinite ? yaw : 0.0)
        // Local +Z forward, local +X left.
        let forward = dx * s + dz * c
        let left = dx * c - dz * s
        return SIMD2<Float>(left, forward)
    }

    static func shouldDodgeFight(playerDistance: Float, fightActive: Bool) -> Bool {
        guard fightActive else { return false }
        let d = playerDistance.isFinite ? max(playerDistance, 0.0) : Float.greatestFiniteMagnitude
        return d <= fightDodgeRadius
    }

    static func shouldFleeGunfire(playerDistance: Float, gunDrawn: Bool) -> Bool {
        guard gunDrawn else { return false }
        let d = playerDistance.isFinite ? max(playerDistance, 0.0) : Float.greatestFiniteMagnitude
        return d <= gunFleeRadius
    }
}

// MARK: - Car effects

enum M16TurnIndicator: String, CaseIterable, Equatable {
    case none
    case left
    case right
}

struct M16ExhaustPuff: Equatable {
    let active: Bool
    let scale: Float
    let rise: Float
}

enum M16CarEffects {
    static let maxExhaustPuffsPerFrame: Int = 6
    static let maxDoorAnimations: Int = 2
    static let maxIndicatorLamps: Int = 4
    static let maxActiveEffectsPerCar: Int = 6
    static let exhaustCycleSeconds: Float = 2.8
    static let exhaustPuffSeconds: Float = 1.20
    static let exhaustThrottleSeconds: Float = 0.85
    static let doorOpenDegrees: Float = 60.0
    static let maxSteerAngle: Float = 0.75
    static let maxBodyRoll: Float = 0.16
    static let maxBodyPitch: Float = 0.16
    static let maxIdleShake: Float = 0.006
    static let idleShakeFrequency: Float = 42.0

    static func wheelSteerAngle(steering: Float) -> Float {
        let s = steering.isFinite ? steering : 0.0
        return min(max(s, -maxSteerAngle), maxSteerAngle)
    }

    static func wheelSpinDelta(speed: Float, radius: Float, deltaTime: Float) -> Float {
        let v = speed.isFinite ? speed : 0.0
        let r = radius.isFinite ? max(radius, 0.1) : 0.34
        let dt = deltaTime.isFinite ? max(deltaTime, 0.0) : 0.0
        return v / r * dt
    }

    static func bodyRollTarget(lateralAccel: Float, rollGain: Float) -> Float {
        let a = lateralAccel.isFinite ? min(max(lateralAccel, -35.0), 35.0) : 0.0
        let g = rollGain.isFinite ? max(rollGain, 0.0) : 0.0
        return min(max(a * g, -maxBodyRoll), maxBodyRoll)
    }

    static func bodyPitchTarget(longAccel: Float, pitchGain: Float) -> Float {
        let a = longAccel.isFinite ? min(max(longAccel, -35.0), 35.0) : 0.0
        let g = pitchGain.isFinite ? max(pitchGain, 0.0) : 0.0
        return min(max(a * g, -maxBodyPitch), maxBodyPitch)
    }

    static func brakeLightOn(braking: Bool, speed: Float) -> Bool {
        if braking { return true }
        return speed.isFinite && speed < -0.25
    }

    static func reverseLightOn(gear: Int, speed: Float) -> Bool {
        gear < 0 || (speed.isFinite && speed < -0.25)
    }

    static func indicator(forSteering steering: Float, speed: Float) -> M16TurnIndicator {
        let s = steering.isFinite ? steering : 0.0
        let v = speed.isFinite ? abs(speed) : 0.0
        guard v > 0.3, abs(s) > 0.16 else { return .none }
        return s > 0.0 ? .right : .left
    }

    static func indicatorLit(indicator: M16TurnIndicator, time: Float) -> Bool {
        guard indicator != .none else { return false }
        let t = time.isFinite ? time : 0.0
        return sinf(t * 9.0) > 0.0
    }

    /// A short exhaust puff when the engine starts and a smaller one on throttle.
    static func exhaustPuff(engineTime: Float, throttle: Float, isDriven: Bool) -> M16ExhaustPuff {
        guard engineTime.isFinite, engineTime >= 0.0 else {
            return M16ExhaustPuff(active: false, scale: 0.0, rise: 0.0)
        }
        let t = engineTime
        let cycle = t.truncatingRemainder(dividingBy: exhaustCycleSeconds)
        let window: Float = isDriven ? exhaustPuffSeconds : exhaustThrottleSeconds
        let throttleValue = throttle.isFinite ? throttle : 0.0
        let active = cycle < window && (isDriven || throttleValue > 0.15)
        guard active else { return M16ExhaustPuff(active: false, scale: 0.0, rise: 0.0) }
        let u = min(max(cycle / window, 0.0), 1.0)
        let scale = 0.30 + 0.42 * u
        let rise = 0.10 + 0.55 * u
        return M16ExhaustPuff(active: true, scale: scale, rise: rise)
    }

    static func doorOpenAngle(openAmount: Float) -> Float {
        let t = openAmount.isFinite ? min(max(openAmount, 0.0), 1.0) : 0.0
        let eased = t * t * (3.0 - 2.0 * t)
        return eased * doorOpenDegrees * Float.pi / 180.0
    }

    /// Doors open through the first part of entering, then close.
    static func enterDoorAmount(progress: Float) -> Float {
        let p = progress.isFinite ? min(max(progress, 0.0), 1.0) : 0.0
        let open = min(p / 0.35, 1.0)
        let close = min(max((1.0 - p) / 0.35, 0.0), 1.0)
        return min(open, close)
    }

    static func exitDoorAmount(remaining: Float, total: Float = CharacterRig.enterCarDuration) -> Float {
        let t = total.isFinite ? max(total, 0.1) : 0.55
        let p = remaining.isFinite ? min(max(remaining / t, 0.0), 1.0) : 0.0
        return enterDoorAmount(progress: p)
    }

    /// Tiny vertical engine shiver at idle; zero once the car is moving.
    static func engineIdleShake(time: Float, rpm: Float, speed: Float) -> Float {
        let v = speed.isFinite ? abs(speed) : 0.0
        guard v < 0.8 else { return 0.0 }
        let t = time.isFinite ? time : 0.0
        let r = rpm.isFinite ? min(max(rpm, 500.0), 6500.0) : 850.0
        let load = min(max((r - 500.0) / 2200.0, 0.0), 1.0)
        let amp = 0.0014 + 0.0018 * load
        let idleWeight = max(0.0, 1.0 - v / 0.8)
        let raw = sinf(t * idleShakeFrequency) * amp * idleWeight
        return min(max(raw, -maxIdleShake), maxIdleShake)
    }

    static func activeEffectCount(braking: Bool, reversing: Bool, indicatorOn: Bool, doorOpen: Bool, exhaust: Bool) -> Int {
        var count = 0
        if braking { count += 1 }
        if reversing { count += 1 }
        if indicatorOn { count += 1 }
        if doorOpen { count += 1 }
        if exhaust { count += 1 }
        return min(max(count, 0), maxActiveEffectsPerCar)
    }
}

// MARK: - Ambient set pieces

enum M16SetPieceKind: String, CaseIterable, Equatable {
    case benchSeated
    case beachSpot
    case streetPerformer
}

struct M16SetPiece: Equatable {
    let kind: M16SetPieceKind
    let x: Float
    let z: Float
    let yaw: Float
    let style: Int
}

struct M16AmbientCaps: Equatable {
    let maxSetPieces: Int
    let maxSeated: Int
    let maxBeachSpots: Int
    let maxPerformers: Int
}

enum M16AmbientCatalog {
    static let maxSetPieces = 24
    static let maxSeated = 16
    static let maxBeachSpots = 8
    static let maxPerformers = 3
    static let minSpacing: Float = 2.0
    static let maxPerChunk = 8

    /// Deterministic set pieces along the beachfront near the start: four
    /// occupied benches, eight beach-chair sitters and two street performers.
    static let defaultPlacements: [M16SetPiece] = {
        var out: [M16SetPiece] = []
        let civilianCount = max(M9ArchetypeCatalog.civilianCount, 1)
        let centerA = CityPlan.chunkCenter(col: 3, row: 1).x
        let centerB = CityPlan.chunkCenter(col: 4, row: 1).x
        let centers: [Float] = [centerA, centerB]
        let benchOffsets: [Float] = [-57.0, -34.5]
        let beachOffsets: [Float] = [-48.0, -22.0, 10.0, 40.0]
        for (chunkIndex, cx) in centers.enumerated() {
            for (benchIndex, offset) in benchOffsets.enumerated() {
                out.append(M16SetPiece(
                    kind: .benchSeated,
                    x: cx + offset,
                    z: -482.35,
                    yaw: Float.pi,
                    style: (chunkIndex * 2 + benchIndex * 3) % civilianCount
                ))
            }
            for (spotIndex, offset) in beachOffsets.enumerated() {
                let ux = cx + offset
                let uz = -500.0 + Float(spotIndex % 3) * 2.2 - Float(spotIndex % 2) * 1.5
                out.append(M16SetPiece(
                    kind: .beachSpot,
                    x: ux + 1.3,
                    z: uz + 0.8,
                    yaw: 0.45 * Float(spotIndex % 3) - 0.2,
                    style: (chunkIndex * 2 + spotIndex + 1) % civilianCount
                ))
            }
        }
        out.append(M16SetPiece(kind: .streetPerformer, x: centerA - 42.0, z: -471.0, yaw: 0.50, style: 2 % civilianCount))
        out.append(M16SetPiece(kind: .streetPerformer, x: centerB + 20.0, z: -472.5, yaw: -0.40, style: 4 % civilianCount))
        return out
    }()

    static func caps(for quality: GraphicsQuality) -> M16AmbientCaps {
        switch quality.tier {
        case .low:
            return M16AmbientCaps(maxSetPieces: 6, maxSeated: 4, maxBeachSpots: 3, maxPerformers: 1)
        case .medium:
            return M16AmbientCaps(maxSetPieces: 10, maxSeated: 8, maxBeachSpots: 5, maxPerformers: 2)
        case .high:
            return M16AmbientCaps(maxSetPieces: maxSetPieces, maxSeated: maxSeated, maxBeachSpots: maxBeachSpots, maxPerformers: maxPerformers)
        }
    }

    static func count(of kind: M16SetPieceKind, in pieces: [M16SetPiece]) -> Int {
        pieces.filter { $0.kind == kind }.count
    }

    static func withinCaps(_ pieces: [M16SetPiece], quality: GraphicsQuality) -> Bool {
        let cap = caps(for: quality)
        return pieces.count <= cap.maxSetPieces
            && count(of: .benchSeated, in: pieces) + count(of: .beachSpot, in: pieces) <= cap.maxSeated
            && count(of: .beachSpot, in: pieces) <= cap.maxBeachSpots
            && count(of: .streetPerformer, in: pieces) <= cap.maxPerformers
    }

    /// Distance-sorted, per-tier capped set pieces around a focus point.
    static func visiblePlacements(
        near focus: SIMD2<Float>,
        range: Float,
        quality: GraphicsQuality,
        all: [M16SetPiece] = M16AmbientCatalog.defaultPlacements
    ) -> [M16SetPiece] {
        let fx = focus.x.isFinite ? focus.x : 0.0
        let fz = focus.y.isFinite ? focus.y : 0.0
        let r = range.isFinite ? max(range, 0.0) : 0.0
        let rSq = r * r
        let cap = caps(for: quality)
        let sorted = all.sorted { a, b in
            let da = (a.x - fx) * (a.x - fx) + (a.z - fz) * (a.z - fz)
            let db = (b.x - fx) * (b.x - fx) + (b.z - fz) * (b.z - fz)
            return da < db
        }
        var out: [M16SetPiece] = []
        var seated = 0
        var beach = 0
        var performers = 0
        for piece in sorted {
            guard out.count < cap.maxSetPieces else { break }
            let dx = piece.x - fx
            let dz = piece.z - fz
            guard dx * dx + dz * dz <= rSq else { continue }
            switch piece.kind {
            case .benchSeated:
                guard seated + beach < cap.maxSeated else { continue }
                seated += 1
            case .beachSpot:
                guard seated + beach < cap.maxSeated, beach < cap.maxBeachSpots else { continue }
                beach += 1
            case .streetPerformer:
                guard performers < cap.maxPerformers else { continue }
                performers += 1
            }
            out.append(piece)
        }
        return out
    }

    static func isValid(_ pieces: [M16SetPiece], quality: GraphicsQuality = .high) -> Bool {
        guard withinCaps(pieces, quality: quality) else { return false }
        var boundsOK = true
        var finiteOK = true
        var spacingOK = true
        for (index, piece) in pieces.enumerated() {
            if !piece.x.isFinite || !piece.z.isFinite || !piece.yaw.isFinite { finiteOK = false }
            if abs(piece.x) > CityPlan.worldLimit || piece.z < CityPlan.shoreMinZ || piece.z > CityPlan.worldLimit { boundsOK = false }
            if piece.style < 0 || piece.style >= M9ArchetypeCatalog.civilianCount { boundsOK = false }
            for other in pieces[(index + 1)...] {
                let dx = piece.x - other.x
                let dz = piece.z - other.z
                if dx * dx + dz * dz < minSpacing * minSpacing { spacingOK = false }
            }
        }
        return finiteOK && boundsOK && spacingOK
    }

    static func coversAllKinds(_ pieces: [M16SetPiece]) -> Bool {
        M16SetPieceKind.allCases.allSatisfy { kind in pieces.contains { $0.kind == kind } }
    }
}

// MARK: - District, parked cars and traffic life

enum M16District: String, CaseIterable, Equatable {
    case beach
    case downtown
    case residential
    case industrial

    var title: String {
        switch self {
        case .beach: return "BEACH"
        case .downtown: return "DOWNTOWN"
        case .residential: return "RESIDENTIAL"
        case .industrial: return "INDUSTRIAL"
        }
    }
}

enum M16TrafficLifeRules {
    static let maxQueueLength: Int = 5
    static let queueSpacing: Float = 4.6
    static let signalQueueGap: Float = 2.2
    static let stopLineDistance: Float = 4.5
    static let lightApproachLookahead: Float = 10.0
    static let maxParkedPerDistrictShare: Float = 0.75

    static func district(forX x: Float, z: Float) -> M16District {
        let px = x.isFinite ? x : 0.0
        let pz = z.isFinite ? z : 0.0
        if pz < -438.0 { return .beach }
        if abs(px) < 180.0 && abs(pz) < 180.0 { return .downtown }
        if pz > 220.0 || px < -200.0 { return .residential }
        return .industrial
    }

    static func parkedPool(for district: M16District) -> [CarKind] {
        switch district {
        case .beach:
            return [.coupe, .convertible, .pickup, .motorcycle, .buggy]
        case .downtown:
            return [.sedan, .taxi, .coupe, .muscle, .van]
        case .residential:
            return [.sedan, .pickup, .van, .coupe, .convertible]
        case .industrial:
            return [.pickup, .van, .pickup, .sedan, .buggy]
        }
    }

    /// District-themed parked car kind. The first promenade spot stays the
    /// coupe beside the player start.
    static func parkedKind(forX x: Float, z: Float, index: Int) -> CarKind {
        if index <= 0 { return .coupe }
        let district = M16TrafficLifeRules.district(forX: x, z: z)
        let pool = parkedPool(for: district)
        guard !pool.isEmpty else { return .sedan }
        let safeIndex = max(index, 0)
        return pool[safeIndex % pool.count]
    }

    static func shouldStopAtLight(signalRed: Bool, distanceToStopLine: Float, speed: Float) -> Bool {
        guard signalRed else { return false }
        let d = distanceToStopLine.isFinite ? distanceToStopLine : Float.greatestFiniteMagnitude
        let v = speed.isFinite ? max(speed, 0.0) : 0.0
        return d > -0.5 && d < lightApproachLookahead && v > 0.05
    }

    static func queueSpeed(gapAhead: Float, currentSpeed: Float) -> Float {
        let g = gapAhead.isFinite ? gapAhead : 0.0
        let v = currentSpeed.isFinite ? max(currentSpeed, 0.0) : 0.0
        let followed = M9TrafficRules.followSpeed(gap: g, currentSpeed: v, stopGap: signalQueueGap)
        return min(max(followed, 0.0), CarWorld.trafficSpeed)
    }

    static func queueSlot(index: Int) -> Float {
        let i = min(max(index, 0), maxQueueLength)
        return Float(i) * queueSpacing
    }

    static func queueFits(length: Float) -> Bool {
        let l = length.isFinite ? max(length, 0.0) : Float.greatestFiniteMagnitude
        return l <= Float(maxQueueLength) * queueSpacing + 0.001
    }

    static func maxDistrictShare(districtCount: Int, total: Int) -> Float {
        let t = max(total, 1)
        let d = max(districtCount, 0)
        return Float(d) / Float(t)
    }
}

// MARK: - Performance guard

struct M16EffectBudget: Equatable {
    let quality: GraphicsQuality
    let motionBlurScale: Float
    let bloomScale: Float
    let shakeScale: Float
    let maxAmbientSetPieces: Int
    let maxAnimatedCharacters: Int
    let maxCarEffects: Int
    let atlasDimension: Int
    let atlasBytes: Int
    let atlasCapBytes: Int
    let mipmaps: Bool
}

enum M16PerformanceGuard {
    static let mipmapsEnabled = true
    static let maxAppBytes = 1_000_000_000
    static let maxEffectPartsPerFrame = 64
    static let maxCarEffectInstancesPerFrame = 64

    static func motionBlurScale(for quality: GraphicsQuality) -> Float {
        switch quality.tier {
        case .low: return 0.35
        case .medium: return 0.70
        case .high: return 1.0
        }
    }

    static func bloomScale(for quality: GraphicsQuality) -> Float {
        switch quality.tier {
        case .low: return 0.55
        case .medium: return 0.80
        case .high: return 1.0
        }
    }

    static func shakeScale(for quality: GraphicsQuality) -> Float {
        switch quality.tier {
        case .low: return 0.45
        case .medium: return 0.75
        case .high: return 1.0
        }
    }

    static func maxAmbientSetPieces(for quality: GraphicsQuality) -> Int {
        M16AmbientCatalog.caps(for: quality).maxSetPieces
    }

    static func maxAnimatedCharacters(for quality: GraphicsQuality) -> Int {
        let base = quality.maxRenderedPedestrians + maxAmbientSetPieces(for: quality)
        return min(base, M9PrototypeBudget.maxSkinnedInstances)
    }

    static func maxCarEffects(for quality: GraphicsQuality) -> Int {
        switch quality.tier {
        case .low: return 10
        case .medium: return 18
        case .high: return 32
        }
    }

    static func motionBlurStrength(base: Float, speedNorm: Float, quality: GraphicsQuality, enabled: Bool) -> Float {
        guard enabled else { return 0.0 }
        let raw = M15LookRules.motionBlurStrength(base: base, speedNorm: speedNorm)
        return min(raw * motionBlurScale(for: quality), 0.85)
    }

    static func bloomIntensityScale(quality: GraphicsQuality, enabled: Bool) -> Float {
        enabled ? bloomScale(for: quality) : 0.0
    }

    static func shakeOffset(
        time: Float,
        speedNorm: Float,
        aiming: Bool,
        quality: GraphicsQuality,
        enabled: Bool
    ) -> SIMD2<Float> {
        guard enabled else { return SIMD2<Float>(0.0, 0.0) }
        let raw = M15LookRules.shakeOffset(time: time, speedNorm: speedNorm, aiming: aiming)
        return raw * shakeScale(for: quality)
    }

    static func atlasBytes(for quality: GraphicsQuality) -> Int {
        M15AssetCatalog.estimatedTextureBytes(for: quality)
    }

    static func atlasCapBytes(for quality: GraphicsQuality) -> Int {
        M15AssetCatalog.textureBudgetBytes(for: quality)
    }

    static func fitsAtlasBudget(_ quality: GraphicsQuality) -> Bool {
        let bytes = atlasBytes(for: quality)
        return bytes > 0 && bytes <= atlasCapBytes(for: quality) && bytes < maxAppBytes
    }

    static func allAtlasTiersWithinBudget() -> Bool {
        GraphicsQuality.allCases.allSatisfy { fitsAtlasBudget($0) }
    }

    static func usesSmallerAtlasOnLowAndMedium() -> Bool {
        let low = M15AssetCatalog.atlasDimension(for: .low)
        let medium = M15AssetCatalog.atlasDimension(for: .medium)
        let high = M15AssetCatalog.atlasDimension(for: .high)
        return low < medium && medium < high
    }

    static func budget(for quality: GraphicsQuality) -> M16EffectBudget {
        M16EffectBudget(
            quality: quality,
            motionBlurScale: motionBlurScale(for: quality),
            bloomScale: bloomScale(for: quality),
            shakeScale: shakeScale(for: quality),
            maxAmbientSetPieces: maxAmbientSetPieces(for: quality),
            maxAnimatedCharacters: maxAnimatedCharacters(for: quality),
            maxCarEffects: maxCarEffects(for: quality),
            atlasDimension: M15AssetCatalog.atlasDimension(for: quality),
            atlasBytes: atlasBytes(for: quality),
            atlasCapBytes: atlasCapBytes(for: quality),
            mipmaps: mipmapsEnabled
        )
    }
}
