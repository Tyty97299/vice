import Foundation
import simd

struct CameraPose {
    let eye: SIMD3<Float>
    let target: SIMD3<Float>
    let forward: SIMD3<Float>
    let right: SIMD3<Float>
    let up: SIMD3<Float>
    let fovY: Float
}

/// Orbit camera behind the player's right shoulder. Yaw rotates around the
/// player, pitch tilts the view, and distance is the pinch zoom range.
enum ThirdPersonCamera {
    static let minDistance: Float = 2.2
    static let maxDistance: Float = 8.5
    static let defaultDistance: Float = 4.4
    static let minPitch: Float = -0.95
    static let maxPitch: Float = 0.35
    static let defaultPitch: Float = -0.17
    static let shoulderOffset: Float = 0.55
    static let targetHeight: Float = 1.42
    static let fovYDegrees: Float = 58.0
    static let lookAhead: Float = 8.0

    static func forward(yaw: Float, pitch: Float) -> SIMD3<Float> {
        let y = yaw.isFinite ? yaw : 0.0
        let p = min(max(pitch.isFinite ? pitch : defaultPitch, minPitch), maxPitch)
        let cp = cosf(p)
        return SIMD3<Float>(sinf(y) * cp, sinf(p), cosf(y) * cp)
    }

    static func right(yaw: Float) -> SIMD3<Float> {
        let y = yaw.isFinite ? yaw : 0.0
        return SIMD3<Float>(-cosf(y), 0.0, sinf(y))
    }

    static func clampedDistance(_ distance: Float) -> Float {
        guard distance.isFinite else { return defaultDistance }
        return min(max(distance, minDistance), maxDistance)
    }

    static func pose(
        playerPosition: SIMD3<Float>,
        yaw: Float,
        pitch: Float,
        distance: Float,
        world: CityCollisionWorld,
        shoulderOffset: Float = ThirdPersonCamera.shoulderOffset
    ) -> CameraPose {
        let safeYaw = yaw.isFinite ? yaw : 0.0
        let safePitch = min(max(pitch.isFinite ? pitch : defaultPitch, minPitch), maxPitch)
        let wantedDistance = clampedDistance(distance)
        let dir = forward(yaw: safeYaw, pitch: safePitch)
        let rightVector = right(yaw: safeYaw)
        let baseTarget = SIMD3<Float>(
            playerPosition.x.isFinite ? playerPosition.x : 0.0,
            (playerPosition.y.isFinite ? playerPosition.y : 0.0) + targetHeight,
            playerPosition.z.isFinite ? playerPosition.z : 0.0
        )

        // Pull the camera in when a building blocks the line behind the shoulder.
        let safeShoulder = shoulderOffset.isFinite ? shoulderOffset : ThirdPersonCamera.shoulderOffset
        var chosen = wantedDistance
        var step = wantedDistance
        while step >= minDistance {
            let candidate = baseTarget - dir * step + rightVector * safeShoulder
            if !world.isPointBlocked(
                x: candidate.x,
                y: candidate.y,
                z: candidate.z,
                margin: M14CameraRig.collisionMargin
            ) {
                chosen = step
                break
            }
            chosen = minDistance
            step -= 0.3
        }
        var eye = baseTarget - dir * chosen + rightVector * safeShoulder
        let ground = world.groundHeight(x: eye.x, z: eye.z)
        if eye.y < ground + 0.35 {
            eye.y = ground + 0.35
        }
        let lookTarget = eye + dir * lookAhead
        let normalizedRight = simd_length(simd_cross(dir, SIMD3<Float>(0, 1, 0))) > 0.001
            ? simd_normalize(simd_cross(dir, SIMD3<Float>(0, 1, 0)))
            : SIMD3<Float>(1, 0, 0)
        let normalizedUp = simd_normalize(simd_cross(normalizedRight, dir))
        return CameraPose(
            eye: eye,
            target: lookTarget,
            forward: dir,
            right: normalizedRight,
            up: normalizedUp,
            fovY: fovYDegrees * Float.pi / 180.0
        )
    }
}
