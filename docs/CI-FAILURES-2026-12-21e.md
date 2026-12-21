# CI failures (Vice) - 2026-12-21 10:35 UTC, merge into docs/CI-FAILURES.md

Merge this section into docs/CI-FAILURES.md at the top (newest first), then delete this file.

## 2026-12-21 10:35 UTC - branch freebuff/ecba618220f35a8fbd15b630 (v1.27.0, build 39, M37)

| Run | UTC | Workflow | Failed step | What failed and how to fix |
| --- | --- | --- | --- | --- |
| 50771354294 | 10:35 | Build unsigned IPA | Run M1 to M37 math self-test | The job ran 1 h 8 s. "M37 offscreen snapshots (macos-15-intel probe)" succeeded, but "Run M1 to M37 math self-test" failed, so "Build Vice_v1.27.0.ipa", "Upload the IPA artifact" and "Publish v1.27.0 release assets" were skipped. The step stopped on a Swift crash, not on a failed check: `Swift/ContiguousArrayBuffer.swift:690: Fatal error: Index out of range` (FAILURE annotation on line 10, exit code 132), and the "SelfTest" annotation points at `Tools/M1SelfTest/main.swift`. One of the new M37 checks (or the M37 fixture table it indexes) reads an array past its end, and the trap kills the whole self-test before any check is reported. Fixes: (1) guard the subscript in `Tools/M1SelfTest/main.swift`, compare against `array.count` or use `array.indices.contains(i)` for every new M37 lookup, and prefer `for (i, x) in array.enumerated()` over hand-written index loops; (2) add a count assertion first (`check(table.count == expected, ...)`) so a short table fails as a normal check with a message; (3) print the current check name before each array read so the next crash names the row; (4) run the M1 to M37 self-test locally, keep the "Report self-test errors" output, then push and rerun. No IPA or release came from this run. |
