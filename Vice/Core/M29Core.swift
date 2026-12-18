import Foundation
import simd

// M29: v1.19.0 (build 31). Wanted/police refresh, HUD redesign, pause menu,
// punch hits on people and cars, five-zone car damage and rebuilt car meshes.

enum M29Version {
    static let marketing = "1.19.0"
    static let build = 31
    static let label = "VICE 1.19.0 · M29"
    static let settingsLabel = "VICE 1.19.0 · BUILD 31"
    static let tag = "v1.19.0"
    static let ipaName = "Vice_v1.19.0.ipa"
    static let screenshotsName = "Vice_v1.19.0_screenshots.zip"
    static let displayName = "Vice 1.19.0 (31)"
    static let assetFolder = "M29Assets"
}

enum M29ReleaseRules {
    static let expectedBundleID = "com.tyty97299.vice"
    static let expectedMarketing = M29Version.marketing
    static let expectedBuild = String(M29Version.build)
    static let expectedIPAName = M29Version.ipaName
    static let expectedScreenshotsName = M29Version.screenshotsName
    static let minimumIPABytes = 100_000
    static let maximumIPABytes = 160 * 1024 * 1024
    static let minimumScreenshotZipBytes = 1_000_000
    static let maximumScreenshotZipBytes = 340 * 1024 * 1024
    static let expectedShotCount = M29SnapshotCatalog.expectedShotCount
    static let expectedAssetCount = 39
}

// MARK: - Wanted rules

/// M29 wanted rules: a real crime raises the wanted level at once, up to six
/// stars. M15 heat rules stay in place for the older tests and slow decay.
enum M29WantedRules {
    static let maxStars = 6
    static let starCooldown: Float = 0.45

    static func starGain(for crime: M15WantedCrime) -> Int {
        switch crime {
        case .hitCar: return 1
        case .hitPedestrian: return 1
        case .damageProperty: return 1
        case .stealCar: return 1
        case .civilianPunch: return 1
        case .copPunch: return 2
        case .civilianKill: return 2
        case .copKill: return 3
        case .robbery: return 2
        case .bountyCall: return 1
        }
    }

    static func cooldown(for crime: M15WantedCrime) -> Float {
        switch crime {
        case .hitCar, .hitPedestrian, .damageProperty: return 0.60
        case .civilianPunch: return 0.35
        case .copPunch: return 0.50
        case .civilianKill, .copKill: return 0.80
        case .stealCar: return 1.20
        case .robbery: return 1.20
        case .bountyCall: return 1.00
        }
    }

    static func raisedStars(current: Int, crime: M15WantedCrime) -> Int {
        let now = min(max(current, 0), maxStars)
        return min(maxStars, now + max(starGain(for: crime), 1))
    }

    static func heatFloor(forStars stars: Int) -> Float {
        let s = min(max(stars, 0), maxStars)
        return M15WantedRules.threshold(forStars: s)
    }

    static func shouldSpawnUnits(stars: Int) -> Bool {
        min(max(stars, 0), maxStars) > 0
    }
}

// MARK: - Five-zone damage

/// The five zones shown on the bottom-right car diagram. The values come from
/// the same VehicleDamageState that drives the visible damage on the car.
struct M29DamageZones: Equatable {
    var front: Float
    var rear: Float
    var left: Float
    var right: Float
    var roof: Float

    init(front: Float = 0, rear: Float = 0, left: Float = 0, right: Float = 0, roof: Float = 0) {
        self.front = M29DamageZones.clamp(front)
        self.rear = M29DamageZones.clamp(rear)
        self.left = M29DamageZones.clamp(left)
        self.right = M29DamageZones.clamp(right)
        self.roof = M29DamageZones.clamp(roof)
    }

    init(state: VehicleDamageState) {
        self.init(
            front: max(state.front, state.damage * 0.35),
            rear: max(state.rear, state.damage * 0.30),
            left: max(state.left, state.side),
            right: max(state.right, state.side),
            roof: state.roof
        )
    }

    static func clamp(_ value: Float) -> Float {
        guard value.isFinite else { return 0.0 }
        return min(max(value, 0.0), 1.0)
    }

    var all: [Float] { [front, rear, left, right, roof] }

    var worst: Float { all.max() ?? 0.0 }

    var damagedZoneCount: Int { all.filter { $0 >= 0.08 }.count }

    func zoneValue(_ index: Int) -> Float {
        switch index {
        case 0: return front
        case 1: return rear
        case 2: return left
        case 3: return right
        default: return roof
        }
    }

    static let zoneNames: [String] = ["FRONT", "REAR", "LEFT", "RIGHT", "ROOF"]
}

// MARK: - HUD layout tokens

/// Shared HUD layout tokens for the UIKit views and the CoreGraphics snapshot
/// renderer. All values are points at 1x; the PNG art is @3x.
enum M29HUDLayout {
    static let edge: Float = 12
    static let topInset: Float = 8
    static let wantedWidth: Float = 214
    static let wantedHeight: Float = 58
    static let pauseSize: Float = 44
    static let pauseTop: Float = 6
    static let weaponWidth: Float = 150
    static let weaponHeight: Float = 34
    static let weaponGap: Float = 6
    static let minimapSize: Float = 100
    static let minimapTop: Float = 54
    static let cashWidth: Float = 170
    static let cashHeight: Float = 42
    static let healthWidth: Float = 150
    static let healthHeight: Float = 42
    static let healthBottomLift: Float = 150
    static let vehicleWidth: Float = 188
    static let vehicleHeight: Float = 100
    static let vehicleBottomLift: Float = 110
    static let vehicleTrailing: Float = 12
    static let phoneButtonRemoved = true
    static let graphicsButtonRemoved = true
    static let centerHealthPanelRemoved = true
    static let topCarPillRemoved = true
    static let topGetInBannerRemoved = true

    struct Rect: Equatable {
        let x: Float
        let y: Float
        let w: Float
        let h: Float
        var maxX: Float { x + w }
        var maxY: Float { y + h }
        func intersects(_ other: Rect) -> Bool {
            x < other.maxX && maxX > other.x && y < other.maxY && maxY > other.y
        }
    }

    /// Layout for an 844 x 390 point landscape phone with a 21 pt bottom
    /// safe area. Used by tests to prove the main HUD blocks do not overlap.
    static func phoneRects(safeTop: Float = 0, safeBottom: Float = 21) -> [String: Rect] {
        let w: Float = 844
        let h: Float = 390
        let wanted = Rect(x: edge, y: safeTop + topInset, w: wantedWidth, h: wantedHeight)
        let pause = Rect(x: (w - pauseSize) * 0.5, y: safeTop + pauseTop, w: pauseSize, h: pauseSize)
        let weapon = Rect(x: edge, y: wanted.maxY + weaponGap, w: weaponWidth, h: weaponHeight)
        let minimap = Rect(x: w - edge - minimapSize, y: safeTop + minimapTop, w: minimapSize, h: minimapSize)
        let cash = Rect(x: w - edge - cashWidth, y: safeTop + topInset, w: cashWidth, h: cashHeight)
        let health = Rect(x: edge, y: h - safeBottom - healthBottomLift - healthHeight, w: healthWidth, h: healthHeight)
        let vehicle = Rect(x: w - vehicleTrailing - vehicleWidth, y: h - safeBottom - vehicleBottomLift - vehicleHeight, w: vehicleWidth, h: vehicleHeight)
        return [
            "wanted": wanted, "pause": pause, "weapon": weapon,
            "minimap": minimap, "cash": cash, "health": health, "vehicle": vehicle
        ]
    }

    static func mainBlocksDoNotOverlap(safeTop: Float = 0, safeBottom: Float = 21) -> Bool {
        let rects = phoneRects(safeTop: safeTop, safeBottom: safeBottom)
        let keys = ["wanted", "pause", "weapon", "minimap", "cash", "health", "vehicle"]
        for i in 0..<keys.count {
            for j in (i + 1)..<keys.count {
                guard let a = rects[keys[i]], let b = rects[keys[j]] else { continue }
                if a.intersects(b) { return false }
            }
        }
        return true
    }

    static func healthIsBottomLeft(screenWidth: Float = 844, screenHeight: Float = 390, safeBottom: Float = 21) -> Bool {
        let rects = phoneRects(safeBottom: safeBottom)
        guard let health = rects["health"], let vehicle = rects["vehicle"] else { return false }
        return health.x < screenWidth * 0.5 && health.maxY > screenHeight * 0.5
            && vehicle.x > screenWidth * 0.5 && vehicle.maxY > screenHeight * 0.5
    }
}

// MARK: - Pause menu state

enum M29PauseState: String, CaseIterable, Equatable {
    case closed
    case menu
    case settings
    case mainMenu
}

enum M29PauseRules {
    static func isPaused(_ state: M29PauseState) -> Bool { state != .closed }

    static func openPause() -> M29PauseState { .menu }

    static func resume() -> M29PauseState { .closed }

    static func openSettings(from state: M29PauseState) -> M29PauseState {
        state == .closed ? .closed : .settings
    }

    static func back(from state: M29PauseState) -> M29PauseState {
        switch state {
        case .settings: return .menu
        case .mainMenu: return .closed
        case .menu, .closed: return .closed
        }
    }

    static func openMainMenu(from state: M29PauseState) -> M29PauseState {
        state == .closed ? .closed : .mainMenu
    }

    static func continueGame() -> M29PauseState { .closed }

    static let menuItems: [String] = ["RESUME", "SETTINGS", "MAIN MENU"]
    static let settingsSections: [String] = ["GRAPHICS QUALITY", "AUDIO", "CONTROLS"]
    static let mainMenuItems: [String] = ["CONTINUE", "SETTINGS"]
}

// MARK: - M29 snapshot catalog

/// M29 catalog: 204 shots. The first 174 M28 shots keep their definitions
/// under m29_ ids, then 18 HUD/menu states and 12 car/damage/pursuit close-ups.
enum M29SnapshotCatalog {
    static let width = 1280
    static let height = 720
    static let gridDistrictCount = M28SnapshotCatalog.gridDistrictCount
    static let gridTimeCount = M28SnapshotCatalog.gridTimeCount
    static let gridCount = M28SnapshotCatalog.gridCount
    static let materialCloseUpCount = M28SnapshotCatalog.materialCloseUpCount
    static let debugViewCount = M28SnapshotCatalog.debugViewCount
    static let qualityPairCount = M28SnapshotCatalog.qualityPairCount
    static let qualityPairShotCount = M28SnapshotCatalog.qualityPairShotCount
    static let collisionCount = M28SnapshotCatalog.collisionCount
    static let closeUpCount = M28SnapshotCatalog.closeUpCount
    static let m25CloseUpCount = M28SnapshotCatalog.m25CloseUpCount
    static let m26CloseUpCount = M28SnapshotCatalog.m26CloseUpCount
    static let m27CloseUpCount = M28SnapshotCatalog.m27CloseUpCount
    static let m27QualityPairCount = M28SnapshotCatalog.m27QualityPairCount
    static let m28CloseUpCount = M28SnapshotCatalog.m28CloseUpCount
    static let m29HUDCount = 18
    static let m29CloseUpCount = 12
    static let totalCount = M28SnapshotCatalog.totalCount + m29HUDCount + m29CloseUpCount
    static let expectedShotCount = 204
    static let groups: [String] = M28SnapshotCatalog.groups + ["m29HUD", "m29CloseUp"]

    static let m29HUDNames: [String] = [
        "hudOnFoot", "hudInCar", "hudWanted1", "hudWanted3", "hudWanted6",
        "hudLowHealth", "hudDamageFront", "hudDamageRear", "hudDamageLeft",
        "hudDamageRight", "hudDamageRoof", "hudDamageAll", "hudPause",
        "hudPauseSettings", "hudMainMenu", "hudPunchHit",
        "hudPoliceChaseDay", "hudPoliceChaseNight"
    ]
    static let m29CloseUpNames: [String] = [
        "carSedanFront", "carCoupeSide", "carSUVThreeQuarter", "carWheel",
        "carGlassGrille", "damagedCarFront", "damagedCarRear", "damagedCarRoof",
        "punchHit", "policeChaseDay", "policeChaseNight", "suvRear"
    ]

    static let timesOfDay = M28SnapshotCatalog.timesOfDay
    static let timeNames = M28SnapshotCatalog.timeNames
    static let rainAmounts = M28SnapshotCatalog.rainAmounts
    static let focusNames = M28SnapshotCatalog.focusNames
    static let materialNames = M28SnapshotCatalog.materialNames
    static let debugNames = M28SnapshotCatalog.debugNames
    static let pairNames = M28SnapshotCatalog.pairNames
    static let collisionNames = M28SnapshotCatalog.collisionNames
    static let closeUpNames = M28SnapshotCatalog.closeUpNames
    static let m25CloseUpNames = M28SnapshotCatalog.m25CloseUpNames
    static let m26CloseUpNames = M28SnapshotCatalog.m26CloseUpNames
    static let m27CloseUpNames = M28SnapshotCatalog.m27CloseUpNames
    static let m27PairNames = M28SnapshotCatalog.m27PairNames
    static let m28CloseUpNames = M28SnapshotCatalog.m28CloseUpNames
    static let pedTints = M28SnapshotCatalog.pedTints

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

    static func shotIDs() -> [String] { shots.map { $0.id } }

    static func shotIDsAreUnique() -> Bool { Set(shotIDs()).count == shots.count }

    static func fileName(for shot: M24SnapshotShot) -> String { "\(shot.id).png" }

    static func qualityPairShots() -> [(low: M24SnapshotShot, high: M24SnapshotShot)] {
        var pairs: [(low: M24SnapshotShot, high: M24SnapshotShot)] = []
        for name in pairNames {
            guard let low = shots.first(where: { $0.group == "qualityPair" && $0.quality == "low" && $0.district == name }),
                  let high = shots.first(where: { $0.group == "qualityPair" && $0.quality == "high" && $0.district == name }) else { continue }
            pairs.append((low, high))
        }
        return pairs
    }

    static func m29HUDShots() -> [M24SnapshotShot] { shots(inGroup: "m29HUD") }
    static func m29CloseUpShots() -> [M24SnapshotShot] { shots(inGroup: "m29CloseUp") }

    private static func makeShot(
        index: Int,
        name: String,
        group: String,
        district: String,
        focus: String,
        timeOfDay: Float,
        rain: Float = 0.0,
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
        let id = String(format: "m29_%03d_%@", index, name)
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
        // First 174: exact M28 definitions with m29_ ids.
        for shot in M28SnapshotCatalog.shots {
            var id = shot.id
            if id.hasPrefix("m28_") {
                id = "m29_" + id.dropFirst(4)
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
        let night = timesOfDay[7]
        let tints = pedTints
        var index = out.count

        // 18 HUD and menu states. The 3D base is a street view; the harness
        // composites the shared CoreGraphics HUD on top.
        let baseCamera = SIMD3<Float>(-30.0, 2.2, -466.0)
        let baseTarget = SIMD3<Float>(-30.0, 1.0, -474.0)
        for name in m29HUDNames {
            let isNight = name == "hudPoliceChaseNight" || name == "hudWanted6"
            out.append(makeShot(
                index: index, name: name, group: "m29HUD", district: "m29HUD", focus: name,
                timeOfDay: isNight ? night : midday, rain: 0.0,
                camera: baseCamera, target: baseTarget, fov: 58.0
            ))
            index += 1
        }

        // 12 car, damage, punch and police close-ups.
        let y: Float = 0.16
        let baseX: Float = -30.0
        let baseZ: Float = -472.0
        let coupe = M24HeroCar(x: baseX, z: baseZ, y: y, yaw: 0.0, kind: CarKind.coupe.rawValue)
        let sedan = M24HeroCar(x: baseX, z: baseZ, y: y, yaw: 0.0, kind: CarKind.sedan.rawValue)
        let suv = M24HeroCar(x: baseX, z: baseZ, y: y, yaw: 0.0, kind: CarKind.suv.rawValue)
        let police = M24HeroCar(x: baseX + 2.6, z: baseZ - 1.2, y: y, yaw: 0.35, kind: CarKind.police.rawValue)
        let police2 = M24HeroCar(x: baseX - 2.8, z: baseZ - 2.0, y: y, yaw: -0.30, kind: CarKind.police.rawValue)
        let damagedFront = M24HeroCar(x: baseX, z: baseZ, y: y, yaw: 0.0, kind: CarKind.coupe.rawValue,
                                      damage: 0.72, front: 0.85, rear: 0.10, left: 0.20, right: 0.15, roof: 0.10)
        let damagedRear = M24HeroCar(x: baseX, z: baseZ, y: y, yaw: 0.0, kind: CarKind.sedan.rawValue,
                                     damage: 0.68, front: 0.12, rear: 0.86, left: 0.22, right: 0.18, roof: 0.12)
        let damagedRoof = M24HeroCar(x: baseX, z: baseZ, y: y, yaw: 0.0, kind: CarKind.suv.rawValue,
                                     damage: 0.78, front: 0.25, rear: 0.20, left: 0.30, right: 0.28, roof: 0.90)
        let hitPed = M24HeroPed(x: baseX, z: baseZ + 0.9, y: y, yaw: Float.pi, style: 0, tint: tints[0])

        out.append(makeShot(index: index, name: "m29Close_carSedanFront", group: "m29CloseUp", district: "m29CloseUp", focus: "carSedanFront", timeOfDay: midday, camera: SIMD3<Float>(baseX + 1.4, 1.25, baseZ + 5.2), target: SIMD3<Float>(baseX, 0.72, baseZ), fov: 38.0, cars: [sedan])); index += 1
        out.append(makeShot(index: index, name: "m29Close_carCoupeSide", group: "m29CloseUp", district: "m29CloseUp", focus: "carCoupeSide", timeOfDay: midday, camera: SIMD3<Float>(baseX + 5.4, 1.15, baseZ + 0.4), target: SIMD3<Float>(baseX, 0.70, baseZ), fov: 38.0, cars: [coupe])); index += 1
        out.append(makeShot(index: index, name: "m29Close_carSUVThreeQuarter", group: "m29CloseUp", district: "m29CloseUp", focus: "carSUVThreeQuarter", timeOfDay: midday, camera: SIMD3<Float>(baseX + 4.0, 1.55, baseZ + 4.6), target: SIMD3<Float>(baseX, 0.95, baseZ), fov: 40.0, cars: [suv])); index += 1
        out.append(makeShot(index: index, name: "m29Close_carWheel", group: "m29CloseUp", district: "m29CloseUp", focus: "carWheel", timeOfDay: midday, camera: SIMD3<Float>(baseX + 2.4, 0.62, baseZ + 2.0), target: SIMD3<Float>(baseX + 0.85, 0.36, baseZ + 1.35), fov: 34.0, cars: [coupe])); index += 1
        out.append(makeShot(index: index, name: "m29Close_carGlassGrille", group: "m29CloseUp", district: "m29CloseUp", focus: "carGlassGrille", timeOfDay: midday, camera: SIMD3<Float>(baseX + 1.1, 1.15, baseZ + 4.0), target: SIMD3<Float>(baseX, 0.82, baseZ + 1.2), fov: 36.0, cars: [sedan])); index += 1
        out.append(makeShot(index: index, name: "m29Close_damagedCarFront", group: "m29CloseUp", district: "m29CloseUp", focus: "damagedCarFront", timeOfDay: midday, camera: SIMD3<Float>(baseX + 1.6, 1.20, baseZ + 5.0), target: SIMD3<Float>(baseX, 0.70, baseZ), fov: 38.0, cars: [damagedFront])); index += 1
        out.append(makeShot(index: index, name: "m29Close_damagedCarRear", group: "m29CloseUp", district: "m29CloseUp", focus: "damagedCarRear", timeOfDay: midday, camera: SIMD3<Float>(baseX - 1.5, 1.20, baseZ - 5.0), target: SIMD3<Float>(baseX, 0.70, baseZ), fov: 38.0, cars: [damagedRear])); index += 1
        out.append(makeShot(index: index, name: "m29Close_damagedCarRoof", group: "m29CloseUp", district: "m29CloseUp", focus: "damagedCarRoof", timeOfDay: midday, camera: SIMD3<Float>(baseX + 3.2, 3.0, baseZ + 3.6), target: SIMD3<Float>(baseX, 1.0, baseZ), fov: 40.0, cars: [damagedRoof])); index += 1
        out.append(makeShot(index: index, name: "m29Close_punchHit", group: "m29CloseUp", district: "m29CloseUp", focus: "punchHit", timeOfDay: midday, camera: SIMD3<Float>(baseX + 1.8, 1.55, baseZ + 3.4), target: SIMD3<Float>(baseX, 1.05, baseZ + 0.9), fov: 42.0, cars: [coupe], peds: [hitPed])); index += 1
        out.append(makeShot(index: index, name: "m29Close_policeChaseDay", group: "m29CloseUp", district: "m29CloseUp", focus: "policeChaseDay", timeOfDay: midday, camera: SIMD3<Float>(baseX + 4.6, 2.3, baseZ + 6.0), target: SIMD3<Float>(baseX + 0.6, 0.9, baseZ - 0.8), fov: 48.0, cars: [coupe, police, police2])); index += 1
        out.append(makeShot(index: index, name: "m29Close_policeChaseNight", group: "m29CloseUp", district: "m29CloseUp", focus: "policeChaseNight", timeOfDay: night, camera: SIMD3<Float>(baseX + 4.6, 2.3, baseZ + 6.0), target: SIMD3<Float>(baseX + 0.6, 0.9, baseZ - 0.8), fov: 48.0, cars: [coupe, police, police2])); index += 1
        out.append(makeShot(index: index, name: "m29Close_suvRear", group: "m29CloseUp", district: "m29CloseUp", focus: "suvRear", timeOfDay: midday, camera: SIMD3<Float>(baseX - 2.2, 1.65, baseZ - 5.2), target: SIMD3<Float>(baseX, 0.95, baseZ), fov: 40.0, cars: [suv])); index += 1
        return out
    }
}

// MARK: - M29 changelog rules

enum M29ChangelogRules {
    static let requiredVersions: [String] = [
        "1.19.0", "1.18.0", "1.17.0", "1.16.0", "1.15.0", "1.14.0", "1.13.0", "1.12.0", "1.11.0", "1.10.0", "1.9.0", "1.8.0",
        "1.7.0", "1.6.0", "1.5.0", "1.4.0", "1.3.0", "1.2.0", "1.1.0", "1.0.0"
    ]
    static let requiredSections: [String] = ["### Added", "### Changed", "### Fixed", "### CI run"]
    static let requiredBuildToken = "build 31"
    static let requiredVersionHeading = "## [1.19.0]"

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
