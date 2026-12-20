# CI failures

This file logs every failed cloud run during the M36 cycle and what fixed it.
Each entry records the workflow, the failing job and step, the error line and
the follow-up commit or change.

## v1.26.0 (build 38, M36)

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
