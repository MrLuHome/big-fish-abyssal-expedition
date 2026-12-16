#!/usr/bin/env python3
"""Generate the 2.5D DeepSeek whale-maid player sprites from the supplied reference.

The user-supplied reference (art/player/reference.webp, 552x716) is background-
keyed into a transparent 600x690 sprite, then three class outfits are drawn on
top with Pillow at 3x supersampling:

  - chibi_sword.png : reference maid outfit + frost sword (blue/ice)
  - chibi_gun.png   : amber bows / emblem + brass goggles + twin star blasters
  - chibi_fist.png  : flame bows / emblem + huge lava boxing gloves

Run:  python3 tools/generate_chibi_sprites.py
"""
from __future__ import annotations

import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "art" / "player"
REF = OUT / "reference.webp"
S = 3  # supersampling for hand-drawn props
W, H = 600, 690
FOOT_X = 300  # optical centre used by FishRig
BASE_OFFSET = (36, 10)
BASE_SIZE = (528, 680)


# ─── Base cutout ────────────────────────────────────────────────────────────
def build_base() -> Image.Image:
    ref = Image.open(REF).convert("RGB")
    a = np.asarray(ref).astype(np.float32)
    bg = np.array([49, 58, 75], dtype=np.float32)
    dist = np.sqrt(((a - bg) ** 2).sum(axis=2))
    alpha = np.clip((dist - 5.0) / 28.0, 0.0, 1.0)
    # The source screenshot has a video play-button overlay in the top-right
    # corner; it is pure background area, so clear it from the alpha mask.
    alpha[:70, 460:] = 0.0
    out = a.copy()
    for c in range(3):
        out[..., c] = (a[..., c] - bg[c]) / np.maximum(alpha, 0.06)
    rgba = np.dstack([np.clip(out, 0, 255), alpha * 255.0]).astype(np.uint8)
    cut = Image.fromarray(rgba, "RGBA")
    bbox = cut.getbbox()
    cut = cut.crop(bbox)
    if cut.size != BASE_SIZE:
        cut = cut.resize(BASE_SIZE, Image.Resampling.LANCZOS)
    base = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    base.alpha_composite(cut, BASE_OFFSET)
    return base


# ─── Recolour helpers ───────────────────────────────────────────────────────
def _hsv(rgb: np.ndarray) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    mx = np.max(rgb, axis=-1)
    mn = np.min(rgb, axis=-1)
    delta = mx - mn
    hue = np.zeros_like(mx)
    nz = delta > 1e-6
    rm = nz & (mx == r)
    gm = nz & (mx == g) & ~rm
    bm = nz & (mx == b) & ~rm & ~gm
    hue[rm] = ((g - b)[rm] / delta[rm]) % 6.0
    hue[gm] = (b - r)[gm] / delta[gm] + 2.0
    hue[bm] = (r - g)[bm] / delta[bm] + 4.0
    hue = hue / 6.0
    sat = np.where(mx > 1e-6, delta / np.maximum(mx, 1e-6), 0.0)
    val = mx
    return hue, sat, val


def _gradient_map(t: np.ndarray, stops: list[tuple[float, tuple[int, int, int]]]) -> np.ndarray:
    t = np.clip(t, 0.0, 1.0)
    out = np.zeros(t.shape + (3,), dtype=np.float32)
    for i in range(len(stops) - 1):
        a, ca = stops[i]
        b, cb = stops[i + 1]
        sel = (t >= a) & (t <= b)
        if not sel.any():
            continue
        k = ((t[sel] - a) / max(b - a, 1e-6))[:, None]
        out[sel] = np.array(ca, np.float32) * (1 - k) + np.array(cb, np.float32) * k
    return out


def recolor_blue(base: Image.Image, boxes: list[tuple[int, int, int, int]],
                 stops: list[tuple[float, tuple[int, int, int]]]) -> None:
    """Recolour saturated blue cloth/enamel pixels inside boxes, preserving shading."""
    arr = np.asarray(base).astype(np.float32) / 255.0
    rgb = arr[..., :3]
    alpha = arr[..., 3]
    hue, sat, val = _hsv(rgb)
    # Reference blue: hue 0.52..0.74, decent brightness, saturated. The dark
    # hair is much darker (value low) and mostly excluded.
    blue = ((hue > 0.50) & (hue < 0.76) & (sat > 0.30) & (val > 0.22)
            & ((rgb[..., 2] - rgb[..., 0]) > 0.12) & (alpha > 0.05))
    lum = 0.30 * rgb[..., 0] + 0.59 * rgb[..., 1] + 0.11 * rgb[..., 2]
    t = np.clip((lum - 0.08) / 0.48, 0.0, 1.0)
    mapped = _gradient_map(t, stops) / 255.0
    for (x0, y0, x1, y1) in boxes:
        m = np.zeros_like(blue)
        m[y0:y1, x0:x1] = blue[y0:y1, x0:x1]
        rgb[m] = mapped[m]
    arr[..., :3] = rgb
    base.paste(Image.fromarray((np.clip(arr, 0, 1) * 255).astype(np.uint8), "RGBA"))


AMBER_STOPS = [
    (0.00, (74, 38, 8)), (0.25, (126, 74, 14)), (0.50, (197, 126, 24)),
    (0.72, (250, 180, 54)), (0.90, (255, 225, 140)), (1.0, (255, 248, 214)),
]
FLAME_STOPS = [
    (0.00, (76, 12, 10)), (0.25, (124, 24, 14)), (0.50, (196, 48, 22)),
    (0.72, (249, 89, 34)), (0.90, (255, 165, 72)), (1.0, (255, 232, 172)),
]


# ─── Overlay drawing helpers ────────────────────────────────────────────────
class Layer:
    def __init__(self) -> None:
        self.im = Image.new("RGBA", (W * S, H * S), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.im)

    def poly(self, pts, fill, outline=None, width=3.0):
        p = [(x * S, y * S) for x, y in pts]
        if fill is not None:
            self.d.polygon(p, fill=fill)
        if outline is not None and width > 0:
            w = max(1, int(round(width * S)))
            self.d.line(p + [p[0]], fill=outline, width=w, joint="curve")
            r = w * 0.5
            for x, y in p:
                self.d.ellipse([x - r, y - r, x + r, y + r], fill=outline)

    def ellipse(self, cx, cy, rx, ry, fill, outline=None, width=3.0):
        b = [((cx - rx) * S, (cy - ry) * S), ((cx + rx) * S, (cy + ry) * S)]
        if fill is not None:
            self.d.ellipse(b, fill=fill)
        if outline is not None and width > 0:
            self.d.ellipse(b, outline=outline, width=max(1, int(round(width * S))))

    def line(self, pts, fill, width=3.0, caps=True):
        p = [(x * S, y * S) for x, y in pts]
        w = max(1, int(round(width * S)))
        self.d.line(p, fill=fill, width=w, joint="curve")
        if caps:
            r = w * 0.5
            for x, y in p:
                self.d.ellipse([x - r, y - r, x + r, y + r], fill=fill)

    def star(self, cx, cy, r, fill, inner=0.38, points=4, rot=0.0):
        pts = []
        for i in range(points * 2):
            ang = rot + i * math.pi / points
            rad = r if i % 2 == 0 else r * inner
            pts.append((cx + math.cos(ang) * rad, cy + math.sin(ang) * rad))
        self.d.polygon([(x * S, y * S) for x, y in pts], fill=fill)

    def finish(self, blur: float = 0.0) -> Image.Image:
        img = self.im
        if blur > 0:
            img = img.filter(ImageFilter.GaussianBlur(blur * S))
        return img.resize((W, H), Image.Resampling.LANCZOS)


def _u(angle_deg: float):
    a = math.radians(angle_deg)
    return math.cos(a), math.sin(a)


def composite_glow(base: Image.Image, glow: Image.Image, alpha: float = 1.0) -> Image.Image:
    if alpha < 1.0:
        a = glow.getchannel("A").point(lambda v: int(v * alpha))
        glow.putalpha(a)
    out = base.copy()
    out.alpha_composite(glow)
    return out


# ─── Sword outfit ───────────────────────────────────────────────────────────
def add_frost_sword(base: Image.Image) -> Image.Image:
    guard = (360.0, 384.0)
    ux, uy = 0.50, -0.866  # blade direction (up-right)
    nx, ny = 0.866, 0.50   # across the blade

    def at(t: float, off: float = 0.0):
        return (guard[0] + ux * t + nx * off, guard[1] + uy * t + ny * off)

    # Additive-looking cyan glow underneath the blade.
    glow = Layer()
    blade_pts = [at(14, -17), at(14, 17), at(180, 16), at(350, 4), at(365, 0),
                 at(350, -4), at(180, -16)]
    glow.poly(blade_pts, (60, 205, 255, 155))
    glow.line([at(120, 0), at(345, 0)], (160, 238, 255, 210), width=22)
    glow.star(523, 105, 34, (150, 235, 255, 190), inner=0.30)
    glow_img = glow.finish(blur=9.0)
    base = composite_glow(base, glow_img, alpha=0.9)

    lay = Layer()
    # Grip and pommel first (behind guard).
    grip_a = at(-66, 0)
    grip_b = at(-8, 0)
    lay.line([grip_a, grip_b], (9, 20, 48, 255), width=17)
    lay.line([grip_a, grip_b], (4, 10, 27, 255), width=11)
    for k in range(5):
        t = -58 + k * 10
        p1, p2 = at(t, -7), at(t + 3, 7)
        lay.line([p1, p2], (246, 195, 90, 255), width=3.2)
    lay.ellipse(grip_a[0], grip_a[1], 12.5, 12.5, (255, 206, 102, 255), (39, 22, 7, 255), 3.5)
    lay.ellipse(grip_a[0] - 3, grip_a[1] - 3, 4.4, 4.4, (255, 245, 195, 255))

    # Blade.
    outline = (8, 21, 50, 255)
    lay.poly(blade_pts, (188, 240, 255, 255), outline, 4.0)
    lay.poly([at(20, -11), at(20, 11), at(180, 10), at(338, 2), at(338, -2), at(180, -10)],
             (105, 224, 255, 255), None)
    lay.poly([at(24, 0), at(24, 7), at(180, 6), at(338, 1), at(338, -1), at(180, -6)],
             (36, 146, 210, 255), None)
    lay.line([at(26, 0), at(330, 0)], (245, 253, 255, 255), width=3.2)
    lay.line([at(50, -9), at(170, -8)], (255, 255, 255, 235), width=2.0)
    # Ice shards near the tip.
    lay.star(500, 120, 15, (245, 253, 255, 255), inner=0.22)
    lay.star(454, 188, 8, (180, 240, 255, 255), inner=0.24)
    # Guard: gold swept crossguard with icy gem.
    g1 = at(0, -38)
    g2 = at(0, 38)
    lay.line([g1, g2], (36, 21, 8, 255), width=19)
    lay.line([g1, g2], (248, 197, 86, 255), width=12)
    lay.line([at(1, -28), at(1, 28)], (255, 236, 166, 255), width=3)
    lay.star(guard[0], guard[1], 10, (123, 219, 255, 255), inner=0.42)
    lay.star(guard[0], guard[1], 5, (255, 255, 255, 255), inner=0.4)
    # Small snow motes.
    for (sx, sy, sr) in [(480, 160, 5), (420, 245, 4), (540, 222, 6), (410, 315, 3.5)]:
        lay.star(sx, sy, sr, (185, 240, 255, 220), inner=0.26)
    over = lay.finish()
    out = base.copy()
    out.alpha_composite(over)
    return out


# ─── Gun outfit ─────────────────────────────────────────────────────────────
def add_goggles(base: Image.Image) -> Image.Image:
    lay = Layer()
    # Leather strap behind the lenses.
    lay.line([(188, 88), (258, 78), (332, 78), (402, 90)], (38, 24, 13, 255), width=15)
    lay.line([(196, 84), (258, 75), (332, 75), (396, 86)], (208, 138, 44, 255), width=4)
    # Bridge between lenses.
    lay.line([(278, 84), (300, 84)], (49, 30, 10, 255), width=15)
    lay.line([(279, 84), (299, 84)], (250, 190, 82, 255), width=8)
    for cx, cy in [(247, 86), (327, 86)]:
        # brass rim + dark gasket + glass
        lay.ellipse(cx, cy, 32, 32, (30, 20, 10, 255))
        lay.ellipse(cx, cy, 28, 28, (249, 190, 76, 255), (78, 45, 11, 255), 3.0)
        lay.ellipse(cx, cy, 23, 23, (26, 42, 70, 255))
        lay.ellipse(cx, cy, 20, 20, (50, 164, 224, 255))
        lay.ellipse(cx - 3, cy - 4, 15, 14, (103, 218, 248, 255))
        lay.ellipse(cx - 7, cy - 8, 7, 6, (214, 250, 255, 255))
        # diagonal reflection stripe
        lay.line([(cx - 11, cy + 8), (cx + 8, cy - 11)], (230, 253, 255, 210), width=3.2)
        lay.star(cx + 13, cy + 12, 5.0, (255, 249, 217, 255), inner=0.3)
        # tiny rivets
        for k in range(6):
            a = k * math.tau / 6 + 0.35
            lay.ellipse(cx + math.cos(a) * 28.5, cy + math.sin(a) * 28.5, 2.0, 2.0, (120, 76, 17, 255))
    over = lay.finish()
    out = base.copy()
    out.alpha_composite(over)
    return out


def draw_blaster(lay: Layer, hand, angle: float, flip: float = 1.0) -> None:
    hx, hy = hand
    ux, uy = _u(angle)
    nx, ny = -uy, ux  # local +n = below the barrel in screen space

    def at(t, off=0.0):
        return (hx + ux * t + nx * off, hy + uy * t + ny * off)

    outline = (7, 12, 28, 255)
    navy = (28, 42, 78, 255)
    navy_dark = (14, 23, 46, 255)
    gold = (249, 193, 85, 255)
    gold_dark = (116, 70, 17, 255)
    cyan = (110, 231, 255, 255)

    # grip (leans backwards from hand)
    g0 = at(-4, 4)
    g1 = at(-22, 32)
    lay.line([g0, g1], outline, width=19)
    lay.line([g0, g1], (44, 30, 18, 255), width=13)
    lay.line([at(-9, 16), at(-14, 26)], gold, width=4)

    # rear body
    body = [at(-18, -17), at(26, -19), at(36, -11), at(36, 11), at(24, 19), at(-14, 16), at(-24, 7), at(-24, -8)]
    lay.poly(body, navy, outline, 4.0)
    lay.poly([at(-16, -14), at(25, -15), at(30, -9), at(-15, -8)], (54, 77, 128, 255), None)
    lay.poly([at(-14, 12), at(24, 13), at(30, 8), at(-12, 8)], navy_dark, None)
    # gold side plates
    lay.line([at(-6, 17), at(20, 17)], gold_dark, width=7)
    lay.line([at(-6, 17), at(20, 17)], gold, width=4)
    stx, sty = at(4, 0)
    lay.star(stx, sty, 10, gold, inner=0.42)
    lay.star(stx, sty, 5.5, cyan, inner=0.42)

    # barrel
    lay.line([at(28, 0), at(75, 0)], outline, width=27)
    lay.line([at(28, 0), at(73, 0)], navy, width=20)
    lay.line([at(34, -5), at(68, -5)], (67, 93, 144, 255), width=4)
    lay.line([at(46, 0), at(46, 0.01)], gold, width=22)
    lay.line([at(43, 0), at(49, 0)], gold, width=22)
    lay.line([at(42, 0), at(50, 0)], (255, 235, 168, 255), width=4)
    # muzzle ring + glowing core
    mx, my = at(79, 0)
    lay.ellipse(mx, my, 16, 16, outline)
    lay.ellipse(mx, my, 12.5, 12.5, gold, gold_dark, 2.5)
    lay.ellipse(mx, my, 8.0, 8.0, (255, 156, 42, 255))
    lay.ellipse(mx - 1.2, my - 1.2, 4.0, 4.0, (255, 243, 188, 255))
    # top sight
    lay.poly([at(4, -17), at(16, -17), at(13, -29), at(7, -29)], gold, outline, 2.8)
    # little amber energy puff at muzzle (soft, still stylized)
    lay.star(mx + ux * 14, my + uy * 14, 10, (255, 214, 125, 235), inner=0.24)
    lay.star(mx + ux * 24, my + uy * 24, 5, (255, 241, 190, 220), inner=0.25)


def add_star_blasters(base: Image.Image) -> Image.Image:
    # Soft amber bloom behind both guns.
    glow = Layer()
    for hand, ang in [((98, 436), 168.0), ((330, 440), 14.0)]:
        ux, uy = _u(ang)
        glow.ellipse(hand[0] + ux * 72, hand[1] + uy * 72, 34, 34, (255, 163, 47, 170))
        glow.ellipse(hand[0], hand[1], 44, 40, (255, 196, 86, 92))
    base = composite_glow(base, glow.finish(blur=12.0), alpha=0.85)
    lay = Layer()
    draw_blaster(lay, (98, 436), 168.0)
    draw_blaster(lay, (330, 440), 14.0)
    # A couple of shell casings / star sparks.
    for (sx, sy, r) in [(38, 496, 4.5), (416, 492, 3.8), (452, 426, 4.2)]:
        lay.star(sx, sy, r, (255, 220, 132, 235), inner=0.3)
    over = lay.finish()
    out = base.copy()
    out.alpha_composite(over)
    return out


def add_amber_scarf(base: Image.Image) -> Image.Image:
    """Trailing amber scarf tails behind the right shoulder, drawn *behind* base."""
    lay = Layer()
    # gentle S-curved ribbon shapes to the right of the neck
    p1 = [(322, 314), (372, 303), (424, 312), (470, 337), (472, 356), (430, 349),
          (380, 333), (336, 338)]
    lay.poly(p1, (180, 96, 16, 235), (72, 35, 8, 255), 3.2)
    p1h = [(344, 318), (378, 311), (422, 320), (458, 339), (448, 342), (410, 330), (372, 322), (344, 325)]
    lay.poly(p1h, (255, 180, 64, 230), None)
    p2 = [(338, 340), (384, 350), (424, 377), (443, 405), (436, 420), (403, 399), (365, 371), (328, 354)]
    lay.poly(p2, (132, 68, 13, 230), (72, 35, 8, 255), 3.0)
    p2h = [(354, 354), (384, 364), (414, 386), (432, 404), (424, 406), (397, 385), (363, 366)]
    lay.poly(p2h, (255, 168, 52, 220), None)
    over = lay.finish()
    out = base.copy()
    out.alpha_composite(over)
    return out


# ─── Fist outfit ────────────────────────────────────────────────────────────
def add_lava_gloves(base: Image.Image) -> Image.Image:
    glow = Layer()
    for cx, cy in [(72, 452), (356, 462)]:
        glow.ellipse(cx, cy, 66, 58, (255, 115, 37, 170))
        glow.ellipse(cx - 6, cy - 8, 42, 34, (255, 194, 91, 110))
    base = composite_glow(base, glow.finish(blur=12.0), alpha=0.85)

    lay = Layer()
    outline = (43, 12, 7, 255)
    # Cuffs first (attach toward the body).
    for cx, cy, side in [(72, 450, 1), (356, 460, -1)]:
        cuff_x = cx + side * 48
        lay.ellipse(cuff_x, cy, 23, 31, outline)
        lay.ellipse(cuff_x, cy, 19, 27, (255, 187, 68, 255), (103, 55, 9, 255), 3.0)
        lay.ellipse(cuff_x - side * 3, cy - 5, 11, 17, (255, 232, 159, 255))

    for cx, cy, rot in [(72, 450, -0.14), (356, 460, 0.14)]:
        # main glove
        lay.ellipse(cx, cy, 62, 55, outline)
        lay.ellipse(cx - 2, cy - 2, 57, 50, (181, 43, 23, 255))
        lay.ellipse(cx - 5, cy - 6, 48, 41, (249, 86, 42, 255))
        lay.ellipse(cx - 10, cy - 13, 31, 25, (255, 128, 61, 255))
        lay.ellipse(cx - 18, cy - 21, 17, 11, (255, 196, 126, 235))
        lay.ellipse(cx - 27, cy - 25, 6, 4, (255, 247, 216, 245))
        # thumb bump on the inner/top side
        tx = cx + (16 if cx < 200 else -16)
        lay.ellipse(tx, cy - 34, 22, 20, outline)
        lay.ellipse(tx, cy - 35, 18, 16, (255, 104, 50, 255))
        lay.ellipse(tx - 5, cy - 40, 7, 5, (255, 190, 120, 220))
        # knuckle studs on the outer face
        for k in range(3):
            ang = -0.62 + k * 0.42
            sx = cx + math.cos(ang) * 42 * (1 if cx < 200 else -1)
            sy = cy + math.sin(ang) * 30 - 2
            lay.ellipse(sx, sy, 5.4, 5.4, (255, 216, 124, 255), (97, 42, 9, 255), 2.0)
    # Small embers.
    for (sx, sy, r) in [(24, 392, 5), (128, 512, 4), (318, 396, 4.5), (432, 430, 5.2), (406, 522, 3.4)]:
        lay.star(sx, sy, r, (255, 180, 70, 240), inner=0.3)
    over = lay.finish()
    out = base.copy()
    out.alpha_composite(over)
    return out


# ─── Build all three ────────────────────────────────────────────────────────
def build_variants() -> dict[str, Image.Image]:
    base = build_base()
    base.save(OUT / "whale_maid_base.png")

    # Bows + whale emblem boxes in 600x690 canvas coords (offset 36,10 applied).
    head_bows = [(64, 105, 150, 218), (256, 102, 370, 212)]
    chest_bow = [(155, 310, 252, 396)]
    whale = [(156, 396, 268, 486)]

    sword = add_frost_sword(base)

    gun = base.copy()
    recolor_blue(gun, head_bows + chest_bow + whale, AMBER_STOPS)
    gun = add_amber_scarf(gun)
    gun = add_goggles(gun)
    gun = add_star_blasters(gun)

    fist = base.copy()
    recolor_blue(fist, head_bows + chest_bow + whale, FLAME_STOPS)
    fist = add_lava_gloves(fist)

    return {"sword": sword, "gun": gun, "fist": fist}


def save_contact_sheet(images: dict[str, Image.Image]) -> None:
    tiles = []
    bg = (14, 20, 38, 255)
    for key in ["sword", "gun", "fist"]:
        tile = Image.new("RGBA", (W, H), bg)
        tile.alpha_composite(images[key])
        d = ImageDraw.Draw(tile)
        d.text((14, 12), f"chibi_{key}", fill=(255, 224, 150, 255))
        tiles.append(tile)
    sheet = Image.new("RGB", (W * 3, H), (10, 14, 28))
    for i, tile in enumerate(tiles):
        sheet.paste(tile.convert("RGB"), (i * W, 0))
    out = ROOT / "tests" / "screens"
    out.mkdir(parents=True, exist_ok=True)
    sheet.save(out / "chibi_outfits_sheet.png")


def make_aura_texture() -> None:
    """A white/gold-tintable ring + rays used additively for invincible casts."""
    ss = 2
    size = 512 * ss
    im = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    c = size * 0.5

    def ring(radius, width, alpha, fill=(255, 255, 255, 255)):
        r = radius * ss
        w = max(1, int(width * ss))
        d.ellipse([c - r, c - r, c + r, c + r], outline=fill[:3] + (alpha,), width=w)

    ring(206, 12, 255)
    ring(185, 3, 170)
    ring(224, 3, 120)
    # 12 radial rays and small diamond stars around the ring.
    for k in range(12):
        a = k * math.tau / 12 + 0.26
        r0, r1 = 198, (236 if k % 2 == 0 else 222)
        p0 = (c + math.cos(a) * r0 * ss, c + math.sin(a) * r0 * ss)
        p1 = (c + math.cos(a) * r1 * ss, c + math.sin(a) * r1 * ss)
        d.line([p0, p1], fill=(255, 252, 232, 225), width=int(5 * ss))
    for k in range(8):
        a = k * math.tau / 8 + 0.13
        sx = c + math.cos(a) * 151 * ss
        sy = c + math.sin(a) * 151 * ss
        pts = []
        for j in range(8):
            ang = a + j * math.pi / 4
            rad = (9 if j % 2 == 0 else 3.5) * ss
            pts.append((sx + math.cos(ang) * rad, sy + math.sin(ang) * rad))
        d.polygon(pts, fill=(255, 253, 238, 225))
    im = im.resize((512, 512), Image.Resampling.LANCZOS)
    # A very soft glow copy underneath the crisp ring.
    glow = im.filter(ImageFilter.GaussianBlur(7))
    out = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
    out.alpha_composite(glow)
    out.alpha_composite(im)
    out.save(OUT / "aura_ring.png")


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    images = build_variants()
    for key, img in images.items():
        img.save(OUT / f"chibi_{key}.png")
        print("wrote", OUT / f"chibi_{key}.png", img.size)
    save_contact_sheet(images)
    make_aura_texture()
    print("wrote contact sheet")


if __name__ == "__main__":
    main()
