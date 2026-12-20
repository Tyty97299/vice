import Foundation
import simd

// M35 car exterior builders shared by the app renderer and snapshot harness:
// solid closed roof shell with lining, real curved pillars, flush glass,
// clear reflector headlights, a one-piece damaged bumper cover and a broken
// lamp with an exposed bowl, bulb and chipped lens.

extension MeshBuilder {
    // MARK: - M35 closed roof and greenhouse

    /// Tapered curved pillar with a bevelled rectangular section. Rings are
    /// closed, so pillars join the roof rail, belt line and glass cleanly and
    /// never read as bare tubes.
    mutating func addM35Pillar(
        car: M5CarBuild, side: Float,
        base: SIMD3<Float>, top: SIMD3<Float>,
        baseWidth: Float, topWidth: Float,
        baseThick: Float, topThick: Float,
        bow: Float = 0.006
    ) {
        let stations = 6
        let delta = top - base
        let tangent = simd_length_squared(delta) > 1.0e-8 ? simd_normalize(delta) : SIMD3<Float>(0, 1, 0)
        let nAxis = simd_normalize(SIMD3<Float>(side, 0.18, 0.0))
        var widthAxis = simd_cross(nAxis, tangent)
        if simd_length_squared(widthAxis) < 1.0e-8 {
            widthAxis = SIMD3<Float>(0, 0, 1)
        } else {
            widthAxis = simd_normalize(widthAxis)
        }
        // Make the width axis point mostly along Z so the pillar section
        // stays wide along the window edge.
        if abs(widthAxis.z) < 0.45 {
            widthAxis = simd_normalize(simd_cross(tangent, nAxis))
            if abs(widthAxis.z) < 0.45 { widthAxis = SIMD3<Float>(0, 0, 1) }
        }
        var rings: [[SIMD3<Float>]] = []
        for i in 0..<stations {
            let t = Float(i) / Float(stations - 1)
            let w = (baseWidth + (topWidth - baseWidth) * t) * 0.5
            let th = (baseThick + (topThick - baseThick) * t) * 0.5
            var c = base + delta * t
            c += SIMD3<Float>(side * bow * sinf(Float.pi * t), 0.004 * sinf(Float.pi * t), 0.0)
            let profile: [(Float, Float)] = [
                (w, th * 0.36), (w * 0.36, th), (-w * 0.36, th), (-w, th * 0.36),
                (-w, -th * 0.36), (-w * 0.36, -th), (w * 0.36, -th), (w, -th * 0.36)
            ]
            var ring: [SIMD3<Float>] = []
            for (a, b) in profile {
                ring.append(c + widthAxis * a + nAxis * b)
            }
            rings.append(ring)
        }
        addM32ClosedLoft(rings, color: car.paint, params: car.paintParams, capStart: true, capEnd: true)
    }

    /// Solid roof shell: crowned top skin, tumblehome roof rails, front and
    /// rear headers, and a dark roof lining under the panel. The dent dip is
    /// applied to both skin and lining so damaged roofs stay closed.
    mutating func addM35RoofShell(
        car: M5CarBuild, zFT: Float, zRT: Float, wT: Float, yRoof: Float, yBelt: Float
    ) {
        let lo = min(zFT, zRT)
        let hi = max(zFT, zRT)
        guard hi - lo > 0.08 else { return }
        let rows = 9
        let cols = 13
        let liningColor = SIMD3<Float>(0.105, 0.100, 0.096)
        let liningParams = SIMD4<Float>(0.0, 0.94, 0.0, 0.0)

        // Top skin.
        var topGrid: [[SIMD3<Float>]] = []
        for i in 0..<rows {
            let t = Float(i) / Float(rows - 1)
            var row: [SIMD3<Float>] = []
            for j in 0..<cols {
                let u = Float(j) / Float(cols - 1) * 2.0 - 1.0
                row.append(M35RoofRules.roofPoint(
                    u: u, t: t, zFT: zFT, zRT: zRT, wT: wT, yRoof: yRoof,
                    L: car.L, variant: car.dented
                ))
            }
            topGrid.append(row)
        }
        addM32Grid(topGrid, color: car.paint, params: car.paintParams, hint: SIMD3<Float>(0, 1, 0))

        // Underside lining, inset and lower than the skin.
        let insetZ = min(0.045, (hi - lo) * 0.12)
        var lowerGrid: [[SIMD3<Float>]] = []
        for i in 0..<rows {
            let t = Float(i) / Float(rows - 1)
            let z = (lo + insetZ) + ((hi - insetZ) - (lo + insetZ)) * t
            var row: [SIMD3<Float>] = []
            for j in 0..<cols {
                let u = Float(j) / Float(cols - 1) * 2.0 - 1.0
                let dip = M34DentRules.roofDip(z: z, L: car.L, variant: car.dented)
                let x = u * wT * M35RoofRules.roofScale(t: t) * 0.93
                let y = yRoof + M35RoofRules.roofEdgeLift(t: t)
                    + M35RoofRules.roofCenterCrown(u: u * 0.93) - 0.032 + dip
                row.append(SIMD3<Float>(x, y, z))
            }
            lowerGrid.append(row)
        }
        addM32Grid(lowerGrid, color: liningColor, params: liningParams, hint: SIMD3<Float>(0, -1, 0))

        // Painted roof rails wrapping the edge skin to the lining.
        for side in [Float(-1.0), Float(1.0)] {
            var rail: [[SIMD3<Float>]] = []
            for i in 0..<rows {
                let t = Float(i) / Float(rows - 1)
                let p = M35RoofRules.roofPoint(
                    u: side, t: t, zFT: zFT, zRT: zRT, wT: wT, yRoof: yRoof,
                    L: car.L, variant: car.dented
                )
                let outer = SIMD3<Float>(p.x + side * 0.006, p.y - 0.016, p.z)
                let inner = SIMD3<Float>(p.x * 0.93, p.y - 0.032, p.z)
                rail.append([p, outer, inner])
            }
            addM32Grid(rail, color: car.paint, params: car.paintParams, hint: SIMD3<Float>(side, 0.25, 0))
        }

        // Front and rear roof headers close the remaining edges.
        for z in [lo, hi] {
            let t: Float = z == lo ? 0.0 : 1.0
            let outward: Float = z == lo ? -1.0 : 1.0
            var header: [[SIMD3<Float>]] = []
            for j in 0..<cols {
                let u = Float(j) / Float(cols - 1) * 2.0 - 1.0
                let p = M35RoofRules.roofPoint(
                    u: u, t: t, zFT: zFT, zRT: zRT, wT: wT, yRoof: yRoof,
                    L: car.L, variant: car.dented
                )
                let outer = SIMD3<Float>(p.x * 0.985, p.y - 0.016, p.z + outward * 0.004)
                let inner = SIMD3<Float>(p.x * 0.93, p.y - 0.032, p.z - outward * 0.006)
                header.append([p, outer, inner])
            }
            addM32Grid(header, color: car.paint, params: car.paintParams, hint: SIMD3<Float>(0, 0, outward))
        }
        _ = yBelt
    }

    /// M35 greenhouse: closed roof, raked windshield and rear glass flush in
    /// curved pillars, divided side glass, slim seals and a cabin interior
    /// that stays below the headliner. Every cabin car calls this.
    mutating func addM35Greenhouse(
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
        let lo = min(zFT, zRT)
        let hi = max(zFT, zRT)
        guard hi - lo > 0.08, zFront > hi - 0.05, zFront > zRear else { return }
        addM35RoofShell(car: car, zFT: zFT, zRT: zRT, wT: wT, yRoof: yRoof, yBelt: yBelt)

        let frontTop = M35RoofRules.roofPoint(
            u: 0.0, t: 1.0, zFT: zFT, zRT: zRT, wT: wT, yRoof: yRoof, L: car.L, variant: car.dented
        )
        let rearTop = M35RoofRules.roofPoint(
            u: 0.0, t: 0.0, zFT: zFT, zRT: zRT, wT: wT, yRoof: yRoof, L: car.L, variant: car.dented
        )
        let zF = hi
        let zR = lo

        // Curved windshield.
        var ws: [[SIMD3<Float>]] = []
        let wsRows = 4
        let wsCols = 9
        for i in 0..<wsRows {
            let v = Float(i) / Float(wsRows - 1)
            var row: [SIMD3<Float>] = []
            for j in 0..<wsCols {
                let xf = Float(j) / Float(wsCols - 1) * 2.0 - 1.0
                let bow = 1.0 - xf * xf
                let x = xf * (wB * 0.90 * (1.0 - v) + wT * 0.92 * v)
                let yBase = yBelt + 0.012
                let yTop = frontTop.y - 0.014
                let y = yBase + (yTop - yBase) * v + 0.020 * bow * sinf(Float.pi * v)
                let z = (zFront - 0.010) + ((zF + 0.006) - (zFront - 0.010)) * v
                    + 0.020 * bow * (1.0 - 0.5 * v)
                row.append(SIMD3<Float>(x, y, z))
            }
            ws.append(row)
        }
        addM32Grid(ws, color: car.glass, params: car.glassParams, hint: simd_normalize(SIMD3<Float>(0, 0.45, 1)))

        if rearGlass {
            let zBackBase = zRear + 0.006
            var rw: [[SIMD3<Float>]] = []
            let rows = 4
            let cols = 9
            for i in 0..<rows {
                let v = Float(i) / Float(rows - 1)
                var row: [SIMD3<Float>] = []
                for j in 0..<cols {
                    let xr = Float(j) / Float(cols - 1) * 2.0 - 1.0
                    let bow = 1.0 - xr * xr
                    let x = xr * (wB * 0.90 * (1.0 - v) + wT * 0.92 * v)
                    let yBase = yBelt + 0.014
                    let yTop = rearTop.y - 0.014
                    let y = yBase + (yTop - yBase) * v + 0.016 * bow * sinf(Float.pi * v)
                    let z = zBackBase + ((zR - 0.006) - zBackBase) * v
                        - 0.016 * bow * (1.0 - 0.5 * v)
                    row.append(SIMD3<Float>(x, y, z))
                }
                rw.append(row)
            }
            addM32Grid(rw, color: car.glass, params: car.glassParams, hint: simd_normalize(SIMD3<Float>(0, 0.45, -1)))
            // Rear header trim joins the C pillars and roof shell.
            addBeam(
                SIMD3<Float>(-wT * 0.90, rearTop.y - 0.026, zR - 0.004),
                SIMD3<Float>(wT * 0.90, rearTop.y - 0.026, zR - 0.004),
                width: 0.030, thickness: 0.036, color: car.paint, params: car.paintParams
            )
        }

        // Front roof header trim.
        addBeam(
            SIMD3<Float>(-wT * 0.90, frontTop.y - 0.012, zF + 0.004),
            SIMD3<Float>(wT * 0.90, frontTop.y - 0.012, zF + 0.004),
            width: 0.032, thickness: 0.038, color: car.paint, params: car.paintParams
        )

        // Pillar and glass layout along the side.
        let beltFrontZ = zFront - 0.030
        let beltRearZ = zRear + 0.030
        let roofFrontZ = zFT + 0.036
        let roofRearZ = zRT - 0.030
        let sideSpan = max(beltFrontZ - beltRearZ, 0.05)
        var bFraction: Float = 0.5
        if let bZ = bPillarZ {
            bFraction = min(max((beltFrontZ - bZ) / sideSpan, 0.30), 0.68)
        }
        let sideGlassColor = SIMD3<Float>(0.070, 0.105, 0.150)
        let sideGlassParams = SIMD4<Float>(0.92, 0.030, 0.0, 32.0)
        for side in [Float(-1.0), Float(1.0)] {
            // A pillar from belt to the roof front corner.
            let aBase = SIMD3<Float>(side * (wB + 0.010), yBelt + 0.006, beltFrontZ + 0.004)
            let aTop = SIMD3<Float>(side * wT * 0.985, frontTop.y - 0.006, zF + 0.002)
            addM35Pillar(
                car: car, side: side, base: aBase, top: aTop,
                baseWidth: 0.082, topWidth: 0.092, baseThick: 0.046, topThick: 0.034, bow: 0.007
            )
            // C pillar from the roof rear corner to the belt.
            let cTop = SIMD3<Float>(side * wT * 0.985, rearTop.y - 0.006, zR - 0.002)
            let cBase = SIMD3<Float>(side * (wB + 0.010), yBelt + 0.008, beltRearZ - 0.004)
            addM35Pillar(
                car: car, side: side, base: cBase, top: cTop,
                baseWidth: 0.090, topWidth: 0.098, baseThick: 0.050, topThick: 0.036, bow: 0.006
            )
            // B pillar in the tumblehome plane.
            let bBeltZ = beltFrontZ + (beltRearZ - beltFrontZ) * bFraction
            let bRoofZ = roofFrontZ + (roofRearZ - roofFrontZ) * bFraction
            let bBase = SIMD3<Float>(side * (wB + 0.008), yBelt + 0.010, bBeltZ)
            let bTopY = yRoof + M35RoofRules.roofCenterCrown(u: 0.93) * 0.85
            let bTop = SIMD3<Float>(side * wT * 0.985, bTopY, bRoofZ)
            addM35Pillar(
                car: car, side: side, base: bBase, top: bTop,
                baseWidth: 0.060, topWidth: 0.066, baseThick: 0.040, topThick: 0.030, bow: 0.003
            )
            // Flush side glass panes, front and rear of the B pillar.
            func addPane(_ u0: Float, _ u1: Float) {
                guard u1 - u0 > 0.06 else { return }
                var pane: [[SIMD3<Float>]] = []
                let vRows = 4
                let uCols = 6
                for i in 0..<vRows {
                    let v = Float(i) / Float(vRows - 1)
                    var row: [SIMD3<Float>] = []
                    for j in 0..<uCols {
                        let u = u0 + (u1 - u0) * Float(j) / Float(uCols - 1)
                        let zb = beltFrontZ + (beltRearZ - beltFrontZ) * u
                        let zt = roofFrontZ + (roofRearZ - roofFrontZ) * u
                        let z = zb + (zt - zb) * v
                        let edgeScale = M35RoofRules.roofScale(t: 1.0 - u)
                        let yb = yBelt + 0.014
                        let yt = yRoof + M35RoofRules.roofCenterCrown(u: 0.93) * 0.92 - 0.022
                        let y = yb + (yt - yb) * v
                        let xBase = wB * 0.985 + (wT * edgeScale - wB * 0.985) * v
                        let bow = sinf(Float.pi * min(max((u - u0) / max(u1 - u0, 0.001), 0.0), 1.0))
                            * sinf(Float.pi * v)
                        let x = xBase + 0.002 + 0.004 * bow
                        row.append(SIMD3<Float>(side * x, y, z))
                    }
                    pane.append(row)
                }
                addM32Grid(pane, color: sideGlassColor, params: sideGlassParams, hint: SIMD3<Float>(side, 0.18, 0.0))
            }
            let gap: Float = 0.024
            addPane(0.020, bFraction - gap)
            addPane(bFraction + gap, 0.980)

            // Slim dark belt seal and roof rail seal (flush, not proud bars).
            addBeam(
                SIMD3<Float>(side * (wB + 0.004), yBelt + 0.012, beltFrontZ + 0.010),
                SIMD3<Float>(side * (wB + 0.004), yBelt + 0.012, beltRearZ - 0.010),
                width: 0.018, thickness: 0.012, color: car.dark, params: car.darkParams
            )
            addBeam(
                SIMD3<Float>(side * (wT * 0.985 + 0.003), frontTop.y - 0.010, zF - 0.010),
                SIMD3<Float>(side * (wT * 0.985 + 0.003), rearTop.y - 0.010, zR + 0.010),
                width: 0.016, thickness: 0.012, color: car.dark, params: car.darkParams
            )
        }

        // Dark cabin interior behind the glass: dash, seat backs, cushions and
        // a rear shelf. Every part stays well below the headliner.
        let interiorDark = SIMD3<Float>(0.032, 0.031, 0.034)
        let interiorParams = SIMD4<Float>(0.02, 0.90, 0.0, 0.0)
        let cabinZ = (zFront + zRear) * 0.5
        let cabinW = max(min(wB, wT) - 0.16, 0.42)
        let seatZ = min(cabinZ - 0.18, zRear + (zFront - zRear) * 0.42)
        let seatLimitY = min(yRoof - 0.24, yBelt + 0.18)
        addRoundedBox(
            center: SIMD3<Float>(0, yBelt + 0.035, zFront - 0.16), size: SIMD3<Float>(cabinW * 1.62, 0.075, 0.20),
            roundness: 0.30, color: interiorDark * 1.35, params: interiorParams
        )
        for sx in [Float(-0.34), Float(0.34)] {
            addRoundedBox(
                center: SIMD3<Float>(cabinW * sx, min(yBelt + 0.085, seatLimitY), seatZ - 0.22),
                size: SIMD3<Float>(cabinW * 0.54, 0.22, 0.11), roundness: 0.34,
                color: interiorDark, params: interiorParams
            )
            addRoundedBox(
                center: SIMD3<Float>(cabinW * sx, yBelt + 0.028, seatZ - 0.10),
                size: SIMD3<Float>(cabinW * 0.58, 0.058, 0.38), roundness: 0.30,
                color: interiorDark * 1.15, params: interiorParams
            )
        }
        addRoundedBox(
            center: SIMD3<Float>(0, yBelt + 0.062, zRear + (zFront - zRear) * 0.23),
            size: SIMD3<Float>(cabinW * 1.58, 0.18, 0.11), roundness: 0.30,
            color: interiorDark, params: interiorParams
        )
    }

    // MARK: - M35 headlights

    /// One shared headlight: dark bezel and housing, two concave reflector
    /// bowls, a bulb, a slim lit LED bar and a clear outer lens (flag 34).
    mutating func addM35HeadlightCluster(car: M5CarBuild, side: Float, y: Float, L: Float) {
        let hw = car.hw
        let lampX = side * hw * 0.70
        let housing = M35HeadlightRules.housingColor
        let housingParams = SIMD4<Float>(0.18, 0.66, 0.0, 0.0)
        let innerBlack = SIMD3<Float>(0.010, 0.012, 0.015)
        let innerParams = SIMD4<Float>(0.05, 0.90, 0.0, 0.0)
        let reflector = M35HeadlightRules.reflectorColor
        let reflectorParams = SIMD4<Float>(0.52, 0.34, 0.0, 0.0)
        let lensColor = M35HeadlightRules.lensColor
        let lensParams = SIMD4<Float>(0.06, 0.06, 0.0, M35HeadlightRules.lensFlag)

        // Dark bezel and housing recess.
        addRoundedBox(
            center: SIMD3<Float>(lampX, y, L - 0.026), size: SIMD3<Float>(0.350, 0.142, 0.046),
            roundness: 0.36, color: housing, params: housingParams
        )
        addRoundedBox(
            center: SIMD3<Float>(lampX, y, L - 0.011), size: SIMD3<Float>(0.310, 0.110, 0.020),
            roundness: 0.24, color: innerBlack, params: innerParams
        )
        // Two concave reflector bowls (open-looking lofted dishes).
        for offset in [Float(-0.064), Float(0.064)] {
            let cx = lampX + offset
            let cy = y + 0.006
            addZLoft([
                ZLoftSection(z: L - 0.020, cx: cx, cy: cy, rx: 0.012, ry: 0.012, exponent: 1.0),
                ZLoftSection(z: L - 0.013, cx: cx, cy: cy, rx: 0.030, ry: 0.030, exponent: 1.0),
                ZLoftSection(z: L - 0.006, cx: cx, cy: cy, rx: 0.043, ry: 0.041, exponent: 1.0),
                ZLoftSection(z: L - 0.002, cx: cx, cy: cy, rx: 0.046, ry: 0.044, exponent: 1.0)
            ], ringCount: 18, color: reflector, params: reflectorParams)
            // Dark projector core and bulb in the middle of each bowl.
            // Kept flush so the cluster stays inside L + 0.01.
            addEllipsoid(
                center: SIMD3<Float>(cx, cy, L - 0.004), radii: SIMD3<Float>(0.017, 0.017, 0.008),
                rings: 5, sectors: 10, color: innerBlack, params: innerParams
            )
            addEllipsoid(
                center: SIMD3<Float>(cx, cy, L - 0.001), radii: SIMD3<Float>(0.011, 0.011, 0.008),
                rings: 5, sectors: 10, color: SIMD3<Float>(0.95, 0.90, 0.78),
                params: SIMD4<Float>(0.0, 0.20, M35HeadlightRules.bulbEmission, 0.0)
            )
        }
        // Slim lit LED shape: two horizontal blades under the bowls.
        for offset in [Float(-0.060), Float(0.060)] {
            addRoundedBox(
                center: SIMD3<Float>(lampX + offset, y - 0.042, L),
                size: SIMD3<Float>(0.096, 0.015, 0.010), roundness: 0.48,
                color: SIMD3<Float>(1.00, 0.92, 0.76),
                params: SIMD4<Float>(0.0, 0.22, M35HeadlightRules.ledEmission, 0.0)
            )
        }
        // Clear outer lens, drawn transparent on Medium/High (flag 34).
        addRoundedBox(
            center: SIMD3<Float>(lampX, y, L + 0.003), size: SIMD3<Float>(0.322, 0.112, 0.012),
            roundness: 0.32, color: lensColor, params: lensParams
        )
    }

    /// M35 broken headlight prototype (scaled into the car lamp socket):
    /// housing, two bowls, bulb, LED bar, chipped clear lens shards and dark
    /// crack lines. No chrome blobs.
    mutating func addM35BrokenLamp() {
        // M36: lighter housing and inner recess so a broken lamp reads as
        // damaged chrome instead of a black hole in the fender.
        let housing = SIMD3<Float>(0.10, 0.11, 0.13)
        let housingParams = SIMD4<Float>(0.08, 0.62, 0.0, 0.0)
        let black = SIMD3<Float>(0.055, 0.060, 0.070)
        let blackParams = SIMD4<Float>(0.04, 0.72, 0.0, 0.0)
        let reflector = SIMD3<Float>(0.20, 0.225, 0.26)
        let reflectorParams = SIMD4<Float>(0.52, 0.34, 0.0, 0.0)
        let lens = SIMD3<Float>(0.62, 0.72, 0.80)
        let lensParams = SIMD4<Float>(0.06, 0.06, 0.0, M35HeadlightRules.lensFlag)
        let crack = SIMD3<Float>(0.70, 0.78, 0.86)
        let crackParams = SIMD4<Float>(0.10, 0.18, 0.02, 0.0)

        // Housing and dark inner recess.
        addRoundedBox(
            center: SIMD3<Float>(0.0, 0.0, -0.014), size: SIMD3<Float>(0.84, 0.56, 0.16),
            roundness: 0.28, color: housing, params: housingParams
        )
        addRoundedBox(
            center: SIMD3<Float>(0.0, 0.0, 0.052), size: SIMD3<Float>(0.76, 0.48, 0.060),
            roundness: 0.20, color: black, params: blackParams
        )
        // Two reflector bowls with bulbs.
        for sx in [Float(-0.18), Float(0.19)] {
            addZLoft([
                ZLoftSection(z: 0.058, cx: sx, cy: 0.02, rx: 0.030, ry: 0.030, exponent: 1.0),
                ZLoftSection(z: 0.072, cx: sx, cy: 0.02, rx: 0.092, ry: 0.092, exponent: 1.0),
                ZLoftSection(z: 0.090, cx: sx, cy: 0.02, rx: 0.150, ry: 0.150, exponent: 1.0),
                ZLoftSection(z: 0.100, cx: sx, cy: 0.02, rx: 0.162, ry: 0.162, exponent: 1.0)
            ], ringCount: 20, color: reflector, params: reflectorParams)
            addEllipsoid(
                center: SIMD3<Float>(sx, 0.02, 0.104), radii: SIMD3<Float>(0.060, 0.060, 0.022),
                rings: 6, sectors: 12, color: black * 1.8, params: blackParams
            )
            addEllipsoid(
                center: SIMD3<Float>(sx, 0.02, 0.110), radii: SIMD3<Float>(0.036, 0.036, 0.020),
                rings: 5, sectors: 10, color: SIMD3<Float>(0.94, 0.90, 0.78),
                params: SIMD4<Float>(0.0, 0.20, 3.6, 0.0)
            )
        }
        // LED bar and dark bezel lip.
        for offset in [Float(-0.18), Float(0.18)] {
            addRoundedBox(
                center: SIMD3<Float>(offset, -0.155, 0.106), size: SIMD3<Float>(0.26, 0.045, 0.030),
                roundness: 0.45, color: SIMD3<Float>(1.0, 0.92, 0.76),
                params: SIMD4<Float>(0.0, 0.22, 4.0, 0.0)
            )
        }
        // Chipped clear lens shards around a missing lower-centre piece.
        func lensShard(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>) {
            let zLens: Float = 0.122
            let p0 = SIMD3<Float>(a.x, a.y, zLens)
            let p1 = SIMD3<Float>(b.x, b.y, zLens)
            let p2 = SIMD3<Float>(c.x, c.y, zLens)
            let n = simd_normalize(simd_cross(p1 - p0, p2 - p0))
            let i0 = addLoftVertex(p0, normal: n, color: lens, params: lensParams)
            let i1 = addLoftVertex(p1, normal: n, color: lens, params: lensParams)
            let i2 = addLoftVertex(p2, normal: n, color: lens, params: lensParams)
            addTriangle(i0, i1, i2)
        }
        lensShard(SIMD3<Float>(-0.37, 0.22, 0), SIMD3<Float>(-0.04, 0.23, 0), SIMD3<Float>(-0.36, -0.02, 0))
        lensShard(SIMD3<Float>(0.37, 0.22, 0), SIMD3<Float>(0.06, 0.23, 0), SIMD3<Float>(0.37, 0.00, 0))
        lensShard(SIMD3<Float>(-0.36, -0.22, 0), SIMD3<Float>(-0.13, -0.21, 0), SIMD3<Float>(-0.34, -0.03, 0))
        lensShard(SIMD3<Float>(0.36, -0.22, 0), SIMD3<Float>(0.12, -0.21, 0), SIMD3<Float>(0.35, -0.02, 0))
        lensShard(SIMD3<Float>(-0.03, 0.22, 0), SIMD3<Float>(0.05, 0.22, 0), SIMD3<Float>(0.01, 0.17, 0))
        // Chipped edge slivers around the missing wedge.
        lensShard(SIMD3<Float>(-0.12, -0.21, 0), SIMD3<Float>(-0.05, -0.16, 0), SIMD3<Float>(-0.15, -0.11, 0))
        lensShard(SIMD3<Float>(0.11, -0.21, 0), SIMD3<Float>(0.04, -0.17, 0), SIMD3<Float>(0.13, -0.12, 0))
        lensShard(SIMD3<Float>(0.04, -0.17, 0), SIMD3<Float>(-0.05, -0.16, 0), SIMD3<Float>(0.00, -0.08, 0))
        // Crack lines radiating across the surviving lens shards.
        let impact = SIMD3<Float>(0.01, -0.05, 0.124)
        let crackTips: [(Float, Float)] = [(-0.33, 0.17), (-0.28, -0.14), (0.31, 0.15), (0.29, -0.15), (0.02, 0.19), (0.00, -0.19)]
        for tip in crackTips {
            addBeam(
                impact, SIMD3<Float>(tip.0, tip.1, 0.124),
                width: 0.013, thickness: 0.006, color: crack, params: crackParams
            )
        }
        for k in 0..<3 {
            let a = Float(k) * 2.09 + 0.35
            addBeam(
                impact + SIMD3<Float>(cosf(a) * 0.07, sinf(a) * 0.07, 0.124),
                impact + SIMD3<Float>(cosf(a + 0.45) * 0.15, sinf(a + 0.45) * 0.15, 0.124),
                width: 0.010, thickness: 0.005, color: crack * 0.9, params: crackParams
            )
        }
    }

    // MARK: - M35 one-piece damaged bumper cover

    /// M35 damaged bumper cover: one continuous wrap-around grid from the
    /// left fender corner across the nose to the right fender corner. A ragged
    /// tear reveals a dark recessed cavity and slats. No side wings, loose rim
    /// beams or mounting tabs.
    mutating func addM35HangingBumper() {
        let cover = SIMD3<Float>(0.075, 0.080, 0.090)
        let coverParams = SIMD4<Float>(0.10, 0.84, 0.0, 0.0)
        let recess = SIMD3<Float>(0.008, 0.009, 0.012)
        let recessParams = SIMD4<Float>(0.03, 0.92, 0.0, 0.0)
        let steel = SIMD3<Float>(0.075, 0.080, 0.090)
        let steelParams = SIMD4<Float>(0.36, 0.60, 0.0, 0.0)
        let plateColor = SIMD3<Float>(0.74, 0.72, 0.66)
        let plateParams = SIMD4<Float>(0.05, 0.56, 0.0, 0.0)

        let cols = M35BumperRules.coverColumns
        let rows = M35BumperRules.coverRows
        func point(_ i: Int, _ j: Int) -> SIMD3<Float> {
            let v = Float(i) / Float(rows - 1)
            let t = Float(j) / Float(cols - 1)
            let u = -1.20 + 2.40 * t
            var p = M35BumperRules.shellPoint(u: u, v: v)
            let hit = expf(-powf((u - 0.38) / 0.30, 2.0))
            // Crumple near the hit corner (positive u).
            p.y -= 0.026 * hit * (0.35 + v)
            p.y += 0.010 * sinf(u * 7.0 + v * 5.0) * hit
            let crease = 0.005 * sinf(u * 11.0 + v * 6.0) * (1.0 - 0.4 * min(abs(u), 1.0))
            p.z += crease
            if i == 0 { p.y += 0.006 }
            if i == rows - 1 { p.y -= 0.010 * hit }
            return p
        }
        func torn(_ i: Int, _ j: Int) -> Bool {
            let v = Float(i) / Float(rows - 1)
            let t = Float(j) / Float(cols - 1)
            let u = -1.20 + 2.40 * t
            let vMin = 0.28 + 0.06 * sinf(u * 17.0 + 0.5)
            let vMax = 0.80 + 0.05 * sinf(u * 11.0 + 1.3)
            let uMin = M35BumperRules.tornMinU + 0.05 * sinf(v * 9.0)
            let uMax = M35BumperRules.tornMaxU + 0.04 * sinf(v * 13.0 + 0.8)
            return u > uMin && u < uMax && v > vMin && v < vMax
        }
        var base: UInt32 = 0
        for i in 0..<rows {
            for j in 0..<cols {
                let p = point(i, j)
                let pu = point(i, max(j - 1, 0))
                let nu = point(i, min(j + 1, cols - 1))
                let pv = point(max(i - 1, 0), j)
                let nv = point(min(i + 1, rows - 1), j)
                var n = simd_cross(nu - pu, nv - pv)
                if simd_length_squared(n) < 1.0e-10 { n = SIMD3<Float>(0, 0, 1) } else { n = simd_normalize(n) }
                if n.z < 0.0 { n = -n }
                let index = addLoftVertex(p, normal: n, color: cover, params: coverParams)
                if i == 0 && j == 0 { base = index }
            }
        }
        for i in 0..<(rows - 1) {
            for j in 0..<(cols - 1) {
                if torn(i, j) || torn(i + 1, j) || torn(i, j + 1) || torn(i + 1, j + 1) { continue }
                let a = base + UInt32(i * cols + j)
                let b = base + UInt32(i * cols + j + 1)
                let c = base + UInt32((i + 1) * cols + j + 1)
                let d = base + UInt32((i + 1) * cols + j)
                // Face +Z; select winding so the visible front faces forward.
                addTriangle(a, c, b)
                addTriangle(a, d, c)
            }
        }
        // Dark recessed cavity and fixed horizontal slats behind the tear.
        addRoundedBox(
            center: SIMD3<Float>(0.205, -0.006, 0.047), size: SIMD3<Float>(0.46, 0.112, 0.022),
            roundness: 0.24, color: recess, params: recessParams
        )
        for gy in [Float(-0.032), Float(0.0), Float(0.032)] {
            addRoundedBox(
                center: SIMD3<Float>(0.205, gy, 0.059), size: SIMD3<Float>(0.38, 0.010, 0.012),
                roundness: 0.45, color: steel, params: steelParams
            )
        }
        // Recessed plate on the attached left half.
        let plateU: Float = -0.32
        let plateY: Float = -0.024
        let plateBase = M35BumperRules.shellPoint(u: plateU, v: 0.66)
        addRoundedBox(
            center: SIMD3<Float>(plateBase.x, plateY, plateBase.z + 0.0015),
            size: SIMD3<Float>(0.220, 0.074, 0.008), roundness: 0.30, color: recess, params: recessParams
        )
        addRoundedBox(
            center: SIMD3<Float>(plateBase.x, plateY, plateBase.z + 0.006),
            size: SIMD3<Float>(0.186, 0.056, 0.005), roundness: 0.28, color: plateColor, params: plateParams
        )
        // Subtle painted fold creases on the hit side, flush with the cover.
        for k in 0..<3 {
            let fy = 0.040 - Float(k) * 0.042
            let v = min(max((0.074 - fy) / 0.148, 0.05), 0.95)
            let pa = M35BumperRules.shellPoint(u: 0.26, v: v)
            let pb = M35BumperRules.shellPoint(u: 0.64, v: v + 0.05)
            addBeam(
                SIMD3<Float>(pa.x, fy, pa.z + 0.004),
                SIMD3<Float>(pb.x, fy - 0.014, pb.z + 0.004),
                width: 0.010, thickness: 0.006, color: cover * 0.72, params: coverParams
            )
        }
    }
}
