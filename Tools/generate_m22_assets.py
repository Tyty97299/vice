#!/usr/bin/env python3
"""Builds the original M22 city life prop atlases (High 1024, Low 512).

No external images or fonts are required: every cell is drawn procedurally
with Pillow, so the art is original work made for Vice. Writes both source
PNGs, manifest.json and provenance.json. Run from the repo root:
python3 Tools/generate_m22_assets.py
"""
import hashlib
import json
import math
import os
import random
import sys

try:
    from PIL import Image, ImageDraw, ImageFilter, ImageFont
except Exception as exc:  # pragma: no cover
    print("Pillow is required to regenerate M22 source art:", exc)
    sys.exit(1)

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS = os.path.join(ROOT, "Vice", "M22Assets")
SOURCE = os.path.join(ASSETS, "source")
MANIFEST = os.path.join(ASSETS, "manifest.json")
PROVENANCE = os.path.join(ASSETS, "provenance.json")

CELLS = [
    "palmBark", "palmFrond", "benchWood", "binMetal",
    "bollardStripe", "lampMetal", "shoreFoam", "lifeguardSign",
]
ORIGINAL_NAMES = ["Marisol Beach", "Marisol Cab Co.", "Marisol Island"]
FORBIDDEN = [
    "Nike", "Adidas", "Coca-Cola", "Pepsi", "McDonald's", "Starbucks",
    "Ferrari", "Lamborghini", "Porsche", "BMW", "Mercedes", "Apple",
    "Samsung", "Sony", "Netflix", "Disney", "Miami Vice",
]
PROMPT = (
    "Original Marisol city life prop texture cells: palm bark, palm frond, "
    "bench wood, bin metal, bollard reflective stripe, lamp metal, shore foam, "
    "and a MARISOL BEACH lifeguard sign. No real brands, logos or characters."
)


def lerp(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


def draw_cell(img, index, x0, y0, size):
    rng = random.Random(0x4D22 + index * 97)
    d = ImageDraw.Draw(img)
    x1, y1 = x0 + size, y0 + size
    if index == 0:  # palm bark
        d.rectangle([x0, y0, x1, y1], fill=(86, 59, 38))
        for y in range(y0, y1, max(4, size // 32)):
            shade = rng.randint(-18, 18)
            c = (88 + shade, 60 + shade, 38 + shade // 2)
            d.rectangle([x0, y, x1, min(y1, y + max(3, size // 48))], fill=c)
        for _ in range(size * 2):
            px = rng.randint(x0, x1 - 1)
            py = rng.randint(y0, y1 - 1)
            v = rng.randint(-22, 22)
            d.point((px, py), fill=(92 + v, 64 + v, 42 + v))
        for k in range(5):
            cx = x0 + int(size * (0.15 + 0.17 * k))
            d.line([(cx, y0), (cx + int(size * 0.04), y1)], fill=(58, 38, 24), width=max(2, size // 60))
    elif index == 1:  # palm frond
        d.rectangle([x0, y0, x1, y1], fill=(24, 96, 42))
        mid = (x0 + size // 2, y1 - size // 14)
        tip = (x0 + size // 2, y0 + size // 14)
        for k in range(22):
            t = k / 21.0
            y = int(lerp((y1 - size // 14, 0, 0), (y0 + size // 14, 0, 0), t)[0])
            reach = int(size * 0.44 * math.sin(math.pi * (0.12 + 0.82 * t)))
            col = (34 + (k * 7) % 24, 122 + (k * 11) % 38, 48 + (k * 5) % 22)
            d.line([mid, (mid[0] - reach, y + size // 16)], fill=col, width=max(2, size // 44))
            d.line([mid, (mid[0] + reach, y + size // 16)], fill=col, width=max(2, size // 44))
        d.line([mid, tip], fill=(92, 146, 58), width=max(3, size // 38))
    elif index == 2:  # bench wood
        d.rectangle([x0, y0, x1, y1], fill=(126, 82, 44))
        planks = 5
        for p in range(planks):
            py0 = y0 + int(size * p / planks)
            py1 = y0 + int(size * (p + 1) / planks) - max(2, size // 90)
            shade = rng.randint(-10, 12)
            d.rectangle([x0, py0, x1, py1], fill=(128 + shade, 84 + shade, 44 + shade // 2))
            for g in range(8):
                gy = rng.randint(py0 + 2, max(py0 + 3, py1 - 2))
                d.line([(x0, gy), (x1, gy + rng.randint(-3, 3))], fill=(104, 66, 34), width=1)
        for _ in range(size // 5):
            px = rng.randint(x0, x1 - 1)
            py = rng.randint(y0, y1 - 1)
            d.ellipse([px, py, px + max(2, size // 90), py + max(2, size // 110)], fill=(74, 46, 24))
    elif index == 3:  # bin metal
        d.rectangle([x0, y0, x1, y1], fill=(28, 52, 46))
        for y in range(y0, y1, max(3, size // 70)):
            c = (34, 62, 54) if ((y - y0) // max(3, size // 70)) % 2 == 0 else (24, 46, 40)
            d.line([(x0, y), (x1, y)], fill=c, width=max(1, size // 120))
        d.rectangle([x0, y0, x0 + size // 8, y1], fill=(42, 74, 64))
        d.rectangle([x0 + size // 4, y0, x0 + size // 4 + size // 10, y1], fill=(52, 88, 76))
        for _ in range(size // 3):
            px = rng.randint(x0, x1 - 1)
            py = rng.randint(y0, y1 - 1)
            v = rng.randint(-8, 12)
            d.point((px, py), fill=(34 + v, 64 + v, 54 + v))
    elif index == 4:  # bollard stripe
        d.rectangle([x0, y0, x1, y1], fill=(26, 62, 68))
        band_h = max(6, size // 7)
        for row, yy in enumerate(range(y0 + size // 5, y1 - size // 5, band_h * 2)):
            col = (238, 190, 74) if row % 2 == 0 else (218, 224, 214)
            d.polygon([(x0, yy + band_h), (x1, yy + band_h // 2), (x1, yy - band_h // 2), (x0, yy)], fill=col)
            d.line([(x0, yy + band_h), (x1, yy + band_h // 2)], fill=(40, 46, 48), width=max(1, size // 80))
        d.line([(x0 + size // 2, y0), (x0 + size // 2, y1)], fill=(132, 140, 138), width=max(1, size // 100))
    elif index == 5:  # lamp metal
        d.rectangle([x0, y0, x1, y1], fill=(46, 52, 56))
        for k in range(24):
            xx = x0 + int(size * k / 24)
            t = 0.5 + 0.5 * math.sin(k * 0.55)
            col = lerp((28, 32, 36), (104, 114, 118), t)
            d.line([(xx, y0), (xx, y1)], fill=col, width=max(2, size // 70))
        for y in range(y0, y1, max(4, size // 36)):
            d.line([(x0, y), (x1, y)], fill=(36, 41, 45), width=1)
        d.rectangle([x0, y0, x0 + size // 12, y1], fill=(78, 86, 90))
    elif index == 6:  # shore foam
        d.rectangle([x0, y0, x1, y1], fill=(118, 176, 178))
        for k in range(34):
            y = y0 + int(size * (k + 0.5) / 34.0)
            amp = size * 0.035
            col = (208 + (k % 5) * 8, 232 + (k % 4) * 5, 228 + (k % 3) * 6)
            pts = []
            for s in range(25):
                xx = x0 + int(size * s / 24.0)
                yy = int(y + math.sin(s * 0.8 + k * 0.7) * amp + math.sin(s * 1.9 + k) * amp * 0.45)
                pts.append((xx, yy))
            d.line(pts, fill=col, width=max(2, size // 46))
        for _ in range(size * 2):
            px = rng.randint(x0, x1 - 1)
            py = rng.randint(y0, y1 - 1)
            if rng.random() < 0.75:
                d.ellipse([px, py, px + max(2, size // 70), py + max(2, size // 70)], fill=(238, 246, 240))
    else:  # lifeguard sign: MARISOL BEACH
        d.rectangle([x0, y0, x1, y1], fill=(228, 204, 152))
        d.rectangle([x0, y0, x1, y0 + size // 8], fill=(196, 62, 48))
        d.rectangle([x0, y1 - size // 8, x1, y1], fill=(196, 62, 48))
        d.rectangle([x0 + size // 16, y0 + size // 7, x1 - size // 16, y1 - size // 7],
                    outline=(28, 108, 104), width=max(2, size // 48))
        font = None
        for fp in (
            "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
            "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf",
            "/System/Library/Fonts/Supplemental/Arial Bold.ttf",
        ):
            if os.path.exists(fp):
                try:
                    font = ImageFont.truetype(fp, max(10, size // 7))
                    break
                except Exception:
                    font = None
        if font is None:
            font = ImageFont.load_default()
        lines = ["MARISOL", "BEACH"]
        for li, text in enumerate(lines):
            box = d.textbbox((0, 0), text, font=font)
            tw, th = box[2] - box[0], box[3] - box[1]
            tx = x0 + (size - tw) // 2 - box[0]
            ty = y0 + int(size * (0.22 + 0.34 * li)) - box[1]
            d.text((tx + max(1, size // 90), ty + max(1, size // 90)), text, font=font, fill=(120, 86, 52))
            d.text((tx, ty), text, font=font, fill=(20, 84, 88))
        d.polygon([(x0 + size // 2 - size // 10, y0 + size // 50),
                   (x0 + size // 2 + size // 10, y0 + size // 50),
                   (x0 + size // 2, y0 + size // 8 - size // 60)], fill=(238, 190, 74))


def build(size, name):
    cols, rows = 4, 2
    cell = size // cols
    img = Image.new("RGB", (size, size), (18, 22, 26))
    for idx in range(len(CELLS)):
        cx = (idx % cols) * cell
        cy = (idx // cols) * (size // rows)
        draw_cell(img, idx, cx, cy, cell)
    # M25: soften noisy metal and bark cells so they do not sparkle at range.
    for idx, radius in ((0, 0.8), (3, 1.2), (5, 1.0)):
        cx = (idx % cols) * cell
        cy = (idx // cols) * (size // rows)
        crop = img.crop((cx, cy, cx + cell, cy + cell)).filter(ImageFilter.GaussianBlur(radius))
        img.paste(crop, (cx, cy))
    # Tiny inset seams keep mip seams dark and cells clearly separated.
    d = ImageDraw.Draw(img)
    for c in range(cols + 1):
        d.line([(min(c * cell, size - 1), 0), (min(c * cell, size - 1), size - 1)], fill=(18, 22, 26), width=max(1, size // 512))
    for r in range(rows + 1):
        d.line([(0, min(r * (size // rows), size - 1)), (size - 1, min(r * (size // rows), size - 1))], fill=(18, 22, 26), width=max(1, size // 512))
    out = os.path.join(SOURCE, name + ".png")
    img.save(out, "PNG", optimize=True)
    return out


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def main():
    os.makedirs(SOURCE, exist_ok=True)
    high = build(1024, "M22PropsAtlasHigh")
    low = build(512, "M22PropsAtlasLow")
    assets = []
    for name, path, dim, tier in (
        ("M22PropsAtlasHigh", high, 1024, "high"),
        ("M22PropsAtlasLow", low, 512, "low-medium"),
    ):
        assets.append({
            "name": name,
            "kind": "propsAtlas",
            "file": "source/" + os.path.basename(path),
            "width": dim,
            "height": dim,
            "srgb": True,
            "mipmaps": True,
            "sourceFormat": "png",
            "gpuFormat": "astc4x4",
            "tier": tier,
            "cells": CELLS,
            "originalName": "Marisol Beach",
            "prompt": PROMPT,
            "generator": "Tools/generate_m22_assets.py (Pillow procedural original art)",
            "license": "Original work generated for Vice. No real brands, logos or copyrighted characters.",
            "sha256": sha256(path),
        })
    manifest = {
        "version": "1.12.0",
        "build": 24,
        "phase": "M22",
        "originalNames": ORIGINAL_NAMES,
        "forbiddenBrands": FORBIDDEN,
        "generator": "Tools/generate_m22_assets.py (Pillow procedural original art)",
        "license": "Original work generated for Vice. No real brands, logos or copyrighted characters.",
        "assets": assets,
    }
    with open(MANIFEST, "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)
        f.write("\n")
    provenance = {
        "phase": "M22",
        "version": "1.12.0",
        "build": 24,
        "source": "Fully procedural Pillow composition in Tools/generate_m22_assets.py; no third-party art, photos, logos or brands.",
        "originalNames": ORIGINAL_NAMES + ["MARISOL BEACH"],
        "cells": CELLS,
        "assets": [{"name": a["name"], "sha256": a["sha256"], "width": a["width"], "height": a["height"]} for a in assets],
    }
    with open(PROVENANCE, "w", encoding="utf-8") as f:
        json.dump(provenance, f, indent=2)
        f.write("\n")
    print("M22 assets: %s %dx%d, %s %dx%d, %d cells" % (
        os.path.basename(high), 1024, 1024, os.path.basename(low), 512, 512, len(CELLS)))


if __name__ == "__main__":
    main()
