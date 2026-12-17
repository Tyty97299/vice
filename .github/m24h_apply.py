#!/usr/bin/env python3
"""Apply the final M24 changelog patch from the base64 file next to this script."""
import base64
import lzma
import os
import subprocess

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PATCH = "/tmp/m24h.patch"


def main():
    chunk = os.path.join(ROOT, ".github", "m24h_patch_0.b64")
    with open(chunk, "r", encoding="utf-8") as f:
        data = "".join(f.read().split())
    raw = lzma.decompress(base64.b64decode(data))
    with open(PATCH, "wb") as f:
        f.write(raw)
    subprocess.check_call(["git", "apply", "--check", PATCH], cwd=ROOT)
    subprocess.check_call(["git", "apply", PATCH], cwd=ROOT)
    print("Applied final M24 changelog patch: %d bytes" % len(raw))


if __name__ == "__main__":
    main()
