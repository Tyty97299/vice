#!/usr/bin/env python3
"""One-shot apply script: apply the M24 patch (non-workflow files only)."""
import base64
import lzma
import os
import subprocess

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CHUNKS = [os.path.join(ROOT, ".github", "m24_patch_%d.b64" % i) for i in range(4)]
CHANGELOG = os.path.join(ROOT, ".github", "m24_changelog.b64")


def decode(paths, dest):
    raw = b"".join(open(p, "rb").read() for p in paths)
    data = lzma.decompress(base64.b64decode(raw))
    with open(dest, "wb") as f:
        f.write(data)
    return data


def main():
    main_patch = decode(CHUNKS, "/tmp/m24.patch")
    log_patch = decode([CHANGELOG], "/tmp/m24_changelog.patch")
    subprocess.run(
        ["git", "apply", "--exclude=CHANGELOG.md", "--check", "/tmp/m24.patch"],
        cwd=ROOT,
        check=True,
    )
    subprocess.run(
        ["git", "apply", "--exclude=CHANGELOG.md", "/tmp/m24.patch"],
        cwd=ROOT,
        check=True,
    )
    subprocess.run(["git", "apply", "--check", "/tmp/m24_changelog.patch"], cwd=ROOT, check=True)
    subprocess.run(["git", "apply", "/tmp/m24_changelog.patch"], cwd=ROOT, check=True)
    print("applied M24 patch (%d bytes) and changelog patch (%d bytes)" % (len(main_patch), len(log_patch)))


if __name__ == "__main__":
    main()
