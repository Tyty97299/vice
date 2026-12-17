#!/usr/bin/env python3
"""Generate the M29 HUD art at @3x. Original vector-style art drawn in code.

Run from the repo root: python3 Tools/generate_m29_assets.py
"""
import json
import os
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "Vice", "M29Assets", "source")
MANIFEST = os.path.join(ROOT, "Vice", "M29Assets", "manifest.json")
os.makedirs(OUT, exist_ok=True)

S = 4  # supersample
INK = (8, 11, 22, 255)
WHITE = (245, 250, 255, 255)
CYAN = (56, 224, 245, 255)
MINT = (76, 242, 168, 255)
GOLD = (255, 199, 56, 255)
CORAL = (255, 92, 76, 255)
DIM = (150, 165, 190, 255)


def canvas(size):
    return Image.new("RGBA", (size * S, size * S), (0, 0, 0, 0))


def finish(img, name, size):
    img = img.resize((size, size), Image.LANCZOS)
    img.save(os.path.join(OUT, name + ".png"), optimize=True)
    return {"file": "source/" + name + ".png", "width": size, "height": size, "scale": 3}


def rr(d, box, r, fill=None, outline=None, width=0):
    d.rounded_rectangle([int(v * S) for v in box], radius=int(r * S), fill=fill, outline=outline, width=int(width * S))


def line(d, pts, fill, width):
    d.line([(int(x * S), int(y * S)) for x, y in pts], fill=fill, width=int(width * S), joint="curve")


def ellipse(d, box, fill=None, outline=None, width=0):
    d.ellipse([int(v * S) for v in box], fill=fill, outline=outline, width=int(width * S))


def poly(d, pts, fill):
    d.polygon([(int(x * S), int(y * S)) for x, y in pts], fill=fill)


def star(d, cx, cy, outer, inner, fill):
    import math
    pts = []
    for i in range(10):
        r = outer if i % 2 == 0 else inner
        a = -math.pi / 2 + i * math.pi / 5
        pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
    poly(d, pts, fill)


def icon(name, size, draw_fn):
    img = canvas(size)
    d = ImageDraw.Draw(img)
    draw_fn(d, size)
    return finish(img, name, size)


def g_pause(d, s):
    rr(d, (10, 10, s - 10, s - 10), 14, fill=(10, 14, 28, 235), outline=(255, 255, 255, 70), width=1.5)
    rr(d, (s * 0.34, s * 0.26, s * 0.43, s * 0.74), 2, fill=WHITE)
    rr(d, (s * 0.57, s * 0.26, s * 0.66, s * 0.74), 2, fill=WHITE)


def g_phone(d, s):
    rr(d, (s * 0.30, s * 0.12, s * 0.70, s * 0.88), 8, fill=(10, 14, 28, 240), outline=CYAN, width=3)
    rr(d, (s * 0.36, s * 0.22, s * 0.64, s * 0.72), 3, fill=(30, 70, 92, 255))
    ellipse(d, (s * 0.45, s * 0.77, s * 0.55, s * 0.83), fill=CYAN)


def g_health(d, s):
    rr(d, (s * 0.16, s * 0.16, s * 0.84, s * 0.84), 12, fill=(10, 14, 28, 235), outline=MINT, width=3)
    rr(d, (s * 0.42, s * 0.28, s * 0.58, s * 0.72), 3, fill=MINT)
    rr(d, (s * 0.28, s * 0.42, s * 0.72, s * 0.58), 3, fill=MINT)


def g_armor(d, s):
    poly(d, [(s * 0.5, s * 0.14), (s * 0.82, s * 0.26), (s * 0.78, s * 0.62), (s * 0.5, s * 0.86), (s * 0.22, s * 0.62), (s * 0.18, s * 0.26)], (10, 14, 28, 240))
    poly(d, [(s * 0.5, s * 0.20), (s * 0.76, s * 0.30), (s * 0.73, s * 0.59), (s * 0.5, s * 0.78), (s * 0.27, s * 0.59), (s * 0.24, s * 0.30)], CYAN)
    poly(d, [(s * 0.5, s * 0.30), (s * 0.66, s * 0.36), (s * 0.64, s * 0.56), (s * 0.5, s * 0.68), (s * 0.36, s * 0.56), (s * 0.34, s * 0.36)], (20, 70, 96, 255))


def g_star(d, s):
    star(d, s * 0.5, s * 0.52, s * 0.38, s * 0.16, GOLD)
    star(d, s * 0.5, s * 0.50, s * 0.22, s * 0.09, (255, 240, 180, 255))


def g_star_off(d, s):
    star(d, s * 0.5, s * 0.52, s * 0.38, s * 0.16, (28, 34, 48, 255))
    star(d, s * 0.5, s * 0.52, s * 0.38, s * 0.16, (120, 132, 154, 255))


def g_speed(d, s):
    ellipse(d, (s * 0.14, s * 0.14, s * 0.86, s * 0.86), fill=(10, 14, 28, 235), outline=CYAN, width=3)
    line(d, [(s * 0.5, s * 0.52), (s * 0.70, s * 0.32)], WHITE, 4)
    ellipse(d, (s * 0.44, s * 0.46, s * 0.56, s * 0.58), fill=CORAL)


def g_damage(d, s):
    rr(d, (s * 0.16, s * 0.16, s * 0.84, s * 0.84), 12, fill=(10, 14, 28, 235), outline=CORAL, width=3)
    line(d, [(s * 0.32, s * 0.30), (s * 0.46, s * 0.48), (s * 0.36, s * 0.58), (s * 0.54, s * 0.72)], CORAL, 4)
    line(d, [(s * 0.62, s * 0.28), (s * 0.54, s * 0.44), (s * 0.68, s * 0.54)], GOLD, 3)


def g_car(d, s, color=CYAN):
    rr(d, (s * 0.26, s * 0.14, s * 0.74, s * 0.86), 14, fill=(10, 14, 28, 240), outline=color, width=3)
    rr(d, (s * 0.34, s * 0.28, s * 0.66, s * 0.52), 6, fill=(30, 60, 84, 255))
    rr(d, (s * 0.34, s * 0.58, s * 0.66, s * 0.74), 5, fill=(30, 60, 84, 255))


def g_zone(which):
    def fn(d, s):
        g_car(d, s, DIM)
        if which == "Front":
            rr(d, (s * 0.30, s * 0.16, s * 0.70, s * 0.30), 6, fill=CORAL)
        elif which == "Rear":
            rr(d, (s * 0.30, s * 0.70, s * 0.70, s * 0.84), 6, fill=CORAL)
        elif which == "Left":
            rr(d, (s * 0.28, s * 0.32, s * 0.40, s * 0.68), 5, fill=GOLD)
        elif which == "Right":
            rr(d, (s * 0.60, s * 0.32, s * 0.72, s * 0.68), 5, fill=GOLD)
        else:
            rr(d, (s * 0.40, s * 0.34, s * 0.60, s * 0.66), 6, fill=CORAL)
    return fn


def g_settings(d, s):
    ellipse(d, (s * 0.20, s * 0.20, s * 0.80, s * 0.80), outline=CYAN, width=6)
    ellipse(d, (s * 0.40, s * 0.40, s * 0.60, s * 0.60), fill=CYAN)
    for i in range(8):
        import math
        a = i * math.pi / 4
        x1, y1 = s * 0.5 + math.cos(a) * s * 0.30, s * 0.5 + math.sin(a) * s * 0.30
        x2, y2 = s * 0.5 + math.cos(a) * s * 0.40, s * 0.5 + math.sin(a) * s * 0.40
        line(d, [(x1, y1), (x2, y2)], CYAN, 6)


def g_audio(d, s):
    poly(d, [(s * 0.16, s * 0.40), (s * 0.34, s * 0.40), (s * 0.54, s * 0.22), (s * 0.54, s * 0.78), (s * 0.34, s * 0.60), (s * 0.16, s * 0.60)], CYAN)
    for r in (0.16, 0.26):
        d.arc([int((s * 0.5 - r) * S), int((s * 0.5 - r) * S), int((s * 0.5 + r) * S), int((s * 0.5 + r) * S)], -50, 50, fill=MINT, width=int(4 * S))


def g_controls(d, s):
    rr(d, (s * 0.12, s * 0.30, s * 0.88, s * 0.70), 16, fill=(10, 14, 28, 235), outline=CYAN, width=3)
    ellipse(d, (s * 0.22, s * 0.40, s * 0.42, s * 0.60), fill=CYAN)
    for x, y in ((0.64, 0.44), (0.76, 0.44), (0.70, 0.38), (0.70, 0.50)):
        ellipse(d, (s * x - s * 0.035, s * y - s * 0.035, s * x + s * 0.035, s * y + s * 0.035), fill=GOLD)


def g_resume(d, s):
    poly(d, [(s * 0.34, s * 0.22), (s * 0.76, s * 0.50), (s * 0.34, s * 0.78)], MINT)


def g_mainmenu(d, s):
    for y in (0.28, 0.50, 0.72):
        rr(d, (s * 0.20, s * y - s * 0.05, s * 0.80, s * y + s * 0.05), 4, fill=CYAN)


def g_fist(d, s):
    rr(d, (s * 0.24, s * 0.30, s * 0.76, s * 0.72), 16, fill=(10, 14, 28, 240), outline=CORAL, width=3)
    for x in (0.34, 0.44, 0.54, 0.64):
        rr(d, (s * x, s * 0.24, s * (x + 0.07), s * 0.42), 5, fill=CORAL)


def g_weapon(kind):
    def fn(d, s):
        if kind == "Fists":
            g_fist(d, s)
        elif kind == "Pistol":
            rr(d, (s * 0.20, s * 0.34, s * 0.82, s * 0.50), 5, fill=DIM)
            rr(d, (s * 0.30, s * 0.48, s * 0.44, s * 0.76), 5, fill=DIM)
        else:
            rr(d, (s * 0.12, s * 0.38, s * 0.88, s * 0.52), 5, fill=DIM)
            rr(d, (s * 0.28, s * 0.50, s * 0.42, s * 0.74), 5, fill=DIM)
            rr(d, (s * 0.52, s * 0.50, s * 0.66, s * 0.70), 5, fill=DIM)
    return fn


def g_cash(d, s):
    rr(d, (s * 0.14, s * 0.28, s * 0.86, s * 0.72), 10, fill=(10, 14, 28, 240), outline=MINT, width=3)
    ellipse(d, (s * 0.38, s * 0.38, s * 0.62, s * 0.62), outline=MINT, width=4)


def g_bank(d, s):
    poly(d, [(s * 0.5, s * 0.16), (s * 0.86, s * 0.38), (s * 0.14, s * 0.38)], CYAN)
    for x in (0.26, 0.42, 0.58, 0.74):
        rr(d, (s * x - s * 0.04, s * 0.42, s * x + s * 0.04, s * 0.72), 2, fill=CYAN)
    rr(d, (s * 0.14, s * 0.74, s * 0.86, s * 0.84), 3, fill=CYAN)


def g_arrow(d, s, color=CYAN):
    poly(d, [(s * 0.5, s * 0.18), (s * 0.82, s * 0.62), (s * 0.18, s * 0.62)], color)
    rr(d, (s * 0.38, s * 0.62, s * 0.62, s * 0.82), 4, fill=color)


def g_horn(d, s):
    poly(d, [(s * 0.18, s * 0.40), (s * 0.42, s * 0.40), (s * 0.72, s * 0.22), (s * 0.72, s * 0.78), (s * 0.42, s * 0.60), (s * 0.18, s * 0.60)], GOLD)


def g_handbrake(d, s):
    ellipse(d, (s * 0.20, s * 0.20, s * 0.80, s * 0.80), outline=CORAL, width=6)
    draw = ImageDraw.Draw(Image.new("RGBA", (1, 1)))
    d.arc([int(s * 0.28 * S), int(s * 0.28 * S), int(s * 0.72 * S), int(s * 0.72 * S)], 200, 340, fill=CORAL, width=int(6 * S))
    line(d, [(s * 0.5, s * 0.5), (s * 0.5, s * 0.26)], CORAL, 5)


def g_use(d, s):
    ellipse(d, (s * 0.18, s * 0.18, s * 0.82, s * 0.82), fill=(10, 14, 28, 235), outline=GOLD, width=3)
    line(d, [(s * 0.5, s * 0.30), (s * 0.5, s * 0.70)], GOLD, 5)
    line(d, [(s * 0.30, s * 0.50), (s * 0.70, s * 0.50)], GOLD, 5)


def g_jump(d, s):
    g_arrow(d, s, MINT)


def g_run(d, s):
    line(d, [(s * 0.22, s * 0.72), (s * 0.44, s * 0.42), (s * 0.62, s * 0.58), (s * 0.82, s * 0.26)], CYAN, 6)
    poly(d, [(s * 0.84, s * 0.18), (s * 0.86, s * 0.42), (s * 0.66, s * 0.32)], CYAN)


def g_sprint(d, s):
    for i, x in enumerate((0.24, 0.44, 0.64)):
        line(d, [(s * x, s * 0.28), (s * (x + 0.12), s * 0.5), (s * x, s * 0.72)], GOLD, 6)


def g_aim(d, s):
    ellipse(d, (s * 0.22, s * 0.22, s * 0.78, s * 0.78), outline=CYAN, width=4)
    line(d, [(s * 0.5, s * 0.12), (s * 0.5, s * 0.34)], CYAN, 4)
    line(d, [(s * 0.5, s * 0.66), (s * 0.5, s * 0.88)], CYAN, 4)
    line(d, [(s * 0.12, s * 0.5), (s * 0.34, s * 0.5)], CYAN, 4)
    line(d, [(s * 0.66, s * 0.5), (s * 0.88, s * 0.5)], CYAN, 4)


def g_dodge(d, s):
    line(d, [(s * 0.18, s * 0.50), (s * 0.62, s * 0.50)], CYAN, 6)
    poly(d, [(s * 0.82, s * 0.50), (s * 0.58, s * 0.30), (s * 0.58, s * 0.70)], CYAN)
    line(d, [(s * 0.18, s * 0.30), (s * 0.42, s * 0.30)], DIM, 4)
    line(d, [(s * 0.18, s * 0.70), (s * 0.42, s * 0.70)], DIM, 4)


def g_reload(d, s):
    d.arc([int(s * 0.22 * S), int(s * 0.22 * S), int(s * 0.78 * S), int(s * 0.78 * S)], 30, 300, fill=GOLD, width=int(6 * S))
    poly(d, [(s * 0.78, s * 0.18), (s * 0.86, s * 0.42), (s * 0.62, s * 0.36)], GOLD)


def g_swap(d, s):
    line(d, [(s * 0.20, s * 0.38), (s * 0.78, s * 0.38)], CYAN, 5)
    poly(d, [(s * 0.84, s * 0.38), (s * 0.64, s * 0.24), (s * 0.64, s * 0.52)], CYAN)
    line(d, [(s * 0.80, s * 0.64), (s * 0.22, s * 0.64)], MINT, 5)
    poly(d, [(s * 0.16, s * 0.64), (s * 0.36, s * 0.50), (s * 0.36, s * 0.78)], MINT)


def g_heavy(d, s):
    g_fist(d, s)
    rr(d, (s * 0.16, s * 0.78, s * 0.84, s * 0.86), 4, fill=GOLD)


def g_round(d, s):
    rr(d, (s * 0.06, s * 0.06, s * 0.94, s * 0.94), 28, fill=(12, 16, 30, 150), outline=(255, 255, 255, 46), width=2)
    ellipse(d, (s * 0.10, s * 0.10, s * 0.90, s * 0.90), outline=(255, 255, 255, 22), width=1.5)


def g_pill(d, s):
    rr(d, (s * 0.04, s * 0.12, s * 0.96, s * 0.88), 22, fill=(12, 16, 30, 160), outline=(255, 255, 255, 46), width=2)


def g_panel(d, s):
    rr(d, (s * 0.04, s * 0.06, s * 0.96, s * 0.94), 22, fill=(10, 14, 28, 190), outline=(255, 255, 255, 40), width=2)


ICONS = [
    ("M29IconPause", g_pause), ("M29IconPhone", g_phone), ("M29IconHealth", g_health),
    ("M29IconArmor", g_armor), ("M29IconStar", g_star), ("M29IconStarOff", g_star_off),
    ("M29IconSpeed", g_speed), ("M29IconDamage", g_damage),
    ("M29IconZoneFront", g_zone("Front")), ("M29IconZoneRear", g_zone("Rear")),
    ("M29IconZoneLeft", g_zone("Left")), ("M29IconZoneRight", g_zone("Right")),
    ("M29IconZoneRoof", g_zone("Roof")),
    ("M29IconSettings", g_settings), ("M29IconAudio", g_audio), ("M29IconControls", g_controls),
    ("M29IconResume", g_resume), ("M29IconMainMenu", g_mainmenu),
    ("M29IconPunch", g_fist), ("M29IconHeavy", g_heavy), ("M29IconAim", g_aim),
    ("M29IconDodge", g_dodge), ("M29IconReload", g_reload), ("M29IconSwap", g_swap),
    ("M29IconJump", g_jump), ("M29IconRun", g_run), ("M29IconSprint", g_sprint),
    ("M29IconHorn", g_horn), ("M29IconHandbrake", g_handbrake), ("M29IconUse", g_use),
    ("M29IconCar", g_car), ("M29IconCash", g_cash), ("M29IconBank", g_bank),
    ("M29IconWeaponFists", g_weapon("Fists")), ("M29IconWeaponPistol", g_weapon("Pistol")),
    ("M29IconWeaponShotgun", g_weapon("Shotgun")),
]


def main():
    entries = []
    for name, fn in ICONS:
        entries.append(icon(name, 144, fn))
    entries.append(icon("M29ButtonRound", 144, g_round))
    entries.append(icon("M29ButtonPill", 288, g_pill))
    entries.append(icon("M29PanelGlass", 288, g_panel))
    manifest = {
        "version": "1.19.0",
        "build": 31,
        "scale": 3,
        "generator": "Tools/generate_m29_assets.py (original vector-style HUD art)",
        "count": len(entries),
        "files": entries,
    }
    with open(MANIFEST, "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)
    print("M29 assets:", len(entries), "files")


if __name__ == "__main__":
    main()
