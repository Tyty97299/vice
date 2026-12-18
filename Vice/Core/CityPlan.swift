import Foundation
import simd

// M3 Marisol district. Everything here is pure integer/float math with a fixed
// seed, so every run produces the same 8 x 8 grid of 150 m cells (1.2 km x
// 1.2 km). Row 0 is the beach strip (ocean, sand, promenade); rows 1...7 are
// city blocks with roads, raised sidewalks, buildings, courtyards, palms and
// lamps. The renderer draws shared instanced prototypes from these specs.

struct CityChunkCoord: Hashable {
    let col: Int
    let row: Int
}

enum BuildingStyle: Int {
    case artDeco = 0
    case modern = 1
}

enum CityFacadeSide: Int {
    case positiveZ = 0
    case negativeZ = 1
    case positiveX = 2
    case negativeX = 3
}

/// Indices into the shared instanced prototype library. The order must match
/// `ProceduralMesh.cityPrototypes()`.
enum CityProto {
    static let road = 0
    static let sidewalk = 1
    static let courtyard = 2
    static let promenade = 3
    static let sand = 4
    static let water = 5

    static let buildingFloorMin = 3
    static let buildingFloorMax = 14
    static let floorsPerStyle = buildingFloorMax - buildingFloorMin + 1
    static let buildingStyleCount = 2
    static let buildingBase = 6
    static let buildingCount = floorsPerStyle * buildingStyleCount

    static let signWords = ["MARISOL", "VICE", "CORAL", "LUNA", "PALMS", "TIDE", "OCEAN", "DECO", "SOLAR", "AURA"]
    static let signBase = buildingBase + buildingCount
    static let signCount = signWords.count
    static let palm = signBase + signCount
    static let lamp = palm + 1
    static let player = lamp + 1

    // M4 car prototypes: four car bodies in CarKind order, then lamps and beams.
    static let carBase = player + 1
    static let carCount = 4
    static let headlight = carBase + carCount
    static let taillight = headlight + 1
    static let brakeLight = taillight + 1
    static let headlightBeam = brakeLight + 1
    static let carWheel = headlightBeam + 1

    // M5 articulated character parts (ten shared prototypes).
    static let charHips = carWheel + 1
    static let charTorso = charHips + 1
    static let charNeck = charTorso + 1
    static let charHead = charNeck + 1
    static let charUpperArm = charHead + 1
    static let charLowerArm = charUpperArm + 1
    static let charHand = charLowerArm + 1
    static let charUpperLeg = charHand + 1
    static let charLowerLeg = charUpperLeg + 1
    static let charFoot = charLowerLeg + 1
    static let charPartCount = 10

    // M5 street props, fire escapes and neon light pools.
    static let bench = charFoot + 1
    static let bin = bench + 1
    static let hydrant = bin + 1
    static let trafficLight = hydrant + 1
    static let busStop = trafficLight + 1
    static let roadSign = busStop + 1
    static let fireEscape = roadSign + 1
    static let poolBase = fireEscape + 1
    static let poolCount = 5

    // M6 pedestrians, accessories, police fleet, helicopter and street props.
    static let pedStyleCount = 8
    static let pedPoliceStyle = 7
    static let pedPartCount = 10
    static let pedBase = poolBase + poolCount
    static let bag = pedBase + pedStyleCount * pedPartCount
    static let phone = bag + 1
    static let policeCar = phone + 1
    static let interceptorCar = policeCar + 1
    static let policeLensRed = interceptorCar + 1
    static let policeLensBlue = policeLensRed + 1
    static let poolRed = policeLensBlue + 1
    static let poolBlue = poolRed + 1
    static let heliBody = poolBlue + 1
    static let heliRotor = heliBody + 1
    static let searchlight = heliRotor + 1
    /// M27: true for every flag-25 lamp pool prototype. Pool prototypes are
    /// drawn in a separate additive pass after all opaque city geometry.
    static func isLightPool(_ proto: Int) -> Bool {
        (proto >= poolBase && proto < poolBase + poolCount)
            || proto == poolRed || proto == poolBlue || proto == searchlight
    }
    static let spikeStrip = searchlight + 1
    static let roadblockBarrier = spikeStrip + 1

    // M7 outfits, storefronts, cash pickups and mission markers.
    static let m7OutfitBase = roadblockBarrier + 1
    static let m7OutfitCount = 3
    static let m7OutfitPartCount = 10
    static let storeClothing = m7OutfitBase + m7OutfitCount * m7OutfitPartCount
    static let storeConvenience = storeClothing + 1
    static let storeHardware = storeConvenience + 1
    static let storeGarage = storeHardware + 1
    static let cashBundle = storeGarage + 1
    static let missionBeaconGold = cashBundle + 1
    static let missionBeaconCyan = missionBeaconGold + 1

    // M9 street decals and facade/street details appended after M7 so every
    // existing prototype index stays stable.
    static let decalCrosswalk = missionBeaconCyan + 1
    static let decalManhole = decalCrosswalk + 1
    static let decalDrain = decalManhole + 1
    static let decalPatch = decalDrain + 1
    static let decalStain = decalPatch + 1
    static let decalCount = 5
    static let propACUnit = decalStain + 1
    static let propBalcony = propACUnit + 1
    static let propLaundry = propBalcony + 1
    static let propUtilityPole = propLaundry + 1
    static let propTrash = propUtilityPole + 1
    static let propWiper = propTrash + 1
    static let propSpray = propWiper + 1
    static let propNeonTube = propSpray + 1
    static let m9PropCount = 8

    // M11 car bodies, motorcycle and damage/effect meshes appended after M9 so
    // every existing prototype index stays stable.
    static let m11CarBase = propNeonTube + 1
    static let m11CarCount = 6
    static let m11Dent = m11CarBase + m11CarCount
    static let m11GlassCrack = m11Dent + 1
    static let m11GlassShattered = m11GlassCrack + 1
    static let m11HangingBumper = m11GlassShattered + 1
    static let m11BrokenLamp = m11HangingBumper + 1
    static let m11Smoke = m11BrokenLamp + 1
    static let m11Fire = m11Smoke + 1
    static let m11SkidMark = m11Fire + 1
    static let m11Splash = m11SkidMark + 1
    static let m11ReverseLamp = m11Splash + 1
    static let m11IndicatorLamp = m11ReverseLamp + 1
    static let m11Wiper = m11IndicatorLamp + 1
    static let m11RepairSpark = m11Wiper + 1
    static let m11EffectCount = 13

    // M12 interior room shell and prop prototypes appended after M11 so every
    // existing prototype index stays stable.
    static let m12InteriorBase = m11RepairSpark + 1
    static let m12Floor = m12InteriorBase
    static let m12Wall = m12Floor + 1
    static let m12Ceiling = m12Wall + 1
    static let m12Shelf = m12Ceiling + 1
    static let m12Counter = m12Shelf + 1
    static let m12Register = m12Counter + 1
    static let m12Fridge = m12Register + 1
    static let m12Rack = m12Fridge + 1
    static let m12Mirror = m12Rack + 1
    static let m12ChangingRoom = m12Mirror + 1
    static let m12CashierDesk = m12ChangingRoom + 1
    static let m12Lift = m12CashierDesk + 1
    static let m12ToolWall = m12Lift + 1
    static let m12Workbench = m12ToolWall + 1
    static let m12Bed = m12Workbench + 1
    static let m12Wardrobe = m12Bed + 1
    static let m12TV = m12Wardrobe + 1
    static let m12Drawer = m12TV + 1
    static let m12Crate = m12Drawer + 1
    static let m12Plant = m12Crate + 1
    static let m12Chair = m12Plant + 1
    static let m12Door = m12Chair + 1
    static let m12LampBase = m12Door + 1
    static let m12LampCount = 5
    static let m12PropCount = 22 + m12LampCount
    // M13 combat effects: tracer, muzzle flash, spark, dust, blood and casing.
    static let m13EffectBase = m12LampBase + m12LampCount
    static let m13Tracer = m13EffectBase
    static let m13MuzzleFlash = m13Tracer + 1
    static let m13Spark = m13MuzzleFlash + 1
    static let m13Dust = m13Spark + 1
    static let m13Blood = m13Dust + 1
    static let m13Casing = m13Blood + 1
    static let m13EffectCount = 6
    // M14 street, rooftop and contact-shadow props appended after M13 so
    // every existing prototype index stays stable.
    static let m14PropBase = m13EffectBase + m13EffectCount
    static let m14PropCount = M14PropCatalog.count
    // M15 atlas-textured signs, billboards, road markings, plates and
    // vending/ATM fronts append after M14 so old indices stay stable.
    static let m15PropBase = m14PropBase + m14PropCount
    static let m15PropCount = M15PropCatalog.count
    // M17 stepped downtown tower prototypes append after M15 so every old
    // prototype index stays stable.
    static let m17TowerBase = m15PropBase + m15PropCount
    static let m17TowerCount = 2
    // M22 Phase 4: simplified LOD copies and new city life props append after
    // M17 so every existing prototype index stays stable.
    static let m22Base = m17TowerBase + m17TowerCount
    static let m22PalmLodMid = m22Base
    static let m22PalmLodFar = m22PalmLodMid + 1
    static let m22LampLodMid = m22PalmLodFar + 1
    static let m22LampLodFar = m22LampLodMid + 1
    static let m22BenchLodMid = m22LampLodFar + 1
    static let m22BenchLodFar = m22BenchLodMid + 1
    static let m22BinLodMid = m22BenchLodFar + 1
    static let m22BinLodFar = m22BinLodMid + 1
    static let m22Bollard = m22BinLodFar + 1
    static let m22BollardLodFar = m22Bollard + 1
    static let m22PromenadeLamp = m22BollardLodFar + 1
    static let m22CityLamp = m22PromenadeLamp + 1
    static let m22SeaWall = m22CityLamp + 1
    static let m22LifeguardTower = m22SeaWall + 1
    static let m22LifeguardTowerLodFar = m22LifeguardTower + 1
    static let m22DuneGrass = m22LifeguardTowerLodFar + 1
    static let m22Rock = m22DuneGrass + 1
    static let m22Buoy = m22Rock + 1
    static let m22Shower = m22Buoy + 1
    static let m22FoamStrip = m22Shower + 1
    static let m22PalmTall = m22FoamStrip + 1
    static let m22CarLodMid = m22PalmTall + 1
    static let m22CarLodFar = m22CarLodMid + 1
    static let m22PropCount = 23
    // M26 distant skyline backdrop appended after M22 so every old prototype
    // index stays stable.
    static let m26Skyline = m22Base + m22PropCount
    // M30 Harbor SUV gets its own prototype appended after the M26 skyline so
    // every old prototype index stays stable and the van mesh is never reused.
    static let m30SuvCar = m26Skyline + 1
    // M34 damaged car body variants (body / roof / roofBody), 11 car kinds
    // each, appended after the SUV so every old prototype index stays stable.
    static let m34DamagedBase = m30SuvCar + 1
    static let m34DamagedPerKind = 3
    static let m34DamagedCount = 11 * m34DamagedPerKind
    static let prototypeCount = m34DamagedBase + m34DamagedCount

    /// Prototype index for a damaged car kind and damage variant.
    static func damagedCar(kindIndex: Int, variant: M34DamagedVariant) -> Int? {
        let slot: Int
        switch variant {
        case .body: slot = 0
        case .roof: slot = 1
        case .roofBody: slot = 2
        case .none: return nil
        }
        let kind = min(max(kindIndex, 0), 10)
        return m34DamagedBase + kind * m34DamagedPerKind + slot
    }
    /// Helicopter rotor hub offset in helicopter body local space.
    static let heliRotorLocalY: Float = 1.32
    static let heliRotorLocalZ: Float = 0.15

    /// Roof light bar mounting point in car-body local space.
    static func policeLightBarLocal(kind: CarKind) -> (y: Float, z: Float, halfWidth: Float) {
        switch kind {
        case .coupe: return (1.235, -0.14, 0.48)
        case .convertible: return (0.98, -0.05, 0.44)
        case .muscle: return (1.27, -0.18, 0.50)
        case .taxi: return (1.505, -0.22, 0.54)
        case .van, .suv: return (2.12, -0.30, 0.60)
        case .police: return (1.56, -0.20, 0.56)
        case .buggy: return (1.20, -0.05, 0.42)
        case .motorcycle: return (0.0, 0.0, 0.0)
        default: return (1.505, -0.22, 0.54)
        }
    }

    /// Pedestrian prototype index: style 0...7, part 0...9 in rig part order
    /// (hips, torso, neck, head, upper arm, lower arm, hand, upper leg, lower leg, foot).
    static func pedPart(style: Int, part: Int) -> Int {
        let s = min(max(style, 0), pedStyleCount - 1)
        let p = min(max(part, 0), pedPartCount - 1)
        return pedBase + s * pedPartCount + p
    }

    /// Small street props fade out beyond this distance from the camera focus.
    static let smallDetailRange: Float = 135.0

    static func car(kindIndex: Int) -> Int {
        let index = min(max(kindIndex, 0), 10)
        if index < carCount {
            return carBase + index
        }
        // M30: Harbor SUV has its own compact prototype after the M26 skyline.
        if index == CarKind.suv.rawValue { return m30SuvCar }
        return m11CarBase + (index - carCount)
    }

    /// M7 buyable outfit prototype: style 0...2, part 0...9 in rig part order.
    static func m7OutfitPart(style: Int, part: Int) -> Int {
        let s = min(max(style, 0), m7OutfitCount - 1)
        let p = min(max(part, 0), m7OutfitPartCount - 1)
        return m7OutfitBase + s * m7OutfitPartCount + p
    }

    static func m12Lamp(interiorIndex: Int) -> Int {
        let index = ((interiorIndex % m12LampCount) + m12LampCount) % m12LampCount
        return m12LampBase + index
    }

    static func m12Prop(kind: InteriorPropKind) -> Int {
        switch kind {
        case .shelf: return m12Shelf
        case .counter: return m12Counter
        case .register: return m12Register
        case .fridge: return m12Fridge
        case .rack: return m12Rack
        case .mirror: return m12Mirror
        case .changingRoom: return m12ChangingRoom
        case .cashierDesk: return m12CashierDesk
        case .lift: return m12Lift
        case .carOnLift: return car(kindIndex: CarKind.sedan.rawValue)
        case .toolWall: return m12ToolWall
        case .workbench: return m12Workbench
        case .bed: return m12Bed
        case .wardrobe: return m12Wardrobe
        case .tv: return m12TV
        case .drawer: return m12Drawer
        case .crate: return m12Crate
        case .plant: return m12Plant
        case .chair: return m12Chair
        case .clerk: return player
        }
    }

    static func store(kind: ShopKind) -> Int {
        switch kind {
        case .clothing: return storeClothing
        case .convenience: return storeConvenience
        case .hardware: return storeHardware
        case .garage: return storeGarage
        }
    }

    static func pool(wordIndex: Int) -> Int {
        let index = ((wordIndex % poolCount) + poolCount) % poolCount
        return poolBase + index
    }

    static func isSmallDetail(_ prototype: Int) -> Bool {
        switch prototype {
        case bench, bin, hydrant, roadSign, busStop, spikeStrip, roadblockBarrier, cashBundle,
             decalCrosswalk, decalManhole, decalDrain, decalPatch, decalStain,
             propACUnit, propBalcony, propLaundry, propUtilityPole, propTrash, propWiper, propSpray, propNeonTube,
             m14PropBase, m14PropBase + 1, m14PropBase + 2, m14PropBase + 3, m14PropBase + 4,
             m14PropBase + 5, m14PropBase + 6, m14PropBase + 7, m14PropBase + 10:
            return true
        default:
            return false
        }
    }

    static func building(style: BuildingStyle, floors: Int) -> Int {
        let clamped = min(max(floors, buildingFloorMin), buildingFloorMax)
        return buildingBase + style.rawValue * floorsPerStyle + (clamped - buildingFloorMin)
    }

    /// M17 stepped downtown tower prototype, indexed by building style.
    static func m17SteppedTower(style: BuildingStyle) -> Int {
        let clamped = min(max(style.rawValue, 0), m17TowerCount - 1)
        return m17TowerBase + clamped
    }

    static func sign(wordIndex: Int) -> Int {
        signBase + min(max(wordIndex, 0), signCount - 1)
    }

    static func signWord(forPrototype prototype: Int) -> String? {
        let index = prototype - signBase
        guard index >= 0, index < signWords.count else { return nil }
        return signWords[index]
    }

    static func neonColor(wordIndex: Int) -> SIMD3<Float> {
        let palette: [SIMD3<Float>] = [
            SIMD3<Float>(0.05, 0.92, 1.00),
            SIMD3<Float>(1.00, 0.20, 0.62),
            SIMD3<Float>(1.00, 0.58, 0.14),
            SIMD3<Float>(0.55, 0.38, 1.00),
            SIMD3<Float>(0.30, 1.00, 0.55)
        ]
        guard !palette.isEmpty else { return SIMD3<Float>(1.0, 0.4, 0.8) }
        let index = ((wordIndex % palette.count) + palette.count) % palette.count
        return palette[index]
    }
}

struct CityInstanceSpec {
    let prototype: Int
    let transform: simd_float4x4
}

struct CityCollisionBox: Equatable {
    let minX: Float
    let maxX: Float
    let minZ: Float
    let maxZ: Float
    let minY: Float
    let maxY: Float

    init(centerX: Float, centerZ: Float, halfX: Float, halfZ: Float, minY: Float, maxY: Float) {
        let hx = max(abs(halfX), 0.001)
        let hz = max(abs(halfZ), 0.001)
        self.minX = centerX - hx
        self.maxX = centerX + hx
        self.minZ = centerZ - hz
        self.maxZ = centerZ + hz
        self.minY = minY
        self.maxY = maxY
    }

    func contains(x: Float, y: Float, z: Float, margin: Float = 0.0) -> Bool {
        let m = max(margin, 0.0)
        return x > minX - m && x < maxX + m
            && z > minZ - m && z < maxZ + m
            && y > minY - m && y < maxY + m
    }
}

struct CityBuildingSpec {
    let centerX: Float
    let centerZ: Float
    let width: Float
    let depth: Float
    let floors: Int
    let style: BuildingStyle
    let facadeSide: CityFacadeSide
    let signWordIndex: Int
    let signCenterY: Float
    let signScale: Float

    var roofExtra: Float {
        style == .artDeco ? 1.6 : 3.1
    }

    var collider: CityCollisionBox {
        CityCollisionBox(
            centerX: centerX,
            centerZ: centerZ,
            halfX: width * 0.5,
            halfZ: depth * 0.5,
            minY: CityPlan.blockGroundY,
            maxY: CityPlan.blockGroundY + Float(floors) * CityPlan.floorHeight + 3.5
        )
    }
}

struct CityChunkSpec {
    let coord: CityChunkCoord
    let center: SIMD2<Float>
    let isBeach: Bool
    let instances: [CityInstanceSpec]
    let colliders: [CityCollisionBox]
    let buildings: [CityBuildingSpec]
    /// M22 solid street furniture and sea wall boxes. Kept separate from
    /// building colliders so existing beach and building checks stay valid.
    let propColliders: [CityCollisionBox]

    var estimatedBytes: Int {
        instances.count * MemoryLayout<CityInstanceSpec>.stride
            + colliders.count * 24
            + propColliders.count * 24
            + buildings.count * 92
    }
}

enum CityPlan {
    static let seed: UInt64 = 0x4D415249534F4C61
    static let chunkCount = 8
    static let totalChunkCount = chunkCount * chunkCount
    static let cellSize: Float = 150.0
    static let halfExtent: Float = 600.0
    static let roadStripWidth: Float = 7.0
    static let sidewalkInset: Float = 12.0
    static let sidewalkHalf: Float = 68.0
    static let lotHalf: Float = 63.0
    static let blockGroundY: Float = 0.16
    static let promenadeGroundY: Float = 0.16
    static let sandGroundY: Float = 0.05
    static let oceanLevelY: Float = -0.06
    static let floorHeight: Float = 3.4
    static let worldLimit: Float = 596.0
    static let shoreZ: Float = -552.0
    static let shoreMinZ: Float = -551.4
    static let promenadeSouthZ: Float = -486.0
    static let promenadeNorthZ: Float = -457.0
    static let promenadeCenterZ: Float = -471.5
    static let sandCenterZ: Float = -519.0
    static let beachRoadCenterZ: Float = -453.5
    static let waterNearZ: Float = -552.0
    static let waterFarZ: Float = -1012.0
    static let playerStart = SIMD2<Float>(-30.0, -472.0)

    // MARK: - Deterministic random helpers

    static func mix64(_ value: UInt64) -> UInt64 {
        var x = value
        x ^= x >> 30
        x = x &* 0xBF58476D1CE4E5B9
        x ^= x >> 27
        x = x &* 0x94D049BB133111EB
        x ^= x >> 31
        return x
    }

    static func hash(col: Int, row: Int, salt: UInt64) -> UInt64 {
        let a = UInt64(bitPattern: Int64(col)) &* 0x9E3779B97F4A7C15
        let b = UInt64(bitPattern: Int64(row)) &* 0xC2B2AE3D27D4EB4F
        let c = salt &* 0x165667B19E3779F9
        return mix64(seed ^ a ^ (b << 1) ^ c)
    }

    static func random(col: Int, row: Int, salt: UInt64) -> Float {
        let value = hash(col: col, row: row, salt: salt) & 0x00FF_FFFF
        return Float(value) / Float(0x0100_0000)
    }

    // MARK: - Grid helpers

    static func chunkCenter(col: Int, row: Int) -> SIMD2<Float> {
        let c = min(max(col, 0), chunkCount - 1)
        let r = min(max(row, 0), chunkCount - 1)
        return SIMD2<Float>(
            -cellSize * Float(chunkCount) * 0.5 + cellSize * (Float(c) + 0.5),
            -cellSize * Float(chunkCount) * 0.5 + cellSize * (Float(r) + 0.5)
        )
    }

    static func chunkCoord(for position: SIMD2<Float>) -> CityChunkCoord {
        let fx = position.x.isFinite ? position.x : playerStart.x
        let fz = position.y.isFinite ? position.y : playerStart.y
        // Clamp in Float space before converting so very large finite
        // coordinates cannot trap the Int conversion.
        let maxIndex = Float(chunkCount - 1)
        let colF = min(max(floorf((fx + halfExtent) / cellSize), 0.0), maxIndex)
        let rowF = min(max(floorf((fz + halfExtent) / cellSize), 0.0), maxIndex)
        return CityChunkCoord(col: Int(colF), row: Int(rowF))
    }

    static func chunkBounds(col: Int, row: Int) -> (minX: Float, maxX: Float, minZ: Float, maxZ: Float) {
        let minX = -halfExtent + Float(col) * cellSize
        let minZ = -halfExtent + Float(row) * cellSize
        return (minX, minX + cellSize, minZ, minZ + cellSize)
    }

    /// Column-major yaw/scale/translation matrix. Local +Z maps to
    /// (sin(yaw), 0, cos(yaw)).
    static func yawTransform(position: SIMD3<Float>, yaw: Float, scale: SIMD3<Float> = SIMD3<Float>(1, 1, 1)) -> simd_float4x4 {
        let p = SIMD3<Float>(
            position.x.isFinite ? position.x : 0.0,
            position.y.isFinite ? position.y : 0.0,
            position.z.isFinite ? position.z : 0.0
        )
        let sx = scale.x.isFinite ? scale.x : 1.0
        let sy = scale.y.isFinite ? scale.y : 1.0
        let sz = scale.z.isFinite ? scale.z : 1.0
        let angle = yaw.isFinite ? yaw : 0.0
        let c = cosf(angle)
        let s = sinf(angle)
        let col0 = SIMD4<Float>(c * sx, 0.0, -s * sx, 0.0)
        let col1 = SIMD4<Float>(0.0, sy, 0.0, 0.0)
        let col2 = SIMD4<Float>(s * sz, 0.0, c * sz, 0.0)
        let col3 = SIMD4<Float>(p.x, p.y, p.z, 1.0)
        return simd_float4x4(columns: (col0, col1, col2, col3))
    }

    // MARK: - Chunk generation

    static func chunk(col: Int, row: Int) -> CityChunkSpec? {
        guard col >= 0, col < chunkCount, row >= 0, row < chunkCount else {
            return nil
        }
        let coord = CityChunkCoord(col: col, row: row)
        let center = chunkCenter(col: col, row: row)
        if row == 0 {
            return beachChunk(coord: coord, center: center)
        }
        return blockChunk(coord: coord, center: center)
    }

    struct M14Placement {
        let kind: M14PropKind
        let x: Float
        let y: Float
        let z: Float
        let yaw: Float
        let scale: Float
    }

    /// Deterministic M14 prop placement. Each chunk gets a fixed list that
    /// fits inside `M14PropCatalog.maxPlantedPerChunk`; the renderer culls and
    /// caps the list again per frame.
    static func m14Placements(cx: Float, cz: Float, col: Int, row: Int, isBeach: Bool) -> [M14Placement] {
        var out: [M14Placement] = []
        func jitter(_ salt: UInt64) -> Float {
            (random(col: col, row: row, salt: salt) - 0.5) * 1.6
        }
        if isBeach {
            let gy = promenadeGroundY
            for k in 0..<5 {
                out.append(M14Placement(
                    kind: .parkingMeter, x: cx - 60.0 + Float(k) * 29.0 + jitter(UInt64(700 + k)),
                    y: gy, z: -460.2 + jitter(UInt64(720 + k)) * 0.3,
                    yaw: 0.15 + Float(k) * 0.3, scale: 1.0
                ))
            }
            for (k, dx) in [Float(-48.0), Float(-6.0), Float(36.0)].enumerated() {
                out.append(M14Placement(
                    kind: .trashBag, x: cx + dx + jitter(UInt64(730 + k)), y: gy,
                    z: -481.2 + jitter(UInt64(740 + k)) * 0.4, yaw: Float(k) * 1.3, scale: 1.0
                ))
            }
            for (k, dx) in [Float(-30.0), Float(18.0), Float(55.0)].enumerated() {
                out.append(M14Placement(
                    kind: .newspaperBox, x: cx + dx, y: gy, z: -461.8,
                    yaw: 0.08 * Float(k), scale: 1.0
                ))
            }
            for (k, dx) in [Float(-52.0), Float(-14.0), Float(24.0), Float(58.0)].enumerated() {
                out.append(M14Placement(
                    kind: .planter, x: cx + dx + jitter(UInt64(750 + k)), y: gy,
                    z: -468.2 + (k % 2 == 0 ? -0.6 : 0.8), yaw: Float(k) * 0.5, scale: 1.0
                ))
            }
            for (k, dx) in [Float(-47.5), Float(-43.0), Float(35.0), Float(38.5), Float(42.0), Float(45.5)].enumerated() {
                out.append(M14Placement(
                    kind: .trafficCone, x: cx + dx, y: gy,
                    z: -458.4 - Float(k % 2) * 0.5, yaw: Float(k) * 0.7, scale: 1.0
                ))
            }
            for (k, dx) in [Float(-49.5), Float(47.0)].enumerated() {
                out.append(M14Placement(
                    kind: .roadWorkSign, x: cx + dx, y: gy, z: -459.3,
                    yaw: k == 0 ? 0.18 : -0.22, scale: 1.0
                ))
            }
            for (k, dx) in [Float(-48.0), Float(-22.0), Float(10.0), Float(40.0), Float(62.0)].enumerated() {
                let ux = cx + dx + jitter(UInt64(760 + k)) * 0.6
                let uz = -500.0 + Float(k % 3) * 2.2 - Float(k % 2) * 1.5
                out.append(M14Placement(
                    kind: .umbrella, x: ux, y: sandGroundY, z: uz,
                    yaw: Float(k) * 0.9, scale: 1.0
                ))
                out.append(M14Placement(
                    kind: .beachChair, x: ux + 1.3, y: sandGroundY, z: uz + 0.8,
                    yaw: 0.45 * Float(k % 3) - 0.2, scale: 1.0
                ))
            }
        } else {
            let gy = blockGroundY
            let edge: Float = 62.0
            for (k, dz) in [Float(-44.0), Float(-16.0), Float(14.0), Float(42.0)].enumerated() {
                let zj = (random(col: col, row: row, salt: UInt64(800 + k)) - 0.5) * 4.0
                out.append(M14Placement(
                    kind: .parkingMeter, x: cx - edge, y: gy, z: cz + dz + zj,
                    yaw: -Float.pi * 0.5, scale: 1.0
                ))
                out.append(M14Placement(
                    kind: .parkingMeter, x: cx + edge, y: gy, z: cz + dz - zj,
                    yaw: Float.pi * 0.5, scale: 1.0
                ))
            }
            for (k, dz) in [Float(-56.0), Float(8.0), Float(58.0)].enumerated() {
                let side: Float = k % 2 == 0 ? -1.0 : 1.0
                out.append(M14Placement(
                    kind: .trashBag, x: cx + side * 59.0, y: gy, z: cz + dz + jitter(UInt64(810 + k)) * 0.4,
                    yaw: Float(k) * 1.1, scale: 1.0
                ))
            }
            for (k, dz) in [Float(-34.0), Float(30.0)].enumerated() {
                let side: Float = k == 0 ? -1.0 : 1.0
                out.append(M14Placement(
                    kind: .newspaperBox, x: cx + side * 60.5, y: gy, z: cz + dz,
                    yaw: side > 0 ? Float.pi * 0.5 : -Float.pi * 0.5, scale: 1.0
                ))
            }
            for (k, dz) in [Float(-54.0), Float(-26.0), Float(24.0), Float(54.0)].enumerated() {
                let side: Float = k % 2 == 0 ? 1.0 : -1.0
                out.append(M14Placement(
                    kind: .planter, x: cx + side * 60.0, y: gy, z: cz + dz,
                    yaw: Float(k) * 0.4, scale: 1.0
                ))
            }
            for (k, corner) in [SIMD2<Float>(-65.0, -64.0), SIMD2<Float>(65.0, -63.0), SIMD2<Float>(-64.0, 65.0), SIMD2<Float>(65.0, 64.0)].enumerated() {
                out.append(M14Placement(
                    kind: .trafficCone, x: cx + corner.x + Float(k % 2) * 1.6, y: gy,
                    z: cz + corner.y, yaw: Float(k) * 0.6, scale: 1.0
                ))
            }
            for corner in [SIMD2<Float>(-61.5, -59.0), SIMD2<Float>(61.5, 60.0)] {
                out.append(M14Placement(
                    kind: .roadWorkSign, x: cx + corner.x, y: gy, z: cz + corner.y,
                    yaw: corner.x < 0 ? -Float.pi * 0.5 : Float.pi * 0.5, scale: 1.0
                ))
            }
        }
        if out.count > M14PropCatalog.maxPlantedPerChunk {
            out.removeLast(out.count - M14PropCatalog.maxPlantedPerChunk)
        }
        return out
    }

    struct M15Placement {
        let kind: M15PropKind
        let x: Float
        let y: Float
        let z: Float
        let yaw: Float
        let scale: Float
    }

    /// Deterministic M15 atlas prop placement. Every chunk plants at most
    /// `M15PropCatalog.maxPlantedPerChunk` props, keeping draw cost flat.
    static func m15Placements(cx: Float, cz: Float, col: Int, row: Int, isBeach: Bool) -> [M15Placement] {
        var out: [M15Placement] = []
        func jitter(_ salt: UInt64) -> Float {
            (random(col: col, row: row, salt: salt) - 0.5) * 1.2
        }
        if isBeach {
            let gy = promenadeGroundY
            out.append(M15Placement(kind: .billboard, x: cx + 18.0, y: sandGroundY, z: -500.0, yaw: 0.0, scale: 1.0))
            out.append(M15Placement(kind: .shopBanner, x: cx - 34.0, y: gy, z: -467.2, yaw: 0.0, scale: 1.0))
            out.append(M15Placement(kind: .vendingFront, x: cx + 12.0, y: gy, z: -467.2, yaw: 0.0, scale: 1.0))
            out.append(M15Placement(kind: .atmFront, x: cx - 14.0, y: gy, z: -467.2, yaw: 0.0, scale: 1.0))
            for k in 0..<2 {
                let side: Float = k == 0 ? -1.0 : 1.0
                out.append(M15Placement(kind: .poster, x: cx + side * 24.0, y: gy, z: -467.4, yaw: 0.0, scale: 1.0))
                out.append(M15Placement(kind: .licensePlate, x: cx + side * 9.5, y: gy, z: -462.6, yaw: 0.0, scale: 1.0))
            }
            out.append(M15Placement(kind: .streetSign, x: cx - 44.0, y: gy, z: -460.6, yaw: 0.0, scale: 1.0))
            out.append(M15Placement(kind: .streetSign, x: cx + 40.0 + jitter(950), y: gy, z: -460.6, yaw: 0.0, scale: 1.0))
            let roadZ = beachRoadCenterZ
            for (k, dx) in [Float(-46.0), Float(2.0), Float(48.0)].enumerated() {
                out.append(M15Placement(
                    kind: .roadMarking, x: cx + dx, y: 0.02, z: roadZ,
                    yaw: k == 2 ? Float.pi * 0.5 : 0.0, scale: 1.0
                ))
            }
        } else {
            let gy = blockGroundY
            out.append(M15Placement(kind: .billboard, x: cx - 57.5, y: gy, z: cz + 61.0, yaw: 0.0, scale: 1.0))
            out.append(M15Placement(kind: .shopBanner, x: cx + 58.5, y: gy, z: cz - 48.0, yaw: -Float.pi * 0.5, scale: 1.0))
            out.append(M15Placement(kind: .vendingFront, x: cx - 59.0, y: gy, z: cz - 36.0, yaw: Float.pi * 0.5, scale: 1.0))
            out.append(M15Placement(kind: .atmFront, x: cx + 59.0, y: gy, z: cz + 38.0, yaw: -Float.pi * 0.5, scale: 1.0))
            out.append(M15Placement(kind: .poster, x: cx - 60.0, y: gy, z: cz - 12.0, yaw: Float.pi * 0.5, scale: 1.0))
            out.append(M15Placement(kind: .poster, x: cx + 60.0, y: gy, z: cz + 14.0 + jitter(951), yaw: -Float.pi * 0.5, scale: 1.0))
            out.append(M15Placement(kind: .licensePlate, x: cx - 58.5, y: gy, z: cz + 26.0, yaw: Float.pi * 0.5, scale: 1.0))
            out.append(M15Placement(kind: .licensePlate, x: cx + 58.5, y: gy, z: cz - 27.0, yaw: -Float.pi * 0.5, scale: 1.0))
            out.append(M15Placement(kind: .streetSign, x: cx - 61.0, y: gy, z: cz - 62.0, yaw: 0.0, scale: 1.0))
            out.append(M15Placement(kind: .streetSign, x: cx + 61.0, y: gy, z: cz + 60.5, yaw: Float.pi, scale: 1.0))
            let roadX = cx - 74.0
            for (k, dz) in [Float(-40.0), Float(0.0), Float(40.0)].enumerated() {
                out.append(M15Placement(
                    kind: .roadMarking, x: roadX, y: 0.02, z: cz + dz,
                    yaw: Float.pi * 0.5 + (k == 1 ? Float.pi : 0.0), scale: 1.0
                ))
            }
        }
        if out.count > M15PropCatalog.maxPlantedPerChunk {
            out = Array(out.prefix(M15PropCatalog.maxPlantedPerChunk))
        }
        return out
    }

    private static func beachChunk(coord: CityChunkCoord, center: SIMD2<Float>) -> CityChunkSpec {
        let cx = center.x
        let cz = center.y
        var instances: [CityInstanceSpec] = []
        instances.reserveCapacity(16)

        // Ocean extends from the shore to the horizon beyond the city edge.
        instances.append(CityInstanceSpec(
            prototype: CityProto.water,
            transform: yawTransform(
                position: SIMD3<Float>(cx, oceanLevelY, waterNearZ),
                yaw: 0.0
            )
        ))
        // Sand strip from shore to promenade.
        instances.append(CityInstanceSpec(
            prototype: CityProto.sand,
            transform: yawTransform(
                position: SIMD3<Float>(cx, 0.0, sandCenterZ),
                yaw: 0.0
            )
        ))
        // Raised promenade slab from sand edge to the coastal road.
        instances.append(CityInstanceSpec(
            prototype: CityProto.promenade,
            transform: yawTransform(
                position: SIMD3<Float>(cx, 0.0, promenadeCenterZ),
                yaw: 0.0
            )
        ))
        // Coastal road strip (half of the 14 m road at z = -450).
        instances.append(CityInstanceSpec(
            prototype: CityProto.road,
            transform: yawTransform(
                position: SIMD3<Float>(cx, 0.0, beachRoadCenterZ),
                yaw: 0.0,
                scale: SIMD3<Float>(1.0, 1.0, (roadStripWidth * 0.5 * 2.0) / cellSize)
            )
        ))

        // Palms line the promenade.
        for k in 0..<6 {
            let u = UInt64(100 + k * 7)
            let jitterX = (random(col: coord.col, row: coord.row, salt: u) - 0.5) * 5.0
            let jitterZ = (random(col: coord.col, row: coord.row, salt: u + 1) - 0.5) * 4.0
            let scale = 0.82 + random(col: coord.col, row: coord.row, salt: u + 2) * 0.34
            let yaw = random(col: coord.col, row: coord.row, salt: u + 3) * 6.2831853
            let x = cx - 62.5 + Float(k) * 25.0 + jitterX
            let z = -478.0 + jitterZ
            instances.append(CityInstanceSpec(
                prototype: CityProto.palm,
                transform: yawTransform(
                    position: SIMD3<Float>(x, promenadeGroundY, z),
                    yaw: yaw,
                    scale: SIMD3<Float>(repeating: scale)
                )
            ))
        }

        // Lamps along the promenade edge by the road.
        for k in 0..<5 {
            let x = cx - 56.0 + Float(k) * 28.0
            instances.append(CityInstanceSpec(
                prototype: CityProto.lamp,
                transform: yawTransform(
                    position: SIMD3<Float>(x, promenadeGroundY, -461.5),
                    yaw: Float(k) * 0.73
                )
            ))
        }

        // M5 promenade furniture: benches face the ocean, bins sit between them.
        for k in 0..<6 {
            let x = cx - 57.0 + Float(k) * 22.5
            instances.append(CityInstanceSpec(
                prototype: CityProto.bench,
                transform: yawTransform(
                    position: SIMD3<Float>(x, promenadeGroundY, -482.6),
                    yaw: Float.pi
                )
            ))
        }
        for k in 0..<3 {
            let x = cx - 60.0 + Float(k) * 58.0
            instances.append(CityInstanceSpec(
                prototype: CityProto.bin,
                transform: yawTransform(
                    position: SIMD3<Float>(x, promenadeGroundY, -482.2),
                    yaw: Float(k) * 0.8
                )
            ))
        }
        // Hydrants, road signs and bus stops near the coastal road.
        for x in [Float(-38.0), Float(35.0)] {
            instances.append(CityInstanceSpec(
                prototype: CityProto.hydrant,
                transform: yawTransform(
                    position: SIMD3<Float>(cx + x, promenadeGroundY, -462.1),
                    yaw: x > 0 ? 0.4 : -0.3
                )
            ))
        }
        for k in 0..<3 {
            instances.append(CityInstanceSpec(
                prototype: CityProto.roadSign,
                transform: yawTransform(
                    position: SIMD3<Float>(cx - 42.0 + Float(k) * 39.0, promenadeGroundY, -462.6),
                    yaw: k == 1 ? Float.pi : -0.10
                )
            ))
        }
        for x in [Float(-43.0), Float(44.0)] {
            instances.append(CityInstanceSpec(
                prototype: CityProto.busStop,
                transform: yawTransform(
                    position: SIMD3<Float>(cx + x, promenadeGroundY, -461.7),
                    yaw: 0.0
                )
            ))
        }
        for x in [Float(-69.0), Float(69.0)] {
            instances.append(CityInstanceSpec(
                prototype: CityProto.trafficLight,
                transform: yawTransform(
                    position: SIMD3<Float>(cx + x, promenadeGroundY, -462.0),
                    yaw: 0.0
                )
            ))
        }
        // Warm lamp light pools and a coloured sign pool on the paving.
        let promenadePoolY = promenadeGroundY + 0.010
        let promenadePools: [(Float, Float, Float, Int)] = [
            (-46.0, -468.5, 3.4, 2), (12.0, -472.0, 3.0, 2),
            (40.0, -466.5, 2.6, 1), (-18.0, -476.5, 2.5, 4)
        ]
        for pool in promenadePools {
            instances.append(CityInstanceSpec(
                prototype: CityProto.pool(wordIndex: pool.3),
                transform: yawTransform(
                    position: SIMD3<Float>(cx + pool.0, promenadePoolY, pool.1),
                    yaw: pool.0 * 0.05,
                    scale: SIMD3<Float>(pool.2, 1.0, pool.2 * 0.72)
                )
            ))
        }

        // M9 beach decals: crosswalks and lane dashes on the coastal road,
        // plus manholes, drains, stains and trash along the promenade.
        for crossX in [Float(-44.0), Float(38.0)] {
            instances.append(CityInstanceSpec(
                prototype: CityProto.decalCrosswalk,
                transform: yawTransform(
                    position: SIMD3<Float>(cx + crossX, 0.013, CityPlan.beachRoadCenterZ),
                    yaw: Float.pi * 0.5,
                    scale: SIMD3<Float>(2.0, 1.0, 1.15)
                )
            ))
        }
        for k in 0..<3 {
            let lx = cx - 54.0 + Float(k) * 54.0
            instances.append(CityInstanceSpec(
                prototype: CityProto.decalCrosswalk,
                transform: yawTransform(
                    position: SIMD3<Float>(lx, 0.012, CityPlan.beachRoadCenterZ),
                    yaw: Float.pi * 0.5,
                    scale: SIMD3<Float>(0.16, 1.0, 1.55)
                )
            ))
        }
        let beachManholes: [(Float, Float)] = [(-22.0, -468.5), (26.0, -472.5)]
        for spot in beachManholes {
            instances.append(CityInstanceSpec(
                prototype: CityProto.decalManhole,
                transform: yawTransform(
                    position: SIMD3<Float>(cx + spot.0, promenadeGroundY + 0.008, spot.1),
                    yaw: spot.0 * 0.13
                )
            ))
        }
        for drainX in [Float(-31.0), Float(24.0), Float(58.0)] {
            instances.append(CityInstanceSpec(
                prototype: CityProto.decalDrain,
                transform: yawTransform(
                    position: SIMD3<Float>(cx + drainX, 0.014, -460.35),
                    yaw: 0.0,
                    scale: SIMD3<Float>(repeating: 1.0)
                )
            ))
        }
        let beachStains: [(Float, Float, Float)] = [(-38.0, -481.8, 1.2), (18.0, -462.8, 0.9), (52.0, -478.0, 1.35)]
        for spot in beachStains {
            instances.append(CityInstanceSpec(
                prototype: CityProto.decalStain,
                transform: yawTransform(
                    position: SIMD3<Float>(cx + spot.0, promenadeGroundY + 0.006, spot.1),
                    yaw: spot.0 * 0.21,
                    scale: SIMD3<Float>(spot.2, 1.0, spot.2 * 0.8)
                )
            ))
        }
        for trashX in [Float(-58.5), Float(14.5), Float(60.5)] {
            instances.append(CityInstanceSpec(
                prototype: CityProto.propTrash,
                transform: yawTransform(
                    position: SIMD3<Float>(cx + trashX, promenadeGroundY, -481.9),
                    yaw: trashX * 0.17
                )
            ))
        }
        instances.append(CityInstanceSpec(
            prototype: CityProto.propUtilityPole,
            transform: yawTransform(
                position: SIMD3<Float>(cx, promenadeGroundY, -485.2),
                yaw: 0.0
            )
        ))
        for tubeX in [Float(-43.0), Float(44.0)] {
            instances.append(CityInstanceSpec(
                prototype: CityProto.propNeonTube,
                transform: yawTransform(
                    position: SIMD3<Float>(cx + tubeX, promenadeGroundY + 2.42, -461.55),
                    yaw: 0.0,
                    scale: SIMD3<Float>(1.1, 1.0, 1.0)
                )
            ))
        }
        // M14: warm pools under every lamp and in front of the shops.
        for k in 0..<5 {
            let lampX = cx - 56.0 + Float(k) * 28.0
            instances.append(CityInstanceSpec(
                prototype: CityProto.pool(wordIndex: 2),
                transform: yawTransform(
                    position: SIMD3<Float>(lampX, promenadeGroundY + 0.016, -461.5),
                    yaw: 0.0,
                    scale: SIMD3<Float>(3.1, 1.0, 2.2)
                )
            ))
        }
        let shopPoolXs: [Float] = coord.col == 3 ? [-66.0, -10.0, 56.0] : (coord.col == 4 ? [94.0] : [])
        for shopX in shopPoolXs {
            instances.append(CityInstanceSpec(
                prototype: CityProto.pool(wordIndex: 2),
                transform: yawTransform(
                    position: SIMD3<Float>(shopX, promenadeGroundY + 0.018, -464.6),
                    yaw: 0.0,
                    scale: SIMD3<Float>(4.0, 1.0, 2.4)
                )
            ))
        }
        // M14 street props on the promenade and sand.
        for placement in m14Placements(cx: cx, cz: cz, col: coord.col, row: coord.row, isBeach: true).prefix(M14PropCatalog.maxPlantedPerChunk) {
            instances.append(CityInstanceSpec(
                prototype: placement.kind.prototypeIndex,
                transform: yawTransform(
                    position: SIMD3<Float>(placement.x, placement.y, placement.z),
                    yaw: placement.yaw,
                    scale: SIMD3<Float>(repeating: placement.scale)
                )
            ))
        }
        // M15 atlas PNG props on the beach chunk.
        for placement in m15Placements(cx: cx, cz: cz, col: coord.col, row: coord.row, isBeach: true).prefix(M15PropCatalog.maxPlantedPerChunk) {
            instances.append(CityInstanceSpec(
                prototype: placement.kind.prototypeIndex,
                transform: yawTransform(
                    position: SIMD3<Float>(placement.x, placement.y, placement.z),
                    yaw: placement.yaw,
                    scale: SIMD3<Float>(repeating: placement.scale)
                )
            ))
        }
        // M22 city life: bollards, globe lamps, benches, bins, sea wall,
        // lifeguard tower, shore detail and foam strips.
        let m22Placements = M22CityLifeRules.beachPlacements(cx: cx)
        for placement in m22Placements {
            instances.append(CityInstanceSpec(
                prototype: placement.kind.prototypeIndex,
                transform: yawTransform(
                    position: SIMD3<Float>(placement.x, placement.y, placement.z),
                    yaw: placement.yaw,
                    scale: SIMD3<Float>(repeating: placement.scale)
                )
            ))
        }
        let m22Colliders = solidPropColliders(for: instances)
            + M22CityLifeRules.propColliders(for: m22Placements)
            + M22CityLifeRules.seaWallColliders(cx: cx)
        if let skyline = m26SkylineInstance(col: coord.col, row: coord.row) {
            instances.append(skyline)
        }

        return CityChunkSpec(
            coord: coord,
            center: center,
            isBeach: true,
            instances: instances,
            colliders: [],
            buildings: [],
            propColliders: m22Colliders
        )
    }

    private static func blockChunk(coord: CityChunkCoord, center: SIMD2<Float>) -> CityChunkSpec {
        let col = coord.col
        let row = coord.row
        let cx = center.x
        let cz = center.y
        var instances: [CityInstanceSpec] = []
        var colliders: [CityCollisionBox] = []
        var buildings: [CityBuildingSpec] = []
        instances.reserveCapacity(24)

        // Wet asphalt cell base and raised sidewalk slab (top at 0.16 m).
        instances.append(CityInstanceSpec(
            prototype: CityProto.road,
            transform: yawTransform(position: SIMD3<Float>(cx, 0.0, cz), yaw: 0.0)
        ))
        instances.append(CityInstanceSpec(
            prototype: CityProto.sidewalk,
            transform: yawTransform(position: SIMD3<Float>(cx, 0.0, cz), yaw: 0.0)
        ))

        func appendBuilding(offsetX: Float, offsetZ: Float, width: Float, depth: Float, salt: UInt64) {
            let w = max(width, 12.0)
            let d = max(depth, 12.0)
            let floors = CityProto.buildingFloorMin
                + Int(random(col: col, row: row, salt: salt) * Float(CityProto.floorsPerStyle))
            let clampedFloors = min(max(floors, CityProto.buildingFloorMin), CityProto.buildingFloorMax)
            let style: BuildingStyle = random(col: col, row: row, salt: salt + 1) < 0.5 ? .artDeco : .modern
            let downtown = M17FacadeCatalog.usesSteppedTower(
                downtown: M16TrafficLifeRules.district(forX: cx + offsetX, z: cz + offsetZ) == .downtown
            )
            let towerFloors = downtown ? M17FacadeCatalog.towerPrototypeFloors() : clampedFloors
            let wordIndex = min(Int(random(col: col, row: row, salt: salt + 2) * Float(CityProto.signCount)), CityProto.signCount - 1)
            let hashSide = random(col: col, row: row, salt: salt + 3)
            let side: CityFacadeSide
            if abs(offsetX) < 0.5 && abs(offsetZ) < 0.5 {
                side = CityFacadeSide(rawValue: Int(hashSide * 4.0) % 4) ?? .positiveZ
            } else if abs(offsetX) > abs(offsetZ) + 0.1 {
                side = offsetX >= 0.0 ? .positiveX : .negativeX
            } else if abs(offsetZ) > abs(offsetX) + 0.1 {
                side = offsetZ >= 0.0 ? .positiveZ : .negativeZ
            } else if hashSide < 0.5 {
                side = offsetX >= 0.0 ? .positiveX : .negativeX
            } else {
                side = offsetZ >= 0.0 ? .positiveZ : .negativeZ
            }
            let bx = cx + offsetX
            let bz = cz + offsetZ
            let building = CityBuildingSpec(
                centerX: bx,
                centerZ: bz,
                width: w,
                depth: d,
                floors: towerFloors,
                style: style,
                facadeSide: side,
                signWordIndex: wordIndex,
                signCenterY: blockGroundY + min(Float(towerFloors) * floorHeight - 2.4, 5.6 + hashSide * 2.8),
                signScale: 0.86 + random(col: col, row: row, salt: salt + 4) * 0.34
            )
            buildings.append(building)
            colliders.append(building.collider)
            instances.append(CityInstanceSpec(
                prototype: downtown
                    ? CityProto.m17SteppedTower(style: style)
                    : CityProto.building(style: style, floors: clampedFloors),
                transform: yawTransform(
                    position: SIMD3<Float>(bx, blockGroundY, bz),
                    yaw: 0.0,
                    scale: SIMD3<Float>(w / 20.0, 1.0, d / 20.0)
                )
            ))
            let signX: Float
            let signZ: Float
            let signYaw: Float
            let outward: Float = 0.30
            switch side {
            case .positiveZ:
                signX = bx
                signZ = bz + d * 0.5 + outward
                signYaw = 0.0
            case .negativeZ:
                signX = bx
                signZ = bz - d * 0.5 - outward
                signYaw = Float.pi
            case .positiveX:
                signX = bx + w * 0.5 + outward
                signZ = bz
                signYaw = Float.pi * 0.5
            case .negativeX:
                signX = bx - w * 0.5 - outward
                signZ = bz
                signYaw = -Float.pi * 0.5
            }
            instances.append(CityInstanceSpec(
                prototype: CityProto.sign(wordIndex: wordIndex),
                transform: yawTransform(
                    position: SIMD3<Float>(signX, building.signCenterY, signZ),
                    yaw: signYaw,
                    scale: SIMD3<Float>(repeating: building.signScale)
                )
            ))

            // M5 neon light pool in front of the sign and fire escapes on the facade.
            let facadeHalf: Float = (side == .positiveX || side == .negativeX) ? w * 0.5 : d * 0.5
            let facadeWidth: Float = (side == .positiveX || side == .negativeX) ? d : w
            let normalX: Float = side == .positiveX ? 1.0 : (side == .negativeX ? -1.0 : 0.0)
            let normalZ: Float = side == .positiveZ ? 1.0 : (side == .negativeZ ? -1.0 : 0.0)
            let poolSideShift = (random(col: col, row: row, salt: salt + 5) - 0.5) * facadeWidth * 0.34
            let poolDistance = facadeHalf + 4.4 + random(col: col, row: row, salt: salt + 6) * 1.6
            let rawPoolX = bx + normalX * poolDistance + (normalZ != 0.0 ? poolSideShift : 0.0)
            let rawPoolZ = bz + normalZ * poolDistance + (normalX != 0.0 ? poolSideShift : 0.0)
            let poolX = min(max(rawPoolX, cx - 66.0), cx + 66.0)
            let poolZ = min(max(rawPoolZ, cz - 66.0), cz + 66.0)
            let poolScale = 2.3 + random(col: col, row: row, salt: salt + 7) * 1.3
            instances.append(CityInstanceSpec(
                prototype: CityProto.pool(wordIndex: wordIndex),
                transform: yawTransform(
                    position: SIMD3<Float>(poolX, blockGroundY + 0.010, poolZ),
                    yaw: hashSide * 3.1,
                    scale: SIMD3<Float>(poolScale, 1.0, poolScale * 0.78)
                )
            ))
            let escapeChance = random(col: col, row: row, salt: salt + 8)
            if escapeChance < 0.82 {
                let escapeAlong = (escapeChance < 0.41 ? -1.0 : 1.0) * facadeWidth * 0.27
                let escapeYaw: Float = side == .positiveZ ? 0.0 : (side == .negativeZ ? Float.pi : (side == .positiveX ? Float.pi * 0.5 : -Float.pi * 0.5))
                let escapeX = bx + normalX * (facadeHalf + 0.06) + (normalZ != 0.0 ? escapeAlong : 0.0)
                let escapeZ = bz + normalZ * (facadeHalf + 0.06) + (normalX != 0.0 ? escapeAlong : 0.0)
                let stacks = max(1, min(3, (towerFloors - 1) / 3))
                for stack in 0..<stacks {
                    let baseY = blockGroundY + 4.25 + Float(stack) * 6.8
                    instances.append(CityInstanceSpec(
                        prototype: CityProto.fireEscape,
                        transform: yawTransform(
                            position: SIMD3<Float>(escapeX, baseY, escapeZ),
                            yaw: escapeYaw
                        )
                    ))
                }
            }

            // M9 facade details: AC units, balconies, laundry and neon tubes.
            let faceYaw: Float = side == .positiveZ ? 0.0 : (side == .negativeZ ? Float.pi : (side == .positiveX ? Float.pi * 0.5 : -Float.pi * 0.5))
            let tangentX: Float = normalZ
            let tangentZ: Float = normalX
            func facadePoint(along: Float, out: Float, y: Float) -> SIMD3<Float> {
                SIMD3<Float>(
                    bx + normalX * (facadeHalf + out) + tangentX * along,
                    y,
                    bz + normalZ * (facadeHalf + out) + tangentZ * along
                )
            }
            // On stepped towers keep wall props on the full-width lower tier
            // so they never float beside a narrower upper tier.
            let propFloors = downtown ? min(clampedFloors, M17FacadeCatalog.tierStartFloors[1] - 1) : clampedFloors
            let acCount = 1 + (random(col: col, row: row, salt: salt + 20) < 0.55 ? 1 : 0)
            for acIndex in 0..<acCount {
                let u = salt + 21 + UInt64(acIndex * 7)
                let along = (random(col: col, row: row, salt: u) - 0.5) * facadeWidth * 0.62
                let floor = 1 + Int(random(col: col, row: row, salt: u + 1) * Float(max(propFloors - 1, 1)))
                let acY = blockGroundY + Float(floor) * 3.0 + 1.35
                instances.append(CityInstanceSpec(
                    prototype: CityProto.propACUnit,
                    transform: yawTransform(
                        position: facadePoint(along: along, out: 0.20, y: min(acY, blockGroundY + Float(propFloors) * floorHeight - 1.0)),
                        yaw: faceYaw
                    )
                ))
            }
            if random(col: col, row: row, salt: salt + 40) < 0.68 {
                let along = (random(col: col, row: row, salt: salt + 41) - 0.5) * facadeWidth * 0.52
                let floor = 1 + Int(random(col: col, row: row, salt: salt + 42) * Float(max(propFloors - 2, 1)))
                let balY = blockGroundY + Float(min(floor, max(propFloors - 1, 1))) * 3.0 + 0.15
                instances.append(CityInstanceSpec(
                    prototype: CityProto.propBalcony,
                    transform: yawTransform(
                        position: facadePoint(along: along, out: 0.52, y: balY),
                        yaw: faceYaw
                    )
                ))
            }
            if random(col: col, row: row, salt: salt + 50) < 0.58 {
                let along = (random(col: col, row: row, salt: salt + 51) - 0.5) * facadeWidth * 0.58
                let floor = 1 + Int(random(col: col, row: row, salt: salt + 52) * Float(max(propFloors - 1, 1)))
                let laundryY = blockGroundY + Float(min(floor, max(propFloors - 1, 1))) * 3.0 + 1.9
                instances.append(CityInstanceSpec(
                    prototype: CityProto.propLaundry,
                    transform: yawTransform(
                        position: facadePoint(along: along, out: 0.30, y: min(laundryY, blockGroundY + Float(propFloors) * floorHeight - 1.6)),
                        yaw: faceYaw,
                        scale: SIMD3<Float>(repeating: 0.9 + random(col: col, row: row, salt: salt + 53) * 0.35)
                    )
                ))
            }
            for tubeIndex in 0..<2 {
                let u = salt + 60 + UInt64(tubeIndex * 3)
                let along = (tubeIndex == 0 ? -1.0 : 1.0) * facadeWidth * (0.18 + random(col: col, row: row, salt: u) * 0.16)
                let tubeY = blockGroundY + 2.55 + random(col: col, row: row, salt: u + 1) * 1.20
                instances.append(CityInstanceSpec(
                    prototype: CityProto.propNeonTube,
                    transform: yawTransform(
                        position: facadePoint(along: along, out: 0.16, y: tubeY),
                        yaw: faceYaw,
                        scale: SIMD3<Float>(0.8 + random(col: col, row: row, salt: u + 2) * 0.5, 1.0, 1.0)
                    )
                ))
            }
        }

        let layout = random(col: col, row: row, salt: 1)
        if layout < 0.28 {
            // Courtyard block: four mid-rise buildings around a green court.
            let base = 38.0 + random(col: col, row: row, salt: 2) * 4.5
            let offsets: [(Float, Float)] = [(-33.0, -33.0), (33.0, -33.0), (-33.0, 33.0), (33.0, 33.0)]
            for (index, offset) in offsets.enumerated() {
                let u = UInt64(20 + index * 10)
                let dw = (random(col: col, row: row, salt: u) - 0.5) * 2.0
                let dd = (random(col: col, row: row, salt: u + 1) - 0.5) * 2.0
                appendBuilding(
                    offsetX: offset.0,
                    offsetZ: offset.1,
                    width: base + dw,
                    depth: base + dd,
                    salt: 200 + u
                )
            }
            instances.append(CityInstanceSpec(
                prototype: CityProto.courtyard,
                transform: yawTransform(position: SIMD3<Float>(cx, blockGroundY, cz), yaw: 0.0)
            ))
            instances.append(CityInstanceSpec(
                prototype: CityProto.palm,
                transform: yawTransform(
                    position: SIMD3<Float>(cx, blockGroundY + 0.014, cz),
                    yaw: 1.1,
                    scale: SIMD3<Float>(repeating: 0.78)
                )
            ))
        } else if layout < 0.62 {
            // Two-building block split by a cross street alley.
            let alongX = random(col: col, row: row, salt: 3) < 0.5
            let widthsBase = 44.0 + random(col: col, row: row, salt: 4) * 8.0
            let depthsBase = 84.0 + random(col: col, row: row, salt: 5) * 28.0
            for index in 0..<2 {
                let sign: Float = index == 0 ? -1.0 : 1.0
                let u = UInt64(60 + index * 10)
                let dw = (random(col: col, row: row, salt: u) - 0.5) * 5.0
                let dd = (random(col: col, row: row, salt: u + 1) - 0.5) * 10.0
                if alongX {
                    appendBuilding(
                        offsetX: sign * 31.5,
                        offsetZ: (random(col: col, row: row, salt: u + 2) - 0.5) * 6.0,
                        width: widthsBase + dw,
                        depth: depthsBase + dd,
                        salt: 300 + u
                    )
                } else {
                    appendBuilding(
                        offsetX: (random(col: col, row: row, salt: u + 2) - 0.5) * 6.0,
                        offsetZ: sign * 31.5,
                        width: depthsBase + dd,
                        depth: widthsBase + dw,
                        salt: 300 + u
                    )
                }
            }
        } else {
            // Single tower with a small plaza margin.
            let width = 56.0 + random(col: col, row: row, salt: 6) * 32.0
            let depth = 56.0 + random(col: col, row: row, salt: 7) * 32.0
            let maxOffsetX = max(0.0, 60.0 - width * 0.5)
            let maxOffsetZ = max(0.0, 60.0 - depth * 0.5)
            let offsetX = (random(col: col, row: row, salt: 8) - 0.5) * 2.0 * maxOffsetX
            let offsetZ = (random(col: col, row: row, salt: 9) - 0.5) * 2.0 * maxOffsetZ
            appendBuilding(offsetX: offsetX, offsetZ: offsetZ, width: width, depth: depth, salt: 400)
        }

        // Sidewalk corner lamps outside the building lots.
        let corners: [(Float, Float)] = [(-65.2, -65.2), (65.2, -65.2), (-65.2, 65.2), (65.2, 65.2)]
        for (index, corner) in corners.enumerated() {
            instances.append(CityInstanceSpec(
                prototype: CityProto.lamp,
                transform: yawTransform(
                    position: SIMD3<Float>(cx + corner.0, blockGroundY, cz + corner.1),
                    yaw: Float(index) * 0.65
                )
            ))
        }

        // Zero to two extra street palms on the sidewalk ring.
        let extraPalms = Int(random(col: col, row: row, salt: 10) * 2.4)
        for k in 0..<min(max(extraPalms, 0), 2) {
            let u = UInt64(90 + k * 5)
            let sideSign: Float = random(col: col, row: row, salt: u) < 0.5 ? -1.0 : 1.0
            let along = (random(col: col, row: row, salt: u + 1) - 0.5) * 84.0
            let horizontal = random(col: col, row: row, salt: u + 2) < 0.5
            let px = horizontal ? cx + along : cx + sideSign * 65.4
            let pz = horizontal ? cz + sideSign * 65.4 : cz + along
            let scale = 0.74 + random(col: col, row: row, salt: u + 3) * 0.32
            instances.append(CityInstanceSpec(
                prototype: CityProto.palm,
                transform: yawTransform(
                    position: SIMD3<Float>(px, blockGroundY, pz),
                    yaw: random(col: col, row: row, salt: u + 4) * 6.2831853,
                    scale: SIMD3<Float>(repeating: scale)
                )
            ))
        }

        // M5 sidewalk furniture along the kerb ring.
        let benchSpots: [(Float, Float, Float)] = [
            (-28.0, -66.0, 0.0), (30.0, 66.0, Float.pi),
            (66.0, -18.0, -Float.pi * 0.5), (-66.0, 24.0, Float.pi * 0.5)
        ]
        for spot in benchSpots {
            instances.append(CityInstanceSpec(
                prototype: CityProto.bench,
                transform: yawTransform(
                    position: SIMD3<Float>(cx + spot.0, blockGroundY, cz + spot.1),
                    yaw: spot.2
                )
            ))
        }
        let binSpots: [(Float, Float)] = [(-32.4, -65.6), (34.4, 65.6), (65.4, 31.0)]
        for (i, spot) in binSpots.enumerated() {
            instances.append(CityInstanceSpec(
                prototype: CityProto.bin,
                transform: yawTransform(
                    position: SIMD3<Float>(cx + spot.0, blockGroundY, cz + spot.1),
                    yaw: Float(i) * 0.9
                )
            ))
        }
        let hydrantSpots: [(Float, Float)] = [(-66.2, -34.0), (66.2, 36.0), (-18.0, 66.2)]
        for (i, spot) in hydrantSpots.enumerated() {
            instances.append(CityInstanceSpec(
                prototype: CityProto.hydrant,
                transform: yawTransform(
                    position: SIMD3<Float>(cx + spot.0, blockGroundY, cz + spot.1),
                    yaw: Float(i) * 0.7
                )
            ))
        }
        let signSpots: [(Float, Float, Float)] = [
            (-64.2, -64.2, 0.62), (64.2, 64.2, Float.pi + 0.62), (64.2, -16.0, Float.pi * 0.5)
        ]
        for spot in signSpots {
            instances.append(CityInstanceSpec(
                prototype: CityProto.roadSign,
                transform: yawTransform(
                    position: SIMD3<Float>(cx + spot.0, blockGroundY, cz + spot.1),
                    yaw: spot.2
                )
            ))
        }
        // One bus stop per block, parallel to the kerb on the west or east side.
        let busSideEast = random(col: col, row: row, salt: 140) < 0.5
        let busAlong = (random(col: col, row: row, salt: 141) - 0.5) * 34.0
        instances.append(CityInstanceSpec(
            prototype: CityProto.busStop,
            transform: yawTransform(
                position: SIMD3<Float>(cx + (busSideEast ? 65.85 : -65.85), blockGroundY, cz + busAlong),
                yaw: busSideEast ? Float.pi * 0.5 : -Float.pi * 0.5
            )
        ))
        // Traffic lights at the four kerb corners, arms reaching over the road.
        for sx in [Float(-1.0), Float(1.0)] {
            for sz in [Float(-1.0), Float(1.0)] {
                instances.append(CityInstanceSpec(
                    prototype: CityProto.trafficLight,
                    transform: yawTransform(
                        position: SIMD3<Float>(cx + sx * 66.3, blockGroundY, cz + sz * 66.3),
                        yaw: sz > 0 ? 0.0 : Float.pi
                    )
                ))
            }
        }
        // Warm lamp pools on two sidewalk corners.
        for sign in [Float(-1.0), Float(1.0)] {
            instances.append(CityInstanceSpec(
                prototype: CityProto.pool(wordIndex: 2),
                transform: yawTransform(
                    position: SIMD3<Float>(cx + sign * 60.6, blockGroundY + 0.010, cz + sign * 60.6),
                    yaw: 0.4,
                    scale: SIMD3<Float>(2.4, 1.0, 2.0)
                )
            ))
        }

        // M9 street decals and details on the road ring and sidewalks.
        let roadY: Float = 0.013
        let laneJitter = (random(col: col, row: row, salt: 500) - 0.5) * 8.0
        for k in 0..<3 {
            let along = -42.0 + Float(k) * 42.0 + laneJitter
            instances.append(CityInstanceSpec(
                prototype: CityProto.decalCrosswalk,
                transform: yawTransform(
                    position: SIMD3<Float>(cx + 72.0, roadY, cz + along),
                    yaw: 0.0,
                    scale: SIMD3<Float>(0.15, 1.0, 1.5)
                )
            ))
            instances.append(CityInstanceSpec(
                prototype: CityProto.decalCrosswalk,
                transform: yawTransform(
                    position: SIMD3<Float>(cx - 42.0 + Float(k) * 42.0 - laneJitter, roadY, cz + 72.0),
                    yaw: Float.pi * 0.5,
                    scale: SIMD3<Float>(0.15, 1.0, 1.5)
                )
            ))
        }
        let crossOffset = (random(col: col, row: row, salt: 501) - 0.5) * 26.0
        instances.append(CityInstanceSpec(
            prototype: CityProto.decalCrosswalk,
            transform: yawTransform(
                position: SIMD3<Float>(cx + 71.5, roadY + 0.002, cz + 24.0 + crossOffset),
                yaw: 0.0,
                scale: SIMD3<Float>(0.95, 1.0, 1.0)
            )
        ))
        instances.append(CityInstanceSpec(
            prototype: CityProto.decalCrosswalk,
            transform: yawTransform(
                position: SIMD3<Float>(cx - 26.0 + crossOffset, roadY + 0.002, cz - 71.5),
                yaw: Float.pi * 0.5,
                scale: SIMD3<Float>(0.95, 1.0, 1.0)
            )
        ))
        let MH = (random(col: col, row: row, salt: 502) - 0.5) * 36.0
        instances.append(CityInstanceSpec(
            prototype: CityProto.decalManhole,
            transform: yawTransform(
                position: SIMD3<Float>(cx - 71.2, roadY, cz + MH),
                yaw: MH * 0.21
            )
        ))
        instances.append(CityInstanceSpec(
            prototype: CityProto.decalManhole,
            transform: yawTransform(
                position: SIMD3<Float>(cx + 20.0 + MH, roadY, cz + 71.2),
                yaw: MH * 0.15
            )
        ))
        for drainIndex in 0..<2 {
            let dz: Float = drainIndex == 0 ? -40.0 : 40.0
            instances.append(CityInstanceSpec(
                prototype: CityProto.decalDrain,
                transform: yawTransform(
                    position: SIMD3<Float>(cx + (drainIndex == 0 ? -69.9 : 69.9), roadY + 0.002, cz + dz),
                    yaw: drainIndex == 0 ? 0.0 : Float.pi
                )
            ))
        }
        instances.append(CityInstanceSpec(
            prototype: CityProto.decalPatch,
            transform: yawTransform(
                position: SIMD3<Float>(cx + 71.4, roadY, cz - 16.0 - crossOffset * 0.5),
                yaw: 0.35,
                scale: SIMD3<Float>(0.85, 1.0, 1.6)
            )
        ))
        let stainSpots: [(Float, Float, Float)] = [
            (-31.0, -65.0, 1.25), (33.0, 65.0, 1.05), (65.0, 30.0, 0.95), (-64.5, -18.0, 0.9)
        ]
        for spot in stainSpots {
            instances.append(CityInstanceSpec(
                prototype: CityProto.decalStain,
                transform: yawTransform(
                    position: SIMD3<Float>(cx + spot.0, blockGroundY + 0.007, cz + spot.1),
                    yaw: spot.0 * 0.19,
                    scale: SIMD3<Float>(spot.2, 1.0, spot.2 * 0.82)
                )
            ))
        }
        for (index, spot) in [SIMD2<Float>(-34.2, -65.0), SIMD2<Float>(35.8, 65.0), SIMD2<Float>(65.4, 32.4)].enumerated() {
            instances.append(CityInstanceSpec(
                prototype: CityProto.propTrash,
                transform: yawTransform(
                    position: SIMD3<Float>(cx + spot.x, blockGroundY, cz + spot.y),
                    yaw: Float(index) * 1.1 + 0.3
                )
            ))
        }
        instances.append(CityInstanceSpec(
            prototype: CityProto.propUtilityPole,
            transform: yawTransform(
                position: SIMD3<Float>(cx + (random(col: col, row: row, salt: 503) - 0.5) * 30.0, blockGroundY, cz - 66.9),
                yaw: 0.0
            )
        ))
        // M14 street props along the block sidewalks.
        for placement in m14Placements(cx: cx, cz: cz, col: col, row: row, isBeach: false).prefix(M14PropCatalog.maxPlantedPerChunk) {
            instances.append(CityInstanceSpec(
                prototype: placement.kind.prototypeIndex,
                transform: yawTransform(
                    position: SIMD3<Float>(placement.x, placement.y, placement.z),
                    yaw: placement.yaw,
                    scale: SIMD3<Float>(repeating: placement.scale)
                )
            ))
        }
        // M15 atlas PNG props on the block sidewalks and road edge.
        for placement in m15Placements(cx: cx, cz: cz, col: col, row: row, isBeach: false).prefix(M15PropCatalog.maxPlantedPerChunk) {
            instances.append(CityInstanceSpec(
                prototype: placement.kind.prototypeIndex,
                transform: yawTransform(
                    position: SIMD3<Float>(placement.x, placement.y, placement.z),
                    yaw: placement.yaw,
                    scale: SIMD3<Float>(repeating: placement.scale)
                )
            ))
        }
        // M14 rooftop units and satellite dishes sit clear of the roof crown.
        var rooftopCount = 0
        for (index, building) in buildings.enumerated() {
            let roofY = blockGroundY + Float(building.floors) * floorHeight + 0.06
            let side: Float = index % 2 == 0 ? 1.0 : -1.0
            if index % 2 == 0, rooftopCount < M14PropCatalog.maxRooftopPerChunk {
                instances.append(CityInstanceSpec(
                    prototype: M14PropKind.rooftopUnit.prototypeIndex,
                    transform: yawTransform(
                        position: SIMD3<Float>(building.centerX + side * 3.8, roofY, building.centerZ - 2.6),
                        yaw: 0.2 * Float(index % 4),
                        scale: SIMD3<Float>(repeating: 1.0)
                    )
                ))
                rooftopCount += 1
            }
            if index % 3 == 1, rooftopCount < M14PropCatalog.maxRooftopPerChunk {
                instances.append(CityInstanceSpec(
                    prototype: M14PropKind.satelliteDish.prototypeIndex,
                    transform: yawTransform(
                        position: SIMD3<Float>(building.centerX - side * 4.2, roofY, building.centerZ + 3.4),
                        yaw: 0.6 * Float(index % 5),
                        scale: SIMD3<Float>(repeating: 1.0)
                    )
                ))
                rooftopCount += 1
            }
        }

        // M22 city life: extra streetlights, bollards, palms, benches and bins
        // along the sidewalk ring.
        let m22Placements = M22CityLifeRules.blockPlacements(cx: cx, cz: cz)
        for placement in m22Placements {
            instances.append(CityInstanceSpec(
                prototype: placement.kind.prototypeIndex,
                transform: yawTransform(
                    position: SIMD3<Float>(placement.x, placement.y, placement.z),
                    yaw: placement.yaw,
                    scale: SIMD3<Float>(repeating: placement.scale)
                )
            ))
        }
        let propColliders = solidPropColliders(for: instances)
            + M22CityLifeRules.propColliders(for: m22Placements)
        if let skyline = m26SkylineInstance(col: coord.col, row: coord.row) {
            instances.append(skyline)
        }

        return CityChunkSpec(
            coord: coord,
            center: center,
            isBeach: false,
            instances: instances,
            colliders: colliders,
            buildings: buildings,
            propColliders: propColliders
        )
    }

    /// M26 distant skyline backdrop. It sits far across the bay south of the
    /// beach and is attached to every third chunk in both axes so any loaded
    /// 3 x 3 chunk window draws it exactly once at the same world position.
    private static func m26SkylineInstance(col: Int, row: Int) -> CityInstanceSpec? {
        guard col % 3 == 0 && row % 3 == 0 else { return nil }
        return CityInstanceSpec(
            prototype: CityProto.m26Skyline,
            transform: yawTransform(
                position: SIMD3<Float>(0.0, oceanLevelY - 0.10, -640.0),
                yaw: 0.0
            )
        )
    }

    /// Solid boxes for existing benches, bins, hydrants, traffic lights and
    /// road signs plus the new M22 furniture. Lamps and palm trunks already
    /// sit on the M20 pedestrian footprint grid.
    private static func solidPropColliders(for instances: [CityInstanceSpec]) -> [CityCollisionBox] {
        var out: [CityCollisionBox] = []
        for instance in instances {
            let radius: Float
            let height: Float
            switch instance.prototype {
            case CityProto.bench: radius = 0.72; height = 0.88
            case CityProto.bin: radius = 0.32; height = 1.0
            case CityProto.hydrant: radius = 0.22; height = 0.85
            case CityProto.trafficLight: radius = 0.25; height = 4.7
            case CityProto.roadSign: radius = 0.18; height = 3.0
            default: continue
            }
            let t = instance.transform.columns.3
            guard t.x.isFinite, t.y.isFinite, t.z.isFinite else { continue }
            out.append(CityCollisionBox(
                centerX: t.x, centerZ: t.z, halfX: radius, halfZ: radius,
                minY: t.y, maxY: t.y + height
            ))
        }
        return out
    }
}

/// Broadphase over chunk collider lists plus the analytic ground height. The
/// building boxes for all 64 chunks are tiny, so they are built once; chunk
/// streaming only controls drawn geometry. Out-of-range or empty queries
/// return empty lists instead of trapping.
struct CityCollisionWorld {
    private let grid: [[CityCollisionBox]]

    init() {
        var built = [[CityCollisionBox]](repeating: [], count: CityPlan.totalChunkCount)
        for row in 0..<CityPlan.chunkCount {
            for col in 0..<CityPlan.chunkCount {
                if let spec = CityPlan.chunk(col: col, row: row) {
                    built[row * CityPlan.chunkCount + col] = spec.colliders + spec.propColliders
                }
            }
        }
        self.grid = built
    }

    func colliders(inChunk col: Int, row: Int) -> [CityCollisionBox] {
        guard col >= 0, col < CityPlan.chunkCount, row >= 0, row < CityPlan.chunkCount else {
            return []
        }
        let index = row * CityPlan.chunkCount + col
        guard index >= 0, index < grid.count else { return [] }
        return grid[index]
    }

    /// Broadphase query: returns boxes from the 3 x 3 chunks around a point.
    func colliders(near position: SIMD2<Float>) -> [CityCollisionBox] {
        let center = CityPlan.chunkCoord(for: position)
        var result: [CityCollisionBox] = []
        result.reserveCapacity(24)
        for dr in -1...1 {
            for dc in -1...1 {
                let col = center.col + dc
                let row = center.row + dr
                guard col >= 0, col < CityPlan.chunkCount, row >= 0, row < CityPlan.chunkCount else {
                    continue
                }
                let index = row * CityPlan.chunkCount + col
                if index >= 0, index < grid.count {
                    result.append(contentsOf: grid[index])
                }
            }
        }
        return result
    }

    /// Ground surface height in metres. Never returns NaN. Positions are
    /// clamped to the walkable land first, so the ocean is not walkable.
    func groundHeight(x: Float, z: Float) -> Float {
        guard x.isFinite, z.isFinite else { return 0.0 }
        let xc = min(max(x, -CityPlan.worldLimit), CityPlan.worldLimit)
        let zc = min(max(z, CityPlan.shoreMinZ), CityPlan.worldLimit)
        let rawCol = Int(floorf((xc + CityPlan.halfExtent) / CityPlan.cellSize))
        let rawRow = Int(floorf((zc + CityPlan.halfExtent) / CityPlan.cellSize))
        let col = min(max(rawCol, 0), CityPlan.chunkCount - 1)
        let row = min(max(rawRow, 0), CityPlan.chunkCount - 1)
        let center = CityPlan.chunkCenter(col: col, row: row)
        if row == 0 {
            if zc < CityPlan.promenadeSouthZ {
                return CityPlan.sandGroundY
            }
            if zc < CityPlan.promenadeNorthZ {
                return CityPlan.promenadeGroundY
            }
            if zc < -450.0 {
                return 0.0
            }
            return 0.0
        }
        let localX = xc - center.x
        let localZ = zc - center.y
        if abs(localX) <= CityPlan.sidewalkHalf && abs(localZ) <= CityPlan.sidewalkHalf {
            return CityPlan.blockGroundY
        }
        return 0.0
    }

    func isPointBlocked(x: Float, y: Float, z: Float, margin: Float = 0.0) -> Bool {
        guard x.isFinite, y.isFinite, z.isFinite else { return false }
        let boxes = colliders(near: SIMD2<Float>(x, z))
        for box in boxes where box.contains(x: x, y: y, z: z, margin: margin) {
            return true
        }
        return false
    }
}
