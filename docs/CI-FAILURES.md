# CI failures

This file logs every failed cloud run during the M36 cycle and what fixed it.
Each entry records the workflow, the failing job and step, the error line and
the follow-up commit or change.

## Merged failure-section rows (newest first)

Merged from `CI-FAILURES-2026-12-20.md`, `CI-FAILURES-2026-12-21.md`, `CI-FAILURES-2026-12-21b.md`, `CI-FAILURES-2026-12-21c.md` and `CI-FAILURES-2026-12-21d.md` (those files are deleted).

| Date (UTC) | Run | Time | Workflow | Failed step | What failed and how to fix |
| --- | --- | --- | --- | --- | --- |
| 2026-12-21 | 50730013753 | 05:19 | 05:19 | M36 cloud UI test (branch freebuff/ecba618220f35a8fbd15b630, commit 3856ee9) | Build, assets, texture cooking and the two simulator boots all passed; the UI test step ran 30.4 min (04:48:13 to 05:18:39 UTC) and exited 1 on the gate: `M36 UI test finished: passed=False shots=569 dead=8 overlaps=88 clipped=66 crashes=0 hangs=1 gaps=['controls never attempted: graphics_switches', '1 hang(s) recorded']`. Progress: 569 shots (gate 500 met) and every scenario was visited on d393: main_menu, gameplay, pause, settings, graphics_overlay, phone, first_run, hud_damage, police_chase, roadblock, loading. `quality_low` now has an effect (settings_quality index=0 was accepted). What still fails: (1) 88 overlaps and 66 clipped texts, worst on the 375 pt phone. (2) 8 dead controls, including `slider_master` (value 0.8, no_effect), `run` and `sprint` (btn_run / btn_sprint, no_effect). (3) 1 hang. (4) `graphics_switches` was never attempted, so the phone graphics switches are still ungated. (5) Speed: d393 spent 1.07 s per shot on average (p90 1.38 s, max 2.65 s) for 498 shots at 18.25 fps, so d375 only got 544 s and 71 shots and had no time for the full matrix; its boot layout dump also timed out twice (32 s and 65 s) before falling back. How to fix: start the d375 matrix earlier or give it its own full budget, and make each d393 shot cheaper (grab the frame without a full layout dump between shots) so both devices finish the matrix well under the 60 min cap; wait longer for the first layout dump after boot and retry the launch instead of falling back to a screenshot-only pass; fix the phone layout so nothing overlaps on 375 pt (ScrollView for the graphics page); give `btn_run`, `btn_sprint`, `slider_master` and `graphics_switches` real test hooks; find the hang in the driver log in the m36-ui-report artifact. Evidence: artifact m36-ui-shots (17409706215, 93.8 MB, 569 shots), report m36-ui-report (17409845762, 96 KB). |
| 2026-12-21 | 50722135889 | 04:33 | 04:33 | M36 cloud UI test (branch freebuff/ecba618220f35a8fbd15b630, commit 4128ae5) | The UI test step ran 39.8 min (03:41:59Z to 04:21:46Z, job 156516615939, macOS 15 arm64, Xcode 16.4) and then exited 1, so the whole run failed after 58m22s of its 60 min cap. The build, the asset cooking and both simulators (393 pt and 375 pt) succeeded, and the report and screenshot upload steps succeeded, so `m36-ui-report` and `m36-ui-shots` exist for this run. Exit code 1 from Tools/m36_ui_test.py means its own report says passed=false: a gate, or a driver exception caught at the end. The exact numbers (screenshots vs the 500-10000 gate, dead controls, HUD overlaps, clipped text, crashes, hangs, gaps) and the failing gate rows are in that artifact, both in `ui-test-report.md` and in the driver's last line; open them before changing code. How to fix: read `m36-ui-report` from run 50722135889 first, then apply the fixes from run 50716342216 that still stand: (1) grab frames from the app without a dump between shots and keep both devices parallel, because 500 shots in 35 min needs under 4 s per shot; (2) run hud_damage, police_chase, roadblock and graphics_overlay first in the matrix, not last; (3) reach the sliders through the command link and add enter_car/exit_car/drive_brake/drive_handbrake to the driving scenario; (4) put the phone graphics page in a ScrollView measured against the safe area so phone_motionblur, phone_bloom, phone_shake and the LIVE caption are reachable on 375 pt; (5) fix `quality_low` so the Low tier really applies; (6) fix the 375 pt d-pad and phone-card overlaps on money, speed and mission text; (7) keep the frame rate work: d375 dropped to 5.9 fps. No IPA and no release came from this run. |
| 2026-12-21 | 50716342216 | 03:27 | 03:27 | M36 cloud UI test (branch freebuff/ecba618220f35a8fbd15b630, commit 723b2a3) | Biggest jump so far and still under the gate: **274 screenshots** in 33.79 min (gate 500-10000), up from 57. d393 203 shots, d375 71 shots, both driven by the command/layout link with the in-app Metal/UIKit frame grab and a simctl fallback. 12 scenarios ran: d393 boot, main_menu, gameplay_day, gameplay_sunset, gameplay_night, gameplay_rain, gameplay_beach, gameplay_downtown; d375 boot, gameplay_day, gameplay_night, main_menu, settings, phone, first_run, driving. No crashes, no hangs, every pressed control changed the screen except `quality_low`. Frame rate improved: d393 avg 19.15 fps, min 13.6 (worst 230.38 ms); d375 avg 22.14 fps, min 5.9 (worst 437.67 ms, 78 of 92 samples slow). Still missing: screens graphics_overlay, hud_damage, police_chase and roadblock; controls slider_master, slider_music, slider_sfx, slider_sensitivity, enter_car, exit_car, drive_brake, drive_handbrake, graphics_quality, graphics_sky, graphics_debug, graphics_sliders, graphics_switches and graphics_done. `quality_low` does nothing on d375 (segmented control index 0 gives no change, so the Low tier likely never applies). Real app bugs, worse on the small phone: d375 off-screen elements `phone_motionblur`, `phone_bloom`, `phone_shake`, `BLOOM`, `CAMERA SHAKE` extend outside the viewport in the phone graphics page, so those switches cannot be reached; 20 HUD overlaps on d375 (VICE/AUDIO, VICE/Master, VICE/Music, AIM/Invert look, VICE PHONE/MAP, MOVE/START, PUNCH/$150, JUMP/High, JUMP/Night, JUMP/MINIMAL HUD, SPRINT/HUD OPACITY, PUNCH/100%, AIM/CLOSE PHONE, SWAP R/CLOSE PHONE and the JUMP/VICE launch overlaps) plus the same four on d393 (VICE/SETTINGS 64%, MARISOL/CONTINUE 100%, SWAP R/OFF 86%, JUMP/VICE 62%); 19 clipped texts, mostly the tutorial and mission lines on 375 pt (textW up to 373.5 pt) and the `LIVE · Low` line running off the viewport. How to fix: (1) 274 shots in 33.79 min is about 7.4 s per shot, so 500 needs about 62 min: cut that to under 4 s by grabbing frames from the app without a dump between shots and keep two devices parallel, then the same 35 min window covers 500+; (2) add the missing scenarios to the front of the matrix: hud_damage, police_chase, roadblock and graphics_overlay are the states Tylian most wants to see, so run them first, not last; (3) reach the sliders through the command link (`slider_master/music/sfx/sensitivity` are not in the dump) and add enter_car/exit_car/drive_brake/drive_handbrake to the driving scenario; (4) put the phone graphics page in a ScrollView measured against the safe area so `phone_motionblur`, `phone_bloom`, `phone_shake` and the `LIVE` caption are reachable on 375 pt, and let mission and tutorial labels wrap; (5) fix `quality_low` so it actually switches the tier; (6) fix the 375 pt control layout: the d-pad and the phone cards must not overlap the money, speed and mission text (MOVE/START 77%, PUNCH/$150 78%, JUMP/High and JUMP/Night 100%, AIM/CLOSE PHONE 75%); (7) keep the frame rate work going: d375 still drops to 5.9 fps, so cap effects by tier and cull off-screen draws. |
| 2026-12-21 | 50705486210 | 02:38 | 02:38 | M36 cloud UI test (branch freebuff/ecba618220f35a8fbd15b630, commit 5cf82f9) | No progress on the gate, and worse: 57 screenshots (gate 500-10000), down from 111. Job 156479351609 (`macos-15`, Xcode 16.4, iOS 18.5), test step 35.74 min from 02:01:59Z. Artifacts: `m36-ui-report` (33,775 B, artifact 17401383748) and `m36-ui-shots`. d393 (iPhone 16 Pro) 55 shots, d375 (iPhone SE 3rd gen) 2 shots, so the two devices still are not parallel. Only boot, main_menu, gameplay_day and gameplay_sunset ran on d393 (boot and main_menu on d375); the matrix never reached graphics_overlay, first_run, hud_damage, police_chase or roadblock and never attempted 27 controls (quality_low/medium/high, left_handed, invert_look, five sliders, handbrake, enter_car, exit_car, drive_*, phone_tabs, phone_settings, graphics_*, first_run_got_it). Cause 1: about 1.5 shots per minute, so 500 shots would need over 5 h; the command-and-dump loop is the bottleneck, not the screenshot. Cause 2: a hang on d393 in gameplay_sunset (`command tap seq 18 got no response from the app link`) ended the run there and sunset never handed over. Cause 3: d375 again got almost nothing. No crashes, but frame rate is poor: d393 avg 15.58 fps, min 8.7 (worst 374.71 ms); d375 avg 10.98 fps, min 3.9 (worst 484.43 ms), every sample slow. App bugs unchanged: "VICE" overlaps "SETTINGS" (64%), "MARISOL" overlaps "CONTINUE" (100%), "SWAP R" overlaps "OFF" (86%), "JUMP" overlaps "VICE" (62%), tutorial line "Drag to look. PHONE opens jobs, money, weapons and settings. Tap USE at doors." clipped on both devices (textW=404.8 pt). `reload`, `interact`, `horn` and `phone` reported hidden or covered in gameplay. How to fix: (1) stop driving the harness through the command link for every action: send one command batch per scenario and take screenshots with `simctl io screenshot` on a timer while it plays, so shots no longer wait on a dump; (2) add a watchdog that reconnects and retries once, then moves to the next scenario instead of ending the run on the first `no response`; (3) shard into 4 parallel jobs under 20 min (scenes, controls and settings, vehicle plus police, graphics plus phone plus first run) and start d375 at the same time as d393; (4) repair the missing `continue`, `quality_*` and slider ids in the on-device layout dump and fail fast when a dump has no ids; (5) fix the four HUD overlaps and let the tutorial label wrap on 375 pt; (6) investigate 15 fps: log frame time per subsystem in debug and cut the heaviest pass (shadow or post) on the Low tier. |
| 2026-12-21 | 50698391077 | 01:03 | 01:03 | M36 cloud UI test (branch freebuff/ecba618220f35a8fbd15b630, commit 495cb4a) | A large step forward, but the run still fails its own gate. The on-device command and layout dump link now works (`Host link launch ok: True, on-device layout dump ok: True`), hangs fell from 78 to 7, and the report and screenshots uploaded: `m36-ui-report` (18,889 B, artifact 17397647778) and `m36-ui-shots` (46,711,443 B, artifact 17397608760). Report: 111 screenshots in 35.43 min (started 2026-12-21T00:27:32Z, gate 500), 109 shots on d393 (iPhone 16 Pro) and 2 on d375 (iPhone SE 3rd gen), 1 crash, 7 hangs, 8 overlaps, 2 clipped texts. Cause 1: each capture costs too much. `capture menu_settings_01 failed` at 00:34:12Z came after two 12 s dump timeouts, and the primary matrix used up its 35 min budget at 01:01:47Z (`deadline reached`) and skipped gameplay_rain, gameplay_beach, gameplay_downtown, gameplay_residential, gameplay_industrial, controls, combat, vehicle, driving, police, roadblock, pause, settings, graphics_low, graphics_medium, graphics_high, phone, first_run, damage, landscape_right and portrait_lock. 109 shots in 35 min is about 19 s per shot, so 500 shots would need about 2.6 h, over the 60 min cap. Cause 2: d375 started with only 39 s left (`secondary matrix start, remaining 39s`) and got 2 screenshots, so the two devices are not parallel. Cause 3: crash at 00:30:43Z in boot (`app process missing in boot`) right after two dump timeouts; the app is not up when the first commands arrive. Cause 4: `continue` is `not_found` on main_menu (`no response`), so the id is missing from the layout dump. Real app bugs seen in the shots: "VICE" overlaps "SETTINGS" (64%), "MARISOL" overlaps "CONTINUE" (100%), "SWAP R" overlaps "OFF" (86%), "JUMP" overlaps "VICE" (62% at launch), and the tutorial line "Drag to look. PHONE opens jobs, money, weapons and settings. Tap USE at doors." is clipped on both devices (textW=404.8 pt). How to fix: (1) take the screenshot with `simctl io screenshot` first and read the layout dump once per screen state, never once per shot; (2) shard the matrix into 4 jobs (scenes, controls, vehicle and police, graphics plus phone plus first run) at under 20 min each, and run d393 and d375 as two parallel jobs so the small device is never squeezed into leftover time; (3) on a dump timeout reuse the last good dump and cap it at one retry, so one slow dump cannot burn four minutes; (4) retry `simctl launch` once and wait for the app pid before sending commands, and attach the crash log for the boot crash; (5) repair the `continue` accessibility id on main_menu and fail the step early when a dump has no ids at all; (6) fix the four HUD overlaps and let the tutorial label wrap to two lines on 375 pt. |
| 2026-12-20 | 50691803369 | 23:58 | 23:58 | M36 cloud UI test (branch freebuff/ecba618220f35a8fbd15b630, commit 7ea61f6) | The previous logging fix worked: `Report UI test summary` and `Upload UI evidence screenshots` both succeeded (artifact `m36-ui-shots`, 14.0 MB), and the warm-up session leak stayed fixed. The test itself still failed: 114 screenshots in 36.87 min (gate 500 to 10000), so the step exited 1. Cause from `ui-test-report.md` and `uitest-driver.log`: this pass launched the app with `simctl launch` plus the on-device command/layout link, and that link is unreliable. `layout dump failed` appears on both devices, 78 hangs were recorded, and 28 controls came back `not_found` with `no response` (continue, main_settings, pause, main_menu, settings_resume, quality_low/medium/high, left_handed, slider_hud_scale, move_stick, walk, run, sprint, jump, punch, heavy, aim, dodge, reload, shoulder, interact, horn, camera_orbit, camera_zoom, phone). 18 controls were never attempted (slider_master/music/sfx/sensitivity, handbrake, enter_car, exit_car, drive_accelerate/brake/steer/handbrake, graphics_quality/sky/debug/sliders/switches/done, first_run_got_it). Screens never reached: graphics_overlay, first_run, hud_damage, police_chase, roadblock. Runtime trouble: `simctl launch failed ... TIMEOUT after 30s` at main_menu, gameplay_day and gameplay_sunset, and about 30 `capture ... failed` lines (boot_gameplay, settings_*, phone_*, gameplay_day_*). The app ran on both devices (main_menu, gameplay, pause, settings, phone and loading were visited), so the app is fine; the harness cannot see or drive it. How to fix: (1) raise the layout-dump timeout, retry each dump 3 times and fall back to the accessibility snapshot before marking a control `not_found`; (2) re-read `Documents/m36_dump.json` on every capture so a stale dump cannot produce 28 false `not_found` controls; (3) print the on-device link error (missing file, bad JSON, timeout) in the report instead of plain `layout dump failed`; (4) retry `simctl launch` once with a longer timeout and reuse the running app when the second launch times out; (5) drive the missing sliders and car controls through the command link by name so the 18 never-attempted controls get covered; (6) keep the 500-shot gate but take screenshots from real input steps, not waits, so a scenario cannot end with 56 shots. |
| 2026-12-20 | 50686983051 | 22:54 | 22:54 | M36 cloud UI test (branch freebuff/ecba618220f35a8fbd15b630, commit 3578cf2, second attempt after 50657611725) | The warm-up fix worked: the job got past `Install Pillow`, `Generate assets and cook textures` (M15/M22/M23/M25-M29 atlases, ASTC cook), `Build the simulator app` (Vice 1.26.0, build 38, `default.metallib` present) and `Create and boot 393 pt and 375 pt iPhone simulators`. Then the test step failed, 41 min 39 s into the run, with `Process completed with exit code 1`, and it wrote no `ui-test-out/ui-shots` folder at all, so `Upload UI evidence screenshots` failed with `No files were found with the provided path: ui-test-out/ui-shots` and the run has no screenshots. `Report UI test summary` still ran, which means the script exited through a handled path. There is no `DEVICE_IN_USE` or `SESSION_NOT_FOUND` this time, so the session leak is fixed. How to fix: (1) in `Tools/m36_ui_test.py`, create `ui-test-out/ui-shots` at startup so the evidence upload always has a folder, and always write the run's error to `ui-test-out/report.json` and stderr before exiting, so the next failure names itself instead of only `exit code 1`. (2) Print the last agent-device error and the failing scenario name in the step summary. (3) Make `Upload UI evidence screenshots` `continue-on-error: true` so missing shots do not add a second red X. (4) Re-run the workflow once that logging is in and read the printed cause before changing any test logic. The app, assets and simulators are all fine; this is the test harness again. |
| 2026-12-20 | 50657611725 | 18:38 | 18:38 | M36 cloud UI test (branch freebuff/ecba618220f35a8fbd15b630, commit cefefe7) | The UI test reached only 113 screenshots (gate 500-10000) in 44.25 min and exited 1, so the whole run failed. Cause: the step before it ("Warm the agent-device iOS runner") left its session `m36_warm` open. Its close failed with `Error (COMMAND_FAILED): xcrun timed out after 15000ms`, so every later `agent-device open` was refused with `Error (DEVICE_IN_USE): Device is already in use by session "m36_warm"`, the driver fell back to plain `simctl launch`, accessibility snapshots never worked, and none of the 29 controls could be pressed (`SESSION_NOT_FOUND`). Gaps logged: screens never visited (graphics_overlay, first_run, hud_damage, police_chase, roadblock), 28 controls never attempted, overlap and clipped-text analysis not measured, and only 168 frame samples at avg 13.32 fps, all slow. How to fix: (1) make the warmup release the device for certain: after `agent-device close --session m36_warm`, retry up to 3 times, then `agent-device close --session` and `xcrun simctl terminate`/`shutdown` the UDID, and poll until `agent-device devices` shows the UDID free before the test step starts. (2) In Tools/m36_ui_test.py, when an open returns DEVICE_IN_USE, close the named holding session and retry with `--wait`, instead of silently falling back to simctl. (3) Fail the run fast (first 2 minutes) when agent-device cannot open the app or snapshots are unavailable, so a broken automation run does not burn 44 minutes. (4) Raise the per-scenario and overall time budget and make screenshots come from real input, not waits, so the 500-shot gate is reachable. The build, asset cooking and both simulators were fine; this is test-harness plumbing, not app code. |
| 2026-12-20 | 50657426969 | 17:34 | 17:34 | M35 apply patch (branch freebuff/ecba618220f35a8fbd15b630, commit fef8e56) | The job failed a few seconds in, on the input to `git apply`, before any code was touched: it downloads `m35.b64` from tmpfiles.org, checks it against a hard-coded sha256 and unzips it into `/tmp/m35.patch`. The check failed (`sha256sum: WARNING: 1 computed checksum did NOT match`, `/tmp/m35.b64: FAILED`), so `git apply`, the commit and the push never ran. The patch file is the problem, not the repo: the link had expired or the temp host changed the bytes after the checksum was written. How to fix: do not stage patches through a public temp file host with a pinned checksum. Commit the patch into the repo (for example `patches/m35.patch.gz`) or upload it as a workflow artifact, then apply it from there. If a temp host must be used, download first, verify, and re-upload a fresh copy with a checksum computed from the same bytes in one step. The runner image and checkout are fine (ubuntu-26.04, git 2.56.1, actions/checkout@v4; the Node.js 20 deprecation warning is harmless). |
| 2026-12-20 | 50643104309 | 16:06 | 16:06 | Build unsigned IPA (branch freebuff/ecba61822..., commit 9736a02) | The M36 build failed 5 of 4600 self-test checks, so "Build and package the unsigned IPA", the IPA artifact upload and "Publish v1.26.0 release assets" were all skipped. The "M36 offscreen snapshots (macos-15-intel probe)" job succeeded on the same run. Failures: (1) `FAIL: M26 UI labels show 1.26.0 and build 38` - a version label still shows an older version or build; set every UI label to 1.26.0 build 38. (2) `FAIL: M24 engine map lists all 93 Swift files (missing: )` - the engine map in docs/ does not match the 93 Swift files (the report prints an empty missing list, so the count logic and the docs disagree); regenerate the engine map or fix the count so the number and the file names match. (3) `FAIL: M24 engine map names M19Core, the gameplay hooks, M20Core, M21Core, M23Core, 93 Swift files and the uniform layouts` - the same engine map must name every module and list the uniform layouts; add the M36 files and layouts. (4) `FAIL: M21 workflow cooks assets, checks the bundled M21Assets folder and enforces the 150 MB IPA cap` - after the M36 workflow edits, the asset cook step, the bundled M21Assets check or the 150 MB IPA cap check no longer matches the workflow; update the check or the workflow so both agree. (5) `FAIL: M26 shader blends the redrawn face atlas` - the face atlas blend changed in M36, so either the shader blend or the check is wrong; restore the blend or update the check to the new atlas. How to fix: run the M1 to M36 self-test locally, fix each failing check or the value it expects, then push. The Node.js 20 deprecation warning for actions/checkout@v4 is harmless. |


## v1.27.0 (build 39, M37)

### 2026-12-21 08:35 UTC - M37 cloud UI test run 50753155201 (FAIL, 596 screenshots)

- Workflow: `.github/workflows/ui-test.yml`, commit `82192d7`, runner
  `macos-15`.
- Failing gate: `passed=False shots=596 dead=1 overlaps=82 clipped=49
  crashes=0 hangs=0 gaps=['controls never attempted: graphics_sliders,
  graphics_switches']` after 30.67 minutes. `graphics_debug` was reported as a
  dead control.
- Real layout causes: `viceActivateConstraints` in `Vice/App/LayoutSafety.swift`
  skips constraints between sibling views, so the graphics overlay scroll view
  had zero height and the phone status row and tab bar collapsed onto the
  header; per-frame HUD alpha writes undid the modal hide and left HUD chips
  visible under the first-run, settings, phone and graphics cards.
- Fix in commit `9b3286a`: the graphics overlay and phone card now put header,
  scroll view and status/tab rows in `UIStackView` containers; the HUD alpha
  is gated through `hudHiddenForModal` with `reapplyModalHUDVisibility()`;
  the layout dump marks elements as `covered` under modal overlays and `scroll`
  inside scroll views; M12 toasts allow 3 lines. Tools/m36_ui_test.py ignores
  covered elements and skips viewport bounds for scroll content.

### 2026-12-21 08:34 UTC - Build unsigned IPA run 50754898587 (compile error)

- Workflow: `.github/workflows/build-ipa.yml`, commit `d10418c`.
- Failing step: `Run M1 to M37 math self-test` failed to compile
  `Tools/M1SelfTest/main.swift` on the invalid escape `phone_tab_\(`.
  Fixed in commit `9b3286a` to the literal `phone_tab_`.

### 2026-12-21 09:22 UTC - Build unsigned IPA run 50764648926 (85 self-test failures)

- Workflow: `.github/workflows/build-ipa.yml`, commit `9b3286a`, job
  `156652260408`.
- Failing step: `Run M1 to M37 math self-test` finished after 20.5 minutes with
  `self-test FAILED: 85 of 4626 checks`. The historical release, docs,
  workflow and changelog checks still expected 1.26.0 build 38, M36 labels and
  300 shots; the M17 overlay check looked for the removed `fitHeight` marker,
  the M24 map check expected 30 shader functions instead of 32, the M33/M34
  contact-sheet checks expected the old M36 label, and the M37 catalog check
  compared `inherited3DCount` with 300 instead of 276.
- Fix in commit `5941447`: updated the current-release expectations to 1.27.0
  build 39, 324 shots, M37 docs/workflows/release body and 32 shader functions,
  changed `fitHeight` to `rootStack`, pointed the contact-sheet checks at
  `M37 contact sheet`/`m37_*.png`, fixed the M37 `inherited3DCount == 276`
  check and kept the historical `M36Version`/`M36SnapshotCatalog` checks
  unchanged.

### 2026-12-21 10:14 UTC - M37 offscreen snapshots and build run 50771354294

- Workflow: `.github/workflows/build-ipa.yml`, commit `5941447`.
- `M37 offscreen snapshots (macos-15-intel probe)` job `156674589508`
  succeeded in 5.7 minutes and rendered all 324 PNGs plus the contact sheet
  (`m37-screenshots`, artifact `17427771236`, 302 MB).
- The `Build Vice_v1.27.0.ipa` job started at 10:14 UTC after the snapshots
  runner was released and ran the M1 to M37 self-test on the fixed commit.

## v1.26.0 (build 38, M36)

### 2026-12-21 06:16 UTC - M36 cloud UI test run 50734971552 (PASSED, 570 screenshots, 21.4 min)
- Workflow: `.github/workflows/ui-test.yml`, commit `a5535ea`, arm64 runner
  `macos-15`.
- Result: **PASS**. All steps passed; job ran 26.6 minutes (limit 60).
  **570 real PNG screenshots** (d393: 499, d375: 71), all 11 required screens
  and all controls visited, 0 dead controls, 0 crashes, 0 hangs, 0 gaps.
- Report findings: 89 HUD overlap entries and 75 clipped-text / off-viewport
  entries. The largest repeated findings are the main menu `VICE`/`MARISOL`
  logo text overlapping `CONTINUE`/`SETTINGS`, HUD buttons drawn over the
  first-run and graphics overlay cards, the phone header overlapping the tab
  bar, and the 393 pt graphics overlay placing its six toggle rows below the
  fold with 9 pt tall switches until the scroll view is scrolled.
- Frame rate from simulator logs: d393 avg 28.3 fps (14 samples, 12 slow),
  d375 avg 28.2 fps (82 samples, 46 slow). In-app frame grab averaged 872 ms
  per shot on d393 and 319 ms on d375.
- Artifacts: `m36-ui-shots` (artifact 17412941261, 246.7 MB, 570 PNGs) and
  `m36-ui-report` (artifact 17412647791); driver log, report JSON/Markdown,
  diagnostics dumps and `shot_timing.log` files.

### 2026-12-21 05:18 UTC - M36 cloud UI test run 50730013753 (failure, 569 shots, all screens, 1 hang)
- Workflow: `.github/workflows/ui-test.yml`, commit `3856ee9`, arm64 runner
  `macos-15`.
- Failing job/step: simulator build and boot passed; `Run the M36 cloud UI
  test` failed after 30.4 minutes with **569 real screenshots** (d393: 498,
  d375: 71), **all 11 screens visited** (including `roadblock`,
  `police_chase`, `hud_damage`, `first_run`, `graphics_overlay`), 0 crashes,
  and only two gaps: `graphics_switches` never attempted and 1 hang.
- Real UI finding: the 393 pt graphics overlay places the six toggle rows below
  the visible viewport and compresses each switch to 9 pt tall (y=410-484 on a
  393 pt screen); taps miss them until the overlay scroll view is scrolled.
- Regression found by the screenshots: rendering the root UIKit layer in one
  pass painted the view's black background over the Metal frame, so the 3D
  scene was black in every shot and image-difference checks marked `run`,
  `sprint`, `jump`, `enter_car`, `drive_handbrake` and `camera_zoom` as
  `no_effect`. The hang was the first launch of the freshly re-booted secondary
  simulator (about 2.5 minutes), which still finished its reduced matrix.
- Fix for the next run: restore the per-subview HUD composite over the Metal
  frame; add an app `scroll_to` command (`scrollRectToVisible` in the nearest
  scroll view) and scroll each overlay switch into view before tapping it;
  warm up the secondary simulator's first app launch before its matrix; change
  settings sliders to 0.35 so the default 0.8 master volume really moves;
  restore `--deadline-seconds 2100` (the run finished in 35.6 minutes and the
  93.8 MB shots upload took 7 seconds).

### 2026-12-21 04:25 UTC - M36 cloud UI test run 50722135889 (failure, 252 screenshots, 21 hangs)
- Workflow: `.github/workflows/ui-test.yml`, commit `4128ae5`, arm64 runner
  `macos-15`.
- Failing job/step: simulator build and boot passed; `Run the M36 cloud UI
  test` failed after 38.2 minutes with **252 screenshots** (d393: 247, d375: 5),
  missing `graphics_overlay`, `first_run`, `hud_damage`, `police_chase` and
  `roadblock`, and 21 recorded hangs. Frame-grab timing showed the in-app grab
  itself is fast (231 shots: 932 ms average, 760 ms of that in the main-thread
  composite), but two app launches stalled for about two minutes (boot and
  sunset), the secondary device lost its first launch to a stall, and the
  workflow's separate `Collect simulator frame logs` step plus large artifact
  upload added 11 minutes after the driver finished.
- Fix for the next run: the frame composite renders the UIKit layer tree once
  with the Metal view hidden instead of calling `layer.render` for every
  subview; launches get one terminate-and-relaunch retry (32 s + 65 s waits);
  the secondary simulator stays shut down during the primary run and boots just
  before its turn; redundant gameplay/controls/settings/graphics/phone shots
  are trimmed to about 540 primary shots; the workflow drops the duplicate
  frame-log step, uses `--deadline-seconds 1920` and the driver parses frame
  logs with a 35-minute window and 45-second timeout.

### 2026-12-21 03:27 UTC - M36 cloud UI test run 50716342216 (failure, 274 screenshots, 35 min deadline)
- Workflow: `.github/workflows/ui-test.yml`, commit `723b2a3`, arm64 runner
  `macos-15`.
- Failing job/step: simulator build and boot passed; `Run the M36 cloud UI
  test` failed at the 35-minute deadline with **274 real screenshots**
  (d393: 203, d375: 71), **0 hangs, 0 crashes**, every screen except
  `graphics_overlay`, `hud_damage`, `police_chase` and `roadblock` visited, and
  all controls visited that were attempted (only `quality_low` reported
  `no_effect`, `slider_*` and `enter_car`/`drive_*`/`graphics_*` not reached
  before the deadline).
- The in-process Metal/UIKit frame grab works: all 274 shots are full
  composites (luma 22.8-205.7, no black frames; menu, pause, gameplay day and
  sunset checked by eye) and no capture failed. The problem is speed: d393
  averaged 7.3 s per shot in day, 5.7 s in sunset, 8.1 s in night and 9.6 s in
  downtown, while rain, beach and the secondary device ran at 1-3.3 s per
  shot. Slow phases start after controls that are hidden or covered
  (`shoulder`, `interact`, `horn`, `phone`) and look like a missed app grab
  followed by the simctl fallback.
- Fix for the next run: every app action (`tap`, `set`, `stick`, `camera`,
  `zoom`) now also requests the frame grab with the same sequence number, so
  the driver gets the evidence image without a second `shot` round-trip; the
  app appends `m36_shot_timing.log` (draw delay, readback, composite, total ms)
  and the driver copies it to diagnostics with average/p90/max; driver logs
  slow or fallback captures with method and seconds; PNG saving uses
  `compress_level=3` instead of full optimisation.

### 2026-12-21 02:37 UTC - M36 cloud UI test run 50705486210 (failure, 57 screenshots, 35 min deadline)
- Workflow: `.github/workflows/ui-test.yml`, commit `5cf82f9`, arm64 runner
  `macos-15`.
- Failing job/step: simulator build and boot passed, the app link worked and
  the main menu controls passed (`continue`, `main_settings`, `pause`,
  `resume`, `main_menu`, `settings_back`, `settings_resume` all ok, 0 false
  crashes), but `Run the M36 cloud UI test` hit the 35-minute driver deadline
  with 57 screenshots, 5 missing screens and most controls unreached.
- Errors seen in `uitest-driver.log`: this arm64 runner had a slow GPU
  (d393 15.6 fps, d375 11.0 fps; installs took 1-2 minutes) and nearly every
  `simctl io screenshot` call timed out after 20 s, so the driver spent 40 s
  per failed capture (attempt plus retry) and finished only the boot, main
  menu, gameplay day and part of gameplay sunset scenarios. This is runner
  variance, not app behaviour: the previous arm64 run reached 51 fps on d375.
- Fix: screenshots no longer depend on the CoreSimulator screenshot service.
  The app's `M36FrameGrab` hook makes `Renderer.draw` blit the finished Metal
  drawable into a shared texture when the host sends `shot`; a completion
  handler reads it back, the main thread composites the UIKit overlay layers
  (`m36DeliverShot`), writes `Documents/m36_shot_<seq>.jpg`, and the driver
  resizes that JPEG to a 960x432 PNG. `simctl io screenshot` remains only as
  a fallback. `metalView.framebufferOnly` is now false so the drawable can be
  read. Shot requests never record false hangs.

### 2026-12-21 01:02 UTC - M36 cloud UI test run 50698391077 (failure, 111 screenshots, 35 min deadline)
- Workflow: `.github/workflows/ui-test.yml`, commit `495cb4a`, arm64 runner
  `macos-15`.
- Failing job/step: simulator build (1m15s) and simulator boot (2m16s) passed
  and one simulator ran at a time, but `Run the M36 cloud UI test` hit the
  35-minute driver deadline with 111 screenshots (d393: 109 on boot, menu,
  gameplay day/sunset/night; d375: 2 because it only started with 39 s left),
  1 false crash entry on the cold-start `boot` launch, 7 command timeouts and
  missing screens/controls.
- Errors seen in `uitest-driver.log`: the app ran at 22.3 fps on iPhone 16 Pro
  (high quality) and 51.4 fps on iPhone SE, and screenshots worked, but every
  action still took 2 extra full-screen `simctl io screenshot` probes (before
  and after the action) plus the saved shot. Several probes timed out after
  15 s (camera orbit and zoom took 32-112 s each), so gameplay scenes used
  7-20 s per shot. The cold-start `boot` launch took over 90 s before the app
  link answered, so the scenario recorded a crash before any layout dump.
- Fix: actions now compare the layout dump and the new saved frame against
  the previous frame, so each action takes only the saved screenshot; the
  cold-start launch only counts as a crash after the app link answered; the
  primary device deadline keeps 7 minutes for the secondary device; the shot
  top-up loop uses the time left before the primary deadline.

### 2026-12-20 23:56 UTC - M36 cloud UI test run 50691803369 (failure, 78 files / 114 counted, 78 hangs)
- Workflow: `.github/workflows/ui-test.yml`, commit `7ea61f6`, runner
  `macos-15-intel`.
- Failing job/step: simulator build and simulator boot passed; the new
  host-driven link worked (launch ok True, layout dump ok True, screens
  visited: main_menu, gameplay, pause, settings, phone, loading; no crash),
  but `Run the M36 cloud UI test` failed after 37 minutes with only 78 saved
  screenshot files, 23 required screens/controls missing and 78 hang entries;
  the job stopped at the driver deadline.
- Errors seen in `uitest-driver.log`: the two simulators ran their 3D scenes
  at the same time on the Intel runner and starved it. `simctl launch`
  timed out after 30 s on every scenario, most command replies missed their
  8 s timeout, and many `simctl io screenshot` calls timed out after 30 s (the
  driver retried once at 15 s). Frame logs show 5.2 fps on d375 at low quality
  and no samples on d393 while the payload was software rendered. A counter
  bug also incremented the shot count before a screenshot was saved, so the
  report counted 114 shots when only 78 files existed.
- Fix: run the workflow on the arm64 `macos-15` runner (hardware Metal GPU,
  native simulator), drive the two devices one after another with
  `--sequential` so only one simulator renders at a time, raise simctl
  launch/screenshot/command timeouts (60 s launch, 20 s screenshot, 12 s
  command), keep polling 30 s for the first layout dump when launch is slow,
  count a shot only after its PNG is saved, and deduplicate overlap and
  clipped-text entries.

### 2026-12-20 22:52 UTC - M36 cloud UI test run 50686983051 (failure, 0 screenshots)
- Workflow: `.github/workflows/ui-test.yml`, commit `3578cf2`, runner
  `macos-15-intel`.
- Failing job/step: simulator build passed (22:40:40-22:43:21) and the two
  simulators booted (22:43:21-22:50:32), then `Run the M36 cloud UI test`
  failed after 1.6 minutes and `Upload UI evidence screenshots` failed because
  no screenshots were written.
- Error seen in `uitest-driver.log`: the two parallel threads called
  `simctl install` at the same time and then both `simctl get_app_container`
  calls timed out after 30 s (`simctl get_app_container failed: TIMEOUT after
  30s`), so the app data container path was unknown and the host link could
  not start.
- Fix: install and resolve the data container serially before starting the
  two device threads; locate the container directly from the simulator
  device folder's `Containers/Data/Application/*/.com.apple.mobile_container_manager.metadata.plist`
  (`MCMMetadataIdentifier == com.tyty97299.vice`) and keep
  `simctl get_app_container` only as a longer 90 s fallback with retries.

### 2026-12-20 21:46 UTC - M36 cloud UI test run 50671997277 (timed out, 23 screenshots)
- Workflow: `.github/workflows/ui-test.yml`, commit `0a5e06a`, runner
  `macos-15-intel`.
- Failing job/step: `Vice v1.26.0 cloud UI test (iOS Simulator)` hit its
  60-minute limit in `Run the M36 cloud UI test (-m36uitest scenarios)`; the
  always-steps still uploaded 23 screenshots and the driver log.
- Errors seen in `uitest-driver.log`: the app launched and rendered the real
  game (menu, settings, pause screenshots; the main menu logo overlapped the
  CONTINUE/SETTINGS buttons in landscape), but every
  `agent-device snapshot -i --force-full --json` call returned code 1 after
  about 20 seconds (`snapshot failed (code=1, active=True)`), so control
  rects were unknown, presses fell back to coordinate waits and each
  scenario took minutes. `agent-device open` also timed out after 150 s on
  several launches. The external iOS accessibility bridge is not usable on
  the headless hosted runner. The runner also queued earlier UI runs
  50664728309, 50666643360 (cancelled after 41 min queued) and 50671120342
  (cancelled after 8 min queued) while `macos-26` and then `macos-15-intel`
  capacity was saturated.
- Fix: the test link now runs inside the app. `GameViewController.swift`
  adds `M36UILink`: the driver launches with `xcrun simctl launch`, writes
  control commands to `Documents/m36_cmd.json`, and reads the app-written
  on-screen layout dump `Documents/m36_dump.json` (real UIKit frames, texts,
  values, clipped-text flags) after every action; screenshots come from
  `xcrun simctl io screenshot`. The app link triggers the real UIButton,
  UISlider, UISegmentedControl, UISwitch, M33SwitchControl, move-stick,
  camera-orbit and zoom handlers. The workflow drops the `agent-device`
  install and 8-minute warmup step, runs both simulators in parallel and
  stops the driver at 2100 s. Self-test and docs now describe this link.

### 2026-12-20 15:18 UTC - M35 apply patch run 50642871086 (failure)
- Workflow: `.github/workflows/m35-apply.yml`, commit `e2c6686`.
- Failing job/step: `apply` / `Apply workflow patch`.
- Error: the helper push (`GITHUB_TOKEN`) was rejected because the patch
  changed files under `.github/workflows/`; a GitHub App token cannot create or
  update workflow files without the `workflows` permission.
- Fix: committed `.github/workflows/build-ipa.yml` (`f9915a8`) and
  `.github/workflows/ui-test.yml` (`9736a02`) directly through the GitHub
  integration (user token). Source and docs still apply through the helper.

### 2026-12-20 16:06 UTC - Build unsigned IPA run 50643104309 (failure)
- Workflow: `.github/workflows/build-ipa.yml`, commit `9736a02`.
- Failing job/step: `Build Vice_v1.26.0.ipa` / `Run M1 to M36 math self-test`
  (the job compiled cleanly; 5 of 4600 self-test checks failed).
- Errors: `M26 UI labels show 1.26.0 and build 38`; `M24 engine map lists
  all 93 Swift files`; `M24 engine map names M19Core, the gameplay hooks, ...`;
  `M21 workflow cooks assets, checks the bundled M21Assets folder and enforces
  the 150 MB IPA cap`; `M26 shader blends the redrawn face atlas`.
- Fix: self-test expected `settingsLabel` `BUILD 38`, 92 Swift files and
  `57 Core`; updated to `38`, 93 files and `58 Core`. Build workflow IPA cap
  restored to `157286400` so the M21 check and packaging script agree. The
  M36 face grading now runs after the retained M26 face mix, so the M26
  shader tokens stay intact. Sidewalk concrete was darkened further, the
  long modern glazing band was split into four panes, and the hand close-up
  camera was reframed.
- Note: the `M36 offscreen snapshots` job in the same run passed and rendered
  all 300 pictures (288 inherited plus 12 new) in 2 min 57 s.

### 2026-12-20 17:28 UTC - Build unsigned IPA run 50653238311 (1 self-test failure, then cancelled)
- Workflow: `.github/workflows/build-ipa.yml`, commit `e58df9e`.
- Failing job/step: `Build Vice_v1.26.0.ipa` / `Run M1 to M36 math self-test`
  (1 of 4600 checks failed): `M21 workflow cooks assets, checks the bundled
  M21Assets folder and enforces the 150 MB IPA cap`. The M21 check looks for
  `test "$SIZE" -le 157286400` in `build-ipa.yml`, but the workflow still had
  `test "$SIZE" -le 167772160` (160 MiB).
- Fix: commit `5eeb7e3` restored the 150 MB cap literal in `build-ipa.yml`.
- Note: `e58df9e` did not contain the simulator texture-limit or UI driver
  fixes because the helper update commit `2fb89a7` used `[skip ci]` and never
  triggered the apply workflow. Runs 50656870571 (UI) and 50656870633 (build)
  on `5eeb7e3` were cancelled as stale; the patch was applied properly as
  `cefefe7` and runs 50657611725 / 50657611829 were dispatched on it.

### 2026-12-20 17:34 UTC - M35 apply patch run 50657426969 (failure)
- Workflow: `.github/workflows/m35-apply.yml`, commit `fef8e56`.
- Failing job/step: `apply` / `Apply patch`.
- Error: `sha256sum: WARNING: 1 computed checksum did NOT match`; the tmpfiles
  download URL had expired and returned an HTML page instead of the base64
  patch.
- Fix: re-uploaded the patch (sha256 `1d056dcd...` unchanged), verified the
  fresh download URL returned the exact same 11772 bytes, and updated the
  helper; run 50657534367 applied the patch as `cefefe7`.

### 2026-12-20 16:25 UTC - M36 cloud UI test run 50643104519 (cancelled at 60 min)
- Workflow: `.github/workflows/ui-test.yml`, commit `9736a02`.
- Failing job/step: `Vice v1.26.0 cloud UI test (iOS Simulator)` /
  `Run the M36 cloud UI test (-m36uitest scenarios)`; the job hit its 60 minute
  timeout during scenario `gameplay_rain` with 147 screenshots.
- Errors seen in `uitest-driver.log`: `agent-device install` timed out after
  180 s; the first `agent-device open` with `--no-snapshot` timed out after
  90 s while the iOS runner was still building, leaving session
  `m36_d393_1_boot` holding the device; every later open then failed with
  `DEVICE_IN_USE: Device is already in use by session "m36_d393_1_boot"`;
  snapshots failed with `snapshot failed: 1` and `wait_ready` burned about
  28 s per scenario; presses and swipes had no active agent-device session.
- Second root cause: simulator screenshots showed the app's Metal error screen,
  `A pipeline could not be created: City Instanced PBR: texture binding has
  argument index 31 that is greater than 30`. iOS simulators expose at most
  31 fragment textures, and M35's four local shadow tiles at indices 28-31
  pushed the mesh pass to 32.
- Fix: the mesh shader and both render paths now bind three local shadow tiles
  (`m35Shadow0..2` at indices 28-30) and the fourth nearby light uses
  unshadowed local light, keeping the pass at 31 textures. The driver now uses
  one persistent agent-device session per device, installs through
  `simctl install`, opens with a 240 s startup budget, skips snapshot polling
  loops, drives taps/swipes without `--settle` and checks effects with
  screenshot diffs. The workflow warms the agent-device iOS runner once
  before the timed driver starts.

### 2026-12-20 15:20 UTC - Build unsigned IPA run 50643012513 (cancelled)
- Workflow: `.github/workflows/build-ipa.yml`, commit `f9915a8`.
- Failing job/step: none; the run was cancelled by the workflow
  `concurrency: cancel-in-progress` group when commit `9736a02` triggered the
  next build run `50643104309`.
- Fix: no code change needed; the newer run carries the full M36 build and
  snapshot jobs.
