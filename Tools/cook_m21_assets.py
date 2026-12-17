#!/usr/bin/env python3
"""Cooks M21 source PNGs into ASTC KTX/PVR textures for the app bundle.

Pure standard library. Runs on the macOS CI runner before xcodebuild. Uses
Xcode's TextureConverter compatibility mode (or the older texturetool) and
keeps the container extension that matches the output magic. If the tool is
missing or rejects a file, the script keeps the source PNG as the runtime
fallback and records the result in cooked/cook_report.json.
Run from the repo root: python3 Tools/cook_m21_assets.py
"""
import json
import os
import shutil
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS = os.path.join(ROOT, "Vice", "M21Assets")
SOURCE = os.path.join(ASSETS, "source")
COOKED = os.path.join(ASSETS, "cooked")
MANIFEST = os.path.join(ASSETS, "manifest.json")


def find_texturetool():
    # Xcode 13+ replaces texturetool with TextureConverter. TextureConverter's
    # texturetool compatibility mode accepts the same -e/-f/-m flags. Keep the
    # old texturetool names as fallbacks for older Xcode installs.
    candidates = [
        ["xcrun", "TextureConverter"],
        ["xcrun", "--sdk", "iphoneos", "TextureConverter"],
        ["xcrun", "--sdk", "macosx", "TextureConverter"],
        ["xcrun", "texturetool"],
        ["xcrun", "--sdk", "iphoneos", "texturetool"],
        ["xcrun", "--sdk", "macosx", "texturetool"],
    ]
    for cmd in candidates:
        try:
            result = subprocess.run(cmd + ["-h"], stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=20)
            text = result.stdout + result.stderr
            if result.returncode == 0 or b"Usage" in text or b"usage" in text:
                return cmd
        except Exception:
            continue
    return None


def magic_container(path):
    try:
        with open(path, "rb") as f:
            magic = f.read(8)
    except Exception:
        return None
    if magic.startswith(b"\xabKTX"):
        return "ktx"
    if magic[:4] in (b"PVR\x03", b"PVR!"):
        return "pvr"
    return None


def cook_one(tool, src, dst_dir, name):
    # TextureConverter compatibility mode (or texturetool) writes an ASTC
    # payload inside a KTX or PVR container that MTKTextureLoader can read.
    # Detect the container from the magic bytes and keep the matching extension.
    out = os.path.join(dst_dir, name + ".pvr")
    commands = [
        tool + ["-e", "ASTC", "-f", "PVR", "--block-width-4", "--block-height-4", "-m", "-o", out, src],
        tool + ["-e", "ASTC", "-f", "PVR", "--block-width-4", "--block-height-4", "-o", out, src],
        tool + ["-e", "ASTC", "--block-width-4", "--block-height-4", "-m", "-o", out, src],
    ]
    last = ""
    for cmd in commands:
        try:
            result = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=180)
            if result.returncode == 0 and os.path.exists(out) and os.path.getsize(out) > 128:
                container = magic_container(out)
                if container:
                    final = os.path.join(dst_dir, name + "." + container)
                    if final != out:
                        if os.path.exists(final):
                            os.remove(final)
                        os.replace(out, final)
                    return True, final, container
                last = "unsupported container: " + open(out, "rb").read(8).hex()
            else:
                last = (result.stderr or result.stdout or b"").decode("utf-8", "replace")[-300:]
        except Exception as exc:
            last = str(exc)
        if os.path.exists(out):
            os.remove(out)
    return False, None, last


def main():
    if not os.path.exists(MANIFEST):
        print("Missing manifest:", MANIFEST)
        sys.exit(1)
    os.makedirs(COOKED, exist_ok=True)
    with open(MANIFEST, "r", encoding="utf-8") as f:
        manifest = json.load(f)
    tool = find_texturetool()
    report = {"texturetool": " ".join(tool) if tool else None, "assets": [], "astcCount": 0, "fallbackCount": 0}
    for asset in manifest.get("assets", []):
        name = asset["name"]
        src = os.path.join(SOURCE, os.path.basename(asset["file"]))
        entry = {"name": name, "gpuFormat": asset.get("gpuFormat"), "status": "source-png"}
        if asset.get("gpuFormat") == "astc4x4" and tool and os.path.exists(src):
            ok, final, detail = cook_one(tool, src, COOKED, name)
            if ok:
                entry["status"] = "astc4x4-" + detail
                entry["file"] = "cooked/" + os.path.basename(final)
                entry["bytes"] = os.path.getsize(final)
                entry["container"] = detail
                report["astcCount"] += 1
            else:
                entry["status"] = "source-png"
                entry["note"] = detail
                report["fallbackCount"] += 1
        else:
            report["fallbackCount"] += 1
        report["assets"].append(entry)
    with open(os.path.join(COOKED, "cook_report.json"), "w", encoding="utf-8") as f:
        json.dump(report, f, indent=2)
        f.write("\n")
    print("M21 cook: %d ASTC KTX/PVR, %d PNG fallback, texturetool=%s" % (
        report["astcCount"], report["fallbackCount"], report["texturetool"]))
    # Keep a copy of the manifest beside the cooked files for runtime lookup.
    shutil.copyfile(MANIFEST, os.path.join(COOKED, "manifest.json"))


if __name__ == "__main__":
    main()
