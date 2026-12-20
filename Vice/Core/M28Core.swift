import Foundation
import simd

// MARK: - M28 version and release rules

/// M28 (v1.18.0, build 30): close-up quality pass. Continuous shoulders and
/// arms, varied idle poses, sculpted faces and collars, real wheel arches and
/// smoother cars, smooth sand with a curved shoreline and lacy foam, stronger
/// skyline haze, soft night shadows with wider pools and lamp fill, Tide Mart
/// glass and a round ribbed bin, and warm grey concrete sidewalks. Every fix
/// lives in shared app code and M28 assets; the snapshot harness renders the
/// same passes.
enum M28Version {
    static let marketing = "1.18.0"
    static let build = 30
    static let label = "VICE 1.18.0 · M28"
    static let settingsLabel = "VICE 1.18.0 · BUILD 30"
    static let tag = "v1.18.0"
    static let ipaName = "Vice_v1.18.0.ipa"
    static let screenshotsName = "Vice_v1.18.0_screenshots.zip"
}

enum M28ReleaseRules {
    static let expectedBundleID = "com.tyty97299.vice"
    static let expectedMarketing = M28Version.marketing
    static let expectedBuild = String(M28Version.build)
    static let expectedIPAName = M28Version.ipaName
    static let expectedScreenshotsName = M28Version.screenshotsName
    static let minimumIPABytes = 100_000
    static let maximumIPABytes = 160 * 1024 * 1024
    static let minimumScreenshotZipBytes = 1_000_000
    static let maximumScreenshotZipBytes = 340 * 1024 * 1024
    static let maximumAppBytes = M16PerformanceGuard.maxAppBytes

    static func ipaSizeIsHealthy(_ bytes: Int) -> Bool {
        bytes > minimumIPABytes && bytes < maximumIPABytes
    }

    static func screenshotZipIsHealthy(_ bytes: Int) -> Bool {
        bytes > minimumScreenshotZipBytes && bytes < maximumScreenshotZipBytes
    }

    static func bundleIsCurrent(identifier: String, marketing: String, build: String) -> Bool {
        identifier == expectedBundleID && marketing == expectedMarketing && build == expectedBuild
    }

    static func ipaNameMatches(_ name: String, marketing: String) -> Bool {
        name == "Vice_v\(marketing).ipa"
    }

    static func screenshotsNameMatches(_ name: String, marketing: String) -> Bool {
        name == "Vice_v\(marketing)_screenshots.zip"
    }

    static func releaseAssetNames() -> [String] {
        [M28Version.ipaName, M28Version.screenshotsName]
    }

    static func releaseTitle() -> String {
        "Vice \(M28Version.marketing) (build \(M28Version.build), unsigned) — M28 update: 77 Swift files, 174 shots"
    }
}

// MARK: - M28 material and atlas rules

/// M28 face and cloth atlases are redrawn at the same 2x M26 resolution
/// (High 2048x1024 / 1024x1024, Low 1024x512 / 512x512). The face atlas has
/// sculpted brow, eye-socket, nose, jaw and chin shading with clear sclera,
/// iris, pupil, catchlight, upper lid, lashes, soft thin brows and skin-tone
/// lips. Flag 29 marks additive glass panes drawn after the opaque city.
enum M28MaterialRules {
    static let faceFlag: Float = 13.0
    static let clothFlag: Float = 14.0
    static let hairFlag: Float = 15.0
    static let shoeFlag: Float = 16.0
    static let poolFlag: Float = 25.0
    static let signFlag: Float = 28.0
    static let glassPaneFlag: Float = 29.0
    static let faceAtlasColumns = 4
    static let faceAtlasRows = 2
    static let faceCellCount = faceAtlasColumns * faceAtlasRows
    static let faceAtlasHighName = "M28FaceAtlasHigh"
    static let faceAtlasLowName = "M28FaceAtlasLow"
    static let clothAtlasHighName = "M28ClothAtlasHigh"
    static let clothAtlasLowName = "M28ClothAtlasLow"
    static let faceAtlasMix: Float = 0.96
    static let faceNormalStrength: Float = 0.20
    static let clothAtlasMix: Float = 0.90
    static let poolRadius: Float = 5.2
    static let poolStrength: Float = 1.72
    static let poolNightGateMin: Float = 0.08
    static let poolNightGateMax: Float = 0.42
    static let poolEdgePower: Float = 2.1
    static let poolUVScale: Float = 0.78
    static let glassPaneReflection: Float = 0.62
    static let glassPaneTint: SIMD3<Float> = SIMD3<Float>(0.58, 0.74, 0.80)
    static let signEmissive: Float = 0.95
    static let signEmissiveNightBoost: Float = 1.05
    static let storefrontEmissiveCap: Float = 0.78
    static let signEmissiveCap: Float = 1.05
    static let lampEmissiveCap: Float = 2.80
    static let windowEmissiveCap: Float = 0.72
    static let doorwayEmissiveCap: Float = 0.62
    static let sidewalkConcrete: SIMD3<Float> = SIMD3<Float>(0.345, 0.325, 0.295)
    static let promenadeConcrete: SIMD3<Float> = SIMD3<Float>(0.365, 0.340, 0.310)
    static let roadNightTint: SIMD3<Float> = SIMD3<Float>(0.72, 0.76, 0.84)
    static let shallowWaterColor: SIMD3<Float> = SIMD3<Float>(0.050, 0.42, 0.40)
    static let deepWaterColor: SIMD3<Float> = SIMD3<Float>(0.012, 0.055, 0.090)
    static let foamColor: SIMD3<Float> = SIMD3<Float>(0.74, 0.84, 0.84)
    static let wetSandColor: SIMD3<Float> = SIMD3<Float>(0.31, 0.27, 0.205)
    static let drySandColor: SIMD3<Float> = SIMD3<Float>(0.72, 0.62, 0.45)
    static let foamBandWidth: Float = 1.6
    static let foamWaveSpeed: Float = 0.55
    static let nightAmbient: SIMD3<Float> = SIMD3<Float>(0.26, 0.33, 0.54)
    static let nightAmbientStrength: Float = 1.24
    static let charNightFill: SIMD3<Float> = SIMD3<Float>(0.54, 0.44, 0.35)
    static let charNightFillStrength: Float = 0.78
    static let nightShadowFloor: Float = 0.42
    static let nightShadowSoftness: Float = 1.65
    static let lampFillRadius: Float = 8.5
    static let lampFillStrength: Float = 1.05
    static let lampFillWarm: SIMD3<Float> = SIMD3<Float>(1.0, 0.78, 0.52)
    static let lampFillCount = 8
    static let sunHaloStrength: Float = 0.55
    static let horizonHazeStrength: Float = 0.20
    static let hazeColorDay: SIMD3<Float> = SIMD3<Float>(0.68, 0.78, 0.88)
    static let hazeStrengthDay: Float = 0.68
    static let hazeStrengthNight: Float = 0.34
    static let hazeStartDistance: Float = 90.0
    static let hazeEndDistance: Float = 440.0
    static let skylineTowerCount = 20

    static func faceAtlasName(for quality: GraphicsQuality) -> String {
        switch quality.tier {
        case .low, .medium: return faceAtlasLowName
        case .high: return faceAtlasHighName
        }
    }

    static func faceAtlasWidth(for quality: GraphicsQuality) -> Int {
        quality.tier == .high ? 2048 : 1024
    }

    static func faceAtlasHeight(for quality: GraphicsQuality) -> Int {
        quality.tier == .high ? 1024 : 512
    }

    static func clothAtlasName(for quality: GraphicsQuality) -> String {
        switch quality.tier {
        case .low, .medium: return clothAtlasLowName
        case .high: return clothAtlasHighName
        }
    }

    static func clothAtlasSize(for quality: GraphicsQuality) -> Int {
        quality.tier == .high ? 1024 : 512
    }

    static func faceCellRect(style: Int) -> (u0: Float, v0: Float, u1: Float, v1: Float) {
        let clamped = ((style % faceCellCount) + faceCellCount) % faceCellCount
        let col = clamped % faceAtlasColumns
        let row = clamped / faceAtlasColumns
        let du = 1.0 / Float(faceAtlasColumns)
        let dv = 1.0 / Float(faceAtlasRows)
        let u0 = Float(col) * du
        let v0 = Float(row) * dv
        return (u0, v0, u0 + du, v0 + dv)
    }

    static func isFaceFlag(_ flag: Float) -> Bool {
        abs(flag - faceFlag) < 0.25
    }

    static func isPoolFlag(_ flag: Float) -> Bool {
        abs(flag - poolFlag) < 0.25
    }

    static func isGlassPaneFlag(_ flag: Float) -> Bool {
        abs(flag - glassPaneFlag) < 0.25
    }

    static func isSignFlag(_ flag: Float) -> Bool {
        abs(flag - signFlag) < 0.25
    }

    static func poolFalloff(radius: Float) -> Float {
        let r = min(max(radius.isFinite ? radius : 1.0, 0.0), 1.0)
        let edge = 1.0 - r
        return powf(edge, poolEdgePower)
    }

    static func cappedEmissive(_ value: Float, flag: Float, night: Float) -> Float {
        let n = min(max(night.isFinite ? night : 0.0, 0.0), 1.0)
        let raw = max(value.isFinite ? value : 0.0, 0.0)
        if flag > 2.5 && flag < 3.5 {
            let cap = raw >= 1.5 ? signEmissiveCap : storefrontEmissiveCap
            return min(raw * (1.0 + 0.05 * n), cap)
        }
        if flag > 7.5 && flag < 8.5 {
            return min(raw * (1.0 + 0.08 * n), windowEmissiveCap)
        }
        if flag > 27.5 && flag < 28.5 {
            return min(raw * (1.0 + 0.05 * n), signEmissiveCap)
        }
        return raw
    }
}

// MARK: - M28 shoreline rules

/// Shared curved shoreline. The Swift geometry builder and the Metal shader
/// use the same three sine terms so the sand edge, wet band, water plane and
/// foam line all follow one irregular curve.
enum M28ShoreRules {
    static let baseZ: Float = -552.0
    static let bandScale: Float = 60.0

    static func shoreOffset(_ x: Float) -> Float {
        // M28: periodic 150 m wave so the curved shoreline stays continuous
        // across the 150 m beach chunks while the shader reproduces the exact
        // same curve from the chunk-local x.
        let safeX = x.isFinite ? x : 0.0
        let phase = safeX * (2.0 * Float.pi / 150.0)
        return 3.2 * sinf(phase + 0.35) + 1.6 * sinf(2.0 * phase + 1.9)
    }

    static func shoreZ(_ x: Float) -> Float {
        baseZ + shoreOffset(x)
    }

    /// 1.0 at the waterline, above 1.0 on land, below 1.0 in the water.
    static func shoreCoord(x: Float, z: Float) -> Float {
        1.0 + (z - shoreZ(x)) / bandScale
    }
}

// MARK: - M28 lighting rules

struct M28Lighting: Equatable {
    let nightFactor: Float
    let nightFill: SIMD3<Float>
    let nightFillStrength: Float
    let charFill: SIMD3<Float>
    let charFillStrength: Float
    let poolStrength: Float
    let shadowFloor: Float
    let lampFillStrength: Float
    let hazeStrength: Float
}

/// M28 lighting: softer night shadows with a visibility floor, a higher cool
/// ambient, wider warm additive pools and a warm radial lamp fill on people
/// and nearby surfaces. Daytime shadows keep their full contrast.
enum M28LightingRules {
    static let ssaoSamplesLow = 10
    static let ssaoSamplesHigh = 20
    static let contactShadowStrength: Float = 0.0
    static let nightSkyFill: Float = M28MaterialRules.nightAmbientStrength
    static let hazeStartDistance: Float = M28MaterialRules.hazeStartDistance
    static let hazeEndDistance: Float = M28MaterialRules.hazeEndDistance

    static func lighting(
        timeOfDay: Float,
        nightFactor: Float,
        sunElevation: Float,
        rain: Float,
        quality: GraphicsQuality
    ) -> M28Lighting {
        let night = min(max(nightFactor.isFinite ? nightFactor : 0.0, 0.0), 1.0)
        let fill = smoothstep(0.12, 0.55, night)
        let poolGate = smoothstep(0.08, 0.42, night)
        return M28Lighting(
            nightFactor: night,
            nightFill: M28MaterialRules.nightAmbient,
            nightFillStrength: M28MaterialRules.nightAmbientStrength * fill,
            charFill: M28MaterialRules.charNightFill,
            charFillStrength: M28MaterialRules.charNightFillStrength * fill,
            poolStrength: M28MaterialRules.poolStrength * poolGate,
            shadowFloor: 1.0 - (1.0 - M28MaterialRules.nightShadowFloor) * smoothstep(0.10, 0.45, night),
            lampFillStrength: M28MaterialRules.lampFillStrength * smoothstep(0.08, 0.42, night),
            hazeStrength: hazeStrength(nightFactor: night)
        )
    }

    static func nightAmbientStrength(nightFactor: Float) -> Float {
        let n = min(max(nightFactor.isFinite ? nightFactor : 0.0, 0.0), 1.0)
        return nightSkyFill * smoothstep(0.12, 0.55, n)
    }

    static func streetPoolStrength(nightFactor: Float) -> Float {
        let n = min(max(nightFactor.isFinite ? nightFactor : 0.0, 0.0), 1.0)
        return M28MaterialRules.poolStrength * smoothstep(0.08, 0.42, n)
    }

    static func shadowFloor(nightFactor: Float) -> Float {
        let n = min(max(nightFactor.isFinite ? nightFactor : 0.0, 0.0), 1.0)
        return 1.0 - (1.0 - M28MaterialRules.nightShadowFloor) * smoothstep(0.10, 0.45, n)
    }

    static func lampFillStrength(nightFactor: Float) -> Float {
        let n = min(max(nightFactor.isFinite ? nightFactor : 0.0, 0.0), 1.0)
        return M28MaterialRules.lampFillStrength * smoothstep(0.08, 0.42, n)
    }

    static func hazeStrength(nightFactor: Float) -> Float {
        let n = min(max(nightFactor.isFinite ? nightFactor : 0.0, 0.0), 1.0)
        return M28MaterialRules.hazeStrengthDay * (1.0 - n) + M28MaterialRules.hazeStrengthNight * n
    }

    static func distanceHaze(distance: Float, nightFactor: Float) -> Float {
        let d = max(distance.isFinite ? distance : 0.0, 0.0)
        let t = min(max((d - hazeStartDistance) / (hazeEndDistance - hazeStartDistance), 0.0), 1.0)
        return t * t * (3.0 - 2.0 * t) * hazeStrength(nightFactor: nightFactor)
    }

    static func smoothstep(_ edge0: Float, _ edge1: Float, _ x: Float) -> Float {
        let t = min(max((x - edge0) / max(edge1 - edge0, 0.0001), 0.0), 1.0)
        return t * t * (3.0 - 2.0 * t)
    }
}

// MARK: - M28 lamp fill uniforms

/// Lockstep with `M28LampUniforms` in Shaders.metal (272 bytes). `params` is
/// (lamp count, radius, strength, pass mode: 0 opaque, 1 additive overlay).
struct M28LampUniforms {
    var positions: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>,
                    SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>)
    var colors: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>,
                 SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>)
    var params: SIMD4<Float>

    init() {
        let zero = SIMD4<Float>(0, 0, 0, 0)
        positions = (zero, zero, zero, zero, zero, zero, zero, zero)
        colors = (zero, zero, zero, zero, zero, zero, zero, zero)
        params = SIMD4<Float>(0, M28MaterialRules.lampFillRadius, 0, 0)
    }
}

enum M28LampRules {
    static let maxLamps = M28MaterialRules.lampFillCount

    /// Picks the nearest lamp pool instances to the camera and packs them for
    /// the fragment shader. Shared by the app renderer and the snapshot harness.
    static func nearest(from matrices: [simd_float4x4], to eye: SIMD3<Float>, nightFactor: Float) -> M28LampUniforms {
        var lamps = M28LampUniforms()
        let night = min(max(nightFactor.isFinite ? nightFactor : 0.0, 0.0), 1.0)
        let strength = M28LightingRules.lampFillStrength(nightFactor: night)
        lamps.params = SIMD4<Float>(0, M28MaterialRules.lampFillRadius, strength, 0)
        guard strength > 0.001, !matrices.isEmpty else { return lamps }
        var ranked: [(Float, SIMD3<Float>)] = []
        ranked.reserveCapacity(matrices.count)
        for m in matrices {
            // Pool instances sit on the ground; lift the fill source to lamp
            // height so faces and upper bodies catch the warm light.
            let p = SIMD3<Float>(m.columns.3.x, m.columns.3.y + 2.8, m.columns.3.z)
            let d = p - eye
            ranked.append((d.x * d.x + d.y * d.y + d.z * d.z, p))
        }
        ranked.sort { $0.0 < $1.0 }
        let count = min(maxLamps, ranked.count)
        let warm = SIMD4<Float>(M28MaterialRules.lampFillWarm.x, M28MaterialRules.lampFillWarm.y, M28MaterialRules.lampFillWarm.z, 1.0)
        var p: [SIMD4<Float>] = []
        var c: [SIMD4<Float>] = []
        for i in 0..<count {
            let pos = ranked[i].1
            p.append(SIMD4<Float>(pos.x, pos.y, pos.z, 0.0))
            c.append(warm)
        }
        while p.count < maxLamps {
            p.append(SIMD4<Float>(0, 0, 0, 0))
            c.append(SIMD4<Float>(0, 0, 0, 0))
        }
        lamps.positions = (p[0], p[1], p[2], p[3], p[4], p[5], p[6], p[7])
        lamps.colors = (c[0], c[1], c[2], c[3], c[4], c[5], c[6], c[7])
        lamps.params = SIMD4<Float>(Float(count), M28MaterialRules.lampFillRadius, strength, 0)
        return lamps
    }
}

// MARK: - M28 idle pose rules

/// Per-NPC idle pose profile. The rig adds these offsets on top of the M27
/// stance so each pedestrian has a different arm bend, wrist relax, foot
/// placement, hip shift and head turn.
struct M28IdleProfile: Equatable {
    let armOut: Float
    let armForwardL: Float
    let armForwardR: Float
    let elbowBendL: Float
    let elbowBendR: Float
    let wristBendL: Float
    let wristBendR: Float
    let footForwardL: Float
    let footForwardR: Float
    let kneeBendL: Float
    let kneeBendR: Float
    let hipShift: Float
    let hipRoll: Float
    let torsoYaw: Float
    let headYaw: Float
    let headPitch: Float
    let headRoll: Float
}

enum M28IdleRules {
    static let armBentDegrees: Float = 22.0
    static let headTurnDegrees: Float = 20.0
    static let weightShift: Float = 0.040

    static func profile(seed: Float, index: Int = 0) -> M28IdleProfile {
        let s = (seed.isFinite ? seed : 0.0) + Float(index) * 0.61
        let a = sinf(s * 2.31 + 0.4)
        let b = cosf(s * 1.73 + 1.1)
        let c = sinf(s * 3.07 + 2.2)
        let d = cosf(s * 2.69 + 0.7)
        let e = sinf(s * 1.29 + 3.1)
        let f = cosf(s * 3.53 + 1.9)
        return M28IdleProfile(
            armOut: 0.048 + 0.022 * a,
            armForwardL: 0.035 + 0.085 * b,
            armForwardR: 0.030 - 0.080 * c,
            // M36: larger relaxed elbow bends so arms never hang stiff.
            elbowBendL: 0.26 + 0.16 * (0.5 + 0.5 * d),
            elbowBendR: 0.24 + 0.18 * (0.5 + 0.5 * e),
            wristBendL: 0.10 + 0.18 * (0.5 + 0.5 * f),
            wristBendR: 0.08 + 0.20 * (0.5 + 0.5 * a),
            footForwardL: 0.055 + 0.085 * (0.5 + 0.5 * b),
            footForwardR: -(0.035 + 0.075 * (0.5 + 0.5 * c)),
            kneeBendL: 0.035 + 0.060 * (0.5 + 0.5 * d),
            kneeBendR: 0.030 + 0.055 * (0.5 + 0.5 * e),
            hipShift: 0.040 * a,
            hipRoll: 0.032 * b,
            torsoYaw: 0.060 * c,
            headYaw: 0.20 * d,
            headPitch: 0.045 * e,
            headRoll: 0.035 * f
        )
    }

    static func animation(seed: Float, index: Int = 0) -> CharacterAnimationState {
        var anim = M27IdleRules.animation(seed: seed, index: index)
        let s = seed.isFinite ? seed : Float(index) * 0.73
        anim.m28IdleSeed = s + Float(index) * 0.61
        anim.m28IdleWeight = 1.0
        anim.lookYaw = 0.26 * sinf(s * 2.17 + 0.4)
        anim.lookPitch = 0.055 * sinf(s * 1.31 + 1.1)
        return anim
    }
}

// MARK: - M28 snapshot catalog

/// M28 catalog: 174 shots. The first 172 M27 shots keep their definitions
/// unchanged under m28_ ids, then 2 new close-ups: a character head and
/// shoulders at 1.2 m in daylight and a ground-level shoreline foam close-up.
enum M28SnapshotCatalog {
    static let width = 1280
    static let height = 720
    static let gridDistrictCount = M27SnapshotCatalog.gridDistrictCount
    static let gridTimeCount = M27SnapshotCatalog.gridTimeCount
    static let gridCount = M27SnapshotCatalog.gridCount
    static let materialCloseUpCount = M27SnapshotCatalog.materialCloseUpCount
    static let debugViewCount = M27SnapshotCatalog.debugViewCount
    static let qualityPairCount = M27SnapshotCatalog.qualityPairCount
    static let qualityPairShotCount = M27SnapshotCatalog.qualityPairShotCount
    static let collisionCount = M27SnapshotCatalog.collisionCount
    static let closeUpCount = M27SnapshotCatalog.closeUpCount
    static let m25CloseUpCount = M27SnapshotCatalog.m25CloseUpCount
    static let m26CloseUpCount = M27SnapshotCatalog.m26CloseUpCount
    static let m27CloseUpCount = M27SnapshotCatalog.m27CloseUpCount
    static let m27QualityPairCount = M27SnapshotCatalog.m27QualityPairCount
    static let m28CloseUpCount = 2
    static let totalCount = M27SnapshotCatalog.totalCount + m28CloseUpCount
    static let expectedShotCount = 174
    static let groups: [String] = [
        "grid", "material", "debug", "qualityPair", "collision",
        "closeUp", "m25CloseUp", "m26CloseUp", "m27CloseUp", "m28CloseUp"
    ]
    static let m28CloseUpNames: [String] = [
        "characterHeadShoulders1_2m", "shorelineFoamGround"
    ]
    static let timesOfDay = M27SnapshotCatalog.timesOfDay
    static let timeNames = M27SnapshotCatalog.timeNames
    static let rainAmounts = M27SnapshotCatalog.rainAmounts
    static let focusNames = M27SnapshotCatalog.focusNames
    static let materialNames = M27SnapshotCatalog.materialNames
    static let debugNames = M27SnapshotCatalog.debugNames
    static let pairNames = M27SnapshotCatalog.pairNames
    static let collisionNames = M27SnapshotCatalog.collisionNames
    static let closeUpNames = M27SnapshotCatalog.closeUpNames
    static let m25CloseUpNames = M27SnapshotCatalog.m25CloseUpNames
    static let m26CloseUpNames = M27SnapshotCatalog.m26CloseUpNames
    static let m27CloseUpNames = M27SnapshotCatalog.m27CloseUpNames
    static let m27PairNames = M27SnapshotCatalog.m27PairNames
    static let pedTints = M27SnapshotCatalog.pedTints

    static let shots: [M24SnapshotShot] = buildShots()
    static let shotCount = totalCount

    static func shot(at index: Int) -> M24SnapshotShot? {
        guard index >= 0 && index < shots.count else { return nil }
        return shots[index]
    }

    static func shots(inGroup group: String) -> [M24SnapshotShot] {
        shots.filter { $0.group == group }
    }

    static func shotCount(inGroup group: String) -> Int {
        shots(inGroup: group).count
    }

    static func shotIDs() -> [String] {
        shots.map { $0.id }
    }

    static func shotIDsAreUnique() -> Bool {
        Set(shotIDs()).count == shots.count
    }

    static func fileName(for shot: M24SnapshotShot) -> String {
        "\(shot.id).png"
    }

    static func qualityPairShots() -> [(low: M24SnapshotShot, high: M24SnapshotShot)] {
        var pairs: [(low: M24SnapshotShot, high: M24SnapshotShot)] = []
        for name in pairNames {
            guard let low = shots.first(where: { $0.group == "qualityPair" && $0.quality == "low" && $0.district == name }),
                  let high = shots.first(where: { $0.group == "qualityPair" && $0.quality == "high" && $0.district == name }) else {
                continue
            }
            pairs.append((low: low, high: high))
        }
        return pairs
    }

    static func groundY(x: Float, z: Float) -> Float {
        M26SnapshotCatalog.groundY(x: x, z: z)
    }

    private static func makeShot(
        index: Int,
        name: String,
        group: String,
        district: String,
        focus: String,
        timeOfDay: Float,
        rain: Float,
        camera: SIMD3<Float>,
        target: SIMD3<Float>,
        fov: Float = 55.0,
        quality: String = "high",
        debugView: Int = 0,
        cars: [M24HeroCar] = [],
        peds: [M24HeroPed] = [],
        props: [M24HeroProp] = []
    ) -> M24SnapshotShot {
        let night = DayNightCycle.nightFactor(atTime: timeOfDay)
        let elevation = DayNightCycle.sunElevation(atTime: timeOfDay)
        let id = String(format: "m28_%03d_%@", index, name)
        return M24SnapshotShot(
            index: index, id: id, group: group, district: district, focus: focus,
            timeOfDay: timeOfDay, nightFactor: night, sunElevation: elevation, rain: rain,
            camera: camera, target: target, fovDegrees: fov, quality: quality,
            debugView: debugView, cars: cars, peds: peds, props: props
        )
    }

    private static func buildShots() -> [M24SnapshotShot] {
        var out: [M24SnapshotShot] = []
        out.reserveCapacity(totalCount)
        // First 172: exact M27 definitions with m28_ ids.
        for shot in M27SnapshotCatalog.shots {
            var id = shot.id
            if id.hasPrefix("m27_") {
                id = "m28_" + id.dropFirst(4)
            }
            out.append(M24SnapshotShot(
                index: shot.index, id: id, group: shot.group, district: shot.district,
                focus: shot.focus, timeOfDay: shot.timeOfDay, nightFactor: shot.nightFactor,
                sunElevation: shot.sunElevation, rain: shot.rain, camera: shot.camera,
                target: shot.target, fovDegrees: shot.fovDegrees, quality: shot.quality,
                debugView: shot.debugView, cars: shot.cars, peds: shot.peds, props: shot.props
            ))
        }
        let midday = timesOfDay[2]
        let tints = pedTints
        var index = out.count

        // 172. Character head and shoulders at 1.2 m in daylight: shoulder,
        // sleeve, collar and neck join with a sculpted face.
        let headPed = M24HeroPed(
            x: -30.0, z: -472.0, y: 0.16, yaw: 0.0, style: 0, tint: tints[0]
        )
        out.append(makeShot(
            index: index, name: "m28Close_characterHeadShoulders1_2m", group: "m28CloseUp",
            district: "m28CloseUp", focus: "characterHeadShoulders1_2m",
            timeOfDay: midday, rain: 0.0,
            camera: SIMD3<Float>(-30.0, 1.78, -470.8),
            target: SIMD3<Float>(-30.0, 1.76, -472.0),
            fov: 34.0, peds: [headPed]
        ))
        index += 1

        // 173. Shoreline wet sand and foam edge close-up at ground level.
        out.append(makeShot(
            index: index, name: "m28Close_shorelineFoamGround", group: "m28CloseUp",
            district: "m28CloseUp", focus: "shorelineFoamGround",
            timeOfDay: midday, rain: 0.0,
            camera: SIMD3<Float>(-20.0, 0.30, -549.75),
            target: SIMD3<Float>(-20.0, -0.06, -550.5),
            fov: 44.0
        ))
        index += 1
        return out
    }
}

// MARK: - M28 changelog rules

enum M28ChangelogRules {
    static let requiredVersions: [String] = [
        "1.18.0", "1.17.0", "1.16.0", "1.15.0", "1.14.0", "1.13.0", "1.12.0", "1.11.0", "1.10.0", "1.9.0", "1.8.0",
        "1.7.0", "1.6.0", "1.5.0", "1.4.0", "1.3.0", "1.2.0", "1.1.0", "1.0.0"
    ]
    static let requiredSections: [String] = ["### Added", "### Changed", "### Fixed", "### CI run"]
    static let requiredBuildToken = "build 30"
    static let requiredVersionHeading = "## [1.18.0]"

    static func missingVersions(in text: String) -> [String] {
        requiredVersions.filter { !text.contains("## [\($0)]") }
    }

    static func currentBlock(in text: String) -> String? {
        guard let start = text.range(of: requiredVersionHeading) else { return nil }
        let rest = text[start.lowerBound...]
        if let next = rest.range(of: "\n## [", range: rest.index(after: start.lowerBound)..<rest.endIndex) {
            return String(rest[..<next.lowerBound])
        }
        return String(rest)
    }

    static func missingSections(in text: String) -> [String] {
        guard let block = currentBlock(in: text) else { return requiredSections }
        return requiredSections.filter { !block.contains($0) }
    }

    static func hasBuildToken(in text: String) -> Bool {
        guard let block = currentBlock(in: text) else { return false }
        return block.contains(requiredBuildToken)
    }

    static func hasDatedCIRun(in text: String) -> Bool {
        guard let block = currentBlock(in: text) else { return false }
        guard let ciStart = block.range(of: "### CI run") else { return false }
        let ciBlock = block[ciStart.lowerBound...]
        let entries = ciBlock.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.hasPrefix("- ") }
        return entries.contains { $0.contains("2026-") }
    }

    static func isValid(_ text: String) -> Bool {
        missingVersions(in: text).isEmpty
            && missingSections(in: text).isEmpty
            && hasBuildToken(in: text)
            && hasDatedCIRun(in: text)
    }
}
