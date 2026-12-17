#!/usr/bin/env python3
"""One-shot apply script: apply the M24 patch (non-workflow files only)."""
import base64
import lzma
import os
import subprocess

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CHUNKS = [os.path.join(ROOT, ".github", "m24_patch_%d.b64" % i) for i in range(4)]


def main():
    raw = b"".join(open(p, "rb").read() for p in CHUNKS)
    patch = lzma.decompress(base64.b64decode(raw))
    patch_path = "/tmp/m24.patch"
    with open(patch_path, "wb") as f:
        f.write(patch)
    subprocess.run(["git", "apply", "--check", patch_path], cwd=ROOT, check=True)
    subprocess.run(["git", "apply", patch_path], cwd=ROOT, check=True)
    print("applied M24 patch (%d bytes)" % len(patch))


if __name__ == "__main__":
    main()
