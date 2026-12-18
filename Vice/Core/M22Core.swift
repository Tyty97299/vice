import Foundation
import simd

// M22 Phase 4: thermal and performance smarts plus city life props for
// v1.12.0. Pure rules so the headless self-test can prove update stepping,
// culling, LOD, pooling, prop placement and texture budgets without Metal.

enum M22Version {
    static let marketing = "1.12.0"
    static let build = 24
    static let label = "VICE 1.12.0 · M22"
    static let settingsLabel = "VICE 1.12.0 · BUILD 24"
    static let tag = "v1.12.0"
    static let ipaName = "Vice_v1.12.0.ipa"
}

enum M22ReleaseRules {
    static let expectedBundleID = "com.tyty97299.vice"
    static let expectedMarketing = M22Version.marketing
    static let expectedBuild = String(M22Version.build)
    static let expectedIPAName = M22Version.ipaName
    static let minimumIPABytes = 100_000
    static let targetIPABytes = 80 * 1024 * 1024
    static let maximumIPABytes = 150 * 1024 * 1024
    static let maximumAppBytes = M16PerformanceGuard.maxAppBytes

    static func ipaSizeIsHealthy(_ bytes: Int) -> Bool {
        bytes > minimumIPABytes && bytes < maximumIPABytes
    }

    static func ipaMeetsTarget(_ bytes: Int) -> Bool {
        bytes > minimumIPABytes && bytes <= targetIPABytes
    }

    static func bundleIsCurrent(identifier: String, marketing: String, build: String) -> Bool {
        identifier == expectedBundleID
            && marketing == expectedMarketing
            && build == expectedBuild
    }

    static func ipaNameMatches(_ name: String, marketing: String) -> Bool {
        name == "Vice_v\(marketing).ipa"
    }
}

// MARK: - Update stepping rules

enum M22UpdateTier: Int, CaseIterable {
    case near
    case mid
    case far
    case slept
}

struct M22UpdateRanges: Equatable {
    let near: Float
    let mid: Float
    let far: Float
}

enum M22UpdateRules {
    static let nearInterval = 1
    static let midInterval = 2
    static let farInterval = 4
    static let interactionRadius: Float = 18.0

    static func ranges(for quality: GraphicsQuality) -> M22UpdateRanges {
        switch quality.tier {
        case .low:
            return M22UpdateRanges(near: 30.0, mid: 60.0, far: 100.0)
        case .medium:
            return M22UpdateRanges(near: 35.0, mid: 72.0, far: 125.0)
        case .high:
            return M22UpdateRanges(near: 40.0, mid: 85.0, far: 150.0)
        }
    }

    static func tier(distanceSq: Float, quality: GraphicsQuality) -> M22UpdateTier {
        let d = distanceSq.isFinite ? max(distanceSq, 0.0) : Float.greatestFiniteMagnitude
        let r = ranges(for: quality)
        if d <= r.near * r.near { return .near }
        if d <= r.mid * r.mid { return .mid }
        if d <= r.far * r.far { return .far }
        return .slept
    }

    static func interval(for tier: M22UpdateTier) -> Int {
        switch tier {
        case .near: return nearInterval
        case .mid: return midInterval
        case .far: return farInterval
        case .slept: return 0
        }
    }

    /// Frame multiplier used by a caller. Zero means skip this frame. Near
    /// actors update every frame. Far actors update on one frame in `interval`
    /// and integrate `deltaTime * interval`, so average speed stays correct.
    static func stepMultiplier(tier: M22UpdateTier, frame: UInt64, serial: Int) -> Int {
        let step = interval(for: tier)
        guard step > 0 else { return 0 }
        if step == 1 { return 1 }
        let phase = ((serial % step) + step) % step
        return Int(frame % UInt64(step)) == phase ? step : 0
    }

    static func shouldUpdate(tier: M22UpdateTier, frame: UInt64, serial: Int) -> Bool {
        stepMultiplier(tier: tier, frame: frame, serial: serial) > 0
    }

    static func promote(tier: M22UpdateTier, distanceSq: Float, radius: Float = interactionRadius) -> M22UpdateTier {
        let r = radius.isFinite ? max(radius, 0.0) : interactionRadius
        let d = distanceSq.isFinite ? max(distanceSq, 0.0) : Float.greatestFiniteMagnitude
        return d <= r * r ? .near : tier
    }

    static func accumulatedDelta(deltaTime: Float, multiplier: Int) -> Float {
        let dt = deltaTime.isFinite ? min(max(deltaTime, 0.0), 0.1) : 0.0
        let m = min(max(multiplier, 0), farInterval)
        return dt * Float(m)
    }

    static func parkedTier() -> M22UpdateTier {
        .slept
    }
}

// MARK: - Frustum and distance culling rules

struct M22Frustum {
    let left: SIMD4<Float>
    let right: SIMD4<Float>
    let bottom: SIMD4<Float>
    let top: SIMD4<Float>
    let near: SIMD4<Float>
    let far: SIMD4<Float>

    private static func normalizedPlane(_ p: SIMD4<Float>) -> SIMD4<Float> {
        let length = sqrtf(p.x * p.x + p.y * p.y + p.z * p.z)
        let inv = 1.0 / max(length, 1.0e-6)
        return SIMD4<Float>(p.x * inv, p.y * inv, p.z * inv, p.w * inv)
    }

    init(viewProjection m: simd_float4x4) {
        let r0 = SIMD4<Float>(m.columns.0.x, m.columns.1.x, m.columns.2.x, m.columns.3.x)
        let r1 = SIMD4<Float>(m.columns.0.y, m.columns.1.y, m.columns.2.y, m.columns.3.y)
        let r2 = SIMD4<Float>(m.columns.0.z, m.columns.1.z, m.columns.2.z, m.columns.3.z)
        let r3 = SIMD4<Float>(m.columns.0.w, m.columns.1.w, m.columns.2.w, m.columns.3.w)
        func add(_ a: SIMD4<Float>, _ b: SIMD4<Float>) -> SIMD4<Float> {
            SIMD4<Float>(a.x + b.x, a.y + b.y, a.z + b.z, a.w + b.w)
        }
        func sub(_ a: SIMD4<Float>, _ b: SIMD4<Float>) -> SIMD4<Float> {
            SIMD4<Float>(a.x - b.x, a.y - b.y, a.z - b.z, a.w - b.w)
        }
        left = M22Frustum.normalizedPlane(add(r3, r0))
        right = M22Frustum.normalizedPlane(sub(r3, r0))
        bottom = M22Frustum.normalizedPlane(add(r3, r1))
        top = M22Frustum.normalizedPlane(sub(r3, r1))
        near = M22Frustum.normalizedPlane(add(r3, r2))
        far = M22Frustum.normalizedPlane(sub(r3, r2))
    }

    private static func distance(to plane: SIMD4<Float>, from point: SIMD3<Float>) -> Float {
        plane.x * point.x + plane.y * point.y + plane.z * point.z + plane.w
    }

    func containsSphere(center: SIMD3<Float>, radius: Float) -> Bool {
        let r = radius.isFinite ? max(radius, 0.0) : 0.0
        if !center.x.isFinite || !center.y.isFinite || !center.z.isFinite { return false }
        return M22Frustum.distance(to: left, from: center) >= -r
            && M22Frustum.distance(to: right, from: center) >= -r
            && M22Frustum.distance(to: bottom, from: center) >= -r
            && M22Frustum.distance(to: top, from: center) >= -r
            && M22Frustum.distance(to: near, from: center) >= -r
            && M22Frustum.distance(to: far, from: center) >= -r
    }

    func containsAABB(min: SIMD3<Float>, max: SIMD3<Float>) -> Bool {
        let center = SIMD3<Float>((min.x + max.x) * 0.5, (min.y + max.y) * 0.5, (min.z + max.z) * 0.5)
        let half = SIMD3<Float>((max.x - min.x) * 0.5, (max.y - min.y) * 0.5, (max.z - min.z) * 0.5)
        return containsSphere(center: center, radius: simd_length(half))
    }
}

struct M22CullStats: Equatable {
    var chunksTested: Int = 0
    var chunksCulled: Int = 0
    var instancesTested: Int = 0
    var instancesCulled: Int = 0
    var updatesSkipped: Int = 0
    var lodFull: Int = 0
    var lodMid: Int = 0
    var lodFar: Int = 0

    mutating func reset() {
        chunksTested = 0
        chunksCulled = 0
        instancesTested = 0
        instancesCulled = 0
        updatesSkipped = 0
        lodFull = 0
        lodMid = 0
        lodFar = 0
    }
}

enum M22CullRules {
    static let maxChunkHeight: Float = 64.0

    static func boundsRadius(for prototype: Int) -> Float {
        switch prototype {
        case CityProto.palm, CityProto.m22PalmTall, CityProto.m22PalmLodMid, CityProto.m22PalmLodFar:
            return 4.8
        case CityProto.lamp, CityProto.m22PromenadeLamp, CityProto.m22CityLamp,
             CityProto.m22LampLodMid, CityProto.m22LampLodFar:
            return 5.6
        case CityProto.m22LifeguardTower, CityProto.m22LifeguardTowerLodFar:
            return 4.2
        case CityProto.m22SeaWall:
            return 76.0
        case CityProto.m22FoamStrip:
            return 8.0
        default:
            return 2.4
        }
    }

    /// Large base slabs and buildings are handled by chunk culling. Small
    /// props, details, signs and new city life pieces use per-instance tests.
    static func isPerInstanceCullable(_ prototype: Int) -> Bool {
        if prototype >= CityProto.m22Base { return prototype != CityProto.m22SeaWall }
        switch prototype {
        case CityProto.bench, CityProto.bin, CityProto.hydrant, CityProto.trafficLight,
             CityProto.busStop, CityProto.roadSign, CityProto.fireEscape, CityProto.bag, CityProto.phone,
             CityProto.propUtilityPole, CityProto.propTrash, CityProto.propNeonTube,
             CityProto.spikeStrip, CityProto.roadblockBarrier, CityProto.cashBundle:
            return true
        default:
            if prototype >= CityProto.m14PropBase && prototype < CityProto.m14PropBase + CityProto.m14PropCount {
                return true
            }
            if prototype >= CityProto.m15PropBase && prototype < CityProto.m15PropBase + CityProto.m15PropCount {
                return true
            }
            return false
        }
    }

    static func shouldCullInstance(
        frustum: M22Frustum?,
        center: SIMD3<Float>,
        radius: Float,
        maxDistanceSq: Float?,
        focus: SIMD2<Float>
    ) -> Bool {
        if let maxSq = maxDistanceSq {
            let dx = center.x - focus.x
            let dz = center.z - focus.y
            if dx * dx + dz * dz > maxSq { return true }
        }
        if let f = frustum {
            if !f.containsSphere(center: center, radius: radius) { return true }
        }
        return false
    }

    static func maxVisibleParkedCars(for quality: GraphicsQuality) -> Int {
        switch quality.tier {
        case .low: return 16
        case .medium: return 26
        case .high: return 36
        }
    }

    static func maxVisibleStreetProps(for quality: GraphicsQuality) -> Int {
        switch quality.tier {
        case .low: return 120
        case .medium: return 210
        case .high: return 320
        }
    }

    static func maxM22PropsPerChunk(for quality: GraphicsQuality) -> Int {
        switch quality.tier {
        case .low: return 18
        case .medium: return 28
        case .high: return 40
        }
    }

    static func maxFoamStrips(for quality: GraphicsQuality) -> Int {
        switch quality.tier {
        case .low: return 3
        case .medium: return 5
        case .high: return 8
        }
    }
}

// MARK: - Mesh LOD rules

enum M22LodLevel: Int, CaseIterable {
    case full = 0
    case mid = 1
    case far = 2
}

struct M22LodThresholds: Equatable {
    let mid: Float
    let far: Float
    let hysteresis: Float
}

enum M22LodRules {
    static func thresholds(for quality: GraphicsQuality) -> M22LodThresholds {
        switch quality.tier {
        case .low:
            return M22LodThresholds(mid: 28.0, far: 55.0, hysteresis: 4.0)
        case .medium:
            return M22LodThresholds(mid: 34.0, far: 68.0, hysteresis: 5.0)
        case .high:
            return M22LodThresholds(mid: 45.0, far: 95.0, hysteresis: 6.0)
        }
    }

    static func level(distanceSq: Float, current: M22LodLevel, quality: GraphicsQuality) -> M22LodLevel {
        let d = sqrtf(distanceSq.isFinite ? max(distanceSq, 0.0) : Float.greatestFiniteMagnitude)
        let t = thresholds(for: quality)
        let upToMid = max(t.mid - t.hysteresis, 0.0)
        let upToFar = max(t.far - t.hysteresis, 0.0)
        switch current {
        case .full:
            if d >= t.far { return .far }
            if d >= t.mid { return .mid }
            return .full
        case .mid:
            if d >= t.far { return .far }
            if d <= upToMid { return .full }
            return .mid
        case .far:
            if d <= upToMid { return .full }
            if d <= upToFar { return .mid }
            return .far
        }
    }

    static func isCarBody(_ prototype: Int) -> Bool {
        if prototype >= CityProto.carBase && prototype < CityProto.carBase + CityProto.carCount { return true }
        if prototype >= CityProto.m11CarBase && prototype < CityProto.m11CarBase + CityProto.m11CarCount { return true }
        if prototype == CityProto.m30SuvCar { return true }
        return false
    }

    static func isLodEligible(_ prototype: Int) -> Bool {
        switch prototype {
        case CityProto.palm, CityProto.m22PalmTall, CityProto.lamp, CityProto.m22PromenadeLamp,
             CityProto.m22CityLamp, CityProto.bench, CityProto.bin, CityProto.m22Bollard,
             CityProto.m22LifeguardTower:
            return true
        default:
            return isCarBody(prototype)
        }
    }

    static func variant(basePrototype: Int, level: M22LodLevel) -> Int {
        if isCarBody(basePrototype) {
            // Keep the full car body until the far threshold so paint and
            // glass stay exact at street distances; then swap to the very
            // light silhouette.
            return level == .far ? CityProto.m22CarLodFar : basePrototype
        }
        switch basePrototype {
        case CityProto.palm, CityProto.m22PalmTall:
            switch level {
            case .full: return basePrototype
            case .mid: return CityProto.m22PalmLodMid
            case .far: return CityProto.m22PalmLodFar
            }
        case CityProto.lamp, CityProto.m22PromenadeLamp, CityProto.m22CityLamp:
            switch level {
            case .full: return basePrototype
            case .mid: return CityProto.m22LampLodMid
            case .far: return CityProto.m22LampLodFar
            }
        case CityProto.bench:
            switch level {
            case .full: return CityProto.bench
            case .mid: return CityProto.m22BenchLodMid
            case .far: return CityProto.m22BenchLodFar
            }
        case CityProto.bin:
            switch level {
            case .full: return CityProto.bin
            case .mid: return CityProto.m22BinLodMid
            case .far: return CityProto.m22BinLodFar
            }
        case CityProto.m22Bollard:
            return level == .far ? CityProto.m22BollardLodFar : CityProto.m22Bollard
        case CityProto.m22LifeguardTower:
            return level == .far ? CityProto.m22LifeguardTowerLodFar : CityProto.m22LifeguardTower
        default:
            return basePrototype
        }
    }
}

// MARK: - Fixed-slot pool

struct M22Pool {
    let capacity: Int
    private var freeSlots: [Int]
    private(set) var activeCount: Int = 0
    private(set) var peakActive: Int = 0
    private(set) var totalAcquires: Int = 0
    private(set) var totalReleases: Int = 0

    init(capacity: Int) {
        let cap = max(capacity, 0)
        self.capacity = cap
        self.freeSlots = Array(0..<cap)
    }

    var availableCount: Int { freeSlots.count }
    var isExhausted: Bool { freeSlots.isEmpty }

    mutating func acquire() -> Int? {
        guard let slot = freeSlots.popLast() else { return nil }
        activeCount += 1
        peakActive = max(peakActive, activeCount)
        totalAcquires += 1
        return slot
    }

    mutating func release(_ slot: Int) -> Bool {
        guard slot >= 0, slot < capacity, activeCount > 0, !freeSlots.contains(slot) else { return false }
        freeSlots.append(slot)
        activeCount -= 1
        totalReleases += 1
        return true
    }

    mutating func reset() {
        freeSlots.removeAll(keepingCapacity: true)
        for slot in 0..<capacity { freeSlots.append(slot) }
        activeCount = 0
    }
}

// MARK: - M22 prop atlas and budget

enum M22AssetCatalog {
    static let propsAtlasHighName = "M22PropsAtlasHigh"
    static let propsAtlasLowName = "M22PropsAtlasLow"
    static let atlasColumns = 4
    static let atlasRows = 2
    static let cellCount = atlasColumns * atlasRows
    static let cellNames: [String] = [
        "palmBark", "palmFrond", "benchWood", "binMetal",
        "bollardStripe", "lampMetal", "shoreFoam", "lifeguardSign"
    ]

    static func propsAtlasName(for quality: GraphicsQuality) -> String {
        switch quality.tier {
        case .low, .medium: return propsAtlasLowName
        case .high: return propsAtlasHighName
        }
    }

    static func propsAtlasDimension(for quality: GraphicsQuality) -> Int {
        quality.tier == .high ? 1024 : 512
    }

    static func propsAtlasBytes(for quality: GraphicsQuality) -> Int {
        let dim = propsAtlasDimension(for: quality)
        return M21TextureRules.textureBytes(width: dim, height: dim, astc: true, mipmaps: true)
    }

    static func cellRect(_ index: Int) -> (u0: Float, v0: Float, u1: Float, v1: Float) {
        let clamped = ((index % cellCount) + cellCount) % cellCount
        let col = clamped % atlasColumns
        let row = clamped / atlasColumns
        let du = 1.0 / Float(atlasColumns)
        let dv = 1.0 / Float(atlasRows)
        let u0 = Float(col) * du
        let v0 = Float(row) * dv
        return (u0, v0, u0 + du, v0 + dv)
    }

    static func worldTextureBytes(for quality: GraphicsQuality) -> Int {
        M21AssetCatalog.worldTextureBytes(for: quality) + propsAtlasBytes(for: quality)
    }

    static func textureBudgetBytes(for quality: GraphicsQuality) -> Int {
        M21AssetCatalog.textureBudgetBytes(for: quality)
    }

    static func fitsBudget(_ quality: GraphicsQuality) -> Bool {
        let bytes = worldTextureBytes(for: quality)
        return bytes > 0 && bytes <= textureBudgetBytes(for: quality)
            && bytes < M22ReleaseRules.maximumAppBytes
    }

    static func allRuntimeNames() -> [String] {
        [propsAtlasHighName, propsAtlasLowName]
    }

    static let originalNames: [String] = M21AssetCatalog.originalNames + [
        "Marisol Beach", "Marisol Cab Co.", "Marisol Island"
    ]

    static func containsForbiddenBrand(_ text: String) -> Bool {
        let lower = text.lowercased()
        return M21AssetCatalog.forbiddenBrands.contains { lower.contains($0.lowercased()) }
    }

    static func isOriginalMarisolName(_ name: String) -> Bool {
        originalNames.contains(name) || name.hasPrefix("M22") || name.hasPrefix("M21") || name.hasPrefix("VICE")
    }
}

// MARK: - City life props, placement and shoreline rules

enum M22PropKind: Int, CaseIterable {
    case palmTall = 0
    case palmLean
    case promenadeLamp
    case cityLamp
    case bench
    case bin
    case bollard
    case seaWall
    case lifeguardTower
    case duneGrass
    case rock
    case buoy
    case shower
    case foamStrip

    var prototypeIndex: Int {
        switch self {
        case .palmTall: return CityProto.m22PalmTall
        case .palmLean: return CityProto.palm
        case .promenadeLamp: return CityProto.m22PromenadeLamp
        case .cityLamp: return CityProto.m22CityLamp
        case .bench: return CityProto.bench
        case .bin: return CityProto.bin
        case .bollard: return CityProto.m22Bollard
        case .seaWall: return CityProto.m22SeaWall
        case .lifeguardTower: return CityProto.m22LifeguardTower
        case .duneGrass: return CityProto.m22DuneGrass
        case .rock: return CityProto.m22Rock
        case .buoy: return CityProto.m22Buoy
        case .shower: return CityProto.m22Shower
        case .foamStrip: return CityProto.m22FoamStrip
        }
    }

    var collisionRadius: Float {
        switch self {
        case .palmTall, .palmLean: return 0.34
        case .promenadeLamp, .cityLamp: return 0.24
        case .bench: return 0.78
        case .bin: return 0.34
        case .bollard: return 0.22
        case .seaWall: return 0.0
        case .lifeguardTower: return 1.25
        case .duneGrass: return 0.0
        case .rock: return 0.55
        case .buoy: return 0.0
        case .shower: return 0.36
        case .foamStrip: return 0.0
        }
    }

    var solid: Bool { collisionRadius > 0.0 }

    var cullDistance: Float {
        switch self {
        case .palmTall, .palmLean: return 160.0
        case .promenadeLamp, .cityLamp: return 150.0
        case .bench, .bin: return 85.0
        case .bollard: return 65.0
        case .seaWall: return 220.0
        case .lifeguardTower: return 170.0
        case .duneGrass, .rock: return 105.0
        case .buoy: return 150.0
        case .shower: return 95.0
        case .foamStrip: return 210.0
        }
    }

    var maxPerChunk: Int {
        switch self {
        case .palmTall: return 2
        case .palmLean: return 1
        case .promenadeLamp: return 4
        case .cityLamp: return 4
        case .bench: return 2
        case .bin: return 2
        case .bollard: return 10
        case .seaWall: return 1
        case .lifeguardTower: return 1
        case .duneGrass: return 4
        case .rock: return 3
        case .buoy: return 2
        case .shower: return 1
        case .foamStrip: return 8
        }
    }

    var isBeachOnly: Bool {
        switch self {
        case .promenadeLamp, .seaWall, .lifeguardTower, .duneGrass, .buoy, .shower, .foamStrip, .palmLean:
            return true
        default:
            return false
        }
    }
}

enum M22PropCatalog {
    static let count = M22PropKind.allCases.count
    static let materialFlag: Float = 22.0
    static let maxPerChunk = 48

    static var totalMaxPerChunkAllKinds: Int {
        M22PropKind.allCases.reduce(0) { $0 + $1.maxPerChunk }
    }

    static func totalMaxPerChunk(isBeach: Bool) -> Int {
        M22PropKind.allCases.reduce(0) { sum, kind in
            guard !kind.isBeachOnly || isBeach else { return sum }
            return sum + kind.maxPerChunk
        }
    }

    static func cullDistance(forPrototype prototype: Int) -> Float {
        switch prototype {
        case CityProto.m22PalmLodMid, CityProto.m22PalmLodFar: return 150.0
        case CityProto.m22LampLodMid, CityProto.m22LampLodFar: return 140.0
        case CityProto.m22BenchLodMid, CityProto.m22BenchLodFar: return 85.0
        case CityProto.m22BinLodMid, CityProto.m22BinLodFar: return 85.0
        case CityProto.m22BollardLodFar: return 65.0
        case CityProto.m22LifeguardTowerLodFar: return 160.0
        case CityProto.m22CarLodMid, CityProto.m22CarLodFar: return 150.0
        default:
            for kind in M22PropKind.allCases where kind.prototypeIndex == prototype {
                return kind.cullDistance
            }
            return 90.0
        }
    }

    static func isValid() -> Bool {
        count == 14
            && M22PropKind.allCases.allSatisfy { kind in
                kind.prototypeIndex >= 0 && kind.prototypeIndex < CityProto.prototypeCount
                    && kind.maxPerChunk > 0 && kind.cullDistance > 0
            }
            && totalMaxPerChunkAllKinds <= maxPerChunk
    }
}

struct M22Placement: Equatable {
    let kind: M22PropKind
    let x: Float
    let y: Float
    let z: Float
    let yaw: Float
    let scale: Float
}

/// Deterministic city life placement shared by CityPlan, collision building
/// and the M20 pedestrian prop footprint list.
enum M22CityLifeRules {
    static let seaWallOffsetZ: Float = -486.45
    static let seaWallChunkHalfWidth: Float = 75.0
    static let seaWallAccessOffsetX: Float = 45.0
    static let seaWallAccessGapWidth: Float = 6.0
    static let bollardZ: Float = -485.35
    static let promenadeLampZ: Float = -465.0
    static let promenadeExtraBenchZ: Float = -482.6
    static let promenadeExtraBinZ: Float = -482.0
    static let cityLampKerb: Float = 66.2
    static let cityLampAlong: Float = 37.5
    static let cityBollardAlong: Float = 52.0
    static let cityExtraBenchAlong: Float = 46.0
    static let cityExtraBinAlong: Float = 49.5

    static func bollardXs(cx: Float) -> [Float] {
        (0..<10).map { cx - 67.5 + Float($0) * 15.0 }
    }

    static func promenadeBollards(cx: Float) -> [SIMD2<Float>] {
        bollardXs(cx: cx).map { SIMD2<Float>($0, bollardZ) }
    }

    static func promenadeLamps(cx: Float) -> [SIMD2<Float>] {
        [-50.0, -25.0, 25.0, 50.0].map { SIMD2<Float>(cx + $0, promenadeLampZ) }
    }

    static func promenadeBenches(cx: Float) -> [SIMD2<Float>] {
        [SIMD2<Float>(cx - 18.0, promenadeExtraBenchZ), SIMD2<Float>(cx + 18.0, promenadeExtraBenchZ)]
    }

    static func promenadeBins(cx: Float) -> [SIMD2<Float>] {
        [SIMD2<Float>(cx - 21.5, promenadeExtraBinZ), SIMD2<Float>(cx + 21.5, promenadeExtraBinZ)]
    }

    static func cityLamps(cx: Float, cz: Float) -> [SIMD2<Float>] {
        [
            SIMD2<Float>(cx - cityLampAlong, cz - cityLampKerb),
            SIMD2<Float>(cx + cityLampAlong, cz - cityLampKerb),
            SIMD2<Float>(cx - cityLampAlong, cz + cityLampKerb),
            SIMD2<Float>(cx + cityLampAlong, cz + cityLampKerb)
        ]
    }

    static func cityBollards(cx: Float, cz: Float) -> [SIMD2<Float>] {
        [
            SIMD2<Float>(cx - cityBollardAlong, cz - 65.6),
            SIMD2<Float>(cx + cityBollardAlong, cz - 65.6),
            SIMD2<Float>(cx - cityBollardAlong, cz + 65.6),
            SIMD2<Float>(cx + cityBollardAlong, cz + 65.6)
        ]
    }

    static func cityBenches(cx: Float, cz: Float) -> [SIMD2<Float>] {
        [SIMD2<Float>(cx - cityExtraBenchAlong, cz - 65.6), SIMD2<Float>(cx + cityExtraBenchAlong, cz + 65.6)]
    }

    static func cityBins(cx: Float, cz: Float) -> [SIMD2<Float>] {
        [SIMD2<Float>(cx - cityExtraBinAlong, cz - 65.4), SIMD2<Float>(cx + cityExtraBinAlong, cz + 65.4)]
    }

    static func shoreFoam(cx: Float) -> [SIMD2<Float>] {
        (0..<6).map { SIMD2<Float>(cx - 62.5 + Float($0) * 25.0, CityPlan.waterNearZ + 0.45) }
    }

    static func beachShoreDetails(cx: Float) -> [M22Placement] {
        let sandY = CityPlan.sandGroundY
        var out: [M22Placement] = []
        out.append(M22Placement(kind: .lifeguardTower, x: cx - 55.0, y: sandY, z: -515.0, yaw: 0.0, scale: 1.0))
        out.append(M22Placement(kind: .shower, x: cx - 60.0, y: sandY, z: -489.2, yaw: 0.0, scale: 1.0))
        let grassDx: [Float] = [-58.0, -28.0, 26.0, 58.0]
        for (index, dx) in grassDx.enumerated() {
            out.append(M22Placement(
                kind: .duneGrass, x: cx + dx, y: sandY, z: -528.0 + Float(index % 2) * 3.0,
                yaw: Float(index) * 0.7, scale: 1.0
            ))
        }
        let rockDx: [Float] = [-42.0, 6.0, 50.0]
        for (index, dx) in rockDx.enumerated() {
            out.append(M22Placement(
                kind: .rock, x: cx + dx, y: sandY, z: -544.0 - Float(index % 2) * 2.5,
                yaw: Float(index) * 1.1, scale: 1.0
            ))
        }
        out.append(M22Placement(kind: .buoy, x: cx - 30.0, y: CityPlan.oceanLevelY + 0.12, z: -566.0, yaw: 0.0, scale: 1.0))
        out.append(M22Placement(kind: .buoy, x: cx + 30.0, y: CityPlan.oceanLevelY + 0.12, z: -570.0, yaw: 0.0, scale: 1.0))
        return out
    }

    static func beachPlacements(cx: Float) -> [M22Placement] {
        let gy = CityPlan.promenadeGroundY
        var out: [M22Placement] = []
        out.append(M22Placement(kind: .seaWall, x: cx, y: 0.0, z: seaWallOffsetZ, yaw: 0.0, scale: 1.0))
        for point in promenadeBollards(cx: cx) {
            out.append(M22Placement(kind: .bollard, x: point.x, y: gy, z: point.y, yaw: 0.0, scale: 1.0))
        }
        for point in promenadeLamps(cx: cx) {
            out.append(M22Placement(kind: .promenadeLamp, x: point.x, y: gy, z: point.y, yaw: 0.0, scale: 1.0))
        }
        out.append(M22Placement(kind: .palmTall, x: cx - 52.0, y: gy, z: -479.5, yaw: 0.4, scale: 1.0))
        out.append(M22Placement(kind: .palmTall, x: cx + 52.0, y: gy, z: -479.5, yaw: 2.1, scale: 1.0))
        out.append(M22Placement(kind: .palmLean, x: cx + 28.0, y: gy, z: -474.8, yaw: 1.2, scale: 1.0))
        for (index, point) in promenadeBenches(cx: cx).enumerated() {
            out.append(M22Placement(kind: .bench, x: point.x, y: gy, z: point.y, yaw: Float.pi, scale: 1.0))
            _ = index
        }
        for point in promenadeBins(cx: cx) {
            out.append(M22Placement(kind: .bin, x: point.x, y: gy, z: point.y, yaw: 0.0, scale: 1.0))
        }
        // M26: the water shader draws the animated foam edge, so the old flat
        // M22 foam ribbon sits under the sand and water instead of reading as
        // a pasted quad on the beach; placements stay for the M22 shore rules.
        let foamY = CityPlan.oceanLevelY - 0.12
        for (index, point) in shoreFoam(cx: cx).enumerated() {
            out.append(M22Placement(
                kind: .foamStrip, x: point.x, y: foamY, z: point.y,
                yaw: (Float(index % 3) - 1.0) * 0.10, scale: 1.0
            ))
        }
        out.append(contentsOf: beachShoreDetails(cx: cx))
        return out
    }

    static func blockPlacements(cx: Float, cz: Float) -> [M22Placement] {
        let gy = CityPlan.blockGroundY
        var out: [M22Placement] = []
        for (index, point) in cityLamps(cx: cx, cz: cz).enumerated() {
            out.append(M22Placement(kind: .cityLamp, x: point.x, y: gy, z: point.y, yaw: Float(index) * 0.5, scale: 1.0))
        }
        for point in cityBollards(cx: cx, cz: cz) {
            out.append(M22Placement(kind: .bollard, x: point.x, y: gy, z: point.y, yaw: 0.0, scale: 1.0))
        }
        out.append(M22Placement(kind: .palmTall, x: cx - 50.0, y: gy, z: cz + 64.8, yaw: 0.2, scale: 1.0))
        out.append(M22Placement(kind: .palmTall, x: cx + 50.0, y: gy, z: cz - 64.8, yaw: 1.7, scale: 1.0))
        for (index, point) in cityBenches(cx: cx, cz: cz).enumerated() {
            out.append(M22Placement(
                kind: .bench, x: point.x, y: gy, z: point.y,
                yaw: index == 0 ? 0.0 : Float.pi, scale: 1.0
            ))
        }
        for point in cityBins(cx: cx, cz: cz) {
            out.append(M22Placement(kind: .bin, x: point.x, y: gy, z: point.y, yaw: 0.0, scale: 1.0))
        }
        return out
    }

    static func placements(cx: Float, cz: Float, isBeach: Bool) -> [M22Placement] {
        isBeach ? beachPlacements(cx: cx) : blockPlacements(cx: cx, cz: cz)
    }

    /// Solid street furniture collision boxes. Large sea wall boxes are built
    /// separately per beach chunk. Footprints stay smaller than the M20
    /// pedestrian steering radii so walkers keep their lanes.
    static func propColliders(for placements: [M22Placement]) -> [CityCollisionBox] {
        var out: [CityCollisionBox] = []
        for p in placements where p.kind.solid {
            let radius = p.kind.collisionRadius
            let height: Float
            switch p.kind {
            case .palmTall, .palmLean: height = 5.5
            case .promenadeLamp, .cityLamp: height = 4.2
            case .bench: height = 0.85
            case .bin: height = 1.0
            case .bollard: height = 0.95
            case .lifeguardTower: height = 5.0
            case .rock: height = 0.8
            case .shower: height = 2.4
            default: height = 1.0
            }
            out.append(CityCollisionBox(
                centerX: p.x, centerZ: p.z, halfX: radius, halfZ: radius,
                minY: p.y, maxY: p.y + height
            ))
        }
        return out
    }

    /// Two solid wall runs per chunk with a 6 m beach access gap at local
    /// +45 m (the player start column), so the promenade, gap and sand stay
    /// walkable while the wall still blocks everyone else.
    static func seaWallColliders(cx: Float) -> [CityCollisionBox] {
        let gapLeft = seaWallAccessOffsetX - seaWallAccessGapWidth * 0.5
        let gapRight = seaWallAccessOffsetX + seaWallAccessGapWidth * 0.5
        let northEdge = -seaWallChunkHalfWidth
        let southEdge = seaWallChunkHalfWidth
        let leftCenter = (northEdge + gapLeft) * 0.5
        let leftHalf = (gapLeft - northEdge) * 0.5
        let rightCenter = (gapRight + southEdge) * 0.5
        let rightHalf = (southEdge - gapRight) * 0.5
        return [
            CityCollisionBox(
                centerX: cx + leftCenter, centerZ: seaWallOffsetZ, halfX: leftHalf, halfZ: 0.34,
                minY: 0.0, maxY: 0.92
            ),
            CityCollisionBox(
                centerX: cx + rightCenter, centerZ: seaWallOffsetZ, halfX: rightHalf, halfZ: 0.34,
                minY: 0.0, maxY: 0.92
            )
        ]
    }

    /// True when a point is on the promenade or sand and clear of the coastal
    /// road, or on a city sidewalk ring and clear of the road lanes.
    static func isOnWalkableBand(x: Float, z: Float, col: Int, row: Int) -> Bool {
        guard col >= 0, col < CityPlan.chunkCount, row >= 0, row < CityPlan.chunkCount,
              x.isFinite, z.isFinite else { return false }
        let center = CityPlan.chunkCenter(col: col, row: row)
        let lx = x - center.x
        let lz = z - center.y
        if row == 0 {
            if abs(lx) > 68.0 { return false }
            // Promenade and sand sit south of the coastal road.
            if z > CityPlan.promenadeNorthZ - 0.5 { return false }
            if z < CityPlan.shoreMinZ { return false }
            return true
        }
        let ax = abs(lx)
        let az = abs(lz)
        guard ax <= 66.9 && az <= 66.9 else { return false }
        // Sidewalk ring only, outside the inner building lot.
        return ax >= 60.0 || az >= 60.0
    }
}

enum M22ShoreRules {
    static let shallowBandWidth: Float = 12.0
    static let foamZOffset: Float = 0.45
    static let wetSandDarken: Float = 0.72
    static let seaWallHeight: Float = 0.86
    static let seaWallDepth: Float = 0.50
    static let foamStripsPerChunk = 6
    static let maxFoamStripsHigh = 8

    static func foamCount(quality: GraphicsQuality) -> Int {
        min(foamStripsPerChunk, M22CullRules.maxFoamStrips(for: quality))
    }

    static func shorelineZ() -> Float {
        CityPlan.waterNearZ
    }

    static func foamIsNearShore(z: Float) -> Bool {
        abs(z - (shorelineZ() + foamZOffset)) <= 1.0
    }
}

enum M22CityLifeBudget {
    static let minBollardsTotal = 80
    static let minPromenadeLampsTotal = 24
    static let minCityLampsTotal = 180
    static let minLifeguardTowers = 8
    static let minFoamStrips = 48
    static let maxExtraParkedCars = 27
    static let totalParkedCars = 60
}
