# CI failures

This file logs every failed cloud run during the M36 cycle and what fixed it.
Each entry records the workflow, the failing job and step, the error line and
the follow-up commit or change.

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
