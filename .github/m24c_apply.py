#!/usr/bin/env python3
"""Apply the M24 catalog/look fix patch from the base64 files next to this script."""
import base64
import lzma
import os
import subprocess

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PATCH = "/tmp/m24c.patch"
CHUNK_LEN = 5408


def main():
    data = ""
    for i in (0, 1):
        chunk = os.path.join(ROOT, ".github", "m24c_patch_%d.b64" % i)
        with open(chunk, "r", encoding="utf-8") as f:
            piece = "".join(f.read().split())
        if i == 0:
            piece = piece[:CHUNK_LEN]
        data += piece
    raw = lzma.decompress(base64.b64decode(data))
    with open(PATCH, "wb") as f:
        f.write(raw)
    subprocess.check_call(["git", "apply", "--check", PATCH], cwd=ROOT)
    subprocess.check_call(["git", "apply", PATCH], cwd=ROOT)
    print("Applied M24 look patch: %d bytes" % len(raw))


if __name__ == "__main__":
    main()
