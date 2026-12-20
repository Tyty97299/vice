import Foundation
import simd

// M35: v1.25.0 (build 37). Graphics overhaul Phase 2 plus visible v1.24.0
// fixes: closed roofs on every cabin car, night streak removal, clear
// headlights, one-piece bumper cover, better characters and police uniforms,
// rebuilt world materials, a soft sunset sun and individual lit windows.
// All 278 M34 shots keep their ids, cameras and scenarios; 10 new M35
// close-ups join at m35_278 for 288 pictures.

enum M35Version {
    static let marketing = "1.25.0"
    static let build = 37
    static let label = "VICE 1.25.0 · M35"
    static let settingsLabel = "VICE 1.25.0 · BUILD 37"
    static let tag = "v1.25.0"
    static let ipaName = "Vice_v1.25.0.ipa"
    static let screenshotsName = "Vice_v1.25.0_screenshots.zip"
    static let displayName = "Vice 1.25.0 (37)"
    static let assetFolder = "M29Assets"
}

enum M35ReleaseRules {
    static let expectedBundleID = "com.tyty97299.vice"
    static let expectedMarketing = M35Version.marketing
    static let expectedBuild = String(M35Version.build)
    static let expectedIPAName = M35Version.ipaName
    static let expectedScreenshotsName = M35Version.screenshotsName
    static let minimumIPABytes = 100_000
    static let maximumIPABytes = 160 * 1024 * 1024
    static let minimumScreenshotZipBytes = 1_000_000
    static let maximumScreenshotZipBytes = 440 * 1024 * 1024
    static let expectedShotCount = M35SnapshotCatalog.expectedShotCount
    static let expectedAssetCount = 39
}

// MARK: - Roof rules

/// Shared closed-roof surface math for the M35 roof builder, the police white
/// roof patch and the headless self-test. u runs across the roof (-1...1),
/// t runs from the rear roof edge (0) to the front roof edge (1).
enum M35RoofRules {
    static func roofCenterCrown(u: Float) -> Float {
        let a = min(abs(u), 1.0)
        let dome = max(1.0 - powf(a, 1.8), 0.0)
        // M36: deeper roof crown so cabins read as curved, not flat slabs.
        return 0.058 * powf(dome, 0.80) - 0.022
    }

    static func roofEdgeLift(t: Float) -> Float {
        let c = min(max(t, 0.0), 1.0)
        return 0.012 * sinf(Float.pi * c)
    }

    static func roofScale(t: Float) -> Float {
        let c = min(max(t, 0.0), 1.0)
        // M36: stronger roof edge roll-in toward the window frames.
        return 0.930 + 0.070 * sinf(Float.pi * c)
    }

    static func roofPoint(
        u: Float, t: Float, zFT: Float, zRT: Float, wT: Float, yRoof: Float,
        L: Float, variant: M34DamagedVariant
    ) -> SIMD3<Float> {
        let lo = min(zFT, zRT)
        let hi = max(zFT, zRT)
        let tc = min(max(t, 0.0), 1.0)
        let z = lo + (hi - lo) * tc
        let dip = M34DentRules.roofDip(z: z, L: L, variant: variant)
        let x = u * wT * roofScale(t: tc)
        let y = yRoof + roofEdgeLift(t: tc) + roofCenterCrown(u: u) + dip
        return SIMD3<Float>(x, y, z)
    }

    /// Every kind that has a cabin gets a closed roof. Convertible, buggy
    /// and motorcycle are the only open vehicles.
    static let closedRoofKinds: [CarKind] = [
        .coupe, .sedan, .pickup, .muscle, .taxi, .van, .police, .suv
    ]

    static func requiresClosedRoof(_ kind: CarKind) -> Bool {
        closedRoofKinds.contains(kind)
    }

    static func isExplicitlyOpen(_ kind: CarKind) -> Bool {
        kind == .convertible || kind == .buggy || kind == .motorcycle
    }

    static func roofPanelCoversCabin(
        kind: CarKind, def: CarDefinition, roofY: Float, beltY: Float,
        cabinHalfWidth: Float, variant: M34DamagedVariant = .none
    ) -> Bool {
        guard requiresClosedRoof(kind) else { return true }
        let centre = roofPoint(u: 0.0, t: 0.5, zFT: 0.4, zRT: -0.8, wT: cabinHalfWidth, yRoof: roofY, L: def.halfLength, variant: variant)
        let edge = roofPoint(u: 1.0, t: 0.5, zFT: 0.4, zRT: -0.8, wT: cabinHalfWidth, yRoof: roofY, L: def.halfLength, variant: variant)
        return roofY > beltY + 0.25 && cabinHalfWidth > 0.45
            && centre.y > edge.y + 0.02 && edge.x >= cabinHalfWidth * 0.90
    }

    static func liningIsBelowSkin(_ variant: M34DamagedVariant = .none) -> Bool {
        let skin = roofPoint(u: 0.22, t: 0.5, zFT: 0.3, zRT: -0.9, wT: 0.70, yRoof: 1.20, L: 2.1, variant: variant)
        let lining = skin.y - 0.030
        return lining < skin.y - 0.012
    }
}

// MARK: - Headlight and bumper rules

enum M35HeadlightRules {
    static let reflectorBowls = 2
    static let lensFlag: Float = 34.0
    static let lensColor = SIMD3<Float>(0.62, 0.72, 0.80)
    static let lensAlpha: Float = 0.26
    static let housingColor = SIMD3<Float>(0.020, 0.023, 0.028)
    static let reflectorColor = SIMD3<Float>(0.21, 0.23, 0.26)
    static let bulbEmission: Float = 7.5
    static let ledEmission: Float = 8.5
    static let maxLensWidth: Float = 0.34
    static let maxLensHeight: Float = 0.14

    static func isLensFlag(_ flag: Float) -> Bool {
        abs(flag - lensFlag) < 0.5
    }

    static func clearLensValid() -> Bool {
        reflectorBowls == 2 && lensAlpha > 0.12 && lensAlpha < 0.45
            && maxLensWidth <= 0.40 && maxLensHeight <= 0.18
    }
}

enum M35BumperRules {
    /// Single continuous cover columns (front bow plus both wrapped corners).
    static let coverColumns = 27
    static let coverRows = 9
    static let cornerReturn: Float = 0.110
    static let maxLocalX: Float = 0.66
    static let minLocalZ: Float = -0.090
    static let maxLocalZ: Float = 0.082
    static let tornMinU: Float = 0.16
    static let tornMaxU: Float = 0.62

    static func shellPoint(u: Float, v: Float) -> SIMD3<Float> {
        let a = min(abs(u), 1.0)
        let cornerStart: Float = 0.72
        let x: Float
        let z: Float
        if abs(u) <= cornerStart {
            x = u * 0.54
            z = 0.082 - 0.045 * u * u
        } else {
            let t = min(max((abs(u) - cornerStart) / 0.48, 0.0), 1.0)
            let side: Float = u < 0 ? -1.0 : 1.0
            x = side * (cornerStart * 0.54 + 0.26 * t - 0.012 * t * t)
            z = (0.082 - 0.045 * cornerStart * cornerStart) - cornerReturn * t * t
        }
        let y = 0.074 - 0.148 * v
        _ = a
        return SIMD3<Float>(x, y, z)
    }

    static func isContinuousCover() -> Bool {
        let left = shellPoint(u: -1.20, v: 0.5)
        let right = shellPoint(u: 1.20, v: 0.5)
        let nose = shellPoint(u: 0.0, v: 0.5)
        return abs(left.x) <= maxLocalX && abs(right.x) <= maxLocalX
            && nose.z >= maxLocalZ && left.z >= minLocalZ && right.z >= minLocalZ
            && left.x < -0.40 && right.x > 0.40
    }
}

// MARK: - Phase 2 quality profiles

/// Phase 2 renderer profile. Low matches M34 Low: 8 legacy lights, cubemap
/// reflections, ACES and zero new passes. Medium/High enable SSGI, stronger
/// SSR with local probes, clustered local light shadows, light shafts and
/// layered distance fog.
struct M35QualityProfile: Equatable {
    let tier: String
    let lightCount: Int
    let clusteredLights: Bool
    let softShadowTaps: Int
    let shadowCascades: Int
    let reflectionMode: String
    let agxToneMap: Bool
    let clearcoatFlake: Bool
    let screenSpaceReflections: Bool
    let argumentTables: Bool
    let smokeBillboards: Bool
    let localProbes: Bool
    let giTaps: Int
    let giDenoise: Bool
    let ssrSteps: Int
    let ssrRefineSteps: Int
    let localProbeCount: Int
    let localShadowLights: Int
    let lightShaftDivisor: Int
    let lightShaftTaps: Int
    let distanceFog: Bool
    let worldMaterialDetail: Bool
    let extraPasses: Int

    static let low = M35QualityProfile(
        tier: "low", lightCount: 8, clusteredLights: false, softShadowTaps: 9,
        shadowCascades: 2, reflectionMode: "cubemap", agxToneMap: false,
        clearcoatFlake: false, screenSpaceReflections: false, argumentTables: false,
        smokeBillboards: true, localProbes: false, giTaps: 0, giDenoise: false,
        ssrSteps: 0, ssrRefineSteps: 0, localProbeCount: 0, localShadowLights: 0,
        lightShaftDivisor: 0, lightShaftTaps: 0, distanceFog: false,
        worldMaterialDetail: false, extraPasses: 0
    )
    static let medium = M35QualityProfile(
        tier: "medium", lightCount: 12, clusteredLights: true, softShadowTaps: 9,
        shadowCascades: 2, reflectionMode: "ssr+probes", agxToneMap: true,
        clearcoatFlake: true, screenSpaceReflections: true, argumentTables: true,
        smokeBillboards: true, localProbes: true, giTaps: 8, giDenoise: true,
        ssrSteps: 10, ssrRefineSteps: 2, localProbeCount: 4, localShadowLights: 2,
        lightShaftDivisor: 4, lightShaftTaps: 6, distanceFog: true,
        worldMaterialDetail: true, extraPasses: 2
    )
    static let high = M35QualityProfile(
        tier: "high", lightCount: 16, clusteredLights: true, softShadowTaps: 16,
        shadowCascades: 3, reflectionMode: "ssr+probes", agxToneMap: true,
        clearcoatFlake: true, screenSpaceReflections: true, argumentTables: true,
        smokeBillboards: true, localProbes: true, giTaps: 12, giDenoise: true,
        ssrSteps: 16, ssrRefineSteps: 4, localProbeCount: 8, localShadowLights: 4,
        lightShaftDivisor: 2, lightShaftTaps: 10, distanceFog: true,
        worldMaterialDetail: true, extraPasses: 2
    )

    static func profile(for quality: GraphicsQuality) -> M35QualityProfile {
        switch quality {
        case .low: return .low
        case .medium: return .medium
        case .high: return .high
        case .ultra: return .high
        }
    }

    static func allProfiles() -> [M35QualityProfile] { [low, medium, high] }

    static func lowMatchesCurrentWorkload() -> Bool {
        let m34 = M34QualityProfile.low
        return low.lightCount == m34.lightCount
            && low.clusteredLights == m34.clusteredLights
            && low.softShadowTaps == m34.softShadowTaps
            && low.shadowCascades == m34.shadowCascades
            && low.reflectionMode == m34.reflectionMode
            && low.agxToneMap == m34.agxToneMap
            && low.clearcoatFlake == m34.clearcoatFlake
            && low.screenSpaceReflections == m34.screenSpaceReflections
            && low.argumentTables == m34.argumentTables
            && low.smokeBillboards == m34.smokeBillboards
            && low.localProbes == m34.localProbes
            && low.giTaps == 0 && !low.giDenoise
            && low.ssrSteps == 0 && low.localProbeCount == 0
            && low.localShadowLights == 0 && low.lightShaftDivisor == 0
            && low.lightShaftTaps == 0 && !low.distanceFog
            && !low.worldMaterialDetail && low.extraPasses == 0
    }

    static func hasCompleteFallbacks() -> Bool {
        allProfiles().allSatisfy { p in
            p.lightCount >= 8 && p.shadowCascades >= 2
                && (p.screenSpaceReflections || p.reflectionMode == "cubemap")
                && (p.giTaps == 0 || (p.giDenoise && p.giTaps >= 8))
        }
    }

    static func allTiersValid() -> Bool {
        lowMatchesCurrentWorkload()
            && medium.giTaps == 8 && medium.localProbeCount == 4 && medium.localShadowLights == 2
            && medium.lightShaftDivisor == 4 && medium.ssrSteps == 10
            && high.giTaps == 12 && high.localProbeCount == 8 && high.localShadowLights == 4
            && high.lightShaftDivisor == 2 && high.ssrSteps == 16
            && hasCompleteFallbacks()
    }
}

// MARK: - Phase 2 GPU tables (lockstep with Shaders.metal)

/// GI kernel constants. 176 bytes: 2 matrices, camera position, 3 params.
struct M35GIUniforms {
    var invViewProjection: simd_float4x4
    var viewProjection: simd_float4x4
    var cameraPosition: SIMD4<Float>
    /// x fullW, y fullH, z giW, w giH
    var params0: SIMD4<Float>
    /// x time, y world radius, z strength, w taps
    var params1: SIMD4<Float>
    /// x near, y far, z normal bias, w unused
    var params2: SIMD4<Float>

    init() {
        invViewProjection = matrix_identity_float4x4
        viewProjection = matrix_identity_float4x4
        cameraPosition = SIMD4<Float>(repeating: 0)
        params0 = SIMD4<Float>(repeating: 0)
        params1 = SIMD4<Float>(repeating: 0)
        params2 = SIMD4<Float>(repeating: 0)
    }
}

/// Local reflection probe. Lockstep with `M35Probe` in Shaders.metal.
struct M35Probe {
    var positionRadius: SIMD4<Float>
    var colorStrength: SIMD4<Float>
}

/// Probe table for SSR fallback and coat reflection. Lockstep with
/// `M35ProbeTable` in Shaders.metal: params = (count, ssrSteps, refineSteps, enabled).
struct M35ProbeTable {
    var probes: (
        M35Probe, M35Probe, M35Probe, M35Probe,
        M35Probe, M35Probe, M35Probe, M35Probe
    )
    var params: SIMD4<Float>

    init() {
        let z = M35Probe(positionRadius: SIMD4<Float>(repeating: 0), colorStrength: SIMD4<Float>(repeating: 0))
        probes = (z, z, z, z, z, z, z, z)
        params = SIMD4<Float>(repeating: 0)
    }
}

enum M35ProbeRules {
    static let maxProbes = 8
    static let mediumCount = 4
    static let highCount = 8
    static let blendCount = 2

    /// Hero street probes across the downtown and promenade grid.
    static let all: [M35Probe] = [
        M35Probe(positionRadius: SIMD4<Float>(0.0, 2.2, -330.0, 34.0), colorStrength: SIMD4<Float>(1.00, 0.62, 0.34, 0.55)),
        M35Probe(positionRadius: SIMD4<Float>(-30.0, 2.2, -462.0, 34.0), colorStrength: SIMD4<Float>(0.22, 0.72, 1.00, 0.50)),
        M35Probe(positionRadius: SIMD4<Float>(-44.0, 2.2, -490.0, 34.0), colorStrength: SIMD4<Float>(1.00, 0.26, 0.66, 0.55)),
        M35Probe(positionRadius: SIMD4<Float>(-12.0, 2.2, -440.0, 34.0), colorStrength: SIMD4<Float>(1.00, 0.74, 0.44, 0.45)),
        M35Probe(positionRadius: SIMD4<Float>(30.0, 2.2, -390.0, 34.0), colorStrength: SIMD4<Float>(0.36, 0.78, 1.00, 0.42)),
        M35Probe(positionRadius: SIMD4<Float>(-60.0, 2.2, -420.0, 34.0), colorStrength: SIMD4<Float>(1.00, 0.50, 0.30, 0.48)),
        M35Probe(positionRadius: SIMD4<Float>(12.0, 2.2, -300.0, 34.0), colorStrength: SIMD4<Float>(0.95, 0.32, 0.62, 0.40)),
        M35Probe(positionRadius: SIMD4<Float>(-20.0, 2.2, -510.0, 34.0), colorStrength: SIMD4<Float>(0.50, 0.64, 0.90, 0.48))
    ]

    static func build(profile: M35QualityProfile, nightFactor: Float, eye: SIMD3<Float>) -> M35ProbeTable {
        var table = M35ProbeTable()
        let count = min(max(profile.localProbeCount, 0), maxProbes)
        let night = min(max(nightFactor, 0.0), 1.0)
        let candidates = all.sorted { a, b in
            simd_distance(SIMD2<Float>(a.positionRadius.x, a.positionRadius.z), SIMD2<Float>(eye.x, eye.z))
                < simd_distance(SIMD2<Float>(b.positionRadius.x, b.positionRadius.z), SIMD2<Float>(eye.x, eye.z))
        }
        let list = Array(candidates.prefix(count))
        let strength = M35ProbeRules.dayNightStrength(nightFactor: night)
        func probe(_ p: M35Probe) -> M35Probe {
            var q = p
            let c = p.colorStrength
            let warmDay = SIMD3<Float>(0.78, 0.84, 0.95)
            let mixed = warmDay + (SIMD3<Float>(c.x, c.y, c.z) - warmDay) * (0.35 + 0.65 * night)
            q.colorStrength = SIMD4<Float>(mixed.x, mixed.y, mixed.z, c.w * strength)
            return q
        }
        let zero = probe(M35Probe(positionRadius: SIMD4<Float>(repeating: 0), colorStrength: SIMD4<Float>(repeating: 0)))
        var z = zero
        z.positionRadius.w = 0
        z.colorStrength = SIMD4<Float>(repeating: 0)
        let p: [M35Probe] = [0, 1, 2, 3, 4, 5, 6, 7].map { i in
            i < list.count ? probe(list[i]) : z
        }
        table.probes = (p[0], p[1], p[2], p[3], p[4], p[5], p[6], p[7])
        table.params = SIMD4<Float>(Float(count), Float(profile.ssrSteps), Float(profile.ssrRefineSteps), profile.localProbes ? 1.0 : 0.0)
        return table
    }

    static func dayNightStrength(nightFactor: Float) -> Float {
        let n = min(max(nightFactor, 0.0), 1.0)
        return 0.22 + 0.78 * n
    }

    static func nearestTwo(point: SIMD3<Float>, probes: [M35Probe]) -> [(Int, Float)] {
        let ranked = probes.enumerated().map { (index, p) -> (Int, Float) in
            let d = simd_distance(SIMD3<Float>(p.positionRadius.x, p.positionRadius.y, p.positionRadius.z), point)
            let r = max(p.positionRadius.w, 0.5)
            let w = max(0.0, 1.0 - d / r)
            return (index, w * w * (3.0 - 2.0 * w))
        }.sorted { $0.1 > $1.1 }
        return Array(ranked.prefix(blendCount))
    }
}

/// Clustered local light shadow table. Lockstep with
/// `M35LightShadowTable` in Shaders.metal: 4 matrices, 4 params entries.
/// params = (lightIndex, bias, strength, enabled).
struct M35LightShadowTable {
    var matrices: (simd_float4x4, simd_float4x4, simd_float4x4, simd_float4x4)
    var params: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>)

    init() {
        let m = matrix_identity_float4x4
        matrices = (m, m, m, m)
        let p = SIMD4<Float>(0, 0, 0, 0)
        params = (p, p, p, p)
    }
}

enum M35ShadowRules {
    static let maxLocalLights = 4
    static let tileSize = 256
    static let bias: Float = 0.0015
    static let strength: Float = 0.55

    static func lookAt(eye: SIMD3<Float>, target: SIMD3<Float>, up: SIMD3<Float>) -> simd_float4x4 {
        let f = simd_normalize(target - eye)
        let s = simd_normalize(simd_cross(f, up))
        let u = simd_cross(s, f)
        let r0 = SIMD4<Float>(s.x, u.x, -f.x, 0)
        let r1 = SIMD4<Float>(s.y, u.y, -f.y, 0)
        let r2 = SIMD4<Float>(s.z, u.z, -f.z, 0)
        let r3 = SIMD4<Float>(-simd_dot(s, eye), -simd_dot(u, eye), simd_dot(f, eye), 1)
        return simd_float4x4(columns: (r0, r1, r2, r3))
    }

    static func perspective(fovY: Float, aspect: Float, near: Float, far: Float) -> simd_float4x4 {
        let ys = 1.0 / tanf(fovY * 0.5)
        let xs = ys / max(aspect, 0.01)
        let zs = far / max(far - near, 0.001)
        let r0 = SIMD4<Float>(xs, 0, 0, 0)
        let r1 = SIMD4<Float>(0, ys, 0, 0)
        let r2 = SIMD4<Float>(0, 0, zs, 1)
        let r3 = SIMD4<Float>(0, 0, -near * zs, 0)
        return simd_float4x4(columns: (r0, r1, r2, r3))
    }

    /// One perspective tile aimed from a local light toward the look target.
    static func localLightViewProjection(
        lightPosition: SIMD3<Float>, target: SIMD3<Float>, radius: Float
    ) -> simd_float4x4 {
        let dir = target - lightPosition
        let dist = max(simd_length(dir), 0.2)
        let up = abs(simd_normalize(dir).y) > 0.95 ? SIMD3<Float>(0, 0, 1) : SIMD3<Float>(0, 1, 0)
        let view = lookAt(eye: lightPosition, target: target, up: up)
        let near = max(0.12, dist - radius * 1.20)
        let far = max(near + 1.0, dist + radius * 1.20)
        let proj = perspective(fovY: 1.75, aspect: 1.0, near: near, far: far)
        return proj * view
    }

    static func selectLights(_ lights: [M34Light], camera: SIMD3<Float>, count: Int) -> [Int] {
        let ranked = lights.enumerated().map { (index, l) -> (Int, Float) in
            (index, simd_distance(l.position, camera) - l.intensity * 1.5)
        }.sorted { $0.1 < $1.1 }
        return Array(ranked.prefix(min(max(count, 0), maxLocalLights)).map { $0.0 })
    }

    static func build(lights: [M34Light], camera: SIMD3<Float>, count: Int) -> M35LightShadowTable {
        var table = M35LightShadowTable()
        let selected = selectLights(lights, camera: camera, count: count)
        var matrices: [simd_float4x4] = []
        var params: [SIMD4<Float>] = []
        for index in selected {
            guard index >= 0, index < lights.count else { continue }
            let l = lights[index]
            let target = camera + (l.position - camera) * 0.35
            matrices.append(localLightViewProjection(lightPosition: l.position, target: target, radius: l.radius))
            params.append(SIMD4<Float>(Float(index), bias, strength, 1.0))
        }
        let identity = matrix_identity_float4x4
        let disabled = SIMD4<Float>(0, bias, 0, 0)
        while matrices.count < maxLocalLights {
            matrices.append(identity)
            params.append(disabled)
        }
        table.matrices = (matrices[0], matrices[1], matrices[2], matrices[3])
        table.params = (params[0], params[1], params[2], params[3])
        return table
    }
}

/// Parameters for the Phase 2 tone-map extras. 32 bytes, bound at buffer(1).
/// params0 = GI strength, GI enabled, shaft strength, shaft taps.
/// params1 = distance fog strength, m35 high flag, unused, unused.
struct M35PostUniforms {
    var params0: SIMD4<Float>
    var params1: SIMD4<Float>
}

enum M35PostRules {
    static func giStrength(profile: M35QualityProfile) -> Float {
        switch profile.tier {
        case "medium": return 0.38
        case "high": return 0.55
        default: return 0.0
        }
    }

    static func shaftStrength(profile: M35QualityProfile, nightFactor: Float, sunElevation: Float) -> Float {
        guard profile.lightShaftTaps > 0 else { return 0.0 }
        let dusk = expf(-powf((sunElevation - 0.10) / 0.22, 2.0))
        let clear = 1.0 - 0.55 * min(max(nightFactor * 0.3, 0.0), 1.0)
        return profile.tier == "high" ? 0.34 * dusk * clear : 0.24 * dusk * clear
    }

    static func build(profile: M35QualityProfile, nightFactor: Float, sunElevation: Float) -> M35PostUniforms {
        let enabled: Float = profile.giTaps > 0 ? 1.0 : 0.0
        return M35PostUniforms(
            params0: SIMD4<Float>(
                giStrength(profile: profile), enabled,
                shaftStrength(profile: profile, nightFactor: nightFactor, sunElevation: sunElevation),
                Float(profile.lightShaftTaps)
            ),
            params1: SIMD4<Float>(profile.distanceFog ? 1.0 : 0.0, profile.tier == "high" ? 1.0 : 0.0, 0, 0)
        )
    }

    static func lowIsNoOp() -> Bool {
        let p = M35PostUniforms(
            params0: SIMD4<Float>(giStrength(profile: .low), 0, shaftStrength(profile: .low, nightFactor: 0.5, sunElevation: 0.1), 0),
            params1: SIMD4<Float>(0, 0, 0, 0)
        )
        return p.params0.x == 0 && p.params0.z == 0 && p.params0.w == 0 && p.params1.x == 0
    }
}

// MARK: - M35 snapshot catalog

enum M35SnapshotCatalog {
    static let width = 1280
    static let height = 720
    static let width3D = M30SnapshotCatalog.width3D
    static let height3D = M30SnapshotCatalog.height3D
    static let inherited3DCount = M34SnapshotCatalog.shots.count
    static let inheritedUICount = M34SnapshotCatalog.uiShots.count
    static let extra3DCount = 10
    static let totalCount = inherited3DCount + inheritedUICount + extra3DCount
    static let expectedShotCount = 288
    static let groups: [String] = M34SnapshotCatalog.groups + ["m35Roof", "m35CloseUp", "m35Material", "m35Sunset"]
    static let firstM35Index = 278

    static let m35ShotIDs: [String] = [
        "m35_278_sedan_roof_three_quarter",
        "m35_279_coupe_roof_three_quarter",
        "m35_280_suv_roof_three_quarter",
        "m35_281_police_cruiser_close",
        "m35_282_working_headlight_close",
        "m35_283_damaged_headlight_cracked_lens",
        "m35_284_sidewalk_material_close",
        "m35_285_road_material_close",
        "m35_286_sunset_skyline",
        "m35_287_night_smoke_streak_check"
    ]

    static let extra3DShots: [M24SnapshotShot] = buildExtra3DShots()
    static let extraUIShots: [M30UIShot] = []
    static let shots: [M24SnapshotShot] = M34SnapshotCatalog.shots + extra3DShots
    static let uiShots: [M30UIShot] = M34SnapshotCatalog.uiShots
    static let shotCount = totalCount

    static func allImageIDs() -> [String] { shots.map { $0.id } + uiShots.map { $0.id } }
    static func allIDsAreUnique() -> Bool {
        let ids = allImageIDs()
        return Set(ids).count == ids.count
    }
    static func m35Shots() -> [M24SnapshotShot] { shots.filter { $0.id.hasPrefix("m35_") } }
    static func shots(inGroup group: String) -> [M24SnapshotShot] { shots.filter { $0.group == group } }
    static func shot(at index: Int) -> M24SnapshotShot? {
        guard index >= 0, index < shots.count else { return nil }
        return shots[index]
    }
    static func shotIndex(forID id: String) -> Int? { shots.firstIndex { $0.id == id } }

    static func inheritedIDsUnchanged() -> Bool {
        guard M34SnapshotCatalog.shots.count <= shots.count else { return false }
        for (i, old) in M34SnapshotCatalog.shots.enumerated() {
            let new = shots[i]
            if old.id != new.id || old.camera != new.camera || old.target != new.target
                || old.fovDegrees != new.fovDegrees || old.timeOfDay != new.timeOfDay
                || old.rain != new.rain || old.cars.count != new.cars.count {
                return false
            }
        }
        return uiShots.map { $0.id } == M34SnapshotCatalog.uiShots.map { $0.id }
    }

    private static func makeShot(
        index: Int, name: String, group: String, focus: String, midday: Float,
        rain: Float = 0.0, camera: SIMD3<Float>, target: SIMD3<Float>, fov: Float,
        cars: [M24HeroCar] = [], peds: [M24HeroPed] = [], props: [M24HeroProp] = []
    ) -> M24SnapshotShot {
        let night = DayNightCycle.nightFactor(atTime: midday)
        let elevation = DayNightCycle.sunElevation(atTime: midday)
        return M24SnapshotShot(
            index: index, id: String(format: "m35_%03d_%@", index, name),
            group: group, district: group, focus: focus,
            timeOfDay: midday, nightFactor: night, sunElevation: elevation,
            rain: rain, camera: camera, target: target, fovDegrees: fov,
            quality: "high", debugView: 0, cars: cars, peds: peds, props: props
        )
    }

    private static func buildExtra3DShots() -> [M24SnapshotShot] {
        var out: [M24SnapshotShot] = []
        var index = firstM35Index
        let day = M29SnapshotCatalog.timesOfDay[2]
        let sunset = M29SnapshotCatalog.timesOfDay[5]
        let dusk = M29SnapshotCatalog.timesOfDay[6]
        let night = M29SnapshotCatalog.timesOfDay[7]
        let tint = M29SnapshotCatalog.pedTints[0]
        let y: Float = 0.16
        let baseX: Float = -30.0
        let baseZ: Float = -472.0
        let sedanKind = CarKind.sedan.rawValue
        let coupeKind = CarKind.coupe.rawValue
        let suvKind = CarKind.suv.rawValue
        let policeKind = CarKind.police.rawValue

        // 278-280: closed roofs from a raised three-quarter view.
        let sedan = M24HeroCar(x: baseX, z: baseZ, y: 0.0, yaw: 0.28, kind: sedanKind)
        out.append(makeShot(
            index: index, name: "sedan_roof_three_quarter", group: "m35Roof", focus: "m35SedanRoof",
            midday: day, camera: SIMD3<Float>(baseX + 3.1, 2.45, baseZ + 3.55),
            target: SIMD3<Float>(baseX + 0.05, 1.02, baseZ + 0.10), fov: 35, cars: [sedan]
        )); index += 1
        let coupe = M24HeroCar(x: baseX, z: baseZ, y: 0.0, yaw: 0.28, kind: coupeKind)
        out.append(makeShot(
            index: index, name: "coupe_roof_three_quarter", group: "m35Roof", focus: "m35CoupeRoof",
            midday: day, camera: SIMD3<Float>(baseX + 3.0, 2.25, baseZ + 3.35),
            target: SIMD3<Float>(baseX + 0.05, 0.95, baseZ + 0.05), fov: 35, cars: [coupe]
        )); index += 1
        let suv = M24HeroCar(x: baseX, z: baseZ, y: 0.0, yaw: 0.26, kind: suvKind)
        out.append(makeShot(
            index: index, name: "suv_roof_three_quarter", group: "m35Roof", focus: "m35SuvRoof",
            midday: day, camera: SIMD3<Float>(baseX + 3.5, 2.85, baseZ + 3.95),
            target: SIMD3<Float>(baseX + 0.05, 1.18, baseZ + 0.05), fov: 36, cars: [suv]
        )); index += 1

        // 281: police cruiser close-up (white roof, livery, light bar).
        let cruiser = M24HeroCar(x: baseX, z: baseZ, y: 0.0, yaw: 0.25, kind: policeKind, police: true)
        out.append(makeShot(
            index: index, name: "police_cruiser_close", group: "m35Roof", focus: "m35PoliceCruiser",
            midday: day, camera: SIMD3<Float>(baseX + 3.25, 2.25, baseZ + 3.65),
            target: SIMD3<Float>(baseX + 0.05, 1.02, baseZ + 0.15), fov: 36, cars: [cruiser]
        )); index += 1

        // 282: working headlight close-up at dusk so the LED shape is lit.
        let lampCar = M24HeroCar(x: baseX, z: baseZ, y: 0.0, yaw: 0.0, kind: sedanKind)
        out.append(makeShot(
            index: index, name: "working_headlight_close", group: "m35CloseUp", focus: "m35WorkingHeadlight",
            midday: dusk, camera: SIMD3<Float>(baseX + 1.52, 0.94, baseZ + 3.12),
            target: SIMD3<Float>(baseX + 0.59, 0.68, baseZ + 1.86), fov: 27, cars: [lampCar]
        )); index += 1

        // 283: damaged headlight with cracked lens, chips and exposed bowls.
        let damagedLampCar = M24HeroCar(
            x: baseX, z: baseZ, y: 0.0, yaw: 0.0, kind: sedanKind,
            damage: 0.16, front: 0.92, rear: 0.10, left: 0.22, right: 0.18, roof: 0.10
        )
        out.append(makeShot(
            index: index, name: "damaged_headlight_cracked_lens", group: "m35CloseUp", focus: "m35DamagedHeadlight",
            midday: day, camera: SIMD3<Float>(baseX + 1.05, 0.84, baseZ + 2.72),
            target: SIMD3<Float>(baseX + 0.61, 0.68, baseZ + 1.90), fov: 26, cars: [damagedLampCar]
        )); index += 1

        // 284: sidewalk material close-up on the block corner.
        out.append(makeShot(
            index: index, name: "sidewalk_material_close", group: "m35Material", focus: "m35SidewalkMaterial",
            midday: day, camera: SIMD3<Float>(-9.4, 1.55, -349.2),
            target: SIMD3<Float>(-9.6, 0.16, -345.2), fov: 52
        )); index += 1

        // 285: road material close-up looking along a downtown lane.
        let roadCar = M24HeroCar(x: 1.85, z: -304.5, y: 0.0, yaw: Float.pi, kind: sedanKind)
        out.append(makeShot(
            index: index, name: "road_material_close", group: "m35Material", focus: "m35RoadMaterial",
            midday: day, camera: SIMD3<Float>(1.9, 1.32, -311.4),
            target: SIMD3<Float>(0.0, 0.02, -303.8), fov: 54, cars: [roadCar]
        )); index += 1

        // 286: soft sunset sun, horizon haze and individual lit windows.
        out.append(makeShot(
            index: index, name: "sunset_skyline", group: "m35Sunset", focus: "m35SunsetSkyline",
            midday: sunset, camera: SIMD3<Float>(-33.0, 3.4, -466.0),
            target: SIMD3<Float>(-22.0, 16.0, -560.0), fov: 50
        )); index += 1

        // 287: night smoke streak check at the original m34_255 camera.
        let smokeCar = M24HeroCar(x: baseX + 2.0, z: baseZ - 0.4, y: 0.0, yaw: 0.0, kind: coupeKind)
        out.append(makeShot(
            index: index, name: "night_smoke_streak_check", group: "m35CloseUp", focus: "m35NightStreakCheck",
            midday: night, camera: SIMD3<Float>(baseX + 4.30, 0.78, baseZ - 2.85),
            target: SIMD3<Float>(baseX + 2.55, 0.58, baseZ - 1.30), fov: 36, cars: [smokeCar]
        )); index += 1
        _ = tint
        _ = y
        return out
    }

    static func smokePuffs(for shotID: String) -> [M34SmokePuffInstance] {
        if shotID == "m35_287_night_smoke_streak_check" || shotID == "m34_255_smoke_tire_night_close"
            || shotID == "m33_231_smoke_tire_night" {
            return M34SmokeRules.puffs(kind: .tire, origin: SIMD3<Float>(-27.15, 0.12, -473.65), time: 1.55, seed: 9)
        }
        return M34SnapshotCatalog.smokePuffs(for: shotID)
    }

    static func catalogIsValid() -> Bool {
        totalCount == 288 && inheritedIDsUnchanged() && allIDsAreUnique()
            && m35Shots().count == extra3DCount && firstM35Index == 278
    }
}
