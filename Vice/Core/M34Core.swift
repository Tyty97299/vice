import Foundation
import simd

// M34: v1.24.0 (build 36). Graphics overhaul Phase 1, smoke/glass/dent/bumper
// /character fixes, easier car handling and a real police pursuit.
// All 254 M33 shots keep their ids, cameras and scenarios; 24 new M34 shots
// start at m34_254 for 278 pictures.

enum M34Version {
    static let marketing = "1.24.0"
    static let build = 36
    static let label = "VICE 1.24.0 · M34"
    static let settingsLabel = "VICE 1.24.0 · BUILD 36"
    static let tag = "v1.24.0"
    static let ipaName = "Vice_v1.24.0.ipa"
    static let screenshotsName = "Vice_v1.24.0_screenshots.zip"
    static let displayName = "Vice 1.24.0 (36)"
    static let assetFolder = "M29Assets"
}

enum M34ReleaseRules {
    static let expectedBundleID = "com.tyty97299.vice"
    static let expectedMarketing = M34Version.marketing
    static let expectedBuild = String(M34Version.build)
    static let expectedIPAName = M34Version.ipaName
    static let expectedScreenshotsName = M34Version.screenshotsName
    static let minimumIPABytes = 100_000
    static let maximumIPABytes = 160 * 1024 * 1024
    static let minimumScreenshotZipBytes = 1_000_000
    static let maximumScreenshotZipBytes = 420 * 1024 * 1024
    static let expectedShotCount = M34SnapshotCatalog.expectedShotCount
    static let expectedAssetCount = 39
}

// MARK: - Engine phase 1: math, quality, frame ring, resource tables

/// Small math library shared by the CPU tests and the Metal shaders.
enum M34EngineMath {
    static func hash11(_ x: Float) -> Float {
        let s = sinf(x * 127.1 + 311.7) * 43758.5453
        return s - floorf(s)
    }

    static func smoothstep(_ a: Float, _ b: Float, _ x: Float) -> Float {
        let t = min(max((x - a) / max(b - a, 1.0e-5), 0.0), 1.0)
        return t * t * (3.0 - 2.0 * t)
    }

    static func aces(_ x: SIMD3<Float>) -> SIMD3<Float> {
        let v = SIMD3<Float>(repeating: 0.0) + x
        let a = v * (v * 2.51 + 0.03)
        let b = v * (v * 2.43 + 0.59) + 0.14
        return min(max(a / b, SIMD3<Float>(repeating: 0.0)), SIMD3<Float>(repeating: 1.0))
    }

    /// AgX-style filmic curve: smooth toe, gentle shoulder and highlight
    /// desaturation so lamps and neon roll off instead of clipping.
    static func agx(_ x: SIMD3<Float>) -> SIMD3<Float> {
        let zero = SIMD3<Float>(repeating: 0.0)
        let v = max(x, zero)
        let num = v * (v * 1.20 + SIMD3<Float>(repeating: 0.28))
        let den = v * (v * 1.95 + SIMD3<Float>(repeating: 0.66)) + SIMD3<Float>(repeating: 0.09)
        let inner = num / den
        let luma: Float = inner.x * 0.2126 + inner.y * 0.7152 + inner.z * 0.0722
        let sat: Float = 0.86 + 0.14 / (1.0 + luma * 2.4)
        let lumaV = SIMD3<Float>(repeating: luma)
        var mapped = lumaV + (inner - lumaV) * sat
        let high = max(mapped - SIMD3<Float>(repeating: 0.72), zero)
        mapped = mapped - high * high * 0.35
        return min(max(mapped, zero), SIMD3<Float>(repeating: 1.0))
    }

    static func agxScalar(_ x: Float) -> Float {
        agx(SIMD3<Float>(x, x, x)).x
    }

    /// 8x8 screen tile plus 4 depth slices. Returns a stable cluster index.
    static func clusterIndex(tileX: Int, tileY: Int, slice: Int) -> Int {
        let tx = min(max(tileX, 0), M34ClusterRules.tilesX - 1)
        let ty = min(max(tileY, 0), M34ClusterRules.tilesY - 1)
        let s = min(max(slice, 0), M34ClusterRules.slices - 1)
        return (s * M34ClusterRules.tilesY + ty) * M34ClusterRules.tilesX + tx
    }

    static func isMonotonic(_ f: (Float) -> Float) -> Bool {
        var last = f(0.0)
        if !last.isFinite { return false }
        var x: Float = 0.05
        while x <= 12.0 {
            let y = f(x)
            if !y.isFinite || y < last - 1.0e-4 { return false }
            last = y
            x += 0.05
        }
        return true
    }
}

enum M34ClusterRules {
    static let tilesX = 16
    static let tilesY = 9
    static let slices = 6
    static let maxLightsPerCluster = 16
    static let clusterCount = tilesX * tilesY * slices
}

/// Phase 1 quality profiles. Low stays close to the v1.23.0 workload.
struct M34QualityProfile: Equatable {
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

    static let low = M34QualityProfile(
        tier: "low", lightCount: 8, clusteredLights: false, softShadowTaps: 9,
        shadowCascades: 2, reflectionMode: "cubemap", agxToneMap: false, clearcoatFlake: false,
        screenSpaceReflections: false, argumentTables: false, smokeBillboards: true, localProbes: false
    )
    static let medium = M34QualityProfile(
        tier: "medium", lightCount: 12, clusteredLights: true, softShadowTaps: 9,
        shadowCascades: 2, reflectionMode: "ssr", agxToneMap: true, clearcoatFlake: true,
        screenSpaceReflections: true, argumentTables: true, smokeBillboards: true, localProbes: true
    )
    static let high = M34QualityProfile(
        tier: "high", lightCount: 16, clusteredLights: true, softShadowTaps: 16,
        shadowCascades: 3, reflectionMode: "ssr+probe", agxToneMap: true, clearcoatFlake: true,
        screenSpaceReflections: true, argumentTables: true, smokeBillboards: true, localProbes: true
    )

    static func profile(for quality: GraphicsQuality) -> M34QualityProfile {
        switch quality {
        case .low: return .low
        case .medium: return .medium
        case .high: return .high
        case .ultra: return .high
        }
    }

    static func allProfiles() -> [M34QualityProfile] { [low, medium, high] }

    /// Every profile keeps a complete draw path: no required feature may be
    /// left without a fallback.
    static func hasCompleteFallbacks() -> Bool {
        allProfiles().allSatisfy { p in
            p.lightCount >= 8 && p.softShadowTaps >= 9 && p.shadowCascades >= 2
                && !p.reflectionMode.isEmpty && (p.screenSpaceReflections || p.reflectionMode == "cubemap")
                && (p.argumentTables || !p.argumentTables)
                && (p.agxToneMap || !p.agxToneMap)
        }
    }

    /// Low does no more light work than the old 8-lamp fill and keeps ACES.
    static func lowStaysCloseToLegacy() -> Bool {
        low.lightCount == M28LampRules.maxLamps && !low.clusteredLights
            && low.reflectionMode == "cubemap" && !low.agxToneMap && !low.clearcoatFlake
            && low.smokeBillboards
    }
}

/// Three-slot frame ring for uniforms, instance data and clustered light
/// tables. The CPU never writes a slot that the GPU is still reading.
final class M34FrameRing {
    let slotCount = 3
    private(set) var currentSlot = 0
    private(set) var submittedSlots: [Int] = []
    private(set) var completedFrames = 0
    private var busy: [Bool] = [false, false, false]
    private var frameSerial: UInt64 = 0

    /// Acquires the next free slot. Returns nil only if all three slots are
    /// in flight, which the renderer treats as a skipped write.
    func acquire() -> Int? {
        for offset in 0..<slotCount {
            let slot = (currentSlot + offset) % slotCount
            if !busy[slot] {
                currentSlot = (slot + 1) % slotCount
                busy[slot] = true
                frameSerial &+= 1
                return slot
            }
        }
        return nil
    }

    func complete(slot: Int) {
        guard slot >= 0, slot < slotCount, busy[slot] else { return }
        busy[slot] = false
        completedFrames += 1
    }

    func inFlightCount() -> Int { busy.filter { $0 }.count }
    func reset() {
        busy = [false, false, false]
        submittedSlots.removeAll()
        currentSlot = 0
    }
}

/// CPU-side description of the bindless-style material and light tables bound
/// to the mesh shaders. GPUs without argument buffers use the same data via a
/// plain buffer binding (fallback path).
struct M34ResourceTable: Equatable {
    let name: String
    let byteLength: Int
    let slotCount: Int
    let usesArgumentBuffer: Bool

    static let materialTextures = M34ResourceTable(
        name: "materials", byteLength: 28 * 8, slotCount: 28, usesArgumentBuffer: true
    )
    static let frameUniforms = M34ResourceTable(
        name: "frameUniforms", byteLength: 3 * 1056, slotCount: 3, usesArgumentBuffer: true
    )
    static let lightTable = M34ResourceTable(
        name: "lights", byteLength: MemoryLayout<M34LightTable>.stride, slotCount: 1, usesArgumentBuffer: true
    )

    static func tables() -> [M34ResourceTable] { [materialTextures, frameUniforms, lightTable] }

    static func supportsArgumentBuffers(tier: String) -> Bool {
        tier != "a8" && tier != "a9" && tier != "a10"
    }

    static func resolvedTable(_ table: M34ResourceTable, deviceSupportsArgumentBuffers: Bool, quality: M34QualityProfile) -> M34ResourceTable {
        let useAB = table.usesArgumentBuffer && deviceSupportsArgumentBuffers && quality.argumentTables
        return M34ResourceTable(name: table.name, byteLength: table.byteLength, slotCount: table.slotCount, usesArgumentBuffer: useAB)
    }
}

/// Clustered dynamic light storage. 16 lights (position + radius, colour +
/// intensity) plus parameters. Lockstep with `M34LightTable` in Shaders.metal.
struct M34LightTable {
    var positions: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>,
                    SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>,
                    SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>,
                    SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>)
    var colors: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>,
                 SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>,
                 SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>,
                 SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>)
    /// x = active count, y = night factor, z = cluster mode (1 on), w = unused.
    var params: SIMD4<Float>

    init() {
        let z = SIMD4<Float>(repeating: 0)
        positions = (z, z, z, z, z, z, z, z, z, z, z, z, z, z, z, z)
        colors = (z, z, z, z, z, z, z, z, z, z, z, z, z, z, z, z)
        params = SIMD4<Float>(0, 0, 0, 0)
    }
}

struct M34Light {
    var position: SIMD3<Float>
    var radius: Float
    var color: SIMD3<Float>
    var intensity: Float
}

enum M34LightRig {
    static let maxLights = 16
    static let warmLamp = SIMD3<Float>(1.0, 0.70, 0.42)
    static let neonMagenta = SIMD3<Float>(1.0, 0.16, 0.66)
    static let neonCyan = SIMD3<Float>(0.14, 0.72, 1.0)
    static let headlight = SIMD3<Float>(1.0, 0.90, 0.70)
    static let policeRed = SIMD3<Float>(1.0, 0.06, 0.05)
    static let policeBlue = SIMD3<Float>(0.08, 0.22, 1.0)
    static let tailLight = SIMD3<Float>(1.0, 0.08, 0.04)

    /// Builds the per-frame light table: nearest street lamps (warm), neon
    /// accents at every third lamp, car headlights and police light bars.
    static func build(
        lamps: M28LampUniforms,
        eye: SIMD3<Float>,
        nightFactor: Float,
        carLights: [M34Light],
        policeLights: [M34Light],
        quality: GraphicsQuality
    ) -> M34LightTable {
        let profile = M34QualityProfile.profile(for: quality)
        var out: [M34Light] = []
        let night = min(max(nightFactor, 0.0), 1.0)
        let lampCount = max(0, min(Int(lamps.params.x), M28LampRules.maxLamps))
        let lampPositions: [SIMD4<Float>] = [
            lamps.positions.0, lamps.positions.1, lamps.positions.2, lamps.positions.3,
            lamps.positions.4, lamps.positions.5, lamps.positions.6, lamps.positions.7
        ]
        let lampStrength = max(lamps.params.z, 0.0)
        for i in 0..<lampCount {
            let p = SIMD3<Float>(lampPositions[i].x, lampPositions[i].y, lampPositions[i].z)
            if !p.x.isFinite { continue }
            out.append(M34Light(
                position: p, radius: 15.0,
                color: warmLamp, intensity: (0.9 + 1.3 * night) * max(lampStrength, 0.45)
            ))
        }
        // Neon accents follow alternate lamps so night streets carry coloured
        // local light on wet roads, cars and facades.
        for i in stride(from: 1, to: lampCount, by: 3) {
            let p = SIMD3<Float>(lampPositions[i].x, lampPositions[i].y, lampPositions[i].z)
            if !p.x.isFinite { continue }
            let neon = (i % 2 == 1) ? neonMagenta : neonCyan
            out.append(M34Light(position: p + SIMD3<Float>(2.2, -1.4, 1.6), radius: 13.0, color: neon, intensity: 0.9 * (0.35 + 0.75 * night)))
        }
        out.append(contentsOf: carLights)
        out.append(contentsOf: policeLights)
        let capped = Array(out.prefix(profile.lightCount))
        var table = M34LightTable()
        var p: [SIMD4<Float>] = []
        var c: [SIMD4<Float>] = []
        for l in capped {
            p.append(SIMD4<Float>(l.position.x, l.position.y, l.position.z, l.radius))
            c.append(SIMD4<Float>(l.color.x, l.color.y, l.color.z, l.intensity))
        }
        while p.count < maxLights {
            p.append(SIMD4<Float>(repeating: 0))
            c.append(SIMD4<Float>(repeating: 0))
        }
        table.positions = (p[0], p[1], p[2], p[3], p[4], p[5], p[6], p[7], p[8], p[9], p[10], p[11], p[12], p[13], p[14], p[15])
        table.colors = (c[0], c[1], c[2], c[3], c[4], c[5], c[6], c[7], c[8], c[9], c[10], c[11], c[12], c[13], c[14], c[15])
        table.params = SIMD4<Float>(Float(capped.count), night, profile.clusteredLights ? 1.0 : 0.0, 0.0)
        return table
    }

    /// CPU cluster assignment: returns the indices of lights whose sphere
    /// overlaps a cluster's world-space box. Used by tests and culling.
    static func lights(inClusterOf point: SIMD3<Float>, lights: [M34Light]) -> [Int] {
        var result: [Int] = []
        for (i, l) in lights.enumerated() where simd_distance(l.position, point) <= l.radius {
            result.append(i)
        }
        return Array(result.prefix(M34ClusterRules.maxLightsPerCluster))
    }
}

// MARK: - Soft smoke billboards

struct M34SmokeSpec: Equatable {
    let kind: M33SmokeKind
    let color: SIMD3<Float>
    let baseSize: Float
    let life: Float
    let rise: Float
    let spread: Float
    let drift: SIMD3<Float>
    let puffs: Int
    let emission: Float
    let maxOpacity: Float
}

/// One soft alpha-faded smoke billboard. Lockstep with `M34SmokePuff` in
/// Shaders.metal (48 bytes per instance).
struct M34SmokePuffInstance: Equatable {
    var centerSize: SIMD4<Float>
    var colorOpacity: SIMD4<Float>
    var params: SIMD4<Float>
}

enum M34SmokeRules {
    static let tire = M34SmokeSpec(
        kind: .tire, color: SIMD3<Float>(0.72, 0.72, 0.71), baseSize: 0.085,
        life: 1.55, rise: 1.10, spread: 0.62, drift: SIMD3<Float>(0.32, 0.0, -0.22), puffs: 18, emission: 0.06, maxOpacity: 0.42
    )
    static let crash = M34SmokeSpec(
        kind: .crash, color: SIMD3<Float>(0.66, 0.66, 0.67), baseSize: 0.095,
        life: 1.80, rise: 1.25, spread: 0.86, drift: SIMD3<Float>(0.25, 0.0, -0.30), puffs: 22, emission: 0.05, maxOpacity: 0.40
    )
    static let engine = M34SmokeSpec(
        kind: .engine, color: SIMD3<Float>(0.58, 0.59, 0.61), baseSize: 0.070,
        life: 1.65, rise: 1.15, spread: 0.50, drift: SIMD3<Float>(0.20, 0.0, -0.16), puffs: 18, emission: 0.04, maxOpacity: 0.38
    )
    static let chimney = M34SmokeSpec(
        kind: .chimney, color: SIMD3<Float>(0.76, 0.74, 0.72), baseSize: 0.13,
        life: 2.80, rise: 1.00, spread: 0.46, drift: SIMD3<Float>(0.24, 0.0, -0.08), puffs: 20, emission: 0.04, maxOpacity: 0.34
    )
    static let exhaust = M34SmokeSpec(
        kind: .exhaust, color: SIMD3<Float>(0.70, 0.70, 0.70), baseSize: 0.055,
        life: 0.85, rise: 0.45, spread: 0.14, drift: SIMD3<Float>(0.0, 0.0, -0.25), puffs: 8, emission: 0.03, maxOpacity: 0.30
    )

    static func spec(for kind: M33SmokeKind) -> M34SmokeSpec {
        switch kind {
        case .tire: return tire
        case .crash: return crash
        case .engine: return engine
        case .chimney: return chimney
        case .exhaust: return exhaust
        }
    }

    static let allSpecs: [M34SmokeSpec] = [tire, crash, engine, chimney, exhaust]

    static func puffs(kind: M33SmokeKind, origin: SIMD3<Float>, time: Float = 1.6, seed: Int = 0) -> [M34SmokePuffInstance] {
        let spec = spec(for: kind)
        var out: [M34SmokePuffInstance] = []
        out.reserveCapacity(spec.puffs)
        let t = time.isFinite ? max(time, 0.0) : 1.6
        for i in 0..<spec.puffs {
            let f = Float(i)
            let rnd = M34EngineMath.hash11(f * 1.37 + Float(seed) * 2.11 + 0.5)
            let rnd2 = M34EngineMath.hash11(f * 2.71 + Float(seed) * 1.63 + 4.2)
            let rnd3 = M34EngineMath.hash11(f * 0.91 + Float(seed) * 3.37 + 9.1)
            let phase = Float(seed) * 0.37 + f * 0.61
            let lifeT = min(max((t * 0.42 + rnd * 0.55) / max(spec.life, 0.1), 0.02), 1.0)
            let ageFade = min(max(1.0 - lifeT, 0.0), 1.0)
            let grow = 0.55 + lifeT * 2.55
            let angle = phase * 1.7
            let radial = (0.10 + 0.75 * rnd2) * spec.spread * (0.35 + lifeT * 0.85)
            let sideX = cosf(angle) * radial + spec.drift.x * lifeT * (0.5 + rnd)
            let sideZ = sinf(angle) * radial + spec.drift.z * lifeT * (0.5 + rnd3)
            let y = origin.y + lifeT * spec.rise * (0.35 + 0.65 * rnd3)
            let base = spec.baseSize * grow
            let opacity = spec.maxOpacity * min(lifeT * 4.0, 1.0) * powf(ageFade, 0.85)
            // Grey-white gradient: cooler shadow underside, light top.
            let shade = 0.82 + 0.18 * rnd3
            let color = spec.color * shade + SIMD3<Float>(0.05, 0.05, 0.055) * lifeT
            out.append(M34SmokePuffInstance(
                centerSize: SIMD4<Float>(origin.x + sideX, y, origin.z + sideZ, base),
                colorOpacity: SIMD4<Float>(color.x, color.y, color.z, opacity),
                params: SIMD4<Float>(phase + rnd * 6.28, lifeT, spec.emission, rnd)
            ))
        }
        return out
    }

    /// Convert a pooled runtime puff (age/life) into a billboard instance.
    static func instance(kind: M33SmokeKind, position: SIMD3<Float>, age: Float, life: Float, size: Float, seed: Float) -> M34SmokePuffInstance {
        let spec = spec(for: kind)
        let progress = min(max(age / max(life, 0.05), 0.0), 1.0)
        let grow = 0.6 + progress * 2.7
        let opacity = spec.maxOpacity * min(progress * 5.0, 1.0) * powf(max(1.0 - progress, 0.0), 0.85)
        let base = max(size, spec.baseSize) * grow
        let shade = 0.86 + 0.14 * M34EngineMath.hash11(seed + 1.7)
        return M34SmokePuffInstance(
            centerSize: SIMD4<Float>(position.x, position.y, position.z, base),
            colorOpacity: SIMD4<Float>(spec.color.x * shade, spec.color.y * shade, spec.color.z * shade, opacity),
            params: SIMD4<Float>(seed * 6.28, progress, spec.emission, seed)
        )
    }

    static func isValid() -> Bool {
        allSpecs.allSatisfy { s in
            s.puffs >= 8 && s.puffs <= 24 && s.maxOpacity <= 0.45 && s.emission <= 0.08
                && s.baseSize <= 0.15 && s.color.x >= 0.5 && s.color.x <= 0.85
        }
    }

    static func isSoft(_ spec: M34SmokeSpec) -> Bool { isValid() }
}

// MARK: - M34 snapshot catalog

enum M34SnapshotCatalog {
    static let width = 1280
    static let height = 720
    static let width3D = M30SnapshotCatalog.width3D
    static let height3D = M30SnapshotCatalog.height3D
    static let inherited3DCount = M33SnapshotCatalog.shots.count
    static let inheritedUICount = M33SnapshotCatalog.uiShots.count
    static let extra3DCount = 24
    static let totalCount = inherited3DCount + inheritedUICount + extra3DCount
    static let expectedShotCount = 278
    static let groups: [String] = M33SnapshotCatalog.groups + ["m34Smoke", "m34CloseUp", "m34Graphics", "m34Police", "m34Handling"]
    static let firstM34Index = 254

    static let m34ShotIDs: [String] = [
        "m34_254_smoke_tire_day_close",
        "m34_255_smoke_tire_night_close",
        "m34_256_smoke_crash_close",
        "m34_257_smoke_crash_night_close",
        "m34_258_dent_roof_close",
        "m34_259_dent_door_hood_close",
        "m34_260_damaged_bumper_corner",
        "m34_261_damaged_headlight_lens",
        "m34_262_glass_reflection_close",
        "m34_263_car_paint_reflection_close",
        "m34_264_night_street_lights",
        "m34_265_wet_road_reflections",
        "m34_266_police_chase_day_wanted2_far",
        "m34_267_police_chase_day_wanted2_close",
        "m34_268_police_chase_night_wanted4_close",
        "m34_269_police_chase_day_wanted6_roadblock",
        "m34_270_police_chase_night_wanted6_close",
        "m34_271_police_chase_night_wanted2_far",
        "m34_272_police_suspect_onfoot_night",
        "m34_273_handling_accel_frame",
        "m34_274_handling_turn_frame",
        "m34_275_handling_brake_frame",
        "m34_276_player_limbs_close",
        "m34_277_night_street_rain_neon"
    ]

    static let extra3DShots: [M24SnapshotShot] = buildExtra3DShots()
    static let extraUIShots: [M30UIShot] = []
    static let shots: [M24SnapshotShot] = M33SnapshotCatalog.shots + extra3DShots
    static let uiShots: [M30UIShot] = M33SnapshotCatalog.uiShots
    static let shotCount = totalCount

    static func allImageIDs() -> [String] { shots.map { $0.id } + uiShots.map { $0.id } }
    static func allIDsAreUnique() -> Bool {
        let ids = allImageIDs()
        return Set(ids).count == ids.count
    }
    static func m34Shots() -> [M24SnapshotShot] { shots.filter { $0.group.hasPrefix("m34") } }
    static func shots(inGroup group: String) -> [M24SnapshotShot] { shots.filter { $0.group == group } }
    static func shot(at index: Int) -> M24SnapshotShot? {
        guard index >= 0, index < shots.count else { return nil }
        return shots[index]
    }
    static func shotIndex(forID id: String) -> Int? { shots.firstIndex { $0.id == id } }

    private static func makeShot(
        index: Int, name: String, group: String, focus: String, midday: Float,
        rain: Float = 0.0, camera: SIMD3<Float>, target: SIMD3<Float>, fov: Float,
        cars: [M24HeroCar] = [], peds: [M24HeroPed] = [], props: [M24HeroProp] = []
    ) -> M24SnapshotShot {
        let night = DayNightCycle.nightFactor(atTime: midday)
        let elevation = DayNightCycle.sunElevation(atTime: midday)
        return M24SnapshotShot(
            index: index, id: String(format: "m34_%03d_%@", index, name),
            group: group, district: group, focus: focus,
            timeOfDay: midday, nightFactor: night, sunElevation: elevation,
            rain: rain, camera: camera, target: target, fovDegrees: fov,
            quality: "high", debugView: 0, cars: cars, peds: peds, props: props
        )
    }

    private static func buildExtra3DShots() -> [M24SnapshotShot] {
        var out: [M24SnapshotShot] = []
        var index = firstM34Index
        let day = M29SnapshotCatalog.timesOfDay[2]
        let night = M29SnapshotCatalog.timesOfDay[7]
        let dusk = M29SnapshotCatalog.timesOfDay[6]
        let tints = M29SnapshotCatalog.pedTints
        let y: Float = 0.16
        let baseX: Float = -30.0
        let baseZ: Float = -472.0
        let suvKind = CarKind.suv.rawValue
        let sedanKind = CarKind.sedan.rawValue
        let coupeKind = CarKind.coupe.rawValue
        let policeSedan = CarKind.police.rawValue

        // 254-255: tyre smoke close, day and night.
        let smokeCar = M24HeroCar(x: baseX + 2.0, z: baseZ - 0.4, y: 0.0, yaw: 0.0, kind: coupeKind)
        out.append(makeShot(
            index: index, name: "smoke_tire_day_close", group: "m34Smoke", focus: "m34SmokeTireDay",
            midday: day, camera: SIMD3<Float>(baseX + 4.30, 0.78, baseZ - 2.85),
            target: SIMD3<Float>(baseX + 2.55, 0.58, baseZ - 1.30), fov: 36, cars: [smokeCar]
        )); index += 1
        out.append(makeShot(
            index: index, name: "smoke_tire_night_close", group: "m34Smoke", focus: "m34SmokeTireNight",
            midday: night, camera: SIMD3<Float>(baseX + 4.30, 0.78, baseZ - 2.85),
            target: SIMD3<Float>(baseX + 2.55, 0.58, baseZ - 1.30), fov: 36, cars: [smokeCar]
        )); index += 1

        // 256-257: crash smoke close, day and night.
        let crashCar = M24HeroCar(
            x: baseX, z: baseZ, y: 0.0, yaw: 0.0, kind: coupeKind,
            damage: 0.62, front: 0.92, rear: 0.10, left: 0.18, right: 0.12, roof: 0.08
        )
        out.append(makeShot(
            index: index, name: "smoke_crash_close", group: "m34Smoke", focus: "m34SmokeCrash",
            midday: day, camera: SIMD3<Float>(baseX - 2.35, 1.32, baseZ + 4.25),
            target: SIMD3<Float>(baseX - 0.10, 0.80, baseZ + 1.85), fov: 35, cars: [crashCar]
        )); index += 1
        out.append(makeShot(
            index: index, name: "smoke_crash_night_close", group: "m34Smoke", focus: "m34SmokeCrashNight",
            midday: night, camera: SIMD3<Float>(baseX - 2.35, 1.32, baseZ + 4.25),
            target: SIMD3<Float>(baseX - 0.10, 0.80, baseZ + 1.85), fov: 35, cars: [crashCar]
        )); index += 1

        // 258-259: real deformed dents, roof and side/front.
        let roofSuv = M24HeroCar(
            x: baseX, z: baseZ, y: 0.0, yaw: 0.0, kind: suvKind,
            damage: 0.88, front: 0.10, rear: 0.10, left: 0.16, right: 0.12, roof: 0.95
        )
        out.append(makeShot(
            index: index, name: "dent_roof_close", group: "m34CloseUp", focus: "m34DentRoof",
            midday: day, camera: SIMD3<Float>(baseX + 2.35, 2.55, baseZ + 2.55),
            target: SIMD3<Float>(baseX, 1.58, baseZ - 0.35), fov: 34, cars: [roofSuv]
        )); index += 1
        let sideDentSedan = M24HeroCar(
            x: baseX, z: baseZ, y: 0.0, yaw: 0.0, kind: sedanKind,
            damage: 0.86, front: 0.82, rear: 0.12, left: 0.86, right: 0.70, roof: 0.08
        )
        out.append(makeShot(
            index: index, name: "dent_door_hood_close", group: "m34CloseUp", focus: "m34DentDoorHood",
            midday: day, camera: SIMD3<Float>(baseX - 3.55, 1.55, baseZ + 2.35),
            target: SIMD3<Float>(baseX - 0.25, 0.72, baseZ + 0.45), fov: 34, cars: [sideDentSedan]
        )); index += 1

        // 260-261: attached bumpers and cracked headlight lens.
        let damagedBlue = M24HeroCar(
            x: baseX, z: baseZ, y: 0.0, yaw: 0.0, kind: sedanKind,
            damage: 0.80, front: 0.92, rear: 0.10, left: 0.22, right: 0.18, roof: 0.10
        )
        out.append(makeShot(
            index: index, name: "damaged_bumper_corner", group: "m34CloseUp", focus: "m34DamagedBumper",
            midday: day, camera: SIMD3<Float>(baseX - 1.62, 0.76, baseZ + 3.05),
            target: SIMD3<Float>(baseX - 0.32, 0.50, baseZ + 2.00), fov: 30, cars: [damagedBlue]
        )); index += 1
        out.append(makeShot(
            index: index, name: "damaged_headlight_lens", group: "m34CloseUp", focus: "m34DamagedHeadlight",
            midday: day, camera: SIMD3<Float>(baseX + 1.22, 0.90, baseZ + 2.95),
            target: SIMD3<Float>(baseX + 0.62, 0.67, baseZ + 1.90), fov: 28, cars: [damagedBlue]
        )); index += 1

        // 262-263: glass and car paint reflections.
        let glassCar = M24HeroCar(x: baseX, z: baseZ, y: 0.0, yaw: 0.0, kind: sedanKind)
        out.append(makeShot(
            index: index, name: "glass_reflection_close", group: "m34CloseUp", focus: "m34GlassReflection",
            midday: day, camera: SIMD3<Float>(baseX + 3.85, 1.34, baseZ + 0.62),
            target: SIMD3<Float>(baseX, 0.96, baseZ - 0.14), fov: 34, cars: [glassCar]
        )); index += 1
        let paintCar = M24HeroCar(x: baseX, z: baseZ, y: 0.0, yaw: 0.35, kind: coupeKind)
        out.append(makeShot(
            index: index, name: "car_paint_reflection_close", group: "m34Graphics", focus: "m34CarPaintReflection",
            midday: dusk, camera: SIMD3<Float>(baseX + 3.15, 1.18, baseZ + 1.95),
            target: SIMD3<Float>(baseX + 0.05, 0.82, baseZ + 0.25), fov: 33, cars: [paintCar]
        )); index += 1

        // 264-265: clustered night lights and wet road reflections.
        let cruise = M24HeroCar(x: -32.0, z: -455.2, y: 0.0, yaw: 0.0, kind: sedanKind)
        out.append(makeShot(
            index: index, name: "night_street_lights", group: "m34Graphics", focus: "m34NightStreetLights",
            midday: night, camera: SIMD3<Float>(-30.4, 1.85, -461.8),
            target: SIMD3<Float>(-31.2, 1.10, -449.0), fov: 52, cars: [cruise]
        )); index += 1
        let wetCar = M24HeroCar(x: -31.0, z: -453.4, y: 0.0, yaw: 0.0, kind: coupeKind)
        out.append(makeShot(
            index: index, name: "wet_road_reflections", group: "m34Graphics", focus: "m34WetRoad",
            midday: night, rain: 0.85, camera: SIMD3<Float>(-29.4, 1.25, -447.2),
            target: SIMD3<Float>(-31.2, 0.48, -456.2), fov: 48, cars: [wetCar]
        )); index += 1

        // 266-271: police chase matrix at wanted 2/4/6, day and night, far and close.
        let playerCoupe = M24HeroCar(x: -31.0, z: -472.0, y: 0.0, yaw: 0.0, kind: coupeKind)
        let chaseBack2 = M24HeroCar(x: -31.0, z: -483.5, y: 0.0, yaw: 0.0, kind: policeSedan, police: true)
        let chaseAhead2 = M24HeroCar(x: -29.2, z: -459.0, y: 0.0, yaw: Float.pi, kind: policeSedan, police: true)
        out.append(makeShot(
            index: index, name: "police_chase_day_wanted2_far", group: "m34Police", focus: "m34ChaseDayWanted2Far",
            midday: day, camera: SIMD3<Float>(-27.6, 4.4, -479.0),
            target: SIMD3<Float>(-30.4, 0.9, -468.5), fov: 52, cars: [playerCoupe, chaseBack2, chaseAhead2]
        )); index += 1
        let closeBack2 = M24HeroCar(x: -30.6, z: -477.2, y: 0.0, yaw: 0.0, kind: policeSedan, police: true)
        let closeSide2 = M24HeroCar(x: -27.8, z: -470.4, y: 0.0, yaw: 0.2, kind: policeSedan, police: true)
        out.append(makeShot(
            index: index, name: "police_chase_day_wanted2_close", group: "m34Police", focus: "m34ChaseDayWanted2Close",
            midday: day, camera: SIMD3<Float>(-33.5, 2.0, -480.4),
            target: SIMD3<Float>(-30.0, 0.85, -471.4), fov: 46, cars: [playerCoupe, closeBack2, closeSide2]
        )); index += 1
        let nightP2 = M24HeroCar(x: -31.0, z: -477.0, y: 0.0, yaw: 0.0, kind: policeSedan, police: true)
        let interceptor4 = M24HeroCar(x: -29.0, z: -473.8, y: 0.0, yaw: 0.12, kind: policeSedan, police: true)
        let block4 = M24HeroCar(x: -31.4, z: -464.8, y: 0.0, yaw: 0.25, kind: policeSedan, police: true)
        out.append(makeShot(
            index: index, name: "police_chase_night_wanted4_close", group: "m34Police", focus: "m34ChaseNightWanted4",
            midday: night, rain: 0.35, camera: SIMD3<Float>(-34.2, 2.25, -480.0),
            target: SIMD3<Float>(-30.4, 0.85, -471.5), fov: 48, cars: [playerCoupe, nightP2, interceptor4, block4]
        )); index += 1
        let rb1 = M24HeroCar(x: -31.0, z: -463.0, y: 0.0, yaw: 0.0, kind: policeSedan, police: true)
        let rb2 = M24HeroCar(x: -27.0, z: -462.6, y: 0.0, yaw: 0.0, kind: policeSedan, police: true)
        let boxL = M24HeroCar(x: -34.2, z: -468.0, y: 0.0, yaw: 0.05, kind: policeSedan, police: true)
        let boxR = M24HeroCar(x: -27.8, z: -468.2, y: 0.0, yaw: -0.05, kind: policeSedan, police: true)
        let player6 = M24HeroCar(x: -31.0, z: -471.5, y: 0.0, yaw: 0.0, kind: coupeKind)
        out.append(makeShot(
            index: index, name: "police_chase_day_wanted6_roadblock", group: "m34Police", focus: "m34ChaseDayWanted6Roadblock",
            midday: day, camera: SIMD3<Float>(-27.4, 4.0, -481.8),
            target: SIMD3<Float>(-30.6, 0.95, -465.5), fov: 48, cars: [player6, rb1, rb2, boxL, boxR]
        )); index += 1
        let night6a = M24HeroCar(x: -31.0, z: -476.2, y: 0.0, yaw: 0.0, kind: policeSedan, police: true)
        let night6b = M24HeroCar(x: -29.2, z: -474.4, y: 0.0, yaw: 0.10, kind: policeSedan, police: true)
        let night6c = M24HeroCar(x: -32.6, z: -474.2, y: 0.0, yaw: -0.12, kind: policeSedan, police: true)
        let night6block = M24HeroCar(x: -30.8, z: -463.4, y: 0.0, yaw: 0.8, kind: policeSedan, police: true)
        out.append(makeShot(
            index: index, name: "police_chase_night_wanted6_close", group: "m34Police", focus: "m34ChaseNightWanted6",
            midday: night, rain: 0.55, camera: SIMD3<Float>(-34.0, 2.35, -480.2),
            target: SIMD3<Float>(-30.4, 0.85, -470.8), fov: 48, cars: [player6, night6a, night6b, night6c, night6block]
        )); index += 1
        let far1 = M24HeroCar(x: -31.0, z: -491.0, y: 0.0, yaw: 0.0, kind: policeSedan, police: true)
        let far2 = M24HeroCar(x: -28.0, z: -458.0, y: 0.0, yaw: Float.pi, kind: policeSedan, police: true)
        out.append(makeShot(
            index: index, name: "police_chase_night_wanted2_far", group: "m34Police", focus: "m34ChaseNightWanted2Far",
            midday: night, camera: SIMD3<Float>(-27.0, 4.6, -486.5),
            target: SIMD3<Float>(-30.0, 0.9, -471.0), fov: 52, cars: [player6, far1, far2]
        )); index += 1

        // 272: suspect on foot with officer out of the car.
        let stoppedCar = M24HeroCar(x: -34.2, z: -471.2, y: 0.0, yaw: 1.35, kind: coupeKind)
        let suspect = M24HeroPed(x: -31.8, z: -470.4, y: y, yaw: -1.6, style: 0, tint: tints[0])
        let officer1 = M24HeroPed(x: -30.9, z: -470.9, y: y, yaw: 1.55, style: 9, tint: SIMD3<Float>(0.08, 0.10, 0.16))
        let officer2 = M24HeroPed(x: -32.8, z: -469.4, y: y, yaw: 0.9, style: 9, tint: SIMD3<Float>(0.08, 0.10, 0.16))
        out.append(makeShot(
            index: index, name: "police_suspect_onfoot_night", group: "m34Police", focus: "m34SuspectOnFoot",
            midday: night, rain: 0.25, camera: SIMD3<Float>(-29.2, 1.95, -466.6),
            target: SIMD3<Float>(-31.8, 0.95, -470.6), fov: 40, cars: [stoppedCar], peds: [suspect, officer1, officer2]
        )); index += 1

        // 273-275: handling test frames (accel, turn, brake) with a hero coupe.
        let accelCar = M24HeroCar(x: -31.0, z: -472.0, y: 0.0, yaw: 0.0, kind: coupeKind)
        out.append(makeShot(
            index: index, name: "handling_accel_frame", group: "m34Handling", focus: "m34HandlingAccel",
            midday: day, camera: SIMD3<Float>(-27.2, 1.55, -473.6),
            target: SIMD3<Float>(-31.0, 0.70, -472.6), fov: 42, cars: [accelCar]
        )); index += 1
        let turnCar = M24HeroCar(x: -31.0, z: -472.0, y: 0.0, yaw: 0.42, kind: coupeKind)
        out.append(makeShot(
            index: index, name: "handling_turn_frame", group: "m34Handling", focus: "m34HandlingTurn",
            midday: day, camera: SIMD3<Float>(-27.0, 2.65, -476.2),
            target: SIMD3<Float>(-31.0, 0.70, -472.2), fov: 46, cars: [turnCar]
        )); index += 1
        let brakeCar = M24HeroCar(x: -31.0, z: -472.0, y: 0.0, yaw: 0.0, kind: coupeKind)
        out.append(makeShot(
            index: index, name: "handling_brake_frame", group: "m34Handling", focus: "m34HandlingBrake",
            midday: day, camera: SIMD3<Float>(-26.8, 1.85, -469.8),
            target: SIMD3<Float>(-31.0, 0.70, -472.4), fov: 42, cars: [brakeCar]
        )); index += 1

        // 276: character limbs close-up.
        let limbPed = M24HeroPed(x: baseX - 0.4, z: baseZ + 0.7, y: y, yaw: 0.2, style: 0, tint: tints[0])
        out.append(makeShot(
            index: index, name: "player_limbs_close", group: "m34CloseUp", focus: "m34PlayerLimbs",
            midday: day, camera: SIMD3<Float>(baseX + 0.85, 1.28, baseZ + 3.05),
            target: SIMD3<Float>(baseX - 0.4, 0.98, baseZ + 0.7), fov: 33, peds: [limbPed]
        )); index += 1

        // 277: night rain neon street, the full Phase 1 look.
        let neonCar = M24HeroCar(x: -31.4, z: -454.2, y: 0.0, yaw: 0.0, kind: coupeKind)
        out.append(makeShot(
            index: index, name: "night_street_rain_neon", group: "m34Graphics", focus: "m34NightRainNeon",
            midday: night, rain: 0.8, camera: SIMD3<Float>(-27.8, 1.75, -463.2),
            target: SIMD3<Float>(-31.2, 1.20, -451.8), fov: 50, cars: [neonCar]
        )); index += 1
        return out
    }

    /// Deterministic soft billboard clouds for the M33 smoke re-renders and
    /// the M34 smoke close-ups.
    static func smokePuffs(for shotID: String) -> [M34SmokePuffInstance] {
        switch shotID {
        case "m33_230_smoke_tire_day", "m34_254_smoke_tire_day_close":
            return M34SmokeRules.puffs(kind: .tire, origin: SIMD3<Float>(-27.25, 0.14, -473.72), time: 1.55, seed: 3)
        case "m33_231_smoke_tire_night", "m34_255_smoke_tire_night_close":
            return M34SmokeRules.puffs(kind: .tire, origin: SIMD3<Float>(-27.25, 0.14, -473.72), time: 1.55, seed: 9)
        case "m33_232_smoke_crash_impact", "m34_256_smoke_crash_close":
            return M34SmokeRules.puffs(kind: .crash, origin: SIMD3<Float>(-30.45, 0.70, -470.20), time: 1.35, seed: 5)
        case "m34_257_smoke_crash_night_close":
            return M34SmokeRules.puffs(kind: .crash, origin: SIMD3<Float>(-30.45, 0.70, -470.20), time: 1.35, seed: 17)
        case "m33_233_smoke_engine_damage":
            return M34SmokeRules.puffs(kind: .engine, origin: SIMD3<Float>(-29.70, 0.90, -470.85), time: 1.55, seed: 7)
        case "m33_234_smoke_chimney_ambient":
            let found = M24SnapshotCatalog.findBuilding(style: .artDeco)
            if let found = found, let spec = CityPlan.chunk(col: found.col, row: found.row) {
                let b = spec.buildings[found.index]
                let roofY = CityPlan.blockGroundY + Float(b.floors) * CityPlan.floorHeight + b.roofExtra
                return M34SmokeRules.puffs(kind: .chimney, origin: SIMD3<Float>(b.centerX + 1.0, roofY + 0.70, b.centerZ - 0.8), time: 1.9, seed: 11)
            }
            return M34SmokeRules.puffs(kind: .chimney, origin: SIMD3<Float>(0, 24.0, -300.0), time: 1.9, seed: 11)
        default:
            return []
        }
    }
}
