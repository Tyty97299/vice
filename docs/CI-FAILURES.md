# CI failure log (Vice)

Every GitHub Actions failure notice is written here with what failed and how to fix it, then the email is deleted. Temporary helper workflows (M31 fix, M32 apply, diag) are throwaway and should be deleted after use.

## 2026-12-18 - branch freebuff/ecba618220f35a8fbd15b630 (v1.21.0 to v1.22.0 builds)

| Run | UTC | Workflow | Failed step | What failed and how to fix |
| --- | --- | --- | --- | --- |
| 50213673206 | 02:59 | Build unsigned IPA | Run M1 to M30 math self-test | A math self-test assertion failed during the v1.20.0 build. Run the self-test locally, fix the first failing assertion or geometry bound, push again. Superseded by v1.20.0 release. |
| 50220531372 | 03:53 | Build unsigned IPA | Run M1 to M30 math self-test | Same self-test failure on a later commit. Fix the failing check, do not rerun blindly. Superseded by v1.20.0 release. |
| 50223899631 | 04:20 | Build unsigned IPA | Run M1 to M30 math self-test | Same self-test failure on a later commit. Superseded by v1.20.0 release. |
| 50227380768 | 04:48 | Build unsigned IPA | Build and package the unsigned IPA | Build/package failed after the tests. Read the compile or link error in the job log, fix it, push again. Superseded by v1.20.0 release. |
| 50246587059 | 07:15 | M31 fix 1 apply | Apply M31 patch | Temporary patch workflow could not apply the patch to the branch. Regenerate the patch on the latest branch commit and rerun. Helper workflow to delete after use. |
| 50246840001 | 07:17 | Build unsigned IPA | Run M1 to M31 math self-test; Generate M27 face and cloth atlases, compile shaders and probe (both probes) | Self-test and compile/probe failed on the same commit. Fix the failing self-test and the shader or probe compile error first, then push. |
| 50248170185 | 07:26 | M31 fix 3 apply | Apply M31 patch | Temporary patch workflow could not apply the patch. Regenerate the patch on the latest branch commit. Delete the helper workflow after use. |
| 50248404735 | 07:28 | Build unsigned IPA | Run M1 to M31 math self-test | Self-test failure during v1.21.0. Fix the first failing assertion, run the self-test locally, push. Superseded by v1.21.0 release. |
| 50252364583 | 07:57 | Build unsigned IPA | Run M1 to M31 math self-test | Self-test failure during v1.21.0. Superseded by v1.21.0 release. |
| 50258563435 | 08:38 | Build unsigned IPA (branch ci-m31-temp) | Run M1 to M31 math self-test | Self-test failure on the temporary CI branch. Use the feature branch, not a temp branch. Superseded by v1.21.0 release. |
| 50263361518 | 09:09 | M31 diag SUV bounds | Compile and print SUV mesh bounds | Diagnostic compile error. Fix the diagnostic code, or drop the throwaway workflow. |
| 50285218693 | 11:24 | M32 apply patch | Apply and push the M32 patch | Temporary apply workflow failed to apply or push the patch. Regenerate the patch on the latest branch commit, check for conflicts, rerun. Delete the helper workflow after use. |
| 50288198030 | 11:43 | Build unsigned IPA | Run M1 to M32 math self-test | Self-test failure during v1.22.0. Fix the first failing M32 assertion, push. |
| 50296483925 | 12:35 | Build unsigned IPA | Run M1 to M32 math self-test | Self-test failure on M32 fix pass 4. Fix the failing M32 check and push. |
| 50300951279 | 13:03 | m32-apply5 | Download and apply fix pass 5 patch | Temporary helper workflow could not download or apply fix pass 5. Check the patch file and URL, regenerate, rerun. Delete the helper workflow after use. |
| 50313741350 | 14:18 | m33-apply | Download and apply M33 patch | The temporary patch download link (tmpfiles.org) was expired: curl got a small HTML page instead of the .gz file, so `gunzip` failed with "not in gzip format" and M33 was not applied. Upload the patch again (or attach it in the repo), use a fresh working link, and rerun the apply workflow. Delete the helper workflow after use. |
| 50314082945 | 14:20 | m33-apply | Download and apply M33 patch | The patch downloaded and applied cleanly (30 files, 3016 insertions), but the push was rejected: "refusing to allow a GitHub App to create or update workflow .github/workflows/build-ipa.yml without workflows permission". The helper workflow uses the built-in GITHUB_TOKEN, which cannot change workflow files. How to fix: keep `.github/workflows/` out of the patch (or commit those workflow edits with the GitHub API instead), then rerun the apply workflow. Delete the helper workflow after use. |
| 50316333330 | 14:42 | Build unsigned IPA | Run M1 to M33 math self-test (SelfTestCompile) | The M33 self-test does not compile: `Tools/M1SelfTest/main.swift:13204:84` and `:13204:132`: "cannot convert value of type 'Float' to expected argument type 'Int'", so the IPA build was skipped. How to fix: in the new M33 self-test code on line 13204, convert the Float arguments with `Int(...)` (or pass Int values directly to the Int-typed call), rerun the M1 to M33 self-test locally, then push. The M33 offscreen snapshots job succeeded (254 pictures rendered and artifact uploaded) on the same commit. |
