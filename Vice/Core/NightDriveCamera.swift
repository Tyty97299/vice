import Foundation
import simd

/// One pose of the Night Drive flythrough camera.
struct NightDrivePose: Equatable {
    let eye: SIMD3<Float>
    let target: SIMD3<Float>
    let forward: SIMD3<Float>
    let right: SIMD3<Float>
    let up: SIMD3<Float>
    let fovY: Float
    /// 0 at the start of the street, 1 at the ocean end.
    let travel: Float
}

/// Night Drive camera path: glides along the centre of the street from the
/// near end (z = +34 m) toward the ocean promenade (z = -42 m), with a slow
/// lateral drift and a gentle return, so wet-road reflections and neon signs
/// can be judged from several angles. The motion loops smoothly every period.
enum NightDriveCamera {
    static let period: Float = 44.0
    static let nearZ: Float = 34.0
    static let farZ: Float = -42.0
    static let streetHalfWidth: Float = 7.5
    static let fovY: Float = 58.0 * Float.pi / 180.0

    static func pose(at time: Float) -> NightDrivePose {
        let t = time.isFinite ? time : 0.0
        let phase = t * (2.0 * Float.pi / period)
        // Smooth 0 -> 1 -> 0 travel over one period.
        let travel = 0.5 - 0.5 * cosf(phase)
        let z = nearZ + (farZ - nearZ) * travel

        // Every drift term is a whole harmonic of the loop phase, so the
        // start and end poses meet without a seam.
        let driftX = 2.3 * sinf(2.0 * phase) + 0.6 * sinf(phase)
        let eye = SIMD3<Float>(
            driftX,
            2.15 + 0.22 * sinf(2.0 * phase + 0.7),
            z
        )

        // Look down the street toward the ocean, with a slow sweep toward the
        // neon facades on each side.
        let lookX = -1.9 * sinf(2.0 * phase + 0.7) + 0.9 * sinf(phase)
        let target = SIMD3<Float>(
            lookX,
            3.8 + 0.7 * sinf(2.0 * phase + 0.3),
            z - 18.0
        )

        let forward = normalize(target - eye, fallback: SIMD3<Float>(0.0, 0.0, -1.0))
        let right = normalize(
            simd_cross(forward, SIMD3<Float>(0.0, 1.0, 0.0)),
            fallback: SIMD3<Float>(1.0, 0.0, 0.0)
        )
        let up = simd_cross(right, forward)

        return NightDrivePose(
            eye: eye,
            target: target,
            forward: forward,
            right: right,
            up: up,
            fovY: fovY,
            travel: travel
        )
    }

    private static func normalize(_ vector: SIMD3<Float>, fallback: SIMD3<Float>) -> SIMD3<Float> {
        let length = simd_length(vector)
        guard length > 0.00001, length.isFinite else { return fallback }
        return vector / length
    }
}
