# Vice 1.25.0 (build 37) — M35 Graphics Overhaul Phase 2 and Visible Fixes

Vice 1.25.0 is an unsigned iPhone build of the M35 pass. It completes Phase 2 of the Vice Engine graphics overhaul and fixes the visible v1.24.0 flaws: closed roofs on every cabin car, night streak removal, clear headlights, a one-piece damaged bumper, better characters and police uniforms, rebuilt world materials, a soft sunset sun and individual lit facade windows.

## What changed in M35

- **Closed roofs and glass**: every car with a cabin (sedan, coupe, muscle, taxi, police, SUV, van, pickup) uses the new closed roof shell and greenhouse with opaque dark reflective mesh-pass glass (flag 32); only the convertible stays open (buggy and motorcycle have no cabin), with a raked windshield and side glass. Dents deform the roof skin, lining and pillars together. The blended glass pass now only draws the clear flag-34 headlight lens.
- **Night streaks**: clearcoat neon band and city glow removed; clustered specular is gated to night, only on smooth surfaces (roughness < 0.34, exponent >= 96), capped at 0.022 and skipped on car paint after dark; clearcoat highlights are damped ×(1−0.90·night), paint cubemap reflections ×(1−0.72·night) and paint SSR weight is 0.02 after dark. GI samples clamp at 1.6 and GI output at 0.75 so neon panels stay crisp. Night smoke streaks are gone.
- **Clear headlights**: new headlight cluster geometry with housing, two reflector bowls, LED strip and projector; working lamps use a bright clear lens, damaged lamps use a cracked lens with chips and exposed bowls (flag 34 lens in the glass pass).
- **Damaged bumper**: one continuous cover shell with wrapped corners, torn edge and dark cavity replaces the old wings, tabs and rim; grille intakes and valance are omitted behind a damaged cover.
- **Characters and police**: rebuilt skinned police duty uniform with gold badge, name bar, buttons, epaulettes, duty belt, buckle, holster, radio, trouser stripes, white gloves and peaked-cap band.
- **World materials and sky**: rebuilt road, sidewalk, promenade and lane paint; soft sunset sun and horizon haze; individual lit facade windows; calmer night bloom.
- **Phase 2 renderer (Medium/High)**: SSGI gather + denoise kernels, probe table, four 256 px clustered local light shadow tiles, light shafts, layered distance fog and AgX tone mapping; Low keeps the exact M34 workload (8 legacy lights, cubemap, ACES, no new passes).
- **Screenshots**: 288 offscreen PNGs, manifest and contact sheet: all 278 v1.24.0 shots with the same ids and cameras plus 10 new M35 shots (`m35_278_*` to `m35_287_*`).

## Build

- Version 1.25.0, build 37, tag `v1.25.0`.
- Assets: `Vice_v1.25.0.ipa` and `Vice_v1.25.0_screenshots.zip`.
- Unsigned IPA for sideloading.
- 92 Swift files (13 App, 57 Core, 22 Renderer), reusing the 39 @3x PNGs in `Vice/M29Assets`.
- Self-test covers M1 to M35 (version, quality tiers, Phase 2 tables and shaders, roofs, headlights, bumper, materials, characters, 288-shot catalog, docs, workflow, changelog).
- `CHANGELOG.md` records every v1.25.0 CI run and fix plus the full build log.
