import Foundation
import simd

// M3 city meshes. All geometry is generated in code and drawn through shared
// GPU-instanced prototypes; no downloaded art is used.

extension ProceduralMesh {
    /// Builds the shared prototype library in `CityProto` index order:
    /// 0 road, 1 sidewalk, 2 courtyard, 3 promenade, 4 sand, 5 water,
    /// 6...29 buildings (two styles x floors 3...14), 30...39 neon signs,
    /// 40 palm, 41 lamp, 42 player humanoid.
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
