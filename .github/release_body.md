# Vice 1.26.0 (build 38) — M36 Cloud UI Test and Visible Fixes

Vice 1.26.0 is an unsigned iPhone build of the M36 pass. It adds a real cloud UI test on GitHub-hosted macOS runners, captures 500-10,000 gameplay screenshots as artifacts, fixes the visible v1.25.0 flaws and keeps all 288 earlier offscreen shots with 12 new close-up shots after them (300 offscreen shots).

## What changed in M36

- **Cloud UI test**: new `.github/workflows/ui-test.yml` builds the app for the iPhone simulator on the arm64 `macos-15` runner, boots 393 pt and 375 pt iPhone simulators, launches the app with `xcrun simctl`, drives every screen and control through the app's `-m36uitest` host command link (`Documents/m36_cmd.json` commands in, `Documents/m36_dump.json` on-screen layout dump out), captures the screen with an in-process Metal/UIKit frame grab (`Documents/m36_shot_<seq>.jpg`, with `xcrun simctl io screenshot` as fallback), saves resized PNG screenshots into `ui-shots` (500-10,000 shot gate) and writes `ui-test-report.json` plus `ui-test-report.md`. The report lists every screen and control visited, HUD overlap and clipped text findings measured from real UIKit frames, controls that did nothing, crashes, hangs, frame drops and the screenshot count. Each job is capped at 60 minutes. Final run [50734971552](https://github.com/Tyty97299/vice/actions/runs/50734971552) passed with 570 PNGs (d393 499, d375 71) in 21.4 minutes, all 11 screens, 0 dead controls, 0 crashes, 0 hangs; artifacts `m36-ui-shots` and `m36-ui-report`.
- **UI test driver**: `Tools/m36_ui_test.py` plans the scenario matrix (day, sunset, night, rain; beach, downtown, residential and industrial districts; landscape both ways and portrait lock evidence; 393 pt and 375 pt devices), drives the simulators one at a time through the app link, checks screen diffs and layout-dump changes, and logs the report. The app-side command link (`M36UILink` in `GameViewController.swift`) runs the real button, slider, switch, segmented-control, stick, camera, zoom and scroll handlers on the main thread.
- **Test hooks**: `Vice/Core/M36Core.swift` adds `M36LaunchOptions`, which parses `-m36uitest` plus scenario, quality, screen, time, district, wanted, damage, in-car, roadblock and first-run flags. `GameViewController.swift` applies the options, latches hold buttons for screenshots, and exposes accessibility identifiers on every HUD, menu, overlay and phone control.
- **Glass**: removed the speckle dots on car glass by taking glass out of the reflection composite, SSAO and SSGI paths, sampling the sky cubemap with an up-vector reflection, damping lamp specular on glass and zeroing clearcoat in the glass branch.
- **Night red paint**: damped direct night paint, lamp paint diffuse and specular, and the M34 light paint contribution so hot red rim streaks no longer appear.
- **Characters**: more natural faces, larger flatter palms with four separated curled fingers and a forward thumb, relaxed bent idle elbows with gentle arm sway.
- **Damaged cars**: removed the separate hanging bumper slabs and detached pieces; the one-piece damaged cover stays attached and the broken lamp recess is lighter so no dark hole remains.
- **Police roof bar**: near-black matte base and legs with permanent red and blue lenses instead of a dark brown block.
- **Buildings**: broke the long lit window strips into framed bays and individual panes, added floor bands and corner pilasters, and calmed the window emission.
- **Car silhouettes**: raked coupe and sedan cabins, narrower roofs, deeper shoulder roll-in and rocker tuck, fuller fender haunch and rounder roof crown for less boxy 1980s silhouettes.
- **Sidewalks**: darker warm-grey concrete, larger slabs, softer joints and lighter normal relief so the grid lines no longer glare.
- **Kept**: roofs, clear headlights, road material, skyline haze and night light pools stay as they looked in v1.25.0.

## Build

- Version 1.26.0, build 38, tag `v1.26.0`.
- Assets: `Vice_v1.26.0.ipa` and `Vice_v1.26.0_screenshots.zip` (all 300 offscreen shots, manifest and contact sheet; the cloud UI evidence shots are in the `ui-test.yml` artifacts).
- Unsigned IPA for sideloading. Low graphics tier stays light.
- 93 Swift files (13 App, 58 Core, 22 Renderer), reusing the 39 @3x PNGs in `Vice/M29Assets`.
- Self-test covers M1 to M36 (version, release rules, fix rules, UI test rules and launch options, 300-shot catalog, fix markers, docs, workflow, changelog).
- `CHANGELOG.md` records every v1.26.0 CI run and fix plus the full build log; `docs/CI-FAILURES.md` logs every failed cloud run and the final passed UI run 50734971552 (570 screenshots, 0 dead controls, 0 crashes, 0 hangs; report flags 89 HUD overlap and 75 clipped-text entries for follow-up).
