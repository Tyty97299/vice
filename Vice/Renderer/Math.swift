import Foundation
import simd

typealias Float3 = SIMD3<Float>

/// Right-handed perspective matrix for Metal's clip space (depth 0...1).
func makePerspective(
    fovYRadians: Float,
    aspect: Float,
    nearZ: Float,
    farZ: Float
) -> simd_float4x4 {
    let ys = 1.0 / tanf(fovYRadians * 0.5)
    let xs = ys / max(aspect, 0.0001)
    let zs = farZ / (nearZ - farZ)

    return simd_float4x4(columns: (
        SIMD4<Float>(xs, 0, 0, 0),
        SIMD4<Float>(0, ys, 0, 0),
        SIMD4<Float>(0, 0, zs, -1),
        SIMD4<Float>(0, 0, zs * nearZ, 0)
    ))
}

/// Right-handed look-at matrix for a camera that looks down -Z.
func makeLookAt(
    eye: Float3,
    target: Float3,
    up: Float3
) -> simd_float4x4 {
    let forward = simd_normalize(target - eye)
    let right = simd_normalize(simd_cross(forward, up))
    let trueUp = simd_cross(right, forward)

    return simd_float4x4(columns: (
        SIMD4<Float>(right.x, trueUp.x, -forward.x, 0),
        SIMD4<Float>(right.y, trueUp.y, -forward.y, 0),
        SIMD4<Float>(right.z, trueUp.z, -forward.z, 0),
        SIMD4<Float>(
            -simd_dot(right, eye),
            -simd_dot(trueUp, eye),
            simd_dot(forward, eye),
            1
        )
    ))
}

/// Rotation about the Y axis, used by the test scene and later by props.
func makeRotationY(_ radians: Float) -> simd_float4x4 {
    let c = cosf(radians)
    let s = sinf(radians)
    return simd_float4x4(columns: (
        SIMD4<Float>(c, 0, -s, 0),
        SIMD4<Float>(0, 1, 0, 0),
        SIMD4<Float>(s, 0, c, 0),
        SIMD4<Float>(0, 0, 0, 1)
    ))
}
