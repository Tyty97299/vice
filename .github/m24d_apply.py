#!/usr/bin/env python3
"""Apply the M24 round-2 look fix patch from the base64 chunks next to this script."""
import base64
import lzma
import os
import subprocess

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PATCH = "/tmp/m24d.patch"


def main():
    data = ""
    for i in (0, 1):
        chunk = os.path.join(ROOT, ".github", "m24d_patch_%d.b64" % i)
        with open(chunk, "r", encoding="utf-8") as f:
            data += "".join(f.read().split())
    raw = lzma.decompress(base64.b64decode(data))
    with open(PATCH, "wb") as f:
        f.write(raw)
    subprocess.check_call(["git", "apply", "--check", PATCH], cwd=ROOT)
    subprocess.check_call(["git", "apply", PATCH], cwd=ROOT)
    print("Applied M24 round-2 look patch: %d bytes" % len(raw))


if __name__ == "__main__":
    main()
