import Foundation
import simd

/// CPU copy of the wet-street functions in Shaders.metal: value noise, fbm
/// puddle mask, and animated rain ripple gradient. The self-test measures
/// puddle coverage, ripple bounds, and time variation. Keep this file and the
/// shader helpers in lockstep.
enum WetStreetMath {
    static func fract(_ value: Float) -> Float {
        value - floorf(value)
    }

    static func hash21(_ x: Float, _ y: Float) -> Float {
        // M28: precision-safe hash in lockstep with Shaders.metal.
        var px = fract(x * 0.1031)
        var py = fract(y * 0.1031)
        let pz = px
        let d = px * (py + 33.33) + py * (pz + 33.33) + pz * (px + 33.33)
        px += d
        py += d
        let fz = fract(pz + d)
        return fract((px + py) * fz)
    }

    static func valueNoise(_ x: Float, _ y: Float) -> Float {
        let ix = floorf(x)
        let iy = floorf(y)
        let fx = x - ix
        let fy = y - iy
        let ux = fx * fx * (3.0 - 2.0 * fx)
        let uy = fy * fy * (3.0 - 2.0 * fy)
        let a = hash21(ix, iy)
        let b = hash21(ix + 1.0, iy)
        let c = hash21(ix, iy + 1.0)
        let d = hash21(ix + 1.0, iy + 1.0)
        let top = a + (b - a) * ux
        let bottom = c + (d - c) * ux
        return top + (bottom - top) * uy
    }

    static func fbm(_ x: Float, _ y: Float) -> Float {
        0.5 * valueNoise(x, y)
            + 0.25 * valueNoise(x * 2.03 + 17.1, y * 2.03 + 9.7)
            + 0.125 * valueNoise(x * 4.01 + 3.7, y * 4.01 + 21.3)
    }

    static func smoothstep(_ edge0: Float, _ edge1: Float, _ value: Float) -> Float {
        guard edge1 > edge0 else { return value >= edge1 ? 1.0 : 0.0 }
        let t = min(max((value - edge0) / (edge1 - edge0), 0.0), 1.0)
        return t * t * (3.0 - 2.0 * t)
    }

    /// Puddle mask in 0...1 across world XZ. About 35% of the road is puddle.
    static func puddleMask(x: Float, z: Float) -> Float {
        guard x.isFinite, z.isFinite else { return 0.0 }
        let n = fbm(x * 0.11 + 3.7, z * 0.11 + 1.3)
        return smoothstep(0.40, 0.52, n)
    }

    /// XZ slope of the animated rain ripples. The shader tilts the puddle
    /// normal by this gradient times a small strength.
    static func rippleGradient(x: Float, z: Float, time: Float) -> SIMD2<Float> {
        guard x.isFinite, z.isFinite, time.isFinite else { return SIMD2<Float>(repeating: 0.0) }
        var grad = SIMD2<Float>(repeating: 0.0)
        let px = x * 0.65 + 7.3
        let pz = z * 0.65 + 3.1
        let cx = floorf(px)
        let cz = floorf(pz)
        for dy in -1...1 {
            for dx in -1...1 {
                let cxi = cx + Float(dx)
                let czi = cz + Float(dy)
                let h = hash21(cxi + 17.0, czi + 17.0)
                let ox = fract(hash21(cxi + 1.7, czi + 1.7))
                let oz = fract(hash21(cxi + 5.3, czi + 5.3))
                let ddx = px - (cxi + ox)
                let ddz = pz - (czi + oz)
                let dist = sqrtf(ddx * ddx + ddz * ddz)
                let age = fract(time * (0.9 + h * 0.8) + h * 7.0)
                let radius = age * 0.85
                let band = expf(-abs(dist - radius) * 26.0) * (1.0 - age)
                let wave = sinf((dist - radius) * 30.0) * band
                if dist > 0.001 {
                    grad.x += ddx / dist * wave
                    grad.y += ddz / dist * wave
                }
            }
        }
        return grad
    }
}
