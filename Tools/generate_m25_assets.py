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
    (196, 152, 122), (174, 132, 104), (212, 172, 146), (182, 142, 114),
    (150, 112, 88), (200, 162, 134), (180, 140, 112), (188, 148, 120),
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
    # M25 round 2: soft, natural faces. Plain warm skin to the cell edges so
    # the head sides blend in, thin tapered brows, small muted eyes with no
    # goggle whites, a subtle nose and a closed muted-rose mouth. No hairline
    # bar (the hair mesh covers the crown).
    d = ImageDraw.Draw(img)
    skin = FACE_SKIN[index % len(FACE_SKIN)]
    hair = FACE_HAIR[index % len(FACE_HAIR)]
    d.rectangle([x0, y0, x0 + w - 1, y0 + h - 1], fill=skin)
    cx = x0 + w // 2
    cy = y0 + h // 2
    s = min(w, h)

    def shade(delta):
        return tuple(max(0, min(255, c + delta)) for c in skin)

    def brow_color():
        return tuple(max(0, min(255, int(hc * 0.60 + sc * 0.40))) for hc, sc in zip(hair, skin))

    # The head maps the front hemisphere across the middle half of the cell,
    # so features sit close to the centre line and read naturally on the face.
    # Large low-contrast cheek/jaw light, then a soft forehead shade.
    d.ellipse([cx - int(s * 0.20), cy - int(s * 0.22), cx + int(s * 0.20), cy + int(s * 0.22)], fill=shade(5))
    d.ellipse([cx - int(s * 0.15), cy + int(s * 0.08), cx + int(s * 0.15), cy + int(s * 0.24)], fill=shade(-5))
    # Brows: thin tapered arcs, softened with the skin tone.
    brow_y = cy - int(s * 0.100)
    for sign in (-1, 1):
        ex = cx + sign * int(s * 0.062)
        d.line([(ex - int(s * 0.036), brow_y + int(s * 0.006)),
                (ex, brow_y - int(s * 0.003)),
                (ex + int(s * 0.032), brow_y + int(s * 0.007))],
               fill=brow_color(), width=max(2, s // 92), joint="curve")
    # Eyes: small almond shapes, muted sclera, dark iris, tiny catchlight.
    eye_y = cy - int(s * 0.046)
    eye_w = int(s * 0.034)
    eye_h = int(s * 0.016)
    for sign in (-1, 1):
        ex = cx + sign * int(s * 0.062)
        d.ellipse([ex - eye_w, eye_y - eye_h, ex + eye_w, eye_y + eye_h], fill=(202, 186, 166))
        iris = max(3, int(s * 0.014))
        d.ellipse([ex - iris, eye_y - iris, ex + iris, eye_y + iris], fill=(72, 50, 36))
        pupil = max(2, iris // 2)
        d.ellipse([ex - pupil, eye_y - pupil, ex + pupil, eye_y + pupil], fill=(24, 18, 14))
        glint = max(1, iris // 4)
        d.ellipse([ex - glint, eye_y - iris + glint, ex + glint, eye_y - iris + glint * 3], fill=(232, 224, 212))
        # Thin skin-shadow upper lid, never a heavy dark bar.
        d.line([(ex - eye_w, eye_y - eye_h + 1), (ex, eye_y - eye_h - 2), (ex + eye_w, eye_y - eye_h + 1)],
               fill=shade(-55), width=max(1, s // 108), joint="curve")
    # Nose: soft side shade, rounded tip, tiny nostrils.
    nose_y = cy + int(s * 0.042)
    d.line([(cx - int(s * 0.010), cy - int(s * 0.012)), (cx - int(s * 0.012), nose_y)],
           fill=shade(-14), width=max(1, s // 118))
    d.ellipse([cx - int(s * 0.026), nose_y - int(s * 0.004), cx + int(s * 0.026), nose_y + int(s * 0.024)], fill=shade(-9))
    for sign in (-1, 1):
        nx = cx + sign * int(s * 0.012)
        d.ellipse([nx - max(1, s // 128), nose_y + int(s * 0.013), nx + max(1, s // 128), nose_y + int(s * 0.022)],
                  fill=shade(-46))
    # Mouth: closed muted-rose line with a faint lower-lip shade.
    mouth_y = cy + int(s * 0.128)
    lip_w = int(s * 0.042)
    lip_col = (154, 98, 92) if index % 2 == 0 else (140, 90, 86)
    d.line([(cx - lip_w, mouth_y), (cx, mouth_y + int(s * 0.007)), (cx + lip_w, mouth_y)],
           fill=lip_col, width=max(2, s // 78), joint="curve")
    d.line([(cx - int(lip_w * 0.68), mouth_y + int(s * 0.016)), (cx, mouth_y + int(s * 0.023)),
            (cx + int(lip_w * 0.68), mouth_y + int(s * 0.016))],
           fill=shade(-26), width=max(1, s // 124), joint="curve")
    # Faint jaw shade only for worker, athlete and officer.
    if index in (1, 4, 6):
        d.arc([cx - int(s * 0.13), cy + int(s * 0.07), cx + int(s * 0.13), cy + int(s * 0.25)],
              25, 155, fill=shade(-12), width=max(2, s // 86))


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
