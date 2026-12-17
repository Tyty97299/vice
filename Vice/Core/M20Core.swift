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

// MARK: - Personal space, lane bounds, props and car avoidance

struct M20Prop: Equatable {
    let center: SIMD2<Float>
    let radius: Float
}

extension M20CrowdRules {
    static let personalRadius: Float = 0.58
    static let bodyRadius: Float = 0.32
    static let maxSeparationStep: Float = 0.12
    static let carBodyRadius: Float = 0.36

    /// Half of the overlap correction for person `a` against person `b`.
    /// Both people apply their half, so a pair separates by the full overlap.
    static func separationPush(
        a: SIMD2<Float>,
        b: SIMD2<Float>,
        radius: Float = personalRadius
    ) -> SIMD2<Float> {
        guard a.x.isFinite, a.y.isFinite, b.x.isFinite, b.y.isFinite,
              radius.isFinite, radius > 0.0 else { return SIMD2<Float>(0, 0) }
        let delta = a - b
        let dist = simd_length(delta)
        guard dist < radius else { return SIMD2<Float>(0, 0) }
        let dir: SIMD2<Float> = dist > 0.001 ? delta / dist : SIMD2<Float>(1, 0)
        return dir * ((radius - dist) * 0.5)
    }

    /// Push that moves `point` out of a circle around `center`.
    static func circlePush(
        point: SIMD2<Float>,
        center: SIMD2<Float>,
        minDistance: Float
    ) -> SIMD2<Float> {
        guard point.x.isFinite, point.y.isFinite, center.x.isFinite, center.y.isFinite,
              minDistance.isFinite, minDistance > 0.0 else { return SIMD2<Float>(0, 0) }
        let delta = point - center
        let dist = simd_length(delta)
        guard dist < minDistance else { return SIMD2<Float>(0, 0) }
        let dir: SIMD2<Float> = dist > 0.001 ? delta / dist : SIMD2<Float>(1, 0)
        return dir * (minDistance - dist)
    }

    static func propPush(
        position: SIMD2<Float>,
        obstacles: [M20Prop],
        pedRadius: Float = 0.32
    ) -> SIMD2<Float> {
        guard position.x.isFinite, position.y.isFinite else { return SIMD2<Float>(0, 0) }
        var push = SIMD2<Float>(0, 0)
        for obstacle in obstacles {
            push += circlePush(
                point: position, center: obstacle.center,
                minDistance: obstacle.radius + pedRadius
            )
        }
        return push
    }

    /// Lane half width for each role. Promenade lanes are tighter than city
    /// sidewalks; crosswalks keep a narrow strip.
    static func corridorHalfWidth(role: PedestrianRole, isPromenade: Bool) -> Float {
        switch role {
        case .crossing: return 1.10
        case .footPatrol: return 2.00
        case .busWaiter: return 1.50
        case .benchSitter: return 0.0
        case .stroller: return isPromenade ? 1.15 : 2.20
        }
    }

    static func nearestPointOnPath(
        point: SIMD2<Float>,
        path: [SIMD2<Float>]
    ) -> (point: SIMD2<Float>, distance: Float) {
        guard point.x.isFinite, point.y.isFinite, !path.isEmpty else { return (point, 0.0) }
        if path.count == 1 {
            return (path[0], simd_length(point - path[0]))
        }
        var best = path[0]
        var bestDistSq = Float.greatestFiniteMagnitude
        for index in 0..<(path.count - 1) {
            let a = path[index]
            let b = path[index + 1]
            let ab = b - a
            let lengthSq = simd_dot(ab, ab)
            let t: Float = lengthSq > 1.0e-6
                ? min(max(simd_dot(point - a, ab) / lengthSq, 0.0), 1.0)
                : 0.0
            let q = a + ab * t
            let delta = point - q
            let distSq = simd_dot(delta, delta)
            if distSq < bestDistSq {
                bestDistSq = distSq
                best = q
            }
        }
        return (best, sqrtf(max(bestDistSq, 0.0)))
    }

    static func distanceToPath(point: SIMD2<Float>, path: [SIMD2<Float>]) -> Float {
        nearestPointOnPath(point: point, path: path).distance
    }

    static func clampToCorridor(
        point: SIMD2<Float>,
        path: [SIMD2<Float>],
        maxLateral: Float
    ) -> SIMD2<Float> {
        guard point.x.isFinite, point.y.isFinite, maxLateral.isFinite,
              maxLateral > 0.0, !path.isEmpty else { return point }
        let nearest = nearestPointOnPath(point: point, path: path)
        guard nearest.distance > maxLateral, nearest.distance > 0.001 else { return point }
        let delta = point - nearest.point
        return nearest.point + delta / nearest.distance * maxLateral
    }

    /// Street furniture footprints for one chunk. Matches the props placed by
    /// CityPlan so walkers steer around benches, bins, hydrants, signs, bus
    /// stops and traffic lights.
    static func props(col: Int, row: Int) -> [M20Prop] {
        guard col >= 0, col < CityPlan.chunkCount, row >= 0, row < CityPlan.chunkCount else {
            return []
        }
        let center = CityPlan.chunkCenter(col: col, row: row)
        let cx = center.x
        let cz = center.y
        var out: [M20Prop] = []
        if row == 0 {
            for k in 0..<6 {
                out.append(M20Prop(
                    center: SIMD2<Float>(cx - 57.0 + Float(k) * 22.5, -482.6), radius: 0.85
                ))
            }
            for k in 0..<3 {
                out.append(M20Prop(
                    center: SIMD2<Float>(cx - 60.0 + Float(k) * 58.0, -482.2), radius: 0.36
                ))
            }
            for x in [Float(-38.0), Float(35.0)] {
                out.append(M20Prop(center: SIMD2<Float>(cx + x, -462.1), radius: 0.26))
            }
            for k in 0..<3 {
                out.append(M20Prop(
                    center: SIMD2<Float>(cx - 42.0 + Float(k) * 39.0, -462.6), radius: 0.24
                ))
            }
            for x in [Float(-43.0), Float(44.0)] {
                out.append(M20Prop(center: SIMD2<Float>(cx + x, -461.7), radius: 0.55))
            }
            for x in [Float(-69.0), Float(69.0)] {
                out.append(M20Prop(center: SIMD2<Float>(cx + x, -462.0), radius: 0.32))
            }
        } else {
            let benchSpots: [(Float, Float)] = [
                (-28.0, -66.0), (30.0, 66.0), (66.0, -18.0), (-66.0, 24.0)
            ]
            for spot in benchSpots {
                out.append(M20Prop(center: SIMD2<Float>(cx + spot.0, cz + spot.1), radius: 0.85))
            }
            let binSpots: [(Float, Float)] = [(-32.4, -65.6), (34.4, 65.6), (65.4, 31.0)]
            for spot in binSpots {
                out.append(M20Prop(center: SIMD2<Float>(cx + spot.0, cz + spot.1), radius: 0.36))
            }
            let hydrantSpots: [(Float, Float)] = [(-66.2, -34.0), (66.2, 36.0), (-18.0, 66.2)]
            for spot in hydrantSpots {
                out.append(M20Prop(center: SIMD2<Float>(cx + spot.0, cz + spot.1), radius: 0.26))
            }
            let signSpots: [(Float, Float)] = [(-64.2, -64.2), (64.2, 64.2), (64.2, -16.0)]
            for spot in signSpots {
                out.append(M20Prop(center: SIMD2<Float>(cx + spot.0, cz + spot.1), radius: 0.24))
            }
            if let stop = PedestrianWorld.blockBusStop(col: col, row: row) {
                out.append(M20Prop(center: stop, radius: 0.55))
            }
            for sx in [Float(-1.0), Float(1.0)] {
                for sz in [Float(-1.0), Float(1.0)] {
                    out.append(M20Prop(
                        center: SIMD2<Float>(cx + sx * 66.3, cz + sz * 66.3), radius: 0.32
                    ))
                }
            }
        }
        // M22 city life furniture footprints, kept slightly larger than the
        // solid collision boxes so walkers never touch a box corner.
        for placement in M22CityLifeRules.placements(cx: cx, cz: cz, isBeach: row == 0) where placement.kind.solid {
            let radius: Float
            if placement.kind == .lifeguardTower {
                radius = 1.50
            } else {
                radius = max(placement.kind.collisionRadius + 0.08, 0.34)
            }
            out.append(M20Prop(center: SIMD2<Float>(placement.x, placement.z), radius: radius))
        }
        return out
    }
}

// MARK: - Body profiles and cloth tints

struct M20BodyProfile: Equatable {
    var shoulder: Float = 1.0
    var hip: Float = 1.0
    var torsoDepth: Float = 1.0
    var armThickness: Float = 1.0
    var legThickness: Float = 1.0
    var legLength: Float = 1.0
    var head: Float = 1.0

    static let neutral = M20BodyProfile()
}

extension M20CrowdRules {
    static let clothTintCount = 12
    static let clothTints: [SIMD3<Float>] = [
        SIMD3<Float>(1.00, 1.00, 1.00),
        SIMD3<Float>(0.86, 0.92, 1.06),
        SIMD3<Float>(1.06, 0.90, 0.82),
        SIMD3<Float>(0.82, 1.02, 0.86),
        SIMD3<Float>(1.06, 0.98, 0.78),
        SIMD3<Float>(0.90, 0.84, 1.06),
        SIMD3<Float>(0.78, 0.96, 0.98),
        SIMD3<Float>(1.04, 0.86, 0.90),
        SIMD3<Float>(0.92, 1.04, 0.80),
        SIMD3<Float>(0.82, 0.86, 1.04),
        SIMD3<Float>(1.02, 0.96, 0.86),
        SIMD3<Float>(0.88, 0.90, 0.82)
    ]

    /// Per-person body and limb proportions. Small ranges keep feet planted
    /// and joints smooth while making the crowd visibly less uniform.
    static func bodyProfile(for id: Int) -> M20BodyProfile {
        let safe = id >= 0 ? id : -id
        let shoulder = 0.92 + Float((safe * 3 + 1) % 11) / 10.0 * 0.16
        let hip = 0.92 + Float((safe * 5 + 2) % 11) / 10.0 * 0.16
        let depth = 0.92 + Float((safe * 7 + 3) % 11) / 10.0 * 0.16
        let arm = 0.90 + Float((safe * 11 + 4) % 9) / 8.0 * 0.20
        let leg = 0.90 + Float((safe * 13 + 5) % 9) / 8.0 * 0.20
        let legLength = 0.96 + Float((safe * 17 + 6) % 9) / 8.0 * 0.08
        let head = 0.96 + Float((safe * 19 + 7) % 9) / 8.0 * 0.08
        return M20BodyProfile(
            shoulder: shoulder, hip: hip, torsoDepth: depth,
            armThickness: arm, legThickness: leg, legLength: legLength, head: head
        )
    }

    /// Cloth tint multiplier for one person. Police keep their uniform colour.
    static func clothTint(for id: Int, style: Int) -> SIMD3<Float> {
        if style == M9ArchetypeCatalog.policeIndex { return SIMD3<Float>(1, 1, 1) }
        let safe = id >= 0 ? id : -id
        let index = (safe * 5 + style * 2 + 1) % clothTintCount
        return clothTints[index]
    }

    static func sanitizedBodyProfile(_ profile: M20BodyProfile) -> M20BodyProfile {
        func clampValue(_ value: Float, _ low: Float, _ high: Float) -> Float {
            value.isFinite ? min(max(value, low), high) : 1.0
        }
        return M20BodyProfile(
            shoulder: clampValue(profile.shoulder, 0.85, 1.15),
            hip: clampValue(profile.hip, 0.85, 1.15),
            torsoDepth: clampValue(profile.torsoDepth, 0.85, 1.15),
            armThickness: clampValue(profile.armThickness, 0.85, 1.15),
            legThickness: clampValue(profile.legThickness, 0.85, 1.15),
            legLength: clampValue(profile.legLength, 0.90, 1.10),
            head: clampValue(profile.head, 0.90, 1.10)
        )
    }
}

// MARK: - Version and release metadata

enum M20Version {
    static let marketing = "1.10.0"
    static let build = 22
    static let label = "VICE 1.10.0 · M20"
    static let settingsLabel = "VICE 1.10.0 · BUILD 22"
    static let tag = "v1.10.0"
    static let ipaName = "Vice_v1.10.0.ipa"
}

enum M20ReleaseRules {
    static let expectedBundleID = "com.tyty97299.vice"
    static let expectedMarketing = M20Version.marketing
    static let expectedBuild = String(M20Version.build)
    static let expectedIPAName = M20Version.ipaName
    /// The IPA stays small and well below the 1 GB app limit.
    static let minimumIPABytes = 100_000
    static let maximumIPABytes = 64 * 1024 * 1024
    static let maximumAppBytes = M16PerformanceGuard.maxAppBytes

    static func ipaSizeIsHealthy(_ bytes: Int) -> Bool {
        bytes > minimumIPABytes && bytes < maximumIPABytes
    }

    static func bundleIsCurrent(identifier: String, marketing: String, build: String) -> Bool {
        identifier == expectedBundleID
            && marketing == expectedMarketing
            && build == expectedBuild
    }

    static func ipaNameMatches(_ name: String, marketing: String) -> Bool {
        name == "Vice_v\(marketing).ipa"
    }
}
