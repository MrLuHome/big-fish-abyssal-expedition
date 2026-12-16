#!/usr/bin/env python3
"""Synthesised combat SFX, looping BGM and ambience for 火柴人：深渊远征.
No samples or downloads: every sound is built here from noise, oscillators,
filtered layers, envelopes and short echo taps. Re-run to regenerate audio/.
"""
from __future__ import annotations
import math
import wave
from pathlib import Path
import numpy as np

ROOT = Path(__file__).resolve().parent.parent
SFX = ROOT / "audio" / "sfx"
BGM = ROOT / "audio" / "bgm"
AMB = ROOT / "audio" / "ambience"
for d in (SFX, BGM, AMB):
    d.mkdir(parents=True, exist_ok=True)
SR = 44100
RNG = np.random.default_rng(20261216)


def T(sec: float) -> np.ndarray:
    return np.arange(max(1, int(sec * SR)), dtype=np.float32) / SR


def write(name: str, x: np.ndarray, folder: Path = SFX, peak: float = 0.86) -> None:
    x = np.asarray(x, dtype=np.float32)
    x = x - np.mean(x)
    m = float(np.max(np.abs(x))) or 1.0
    x = x / m * peak
    pcm = np.clip(x * 32767, -32767, 32767).astype("<i2")
    channels = 1 if x.ndim == 1 else x.shape[1]
    with wave.open(str(folder / f"{name}.wav"), "wb") as wf:
        wf.setnchannels(channels)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())


def nz(n: int) -> np.ndarray:
    return RNG.standard_normal(n).astype(np.float32)


def lpf(x: np.ndarray, cutoff: float, order: int = 2) -> np.ndarray:
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    spec *= 1.0 / (1.0 + (f / max(cutoff, 1)) ** order)
    return np.fft.irfft(spec, len(x)).astype(np.float32)


def hpf(x: np.ndarray, cutoff: float, order: int = 2) -> np.ndarray:
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    spec *= 1.0 - 1.0 / (1.0 + (f / max(cutoff, 1)) ** order)
    return np.fft.irfft(spec, len(x)).astype(np.float32)


def band(x: np.ndarray, lo: float, hi: float) -> np.ndarray:
    return hpf(lpf(x, hi, 2), lo, 2)


def adsr(n: int, a: float = 0.004, d: float = 0.15, hold: float = 0.0) -> np.ndarray:
    t = np.arange(n, dtype=np.float32) / SR
    env = np.minimum(t / max(a, 1e-4), 1.0)
    after = np.maximum(t - a - hold, 0.0)
    env *= np.exp(-after / max(d, 1e-3))
    # smooth final 15 ms to prevent clicks
    fade = min(n, int(0.015 * SR))
    env[-fade:] *= np.linspace(1, 0, fade)
    return env.astype(np.float32)


def sine(freq: float, sec: float, f1: float | None = None, curve: float = 1.0) -> np.ndarray:
    n = max(1, int(sec * SR))
    if f1 is None:
        ph = 2 * math.pi * freq * np.arange(n) / SR
    else:
        u = np.linspace(0, 1, n) ** curve
        ph = 2 * math.pi * np.cumsum(freq + (f1 - freq) * u) / SR
    return np.sin(ph).astype(np.float32)


def saw(freq: float, sec: float, f1: float | None = None, curve: float = 1.0) -> np.ndarray:
    n = max(1, int(sec * SR))
    if f1 is None:
        ph = (freq * np.arange(n) / SR) % 1.0
    else:
        u = np.linspace(0, 1, n) ** curve
        ph = (np.cumsum(freq + (f1 - freq) * u) / SR) % 1.0
    return (ph * 2 - 1).astype(np.float32)


def place(total: np.ndarray, part: np.ndarray, at: float, gain: float = 1.0) -> np.ndarray:
    start = int(at * SR)
    if start >= len(total):
        return total
    ln = min(len(part), len(total) - start)
    total[start:start + ln] += part[:ln] * gain
    return total


def echo(x: np.ndarray, delay: float = 0.11, gain: float = 0.32, repeats: int = 3) -> np.ndarray:
    out = x.copy()
    d = int(delay * SR)
    for i in range(1, repeats + 1):
        if len(out) < len(x) + d * repeats + 64:
            out = np.pad(out, (0, len(x) + d * repeats + 64 - len(out)))
        out[i * d:i * d + len(x)] += x * (gain ** i)
    return out


def whoosh(sec: float, lo: float, hi: float, rise: bool = True, peak: float = 0.18) -> np.ndarray:
    n = int(sec * SR)
    x = nz(n)
    # two banded layers with different envelopes give a moving "air" filter feel
    a = adsr(n, peak * sec, sec * 0.32) * band(x, lo, hi)
    b = adsr(n, peak * sec * 0.52, sec * 0.2) * band(x, hi * 0.55, hi * 1.8)
    env = np.linspace(0, 1, n) if rise else np.linspace(1, 0, n)
    return (a + b * (env * 0.9)).astype(np.float32)


def impact(level: str = "light", variant: int = 0) -> np.ndarray:
    heavy = level in ("heavy", "break", "finisher")
    dur = {"light": 0.32, "heavy": 0.5, "break": 0.85, "finisher": 1.55, "kill": 0.6}[level]
    n = int(dur * SR)
    out = np.zeros(n + int(0.4 * SR), dtype=np.float32)
    base_f = {"light": 260 + variant * 25, "heavy": 175, "break": 215, "finisher": 110, "kill": 195}[level]
    sub = sine(base_f, dur * 0.65, 48 + variant * 5, 0.55) * adsr(int(dur * 0.65 * SR), 0.002, dur * 0.15)
    crunch = nz(int(0.075 * SR)) * adsr(int(0.075 * SR), 0.0005, 0.012) * (0.9 if heavy else 0.55)
    crunch = band(crunch, 900, 5500)
    snap = band(nz(int(0.03 * SR)) * adsr(int(0.03 * SR), 0.0002, 0.008), 3500, 9500)
    place(out, sub, 0.0, 1.0 if heavy else 0.62)
    place(out, crunch, 0.0, 0.9 if heavy else 0.55)
    place(out, snap, 0.0, 0.75)
    # metallic ring
    ring_life = dur * 0.5
    ring = sum(sine(f * (1 + variant * 0.012), ring_life) * a for f, a in
               [(410, 0.24), (883, 0.16), (1310, 0.11), (2090, 0.07)])
    place(out, ring * adsr(len(ring), 0.002, ring_life * 0.28), 0.006, 0.5 if heavy else 0.25)
    if level in ("break", "finisher"):
        # glassy shards + long descending roar
        for i in range(9 if level == "finisher" else 5):
            at = 0.01 + i * 0.018 + RNG.uniform(0, 0.012)
            fr = RNG.uniform(1700, 6200)
            shard = sine(fr, 0.16, fr * 0.72) * adsr(int(0.16 * SR), 0.0005, 0.035)
            place(out, shard, at, 0.2)
        low_tail = sine(82, 1.0, 34, 0.5) * adsr(int(1.0 * SR), 0.01, 0.4)
        place(out, low_tail, 0.02, 0.75)
        out = echo(out, 0.09, 0.28, 3)
    if level == "finisher":
        noise_tail = band(nz(n), 100, 1600) * adsr(n, 0.06, 0.45)
        place(out, noise_tail, 0.01, 0.42)
    if level == "kill":
        place(out, sine(630, 0.45, 230, 0.6) * adsr(int(0.45 * SR), 0.004, 0.16), 0.02, 0.26)
    return out


def make_sfx() -> None:
    # swings ----------------------------------------------------------------
    for i, (sec, lo, hi, f0, f1) in enumerate([(0.27, 450, 4200, 660, 240), (0.25, 560, 4800, 760, 310)], 1):
        x = whoosh(sec, lo, hi, True, 0.16)
        x += 0.25 * (sine(f0, sec, f1, 0.7) * adsr(len(x), 0.04, 0.08))
        write(f"swing_light_{i}", x, peak=0.7)
    x = whoosh(0.43, 260, 3100, True, 0.17) + 0.3 * sine(300, 0.43, 90, 0.8) * adsr(int(0.43 * SR), 0.1, 0.13)
    write("swing_heavy", x, peak=0.82)
    for i in (1, 2):
        write(f"hit_light_{i}", impact("light", i - 1), peak=0.84)
        write(f"hit_heavy_{i}", impact("heavy", i), peak=0.9)
    write("hit_break", impact("break"), peak=0.96)
    write("hit_kill", impact("kill"), peak=0.9)
    write("hit_finisher", impact("finisher"), peak=0.97)

    # low-end sub layers, debris, tails --------------------------------------
    for name, dur, f0, f1, d in [("low_end_light", 0.25, 92, 48, 0.09), ("low_end_heavy", 0.42, 74, 40, 0.16),
                                 ("low_end_break", 0.6, 68, 36, 0.24), ("low_end_finisher", 1.0, 62, 30, 0.36)]:
        x = sine(f0, dur, f1, 0.6) * adsr(int(dur * SR), 0.004, d) + 0.08 * lpf(nz(int(dur * SR)), 180) * adsr(int(dur * SR), 0.002, 0.04)
        write(name, np.tanh(x * 1.6), peak=0.8)
    clicks = np.zeros(int(0.55 * SR), dtype=np.float32)
    for _ in range(16):
        at = RNG.uniform(0.0, 0.38) ** 1.7
        ln = RNG.uniform(0.012, 0.05)
        ping = band(nz(int(ln * SR)) * adsr(int(ln * SR), 0.0003, ln / 6), RNG.uniform(1800, 4500), 9000)
        ping += 0.3 * sine(RNG.uniform(2200, 4600), ln) * adsr(int(ln * SR), 0.0005, ln / 4)
        place(clicks, ping, at, RNG.uniform(0.3, 1.0))
    write("debris", clicks, peak=0.62)
    t = T(1.15)
    tail = (lpf(nz(len(t)), 1500) * (np.exp(-t / 0.28) - np.exp(-t / 0.025))) * 0.8
    tail += 0.2 * sine(96, 1.15, 55, 0.6) * np.exp(-t / 0.28)
    write("tail_hit", tail * nz(len(t)).size / len(t), peak=0.55)

    # movement ---------------------------------------------------------------
    write("dodge", whoosh(0.22, 300, 2200) + 0.25 * hpf(nz(int(0.22 * SR)), 3000) * adsr(int(0.22 * SR), 0.02, 0.07), peak=0.66)
    t = T(0.8)
    pd = sum(a * sine(f, 0.8) * np.exp(-t / d) for f, a, d in [(880, .22, .32), (1320, .18, .26), (1760, .13, .22), (2640, .08, .16)])
    pd[:160] += band(nz(160), 1800, 7000) * 0.25
    write("perfect_dodge", echo(pd, 0.085, 0.32, 3), peak=0.7)
    x = whoosh(0.36, 140, 1800, True, 0.22) + 0.28 * sine(110, 0.36, 280, 0.8) * adsr(int(0.36 * SR), 0.05, 0.12)
    write("dash", x, peak=0.76)
    n = int(0.9 * SR)
    t = T(0.9)
    ch = (sine(90, 0.9, 780, 1.8) * 0.22 + band(nz(n), 1200, 5200) * np.linspace(0, 1, n) * 0.3) * adsr(n, 0.45, 0.22)
    write("cast_charge", ch, peak=0.6)

    # sword skills ----------------------------------------------------------
    t = T(0.85)
    n = len(t)
    ring_x = band(nz(n), 260, 1500) * np.sin(2 * math.pi * (22 * t + 3 * np.sin(8 * t))) * adsr(n, 0.03, 0.32)
    ring_x += 0.5 * sum(sine(f, 0.85, f * 0.82, 0.8) * adsr(n, 0.02, 0.25) for f in (1280, 1920, 2560)) * 0.34
    write("skill_sword_wave", echo(ring_x, 0.06, 0.25, 2), peak=0.75)
    t = T(1.25)
    n = len(t)
    whirl = np.zeros(n, dtype=np.float32)
    for k in range(5):
        w = whoosh(0.34, 420, 3600) * (0.65 + 0.2 * k)
        place(whirl, w, 0.04 + k * 0.19, 0.8 - 0.1 * k)
    whirl += 0.24 * saw(92, 1.25, 140, 0.8) * adsr(n, 0.1, 0.42) * np.sin(2 * math.pi * 13 * t) ** 2
    write("skill_whirlwind", whirl, peak=0.82)
    t = T(1.15)
    n = len(t)
    crack = zeros = np.zeros(n, dtype=np.float32)
    place(crack, impact("heavy", 3), 0.0, 0.9)
    place(crack, whoosh(0.6, 220, 2800), 0.0, 0.8)
    crack += 0.4 * saw(70, 1.15, 32) * adsr(n, 0.004, 0.35) * RNG.uniform(0.85, 1, n)
    place(crack, impact("break"), 0.22, 0.4)
    write("skill_ground_slash", echo(crack, 0.13, 0.22, 2), peak=0.94)
    t = T(2.2)
    n = len(t)
    rain = np.zeros(n, dtype=np.float32)
    for i in range(11):
        at = 0.05 + i * 0.115 + RNG.uniform(0, 0.04)
        hit = (sine(RNG.uniform(580, 980), 0.3, 170, 0.6) * 0.55 + band(nz(int(0.3 * SR)), 1400, 7000) * adsr(int(0.3 * SR), 0.001, 0.045) * 0.7)
        place(rain, hit, at, 0.25 + 0.02 * i)
    place(rain, impact("finisher"), 1.42, 0.9)
    place(rain, whoosh(1.1, 900, 6500, False), 0.0, 0.2)
    write("skill_sword_rain", echo(rain, 0.12, 0.22, 3), peak=0.95)

    # guns ------------------------------------------------------------------
    for i, f0 in enumerate((150, 175), 1):
        n = int(0.42 * SR)
        gun = band(nz(n) * adsr(n, 0.0004, 0.035), 800, 7500) * 0.9
        place(gun, sine(f0, 0.24, 44, 0.5) * adsr(int(0.24 * SR), 0.001, 0.055), 0.0, 0.95)
        place(gun, 0.45 * np.tanh((saw(f0 * 2.2, 0.24, f0 * 0.4) * 3)) * adsr(int(0.24 * SR), 0.0005, 0.04), 0.0, 1.0)
        write(f"gun_shot_{i}", echo(gun, 0.075, 0.26, 3), peak=0.88)
    n = int(1.1 * SR)
    t = T(1.1)
    label = band(nz(n), 1200, 6200) * (0.25 + 0.75 * (t / 1.1) ** 2) * 0.4
    rail = sine(180, 1.1, 1900, 1.6) * 0.28 * adsr(n, 0.65, 0.16) + label
    write("railgun_charge", rail, peak=0.72)
    n = int(1.35 * SR)
    rail = band(nz(n) * adsr(n, 0.0005, 0.16), 600, 8500)
    rail2 = np.zeros(n, dtype=np.float32)
    place(rail2, sine(3400, 0.48, 110, 0.45) * adsr(int(0.48 * SR), 0.001, 0.11), 0.0, 0.5)
    place(rail2, sine(110, 0.75, 38, 0.6) * adsr(int(0.75 * SR), 0.002, 0.22), 0.0, 0.95)
    rail2 += band(rail, 600, 8500) * 0.7
    write("railgun_fire", echo(rail2, 0.1, 0.27, 4), peak=0.96)
    write("grenade_throw", whoosh(0.36, 180, 1900) + 0.15 * sine(230, 0.36, 360, 0.8) * adsr(int(0.36 * SR), 0.03, 0.15), peak=0.6)
    # explosion
    n = int(1.6 * SR)
    t = T(1.6)
    expl = lpf(nz(n), 2100) * adsr(n, 0.003, 0.26) * 1.05
    expl += hpf(nz(n), 2400) * adsr(n, 0.0005, 0.045) * 0.58
    sub = sine(88, 1.3, 30, 0.55) * adsr(int(1.3 * SR), 0.003, 0.36) * 1.25
    place(expl, sub, 0.0, 1.0)
    expl += 0.25 * band(nz(n), 900, 3800) * adsr(n, 0.07, 0.55) * np.sin(2 * math.pi * 11 * t + 1) ** 2
    write("explosion", echo(np.tanh(expl * 1.35), 0.14, 0.24, 3), peak=0.96)
    n = int(0.75 * SR)
    launch = band(nz(n), 500, 4800) * adsr(n, 0.005, 0.12) + lpf(nz(n), 350) * 0.5
    launch += 0.5 * whoosh(0.75, 160, 1900, True, 0.02) * np.linspace(1, 0.1, n)
    write("rocket_launch", echo(launch, 0.05, 0.25, 2), peak=0.8)
    n = int(1.9 * SR)
    ex = np.zeros(n, dtype=np.float32)
    place(ex, impact("finisher"), 0.02, 1.0)
    place(ex, lpf(nz(int(1.5 * SR)), 2600) * adsr(int(1.5 * SR), 0.004, 0.36), 0.0, 1.0)
    place(ex, whoosh(0.8, 600, 5000, True, 0.01), 0.0, 0.35)
    write("rocket_explosion", echo(ex, 0.16, 0.28, 4), peak=0.97)
    n = int(1.9 * SR)
    bar = np.zeros(n, dtype=np.float32)
    for at in (0.0, 0.22, 0.38, 0.65, 0.9, 1.2, 1.38):
        boom = lpf(nz(int(0.6 * SR)), 1600) * adsr(int(0.6 * SR), 0.001, 0.1)
        place(boom, sine(80, 0.6, 30, 0.5) * adsr(int(0.6 * SR), 0.001, 0.16), 0.0, 1.0)
        place(bar, boom, at + RNG.uniform(0, 0.03), 0.55 + at * 0.24)
    place(bar, impact("finisher"), 1.1, 0.8)
    write("barrage", echo(bar, 0.14, 0.26, 3), peak=0.96)

    # fists ---------------------------------------------------------------
    for i, f0 in enumerate((170, 190), 1):
        n = int(0.38 * SR)
        x = np.zeros(n, dtype=np.float32)
        place(x, impact("light", i + 1), 0.0, 0.9)
        place(x, band(nz(int(0.16 * SR)), 500, 3200) * adsr(int(0.16 * SR), 0.002, 0.035), 0.0, 0.7)
        place(x, sine(f0, 0.2, f0 * 0.35, 0.45) * adsr(int(0.2 * SR), 0.001, 0.055), 0.0, 0.9)
        write(f"punch_light_{i}", x, peak=0.8)
    write("punch_heavy", echo(impact("heavy", 4), 0.06, 0.24, 3), peak=0.93)
    n = int(0.7 * SR)
    ab = sine(1500, 0.34, 110, 0.5) * adsr(int(0.34 * SR), 0.001, 0.065) * 0.4
    ab[:int(0.34 * SR)] += band(nz(int(0.34 * SR)), 2300, 9000) * adsr(int(0.34 * SR), 0.0005, 0.035) * 0.85
    ab_ext = np.zeros(n, dtype=np.float32)
    place(ab_ext, ab, 0.0, 1.0)
    place(ab_ext, impact("light", 3), 0.015, 0.6)
    write("airburst", echo(ab_ext, 0.085, 0.3, 3), peak=0.82)
    n = int(0.8 * SR)
    cm = np.zeros(n, dtype=np.float32)
    place(cm, whoosh(0.5, 220, 3600, True, 0.1), 0.02, 0.95)
    place(cm, sine(240, 0.62, 560, 0.6) * adsr(int(0.62 * SR), 0.08, 0.16), 0.0, 0.35)
    place(cm, impact("heavy", 5), 0.41, 0.9)
    write("comet_dash", echo(cm, 0.09, 0.23, 2), peak=0.9)
    n = int(1.15 * SR)
    hur = band(nz(n), 250, 2800) * np.abs(np.sin(2 * math.pi * 7.5 * np.arange(n) / SR)) ** 1.4 * adsr(n, 0.05, 0.45)
    hur += 0.4 * sine(104, 1.15, 160, 0.8) * adsr(n, 0.12, 0.35)
    write("hurricane", hur, peak=0.8)
    n = int(1.35 * SR)
    slam = np.zeros(n, dtype=np.float32)
    place(slam, impact("finisher"), 0.0, 0.88)
    place(slam, lpf(nz(int(1.0 * SR)), 1800) * adsr(int(1.0 * SR), 0.003, 0.2) * np.linspace(1, 0.15, int(1.0 * SR)), 0.0, 0.75)
    for i in range(7):
        place(slam, whoosh(0.2, 200, 1800, False, 0.06), 0.06 + i * 0.05, 0.26)
    write("ground_slam", echo(slam, 0.12, 0.25, 3), peak=0.95)
    n = int(1.7 * SR)
    met = np.zeros(n, dtype=np.float32)
    place(met, whoosh(0.65, 900, 6500, False, 0.015) + 0.25 * sine(2200, 0.65, 240, 0.4) * adsr(int(0.65 * SR), 0.05, 0.2), 0.22, 0.5)
    place(met, impact("finisher"), 0.68, 1.0)
    place(met, impact("heavy", 4), 0.7, 0.6)
    write("meteor", echo(met, 0.15, 0.27, 4), peak=0.97)

    # enemies & boss ---------------------------------------------------------
    n = int(0.5 * SR)
    em = sine(190, 0.5, 100, 0.7) * 0.55 + band(nz(n), 300, 1700) * adsr(n, 0.04, 0.08) * 0.8
    write("enemy_melee", echo(em * adsr(n, 0.02, 0.15), 0.08, 0.25, 2), peak=0.75)
    n = int(0.5 * SR)
    es = np.zeros(n, dtype=np.float32)
    place(es, sine(520, 0.3, 170, 0.5) * adsr(int(0.3 * SR), 0.001, 0.07), 0.0, 0.45)
    place(es, band(nz(int(0.18 * SR)) * adsr(int(0.18 * SR), 0.0005, 0.035), 700, 4200), 0.0, 0.75)
    place(es, sine(120, 0.25, 52, 0.6) * adsr(int(0.25 * SR), 0.001, 0.08), 0.0, 0.7)
    write("enemy_shoot", echo(es, 0.085, 0.26, 3), peak=0.82)
    n = int(0.9 * SR)
    eh = np.zeros(n, dtype=np.float32)
    place(eh, impact("heavy", 6), 0.1, 0.8)
    place(eh, saw(66, 0.8, 48, 0.5) * adsr(int(0.8 * SR), 0.08, 0.2), 0.0, 0.35)
    write("enemy_heavy", eh, peak=0.85)
    n = int(1.65 * SR)
    t = T(1.65)
    ph = 2 * math.pi * (62 * t + 8 * np.sin(2 * math.pi * 15 * t) / (2 * math.pi * 15)) + 0.4 * np.sin(2 * math.pi * 27 * t)
    roar = np.tanh(2.4 * np.sin(ph) + 1.1 * np.sin(ph * 0.503)) * 0.55
    roar += 0.5 * band(nz(n), 180, 950) * (0.45 + 0.55 * np.sin(2 * math.pi * 5.5 * t) ** 2)
    roar *= adsr(n, 0.14, 0.55)
    roar += 0.25 * hpf(nz(n), 2500) * adsr(n, 0.03, 0.22)
    write("boss_roar", echo(roar, 0.17, 0.3, 3), peak=0.93)
    t = T(0.95)
    n = len(t)
    bs = np.zeros(n, dtype=np.float32)
    place(bs, whoosh(0.65, 120, 1800, True, 0.12), 0.0, 0.9)
    place(bs, sine(84, 0.95, 36, 0.55) * adsr(int(0.95 * SR), 0.4, 0.22), 0.0, 0.8)
    place(bs, impact("heavy", 7), 0.62, 0.8)
    write("boss_slash", echo(bs, 0.11, 0.26, 3), peak=0.9)
    n = int(1.9 * SR)
    sl = np.zeros(n, dtype=np.float32)
    place(sl, impact("finisher"), 0.0, 0.9)
    place(sl, lpf(nz(n), 1300) * adsr(n, 0.004, 0.34) * 1.1, 0.0, 0.86)
    sl += 0.24 * saw(46, 1.9, 28, 0.5) * adsr(n, 0.01, 0.5)
    write("boss_slam", echo(sl, 0.15, 0.3, 4), peak=0.96)
    n = int(1.2 * SR)
    t = T(1.2)
    bo = sine(280, 1.2, 460, 1) * np.sin(2 * math.pi * 19 * t) * 0.25
    bo = bo * adsr(n, 0.26, 0.24) + band(nz(n), 180, 900) * adsr(n, 0.3, 0.4) * 0.28
    bo += 0.15 * sine(880, 1.2, 660, 1) * np.sin(2 * math.pi * 6 * t) ** 2 * adsr(n, 0.1, 0.4)
    write("boss_orb", echo(bo, 0.12, 0.3, 3), peak=0.7)
    n = int(0.9 * SR)
    sp = np.zeros(n, dtype=np.float32)
    for i in range(5):
        at = i * 0.075
        place(sp, band(nz(int(0.11 * SR)) * adsr(int(0.11 * SR), 0.001, 0.02), 800, 5000), at, 0.65)
        place(sp, sine(170, 0.16, 76, 0.5) * adsr(int(0.16 * SR), 0.001, 0.048), at, 0.7)
    write("boss_spike", echo(sp, 0.1, 0.22, 2), peak=0.88)
    n = int(1.8 * SR)
    bm = np.zeros(n, dtype=np.float32)
    place(bm, whoosh(0.55, 1700, 7000, False, 0.015), 0.15, 0.42)
    place(bm, impact("finisher"), 0.6, 1.0)
    write("boss_meteor", echo(bm, 0.16, 0.3, 4), peak=0.97)
    n = int(1.15 * SR)
    bc = np.zeros(n, dtype=np.float32)
    place(bc, whoosh(0.85, 90, 1600, True, 0.08), 0.0, 1.0)
    place(bc, saw(48, 1.15, 66, 0.7) * adsr(int(1.15 * SR), 0.2, 0.35), 0.0, 0.5)
    place(bc, impact("heavy", 6), 0.82, 0.85)
    write("boss_charge", echo(bc, 0.13, 0.24, 3), peak=0.93)
    n = int(0.5 * SR)
    tg = sine(1046, 0.5) * 0.25 * adsr(n, 0.012, 0.1) + sine(1046 * 1.5, 0.5) * 0.1 * adsr(n, 0.012, 0.06)
    write("telegraph", tg, peak=0.45)
    n = int(1.4 * SR)
    t = T(1.4)
    shift = sum(sine(f, 1.4, f * 2 if f < 300 else f * 0.5, 1.3) * a for f, a in [(110, .35), (164, .22), (246, .16)])
    shift = shift * adsr(n, 0.45, 0.3) + band(nz(n), 220, 1400) * (0.25 + 0.2 * t / 1.4) * adsr(n, 0.5, 0.28)
    place(shift, impact("finisher"), 0.82, 0.55)
    write("phase_shift", echo(shift, 0.14, 0.28, 3), peak=0.86)
    n = int(1.6 * SR)
    t = T(1.6)
    por = sum(sine(f, 1.6, f * 1.5, 1.5) * a * (0.55 + 0.45 * np.sin(2 * math.pi * (2.5 + i) * t) ** 2)
              for i, (f, a) in enumerate([(220, .2), (330, .15), (440, .13), (660, .1), (880, .07), (1320, .045)]))
    por = echo(por * adsr(n, 0.35, 0.5), 0.18, 0.3, 3)
    write("portal", por, peak=0.6)
    for name, fs, gain in [("pickup", [660, 880, 1320], .35), ("heal", [330, 495, 660, 990], .25),
                           ("ui_confirm", [523, 784, 1046], .3)]:
        seq = np.zeros(int(0.55 * SR), dtype=np.float32)
        for i, f in enumerate(fs):
            tone = sine(f, 0.44) * adsr(int(0.44 * SR), 0.006, 0.14) + 0.3 * sine(f * 2, 0.44) * adsr(int(0.44 * SR), 0.006, 0.07)
            place(seq, tone, i * 0.055, gain + 0.08 * i)
        write(name, echo(seq, 0.12, 0.2, 2), peak=0.55)
    n = int(0.13 * SR)
    write("ui_click", sine(740, 0.13, 560, 0.7) * adsr(n, 0.001, 0.022) + 0.3 * nz(n) * adsr(n, 0.0005, 0.006), peak=0.42)
    write("ui_hover", sine(1080, 0.085, 1240) * adsr(int(0.085 * SR), 0.003, 0.018), peak=0.28)
    n = int(0.44 * SR)
    hurt = impact("light", 6) * 0.6
    place(hurt, saw(120, 0.3, 55, 0.6) * adsr(int(0.3 * SR), 0.002, 0.1), 0.0, 0.45)
    write("player_hurt", hurt, peak=0.8)
    n = int(1.15 * SR)
    pd_ = np.zeros(n, dtype=np.float32)
    place(pd_, whoosh(0.8, 220, 2400, False, 0.05), 0.0, 0.55)
    place(pd_, saw(160, 1.0, 42, 0.5) * adsr(int(1.0 * SR), 0.02, 0.32), 0.0, 0.6)
    write("player_death", echo(pd_, 0.14, 0.3, 3), peak=0.82)
    for name, notes, step, decay in [("victory", [392, 523, 659, 784, 1046], 0.16, 0.45), ("defeat", [330, 294, 233, 147], 0.28, 0.38), ("wave_start", [196, 294, 392], 0.08, 0.3)]:
        seq = np.zeros(int(2.2 * SR), dtype=np.float32)
        for i, f in enumerate(notes):
            tone = sine(f, 1.3, f * 0.995) * adsr(int(1.3 * SR), 0.01, decay) + 0.28 * saw(f, 1.3, f, 1) * adsr(int(1.3 * SR), 0.03, decay * 0.4)
            place(seq, tone, i * step, 0.5)
        write(name, echo(seq, 0.18, 0.28, 3), peak=0.65)
    print("SFX files:", len(list(SFX.glob("*.wav"))))


def make_pad(n: int, freqs: list[float], amp: float = 0.22, lfo: float = 0.07) -> np.ndarray:
    t = np.arange(n, dtype=np.float32) / SR
    x = np.zeros(n, dtype=np.float32)
    for k, f in enumerate(freqs):
        det = 1 + (k - len(freqs) / 2) * 0.0018
        mod = 0.72 + 0.28 * np.sin(2 * math.pi * (lfo + k * 0.013) * t + k)
        x += (np.sin(2 * math.pi * f * det * t) + 0.32 * np.sin(2 * math.pi * f * 2 * t)) * mod / (k + 1)
    return lpf(x.astype(np.float32), 1700) * amp


def make_bgm(name: str, seconds: int, root: float, bpm: float, intensity: float, minor: bool = True) -> None:
    n = seconds * SR
    t = np.arange(n, dtype=np.float32) / SR
    scale = [0, 3, 5, 7, 10, 12] if minor else [0, 2, 4, 7, 9, 12]
    freqs = [root * 0.5, root, root * 1.5, root * 2]
    pad = make_pad(n, [root * 0.5, root, root * 1.498, root * 2, root * 3], 0.22, 0.055)
    pad2 = make_pad(n, [root * 2, root * 2.99, root * 4], 0.08, 0.043) * (0.5 + 0.5 * np.sin(2 * math.pi * 0.07 * t) ** 2)
    left = pad + pad2 * 0.95
    right = pad + np.roll(pad2, 300) * 0.92
    center = np.zeros(n, dtype=np.float32)
    # pulsing kick / pulse bass
    beat = 60.0 / bpm
    steps = int(seconds / (beat / 2))
    for i in range(steps):
        at = i * beat / 2
        if i % 4 == 0:
            k = sine(78, beat * 0.45, 38, 0.45) * adsr(int(beat * 0.45 * SR), 0.002, 0.12)
            place(center, k, at, 0.55 * intensity)
        if i % 2 == 0:
            f = root * 0.5
            p = saw(f, beat * 0.5) * adsr(int(beat * 0.5 * SR), 0.008, 0.1)
            place(center, lpf(p, 420), at, 0.22 * intensity)
        if i % 4 == 2:
            hat = hpf(nz(int(0.055 * SR)), 5500) * adsr(int(0.055 * SR), 0.0005, 0.018)
            place(center, hat, at, 0.065 * intensity)
        if i % 8 == 5:
            snare = band(nz(int(0.16 * SR)), 900, 3800) * adsr(int(0.16 * SR), 0.001, 0.045)
            place(center, snare, at, 0.15 * intensity)
    # sparse arpeggio with echo; repeats exactly with loop length
    arp = np.zeros(n, dtype=np.float32)
    motif = [0, 2, 4, 1, 3, 2, 5, 1]
    for i in range(steps // 2):
        if i % 4 == 3:
            continue
        at = i * beat
        deg = motif[i % len(motif)]
        f = root * 2 * (2 ** (scale[deg] / 12.0))
        note = (sine(f, 0.6) + 0.35 * sine(f * 2.005, 0.6)) * adsr(int(0.6 * SR), 0.006, 0.16)
        place(arp, note, at, 0.13 + 0.035 * intensity)
    arp = echo(arp, beat * 0.75, 0.3, 3)[:n]
    center += arp
    # slow airy risers in first half of each 8s block
    for b in range(seconds // 8):
        at = b * 8
        nrise = int(1.9 * SR)
        rise = band(nz(nrise), 500, 4200) * adsr(nrise, 1.7, 0.22) * 0.18
        place(center, rise, at, intensity)
    stereo = np.stack([left + center, right + np.roll(center, 220)], axis=1).astype(np.float32)
    # crossfade a short seam to make looping smooth
    seam = 800
    stereo[:seam] *= np.linspace(0, 1, seam, dtype=np.float32)[:, None]
    stereo[-seam:] *= np.linspace(1, 0, seam, dtype=np.float32)[:, None]
    write(name, stereo, BGM, peak=0.5 if name != "boss_theme" else 0.56)


def make_ambience() -> None:
    n = 20 * SR
    t = np.arange(n, dtype=np.float32) / SR
    wind = band(nz(n), 180, 1600) * (0.22 + 0.16 * np.sin(2 * math.pi * 0.075 * t) + 0.08 * np.sin(2 * math.pi * 0.19 * t + 1.3))
    drone = sine(46, 20) * 0.22 + sine(69, 20) * 0.085 + sine(92, 20, 92, 1) * 0.035
    drone *= (0.62 + 0.38 * np.sin(2 * math.pi * 0.05 * t))
    bell = np.zeros(n, dtype=np.float32)
    for at in (2.2, 6.8, 11.3, 16.0):
        b = sine(196, 3.0) * 0.1 * adsr(int(3.0 * SR), 0.5, 0.7) + sine(293.6, 3.0) * 0.04 * adsr(int(3.0 * SR), 0.42, 0.6)
        place(bell, b, at, 0.3)
    stereo = np.stack([wind + drone + bell, np.roll(wind, 700) + drone * 0.95 + np.roll(bell, 1500)], axis=1).astype(np.float32)
    seam = 2000
    stereo[:seam] *= np.linspace(0, 1, seam, dtype=np.float32)[:, None]
    stereo[-seam:] *= np.linspace(1, 0, seam, dtype=np.float32)[:, None]
    write("abyss_ambience", stereo, AMB, peak=0.35)


if __name__ == "__main__":
    make_sfx()
    make_bgm("menu_theme", 24, 110.0, 84, 0.48)
    make_bgm("battle_theme", 24, 98.0, 124, 0.82)
    make_bgm("boss_theme", 28, 73.4, 142, 1.12)
    make_ambience()
    print("BGM:", [p.name for p in BGM.glob("*.wav")], "AMB:", [p.name for p in AMB.glob("*.wav")])
