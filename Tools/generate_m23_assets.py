#!/usr/bin/env python3
"""Builds the original M23 PBR source maps (albedo, normal, ORM).

ORM packing is AO=R, roughness=G, metallic=B. Every map is derived
from original procedural patterns or from the committed M21/M22 source art,
so no external images, fonts or brands are used. Writes source PNGs,
manifest.json and provenance.json. Run from the repo root:
python3 Tools/generate_m23_assets.py
"""
import hashlib
import json
import math
import os
import random
import sys

try:
    from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageOps
except Exception as exc:  # pragma: no cover
    print("Pillow is required to regenerate M23 source maps:", exc)
    sys.exit(1)

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS = os.path.join(ROOT, "Vice", "M23Assets")
SOURCE = os.path.join(ASSETS, "source")
MANIFEST = os.path.join(ASSETS, "manifest.json")
PROVENANCE = os.path.join(ASSETS, "provenance.json")
M21_SOURCE = os.path.join(ROOT, "Vice", "M21Assets", "source")
M22_SOURCE = os.path.join(ROOT, "Vice", "M22Assets", "source")

WORLD_CELLS = [
    "stucco", "paintedConcrete", "roughConcrete", "stone",
    "terrazzo", "wood", "paintedMetal", "corrugatedMetal",
    "roofTile", "asphaltPatch", "sand", "palmBark",
    "palmFrond", "fabric", "leather", "paintedTrim",
]
WORLD_ROUGHNESS = [0.86, 0.78, 0.90, 0.82, 0.42, 0.72, 0.38, 0.34, 0.68, 0.88, 0.92, 0.86, 0.62, 0.88, 0.58, 0.48]
WORLD_METALLIC = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.75, 0.85, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.25]
CHAR_CELLS = ["skin", "cloth", "hair", "leather"]
CHAR_ROUGHNESS = [0.55, 0.88, 0.45, 0.52]
CHAR_METALLIC = [0.0, 0.0, 0.0, 0.0]
PROP_ROUGHNESS = [0.86, 0.64, 0.74, 0.40, 0.50, 0.35, 0.80, 0.55]
PROP_METALLIC = [0.0, 0.0, 0.0, 0.70, 0.30, 0.85, 0.0, 0.10]
ORIGINAL_NAMES = ["Marisol", "Marisol Beach", "Marisol Cab Co.", "Marisol Island"]
FORBIDDEN = [
    "Nike", "Adidas", "Coca-Cola", "Pepsi", "McDonald's", "Starbucks",
    "Ferrari", "Lamborghini", "Porsche", "BMW", "Mercedes", "Apple",
    "Samsung", "Sony", "Netflix", "Disney", "Miami Vice",
]
PROMPT = (
    "Original Marisol PBR material maps: neutral world material atlas "
    "(stucco, concrete, stone, terrazzo, wood, painted and corrugated metal, "
    "roof tile, asphalt, sand, palm bark and frond, fabric, leather, trim), "
    "road and sidewalk ORM, car paint ORM, prop normal/ORM and character "
    "atlas. ORM packing is AO in R, roughness in G, metallic in B. No real "
    "brands, logos or characters."
)


def clamp8(v):
    return max(0, min(255, int(round(v))))


def resize(img, size):
    if img.size == (size, size):
        return img
    return img.resize((size, size), Image.LANCZOS)


def normal_from_height(height, strength=2.0):
    """Tangent-space normal map from a grayscale height image."""
    h = height.convert("L")
    kx = [-strength, 0.0, strength, -strength, 0.0, strength, -strength, 0.0, strength]
    ky = [-strength, -strength, -strength, 0.0, 0.0, 0.0, strength, strength, strength]
    dx = h.filter(ImageFilter.Kernel((3, 3), kx, scale=1.0, offset=128.0))
    dy = h.filter(ImageFilter.Kernel((3, 3), ky, scale=1.0, offset=128.0))
    blue = Image.new("L", h.size, 255)
    return Image.merge("RGB", (dx, dy, blue))


def ao_from_gray(gray, floor=0.62):
    """Cavity AO from a grayscale height/luminance image, range floor..1."""
    g = ImageOps.autocontrast(gray.convert("L"))
    lo = int(round(255 * floor))
    return g.point(lambda v: clamp8(lo + (255 - lo) * (v / 255.0)))


def constant(size, value):
    return Image.new("L", (size, size), clamp8(value))


def make_orm(ao, rough, metal):
    return Image.merge("RGB", (ao.convert("L"), rough.convert("L"), metal.convert("L")))


def draw_world_cell(albedo, height, index, x0, y0, size):
    rng = random.Random(0x4D23 + index * 131)
    d = ImageDraw.Draw(albedo)
    h = ImageDraw.Draw(height)
    x1, y1 = x0 + size, y0 + size
    if index == 0:  # stucco
        d.rectangle([x0, y0, x1, y1], fill=(206, 200, 190))
        h.rectangle([x0, y0, x1, y1], fill=128)
        for _ in range(size * 3):
            px, py = rng.randint(x0, x1 - 1), rng.randint(y0, y1 - 1)
            v = rng.randint(-14, 14)
            d.point((px, py), fill=(206 + v, 200 + v, 190 + v))
            h.point((px, py), fill=clamp8(128 + v))
        for k in range(8):
            yy = y0 + int(size * (k + 0.5) / 8)
            d.line([(x0, yy), (x1, yy + rng.randint(-4, 4))], fill=(190, 184, 174), width=max(1, size // 180))
            h.line([(x0, yy), (x1, yy)], fill=118, width=max(1, size // 160))
    elif index == 1:  # painted concrete
        d.rectangle([x0, y0, x1, y1], fill=(190, 190, 184))
        h.rectangle([x0, y0, x1, y1], fill=132)
        for k in range(1, 4):
            xx = x0 + size * k // 4
            yy = y0 + size * k // 4
            d.line([(xx, y0), (xx, y1)], fill=(156, 156, 150), width=max(2, size // 120))
            d.line([(x0, yy), (x1, yy)], fill=(156, 156, 150), width=max(2, size // 120))
            h.line([(xx, y0), (xx, y1)], fill=96, width=max(2, size // 120))
            h.line([(x0, yy), (x1, yy)], fill=96, width=max(2, size // 120))
        for _ in range(size * 2):
            px, py = rng.randint(x0, x1 - 1), rng.randint(y0, y1 - 1)
            v = rng.randint(-12, 10)
            d.point((px, py), fill=(190 + v, 190 + v, 184 + v))
    elif index == 2:  # rough concrete
        # M25: soft plaster-like mottling instead of salt-and-pepper speckle.
        d.rectangle([x0, y0, x1, y1], fill=(150, 150, 145))
        h.rectangle([x0, y0, x1, y1], fill=128)
        for _ in range(size * 2):
            px, py = rng.randint(x0, x1 - 1), rng.randint(y0, y1 - 1)
            v = rng.randint(-10, 9)
            r = rng.randint(2, max(4, size // 50))
            d.ellipse([px, py, px + r, py + r], fill=(150 + v, 150 + v, 145 + v))
            h.ellipse([px, py, px + r, py + r], fill=clamp8(128 + v))
        for _ in range(5):
            px, py = rng.randint(x0 + size // 8, x1 - size // 8), rng.randint(y0 + size // 8, y1 - size // 8)
            pts = [(px, py)]
            for _ in range(6):
                px += rng.randint(-size // 14, size // 14)
                py += rng.randint(size // 20, size // 8)
                pts.append((px, py))
            d.line(pts, fill=(92, 92, 88), width=max(1, size // 150))
            h.line(pts, fill=70, width=max(1, size // 150))
    elif index == 3:  # stone
        d.rectangle([x0, y0, x1, y1], fill=(160, 155, 145))
        h.rectangle([x0, y0, x1, y1], fill=128)
        rows = 5
        for r in range(rows):
            yy0 = y0 + size * r // rows
            yy1 = y0 + size * (r + 1) // rows
            offset = (r % 2) * (size // 8)
            for c in range(-1, 4):
                xx0 = x0 + offset + c * (size // 3)
                xx1 = xx0 + size // 3
                shade = rng.randint(-18, 18)
                d.rectangle([xx0 + 2, yy0 + 2, xx1 - 2, yy1 - 2], fill=(160 + shade, 155 + shade, 145 + shade))
                h.rectangle([xx0 + 2, yy0 + 2, xx1 - 2, yy1 - 2], fill=clamp8(132 + shade))
                d.rectangle([xx0, yy0, xx1, yy1], outline=(104, 100, 92), width=max(2, size // 120))
                h.rectangle([xx0, yy0, xx1, yy1], outline=84, width=max(2, size // 120))
        for _ in range(size * 2):
            px, py = rng.randint(x0, x1 - 1), rng.randint(y0, y1 - 1)
            v = rng.randint(-16, 16)
            d.point((px, py), fill=(160 + v, 155 + v, 145 + v))
    elif index == 4:  # terrazzo
        d.rectangle([x0, y0, x1, y1], fill=(204, 198, 188))
        h.rectangle([x0, y0, x1, y1], fill=128)
        chips = [(180, 86, 70), (70, 120, 128), (206, 170, 90), (90, 100, 84), (230, 226, 216)]
        for _ in range(size * 2):
            px, py = rng.randint(x0, x1 - 1), rng.randint(y0, y1 - 1)
            r = rng.randint(2, max(3, size // 70))
            col = chips[rng.randrange(len(chips))]
            d.ellipse([px, py, px + r, py + r], fill=col)
            h.ellipse([px, py, px + r, py + r], fill=clamp8(128 + rng.randint(-20, 20)))
        for k in range(1, 4):
            xx = x0 + size * k // 4
            yy = y0 + size * k // 4
            d.line([(xx, y0), (xx, y1)], fill=(168, 162, 152), width=max(1, size // 160))
            d.line([(x0, yy), (x1, yy)], fill=(168, 162, 152), width=max(1, size // 160))
    elif index == 5:  # wood
        d.rectangle([x0, y0, x1, y1], fill=(150, 110, 70))
        h.rectangle([x0, y0, x1, y1], fill=128)
        planks = 6
        for p in range(planks):
            py0 = y0 + size * p // planks
            py1 = y0 + size * (p + 1) // planks
            shade = rng.randint(-14, 14)
            d.rectangle([x0, py0, x1, py1 - 2], fill=(150 + shade, 110 + shade, 70 + shade // 2))
            h.rectangle([x0, py0, x1, py1 - 2], fill=clamp8(128 + shade))
            for g in range(10):
                gy = rng.randint(py0 + 2, max(py0 + 3, py1 - 3))
                d.line([(x0, gy), (x1, gy + rng.randint(-4, 4))], fill=(116, 82, 50), width=1)
                h.line([(x0, gy), (x1, gy + rng.randint(-4, 4))], fill=112, width=1)
            d.line([(x0, py1), (x1, py1)], fill=(84, 58, 34), width=max(2, size // 140))
            h.line([(x0, py1), (x1, py1)], fill=80, width=max(2, size // 140))
        for _ in range(size // 4):
            px, py = rng.randint(x0, x1 - 1), rng.randint(y0, y1 - 1)
            r = rng.randint(2, max(3, size // 80))
            d.ellipse([px, py, px + r, py + r], fill=(96, 66, 38))
            h.ellipse([px, py, px + r, py + r], fill=96)
    elif index == 6:  # painted metal
        d.rectangle([x0, y0, x1, y1], fill=(170, 175, 180))
        h.rectangle([x0, y0, x1, y1], fill=128)
        for k in range(1, 4):
            xx = x0 + size * k // 4
            d.line([(xx, y0), (xx, y1)], fill=(120, 126, 132), width=max(2, size // 110))
            h.line([(xx, y0), (xx, y1)], fill=92, width=max(2, size // 110))
        for r in range(4):
            for c in range(4):
                px = x0 + size * (c + 0.5) // 4
                py = y0 + size * (r + 0.5) // 4
                rad = max(3, size // 60)
                d.ellipse([px - rad, py - rad, px + rad, py + rad], fill=(206, 210, 214), outline=(96, 102, 108))
                h.ellipse([px - rad, py - rad, px + rad, py + rad], fill=170, outline=90)
        for _ in range(size * 2):
            px, py = rng.randint(x0, x1 - 1), rng.randint(y0, y1 - 1)
            v = rng.randint(-10, 10)
            d.point((px, py), fill=(170 + v, 175 + v, 180 + v))
    elif index == 7:  # corrugated metal
        d.rectangle([x0, y0, x1, y1], fill=(140, 145, 150))
        h.rectangle([x0, y0, x1, y1], fill=128)
        ribs = 16
        for k in range(ribs):
            xx = x0 + size * k // ribs
            w = max(3, size // (ribs * 2))
            t = 0.5 + 0.5 * math.sin(k * math.pi)
            col = clamp8(120 + 50 * t)
            d.rectangle([xx, y0, xx + w, y1], fill=(col, col + 4, col + 8))
            h.rectangle([xx, y0, xx + w, y1], fill=clamp8(90 + 80 * t))
        for _ in range(size * 2):
            px, py = rng.randint(x0, x1 - 1), rng.randint(y0, y1 - 1)
            v = rng.randint(-12, 12)
            d.point((px, py), fill=(140 + v, 145 + v, 150 + v))
    elif index == 8:  # roof tile
        d.rectangle([x0, y0, x1, y1], fill=(150, 90, 70))
        h.rectangle([x0, y0, x1, y1], fill=128)
        rows = 8
        for r in range(rows):
            yy0 = y0 + size * r // rows
            yy1 = y0 + size * (r + 1) // rows
            for c in range(6):
                xx0 = x0 + size * c // 6 + (r % 2) * (size // 12)
                xx1 = xx0 + size // 6
                shade = rng.randint(-18, 18)
                d.rectangle([xx0 + 2, yy0 + 2, xx1 - 2, yy1 - 2], fill=(150 + shade, 90 + shade // 2, 70 + shade // 3))
                h.rectangle([xx0 + 2, yy0 + 2, xx1 - 2, yy1 - 2], fill=clamp8(128 + shade))
                d.arc([xx0, yy1 - size // 20, xx1, yy1 + size // 30], 0, 180, fill=(92, 52, 40), width=max(2, size // 140))
                h.arc([xx0, yy1 - size // 20, xx1, yy1 + size // 30], 0, 180, fill=84, width=max(2, size // 140))
    elif index == 9:  # asphalt patch
        d.rectangle([x0, y0, x1, y1], fill=(70, 70, 72))
        h.rectangle([x0, y0, x1, y1], fill=128)
        for _ in range(size * 10):
            px, py = rng.randint(x0, x1 - 1), rng.randint(y0, y1 - 1)
            v = rng.randint(-22, 24)
            r = rng.randint(1, max(2, size // 110))
            d.ellipse([px, py, px + r, py + r], fill=(70 + v, 70 + v, 72 + v))
            h.ellipse([px, py, px + r, py + r], fill=clamp8(128 + v))
        for _ in range(4):
            px, py = rng.randint(x0 + size // 8, x1 - size // 8), rng.randint(y0 + size // 8, y1 - size // 8)
            pts = [(px, py)]
            for _ in range(7):
                px += rng.randint(-size // 12, size // 12)
                py += rng.randint(-size // 12, size // 12)
                pts.append((px, py))
            d.line(pts, fill=(38, 38, 40), width=max(1, size // 150))
            h.line(pts, fill=64, width=max(1, size // 150))
    elif index == 10:  # sand
        # M25: soft dune ripples and fine grain replace the horizontal lines.
        d.rectangle([x0, y0, x1, y1], fill=(200, 180, 140))
        h.rectangle([x0, y0, x1, y1], fill=128)
        for k in range(7):
            yy = y0 + size * (k + 0.5) / 7.0
            amp = size * 0.018
            pts = []
            for s in range(21):
                xx = x0 + size * s // 20
                phase = s * 0.42 + k * 1.7
                yy2 = yy + math.sin(phase) * amp + math.sin(phase * 2.3 + 1.1) * amp * 0.45
                pts.append((xx, int(yy2)))
            d.line(pts, fill=(192, 172, 134), width=max(2, size // 90))
            h.line(pts, fill=120, width=max(2, size // 80))
        for _ in range(size * 4):
            px, py = rng.randint(x0, x1 - 1), rng.randint(y0, y1 - 1)
            v = rng.randint(-9, 9)
            d.point((px, py), fill=(200 + v, 180 + v, 140 + v))
            h.point((px, py), fill=clamp8(128 + v))
    elif index == 11:  # palm bark
        d.rectangle([x0, y0, x1, y1], fill=(110, 80, 55))
        h.rectangle([x0, y0, x1, y1], fill=128)
        for k in range(22):
            yy = y0 + size * k // 22
            shade = rng.randint(-18, 18)
            d.rectangle([x0, yy, x1, yy + max(3, size // 70)], fill=(110 + shade, 80 + shade, 55 + shade // 2))
            h.rectangle([x0, yy, x1, yy + max(3, size // 70)], fill=clamp8(128 + shade))
        for _ in range(size * 3):
            px, py = rng.randint(x0, x1 - 1), rng.randint(y0, y1 - 1)
            v = rng.randint(-24, 24)
            d.point((px, py), fill=(110 + v, 80 + v, 55 + v))
            h.point((px, py), fill=clamp8(128 + v))
    elif index == 12:  # palm frond
        d.rectangle([x0, y0, x1, y1], fill=(60, 120, 60))
        h.rectangle([x0, y0, x1, y1], fill=128)
        mid = (x0 + size // 2, y1 - size // 12)
        tip = (x0 + size // 2, y0 + size // 12)
        for k in range(26):
            t = k / 25.0
            yy = int(y1 - size // 12 - (size - size // 6) * t)
            reach = int(size * 0.44 * math.sin(math.pi * (0.10 + 0.84 * t)))
            col = (44 + (k * 7) % 24, 132 + (k * 11) % 38, 62 + (k * 5) % 22)
            d.line([mid, (mid[0] - reach, yy + size // 18)], fill=col, width=max(2, size // 50))
            d.line([mid, (mid[0] + reach, yy + size // 18)], fill=col, width=max(2, size // 50))
            h.line([mid, (mid[0] - reach, yy + size // 18)], fill=clamp8(128 + (k % 5) * 8), width=max(2, size // 50))
            h.line([mid, (mid[0] + reach, yy + size // 18)], fill=clamp8(128 + (k % 5) * 8), width=max(2, size // 50))
        d.line([mid, tip], fill=(104, 156, 70), width=max(3, size // 40))
        h.line([mid, tip], fill=160, width=max(3, size // 40))
    elif index == 13:  # fabric
        d.rectangle([x0, y0, x1, y1], fill=(150, 140, 130))
        h.rectangle([x0, y0, x1, y1], fill=128)
        step = max(4, size // 48)
        for k in range(0, size, step):
            d.line([(x0 + k, y0), (x0 + k, y1)], fill=(132, 122, 112), width=1)
            d.line([(x0, y0 + k), (x1, y0 + k)], fill=(168, 158, 148), width=1)
            h.line([(x0 + k, y0), (x0 + k, y1)], fill=112, width=1)
            h.line([(x0, y0 + k), (x1, y0 + k)], fill=144, width=1)
        for _ in range(size * 2):
            px, py = rng.randint(x0, x1 - 1), rng.randint(y0, y1 - 1)
            v = rng.randint(-10, 10)
            d.point((px, py), fill=(150 + v, 140 + v, 130 + v))
    elif index == 14:  # leather
        d.rectangle([x0, y0, x1, y1], fill=(120, 80, 60))
        h.rectangle([x0, y0, x1, y1], fill=128)
        for _ in range(size * 5):
            px, py = rng.randint(x0, x1 - 1), rng.randint(y0, y1 - 1)
            v = rng.randint(-18, 16)
            r = rng.randint(1, max(2, size // 100))
            d.ellipse([px, py, px + r, py + r], fill=(120 + v, 80 + v, 60 + v))
            h.ellipse([px, py, px + r, py + r], fill=clamp8(128 + v))
        for _ in range(10):
            px, py = rng.randint(x0 + size // 8, x1 - size // 8), rng.randint(y0 + size // 8, y1 - size // 8)
            pts = [(px, py)]
            for _ in range(5):
                px += rng.randint(-size // 16, size // 16)
                py += rng.randint(-size // 16, size // 16)
                pts.append((px, py))
            d.line(pts, fill=(88, 56, 40), width=max(1, size // 160))
            h.line(pts, fill=96, width=max(1, size // 160))
    else:  # painted trim
        d.rectangle([x0, y0, x1, y1], fill=(210, 205, 195))
        h.rectangle([x0, y0, x1, y1], fill=128)
        for k in range(24):
            yy = y0 + size * k // 24
            d.line([(x0, yy), (x1, yy + rng.randint(-2, 2))], fill=(198, 193, 183), width=max(1, size // 220))
            h.line([(x0, yy), (x1, yy)], fill=clamp8(128 + rng.randint(-8, 8)), width=max(1, size // 200))
        for _ in range(size * 2):
            px, py = rng.randint(x0, x1 - 1), rng.randint(y0, y1 - 1)
            v = rng.randint(-8, 8)
            d.point((px, py), fill=(210 + v, 205 + v, 195 + v))


def build_world_atlas(size):
    albedo = Image.new("RGB", (size, size), (128, 128, 128))
    height = Image.new("L", (size, size), 128)
    cell = size // 4
    for idx in range(16):
        cx = (idx % 4) * cell
        cy = (idx // 4) * cell
        draw_world_cell(albedo, height, idx, cx, cy, cell)
    # M25: light blur removes single-pixel speckle before the normal pass.
    albedo = albedo.filter(ImageFilter.GaussianBlur(0.65))
    height = height.filter(ImageFilter.GaussianBlur(0.70))
    normal = normal_from_height(height, 1.5)
    orm = Image.new("RGB", (size, size), (255, 128, 0))
    for idx in range(16):
        cx = (idx % 4) * cell
        cy = (idx // 4) * cell
        hcell = height.crop((cx, cy, cx + cell, cy + cell))
        ao = ao_from_gray(hcell, 0.68)
        base_r = WORLD_ROUGHNESS[idx]
        base_m = WORLD_METALLIC[idx]
        rough = hcell.point(lambda v, b=base_r: clamp8((b + (v - 128) / 255.0 * 0.10) * 255.0))
        metal = Image.new("L", (cell, cell), clamp8(base_m * 255.0))
        orm.paste(make_orm(ao, rough, metal), (cx, cy))
    return albedo, normal, orm


def build_character_atlas(size):
    albedo = Image.new("RGB", (size, size), (128, 128, 128))
    height = Image.new("L", (size, size), 128)
    cell = size // 2
    for idx in range(4):
        cx = (idx % 2) * cell
        cy = (idx // 2) * cell
        rng = random.Random(0x4D23C0 + idx * 53)
        d = ImageDraw.Draw(albedo)
        h = ImageDraw.Draw(height)
        x0, y0, x1, y1 = cx, cy, cx + cell, cy + cell
        if idx == 0:  # skin
            d.rectangle([x0, y0, x1, y1], fill=(210, 160, 130))
            h.rectangle([x0, y0, x1, y1], fill=128)
            for _ in range(cell * 4):
                px, py = rng.randint(x0, x1 - 1), rng.randint(y0, y1 - 1)
                v = rng.randint(-10, 10)
                d.point((px, py), fill=(210 + v, 160 + v, 130 + v))
                h.point((px, py), fill=clamp8(128 + v))
        elif idx == 1:  # cloth
            d.rectangle([x0, y0, x1, y1], fill=(60, 90, 120))
            h.rectangle([x0, y0, x1, y1], fill=128)
            step = max(3, cell // 40)
            for k in range(0, cell, step):
                d.line([(x0 + k, y0), (x0 + k, y1)], fill=(48, 76, 104), width=1)
                d.line([(x0, y0 + k), (x1, y0 + k)], fill=(74, 106, 136), width=1)
                h.line([(x0 + k, y0), (x0 + k, y1)], fill=112, width=1)
                h.line([(x0, y0 + k), (x1, y0 + k)], fill=144, width=1)
        elif idx == 2:  # hair
            d.rectangle([x0, y0, x1, y1], fill=(45, 32, 24))
            h.rectangle([x0, y0, x1, y1], fill=128)
            for k in range(60):
                xx = x0 + cell * k // 60
                d.line([(xx, y0), (xx + rng.randint(-8, 8), y1)], fill=(64 + (k % 5) * 5, 46 + (k % 4) * 4, 34 + (k % 3) * 3), width=max(1, cell // 120))
                h.line([(xx, y0), (xx + rng.randint(-8, 8), y1)], fill=clamp8(128 + (k % 7) * 6), width=max(1, cell // 120))
        else:  # leather
            d.rectangle([x0, y0, x1, y1], fill=(110, 70, 45))
            h.rectangle([x0, y0, x1, y1], fill=128)
            for _ in range(cell * 4):
                px, py = rng.randint(x0, x1 - 1), rng.randint(y0, y1 - 1)
                v = rng.randint(-14, 12)
                r = rng.randint(1, 3)
                d.ellipse([px, py, px + r, py + r], fill=(110 + v, 70 + v, 45 + v))
                h.ellipse([px, py, px + r, py + r], fill=clamp8(128 + v))
    normal = normal_from_height(height, 1.8)
    orm = Image.new("RGB", (size, size), (255, 128, 0))
    for idx in range(4):
        cx = (idx % 2) * cell
        cy = (idx // 2) * cell
        hcell = height.crop((cx, cy, cx + cell, cy + cell))
        ao = ao_from_gray(hcell, 0.72)
        rough = Image.new("L", (cell, cell), clamp8(CHAR_ROUGHNESS[idx] * 255.0))
        metal = Image.new("L", (cell, cell), clamp8(CHAR_METALLIC[idx] * 255.0))
        orm.paste(make_orm(ao, rough, metal), (cx, cy))
    return albedo, normal, orm


def build_road_orm(size):
    nr = resize(Image.open(os.path.join(M21_SOURCE, "M21RoadNormalRough.png")).convert("RGBA"), size)
    albedo = resize(Image.open(os.path.join(M21_SOURCE, "M21RoadAlbedo.png")).convert("RGB"), size)
    rough = nr.split()[2].point(lambda v: clamp8(18 + v * 0.90))
    ao = ao_from_gray(albedo.convert("L"), 0.70)
    metal = constant(size, 0)
    return make_orm(ao, rough, metal)


def build_sidewalk_orm(size):
    nr = resize(Image.open(os.path.join(M21_SOURCE, "M21SidewalkNormalRough.png")).convert("RGBA"), size)
    albedo = resize(Image.open(os.path.join(M21_SOURCE, "M21SidewalkAlbedo.png")).convert("RGB"), size)
    rough = nr.split()[2].point(lambda v: clamp8(28 + v * 0.86))
    ao = ao_from_gray(albedo.convert("L"), 0.72)
    metal = constant(size, 0)
    return make_orm(ao, rough, metal)


def build_car_paint_orm():
    nr = Image.open(os.path.join(M21_SOURCE, "M21CarPaintNormalRough.png")).convert("RGBA")
    rough = nr.split()[2].point(lambda v: clamp8(14 + v * 0.82))
    ao = constant(512, 244)
    metal = constant(512, 222)
    return make_orm(ao, rough, metal)


def build_props_maps(size):
    albedo = resize(Image.open(os.path.join(M22_SOURCE, "M22PropsAtlasHigh.png")).convert("RGB"), size)
    gray = albedo.convert("L")
    normal = normal_from_height(gray, 1.6)
    orm = Image.new("RGB", (size, size), (255, 128, 0))
    cw = size // 4
    ch = size // 2
    for idx in range(8):
        cx = (idx % 4) * cw
        cy = (idx // 4) * ch
        cell = gray.crop((cx, cy, cx + cw, cy + ch))
        ao = ao_from_gray(cell, 0.66)
        rough = cell.point(lambda v, b=PROP_ROUGHNESS[idx]: clamp8((b + (v - 128) / 255.0 * 0.14) * 255.0))
        metal = Image.new("L", (cw, ch), clamp8(PROP_METALLIC[idx] * 255.0))
        orm.paste(make_orm(ao, rough, metal), (cx, cy))
    return normal, orm


def build_atlas_orm(size):
    nr = resize(Image.open(os.path.join(M21_SOURCE, "M21AtlasNormalRough.png")).convert("RGBA"), size)
    albedo = resize(Image.open(os.path.join(M21_SOURCE, "M21WorldAtlasHigh.png")).convert("RGB"), size)
    rough = nr.split()[2].point(lambda v: clamp8(20 + v * 0.88))
    ao = ao_from_gray(albedo.convert("L"), 0.70)
    metal = constant(size, 13)
    return make_orm(ao, rough, metal)


def save(img, name):
    path = os.path.join(SOURCE, name + ".png")
    img.save(path, "PNG", optimize=True)
    return path


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def main():
    os.makedirs(SOURCE, exist_ok=True)
    assets = []

    def add(name, kind, img, dim, srgb, tier):
        path = save(img, name)
        assets.append({
            "name": name,
            "kind": kind,
            "file": "source/" + os.path.basename(path),
            "width": dim,
            "height": dim,
            "srgb": srgb,
            "mipmaps": True,
            "sourceFormat": "png",
            "gpuFormat": "astc4x4",
            "tier": tier,
            "sha256": sha256(path),
        })

    for dim, suffix, tier in ((2048, "High", "high-ultra"), (1024, "Medium", "medium"), (512, "Low", "low")):
        albedo, normal, orm = build_world_atlas(dim)
        add("M23WorldAlbedoHigh" if suffix == "High" else "M23WorldAlbedo" + suffix, "worldAlbedo", albedo, dim, True, tier)
        if suffix != "Medium":
            add("M23WorldNormal" + ("" if suffix == "High" else "Low"), "worldNormal", normal, dim, False, tier)
            add("M23WorldORM" + ("" if suffix == "High" else "Low"), "worldORM", orm, dim, False, tier)

    for dim, suffix, tier in ((1024, "", "high-ultra-medium"), (512, "Low", "low")):
        add("M23RoadORM" + suffix, "roadORM", build_road_orm(dim), dim, False, tier)
        add("M23SidewalkORM" + suffix, "sidewalkORM", build_sidewalk_orm(dim), dim, False, tier)
        add("M23AtlasORM" + suffix, "atlasORM", build_atlas_orm(dim), dim, False, tier)
        pn, po = build_props_maps(dim)
        add("M23PropsNormal" + suffix, "propsNormal", pn, dim, False, tier)
        add("M23PropsORM" + suffix, "propsORM", po, dim, False, tier)

    add("M23CarPaintORM", "carPaintORM", build_car_paint_orm(), 512, False, "all")
    ca, cn, co = build_character_atlas(512)
    add("M23CharacterAlbedo", "characterAlbedo", ca, 512, True, "all")
    add("M23CharacterNormal", "characterNormal", cn, 512, False, "all")
    add("M23CharacterORM", "characterORM", co, 512, False, "all")

    manifest = {
        "version": "1.13.0",
        "build": 25,
        "milestone": "M23",
        "ormPacking": "AO=R, roughness=G, metallic=B",
        "worldAtlasColumns": 4,
        "worldAtlasRows": 4,
        "worldCells": WORLD_CELLS,
        "characterAtlasColumns": 2,
        "characterAtlasRows": 2,
        "characterCells": CHAR_CELLS,
        "assets": assets,
    }
    with open(MANIFEST, "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)
        f.write("\n")
    provenance = {
        "version": "1.13.0",
        "build": 25,
        "generator": "Tools/generate_m23_assets.py",
        "prompt": PROMPT,
        "originalNames": ORIGINAL_NAMES,
        "forbiddenBrands": FORBIDDEN,
        "sourceInputs": [
            "Vice/M21Assets/source/M21WorldAtlasHigh.png",
            "Vice/M21Assets/source/M21AtlasNormalRough.png",
            "Vice/M21Assets/source/M21RoadAlbedo.png",
            "Vice/M21Assets/source/M21RoadNormalRough.png",
            "Vice/M21Assets/source/M21SidewalkAlbedo.png",
            "Vice/M21Assets/source/M21SidewalkNormalRough.png",
            "Vice/M21Assets/source/M21CarPaintNormalRough.png",
            "Vice/M22Assets/source/M22PropsAtlasHigh.png",
        ],
        "note": "Original procedural PBR maps generated for Vice. No external images, fonts, brands or characters. ORM packing is AO=R, roughness=G, metallic=B.",
        "date": "2026-12-17",
    }
    with open(PROVENANCE, "w", encoding="utf-8") as f:
        json.dump(provenance, f, indent=2)
        f.write("\n")
    print("M23 assets: %d PNG maps, manifest=%s" % (len(assets), MANIFEST))


if __name__ == "__main__":
    main()
