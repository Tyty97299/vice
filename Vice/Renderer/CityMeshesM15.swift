import Foundation
import simd

// M15 atlas-textured city props. Every quad maps one 512x256 PNG cell at a
// 2:1 aspect so signs, posters, plates and vending fronts are never stretched.
extension MeshBuilder {
    static func m15Params(emissive: Float) -> SIMD4<Float> {
        SIMD4<Float>(0.05, 0.56, emissive, M15PropCatalog.materialFlag)
    }

    private mutating func addM15Panel(
        cell: Int,
        width: Float,
        height: Float,
        centerY: Float,
        z: Float = 0.0
    ) {
        let uv = M15AssetCatalog.cellUV(cell)
        let hw = width * 0.5
        let y0 = centerY - height * 0.5
        let y1 = centerY + height * 0.5
        let color = SIMD3<Float>(1.0, 1.0, 1.0)
        let params = MeshBuilder.m15Params(emissive: 0.35)
        // Front (+Z).
        addAtlasQuad(
            SIMD3<Float>(-hw, y0, z + 0.012),
            SIMD3<Float>(hw, y0, z + 0.012),
            SIMD3<Float>(hw, y1, z + 0.012),
            SIMD3<Float>(-hw, y1, z + 0.012),
            normal: SIMD3<Float>(0.0, 0.0, 1.0),
            color: color,
            params: params,
            uv0: SIMD2<Float>(uv.u0, uv.v1),
            uv1: SIMD2<Float>(uv.u1, uv.v1),
            uv2: SIMD2<Float>(uv.u1, uv.v0),
            uv3: SIMD2<Float>(uv.u0, uv.v0)
        )
        // Back (-Z), same image unmirrored for the viewer on that side.
        addAtlasQuad(
            SIMD3<Float>(hw, y0, z - 0.012),
            SIMD3<Float>(-hw, y0, z - 0.012),
            SIMD3<Float>(-hw, y1, z - 0.012),
            SIMD3<Float>(hw, y1, z - 0.012),
            normal: SIMD3<Float>(0.0, 0.0, -1.0),
            color: color,
            params: params,
            uv0: SIMD2<Float>(uv.u0, uv.v1),
            uv1: SIMD2<Float>(uv.u1, uv.v1),
            uv2: SIMD2<Float>(uv.u1, uv.v0),
            uv3: SIMD2<Float>(uv.u0, uv.v0)
        )
    }

    private mutating func addM15Backing(width: Float, height: Float, centerY: Float, depth: Float = 0.10) {
        addBox(
            center: SIMD3<Float>(0.0, centerY, 0.0),
            size: SIMD3<Float>(width + 0.10, height + 0.10, depth),
            color: SIMD3<Float>(0.12, 0.13, 0.15),
            params: SIMD4<Float>(0.35, 0.46, 0.0, 19.0)
        )
    }

    mutating func addM15Billboard() {
        addM15Backing(width: 4.8, height: 2.4, centerY: 3.15)
        // M25: panels sit just outside the backing box so the poster shows
        // instead of a blank dark slab.
        addM15Panel(cell: M15PropKind.billboard.cell, width: 4.8, height: 2.4, centerY: 3.15, z: 0.058)
        for side in [Float(-1.0), Float(1.0)] {
            addBox(
                center: SIMD3<Float>(side * 1.85, 0.98, 0.0),
                size: SIMD3<Float>(0.14, 1.96, 0.14),
                color: SIMD3<Float>(0.16, 0.17, 0.19),
                params: SIMD4<Float>(0.55, 0.42, 0.0, 19.0)
            )
        }
    }

    mutating func addM15Poster() {
        addM15Backing(width: 1.5, height: 0.75, centerY: 1.72)
        addM15Panel(cell: M15PropKind.poster.cell, width: 1.5, height: 0.75, centerY: 1.72, z: 0.058)
    }

    mutating func addM15StreetSign() {
        addBox(
            center: SIMD3<Float>(0.0, 1.35, 0.0),
            size: SIMD3<Float>(0.075, 2.7, 0.075),
            color: SIMD3<Float>(0.28, 0.30, 0.33),
            params: SIMD4<Float>(0.55, 0.40, 0.0, 19.0)
        )
        addM15Backing(width: 1.08, height: 0.54, centerY: 2.38, depth: 0.06)
        addM15Panel(cell: M15PropKind.streetSign.cell, width: 1.08, height: 0.54, centerY: 2.38, z: 0.038)
    }

    mutating func addM15RoadMarking() {
        let cell = M15PropKind.roadMarking.cell
        let uv = M15AssetCatalog.cellUV(cell)
        let w: Float = 2.4
        let d: Float = 1.2
        let y: Float = 0.018
        addAtlasQuad(
            SIMD3<Float>(-w * 0.5, y, d * 0.5),
            SIMD3<Float>(w * 0.5, y, d * 0.5),
            SIMD3<Float>(w * 0.5, y, -d * 0.5),
            SIMD3<Float>(-w * 0.5, y, -d * 0.5),
            normal: SIMD3<Float>(0.0, 1.0, 0.0),
            color: SIMD3<Float>(1.0, 1.0, 1.0),
            params: SIMD4<Float>(0.02, 0.62, 0.0, M15PropCatalog.materialFlag),
            uv0: SIMD2<Float>(uv.u0, uv.v1),
            uv1: SIMD2<Float>(uv.u1, uv.v1),
            uv2: SIMD2<Float>(uv.u1, uv.v0),
            uv3: SIMD2<Float>(uv.u0, uv.v0)
        )
    }

    mutating func addM15LicensePlate() {
        // Small plate on a short post so it reads at street level near garages.
        addBox(
            center: SIMD3<Float>(0.0, 0.22, 0.0),
            size: SIMD3<Float>(0.60, 0.30, 0.035),
            color: SIMD3<Float>(0.14, 0.14, 0.16),
            params: SIMD4<Float>(0.30, 0.48, 0.0, 19.0)
        )
        addM15Panel(cell: M15PropKind.licensePlate.cell, width: 0.60, height: 0.30, centerY: 0.62, z: 0.03)
    }

    mutating func addM15VendingFront() {
        addBox(
            center: SIMD3<Float>(0.0, 0.95, 0.0),
            size: SIMD3<Float>(1.24, 1.90, 0.72),
            color: SIMD3<Float>(0.36, 0.10, 0.11),
            params: SIMD4<Float>(0.32, 0.44, 0.0, 19.0)
        )
        addM15Panel(cell: M15PropKind.vendingFront.cell, width: 1.22, height: 0.61, centerY: 1.36, z: 0.38)
        addBox(
            center: SIMD3<Float>(0.0, 0.42, 0.37),
            size: SIMD3<Float>(0.62, 0.42, 0.04),
            color: SIMD3<Float>(0.12, 0.13, 0.15),
            params: SIMD4<Float>(0.30, 0.50, 0.0, 19.0)
        )
    }

    mutating func addM15ATMFront() {
        addBox(
            center: SIMD3<Float>(0.0, 1.02, 0.0),
            size: SIMD3<Float>(1.30, 2.04, 0.66),
            color: SIMD3<Float>(0.14, 0.17, 0.21),
            params: SIMD4<Float>(0.34, 0.44, 0.0, 19.0)
        )
        addM15Panel(cell: M15PropKind.atmFront.cell, width: 1.26, height: 0.63, centerY: 1.48, z: 0.35)
        addBox(
            center: SIMD3<Float>(0.0, 0.46, 0.34),
            size: SIMD3<Float>(0.96, 0.64, 0.05),
            color: SIMD3<Float>(0.08, 0.09, 0.11),
            params: SIMD4<Float>(0.28, 0.52, 0.0, 19.0)
        )
    }

    mutating func addM15ShopBanner() {
        // Hanging cloth-style shop banner with its own top rail.
        addM15Backing(width: 2.2, height: 1.1, centerY: 3.05, depth: 0.06)
        addM15Panel(cell: M15PropKind.shopBanner.cell, width: 2.2, height: 1.1, centerY: 3.05, z: 0.038)
        addBox(
            center: SIMD3<Float>(0.0, 3.65, 0.0),
            size: SIMD3<Float>(2.34, 0.07, 0.07),
            color: SIMD3<Float>(0.30, 0.31, 0.34),
            params: SIMD4<Float>(0.55, 0.40, 0.0, 19.0)
        )
    }
}
