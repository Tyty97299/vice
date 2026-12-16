import Foundation
import simd

// M3 city meshes. All geometry is generated in code and drawn through shared
// GPU-instanced prototypes; no downloaded art is used.

extension ProceduralMesh {
    /// Builds the shared prototype library in `CityProto` index order:
    /// 0 road, 1 sidewalk, 2 courtyard, 3 promenade, 4 sand, 5 water,
    /// 6...29 buildings (two styles x floors 3...14), 30...39 neon signs,
    /// 40 palm, 41 lamp, 42 player humanoid, 43...46 car bodies in CarKind
    /// order, 47 headlight, 48 taillight, 49 brake light, 50 headlight beam,
    /// 51 wheel.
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
                    $0.addCityBuilding(style: style, floors: floors)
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
        for kind in CarKind.allCases {
            result.append(makeCityPrototype { $0.addCarBody(kind: kind) })
        }
        result.append(makeCityPrototype { $0.addCarHeadlight() })
        result.append(makeCityPrototype { $0.addCarTaillight() })
        result.append(makeCityPrototype { $0.addCarBrakeLight() })
        result.append(makeCityPrototype { $0.addCarHeadlightBeam() })
        result.append(makeCityPrototype { $0.addCarWheel() })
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
            color: SIMD3<Float>(0.050, 0.052, 0.060),
            params: SIMD4<Float>(0.0, 0.55, 0.0, 1.0)
        )
    }

    mutating func addCitySidewalk() {
        addBox(
            center: SIMD3<Float>(0.0, 0.08, 0.0),
            size: SIMD3<Float>(136.0, 0.16, 136.0),
            color: SIMD3<Float>(0.25, 0.23, 0.235),
            params: SIMD4<Float>(0.04, 0.62, 0.0, 0.0)
        )
    }

    mutating func addCityCourtyard() {
        addFlatQuad(
            x0: -11.0, x1: 11.0, zNear: 11.0, zFar: -11.0, y: 0.012,
            color: SIMD3<Float>(0.07, 0.20, 0.11),
            params: SIMD4<Float>(0.0, 0.85, 0.0, 0.0)
        )
    }

    mutating func addCityPromenade() {
        addBox(
            center: SIMD3<Float>(0.0, 0.08, 0.0),
            size: SIMD3<Float>(150.0, 0.16, 29.0),
            color: SIMD3<Float>(0.33, 0.29, 0.29),
            params: SIMD4<Float>(0.04, 0.56, 0.0, 0.0)
        )
    }

    mutating func addCitySand() {
        addBox(
            center: SIMD3<Float>(0.0, 0.025, 0.0),
            size: SIMD3<Float>(150.0, 0.05, 66.0),
            color: SIMD3<Float>(0.58, 0.47, 0.31),
            params: SIMD4<Float>(0.0, 0.90, 0.0, 0.0)
        )
    }

    mutating func addCityWater() {
        addFlatQuad(
            x0: -75.0, x1: 75.0, zNear: 0.0, zFar: -460.0, y: 0.0,
            color: SIMD3<Float>(0.010, 0.040, 0.070),
            params: SIMD4<Float>(0.0, 0.10, 0.0, 2.0)
        )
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
                        let windowColor = lit
                            ? SIMD3<Float>(1.00, 0.72, 0.38)
                            : SIMD3<Float>(0.045, 0.075, 0.10)
                        let windowParams = lit
                            ? SIMD4<Float>(0.0, 0.42, 0.85, 0.0)
                            : SIMD4<Float>(0.32, 0.16, 0.0, 0.0)
                        addCityFacadePanel(
                            side: side, along: along, y: y0 + 2.0,
                            width: 2.1, height: 1.85,
                            color: windowColor, params: windowParams
                        )
                    }
                } else {
                    let offsets: [Float] = [-4.9, 4.9]
                    for (k, along) in offsets.enumerated() {
                        let lit = ((floor * 2 + side * 3 + k) % 7) == 2
                        let glassColor = lit
                            ? SIMD3<Float>(0.50, 0.80, 0.95)
                            : SIMD3<Float>(0.06, 0.13, 0.20)
                        let glassParams = lit
                            ? SIMD4<Float>(0.35, 0.16, 0.55, 0.0)
                            : SIMD4<Float>(0.65, 0.12, 0.0, 0.0)
                        addCityFacadePanel(
                            side: side, along: along, y: yCenter + 0.15,
                            width: 7.8, height: 2.25,
                            color: glassColor, params: glassParams
                        )
                    }
                }
                addCityFacadePanel(
                    side: side, along: 0.0, y: y0 + 0.14,
                    width: 19.5, height: 0.28,
                    color: trim, params: trimParams
                )
            }
        }

        if style == .artDeco {
            // Vertical neon fins and a stepped crown with a neon belt.
            for side in 0..<4 {
                for along in [Float(-8.7), Float(8.7)] {
                    addCityFacadePanel(
                        side: side, along: along, y: height * 0.5 + 1.0,
                        width: 0.38, height: max(height - 2.8, 1.2),
                        color: neon, params: neonParams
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
                color: neon, params: neonParams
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
            // Modern rooftop band, mechanical box and antenna.
            for side in 0..<4 {
                addCityFacadePanel(
                    side: side, along: 0.0, y: height - 0.42,
                    width: 14.0, height: 0.16,
                    color: neon, params: SIMD4<Float>(0.0, 0.30, 4.5, 0.0)
                )
            }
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

    mutating func addCitySign(text: String, color: SIMD3<Float>) {
        let columns = ProceduralText.columnCount(for: text)
        let cells = ProceduralText.litCells(for: text)
        guard columns > 0, !cells.isEmpty else { return }
        let cell: Float = 0.34
        let textWidth = Float(columns) * cell
        let textHeight = Float(ProceduralText.glyphHeight) * cell
        let panelWidth = textWidth + 0.55
        let panelHeight = textHeight + 0.50
        let backing = SIMD3<Float>(0.025, 0.028, 0.045)
        let borderParams = SIMD4<Float>(0.25, 0.35, 7.0, 0.0)
        let cellParams = SIMD4<Float>(0.0, 0.30, 9.0, 0.0)

        addBox(
            center: SIMD3<Float>(0.0, 0.0, 0.0),
            size: SIMD3<Float>(panelWidth, panelHeight, 0.18),
            color: backing, params: SIMD4<Float>(0.25, 0.35, 0.0, 0.0)
        )
        addBox(
            center: SIMD3<Float>(0.0, panelHeight * 0.5 - 0.09, 0.10),
            size: SIMD3<Float>(panelWidth, 0.10, 0.08),
            color: color, params: borderParams
        )
        addBox(
            center: SIMD3<Float>(0.0, -panelHeight * 0.5 + 0.09, 0.10),
            size: SIMD3<Float>(panelWidth, 0.10, 0.08),
            color: color, params: borderParams
        )
        addBox(
            center: SIMD3<Float>(-panelWidth * 0.5 + 0.09, 0.0, 0.10),
            size: SIMD3<Float>(0.10, panelHeight, 0.08),
            color: color, params: borderParams
        )
        addBox(
            center: SIMD3<Float>(panelWidth * 0.5 - 0.09, 0.0, 0.10),
            size: SIMD3<Float>(0.10, panelHeight, 0.08),
            color: color, params: borderParams
        )
        let letterZ: Float = 0.105
        for litCell in cells {
            let x = (Float(litCell.column) - Float(columns - 1) * 0.5) * cell
            let y = (Float(ProceduralText.glyphHeight - 1) * 0.5 - Float(litCell.row)) * cell
            let hw = cell * 0.36
            let hh = cell * 0.36
            addQuad(
                SIMD3<Float>(x - hw, y - hh, letterZ),
                SIMD3<Float>(x + hw, y - hh, letterZ),
                SIMD3<Float>(x + hw, y + hh, letterZ),
                SIMD3<Float>(x - hw, y + hh, letterZ),
                normal: SIMD3<Float>(0.0, 0.0, 1.0),
                color: color, params: cellParams
            )
        }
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
        let strips = 9
        let startZ: Float = 0.30
        let endZ: Float = 9.2
        let beamColor = SIMD3<Float>(0.62, 0.56, 0.42)
        let step = (endZ - startZ) / Float(strips)
        for index in 0..<strips {
            let t0 = Float(index) / Float(strips)
            let t1 = Float(index + 1) / Float(strips)
            let z0 = startZ + step * Float(index)
            let z1 = z0 + step
            let w0 = 0.34 + t0 * 2.10
            let w1 = 0.34 + t1 * 2.10
            let strength0 = max(0.80 * powf(1.0 - t0, 1.35), 0.035)
            let strength1 = max(0.80 * powf(1.0 - t1, 1.35), 0.035)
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
