#!/usr/bin/env python3
"""Generates the M15 PNG art: world atlas (2048/1024/512) and icon set.
Pure standard library (no PIL/numpy) so CI runners need no extra packages.
Run from the repo root: python3 Tools/generate_m15_assets.py
"""
import json
import math
import os
import struct
import sys
import time
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS = os.path.join(ROOT, "Vice", "Assets.xcassets")


class Canvas:
    def __init__(self, w, h, rgba=(0, 0, 0, 0)):
        self.w = w
        self.h = h
        self.px = bytearray(bytes(rgba) * (w * h))

    def copy(self):
        c = Canvas(self.w, self.h)
        c.px = bytearray(self.px)
        return c

    def _blend_px(self, x, y, color):
        if x < 0 or y < 0 or x >= self.w or y >= self.h:
            return
        r, g, b, a = color
        if a <= 0:
            return
        i = (y * self.w + x) * 4
        d = self.px
        if a >= 255:
            d[i] = r; d[i + 1] = g; d[i + 2] = b; d[i + 3] = 255
            return
        da = d[i + 3] / 255.0
        sa = a / 255.0
        oa = sa + da * (1.0 - sa)
        if oa <= 0.0:
            return
        d[i] = int((r * sa + d[i] * da * (1.0 - sa)) / oa)
        d[i + 1] = int((g * sa + d[i + 1] * da * (1.0 - sa)) / oa)
        d[i + 2] = int((b * sa + d[i + 2] * da * (1.0 - sa)) / oa)
        d[i + 3] = int(oa * 255)

    def fill(self, color):
        self.px = bytearray(bytes((color[0], color[1], color[2], color[3] if len(color) > 3 else 255)) * (self.w * self.h))

    def rect(self, x, y, w, h, color, alpha=255):
        if w <= 0 or h <= 0:
            return
        a = color[3] if len(color) > 3 else 255
        a = int(a * alpha / 255)
        col = (color[0], color[1], color[2], a)
        x0 = max(0, int(x)); y0 = max(0, int(y))
        x1 = min(self.w, int(x + w)); y1 = min(self.h, int(y + h))
        if x0 >= x1 or y0 >= y1:
            return
        if a >= 255:
            row = bytes(col) * (x1 - x0)
            for yy in range(y0, y1):
                i = (yy * self.w + x0) * 4
                self.px[i:i + len(row)] = row
        else:
            for yy in range(y0, y1):
                base = yy * self.w
                for xx in range(x0, x1):
                    self._blend_px(xx, yy, col)

    def circle(self, cx, cy, r, color, alpha=255):
        a = int((color[3] if len(color) > 3 else 255) * alpha / 255)
        col = (color[0], color[1], color[2], a)
        r2 = r * r
        y0 = max(0, int(cy - r)); y1 = min(self.h, int(cy + r) + 1)
        for yy in range(y0, y1):
            dy = yy - cy
            span = math.sqrt(max(r2 - dy * dy, 0.0))
            xa = max(0, int(round(cx - span))); xb = min(self.w, int(round(cx + span)) + 1)
            if a >= 255:
                row = bytes(col) * (xb - xa)
                i = (yy * self.w + xa) * 4
                self.px[i:i + len(row)] = row
            else:
                for xx in range(xa, xb):
                    self._blend_px(xx, yy, col)

    def ring(self, cx, cy, r, thickness, color, alpha=255):
        a = int((color[3] if len(color) > 3 else 255) * alpha / 255)
        col = (color[0], color[1], color[2], a)
        ro = r; ri = max(0.0, r - thickness)
        y0 = max(0, int(cy - ro)); y1 = min(self.h, int(cy + ro) + 1)
        for yy in range(y0, y1):
            dy = yy - cy
            if abs(dy) > ro:
                continue
            xo = math.sqrt(max(ro * ro - dy * dy, 0.0))
            xi = math.sqrt(max(ri * ri - dy * dy, 0.0)) if abs(dy) < ri else 0.0
            xa = max(0, int(math.floor(cx - xo))); xb = min(self.w, int(math.ceil(cx + xo)) + 1)
            for xx in range(xa, xb):
                dx = abs(xx - cx)
                if dx >= xi or abs(dy) >= ri:
                    self._blend_px(xx, yy, col)

    def line(self, x0, y0, x1, y1, color, thickness=3, alpha=255):
        steps = int(max(abs(x1 - x0), abs(y1 - y0))) + 1
        for i in range(steps + 1):
            t = i / steps
            x = x0 + (x1 - x0) * t
            y = y0 + (y1 - y0) * t
            self.circle(x, y, thickness * 0.5, color, alpha)

    def poly(self, pts, color, alpha=255):
        a = int((color[3] if len(color) > 3 else 255) * alpha / 255)
        col = (color[0], color[1], color[2], a)
        ys = [p[1] for p in pts]
        y0 = max(0, int(min(ys))); y1 = min(self.h, int(max(ys)) + 1)
        n = len(pts)
        for yy in range(y0, y1):
            xs = []
            for i in range(n):
                x1, y1p = pts[i]
                x2, y2p = pts[(i + 1) % n]
                if (y1p <= yy < y2p) or (y2p <= yy < y1p):
                    xs.append(x1 + (yy - y1p) * (x2 - x1) / (y2p - y1p))
            xs.sort()
            for k in range(0, len(xs) - 1, 2):
                xa = max(0, int(round(xs[k]))); xb = min(self.w, int(round(xs[k + 1])) + 1)
                if a >= 255:
                    row = bytes(col) * (xb - xa)
                    i = (yy * self.w + xa) * 4
                    self.px[i:i + len(row)] = row
                else:
                    for xx in range(xa, xb):
                        self._blend_px(xx, yy, col)

    def blit(self, src, x, y):
        for yy in range(src.h):
            ty = y + yy
            if ty < 0 or ty >= self.h:
                continue
            for xx in range(src.w):
                tx = x + xx
                if tx < 0 or tx >= self.w:
                    continue
                i = (yy * src.w + xx) * 4
                a = src.px[i + 3]
                if a:
                    self._blend_px(tx, ty, (src.px[i], src.px[i + 1], src.px[i + 2], a))

    def save_png(self, path):
        os.makedirs(os.path.dirname(path), exist_ok=True)
        w, h = self.w, self.h
        raw = bytearray()
        stride = w * 4
        for y in range(h):
            raw.append(0)
            raw.extend(self.px[y * stride:(y + 1) * stride])
        def chunk(tag, data):
            return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
        png = b"\x89PNG\r\n\x1a\n"
        png += chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
        png += chunk(b"IDAT", zlib.compress(bytes(raw), 6))
        png += chunk(b"IEND", b"")
        with open(path, "wb") as f:
            f.write(png)

    def downsample(self, factor):
        nw, nh = self.w // factor, self.h // factor
        out = Canvas(nw, nh)
        for yy in range(nh):
            sy = yy * factor
            row = bytearray()
            for xx in range(nw):
                sx = xx * factor
                r = g = b = a = 0
                for oy in range(factor):
                    base = ((sy + oy) * self.w + sx) * 4
                    for ox in range(factor):
                        i = base + ox * 4
                        r += self.px[i]; g += self.px[i + 1]; b += self.px[i + 2]; a += self.px[i + 3]
                n = factor * factor
                row.extend((r // n, g // n, b // n, a // n))
            out.px[yy * nw * 4:(yy + 1) * nw * 4] = row
        return out


FONT = {
    "A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
    "B": ["11110", "10001", "10001", "11110", "10001", "10001", "11110"],
    "C": ["01111", "10000", "10000", "10000", "10000", "10000", "01111"],
    "D": ["11110", "10001", "10001", "10001", "10001", "10001", "11110"],
    "E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
    "F": ["11111", "10000", "10000", "11110", "10000", "10000", "10000"],
    "G": ["01111", "10000", "10000", "10111", "10001", "10001", "01111"],
    "H": ["10001", "10001", "10001", "11111", "10001", "10001", "10001"],
    "I": ["11111", "00100", "00100", "00100", "00100", "00100", "11111"],
    "J": ["00111", "00010", "00010", "00010", "10010", "10010", "01100"],
    "K": ["10001", "10010", "10100", "11000", "10100", "10010", "10001"],
    "L": ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
    "M": ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
    "N": ["10001", "11001", "10101", "10011", "10001", "10001", "10001"],
    "O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
    "P": ["11110", "10001", "10001", "11110", "10000", "10000", "10000"],
    "Q": ["01110", "10001", "10001", "10001", "10101", "10010", "01101"],
    "R": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
    "S": ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
    "T": ["11111", "00100", "00100", "00100", "00100", "00100", "00100"],
    "U": ["10001", "10001", "10001", "10001", "10001", "10001", "01110"],
    "V": ["10001", "10001", "10001", "10001", "10001", "01010", "00100"],
    "W": ["10001", "10001", "10001", "10101", "10101", "11011", "10001"],
    "X": ["10001", "10001", "01010", "00100", "01010", "10001", "10001"],
    "Y": ["10001", "10001", "01010", "00100", "00100", "00100", "00100"],
    "Z": ["11111", "00001", "00010", "00100", "01000", "10000", "11111"],
    "0": ["01110", "10001", "10011", "10101", "11001", "10001", "01110"],
    "1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
    "2": ["01110", "10001", "00001", "00110", "01000", "10000", "11111"],
    "3": ["11110", "00001", "00001", "01110", "00001", "00001", "11110"],
    "4": ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
    "5": ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
    "6": ["01110", "10000", "10000", "11110", "10001", "10001", "01110"],
    "7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
    "8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
    "9": ["01110", "10001", "10001", "01111", "00001", "00001", "01110"],
    ".": ["00000", "00000", "00000", "00000", "00000", "00110", "00110"],
    ",": ["00000", "00000", "00000", "00000", "00110", "00110", "00100"],
    "-": ["00000", "00000", "00000", "11111", "00000", "00000", "00000"],
    "+": ["00000", "00100", "00100", "11111", "00100", "00100", "00000"],
    "/": ["00001", "00001", "00010", "00100", "01000", "10000", "10000"],
    ":": ["00000", "00110", "00110", "00000", "00110", "00110", "00000"],
    "!": ["00100", "00100", "00100", "00100", "00100", "00000", "00100"],
    "$": ["00100", "01111", "10100", "01110", "00101", "11110", "00100"],
    "&": ["01100", "10010", "10100", "01000", "10101", "10010", "01101"],
    "'": ["00100", "00100", "00000", "00000", "00000", "00000", "00000"],
    "?": ["01110", "10001", "00001", "00110", "00100", "00000", "00100"],
    " ": ["00000", "00000", "00000", "00000", "00000", "00000", "00000"],
}
GLYPH_W = 5
GLYPH_H = 7


def text_width(s, scale, spacing=1):
    return max(0, len(s) * (GLYPH_W + spacing) * scale - spacing * scale)


def draw_text(c, s, x, y, scale, color, alpha=255, outline=None, shadow=None, glow=None, align="left"):
    s = s.upper()
    if align == "center":
        x = x - text_width(s, scale) / 2
    elif align == "right":
        x = x - text_width(s, scale)
    def draw_pass(ox, oy, col, a, fat=0):
        cx = x + ox
        for ch in s:
            glyph = FONT.get(ch, FONT["?"])
            for gy, row in enumerate(glyph):
                for gx, bit in enumerate(row):
                    if bit == "1":
                        c.rect(cx + gx * scale, y + oy + gy * scale, scale + fat, scale + fat, col, a)
            cx += (GLYPH_W + 1) * scale
    if glow:
        for ox, oy in ((-scale, 0), (scale, 0), (0, -scale), (0, scale)):
            draw_pass(ox, oy, glow, int(alpha * 0.38), fat=scale)
    if shadow:
        draw_pass(max(1, scale // 2), max(1, scale // 2), shadow, int(alpha * 0.75))
    if outline:
        for ox in (-scale // 2, 0, scale // 2):
            for oy in (-scale // 2, 0, scale // 2):
                if ox or oy:
                    draw_pass(ox, oy, outline, alpha, fat=max(1, scale // 3))
    draw_pass(0, 0, color, alpha)


def noise_px(x, y, seed):
    n = (x * 73856093) ^ (y * 19349663) ^ (seed * 83492791)
    n = (n ^ (n >> 13)) * 1274126177
    n = n ^ (n >> 16)
    return n & 255


def shade(c, seed, strength=0.12, dirt=True, scratches=12):
    """Wear, grime and scratches so cells never read as flat fills."""
    w, h = c.w, c.h
    d = c.px
    for y in range(h):
        row = y * w * 4
        # Grime gathers toward the bottom edge and corners.
        edge_dirt = 0.0
        if dirt:
            if y > h * 0.68:
                edge_dirt = (y - h * 0.68) / (h * 0.32) * 0.30
        for x in range(w):
            i = row + x * 4
            n = noise_px(x, y, seed)
            n2 = noise_px(x // 5, y // 5, seed + 17)
            var = 1.0 + ((n - 128) / 128.0) * strength + ((n2 - 128) / 128.0) * strength * 0.6
            mul = var * (1.0 - edge_dirt)
            d[i] = min(255, max(0, int(d[i] * mul)))
            d[i + 1] = min(255, max(0, int(d[i + 1] * mul)))
            d[i + 2] = min(255, max(0, int(d[i + 2] * mul)))
    for k in range(scratches):
        x0 = noise_px(k, 3, seed + 5) * w // 255
        y0 = noise_px(k, 7, seed + 11) * h // 255
        ln = 20 + noise_px(k, 13, seed) % 70
        dx = 6 + noise_px(k, 19, seed) % 14
        c.line(x0, y0, min(w - 1, x0 + ln), max(0, min(h - 1, y0 + (dx if k % 2 else -dx))), (235, 235, 225), 1, 42)


def rivets(c, color=(210, 210, 205)):
    for x, y in ((16, 16), (c.w - 16, 16), (16, c.h - 16), (c.w - 16, c.h - 16)):
        c.circle(x, y, 5, (60, 60, 62))
        c.circle(x - 1, y - 1, 3, color)


def sign_cell(c, lines, bg1, bg2, fg, accent, seed, glow=None, stripe=True):
    w, h = c.w, c.h
    for y in range(h):
        t = y / (h - 1)
        col = (int(bg1[0] * (1 - t) + bg2[0] * t), int(bg1[1] * (1 - t) + bg2[1] * t), int(bg1[2] * (1 - t) + bg2[2] * t), 255)
        c.rect(0, y, w, 1, col)
    c.rect(0, 0, w, 14, accent, 230)
    c.rect(0, h - 14, w, 14, accent, 230)
    c.rect(10, 10, w - 20, h - 20, accent, 255)
    c.rect(16, 16, w - 32, h - 32, bg2, 255)
    c.rect(16, 16, w - 32, 5, (255, 255, 255), 80)
    if stripe:
        for k in range(-2, 8):
            c.poly([(20 + k * 90, h - 24), (42 + k * 90, h - 24), (86 + k * 90, 24), (64 + k * 90, 24)], accent, 38)
    scale = 6 if len(lines) == 1 else 5
    if len(lines) == 1 and text_width(lines[0], scale) > w - 70:
        scale = 4
    total = len(lines) * (GLYPH_H + 2) * scale
    y = (h - total) // 2
    for line in lines:
        draw_text(c, line, w // 2, y, scale, fg, 255, outline=(10, 12, 18), shadow=(20, 20, 24), glow=glow, align="center")
        y += (GLYPH_H + 2) * scale
    rivets(c)
    shade(c, seed, 0.10, True, 10)


def road_cell(c, kind, seed):
    w, h = c.w, c.h
    c.rect(0, 0, w, h, (52, 54, 58), 255)
    # asphalt aggregate
    for k in range(2200):
        x = noise_px(k, 1, seed) * w // 255
        y = noise_px(k, 2, seed) * h // 255
        g = 60 + noise_px(k, 3, seed) % 50
        c.circle(x, y, 1.6 if k % 3 else 2.2, (g, g + 2, g + 5), 150)
    white = (235, 232, 216)
    yellow = (238, 190, 48)
    if kind == "arrow":
        for start_x in (w // 4, 3 * w // 4):
            c.rect(start_x - 22, 70, 44, 120, white, 245)
            c.poly([(start_x - 62, 82), (start_x + 62, 82), (start_x, 18)], white, 245)
        c.rect(0, h - 34, w, 10, yellow, 220)
    elif kind == "bus":
        c.rect(28, 24, w - 56, h - 48, (36, 38, 44), 120)
        draw_text(c, "BUS", w // 2, 58, 13, white, 245, align="center")
        draw_text(c, "LANE", w // 2, 158, 6, yellow, 235, align="center")
    elif kind == "stop":
        c.rect(0, 40, w, 34, white, 240)
        for x in range(16, w, 44):
            c.rect(x, 44, 22, 26, (52, 54, 58), 255)
        draw_text(c, "STOP", 128, 112, 8, white, 242, align="center")
        c.poly([(w - 130, 130), (w - 30, 130), (w - 80, 200)], white, 235)
    else:  # crosswalk
        for k in range(7):
            bx = 18 + k * 70
            c.poly([(bx + 30, 18), (bx + 64, 18), (bx - 4, h - 18), (bx - 38, h - 18)], white, 228)
    shade(c, seed, 0.20, False, 22)


def plate_cell(c, code, seed, accent):
    w, h = c.w, c.h
    c.rect(0, 0, w, h, (230, 228, 214), 255)
    c.rect(0, 0, w, 52, accent, 255)
    c.rect(8, 8, w - 16, h - 16, (24, 28, 36), 255)
    c.rect(14, 14, w - 28, h - 28, (240, 238, 224), 255)
    c.rect(14, 14, w - 28, 46, accent, 255)
    draw_text(c, "VICE", w // 2, 22, 5, (250, 246, 230), 255, align="center")
    draw_text(c, code, w // 2, 98, 10 if len(code) <= 7 else 9, (24, 34, 58), 255, align="center")
    c.circle(58, 184, 19, accent, 255)
    c.circle(58, 184, 12, (240, 238, 224), 255)
    c.circle(58, 184, 6, accent, 255)
    draw_text(c, "SUNSHINE STATE", w - 36, 176, 3, accent, 220, align="right")
    rivets(c, (190, 186, 170))
    shade(c, seed, 0.13, True, 16)


def vending_cell(c, seed):
    w, h = c.w, c.h
    c.rect(0, 0, w, h, (150, 30, 34), 255)
    c.rect(0, 0, w, 54, (214, 46, 42), 255)
    draw_text(c, "COLD DRINKS", w // 2, 16, 5, (250, 244, 228), 255, shadow=(70, 10, 10), align="center")
    # glass window
    c.rect(24, 72, 284, 156, (18, 26, 34), 255)
    c.rect(30, 78, 272, 144, (40, 66, 82), 255)
    colors = [(232, 66, 54), (246, 190, 42), (54, 168, 222), (64, 190, 120), (238, 238, 240), (242, 124, 42)]
    for row in range(4):
        shelf_y = 84 + row * 34
        c.rect(30, shelf_y + 26, 272, 4, (210, 215, 222), 220)
        for col in range(8):
            cx = 44 + col * 32
            colr = colors[(row * 3 + col) % len(colors)]
            c.rect(cx, shelf_y, 20, 25, colr, 255)
            c.rect(cx + 3, shelf_y + 4, 4, 17, (255, 255, 255), 80)
    # keypad + slot
    c.rect(330, 76, 150, 146, (42, 46, 54), 255)
    c.rect(342, 88, 126, 30, (12, 22, 18), 255)
    draw_text(c, "1.50", 405, 96, 3, (90, 255, 140), 230, align="center")
    for r in range(3):
        for k in range(3):
            c.rect(346 + k * 40, 128 + r * 28, 30, 20, (190, 194, 200), 255)
    c.rect(342, 196, 126, 14, (14, 14, 16), 255)
    c.rect(370, 232, 70, 10, (20, 20, 22), 255)
    shade(c, seed, 0.12, True, 18)


def atm_cell(c, seed):
    w, h = c.w, c.h
    c.rect(0, 0, w, h, (36, 44, 56), 255)
    c.rect(0, 0, w, 44, (28, 118, 152), 255)
    draw_text(c, "CASH MACHINE", w // 2, 12, 5, (244, 248, 252), 255, align="center")
    c.rect(30, 64, 220, 132, (172, 180, 188), 255)
    c.rect(38, 72, 204, 116, (12, 34, 48), 255)
    draw_text(c, "WELCOME", 140, 88, 4, (96, 218, 255), 240, align="center")
    c.rect(66, 132, 148, 14, (40, 82, 108), 210)
    c.rect(86, 160, 108, 12, (40, 82, 108), 210)
    c.rect(280, 66, 200, 122, (52, 60, 72), 255)
    for r in range(4):
        for k in range(4):
            c.rect(294 + k * 44, 78 + r * 26, 32, 18, (196, 200, 206), 255)
            c.circle(310 + k * 44, 87 + r * 26, 3, (40, 44, 52))
    c.rect(286, 204, 188, 16, (14, 16, 20), 255)
    c.rect(338, 204, 84, 16, (92, 196, 104), 200)
    draw_text(c, "INSERT CARD", w // 2, 228, 3, (220, 226, 232), 220, align="center")
    shade(c, seed, 0.12, True, 20)


def billboard_cell(c, title, sub, seed, theme):
    w, h = c.w, c.h
    if theme == 0:
        for y in range(h):
            t = y / (h - 1)
            c.rect(0, y, w, 1, (int(250 - 40 * t), int(150 + 40 * t), int(90 + 100 * t), 255))
        c.circle(410, 76, 46, (255, 236, 150), 255)
        c.poly([(0, 200), (140, 128), (260, 178), (376, 118), (512, 176), (512, 256), (0, 256)], (22, 64, 78), 255)
        c.poly([(0, 226), (180, 176), (330, 214), (512, 182), (512, 256), (0, 256)], (12, 38, 52), 255)
    else:
        for y in range(h):
            t = y / (h - 1)
            c.rect(0, y, w, 1, (int(54 + 20 * t), int(22 + 12 * t), int(98 + 40 * t), 255))
        for k in range(8):
            c.line(0, 40 + k * 26, w, 10 + k * 30, (120, 70, 210), 5, 120)
        c.circle(440, 70, 38, (255, 86, 170), 200)
        c.circle(440, 70, 24, (255, 214, 94), 230)
    c.rect(0, 0, w, 10, (240, 232, 206), 255)
    c.rect(0, h - 10, w, 10, (240, 232, 206), 255)
    draw_text(c, title, w // 2, 62, 9 if len(title) <= 7 else (7 if len(title) <= 9 else 5), (250, 246, 232), 255, outline=(14, 16, 24), shadow=(18, 18, 24), align="center")
    draw_text(c, sub, w // 2, 150, 4, (255, 224, 96), 255, outline=(20, 16, 10), align="center")
    c.rect(36, 190, w - 72, 5, (250, 246, 232), 180)
    draw_text(c, "MARISOL", w // 2, 208, 4, (250, 246, 232), 235, align="center")
    shade(c, seed, 0.12, True, 14)


def poster_cell(c, kind, seed):
    w, h = c.w, c.h
    if kind == 0:
        c.rect(0, 0, w, h, (236, 226, 198), 255)
        c.rect(18, 18, w - 36, h - 36, (24, 22, 38), 255)
        c.poly([(18, 150), (120, 60), (200, 140), (300, 54), (494, 150), (494, 238), (18, 238)], (206, 44, 96), 230)
        c.circle(390, 84, 38, (255, 200, 70), 255)
        c.rect(170, 170, 44, 80, (16, 14, 24), 255)
        c.circle(192, 166, 16, (16, 14, 24), 255)
        draw_text(c, "LIVE ON", 130, 30, 4, (250, 240, 220), 255, outline=(20, 14, 26), align="center")
        draw_text(c, "THE STRIP", 130, 72, 4, (255, 216, 92), 255, outline=(20, 14, 26), align="center")
        draw_text(c, "FRI 9PM", 130, 116, 4, (250, 240, 220), 235, align="center")
    else:
        c.rect(0, 0, w, h, (216, 236, 228), 255)
        c.rect(18, 18, w - 36, h - 36, (18, 112, 128), 255)
        # waves and sun
        c.circle(408, 72, 40, (255, 214, 92), 255)
        for k in range(4):
            c.line(20, 180 + k * 16, 492, 172 + k * 16, (120, 224, 224), 6, 180)
        c.poly([(250, 118), (420, 86), (460, 160), (280, 172)], (250, 248, 236), 240)
        draw_text(c, "BEACH", 128, 34, 8, (250, 248, 236), 255, outline=(10, 56, 72), align="center")
        draw_text(c, "CLEANUP", 128, 100, 5, (255, 224, 96), 255, outline=(10, 56, 72), align="center")
        draw_text(c, "SAT 8AM", 128, 146, 4, (250, 248, 236), 235, align="center")
        draw_text(c, "OCEAN DR", 128, 180, 4, (250, 248, 236), 220, align="center")
    shade(c, seed, 0.16, True, 18)


def street_sign_cell(c, lines, seed, accent):
    w, h = c.w, c.h
    c.rect(0, 0, w, h, accent, 255)
    c.rect(10, 10, w - 20, h - 20, (245, 246, 240), 255)
    c.rect(20, 20, w - 40, h - 40, accent, 255)
    y = 54 if len(lines) > 1 else 86
    for line in lines:
        draw_text(c, line, w // 2, y, 11 if len(line) <= 8 else 8, (250, 250, 244), 255, outline=(12, 34, 40), align="center")
        y += 72
    if len(lines) == 1:
        draw_text(c, "VICE CITY", w // 2, 186, 4, (250, 250, 244), 220, align="center")
    rivets(c, (220, 224, 220))
    shade(c, seed, 0.12, True, 14)


def make_atlas():
    cell_w, cell_h = 512, 256
    names = [
        "LUNA BOUTIQUE", "TIDE MART", "PALMS HARDWARE", "MARISOL GARAGE",
        "CORAL HOTEL", "VICE BEACH", "VISIT MARISOL", "VICE FM 98.5",
        "LIVE ON THE STRIP", "BEACH CLEANUP DAY", "OCEAN DR", "PALM AVE",
        "ROAD ARROW", "BUS LANE", "STOP LINE", "CROSSWALK",
        "VICE PLATE 01", "VICE PLATE 02", "COLD DRINKS", "CASH MACHINE",
        "CAFE CORAL", "TAXI 24H", "PARKING", "VALET"
    ]
    cells = []
    def new():
        return Canvas(cell_w, cell_h)
    # 0-5 shop signs
    c = new(); sign_cell(c, ["LUNA", "BOUTIQUE"], (40, 16, 54), (92, 30, 110), (255, 226, 244), (255, 86, 196), 101, glow=(255, 70, 190)); cells.append(c)
    c = new(); sign_cell(c, ["TIDE MART"], (8, 68, 74), (12, 112, 112), (250, 248, 220), (255, 178, 52), 102, glow=(255, 170, 50)); cells.append(c)
    c = new(); sign_cell(c, ["PALMS", "HARDWARE"], (80, 46, 14), (132, 80, 22), (255, 238, 198), (36, 190, 214), 103, glow=(40, 196, 220)); cells.append(c)
    c = new(); sign_cell(c, ["MARISOL", "GARAGE"], (28, 36, 46), (44, 58, 70), (238, 244, 250), (232, 64, 52), 104, glow=(255, 70, 50)); cells.append(c)
    c = new(); sign_cell(c, ["CORAL HOTEL"], (70, 26, 42), (116, 38, 56), (255, 224, 194), (255, 208, 110), 105, glow=(255, 190, 90)); cells.append(c)
    c = new(); sign_cell(c, ["VICE", "BEACH"], (10, 60, 110), (16, 122, 160), (250, 250, 244), (255, 92, 138), 106, glow=(255, 90, 140)); cells.append(c)
    # 6-7 billboards
    c = new(); billboard_cell(c, "VISIT MARISOL", "SUN · SAND · SPEED", 107, 0); cells.append(c)
    c = new(); billboard_cell(c, "VICE FM 98.5", "NIGHT DRIVE RADIO", 108, 1); cells.append(c)
    # 8-9 posters
    c = new(); poster_cell(c, 0, 109); cells.append(c)
    c = new(); poster_cell(c, 1, 110); cells.append(c)
    # 10-11 street signs
    c = new(); street_sign_cell(c, ["OCEAN", "DR"], 111, (16, 92, 66)); cells.append(c)
    c = new(); street_sign_cell(c, ["PALM", "AVE"], 112, (20, 68, 138)); cells.append(c)
    # 12-15 road markings
    for kind, seed in (("arrow", 113), ("bus", 114), ("stop", 115), ("cross", 116)):
        c = new(); road_cell(c, kind, seed); cells.append(c)
    # 16-17 plates
    c = new(); plate_cell(c, "VCE 415", 117, (26, 76, 142)); cells.append(c)
    c = new(); plate_cell(c, "VCE 902", 118, (168, 42, 46)); cells.append(c)
    # 18-19 vending / ATM
    c = new(); vending_cell(c, 119); cells.append(c)
    c = new(); atm_cell(c, 120); cells.append(c)
    # 20-23 more signs
    c = new(); sign_cell(c, ["CAFE", "CORAL"], (54, 26, 22), (94, 46, 30), (255, 236, 206), (240, 150, 66), 121, glow=(255, 160, 70)); cells.append(c)
    c = new(); sign_cell(c, ["TAXI 24H"], (226, 194, 38), (240, 214, 66), (20, 22, 26), (26, 28, 32), 122, stripe=False); cells.append(c)
    c = new(); sign_cell(c, ["PARKING", "P"], (20, 34, 66), (30, 52, 96), (240, 246, 252), (96, 204, 255), 123, glow=(90, 190, 255)); cells.append(c)
    c = new(); sign_cell(c, ["VALET"], (36, 30, 46), (62, 48, 70), (255, 226, 170), (236, 186, 86), 124, glow=(240, 190, 90)); cells.append(c)
    extra = [
        (["SUNSET", "BLVD"], (58, 26, 62), (104, 42, 96), (255, 226, 246), (255, 120, 190)),
        (["VICE CITY"], (16, 52, 78), (24, 86, 118), (240, 248, 252), (86, 204, 255)),
        (["SALE"], (140, 34, 34), (190, 54, 44), (255, 244, 214), (255, 214, 92)),
        (["NO", "PARKING"], (210, 206, 190), (232, 228, 212), (190, 34, 34), (190, 34, 34)),
        (["OPEN"], (16, 74, 46), (26, 112, 68), (240, 255, 232), (120, 255, 160)),
        (["MOTEL"], (64, 34, 22), (104, 58, 34), (255, 224, 176), (255, 152, 72)),
        (["RADIO"], (22, 30, 58), (36, 48, 92), (230, 238, 255), (120, 150, 255)),
        (["24H"], (34, 34, 38), (64, 64, 72), (255, 226, 110), (255, 180, 52)),
    ]
    for k, (lines, b1, b2, fg, ac) in enumerate(extra):
        c = new()
        sign_cell(c, lines, b1, b2, fg, ac, 140 + k, glow=ac, stripe=(k % 2 == 0))
        cells.append(c)
    assert len(cells) == 32
    atlas = Canvas(2048, 2048, (18, 20, 26, 255))
    empty = new()
    sign_cell(empty, ["M15"], (40, 42, 48), (64, 66, 72), (200, 204, 210), (120, 124, 130), 199, stripe=False)
    for i in range(32):
        col = i % 4; row = i // 4
        atlas.blit(cells[i] if i < len(cells) else empty, col * 512, row * 256)
    return atlas


def icon_canvas(accent_a, accent_b, rounded=True):
    c = Canvas(256, 256, (0, 0, 0, 0))
    if rounded:
        r = 52
        for y in range(256):
            t = y / 255.0
            col = (int(accent_a[0] * (1 - t) + accent_b[0] * t), int(accent_a[1] * (1 - t) + accent_b[1] * t), int(accent_a[2] * (1 - t) + accent_b[2] * t), 255)
            c.rect(0, y, 256, 1, col)
        # cut transparent rounded corners
        for y in range(256):
            for x in range(256):
                dx = max(0, max(r - x, x - (255 - r)))
                dy = max(0, max(r - y, y - (255 - r)))
                if dx > 0 and dy > 0 and dx * dx + dy * dy > r * r:
                    i = (y * 256 + x) * 4
                    c.px[i + 3] = 0
        c.rect(10, 10, 236, 236, (255, 255, 255), 18)
    return c


def draw_gear(c, cx, cy, r, color, hole):
    c.circle(cx, cy, r, color)
    for k in range(8):
        a = k * math.pi / 4
        c.circle(cx + math.cos(a) * r * 1.08, cy + math.sin(a) * r * 1.08, r * 0.24, color)
    c.circle(cx, cy, r * 0.46, hole)


def make_icon(name):
    gold = (255, 204, 84); cyan = (64, 208, 255); mint = (92, 240, 176); coral = (255, 102, 120)
    white = (246, 248, 252); ink = (14, 20, 30)
    if name == "M15IconCash":
        c = icon_canvas((16, 92, 62), (22, 132, 86))
        c.rect(34, 70, 188, 116, (240, 246, 236)); c.rect(34, 70, 188, 20, (48, 150, 96))
        c.ring(128, 128, 34, 9, (24, 104, 68)); draw_text(c, "$", 128, 102, 6, (24, 104, 68), 255, align="center")
        for x in (46, 200): c.circle(x, 162, 7, (48, 150, 96))
    elif name == "M15IconBank":
        c = icon_canvas((18, 64, 110), (24, 102, 160))
        c.poly([(128, 44), (206, 88), (50, 88)], white)
        for x in (68, 104, 140, 176): c.rect(x, 98, 18, 82, white)
        c.rect(44, 188, 168, 18, white); c.rect(34, 210, 188, 12, (160, 220, 255))
    elif name == "M15IconHealth":
        c = icon_canvas((22, 104, 82), (32, 150, 112))
        c.rect(104, 44, 48, 168, white); c.rect(44, 104, 168, 48, white)
        c.rect(112, 52, 32, 152, (255, 255, 255), 255)
    elif name == "M15IconArmor":
        c = icon_canvas((24, 62, 132), (40, 98, 186))
        c.poly([(128, 34), (204, 64), (196, 148), (128, 222), (60, 148), (52, 64)], white)
        c.poly([(128, 58), (176, 78), (170, 138), (128, 186), (86, 138), (80, 78)], (40, 98, 186))
        c.line(128, 62, 128, 184, white, 5, 220)
    elif name in ("M15IconWeaponFists", "M15IconWeaponPistol", "M15IconWeaponShotgun"):
        c = icon_canvas((52, 56, 66), (92, 98, 112))
        if name == "M15IconWeaponFists":
            c.rect(66, 96, 124, 86, white); c.rect(62, 84, 34, 54, white); c.rect(100, 78, 28, 50, white)
            c.rect(132, 78, 28, 50, white); c.rect(164, 84, 30, 54, white)
            c.rect(84, 172, 88, 30, gold)
        elif name == "M15IconWeaponPistol":
            c.rect(46, 92, 160, 34, white); c.rect(54, 112, 48, 76, white, 235)
            c.rect(126, 126, 30, 58, white); c.rect(156, 122, 16, 44, white, 220)
            c.rect(184, 98, 22, 14, gold)
        else:
            c.rect(30, 112, 188, 26, white); c.rect(40, 138, 88, 18, gold)
            c.rect(172, 102, 56, 22, white); c.rect(60, 140, 28, 52, white)
    elif name == "M15IconPhoneMap":
        c = icon_canvas((18, 92, 88), (28, 142, 124))
        for k in range(4):
            c.line(48 + k * 50, 44, 48 + k * 50, 212, (150, 236, 214), 5, 160)
            c.line(44, 64 + k * 48, 212, 64 + k * 48, (150, 236, 214), 5, 160)
        c.circle(128, 108, 32, coral); c.circle(128, 108, 13, white)
        c.poly([(128, 178), (98, 122), (158, 122)], coral)
    elif name == "M15IconPhoneMissions":
        c = icon_canvas((72, 52, 126), (112, 82, 176))
        c.rect(74, 58, 108, 152, white); c.rect(104, 42, 48, 28, gold)
        for k in range(3):
            c.rect(94, 100 + k * 34, 68, 12, (72, 52, 126))
            c.circle(84, 106 + k * 34, 7, cyan)
    elif name == "M15IconPhoneMoney":
        c = icon_canvas((96, 70, 12), (160, 120, 26))
        c.ring(128, 128, 66, 14, white)
        draw_text(c, "$", 128, 78, 11, white, 255, align="center")
    elif name == "M15IconPhoneWeapons":
        c = icon_canvas((92, 28, 40), (150, 48, 62))
        c.rect(50, 96, 150, 36, white); c.rect(60, 124, 56, 74, white, 235)
        c.rect(134, 132, 30, 44, white); c.rect(186, 104, 22, 14, gold)
    elif name == "M15IconPhoneOutfits":
        c = icon_canvas((24, 76, 126), (40, 116, 176))
        c.poly([(80, 62), (176, 62), (224, 108), (190, 140), (172, 122), (172, 204), (84, 204), (84, 122), (66, 140), (32, 108)], white)
        c.poly([(104, 62), (128, 92), (152, 62), (128, 104)], (40, 116, 176))
    elif name == "M15IconPhoneGraphics":
        c = icon_canvas((60, 36, 110), (98, 58, 160))
        c.rect(44, 58, 168, 108, white); c.rect(56, 70, 144, 84, (20, 26, 42))
        c.poly([(64, 146), (104, 104), (134, 132), (164, 94), (196, 146)], cyan)
        c.circle(86, 94, 14, gold); c.rect(104, 176, 48, 20, white); c.rect(80, 198, 96, 12, white)
    elif name == "M15IconPhoneAudio":
        c = icon_canvas((20, 88, 86), (34, 138, 126))
        c.poly([(56, 100), (100, 100), (146, 66), (146, 190), (100, 156), (56, 156)], white)
        c.ring(160, 128, 32, 10, white, 230); c.ring(160, 128, 54, 8, (170, 240, 226), 170)
    elif name == "M15IconPhoneSettings":
        c = icon_canvas((44, 56, 76), (78, 96, 124))
        draw_gear(c, 128, 128, 58, white, (78, 96, 124))
    else:
        c = icon_canvas((40, 40, 48), (72, 72, 88))
    return c


def write_contents(folder, files):
    images = [{"filename": f, "idiom": "universal", "scale": "1x"} for f in files]
    data = {"images": images, "info": {"author": "xcode", "version": 1}}
    with open(os.path.join(folder, "Contents.json"), "w") as f:
        json.dump(data, f, indent=2)
        f.write("\n")


def main():
    t0 = time.time()
    atlas = make_atlas()
    versions = [
        ("M15WorldAtlasHigh", 1),
        ("M15WorldAtlasMedium", 2),
        ("M15WorldAtlasLow", 4),
    ]
    total = 0
    for name, factor in versions:
        folder = os.path.join(ASSETS, name + ".imageset")
        os.makedirs(folder, exist_ok=True)
        img = atlas if factor == 1 else atlas.downsample(factor)
        path = os.path.join(folder, name + ".png")
        img.save_png(path)
        write_contents(folder, [name + ".png"])
        size = os.path.getsize(path)
        total += size
        print(f"wrote {name}.png {img.w}x{img.h} {size} bytes")
    icon_names = [
        "M15IconCash", "M15IconBank", "M15IconHealth", "M15IconArmor",
        "M15IconWeaponFists", "M15IconWeaponPistol", "M15IconWeaponShotgun",
        "M15IconPhoneMap", "M15IconPhoneMissions", "M15IconPhoneMoney",
        "M15IconPhoneWeapons", "M15IconPhoneOutfits", "M15IconPhoneGraphics",
        "M15IconPhoneAudio", "M15IconPhoneSettings"
    ]
    for name in icon_names:
        folder = os.path.join(ASSETS, name + ".imageset")
        os.makedirs(folder, exist_ok=True)
        path = os.path.join(folder, name + ".png")
        make_icon(name).save_png(path)
        write_contents(folder, [name + ".png"])
        total += os.path.getsize(path)
    print(f"wrote {len(icon_names)} icons, total PNG bytes {total}, {time.time() - t0:.1f}s")
    if total > 40 * 1024 * 1024:
        print("ERROR: generated asset payload unexpectedly large", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
