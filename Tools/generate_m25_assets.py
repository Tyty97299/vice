#!/usr/bin/env python3
"""Builds the original M25 sign and face atlases (High and Low).

Every cell is drawn procedurally with Pillow: one word or logo centred on a
flat background for the 4x4 sign atlas, and one clean face per archetype for
the 4x2 face atlas. No external images or brands are used. Writes the source
PNGs, manifest.json and provenance.json. Run from the repo root:
python3 Tools/generate_m25_assets.py
"""
import hashlib
import json
import os
import sys

try:
    from PIL import Image, ImageDraw, ImageFont
except Exception as exc:  # pragma: no cover
    print("Pillow is required to regenerate M25 source art:", exc)
    sys.exit(1)

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS = os.path.join(ROOT, "Vice", "M25Assets")
SOURCE = os.path.join(ASSETS, "source")
MANIFEST = os.path.join(ASSETS, "manifest.json")
PROVENANCE = os.path.join(ASSETS, "provenance.json")

SIGN_CELLS = [
    "lunaBoutique", "tideMart", "palmsHardware", "marisolGarage",
    "open", "marisolBeach", "marisol", "vice",
    "coral", "luna", "palms", "tide",
    "ocean", "deco", "solar", "aura",
]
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
    "Original M25 clean sign atlas (16 flat cells with one word or logo each) "
    "and face atlas (8 stylised faces for the Marisol pedestrians). No real "
    "brands, logos or characters."
)

SIGN_STYLE = [
    # (background, text, accent)
    ((42, 18, 36), (255, 214, 206), (232, 112, 132)),
    ((10, 62, 72), (238, 252, 250), (92, 214, 214)),
    ((18, 52, 34), (255, 236, 196), (226, 170, 74)),
    ((14, 24, 48), (246, 248, 255), (214, 58, 54)),
    ((26, 12, 24), (255, 112, 170), (255, 112, 170)),
    ((10, 74, 82), (255, 240, 204), (244, 190, 92)),
    ((28, 22, 54), (244, 236, 255), (156, 118, 246)),
    ((10, 34, 44), (120, 238, 246), (120, 238, 246)),
    ((58, 18, 28), (255, 224, 208), (246, 132, 104)),
    ((36, 20, 42), (255, 222, 236), (224, 132, 190)),
    ((16, 48, 30), (246, 236, 204), (206, 178, 88)),
    ((8, 44, 62), (226, 248, 255), (104, 196, 232)),
    ((10, 30, 58), (232, 246, 255), (92, 172, 240)),
    ((40, 26, 16), (255, 232, 190), (236, 164, 84)),
    ((52, 34, 8), (255, 244, 206), (250, 196, 72)),
    ((26, 14, 40), (236, 220, 255), (176, 132, 250)),
]

FACE_SKIN = [
    (205, 172, 148), (183, 150, 123), (225, 196, 174), (193, 157, 128),
    (157, 126, 105), (214, 183, 161), (190, 157, 133), (199, 165, 140),
]
FACE_HAIR = [
    (34, 28, 24), (48, 38, 30), (156, 112, 58), (26, 22, 22),
    (30, 30, 36), (176, 176, 182), (38, 34, 30), (32, 26, 24),
]


def find_font(size):
    candidates = [
        "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
        "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf",
        "/usr/share/fonts/truetype/freefont/FreeSansBold.ttf",
        "/System/Library/Fonts/Supplemental/Arial Bold.ttf",
        "/System/Library/Fonts/Supplemental/Arial.ttf",
        "/Library/Fonts/Arial Bold.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
    ]
    for path in candidates:
        if os.path.exists(path):
            try:
                return ImageFont.truetype(path, size)
            except Exception:
                continue
    try:
        return ImageFont.load_default(size=size)
    except Exception:
        return ImageFont.load_default()


def fit_text(draw, text, max_width, max_height, start_size):
    size = max(8, start_size)
    while size > 8:
        font = find_font(size)
        box = draw.textbbox((0, 0), text, font=font)
        w = box[2] - box[0]
        h = box[3] - box[1]
        if w <= max_width and h <= max_height:
            return font, box
        size -= 2
    font = find_font(8)
    return font, draw.textbbox((0, 0), text, font=font)


def draw_sign_cell(img, index, x0, y0, size):
    d = ImageDraw.Draw(img)
    bg, fg, accent = SIGN_STYLE[index % len(SIGN_STYLE)]
    x1, y1 = x0 + size, y0 + size
    d.rectangle([x0, y0, x1 - 1, y1 - 1], fill=bg)
    # Clean flat frame with a small inset; no pattern bleed across cells.
    inset = max(4, size // 18)
    d.rectangle([x0 + inset, y0 + inset, x1 - 1 - inset, y1 - 1 - inset], outline=accent, width=max(2, size // 64))
    text = SIGN_CELLS[index].replace("lunaBoutique", "LUNA BOUTIQUE") \
        .replace("tideMart", "TIDE MART").replace("palmsHardware", "PALMS HARDWARE") \
        .replace("marisolGarage", "MARISOL GARAGE").replace("open", "OPEN") \
        .replace("marisolBeach", "MARISOL BEACH").replace("marisol", "MARISOL") \
        .replace("vice", "VICE").replace("coral", "CORAL").replace("luna", "LUNA") \
        .replace("palms", "PALMS").replace("tide", "TIDE").replace("ocean", "OCEAN") \
        .replace("deco", "DECO").replace("solar", "SOLAR").replace("aura", "AURA")
    max_w = int(size * 0.80)
    max_h = int(size * 0.34)
    font, box = fit_text(d, text, max_w, max_h, int(size * 0.24))
    tw = box[2] - box[0]
    th = box[3] - box[1]
    tx = x0 + (size - tw) // 2 - box[0]
    ty = y0 + (size - th) // 2 - box[1]
    # Soft dark shadow for readability, then the clean text.
    d.text((tx + max(1, size // 160), ty + max(1, size // 160)), text, font=font, fill=(0, 0, 0))
    d.text((tx, ty), text, font=font, fill=fg)
    if index == 3:
        uy = y0 + int(size * 0.70)
        d.rectangle([x0 + int(size * 0.18), uy, x1 - int(size * 0.18), uy + max(2, size // 48)], fill=accent)
    if index == 4:
        # OPEN: small neon underline.
        uy = y0 + int(size * 0.66)
        d.rectangle([x0 + int(size * 0.30), uy, x1 - int(size * 0.30), uy + max(2, size // 56)], fill=accent)


def draw_face_cell(img, index, x0, y0, w, h):
    d = ImageDraw.Draw(img)
    skin = FACE_SKIN[index % len(FACE_SKIN)]
    hair = FACE_HAIR[index % len(FACE_HAIR)]
    d.rectangle([x0, y0, x0 + w - 1, y0 + h - 1], fill=skin)
    cx = x0 + w // 2
    cy = y0 + h // 2
    s = min(w, h)
    # Subtle cheek and jaw shading.
    d.ellipse([cx - int(s * 0.30), cy - int(s * 0.34), cx + int(s * 0.30), cy + int(s * 0.36)],
              fill=tuple(min(255, c + 10) for c in skin))
    # Hairline at the top of the cell (the hair mesh covers the crown).
    d.rectangle([x0, y0, x0 + w - 1, y0 + int(h * 0.10)], fill=hair)
    # Eyebrows.
    brow_y = cy - int(s * 0.10)
    brow_w = int(s * 0.085)
    brow_h = max(2, s // 42)
    for sign in (-1, 1):
        ex = cx + sign * int(s * 0.115)
        d.rectangle([ex - brow_w, brow_y - brow_h, ex + brow_w, brow_y + brow_h], fill=hair)
    # Eyes: sclera, iris, pupil, highlight.
    eye_y = cy - int(s * 0.035)
    eye_w = int(s * 0.070)
    eye_h = int(s * 0.032)
    for sign in (-1, 1):
        ex = cx + sign * int(s * 0.115)
        d.ellipse([ex - eye_w, eye_y - eye_h, ex + eye_w, eye_y + eye_h], fill=(246, 242, 236))
        d.ellipse([ex - eye_h, eye_y - eye_h, ex + eye_h, eye_y + eye_h], fill=(58, 42, 32))
        d.ellipse([ex - eye_h // 2, eye_y - eye_h // 2, ex + eye_h // 2, eye_y + eye_h // 2], fill=(12, 10, 10))
        d.ellipse([ex - eye_h // 2, eye_y - eye_h // 2, ex - eye_h // 6, eye_y - eye_h // 6], fill=(255, 255, 255))
        # Upper lid line.
        d.line([(ex - eye_w, eye_y - eye_h), (ex + eye_w, eye_y - eye_h)], fill=(44, 30, 24), width=max(1, s // 90))
    # Nose bridge and nostrils.
    nose_y = cy + int(s * 0.055)
    d.line([(cx, cy - int(s * 0.02)), (cx, nose_y)], fill=tuple(max(0, c - 26) for c in skin), width=max(2, s // 60))
    d.ellipse([cx - int(s * 0.045), nose_y - int(s * 0.012), cx + int(s * 0.045), nose_y + int(s * 0.030)],
              fill=tuple(max(0, c - 18) for c in skin))
    for sign in (-1, 1):
        nx = cx + sign * int(s * 0.024)
        d.ellipse([nx - max(1, s // 80), nose_y + int(s * 0.012), nx + max(1, s // 80), nose_y + int(s * 0.030)],
                  fill=(70, 42, 34))
    # Mouth: upper and lower lip.
    mouth_y = cy + int(s * 0.155)
    lip_w = int(s * 0.095)
    lip_h = int(s * 0.026)
    lip_color = (150, 74, 72) if index % 2 == 0 else (132, 62, 62)
    d.ellipse([cx - lip_w, mouth_y - lip_h, cx + lip_w, mouth_y + lip_h], fill=lip_color)
    d.line([(cx - lip_w, mouth_y), (cx + lip_w, mouth_y)], fill=(82, 38, 38), width=max(1, s // 80))
    # Chin shadow and optional stubble.
    if index in (1, 4, 6):
        d.arc([cx - int(s * 0.20), cy + int(s * 0.10), cx + int(s * 0.20), cy + int(s * 0.34)],
              20, 160, fill=tuple(max(0, c - 34) for c in skin), width=max(2, s // 70))
    # Ears at the sides of the face cell.
    for sign in (-1, 1):
        ex = cx + sign * int(s * 0.30)
        d.ellipse([ex - int(s * 0.035), cy - int(s * 0.04), ex + int(s * 0.035), cy + int(s * 0.09)],
                  fill=tuple(max(0, c - 12) for c in skin))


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

    sign_high = os.path.join(SOURCE, "M25SignAtlasHigh.png")
    sign_low = os.path.join(SOURCE, "M25SignAtlasLow.png")
    face_high = os.path.join(SOURCE, "M25FaceAtlasHigh.png")
    face_low = os.path.join(SOURCE, "M25FaceAtlasLow.png")

    def sign_draw(img, index, x0, y0, w, h):
        draw_sign_cell(img, index, x0, y0, w)

    def face_draw(img, index, x0, y0, w, h):
        draw_face_cell(img, index, x0, y0, w, h)

    sh = build_atlas(sign_high, 4, 4, 256, 256, sign_draw)
    sl = build_atlas(sign_low, 4, 4, 128, 128, sign_draw)
    fh = build_atlas(face_high, 4, 2, 256, 256, face_draw)
    fl = build_atlas(face_low, 4, 2, 128, 128, face_draw)

    for name, path, size, cells, kind in [
        ("M25SignAtlasHigh", sign_high, sh, SIGN_CELLS, "signAtlas"),
        ("M25SignAtlasLow", sign_low, sl, SIGN_CELLS, "signAtlas"),
        ("M25FaceAtlasHigh", face_high, fh, FACE_CELLS, "faceAtlas"),
        ("M25FaceAtlasLow", face_low, fl, FACE_CELLS, "faceAtlas"),
    ]:
        assets.append({
            "name": name,
            "file": "source/" + os.path.basename(path),
            "kind": kind,
            "width": size[0],
            "height": size[1],
            "columns": 4,
            "rows": 4 if kind == "signAtlas" else 2,
            "cells": cells,
            "sha256": sha256(path),
            "bytes": os.path.getsize(path),
        })

    manifest = {
        "milestone": "M25",
        "version": "1.15.0",
        "build": 27,
        "generator": "Tools/generate_m25_assets.py",
        "assets": assets,
        "signCells": SIGN_CELLS,
        "faceCells": FACE_CELLS,
    }
    with open(MANIFEST, "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2, sort_keys=True)
        f.write("\n")

    provenance = {
        "source": "Procedural Pillow drawing in Tools/generate_m25_assets.py",
        "prompt": PROMPT,
        "originalNames": ["Marisol", "Vice", "Luna Boutique", "Tide Mart", "Palms Hardware", "Marisol Garage"],
        "forbiddenBrands": FORBIDDEN,
        "containsForbiddenBrand": any(b.lower() in PROMPT.lower() for b in FORBIDDEN),
        "assets": [a["name"] for a in assets],
    }
    with open(PROVENANCE, "w", encoding="utf-8") as f:
        json.dump(provenance, f, indent=2, sort_keys=True)
        f.write("\n")

    print("M25 assets written:")
    for a in assets:
        print("  %s %dx%d %d bytes" % (a["name"], a["width"], a["height"], a["bytes"]))


if __name__ == "__main__":
    main()
