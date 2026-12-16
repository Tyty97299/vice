import Foundation
import simd

// M20 Phase 2: realistic pedestrians and crowd behavior for v1.10.0.
// Pure rules so the self-test can drive every crowd state, motion trait,
// steering rule, body profile and cloth tint on any machine.

enum M20CrowdState: String, CaseIterable {
    case ambientStroll
    case idleStreetLife
    case notice
    case avoidDodge
    case panicFlee
    case hitStagger
}

struct M20MotionTraits: Equatable {
    var walkSpeed: Float
    var strideCadence: Float
    var turnRate: Float
    var reactionDelay: Float
    var boldness: Float

    static let neutral = M20MotionTraits(
        walkSpeed: 1.35, strideCadence: 1.0, turnRate: 7.5, reactionDelay: 0.18, boldness: 0.5
    )
}

enum M20CrowdRules {
    static let stateCount = M20CrowdState.allCases.count
    static let count = M20CrowdState.allCases.count
    static let avoidHold: Float = 0.90
    static let panicHold: Float = 2.00
    static let noticeLookLean: Float = 0.35
    static let idleLookAmplitude: Float = 0.36

    // Smooth pose blend rates. A full blend takes about 1 / rate seconds.
    static let idleToWalkRate: Float = 5.0
    static let walkToRunRate: Float = 3.2
    static let panicTurnRate: Float = 4.0
    static let avoidRate: Float = 5.0
    static let noticeRate: Float = 5.0

    /// Per-person motion traits from the person id. Coprime multipliers
    /// spread every value across the 48-person pool without a random source.
    static func traits(for id: Int) -> M20MotionTraits {
        let safe = id >= 0 ? id : -id
        let walk = 1.05 + Float((safe * 5 + 1) % 13) / 12.0 * 0.75
        let cadence = 0.85 + Float((safe * 7 + 2) % 17) / 16.0 * 0.35
        let turn = 6.0 + Float((safe * 11 + 4) % 19) / 18.0 * 3.0
        let delay = 0.06 + Float((safe * 13 + 5) % 23) / 22.0 * 0.24
        let bold = 0.20 + Float((safe * 17 + 7) % 29) / 28.0 * 0.75
        return M20MotionTraits(
            walkSpeed: walk, strideCadence: cadence, turnRate: turn,
            reactionDelay: delay, boldness: bold
        )
    }

    /// Reaction window before Notice becomes Avoid or Flee. Bold people react
    /// faster; the delay stays inside a safe bounded range.
    static func reactionWindow(traits: M20MotionTraits) -> Float {
        let delay = traits.reactionDelay.isFinite ? max(traits.reactionDelay, 0.0) : 0.18
        let bold = traits.boldness.isFinite ? min(max(traits.boldness, 0.0), 1.0) : 0.5
        return max(0.04, delay * (1.25 - 0.55 * bold))
    }

    /// Idle and street-life head look-around. Stays inside +/- the amplitude.
    static func idleLookYaw(time: Float, id: Int) -> Float {
        let t = time.isFinite ? time : 0.0
        let phase = Float(id) * 0.73
        let raw = 0.65 * sinf(t * 0.83 + phase) + 0.35 * sinf(t * 0.31 + phase * 1.7)
        return min(max(idleLookAmplitude * raw, -idleLookAmplitude), idleLookAmplitude)
    }

    /// Crowd state transition. Priority: seated, hit, panic flee, notice,
    /// avoid, then idle or stroll. Each state has a clear timer rule.
    static func nextState(
        current: M20CrowdState,
        stateTimer: Float,
        noticeTimer: Float,
        traits: M20MotionTraits,
        seated: Bool,
        hitKind: HitReactionKind,
        gunFlee: Bool,
        gunOther: Bool,
        carDanger: Bool,
        fightNear: Bool,
        holding: Bool,
        moving: Bool
    ) -> M20CrowdState {
        if seated { return .idleStreetLife }
        if hitKind != .none { return .hitStagger }
        if gunFlee { return .panicFlee }
        let threat = carDanger || fightNear
        if threat {
            if current == .panicFlee || current == .hitStagger {
                return current
            }
            if current == .notice {
                return noticeTimer < reactionWindow(traits: traits) ? .notice : .avoidDodge
            }
            if current == .avoidDodge { return .avoidDodge }
            return .notice
        }
        if current == .panicFlee && stateTimer < panicHold { return .panicFlee }
        if current == .avoidDodge && stateTimer < avoidHold { return .avoidDodge }
        if current == .notice && noticeTimer < reactionWindow(traits: traits) { return .notice }
        if gunOther { return .notice }
        if holding || !moving { return .idleStreetLife }
        return .ambientStroll
    }

    /// Safe number helper for tests and steering.
    static func isFinite(_ value: Float) -> Bool {
        value.isFinite
    }
}
