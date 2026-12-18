import Foundation
import simd

// M32 car body shape helpers: rounded shoulder body loft, curved greenhouse
// with tumblehome and flush pillars, surface-following door seams and
// character line, wrap-around rear lamps and shaped front/rear bumpers.
extension MeshBuilder {
    func m32EndScale(_ z: Float, L: Float, zHull: Float) -> Float {
        let rear = -L + 0.024
        let rearOuter = -L + 0.10
        let rearInner = -zHull * 0.94
        if z <= rearOuter {
            let t = min(max((z - rear) / max(rearOuter - rear, 0.001), 0.0), 1.0)
            return 0.87 + (0.96 - 0.87) * t
        }
        if z <= rearInner {
            let t = min(max((z - rearOuter) / max(rearInner - rearOuter, 0.001), 0.0), 1.0)
            return 0.96 + (1.0 - 0.96) * t
        }
        let frontInner = zHull * 0.94
        let front = L - 0.036
        if z >= frontInner {
            let t = min(max((z - frontInner) / max(front - frontInner, 0.001), 0.0), 1.0)
            return 1.0 + (0.88 - 1.0) * t
        }
        return 1.0
    }

    /// M32 smooth closed loft with shared-normal vertices for body shells.
    mutating func addM32ClosedLoft(
        _ points: [[SIMD3<Float>]],
        color: SIMD3<Float>,
        params: SIMD4<Float>,
        capStart: Bool = true,
        capEnd: Bool = true
    ) {
        let count = points.count
        guard count >= 2 else { return }
        let rings = points[0].count
        guard rings >= 3 else { return }
        var centers: [SIMD3<Float>] = []
        for i in 0..<count {
            var c = SIMD3<Float>(repeating: 0)
            for p in points[i] { c += p }
            centers.append(c / Float(rings))
        }
        var base = [[UInt32]]()
        base.reserveCapacity(count)
        for i in 0..<count {
            var row: [UInt32] = []
            row.reserveCapacity(rings)
            for k in 0..<rings {
                let p = points[i][k]
                let pk = points[i][(k + 1) % rings]
                let pkp = points[i][(k + rings - 1) % rings]
                let prev = points[max(i - 1, 0)][k]
                let next = points[min(i + 1, count - 1)][k]
                var n = simd_cross(pk - pkp, next - prev)
                if simd_length_squared(n) < 1.0e-10 {
                    n = p - centers[i]
                } else {
                    n = simd_normalize(n)
                }
                if simd_dot(n, p - centers[i]) < 0.0 { n = -n }
                row.append(addLoftVertex(p, normal: n, color: color, params: params))
            }
            base.append(row)
        }
        for i in 0..<(count - 1) {
            for k in 0..<rings {
                let k1 = (k + 1) % rings
                let a = base[i][k]
                let b = base[i + 1][k]
                let c = base[i + 1][k1]
                let d = base[i][k1]
                addTriangle(a, b, c)
                addTriangle(a, c, d)
            }
        }
        if capStart {
            let cap = addLoftVertex(centers[0], normal: SIMD3<Float>(0, 0, -1), color: color, params: params)
            for k in 0..<rings {
                addTriangle(cap, base[0][(k + 1) % rings], base[0][k])
            }
        }
        if capEnd {
            let cap = addLoftVertex(centers[count - 1], normal: SIMD3<Float>(0, 0, 1), color: color, params: params)
            for k in 0..<rings {
                addTriangle(cap, base[count - 1][k], base[count - 1][(k + 1) % rings])
            }
        }
    }

    /// M32 smooth surface grid with shared normals; used for glass, curved
    /// shoulders and wrap-around lamp lenses.
    mutating func addM32Grid(
        _ rows: [[SIMD3<Float>]],
        color: SIMD3<Float>,
        params: SIMD4<Float>,
        hint: SIMD3<Float>
    ) {
        let rowCount = rows.count
        guard rowCount >= 2 else { return }
        let colCount = rows[0].count
        guard colCount >= 2 else { return }
        let hintN = simd_length_squared(hint) < 1.0e-10 ? SIMD3<Float>(0, 1, 0) : simd_normalize(hint)
        var normals = [[SIMD3<Float>]]()
        for i in 0..<rowCount {
            let ip = max(i - 1, 0)
            let inx = min(i + 1, rowCount - 1)
            var nrow: [SIMD3<Float>] = []
            for j in 0..<colCount {
                let jp = max(j - 1, 0)
                let jn = min(j + 1, colCount - 1)
                let du = rows[i][jn] - rows[i][jp]
                let dv = rows[inx][j] - rows[ip][j]
                var n = simd_cross(du, dv)
                if simd_length_squared(n) < 1.0e-10 { n = hintN } else { n = simd_normalize(n) }
                if simd_dot(n, hintN) < 0.0 { n = -n }
                nrow.append(n)
            }
            normals.append(nrow)
        }
        var base = [[UInt32]]()
        for i in 0..<rowCount {
            var row: [UInt32] = []
            for j in 0..<colCount {
                row.append(addLoftVertex(rows[i][j], normal: normals[i][j], color: color, params: params))
            }
            base.append(row)
        }
        for i in 0..<(rowCount - 1) {
            for j in 0..<(colCount - 1) {
                let a = rows[i][j]
                let b = rows[i][j + 1]
                let d = rows[i + 1][j]
                let n1 = simd_cross(b - a, d - a)
                let ia = base[i][j]
                let ib = base[i][j + 1]
                let ic = base[i + 1][j + 1]
                let id = base[i + 1][j]
                if simd_dot(n1, hintN) >= 0.0 {
                    addTriangle(ia, ib, ic)
                    addTriangle(ia, ic, id)
                } else {
                    addTriangle(ia, ic, ib)
                    addTriangle(ia, id, ic)
                }
            }
        }
    }

    /// M32 rounded-shoulder body shell with fender haunches.
    mutating func addM32BodyShell(car: M5CarBuild, kind: CarKind, axleZ: Float, bodyExponent: Float) {
        let L = car.L
        let hw = car.hw
        let R = car.R
        let zHull = car.zHull
        let bottom = car.bottom
        let lowerH = car.lowerH
        let bodyMidY = bottom + lowerH * 0.50
        let bodyRy = lowerH * 0.50
        let archCutR = R * 1.115
        var sectionZ: [Float] = [
            -L + 0.024, -L + 0.10, -zHull * 0.94, -zHull * 0.55, 0.0,
            zHull * 0.55, zHull * 0.94, L - 0.036
        ]
        for sz in [Float(-1.0), Float(1.0)] {
            for off in [Float(-1.08), Float(-0.55), 0.0, Float(0.55), Float(1.08)] {
                let z = sz * axleZ + off * archCutR
                if z > -zHull * 0.96 && z < zHull * 0.965 { sectionZ.append(z) }
            }
        }
        sectionZ.sort()
        var mergedZ: [Float] = []
        for z in sectionZ {
            if let last = mergedZ.last, abs(z - last) < 0.035 { continue }
            mergedZ.append(z)
        }
        let rings = 44
        let exp: Float = (kind == .pickup || kind == .van || kind == .suv || kind == .buggy) ? 0.36 : 0.40
        _ = bodyExponent
        var points = [[SIMD3<Float>]]()
        points.reserveCapacity(mergedZ.count)
        let threeBox = kind == .sedan || kind == .taxi || kind == .police
        // M34 damaged variants deform the shell points into real dents.
        let dentSites = M34DentRules.bodySites(
            kind: kind, L: L, hw: hw, bottom: bottom, lowerH: lowerH, R: R, variant: car.dented
        )
        for z in mergedZ {
            let endTaper = m32EndScale(z, L: L, zHull: zHull)
            let cy = (abs(z - (-L + 0.024)) < 0.001 || abs(z - (L - 0.036)) < 0.001) ? bodyMidY - 0.007 : bodyMidY
            let ry = bodyRy * (endTaper < 0.999 ? min(1.0, endTaper + 0.005) : 1.0)
            var ring: [SIMD3<Float>] = []
            ring.reserveCapacity(rings)
            for k in 0..<rings {
                let angle = Float(k) * (2.0 * Float.pi / Float(rings))
                let (u, v) = MeshBuilder.superRing(angle: angle, ra: 1.0, rb: 1.0, exponent: exp)
                // M33 hood/trunk taper: the top deck slopes down toward the nose and trunk while the sill stays level.
            let topTaper: Float = threeBox ? (0.90 + 0.10 * min(endTaper, 1.0)) : 1.0
            let y = cy + v * ry * (v > 0 ? topTaper : 1.0)
                let sideX = M32BodyCraft.bodySideX(
                    hw: hw, bottom: bottom, lowerH: lowerH, y: y, z: z,
                    axleZ: axleZ, wheelRadius: R
                )
                let basePoint = SIMD3<Float>(u * sideX * endTaper, y, z)
                ring.append(M34DentRules.deform(basePoint, sites: dentSites))
            }
            points.append(ring)
        }
        addM32ClosedLoft(points, color: car.paint, params: car.paintParams, capStart: true, capEnd: true)
    }

    /// M32 raised character crease along the curved body side.
    mutating func addM32CharacterLine(car: M5CarBuild, side: Float, axleZ: Float) {
        let hw = car.hw
        let bottom = car.bottom
        let lowerH = car.lowerH
        let zHull = car.zHull
        let y = bottom + lowerH * M32BodyCraft.characterLineFraction
        let cols = 15
        var rows = [[SIMD3<Float>]](repeating: [], count: 3)
        for row in 0..<3 {
            let dy: Float = row == 0 ? 0.019 : (row == 1 ? 0.0 : -0.019)
            let out: Float = row == 1 ? 0.013 : 0.002
            for j in 0..<cols {
                let t = Float(j) / Float(cols - 1)
                let z = zHull * 0.84 + (-zHull * 0.84 - zHull * 0.84) * t
                let yy = y + dy
                let endScale = m32EndScale(z, L: car.L, zHull: zHull)
                let x = M32BodyCraft.bodySideX(
                    hw: hw, bottom: bottom, lowerH: lowerH, y: yy, z: z,
                    axleZ: axleZ, wheelRadius: car.R, endScale: endScale
                ) + out
                rows[row].append(SIMD3<Float>(side * x, yy, z))
            }
        }
        addM32Grid(rows, color: car.paint, params: car.paintParams, hint: SIMD3<Float>(side, 0.20, 0.0))
    }

    /// M32 thin dark door seam that follows the curved body side.
    mutating func addM32SideSeam(
        car: M5CarBuild,
        side: Float,
        z: Float,
        axleZ: Float,
        y0: Float,
        y1: Float,
        vertical: Bool
    ) {
        let segs = 5
        for i in 0..<segs {
            let t0 = Float(i) / Float(segs)
            let t1 = Float(i + 1) / Float(segs)
            if vertical {
                let ya = y0 + (y1 - y0) * t0
                let yb = y0 + (y1 - y0) * t1
                let endScale = m32EndScale(z, L: car.L, zHull: car.zHull)
                let xa = M32BodyCraft.bodySideX(
                    hw: car.hw, bottom: car.bottom, lowerH: car.lowerH, y: ya, z: z,
                    axleZ: axleZ, wheelRadius: car.R, endScale: endScale
                ) + 0.004
                let xb = M32BodyCraft.bodySideX(
                    hw: car.hw, bottom: car.bottom, lowerH: car.lowerH, y: yb, z: z,
                    axleZ: axleZ, wheelRadius: car.R, endScale: endScale
                ) + 0.004
                addBeam(
                    SIMD3<Float>(side * xa, ya, z), SIMD3<Float>(side * xb, yb, z),
                    width: 0.006, thickness: 0.011,
                    color: car.paintDark, params: car.paintDarkParams
                )
            } else {
                let za = y0 + (y1 - y0) * t0
                let zb = y0 + (y1 - y0) * t1
                let ea = m32EndScale(za, L: car.L, zHull: car.zHull)
                let eb = m32EndScale(zb, L: car.L, zHull: car.zHull)
                let xa = M32BodyCraft.bodySideX(
                    hw: car.hw, bottom: car.bottom, lowerH: car.lowerH, y: z, z: za,
                    axleZ: axleZ, wheelRadius: car.R, endScale: ea
                ) + 0.004
                let xb = M32BodyCraft.bodySideX(
                    hw: car.hw, bottom: car.bottom, lowerH: car.lowerH, y: z, z: zb,
                    axleZ: axleZ, wheelRadius: car.R, endScale: eb
                ) + 0.004
                addBeam(
                    SIMD3<Float>(side * xa, z, za), SIMD3<Float>(side * xb, z, zb),
                    width: 0.011, thickness: 0.006,
                    color: car.paintDark, params: car.paintDarkParams
                )
            }
        }
    }

    /// M32 curved roof with crowned centre and tumblehome sides.
    mutating func addM32Roof(car: M5CarBuild, zFT: Float, zRT: Float, wT: Float, yRoof: Float) {
        let lo = min(zFT, zRT)
        let hi = max(zFT, zRT)
        guard hi - lo > 0.05 else { return }
        var sections: [ZLoftSection] = []
        let n = 7
        for i in 0..<n {
            let t = Float(i) / Float(n - 1)
            let z = lo + (hi - lo) * t
            let edge = sinf(Float.pi * t)
            // M34: real concave roof dip on damaged roof variants; the crown
            // sags and narrows instead of pasting a dent decal.
            let dip = M34DentRules.roofDip(z: z, L: car.L, variant: car.dented)
            let dipT = min(1.0, abs(dip) / max(M34DentRules.roofDepth, 0.001))
            let rx = wT * (0.88 + 0.12 * edge) * (1.0 - 0.10 * dipT)
            let cy = yRoof - 0.006 + 0.007 * edge + dip
            let ry: Float = 0.034 + 0.004 * edge
            sections.append(ZLoftSection(z: z, cx: 0, cy: cy, rx: rx, ry: ry, exponent: 0.62))
        }
        addZLoft(sections, ringCount: 28, color: car.paint, params: car.paintParams)
    }

    /// M32 greenhouse: curved roof, curved raked windshield and rear glass,
    /// sloped A/C pillars, flush B pillar and inset side glass.
    mutating func addM32Greenhouse(
        car: M5CarBuild,
        yBelt: Float,
        yRoof: Float,
        zFront: Float,
        zRear: Float,
        zFT: Float,
        zRT: Float,
        wB: Float,
        wT: Float,
        bPillarZ: Float? = nil,
        rearGlass: Bool = true
    ) {
        let cols = 7
        let rows = 3
        addM32Roof(car: car, zFT: zFT, zRT: zRT, wT: wT, yRoof: yRoof)
        // Curved windshield.
        var ws = [[SIMD3<Float>]]()
        for i in 0..<rows {
            let v = Float(i) / Float(rows - 1)
            var row: [SIMD3<Float>] = []
            for j in 0..<cols {
                let u = Float(j) / Float(cols - 1) * 2.0 - 1.0
                let bow = 1.0 - u * u
                let x = u * (wB * 0.90 * (1 - v) + wT * 0.93 * v)
                let y = yBelt + (yRoof - yBelt) * v + 0.022 * bow * sinf(Float.pi * v)
                let z = zFront + (zFT - zFront) * v + 0.035 * bow * (1.0 - 0.35 * v)
                row.append(SIMD3<Float>(x, y, z))
            }
            ws.append(row)
        }
        addM32Grid(ws, color: car.glass, params: car.glassParams, hint: simd_normalize(SIMD3<Float>(0, 0.5, 1)))
        // Sloped windshield frame: A pillars, header and cowl.
        for side in [Float(-1.0), Float(1.0)] {
            addBeam(
                SIMD3<Float>(side * (wB + 0.012), yBelt + 0.002, zFront - 0.006),
                SIMD3<Float>(side * (wT + 0.012), yRoof + 0.002, zFT + 0.010),
                width: 0.034, thickness: 0.058, color: car.paint, params: car.paintParams
            )
        }
        addBeam(
            SIMD3<Float>(-wT * 0.95, yRoof + 0.004, zFT + 0.012),
            SIMD3<Float>(wT * 0.95, yRoof + 0.004, zFT + 0.012),
            width: 0.028, thickness: 0.040, color: car.paint, params: car.paintParams
        )
        addBeam(
            SIMD3<Float>(-wB * 0.88, yBelt + 0.004, zFront + 0.006),
            SIMD3<Float>(wB * 0.88, yBelt + 0.004, zFront + 0.006),
            width: 0.018, thickness: 0.026, color: car.dark, params: car.darkParams
        )
        if rearGlass {
            var rw = [[SIMD3<Float>]]()
            for i in 0..<rows {
                let v = Float(i) / Float(rows - 1)
                var row: [SIMD3<Float>] = []
                for j in 0..<cols {
                    let u = Float(j) / Float(cols - 1) * 2.0 - 1.0
                    let bow = 1.0 - u * u
                    let x = u * (wB * 0.90 * (1 - v) + wT * 0.92 * v)
                    let y = yBelt + (yRoof - yBelt) * v + 0.015 * bow * sinf(Float.pi * v)
                    let z = zRear + (zRT - zRear) * v - 0.028 * bow * (1.0 - 0.30 * v)
                    row.append(SIMD3<Float>(x, y, z))
                }
                rw.append(row)
            }
            addM32Grid(rw, color: car.glass, params: car.glassParams, hint: simd_normalize(SIMD3<Float>(0, 0.5, -1)))
            for side in [Float(-1.0), Float(1.0)] {
                addBeam(
                    SIMD3<Float>(side * (wT + 0.012), yRoof + 0.002, zRT - 0.010),
                    SIMD3<Float>(side * (wB + 0.012), yBelt + 0.004, zRear + 0.010),
                    width: 0.034, thickness: 0.064, color: car.paint, params: car.paintParams
                )
            }
            addBeam(
                SIMD3<Float>(-wT * 0.94, yRoof + 0.004, zRT - 0.012),
                SIMD3<Float>(wT * 0.94, yRoof + 0.004, zRT - 0.012),
                width: 0.028, thickness: 0.042, color: car.paint, params: car.paintParams
            )
            addBeam(
                SIMD3<Float>(-wB * 0.88, yBelt + 0.006, zRear + 0.008),
                SIMD3<Float>(wB * 0.88, yBelt + 0.006, zRear + 0.008),
                width: 0.022, thickness: 0.028, color: car.paint, params: car.paintParams
            )
        }
        // M34 dark cabin interior behind the glass (seats, dash, shelf) so the
        // tinted panes show depth instead of a flat panel.
        let interiorDark = SIMD3<Float>(0.030, 0.029, 0.032)
        let interiorParams = SIMD4<Float>(0.02, 0.90, 0.0, 0.0)
        let cabinZ = (zFront + zRear) * 0.5
        let cabinW = max(min(wB, wT) - 0.16, 0.45)
        addRoundedBox(
            center: SIMD3<Float>(0, yBelt + 0.065, zFront - 0.14), size: SIMD3<Float>(cabinW * 1.75, 0.13, 0.24),
            roundness: 0.30, color: interiorDark * 1.35, params: interiorParams
        )
        for sx in [Float(-0.34), Float(0.34)] {
            addRoundedBox(
                center: SIMD3<Float>(cabinW * sx, yBelt + 0.16, cabinZ - 0.34), size: SIMD3<Float>(cabinW * 0.60, 0.42, 0.13),
                roundness: 0.34, color: interiorDark, params: interiorParams
            )
            addRoundedBox(
                center: SIMD3<Float>(cabinW * sx, yBelt + 0.055, cabinZ - 0.22), size: SIMD3<Float>(cabinW * 0.62, 0.10, 0.42),
                roundness: 0.30, color: interiorDark * 1.15, params: interiorParams
            )
        }
        addRoundedBox(
            center: SIMD3<Float>(0, yBelt + 0.15, cabinZ + 0.44), size: SIMD3<Float>(cabinW * 1.70, 0.34, 0.14),
            roundness: 0.30, color: interiorDark, params: interiorParams
        )
        addRoundedBox(
            center: SIMD3<Float>(0, yBelt + 0.40, cabinZ - 0.28), size: SIMD3<Float>(cabinW * 1.72, 0.035, 0.86),
            roundness: 0.30, color: SIMD3<Float>(0.045, 0.043, 0.046), params: interiorParams
        )
        // Side glass: one curved pane per side, tumblehome toward the roof.
        // M33: lighter reflective blue-grey side glass (flag 0 PBR, not the
        // flag-30 opaque black branch) with clear painted A/B/C pillars.
        // M34: flag 32 moves all car glass into the blended glass pass.
        // M34: real tinted side glass (flag 32 = blended glass pass with
        // Fresnel/env reflection) replacing the old opaque blue-grey pane.
        let sideGlassColor = SIMD3<Float>(0.070, 0.105, 0.150)
        let sideGlassParams = SIMD4<Float>(0.92, 0.030, 0.0, 32.0)
        let sideCols = 9
        for side in [Float(-1.0), Float(1.0)] {
            var grid = [[SIMD3<Float>]]()
            for i in 0..<rows {
                let v = Float(i) / Float(rows - 1)
                var row: [SIMD3<Float>] = []
                for j in 0..<sideCols {
                    let u = Float(j) / Float(sideCols - 1)
                    let zb = (zFront - 0.020) + ((zRear + 0.020) - (zFront - 0.020)) * u
                    let zt = (zFT + 0.025) + ((zRT - 0.020) - (zFT + 0.025)) * u
                    let z = zb + (zt - zb) * v
                    let yb = yBelt + 0.016
                    let yt = yRoof - 0.014
                    let y = yb + (yt - yb) * v
                    let xBase = wB + (wT - wB) * v
                    let bow = sinf(Float.pi * u) * sinf(Float.pi * v)
                    let x = xBase + 0.004 + 0.008 * bow
                    row.append(SIMD3<Float>(side * x, y, z))
                }
                grid.append(row)
            }
            addM32Grid(grid, color: sideGlassColor, params: sideGlassParams, hint: SIMD3<Float>(side, 0.18, 0.0))
            // Sloped A and C pillars follow the roof and belt corners.
            addBeam(
                SIMD3<Float>(side * (wB + 0.022), yBelt + 0.006, zFront - 0.008),
                SIMD3<Float>(side * (wT + 0.022), yRoof + 0.003, zFT + 0.014),
                width: 0.042, thickness: 0.052, color: car.paint, params: car.paintParams
            )
            addBeam(
                SIMD3<Float>(side * (wT + 0.022), yRoof + 0.003, zRT - 0.014),
                SIMD3<Float>(side * (wB + 0.022), yBelt + 0.006, zRear + 0.022),
                width: 0.042, thickness: 0.060, color: car.paint, params: car.paintParams
            )
            // Flush B pillar: thin strip in the tumblehome plane, not a box.
            let zBB = bPillarZ ?? (zFront + zRear) * 0.5
            let topMid = (zFT + zRT) * 0.5
            let zBT = topMid + ((zBB - (zFront + zRear) * 0.5) / max(abs(zFront - zRear), 0.01)) * (zFT - zRT) * 0.85
            addBeam(
                SIMD3<Float>(side * (wB + 0.024), yBelt + 0.010, zBB),
                SIMD3<Float>(side * (wT + 0.024), yRoof - 0.006, zBT),
                width: 0.048, thickness: 0.046, color: car.paint, params: car.paintParams
            )
            // Slim flush belt seal and roof rail seal (no proud rubber bars).
            addBeam(
                SIMD3<Float>(side * (wB + 0.006), yBelt + 0.010, zFront - 0.014),
                SIMD3<Float>(side * (wB + 0.006), yBelt + 0.010, zRear + 0.014),
                width: 0.021, thickness: 0.013, color: car.dark, params: car.darkParams
            )
            addBeam(
                SIMD3<Float>(side * (wT + 0.005), yRoof + 0.001, zFT + 0.018),
                SIMD3<Float>(side * (wT + 0.005), yRoof + 0.001, zRT - 0.018),
                width: 0.020, thickness: 0.012, color: car.dark, params: car.darkParams
            )
        }
    }

    /// M32 greenhouse callers pass `wT = wB * M32BodyCraft.tumblehomeRatio`
    /// so the roof narrows inside the belt line.
    /// M32 wrap-around rear lamp: rear face lens plus quarter-panel wrap,
    /// bezel, lens ribs and reverse lamp.
    mutating func addM32TailLamp(car: M5CarBuild, side: Float, y: Float, axleZ: Float) {
        let L = car.L
        let hw = car.hw
        let dark = car.dark
        let darkParams = car.darkParams
        let red = SIMD3<Float>(0.52, 0.040, 0.030)
        let redParams = SIMD4<Float>(0.05, 0.28, 0.20, 0.0)
        let redHot = SIMD3<Float>(0.72, 0.070, 0.045)
        let redHotParams = SIMD4<Float>(0.10, 0.22, 0.35, 0.0)
        let cx = side * hw * 0.62
        // Dark bezel on the rear face.
        addRoundedBox(
            center: SIMD3<Float>(cx, y, -(L - 0.018)),
            size: SIMD3<Float>(hw * 0.46, 0.165, 0.012), roundness: 0.32,
            color: dark, params: darkParams
        )
        // Red lens sits just proud of the bezel, inside the tail bound.
        addRoundedBox(
            center: SIMD3<Float>(cx, y, -(L - 0.013)),
            size: SIMD3<Float>(hw * 0.40, 0.120, 0.008), roundness: 0.34,
            color: red, params: redParams
        )
        // Lens detail: horizontal ribs and a reverse lamp segment.
        for dy in [Float(-0.030), Float(0.0), Float(0.030)] {
            addRoundedBox(
                center: SIMD3<Float>(cx + side * hw * 0.035, y + dy, -(L - 0.011)),
                size: SIMD3<Float>(hw * 0.24, 0.012, 0.005), roundness: 0.45,
                color: redHot, params: redHotParams
            )
        }
        let reverseX = cx - side * hw * 0.155
        addRoundedBox(
            center: SIMD3<Float>(reverseX, y - 0.004, -(L - 0.011)),
            size: SIMD3<Float>(0.078, 0.072, 0.006), roundness: 0.28,
            color: SIMD3<Float>(0.74, 0.72, 0.64), params: SIMD4<Float>(0.05, 0.32, 0.06, 0.0)
        )
        // Quarter-panel wrap: bezel grid then red lens grid following the side.
        let lampRows = 4
        let lampCols = 6
        var bezelRows = [[SIMD3<Float>]]()
        var lensRows = [[SIMD3<Float>]]()
        for i in 0..<lampRows {
            let v = Float(i) / Float(lampRows - 1) * 2.0 - 1.0
            var bRow: [SIMD3<Float>] = []
            var lRow: [SIMD3<Float>] = []
            for j in 0..<lampCols {
                let u = Float(j) / Float(lampCols - 1)
                let z = -L + 0.024 + 0.125 * u
                let taper = 1.0 - 0.25 * u
                let endScale = m32EndScale(z, L: L, zHull: car.zHull)
                let xBase = M32BodyCraft.bodySideX(
                    hw: hw, bottom: car.bottom, lowerH: car.lowerH,
                    y: y + v * 0.060 * taper, z: z,
                    axleZ: axleZ, wheelRadius: car.R, endScale: endScale
                )
                bRow.append(SIMD3<Float>(side * (xBase + 0.0025), y + v * 0.060 * taper, z))
                lRow.append(SIMD3<Float>(side * (xBase + 0.0045), y + v * 0.048 * taper, z))
            }
            bezelRows.append(bRow)
            lensRows.append(lRow)
        }
        addM32Grid(bezelRows, color: dark, params: darkParams, hint: SIMD3<Float>(side, 0.18, 0.0))
        addM32Grid(lensRows, color: redHot, params: redParams, hint: SIMD3<Float>(side, 0.18, 0.0))
    }

    /// M32 front bumper: shaped centre bar, corner wraps, valance, intakes
    /// and recessed front plate, all inside the nose bounds.
    mutating func addM32FrontBumper(car: M5CarBuild) {
        let L = car.L
        let hw = car.hw
        let bottom = car.bottom
        let y = bottom + 0.080
        addRoundedBox(
            center: SIMD3<Float>(0, y, L - 0.080),
            size: SIMD3<Float>(hw * 1.58, 0.150, 0.100), roundness: 0.52,
            color: car.paint, params: car.paintParams
        )
        for side in [Float(-1.0), Float(1.0)] {
            addRoundedBox(
                center: SIMD3<Float>(side * hw * 0.82, y, L - 0.108),
                size: SIMD3<Float>(0.16, 0.150, 0.150), roundness: 0.58,
                color: car.paint, params: car.paintParams
            )
            addRoundedBox(
                center: SIMD3<Float>(side * hw * 0.66, y + 0.008, L - 0.035),
                size: SIMD3<Float>(0.18, 0.060, 0.014), roundness: 0.45,
                color: car.dark, params: car.darkParams
            )
        }
        addRoundedBox(
            center: SIMD3<Float>(0, bottom + 0.022, L - 0.063),
            size: SIMD3<Float>(hw * 1.45, 0.050, 0.070), roundness: 0.50,
            color: car.dark, params: car.darkParams
        )
        addRoundedBox(
            center: SIMD3<Float>(0, y, L - 0.019),
            size: SIMD3<Float>(0.38, 0.135, 0.014), roundness: 0.35,
            color: car.dark, params: car.darkParams
        )
        addRoundedBox(
            center: SIMD3<Float>(0, y, L - 0.015),
            size: SIMD3<Float>(0.31, 0.100, 0.008), roundness: 0.28,
            color: car.cream, params: SIMD4<Float>(0.05, 0.52, 0.0, 0.0)
        )
    }

    /// M32 rear bumper: shaped bar, corner wraps, dark valance, diffuser,
    /// recessed plate pocket, plate and twin exhaust tips.
    mutating func addM32RearBumper(car: M5CarBuild) {
        let L = car.L
        let hw = car.hw
        let bottom = car.bottom
        let y = bottom + 0.080
        addRoundedBox(
            center: SIMD3<Float>(0, y, -(L - 0.070)),
            size: SIMD3<Float>(hw * 1.58, 0.150, 0.100), roundness: 0.52,
            color: car.paint, params: car.paintParams
        )
        for side in [Float(-1.0), Float(1.0)] {
            addRoundedBox(
                center: SIMD3<Float>(side * hw * 0.82, y, -(L - 0.092)),
                size: SIMD3<Float>(0.16, 0.150, 0.140), roundness: 0.58,
                color: car.paint, params: car.paintParams
            )
            addRoundedBox(
                center: SIMD3<Float>(side * hw * 0.48, bottom + 0.040, -(L - 0.030)),
                size: SIMD3<Float>(0.18, 0.095, 0.020), roundness: 0.35,
                color: car.dark, params: car.darkParams
            )
        }
        addRoundedBox(
            center: SIMD3<Float>(0, bottom + 0.018, -(L - 0.060)),
            size: SIMD3<Float>(hw * 1.42, 0.056, 0.078), roundness: 0.45,
            color: car.dark, params: car.darkParams
        )
        for i in -2...2 {
            addRoundedBox(
                center: SIMD3<Float>(Float(i) * hw * 0.22, bottom + 0.004, -(L - 0.028)),
                size: SIMD3<Float>(0.028, 0.034, 0.014), roundness: 0.40,
                color: car.dark, params: car.darkParams
            )
        }
        // M32 recessed plate pocket with dark backing, frame and cream plate.
        addRoundedBox(
            center: SIMD3<Float>(0, bottom + 0.155, -(L - 0.028)),
            size: SIMD3<Float>(0.48, 0.170, 0.012), roundness: 0.30,
            color: car.dark, params: car.darkParams
        )
        addRoundedBox(
            center: SIMD3<Float>(0, bottom + 0.155, -(L - 0.026)),
            size: SIMD3<Float>(0.402, 0.120, 0.010), roundness: 0.25,
            color: car.paintDark, params: car.paintDarkParams
        )
        addRoundedBox(
            center: SIMD3<Float>(0, bottom + 0.155, -(L - 0.022)),
            size: SIMD3<Float>(0.310, 0.098, 0.008), roundness: 0.24,
            color: car.cream, params: SIMD4<Float>(0.05, 0.52, 0.0, 0.0)
        )
        addRoundedBox(
            center: SIMD3<Float>(0, bottom + 0.244, -(L - 0.036)),
            size: SIMD3<Float>(0.26, 0.014, 0.026), roundness: 0.50,
            color: car.dark, params: car.darkParams
        )
        // Twin exhaust tips with a chrome ring and dark inner bore.
        for side in [Float(-1.0), Float(1.0)] {
            let ex = side * hw * 0.48
            addZLoft([
                ZLoftSection(z: -(L - 0.022), cx: ex, cy: bottom + 0.042, rx: 0.046, ry: 0.046, exponent: 1.0),
                ZLoftSection(z: -(L - 0.098), cx: ex, cy: bottom + 0.042, rx: 0.050, ry: 0.050, exponent: 1.0)
            ], ringCount: 16, color: car.chrome, params: car.chromeParams)
            addZLoft([
                ZLoftSection(z: -(L - 0.021), cx: ex, cy: bottom + 0.042, rx: 0.032, ry: 0.032, exponent: 1.0),
                ZLoftSection(z: -(L - 0.048), cx: ex, cy: bottom + 0.042, rx: 0.032, ry: 0.032, exponent: 1.0)
            ], ringCount: 14, color: SIMD3<Float>(0.012, 0.012, 0.014), params: car.darkParams)
        }
    }
}
