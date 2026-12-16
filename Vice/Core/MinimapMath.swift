import Foundation
import simd

/// Projection helpers shared by the minimap view and the self-test. The whole
/// 1.2 km x 1.2 km district maps to a unit square with north (+Z) at the top.
enum MinimapMath {
    static func normalized(x: Float, z: Float) -> SIMD2<Float> {
        let safeX = x.isFinite ? x : 0.0
        let safeZ = z.isFinite ? z : 0.0
        let nx = min(max((safeX + CityPlan.halfExtent) / (CityPlan.halfExtent * 2.0), 0.0), 1.0)
        let ny = min(max(1.0 - (safeZ + CityPlan.halfExtent) / (CityPlan.halfExtent * 2.0), 0.0), 1.0)
        return SIMD2<Float>(nx, ny)
    }

    /// Player heading arrow in screen coordinates (x right, y down). Player
    /// forward is (sin(yaw), cos(yaw)) in world XZ; north maps to screen up.
    static func arrowDirection(yaw: Float) -> SIMD2<Float> {
        let y = yaw.isFinite ? yaw : 0.0
        return SIMD2<Float>(sinf(y), -cosf(y))
    }

    /// World point to a rectangular minimap area, in points.
    static func point(
        x: Float,
        z: Float,
        mapMinX: Float,
        mapMinY: Float,
        mapWidth: Float,
        mapHeight: Float
    ) -> SIMD2<Float> {
        let n = normalized(x: x, z: z)
        return SIMD2<Float>(mapMinX + n.x * mapWidth, mapMinY + n.y * mapHeight)
    }
}
