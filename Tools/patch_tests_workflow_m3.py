from pathlib import Path

# Self-test updates
p = Path('Tools/M1SelfTest/main.swift')
s = p.read_text()
s = s.replace('// M1 + M2 pure-math self-test.', '// M1 + M2 + M3 pure-math self-test.')
s = s.replace('checkEqual(MemoryLayout<FrameUniforms>.stride, 1008, "FrameUniforms stride is 1008")',
              'checkEqual(MemoryLayout<FrameUniforms>.stride, 1024, "FrameUniforms stride is 1024")')
s = s.replace('checkEqual(RenderSettings().sky, SkyPreset.night, "default sky is night for the neon street")',
              'checkEqual(RenderSettings().sky, SkyPreset.cycle, "default sky is the 6-minute day/night cycle")')
snippet = Path('Tools/m3_selftest_snippet.swift').read_text()
marker = '\nif failures.isEmpty {\n    print("M1+M2 self-test passed: \\(totalChecks) checks")'
if marker not in s:
    raise SystemExit('self-test tail marker not found')
s = s.replace(marker, '\n' + snippet + '\nif failures.isEmpty {\n    print("M1+M2+M3 self-test passed: \\(totalChecks) checks")', 1)
s = s.replace('print("M1+M2 self-test FAILED:', 'print("M1+M2+M3 self-test FAILED:')
p.write_text(s)

# Workflow updates
p = Path('.github/workflows/build-ipa.yml')
s = p.read_text()
old_step = '''      - name: Run M1 + M2 math self-test
        run: |
          set -o pipefail
          swiftc -O \\
            Vice/Renderer/Math.swift \\
            Vice/Renderer/PassTimestampRecorder.swift \\
            Vice/Renderer/ProceduralMesh.swift \\
            Vice/Core/RenderSettings.swift \\
            Vice/Core/SkyPresets.swift \\
            Vice/Core/CascadeMath.swift \\
            Vice/Core/ExposureMath.swift \\
            Vice/Core/RenderTypes.swift \\
            Vice/Core/ReflectionMath.swift \\
            Vice/Core/NightDriveCamera.swift \\
            Vice/Core/WetStreetMath.swift \\
            Vice/Core/ProceduralText.swift \\
            Tools/M1SelfTest/main.swift \\
            -o /tmp/vice-m2-selftest
          /tmp/vice-m2-selftest | tee /tmp/m2-selftest.log
'''
new_step = '''      - name: Run M1 + M2 + M3 math self-test
        run: |
          set -o pipefail
          swiftc -O \\
            Vice/Renderer/Math.swift \\
            Vice/Renderer/PassTimestampRecorder.swift \\
            Vice/Renderer/ProceduralMesh.swift \\
            Vice/Renderer/CityMeshes.swift \\
            Vice/Core/RenderSettings.swift \\
            Vice/Core/SkyPresets.swift \\
            Vice/Core/CascadeMath.swift \\
            Vice/Core/ExposureMath.swift \\
            Vice/Core/RenderTypes.swift \\
            Vice/Core/ReflectionMath.swift \\
            Vice/Core/NightDriveCamera.swift \\
            Vice/Core/WetStreetMath.swift \\
            Vice/Core/ProceduralText.swift \\
            Vice/Core/CityPlan.swift \\
            Vice/Core/CityStreamer.swift \\
            Vice/Core/PlayerController.swift \\
            Vice/Core/ThirdPersonCamera.swift \\
            Vice/Core/DayNightCycle.swift \\
            Vice/Core/MinimapMath.swift \\
            Tools/M1SelfTest/main.swift \\
            -o /tmp/vice-m3-selftest
          /tmp/vice-m3-selftest | tee /tmp/m3-selftest.log
'''
if old_step not in s:
    raise SystemExit('selftest workflow step not found')
s = s.replace(old_step, new_step, 1)
s = s.replace('''            MARKETING_VERSION=0.2.0 \\
            CURRENT_PROJECT_VERSION=3 \\''', '''            MARKETING_VERSION=0.3.0 \\
            CURRENT_PROJECT_VERSION=4 \\''')
s = s.replace('for fn in reflectionRTKernel reflectionSSRKernel reflectionCubemapKernel reflectionDenoiseKernel rainVertex rainFragment; do',
              'for fn in cityVertex cityShadowVertex meshFragment reflectionRTKernel reflectionSSRKernel reflectionCubemapKernel reflectionDenoiseKernel rainVertex rainFragment; do')
s = s.replace('''            /tmp/xcodebuild.log
            /tmp/m2-selftest.log''', '''            /tmp/xcodebuild.log
            /tmp/m3-selftest.log''')
start = s.index('      - name: Attach the IPA to a release')
new_release = '''      - name: Attach the IPA to a release
        if: success()
        uses: softprops/action-gh-release@v2
        with:
          tag_name: v0.3.0
          name: Vice 0.3.0 — Marisol on Foot (M3, unsigned)
          body: |
            Unsigned Vice 0.3.0 build (M3 Marisol city district), made by GitHub Actions on a macOS runner.

            M3 adds:
            - Deterministic Marisol district: fixed seed, 8 x 8 grid of 150 m cells (1.2 km x 1.2 km), roads, raised sidewalks, art-deco and modern buildings from 3 to 14 floors, courtyards, neon signs, a beach strip with sand, promenade, palms, lamps and an ocean edge. All geometry is generated in code and drawn from 43 shared instanced prototypes; no downloaded art.
            - Chunk streaming: 64 chunks, 2-chunk load and unload budgets per update, 5 x 5 window around the player (clipped at the map edge). HUD shows loaded chunk count and memory; streaming CPU bytes and Metal allocation are reported.
            - On foot: code-generated humanoid player, third-person shoulder camera, virtual stick, RUN, JUMP, SPRINT buttons, touch drag orbit and pinch zoom. Walk, run and sprint speeds, sprint stamina drain and regeneration, jump, gravity, ground snapping and kerb steps. Screen controls stay inside the landscape safe area.
            - Collision: circle-vs-AABB building boxes through a 3 x 3 chunk broadphase, analytic ground height, shoreline and city bounds. The player cannot enter a building or fall through the ground; empty chunks return empty lists safely.
            - Minimap: corner view of the ocean, beach, promenade and 8 x 8 city grid with a player heading arrow.
            - 6-minute day/night cycle (starts at dusk, 19:12) with a moving sun, interpolated sky presets and a night factor that switches neon, street lamps and lit windows on at night and off in daylight. Day/Night is the default sky; static M1/M2 sky presets remain in Graphics.
            - M1/M2 graphics stay: cascaded shadows, hardware ray-traced reflections over a static whole-city proxy (SSR or cubemap fallback), wet streets and puddles, rain, SSAO, bloom, auto exposure, EDR/ACES, Graphics screen.

            Controls (landscape):
            - Move stick (bottom left): walk in the camera direction. Hold RUN to run. Hold SPRINT to sprint while stamina lasts. JUMP jumps.
            - Drag anywhere outside the controls to orbit the camera. Pinch to zoom.
            - GRAPHICS (bottom centre): quality, sky, debug views, SSAO and bloom.

            Self-test: M1 + M2 + M3 math, layout, city, streaming, collision, player and camera checks run before the build.

            On-device visuals, touch feel, frame rate, ray-traced reflection behaviour, EDR headroom and GPU timestamps need a physical iPhone to confirm.

            Install with Sideloadly or AltStore using your own Apple ID. The app is unsigned, so it cannot go on the App Store, and it must be re-signed every 7 days with a free Apple ID.
          files: Vice-unsigned.ipa
          make_latest: true
          fail_on_unmatched_files: true
'''
s = s[:start] + new_release
p.write_text(s)
print('selftest and workflow patched')
