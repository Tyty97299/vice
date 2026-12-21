# Vice 1.27.0 (build 39) — M37 Layout, Control Hooks, AAA Graphics Pass and 324 Offscreen Shots

Vice 1.27.0 is an unsigned iPhone build of the M37 pass. It fixes the v1.26.0 layout faults, adds real control-hook round trips, merges the CI failure notes, runs the AAA graphics pass (FXAA anti-aliasing, restored night clearcoat reflections, stronger wet-night puddle reflections and rain ripples, golden-hour sky preset), keeps all 300 earlier offscreen shots and adds 24 M37 feature shots across day, golden hour, dusk, night, rain and wet night in four districts (324 offscreen shots). It leaves the v1.26.0 tag and release untouched.

## What changed in M37

- **Layout fixes**: main menu VICE/MARISOL logo stack no longer overlaps CONTINUE/SETTINGS; first-run card, graphics overlay, phone and pause hide the gameplay HUD underneath; phone tab bar sits below the PHONE title and status row; the graphics overlay uses a real scroll view with a sticky title/DONE header, 44 pt fully tappable rows and unscaled switches, and fits 375 pt devices; clipped 375 pt labels wrap, shrink or shorten.
- **Control hooks**: `btn_run`, `btn_sprint`, `overlay_*` switches and `settings_master` slider report `hook-ok` only after the real handler changes state, and the UI driver checks those round trips; the 375 pt device gets its own full time budget while 393 pt frame grabs stay cheap.
- **CI notes**: merged the five section files in `docs/CI-FAILURES-2026-12-20.md` through `-2026-12-21d.md` into `docs/CI-FAILURES.md` newest-first and deleted them; workflow files are updated through the GitHub app, never from inside a workflow.
- **Graphics**: FXAA edge anti-aliasing on Medium, High and Ultra (Low stays direct single-pass); clearcoat car paint keeps real sky and lamp reflections at night without hot streak artifacts; wet-night puddles and wet roads mirror lamps and neon more clearly; falling-rain ripples are stronger; a new Golden hour sky preset sits alongside Sunset, Dusk and Night.
- **Shots**: 324 offscreen pictures = 300 inherited shots with unchanged ids and cameras plus 24 M37 feature shots (`m37_300_*` to `m37_323_*`, six conditions x four districts), plus manifest and contact sheet.
- **Kept**: the 300-shot catalog, the 39 reused @3x PNGs in `Vice/M29Assets`, 93 Swift files (13 App, 58 Core, 22 Renderer), 32 shader functions, light Low tier and the 150 MB IPA cap.

## Build

- Version 1.27.0, build 39, tag `v1.27.0`.
- Assets: `Vice_v1.27.0.ipa` and `Vice_v1.27.0_screenshots.zip` (324 offscreen shots, manifest and contact sheet; UI evidence shots are in the `ui-test.yml` artifacts).
- Unsigned IPA for sideloading.
- Self-test covers M1 to M37 (version, release rules, 324-shot catalog, layout hooks, FXAA/golden-hour markers, docs, workflows and changelog).
- `CHANGELOG.md` records every v1.27.0 CI run and fix plus the full build log; `docs/CI-FAILURES.md` logs every failed cloud run.
