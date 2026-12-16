import Foundation
import simd

/// Third-person chase camera for driving. The camera orbits the car, pulls in
/// when a building blocks the line of sight, and can be aligned behind the
/// car with a limited yaw rate. Drag rotates yaw and pitch in the renderer.
struct ChaseCameraState: Equatable {
    /// Orbit yaw of the view direction. Same convention as the car yaw.
    var yaw: Float
    /// -0.55 looks down from above; +0.18 looks up from below.
    var pitch: Float
    var distance: Float
}

enum ChaseCamera {
    static let minDistance: Float = 4.6
    static let maxDistance: Float = 10.5
    static let defaultDistance: Float = 7.4
    static let minPitch: Float = -0.55
    static let maxPitch: Float = 0.18
    static let defaultPitch: Float = -0.20
    static let focusHeight: Float = 1.15
    static let fovYDegrees: Float = 62.0
    static let collisionMargin: Float = 0.30
    static let minEyeHeight: Float = 0.45
    static let lookAheadBase: Float = 1.0
    static let lookAheadSpeedGain: Float = 0.09

    static func clampedDistance(_ distance: Float) -> Float {
        guard distance.isFinite else { return defaultDistance }
        return min(max(distance, minDistance), maxDistance)
    }

    static func clampedPitch(_ pitch: Float) -> Float {
        guard pitch.isFinite else { return defaultPitch }
        return min(max(pitch, minPitch), maxPitch)
    }

    static func initialState(carYaw: Float) -> ChaseCameraState {
        ChaseCameraState(
            yaw: VehiclePhysics.wrapAngle(carYaw),
            pitch: defaultPitch,
            distance: defaultDistance
        )
    }

    /// View direction (from eye toward the car) for an orbit yaw and pitch.
    static func viewDirection(yaw: Float, pitch: Float) -> SIMD3<Float> {
        let y = yaw.isFinite ? yaw : 0.0
        let p = clampedPitch(pitch)
        let cp = cosf(p)
        return SIMD3<Float>(sinf(y) * cp, sinf(p), cosf(y) * cp)
    }

    /// Rotates the orbit camera by a drag delta in radians. Dragging right
    /// turns the view right (yaw decreases), dragging down raises the camera.
    static func rotated(_ state: ChaseCameraState, dragX: Float, dragY: Float, sensitivity: Float = 0.006) -> ChaseCameraState {
        let dx = dragX.isFinite ? dragX : 0.0
        let dy = dragY.isFinite ? dragY : 0.0
        let s = sensitivity.isFinite ? max(sensitivity, 0.0) : 0.0
        return ChaseCameraState(
            yaw: VehiclePhysics.wrapAngle(state.yaw - dx * s),
            pitch: clampedPitch(state.pitch - dy * s),
            distance: clampedDistance(state.distance)
        )
    }

    static func zoomed(_ state: ChaseCameraState, scale: Float) -> ChaseCameraState {
        let factor: Float = scale.isFinite ? min(max(scale, 0.5), 2.0) : 1.0
        return ChaseCameraState(
            yaw: state.yaw,
            pitch: state.pitch,
            distance: clampedDistance(state.distance * factor)
        )
    }

    /// Moves yaw toward the target yaw at a limited angular rate.
    static func alignedYaw(current: Float, target: Float, deltaTime: Float, rate: Float = 1.6) -> Float {
        let dt: Float = deltaTime.isFinite ? max(deltaTime, 0.0) : 0.0
        let step = max(rate.isFinite ? rate : 0.0, 0.0) * dt
        let delta = VehiclePhysics.wrapAngle(target - current)
        if abs(delta) <= step { return VehiclePhysics.wrapAngle(target) }
        return VehiclePhysics.wrapAngle(current + (delta > 0.0 ? step : -step))
    }

    /// Camera pose for a car at `carPosition` with heading `carYaw`. The view
    /// target leads the car slightly in its travel direction, and the eye is
    /// pulled in when a building blocks the line behind the car.
    static func pose(
        carPosition: SIMD3<Float>,
        carYaw: Float,
        carSpeed: Float,
        camera: ChaseCameraState,
        world: CityCollisionWorld
    ) -> CameraPose {
        let px = carPosition.x.isFinite ? carPosition.x : 0.0
        let py = carPosition.y.isFinite ? carPosition.y : 0.0
        let pz = carPosition.z.isFinite ? carPosition.z : 0.0
        let dir = viewDirection(yaw: camera.yaw, pitch: camera.pitch)
        let safeYaw = carYaw.isFinite ? carYaw : 0.0
        let f = VehiclePhysics.forward(yaw: safeYaw)
        let speed: Float = carSpeed.isFinite ? carSpeed : 0.0
        let speedFactor = min(max(speed, 0.0), 36.0)
        let lookAhead = lookAheadBase + speedFactor * lookAheadSpeedGain
        let focus = SIMD3<Float>(
            px + f.x * lookAhead,
            py + focusHeight,
            pz + f.y * lookAhead
        )

        let wantedDistance = clampedDistance(camera.distance)
        var chosen = wantedDistance
        var step = wantedDistance
        while step >= 2.2 {
            let candidate = focus - dir * step
            if !world.isPointBlocked(
                x: candidate.x,
                y: candidate.y,
                z: candidate.z,
                margin: collisionMargin
            ) {
                chosen = step
                break
            }
            chosen = 2.2
            step -= 0.4
        }
        var eye = focus - dir * chosen
        let ground = world.groundHeight(x: eye.x, z: eye.z)
        if eye.y < ground + minEyeHeight {
            eye.y = ground + minEyeHeight
        }
        let toTarget = focus - eye
        let distance = simd_length(toTarget)
        let forward: SIMD3<Float>
        if distance > 0.001 && distance.isFinite {
            forward = toTarget / distance
        } else {
            forward = dir
        }
        let worldUp = SIMD3<Float>(0.0, 1.0, 0.0)
        let crossRight = simd_cross(forward, worldUp)
        let right = simd_length(crossRight) > 0.001 ? simd_normalize(crossRight) : SIMD3<Float>(1.0, 0.0, 0.0)
        let up = simd_normalize(simd_cross(right, forward))
        return CameraPose(
            eye: eye,
            target: focus,
            forward: forward,
            right: right,
            up: up,
            fovY: fovYDegrees * Float.pi / 180.0
        )
    }
}
