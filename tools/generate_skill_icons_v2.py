#!/usr/bin/env python3
"""Tier 7-10 skill glyphs for the 12-skill system (white-on-transparent, 128x128).

The original skill_*_1..6.png glyphs were drawn in generate_vfx_textures.py with
Pillow.  This script continues that visual language programmatically for the
new tier 7-10 skills: thick, rounded, white hand-drawn symbols on a fully
transparent background, with a few lighter secondary layers for depth.

Run it from anywhere:

    python3 tools/generate_skill_icons_v2.py

Outputs (the only files this script writes):

    art/ui/skill_sword_7.png ... skill_sword_10.png
    art/ui/skill_gun_7.png   ... skill_gun_10.png
    art/ui/skill_fist_7.png  ... skill_fist_10.png
    tests/screens/skill_icons_v2_sheet.png        (3 x 4 review contact sheet)

The glyphs are pure white (RGB 255, alpha = coverage) so the HUD can multiply
them with the class accent colour via `modulate`.
"""
from __future__ import annotations

import math
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont, ImageStat

ROOT = Path(__file__).resolve().parent.parent
UI_DIR = ROOT / "art" / "ui"
SHEET_PATH = ROOT / "tests" / "screens" / "skill_icons_v2_sheet.png"

SIZE = 128  # final icon size, px
SS = 4  # supersampling factor (draw at 512x512, LANCZOS down to 128)
CANVAS = SIZE * SS

CLASSES = ("sword", "gun", "fist")
TIERS = (7, 8, 9, 10)


# --------------------------------------------------------------------------
# tiny geometry helpers
# --------------------------------------------------------------------------
def polar(cx: float, cy: float, r: float, deg: float) -> tuple[float, float]:
    a = math.radians(deg)
    return (cx + math.cos(a) * r, cy + math.sin(a) * r)


def lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def bezier(p0, p1, p2, p3, n: int = 28) -> list[tuple[float, float]]:
    out = []
    for i in range(n + 1):
        t = i / n
        u = 1.0 - t
        x = u**3 * p0[0] + 3 * u * u * t * p1[0] + 3 * u * t * t * p2[0] + t**3 * p3[0]
        y = u**3 * p0[1] + 3 * u * u * t * p1[1] + 3 * u * t * t * p2[1] + t**3 * p3[1]
        out.append((x, y))
    return out


def catmull(points, n: int = 12) -> list[tuple[float, float]]:
    """Smooth open Catmull-Rom spline through `points` (n samples per span)."""
    pts = [points[0]] + list(points) + [points[-1]]
    out: list[tuple[float, float]] = []
    for i in range(1, len(pts) - 2):
        p0, p1, p2, p3 = pts[i - 1], pts[i], pts[i + 1], pts[i + 2]
        for j in range(n):
            t = j / n
            t2, t3 = t * t, t * t * t
            x = 0.5 * (2 * p1[0] + (-p0[0] + p2[0]) * t
                       + (2 * p0[0] - 5 * p1[0] + 4 * p2[0] - p3[0]) * t2
                       + (-p0[0] + 3 * p1[0] - 3 * p2[0] + p3[0]) * t3)
            y = 0.5 * (2 * p1[1] + (-p0[1] + p2[1]) * t
                       + (2 * p0[1] - 5 * p1[1] + 4 * p2[1] - p3[1]) * t2
                       + (-p0[1] + 3 * p1[1] - 3 * p2[1] + p3[1]) * t3)
            out.append((x, y))
    out.append(pts[-2])
    return out


def resample_widths(widths, n: int) -> list[float]:
    """Linearly resample a width profile to exactly `n` values."""
    if len(widths) == n:
        return list(widths)
    out = []
    for i in range(n):
        t = i / (n - 1) * (len(widths) - 1) if n > 1 else 0.0
        a = int(math.floor(t))
        b = min(a + 1, len(widths) - 1)
        out.append(lerp(widths[a], widths[b], t - a))
    return out


def wpairs(pairs, n: int) -> list[float]:
    """Evaluate a (t, width) piecewise-linear profile at n+1 samples."""
    out = []
    for i in range(n + 1):
        t = i / n
        for j in range(len(pairs) - 1):
            t0, w0 = pairs[j]
            t1, w1 = pairs[j + 1]
            if t <= t1 or j == len(pairs) - 2:
                den = t1 - t0
                out.append(lerp(w0, w1, (t - t0) / den if den > 1e-9 else 0.0))
                break
    return out


# --------------------------------------------------------------------------
# supersampled ink canvas
# --------------------------------------------------------------------------
class Glyph:
    """A 512x512 mask canvas with three opacity layers.

    ink  -> 100% white, the main silhouette
    mid  ->  70% white, secondary strokes
    dim  ->  45% white, faint echoes / dust
    All coordinates passed to the primitives are in 128x128 icon units.
    """

    def __init__(self) -> None:
        self.ink = Image.new("L", (CANVAS, CANVAS), 0)
        self.mid = Image.new("L", (CANVAS, CANVAS), 0)
        self.dim = Image.new("L", (CANVAS, CANVAS), 0)
        self.di = ImageDraw.Draw(self.ink)
        self.dm = ImageDraw.Draw(self.mid)
        self.dd = ImageDraw.Draw(self.dim)

    # ---- coordinate helper -------------------------------------------------
    @staticmethod
    def _p(pts):
        return [(x * SS, y * SS) for x, y in pts]

    # ---- primitives --------------------------------------------------------
    def stroke(self, d, pts, w, cap=True, cap_start=True, cap_end=True):
        """Uniform-width polyline with round joints and round end caps."""
        pp = self._p(pts)
        wp = max(1, int(round(w * SS)))
        d.line(pp, fill=255, width=wp, joint="curve")
        r = wp / 2.0
        if cap:
            if cap_start:
                x, y = pp[0]
                d.ellipse([x - r, y - r, x + r, y + r], fill=255)
            if cap_end:
                x, y = pp[-1]
                d.ellipse([x - r, y - r, x + r, y + r], fill=255)

    def ribbon(self, d, pts, widths, cap_start=False, cap_end=False):
        """Variable-width band around a centre line (tapers to pointed tips)."""
        n = len(pts)
        if isinstance(widths, (int, float)):
            widths = [widths] * n
        elif len(widths) != n:
            widths = resample_widths(widths, n)
        left, right = [], []
        for i in range(n):
            a = pts[max(0, i - 1)]
            b = pts[min(n - 1, i + 1)]
            dx, dy = b[0] - a[0], b[1] - a[1]
            ln = math.hypot(dx, dy) or 1.0
            nx, ny = -dy / ln, dx / ln
            hw = widths[i] / 2.0
            left.append((pts[i][0] + nx * hw, pts[i][1] + ny * hw))
            right.append((pts[i][0] - nx * hw, pts[i][1] - ny * hw))
        d.polygon(self._p(left + right[::-1]), fill=255)
        if cap_start and widths[0] > 0.4:
            self.circle(d, *pts[0], widths[0] / 2.0)
        if cap_end and widths[-1] > 0.4:
            self.circle(d, *pts[-1], widths[-1] / 2.0)

    def circle(self, d, cx, cy, r):
        d.ellipse([(cx - r) * SS, (cy - r) * SS, (cx + r) * SS, (cy + r) * SS], fill=255)

    def ring(self, d, cx, cy, r, w):
        d.ellipse(
            [(cx - r - w / 2) * SS, (cy - r - w / 2) * SS,
             (cx + r + w / 2) * SS, (cy + r + w / 2) * SS],
            outline=255, width=max(1, int(round(w * SS))))

    def arc(self, d, cx, cy, r, a0, a1, w, cap=True, n=None):
        if n is None:
            n = max(12, int(abs(a1 - a0) / 4))
        pts = [polar(cx, cy, r, lerp(a0, a1, i / n)) for i in range(n + 1)]
        self.stroke(d, pts, w, cap=cap)

    def polygon(self, d, pts, fill=255):
        d.polygon(self._p(pts), fill=fill)

    def star(self, d, cx, cy, ro, ri, n=5, rot=-90.0):
        pts = []
        for i in range(2 * n):
            a = rot + i * 180.0 / n
            pts.append(polar(cx, cy, ro if i % 2 == 0 else ri, a))
        d.polygon(self._p(pts), fill=255)

    def spark(self, d, cx, cy, ro, ri=None, rot=0.0, n=4):
        if ri is None:
            ri = ro * 0.26
        self.star(d, cx, cy, ro, ri, n=n, rot=rot)

    def diamond(self, d, cx, cy, rx, ry=None, rot=0.0):
        if ry is None:
            ry = rx
        a = math.radians(rot)
        pts = []
        for dx, dy in ((rx, 0), (0, ry), (-rx, 0), (0, -ry)):
            pts.append((cx + dx * math.cos(a) - dy * math.sin(a),
                        cy + dx * math.sin(a) + dy * math.cos(a)))
        d.polygon(self._p(pts), fill=255)

    def capsule(self, d, p0, p1, w):
        self.stroke(d, [p0, p1], w, cap=True)

    def rrect(self, d, x0, y0, x1, y1, rad):
        d.rounded_rectangle([x0 * SS, y0 * SS, x1 * SS, y1 * SS],
                            radius=rad * SS, fill=255)

    def clear_circle(self, d, cx, cy, r):
        d.ellipse([(cx - r) * SS, (cy - r) * SS, (cx + r) * SS, (cy + r) * SS], fill=0)

    def clear_stroke(self, d, pts, w):
        """Carve a round-capped channel out of the layer (used for lava cracks)."""
        pp = self._p(pts)
        wp = max(1, int(round(w * SS)))
        d.line(pp, fill=0, width=wp, joint="curve")
        rr = wp / 2.0
        for x, y in (pp[0], pp[-1]):
            d.ellipse([x - rr, y - rr, x + rr, y + rr], fill=0)

    def spike(self, d, cx, cy, ang, r0, r1, base_w, curve=0.0):
        """A tapered thorn pointing radially outward."""
        self.ribbon(d, [polar(cx, cy, r0, ang), polar(cx, cy, r1, ang + curve)],
                    [base_w, 0.18])

    def sword(self, d, tip, ang, length, blade_w):
        """Sword with its point at `tip`; ang=0 points straight down."""
        ca, sa = math.cos(math.radians(ang)), math.sin(math.radians(ang))

        def tf(x, y):
            return (tip[0] + x * ca - y * sa, tip[1] + x * sa + y * ca)

        blade_len = length * 0.62
        guard_extra = blade_w * 1.05
        grip_len = length * 0.26
        pommel_w = blade_w * 0.42
        shoulder = min(blade_len * 0.30, blade_w * 1.9)
        d.polygon(self._p([tf(0, 0), tf(blade_w * 0.50, -shoulder),
                           tf(blade_w * 0.46, -blade_len),
                           tf(-blade_w * 0.46, -blade_len),
                           tf(-blade_w * 0.50, -shoulder)]), fill=255)
        self.capsule(d, tf(-guard_extra, -blade_len), tf(guard_extra, -blade_len),
                     blade_w * 0.48)
        top = -blade_len - grip_len
        self.capsule(d, tf(0, -blade_len), tf(0, top), blade_w * 0.40)
        self.circle(d, *tf(0, top - pommel_w * 0.4), pommel_w)

    # ---- finalisation ------------------------------------------------------
    def finish(self) -> Image.Image:
        ink = self.ink
        mid = self.mid.point(lambda v: int(v * 0.70))
        dim = self.dim.point(lambda v: int(v * 0.45))
        alpha = ImageChops.lighter(ImageChops.lighter(ink, mid), dim)
        alpha = alpha.resize((SIZE, SIZE), Image.Resampling.LANCZOS)
        out = Image.new("RGBA", (SIZE, SIZE), (255, 255, 255, 0))
        out.putalpha(alpha)
        return out


# --------------------------------------------------------------------------
# sword glyphs - tier 7..10
# --------------------------------------------------------------------------
def draw_sword_7(g: Glyph) -> None:
    """霜轮乱舞 — an ice-crystal moon wheel: four crescent blades + snowflake."""
    cx = cy = 64
    # four rotating crescent-moon blades forming the wheel
    for i in range(4):
        base = 45 + 90 * i
        n = 34
        pts = [polar(cx, cy, 41.5, lerp(base - 38, base + 38, j / n)) for j in range(n + 1)]
        ws = [0.35 + 11.0 * math.sin(math.pi * j / n) ** 0.85 for j in range(n + 1)]
        g.ribbon(g.di, pts, ws)
    # a frost thorn on each blade
    for i in range(4):
        g.spike(g.di, cx, cy, 45 + 90 * i, 45.0, 57.5, 7.2)
    # snowflake core
    for i in range(6):
        a = -90 + 60 * i
        g.stroke(g.di, [polar(cx, cy, 4.0, a), polar(cx, cy, 19.5, a)], 4.4)
        b = polar(cx, cy, 13.2, a)
        for s in (-1, 1):
            g.stroke(g.di, [b, polar(cx, cy, 19.5, a + s * 40)], 3.1)
    g.circle(g.di, cx, cy, 4.2)


def draw_sword_8(g: Glyph) -> None:
    """星潮裂隙 — star spark, diagonal jagged rift, curling tide crest."""
    # 4-point star (upper left)
    g.star(g.di, 38, 33, 31.2, 8.1, n=4, rot=-20)
    g.circle(g.di, 38, 33, 5.6)
    # small far spark
    g.spark(g.di, 105, 20, 8.8, 2.5, rot=18)
    # jagged rift sweeping to lower-left
    pts = [(116, 12), (99, 27), (103, 35), (81, 48), (85, 57), (61, 68),
           (65, 77), (41, 90), (45, 98), (17, 113)]
    ws = resample_widths([0.4, 4.2, 6.6, 9.4, 11.2, 13.0, 13.6, 11.8, 7.8, 0.4], len(pts))
    g.ribbon(g.di, pts, ws)
    # tide crest curling in the lower right
    wpts = catmull([(60, 119), (76, 111), (94, 109), (107, 100), (112, 88),
                    (107, 77), (96, 73), (85, 80)], 14)
    ws2 = resample_widths([2.4, 5.4, 7.0, 7.8, 8.6, 8.6, 7.8, 4.8, 1.2], len(wpts))
    g.ribbon(g.di, wpts, ws2)
    g.stroke(g.di, [(86, 121), (100, 118), (113, 110)], 5.0)
    # frost / star dust
    g.spark(g.dm, 91, 63, 5.8, 1.5, rot=8)
    g.spark(g.dm, 18, 78, 5.0, 1.3, rot=8)
    g.circle(g.dd, 119, 84, 2.2)
    g.circle(g.dd, 70, 101, 2.0)
    g.circle(g.dm, 76, 116, 2.0)
    g.circle(g.dm, 97, 114, 2.2)
    g.circle(g.dd, 114, 96, 2.0)


def draw_sword_9(g: Glyph) -> None:
    """千刃潮生 — a rain of swords falling into a curling tide."""
    # faint far swords for depth
    g.sword(g.dd, (17, 72), -9, 38, 5.8)
    g.sword(g.dd, (111, 72), 9, 38, 5.8)
    # three falling swords
    g.sword(g.di, (64, 86), 0, 62, 12.4)
    g.sword(g.di, (37, 82), -15, 46, 9.8)
    g.sword(g.di, (91, 82), 15, 46, 9.8)
    # tide along the bottom, curling on the right
    wpts = catmull([(9, 108), (21, 102), (33, 110), (46, 102), (58, 110),
                    (70, 103), (83, 111), (97, 107), (109, 98), (115, 86),
                    (108, 77), (97, 79), (95, 88)], 12)
    ws = resample_widths([2.4, 5.6, 6.6, 6.8, 7.0, 7.0, 7.0, 7.2, 7.4, 7.4, 6.6, 4.8, 2.2],
                         len(wpts))
    g.ribbon(g.di, wpts, ws)
    g.stroke(g.di, [(30, 119), (48, 115), (64, 119), (82, 115), (96, 119)], 4.4)
    # falling streaks
    g.stroke(g.dd, [(52, 12), (51, 22)], 3.4)
    g.stroke(g.dd, [(76, 10), (77, 19)], 3.4)
    g.stroke(g.dd, [(28, 22), (28, 31)], 3.2)
    g.stroke(g.dd, [(101, 23), (102, 31)], 3.2)
    # droplets
    g.spark(g.dm, 20, 48, 5.2, 1.3, rot=0)
    g.spark(g.dm, 108, 46, 5.2, 1.3, rot=0)
    g.circle(g.dd, 109, 64, 2.0)
    g.circle(g.dd, 13, 88, 2.2)


def draw_sword_10(g: Glyph) -> None:
    """沧溟剑域 — eight swords ring a vortex: a sword-domain formation."""
    cx = cy = 64
    # outer domain arcs between the swords
    for i in range(8):
        a = 45 * i
        g.arc(g.dm, cx, cy, 58.0, a - 12.0, a + 12.0, 4.4)
    # ring of 8 swords, tips pointing outward
    for i in range(8):
        a = 22.5 + 45 * i
        g.sword(g.di, polar(cx, cy, 54.5, a), a - 90, 31.5, 7.5)
    # tiny diamonds between the swords on the ring
    for i in range(8):
        a = 45 * i
        g.diamond(g.dm, *polar(cx, cy, 45.5, a), 4.0, 4.0, rot=a)
    # inner vortex: three spiral arms
    for i in range(3):
        base = -90 + 120 * i
        n = 24
        pts = [polar(cx, cy, 3.6 + 14.4 * (j / n) ** 0.85, base + 135 * (j / n))
               for j in range(n + 1)]
        ws = [6.4 * (1 - j / n) ** 0.55 + 0.8 for j in range(n + 1)]
        g.ribbon(g.di, pts, ws, cap_start=True)
    g.circle(g.di, cx, cy, 4.0)
    g.ring(g.dm, cx, cy, 21.2, 3.8)


# --------------------------------------------------------------------------
# gun glyphs - tier 7..10
# --------------------------------------------------------------------------
def draw_gun_7(g: Glyph) -> None:
    """回旋鱼雷 — a torpedo inside a looping arrow wake."""
    cx, cy = 64, 66
    # looping wake (clockwise, gap on the right where the arrow ends)
    g.arc(g.di, cx, cy, 43.5, 32, 334, 5.8, n=72)
    # arrow head at the end of the wake
    ex, ey = polar(cx, cy, 43.5, 334)
    t = math.radians(334 + 90)
    dx, dy = math.cos(t), math.sin(t)
    apex = (ex + dx * 8.8, ey + dy * 8.8)
    for s in (-1, 1):
        b = (ex - dx * 0.8 + s * dy * 6.4, ey - dy * 0.8 - s * dx * 6.4)
        g.stroke(g.di, [apex, b], 4.9)
    # inner wake arcs
    g.arc(g.dd, cx, cy, 34.0, 128, 198, 3.8)
    g.arc(g.dd, cx, cy, 34.0, 232, 300, 3.8)

    # torpedo (nose up-right)
    tx, ty = 62.0, 64.0
    ang = -28.0
    length, width = 52.0, 16.0
    ca, sa = math.cos(math.radians(ang)), math.sin(math.radians(ang))

    def tf(x, y):
        return (tx + x * ca - y * sa, ty + x * sa + y * ca)

    h = width / 2.0
    nose_c = length / 2.0 - h
    top = [tf(-length / 2, -h), tf(nose_c, -h)]
    arcpts = [tf(nose_c + h * math.cos(math.radians(a)), h * math.sin(math.radians(a)))
              for a in range(-90, 91, 6)]
    bot = [tf(nose_c, h), tf(-length / 2, h)]
    g.polygon(g.di, top + arcpts[1:-1] + bot)
    # tail fins
    for s in (-1, 1):
        g.polygon(g.di, [tf(-length / 2 + 8, s * (h - 2.0)),
                         tf(-length / 2 - 4.0, s * (h + 6.0)),
                         tf(-length / 2 - 1.0, s * h)])
    # propeller hub and blades
    g.circle(g.di, *tf(-length / 2 - 3.5, 0), 2.8)
    for s in (-1, 1):
        g.capsule(g.di, tf(-length / 2 - 4.5, 0), tf(-length / 2 - 9.5, s * 4.0), 2.2)
    # porthole (true transparent hole)
    g.clear_circle(g.di, *tf(length * 0.13, 0), 3.9)
    # bubbles
    g.circle(g.dm, 35, 95, 2.6)
    g.circle(g.dd, 28, 101, 2.0)
    g.circle(g.dm, 27, 86, 2.2)


def draw_gun_8(g: Glyph) -> None:
    """星环弹幕 — a central star inside a broken ring, twelve radial bullets."""
    cx = cy = 64
    # broken star ring
    for i in range(4):
        a = 38 + 90 * i
        g.arc(g.di, cx, cy, 27.6, a, a + 58, 5.6, n=24)
    # central star
    g.star(g.di, cx, cy, 17.2, 7.4, n=5, rot=-90)
    g.circle(g.di, cx, cy, 3.2)
    # 12 radial bullets
    for i in range(12):
        a = 15 + 30 * i
        g.ribbon(g.di, [polar(cx, cy, 35.8, a), polar(cx, cy, 48.6, a)],
                 [3.2, 6.2], cap_start=True, cap_end=True)
        g.circle(g.di, *polar(cx, cy, 52.2, a), 3.4)
    # embers and small ticks between the bullets
    for i in range(12):
        a = 30 * i
        g.circle(g.dm, *polar(cx, cy, 49.0, a), 2.3)
        g.stroke(g.dd, [polar(cx, cy, 37.5, a), polar(cx, cy, 44.0, a)], 2.8)
    # thin outer orbit arc hints
    g.arc(g.dm, cx, cy, 58.5, -8, 25, 2.8)
    g.arc(g.dm, cx, cy, 58.5, 172, 205, 2.8)


def draw_gun_9(g: Glyph) -> None:
    """轨道齐射 — three parallel beams (salvo) crossing a tilted orbit ring."""
    cx = cy = 64.0
    ang = -42.0
    ux, uy = math.cos(math.radians(ang)), math.sin(math.radians(ang))
    nx, ny = -uy, ux

    # tilted orbit ellipse behind the salvo
    ell = []
    for i in range(73):
        t = 2 * math.pi * i / 72
        ell.append((cx + ux * 58 * math.cos(t) + nx * 30 * math.sin(t),
                    cy + uy * 58 * math.cos(t) + ny * 30 * math.sin(t)))
    g.stroke(g.dm, ell, 4.4, cap=False)

    # three parallel energy lances, star-sparked at the leading tip
    profile = [(0.0, 1.3), (0.05, 7.6), (0.15, 9.8), (0.70, 9.8),
               (0.90, 9.0), (0.97, 5.0), (1.0, 0.3)]
    for off in (-21.0, 0.0, 21.0):
        bx, by = cx + nx * off, cy + ny * off
        tail = (bx - ux * 36, by - uy * 36)
        head = (bx + ux * 38, by + uy * 38)
        n = 28
        pts = [(tail[0] + (head[0] - tail[0]) * i / n,
                tail[1] + (head[1] - tail[1]) * i / n) for i in range(n + 1)]
        g.ribbon(g.di, pts, wpairs(profile, n))
        g.circle(g.di, *tail, 3.8)
        sxp, syp = polar(bx, by, 42.5, ang)
        g.spark(g.di, sxp, syp, 10.0, 2.7, rot=ang)
    # streak echoes behind the muzzles
    for off in (-21.0, 0.0, 21.0):
        bx, by = cx + nx * off, cy + ny * off
        g.stroke(g.dd, [(bx - ux * 38, by - uy * 38),
                        (bx - ux * 46, by - uy * 46)], 3.2)


def draw_gun_10(g: Glyph) -> None:
    """天基炮阵 — a satellite array firing three vertical beams."""
    # antenna
    g.stroke(g.di, [(64, 20), (64, 13.5)], 3.4)
    g.circle(g.di, 64, 11.5, 3.0)
    # solar wings: three cells on each side
    for k in range(3):
        x0 = 12.5 + k * 13.0
        g.rrect(g.di, x0, 21.5, x0 + 10.2, 34.5, 2.6)
        x1 = 115.0 - k * 13.0
        g.rrect(g.di, x1 - 10.2, 21.5, x1, 34.5, 2.6)
    # central satellite body + struts
    g.rrect(g.di, 52, 19, 76, 36, 5.0)
    g.stroke(g.di, [(49.0, 28), (52.0, 28)], 3.4)
    g.stroke(g.di, [(76.0, 28), (79.0, 28)], 3.4)
    g.clear_circle(g.di, 64, 27.5, 3.2)
    # three vertical beams with impact bursts
    bprof = [(0.0, 6.8), (0.06, 10.0), (0.35, 10.0), (0.65, 9.2), (0.86, 7.8),
             (0.96, 6.8), (1.0, 6.2)]
    for x in (26.0, 64.0, 102.0):
        n = 26
        pts = [(x, 44.0 + (105.0 - 44.0) * i / n) for i in range(n + 1)]
        g.ribbon(g.di, pts, wpairs(bprof, n), cap_start=True, cap_end=True)
        g.circle(g.di, x, 41.5, 5.2)
        g.spark(g.di, x, 111.5, 11.2, 2.6, rot=0)
        for s in (-1, 1):
            g.capsule(g.di, (x + s * 7.5, 106.5), (x + s * 12.5, 101.5), 2.8)
    # space dust sparkles
    for (x, y, r) in ((14, 47, 5.2), (114, 50, 4.8), (11, 80, 4.2), (116, 92, 5.0),
                      (44, 58, 3.6), (84, 60, 3.8), (45, 89, 3.2), (84, 89, 3.4)):
        g.spark(g.dm, x, y, r, r * 0.26, rot=0)


# --------------------------------------------------------------------------
# fist glyphs - tier 7..10
# --------------------------------------------------------------------------
def punch_fist(g: Glyph, d, cx, cy, sc=1.0, rot=0.0,
               groove_w=5.4, groove_len=15.0) -> None:
    """Front-view clenched fist with four finger grooves and a thumb bump.

    (cx, cy) is the palm centre; sc scales the 46x44 drawing; rot=90 makes it
    punch to the right.  Four grooves are carved out of the layer afterwards.
    """
    ca, sa = math.cos(math.radians(rot)), math.sin(math.radians(rot))

    def tf(x, y):
        return (cx + (x * ca - y * sa) * sc, cy + (x * sa + y * ca) * sc)

    def rr_poly(x0, y0, x1, y1, rad, seg=6):
        pts = []
        for (ax, ay, a0) in ((x1 - rad, y0 + rad, -90), (x1 - rad, y1 - rad, 0),
                             (x0 + rad, y1 - rad, 90), (x0 + rad, y0 + rad, 180)):
            for i in range(seg + 1):
                a = math.radians(a0 + 90 * i / seg)
                pts.append(tf(ax + rad * math.cos(a), ay + rad * math.sin(a)))
        return pts

    g.polygon(d, rr_poly(-22, -23, 23, 19, 11.5))       # palm
    g.polygon(d, rr_poly(-31, -4, -13, 17, 8.5))        # thumb
    g.polygon(d, rr_poly(-30, -14, -16, 12, 6.0))       # wrist
    for i in range(4):
        x = -13.5 + i * 9.4
        g.polygon(d, rr_poly(x, -17.0, x + groove_w, -17.0 + groove_len, 2.7), fill=0)


def draw_fist_7(g: Glyph) -> None:
    """怒涛连打 — a flurry of fists with trailing afterimages and shock arcs."""
    punch_fist(g, g.dd, 85, 64, 0.87, 90)   # oldest afterimage
    punch_fist(g, g.dm, 70, 64, 0.87, 90)   # second afterimage
    punch_fist(g, g.di, 55, 64, 0.87, 90)   # leading fist
    # fast punch streaks behind
    for y in (42, 64, 86):
        g.stroke(g.di, [(9, y), (24, y)], 3.2)
    # impact shock arcs in front
    for r, w in ((25.5, 5.4), (36.5, 4.2)):
        g.arc(g.di, 77, 64, r, -48, 48, w, n=20)


def whale_tail(g: Glyph, cx=64, top_tip_y=22, tip_dx=47,
               notch_y=50, bottom_y=76) -> None:
    """Symmetric whale fluke silhouette built from two mirrored bezier lobes."""
    def mirror(pts):
        return [(2 * cx - x, y) for x, y in pts]

    inner = bezier((cx, notch_y), (cx - 18, notch_y - 6), (cx - 32, notch_y - 14),
                   (cx - tip_dx, top_tip_y), 28)
    outer = bezier((cx - tip_dx, top_tip_y), (cx - tip_dx + 14, notch_y + 8),
                   (cx - 22, bottom_y - 6), (cx, bottom_y), 28)
    g.polygon(g.di, inner + outer[1:] + mirror(outer)[::-1][1:] + mirror(inner)[::-1][1:])


def draw_fist_8(g: Glyph) -> None:
    """鲸尾回旋 — a whale fluke rising out of a two-armed whirlpool."""
    whale_tail(g)
    # tail stock
    g.ribbon(g.di, [(64, 68), (64, 82)], [14, 10.5], cap_end=True)
    # two spiral arms of the swirl below the tail
    cy = 99
    for off in (0, 180):
        n = 30
        pts = []
        for i in range(n + 1):
            t = i / n
            pts.append(polar(64, cy, 27 - 21 * t, off + 195 + 300 * t))
        g.ribbon(g.di, pts, [7.0 * (1 - 0.78 * i / n) for i in range(n + 1)],
                 cap_start=True)
    # droplets
    g.spark(g.dm, 103, 46, 5.0, 1.4, rot=15)
    g.circle(g.dd, 27, 82, 2.2)
    g.circle(g.dm, 106, 104, 2.4)
    g.circle(g.dd, 98, 119, 2.0)
    g.circle(g.dd, 18, 105, 2.2)


def draw_fist_9(g: Glyph) -> None:
    """怒海崩拳 — a giant fist smashing into a towering wave wall."""
    punch_fist(g, g.di, 44, 66, 0.96, 90)
    # breaking wave wall rising on the right and curling over
    wpts = catmull([(14, 116), (34, 110), (56, 106), (78, 100), (96, 90),
                    (108, 74), (110, 56), (102, 40), (88, 32), (76, 36),
                    (70, 46), (76, 54), (84, 54)], 10)
    ws = resample_widths([3.0, 6.0, 8.0, 9.0, 9.6, 10.0, 10.2, 9.6, 8.0, 6.8,
                          5.2, 3.6, 1.4], len(wpts))
    g.ribbon(g.di, wpts, ws)
    # impact star where fist meets wave
    g.spark(g.di, 78, 68, 15.0, 3.8, rot=0, n=4)
    # lower foam
    g.stroke(g.di, [(20, 120), (36, 116), (52, 120)], 3.4)


def draw_fist_10(g: Glyph) -> None:
    """天地熔炉 — a blazing furnace sun erupting from a lava-veined volcano."""
    cx = 64
    # blazing sun
    scx, scy = cx, 42.0
    for i in range(12):
        a = -90 + i * 30
        r1 = 35.0 if i % 2 == 0 else 29.0
        g.spike(g.di, scx, scy, a, 11.0, r1, 7.4 if i % 2 == 0 else 5.8)
    g.circle(g.di, scx, scy, 14.2)
    g.clear_circle(g.di, scx, scy, 2.0)
    # volcano cone with a crater notch
    g.polygon(g.di, [(6, 118), (22, 106), (38, 92), (50, 82), (57, 88), (64, 91),
                     (71, 88), (78, 82), (90, 92), (106, 106), (122, 118)])
    # lava channels cut through the cone
    g.clear_stroke(g.di, [(64, 93), (64, 110)], 3.2)
    g.clear_stroke(g.di, [(57, 94), (52, 101), (57, 107), (50, 114)], 3.0)
    g.clear_stroke(g.di, [(71, 94), (76, 101), (71, 107), (78, 114)], 3.0)
    # eruption flames licking up from the crater
    for s, dx, top in ((0, 0, 68), (-1, -9, 72), (1, 9, 72)):
        pts = catmull([(cx + s * 4, 89), (cx + dx * 0.6, 82),
                       (cx + dx, (82 + top) / 2), (cx + dx * 1.05, top)], 10)
        g.ribbon(g.di, pts, resample_widths([8.6, 7.0, 4.2, 0.6], len(pts)))


DRAWERS = {
    "skill_sword_7": draw_sword_7,
    "skill_sword_8": draw_sword_8,
    "skill_sword_9": draw_sword_9,
    "skill_sword_10": draw_sword_10,
    "skill_gun_7": draw_gun_7,
    "skill_gun_8": draw_gun_8,
    "skill_gun_9": draw_gun_9,
    "skill_gun_10": draw_gun_10,
    "skill_fist_7": draw_fist_7,
    "skill_fist_8": draw_fist_8,
    "skill_fist_9": draw_fist_9,
    "skill_fist_10": draw_fist_10,
}

# sheet metadata (Chinese names match scripts/core/game_constants.gd CLASS_INFO.moves)
SHEET_META = {
    "sword": {
        "cn": "霜鳍剑客", "glyph": "剑", "en": "SWORD",
        "accent": (120, 219, 255),
        "names": ["霜轮乱舞", "星潮裂隙", "千刃潮生", "沧溟剑域"],
    },
    "gun": {
        "cn": "星炮枪手", "glyph": "枪", "en": "GUN",
        "accent": (255, 176, 71),
        "names": ["回旋鱼雷", "星环弹幕", "轨道齐射", "天基炮阵"],
    },
    "fist": {
        "cn": "熔岩拳手", "glyph": "拳", "en": "FIST",
        "accent": (255, 107, 56),
        "names": ["怒涛连打", "鲸尾回旋", "怒海崩拳", "天地熔炉"],
    },
}


# --------------------------------------------------------------------------
# build + validation
# --------------------------------------------------------------------------
def ink_density(img: Image.Image) -> float:
    """Mean alpha coverage in percent (used to verify the tier density ramp)."""
    return ImageStat.Stat(img.getchannel("A")).mean[0] / 255.0 * 100.0


def build_icons() -> dict[str, Image.Image]:
    """Render all twelve icons to art/ui/ and return them in memory."""
    UI_DIR.mkdir(parents=True, exist_ok=True)
    icons: dict[str, Image.Image] = {}
    for cls in CLASSES:
        for tier in TIERS:
            name = f"skill_{cls}_{tier}"
            glyph = Glyph()
            DRAWERS[name](glyph)
            image = glyph.finish()
            image.save(UI_DIR / f"{name}.png", optimize=True)
            icons[name] = image
    return icons


def validate_icons(icons: dict[str, Image.Image]) -> dict[str, list[float]]:
    """Hard checks: size, RGBA, transparency, and increasing ink density."""
    densities: dict[str, list[float]] = {}
    for cls in CLASSES:
        row = []
        for tier in TIERS:
            name = f"skill_{cls}_{tier}"
            img = Image.open(UI_DIR / f"{name}.png")
            assert img.size == (SIZE, SIZE), f"{name}: wrong size {img.size}"
            assert img.mode == "RGBA", f"{name}: not RGBA ({img.mode})"
            alpha = img.getchannel("A")
            lo, hi = alpha.getextrema()
            assert lo == 0 and hi >= 250, f"{name}: alpha range {lo}..{hi}"
            for x, y in ((0, 0), (SIZE - 1, 0), (0, SIZE - 1), (SIZE - 1, SIZE - 1)):
                assert alpha.getpixel((x, y)) == 0, f"{name}: corner ({x},{y}) is not transparent"
            assert alpha.getbbox() is not None and alpha.getbbox() != (0, 0, SIZE, SIZE), \
                f"{name}: glyph touches the canvas edge"
            row.append(ink_density(img))
        assert all(row[i] < row[i + 1] for i in range(len(row) - 1)), \
            f"{cls}: ink density is not increasing: {row}"
        densities[cls] = row
    return densities


# --------------------------------------------------------------------------
# contact sheet
# --------------------------------------------------------------------------
def _load_font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont:
    candidates = [
        ("/System/Library/Fonts/Hiragino Sans GB.ttc", 2 if bold else 0),
        ("/System/Library/Fonts/STHeiti Medium.ttc" if bold else "/System/Library/Fonts/STHeiti Light.ttc", 0),
        ("/System/Library/Fonts/STHeiti Medium.ttc", 0),
        ("/System/Library/Fonts/Supplemental/Arial Unicode.ttf", 0),
        ("/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc" if bold
         else "/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc", 0),
        ("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf" if bold
         else "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 0),
    ]
    for path, index in candidates:
        if Path(path).exists():
            try:
                return ImageFont.truetype(path, size, index=index)
            except OSError:
                continue
    try:
        return ImageFont.load_default(size)
    except TypeError:  # very old Pillow
        return ImageFont.load_default()


def build_contact_sheet(icons: dict[str, Image.Image],
                        densities: dict[str, list[float]]) -> Path:
    """Compose a dark 3x4 review sheet: class rows x tier columns."""
    W, H = 1280, 1012
    BG = (9, 14, 23)
    CARD = (17, 26, 42)
    CARD_LINE = (36, 52, 76)
    TEXT = (238, 243, 250)
    SUB = (143, 162, 189)
    FAINT = (106, 126, 152)

    margin = 44
    rail_w = 84
    rail_gap = 18
    col_gap = 14
    card_w = (W - 2 * margin - rail_w - rail_gap - 3 * col_gap) // 4
    card_h = 252
    row_gap = 14
    top = 178
    cols_x = [margin + rail_w + rail_gap + j * (card_w + col_gap) for j in range(4)]
    rows_y = [top + i * (card_h + row_gap) for i in range(3)]

    sheet = Image.new("RGB", (W, H), BG)
    draw = ImageDraw.Draw(sheet)

    # faint dot lattice
    for gx in range(28, W, 32):
        for gy in range(28, H, 32):
            draw.point((gx, gy), fill=(19, 28, 42))

    # ---- header -----------------------------------------------------------
    draw.text((margin, 27), "SKILL GLYPHS V2  ·  TIER 7–10",
              font=_load_font(13, True), fill=(105, 168, 225))
    draw.text((margin, 47), "高阶技能图标 · 联系表", font=_load_font(36, True), fill=TEXT)
    draw.text((margin, 99),
              "12 枚 128×128 透明底白色 glyph · 4× 超采样绘制 · HUD 用 class accent 着色",
              font=_load_font(14), fill=SUB)
    draw.text((W - margin, 57), "art/ui/skill_{sword,gun,fist}_{7..10}.png",
              font=_load_font(12), fill=SUB, anchor="ra")
    draw.text((W - margin, 79), "tools/generate_skill_icons_v2.py",
              font=_load_font(12), fill=FAINT, anchor="ra")
    draw.line([(margin, 139), (W - margin, 139)], fill=(30, 44, 64), width=1)
    draw.line([(margin, 139), (margin + 70, 139)], fill=(88, 155, 215), width=3)

    # ---- column headers ---------------------------------------------------
    for j in range(4):
        cxk = cols_x[j] + card_w / 2
        draw.text((cxk, 160), f"TIER {TIERS[j]}", font=_load_font(13, True),
                  fill=(146, 170, 201), anchor="mm")

    # ---- cards -------------------------------------------------------------
    for i, cls in enumerate(CLASSES):
        accent = SHEET_META[cls]["accent"]
        y = rows_y[i]
        # row rail
        draw.rounded_rectangle([margin, y + 18, margin + 4, y + 66], radius=2, fill=accent)
        draw.text((margin + 16, y + 10), SHEET_META[cls]["glyph"],
                  font=_load_font(48, True), fill=TEXT, anchor="lt")
        draw.text((margin + 16, y + 72), SHEET_META[cls]["en"],
                  font=_load_font(12, True), fill=(150, 170, 195), anchor="lt")
        draw.text((margin + 16, y + 94), SHEET_META[cls]["cn"],
                  font=_load_font(13, True), fill=accent, anchor="lt")
        draw.text((margin + 16, y + 118), "TIER 7–10",
                  font=_load_font(11), fill=FAINT, anchor="lt")

        for j, tier in enumerate(TIERS):
            x = cols_x[j]
            name = f"skill_{cls}_{tier}"
            draw.rounded_rectangle([x, y, x + card_w, y + card_h], radius=16,
                                   fill=CARD, outline=CARD_LINE, width=1)

    # soft accent glow behind each glyph into the composited card
    glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    for i, cls in enumerate(CLASSES):
        accent = SHEET_META[cls]["accent"]
        for j in range(4):
            gx = cols_x[j] + card_w / 2
            gy = rows_y[i] + 96
            gd.ellipse([gx - 84, gy - 84, gx + 84, gy + 84], fill=accent + (26,))
    glow = glow.filter(ImageFilter.GaussianBlur(26))
    sheet = Image.alpha_composite(sheet.convert("RGBA"), glow).convert("RGB")
    draw = ImageDraw.Draw(sheet)

    # ---- glyphs + card captions -------------------------------------------
    icon_px = 168
    for i, cls in enumerate(CLASSES):
        for j, tier in enumerate(TIERS):
            x = cols_x[j]
            y = rows_y[i]
            name = f"skill_{cls}_{tier}"
            small = icons[name].resize((icon_px, icon_px), Image.Resampling.LANCZOS)
            sheet.paste(small, (x + (card_w - icon_px) // 2, y + 8), small)
            draw.text((x + 18, y + 186), SHEET_META[cls]["names"][j],
                      font=_load_font(21, True), fill=TEXT, anchor="lt")
            draw.text((x + 18, y + 220), f"{name}.png",
                      font=_load_font(11), fill=FAINT, anchor="lt")
            draw.text((x + card_w - 18, y + 220), f"ink {densities[cls][j]:.1f}%",
                      font=_load_font(11), fill=FAINT, anchor="rt")

    # ---- footer -------------------------------------------------------------
    draw.line([(margin, 974), (W - margin, 974)], fill=(30, 44, 64), width=1)
    draw.text((margin, 985),
              "Pillow 程序化生成 · 可重复运行：python3 tools/generate_skill_icons_v2.py",
              font=_load_font(11), fill=FAINT, anchor="lt")
    draw.text((W - margin, 985), "tests/screens/skill_icons_v2_sheet.png",
              font=_load_font(11), fill=FAINT, anchor="rt")

    SHEET_PATH.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(SHEET_PATH, optimize=True)
    return SHEET_PATH


# --------------------------------------------------------------------------
def main() -> int:
    icons = build_icons()
    densities = validate_icons(icons)
    sheet = build_contact_sheet(icons, densities)

    print("Generated 12 skill glyphs:")
    for cls in CLASSES:
        for j, tier in enumerate(TIERS):
            name = f"skill_{cls}_{tier}.png"
            print(f"  art/ui/{name:<22s} 128x128 RGBA  ink {densities[cls][j]:5.1f}%")
        print(f"  density {cls}: " + " -> ".join(f"{d:.1f}%" for d in densities[cls]))
    print(f"Contact sheet: {sheet.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
