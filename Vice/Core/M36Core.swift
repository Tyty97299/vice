import Foundation
import simd

// M36: v1.26.0 (build 38). Cloud UI test on GitHub-hosted macOS runners,
// 500-10,000 evidence screenshots plus the 288 inherited offscreen shots and
// 12 new close-ups (300 total), and the visual fixes called out in the
// v1.26.0 brief: clean car glass, calm night paint, readable faces and hands,
// natural arm poses, clean damaged front ends, red/blue police light bars,
// articulated facades with broken window strips, rounder car bodies and
// calmer sidewalk concrete.

enum M36Version {
    static let marketing = "1.26.0"
    static let build = 38
    static let label = "v1.26.0 · build 38"
    static let settingsLabel = "v1.26.0 · 38"
    static let tag = "v1.26.0"
    static let ipaName = "Vice_v1.26.0.ipa"
    static let screenshotsName = "Vice_v1.26.0_screenshots.zip"
    static let displayName = "Vice v1.26.0"
    static let assetFolder = "M36Assets"
}

enum M36ReleaseRules {
    static let expectedBundleID = "com.tyty97299.vice"
    static let expectedMarketing = "1.26.0"
    static let expectedBuild = "38"
    static let expectedIPAName = "Vice_v1.26.0.ipa"
    static let expectedScreenshotsName = "Vice_v1.26.0_screenshots.zip"
    static let minimumIPABytes = 100_000
    static let maximumIPABytes = 160 * 1024 * 1024
    static let minimumScreenshotZipBytes = 1_000_000
    static let maximumScreenshotZipBytes = 900 * 1024 * 1024
    static let expectedShotCount = M36SnapshotCatalog.expectedShotCount
    static let expected3DShotCount = M36SnapshotCatalog.shots.count
    static let expectedUIShotCount = M36SnapshotCatalog.uiShots.count
    static let expectedNew3DShots = M36SnapshotCatalog.extra3DCount
    static let expectedFirstNewIndex = M36SnapshotCatalog.firstM36Index
    static let expectedAssetCount = 39
    static let minimumUIScreenshots = M36UIRules.minimumScreenshots
    static let maximumUIScreenshots = M36UIRules.maximumScreenshots
    static let maximumJobMinutes = M36UIRules.maximumJobMinutes
}

// MARK: - M36 visual fix rules

/// Shared constants for the v1.26.0 visual pass. The shader and mesh code use
/// these values, and the self-test proves the shared files carry them.
enum M36FixRules {
    /// The separate hanging bumper prototype made a dark slab and detached
    /// pieces at the damaged nose. Damage now stays in the deformed body and
    /// the cracked/broken lamp prototypes.
    static let drawSeparateDamagedBumper = false

    /// Car glass samples the sky cubemap near its blurred top mip and skips
    /// the SSR/SSAO/GI overlays so no speckle grid lands on windows.
    static let glassReflectionMipScale: Float = 0.85
    static let glassReflectionStrength: Float = 0.85
    static let glassSkipOverlays = true

    /// Night paint keeps a soft sheen instead of hot lamp/rim streaks.
    static let paintNightLampSpecScale: Float = 0.16
    static let paintNightLampDiffuseScale: Float = 0.62
    static let paintNightDirectScale: Float = 0.84

    /// Faces: raise saturation and contrast so brows, eyes, noses and lips read.
    static let faceSaturation: Float = 1.26
    static let faceContrast: Float = 1.28

    /// Hands: larger spread palm, four separated curled fingers and a thumb.
    static let fingerSpread: [Float] = [-0.040, -0.014, 0.014, 0.040]
    static let fingerLengths: [Float] = [0.078, 0.092, 0.086, 0.072]
    static let fingerRadiusScale: Float = 0.205
    static let palmRadiusX: Float = 0.78
    static let palmRadiusZ: Float = 0.96

    /// Relaxed arms: a readable elbow bend and gentle idle sway.
    static let idleElbowBase: Float = 0.30
    static let idleElbowSway: Float = 0.026

    /// Police roof bar: near-black base with permanent red/blue lenses.
    static let policeBarBase = SIMD3<Float>(0.018, 0.020, 0.025)
    static let policeBarRed = SIMD3<Float>(0.86, 0.045, 0.035)
    static let policeBarBlue = SIMD3<Float>(0.04, 0.16, 0.86)
    static let policeBarLensSize = SIMD3<Float>(0.44, 0.105, 0.21)

    /// Buildings: broken window panes, floor bands and corner pilasters.
    static let facadeFloorBandHeight: Float = 0.22
    static let facadeFloorBandDepth: Float = 0.16
    static let facadePilasterWidth: Float = 0.38
    static let facadeWindowPaneCount = 3
    static let skylineRibbonPaneCount = 4
    static let skylineWarmWindow = SIMD3<Float>(0.78, 0.62, 0.42)
    static let skylineCoolWindow = SIMD3<Float>(0.56, 0.68, 0.84)

    /// Rounded car bodies: deeper roof crown, stronger shoulder roll and
    /// raked cabins.
    static let roofCrown: Float = 0.058
    static let shoulderRollIn: Float = 0.150
    static let rockerTuck: Float = 0.042
    static let fenderHaunch: Float = 0.068
    static let rearEndScale: Float = 0.80
    static let frontEndScale: Float = 0.80
    static let threeBoxTopTaper: Float = 0.83
    static let sedanInsetFront: Float = 0.58
    static let sedanInsetRear: Float = 0.50
    static let coupeInsetFront: Float = 0.66
    static let coupeInsetRear: Float = 0.60
    static let sedanRoofWidth: Float = 0.66
    static let coupeRoofWidth: Float = 0.64

    /// Sidewalk and promenade concrete: darker warm grey, softer joints and
    /// weaker normal relief.
    static let walkTint = SIMD3<Float>(0.62, 0.59, 0.54)
    static let promTint = SIMD3<Float>(0.62, 0.59, 0.55)
    static let sidewalkJointWidth: Float = 0.016
    static let sidewalkJointStrength: Float = 0.010
    static let sidewalkNormalStrength: Float = 0.10
    static let promenadeNormalStrength: Float = 0.11
}

// MARK: - M36 cloud UI test rules

enum M36UIRules {
    static let bundleID = "com.tyty97299.vice"
    static let minimumScreenshots = 500
    static let maximumScreenshots = 10_000
    static let maximumJobMinutes = 60
    static let reportName = "ui-test-report.json"
    static let summaryName = "ui-test-report.md"
    static let workflowName = "ui-test.yml"
    static let screenshotWidth = 960
    static let screenshotHeight = 432
    static let evidenceFolder = "ui-shots"
    static let testLaunchArgument = "-m36uitest"
    static let fallbackFailureNote = "XCUITest coordinate taps fallback"

    static let requiredScreens: [String] = [
        "main_menu", "gameplay", "pause", "settings", "graphics_overlay",
        "phone", "first_run", "hud_damage", "police_chase", "roadblock",
        "loading"
    ]

    static let requiredControls: [String] = [
        "continue", "main_settings", "pause", "resume", "main_menu",
        "settings_back", "settings_resume", "quality_low", "quality_medium",
        "quality_high", "left_handed", "invert_look", "slider_master",
        "slider_music", "slider_sfx", "slider_sensitivity", "slider_hud_scale",
        "move_stick", "walk", "run", "sprint", "jump", "punch", "heavy",
        "aim", "dodge", "reload", "shoulder", "interact", "horn",
        "handbrake", "enter_car", "exit_car", "drive_accelerate",
        "drive_brake", "drive_steer", "drive_handbrake", "camera_orbit",
        "camera_zoom", "phone", "phone_tabs", "phone_settings",
        "graphics_quality", "graphics_sky", "graphics_debug",
        "graphics_sliders", "graphics_switches", "graphics_done",
        "first_run_got_it", "minimap", "wanted_stars"
    ]

    static let scenarios: [String] = [
        "boot", "main_menu", "gameplay_day", "gameplay_sunset",
        "gameplay_night", "gameplay_rain", "gameplay_beach",
        "gameplay_downtown", "gameplay_residential", "gameplay_industrial",
        "controls", "combat", "vehicle", "driving", "police", "roadblock",
        "pause", "settings", "graphics_low", "graphics_medium",
        "graphics_high", "phone", "first_run", "damage", "landscape_right",
        "portrait_lock"
    ]

    static let timeNames: [String] = ["day", "sunset", "night", "rain"]
    static let districtNames: [String] = ["beach", "downtown", "residential", "industrial"]

    static func isValidScreenshotCount(_ count: Int) -> Bool {
        count >= minimumScreenshots && count <= maximumScreenshots
    }

    static func coverageComplete(screens: Set<String>, controls: Set<String>) -> Bool {
        Set(requiredScreens).isSubset(of: screens) && Set(requiredControls).isSubset(of: controls)
    }
}

// MARK: - Launch arguments for the UI test

struct M36LaunchOptions: Equatable {
    var isUITest = false
    var scenario = "boot"
    var quality: GraphicsQuality? = nil
    var screen = "main_menu"
    var time = "day"
    var district = "beach"
    var wanted = 0
    var damage: Float = 0.0
    var inCar = false
    var nearCar = false
    var roadblock = false
    var showFirstRun = false
    var firstRunSeen = true
    var leftHanded: Bool? = nil
    var invertLook: Bool? = nil

    static let current = M36LaunchOptions(arguments: CommandLine.arguments)

    init() {}

    init(arguments: [String]) {
        func value(_ key: String) -> String? {
            if let idx = arguments.firstIndex(of: key), idx + 1 < arguments.count {
                return arguments[idx + 1]
            }
            return nil
        }
        isUITest = arguments.contains("-m36uitest")
        if let v = value("-m36scenario") { scenario = v }
        if let v = value("-m36quality"), let q = GraphicsQuality(rawValue: v) { quality = q }
        if let v = value("-m36screen") { screen = v }
        if let v = value("-m36time") { time = v }
        if let v = value("-m36district") { district = v }
        if let v = value("-m36wanted"), let n = Int(v) { wanted = min(max(n, 0), 6) }
        if let v = value("-m36damage"), let d = Float(v) { damage = min(max(d, 0.0), 1.0) }
        inCar = value("-m36incar") == "1"
        nearCar = value("-m36nearcar") == "1"
        roadblock = value("-m36roadblock") == "1"
        showFirstRun = value("-m36firstrun") == "1"
        if let v = value("-m36firstrunseen") { firstRunSeen = v != "0" }
        if showFirstRun { firstRunSeen = false }
        if let v = value("-m36lefthanded") { leftHanded = v == "1" }
        if let v = value("-m36invertlook") { invertLook = v == "1" }
    }
}

// MARK: - Snapshot catalog (300 images)

enum M36SnapshotCatalog {
    static let width = 1280
    static let height = 720
    static let width3D = M30SnapshotCatalog.width3D
    static let height3D = M30SnapshotCatalog.height3D
    static let inherited3DCount = M35SnapshotCatalog.shots.count
    static let inheritedUICount = M35SnapshotCatalog.uiShots.count
    static let extra3DCount = 12
    static let totalCount = inherited3DCount + inheritedUICount + extra3DCount
    static let expectedShotCount = 300
    static let groups: [String] = M35SnapshotCatalog.groups + [
        "m36Glass", "m36Paint", "m36Character", "m36Damage",
        "m36Police", "m36City", "m36Body", "m36Sidewalk"
    ]
    static let firstM36Index = 288

    static let m36ShotIDs: [String] = [
        "m36_288_side_glass_dots_close",
        "m36_289_night_red_paint_rim",
        "m36_290_faces_close_day",
        "m36_291_hands_close_day",
        "m36_292_police_lightbar_day",
        "m36_293_police_lightbar_night",
        "m36_294_damaged_front_clean",
        "m36_295_broken_lamp_clean",
        "m36_296_skyline_windows_day",
        "m36_297_downtown_facade_day",
        "m36_298_sedan_coupe_silhouette_day",
        "m36_299_sidewalk_material_day"
    ]

    static let extra3DShots: [M24SnapshotShot] = buildExtra3DShots()
    static let shots: [M24SnapshotShot] = M35SnapshotCatalog.shots + extra3DShots
    static let uiShots: [M30UIShot] = M35SnapshotCatalog.uiShots
    static let shotCount = totalCount

    static func allImageIDs() -> [String] { shots.map { $0.id } + uiShots.map { $0.id } }
    static func allIDsAreUnique() -> Bool {
        let ids = allImageIDs()
        return Set(ids).count == ids.count
    }
    static func m36Shots() -> [M24SnapshotShot] { shots.filter { $0.id.hasPrefix("m36_") } }
    static func shots(inGroup group: String) -> [M24SnapshotShot] { shots.filter { $0.group == group } }
    static func shot(at index: Int) -> M24SnapshotShot? {
        guard index >= 0, index < shots.count else { return nil }
        return shots[index]
    }
    static func shotIndex(forID id: String) -> Int? { shots.firstIndex { $0.id == id } }

    static func inheritedIDsUnchanged() -> Bool {
        guard inherited3DCount <= shots.count else { return false }
        for (i, old) in M35SnapshotCatalog.shots.enumerated() {
            let new = shots[i]
            if old.id != new.id || old.camera != new.camera || old.target != new.target
                || old.fovDegrees != new.fovDegrees || old.timeOfDay != new.timeOfDay
                || old.rain != new.rain || old.cars.count != new.cars.count {
                return false
            }
        }
        return uiShots.map { $0.id } == M35SnapshotCatalog.uiShots.map { $0.id }
    }

    static func smokePuffs(for shotID: String) -> [M34SmokePuffInstance] {
        M35SnapshotCatalog.smokePuffs(for: shotID)
    }

    static func catalogIsValid() -> Bool {
        totalCount == 300 && inheritedIDsUnchanged() && allIDsAreUnique()
            && m36Shots().count == extra3DCount && firstM36Index == 288
            && shots.count == 276 && uiShots.count == 24
    }

    private static func makeShot(
        index: Int, name: String, group: String, focus: String, midday: Float,
        rain: Float = 0.0, camera: SIMD3<Float>, target: SIMD3<Float>, fov: Float,
        cars: [M24HeroCar] = [], peds: [M24HeroPed] = [], props: [M24HeroProp] = []
    ) -> M24SnapshotShot {
        let night = DayNightCycle.nightFactor(atTime: midday)
        let elevation = DayNightCycle.sunElevation(atTime: midday)
        return M24SnapshotShot(
            index: index, id: String(format: "m36_%03d_%@", index, name),
            group: group, district: group, focus: focus,
            timeOfDay: midday, nightFactor: night, sunElevation: elevation,
            rain: rain, camera: camera, target: target, fovDegrees: fov,
            quality: "high", debugView: 0, cars: cars, peds: peds, props: props
        )
    }

    private static func buildExtra3DShots() -> [M24SnapshotShot] {
        var out: [M24SnapshotShot] = []
        var index = firstM36Index
        let day = M29SnapshotCatalog.timesOfDay[2]
        let night = M29SnapshotCatalog.timesOfDay[7]
        let tint = M29SnapshotCatalog.pedTints
        let y: Float = 0.16
        let baseX: Float = -30.0
        let baseZ: Float = -472.0
        let sedanKind = CarKind.sedan.rawValue
        let coupeKind = CarKind.coupe.rawValue
        let policeKind = CarKind.police.rawValue

        // 288: side glass speckle check on a daylight coupe.
        let glassCar = M24HeroCar(x: baseX, z: baseZ, y: 0.0, yaw: 0.30, kind: coupeKind)
        out.append(makeShot(
            index: index, name: "side_glass_dots_close", group: "m36Glass", focus: "m36GlassDots",
            midday: day, camera: SIMD3<Float>(baseX + 2.35, 1.28, baseZ + 1.70),
            target: SIMD3<Float>(baseX + 0.10, 1.00, baseZ + 0.05), fov: 32, cars: [glassCar]
        )); index += 1

        // 289: night red paint near a police cruiser's lamps.
        let redCar = M24HeroCar(x: baseX, z: baseZ, y: 0.0, yaw: 0.26, kind: coupeKind)
        let nightCruiser = M24HeroCar(
            x: baseX - 4.1, z: baseZ + 1.1, y: 0.0, yaw: Float.pi * 0.5,
            kind: policeKind, police: true
        )
        out.append(makeShot(
            index: index, name: "night_red_paint_rim", group: "m36Paint", focus: "m36NightPaint",
            midday: night, rain: 0.25, camera: SIMD3<Float>(baseX + 3.1, 1.80, baseZ + 3.35),
            target: SIMD3<Float>(baseX - 0.10, 0.82, baseZ + 0.05), fov: 40,
            cars: [redCar, nightCruiser]
        )); index += 1

        // 290: three pedestrians facing the camera at conversational distance.
        let facePeds = [
            M24HeroPed(x: baseX - 0.78, z: baseZ + 0.05, y: y, yaw: 0.0, style: 0, tint: tint[0]),
            M24HeroPed(x: baseX - 0.02, z: baseZ - 0.10, y: y, yaw: -0.08, style: 1, tint: tint[1]),
            M24HeroPed(x: baseX + 0.72, z: baseZ + 0.02, y: y, yaw: 0.06, style: 2, tint: tint[2])
        ]
        out.append(makeShot(
            index: index, name: "faces_close_day", group: "m36Character", focus: "m36FacesClose",
            midday: day, camera: SIMD3<Float>(baseX - 0.05, 1.56, baseZ + 1.55),
            target: SIMD3<Float>(baseX - 0.05, 1.50, baseZ), fov: 30, peds: facePeds
        )); index += 1

        // 291: hand and arm pose close-up.
        let handPed = M24HeroPed(x: baseX, z: baseZ, y: y, yaw: 0.18, style: 3, tint: tint[3])
        out.append(makeShot(
            index: index, name: "hands_close_day", group: "m36Character", focus: "m36HandsClose",
            midday: day, camera: SIMD3<Float>(baseX + 0.98, 1.00, baseZ + 1.02),
            target: SIMD3<Float>(baseX + 0.36, 0.92, baseZ + 0.04), fov: 24, peds: [handPed]
        )); index += 1

        // 292-293: police roof bar in daylight and under its own night lamps.
        let barDayCar = M24HeroCar(x: baseX, z: baseZ, y: 0.0, yaw: 0.25, kind: policeKind, police: true)
        out.append(makeShot(
            index: index, name: "police_lightbar_day", group: "m36Police", focus: "m36PoliceBarDay",
            midday: day, camera: SIMD3<Float>(baseX + 2.25, 2.55, baseZ + 2.55),
            target: SIMD3<Float>(baseX + 0.0, 1.46, baseZ + 0.02), fov: 30, cars: [barDayCar]
        )); index += 1
        let barNightCar = M24HeroCar(x: baseX, z: baseZ, y: 0.0, yaw: 0.25, kind: policeKind, police: true)
        out.append(makeShot(
            index: index, name: "police_lightbar_night", group: "m36Police", focus: "m36PoliceBarNight",
            midday: night, rain: 0.20, camera: SIMD3<Float>(baseX + 2.25, 2.55, baseZ + 2.55),
            target: SIMD3<Float>(baseX + 0.0, 1.46, baseZ + 0.02), fov: 30, cars: [barNightCar]
        )); index += 1

        // 294-295: damaged front end and broken lamp after the bumper cleanup.
        let damagedFront = M24HeroCar(
            x: baseX, z: baseZ, y: 0.0, yaw: 0.08, kind: coupeKind,
            damage: 0.30, front: 0.95, rear: 0.12, left: 0.20, right: 0.16, roof: 0.10
        )
        out.append(makeShot(
            index: index, name: "damaged_front_clean", group: "m36Damage", focus: "m36DamagedFront",
            midday: day, camera: SIMD3<Float>(baseX + 2.55, 1.38, baseZ + 3.35),
            target: SIMD3<Float>(baseX + 0.02, 0.66, baseZ + 1.35), fov: 38, cars: [damagedFront]
        )); index += 1
        let damagedLamp = M24HeroCar(
            x: baseX, z: baseZ, y: 0.0, yaw: 0.0, kind: sedanKind,
            damage: 0.22, front: 0.92, rear: 0.10, left: 0.18, right: 0.14, roof: 0.08
        )
        out.append(makeShot(
            index: index, name: "broken_lamp_clean", group: "m36Damage", focus: "m36BrokenLamp",
            midday: day, camera: SIMD3<Float>(baseX + 1.05, 0.86, baseZ + 2.70),
            target: SIMD3<Float>(baseX + 0.60, 0.67, baseZ + 1.90), fov: 26, cars: [damagedLamp]
        )); index += 1

        // 296: distant skyline facade and its window grid in daylight.
        out.append(makeShot(
            index: index, name: "skyline_windows_day", group: "m36City", focus: "m36SkylineWindows",
            midday: day, camera: SIMD3<Float>(-33.0, 3.4, -466.0),
            target: SIMD3<Float>(-22.0, 16.0, -560.0), fov: 50
        )); index += 1

        // 297: near downtown facade with broken windows and articulated walls.
        out.append(makeShot(
            index: index, name: "downtown_facade_day", group: "m36City", focus: "m36DowntownFacade",
            midday: day, camera: SIMD3<Float>(-34.0, 2.15, -480.5),
            target: SIMD3<Float>(-28.6, 4.4, -463.0), fov: 54
        )); index += 1

        // 298: sedan and coupe silhouettes together on the open lot.
        let shapeSedan = M24HeroCar(x: baseX - 1.35, z: baseZ, y: 0.0, yaw: 0.42, kind: sedanKind)
        let shapeCoupe = M24HeroCar(x: baseX + 1.45, z: baseZ + 0.20, y: 0.0, yaw: -0.34, kind: coupeKind)
        out.append(makeShot(
            index: index, name: "sedan_coupe_silhouette_day", group: "m36Body", focus: "m36BodySilhouette",
            midday: day, camera: SIMD3<Float>(baseX + 0.15, 1.75, baseZ + 5.40),
            target: SIMD3<Float>(baseX + 0.10, 0.74, baseZ), fov: 36,
            cars: [shapeSedan, shapeCoupe]
        )); index += 1

        // 299: calmer sidewalk concrete close-up.
        out.append(makeShot(
            index: index, name: "sidewalk_material_day", group: "m36Sidewalk", focus: "m36SidewalkDay",
            midday: day, camera: SIMD3<Float>(-9.4, 1.55, -349.2),
            target: SIMD3<Float>(-9.6, 0.16, -345.2), fov: 52
        )); index += 1

        return out
    }
}

// MARK: - M37: v1.27.0 (build 39)

// M37 ships the layout and control-hook fixes, the CI failure-note merge and
// the AAA graphics pass: FXAA on Medium and above, restored night clearcoat
// reflections, stronger wet-night puddle and rain ripples, a golden-hour sky
// preset, and 24 new offscreen feature shots across six conditions and four
// districts (300 inherited shots plus 24 = 324).

enum M37Version {
    static let marketing = "1.27.0"
    static let build = 39
    static let label = "v1.27.0 · build 39"
    static let settingsLabel = "v1.27.0 · 39"
    static let tag = "v1.27.0"
    static let ipaName = "Vice_v1.27.0.ipa"
    static let screenshotsName = "Vice_v1.27.0_screenshots.zip"
    static let displayName = "Vice v1.27.0"
    static let assetFolder = "M37Assets"
}

enum M37ReleaseRules {
    static let expectedBundleID = "com.tyty97299.vice"
    static let expectedMarketing = "1.27.0"
    static let expectedBuild = "39"
    static let expectedIPAName = "Vice_v1.27.0.ipa"
    static let expectedScreenshotsName = "Vice_v1.27.0_screenshots.zip"
    static let minimumIPABytes = 100_000
    static let maximumIPABytes = 160 * 1024 * 1024
    static let minimumScreenshotZipBytes = 1_000_000
    static let maximumScreenshotZipBytes = 900 * 1024 * 1024
    static let expectedShotCount = M37SnapshotCatalog.expectedShotCount
    static let expected3DShotCount = M37SnapshotCatalog.shots.count
    static let expectedUIShotCount = M37SnapshotCatalog.uiShots.count
    static let expectedNew3DShots = M37SnapshotCatalog.extra3DCount
    static let expectedFirstNewIndex = M37SnapshotCatalog.firstM37Index
    static let expectedAssetCount = 39
    static let minimumUIScreenshots = M36UIRules.minimumScreenshots
    static let maximumUIScreenshots = M36UIRules.maximumScreenshots
    static let maximumJobMinutes = M36UIRules.maximumJobMinutes
}

enum M37SnapshotCatalog {
    static let width = 1280
    static let height = 720
    static let width3D = M30SnapshotCatalog.width3D
    static let height3D = M30SnapshotCatalog.height3D
    static let inherited3DCount = M36SnapshotCatalog.shots.count
    static let inheritedUICount = M36SnapshotCatalog.uiShots.count
    static let extra3DCount = 24
    static let totalCount = inherited3DCount + inheritedUICount + extra3DCount
    static let expectedShotCount = 324
    static let firstM37Index = 300
    static let groups: [String] = M36SnapshotCatalog.groups + ["m37Feature"]

    static let conditionNames: [String] = ["day", "goldenHour", "dusk", "night", "rain", "wetNight"]

    struct FeatureDistrict {
        let name: String
        let slug: String
        let camera: SIMD3<Float>
        let target: SIMD3<Float>
    }

    static let featureDistricts: [FeatureDistrict] = [
        FeatureDistrict(name: "Ocean Drive", slug: "ocean_drive", camera: SIMD3<Float>(-30, 5.2, -430), target: SIMD3<Float>(-30, 2.0, -520)),
        FeatureDistrict(name: "Downtown", slug: "downtown", camera: SIMD3<Float>(0, 8.0, -380), target: SIMD3<Float>(0, 4.0, -460)),
        FeatureDistrict(name: "Coral Hotel", slug: "coral_hotel", camera: SIMD3<Float>(-12, 7.0, -420), target: SIMD3<Float>(-12, 5.0, -480)),
        FeatureDistrict(name: "Marina", slug: "marina", camera: SIMD3<Float>(120, 4.0, -480), target: SIMD3<Float>(120, 1.8, -530))
    ]

    static let m37ShotIDs: [String] = buildExtra3DShots().map { $0.id }
    static let extra3DShots: [M24SnapshotShot] = buildExtra3DShots()
    static let shots: [M24SnapshotShot] = M36SnapshotCatalog.shots + extra3DShots
    static let uiShots: [M30UIShot] = M36SnapshotCatalog.uiShots
    static let shotCount = totalCount

    static func allImageIDs() -> [String] { shots.map { $0.id } + uiShots.map { $0.id } }
    static func allIDsAreUnique() -> Bool {
        let ids = allImageIDs()
        return Set(ids).count == ids.count
    }
    static func m37Shots() -> [M24SnapshotShot] { shots.filter { $0.id.hasPrefix("m37_") } }
    static func shots(inGroup group: String) -> [M24SnapshotShot] { shots.filter { $0.group == group } }
    static func shot(at index: Int) -> M24SnapshotShot? {
        guard index >= 0, index < shots.count else { return nil }
        return shots[index]
    }
    static func shotIndex(forID id: String) -> Int? { shots.firstIndex { $0.id == id } }

    static func inheritedIDsUnchanged() -> Bool {
        guard inherited3DCount <= shots.count else { return false }
        for (i, old) in M36SnapshotCatalog.shots.enumerated() {
            let new = shots[i]
            if old.id != new.id || old.camera != new.camera || old.target != new.target
                || old.fovDegrees != new.fovDegrees || old.timeOfDay != new.timeOfDay
                || old.rain != new.rain || old.cars.count != new.cars.count {
                return false
            }
        }
        return uiShots.map { $0.id } == M36SnapshotCatalog.uiShots.map { $0.id }
    }

    static func smokePuffs(for shotID: String) -> [M34SmokePuffInstance] {
        M36SnapshotCatalog.smokePuffs(for: shotID)
    }

    static func catalogIsValid() -> Bool {
        totalCount == 324 && inheritedIDsUnchanged() && allIDsAreUnique()
            && m37Shots().count == extra3DCount && firstM37Index == 300
            && shots.count == 300 && uiShots.count == 24
            && m37Shots().allSatisfy { $0.camera != $0.target && $0.fovDegrees > 10.0 && $0.quality == "high" }
    }

    private static func buildExtra3DShots() -> [M24SnapshotShot] {
        // Six conditions x four districts. Day is bright midday, golden hour
        // is the new warm preset time, dusk and night follow the M29 curve,
        // rain is a heavy afternoon shower and wet night combines night with
        // standing water for mirror reflections.
        struct Condition {
            let name: String
            let time: Float
            let rain: Float
        }
        let conditions: [Condition] = [
            Condition(name: "day", time: M29SnapshotCatalog.timesOfDay[2], rain: 0.0),
            Condition(name: "goldenHour", time: M29SnapshotCatalog.timesOfDay[4], rain: 0.0),
            Condition(name: "dusk", time: M29SnapshotCatalog.timesOfDay[6], rain: 0.0),
            Condition(name: "night", time: M29SnapshotCatalog.timesOfDay[7], rain: 0.0),
            Condition(name: "rain", time: M29SnapshotCatalog.timesOfDay[3], rain: 0.85),
            Condition(name: "wetNight", time: M29SnapshotCatalog.timesOfDay[7], rain: 0.80)
        ]
        var out: [M24SnapshotShot] = []
        var index = firstM37Index
        for district in featureDistricts {
            for condition in conditions {
                let id = String(format: "m37_%03d_%@_%@", index, district.slug, condition.name)
                let night = DayNightCycle.nightFactor(atTime: condition.time)
                let elevation = DayNightCycle.sunElevation(atTime: condition.time)
                out.append(M24SnapshotShot(
                    index: index, id: id,
                    group: "m37Feature", district: district.name, focus: "m37Feature",
                    timeOfDay: condition.time, nightFactor: night, sunElevation: elevation,
                    rain: condition.rain, camera: district.camera, target: district.target,
                    fovDegrees: 50, quality: "high", debugView: 0,
                    cars: [], peds: [], props: []
                ))
                index += 1
            }
        }
        return out
    }
}
