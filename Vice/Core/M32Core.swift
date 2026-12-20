import Foundation
import simd

// M32: v1.22.0 (build 34). Car body shape pass. Rounded shoulders and fenders,
// curved roofs with tumblehome, flush glass and pillars, real door seams and
// handles, wrap-around rear lamps, shaped bumpers, tucked wheels and smooth
// concave dents. All 227 earlier shots stay under their existing ids, cameras
// and scenarios; 3 new M32 close-ups bring the screenshots archive to 230.

enum M32Version {
    static let marketing = "1.22.0"
    static let build = 34
    static let label = "VICE 1.22.0 · M32"
    static let settingsLabel = "VICE 1.22.0 · BUILD 34"
    static let tag = "v1.22.0"
    static let ipaName = "Vice_v1.22.0.ipa"
    static let screenshotsName = "Vice_v1.22.0_screenshots.zip"
    static let displayName = "Vice 1.22.0 (34)"
    static let assetFolder = "M29Assets"
}

enum M32ReleaseRules {
    static let expectedBundleID = "com.tyty97299.vice"
    static let expectedMarketing = M32Version.marketing
    static let expectedBuild = String(M32Version.build)
    static let expectedIPAName = M32Version.ipaName
    static let expectedScreenshotsName = M32Version.screenshotsName
    static let minimumIPABytes = 100_000
    static let maximumIPABytes = 160 * 1024 * 1024
    static let minimumScreenshotZipBytes = 1_000_000
    static let maximumScreenshotZipBytes = 390 * 1024 * 1024
    static let expectedShotCount = M32SnapshotCatalog.expectedShotCount
    static let expectedAssetCount = 39
}

/// Shared M32 body shape and wheel fit rules. The app renderer, snapshot
/// harness, car meshes and self-test use these values together.
enum M32BodyCraft {
    /// Car side is set in from the collision width; matches M5's `hw`.
    static let bodyWidthFraction: Float = 0.86
    /// Tyres sit this far inboard of the M31 flush position, inside the flare.
    static let wheelTuck: Float = 0.030
    /// Rolled M32 arch flare reaches this far out from the body side.
    static let flareOuterOffset: Float = 0.030
    /// Roof half width is this fraction of the belt half width (tumblehome).
    static let tumblehomeRatio: Float = 0.80
    /// Side glass sits this far behind the pillar and roof skin.
    static let glassInset: Float = 0.010
    /// Roof crown height at the centre line.
    static let roofCrown: Float = 0.045
    /// Margin kept between the damaged bumper cover and the collision bound.
    static let damagedBumperReach: Float = 0.007
    /// Character line height as a fraction of the lower body height.
    static let characterLineFraction: Float = 0.60
    /// Shoulder roll-in starts at this fraction of the lower body height.
    static let shoulderStartFraction: Float = 0.66

    static func bodyHalfWidth(for def: CarDefinition) -> Float {
        def.halfWidth * bodyWidthFraction
    }

    static func wheelTrackX(def: CarDefinition, kind: CarKind) -> Float {
        if def.isMotorcycle { return 0.0 }
        return M31VehicleCraft.wheelTrackX(def: def, kind: kind) - wheelTuck
    }

    static func wheelOuterFaceX(def: CarDefinition, kind: CarKind) -> Float {
        if def.isMotorcycle { return 0.0 }
        return wheelTrackX(def: def, kind: kind)
            + M31VehicleCraft.wheelWidth(for: kind) * M31VehicleCraft.wheelOuterHalfWidth
    }

    static func flareOuterX(def: CarDefinition) -> Float {
        bodyHalfWidth(for: def) + flareOuterOffset
    }

    /// Half width of the M32 body side at a height and length station.
    /// The profile rounds the rocker and shoulder, adds a fender haunch over
    /// each axle and raises a subtle character crease at 60% body height.
    static func bodySideX(
        hw: Float,
        bottom: Float,
        lowerH: Float,
        y: Float,
        z: Float,
        axleZ: Float,
        wheelRadius: Float,
        endScale: Float = 1.0
    ) -> Float {
        let t = min(max((y - bottom) / max(lowerH, 0.01), 0.0), 1.0)
        var scale: Float = 1.0
        // Rounded rocker: tuck only the lower edge in.
        if t < 0.11 {
            let k = (0.11 - t) / 0.11
            // M36: deeper rocker tuck for a rounded lower body.
            scale -= 0.042 * k * k
        }
        // Rounded shoulder: roll the upper edge in toward the hood/trunk.
        if t > shoulderStartFraction {
            let k = (t - shoulderStartFraction) / max(1.0 - shoulderStartFraction, 0.01)
            // M36: deeper shoulder roll-in so bodies read rounded.
            scale -= 0.150 * k * k
        }
        // Gentle barrel through the mid body.
        let barrel = (t - 0.42) / 0.42
        scale -= 0.022 * barrel * barrel
        // Character crease: a small raised ridge at 60% body height.
        let crease = (t - characterLineFraction) / 0.045
        scale += 0.012 * expf(-crease * crease)
        // Wheel opening: the body shell is solid, so recess it behind the
        // tyre inside the arch circle (the tyre and dark arch band stay in
        // front) and let the painted flare lip rise outside the tyre.
        let dzAxle = abs(abs(z) - axleZ)
        let dyAxle = y - wheelRadius
        let wheelD = sqrtf(dzAxle * dzAxle + dyAxle * dyAxle)
        let inOpening = 1.0 - smoothstep(wheelRadius * 1.02, wheelRadius * 1.115, wheelD)
        // Fender haunch above and around each wheel, outside the opening.
        let dz = dzAxle / max(wheelRadius * 1.65, 0.10)
        let fender = max(0.0, 1.0 - dz * dz)
        let lowerWeight = smoothstep(0.18, 0.68, t)
        // M36: fuller fender haunch over each wheel.
        scale += 0.068 * fender * lowerWeight * (1.0 - inOpening)
        scale -= 0.034 * inOpening
        return hw * max(scale, 0.72) * endScale
    }

    static func smoothstep(_ a: Float, _ b: Float, _ x: Float) -> Float {
        let t = min(max((x - a) / max(b - a, 0.0001), 0.0), 1.0)
        return t * t * (3.0 - 2.0 * t)
    }

    /// Full-deck roof height for damage placement.
    static func roofPanelY(for kind: CarKind, def: CarDefinition) -> Float {
        switch kind {
        case .coupe:
            return (0.29 + 0.50 * 0.96) + 0.39 + 0.038
        case .muscle:
            return (0.29 + 0.53 * 0.96) + 0.39 + 0.038
        case .sedan, .taxi, .police:
            return (0.31 + 0.55 * 0.96) + 0.50 + 0.038
        case .suv:
            return (0.30 + 0.70 * 0.96) + 0.56 + 0.038
        case .pickup:
            return (0.37 + 0.67 * 0.96) + 0.55 + 0.055
        default:
            return def.bodyHeight - 0.01
        }
    }

    static func hoodY(for kind: CarKind) -> Float {
        M31VehicleCraft.hoodY(for: kind)
    }

    static func bodyBottom(for kind: CarKind) -> Float {
        switch kind {
        case .coupe, .muscle: return 0.29
        case .sedan, .taxi, .police: return 0.31
        case .pickup: return 0.37
        case .convertible: return 0.30
        case .van: return 0.34
        case .suv: return 0.30
        case .buggy: return 0.36
        default: return 0.30
        }
    }

    static func bodyLowerH(for kind: CarKind) -> Float {
        switch kind {
        case .coupe: return 0.50
        case .sedan, .taxi, .police: return 0.55
        case .pickup: return 0.67
        case .convertible: return 0.47
        case .muscle: return 0.53
        case .van: return 0.72
        case .suv: return 0.70
        case .buggy: return 0.48
        default: return 0.40
        }
    }

    static func bodySideX(
        kind: CarKind,
        def: CarDefinition,
        y: Float,
        z: Float,
        axleZ: Float,
        endScale: Float = 1.0
    ) -> Float {
        bodySideX(
            hw: bodyHalfWidth(for: def), bottom: bodyBottom(for: kind),
            lowerH: bodyLowerH(for: kind), y: y, z: z,
            axleZ: axleZ, wheelRadius: def.wheelRadius, endScale: endScale
        )
    }

    /// True when the tyre outer face sits inside the M32 flare lip.
    static func wheelTuckedInsideFlare(def: CarDefinition, kind: CarKind) -> Bool {
        let outer = wheelOuterFaceX(def: def, kind: kind)
        let hw = bodyHalfWidth(for: def)
        return outer <= hw - 0.004 && outer >= hw - 0.020
            && outer <= flareOuterX(def: def) - 0.028
    }

    /// Full-lock and compression check. The wheel and body share the body
    /// transform, so suspension compression keeps the same radial gap. At
    /// full lock the projected wheel footprint still fits inside the arch
    /// opening and the tyre crown stays clear of the flare.
    static func wheelClearsArch(def: CarDefinition, kind: CarKind) -> Bool {
        let R = def.wheelRadius
        let tyreR = R * M31VehicleCraft.tyreRadiusScale
        let band = R * M31VehicleCraft.archBandInnerScale
        let flare = R * M31VehicleCraft.archFlareInnerScale
        let steer = min(def.maxSteerAngle, M16CarEffects.maxSteerAngle)
        let halfW = M31VehicleCraft.wheelWidth(for: kind) * 0.5
        let projectedSide = tyreR * cosf(steer) + halfW * sinf(steer)
        let archCut = R * M31VehicleCraft.archCutScale
        // Wheel and body move together under bodyTransform, so suspension
        // compression keeps the same radial gap to the arch and flare.
        return tyreR < band && tyreR < flare
            && projectedSide < archCut
            && def.suspensionTravel > 0.0
            && archBandClearance(def: def) > 0.005
            && archFlareClearance(def: def) > 0.015
    }

    static func archBandClearance(def: CarDefinition) -> Float {
        M31VehicleCraft.archBandClearance(def: def)
    }

    static func archFlareClearance(def: CarDefinition) -> Float {
        M31VehicleCraft.archFlareClearance(def: def)
    }

    /// Z offset of the damaged bumper centre. The prototype's front face
    /// reaches 0.094 local Z (bent plate); with scaleZ 0.86 and a 0.084 m
    /// inset the cover ends about 0.003 m inside the nose/tail collision
    /// bound (halfLength) and sits in front of the recessed factory bumper.
    static func damagedBumperCenterZ(def: CarDefinition, front: Bool) -> Float {
        let z = def.halfLength - 0.084
        return front ? z : -z
    }

    /// Height of the damaged bumper cover: clipped at factory bumper height
    /// above the rocker instead of hanging below the car as a low shelf.
    static func damagedBumperY(for kind: CarKind) -> Float {
        bodyBottom(for: kind) + 0.085
    }

    static func damagedBumperScaleX(def: CarDefinition) -> Float {
        def.halfWidth * 1.55
    }

    static let damagedBumperScaleY: Float = 0.95
    static let damagedBumperScaleZ: Float = 0.86
}

/// M32 catalog: all 227 M31 shots stay in order with the same ids, cameras and
/// car setup. Three new M32 close-ups join after m31_226 for 230 pictures.
enum M32SnapshotCatalog {
    static let width = 1280
    static let height = 720
    static let width3D = M30SnapshotCatalog.width3D
    static let height3D = M30SnapshotCatalog.height3D
    static let inherited3DCount = M31SnapshotCatalog.shots.count
    static let inheritedUICount = M31SnapshotCatalog.uiShots.count
    static let extra3DCount = 3
    static let totalCount = inherited3DCount + inheritedUICount + extra3DCount
    static let expectedShotCount = 230
    static let groups: [String] = M31SnapshotCatalog.groups + ["m32CloseUp"]
    static let firstM32Index = inherited3DCount + inheritedUICount

    static let m32ShotIDs: [String] = [
        "m32_227_damagedBumperCorner",
        "m32_228_rearLampCloseUp",
        "m32_229_bodySideShoulder"
    ]

    static let extra3DShots: [M24SnapshotShot] = buildExtra3DShots()
    static let shots: [M24SnapshotShot] = M31SnapshotCatalog.shots + extra3DShots
    static let uiShots: [M30UIShot] = M31SnapshotCatalog.uiShots
    static let shotCount = totalCount

    static func allImageIDs() -> [String] {
        shots.map { $0.id } + uiShots.map { $0.id }
    }

    static func allIDsAreUnique() -> Bool {
        let ids = allImageIDs()
        return Set(ids).count == ids.count
    }

    static func m32Shots() -> [M24SnapshotShot] {
        shots.filter { $0.group == "m32CloseUp" }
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
            index: index, id: String(format: "m32_%03d_%@", index, name),
            group: "m32CloseUp", district: "m32CloseUp", focus: focus,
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
        let damagedFront = M24HeroCar(
            x: baseX, z: baseZ, y: y, yaw: 0.0, kind: CarKind.coupe.rawValue,
            damage: 0.80, front: 0.88, rear: 0.08, left: 0.22, right: 0.18, roof: 0.08
        )
        var out: [M24SnapshotShot] = []
        var index = firstM32Index
        out.append(makeShot(
            index: index, name: "damagedBumperCorner", focus: "damagedBumperCorner", midday: midday,
            camera: SIMD3<Float>(baseX - 1.35, 0.72, baseZ + 3.15),
            target: SIMD3<Float>(baseX - 0.22, 0.50, baseZ + 2.00),
            fov: 29.0, cars: [damagedFront]
        )); index += 1
        out.append(makeShot(
            index: index, name: "rearLampCloseUp", focus: "rearLampCloseUp", midday: midday,
            camera: SIMD3<Float>(baseX + 1.55, 0.86, baseZ - 3.20),
            target: SIMD3<Float>(baseX + 0.42, 0.76, baseZ - 2.10),
            fov: 29.0, cars: [sedan]
        )); index += 1
        out.append(makeShot(
            index: index, name: "bodySideShoulder", focus: "bodySideShoulder", midday: midday,
            camera: SIMD3<Float>(baseX + 3.35, 1.02, baseZ + 0.75),
            target: SIMD3<Float>(baseX, 0.72, baseZ + 0.05),
            fov: 30.0, cars: [coupe]
        )); index += 1
        return out
    }
}

// MARK: - M32 changelog rules

enum M32ChangelogRules {
    static let requiredVersions: [String] = [
        "1.22.0", "1.21.0", "1.20.0", "1.19.0", "1.18.0", "1.17.0", "1.16.0", "1.15.0",
        "1.14.0", "1.13.0", "1.12.0", "1.11.0", "1.10.0", "1.9.0", "1.8.0", "1.7.0",
        "1.6.0", "1.5.0", "1.4.0", "1.3.0", "1.2.0", "1.1.0", "1.0.0"
    ]
    static let requiredSections: [String] = ["### Added", "### Changed", "### Fixed", "### CI run"]
    static let requiredBuildToken = "build 34"
    static let requiredVersionHeading = "## [1.22.0]"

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
        return block.contains("### Build log v1.22.0")
    }

    static func isValid(_ text: String) -> Bool {
        missingVersions(in: text).isEmpty
            && missingSections(in: text).isEmpty
            && hasBuildToken(in: text)
            && hasDatedCIRun(in: text)
            && hasFullBuildLog(in: text)
    }
}
