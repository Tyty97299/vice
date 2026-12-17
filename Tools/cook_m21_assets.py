#!/usr/bin/env python3
"""Cooks M21 source PNGs into ASTC PVR textures for the app bundle.

Pure standard library. Runs on the macOS CI runner before xcodebuild. If the
Xcode texturetool is missing or rejects a file, the script keeps the source PNG
as the runtime fallback and records the result in cooked/cook_report.json.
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


def cook_one(tool, src, dst):
    # TextureConverter compatibility mode (or texturetool) writes an ASTC
    # payload inside a PVR container that MTKTextureLoader can read. Try the
    # documented flags first, then the extension-driven PVR variant.
    commands = [
        tool + ["-e", "ASTC", "-f", "PVR", "--block-width-4", "--block-height-4", "-m", "-o", dst, src],
        tool + ["-e", "ASTC", "-f", "PVR", "--block-width-4", "--block-height-4", "-o", dst, src],
        tool + ["-e", "ASTC", "--block-width-4", "--block-height-4", "-m", "-o", dst, src],
    ]
    last = ""
    for cmd in commands:
        try:
            result = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=180)
            if result.returncode == 0 and os.path.exists(dst) and os.path.getsize(dst) > 128:
                return True, "astc4x4-pvr"
            last = (result.stderr or result.stdout or b"").decode("utf-8", "replace")[-300:]
        except Exception as exc:
            last = str(exc)
        if os.path.exists(dst):
            os.remove(dst)
    return False, last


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
            dst = os.path.join(COOKED, name + ".pvr")
            ok, detail = cook_one(tool, src, dst)
            if ok:
                entry["status"] = "astc4x4-pvr"
                entry["file"] = "cooked/" + name + ".pvr"
                entry["bytes"] = os.path.getsize(dst)
                report["astcCount"] += 1
            else:
                entry["status"] = "source-png"
                entry["note"] = detail
                if os.path.exists(dst):
                    os.remove(dst)
                report["fallbackCount"] += 1
        else:
            report["fallbackCount"] += 1
        report["assets"].append(entry)
    with open(os.path.join(COOKED, "cook_report.json"), "w", encoding="utf-8") as f:
        json.dump(report, f, indent=2)
        f.write("\n")
    print("M21 cook: %d ASTC PVR, %d PNG fallback, texturetool=%s" % (
        report["astcCount"], report["fallbackCount"], report["texturetool"]))
    # Keep a copy of the manifest beside the cooked files for runtime lookup.
    shutil.copyfile(MANIFEST, os.path.join(COOKED, "manifest.json"))


if __name__ == "__main__":
    main()
