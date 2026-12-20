import Foundation
import simd

// M3 city meshes. All geometry is generated in code and drawn through shared
// GPU-instanced prototypes; no downloaded art is used.

extension ProceduralMesh {
    /// Builds the shared prototype library in `CityProto` index order:
    /// 0 road, 1 sidewalk, 2 courtyard, 3 promenade, 4 sand, 5 water,
    /// 6...29 detailed buildings (two styles x floors 3...14), 30...39 neon
    /// signs, 40 palm, 41 lamp, 42 legacy mannequin (unused), 43...46 detailed
    /// car bodies, 47...50 lamps and beam, 51 detailed wheel, 52...61
    /// articulated character parts, 62...68 street props, 69...73 light pools,
    /// 74...153 M6 pedestrian outfits x 10 parts, 154 bag, 155 phone,
    /// 156...157 police cars, 158...159 red/blue lenses, 160...161 red/blue
    /// pools, 162...163 helicopter body and rotor, 164 searchlight,
    /// 165 spike strip, 166 roadblock barrier.
    static func cityPrototypes() -> [MeshData] {
        var result: [MeshData] = []
        result.reserveCapacity(CityProto.prototypeCount)
        result.append(makeCityPrototype { $0.addCityRoad() })
        result.append(makeCityPrototype { $0.addCitySidewalk() })
        result.append(makeCityPrototype { $0.addCityCourtyard() })
        result.append(makeCityPrototype { $0.addCityPromenade() })
        result.append(makeCityPrototype { $0.addCitySand() })
        result.append(makeCityPrototype { $0.addCityWater() })
        for styleValue in 0..<CityProto.buildingStyleCount {
            let style = BuildingStyle(rawValue: styleValue) ?? .artDeco
            for floors in CityProto.buildingFloorMin...CityProto.buildingFloorMax {
                result.append(makeCityPrototype {
                    $0.addM5CityBuilding(style: style, floors: floors)
                })
            }
        }
        for (index, word) in CityProto.signWords.enumerated() {
            result.append(makeCityPrototype {
                $0.addCitySign(text: word, color: CityProto.neonColor(wordIndex: index))
            })
        }
        result.append(makeCityPrototype {
            $0.addPalm(base: SIMD3<Float>(0.0, 0.0, 0.0), height: 7.4, seed: 1.37)
        })
        result.append(makeCityPrototype {
            $0.addLamp(base: SIMD3<Float>(0.0, 0.0, 0.0), height: 4.2)
        })
        result.append(makeCityPrototype { $0.addPlayerHumanoid() })
        for kind in CarKind.legacyKinds {
            result.append(makeCityPrototype { $0.addM5CarBody(kind: kind) })
        }
        result.append(makeCityPrototype { $0.addM5Headlight() })
        result.append(makeCityPrototype { $0.addM5Taillight() })
        result.append(makeCityPrototype { $0.addM5BrakeLight() })
        result.append(makeCityPrototype { $0.addCarHeadlightBeam() })
        result.append(makeCityPrototype { $0.addM5Wheel() })
        // Articulated character parts in exact CityProto.char* order.
        result.append(makeCityPrototype { $0.addCharacterHips() })
        result.append(makeCityPrototype { $0.addCharacterTorso() })
        result.append(makeCityPrototype { $0.addCharacterNeck() })
        result.append(makeCityPrototype { $0.addCharacterHead() })
        result.append(makeCityPrototype { $0.addCharacterUpperArm() })
        result.append(makeCityPrototype { $0.addCharacterLowerArm() })
        result.append(makeCityPrototype { $0.addCharacterHand() })
        result.append(makeCityPrototype { $0.addCharacterUpperLeg() })
        result.append(makeCityPrototype { $0.addCharacterLowerLeg() })
        result.append(makeCityPrototype { $0.addCharacterFoot() })
        // Street props and neon light pools.
        result.append(makeCityPrototype { $0.addBench() })
        result.append(makeCityPrototype { $0.addBin() })
        result.append(makeCityPrototype { $0.addHydrant() })
        result.append(makeCityPrototype { $0.addTrafficLight() })
        result.append(makeCityPrototype { $0.addBusStop() })
        result.append(makeCityPrototype { $0.addRoadSign() })
        result.append(makeCityPrototype { $0.addFireEscape() })
        for index in 0..<CityProto.poolCount {
            let color = CityProto.neonColor(wordIndex: index)
            result.append(makeCityPrototype { $0.addNeonPool(color: color) })
        }
        // M6 crowd outfits, accessories, police fleet, helicopter and props.
        for style in 0..<CityProto.pedStyleCount {
            for part in 0..<CityProto.pedPartCount {
                result.append(makeCityPrototype {
                    $0.addM6CharacterOutfit(style: style, part: part)
                })
            }
        }
        result.append(makeCityPrototype { $0.addM6Bag() })
        result.append(makeCityPrototype { $0.addM6Phone() })
        result.append(makeCityPrototype { $0.addM6PoliceCar(kind: .sedan) })
        result.append(makeCityPrototype { $0.addM6PoliceCar(kind: .coupe) })
        result.append(makeCityPrototype {
            $0.addM6PoliceLens(color: SIMD3<Float>(1.0, 0.05, 0.035), strength: 15.0)
        })
        result.append(makeCityPrototype {
            $0.addM6PoliceLens(color: SIMD3<Float>(0.06, 0.20, 1.0), strength: 16.0)
        })
        result.append(makeCityPrototype {
            $0.addM6PolicePool(color: SIMD3<Float>(1.0, 0.06, 0.04))
        })
        result.append(makeCityPrototype {
            $0.addM6PolicePool(color: SIMD3<Float>(0.08, 0.20, 1.0))
        })
        result.append(makeCityPrototype { $0.addM6HelicopterBody() })
        result.append(makeCityPrototype { $0.addM6HelicopterRotor() })
        result.append(makeCityPrototype { $0.addM6SearchlightPool() })
        result.append(makeCityPrototype { $0.addM6SpikeStrip() })
        result.append(makeCityPrototype { $0.addM6RoadblockBarrier() })
        // M7 outfits, storefronts, cash wads and mission beacons.
        for style in 0..<CityProto.m7OutfitCount {
            for part in 0..<CityProto.m7OutfitPartCount {
                result.append(makeCityPrototype {
                    $0.addM7OutfitPart(style: style, part: part)
                })
            }
        }
        result.append(makeCityPrototype { $0.addM7Storefront(kind: .clothing) })
        result.append(makeCityPrototype { $0.addM7Storefront(kind: .convenience) })
        result.append(makeCityPrototype { $0.addM7Storefront(kind: .hardware) })
        result.append(makeCityPrototype { $0.addM7Storefront(kind: .garage) })
        result.append(makeCityPrototype { $0.addM7CashBundle() })
        result.append(makeCityPrototype {
            $0.addM7MissionBeacon(color: SIMD3<Float>(1.0, 0.74, 0.16))
        })
        result.append(makeCityPrototype {
            $0.addM7MissionBeacon(color: SIMD3<Float>(0.18, 0.84, 1.0))
        })
        // M9 street decals and facade/street details in CityProto order.
        result.append(makeCityPrototype { $0.addM9DecalCrosswalk() })
        result.append(makeCityPrototype { $0.addM9DecalManhole() })
        result.append(makeCityPrototype { $0.addM9DecalDrain() })
        result.append(makeCityPrototype { $0.addM9DecalPatch() })
        result.append(makeCityPrototype { $0.addM9DecalStain() })
        result.append(makeCityPrototype { $0.addM9PropACUnit() })
        result.append(makeCityPrototype { $0.addM9PropBalcony() })
        result.append(makeCityPrototype { $0.addM9PropLaundry() })
        result.append(makeCityPrototype { $0.addM9PropUtilityPole() })
        result.append(makeCityPrototype { $0.addM9PropTrash() })
        result.append(makeCityPrototype { $0.addM9PropWiper() })
        result.append(makeCityPrototype { $0.addM9PropSpray() })
        result.append(makeCityPrototype { $0.addM9PropNeonTube() })
        // M11 car bodies, motorcycle and damage/effect meshes.
        result.append(makeCityPrototype { $0.addM5CarBody(kind: .muscle) })
        result.append(makeCityPrototype { $0.addM5CarBody(kind: .taxi) })
        result.append(makeCityPrototype { $0.addM5CarBody(kind: .van) })
        result.append(makeCityPrototype { $0.addM6PoliceCar(kind: .police) })
        result.append(makeCityPrototype { $0.addM5CarBody(kind: .buggy) })
        result.append(makeCityPrototype { $0.addM11Motorcycle() })
        result.append(makeCityPrototype { $0.addM11Dent() })
        // M34: cracks, shattered panes, attached crumpled bumper and broken
        // headlight use the rebuilt geometry (M33 markers stay in source).
        result.append(makeCityPrototype { $0.addM34GlassCrack() })
        result.append(makeCityPrototype { $0.addM34GlassShattered() })
        result.append(makeCityPrototype { $0.addM34HangingBumper() })
        result.append(makeCityPrototype { $0.addM34BrokenLamp() })
        result.append(makeCityPrototype { $0.addM11Smoke() })
        result.append(makeCityPrototype { $0.addM11Fire() })
        result.append(makeCityPrototype { $0.addM11SkidMark() })
        result.append(makeCityPrototype { $0.addM11Splash() })
        result.append(makeCityPrototype { $0.addM11ReverseLamp() })
        result.append(makeCityPrototype { $0.addM11IndicatorLamp() })
        result.append(makeCityPrototype { $0.addM11Wiper() })
        result.append(makeCityPrototype { $0.addM11RepairSpark() })
        // M12 interior room shell, props and one ceiling light per interior.
        result.append(makeCityPrototype { $0.addM12Floor() })
        result.append(makeCityPrototype { $0.addM12Wall() })
        result.append(makeCityPrototype { $0.addM12Ceiling() })
        for kind in [InteriorPropKind.shelf, .counter, .register, .fridge, .rack, .mirror, .changingRoom, .cashierDesk, .lift, .toolWall, .workbench, .bed, .wardrobe, .tv, .drawer, .crate, .plant, .chair] {
            result.append(makeCityPrototype { $0.addM12InteriorProp(kind) })
        }
        result.append(makeCityPrototype { $0.addM12Door() })
        for index in 0..<CityProto.m12LampCount {
            result.append(makeCityPrototype { $0.addM12InteriorLamp(interiorIndex: index) })
        }
        // M13 pooled combat effects.
        result.append(makeCityPrototype { $0.addM13Tracer() })
        result.append(makeCityPrototype { $0.addM13MuzzleFlash() })
        result.append(makeCityPrototype { $0.addM13Spark() })
        result.append(makeCityPrototype { $0.addM13Dust() })
        result.append(makeCityPrototype { $0.addM13Blood() })
        result.append(makeCityPrototype { $0.addM13Casing() })
        // M14 street, rooftop and contact-shadow props.
        result.append(makeCityPrototype { $0.addM14ParkingMeter() })
        result.append(makeCityPrototype { $0.addM14TrashBag() })
        result.append(makeCityPrototype { $0.addM14NewspaperBox() })
        result.append(makeCityPrototype { $0.addM14Planter() })
        result.append(makeCityPrototype { $0.addM14TrafficCone() })
        result.append(makeCityPrototype { $0.addM14RoadWorkSign() })
        result.append(makeCityPrototype { $0.addM14Umbrella() })
        result.append(makeCityPrototype { $0.addM14BeachChair() })
        result.append(makeCityPrototype { $0.addM14SatelliteDish() })
        result.append(makeCityPrototype { $0.addM14RooftopUnit() })
        result.append(makeCityPrototype { $0.addM14ContactShadow() })
        // M15 atlas PNG props: billboards, posters, street signs, road
        // markings, plates, vending/ATM fronts and shop banners.
        result.append(makeCityPrototype { $0.addM15Billboard() })
        result.append(makeCityPrototype { $0.addM15Poster() })
        result.append(makeCityPrototype { $0.addM15StreetSign() })
        result.append(makeCityPrototype { $0.addM15RoadMarking() })
        result.append(makeCityPrototype { $0.addM15LicensePlate() })
        result.append(makeCityPrototype { $0.addM15VendingFront() })
        result.append(makeCityPrototype { $0.addM15ATMFront() })
        result.append(makeCityPrototype { $0.addM15ShopBanner() })
        // M17 stepped downtown tower prototypes (art-deco and modern).
        for styleValue in 0..<CityProto.m17TowerCount {
            let style = BuildingStyle(rawValue: styleValue) ?? .artDeco
            result.append(makeCityPrototype { $0.addM17SteppedTower(style: style) })
        }
        // M22 Phase 4 LOD variants and city life props in CityProto.m22* order.
        result.append(makeCityPrototype { $0.addM22PalmLodMid() })
        result.append(makeCityPrototype { $0.addM22PalmLodFar() })
        result.append(makeCityPrototype { $0.addM22LampLodMid() })
        result.append(makeCityPrototype { $0.addM22LampLodFar() })
        result.append(makeCityPrototype { $0.addM22BenchLodMid() })
        result.append(makeCityPrototype { $0.addM22BenchLodFar() })
        result.append(makeCityPrototype { $0.addM22BinLodMid() })
        result.append(makeCityPrototype { $0.addM22BinLodFar() })
        result.append(makeCityPrototype { $0.addM22Bollard() })
        result.append(makeCityPrototype { $0.addM22BollardLodFar() })
        result.append(makeCityPrototype { $0.addM22PromenadeLamp() })
        result.append(makeCityPrototype { $0.addM22CityLamp() })
        result.append(makeCityPrototype { $0.addM22SeaWall() })
        result.append(makeCityPrototype { $0.addM22LifeguardTower() })
        result.append(makeCityPrototype { $0.addM22LifeguardTowerLodFar() })
        result.append(makeCityPrototype { $0.addM22DuneGrass() })
        result.append(makeCityPrototype { $0.addM22Rock() })
        result.append(makeCityPrototype { $0.addM22Buoy() })
        result.append(makeCityPrototype { $0.addM22Shower() })
        result.append(makeCityPrototype { $0.addM22FoamStrip() })
        result.append(makeCityPrototype { $0.addM22PalmTall() })
        result.append(makeCityPrototype { $0.addM22CarLodMid() })
        result.append(makeCityPrototype { $0.addM22CarLodFar() })
        // M26 distant skyline backdrop, placed across the bay by CityPlan.
        result.append(makeCityPrototype { $0.addM26DistantSkyline() })
        // M30 Harbor SUV prototype, appended last so old indices stay stable.
        result.append(makeCityPrototype { $0.addM5CarBody(kind: .suv) })
        // M34 damaged car prototypes: 11 car kinds x body / roof / roofBody.
        // Indices start at CityProto.m34DamagedBase.
        for raw in 0..<11 {
            let kind = CarKind(rawValue: raw) ?? .coupe
            let baseKind: CarKind = kind == .motorcycle ? .coupe : kind
            for variant in [M34DamagedVariant.body, .roof, .roofBody] {
                result.append(makeCityPrototype { $0.addM5CarBody(kind: baseKind, damaged: variant) })
            }
        }
        return result
    }

    /// Static low-detail proxy of the whole district for the ray-traced
    /// reflection acceleration structure. Built once, independent of chunks.
    static func cityReflectionProxy() -> MeshData {
        var builder = MeshBuilder()
        builder.buildCityReflectionProxy()
        return builder.build()
    }

    private static func makeCityPrototype(_ build: (inout MeshBuilder) -> Void) -> MeshData {
        var builder = MeshBuilder()
        build(&builder)
        return builder.build()
    }
}

extension MeshBuilder {
    // MARK: - Ground tiles

    mutating func addCityRoad() {
        addFlatQuad(
            x0: -75.0, x1: 75.0, zNear: 75.0, zFar: -75.0, y: 0.0,
            color: SIMD3<Float>(0.040, 0.042, 0.050),
            params: SIMD4<Float>(0.0, 0.50, 0.0, 1.0)
        )
        // Asphalt repair patches at slightly different tone and roughness.
        let patchSpots: [(Float, Float, Float, Float, Float)] = [
            (71.4, -36.0, 4.6, 15.0, 0.72), (70.8, 22.0, 5.6, 9.0, 1.28),
            (72.2, 55.0, 3.8, 12.0, 0.82), (70.4, -60.0, 5.0, 7.5, 1.20),
            (66.0, 41.0, 3.4, 5.2, 0.86), (64.8, -9.0, 3.0, 11.0, 1.18)
        ]
        for spot in patchSpots {
            let tone = spot.4
            let patchColor = SIMD3<Float>(0.040 * tone, 0.042 * tone, 0.050 * tone)
            for sx in [Float(-1.0), Float(1.0)] {
                for sz in [Float(-1.0), Float(1.0)] {
                    let px = sx * spot.0
                    let pz = sz * spot.1
                    let hx = spot.2 * 0.5
                    let hz = spot.3 * 0.5
                    addFlatQuad(
                        x0: px - hx, x1: px + hx, zNear: pz + hz, zFar: pz - hz, y: 0.005,
                        color: patchColor,
                        params: SIMD4<Float>(0.0, 0.50 * tone, 0.0, 1.0)
                    )
                    addFlatQuad(
                        x0: px - hz, x1: px + hz, zNear: pz + hx, zFar: pz - hx, y: 0.004,
                        color: patchColor,
                        params: SIMD4<Float>(0.0, 0.50 * tone, 0.0, 1.0)
                    )
                }
            }
        }
        // Lane paint: centre dashes, kerb edge lines, stop bars and zebra crossings.
        // M35: worn thermoplastic white and ochre road paint (the shader adds
        // wear, chipped mask and damp sheen).
        let white = SIMD3<Float>(0.72, 0.71, 0.66)
        let yellow = SIMD3<Float>(0.76, 0.59, 0.20)
        let whiteParams = SIMD4<Float>(0.0, 0.62, 0.0, 1.0)
        let yellowParams = SIMD4<Float>(0.0, 0.62, 0.0, 1.0)
        for s in [Float(-1.0), Float(1.0)] {
            // Solid double yellow centre line along the cell seam.
            for offset in [Float(-0.16), Float(0.16)] {
                let cx = s * (75.0 - 0.16) + offset
                addFlatQuad(
                    x0: cx - 0.055, x1: cx + 0.055, zNear: 74.0, zFar: -74.0, y: 0.012,
                    color: yellow, params: yellowParams
                )
                let cz = s * (75.0 - 0.16) + offset
                addFlatQuad(
                    x0: -74.0, x1: 74.0, zNear: cz + 0.055, zFar: cz - 0.055, y: 0.011,
                    color: yellow, params: yellowParams
                )
            }
            // Kerb edge lines.
            let edgeX = s * 68.55
            addFlatQuad(
                x0: edgeX - 0.05, x1: edgeX + 0.05, zNear: 73.6, zFar: -73.6, y: 0.010,
                color: white, params: whiteParams
            )
            let edgeZ = s * 68.55
            addFlatQuad(
                x0: -73.6, x1: 73.6, zNear: edgeZ + 0.05, zFar: edgeZ - 0.05, y: 0.009,
                color: white, params: whiteParams
            )
            // White lane dashes between road edge and centre.
            for k in -10...10 {
                let along = Float(k) * 6.6 + 1.2
                let laneX = s * 71.7
                addFlatQuad(
                    x0: laneX - 0.055, x1: laneX + 0.055, zNear: along + 1.5, zFar: along - 1.5, y: 0.013,
                    color: white, params: whiteParams
                )
                let laneZ = s * 71.7
                addFlatQuad(
                    x0: along - 1.5, x1: along + 1.5, zNear: laneZ + 0.055, zFar: laneZ - 0.055, y: 0.013,
                    color: white, params: whiteParams
                )
            }
            // Zebra crossings across each approach near the four corners.
            for c in [Float(-1.0), Float(1.0)] {
                for m in 0..<4 {
                    let barCenter = c * (65.9 + Float(m) * 1.10)
                    addFlatQuad(
                        x0: min(s * 68.75, s * 74.5), x1: max(s * 68.75, s * 74.5),
                        zNear: barCenter + 0.30, zFar: barCenter - 0.30, y: 0.016,
                        color: white, params: whiteParams
                    )
                    addFlatQuad(
                        x0: barCenter - 0.30, x1: barCenter + 0.30,
                        zNear: max(s * 68.75, s * 74.5), zFar: min(s * 68.75, s * 74.5), y: 0.017,
                        color: white, params: whiteParams
                    )
                }
                let stopPos = c * 70.4
                addFlatQuad(
                    x0: min(s * 68.75, s * 74.5), x1: max(s * 68.75, s * 74.5),
                    zNear: stopPos + 0.16, zFar: stopPos - 0.16, y: 0.015,
                    color: white, params: whiteParams
                )
            }
        }
    }

    mutating func addCitySidewalk() {
        addBox(
            center: SIMD3<Float>(0.0, 0.08, 0.0),
            size: SIMD3<Float>(136.0, 0.16, 136.0),
            color: SIMD3<Float>(0.33, 0.31, 0.285),
            params: SIMD4<Float>(0.02, 0.76, 0.0, 10.0)
        )
        // Pale granite kerb stones around the block edge.
        let kerbColor = SIMD3<Float>(0.43, 0.42, 0.40)
        let kerbParams = SIMD4<Float>(0.02, 0.52, 0.0, 7.0)
        for s in [Float(-1.0), Float(1.0)] {
            addBox(
                center: SIMD3<Float>(0.0, 0.085, s * 67.82),
                size: SIMD3<Float>(136.0, 0.18, 0.38),
                color: kerbColor, params: kerbParams
            )
            addBox(
                center: SIMD3<Float>(s * 67.82, 0.085, 0.0),
                size: SIMD3<Float>(0.38, 0.18, 136.0),
                color: kerbColor, params: kerbParams
            )
        }
    }

    mutating func addCityCourtyard() {
        // M24: flag 23 marks the courtyard lawn so the shader never maps the
        // world atlas checkerboard onto it.
        addFlatQuad(
            x0: -11.0, x1: 11.0, zNear: 11.0, zFar: -11.0, y: 0.012,
            color: SIMD3<Float>(0.07, 0.20, 0.11),
            params: SIMD4<Float>(0.0, 0.85, 0.0, 23.0)
        )
    }

    mutating func addCityPromenade() {
        addBox(
            center: SIMD3<Float>(0.0, 0.08, 0.0),
            size: SIMD3<Float>(150.0, 0.16, 29.0),
            color: SIMD3<Float>(0.35, 0.325, 0.30),
            params: SIMD4<Float>(0.02, 0.76, 0.0, 12.0)
        )
        // Decorative paving bands and a terracotta sea-wall edge.
        let bandColor = SIMD3<Float>(0.50, 0.32, 0.25)
        let bandParams = SIMD4<Float>(0.02, 0.66, 0.0, 12.0)
        let borderColor = SIMD3<Float>(0.44, 0.42, 0.39)
        let borderParams = SIMD4<Float>(0.02, 0.55, 0.0, 7.0)
        for z in [Float(-8.2), Float(8.2)] {
            addBox(
                center: SIMD3<Float>(0.0, 0.163, z),
                size: SIMD3<Float>(150.0, 0.014, 0.75),
                color: bandColor, params: bandParams
            )
        }
        for z in [Float(-14.25), Float(14.25)] {
            addBox(
                center: SIMD3<Float>(0.0, 0.168, z),
                size: SIMD3<Float>(150.0, 0.03, 0.55),
                color: borderColor, params: borderParams
            )
        }
        for x in stride(from: Float(-67.5), through: 67.5, by: 22.5) {
            addBox(
                center: SIMD3<Float>(x, 0.162, 0.0),
                size: SIMD3<Float>(0.42, 0.012, 28.0),
                color: borderColor, params: borderParams
            )
        }
    }

    mutating func addCitySand() {
        let sand = SIMD3<Float>(0.62, 0.50, 0.33)
        let sandParams = SIMD4<Float>(0.0, 0.92, 0.0, 11.0)
        // M28 smooth sand: a curved strip that follows the shared shoreline
        // curve in local beach-chunk space (local -33 is the waterline at
        // z = -552, local +33 meets the promenade). No atlas stripes.
        let segments = 75
        let xMin: Float = -75.0
        let xMax: Float = 75.0
        let step = (xMax - xMin) / Float(segments)
        let landZ: Float = 33.0
        func shoreLocal(_ x: Float) -> Float {
            -33.0 + M28ShoreRules.shoreOffset(x)
        }
        for i in 0..<segments {
            let x0 = xMin + Float(i) * step
            let x1 = x0 + step
            let z0 = shoreLocal(x0)
            let z1 = shoreLocal(x1)
            // Sand top from the curved waterline up to the promenade edge.
            addQuad(
                SIMD3<Float>(x0, 0.05, landZ), SIMD3<Float>(x1, 0.05, landZ),
                SIMD3<Float>(x1, 0.05, z1), SIMD3<Float>(x0, 0.05, z0),
                normal: SIMD3<Float>(0.0, 1.0, 0.0), color: sand, params: sandParams
            )
            // Sloping skirt from the sand edge into the water, so no gap opens
            // between the beach and the sea at ground level.
            addQuad(
                SIMD3<Float>(x0, 0.05, z0), SIMD3<Float>(x1, 0.05, z1),
                SIMD3<Float>(x1, -0.34, z1 - 0.55), SIMD3<Float>(x0, -0.34, z0 - 0.55),
                normal: SIMD3<Float>(0.0, 0.35, -0.94), color: SIMD3<Float>(0.42, 0.34, 0.23), params: SIMD4<Float>(0.0, 0.62, 0.0, 11.0)
            )
            // Damp sand band just above the waterline, following the curve.
            addQuad(
                SIMD3<Float>(x0, 0.055, z0 + 7.0), SIMD3<Float>(x1, 0.055, z1 + 7.0),
                SIMD3<Float>(x1, 0.056, z1 + 0.15), SIMD3<Float>(x0, 0.056, z0 + 0.15),
                normal: SIMD3<Float>(0.0, 1.0, 0.0),
                color: SIMD3<Float>(0.40, 0.32, 0.22),
                params: SIMD4<Float>(0.0, 0.48, 0.0, 11.0)
            )
            // Thin wet glint band right at the edge.
            addQuad(
                SIMD3<Float>(x0, 0.058, z0 + 1.5), SIMD3<Float>(x1, 0.058, z1 + 1.5),
                SIMD3<Float>(x1, 0.059, z1 + 0.05), SIMD3<Float>(x0, 0.059, z0 + 0.05),
                normal: SIMD3<Float>(0.0, 1.0, 0.0),
                color: SIMD3<Float>(0.33, 0.27, 0.19),
                params: SIMD4<Float>(0.0, 0.22, 0.0, 11.0)
            )
        }
        // Soft dunes break up the flat beach (kept inland of the wet band).
        let dunes: [(Float, Float, Float, Float, Float)] = [
            (-48.0, 6.0, 15.0, 0.48, 5.2), (12.0, 10.0, 19.0, 0.62, 6.0),
            (52.0, 2.0, 13.0, 0.40, 4.6), (-21.0, 0.0, 11.0, 0.30, 3.8),
            (36.0, -1.0, 12.0, 0.34, 4.0), (-64.0, 3.0, 9.0, 0.28, 3.4)
        ]
        for d in dunes {
            let lighter = SIMD3<Float>(sand.x * 1.06, sand.y * 1.05, sand.z * 1.04)
            addEllipsoid(
                center: SIMD3<Float>(d.0, 0.03, d.1),
                radii: SIMD3<Float>(d.2, d.3, d.4),
                rings: 6, sectors: 12, color: lighter, params: sandParams
            )
        }
    }

    mutating func addCityWater() {
        // M28 curved water sheet: local +z is toward land; the near edge
        // follows the same shoreline curve (pushed 0.5 m under the sand edge
        // so no seam opens) and runs to the horizon at local z = -460.
        let segments = 60
        let xMin: Float = -75.0
        let xMax: Float = 75.0
        let step = (xMax - xMin) / Float(segments)
        let waterColor = SIMD3<Float>(0.010, 0.042, 0.072)
        let waterParams = SIMD4<Float>(0.0, 0.10, 0.0, 2.0)
        func nearZ(_ x: Float) -> Float {
            M28ShoreRules.shoreOffset(x) + 0.5
        }
        for i in 0..<segments {
            let x0 = xMin + Float(i) * step
            let x1 = x0 + step
            addQuad(
                SIMD3<Float>(x0, 0.0, nearZ(x0)), SIMD3<Float>(x1, 0.0, nearZ(x1)),
                SIMD3<Float>(x1, 0.0, -460.0), SIMD3<Float>(x0, 0.0, -460.0),
                normal: SIMD3<Float>(0.0, 1.0, 0.0), color: waterColor, params: waterParams
            )
        }
    }

    // MARK: - Facade helpers

    mutating func addCityFacadePanel(
        side: Int,
        along: Float,
        y: Float,
        width: Float,
        height: Float,
        half: Float = 10.0,
        color: SIMD3<Float>,
        params: SIMD4<Float>
    ) {
        let hw = max(width * 0.5, 0.001)
        let hh = max(height * 0.5, 0.001)
        let o: Float = 0.035
        switch side {
        case 0:
            let z = half + o
            addQuad(
                SIMD3<Float>(along - hw, y - hh, z),
                SIMD3<Float>(along + hw, y - hh, z),
                SIMD3<Float>(along + hw, y + hh, z),
                SIMD3<Float>(along - hw, y + hh, z),
                normal: SIMD3<Float>(0.0, 0.0, 1.0),
                color: color, params: params
            )
        case 1:
            let z = -half - o
            addQuad(
                SIMD3<Float>(along + hw, y - hh, z),
                SIMD3<Float>(along - hw, y - hh, z),
                SIMD3<Float>(along - hw, y + hh, z),
                SIMD3<Float>(along + hw, y + hh, z),
                normal: SIMD3<Float>(0.0, 0.0, -1.0),
                color: color, params: params
            )
        case 2:
            let x = half + o
            addQuad(
                SIMD3<Float>(x, y - hh, along - hw),
                SIMD3<Float>(x, y - hh, along + hw),
                SIMD3<Float>(x, y + hh, along + hw),
                SIMD3<Float>(x, y + hh, along - hw),
                normal: SIMD3<Float>(1.0, 0.0, 0.0),
                color: color, params: params
            )
        default:
            let x = -half - o
            addQuad(
                SIMD3<Float>(x, y - hh, along + hw),
                SIMD3<Float>(x, y - hh, along - hw),
                SIMD3<Float>(x, y + hh, along - hw),
                SIMD3<Float>(x, y + hh, along + hw),
                normal: SIMD3<Float>(-1.0, 0.0, 0.0),
                color: color, params: params
            )
        }
    }

    // MARK: - Buildings

    mutating func addCityBuilding(style: BuildingStyle, floors: Int) {
        let f = min(max(floors, CityProto.buildingFloorMin), CityProto.buildingFloorMax)
        let height = Float(f) * CityPlan.floorHeight
        let artWalls: [SIMD3<Float>] = [
            SIMD3<Float>(0.86, 0.70, 0.56),
            SIMD3<Float>(0.88, 0.48, 0.42),
            SIMD3<Float>(0.62, 0.74, 0.66),
            SIMD3<Float>(0.80, 0.72, 0.52)
        ]
        let modernWalls: [SIMD3<Float>] = [
            SIMD3<Float>(0.26, 0.42, 0.48),
            SIMD3<Float>(0.32, 0.38, 0.46),
            SIMD3<Float>(0.42, 0.46, 0.50),
            SIMD3<Float>(0.20, 0.34, 0.42)
        ]
        let palette = style == .artDeco ? artWalls : modernWalls
        let wall = palette.isEmpty ? SIMD3<Float>(0.5, 0.5, 0.5) : palette[f % palette.count]
        let trim = style == .artDeco
            ? SIMD3<Float>(0.93, 0.88, 0.78)
            : SIMD3<Float>(0.13, 0.15, 0.19)
        let trimParams = SIMD4<Float>(0.08, 0.52, 0.0, 0.0)
        let wallParams = style == .artDeco
            ? SIMD4<Float>(0.05, 0.62, 0.0, 0.0)
            : SIMD4<Float>(0.18, 0.44, 0.0, 0.0)
        let neon = CityProto.neonColor(wordIndex: f)
        let neonParams = SIMD4<Float>(0.0, 0.32, 6.0, 0.0)

        // Main tower body with a 20 m x 20 m local footprint; instances scale
        // X and Z to the lot size while floors stay 3.4 m tall.
        addBox(
            center: SIMD3<Float>(0.0, height * 0.5, 0.0),
            size: SIMD3<Float>(20.0, height, 20.0),
            color: wall, params: wallParams
        )
        // Ground floor plinth, nearly flush with the body.
        addBox(
            center: SIMD3<Float>(0.0, 0.35, 0.0),
            size: SIMD3<Float>(20.06, 0.70, 20.06),
            color: trim, params: trimParams
        )

        for floor in 0..<f {
            let y0 = Float(floor) * CityPlan.floorHeight
            let yCenter = y0 + CityPlan.floorHeight * 0.5
            for side in 0..<4 {
                if style == .artDeco {
                    let offsets: [Float] = [-6.3, 0.0, 6.3]
                    for (k, along) in offsets.enumerated() {
                        let lit = ((floor * 4 + side * 3 + k) % 5) == 1
                        // M36: calmer warm window light instead of hot beige.
                        let windowColor = lit
                            ? SIMD3<Float>(0.95, 0.76, 0.52)
                            : SIMD3<Float>(0.045, 0.075, 0.10)
                        let windowParams = lit
                            ? SIMD4<Float>(0.0, 0.42, 0.40, 0.0)
                            : SIMD4<Float>(0.32, 0.16, 0.0, 0.0)
                        addCityFacadePanel(
                            side: side, along: along, y: y0 + 2.0,
                            width: 2.1, height: 1.85,
                            color: windowColor, params: windowParams
                        )
                    }
                } else {
                    // M36: break the long glazing band into individual panes
                    // with dark mullions and varied lit states.
                    for bay in 0..<2 {
                        let bayAlong: Float = bay == 0 ? -4.9 : 4.9
                        for pane in 0..<3 {
                            let key = floor * 7 + side * 3 + bay * 2 + pane
                            let lit = key % 9 == 2
                            let glassColor = lit
                                ? SIMD3<Float>(0.46, 0.70, 0.88)
                                : SIMD3<Float>(0.06, 0.13, 0.20)
                            let glassParams = lit
                                ? SIMD4<Float>(0.35, 0.16, 0.30 + 0.04 * Float(key % 2), 0.0)
                                : SIMD4<Float>(0.65, 0.12, 0.0, 0.0)
                            addCityFacadePanel(
                                side: side, along: bayAlong + (Float(pane) - 1.0) * 2.52,
                                y: yCenter + 0.15, width: 2.20, height: 1.92,
                                color: glassColor, params: glassParams
                            )
                        }
                        for mullion in [Float(-1.26), Float(0.0), Float(1.26)] {
                            addCityFacadePanel(
                                side: side, along: bayAlong + mullion, y: yCenter + 0.15,
                                width: 0.14, height: 2.10, half: 10.06,
                                color: trim, params: trimParams
                            )
                        }
                    }
                }
                addCityFacadePanel(
                    side: side, along: 0.0, y: y0 + 0.14,
                    width: 19.5, height: 0.28,
                    color: trim, params: trimParams
                )
            }
        }
        // M36: horizontal floor bands and corner pilasters break the flat
        // slab walls and give every facade real depth.
        if f > 1 {
            for floor in 1..<f {
                let bandY = Float(floor) * CityPlan.floorHeight
                for side in 0..<4 {
                    addCityFacadePanel(
                        side: side, along: 0.0, y: bandY, width: 20.3, height: 0.22,
                        half: 10.05, color: trim * 0.92, params: trimParams
                    )
                }
            }
        }
        for side in 0..<4 {
            for corner in [Float(-9.72), Float(9.72)] {
                addCityFacadePanel(
                    side: side, along: corner, y: height * 0.5, width: 0.40, height: height,
                    half: 10.06, color: trim, params: trimParams
                )
            }
        }

        // M25: ground-floor restaurant fronts, awnings and cornices replace
        // the old vertical neon fins and crown belts.
        let awningColor = style == .artDeco
            ? SIMD3<Float>(0.62, 0.20, 0.22)
            : SIMD3<Float>(0.14, 0.34, 0.40)
        let awningParams = SIMD4<Float>(0.0, 0.78, 0.0, 0.0)
        for side in 0..<4 {
            // Dark storefront glass with a stone frame.
            addCityFacadePanel(
                side: side, along: 0.0, y: 1.55,
                width: 13.4, height: 2.35,
                color: SIMD3<Float>(0.035, 0.060, 0.085),
                params: SIMD4<Float>(0.55, 0.12, 0.0, 0.0)
            )
            for mullion in [Float(-6.7), Float(-2.2), Float(2.2), Float(6.7)] {
                addCityFacadePanel(
                    side: side, along: mullion, y: 1.55,
                    width: 0.16, height: 2.35,
                    color: trim, params: trimParams
                )
            }
            addCityFacadePanel(
                side: side, along: 0.0, y: 2.82,
                width: 13.8, height: 0.18,
                color: trim, params: trimParams
            )
            // Sloped awning over the pavement.
            addCityFacadePanel(
                side: side, along: 0.0, y: 3.05,
                width: 12.6, height: 0.14,
                color: awningColor, params: awningParams
            )
            addCityFacadePanel(
                side: side, along: 0.0, y: 2.92,
                width: 12.6, height: 0.16,
                color: awningColor * 0.72, params: awningParams
            )
        }
        if style == .artDeco {
            // Stone pilasters and a stepped crown with a stone belt.
            for side in 0..<4 {
                for along in [Float(-8.7), Float(8.7)] {
                    addCityFacadePanel(
                        side: side, along: along, y: height * 0.5 + 1.0,
                        width: 0.42, height: max(height - 2.8, 1.2),
                        color: trim, params: trimParams
                    )
                }
            }
            addBox(
                center: SIMD3<Float>(0.0, height + 0.35, 0.0),
                size: SIMD3<Float>(16.0, 0.70, 16.0),
                color: trim, params: trimParams
            )
            addBox(
                center: SIMD3<Float>(0.0, height + 0.76, 0.0),
                size: SIMD3<Float>(16.15, 0.18, 16.15),
                color: trim * 0.90, params: trimParams
            )
            addBox(
                center: SIMD3<Float>(0.0, height + 1.12, 0.0),
                size: SIMD3<Float>(10.0, 0.55, 10.0),
                color: trim, params: trimParams
            )
            addBox(
                center: SIMD3<Float>(0.0, height + 1.46, 0.0),
                size: SIMD3<Float>(4.5, 0.24, 4.5),
                color: trim, params: trimParams
            )
        } else {
            // Modern cornice, mechanical box and antenna.
            addBox(
                center: SIMD3<Float>(0.0, height - 0.28, 0.0),
                size: SIMD3<Float>(20.30, 0.34, 20.30),
                color: trim, params: trimParams
            )
            addBox(
                center: SIMD3<Float>(0.0, height + 0.32, 0.0),
                size: SIMD3<Float>(17.0, 0.64, 17.0),
                color: trim, params: trimParams
            )
            addBox(
                center: SIMD3<Float>(0.0, height + 0.95, 0.0),
                size: SIMD3<Float>(7.0, 0.70, 7.0),
                color: SIMD3<Float>(0.18, 0.20, 0.24),
                params: SIMD4<Float>(0.20, 0.50, 0.0, 0.0)
            )
            addBox(
                center: SIMD3<Float>(0.0, height + 1.72, 0.0),
                size: SIMD3<Float>(0.22, 1.30, 0.22),
                color: trim, params: trimParams
            )
        }
    }

    // MARK: - Neon signs

    /// M25 clean city sign: one atlas cell on a quad facing +Z, with a dark
    /// backing box. No block-letter boxes and no pattern bleed.
    mutating func addCitySign(text: String, color: SIMD3<Float>) {
        let cell = M25MaterialRules.signCellIndex(for: text) ?? 6
        let panelWidth: Float = 2.05
        let panelHeight: Float = 1.85
        addBox(
            center: SIMD3<Float>(0.0, 0.0, 0.0),
            size: SIMD3<Float>(panelWidth, panelHeight, 0.16),
            color: SIMD3<Float>(0.025, 0.028, 0.045),
            params: SIMD4<Float>(0.25, 0.35, 0.0, 0.0)
        )
        addM25SignQuad(
            center: SIMD3<Float>(0.0, 0.0, 0.10),
            width: panelWidth - 0.10, height: panelHeight - 0.10,
            yaw: 0.0, cell: cell, emissive: M26MaterialRules.signEmissive,
            tint: SIMD3<Float>(1.0, 1.0, 1.0), vInset: 0.0
        )
        _ = color
    }

    // MARK: - Player humanoid

    mutating func addPlayerHumanoid() {
        let trouserColor = SIMD3<Float>(0.10, 0.12, 0.18)
        let trouserParams = SIMD4<Float>(0.0, 0.68, 0.0, 0.0)
        let jacketColor = SIMD3<Float>(0.86, 0.28, 0.30)
        let jacketParams = SIMD4<Float>(0.0, 0.52, 0.0, 0.0)
        let skinColor = SIMD3<Float>(0.82, 0.58, 0.44)
        let skinParams = SIMD4<Float>(0.0, 0.62, 0.0, 0.0)
        let hairColor = SIMD3<Float>(0.07, 0.055, 0.05)
        let hairParams = SIMD4<Float>(0.0, 0.72, 0.0, 0.0)

        // Legs, torso, arms, neck, head, hair and a small visor facing +Z.
        for side in [Float(-0.17), Float(0.17)] {
            addPrism(
                sides: 8, radiusBottom: 0.13, radiusTop: 0.11,
                yBottom: 0.0, yTop: 0.82,
                color: trouserColor, params: trouserParams,
                originX: side, originZ: 0.0
            )
            addPrism(
                sides: 6, radiusBottom: 0.09, radiusTop: 0.075,
                yBottom: 0.86, yTop: 1.34,
                color: jacketColor, params: jacketParams,
                originX: side < 0.0 ? -0.42 : 0.42, originZ: 0.0
            )
        }
        addPrism(
            sides: 10, radiusBottom: 0.30, radiusTop: 0.36,
            yBottom: 0.80, yTop: 1.36,
            color: jacketColor, params: jacketParams
        )
        addPrism(
            sides: 8, radiusBottom: 0.10, radiusTop: 0.09,
            yBottom: 1.34, yTop: 1.45,
            color: skinColor, params: skinParams
        )
        addPrism(
            sides: 10, radiusBottom: 0.19, radiusTop: 0.17,
            yBottom: 1.42, yTop: 1.68,
            color: skinColor, params: skinParams
        )
        addPrism(
            sides: 10, radiusBottom: 0.195, radiusTop: 0.10,
            yBottom: 1.62, yTop: 1.76,
            color: hairColor, params: hairParams
        )
        addBox(
            center: SIMD3<Float>(0.0, 1.56, 0.175),
            size: SIMD3<Float>(0.22, 0.06, 0.05),
            color: SIMD3<Float>(0.08, 0.90, 1.00),
            params: SIMD4<Float>(0.20, 0.20, 0.0, 0.0)
        )
    }

    // MARK: - M4 cars

    private static func normalizedNormal(_ v: SIMD3<Float>, fallback: SIMD3<Float> = SIMD3<Float>(0, 1, 0)) -> SIMD3<Float> {
        let len = simd_length(v)
        if len.isFinite && len > 0.0001 {
            return v / len
        }
        return fallback
    }

    /// Quad with an automatic outward normal from its first corner.
    mutating func addCarAutoQuad(
        _ p0: SIMD3<Float>,
        _ p1: SIMD3<Float>,
        _ p2: SIMD3<Float>,
        _ p3: SIMD3<Float>,
        color: SIMD3<Float>,
        params: SIMD4<Float>
    ) {
        let normal = MeshBuilder.normalizedNormal(simd_cross(p1 - p0, p3 - p0))
        addQuad(p0, p1, p2, p3, normal: normal, color: color, params: params)
    }

    /// Trapezoid cabin: painted roof, dark glass windshield, rear window and
    /// side glass. `zFront` is toward +Z (front of the car).
    mutating func addCarCabin(
        zFront: Float,
        zRear: Float,
        yBelt: Float,
        yRoof: Float,
        insetFront: Float,
        insetRear: Float,
        halfWidthBottom: Float,
        halfWidthTop: Float,
        roofColor: SIMD3<Float>,
        roofParams: SIMD4<Float>,
        glassColor: SIMD3<Float>,
        glassParams: SIMD4<Float>
    ) {
        let wB = halfWidthBottom
        let wT = halfWidthTop
        let zFT = zFront - insetFront
        let zRT = zRear + insetRear
        let frontB = (SIMD3<Float>(-wB, yBelt, zFront), SIMD3<Float>(wB, yBelt, zFront))
        let frontT = (SIMD3<Float>(-wT, yRoof, zFT), SIMD3<Float>(wT, yRoof, zFT))
        let rearB = (SIMD3<Float>(-wB, yBelt, zRear), SIMD3<Float>(wB, yBelt, zRear))
        let rearT = (SIMD3<Float>(-wT, yRoof, zRT), SIMD3<Float>(wT, yRoof, zRT))

        // Roof panel.
        addQuad(
            SIMD3<Float>(-wT, yRoof, zRT), SIMD3<Float>(wT, yRoof, zRT),
            SIMD3<Float>(wT, yRoof, zFT), SIMD3<Float>(-wT, yRoof, zFT),
            normal: SIMD3<Float>(0, 1, 0), color: roofColor, params: roofParams
        )
        // Windshield slopes back from the hood to the roof front.
        addCarAutoQuad(frontB.0, frontB.1, frontT.1, frontT.0, color: glassColor, params: glassParams)
        // Rear window slopes down to the trunk or bed.
        addCarAutoQuad(
            SIMD3<Float>(wB, yBelt, zRear), SIMD3<Float>(-wB, yBelt, zRear),
            SIMD3<Float>(-wT, yRoof, zRT), SIMD3<Float>(wT, yRoof, zRT),
            color: glassColor, params: glassParams
        )
        // Side glass on both sides, with normals tilting slightly upward.
        let sideNormal = MeshBuilder.normalizedNormal(SIMD3<Float>(1.0, 0.30, 0.0))
        addQuad(
            frontB.1, SIMD3<Float>(wB, yBelt, zRear),
            SIMD3<Float>(wT, yRoof, zRT), SIMD3<Float>(wT, yRoof, zFT),
            normal: sideNormal, color: glassColor, params: glassParams
        )
        let otherSide = SIMD3<Float>(-sideNormal.x, sideNormal.y, 0.0)
        addQuad(
            SIMD3<Float>(-wB, yBelt, zRear), frontB.0,
            frontT.0, SIMD3<Float>(-wT, yRoof, zRT),
            normal: otherSide, color: glassColor, params: glassParams
        )
        // Painted roof rails and a B-pillar on each side.
        let rail = (zFT - zRT) * 0.5
        let railZ = (zFT + zRT) * 0.5
        let railX = wT * 0.94
        for side in [Float(-1.0), Float(1.0)] {
            addBox(
                center: SIMD3<Float>(side * railX, yRoof - 0.02, railZ),
                size: SIMD3<Float>(wT * 0.12, 0.07, rail),
                color: roofColor, params: roofParams
            )
            addBox(
                center: SIMD3<Float>(side * (wB + wT) * 0.5, (yBelt + yRoof) * 0.5, zRT + (zFT - zRT) * 0.35),
                size: SIMD3<Float>(0.07, yRoof - yBelt, 0.10),
                color: roofColor, params: roofParams
            )
        }
    }

    mutating func addCarBody(kind: CarKind) {
        let def = CarCatalog.definition(for: kind)
        let L = def.halfLength
        let W = def.halfWidth
        let R = def.wheelRadius
        let paint: SIMD3<Float>
        let paintParams: SIMD4<Float>
        switch kind {
        case .coupe:
            paint = SIMD3<Float>(0.86, 0.17, 0.10)
            paintParams = SIMD4<Float>(0.50, 0.24, 0.0, 0.0)
        case .sedan:
            paint = SIMD3<Float>(0.10, 0.27, 0.44)
            paintParams = SIMD4<Float>(0.42, 0.28, 0.0, 0.0)
        case .pickup:
            paint = SIMD3<Float>(0.55, 0.42, 0.22)
            paintParams = SIMD4<Float>(0.26, 0.52, 0.0, 0.0)
        case .convertible:
            paint = SIMD3<Float>(0.08, 0.58, 0.58)
            paintParams = SIMD4<Float>(0.36, 0.26, 0.0, 0.0)
        default:
            paint = SIMD3<Float>(0.80, 0.30, 0.08)
            paintParams = SIMD4<Float>(0.45, 0.25, 0.0, 0.0)
        }
        let paintDark = paint * 0.52
        let paintDarkParams = SIMD4<Float>(0.26, 0.36, 0.0, 0.0)
        let glass = SIMD3<Float>(0.025, 0.040, 0.060)
        let glassParams = SIMD4<Float>(0.88, 0.06, 0.0, 0.0)
        let dark = SIMD3<Float>(0.032, 0.035, 0.042)
        let darkParams = SIMD4<Float>(0.12, 0.66, 0.0, 0.0)
        let chrome = SIMD3<Float>(0.72, 0.74, 0.78)
        let chromeParams = SIMD4<Float>(0.92, 0.16, 0.0, 0.0)

        let hw = W * 0.86
        let bodyLen = 2.0 * L - 0.30
        let zNose = bodyLen * 0.5
        let bottom = R * 0.62 + 0.10
        var lowerH: Float = 0.46
        if kind == .sedan { lowerH = 0.54 } else if kind == .pickup { lowerH = 0.64 }
        let beltY = bottom + lowerH

        // Main lower hull and dark sill.
        addBox(
            center: SIMD3<Float>(0, bottom + lowerH * 0.5, 0),
            size: SIMD3<Float>(hw * 2.0, lowerH, bodyLen),
            color: paint, params: paintParams
        )
        addBox(
            center: SIMD3<Float>(0, bottom + 0.04, 0),
            size: SIMD3<Float>(hw * 2.0 + 0.03, 0.10, bodyLen * 0.92),
            color: dark, params: darkParams
        )
        // Bumpers front and rear.
        let bumperColor = kind == .sedan ? chrome : dark
        let bumperParams = kind == .sedan ? chromeParams : darkParams
        for sign in [Float(-1.0), Float(1.0)] {
            addBox(
                center: SIMD3<Float>(0, bottom + 0.12, sign * (zNose - 0.02)),
                size: SIMD3<Float>(hw * 2.0 + 0.06, 0.17, 0.18),
                color: bumperColor, params: bumperParams
            )
        }
        // Wing mirrors.
        for sign in [Float(-1.0), Float(1.0)] {
            addBox(
                center: SIMD3<Float>(sign * (hw + 0.07), beltY + 0.07, zNose * 0.30),
                size: SIMD3<Float>(0.15, 0.09, 0.11),
                color: paint, params: paintParams
            )
        }

        switch kind {
        case .coupe:
            let hoodY = beltY + 0.04
            addBox(
                center: SIMD3<Float>(0, hoodY, zNose * 0.62),
                size: SIMD3<Float>(hw * 1.80, 0.08, zNose * 0.76),
                color: paint, params: paintParams
            )
            addBox(
                center: SIMD3<Float>(0, hoodY + 0.005, -zNose * 0.78),
                size: SIMD3<Float>(hw * 1.80, 0.09, zNose * 0.42),
                color: paint, params: paintParams
            )
            addCarCabin(
                zFront: zNose * 0.30, zRear: -zNose * 0.62,
                yBelt: beltY + 0.04, yRoof: beltY + 0.04 + 0.385,
                insetFront: 0.58, insetRear: 0.64,
                halfWidthBottom: hw * 0.92, halfWidthTop: hw * 0.66,
                roofColor: paint, roofParams: paintParams,
                glassColor: glass, glassParams: glassParams
            )
            // Rear spoiler lip.
            addBox(
                center: SIMD3<Float>(0, beltY + 0.18, -zNose + 0.06),
                size: SIMD3<Float>(hw * 1.84, 0.045, 0.22),
                color: paintDark, params: paintDarkParams
            )
            // Twin cream racing stripes over hood, roof and trunk.
            let stripe = SIMD3<Float>(0.94, 0.92, 0.86)
            for offset in [Float(-0.16), Float(0.16)] {
                addBox(
                    center: SIMD3<Float>(offset, hoodY + 0.046, zNose * 0.62),
                    size: SIMD3<Float>(0.12, 0.012, zNose * 0.74),
                    color: stripe, params: paintParams
                )
                addBox(
                    center: SIMD3<Float>(offset, beltY + 0.04 + 0.39, (zNose * 0.30 - 0.58 + -zNose * 0.62 + 0.64) * 0.5 + 0.25),
                    size: SIMD3<Float>(0.11, 0.012, 1.05),
                    color: stripe, params: paintParams
                )
            }
            // Front splitter.
            addBox(
                center: SIMD3<Float>(0, bottom - 0.005, zNose - 0.10),
                size: SIMD3<Float>(hw * 2.04, 0.035, 0.30),
                color: dark, params: darkParams
            )
        case .sedan:
            let hoodY = beltY + 0.04
            addBox(
                center: SIMD3<Float>(0, hoodY, zNose * 0.60),
                size: SIMD3<Float>(hw * 1.82, 0.085, zNose * 0.80),
                color: paint, params: paintParams
            )
            addBox(
                center: SIMD3<Float>(0, hoodY + 0.005, -zNose * 0.80),
                size: SIMD3<Float>(hw * 1.82, 0.10, zNose * 0.40),
                color: paint, params: paintParams
            )
            addCarCabin(
                zFront: zNose * 0.34, zRear: -zNose * 0.66,
                yBelt: beltY + 0.04, yRoof: beltY + 0.04 + 0.52,
                insetFront: 0.62, insetRear: 0.52,
                halfWidthBottom: hw * 0.92, halfWidthTop: hw * 0.72,
                roofColor: paint, roofParams: paintParams,
                glassColor: glass, glassParams: glassParams
            )
            // Chrome belt trim, door handles and trunk strip.
            for sign in [Float(-1.0), Float(1.0)] {
                addBox(
                    center: SIMD3<Float>(sign * (hw + 0.012), beltY - 0.06, 0),
                    size: SIMD3<Float>(0.025, 0.035, bodyLen * 0.82),
                    color: chrome, params: chromeParams
                )
                for handleZ in [zNose * 0.10, -zNose * 0.40] {
                    addBox(
                        center: SIMD3<Float>(sign * (hw + 0.03), beltY + 0.015, handleZ),
                        size: SIMD3<Float>(0.04, 0.035, 0.20),
                        color: chrome, params: chromeParams
                    )
                }
            }
            addBox(
                center: SIMD3<Float>(0, beltY + 0.06, -zNose + 0.055),
                size: SIMD3<Float>(hw * 1.60, 0.035, 0.05),
                color: chrome, params: chromeParams
            )
        case .pickup:
            let hoodY = beltY + 0.065
            addBox(
                center: SIMD3<Float>(0, hoodY, zNose * 0.60),
                size: SIMD3<Float>(hw * 1.86, 0.13, zNose * 0.80),
                color: paint, params: paintParams
            )
            addCarCabin(
                zFront: zNose * 0.40, zRear: -0.10,
                yBelt: beltY + 0.06, yRoof: beltY + 0.06 + 0.585,
                insetFront: 0.30, insetRear: 0.14,
                halfWidthBottom: hw * 0.94, halfWidthTop: hw * 0.82,
                roofColor: paint, roofParams: paintParams,
                glassColor: glass, glassParams: glassParams
            )
            // Open cargo bed with side walls, tailgate and floor.
            let bedFrontZ: Float = -0.26
            let bedRearZ: Float = -zNose + 0.12
            let bedLen = bedFrontZ - bedRearZ
            let bedMidZ = (bedFrontZ + bedRearZ) * 0.5
            let railH: Float = 0.30
            addBox(
                center: SIMD3<Float>(0, beltY + 0.02, bedMidZ),
                size: SIMD3<Float>(hw * 1.60, 0.05, bedLen),
                color: dark, params: darkParams
            )
            for sign in [Float(-1.0), Float(1.0)] {
                addBox(
                    center: SIMD3<Float>(sign * (hw - 0.05), beltY + railH * 0.5, bedMidZ),
                    size: SIMD3<Float>(0.11, railH, bedLen),
                    color: paint, params: paintParams
                )
            }
            addBox(
                center: SIMD3<Float>(0, beltY + railH * 0.5, bedRearZ),
                size: SIMD3<Float>(hw * 2.0 - 0.08, railH, 0.10),
                color: paint, params: paintParams
            )
            addBox(
                center: SIMD3<Float>(0, beltY + railH * 0.5, bedFrontZ),
                size: SIMD3<Float>(hw * 2.0 - 0.08, railH, 0.10),
                color: paint, params: paintParams
            )
            // Cargo crates in the bed.
            let wood = SIMD3<Float>(0.42, 0.29, 0.16)
            let woodParams = SIMD4<Float>(0.0, 0.78, 0.0, 0.0)
            addBox(
                center: SIMD3<Float>(-0.38, beltY + 0.20, bedMidZ - 0.28),
                size: SIMD3<Float>(0.62, 0.32, 0.68),
                color: wood, params: woodParams
            )
            addBox(
                center: SIMD3<Float>(0.36, beltY + 0.16, bedMidZ + 0.24),
                size: SIMD3<Float>(0.54, 0.24, 0.54),
                color: wood * 0.86, params: woodParams
            )
            // Chrome roll bar behind the cab.
            for sign in [Float(-1.0), Float(1.0)] {
                addBox(
                    center: SIMD3<Float>(sign * hw * 0.74, beltY + 0.36, -0.12),
                    size: SIMD3<Float>(0.07, 0.70, 0.07),
                    color: chrome, params: chromeParams
                )
            }
            addBox(
                center: SIMD3<Float>(0, beltY + 0.70, -0.12),
                size: SIMD3<Float>(hw * 1.52, 0.07, 0.07),
                color: chrome, params: chromeParams
            )
            // Front bull bar.
            for sign in [Float(-1.0), Float(1.0)] {
                addBox(
                    center: SIMD3<Float>(sign * 0.42, bottom + 0.28, zNose + 0.07),
                    size: SIMD3<Float>(0.06, 0.42, 0.06),
                    color: chrome, params: chromeParams
                )
            }
            addBox(
                center: SIMD3<Float>(0, bottom + 0.36, zNose + 0.07),
                size: SIMD3<Float>(0.94, 0.06, 0.06),
                color: chrome, params: chromeParams
            )
        case .convertible:
            let hoodY = beltY + 0.035
            addBox(
                center: SIMD3<Float>(0, hoodY, zNose * 0.60),
                size: SIMD3<Float>(hw * 1.82, 0.08, zNose * 0.80),
                color: paint, params: paintParams
            )
            addBox(
                center: SIMD3<Float>(0, hoodY + 0.005, -zNose * 0.80),
                size: SIMD3<Float>(hw * 1.82, 0.09, zNose * 0.40),
                color: paint, params: paintParams
            )
            // Open cockpit: dark tub, dashboard and folded soft top.
            addBox(
                center: SIMD3<Float>(0, beltY + 0.015, -0.28),
                size: SIMD3<Float>(hw * 1.48, 0.05, 1.84),
                color: dark, params: darkParams
            )
            addBox(
                center: SIMD3<Float>(0, beltY + 0.07, 0.30),
                size: SIMD3<Float>(hw * 1.54, 0.12, 0.24),
                color: dark, params: darkParams
            )
            addBox(
                center: SIMD3<Float>(0, beltY + 0.10, -1.05),
                size: SIMD3<Float>(hw * 1.48, 0.15, 0.34),
                color: SIMD3<Float>(0.07, 0.065, 0.06), params: darkParams
            )
            // Cream leather seats and headrests.
            let leather = SIMD3<Float>(0.64, 0.43, 0.26)
            let leatherParams = SIMD4<Float>(0.0, 0.56, 0.0, 0.0)
            for sign in [Float(-1.0), Float(1.0)] {
                let seatX = sign * 0.34
                addBox(
                    center: SIMD3<Float>(seatX, beltY + 0.10, -0.48),
                    size: SIMD3<Float>(0.46, 0.14, 0.50),
                    color: leather, params: leatherParams
                )
                addBox(
                    center: SIMD3<Float>(seatX, beltY + 0.27, -0.74),
                    size: SIMD3<Float>(0.46, 0.34, 0.13),
                    color: leather, params: leatherParams
                )
                addBox(
                    center: SIMD3<Float>(seatX, beltY + 0.43, -0.75),
                    size: SIMD3<Float>(0.26, 0.14, 0.10),
                    color: leather * 0.9, params: leatherParams
                )
            }
            // Low chrome-framed windshield.
            let windBaseY = beltY + 0.03
            let windTopY = beltY + 0.43
            let windBottomZ: Float = 0.56
            let windTopZ: Float = 0.30
            let windHalfBottom = hw * 0.86
            let windHalfTop = hw * 0.78
            addCarAutoQuad(
                SIMD3<Float>(-windHalfBottom, windBaseY, windBottomZ),
                SIMD3<Float>(windHalfBottom, windBaseY, windBottomZ),
                SIMD3<Float>(windHalfTop, windTopY, windTopZ),
                SIMD3<Float>(-windHalfTop, windTopY, windTopZ),
                color: glass, params: glassParams
            )
            for sign in [Float(-1.0), Float(1.0)] {
                let xb = sign * windHalfBottom
                let xt = sign * windHalfTop
                addCarAutoQuad(
                    SIMD3<Float>(xb - 0.025, windBaseY, windBottomZ - 0.02),
                    SIMD3<Float>(xb + 0.025, windBaseY, windBottomZ - 0.02),
                    SIMD3<Float>(xt + 0.025, windTopY, windTopZ),
                    SIMD3<Float>(xt - 0.025, windTopY, windTopZ),
                    color: chrome, params: chromeParams
                )
            }
            addBox(
                center: SIMD3<Float>(0, windTopY, windTopZ),
                size: SIMD3<Float>(windHalfTop * 2.0 + 0.05, 0.045, 0.06),
                color: chrome, params: chromeParams
            )
            // Cream side cove stripe and hood stripe.
            let stripe = SIMD3<Float>(0.93, 0.90, 0.82)
            for sign in [Float(-1.0), Float(1.0)] {
                addBox(
                    center: SIMD3<Float>(sign * (hw + 0.006), bottom + lowerH * 0.52, -zNose * 0.08),
                    size: SIMD3<Float>(0.02, 0.13, bodyLen * 0.62),
                    color: stripe, params: paintParams
                )
            }
            addBox(
                center: SIMD3<Float>(0, hoodY + 0.046, zNose * 0.60),
                size: SIMD3<Float>(0.26, 0.012, zNose * 0.76),
                color: stripe, params: paintParams
            )
        default:
            break
        }
    }

    mutating func addCarHeadlight() {
        addBox(
            center: SIMD3<Float>(0, 0, 0),
            size: SIMD3<Float>(1, 1, 1),
            color: SIMD3<Float>(1.00, 0.88, 0.66),
            params: SIMD4<Float>(0.0, 0.18, 18.0, 0.0)
        )
    }

    mutating func addCarTaillight() {
        addBox(
            center: SIMD3<Float>(0, 0, 0),
            size: SIMD3<Float>(1, 1, 1),
            color: SIMD3<Float>(0.95, 0.07, 0.04),
            params: SIMD4<Float>(0.0, 0.22, 6.0, 0.0)
        )
    }

    mutating func addCarBrakeLight() {
        addBox(
            center: SIMD3<Float>(0, 0, 0),
            size: SIMD3<Float>(1, 1, 1),
            color: SIMD3<Float>(1.00, 0.07, 0.04),
            params: SIMD4<Float>(0.0, 0.20, 20.0, 3.0)
        )
    }

    /// Ground fan in front of the car: nine fading strips, always emissive.
    /// The renderer adds these instances only when night lights are on.
    mutating func addCarHeadlightBeam() {
        // M35: short, soft low beam fan. Shorter reach, narrower spread and
        // a third of the old strength so night roads get a gentle pool
        // instead of a long bright streak.
        let strips = 9
        let startZ: Float = 0.36
        let endZ: Float = 6.6
        let beamColor = SIMD3<Float>(0.46, 0.43, 0.35)
        let step = (endZ - startZ) / Float(strips)
        for index in 0..<strips {
            let t0 = Float(index) / Float(strips)
            let t1 = Float(index + 1) / Float(strips)
            let z0 = startZ + step * Float(index)
            let z1 = z0 + step
            let w0 = 0.28 + t0 * 1.35
            let w1 = 0.28 + t1 * 1.35
            let strength0 = max(0.26 * powf(1.0 - t0, 1.70), 0.018)
            let strength1 = max(0.26 * powf(1.0 - t1, 1.70), 0.018)
            let p0 = SIMD3<Float>(-w0, 0.0, z0)
            let p1 = SIMD3<Float>(w0, 0.0, z0)
            let p2 = SIMD3<Float>(w1, 0.0, z1)
            let p3 = SIMD3<Float>(-w1, 0.0, z1)
            let params0 = SIMD4<Float>(0.0, 0.35, strength0, 3.0)
            let params1 = SIMD4<Float>(0.0, 0.35, strength1, 3.0)
            addQuadGradient(p0, p1, p2, p3, normal: SIMD3<Float>(0, 1, 0), color: beamColor, params0: params0, params1: params1)
        }
    }

    private mutating func addQuadGradient(
        _ p0: SIMD3<Float>,
        _ p1: SIMD3<Float>,
        _ p2: SIMD3<Float>,
        _ p3: SIMD3<Float>,
        normal: SIMD3<Float>,
        color: SIMD3<Float>,
        params0: SIMD4<Float>,
        params1: SIMD4<Float>
    ) {
        // MeshBuilder vertices are private, so build the gradient from two
        // calls with the average strength. Keeps the API unchanged.
        let mixed = (params0 + params1) * 0.5
        addQuad(p0, p1, p2, p3, normal: normal, color: color, params: mixed)
    }

    /// Unit wheel prototype: axle along local X, radius 1, width 1, dark tyre
    /// and a bright hub. Instances scale it by width and wheel radius.
    mutating func addCarWheel() {
        let tyre = SIMD3<Float>(0.022, 0.024, 0.030)
        let tyreParams = SIMD4<Float>(0.0, 0.86, 0.0, 0.0)
        let hub = SIMD3<Float>(0.66, 0.68, 0.72)
        let hubParams = SIMD4<Float>(0.88, 0.22, 0.0, 0.0)
        addXAxisCylinder(halfWidth: 0.5, radius: 1.0, sides: 18, color: tyre, params: tyreParams)
        addXAxisCylinder(halfWidth: 0.53, radius: 0.58, sides: 14, color: hub, params: hubParams)
        // Bright hub bolts near the rim so wheel spin is visible.
        for side in [Float(-1.0), Float(1.0)] {
            let faceX = side * 0.555
            for k in 0..<5 {
                let angle = Float(k) * (VehiclePhysics.twoPi / 5.0)
                let cy = cosf(angle) * 0.76
                let cz = sinf(angle) * 0.76
                addBox(
                    center: SIMD3<Float>(faceX, cy, cz),
                    size: SIMD3<Float>(0.035, 0.11, 0.11),
                    color: hub, params: hubParams
                )
            }
        }
    }

    mutating func addXAxisCylinder(
        halfWidth: Float,
        radius: Float,
        sides: Int,
        color: SIMD3<Float>,
        params: SIMD4<Float>
    ) {
        let count = max(6, sides)
        let step = VehiclePhysics.twoPi / Float(count)
        let hw = max(halfWidth, 0.01)
        let r = max(radius, 0.01)
        for side in 0..<count {
            let a0 = Float(side) * step
            let a1 = a0 + step
            let mid = a0 + step * 0.5
            let y0 = cosf(a0) * r
            let z0 = sinf(a0) * r
            let y1 = cosf(a1) * r
            let z1 = sinf(a1) * r
            // Tread quad: from the -X face to the +X face.
            let n = MeshBuilder.normalizedNormal(SIMD3<Float>(0, cosf(mid), sinf(mid)))
            addQuad(
                SIMD3<Float>(-hw, y0, z0), SIMD3<Float>(hw, y0, z0),
                SIMD3<Float>(hw, y1, z1), SIMD3<Float>(-hw, y1, z1),
                normal: n, color: color, params: params
            )
            // Side caps as thin triangle fans with degenerate quads.
            for xSign in [Float(-1.0), Float(1.0)] {
                let x = xSign * hw
                let capNormal = SIMD3<Float>(xSign, 0, 0)
                addQuad(
                    SIMD3<Float>(x, 0, 0), SIMD3<Float>(x, y0, z0),
                    SIMD3<Float>(x, y1, z1), SIMD3<Float>(x, y1, z1),
                    normal: capNormal, color: color, params: params
                )
            }
        }
    }

    // MARK: - M5 facade helpers and detailed buildings

    mutating func addFacadeQuadM5(
        side: Int,
        along: Float,
        y: Float,
        width: Float,
        height: Float,
        offset: Float,
        color: SIMD3<Float>,
        params: SIMD4<Float>
    ) {
        let hw = max(width * 0.5, 0.001)
        let hh = max(height * 0.5, 0.001)
        let half: Float = 10.0 - 0.15
        switch side {
        case 0:
            let z = half + offset
            addQuad(
                SIMD3<Float>(along - hw, y - hh, z), SIMD3<Float>(along + hw, y - hh, z),
                SIMD3<Float>(along + hw, y + hh, z), SIMD3<Float>(along - hw, y + hh, z),
                normal: SIMD3<Float>(0, 0, 1), color: color, params: params
            )
        case 1:
            let z = -half - offset
            addQuad(
                SIMD3<Float>(along + hw, y - hh, z), SIMD3<Float>(along - hw, y - hh, z),
                SIMD3<Float>(along - hw, y + hh, z), SIMD3<Float>(along + hw, y + hh, z),
                normal: SIMD3<Float>(0, 0, -1), color: color, params: params
            )
        case 2:
            let x = half + offset
            addQuad(
                SIMD3<Float>(x, y - hh, along - hw), SIMD3<Float>(x, y - hh, along + hw),
                SIMD3<Float>(x, y + hh, along + hw), SIMD3<Float>(x, y + hh, along - hw),
                normal: SIMD3<Float>(1, 0, 0), color: color, params: params
            )
        default:
            let x = -half - offset
            addQuad(
                SIMD3<Float>(x, y - hh, along + hw), SIMD3<Float>(x, y - hh, along - hw),
                SIMD3<Float>(x, y + hh, along - hw), SIMD3<Float>(x, y + hh, along + hw),
                normal: SIMD3<Float>(-1, 0, 0), color: color, params: params
            )
        }
    }

    /// Box whose inner face sits `outset` metres outside the 19.7 m core wall.
    mutating func addFacadeBoxM5(
        side: Int,
        along: Float,
        y: Float,
        width: Float,
        height: Float,
        depth: Float,
        outset: Float,
        color: SIMD3<Float>,
        params: SIMD4<Float>
    ) {
        let face: Float = 9.85
        let centerOut = face + outset + depth * 0.5
        switch side {
        case 0:
            addBox(center: SIMD3<Float>(along, y, centerOut), size: SIMD3<Float>(width, height, depth), color: color, params: params)
        case 1:
            addBox(center: SIMD3<Float>(along, y, -centerOut), size: SIMD3<Float>(width, height, depth), color: color, params: params)
        case 2:
            addBox(center: SIMD3<Float>(centerOut, y, along), size: SIMD3<Float>(depth, height, width), color: color, params: params)
        default:
            addBox(center: SIMD3<Float>(-centerOut, y, along), size: SIMD3<Float>(depth, height, width), color: color, params: params)
        }
    }

    mutating func addWindowFrameM5(
        side: Int,
        along: Float,
        y: Float,
        width: Float,
        height: Float,
        baseOffset: Float,
        thickness: Float,
        color: SIMD3<Float>,
        params: SIMD4<Float>
    ) {
        let off = baseOffset + 0.035
        let t = thickness
        addFacadeQuadM5(side: side, along: along, y: y + height * 0.5 - t * 0.5, width: width + t, height: t, offset: off, color: color, params: params)
        addFacadeQuadM5(side: side, along: along, y: y - height * 0.5 + t * 0.5, width: width + t, height: t, offset: off, color: color, params: params)
        addFacadeQuadM5(side: side, along: along - width * 0.5 + t * 0.5, y: y, width: t, height: height, offset: off, color: color, params: params)
        addFacadeQuadM5(side: side, along: along + width * 0.5 - t * 0.5, y: y, width: t, height: height, offset: off, color: color, params: params)
        // Vertical mullion and a horizontal transom create real panes.
        addFacadeQuadM5(side: side, along: along, y: y, width: t * 0.55, height: height - t, offset: off, color: color, params: params)
        addFacadeQuadM5(side: side, along: along, y: y + height * 0.12, width: width - t, height: t * 0.5, offset: off, color: color, params: params)
    }

    mutating func addM5CityBuilding(style: BuildingStyle, floors: Int) {
        let f = min(max(floors, CityProto.buildingFloorMin), CityProto.buildingFloorMax)
        let height = Float(f) * CityPlan.floorHeight
        let artWalls: [SIMD3<Float>] = [
            SIMD3<Float>(0.80, 0.64, 0.50), SIMD3<Float>(0.78, 0.44, 0.38),
            SIMD3<Float>(0.56, 0.67, 0.60), SIMD3<Float>(0.77, 0.68, 0.50)
        ]
        let modernWalls: [SIMD3<Float>] = [
            SIMD3<Float>(0.21, 0.33, 0.39), SIMD3<Float>(0.25, 0.29, 0.35),
            SIMD3<Float>(0.33, 0.34, 0.37), SIMD3<Float>(0.17, 0.27, 0.34)
        ]
        let palette = style == .artDeco ? artWalls : modernWalls
        let wall = palette[f % palette.count]
        // M26: vary wall material between stucco (5), concrete (6) and stone
        // (7) so the district is not one flat stucco colour.
        let wallFlag: Float = style == .artDeco ? (f % 3 == 0 ? 7.0 : 5.0) : (f % 2 == 0 ? 6.0 : 5.0)
        let wallParams = SIMD4<Float>(style == .artDeco ? 0.02 : 0.08, style == .artDeco ? 0.78 : 0.55, 0.0, wallFlag)
        let trim = style == .artDeco
            ? SIMD3<Float>(0.90, 0.84, 0.72)
            : SIMD3<Float>(0.15, 0.17, 0.20)
        let trimParams = style == .artDeco
            ? SIMD4<Float>(0.03, 0.60, 0.0, 7.0)
            : SIMD4<Float>(0.55, 0.36, 0.0, 6.0)
        let frameColor = style == .artDeco
            ? SIMD3<Float>(0.86, 0.80, 0.68)
            : SIMD3<Float>(0.075, 0.085, 0.10)
        let frameParams = style == .artDeco
            ? SIMD4<Float>(0.10, 0.52, 0.0, 7.0)
            : SIMD4<Float>(0.72, 0.32, 0.0, 6.0)
        let neon = CityProto.neonColor(wordIndex: f)
        let neonParams = SIMD4<Float>(0.0, 0.30, 5.5, 0.0)
        // M36: calmer amber and cool-blue window light instead of hot beige.
        let warmLit = SIMD3<Float>(0.84, 0.66, 0.44)
        let coolLit = SIMD3<Float>(0.58, 0.74, 0.90)
        let glassDark = SIMD3<Float>(0.035, 0.060, 0.085)
        let glassGlassParams = SIMD4<Float>(0.80, 0.08, 0.0, 8.0)
        let shopGlassParams = SIMD4<Float>(0.35, 0.14, 0.34, 8.0)
        let darkMetal = SIMD3<Float>(0.055, 0.060, 0.07)
        let darkMetalParams = SIMD4<Float>(0.70, 0.40, 0.0, 6.0)
        let shutterMetalParams = SIMD4<Float>(0.55, 0.38, 0.0, 19.0)

        // Core walls.
        addBox(
            center: SIMD3<Float>(0.0, height * 0.5, 0.0),
            size: SIMD3<Float>(19.7, height, 19.7),
            color: wall, params: wallParams
        )
        // Corner piers and base plinth.
        addBox(
            center: SIMD3<Float>(0.0, 0.35, 0.0),
            size: SIMD3<Float>(20.12, 0.70, 20.12),
            color: trim, params: trimParams
        )
        for sx in [Float(-1.0), Float(1.0)] {
            for sz in [Float(-1.0), Float(1.0)] {
                addBox(
                    center: SIMD3<Float>(sx * 9.82, height * 0.5, sz * 9.82),
                    size: SIMD3<Float>(0.78, height, 0.78),
                    color: trim, params: trimParams
                )
            }
        }

        for floor in 0..<f {
            let y0 = Float(floor) * CityPlan.floorHeight
            let isGround = floor == 0
            for side in 0..<4 {
                if isGround {
                    addM17GroundWear(side: side, style: style, wall: wall, floor: f)
                    let bays: [Float] = style == .artDeco ? [-6.4, 6.4] : [-5.1, 5.1]
                    for (k, along) in bays.enumerated() {
                        let shopW: Float = style == .artDeco ? 3.5 : 7.0
                        let shopH: Float = 2.35
                        let shopY: Float = 1.68
                        let shutterClosed = k == 0 && (side + f) % 2 == 0
                        if shutterClosed {
                            // Roll-down metal shop shutter with slats.
                            addFacadeQuadM5(
                                side: side, along: along, y: shopY,
                                width: shopW - 0.14, height: shopH - 0.14, offset: 0.052,
                                color: SIMD3<Float>(0.16, 0.18, 0.21), params: shutterMetalParams
                            )
                            for slat in 0..<M17FacadeCatalog.shutterSlatCount {
                                let slatY = shopY - shopH * 0.5 + 0.20 + Float(slat) * ((shopH - 0.34) / Float(M17FacadeCatalog.shutterSlatCount - 1))
                                addFacadeQuadM5(
                                    side: side, along: along, y: slatY,
                                    width: shopW - 0.22, height: 0.050, offset: 0.060,
                                    color: SIMD3<Float>(0.27, 0.29, 0.32), params: shutterMetalParams
                                )
                            }
                            addFacadeBoxM5(
                                side: side, along: along, y: shopY + shopH * 0.5 + 0.06,
                                width: shopW + 0.10, height: 0.18, depth: 0.22, outset: 0.0,
                                color: darkMetal, params: shutterMetalParams
                            )
                        } else {
                            addFacadeQuadM5(
                                side: side, along: along, y: shopY,
                                width: shopW - 0.12, height: shopH - 0.12, offset: 0.045,
                                color: warmLit * 0.9, params: shopGlassParams
                            )
                        }
                        addWindowFrameM5(
                            side: side, along: along, y: shopY, width: shopW, height: shopH,
                            baseOffset: 0.045, thickness: 0.11, color: frameColor, params: frameParams
                        )
                        // Striped fabric awning above each shop window.
                        let stripeA = style == .artDeco
                            ? SIMD3<Float>(0.70, 0.20, 0.18)
                            : SIMD3<Float>(0.10, 0.40, 0.44)
                        let stripeB = SIMD3<Float>(0.88, 0.82, 0.70)
                        let stripeCount = 4
                        let stripeW = (shopW + 0.25) / Float(stripeCount)
                        for sIdx in 0..<stripeCount {
                            let sOff = -shopW * 0.5 - 0.125 + stripeW * (Float(sIdx) + 0.5)
                            addFacadeBoxM5(
                                side: side, along: along + sOff, y: 3.04,
                                width: stripeW - 0.015, height: 0.085, depth: 0.98, outset: 0.02,
                                color: sIdx % 2 == 0 ? stripeA : stripeB, params: frameParams
                            )
                        }
                        addFacadeBoxM5(
                            side: side, along: along, y: 2.885,
                            width: shopW + 0.25, height: 0.22, depth: 0.055, outset: 0.96,
                            color: stripeA, params: frameParams
                        )
                        if style == .artDeco {
                            addFacadeBoxM5(
                                side: side, along: along, y: shopY + shopH * 0.5 + 0.10,
                                width: shopW + 0.42, height: 0.13, depth: 0.26, outset: -0.03,
                                color: trim, params: trimParams
                            )
                        }
                    }
                    // Entrance: glass double door, stone surround, canopy and downlights.
                    let doorW: Float = 2.35
                    let doorH: Float = 2.55
                    let doorY: Float = 1.44
                    // M26: cream doorway glass is dimmer and warmer so it
                    // reads as a lit lobby, not a clipped white panel.
                    addFacadeQuadM5(
                        side: side, along: 0.0, y: doorY, width: doorW - 0.10, height: doorH - 0.10, offset: 0.05,
                        color: warmLit * 0.72, params: SIMD4<Float>(0.30, 0.16, 0.26, 8.0)
                    )
                    addWindowFrameM5(
                        side: side, along: 0.0, y: doorY, width: doorW, height: doorH,
                        baseOffset: 0.05, thickness: 0.12, color: frameColor, params: frameParams
                    )
                    addFacadeQuadM5(
                        side: side, along: 0.0, y: doorY, width: 0.07, height: doorH - 0.12, offset: 0.12,
                        color: frameColor, params: frameParams
                    )
                    // Canopy slab.
                    addFacadeBoxM5(
                        side: side, along: 0.0, y: 3.02, width: 3.9, height: 0.17, depth: 1.32, outset: 0.0,
                        color: style == .artDeco ? trim : darkMetal,
                        params: style == .artDeco ? trimParams : darkMetalParams
                    )
                    for postAlong in [Float(-1.72), Float(1.72)] {
                        addFacadeBoxM5(
                            side: side, along: postAlong, y: 1.58, width: 0.075, height: 2.82, depth: 0.075, outset: 1.16,
                            color: style == .artDeco ? trim : darkMetal,
                            params: style == .artDeco ? trimParams : darkMetalParams
                        )
                    }
                    for lampAlong in [Float(-1.0), Float(0.0), Float(1.0)] {
                        addFacadeBoxM5(
                            side: side, along: lampAlong, y: 2.915, width: 0.52, height: 0.035, depth: 0.34, outset: 0.42,
                            color: SIMD3<Float>(1.0, 0.72, 0.40), params: SIMD4<Float>(0.0, 0.3, 2.4, 0.0)
                        )
                    }
                    // Soffit and sign band above the entrance.
                    addFacadeBoxM5(
                        side: side, along: 0.0, y: 3.26, width: 4.6, height: 0.16, depth: 0.18, outset: 0.02,
                        color: trim, params: trimParams
                    )
                } else {
                    let yCenter = y0 + 1.80
                    if style == .artDeco {
                        let offsets: [Float] = [-6.3, 0.0, 6.3]
                        let winW: Float = 2.05
                        let winH: Float = 1.95
                        for (k, along) in offsets.enumerated() {
                            let code = (floor * 5 + side * 3 + k * 7 + f * 2) % 7
                            let lit = code == 1 || code == 4
                            let useWarm = (code + floor) % 2 == 0
                            let litColor = useWarm ? warmLit : coolLit
                            let glassColor = lit ? litColor * 0.92 : glassDark
                            let glassParams = lit
                                ? SIMD4<Float>(0.18, 0.22, useWarm ? 0.64 : 0.48, 8.0)
                                : glassGlassParams
                            addFacadeQuadM5(
                                side: side, along: along, y: yCenter, width: winW, height: winH,
                                offset: 0.045, color: glassColor, params: glassParams
                            )
                            addWindowFrameM5(
                                side: side, along: along, y: yCenter, width: winW, height: winH,
                                baseOffset: 0.045, thickness: 0.105, color: frameColor, params: frameParams
                            )
                            // M26 recessed reveal: stone jambs, head and sill stand
                            // proud of the glass, plus a center mullion and transom.
                            for jamb in [Float(-1.0), Float(1.0)] {
                                addFacadeBoxM5(
                                    side: side, along: along + jamb * (winW * 0.5 + 0.075), y: yCenter,
                                    width: 0.15, height: winH + 0.10, depth: 0.24, outset: 0.0,
                                    color: trim, params: trimParams
                                )
                            }
                            addFacadeQuadM5(
                                side: side, along: along, y: yCenter, width: 0.055, height: winH - 0.10,
                                offset: 0.115, color: frameColor, params: frameParams
                            )
                            addFacadeQuadM5(
                                side: side, along: along, y: yCenter + 0.12, width: winW - 0.10, height: 0.050,
                                offset: 0.115, color: frameColor, params: frameParams
                            )
                            // Deep stone sill and lintel.
                            addFacadeBoxM5(
                                side: side, along: along, y: yCenter - winH * 0.5 - 0.085, width: winW + 0.36,
                                height: 0.14, depth: 0.28, outset: -0.04, color: trim, params: trimParams
                            )
                            addFacadeBoxM5(
                                side: side, along: along, y: yCenter + winH * 0.5 + 0.09, width: winW + 0.26,
                                height: 0.12, depth: 0.16, outset: -0.02, color: trim, params: trimParams
                            )
                            // M26 grime streak under some sills.
                            if (floor + side + k) % 3 == 0 {
                                addFacadeQuadM5(
                                    side: side, along: along, y: yCenter - winH * 0.5 - 0.42,
                                    width: winW * 0.72, height: 0.50, offset: 0.032,
                                    color: wall * 0.62, params: wallParams
                                )
                            }
                            // Half-drawn blind on some lit windows.
                            if lit && (floor + k + side) % 3 == 0 {
                                addFacadeQuadM5(
                                    side: side, along: along, y: yCenter + winH * 0.28,
                                    width: winW - 0.14, height: winH * 0.38, offset: 0.085,
                                    color: useWarm ? SIMD3<Float>(0.44, 0.30, 0.18) : SIMD3<Float>(0.20, 0.30, 0.40),
                                    params: SIMD4<Float>(0.0, 0.66, 0.0, 8.0)
                                )
                            }
                        }
                        // Slender stone piers between the bays.
                        for pierAlong in [Float(-3.15), Float(3.15)] {
                            addFacadeBoxM5(
                                side: side, along: pierAlong, y: y0 + 1.70, width: 0.34, height: 3.25, depth: 0.20, outset: 0.0,
                                color: trim, params: trimParams
                            )
                        }
                        // Balconies on every fourth floor, front and right faces.
                        if floor > 0 && floor % 4 == 2 && (side == 0 || side == 2) {
                            let balY = y0 + 0.74
                            addFacadeBoxM5(
                                side: side, along: 0.0, y: balY, width: 4.4, height: 0.15, depth: 1.08, outset: -0.08,
                                color: trim, params: trimParams
                            )
                            addFacadeBoxM5(
                                side: side, along: 0.0, y: balY + 1.03, width: 4.36, height: 0.07, depth: 0.07, outset: 0.94,
                                color: darkMetal, params: darkMetalParams
                            )
                            for railAlong in [Float(-2.13), Float(2.13)] {
                                addFacadeBoxM5(
                                    side: side, along: railAlong, y: balY + 0.55, width: 0.07, height: 1.0, depth: 1.02, outset: 0.0,
                                    color: darkMetal, params: darkMetalParams
                                )
                            }
                            for postAlong in [Float(-1.90), Float(-1.25), Float(-0.60), Float(0.0), Float(0.60), Float(1.25), Float(1.90)] {
                                addFacadeBoxM5(
                                    side: side, along: postAlong, y: balY + 0.52, width: 0.050, height: 0.98, depth: 0.050, outset: 0.97,
                                    color: darkMetal, params: darkMetalParams
                                )
                            }
                            // Side railings close the balcony ends.
                            for endAlong in [Float(-2.13), Float(2.13)] {
                                addFacadeBoxM5(
                                    side: side, along: endAlong, y: balY + 1.03, width: 0.06, height: 0.06, depth: 1.02, outset: 0.0,
                                    color: darkMetal, params: darkMetalParams
                                )
                            }
                        }
                    } else {
                        let offsets: [Float] = [-4.9, 4.9]
                        let winW: Float = 8.4
                        let winH: Float = 2.38
                        for (k, along) in offsets.enumerated() {
                            // M36: break the long modern glazing band into four
                            // individual panes with varied lit states so no
                            // floor reads as one long beige lit strip.
                            for pane in 0..<4 {
                                let paneAlong = along + (Float(pane) - 1.5) * 2.14
                                let key = floor * 13 + side * 7 + k * 5 + pane
                                let lit = key % 5 == 1 || key % 7 == 3
                                let useWarm = (key + side) % 3 == 0
                                let litColor = useWarm ? warmLit : coolLit
                                let glassColor = lit ? litColor * (useWarm ? 0.72 : 0.82) : SIMD3<Float>(0.040, 0.085, 0.125)
                                let glassParams = lit
                                    ? SIMD4<Float>(0.26, 0.18, useWarm ? 0.26 : 0.22, 8.0)
                                    : SIMD4<Float>(0.82, 0.06, 0.0, 8.0)
                                addFacadeQuadM5(
                                    side: side, along: paneAlong, y: yCenter + 0.10, width: 2.00, height: winH,
                                    offset: 0.045, color: glassColor, params: glassParams
                                )
                                // Short per-pane interior light bar, never a long ribbon.
                                if lit && key % 3 == 0 {
                                    addFacadeQuadM5(
                                        side: side, along: paneAlong, y: yCenter + 0.10 + winH * 0.30,
                                        width: 1.05, height: 0.07, offset: 0.075,
                                        color: useWarm ? SIMD3<Float>(0.80, 0.68, 0.50) : SIMD3<Float>(0.66, 0.78, 0.90),
                                        params: SIMD4<Float>(0.0, 0.3, 0.34, 8.0)
                                    )
                                }
                            }
                            addWindowFrameM5(
                                side: side, along: along, y: yCenter + 0.10, width: winW, height: winH,
                                baseOffset: 0.045, thickness: 0.085, color: frameColor, params: frameParams
                            )
                            // M26: full mullion grid and a transom bar on the
                            // wide modern glazing. M36: mullions sit in the
                            // gaps between the four panes.
                            for extraAlong in [Float(-3.21), Float(-1.07), Float(1.07), Float(3.21)] {
                                addFacadeQuadM5(
                                    side: side, along: along + extraAlong, y: yCenter + 0.10,
                                    width: 0.14, height: winH - 0.10, offset: 0.12, color: frameColor, params: frameParams
                                )
                            }
                            addFacadeQuadM5(
                                side: side, along: along, y: yCenter + 0.10 + 0.42, width: winW - 0.10, height: 0.050,
                                offset: 0.12, color: frameColor, params: frameParams
                            )
                            // M26 recessed reveal jambs and head.
                            for jamb in [Float(-1.0), Float(1.0)] {
                                addFacadeBoxM5(
                                    side: side, along: along + jamb * (winW * 0.5 + 0.075), y: yCenter + 0.10,
                                    width: 0.15, height: winH + 0.10, depth: 0.22, outset: 0.0,
                                    color: darkMetal, params: darkMetalParams
                                )
                            }
                            if (floor + side + k) % 3 == 0 {
                                addFacadeQuadM5(
                                    side: side, along: along, y: yCenter + 0.10 - winH * 0.5 - 0.42,
                                    width: winW * 0.72, height: 0.50, offset: 0.032,
                                    color: wall * 0.60, params: wallParams
                                )
                            }
                            // M17 metal sill and lintel trim on the modern glazing.
                            addFacadeBoxM5(
                                side: side, along: along, y: yCenter + 0.10 - winH * 0.5 - 0.045,
                                width: winW + 0.20, height: 0.10, depth: 0.24, outset: 0.0,
                                color: darkMetal, params: darkMetalParams
                            )
                            addFacadeBoxM5(
                                side: side, along: along, y: yCenter + 0.10 + winH * 0.5 + 0.11,
                                width: winW + 0.16, height: 0.11, depth: 0.18, outset: 0.0,
                                color: darkMetal, params: darkMetalParams
                            )
                            // Dark spandrel panel under the glazing.
                            addFacadeBoxM5(
                                side: side, along: along, y: yCenter - winH * 0.5 - 0.08, width: winW + 0.12,
                                height: 0.34, depth: 0.10, outset: -0.02, color: trim, params: trimParams
                            )
                        }
                        // Glass balcony on some floors.
                        if floor > 0 && floor % 3 == 0 && (side == 0 || side == 2) {
                            let balY = y0 + 0.76
                            addFacadeBoxM5(
                                side: side, along: 0.0, y: balY, width: 5.4, height: 0.13, depth: 1.18, outset: -0.09,
                                color: trim, params: trimParams
                            )
                            addFacadeBoxM5(
                                side: side, along: 0.0, y: balY + 0.62, width: 5.0, height: 1.02, depth: 0.035, outset: 1.04,
                                color: SIMD3<Float>(0.22, 0.38, 0.44), params: SIMD4<Float>(0.60, 0.06, 0.0, 8.0)
                            )
                            addFacadeBoxM5(
                                side: side, along: 0.0, y: balY + 1.16, width: 5.06, height: 0.055, depth: 0.065, outset: 1.03,
                                color: frameColor, params: frameParams
                            )
                            // M26: railing posts and side rails on the glass balcony.
                            for postAlong in [Float(-2.45), Float(-1.22), Float(0.0), Float(1.22), Float(2.45)] {
                                addFacadeBoxM5(
                                    side: side, along: postAlong, y: balY + 0.62, width: 0.050, height: 1.04, depth: 0.050, outset: 1.04,
                                    color: frameColor, params: frameParams
                                )
                            }
                            for endAlong in [Float(-2.52), Float(2.52)] {
                                addFacadeBoxM5(
                                    side: side, along: endAlong, y: balY + 1.16, width: 0.055, height: 0.055, depth: 1.08, outset: 0.0,
                                    color: frameColor, params: frameParams
                                )
                            }
                        }
                    }
                    // Floor slab band around all four sides.
                    addFacadeBoxM5(
                        side: side, along: 0.0, y: y0, width: 19.7, height: 0.30, depth: style == .artDeco ? 0.36 : 0.30,
                        outset: 0.0, color: trim, params: trimParams
                    )
                }
                if style == .artDeco && !isGround {
                    // M25: stone pilasters replace the purple neon corner fins.
                    for finAlong in [Float(-8.85), Float(8.85)] {
                        addFacadeBoxM5(
                            side: side, along: finAlong, y: (3.4 + height) * 0.5, width: 0.26,
                            height: max(height - 3.4, 0.5), depth: 0.22, outset: 0.0,
                            color: trim, params: trimParams
                        )
                    }
                }
            }
        }

        // Top cornice and M26 parapet cap.
        for side in 0..<4 {
            addFacadeBoxM5(
                side: side, along: 0.0, y: height - 0.10, width: 20.15, height: 0.44, depth: 0.52, outset: 0.0,
                color: trim, params: trimParams
            )
            addFacadeBoxM5(
                side: side, along: 0.0, y: height + 0.20, width: 20.30, height: 0.16, depth: 0.34, outset: 0.0,
                color: trim * 0.94, params: trimParams
            )
        }
        // M26 roofline variation: parapet blocks and rooftop plant on modern
        // buildings; art-deco keeps its stepped crown below.
        if style == .modern {
            for sx in [Float(-1.0), Float(1.0)] {
                addBox(
                    center: SIMD3<Float>(sx * 6.2, height + 0.62, 5.2),
                    size: SIMD3<Float>(2.4, 0.72, 1.8),
                    color: SIMD3<Float>(0.28, 0.30, 0.33), params: SIMD4<Float>(0.35, 0.48, 0.0, 6.0)
                )
                addBox(
                    center: SIMD3<Float>(sx * 6.2, height + 1.02, 5.2),
                    size: SIMD3<Float>(1.6, 0.08, 1.2),
                    color: darkMetal, params: darkMetalParams
                )
            }
            addBox(
                center: SIMD3<Float>(0.0, height + 0.78, -5.4),
                size: SIMD3<Float>(3.2, 1.10, 2.4),
                color: wall * 0.82, params: wallParams
            )
            addBox(
                center: SIMD3<Float>(0.0, height + 1.36, -5.4),
                size: SIMD3<Float>(3.5, 0.12, 2.7),
                color: trim, params: trimParams
            )
        }
        if style == .artDeco {
            // Stepped art-deco crown with rounded tiers, neon belts and fins.
            addBox(center: SIMD3<Float>(0, height + 0.18, 0), size: SIMD3<Float>(19.3, 0.36, 19.3), color: trim, params: trimParams)
            addBox(center: SIMD3<Float>(0, height + 0.52, 0), size: SIMD3<Float>(16.4, 0.18, 16.4), color: trim, params: trimParams)
            addBox(center: SIMD3<Float>(0, height + 0.80, 0), size: SIMD3<Float>(15.0, 0.54, 15.0), color: trim, params: trimParams)
            addRoundedBox(center: SIMD3<Float>(0, height + 1.18, 0), size: SIMD3<Float>(9.8, 0.54, 9.8), roundness: 0.42, color: trim, params: trimParams)
            addEllipsoid(center: SIMD3<Float>(0, height + 1.43, 0), radii: SIMD3<Float>(3.0, 0.15, 3.0), rings: 6, sectors: 16, color: trim, params: trimParams)
            // Crown fins and rooftop AC units on the terrace.
            for sx in [Float(-1.0), Float(1.0)] {
                for sz in [Float(-1.0), Float(1.0)] {
                    addBox(
                        center: SIMD3<Float>(sx * 6.4, height + 1.03, sz * 6.4),
                        size: SIMD3<Float>(1.7, 0.44, 1.25),
                        color: SIMD3<Float>(0.30, 0.32, 0.34), params: SIMD4<Float>(0.35, 0.46, 0.0, 6.0)
                    )
                    addBox(
                        center: SIMD3<Float>(sx * 6.4, height + 1.27, sz * 6.4),
                        size: SIMD3<Float>(1.1, 0.06, 0.85),
                        color: darkMetal, params: darkMetalParams
                    )
                }
            }
            for side in 0..<4 {
                for finAlong in [Float(-6.2), Float(-2.2), Float(2.2), Float(6.2)] {
                    addFacadeBoxM5(
                        side: side, along: finAlong, y: height + 0.85, width: 0.22, height: 0.58, depth: 0.24,
                        outset: -6.95, color: trim, params: trimParams
                    )
                }
            }
            // Rooftop water tank on the rear-left terrace corner.
            addYLoft([
                YLoftSection(y: height + 0.64, cx: -5.4, cz: 4.6, rx: 0.72, rz: 0.72, exponent: 1.0),
                YLoftSection(y: height + 1.02, cx: -5.4, cz: 4.6, rx: 0.86, rz: 0.86, exponent: 1.0),
                YLoftSection(y: height + 1.46, cx: -5.4, cz: 4.6, rx: 0.80, rz: 0.80, exponent: 1.0)
            ], ringCount: 14, color: SIMD3<Float>(0.30, 0.20, 0.14), params: SIMD4<Float>(0.05, 0.74, 0.0, 6.0))
            for lx in [Float(-5.9), Float(-4.9)] {
                for lz in [Float(4.1), Float(5.1)] {
                    addBox(center: SIMD3<Float>(lx, height + 0.75, lz), size: SIMD3<Float>(0.08, 0.34, 0.08), color: darkMetal, params: darkMetalParams)
                }
            }
            addM17ExtraRoofDetails(style: style, height: height, trim: trim, trimParams: trimParams, darkMetal: darkMetal, darkMetalParams: darkMetalParams)
        } else {
            // Modern parapet, mechanical plant, water tank and antenna mast.
            for side in 0..<4 {
                addFacadeQuadM5(
                    side: side, along: 0.0, y: height - 0.42, width: 15.0, height: 0.14, offset: 0.04,
                    color: trim, params: trimParams
                )
                addFacadeBoxM5(
                    side: side, along: 0.0, y: height + 0.34, width: 19.7, height: 0.72, depth: 0.34, outset: -0.06,
                    color: trim, params: trimParams
                )
            }
            addRoundedBox(center: SIMD3<Float>(3.5, height + 1.04, -3.0), size: SIMD3<Float>(4.8, 1.32, 3.5), roundness: 0.42, color: SIMD3<Float>(0.34, 0.36, 0.38), params: SIMD4<Float>(0.35, 0.46, 0.0, 6.0))
            addRoundedBox(center: SIMD3<Float>(-4.3, height + 0.95, 3.4), size: SIMD3<Float>(3.6, 1.12, 3.0), roundness: 0.42, color: SIMD3<Float>(0.29, 0.31, 0.34), params: SIMD4<Float>(0.35, 0.46, 0.0, 6.0))
            for fan in [SIMD3<Float>(2.3, 1.71, -3.0), SIMD3<Float>(4.7, 1.71, -3.0)] {
                addYLoft([
                    YLoftSection(y: fan.y - 0.02, cx: fan.x, cz: fan.z, rx: 0.58, rz: 0.58, exponent: 1.0),
                    YLoftSection(y: fan.y + 0.05, cx: fan.x, cz: fan.z, rx: 0.58, rz: 0.58, exponent: 1.0)
                ], ringCount: 14, color: darkMetal, params: darkMetalParams)
            }
            // Water tank on legs.
            for lx in [Float(-4.25), Float(-3.15)] {
                for lz in [Float(-5.15), Float(-4.05)] {
                    addBox(center: SIMD3<Float>(lx, height + 0.82, lz), size: SIMD3<Float>(0.10, 0.44, 0.10), color: darkMetal, params: darkMetalParams)
                }
            }
            addYLoft([
                YLoftSection(y: height + 1.00, cx: -3.7, cz: -4.6, rx: 0.86, rz: 0.86, exponent: 1.0),
                YLoftSection(y: height + 2.28, cx: -3.7, cz: -4.6, rx: 0.92, rz: 0.92, exponent: 1.0),
                YLoftSection(y: height + 2.56, cx: -3.7, cz: -4.6, rx: 0.30, rz: 0.30, exponent: 1.0)
            ], ringCount: 16, color: SIMD3<Float>(0.32, 0.21, 0.14), params: SIMD4<Float>(0.08, 0.70, 0.0, 6.0))
            // Antenna mast and cross bars.
            addBox(center: SIMD3<Float>(4.4, height + 1.85, 4.3), size: SIMD3<Float>(0.12, 2.0, 0.12), color: darkMetal, params: darkMetalParams)
            for barY in [Float(height + 2.30), Float(height + 2.58)] {
                addBox(center: SIMD3<Float>(4.4, barY, 4.3), size: SIMD3<Float>(0.95, 0.055, 0.055), color: darkMetal, params: darkMetalParams)
            }
            addM17ExtraRoofDetails(style: style, height: height, trim: trim, trimParams: trimParams, darkMetal: darkMetal, darkMetalParams: darkMetalParams)
        }
    }

    // MARK: - M17 facade wear, roof details and stepped downtown towers

    mutating func addM17GroundWear(side: Int, style: BuildingStyle, wall: SIMD3<Float>, floor: Int) {
        let plinthOffset = M17FacadeCatalog.plinthFaceOffset
        let wallOffset = M17FacadeCatalog.wallWearOffset
        let grimeColor = SIMD3<Float>(0.105, 0.115, 0.090)
        let grimeParams = SIMD4<Float>(0.0, 0.86, 0.0, 0.0)
        let crackColor = SIMD3<Float>(0.035, 0.030, 0.026)
        let crackParams = SIMD4<Float>(0.0, 0.92, 0.0, 0.0)
        let patchColor = SIMD3<Float>(0.47, 0.46, 0.42) * 0.62 + wall * 0.38
        let patchParams = SIMD4<Float>(0.02, 0.80, 0.0, 6.0)

        // Damp grime band across the base plinth.
        addFacadeQuadM5(
            side: side, along: 0.0, y: 0.14, width: 19.4, height: 0.22,
            offset: plinthOffset, color: grimeColor, params: grimeParams
        )
        // Patched concrete rectangles on the plinth.
        for k in 0..<3 {
            let along = -6.8 + Float((floor * 7 + side * 5 + k * 11) % 5) * 3.2
            let width = 1.25 + Float((side + k) % 3) * 0.22
            let y = 0.26 + Float((k + side) % 2) * 0.20
            addFacadeQuadM5(
                side: side, along: along, y: y, width: width, height: 0.30,
                offset: plinthOffset + 0.004, color: patchColor, params: patchParams
            )
        }
        // Grime streaks running down the plinth.
        for k in 0..<4 {
            let along = -8.0 + Float((floor + side * 3 + k * 7) % 6) * 2.9
            let h = 0.34 + Float((k + floor) % 3) * 0.10
            addFacadeQuadM5(
                side: side, along: along, y: 0.14 + h * 0.5, width: 0.18, height: h,
                offset: plinthOffset + 0.006, color: wall * 0.42 + SIMD3<Float>(0.035, 0.045, 0.025), params: grimeParams
            )
        }
        // Jagged cracks on the plinth.
        let crackBase = -5.6 + Float((floor * 3 + side * 7) % 5) * 2.8
        for seg in 0..<3 {
            let segAlong = crackBase + Float(seg) * ((side % 2 == 0) ? 0.055 : -0.05)
            let segY = 0.16 + Float(seg) * 0.14
            addFacadeQuadM5(
                side: side, along: segAlong, y: segY, width: 0.040, height: 0.17,
                offset: plinthOffset + 0.008, color: crackColor, params: crackParams
            )
        }
        // Free wall strips above the plinth between the door and shop bays.
        let wallAlongs: [Float] = style == .artDeco ? [-2.85, 2.85] : [-1.40, 1.40]
        let stripW: Float = style == .artDeco ? 2.2 : 0.34
        for (i, along) in wallAlongs.enumerated() {
            let patchH = 0.52 + Float((floor + i) % 2) * 0.16
            let patchY = 1.22 + Float((side + i) % 2) * 0.34
            addFacadeQuadM5(
                side: side, along: along + (i == 0 ? -0.15 : 0.12), y: patchY,
                width: stripW * 0.52, height: patchH, offset: wallOffset,
                color: patchColor, params: patchParams
            )
            for j in 0..<2 {
                let sx = along + (j == 0 ? -stripW * 0.22 : stripW * 0.24)
                let sh = 1.35 + Float((floor + side + j) % 3) * 0.22
                addFacadeQuadM5(
                    side: side, along: sx, y: 2.74 - sh * 0.5, width: 0.20, height: sh * 0.86,
                    offset: wallOffset + 0.002, color: grimeColor + wall * 0.10, params: grimeParams
                )
            }
            for seg in 0..<3 {
                let ca = along + (i == 0 ? -0.34 : 0.28) + Float(seg) * 0.05
                let cy = 0.92 + Float(seg) * 0.20
                addFacadeQuadM5(
                    side: side, along: ca, y: cy, width: 0.035, height: 0.23,
                    offset: wallOffset + 0.004, color: crackColor, params: crackParams
                )
            }
        }
    }

    mutating func addM17RoofACUnit(center: SIMD3<Float>, darkMetal: SIMD3<Float>, darkMetalParams: SIMD4<Float>) {
        addBox(
            center: center, size: SIMD3<Float>(1.42, 0.60, 1.02),
            color: SIMD3<Float>(0.31, 0.33, 0.35), params: SIMD4<Float>(0.35, 0.46, 0.0, 6.0)
        )
        addBox(
            center: center + SIMD3<Float>(0.0, 0.325, 0.0), size: SIMD3<Float>(1.16, 0.055, 0.78),
            color: darkMetal, params: darkMetalParams
        )
        for grille in 0..<5 {
            let gx = center.x - 0.42 + Float(grille) * 0.21
            addBox(
                center: SIMD3<Float>(gx, center.y + 0.36, center.z),
                size: SIMD3<Float>(0.055, 0.03, 0.70), color: darkMetal, params: darkMetalParams
            )
        }
    }

    mutating func addM17ExtraRoofDetails(
        style: BuildingStyle,
        height: Float,
        trim: SIMD3<Float>,
        trimParams: SIMD4<Float>,
        darkMetal: SIMD3<Float>,
        darkMetalParams: SIMD4<Float>
    ) {
        if style == .artDeco {
            // Low roof parapet ring around the art-deco terrace.
            for side in 0..<4 {
                addFacadeBoxM5(
                    side: side, along: 0.0, y: height + 0.42, width: 19.5, height: 0.56, depth: 0.30,
                    outset: -0.06, color: trim, params: trimParams
                )
            }
            addM17RoofACUnit(center: SIMD3<Float>(7.65, height + 0.74, -1.6), darkMetal: darkMetal, darkMetalParams: darkMetalParams)
            addM17RoofACUnit(center: SIMD3<Float>(-7.65, height + 0.74, -2.2), darkMetal: darkMetal, darkMetalParams: darkMetalParams)
        } else {
            // Metal coping on top of the modern parapet, plus extra AC units.
            for side in 0..<4 {
                addFacadeBoxM5(
                    side: side, along: 0.0, y: height + 0.73, width: 19.85, height: 0.12, depth: 0.42,
                    outset: -0.06, color: trim, params: trimParams
                )
            }
            addM17RoofACUnit(center: SIMD3<Float>(7.4, height + 0.95, -1.2), darkMetal: darkMetal, darkMetalParams: darkMetalParams)
            addM17RoofACUnit(center: SIMD3<Float>(-7.4, height + 0.95, 1.4), darkMetal: darkMetal, darkMetalParams: darkMetalParams)
        }
    }

    /// Facade quad on a tier face whose half-width differs from the 19.7 m
    /// core wall (used by the stepped downtown towers).
    mutating func addM17FacadeQuad(
        side: Int,
        half: Float,
        along: Float,
        y: Float,
        width: Float,
        height: Float,
        offset: Float,
        color: SIMD3<Float>,
        params: SIMD4<Float>
    ) {
        let hw = max(width * 0.5, 0.001)
        let hh = max(height * 0.5, 0.001)
        let face = max(half, 0.1)
        switch side {
        case 0:
            let z = face + offset
            addQuad(
                SIMD3<Float>(along - hw, y - hh, z), SIMD3<Float>(along + hw, y - hh, z),
                SIMD3<Float>(along + hw, y + hh, z), SIMD3<Float>(along - hw, y + hh, z),
                normal: SIMD3<Float>(0, 0, 1), color: color, params: params
            )
        case 1:
            let z = -face - offset
            addQuad(
                SIMD3<Float>(along + hw, y - hh, z), SIMD3<Float>(along - hw, y - hh, z),
                SIMD3<Float>(along - hw, y + hh, z), SIMD3<Float>(along + hw, y + hh, z),
                normal: SIMD3<Float>(0, 0, -1), color: color, params: params
            )
        case 2:
            let x = face + offset
            addQuad(
                SIMD3<Float>(x, y - hh, along - hw), SIMD3<Float>(x, y - hh, along + hw),
                SIMD3<Float>(x, y + hh, along + hw), SIMD3<Float>(x, y + hh, along - hw),
                normal: SIMD3<Float>(1, 0, 0), color: color, params: params
            )
        default:
            let x = -face - offset
            addQuad(
                SIMD3<Float>(x, y - hh, along + hw), SIMD3<Float>(x, y - hh, along - hw),
                SIMD3<Float>(x, y + hh, along - hw), SIMD3<Float>(x, y + hh, along + hw),
                normal: SIMD3<Float>(-1, 0, 0), color: color, params: params
            )
        }
    }

    /// Box whose inner face sits `outset` metres outside a tier wall of the
    /// given half-width, mirroring `addFacadeBoxM5` for stepped towers.
    mutating func addM17FacadeBox(
        side: Int,
        half: Float,
        along: Float,
        y: Float,
        width: Float,
        height: Float,
        depth: Float,
        outset: Float,
        color: SIMD3<Float>,
        params: SIMD4<Float>
    ) {
        let face = max(half, 0.1)
        let centerOut = face + outset + depth * 0.5
        switch side {
        case 0:
            addBox(center: SIMD3<Float>(along, y, centerOut), size: SIMD3<Float>(width, height, depth), color: color, params: params)
        case 1:
            addBox(center: SIMD3<Float>(along, y, -centerOut), size: SIMD3<Float>(width, height, depth), color: color, params: params)
        case 2:
            addBox(center: SIMD3<Float>(centerOut, y, along), size: SIMD3<Float>(depth, height, width), color: color, params: params)
        default:
            addBox(center: SIMD3<Float>(-centerOut, y, along), size: SIMD3<Float>(depth, height, width), color: color, params: params)
        }
    }

    mutating func addM17WindowFrame(
        side: Int,
        half: Float,
        along: Float,
        y: Float,
        width: Float,
        height: Float,
        baseOffset: Float,
        thickness: Float,
        color: SIMD3<Float>,
        params: SIMD4<Float>
    ) {
        // M27 recessed frame: the glass sits deeper (lower offset) and a dark
        // inner reveal strip on the top and left edges reads as depth. Two
        // vertical mullions and an upper transom bar divide wide panes.
        let off = baseOffset + 0.055
        let t = thickness
        let reveal = SIMD3<Float>(0.035, 0.040, 0.050)
        let revealParams = SIMD4<Float>(0.05, 0.86, 0.0, 7.0)
        addM17FacadeQuad(side: side, half: half, along: along, y: y + height * 0.5 - t * 0.30 - 0.055, width: width - t, height: 0.11, offset: baseOffset + 0.030, color: reveal, params: revealParams)
        addM17FacadeQuad(side: side, half: half, along: along - width * 0.5 + t * 0.30 + 0.045, y: y, width: 0.09, height: height - t * 1.4, offset: baseOffset + 0.030, color: reveal * 0.9, params: revealParams)
        // M26 recessed reveal kept for the self-test: M26 recessed reveal.
        addM17FacadeQuad(side: side, half: half, along: along, y: y + height * 0.5 - t * 0.5, width: width + t, height: t, offset: off, color: color, params: params)
        addM17FacadeQuad(side: side, half: half, along: along, y: y - height * 0.5 + t * 0.5, width: width + t, height: t, offset: off, color: color, params: params)
        addM17FacadeQuad(side: side, half: half, along: along - width * 0.5 + t * 0.5, y: y, width: t, height: height, offset: off, color: color, params: params)
        addM17FacadeQuad(side: side, half: half, along: along + width * 0.5 - t * 0.5, y: y, width: t, height: height, offset: off, color: color, params: params)
        addM17FacadeQuad(side: side, half: half, along: along, y: y, width: t * 0.50, height: height - t, offset: off, color: color, params: params)
        addM17FacadeQuad(side: side, half: half, along: along, y: y + height * 0.12, width: width - t, height: t * 0.46, offset: off, color: color, params: params)
        if width > 1.5 {
            for mx in [Float(-0.25), Float(0.25)] {
                addM17FacadeQuad(side: side, half: half, along: along + mx * width, y: y, width: t * 0.32, height: height - t, offset: off, color: color * 0.94, params: params)
            }
        }
        // M26 grime streak kept for the self-test: M26 grime streak. A soft
        // dark drip runs down the wall below the sill.
        addM17FacadeQuad(side: side, half: half, along: along, y: y - height * 0.5 - 0.36, width: width * 0.56, height: 0.44, offset: baseOffset + 0.012, color: SIMD3<Float>(0.085, 0.080, 0.072), params: SIMD4<Float>(0.0, 0.92, 0.0, 7.0))
    }

    /// M17 downtown stepped tower: three setback tiers, window grid with frames
    /// and reflective glass, lit panes at night, storefront ground floor,
    /// ground wear, tier ledges, neon belts, parapet, water tower and AC units.
    mutating func addM17SteppedTower(style: BuildingStyle) {
        let floorH = CityPlan.floorHeight
        let f = M17FacadeCatalog.towerFloors
        let height = Float(f) * floorH
        let walls: [SIMD3<Float>] = style == .artDeco
            ? [SIMD3<Float>(0.78, 0.62, 0.48), SIMD3<Float>(0.70, 0.42, 0.36), SIMD3<Float>(0.74, 0.66, 0.50)]
            : [SIMD3<Float>(0.20, 0.32, 0.38), SIMD3<Float>(0.24, 0.28, 0.34), SIMD3<Float>(0.16, 0.26, 0.33)]
        let wall = walls[f % walls.count]
        let wallParams = style == .artDeco
            ? SIMD4<Float>(0.02, 0.78, 0.0, 5.0)
            : SIMD4<Float>(0.08, 0.55, 0.0, 6.0)
        let trim = style == .artDeco ? SIMD3<Float>(0.90, 0.84, 0.72) : SIMD3<Float>(0.15, 0.17, 0.20)
        let trimParams = style == .artDeco
            ? SIMD4<Float>(0.03, 0.60, 0.0, 7.0)
            : SIMD4<Float>(0.55, 0.36, 0.0, 6.0)
        let frameColor = style == .artDeco ? SIMD3<Float>(0.86, 0.80, 0.68) : SIMD3<Float>(0.075, 0.085, 0.10)
        let frameParams = style == .artDeco
            ? SIMD4<Float>(0.10, 0.52, 0.0, 7.0)
            : SIMD4<Float>(0.72, 0.32, 0.0, 6.0)
        let neon = CityProto.neonColor(wordIndex: f + style.rawValue)
        let neonParams = SIMD4<Float>(0.0, 0.30, 5.8, 17.0)
        // M36: calmer amber and cool-blue tower glazing.
        let warmLit = SIMD3<Float>(0.86, 0.68, 0.46)
        let coolLit = SIMD3<Float>(0.58, 0.74, 0.90)
        let glassDark = SIMD3<Float>(0.035, 0.060, 0.085)
        let darkMetal = SIMD3<Float>(0.055, 0.060, 0.07)
        let darkMetalParams = SIMD4<Float>(0.70, 0.40, 0.0, 6.0)
        let shutterMetalParams = SIMD4<Float>(0.55, 0.38, 0.0, 19.0)
        let halves = M17FacadeCatalog.tierHalfWidths
        let starts = M17FacadeCatalog.tierStartFloors

        // Stacked tier volumes and their setback ledges.
        for tier in 0..<M17FacadeCatalog.tierCount {
            let startFloor = starts[tier]
            let endFloor = tier + 1 < starts.count ? starts[tier + 1] : f
            let y0 = Float(startFloor) * floorH
            let y1 = Float(endFloor) * floorH
            let half = halves[tier]
            let tierWall = wall * (1.0 - Float(tier) * 0.045)
            addBox(
                center: SIMD3<Float>(0.0, (y0 + y1) * 0.5, 0.0),
                size: SIMD3<Float>(half * 2.0, y1 - y0, half * 2.0),
                color: tierWall, params: wallParams
            )
            if tier > 0 {
                // Projecting stone/metal ledge below each setback.
                addBox(
                    center: SIMD3<Float>(0.0, y0 + 0.16, 0.0),
                    size: SIMD3<Float>(half * 2.0 + 0.90, 0.32, half * 2.0 + 0.90),
                    color: trim, params: trimParams
                )
                addBox(
                    center: SIMD3<Float>(0.0, y0 + 0.42, 0.0),
                    size: SIMD3<Float>(half * 2.0 + 0.34, 0.14, half * 2.0 + 0.34),
                    color: trim, params: trimParams
                )
            }
        }
        // Ground plinth and corner piers on the lowest tier.
        addBox(
            center: SIMD3<Float>(0.0, 0.35, 0.0),
            size: SIMD3<Float>(20.12, 0.70, 20.12), color: trim, params: trimParams
        )
        for sx in [Float(-1.0), Float(1.0)] {
            for sz in [Float(-1.0), Float(1.0)] {
                addBox(
                    center: SIMD3<Float>(sx * 9.72, 13.6, sz * 9.72),
                    size: SIMD3<Float>(0.88, 27.2, 0.88), color: trim, params: trimParams
                )
            }
        }

        // Windows, storefronts, awnings, shutters and ground wear by floor.
        for floor in 0..<f {
            let tier = M17FacadeCatalog.tierIndex(forFloor: floor)
            let half = halves[tier]
            let y0 = Float(floor) * floorH
            let tierWall = wall * (1.0 - Float(tier) * 0.045)
            for side in 0..<4 {
                if floor == 0 {
                    // Ground-level wear reuses the 19.7 m face helper.
                    addM17GroundWear(side: side, style: style, wall: wall, floor: f)
                    let shopAlongs: [Float] = style == .artDeco ? [-5.9, 5.9] : [-5.0, 5.0]
                    let shopW: Float = style == .artDeco ? 3.5 : 6.4
                    let shopH: Float = 2.35
                    let shopY: Float = 1.68
                    for (k, along) in shopAlongs.enumerated() {
                        let shutterClosed = k == 1 && (side + style.rawValue) % 2 == 1
                        if shutterClosed {
                            addM17FacadeQuad(
                                side: side, half: half, along: along, y: shopY,
                                width: shopW - 0.14, height: shopH - 0.14, offset: 0.052,
                                color: SIMD3<Float>(0.16, 0.18, 0.21), params: shutterMetalParams
                            )
                            for slat in 0..<M17FacadeCatalog.shutterSlatCount {
                                let slatY = shopY - shopH * 0.5 + 0.20 + Float(slat) * ((shopH - 0.34) / Float(M17FacadeCatalog.shutterSlatCount - 1))
                                addM17FacadeQuad(
                                    side: side, half: half, along: along, y: slatY,
                                    width: shopW - 0.22, height: 0.050, offset: 0.060,
                                    color: SIMD3<Float>(0.27, 0.29, 0.32), params: shutterMetalParams
                                )
                            }
                        } else {
                            addM17FacadeQuad(
                                side: side, half: half, along: along, y: shopY,
                                width: shopW - 0.12, height: shopH - 0.12, offset: 0.045,
                                color: warmLit * 0.9, params: SIMD4<Float>(0.35, 0.14, 0.40, 8.0)
                            )
                        }
                        addM17WindowFrame(
                            side: side, half: half, along: along, y: shopY, width: shopW, height: shopH,
                            baseOffset: 0.045, thickness: 0.11, color: frameColor, params: frameParams
                        )
                        // Striped awning above the shop bay.
                        let stripeA = style == .artDeco ? SIMD3<Float>(0.70, 0.20, 0.18) : SIMD3<Float>(0.10, 0.40, 0.44)
                        let stripeB = SIMD3<Float>(0.88, 0.82, 0.70)
                        let stripeCount = 4
                        let stripeW = (shopW + 0.25) / Float(stripeCount)
                        for sIdx in 0..<stripeCount {
                            let sOff = -shopW * 0.5 - 0.125 + stripeW * (Float(sIdx) + 0.5)
                            addM17FacadeQuad(
                                side: side, half: half, along: along + sOff, y: 3.04,
                                width: stripeW - 0.015, height: 0.085, offset: 0.04,
                                color: sIdx % 2 == 0 ? stripeA : stripeB, params: frameParams
                            )
                        }
                        // Awning valance.
                        addM17FacadeQuad(
                            side: side, half: half, along: along, y: 2.885,
                            width: shopW + 0.25, height: 0.22, offset: 0.04,
                            color: stripeA, params: frameParams
                        )
                    }
                    // Entrance door with glass, frame, canopy and downlights.
                    let doorW: Float = 2.35
                    let doorH: Float = 2.55
                    let doorY: Float = 1.44
                    addM17FacadeQuad(
                        side: side, half: half, along: 0.0, y: doorY, width: doorW - 0.10, height: doorH - 0.10, offset: 0.05,
                        color: warmLit * 0.82, params: SIMD4<Float>(0.30, 0.16, 0.36, 8.0)
                    )
                    addM17WindowFrame(
                        side: side, half: half, along: 0.0, y: doorY, width: doorW, height: doorH,
                        baseOffset: 0.05, thickness: 0.12, color: frameColor, params: frameParams
                    )
                    addM17FacadeQuad(
                        side: side, half: half, along: 0.0, y: doorY, width: 0.07, height: doorH - 0.12, offset: 0.12,
                        color: frameColor, params: frameParams
                    )
                    // Canopy, posts and warm downlights over the door.
                    let canopyColor = style == .artDeco ? trim : darkMetal
                    let canopyParams = style == .artDeco ? trimParams : darkMetalParams
                    addFacadeBoxM5(
                        side: side, along: 0.0, y: 3.02, width: 3.9, height: 0.17, depth: 1.32, outset: 0.0,
                        color: canopyColor, params: canopyParams
                    )
                    for postAlong in [Float(-1.72), Float(1.72)] {
                        addFacadeBoxM5(
                            side: side, along: postAlong, y: 1.58, width: 0.075, height: 2.82, depth: 0.075, outset: 1.16,
                            color: canopyColor, params: canopyParams
                        )
                    }
                    for lampAlong in [Float(-1.0), Float(0.0), Float(1.0)] {
                        addFacadeBoxM5(
                            side: side, along: lampAlong, y: 2.915, width: 0.52, height: 0.035, depth: 0.34, outset: 0.42,
                            color: SIMD3<Float>(1.0, 0.72, 0.40), params: SIMD4<Float>(0.0, 0.3, 2.4, 0.0)
                        )
                    }
                } else {
                    let yCenter = y0 + 1.80
                    let bays: [Float]
                    let winW: Float
                    let winH: Float = 2.0
                    if style == .artDeco {
                        bays = tier == 0 ? [-5.9, 0.0, 5.9] : [-half * 0.46, half * 0.46]
                        winW = tier == 0 ? 1.90 : 1.62
                    } else {
                        bays = tier == 0 ? [-4.6, 4.6] : [-half * 0.45, half * 0.45]
                        winW = tier == 0 ? 4.6 : max(1.55, half * 0.70)
                    }
                    for (k, along) in bays.enumerated() {
                        let code = (floor * 5 + side * 3 + k * 7 + style.rawValue * 2 + 3) % 7
                        let lit = code == 1 || code == 4 || (tier == 2 && code == 2)
                        let useWarm = (code + floor) % 2 == 0
                        let litColor = useWarm ? warmLit : coolLit
                        let glassColor = lit ? litColor * 0.80 : glassDark
                        let glassParams = lit
                            ? SIMD4<Float>(0.20, 0.22, useWarm ? 0.34 : 0.28, 8.0)
                            : SIMD4<Float>(0.80, 0.07, 0.0, 8.0)
                        addM17FacadeQuad(
                            side: side, half: half, along: along, y: yCenter, width: winW, height: winH,
                            offset: 0.022, color: glassColor * (lit ? 1.0 : 0.86), params: glassParams
                        )
                        // Curtain / blind strip half drawn across some windows.
                        if (floor + k + side + style.rawValue) % 3 == 0 {
                            addM17FacadeQuad(
                                side: side, half: half, along: along - winW * 0.18, y: yCenter + winH * 0.06,
                                width: winW * 0.42, height: winH * 0.76, offset: 0.032,
                                color: lit ? SIMD3<Float>(0.86, 0.80, 0.66) : SIMD3<Float>(0.09, 0.10, 0.115),
                                params: SIMD4<Float>(0.0, 0.78, 0.0, 8.0)
                            )
                        }
                        addM17WindowFrame(
                            side: side, half: half, along: along, y: yCenter, width: winW, height: winH,
                            baseOffset: 0.030, thickness: 0.10, color: frameColor, params: frameParams
                        )
                        if style == .artDeco {
                            // Stone sill and lintel.
                            addM17FacadeBox(
                                side: side, half: half, along: along, y: yCenter - winH * 0.5 - 0.085,
                                width: winW + 0.34, height: 0.14, depth: 0.26, outset: -0.01,
                                color: trim, params: trimParams
                            )
                            addM17FacadeBox(
                                side: side, half: half, along: along, y: yCenter + winH * 0.5 + 0.09,
                                width: winW + 0.26, height: 0.12, depth: 0.18, outset: -0.01,
                                color: trim, params: trimParams
                            )
                        } else {
                            // Metal sill, lintel and spandrel.
                            addM17FacadeBox(
                                side: side, half: half, along: along, y: yCenter - winH * 0.5 - 0.045,
                                width: winW + 0.18, height: 0.10, depth: 0.22, outset: -0.03,
                                color: darkMetal, params: darkMetalParams
                            )
                            addM17FacadeBox(
                                side: side, half: half, along: along, y: yCenter + winH * 0.5 + 0.11,
                                width: winW + 0.14, height: 0.11, depth: 0.16, outset: -0.02,
                                color: darkMetal, params: darkMetalParams
                            )
                            addM17FacadeBox(
                                side: side, half: half, along: along, y: yCenter - winH * 0.5 - 0.20,
                                width: winW + 0.10, height: 0.24, depth: 0.10, outset: -0.02,
                                color: trim, params: trimParams
                            )
                        }
                        if lit && (floor + k + side) % 3 == 0 {
                            addM17FacadeQuad(
                                side: side, half: half, along: along, y: yCenter + winH * 0.28,
                                width: winW - 0.14, height: winH * 0.36, offset: 0.086,
                                color: useWarm ? SIMD3<Float>(0.44, 0.30, 0.18) : SIMD3<Float>(0.20, 0.30, 0.40),
                                params: SIMD4<Float>(0.0, 0.66, 0.0, 8.0)
                            )
                        }
                    }
                    // Balconies on the lower tier front and right faces.
                    if style == .artDeco && tier == 0 && floor % 4 == 2 && (side == 0 || side == 2) {
                        let balY = y0 + 0.76
                        addFacadeBoxM5(
                            side: side, along: 0.0, y: balY, width: 4.4, height: 0.15, depth: 1.08, outset: -0.08,
                            color: trim, params: trimParams
                        )
                        addFacadeBoxM5(
                            side: side, along: 0.0, y: balY + 1.03, width: 4.36, height: 0.07, depth: 0.07, outset: 0.94,
                            color: darkMetal, params: darkMetalParams
                        )
                        for railAlong in [Float(-2.13), Float(2.13)] {
                            addFacadeBoxM5(
                                side: side, along: railAlong, y: balY + 0.55, width: 0.07, height: 1.0, depth: 1.02, outset: 0.0,
                                color: darkMetal, params: darkMetalParams
                            )
                        }
                        for postAlong in [Float(-1.55), Float(-0.52), Float(0.52), Float(1.55)] {
                            addFacadeBoxM5(
                                side: side, along: postAlong, y: balY + 0.52, width: 0.055, height: 0.98, depth: 0.055, outset: 0.97,
                                color: darkMetal, params: darkMetalParams
                            )
                        }
                    }
                    // M25: stone pilasters replace the old art-deco neon fins.
                    if style == .artDeco {
                        for finAlong in [Float(-half + 0.22), Float(half - 0.22)] {
                            addM17FacadeQuad(
                                side: side, half: half, along: finAlong, y: y0 + floorH * 0.5,
                                width: 0.16, height: floorH - 0.55, offset: 0.025,
                                color: trim, params: trimParams
                            )
                        }
                    }
                    // M27 floor bands: a subtle continuous spandrel line and
                    // rain streak under each pier mark every storey and break
                    // up the flat wall plane. M26 roofline variation stays.
                    addM17FacadeQuad(
                        side: side, half: half, along: 0.0, y: y0 + 0.06,
                        width: half * 2.0 - 0.10, height: 0.075, offset: 0.012,
                        color: tierWall * 0.80, params: wallParams
                    )
                    addM17FacadeQuad(
                        side: side, half: half, along: 0.0, y: y0 + floorH - 0.10,
                        width: half * 2.0 - 0.10, height: 0.065, offset: 0.012,
                        color: trim * 0.92, params: trimParams
                    )
                    // M26 grime streak / M26: vary wall material markers.
                    if (floor * 3 + side + style.rawValue) % 4 == 0 {
                        let streakAlong = (style == .artDeco ? half * 0.62 : half * 0.38) * ((floor + side) % 2 == 0 ? 1.0 : -1.0)
                        addM17FacadeQuad(
                            side: side, half: half, along: streakAlong, y: y0 + floorH * 0.40,
                            width: 0.24 + 0.08 * Float(floor % 3), height: floorH * 0.62, offset: 0.010,
                            color: tierWall * 0.72, params: wallParams
                        )
                    }
                    // Tier wall has no balcony on the rear/left side; keep the
                    // window grid flush and add a subtle cornice line.
                    if floor == starts[tier] && tier > 0 {
                        addBox(
                            center: SIMD3<Float>(0.0, y0 + 0.36, 0.0),
                            size: SIMD3<Float>(half * 2.0 + 0.12, 0.22, half * 2.0 + 0.12),
                            color: trim, params: trimParams
                        )
                    }
                }
            }
        }

        // Top cornice and crown.
        for side in 0..<4 {
            addM17FacadeQuad(
                side: side, half: halves[2], along: 0.0, y: height - 0.10,
                width: 11.7, height: 0.44, offset: 0.10, color: trim, params: trimParams
            )
            addM17FacadeQuad(
                side: side, half: halves[2], along: 0.0, y: height - 0.42,
                width: 8.6, height: 0.12, offset: 0.06, color: trim, params: trimParams
            )
        }
        addBox(center: SIMD3<Float>(0.0, height + 0.16, 0.0), size: SIMD3<Float>(11.7, 0.32, 11.7), color: trim, params: trimParams)
        if style == .artDeco {
            addBox(center: SIMD3<Float>(0.0, height + 0.62, 0.0), size: SIMD3<Float>(9.6, 0.60, 9.6), color: trim, params: trimParams)
            addBox(center: SIMD3<Float>(0.0, height + 1.02, 0.0), size: SIMD3<Float>(7.4, 0.18, 7.4), color: trim, params: trimParams)
            addBox(center: SIMD3<Float>(0.0, height + 1.46, 0.0), size: SIMD3<Float>(6.0, 0.70, 6.0), color: trim, params: trimParams)
            addBox(center: SIMD3<Float>(0.0, height + 2.16, 0.0), size: SIMD3<Float>(2.2, 0.72, 2.2), color: trim, params: trimParams)
            addBox(center: SIMD3<Float>(0.0, height + 2.86, 0.0), size: SIMD3<Float>(0.13, 1.20, 0.13), color: darkMetal, params: darkMetalParams)
        } else {
            addBox(center: SIMD3<Float>(0.0, height + 0.74, 0.0), size: SIMD3<Float>(8.8, 0.86, 8.8), color: trim, params: trimParams)
            addBox(center: SIMD3<Float>(0.0, height + 1.25, 0.0), size: SIMD3<Float>(6.4, 0.22, 6.4), color: trim, params: trimParams)
            addBox(center: SIMD3<Float>(0.0, height + 1.75, 0.0), size: SIMD3<Float>(4.8, 0.78, 4.8), color: trim, params: trimParams)
            addBox(center: SIMD3<Float>(0.0, height + 2.95, 0.0), size: SIMD3<Float>(0.13, 2.2, 0.13), color: darkMetal, params: darkMetalParams)
            for barY in [Float(height + 3.25), Float(height + 3.62)] {
                addBox(center: SIMD3<Float>(0.0, barY, 0.0), size: SIMD3<Float>(1.15, 0.06, 0.06), color: darkMetal, params: darkMetalParams)
            }
        }
        // Parapet cap ring on the top tier.
        let topHalf = halves[2]
        for side in 0..<4 {
            addBox(
                center: side < 2 ? SIMD3<Float>(0.0, height + 0.42, side == 0 ? topHalf - 0.16 : -(topHalf - 0.16))
                    : SIMD3<Float>(side == 2 ? topHalf - 0.16 : -(topHalf - 0.16), height + 0.42, 0.0),
                size: side < 2 ? SIMD3<Float>(topHalf * 2.0, 0.52, 0.30) : SIMD3<Float>(0.30, 0.52, topHalf * 2.0),
                color: trim, params: trimParams
            )
        }
        // Rooftop water tower on legs.
        let tankX: Float = style == .artDeco ? -2.9 : 2.8
        let tankZ: Float = style == .artDeco ? 2.6 : -2.4
        let tankBase = height + 1.30
        for lx in [tankX - 0.56, tankX + 0.56] {
            for lz in [tankZ - 0.56, tankZ + 0.56] {
                addBox(
                    center: SIMD3<Float>(lx, tankBase + 0.34, lz), size: SIMD3<Float>(0.09, 0.68, 0.09),
                    color: darkMetal, params: darkMetalParams
                )
            }
        }
        addYLoft([
            YLoftSection(y: tankBase + 0.66, cx: tankX, cz: tankZ, rx: 0.78, rz: 0.78, exponent: 1.0),
            YLoftSection(y: tankBase + 1.98, cx: tankX, cz: tankZ, rx: 0.88, rz: 0.88, exponent: 1.0),
            YLoftSection(y: tankBase + 2.26, cx: tankX, cz: tankZ, rx: 0.30, rz: 0.30, exponent: 1.0)
        ], ringCount: 14, color: SIMD3<Float>(0.31, 0.20, 0.14), params: SIMD4<Float>(0.06, 0.72, 0.0, 6.0))
        // Rooftop AC units on the terrace corners.
        addM17RoofACUnit(center: SIMD3<Float>(3.6, height + 0.78, 3.4), darkMetal: darkMetal, darkMetalParams: darkMetalParams)
        addM17RoofACUnit(center: SIMD3<Float>(-3.8, height + 0.78, -3.3), darkMetal: darkMetal, darkMetalParams: darkMetalParams)
        addM17RoofACUnit(center: SIMD3<Float>(3.9, height + 0.78, -3.4), darkMetal: darkMetal, darkMetalParams: darkMetalParams)

    }

    /// M26 distant skyline backdrop: layered silhouette blocks far across the
    /// bay, with sparse lit window strips at night. It stays in its own
    /// prototype so the stepped towers keep their exact tier profile and the
    /// skyline is drawn once per 3 x 3 chunk window.
    mutating func addM26DistantSkyline() {
        let skylineColor = SIMD3<Float>(0.115, 0.145, 0.195)
        let skylineParams = SIMD4<Float>(0.05, 0.74, 0.0, 6.0)
        let skylineWarm = SIMD3<Float>(0.235, 0.205, 0.195)
        let skylineCool = SIMD3<Float>(0.135, 0.195, 0.240)
        let skylineFar = SIMD3<Float>(0.170, 0.200, 0.250)
        // Low coastal land mass so the backdrop towers stand on a distant shore.
        let shoreColor = SIMD3<Float>(0.060, 0.092, 0.082)
        let shoreParams = SIMD4<Float>(0.0, 0.88, 0.0, 0.0)
        addBox(center: SIMD3<Float>(0, 0.75, -146), size: SIMD3<Float>(238, 1.5, 96), color: shoreColor, params: shoreParams)
        addBox(center: SIMD3<Float>(-70, 1.25, -150), size: SIMD3<Float>(78, 2.5, 62), color: shoreColor * 1.12, params: shoreParams)
        addBox(center: SIMD3<Float>(72, 1.35, -160), size: SIMD3<Float>(70, 2.7, 58), color: shoreColor * 1.08, params: shoreParams)
        // M27 varied skyline: fourteen towers across three depth rows with
        // different silhouettes (setbacks, slab, stepped crown, pyramid,
        // spire, twin fins), varied heights and widths, and different window
        // grids: ribbon windows, punched grid, vertical strips and sparse
        // lit panes in warm and cool tones.
        struct M27SkylineTower {
            let x: Float, z: Float, w: Float, h: Float, d: Float
            let shape: Int, tone: Int, grid: Int
        }
        let towers: [M27SkylineTower] = [
            M27SkylineTower(x: -92, z: -128, w: 13, h: 33, d: 12, shape: 0, tone: 0, grid: 0),
            M27SkylineTower(x: -74, z: -118, w: 15, h: 40, d: 13, shape: 2, tone: 1, grid: 1),
            M27SkylineTower(x: -55, z: -142, w: 18, h: 56, d: 14, shape: 1, tone: 0, grid: 2),
            M27SkylineTower(x: -34, z: -124, w: 12, h: 28, d: 11, shape: 3, tone: 2, grid: 0),
            M27SkylineTower(x: -16, z: -150, w: 19, h: 64, d: 15, shape: 4, tone: 0, grid: 1),
            M27SkylineTower(x: 4, z: -130, w: 13, h: 42, d: 12, shape: 2, tone: 1, grid: 3),
            M27SkylineTower(x: 22, z: -156, w: 21, h: 72, d: 16, shape: 5, tone: 0, grid: 2),
            M27SkylineTower(x: 44, z: -134, w: 14, h: 47, d: 12, shape: 0, tone: 2, grid: 1),
            M27SkylineTower(x: 62, z: -148, w: 17, h: 52, d: 14, shape: 1, tone: 1, grid: 0),
            M27SkylineTower(x: 82, z: -122, w: 15, h: 36, d: 12, shape: 3, tone: 0, grid: 2),
            M27SkylineTower(x: -46, z: -178, w: 21, h: 58, d: 16, shape: 6, tone: 2, grid: 1),
            M27SkylineTower(x: -6, z: -186, w: 24, h: 68, d: 17, shape: 7, tone: 1, grid: 2),
            M27SkylineTower(x: 38, z: -184, w: 23, h: 62, d: 16, shape: 8, tone: 0, grid: 3),
            M27SkylineTower(x: 78, z: -176, w: 19, h: 50, d: 15, shape: 4, tone: 2, grid: 1),
            // M28: six low and mid fillers sit between and behind the main
            // towers so the ridge reads as one varied skyline, not 14 spikes.
            M27SkylineTower(x: -108, z: -150, w: 14, h: 24, d: 12, shape: 9, tone: 2, grid: 1),
            M27SkylineTower(x: -86, z: -168, w: 16, h: 30, d: 13, shape: 0, tone: 1, grid: 0),
            M27SkylineTower(x: -28, z: -166, w: 17, h: 27, d: 13, shape: 10, tone: 0, grid: 2),
            M27SkylineTower(x: 14, z: -172, w: 16, h: 31, d: 13, shape: 2, tone: 2, grid: 1),
            M27SkylineTower(x: 62, z: -168, w: 18, h: 26, d: 14, shape: 9, tone: 1, grid: 3),
            M27SkylineTower(x: 104, z: -158, w: 15, h: 29, d: 12, shape: 3, tone: 0, grid: 0)
        ]
        for (index, t) in towers.enumerated() {
            let baseColor: SIMD3<Float>
            switch t.tone {
            case 0: baseColor = skylineColor
            case 1: baseColor = skylineWarm
            default: baseColor = skylineCool
            }
            let bodyColor = t.z < -165 ? mixColorM27(baseColor, skylineFar, 0.45) : baseColor
            let halfW = t.w * 0.5
            let halfD = t.d * 0.5
            // Main shaft; shape selects a different massing.
            switch t.shape {
            case 1, 7:
                // Wide base with two stepped shoulders and a mid tower.
                addBox(center: SIMD3<Float>(t.x, t.h * 0.30, t.z), size: SIMD3<Float>(t.w, t.h * 0.60, t.d), color: bodyColor, params: skylineParams)
                addBox(center: SIMD3<Float>(t.x, t.h * 0.72, t.z), size: SIMD3<Float>(t.w * 0.68, t.h * 0.32, t.d * 0.72), color: bodyColor * 1.05, params: skylineParams)
                addBox(center: SIMD3<Float>(t.x, t.h * 0.94, t.z), size: SIMD3<Float>(t.w * 0.40, t.h * 0.16, t.d * 0.46), color: bodyColor * 1.10, params: skylineParams)
            case 4, 8:
                // Podium with a slimmer tower and upper setback.
                addBox(center: SIMD3<Float>(t.x, t.h * 0.16, t.z), size: SIMD3<Float>(t.w * 1.12, t.h * 0.32, t.d * 1.10), color: bodyColor * 0.92, params: skylineParams)
                addBox(center: SIMD3<Float>(t.x, t.h * 0.55, t.z), size: SIMD3<Float>(t.w * 0.82, t.h * 0.58, t.d * 0.82), color: bodyColor, params: skylineParams)
                addBox(center: SIMD3<Float>(t.x, t.h * 0.89, t.z), size: SIMD3<Float>(t.w * 0.54, t.h * 0.18, t.d * 0.56), color: bodyColor * 1.08, params: skylineParams)
            case 6:
                // Twin fins on a shared base.
                addBox(center: SIMD3<Float>(t.x, t.h * 0.22, t.z), size: SIMD3<Float>(t.w, t.h * 0.44, t.d), color: bodyColor, params: skylineParams)
                for sx in [Float(-0.26), Float(0.26)] {
                    addBox(center: SIMD3<Float>(t.x + sx * t.w, t.h * 0.72, t.z), size: SIMD3<Float>(t.w * 0.34, t.h * 0.56, t.d * 0.72), color: bodyColor * 1.05, params: skylineParams)
                }
            default:
                addBox(center: SIMD3<Float>(t.x, t.h * 0.5, t.z), size: SIMD3<Float>(t.w, t.h, t.d), color: bodyColor, params: skylineParams)
            }
            // Crown / roof feature by shape.
            let topY = t.h
            switch t.shape {
            case 0:
                // Flat slab with a slim cornice and roof plant.
                addBox(center: SIMD3<Float>(t.x, topY + 0.45, t.z), size: SIMD3<Float>(t.w * 1.04, 0.90, t.d * 1.04), color: bodyColor * 1.12, params: skylineParams)
                addBox(center: SIMD3<Float>(t.x + t.w * 0.16, topY + 1.50, t.z + 1.2), size: SIMD3<Float>(t.w * 0.34, 1.60, t.d * 0.34), color: bodyColor * 0.90, params: skylineParams)
            case 1:
                // Stepped crown.
                addBox(center: SIMD3<Float>(t.x, topY + 1.20, t.z), size: SIMD3<Float>(t.w * 0.30, 2.40, t.d * 0.34), color: bodyColor * 1.10, params: skylineParams)
            case 2:
                // Pyramid roof and needle.
                addYLoft([
                    YLoftSection(y: topY, cx: t.x, cz: t.z, rx: halfW * 0.96, rz: halfD * 0.96, exponent: 0.75),
                    YLoftSection(y: topY + 2.6, cx: t.x, cz: t.z, rx: halfW * 0.56, rz: halfD * 0.56, exponent: 0.75),
                    YLoftSection(y: topY + 5.2, cx: t.x, cz: t.z, rx: 0.35, rz: 0.35, exponent: 0.9)
                ], ringCount: 8, color: bodyColor * 1.12, params: skylineParams)
                addBox(center: SIMD3<Float>(t.x, topY + 7.0, t.z), size: SIMD3<Float>(0.22, 3.8, 0.22), color: bodyColor * 0.85, params: skylineParams)
            case 3:
                // Water tank and antenna.
                addBox(center: SIMD3<Float>(t.x - t.w * 0.12, topY + 1.3, t.z), size: SIMD3<Float>(t.w * 0.42, 2.6, t.d * 0.42), color: bodyColor * 0.88, params: skylineParams)
                addBox(center: SIMD3<Float>(t.x + t.w * 0.24, topY + 2.2, t.z), size: SIMD3<Float>(0.16, 4.4, 0.16), color: bodyColor * 0.80, params: skylineParams)
            case 4:
                // Tall pointed spire.
                addBox(center: SIMD3<Float>(t.x, topY + 2.4, t.z), size: SIMD3<Float>(t.w * 0.34, 4.8, t.d * 0.34), color: bodyColor * 1.12, params: skylineParams)
                addBox(center: SIMD3<Float>(t.x, topY + 6.4, t.z), size: SIMD3<Float>(0.22, 3.8, 0.22), color: bodyColor * 0.82, params: skylineParams)
            case 5:
                // Tallest tower: tiered art-deco crown with a beacon mast.
                addBox(center: SIMD3<Float>(t.x, topY + 0.65, t.z), size: SIMD3<Float>(t.w * 1.05, 1.30, t.d * 1.05), color: bodyColor * 1.12, params: skylineParams)
                addBox(center: SIMD3<Float>(t.x, topY + 2.1, t.z), size: SIMD3<Float>(t.w * 0.62, 1.70, t.d * 0.62), color: bodyColor * 1.10, params: skylineParams)
                addBox(center: SIMD3<Float>(t.x, topY + 4.0, t.z), size: SIMD3<Float>(t.w * 0.32, 2.20, t.d * 0.32), color: bodyColor * 1.08, params: skylineParams)
                addBox(center: SIMD3<Float>(t.x, topY + 6.9, t.z), size: SIMD3<Float>(0.24, 4.0, 0.24), color: bodyColor * 0.82, params: skylineParams)
            case 6:
                // Twin fins joined by a dark bridge.
                addBox(center: SIMD3<Float>(t.x, topY * 0.78, t.z), size: SIMD3<Float>(t.w * 0.26, t.h * 0.22, t.d * 0.52), color: bodyColor * 0.84, params: skylineParams)
            case 7:
                // Stepped ziggurat with a small dome-ish cap.
                addEllipsoid(center: SIMD3<Float>(t.x, t.h * 1.02, t.z), radii: SIMD3<Float>(t.w * 0.22, t.h * 0.05, t.d * 0.22), rings: 6, sectors: 12, color: bodyColor * 1.14, params: skylineParams)
            case 9:
                // Low filler with a rooftop sign frame.
                addBox(center: SIMD3<Float>(t.x, topY + 0.35, t.z), size: SIMD3<Float>(t.w * 1.03, 0.70, t.d * 1.03), color: bodyColor * 1.10, params: skylineParams)
                addBox(center: SIMD3<Float>(t.x, topY + 1.75, t.z + t.d * 0.30), size: SIMD3<Float>(t.w * 0.62, 1.50, 0.28), color: bodyColor * 0.86, params: skylineParams)
                for sx in [Float(-0.24), Float(0.24)] {
                    addBox(center: SIMD3<Float>(t.x + sx * t.w, topY + 1.05, t.z + t.d * 0.30), size: SIMD3<Float>(0.20, 1.30, 0.20), color: bodyColor * 0.82, params: skylineParams)
                }
            case 10:
                // Rounded low crown with a small lantern.
                addBox(center: SIMD3<Float>(t.x, topY + 0.40, t.z), size: SIMD3<Float>(t.w * 1.02, 0.80, t.d * 1.02), color: bodyColor * 1.10, params: skylineParams)
                addEllipsoid(center: SIMD3<Float>(t.x, topY + 0.85, t.z), radii: SIMD3<Float>(t.w * 0.34, 1.15, t.d * 0.34), rings: 5, sectors: 10, color: bodyColor * 1.14, params: skylineParams)
                addBox(center: SIMD3<Float>(t.x, topY + 2.25, t.z), size: SIMD3<Float>(0.18, 1.60, 0.18), color: bodyColor * 0.84, params: skylineParams)
            default:
                addBox(center: SIMD3<Float>(t.x, topY + 0.8, t.z), size: SIMD3<Float>(t.w * 0.66, 1.6, t.d * 0.66), color: bodyColor * 1.10, params: skylineParams)
            }
            // Window grids on the +Z face facing the city.
            let faceZ = t.z + halfD + 0.06
            let shaftW: Float
            let shaftTop: Float
            switch t.shape {
            case 4, 8: shaftW = t.w * 0.80; shaftTop = t.h * 0.80
            case 6: shaftW = t.w * 0.94; shaftTop = t.h * 0.90
            case 1, 7: shaftW = t.w * 0.64; shaftTop = t.h * 0.86
            default: shaftW = t.w * 0.84; shaftTop = t.h - 0.4
            }
            let rows = max(3, Int(shaftTop / 4.4))
            for row in 0..<rows {
                let wy = 3.2 + Float(row) * 4.1
                if wy > shaftTop { continue }
                let code = (row * 7 + index * 5 + t.grid * 3) % 13
                let lit = code == 3 || (t.grid == 1 && code == 9) || (t.h > 50 && code == 11)
                let litColor: SIMD3<Float> = (row + index) % 3 == 0
                    ? SIMD3<Float>(0.56, 0.68, 0.84)
                    : SIMD3<Float>(0.78, 0.62, 0.42)
                let winColor = lit ? litColor : SIMD3<Float>(0.030, 0.046, 0.066)
                let winParams = lit
                    ? SIMD4<Float>(0.0, 0.42, 0.30 + 0.06 * Float((row + index) % 2), 8.0)
                    : SIMD4<Float>(0.35, 0.22, 0.0, 8.0)
                switch t.grid {
                case 0:
                    // M36: individual framed windows with mullion gaps, never
                    // long lit ribbons, with varied per-pane light and a
                    // calmer emission level.
                    for col in 0..<4 {
                        let key = row * 4 + col + index
                        if key % 5 == 0 { continue }
                        let paneLit = ((key * 7 + t.grid) % 5) < 2
                        let paneColor = paneLit ? litColor : SIMD3<Float>(0.030, 0.046, 0.066)
                        let paneParams = paneLit
                            ? SIMD4<Float>(0.0, 0.42, 0.20 + 0.04 * Float(key % 2), 8.0)
                            : SIMD4<Float>(0.35, 0.22, 0.0, 8.0)
                        let wx = t.x + (Float(col) - 1.5) * shaftW * 0.235
                        addBox(center: SIMD3<Float>(wx, wy, faceZ), size: SIMD3<Float>(shaftW * 0.185, 0.72, 0.05), color: paneColor, params: paneParams)
                    }
                case 1:
                    // Punched grid: three square-ish windows per floor.
                    for col in 0..<3 {
                        if (row * 3 + col + index) % 4 == 0 { continue }
                        let wx = t.x + (Float(col) - 1.0) * shaftW * 0.31
                        addBox(center: SIMD3<Float>(wx, wy, faceZ), size: SIMD3<Float>(shaftW * 0.18, 0.95, 0.05), color: winColor, params: winParams)
                    }
                case 2:
                    // Vertical strips: continuous narrow piers with gaps.
                    for col in 0..<4 {
                        if (index + col) % 3 == 0 { continue }
                        let wx = t.x + (Float(col) - 1.5) * shaftW * 0.24
                        addBox(center: SIMD3<Float>(wx, wy + 1.0, faceZ), size: SIMD3<Float>(0.46, 2.2, 0.05), color: winColor, params: winParams)
                    }
                default:
                    // Sparse lit panes on a dark wall: small scattered windows.
                    for col in 0..<3 {
                        if (row * 5 + col * 3 + index) % 3 == 0 { continue }
                        let wx = t.x + (Float(col) - 1.0) * shaftW * 0.32
                        addBox(center: SIMD3<Float>(wx, wy, faceZ), size: SIMD3<Float>(shaftW * 0.17, 0.80, 0.05), color: winColor, params: winParams)
                    }
                }
            }
            // M36: floor bands and a centre pilaster articulate the slab.
            for row in 0..<rows {
                let bandY = 3.2 + Float(row) * 4.1 - 2.05
                if bandY > 1.2 && bandY < shaftTop {
                    addBox(
                        center: SIMD3<Float>(t.x, bandY, faceZ + 0.045),
                        size: SIMD3<Float>(shaftW * 0.98, 0.16, 0.10),
                        color: bodyColor * 0.86, params: skylineParams
                    )
                }
            }
            addBox(
                center: SIMD3<Float>(t.x, shaftTop * 0.50, faceZ + 0.055),
                size: SIMD3<Float>(0.40, shaftTop * 0.92, 0.13),
                color: bodyColor * 1.08, params: skylineParams
            )
            // Vertical corner piers or fin highlights.
            for sx in [Float(-0.5), Float(0.5)] {
                addBox(center: SIMD3<Float>(t.x + sx * shaftW, shaftTop * 0.52, faceZ - 0.03), size: SIMD3<Float>(0.46, shaftTop * 0.94, 0.16), color: bodyColor * 1.12, params: skylineParams)
            }
            // Rooftop antenna light / red beacon mast on tall towers.
            if t.h > 48 {
                addEllipsoid(center: SIMD3<Float>(t.x, t.h + (t.shape == 5 ? 8.9 : 6.6), t.z), radii: SIMD3<Float>(0.44, 0.44, 0.44), rings: 5, sectors: 8, color: SIMD3<Float>(1.0, 0.20, 0.14), params: SIMD4<Float>(0.0, 0.2, 1.5, 17.0))
            }
        }
    }

    private func mixColorM27(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ t: Float) -> SIMD3<Float> {
        let k = min(max(t, 0.0), 1.0)
        return a * (1.0 - k) + b * k
    }

    // MARK: - M5 street props

    mutating func addBench() {
        let wood = SIMD3<Float>(0.43, 0.26, 0.13)
        let woodDark = SIMD3<Float>(0.30, 0.17, 0.08)
        let woodParams = SIMD4<Float>(0.0, 0.72, 0.0, 0.0)
        let iron = SIMD3<Float>(0.055, 0.060, 0.065)
        let ironParams = SIMD4<Float>(0.72, 0.42, 0.0, 0.0)
        for sx in [Float(-0.86), Float(0.86)] {
            addRoundedBox(center: SIMD3<Float>(sx, 0.24, 0.0), size: SIMD3<Float>(0.09, 0.48, 0.58), roundness: 0.42, color: iron, params: ironParams)
            addRoundedBox(center: SIMD3<Float>(sx, 0.68, -0.26), size: SIMD3<Float>(0.09, 0.62, 0.09), roundness: 0.42, color: iron, params: ironParams)
            addRoundedBox(center: SIMD3<Float>(sx, 0.67, 0.05), size: SIMD3<Float>(0.09, 0.06, 0.62), roundness: 0.55, color: iron, params: ironParams)
        }
        for i in 0..<4 {
            let z = -0.21 + Float(i) * 0.145
            addRoundedBox(center: SIMD3<Float>(0, 0.48, z), size: SIMD3<Float>(1.94, 0.055, 0.12), roundness: 0.5, color: i % 2 == 0 ? wood : woodDark, params: woodParams)
        }
        for i in 0..<4 {
            let y = 0.62 + Float(i) * 0.105
            addRoundedBox(center: SIMD3<Float>(0, y, -0.305 - Float(i) * 0.012), size: SIMD3<Float>(1.94, 0.085, 0.055), roundness: 0.5, color: i % 2 == 0 ? wood : woodDark, params: woodParams)
        }
    }

    mutating func addBin() {
        // M26: weathered green metal with vertical ribs, horizontal bands and
        // a darker worn base instead of a smooth painted cylinder.
        let body = SIMD3<Float>(0.070, 0.165, 0.115)
        let bodyParams = SIMD4<Float>(0.48, 0.56, 0.0, 0.0)
        let trim = SIMD3<Float>(0.36, 0.38, 0.40)
        let trimParams = SIMD4<Float>(0.78, 0.38, 0.0, 0.0)
        addYLoft([
            YLoftSection(y: 0.0, cx: 0, cz: 0, rx: 0.30, rz: 0.30, exponent: 1.0),
            YLoftSection(y: 0.06, cx: 0, cz: 0, rx: 0.27, rz: 0.27, exponent: 1.0),
            YLoftSection(y: 0.70, cx: 0, cz: 0, rx: 0.26, rz: 0.26, exponent: 1.0),
            YLoftSection(y: 0.76, cx: 0, cz: 0, rx: 0.285, rz: 0.285, exponent: 1.0)
        ], ringCount: 16, color: body, params: bodyParams)
        addYLoft([
            YLoftSection(y: 0.76, cx: 0, cz: 0, rx: 0.295, rz: 0.295, exponent: 1.0),
            YLoftSection(y: 0.82, cx: 0, cz: 0, rx: 0.295, rz: 0.295, exponent: 1.0)
        ], ringCount: 16, color: trim, params: trimParams)
        addYLoft([
            YLoftSection(y: 0.82, cx: 0, cz: 0, rx: 0.29, rz: 0.29, exponent: 1.0),
            YLoftSection(y: 0.92, cx: 0, cz: 0, rx: 0.25, rz: 0.25, exponent: 1.0),
            YLoftSection(y: 0.99, cx: 0, cz: 0, rx: 0.10, rz: 0.10, exponent: 1.0)
        ], ringCount: 16, color: body * 1.15, params: bodyParams)
        addRoundedBox(center: SIMD3<Float>(0, 0.94, 0.20), size: SIMD3<Float>(0.44, 0.10, 0.10), roundness: 0.6, color: SIMD3<Float>(0.015, 0.015, 0.02), params: SIMD4<Float>(0.1, 0.8, 0.0, 0.0))
        // M26 vertical ribs and horizontal bands.
        for k in 0..<10 {
            let a = Float(k) * (2.0 * Float.pi / 10.0)
            let n = SIMD3<Float>(cosf(a), 0.0, sinf(a))
            addRoundedBox(
                center: SIMD3<Float>(n.x * 0.262, 0.40, n.z * 0.262),
                size: SIMD3<Float>(0.045, 0.56, 0.045), roundness: 0.5,
                color: body * 1.18, params: bodyParams
            )
        }
        for bandY in [Float(0.20), Float(0.58)] {
            addYLoft([
                YLoftSection(y: bandY - 0.025, cx: 0, cz: 0, rx: 0.272, rz: 0.272, exponent: 1.0),
                YLoftSection(y: bandY + 0.025, cx: 0, cz: 0, rx: 0.272, rz: 0.272, exponent: 1.0)
            ], ringCount: 16, color: trim * 0.86, params: trimParams)
        }
        // Worn metal patch near the base.
        addRoundedBox(
            center: SIMD3<Float>(0.0, 0.10, 0.255), size: SIMD3<Float>(0.20, 0.10, 0.03), roundness: 0.5,
            color: SIMD3<Float>(0.16, 0.13, 0.10), params: SIMD4<Float>(0.30, 0.72, 0.0, 0.0)
        )
    }

    mutating func addHydrant() {
        // M26: matte cast iron with a rougher red paint, worn patches and
        // flange bolts instead of glossy plastic.
        let red = SIMD3<Float>(0.52, 0.105, 0.085)
        let redParams = SIMD4<Float>(0.22, 0.64, 0.0, 0.0)
        let cap = SIMD3<Float>(0.52, 0.43, 0.20)
        let capParams = SIMD4<Float>(0.62, 0.46, 0.0, 0.0)
        let iron = SIMD3<Float>(0.12, 0.12, 0.13)
        let ironParams = SIMD4<Float>(0.55, 0.58, 0.0, 0.0)
        addYLoft([
            YLoftSection(y: 0.0, cx: 0, cz: 0, rx: 0.19, rz: 0.19, exponent: 0.8),
            YLoftSection(y: 0.07, cx: 0, cz: 0, rx: 0.19, rz: 0.19, exponent: 0.8),
            YLoftSection(y: 0.12, cx: 0, cz: 0, rx: 0.13, rz: 0.13, exponent: 0.9),
            YLoftSection(y: 0.55, cx: 0, cz: 0, rx: 0.115, rz: 0.115, exponent: 0.9),
            YLoftSection(y: 0.61, cx: 0, cz: 0, rx: 0.135, rz: 0.135, exponent: 0.9)
        ], ringCount: 14, color: red, params: redParams)
        addEllipsoid(center: SIMD3<Float>(0, 0.63, 0), radii: SIMD3<Float>(0.125, 0.10, 0.125), rings: 5, sectors: 12, color: red, params: redParams)
        addYLoft([
            YLoftSection(y: 0.70, cx: 0, cz: 0, rx: 0.055, rz: 0.055, exponent: 0.8),
            YLoftSection(y: 0.78, cx: 0, cz: 0, rx: 0.075, rz: 0.075, exponent: 0.8)
        ], ringCount: 6, color: cap, params: capParams)
        for sx in [Float(-1.0), Float(1.0)] {
            addEllipsoid(center: SIMD3<Float>(sx * 0.16, 0.40, 0), radii: SIMD3<Float>(0.085, 0.07, 0.095), rings: 5, sectors: 10, color: red, params: redParams)
            addEllipsoid(center: SIMD3<Float>(sx * 0.22, 0.40, 0), radii: SIMD3<Float>(0.035, 0.075, 0.075), rings: 5, sectors: 10, color: cap, params: capParams)
        }
        addEllipsoid(center: SIMD3<Float>(0, 0.40, 0.155), radii: SIMD3<Float>(0.095, 0.085, 0.055), rings: 5, sectors: 10, color: cap, params: capParams)
        // M26 flange bolts around the top collar.
        for k in 0..<6 {
            let a = Float(k) * (2.0 * Float.pi / 6.0) + 0.3
            addEllipsoid(
                center: SIMD3<Float>(cosf(a) * 0.135, 0.585, sinf(a) * 0.135),
                radii: SIMD3<Float>(0.022, 0.022, 0.022), rings: 4, sectors: 6,
                color: iron, params: ironParams
            )
        }
        // Paint wear patches on the barrel and bonnet.
        addEllipsoid(center: SIMD3<Float>(0.045, 0.30, 0.108), radii: SIMD3<Float>(0.040, 0.060, 0.020), rings: 4, sectors: 8, color: SIMD3<Float>(0.30, 0.16, 0.12), params: SIMD4<Float>(0.30, 0.78, 0.0, 0.0))
        addEllipsoid(center: SIMD3<Float>(-0.055, 0.50, 0.098), radii: SIMD3<Float>(0.030, 0.040, 0.018), rings: 4, sectors: 8, color: SIMD3<Float>(0.34, 0.20, 0.14), params: SIMD4<Float>(0.30, 0.78, 0.0, 0.0))
        addEllipsoid(center: SIMD3<Float>(0.0, 0.665, 0.085), radii: SIMD3<Float>(0.050, 0.030, 0.020), rings: 4, sectors: 8, color: SIMD3<Float>(0.36, 0.22, 0.15), params: SIMD4<Float>(0.30, 0.78, 0.0, 0.0))
    }

    mutating func addTrafficLight() {
        let metal = SIMD3<Float>(0.055, 0.065, 0.065)
        let metalParams = SIMD4<Float>(0.72, 0.38, 0.0, 0.0)
        let housing = SIMD3<Float>(0.11, 0.085, 0.035)
        let housingParams = SIMD4<Float>(0.25, 0.58, 0.0, 0.0)
        let concrete = SIMD3<Float>(0.34, 0.33, 0.31)
        let concreteParams = SIMD4<Float>(0.02, 0.70, 0.0, 7.0)
        addYLoft([
            YLoftSection(y: 0.0, cx: 0, cz: 0, rx: 0.24, rz: 0.24, exponent: 1.0),
            YLoftSection(y: 0.20, cx: 0, cz: 0, rx: 0.22, rz: 0.22, exponent: 1.0),
            YLoftSection(y: 0.28, cx: 0, cz: 0, rx: 0.13, rz: 0.13, exponent: 1.0)
        ], ringCount: 12, color: concrete, params: concreteParams)
        addYLoft([
            YLoftSection(y: 0.24, cx: 0, cz: 0, rx: 0.10, rz: 0.10, exponent: 1.0),
            YLoftSection(y: 4.55, cx: 0, cz: 0, rx: 0.075, rz: 0.075, exponent: 1.0),
            YLoftSection(y: 4.72, cx: 0, cz: 0, rx: 0.10, rz: 0.10, exponent: 1.0)
        ], ringCount: 10, color: metal, params: metalParams)
        // Mast arm along +Z and signal head.
        addZLoft([
            ZLoftSection(z: 0.0, cx: 0, cy: 4.30, rx: 0.07, ry: 0.07, exponent: 1.0),
            ZLoftSection(z: 2.55, cx: 0, cy: 4.30, rx: 0.06, ry: 0.06, exponent: 1.0)
        ], ringCount: 10, color: metal, params: metalParams)
        addRoundedBox(center: SIMD3<Float>(0, 3.78, 2.05), size: SIMD3<Float>(0.44, 1.20, 0.30), roundness: 0.4, color: housing, params: housingParams)
        addBox(center: SIMD3<Float>(0, 3.78, 2.19), size: SIMD3<Float>(0.62, 1.36, 0.045), color: SIMD3<Float>(0.025, 0.028, 0.03), params: SIMD4<Float>(0.2, 0.7, 0.0, 0.0))
        let lensColors: [(Float, SIMD3<Float>, Float)] = [
            (4.15, SIMD3<Float>(1.00, 0.08, 0.04), 7.0),
            (3.78, SIMD3<Float>(1.00, 0.62, 0.08), 0.25),
            (3.41, SIMD3<Float>(0.12, 0.95, 0.36), 0.25)
        ]
        for lens in lensColors {
            addZLoft([
                ZLoftSection(z: 2.20, cx: 0, cy: lens.0, rx: 0.135, ry: 0.135, exponent: 1.0),
                ZLoftSection(z: 2.26, cx: 0, cy: lens.0, rx: 0.135, ry: 0.135, exponent: 1.0),
                ZLoftSection(z: 2.29, cx: 0, cy: lens.0, rx: 0.095, ry: 0.095, exponent: 1.0)
            ], ringCount: 14, color: lens.1, params: SIMD4<Float>(0.1, 0.2, lens.2, 0.0))
            addBox(center: SIMD3<Float>(0, lens.0 + 0.155, 2.34), size: SIMD3<Float>(0.34, 0.045, 0.16), color: housing, params: housingParams)
        }
        // Pedestrian signal box on the pole.
        addRoundedBox(center: SIMD3<Float>(0, 2.38, 0.13), size: SIMD3<Float>(0.36, 0.42, 0.18), roundness: 0.4, color: housing, params: housingParams)
        addBox(center: SIMD3<Float>(0, 2.38, 0.225), size: SIMD3<Float>(0.26, 0.32, 0.03), color: SIMD3<Float>(1.0, 0.34, 0.08), params: SIMD4<Float>(0.0, 0.3, 2.6, 0.0))
    }

    mutating func addBusStop() {
        let metal = SIMD3<Float>(0.07, 0.08, 0.09)
        let metalParams = SIMD4<Float>(0.72, 0.36, 0.0, 0.0)
        let glass = SIMD3<Float>(0.10, 0.20, 0.24)
        let glassParams = SIMD4<Float>(0.60, 0.07, 0.0, 8.0)
        let wood = SIMD3<Float>(0.42, 0.26, 0.13)
        let woodParams = SIMD4<Float>(0.0, 0.72, 0.0, 0.0)
        // Four posts and roof.
        for px in [Float(-2.15), Float(2.15)] {
            for pz in [Float(-0.72), Float(0.72)] {
                addRoundedBox(center: SIMD3<Float>(px, 1.28, pz), size: SIMD3<Float>(0.09, 2.56, 0.09), roundness: 0.5, color: metal, params: metalParams)
            }
        }
        addRoundedBox(center: SIMD3<Float>(0, 2.63, 0.0), size: SIMD3<Float>(4.9, 0.16, 1.95), roundness: 0.35, color: metal, params: metalParams)
        addBox(center: SIMD3<Float>(0, 2.72, 0.0), size: SIMD3<Float>(4.1, 0.05, 1.2), color: SIMD3<Float>(0.09, 0.11, 0.12), params: metalParams)
        // Warm ceiling strip.
        addBox(center: SIMD3<Float>(0, 2.53, 0.0), size: SIMD3<Float>(2.9, 0.045, 0.16), color: SIMD3<Float>(1.0, 0.74, 0.42), params: SIMD4<Float>(0.0, 0.3, 4.5, 0.0))
        // Back glass panels.
        for i in 0..<3 {
            addRoundedBox(center: SIMD3<Float>(-1.42 + Float(i) * 1.42, 1.36, -0.74), size: SIMD3<Float>(1.28, 1.92, 0.04), roundness: 0.25, color: glass, params: glassParams)
        }
        addBox(center: SIMD3<Float>(0, 2.34, -0.74), size: SIMD3<Float>(4.3, 0.07, 0.08), color: metal, params: metalParams)
        // Illuminated advert panel on the right side.
        addRoundedBox(center: SIMD3<Float>(2.19, 1.42, 0.0), size: SIMD3<Float>(0.10, 1.95, 1.25), roundness: 0.3, color: SIMD3<Float>(0.03, 0.05, 0.07), params: metalParams)
        addBox(center: SIMD3<Float>(2.25, 1.54, 0.0), size: SIMD3<Float>(0.025, 1.30, 0.96), color: SIMD3<Float>(0.10, 0.82, 0.92), params: SIMD4<Float>(0.0, 0.28, 2.2, 0.0))
        addBox(center: SIMD3<Float>(2.266, 2.02, 0.0), size: SIMD3<Float>(0.02, 0.20, 0.78), color: SIMD3<Float>(1.0, 0.36, 0.60), params: SIMD4<Float>(0.0, 0.28, 2.4, 0.0))
        // Bench slats inside the shelter.
        for i in 0..<4 {
            addRoundedBox(center: SIMD3<Float>(0, 0.47, -0.42 + Float(i) * 0.13), size: SIMD3<Float>(3.3, 0.055, 0.105), roundness: 0.5, color: i % 2 == 0 ? wood : wood * 0.82, params: woodParams)
        }
        for sx in [Float(-1.25), Float(1.25)] {
            addBox(center: SIMD3<Float>(sx, 0.25, -0.24), size: SIMD3<Float>(0.07, 0.42, 0.46), color: metal, params: metalParams)
        }
        // Route sign pole with small lit board.
        addYLoft([
            YLoftSection(y: 0.0, cx: 2.62, cz: 0.85, rx: 0.075, rz: 0.075, exponent: 1.0),
            YLoftSection(y: 0.12, cx: 2.62, cz: 0.85, rx: 0.075, rz: 0.075, exponent: 1.0),
            YLoftSection(y: 3.10, cx: 2.62, cz: 0.85, rx: 0.05, rz: 0.05, exponent: 1.0)
        ], ringCount: 10, color: metal, params: metalParams)
        addRoundedBox(center: SIMD3<Float>(2.62, 2.74, 0.85), size: SIMD3<Float>(0.72, 0.62, 0.09), roundness: 0.35, color: SIMD3<Float>(0.08, 0.26, 0.50), params: SIMD4<Float>(0.15, 0.4, 0.35, 0.0))
        addBox(center: SIMD3<Float>(2.62, 2.80, 0.90), size: SIMD3<Float>(0.48, 0.10, 0.02), color: SIMD3<Float>(0.92, 0.94, 0.96), params: SIMD4<Float>(0.0, 0.45, 0.25, 0.0))
        addBox(center: SIMD3<Float>(2.62, 2.62, 0.90), size: SIMD3<Float>(0.32, 0.08, 0.02), color: SIMD3<Float>(0.92, 0.94, 0.96), params: SIMD4<Float>(0.0, 0.45, 0.25, 0.0))
    }

    mutating func addRoadSign() {
        let metal = SIMD3<Float>(0.42, 0.44, 0.46)
        let metalParams = SIMD4<Float>(0.80, 0.32, 0.0, 0.0)
        addYLoft([
            YLoftSection(y: 0.0, cx: 0, cz: 0, rx: 0.045, rz: 0.045, exponent: 1.0),
            YLoftSection(y: 2.95, cx: 0, cz: 0, rx: 0.04, rz: 0.04, exponent: 1.0)
        ], ringCount: 8, color: metal, params: metalParams)
        // Green direction board with white border and arrow bars.
        addRoundedBox(center: SIMD3<Float>(0, 2.64, 0.04), size: SIMD3<Float>(1.22, 0.46, 0.05), roundness: 0.3, color: SIMD3<Float>(0.05, 0.30, 0.22), params: metalParams)
        let white = SIMD3<Float>(0.90, 0.90, 0.86)
        let whiteParams = SIMD4<Float>(0.10, 0.45, 0.0, 0.0)
        for borderY in [Float(2.64 + 0.19), Float(2.64 - 0.19)] {
            addBox(center: SIMD3<Float>(0, borderY, 0.072), size: SIMD3<Float>(1.10, 0.035, 0.018), color: white, params: whiteParams)
        }
        addBox(center: SIMD3<Float>(-0.12, 2.66, 0.074), size: SIMD3<Float>(0.62, 0.07, 0.016), color: white, params: whiteParams)
        addBox(center: SIMD3<Float>(0.22, 2.72, 0.074), size: SIMD3<Float>(0.09, 0.20, 0.016), color: white, params: whiteParams)
        addBox(center: SIMD3<Float>(0.15, 2.62, 0.074), size: SIMD3<Float>(0.22, 0.07, 0.016), color: white, params: whiteParams)
        // Round speed limit sign below.
        addZLoft([
            ZLoftSection(z: 0.045, cx: 0, cy: 2.08, rx: 0.30, ry: 0.30, exponent: 1.0),
            ZLoftSection(z: 0.085, cx: 0, cy: 2.08, rx: 0.30, ry: 0.30, exponent: 1.0)
        ], ringCount: 20, color: SIMD3<Float>(0.70, 0.08, 0.06), params: metalParams)
        addZLoft([
            ZLoftSection(z: 0.086, cx: 0, cy: 2.08, rx: 0.225, ry: 0.225, exponent: 1.0),
            ZLoftSection(z: 0.105, cx: 0, cy: 2.08, rx: 0.225, ry: 0.225, exponent: 1.0)
        ], ringCount: 20, color: white, params: whiteParams)
        let ink = SIMD3<Float>(0.04, 0.045, 0.05)
        let inkParams = SIMD4<Float>(0.05, 0.6, 0.0, 0.0)
        addBox(center: SIMD3<Float>(-0.085, 2.08, 0.112), size: SIMD3<Float>(0.075, 0.18, 0.016), color: ink, params: inkParams)
        addBox(center: SIMD3<Float>(-0.085, 2.15, 0.112), size: SIMD3<Float>(0.15, 0.045, 0.016), color: ink, params: inkParams)
        addBox(center: SIMD3<Float>(0.03, 2.08, 0.112), size: SIMD3<Float>(0.07, 0.18, 0.016), color: ink, params: inkParams)
        addBox(center: SIMD3<Float>(0.11, 2.08, 0.112), size: SIMD3<Float>(0.07, 0.18, 0.016), color: ink, params: inkParams)
        // Small blue street-name plate near the base.
        addRoundedBox(center: SIMD3<Float>(0, 1.56, 0.04), size: SIMD3<Float>(0.78, 0.20, 0.045), roundness: 0.3, color: SIMD3<Float>(0.06, 0.20, 0.44), params: metalParams)
        addBox(center: SIMD3<Float>(0, 1.56, 0.067), size: SIMD3<Float>(0.62, 0.045, 0.014), color: white, params: whiteParams)
    }

    mutating func addFireEscape() {
        let iron = SIMD3<Float>(0.045, 0.050, 0.055)
        let ironParams = SIMD4<Float>(0.62, 0.48, 0.0, 6.0)
        let levels: [Float] = [0.12, 3.32]
        for (index, y0) in levels.enumerated() {
            addBox(center: SIMD3<Float>(0, y0, 0.58), size: SIMD3<Float>(2.70, 0.075, 1.12), color: iron, params: ironParams)
            // Grating slats.
            for i in 0..<7 {
                addBox(center: SIMD3<Float>(-1.14 + Float(i) * 0.38, y0 + 0.055, 0.58), size: SIMD3<Float>(0.05, 0.018, 1.02), color: iron * 1.25, params: ironParams)
            }
            // Railings: front, sides and slim posts.
            addBox(center: SIMD3<Float>(0, y0 + 1.06, 1.14), size: SIMD3<Float>(2.78, 0.06, 0.06), color: iron, params: ironParams)
            addBox(center: SIMD3<Float>(0, y0 + 0.60, 1.14), size: SIMD3<Float>(2.78, 0.04, 0.04), color: iron, params: ironParams)
            for sx in [Float(-1.36), Float(1.36)] {
                addBox(center: SIMD3<Float>(sx, y0 + 1.06, 0.58), size: SIMD3<Float>(0.06, 0.06, 1.14), color: iron, params: ironParams)
                addBox(center: SIMD3<Float>(sx, y0 + 0.58, 1.14), size: SIMD3<Float>(0.06, 1.04, 0.06), color: iron, params: ironParams)
                addBox(center: SIMD3<Float>(sx, y0 + 0.58, 0.08), size: SIMD3<Float>(0.06, 1.04, 0.06), color: iron, params: ironParams)
            }
            for px in [Float(-0.68), Float(0.0), Float(0.68)] {
                addBox(center: SIMD3<Float>(px, y0 + 0.56, 1.14), size: SIMD3<Float>(0.045, 0.96, 0.045), color: iron, params: ironParams)
            }
            // Wall brackets.
            for bx in [Float(-0.95), Float(0.95)] {
                addBox(center: SIMD3<Float>(bx, y0 - 0.18, 0.24), size: SIMD3<Float>(0.07, 0.07, 0.50), color: iron, params: ironParams)
                addBox(center: SIMD3<Float>(bx, y0 - 0.30, 0.02), size: SIMD3<Float>(0.10, 0.40, 0.06), color: iron, params: ironParams)
            }
            // Ladder to the next level (top level has a short access ladder).
            let ladderZ: Float = 0.42
            let ladderX: Float = 0.76
            let ladderBottom = y0 + 0.12
            let ladderTop: Float = index == 0 ? 3.48 : (y0 + 0.45)
            let midY = (ladderBottom + ladderTop) * 0.5
            for sx in [Float(-0.27), Float(0.27)] {
                addBox(center: SIMD3<Float>(ladderX + sx, midY, ladderZ), size: SIMD3<Float>(0.055, ladderTop - ladderBottom, 0.055), color: iron, params: ironParams)
            }
            let rungCount = index == 0 ? 10 : 2
            for r in 0..<rungCount {
                let t = (Float(r) + 0.5) / Float(rungCount)
                let ry = ladderBottom + (ladderTop - ladderBottom) * t
                addBox(center: SIMD3<Float>(ladderX, ry, ladderZ + 0.02), size: SIMD3<Float>(0.52, 0.042, 0.055), color: iron, params: ironParams)
            }
        }
    }

    /// M25 soft radial light pool: one quad with flag 25. The fragment shader
    /// applies the radial falloff and discards it in daylight, so there is no
    /// visible disc or ring geometry by day.
    mutating func addNeonPool(color: SIMD3<Float>) {
        addM25PoolQuad(
            center: SIMD3<Float>(0.0, 0.0, 0.0),
            radius: 1.0,
            color: color,
            strength: M26MaterialRules.poolStrength
        )
    }

    // MARK: - Ray-tracing reflection proxy

    mutating func buildCityReflectionProxy() {
        addFlatQuad(
            x0: -600.0, x1: 600.0, zNear: 600.0, zFar: -552.0, y: 0.0,
            color: SIMD3<Float>(0.045, 0.048, 0.055),
            params: SIMD4<Float>(0.0, 0.5, 0.0, 0.0)
        )
        addFlatQuad(
            x0: -700.0, x1: 700.0, zNear: -552.0, zFar: -1200.0, y: -0.06,
            color: SIMD3<Float>(0.012, 0.045, 0.08),
            params: SIMD4<Float>(0.0, 0.1, 0.0, 2.0)
        )
        addFlatQuad(
            x0: -600.0, x1: 600.0, zNear: -486.0, zFar: -552.0, y: 0.05,
            color: SIMD3<Float>(0.50, 0.40, 0.26),
            params: SIMD4<Float>(0.0, 0.9, 0.0, 0.0)
        )
        // M19: key storefront shells and signs on the promenade so ray-traced
        // glass and car reflections hit the shops instead of empty space.
        for shop in ShopCatalog.all {
            let shopHeight: Float = 3.6
            addBox(
                center: SIMD3<Float>(shop.center.x, shop.center.y + shopHeight * 0.5, shop.center.z),
                size: SIMD3<Float>(shop.width, shopHeight, 2.6),
                color: SIMD3<Float>(0.55, 0.48, 0.40),
                params: SIMD4<Float>(0.05, 0.55, 0.0, 0.0)
            )
            let shopCell = M25MaterialRules.signCellIndex(for: shop.name) ?? 6
            addM25SignQuad(
                center: SIMD3<Float>(shop.center.x, shop.center.y + 2.9, shop.center.z - 1.55),
                width: shop.width * 0.72, height: 0.55, yaw: Float.pi,
                cell: shopCell, emissive: M26MaterialRules.signEmissive, vInset: 0.34
            )
        }
        for row in 0..<CityPlan.chunkCount {
            for col in 0..<CityPlan.chunkCount {
                guard let spec = CityPlan.chunk(col: col, row: row) else { continue }
                for building in spec.buildings {
                    let styleColor = building.style == .artDeco
                        ? SIMD3<Float>(0.72, 0.52, 0.42)
                        : SIMD3<Float>(0.24, 0.34, 0.42)
                    let baseY = CityPlan.blockGroundY
                    let topY = baseY + Float(building.floors) * CityPlan.floorHeight + building.roofExtra
                    let towerHeight = max(topY - baseY, 1.0)
                    addBox(
                        center: SIMD3<Float>(building.centerX, baseY + towerHeight * 0.5, building.centerZ),
                        size: SIMD3<Float>(building.width, towerHeight, building.depth),
                        color: styleColor,
                        params: SIMD4<Float>(0.05, 0.55, 0.0, 0.0)
                    )
                    let wordCount = CityProto.signWords.count
                    guard wordCount > 0 else { continue }
                    let wordIndex = min(max(building.signWordIndex, 0), wordCount - 1)
                    let word = CityProto.signWords[wordIndex]
                    let signWidth = max(Float(ProceduralText.columnCount(for: word)) * 0.34 + 0.55, 1.0) * building.signScale
                    let signHeight = max(Float(ProceduralText.glyphHeight) * 0.34 + 0.5, 1.0) * building.signScale
                    let neon = CityProto.neonColor(wordIndex: wordIndex)
                    let outward: Float = 0.38
                    let center: SIMD3<Float>
                    let size: SIMD3<Float>
                    switch building.facadeSide {
                    case .positiveZ:
                        center = SIMD3<Float>(building.centerX, building.signCenterY, building.centerZ + building.depth * 0.5 + outward)
                        size = SIMD3<Float>(signWidth, signHeight, 0.30)
                    case .negativeZ:
                        center = SIMD3<Float>(building.centerX, building.signCenterY, building.centerZ - building.depth * 0.5 - outward)
                        size = SIMD3<Float>(signWidth, signHeight, 0.30)
                    case .positiveX:
                        center = SIMD3<Float>(building.centerX + building.width * 0.5 + outward, building.signCenterY, building.centerZ)
                        size = SIMD3<Float>(0.30, signHeight, signWidth)
                    case .negativeX:
                        center = SIMD3<Float>(building.centerX - building.width * 0.5 - outward, building.signCenterY, building.centerZ)
                        size = SIMD3<Float>(0.30, signHeight, signWidth)
                    }
                    addBox(
                        center: center, size: size, color: neon,
                        params: SIMD4<Float>(0.0, 0.30, 6.0, 0.0)
                    )
                }
            }
        }
    }
}
