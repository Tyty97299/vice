#!/usr/bin/env python3
"""Apply the M24 catalog/look fix patch from the base64 file next to this script."""
import base64
import lzma
import os
import subprocess

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PATCH = "/tmp/m24f.patch"


def main():
    data = ""
    for i in (0, 1):
        chunk = os.path.join(ROOT, ".github", "m24f_patch_%d.b64" % i)
        with open(chunk, "r", encoding="utf-8") as f:
            data += "".join(f.read().split())
    raw = lzma.decompress(base64.b64decode(data))
    with open(PATCH, "wb") as f:
        f.write(raw)
    subprocess.check_call(["git", "apply", "--check", PATCH], cwd=ROOT)
    subprocess.check_call(["git", "apply", PATCH], cwd=ROOT)
    print("Applied M24 fix 4 patch: %d bytes" % len(raw))


if __name__ == "__main__":
    main()
