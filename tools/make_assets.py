"""Genera texturas y samples de placeholder para el sandbox."""
import math
import random
import struct
import wave
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TEX = ROOT / "assets" / "textures"
AUD = ROOT / "assets" / "audio"


def write_png_rgba(path: Path, width: int, height: int, pixel) -> None:
    raw = bytearray()
    for y in range(height):
        raw.append(0)
        for x in range(width):
            r, g, b, a = pixel(x, y, width, height)
            raw.extend((r & 255, g & 255, b & 255, a & 255))

    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(bytes(raw), 9))
    png += chunk(b"IEND", b"")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(png)


def write_png(path: Path, width: int, height: int, pixel) -> None:
    raw = bytearray()
    for y in range(height):
        raw.append(0)
        for x in range(width):
            r, g, b = pixel(x, y, width, height)
            raw.extend((r & 255, g & 255, b & 255))

    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(bytes(raw), 9))
    png += chunk(b"IEND", b"")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(png)


def noise(x: int, y: int, seed: int) -> int:
    n = (x * 374761393 + y * 668265263 + seed * 1442695041) & 0xFFFFFFFF
    n = (n ^ (n >> 13)) * 1274126177 & 0xFFFFFFFF
    return n & 255


def road_pixel(kind: str):
    def pixel(x, y, w, h):
        u = x / (w - 1)
        v = y / (h - 1)
        n = noise(x, y, 3) - 128
        base = (48 + n // 9, 50 + n // 10, 54 + n // 9)
        # Bordes blancos a los costados (u cerca de 0 y 1): la calle corre en V.
        if u < 0.06 or u > 0.94:
            return (210, 210, 206)
        if kind == "straight":
            if 0.47 < u < 0.53 and (int(v * 10) % 2 == 0):
                return (214, 186, 64)
        elif kind == "cross":
            if (0.47 < u < 0.53) or (0.47 < v < 0.53):
                if (int((u + v) * 8) % 2 == 0):
                    return (214, 186, 64)
            if abs(u - 0.5) < 0.18 and abs(v - 0.5) < 0.18 and abs(u - 0.5) > 0.08 and abs(v - 0.5) > 0.08:
                return (70, 72, 76)
        elif kind == "curve":
            # Cuarto de arco entre +V y +U (centro del cruce en 0,0 del UV).
            dist = math.sqrt(u * u + v * v)
            if 0.55 < dist < 0.72:
                return (214, 186, 64)
        elif kind == "t":
            if 0.47 < u < 0.53 and v > 0.08:
                if int(v * 10) % 2 == 0:
                    return (214, 186, 64)
            if v < 0.12 and 0.08 < u < 0.92:
                return (214, 186, 64)
        elif kind == "ramp":
            stripe = int(v * 14) % 2 == 0 and 0.2 < u < 0.8
            if stripe:
                return (196, 170, 48)
        elif kind == "bridge":
            if 0.08 < u < 0.16 or 0.84 < u < 0.92:
                return (150, 154, 160)
            if 0.47 < u < 0.53 and int(v * 8) % 2 == 0:
                return (214, 186, 64)
        return base

    return pixel


def sidewalk_pixel(x, y, w, h):
    n = noise(x, y, 9) // 18
    cell = 32
    gx, gy = x % cell, y % cell
    if gx < 2 or gy < 2 or gx == 16 or gy == 16:
        return (128 + n, 126 + n, 120 + n)
    return (176 + n, 172 + n, 162 + n)


def _clamp_rgb(color):
    return tuple(max(0, min(255, int(channel))) for channel in color)


def montevideo_facade(style: int):
    """Una crujía de fachada: revoque, zócalo, ventanas y cornisa.
    v=0 es la vereda (abajo del PNG) y v=1 la cornisa."""
    walls = ((236, 214, 176), (214, 142, 134), (198, 196, 188))
    wall = walls[style]
    shutter = (28, 86, 58)
    glass = (16, 34, 58)
    frame = tuple(max(0, channel - 38) for channel in wall)
    mold = tuple(min(255, channel + 24) for channel in wall)
    bands = {
        0: ((0.08, 0.40, "shop"), (0.50, 0.82, "shutter")),
        1: ((0.07, 0.30, "shop"), (0.36, 0.56, "shutter"), (0.64, 0.84, "shutter")),
        2: ((0.05, 0.22, "shop"), (0.28, 0.44, "window"), (0.50, 0.66, "window"), (0.72, 0.88, "window")),
    }[style]

    def pixel(x, y, w, h):
        u = x / (w - 1)
        v = 1.0 - y / (h - 1)
        grain = noise(x, y, 40 + style) // 28 - 2
        base = _clamp_rgb((wall[0] + grain, wall[1] + grain, wall[2] + grain))
        if v < 0.055:
            return _clamp_rgb((wall[0] - 48, wall[1] - 46, wall[2] - 42))
        if v > 0.955 or (0.90 < v < 0.925):
            return mold
        if style == 2 and (u < 0.07 or u > 0.93):
            block = int(v * 14)
            if block % 2 == 0:
                return mold
            return frame
        if u < 0.045 or u > 0.955:
            return mold
        for v0, v1, kind in bands:
            if v0 - 0.02 < v < v0 or v1 < v < v1 + 0.02:
                return mold
            if not (v0 < v < v1 and 0.16 < u < 0.84):
                continue
            if u < 0.22 or u > 0.78 or v < v0 + 0.03 or v > v1 - 0.03:
                return frame
            if kind == "shop":
                opening = (v - v0) / (v1 - v0)
                if opening > 0.78:
                    return _clamp_rgb((glass[0] + 12, glass[1] + 18, glass[2] + 22))
                return (26, 30, 36)
            if kind == "shutter" and (u < 0.36 or u > 0.64):
                return shutter
            if abs(u - 0.5) < 0.025 or abs(v - (v0 + v1) * 0.5) < 0.012:
                return frame
            shade = 18 if u > 0.62 else 0
            return _clamp_rgb((glass[0] + shade, glass[1] + shade, glass[2] + shade + 8))
        return base

    return pixel


def azotea_pixel(x, y, w, h):
    n = noise(x, y, 11) // 22
    cell = 32
    gx, gy = x % cell, y % cell
    if gx < 2 or gy < 2:
        return (118 + n, 112 + n, 102 + n)
    if (gx + gy) % 17 == 0:
        return (168 + n, 140 + n, 112 + n)
    return (186 + n, 178 + n, 164 + n)


def asphalt_pixel(x, y, w, h):
    n = noise(x, y, 5)
    grain = (n % 17) - 8
    patch = noise(x // 8, y // 8, 6) // 28
    return (58 + grain - patch, 60 + grain - patch, 64 + grain - patch)


def grass_pixel(x, y, w, h):
    n = noise(x, y, 12)
    tuft = 16 if n % 11 == 0 else 0
    shade = (n % 13) - 6
    return (78 + shade, 118 + shade + tuft, 62 + shade)


def path_pixel(x, y, w, h):
    n = noise(x, y, 15)
    cell = 16
    gx, gy = x % cell, y % cell
    joint = 10 if gx < 1 or gy < 1 else 0
    grain = (n % 11) - 5
    return (168 + grain - joint, 154 + grain - joint, 126 + grain - joint)


def write_ground() -> None:
    write_png(TEX / "asphalt.png", 128, 128, asphalt_pixel)
    write_png(TEX / "grass.png", 128, 128, grass_pixel)
    write_png(TEX / "path.png", 128, 128, path_pixel)
    print("suelo ok")


def write_city() -> None:
    write_png(TEX / "sidewalk.png", 128, 128, sidewalk_pixel)
    write_png(TEX / "roof.png", 128, 128, azotea_pixel)
    for style, name in ((0, "facade_a.png"), (1, "facade_b.png"), (2, "facade_c.png")):
        write_png(TEX / name, 128, 512, montevideo_facade(style))
    print("fachadas montevideo ok")


def facade_pixel(style: int):
    palettes = (
        ((150, 112, 86), (58, 78, 92)),
        ((118, 122, 130), (72, 86, 64)),
        ((132, 96, 92), (86, 64, 58)),
    )
    wall, window = palettes[style]

    def pixel(x, y, w, h):
        n = noise(x, y, 20 + style) // 18
        col = 4
        row = 6
        cw, ch = w // col, h // row
        gx, gy = x % cw, y % ch
        margin_x, margin_y = cw // 5, ch // 5
        if margin_x < gx < cw - margin_x and margin_y < gy < ch - margin_y and gy < ch * 0.72:
            return window
        return (wall[0] + n, wall[1] + n, wall[2] + n)

    return pixel


def roof_pixel(x, y, w, h):
    n = noise(x, y, 4) // 14
    u = x / w
    v = y / h
    if 0.15 < u < 0.85 and 0.15 < v < 0.85 and (int(u * 8) + int(v * 8)) % 2 == 0:
        return (92 + n, 94 + n, 98 + n)
    return (70 + n, 68 + n, 66 + n)


def car_paint_pixel(x, y, w, h):
    u = x / (w - 1)
    v = y / (h - 1)
    n = noise(x, y, 17) // 30
    if u < 0.5 and v < 0.5:
        lu = u / 0.5
        lv = v / 0.5
        base = 214
        if 0.40 < lv < 0.48:
            base = 164
        if abs(lu - 0.36) < 0.012 or abs(lu - 0.68) < 0.012:
            base = 142
        return (base + n, base + n, min(255, base + 6 + n))
    if v < 0.5:
        lu = (u - 0.5) / 0.5
        base = 232
        if abs(lu - 0.5) < 0.06:
            base = 246
        return (base + n, base + n, base + n)
    base = 198 + n
    return (base, base, base)


def car_glass_pixel(x, y, w, h):
    v = y / (h - 1)
    shade = int(28 + (1.0 - v) * 70)
    band = 18 if 0.08 < v < 0.16 else 0
    return (shade, shade + 24, min(255, shade + 48 + band))


def car_tire_pixel(x, y, w, h):
    u = x / (w - 1)
    v = y / (h - 1)
    groove = int(u * 18) % 2 == 0
    if v < 0.12 or v > 0.88:
        return (46, 46, 48)
    if groove:
        return (18, 18, 20)
    return (28, 28, 30)


def car_rim_pixel(x, y, w, h):
    u = x / (w - 1) * 2.0 - 1.0
    v = y / (h - 1) * 2.0 - 1.0
    radius = math.sqrt(u * u + v * v)
    if radius > 1.0:
        return (210, 210, 210)
    angle = math.atan2(v, u)
    spoke = abs((angle + math.pi) % (math.pi / 3.0) - math.pi / 6.0) < 0.16
    if radius < 0.16:
        return (48, 50, 54)
    if spoke or radius > 0.78:
        return (186, 190, 196)
    return (62, 66, 72)


def car_trim_pixel(x, y, w, h):
    n = noise(x, y, 23) // 22
    return (28 + n, 30 + n, 34 + n)


def vehicle_pixel(x, y, w, h):
    n = noise(x, y, 11) // 20
    u = x / w
    v = y / h
    if 0.35 < v < 0.62 and 0.12 < u < 0.88:
        return (170, 196, 210)
    if int(u * 7) % 2 == 0 and v > 0.78:
        return (40, 40, 44)
    return (186 + n, 64, 48)


def figure_skin_pixel(x, y, w, h):
    u = x / (w - 1)
    v = y / (h - 1)
    n = noise(x, y, 8) // 30
    skin = (210 + n, 164 + n // 2, 130)
    if not (0.18 < u < 0.82 and 0.08 < v < 0.94):
        return skin
    pupil = (0.30 < v < 0.38) and (0.34 < u < 0.42 or 0.58 < u < 0.66)
    eye = (0.28 < v < 0.42) and (0.30 < u < 0.46 or 0.54 < u < 0.70)
    brow = (0.24 < v < 0.29) and (0.28 < u < 0.48 or 0.52 < u < 0.72)
    mouth = (0.62 < v < 0.68) and (0.40 < u < 0.60)
    if pupil:
        return (24, 28, 34)
    if eye:
        return (242, 242, 244)
    if brow:
        return (64, 42, 32)
    if mouth:
        return (158, 72, 70)
    return skin


def figure_cloth_pixel(x, y, w, h):
    u = x / (w - 1)
    v = y / (h - 1)
    n = noise(x, y, 12) // 26
    if u < 0.5:
        lv = v / 0.5 if v < 0.5 else v
        base = 228
        if v < 0.5 and 0.08 < (v / 0.5) < 0.16:
            base = 186
        if v < 0.5 and abs(u / 0.5 - 0.5) < 0.035:
            base = 198
        return (base + n, base + n, base + 4 + n)
    base = (46 + n, 62 + n, 92 + n)
    if v > 0.82:
        base = (28 + n, 30 + n, 36 + n)
    return base


def figure_hair_pixel(x, y, w, h):
    n = noise(x, y, 15) // 18
    return (42 + n, 28 + n // 2, 20)


def figure_shoe_pixel(x, y, w, h):
    v = y / (h - 1)
    n = noise(x, y, 19) // 24
    if v > 0.72:
        return (70 + n, 70 + n, 74 + n)
    return (24 + n, 24 + n, 28 + n)


def gun_metal_pixel(x, y, w, h):
    u = x / (w - 1)
    v = y / (h - 1)
    n = noise(x, y, 11) // 28
    base = 168 + n
    if int(y / 2) % 2 == 0:
        base -= 10
    if abs(u - 0.18) < 0.012 or abs(u - 0.5) < 0.015 or abs(u - 0.82) < 0.012:
        base -= 36
    if abs(u - 0.5) < 0.04 and abs(v - 0.5) < 0.04:
        base -= 28
    return (base, base + 3, base + 8)


def gun_grip_pixel(x, y, w, h):
    n = noise(x, y, 17) // 22
    hatch = (x // 3 + y // 3) % 2 == 0
    base = 48 if hatch else 28
    return (base + n, base - 4 + n, base - 8 + n)


def tracer_pixel(x, y, w, h):
    v = abs(y / (h - 1) - 0.5) * 2.0
    core = max(0.0, 1.0 - v * v)
    heat = x / (w - 1)
    r = int(255 * core)
    g = int((210 + 40 * heat) * core)
    b = int(90 * core)
    return (r, g, b, int(255 * core))


def muzzle_flash_pixel(x, y, w, h):
    u = x / (w - 1) - 0.5
    v = y / (h - 1) - 0.5
    dist = math.sqrt(u * u + v * v) * 2.0
    arm = min(abs(u), abs(v)) * 8.0
    core = max(0.0, 1.0 - dist)
    star = max(0.0, 1.0 - arm) * max(0.0, 1.0 - dist * 0.65)
    glow = max(core, star * 0.85)
    return (255, int(210 + 40 * core), int(120 + 80 * core), int(255 * glow))


def impact_mark_pixel(x, y, w, h):
    u = x / (w - 1) - 0.5
    v = y / (h - 1) - 0.5
    dist = math.sqrt(u * u + v * v) * 2.0
    n = noise(x, y, 23) / 255.0
    ring = 1.0 if 0.28 < dist < 0.62 else 0.0
    soot = max(0.0, 1.0 - abs(dist - 0.42) * 3.2) * (0.55 + n * 0.45)
    alpha = max(ring * 0.85, soot * 0.7)
    if dist < 0.12:
        alpha = 0.95
        return (28, 24, 20, int(255 * alpha))
    shade = int(36 + n * 24)
    return (shade, shade - 4, shade - 8, int(255 * alpha))


def pawn_pixel(x, y, w, h):
    n = noise(x, y, 6) // 22
    v = y / h
    if v < 0.28:
        return (214, 176, 140)
    if v < 0.55:
        return (46 + n, 110 + n, 150)
    return (42 + n, 48 + n, 64)


def write_wav(path: Path, frames, rate: int = 22050) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "w") as handle:
        handle.setnchannels(1)
        handle.setsampwidth(2)
        handle.setframerate(rate)
        handle.writeframes(b"".join(struct.pack("<h", max(-32767, min(32767, int(s)))) for s in frames))


def main() -> None:
    size = 256
    write_city()
    # Las calzadas siguen siendo Kenney (CC0). Ver assets/textures/CREDITS.txt
    write_png(TEX / "vehicle.png", 128, 128, vehicle_pixel)
    write_png(TEX / "car_paint.png", size, size, car_paint_pixel)
    write_png(TEX / "car_glass.png", 128, 128, car_glass_pixel)
    write_png(TEX / "car_tire.png", 128, 64, car_tire_pixel)
    write_png(TEX / "car_rim.png", 128, 128, car_rim_pixel)
    write_png(TEX / "car_trim.png", 64, 64, car_trim_pixel)
    write_png(TEX / "pawn.png", 128, 128, pawn_pixel)
    write_png(TEX / "figure_skin.png", 128, 128, figure_skin_pixel)
    write_png(TEX / "figure_cloth.png", 256, 256, figure_cloth_pixel)
    write_png(TEX / "figure_hair.png", 64, 64, figure_hair_pixel)
    write_png(TEX / "figure_shoe.png", 64, 64, figure_shoe_pixel)
    write_png(TEX / "gun_metal.png", 128, 128, gun_metal_pixel)
    write_png(TEX / "gun_grip.png", 64, 64, gun_grip_pixel)
    write_png_rgba(TEX / "tracer.png", 64, 16, tracer_pixel)
    write_png_rgba(TEX / "muzzle_flash.png", 64, 64, muzzle_flash_pixel)
    write_png_rgba(TEX / "impact_mark.png", 64, 64, impact_mark_pixel)

    rate = 22050
    rng = random.Random(4)
    gun = []
    for i in range(int(rate * 0.09)):
        t = i / rate
        env = math.exp(-t * 38.0)
        gun.append(rng.uniform(-1, 1) * 18000 * env)
    write_wav(AUD / "gunshot.wav", gun, rate)

    impact = []
    for i in range(int(rate * 0.16)):
        t = i / rate
        env = math.exp(-t * 18.0)
        tone = math.sin(2 * math.pi * 90 * t) * 0.35
        impact.append((rng.uniform(-1, 1) * 0.65 + tone) * 20000 * env)
    write_wav(AUD / "impact.wav", impact, rate)

    engine = []
    for i in range(int(rate * 0.4)):
        t = i / rate
        saw = 2.0 * ((t * 55.0) % 1.0) - 1.0
        square = 1.0 if math.sin(2 * math.pi * 55.0 * t) > 0 else -1.0
        engine.append((saw * 0.45 + square * 0.15) * 9000)
    write_wav(AUD / "engine.wav", engine, rate)
    print("assets ok")


if __name__ == "__main__":
    main()
