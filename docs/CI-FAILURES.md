# CI failure log (Vice)

Every GitHub Actions failure notice is written here with what failed and how to fix it, then the email is deleted. Temporary helper workflows (M31 fix, M32 apply, diag) are throwaway and should be deleted after use.

## 2026-12-20 - branch freebuff/ecba618220f35a8fbd15b630 (v1.26.0, build 38, M36)

| Run | UTC | Workflow | Failed step | What failed and how to fix |
| --- | --- | --- | --- | --- |
| 50642871086 | 15:18 | M35 apply patch (temporary helper) | Apply workflow patch | The helper downloaded m35w.b64 from tmpfiles.org, the sha256 check passed, and the patch applied and committed 2 files as 34026a6 ("M36 build workflow and cloud UI test workflow [skip ci]", 231 insertions, 24 deletions, created `.github/workflows/ui-test.yml`). The push was then rejected: "refusing to allow a GitHub App to create or update workflow `.github/workflows/build-ipa.yml` without `workflows` permission", because the helper workflow pushes with the built-in GITHUB_TOKEN, which cannot change workflow files. How to fix: keep `.github/workflows/` out of helper patches and commit workflow edits separately through the GitHub API (or with a token that has the workflows permission), then rerun. Delete the helper workflow after use. No build, snapshots or release came from this run. |

Full history for 2026-12-18 and 2026-12-19 stays in docs/ci-failures-archive-2026-12-18-19.md.
