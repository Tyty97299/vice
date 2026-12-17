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
        for by in [Float(0.025), Float(0.125), Float(0.225), Float(0.325)] {
            addEllipsoid(
                center: SIMD3<Float>(0.0, by, 0.129),
                radii: SIMD3<Float>(0.011, 0.011, 0.007),
                rings: 4, sectors: 8, color: SIMD3<Float>(0.82, 0.77, 0.62),
                params: SIMD4<Float>(0.15, 0.4, 0.0, 0.0)
            )
        }
        // Left chest pocket.
        addRoundedBox(
            center: SIMD3<Float>(0.098, 0.295, 0.115),
            size: SIMD3<Float>(0.078, 0.095, 0.016),
            roundness: 0.55, color: shirtDark, params: shirtParams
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
        // Nose, ears and brow ridge.
        addEllipsoid(center: SIMD3<Float>(0.0, 0.102, 0.104), radii: SIMD3<Float>(0.020, 0.033, 0.028), rings: 6, sectors: 10, color: skin * 0.97, params: skinParams)
        addEllipsoid(center: SIMD3<Float>(0.0, 0.083, 0.110), radii: SIMD3<Float>(0.026, 0.018, 0.022), rings: 5, sectors: 10, color: skin, params: skinParams)
        for side in [Float(-1.0), Float(1.0)] {
            addEllipsoid(center: SIMD3<Float>(side * 0.095, 0.108, 0.004), radii: SIMD3<Float>(0.017, 0.033, 0.025), rings: 5, sectors: 10, color: skin * 0.94, params: skinParams)
            // Eyes: sclera, iris, pupil and brow.
            addEllipsoid(center: SIMD3<Float>(side * 0.038, 0.131, 0.089), radii: SIMD3<Float>(0.017, 0.011, 0.012), rings: 5, sectors: 10, color: eyeWhite, params: eyeParams)
            addEllipsoid(center: SIMD3<Float>(side * 0.038, 0.130, 0.097), radii: SIMD3<Float>(0.009, 0.009, 0.006), rings: 5, sectors: 10, color: SIMD3<Float>(0.16, 0.10, 0.055), params: eyeParams)
            addEllipsoid(center: SIMD3<Float>(side * 0.038, 0.130, 0.101), radii: SIMD3<Float>(0.0045, 0.005, 0.004), rings: 4, sectors: 8, color: SIMD3<Float>(0.015, 0.015, 0.02), params: eyeParams)
            addRoundedBox(center: SIMD3<Float>(side * 0.040, 0.155, 0.092), size: SIMD3<Float>(0.042, 0.012, 0.014), roundness: 0.6, color: hair, params: hairParams)
            // Sideburn.
            addRoundedBox(center: SIMD3<Float>(side * 0.086, 0.138, 0.022), size: SIMD3<Float>(0.018, 0.062, 0.045), roundness: 0.6, color: hair, params: hairParams)
        }
        // Mouth.
        addRoundedBox(center: SIMD3<Float>(0.0, 0.060, 0.101), size: SIMD3<Float>(0.044, 0.009, 0.013), roundness: 0.6, color: skin * 0.62, params: skinParams)
        // Short dark hair: back cap, quiff and temple patches.
        addEllipsoid(center: SIMD3<Float>(0.0, 0.160, -0.026), radii: SIMD3<Float>(0.101, 0.083, 0.098), rings: 9, sectors: 16, color: hair, params: hairParams)
        addEllipsoid(center: SIMD3<Float>(0.0, 0.212, 0.040), radii: SIMD3<Float>(0.078, 0.040, 0.058), rings: 6, sectors: 14, color: hair, params: hairParams)
        addEllipsoid(center: SIMD3<Float>(0.0, 0.185, -0.075), radii: SIMD3<Float>(0.088, 0.072, 0.055), rings: 6, sectors: 12, color: hair, params: hairParams)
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
        let tyre = SIMD3<Float>(0.020, 0.023, 0.028)
        let tyreParams = SIMD4<Float>(0.02, 0.86, 0.0, 0.0)
        let silver = SIMD3<Float>(0.56, 0.59, 0.63)
        let silverParams = SIMD4<Float>(0.80, 0.30, 0.0, 0.0)
        let gunmetal = SIMD3<Float>(0.14, 0.15, 0.17)
        let gunmetalParams = SIMD4<Float>(0.82, 0.32, 0.0, 0.0)
        addXLoft([
            XLoftSection(x: -0.50, cy: 0, cz: 0, ry: 0.74, rz: 0.74, exponent: 0.96),
            XLoftSection(x: -0.455, cy: 0, cz: 0, ry: 0.94, rz: 0.94, exponent: 0.96),
            XLoftSection(x: -0.34, cy: 0, cz: 0, ry: 0.985, rz: 0.985, exponent: 0.96),
            XLoftSection(x: 0.34, cy: 0, cz: 0, ry: 0.985, rz: 0.985, exponent: 0.96),
            XLoftSection(x: 0.455, cy: 0, cz: 0, ry: 0.94, rz: 0.94, exponent: 0.96),
            XLoftSection(x: 0.50, cy: 0, cz: 0, ry: 0.74, rz: 0.74, exponent: 0.96)
        ], ringCount: 24, color: tyre, params: tyreParams)
        // Alloy rim barrel and lips.
        addXLoft([
            XLoftSection(x: -0.505, cy: 0, cz: 0, ry: 0.63, rz: 0.63, exponent: 0.96),
            XLoftSection(x: -0.47, cy: 0, cz: 0, ry: 0.585, rz: 0.585, exponent: 0.96),
            XLoftSection(x: -0.20, cy: 0, cz: 0, ry: 0.545, rz: 0.545, exponent: 0.96),
            XLoftSection(x: 0.20, cy: 0, cz: 0, ry: 0.545, rz: 0.545, exponent: 0.96),
            XLoftSection(x: 0.47, cy: 0, cz: 0, ry: 0.585, rz: 0.585, exponent: 0.96),
            XLoftSection(x: 0.505, cy: 0, cz: 0, ry: 0.63, rz: 0.63, exponent: 0.96)
        ], ringCount: 22, color: silver, params: silverParams)
        // Dark wheel face dish and brake disc.
        for side in [Float(-1.0), Float(1.0)] {
            addXLoft([
                XLoftSection(x: side * 0.475, cy: 0, cz: 0, ry: 0.555, rz: 0.555, exponent: 0.98),
                XLoftSection(x: side * 0.505, cy: 0, cz: 0, ry: 0.53, rz: 0.53, exponent: 0.98)
            ], ringCount: 20, color: gunmetal, params: gunmetalParams)
            // Five broad alloy spokes on each face.
            for k in 0..<5 {
                let angle = Float(k) * (2.0 * Float.pi / 5.0) + 0.12
                let radial = SIMD3<Float>(0.0, cosf(angle), sinf(angle))
                let tangent = SIMD3<Float>(0.0, -sinf(angle), cosf(angle))
                let center = SIMD3<Float>(side * 0.515, 0.0, 0.0) + radial * 0.345
                addOrientedBox(
                    center: center, axisX: SIMD3<Float>(1, 0, 0), axisY: radial, axisZ: tangent,
                    halfX: 0.045, halfY: 0.195, halfZ: 0.052, color: silver, params: silverParams
                )
                addOrientedBox(
                    center: center + SIMD3<Float>(side * 0.036, 0.0, 0.0), axisX: SIMD3<Float>(1, 0, 0), axisY: radial, axisZ: tangent,
                    halfX: 0.018, halfY: 0.170, halfZ: 0.030, color: silver * 0.86, params: silverParams
                )
            }
            // Centre cap and five lug nuts.
            addXLoft([
                XLoftSection(x: side * 0.49, cy: 0, cz: 0, ry: 0.19, rz: 0.19, exponent: 0.98),
                XLoftSection(x: side * 0.545, cy: 0, cz: 0, ry: 0.155, rz: 0.155, exponent: 0.98)
            ], ringCount: 18, color: silver, params: silverParams)
            for k in 0..<5 {
                let angle = Float(k) * (2.0 * Float.pi / 5.0)
                addEllipsoid(
                    center: SIMD3<Float>(side * 0.55, cosf(angle) * 0.10, sinf(angle) * 0.10),
                    radii: SIMD3<Float>(0.022, 0.035, 0.035), rings: 5, sectors: 8, color: gunmetal, params: gunmetalParams
                )
            }
        }
        // Brake disc visible behind the spokes.
        addXLoft([
            XLoftSection(x: -0.12, cy: 0, cz: 0, ry: 0.55, rz: 0.55, exponent: 0.99),
            XLoftSection(x: 0.12, cy: 0, cz: 0, ry: 0.55, rz: 0.55, exponent: 0.99)
        ], ringCount: 20, color: SIMD3<Float>(0.36, 0.37, 0.39), params: SIMD4<Float>(0.8, 0.36, 0.0, 0.0))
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

    /// Dark wheel well disc and rounded paint fender flare around one wheel.
    mutating func addM5WheelArch(car: M5CarBuild, side: Float, wheelZ: Float) {
        let archX = side * (car.hw + 0.030)
        addXLoft([
            XLoftSection(x: archX - 0.02, cy: car.R * 1.025, cz: wheelZ, ry: car.R * 1.055, rz: car.R * 1.10, exponent: 0.95),
            XLoftSection(x: archX + 0.02, cy: car.R * 1.025, cz: wheelZ, ry: car.R * 1.055, rz: car.R * 1.10, exponent: 0.95)
        ], ringCount: 18, color: SIMD3<Float>(0.010, 0.011, 0.013), params: SIMD4<Float>(0.05, 0.72, 0.0, 0.0))
        addEllipsoid(
            center: SIMD3<Float>(side * (car.hw + 0.018), car.R * 1.085, wheelZ),
            radii: SIMD3<Float>(0.062, car.R * 1.045, car.R * 1.30),
            rings: 8, sectors: 16, color: car.paint, params: car.paintParams
        )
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
        let chrome = SIMD3<Float>(0.62, 0.65, 0.68)
        let chromeParams = SIMD4<Float>(0.85, 0.30, 0.0, 0.0)
        let dark = SIMD3<Float>(0.028, 0.031, 0.036)
        let darkParams = SIMD4<Float>(0.15, 0.62, 0.0, 0.0)
        // M24: darker, richer tinted glass.
        let glass = SIMD3<Float>(0.012, 0.020, 0.030)
        let glassParams = SIMD4<Float>(0.88, 0.05, 0.0, 8.0)
        let trim = kind == .sedan ? chrome : paintDark
        let trimParams = kind == .sedan ? chromeParams : paintDarkParams
        let cream = SIMD3<Float>(0.93, 0.90, 0.82)
        let car = M5CarBuild(
            L: L, W: W, R: R, hw: hw, zHull: zHull, bottom: bottom, lowerH: lowerH, belt: belt,
            paint: paint, paintParams: paintParams, paintDark: paintDark, paintDarkParams: paintDarkParams,
            dark: dark, darkParams: darkParams, chrome: chrome, chromeParams: chromeParams,
            glass: glass, glassParams: glassParams, trim: trim, trimParams: trimParams,
            leather: leather, leatherParams: leatherParams, cream: cream
        )

        // Rounded lower hull loft: tapered nose and tail, curved shoulders.
        let profile: [(Float, Float, Float)] = [
            (-1.00, 0.60, 0.56), (-0.88, 0.86, 0.80), (-0.66, 0.97, 0.94),
            (-0.34, 1.00, 1.00), (0.02, 1.00, 1.00), (0.34, 0.985, 0.985),
            (0.62, 0.955, 0.90), (0.86, 0.875, 0.76), (1.00, 0.60, 0.54)
        ]
        let hullSections = profile.map { sample -> ZLoftSection in
            ZLoftSection(
                z: sample.0 * zHull, cx: 0.0, cy: bottom + lowerH * 0.5,
                rx: hw * sample.1, ry: lowerH * 0.5 * sample.2, exponent: exponent
            )
        }
        addZLoft(hullSections, ringCount: 22, color: paint, params: paintParams)
        // Dark rocker sills.
        for side in [Float(-1.0), Float(1.0)] {
            addRoundedBox(
                center: SIMD3<Float>(side * (hw - 0.018), bottom + 0.015, 0.0),
                size: SIMD3<Float>(0.060, 0.085, zHull * 1.30), roundness: 0.48,
                color: dark, params: darkParams
            )
        }
        // Wheel arches and paint flares at all four corners.
        let axleZ = def.wheelbase * 0.5
        for side in [Float(-1.0), Float(1.0)] {
            for sz in [Float(-1.0), Float(1.0)] {
                addM5WheelArch(car: car, side: side, wheelZ: sz * axleZ)
            }
        }

        // Bumpers, license plates and lower air dams.
        let chromeBumper = kind == .sedan || kind == .convertible
        let bumperColor = chromeBumper ? chrome : dark
        let bumperParams = chromeBumper ? chromeParams : darkParams
        let bumperWidth = hw * 2.0 + 0.05
        let bumperY = bottom + (kind == .pickup ? 0.13 : 0.11)
        let bumperH: Float = kind == .pickup ? 0.20 : 0.17
        for sign in [Float(-1.0), Float(1.0)] {
            addRoundedBox(
                center: SIMD3<Float>(0.0, bumperY, sign * (L - 0.085)),
                size: SIMD3<Float>(bumperWidth, bumperH, 0.15), roundness: 0.42,
                color: bumperColor, params: bumperParams
            )
            // Bright insert strip or dark lower air dam.
            if chromeBumper {
                addRoundedBox(
                    center: SIMD3<Float>(0.0, bottom + 0.035, sign * (L - 0.10)),
                    size: SIMD3<Float>(hw * 1.72, 0.075, 0.115), roundness: 0.45,
                    color: dark, params: darkParams
                )
            } else {
                addRoundedBox(
                    center: SIMD3<Float>(0.0, bumperY, sign * (L - 0.028)),
                    size: SIMD3<Float>(hw * 1.10, 0.038, 0.038), roundness: 0.5,
                    color: chrome, params: chromeParams
                )
            }
            // License plate.
            addRoundedBox(
                center: SIMD3<Float>(0.0, bumperY + 0.005, sign * (L - 0.008)),
                size: SIMD3<Float>(0.33, 0.105, 0.022), roundness: 0.35,
                color: cream, params: SIMD4<Float>(0.05, 0.52, 0.0, 0.0)
            )
        }

        // Headlight and tail-light lenses (unlit shells; moving cars overlay glow).
        for side in [Float(-1.0), Float(1.0)] {
            let lampX = side * hw * 0.66
            addRoundedBox(
                center: SIMD3<Float>(lampX, def.headlightY, L - 0.210),
                size: SIMD3<Float>(0.38, 0.18, 0.06), roundness: 0.55,
                color: chrome * 0.82, params: chromeParams
            )
            // M24: warm emissive headlight lens and red taillight lens. Both
            // are flag 8 and gated by night so they glow and bloom after dark.
            addRoundedBox(
                center: SIMD3<Float>(lampX, def.headlightY, L - 0.188),
                size: SIMD3<Float>(0.32, 0.135, 0.070), roundness: 0.60,
                color: SIMD3<Float>(1.0, 0.92, 0.78), params: SIMD4<Float>(0.10, 0.12, 2.4, 8.0)
            )
            addRoundedBox(
                center: SIMD3<Float>(lampX, def.taillightY, -(L - 0.210)),
                size: SIMD3<Float>(0.45, 0.16, 0.06), roundness: 0.55,
                color: chrome * 0.70, params: chromeParams
            )
            addRoundedBox(
                center: SIMD3<Float>(lampX, def.taillightY, -(L - 0.186)),
                size: SIMD3<Float>(0.39, 0.120, 0.070), roundness: 0.60,
                color: SIMD3<Float>(0.85, 0.06, 0.04), params: SIMD4<Float>(0.10, 0.14, 1.8, 8.0)
            )
        }

        // Wing mirrors, door handles, side trim and exhaust tips.
        for side in [Float(-1.0), Float(1.0)] {
            let armStart = SIMD3<Float>(side * hw * 0.88, belt + 0.055, zHull * 0.42)
            let armEnd = SIMD3<Float>(side * (hw + 0.070), belt + 0.115, zHull * 0.40)
            addBeam(armStart, armEnd, width: 0.045, thickness: 0.045, color: dark, params: darkParams)
            addRoundedBox(
                center: SIMD3<Float>(side * (hw + 0.098), belt + 0.140, zHull * 0.40),
                size: SIMD3<Float>(0.135, 0.088, 0.105), roundness: 0.50,
                color: paint, params: paintParams
            )
            addRoundedBox(
                center: SIMD3<Float>(side * (hw + 0.098), belt + 0.140, zHull * 0.40 - 0.058),
                size: SIMD3<Float>(0.098, 0.058, 0.014), roundness: 0.35,
                color: SIMD3<Float>(0.16, 0.23, 0.28), params: SIMD4<Float>(0.88, 0.05, 0.0, 8.0)
            )
            let handleColor = kind == .sedan || kind == .convertible ? chrome : paintDark
            let handleParams = kind == .sedan || kind == .convertible ? chromeParams : paintDarkParams
            for hz in [zHull * 0.16, -zHull * 0.36] {
                addRoundedBox(
                    center: SIMD3<Float>(side * (hw + 0.012), belt - 0.105, hz),
                    size: SIMD3<Float>(0.036, 0.034, 0.145), roundness: 0.5,
                    color: handleColor, params: handleParams
                )
            }
            if kind == .sedan || kind == .convertible {
                addRoundedBox(
                    center: SIMD3<Float>(side * (hw + 0.004), belt - 0.045, 0.0),
                    size: SIMD3<Float>(0.022, 0.028, zHull * 1.42), roundness: 0.5,
                    color: chrome, params: chromeParams
                )
            }
            // Twin exhaust tips.
            let ex = side * hw * 0.44
            addZLoft([
                ZLoftSection(z: -(L - 0.20), cx: ex, cy: bottom + 0.032, rx: 0.052, ry: 0.052, exponent: 1.0),
                ZLoftSection(z: -(L - 0.025), cx: ex, cy: bottom + 0.032, rx: 0.056, ry: 0.056, exponent: 1.0)
            ], ringCount: 12, color: chrome, params: chromeParams)
            addZLoft([
                ZLoftSection(z: -(L - 0.030), cx: ex, cy: bottom + 0.032, rx: 0.042, ry: 0.042, exponent: 1.0),
                ZLoftSection(z: -(L - 0.016), cx: ex, cy: bottom + 0.032, rx: 0.042, ry: 0.042, exponent: 1.0)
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
        case .police: addM5SedanTop(car: car)
        case .buggy: addM11BuggyTop(car: car)
        case .motorcycle: break
        }
    }

    mutating func addM5CoupeTop(car: M5CarBuild) {
        let zNose = car.zHull
        let hw = car.hw
        let belt = car.belt
        let paint = car.paint
        let paintParams = car.paintParams
        // Fastback glass greenhouse.
        addZLoft([
            ZLoftSection(z: -zNose * 0.60, cx: 0, cy: belt + 0.055, rx: hw * 0.60, ry: 0.045, exponent: 0.58),
            ZLoftSection(z: -zNose * 0.48, cx: 0, cy: belt + 0.150, rx: hw * 0.70, ry: 0.150, exponent: 0.58),
            ZLoftSection(z: -zNose * 0.22, cx: 0, cy: belt + 0.185, rx: hw * 0.70, ry: 0.165, exponent: 0.58),
            ZLoftSection(z: zNose * 0.06, cx: 0, cy: belt + 0.185, rx: hw * 0.69, ry: 0.165, exponent: 0.58),
            ZLoftSection(z: zNose * 0.30, cx: 0, cy: belt + 0.130, rx: hw * 0.66, ry: 0.115, exponent: 0.58),
            ZLoftSection(z: zNose * 0.42, cx: 0, cy: belt + 0.055, rx: hw * 0.58, ry: 0.040, exponent: 0.58)
        ], ringCount: 20, color: car.glass, params: car.glassParams)
        // Roof panel and body-colour pillars.
        addRoundedBox(
            center: SIMD3<Float>(0, belt + 0.352, -zNose * 0.07),
            size: SIMD3<Float>(hw * 1.36, 0.095, zNose * 0.56), roundness: 0.40,
            color: paint, params: paintParams
        )
        for side in [Float(-1.0), Float(1.0)] {
            addBeam(
                SIMD3<Float>(side * hw * 0.635, belt + 0.06, zNose * 0.40),
                SIMD3<Float>(side * hw * 0.665, belt + 0.335, zNose * 0.15),
                width: 0.050, thickness: 0.055, color: paint, params: paintParams
            )
            addBeam(
                SIMD3<Float>(side * hw * 0.630, belt + 0.06, -zNose * 0.57),
                SIMD3<Float>(side * hw * 0.660, belt + 0.330, -zNose * 0.30),
                width: 0.055, thickness: 0.060, color: paint, params: paintParams
            )
            addRoundedBox(
                center: SIMD3<Float>(side * hw * 0.695, belt + 0.020, -zNose * 0.05),
                size: SIMD3<Float>(0.024, 0.030, zNose * 0.82), roundness: 0.5,
                color: car.paintDark, params: car.paintDarkParams
            )
        }
        // Twin cream racing stripes over hood and roof.
        let stripeParams = SIMD4<Float>(0.30, 0.24, 0.0, 0.0)
        for offset in [Float(-0.14), Float(0.14)] {
            addRoundedBox(center: SIMD3<Float>(offset, belt + 0.022, zNose * 0.45), size: SIMD3<Float>(0.11, 0.013, zNose * 0.25), roundness: 0.5, color: car.cream, params: stripeParams)
            addRoundedBox(center: SIMD3<Float>(offset, belt + 0.002, zNose * 0.72), size: SIMD3<Float>(0.11, 0.013, zNose * 0.25), roundness: 0.5, color: car.cream, params: stripeParams)
            addRoundedBox(center: SIMD3<Float>(offset, belt - 0.022, zNose * 0.90), size: SIMD3<Float>(0.11, 0.013, zNose * 0.18), roundness: 0.5, color: car.cream, params: stripeParams)
            addRoundedBox(center: SIMD3<Float>(offset, belt + 0.405, -zNose * 0.07), size: SIMD3<Float>(0.11, 0.010, zNose * 0.50), roundness: 0.5, color: car.cream, params: stripeParams)
        }
        // Rear lip spoiler on two supports.
        addRoundedBox(center: SIMD3<Float>(0, belt + 0.185, -(car.L - 0.29)), size: SIMD3<Float>(hw * 1.64, 0.045, 0.21), roundness: 0.40, color: car.paintDark, params: car.paintDarkParams)
        for side in [Float(-1.0), Float(1.0)] {
            addBeam(
                SIMD3<Float>(side * hw * 0.56, belt + 0.035, -(car.L - 0.31)),
                SIMD3<Float>(side * hw * 0.56, belt + 0.170, -(car.L - 0.29)),
                width: 0.055, thickness: 0.10, color: car.paintDark, params: car.paintDarkParams
            )
        }
        // Front splitter and end plates.
        addRoundedBox(center: SIMD3<Float>(0, car.bottom, car.L - 0.115), size: SIMD3<Float>(hw * 1.82, 0.045, 0.21), roundness: 0.38, color: car.dark, params: car.darkParams)
        for side in [Float(-1.0), Float(1.0)] {
            addRoundedBox(center: SIMD3<Float>(side * hw * 0.90, car.bottom + 0.050, car.L - 0.125), size: SIMD3<Float>(0.036, 0.13, 0.20), roundness: 0.4, color: car.paintDark, params: car.paintDarkParams)
        }
        // Wide dark grille with chrome bar and badge.
        addRoundedBox(center: SIMD3<Float>(0, car.bottom + car.lowerH * 0.63, zNose + 0.005), size: SIMD3<Float>(hw * 0.98, 0.20, 0.07), roundness: 0.40, color: car.dark, params: car.darkParams)
        addRoundedBox(center: SIMD3<Float>(0, car.bottom + car.lowerH * 0.63 + 0.105, zNose + 0.020), size: SIMD3<Float>(hw * 1.00, 0.024, 0.045), roundness: 0.5, color: car.chrome, params: car.chromeParams)
        addRoundedBox(center: SIMD3<Float>(0, car.bottom + car.lowerH * 0.63 - 0.105, zNose + 0.020), size: SIMD3<Float>(hw * 1.00, 0.024, 0.045), roundness: 0.5, color: car.chrome, params: car.chromeParams)
        addRoundedBox(center: SIMD3<Float>(0, car.bottom + car.lowerH * 0.63, zNose + 0.045), size: SIMD3<Float>(0.05, 0.18, 0.025), roundness: 0.5, color: car.chrome, params: car.chromeParams)
        addEllipsoid(center: SIMD3<Float>(0, car.bottom + car.lowerH * 0.63, zNose + 0.060), radii: SIMD3<Float>(0.050, 0.050, 0.020), rings: 5, sectors: 10, color: SIMD3<Float>(0.80, 0.72, 0.36), params: SIMD4<Float>(0.85, 0.22, 0.0, 0.0))
        // Hood vents and rear diffuser fins.
        for side in [Float(-1.0), Float(1.0)] {
            addRoundedBox(center: SIMD3<Float>(side * hw * 0.42, belt - 0.040, zNose * 0.74), size: SIMD3<Float>(0.16, 0.022, 0.30), roundness: 0.45, color: car.paintDark, params: car.paintDarkParams)
        }
        addRoundedBox(center: SIMD3<Float>(0, car.bottom + 0.055, -(car.L - 0.14)), size: SIMD3<Float>(hw * 1.58, 0.11, 0.07), roundness: 0.4, color: car.dark, params: car.darkParams)
        for fx in [Float(-0.30), Float(0.0), Float(0.30)] {
            addRoundedBox(center: SIMD3<Float>(fx, car.bottom + 0.045, -(car.L - 0.10)), size: SIMD3<Float>(0.035, 0.12, 0.06), roundness: 0.4, color: car.paintDark, params: car.paintDarkParams)
        }
    }

    mutating func addM5SedanTop(car: M5CarBuild) {
        let zNose = car.zHull
        let hw = car.hw
        let belt = car.belt
        // Formal three-box glass greenhouse.
        addZLoft([
            ZLoftSection(z: -zNose * 0.68, cx: 0, cy: belt + 0.060, rx: hw * 0.60, ry: 0.045, exponent: 0.58),
            ZLoftSection(z: -zNose * 0.55, cx: 0, cy: belt + 0.150, rx: hw * 0.69, ry: 0.170, exponent: 0.58),
            ZLoftSection(z: -zNose * 0.40, cx: 0, cy: belt + 0.250, rx: hw * 0.71, ry: 0.260, exponent: 0.58),
            ZLoftSection(z: -zNose * 0.06, cx: 0, cy: belt + 0.250, rx: hw * 0.71, ry: 0.260, exponent: 0.58),
            ZLoftSection(z: zNose * 0.20, cx: 0, cy: belt + 0.240, rx: hw * 0.705, ry: 0.250, exponent: 0.58),
            ZLoftSection(z: zNose * 0.36, cx: 0, cy: belt + 0.160, rx: hw * 0.66, ry: 0.150, exponent: 0.58),
            ZLoftSection(z: zNose * 0.46, cx: 0, cy: belt + 0.060, rx: hw * 0.58, ry: 0.045, exponent: 0.58)
        ], ringCount: 22, color: car.glass, params: car.glassParams)
        // Roof panel with a dark glass sunroof.
        addRoundedBox(center: SIMD3<Float>(0, belt + 0.535, -zNose * 0.10), size: SIMD3<Float>(hw * 1.42, 0.092, zNose * 0.48), roundness: 0.40, color: car.paint, params: car.paintParams)
        addRoundedBox(center: SIMD3<Float>(0, belt + 0.585, -zNose * 0.05), size: SIMD3<Float>(hw * 0.66, 0.012, zNose * 0.22), roundness: 0.35, color: car.glass, params: SIMD4<Float>(0.80, 0.06, 0.0, 8.0))
        // Chrome window frame, pillars and belt trim.
        for side in [Float(-1.0), Float(1.0)] {
            addBeam(
                SIMD3<Float>(side * hw * 0.61, belt + 0.06, zNose * 0.44),
                SIMD3<Float>(side * hw * 0.67, belt + 0.505, zNose * 0.12),
                width: 0.045, thickness: 0.050, color: car.chrome, params: car.chromeParams
            )
            addBeam(
                SIMD3<Float>(side * hw * 0.705, belt + 0.02, -zNose * 0.06),
                SIMD3<Float>(side * hw * 0.69, belt + 0.505, -zNose * 0.06),
                width: 0.045, thickness: 0.050, color: car.chrome, params: car.chromeParams
            )
            addBeam(
                SIMD3<Float>(side * hw * 0.63, belt + 0.06, -zNose * 0.66),
                SIMD3<Float>(side * hw * 0.67, belt + 0.500, -zNose * 0.34),
                width: 0.050, thickness: 0.055, color: car.chrome, params: car.chromeParams
            )
            addRoundedBox(center: SIMD3<Float>(side * hw * 0.685, belt + 0.508, -zNose * 0.20), size: SIMD3<Float>(0.04, 0.04, zNose * 0.28), roundness: 0.5, color: car.chrome, params: car.chromeParams)
            addRoundedBox(center: SIMD3<Float>(side * hw * 0.44, belt - 0.110, 0.0), size: SIMD3<Float>(0.020, 0.035, zNose * 1.50), roundness: 0.5, color: car.chrome, params: car.chromeParams)
        }
        // Long hood and trunk bulges.
        addRoundedBox(center: SIMD3<Float>(0, belt + 0.035, zNose * 0.68), size: SIMD3<Float>(hw * 1.46, 0.072, zNose * 0.52), roundness: 0.45, color: car.paint, params: car.paintParams)
        addRoundedBox(center: SIMD3<Float>(0, belt + 0.025, -zNose * 0.63), size: SIMD3<Float>(hw * 1.46, 0.062, zNose * 0.44), roundness: 0.45, color: car.paint, params: car.paintParams)
        addRoundedBox(center: SIMD3<Float>(0, belt + 0.018, -zNose * 0.87), size: SIMD3<Float>(hw * 1.05, 0.026, 0.055), roundness: 0.5, color: car.chrome, params: car.chromeParams)
        // Chrome grille with five vertical slats.
        addRoundedBox(center: SIMD3<Float>(0, car.bottom + car.lowerH * 0.60, zNose + 0.005), size: SIMD3<Float>(hw * 0.72, 0.30, 0.07), roundness: 0.35, color: car.dark, params: car.darkParams)
        let gy = car.bottom + car.lowerH * 0.60
        addRoundedBox(center: SIMD3<Float>(0, gy + 0.155, zNose + 0.025), size: SIMD3<Float>(hw * 0.76, 0.035, 0.055), roundness: 0.5, color: car.chrome, params: car.chromeParams)
        addRoundedBox(center: SIMD3<Float>(0, gy - 0.155, zNose + 0.025), size: SIMD3<Float>(hw * 0.76, 0.035, 0.055), roundness: 0.5, color: car.chrome, params: car.chromeParams)
        for side in [Float(-1.0), Float(1.0)] {
            addRoundedBox(center: SIMD3<Float>(side * hw * 0.36, gy, zNose + 0.025), size: SIMD3<Float>(0.035, 0.31, 0.055), roundness: 0.5, color: car.chrome, params: car.chromeParams)
        }
        for k in -2...2 {
            addRoundedBox(center: SIMD3<Float>(Float(k) * hw * 0.130, gy, zNose + 0.032), size: SIMD3<Float>(0.028, 0.25, 0.035), roundness: 0.5, color: car.chrome, params: car.chromeParams)
        }
        addEllipsoid(center: SIMD3<Float>(0, gy, zNose + 0.075), radii: SIMD3<Float>(0.052, 0.052, 0.026), rings: 5, sectors: 10, color: car.chrome, params: car.chromeParams)
        // Slim chrome trim along the tail panel.
        addRoundedBox(center: SIMD3<Float>(0, belt - 0.04, -(car.L - 0.215)), size: SIMD3<Float>(hw * 1.18, 0.045, 0.035), roundness: 0.5, color: car.chrome, params: car.chromeParams)
    }

    mutating func addM5PickupTop(car: M5CarBuild) {
        let zNose = car.zHull
        let hw = car.hw
        let belt = car.belt
        let paint = car.paint
        let paintParams = car.paintParams
        // Tall cab glass greenhouse.
        addZLoft([
            ZLoftSection(z: -0.34, cx: 0, cy: belt - 0.020, rx: hw * 0.62, ry: 0.040, exponent: 0.58),
            ZLoftSection(z: -0.16, cx: 0, cy: belt + 0.100, rx: hw * 0.80, ry: 0.260, exponent: 0.58),
            ZLoftSection(z: 0.10, cx: 0, cy: belt + 0.250, rx: hw * 0.82, ry: 0.310, exponent: 0.58),
            ZLoftSection(z: 0.52, cx: 0, cy: belt + 0.250, rx: hw * 0.82, ry: 0.310, exponent: 0.58),
            ZLoftSection(z: 0.84, cx: 0, cy: belt + 0.170, rx: hw * 0.78, ry: 0.220, exponent: 0.58),
            ZLoftSection(z: 1.05, cx: 0, cy: belt + 0.010, rx: hw * 0.68, ry: 0.050, exponent: 0.58)
        ], ringCount: 20, color: car.glass, params: car.glassParams)
        // Roof panel and pillars.
        addRoundedBox(center: SIMD3<Float>(0, belt + 0.570, 0.28), size: SIMD3<Float>(hw * 1.66, 0.092, 1.05), roundness: 0.38, color: paint, params: paintParams)
        for side in [Float(-1.0), Float(1.0)] {
            addBeam(
                SIMD3<Float>(side * hw * 0.69, belt + 0.03, 1.04),
                SIMD3<Float>(side * hw * 0.80, belt + 0.520, 0.62),
                width: 0.055, thickness: 0.060, color: paint, params: paintParams
            )
            addBeam(
                SIMD3<Float>(side * hw * 0.64, belt + 0.02, -0.30),
                SIMD3<Float>(side * hw * 0.80, belt + 0.515, -0.02),
                width: 0.060, thickness: 0.065, color: paint, params: paintParams
            )
            addBeam(
                SIMD3<Float>(side * hw * 0.82, belt + 0.02, 0.22),
                SIMD3<Float>(side * hw * 0.80, belt + 0.515, 0.22),
                width: 0.050, thickness: 0.050, color: car.dark, params: car.darkParams
            )
        }
        // Raised hood bulge and centre crease.
        addRoundedBox(center: SIMD3<Float>(0, belt + 0.035, zNose * 0.58), size: SIMD3<Float>(hw * 1.52, 0.075, zNose * 0.62), roundness: 0.45, color: paint, params: paintParams)
        addRoundedBox(center: SIMD3<Float>(0, belt + 0.078, zNose * 0.58), size: SIMD3<Float>(0.34, 0.028, zNose * 0.58), roundness: 0.45, color: paint * 1.08, params: paintParams)
        // Open cargo bed with walls, floor ribs, tailgate and tie rails.
        let bedFrontZ: Float = -0.42
        let bedRearZ: Float = -zNose + 0.06
        let bedMid = (bedFrontZ + bedRearZ) * 0.5
        let bedLen = bedFrontZ - bedRearZ
        addRoundedBox(center: SIMD3<Float>(0, belt + 0.025, bedMid), size: SIMD3<Float>(hw * 1.58, 0.060, bedLen), roundness: 0.4, color: car.dark, params: car.darkParams)
        for side in [Float(-1.0), Float(1.0)] {
            addRoundedBox(center: SIMD3<Float>(side * (hw - 0.065), belt + 0.170, bedMid), size: SIMD3<Float>(0.13, 0.36, bedLen), roundness: 0.40, color: paint, params: paintParams)
            addRoundedBox(center: SIMD3<Float>(side * (hw - 0.065), belt + 0.368, bedMid), size: SIMD3<Float>(0.16, 0.045, bedLen), roundness: 0.45, color: car.dark, params: car.darkParams)
            addRoundedBox(center: SIMD3<Float>(side * (hw + 0.012), belt + 0.060, bedMid), size: SIMD3<Float>(0.035, 0.035, bedLen * 0.82), roundness: 0.5, color: car.chrome, params: car.chromeParams)
        }
        addRoundedBox(center: SIMD3<Float>(0, belt + 0.170, bedRearZ), size: SIMD3<Float>(hw * 1.94, 0.35, 0.11), roundness: 0.40, color: paint, params: paintParams)
        addRoundedBox(center: SIMD3<Float>(0, belt + 0.250, bedRearZ - 0.058), size: SIMD3<Float>(0.55, 0.045, 0.040), roundness: 0.5, color: car.chrome, params: car.chromeParams)
        addRoundedBox(center: SIMD3<Float>(0, belt + 0.170, bedFrontZ), size: SIMD3<Float>(hw * 1.90, 0.35, 0.10), roundness: 0.40, color: paint, params: paintParams)
        for k in 0..<5 {
            let rx = -hw * 0.60 + Float(k) * hw * 0.30
            addRoundedBox(center: SIMD3<Float>(rx, belt + 0.062, bedMid), size: SIMD3<Float>(0.045, 0.018, bedLen * 0.90), roundness: 0.4, color: car.paintDark, params: car.paintDarkParams)
        }
        // Cargo: two wooden crates with straps and a canvas tarp roll.
        let wood = SIMD3<Float>(0.43, 0.30, 0.16)
        let woodParams = SIMD4<Float>(0.0, 0.76, 0.0, 0.0)
        addRoundedBox(center: SIMD3<Float>(-0.36, belt + 0.225, bedMid - 0.34), size: SIMD3<Float>(0.66, 0.36, 0.72), roundness: 0.35, color: wood, params: woodParams)
        for sx in [Float(-0.50), Float(-0.22)] {
            addRoundedBox(center: SIMD3<Float>(sx, belt + 0.225, bedMid - 0.34), size: SIMD3<Float>(0.050, 0.372, 0.732), roundness: 0.35, color: car.dark, params: car.darkParams)
        }
        addRoundedBox(center: SIMD3<Float>(0.34, belt + 0.172, bedMid + 0.36), size: SIMD3<Float>(0.52, 0.26, 0.54), roundness: 0.35, color: wood * 0.85, params: woodParams)
        addXLoft([
            XLoftSection(x: -0.52, cy: belt + 0.185, cz: bedMid + 0.78, ry: 0.165, rz: 0.165, exponent: 1.0),
            XLoftSection(x: 0.52, cy: belt + 0.185, cz: bedMid + 0.78, ry: 0.165, rz: 0.165, exponent: 1.0)
        ], ringCount: 14, color: SIMD3<Float>(0.15, 0.145, 0.125), params: SIMD4<Float>(0.0, 0.88, 0.0, 0.0))
        // Chrome roll bar behind the cab.
        for side in [Float(-1.0), Float(1.0)] {
            addBeam(
                SIMD3<Float>(side * hw * 0.72, belt + 0.06, -0.28),
                SIMD3<Float>(side * hw * 0.70, 1.615, -0.36),
                width: 0.058, thickness: 0.058, color: car.chrome, params: car.chromeParams
            )
        }
        addBeam(
            SIMD3<Float>(-hw * 0.70, 1.615, -0.36), SIMD3<Float>(hw * 0.70, 1.615, -0.36),
            width: 0.062, thickness: 0.062, color: car.chrome, params: car.chromeParams
        )
        // Dark grille with two chrome bars.
        addRoundedBox(center: SIMD3<Float>(0, belt - 0.12, zNose + 0.005), size: SIMD3<Float>(hw * 1.02, 0.30, 0.07), roundness: 0.35, color: car.dark, params: car.darkParams)
        for dy in [Float(-0.05), Float(-0.19)] {
            addRoundedBox(center: SIMD3<Float>(0, belt + dy, zNose + 0.040), size: SIMD3<Float>(hw * 1.06, 0.040, 0.050), roundness: 0.5, color: car.chrome, params: car.chromeParams)
        }
        // Chrome bull bar and skid plate.
        for side in [Float(-1.0), Float(1.0)] {
            addBeam(
                SIMD3<Float>(side * 0.34, car.bottom + 0.02, car.L - 0.110),
                SIMD3<Float>(side * 0.34, belt + 0.03, car.L - 0.110),
                width: 0.060, thickness: 0.060, color: car.chrome, params: car.chromeParams
            )
        }
        for barY in [Float(car.bottom + 0.18), Float(car.bottom + 0.44), Float(belt + 0.02)] {
            addBeam(
                SIMD3<Float>(-hw * 0.80, barY, car.L - 0.112), SIMD3<Float>(hw * 0.80, barY, car.L - 0.112),
                width: 0.060, thickness: 0.060, color: car.chrome, params: car.chromeParams
            )
        }
        addRoundedBox(center: SIMD3<Float>(0, car.bottom + 0.020, car.L - 0.155), size: SIMD3<Float>(hw * 1.32, 0.050, 0.22), roundness: 0.35, color: car.dark, params: car.darkParams)
        // Side steps.
        for side in [Float(-1.0), Float(1.0)] {
            addRoundedBox(center: SIMD3<Float>(side * (hw + 0.055), car.bottom + 0.015, 0.20), size: SIMD3<Float>(0.14, 0.070, zNose * 0.55), roundness: 0.42, color: car.dark, params: car.darkParams)
        }
    }

    mutating func addM5ConvertibleTop(car: M5CarBuild) {
        let zNose = car.zHull
        let hw = car.hw
        let belt = car.belt
        // Dark open cockpit tub.
        addRoundedBox(center: SIMD3<Float>(0, belt + 0.015, -0.30), size: SIMD3<Float>(hw * 1.55, 0.055, 1.74), roundness: 0.42, color: car.dark, params: car.darkParams)
        // Cream leather seats and headrests.
        for side in [Float(-1.0), Float(1.0)] {
            let sx = side * 0.33
            addRoundedBox(center: SIMD3<Float>(sx, belt + 0.115, -0.44), size: SIMD3<Float>(0.44, 0.14, 0.52), roundness: 0.45, color: car.leather, params: car.leatherParams)
            addRoundedBox(center: SIMD3<Float>(sx, belt + 0.290, -0.71), size: SIMD3<Float>(0.44, 0.31, 0.14), roundness: 0.45, color: car.leather, params: car.leatherParams)
            addRoundedBox(center: SIMD3<Float>(sx, belt + 0.425, -0.72), size: SIMD3<Float>(0.26, 0.13, 0.11), roundness: 0.48, color: car.leather * 0.92, params: car.leatherParams)
            // Seat back piping.
            for px in [Float(-0.19), Float(0.19)] {
                addRoundedBox(center: SIMD3<Float>(sx + px, belt + 0.30, -0.635), size: SIMD3<Float>(0.020, 0.28, 0.020), roundness: 0.5, color: car.cream, params: car.leatherParams)
            }
        }
        // Dashboard, chrome trim and steering wheel.
        addRoundedBox(center: SIMD3<Float>(0, belt + 0.120, 0.34), size: SIMD3<Float>(hw * 1.44, 0.16, 0.26), roundness: 0.42, color: car.dark, params: car.darkParams)
        addRoundedBox(center: SIMD3<Float>(0, belt + 0.155, 0.478), size: SIMD3<Float>(hw * 1.30, 0.020, 0.020), roundness: 0.5, color: car.chrome, params: car.chromeParams)
        addZLoft([
            ZLoftSection(z: 0.15, cx: 0.315, cy: belt + 0.205, rx: 0.145, ry: 0.145, exponent: 0.98),
            ZLoftSection(z: 0.19, cx: 0.315, cy: belt + 0.205, rx: 0.145, ry: 0.145, exponent: 0.98)
        ], ringCount: 18, color: SIMD3<Float>(0.09, 0.075, 0.065), params: car.leatherParams)
        addEllipsoid(center: SIMD3<Float>(0.315, belt + 0.205, 0.198), radii: SIMD3<Float>(0.045, 0.045, 0.018), rings: 5, sectors: 10, color: car.chrome, params: car.chromeParams)
        addBeam(
            SIMD3<Float>(0.315, belt + 0.16, 0.30), SIMD3<Float>(0.315, belt + 0.205, 0.19),
            width: 0.045, thickness: 0.045, color: car.dark, params: car.darkParams
        )
        // Chrome-framed three-piece windshield.
        let baseY = belt + 0.06
        let topY: Float = 1.232
        let zBase: Float = 0.64
        let zTop: Float = 0.28
        let halfBottom = hw * 0.86
        let halfTop = hw * 0.76
        let centerHalf: Float = 0.30
        addCarAutoQuad(
            SIMD3<Float>(-centerHalf, baseY, zBase), SIMD3<Float>(centerHalf, baseY, zBase),
            SIMD3<Float>(centerHalf * 0.99, topY, zTop), SIMD3<Float>(-centerHalf * 0.99, topY, zTop),
            color: car.glass, params: car.glassParams
        )
        addCarAutoQuad(
            SIMD3<Float>(-halfBottom, baseY, zBase - 0.045), SIMD3<Float>(-centerHalf, baseY, zBase),
            SIMD3<Float>(-centerHalf * 0.99, topY, zTop), SIMD3<Float>(-halfTop, topY, zTop + 0.02),
            color: car.glass, params: car.glassParams
        )
        addCarAutoQuad(
            SIMD3<Float>(centerHalf, baseY, zBase), SIMD3<Float>(halfBottom, baseY, zBase - 0.045),
            SIMD3<Float>(halfTop, topY, zTop + 0.02), SIMD3<Float>(centerHalf * 0.99, topY, zTop),
            color: car.glass, params: car.glassParams
        )
        for side in [Float(-1.0), Float(1.0)] {
            addBeam(
                SIMD3<Float>(side * halfBottom, baseY - 0.02, zBase - 0.045),
                SIMD3<Float>(side * halfTop, topY + 0.012, zTop + 0.02),
                width: 0.050, thickness: 0.050, color: car.chrome, params: car.chromeParams
            )
            // Roll hoop behind each seat.
            addBeam(
                SIMD3<Float>(side * 0.34, belt + 0.12, -0.86),
                SIMD3<Float>(side * 0.34, 1.222, -0.90),
                width: 0.050, thickness: 0.050, color: car.chrome, params: car.chromeParams
            )
            // Chrome side cove stripe.
            addRoundedBox(center: SIMD3<Float>(side * (hw + 0.004), car.bottom + car.lowerH * 0.47, -0.10), size: SIMD3<Float>(0.022, 0.115, zNose * 0.62), roundness: 0.5, color: car.cream, params: SIMD4<Float>(0.25, 0.26, 0.0, 0.0))
        }
        addBeam(
            SIMD3<Float>(-halfTop, topY + 0.012, zTop + 0.02), SIMD3<Float>(halfTop, topY + 0.012, zTop + 0.02),
            width: 0.055, thickness: 0.050, color: car.chrome, params: car.chromeParams
        )
        addBeam(
            SIMD3<Float>(0, baseY, zBase), SIMD3<Float>(0, topY, zTop),
            width: 0.026, thickness: 0.028, color: car.chrome, params: car.chromeParams
        )
        // Roll hoop top bar.
        addBeam(
            SIMD3<Float>(-0.34, 1.222, -0.90), SIMD3<Float>(0.34, 1.222, -0.90),
            width: 0.050, thickness: 0.050, color: car.chrome, params: car.chromeParams
        )
        // Folded canvas soft top on the rear deck.
        addRoundedBox(center: SIMD3<Float>(0, belt + 0.185, -1.12), size: SIMD3<Float>(hw * 1.56, 0.17, 0.38), roundness: 0.50, color: SIMD3<Float>(0.13, 0.115, 0.095), params: SIMD4<Float>(0.0, 0.88, 0.0, 0.0))
        addRoundedBox(center: SIMD3<Float>(0, belt + 0.278, -1.10), size: SIMD3<Float>(hw * 1.46, 0.032, 0.31), roundness: 0.5, color: car.cream, params: car.leatherParams)
        for sx in [Float(-0.42), Float(0.0), Float(0.42)] {
            addEllipsoid(center: SIMD3<Float>(sx, belt + 0.300, -1.10), radii: SIMD3<Float>(0.030, 0.016, 0.030), rings: 4, sectors: 8, color: car.chrome, params: car.chromeParams)
        }
        // Twin cream hood stripes and rear deck seams.
        let stripeParams = SIMD4<Float>(0.30, 0.24, 0.0, 0.0)
        for offset in [Float(-0.14), Float(0.14)] {
            addRoundedBox(center: SIMD3<Float>(offset, belt + 0.028, zNose * 0.48), size: SIMD3<Float>(0.11, 0.013, zNose * 0.25), roundness: 0.5, color: car.cream, params: stripeParams)
            addRoundedBox(center: SIMD3<Float>(offset, belt + 0.002, zNose * 0.72), size: SIMD3<Float>(0.11, 0.013, zNose * 0.25), roundness: 0.5, color: car.cream, params: stripeParams)
            addRoundedBox(center: SIMD3<Float>(offset, belt - 0.030, zNose * 0.90), size: SIMD3<Float>(0.11, 0.013, zNose * 0.18), roundness: 0.5, color: car.cream, params: stripeParams)
        }
        for sz in [Float(-1.36), Float(-1.58)] {
            addRoundedBox(center: SIMD3<Float>(0, belt + 0.008, sz), size: SIMD3<Float>(hw * 1.30, 0.012, 0.025), roundness: 0.5, color: car.paintDark, params: car.paintDarkParams)
        }
        // Chrome grille with horizontal bars and badge.
        addRoundedBox(center: SIMD3<Float>(0, car.bottom + 0.20, zNose + 0.005), size: SIMD3<Float>(hw * 0.95, 0.17, 0.07), roundness: 0.35, color: car.dark, params: car.darkParams)
        for dy in [Float(0.155), Float(0.200), Float(0.245)] {
            addRoundedBox(center: SIMD3<Float>(0, car.bottom + dy, zNose + 0.040), size: SIMD3<Float>(hw * 0.98, 0.024, 0.045), roundness: 0.5, color: car.chrome, params: car.chromeParams)
        }
        addEllipsoid(center: SIMD3<Float>(0, car.bottom + 0.20, zNose + 0.064), radii: SIMD3<Float>(0.052, 0.052, 0.026), rings: 5, sectors: 10, color: car.chrome, params: car.chromeParams)
        addRoundedBox(center: SIMD3<Float>(0, 0.68, -(car.L - 0.215)), size: SIMD3<Float>(hw * 1.15, 0.045, 0.035), roundness: 0.5, color: car.chrome, params: car.chromeParams)
    }
}
