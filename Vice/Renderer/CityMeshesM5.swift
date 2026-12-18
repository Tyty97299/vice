import Foundation
import simd

// M5 character, car and detail meshes. All shapes are generated in code and
// shared through GPU-instanced prototypes. Nothing here downloads art.

extension MeshBuilder {
    // MARK: - Shared primitives

    mutating func addBeam(
        _ a: SIMD3<Float>,
        _ b: SIMD3<Float>,
        width: Float,
        thickness: Float,
        color: SIMD3<Float>,
        params: SIMD4<Float>
    ) {
        let d = b - a
        let len = simd_length(d)
        guard len > 1.0e-5 else { return }
        let axisY = d / len
        var ref = SIMD3<Float>(0.0, 0.0, 1.0)
        if abs(simd_dot(axisY, ref)) > 0.92 {
            ref = SIMD3<Float>(1.0, 0.0, 0.0)
        }
        let axisX = simd_normalize(simd_cross(axisY, ref))
        let axisZ = simd_normalize(simd_cross(axisX, axisY))
        addOrientedBox(
            center: (a + b) * 0.5,
            axisX: axisX, axisY: axisY, axisZ: axisZ,
            halfX: max(width, 0.002) * 0.5,
            halfY: len * 0.5,
            halfZ: max(thickness, 0.002) * 0.5,
            color: color, params: params
        )
    }

    // MARK: - M5 articulated character parts

    static let characterSkin = SIMD3<Float>(0.60, 0.41, 0.29)
    static let characterShirt = SIMD3<Float>(0.12, 0.50, 0.54)
    static let characterTrousers = SIMD3<Float>(0.075, 0.090, 0.140)
    static let characterShoe = SIMD3<Float>(0.22, 0.115, 0.060)
    static let characterHair = SIMD3<Float>(0.055, 0.038, 0.028)

    static var characterSkinParams: SIMD4<Float> { SIMD4<Float>(0.0, 0.58, 0.0, 0.0) }
    static var characterShirtParams: SIMD4<Float> { SIMD4<Float>(0.0, 0.74, 0.0, 0.0) }
    static var characterTrouserParams: SIMD4<Float> { SIMD4<Float>(0.0, 0.80, 0.0, 0.0) }
    static var characterShoeParams: SIMD4<Float> { SIMD4<Float>(0.12, 0.40, 0.0, 0.0) }
    static var characterHairParams: SIMD4<Float> { SIMD4<Float>(0.0, 0.62, 0.0, 0.0) }

    /// Hips and pelvis. Joint origin at y = 0; mesh spans about -0.13...0.10.
    mutating func addCharacterHips(
        trousers: SIMD3<Float> = MeshBuilder.characterTrousers,
        beltColor: SIMD3<Float> = SIMD3<Float>(0.075, 0.050, 0.032),
        buckle: SIMD3<Float> = SIMD3<Float>(0.72, 0.62, 0.34)
    ) {
        let trousersParams = MeshBuilder.characterTrouserParams
        let belt = beltColor
        let beltParams = SIMD4<Float>(0.18, 0.44, 0.0, 0.0)
        addYLoft([
            YLoftSection(y: -0.130, cx: 0, cz: 0, rx: 0.130, rz: 0.085, exponent: 0.70),
            YLoftSection(y: -0.080, cx: 0, cz: 0, rx: 0.158, rz: 0.104, exponent: 0.66),
            YLoftSection(y: 0.000, cx: 0, cz: 0, rx: 0.168, rz: 0.110, exponent: 0.66),
            YLoftSection(y: 0.062, cx: 0, cz: 0, rx: 0.155, rz: 0.102, exponent: 0.68)
        ], ringCount: 18, color: trousers, params: trousersParams)
        addYLoft([
            YLoftSection(y: 0.060, cx: 0, cz: 0, rx: 0.157, rz: 0.104, exponent: 0.66),
            YLoftSection(y: 0.108, cx: 0, cz: 0, rx: 0.152, rz: 0.100, exponent: 0.66)
        ], ringCount: 18, color: belt, params: beltParams)
        addRoundedBox(
            center: SIMD3<Float>(0.0, 0.085, 0.103),
            size: SIMD3<Float>(0.052, 0.045, 0.022),
            roundness: 0.45, color: buckle,
            params: SIMD4<Float>(0.85, 0.24, 0.0, 0.0)
        )
        addRoundedBox(
            center: SIMD3<Float>(0.0, -0.035, 0.108),
            size: SIMD3<Float>(0.014, 0.105, 0.012),
            roundness: 0.6, color: trousers * 0.62, params: trousersParams
        )
    }

    /// Shirt torso with placket, buttons, chest pocket and collar.
    mutating func addCharacterTorso(
        shirt: SIMD3<Float> = MeshBuilder.characterShirt,
        skin: SIMD3<Float> = MeshBuilder.characterSkin,
        collar: SIMD3<Float> = SIMD3<Float>(0.86, 0.83, 0.74),
        badge: Bool = false
    ) {
        let shirtDark = shirt * 0.72
        let shirtParams = MeshBuilder.characterShirtParams
        let skinParams = MeshBuilder.characterSkinParams
        addYLoft([
            YLoftSection(y: -0.045, cx: 0, cz: 0, rx: 0.148, rz: 0.098, exponent: 0.68),
            YLoftSection(y: 0.050, cx: 0, cz: 0, rx: 0.158, rz: 0.104, exponent: 0.68),
            YLoftSection(y: 0.190, cx: 0, cz: 0, rx: 0.184, rz: 0.120, exponent: 0.68),
            YLoftSection(y: 0.330, cx: 0, cz: 0, rx: 0.202, rz: 0.116, exponent: 0.72),
            YLoftSection(y: 0.410, cx: 0, cz: 0, rx: 0.186, rz: 0.098, exponent: 0.78),
            YLoftSection(y: 0.458, cx: 0, cz: 0, rx: 0.098, rz: 0.078, exponent: 0.85)
        ], ringCount: 20, color: shirt, params: shirtParams)
        // Button placket and four buttons.
        addRoundedBox(
            center: SIMD3<Float>(0.0, 0.205, 0.119),
            size: SIMD3<Float>(0.030, 0.405, 0.018),
            roundness: 0.55, color: shirtDark, params: shirtParams
        )
        // M27: no lump buttons. The placket is a flat seam with tiny flat
        // cloth-tone stitches that read as a shirt closure at close range.
        for by in [Float(0.025), Float(0.125), Float(0.225), Float(0.325)] {
            addEllipsoid(
                center: SIMD3<Float>(0.0, by, 0.127),
                radii: SIMD3<Float>(0.006, 0.006, 0.0025),
                rings: 4, sectors: 8, color: shirtDark * 1.04,
                params: shirtParams
            )
        }
        // Left chest pocket.
        addRoundedBox(
            center: SIMD3<Float>(0.098, 0.295, 0.117),
            size: SIMD3<Float>(0.072, 0.088, 0.006),
            roundness: 0.55, color: shirt * 0.96, params: shirtParams
        )
        // Collar band and folded collar points.
        addYLoft([
            YLoftSection(y: 0.445, cx: 0, cz: 0, rx: 0.105, rz: 0.084, exponent: 0.8),
            YLoftSection(y: 0.505, cx: 0, cz: 0, rx: 0.082, rz: 0.070, exponent: 0.8)
        ], ringCount: 16, color: collar, params: shirtParams)
        for side in [Float(-1.0), Float(1.0)] {
            addRoundedBox(
                center: SIMD3<Float>(side * 0.058, 0.455, 0.086),
                size: SIMD3<Float>(0.070, 0.055, 0.026),
                roundness: 0.55, color: collar, params: shirtParams
            )
        }
        // Open collar V shows a little neck skin at the top.
        addEllipsoid(
            center: SIMD3<Float>(0.0, 0.462, 0.062),
            radii: SIMD3<Float>(0.040, 0.042, 0.026),
            rings: 5, sectors: 10, color: skin, params: skinParams
        )
        if badge {
            let gold = SIMD3<Float>(0.88, 0.69, 0.24)
            let goldParams = SIMD4<Float>(0.86, 0.22, 0.0, 0.0)
            addRoundedBox(
                center: SIMD3<Float>(0.088, 0.338, 0.118),
                size: SIMD3<Float>(0.060, 0.072, 0.020),
                roundness: 0.45, color: gold, params: goldParams
            )
            addEllipsoid(
                center: SIMD3<Float>(0.088, 0.338, 0.132),
                radii: SIMD3<Float>(0.016, 0.021, 0.008),
                rings: 4, sectors: 8, color: gold * 1.08, params: goldParams
            )
        }
    }

    mutating func addCharacterNeck(skin: SIMD3<Float> = MeshBuilder.characterSkin) {
        addYLoft([
            YLoftSection(y: -0.02, cx: 0, cz: 0, rx: 0.060, rz: 0.058, exponent: 0.9),
            YLoftSection(y: 0.045, cx: 0, cz: 0, rx: 0.055, rz: 0.054, exponent: 0.9),
            YLoftSection(y: 0.085, cx: 0, cz: 0.005, rx: 0.058, rz: 0.058, exponent: 0.9)
        ], ringCount: 14, color: skin, params: MeshBuilder.characterSkinParams)
    }

    /// Head with jaw, nose, ears, eyes, brows, mouth and styled hair.
    mutating func addCharacterHead(
        skin: SIMD3<Float> = MeshBuilder.characterSkin,
        hair: SIMD3<Float> = MeshBuilder.characterHair,
        hairStyle: Int = 0,
        cap: Bool = false
    ) {
        let skinParams = MeshBuilder.characterSkinParams
        let hairParams = MeshBuilder.characterHairParams
        let eyeWhite = SIMD3<Float>(0.82, 0.80, 0.74)
        let eyeParams = SIMD4<Float>(0.0, 0.28, 0.0, 0.0)
        // Skull and jaw.
        addEllipsoid(center: SIMD3<Float>(0.0, 0.118, 0.005), radii: SIMD3<Float>(0.094, 0.118, 0.101), rings: 10, sectors: 16, color: skin, params: skinParams)
        addEllipsoid(center: SIMD3<Float>(0.0, 0.062, 0.030), radii: SIMD3<Float>(0.070, 0.062, 0.070), rings: 7, sectors: 14, color: skin, params: skinParams)
        // M27 neutral face: soft brow plane in skin tone, delicate nose,
        // flat cheeks, thin skin-tone lips and slim ears. No painted brows,
        // cheek discs, bead eyes or thick lips on the geometry.
        addEllipsoid(center: SIMD3<Float>(0.0, 0.130, 0.088), radii: SIMD3<Float>(0.060, 0.008, 0.012), rings: 4, sectors: 12, color: skin * 0.985, params: skinParams)
        for side in [Float(-1.0), Float(1.0)] {
            addEllipsoid(center: SIMD3<Float>(side * 0.094, 0.108, 0.004), radii: SIMD3<Float>(0.014, 0.028, 0.020), rings: 5, sectors: 10, color: skin * 0.96, params: skinParams)
        }
        addEllipsoid(center: SIMD3<Float>(0.0, 0.096, 0.100), radii: SIMD3<Float>(0.009, 0.032, 0.013), rings: 6, sectors: 10, color: skin * 0.985, params: skinParams)
        addEllipsoid(center: SIMD3<Float>(0.0, 0.066, 0.108), radii: SIMD3<Float>(0.015, 0.012, 0.014), rings: 5, sectors: 10, color: skin * 1.01, params: skinParams)
        let lip = skin * 0.78 + SIMD3<Float>(0.11, 0.035, 0.025)
        addEllipsoid(center: SIMD3<Float>(0.0, 0.043, 0.100), radii: SIMD3<Float>(0.022, 0.0038, 0.007), rings: 4, sectors: 10, color: lip, params: skinParams)
        addEllipsoid(center: SIMD3<Float>(0.0, 0.036, 0.0995), radii: SIMD3<Float>(0.019, 0.0044, 0.007), rings: 4, sectors: 10, color: lip * 1.04, params: skinParams)
        // M27 hair: layered crown, occipital volume and an irregular swept
        // hairline with fringe locks instead of a smooth helmet cap.
        addEllipsoid(center: SIMD3<Float>(0.0, 0.158, -0.030), radii: SIMD3<Float>(0.101, 0.090, 0.099), rings: 9, sectors: 16, color: hair, params: hairParams)
        addEllipsoid(center: SIMD3<Float>(0.0, 0.204, 0.030), radii: SIMD3<Float>(0.074, 0.038, 0.058), rings: 6, sectors: 14, color: hair * 1.05, params: hairParams)
        addEllipsoid(center: SIMD3<Float>(0.0, 0.088, -0.060), radii: SIMD3<Float>(0.090, 0.086, 0.050), rings: 6, sectors: 12, color: hair * 0.94, params: hairParams)
        let locks: [(Float, Float, Float)] = [(-0.060, 0.174, 0.052), (-0.026, 0.186, 0.074), (0.014, 0.188, 0.078), (0.050, 0.176, 0.056)]
        for (lx, ly, lz) in locks {
            addEllipsoid(center: SIMD3<Float>(lx, ly, lz), radii: SIMD3<Float>(0.030, 0.022, 0.030), rings: 5, sectors: 9, color: hair * 1.06, params: hairParams)
        }
        for side in [Float(-1.0), Float(1.0)] {
            addEllipsoid(center: SIMD3<Float>(side * 0.086, 0.128, 0.006), radii: SIMD3<Float>(0.024, 0.058, 0.068), rings: 5, sectors: 9, color: hair * 0.97, params: hairParams)
            addEllipsoid(center: SIMD3<Float>(side * 0.090, 0.106, 0.022), radii: SIMD3<Float>(0.008, 0.034, 0.015), rings: 5, sectors: 8, color: hair * 0.92, params: hairParams)
        }
        if hairStyle == 1 {
            // Long hair falls over the back and shoulders.
            addEllipsoid(center: SIMD3<Float>(0.0, 0.040, -0.078), radii: SIMD3<Float>(0.108, 0.168, 0.062), rings: 8, sectors: 14, color: hair, params: hairParams)
            for side in [Float(-1.0), Float(1.0)] {
                addEllipsoid(center: SIMD3<Float>(side * 0.092, 0.062, -0.010), radii: SIMD3<Float>(0.036, 0.132, 0.058), rings: 6, sectors: 10, color: hair, params: hairParams)
            }
        } else if hairStyle == 2 {
            // Bun at the back of the crown.
            addEllipsoid(center: SIMD3<Float>(0.0, 0.205, -0.108), radii: SIMD3<Float>(0.064, 0.064, 0.060), rings: 6, sectors: 12, color: hair, params: hairParams)
        } else if hairStyle == 3 {
            // Short curls around the crown.
            for k in 0..<5 {
                let angle = Float(k) * (2.0 * Float.pi / 5.0)
                addEllipsoid(
                    center: SIMD3<Float>(cosf(angle) * 0.062, 0.208, sinf(angle) * 0.050 + 0.010),
                    radii: SIMD3<Float>(0.040, 0.038, 0.040), rings: 5, sectors: 9, color: hair, params: hairParams
                )
            }
        }
        if cap {
            let navy = SIMD3<Float>(0.035, 0.055, 0.105)
            let navyParams = SIMD4<Float>(0.0, 0.72, 0.0, 0.0)
            addYLoft([
                YLoftSection(y: 0.198, cx: 0, cz: -0.012, rx: 0.100, rz: 0.100, exponent: 0.85),
                YLoftSection(y: 0.238, cx: 0, cz: -0.016, rx: 0.112, rz: 0.110, exponent: 0.85),
                YLoftSection(y: 0.284, cx: 0, cz: -0.016, rx: 0.132, rz: 0.126, exponent: 0.85)
            ], ringCount: 16, color: navy, params: navyParams)
            addRoundedBox(
                center: SIMD3<Float>(0.0, 0.206, 0.052),
                size: SIMD3<Float>(0.185, 0.026, 0.150), roundness: 0.55,
                color: SIMD3<Float>(0.018, 0.022, 0.032), params: navyParams
            )
            addRoundedBox(
                center: SIMD3<Float>(0.0, 0.255, 0.098),
                size: SIMD3<Float>(0.062, 0.052, 0.022), roundness: 0.5,
                color: SIMD3<Float>(0.88, 0.69, 0.24), params: SIMD4<Float>(0.86, 0.22, 0.0, 0.0)
            )
        }
    }

    /// Upper arm: shirt sleeve with rolled cuff, bare skin below.
    mutating func addCharacterUpperArm(
        shirt: SIMD3<Float> = MeshBuilder.characterShirt,
        skin: SIMD3<Float> = MeshBuilder.characterSkin
    ) {
        let shirtParams = MeshBuilder.characterShirtParams
        addYLoft([
            YLoftSection(y: 0.048, cx: 0, cz: 0, rx: 0.032, rz: 0.034, exponent: 0.95),
            YLoftSection(y: 0.020, cx: 0, cz: 0, rx: 0.060, rz: 0.064, exponent: 0.82),
            YLoftSection(y: -0.060, cx: 0, cz: 0, rx: 0.062, rz: 0.066, exponent: 0.82),
            YLoftSection(y: -0.150, cx: 0, cz: 0, rx: 0.057, rz: 0.060, exponent: 0.82),
            YLoftSection(y: -0.172, cx: 0, cz: 0, rx: 0.056, rz: 0.058, exponent: 0.82)
        ], ringCount: 14, color: shirt, params: shirtParams)
        addYLoft([
            YLoftSection(y: -0.190, cx: 0, cz: 0, rx: 0.061, rz: 0.063, exponent: 0.85),
            YLoftSection(y: -0.162, cx: 0, cz: 0, rx: 0.061, rz: 0.063, exponent: 0.85)
        ], ringCount: 14, color: shirt * 0.78, params: shirtParams)
        addYLoft([
            YLoftSection(y: -0.165, cx: 0, cz: 0, rx: 0.047, rz: 0.049, exponent: 0.9),
            YLoftSection(y: -0.225, cx: 0, cz: 0, rx: 0.044, rz: 0.047, exponent: 0.9),
            YLoftSection(y: -0.292, cx: 0, cz: 0, rx: 0.040, rz: 0.043, exponent: 0.9)
        ], ringCount: 14, color: skin, params: MeshBuilder.characterSkinParams)
    }

    mutating func addCharacterLowerArm(skin: SIMD3<Float> = MeshBuilder.characterSkin) {
        let skinParams = MeshBuilder.characterSkinParams
        addYLoft([
            YLoftSection(y: 0.022, cx: 0, cz: 0, rx: 0.039, rz: 0.042, exponent: 0.9),
            YLoftSection(y: -0.055, cx: 0, cz: 0, rx: 0.047, rz: 0.050, exponent: 0.88),
            YLoftSection(y: -0.145, cx: 0, cz: 0, rx: 0.039, rz: 0.042, exponent: 0.9),
            YLoftSection(y: -0.240, cx: 0, cz: 0, rx: 0.032, rz: 0.035, exponent: 0.92)
        ], ringCount: 14, color: skin, params: skinParams)
        // Simple wrist watch.
        addYLoft([
            YLoftSection(y: -0.215, cx: 0, cz: 0, rx: 0.036, rz: 0.039, exponent: 0.85),
            YLoftSection(y: -0.185, cx: 0, cz: 0, rx: 0.036, rz: 0.039, exponent: 0.85)
        ], ringCount: 14, color: SIMD3<Float>(0.06, 0.065, 0.075), params: SIMD4<Float>(0.65, 0.3, 0.0, 0.0))
        addRoundedBox(center: SIMD3<Float>(0.036, -0.20, 0.0), size: SIMD3<Float>(0.014, 0.03, 0.03), roundness: 0.5, color: SIMD3<Float>(0.80, 0.80, 0.82), params: SIMD4<Float>(0.9, 0.15, 0.0, 0.0))
    }

    /// Hand with palm, four fingers and a thumb. Extends down -Y from wrist.
    mutating func addCharacterHand(skin: SIMD3<Float> = MeshBuilder.characterSkin) {
        let skinParams = MeshBuilder.characterSkinParams
        addYLoft([
            YLoftSection(y: 0.015, cx: 0, cz: 0, rx: 0.028, rz: 0.034, exponent: 0.75),
            YLoftSection(y: -0.025, cx: 0, cz: 0, rx: 0.033, rz: 0.045, exponent: 0.65),
            YLoftSection(y: -0.070, cx: 0, cz: 0, rx: 0.030, rz: 0.047, exponent: 0.65),
            YLoftSection(y: -0.092, cx: 0, cz: 0, rx: 0.024, rz: 0.042, exponent: 0.7)
        ], ringCount: 14, color: skin, params: skinParams)
        let fingerZ: [Float] = [-0.033, -0.011, 0.011, 0.032]
        let fingerLen: [Float] = [-0.116, -0.136, -0.132, -0.112]
        for i in 0..<4 {
            let z = fingerZ[i]
            let tip = fingerLen[i]
            addYLoft([
                YLoftSection(y: -0.080, cx: 0, cz: z, rx: 0.011, rz: 0.011, exponent: 0.9),
                YLoftSection(y: (tip - 0.080) * 0.5, cx: 0, cz: z, rx: 0.010, rz: 0.010, exponent: 0.9),
                YLoftSection(y: tip, cx: 0, cz: z, rx: 0.007, rz: 0.007, exponent: 0.95)
            ], ringCount: 8, color: skin, params: skinParams)
        }
        // Thumb.
        addYLoft([
            YLoftSection(y: -0.018, cx: 0.012, cz: 0.043, rx: 0.013, rz: 0.013, exponent: 0.9),
            YLoftSection(y: -0.055, cx: 0.020, cz: 0.060, rx: 0.013, rz: 0.013, exponent: 0.9),
            YLoftSection(y: -0.086, cx: 0.020, cz: 0.068, rx: 0.009, rz: 0.009, exponent: 0.95)
        ], ringCount: 8, color: skin, params: skinParams)
    }

    /// Trouser thigh, extends from hip joint to knee at y = -0.45.
    mutating func addCharacterUpperLeg(trousers: SIMD3<Float> = MeshBuilder.characterTrousers) {
        let trousersParams = MeshBuilder.characterTrouserParams
        addYLoft([
            YLoftSection(y: 0.045, cx: 0, cz: 0, rx: 0.080, rz: 0.092, exponent: 0.72),
            YLoftSection(y: -0.020, cx: 0, cz: 0, rx: 0.088, rz: 0.098, exponent: 0.72),
            YLoftSection(y: -0.160, cx: 0, cz: 0, rx: 0.082, rz: 0.090, exponent: 0.74),
            YLoftSection(y: -0.340, cx: 0, cz: 0, rx: 0.068, rz: 0.073, exponent: 0.78),
            YLoftSection(y: -0.465, cx: 0, cz: 0, rx: 0.060, rz: 0.064, exponent: 0.82)
        ], ringCount: 16, color: trousers, params: trousersParams)
        // Cargo pocket and seam on both sides.
        for side in [Float(-1.0), Float(1.0)] {
            addRoundedBox(
                center: SIMD3<Float>(side * 0.076, -0.215, 0.012),
                size: SIMD3<Float>(0.022, 0.130, 0.090),
                roundness: 0.55, color: trousers * 1.20, params: trousersParams
            )
            addRoundedBox(
                center: SIMD3<Float>(side * 0.080, -0.145, 0.012),
                size: SIMD3<Float>(0.016, 0.040, 0.094),
                roundness: 0.55, color: trousers * 0.68, params: trousersParams
            )
        }
    }

    /// Trouser shin, extends from knee to ankle at y = -0.45.
    mutating func addCharacterLowerLeg(trousers: SIMD3<Float> = MeshBuilder.characterTrousers) {
        let trousersParams = MeshBuilder.characterTrouserParams
        addYLoft([
            YLoftSection(y: 0.030, cx: 0, cz: 0, rx: 0.058, rz: 0.063, exponent: 0.85),
            YLoftSection(y: -0.025, cx: 0, cz: 0, rx: 0.064, rz: 0.070, exponent: 0.82),
            YLoftSection(y: -0.135, cx: 0, cz: -0.008, rx: 0.062, rz: 0.068, exponent: 0.82),
            YLoftSection(y: -0.300, cx: 0, cz: 0, rx: 0.050, rz: 0.054, exponent: 0.85),
            YLoftSection(y: -0.410, cx: 0, cz: 0, rx: 0.044, rz: 0.048, exponent: 0.88),
            YLoftSection(y: -0.452, cx: 0, cz: 0, rx: 0.047, rz: 0.052, exponent: 0.86)
        ], ringCount: 16, color: trousers, params: trousersParams)
        addRoundedBox(
            center: SIMD3<Float>(0.0, -0.175, 0.064),
            size: SIMD3<Float>(0.014, 0.285, 0.012),
            roundness: 0.6, color: trousers * 0.72, params: trousersParams
        )
    }

    /// Leather shoe with sole, toe cap, laces and tongue. Sole sits at -0.105.
    mutating func addCharacterFoot(shoe: SIMD3<Float> = MeshBuilder.characterShoe) {
        let shoeParams = MeshBuilder.characterShoeParams
        let soleColor = SIMD3<Float>(0.045, 0.040, 0.035)
        let soleParams = SIMD4<Float>(0.02, 0.78, 0.0, 0.0)
        addZLoft([
            ZLoftSection(z: -0.078, cx: 0, cy: -0.055, rx: 0.040, ry: 0.048, exponent: 0.66),
            ZLoftSection(z: -0.025, cx: 0, cy: -0.057, rx: 0.049, ry: 0.049, exponent: 0.62),
            ZLoftSection(z: 0.055, cx: 0, cy: -0.059, rx: 0.052, ry: 0.047, exponent: 0.62),
            ZLoftSection(z: 0.140, cx: 0, cy: -0.063, rx: 0.054, ry: 0.043, exponent: 0.64),
            ZLoftSection(z: 0.210, cx: 0, cy: -0.069, rx: 0.048, ry: 0.036, exponent: 0.68),
            ZLoftSection(z: 0.248, cx: 0, cy: -0.078, rx: 0.032, ry: 0.024, exponent: 0.78)
        ], ringCount: 16, color: shoe, params: shoeParams)
        addRoundedBox(
            center: SIMD3<Float>(0.0, -0.093, 0.082),
            size: SIMD3<Float>(0.112, 0.026, 0.345),
            roundness: 0.35, color: soleColor, params: soleParams
        )
        // Heel block.
        addRoundedBox(
            center: SIMD3<Float>(0.0, -0.080, -0.045),
            size: SIMD3<Float>(0.098, 0.050, 0.080),
            roundness: 0.35, color: soleColor, params: soleParams
        )
        // Toe cap, tongue and laces.
        addEllipsoid(center: SIMD3<Float>(0.0, -0.044, 0.196), radii: SIMD3<Float>(0.050, 0.030, 0.055), rings: 6, sectors: 12, color: shoe * 1.25, params: shoeParams)
        addRoundedBox(center: SIMD3<Float>(0.0, -0.010, 0.050), size: SIMD3<Float>(0.058, 0.030, 0.095), roundness: 0.55, color: shoe * 1.18, params: shoeParams)
        for lz in [Float(0.030), Float(0.068), Float(0.106)] {
            addRoundedBox(center: SIMD3<Float>(0.0, -0.007, lz), size: SIMD3<Float>(0.066, 0.012, 0.016), roundness: 0.6, color: SIMD3<Float>(0.09, 0.055, 0.030), params: shoeParams)
        }
    }
}

enum M5CarLivery {
    case civil
    case police
}

struct M5CarBuild {
    let L: Float
    let W: Float
    let R: Float
    let hw: Float
    let zHull: Float
    let bottom: Float
    let lowerH: Float
    let belt: Float
    let paint: SIMD3<Float>
    let paintParams: SIMD4<Float>
    let paintDark: SIMD3<Float>
    let paintDarkParams: SIMD4<Float>
    let dark: SIMD3<Float>
    let darkParams: SIMD4<Float>
    let chrome: SIMD3<Float>
    let chromeParams: SIMD4<Float>
    let glass: SIMD3<Float>
    let glassParams: SIMD4<Float>
    let trim: SIMD3<Float>
    let trimParams: SIMD4<Float>
    let leather: SIMD3<Float>
    let leatherParams: SIMD4<Float>
    let cream: SIMD3<Float>
}

extension MeshBuilder {
    // MARK: - M5 detailed wheel and lenses

    mutating func addM5Wheel() {
        // M31 craft wheel: rounded tyre sidewall, real tread band, deep
        // multi-spoke alloy rim with dish and lip, lug nuts, brake disc and
        // red caliper. Nothing pokes past the 0.51 local lip half width.
        // M26 history marker: M26: black rubber tyre
        // M29 history marker: M29: ten-spoke alloy, M29: red brake caliper
        let tyre = SIMD3<Float>(0.022, 0.025, 0.030)
        let tyreParams = SIMD4<Float>(0.02, 0.86, 0.0, 0.0)
        let treadColor = SIMD3<Float>(0.011, 0.013, 0.017)
        let treadParams = SIMD4<Float>(0.02, 0.94, 0.0, 0.0)
        let alloy = SIMD3<Float>(0.30, 0.32, 0.35)
        let alloyParams = SIMD4<Float>(0.52, 0.44, 0.0, 0.0)
        let machined = SIMD3<Float>(0.52, 0.54, 0.57)
        let machinedParams = SIMD4<Float>(0.68, 0.32, 0.0, 0.0)
        // Matte near-black barrel and pockets so the bright spokes and lip
        // read as separate parts against the dish.
        let gunmetal = SIMD3<Float>(0.016, 0.018, 0.023)
        let gunmetalParams = SIMD4<Float>(0.05, 0.88, 0.0, 0.0)
        let hubMetal = SIMD3<Float>(0.085, 0.095, 0.115)
        let hubMetalParams = SIMD4<Float>(0.45, 0.50, 0.0, 0.0)
        let discColor = SIMD3<Float>(0.30, 0.31, 0.33)
        let discParams = SIMD4<Float>(0.58, 0.42, 0.0, 0.0)

        // Open tyre profile swept around the axle, so the wheel has a real
        // centre bore instead of solid end caps hiding the rim.
        func addTyreStrip(_ profile: [(Float, Float)], color: SIMD3<Float>, params: SIMD4<Float>) {
            let segs = 32
            var rows: [[UInt32]] = []
            for i in 0..<profile.count {
                let (px, pr) = profile[i]
                let prev = profile[max(i - 1, 0)]
                let next = profile[min(i + 1, profile.count - 1)]
                let dx = next.0 - prev.0
                let dr = next.1 - prev.1
                var row: [UInt32] = []
                for k in 0..<segs {
                    let ang = Float(k) * (2.0 * Float.pi / Float(segs))
                    let cy = cosf(ang)
                    let cz = sinf(ang)
                    var n = SIMD3<Float>(-dr, dx * cy, dx * cz)
                    n = simd_length_squared(n) < 1.0e-10 ? SIMD3<Float>(0, cy, cz) : simd_normalize(n)
                    row.append(addLoftVertex(
                        SIMD3<Float>(px, cy * pr, cz * pr), normal: n, color: color, params: params
                    ))
                }
                rows.append(row)
            }
            for i in 0..<(profile.count - 1) {
                for k in 0..<segs {
                    let k1 = (k + 1) % segs
                    let a = rows[i][k]
                    let b = rows[i + 1][k]
                    let c = rows[i + 1][k1]
                    let d = rows[i][k1]
                    addTriangle(a, d, b)
                    addTriangle(b, d, c)
                }
            }
        }
        // Painted tyre carcass: bead, bulging sidewall, rounded shoulder,
        // flat crown and the same profile mirrored on the other side.
        let tyreProfile: [(Float, Float)] = [
            (-0.500, 0.700), (-0.503, 0.752), (-0.498, 0.792), (-0.482, 0.838),
            (-0.452, 0.900), (-0.400, 0.952), (-0.340, 0.978), (-0.250, 0.985),
            (0.250, 0.985), (0.340, 0.978), (0.400, 0.952), (0.452, 0.900),
            (0.482, 0.838), (0.498, 0.792), (0.503, 0.752), (0.500, 0.700)
        ]
        addTyreStrip(tyreProfile, color: tyre, params: tyreParams)
        // Circumferential tread grooves as thin dark bands on the crown.
        for gx in [Float(-0.130), Float(0.0), Float(0.130)] {
            addTyreStrip([(gx - 0.020, 0.986), (gx + 0.020, 0.986)], color: treadColor, params: treadParams)
        }
        // Tread blocks across the crown and shoulder lugs.
        for k in 0..<32 {
            let angle = Float(k) * (2.0 * Float.pi / 32.0)
            let radial = SIMD3<Float>(0.0, cosf(angle), sinf(angle))
            let tangent = SIMD3<Float>(0.0, -sinf(angle), cosf(angle))
            let center = radial * 0.973
            addOrientedBox(
                center: center, axisX: SIMD3<Float>(1, 0, 0), axisY: radial, axisZ: tangent,
                halfX: 0.250, halfY: 0.013, halfZ: 0.058, color: treadColor, params: treadParams
            )
            for side in [Float(-1.0), Float(1.0)] {
                addOrientedBox(
                    center: radial * 0.946 + SIMD3<Float>(side * 0.390, 0.0, 0.0),
                    axisX: SIMD3<Float>(1, 0, 0), axisY: radial, axisZ: tangent,
                    halfX: 0.042, halfY: 0.014, halfZ: 0.036, color: treadColor, params: treadParams
                )
            }
        }
        // Dark inner barrel gives depth behind the spokes and brake disc.
        addXLoft([
            XLoftSection(x: -0.430, cy: 0, cz: 0, ry: 0.620, rz: 0.620, exponent: 0.96),
            XLoftSection(x: -0.300, cy: 0, cz: 0, ry: 0.600, rz: 0.600, exponent: 0.96),
            XLoftSection(x: 0.300, cy: 0, cz: 0, ry: 0.600, rz: 0.600, exponent: 0.96),
            XLoftSection(x: 0.430, cy: 0, cz: 0, ry: 0.620, rz: 0.620, exponent: 0.96)
        ], ringCount: 28, color: gunmetal, params: gunmetalParams)
        // Open rim bands: machined lip face and a small inner bevel, built as
        // annuli with no cap so the spokes and brake disc stay visible.
        func addRimBand(side: Float, x0: Float, r0: Float, x1: Float, r1: Float,
                        color: SIMD3<Float>, params: SIMD4<Float>) {
            let segs = 28
            var a: [UInt32] = []
            var b: [UInt32] = []
            for k in 0...segs {
                let ang = Float(k) * (2.0 * Float.pi / Float(segs))
                let cy = cosf(ang)
                let cz = sinf(ang)
                let n = simd_normalize(SIMD3<Float>(side, cy * 0.18, cz * 0.18))
                a.append(addLoftVertex(
                    SIMD3<Float>(side * x0, cy * r0, cz * r0), normal: n, color: color, params: params
                ))
                b.append(addLoftVertex(
                    SIMD3<Float>(side * x1, cy * r1, cz * r1), normal: n, color: color, params: params
                ))
            }
            for k in 0..<segs {
                if side > 0 {
                    addTriangle(a[k], b[k], b[k + 1])
                    addTriangle(a[k], b[k + 1], a[k + 1])
                } else {
                    addTriangle(a[k], b[k + 1], b[k])
                    addTriangle(a[k], a[k + 1], b[k + 1])
                }
            }
        }
        for side in [Float(-1.0), Float(1.0)] {
            addRimBand(side: side, x0: 0.486, r0: 0.590, x1: 0.505, r1: 0.606, color: alloy, params: alloyParams)
            addRimBand(side: side, x0: 0.505, r0: 0.606, x1: 0.505, r1: 0.700, color: machined, params: machinedParams)
        }
        // Fourteen satin spokes: inner roots sit deep in the dish, tips step
        // out toward the lip, with open windows onto the brake disc.
        for side in [Float(-1.0), Float(1.0)] {
            for k in 0..<14 {
                let angle = Float(k) * (2.0 * Float.pi / 14.0) + 0.11
                let radial = SIMD3<Float>(0.0, cosf(angle), sinf(angle))
                let tangent = SIMD3<Float>(0.0, -sinf(angle), cosf(angle))
                let innerCenter = SIMD3<Float>(side * 0.462, 0.0, 0.0) + radial * 0.245
                addOrientedBox(
                    center: innerCenter, axisX: SIMD3<Float>(1, 0, 0), axisY: radial, axisZ: tangent,
                    halfX: 0.016, halfY: 0.170, halfZ: 0.024, color: alloy, params: alloyParams
                )
                let outerCenter = SIMD3<Float>(side * 0.488, 0.0, 0.0) + radial * 0.450
                addOrientedBox(
                    center: outerCenter, axisX: SIMD3<Float>(1, 0, 0), axisY: radial, axisZ: tangent,
                    halfX: 0.014, halfY: 0.155, halfZ: 0.022, color: machined, params: machinedParams
                )
            }
            // Brake disc sits in front of the dark barrel cap so its face is
            // visible between the spokes, with the red caliper behind them.
            let da = side * 0.438
            let db = side * 0.454
            addXLoft([
                XLoftSection(x: min(da, db), cy: 0, cz: 0, ry: 0.450, rz: 0.450, exponent: 1.0),
                XLoftSection(x: max(da, db), cy: 0, cz: 0, ry: 0.450, rz: 0.450, exponent: 1.0)
            ], ringCount: 24, color: discColor, params: discParams)
            let caliperAngle: Float = -0.85
            let calRadial = SIMD3<Float>(0.0, cosf(caliperAngle), sinf(caliperAngle))
            let calTangent = SIMD3<Float>(0.0, -sinf(caliperAngle), cosf(caliperAngle))
            let caliperCenter = SIMD3<Float>(side * 0.462, 0.0, 0.0) + calRadial * 0.355
            addOrientedBox(
                center: caliperCenter, axisX: SIMD3<Float>(1, 0, 0), axisY: calRadial, axisZ: calTangent,
                halfX: 0.018, halfY: 0.082, halfZ: 0.062, color: SIMD3<Float>(0.70, 0.045, 0.030),
                params: SIMD4<Float>(0.25, 0.44, 0.0, 0.0)
            )
            // Hub hat, hub face, centre cap and five lug nuts.
            let ha = side * 0.456
            let hb = side * 0.486
            addXLoft([
                XLoftSection(x: min(ha, hb), cy: 0, cz: 0, ry: 0.180, rz: 0.180, exponent: 1.0),
                XLoftSection(x: max(ha, hb), cy: 0, cz: 0, ry: 0.160, rz: 0.160, exponent: 1.0)
            ], ringCount: 18, color: hubMetal, params: hubMetalParams)
            let ca = side * 0.486
            let cb = side * 0.502
            addXLoft([
                XLoftSection(x: min(ca, cb), cy: 0, cz: 0, ry: 0.150, rz: 0.150, exponent: 1.0),
                XLoftSection(x: max(ca, cb), cy: 0, cz: 0, ry: 0.132, rz: 0.132, exponent: 1.0)
            ], ringCount: 20, color: alloy, params: alloyParams)
            let na = side * 0.494
            let nb = side * 0.509
            addXLoft([
                XLoftSection(x: min(na, nb), cy: 0, cz: 0, ry: 0.072, rz: 0.072, exponent: 1.0),
                XLoftSection(x: max(na, nb), cy: 0, cz: 0, ry: 0.060, rz: 0.060, exponent: 1.0)
            ], ringCount: 18, color: machined, params: machinedParams)
            for k in 0..<5 {
                let angle = Float(k) * (2.0 * Float.pi / 5.0) + 0.30
                addEllipsoid(
                    center: SIMD3<Float>(side * 0.492, cosf(angle) * 0.190, sinf(angle) * 0.190),
                    radii: SIMD3<Float>(0.014, 0.030, 0.030), rings: 5, sectors: 8,
                    color: machined, params: machinedParams
                )
            }
        }
    }

    mutating func addM5Headlight() {
        addEllipsoid(
            center: SIMD3<Float>(0, 0, 0), radii: SIMD3<Float>(0.5, 0.5, 0.5), rings: 7, sectors: 14,
            color: SIMD3<Float>(1.00, 0.90, 0.68), params: SIMD4<Float>(0.0, 0.16, 18.0, 0.0)
        )
    }

    mutating func addM5Taillight() {
        addEllipsoid(
            center: SIMD3<Float>(0, 0, 0), radii: SIMD3<Float>(0.5, 0.5, 0.5), rings: 7, sectors: 14,
            color: SIMD3<Float>(0.96, 0.07, 0.04), params: SIMD4<Float>(0.0, 0.20, 6.0, 0.0)
        )
    }

    mutating func addM5BrakeLight() {
        addEllipsoid(
            center: SIMD3<Float>(0, 0, 0), radii: SIMD3<Float>(0.5, 0.5, 0.5), rings: 7, sectors: 14,
            color: SIMD3<Float>(1.00, 0.07, 0.04), params: SIMD4<Float>(0.0, 0.18, 20.0, 3.0)
        )
    }

    /// M28 wheel arch: a dark opening band and a rolled painted lip follow
    /// the body side around the top of the tyre. The body loft stays solid and
    /// smooth (no torn triangles); the tyre sits in front of the dark band.
    mutating func addM5WheelArch(car: M5CarBuild, side: Float, wheelZ: Float, bodyExponent: Float) {
        let R = car.R
        let hw = car.hw
        let midY = car.bottom + car.lowerH * 0.5
        let ry = max(car.lowerH * 0.5, 0.05)
        let e = max(bodyExponent, 0.12)
        func bodySideX(_ y: Float) -> Float {
            let t = min(abs((y - midY) / ry), 0.995)
            let inner = max(1.0 - powf(t, 2.0 / e), 0.0001)
            return hw * powf(inner, e * 0.5)
        }
        let wellColor = SIMD3<Float>(0.008, 0.009, 0.011)
        let wellParams = SIMD4<Float>(0.04, 0.88, 0.0, 0.0)
        // M26: larger wheel well built as an upper arch band that stays above
        // the ground line, so no vertex dips below y = 0.
        let archCutR = R * 1.115
        let halfArc: Float = 1.62
        let segments = 24
        var bandBase: [[UInt32]] = []
        for radius in [R * 1.015, archCutR] {
            var row: [UInt32] = []
            for k in 0...segments {
                let t = Float(k) / Float(segments)
                let angle = -halfArc + t * 2.0 * halfArc
                let cy = cosf(angle)
                let cz = sinf(angle)
                let y = R + cy * radius
                let p = SIMD3<Float>(side * (bodySideX(y) + 0.006), y, wheelZ + cz * radius)
                let n = SIMD3<Float>(side, 0.0, 0.0)
                row.append(addLoftVertex(p, normal: n, color: wellColor, params: wellParams))
            }
            bandBase.append(row)
        }
        for k in 0..<segments {
            let a = bandBase[0][k]
            let b = bandBase[1][k]
            let c = bandBase[1][k + 1]
            let d = bandBase[0][k + 1]
            addTriangle(a, c, b)
            addTriangle(a, d, c)
        }
        // Rolled painted lip ring (an open annulus, not a filled disc).
        addM28ArchLip(car: car, side: side, wheelZ: wheelZ, bodyExponent: bodyExponent)
        // M27 flush wheel arch marker: no paint flare, no wheel-flare geometry.
        // M25 wheel arch marker: the lip stays inside the tyre clearance.
    }

    /// Painted rolled arch lip: five-point profile swept along the body side
    /// around the wheel. Follows the curved body surface so it never floats.
    mutating func addM28ArchLip(car: M5CarBuild, side: Float, wheelZ: Float, bodyExponent: Float) {
        let R = car.R
        let hw = car.hw
        let midY = car.bottom + car.lowerH * 0.5
        let ry = max(car.lowerH * 0.5, 0.05)
        let e = max(bodyExponent, 0.12)
        func bodySideX(_ y: Float) -> Float {
            let t = min(abs((y - midY) / ry), 0.995)
            let inner = max(1.0 - powf(t, 2.0 / e), 0.0001)
            return hw * powf(inner, e * 0.5)
        }
        let segments = 24
        let halfArc: Float = 1.62
        // (dx out from body surface, radius, normal blend toward radial)
        // M31: slimmer rolled flare built as painted bodywork (not a glowing
        // trim ring) with a satin finish so the arch edge stays calm.
        let profile: [(Float, Float, Float)] = [
            (0.004, R * 1.090, 0.12),
            (0.014, R * 1.130, 0.45),
            (0.022, R * 1.155, 0.72),
            (0.018, R * 1.160, 0.92),
            (0.008, R * 1.115, 0.90)
        ]
        let flareColor = car.paint * 0.94
        let flareParams = SIMD4<Float>(0.40, 0.34, 0.0, 0.0)
        var base: [[UInt32]] = []
        for (dx, radius, radialMix) in profile {
            var row: [UInt32] = []
            for k in 0...segments {
                let t = Float(k) / Float(segments)
                let angle = -halfArc + t * 2.0 * halfArc
                let cy = cosf(angle)
                let cz = sinf(angle)
                let y = R + cy * radius
                let p = SIMD3<Float>(side * (bodySideX(y) + dx), y, wheelZ + cz * radius)
                let radial = SIMD3<Float>(0.0, cy, cz)
                let axis = SIMD3<Float>(side, 0.0, 0.0)
                let n = simd_normalize(axis * (1.0 - radialMix) + radial * radialMix)
                row.append(addLoftVertex(p, normal: n, color: flareColor, params: flareParams))
            }
            base.append(row)
        }
        for r in 0..<(profile.count - 1) {
            for k in 0..<segments {
                let a = base[r][k]
                let b = base[r + 1][k]
                let c = base[r + 1][k + 1]
                let d = base[r][k + 1]
                addTriangle(a, c, b)
                addTriangle(a, d, c)
            }
        }
    }

    // MARK: - M5 detailed car bodies

    mutating func addM5CarBody(kind: CarKind, livery: M5CarLivery = .civil) {
        let def = CarCatalog.definition(for: kind)
        let L = def.halfLength
        let W = def.halfWidth
        let R = def.wheelRadius
        let hw = W * 0.86
        let zHull = L - 0.21
        var bottom: Float = 0.30
        var lowerH: Float = 0.50
        var paint = SIMD3<Float>(0.70, 0.09, 0.06)
        var paintParams = SIMD4<Float>(0.55, 0.20, 0.0, 0.0)
        var paintDark = SIMD3<Float>(0.10, 0.02, 0.02)
        var paintDarkParams = SIMD4<Float>(0.40, 0.28, 0.0, 0.0)
        var leather = SIMD3<Float>(0.34, 0.18, 0.10)
        var leatherParams = SIMD4<Float>(0.0, 0.60, 0.0, 0.0)
        var exponent: Float = 0.60
        switch kind {
        // M24: richer, darker paints with glossy clearcoat-friendly metallic
        // and roughness so cars reflect the sky instead of reading as pastel.
        case .coupe:
            bottom = 0.29; lowerH = 0.50
            paint = SIMD3<Float>(0.58, 0.045, 0.030); paintParams = SIMD4<Float>(0.62, 0.16, 0.0, 0.0)
            paintDark = SIMD3<Float>(0.10, 0.018, 0.014); paintDarkParams = SIMD4<Float>(0.35, 0.28, 0.0, 0.0)
            leather = SIMD3<Float>(0.16, 0.085, 0.060)
        case .sedan:
            bottom = 0.31; lowerH = 0.55
            paint = SIMD3<Float>(0.025, 0.085, 0.22); paintParams = SIMD4<Float>(0.58, 0.18, 0.0, 0.0)
            paintDark = SIMD3<Float>(0.015, 0.045, 0.11)
            leather = SIMD3<Float>(0.50, 0.36, 0.22); leatherParams = SIMD4<Float>(0.0, 0.56, 0.0, 0.0)
        case .pickup:
            bottom = 0.37; lowerH = 0.67; exponent = 0.52
            paint = SIMD3<Float>(0.36, 0.25, 0.12); paintParams = SIMD4<Float>(0.50, 0.22, 0.0, 0.0)
            paintDark = SIMD3<Float>(0.14, 0.10, 0.055); paintDarkParams = SIMD4<Float>(0.25, 0.42, 0.0, 0.0)
            leather = SIMD3<Float>(0.20, 0.15, 0.11)
        case .convertible:
            bottom = 0.30; lowerH = 0.47
            paint = SIMD3<Float>(0.020, 0.36, 0.38); paintParams = SIMD4<Float>(0.48, 0.18, 0.0, 0.0)
            paintDark = SIMD3<Float>(0.012, 0.19, 0.20)
            leather = SIMD3<Float>(0.68, 0.50, 0.32); leatherParams = SIMD4<Float>(0.0, 0.52, 0.0, 0.0)
        case .muscle:
            bottom = 0.29; lowerH = 0.53
            paint = SIMD3<Float>(0.78, 0.22, 0.025); paintParams = SIMD4<Float>(0.64, 0.15, 0.0, 0.0)
            paintDark = SIMD3<Float>(0.12, 0.035, 0.012); paintDarkParams = SIMD4<Float>(0.35, 0.28, 0.0, 0.0)
            leather = SIMD3<Float>(0.10, 0.085, 0.075)
        case .taxi:
            bottom = 0.31; lowerH = 0.55
            paint = SIMD3<Float>(0.82, 0.52, 0.04); paintParams = SIMD4<Float>(0.52, 0.18, 0.0, 0.0)
            paintDark = SIMD3<Float>(0.18, 0.11, 0.012); paintDarkParams = SIMD4<Float>(0.30, 0.30, 0.0, 0.0)
            leather = SIMD3<Float>(0.18, 0.16, 0.14); leatherParams = SIMD4<Float>(0.0, 0.60, 0.0, 0.0)
        case .van:
            bottom = 0.34; lowerH = 0.72; exponent = 0.50
            paint = SIMD3<Float>(0.16, 0.19, 0.24); paintParams = SIMD4<Float>(0.46, 0.22, 0.0, 0.0)
            paintDark = SIMD3<Float>(0.08, 0.095, 0.12); paintDarkParams = SIMD4<Float>(0.24, 0.42, 0.0, 0.0)
            leather = SIMD3<Float>(0.16, 0.16, 0.17); leatherParams = SIMD4<Float>(0.0, 0.58, 0.0, 0.0)
        case .suv:
            // M30: mid-size SUV stance: lower sill, deeper arches, wider wheels.
            bottom = 0.30; lowerH = 0.70; exponent = 0.46
            paint = SIMD3<Float>(0.045, 0.15, 0.115); paintParams = SIMD4<Float>(0.66, 0.14, 0.0, 0.0)
            paintDark = SIMD3<Float>(0.020, 0.060, 0.050); paintDarkParams = SIMD4<Float>(0.30, 0.34, 0.0, 0.0)
            leather = SIMD3<Float>(0.22, 0.17, 0.12); leatherParams = SIMD4<Float>(0.0, 0.56, 0.0, 0.0)
        case .police:
            bottom = 0.31; lowerH = 0.55
            paint = SIMD3<Float>(0.03, 0.035, 0.05); paintParams = SIMD4<Float>(0.48, 0.16, 0.0, 0.0)
            paintDark = SIMD3<Float>(0.012, 0.014, 0.020); paintDarkParams = SIMD4<Float>(0.30, 0.30, 0.0, 0.0)
            leather = SIMD3<Float>(0.045, 0.045, 0.050); leatherParams = SIMD4<Float>(0.0, 0.66, 0.0, 0.0)
        case .buggy:
            bottom = 0.36; lowerH = 0.48; exponent = 0.55
            paint = SIMD3<Float>(0.80, 0.40, 0.03); paintParams = SIMD4<Float>(0.42, 0.26, 0.0, 0.0)
            paintDark = SIMD3<Float>(0.10, 0.09, 0.08); paintDarkParams = SIMD4<Float>(0.16, 0.55, 0.0, 0.0)
            leather = SIMD3<Float>(0.12, 0.11, 0.10); leatherParams = SIMD4<Float>(0.0, 0.56, 0.0, 0.0)
        case .motorcycle:
            bottom = 0.30; lowerH = 0.40
            paint = SIMD3<Float>(0.58, 0.045, 0.030); paintParams = SIMD4<Float>(0.62, 0.16, 0.0, 0.0)
            paintDark = SIMD3<Float>(0.10, 0.018, 0.014); paintDarkParams = SIMD4<Float>(0.35, 0.28, 0.0, 0.0)
        }
        if livery == .police {
            // Black-and-white police livery: gloss black hull with white roof
            // and door panels added by the M6 police builder.
            paint = SIMD3<Float>(0.020, 0.024, 0.032)
            paintParams = SIMD4<Float>(0.48, 0.16, 0.0, 0.0)
            paintDark = SIMD3<Float>(0.012, 0.014, 0.020)
            paintDarkParams = SIMD4<Float>(0.30, 0.30, 0.0, 0.0)
            leather = SIMD3<Float>(0.045, 0.045, 0.050)
            leatherParams = SIMD4<Float>(0.0, 0.66, 0.0, 0.0)
        }
        let belt = bottom + lowerH * 0.96
        let chrome = SIMD3<Float>(0.50, 0.53, 0.56)
        // M25: subtle chrome with higher roughness so trim does not sparkle.
        // M31 satin chrome: darker and rougher so trim never glows pale blue.
        let chromeParams = SIMD4<Float>(0.66, 0.42, 0.0, 0.0)
        let dark = SIMD3<Float>(0.028, 0.031, 0.036)
        let darkParams = SIMD4<Float>(0.15, 0.62, 0.0, 0.0)
        // M24: darker, richer tinted glass.
        // M29: lighter blue-grey reflective glass with a sharper clearcoat.
        let glass = SIMD3<Float>(0.055, 0.085, 0.120)
        // M30: clean dark reflective glass; the shader keeps glass smooth.
        let m30Glass = SIMD3<Float>(0.018, 0.030, 0.044)
        // M30: car glass uses flag 30 so clean env reflections are not mixed
        // with SSR/storefront reflection composite speckle.
        let glassParams = SIMD4<Float>(0.94, 0.035, 0.0, 30.0)
        let trim = kind == .sedan ? chrome : paintDark
        let trimParams = kind == .sedan ? chromeParams : paintDarkParams
        let cream = SIMD3<Float>(0.86, 0.82, 0.70)
        let car = M5CarBuild(
            L: L, W: W, R: R, hw: hw, zHull: zHull, bottom: bottom, lowerH: lowerH,
            belt: belt, paint: paint, paintParams: paintParams,
            paintDark: paintDark, paintDarkParams: paintDarkParams,
            dark: dark, darkParams: darkParams,
            chrome: chrome, chromeParams: chromeParams,
            glass: m30Glass, glassParams: glassParams,
            trim: trim, trimParams: trimParams,
            leather: leather, leatherParams: leatherParams, cream: cream
        )
        let bodyMidY = bottom + lowerH * 0.50
        let bodyRy = lowerH * 0.50
        // M26: modern body with a more upright, squared front (M28 smooths the loft).
        // M28: smoother rounded body loft with extra z sections that follow
        // the wheel arches, a gentle taper at nose and tail, and circular
        // wheel-arch openings cut out of the sides so the tyres sit inside.
        // M28: a boxy superellipse keeps the body sides upright at the wheel
        // arches so the tyres sit inside the fenders, with soft rounded corners.
        let bodyExponent: Float = (kind == .pickup || kind == .van || kind == .suv || kind == .buggy) ? 0.24 : 0.27
        let axleZ = def.wheelbase * 0.5
        let archCutR = R * 1.115
        var sectionZ: [Float] = [-L, -L + 0.10, -zHull * 0.94, -zHull * 0.55, 0.0, zHull * 0.55, zHull * 0.94, L - 0.02]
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
        var bodySections: [ZLoftSection] = []
        for z in mergedZ {
            let endTaper: Float
            if abs(z + L) < 0.001 { endTaper = 0.92 }
            else if abs(z - (L - 0.02)) < 0.001 { endTaper = 0.93 }
            else if abs(z + L - 0.10) < 0.001 { endTaper = 0.985 }
            else if abs(z - zHull * 0.94) < 0.001 || abs(z + zHull * 0.94) < 0.001 { endTaper = 0.985 }
            else { endTaper = 1.0 }
            let cy = (abs(z + L) < 0.001 || abs(z - (L - 0.02)) < 0.001) ? bodyMidY - 0.007 : bodyMidY
            bodySections.append(ZLoftSection(
                z: z, cx: 0, cy: cy, rx: hw * endTaper,
                ry: bodyRy * (endTaper < 0.999 ? min(1.0, endTaper + 0.005) : 1.0),
                exponent: bodyExponent
            ))
        }
        // M28: keep the loft solid and smooth; the arch opening is the dark
        // band and lip added at each wheel, so no triangles are torn out.
        addZLoft(bodySections, ringCount: 32, color: paint, params: paintParams, exclude: { _ in false })
        // M31: hood and trunk stay part of the smooth loft. Crisp panel
        // surfaces, flush lamps and a shaped wrap bumper replace the old
        // front fascia slab, pale trim bars and protruding rocker plank.
        let topY = bottom + lowerH
        // Slim tucked sill between the wheels only, so it never crosses the
        // arch openings or sticks out as a long side bar.
        let rockerHalf = max(axleZ - R * 1.34, 0.22)
        for side in [Float(-1.0), Float(1.0)] {
            addRoundedBox(
                center: SIMD3<Float>(side * (hw - 0.006), bottom + 0.038, 0.0),
                size: SIMD3<Float>(0.018, 0.062, rockerHalf * 2.0), roundness: 0.5,
                color: dark, params: darkParams
            )
        }
        // Wheel arches at all four corners (dark opening band and rolled lip).
        for side in [Float(-1.0), Float(1.0)] {
            for sz in [Float(-1.0), Float(1.0)] {
                addM5WheelArch(car: car, side: side, wheelZ: sz * axleZ, bodyExponent: bodyExponent)
            }
        }

        // M31 shaped wrap bumpers: lower valance below the grille and lamps,
        // inside the collision bounds (max |z| = L + 0.008).
        let bumperY = bottom + 0.078
        for sign in [Float(-1.0), Float(1.0)] {
            addRoundedBox(
                center: SIMD3<Float>(0.0, bumperY, sign * (L - 0.048)),
                size: SIMD3<Float>(hw * 1.84, 0.150, 0.108), roundness: 0.45,
                color: paint, params: paintParams
            )
            addRoundedBox(
                center: SIMD3<Float>(0.0, bottom + 0.026, sign * (L - 0.040)),
                size: SIMD3<Float>(hw * 1.58, 0.052, 0.062), roundness: 0.5,
                color: dark, params: darkParams
            )
            if kind == .sedan || kind == .convertible {
                addRoundedBox(
                    center: SIMD3<Float>(0.0, bumperY + 0.070, sign * (L - 0.004)),
                    size: SIMD3<Float>(hw * 1.30, 0.014, 0.018), roundness: 0.5,
                    color: chrome, params: chromeParams
                )
            }
            addRoundedBox(
                center: SIMD3<Float>(0.0, bumperY + 0.010, sign * (L - 0.001)),
                size: SIMD3<Float>(0.32, 0.100, 0.016), roundness: 0.35,
                color: cream, params: SIMD4<Float>(0.05, 0.52, 0.0, 0.0)
            )
            // Subtle dark corner intakes set into the bumper face.
            for side in [Float(-1.0), Float(1.0)] {
                addRoundedBox(
                    center: SIMD3<Float>(side * hw * 0.68, bumperY + 0.008, sign * (L + 0.000)),
                    size: SIMD3<Float>(0.20, 0.060, 0.014), roundness: 0.45,
                    color: dark, params: darkParams
                )
            }
        }

        // M26 front grille: body-colour surround, dark inset mesh and slim
        // horizontal slats instead of one chrome bar.
        let grilleY = bottom + lowerH * 0.58
        addRoundedBox(
            center: SIMD3<Float>(0.0, grilleY, L - 0.030),
            size: SIMD3<Float>(hw * 1.06, 0.25, 0.040), roundness: 0.35,
            color: paint, params: paintParams
        )
        addRoundedBox(
            center: SIMD3<Float>(0.0, grilleY, L - 0.038),
            size: SIMD3<Float>(hw * 0.92, 0.185, 0.050), roundness: 0.40,
            color: dark, params: darkParams
        )
        for slat in [Float(-0.052), Float(0.0), Float(0.052)] {
            addRoundedBox(
                center: SIMD3<Float>(0.0, grilleY + slat, L - 0.011),
                size: SIMD3<Float>(hw * 0.86, 0.015, 0.024), roundness: 0.5,
                color: SIMD3<Float>(0.11, 0.12, 0.14), params: SIMD4<Float>(0.35, 0.42, 0.0, 0.0)
            )
        }
        // M29: vertical grille mesh bars.
        for i in -3...3 {
            let gx = Float(i) * hw * 0.12
            addRoundedBox(
                center: SIMD3<Float>(gx, grilleY, L - 0.007),
                size: SIMD3<Float>(0.013, 0.165, 0.018), roundness: 0.5,
                color: SIMD3<Float>(0.15, 0.16, 0.18), params: SIMD4<Float>(0.40, 0.40, 0.0, 0.0)
            )
        }

        // Hood crease lines hug the flat hood and stay subtle and crisp.
        // M31: no raised floating hood pills.
        for side in [Float(-1.0), Float(1.0)] {
            addBeam(
                SIMD3<Float>(side * hw * 0.44, topY + 0.001, zHull * 0.50),
                SIMD3<Float>(side * hw * 0.38, topY + 0.001, zHull * 0.92),
                width: 0.010, thickness: 0.010, color: paint * 0.84, params: paintParams
            )
        }

        // M31 flush lamp clusters: dark bezel, smooth lens, projectors and a
        // slim daytime strip. Headlights and taillights sit inside +0.009 m.
        for side in [Float(-1.0), Float(1.0)] {
            let lampX = side * hw * 0.70
            // M26: flush clear lens over a dark housing.
            // M24 history marker: color: SIMD3<Float>(0.72, 0.78, 0.86), params: SIMD4<Float>(0.06, 0.08, 0.95, 8.0)
            addRoundedBox(
                center: SIMD3<Float>(lampX, def.headlightY, L - 0.026),
                size: SIMD3<Float>(0.34, 0.140, 0.044), roundness: 0.34,
                color: dark, params: darkParams
            )
            addRoundedBox(
                center: SIMD3<Float>(lampX, def.headlightY, L - 0.010),
                size: SIMD3<Float>(0.29, 0.098, 0.018), roundness: 0.30,
                color: SIMD3<Float>(0.09, 0.13, 0.19), params: SIMD4<Float>(0.20, 0.18, 0.0, 8.0)
            )
            for proj in [Float(-0.062), Float(0.062)] {
                addEllipsoid(
                    center: SIMD3<Float>(lampX + proj, def.headlightY + 0.006, L - 0.0005),
                    radii: SIMD3<Float>(0.040, 0.040, 0.008), rings: 6, sectors: 10,
                    color: SIMD3<Float>(0.44, 0.50, 0.58), params: SIMD4<Float>(0.60, 0.18, 0.04, 0.0)
                )
            }
            addRoundedBox(
                center: SIMD3<Float>(lampX, def.headlightY - 0.038, L + 0.001),
                size: SIMD3<Float>(0.23, 0.012, 0.008), roundness: 0.5,
                color: SIMD3<Float>(0.56, 0.62, 0.70), params: SIMD4<Float>(0.10, 0.24, 0.06, 0.0)
            )
            // Flat inset rear cluster on the tail face: thin dark bezel with a
            // crisp red lens and a small reverse lamp, kept inside the tail
            // corners so nothing reads as a pod or eyebrow.
            // M24 history marker: color: SIMD3<Float>(0.62, 0.06, 0.04), params: SIMD4<Float>(0.10, 0.14, 1.3, 8.0)
            let clusterX = side * hw * 0.68
            addRoundedBox(
                center: SIMD3<Float>(clusterX, def.taillightY, -(L + 0.002)),
                size: SIMD3<Float>(hw * 0.42, 0.130, 0.004), roundness: 0.18,
                color: dark, params: darkParams
            )
            addRoundedBox(
                center: SIMD3<Float>(clusterX, def.taillightY, -(L + 0.005)),
                size: SIMD3<Float>(hw * 0.36, 0.088, 0.004), roundness: 0.20,
                color: SIMD3<Float>(0.52, 0.040, 0.030), params: SIMD4<Float>(0.05, 0.28, 0.20, 0.0)
            )
            let reverseX = clusterX - side * (hw * 0.18 - 0.050)
            addRoundedBox(
                center: SIMD3<Float>(reverseX, def.taillightY, -(L + 0.007)),
                size: SIMD3<Float>(0.078, 0.062, 0.002), roundness: 0.24,
                color: SIMD3<Float>(0.74, 0.72, 0.64), params: SIMD4<Float>(0.05, 0.32, 0.06, 0.0)
            )
        }
        // M31: no full-width rear light bar across the deck.
        if kind == .coupe || kind == .muscle || kind == .sedan || kind == .taxi || kind == .police {
            addRoundedBox(
                center: SIMD3<Float>(0.0, topY + 0.003, -zHull * 0.90),
                size: SIMD3<Float>(hw * 1.40, 0.016, 0.10), roundness: 0.45,
                color: paint, params: paintParams
            )
        }
        // M29: rear diffuser fins tucked under the bumper.
        for i in -2...2 {
            addRoundedBox(
                center: SIMD3<Float>(Float(i) * hw * 0.22, bottom - 0.002, -(L - 0.014)),
                size: SIMD3<Float>(0.028, 0.028, 0.044), roundness: 0.4,
                color: dark, params: darkParams
            )
        }

        // Wing mirrors, door handles, door seams, shoulder line and exhausts.
        for side in [Float(-1.0), Float(1.0)] {
            let armStart = SIMD3<Float>(side * hw * 0.90, belt + 0.040, zHull * 0.40)
            let armEnd = SIMD3<Float>(side * (hw + 0.060), belt + 0.095, zHull * 0.38)
            addBeam(armStart, armEnd, width: 0.040, thickness: 0.040, color: dark, params: darkParams)
            addRoundedBox(
                center: SIMD3<Float>(side * (hw + 0.090), belt + 0.120, zHull * 0.38),
                size: SIMD3<Float>(0.125, 0.080, 0.100), roundness: 0.50,
                color: paint, params: paintParams
            )
            addRoundedBox(
                center: SIMD3<Float>(side * (hw + 0.090), belt + 0.120, zHull * 0.38 - 0.054),
                size: SIMD3<Float>(0.092, 0.052, 0.014), roundness: 0.35,
                color: SIMD3<Float>(0.16, 0.23, 0.28), params: SIMD4<Float>(0.88, 0.05, 0.0, 8.0)
            )
            let handleColor = kind == .sedan || kind == .convertible ? chrome : paintDark
            let handleParams = kind == .sedan || kind == .convertible ? chromeParams : paintDarkParams
            for hz in [zHull * 0.15, -zHull * 0.31] {
                addRoundedBox(
                    center: SIMD3<Float>(side * (hw + 0.002), belt - 0.100, hz),
                    size: SIMD3<Float>(0.014, 0.026, 0.170), roundness: 0.40,
                    color: dark, params: darkParams
                )
                addRoundedBox(
                    center: SIMD3<Float>(side * (hw + 0.012), belt - 0.092, hz),
                    size: SIMD3<Float>(0.026, 0.030, 0.130), roundness: 0.45,
                    color: handleColor, params: handleParams
                )
            }
            // Door shut lines.
            for seamZ in [zHull * 0.03, -zHull * 0.30] {
                addRoundedBox(
                    center: SIMD3<Float>(side * (hw + 0.002), bottom + lowerH * 0.46, seamZ),
                    size: SIMD3<Float>(0.008, lowerH * 0.58, 0.012), roundness: 0.5,
                    color: paintDark, params: paintDarkParams
                )
            }
            // Crisp shoulder character line along the body side.
            addBeam(
                SIMD3<Float>(side * (hw + 0.002), bottom + lowerH * 0.66, zHull * 0.58),
                SIMD3<Float>(side * (hw + 0.002), bottom + lowerH * 0.66, -zHull * 0.58),
                width: 0.010, thickness: 0.010, color: paint * 0.88, params: paintParams
            )
            // Twin exhaust tips poking out under the rear bumper.
            let ex = side * hw * 0.44
            addZLoft([
                ZLoftSection(z: -(L + 0.004), cx: ex, cy: bottom + 0.020, rx: 0.050, ry: 0.050, exponent: 1.0),
                ZLoftSection(z: -(L - 0.060), cx: ex, cy: bottom + 0.020, rx: 0.046, ry: 0.046, exponent: 1.0)
            ], ringCount: 12, color: chrome, params: chromeParams)
            addZLoft([
                ZLoftSection(z: -(L + 0.006), cx: ex, cy: bottom + 0.020, rx: 0.036, ry: 0.036, exponent: 1.0),
                ZLoftSection(z: -(L - 0.002), cx: ex, cy: bottom + 0.020, rx: 0.036, ry: 0.036, exponent: 1.0)
            ], ringCount: 12, color: SIMD3<Float>(0.01, 0.01, 0.012), params: darkParams)
        }

        switch kind {
        case .coupe: addM5CoupeTop(car: car)
        case .sedan: addM5SedanTop(car: car)
        case .pickup: addM5PickupTop(car: car)
        case .convertible: addM5ConvertibleTop(car: car)
        case .muscle: addM5CoupeTop(car: car)
        case .taxi: addM5SedanTop(car: car)
        case .van: addM11VanTop(car: car)
        case .suv: addM30SuvTop(car: car)
        case .police: addM5SedanTop(car: car)
        case .buggy: addM11BuggyTop(car: car)
        case .motorcycle: break
        }
    }

    /// M27 upright pillar framing: thin dark rubber trim strips around the
    /// side glass, a chrome beltline and a body-colour roof rail.
    private mutating func addM27WindowTrim(car: M5CarBuild, side: Float, zFront: Float, zRear: Float, yBelt: Float, yRoof: Float, insetFront: Float, insetRear: Float, halfWidthBottom: Float, halfWidthTop: Float) {
        let rubber = SIMD3<Float>(0.016, 0.018, 0.022)
        let rubberParams = SIMD4<Float>(0.05, 0.88, 0.0, 0.0)
        let xB = side * (halfWidthBottom + 0.008)
        let xT = side * (halfWidthTop + 0.008)
        // Belt rubber and roof rail rubber.
        addRoundedBox(
            center: SIMD3<Float>(xB, yBelt + 0.012, (zFront + zRear) * 0.5),
            size: SIMD3<Float>(0.028, 0.040, abs(zFront - zRear) + 0.02), roundness: 0.4,
            color: rubber, params: rubberParams
        )
        addRoundedBox(
            center: SIMD3<Float>(xT, yRoof - 0.012, (zFront + zRear) * 0.5 - (insetFront - insetRear) * 0.5),
            size: SIMD3<Float>(0.030, 0.044, abs(zFront - zRear) - insetFront - insetRear + 0.02), roundness: 0.4,
            color: rubber, params: rubberParams
        )
        // A-pillar and C-pillar rubber gaskets follow the frame.
        addBeam(
            SIMD3<Float>(xB, yBelt + 0.02, zFront), SIMD3<Float>(xT, yRoof - 0.02, zFront - insetFront),
            width: 0.034, thickness: 0.044, color: rubber, params: rubberParams
        )
        addBeam(
            SIMD3<Float>(xT, yRoof - 0.02, zRear + insetRear + 0.020), SIMD3<Float>(xB, yBelt + 0.02, zRear + 0.026),
            width: 0.034, thickness: 0.044, color: rubber, params: rubberParams
        )
        // M31: satin dark beltline replaces the pale chrome strip so the
        // window edge reads as real trim, never a glowing blue-white line.
        addRoundedBox(
            center: SIMD3<Float>(side * (halfWidthBottom + 0.012), yBelt + 0.028, (zFront + zRear) * 0.5),
            size: SIMD3<Float>(0.012, 0.016, abs(zFront - zRear) * 0.94), roundness: 0.5,
            color: SIMD3<Float>(0.045, 0.050, 0.060), params: SIMD4<Float>(0.35, 0.48, 0.0, 0.0)
        )
    }

    /// M30 Harbor SUV: compact mid-size SUV greenhouse with upright pillars,
    /// a flat roof, roof rails, a near-vertical rear hatch and dark cladding.
    /// M31 rebuilds the rear as an upright tailgate with a flat hatch window
    /// and removes the long lower-door cladding planks.
    mutating func addM30SuvTop(car: M5CarBuild) {
        let L = car.L
        let zNose = car.zHull
        let hw = car.hw
        let belt = car.belt
        let paint = car.paint
        let paintParams = car.paintParams
        let glass = car.glass
        let glassParams = car.glassParams
        let dark = car.dark
        let darkParams = car.darkParams
        let chrome = car.chrome
        let chromeParams = car.chromeParams
        // M30 SUV proportions: 4.48 m long, 1.64 m tall, short rear overhang.
        let yBelt = belt + 0.035
        let yRoof = belt + 0.56
        let zFront = zNose * 0.30
        let zRear = -(L - 0.010)
        let insetFront: Float = 0.34
        let insetRear: Float = 0.13
        let wB = hw * 0.90
        let wT = hw * 0.80
        let zFT = zFront - insetFront
        let zRT = zRear + insetRear
        let zMid = (zFront + zRear) * 0.5 - 0.10
        let topGlass = yRoof + 0.046

        // Flat roof panel with soft rounded edges.
        addRoundedBox(
            center: SIMD3<Float>(0, yRoof + 0.016, (zFT + zRT) * 0.5 - 0.02),
            size: SIMD3<Float>(wT * 2.0 + 0.08, 0.060, abs(zFT - zRT) + 0.10), roundness: 0.30,
            color: paint, params: paintParams
        )
        // Satin roof rails.
        let railColor = SIMD3<Float>(0.10, 0.11, 0.13)
        let railParams = SIMD4<Float>(0.45, 0.44, 0.0, 0.0)
        for side in [Float(-1.0), Float(1.0)] {
            addBeam(
                SIMD3<Float>(side * wT * 0.84, topGlass + 0.020, zFT - 0.04),
                SIMD3<Float>(side * wT * 0.84, topGlass + 0.020, zRT + 0.04),
                width: 0.034, thickness: 0.030, color: railColor, params: railParams
            )
        }
        // Raked windshield.
        addQuad(
            SIMD3<Float>(-wB, yBelt, zFront), SIMD3<Float>(wB, yBelt, zFront),
            SIMD3<Float>(wT, yRoof, zFT), SIMD3<Float>(-wT, yRoof, zFT),
            normal: simd_normalize(SIMD3<Float>(0, 0.30, 1.0)), color: glass, params: glassParams
        )
        // Side glass: front and rear door panes with a slim painted B pillar.
        for side in [Float(-1.0), Float(1.0)] {
            let xB = side * (wB + 0.004)
            let xT = side * (wT + 0.004)
            let n = SIMD3<Float>(side, 0.08, 0.0)
            let fB0 = SIMD3<Float>(xB, yBelt + 0.035, zFront - 0.10)
            let fB1 = SIMD3<Float>(xB, yBelt + 0.035, zMid + 0.06)
            let fT1 = SIMD3<Float>(xT, topGlass - 0.040, zMid + 0.16)
            let fT0 = SIMD3<Float>(xT, topGlass - 0.040, zFT - 0.03)
            let rB0 = SIMD3<Float>(xB, yBelt + 0.035, zMid - 0.06)
            let rB1 = SIMD3<Float>(xB, yBelt + 0.035, zRear + 0.06)
            let rT1 = SIMD3<Float>(xT, topGlass - 0.040, zRT + 0.02)
            let rT0 = SIMD3<Float>(xT, topGlass - 0.040, zMid - 0.16)
            if side > 0 {
                addQuad(fB0, fB1, fT1, fT0, normal: n, color: glass, params: glassParams)
                addQuad(rB0, rB1, rT1, rT0, normal: n, color: glass, params: glassParams)
            } else {
                addQuad(fB1, fB0, fT0, fT1, normal: n, color: glass, params: glassParams)
                addQuad(rB1, rB0, rT0, rT1, normal: n, color: glass, params: glassParams)
            }
            // Slim painted B pillar between the panes.
            addRoundedBox(
                center: SIMD3<Float>(side * (wT + 0.002), (yBelt + topGlass) * 0.5 - 0.01, zMid),
                size: SIMD3<Float>(0.026, topGlass - yBelt - 0.05, 0.085), roundness: 0.35,
                color: paint, params: paintParams
            )
            // Window trim and A/C gaskets (satin dark beltline inside).
            addM27WindowTrim(
                car: car, side: side, zFront: zFront, zRear: zRear, yBelt: yBelt,
                yRoof: topGlass, insetFront: insetFront, insetRear: insetRear,
                halfWidthBottom: wB, halfWidthTop: wT
            )
        }
        // M31 upright tailgate: painted panel at the rear, flat inset hatch
        // window, handle strip, wiper, spoiler, skid plate and antenna.
        let tailgateZ = -(L - 0.020)
        addRoundedBox(
            center: SIMD3<Float>(0, (yBelt + yRoof) * 0.5 - 0.005, tailgateZ),
            size: SIMD3<Float>(wB * 1.82, yRoof - yBelt + 0.035, 0.052), roundness: 0.24,
            color: paint, params: paintParams
        )
        let glassZ = -(L + 0.007)
        let glassBot = yBelt + 0.065
        let glassTop = yRoof - 0.080
        let gwB = wB * 0.76
        let gwT = wT * 0.82
        addQuad(
            SIMD3<Float>(gwB, glassBot, glassZ), SIMD3<Float>(-gwB, glassBot, glassZ),
            SIMD3<Float>(-gwT, glassTop, glassZ), SIMD3<Float>(gwT, glassTop, glassZ),
            normal: SIMD3<Float>(0, 0, -1), color: glass, params: glassParams
        )
        // Tailgate handle strip, hatch seam and rear wiper (inside L + 0.01).
        addRoundedBox(
            center: SIMD3<Float>(0, yBelt + 0.022, -(L + 0.001)),
            size: SIMD3<Float>(wB * 0.62, 0.040, 0.016), roundness: 0.45,
            color: dark, params: darkParams
        )
        addBeam(
            SIMD3<Float>(-wT * 0.90, yBelt + 0.185, -(L - 0.004)),
            SIMD3<Float>(wT * 0.06, yBelt + 0.285, -(L - 0.004)),
            width: 0.016, thickness: 0.014, color: dark, params: darkParams
        )
        // Rear spoiler bridging the roof edge.
        addRoundedBox(
            center: SIMD3<Float>(0, yRoof + 0.006, zRT - 0.035),
            size: SIMD3<Float>(wT * 1.72, 0.050, 0.22), roundness: 0.35,
            color: paint, params: paintParams
        )
        // Rear bumper skid plate and short roof antenna.
        addRoundedBox(
            center: SIMD3<Float>(0, 0.385, -(L - 0.036)),
            size: SIMD3<Float>(hw * 1.15, 0.075, 0.056), roundness: 0.35,
            color: SIMD3<Float>(0.20, 0.22, 0.25), params: SIMD4<Float>(0.55, 0.34, 0.0, 0.0)
        )
        addRoundedBox(
            center: SIMD3<Float>(0.0, topGlass + 0.040, zRT + 0.24),
            size: SIMD3<Float>(0.045, 0.075, 0.18), roundness: 0.5,
            color: paint, params: paintParams
        )
    }

    mutating func addM5CoupeTop(car: M5CarBuild) {
        let zNose = car.zHull
        let hw = car.hw
        let belt = car.belt
        let paint = car.paint
        let paintParams = car.paintParams
        // M27 fixed-roof coupe: upright A/C pillars, flat roof panel and
        // tinted side glass, no fastback wedge.
        // M25 fastback glass greenhouse marker: dark glass and painted pillars.
        // M31: longer coupe cabin with a shorter rear deck, slimmer roof and
        // crisp pillars that meet the roof cleanly.
        let topY: Float = 0.29 + (car.L > 2.2 ? 0.53 : 0.50)
        let yBelt = belt + 0.035
        let yRoof = belt + 0.42
        let zFront = zNose * 0.32
        let zRear = -zNose * 0.80
        let insetFront: Float = 0.33
        let insetRear: Float = 0.34
        let wB = hw * 0.90
        let wT = hw * 0.80
        let zFT = zFront - insetFront
        let zRT = zRear + insetRear
        let roofTop = yRoof + 0.0435
        // Roof panel (flat, body colour, gently rounded edges).
        addRoundedBox(
            center: SIMD3<Float>(0, yRoof + 0.016, (zFT + zRT) * 0.5),
            size: SIMD3<Float>(wT * 2.0 + 0.06, 0.055, abs(zFT - zRT) + 0.09), roundness: 0.32,
            color: paint, params: paintParams
        )
        // Windshield and rear glass: flat raked panes.
        addQuad(
            SIMD3<Float>(-wB, yBelt, zFront), SIMD3<Float>(wB, yBelt, zFront),
            SIMD3<Float>(wT, yRoof, zFT), SIMD3<Float>(-wT, yRoof, zFT),
            normal: simd_normalize(SIMD3<Float>(0, 0.35, 1.0)), color: car.glass, params: car.glassParams
        )
        addQuad(
            SIMD3<Float>(wB, yBelt, zRear), SIMD3<Float>(-wB, yBelt, zRear),
            SIMD3<Float>(-wT, yRoof, zRT), SIMD3<Float>(wT, yRoof, zRT),
            normal: simd_normalize(SIMD3<Float>(0, 0.35, -1.0)), color: car.glass, params: car.glassParams
        )
        for side in [Float(-1.0), Float(1.0)] {
            let pB0 = SIMD3<Float>(side * (wB + 0.004), yBelt + 0.025, zFront - 0.04)
            let pB1 = SIMD3<Float>(side * (wB + 0.004), yBelt + 0.025, zRear + 0.04)
            let pT1 = SIMD3<Float>(side * (wT + 0.004), yRoof - 0.025, zRT + 0.04)
            let pT0 = SIMD3<Float>(side * (wT + 0.004), yRoof - 0.025, zFT - 0.02)
            let n = SIMD3<Float>(side, 0.10, 0.0)
            if side > 0 {
                addQuad(pB0, pB1, pT1, pT0, normal: n, color: car.glass, params: car.glassParams)
            } else {
                addQuad(pB1, pB0, pT0, pT1, normal: n, color: car.glass, params: car.glassParams)
            }
            // Painted A, B and C pillars, upright with a slight rake.
            addBeam(SIMD3<Float>(side * (wB + 0.010), yBelt, zFront), SIMD3<Float>(side * (wT + 0.010), yRoof, zFT), width: 0.048, thickness: 0.056, color: paint, params: paintParams)
            addBeam(SIMD3<Float>(side * (wB + 0.010), yBelt, (zFront + zRear) * 0.5), SIMD3<Float>(side * (wT + 0.010), yRoof, (zFT + zRT) * 0.5), width: 0.042, thickness: 0.054, color: paint, params: paintParams)
            addBeam(SIMD3<Float>(side * (wT + 0.010), yRoof, zRT), SIMD3<Float>(side * (wB + 0.010), yBelt, zRear), width: 0.048, thickness: 0.056, color: paint, params: paintParams)
            addM27WindowTrim(car: car, side: side, zFront: zFront, zRear: zRear, yBelt: yBelt, yRoof: yRoof, insetFront: insetFront, insetRear: insetRear, halfWidthBottom: wB, halfWidthTop: wT)
        }
        // Twin cream racing stripes over hood and roof.
        let stripeParams = SIMD4<Float>(0.30, 0.24, 0.0, 0.0)
        for offset in [Float(-0.14), Float(0.14)] {
            addRoundedBox(center: SIMD3<Float>(offset, topY + 0.003, zNose * 0.45), size: SIMD3<Float>(0.11, 0.012, zNose * 0.25), roundness: 0.5, color: car.cream, params: stripeParams)
            addRoundedBox(center: SIMD3<Float>(offset, topY + 0.003, zNose * 0.72), size: SIMD3<Float>(0.11, 0.012, zNose * 0.25), roundness: 0.5, color: car.cream, params: stripeParams)
            addRoundedBox(center: SIMD3<Float>(offset, topY + 0.003, zNose * 0.90), size: SIMD3<Float>(0.11, 0.012, zNose * 0.18), roundness: 0.5, color: car.cream, params: stripeParams)
            addRoundedBox(center: SIMD3<Float>(offset, roofTop + 0.004, (zFT + zRT) * 0.5), size: SIMD3<Float>(0.11, 0.010, abs(zFT - zRT) * 0.86), roundness: 0.5, color: car.cream, params: stripeParams)
        }
        // Subtle trunk lip.
        addRoundedBox(
            center: SIMD3<Float>(0, topY + 0.014, -zNose * 0.90),
            size: SIMD3<Float>(hw * 1.46, 0.026, 0.12), roundness: 0.35,
            color: car.paintDark, params: car.paintDarkParams
        )
    }

    mutating func addM5SedanTop(car: M5CarBuild) {
        let zNose = car.zHull
        let hw = car.hw
        let belt = car.belt
        let paint = car.paint
        let paintParams = car.paintParams
        // M27 three-box sedan: straight hood and trunk, upright A/B/C pillars,
        // flat roof and dark rubber window trim. No blue wedge or fastback.
        // M25 three-box sedan greenhouse marker: dark glass and painted pillars.
        let yBelt = belt + 0.03
        let yRoof = belt + 0.52
        let zFront = zNose * 0.33
        let zRear = -zNose * 0.66
        let insetFront: Float = 0.30
        let insetRear: Float = 0.24
        let wB = hw * 0.90
        let wT = hw * 0.80
        let zFT = zFront - insetFront
        let zRT = zRear + insetRear
        let midZ = (zFront + zRear) * 0.5
        let midZT = (zFT + zRT) * 0.5
        // Flat roof panel.
        addRoundedBox(
            center: SIMD3<Float>(0, yRoof + 0.020, (zFT + zRT) * 0.5),
            size: SIMD3<Float>(wT * 2.0 + 0.07, 0.080, abs(zFT - zRT) + 0.12), roundness: 0.22,
            color: paint, params: paintParams
        )
        // Flat raked windshield and rear window.
        addQuad(
            SIMD3<Float>(-wB, yBelt, zFront), SIMD3<Float>(wB, yBelt, zFront),
            SIMD3<Float>(wT, yRoof, zFT), SIMD3<Float>(-wT, yRoof, zFT),
            normal: simd_normalize(SIMD3<Float>(0, 0.30, 1.0)), color: car.glass, params: car.glassParams
        )
        addQuad(
            SIMD3<Float>(wB, yBelt, zRear), SIMD3<Float>(-wB, yBelt, zRear),
            SIMD3<Float>(-wT, yRoof, zRT), SIMD3<Float>(wT, yRoof, zRT),
            normal: simd_normalize(SIMD3<Float>(0, 0.40, -1.0)), color: car.glass, params: car.glassParams
        )
        for side in [Float(-1.0), Float(1.0)] {
            // Side glass panes between the pillars.
            let midZ = (zFront + zRear) * 0.5
            let midZT = (zFT + zRT) * 0.5
            let pB0 = SIMD3<Float>(side * (wB + 0.004), yBelt + 0.030, zFront - 0.05)
            let pB1 = SIMD3<Float>(side * (wB + 0.004), yBelt + 0.030, zRear + 0.05)
            let pT1 = SIMD3<Float>(side * (wT + 0.004), yRoof - 0.030, zRT + 0.05)
            let pT0 = SIMD3<Float>(side * (wT + 0.004), yRoof - 0.030, zFT - 0.03)
            let n = SIMD3<Float>(side, 0.09, 0.0)
            if side > 0 {
                addQuad(pB0, pB1, pT1, pT0, normal: n, color: car.glass, params: car.glassParams)
            } else {
                addQuad(pB1, pB0, pT0, pT1, normal: n, color: car.glass, params: car.glassParams)
            }
            // Upright painted A, B and C pillars.
            addBeam(SIMD3<Float>(side * (wB + 0.010), yBelt, zFront), SIMD3<Float>(side * (wT + 0.010), yRoof, zFT), width: 0.052, thickness: 0.062, color: paint, params: paintParams)
            addBeam(SIMD3<Float>(side * (wB + 0.012), yBelt, midZ), SIMD3<Float>(side * (wT + 0.012), yRoof, midZT), width: 0.050, thickness: 0.064, color: paint, params: paintParams)
            addBeam(SIMD3<Float>(side * (wT + 0.010), yRoof, zRT), SIMD3<Float>(side * (wB + 0.010), yBelt, zRear), width: 0.052, thickness: 0.062, color: paint, params: paintParams)
            addM27WindowTrim(car: car, side: side, zFront: zFront, zRear: zRear, yBelt: yBelt, yRoof: yRoof, insetFront: insetFront, insetRear: insetRear, halfWidthBottom: wB, halfWidthTop: wT)
        }
        // Shark-fin antenna and chrome tail trim.
        addEllipsoid(
            center: SIMD3<Float>(0, yRoof + 0.040, zRT + abs(zFT - zRT) * 0.22),
            radii: SIMD3<Float>(0.026, 0.030, 0.075), rings: 5, sectors: 8,
            color: car.paintDark, params: car.paintDarkParams
        )
    }

    mutating func addM5PickupTop(car: M5CarBuild) {
        let zNose = car.zHull
        let hw = car.hw
        let belt = car.belt
        let paint = car.paint
        let paintParams = car.paintParams
        // M27 SUV/crew-cab: upright boxy cab with flat roof, straight pillars
        // and a proper cargo bed behind it.
        let yBelt = belt + 0.03
        let yRoof = belt + 0.55
        let zFront = zNose * 0.34
        let zRear = -zNose * 0.10
        let insetFront: Float = 0.28
        let insetRear: Float = 0.14
        let wB = hw * 0.90
        let wT = hw * 0.82
        let zFT = zFront - insetFront
        let zRT = zRear + insetRear
        addRoundedBox(
            center: SIMD3<Float>(0, yRoof + 0.020, (zFT + zRT) * 0.5),
            size: SIMD3<Float>(wT * 2.0 + 0.07, 0.080, abs(zFT - zRT) + 0.14), roundness: 0.22,
            color: paint, params: paintParams
        )
        addQuad(
            SIMD3<Float>(-wB, yBelt, zFront), SIMD3<Float>(wB, yBelt, zFront),
            SIMD3<Float>(wT, yRoof, zFT), SIMD3<Float>(-wT, yRoof, zFT),
            normal: simd_normalize(SIMD3<Float>(0, 0.30, 1.0)), color: car.glass, params: car.glassParams
        )
        addRoundedBox(
            center: SIMD3<Float>(0, (yBelt + yRoof) * 0.5 + 0.02, zRear),
            size: SIMD3<Float>(wB * 1.8, yRoof - yBelt - 0.04, 0.07), roundness: 0.25,
            color: paint, params: paintParams
        )
        for side in [Float(-1.0), Float(1.0)] {
            let pB0 = SIMD3<Float>(side * (wB + 0.004), yBelt + 0.030, zFront - 0.05)
            let pB1 = SIMD3<Float>(side * (wB + 0.004), yBelt + 0.030, zRear - 0.02)
            let pT1 = SIMD3<Float>(side * (wT + 0.004), yRoof - 0.030, zRT - 0.02)
            let pT0 = SIMD3<Float>(side * (wT + 0.004), yRoof - 0.030, zFT - 0.03)
            let n = SIMD3<Float>(side, 0.09, 0.0)
            if side > 0 {
                addQuad(pB0, pB1, pT1, pT0, normal: n, color: car.glass, params: car.glassParams)
            } else {
                addQuad(pB1, pB0, pT0, pT1, normal: n, color: car.glass, params: car.glassParams)
            }
            addBeam(SIMD3<Float>(side * (wB + 0.010), yBelt, zFront), SIMD3<Float>(side * (wT + 0.010), yRoof, zFT), width: 0.052, thickness: 0.062, color: paint, params: paintParams)
            addBeam(SIMD3<Float>(side * (wB + 0.012), yBelt, (zFront + zRear) * 0.5), SIMD3<Float>(side * (wT + 0.012), yRoof, (zFT + zRT) * 0.5), width: 0.046, thickness: 0.060, color: paint, params: paintParams)
            addBeam(SIMD3<Float>(side * (wB + 0.010), yBelt, zRear), SIMD3<Float>(side * (wT + 0.010), yRoof, zRT), width: 0.052, thickness: 0.062, color: paint, params: paintParams)
            addM27WindowTrim(car: car, side: side, zFront: zFront, zRear: zRear, yBelt: yBelt, yRoof: yRoof, insetFront: insetFront, insetRear: insetRear, halfWidthBottom: wB, halfWidthTop: wT)
            // Bed side wall and rail.
            addRoundedBox(
                center: SIMD3<Float>(side * hw * 0.92, belt + 0.12, -zNose * 0.58),
                size: SIMD3<Float>(0.10, 0.34, zNose * 0.74), roundness: 0.25,
                color: paint, params: paintParams
            )
            addRoundedBox(
                center: SIMD3<Float>(side * hw * 0.92, belt + 0.30, -zNose * 0.58),
                size: SIMD3<Float>(0.14, 0.045, zNose * 0.78), roundness: 0.4,
                color: car.paintDark, params: car.paintDarkParams
            )
        }
        // Tailgate and bed floor.
        addRoundedBox(
            center: SIMD3<Float>(0, belt + 0.12, -zNose * 0.94),
            size: SIMD3<Float>(hw * 1.88, 0.34, 0.08), roundness: 0.25,
            color: paint, params: paintParams
        )
        addRoundedBox(
            center: SIMD3<Float>(0, belt + 0.02, -zNose * 0.58),
            size: SIMD3<Float>(hw * 1.72, 0.05, zNose * 0.70), roundness: 0.2,
            color: car.dark, params: car.darkParams
        )
        // Bed cargo: two crates.
        for (cx, cz, sz) in [(Float(-0.32), Float(-zNose * 0.42), Float(0.42)), (Float(0.30), Float(-zNose * 0.72), Float(0.36))] {
            addRoundedBox(
                center: SIMD3<Float>(cx, belt + 0.24, cz),
                size: SIMD3<Float>(sz, sz * 0.8, sz), roundness: 0.2,
                color: SIMD3<Float>(0.42, 0.30, 0.16), params: SIMD4<Float>(0.0, 0.82, 0.0, 0.0)
            )
        }
    }

    mutating func addM5ConvertibleTop(car: M5CarBuild) {
        let zNose = car.zHull
        let hw = car.hw
        let belt = car.belt
        let paint = car.paint
        let paintParams = car.paintParams
        // M25 open cockpit: dark tub, leather seats, low windshield and
        // chrome roll hoops instead of a closed glass canopy.
        addRoundedBox(
            center: SIMD3<Float>(0, belt + 0.015, -zNose * 0.16),
            size: SIMD3<Float>(hw * 1.52, 0.08, zNose * 1.02), roundness: 0.30,
            color: car.dark, params: car.darkParams
        )
        addRoundedBox(
            center: SIMD3<Float>(0, belt + 0.10, zNose * 0.28),
            size: SIMD3<Float>(hw * 1.44, 0.15, 0.18), roundness: 0.36,
            color: car.dark, params: car.darkParams
        )
        for side in [Float(-1.0), Float(1.0)] {
            addRoundedBox(
                center: SIMD3<Float>(side * hw * 0.34, belt + 0.15, -zNose * 0.26),
                size: SIMD3<Float>(hw * 0.50, 0.16, 0.46), roundness: 0.40,
                color: car.leather, params: car.leatherParams
            )
            addRoundedBox(
                center: SIMD3<Float>(side * hw * 0.34, belt + 0.36, -zNose * 0.48),
                size: SIMD3<Float>(hw * 0.50, 0.42, 0.13), roundness: 0.36,
                color: car.leather, params: car.leatherParams
            )
            // Chrome roll hoop behind each seat.
            addBeam(
                SIMD3<Float>(side * hw * 0.50, belt + 0.05, -zNose * 0.58),
                SIMD3<Float>(side * hw * 0.50, belt + 0.42, -zNose * 0.58),
                width: 0.050, thickness: 0.050, color: car.chrome, params: car.chromeParams
            )
        }
        // Low raked windshield with a chrome frame.
        addRoundedBox(
            center: SIMD3<Float>(0, belt + 0.20, zNose * 0.30),
            size: SIMD3<Float>(hw * 1.30, 0.30, 0.030), roundness: 0.20,
            color: car.glass, params: car.glassParams
        )
        for side in [Float(-1.0), Float(1.0)] {
            addBeam(
                SIMD3<Float>(side * hw * 0.66, belt + 0.04, zNose * 0.36),
                SIMD3<Float>(side * hw * 0.66, belt + 0.36, zNose * 0.24),
                width: 0.040, thickness: 0.040, color: car.chrome, params: car.chromeParams
            )
        }
        addBeam(
            SIMD3<Float>(-hw * 0.66, belt + 0.36, zNose * 0.24),
            SIMD3<Float>(hw * 0.66, belt + 0.36, zNose * 0.24),
            width: 0.040, thickness: 0.040, color: car.chrome, params: car.chromeParams
        )
        // Tonneau cover behind the seats.
        addRoundedBox(
            center: SIMD3<Float>(0, belt + 0.035, -zNose * 0.72),
            size: SIMD3<Float>(hw * 1.50, 0.055, zNose * 0.42), roundness: 0.35,
            color: paint, params: paintParams
        )
    }
}
