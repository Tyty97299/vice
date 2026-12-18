import Foundation
import simd

// M30: v1.20.0 (build 32). UI pass first: responsive safe-area settings and
// pause panels, a rebuilt CAR DAMAGE card with worst-zone highlight, glass
// pause chip, spaced HUD pills and a readable joystick. Then the graphics
// pass: mid-size Harbor SUV, clean reflective glass, localized damage,
// visible punch target and stronger paint clearcoat.

enum M30Version {
    static let marketing = "1.20.0"
    static let build = 32
    static let label = "VICE 1.20.0 · M30"
    static let settingsLabel = "VICE 1.20.0 · BUILD 32"
    static let tag = "v1.20.0"
    static let ipaName = "Vice_v1.20.0.ipa"
    static let screenshotsName = "Vice_v1.20.0_screenshots.zip"
    static let displayName = "Vice 1.20.0 (32)"
    static let assetFolder = "M29Assets"
}

enum M30ReleaseRules {
    static let expectedBundleID = "com.tyty97299.vice"
    static let expectedMarketing = M30Version.marketing
    static let expectedBuild = String(M30Version.build)
    static let expectedIPAName = M30Version.ipaName
    static let expectedScreenshotsName = M30Version.screenshotsName
    static let minimumIPABytes = 100_000
    static let maximumIPABytes = 160 * 1024 * 1024
    static let minimumScreenshotZipBytes = 1_000_000
    static let maximumScreenshotZipBytes = 360 * 1024 * 1024
    static let expectedShotCount = M30SnapshotCatalog.expectedShotCount
    static let expectedAssetCount = 39
}

// MARK: - Device screens and safe areas

struct M30Screen: Equatable {
    let name: String
    let width: Float
    let height: Float
    let safeLeft: Float
    let safeRight: Float
    let safeTop: Float
    let safeBottom: Float

    var safeWidth: Float { max(width - safeLeft - safeRight, 1) }
    var safeHeight: Float { max(height - safeTop - safeBottom, 1) }
    var safeMinX: Float { safeLeft }
    var safeMaxX: Float { width - safeRight }
    var safeMinY: Float { safeTop }
    var safeMaxY: Float { height - safeBottom }
    var isPortrait: Bool { height > width }
    var isCompactHeight: Bool { safeHeight < 500 }
}

enum M30Screens {
    // iPhone 15 Pro / 15 Pro+ 393 pt width in both orientations.
    static let iphone15ProPortrait = M30Screen(
        name: "iPhone15ProPortrait", width: 393, height: 852,
        safeLeft: 0, safeRight: 0, safeTop: 59, safeBottom: 34
    )
    static let iphone15ProLandscape = M30Screen(
        name: "iPhone15ProLandscape", width: 852, height: 393,
        safeLeft: 59, safeRight: 59, safeTop: 0, safeBottom: 21
    )
    // 375 pt small-phone width.
    static let sePortrait = M30Screen(
        name: "SEPortrait", width: 375, height: 667,
        safeLeft: 0, safeRight: 0, safeTop: 0, safeBottom: 0
    )
    static let seLandscape = M30Screen(
        name: "SELandscape", width: 667, height: 375,
        safeLeft: 0, safeRight: 0, safeTop: 0, safeBottom: 0
    )
    static let all: [M30Screen] = [iphone15ProPortrait, iphone15ProLandscape, sePortrait, seLandscape]
}

// MARK: - Responsive HUD layout

struct M30HUDMetrics: Equatable {
    let screen: M30Screen
    let compactPortrait: Bool
    let compactLandscape: Bool
    let leftHanded: Bool
    let wanted: M29HUDLayout.Rect
    let pause: M29HUDLayout.Rect
    let weapon: M29HUDLayout.Rect
    let cash: M29HUDLayout.Rect
    let minimap: M29HUDLayout.Rect
    let health: M29HUDLayout.Rect
    let vehicle: M29HUDLayout.Rect
    let joystick: M29HUDLayout.Rect
    let getOut: M29HUDLayout.Rect
    let handbrake: M29HUDLayout.Rect
    let horn: M29HUDLayout.Rect
    let edge: Float
    let gap: Float
}

/// Shared damage-card geometry. The UIKit card and the CoreGraphics card both
/// read these offsets so labels, percent and diagram never collide.
struct M30DamageCardLayout: Equatable {
    let width: Float
    let height: Float
    let padding: Float
    let titleY: Float
    let damageY: Float
    let worstY: Float
    let bodyY: Float
    let diagramX: Float
    let diagramY: Float
    let diagramWidth: Float
    let diagramHeight: Float
    let labelX: Float
    let labelY: Float
    let labelWidth: Float
    let labelHeight: Float
    let rowHeight: Float
}

enum M30HUDLayout {
    static let edge: Float = 12
    static let moduleGap: Float = 6
    static let minimapGap: Float = 8
    static let pauseSize: Float = 44
    static let healthBottomLift: Float = 150
    static let vehicleBottomLift: Float = 142
    static let joystickSize: Float = 132
    static let joystickEdge: Float = 16
    static let joystickBottom: Float = 16

    static let damageCard = M30DamageCardLayout(
        width: 196, height: 110, padding: 10,
        titleY: 7, damageY: 20, worstY: 27, bodyY: 46,
        diagramX: 10, diagramY: 47, diagramWidth: 76, diagramHeight: 55,
        labelX: 92, labelY: 46, labelWidth: 94, labelHeight: 57, rowHeight: 11.2
    )

    static let settingsWidth: Float = 420
    static let settingsHeight: Float = 326
    static let pausePanelWidth: Float = 340
    static let pausePanelHeight: Float = 270
    static let panelMargin: Float = 12

    static func metrics(
        screen: M30Screen,
        leftHanded: Bool = false,
        inCar: Bool = true
    ) -> M30HUDMetrics {
        let w = screen.width
        let h = screen.height
        let sl = screen.safeLeft
        let sr = screen.safeRight
        let st = screen.safeTop
        let sb = screen.safeBottom
        let safeW = screen.safeWidth
        let portrait = screen.isPortrait
        let compactPortrait = portrait || safeW < 500
        let compactLandscape = !portrait && screen.isCompactHeight

        let edge: Float = 12
        let wantedW: Float = compactPortrait ? 150 : 180
        let wantedH: Float = 44
        let cashW: Float = compactPortrait ? 132 : 150
        let cashH: Float = 40
        let minimapSize: Float = 88
        let topY = st + 6

        let wanted = M29HUDLayout.Rect(x: sl + edge, y: topY, w: wantedW, h: wantedH)
        let pause = M29HUDLayout.Rect(
            x: sl + (safeW - pauseSize) * 0.5, y: topY, w: pauseSize, h: pauseSize
        )
        let cash = M29HUDLayout.Rect(
            x: w - sr - edge - cashW, y: topY, w: cashW, h: cashH
        )
        let weapon = M29HUDLayout.Rect(
            x: sl + edge, y: wanted.maxY + moduleGap, w: 150, h: 34
        )
        let minimap = M29HUDLayout.Rect(
            x: w - sr - edge - minimapSize, y: cash.maxY + minimapGap,
            w: minimapSize, h: minimapSize
        )
        let health = M29HUDLayout.Rect(
            x: sl + edge, y: h - sb - healthBottomLift - 42, w: 150, h: 42
        )

        let joystick = M29HUDLayout.Rect(
            x: leftHanded ? w - sr - joystickEdge - joystickSize : sl + joystickEdge,
            y: h - sb - joystickBottom - joystickSize,
            w: joystickSize, h: joystickSize
        )

        // The damage card sits above the in-car controls. On short landscape
        // screens it slides left of the minimap so it never touches it. When
        // the stick is on the same side (left-handed), the card lifts clear
        // of the stick and keeps its bottom-right anchor.
        let card = damageCard
        let vehicleTrailing = edge
        var vehicleX = w - sr - vehicleTrailing - card.width
        var vehicleY = h - sb - vehicleBottomLift - card.height
        if vehicleX < minimap.maxX + 8 && vehicleY < minimap.maxY + 8
            && vehicleY + card.height > minimap.y - 8 {
            vehicleX = minimap.x - 8 - card.width
        }
        vehicleX = max(sl + edge, min(vehicleX, w - sr - edge - card.width))
        let candidate = M29HUDLayout.Rect(x: vehicleX, y: vehicleY, w: card.width, h: card.height)
        if candidate.intersects(joystick) {
            vehicleY = max(st + edge, joystick.y - moduleGap - card.height)
        }
        let vehicle = M29HUDLayout.Rect(x: vehicleX, y: vehicleY, w: card.width, h: card.height)

        // In-car touch controls from TouchLayout (edge 16, bottom 18).
        let controlEdge: Float = 16
        let controlBottom: Float = 18
        let carW: Float = 92
        let carH: Float = 60
        let brakeW: Float = 92
        let hornW: Float = 58
        let pedalH: Float = 44
        let ctrlGap: Float = 8
        let carX = leftHanded ? sl + controlEdge : w - sr - controlEdge - carW
        let getOut = M29HUDLayout.Rect(
            x: carX, y: h - sb - controlBottom - carH, w: carW, h: carH
        )
        let brakeX = leftHanded ? sl + controlEdge : w - sr - controlEdge - brakeW
        let handbrake = M29HUDLayout.Rect(
            x: brakeX, y: getOut.y - ctrlGap - pedalH, w: brakeW, h: pedalH
        )
        let hornX = leftHanded ? handbrake.maxX + ctrlGap : handbrake.x - ctrlGap - hornW
        let horn = M29HUDLayout.Rect(
            x: hornX, y: handbrake.y, w: hornW, h: pedalH
        )

        return M30HUDMetrics(
            screen: screen, compactPortrait: compactPortrait,
            compactLandscape: compactLandscape, leftHanded: leftHanded,
            wanted: wanted, pause: pause, weapon: weapon, cash: cash,
            minimap: minimap, health: health, vehicle: vehicle,
            joystick: joystick, getOut: getOut, handbrake: handbrake, horn: horn,
            edge: edge, gap: moduleGap
        )
    }

    static func mainBlockRects(_ m: M30HUDMetrics) -> [String: M29HUDLayout.Rect] {
        [
            "wanted": m.wanted, "pause": m.pause, "weapon": m.weapon,
            "cash": m.cash, "minimap": m.minimap, "health": m.health,
            "vehicle": m.vehicle
        ]
    }

    static func controlRects(_ m: M30HUDMetrics, inCar: Bool) -> [String: M29HUDLayout.Rect] {
        var out: [String: M29HUDLayout.Rect] = ["joystick": m.joystick]
        if inCar {
            out["getOut"] = m.getOut
            out["handbrake"] = m.handbrake
            out["horn"] = m.horn
        }
        return out
    }

    static func allRects(_ m: M30HUDMetrics, inCar: Bool) -> [String: M29HUDLayout.Rect] {
        var out = mainBlockRects(m)
        for (k, v) in controlRects(m, inCar: inCar) { out[k] = v }
        return out
    }

    /// Every HUD module must intersect no other module and stay inside the
    /// safe area. The action controls are included when inCar is true.
    static func layoutIsClear(
        screen: M30Screen, leftHanded: Bool = false, inCar: Bool = true
    ) -> Bool {
        let m = metrics(screen: screen, leftHanded: leftHanded, inCar: inCar)
        let rects = allRects(m, inCar: inCar)
        let keys = Array(rects.keys).sorted()
        for key in keys {
            guard let r = rects[key] else { return false }
            if r.x < screen.safeLeft - 0.01 || r.y < screen.safeTop - 0.01
                || r.maxX > screen.safeMaxX + 0.01 || r.maxY > screen.safeMaxY + 0.01 {
                return false
            }
        }
        for i in 0..<keys.count {
            for j in (i + 1)..<keys.count {
                guard let a = rects[keys[i]], let b = rects[keys[j]] else { continue }
                if a.intersects(b) { return false }
            }
        }
        return true
    }

    static func vehicleCardIsBottomRight(_ m: M30HUDMetrics) -> Bool {
        m.vehicle.x > m.screen.width * 0.40 && m.vehicle.maxY > m.screen.height * 0.5
            && m.health.x < m.screen.width * 0.5 && m.health.maxY > m.screen.height * 0.5
    }

    static func settingsPanel(_ screen: M30Screen) -> M29HUDLayout.Rect {
        panel(screen: screen, desiredWidth: settingsWidth, desiredHeight: settingsHeight)
    }

    static func pausePanel(_ screen: M30Screen) -> M29HUDLayout.Rect {
        panel(screen: screen, desiredWidth: pausePanelWidth, desiredHeight: pausePanelHeight)
    }

    static func panel(
        screen: M30Screen, desiredWidth: Float, desiredHeight: Float
    ) -> M29HUDLayout.Rect {
        let margin = panelMargin
        let maxW = max(screen.safeWidth - margin * 2, 200)
        let maxH = max(screen.safeHeight - margin * 2, 160)
        let w = min(desiredWidth, maxW)
        let h = min(desiredHeight, maxH)
        let x = screen.safeMinX + (screen.safeWidth - w) * 0.5
        let y = screen.safeMinY + (screen.safeHeight - h) * 0.5
        return M29HUDLayout.Rect(x: x, y: y, w: w, h: h)
    }

    static func panelFits(_ screen: M30Screen, panel: M29HUDLayout.Rect) -> Bool {
        panel.w > 0 && panel.h > 0
            && panel.x >= screen.safeMinX - 0.01 && panel.y >= screen.safeMinY - 0.01
            && panel.maxX <= screen.safeMaxX + 0.01 && panel.maxY <= screen.safeMaxY + 0.01
    }
}

// MARK: - Damage card rules

enum M30DamageRules {
    static let zoneNames: [String] = M29DamageZones.zoneNames

    static func clamp(_ value: Float) -> Float {
        guard value.isFinite else { return 0 }
        return min(max(value, 0), 1)
    }

    static func worstZoneIndex(_ zones: M29DamageZones) -> Int {
        var best = 0
        var bestValue = zones.front
        for i in 1..<5 {
            let v = zones.zoneValue(i)
            if v > bestValue {
                bestValue = v
                best = i
            }
        }
        return best
    }

    static func worstZoneName(_ zones: M29DamageZones) -> String {
        if zones.worst <= 0.005 { return "NONE" }
        return zoneNames[worstZoneIndex(zones)]
    }

    static func worstPercent(_ zones: M29DamageZones) -> Int {
        Int((clamp(zones.worst) * 100).rounded())
    }

    static func worstLabel(_ zones: M29DamageZones) -> String {
        let name = worstZoneName(zones)
        if name == "NONE" { return "NO DAMAGE" }
        return "WORST · \(name) \(worstPercent(zones))%"
    }

    /// 0 = green, 1 = gold, 2 = amber, 3 = red.
    static func band(_ value: Float) -> Int {
        let v = clamp(value)
        if v >= 0.65 { return 3 }
        if v >= 0.30 { return 2 }
        if v >= 0.08 { return 1 }
        return 0
    }

    /// Highlight the worst zone even at low damage (3%), as long as any zone
    /// has a nonzero value.
    static func isHighlighted(_ zones: M29DamageZones, index: Int) -> Bool {
        zones.worst > 0.005 && worstZoneIndex(zones) == index
    }

    static func damagePercent(_ damage: Float) -> Int {
        Int((clamp(damage) * 100).rounded())
    }

    static func damageLabel(_ damage: Float) -> String {
        "\(damagePercent(damage))% DAMAGE"
    }
}

// MARK: - Pause and settings rules

enum M30PauseRules {
    static let settingsSections = M29PauseRules.settingsSections
    static let menuItems = M29PauseRules.menuItems
    static let mainMenuItems = M29PauseRules.mainMenuItems

    /// Back from settings returns to the main menu when settings was opened
    /// there, and to the pause menu when settings was opened from pause.
    static func backDestination(openedFromMainMenu: Bool) -> M29PauseState {
        openedFromMainMenu ? .mainMenu : .menu
    }
}

// MARK: - M30 snapshot catalog

struct M30UIShot: Equatable {
    let index: Int
    let id: String
    let focus: String
    let logicalWidth: Float
    let logicalHeight: Float
    let scale: Int

    var pixelWidth: Int { Int(logicalWidth) * scale }
    var pixelHeight: Int { Int(logicalHeight) * scale }
    var screen: M30Screen { M30SnapshotCatalog.screen(for: focus) }
}

/// M30 catalog: the 204 existing M29 shots stay unchanged under their m29_
/// ids, one new 3D punch-target shot fixes the target framing, and 15 new
/// UI shots render the shared HUD/panels at real phone sizes.
enum M30SnapshotCatalog {
    static let width = 1280
    static let height = 720
    static let width3D = M29SnapshotCatalog.width
    static let height3D = M29SnapshotCatalog.height
    static let inheritedCount = M29SnapshotCatalog.shots.count
    static let extra3DCount = 1
    static let uiShotCount = 15
    static let totalCount = inheritedCount + extra3DCount + uiShotCount
    static let expectedShotCount = 220
    static let groups: [String] = M29SnapshotCatalog.groups + ["m30CloseUp", "m30UI"]

    static let punchShotID = "m30_204_punchHitTarget"
    static let uiShotIDs: [String] = [
        "m30_205_ui_settings_portrait393",
        "m30_206_ui_settings_landscape852",
        "m30_207_ui_settings_sePortrait375",
        "m30_208_ui_settings_seLandscape667",
        "m30_209_ui_settings_mainMenu_portrait393",
        "m30_210_ui_damage_3_landscape852",
        "m30_211_ui_damage_50_landscape852",
        "m30_212_ui_damage_100_landscape852",
        "m30_213_ui_damage_3_portrait393",
        "m30_214_ui_damage_100_portrait393",
        "m30_215_ui_damage_50_sePortrait375",
        "m30_216_ui_hud_landscape852",
        "m30_217_ui_hud_portrait393",
        "m30_218_ui_pause_portrait393",
        "m30_219_ui_pause_landscape852"
    ]

    static func screen(for focus: String) -> M30Screen {
        if focus.contains("portrait393") {
            return focus.contains("mainMenu") ? M30Screens.iphone15ProPortrait : M30Screens.iphone15ProPortrait
        }
        if focus.contains("landscape852") { return M30Screens.iphone15ProLandscape }
        if focus.contains("sePortrait375") { return M30Screens.sePortrait }
        if focus.contains("seLandscape667") { return M30Screens.seLandscape }
        return M30Screens.iphone15ProLandscape
    }

    static let extra3DShots: [M24SnapshotShot] = buildExtra3DShots()
    static let shots: [M24SnapshotShot] = M29SnapshotCatalog.shots + extra3DShots
    static let uiShots: [M30UIShot] = buildUIShots()
    static let shotCount = totalCount

    static func allImageIDs() -> [String] {
        shots.map { $0.id } + uiShots.map { $0.id }
    }

    static func allIDsAreUnique() -> Bool {
        let ids = allImageIDs()
        return Set(ids).count == ids.count
    }

    static func uiShots(inFocus focus: String) -> [M30UIShot] {
        uiShots.filter { $0.focus == focus }
    }

    static func shot(at index: Int) -> M24SnapshotShot? {
        guard index >= 0, index < shots.count else { return nil }
        return shots[index]
    }

    static func uiShot(at index: Int) -> M30UIShot? {
        uiShots.first { $0.index == index }
    }

    static func damageState(forFocus focus: String) -> M29HUDState {
        var s = M29HUDState()
        s.inCar = true
        s.speedKmh = 62
        s.carName = "MARISOL COUPE"
        if focus.contains("_3_") || focus.contains("damage_3") {
            s.damage = 0.03
            s.zones = M29DamageZones(front: 0.03, rear: 0.02, left: 0.04, right: 0.02, roof: 0.01)
            s.speedKmh = 38
        } else if focus.contains("_50_") || focus.contains("damage_50") {
            s.damage = 0.50
            s.zones = M29DamageZones(front: 0.54, rear: 0.22, left: 0.48, right: 0.20, roof: 0.12)
            s.speedKmh = 64
        } else if focus.contains("_100_") || focus.contains("damage_100") {
            s.damage = 1.0
            s.zones = M29DamageZones(front: 1.0, rear: 0.92, left: 0.88, right: 0.90, roof: 0.76)
            s.speedKmh = 0
            s.wantedStars = 2
            s.policeUnits = 3
        } else {
            s.damage = 0.18
            s.zones = M29DamageZones(front: 0.22, rear: 0.05, left: 0.10, right: 0.08, roof: 0.04)
        }
        return s
    }

    private static func buildExtra3DShots() -> [M24SnapshotShot] {
        let midday = M29SnapshotCatalog.timesOfDay[2]
        let night = DayNightCycle.nightFactor(atTime: midday)
        let elevation = DayNightCycle.sunElevation(atTime: midday)
        let tints = M29SnapshotCatalog.pedTints
        let y: Float = 0.16
        let baseX: Float = -30.0
        let baseZ: Float = -472.0
        let coupe = M24HeroCar(x: baseX + 1.45, z: baseZ - 0.35, y: y, yaw: 0.0, kind: CarKind.coupe.rawValue)
        let target = M24HeroPed(x: baseX - 1.05, z: baseZ + 0.55, y: y, yaw: Float.pi, style: 0, tint: tints[0])
        let shot = M24SnapshotShot(
            index: inheritedCount, id: punchShotID, group: "m30CloseUp",
            district: "m30CloseUp", focus: "punchHitTarget",
            timeOfDay: midday, nightFactor: night, sunElevation: elevation,
            rain: 0.0,
            camera: SIMD3<Float>(baseX + 0.55, 1.48, baseZ + 3.9),
            target: SIMD3<Float>(baseX - 0.95, 1.02, baseZ + 0.55),
            fovDegrees: 40.0, quality: "high", debugView: 0,
            cars: [coupe], peds: [target], props: []
        )
        return [shot]
    }

    private static func makeUIShot(
        index: Int, focus: String, screen: M30Screen, scale: Int = 2
    ) -> M30UIShot {
        M30UIShot(
            index: index, id: String(format: "m30_%03d_ui_%@", index, focus),
            focus: focus, logicalWidth: screen.width, logicalHeight: screen.height, scale: scale
        )
    }

    private static func buildUIShots() -> [M30UIShot] {
        var out: [M30UIShot] = []
        var index = inheritedCount + extra3DCount
        out.append(makeUIShot(index: index, focus: "settings_portrait393", screen: M30Screens.iphone15ProPortrait)); index += 1
        out.append(makeUIShot(index: index, focus: "settings_landscape852", screen: M30Screens.iphone15ProLandscape)); index += 1
        out.append(makeUIShot(index: index, focus: "settings_sePortrait375", screen: M30Screens.sePortrait)); index += 1
        out.append(makeUIShot(index: index, focus: "settings_seLandscape667", screen: M30Screens.seLandscape)); index += 1
        out.append(makeUIShot(index: index, focus: "settings_mainMenu_portrait393", screen: M30Screens.iphone15ProPortrait)); index += 1
        out.append(makeUIShot(index: index, focus: "damage_3_landscape852", screen: M30Screens.iphone15ProLandscape)); index += 1
        out.append(makeUIShot(index: index, focus: "damage_50_landscape852", screen: M30Screens.iphone15ProLandscape)); index += 1
        out.append(makeUIShot(index: index, focus: "damage_100_landscape852", screen: M30Screens.iphone15ProLandscape)); index += 1
        out.append(makeUIShot(index: index, focus: "damage_3_portrait393", screen: M30Screens.iphone15ProPortrait)); index += 1
        out.append(makeUIShot(index: index, focus: "damage_100_portrait393", screen: M30Screens.iphone15ProPortrait)); index += 1
        out.append(makeUIShot(index: index, focus: "damage_50_sePortrait375", screen: M30Screens.sePortrait)); index += 1
        out.append(makeUIShot(index: index, focus: "hud_landscape852", screen: M30Screens.iphone15ProLandscape)); index += 1
        out.append(makeUIShot(index: index, focus: "hud_portrait393", screen: M30Screens.iphone15ProPortrait)); index += 1
        out.append(makeUIShot(index: index, focus: "pause_portrait393", screen: M30Screens.iphone15ProPortrait)); index += 1
        out.append(makeUIShot(index: index, focus: "pause_landscape852", screen: M30Screens.iphone15ProLandscape)); index += 1
        return out
    }
}

// MARK: - M30 changelog rules

enum M30ChangelogRules {
    static let requiredVersions: [String] = [
        "1.20.0", "1.19.0", "1.18.0", "1.17.0", "1.16.0", "1.15.0", "1.14.0",
        "1.13.0", "1.12.0", "1.11.0", "1.10.0", "1.9.0", "1.8.0", "1.7.0",
        "1.6.0", "1.5.0", "1.4.0", "1.3.0", "1.2.0", "1.1.0", "1.0.0"
    ]
    static let requiredSections: [String] = ["### Added", "### Changed", "### Fixed", "### CI run"]
    static let requiredBuildToken = "build 32"
    static let requiredVersionHeading = "## [1.20.0]"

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
