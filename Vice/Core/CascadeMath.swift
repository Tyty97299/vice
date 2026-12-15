import Foundation
import simd

/// Fitted cascaded shadow map data for one frame.
struct CascadeSetup {
    /// Number of active cascades (1...3).
    let count: Int
    /// x, y, z: far distance of each cascade in metres. w: cascade count.
    let splits: SIMD4<Float>
    /// x, y, z: 1 / resolution for each cascade. w: zero.
    let texelSizes: SIMD4<Float>
    /// Always three matrices. Unused entries repeat the last active cascade.
    let matrices: [simd_float4x4]
    /// Resolution for each active cascade.
    let resolutions: [Int]
}

/// Pure math for cascaded shadow maps: practical split scheme, frustum slice
/// fitting, orthographic projection, and texel snapping.
enum CascadeMath {
    static let maxCascades = 3

    /// Practical split scheme (log/linear blend). Returns one far distance per
    /// cascade, in metres, increasing and ending at `far`.
    static func splitDistances(
        near: Float,
        far: Float,
        cascadeCount: Int,
        lambda: Float
    ) -> [Float] {
        let count = max(1, min(maxCascades, cascadeCount))
        let safeNear = max(near, 0.01)
        let safeFar = max(far, safeNear + 0.01)
        let blend = min(max(lambda, 0.0), 1.0)

        var splits: [Float] = []
        splits.reserveCapacity(count)
        for index in 1...count {
            let p = Float(index) / Float(count)
            let logSplit = safeNear * powf(safeFar / safeNear, p)
            let linearSplit = safeNear + (safeFar - safeNear) * p
            splits.append(logSplit * blend + linearSplit * (1.0 - blend))
        }
        return splits
    }

    /// Orthographic projection for light-space points. View space looks down
    /// -Z, so distance from the light eye is `-viewZ`. Maps distances
    /// `nearDistance...farDistance` to Metal depth `0...1`.
    static func orthographicMatrix(
        halfExtent: Float,
        centerX: Float,
        centerY: Float,
        nearDistance: Float,
        farDistance: Float
    ) -> simd_float4x4 {
        let r = max(halfExtent, 0.001)
        let nearZ = max(nearDistance, 0.001)
        let farZ = max(farDistance, nearZ + 0.001)
        let depth = farZ - nearZ
        return simd_float4x4(columns: (
            SIMD4<Float>(1.0 / r, 0.0, 0.0, 0.0),
            SIMD4<Float>(0.0, 1.0 / r, 0.0, 0.0),
            SIMD4<Float>(0.0, 0.0, -1.0 / depth, 0.0),
            SIMD4<Float>(-centerX / r, -centerY / r, -nearZ / depth, 1.0)
        ))
    }

    /// Snaps a light-space centre coordinate to a whole texel. Snapping the
    /// centre while keeping the half-extent quantized stops shadow edges from
    /// crawling as the camera orbits.
    static func snapToTexel(_ value: Float, texelWorld: Float) -> Float {
        guard value.isFinite, texelWorld.isFinite, texelWorld > 0.0 else { return value }
        let snapped = (value / texelWorld).rounded() * texelWorld
        return snapped.isFinite ? snapped : value
    }

    /// Fits each cascade to the camera frustum slice, snaps the light-space
    /// center to whole shadow texels, and returns light view-projection
    /// matrices. `lightDirection` points from the scene TO the light.
    static func fitCascades(
        cameraPosition: SIMD3<Float>,
        cameraRight: SIMD3<Float>,
        cameraUp: SIMD3<Float>,
        cameraForward: SIMD3<Float>,
        fovYRadians: Float,
        aspect: Float,
        nearPlane: Float,
        shadowDistance: Float,
        lambda: Float,
        lightDirection: SIMD3<Float>,
        resolutions: [Int]
    ) -> CascadeSetup {
        let requestedCount = max(1, min(maxCascades, resolutions.count))
        let safeResolutions: [Int] = (0..<requestedCount).map { index in
            let raw = resolutions[min(index, resolutions.count - 1)]
            return max(256, raw)
        }

        let safeNear = max(nearPlane, 0.01)
        let safeFar = max(shadowDistance, safeNear + 4.0)
        let splits = splitDistances(near: safeNear, far: safeFar, cascadeCount: requestedCount, lambda: lambda)

        let forward = normalize(cameraForward, fallback: SIMD3<Float>(0.0, 0.0, -1.0))
        let right = normalize(cameraRight, fallback: SIMD3<Float>(1.0, 0.0, 0.0))
        let up = normalize(cameraUp, fallback: SIMD3<Float>(0.0, 1.0, 0.0))
        let lightDir = normalize(lightDirection, fallback: SIMD3<Float>(0.0, 1.0, 0.0))
        let tanHalfFov = max(tanf(fovYRadians * 0.5), 0.05)
        let safeAspect = max(aspect, 0.25)

        let lightDistance: Float = 90.0
        let lightNear: Float = 1.0
        let lightFar: Float = 220.0
        let worldUp = SIMD3<Float>(0.0, 1.0, 0.0)
        let lightUp: SIMD3<Float> = abs(simd_dot(lightDir, worldUp)) > 0.99
            ? SIMD3<Float>(0.0, 0.0, 1.0)
            : worldUp

        var matrices: [simd_float4x4] = []
        matrices.reserveCapacity(maxCascades)
        var inverseRes = SIMD4<Float>(repeating: 0.0)

        var previousSplit = safeNear
        for index in 0..<requestedCount {
            let split = splits[index]
            let sliceNear = max(previousSplit, safeNear)
            let sliceFar = max(split, sliceNear + 0.5)

            var corners: [SIMD3<Float>] = []
            corners.reserveCapacity(8)
            for distance in [sliceNear, sliceFar] {
                let halfWidth = distance * tanHalfFov * safeAspect
                let halfHeight = distance * tanHalfFov
                for xSign in [Float(-1.0), Float(1.0)] {
                    for ySign in [Float(-1.0), Float(1.0)] {
                        corners.append(
                            cameraPosition
                                + right * (xSign * halfWidth)
                                + up * (ySign * halfHeight)
                                + forward * distance
                        )
                    }
                }
            }

            var center = SIMD3<Float>(repeating: 0.0)
            for corner in corners {
                center += corner
            }
            center /= Float(corners.count)

            let eye = center + lightDir * lightDistance
            let lightView = makeLookAt(eye: eye, target: center, up: lightUp)

            var minX = Float.greatestFiniteMagnitude
            var maxX = -Float.greatestFiniteMagnitude
            var minY = Float.greatestFiniteMagnitude
            var maxY = -Float.greatestFiniteMagnitude
            for corner in corners {
                let p = lightView * SIMD4<Float>(corner.x, corner.y, corner.z, 1.0)
                minX = min(minX, p.x)
                maxX = max(maxX, p.x)
                minY = min(minY, p.y)
                maxY = max(maxY, p.y)
            }

            let extentX = max(maxX - minX, 0.1)
            let extentY = max(maxY - minY, 0.1)
            // Quantize the half-extent upward in 0.25 m steps so the texel
            // world size stays constant while the camera orbit moves.
            let halfNeeded = max(extentX, extentY) * 0.5
            let halfExtent = max(0.5, ceil(halfNeeded * 4.0) / 4.0)

            let resolution = safeResolutions[index]
            let texelWorld = (2.0 * halfExtent) / Float(resolution)
            let centerX = snapToTexel((minX + maxX) * 0.5, texelWorld: texelWorld)
            let centerY = snapToTexel((minY + maxY) * 0.5, texelWorld: texelWorld)

            let projection = orthographicMatrix(
                halfExtent: halfExtent,
                centerX: centerX,
                centerY: centerY,
                nearDistance: lightNear,
                farDistance: lightFar
            )
            matrices.append(projection * lightView)
            inverseRes[index] = 1.0 / Float(resolution)
            previousSplit = split
        }

        // Pad to three entries so uploads always have the same layout.
        let lastMatrix = matrices.last ?? matrix_identity_float4x4
        while matrices.count < maxCascades {
            matrices.append(lastMatrix)
        }

        let split0 = splits[0]
        let split1 = requestedCount > 1 ? splits[1] : split0
        let split2 = requestedCount > 2 ? splits[2] : split1
        let splits4 = SIMD4<Float>(split0, split1, split2, Float(requestedCount))

        let inv0 = inverseRes[0]
        let inv1 = requestedCount > 1 ? inverseRes[1] : inv0
        let inv2 = requestedCount > 2 ? inverseRes[2] : inv1
        let texelSizes = SIMD4<Float>(inv0, inv1, inv2, 0.0)

        return CascadeSetup(
            count: requestedCount,
            splits: splits4,
            texelSizes: texelSizes,
            matrices: matrices,
            resolutions: safeResolutions
        )
    }

    private static func normalize(_ vector: SIMD3<Float>, fallback: SIMD3<Float>) -> SIMD3<Float> {
        let length = simd_length(vector)
        guard length > 0.0001, length.isFinite else { return fallback }
        return vector / length
    }
}
