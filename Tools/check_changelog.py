#!/usr/bin/env python3
"""CI gate for CHANGELOG.md.

Checks that every release from 1.0.0 to 1.27.0 has a heading, that the current
version has Added/Changed/Fixed/CI run sections, and that the CI run section
records at least one dated entry. Run from the repo root:
python3 Tools/check_changelog.py
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PATH = os.path.join(ROOT, "CHANGELOG.md")
VERSIONS = [
    "1.27.0", "1.26.0", "1.25.0", "1.24.0", "1.22.0", "1.21.0", "1.20.0", "1.19.0", "1.18.0", "1.17.0", "1.16.0", "1.15.0", "1.14.0", "1.13.0", "1.12.0", "1.11.0", "1.10.0", "1.9.0", "1.8.0",
    "1.7.0", "1.6.0", "1.5.0", "1.4.0", "1.3.0", "1.2.0", "1.1.0", "1.0.0",
]
CURRENT = "1.27.0"
SECTIONS = ["### Added", "### Changed", "### Fixed", "### CI run"]


def main():
    if not os.path.exists(PATH):
        print("CHANGELOG.md is missing")
        sys.exit(1)
    with open(PATH, "r", encoding="utf-8") as f:
        text = f.read()
    problems = []
    for version in VERSIONS:
        if ("## [%s]" % version) not in text:
            problems.append("missing version heading %s" % version)
    current_start = text.find("## [%s]" % CURRENT)
    if current_start < 0:
        problems.append("missing current version heading %s" % CURRENT)
    else:
        next_start = text.find("\n## [", current_start + 1)
        block = text[current_start:next_start if next_start > 0 else len(text)]
        for section in SECTIONS:
            if section not in block:
                problems.append("missing %s in %s" % (section, CURRENT))
        ci_start = block.find("### CI run")
        if ci_start >= 0:
            ci_block = block[ci_start:]
            entries = [line for line in ci_block.splitlines() if line.strip().startswith("- ")]
            if not entries:
                problems.append("CI run section has no dated entry")
            if not any("2026-" in line for line in entries):
                problems.append("CI run entries are not dated")
        if "build 39" not in block:
            problems.append("current version does not name build 39")
    if problems:
        print("CHANGELOG check failed:")
        for problem in problems:
            print("  - " + problem)
        sys.exit(1)
    print("CHANGELOG check passed: %d versions, current %s with CI run log" % (len(VERSIONS), CURRENT))


if __name__ == "__main__":
    main()
