#!/usr/bin/env python3
"""Builds the original M28 sculpted face and cloth atlases (High and Low).

M28 face atlas: sculpted shading for the eight Marisol archetypes with a warm
brow ridge, recessed eye sockets, nose bridge and tip, cheekbones, jaw and
chin planes, clear sclera, iris, pupil and catchlight, upper lid and lashes,
soft thin brows, lips near skin tone and no pale cheek patches. The cloth
atlas redraws skin pores, woven fabric, layered hair strands and leather grain
at High 1024 and Low 512 resolution. No external images or brands.
Run from the repo root:
python3 Tools/generate_m28_assets.py
"""
import hashlib
import json
import os
import random
import sys

try:
    from PIL import Image, ImageDraw, ImageFilter
except Exception as exc:  # pragma: no cover
    print("Pillow is required to regenerate M28 source art:", exc)
    sys.exit(1)

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS = os.path.join(ROOT, "Vice", "M28Assets")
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
    "Original M28 sculpted face and cloth atlases: eight natural human faces "
    "for the Marisol pedestrians with a brow ridge, recessed eye sockets, nose "
    "bridge and tip, cheekbones, jaw and chin shading, clear sclera, iris, "
    "pupil and catchlight, upper lid and lashes, soft thin brows, lips near "
    "skin tone and no pale cheek patches. Layered hair strands, woven cloth, "
    "skin pores and leather grain. No real brands, logos or characters."
)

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
    lip = mix(skin, (156, 94, 88), 0.32)
    s = float(min(w, h))
    cx = x0 + w // 2
    cy = y0 + h // 2
    rng = random.Random(0x4D28F0 + index * 71)

    def shade(delta):
        return tuple(max(0, min(255, c + delta)) for c in skin)

    d.rectangle([x0, y0, x0 + w - 1, y0 + h - 1], fill=skin)

    # Subtle skin variation: many low-contrast soft dabs, no hard shapes and
    # no pale cheek discs.
    for _ in range(int(s * 0.50)):
        px = x0 + rng.uniform(0.06, 0.94) * w
        py = y0 + rng.uniform(0.06, 0.94) * h
        rr = rng.uniform(s * 0.018, s * 0.065)
        dv = rng.randint(-8, 8)
        d.ellipse([px - rr, py - rr, px + rr, py + rr], fill=shade(dv) + (26,))

    # Forehead light, temple planes and under-jaw shadow.
    d.ellipse([cx - s * 0.18, cy - s * 0.34, cx + s * 0.18, cy - s * 0.10], fill=shade(7) + (85,))
    for sign in (-1, 1):
        tx = cx + sign * s * 0.22
        d.ellipse([tx - s * 0.060, cy - s * 0.10, tx + s * 0.060, cy + s * 0.16], fill=shade(-10) + (46,))
    d.ellipse([cx - s * 0.17, cy + s * 0.23, cx + s * 0.17, cy + s * 0.36], fill=shade(-10) + (72,))

    # Sculpted brow ridge: soft light above the brows and a warm shadow below.
    brow_y = cy - s * 0.145
    d.ellipse([cx - s * 0.19, brow_y - s * 0.050, cx + s * 0.19, brow_y + s * 0.020], fill=shade(9) + (85,))
    d.ellipse([cx - s * 0.18, brow_y + s * 0.018, cx + s * 0.18, brow_y + s * 0.044], fill=shade(-15) + (80,))

    # Soft thin brows, mostly hair mixed with skin.
    brow_col = mix(hair, skin, 0.24)
    for sign in (-1, 1):
        ex = cx + sign * s * 0.078
        pts = [
            (ex - sign * s * 0.052, brow_y + s * 0.014),
            (ex - sign * s * 0.020, brow_y - s * 0.006),
            (ex + sign * s * 0.026, brow_y - s * 0.003),
            (ex + sign * s * 0.052, brow_y + s * 0.013),
        ]
        d.line(pts, fill=brow_col, width=max(4, int(s * 0.021)), joint="curve")
        d.line([(pts[1][0], pts[1][1] + s * 0.004), (pts[2][0], pts[2][1] + s * 0.004)],
               fill=shade(-10), width=max(1, int(s * 0.005)), joint="curve")

    # Eyes: clear almond sclera, recessed socket shadow, iris, pupil, catchlight,
    # upper lid, lashes and soft lower lid.
    eye_y = cy - s * 0.060
    eye_w = s * 0.074
    eye_h = s * 0.036
    lash_col = mix(hair, skin, 0.14)
    for sign in (-1, 1):
        ex = cx + sign * s * 0.088
        d.ellipse([ex - eye_w * 1.50, eye_y - eye_h * 2.0,
                   ex + eye_w * 1.50, eye_y + eye_h * 1.70], fill=shade(-22) + (105,))
        almond = [
            (ex - eye_w, eye_y + s * 0.004),
            (ex - eye_w * 0.50, eye_h * -0.86 + eye_y),
            (ex, eye_y - eye_h),
            (ex + eye_w * 0.50, eye_y - eye_h * 0.86),
            (ex + eye_w, eye_y + s * 0.004),
            (ex + eye_w * 0.50, eye_y + eye_h * 0.76),
            (ex, eye_y + eye_h * 0.92),
            (ex - eye_w * 0.50, eye_y + eye_h * 0.76),
        ]
        d.polygon(almond, fill=(236, 231, 222))
        # Upper lid folds over the top of the sclera.
        d.line([(ex - eye_w * 0.98, eye_y - eye_h * 0.22), (ex - eye_w * 0.46, eye_y - eye_h * 0.86),
                (ex, eye_y - eye_h * 1.04), (ex + eye_w * 0.46, eye_y - eye_h * 0.86),
                (ex + eye_w * 0.98, eye_y - eye_h * 0.22)], fill=shade(-18), width=max(4, int(s * 0.018)), joint="curve")
        # Iris with limbal ring and lighter lower crescent.
        iris_r = s * 0.034
        d.ellipse([ex - iris_r, eye_y - iris_r, ex + iris_r, eye_y + iris_r],
                  fill=mix(eye_col, (18, 13, 10), 0.46))
        d.ellipse([ex - iris_r * 0.80, eye_y - iris_r * 0.80, ex + iris_r * 0.80, eye_y + iris_r * 0.80],
                  fill=eye_col)
        d.ellipse([ex - iris_r * 0.30, eye_y + iris_r * 0.10, ex + iris_r * 0.54, eye_y + iris_r * 0.74],
                  fill=mix(eye_col, (198, 158, 96), 0.40) + (160,))
        pupil_r = iris_r * 0.44
        d.ellipse([ex - pupil_r, eye_y - pupil_r, ex + pupil_r, eye_y + pupil_r], fill=(13, 10, 9))
        glint_r = max(2.5, iris_r * 0.27)
        d.ellipse([ex - iris_r * 0.44 - glint_r, eye_y - iris_r * 0.50 - glint_r,
                   ex - iris_r * 0.44 + glint_r, eye_y - iris_r * 0.50 + glint_r],
                  fill=(253, 250, 240))
        # Upper lash line with a small outer wing and soft lower lid.
        d.line([(ex - eye_w, eye_y + s * 0.004), (ex - eye_w * 0.50, eye_y - eye_h * 0.88),
                (ex, eye_y - eye_h * 1.04), (ex + eye_w * 0.50, eye_y - eye_h * 0.88),
                (ex + eye_w, eye_y + s * 0.004)], fill=lash_col,
               width=max(4, int(s * 0.019)), joint="curve")
        d.line([(ex + sign * eye_w, eye_y + s * 0.004),
                (ex + sign * eye_w * 1.10, eye_y - eye_h * 0.22)], fill=lash_col,
               width=max(3, int(s * 0.012)), joint="curve")
        d.line([(ex - eye_w * 0.82, eye_y + eye_h * 0.56), (ex, eye_y + eye_h * 0.92),
                (ex + eye_w * 0.82, eye_y + eye_h * 0.56)], fill=shade(-26),
               width=max(1, int(s * 0.006)), joint="curve")

    # Nose: bridge highlight, side planes, tip warmth and small nostrils.
    nose_top = cy - s * 0.055
    nose_tip = cy + s * 0.088
    d.polygon([(cx - s * 0.014, nose_top), (cx + s * 0.014, nose_top),
               (cx + s * 0.028, nose_tip), (cx - s * 0.028, nose_tip)], fill=shade(7) + (190,))
    d.line([(cx - s * 0.020, nose_top + s * 0.012), (cx - s * 0.031, nose_tip)],
           fill=shade(-22) + (190,), width=max(2, int(s * 0.014)))
    d.line([(cx + s * 0.020, nose_top + s * 0.012), (cx + s * 0.031, nose_tip)],
           fill=shade(-16) + (180,), width=max(2, int(s * 0.014)))
    d.ellipse([cx - s * 0.036, nose_tip - s * 0.028, cx + s * 0.036, nose_tip + s * 0.022],
              fill=shade(7) + (160,))
    d.ellipse([cx - s * 0.036, nose_tip - s * 0.002, cx + s * 0.036, nose_tip + s * 0.036],
              fill=shade(-11) + (130,))
    for sign in (-1, 1):
        nx = cx + sign * s * 0.018
        d.ellipse([nx - s * 0.011, nose_tip + s * 0.012, nx + s * 0.011, nose_tip + s * 0.027],
                  fill=shade(-56) + (205,))
        d.ellipse([nx - s * 0.005, nose_tip + s * 0.015, nx + s * 0.005, nose_tip + s * 0.024],
                  fill=(62, 38, 30) + (215,))

    # Cheekbone planes (soft warm shadow under the cheekbone, no pale discs).
    for sign in (-1, 1):
        d.ellipse([cx + sign * s * 0.110 - s * 0.060, cy + s * 0.015 - s * 0.036,
                   cx + sign * s * 0.110 + s * 0.060, cy + s * 0.015 + s * 0.036],
                  fill=shade(-9) + (60,))

    # Lips near skin tone, thin cupid bow, soft mouth line and chin shade.
    mouth_y = cy + s * 0.172
    lip_w = s * 0.064
    upper = mix(lip, skin, 0.34)
    lower = mix(lip, (250, 212, 198), 0.24)
    d.line([(cx - lip_w * 1.12, mouth_y + s * 0.002), (cx + lip_w * 1.12, mouth_y + s * 0.002)],
           fill=shade(-14) + (92,), width=max(3, int(s * 0.012)))
    d.polygon([(cx - lip_w, mouth_y), (cx - lip_w * 0.42, mouth_y - s * 0.012),
               (cx, mouth_y - s * 0.004), (cx + lip_w * 0.42, mouth_y - s * 0.012),
               (cx + lip_w, mouth_y), (cx, mouth_y + s * 0.004)], fill=upper)
    d.pieslice([cx - lip_w * 0.84, mouth_y - s * 0.002, cx + lip_w * 0.84, mouth_y + s * 0.032],
               0, 180, fill=lower)
    d.line([(cx - lip_w, mouth_y), (cx - lip_w * 0.36, mouth_y + s * 0.005),
            (cx, mouth_y + s * 0.007), (cx + lip_w * 0.36, mouth_y + s * 0.005),
            (cx + lip_w, mouth_y)], fill=mix(skin, (70, 34, 30), 0.55),
           width=max(2, int(s * 0.008)), joint="curve")
    d.ellipse([cx - s * 0.040, mouth_y + s * 0.053, cx + s * 0.040, mouth_y + s * 0.100],
              fill=shade(7) + (95,))
    d.ellipse([cx - s * 0.060, mouth_y + s * 0.100, cx + s * 0.060, mouth_y + s * 0.128],
              fill=shade(-13) + (85,))
    # Jaw plane shading along the lower sides and chin highlight.
    for sign in (-1, 1):
        d.line([(cx + sign * s * 0.130, cy + s * 0.120),
                (cx + sign * s * 0.105, cy + s * 0.190),
                (cx + sign * s * 0.060, cy + s * 0.232)],
               fill=shade(-15) + (85,), width=max(2, int(s * 0.014)), joint="curve")
        d.line([(cx + sign * s * 0.070, mouth_y - s * 0.072),
                (cx + sign * s * 0.088, mouth_y - s * 0.010),
                (cx + sign * s * 0.078, mouth_y + s * 0.048)],
               fill=shade(-16) + (70,), width=max(1, int(s * 0.007)), joint="curve")
    d.ellipse([cx - s * 0.040, cy + s * 0.330, cx + s * 0.040, cy + s * 0.372], fill=shade(8) + (80,))

    # Soft hairline shading at the temples.
    hair_edge = mix(hair, skin, 0.50)
    for sign in (-1, 1):
        edge_x = cx + sign * int(s * 0.238)
        d.polygon([(edge_x - sign * s * 0.062, cy - s * 0.21),
                   (edge_x + sign * s * 0.035, cy - s * 0.21),
                   (edge_x + sign * s * 0.030, cy + s * 0.02),
                   (edge_x - sign * s * 0.025, cy + s * 0.06)], fill=hair_edge + (118,))

    # Blur the soft shading slightly, then redraw crisp catchlights.
    cell = img.crop((x0, y0, x0 + w, y0 + h)).filter(ImageFilter.GaussianBlur(radius=max(0.4, s / 950.0)))
    img.paste(cell, (x0, y0))
    d = ImageDraw.Draw(img, "RGBA")
    eye_y = cy - s * 0.060
    iris_r = s * 0.024
    for sign in (-1, 1):
        ex = cx + sign * s * 0.079
        glint_r = max(2.0, iris_r * 0.27)
        d.ellipse([ex - iris_r * 0.44 - glint_r, eye_y - iris_r * 0.50 - glint_r,
                   ex - iris_r * 0.44 + glint_r, eye_y - iris_r * 0.50 + glint_r],
                  fill=(254, 250, 240))


def build_atlas(path, cols, rows, cell_w, cell_h, draw_fn):
    img = Image.new("RGB", (cols * cell_w, rows * cell_h), (0, 0, 0))
    for index in range(cols * rows):
        col = index % cols
        row = index // cols
        draw_fn(img, index, col * cell_w, row * cell_h, cell_w, cell_h)
    img.save(path, "PNG", optimize=True)
    return img.size


def draw_cloth_cell(img, index, x0, y0, w, h):
    """2x2 character atlas: skin pores, woven cloth, layered hair, leather."""
    d = ImageDraw.Draw(img, "RGBA")
    s = min(w, h)
    rng = random.Random(0x4D28C0 + index * 59)
    if index == 0:
        d.rectangle([x0, y0, x0 + w - 1, y0 + h - 1], fill=(210, 160, 130))
        for _ in range(s * 11):
            px, py = rng.randint(x0, x0 + w - 1), rng.randint(y0, y0 + h - 1)
            v = rng.randint(-11, 11)
            d.ellipse([px, py, px + rng.randint(1, 3), py + rng.randint(1, 3)],
                      fill=(210 + v, 160 + v, 130 + v) + (125,))
    elif index == 1:
        d.rectangle([x0, y0, x0 + w - 1, y0 + h - 1], fill=(66, 86, 104))
        step = max(3, s // 64)
        for k in range(0, s, step):
            d.line([(x0 + k, y0), (x0 + k, y0 + h)], fill=(52, 72, 92), width=1)
            d.line([(x0, y0 + k), (x0 + w, y0 + k)], fill=(80, 102, 122), width=1)
            for j in range(step, s, step * 2):
                d.point((x0 + k + j % step, y0 + (j + k) % s), fill=(92, 114, 134))
        for k in (0.18, 0.64):
            yy = y0 + int(s * k)
            for xx in range(x0 + 6, x0 + w - 6, max(6, s // 48)):
                d.line([(xx, yy), (xx + max(3, s // 80), yy)], fill=(46, 64, 82), width=2)
    elif index == 2:
        # Layered hair strands: dark base, many fine light and dark striations.
        d.rectangle([x0, y0, x0 + w - 1, y0 + h - 1], fill=(44, 32, 25))
        for k in range(140):
            xx = x0 + s * k // 140
            tone = 46 + (k % 9) * 5
            d.line([(xx, y0), (xx + rng.randint(-10, 10), y0 + h)],
                   fill=(tone + 20, tone + 6, tone - 2), width=max(1, s // 190))
        for k in range(22):
            xx = x0 + rng.randint(6, w - 6)
            d.line([(xx, y0 + h // 5), (xx + rng.randint(-14, 14), y0 + h - h // 5)],
                   fill=(92, 74, 58, 105), width=max(1, s // 260))
    else:
        d.rectangle([x0, y0, x0 + w - 1, y0 + h - 1], fill=(112, 72, 46))
        for _ in range(s * 9):
            px, py = rng.randint(x0, x0 + w - 1), rng.randint(y0, y0 + h - 1)
            v = rng.randint(-14, 12)
            r = rng.randint(1, 4)
            d.ellipse([px, py, px + r, py + r], fill=(112 + v, 72 + v, 46 + v) + (145,))


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def main():
    os.makedirs(SOURCE, exist_ok=True)
    assets = []
    face_high = os.path.join(SOURCE, "M28FaceAtlasHigh.png")
    face_low = os.path.join(SOURCE, "M28FaceAtlasLow.png")
    cloth_high = os.path.join(SOURCE, "M28ClothAtlasHigh.png")
    cloth_low = os.path.join(SOURCE, "M28ClothAtlasLow.png")

    def face_draw(img, index, x0, y0, w, h):
        draw_face_cell(img, index, x0, y0, w, h)

    def cloth_draw(img, index, x0, y0, w, h):
        draw_cloth_cell(img, index, x0, y0, w, h)

    fh = build_atlas(face_high, 4, 2, 512, 512, face_draw)
    fl = build_atlas(face_low, 4, 2, 256, 256, face_draw)
    ch = build_atlas(cloth_high, 2, 2, 512, 512, cloth_draw)
    cl = build_atlas(cloth_low, 2, 2, 256, 256, cloth_draw)

    for name, path, size, kind, extra in [
        ("M28FaceAtlasHigh", face_high, fh, "faceAtlas", {"columns": 4, "rows": 2, "cells": FACE_CELLS}),
        ("M28FaceAtlasLow", face_low, fl, "faceAtlas", {"columns": 4, "rows": 2, "cells": FACE_CELLS}),
        ("M28ClothAtlasHigh", cloth_high, ch, "clothAtlas", {"columns": 2, "rows": 2, "cells": ["skin", "cloth", "hair", "leather"]}),
        ("M28ClothAtlasLow", cloth_low, cl, "clothAtlas", {"columns": 2, "rows": 2, "cells": ["skin", "cloth", "hair", "leather"]}),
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
        "milestone": "M28",
        "version": "1.18.0",
        "build": 30,
        "generator": "Tools/generate_m28_assets.py",
        "assets": assets,
        "faceCells": FACE_CELLS,
    }
    with open(MANIFEST, "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2, sort_keys=True)
        f.write("\n")

    provenance = {
        "source": "Procedural Pillow drawing in Tools/generate_m28_assets.py",
        "prompt": PROMPT,
        "originalNames": ["Marisol", "Vice", "Luna Boutique", "Tide Mart", "Palms Hardware", "Marisol Garage"],
        "forbiddenBrands": FORBIDDEN,
        "containsForbiddenBrand": any(b.lower() in PROMPT.lower() for b in FORBIDDEN),
        "assets": [a["name"] for a in assets],
    }
    with open(PROVENANCE, "w", encoding="utf-8") as f:
        json.dump(provenance, f, indent=2, sort_keys=True)
        f.write("\n")

    print("M28 assets: face High %s Low %s, cloth High %s Low %s" % (fh, fl, ch, cl))
    print("M28 assets: %d assets, manifest=%s" % (len(assets), MANIFEST))


if __name__ == "__main__":
    main()
