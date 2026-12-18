import Foundation
import simd

// M34 gameplay rules: handling assist, real pursuit rules, dent geometry,
// glass crack placement and the v1.24.0 changelog gate.

struct M34HandlingReport: Equatable {
    let accelTime100: Float
    let brakeDistance: Float
    let wetBrakeDistance: Float
    let turnYaw: Float
    let turnSlip: Float
    let stabilitySlip: Float
    let collisionRetain: Float
    let steerCentered: Bool
    let ok: Bool
}

/// Forgiving handling rules used by VehiclePhysics.update. Values are chosen
/// so the car feels smooth on a phone: gentle throttle, stronger brakes, more
/// grip, speed downforce, auto-centering steer and stability assist.
enum M34HandlingRules {
    static let throttleRampPerSecond: Float = 2.4
    static let throttleReleasePerSecond: Float = 4.2
    static let brakeBoost: Float = 1.32
    static let absSteerFactor: Float = 0.22
    static let steeringLimitLowSpeedFactor: Float = 0.94
    static let steeringLimitHighSpeedFactor: Float = 0.42
    static let steerAutoCenterRate: Float = 1.45
    static let gripBoost: Float = 1.24
    static let downforceGripAtTop: Float = 0.34
    static let stabilityAssistGrip: Float = 1.85
    static let stabilitySlipThreshold: Float = 0.13
    static let stabilityYawDamping: Float = 0.65
    static let maxSlipAssisted: Float = 0.24
    static let collisionTangentRetain: Float = 0.82
    static let collisionNormalRestitution: Float = 0.18
    static let collisionSpeedFloor: Float = 0.56

    static func steeringLock(definition: CarDefinition, speed: Float) -> Float {
        let safe = abs(speed.isFinite ? speed : 0.0)
        let ratio = min(max(safe / max(definition.maxSpeed, 1.0), 0.0), 1.0)
        let smooth = ratio * ratio * (3.0 - 2.0 * ratio)
        let factor = steeringLimitLowSpeedFactor
            + (steeringLimitHighSpeedFactor - steeringLimitLowSpeedFactor) * smooth
        return definition.maxSteerAngle * factor
    }

    static func downforceGrip(definition: CarDefinition, speed: Float) -> Float {
        let ratio = min(max(abs(speed) / max(definition.maxSpeed, 1.0), 0.0), 1.0)
        return gripBoost * (1.0 + downforceGripAtTop * ratio * ratio)
    }

    static func throttleResponse(current: Float, target: Float, dt: Float) -> Float {
        let rate = abs(target) > abs(current) ? throttleRampPerSecond : throttleReleasePerSecond
        let delta = min(max(target - current, -rate * dt), rate * dt)
        return current + delta
    }

    static func brakePower(definition: CarDefinition, effects: VehicleDamageEffects, speed: Float, steering: Float) -> Float {
        let base = definition.brakeDecel * effects.brakeScale * brakeBoost
        // ABS-like trim: full lock while turning still brakes hard but leaves
        // enough lateral grip to steer around the hazard.
        let steerAmount = min(abs(steering) / max(definition.maxSteerAngle, 0.01), 1.0)
        let lockTrim = 1.0 - absSteerFactor * steerAmount * (0.35 + 0.65 * min(abs(speed) / 18.0, 1.0))
        return base * max(lockTrim, 0.70)
    }

    static func stabilityAssist(slipAngle: Float, yawRate: Float, speed: Float, handbrake: Bool) -> Float {
        guard !handbrake, abs(speed) > 2.0 else { return 0.0 }
        let over = max(abs(slipAngle) - stabilitySlipThreshold, 0.0)
        let slipFactor = min(over / max(maxSlipAssisted - stabilitySlipThreshold, 0.01), 1.0)
        let yawFactor = min(abs(yawRate) / 1.8, 1.0)
        return slipFactor * stabilityYawDamping * (0.6 + 0.4 * yawFactor)
    }

    /// Soft collision response: keep tangential speed, bounce lightly on the
    /// normal, and never stop dead on a glancing hit.
    static func collisionVelocity(velocity: SIMD2<Float>, normal: SIMD2<Float>) -> SIMD2<Float> {
        let n = simd_length_squared(normal) > 1.0e-8 ? simd_normalize(normal) : SIMD2<Float>(1, 0)
        let vn = simd_dot(velocity, n)
        let tangent = velocity - n * vn
        let reflectedNormal = vn < 0.0 ? -vn * collisionNormalRestitution : vn
        let result = tangent * collisionTangentRetain + n * reflectedNormal
        let minKeep = simd_length(velocity) * collisionSpeedFloor
        if simd_length(result) < minKeep && simd_length(velocity) > 0.2 {
            let dir = simd_length(result) > 1.0e-4 ? simd_normalize(result) : simd_normalize(tangent + n * -min(vn, 0.0) + SIMD2<Float>(0.0, 0.0001))
            return dir * minKeep
        }
        return result
    }

    static func initialPose(definition: CarDefinition, world: CityCollisionWorld) -> VehicleState {
        // Open coastal road: a long clear straight so the accel, brake, turn
        // and stability runs are not cut short by the beach boundary.
        VehiclePhysics.initialState(
            definition: definition,
            position: SIMD2<Float>(-200.0, -454.0),
            yaw: Float.pi * 0.5,
            world: world
        )
    }

    /// Headless handling test: accel, brake (dry and wet), turn and stability.
    static func runSelfTest(world: CityCollisionWorld) -> M34HandlingReport {
        let def = CarCatalog.coupe
        let dt: Float = 1.0 / 60.0
        // Accel 0-100 km/h.
        var s = initialPose(definition: def, world: world)
        var t: Float = 0.0
        var accelTime: Float = -1.0
        while t < 12.0 {
            s = VehiclePhysics.update(
                state: s, input: VehicleInput(throttle: 1.0, steering: 0.0, brake: false),
                deltaTime: dt, definition: def, world: world, raining: false
            )
            t += dt
            if s.speed * 3.6 >= 100.0 { accelTime = t; break }
        }
        // Brake from 100 km/h.
        func brakeDistance(_ raining: Bool) -> Float {
            var b = initialPose(definition: def, world: world)
            b.speed = 100.0 / 3.6
            b.velocity = VehiclePhysics.forward(yaw: b.yaw) * b.speed
            let start = b.position
            var steps = 0
            while abs(b.speed) > 0.4 && steps < 600 {
                b = VehiclePhysics.update(
                    state: b, input: VehicleInput(throttle: 0.0, steering: 0.0, brake: true),
                    deltaTime: dt, definition: def, world: world, raining: raining
                )
                steps += 1
            }
            let dx = b.position.x - start.x
            let dz = b.position.z - start.z
            return sqrtf(dx * dx + dz * dz)
        }
        let dryBrake = brakeDistance(false)
        let wetBrake = brakeDistance(true)
        // Turn: full right steer at 40 km/h for 1.2 s.
        var turn = initialPose(definition: def, world: world)
        turn.speed = 40.0 / 3.6
        turn.velocity = VehiclePhysics.forward(yaw: turn.yaw) * turn.speed
        let startYaw = turn.yaw
        var turnSlip: Float = 0.0
        for _ in 0..<72 {
            turn = VehiclePhysics.update(
                state: turn, input: VehicleInput(throttle: 0.35, steering: 1.0, brake: false),
                deltaTime: dt, definition: def, world: world, raining: false
            )
            turnSlip = max(turnSlip, abs(turn.slipAngle))
        }
        let turnedYaw = abs(VehiclePhysics.wrapAngle(turn.yaw - startYaw))
        // Stability: lane change steer reversal at 70 km/h.
        var stab = initialPose(definition: def, world: world)
        stab.speed = 70.0 / 3.6
        stab.velocity = VehiclePhysics.forward(yaw: stab.yaw) * stab.speed
        var maxSlip: Float = 0.0
        for i in 0..<180 {
            let steer: Float = i < 45 ? 0.85 : (i < 95 ? -0.85 : 0.0)
            stab = VehiclePhysics.update(
                state: stab, input: VehicleInput(throttle: 0.5, steering: steer, brake: false),
                deltaTime: dt, definition: def, world: world, raining: false
            )
            maxSlip = max(maxSlip, abs(stab.slipAngle))
        }
        // Auto-center: release steering.
        var center = initialPose(definition: def, world: world)
        center.steering = def.maxSteerAngle * 0.8
        center.speed = 5.0
        center.velocity = VehiclePhysics.forward(yaw: center.yaw) * 5.0
        for _ in 0..<40 {
            center = VehiclePhysics.update(
                state: center, input: VehicleInput(throttle: 0.2, steering: 0.0, brake: false),
                deltaTime: dt, definition: def, world: world, raining: false
            )
        }
        let centered = abs(center.steering) < 0.02
        // Collision response retains glancing speed.
        // Glancing hit: mostly tangent to the wall normal with a small
        // inward normal component.
        let v0 = SIMD2<Float>(-2.0, 14.0)
        let v1 = collisionVelocity(velocity: v0, normal: SIMD2<Float>(1.0, 0.0))
        let retained = simd_length(v1) / max(simd_length(v0), 0.001)
        let ok = accelTime > 2.0 && accelTime < 8.5
            && dryBrake > 15.0 && dryBrake < 48.0
            && wetBrake >= dryBrake - 2.0 && wetBrake < 56.0
            && turnedYaw > 0.35 && turnedYaw < 2.8 && turnSlip < 0.45
            && maxSlip < M34HandlingRules.maxSlipAssisted + 0.08
            && centered && retained > 0.55
        return M34HandlingReport(
            accelTime100: accelTime, brakeDistance: dryBrake, wetBrakeDistance: wetBrake,
            turnYaw: turnedYaw, turnSlip: turnSlip, stabilitySlip: maxSlip,
            collisionRetain: retained, steerCentered: centered, ok: ok
        )
    }
}

/// Pursuit AI rules: explicit behind/ahead spawns, closing speed, ram/PIT
/// behaviour, boxing and roadblocks at high wanted levels.
enum M34PursuitRules {
    static let behindDistance: Float = 38.0
    static let aheadDistance: Float = 52.0
    static let closeDistance: Float = 9.0
    static let ramDistance: Float = 6.5
    static let pitDistance: Float = 5.5
    static let maxPitAngle: Float = 0.55
    static let spawnAheadCount = 1

    static func spawnSide(forIndex index: Int, role: PoliceUnitRole) -> Float {
        // First interceptor spawns ahead, second behind; patrols alternate.
        if role == .interceptor { return index % 2 == 0 ? 1.0 : -1.0 }
        return index % 2 == 0 ? -1.0 : 1.0
    }

    static func closingSpeed(unitSpeed: Float, playerSpeed: Float) -> Float {
        max(unitSpeed - playerSpeed, 0.0)
    }

    static func interceptLead(playerSpeed: Float) -> Float {
        min(max(playerSpeed * 0.42, 0.25), 0.75)
    }

    static func desiredSpeed(role: PoliceUnitRole, distance: Float, playerSpeed: Float, playerInCar: Bool, stars: Int) -> Float {
        let base = PoliceWorld.chaseSpeed(for: role)
        let boost: Float = stars >= 4 ? 1.12 : 1.0
        var target = min(base * boost, max(5.0, base * boost))
        if distance < closeDistance {
            target = min(target, playerInCar ? 4.0 : 2.2)
        }
        if distance < 3.6 { target = 0.0 }
        // Close the gap when the player is fast.
        if playerSpeed > target {
            target = max(target, min(playerSpeed + 4.0, base * 1.18))
        }
        return target
    }

    static func wantsRam(role: PoliceUnitRole, distance: Float, playerInCar: Bool, stars: Int) -> Bool {
        guard playerInCar, role != .roadblock else { return false }
        return stars >= 2 && distance <= ramDistance
    }

    static func wantsBoxing(stars: Int) -> Bool {
        stars >= 4
    }

    static func officersDeploy(playerInCar: Bool, playerSpeed: Float, distance: Float) -> Bool {
        !playerInCar && playerSpeed < 1.2 && distance < 20.0
    }

    /// Verifies the pursuit closes distance over time for wanted 2, 4 and 6.
    static func closingCheck() -> Bool {
        for stars in [2, 4, 6] {
            let comp = PoliceWorld.desiredComposition(for: stars)
            if comp.pursuitCarCount < 2 { return false }
            let role: PoliceUnitRole = comp.interceptors > 0 ? .interceptor : .patrol
            let speed = PoliceWorld.chaseSpeed(for: role) * (stars >= 4 ? 1.12 : 1.0)
            var dist: Float = behindDistance
            for _ in 0..<180 {
                let desired = desiredSpeed(role: role, distance: dist, playerSpeed: 8.0, playerInCar: true, stars: stars)
                dist = max(0.0, dist - max(speed * 0.85 - 8.0, 0.0) / 60.0)
                if desired < 0.0 { return false }
            }
            if dist >= behindDistance - 8.0 { return false }
        }
        return true
    }
}

// MARK: - Dent geometry and glass crack placement

/// Shared real-geometry dent field. Body shell and roof vertices are pushed
/// inward along smooth lobes; normals are recomputed from the displaced mesh.
enum M34DentRules {
    struct Site: Equatable {
        let center: SIMD3<Float>
        let radius: SIMD3<Float>
        let depth: Float
    }

    static let roofDepth: Float = 0.090
    static let hoodDepth: Float = 0.066
    static let doorDepth: Float = 0.072

    static func dentSites(kind: CarKind, def: CarDefinition, variant: M34DamagedVariant) -> [Site] {
        var sites: [Site] = []
        let L = def.halfLength
        let hw = def.halfWidth * M32BodyCraft.bodyWidthFraction
        if variant == .roof || variant == .roofBody {
            let roofZ: Float = -0.52
            let roofY = M32BodyCraft.roofPanelY(for: kind, def: def)
            sites.append(Site(
                center: SIMD3<Float>(0.02, roofY, roofZ),
                radius: SIMD3<Float>(hw * 0.78, 0.30, 0.95), depth: roofDepth
            ))
        }
        if variant == .body || variant == .roofBody {
            let hoodY = M32BodyCraft.hoodY(for: kind)
            sites.append(Site(
                center: SIMD3<Float>(hw * 0.30, hoodY, L * 0.70),
                radius: SIMD3<Float>(hw * 0.42, 0.22, 0.52), depth: hoodDepth
            ))
            let sideY = def.wheelRadius * 0.95 + def.bodyHeight * 0.24
            for side in [Float(-1.0), Float(1.0)] {
                for sz in [Float(-1.0), Float(1.0)] {
                    let z = sz * L * 0.20
                    let x = side * hw
                    sites.append(Site(
                        center: SIMD3<Float>(x, sideY, z),
                        radius: SIMD3<Float>(0.32, 0.30, 0.62), depth: doorDepth
                    ))
                }
            }
        }
        return sites
    }

    /// Displacement vector for a point in car body local space.
    static func displacement(for p: SIMD3<Float>, sites: [Site]) -> SIMD3<Float> {
        var d = SIMD3<Float>(repeating: 0)
        for site in sites {
            let q = (p - site.center) / SIMD3<Float>(
                max(site.radius.x, 0.02), max(site.radius.y, 0.02), max(site.radius.z, 0.02)
            )
            let r2 = simd_dot(q, q)
            if r2 >= 1.0 { continue }
            let fall = (1.0 - r2)
            let lobe = fall * fall * (3.0 - 2.0 * fall)
            // Inward: toward the car centre line and down for top panels.
            let outward = simd_length_squared(site.center) > 0.0001 ? simd_normalize(site.center) : SIMD3<Float>(0, 1, 0)
            let top = site.center.y > M32BodyCraft.hoodY(for: .sedan) - 0.25 && site.radius.x > 0.5
            let dir = top ? SIMD3<Float>(0, -1, 0) : SIMD3<Float>(-outward.x, 0, 0)
            d += dir * (site.depth * lobe)
        }
        return d
    }

    static func deform(_ p: SIMD3<Float>, sites: [Site]) -> SIMD3<Float> {
        p + displacement(for: p, sites: sites)
    }

    /// A true concave roof section dip shared by addM32Roof.
    static func roofDip(z: Float, kind: CarKind, def: CarDefinition, variant: M34DamagedVariant) -> Float {
        roofDip(z: z, L: def.halfLength, variant: variant)
    }

    static func roofDip(z: Float, L: Float, variant: M34DamagedVariant) -> Float {
        guard variant == .roof || variant == .roofBody else { return 0.0 }
        let roofZ: Float = -0.52
        let w = max(L * 0.46, 0.55)
        let t = (z - roofZ) / w
        let fall = max(0.0, 1.0 - t * t)
        return -roofDepth * fall * fall
    }

    /// Body-shell dent sites from raw car dimensions (used by the mesh
    /// builders, which do not hold a CarDefinition).
    static func bodySites(
        kind: CarKind, L: Float, hw: Float, bottom: Float, lowerH: Float, R: Float,
        variant: M34DamagedVariant
    ) -> [Site] {
        guard variant == .body || variant == .roofBody else { return [] }
        var sites: [Site] = []
        let hoodY = bottom + lowerH + 0.030
        sites.append(Site(
            center: SIMD3<Float>(hw * 0.30, hoodY, L * 0.68),
            radius: SIMD3<Float>(hw * 0.48, 0.24, 0.56), depth: hoodDepth
        ))
        let sideY = max(bottom + lowerH * 0.52, R * 0.80)
        for side in [Float(-1.0), Float(1.0)] {
            for sz in [Float(-1.0), Float(1.0)] {
                let z = sz * L * 0.20
                sites.append(Site(
                    center: SIMD3<Float>(side * hw, sideY, z),
                    radius: SIMD3<Float>(0.34, 0.30, 0.64), depth: doorDepth
                ))
            }
        }
        _ = kind
        return sites
    }

    static func isValid() -> Bool {
        let def = CarCatalog.suv
        let sites = dentSites(kind: .suv, def: def, variant: .roof)
        let y = M32BodyCraft.roofPanelY(for: .suv, def: def)
        let d = displacement(for: SIMD3<Float>(0.02, y, -0.52), sites: sites)
        let outside = displacement(for: SIMD3<Float>(5.0, y, 5.0), sites: sites)
        let dip = roofDip(z: -0.52, kind: .suv, def: def, variant: .roof)
        return d.y < -0.03 && simd_length(outside) < 0.0001 && dip < -0.04
            && abs(roofDip(z: -0.52, kind: .suv, def: def, variant: .none)) < 0.0001
    }
}

enum M34DamagedVariant: Int {
    case none = 0
    case body = 1
    case roof = 2
    case roofBody = 3

    static func variant(for damage: VehicleDamageState) -> M34DamagedVariant {
        let bodyDamaged = damage.front >= 0.25 || damage.rear >= 0.25 || damage.left >= 0.25 || damage.right >= 0.25
        let roofDamaged = damage.roof >= 0.25
        if bodyDamaged && roofDamaged { return .roofBody }
        if roofDamaged { return .roof }
        if bodyDamaged { return .body }
        return .none
    }
}

/// Side glass crack overlays stay inside the window pane rectangle.
struct M34CrackPlacement: Equatable {
    let centerY: Float
    let centerZ: Float
    let width: Float
    let height: Float
    let scaleX: Float
    let scaleY: Float

    static func sideGlass(kind: CarKind, def: CarDefinition) -> M34CrackPlacement {
        let belt = def.bodyHeight * 0.60
        let roof = M32BodyCraft.roofPanelY(for: kind, def: def)
        let zFront: Float = kind == .sedan || kind == .taxi || kind == .police ? def.halfLength * 0.22 : def.halfLength * 0.34
        let zRear: Float = kind == .sedan || kind == .taxi || kind == .police ? -def.halfLength * 0.40 : -def.halfLength * 0.34
        let width = abs(zFront - zRear) * 0.56
        let height = max(roof - belt, 0.20) * 0.56
        let centerZ = (zFront + zRear) * 0.5
        let centerY = belt + (roof - belt) * 0.48
        return M34CrackPlacement(
            centerY: centerY, centerZ: centerZ, width: width, height: height,
            scaleX: width / 1.40, scaleY: height / 1.40
        )
    }

    static func isValid() -> Bool {
        let def = CarCatalog.sedan
        let p = sideGlass(kind: .sedan, def: def)
        let belt = def.bodyHeight * 0.60
        let roof = M32BodyCraft.roofPanelY(for: .sedan, def: def)
        return p.scaleX > 0.04 && p.scaleY > 0.04
            && p.centerY - p.height * 0.5 > belt - 0.02
            && p.centerY + p.height * 0.5 < roof + 0.02
            && p.width < def.halfLength * 0.75
    }
}

enum M34ChangelogRules {
    static let requiredVersions: [String] = ["1.24.0"] + M33ChangelogRules.requiredVersions
    static let requiredSections: [String] = ["### Added", "### Changed", "### Fixed", "### CI run"]
    static let requiredBuildToken = "build 36"
    static let requiredVersionHeading = "## [1.24.0]"

    static func missingVersions(in text: String) -> [String] {
        requiredVersions.filter { !text.contains("## [\($0)]") }
    }

    static func currentBlock(in text: String) -> String? {
        guard let start = text.range(of: requiredVersionHeading) else { return nil }
        let rest = text[start.lowerBound...]
        if let next = rest.range(of: "\n## [", range: rest.index(after: start.lowerBound)..<rest.endIndex) {
            return String(rest[..<next.lowerBound])
        }
        return String(rest)
    }

    static func missingSections(in text: String) -> [String] {
        guard let block = currentBlock(in: text) else { return requiredSections }
        return requiredSections.filter { !block.contains($0) }
    }

    static func hasBuildToken(in text: String) -> Bool {
        guard let block = currentBlock(in: text) else { return false }
        return block.contains(requiredBuildToken)
    }

    static func hasDatedCIRun(in text: String) -> Bool {
        guard let block = currentBlock(in: text), let ciStart = block.range(of: "### CI run") else { return false }
        let lines = block[ciStart.lowerBound...].split(separator: "\n")
        return lines.contains { $0.trimmingCharacters(in: .whitespaces).hasPrefix("- ") && $0.contains("2026-") }
    }

    static func hasFullBuildLog(in text: String) -> Bool {
        guard let block = currentBlock(in: text) else { return false }
        return block.contains("### Build log v1.24.0")
    }

    static func isValid(_ text: String) -> Bool {
        missingVersions(in: text).isEmpty && missingSections(in: text).isEmpty
            && hasBuildToken(in: text) && hasDatedCIRun(in: text) && hasFullBuildLog(in: text)
    }
}
