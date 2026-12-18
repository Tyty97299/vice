import Foundation
import simd

// M31: v1.21.0 (build 33). Vehicle craft pass: wheel arch fit and alloys,
// clean body panels and bumpers, flush lamps, real side details and localized
// damage. All 220 earlier shots stay under their existing ids, cameras and
// scenarios; 7 new M31 close-ups join the screenshots archive.

enum M31Version {
    static let marketing = "1.21.0"
    static let build = 33
    static let label = "VICE 1.21.0 · M31"
    static let settingsLabel = "VICE 1.21.0 · BUILD 33"
    static let tag = "v1.21.0"
    static let ipaName = "Vice_v1.21.0.ipa"
    static let screenshotsName = "Vice_v1.21.0_screenshots.zip"
    static let displayName = "Vice 1.21.0 (33)"
    static let assetFolder = "M29Assets"
}

enum M31ReleaseRules {
    static let expectedBundleID = "com.tyty97299.vice"
    static let expectedMarketing = M31Version.marketing
    static let expectedBuild = String(M31Version.build)
    static let expectedIPAName = M31Version.ipaName
    static let expectedScreenshotsName = M31Version.screenshotsName
    static let minimumIPABytes = 100_000
    static let maximumIPABytes = 160 * 1024 * 1024
    static let minimumScreenshotZipBytes = 1_000_000
    static let maximumScreenshotZipBytes = 390 * 1024 * 1024
    static let expectedShotCount = M31SnapshotCatalog.expectedShotCount
    static let expectedAssetCount = 39
}

/// Shared craft rules for wheel fit, roof lines and wheel arch clearance.
/// The app renderer, snapshot harness and self-test all use these values so
/// sedan, coupe, SUV and police wheels stay in lockstep.
enum M31VehicleCraft {
    /// Half width of the wheel prototype in local units (the lip reaches 0.51).
    static let wheelOuterHalfWidth: Float = 0.51
    /// Tyre lip face is flush with the outer rolled arch lip at hw + 0.024.
    static let wheelOuterOffset: Float = 0.024
    /// Tyre maximum radius in wheel prototype units (tread blocks reach 0.986).
    static let tyreRadiusScale: Float = 0.986
    /// Arch opening band inner and cut radii in wheel radius units.
    static let archBandInnerScale: Float = 1.015
    static let archCutScale: Float = 1.115
    /// Rolled arch flare inner and crest radii in wheel radius units.
    static let archFlareInnerScale: Float = 1.090
    static let archFlareCrestScale: Float = 1.160

    static func wheelWidth(for kind: CarKind) -> Float {
        let def = CarCatalog.definition(for: kind)
        if def.isMotorcycle { return 0.15 }
        if kind == .pickup || kind == .van || kind == .buggy { return 0.30 }
        if kind == .suv { return 0.28 }
        return 0.24
    }

    static func bodyHalfWidth(for def: CarDefinition) -> Float {
        def.halfWidth * 0.86
    }

    /// Wheel hub X offset so the tyre/rim outer face sits flush with the flare.
    static func wheelTrackX(def: CarDefinition, kind: CarKind) -> Float {
        if def.isMotorcycle { return 0.0 }
        return bodyHalfWidth(for: def) + wheelOuterOffset
            - wheelWidth(for: kind) * wheelOuterHalfWidth
    }

    /// Radial gap between the tyre crown and the dark arch opening band.
    static func archBandClearance(def: CarDefinition) -> Float {
        def.wheelRadius * (archBandInnerScale - tyreRadiusScale)
    }

    /// Radial gap between the tyre crown and the inner lip of the painted flare.
    static func archFlareClearance(def: CarDefinition) -> Float {
        def.wheelRadius * (archFlareInnerScale - tyreRadiusScale)
    }

    /// True when the tyre fits radially inside the arch, stays above ground and
    /// sits flush with the flare without poking through the body side.
    static func wheelFitsArch(def: CarDefinition, kind: CarKind) -> Bool {
        let x = wheelTrackX(def: def, kind: kind)
        let hw = bodyHalfWidth(for: def)
        let outerFace = x + wheelWidth(for: kind) * wheelOuterHalfWidth
        let innerFace = x - wheelWidth(for: kind) * wheelOuterHalfWidth
        return archBandClearance(def: def) > 0.005
            && archFlareClearance(def: def) > 0.015
            && outerFace <= hw + wheelOuterOffset + 0.0005
            && outerFace >= hw + wheelOuterOffset - 0.0005
            && innerFace < hw
            && def.wheelRadius * tyreRadiusScale < def.wheelRadius * archBandInnerScale
            && x > 0.0
    }

    /// Roof panel top Y for the crop of cars used in damage close-ups. Keeps
    /// roof dents flat on the painted panel instead of floating or sinking.
    static func roofPanelY(for kind: CarKind, def: CarDefinition) -> Float {
        switch kind {
        case .coupe:
            return (0.29 + 0.50 * 0.96) + 0.39 + 0.0435
        case .muscle:
            return (0.29 + 0.53 * 0.96) + 0.39 + 0.052
        case .sedan, .taxi, .police:
            return (0.31 + 0.55 * 0.96) + 0.50 + 0.060
        case .suv:
            return (0.30 + 0.70 * 0.96) + 0.56 + 0.048
        case .pickup:
            return (0.37 + 0.67 * 0.96) + 0.55 + 0.060
        default:
            return def.bodyHeight - 0.01
        }
    }

    /// Hood panel height for the same crop.
    static func hoodY(for kind: CarKind) -> Float {
        switch kind {
        case .coupe: return 0.29 + 0.50
        case .muscle: return 0.29 + 0.53
        case .sedan, .taxi, .police: return 0.31 + 0.55
        case .suv: return 0.30 + 0.70
        case .pickup: return 0.37 + 0.67
        case .van: return 0.34 + 0.72
        case .convertible: return 0.30 + 0.47
        case .buggy: return 0.36 + 0.48
        default: return 0.70
        }
    }
}

/// M31 catalog: the 204 M29 shots and 1 M30 punch shot stay unchanged, the
/// 15 M30 UI shots stay untouched, and 7 new M31 vehicle close-ups bring the
/// archive to 227 pictures.
enum M31SnapshotCatalog {
    static let width = 1280
    static let height = 720
    static let width3D = M30SnapshotCatalog.width3D
    static let height3D = M30SnapshotCatalog.height3D
    static let inherited3DCount = M30SnapshotCatalog.shots.count
    static let inheritedUICount = M30SnapshotCatalog.uiShots.count
    static let extra3DCount = 7
    static let totalCount = inherited3DCount + inheritedUICount + extra3DCount
    static let expectedShotCount = 227
    static let groups: [String] = M30SnapshotCatalog.groups + ["m31CloseUp"]
    static let firstM31Index = inherited3DCount + inheritedUICount

    static let m31ShotIDs: [String] = [
        "m31_220_wheelCloseUp",
        "m31_221_damagedFrontThreeQuarter",
        "m31_222_damagedRearThreeQuarter",
        "m31_223_roofDent",
        "m31_224_suvRear",
        "m31_225_suvSide",
        "m31_226_coupeSide"
    ]

    static let extra3DShots: [M24SnapshotShot] = buildExtra3DShots()
    static let shots: [M24SnapshotShot] = M30SnapshotCatalog.shots + extra3DShots
    static let uiShots: [M30UIShot] = M30SnapshotCatalog.uiShots
    static let shotCount = totalCount

    static func allImageIDs() -> [String] {
        shots.map { $0.id } + uiShots.map { $0.id }
    }

    static func allIDsAreUnique() -> Bool {
        let ids = allImageIDs()
        return Set(ids).count == ids.count
    }

    static func m31Shots() -> [M24SnapshotShot] {
        shots.filter { $0.group == "m31CloseUp" }
    }

    static func shots(inGroup group: String) -> [M24SnapshotShot] {
        shots.filter { $0.group == group }
    }

    static func shot(at index: Int) -> M24SnapshotShot? {
        guard index >= 0, index < shots.count else { return nil }
        return shots[index]
    }

    static func shotIndex(forID id: String) -> Int? {
        shots.firstIndex { $0.id == id }
    }

    private static func makeShot(
        index: Int,
        name: String,
        focus: String,
        midday: Float,
        camera: SIMD3<Float>,
        target: SIMD3<Float>,
        fov: Float,
        cars: [M24HeroCar]
    ) -> M24SnapshotShot {
        let night = DayNightCycle.nightFactor(atTime: midday)
        let elevation = DayNightCycle.sunElevation(atTime: midday)
        return M24SnapshotShot(
            index: index, id: String(format: "m31_%03d_%@", index, name),
            group: "m31CloseUp", district: "m31CloseUp", focus: focus,
            timeOfDay: midday, nightFactor: night, sunElevation: elevation,
            rain: 0.0, camera: camera, target: target, fovDegrees: fov,
            quality: "high", debugView: 0, cars: cars, peds: [], props: []
        )
    }

    private static func buildExtra3DShots() -> [M24SnapshotShot] {
        let midday = M29SnapshotCatalog.timesOfDay[2]
        let y: Float = 0.16
        let baseX: Float = -30.0
        let baseZ: Float = -472.0
        let coupe = M24HeroCar(x: baseX, z: baseZ, y: y, yaw: 0.0, kind: CarKind.coupe.rawValue)
        let sedan = M24HeroCar(x: baseX, z: baseZ, y: y, yaw: 0.0, kind: CarKind.sedan.rawValue)
        let suv = M24HeroCar(x: baseX, z: baseZ, y: y, yaw: 0.0, kind: CarKind.suv.rawValue)
        let damagedFront = M24HeroCar(
            x: baseX, z: baseZ, y: y, yaw: 0.0, kind: CarKind.coupe.rawValue,
            damage: 0.80, front: 0.88, rear: 0.08, left: 0.22, right: 0.18, roof: 0.08
        )
        let damagedRear = M24HeroCar(
            x: baseX, z: baseZ, y: y, yaw: 0.0, kind: CarKind.sedan.rawValue,
            damage: 0.78, front: 0.08, rear: 0.90, left: 0.30, right: 0.24, roof: 0.12
        )
        let damagedRoof = M24HeroCar(
            x: baseX, z: baseZ, y: y, yaw: 0.0, kind: CarKind.suv.rawValue,
            damage: 0.62, front: 0.06, rear: 0.06, left: 0.06, right: 0.05, roof: 0.95
        )
        var out: [M24SnapshotShot] = []
        var index = firstM31Index
        out.append(makeShot(
            index: index, name: "wheelCloseUp", focus: "wheelCloseUp", midday: midday,
            camera: SIMD3<Float>(baseX + 2.35, 0.58, baseZ + 2.20),
            target: SIMD3<Float>(baseX + 0.72, 0.35, baseZ + 1.28),
            fov: 24.0, cars: [coupe]
        )); index += 1
        out.append(makeShot(
            index: index, name: "damagedFrontThreeQuarter", focus: "damagedFrontThreeQuarter", midday: midday,
            camera: SIMD3<Float>(baseX - 2.7, 1.45, baseZ + 4.5),
            target: SIMD3<Float>(baseX, 0.75, baseZ + 0.7),
            fov: 35.0, cars: [damagedFront]
        )); index += 1
        out.append(makeShot(
            index: index, name: "damagedRearThreeQuarter", focus: "damagedRearThreeQuarter", midday: midday,
            camera: SIMD3<Float>(baseX + 2.7, 1.42, baseZ - 4.6),
            target: SIMD3<Float>(baseX, 0.74, baseZ - 0.8),
            fov: 35.0, cars: [damagedRear]
        )); index += 1
        out.append(makeShot(
            index: index, name: "roofDent", focus: "roofDent", midday: midday,
            camera: SIMD3<Float>(baseX + 2.55, 3.15, baseZ + 2.65),
            target: SIMD3<Float>(baseX, 1.25, baseZ - 0.10),
            fov: 35.0, cars: [damagedRoof]
        )); index += 1
        out.append(makeShot(
            index: index, name: "suvRear", focus: "suvRear", midday: midday,
            camera: SIMD3<Float>(baseX + 2.35, 1.42, baseZ - 4.6),
            target: SIMD3<Float>(baseX, 0.98, baseZ - 0.1),
            fov: 35.0, cars: [suv]
        )); index += 1
        out.append(makeShot(
            index: index, name: "suvSide", focus: "suvSide", midday: midday,
            camera: SIMD3<Float>(baseX + 6.1, 1.05, baseZ + 0.15),
            target: SIMD3<Float>(baseX, 0.92, baseZ),
            fov: 31.0, cars: [suv]
        )); index += 1
        out.append(makeShot(
            index: index, name: "coupeSide", focus: "coupeSide", midday: midday,
            camera: SIMD3<Float>(baseX + 5.6, 1.00, baseZ + 0.20),
            target: SIMD3<Float>(baseX, 0.68, baseZ),
            fov: 33.0, cars: [coupe]
        )); index += 1
        return out
    }
}

// MARK: - M31 changelog rules

enum M31ChangelogRules {
    static let requiredVersions: [String] = [
        "1.21.0", "1.20.0", "1.19.0", "1.18.0", "1.17.0", "1.16.0", "1.15.0", "1.14.0",
        "1.13.0", "1.12.0", "1.11.0", "1.10.0", "1.9.0", "1.8.0", "1.7.0",
        "1.6.0", "1.5.0", "1.4.0", "1.3.0", "1.2.0", "1.1.0", "1.0.0"
    ]
    static let requiredSections: [String] = ["### Added", "### Changed", "### Fixed", "### CI run"]
    static let requiredBuildToken = "build 33"
    static let requiredVersionHeading = "## [1.21.0]"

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

    static func hasFullBuildLog(in text: String) -> Bool {
        guard let block = currentBlock(in: text) else { return false }
        return block.contains("### Build log v1.21.0")
    }

    static func isValid(_ text: String) -> Bool {
        missingVersions(in: text).isEmpty
            && missingSections(in: text).isEmpty
            && hasBuildToken(in: text)
            && hasDatedCIRun(in: text)
            && hasFullBuildLog(in: text)
    }
}
