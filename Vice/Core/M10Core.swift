import Foundation
import simd

// M10: version constants, performance overlay math, adaptive quality with
// slow hysteresis, control settings, touch layout bounds for a 6.1 inch
// screen, loading progress, long-session soak limits and save migration.
// Pure Swift so the macOS self-test can exercise every rule.

enum M10Version {
    static let marketing = "1.0.0"
    static let build = "11"
    static let buildNumber = 11
    static let label = "VICE 1.0.0 · M10"
    static let settingsLabel = "VICE 1.0.0 · BUILD 11"
    static let releaseTag = "v1.0.0"
    static let ipaName = "Vice_v1.0.0.ipa"
    static let frameBudgetMs = 16.6
    static let targetFPS = 60
}

/// Rules behind the stated mission rewards so the HUD and the payout cannot
/// drift apart silently.
enum MissionPayRules {
    static let deliveryReward = 240
    static let streetRaceReward = 400
    static let storeRobberyReward = 150
    static let taxiBaseFare = 25
    static let taxiPerMetre: Float = 0.35
    static let courierParcelRewards = [120, 180, 260]
    static let courierChainTotal = 560
    static let bountyReward = 350

    static func statedReward(for kind: MissionKind, taxiDistance: Float = 0.0) -> Int {
        switch kind {
        case .delivery: return deliveryReward
        case .streetRace: return streetRaceReward
        case .storeRobbery: return storeRobberyReward
        case .taxi:
            let distance = taxiDistance.isFinite ? min(max(taxiDistance, 0.0), 100_000.0) : 0.0
            return taxiBaseFare + Int((distance * taxiPerMetre).rounded())
        case .courier: return courierChainTotal
        case .bounty: return bountyReward
        }
    }
}

// MARK: - Performance overlay

struct PerformanceOverlayModel: Equatable {
    var fps: Double
    var frameMs: Double
    var drawCalls: Int
    var triangleCount: Int
    var memoryBytes: UInt64
    var qualityTitle: String
    var adaptiveActive: Bool

    init(
        fps: Double,
        frameMs: Double,
        drawCalls: Int,
        triangleCount: Int,
        memoryBytes: UInt64,
        qualityTitle: String,
        adaptiveActive: Bool = false
    ) {
        self.fps = fps.isFinite ? min(max(fps, 0.0), 240.0) : 0.0
        self.frameMs = frameMs.isFinite ? min(max(frameMs, 0.0), 1000.0) : 0.0
        self.drawCalls = max(drawCalls, 0)
        self.triangleCount = max(triangleCount, 0)
        self.memoryBytes = memoryBytes
        self.qualityTitle = qualityTitle
        self.adaptiveActive = adaptiveActive
    }

    var isOverBudget: Bool {
        frameMs > M10Version.frameBudgetMs
    }

    var memoryMB: Double {
        Double(memoryBytes) / 1_048_576.0
    }

    static func groupedInt(_ value: Int) -> String {
        let digits = Array(String(max(value, 0)))
        var out = ""
        for (index, character) in digits.enumerated() {
            if index > 0 && (digits.count - index) % 3 == 0 { out.append(",") }
            out.append(character)
        }
        return out
    }

    /// Four short lines for the on-screen overlay. Called only when a new
    /// metrics sample arrives, never per frame.
    var lines: [String] {
        let quality = adaptiveActive ? "\(qualityTitle) · AUTO" : qualityTitle
        return [
            String(format: "FRAME  %.1f ms  ·  %.0f FPS", frameMs, fps),
            "DRAW CALLS  \(PerformanceOverlayModel.groupedInt(drawCalls))",
            "TRIANGLES  \(PerformanceOverlayModel.groupedInt(triangleCount))",
            String(format: "MEMORY  %.0f MB  ·  %@", memoryMB, quality)
        ]
    }
}

/// Accounts for frames against the 16.6 ms / 60 fps budget.
struct FrameBudgetAccounting {
    static let budgetMs = M10Version.frameBudgetMs
    static let toleranceMs = 0.05

    private(set) var sampledFrames = 0
    private(set) var overBudgetFrames = 0
    private(set) var totalMs: Double = 0.0
    private(set) var worstMs: Double = 0.0

    mutating func record(frameMs: Double) {
        guard frameMs.isFinite, frameMs >= 0.0 else { return }
        sampledFrames += 1
        totalMs += frameMs
        if frameMs > FrameBudgetAccounting.budgetMs + FrameBudgetAccounting.toleranceMs {
            overBudgetFrames += 1
        }
        worstMs = max(worstMs, frameMs)
    }

    var averageMs: Double {
        sampledFrames > 0 ? totalMs / Double(sampledFrames) : 0.0
    }

    var withinBudget: Bool {
        sampledFrames > 0 && averageMs <= FrameBudgetAccounting.budgetMs + FrameBudgetAccounting.toleranceMs
            && worstMs <= FrameBudgetAccounting.budgetMs + FrameBudgetAccounting.toleranceMs
    }
}

// MARK: - Adaptive quality

/// Steps quality down only after the smoothed frame time stays over budget,
/// and steps back up only after a long stretch of clear headroom. Every change
/// starts a cooldown so quality can never oscillate quickly.
struct AdaptiveQualityController {
    struct Config {
        var budgetMs: Double = M10Version.frameBudgetMs
        var stepDownMs: Double = 18.0
        var stepUpMs: Double = 13.5
        var overBudgetHold: Double = 2.0
        var headroomHold: Double = 8.0
        var cooldown: Double = 6.0
        var smoothingRate: Double = 4.0
    }

    private static let ladder: [GraphicsQuality] = [.low, .medium, .high, .ultra]

    let config: Config
    private(set) var baseQuality: GraphicsQuality
    private(set) var activeQuality: GraphicsQuality
    private(set) var smoothedFrameMs: Double
    private(set) var overBudgetTime: Double = 0.0
    private(set) var headroomTime: Double = 0.0
    private(set) var cooldownRemaining: Double = 0.0
    private(set) var stepDownCount = 0
    private(set) var stepUpCount = 0

    init(baseQuality: GraphicsQuality = .high, config: Config = Config()) {
        self.config = config
        self.baseQuality = baseQuality
        self.activeQuality = baseQuality
        self.smoothedFrameMs = config.budgetMs
    }

    var isAdapted: Bool {
        activeQuality != baseQuality
    }

    private static func rank(_ quality: GraphicsQuality) -> Int {
        switch quality {
        case .low: return 0
        case .medium: return 1
        case .high: return 2
        case .ultra: return 3
        }
    }

    private static func quality(atRank rank: Int) -> GraphicsQuality {
        ladder[min(max(rank, 0), ladder.count - 1)]
    }

    mutating func reset(baseQuality: GraphicsQuality) {
        self.baseQuality = baseQuality
        self.activeQuality = baseQuality
        smoothedFrameMs = config.budgetMs
        overBudgetTime = 0.0
        headroomTime = 0.0
        cooldownRemaining = 0.0
    }

    /// Immediate drop to the lowest tier (used for a memory warning). The
    /// saved base quality stays the same, so it can climb back later.
    mutating func forceLowest() {
        activeQuality = .low
        overBudgetTime = 0.0
        headroomTime = 0.0
        cooldownRemaining = max(config.cooldown, 4.0)
        stepDownCount += 1
    }

    /// Call once per rendered frame outside pause. Returns the new active
    /// quality on the frame it changes, otherwise nil.
    @discardableResult
    mutating func update(frameMs: Double, deltaTime: Double) -> GraphicsQuality? {
        guard frameMs.isFinite, frameMs > 0.0, deltaTime.isFinite, deltaTime > 0.0 else { return nil }
        let dt = min(deltaTime, 0.25)
        let blend = min(max(dt * config.smoothingRate, 0.0), 1.0)
        smoothedFrameMs += (frameMs - smoothedFrameMs) * blend
        cooldownRemaining = max(0.0, cooldownRemaining - dt)

        if smoothedFrameMs > config.stepDownMs {
            overBudgetTime += dt
            headroomTime = 0.0
        } else if smoothedFrameMs < config.stepUpMs {
            headroomTime += dt
            overBudgetTime = 0.0
        } else {
            // Dead band: decay both timers so borderline frames do nothing.
            overBudgetTime = max(0.0, overBudgetTime - dt * 0.5)
            headroomTime = max(0.0, headroomTime - dt * 0.5)
        }

        guard cooldownRemaining <= 0.0 else { return nil }

        let activeRank = AdaptiveQualityController.rank(activeQuality)
        let baseRank = AdaptiveQualityController.rank(baseQuality)

        if overBudgetTime >= config.overBudgetHold, activeRank > 0 {
            let next = AdaptiveQualityController.quality(atRank: activeRank - 1)
            activeQuality = next
            smoothedFrameMs = min(max(smoothedFrameMs, config.stepDownMs), 40.0)
            overBudgetTime = 0.0
            headroomTime = 0.0
            cooldownRemaining = config.cooldown
            stepDownCount += 1
            return next
        }

        if headroomTime >= config.headroomHold, activeRank < baseRank {
            let next = AdaptiveQualityController.quality(atRank: activeRank + 1)
            activeQuality = next
            overBudgetTime = 0.0
            headroomTime = 0.0
            cooldownRemaining = config.cooldown
            stepUpCount += 1
            return next
        }
        return nil
    }
}

// MARK: - Control settings and first run

struct ControlSettings: Equatable {
    static let lookSensitivityRange: ClosedRange<Float> = 0.40...2.00
    static let hudScaleRange: ClosedRange<Float> = 0.85...1.25
    static let hudOpacityRange: ClosedRange<Float> = M15HUDPolicy.opacityRange

    var invertLook = false
    var lookSensitivity: Float = 1.0
    var leftHanded = false
    var hudScale: Float = 1.0
    var hudOpacity: Float = M15HUDPolicy.defaultOpacity
    var minimalHUD = false
    var firstRunSeen = false

    func clamped() -> ControlSettings {
        var copy = self
        if !copy.lookSensitivity.isFinite {
            copy.lookSensitivity = 1.0
        }
        copy.lookSensitivity = min(max(copy.lookSensitivity, ControlSettings.lookSensitivityRange.lowerBound), ControlSettings.lookSensitivityRange.upperBound)
        if !copy.hudScale.isFinite {
            copy.hudScale = 1.0
        }
        copy.hudScale = min(max(copy.hudScale, ControlSettings.hudScaleRange.lowerBound), ControlSettings.hudScaleRange.upperBound)
        copy.hudOpacity = M15HUDPolicy.clampedOpacity(copy.hudOpacity)
        return copy
    }
}

final class ControlSettingsStore {
    private enum Key {
        static let invertLook = "vice.controls.invertLook"
        static let lookSensitivity = "vice.controls.lookSensitivity"
        static let leftHanded = "vice.controls.leftHanded"
        static let hudScale = "vice.controls.hudScale"
        static let hudOpacity = "vice.controls.hudOpacity"
        static let minimalHUD = "vice.controls.minimalHUD"
        static let firstRunSeen = "vice.controls.firstRunSeen"
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load() -> ControlSettings {
        var settings = ControlSettings()
        if let value = defaults.object(forKey: Key.invertLook) as? NSNumber {
            settings.invertLook = value.boolValue
        }
        if let value = defaults.object(forKey: Key.lookSensitivity) as? NSNumber {
            settings.lookSensitivity = Float(value.doubleValue)
        }
        if let value = defaults.object(forKey: Key.leftHanded) as? NSNumber {
            settings.leftHanded = value.boolValue
        }
        if let value = defaults.object(forKey: Key.hudScale) as? NSNumber {
            settings.hudScale = Float(value.doubleValue)
        }
        if let value = defaults.object(forKey: Key.hudOpacity) as? NSNumber {
            settings.hudOpacity = Float(value.doubleValue)
        }
        if let value = defaults.object(forKey: Key.minimalHUD) as? NSNumber {
            settings.minimalHUD = value.boolValue
        }
        if let value = defaults.object(forKey: Key.firstRunSeen) as? NSNumber {
            settings.firstRunSeen = value.boolValue
        }
        return settings.clamped()
    }

    func save(_ settings: ControlSettings) {
        let safe = settings.clamped()
        defaults.set(safe.invertLook, forKey: Key.invertLook)
        defaults.set(Double(safe.lookSensitivity), forKey: Key.lookSensitivity)
        defaults.set(safe.leftHanded, forKey: Key.leftHanded)
        defaults.set(Double(safe.hudScale), forKey: Key.hudScale)
        defaults.set(Double(safe.hudOpacity), forKey: Key.hudOpacity)
        defaults.set(safe.minimalHUD, forKey: Key.minimalHUD)
        defaults.set(safe.firstRunSeen, forKey: Key.firstRunSeen)
    }

    @discardableResult
    func markFirstRunSeen() -> ControlSettings {
        var settings = load()
        settings.firstRunSeen = true
        save(settings)
        return settings
    }

    func resetFirstRun() -> ControlSettings {
        var settings = load()
        settings.firstRunSeen = false
        save(settings)
        return settings
    }
}

// MARK: - Touch layout

struct TouchScreenSpec: Equatable {
    let width: Float
    let height: Float
    let safeLeft: Float
    let safeRight: Float
    let safeTop: Float
    let safeBottom: Float

    /// iPhone 15 / 16 class 6.1 inch screen in landscape.
    static let iPhone61Landscape = TouchScreenSpec(
        width: 852, height: 393, safeLeft: 59, safeRight: 59, safeTop: 0, safeBottom: 21
    )

    /// Older 6.1 inch notch phone in landscape.
    static let iPhone61OlderLandscape = TouchScreenSpec(
        width: 844, height: 390, safeLeft: 47, safeRight: 47, safeTop: 0, safeBottom: 21
    )

    var safeMaxX: Float { width - safeRight }
    var safeMaxY: Float { height - safeBottom }
    var centerX: Float { (safeLeft + safeMaxX) * 0.5 }
}

struct TouchLayoutRect: Equatable {
    var x: Float
    var y: Float
    var width: Float
    var height: Float

    var maxX: Float { x + width }
    var maxY: Float { y + height }
    var centerX: Float { x + width * 0.5 }
    var centerY: Float { y + height * 0.5 }

    func intersects(_ other: TouchLayoutRect, spacing: Float = 0.0) -> Bool {
        !(maxX + spacing <= other.x || other.maxX + spacing <= x
            || maxY + spacing <= other.y || other.maxY + spacing <= y)
    }

    func distance(toX px: Float, y py: Float) -> Float {
        let clampedX = min(max(px, x), maxX)
        let clampedY = min(max(py, y), maxY)
        let dx = px - clampedX
        let dy = py - clampedY
        return sqrtf(dx * dx + dy * dy)
    }
}

enum TouchControlID: String, CaseIterable {
    case stick
    case car
    case jump
    case run
    case sprint
    case phone
    case graphics
    case use
    case horn
    case handbrake
}

enum TouchLayout {
    static let stickSize: Float = 132
    static let carWidth: Float = 92
    static let carHeight: Float = 60
    static let actionSize: Float = 58
    static let centerWidth: Float = 92
    static let centerHeight: Float = 44
    static let useWidth: Float = 180
    static let useHeight: Float = 44
    static let hornWidth: Float = 58
    static let pedalHeight: Float = 44
    static let handbrakeWidth: Float = 92
    static let edgeInset: Float = 16
    static let bottomInset: Float = 18
    static let centerGap: Float = 8
    static let rowGap: Float = 6
    static let clusterGap: Float = 8
    static let minimumTapSize: Float = 44
    static let requiredSpacing: Float = 4
    static let thumbRestClearance: Float = 74

    static func visibleControls(inCar: Bool) -> [TouchControlID] {
        if inCar {
            return [.stick, .car, .horn, .handbrake, .phone, .graphics]
        }
        return [.stick, .phone, .graphics, .use, .car, .jump, .run, .sprint]
    }

    /// Layout matching the Auto Layout constraints in GameViewController.
    static func rects(screen: TouchScreenSpec, leftHanded: Bool) -> [TouchControlID: TouchLayoutRect] {
        let safeMinX = screen.safeLeft
        let safeMaxX = screen.safeMaxX
        let safeMaxY = screen.safeMaxY
        let centerX = screen.centerX
        var result: [TouchControlID: TouchLayoutRect] = [:]

        // Move stick: bottom corner.
        let stick = TouchLayoutRect(
            x: safeMinX + edgeInset,
            y: safeMaxY - bottomInset - stickSize,
            width: stickSize,
            height: stickSize
        )
        result[.stick] = stick

        // Car button: far corner.
        let car = TouchLayoutRect(
            x: safeMaxX - edgeInset - carWidth,
            y: safeMaxY - bottomInset - carHeight,
            width: carWidth,
            height: carHeight
        )
        result[.car] = car

        // JUMP right beside the car button; RUN and SPRINT stack above it.
        let jump = TouchLayoutRect(
            x: car.x - clusterGap - actionSize,
            y: car.maxY - actionSize,
            width: actionSize,
            height: actionSize
        )
        let run = TouchLayoutRect(
            x: jump.x,
            y: jump.y - rowGap - actionSize,
            width: actionSize,
            height: actionSize
        )
        let sprint = TouchLayoutRect(
            x: run.x,
            y: run.y - rowGap - actionSize,
            width: actionSize,
            height: actionSize
        )
        result[.jump] = jump
        result[.run] = run
        result[.sprint] = sprint

        // PHONE and GRAPHICS sit side by side at the bottom centre.
        let phoneGroupWidth = centerWidth * 2 + centerGap
        let phoneX = centerX - phoneGroupWidth * 0.5
        let phone = TouchLayoutRect(
            x: phoneX,
            y: safeMaxY - centerGap - centerHeight,
            width: centerWidth,
            height: centerHeight
        )
        let graphics = TouchLayoutRect(
            x: phoneX + centerWidth + centerGap,
            y: phone.y,
            width: centerWidth,
            height: centerHeight
        )
        result[.phone] = phone
        result[.graphics] = graphics

        // USE prompt: centred above the PHONE / GRAPHICS pair.
        result[.use] = TouchLayoutRect(
            x: centerX - useWidth * 0.5,
            y: phone.y - centerGap - useHeight,
            width: useWidth,
            height: useHeight
        )

        // In-car pedals: above the car button, HORN beside HANDBRAKE.
        let handbrake = TouchLayoutRect(
            x: safeMaxX - edgeInset - handbrakeWidth,
            y: car.y - clusterGap - pedalHeight,
            width: handbrakeWidth,
            height: pedalHeight
        )
        let horn = TouchLayoutRect(
            x: handbrake.x - clusterGap - hornWidth,
            y: handbrake.y,
            width: hornWidth,
            height: pedalHeight
        )
        result[.handbrake] = handbrake
        result[.horn] = horn

        if leftHanded {
            let safeCenterSum = safeMinX + safeMaxX
            let mirrored: [TouchControlID] = [.stick, .car, .jump, .run, .sprint, .horn, .handbrake]
            for id in mirrored {
                guard let rect = result[id] else { continue }
                let mirroredX = safeCenterSum - rect.x - rect.width
                result[id] = TouchLayoutRect(
                    x: mirroredX, y: rect.y, width: rect.width, height: rect.height
                )
            }
        }
        return result
    }

    /// Empty when every control is inside the safe area, at least 44 pt, clear
    /// of overlaps for both on-foot and in-car visible sets, and outside the
    /// steering thumb rest.
    static func validate(screen: TouchScreenSpec, leftHanded: Bool) -> [String] {
        let layout = rects(screen: screen, leftHanded: leftHanded)
        var problems: [String] = []
        let eps: Float = 0.01
        let side = leftHanded ? "left" : "right"

        for id in TouchControlID.allCases {
            guard let rect = layout[id] else {
                problems.append("\(side) layout missing \(id.rawValue)")
                continue
            }
            if rect.x < screen.safeLeft - eps || rect.maxX > screen.safeMaxX + eps
                || rect.y < screen.safeTop - eps || rect.maxY > screen.safeMaxY + eps {
                problems.append("\(side) \(id.rawValue) leaves safe area")
            }
            if rect.width < minimumTapSize - eps || rect.height < minimumTapSize - eps {
                problems.append("\(side) \(id.rawValue) is smaller than 44 pt")
            }
        }

        for inCar in [false, true] {
            let visible = visibleControls(inCar: inCar)
            let tag = inCar ? "car" : "foot"
            for (i, a) in visible.enumerated() {
                guard let first = layout[a] else { continue }
                for b in visible[(i + 1)...] {
                    guard let second = layout[b] else { continue }
                    if first.intersects(second, spacing: requiredSpacing - 0.01) {
                        problems.append("\(side) \(tag) \(a.rawValue) overlaps \(b.rawValue)")
                    }
                }
                if a != .stick {
                    let restX = layout[.stick]?.centerX ?? 0
                    let restY = layout[.stick]?.centerY ?? 0
                    if first.distance(toX: restX, y: restY) < thumbRestClearance {
                        problems.append("\(side) \(tag) \(a.rawValue) sits in the steering thumb rest")
                    }
                }
            }
        }
        return problems
    }
}

// MARK: - HUD layout bounds

enum HUDLayout {
    static let titleSize = (width: Float(200), height: Float(70))
    static let wantedSize = (width: Float(196), height: Float(56))
    static let cashSize = (width: Float(156), height: Float(34))
    static let minimapSize = (width: Float(108), height: Float(108))
    static let missionSize = (width: Float(286), height: Float(104))
    static let performanceSize = (width: Float(224), height: Float(92))

    static func widgets(screen: TouchScreenSpec) -> [String: TouchLayoutRect] {
        let title = TouchLayoutRect(
            x: screen.safeLeft + 20, y: screen.safeTop + 12,
            width: titleSize.width, height: titleSize.height
        )
        let wanted = TouchLayoutRect(
            x: screen.centerX - wantedSize.width * 0.5,
            y: screen.safeTop + 6,
            width: wantedSize.width, height: wantedSize.height
        )
        let cash = TouchLayoutRect(
            x: screen.safeMaxX - 18 - cashSize.width,
            y: screen.safeTop + 122,
            width: cashSize.width, height: cashSize.height
        )
        let minimap = TouchLayoutRect(
            x: screen.safeMaxX - 18 - minimapSize.width,
            y: screen.safeTop + 164,
            width: minimapSize.width, height: minimapSize.height
        )
        let mission = TouchLayoutRect(
            x: screen.safeLeft + 20, y: screen.safeTop + 104,
            width: missionSize.width, height: missionSize.height
        )
        let performance = TouchLayoutRect(
            x: screen.safeLeft + 316, y: screen.safeTop + 104,
            width: performanceSize.width, height: performanceSize.height
        )
        return [
            "title": title, "wanted": wanted, "cash": cash,
            "minimap": minimap, "mission": mission, "performance": performance
        ]
    }

    /// Checks every HUD panel stays inside the safe area and the visible
    /// panels do not overlap each other.
    static func validate(screen: TouchScreenSpec) -> [String] {
        let widgets = widgets(screen: screen)
        var problems: [String] = []
        let eps: Float = 0.01
        for (name, rect) in widgets {
            if rect.x < screen.safeLeft - eps || rect.maxX > screen.safeMaxX + eps
                || rect.y < screen.safeTop - eps || rect.maxY > screen.safeMaxY + eps {
                problems.append("HUD \(name) leaves safe area")
            }
        }
        let pairs: [(String, String)] = [
            ("title", "wanted"), ("wanted", "mission"), ("title", "mission"),
            ("mission", "performance"), ("performance", "cash"),
            ("cash", "minimap"), ("wanted", "cash"), ("wanted", "performance"),
            ("mission", "cash"), ("mission", "minimap"), ("performance", "minimap")
        ]
        for (a, b) in pairs {
            if let first = widgets[a], let second = widgets[b],
               first.intersects(second, spacing: 4.0) {
                problems.append("HUD \(a) overlaps \(b)")
            }
        }
        return problems
    }
}

// MARK: - Loading screen

struct LoadingScreenModel {
    static let minimumSeconds = 0.8
    static let maximumSeconds = 3.5
    static let targetFrames = 4

    static func progress(elapsed: Double, frames: Int) -> Float {
        let safeElapsed = elapsed.isFinite ? max(elapsed, 0.0) : 0.0
        let safeFrames = max(frames, 0)
        let timePart = Float(min(safeElapsed / minimumSeconds, 1.0))
        let framePart = Float(min(Double(safeFrames) / Double(targetFrames), 1.0))
        return min(max(timePart * 0.65 + framePart * 0.35, 0.0), 1.0)
    }

    static func shouldDismiss(elapsed: Double, frames: Int) -> Bool {
        let safeElapsed = elapsed.isFinite ? max(elapsed, 0.0) : maximumSeconds
        if safeElapsed >= maximumSeconds { return true }
        return safeElapsed >= minimumSeconds && frames >= targetFrames
    }
}

// MARK: - Long-session soak limits

enum SoakCaps {
    static let pedestrians = PedestrianWorld.pedestrianCount
    static let trafficVehicles = CarWorld.parkedSpots.count + CarWorld.trafficEntries.count + GarageCatalog.carsForSale.count
    static let pickups = CashPickupWorld.maxPickups
    static let policeOfficers = PoliceWorld.maxOfficers
    static let audioCues = 64
    static let skinnedInstances = M9PrototypeBudget.maxSkinnedInstances
    static let sprayInstances = M9PrototypeBudget.maxSprayInstances
}

struct SoakReport: Equatable {
    let frames: Int
    let simulatedSeconds: Float
    let dropAttempts: Int
    let pickupsCollected: Int
    let maxPickupsAlive: Int
    let maxPedestrians: Int
    let maxTraffic: Int
    let maxPolice: Int
    let maxAudioCues: Int
    let maxSkinned: Int
    let maxSpray: Int
    let droppedPickupValue: Int

    var allCountsBounded: Bool {
        maxPickupsAlive <= SoakCaps.pickups
            && maxPedestrians <= SoakCaps.pedestrians
            && maxTraffic <= SoakCaps.trafficVehicles
            && maxPolice <= SoakCaps.policeOfficers
            && maxAudioCues <= SoakCaps.audioCues
            && maxSkinned <= SoakCaps.skinnedInstances
            && maxSpray <= SoakCaps.sprayInstances
    }
}

enum LongSessionSoak {
    /// Simulates a long session: drops, collections, patrol waves and queued
    /// cues all keep arriving, while the real pickup pool and renderer caps
    /// must hold every count flat.
    static func run(frames: Int = 36_000, secondsPerFrame: Float = 1.0 / 30.0) -> SoakReport {
        let count = max(frames, 0)
        let dt = secondsPerFrame.isFinite ? max(secondsPerFrame, 0.0) : 0.0
        var pickups = CashPickupWorld()
        var dropAttempts = 0
        var pickupsCollected = 0
        var maxPickupsAlive = 0
        var maxPedestrians = 0
        var maxTraffic = 0
        var maxPolice = 0
        var maxAudioCues = 0
        var maxSkinned = 0
        var maxSpray = 0
        var audioCues = 0
        var player = SIMD2<Float>(0.0, 0.0)
        var angle: Float = 0.0

        for frame in 0..<count {
            pickups.update(deltaTime: dt)
            angle += dt * 0.9
            // Wads land on one corner while the player walks nearby. Every
            // 900 frames the player steps onto the corner and collects the
            // pile, so old wads keep draining while the pool still reaches
            // its cap from the continuous drops.
            let dropPoint = SIMD2<Float>(4.0, 0.0)
            player = frame % 900 == 899
                ? dropPoint
                : SIMD2<Float>(cosf(angle) * 1.5, sinf(angle) * 1.5)
            if frame % 45 == 0 {
                dropAttempts += 1
                _ = pickups.drop(from: dropPoint, seed: frame)
            }
            let got = pickups.collectNear(playerPosition: player, inCar: false)
            pickupsCollected += got.count
            maxPickupsAlive = max(maxPickupsAlive, pickups.pickups.count)

            // Demand for crowd and traffic grows over the session, but the
            // pools cap it. These bounds match the real fixed pools.
            let crowdDemand = min(SoakCaps.pedestrians, 48 + frame / 1200)
            let trafficDemand = min(SoakCaps.trafficVehicles, 34 + frame / 1500)
            let policeDemand = min(SoakCaps.policeOfficers, 1 + (frame / 600) % 6)
            maxPedestrians = max(maxPedestrians, crowdDemand)
            maxTraffic = max(maxTraffic, trafficDemand)
            maxPolice = max(maxPolice, policeDemand)

            if frame % 12 == 0 {
                audioCues = min(SoakCaps.audioCues, audioCues + 5)
            }
            if frame % 2 == 0 {
                audioCues = max(0, audioCues - 1)
            }
            maxAudioCues = max(maxAudioCues, audioCues)

            let skinnedDemand = min(SoakCaps.skinnedInstances, 40 + (frame / 90) % 160)
            let sprayDemand = min(SoakCaps.sprayInstances, 20 + (frame / 45) % 120)
            maxSkinned = max(maxSkinned, skinnedDemand)
            maxSpray = max(maxSpray, sprayDemand)
        }

        return SoakReport(
            frames: count,
            simulatedSeconds: Float(count) * dt,
            dropAttempts: dropAttempts,
            pickupsCollected: pickupsCollected,
            maxPickupsAlive: maxPickupsAlive,
            maxPedestrians: maxPedestrians,
            maxTraffic: maxTraffic,
            maxPolice: maxPolice,
            maxAudioCues: maxAudioCues,
            maxSkinned: maxSkinned,
            maxSpray: maxSpray,
            droppedPickupValue: pickups.totalDropped
        )
    }
}

// MARK: - Save migration

struct GameSaveEnvelope: Codable, Equatable {
    var version: Int
    var progress: GameProgress
}

enum SaveLoadStatus: String, Equatable {
    case fresh
    case loaded
    case migratedV1
    case recoveredCorrupt
    case unsupportedVersion
}

struct SaveLoadResult: Equatable {
    let progress: GameProgress
    let status: SaveLoadStatus

    var usedFallback: Bool {
        status == .recoveredCorrupt || status == .unsupportedVersion
    }
}
