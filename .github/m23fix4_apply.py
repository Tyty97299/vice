#!/usr/bin/env python3
"""One-shot apply script: log M23 run 49975148959 in CHANGELOG.md."""
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

CHANGELOG_OLD = r'''## [1.12.0] - 2026-12-16'''

CHANGELOG_NEW = r'''- 2026-12-17 — Run `49975148959` (commit `138019e`, run #109): the readback
  fix (commit `cd4680b`, pushed by apply run `49975080975`) worked. The probe
  job passed in 4m03s: the probe shot and all 108 pictures rendered non-blank
  (108 unique 1280x720 PNGs, 496,291 to 1,044,917 bytes each), the 3840x1782
  contact sheet and `Vice_v1.13.0_screenshots.zip` (83,498,807 bytes) were
  built and uploaded; the arm64 fallback was skipped. `build` passed the
  3696-check self-test and the generic iOS build, packaged
  `Vice_v1.13.0.ipa` (65,096,214 bytes) and the release job replaced both
  assets on `v1.13.0` (SHA-256 `26559051ce72…` for the IPA and `7e3fb66f3d8d…`
  for the screenshots zip). Downloaded both release links: HTTP 200 with the
  same sizes and digests; the IPA holds `com.tyty97299.vice` 1.13.0 build 25,
  21 cooked M23 KTX maps and 21 source PNGs, and the zip holds 108 distinct
  pictures, the contact sheet and the manifest. A visual check of the contact
  sheet and four full-size shots (dawn, midday, golden hour, night rain)
  shows the real game render with sky, sea, tiled sidewalk, road markings,
  palms, lamps, bus shelter, signs, props and M23 fog/ACES per time of day.

## [1.12.0] - 2026-12-16'''


def main():
    path = os.path.join(ROOT, "CHANGELOG.md")
    with open(path, "r", encoding="utf-8") as f:
        text = f.read()
    if CHANGELOG_NEW in text:
        print("already applied CHANGELOG.md")
    elif CHANGELOG_OLD in text:
        text = text.replace(CHANGELOG_OLD, CHANGELOG_NEW, 1)
        with open(path, "w", encoding="utf-8", newline="") as f:
            f.write(text)
        print("applied CHANGELOG.md")
    else:
        print("ERROR: CHANGELOG.md anchor not found")
        sys.exit(1)
    print("M23 fixes 4 applied")


if __name__ == "__main__":
    main()
