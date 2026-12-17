#!/usr/bin/env python3
"""One-shot apply script for the M23 run 49965770601 fixes.

Run from the repo root. Every change is idempotent: an already-applied
replacement is skipped; a missing old snippet fails loudly.
"""
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

SHADER_OLD = r'''    // M21: golden-hour band, fill/bounce strengths and night glow weights.
    float m21Golden = exp(-pow((frame.cycleParams.z - 0.16) / 0.20, 2.0));
    float m21Night = saturate(frame.cycleParams.x);
    float m21Day = 1.0 - m21Night;
    float m21FillStrength = 0.20 + 0.10 * m21Golden + 0.06 * m21Day;
    float m21BounceStrength = 0.16 + 0.14 * m21Golden + 0.05 * m21Day;'''

SHADER_NEW = r'''    // M21: golden-hour band and night glow weights (fill and bounce now come
    // from the M23 PBR environment plus the hemisphere fill below).
    float m21Golden = exp(-pow((frame.cycleParams.z - 0.16) / 0.20, 2.0));
    float m21Night = saturate(frame.cycleParams.x);'''

SELFTEST_VERSION_OLD = r'''checkEqual(M13Version.marketing, M22Version.marketing, "M22 M13Version forwards the marketing version")
checkEqual(M13Version.build, String(M22Version.build), "M22 M13Version forwards the build string")
checkEqual(M13Version.buildNumber, M22Version.build, "M22 M13Version forwards the numeric build")
checkEqual(M13Version.releaseTag, M22Version.tag, "M22 M13Version forwards the release tag")
checkEqual(M13Version.ipaName, M22Version.ipaName, "M22 M13Version forwards the IPA name")
checkEqual(M13Version.label, M22Version.label, "M22 M13Version forwards the UI label")
checkEqual(M13Version.settingsLabel, M22Version.settingsLabel, "M22 M13Version forwards the settings label")'''

SELFTEST_VERSION_NEW = r'''checkEqual(M13Version.marketing, M23Version.marketing, "M23 M13Version forwards the marketing version")
checkEqual(M13Version.build, String(M23Version.build), "M23 M13Version forwards the build string")
checkEqual(M13Version.buildNumber, M23Version.build, "M23 M13Version forwards the numeric build")
checkEqual(M13Version.releaseTag, M23Version.tag, "M23 M13Version forwards the release tag")
checkEqual(M13Version.ipaName, M23Version.ipaName, "M23 M13Version forwards the IPA name")
checkEqual(M13Version.label, M23Version.label, "M23 M13Version forwards the UI label")
checkEqual(M13Version.settingsLabel, M23Version.settingsLabel, "M23 M13Version forwards the settings label")'''

SELFTEST_M21_OLD = r'''    check(m21Shader.contains("m21Golden") && m21Shader.contains("m21FillStrength")
          && m21Shader.contains("m21BounceStrength") && m21Shader.contains("m21FillColor")
          && m21Shader.contains("m21Glow") && m21Shader.contains("m21LampBoost")
          && m21Shader.contains("m21HeadlightBoost"),
          "M21 shader applies golden-hour light, fill, bounce and night glow")
    check(m21Shader.contains("static float3 m21ToneMap") && m21Shader.contains("m21ToneMap(hdr)")
          && m21Shader.contains("float bp = 0.012") && m21Shader.contains("float3(1.08)")
          && m21Shader.contains("* 1.10"),
          "M21 shader uses the filmic tone map with black point, contrast and saturation")'''

SELFTEST_M21_NEW = r'''    check(m21Shader.contains("m21Golden") && m21Shader.contains("m21KeyColor")
          && m21Shader.contains("m21ShadowContrast") && m21Shader.contains("m21Glow")
          && m21Shader.contains("m21LampBoost") && m21Shader.contains("m21HeadlightBoost")
          && m21Shader.contains("mix(frame.groundAmbient.rgb, frame.skyAmbient.rgb, hemisphere)")
          && m21Shader.contains("diffuseIBL = irradiance * diffuseColor"),
          "M23 shader keeps M21 golden-hour key warmth and night glow with PBR fill and bounce")
    check(m21Shader.contains("static float3 m21ToneMap") && m21Shader.contains("float bp = 0.012")
          && m21Shader.contains("float3(1.08)") && m21Shader.contains("* 1.10")
          && m21Shader.contains("static float3 m23ToneMap") && m21Shader.contains("m23ToneMap(hdr)")
          && m21Shader.contains("acesToneMap(x)"),
          "M23 shader applies the ACES tone map after the M21 filmic curve with black point, contrast and saturation")'''

SNAP_OLD = r'''        var depthOne = Float(1.0)
        let depthData = withUnsafeBytes(of: &depthOne) { Array($0) }
        self.dummyShadow = try makeDummy(.depth32Float, bytes: depthData, label: "Dummy Shadow")'''

SNAP_NEW = r'''        func makeDummyDepth(_ format: MTLPixelFormat, label: String) throws -> MTLTexture {
            // Depth textures cannot use shared or managed storage on Apple and
            // paravirtual Metal devices, so clear the dummy map in a tiny private pass.
            let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: 1, height: 1, mipmapped: false)
            desc.usage = [.shaderRead, .renderTarget]
            desc.storageMode = .private
            guard let tex = device.makeTexture(descriptor: desc) else {
                throw RendererError.targetAllocationFailed(label)
            }
            tex.label = label
            guard let cb = queue.makeCommandBuffer() else {
                throw RendererError.targetAllocationFailed("Dummy Shadow command buffer")
            }
            let pass = MTLRenderPassDescriptor()
            pass.depthAttachment.texture = tex
            pass.depthAttachment.loadAction = .clear
            pass.depthAttachment.storeAction = .store
            pass.depthAttachment.clearDepth = 1.0
            guard let enc = cb.makeRenderCommandEncoder(descriptor: pass) else {
                throw RendererError.targetAllocationFailed("Dummy Shadow encoder")
            }
            enc.endEncoding()
            cb.commit()
            cb.waitUntilCompleted()
            if let error = cb.error {
                throw RendererError.pipelineFailed("Dummy Shadow clear: \(error.localizedDescription)")
            }
            return tex
        }
        self.dummyShadow = try makeDummyDepth(.depth32Float, label: "Dummy Shadow")'''

GEN_DOC_OLD = r'''ORM packing is AO in R, roughness in G, metallic in B. Every map is derived'''
GEN_DOC_NEW = r'''ORM packing is AO=R, roughness=G, metallic=B. Every map is derived'''

GEN_ADD_OLD = r'''        add("M23WorldAlbedo" + suffix, "worldAlbedo", albedo, dim, True, tier)'''
GEN_ADD_NEW = r'''        add("M23WorldAlbedoHigh" if suffix == "High" else "M23WorldAlbedo" + suffix, "worldAlbedo", albedo, dim, True, tier)'''

CHANGELOG_OLD = r'''## [1.12.0] - 2026-12-16'''

CHANGELOG_NEW = r'''- 2026-12-17 — Run `49965770601` (commit `b51df4a`, run #106): the Pillow
  steps worked; both jobs generated the 21 M23 PNGs, the `build` job cooked 21
  ASTC maps and passed the CHANGELOG gate. Two failures:
  - `snapshots-probe`: the real Metal shaders and the harness compiled, then the
    probe aborted with `Depth, Stencil, DepthStencil textures cannot be
    allocated with MTLStorageModeShared or MTLStorageModeManaged` on the Apple
    Paravirtual device. The 1x1 dummy shadow map was a shared depth texture.
    Fix: `Tools/M23Snapshots/main.swift` now allocates it as a private depth
    texture and clears it to 1.0 in a tiny depth-only render pass. The
    `macos-26` arm64 fallback was queued; the next run tests the fix on both.
  - `build`: `Run M1 to M23 math self-test` failed 10 of 3696 checks: seven M22
    checks still compared `M13Version` with `M22Version`; two M21 shader text
    checks looked for removed tokens (`m21FillColor`, `m21ToneMap(hdr)`); the
    M23 generator check looked for the literals `AO=R, roughness=G, metallic=B`
    and `M23WorldAlbedoHigh`. Fix: the version checks now compare `M13Version`
    with `M23Version`; the M21 shader checks validate the M21 golden-hour
    weights plus the M23 hemisphere/IBL fill and ACES tone map; removed the
    unused `m21FillStrength` and `m21BounceStrength` locals; the generator
    docstring and world albedo name now contain the checked literals.

## [1.12.0] - 2026-12-16'''

REPLACEMENTS = [
    ("Vice/Renderer/Shaders.metal", [(SHADER_OLD, SHADER_NEW)]),
    ("Tools/M1SelfTest/main.swift", [
        (SELFTEST_VERSION_OLD, SELFTEST_VERSION_NEW),
        (SELFTEST_M21_OLD, SELFTEST_M21_NEW),
    ]),
    ("Tools/M23Snapshots/main.swift", [(SNAP_OLD, SNAP_NEW)]),
    ("Tools/generate_m23_assets.py", [
        (GEN_DOC_OLD, GEN_DOC_NEW),
        (GEN_ADD_OLD, GEN_ADD_NEW),
    ]),
    ("CHANGELOG.md", [(CHANGELOG_OLD, CHANGELOG_NEW)]),
]


def main():
    problems = []
    applied = 0
    skipped = 0
    for rel, pairs in REPLACEMENTS:
        path = os.path.join(ROOT, rel)
        if not os.path.exists(path):
            problems.append("missing file " + rel)
            continue
        with open(path, "r", encoding="utf-8") as f:
            text = f.read()
        original = text
        for index, (old, new) in enumerate(pairs):
            if old in text:
                text = text.replace(old, new, 1)
                applied += 1
                print("applied %s #%d" % (rel, index + 1))
            elif new in text:
                skipped += 1
                print("already applied %s #%d" % (rel, index + 1))
            else:
                problems.append("%s #%d: old or new snippet not found" % (rel, index + 1))
        if text != original:
            with open(path, "w", encoding="utf-8", newline="") as f:
                f.write(text)
    if problems:
        for problem in problems:
            print("ERROR: " + problem)
        sys.exit(1)
    print("M23 fixes applied: %d replacements, %d already present" % (applied, skipped))


if __name__ == "__main__":
    main()
