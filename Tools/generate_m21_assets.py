#!/usr/bin/env python3
"""Builds the M21 original Marisol PNG art and PBR maps.

The AI source images live in _ai_raw/ (generated with the image tool, no real
brands, logos or characters). This script composes the final source PNGs,
derives normal/roughness/emissive maps and writes the manifest and provenance
ledger. It needs Pillow locally; CI only runs Tools/cook_m21_assets.py because
the source PNGs are committed.

Run from the repo root: python3 Tools/generate_m21_assets.py
"""
import hashlib
import json
import math
import os
import random
import sys

try:
    from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageOps
except Exception as exc:  # pragma: no cover
    print("Pillow is required to regenerate M21 source art:", exc)
    sys.exit(1)

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RAW = os.path.join(ROOT, "_ai_raw")
OUT = os.path.join(ROOT, "Vice", "M21Assets", "source")
DOCS = os.path.join(ROOT, "docs")
os.makedirs(OUT, exist_ok=True)
os.makedirs(DOCS, exist_ok=True)

GENERATOR = "Freebuff generate_image (original art) + Tools/generate_m21_assets.py (Pillow composition and PBR derivation)"
LICENSE = "Original work generated for Vice. No real brands, logos or copyrighted characters."

PROMPTS = {
    "storefront_day": "Wide 1980s Miami Beach storefront row at golden hour, original retro art deco architecture, pastel coral and teal facades, awnings, large shop windows, palm trees, warm low sun, long shadows, no readable text, no logos, no brands, no people.",
    "storefront_day2": "Wide 1980s Miami Beach storefront row in late afternoon, original art deco shops with pastel pink, mint and cream facades, striped awnings, large glass windows, palm trees, soft warm light, no readable text, no logos, no brands, no people.",
    "storefront_night": "Wide 1980s Miami Beach storefront row at night, original neon signs with abstract glowing shapes and no readable letters, pink and cyan neon glow, lit shop windows, wet sidewalk reflections, palm trees, deep blue night sky, no logos, no brands, no people.",
    "poster_art": "Retro 1980s Miami travel poster illustration, original beach city skyline with palm trees, orange sunset, turquoise ocean, pink sky, art deco hotels, screen-print texture, no text, no letters, no logos, no brands.",
    "wallpaper_sunset": "Vertical phone wallpaper, 1980s Miami synthwave sunset over the ocean, silhouetted palm trees, neon pink and orange sky, turquoise water reflections, distant art deco skyline, clean composition, no text, no logos, no brands.",
    "minimap_city": "Stylized top-down illustrated city map of an original coastal Miami-like city, turquoise ocean on one side, sandy beach, grid of streets, pastel city blocks, green parks, marina, no text, no labels, no logos, clean game minimap art.",
    "road_asphalt": "Seamless top-down worn asphalt road texture, dark grey aggregate, fine cracks, patched tar, faded oil stains, subtle tyre wear, realistic game PBR albedo texture, even lighting, no text, no markings.",
    "sidewalk_tiles": "Seamless top-down worn concrete sidewalk tile texture, square pale grey slabs, hairline cracks, chipped edges, gum stains, subtle dirt, realistic game PBR albedo texture, even lighting, no text.",
    "icon_sheet": "A 4x4 grid of 16 distinct neon outline icons on a dark navy background, evenly spaced and centered in each cell, simple bold symbols: cash bill, bank building, heart, shield, fist, pistol, shotgun, folded map, mission star, coin stack, crossed guns, jacket, graphics sliders, speaker, gear, phone. Glowing cyan and pink neon lines, no text, no letters, no logos, flat game UI icon sheet.",
    "billboard_art": "Wide retro 1980s Miami beach billboard illustration, original art deco hotel and palm trees at sunset, turquoise ocean, pink and orange sky, bold screen-print style, no text, no letters, no logos, no brands.",
    "poster_boxing": "Retro 1980s boxing night poster illustration, original boxer silhouette in ring under bright spotlights, red and gold palette, gritty screen-print texture, no text, no letters, no logos, no brands.",
    "poster_carshow": "Retro 1980s Miami car show poster illustration, original low sports car silhouette with neon underglow, palm trees, pink and cyan sunset, screen-print texture, no text, no letters, no logos, no brands.",
    "car_paint_flake": "Seamless metallic car paint flake texture, fine silver and cyan sparkles on deep midnight blue, subtle micro glitter, top-down even lighting, realistic PBR normal and roughness source, no text, no logos.",
}


def raw(name):
    path = os.path.join(RAW, name + ".jpg")
    if not os.path.exists(path):
        raise FileNotFoundError(path)
    return Image.open(path).convert("RGB")


def cover(img, w, h):
    return ImageOps.fit(img, (w, h), method=Image.Resampling.LANCZOS, centering=(0.5, 0.5))


def font(size):
    return ImageFont.load_default(size=max(8, int(size)))


def fit_font(draw, text, max_w, max_h, start=96, min_size=14):
    size = start
    while size > min_size:
        f = font(size)
        box = draw.textbbox((0, 0), text, font=f)
        if box[2] - box[0] <= max_w and box[3] - box[1] <= max_h:
            return f
        size -= 2
    return font(min_size)


def text_center(draw, box, text, fill, stroke=0, stroke_fill=(0, 0, 0), start=96, shadow=True):
    x0, y0, x1, y1 = box
    f = fit_font(draw, text, x1 - x0, y1 - y0, start=start)
    b = draw.textbbox((0, 0), text, font=f, stroke_width=stroke)
    tw, th = b[2] - b[0], b[3] - b[1]
    x = x0 + (x1 - x0 - tw) / 2 - b[0]
    y = y0 + (y1 - y0 - th) / 2 - b[1]
    if shadow:
        draw.text((x + 3, y + 4), text, font=f, fill=(0, 0, 0, 190), stroke_width=stroke, stroke_fill=(0, 0, 0, 190))
    draw.text((x, y), text, font=f, fill=fill, stroke_width=stroke, stroke_fill=stroke_fill)


def gradient_overlay(img, top=(0, 0, 0, 0), bottom=(0, 0, 0, 170)):
    w, h = img.size
    grad = Image.new("RGBA", (1, h))
    for y in range(h):
        t = y / max(1, h - 1)
        grad.putpixel((0, y), tuple(int(top[i] * (1 - t) + bottom[i] * t) for i in range(4)))
    grad = grad.resize((w, h))
    base = img.convert("RGBA")
    base.alpha_composite(grad)
    return base


def add_grime(img, seed=1, strength=0.10):
    rnd = random.Random(seed)
    w, h = img.size
    noise = Image.new("L", (w // 4, h // 4))
    px = noise.load()
    for y in range(h // 4):
        for x in range(w // 4):
            px[x, y] = rnd.randint(0, 255)
    noise = noise.resize((w, h), Image.Resampling.BILINEAR).filter(ImageFilter.GaussianBlur(2))
    dark = Image.new("RGBA", (w, h), (20, 16, 14, 0))
    dark.putalpha(noise.point(lambda v: int(max(0, v - 150) * strength * 1.6)))
    base = img.convert("RGBA")
    base.alpha_composite(dark)
    return base


def storefront_cell(source, w, h, title, subtitle, tint, seed):
    base = cover(raw(source), w, h).convert("RGBA")
    overlay = Image.new("RGBA", (w, h), tint + (70,))
    base.alpha_composite(overlay)
    base = gradient_overlay(base, (0, 0, 0, 0), (8, 6, 12, 185))
    draw = ImageDraw.Draw(base)
    # Sign board across the top third.
    draw.rounded_rectangle((w * 0.06, h * 0.08, w * 0.94, h * 0.42), radius=14,
                           fill=(10, 12, 22, 205), outline=(255, 255, 255, 150), width=4)
    text_center(draw, (w * 0.09, h * 0.10, w * 0.91, h * 0.40), title, (255, 246, 224, 255), stroke=2, start=86)
    if subtitle:
        text_center(draw, (w * 0.10, h * 0.72, w * 0.90, h * 0.92), subtitle, (255, 220, 150, 255), stroke=1, start=44)
    return add_grime(base, seed=seed, strength=0.12).convert("RGB")


def sign_cell(w, h, title, subtitle, bg, fg, border, seed, arrow=None):
    base = Image.new("RGBA", (w, h), bg + (255,))
    draw = ImageDraw.Draw(base)
    draw.rounded_rectangle((10, 10, w - 10, h - 10), radius=18, outline=border + (255,), width=8)
    draw.rounded_rectangle((22, 22, w - 22, h - 22), radius=12, outline=border + (120,), width=2)
    if arrow:
        # Simple white arrow for road marking cells.
        cx, cy = w * 0.5, h * 0.44
        draw.polygon([(cx, cy - 70), (cx + 62, cy + 8), (cx + 24, cy + 8), (cx + 24, cy + 74),
                      (cx - 24, cy + 74), (cx - 24, cy + 8), (cx - 62, cy + 8)], fill=(245, 240, 225, 235))
        text_center(draw, (40, h * 0.72, w - 40, h * 0.94), title, fg + (255,), stroke=1, start=52)
    else:
        text_center(draw, (36, 30, w - 36, h * 0.66), title, fg + (255,), stroke=2, start=92)
        if subtitle:
            text_center(draw, (36, h * 0.62, w - 36, h * 0.88), subtitle, fg + (235,), stroke=1, start=44)
    return add_grime(base, seed=seed, strength=0.10).convert("RGB")


def plate_image(w, h, text, seed):
    base = Image.new("RGBA", (w, h), (245, 240, 226, 255))
    draw = ImageDraw.Draw(base)
    # Sunset bands.
    for y in range(h):
        t = y / max(1, h - 1)
        col = (int(250 - 30 * t), int(196 - 70 * t), int(120 + 40 * t), 255)
        draw.line((0, y, w, y), fill=col)
    # Palm silhouette on the left.
    draw.rectangle((w * 0.10, h * 0.42, w * 0.13, h * 0.88), fill=(18, 24, 38, 255))
    for ang in range(-70, 71, 28):
        rad = math.radians(ang)
        x1 = w * 0.115 + math.cos(rad) * w * 0.12
        y1 = h * 0.40 + math.sin(rad) * h * 0.16
        draw.line((w * 0.115, h * 0.40, x1, y1), fill=(18, 24, 38, 255), width=7)
    draw.rounded_rectangle((8, 8, w - 8, h - 8), radius=18, outline=(18, 24, 38, 255), width=8)
    draw.rounded_rectangle((18, 18, w - 18, h - 18), radius=12, outline=(255, 255, 255, 170), width=2)
    text_center(draw, (w * 0.26, h * 0.16, w * 0.94, h * 0.64), text, (16, 22, 36, 255), stroke=0, start=110, shadow=False)
    text_center(draw, (w * 0.26, h * 0.62, w * 0.94, h * 0.86), "MARISOL", (16, 22, 36, 255), stroke=0, start=46, shadow=False)
    return add_grime(base, seed=seed, strength=0.08).convert("RGB")


def vending_cell(w, h, title, seed):
    base = cover(raw("storefront_night"), w, h).convert("RGBA")
    base.alpha_composite(Image.new("RGBA", (w, h), (10, 18, 30, 120)))
    draw = ImageDraw.Draw(base)
    draw.rounded_rectangle((w * 0.08, h * 0.06, w * 0.92, h * 0.94), radius=18, fill=(14, 22, 36, 225), outline=(255, 190, 90, 230), width=6)
    # Drink cans.
    colors = [(240, 70, 90), (70, 210, 220), (250, 190, 70), (120, 230, 140), (240, 90, 190), (90, 140, 250)]
    for i, c in enumerate(colors):
        x = w * 0.16 + i * w * 0.115
        draw.rounded_rectangle((x, h * 0.22, x + w * 0.075, h * 0.56), radius=8, fill=c + (255,), outline=(255, 255, 255, 180), width=2)
        draw.rectangle((x + 5, h * 0.28, x + w * 0.075 - 5, h * 0.34), fill=(255, 255, 255, 190))
    text_center(draw, (w * 0.12, h * 0.62, w * 0.88, h * 0.88), title, (255, 236, 190, 255), stroke=2, start=86)
    return add_grime(base, seed=seed, strength=0.10).convert("RGB")


def atm_cell(w, h, seed):
    base = Image.new("RGBA", (w, h), (18, 26, 38, 255))
    draw = ImageDraw.Draw(base)
    draw.rounded_rectangle((w * 0.08, h * 0.05, w * 0.92, h * 0.95), radius=18, fill=(26, 38, 54, 255), outline=(120, 220, 235, 220), width=6)
    draw.rounded_rectangle((w * 0.16, h * 0.14, w * 0.84, h * 0.46), radius=10, fill=(8, 40, 54, 255), outline=(120, 220, 235, 180), width=3)
    text_center(draw, (w * 0.18, h * 0.16, w * 0.82, h * 0.44), "MARISOL BANK", (140, 245, 255, 255), stroke=1, start=64)
    draw.rounded_rectangle((w * 0.18, h * 0.54, w * 0.82, h * 0.60), radius=6, fill=(8, 12, 18, 255), outline=(200, 210, 220, 150), width=2)
    for i in range(3):
        for j in range(4):
            x = w * 0.22 + j * w * 0.15
            y = h * 0.66 + i * h * 0.085
            draw.rounded_rectangle((x, y, x + w * 0.11, y + h * 0.06), radius=5, fill=(70, 86, 104, 255), outline=(180, 200, 215, 140), width=2)
    text_center(draw, (w * 0.20, h * 0.90, w * 0.80, h * 0.98), "CASH MACHINE", (255, 220, 150, 255), stroke=0, start=34)
    return add_grime(base, seed=seed, strength=0.10).convert("RGB")


def make_atlas():
    W = H = 2048
    cw, ch = 512, 256
    atlas = Image.new("RGB", (W, H), (8, 10, 18))
    cells = []
    cells.append(storefront_cell("storefront_day", cw, ch, "LUNA BOUTIQUE", "FASHION · MARISOL", (255, 80, 140), 11))
    cells.append(storefront_cell("storefront_day2", cw, ch, "TIDE MART", "OPEN 24 HOURS", (40, 200, 190), 12))
    cells.append(storefront_cell("storefront_day", cw, ch, "PALMS HARDWARE", "TOOLS · PAINT · KEYS", (255, 150, 60), 13))
    cells.append(storefront_cell("storefront_day2", cw, ch, "MARISOL GARAGE", "REPAIR · TOWING", (90, 110, 140), 14))
    cells.append(storefront_cell("storefront_night", cw, ch, "CORAL HOTEL", "VACANCY · OCEAN VIEW", (255, 90, 90), 15))
    cells.append(storefront_cell("poster_art", cw, ch, "VICE BEACH", "MARISOL ISLAND", (255, 110, 70), 16))
    cells.append(storefront_cell("billboard_art", cw, ch, "VISIT MARISOL", "THE COAST IS CALLING", (255, 80, 150), 17))
    cells.append(storefront_cell("storefront_night", cw, ch, "VICE FM 98.5", "ALL NIGHT · ALL NEON", (60, 220, 255), 18))
    cells.append(storefront_cell("poster_carshow", cw, ch, "LIVE ON THE STRIP", "CAR SHOW · SATURDAY", (255, 170, 60), 19))
    cells.append(storefront_cell("poster_art", cw, ch, "BEACH CLEANUP DAY", "KEEP MARISOL CLEAN", (60, 210, 190), 20))
    cells.append(sign_cell(cw, ch, "OCEAN DR", "1100 BLOCK", (18, 92, 78), (245, 250, 245), (235, 245, 235), 21))
    cells.append(sign_cell(cw, ch, "PALM AVE", "400 BLOCK", (20, 74, 120), (245, 250, 245), (235, 245, 235), 22))
    road = cover(raw("road_asphalt"), cw, ch).convert("RGBA")
    road.alpha_composite(Image.new("RGBA", (cw, ch), (10, 10, 12, 70)))
    arrow = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    ad = ImageDraw.Draw(arrow)
    cx, cy = cw * 0.5, ch * 0.5
    ad.polygon([(cx, cy - 92), (cx + 76, cy - 4), (cx + 28, cy - 4), (cx + 28, cy + 92),
                (cx - 28, cy + 92), (cx - 28, cy - 4), (cx - 76, cy - 4)], fill=(240, 235, 220, 225))
    road.alpha_composite(arrow)
    cells.append(add_grime(road, seed=23, strength=0.16).convert("RGB"))
    bus = cover(raw("road_asphalt"), cw, ch).convert("RGBA")
    bus.alpha_composite(Image.new("RGBA", (cw, ch), (10, 10, 12, 80)))
    bd = ImageDraw.Draw(bus)
    bd.rectangle((0, ch * 0.16, cw, ch * 0.24), fill=(240, 190, 50, 220))
    bd.rectangle((0, ch * 0.76, cw, ch * 0.84), fill=(240, 190, 50, 220))
    text_center(bd, (40, ch * 0.26, cw - 40, ch * 0.74), "BUS LANE", (245, 235, 205, 235), stroke=2, start=96)
    cells.append(add_grime(bus, seed=24, strength=0.16).convert("RGB"))
    stop = cover(raw("road_asphalt"), cw, ch).convert("RGBA")
    stop.alpha_composite(Image.new("RGBA", (cw, ch), (10, 10, 12, 80)))
    sd = ImageDraw.Draw(stop)
    sd.rectangle((0, ch * 0.62, cw, ch * 0.74), fill=(240, 235, 220, 225))
    text_center(sd, (40, ch * 0.10, cw - 40, ch * 0.58), "STOP LINE", (245, 235, 205, 235), stroke=2, start=92)
    cells.append(add_grime(stop, seed=25, strength=0.16).convert("RGB"))
    cross = cover(raw("road_asphalt"), cw, ch).convert("RGBA")
    cross.alpha_composite(Image.new("RGBA", (cw, ch), (10, 10, 12, 80)))
    cd = ImageDraw.Draw(cross)
    for i in range(7):
        x = 26 + i * 70
        cd.polygon([(x, ch * 0.12), (x + 42, ch * 0.12), (x + 62, ch * 0.88), (x + 20, ch * 0.88)], fill=(240, 235, 220, 220))
    cells.append(add_grime(cross, seed=26, strength=0.18).convert("RGB"))
    cells.append(plate_image(cw, ch, "VICE 01", 27))
    cells.append(plate_image(cw, ch, "VICE 02", 28))
    cells.append(vending_cell(cw, ch, "COLD DRINKS", 29))
    cells.append(atm_cell(cw, ch, 30))
    cells.append(storefront_cell("storefront_day", cw, ch, "CAFE CORAL", "COFFEE · CUBAN TOAST", (255, 170, 90), 31))
    cells.append(sign_cell(cw, ch, "TAXI 24H", "MARISOL CAB CO.", (245, 190, 40), (20, 20, 24), (20, 20, 24), 32))
    cells.append(sign_cell(cw, ch, "PARKING", "PUBLIC GARAGE", (24, 70, 150), (245, 250, 255), (235, 245, 255), 33))
    cells.append(sign_cell(cw, ch, "VALET", "DROP OFF HERE", (150, 28, 42), (255, 240, 220), (255, 220, 180), 34))
    for i, cell in enumerate(cells):
        col, row = i % 4, i // 4
        atlas.paste(cell, (col * cw, row * ch))
    atlas.save(os.path.join(OUT, "M21WorldAtlasHigh.png"), optimize=True)
    atlas.resize((1024, 1024), Image.Resampling.LANCZOS).save(os.path.join(OUT, "M21WorldAtlasMedium.png"), optimize=True)
    atlas.resize((512, 512), Image.Resampling.LANCZOS).save(os.path.join(OUT, "M21WorldAtlasLow.png"), optimize=True)
    return atlas


def derive_normal_rough(img, strength=2.0, rough_base=0.65, rough_var=0.22):
    w, h = img.size
    rgb = img.convert("RGB")
    lum_img = rgb.convert("L")
    lum = list(lum_img.getdata())
    out = bytearray(w * h * 4)
    for y in range(h):
        ym = (y - 1) % h
        yp = (y + 1) % h
        row = y * w
        for x in range(w):
            xm = (x - 1) % w
            xp = (x + 1) % w
            l = lum[row + x]
            gx = (lum[row + xp] - lum[row + xm]) / 255.0
            gy = (lum[yp * w + x] - lum[ym * w + x]) / 255.0
            nx = -gx * strength
            ny = -gy * strength
            nz = 1.0
            inv = 1.0 / math.sqrt(nx * nx + ny * ny + nz * nz)
            nx *= inv; ny *= inv; nz *= inv
            # Local contrast from the gradient magnitude drives roughness and wear.
            edge = min(1.0, math.sqrt(gx * gx + gy * gy) * 3.0)
            rough = rough_base + rough_var * (0.5 - l / 255.0) + 0.18 * edge
            rough = min(0.98, max(0.04, rough))
            wear = min(1.0, max(0.0, 0.25 + 0.55 * edge + 0.35 * (1.0 - l / 255.0)))
            i = (row + x) * 4
            out[i] = int((nx * 0.5 + 0.5) * 255.0)
            out[i + 1] = int((ny * 0.5 + 0.5) * 255.0)
            out[i + 2] = int(rough * 255.0)
            out[i + 3] = int(wear * 255.0)
    return Image.frombytes("RGBA", (w, h), bytes(out))


def derive_emissive(atlas):
    w, h = atlas.size
    rgb = atlas.convert("RGB")
    src = list(rgb.getdata())
    out = bytearray(w * h * 4)
    for idx, (r, g, b) in enumerate(src):
        mx = max(r, g, b) / 255.0
        mn = min(r, g, b) / 255.0
        sat = 0.0 if mx <= 0.001 else (mx - mn) / mx
        glow = max(0.0, (mx - 0.52) * 2.1) * (0.35 + 0.65 * sat)
        i = idx * 4
        out[i] = min(255, int(r * glow))
        out[i + 1] = min(255, int(g * glow))
        out[i + 2] = min(255, int(b * glow))
        out[i + 3] = 255
    return Image.frombytes("RGBA", (w, h), bytes(out))


def make_pbr(atlas):
    nr = derive_normal_rough(atlas, strength=2.2, rough_base=0.58, rough_var=0.20)
    nr.resize((1024, 1024), Image.Resampling.LANCZOS).save(os.path.join(OUT, "M21AtlasNormalRough.png"), optimize=True)
    nr.resize((512, 512), Image.Resampling.LANCZOS).save(os.path.join(OUT, "M21AtlasNormalRoughLow.png"), optimize=True)
    em = derive_emissive(atlas)
    em.resize((1024, 1024), Image.Resampling.LANCZOS).save(os.path.join(OUT, "M21AtlasEmissive.png"), optimize=True)
    em.resize((512, 512), Image.Resampling.LANCZOS).save(os.path.join(OUT, "M21AtlasEmissiveLow.png"), optimize=True)

    road = cover(raw("road_asphalt"), 1024, 1024)
    road.save(os.path.join(OUT, "M21RoadAlbedo.png"), optimize=True)
    road.resize((512, 512), Image.Resampling.LANCZOS).save(os.path.join(OUT, "M21RoadAlbedoLow.png"), optimize=True)
    road_nr = derive_normal_rough(road, strength=2.8, rough_base=0.72, rough_var=0.24)
    road_nr.save(os.path.join(OUT, "M21RoadNormalRough.png"), optimize=True)
    road_nr.resize((512, 512), Image.Resampling.LANCZOS).save(os.path.join(OUT, "M21RoadNormalRoughLow.png"), optimize=True)

    walk = cover(raw("sidewalk_tiles"), 1024, 1024)
    walk.save(os.path.join(OUT, "M21SidewalkAlbedo.png"), optimize=True)
    walk.resize((512, 512), Image.Resampling.LANCZOS).save(os.path.join(OUT, "M21SidewalkAlbedoLow.png"), optimize=True)
    walk_nr = derive_normal_rough(walk, strength=2.2, rough_base=0.68, rough_var=0.20)
    walk_nr.save(os.path.join(OUT, "M21SidewalkNormalRough.png"), optimize=True)
    walk_nr.resize((512, 512), Image.Resampling.LANCZOS).save(os.path.join(OUT, "M21SidewalkNormalRoughLow.png"), optimize=True)

    flake = cover(raw("car_paint_flake"), 512, 512)
    flake_nr = derive_normal_rough(flake, strength=4.5, rough_base=0.14, rough_var=0.12)
    flake_nr.save(os.path.join(OUT, "M21CarPaintNormalRough.png"), optimize=True)


def make_icons():
    sheet = raw("icon_sheet").resize((1024, 1024), Image.Resampling.LANCZOS)
    cell = 256
    mapping = [
        ("M21IconCash", 0, 0), ("M21IconBank", 1, 0), ("M21IconHealth", 2, 0), ("M21IconArmor", 3, 0),
        ("M21IconWeaponFists", 1, 1), ("M21IconWeaponPistol", 3, 1), ("M21IconWeaponShotgun", 2, 2),
        ("M21IconPhoneMap", 2, 1), ("M21IconPhoneMissions", 0, 2), ("M21IconPhoneMoney", 1, 2),
        ("M21IconPhoneWeapons", 2, 2), ("M21IconPhoneOutfits", 3, 2), ("M21IconPhoneGraphics", 1, 3),
        ("M21IconPhoneSettings", 0, 3),
    ]
    for name, col, row in mapping:
        crop = sheet.crop((col * cell, row * cell, (col + 1) * cell, (row + 1) * cell))
        crop.save(os.path.join(OUT, name + ".png"), optimize=True)
    # PhoneAudio: original neon speaker drawn in the same style.
    img = Image.new("RGB", (256, 256), (12, 16, 30))
    d = ImageDraw.Draw(img)
    for width, color in [(16, (255, 60, 170)), (8, (255, 120, 220)), (3, (255, 230, 250))]:
        d.polygon([(58, 104), (96, 104), (136, 70), (136, 186), (96, 152), (58, 152)], outline=color, width=width)
        d.arc((128, 84, 206, 172), -55, 55, fill=color, width=width)
        d.arc((146, 62, 236, 194), -55, 55, fill=color, width=width)
    img.save(os.path.join(OUT, "M21IconPhoneAudio.png"), optimize=True)


def make_posters_wallpapers():
    # Phone wallpaper 1179x2556.
    wall = cover(raw("wallpaper_sunset"), 1179, 2556)
    wall.save(os.path.join(OUT, "M21WallpaperSunset.png"), optimize=True)
    # Minimap art 1024x1024.
    cover(raw("minimap_city"), 1024, 1024).save(os.path.join(OUT, "M21MinimapCity.png"), optimize=True)
    # Standalone licence plates for UI and close-up props.
    plate_image(512, 256, "VICE 01", 41).save(os.path.join(OUT, "M21Plate01.png"), optimize=True)
    plate_image(512, 256, "VICE 02", 42).save(os.path.join(OUT, "M21Plate02.png"), optimize=True)

    def poster(src, name, title, subtitle, tint):
        img = cover(raw(src), 512, 683).convert("RGBA")
        img.alpha_composite(Image.new("RGBA", img.size, tint + (45,)))
        img = gradient_overlay(img, (0, 0, 0, 0), (8, 6, 12, 210))
        d = ImageDraw.Draw(img)
        d.rounded_rectangle((22, 22, 490, 660), radius=16, outline=(255, 240, 215, 190), width=5)
        text_center(d, (40, 420, 472, 560), title, (255, 244, 220, 255), stroke=2, start=78)
        text_center(d, (40, 560, 472, 640), subtitle, (255, 214, 150, 255), stroke=1, start=38)
        add_grime(img, seed=len(name), strength=0.12).convert("RGB").save(os.path.join(OUT, name + ".png"), optimize=True)

    poster("poster_boxing", "M21PosterBoxing", "BOXING NIGHT", "MARISOL ARENA · FRIDAY", (200, 40, 40))
    poster("poster_carshow", "M21PosterCarShow", "CAR SHOW", "OCEAN DR · SATURDAY", (40, 140, 190))
    poster("poster_art", "M21PosterBeachCleanup", "BEACH CLEANUP", "KEEP MARISOL CLEAN", (30, 160, 150))

    def billboard(src, name, title, subtitle, tint):
        img = cover(raw(src), 1024, 512).convert("RGBA")
        img.alpha_composite(Image.new("RGBA", img.size, tint + (40,)))
        img = gradient_overlay(img, (0, 0, 0, 0), (8, 6, 12, 190))
        d = ImageDraw.Draw(img)
        d.rounded_rectangle((24, 24, 1000, 488), radius=18, outline=(255, 240, 215, 190), width=6)
        text_center(d, (50, 250, 974, 390), title, (255, 246, 224, 255), stroke=2, start=120)
        text_center(d, (50, 390, 974, 470), subtitle, (255, 214, 150, 255), stroke=1, start=48)
        add_grime(img, seed=len(name), strength=0.10).convert("RGB").save(os.path.join(OUT, name + ".png"), optimize=True)

    billboard("billboard_art", "M21BillboardVisitMarisol", "VISIT MARISOL", "THE COAST IS CALLING", (255, 80, 150))
    billboard("storefront_night", "M21BillboardViceFM", "VICE FM 98.5", "ALL NIGHT · ALL NEON", (60, 220, 255))
    billboard("storefront_day", "M21BillboardColdDrinks", "COLD DRINKS", "ICE COLD · MARISOL MADE", (255, 150, 60))

    def storefront(src, name, title, subtitle, tint):
        img = cover(raw(src), 1024, 512).convert("RGBA")
        img.alpha_composite(Image.new("RGBA", img.size, tint + (55,)))
        img = gradient_overlay(img, (0, 0, 0, 0), (8, 6, 12, 190))
        d = ImageDraw.Draw(img)
        d.rounded_rectangle((30, 30, 994, 482), radius=16, fill=(8, 10, 20, 120), outline=(255, 240, 215, 180), width=5)
        text_center(d, (60, 70, 964, 250), title, (255, 246, 224, 255), stroke=2, start=120)
        text_center(d, (60, 360, 964, 450), subtitle, (255, 214, 150, 255), stroke=1, start=48)
        add_grime(img, seed=len(name), strength=0.10).convert("RGB").save(os.path.join(OUT, name + ".png"), optimize=True)

    storefront("storefront_day", "M21StorefrontLuna", "LUNA BOUTIQUE", "FASHION · MARISOL", (255, 80, 140))
    storefront("storefront_day2", "M21StorefrontTideMart", "TIDE MART", "OPEN 24 HOURS", (40, 200, 190))
    storefront("storefront_day", "M21StorefrontPalmsHardware", "PALMS HARDWARE", "TOOLS · PAINT · KEYS", (255, 150, 60))
    storefront("storefront_day2", "M21StorefrontMarisolGarage", "MARISOL GARAGE", "REPAIR · TOWING", (90, 110, 140))


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def build_manifest():
    records = []
    specs = [
        ("M21WorldAtlasHigh", "worldAtlas", True, "M21WorldAtlasHigh.png", ["M21AtlasNormalRough", "M21AtlasEmissive"], "M15WorldAtlasHigh"),
        ("M21WorldAtlasMedium", "worldAtlas", True, "M21WorldAtlasMedium.png", ["M21AtlasNormalRough", "M21AtlasEmissive"], "M15WorldAtlasMedium"),
        ("M21WorldAtlasLow", "worldAtlas", True, "M21WorldAtlasLow.png", ["M21AtlasNormalRoughLow", "M21AtlasEmissiveLow"], "M15WorldAtlasLow"),
        ("M21AtlasNormalRough", "atlasNormalRough", False, "M21AtlasNormalRough.png", [], "M21WorldAtlasHigh"),
        ("M21AtlasNormalRoughLow", "atlasNormalRough", False, "M21AtlasNormalRoughLow.png", [], "M21WorldAtlasLow"),
        ("M21AtlasEmissive", "atlasEmissive", True, "M21AtlasEmissive.png", [], "M21WorldAtlasHigh"),
        ("M21AtlasEmissiveLow", "atlasEmissive", True, "M21AtlasEmissiveLow.png", [], "M21WorldAtlasLow"),
        ("M21RoadAlbedo", "roadAlbedo", True, "M21RoadAlbedo.png", ["M21RoadNormalRough"], "road_asphalt"),
        ("M21RoadAlbedoLow", "roadAlbedo", True, "M21RoadAlbedoLow.png", ["M21RoadNormalRoughLow"], "road_asphalt"),
        ("M21RoadNormalRough", "roadNormalRough", False, "M21RoadNormalRough.png", [], "M21RoadAlbedo"),
        ("M21RoadNormalRoughLow", "roadNormalRough", False, "M21RoadNormalRoughLow.png", [], "M21RoadAlbedoLow"),
        ("M21SidewalkAlbedo", "sidewalkAlbedo", True, "M21SidewalkAlbedo.png", ["M21SidewalkNormalRough"], "sidewalk_tiles"),
        ("M21SidewalkAlbedoLow", "sidewalkAlbedo", True, "M21SidewalkAlbedoLow.png", ["M21SidewalkNormalRoughLow"], "sidewalk_tiles"),
        ("M21SidewalkNormalRough", "sidewalkNormalRough", False, "M21SidewalkNormalRough.png", [], "M21SidewalkAlbedo"),
        ("M21SidewalkNormalRoughLow", "sidewalkNormalRough", False, "M21SidewalkNormalRoughLow.png", [], "M21SidewalkAlbedoLow"),
        ("M21CarPaintNormalRough", "carPaintNormalRough", False, "M21CarPaintNormalRough.png", [], "car_paint_flake"),
        ("M21WallpaperSunset", "wallpaper", True, "M21WallpaperSunset.png", [], "wallpaper_sunset"),
        ("M21MinimapCity", "minimap", True, "M21MinimapCity.png", [], "minimap_city"),
        ("M21PosterBoxing", "poster", True, "M21PosterBoxing.png", [], "poster_boxing"),
        ("M21PosterCarShow", "poster", True, "M21PosterCarShow.png", [], "poster_carshow"),
        ("M21PosterBeachCleanup", "poster", True, "M21PosterBeachCleanup.png", [], "poster_art"),
        ("M21BillboardVisitMarisol", "billboard", True, "M21BillboardVisitMarisol.png", [], "billboard_art"),
        ("M21BillboardViceFM", "billboard", True, "M21BillboardViceFM.png", [], "storefront_night"),
        ("M21BillboardColdDrinks", "billboard", True, "M21BillboardColdDrinks.png", [], "storefront_day"),
        ("M21StorefrontLuna", "storefront", True, "M21StorefrontLuna.png", [], "storefront_day"),
        ("M21StorefrontTideMart", "storefront", True, "M21StorefrontTideMart.png", [], "storefront_day2"),
        ("M21StorefrontPalmsHardware", "storefront", True, "M21StorefrontPalmsHardware.png", [], "storefront_day"),
        ("M21StorefrontMarisolGarage", "storefront", True, "M21StorefrontMarisolGarage.png", [], "storefront_day2"),
        ("M21Plate01", "plate", True, "M21Plate01.png", [], "plate_art"),
        ("M21Plate02", "plate", True, "M21Plate02.png", [], "plate_art"),
    ]
    icon_names = [
        "M21IconCash", "M21IconBank", "M21IconHealth", "M21IconArmor",
        "M21IconWeaponFists", "M21IconWeaponPistol", "M21IconWeaponShotgun",
        "M21IconPhoneMap", "M21IconPhoneMissions", "M21IconPhoneMoney",
        "M21IconPhoneWeapons", "M21IconPhoneOutfits", "M21IconPhoneGraphics",
        "M21IconPhoneAudio", "M21IconPhoneSettings",
    ]
    for name in icon_names:
        specs.append((name, "icon", True, name + ".png", [], "icon_sheet"))
    for name, kind, srgb, file, pbr, source in specs:
        path = os.path.join(OUT, file)
        with Image.open(path) as im:
            w, h = im.size
        records.append({
            "name": name,
            "kind": kind,
            "file": "source/" + file,
            "width": w,
            "height": h,
            "srgb": srgb,
            "mipmaps": True,
            "sourceFormat": "png",
            "gpuFormat": "astc4x4" if kind not in ("wallpaper", "minimap", "poster", "billboard", "storefront", "icon", "plate") else "rgba8",
            "pbrMaps": pbr,
            "originalName": "Marisol",
            "sourceArt": source,
            "prompt": PROMPTS.get(source, "Original composition built from Marisol source art."),
            "generator": GENERATOR,
            "license": LICENSE,
            "sha256": sha256(path),
        })
    manifest = {
        "version": "1.11.0",
        "build": 23,
        "phase": "M21",
        "originalNames": ["Marisol", "Luna Boutique", "Tide Mart", "Palms Hardware", "Marisol Garage", "Coral Hotel", "Vice Beach", "Vice FM 98.5", "Cafe Coral", "Ocean Dr", "Palm Ave"],
        "forbiddenBrands": ["Nike", "Adidas", "Coca-Cola", "Pepsi", "McDonald's", "Starbucks", "Ferrari", "Lamborghini", "Porsche", "BMW", "Mercedes", "Apple", "Samsung", "Sony", "Netflix", "Disney", "Miami Vice"],
        "generator": GENERATOR,
        "license": LICENSE,
        "assets": records,
    }
    with open(os.path.join(ROOT, "Vice", "M21Assets", "manifest.json"), "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)
        f.write("\n")
    lines = [
        "# M21 Asset Provenance",
        "",
        "All M21 art is original work made for Vice. It uses invented Marisol names only.",
        "No real logos, brands, characters or copyrighted art are used.",
        "",
        "Generator: " + GENERATOR,
        "",
        "| Asset | Kind | Size | sRGB | Source art | SHA-256 (first 16) |",
        "| --- | --- | --- | --- | --- | --- |",
    ]
    for r in records:
        lines.append(f"| `{r['name']}` | {r['kind']} | {r['width']}x{r['height']} | {'yes' if r['srgb'] else 'no'} | {r['sourceArt']} | `{r['sha256'][:16]}` |")
    lines += ["", "## Source prompts", ""]
    for key, prompt in PROMPTS.items():
        lines.append(f"- **{key}**: {prompt}")
    lines.append("")
    with open(os.path.join(DOCS, "ASSET_PROVENANCE.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(lines))


def main():
    atlas = make_atlas()
    make_pbr(atlas)
    make_icons()
    make_posters_wallpapers()
    build_manifest()
    print("M21 source assets written to", OUT)


if __name__ == "__main__":
    main()
