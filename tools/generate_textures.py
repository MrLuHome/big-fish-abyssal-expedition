#!/usr/bin/env python3
"""Procedural texture generator for the 火柴人ds Godot project.

Everything in art/environments, art/vfx and art/ui is generated locally from
deterministic seeds.  No network images, third-party art or Godot imports are
used.  The only dependencies are numpy and Pillow.

Usage (from the project root or anywhere):

    /Users/lu/.dsh/dsh-runtimes/dsh-primary-runtime/dependencies/python/bin/python3 \
        tools/generate_textures.py

Optional:
    --only environments|vfx|decals|icons   only rebuild one group
    --list                                  print the output manifest and exit

Design notes
------------
* Environment maps are toroidal: spectral noise is generated in the Fourier
  domain, Voronoi cells use wrapped distances, cracks are drawn through a 3x3
  tiled canvas, and blurs/gradients wrap.  They tile seamlessly on both axes.
* Normal maps are tangent-space RGB with OpenGL / Godot +Y-up convention:
  flat is (128, 128, 255); green tilts toward the top of the image when the
  surface faces up in tangent space.  Height is differentiated as
  n = normalize(-dh/dx, +dh/drow, 1).
* VFX and decals are RGBA with black RGB outside the shape and grayscale
  luminance inside.  RGB is the additive emission mask (tintable), alpha is
  coverage.  They work with additive HDR materials and with alpha-blended
  emission decals.
* UI icons are RGBA with un-premultiplied white/gray RGB and antialiased
  alpha, plus a subtle white halo, so they tint cleanly with modulate.
"""

from __future__ import annotations

import argparse
import math
import sys
from pathlib import Path
from typing import Iterable, Sequence

import numpy as np
from PIL import Image, ImageDraw, ImageFilter


ROOT = Path(__file__).resolve().parent.parent
ENV_DIR = ROOT / "art" / "environments"
VFX_DIR = ROOT / "art" / "vfx"
UI_DIR = ROOT / "art" / "ui"

TAU = 2.0 * math.pi


# ---------------------------------------------------------------------------
# Small shared math / IO helpers
# ---------------------------------------------------------------------------


def smoothstep(e0: float, e1: float, x):
    """Smooth Hermite step.  Also accepts e0 > e1 for a descending ramp."""
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def normalize_std(a):
    a = a - np.mean(a)
    s = float(np.std(a))
    return a / s if s > 1e-12 else a


def to_u8(a):
    return np.clip(np.rint(np.asarray(a) * 255.0), 0, 255).astype(np.uint8)


def save_rgb(path: Path, rgb):
    arr = to_u8(rgb)
    if arr.ndim == 2:
        arr = np.repeat(arr[..., None], 3, axis=2)
    Image.fromarray(arr, "RGB").save(path, optimize=True)


def save_rgba(path: Path, rgb, alpha):
    arr = np.dstack([to_u8(rgb), to_u8(alpha)])
    Image.fromarray(arr, "RGBA").save(path, optimize=True)


def save_gray_rgb(path: Path, gray):
    arr = to_u8(gray)
    save_rgb(path, np.repeat(arr[..., None], 3, axis=2).astype(np.float32) / 255.0)


def torus_delta(a, b):
    d = a - b
    return (d + 0.5) % 1.0 - 0.5


def torus_distance(points, p):
    d = torus_delta(points, p[None, :])
    return np.sqrt(np.sum(d * d, axis=1))


# ---------------------------------------------------------------------------
# Periodic fields, noise, blur, Voronoi
# ---------------------------------------------------------------------------


def spectral_noise(
    shape: tuple[int, int],
    rng: np.random.Generator,
    *,
    beta: float = 2.0,
    low: float = 0.0,
    high: float = 0.5,
    stretch: float = 1.0,
    angle: float = 0.0,
) -> np.ndarray:
    """Band-limited fractal noise, exactly periodic in both axes.

    Frequencies are in cycles per tile (0..N/2).  ``stretch`` > 1 elongates
    features along ``angle`` (radians).
    """
    h, w = shape
    white = rng.standard_normal((h, w)).astype(np.float64)
    F = np.fft.rfft2(white)
    fy = (np.fft.fftfreq(h) * h)[:, None]
    fx = (np.fft.rfftfreq(w) * w)[None, :]
    if angle:
        ca, sa = math.cos(angle), math.sin(angle)
        u = fx * ca + fy * sa
        v = -fx * sa + fy * ca
    else:
        u, v = fx, fy
    fr = np.sqrt((u / max(stretch, 1e-6)) ** 2 + v ** 2)
    mask = (fr >= low) & (fr <= high) & (fr > 0.0)
    amp = np.where(mask, np.maximum(fr, 1e-6) ** (-beta), 0.0)
    field = np.fft.irfft2(F * amp, s=shape)
    return normalize_std(field).astype(np.float32)


def periodic_blur(arr, sigma: float) -> np.ndarray:
    if sigma <= 0:
        return np.asarray(arr, dtype=np.float32).copy()
    a = np.asarray(arr, dtype=np.float32)
    h, w = a.shape
    fy = np.fft.fftfreq(h)[:, None]
    fx = np.fft.rfftfreq(w)[None, :]
    kernel = np.exp(-2.0 * (math.pi * sigma) ** 2 * (fx * fx + fy * fy))
    return np.fft.irfft2(np.fft.rfft2(a) * kernel, s=a.shape).astype(np.float32)


def blur_nonperiodic(arr, sigma: float) -> np.ndarray:
    """Gaussian blur with zero-padding (used by non-tiling VFX/decals)."""
    if sigma <= 0:
        return np.asarray(arr, dtype=np.float32).copy()
    a = np.asarray(arr, dtype=np.float32)
    pad = int(math.ceil(sigma * 3.2)) + 2
    ap = np.pad(a, pad, mode="constant")
    h, w = ap.shape
    fy = np.fft.fftfreq(h)[:, None]
    fx = np.fft.rfftfreq(w)[None, :]
    kernel = np.exp(-2.0 * (math.pi * sigma) ** 2 * (fx * fx + fy * fy))
    out = np.fft.irfft2(np.fft.rfft2(ap) * kernel, s=ap.shape).astype(np.float32)
    return out[pad:-pad, pad:-pad]


def periodic_gradient(a):
    """Central-difference gradient with wrap-around: (d/dcol, d/drow)."""
    a = np.asarray(a, dtype=np.float32)
    gx = (np.roll(a, -1, axis=1) - np.roll(a, 1, axis=1)) * 0.5
    gy = (np.roll(a, -1, axis=0) - np.roll(a, 1, axis=0)) * 0.5
    return gx, gy


def height_to_normal(h, rms_slope: float) -> np.ndarray:
    """OpenGL/+Y-up tangent-space normal from a periodic height field."""
    gx, gy = periodic_gradient(h)
    rms = math.sqrt(float(np.mean(gx * gx + gy * gy)))
    k = rms_slope / max(rms, 1e-9)
    nx = -gx * k
    ny = gy * k
    nz = np.ones_like(nx)
    inv = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz)
    return np.stack([nx * inv, ny * inv, nz * inv], axis=-1)


def normal_to_rgb(n):
    return np.clip(n * 0.5 + 0.5, 0.0, 1.0)


def poisson_points(n: int, rng: np.random.Generator, min_dist: float = 0.10, tries: int = 28):
    """Best-candidate (Mitchell) sampling on a torus, deterministic for a seed."""
    pts = []
    for _ in range(n):
        best = None
        best_d = -1.0
        for _ in range(tries):
            cand = rng.random(2)
            if not pts:
                best = cand
                break
            d = float(np.min(torus_distance(np.asarray(pts), cand)))
            if d > best_d:
                best_d = d
                best = cand
        pts.append(best)
    return np.asarray(pts, dtype=np.float32)


def torus_voronoi(shape: tuple[int, int], points):
    """Nearest/second-nearest site and cell id on a unit torus."""
    h, w = shape
    u = (np.arange(w, dtype=np.float32) + 0.5) / w
    v = (np.arange(h, dtype=np.float32) + 0.5) / h
    U, V = np.meshgrid(u, v)
    d1 = np.full((h, w), 1e9, dtype=np.float32)
    d2 = np.full((h, w), 1e9, dtype=np.float32)
    ids = np.zeros((h, w), dtype=np.int32)
    for i, (px, py) in enumerate(points):
        dx = np.abs(U - px)
        dx = np.minimum(dx, 1.0 - dx)
        dy = np.abs(V - py)
        dy = np.minimum(dy, 1.0 - dy)
        d = dx * dx + dy * dy
        nearer = d < d1
        d2 = np.where(nearer, d1, np.minimum(d2, d))
        ids = np.where(nearer, i, ids)
        d1 = np.where(nearer, d, d1)
    return np.sqrt(d1), np.sqrt(d2), ids


def sample_periodic(field, xs, ys):
    """Bilinear lookup of a periodic field at normalized coordinates."""
    h, w = field.shape
    x = np.asarray(xs, dtype=np.float64) * w
    y = np.asarray(ys, dtype=np.float64) * h
    x0 = np.floor(x).astype(np.int64)
    y0 = np.floor(y).astype(np.int64)
    tx = (x - x0).astype(np.float32)
    ty = (y - y0).astype(np.float32)
    x0 %= w
    y0 %= h
    x1 = (x0 + 1) % w
    y1 = (y0 + 1) % h
    a = field[y0, x0] * (1 - tx) + field[y0, x1] * tx
    b = field[y1, x0] * (1 - tx) + field[y1, x1] * tx
    return a * (1 - ty) + b * ty


# ---------------------------------------------------------------------------
# Tileable crack drawing / fracture growth
# ---------------------------------------------------------------------------


def rasterize_polylines(
    size: int,
    paths: Sequence[dict],
    *,
    supersample: int = 2,
    tileable: bool = False,
    blur: float = 0.0,
) -> np.ndarray:
    """Antialiased variable-width polylines.

    Each path is ``{"points": [(x,y), ...], "widths": [px, ...]}`` in normalized
    coordinates; widths are in pixels of the final image.  When ``tileable``,
    the geometry is drawn nine times on a 3x3 canvas and the center tile is
    cropped, so lines crossing an edge wrap seamlessly.
    """
    s = size * supersample
    if tileable:
        canvas = Image.new("L", (3 * s, 3 * s), 0)
        base = s
    else:
        canvas = Image.new("L", (s, s), 0)
        base = 0
    draw = ImageDraw.Draw(canvas)
    offsets = (
        [(ox * s, oy * s) for ox in (-1, 0, 1) for oy in (-1, 0, 1)]
        if tileable
        else [(0, 0)]
    )
    for path in paths:
        pts = np.asarray(path["points"], dtype=np.float64) * s
        if len(pts) < 2:
            continue
        widths = path.get("widths")
        if widths is None:
            widths = np.full(len(pts), float(path.get("width", 1.0)))
        widths = np.asarray(widths, dtype=np.float64)
        if widths.ndim == 0:
            widths = np.full(len(pts), float(widths))
        for ox, oy in offsets:
            p = pts + np.array([ox + base, oy + base], dtype=np.float64)
            for i in range(len(p) - 1):
                w = max(1, int(round(0.5 * (widths[i] + widths[i + 1]) * supersample)))
                draw.line(
                    [(float(p[i, 0]), float(p[i, 1])), (float(p[i + 1, 0]), float(p[i + 1, 1]))],
                    fill=255,
                    width=w,
                )
            for i in range(len(p)):
                w = max(1, int(round(widths[i] * supersample)))
                r = w * 0.5
                draw.ellipse(
                    [float(p[i, 0] - r), float(p[i, 1] - r), float(p[i, 0] + r), float(p[i, 1] + r)],
                    fill=255,
                )
    if tileable:
        canvas = canvas.crop((s, s, 2 * s, 2 * s))
    img = canvas.resize((size, size), Image.Resampling.LANCZOS)
    arr = np.asarray(img, dtype=np.float32) / 255.0
    if blur > 0:
        arr = periodic_blur(arr, blur) if tileable else blur_nonperiodic(arr, blur)
    return np.clip(arr, 0.0, 1.0)


def grow_fracture(rng, paths: list, x, y, angle, length, width, depth, cfg: dict):
    """Random-walk fracture with recursive side branches.

    Coordinates are normalized.  ``length`` is normalized; widths are final
    pixels.  For non-tiling decals, cfg["bounds"] and cfg["max_reach"] stop the
    walk before it leaves the art.  For floor/wall cracks, no bounds are used
    and rasterization wraps the geometry.
    """
    total = float(length)
    remaining = total
    pts = [(float(x), float(y))]
    ws = [float(width)]
    step_lo, step_hi = cfg["step"]
    bounds = cfg.get("bounds")
    max_reach = cfg.get("max_reach")
    center = cfg.get("center", (0.5, 0.5))
    bulge = cfg.get("bulge")
    while remaining > 0.6:
        step = min(remaining, float(rng.uniform(step_lo, step_hi)))
        angle += float(rng.normal(0.0, cfg["wobble"]))
        if cfg.get("bias_radial"):
            target = math.atan2(center[1] - y, center[0] - x)
            da = (target - angle + math.pi) % TAU - math.pi
            angle += da * cfg["bias_radial"]
        nx = x + math.cos(angle) * step
        ny = y + math.sin(angle) * step
        if bounds is not None:
            if not (bounds[0] <= nx <= bounds[1] and bounds[0] <= ny <= bounds[1]):
                break
        if max_reach is not None:
            if math.hypot(nx - center[0], ny - center[1]) > max_reach:
                break
        x, y = nx, ny
        remaining -= step
        t = 1.0 - max(remaining, 0.0) / total
        w = float(width) * ((1.0 - t) ** cfg.get("taper", 0.85)) + cfg.get("min_width", 0.55)
        if bulge:
            amp, freq, phase = bulge
            w *= 1.0 + amp * math.sin(t * freq + phase)
        w = max(cfg.get("min_width", 0.55), w)
        pts.append((float(x), float(y)))
        ws.append(float(w))
        if (
            depth < cfg.get("max_depth", 0)
            and rng.random() < cfg.get("branch_prob", 0.0)
            and remaining > step * 1.1
        ):
            side = 1.0 if rng.random() < 0.5 else -1.0
            b_angle = angle + side * float(rng.uniform(*cfg.get("branch_angle", (0.35, 0.95))))
            b_len = remaining * float(rng.uniform(*cfg.get("branch_len", (0.30, 0.60))))
            b_width = float(width) * float(rng.uniform(*cfg.get("branch_width", (0.42, 0.66))))
            grow_fracture(rng, paths, x, y, b_angle, b_len, b_width, depth + 1, cfg)
    if len(pts) >= 2:
        paths.append({"points": pts, "widths": ws})


def make_floor_cracks(rng, size: int = 1024):
    """Hairline fractures for the basalt floor, in normalized coordinates."""
    paths: list = []
    cfg = {
        "step": (8.0 / size, 20.0 / size),
        "wobble": 0.31,
        "taper": 0.9,
        "min_width": 0.58,
        "branch_prob": 0.10,
        "branch_angle": (0.45, 1.05),
        "branch_len": (0.22, 0.50),
        "branch_width": (0.50, 0.72),
        "max_depth": 2,
    }
    # Long, wandering primary fractures.
    for _ in range(7):
        grow_fracture(
            rng,
            paths,
            rng.random(),
            rng.random(),
            rng.uniform(0.0, TAU),
            rng.uniform(0.24, 0.52),
            rng.uniform(1.7, 2.6),
            0,
            cfg,
        )
    # Short secondary hairlines.
    cfg2 = dict(cfg)
    cfg2.update({"branch_prob": 0.07, "max_depth": 1, "step": (7.0 / size, 16.0 / size)})
    for _ in range(5):
        grow_fracture(
            rng,
            paths,
            rng.random(),
            rng.random(),
            rng.uniform(0.0, TAU),
            rng.uniform(0.08, 0.22),
            rng.uniform(1.1, 1.6),
            0,
            cfg2,
        )
    return paths


def make_wall_cracks(rng, size: int = 512):
    paths: list = []
    cfg = {
        "step": (7.0 / size, 17.0 / size),
        "wobble": 0.30,
        "taper": 0.9,
        "min_width": 0.55,
        "branch_prob": 0.12,
        "branch_angle": (0.45, 1.0),
        "branch_len": (0.25, 0.55),
        "branch_width": (0.50, 0.72),
        "max_depth": 2,
    }
    for _ in range(5):
        grow_fracture(
            rng,
            paths,
            rng.random(),
            rng.random(),
            rng.uniform(0.0, TAU),
            rng.uniform(0.16, 0.42),
            rng.uniform(1.3, 2.2),
            0,
            cfg,
        )
    cfg2 = dict(cfg)
    cfg2.update({"branch_prob": 0.06, "max_depth": 1})
    for _ in range(3):
        grow_fracture(
            rng,
            paths,
            rng.random(),
            rng.random(),
            rng.uniform(0.0, TAU),
            rng.uniform(0.06, 0.16),
            rng.uniform(1.0, 1.4),
            0,
            cfg2,
        )
    return paths


def scatter_pits(
    shape: tuple[int, int],
    rng: np.random.Generator,
    *,
    count: int,
    radius_range=(1.0, 4.5),
    depth_range=(0.35, 0.95),
    cluster_field=None,
    cluster_strength: float = 0.65,
    lognormal: bool = True,
    accept: float = 0.55,
):
    """Scatter soft-edged vesicle pits.  Returns a mask in [0, 1]."""
    h, w = shape
    pits = np.zeros((h, w), dtype=np.float32)
    made = 0
    attempts = 0
    while made < count and attempts < count * 8:
        attempts += 1
        cx = rng.random()
        cy = rng.random()
        if cluster_field is not None and rng.random() > accept + cluster_strength * float(
            np.clip(0.5 + 0.5 * sample_periodic(cluster_field, cx, cy), 0.0, 1.0)
        ):
            continue
        if lognormal:
            r = float(np.clip(rng.lognormal(mean=0.55, sigma=0.55), radius_range[0], radius_range[1]))
        else:
            r = float(rng.uniform(*radius_range))
        depth = float(rng.uniform(*depth_range))
        x = cx * w
        y = cy * h
        rr = int(math.ceil(r * 1.25)) + 2
        xs = np.arange(int(math.floor(x)) - rr, int(math.floor(x)) + rr + 1)
        ys = np.arange(int(math.floor(y)) - rr, int(math.floor(y)) + rr + 1)
        dx = (xs[None, :] - x + w * 0.5) % w - w * 0.5
        dy = (ys[:, None] - y + h * 0.5) % h - h * 0.5
        d2 = dx * dx + dy * dy
        prof = np.clip(1.0 - d2 / (r * r), 0.0, 1.0) ** 2
        prof[d2 >= r * r] = 0.0
        iy = ys % h
        ix = xs % w
        sub = pits[np.ix_(iy, ix)]
        np.maximum(sub, (depth * prof).astype(np.float32), out=sub)
        made += 1
    return pits


# ---------------------------------------------------------------------------
# A. Basalt floor PBR set (1024, seamless)
# ---------------------------------------------------------------------------


def build_basalt_floor():
    S = 1024
    rng = np.random.default_rng(0xBA5A17)

    # Periodic noise fields -------------------------------------------------
    n_low = spectral_noise((S, S), rng, beta=2.35, low=0.6, high=5.0)
    n_low2 = spectral_noise((S, S), rng, beta=2.2, low=1.0, high=7.0)
    n_mid = spectral_noise((S, S), rng, beta=1.85, low=4.0, high=20.0)
    n_mid2 = spectral_noise((S, S), rng, beta=1.75, low=8.0, high=44.0)
    n_micro = spectral_noise(
        (S, S), rng, beta=1.30, low=16.0, high=110.0, stretch=1.25, angle=0.35
    )
    n_micro2 = spectral_noise(
        (S, S), rng, beta=1.25, low=28.0, high=170.0, stretch=1.18, angle=-1.0
    )
    n_fine = spectral_noise((S, S), rng, beta=0.95, low=55.0, high=260.0)
    n_grain = spectral_noise((S, S), rng, beta=0.45, low=120.0, high=480.0)
    n_hue = spectral_noise((S, S), rng, beta=2.1, low=1.0, high=6.0)
    n_warp1 = spectral_noise((S, S), rng, beta=2.5, low=0.7, high=4.5)
    n_warp2 = spectral_noise((S, S), rng, beta=2.5, low=0.7, high=4.5)
    n_warp3 = spectral_noise((S, S), rng, beta=1.9, low=4.0, high=13.0)
    n_warp4 = spectral_noise((S, S), rng, beta=1.9, low=4.0, high=13.0)

    # Irregular slab mosaic: toroidal Voronoi with a gentle domain warp -----
    pts = poisson_points(30, rng, min_dist=0.105, tries=28)
    u = (np.arange(S, dtype=np.float32) + 0.5) / S
    v = (np.arange(S, dtype=np.float32) + 0.5) / S
    U, V = np.meshgrid(u, v)
    Uw = (U + 0.046 * n_warp1 + 0.012 * n_warp3) % 1.0
    Vw = (V + 0.046 * n_warp2 + 0.012 * n_warp4) % 1.0
    f1, f2, cid = torus_voronoi((S, S), pts)
    gap = (f2 - f1).astype(np.float32)

    n_cells = len(pts)
    cell_tone = rng.uniform(-0.10, 0.10, n_cells).astype(np.float32)
    cell_h = rng.uniform(-0.5, 0.5, n_cells).astype(np.float32)
    cell_warm = rng.uniform(-0.5, 0.5, n_cells).astype(np.float32)

    # Edge masks.  gap is the F2-F1 measure; its zero set is the seam network.
    gap_j = gap + 0.0030 * n_mid2 + 0.0015 * n_fine + 0.0010 * n_micro
    seam = 1.0 - smoothstep(0.0008, 0.0105, gap_j)
    plateau = smoothstep(0.0, 0.026, gap_j)
    rim = np.exp(-(((gap_j - 0.0125) / 0.0065) ** 2)).astype(np.float32) * plateau

    # Hairline cracks --------------------------------------------------------
    crack_paths = make_floor_cracks(rng, S)
    crack = rasterize_polylines(S, crack_paths, supersample=2, tileable=True, blur=0.45)
    # Slight erosion shadow around the cracks, useful for height and roughness.
    crack_soft = periodic_blur(crack, 1.7)

    # Vesicular basalt pits --------------------------------------------------
    pits_small = scatter_pits(
        (S, S),
        rng,
        count=1250,
        radius_range=(0.8, 4.2),
        depth_range=(0.35, 0.85),
        cluster_field=n_mid,
        cluster_strength=0.65,
        accept=0.45,
    )
    pits_large = scatter_pits(
        (S, S),
        rng,
        count=42,
        radius_range=(3.8, 8.5),
        depth_range=(0.45, 0.9),
        cluster_field=n_mid2,
        cluster_strength=0.55,
        accept=0.40,
        lognormal=False,
    )
    pits = np.clip(pits_small * 0.9 + pits_large, 0.0, 1.0)
    pits_soft = periodic_blur(pits, 0.7)

    # Moisture mask: low-lying patches, seams and cracks hold a thin wet film.
    # Not the whole floor: only the upper tail of this field becomes wet.
    wet_field = (
        0.95 * n_low
        + 0.38 * n_mid
        + 0.16 * n_mid2
        + 0.24 * seam
        + 0.22 * crack
        + 0.30 * (plateau - 1.0)
    )
    q_lo, q_hi = np.quantile(wet_field, [0.62, 0.94])
    wet = smoothstep(float(q_lo), float(q_hi), wet_field).astype(np.float32)
    wet = np.clip(wet + 0.30 * seam + 0.25 * crack, 0.0, 1.0)
    wet_soft = periodic_blur(wet, 3.0)
    wet = np.clip(wet * 0.75 + wet_soft * 0.25, 0.0, 1.0)

    # Height field -----------------------------------------------------------
    h = plateau * (
        0.43
        + 0.11 * cell_h[cid]
        + 0.075 * n_low
        + 0.045 * n_mid
    )
    h += plateau * (1.0 - 0.55 * wet) * (
        0.055 * n_micro + 0.032 * n_micro2 + 0.013 * n_fine + 0.0045 * n_grain
    )
    h += 0.045 * rim
    h -= (0.20 * pits_soft + 0.10 * pits) * (1.0 - 0.55 * wet)
    h -= 0.145 * crack
    h -= 0.030 * crack_soft

    # Normal map -------------------------------------------------------------
    nrm = height_to_normal(h, rms_slope=0.185)
    normal_rgb = normal_to_rgb(nrm)

    # Roughness: dry basalt ~0.68-0.82, wet patches/seams/cracks ~0.25-0.45 ---
    raw_rough = (
        0.715
        + 0.050 * n_mid
        + 0.032 * n_micro
        + 0.026 * n_fine
        + 0.014 * n_grain
        + 0.085 * pits
        - 0.350 * wet
        - 0.120 * seam
        - 0.170 * crack
    )
    rlo, rhi = np.quantile(raw_rough, [0.004, 0.996])
    rough = 0.25 + 0.60 * np.clip((raw_rough - rlo) / (rhi - rlo), 0.0, 1.0)
    rough = rough.astype(np.float32)

    # Albedo: very dark, low-saturation blue-black basalt --------------------
    base = np.array([0.104, 0.123, 0.150], dtype=np.float32)  # ~27, 31, 38 sRGB
    tone = (
        1.0
        + 0.060 * n_low
        + 0.032 * n_mid
        + 0.040 * n_micro
        + 0.018 * n_fine
        + 0.010 * n_grain
    )
    tone = tone + cell_tone[cid] * plateau
    col = base[None, None, :] * tone[..., None]

    # Low-saturation cool / charcoal drift, kept subtle.
    col[..., 0] *= 1.0 + 0.085 * n_hue + 0.055 * cell_warm[cid]
    col[..., 1] *= 1.0 + 0.035 * n_hue + 0.015 * cell_warm[cid]
    col[..., 2] *= 1.0 - 0.020 * n_hue - 0.055 * cell_warm[cid]

    # Dark seams and fracture lines.
    col *= (1.0 - 0.56 * seam)[..., None]
    col *= (1.0 - 0.58 * crack)[..., None]
    col *= (1.0 - 0.30 * crack_soft)[..., None]
    # Worn, slightly mineral-rich bevel just inside the seams.
    col += rim[..., None] * np.array([0.010, 0.013, 0.017], dtype=np.float32)

    # Vesicles read as dark pits; damp areas are a little darker and cooler.
    col *= (1.0 - 0.44 * pits)[..., None]
    col[..., 0] *= 1.0 - 0.235 * wet
    col[..., 1] *= 1.0 - 0.205 * wet
    col[..., 2] *= 1.0 - 0.165 * wet

    # Sparse, tiny cold mineral flecks; enough to catch the eye at close range.
    fleck_src = 0.72 * n_grain + 0.42 * n_fine + 0.25 * n_micro2
    fleck = smoothstep(2.05, 3.05, fleck_src) * (1.0 - 0.65 * wet)
    col += fleck[..., None] * np.array([0.052, 0.064, 0.082], dtype=np.float32)
    # A few larger, softer feldspar blotches.
    fleck2 = smoothstep(2.2, 3.2, 0.7 * n_micro + 0.45 * n_mid2) * (1.0 - 0.5 * wet)
    col += fleck2[..., None] * np.array([0.022, 0.028, 0.036], dtype=np.float32)

    # Wet film specular darkening is not baked into albedo strongly; keep it dark.
    col = np.clip(col, 0.0, 1.0)

    save_rgb(ENV_DIR / "basalt_albedo.png", col)
    save_rgb(ENV_DIR / "basalt_normal.png", normal_rgb)
    save_gray_rgb(ENV_DIR / "basalt_roughness.png", rough)

    return {
        "normal_mean": normal_rgb.reshape(-1, 3).mean(axis=0),
        "normal_std": normal_rgb.reshape(-1, 3).std(axis=0),
        "rough_mean": float(rough.mean()),
        "rough_quantiles": np.quantile(rough, [0.0, 0.05, 0.25, 0.5, 0.75, 0.95, 1.0]).tolist(),
        "wet_fraction": float((rough < 0.45).mean()),
        "albedo_mean": col.reshape(-1, 3).mean(axis=0),
        "albedo_minmax": (float(col.min()), float(col.max())),
    }


# ---------------------------------------------------------------------------
# B. Dark basalt block wall / column set (512, seamless)
# ---------------------------------------------------------------------------


def build_stone_wall():
    S = 512
    rng = np.random.default_rng(0x570EA1)

    n_low = spectral_noise((S, S), rng, beta=2.25, low=0.6, high=5.0)
    n_mid = spectral_noise((S, S), rng, beta=1.80, low=3.0, high=18.0)
    n_mid2 = spectral_noise((S, S), rng, beta=1.65, low=7.0, high=36.0)
    n_micro = spectral_noise(
        (S, S), rng, beta=1.30, low=14.0, high=80.0, stretch=1.30, angle=math.radians(84)
    )
    n_fine = spectral_noise((S, S), rng, beta=0.95, low=40.0, high=190.0)
    n_grain = spectral_noise((S, S), rng, beta=0.45, low=80.0, high=245.0)
    n_warp1 = spectral_noise((S, S), rng, beta=2.4, low=0.7, high=4.5)
    n_warp2 = spectral_noise((S, S), rng, beta=2.4, low=0.7, high=4.5)
    n_warp3 = spectral_noise((S, S), rng, beta=1.9, low=4.0, high=12.0)
    n_warp4 = spectral_noise((S, S), rng, beta=1.9, low=4.0, high=12.0)
    n_damp = spectral_noise(
        (S, S), rng, beta=2.0, low=1.2, high=9.0, stretch=3.0, angle=math.pi / 2.0
    )

    # Ashlar layout: 4 courses, 3-4 blocks per course, all wrapping in x.
    row_edges = np.array([0.0, 0.236, 0.492, 0.752, 1.0], dtype=np.float32)
    block_counts = [3, 4, 3, 4]
    layouts = []
    for r, nb in enumerate(block_counts):
        weights = rng.uniform(0.72, 1.30, nb)
        weights /= weights.sum()
        edges = np.concatenate([[0.0], np.cumsum(weights)]).astype(np.float32)
        edges[-1] = 1.0
        layouts.append(edges)

    u = (np.arange(S, dtype=np.float32) + 0.5) / S
    v = (np.arange(S, dtype=np.float32) + 0.5) / S
    U, V = np.meshgrid(u, v)
    Uw = (U + 0.0060 * n_warp1 + 0.0017 * n_warp3) % 1.0
    Vw = (V + 0.0060 * n_warp2 + 0.0017 * n_warp4) % 1.0

    row_idx = np.clip(np.searchsorted(row_edges, Vw, side="right") - 1, 0, 3).astype(np.int32)
    d_h = np.zeros((S, S), dtype=np.float32)
    d_v = np.zeros((S, S), dtype=np.float32)
    block_idx = np.zeros((S, S), dtype=np.int32)
    for r in range(4):
        m = row_idx == r
        top = float(row_edges[r])
        bot = float(row_edges[r + 1])
        d_v[m] = np.minimum(Vw[m] - top, bot - Vw[m])
        edges = layouts[r]
        b = np.searchsorted(edges, Uw[m], side="right") - 1
        b = np.clip(b, 0, len(edges) - 2)
        d_h[m] = np.minimum(Uw[m] - edges[b], edges[b + 1] - Uw[m])
        block_idx[m] = b
    block_id = row_idx * 8 + block_idx
    n_blocks = 32
    block_tone = rng.uniform(-0.11, 0.11, n_blocks).astype(np.float32)
    block_h = rng.uniform(-0.5, 0.5, n_blocks).astype(np.float32)
    block_warm = rng.uniform(-0.5, 0.5, n_blocks).astype(np.float32)

    d_px = np.minimum(d_h, d_v) * S
    # Hand-hewn ragged edges and chipped corners.
    d_j = d_px + 2.1 * n_mid + 1.15 * n_mid2 + 0.65 * n_fine + 0.35 * n_micro
    stone = smoothstep(0.9, 4.0, d_j)
    plateau = smoothstep(0.0, 15.0, d_j)
    rim = np.exp(-(((d_j - 9.0) / 4.2) ** 2)).astype(np.float32) * stone
    mortar = 1.0 - stone

    # Cracks and basalt vesicles.
    crack_paths = make_wall_cracks(rng, S)
    crack = rasterize_polylines(S, crack_paths, supersample=3, tileable=True, blur=0.35)
    crack_soft = periodic_blur(crack, 1.2)
    pits_small = scatter_pits(
        (S, S),
        rng,
        count=360,
        radius_range=(0.7, 3.0),
        depth_range=(0.35, 0.85),
        cluster_field=n_mid,
        cluster_strength=0.60,
        accept=0.45,
    )
    pits_large = scatter_pits(
        (S, S),
        rng,
        count=20,
        radius_range=(2.5, 6.0),
        depth_range=(0.45, 0.9),
        cluster_field=n_mid2,
        cluster_strength=0.55,
        accept=0.35,
        lognormal=False,
    )
    pits = np.clip(pits_small * 0.9 + pits_large, 0.0, 1.0)
    pits_soft = periodic_blur(pits, 0.55)

    # Height -----------------------------------------------------------------
    h = plateau * (
        0.50
        + 0.11 * block_h[block_id]
        + 0.080 * n_low
        + 0.045 * n_mid
    )
    h += plateau * (
        0.058 * n_micro + 0.030 * n_mid2 + 0.014 * n_fine + 0.005 * n_grain
    )
    h += 0.055 * rim
    h -= 0.18 * pits_soft + 0.09 * pits
    h -= 0.13 * crack
    h -= 0.025 * crack_soft

    nrm = height_to_normal(h, rms_slope=0.215)
    normal_rgb = normal_to_rgb(nrm)

    # Albedo -----------------------------------------------------------------
    base = np.array([0.108, 0.124, 0.146], dtype=np.float32)  # ~28, 32, 37 sRGB
    tone = (
        1.0
        + 0.065 * n_low
        + 0.040 * n_mid
        + 0.040 * n_micro
        + 0.018 * n_fine
        + 0.010 * n_grain
        + block_tone[block_id]
    )
    stone_col = base[None, None, :] * tone[..., None]
    stone_col[..., 0] *= 1.0 + 0.080 * block_warm[block_id] + 0.050 * n_low
    stone_col[..., 1] *= 1.0 + 0.020 * block_warm[block_id] + 0.020 * n_low
    stone_col[..., 2] *= 1.0 - 0.085 * block_warm[block_id] - 0.035 * n_low

    # Slightly lighter, cool worn edges.
    stone_col += rim[..., None] * np.array([0.018, 0.022, 0.027], dtype=np.float32)
    stone_col *= (1.0 - 0.58 * crack)[..., None]
    stone_col *= (1.0 - 0.28 * crack_soft)[..., None]
    stone_col *= (1.0 - 0.46 * pits)[..., None]

    # Damp streaks: a soft vertical darkening, not a roughness map.
    damp = smoothstep(0.1, 1.8, n_damp)
    stone_col *= (1.0 - 0.13 * damp)[..., None]

    # Mineral flecks.
    fleck_src = 0.72 * n_grain + 0.44 * n_fine + 0.25 * n_micro
    fleck = smoothstep(2.05, 3.1, fleck_src)
    stone_col += fleck[..., None] * np.array([0.050, 0.060, 0.074], dtype=np.float32)
    fleck2 = smoothstep(2.2, 3.2, 0.7 * n_micro + 0.45 * n_mid2)
    stone_col += fleck2[..., None] * np.array([0.020, 0.025, 0.032], dtype=np.float32)

    mortar_col = np.array([0.046, 0.052, 0.062], dtype=np.float32)
    mortar_tone = 1.0 + 0.22 * n_mid + 0.12 * n_fine
    mortar_col = mortar_col[None, None, :] * mortar_tone[..., None]
    col = stone_col * stone[..., None] + mortar_col * mortar[..., None]
    col = np.clip(col, 0.0, 1.0)

    save_rgb(ENV_DIR / "stone_wall_albedo.png", col)
    save_rgb(ENV_DIR / "stone_wall_normal.png", normal_rgb)

    return {
        "normal_mean": normal_rgb.reshape(-1, 3).mean(axis=0),
        "normal_std": normal_rgb.reshape(-1, 3).std(axis=0),
        "albedo_mean": col.reshape(-1, 3).mean(axis=0),
        "albedo_minmax": (float(col.min()), float(col.max())),
    }


if __name__ == "__main__":
    # The VFX sprites, decals, icons and audio live in their own sibling
    # generators (generate_vfx_textures.py / generate_audio.py). This file owns
    # the seamless basalt PBR surface and stone-wall maps.
    floor_stats = build_basalt_floor()
    wall_stats = build_stone_wall()
    print("basalt_floor:", floor_stats)
    print("stone_wall:", wall_stats)
    print("Environment PBR textures complete (5 PNG files in art/environments/).")
