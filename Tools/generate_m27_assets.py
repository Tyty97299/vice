#!/usr/bin/env python3
"""Builds the original M27 face and cloth atlases (High and Low, 2x M26).

M27 face atlas: natural faces for the eight Marisol archetypes with small
almond eyes, iris, pupil and catchlight, soft brows, subtle nose shading,
thin skin-tone lips, gentle skin variation and no cheek circles. The cloth
atlas redraws skin pores, woven fabric, hair strands and leather grain at
twice the M26 character-atlas resolution. No external images or brands.
Run from the repo root:
python3 Tools/generate_m27_assets.py
"""
import hashlib
import json
import os
import random
import sys

try:
    from PIL import Image, ImageDraw, ImageFilter
except Exception as exc:  # pragma: no cover
    print("Pillow is required to regenerate M27 source art:", exc)
    sys.exit(1)

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS = os.path.join(ROOT, "Vice", "M27Assets")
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
    "Original M27 natural face and cloth atlases (8 natural human faces for "
    "the Marisol pedestrians) with small almond eyes, iris and catchlight, "
    "soft brows, subtle nose shading, thin skin-tone lips, no cheek circles, "
    "subtle skin variation and layered hairline shading. No real brands, "
    "logos or characters."
)

# Warm skin tones, hair colours and subtle lip tints (skin mixed with rose).
FACE_SKIN = [
    (204, 156, 122), (174, 128, 96), (224, 180, 146), (186, 140, 106),
    (148, 104, 78), (210, 164, 130), (186, 138, 106), (198, 148, 114),
]
FACE_HAIR = [
    (40, 32, 26), (54, 42, 32), (148, 110, 62), (30, 26, 24),
    (34, 34, 40), (172, 170, 172), (40, 34, 30), (36, 30, 26),
]
FACE_EYE = [
    (74, 48, 30), (62, 44, 30), (64, 92, 104), (72, 48, 30),
    (58, 42, 30), (90, 112, 118), (66, 46, 30), (62, 44, 30),
]


def mix(a, b, t):
    return tuple(max(0, min(255, int(a[i] * (1.0 - t) + b[i] * t))) for i in range(3))


def draw_face_cell(img, index, x0, y0, w, h):
    d = ImageDraw.Draw(img, "RGBA")
    skin = FACE_SKIN[index % len(FACE_SKIN)]
    hair = FACE_HAIR[index % len(FACE_HAIR)]
    eye_col = FACE_EYE[index % len(FACE_EYE)]
    lip = mix(skin, (158, 92, 88), 0.34)
    s = float(min(w, h))
    cx = x0 + w // 2
    cy = y0 + h // 2
    rng = random.Random(0x4D27F0 + index * 71)

    def shade(delta):
        return tuple(max(0, min(255, c + delta)) for c in skin)

    d.rectangle([x0, y0, x0 + w - 1, y0 + h - 1], fill=skin)

    # Subtle skin variation: many low-contrast soft dabs, no hard shapes.
    for _ in range(int(s * 0.55)):
        px = x0 + rng.uniform(0.06, 0.94) * w
        py = y0 + rng.uniform(0.06, 0.94) * h
        rr = rng.uniform(s * 0.018, s * 0.070)
        dv = rng.randint(-9, 9)
        tone = shade(dv) + (30,)
        d.ellipse([px - rr, py - rr, px + rr, py + rr], fill=tone)
    # Soft forehead light and jaw/neck shade.
    d.ellipse([cx - s * 0.17, cy - s * 0.31, cx + s * 0.17, cy - s * 0.08], fill=shade(7) + (90,))
    d.ellipse([cx - s * 0.16, cy + s * 0.20, cx + s * 0.16, cy + s * 0.33], fill=shade(-8) + (70,))
    # Subtle temple and under-jaw plane, broad and soft.
    for sign in (-1, 1):
        tx = cx + sign * s * 0.20
        d.ellipse([tx - s * 0.065, cy - s * 0.09, tx + s * 0.065, cy + s * 0.15], fill=shade(-9) + (42,))

    # Soft brows: thin tapered arcs mixed mostly with skin, no heavy bars.
    brow_y = cy - s * 0.124
    brow_col = mix(hair, skin, 0.26)
    for sign in (-1, 1):
        ex = cx + sign * s * 0.074
        pts = [
            (ex - sign * s * 0.050, brow_y + s * 0.010),
            (ex - sign * s * 0.018, brow_y - s * 0.007),
            (ex + sign * s * 0.026, brow_y - s * 0.004),
            (ex + sign * s * 0.050, brow_y + s * 0.011),
        ]
        d.line(pts, fill=brow_col, width=max(5, int(s * 0.024)), joint="curve")
        d.line([(pts[1][0], pts[1][1] + s * 0.004), (pts[2][0], pts[2][1] + s * 0.004)],
               fill=shade(-12), width=max(1, int(s * 0.006)), joint="curve")

    # Eyes: small almond shape, soft warm socket shadow, iris, pupil and a
    # distinct catchlight. Thin upper lash line in a hair/skin mix.
    eye_y = cy - s * 0.046
    eye_w = s * 0.066
    eye_h = s * 0.032
    lash_col = mix(hair, skin, 0.18)
    for sign in (-1, 1):
        ex = cx + sign * s * 0.082
        d.ellipse([ex - eye_w * 1.45, eye_y - eye_h * 1.9,
                   ex + eye_w * 1.45, eye_y + eye_h * 1.65], fill=shade(-16) + (95,))
        # Warm off-white sclera, almond silhouette via two arcs.
        almond = [
            (ex - eye_w, eye_y + s * 0.003),
            (ex - eye_w * 0.48, eye_y - eye_h * 0.78),
            (ex, eye_y - eye_h),
            (ex + eye_w * 0.48, eye_y - eye_h * 0.78),
            (ex + eye_w, eye_y + s * 0.003),
            (ex + eye_w * 0.48, eye_y + eye_h * 0.70),
            (ex, eye_y + eye_h * 0.86),
            (ex - eye_w * 0.48, eye_y + eye_h * 0.70),
        ]
        d.polygon(almond, fill=(230, 224, 214))
        # Soft skin-tone lid shading at the top and bottom of the sclera.
        d.line([(ex - eye_w * 0.92, eye_y - eye_h * 0.30), (ex - eye_w * 0.45, eye_y - eye_h * 0.76),
                (ex, eye_y - eye_h * 0.95), (ex + eye_w * 0.45, eye_y - eye_h * 0.76),
                (ex + eye_w * 0.92, eye_y - eye_h * 0.30)], fill=shade(-9), width=max(4, int(s * 0.016)), joint="curve")
        # Iris: radial two-tone with limbal ring.
        iris_r = s * 0.030
        d.ellipse([ex - iris_r, eye_y - iris_r, ex + iris_r, eye_y + iris_r],
                  fill=mix(eye_col, (20, 14, 10), 0.42))
        d.ellipse([ex - iris_r * 0.78, eye_y - iris_r * 0.78, ex + iris_r * 0.78, eye_y + iris_r * 0.78],
                  fill=eye_col)
        d.ellipse([ex - iris_r * 0.36, eye_y + iris_r * 0.12, ex + iris_r * 0.50, eye_y + iris_r * 0.72],
                  fill=mix(eye_col, (190, 150, 90), 0.35) + (150,))
        pupil_r = iris_r * 0.44
        d.ellipse([ex - pupil_r, eye_y - pupil_r, ex + pupil_r, eye_y + pupil_r], fill=(14, 11, 10))
        glint_r = max(2.0, iris_r * 0.25)
        d.ellipse([ex - iris_r * 0.46 - glint_r, eye_y - iris_r * 0.52 - glint_r,
                   ex - iris_r * 0.46 + glint_r, eye_y - iris_r * 0.52 + glint_r],
                  fill=(250, 246, 236))
        # Thin upper lash line and soft lower lid.
        d.line([(ex - eye_w, eye_y + s * 0.003), (ex - eye_w * 0.48, eye_y - eye_h * 0.80),
                (ex, eye_y - eye_h), (ex + eye_w * 0.48, eye_y - eye_h * 0.80),
                (ex + eye_w, eye_y + s * 0.003)], fill=lash_col,
               width=max(4, int(s * 0.016)), joint="curve")
        d.line([(ex - eye_w * 0.82, eye_y + eye_h * 0.50), (ex, eye_y + eye_h * 0.86),
                (ex + eye_w * 0.82, eye_y + eye_h * 0.50)], fill=shade(-30),
               width=max(1, int(s * 0.006)), joint="curve")

    # Nose: very soft side shading, tip warmth and small nostrils (no bars).
    nose_top = cy - s * 0.048
    nose_tip = cy + s * 0.080
    d.polygon([
        (cx - s * 0.014, nose_top), (cx + s * 0.014, nose_top),
        (cx + s * 0.026, nose_tip), (cx - s * 0.026, nose_tip),
    ], fill=shade(5) + (180,))
    d.line([(cx - s * 0.018, nose_top + s * 0.010), (cx - s * 0.027, nose_tip)],
           fill=shade(-18) + (180,), width=max(2, int(s * 0.012)))
    d.line([(cx + s * 0.018, nose_top + s * 0.010), (cx + s * 0.027, nose_tip)],
           fill=shade(-13) + (170,), width=max(2, int(s * 0.012)))
    d.ellipse([cx - s * 0.034, nose_tip - s * 0.024, cx + s * 0.034, nose_tip + s * 0.024],
              fill=shade(5) + (150,))
    d.ellipse([cx - s * 0.034, nose_tip - s * 0.004, cx + s * 0.034, nose_tip + s * 0.032],
              fill=shade(-10) + (120,))
    for sign in (-1, 1):
        nx = cx + sign * s * 0.017
        d.ellipse([nx - s * 0.010, nose_tip + s * 0.012, nx + s * 0.010, nose_tip + s * 0.026],
                  fill=shade(-52) + (200,))
        d.ellipse([nx - s * 0.005, nose_tip + s * 0.015, nx + s * 0.005, nose_tip + s * 0.023],
                  fill=(66, 42, 32) + (210,))

    # Thin lips in a skin/rose mix, subtle cupid bow, soft mouth line.
    mouth_y = cy + s * 0.158
    lip_w = s * 0.060
    upper = mix(lip, skin, 0.30)
    lower = mix(lip, (255, 214, 200), 0.22)
    d.line([(cx - lip_w * 1.10, mouth_y + s * 0.002), (cx + lip_w * 1.10, mouth_y + s * 0.002)],
           fill=shade(-14) + (90,), width=max(3, int(s * 0.012)))
    d.polygon([
        (cx - lip_w, mouth_y), (cx - lip_w * 0.42, mouth_y - s * 0.011),
        (cx, mouth_y - s * 0.004), (cx + lip_w * 0.42, mouth_y - s * 0.011),
        (cx + lip_w, mouth_y), (cx, mouth_y + s * 0.004),
    ], fill=upper)
    d.pieslice([cx - lip_w * 0.82, mouth_y - s * 0.002, cx + lip_w * 0.82, mouth_y + s * 0.030],
               0, 180, fill=lower)
    d.line([(cx - lip_w, mouth_y), (cx - lip_w * 0.36, mouth_y + s * 0.005),
            (cx, mouth_y + s * 0.007), (cx + lip_w * 0.36, mouth_y + s * 0.005),
            (cx + lip_w, mouth_y)], fill=mix(skin, (70, 34, 30), 0.55),
           width=max(2, int(s * 0.008)), joint="curve")
    d.ellipse([cx - s * 0.038, mouth_y + s * 0.052, cx + s * 0.038, mouth_y + s * 0.094],
              fill=shade(6) + (90,))
    # Faint smile lines, very soft.
    for sign in (-1, 1):
        d.line([(cx + sign * s * 0.070, mouth_y - s * 0.070),
                (cx + sign * s * 0.086, mouth_y - s * 0.010),
                (cx + sign * s * 0.076, mouth_y + s * 0.045)],
               fill=shade(-16) + (80,), width=max(1, int(s * 0.007)), joint="curve")

    # Hairline shading at temples, mixed softly into the skin.
    hair_edge = mix(hair, skin, 0.50)
    for sign in (-1, 1):
        edge_x = cx + sign * int(s * 0.235)
        d.polygon([
            (edge_x - sign * s * 0.060, cy - s * 0.20),
            (edge_x + sign * s * 0.035, cy - s * 0.20),
            (edge_x + sign * s * 0.030, cy + s * 0.02),
            (edge_x - sign * s * 0.025, cy + s * 0.06),
        ], fill=hair_edge + (120,))

    # Blur only the soft shading layer very slightly, then keep eyes crisp by
    # drawing them again on top would be costly; instead use a light blur over
    # the whole cell and redraw the eye catchlights.
    cell = img.crop((x0, y0, x0 + w, y0 + h)).filter(ImageFilter.GaussianBlur(radius=max(0.4, s / 900.0)))
    img.paste(cell, (x0, y0))
    d = ImageDraw.Draw(img, "RGBA")
    eye_y = cy - s * 0.046
    iris_r = s * 0.021
    for sign in (-1, 1):
        ex = cx + sign * s * 0.073
        glint_r = max(2.0, iris_r * 0.25)
        d.ellipse([ex - iris_r * 0.46 - glint_r, eye_y - iris_r * 0.52 - glint_r,
                   ex - iris_r * 0.46 + glint_r, eye_y - iris_r * 0.52 + glint_r],
                  fill=(252, 248, 238))


def build_atlas(path, cols, rows, cell_w, cell_h, draw_fn):
    img = Image.new("RGB", (cols * cell_w, rows * cell_h), (0, 0, 0))
    for index in range(cols * rows):
        col = index % cols
        row = index // cols
        draw_fn(img, index, col * cell_w, row * cell_h, cell_w, cell_h)
    img.save(path, "PNG", optimize=True)
    return img.size


def draw_cloth_cell(img, index, x0, y0, w, h):
    """2x2 character atlas: skin pores, woven cloth, hair strands, leather."""
    d = ImageDraw.Draw(img, "RGBA")
    s = min(w, h)
    rng = random.Random(0x4D27C0 + index * 59)
    if index == 0:
        d.rectangle([x0, y0, x0 + w - 1, y0 + h - 1], fill=(210, 160, 130))
        for _ in range(s * 10):
            px, py = rng.randint(x0, x0 + w - 1), rng.randint(y0, y0 + h - 1)
            v = rng.randint(-12, 12)
            d.ellipse([px, py, px + rng.randint(1, 3), py + rng.randint(1, 3)],
                      fill=(210 + v, 160 + v, 130 + v) + (130,))
    elif index == 1:
        d.rectangle([x0, y0, x0 + w - 1, y0 + h - 1], fill=(60, 90, 120))
        step = max(3, s // 64)
        for k in range(0, s, step):
            d.line([(x0 + k, y0), (x0 + k, y0 + h)], fill=(48, 76, 104), width=1)
            d.line([(x0, y0 + k), (x0 + w, y0 + k)], fill=(74, 106, 136), width=1)
            # Tiny weave dots between warp and weft at 2x resolution.
            for j in range(step, s, step * 2):
                d.point((x0 + k + j % step, y0 + (j + k) % s), fill=(84, 116, 146))
        # Faint stitched seam lines.
        for k in (0.18, 0.64):
            yy = y0 + int(s * k)
            for xx in range(x0 + 6, x0 + w - 6, max(6, s // 48)):
                d.line([(xx, yy), (xx + max(3, s // 80), yy)], fill=(44, 68, 94), width=2)
    elif index == 2:
        d.rectangle([x0, y0, x0 + w - 1, y0 + h - 1], fill=(45, 32, 24))
        for k in range(110):
            xx = x0 + s * k // 110
            tone = 50 + (k % 7) * 4
            d.line([(xx, y0), (xx + rng.randint(-9, 9), y0 + h)],
                   fill=(tone + 16, tone + 4, tone - 4), width=max(1, s // 180))
    else:
        d.rectangle([x0, y0, x0 + w - 1, y0 + h - 1], fill=(110, 70, 45))
        for _ in range(s * 9):
            px, py = rng.randint(x0, x0 + w - 1), rng.randint(y0, y0 + h - 1)
            v = rng.randint(-15, 13)
            r = rng.randint(1, 4)
            d.ellipse([px, py, px + r, py + r], fill=(110 + v, 70 + v, 45 + v) + (150,))


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def main():
    os.makedirs(SOURCE, exist_ok=True)
    assets = []
    face_high = os.path.join(SOURCE, "M27FaceAtlasHigh.png")
    face_low = os.path.join(SOURCE, "M27FaceAtlasLow.png")
    cloth_high = os.path.join(SOURCE, "M27ClothAtlasHigh.png")
    cloth_low = os.path.join(SOURCE, "M27ClothAtlasLow.png")

    def face_draw(img, index, x0, y0, w, h):
        draw_face_cell(img, index, x0, y0, w, h)

    def cloth_draw(img, index, x0, y0, w, h):
        draw_cloth_cell(img, index, x0, y0, w, h)

    fh = build_atlas(face_high, 4, 2, 512, 512, face_draw)
    fl = build_atlas(face_low, 4, 2, 256, 256, face_draw)
    ch = build_atlas(cloth_high, 2, 2, 512, 512, cloth_draw)
    cl = build_atlas(cloth_low, 2, 2, 256, 256, cloth_draw)

    for name, path, size, kind, extra in [
        ("M27FaceAtlasHigh", face_high, fh, "faceAtlas", {"columns": 4, "rows": 2, "cells": FACE_CELLS}),
        ("M27FaceAtlasLow", face_low, fl, "faceAtlas", {"columns": 4, "rows": 2, "cells": FACE_CELLS}),
        ("M27ClothAtlasHigh", cloth_high, ch, "clothAtlas", {"columns": 2, "rows": 2, "cells": ["skin", "cloth", "hair", "leather"]}),
        ("M27ClothAtlasLow", cloth_low, cl, "clothAtlas", {"columns": 2, "rows": 2, "cells": ["skin", "cloth", "hair", "leather"]}),
    ]:
        entry = {
            "name": name,
            "file": "source/" + os.path.basename(path),
            "kind": kind,
            "width": size[0],
            "height": size[1],
            "sha256": sha256(path),
            "bytes": os.path.getsize(path),
        }
        entry.update(extra)
        assets.append(entry)

    manifest = {
        "milestone": "M27",
        "version": "1.17.0",
        "build": 29,
        "generator": "Tools/generate_m27_assets.py",
        "assets": assets,
        "faceCells": FACE_CELLS,
    }
    with open(MANIFEST, "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2, sort_keys=True)
        f.write("\n")

    provenance = {
        "source": "Procedural Pillow drawing in Tools/generate_m27_assets.py",
        "prompt": PROMPT,
        "originalNames": ["Marisol", "Vice", "Luna Boutique", "Tide Mart", "Palms Hardware", "Marisol Garage"],
        "forbiddenBrands": FORBIDDEN,
        "containsForbiddenBrand": any(b.lower() in PROMPT.lower() for b in FORBIDDEN),
        "assets": [a["name"] for a in assets],
    }
    with open(PROVENANCE, "w", encoding="utf-8") as f:
        json.dump(provenance, f, indent=2, sort_keys=True)
        f.write("\n")

    print("M27 assets: face High %s Low %s, cloth High %s Low %s" % (fh, fl, ch, cl))
    print("M27 assets: %d assets, manifest=%s" % (len(assets), MANIFEST))


if __name__ == "__main__":
    main()
