import Foundation
import simd

// M19: Phase 1 engine work for v1.9.0. Pure rules for the release, the
// gameplay hook locks, masked quarter-resolution reflections, the debug
// toggle and the HUD spacing tokens. No Metal or UIKit so the self-test can
// drive every rule on CI.

enum M19Version {
    static let marketing = "1.9.0"
    static let build = 21
    static let label = "VICE 1.9.0 · M19"
    static let settingsLabel = "VICE 1.9.0 · BUILD 21"
    static let tag = "v1.9.0"
    static let ipaName = "Vice_v1.9.0.ipa"
}

enum M19ReleaseRules {
    static let expectedBundleID = "com.tyty97299.vice"
    static let expectedMarketing = M19Version.marketing
    static let expectedBuild = String(M19Version.build)
    static let expectedIPAName = M19Version.ipaName
    /// The IPA stays small and well below the 1 GB app limit.
    static let minimumIPABytes = 100_000
    static let maximumIPABytes = 64 * 1024 * 1024
    static let maximumAppBytes = M16PerformanceGuard.maxAppBytes

    static func ipaSizeIsHealthy(_ bytes: Int) -> Bool {
        bytes > minimumIPABytes && bytes < maximumIPABytes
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

// MARK: - Gameplay hook locks

/// Gameplay hooks that must keep working while the renderer and HUD change.
/// Each function drives the real Core rules and returns true when the hook
/// still behaves as the game expects.
enum M19GameplayHooks {
    static let names = ["driving", "enterExit", "onFoot", "combat", "minimap", "wanted"]
    static let count = 6

    /// Throttle, steering and speed: the coupe accelerates down an open road.
    static func driving() -> Bool {
        let world = CityCollisionWorld()
        let definition = CarCatalog.coupe
        let start = VehiclePhysics.initialState(
            definition: definition,
            position: SIMD2<Float>(-75.0, -146.0),
            yaw: Float.pi * 0.5,
            world: world
        )
        var state = start
        for _ in 0..<90 {
            state = VehiclePhysics.update(
                state: state,
                input: VehicleInput(throttle: 1.0, steering: 0.0, brake: false),
                deltaTime: 1.0 / 60.0,
                definition: definition,
                world: world,
                raining: false
            )
        }
        let moved = simd_length(SIMD2<Float>(
            state.position.x - start.position.x,
            state.position.z - start.position.z
        ))
        return state.speed > 1.0 && moved > 0.5 && VehiclePhysics.speedKmh(state.speed) > 3.6
    }

    /// GET IN / GET OUT: the nearest parked car can be entered and left.
    static func enterExit() -> Bool {
        let world = CityCollisionWorld()
        var cars = CarWorld(world: world)
        guard let first = cars.cars.first else { return false }
        let point = SIMD2<Float>(first.state.position.x, first.state.position.z)
        guard let index = cars.nearestCar(to: point, excluding: nil, requireStopped: true) else {
            return false
        }
        guard let entered = cars.enterCar(index) else { return false }
        cars.setDrivenState(index, state: entered)
        cars.leaveCar(index, state: entered)
        return cars.cars[index].parked && abs(cars.cars[index].state.speed) < 0.001
    }

    /// On-foot movement, sprint and stamina drain.
    static func onFoot() -> Bool {
        let world = CityCollisionWorld()
        var state = PlayerController.startState()
        let start = state.position
        for _ in 0..<60 {
            state = PlayerController.update(
                state: state,
                input: PlayerInput(move: SIMD2<Float>(0.0, 1.0), run: true, sprint: true, jump: false),
                deltaTime: 1.0 / 60.0,
                cameraYaw: 0.0,
                world: world
            )
        }
        let moved = simd_length(SIMD2<Float>(
            state.position.x - start.x,
            state.position.z - start.z
        ))
        return moved > 0.5
            && state.stamina < PlayerPhysicsConstants.maxStamina
            && state.speed > 0.5
    }

    /// Firearm shot and melee punch through the real weapon and melee rules.
    static func combat() -> Bool {
        var loadout = WeaponLoadout.empty
        loadout.grant(.pistol)
        var fireState = WeaponFireState()
        let before = loadout.magazine(for: .pistol)
        let shot = WeaponRules.fire(loadout: &loadout, state: &fireState, aiming: true)
        var melee = MeleeState()
        let started = melee.start(.punch)
        return shot != nil
            && loadout.magazine(for: .pistol) == before - 1
            && started
            && melee.activeMove == .punch
    }

    /// Minimap projection: centre, north arrow and world-to-map point.
    static func minimap() -> Bool {
        let center = MinimapMath.normalized(x: 0.0, z: 0.0)
        let north = MinimapMath.arrowDirection(yaw: 0.0)
        let point = MinimapMath.point(
            x: 0.0, z: 0.0, mapMinX: 10, mapMinY: 20, mapWidth: 100, mapHeight: 80
        )
        return abs(center.x - 0.5) < 0.001
            && abs(center.y - 0.5) < 0.001
            && abs(north.x) < 0.001
            && north.y < -0.99
            && abs(point.x - 60.0) < 0.01
            && abs(point.y - 60.0) < 0.01
    }

    /// Wanted stars and the police response composition.
    static func wanted() -> Bool {
        var police = PoliceWorld()
        let raised = police.reportCrime(.stealCar)
        let composition = PoliceWorld.desiredComposition(for: 1)
        return raised && police.stars >= 1 && composition.vehicleCount > 0
    }

    static func allPass() -> Bool {
        driving() && enterExit() && onFoot() && combat() && minimap() && wanted()
    }
}

// MARK: - Masked reflection rules

/// M19 reflection rules. High and Ultra trace only masked high-value pixels
/// (wet road and puddles, ocean, car clearcoat, glass, key storefronts) at
/// quarter resolution. Low runs a real cubemap fallback at quarter resolution.
enum M19ReflectionRules {
    static let lowFallbackStrength: Float = 0.55
    static let quarterResolutionScale: Float = 0.25
    static let highValueWetness: Float = 0.65
    static let maskWetRoad: UInt32 = 1
    static let maskOcean: UInt32 = 2
    static let maskCarClearcoat: UInt32 = 4
    static let maskGlass: UInt32 = 8
    static let maskStorefront: UInt32 = 16
    static let allMaskBits: UInt32 = 31
    static let storefrontMaxY: Float = 4.6
    static let rtCounterBufferCount = 4
    static let rtCounterLength = 16
    static let maxRaysPerPixel = 1
    static let warmupThreadgroups = 1

    /// Every tier runs the reflection pass: Low uses the cubemap fallback.
    static func runsReflectionPass(quality: GraphicsQuality) -> Bool { true }

    static func usesRayTracing(quality: GraphicsQuality, backend: ReflectionBackend) -> Bool {
        (quality == .high || quality == .ultra) && backend == .rayTraced
    }

    static func usesQuarterResolution(quality: GraphicsQuality, backend: ReflectionBackend) -> Bool {
        quality == .low || usesRayTracing(quality: quality, backend: backend)
    }

    /// Reflection target size. Low and ray-traced High/Ultra use quarter
    /// resolution; Medium and the SSR fallback use half resolution.
    static func reflectionResolution(
        renderWidth: Int,
        renderHeight: Int,
        quality: GraphicsQuality,
        backend: ReflectionBackend
    ) -> (width: Int, height: Int) {
        let w = max(1, renderWidth)
        let h = max(1, renderHeight)
        if usesQuarterResolution(quality: quality, backend: backend) {
            return (max(1, w / 4), max(1, h / 4))
        }
        return (max(1, w / 2), max(1, h / 2))
    }

    static func usesBoxDenoise(quality: GraphicsQuality) -> Bool {
        quality == .low
    }

    /// Reflection strength written to FrameUniforms.postParams.w. The legacy
    /// GraphicsQuality.postStrength.w stays 0 on Low; the frame uses the real
    /// Low fallback strength instead.
    static func reflectionStrength(quality: GraphicsQuality, postStrength: Float) -> Float {
        quality == .low ? lowFallbackStrength : postStrength
    }

    static func maskByte(
        wetRoad: Bool,
        ocean: Bool,
        carClearcoat: Bool,
        glass: Bool,
        storefront: Bool
    ) -> UInt8 {
        var bits: UInt32 = 0
        if wetRoad { bits |= maskWetRoad }
        if ocean { bits |= maskOcean }
        if carClearcoat { bits |= maskCarClearcoat }
        if glass { bits |= maskGlass }
        if storefront { bits |= maskStorefront }
        return UInt8(bits & 0xFF)
    }

    static func maskValue(for byte: UInt8) -> Float {
        Float(byte) / 255.0
    }

    static func maskBits(fromByte byte: UInt8) -> UInt32 {
        UInt32(byte)
    }

    /// Reflection weight for one pixel: wet road and ocean use their wetness;
    /// car clearcoat, glass and key storefronts keep at least 0.65; unmasked
    /// surfaces get no reflection.
    static func reflectionWeight(maskByte: UInt8, wetness: Float) -> Float {
        let bits = UInt32(maskByte)
        let wet = wetness.isFinite ? min(max(wetness, 0.0), 1.0) : 0.0
        var weight: Float = 0.0
        if (bits & (maskWetRoad | maskOcean)) != 0 {
            weight = max(weight, wet)
        }
        if (bits & (maskCarClearcoat | maskGlass | maskStorefront)) != 0 {
            weight = max(weight, max(wet, highValueWetness))
        }
        return weight
    }

    static func isStorefront(glass: Bool, worldY: Float) -> Bool {
        glass && worldY.isFinite && worldY < storefrontMaxY
    }

    static func backend(
        quality: GraphicsQuality,
        rayTracingAvailable: Bool,
        rayTracingReady: Bool
    ) -> ReflectionBackend {
        ReflectionMath.resolveBackend(
            quality: quality,
            rayTracingAvailable: rayTracingAvailable,
            rayTracingReady: rayTracingReady
        )
    }
}

// MARK: - HUD spacing and contrast tokens

/// M19 HUD tokens on a 4/8 pt grid. Touch controls, glass cards, overlays and
/// the minimap use these values so spacing, borders and text contrast stay
/// consistent on an iPhone 15 Pro screen.
enum M19HUDTokens {
    static let gridUnit: Float = 4
    static let spacingXS: Float = 4
    static let spacingS: Float = 8
    static let spacingM: Float = 12
    static let spacingL: Float = 16
    static let spacingXL: Float = 24
    static let safeEdge: Float = 16
    static let safeTop: Float = 8
    static let safeBottom: Float = 8
    static let buttonGap: Float = 8
    static let buttonRowGap: Float = 8
    static let buttonBorderWidth: Float = 1.2
    static let buttonBorderAlpha: Float = 0.82
    static let buttonFillAlpha: Float = 0.20
    static let buttonPressedAlpha: Float = 0.72
    static let controlBorderWidth: Float = 1.2
    static let controlBorderAlpha: Float = 0.55
    static let controlFillAlpha: Float = 0.72
    static let cardBorderWidth: Float = 1.0
    static let cardBorderAlpha: Float = 0.22
    static let cardFillAlpha: Float = 0.20
    static let textPrimaryAlpha: Float = 1.0
    static let textSecondaryAlpha: Float = 0.82
    static let textTertiaryAlpha: Float = 0.68
    static let minimapBorderWidth: Float = 1.8
    static let minimapBorderAlpha: Float = 0.55
    static let minimapInnerFrameAlpha: Float = 0.28
    static let minimapArrowScale: Float = 1.2
    static let minimapNorthMarkerRadius: Float = 10
    static let minimapInset: Float = 8
    static let minimapCornerRadius: Float = 18
    static let touchEdgeInset: Float = 16
    static let touchBottomInset: Float = 12
    static let touchClusterGap: Float = 8
    static let touchRowGap: Float = 8
    static let phoneButtonGap: Float = 8
    static let phoneButtonBottom: Float = 12
    static let performanceOverlayLeading: Float = 316
    static let performanceOverlayTop: Float = 104
    static let performanceOverlayWidth: Float = 224

    static func onGrid(_ value: Float) -> Bool {
        value.isFinite && abs(value.truncatingRemainder(dividingBy: gridUnit)) < 0.001
    }

    static func contrastTextAlpha(isSecondary: Bool) -> Float {
        isSecondary ? textSecondaryAlpha : textPrimaryAlpha
    }

    static func minimapNorthCenter(mapMaxX: Float, mapMinY: Float) -> (x: Float, y: Float) {
        (mapMaxX - minimapNorthMarkerRadius - 2, mapMinY + minimapNorthMarkerRadius + 2)
    }

    static func minimapArrowScaleFor(inCar: Bool) -> Float {
        minimapArrowScale
    }
}

// MARK: - Debug toggle rules

/// M19 debug toggle. Raw renderer text (SDR, REFL, EDR headroom, timings, HW RT,
/// chunk and memory counters) stays behind an opt-in switch that defaults off.
/// The normal HUD and graphics screen show plain lines only.
enum M19DebugRules {
    static let debugInfoKey = "vice.graphics.debugInfo"
    static let debugInfoDefault = false
    static let settingsVersion = "5"

    static func plainQualitySummary(for quality: GraphicsQuality) -> String {
        switch quality {
        case .low:
            return "Low: lighter shadows, fewer effects, standard display, cubemap reflections."
        case .medium:
            return "Medium: balanced shadows, screen-space reflections, HDR display when supported."
        case .high:
            return "High: full shadows, ray-traced reflections, HDR display when supported."
        case .ultra:
            return "Ultra: largest shadows and glow, ray-traced reflections, HDR display when supported."
        }
    }

    static func qualitySummary(for quality: GraphicsQuality, showDebugInfo: Bool) -> String {
        showDebugInfo ? quality.summary : plainQualitySummary(for: quality)
    }

    static func plainStatusLine(
        quality: GraphicsQuality,
        edrActive: Bool,
        inCar: Bool,
        carName: String,
        speedKmh: Float,
        onFootSpeed: Float,
        clock: String
    ) -> String {
        let mode: String
        if inCar {
            mode = String(format: "%@: %.0f km/h", carName, speedKmh)
        } else {
            mode = String(format: "On foot: %.1f m/s", onFootSpeed)
        }
        let output = edrActive ? "HDR display on" : "Standard display"
        return "\(mode) · \(quality.title) · \(output) · \(clock)"
    }

    static func debugStatusLine(
        reflectionTitle: String,
        edrActive: Bool,
        edrHeadroom: Float,
        timingReady: Bool,
        rtCapable: Bool,
        adaptiveText: String,
        chunksLoaded: Int,
        chunksTotal: Int,
        memoryBytes: UInt64
    ) -> String {
        let edrText = edrActive ? String(format: "EDR %.2fx", edrHeadroom) : "SDR"
        let timingText = timingReady ? "GPU timestamps on" : "CPU timings only"
        let rtText = rtCapable ? "HW RT" : "no HW RT"
        let memMB = Double(memoryBytes) / 1_048_576.0
        return "REFL \(reflectionTitle) · \(edrText) · \(timingText) · \(rtText) · \(adaptiveText) · \(chunksLoaded)/\(chunksTotal) chunks · \(String(format: "%.0f MB", memMB))"
    }

    static func showsPerformanceOverlay(showDebugInfo: Bool, showPerformanceOverlay: Bool) -> Bool {
        showDebugInfo && showPerformanceOverlay
    }

    static func showsDebugPanel(showDebugInfo: Bool) -> Bool {
        showDebugInfo
    }

    static func debugText(_ text: String, enabled: Bool) -> String {
        enabled ? text : ""
    }
}
