#!/usr/bin/env python3
"""One-shot apply script for the M23 run 49968387499 fixes."""
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

RENDERER_OLD = r'''            fogLit = mix(m23Light.fogColor, fogOvercast, overcast * 0.22)'''
RENDERER_NEW = r'''            fogLit = m23Light.fogColor + (fogOvercast - m23Light.fogColor) * (overcast * 0.22)'''

CHANGELOG_OLD = r'''## [1.12.0] - 2026-12-16'''

CHANGELOG_NEW = r'''- 2026-12-17 — Run `49968387499` (commit `9271bc0`, run #107): the probe job
  passed. `macos-15-intel` rendered the probe shot, all 108 M23 test pictures,
  the 3840x1782 contact sheet and `Vice_v1.13.0_screenshots.zip`; the
  `macos-26` arm64 fallback was skipped. The `build` job passed the 3696-check
  M1 to M23 self-test, then `xcodebuild` failed with
  `Vice/Renderer/Renderer.swift:5362:25: error: missing argument label 't:' in
  call` on `mix(m23Light.fogColor, fogOvercast, overcast * 0.22)`. Fix:
  replaced that call with the explicit lerp
  `m23Light.fogColor + (fogOvercast - m23Light.fogColor) * (overcast * 0.22)`.

## [1.12.0] - 2026-12-16'''

REPLACEMENTS = [
    ("Vice/Renderer/Renderer.swift", [(RENDERER_OLD, RENDERER_NEW)]),
    ("CHANGELOG.md", [(CHANGELOG_OLD, CHANGELOG_NEW)]),
]


def main():
    problems = []
    applied = 0
    skipped = 0
    for rel, pairs in REPLACEMENTS:
        path = os.path.join(ROOT, rel)
        if not os.path.exists(path):
            problems.append("missing file " + rel)
            continue
        with open(path, "r", encoding="utf-8") as f:
            text = f.read()
        original = text
        for index, (old, new) in enumerate(pairs):
            if old in text:
                text = text.replace(old, new, 1)
                applied += 1
                print("applied %s #%d" % (rel, index + 1))
            elif new in text:
                skipped += 1
                print("already applied %s #%d" % (rel, index + 1))
            else:
                problems.append("%s #%d: old or new snippet not found" % (rel, index + 1))
        if text != original:
            with open(path, "w", encoding="utf-8", newline="") as f:
                f.write(text)
    if problems:
        for problem in problems:
            print("ERROR: " + problem)
        sys.exit(1)
    print("M23 fixes 2 applied: %d replacements, %d already present" % (applied, skipped))


if __name__ == "__main__":
    main()
