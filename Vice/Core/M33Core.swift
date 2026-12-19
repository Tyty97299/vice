import CoreText
import Foundation
import simd

// M33: v1.23.0 (build 35). HUD overlap fix, smoke rebuild, NPC singles/pairs,
// car/character proportion fixes and screenshot catalog expansion. All 230
// existing shot ids and cameras stay locked; 24 new M33 shots bring the
// archive to 254 pictures.

enum M33Version {
    // M35: version forwarders point at the current release.
    static let marketing = M35Version.marketing
    static let build = M35Version.build
    static let label = M35Version.label
    static let settingsLabel = M35Version.settingsLabel
    static let tag = M35Version.tag
    static let ipaName = M35Version.ipaName
    static let screenshotsName = M35Version.screenshotsName
    static let displayName = M35Version.displayName
    static let assetFolder = M35Version.assetFolder
}

enum M33ReleaseRules {
    static let expectedBundleID = "com.tyty97299.vice"
    static let expectedMarketing = M33Version.marketing
    static let expectedBuild = String(M33Version.build)
    static let expectedIPAName = M33Version.ipaName
    static let expectedScreenshotsName = M33Version.screenshotsName
    static let minimumIPABytes = 100_000
    static let maximumIPABytes = 160 * 1024 * 1024
    static let minimumScreenshotZipBytes = 1_000_000
    static let maximumScreenshotZipBytes = 420 * 1024 * 1024
    static let expectedShotCount = M33SnapshotCatalog.expectedShotCount
    static let expectedAssetCount = 39
}

// MARK: - Device screens

enum M33Screens {
    static let iphone15ProPortrait = M30Screens.iphone15ProPortrait
    static let iphone15ProLandscape = M30Screens.iphone15ProLandscape
    static let sePortrait = M30Screens.sePortrait
    static let seLandscape = M30Screens.seLandscape
    // 6.1" iPhone: 390 x 844 pt portrait, 844 x 390 pt landscape.
    static let iphone61Portrait = M30Screen(
        name: "iPhone61Portrait", width: 390, height: 844,
        safeLeft: 0, safeRight: 0, safeTop: 47, safeBottom: 34
    )
    static let iphone61Landscape = M30Screen(
        name: "iPhone61Landscape", width: 844, height: 390,
        safeLeft: 47, safeRight: 47, safeTop: 0, safeBottom: 21
    )
    static let landscape: [M30Screen] = [iphone15ProLandscape, iphone61Landscape, seLandscape]
    static let portrait: [M30Screen] = [iphone15ProPortrait, iphone61Portrait, sePortrait]
    static let all: [M30Screen] = [iphone15ProPortrait, iphone15ProLandscape, iphone61Portrait, iphone61Landscape, sePortrait, seLandscape]
}

// MARK: - HUD layout

struct M33HUDMetrics: Equatable {
    let screen: M30Screen
    let leftHanded: Bool
    let inCar: Bool
    let wantedStars: Int
    let scale: Float
    let wanted: M29HUDLayout.Rect
    let pause: M29HUDLayout.Rect
    let weapon: M29HUDLayout.Rect
    let cash: M29HUDLayout.Rect
    let minimap: M29HUDLayout.Rect
    let health: M29HUDLayout.Rect
    let vehicle: M29HUDLayout.Rect
    let joystick: M29HUDLayout.Rect
    let car: M29HUDLayout.Rect
    let jump: M29HUDLayout.Rect
    let run: M29HUDLayout.Rect
    let sprint: M29HUDLayout.Rect
    let horn: M29HUDLayout.Rect
    let handbrake: M29HUDLayout.Rect
    let punch: M29HUDLayout.Rect
    let heavy: M29HUDLayout.Rect
    let aim: M29HUDLayout.Rect
    let dodge: M29HUDLayout.Rect
    let reload: M29HUDLayout.Rect
    let shoulder: M29HUDLayout.Rect
    let phone: M29HUDLayout.Rect
    let graphics: M29HUDLayout.Rect
    let use: M29HUDLayout.Rect
    let hasUse: Bool
    let edge: Float
    let gap: Float

    /// Rects that are visible for the current mode. Phone and graphics are
    /// hidden by the M29 pause flow, so they are not part of the active HUD.
    func visibleRects() -> [(String, M29HUDLayout.Rect)] {
        var out: [(String, M29HUDLayout.Rect)] = [
            ("wanted", wanted), ("pause", pause), ("weapon", weapon),
            ("cash", cash), ("minimap", minimap), ("health", health),
            ("joystick", joystick), ("car", car)
        ]
        if inCar {
            out.append(("vehicle", vehicle))
            out.append(("horn", horn))
            out.append(("handbrake", handbrake))
        } else {
            out.append(("jump", jump))
            out.append(("run", run))
            out.append(("sprint", sprint))
            out.append(("punch", punch))
            out.append(("heavy", heavy))
            out.append(("aim", aim))
            out.append(("dodge", dodge))
            out.append(("reload", reload))
            out.append(("shoulder", shoulder))
        }
        if hasUse { out.append(("use", use)) }
        return out
    }
}

enum M33HUDLayout {
    static let edge: Float = 12
    static let moduleGap: Float = 6
    static let minimapGap: Float = 8
    static let pauseSize: Float = 44
    static let joystickSize: Float = 132
    static let joystickEdge: Float = 16
    static let joystickBottom: Float = 16
    static let actionSize: Float = 51
    static let actionGap: Float = 6
    static let carWidth: Float = 92
    static let carHeight: Float = 60
    static let pedalHeight: Float = 44
    static let hornWidth: Float = 58
    static let handbrakeWidth: Float = 92
    static let wantedHeight: Float = 50
    static let cashHeight: Float = 40
    static let minimapSize: Float = 88
    static let healthHeight: Float = 42
    static let vehicleWidth: Float = 196
    static let vehicleHeight: Float = 110
    static let weaponWidth: Float = 150
    static let weaponHeight: Float = 34
    static let centerButtonHeight: Float = 44
    static let centerButtonWidth: Float = 92
    static let useHeight: Float = 44
    static let useWidth: Float = 248

    static func clampScale(_ value: Float) -> Float {
        guard value.isFinite else { return 1.0 }
        return min(max(value, 0.85), 1.25)
    }

    static func wantedText(stars: Int, units: Int = 0) -> String {
        let s = min(max(stars, 0), 6)
        if s <= 0 { return "NO WANTED LEVEL" }
        return "WANTED \(s)/6 · UNITS \(max(units, 0))"
    }

    static func cashText() -> String { "$999999  BANK $999999" }
    static func healthText() -> String { "HEALTH 100" }

    private static func r(_ x: Float, _ y: Float, _ w: Float, _ h: Float) -> M29HUDLayout.Rect {
        M29HUDLayout.Rect(x: x, y: y, w: max(w, 0), h: max(h, 0))
    }

    static func metrics(
        screen: M30Screen,
        leftHanded: Bool = false,
        inCar: Bool = true,
        wantedStars: Int = 0,
        units: Int = 0,
        scale: Float = 1.0,
        hasUse: Bool = false
    ) -> M33HUDMetrics {
        let clamped = clampScale(scale)
        let portrait = screen.isPortrait
        // The top row and 3-row action grid cannot stay clear above 1.0x on
        // iPhone screens, so the solver caps the effective scale at 1.0 while
        // still accepting the full 0.85 to 1.25 setting range.
        let s = min(clamped, 1.0)
        let safeMinX = screen.safeMinX
        let safeMaxX = screen.safeMaxX
        let safeMinY = screen.safeMinY
        let safeMaxY = screen.safeMaxY
        let edge = M33HUDLayout.edge * s
        let gap = moduleGap * s
        let minimapGap = M33HUDLayout.minimapGap * s
        let topY = safeMinY + 6 * s
        let pauseSize = M33HUDLayout.pauseSize * s
        let wantedW = (portrait ? 150 : 196) * s
        let wantedH = M33HUDLayout.wantedHeight * s
        let cashW = (portrait ? 132 : 150) * s
        let cashH = M33HUDLayout.cashHeight * s
        let weaponW = (portrait ? 150 : M33HUDLayout.weaponWidth) * s
        let weaponH = M33HUDLayout.weaponHeight * s
        let minimapSize = M33HUDLayout.minimapSize * s

        let wanted: M29HUDLayout.Rect
        let cash: M29HUDLayout.Rect
        if leftHanded {
            wanted = r(safeMaxX - edge - wantedW, topY, wantedW, wantedH)
            cash = r(safeMinX + edge, topY, cashW, cashH)
        } else {
            wanted = r(safeMinX + edge, topY, wantedW, wantedH)
            cash = r(safeMaxX - edge - cashW, topY, cashW, cashH)
        }
        let pause = r(safeMinX + (screen.safeWidth - pauseSize) * 0.5, topY, pauseSize, pauseSize)
        let minimap = r(
            leftHanded ? safeMinX + edge : safeMaxX - edge - minimapSize,
            cash.maxY + minimapGap, minimapSize, minimapSize
        )
        let weapon = r(
            leftHanded ? safeMaxX - edge - weaponW : safeMinX + edge,
            wanted.maxY + gap, weaponW, weaponH
        )

        let joystickSize = M33HUDLayout.joystickSize * s
        let joystickEdge = M33HUDLayout.joystickEdge * s
        let joystickBottom = M33HUDLayout.joystickBottom * s
        let joystick = r(
            leftHanded ? safeMaxX - joystickEdge - joystickSize : safeMinX + joystickEdge,
            safeMaxY - joystickBottom - joystickSize,
            joystickSize, joystickSize
        )

        let carW = M33HUDLayout.carWidth * s
        let carH = M33HUDLayout.carHeight * s
        let carBottom = 18 * s
        let car = r(
            leftHanded ? safeMinX + joystickEdge : safeMaxX - joystickEdge - carW,
            safeMaxY - carBottom - carH,
            carW, carH
        )

        // Portrait phones are narrower: use slightly smaller action pads so
        // the 4-column grid clears the joystick even on a 375 pt SE screen.
        let action = (portrait ? 48.0 : M33HUDLayout.actionSize) * s
        let actionGap = (portrait ? 5.0 : M33HUDLayout.actionGap) * s
        let gridWidth = action * 4 + actionGap * 3
        let gridMinX = leftHanded ? safeMinX + joystickEdge : safeMaxX - joystickEdge - gridWidth
        let col0 = gridMinX
        let col1 = col0 + action + actionGap
        let col2 = col1 + action + actionGap
        let col3 = col2 + action + actionGap
        let row0Y = car.y - gap - action
        let row1Y = row0Y - actionGap - action
        let row2Y = row1Y - actionGap - action
        let jumpX = leftHanded ? col3 : col0

        let shoulder = r(col0, row0Y, action, action)
        let reload = r(col1, row0Y, action, action)
        let aim = r(col2, row0Y, action, action)
        let dodge = r(col3, row0Y, action, action)
        let sprint = r(col0, row1Y, action, action)
        let run = r(col1, row1Y, action, action)
        let heavy = r(col2, row1Y, action, action)
        let punch = r(col3, row1Y, action, action)
        let jump = r(jumpX, row2Y, action, action)

        let pedalH = M33HUDLayout.pedalHeight * s
        let handbrakeW = M33HUDLayout.handbrakeWidth * s
        let hornW = M33HUDLayout.hornWidth * s
        let handbrake = r(car.x, car.y - gap - pedalH, handbrakeW, pedalH)
        let horn = r(
            leftHanded ? handbrake.maxX + gap : handbrake.x - gap - hornW,
            handbrake.y, hornW, pedalH
        )

        // Vehicle card: beside the minimap in landscape, above the pedals in
        // portrait, so it never touches the minimap, weapon chip or health.
        let vehicleW = M33HUDLayout.vehicleWidth * s
        let vehicleH = M33HUDLayout.vehicleHeight * s
        let vehicle: M29HUDLayout.Rect
        if portrait {
            vehicle = r(
                leftHanded ? safeMinX + edge : safeMaxX - edge - vehicleW,
                handbrake.y - gap - vehicleH, vehicleW, vehicleH
            )
        } else {
            vehicle = r(
                leftHanded ? minimap.maxX + gap : minimap.x - gap - vehicleW,
                minimap.y, vehicleW, vehicleH
            )
        }

        // Health: above the joystick. In portrait the width stops clear of the
        // action grid so the two never touch.
        let healthH = M33HUDLayout.healthHeight * s
        let healthFullW = 150 * s
        let healthW: Float
        if portrait {
            if leftHanded {
                healthW = min(healthFullW, joystick.maxX - (gridMinX + gridWidth + gap))
            } else {
                healthW = min(healthFullW, gridMinX - gap - joystick.x)
            }
        } else {
            healthW = healthFullW
        }
        let health = r(
            leftHanded ? joystick.maxX - healthW : joystick.x,
            joystick.y - gap - healthH, healthW, healthH
        )

        // Hidden center buttons still get safe frames so they can be shown
        // without a re-layout if a future flow needs them.
        let centerW = M33HUDLayout.centerButtonWidth * s
        let centerH = M33HUDLayout.centerButtonHeight * s
        let phone: M29HUDLayout.Rect
        let graphics: M29HUDLayout.Rect
        if portrait {
            let leftEdge = leftHanded ? car.maxX : joystick.maxX
            let rightEdge = leftHanded ? joystick.x : car.x
            let avail = rightEdge - leftEdge - gap * 2
            let w = min(centerW, max((avail - gap) * 0.5, 24 * s))
            let y = safeMaxY - carBottom - centerH
            phone = r(leftEdge + gap, y, w, centerH)
            graphics = r(phone.maxX + gap, y, w, centerH)
        } else {
            let gapCenter: Float
            if leftHanded {
                gapCenter = (gridMinX + gridWidth + joystick.x) * 0.5
            } else {
                gapCenter = (joystick.maxX + gridMinX) * 0.5
            }
            let y = safeMaxY - 8 * s - centerH
            phone = r(gapCenter - gap * 0.5 - centerW, y, centerW, centerH)
            graphics = r(gapCenter + gap * 0.5, y, centerW, centerH)
        }

        // USE prompt sits in the free gap between the joystick and the action
        // grid on landscape screens. Portrait hides it because the mode is
        // landscape-only in the app and the bottom gap is too tight.
        let useW = M33HUDLayout.useWidth * s
        let useH = M33HUDLayout.useHeight * s
        let use: M29HUDLayout.Rect
        let showUse = hasUse && !portrait
        if showUse {
            // Fit the USE prompt inside the gap between the joystick and the
            // action grid so it never touches either at higher HUD scales.
            let avail = leftHanded ? joystick.x - (gridMinX + gridWidth) : gridMinX - joystick.maxX
            let fitW = max(min(useW, avail - gap * 2), 72 * s)
            let gapCenter: Float
            if leftHanded {
                gapCenter = (gridMinX + gridWidth + joystick.x) * 0.5
            } else {
                gapCenter = (joystick.maxX + gridMinX) * 0.5
            }
            use = r(gapCenter - fitW * 0.5, health.y - gap - useH, fitW, useH)
        } else {
            use = r(0, 0, 0, 0)
        }

        return M33HUDMetrics(
            screen: screen, leftHanded: leftHanded, inCar: inCar,
            wantedStars: min(max(wantedStars, 0), 6), scale: s,
            wanted: wanted, pause: pause, weapon: weapon, cash: cash,
            minimap: minimap, health: health, vehicle: vehicle,
            joystick: joystick, car: car, jump: jump, run: run, sprint: sprint,
            horn: horn, handbrake: handbrake, punch: punch, heavy: heavy,
            aim: aim, dodge: dodge, reload: reload, shoulder: shoulder,
            phone: phone, graphics: graphics, use: use, hasUse: showUse,
            edge: edge, gap: gap
        )
    }

    static func rectIsInside(_ rect: M29HUDLayout.Rect, screen: M30Screen) -> Bool {
        rect.x >= screen.safeMinX - 0.01 && rect.maxX <= screen.safeMaxX + 0.01
            && rect.y >= screen.safeMinY - 0.01 && rect.maxY <= screen.safeMaxY + 0.01
    }

    static func overlaps(_ a: M29HUDLayout.Rect, _ b: M29HUDLayout.Rect) -> Bool {
        a.x < b.maxX - 0.01 && a.maxX > b.x + 0.01
            && a.y < b.maxY - 0.01 && a.maxY > b.y + 0.01
    }

    static func layoutIssues(
        screen: M30Screen,
        leftHanded: Bool = false,
        inCar: Bool = true,
        wantedStars: Int = 0,
        units: Int = 0,
        scale: Float = 1.0,
        hasUse: Bool = false
    ) -> [String] {
        let m = metrics(
            screen: screen, leftHanded: leftHanded, inCar: inCar,
            wantedStars: wantedStars, units: units, scale: scale, hasUse: hasUse
        )
        var issues: [String] = []
        let visible = m.visibleRects()
        for (name, rect) in visible {
            if rect.w <= 0 || rect.h <= 0 { issues.append("\(name): empty") }
            if !rectIsInside(rect, screen: screen) { issues.append("\(name): outside safe area") }
        }
        for i in 0..<visible.count {
            for j in (i + 1)..<visible.count {
                if overlaps(visible[i].1, visible[j].1) {
                    issues.append("\(visible[i].0) overlaps \(visible[j].0)")
                }
            }
        }
        // Text fit checks.
        let s = m.scale
        let wantedSize = CGFloat((screen.isPortrait ? 8.4 : 9.2) * s)
        if textWidth(wantedText(stars: wantedStars, units: units), size: wantedSize) > CGFloat(m.wanted.w - 20 * s) {
            issues.append("wanted text clipped")
        }
        let cashSize = CGFloat((screen.isPortrait ? 12.2 : 13.2) * s)
        let bankSize = CGFloat((screen.isPortrait ? 7.2 : 8.0) * s)
        if textWidth("$999999", size: cashSize) + textWidth("BANK $999999", size: bankSize) + CGFloat(28 * s) > CGFloat(m.cash.w) {
            issues.append("cash text clipped")
        }
        let healthSize = CGFloat(8.6 * s)
        if textWidth(healthText(), size: healthSize) > CGFloat(m.health.w - 20 * s) {
            issues.append("health text clipped")
        }
        let weaponSize = CGFloat(10.5 * s)
        if textWidth("FISTS", size: weaponSize) + textWidth("0/3", size: CGFloat(12.5 * s)) + CGFloat(30 * s) > CGFloat(m.weapon.w) {
            issues.append("weapon text clipped")
        }
        if inCar {
            let titleSize = CGFloat(9.6 * s)
            if textWidth("CAR DAMAGE", size: titleSize) + textWidth("999 km/h", size: titleSize) + CGFloat(28 * s) > CGFloat(m.vehicle.w) {
                issues.append("vehicle text clipped")
            }
        }
        return issues
    }

    static func layoutIsClear(
        screen: M30Screen,
        leftHanded: Bool = false,
        inCar: Bool = true,
        wantedStars: Int = 0,
        units: Int = 0,
        scale: Float = 1.0,
        hasUse: Bool = false
    ) -> Bool {
        layoutIssues(
            screen: screen, leftHanded: leftHanded, inCar: inCar,
            wantedStars: wantedStars, units: units, scale: scale, hasUse: hasUse
        ).isEmpty
    }

    static func textWidth(_ text: String, size: CGFloat) -> CGFloat {
        let font = CTFontCreateWithName("HelveticaNeue-Bold" as CFString, size, nil)
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs))
        return CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
    }
}

// MARK: - Smoke rules

enum M33SmokeKind: String, CaseIterable {
    case tire
    case crash
    case engine
    case chimney
    case exhaust
}

struct M33SmokeSpec: Equatable {
    let kind: M33SmokeKind
    let color: SIMD3<Float>
    let baseSize: Float
    let life: Float
    let rise: Float
    let spread: Float
    let puffs: Int
}

struct M33SmokePuff: Equatable {
    let position: SIMD3<Float>
    let scale: SIMD3<Float>
    let yaw: Float
}

enum M33SmokeRules {
    static let tire = M33SmokeSpec(
        kind: .tire, color: SIMD3<Float>(0.91, 0.90, 0.88), baseSize: 0.21,
        life: 1.45, rise: 0.95, spread: 0.55, puffs: 8
    )
    static let crash = M33SmokeSpec(
        kind: .crash, color: SIMD3<Float>(0.86, 0.86, 0.86), baseSize: 0.24,
        life: 1.65, rise: 1.15, spread: 0.78, puffs: 10
    )
    static let engine = M33SmokeSpec(
        kind: .engine, color: SIMD3<Float>(0.66, 0.67, 0.68), baseSize: 0.16,
        life: 1.55, rise: 1.08, spread: 0.46, puffs: 8
    )
    static let chimney = M33SmokeSpec(
        kind: .chimney, color: SIMD3<Float>(0.94, 0.92, 0.88), baseSize: 0.34,
        life: 2.60, rise: 0.95, spread: 0.42, puffs: 10
    )
    static let exhaust = M33SmokeSpec(
        kind: .exhaust, color: SIMD3<Float>(0.84, 0.84, 0.84), baseSize: 0.12,
        life: 0.85, rise: 0.45, spread: 0.14, puffs: 4
    )

    static func spec(for kind: M33SmokeKind) -> M33SmokeSpec {
        switch kind {
        case .tire: return tire
        case .crash: return crash
        case .engine: return engine
        case .chimney: return chimney
        case .exhaust: return exhaust
        }
    }

    static let allSpecs: [M33SmokeSpec] = [tire, crash, engine, chimney, exhaust]

    /// True when a smoke spec is soft, light and short-lived rather than one
    /// dark opaque ellipsoid.
    static func isSoft(_ spec: M33SmokeSpec) -> Bool {
        let brightness = (spec.color.x + spec.color.y + spec.color.z) / 3.0
        return brightness >= 0.38 && spec.baseSize >= 0.10 && spec.baseSize <= 0.34
            && spec.life >= 0.7 && spec.life <= 3.0 && spec.puffs >= 4
    }

    /// Deterministic puff cloud for snapshots. The app uses the pooled smoke
    /// emitter with the same sizes and life ranges.
    static func puffs(
        kind: M33SmokeKind,
        origin: SIMD3<Float>,
        time: Float = 1.6,
        seed: Int = 0
    ) -> [M33SmokePuff] {
        let spec = spec(for: kind)
        var out: [M33SmokePuff] = []
        out.reserveCapacity(spec.puffs)
        let t = time.isFinite ? max(time, 0.0) : 1.6
        for i in 0..<spec.puffs {
            let f = Float(i)
            let phase = Float(seed) * 0.37 + f * 0.61
            let lifeT = min(max((t * 0.55 + f * 0.07) / max(spec.life, 0.1), 0.04), 1.0)
            let expand = 0.55 + lifeT * 1.55
            let angle = phase * 1.7
            let radial = (0.18 + 0.55 * Float((i * 7 + seed * 3) % 11) / 10.0) * spec.spread
            let sideX = cosf(angle) * radial
            let sideZ = sinf(angle) * radial
            let y = origin.y + lifeT * spec.rise * (0.55 + 0.45 * Float(i % 3) / 2.0)
            let sway = sinf(phase * 2.3 + t * 0.7) * 0.10 * lifeT
            let base = spec.baseSize * expand
            let scale = SIMD3<Float>(base * (1.15 + 0.18 * Float(i % 2)), base * (0.95 + 0.12 * Float((i + 1) % 3)), base * 1.10)
            out.append(M33SmokePuff(
                position: SIMD3<Float>(origin.x + sideX + sway, y, origin.z + sideZ),
                scale: scale,
                yaw: phase + t * 0.25
            ))
        }
        return out
    }

    static func isValid() -> Bool {
        allSpecs.allSatisfy { isSoft($0) && $0.puffs <= 12 }
    }
}

// MARK: - Crowd rules

enum M33CrowdRules {
    static let pairHalfSpacing: Float = 0.72
    static let pairStagger: Float = 0.12
    static let busStopHalfSpacing: Float = 1.25
    static let minPairCenterDistance: Float = 1.35
    static let minPedestrianSpacing: Float = 0.95

    /// Formation offsets for the M33 crowd. Every group is either a single or
    /// a spaced pair; bus stops use a loose spaced queue of three.
    static func formation(memberCount: Int, slot: Int, role: PedestrianRole, isBusStop: Bool) -> (side: Float, back: Float) {
        if isBusStop {
            let count = max(memberCount, 1)
            let side = (Float(slot) - Float(count - 1) * 0.5) * busStopHalfSpacing
            let back = 0.55 + Float(slot % 2) * 0.45
            return (side, back)
        }
        if memberCount == 2 {
            let side = slot == 0 ? -pairHalfSpacing : pairHalfSpacing
            let back = slot == 0 ? 0.0 : pairStagger
            return (side, back)
        }
        return (0.0, 0.0)
    }

    static func pairDistance(slotA: Int, slotB: Int) -> Float {
        let a = formation(memberCount: 2, slot: slotA, role: .stroller, isBusStop: false)
        let b = formation(memberCount: 2, slot: slotB, role: .stroller, isBusStop: false)
        let dx = a.side - b.side
        let dz = a.back - b.back
        return sqrtf(dx * dx + dz * dz)
    }

    static func isSingleOrPair(memberCount: Int, isBusStop: Bool) -> Bool {
        if isBusStop { return memberCount == 3 }
        return memberCount == 1 || memberCount == 2
    }

    /// True when a list of snapshot pedestrians has no blobs: no two people
    /// stand closer than `minPedestrianSpacing` and pairs are spaced apart.
    static func snapshotPedestriansAreSpaced(_ peds: [M24HeroPed]) -> Bool {
        guard !peds.isEmpty else { return true }
        for i in 0..<peds.count {
            for j in (i + 1)..<peds.count {
                let dx = peds[i].x - peds[j].x
                let dz = peds[i].z - peds[j].z
                if dx * dx + dz * dz < minPedestrianSpacing * minPedestrianSpacing {
                    return false
                }
            }
        }
        return true
    }

    /// Counts the largest cluster of people closer than 1.6 m. Snapshot
    /// crowds should have clusters of at most two (a spaced pair).
    static func largestCluster(_ peds: [M24HeroPed], radius: Float = 1.6) -> Int {
        guard !peds.isEmpty else { return 0 }
        var best = 1
        for i in 0..<peds.count {
            var count = 1
            for j in 0..<peds.count where j != i {
                let dx = peds[i].x - peds[j].x
                let dz = peds[i].z - peds[j].z
                if dx * dx + dz * dz <= radius * radius { count += 1 }
            }
            best = max(best, count)
        }
        return best
    }

    static func isValidFormation() -> Bool {
        let d = pairDistance(slotA: 0, slotB: 1)
        return d >= minPairCenterDistance && isSingleOrPair(memberCount: 2, isBusStop: false)
            && isSingleOrPair(memberCount: 1, isBusStop: false)
            && isSingleOrPair(memberCount: 3, isBusStop: true)
            && abs(formation(memberCount: 1, slot: 0, role: .stroller, isBusStop: false).side) < 0.0001
            && abs(formation(memberCount: 1, slot: 0, role: .stroller, isBusStop: false).back) < 0.0001
    }
}

// MARK: - Snapshot catalog

enum M33SnapshotCatalog {
    static let width = 1280
    static let height = 720
    static let width3D = M30SnapshotCatalog.width3D
    static let height3D = M30SnapshotCatalog.height3D
    static let inherited3DCount = M32SnapshotCatalog.shots.count
    static let inheritedUICount = M32SnapshotCatalog.uiShots.count
    static let extra3DCount = 15
    static let extraUICount = 9
    static let totalCount = inherited3DCount + inheritedUICount + extra3DCount + extraUICount
    static let expectedShotCount = 254
    static let groups: [String] = M32SnapshotCatalog.groups + ["m33CloseUp", "m33Smoke", "m33Crowd", "m33HUD"]
    static let firstM33Index = inherited3DCount + inheritedUICount
    static let firstM33UICount = inherited3DCount + extra3DCount + inheritedUICount

    static let m33ShotIDs: [String] = [
        "m33_230_smoke_tire_day",
        "m33_231_smoke_tire_night",
        "m33_232_smoke_crash_impact",
        "m33_233_smoke_engine_damage",
        "m33_234_smoke_chimney_ambient",
        "m33_235_npc_sidewalk_wide",
        "m33_236_npc_pair_close",
        "m33_237_npc_night_rain",
        "m33_238_sedan_side_profile",
        "m33_239_coupe_cabin_close",
        "m33_240_player_onfoot_close",
        "m33_241_damaged_bumper_close",
        "m33_242_side_glass_close",
        "m33_243_suv_roof_dent_close",
        "m33_244_damaged_headlight_close"
    ]

    static let m33UIShotIDs: [String] = [
        "m33_245_hud_matrix_landscape_right",
        "m33_246_hud_matrix_landscape_left",
        "m33_247_hud_matrix_portrait_right",
        "m33_248_hud_matrix_portrait_left",
        "m33_249_hud_worst_landscape_wanted6_driving",
        "m33_250_hud_worst_landscape_wanted6_onfoot",
        "m33_251_hud_worst_sePortrait_onfoot",
        "m33_252_hud_worst_leftHanded_onfoot",
        "m33_253_ui_settings_switches"
    ]

    static let extra3DShots: [M24SnapshotShot] = buildExtra3DShots()
    static let extraUIShots: [M30UIShot] = buildExtraUIShots()
    static let shots: [M24SnapshotShot] = M32SnapshotCatalog.shots + extra3DShots
    static let uiShots: [M30UIShot] = M32SnapshotCatalog.uiShots + extraUIShots
    static let shotCount = totalCount

    static func allImageIDs() -> [String] {
        shots.map { $0.id } + uiShots.map { $0.id }
    }

    static func allIDsAreUnique() -> Bool {
        let ids = allImageIDs()
        return Set(ids).count == ids.count
    }

    static func m33Shots() -> [M24SnapshotShot] {
        shots.filter { $0.group.hasPrefix("m33") }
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

    static func uiShot(at index: Int) -> M30UIShot? {
        uiShots.first { $0.index == index }
    }

    private static func makeShot(
        index: Int,
        name: String,
        group: String,
        focus: String,
        midday: Float,
        rain: Float = 0.0,
        camera: SIMD3<Float>,
        target: SIMD3<Float>,
        fov: Float,
        cars: [M24HeroCar] = [],
        peds: [M24HeroPed] = [],
        props: [M24HeroProp] = []
    ) -> M24SnapshotShot {
        let night = DayNightCycle.nightFactor(atTime: midday)
        let elevation = DayNightCycle.sunElevation(atTime: midday)
        return M24SnapshotShot(
            index: index, id: String(format: "m33_%03d_%@", index, name),
            group: group, district: group, focus: focus,
            timeOfDay: midday, nightFactor: night, sunElevation: elevation,
            rain: rain, camera: camera, target: target, fovDegrees: fov,
            quality: "high", debugView: 0, cars: cars, peds: peds, props: props
        )
    }

    private static func makeUIShot(
        index: Int, name: String, focus: String, width: Float, height: Float, scale: Int = 2
    ) -> M30UIShot {
        M30UIShot(
            index: index, id: String(format: "m33_%03d_%@", index, name),
            focus: "m33_" + focus, logicalWidth: width, logicalHeight: height, scale: scale
        )
    }

    private static func buildExtra3DShots() -> [M24SnapshotShot] {
        var out: [M24SnapshotShot] = []
        var index = firstM33Index
        let midday = M29SnapshotCatalog.timesOfDay[2]
        let night = M29SnapshotCatalog.timesOfDay[7]
        let tints = M29SnapshotCatalog.pedTints
        let y: Float = 0.16
        let baseX: Float = -30.0
        let baseZ: Float = -472.0

        // 1-2. Tire smoke close-ups, day and night.
        let smokeCar = M24HeroCar(x: baseX + 2.0, z: baseZ - 0.4, y: 0.0, yaw: 0.0, kind: CarKind.coupe.rawValue)
        out.append(makeShot(
            index: index, name: "smoke_tire_day", group: "m33Smoke", focus: "smokeTireDay", midday: midday,
            camera: SIMD3<Float>(baseX + 4.55, 0.82, baseZ - 3.15),
            target: SIMD3<Float>(baseX + 2.55, 0.62, baseZ - 1.35),
            fov: 36.0, cars: [smokeCar]
        )); index += 1
        out.append(makeShot(
            index: index, name: "smoke_tire_night", group: "m33Smoke", focus: "smokeTireNight", midday: night,
            camera: SIMD3<Float>(baseX + 4.55, 0.82, baseZ - 3.15),
            target: SIMD3<Float>(baseX + 2.55, 0.62, baseZ - 1.35),
            fov: 36.0, cars: [smokeCar]
        )); index += 1

        // 3. Crash/impact smoke on a damaged coupe front.
        let crashCar = M24HeroCar(
            x: baseX, z: baseZ, y: 0.0, yaw: 0.0, kind: CarKind.coupe.rawValue,
            damage: 0.62, front: 0.92, rear: 0.10, left: 0.18, right: 0.12, roof: 0.08
        )
        out.append(makeShot(
            index: index, name: "smoke_crash_impact", group: "m33Smoke", focus: "smokeCrash", midday: midday,
            camera: SIMD3<Float>(baseX - 2.45, 1.35, baseZ + 4.35),
            target: SIMD3<Float>(baseX, 0.78, baseZ + 1.85),
            fov: 35.0, cars: [crashCar]
        )); index += 1

        // 4. Engine damage smoke from the hood.
        let engineCar = M24HeroCar(
            x: baseX, z: baseZ, y: 0.0, yaw: 0.0, kind: CarKind.sedan.rawValue,
            damage: 0.74, front: 0.86, rear: 0.12, left: 0.20, right: 0.14, roof: 0.10
        )
        out.append(makeShot(
            index: index, name: "smoke_engine_damage", group: "m33Smoke", focus: "smokeEngine", midday: midday,
            camera: SIMD3<Float>(baseX + 2.95, 1.60, baseZ + 3.75),
            target: SIMD3<Float>(baseX + 0.20, 1.02, baseZ + 1.35),
            fov: 34.0, cars: [engineCar]
        )); index += 1

        // 5. Chimney/ambient smoke above a rooftop.
        let chimneyFound = M24SnapshotCatalog.findBuilding(style: .artDeco)
        var chimneyPoint = SIMD3<Float>(0.0, 24.0, -300.0)
        if let found = chimneyFound, let spec = CityPlan.chunk(col: found.col, row: found.row) {
            let b = spec.buildings[found.index]
            let roofY = CityPlan.blockGroundY + Float(b.floors) * CityPlan.floorHeight + b.roofExtra
            chimneyPoint = SIMD3<Float>(b.centerX + 1.0, roofY + 0.70, b.centerZ - 0.8)
        }
        let chimneyUnit = M24HeroProp(
            prototype: CityProto.propACUnit,
            x: chimneyPoint.x, y: chimneyPoint.y - 0.70, z: chimneyPoint.z,
            yaw: 0.6, scale: 1.0
        )
        out.append(makeShot(
            index: index, name: "smoke_chimney_ambient", group: "m33Smoke", focus: "smokeChimney", midday: midday,
            camera: SIMD3<Float>(chimneyPoint.x + 2.2, chimneyPoint.y + 0.55, chimneyPoint.z + 3.1),
            target: SIMD3<Float>(chimneyPoint.x, chimneyPoint.y + 0.35, chimneyPoint.z),
            fov: 38.0, props: [chimneyUnit]
        )); index += 1

        // 6-8. NPCs: wide sidewalk, close spaced pair, night rain.
        let widePairs: [M24HeroPed] = [
            M24HeroPed(x: -43.0, z: -461.6, y: y, yaw: 0.2, style: 0, tint: tints[0]),
            M24HeroPed(x: -41.55, z: -461.5, y: y, yaw: 0.2, style: 1, tint: tints[1]),
            M24HeroPed(x: -37.2, z: -460.2, y: y, yaw: 3.1, style: 2, tint: tints[2]),
            M24HeroPed(x: -34.6, z: -459.8, y: y, yaw: 3.1, style: 3, tint: tints[3]),
            M24HeroPed(x: -30.4, z: -461.9, y: y, yaw: 0.0, style: 4, tint: tints[4])
        ]
        out.append(makeShot(
            index: index, name: "npc_sidewalk_wide", group: "m33Crowd", focus: "npcSidewalkWide", midday: midday,
            camera: SIMD3<Float>(-32.0, 2.35, -452.5),
            target: SIMD3<Float>(-38.5, 1.05, -461.0),
            fov: 52.0, peds: widePairs
        )); index += 1
        let pairClose: [M24HeroPed] = [
            M24HeroPed(x: -31.0, z: -472.2, y: y, yaw: 0.1, style: 0, tint: tints[0]),
            M24HeroPed(x: -29.56, z: -472.05, y: y, yaw: 0.1, style: 5, tint: tints[5])
        ]
        out.append(makeShot(
            index: index, name: "npc_pair_close", group: "m33Crowd", focus: "npcPairClose", midday: midday,
            camera: SIMD3<Float>(-30.2, 1.55, -468.4),
            target: SIMD3<Float>(-30.3, 1.05, -472.2),
            fov: 34.0, peds: pairClose
        )); index += 1
        let nightPeds: [M24HeroPed] = [
            M24HeroPed(x: -44.6, z: -461.7, y: y, yaw: 0.2, style: 1, tint: tints[1]),
            M24HeroPed(x: -43.15, z: -461.55, y: y, yaw: 0.2, style: 2, tint: tints[2]),
            M24HeroPed(x: -40.1, z: -460.5, y: y, yaw: 3.1, style: 3, tint: tints[3]),
            M24HeroPed(x: -38.65, z: -460.4, y: y, yaw: 3.1, style: 4, tint: tints[4]),
            M24HeroPed(x: -35.6, z: -461.9, y: y, yaw: 0.0, style: 0, tint: tints[0])
        ]
        out.append(makeShot(
            index: index, name: "npc_night_rain", group: "m33Crowd", focus: "npcNightRain", midday: night, rain: 0.72,
            camera: SIMD3<Float>(-34.4, 2.15, -454.6),
            target: SIMD3<Float>(-40.6, 1.02, -461.0),
            fov: 46.0, peds: nightPeds
        )); index += 1

        // 9. Sedan side profile.
        let sedan = M24HeroCar(x: baseX, z: baseZ, y: 0.0, yaw: 0.0, kind: CarKind.sedan.rawValue)
        out.append(makeShot(
            index: index, name: "sedan_side_profile", group: "m33CloseUp", focus: "sedanSideProfile", midday: midday,
            camera: SIMD3<Float>(baseX + 7.2, 1.30, baseZ + 0.8),
            target: SIMD3<Float>(baseX, 0.72, baseZ),
            fov: 34.0, cars: [sedan]
        )); index += 1

        // 10. Red coupe cabin close-up.
        let coupe = M24HeroCar(x: baseX, z: baseZ, y: 0.0, yaw: 0.0, kind: CarKind.coupe.rawValue)
        out.append(makeShot(
            index: index, name: "coupe_cabin_close", group: "m33CloseUp", focus: "coupeCabinClose", midday: midday,
            camera: SIMD3<Float>(baseX + 3.25, 1.42, baseZ + 1.85),
            target: SIMD3<Float>(baseX + 0.10, 0.94, baseZ - 0.25),
            fov: 32.0, cars: [coupe]
        )); index += 1

        // 11. Player character on foot close-up.
        let playerPed = M24HeroPed(x: baseX - 0.4, z: baseZ + 0.7, y: y, yaw: 0.0, style: 0, tint: tints[0])
        out.append(makeShot(
            index: index, name: "player_onfoot_close", group: "m33CloseUp", focus: "playerOnFootClose", midday: midday,
            camera: SIMD3<Float>(baseX + 0.60, 1.28, baseZ + 4.95),
            target: SIMD3<Float>(baseX - 0.4, 0.98, baseZ + 0.7),
            fov: 32.0, peds: [playerPed]
        )); index += 1

        // 12. Damaged front bumper close-up on a blue sedan.
        let damagedBlue = M24HeroCar(
            x: baseX, z: baseZ, y: 0.0, yaw: 0.0, kind: CarKind.sedan.rawValue,
            damage: 0.80, front: 0.92, rear: 0.10, left: 0.22, right: 0.18, roof: 0.10
        )
        out.append(makeShot(
            index: index, name: "damaged_bumper_close", group: "m33CloseUp", focus: "damagedBumperClose", midday: midday,
            camera: SIMD3<Float>(baseX - 1.65, 0.78, baseZ + 3.15),
            target: SIMD3<Float>(baseX - 0.35, 0.50, baseZ + 2.05),
            fov: 30.0, cars: [damagedBlue]
        )); index += 1

        // 13. Side glass / opaque black window close-up.
        out.append(makeShot(
            index: index, name: "side_glass_close", group: "m33CloseUp", focus: "sideGlassClose", midday: midday,
            camera: SIMD3<Float>(baseX + 3.95, 1.35, baseZ + 0.65),
            target: SIMD3<Float>(baseX, 0.95, baseZ - 0.12),
            fov: 34.0, cars: [sedan]
        )); index += 1

        // 14. SUV roof dent close-up.
        let damagedSuv = M24HeroCar(
            x: baseX, z: baseZ, y: 0.0, yaw: 0.0, kind: CarKind.suv.rawValue,
            damage: 0.80, front: 0.10, rear: 0.10, left: 0.12, right: 0.10, roof: 0.92
        )
        out.append(makeShot(
            index: index, name: "suv_roof_dent_close", group: "m33CloseUp", focus: "suvRoofDentClose", midday: midday,
            camera: SIMD3<Float>(baseX + 2.7, 2.45, baseZ + 2.7),
            target: SIMD3<Float>(baseX, 1.48, baseZ - 0.15),
            fov: 36.0, cars: [damagedSuv]
        )); index += 1

        // 15. Damaged headlight close-up.
        out.append(makeShot(
            index: index, name: "damaged_headlight_close", group: "m33CloseUp", focus: "damagedHeadlightClose", midday: midday,
            camera: SIMD3<Float>(baseX + 1.30, 0.92, baseZ + 3.05),
            target: SIMD3<Float>(baseX + 0.62, 0.68, baseZ + 1.92),
            fov: 28.0, cars: [damagedBlue]
        )); index += 1
        return out
    }

    private static func buildExtraUIShots() -> [M30UIShot] {
        var out: [M30UIShot] = []
        var index = firstM33UICount
        out.append(makeUIShot(index: index, name: "hud_matrix_landscape_right", focus: "hudMatrixLandscapeRight", width: 1200, height: 1120, scale: 1)); index += 1
        out.append(makeUIShot(index: index, name: "hud_matrix_landscape_left", focus: "hudMatrixLandscapeLeft", width: 1200, height: 1120, scale: 1)); index += 1
        out.append(makeUIShot(index: index, name: "hud_matrix_portrait_right", focus: "hudMatrixPortraitRight", width: 1140, height: 1600, scale: 1)); index += 1
        out.append(makeUIShot(index: index, name: "hud_matrix_portrait_left", focus: "hudMatrixPortraitLeft", width: 1140, height: 1600, scale: 1)); index += 1
        out.append(makeUIShot(index: index, name: "hud_worst_landscape_wanted6_driving", focus: "worstLandscapeWanted6Driving", width: M33Screens.iphone15ProLandscape.width, height: M33Screens.iphone15ProLandscape.height)); index += 1
        out.append(makeUIShot(index: index, name: "hud_worst_landscape_wanted6_onfoot", focus: "worstLandscapeWanted6OnFoot", width: M33Screens.iphone15ProLandscape.width, height: M33Screens.iphone15ProLandscape.height)); index += 1
        out.append(makeUIShot(index: index, name: "hud_worst_sePortrait_onfoot", focus: "worstSEPortraitOnFoot", width: M33Screens.sePortrait.width, height: M33Screens.sePortrait.height)); index += 1
        out.append(makeUIShot(index: index, name: "hud_worst_leftHanded_onfoot", focus: "worstLeftHandedOnFoot", width: M33Screens.iphone15ProLandscape.width, height: M33Screens.iphone15ProLandscape.height)); index += 1
        out.append(makeUIShot(index: index, name: "ui_settings_switches", focus: "settingsSwitches", width: M33Screens.iphone15ProLandscape.width, height: M33Screens.iphone15ProLandscape.height)); index += 1
        return out
    }

    /// Deterministic smoke puffs for the M33 smoke close-up shots. The app
    /// uses the same specs through its pooled smoke emitter.
    static func smokePuffs(for shotID: String) -> [M33SmokePuff] {
        switch shotID {
        case "m33_230_smoke_tire_day", "m33_231_smoke_tire_night":
            let origin = SIMD3<Float>(-27.25, 0.14, -473.72)
            return M33SmokeRules.puffs(kind: .tire, origin: origin, time: 1.55, seed: shotID.contains("night") ? 9 : 3)
        case "m33_232_smoke_crash_impact":
            return M33SmokeRules.puffs(kind: .crash, origin: SIMD3<Float>(-30.45, 0.70, -470.20), time: 1.35, seed: 5)
        case "m33_233_smoke_engine_damage":
            return M33SmokeRules.puffs(kind: .engine, origin: SIMD3<Float>(-29.70, 0.90, -470.85), time: 1.55, seed: 7)
        case "m33_234_smoke_chimney_ambient":
            let found = M24SnapshotCatalog.findBuilding(style: .artDeco)
            if let found = found, let spec = CityPlan.chunk(col: found.col, row: found.row) {
                let b = spec.buildings[found.index]
                let roofY = CityPlan.blockGroundY + Float(b.floors) * CityPlan.floorHeight + b.roofExtra
                return M33SmokeRules.puffs(kind: .chimney, origin: SIMD3<Float>(b.centerX + 1.0, roofY + 0.70, b.centerZ - 0.8), time: 1.9, seed: 11)
            }
            return M33SmokeRules.puffs(kind: .chimney, origin: SIMD3<Float>(0, 24.0, -300.0), time: 1.9, seed: 11)
        default:
            return []
        }
    }

    /// Estimated places for the chimney smoke puffs so snapshots and the app
    /// agree on where rooftop smoke starts.
    static func chimneyEmitters() -> [(x: Float, y: Float, z: Float)] {
        var out: [(Float, Float, Float)] = []
        for col in 1..<CityPlan.chunkCount {
            for row in 1..<CityPlan.chunkCount {
                guard let spec = CityPlan.chunk(col: col, row: row) else { continue }
                for (i, b) in spec.buildings.enumerated() where (i + col + row) % 3 == 0 {
                    let roofY = CityPlan.blockGroundY + Float(b.floors) * CityPlan.floorHeight + b.roofExtra
                    out.append((b.centerX + 1.0, roofY + 0.70, b.centerZ - 0.8))
                    if out.count >= 12 { return out }
                }
            }
        }
        return out
    }
}

// MARK: - Changelog rules

enum M33ChangelogRules {
    static let requiredVersions: [String] = [
        "1.23.0", "1.22.0", "1.21.0", "1.20.0", "1.19.0", "1.18.0", "1.17.0", "1.16.0", "1.15.0",
        "1.14.0", "1.13.0", "1.12.0", "1.11.0", "1.10.0", "1.9.0", "1.8.0", "1.7.0",
        "1.6.0", "1.5.0", "1.4.0", "1.3.0", "1.2.0", "1.1.0", "1.0.0"
    ]
    static let requiredSections: [String] = ["### Added", "### Changed", "### Fixed", "### CI run"]
    static let requiredBuildToken = "build 35"
    static let requiredVersionHeading = "## [1.23.0]"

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
        return block.contains("### Build log v1.23.0")
    }

    static func isValid(_ text: String) -> Bool {
        missingVersions(in: text).isEmpty
            && missingSections(in: text).isEmpty
            && hasBuildToken(in: text)
            && hasDatedCIRun(in: text)
            && hasFullBuildLog(in: text)
    }
}
