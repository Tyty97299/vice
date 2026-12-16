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
    static let prototypeCount = missionBeaconCyan + 1
    /// Helicopter rotor hub offset in helicopter body local space.
    static let heliRotorLocalY: Float = 1.32
    static let heliRotorLocalZ: Float = 0.15

    /// Roof light bar mounting point in car-body local space.
    static func policeLightBarLocal(kind: CarKind) -> (y: Float, z: Float, halfWidth: Float) {
        switch kind {
        case .coupe: return (1.235, -0.14, 0.48)
        case .convertible: return (0.98, -0.05, 0.44)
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
        carBase + min(max(kindIndex, 0), carCount - 1)
    }

    /// M7 buyable outfit prototype: style 0...2, part 0...9 in rig part order.
    static func m7OutfitPart(style: Int, part: Int) -> Int {
        let s = min(max(style, 0), m7OutfitCount - 1)
        let p = min(max(part, 0), m7OutfitPartCount - 1)
        return m7OutfitBase + s * m7OutfitPartCount + p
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
        case bench, bin, hydrant, roadSign, busStop, spikeStrip, roadblockBarrier, cashBundle:
            return true
        default:
            return false
        }
    }

    static func building(style: BuildingStyle, floors: Int) -> Int {
        let clamped = min(max(floors, buildingFloorMin), buildingFloorMax)
        return buildingBase + style.rawValue * floorsPerStyle + (clamped - buildingFloorMin)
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

    var estimatedBytes: Int {
        instances.count * MemoryLayout<CityInstanceSpec>.stride
            + colliders.count * 24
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

    private static func beachChunk(coord: CityChunkCoord, center: SIMD2<Float>) -> CityChunkSpec {
        let cx = center.x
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

        return CityChunkSpec(
            coord: coord,
            center: center,
            isBeach: true,
            instances: instances,
            colliders: [],
            buildings: []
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
                floors: clampedFloors,
                style: style,
                facadeSide: side,
                signWordIndex: wordIndex,
                signCenterY: blockGroundY + min(Float(clampedFloors) * floorHeight - 2.4, 5.6 + hashSide * 2.8),
                signScale: 0.86 + random(col: col, row: row, salt: salt + 4) * 0.34
            )
            buildings.append(building)
            colliders.append(building.collider)
            instances.append(CityInstanceSpec(
                prototype: CityProto.building(style: style, floors: clampedFloors),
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
                let stacks = max(1, min(3, (clampedFloors - 1) / 3))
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

        return CityChunkSpec(
            coord: coord,
            center: center,
            isBeach: false,
            instances: instances,
            colliders: colliders,
            buildings: buildings
        )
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
                    built[row * CityPlan.chunkCount + col] = spec.colliders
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
