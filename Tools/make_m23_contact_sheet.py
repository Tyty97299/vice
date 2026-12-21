#!/usr/bin/env python3
"""Builds a contact sheet from the M34/M33/M32/M31/M30/M29 (or older M28/M27/M26) offscreen snapshots.

Usage: python3 Tools/make_m23_contact_sheet.py <shots_dir> <out_png>
"""
import glob
import os
import sys

try:
    from PIL import Image, ImageDraw
except Exception as exc:  # pragma: no cover
    print("Pillow is required to build the M24 contact sheet:", exc)
    sys.exit(1)


def main():
    if len(sys.argv) < 3:
        print("usage: make_m23_contact_sheet.py <shots_dir> <out_png>")
        sys.exit(2)
    shots_dir, out_png = sys.argv[1], sys.argv[2]
    files = sorted(glob.glob(os.path.join(shots_dir, "m29_*.png")))
    files += sorted(glob.glob(os.path.join(shots_dir, "m30_*.png")))
    files += sorted(glob.glob(os.path.join(shots_dir, "m31_*.png")))
    # M33 contact sheet legacy marker: m32_*.png history stays before m33/m34.
    files += sorted(glob.glob(os.path.join(shots_dir, "m32_*.png")))
    files += sorted(glob.glob(os.path.join(shots_dir, "m33_*.png")))
    files += sorted(glob.glob(os.path.join(shots_dir, "m34_*.png")))
    files += sorted(glob.glob(os.path.join(shots_dir, "m35_*.png")))
    files += sorted(glob.glob(os.path.join(shots_dir, "m36_*.png")))
    files += sorted(glob.glob(os.path.join(shots_dir, "m37_*.png")))
    if not files:
        files = sorted(glob.glob(os.path.join(shots_dir, "m28_*.png")))
    if not files:
        # Backward compatibility with the M27 and M26 file prefixes.
        files = sorted(glob.glob(os.path.join(shots_dir, "m27_*.png")))
    if not files:
        files = sorted(glob.glob(os.path.join(shots_dir, "m26_*.png")))
    if not files:
        print("No m33_*.png, m32_*.png, m30_*.png, m29_*.png, m28_*.png, m27_*.png or m26_*.png files found in", shots_dir)
        sys.exit(1)
    cols = 12
    rows = (len(files) + cols - 1) // cols
    thumb_w, thumb_h = 320, 180
    label_h = 18
    sheet = Image.new("RGB", (cols * thumb_w, rows * (thumb_h + label_h)), (12, 12, 18))
    draw = ImageDraw.Draw(sheet)
    for index, path in enumerate(files):
        try:
            img = Image.open(path).convert("RGB").resize((thumb_w, thumb_h), Image.LANCZOS)
        except Exception as exc:
            print("Skipping unreadable", path, exc)
            continue
        x = (index % cols) * thumb_w
        y = (index // cols) * (thumb_h + label_h)
        sheet.paste(img, (x, y))
        label = os.path.splitext(os.path.basename(path))[0]
        draw.text((x + 4, y + thumb_h + 3), label[:44], fill=(220, 220, 230))
    os.makedirs(os.path.dirname(os.path.abspath(out_png)), exist_ok=True)
    sheet.save(out_png, "PNG", optimize=True)
    print("M37 contact sheet (M36 history, m37 glob, m36 glob): %d shots -> %s (%dx%d)" % (len(files), out_png, sheet.width, sheet.height))


if __name__ == "__main__":
    main()
