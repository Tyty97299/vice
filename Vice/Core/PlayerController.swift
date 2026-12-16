import Foundation
import simd

enum PlayerPhysicsConstants {
    static let radius: Float = 0.38
    static let height: Float = 1.8
    static let walkSpeed: Float = 2.3
    static let runSpeed: Float = 4.6
    static let sprintSpeed: Float = 7.4
    static let jumpSpeed: Float = 7.0
    static let gravity: Float = 22.0
    static let stepHeight: Float = 0.32
    static let maxStamina: Float = 100.0
    static let sprintDrainPerSecond: Float = 22.0
    static let staminaRegenPerSecond: Float = 15.0
    static let acceleration: Float = 14.0
    static let turnRate: Float = 12.0
    static let inputDeadzone: Float = 0.08
    static let maxDeltaTime: Float = 0.1
}

struct PlayerInput {
    /// x = right/strafe, y = forward, both in -1...1 relative to the camera.
    var move: SIMD2<Float> = SIMD2<Float>(0, 0)
    var run: Bool = false
    var sprint: Bool = false
    var jump: Bool = false
}

struct PlayerState {
    /// Feet position in world space.
    var position: SIMD3<Float>
    /// Facing yaw. Forward is (sin(yaw), 0, cos(yaw)).
    var yaw: Float
    var verticalVelocity: Float
    var grounded: Bool
    var stamina: Float
    var horizontalVelocity: SIMD2<Float>
    var speed: Float
    var isSprinting: Bool
    var stridePhase: Float
}

enum PlayerController {
    static func startState() -> PlayerState {
        let ground = CityPlan.promenadeGroundY
        return PlayerState(
            position: SIMD3<Float>(CityPlan.playerStart.x, ground, CityPlan.playerStart.y),
            yaw: 0.0,
            verticalVelocity: 0.0,
            grounded: true,
            stamina: PlayerPhysicsConstants.maxStamina,
            horizontalVelocity: SIMD2<Float>(0, 0),
            speed: 0.0,
            isSprinting: false,
            stridePhase: 0.0
        )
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

    /// Moves a circle of `radius` at feet height `feetY` from `origin` toward
    /// `target`, pushing it out of every overlapping building box. The result
    /// is always finite and outside all boxes when the origin is outside.
    static func resolveHorizontal(
        origin: SIMD2<Float>,
        target: SIMD2<Float>,
        feetY: Float,
        radius: Float,
        height: Float,
        boxes: [CityCollisionBox]
    ) -> SIMD2<Float> {
        var point = target
        guard point.x.isFinite, point.y.isFinite else { return origin }
        let r = max(radius, 0.05)
        let top = feetY + max(height, 0.1)
        let active = boxes.filter { box in
            top > box.minY && feetY < box.maxY
        }
        guard !active.isEmpty else { return point }

        for _ in 0..<6 {
            var moved = false
            for box in active {
                let closestX = min(max(point.x, box.minX), box.maxX)
                let closestZ = min(max(point.y, box.minZ), box.maxZ)
                let dx = point.x - closestX
                let dz = point.y - closestZ
                let distSq = dx * dx + dz * dz
                if distSq >= r * r {
                    continue
                }
                if distSq > 1.0e-9 {
                    let dist = sqrtf(distSq)
                    let push = r - dist
                    point.x += (dx / dist) * push
                    point.y += (dz / dist) * push
                } else {
                    // Centre is inside the box: leave through the nearest face.
                    let pushLeft = point.x - box.minX
                    let pushRight = box.maxX - point.x
                    let pushSouth = point.y - box.minZ
                    let pushNorth = box.maxZ - point.y
                    let minPen = min(min(pushLeft, pushRight), min(pushSouth, pushNorth))
                    if minPen == pushLeft {
                        point.x = box.minX - r
                    } else if minPen == pushRight {
                        point.x = box.maxX + r
                    } else if minPen == pushSouth {
                        point.y = box.minZ - r
                    } else {
                        point.y = box.maxZ + r
                    }
                }
                moved = true
            }
            if !moved { break }
        }

        // Final safety check: if anything still overlaps, do not accept the
        // move. This guarantees the player never enters a building.
        for box in active {
            let closestX = min(max(point.x, box.minX), box.maxX)
            let closestZ = min(max(point.y, box.minZ), box.maxZ)
            let dx = point.x - closestX
            let dz = point.y - closestZ
            if dx * dx + dz * dz < r * r - 1.0e-4 {
                return origin
            }
        }
        return point
    }

    /// True when a standing player at (x, z) fits inside the world and does
    /// not overlap a building. Used to pick a safe place to get out of a car.
    static func isPositionClear(x: Float, z: Float, world: CityCollisionWorld) -> Bool {
        guard x.isFinite, z.isFinite else { return false }
        let margin = PlayerPhysicsConstants.radius + 0.05
        if x < -CityPlan.worldLimit + margin || x > CityPlan.worldLimit - margin { return false }
        if z < CityPlan.shoreMinZ + margin || z > CityPlan.worldLimit - margin { return false }
        let feet = world.groundHeight(x: x, z: z)
        let boxes = world.colliders(near: SIMD2<Float>(x, z))
        for box in boxes where feet + PlayerPhysicsConstants.height > box.minY && feet < box.maxY {
            let closestX = min(max(x, box.minX), box.maxX)
            let closestZ = min(max(z, box.minZ), box.maxZ)
            let dx = x - closestX
            let dz = z - closestZ
            if dx * dx + dz * dz < margin * margin {
                return false
            }
        }
        return true
    }

    static func update(
        state: PlayerState,
        input: PlayerInput,
        deltaTime: Float,
        cameraYaw: Float,
        world: CityCollisionWorld
    ) -> PlayerState {
        var next = state
        let dt: Float
        if deltaTime.isFinite {
            dt = min(max(deltaTime, 0.0), PlayerPhysicsConstants.maxDeltaTime)
        } else {
            dt = 0.0
        }
        let yaw = cameraYaw.isFinite ? cameraYaw : 0.0

        // Camera-relative move vector. Forward = (sin, cos), right = (-cos, sin).
        let rawX = input.move.x.isFinite ? min(max(input.move.x, -1.0), 1.0) : 0.0
        let rawY = input.move.y.isFinite ? min(max(input.move.y, -1.0), 1.0) : 0.0
        let forward = SIMD2<Float>(sinf(yaw), cosf(yaw))
        let right = SIMD2<Float>(-cosf(yaw), sinf(yaw))
        var moveDir = forward * rawY + right * rawX
        var magnitude = simd_length(moveDir)
        if magnitude > 1.0 {
            moveDir /= magnitude
            magnitude = 1.0
        }
        if magnitude < PlayerPhysicsConstants.inputDeadzone {
            moveDir = SIMD2<Float>(0, 0)
            magnitude = 0.0
        }
        let isMoving = magnitude > 0.0

        // Sprint needs stamina and movement; run is a held speed tier. While
        // SPRINT stays held at zero stamina, hold stamina at zero instead of
        // regenerating until the button is released.
        let wantsSprint = input.sprint && isMoving && dt > 0.0
        let sprintActive = wantsSprint && next.stamina > 0.01
        let desiredSpeed: Float
        if sprintActive {
            desiredSpeed = PlayerPhysicsConstants.sprintSpeed
        } else if input.run && isMoving {
            desiredSpeed = PlayerPhysicsConstants.runSpeed
        } else {
            desiredSpeed = PlayerPhysicsConstants.walkSpeed
        }
        let desiredVelocity = moveDir * (desiredSpeed * magnitude)
        let blend = 1.0 - expf(-PlayerPhysicsConstants.acceleration * dt)
        next.horizontalVelocity += (desiredVelocity - next.horizontalVelocity) * blend
        if next.horizontalVelocity.x.isFinite == false || next.horizontalVelocity.y.isFinite == false {
            next.horizontalVelocity = SIMD2<Float>(0, 0)
        }

        if sprintActive {
            next.stamina = max(0.0, next.stamina - PlayerPhysicsConstants.sprintDrainPerSecond * dt)
        } else if !wantsSprint {
            next.stamina = min(
                PlayerPhysicsConstants.maxStamina,
                max(0.0, next.stamina) + PlayerPhysicsConstants.staminaRegenPerSecond * dt
            )
        }
        next.isSprinting = sprintActive

        if isMoving {
            let targetYaw = atan2f(moveDir.x, moveDir.y)
            next.yaw = moveTowardAngle(
                current: next.yaw,
                target: targetYaw,
                maxStep: PlayerPhysicsConstants.turnRate * dt
            )
        } else if next.yaw.isFinite == false {
            next.yaw = 0.0
        }

        // Horizontal movement with world bounds and circle-vs-box collision.
        let originXZ = SIMD2<Float>(
            next.position.x.isFinite ? next.position.x : CityPlan.playerStart.x,
            next.position.z.isFinite ? next.position.z : CityPlan.playerStart.y
        )
        var targetXZ = originXZ + next.horizontalVelocity * dt
        targetXZ.x = min(max(targetXZ.x, -CityPlan.worldLimit), CityPlan.worldLimit)
        targetXZ.y = min(max(targetXZ.y, CityPlan.shoreMinZ), CityPlan.worldLimit)
        let feetY = next.position.y.isFinite ? next.position.y : world.groundHeight(x: originXZ.x, z: originXZ.y)
        let nearby = world.colliders(near: targetXZ)
        var resolved = resolveHorizontal(
            origin: originXZ,
            target: targetXZ,
            feetY: feetY,
            radius: PlayerPhysicsConstants.radius,
            height: PlayerPhysicsConstants.height,
            boxes: nearby
        )
        // Kerb / step limit: reject a horizontal move that would require
        // climbing more than stepHeight in one frame. Downward steps and
        // smaller kerbs are accepted and snapped below.
        if next.grounded {
            let groundAtResolved = world.groundHeight(x: resolved.x, z: resolved.y)
            let groundAtOrigin = world.groundHeight(x: originXZ.x, z: originXZ.y)
            if groundAtResolved - max(groundAtOrigin, feetY) > PlayerPhysicsConstants.stepHeight + 0.001 {
                resolved = originXZ
            }
        }
        next.position.x = resolved.x
        next.position.z = resolved.y

        // Vertical movement: gravity, jump, ground snapping. Ground height is
        // always valid and finite so the player can never fall through it.
        let ground = world.groundHeight(x: next.position.x, z: next.position.z)
        let wasGrounded = next.grounded
        if wasGrounded {
            next.position.y = ground
            next.verticalVelocity = 0.0
            if input.jump && dt > 0.0 {
                next.verticalVelocity = PlayerPhysicsConstants.jumpSpeed
                next.grounded = false
                next.position.y = ground + next.verticalVelocity * dt
                next.verticalVelocity -= PlayerPhysicsConstants.gravity * dt
            } else {
                next.grounded = true
            }
        } else {
            next.verticalVelocity -= PlayerPhysicsConstants.gravity * dt
            next.position.y += next.verticalVelocity * dt
            if next.position.y <= ground {
                next.position.y = ground
                next.verticalVelocity = 0.0
                next.grounded = true
            } else {
                next.grounded = false
            }
        }
        if next.position.y.isFinite == false {
            next.position.y = ground
            next.verticalVelocity = 0.0
            next.grounded = true
        }
        next.position.y = max(next.position.y, ground)
        if next.position.x.isFinite == false { next.position.x = originXZ.x }
        if next.position.z.isFinite == false { next.position.z = originXZ.y }

        // Report the speed the player actually achieved after collision and
        // step checks, so walking into a wall does not animate or read as motion.
        let movedDistance = simd_length(SIMD2<Float>(next.position.x, next.position.z) - originXZ)
        var achievedSpeed: Float = 0.0
        if dt > 0.0, movedDistance.isFinite {
            achievedSpeed = min(movedDistance / dt, PlayerPhysicsConstants.sprintSpeed * 1.5)
        }
        next.speed = achievedSpeed
        if next.grounded && next.speed > 0.15 {
            let cadence: Float = next.isSprinting ? 9.5 : (next.speed > 3.2 ? 7.5 : 5.5)
            next.stridePhase += dt * cadence
            if next.stridePhase.isFinite == false || next.stridePhase > 1000.0 {
                next.stridePhase = 0.0
            }
        } else if next.speed < 0.05 {
            next.stridePhase = 0.0
        }
        if next.stamina.isFinite == false { next.stamina = 0.0 }
        next.stamina = min(max(next.stamina, 0.0), PlayerPhysicsConstants.maxStamina)
        return next
    }
}
