#!/usr/bin/env python3
"""Procedural VFX sprites, decal masks and monochrome UI glyphs (no external art)."""
from __future__ import annotations
import math
import random
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
VFX = ROOT / "art" / "vfx"
UI = ROOT / "art" / "ui"
for d in (VFX, UI):
    d.mkdir(parents=True, exist_ok=True)


def save_mask(name: str, alpha: np.ndarray, brightness: np.ndarray | None = None, folder: Path = VFX,
              premultiply: bool = False) -> None:
    """White/grey tintable mask: RGB is emission intensity, A is coverage.

    Decals use premultiply=True: Godot's Decal emission reads RGB directly and
    ignores alpha, so RGB must be zero outside the mask or the projector shows
    a glowing square.
    """
    h, w = alpha.shape
    if brightness is None:
        brightness = np.ones_like(alpha)
    rgb_values = np.clip(brightness * alpha, 0, 1) if premultiply else np.clip(brightness, 0, 1)
    rgb = (rgb_values * 255).astype(np.uint8)
    a = (np.clip(alpha, 0, 1) * 255).astype(np.uint8)
    arr = np.dstack([rgb, rgb, rgb, a])
    Image.fromarray(arr, "RGBA").save(folder / name)


def radial(size: int, power: float = 2.2) -> np.ndarray:
    y, x = np.mgrid[0:size, 0:size]
    c = (size - 1) / 2
    r = np.sqrt((x - c) ** 2 + (y - c) ** 2) / c
    return np.clip(1 - r, 0, 1) ** power


def make_vfx() -> None:
    n = 256
    r = radial(n, 2.6)
    save_mask("glow.png", r, np.clip(r * 1.7, 0, 1))
    # hot spark with short tapered tail
    y, x = np.mgrid[0:128, 0:128].astype(np.float32) / 127.0
    head = np.exp(-(((x - 0.5) / 0.075) ** 2 + ((y - 0.74) / 0.10) ** 2))
    tail_w = 0.025 + 0.12 * np.clip((0.78 - y), 0, 1) ** 1.4
    tail = np.exp(-((x - 0.5) / tail_w) ** 2) * np.exp(-((y - 0.38) / 0.30) ** 2) * np.clip((0.82 - y) / 0.2, 0, 1)
    spark = np.clip(head + tail * 0.55, 0, 1)
    save_mask("spark.png", spark, np.clip(spark * 1.8, 0, 1))
    # smoke: softened fractal blobs
    rng = np.random.default_rng(3101)
    noise = rng.random((64, 64)).astype(np.float32)
    noise = np.kron(noise, np.ones((4, 4), dtype=np.float32))[:256, :256]
    noise2 = rng.random((16, 16)).astype(np.float32)
    noise2 = np.kron(noise2, np.ones((16, 16), dtype=np.float32))
    cloud = (noise * 0.55 + noise2 * 0.75)
    cloud = Image.fromarray((np.clip(cloud, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(11))
    cloud = np.asarray(cloud).astype(np.float32) / 255.0
    rr = radial(256, 1.5)
    smoke = np.clip((rr * 1.5 - 0.25) * (0.5 + cloud * 1.05), 0, 1)
    save_mask("smoke.png", np.clip(smoke * 0.85, 0, 1), 0.12 + cloud * 0.3)
    # shard: irregular bright rock
    for idx in range(3):
        rr = random.Random(900 + idx)
        ss = 512
        im = Image.new("L", (ss, ss), 0)
        dr = ImageDraw.Draw(im)
        cx, cy = ss / 2, ss / 2
        pts = []
        count = rr.randint(4, 6)
        for k in range(count):
            a = k / count * math.tau + rr.uniform(-0.3, 0.3)
            rad = ss * rr.uniform(0.28, 0.42)
            pts.append((cx + math.cos(a) * rad, cy + math.sin(a) * rad))
        dr.polygon(pts, fill=215)
        dr.line(pts + [pts[0]], fill=255, width=10)
        dr.line([pts[0], (cx + rr.uniform(-60, 60), cy + rr.uniform(-60, 60))], fill=255, width=6)
        im = im.resize((128, 128), Image.Resampling.LANCZOS).filter(ImageFilter.GaussianBlur(0.6))
        a = np.asarray(im).astype(np.float32) / 255
        save_mask(f"shard_{idx + 1}.png", a, np.clip(a * 1.15, 0, 1))
    # crescent slash
    w, h = 512, 256
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    u = (x / (w - 1)) * 2 - 1
    v = (y / (h - 1)) * 2 - 1
    yc = 0.25 - 0.55 * u * u
    width = 0.24 * (1 - u * u) ** 0.55 * (1 + 0.22 * u)
    dist = np.abs(v - yc)
    outer = np.clip((width - dist) / 0.045, 0, 1)
    core = np.exp(-((dist / (width * 0.34 + 1e-4)) ** 2))
    ends = np.clip((1 - np.abs(u)) / 0.08, 0, 1)
    alpha = np.clip(outer * ends, 0, 1)
    bright = 0.55 + 0.45 * core
    save_mask("slash.png", alpha, bright)
    print("VFX sprites:", len(list(VFX.glob("*.png"))))


def crack_mask(size: int, arms: int, thick: int, seed: int, branch: int = 2, core_r: float = 0.035) -> np.ndarray:
    rr = random.Random(seed)
    ss = size * 2
    im = Image.new("L", (ss, ss), 0)
    dr = ImageDraw.Draw(im)
    c = ss / 2

    def arm(x: float, y: float, ang: float, length: float, depth: int, width: float) -> None:
        steps = max(6, int(length / 18))
        px, py = x, y
        for i in range(steps):
            ang += rr.uniform(-0.24, 0.24)
            step = length / steps
            nx, ny = px + math.cos(ang) * step, py + math.sin(ang) * step
            if math.hypot(nx - c, ny - c) > ss * 0.46:
                break
            w = max(1, int(width * (1 - i / steps) + 1))
            dr.line([(px, py), (nx, ny)], fill=245, width=w)
            if depth > 0 and rr.random() < 0.30:
                arm(nx, ny, ang + rr.choice([-1, 1]) * rr.uniform(0.35, 0.9), length * rr.uniform(0.28, 0.5), depth - 1, width * 0.55)
            px, py = nx, ny

    for i in range(arms):
        ang = i / arms * math.tau + rr.uniform(-0.22, 0.22)
        arm(c + rr.uniform(-8, 8), c + rr.uniform(-8, 8), ang, ss * rr.uniform(0.29, 0.45), branch, thick)
    dr.ellipse([c - ss * core_r, c - ss * core_r, c + ss * core_r, c + ss * core_r], fill=255)
    im = im.resize((size, size), Image.Resampling.LANCZOS)
    halo = im.filter(ImageFilter.GaussianBlur(size * 0.012))
    a = np.asarray(im).astype(np.float32) / 255
    b = np.asarray(halo).astype(np.float32) / 255
    return np.clip(np.maximum(a, b * 0.75), 0, 1)


def make_decals() -> None:
    size = 512
    blue = crack_mask(size, 8, 3, 4108, branch=2)
    save_mask("decal_crack_blue.png", blue, 0.55 + 0.45 * blue, premultiply=True)
    orange = crack_mask(size, 7, 6, 7741, branch=2, core_r=0.078)
    save_mask("decal_crack_orange.png", orange, 0.62 + 0.38 * orange, premultiply=True)

    # scorch blob
    rr = np.random.default_rng(88)
    y, x = np.mgrid[0:size, 0:size].astype(np.float32) / (size - 1) - 0.5
    r = np.sqrt(x * x + y * y) * 2
    a = math.tau
    rim = 1 + 0.13 * np.sin(np.arctan2(y, x) * 9 + 0.4) + 0.08 * np.sin(np.arctan2(y, x) * 21)
    d = r / rim
    alpha = np.clip((0.96 - d) / 0.22, 0, 1)
    alpha = alpha * alpha * (3 - 2 * alpha)
    noise = rr.random((32, 32)).astype(np.float32)
    noise = np.kron(noise, np.ones((16, 16), dtype=np.float32))
    noise = np.asarray(Image.fromarray((noise * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(5))).astype(np.float32) / 255
    alpha *= np.clip(0.55 + noise * 0.9, 0, 1)
    save_mask("decal_scorch.png", alpha, 0.35 + 0.5 * noise, premultiply=True)

    # long slash mark
    ss = 1024
    im = Image.new("L", (ss, ss), 0)
    dr = ImageDraw.Draw(im)
    dr.line([(120, 800), (905, 185)], fill=255, width=24)
    dr.line([(170, 820), (940, 210)], fill=180, width=7)
    dr.line([(95, 700), (470, 470)], fill=120, width=4)
    dr.line([(500, 560), (785, 215)], fill=100, width=3)
    rng = random.Random(12)
    for _ in range(55):
        t = rng.uniform(0.05, 0.95)
        bx = 120 + (905 - 120) * t + rng.gauss(0, 26)
        by = 800 + (185 - 800) * t + rng.gauss(0, 26)
        rr2 = rng.uniform(1.5, 5)
        dr.ellipse([bx - rr2, by - rr2, bx + rr2, by + rr2], fill=200)
    im = im.resize((512, 512), Image.Resampling.LANCZOS)
    blur = im.filter(ImageFilter.GaussianBlur(6))
    a = np.asarray(im).astype(np.float32) / 255
    b = np.asarray(blur).astype(np.float32) / 255
    save_mask("decal_slash.png", np.clip(np.maximum(a, b * 0.75), 0, 1), 0.65 + 0.35 * a, premultiply=True)

    # ring impact
    y, x = np.mgrid[0:size, 0:size].astype(np.float32) / (size - 1) - 0.5
    r = np.sqrt(x * x + y * y) * 2
    th_ = np.arctan2(y, x)
    ring_r = 0.77 + 0.035 * np.sin(th_ * 13) + 0.02 * np.sin(th_ * 29 + 1)
    ring = np.exp(-((r - ring_r) / 0.032) ** 2)
    outer = np.clip((r - ring_r - 0.12) / 0.05, 0, 1) * np.clip((0.9 - r) / 0.1, 0, 1)
    save_mask("decal_ring.png", np.clip(ring + outer * 0.38, 0, 1), 0.7 + 0.3 * ring, premultiply=True)

    # crossed sword-rain lines
    im = Image.new("L", (1024, 1024), 0)
    dr = ImageDraw.Draw(im)
    rng = random.Random(71)
    for i in range(11):
        ang = rng.uniform(0.45, 2.25)
        cx, cy = rng.uniform(360, 660), rng.uniform(360, 660)
        length = rng.uniform(280, 430)
        dx, dy = math.cos(ang) * length, math.sin(ang) * length
        dr.line([(cx - dx, cy - dy), (cx + dx, cy + dy)], fill=rng.randint(150, 255), width=rng.randint(5, 11))
    im = im.resize((512, 512), Image.Resampling.LANCZOS)
    blur = im.filter(ImageFilter.GaussianBlur(5))
    a = np.asarray(im).astype(np.float32) / 255
    b = np.asarray(blur).astype(np.float32) / 255
    save_mask("decal_sword_lines.png", np.clip(np.maximum(a, b * 0.8), 0, 1), 0.66 + 0.34 * a, premultiply=True)
    print("Decals:", len(list(VFX.glob("decal_*.png"))))


def glyph(draw_fn, name: str) -> None:
    ss = 256
    im = Image.new("L", (ss, ss), 0)
    dr = ImageDraw.Draw(im)
    draw_fn(dr, ss)
    im = im.resize((128, 128), Image.Resampling.LANCZOS)
    a = np.asarray(im).astype(np.float32) / 255
    save_mask(name, a, np.clip(a * 1.2, 0, 1), UI)


def make_icons() -> None:
    def line(dr, pts, w=13, fill=255):
        dr.line(pts, fill=fill, width=w, joint="curve")
        for p in pts:
            r = w // 2
            dr.ellipse([p[0] - r, p[1] - r, p[0] + r, p[1] + r], fill=fill)

    def sword(dr, s):
        line(dr, [(62, 214), (214, 42)], 16)
        line(dr, [(40, 182), (92, 234)], 14)
        line(dr, [(52, 196), (28, 222)], 16)

    glyph(sword, "icon_blade.png")

    def pistol(dr, s):
        dr.rounded_rectangle([62, 92, 196, 128], 10, fill=255)
        dr.polygon([(90, 125), (142, 125), (120, 200), (85, 200)], fill=255)
        dr.line([(78, 78), (196, 78)], fill=255, width=10)
        dr.ellipse([184, 80, 230, 120], fill=255)

    glyph(pistol, "icon_gun.png")

    def fist(dr, s):
        dr.rounded_rectangle([76, 66, 212, 190], 34, fill=255)
        for i in range(4):
            x = 82 + i * 34
            dr.rounded_rectangle([x, 78, x + 28, 132], 13, fill=0)
        dr.rounded_rectangle([44, 104, 98, 154], 23, fill=255)
        dr.line([(88, 188), (196, 188)], fill=0, width=8)

    glyph(fist, "icon_fist.png")

    def skull(dr, s):
        dr.ellipse([68, 42, 190, 164], fill=255)
        dr.rounded_rectangle([96, 130, 164, 214], 14, fill=255)
        dr.ellipse([94, 94, 128, 132], fill=0)
        dr.ellipse([130, 94, 164, 132], fill=0)
        dr.polygon([(130, 136), (146, 158), (116, 158)], fill=0)

    glyph(skull, "icon_skull.png")

    def shield(dr, s):
        pts = [(128, 34), (206, 62), (206, 128), (128, 224), (50, 128), (50, 62)]
        line(dr, pts + [pts[0]], 13)
        line(dr, [(128, 66), (128, 192)], 10)
        line(dr, [(78, 108), (178, 108)], 10)

    glyph(shield, "icon_shield.png")

    def heart(dr, s):
        dr.ellipse([40, 60, 134, 158], fill=255)
        dr.ellipse([122, 60, 216, 158], fill=255)
        dr.polygon([(52, 132), (128, 216), (204, 132), (128, 160)], fill=255)

    glyph(heart, "icon_heart.png")

    def coin(dr, s):
        dr.ellipse([38, 38, 218, 218], outline=255, width=14)
        dr.polygon([(128, 78), (166, 114), (128, 182), (90, 114)], outline=255, width=11)

    glyph(coin, "icon_coin.png")

    def dodge(dr, s):
        for i in range(3):
            line(dr, [(36 + i * 42, 62), (72 + i * 42, 128), (36 + i * 42, 194)], 12, 255 - i * 50)
        dr.ellipse([176, 82, 226, 132], fill=255)
        line(dr, [(200, 134), (200, 190)], 16)
        line(dr, [(200, 150), (160, 164)], 10)
        line(dr, [(200, 190), (166, 216)], 11)
        line(dr, [(200, 190), (230, 216)], 11)

    glyph(dodge, "icon_dodge.png")

    def lock(dr, s):
        dr.rounded_rectangle([62, 108, 194, 220], 20, fill=255)
        dr.arc([78, 26, 178, 142], 180, 360, fill=255, width=16)
        dr.ellipse([116, 142, 140, 166], fill=0)
        dr.line([(128, 160), (128, 190)], fill=0, width=10)

    glyph(lock, "icon_lock.png")

    def pause(dr, s):
        dr.rounded_rectangle([64, 46, 104, 212], 10, fill=255)
        dr.rounded_rectangle([152, 46, 192, 212], 10, fill=255)

    glyph(pause, "icon_pause.png")

    def gear(dr, s):
        pts = []
        for i in range(32):
            a = i / 32 * math.tau
            r = 220 if (i // 2) % 2 == 0 else 178
            pts.append((128 + math.cos(a) * r * 0.42, 128 + math.sin(a) * r * 0.42))
        dr.polygon(pts, fill=255)
        dr.ellipse([96, 96, 160, 160], fill=0)

    glyph(gear, "icon_gear.png")

    def arrow(dr, s):
        line(dr, [(66, 184), (170, 68)], 16)
        line(dr, [(100, 68), (170, 68), (170, 140)], 16)

    glyph(arrow, "icon_arrow.png")

    def dots(dr, s):
        for i in range(3):
            dr.ellipse([58 + i * 58, 108, 94 + i * 58, 144], fill=255)

    glyph(dots, "icon_more.png")

    # 18 skill glyphs -------------------------------------------------------
    def wrap(cls, idx, fn):
        glyph(fn, f"skill_{cls}_{idx}.png")

    def sw1(d, s):  # three horizontal slashes
        for i, y in enumerate((76, 126, 178)):
            line(d, [(40 + i * 8, y + 22), (190 - i * 8, y - 22)], 11)

    def sw2(d, s):  # rising crescent
        d.arc([52, 28, 236, 220], 195, 336, fill=255, width=18)
        line(d, [(68, 190), (140, 110), (192, 60)], 9)

    def sw3(d, s):  # dash arrow with ghosts
        line(d, [(40, 180), (148, 82)], 17)
        line(d, [(92, 78), (152, 78), (152, 138)], 17)
        for o in (24, 42):
            line(d, [(40 - o, 180 + o), (108 - o, 112 + o)], 5, 130)

    def sw4(d, s):  # whirl rings
        d.arc([46, 28, 212, 212], 10, 160, fill=255, width=15)
        d.arc([54, 60, 204, 200], 190, 345, fill=255, width=13)
        d.ellipse([118, 104, 146, 132], fill=255)

    def sw5(d, s):  # vertical ground cleave
        line(d, [(130, 34), (118, 192)], 17)
        line(d, [(42, 204), (112, 182), (118, 190), (192, 204)], 10)
        line(d, [(66, 228), (196, 228)], 6)

    def sw6(d, s):  # sword rain
        for x, y, h in ((48, 58, 100), (96, 34, 120), (146, 66, 106), (190, 46, 110)):
            line(d, [(x, y), (x + 22, y + h)], 9)
            line(d, [(x - 8, y + h + 8), (x + 26, y + h + 12)], 5)

    for i, fn in enumerate((sw1, sw2, sw3, sw4, sw5, sw6), 1):
        wrap("sword", i, fn)

    def gu1(d, s):  # rapid tracers
        for i in range(3):
            line(d, [(38, 96 + i * 28), (170, 70 + i * 30)], 9)
            line(d, [(178, 67 + i * 30), (194, 66 + i * 30)], 15)

    def gu2(d, s):  # railgun beam
        d.line([(36, 158), (218, 58)], fill=255, width=17)
        d.line([(86, 100), (168, 136)], fill=140, width=4)
        d.line([(52, 174), (70, 60)], fill=100, width=3)

    def gu3(d, s):  # slide scatter
        line(d, [(34, 204), (166, 188)], 12)
        line(d, [(64, 162), (146, 150)], 16)
        for i in range(4):
            line(d, [(160, 140), (216, 68 + i * 28)], 6)

    def gu4(d, s):  # grenade
        d.ellipse([86, 96, 176, 206], outline=255, width=15)
        line(d, [(126, 90), (126, 62), (158, 54)], 11)
        d.arc([150, 36, 222, 108], 250, 70, fill=255, width=9)

    def gu5(d, s):  # rocket
        d.polygon([(52, 180), (62, 122), (124, 112), (206, 48), (186, 152), (130, 178)], fill=255)
        d.ellipse([96, 140, 126, 170], fill=0)
        line(d, [(40, 208), (84, 170)], 8)

    def gu6(d, s):  # orbital barrage
        d.ellipse([74, 18, 182, 126], fill=255)
        d.ellipse([100, 44, 156, 100], fill=0)
        for x in (54, 104, 156):
            line(d, [(x, 134), (x - 8, 200)], 7)
        d.ellipse([42, 196, 100, 242], fill=190)

    for i, fn in enumerate((gu1, gu2, gu3, gu4, gu5, gu6), 1):
        wrap("gun", i, fn)

    def fi1(d, s):  # punch waves
        for i, r in enumerate((48, 80, 112)):
            d.arc([128 - r, 112 - r, 128 + r, 112 + r], 140, 220, fill=255 - i * 35, width=13)
        d.ellipse([150, 78, 202, 130], fill=255)

    def fi2(d, s):  # rising uppercut
        line(d, [(58, 204), (140, 116), (190, 42)], 16)
        line(d, [(102, 50), (190, 38), (202, 122)], 11)

    def fi3(d, s):  # comet
        d.ellipse([162, 68, 214, 120], fill=255)
        for i in range(3):
            line(d, [(52 + i * 22, 176 - i * 20), (136, 100)], 13 - i * 4)

    def fi4(d, s):  # hurricane swirl
        for i, r in enumerate((90, 62, 32)):
            start = 20 + i * 60
            d.arc([128 - r, 130 - r, 128 + r, 130 + r], start, start + 220, fill=255 - i * 40, width=12)

    def fi5(d, s):  # ground shatter
        line(d, [(128, 30), (128, 122)], 18)
        line(d, [(84, 118), (172, 118)], 15)
        for pts in ([(64, 156), (82, 134), (100, 170), (82, 216)], [(160, 134), (190, 160), (168, 190), (146, 168)]):
            line(d, pts, 7)
        line(d, [(80, 196), (176, 196)], 8)

    def fi6(d, s):  # meteor
        d.ellipse([82, 116, 172, 230], fill=255)
        d.ellipse([104, 142, 140, 182], fill=0)
        for i in range(4):
            line(d, [(100 + i * 15, 112), (72 + i * 28, 34)], 9, 220 - i * 30)

    for i, fn in enumerate((fi1, fi2, fi3, fi4, fi5, fi6), 1):
        wrap("fist", i, fn)
    print("UI icons:", len(list(UI.glob("*.png"))))


if __name__ == "__main__":
    make_vfx()
    make_decals()
    make_icons()
    print("VFX textures complete:", len(list(VFX.glob("*.png"))), "files")
