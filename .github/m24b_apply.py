#!/usr/bin/env python3
"""Apply the M24 fix patch from the chunked base64 file next to this script."""
import base64
import lzma
import os
import subprocess

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CHUNK = os.path.join(ROOT, ".github", "m24b_patch_0.b64")
PATCH = "/tmp/m24b.patch"


def main():
    with open(CHUNK, "r", encoding="utf-8") as f:
        data = "".join(f.read().split())
    raw = lzma.decompress(base64.b64decode(data))
    with open(PATCH, "wb") as f:
        f.write(raw)
    subprocess.check_call(["git", "apply", "--check", PATCH], cwd=ROOT)
    subprocess.check_call(["git", "apply", PATCH], cwd=ROOT)
    print("Applied M24 fix patch: %d bytes" % len(raw))


if __name__ == "__main__":
    main()
