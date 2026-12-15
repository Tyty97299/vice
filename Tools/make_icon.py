#!/usr/bin/env python3
"""Draws the Vice app icon with no third-party dependencies.

Usage:  python3 Tools/make_icon.py

Writes a 1024x1024 opaque PNG to
Vice/Assets.xcassets/AppIcon.appiconset/AppIcon1024.png.

The art is generated from code so the repository stays light and every pixel
is original to this project: a striped retro sun over a neon ocean, with two
palm silhouettes framing the scene.
"""
import math
import os
import struct
import zlib

SIZE = 1024
OUT_PATH = os.path.join(
    os.path.dirname(os.path.abspath(__file__)),
    "..",
    "Vice",
    "Assets.xcassets",
    "AppIcon.appiconset",
    "AppIcon1024.png",
)

HORIZON = 660.0
SUN_X = 512.0
SUN_Y = 420.0
SUN_R = 222.0

SKY_STOPS = [
    (0.000, (11, 7, 40)),
    (0.200, (37, 12, 86)),
    (0.390, (98, 18, 121)),
    (0.535, (208, 40, 119)),
    (0.612, (250, 88, 104)),
    (0.6445, (255, 141, 62)),
    (0.655, (255, 161, 84)),
]

OCEAN_STOPS = [
    (0.000, (255, 126, 98)),
    (0.140, (190, 47, 110)),
    (0.420, (69, 24, 104)),
    (0.760, (22, 14, 62)),
    (1.000, (8, 7, 34)),
]

SUN_STOPS = [
    (0.00, (255, 240, 138)),
    (0.42, (255, 182, 96)),
    (0.76, (255, 100, 116)),
    (1.00, (255, 62, 128)),
]

# Horizontal cut bands in the lower half of the sun. Each tuple is
# (fade-in start, fade-in end, fade-out start, fade-out end) in units of the
# sun radius below the sun centre.
SUN_BANDS = [
    (0.20, 0.245, 0.300, 0.345),
    (0.41, 0.460, 0.530, 0.580),
    (0.63, 0.690, 0.790, 0.850),
    (0.90, 0.950, 1.100, 1.150),
]


def clamp(value, low=0.0, high=1.0):
    if value < low:
        return low
    if value > high:
        return high
    return value


def smoothstep(edge0, edge1, value):
    if edge0 == edge1:
        return 0.0 if value < edge0 else 1.0
    t = clamp((value - edge0) / (edge1 - edge0))
    return t * t * (3.0 - 2.0 * t)


def mix(a, b, t):
    return a + (b - a) * t


def mix3(a, b, t):
    return (mix(a[0], b[0], t), mix(a[1], b[1], t), mix(a[2], b[2], t))


def gradient(stops, t):
    if t <= stops[0][0]:
        return stops[0][1]
    for index in range(1, len(stops)):
        t0, c0 = stops[index - 1]
        t1, c1 = stops[index]
        if t <= t1:
            return mix3(c0, c1, (t - t0) / (t1 - t0))
    return stops[-1][1]


def draw_scene():
    buffer = bytearray(SIZE * SIZE * 3)
    sin = math.sin
    exp = math.exp
    sqrt = math.sqrt

    for y in range(SIZE):
        py = y + 0.5
        t = py / SIZE
        below_horizon = py >= HORIZON
        if below_horizon:
            depth_ocean = clamp((py - HORIZON) / (SIZE - HORIZON))
            base = gradient(OCEAN_STOPS, depth_ocean)
        else:
            depth_ocean = 0.0
            base = gradient(SKY_STOPS, t)
        base_r, base_g, base_b = base
        horizon_glow = exp(-((py - HORIZON) / 13.0) ** 2) * 0.38

        row_offset = y * SIZE * 3
        for x in range(SIZE):
            px = x + 0.5
            r = base_r
            g = base_g
            b = base_b

            if not below_horizon:
                dxs = px - SUN_X
                dys = py - SUN_Y
                dist = sqrt(dxs * dxs + dys * dys)

                if dist > SUN_R - 1.0:
                    halo = exp(-max(dist - SUN_R, 0.0) / 82.0) * 0.34
                    r += 255.0 * halo * 0.95
                    g += 150.0 * halo * 0.55
                    b += 80.0 * halo * 0.25

                if dist < SUN_R + 1.2:
                    disc_alpha = smoothstep(SUN_R + 1.0, SUN_R - 1.0, dist)
                    depth = dys / SUN_R
                    gap = 0.0
                    if depth > 0.18:
                        for a0, a1, b0, b1 in SUN_BANDS:
                            gap += smoothstep(a0, a1, depth) * (1.0 - smoothstep(b0, b1, depth))
                    alpha = disc_alpha * (1.0 - clamp(gap))
                    if alpha > 0.001:
                        sun_col = gradient(SUN_STOPS, clamp((dys + SUN_R) / (2.0 * SUN_R)))
                        r = mix(r, sun_col[0], alpha)
                        g = mix(g, sun_col[1], alpha)
                        b = mix(b, sun_col[2], alpha)
            else:
                # Thin cyan and pink ripples across the water.
                wave = sin(py * 0.105 + sin(px * 0.011 + py * 0.017) * 2.4)
                if wave > 0.76:
                    wave_alpha = smoothstep(0.76, 0.995, wave) * (0.08 + 0.20 * depth_ocean)
                    r += 78.0 * wave_alpha
                    g += 148.0 * wave_alpha
                    b += 176.0 * wave_alpha

                # Broken sun reflection path on the water.
                half_width = 22.0 + 150.0 * (depth_ocean ** 0.9)
                column = 1.0 - smoothstep(half_width - 16.0, half_width + 14.0, abs(px - SUN_X))
                if column > 0.001:
                    stripe = 0.5 + 0.5 * sin(py * 0.29 + sin(px * 0.047 + py * 0.031) * 1.6)
                    breaks = smoothstep(0.30, 0.62, stripe)
                    fade = (1.0 - depth_ocean) ** 0.55
                    reflection_alpha = column * breaks * (0.90 * fade + 0.08)
                    if reflection_alpha > 0.001:
                        reflection_t = clamp(depth_ocean * 1.25)
                        rr = 255.0
                        rg = mix(224.0, 112.0, reflection_t)
                        rb = mix(128.0, 134.0, reflection_t)
                        r = mix(r, rr, reflection_alpha)
                        g = mix(g, rg, reflection_alpha)
                        b = mix(b, rb, reflection_alpha)

            # Warm glow at the horizon line.
            r += 255.0 * horizon_glow * 0.90
            g += 160.0 * horizon_glow * 0.55
            b += 90.0 * horizon_glow * 0.30

            # Dark foreground strip that the palms grow from.
            if y > 936:
                land_top = (977.0 + 9.0 * sin(x * 0.0065 + 0.5)
                            + 4.0 * sin(x * 0.021 + 1.3))
                land_alpha = smoothstep(land_top - 1.0, land_top + 1.0, py)
                if land_alpha > 0.001:
                    r = mix(r, 6.0, land_alpha)
                    g = mix(g, 4.0, land_alpha)
                    b = mix(b, 21.0, land_alpha)

            # Gentle vignette keeps the eye on the sun.
            dxn = (px - 512.0) / 512.0
            dyn = (py - 512.0) / 512.0
            vignette = 1.0 - 0.20 * clamp((dxn * dxn + dyn * dyn) * 0.72)
            r *= vignette
            g *= vignette
            b *= vignette

            index = row_offset + x * 3
            buffer[index] = int(clamp(r, 0.0, 255.0) + 0.5)
            buffer[index + 1] = int(clamp(g, 0.0, 255.0) + 0.5)
            buffer[index + 2] = int(clamp(b, 0.0, 255.0) + 0.5)
    return buffer


# MARK: - Palm silhouettes (rendered through a 2x supersampled coverage mask)

FRONDS = [
    ((-330.0, 95.0), (-190.0, -110.0), 36.0),
    ((-275.0, -85.0), (-160.0, -160.0), 38.0),
    ((-140.0, -225.0), (-90.0, -195.0), 35.0),
    ((15.0, -252.0), (5.0, -205.0), 33.0),
    ((160.0, -205.0), (105.0, -185.0), 35.0),
    ((282.0, -65.0), (165.0, -148.0), 37.0),
    ((306.0, 95.0), (185.0, -95.0), 36.0),
    ((155.0, 148.0), (150.0, -35.0), 29.0),
    ((-95.0, 165.0), (-105.0, -20.0), 28.0),
]

FROND_SAMPLES = 24


def quadratic(p0, p1, p2, t):
    u = 1.0 - t
    x = u * u * p0[0] + 2.0 * u * t * p1[0] + t * t * p2[0]
    y = u * u * p0[1] + 2.0 * u * t * p1[1] + t * t * p2[1]
    dx = 2.0 * u * (p1[0] - p0[0]) + 2.0 * t * (p2[0] - p1[0])
    dy = 2.0 * u * (p1[1] - p0[1]) + 2.0 * t * (p2[1] - p1[1])
    return x, y, dx, dy


def make_palm_polygons(base_x, base_y, scale, direction):
    """Returns polygons for one palm. direction is +1 inward to the right,
    -1 inward to the left. Local x is inward, local y is down."""
    polygons = []

    def to_world(x, y):
        return (base_x + direction * x * scale, base_y + y * scale)

    # Curved, tapered trunk from (0, 0) to the crown at (80, -650).
    p0 = (0.0, 0.0)
    p1 = (16.0, -330.0)
    p2 = (80.0, -650.0)
    left_edge = []
    right_edge = []
    samples = 30
    for index in range(samples + 1):
        t = index / samples
        x, y, dx, dy = quadratic(p0, p1, p2, t)
        length = max(math.hypot(dx, dy), 0.0001)
        nx = dy / length
        ny = -dx / length
        half_width = 31.0 * ((1.0 - t) ** 1.3) + 11.0
        left_edge.append(to_world(x + nx * half_width, y + ny * half_width))
        right_edge.append(to_world(x - nx * half_width, y - ny * half_width))
    polygons.append(left_edge + list(reversed(right_edge)))

    crown_x, crown_y = p2

    # Drooping palm fronds.
    for (tip_x, tip_y), (ctrl_x, ctrl_y), max_width in FRONDS:
        f0 = (crown_x, crown_y)
        f1 = (crown_x + ctrl_x, crown_y + ctrl_y)
        f2 = (crown_x + tip_x, crown_y + tip_y)
        top_edge = []
        bottom_edge = []
        for index in range(FROND_SAMPLES + 1):
            t = index / FROND_SAMPLES
            x, y, dx, dy = quadratic(f0, f1, f2, t)
            length = max(math.hypot(dx, dy), 0.0001)
            nx = dy / length
            ny = -dx / length
            half_width = max_width * (math.sin(math.pi * t) ** 0.72) * (1.0 - 0.22 * t)
            top_edge.append(to_world(x + nx * half_width, y + ny * half_width))
            bottom_edge.append(to_world(x - nx * half_width, y - ny * half_width))
        polygons.append(top_edge + list(reversed(bottom_edge)))

    # A small cluster of coconuts under the crown.
    for cx, cy, radius in [(-16.0, 18.0, 17.0), (17.0, 21.0, 18.0), (1.0, 36.0, 15.0)]:
        circle = []
        for index in range(28):
            angle = 2.0 * math.pi * index / 28.0
            circle.append(to_world(crown_x + cx + math.cos(angle) * radius,
                                   crown_y + cy + math.sin(angle) * radius))
        polygons.append(circle)

    return polygons


def rasterize_polygon(mask, width, height, supersample, points):
    scaled = [(x * supersample, y * supersample) for x, y in points]
    count = len(scaled)
    y_values = [point[1] for point in scaled]
    y_min = max(0, int(math.floor(min(y_values))))
    y_max = min(height - 1, int(math.ceil(max(y_values))))

    for sy in range(y_min, y_max + 1):
        sample_y = sy + 0.5
        intersections = []
        for index in range(count):
            x0, y0 = scaled[index]
            x1, y1 = scaled[(index + 1) % count]
            if (y0 <= sample_y < y1) or (y1 <= sample_y < y0):
                t = (sample_y - y0) / (y1 - y0)
                intersections.append(x0 + t * (x1 - x0))
        if not intersections:
            continue
        intersections.sort()
        row_offset = sy * width
        for pair in range(0, len(intersections) - 1, 2):
            x_start = max(0, int(math.ceil(intersections[pair] - 0.5)))
            x_end = min(width, int(math.ceil(intersections[pair + 1] - 0.5)))
            if x_end > x_start:
                mask[row_offset + x_start:row_offset + x_end] = b"\x01" * (x_end - x_start)


def composite_palms(buffer):
    supersample = 2
    mask_width = SIZE * supersample
    mask_height = SIZE * supersample
    mask = bytearray(mask_width * mask_height)

    palms = [
        make_palm_polygons(112.0, 1018.0, 1.00, +1.0),
        make_palm_polygons(916.0, 1018.0, 0.86, -1.0),
    ]
    for palm in palms:
        for polygon in palm:
            rasterize_polygon(mask, mask_width, mask_height, supersample, polygon)

    # Downsample the coverage mask and paint the silhouettes with a subtle
    # indigo-to-near-black vertical gradient.
    top_color = (24.0, 11.0, 58.0)
    bottom_color = (6.0, 4.0, 20.0)
    for y in range(SIZE):
        color = mix3(top_color, bottom_color, clamp(y / SIZE))
        row0 = (2 * y) * mask_width
        row1 = row0 + mask_width
        out_row = y * SIZE * 3
        for x in range(SIZE):
            sx = 2 * x
            coverage = (mask[row0 + sx] + mask[row0 + sx + 1]
                        + mask[row1 + sx] + mask[row1 + sx + 1])
            if coverage == 0:
                continue
            alpha = coverage * 0.25
            index = out_row + x * 3
            buffer[index] = int(buffer[index] * (1.0 - alpha) + color[0] * alpha + 0.5)
            buffer[index + 1] = int(buffer[index + 1] * (1.0 - alpha) + color[1] * alpha + 0.5)
            buffer[index + 2] = int(buffer[index + 2] * (1.0 - alpha) + color[2] * alpha + 0.5)


def write_png(path, width, height, rgb_buffer):
    stride = width * 3
    raw = bytearray()
    for y in range(height):
        raw.append(0)
        raw.extend(rgb_buffer[y * stride:(y + 1) * stride])

    def chunk(tag, data):
        body = tag + data
        return (struct.pack(">I", len(data)) + body
                + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF))

    header = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    png = (b"\x89PNG\r\n\x1a\n"
           + chunk(b"IHDR", header)
           + chunk(b"IDAT", zlib.compress(bytes(raw), 9))
           + chunk(b"IEND", b""))
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as handle:
        handle.write(png)
    return len(png)


def main():
    buffer = draw_scene()
    composite_palms(buffer)
    size = write_png(OUT_PATH, SIZE, SIZE, buffer)
    print("Wrote %s (%d bytes)" % (os.path.relpath(OUT_PATH), size))


if __name__ == "__main__":
    main()
