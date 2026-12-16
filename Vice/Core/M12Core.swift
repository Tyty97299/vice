import Foundation
import simd

// M12 world depth: interior rooms streamed on demand behind a fade, property
// ownership and upkeep, courier and bounty mission rules, street events,
// wanted cooldown and down states, map markers and a mixed soak simulation.
// Pure Swift so the macOS self-test can exercise every rule.

enum M12Version {
    static let marketing = "1.2.0"
    static let build = "13"
    static let buildNumber = 13
    static let label = "VICE 1.2.0 · M12"
    static let settingsLabel = "VICE 1.2.0 · BUILD 13"
    static let releaseTag = "v1.2.0"
    static let ipaName = "Vice_v1.2.0.ipa"
}

// MARK: - Interiors

enum InteriorID: String, CaseIterable, Codable, Hashable {
    case tideMart
    case lunaBoutique
    case marisolGarage
    case palmsHardware
    case safehouse
}

enum InteriorPropKind: String, CaseIterable, Equatable {
    case shelf
    case counter
    case register
    case fridge
    case rack
    case mirror
    case changingRoom
    case cashierDesk
    case lift
    case carOnLift
    case toolWall
    case workbench
    case bed
    case wardrobe
    case tv
    case drawer
    case crate
    case plant
    case clerk
    case chair
}

struct InteriorProp: Equatable {
    let kind: InteriorPropKind
    let x: Float
    let z: Float
    let width: Float
    let depth: Float
    let height: Float
    let baseY: Float
    let solid: Bool
    let style: Int

    init(
        _ kind: InteriorPropKind, x: Float, z: Float, width: Float, depth: Float,
        height: Float, baseY: Float = 0.0, solid: Bool = true, style: Int = 0
    ) {
        self.kind = kind
        self.x = x
        self.z = z
        self.width = max(width, 0.05)
        self.depth = max(depth, 0.05)
        self.height = max(height, 0.05)
        self.baseY = max(baseY, 0.0)
        self.solid = solid
        self.style = style
    }

    var collisionBox: CityCollisionBox {
        CityCollisionBox(
            centerX: x, centerZ: z,
            halfX: width * 0.5, halfZ: depth * 0.5,
            minY: baseY, maxY: baseY + height
        )
    }
}

/// What the USE button does right now. The renderer builds it from the
/// player's position; the app layer opens panels or calls performInteract().
enum M12InteractKind: Equatable {
    case enter(InteriorID)
    case exitInterior
    case shop(ShopKind)
    case buyDrink
    case changingRoom
    case saveGame
    case stash
    case watchTV
    case buySafehouse
    case buyGarageSlot
    case streetEvent(Int)
}

enum InteriorActionKind: String, CaseIterable, Equatable {
    case exit
    case openShop
    case buyDrink
    case changingRoom
    case garageStorage
    case saveGame
    case stash
    case watchTV
}

struct InteriorAction: Equatable {
    let id: String
    let kind: InteriorActionKind
    let title: String
    let prompt: String
    let x: Float
    let z: Float
    let radius: Float
    let shopKind: ShopKind?

    init(
        id: String, kind: InteriorActionKind, title: String, prompt: String,
        x: Float, z: Float, radius: Float = 1.5, shopKind: ShopKind? = nil
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.prompt = prompt
        self.x = x
        self.z = z
        self.radius = max(radius, 0.5)
        self.shopKind = shopKind
    }

    var localPoint: SIMD2<Float> { SIMD2<Float>(x, z) }
}

struct InteriorDefinition: Equatable {
    let id: InteriorID
    let name: String
    let tagline: String
    let streetDoor: SIMD2<Float>
    let streetExit: SIMD2<Float>
    let streetYaw: Float
    let width: Float
    let depth: Float
    let height: Float
    let lightColor: SIMD3<Float>
    let ambientColor: SIMD3<Float>
    let lightStrength: Float
    let soundProfile: InteriorSoundProfile
    let props: [InteriorProp]
    let actions: [InteriorAction]

    var spawnPoint: SIMD2<Float> { SIMD2<Float>(0.0, depth * 0.5 - 1.45) }
    var exitPoint: SIMD2<Float> { SIMD2<Float>(0.0, depth * 0.5 - 0.72) }
    var origin: SIMD2<Float> {
        let index = InteriorID.allCases.firstIndex(of: id) ?? 0
        return SIMD2<Float>(4200.0 + Float(index) * 64.0, 4200.0)
    }
    var solidBoxes: [CityCollisionBox] {
        props.compactMap { $0.solid ? $0.collisionBox : nil }
    }
    var loadedBytesEstimate: Int {
        props.count * InteriorStreamingBudget.estimatedBytesPerProp
            + InteriorStreamingBudget.estimatedRoomBytes
    }
    var exitAction: InteriorAction {
        actions.first { $0.kind == .exit }
            ?? InteriorAction(id: "exit", kind: .exit, title: "DOOR", prompt: "EXIT", x: exitPoint.x, z: exitPoint.y, radius: 1.25)
    }
    var interiorPrompt: String {
        switch id {
        case .tideMart: return "Tide Mart · shelves, counter, cold drinks"
        case .lunaBoutique: return "LUNA · racks, mirror, changing room"
        case .marisolGarage: return "Marisol Garage · service bay and lift"
        case .palmsHardware: return "Palms Hardware · tools and pry bar"
        case .safehouse: return "Safehouse · bed, wardrobe, TV and stash"
        }
    }
}

enum InteriorCatalog {
    static let promptRange: Float = 2.9
    static let exitRadius: Float = 1.15
    static let playerRadius: Float = 0.32

    static let tideMart = InteriorDefinition(
        id: .tideMart, name: "TIDE MART", tagline: "Open late. Register by the door.",
        streetDoor: ShopCatalog.convenience.doorPoint,
        streetExit: SIMD2<Float>(-10.0, -464.0), streetYaw: 0.0,
        width: 10.0, depth: 8.0, height: 3.3,
        lightColor: SIMD3<Float>(0.80, 0.96, 1.0),
        ambientColor: SIMD3<Float>(0.20, 0.28, 0.32),
        lightStrength: 2.4,
        soundProfile: .tideMart,
        props: [
            InteriorProp(.shelf, x: -3.9, z: 0.9, width: 1.2, depth: 3.2, height: 1.85),
            InteriorProp(.shelf, x: 3.9, z: 0.9, width: 1.2, depth: 3.2, height: 1.85),
            InteriorProp(.shelf, x: 2.35, z: 0.4, width: 1.0, depth: 2.6, height: 1.6),
            InteriorProp(.counter, x: -1.4, z: -2.0, width: 3.4, depth: 0.8, height: 1.05),
            InteriorProp(.register, x: -1.4, z: -2.0, width: 0.5, depth: 0.42, height: 0.38, baseY: 1.05, solid: false),
            InteriorProp(.fridge, x: 3.45, z: -2.95, width: 2.9, depth: 0.8, height: 2.05),
            InteriorProp(.clerk, x: -1.4, z: -3.05, width: 0.55, depth: 0.45, height: 1.75, solid: false, style: 0),
            InteriorProp(.crate, x: -4.1, z: -2.7, width: 0.9, depth: 0.9, height: 0.8)
        ],
        actions: [
            InteriorAction(id: "exit", kind: .exit, title: "DOOR", prompt: "EXIT", x: 0.0, z: 3.28, radius: 1.25),
            InteriorAction(id: "register", kind: .openShop, title: "REGISTER", prompt: "ROB COUNTER", x: -1.4, z: -0.95, radius: 1.65, shopKind: .convenience),
            InteriorAction(id: "drinks", kind: .buyDrink, title: "COLD DRINKS", prompt: "BUY DRINK · $5", x: 3.4, z: -1.8, radius: 1.6)
        ]
    )

    static let lunaBoutique = InteriorDefinition(
        id: .lunaBoutique, name: "LUNA BOUTIQUE", tagline: "Beachwear, linen and after-dark looks",
        streetDoor: ShopCatalog.clothing.doorPoint,
        streetExit: SIMD2<Float>(-66.0, -464.0), streetYaw: 0.0,
        width: 9.0, depth: 8.0, height: 3.4,
        lightColor: SIMD3<Float>(1.0, 0.76, 0.84),
        ambientColor: SIMD3<Float>(0.30, 0.20, 0.26),
        lightStrength: 2.2,
        soundProfile: .lunaBoutique,
        props: [
            InteriorProp(.rack, x: -3.1, z: -0.6, width: 0.72, depth: 2.6, height: 1.65),
            InteriorProp(.rack, x: -3.1, z: 2.1, width: 0.72, depth: 1.8, height: 1.65),
            InteriorProp(.rack, x: 2.6, z: 1.2, width: 0.72, depth: 2.4, height: 1.65),
            InteriorProp(.mirror, x: -0.6, z: -3.82, width: 2.0, depth: 0.16, height: 2.2, baseY: 0.25, solid: false),
            InteriorProp(.changingRoom, x: 3.15, z: -2.9, width: 2.1, depth: 2.0, height: 2.35),
            InteriorProp(.cashierDesk, x: 0.2, z: -2.25, width: 2.6, depth: 0.85, height: 1.0),
            InteriorProp(.clerk, x: 0.2, z: -3.25, width: 0.55, depth: 0.45, height: 1.75, solid: false, style: 1),
            InteriorProp(.plant, x: -3.7, z: 3.5, width: 0.6, depth: 0.6, height: 1.2)
        ],
        actions: [
            InteriorAction(id: "exit", kind: .exit, title: "DOOR", prompt: "EXIT", x: 0.0, z: 3.28, radius: 1.25),
            InteriorAction(id: "desk", kind: .openShop, title: "CASHIER DESK", prompt: "OUTFITS", x: 0.2, z: -1.25, radius: 1.65, shopKind: .clothing),
            InteriorAction(id: "changing", kind: .changingRoom, title: "CHANGING ROOM", prompt: "CHANGE OUTFIT", x: 2.7, z: -1.45, radius: 1.55)
        ]
    )

    static let marisolGarage = InteriorDefinition(
        id: .marisolGarage, name: "MARISOL GARAGE", tagline: "Buy a car, park it outside or fix your ride",
        streetDoor: ShopCatalog.garage.doorPoint,
        streetExit: SIMD2<Float>(56.0, -464.0), streetYaw: 0.0,
        width: 14.0, depth: 11.0, height: 4.6,
        lightColor: SIMD3<Float>(1.0, 0.90, 0.68),
        ambientColor: SIMD3<Float>(0.26, 0.23, 0.18),
        lightStrength: 2.5,
        soundProfile: .marisolGarage,
        props: [
            InteriorProp(.lift, x: -2.2, z: -0.3, width: 3.2, depth: 5.0, height: 0.22, solid: false),
            InteriorProp(.carOnLift, x: -2.2, z: -0.3, width: 2.1, depth: 4.7, height: 1.45, baseY: 0.9, solid: false),
            InteriorProp(.toolWall, x: -4.2, z: -5.05, width: 4.6, depth: 0.28, height: 2.3),
            InteriorProp(.workbench, x: 3.2, z: -4.6, width: 3.4, depth: 0.9, height: 0.95),
            InteriorProp(.shelf, x: 6.1, z: -1.8, width: 0.9, depth: 3.0, height: 1.95),
            InteriorProp(.cashierDesk, x: 4.4, z: 1.6, width: 2.5, depth: 0.9, height: 1.05),
            InteriorProp(.clerk, x: 4.4, z: 0.6, width: 0.55, depth: 0.45, height: 1.75, solid: false, style: 2),
            InteriorProp(.crate, x: 5.7, z: 3.6, width: 1.0, depth: 1.0, height: 0.9)
        ],
        actions: [
            InteriorAction(id: "exit", kind: .exit, title: "DOOR", prompt: "EXIT", x: 0.0, z: 4.78, radius: 1.25),
            InteriorAction(id: "serviceBay", kind: .openShop, title: "SERVICE BAY", prompt: "SERVICE BAY", x: 0.6, z: -0.2, radius: 2.0, shopKind: .garage),
            InteriorAction(id: "garageDesk", kind: .openShop, title: "CARS FOR SALE", prompt: "BUY CARS · REPAIR", x: 4.4, z: 2.55, radius: 1.6, shopKind: .garage),
            InteriorAction(id: "garageStorage", kind: .garageStorage, title: "GARAGE SLOT", prompt: "GARAGE SLOT · STORAGE", x: 5.2, z: 4.0, radius: 1.5)
        ]
    )

    static let palmsHardware = InteriorDefinition(
        id: .palmsHardware, name: "PALMS HARDWARE", tagline: "Tools, paint and a pry bar behind the counter",
        streetDoor: ShopCatalog.hardware.doorPoint,
        streetExit: SIMD2<Float>(94.0, -464.0), streetYaw: 0.0,
        width: 10.0, depth: 9.0, height: 3.8,
        lightColor: SIMD3<Float>(1.0, 0.94, 0.80),
        ambientColor: SIMD3<Float>(0.27, 0.25, 0.20),
        lightStrength: 2.2,
        soundProfile: .palmsHardware,
        props: [
            InteriorProp(.toolWall, x: -3.4, z: -4.05, width: 4.4, depth: 0.28, height: 2.25),
            InteriorProp(.shelf, x: -3.9, z: 0.6, width: 1.1, depth: 3.2, height: 1.95),
            InteriorProp(.shelf, x: 3.9, z: 0.6, width: 1.1, depth: 3.2, height: 1.95),
            InteriorProp(.workbench, x: 0.4, z: -2.1, width: 2.8, depth: 0.9, height: 0.95),
            InteriorProp(.clerk, x: 0.4, z: -3.2, width: 0.55, depth: 0.45, height: 1.75, solid: false, style: 3),
            InteriorProp(.crate, x: 2.8, z: 2.9, width: 1.1, depth: 1.1, height: 1.0),
            InteriorProp(.crate, x: -1.2, z: 3.4, width: 0.9, depth: 0.9, height: 0.8)
        ],
        actions: [
            InteriorAction(id: "exit", kind: .exit, title: "DOOR", prompt: "EXIT", x: 0.0, z: 3.78, radius: 1.25),
            InteriorAction(id: "pryBar", kind: .openShop, title: "PRY BAR HOOK", prompt: "PRY BAR · $35", x: -1.6, z: -3.05, radius: 1.55, shopKind: .hardware),
            InteriorAction(id: "clerk", kind: .openShop, title: "CLERK", prompt: "CLERK · TOOLS", x: 0.4, z: -1.25, radius: 1.55, shopKind: .hardware)
        ]
    )

    static let safehouse = InteriorDefinition(
        id: .safehouse, name: "SAFEHOUSE", tagline: "Your own quiet room off the promenade",
        streetDoor: SIMD2<Float>(-122.0, -462.7),
        streetExit: SIMD2<Float>(-122.0, -464.2), streetYaw: 0.0,
        width: 8.5, depth: 7.5, height: 3.0,
        lightColor: SIMD3<Float>(1.0, 0.80, 0.56),
        ambientColor: SIMD3<Float>(0.24, 0.19, 0.14),
        lightStrength: 1.9,
        soundProfile: .safehouse,
        props: [
            InteriorProp(.bed, x: 2.7, z: -2.0, width: 2.2, depth: 3.2, height: 0.7),
            InteriorProp(.wardrobe, x: -3.2, z: -2.75, width: 1.8, depth: 0.8, height: 2.25),
            InteriorProp(.tv, x: -3.35, z: 1.5, width: 1.6, depth: 0.4, height: 0.95),
            InteriorProp(.drawer, x: 1.8, z: 2.25, width: 1.4, depth: 0.7, height: 1.0),
            InteriorProp(.plant, x: 3.5, z: 2.9, width: 0.55, depth: 0.55, height: 1.1),
            InteriorProp(.chair, x: -1.6, z: 1.8, width: 0.65, depth: 0.65, height: 0.9)
        ],
        actions: [
            InteriorAction(id: "exit", kind: .exit, title: "DOOR", prompt: "EXIT", x: 0.0, z: 3.03, radius: 1.25),
            InteriorAction(id: "bed", kind: .saveGame, title: "BED", prompt: "SLEEP · SAVE", x: 2.4, z: -0.1, radius: 1.5),
            InteriorAction(id: "wardrobe", kind: .openShop, title: "WARDROBE", prompt: "CHANGE OUTFIT", x: -2.5, z: -2.2, radius: 1.5, shopKind: .clothing),
            InteriorAction(id: "drawer", kind: .stash, title: "STORAGE DRAWER", prompt: "STASH DRAWER", x: 1.8, z: 1.5, radius: 1.4),
            InteriorAction(id: "tv", kind: .watchTV, title: "TV", prompt: "WATCH TV", x: -2.3, z: 1.5, radius: 1.4)
        ]
    )

    static let all: [InteriorDefinition] = [tideMart, lunaBoutique, marisolGarage, palmsHardware, safehouse]

    static func definition(_ id: InteriorID) -> InteriorDefinition {
        switch id {
        case .tideMart: return tideMart
        case .lunaBoutique: return lunaBoutique
        case .marisolGarage: return marisolGarage
        case .palmsHardware: return palmsHardware
        case .safehouse: return safehouse
        }
    }

    static func interior(forShopKind kind: ShopKind) -> InteriorID {
        switch kind {
        case .clothing: return .lunaBoutique
        case .convenience: return .tideMart
        case .garage: return .marisolGarage
        case .hardware: return .palmsHardware
        }
    }

    static func nearestDoor(to point: SIMD2<Float>, maxDistance: Float = promptRange) -> InteriorDefinition? {
        guard point.x.isFinite, point.y.isFinite, maxDistance > 0.0 else { return nil }
        var best: InteriorDefinition? = nil
        var bestDistance = maxDistance
        for def in all {
            let d = simd_distance(def.streetDoor, point)
            if d <= bestDistance {
                bestDistance = d
                best = def
            }
        }
        return best
    }
}

enum InteriorStreamingBudget {
    static let maxLoadedInteriors = 1
    static let maxLoadedProps = 48
    static let estimatedBytesPerProp = 768
    static let estimatedRoomBytes = 12 * 1024
    static let maxTotalBytes = 64 * 1024

    static func memoryEstimate(loadedInteriors: Int, loadedProps: Int) -> Int {
        let rooms = max(loadedInteriors, 0) * estimatedRoomBytes
        let props = max(loadedProps, 0) * estimatedBytesPerProp
        return rooms + props
    }
}

enum InteriorSoundProfile: Int, CaseIterable, Equatable {
    case tideMart = 0
    case lunaBoutique
    case marisolGarage
    case palmsHardware
    case safehouse

    var title: String {
        switch self {
        case .tideMart: return "FRIDGE HUM · TILL BEEPS"
        case .lunaBoutique: return "SOFT CHIME · QUIET AIR"
        case .marisolGarage: return "LIFT MOTOR · TOOLS"
        case .palmsHardware: return "RADIO · CREAKING RACKS"
        case .safehouse: return "QUIET ROOM · TV MURMUR"
        }
    }

    var mix: InteriorAmbienceMix {
        switch self {
        case .tideMart:
            return InteriorAmbienceMix(cityBed: 0.34, crowd: 0.06, surf: 0.0, wind: 0.0, traffic: 0.0, siren: 0.35)
        case .lunaBoutique:
            return InteriorAmbienceMix(cityBed: 0.12, crowd: 0.04, surf: 0.0, wind: 0.05, traffic: 0.0, siren: 0.25)
        case .marisolGarage:
            return InteriorAmbienceMix(cityBed: 0.26, crowd: 0.0, surf: 0.0, wind: 0.08, traffic: 0.0, siren: 0.45)
        case .palmsHardware:
            return InteriorAmbienceMix(cityBed: 0.20, crowd: 0.08, surf: 0.0, wind: 0.0, traffic: 0.0, siren: 0.30)
        case .safehouse:
            return InteriorAmbienceMix(cityBed: 0.08, crowd: 0.0, surf: 0.0, wind: 0.0, traffic: 0.0, siren: 0.20)
        }
    }
}

struct InteriorAmbienceMix: Equatable {
    let cityBed: Float
    let crowd: Float
    let surf: Float
    let wind: Float
    let traffic: Float
    let siren: Float
}

enum InteriorPhase: Equatable {
    case outside
    case entering
    case inside
    case exiting
}

enum InteriorEvent: Equatable {
    case entered(InteriorID)
    case exited(InteriorID)
}

struct InteriorMoveInput: Equatable {
    var move: SIMD2<Float> = SIMD2<Float>(0.0, 0.0)
    var run: Bool = false
    var sprint: Bool = false
    var cameraYaw: Float = 0.0

    init(move: SIMD2<Float> = SIMD2<Float>(0.0, 0.0), run: Bool = false, sprint: Bool = false, cameraYaw: Float = 0.0) {
        self.move = move
        self.run = run
        self.sprint = sprint
        self.cameraYaw = cameraYaw
    }
}

struct InteriorWorld {
    static let fadeHalfDuration: Float = 0.28

    private(set) var phase: InteriorPhase = .outside
    private(set) var active: InteriorID? = nil
    private(set) var fadeAlpha: Float = 0.0
    private(set) var localPlayer = SIMD2<Float>(0.0, 0.0)
    private(set) var localYaw: Float = 0.0
    private(set) var localVelocity = SIMD2<Float>(0.0, 0.0)
    private(set) var localSpeed: Float = 0.0
    private(set) var savedStreetPoint = SIMD2<Float>(0.0, 0.0)
    private(set) var savedStreetYaw: Float = 0.0
    private(set) var activeTime: Float = 0.0
    private(set) var enterCount: Int = 0
    private(set) var exitCount: Int = 0
    private(set) var loadedProps: [InteriorProp] = []
    private var pendingEntry: InteriorID? = nil
    private var transitionElapsed: Float = 0.0

    var isInside: Bool { phase == .inside && active != nil }
    var isTransitioning: Bool { phase == .entering || phase == .exiting }
    var loadedInteriorIDs: [InteriorID] { active.map { [$0] } ?? [] }
    var loadedPropCount: Int { loadedProps.count }
    var loadedBytes: Int {
        InteriorStreamingBudget.memoryEstimate(loadedInteriors: loadedInteriorIDs.count, loadedProps: loadedProps.count)
    }
    var activeDefinition: InteriorDefinition? { active.map { InteriorCatalog.definition($0) } }

    @discardableResult
    mutating func requestEnter(_ id: InteriorID, from streetPoint: SIMD2<Float>, streetYaw: Float, onFoot: Bool) -> Bool {
        guard phase == .outside, onFoot, fadeAlpha <= 0.001 else { return false }
        guard streetPoint.x.isFinite, streetPoint.y.isFinite else { return false }
        pendingEntry = id
        savedStreetPoint = streetPoint
        savedStreetYaw = streetYaw.isFinite ? streetYaw : 0.0
        phase = .entering
        transitionElapsed = 0.0
        fadeAlpha = 0.0
        active = nil
        loadedProps = []
        return true
    }

    @discardableResult
    mutating func requestExit() -> Bool {
        guard phase == .inside, active != nil else { return false }
        phase = .exiting
        transitionElapsed = 0.0
        fadeAlpha = 0.0
        return true
    }

    mutating func update(deltaTime: Float) -> InteriorEvent? {
        let dt = deltaTime.isFinite ? min(max(deltaTime, 0.0), 0.2) : 0.0
        guard dt > 0.0 else { return nil }
        switch phase {
        case .entering:
            transitionElapsed += dt
            fadeAlpha = min(transitionElapsed / InteriorWorld.fadeHalfDuration, 1.0)
            if transitionElapsed >= InteriorWorld.fadeHalfDuration {
                let id = pendingEntry ?? .tideMart
                pendingEntry = nil
                active = id
                phase = .inside
                let def = InteriorCatalog.definition(id)
                localPlayer = def.spawnPoint
                localYaw = 0.0
                localVelocity = SIMD2<Float>(0.0, 0.0)
                localSpeed = 0.0
                activeTime = 0.0
                loadedProps = def.props
                enterCount += 1
                fadeAlpha = 1.0
                return .entered(id)
            }
        case .inside:
            activeTime += dt
            if fadeAlpha > 0.0 {
                fadeAlpha = max(0.0, fadeAlpha - dt / InteriorWorld.fadeHalfDuration)
            }
        case .exiting:
            transitionElapsed += dt
            fadeAlpha = min(transitionElapsed / InteriorWorld.fadeHalfDuration, 1.0)
            if transitionElapsed >= InteriorWorld.fadeHalfDuration {
                let id = active ?? .tideMart
                active = nil
                phase = .outside
                loadedProps = []
                localVelocity = SIMD2<Float>(0.0, 0.0)
                localSpeed = 0.0
                fadeAlpha = 1.0
                transitionElapsed = 0.0
                exitCount += 1
                return .exited(id)
            }
        case .outside:
            if fadeAlpha > 0.0 {
                fadeAlpha = max(0.0, fadeAlpha - dt / InteriorWorld.fadeHalfDuration)
            }
        }
        return nil
    }

    @discardableResult
    mutating func updatePlayer(deltaTime: Float, input: InteriorMoveInput) -> Float {
        guard phase == .inside, let id = active else { return 0.0 }
        let dt = deltaTime.isFinite ? min(max(deltaTime, 0.0), 0.1) : 0.0
        guard dt > 0.0 else { return 0.0 }
        let def = InteriorCatalog.definition(id)
        let yaw = input.cameraYaw.isFinite ? input.cameraYaw : 0.0
        let mx = input.move.x.isFinite ? min(max(input.move.x, -1.0), 1.0) : 0.0
        let my = input.move.y.isFinite ? min(max(input.move.y, -1.0), 1.0) : 0.0
        let forward = SIMD2<Float>(sinf(yaw), cosf(yaw))
        let right = SIMD2<Float>(-cosf(yaw), sinf(yaw))
        var dir = forward * my + right * mx
        var mag = simd_length(dir)
        if mag > 1.0 {
            dir /= mag
            mag = 1.0
        }
        if mag < 0.08 {
            dir = SIMD2<Float>(0.0, 0.0)
            mag = 0.0
        }
        let sprinting = input.sprint && mag > 0.0
        let desiredSpeed: Float = sprinting ? 5.2 : (input.run && mag > 0.0 ? 3.6 : 2.2)
        let desiredVelocity = dir * (desiredSpeed * mag)
        let blend = 1.0 - expf(-14.0 * dt)
        localVelocity += (desiredVelocity - localVelocity) * blend
        if !localVelocity.x.isFinite || !localVelocity.y.isFinite {
            localVelocity = SIMD2<Float>(0.0, 0.0)
        }
        if mag > 0.0 {
            localYaw = PlayerController.moveTowardAngle(
                current: localYaw, target: atan2f(dir.x, dir.y), maxStep: 12.0 * dt
            )
        }
        let origin = localPlayer
        let target = origin + localVelocity * dt
        let boxes = def.solidBoxes
        var resolved = PlayerController.resolveHorizontal(
            origin: origin, target: target, feetY: 0.0,
            radius: InteriorCatalog.playerRadius, height: 1.72, boxes: boxes
        )
        let margin: Float = 0.34
        resolved.x = min(max(resolved.x, -def.width * 0.5 + margin), def.width * 0.5 - margin)
        resolved.y = min(max(resolved.y, -def.depth * 0.5 + margin), def.depth * 0.5 - margin)
        if !resolved.x.isFinite || !resolved.y.isFinite { resolved = origin }
        localPlayer = resolved
        localSpeed = dt > 0.0 ? simd_distance(origin, resolved) / dt : 0.0
        return localSpeed
    }

    func nearestAction(to localPoint: SIMD2<Float>, maxDistance: Float? = nil) -> InteriorAction? {
        guard let def = activeDefinition else { return nil }
        var best: InteriorAction? = nil
        var bestDistance = Float.greatestFiniteMagnitude
        for action in def.actions {
            let limit = maxDistance ?? action.radius
            let distance = simd_distance(action.localPoint, localPoint)
            if distance <= limit && distance < bestDistance {
                bestDistance = distance
                best = action
            }
        }
        return best
    }

    func isNearExit(_ localPoint: SIMD2<Float>? = nil) -> Bool {
        guard let def = activeDefinition else { return false }
        let point = localPoint ?? localPlayer
        return simd_distance(point, def.exitPoint) <= InteriorCatalog.exitRadius
    }

    mutating func reset() {
        phase = .outside
        active = nil
        pendingEntry = nil
        loadedProps = []
        fadeAlpha = 0.0
        localPlayer = SIMD2<Float>(0.0, 0.0)
        localVelocity = SIMD2<Float>(0.0, 0.0)
        localSpeed = 0.0
        savedStreetPoint = SIMD2<Float>(0.0, 0.0)
        savedStreetYaw = 0.0
        transitionElapsed = 0.0
        activeTime = 0.0
    }
}

struct InteriorOfficer: Equatable {
    var id: Int
    var position: SIMD2<Float>
    var yaw: Float
}

struct InteriorPoliceUpdate: Equatable {
    let arrest: Bool
    let activeCount: Int
    let enteredThisFrame: Bool
}

struct InteriorPoliceTracker {
    static let maxOfficers = 2
    static let spawnDelay: Float = 0.7
    static let chaseSpeed: Float = 4.3
    static let arrestRange: Float = 1.25
    static let sightRange: Float = 15.0

    private(set) var officers: [InteriorOfficer] = []
    private(set) var spawnTimer: Float = 0.0
    private(set) var enteredCount: Int = 0
    private var nextID: Int = 1

    mutating func reset() {
        officers.removeAll()
        spawnTimer = 0.0
    }

    var nearestDistance: Float {
        guard let first = officers.first else { return Float.greatestFiniteMagnitude }
        return officers.reduce(Float.greatestFiniteMagnitude) { best, officer in
            min(best, simd_distance(officer.position, first.position))
        }
    }

    func nearestDistance(to point: SIMD2<Float>) -> Float {
        var best = Float.greatestFiniteMagnitude
        for officer in officers {
            best = min(best, simd_distance(officer.position, point))
        }
        return best
    }

    mutating func update(
        deltaTime: Float,
        interior: InteriorID?,
        playerLocal: SIMD2<Float>,
        wantedStars: Int
    ) -> InteriorPoliceUpdate {
        let dt = deltaTime.isFinite ? min(max(deltaTime, 0.0), 0.1) : 0.0
        guard let id = interior, wantedStars > 0 else {
            officers.removeAll()
            spawnTimer = 0.0
            return InteriorPoliceUpdate(arrest: false, activeCount: 0, enteredThisFrame: false)
        }
        let def = InteriorCatalog.definition(id)
        let desired = wantedStars >= 3 ? InteriorPoliceTracker.maxOfficers : 1
        var entered = false
        if officers.count < desired {
            spawnTimer += dt
            if spawnTimer >= InteriorPoliceTracker.spawnDelay {
                spawnTimer = 0.0
                let index = officers.count
                let offset: Float = index == 0 ? -1.15 : 1.15
                let door = SIMD2<Float>(
                    min(max(offset, -def.width * 0.5 + 0.6), def.width * 0.5 - 0.6),
                    def.exitPoint.y
                )
                officers.append(InteriorOfficer(
                    id: nextID, position: door,
                    yaw: atan2f(playerLocal.x - door.x, playerLocal.y - door.y)
                ))
                nextID += 1
                enteredCount += 1
                entered = true
            }
        }
        guard !officers.isEmpty else {
            return InteriorPoliceUpdate(arrest: false, activeCount: 0, enteredThisFrame: entered)
        }
        var arrest = false
        let boxes = def.solidBoxes
        let margin: Float = 0.3
        for index in officers.indices {
            var officer = officers[index]
            let toPlayer = playerLocal - officer.position
            let dist = simd_length(toPlayer)
            if dist <= InteriorPoliceTracker.arrestRange {
                arrest = true
                officer.yaw = atan2f(toPlayer.x, toPlayer.y)
                officers[index] = officer
                continue
            }
            let dir = dist > 0.0001 ? toPlayer / dist : SIMD2<Float>(0.0, 1.0)
            // If a counter or shelf blocks the straight line to the player, steer
            // to the nearest clear corner of the blocking prop first. Small
            // deterministic room navigation with no allocation.
            let clearance: Float = 0.3 + 0.10
            func blocks(_ box: CityCollisionBox, from a: SIMD2<Float>, to b: SIMD2<Float>) -> Bool {
                let loX = box.minX - clearance
                let hiX = box.maxX + clearance
                let loZ = box.minZ - clearance
                let hiZ = box.maxZ + clearance
                var t0: Float = 0.0
                var t1: Float = 1.0
                let dx = b.x - a.x
                let dz = b.y - a.y
                if abs(dx) < 0.000001 {
                    if a.x < loX || a.x > hiX { return false }
                } else {
                    var ta = (loX - a.x) / dx
                    var tb = (hiX - a.x) / dx
                    if ta > tb { let tmp = ta; ta = tb; tb = tmp }
                    t0 = max(t0, ta)
                    t1 = min(t1, tb)
                    if t0 > t1 { return false }
                }
                if abs(dz) < 0.000001 {
                    if a.y < loZ || a.y > hiZ { return false }
                } else {
                    var ta = (loZ - a.y) / dz
                    var tb = (hiZ - a.y) / dz
                    if ta > tb { let tmp = ta; ta = tb; tb = tmp }
                    t0 = max(t0, ta)
                    t1 = min(t1, tb)
                    if t0 > t1 { return false }
                }
                return t0 <= t1
            }
            var steer = dir
            if let blocker = boxes.first(where: { blocks($0, from: officer.position, to: playerLocal) }) {
                let cMinX = min(max(blocker.minX - clearance - 0.06, -def.width * 0.5 + margin), def.width * 0.5 - margin)
                let cMaxX = min(max(blocker.maxX + clearance + 0.06, -def.width * 0.5 + margin), def.width * 0.5 - margin)
                let cMinZ = min(max(blocker.minZ - clearance - 0.06, -def.depth * 0.5 + margin), def.depth * 0.5 - margin)
                let cMaxZ = min(max(blocker.maxZ + clearance + 0.06, -def.depth * 0.5 + margin), def.depth * 0.5 - margin)
                let centerX = (blocker.minX + blocker.maxX) * 0.5
                let centerZ = (blocker.minZ + blocker.maxZ) * 0.5
                // Walk around the side of the prop nearest the player: first
                // line up with that side on the officer's current end, then
                // move past the prop and let the straight line take over.
                let sideX = playerLocal.x >= centerX ? cMaxX : cMinX
                let exitZ = playerLocal.y <= blocker.minZ ? cMinZ : cMaxZ
                let officerOnX = abs(officer.position.x - sideX) < 0.14
                let officerZ = officer.position.y >= centerZ ? cMaxZ : cMinZ
                let waypoint = officerOnX
                    ? SIMD2<Float>(sideX, exitZ)
                    : SIMD2<Float>(sideX, officerZ)
                let toCorner = waypoint - officer.position
                let cornerLen = simd_length(toCorner)
                if cornerLen > 0.001 {
                    steer = toCorner / cornerLen
                }
            }
            officer.yaw = atan2f(steer.x, steer.y)
            let step = InteriorPoliceTracker.chaseSpeed * dt
            let target = officer.position + steer * step
            var resolved = PlayerController.resolveHorizontal(
                origin: officer.position, target: target, feetY: 0.0,
                radius: 0.3, height: 1.72, boxes: boxes
            )
            resolved.x = min(max(resolved.x, -def.width * 0.5 + margin), def.width * 0.5 - margin)
            resolved.y = min(max(resolved.y, -def.depth * 0.5 + margin), def.depth * 0.5 - margin)
            if resolved.x.isFinite && resolved.y.isFinite {
                officer.position = resolved
            }
            officers[index] = officer
        }
        if arrest {
            officers.removeAll()
            spawnTimer = 0.0
        }
        return InteriorPoliceUpdate(arrest: arrest, activeCount: officers.count, enteredThisFrame: entered)
    }
}

// MARK: - Property and upkeep

enum PropertyCatalog {
    static let safehousePrice = 12_000
    static let garageSlotPrice = 6_000
    static let safehouseWeeklyUpkeep = 120
    static let garageWeeklyUpkeep = 80
    static let upkeepPeriodDays = 7
    static let stashCapacity = 2_000
    static let safehouseSpawn = SIMD2<Float>(-122.0, -462.2)
    static let hospitalSpawn = SIMD2<Float>(-30.0, -472.0)

    static func weeklyUpkeep(ownsSafehouse: Bool, ownsGarageSlot: Bool) -> Int {
        (ownsSafehouse ? safehouseWeeklyUpkeep : 0) + (ownsGarageSlot ? garageWeeklyUpkeep : 0)
    }

    static func gameDay(elapsed: Float) -> Int {
        guard elapsed.isFinite, elapsed > 0.0 else { return 0 }
        return max(0, Int(floor(elapsed / DayNightCycle.cycleDuration)))
    }

    static func clockText(elapsed: Float) -> String {
        DayNightCycle.clockText(at: elapsed.isFinite ? max(elapsed, 0.0) : 0.0)
    }
}

struct UpkeepCharge: Equatable {
    let week: Int
    let gameDay: Int
    let clockText: String
    let due: Int
    let paid: Int
    let missed: Bool
}

enum PlayerDownKind: String, Codable, Equatable {
    case busted
    case wasted

    var title: String {
        switch self {
        case .busted: return "BUSTED"
        case .wasted: return "WASTED"
        }
    }
}

struct PlayerDownOutcome: Equatable {
    let kind: PlayerDownKind
    let lostCash: Int
    let respawnAtSafehouse: Bool
    let respawnPoint: SIMD2<Float>
    let clearWanted: Bool
    let bankAfter: Int
    let healthAfter: Float
}

enum PlayerDownRules {
    static let duration: Float = 3.2
    static let maxHealth: Float = 100.0
    static let wastedHealthAfter: Float = 100.0
    static let bustedHealthAfter: Float = 100.0

    static func bustedOutcome(
        cashOnHand: Int, bank: Int, stash: Int, ownsSafehouse: Bool
    ) -> PlayerDownOutcome {
        let lost = max(cashOnHand, 0)
        _ = stash
        return PlayerDownOutcome(
            kind: .busted, lostCash: lost,
            respawnAtSafehouse: ownsSafehouse,
            respawnPoint: ownsSafehouse ? PropertyCatalog.safehouseSpawn : PropertyCatalog.hospitalSpawn,
            clearWanted: true,
            bankAfter: max(bank, 0),
            healthAfter: bustedHealthAfter
        )
    }

    static func wastedOutcome(
        cashOnHand: Int, bank: Int, ownsSafehouse: Bool
    ) -> PlayerDownOutcome {
        PlayerDownOutcome(
            kind: .wasted, lostCash: 0,
            respawnAtSafehouse: ownsSafehouse,
            respawnPoint: ownsSafehouse ? PropertyCatalog.safehouseSpawn : PropertyCatalog.hospitalSpawn,
            clearWanted: true,
            bankAfter: max(bank, 0),
            healthAfter: wastedHealthAfter
        )
    }

    static func respawnDetail(atSafehouse: Bool, kind: PlayerDownKind, lostCash: Int) -> String {
        let place = atSafehouse ? "safehouse" : "hospital"
        switch kind {
        case .busted:
            if lostCash > 0 {
                return "Cash on hand lost: $\(lostCash). Respawning at \(place)."
            }
            return "No cash on hand. Respawning at \(place)."
        case .wasted:
            return "You wake up at the \(place). Cash and bank are safe."
        }
    }
}

struct PlayerDownState: Equatable {
    private(set) var active: Bool = false
    private(set) var kind: PlayerDownKind = .busted
    private(set) var remaining: Float = 0.0
    private(set) var duration: Float = PlayerDownRules.duration
    private(set) var lostCash: Int = 0
    private(set) var respawnAtSafehouse: Bool = false
    private(set) var respawnPoint = PropertyCatalog.hospitalSpawn
    private(set) var serial: Int = 0

    mutating func trigger(outcome: PlayerDownOutcome) -> Bool {
        guard !active else { return false }
        active = true
        kind = outcome.kind
        remaining = PlayerDownRules.duration
        duration = PlayerDownRules.duration
        lostCash = outcome.lostCash
        respawnAtSafehouse = outcome.respawnAtSafehouse
        respawnPoint = outcome.respawnPoint
        serial &+= 1
        return true
    }

    /// Advances the down timer. Returns true on the frame the respawn is due.
    mutating func update(deltaTime: Float) -> Bool {
        guard active else { return false }
        let dt = deltaTime.isFinite ? min(max(deltaTime, 0.0), 0.25) : 0.0
        remaining = max(0.0, remaining - dt)
        if remaining <= 0.0 {
            active = false
            return true
        }
        return false
    }

    mutating func cancel() {
        active = false
        remaining = 0.0
    }

    var fraction: Float {
        guard duration > 0.0 else { return 0.0 }
        return min(max(remaining / duration, 0.0), 1.0)
    }

    var titleText: String { kind.title }

    var subtitleText: String { respawnAtSafehouse ? "SAFEHOUSE" : "HOSPITAL" }

    var detailText: String {
        let place = respawnAtSafehouse ? "your safehouse" : "the hospital"
        switch kind {
        case .busted:
            if lostCash > 0 {
                return "Cash on hand lost: $\(lostCash). Respawning at \(place)."
            }
            return "No cash on hand. Respawning at \(place)."
        case .wasted:
            return "Cash and bank are safe. Respawning at \(place)."
        }
    }
}

// MARK: - Wanted depth

enum WantedCooldownRules {
    static let hiddenSecondsPerStar: Float = 4.0
    static let offRoadMultiplier: Float = 1.5
    static let insideBuildingMultiplier: Float = 2.0
    static let sightBreakConfirm: Float = 0.35

    static func isOnRoad(_ point: SIMD2<Float>) -> Bool {
        guard point.x.isFinite, point.y.isFinite else { return false }
        let dx = abs(point.x - CarWorld.nearestRoadLine(point.x))
        let dz = abs(point.y - CarWorld.nearestRoadLine(point.y))
        let roadHalfWidth: Float = 9.0
        return dx <= roadHalfWidth || dz <= roadHalfWidth
    }

    static func decayMultiplier(offRoad: Bool, insideBuilding: Bool) -> Float {
        if insideBuilding { return insideBuildingMultiplier }
        if offRoad { return offRoadMultiplier }
        return 1.0
    }

    static func secondsPerStar(offRoad: Bool, insideBuilding: Bool) -> Float {
        hiddenSecondsPerStar / decayMultiplier(offRoad: offRoad, insideBuilding: insideBuilding)
    }

    /// Deterministic cooldown table: how many seconds of being unseen each
    /// wanted level takes to lose one star.
    static func secondsPerStar(stars: Int, offRoad: Bool, insideBuilding: Bool) -> Float {
        let clamped = min(max(stars, 0), PoliceWorld.maxStars)
        guard clamped > 0 else { return 0.0 }
        // Higher heat takes a little longer to shake loose.
        let starScale: Float = 1.0 + Float(clamped - 1) * 0.08
        return secondsPerStar(offRoad: offRoad, insideBuilding: insideBuilding) * starScale
    }
}

// MARK: - Street events

enum StreetEventKind: String, CaseIterable, Equatable {
    case mugging
    case brokenDownCar
    case beachRaceFlag
    case policeCheckpoint
    case cashVan
}

enum StreetEventChoice: String, CaseIterable, Equatable {
    case stop
    case help
    case rob
    case pass
    case startRace
    case leave

    var title: String {
        switch self {
        case .stop: return "STOP MUGGING"
        case .help: return "HELP ($60)"
        case .rob: return "ROB"
        case .pass: return "PASS THROUGH"
        case .startRace: return "START RACE"
        case .leave: return "LEAVE"
        }
    }
}

struct StreetEvent: Equatable {
    let id: Int
    let kind: StreetEventKind
    var position: SIMD2<Float>
    var remaining: Float
    var timeToLive: Float
    var walkedInto: Bool
    var triggerCount: Int
}

struct StreetEventContext: Equatable {
    var player: SIMD2<Float>
    var onFoot: Bool = true
    var insideInterior: Bool = false
    var wantedStars: Int = 0
    var nightFactor: Float = 0.0

    init(
        player: SIMD2<Float>, onFoot: Bool = true, insideInterior: Bool = false,
        wantedStars: Int = 0, nightFactor: Float = 0.0
    ) {
        self.player = player
        self.onFoot = onFoot
        self.insideInterior = insideInterior
        self.wantedStars = wantedStars
        self.nightFactor = nightFactor
    }
}

struct StreetEventOutcome: Equatable {
    let kind: StreetEventKind
    let choice: StreetEventChoice
    let cashReward: Int
    let wantedDelta: Int
    let startsRace: Bool
    let message: String
}

struct StreetEventUpdate: Equatable {
    var spawned: StreetEventKind? = nil
    var expired: StreetEventKind? = nil
    var triggered: StreetEventKind? = nil
    var readyEventID: Int? = nil
}

struct StreetEventLocation: Equatable {
    let kind: StreetEventKind
    let position: SIMD2<Float>
    let radius: Float
    let timeToLive: Float
    let title: String
}

enum StreetEventCatalog {
    static let triggerRadius: Float = 2.7
    static let maxActive = 2
    static let spawnInterval: Float = 11.0
    static let nightThreshold: Float = 0.45

    static let mugging = StreetEventLocation(
        kind: .mugging, position: SIMD2<Float>(-24.0, -469.0), radius: triggerRadius,
        timeToLive: 80.0, title: "MUGGING"
    )
    static let brokenDownCar = StreetEventLocation(
        kind: .brokenDownCar, position: SIMD2<Float>(-120.0, -466.0), radius: triggerRadius,
        timeToLive: 85.0, title: "BROKEN-DOWN CAR"
    )
    static let beachRaceFlag = StreetEventLocation(
        kind: .beachRaceFlag, position: SIMD2<Float>(-46.0, -498.0), radius: triggerRadius + 0.4,
        timeToLive: 70.0, title: "BEACH RACE FLAG"
    )
    static let policeCheckpoint = StreetEventLocation(
        kind: .policeCheckpoint, position: SIMD2<Float>(60.0, -450.0), radius: triggerRadius,
        timeToLive: 75.0, title: "POLICE CHECKPOINT"
    )
    static let cashVan = StreetEventLocation(
        kind: .cashVan, position: SIMD2<Float>(0.0, -300.0), radius: triggerRadius + 0.3,
        timeToLive: 55.0, title: "CASH VAN"
    )

    static func location(for kind: StreetEventKind) -> StreetEventLocation {
        switch kind {
        case .mugging: return mugging
        case .brokenDownCar: return brokenDownCar
        case .beachRaceFlag: return beachRaceFlag
        case .policeCheckpoint: return policeCheckpoint
        case .cashVan: return cashVan
        }
    }

    static func allowedChoices(for kind: StreetEventKind) -> [StreetEventChoice] {
        switch kind {
        case .mugging: return [.stop]
        case .brokenDownCar: return [.help, .rob, .leave]
        case .beachRaceFlag: return [.startRace, .leave]
        case .policeCheckpoint: return [.pass, .leave]
        case .cashVan: return [.rob, .leave]
        }
    }

    static func defaultChoice(for kind: StreetEventKind) -> StreetEventChoice {
        switch kind {
        case .mugging: return .stop
        case .brokenDownCar: return .help
        case .beachRaceFlag: return .startRace
        case .policeCheckpoint: return .pass
        case .cashVan: return .rob
        }
    }

    static func prompt(for kind: StreetEventKind) -> String {
        switch kind {
        case .mugging: return "STOP MUGGING"
        case .brokenDownCar: return "BROKEN-DOWN CAR"
        case .beachRaceFlag: return "BEACH RACE FLAG"
        case .policeCheckpoint: return "POLICE CHECKPOINT"
        case .cashVan: return "ROB CASH VAN"
        }
    }

    static func body(for kind: StreetEventKind) -> String {
        switch kind {
        case .mugging:
            return "A mugger has cornered a passer-by. Step in and stop it."
        case .brokenDownCar:
            return "A driver is stranded on the roadside. Help push the car clear, or rob the driver."
        case .beachRaceFlag:
            return "A race flag is up on the sand. Take it and start a beach street race."
        case .policeCheckpoint:
            return "Police are checking cars on the coastal road. Pass through, or leave the scene."
        case .cashVan:
            return "A cash van sits with its doors open. Rob it for $300 and raise your wanted level."
        }
    }

    static func canSpawn(
        _ kind: StreetEventKind, context: StreetEventContext
    ) -> Bool {
        guard context.player.x.isFinite, context.player.y.isFinite else { return false }
        switch kind {
        case .mugging, .brokenDownCar, .policeCheckpoint:
            return true
        case .beachRaceFlag:
            return context.nightFactor >= nightThreshold
        case .cashVan:
            return context.wantedStars >= 3
        }
    }
}

struct StreetEventWorld {
    private(set) var events: [StreetEvent] = []
    private(set) var spawnTimer: Float = 2.0
    private(set) var spawnedCount: Int = 0
    private(set) var expiredCount: Int = 0
    private(set) var triggeredCount: Int = 0
    private(set) var resolvedCount: Int = 0
    private(set) var readyEventID: Int? = nil
    private var nextID: Int = 1
    private var cursor: Int = 0

    func event(withID id: Int) -> StreetEvent? {
        events.first { $0.id == id }
    }

    func nearestEvent(to point: SIMD2<Float>, maxDistance: Float? = nil) -> StreetEvent? {
        guard point.x.isFinite, point.y.isFinite else { return nil }
        var best: StreetEvent? = nil
        var bestDistance = Float.greatestFiniteMagnitude
        for event in events {
            let loc = StreetEventCatalog.location(for: event.kind)
            let limit = maxDistance ?? loc.radius
            let distance = simd_distance(event.position, point)
            if distance <= limit && distance < bestDistance {
                bestDistance = distance
                best = event
            }
        }
        return best
    }

    @discardableResult
    mutating func forceSpawn(
        _ kind: StreetEventKind,
        at position: SIMD2<Float>? = nil,
        timeToLive: Float? = nil
    ) -> Int? {
        guard events.count < StreetEventCatalog.maxActive else { return nil }
        let loc = StreetEventCatalog.location(for: kind)
        let point = position ?? loc.position
        guard point.x.isFinite, point.y.isFinite else { return nil }
        let ttl = max(timeToLive ?? loc.timeToLive, 0.1)
        let event = StreetEvent(
            id: nextID, kind: kind, position: point, remaining: ttl,
            timeToLive: ttl, walkedInto: false, triggerCount: 0
        )
        nextID += 1
        events.append(event)
        spawnedCount += 1
        return event.id
    }

    @discardableResult
    mutating func update(deltaTime: Float, context: StreetEventContext) -> StreetEventUpdate {
        let dt = deltaTime.isFinite ? min(max(deltaTime, 0.0), 0.5) : 0.0
        var result = StreetEventUpdate()
        if dt <= 0.0 { return result }

        // Timers and expiry.
        var index = events.count - 1
        while index >= 0 {
            events[index].remaining -= dt
            if events[index].remaining <= 0.0 {
                if readyEventID == events[index].id { readyEventID = nil }
                result.expired = events[index].kind
                events.remove(at: index)
                expiredCount += 1
            }
            index -= 1
        }

        // Trigger when the player walks into an event.
        if context.onFoot && !context.insideInterior && context.player.x.isFinite && context.player.y.isFinite {
            for i in events.indices {
                let loc = StreetEventCatalog.location(for: events[i].kind)
                if simd_distance(events[i].position, context.player) <= loc.radius {
                    if !events[i].walkedInto {
                        events[i].walkedInto = true
                        events[i].triggerCount += 1
                        triggeredCount += 1
                        result.triggered = events[i].kind
                        readyEventID = events[i].id
                        result.readyEventID = events[i].id
                    }
                }
            }
        }

        // Spawn a new event on a timer when there is room.
        spawnTimer -= dt
        if spawnTimer <= 0.0 && events.count < StreetEventCatalog.maxActive && !context.insideInterior {
            spawnTimer = StreetEventCatalog.spawnInterval
            let kinds = StreetEventKind.allCases
            let start = ((cursor % kinds.count) + kinds.count) % kinds.count
            cursor += 1
            for offset in 0..<kinds.count {
                let candidate = kinds[(start + offset) % kinds.count]
                guard StreetEventCatalog.canSpawn(candidate, context: context) else { continue }
                let loc = StreetEventCatalog.location(for: candidate)
                if events.contains(where: { simd_distance($0.position, loc.position) < 4.0 }) { continue }
                if simd_distance(loc.position, context.player) < 10.0 && offset < kinds.count - 1 { continue }
                if let id = forceSpawn(candidate) {
                    _ = id
                    result.spawned = candidate
                    break
                }
            }
        }
        return result
    }

    mutating func resolve(
        eventID: Int, choice: StreetEventChoice, context: StreetEventContext
    ) -> StreetEventOutcome? {
        guard let index = events.firstIndex(where: { $0.id == eventID }) else { return nil }
        let event = events[index]
        guard StreetEventCatalog.allowedChoices(for: event.kind).contains(choice) else { return nil }
        if event.kind == .cashVan && choice == .rob && context.wantedStars < 3 {
            return nil
        }
        let outcome: StreetEventOutcome
        switch (event.kind, choice) {
        case (.mugging, .stop):
            outcome = StreetEventOutcome(
                kind: .mugging, choice: .stop, cashReward: 75, wantedDelta: 0,
                startsRace: false, message: "Mugging stopped. Grateful victim hands you $75."
            )
        case (.brokenDownCar, .help):
            outcome = StreetEventOutcome(
                kind: .brokenDownCar, choice: .help, cashReward: 60, wantedDelta: 0,
                startsRace: false, message: "You helped push the car clear. Driver tips you $60."
            )
        case (.brokenDownCar, .rob):
            outcome = StreetEventOutcome(
                kind: .brokenDownCar, choice: .rob, cashReward: 180, wantedDelta: 1,
                startsRace: false, message: "You robbed the stranded driver of $180. Wanted +1."
            )
        case (.beachRaceFlag, .startRace):
            outcome = StreetEventOutcome(
                kind: .beachRaceFlag, choice: .startRace, cashReward: 0, wantedDelta: 0,
                startsRace: true, message: "Beach race flag taken. Find a car and hit the start line."
            )
        case (.policeCheckpoint, .pass):
            let heat = context.wantedStars > 0
                ? "The checkpoint radio lights up. Roll through before they block the road!"
                : "Papers check out. The checkpoint waves you on."
            outcome = StreetEventOutcome(
                kind: .policeCheckpoint, choice: .pass, cashReward: 0, wantedDelta: 0,
                startsRace: false, message: heat
            )
        case (.cashVan, .rob):
            outcome = StreetEventOutcome(
                kind: .cashVan, choice: .rob, cashReward: 300, wantedDelta: 1,
                startsRace: false, message: "Cash van pried open. Took $300. Wanted +1."
            )
        default:
            outcome = StreetEventOutcome(
                kind: event.kind, choice: choice, cashReward: 0, wantedDelta: 0,
                startsRace: false, message: "You leave the scene."
            )
        }
        if readyEventID == eventID { readyEventID = nil }
        events.remove(at: index)
        resolvedCount += 1
        return outcome
    }

    mutating func dismiss(eventID: Int) {
        guard let index = events.firstIndex(where: { $0.id == eventID }) else { return }
        if readyEventID == eventID { readyEventID = nil }
        events.remove(at: index)
        resolvedCount += 1
    }

    mutating func reset() {
        events.removeAll()
        spawnTimer = 2.0
        readyEventID = nil
        cursor = 0
    }
}

// MARK: - Map markers

enum M12MapMarkerKind: String, Equatable {
    case shop
    case safehouse
    case garageSlot
    case mission
    case streetEvent
    case interior
}

struct M12MapMarker: Equatable {
    let id: String
    let title: String
    let position: SIMD2<Float>
    let kind: M12MapMarkerKind
    let owned: Bool
    let locked: Bool
}

enum M12MapRules {
    static func markers(
        ownsSafehouse: Bool,
        ownsGarageSlot: Bool,
        activeInterior: InteriorID?,
        missionMarkers: [MissionMarker],
        streetEvents: [StreetEvent]
    ) -> [M12MapMarker] {
        var result: [M12MapMarker] = []
        for shop in ShopCatalog.all {
            let interior = InteriorCatalog.interior(forShopKind: shop.kind)
            let door = InteriorCatalog.definition(interior).streetDoor
            result.append(M12MapMarker(
                id: "shop-\(shop.id)", title: shop.name, position: door,
                kind: .shop, owned: false, locked: false
            ))
        }
        result.append(M12MapMarker(
            id: "safehouse", title: ownsSafehouse ? "YOUR SAFEHOUSE" : "SAFEHOUSE · $12,000",
            position: InteriorCatalog.safehouse.streetDoor, kind: .safehouse,
            owned: ownsSafehouse, locked: !ownsSafehouse
        ))
        result.append(M12MapMarker(
            id: "garageSlot", title: ownsGarageSlot ? "GARAGE SLOT · STORED" : "GARAGE SLOT · $6,000",
            position: InteriorCatalog.marisolGarage.streetDoor, kind: .garageSlot,
            owned: ownsGarageSlot, locked: !ownsGarageSlot
        ))
        for (index, marker) in missionMarkers.enumerated() {
            result.append(M12MapMarker(
                id: "mission-\(index)", title: marker.title,
                position: marker.position, kind: .mission, owned: false, locked: false
            ))
        }
        for event in streetEvents {
            result.append(M12MapMarker(
                id: "event-\(event.id)", title: StreetEventCatalog.location(for: event.kind).title,
                position: event.position, kind: .streetEvent, owned: false, locked: false
            ))
        }
        if let id = activeInterior {
            let def = InteriorCatalog.definition(id)
            result.append(M12MapMarker(
                id: "interior-\(id.rawValue)", title: "YOU · \(def.name)",
                position: def.streetDoor, kind: .interior, owned: true, locked: false
            ))
        }
        return result
    }

    static func mapPlayerPosition(interior: InteriorID?, streetPoint: SIMD2<Float>) -> SIMD2<Float> {
        guard let id = interior else { return streetPoint }
        return InteriorCatalog.definition(id).streetDoor
    }
}

// MARK: - Mixed soak simulation

struct M12SoakReport: Equatable {
    let frames: Int
    let m11Report: M11HeavyFrameReport
    let maxLoadedInteriors: Int
    let maxLoadedProps: Int
    let interiorEnterCount: Int
    let interiorExitCount: Int
    let interiorArrests: Int
    let eventsSpawned: Int
    let eventsTriggered: Int
    let eventsResolved: Int
    let eventsExpired: Int
    let missionRuns: Int
    let missionPayout: Int
    let upkeepCharges: Int
    let upkeepPaid: Int
    let maxDrawCallsEstimate: Int
    let memoryBytesEstimate: Int
    let allWithinCaps: Bool
}

enum M12SoakSimulation {
    static func run(frames: Int = 3600, quality: GraphicsQuality = .high) -> M12SoakReport {
        let count = max(frames, 0)
        let dt: Float = 1.0 / 60.0
        let m11 = M11HeavyFrameSimulation.run(frames: count, quality: quality)
        var economy = EconomyWorld()
        economy.addCash(200_000)
        _ = economy.buySafehouse(gameDay: 0)
        _ = economy.buyGarageSlot(gameDay: 0)
        _ = economy.buyCar(.sedan)
        var interiors = InteriorWorld()
        var interiorPolice = InteriorPoliceTracker()
        var events = StreetEventWorld()
        var courier = MissionWorld()
        var bounty = MissionWorld()
        var maxLoadedInteriors = 0
        var maxLoadedProps = 0
        var interiorArrests = 0
        var eventsSpawned = 0
        var eventsTriggered = 0
        var eventsResolved = 0
        var eventsExpired = 0
        var missionRuns = 0
        var missionPayout = 0
        var upkeepCharges = 0
        var upkeepPaid = 0
        var maxDraw = m11.maxDrawCallsEstimate
        var street = SIMD2<Float>(-24.0, -467.0)
        var interiorCursor = 0

        for frame in 0..<count {
            let t = Float(frame) * dt
            // Interiors cycle: enter, walk, maybe trigger interior police, exit.
            if interiors.phase == .outside && frame % 240 == 30 {
                let id = InteriorID.allCases[interiorCursor % InteriorID.allCases.count]
                interiorCursor += 1
                _ = interiors.requestEnter(id, from: street, streetYaw: 0.0, onFoot: true)
            }
            if interiors.phase == .entering || interiors.phase == .exiting {
                _ = interiors.update(deltaTime: dt)
            } else if interiors.phase == .inside {
                _ = interiors.update(deltaTime: dt)
                let phaseStep = Float(frame % 200) / 200.0
                let input = InteriorMoveInput(
                    move: SIMD2<Float>(sinf(phaseStep * 6.283) * 0.6, cosf(phaseStep * 6.283) * 0.6),
                    cameraYaw: 0.0
                )
                _ = interiors.updatePlayer(deltaTime: dt, input: input)
                let wanted = frame % 120 < 60 ? 2 : 0
                let policeResult = interiorPolice.update(
                    deltaTime: dt, interior: interiors.active,
                    playerLocal: interiors.localPlayer, wantedStars: wanted
                )
                if policeResult.arrest { interiorArrests += 1 }
                if frame % 240 == 220 && interiors.isNearExit() == false {
                    // Finish the visit with an explicit exit request.
                    _ = interiors.requestExit()
                }
            } else {
                _ = interiors.update(deltaTime: dt)
            }
            maxLoadedInteriors = max(maxLoadedInteriors, interiors.loadedInteriorIDs.count)
            maxLoadedProps = max(maxLoadedProps, interiors.loadedPropCount)
            if interiors.phase == .inside && interiors.isNearExit() && frame % 3 == 0 {
                _ = interiors.requestExit()
            }

            // Street events tick with night and heat conditions.
            let night: Float = (frame / 300) % 2 == 0 ? 0.8 : 0.1
            let stars = (frame / 400) % 5
            let eventContext = StreetEventContext(
                player: street, onFoot: true, insideInterior: interiors.phase != .outside,
                wantedStars: stars, nightFactor: night
            )
            let eventUpdate = events.update(deltaTime: dt, context: eventContext)
            if eventUpdate.spawned != nil { eventsSpawned += 1 }
            if eventUpdate.triggered != nil { eventsTriggered += 1 }
            if eventUpdate.expired != nil { eventsExpired += 1 }
            if let readyID = events.readyEventID, let event = events.event(withID: readyID) {
                let choice = StreetEventCatalog.defaultChoice(for: event.kind)
                if let outcome = events.resolve(eventID: readyID, choice: choice, context: eventContext) {
                    eventsResolved += 1
                    if outcome.cashReward > 0 { economy.addCash(outcome.cashReward) }
                }
            }

            // Courier runs start every 900 frames and advance to completion.
            if !courier.isActive && frame % 900 == 0 {
                if courier.start(.courier) {
                    missionRuns += 1
                    missionPayout -= 0
                }
            }
            if courier.isActive, courier.activeKind == .courier {
                let ctx = MissionPlayerContext(
                    position: courier.marker?.position ?? SIMD2<Float>(0, 0),
                    inCar: true, carSpeed: 0.0, wantedStars: 0, busted: false
                )
                _ = courier.update(deltaTime: 0.016, context: ctx)
                let paid = courier.takePendingPayout()
                if paid > 0 {
                    economy.addCash(paid)
                    missionPayout += paid
                }
                if let result = courier.lastResult, result.kind == .courier, result.success {
                    missionPayout += result.reward
                    _ = courier.start(.courier)
                }
            }

            // Bounty runs on the other half.
            if !bounty.isActive && frame % 900 == 450 {
                if bounty.start(.bounty) {
                    missionRuns += 1
                }
            }
            if bounty.isActive, bounty.activeKind == .bounty {
                let target = bounty.bountyTargetPosition
                let ctx = MissionPlayerContext(
                    position: target, inCar: false, carSpeed: 0.0, wantedStars: 0, busted: false
                )
                _ = bounty.update(deltaTime: dt, context: ctx)
                if let result = bounty.lastResult, result.kind == .bounty, result.success {
                    missionPayout += result.reward
                    economy.addCash(result.reward)
                }
            }

            // Property upkeep once per synthetic game day.
            let gameDay = Int(t * 20.0)
            if let charge = economy.processUpkeep(gameDay: gameDay) {
                upkeepCharges += 1
                upkeepPaid += charge.paid
            }
            let draw = m11.maxDrawCallsEstimate
                + interiors.loadedPropCount / 8
                + (events.events.count * 2)
                + interiors.loadedInteriorIDs.count * 4
            maxDraw = max(maxDraw, draw)
        }
        // Leave the last room cleanly so the report reflects the settled
        // outside state after the soak, not a fade caught mid-transition.
        if interiors.phase == .entering {
            for _ in 0..<20 { _ = interiors.update(deltaTime: dt) }
        }
        if interiors.phase == .inside { _ = interiors.requestExit() }
        for _ in 0..<60 { _ = interiors.update(deltaTime: dt) }
        if maxLoadedInteriors < interiors.loadedInteriorIDs.count {
            maxLoadedInteriors = interiors.loadedInteriorIDs.count
        }
        let memory = m11.memoryBytesEstimate
            + InteriorStreamingBudget.memoryEstimate(
                loadedInteriors: maxLoadedInteriors, loadedProps: maxLoadedProps
            )
            + events.events.count * 128
        let memoryOK = memory <= 128 * 1024
        let interiorOK = maxLoadedInteriors <= InteriorStreamingBudget.maxLoadedInteriors
            && maxLoadedProps <= InteriorStreamingBudget.maxLoadedProps
            && InteriorStreamingBudget.memoryEstimate(
                loadedInteriors: maxLoadedInteriors, loadedProps: maxLoadedProps
            ) <= InteriorStreamingBudget.maxTotalBytes
            && interiors.loadedInteriorIDs.isEmpty
            && interiors.fadeAlpha <= 0.001
        let missionOK = missionRuns > 0 && missionPayout > 0 && upkeepCharges > 0 && upkeepPaid > 0
        let drawOK = maxDraw <= M11DamageBudget.maxPiecesPerFrame
            + SkidMarkPool.capacity + SmokePuffPool.capacity + SplashPuffPool.capacity + 96
        return M12SoakReport(
            frames: count,
            m11Report: m11,
            maxLoadedInteriors: maxLoadedInteriors,
            maxLoadedProps: maxLoadedProps,
            interiorEnterCount: interiors.enterCount,
            interiorExitCount: interiors.exitCount,
            interiorArrests: interiorArrests,
            eventsSpawned: eventsSpawned,
            eventsTriggered: eventsTriggered,
            eventsResolved: eventsResolved,
            eventsExpired: eventsExpired,
            missionRuns: missionRuns,
            missionPayout: missionPayout,
            upkeepCharges: upkeepCharges,
            upkeepPaid: upkeepPaid,
            maxDrawCallsEstimate: maxDraw,
            memoryBytesEstimate: memory,
            allWithinCaps: m11.allWithinCaps && interiorOK && memoryOK && missionOK && drawOK
        )
    }
}
