# Vice 1.24.0 (build 36) — M34 Vice Engine Graphics Phase 1, Handling and Pursuit

Vice 1.24.0 is an unsigned iPhone build of the M34 pass. It starts the Vice Engine graphics overhaul (Swift + Metal 3 + MSL, no external libraries), makes car handling more forgiving, makes police pursue and ram properly, rebuilds smoke, dents, bumper, headlight, glass and character limbs, and keeps every v1.23.0 shot and gameplay flow.

## What changed in M34

- **Vice Engine Phase 1**: triple-buffered frame ring (`M34FrameRing`), bindless-style material/frame/light tables with argument-buffer fallback (`M34ResourceTable`), engine math (ACES + AgX), 16x9x6 light cluster grid, baseline PBR hybrid pipeline and quality profiles with complete fallbacks. Low stays close to the legacy workload (8 lights, cubemap, ACES, no flake).
- **Visible graphics**: clustered dynamic lights from street lamps, neon accents, car headlights and red/blue police bars; soft PCF shadows; AgX tone mapping on Medium/High; clearcoat flake and city/neon paint reflections; SSR composite on paint and glass; stronger wet-road and puddle reflections; real tinted flag-32 glass pass; dark cabin interior behind glass.
- **Smoke**: soft alpha camera-facing billboards with grey-white gradient, growth/fade, soft radial falloff, low emission and bounded opacity so night smoke no longer blooms to white or red.
- **Dents and damage**: damaged cars use real deformed body/roof prototypes with concave shading (no pasted dent patches); one attached crumpled bumper cover with torn edge and dark cavity; dark broken headlight housing with reflector bowls, broken lens frame and angular shards; cracks confined to glass; shattered pane overlays fit the window.
- **Character**: thicker arms, legs, elbows, knees, hands and fingers.
- **Driving**: speed-sensitive steering lock, auto-centering, gentler throttle ramp, stronger ABS-like brakes, more grip and downforce, stability assist and softer collision response; proven by a headless handling self-test.
- **Police**: explicit ahead/behind spawns, closing distance at wanted 2/4/6, ram/PIT at close range, boxing at 4+ stars, roadblocks at high wanted, lights/siren and officers deploying on foot when the player stops.
- **Screenshots**: 278 offscreen PNGs, manifest and contact sheet: all 254 v1.23.0 shots with the same ids and cameras plus 24 new M34 3D shots (`m34_254_*` to `m34_277_*`).

## Build

- Version 1.24.0, build 36, tag `v1.24.0`.
- Assets: `Vice_v1.24.0.ipa` and `Vice_v1.24.0_screenshots.zip`.
- Unsigned IPA for sideloading.
- 90 Swift files (13 App, 56 Core, 21 Renderer), reusing the 39 @3x PNGs in `Vice/M29Assets`.
- Self-test covers M1 to M34 (version, quality tiers, frame ring, tables, AgX, lights, soft smoke, dent geometry, cracks, handling, pursuit, 278-shot catalog, docs, workflow, changelog).
- `CHANGELOG.md` records every v1.24.0 CI run and fix plus the full build log.
