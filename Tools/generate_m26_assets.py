#!/usr/bin/env python3
"""Builds the original M26 face atlas (High and Low).

The M26 face atlas redraws all eight archetype faces with clear white sclera,
dark iris and pupil, upper lid line, brows, a shaded nose bridge with nostrils,
defined lips and warm cheek/jaw shading. No external images or brands are used.
Writes the source PNGs, manifest.json and provenance.json. Run from the repo
root:
python3 Tools/generate_m26_assets.py
"""
import hashlib
import json
import os
import sys

try:
    from PIL import Image, ImageDraw
except Exception as exc:  # pragma: no cover
    print("Pillow is required to regenerate M26 source art:", exc)
    sys.exit(1)

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS = os.path.join(ROOT, "Vice", "M26Assets")
SOURCE = os.path.join(ASSETS, "source")
MANIFEST = os.path.join(ASSETS, "manifest.json")
PROVENANCE = os.path.join(ASSETS, "provenance.json")

FACE_CELLS = [
    "runner", "worker", "tourist", "local",
    "athlete", "elder", "police", "lead",
]
FORBIDDEN = [
    "Nike", "Adidas", "Coca-Cola", "Pepsi", "McDonald's", "Starbucks",
    "Ferrari", "Lamborghini", "Porsche", "BMW", "Mercedes", "Apple",
    "Samsung", "Sony", "Netflix", "Disney", "Miami Vice",
]
PROMPT = (
    "Original M26 face atlas (8 stylised faces for the Marisol pedestrians) "
    "with white sclera, dark iris, upper lid line, brows, shaded nose bridge, "
    "nostrils, defined lips and warm skin. No real brands, logos or characters."
)

# Warm skin tones, never grey-white.
FACE_SKIN = [
    (204, 152, 116), (176, 126, 92), (222, 174, 138), (186, 136, 100),
    (146, 100, 72), (208, 160, 124), (184, 134, 100), (196, 144, 108),
]
FACE_HAIR = [
    (36, 28, 22), (52, 38, 28), (156, 108, 54), (26, 22, 20),
    (30, 30, 36), (178, 176, 180), (38, 32, 28), (32, 26, 22),
]
FACE_LIP = [
    (158, 86, 82), (140, 78, 72), (176, 104, 98), (150, 82, 80),
    (124, 68, 64), (168, 98, 94), (146, 82, 78), (160, 88, 84),
]


def draw_face_cell(img, index, x0, y0, w, h):
    d = ImageDraw.Draw(img)
    skin = FACE_SKIN[index % len(FACE_SKIN)]
    hair = FACE_HAIR[index % len(FACE_HAIR)]
    lip = FACE_LIP[index % len(FACE_LIP)]
    d.rectangle([x0, y0, x0 + w - 1, y0 + h - 1], fill=skin)
    cx = x0 + w // 2
    cy = y0 + h // 2
    s = min(w, h)

    def shade(delta):
        return tuple(max(0, min(255, c + delta)) for c in skin)

    def mix(a, b, t):
        return tuple(max(0, min(255, int(a[i] * (1.0 - t) + b[i] * t))) for i in range(3))

    def brow_color():
        return mix(hair, skin, 0.22)

    # Soft forehead highlight and cheek/jaw planes.
    d.ellipse([cx - int(s * 0.19), cy - int(s * 0.30), cx + int(s * 0.19), cy - int(s * 0.06)], fill=shade(10))
    for sign in (-1, 1):
        d.ellipse([cx + sign * int(s * 0.105) - int(s * 0.075), cy + int(s * 0.005),
                   cx + sign * int(s * 0.105) + int(s * 0.075), cy + int(s * 0.155)], fill=shade(8))
        d.ellipse([cx + sign * int(s * 0.135) - int(s * 0.045), cy + int(s * 0.10),
                   cx + sign * int(s * 0.135) + int(s * 0.045), cy + int(s * 0.22)], fill=shade(-16))
    d.ellipse([cx - int(s * 0.15), cy + int(s * 0.16), cx + int(s * 0.15), cy + int(s * 0.30)], fill=shade(-10))
    # Jaw shadow arc.
    d.arc([cx - int(s * 0.17), cy + int(s * 0.04), cx + int(s * 0.17), cy + int(s * 0.30)],
          20, 160, fill=shade(-24), width=max(2, s // 70))

    # Brows: thick tapered arcs with a slight arch.
    brow_y = cy - int(s * 0.118)
    for sign in (-1, 1):
        ex = cx + sign * int(s * 0.078)
        pts = [
            (ex - sign * int(s * 0.052), brow_y + int(s * 0.012)),
            (ex - sign * int(s * 0.018), brow_y - int(s * 0.008)),
            (ex + sign * int(s * 0.030), brow_y - int(s * 0.004)),
            (ex + sign * int(s * 0.052), brow_y + int(s * 0.014)),
        ]
        d.line(pts, fill=brow_color(), width=max(3, s // 42), joint="curve")
        d.line([(pts[1][0], pts[1][1] + max(1, s // 90)), (pts[2][0], pts[2][1] + max(1, s // 90))],
               fill=shade(-30), width=max(1, s // 110), joint="curve")

    # Eye sockets: soft warm shadow, then white sclera, dark iris, pupil and
    # a clear upper lid line.
    eye_y = cy - int(s * 0.050)
    eye_w = int(s * 0.050)
    eye_h = int(s * 0.026)
    for sign in (-1, 1):
        ex = cx + sign * int(s * 0.078)
        d.ellipse([ex - eye_w - int(s * 0.012), eye_y - eye_h - int(s * 0.014),
                   ex + eye_w + int(s * 0.012), eye_y + eye_h + int(s * 0.014)], fill=shade(-18))
        # Sclera: clean warm white, almond shape.
        d.ellipse([ex - eye_w, eye_y - eye_h, ex + eye_w, eye_y + eye_h], fill=(236, 230, 220))
        # Clip the sclera top and bottom with skin-tone lids.
        d.pieslice([ex - eye_w, eye_y - eye_h - int(s * 0.010), ex + eye_w, eye_y + eye_h + int(s * 0.010)],
                   200, 340, fill=shade(-8))
        d.pieslice([ex - eye_w, eye_y - eye_h - int(s * 0.006), ex + eye_w, eye_y + eye_h + int(s * 0.006)],
                   20, 160, fill=shade(-6))
        # Iris and pupil.
        iris = max(5, int(s * 0.022))
        d.ellipse([ex - iris, eye_y - iris, ex + iris, eye_y + iris], fill=(62, 40, 26))
        d.ellipse([ex - int(iris * 0.72), eye_y - int(iris * 0.72), ex + int(iris * 0.72), eye_y + int(iris * 0.72)],
                  fill=(92, 60, 36))
        pupil = max(3, int(iris * 0.46))
        d.ellipse([ex - pupil, eye_y - pupil, ex + pupil, eye_y + pupil], fill=(14, 10, 8))
        glint = max(2, iris // 4)
        d.ellipse([ex - int(iris * 0.45), eye_y - int(iris * 0.55),
                   ex - int(iris * 0.45) + glint * 2, eye_y - int(iris * 0.55) + glint * 2], fill=(250, 246, 236))
        # Upper lid line: dark, thick and curved.
        d.arc([ex - eye_w - 2, eye_y - eye_h - 2, ex + eye_w + 2, eye_y + eye_h + 2],
              190, 350, fill=(38, 24, 18), width=max(3, s // 52))
        # Lower lid: thin warm shadow.
        d.arc([ex - eye_w, eye_y - eye_h, ex + eye_w, eye_y + eye_h + 2],
              20, 160, fill=shade(-42), width=max(1, s // 100))

    # Nose: shaded bridge, side planes, tip and nostrils.
    nose_top = cy - int(s * 0.060)
    nose_tip = cy + int(s * 0.085)
    d.polygon([
        (cx - int(s * 0.016), nose_top), (cx + int(s * 0.016), nose_top),
        (cx + int(s * 0.032), nose_tip), (cx - int(s * 0.032), nose_tip),
    ], fill=shade(6))
    d.line([(cx - int(s * 0.020), nose_top + int(s * 0.010)), (cx - int(s * 0.032), nose_tip)],
           fill=shade(-34), width=max(2, s // 72))
    d.line([(cx + int(s * 0.020), nose_top + int(s * 0.010)), (cx + int(s * 0.032), nose_tip)],
           fill=shade(-26), width=max(2, s // 80))
    d.ellipse([cx - int(s * 0.040), nose_tip - int(s * 0.030), cx + int(s * 0.040), nose_tip + int(s * 0.030)],
              fill=shade(4))
    d.ellipse([cx - int(s * 0.046), nose_tip - int(s * 0.012), cx + int(s * 0.046), nose_tip + int(s * 0.036)],
              fill=shade(-12))
    for sign in (-1, 1):
        nx = cx + sign * int(s * 0.022)
        d.ellipse([nx - int(s * 0.013), nose_tip + int(s * 0.010),
                   nx + int(s * 0.013), nose_tip + int(s * 0.030)], fill=shade(-78))
        d.ellipse([nx - int(s * 0.007), nose_tip + int(s * 0.014),
                   nx + int(s * 0.007), nose_tip + int(s * 0.026)], fill=(42, 24, 18))
    # Philtrum.
    d.line([(cx, nose_tip + int(s * 0.036)), (cx, nose_tip + int(s * 0.070))],
           fill=shade(-18), width=max(2, s // 96))

    # Lips: defined upper lip with cupid bow, darker mouth line, full lower lip.
    mouth_y = cy + int(s * 0.165)
    lip_w = int(s * 0.070)
    upper = mix(lip, skin, 0.10)
    lower = mix(lip, (255, 210, 200), 0.18)
    d.polygon([
        (cx - lip_w, mouth_y),
        (cx - int(lip_w * 0.42), mouth_y - int(s * 0.022)),
        (cx, mouth_y - int(s * 0.010)),
        (cx + int(lip_w * 0.42), mouth_y - int(s * 0.022)),
        (cx + lip_w, mouth_y),
        (cx, mouth_y + int(s * 0.008)),
    ], fill=upper)
    d.pieslice([cx - int(lip_w * 0.86), mouth_y - int(s * 0.004),
                cx + int(lip_w * 0.86), mouth_y + int(s * 0.052)], 0, 180, fill=lower)
    d.line([(cx - lip_w, mouth_y), (cx - int(lip_w * 0.40), mouth_y + int(s * 0.008)),
            (cx, mouth_y + int(s * 0.012)), (cx + int(lip_w * 0.40), mouth_y + int(s * 0.008)),
            (cx + lip_w, mouth_y)], fill=(84, 38, 36), width=max(3, s // 62), joint="curve")
    d.arc([cx - int(lip_w * 0.80), mouth_y - int(s * 0.010),
           cx + int(lip_w * 0.80), mouth_y + int(s * 0.060)], 25, 155,
          fill=shade(-36), width=max(2, s // 88))
    # Chin highlight.
    d.ellipse([cx - int(s * 0.050), mouth_y + int(s * 0.060), cx + int(s * 0.050), mouth_y + int(s * 0.110)],
              fill=shade(8))

    # Sideburn shadow at the cell edges so hair reads as a hairline.
    for sign in (-1, 1):
        edge_x = cx + sign * int(s * 0.245)
        d.rectangle([edge_x - int(s * 0.020), cy - int(s * 0.16), edge_x + int(s * 0.020), cy + int(s * 0.02)],
                    fill=mix(hair, skin, 0.35))


def build_atlas(path, cols, rows, cell_w, cell_h, draw_fn):
    img = Image.new("RGB", (cols * cell_w, rows * cell_h), (0, 0, 0))
    for index in range(cols * rows):
        col = index % cols
        row = index // cols
        draw_fn(img, index, col * cell_w, row * cell_h, cell_w, cell_h)
    img.save(path, "PNG", optimize=True)
    return img.size


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def main():
    os.makedirs(SOURCE, exist_ok=True)
    assets = []
    face_high = os.path.join(SOURCE, "M26FaceAtlasHigh.png")
    face_low = os.path.join(SOURCE, "M26FaceAtlasLow.png")

    def face_draw(img, index, x0, y0, w, h):
        draw_face_cell(img, index, x0, y0, w, h)

    fh = build_atlas(face_high, 4, 2, 256, 256, face_draw)
    fl = build_atlas(face_low, 4, 2, 128, 128, face_draw)

    for name, path, size in [
        ("M26FaceAtlasHigh", face_high, fh),
        ("M26FaceAtlasLow", face_low, fl),
    ]:
        assets.append({
            "name": name,
            "file": "source/" + os.path.basename(path),
            "kind": "faceAtlas",
            "width": size[0],
            "height": size[1],
            "columns": 4,
            "rows": 2,
            "cells": FACE_CELLS,
            "sha256": sha256(path),
            "bytes": os.path.getsize(path),
        })

    manifest = {
        "milestone": "M26",
        "version": "1.16.0",
        "build": 28,
        "generator": "Tools/generate_m26_assets.py",
        "assets": assets,
        "faceCells": FACE_CELLS,
    }
    with open(MANIFEST, "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2, sort_keys=True)
        f.write("\n")

    provenance = {
        "source": "Procedural Pillow drawing in Tools/generate_m26_assets.py",
        "prompt": PROMPT,
        "originalNames": ["Marisol", "Vice", "Luna Boutique", "Tide Mart", "Palms Hardware", "Marisol Garage"],
        "forbiddenBrands": FORBIDDEN,
        "containsForbiddenBrand": any(b.lower() in PROMPT.lower() for b in FORBIDDEN),
        "assets": [a["name"] for a in assets],
    }
    with open(PROVENANCE, "w", encoding="utf-8") as f:
        json.dump(provenance, f, indent=2, sort_keys=True)
        f.write("\n")

    print("M26 assets written:")
    for a in assets:
        print("  %s %dx%d %d bytes" % (a["name"], a["width"], a["height"], a["bytes"]))


if __name__ == "__main__":
    main()
