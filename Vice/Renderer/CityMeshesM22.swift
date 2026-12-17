import Foundation
import simd

// M22 city life meshes and reduced LOD variants. Every new prototype appends
// after M17; existing indices never change. New props use the original M22
// Marisol prop atlas through material flag 22.
extension MeshBuilder {
    static func m22Params(metallic: Float = 0.1, roughness: Float = 0.6, emissive: Float = 0.0) -> SIMD4<Float> {
        SIMD4<Float>(metallic, roughness, emissive, M22PropCatalog.materialFlag)
    }

    private mutating func addM22AtlasPanel(
        cell: Int,
        width: Float,
        height: Float,
        centerY: Float,
        z: Float = 0.0,
        emissive: Float = 0.08
    ) {
        let rect = M22AssetCatalog.cellRect(cell)
        let hw = width * 0.5
        let y0 = centerY - height * 0.5
        let y1 = centerY + height * 0.5
        let params = MeshBuilder.m22Params(metallic: 0.05, roughness: 0.58, emissive: emissive)
        addAtlasQuad(
            SIMD3<Float>(-hw, y0, z + 0.012),
            SIMD3<Float>(hw, y0, z + 0.012),
            SIMD3<Float>(hw, y1, z + 0.012),
            SIMD3<Float>(-hw, y1, z + 0.012),
            normal: SIMD3<Float>(0.0, 0.0, 1.0),
            color: SIMD3<Float>(1, 1, 1),
            params: params,
            uv0: SIMD2<Float>(rect.u0, rect.v1),
            uv1: SIMD2<Float>(rect.u1, rect.v1),
            uv2: SIMD2<Float>(rect.u1, rect.v0),
            uv3: SIMD2<Float>(rect.u0, rect.v0)
        )
    }

    // MARK: - Palm LOD and tall palm

    mutating func addM22PalmLodMid() {
        let trunkDark = SIMD3<Float>(0.18, 0.115, 0.075)
        // M26: curved tapered trunk with a thicker base and raised ring scars.
        addYLoft([
            YLoftSection(y: 0.0, cx: 0, cz: 0, rx: 0.50, rz: 0.50, exponent: 0.9),
            YLoftSection(y: 0.45, cx: 0, cz: 0, rx: 0.36, rz: 0.36, exponent: 0.9),
            YLoftSection(y: 2.4, cx: 0.08, cz: 0.05, rx: 0.28, rz: 0.28, exponent: 0.9),
            YLoftSection(y: 4.8, cx: 0.24, cz: 0.14, rx: 0.21, rz: 0.21, exponent: 0.9),
            YLoftSection(y: 7.2, cx: 0.42, cz: 0.24, rx: 0.15, rz: 0.15, exponent: 0.9)
        ], ringCount: 10, color: trunkDark, params: SIMD4<Float>(0.0, 0.86, 0.0, 9.0))
        for ring in 0..<7 {
            let t = (Float(ring) + 0.5) / 7.0
            let ry = 0.55 + t * 6.55
            let rx = 0.34 * (1.0 - t * 0.52)
            addYLoft([
                YLoftSection(y: ry - 0.05, cx: 0.42 * t * t, cz: 0.24 * t * t, rx: rx * 1.02, rz: rx * 1.02, exponent: 0.92),
                YLoftSection(y: ry + 0.02, cx: 0.42 * t * t, cz: 0.24 * t * t, rx: rx * 1.14, rz: rx * 1.14, exponent: 0.92),
                YLoftSection(y: ry + 0.08, cx: 0.42 * t * t, cz: 0.24 * t * t, rx: rx * 1.00, rz: rx * 1.00, exponent: 0.92)
            ], ringCount: 8, color: trunkDark * 1.12, params: SIMD4<Float>(0.0, 0.86, 0.0, 9.0))
        }
        let crown = SIMD3<Float>(0.42, 7.5, 0.24)
        let greenA = SIMD3<Float>(0.055, 0.26, 0.085)
        let greenB = SIMD3<Float>(0.09, 0.34, 0.12)
        // Coconut cluster under the crown.
        for k in 0..<3 {
            let a = Float(k) * 2.1 + 0.4
            addEllipsoid(
                center: SIMD3<Float>(crown.x + cosf(a) * 0.18, crown.y - 0.10, crown.z + sinf(a) * 0.18),
                radii: SIMD3<Float>(0.12, 0.14, 0.12), rings: 5, sectors: 8,
                color: SIMD3<Float>(0.22, 0.15, 0.075), params: SIMD4<Float>(0.0, 0.72, 0.0, 0.0)
            )
        }
        // M26: eleven arching fronds with dense leaflets, plus a dead skirt.
        for frond in 0..<11 {
            let angle = Float(frond) * (2.0 * Float.pi / 11.0) + 0.4
            let dir = SIMD3<Float>(cosf(angle), 0.0, sinf(angle))
            let side = SIMD3<Float>(-sinf(angle), 0.0, cosf(angle))
            let length: Float = 3.15 + 0.25 * sinf(Float(frond) * 1.7)
            let color = frond % 2 == 0 ? greenA : greenB
            func spine(_ t: Float) -> SIMD3<Float> {
                crown + dir * (length * t) + SIMD3<Float>(0.0, 0.82 * sinf(t * Float.pi * 0.82) - 1.85 * t * t, 0.0)
            }
            for seg in 0..<5 {
                let t0 = Float(seg) / 5.0
                let t1 = Float(seg + 1) / 5.0
                let p0 = spine(t0)
                let p1 = spine(t1)
                let w0: Float = 0.040 * (1.0 - t0 * 0.7)
                let w1: Float = 0.040 * (1.0 - t1 * 0.7)
                addQuad(p0 - side * w0, p0 + side * w0, p1 + side * w1, p1 - side * w1,
                        normal: SIMD3<Float>(0, 1, 0), color: color * 0.82,
                        params: SIMD4<Float>(0.0, 0.64, 0.25 + 0.75 * t1, 9.0))
            }
            for row in 0..<7 {
                let t = (Float(row) + 0.5) / 7.0 * 0.92 + 0.04
                let p = spine(t)
                let tangent = simd_normalize(spine(min(t + 0.04, 1.0)) - spine(max(t - 0.04, 0.0)))
                let leafLength = (0.80 - 0.34 * t) * (0.88 + 0.18 * sinf(Float(row) * 2.1 + Float(frond)))
                let sway = min(max(0.20 + 0.80 * powf(t, 1.3), 0.0), 1.0)
                for sideSign in [Float(-1.0), Float(1.0)] {
                    let outward = side * sideSign
                    let droop = SIMD3<Float>(0.0, -0.52 * leafLength, 0.0) + tangent * (0.18 * leafLength)
                    let innerA = p - tangent * 0.045
                    let innerB = p + tangent * 0.045
                    let outerCenter = p + outward * leafLength + droop
                    let outerA = outerCenter - tangent * 0.010
                    let outerB = outerCenter + tangent * 0.014
                    addQuad(innerA, innerB, outerB, outerA,
                            normal: simd_normalize(SIMD3<Float>(0, 0.86, 0) + outward * 0.30 + tangent * 0.20),
                            color: color * (0.90 + 0.14 * sinf(Float(row) * 1.7 + sideSign)),
                            params: SIMD4<Float>(0.0, 0.66, sway, 9.0))
                }
            }
        }
        // Dead brown skirt fronds under the crown.
        let dead = SIMD3<Float>(0.30, 0.19, 0.075)
        for frond in 0..<4 {
            let angle = Float(frond) * (2.0 * Float.pi / 4.0) + 0.9
            let dir = SIMD3<Float>(cosf(angle), 0.0, sinf(angle))
            let side = SIMD3<Float>(-sinf(angle), 0.0, cosf(angle))
            let mid = crown + dir * 0.75 + SIMD3<Float>(0, -0.35, 0)
            let tip = crown + dir * 1.45 + SIMD3<Float>(0, -1.15, 0)
            addQuad(crown - side * 0.05, crown + side * 0.05, mid + side * 0.16, mid - side * 0.16,
                    normal: SIMD3<Float>(0, 1, 0), color: dead * 0.86,
                    params: SIMD4<Float>(0.0, 0.70, 0.3, 9.0))
            addQuad(mid - side * 0.16, mid + side * 0.16, tip + side * 0.02, tip - side * 0.02,
                    normal: SIMD3<Float>(0, 1, 0), color: dead,
                    params: SIMD4<Float>(0.0, 0.70, 0.5, 9.0))
        }
    }

    mutating func addM22PalmLodFar() {
        let trunk = SIMD3<Float>(0.20, 0.13, 0.08)
        addPrism(
            sides: 4, radiusBottom: 0.38, radiusTop: 0.15,
            yBottom: 0.0, yTop: 7.3, color: trunk,
            params: SIMD4<Float>(0.0, 0.86, 0.0, 0.0)
        )
        let green = SIMD3<Float>(0.07, 0.30, 0.10)
        let crown = SIMD3<Float>(0, 7.4, 0)
        // M26: eight drooping fronds with a narrow tip, no broad cards, plus
        // two dead brown skirt fronds.
        for frond in 0..<8 {
            let angle = Float(frond) * (2.0 * Float.pi / 8.0) + 0.2
            let dir = SIMD3<Float>(cosf(angle), 0.0, sinf(angle))
            let side = SIMD3<Float>(-sinf(angle), 0.0, cosf(angle))
            let mid = crown + dir * 1.55 + SIMD3<Float>(0, 0.62, 0)
            let tip = crown + dir * 3.05 + SIMD3<Float>(0, -0.72, 0)
            addQuad(crown - side * 0.07, crown + side * 0.07, mid + side * 0.20, mid - side * 0.20,
                    normal: SIMD3<Float>(0, 1, 0), color: green * 0.86,
                    params: SIMD4<Float>(0.0, 0.64, 0.4, 9.0))
            addQuad(mid - side * 0.20, mid + side * 0.20, tip + side * 0.02, tip - side * 0.02,
                    normal: SIMD3<Float>(0, 1, 0), color: green,
                    params: SIMD4<Float>(0.0, 0.64, 0.8, 9.0))
        }
        let dead = SIMD3<Float>(0.30, 0.19, 0.075)
        for frond in 0..<2 {
            let angle = Float(frond) * Float.pi + 0.9
            let dir = SIMD3<Float>(cosf(angle), 0.0, sinf(angle))
            let side = SIMD3<Float>(-sinf(angle), 0.0, cosf(angle))
            let tip = crown + dir * 1.35 + SIMD3<Float>(0, -1.25, 0)
            addQuad(crown - side * 0.06, crown + side * 0.06, tip + side * 0.02, tip - side * 0.02,
                    normal: SIMD3<Float>(0, 1, 0), color: dead,
                    params: SIMD4<Float>(0.0, 0.70, 0.5, 9.0))
        }
    }

    mutating func addM22PalmTall() {
        // M24: the tall palm shares the leaflet-frond and bark-panel builder
        // with addPalm so both palms have green alpha-shaped leaflets and
        // real bark instead of white frond cards and striped trunks.
        addPalm(base: SIMD3<Float>(0.0, 0.0, 0.0), height: 9.6, seed: 2.4)
    }

    // MARK: - Lamps

    mutating func addM22LampLodMid() {
        let pole = SIMD3<Float>(0.060, 0.066, 0.080)
        let params = SIMD4<Float>(0.82, 0.30, 0.0, 0.0)
        addPrism(sides: 5, radiusBottom: 0.14, radiusTop: 0.06, yBottom: 0, yTop: 4.4, color: pole, params: params)
        addBox(center: SIMD3<Float>(0, 4.62, 0), size: SIMD3<Float>(0.26, 0.34, 0.26),
               color: SIMD3<Float>(1.0, 0.62, 0.30), params: SIMD4<Float>(0.0, 0.3, 3.0, 0.0))
        addBox(center: SIMD3<Float>(0, 4.84, 0), size: SIMD3<Float>(0.40, 0.09, 0.40), color: pole, params: params)
    }

    mutating func addM22LampLodFar() {
        let pole = SIMD3<Float>(0.060, 0.066, 0.080)
        let params = SIMD4<Float>(0.82, 0.30, 0.0, 0.0)
        addPrism(sides: 4, radiusBottom: 0.10, radiusTop: 0.05, yBottom: 0, yTop: 4.45, color: pole, params: params)
        addBox(center: SIMD3<Float>(0, 4.62, 0), size: SIMD3<Float>(0.24, 0.32, 0.24),
               color: SIMD3<Float>(1.0, 0.60, 0.28), params: SIMD4<Float>(0.0, 0.32, 2.8, 0.0))
    }

    mutating func addM22PromenadeLamp() {
        let iron = SIMD3<Float>(0.050, 0.062, 0.070)
        let ironParams = MeshBuilder.m22Params(metallic: 0.78, roughness: 0.34)
        addPrism(sides: 8, radiusBottom: 0.22, radiusTop: 0.14, yBottom: 0, yTop: 0.42, color: iron, params: ironParams)
        addYLoft([
            YLoftSection(y: 0.36, cx: 0, cz: 0, rx: 0.095, rz: 0.095, exponent: 1.0),
            YLoftSection(y: 2.1, cx: 0, cz: 0, rx: 0.070, rz: 0.070, exponent: 1.0),
            YLoftSection(y: 3.8, cx: 0, cz: 0, rx: 0.060, rz: 0.060, exponent: 1.0)
        ], ringCount: 8, color: iron, params: ironParams)
        addPlateRing(radius: 0.20, y: 3.84, color: SIMD3<Float>(0.28, 0.30, 0.32))
        addEllipsoid(center: SIMD3<Float>(0, 4.12, 0), radii: SIMD3<Float>(0.33, 0.38, 0.33),
                     rings: 6, sectors: 12, color: SIMD3<Float>(1.0, 0.58, 0.24),
                     params: SIMD4<Float>(0.0, 0.30, 6.2, 0.0))
        addPrism(sides: 8, radiusBottom: 0.24, radiusTop: 0.05, yBottom: 4.46, yTop: 4.62, color: iron, params: ironParams)
    }

    mutating func addM22CityLamp() {
        let metal = SIMD3<Float>(0.075, 0.082, 0.090)
        let metalParams = MeshBuilder.m22Params(metallic: 0.80, roughness: 0.32)
        addPrism(sides: 8, radiusBottom: 0.24, radiusTop: 0.15, yBottom: 0, yTop: 0.36, color: metal, params: metalParams)
        addYLoft([
            YLoftSection(y: 0.30, cx: 0, cz: 0, rx: 0.105, rz: 0.105, exponent: 1.0),
            YLoftSection(y: 2.8, cx: 0, cz: 0, rx: 0.080, rz: 0.080, exponent: 1.0),
            YLoftSection(y: 5.35, cx: 0, cz: 0, rx: 0.065, rz: 0.065, exponent: 1.0)
        ], ringCount: 8, color: metal, params: metalParams)
        // Arm reaching over the kerb toward +Z.
        addBox(center: SIMD3<Float>(0, 5.45, 1.15), size: SIMD3<Float>(0.10, 0.10, 2.3), color: metal, params: metalParams)
        addRoundedBox(center: SIMD3<Float>(0, 5.42, 2.25), size: SIMD3<Float>(0.38, 0.16, 0.72), roundness: 0.5,
                      color: metal, params: metalParams)
        addBox(center: SIMD3<Float>(0, 5.31, 2.25), size: SIMD3<Float>(0.24, 0.05, 0.44),
               color: SIMD3<Float>(1.0, 0.62, 0.30), params: SIMD4<Float>(0.0, 0.3, 3.0, 0.0))
    }

    private mutating func addPlateRing(radius: Float, y: Float, color: SIMD3<Float>) {
        addPrism(sides: 8, radiusBottom: radius, radiusTop: radius, yBottom: y - 0.035, yTop: y + 0.035,
                 color: color, params: MeshBuilder.m22Params(metallic: 0.7, roughness: 0.36))
    }

    // MARK: - Bench and bin LOD

    mutating func addM22BenchLodMid() {
        let wood = SIMD3<Float>(0.44, 0.27, 0.14)
        let iron = SIMD3<Float>(0.065, 0.070, 0.078)
        let woodParams = SIMD4<Float>(0.0, 0.74, 0.0, 0.0)
        let ironParams = SIMD4<Float>(0.74, 0.40, 0.0, 0.0)
        for sx in [Float(-0.86), Float(0.86)] {
            addBox(center: SIMD3<Float>(sx, 0.24, 0.0), size: SIMD3<Float>(0.09, 0.48, 0.58), color: iron, params: ironParams)
            addBox(center: SIMD3<Float>(sx, 0.68, -0.24), size: SIMD3<Float>(0.08, 0.62, 0.09), color: iron, params: ironParams)
        }
        for i in 0..<3 {
            addBox(center: SIMD3<Float>(0, 0.48, -0.18 + Float(i) * 0.18),
                   size: SIMD3<Float>(1.94, 0.06, 0.13), color: wood, params: woodParams)
        }
        for i in 0..<2 {
            addBox(center: SIMD3<Float>(0, 0.66 + Float(i) * 0.20, -0.30),
                   size: SIMD3<Float>(1.94, 0.11, 0.06), color: wood, params: woodParams)
        }
    }

    mutating func addM22BenchLodFar() {
        let wood = SIMD3<Float>(0.42, 0.26, 0.13)
        let iron = SIMD3<Float>(0.07, 0.075, 0.08)
        addBox(center: SIMD3<Float>(0, 0.46, 0.0), size: SIMD3<Float>(1.92, 0.12, 0.62), color: wood, params: SIMD4<Float>(0, 0.74, 0, 0))
        addBox(center: SIMD3<Float>(0, 0.72, -0.29), size: SIMD3<Float>(1.92, 0.42, 0.08), color: wood, params: SIMD4<Float>(0, 0.74, 0, 0))
        addBox(center: SIMD3<Float>(-0.80, 0.24, 0.0), size: SIMD3<Float>(0.10, 0.46, 0.52), color: iron, params: SIMD4<Float>(0.74, 0.4, 0, 0))
        addBox(center: SIMD3<Float>(0.80, 0.24, 0.0), size: SIMD3<Float>(0.10, 0.46, 0.52), color: iron, params: SIMD4<Float>(0.74, 0.4, 0, 0))
    }

    mutating func addM22BinLodMid() {
        // M26: weathered green metal with ribs and bands.
        let body = SIMD3<Float>(0.070, 0.165, 0.115)
        let trim = SIMD3<Float>(0.36, 0.38, 0.40)
        addPrism(sides: 8, radiusBottom: 0.28, radiusTop: 0.26, yBottom: 0.04, yTop: 0.74,
                 color: body, params: SIMD4<Float>(0.48, 0.56, 0, 0))
        addPrism(sides: 8, radiusBottom: 0.29, radiusTop: 0.29, yBottom: 0.74, yTop: 0.84,
                 color: trim, params: SIMD4<Float>(0.78, 0.38, 0, 0))
        for k in 0..<8 {
            let a = Float(k) * (2.0 * Float.pi / 8.0)
            let n = SIMD3<Float>(cosf(a), 0.0, sinf(a))
            addBox(center: SIMD3<Float>(n.x * 0.265, 0.40, n.z * 0.265), size: SIMD3<Float>(0.045, 0.56, 0.045),
                   color: body * 1.18, params: SIMD4<Float>(0.48, 0.56, 0, 0))
        }
        for bandY in [Float(0.20), Float(0.58)] {
            addPrism(sides: 8, radiusBottom: 0.272, radiusTop: 0.272, yBottom: bandY - 0.025, yTop: bandY + 0.025,
                     color: trim * 0.86, params: SIMD4<Float>(0.78, 0.38, 0, 0))
        }
        addBox(center: SIMD3<Float>(0, 0.93, 0.19), size: SIMD3<Float>(0.42, 0.10, 0.10),
               color: SIMD3<Float>(0.015, 0.015, 0.02), params: SIMD4<Float>(0.1, 0.8, 0, 0))
    }

    mutating func addM22BinLodFar() {
        addPrism(sides: 6, radiusBottom: 0.27, radiusTop: 0.25, yBottom: 0.0, yTop: 0.92,
                 color: SIMD3<Float>(0.075, 0.19, 0.13), params: SIMD4<Float>(0.5, 0.44, 0, 0))
    }

    // MARK: - Bollard, sea wall, lifeguard tower

    mutating func addM22Bollard() {
        let post = SIMD3<Float>(0.055, 0.14, 0.15)
        let postParams = MeshBuilder.m22Params(metallic: 0.62, roughness: 0.36)
        addPrism(sides: 8, radiusBottom: 0.16, radiusTop: 0.13, yBottom: 0.0, yTop: 0.90,
                 color: post, params: postParams)
        addEllipsoid(center: SIMD3<Float>(0, 0.96, 0), radii: SIMD3<Float>(0.155, 0.11, 0.155),
                     rings: 4, sectors: 10, color: SIMD3<Float>(0.94, 0.74, 0.30),
                     params: MeshBuilder.m22Params(metallic: 0.75, roughness: 0.28))
        // Original M22 reflective stripe band.
        let stripe = M22AssetCatalog.cellRect(4)
        let stripeParams = MeshBuilder.m22Params(metallic: 0.25, roughness: 0.45, emissive: 0.10)
        for sideIndex in 0..<4 {
            let a = Float(sideIndex) * (Float.pi * 0.5) + Float.pi * 0.25
            let n = SIMD3<Float>(cosf(a), 0.0, sinf(a))
            let side = SIMD3<Float>(-sinf(a), 0.0, cosf(a))
            let p0 = n * 0.145 + SIMD3<Float>(0, 0.48, 0)
            let p1 = n * 0.140 + SIMD3<Float>(0, 0.82, 0)
            addAtlasQuad(
                p0 - side * 0.13, p0 + side * 0.13, p1 + side * 0.12, p1 - side * 0.12,
                normal: n, color: SIMD3<Float>(1, 1, 1), params: stripeParams,
                uv0: SIMD2<Float>(stripe.u0, stripe.v1), uv1: SIMD2<Float>(stripe.u1, stripe.v1),
                uv2: SIMD2<Float>(stripe.u1, stripe.v0), uv3: SIMD2<Float>(stripe.u0, stripe.v0)
            )
        }
    }

    mutating func addM22BollardLodFar() {
        let post = SIMD3<Float>(0.060, 0.15, 0.16)
        addPrism(sides: 5, radiusBottom: 0.15, radiusTop: 0.13, yBottom: 0.0, yTop: 0.88,
                 color: post, params: MeshBuilder.m22Params(metallic: 0.6, roughness: 0.4))
        addBox(center: SIMD3<Float>(0, 0.96, 0), size: SIMD3<Float>(0.24, 0.16, 0.24),
               color: SIMD3<Float>(0.94, 0.74, 0.30), params: MeshBuilder.m22Params(metallic: 0.7, roughness: 0.3))
    }

    mutating func addM22SeaWall() {
        let stone = SIMD3<Float>(0.43, 0.39, 0.35)
        let stoneTop = SIMD3<Float>(0.55, 0.48, 0.40)
        let params = MeshBuilder.m22Params(metallic: 0.03, roughness: 0.72)
        let halfW = M22CityLifeRules.seaWallChunkHalfWidth
        let gapLeft = M22CityLifeRules.seaWallAccessOffsetX - M22CityLifeRules.seaWallAccessGapWidth * 0.5
        let gapRight = M22CityLifeRules.seaWallAccessOffsetX + M22CityLifeRules.seaWallAccessGapWidth * 0.5
        let leftCenter = (-halfW + gapLeft) * 0.5
        let leftWidth = gapLeft + halfW
        let rightCenter = (gapRight + halfW) * 0.5
        let rightWidth = halfW - gapRight
        // Two wall runs leave a 6 m beach access gap at local x +45.
        for (centerX, width) in [(leftCenter, leftWidth), (rightCenter, rightWidth)] {
            addBox(center: SIMD3<Float>(centerX, 0.43, 0), size: SIMD3<Float>(width, 0.86, 0.50),
                   color: stone, params: params)
            addBox(center: SIMD3<Float>(centerX, 0.88, 0), size: SIMD3<Float>(width, 0.10, 0.68),
                   color: stoneTop, params: params)
        }
        // Low pilasters break up the wall and frame the access gap.
        for k in 0..<11 {
            let x = -70.0 + Float(k) * 14.0
            if x > gapLeft - 0.4 && x < gapRight + 0.4 { continue }
            addBox(center: SIMD3<Float>(x, 0.50, 0.02), size: SIMD3<Float>(0.55, 1.0, 0.66),
                   color: stone * 1.08, params: params)
        }
        for x in [gapLeft - 0.31, gapRight + 0.31] {
            addBox(center: SIMD3<Float>(x, 0.50, 0.02), size: SIMD3<Float>(0.52, 1.04, 0.72),
                   color: stoneTop, params: params)
        }
        // A low stone step marks the sand access path, with no collision.
        addBox(center: SIMD3<Float>(M22CityLifeRules.seaWallAccessOffsetX, 0.05, 0.35),
               size: SIMD3<Float>(M22CityLifeRules.seaWallAccessGapWidth - 0.5, 0.10, 1.5),
               color: stoneTop * 0.94, params: params)
    }

    mutating func addM22LifeguardTower() {
        let teal = SIMD3<Float>(0.10, 0.46, 0.46)
        let cream = SIMD3<Float>(0.86, 0.80, 0.66)
        let coral = SIMD3<Float>(0.82, 0.28, 0.24)
        let wood = SIMD3<Float>(0.46, 0.31, 0.18)
        let woodParams = MeshBuilder.m22Params(metallic: 0.05, roughness: 0.72)
        let paintParams = MeshBuilder.m22Params(metallic: 0.05, roughness: 0.56)
        for sx in [Float(-1.15), Float(1.15)] {
            for sz in [Float(-1.0), Float(1.0)] {
                addBox(center: SIMD3<Float>(sx, 1.25, sz), size: SIMD3<Float>(0.14, 2.5, 0.14),
                       color: cream, params: paintParams)
            }
        }
        addBox(center: SIMD3<Float>(0, 2.22, 0), size: SIMD3<Float>(3.0, 0.16, 2.5), color: wood, params: woodParams)
        addBox(center: SIMD3<Float>(0, 2.30, 0.0), size: SIMD3<Float>(2.85, 0.05, 2.35),
               color: SIMD3<Float>(0.55, 0.40, 0.25), params: woodParams)
        // Cabin.
        addBox(center: SIMD3<Float>(0, 3.58, -0.15), size: SIMD3<Float>(2.25, 2.35, 1.85), color: cream, params: paintParams)
        addBox(center: SIMD3<Float>(0, 3.22, -0.15), size: SIMD3<Float>(2.35, 0.34, 1.95), color: teal, params: paintParams)
        addBox(center: SIMD3<Float>(0, 3.62, 0.80), size: SIMD3<Float>(1.35, 0.95, 0.05),
               color: SIMD3<Float>(0.08, 0.18, 0.22), params: SIMD4<Float>(0.6, 0.07, 0.0, 8.0))
        // Roof.
        addBox(center: SIMD3<Float>(0, 4.88, -0.12), size: SIMD3<Float>(2.85, 0.16, 2.45), color: coral, params: paintParams)
        addBox(center: SIMD3<Float>(0, 4.98, -0.12), size: SIMD3<Float>(1.30, 0.08, 1.10), color: cream, params: paintParams)
        // Ramp with rails down to the sand.
        addBox(center: SIMD3<Float>(0, 1.18, 1.95), size: SIMD3<Float>(1.15, 0.10, 2.3), color: wood, params: woodParams)
        for sx in [Float(-0.52), Float(0.52)] {
            addBox(center: SIMD3<Float>(sx, 1.58, 1.95), size: SIMD3<Float>(0.07, 0.80, 2.3), color: cream, params: paintParams)
        }
        // Original M22 MARISOL BEACH sign on the seaward face.
        addM22AtlasPanel(cell: 7, width: 2.15, height: 0.72, centerY: 4.38, z: 0.82, emissive: 0.22)
        // Raised flag pole.
        addPrism(sides: 5, radiusBottom: 0.04, radiusTop: 0.03, yBottom: 4.98, yTop: 5.55, color: cream, params: paintParams, originX: -1.10, originZ: -0.95)
        addBox(center: SIMD3<Float>(-0.78, 5.38, -0.95), size: SIMD3<Float>(0.62, 0.32, 0.03), color: coral, params: paintParams)
    }

    mutating func addM22LifeguardTowerLodFar() {
        let teal = SIMD3<Float>(0.10, 0.46, 0.46)
        let cream = SIMD3<Float>(0.86, 0.80, 0.66)
        let coral = SIMD3<Float>(0.82, 0.28, 0.24)
        addBox(center: SIMD3<Float>(0, 2.1, 0), size: SIMD3<Float>(2.1, 0.32, 2.1), color: cream, params: SIMD4<Float>(0.05, 0.6, 0, 0))
        addBox(center: SIMD3<Float>(0, 3.45, 0), size: SIMD3<Float>(2.2, 2.3, 1.9), color: teal, params: SIMD4<Float>(0.05, 0.56, 0, 0))
        addBox(center: SIMD3<Float>(0, 4.72, 0), size: SIMD3<Float>(2.8, 0.24, 2.4), color: coral, params: SIMD4<Float>(0.05, 0.56, 0, 0))
        addBox(center: SIMD3<Float>(0, 4.32, 0.98), size: SIMD3<Float>(1.8, 0.42, 0.06), color: SIMD3<Float>(0.94, 0.90, 0.78), params: SIMD4<Float>(0.05, 0.5, 0.18, 0))
    }

    // MARK: - Shore details and water foam

    mutating func addM22DuneGrass() {
        let colors = [SIMD3<Float>(0.30, 0.40, 0.18), SIMD3<Float>(0.38, 0.42, 0.20), SIMD3<Float>(0.26, 0.36, 0.16)]
        for clump in 0..<7 {
            let angle = Float(clump) * 0.92
            let dx = cosf(angle * 1.7) * 0.32
            let dz = sinf(angle * 1.3) * 0.30
            let lean = SIMD3<Float>(cosf(angle) * 0.45, 1.0, sinf(angle) * 0.45)
            let height: Float = 0.72 + Float(clump % 3) * 0.18
            let tip = SIMD3<Float>(dx, height, dz) + lean * 0.28
            let p0 = SIMD3<Float>(dx - 0.05, 0.0, dz)
            let p1 = SIMD3<Float>(dx + 0.05, 0.0, dz)
            let p2 = SIMD3<Float>(tip.x + 0.02, tip.y, tip.z)
            let p3 = SIMD3<Float>(tip.x - 0.02, tip.y, tip.z)
            addQuad(p0, p1, p2, p3, normal: SIMD3<Float>(0, 1, 0), color: colors[clump % 3],
                    params: SIMD4<Float>(0.0, 0.78, 0.4, 9.0))
        }
    }

    mutating func addM22Rock() {
        let rock = SIMD3<Float>(0.34, 0.32, 0.29)
        let params = MeshBuilder.m22Params(metallic: 0.02, roughness: 0.86)
        addEllipsoid(center: SIMD3<Float>(0, 0.30, 0), radii: SIMD3<Float>(0.72, 0.46, 0.58),
                     rings: 4, sectors: 9, color: rock * 0.94, params: params)
        addEllipsoid(center: SIMD3<Float>(0.52, 0.18, 0.28), radii: SIMD3<Float>(0.42, 0.28, 0.36),
                     rings: 4, sectors: 8, color: rock * 1.06, params: params)
        addEllipsoid(center: SIMD3<Float>(-0.38, 0.14, -0.34), radii: SIMD3<Float>(0.34, 0.22, 0.30),
                     rings: 3, sectors: 8, color: rock * 0.86, params: params)
    }

    mutating func addM22Buoy() {
        let coral = SIMD3<Float>(0.88, 0.26, 0.24)
        let cream = SIMD3<Float>(0.88, 0.82, 0.68)
        let redParams = MeshBuilder.m22Params(metallic: 0.1, roughness: 0.46)
        addEllipsoid(center: SIMD3<Float>(0, 0.24, 0), radii: SIMD3<Float>(0.72, 0.35, 0.72),
                     rings: 5, sectors: 12, color: coral, params: redParams)
        addPrism(sides: 8, radiusBottom: 0.16, radiusTop: 0.10, yBottom: 0.52, yTop: 1.35, color: cream, params: redParams)
        addEllipsoid(center: SIMD3<Float>(0, 1.48, 0), radii: SIMD3<Float>(0.16, 0.16, 0.16),
                     rings: 4, sectors: 10, color: SIMD3<Float>(1.0, 0.62, 0.28),
                     params: SIMD4<Float>(0.0, 0.3, 3.0, 0.0))
    }

    mutating func addM22Shower() {
        let metal = SIMD3<Float>(0.42, 0.45, 0.46)
        let teal = SIMD3<Float>(0.10, 0.44, 0.44)
        let metalParams = MeshBuilder.m22Params(metallic: 0.82, roughness: 0.30)
        addPrism(sides: 8, radiusBottom: 0.28, radiusTop: 0.14, yBottom: 0, yTop: 0.12, color: metal, params: metalParams)
        addYLoft([
            YLoftSection(y: 0.08, cx: 0, cz: 0, rx: 0.08, rz: 0.08, exponent: 1.0),
            YLoftSection(y: 2.35, cx: 0, cz: 0, rx: 0.065, rz: 0.065, exponent: 1.0)
        ], ringCount: 8, color: teal, params: MeshBuilder.m22Params(metallic: 0.5, roughness: 0.4))
        addBox(center: SIMD3<Float>(0, 2.34, 0.28), size: SIMD3<Float>(0.08, 0.08, 0.62), color: metal, params: metalParams)
        addPrism(sides: 10, radiusBottom: 0.19, radiusTop: 0.11, yBottom: 2.22, yTop: 2.32,
                 color: metal, params: metalParams, originX: 0, originZ: 0.55)
        addBox(center: SIMD3<Float>(0, 0.14, 0.75), size: SIMD3<Float>(0.55, 0.08, 0.42),
               color: SIMD3<Float>(0.20, 0.22, 0.24), params: metalParams)
    }

    mutating func addM22FoamStrip() {
        // Wavy flat foam ribbons on the original M22 shore foam cell.
        let rect = M22AssetCatalog.cellRect(6)
        // The generator paints the foam square in the top half of the row slot;
        // sample only that half so the ribbon never shows the dark atlas gap.
        let vTop = rect.v0
        let vBottom = rect.v0 + (rect.v1 - rect.v0) * 0.5
        let params = MeshBuilder.m22Params(metallic: 0.0, roughness: 0.42, emissive: 0.05)
        let sections = 4
        let totalWidth: Float = 12.0
        for section in 0..<sections {
            let x0 = -totalWidth * 0.5 + Float(section) * (totalWidth / Float(sections))
            let x1 = x0 + totalWidth / Float(sections)
            let z0: Float = 0.22 * sinf(Float(section) * 1.7)
            let z1: Float = 0.22 * sinf(Float(section + 1) * 1.7)
            let u0 = rect.u0 + (rect.u1 - rect.u0) * Float(section) / Float(sections)
            let u1 = rect.u0 + (rect.u1 - rect.u0) * Float(section + 1) / Float(sections)
            let y: Float = 0.018 + 0.006 * Float(section % 2)
            addAtlasQuad(
                SIMD3<Float>(x0, y, z0 - 0.62),
                SIMD3<Float>(x1, y, z1 - 0.62),
                SIMD3<Float>(x1, y, z1 + 0.62),
                SIMD3<Float>(x0, y, z0 + 0.62),
                normal: SIMD3<Float>(0, 1, 0),
                color: SIMD3<Float>(0.86, 0.95, 0.95), params: params,
                uv0: SIMD2<Float>(u0, vBottom), uv1: SIMD2<Float>(u1, vBottom),
                uv2: SIMD2<Float>(u1, vTop), uv3: SIMD2<Float>(u0, vTop)
            )
        }
    }

    // MARK: - Car LOD

    mutating func addM22CarLodMid() {
        let paint = SIMD3<Float>(0.42, 0.45, 0.50)
        let paintParams = SIMD4<Float>(0.62, 0.24, 0.0, 0.0)
        let glass = SIMD3<Float>(0.06, 0.10, 0.14)
        let glassParams = SIMD4<Float>(0.4, 0.08, 0.0, 8.0)
        addRoundedBox(center: SIMD3<Float>(0, 0.62, 0), size: SIMD3<Float>(1.82, 0.62, 4.30), roundness: 0.45, color: paint, params: paintParams)
        addRoundedBox(center: SIMD3<Float>(0, 1.15, -0.18), size: SIMD3<Float>(1.56, 0.54, 2.15), roundness: 0.45, color: glass, params: glassParams)
        let tyre = SIMD3<Float>(0.035, 0.036, 0.040)
        let tyreParams = SIMD4<Float>(0.0, 0.86, 0.0, 0.0)
        for sx in [Float(-0.84), Float(0.84)] {
            for sz in [Float(-1.32), Float(1.32)] {
                addBox(center: SIMD3<Float>(sx, 0.34, sz), size: SIMD3<Float>(0.20, 0.62, 0.62), color: tyre, params: tyreParams)
            }
        }
    }

    mutating func addM22CarLodFar() {
        let paint = SIMD3<Float>(0.40, 0.43, 0.48)
        let paintParams = SIMD4<Float>(0.6, 0.28, 0.0, 0.0)
        addBox(center: SIMD3<Float>(0, 0.62, 0), size: SIMD3<Float>(1.80, 0.64, 4.24), color: paint, params: paintParams)
        addBox(center: SIMD3<Float>(0, 1.16, -0.16), size: SIMD3<Float>(1.52, 0.52, 2.05), color: paint * 0.8, params: paintParams)
    }
}
