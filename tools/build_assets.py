#!/usr/bin/env python3
"""Rebuild everything in assets/processed/ from code and assets/raw/.

Synthesises most sound effects (sfxr-style: oscillators, pitch sweeps, noise
and envelopes), builds the kill/impact sounds from CC0 recordings in
assets/raw/sfx_cc0/ (trimmed, pitched and layered with a synth body), and
draws the tiled background. Output is deterministic.

Usage:  python3 tools/build_assets.py
Needs:  numpy, pillow
"""
from __future__ import annotations

import wave
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
SFX_DIR = ROOT / "assets" / "processed" / "sfx"
RAW_SFX = ROOT / "assets" / "raw" / "sfx_cc0"
RATE = 22050
RNG = np.random.default_rng(1234)


def _t(dur: float) -> np.ndarray:
    return np.arange(int(RATE * dur)) / RATE


def osc(freq_start: float, freq_end: float, dur: float, shape: str = "square") -> np.ndarray:
    t = _t(dur)
    freq = np.geomspace(max(freq_start, 1), max(freq_end, 1), t.size)
    phase = 2 * np.pi * np.cumsum(freq) / RATE
    if shape == "sine":
        return np.sin(phase)
    if shape == "tri":
        return 2 / np.pi * np.arcsin(np.sin(phase))
    if shape == "saw":
        return 2 * ((phase / (2 * np.pi)) % 1.0) - 1
    return np.sign(np.sin(phase)) * 0.6


def noise(dur: float, lowpass: float = 1.0) -> np.ndarray:
    n = RNG.uniform(-1, 1, int(RATE * dur))
    if lowpass < 1.0:
        out = np.empty_like(n)
        acc = 0.0
        for i, v in enumerate(n):
            acc += lowpass * (v - acc)
            out[i] = acc
        n = out / max(np.abs(out).max(), 1e-6)
    return n


def env(x: np.ndarray, attack: float = 0.005, decay_pow: float = 2.0) -> np.ndarray:
    n = x.size
    a = max(1, int(RATE * attack))
    e = np.ones(n)
    e[:a] = np.linspace(0, 1, a)
    e[a:] = np.linspace(1, 0, n - a) ** decay_pow
    return x * e


def mix(*parts: np.ndarray) -> np.ndarray:
    n = max(p.size for p in parts)
    out = np.zeros(n)
    for p in parts:
        out[: p.size] += p
    return out


def seq(*parts: np.ndarray) -> np.ndarray:
    return np.concatenate(parts)


def sample(rel: str, dur: float, pitch: float = 1.0, fade: float = 0.06, lead: float = 0.003) -> np.ndarray:
    """A CC0 recording from assets/raw/sfx_cc0: mono, resampled to RATE
    (pitch > 1 = higher and shorter), cut from just before its onset to
    `dur` seconds with a short fade-out, peak-normalised to 1."""
    with wave.open(str(RAW_SFX / rel), "rb") as w:
        sr = w.getframerate()
        x = np.frombuffer(w.readframes(w.getnframes()), "<i2").astype(float) / 32768.0
    n_out = int(x.size * RATE / sr / pitch)
    x = np.interp(np.linspace(0, x.size - 1, n_out), np.arange(x.size), x)
    x = x / max(np.abs(x).max(), 1e-6)
    on = max(0, int(np.argmax(np.abs(x) > 0.1)) - int(lead * RATE))
    x = x[on: on + int(dur * RATE)].copy()
    f = min(int(fade * RATE), x.size)
    x[x.size - f:] *= np.linspace(1, 0, f) ** 2
    a = min(int(0.002 * RATE), x.size)
    x[:a] *= np.linspace(0, 1, a)
    return x / max(np.abs(x).max(), 1e-6)


def body(f0: float, f1: float, dur: float, amp: float) -> np.ndarray:
    """A low sine 'thump' layered under a recording for weight."""
    return env(osc(f0, f1, dur, "sine"), attack=0.002, decay_pow=2.2) * amp


def write(name: str, x: np.ndarray, gain: float = 0.8) -> None:
    peak = max(np.abs(x).max(), 1e-6)
    x = np.clip(x / peak * gain, -1, 1)
    data = (x * 32767).astype("<i2").tobytes()
    SFX_DIR.mkdir(parents=True, exist_ok=True)
    with wave.open(str(SFX_DIR / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(data)
    print(f"wrote {name}.wav ({x.size / RATE:.2f}s)")


def build_sfx() -> None:
    write("shoot", env(osc(1400, 500, 0.08, "square"), decay_pow=1.5), 0.5)
    # Old synth hit/kill/bomb/kill2: replaced by recordings below, but still
    # computed so the shared noise RNG (and every sound after them) is unchanged.
    env(mix(osc(300, 120, 0.06, "square"), noise(0.06) * 0.4))
    env(mix(osc(520, 90, 0.16, "tri"), noise(0.16, 0.3) * 0.6), decay_pow=2.5)
    write("pickup", env(osc(900, 1700, 0.07, "sine"), decay_pow=1.2), 0.5)
    write("level_up", seq(*[env(osc(f, f, 0.09, "square"), decay_pow=0.8) for f in (523, 659, 784, 1047)]), 0.6)
    write("hurt", env(mix(osc(220, 70, 0.22, "saw"), noise(0.22, 0.2) * 0.8), decay_pow=1.6), 0.8)
    write("nova", env(mix(osc(160, 40, 0.35, "sine"), noise(0.35, 0.08) * 0.7), attack=0.01, decay_pow=1.8), 0.8)
    write("chain", env(mix(noise(0.14, 0.9), osc(2200, 900, 0.14, "saw") * 0.4), decay_pow=1.3), 0.5)
    write("death", env(mix(osc(400, 40, 0.9, "saw"), noise(0.9, 0.05) * 0.8), attack=0.01, decay_pow=1.4), 0.8)
    write("boss", env(mix(osc(70, 50, 1.2, "saw"), osc(105, 75, 1.2, "square") * 0.5), attack=0.15, decay_pow=1.2), 0.8)
    write("click", env(osc(1000, 1000, 0.03, "sine")), 0.4)
    write("dash", env(mix(noise(0.18, 0.25), osc(900, 300, 0.18, "sine") * 0.5), attack=0.01, decay_pow=1.5), 0.6)
    write("elite", seq(env(osc(220, 220, 0.18, "square"), decay_pow=0.6), env(osc(165, 165, 0.3, "square"), decay_pow=0.8)), 0.6)
    write("vacuum", env(mix(osc(200, 1600, 0.6, "sine"), noise(0.6, 0.15) * 0.4), attack=0.05, decay_pow=0.7), 0.6)
    write("heal", seq(*[env(osc(f, f, 0.1, "sine"), decay_pow=1.0) for f in (660, 880, 1320)]), 0.5)
    env(mix(osc(120, 30, 0.9, "sine"), noise(0.9, 0.04) * 1.2), attack=0.005, decay_pow=1.6)
    write("chest", seq(*[env(osc(f, f, 0.07, "tri"), decay_pow=0.9) for f in (392, 494, 587, 784, 988)]), 0.6)
    write("claim", seq(env(osc(330, 660, 0.12, "tri"), decay_pow=0.8), env(osc(660, 990, 0.16, "sine"), decay_pow=1.2)), 0.6)
    write("convert", env(mix(osc(300, 900, 0.22, "tri"), osc(450, 1350, 0.22, "sine") * 0.5), attack=0.01, decay_pow=1.1), 0.5)
    # Meta shop: a bright rising chime with a sparkle tail; a soft low "nope".
    write("upgrade", mix(seq(*[env(osc(f, f, 0.07, "tri"), decay_pow=0.9) for f in (523, 784, 1047)], env(osc(1568, 2093, 0.28, "sine"), decay_pow=1.4)), np.pad(env(noise(0.2, 0.6), decay_pow=2.5) * 0.25, (int(0.21 * RATE), 0))), 0.6)
    write("deny", seq(env(osc(196, 180, 0.07, "square"), decay_pow=0.7), env(osc(147, 130, 0.12, "square"), decay_pow=1.0)), 0.35)
    write("evolve", mix(*[env(osc(f, f * 2, 0.9, "saw"), attack=0.02, decay_pow=1.2) * 0.4 for f in (262, 330, 392, 523)]), 0.8)
    # Added later: keep new sounds at the end so the shared noise RNG doesn't
    # change the sounds above.
    env(mix(osc(640, 150, 0.14, "tri"), noise(0.14, 0.4) * 0.5), decay_pow=2.2)
    # Low-HP heartbeat: "lub-dub", two soft low thumps (sine only).
    write("heartbeat", seq(env(osc(95, 48, 0.13, "sine"), attack=0.004, decay_pow=2.4), np.zeros(int(0.08 * RATE)), env(osc(85, 42, 0.11, "sine"), attack=0.004, decay_pow=2.6) * 0.7, np.zeros(int(0.05 * RATE))), 0.9)
    build_cc0_sfx()
    build_pop_sfx()


def build_cc0_sfx() -> None:
    """Kill feel (2026-11-06): CC0 recordings (assets/raw/sfx_cc0/SOURCES.md)
    with a synth low end so small phone speakers still get some weight."""
    squish = ["ezduzziteh_squish/squish_01.wav", "ezduzziteh_squish/squish_02.wav", "ezduzziteh_squish/squish_03.wav",
              "ezduzziteh_squish/squish_04.wav", "independent_nu/impactsplat03.wav", "independent_nu/impactsplat01.wav"]
    for k, rel in enumerate(squish):  # germ pops: kill1..kill6, matched in loudness (RMS)
        x = mix(sample(rel, 0.24, pitch=1.05), body(190, 70, 0.09, 0.55))
        x = x / max(np.abs(x).max(), 1e-6)
        write(f"kill{k + 1}", x, min(0.85, 0.12 / float(np.sqrt((x ** 2).mean()))))
    # Many kills in one frame: a deep punch with a sub drop.
    write("thump", mix(sample("qubodup_punch/punch03.wav", 0.32, pitch=0.62), body(95, 36, 0.32, 0.9)), 0.85)
    # Elite kill: a crunch plus a wet splat and a low hit.
    write("crunch", mix(sample("independent_nu/impactcrunch04.wav", 0.36), sample("ezduzziteh_squish/squish_02.wav", 0.24, pitch=0.8) * 0.6,
                        body(120, 45, 0.26, 0.7)), 0.85)
    # Critical hit: a sharp punch with a bright tick on top.
    write("crit", mix(sample("qubodup_punch/punch01.wav", 0.2, pitch=1.15), env(osc(2600, 1900, 0.035, "tri"), decay_pow=1.5) * 0.25), 0.7)
    # Weapon hit: a short dry tap (very frequent, so tiny and quiet).
    write("hit", sample("starninjas_impact/impact_8.wav", 0.09, pitch=1.25, fade=0.04), 0.5)
    # Mega kill and bomb: the explosion with an added sub boom.
    write("mega", mix(sample("joth_chunky_explosion/chunky_explosion.wav", 1.6, fade=0.6), body(70, 28, 0.9, 0.8)), 0.9)
    write("bomb", mix(sample("joth_chunky_explosion/chunky_explosion.wav", 1.0, pitch=1.15, fade=0.45), body(90, 32, 0.6, 0.7)), 0.9)


def build_pop_sfx() -> None:
    """Cosmetic pop styles (2026-11-06, data/cosmetics.json "sound"): short
    synth kill sounds, loudness matched to the squelches (RMS). Built after
    everything else so the shared noise RNG leaves older sounds unchanged."""
    def rms_write(name: str, x: np.ndarray) -> None:
        x = x / max(np.abs(x).max(), 1e-6)
        write(name, x, min(0.85, 0.12 / float(np.sqrt((x ** 2).mean()))))
    # Bubbles: a round "bloop" that rises, then a tiny second pop.
    rms_write("pop_bubble", seq(env(osc(320, 1100, 0.06, "sine"), attack=0.002, decay_pow=1.4),
                                env(osc(900, 1500, 0.035, "sine"), attack=0.001, decay_pow=2.0) * 0.5))
    # Pixels: an 8-bit square blip falling an octave.
    rms_write("pop_blip", seq(env(osc(1320, 1320, 0.03, "square"), decay_pow=0.5), env(osc(660, 440, 0.06, "square"), decay_pow=1.5)))
    # Jackpot: the classic two-note coin.
    rms_write("pop_coin", seq(env(osc(988, 988, 0.05, "square"), decay_pow=0.4), env(osc(1319, 1319, 0.16, "square"), decay_pow=1.3)))
    # Fireworks / Supernova: a bright crackle over a falling chirp.
    rms_write("pop_spark", mix(env(noise(0.16, 0.9), attack=0.001, decay_pow=2.5) * 0.7,
                               env(osc(2400, 700, 0.14, "tri"), attack=0.002, decay_pow=1.6) * 0.6, body(160, 60, 0.08, 0.5)))
    # Confetti: a party-popper snap with a short rising whistle.
    rms_write("pop_party", mix(env(noise(0.05, 0.6), attack=0.001, decay_pow=3.0),
                               np.pad(env(osc(900, 2200, 0.1, "sine"), attack=0.005, decay_pow=1.2) * 0.5, (int(0.02 * RATE), 0))))
    # --- Second batch (2026-11-06, appended so everything above is unchanged).
    # Shatter: a glassy crack (bright noise) with three high pings ringing out.
    rms_write("pop_glass", mix(env(noise(0.05, 0.95), attack=0.0005, decay_pow=3.0) * 0.8,
                               *[env(osc(f, f * 0.98, 0.22, "sine"), attack=0.001, decay_pow=3.0) * a for f, a in ((3150, 0.5), (4420, 0.35), (5230, 0.25))]))
    # Melody: one soft bell note (sine + inharmonic partials); the game plays
    # it at the notes of a scale, so kills turn into a tune.
    rms_write("pop_chime", mix(*[env(osc(880 * r, 880 * r, 0.32, "sine"), attack=0.002, decay_pow=a) * g
                                 for r, a, g in ((1.0, 2.2, 1.0), (2.0, 3.0, 0.35), (2.76, 4.0, 0.2), (5.4, 6.0, 0.08))]))
    # Zap: an electric crackle diving down.
    rms_write("pop_zap", mix(env(osc(3200, 180, 0.11, "saw"), attack=0.001, decay_pow=1.4) * 0.6,
                             env(noise(0.09, 0.85), attack=0.001, decay_pow=2.0) * 0.5))
    # Slime: a slow, low, sloppy squelch.
    rms_write("pop_slime", mix(sample("ezduzziteh_squish/squish_03.wav", 0.3, pitch=0.62), body(120, 45, 0.22, 0.7)))
    # Kaboom: a tiny explosion with a sub kick.
    rms_write("pop_boom", mix(sample("joth_chunky_explosion/chunky_explosion.wav", 0.32, pitch=1.7, fade=0.14), body(110, 38, 0.2, 0.9)))
    # Squeaky: a rubber-toy squeak (rise, wobble, fall).
    sq = osc(1100, 1700, 0.07, "sine")
    rms_write("pop_squeak", env(mix(seq(sq, osc(1700, 1150, 0.08, "sine")), seq(osc(1100, 1700, 0.07, "tri"), osc(1700, 1150, 0.08, "tri")) * 0.3), attack=0.004, decay_pow=0.8))


def build_background(size: int = 512, bg="#150e2b", dots="#231845", cells="#1d1439", rims="#2b2056") -> None:
    """Seamless 512px tile drawn under the world: an agar floor with soft
    cells (a lighter rim, a darker inside), faint dots and fine speckle."""
    from PIL import ImageFilter
    rng = np.random.default_rng(99)
    scale = 4  # supersample for smooth edges
    img = Image.new("RGB", (size * scale, size * scale), bg)
    d = ImageDraw.Draw(img)

    def blob(x, y, r, col, width=0):
        for ox in (-size, 0, size):  # wrap so the tile is seamless
            for oy in (-size, 0, size):
                cx, cy = (x + ox) * scale, (y + oy) * scale
                box = [cx - r * scale, cy - r * scale, cx + r * scale, cy + r * scale]
                if width:
                    d.ellipse(box, outline=col, width=int(width * scale))
                else:
                    d.ellipse(box, fill=col)

    for _ in range(7):
        x, y, r = rng.uniform(0, size), rng.uniform(0, size), rng.uniform(20, 48)
        blob(x, y, r, cells)
        blob(x, y, r, rims, width=2.2)
        blob(x + r * 0.25, y - r * 0.2, r * 0.22, rims)  # a nucleus
    for _ in range(30):
        blob(rng.uniform(0, size), rng.uniform(0, size), rng.uniform(2.0, 4.5), dots)
    img = img.resize((size, size), Image.LANCZOS).filter(ImageFilter.GaussianBlur(0.6))
    # Fine agar speckle (low contrast, seamless by construction).
    arr = np.asarray(img).astype(np.int16)
    arr += rng.integers(-3, 4, size=(size, size, 1)).astype(np.int16)
    img = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8))
    out = ROOT / "assets" / "processed" / "bg_tile.png"
    img.save(out, optimize=True)
    print(f"wrote {out.name}")


# --------------------------------------------------------------------------
# Overhaul art (docs/CRAZYGAMES_PLAN.md Phase R1, "dark-field microscope"):
# glowing, rim-lit translucent cells on a near-black slide. Written next to
# the old art into assets/processed/overhaul/ and picked at runtime only when
# the overhaul is on (balance.overhaul), so the old look stays available.
# All white/grey: the game tints each sprite (SpriteBatch colours).

DF_BODY = 0.6        # germ body radius as a fraction of the frame half-width
DF_DIRS = 16         # facing directions per row (frame k faces angle k*TAU/16)
DF_FRAME = 64        # px per frame
DF_CELL_BODY = 0.78  # player body fraction (same as ShapeTextures.CELL_BODY)


ROTATES = ("runner", "spitter", "charger", "leech", "borer")  # germs whose whole body turns to face you


def _smin(a: np.ndarray, b: np.ndarray, k: float) -> np.ndarray:
    """Smooth union of two signed distances (k = blend width)."""
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
    return b * (1 - h) + a * h - k * h * (1 - h)


def _circ(x, y, cx, cy, r):
    return np.hypot(x - cx, y - cy) - r


def _germ_sdf(kind: str, x: np.ndarray, y: np.ndarray) -> np.ndarray:
    """Signed distance (frame units, < 0 inside) of one germ type, facing +x."""
    B = DF_BODY
    th = np.arctan2(y, x)
    rr = np.hypot(x, y)
    if kind == "grunt":      # coccus with soft knobs
        return rr - B * (1 + 0.06 * np.cos(7 * th))
    if kind == "swarm":      # tiny spiky spore
        return rr - B * 0.78 * (1 + 0.26 * np.maximum(np.cos(9 * th), 0) ** 3)
    if kind == "runner":     # comet: round head, tapering tail
        return _smin(_circ(x, y, 0.1 * B, 0, 0.78 * B), _circ(x, y, -0.62 * B, 0, 0.32 * B), 0.3 * B)
    if kind == "brute":      # big irregular lump
        return rr - B * (1 + 0.08 * np.cos(3 * th + 1.0) + 0.05 * np.cos(5 * th + 2.0))
    if kind == "spitter":    # round body with a nozzle toward you
        seg = np.clip(x, 0.5 * B, 1.1 * B)
        nozzle = np.hypot(x - seg, y) - 0.2 * B
        return _smin(_circ(x, y, -0.05 * B, 0, 0.88 * B), nozzle, 0.12 * B)
    if kind == "charger":    # spindle pointing at you
        a, b = 1.22 * B, 0.56 * B
        return (np.hypot(x / a, y / b) - 1.0) * b
    if kind == "splitter":   # dividing cell: two lobes and a waist
        return _smin(_circ(x, y, 0, -0.42 * B, 0.66 * B), _circ(x, y, 0, 0.42 * B, 0.66 * B), 0.08 * B)
    if kind == "boss":       # wavy mother cell
        return rr - B * (1 + 0.045 * np.cos(11 * th) + 0.03 * np.cos(4 * th))
    if kind == "colony":     # a raft of germs stuck together: one in the middle, six around it
        d = _circ(x, y, 0, 0, 0.5 * B)
        for k in range(6):
            a = 2 * np.pi * k / 6 + 0.26
            d = _smin(d, _circ(x, y, 0.68 * B * np.cos(a), 0.68 * B * np.sin(a), 0.4 * B), 0.05 * B)
        return d
    if kind == "clump":      # three of them
        d = None
        for k in range(3):
            a = 2 * np.pi * k / 3 - np.pi / 2
            c = _circ(x, y, 0.5 * B * np.cos(a), 0.5 * B * np.sin(a), 0.55 * B)
            d = c if d is None else _smin(d, c, 0.05 * B)
        return d
    if kind == "leech":      # a slug: thick rubbery body, narrower tail, a sucker for a mouth
        body = _smin(_circ(x, y, 0.42 * B, 0, 0.62 * B), _circ(x, y, -0.3 * B, 0, 0.46 * B), 0.4 * B)
        return _smin(body, _circ(x, y, -0.95 * B, 0, 0.24 * B), 0.35 * B)
    if kind == "borer":      # a fat grub behind a drill
        d = _smin(_circ(x, y, -0.12 * B, 0, 0.66 * B), _circ(x, y, -0.72 * B, 0, 0.44 * B), 0.16 * B)
        h = np.clip((x - 0.4 * B) / (1.02 * B), 0, 1)
        return np.minimum(d, np.maximum(np.abs(y) - 0.5 * B * (1 - h), np.maximum(0.38 * B - x, x - 1.42 * B)) * 0.9)
    if kind == "mimic":      # a pillow of a body, squarer than any germ, on two stubby feet
        q = np.maximum(np.hypot(np.maximum(np.abs(x) - 0.42 * B, 0), np.maximum(np.abs(y + 0.04 * B) - 0.36 * B, 0)) - 0.5 * B, -B)
        for s in (-1, 1):
            q = _smin(q, _circ(x, y, s * 0.42 * B, 0.86 * B, 0.2 * B), 0.08 * B)
        return q
    if kind == "hoarder":    # a stuffed bag with bulging cheeks and a tied-up top
        d = np.hypot(x / 1.0, (y - 0.14 * B) / 0.9) - 0.8 * B
        for s in (-1, 1):
            d = _smin(d, _circ(x, y, s * 0.72 * B, 0.3 * B, 0.36 * B), 0.1 * B)
            d = _smin(d, _circ(x, y, s * 0.26 * B, -0.98 * B, 0.16 * B), 0.05 * B)
        return _smin(d, _circ(x, y, 0, -0.76 * B, 0.2 * B), 0.14 * B)
    if kind == "sac":        # a hanging egg sac, wider at the bottom, on little roots
        d = np.hypot(x / 0.86, (y - 0.06 * B) / 1.0) - B * (0.92 + 0.1 * np.sin(th))
        for k in range(5):
            a = np.pi * (0.14 + 0.18 * k)
            d = _smin(d, _circ(x, y, 1.0 * B * np.cos(a), 0.98 * B * np.sin(a), 0.13 * B), 0.1 * B)
        return d
    # Campaign stage bosses (experimental overhaul round 1): their own silhouettes.
    if kind == "boss_clot":  # Clot Queen: a spiky fibrin star
        return rr - B * (0.84 + 0.2 * np.maximum(np.cos(9 * th), 0) ** 2.5)
    if kind == "boss_spore":  # Spore Mother: a round body ringed with spore pods
        d = rr - 0.8 * B
        for k in range(6):
            a = 2 * np.pi * k / 6 + 0.3
            d = _smin(d, _circ(x, y, 0.86 * B * np.cos(a), 0.86 * B * np.sin(a), 0.2 * B), 0.08 * B)
        return d
    if kind == "boss_gut":   # Gut Lord: a wide, lumpy sack
        return (np.hypot(x / 1.08, y / 0.8) - B * (1 + 0.05 * np.cos(6 * th + 0.5))) * 0.9
    if kind == "boss_mind":  # The Overmind: a brain with deep folds
        return rr - B * (0.96 + 0.035 * np.cos(15 * th) + 0.025 * np.cos(5 * th + 1.0))
    raise SystemExit(f"build_overhaul_art: no dark-field shape for enemy '{kind}' (add one)")


# Per-type insides: (organelles [(x, y, r) in units of B], nucleus (x, y, r) or None, rotates with facing)
_GERM_INSIDE = {
    "grunt": ([(-0.35, 0.4, 0.09), (-0.5, -0.2, 0.07), (0.05, 0.55, 0.06)], (-0.15, 0.05, 0.3), False),
    "swarm": ([], None, False),
    "runner": ([(-0.45, 0.12, 0.08)], (-0.05, 0.0, 0.26), True),
    "brute": ([(-0.5, 0.35, 0.1), (-0.3, -0.5, 0.08), (0.2, 0.55, 0.09), (-0.65, -0.05, 0.07), (0.3, -0.55, 0.06)], (-0.1, 0.0, 0.36), False),
    "spitter": ([(-0.45, 0.35, 0.08), (-0.4, -0.4, 0.07)], (-0.2, 0.0, 0.28), True),
    "charger": ([(-0.75, 0.0, 0.1), (-0.45, 0.2, 0.06)], (-0.1, 0.0, 0.24), True),
    "splitter": ([(0.25, -0.5, 0.07), (-0.25, 0.5, 0.07)], None, False),
    "colony": ([], None, False),
    "clump": ([], None, False),
    "leech": ([(-0.35, 0.2, 0.07), (-0.5, -0.16, 0.06), (-0.85, 0.02, 0.07)], None, True),
    "sac": ([(-0.36, 0.2, 0.27), (0.36, 0.1, 0.26), (0.06, 0.6, 0.24), (0.0, -0.4, 0.25)], None, False),
    "borer": ([(-0.6, 0.24, 0.07), (-0.8, -0.1, 0.06)], None, True),
    "mimic": ([], None, False),
    "hoarder": ([(-0.45, 0.62, 0.1), (0.1, 0.78, 0.09), (0.5, 0.56, 0.08)], None, False),
    "boss": ([(-0.5, 0.45, 0.1), (0.3, 0.6, 0.08), (-0.6, -0.3, 0.09), (0.45, -0.55, 0.07), (-0.2, -0.65, 0.06), (0.65, 0.1, 0.06)], (-0.15, 0.05, 0.4), False),
    "boss_clot": ([(-0.35, 0.35, 0.08), (0.3, 0.4, 0.07), (-0.4, -0.3, 0.08), (0.25, -0.4, 0.06)], (-0.05, 0.0, 0.3), False),
    "boss_spore": ([(0.86 * np.cos(2 * np.pi * k / 6 + 0.3), 0.86 * np.sin(2 * np.pi * k / 6 + 0.3), 0.1) for k in range(6)], (-0.1, 0.05, 0.34), False),
    "boss_gut": ([(-0.6, 0.35, 0.1), (-0.3, -0.45, 0.09), (0.2, 0.5, 0.08), (-0.75, -0.1, 0.07)], (-0.3, 0.0, 0.3), False),
    "boss_mind": ([(-0.5, 0.35, 0.06), (-0.35, -0.5, 0.06), (0.4, 0.55, 0.05), (0.5, -0.45, 0.05), (-0.65, -0.05, 0.05)], None, False),
}


def _germ_frame(kind: str, ang: float, n: int) -> np.ndarray:
    """One RGBA frame (float 0..1), the germ facing angle `ang`."""
    B = DF_BODY
    c = (np.arange(n) + 0.5) / n * 2 - 1
    px, py = np.meshgrid(c, c)
    rotates = kind in ROTATES
    ca, sa = np.cos(-ang), np.sin(-ang)
    lx, ly = px * ca - py * sa, px * sa + py * ca  # local: +x faces the target
    sx, sy = (lx, ly) if rotates else (px, py)
    d = _germ_sdf(kind, sx, sy)
    aa = 2.0 / n  # one pixel in frame units
    inside = np.clip(0.5 - d / aa, 0, 1)
    # Rim-lit membrane (bright, thin), a translucent body brighter toward the
    # rim (dark-field look), and a soft outer glow.
    rim = np.exp(-((d + 0.025) / 0.035) ** 2)
    body_v = 0.42 + 0.4 * np.clip(1 + d / (0.35 * B), 0, 1) ** 2
    glow = 0.5 * np.exp(-np.maximum(d, 0) / 0.075) * (d > 0)
    v = np.where(inside > 0, body_v, 1.0)
    a = np.maximum(inside * 0.58, glow)
    orgs, nuc, nuc_rot = _GERM_INSIDE[kind]
    ox, oy = (lx, ly) if nuc_rot else (px, py)
    for (gx, gy, gr) in orgs:  # bright granules
        g = np.clip(0.5 - _circ(ox, oy, gx * B, gy * B, gr * B) / aa, 0, 1) * inside
        v = v * (1 - g) + 0.95 * g
        a = np.maximum(a, g * 0.8)
    nuclei = [nuc] if nuc else []
    if kind == "splitter":
        nuclei = [(0.0, -0.42, 0.24), (0.0, 0.42, 0.24)]
    for (nx, ny, nr) in nuclei:  # nucleus: a dim core with its own faint rim
        nd = _circ(ox, oy, nx * B, ny * B, nr * B)
        core = np.clip(0.5 - nd / aa, 0, 1) * inside
        v = v * (1 - core) + 0.55 * core
        a = np.maximum(a, core * 0.62)
        nrim = np.exp(-(nd / 0.02) ** 2) * inside
        v = np.maximum(v, 0.9 * nrim)
        a = np.maximum(a, nrim * 0.7)
    a = np.maximum(a, rim * np.clip(1.2 - np.abs(d) / 0.08, 0, 1))
    v = np.maximum(v, rim)
    # Eyes (always face the target): dark pupils with a tiny highlight.
    er = (0.13 if kind == "swarm" else 0.17) * B
    ex = (0.3 if kind == "swarm" else 0.36) * B
    if kind == "charger":
        ex = 0.62 * B
    if kind == "boss":
        er, ex = 0.12 * B, 0.45 * B
    for side in (-1, 1):
        ey = side * (0.24 if kind == "swarm" else 0.3) * B
        ed = _circ(lx, ly, ex, ey, er)
        eye = np.clip(0.5 - ed / aa, 0, 1)
        v = v * (1 - eye) + 0.06 * eye
        a = np.maximum(a, eye)
        hl = np.clip(0.5 - _circ(lx, ly, ex + 0.35 * er, ey - 0.35 * er, 0.32 * er) / aa, 0, 1)
        v = v * (1 - hl) + 1.0 * hl
    a = a * np.clip((1.0 - np.hypot(px, py)) / 0.1, 0, 1)  # glow never reaches the frame edge
    return np.dstack([v, v, v, np.clip(a, 0, 1)])


def _save_rgba(arr: np.ndarray, out: Path) -> None:
    out.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray((np.clip(arr, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(out, optimize=True)
    print(f"wrote {out.relative_to(ROOT)}")


def _aa_mask(d: np.ndarray, aa: float) -> np.ndarray:
    return np.clip(0.5 - d / aa, 0, 1)


def _periodic_noise(size: int, rng, lo: float, hi: float) -> np.ndarray:
    """Band-limited noise in [-1, 1] (FFT-filtered white noise, so it tiles)."""
    w = rng.normal(0, 1, (size, size))
    fy = np.fft.fftfreq(size)[:, None] * size
    fx = np.fft.fftfreq(size)[None, :] * size
    f = np.hypot(fx, fy)
    mask = np.exp(-((np.log(np.maximum(f, 1e-3)) - np.log((lo * hi) ** 0.5)) / (0.5 * np.log(hi / lo) + 1e-6)) ** 2)
    mask[0, 0] = 0
    n = np.real(np.fft.ifft2(np.fft.fft2(w) * mask))
    return n / (np.abs(n).max() + 1e-9)


# Experimental overhaul (2026-12-20): "vivid" germs. Opaque, cel-shaded
# bodies with an ink outline and a soft contact shadow (tinted in game), and a
# second, untinted detail layer (googly eyes that look at you + a gloss
# highlight). Both layers live in one atlas (body rows, then detail rows) so
# the view draws them interleaved from one texture: one draw call, and each
# germ's eyes stay on its own body.
def _vivid_frames(kind: str, ang: float, n: int, rage: bool = False):
    B = DF_BODY
    c = (np.arange(n) + 0.5) / n * 2 - 1
    px, py = np.meshgrid(c, c)
    rotates = kind in ROTATES
    ca, sa = np.cos(-ang), np.sin(-ang)
    lx, ly = px * ca - py * sa, px * sa + py * ca  # local: +x faces the target
    sx, sy = (lx, ly) if rotates else (px, py)
    d = _germ_sdf(kind, sx, sy)
    aa = 2.0 / n
    ow = 0.085  # ink outline width (frame units)
    inside = _aa_mask(d, aa)
    body = _aa_mask(d + ow, aa)
    depth = np.clip(-(d + ow) / (0.5 * B), 0, 1)
    lam = np.clip((px * 0.55 + py * 0.8) / B, -1, 1) * -1  # light from the top left (screen space)
    v = 0.80 + 0.14 * lam + 0.06 * depth - 0.25 * (1 - depth) ** 4
    orgs, nuc, nuc_rot = _GERM_INSIDE[kind]
    ox, oy = (lx, ly) if nuc_rot else (px, py)
    for (gx, gy, gr) in orgs:
        v = v * (1 - _aa_mask(_circ(ox, oy, gx * B, gy * B, gr * B), aa) * body * 0.28)
    nuclei = [nuc] if nuc else []
    if kind == "splitter":
        nuclei = [(0.0, -0.42, 0.24), (0.0, 0.42, 0.24)]
    for (nx, ny, nr) in nuclei:
        v = v * (1 - _aa_mask(_circ(ox, oy, nx * B, ny * B, nr * B), aa) * body * 0.16)
    ol = inside * (1 - body)
    v = v * (1 - ol) + 0.2 * ol
    if rotates:  # contact shadow: the shape moved down a little, dark, outside the body
        qx, qy = px, py - 0.08
        sd = _germ_sdf(kind, qx * ca - qy * sa, qx * sa + qy * ca)
    else:
        sd = _germ_sdf(kind, px, py - 0.08)
    sh = np.clip(1 - (sd + 0.02) / 0.1, 0, 1) * 0.5 * (1 - inside)
    a_body = np.clip(inside + sh, 0, 1)
    v_body = np.where(inside > 0, v * inside / np.maximum(a_body, 1e-6), 0.0)
    fade = np.clip((1.0 - np.hypot(px, py)) / 0.08, 0, 1)
    body_f = np.dstack([v_body, v_body, v_body, a_body * fade])
    if kind.startswith("boss"):
        return body_f, _boss_face(kind, ang, px, py, body, fade, aa, rage)
    dv = np.zeros_like(px)
    da = np.zeros_like(px)

    def over(val, alpha):
        nonlocal dv, da
        na = alpha + da * (1 - alpha)
        dv = np.where(na > 0, (val * alpha + dv * da * (1 - alpha)) / np.maximum(na, 1e-6), 0)
        da = na

    hd = np.hypot(px + 0.34 * B, (py + 0.44 * B) / 0.6)
    over(1.0, np.clip(1 - hd / (0.22 * B), 0, 1) ** 1.2 * body * 0.55)  # gloss
    if kind in ("colony", "clump"):  # a pair of eyes on every lobe: many germs, not one
        lobes = [(0.0, 0.0, 0.5)] + [(0.68 * np.cos(2 * np.pi * k / 6 + 0.26), 0.68 * np.sin(2 * np.pi * k / 6 + 0.26), 0.4) for k in range(6)] \
            if kind == "colony" else [(0.5 * np.cos(2 * np.pi * k / 3 - np.pi / 2), 0.5 * np.sin(2 * np.pi * k / 3 - np.pi / 2), 0.55) for k in range(3)]
        gx, gy = np.cos(ang), np.sin(ang)
        for (cx, cy, cr) in lobes:
            er = cr * (0.31 if kind == "colony" else 0.32) * B
            for side in (-1, 1):
                qx = (cx + 0.22 * cr * gx) * B - side * 0.95 * er * gy
                qy = (cy + 0.22 * cr * gy) * B + side * 0.95 * er * gx
                ed = _circ(px, py, qx, qy, er)
                over(0.08, _aa_mask(ed - 0.035 * B, aa))
                over(1.0, _aa_mask(ed, aa))
                over(0.04, _aa_mask(_circ(px, py, qx + 0.34 * er * gx, qy + 0.34 * er * gy, 0.58 * er), aa))
        return body_f, np.dstack([dv, dv, dv, da * fade])
    if kind == "sac":  # no face of its own: the ones inside peek out at you, and a wet shine
        for (gx, gy, gr) in _GERM_INSIDE["sac"][0]:
            over(0.12, _aa_mask(_circ(px, py, gx * B, gy * B, gr * B), aa) * body * 0.45)
            for side in (-1, 1):
                qx = (gx + 0.2 * gr * np.cos(ang)) * B - side * 0.42 * gr * B * np.sin(ang) * 0.4 + side * 0.4 * gr * B * 0.8
                qy = (gy + 0.25 * gr * np.sin(ang)) * B
                over(1.0, _aa_mask(_circ(px, py, qx, qy, 0.3 * gr * B), aa) * body)
                over(0.04, _aa_mask(_circ(px, py, qx + 0.09 * gr * B * np.cos(ang), qy + 0.09 * gr * B * np.sin(ang), 0.17 * gr * B), aa) * body)
        over(1.0, _aa_mask(_seg(px, py, (-0.56 * B, -0.12 * B), (-0.42 * B, -0.5 * B), 0.06 * B), aa) * body * 0.8)
        return body_f, np.dstack([dv, dv, dv, da * fade])
    if kind == "leech":  # a round sucker full of teeth, small mean eyes behind it
        mx = 0.66 * B
        over(0.06, _aa_mask(_circ(lx, ly, mx, 0, 0.42 * B), aa))
        over(0.5, _aa_mask(_circ(lx, ly, mx, 0, 0.33 * B), aa))
        gum = _aa_mask(_circ(lx, ly, mx, 0, 0.34 * B), aa)
        over(0.12, _aa_mask(_circ(lx, ly, mx, 0, 0.17 * B), aa))
        for k in range(6):
            a = 2 * np.pi * k / 6
            r0 = np.hypot(lx - mx, ly)
            t0 = np.abs((np.arctan2(ly, lx - mx) - a + np.pi) % (2 * np.pi) - np.pi)
            tooth = np.maximum(t0 * r0 - 0.1 * B * np.clip((r0 - 0.12 * B) / (0.2 * B), 0, 1), np.maximum(0.12 * B - r0, r0 - 0.33 * B))
            over(1.0, _aa_mask(tooth, aa))
            gum = gum * (1 - _aa_mask(tooth, aa))
        for side in (-1, 1):
            ex, ey, er = 0.02 * B, side * 0.36 * B, 0.2 * B
            ed = _circ(lx, ly, ex, ey, er)
            over(0.08, _aa_mask(ed - 0.06 * B, aa))
            over(1.0, _aa_mask(ed, aa))
            over(0.04, _aa_mask(_circ(lx, ly, ex + 0.3 * er, ey - side * 0.2 * er, 0.55 * er), aa))
            over(0.08, _aa_mask(_seg(lx, ly, (ex - 0.8 * er, ey + side * 1.15 * er), (ex + 1.3 * er, ey + side * 0.3 * er), 0.055 * B), aa))  # brow
        return body_f, np.dstack([np.clip(dv * (1 + 0.7 * gum), 0, 1), dv * (1 - 0.65 * gum), dv * (1 - 0.5 * gum), da * fade])
    if kind == "borer":  # the drill: pale metal with dark grooves winding round it, two goggle eyes behind
        h = np.clip((lx - 0.4 * B) / (1.02 * B), 0, 1)
        drill = np.maximum(np.abs(ly) - 0.5 * B * (1 - h) + 0.09, np.maximum(0.44 * B - lx, lx - 1.3 * B))
        steel = _aa_mask(drill, aa)
        over(0.86, steel)
        over(0.22, steel * (np.mod((lx + 0.45 * ly) / (0.27 * B), 1.0) < 0.36))
        over(1.0, _aa_mask(_seg(lx, ly, (0.52 * B, -0.2 * B), (0.95 * B, -0.07 * B), 0.03 * B), aa) * steel * 0.9)
        for side in (-1, 1):
            ex, ey, er = 0.06 * B, side * 0.3 * B, 0.24 * B
            ed = _circ(lx, ly, ex, ey, er)
            over(0.08, _aa_mask(ed - 0.07 * B, aa))
            over(1.0, _aa_mask(ed, aa))
            over(0.04, _aa_mask(_circ(lx, ly, ex + 0.36 * er, ey, 0.55 * er), aa))
        for cx in (-0.44, -0.78):  # its rings
            over(0.1, np.clip(1 - np.abs(np.hypot(lx - (cx + 0.75) * B, ly) - 0.75 * B) / (0.045 * B), 0, 1) * body * 0.4 * (lx < 0))
        return body_f, np.dstack([dv, dv, dv, da * fade])
    if kind == "mimic":  # nearly all mouth: jagged teeth top and bottom, a red throat, one eye bigger than the other
        gx, gy = np.cos(ang), np.sin(ang)
        qx, qy = px - 0.07 * B * gx, py - 0.05 * B * gy
        mouth = np.maximum(np.abs(qx) - 0.66 * B, np.abs(qy - 0.3 * B) - 0.36 * B + 0.14 * B * np.clip(np.abs(qx) / (0.66 * B), 0, 1) ** 2)
        m = _aa_mask(mouth, aa) * body
        over(0.06, _aa_mask(mouth - 0.05 * B, aa) * body)
        over(0.42, m)
        red = m.copy()
        zig = np.abs(np.mod(qx / (0.3 * B) + 0.5, 1.0) - 0.5) * 2  # 0 at a tooth's middle
        for edge, up in ((-0.06, 1), (0.66, -1)):
            t = (qy - edge * B) * up
            tooth = _aa_mask(t - 0.25 * B * (1 - zig), aa) * m
            over(1.0, tooth)
            red = red * (1 - tooth)
        for (ex, er) in ((-0.34 * B, 0.27 * B), (0.36 * B, 0.2 * B)):
            ey = -0.5 * B
            ed = _circ(qx, qy, ex, ey, er)
            over(0.08, _aa_mask(ed - 0.06 * B, aa))
            over(1.0, _aa_mask(ed, aa))
            over(0.04, _aa_mask(_circ(qx, qy, ex + 0.38 * er * gx, ey + 0.38 * er * gy, 0.5 * er), aa))
            red = red * (1 - _aa_mask(ed - 0.06 * B, aa))
        return body_f, np.dstack([np.clip(dv * (1 + 1.1 * red), 0, 1), dv * (1 - 0.6 * red), dv * (1 - 0.35 * red), da * fade])
    if kind == "hoarder":  # a burglar's mask, shifty eyes, two buck teeth
        gx, gy = np.cos(ang), np.sin(ang)
        qx, qy = px - 0.08 * B * gx, py - 0.06 * B * gy
        band = np.hypot(qx / 1.0, (qy + 0.12 * B) / 0.42) - 0.78 * B
        over(0.1, _aa_mask(band * 0.6, aa) * body)
        for side in (-1, 1):
            ex, ey, er = side * 0.34 * B, -0.12 * B, 0.22 * B
            over(1.0, _aa_mask(_circ(qx, qy, ex, ey, er), aa))
            over(0.04, _aa_mask(_circ(qx, qy, ex + 0.45 * er * gx, ey + 0.4 * er * gy, 0.52 * er), aa))
            tooth = np.maximum(np.abs(qx - side * 0.11 * B) - 0.09 * B, np.abs(qy - 0.42 * B) - 0.14 * B)
            over(0.08, _aa_mask(tooth - 0.05 * B, aa) * body)
        for side in (-1, 1):
            tooth = np.maximum(np.abs(qx - side * 0.11 * B) - 0.09 * B, np.abs(qy - 0.42 * B) - 0.14 * B)
            over(1.0, _aa_mask(tooth, aa) * body)
        knot = np.maximum(np.abs(px) - 0.3 * B, np.abs(py + 0.62 * B) - 0.06 * B)
        over(0.12, _aa_mask(knot, aa) * body * 0.8)  # the string
        return body_f, np.dstack([dv, dv, dv, da * fade])
    er, ex, eys = 0.23 * B, 0.36 * B, 0.31 * B
    if kind == "swarm":
        er, ex, eys = 0.24 * B, 0.3 * B, 0.3 * B
    elif kind == "charger":
        er, ex, eys = 0.2 * B, 0.55 * B, 0.26 * B
    if kind == "brute":
        er, ex = 0.19 * B, 0.42 * B
    elif kind == "splitter":
        ex = 0.3 * B
    for side in (-1, 1):
        ey = side * eys
        ed = _circ(lx, ly, ex, ey, er)
        over(0.08, _aa_mask(ed - 0.07 * B, aa))  # dark eye rim
        over(1.0, _aa_mask(ed, aa))  # white
        over(0.04, _aa_mask(_circ(lx, ly, ex + 0.36 * er, ey, 0.58 * er), aa))  # pupil, looking at you
        over(1.0, _aa_mask(_circ(lx, ly, ex + 0.2 * er, ey - 0.3 * er, 0.2 * er), aa))  # glint
    det_f = np.dstack([dv, dv, dv, da * fade])
    return body_f, det_f


def _seg(px, py, a, b, r):
    """Distance to a capsule from a to b with radius r."""
    pax, pay, bax, bay = px - a[0], py - a[1], b[0] - a[0], b[1] - a[1]
    h = np.clip((pax * bax + pay * bay) / max(bax * bax + bay * bay, 1e-9), 0, 1)
    return np.hypot(pax - bax * h, pay - bay * h) - r


def _boss_face(kind: str, ang: float, px, py, body, fade, aa: float, rage: bool):
    """A stage boss's face: upright on screen (so it reads as a face), pupils and
    a small shift of the whole face toward you. rage = her later HP phases."""
    B = DF_BODY
    rgb = np.zeros(px.shape + (3,))
    da = np.zeros_like(px)

    def over(col, alpha):
        nonlocal rgb, da
        na = alpha + da * (1 - alpha)
        mix = col * alpha[..., None] if isinstance(col, np.ndarray) else np.array(col) * alpha[..., None]
        rgb = np.where(na[..., None] > 0, (mix + rgb * (da * (1 - alpha))[..., None]) / np.maximum(na, 1e-6)[..., None], 0)
        da = na

    ink = (0.07, 0.03, 0.08)
    white = (1.0, 1.0, 1.0)
    lx, ly = np.cos(ang), np.sin(ang)  # where she looks (screen space)
    fx, fy = px - 0.09 * B * lx, py - 0.09 * B * ly
    u = B
    hd = np.hypot(px + 0.34 * B, (py + 0.5 * B) / 0.6)
    over(white, np.clip(1 - hd / (0.22 * B), 0, 1) ** 1.2 * body * 0.5)  # gloss
    if kind == "boss_mind":  # folds
        for k in range(7):
            a = 2 * np.pi * k / 7
            g = np.abs(np.hypot(px - 0.62 * B * np.cos(a), py - 0.62 * B * np.sin(a)) - 0.3 * B)
            over(ink, np.clip(1 - g / (0.035 * B), 0, 1) * body * 0.45)
    if rage:  # hot cracks running out from the face
        rng = np.random.default_rng(len(kind) * 31 + 5)
        for k in range(6):
            a = 2 * np.pi * k / 6 + 0.45
            pts = [(0.5 * u * np.cos(a), 0.5 * u * np.sin(a))]
            for step in (0.68, 0.84, 1.02):
                j = a + rng.uniform(-0.22, 0.22)
                pts.append((step * u * np.cos(j), step * u * np.sin(j)))
            for s in range(3):
                d = _seg(px, py, pts[s], pts[s + 1], (0.04 - 0.01 * s) * u)
                over((0.45, 0.02, 0.06), _aa_mask(d - 0.022 * u, aa) * body)
                over((1.0, 0.62, 0.2), _aa_mask(d, aa) * body)
    # eyes
    if kind == "boss_mind":
        eyes, er, ey = [0.0], 0.29 * u, -0.16 * u
    elif kind == "boss_gut":
        eyes, er, ey = [-0.34 * u, 0.34 * u], 0.155 * u, -0.34 * u
    else:
        eyes, er, ey = [-0.31 * u, 0.31 * u], 0.2 * u, -0.17 * u
    iris = (1.0, 0.86, 0.22) if rage else white
    for ex in eyes:
        ed = _circ(fx, fy, ex, ey, er)
        over(ink, _aa_mask(ed - 0.065 * u, aa))
        over(iris, _aa_mask(ed, aa))
        cx, cy = ex + 0.34 * er * lx, ey + 0.34 * er * ly + 0.08 * er
        if rage:  # slit pupils
            over((0.5, 0.0, 0.05), _aa_mask(_seg(fx, fy, (cx, cy - 0.45 * er), (cx, cy + 0.45 * er), 0.17 * er), aa))
        else:
            over(ink, _aa_mask(_circ(fx, fy, cx, cy, 0.52 * er), aa))
        over(white, _aa_mask(_circ(fx, fy, cx + 0.18 * er, cy - 0.24 * er, 0.17 * er), aa))
    # brows: angry, low toward the middle (lower still when enraged)
    drop = (0.3 if rage else 0.12) * er
    if kind == "boss_mind":
        brows = [((-1.25 * er, ey - 1.15 * er - 0.1 * er), (0.0, ey - 0.78 * er + drop)),
                 ((0.0, ey - 0.78 * er + drop), (1.25 * er, ey - 1.25 * er))]
    else:
        brows = [((s * (abs(eyes[-1]) + 1.05 * er), ey - 1.6 * er), (s * (abs(eyes[-1]) - 0.85 * er), ey - 0.95 * er + drop))
                 for s in (-1, 1)]
    for a, b in brows:
        over(ink, _aa_mask(_seg(fx, fy, a, b, 0.062 * u), aa))
    # mouth: a wide grin with fangs; open and full of teeth when enraged
    wide = {"boss_gut": 0.62, "boss_mind": 0.34}.get(kind, 0.45) * u
    top = {"boss_gut": 0.04, "boss_mind": 0.28}.get(kind, 0.2) * u
    deep = {"boss_gut": 0.4, "boss_mind": 0.24}.get(kind, 0.24) * u
    if rage:
        deep *= 1.55
        wide *= 1.08
    lip = top + 0.09 * u * (fx / wide) ** 2 * (-1)  # corners curl up
    md = np.maximum((np.hypot(fx / wide, (fy - lip) / deep) - 1.0) * min(wide, deep), lip - fy)
    over(ink, _aa_mask(md - 0.055 * u, aa))
    over((0.36, 0.04, 0.12) if rage else (0.17, 0.02, 0.1), _aa_mask(md, aa))
    over((0.92, 0.3, 0.36), _aa_mask(md, aa) * _aa_mask(_circ(fx, fy, 0.0, top + deep * 1.02, wide * 0.55), aa))  # tongue
    inside = _aa_mask(md, aa)
    teeth = (-0.66, -0.33, 0.0, 0.33, 0.66) if rage else (-0.56, 0.56)
    for t in teeth:
        tx = t * wide
        h = (0.2 if abs(t) > 0.5 else 0.13) * u
        base = top - 0.09 * u * t * t
        hang = np.clip((fy - base) / h, 0, 1)
        tooth = np.abs(fx - tx) - 0.075 * u * (1 - hang)
        over(white, _aa_mask(np.maximum(tooth, np.maximum(base - 0.01 - fy, fy - base - h)), aa) * inside)
    if rage:  # lower teeth
        for t in (-0.42, 0.0, 0.42):
            tx = t * wide
            base = top + deep * np.sqrt(max(1 - t * t, 0)) * 0.96
            rise = np.clip((base - fy) / (0.13 * u), 0, 1)
            tooth = np.abs(fx - tx) - 0.065 * u * (1 - rise)
            over(white, _aa_mask(np.maximum(tooth, np.maximum(fy - base, base - 0.13 * u - fy)), aa) * inside)
    return np.dstack([rgb[..., 0], rgb[..., 1], rgb[..., 2], da * fade])


def build_overhaul_germs() -> None:
    """germs_df.png: body rows (one per enemy, data/enemies.json order, tinted
    in game), then the same number of detail rows (eyes + gloss, untinted);
    DF_DIRS facings per row."""
    import json
    ids = [e["id"] for e in json.loads((ROOT / "data" / "enemies.json").read_text())]
    n = DF_FRAME
    rows = len(ids)
    atlas = np.zeros((n * rows * 2, n * DF_DIRS, 4))
    for row, kind in enumerate(ids):
        for k in range(DF_DIRS):
            b, d = _vivid_frames(kind, 2 * np.pi * k / DF_DIRS, n)
            atlas[row * n:(row + 1) * n, k * n:(k + 1) * n] = b
            atlas[(rows + row) * n:(rows + row + 1) * n, k * n:(k + 1) * n] = d
    _save_rgba(atlas, ROOT / "assets" / "processed" / "overhaul" / "germs_df.png")


def build_overhaul_boss(n: int = 192) -> None:
    """boss_df.png: the Mother Cell at twice the germ frame size (she is drawn
    ~260 px wide): row 0 body (tinted), row 1 face (untinted), row 2 the face once
    her HP phases turn (enraged), DF_DIRS facings.
    boss_df_<sprite>.png: the campaign stage bosses (stages.json boss.sprite)."""
    for kind, out in [("boss", "boss_df.png"), ("boss_clot", "boss_df_clot.png"), ("boss_spore", "boss_df_spore.png"),
                      ("boss_gut", "boss_df_gut.png"), ("boss_mind", "boss_df_mind.png")]:
        atlas = np.zeros((n * 3, n * DF_DIRS, 4))
        for k in range(DF_DIRS):
            ang = 2 * np.pi * k / DF_DIRS
            b, d = _vivid_frames(kind, ang, n)
            atlas[0:n, k * n:(k + 1) * n] = b
            atlas[n:2 * n, k * n:(k + 1) * n] = d
            atlas[2 * n:3 * n, k * n:(k + 1) * n] = _vivid_frames(kind, ang, n, rage=True)[1]
        _save_rgba(atlas, ROOT / "assets" / "processed" / "overhaul" / out)


def build_overhaul_player(n: int = 128) -> None:
    """player_df.png: the white cell (nucleus drawn by the game): an opaque,
    softly shaded body with a darker membrane line, granules, a gloss and a
    soft outer glow so it is the brightest thing on the dish."""
    c = (np.arange(n) + 0.5) / n * 2 - 1
    x, y = np.meshgrid(c, c)
    body = DF_CELL_BODY
    d = np.hypot(x, y) - body * (1 + 0.015 * np.cos(9 * np.arctan2(y, x)))
    aa = 2.0 / n
    ow = 0.06
    inside = _aa_mask(d, aa)
    core = _aa_mask(d + ow, aa)
    depth = np.clip(-(d + ow) / 0.45, 0, 1)
    lam = -np.clip((x * 0.55 + y * 0.8) / body, -1, 1)
    v = 0.93 + 0.07 * lam + 0.04 * depth - 0.16 * (1 - depth) ** 4
    for (gx, gy, gr) in [(0.32, 0.36, 0.06), (-0.38, 0.22, 0.05), (0.12, -0.45, 0.045), (-0.2, 0.5, 0.04), (0.45, -0.1, 0.035)]:
        g = _aa_mask(_circ(x, y, gx, gy, gr), aa) * core
        v = v * (1 - g) + 0.72 * g
    hd = np.hypot(x + 0.36, (y + 0.42) / 0.6)
    gl = np.clip(1 - hd / 0.2, 0, 1) ** 1.2 * core
    v = v + (1.0 - v) * gl
    ol = inside * (1 - core)
    v = v * (1 - ol) + 0.42 * ol
    glow = 0.42 * np.exp(-np.maximum(d, 0) / 0.08) * (d > 0)
    a = np.maximum(inside, glow)
    v = np.where(inside > 0, v, 1.0)
    a = a * np.clip((1.0 - np.hypot(x, y)) / 0.06, 0, 1)
    _save_rgba(np.dstack([v, v, v, a]), ROOT / "assets" / "processed" / "overhaul" / "player_df.png")


# Campaign floors (experimental overhaul): one per organ stage, data/stages.json
# "floor_tex". (name, base RGB, blotch RGB, network RGB, bokeh colours, seed)
STAGE_FLOORS = [
    ("wound", (58, 31, 31), (16, 7, 7), (24, 11, 10), [(184, 100, 88), (170, 78, 92), (150, 90, 66)], 25),  # warm flesh
    ("blood", (44, 10, 18), (12, 3, 5), (16, 4, 8), [(150, 30, 50), (120, 20, 60), (170, 60, 60)], 21),
    ("lungs", (44, 36, 46), (9, 7, 9), (7, 5, 7), [(130, 100, 112), (112, 88, 108), (140, 112, 118)], 22),  # cool dusty rose with a honeycomb of air sacs (it was a second Wound); kept dark so small germs show
    ("gut", (46, 22, 14), (10, 5, 3), (16, 8, 5), [(150, 84, 58), (132, 58, 46), (164, 100, 62)], 23),  # dark terracotta (ochre read as mud and swallowed the acid and yellow germs)
    ("brain", (44, 14, 42), (11, 4, 11), (16, 6, 16), [(170, 60, 150), (120, 50, 160), (190, 90, 170)], 24),
]


def build_stage_floors() -> None:
    for (name, base, blot, net, cols, seed) in STAGE_FLOORS:
        build_overhaul_background(512, base=base, blot=blot, net=net, cols=cols, seed=seed,
                                  out=f"bg_{name}.png", alveoli=name == "lungs")


def build_wound_cut() -> None:
    """cut.png: the gash the Wound's germs pour out of (drawn once, under the
    start): a jagged dark slit with swollen pink lips and a few clots."""
    w, h, k = 512, 192, 3
    rng = np.random.default_rng(31)

    def slit(half: float) -> list:
        xs = np.linspace(26, w - 26, 26)
        mid = h / 2 + np.sin(xs / 90.0) * 12 + rng.normal(0, 3.5, xs.size)
        t = np.clip(np.sin(np.pi * (xs - 26) / (w - 52)), 0, 1) ** 0.7
        top = [(x * k, (y - half * tt - rng.uniform(0, 4)) * k) for x, y, tt in zip(xs, mid, t)]
        bot = [(x * k, (y + half * tt + rng.uniform(0, 4)) * k) for x, y, tt in zip(xs, mid, t)]
        return top + bot[::-1]

    img = Image.new("RGBA", (w * k, h * k), (0, 0, 0, 0))
    for half, col, blur in ((52, (214, 96, 96, 120), 9), (34, (196, 62, 70, 235), 2),
                            (24, (92, 8, 22, 255), 1), (11, (34, 0, 8, 255), 1)):
        rng = np.random.default_rng(31)  # the same ragged edge at every depth
        layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
        ImageDraw.Draw(layer).polygon(slit(half), fill=col)
        img.alpha_composite(layer.filter(ImageFilter.GaussianBlur(blur * k)))
    d = ImageDraw.Draw(img)
    rng = np.random.default_rng(33)
    for _ in range(34):  # clots and droplets around the lips
        x = rng.uniform(40, w - 40)
        y = h / 2 + rng.choice([-1, 1]) * rng.uniform(30, 68) + np.sin(x / 90.0) * 12
        r = rng.uniform(1.5, 6.0)
        d.ellipse([(x - r) * k, (y - r) * k, (x + r) * k, (y + r) * k], fill=(128, 16, 34, int(rng.uniform(150, 235))))
    img.resize((w, h), Image.LANCZOS).save(ROOT / "assets" / "processed" / "overhaul" / "cut.png", optimize=True)
    print("wrote assets/processed/overhaul/cut.png")


def build_overhaul_background(size: int = 512, base=(16, 34, 52), blot=(4, 8, 10), net=(3, 8, 9),
                              cols=None, seed: int = 7, out: str = "bg_df.png", alveoli: bool = False) -> None:
    """bg_df.png: a living agar plate: deep teal-blue with big soft blotches,
    a faint cell-wall network, out-of-focus cells and specks. Seamless (FFT
    noise and wrapped distances). The campaign's organ floors reuse it with
    their own colours (build_stage_floors)."""
    rng = np.random.default_rng(seed)
    yy, xx = np.mgrid[0:size, 0:size].astype(float)

    def wrap_d(cx, cy):
        dx = np.abs(xx - cx); dx = np.minimum(dx, size - dx)
        dy = np.abs(yy - cy); dy = np.minimum(dy, size - dy)
        return np.hypot(dx, dy)

    img = np.zeros((size, size, 3)) + np.array(base, float)
    low = _periodic_noise(size, rng, 1.5, 4)
    mid = _periodic_noise(size, rng, 6, 14)
    img += low[..., None] * np.array(blot, float) + mid[..., None] * np.array(blot, float) * 0.45
    ridge = 1 - np.abs(_periodic_noise(size, rng, 5, 9))
    img += (np.clip(ridge - 0.86, 0, 1) / 0.14)[..., None] ** 2 * np.array(net, float)
    cols = [np.array(c, float) for c in (cols or [(40, 120, 140), (70, 60, 140), (30, 110, 90)])]
    for i in range(12):
        cx, cy, r = rng.uniform(0, size), rng.uniform(0, size), rng.uniform(18, 52)
        dd = wrap_d(cx, cy)
        disc = 1 / (1 + np.exp((dd - r) / 2.5))
        rim = np.exp(-((dd - r * 0.92) / 3.0) ** 2)
        img += (disc * 0.5 + rim * 0.8)[..., None] * cols[i % 3] * rng.uniform(0.05, 0.11)
    for _ in range(90):
        cx, cy = rng.uniform(0, size), rng.uniform(0, size)
        dd = wrap_d(cx, cy)
        img += (np.exp(-(dd / rng.uniform(0.7, 1.6)) ** 2) * rng.uniform(14, 34))[..., None] * np.array([0.6, 0.9, 1.0])
    if alveoli:  # the lungs: a seamless honeycomb of air sacs (walls where two centres tie)
        step = size / 5.0
        ux = xx + _periodic_noise(size, rng, 3, 6) * 13.0  # bent coordinates: round, uneven sacs, not a tile grid
        uy = yy + _periodic_noise(size, rng, 3, 6) * 13.0
        ds = []
        for i in range(5):
            for j in range(5):
                dx = np.abs(ux - (i + 0.5 * (j % 2)) * step - rng.uniform(-24, 24)) % size
                dy = np.abs(uy - (j + 0.5) * step - rng.uniform(-24, 24)) % size
                ds.append(np.hypot(np.minimum(dx, size - dx), np.minimum(dy, size - dy)))
        d = np.sort(np.stack(ds), axis=0)
        wall = np.exp(-((d[1] - d[0]) / 13.0) ** 2)
        sac = np.clip(1 - d[0] / (step * 0.55), 0, 1)
        img += wall[..., None] * np.array([16.0, 9.0, 11.0]) - sac[..., None] * np.array([8.0, 6.0, 5.0])
    img += rng.normal(0, 1.0, (size, size, 1))
    Image.fromarray(np.clip(img, 0, 255).astype(np.uint8), "RGB").save(ROOT / "assets" / "processed" / "overhaul" / out, optimize=True)
    print(f"wrote assets/processed/overhaul/{out}")


def build_overhaul_art() -> None:
    build_antibody_art()
    build_gem_art()
    build_organ_props()
    build_chest_art()
    build_pickup_art()
    build_overhaul_germs()
    build_overhaul_boss()
    build_stage_floors()
    build_wound_cut()
    build_overhaul_player()
    build_overhaul_background()


# ------------------------------------------------------------------ chest

CHEST_INK = (24, 10, 34, 255)
CHEST_WOOD = (168, 62, 78)
CHEST_WOOD_DARK = (112, 34, 62)
CHEST_GOLD = (255, 198, 56)
CHEST_GOLD_HI = (255, 238, 150)
CHEST_GOLD_DARK = (196, 122, 30)


def _chest_part(k: int, shape, top, bottom, box, gloss: float = 0.0) -> Image.Image:
    """One chunky part: `shape(draw, fill, grow)` paints its silhouette; it gets
    a vertical gradient from `top` to `bottom`, a dark ink outline and a gloss."""
    size = 256 * k
    ink = Image.new("L", (size, size), 0)
    shape(ImageDraw.Draw(ink), 255, 6 * k)
    face = Image.new("L", (size, size), 0)
    shape(ImageDraw.Draw(face), 255, 0)
    y0, y1 = box[0] * k, box[1] * k
    ramp = np.clip((np.arange(size) - y0) / max(y1 - y0, 1), 0, 1)[:, None, None]
    rgb = np.array(top)[None, None, :] * (1 - ramp) + np.array(bottom)[None, None, :] * ramp
    rgb = np.repeat(rgb, size, axis=1)
    grad = Image.fromarray(np.dstack([rgb, np.full((size, size), 255)]).astype(np.uint8), "RGBA")
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.paste(Image.new("RGBA", (size, size), CHEST_INK), (0, 0), ink)
    out.paste(grad, (0, 0), face)
    if gloss > 0:
        g = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        ImageDraw.Draw(g).ellipse([52 * k, (box[0] + 4) * k, 204 * k, (box[0] + 30) * k], fill=(255, 255, 255, int(255 * gloss)))
        out.alpha_composite(Image.composite(g, Image.new("RGBA", (size, size), (0, 0, 0, 0)), face))
    return out


def _rrect(x0, y0, x1, y1, r, k):
    def paint(d, fill, grow):
        d.rounded_rectangle([x0 * k - grow, y0 * k - grow, x1 * k + grow, y1 * k + grow], r * k + grow, fill=fill)
    return paint


def _dome(x0, y0, x1, y1, k):
    """The lid: a rounded top, flat bottom."""
    def paint(d, fill, grow):
        r = 52 * k + grow
        d.rounded_rectangle([x0 * k - grow, y0 * k - grow, x1 * k + grow, y1 * k + grow + r], r, fill=fill)
        d.rectangle([0, y1 * k + grow, 256 * k, 256 * k], fill=0)
    return paint


def _chest_lid(k: int) -> Image.Image:
    img = _chest_part(k, _dome(34, 52, 222, 126, k), CHEST_WOOD, CHEST_WOOD_DARK, (52, 126), 0.22)
    d = ImageDraw.Draw(img)
    for y in (78, 100):  # plank lines
        d.line([38 * k, y * k, 218 * k, y * k], fill=(96, 26, 52, 255), width=3 * k)
    for x in (58, 178):  # gold straps over the lid
        img.alpha_composite(_chest_part(k, _rrect(x, 54, x + 20, 126, 5, k), CHEST_GOLD_HI, CHEST_GOLD_DARK, (54, 126)))
    img.alpha_composite(_chest_part(k, _rrect(30, 114, 226, 134, 8, k), CHEST_GOLD_HI, CHEST_GOLD_DARK, (114, 134)))
    return img


def _chest_body(k: int, open_top: bool) -> Image.Image:
    img = _chest_part(k, _rrect(38, 130, 218, 214, 16, k), CHEST_WOOD, CHEST_WOOD_DARK, (130, 214))
    d = ImageDraw.Draw(img)
    for y in (158, 186):
        d.line([42 * k, y * k, 214 * k, y * k], fill=(96, 26, 52, 255), width=3 * k)
    for x in (58, 178):
        img.alpha_composite(_chest_part(k, _rrect(x, 132, x + 20, 214, 5, k), CHEST_GOLD_HI, CHEST_GOLD_DARK, (132, 214)))
    img.alpha_composite(_chest_part(k, _rrect(36, 204, 220, 218, 7, k), CHEST_GOLD, CHEST_GOLD_DARK, (204, 218)))
    if open_top:  # the mouth: dark inside, gold light and treasure heaped up
        def mouth(dr, fill, grow):
            dr.ellipse([40 * k - grow, 112 * k - grow, 216 * k + grow, 146 * k + grow], fill=fill)
        img.alpha_composite(_chest_part(k, mouth, (60, 14, 40), (255, 190, 60), (112, 146)))
        rng = np.random.default_rng(31)
        for _ in range(26):
            cx, cy = rng.uniform(62, 194), rng.uniform(128, 142)
            r = rng.uniform(7, 12)
            img.alpha_composite(_chest_part(k, lambda dr, fill, grow, cx=cx, cy=cy, r=r: dr.ellipse(
                [(cx - r) * k - grow * 0.5, (cy - r * 0.6) * k - grow * 0.5, (cx + r) * k + grow * 0.5, (cy + r * 0.6) * k + grow * 0.5], fill=fill),
                CHEST_GOLD_HI, CHEST_GOLD, (cy - r, cy + r)))
    img.alpha_composite(_chest_part(k, _rrect(34, 128, 222, 140, 6, k), CHEST_GOLD_HI, CHEST_GOLD_DARK, (128, 140)) if not open_top else Image.new("RGBA", img.size, (0, 0, 0, 0)))
    return img


def _chest_lock(k: int) -> Image.Image:
    img = _chest_part(k, _rrect(106, 116, 150, 162, 12, k), CHEST_GOLD_HI, CHEST_GOLD_DARK, (116, 162))

    def gem(d, fill, grow):
        d.ellipse([117 * k - grow * 0.6, 127 * k - grow * 0.6, 139 * k + grow * 0.6, 149 * k + grow * 0.6], fill=fill)
    img.alpha_composite(_chest_part(k, gem, (130, 250, 255), (20, 130, 190), (127, 149)))
    ImageDraw.Draw(img).ellipse([121 * k, 130 * k, 128 * k, 136 * k], fill=(255, 255, 255, 235))
    return img


def build_chest_art() -> None:
    """The treasure chest (in the dish and on the opening screen): a 512x512
    atlas of closed (0,0), open body (256,0), lid (0,256) and a 128 px closed
    chest for the dish (256,256)."""
    k = 4
    closed = _chest_body(k, False)
    closed.alpha_composite(_chest_lid(k))
    closed.alpha_composite(_chest_lock(k))
    base = _chest_body(k, True)
    lid = _chest_lid(k)
    small = lambda im, n: im.resize((n, n), Image.LANCZOS)
    atlas = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
    atlas.paste(small(closed, 256), (0, 0))
    atlas.paste(small(base, 256), (256, 0))
    atlas.paste(small(lid, 256), (0, 256))
    atlas.paste(small(closed, 128), (256, 256))
    # A four-point glint (384,256, 128 px): one textured quad instead of lines.
    y, x = (np.mgrid[0:128, 0:128] - 63.5) / 63.5
    star = np.clip(1.0 - (np.abs(x) * np.abs(y)) * 38.0 - np.hypot(x, y), 0, 1) ** 0.8
    atlas.paste(Image.fromarray(np.dstack([np.full((128, 128), 255), np.full((128, 128), 255), np.full((128, 128), 255), star * 255]).astype(np.uint8), "RGBA"), (384, 256))
    out = ROOT / "assets" / "processed" / "overhaul" / "chest.png"
    atlas.save(out, optimize=True)
    print(f"wrote {out.relative_to(ROOT)}")
    # Light rays (white, fading outwards): drawn turning behind the chest.
    y, x = (np.mgrid[0:256, 0:256] - 127.5) / 127.5
    r, a = np.hypot(x, y), np.arctan2(y, x)
    n = 14
    k = np.floor((a / (2 * np.pi) % 1.0) * n)
    frac = (a / (2 * np.pi) * n) % 1.0
    half = np.where(k % 2 == 0, 0.3, 0.18)
    edge = np.clip((half - np.abs(frac - 0.5)) * r * 30.0 + 0.5, 0, 1)
    alpha = edge * np.clip(1.0 - r, 0, 1) ** 0.8
    rays = np.dstack([np.full_like(alpha, 1.0)] * 3 + [alpha])
    _save_rgba(rays, ROOT / "assets" / "processed" / "overhaul" / "chest_rays.png")


def build_chest_sfx() -> None:
    """The chest opening: a heavy landing, a rattle that winds up, the lid
    blasting open, and one chime per reward. Own RNG (--chest)."""
    rng = np.random.default_rng(2222)

    def hiss(dur: float) -> np.ndarray:
        return np.diff(rng.uniform(-1, 1, int(RATE * dur)), prepend=0.0)

    write("chest_land", mix(body(150, 45, 0.3, 1.0), env(hiss(0.12), decay_pow=2.5) * 0.3,
                            env(osc(500, 250, 0.08, "tri"), decay_pow=2.0) * 0.25), 0.85)
    # Rattle: wooden knocks that speed up, under a rising tone.
    dur = 0.95
    rattle = np.zeros(int(RATE * dur))
    t, gap = 0.0, 0.13
    while t < dur - 0.03:
        i = int(t * RATE)
        knock = mix(env(osc(rng.uniform(260, 340), 150, 0.04, "tri"), attack=0.001, decay_pow=2.0), env(hiss(0.02), decay_pow=2.0) * 0.5)
        rattle[i: i + knock.size] += knock[: rattle.size - i] * (0.4 + 0.6 * t / dur)
        t += gap
        gap = max(0.038, gap * 0.82)
    rise = env(osc(180, 900, dur, "saw"), attack=0.5, decay_pow=0.25) * 0.16
    write("chest_rattle", mix(rattle, rise), 0.7)
    boom = sample("joth_chunky_explosion/chunky_explosion.wav", 0.4, pitch=1.2, fade=0.25) * 0.45
    fanfare = mix(*[env(osc(f, f, 0.75, "tri"), attack=0.008, decay_pow=1.6) * 0.3 for f in (523, 659, 784, 1047)])
    sparkle = seq(*[env(osc(f, f, 0.045, "sine"), decay_pow=1.0) for f in (1568, 2093, 2637, 3136, 2637, 3520)])
    write("chest_burst", mix(boom, fanfare, np.concatenate([np.zeros(int(0.1 * RATE)), sparkle * 0.35]), body(120, 50, 0.3, 0.8)), 0.9)
    ding = mix(env(osc(880, 880, 0.3, "sine"), attack=0.003, decay_pow=2.0), env(osc(1320, 1320, 0.3, "tri"), attack=0.003, decay_pow=2.4) * 0.5,
               env(osc(2640, 2640, 0.12, "sine"), decay_pow=2.0) * 0.2)
    write("chest_card", ding, 0.6)


# ------------------------------------------------------------------ pickups

def build_pickup_art() -> None:
    """The rare pickups in the chest's chunky style: a 384x128 atlas of
    heal (a heart), bomb and vacuum (a magnet)."""
    k = 4
    atlas = Image.new("RGBA", (128 * 3, 128), (0, 0, 0, 0))

    def poly(pts):
        def paint(d, fill, grow):
            q = [(x * k, y * k) for x, y in pts]
            d.polygon(q, fill=fill)
            if grow:
                d.line(q + q[:2], fill=fill, width=int(grow * 2), joint="curve")
        return paint

    def disc(cx, cy, r):
        def paint(d, fill, grow):
            d.ellipse([(cx - r) * k - grow, (cy - r) * k - grow, (cx + r) * k + grow, (cy + r) * k + grow], fill=fill)
        return paint

    def heart(d, fill, grow):
        a = np.linspace(0, 2 * np.pi, 160)
        x = 16 * np.sin(a) ** 3
        y = 13 * np.cos(a) - 5 * np.cos(2 * a) - 2 * np.cos(3 * a) - np.cos(4 * a)
        poly([(128 + float(px) * 6.4, 122 - float(py) * 6.4) for px, py in zip(x, y)])(d, fill, grow)

    heal = _chest_part(k, heart, (255, 130, 150), (214, 36, 84), (46, 232))
    for box in ((112, 90, 144, 180), (83, 119, 173, 151)):  # the white cross
        heal.alpha_composite(_chest_part(k, _rrect(*box, 8, k), (255, 255, 255), (228, 226, 240), (box[1], box[3])))
    ImageDraw.Draw(heal).ellipse([52 * k, 74 * k, 92 * k, 96 * k], fill=(255, 255, 255, 170))

    bomb = Image.new("RGBA", (256 * k, 256 * k), (0, 0, 0, 0))
    fuse = [(166, 74), (180, 46), (200, 40), (212, 52)]
    bd = ImageDraw.Draw(bomb)
    for w, col in ((22, CHEST_INK), (10, (230, 196, 140, 255))):
        bd.line([(x * k, y * k) for x, y in fuse], fill=col, width=w * k, joint="curve")
    bomb.alpha_composite(_chest_part(k, disc(118, 146, 82), (112, 120, 196), (36, 32, 82), (64, 228)))
    bomb.alpha_composite(_chest_part(k, poly([(128, 58), (170, 58), (190, 92), (150, 112)]), CHEST_GOLD_HI, CHEST_GOLD_DARK, (58, 112)))
    bd = ImageDraw.Draw(bomb)
    bd.ellipse([62 * k, 96 * k, 108 * k, 128 * k], fill=(255, 255, 255, 190))
    bd.ellipse([62 * k, 140 * k, 76 * k, 156 * k], fill=(255, 255, 255, 120))
    for r, col in ((30, (255, 120, 40, 255)), (17, (255, 236, 130, 255))):  # the spark
        pts = []
        for i in range(16):
            rr = r if i % 2 == 0 else r * 0.45
            pts.append(((214 + rr * np.cos(i * np.pi / 8)) * k, (52 + rr * np.sin(i * np.pi / 8)) * k))
        bd.polygon(pts, fill=col)

    def horseshoe(d, fill, grow):
        outer, inner = 92, 40
        cx, cy = 128, 134
        a = np.linspace(0, np.pi, 40)
        pts = [(cx - outer, 40)] + [(cx - outer * np.cos(t), cy + outer * np.sin(t)) for t in a] + [(cx + outer, 40), (cx + inner, 40)]
        pts += [(cx + inner * np.cos(t), cy + inner * np.sin(t)) for t in a] + [(cx - inner, 40)]
        poly([(float(x), float(y)) for x, y in pts])(d, fill, grow)

    magnet = _chest_part(k, horseshoe, (255, 110, 110), (196, 30, 66), (40, 226))
    for x0 in (36, 168):
        magnet.alpha_composite(_chest_part(k, _rrect(x0, 32, x0 + 52, 82, 6, k), (250, 250, 255), (160, 170, 206), (32, 82)))
    ImageDraw.Draw(magnet).line([(52 * k, 96 * k), (52 * k, 150 * k)], fill=(255, 255, 255, 140), width=12 * k)

    for i, img in enumerate((heal, bomb, magnet)):
        atlas.paste(img.resize((128, 128), Image.LANCZOS), (128 * i, 0))
    out = ROOT / "assets" / "processed" / "overhaul" / "pickups.png"
    atlas.save(out, optimize=True)
    print(f"wrote {out.relative_to(ROOT)}")


# ------------------------------------------------- round 3: weapon, gem, scenery

def _down(img: Image.Image, w: int, h: int) -> Image.Image:
    return img.resize((w, h), Image.LANCZOS)


def build_antibody_art() -> None:
    """The orbiting antibody: a chunky Y (two arms, one stem), white with an ink
    outline so the weapon colour tints it. 128 px, opening upwards."""
    k = 4
    n = 128 * k
    img = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    arms = [((64, 74), (64, 112)), ((64, 74), (30, 26)), ((64, 74), (98, 26))]

    def stroke(width, col, shift=(0, 0)):
        for (a, b) in arms:
            p0 = ((a[0] + shift[0]) * k, (a[1] + shift[1]) * k)
            p1 = ((b[0] + shift[0]) * k, (b[1] + shift[1]) * k)
            d.line([p0, p1], fill=col, width=int(width * k))
            for q in (p0, p1):
                r = width * k / 2
                d.ellipse([q[0] - r, q[1] - r, q[0] + r, q[1] + r], fill=col)
    stroke(30, (14, 10, 34, 255))
    stroke(20, (196, 196, 214, 255))
    stroke(11, (255, 255, 255, 255), (-2.5, -2.0))
    for tip in ((30, 26), (98, 26)):  # the binding tips
        d.ellipse([(tip[0] - 8) * k, (tip[1] - 8) * k, (tip[0] + 8) * k, (tip[1] + 8) * k], fill=(255, 255, 255, 255))
    out = ROOT / "assets" / "processed" / "overhaul" / "antibody.png"
    _down(img, 128, 128).save(out, optimize=True)
    print(f"wrote {out.relative_to(ROOT)}")


def build_gem_art() -> None:
    """XP gems: a faceted crystal inside a soft halo (drawn additive)."""
    n = 64
    y, x = (np.mgrid[0:n * 4, 0:n * 4] - (n * 2 - 0.5)) / (n * 2)
    r = np.hypot(x, y)
    halo = np.clip(1.0 - r, 0, 1) ** 2.2 * 0.6
    body = np.clip((0.56 - (np.abs(x) * 1.25 + np.abs(y))) * 60.0, 0, 1)
    facet = np.where(x < 0, np.where(y < 0, 1.0, 0.66), np.where(y < 0, 0.82, 0.5))
    core = np.clip((0.2 - (np.abs(x + 0.04) * 1.25 + np.abs(y + 0.08))) * 60.0, 0, 1)
    v = np.where(core > 0.5, 1.0, facet)
    alpha = np.maximum(halo, body)
    v = np.where(body > 0.5, v, 1.0)
    arr = np.dstack([v, v, v, alpha])
    out = ROOT / "assets" / "processed" / "overhaul" / "gem.png"
    Image.fromarray((np.clip(arr, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").resize((n, n), Image.LANCZOS).save(out, optimize=True)
    print(f"wrote {out.relative_to(ROOT)}")


def build_organ_props() -> None:
    """Drifting scenery for each organ floor: a 4x2 atlas of 128 px shapes,
    white-ish with their own shading (tinted and faded in the game):
    0 wound fibres, 1 red cell, 2 air sacs, 3 villi, 4 neuron, 5 mucus,
    6 platelet, 7 bubble."""
    k = 4
    cell = 128
    atlas = Image.new("RGBA", (cell * 4, cell * 2), (0, 0, 0, 0))
    rng = np.random.default_rng(77)

    def part():
        img = Image.new("RGBA", (cell * k, cell * k), (0, 0, 0, 0))
        return img, ImageDraw.Draw(img)

    def ell(d, cx, cy, rx, ry, v, a=255, width=0):
        box = [(cx - rx) * k, (cy - ry) * k, (cx + rx) * k, (cy + ry) * k]
        if width:
            d.ellipse(box, outline=(v, v, v, a), width=width * k)
        else:
            d.ellipse(box, fill=(v, v, v, a))

    def line(d, pts, v, w, a=255):
        d.line([(px * k, py * k) for px, py in pts], fill=(v, v, v, a), width=int(w * k), joint="curve")
        for px, py in (pts[0], pts[-1]):
            ell(d, px, py, w / 2, w / 2, v, a)

    parts = []
    img, d = part()  # 0 fibrin threads
    for _ in range(7):
        pts = [(rng.uniform(8, 120), rng.uniform(8, 120))]
        ang = rng.uniform(0, 6.28)
        for _s in range(6):
            ang += rng.uniform(-0.7, 0.7)
            px, py = pts[-1]
            pts.append((min(max(px + np.cos(ang) * 15, 6), 122), min(max(py + np.sin(ang) * 15, 6), 122)))
        line(d, pts, 235, rng.uniform(2.5, 4.5))
    parts.append(img)
    img, d = part()  # 1 red cell
    ell(d, 64, 64, 56, 42, 230)
    ell(d, 64, 64, 28, 19, 140)
    ell(d, 50, 46, 14, 6, 255, 190)
    parts.append(img)
    img, d = part()  # 2 alveoli
    for cx, cy, r in ((44, 50, 30), (86, 48, 27), (64, 86, 32), (34, 90, 18), (98, 84, 19)):
        ell(d, cx, cy, r, r, 190, 200)
        ell(d, cx, cy, r, r, 255, 255, 4)
        ell(d, cx - r * 0.35, cy - r * 0.4, r * 0.2, r * 0.14, 255, 200)
    parts.append(img)
    img, d = part()  # 3 villi: soft curled fingers growing from a mound
    def finger(x0, y0, x1, y1, bend, r0, r1, v):
        for i in range(25):
            u = i / 24.0
            cx = x0 + (x1 - x0) * u + bend * np.sin(u * np.pi)
            cy = y0 + (y1 - y0) * u
            ell(d, cx, cy, r0 + (r1 - r0) * u, r0 + (r1 - r0) * u, v)
    ell(d, 64, 118, 56, 12, 170)
    for args in ((30, 114, 14, 58, -9, 13, 7), (50, 116, 44, 24, 10, 14, 8), (78, 116, 88, 30, -11, 14, 8), (98, 114, 114, 62, 8, 13, 7)):
        finger(*args, 195)
        finger(args[0] - 3, args[1] - 6, args[2] - 2, args[3] + 3, args[4], 4, 2, 255)  # a wet highlight
    for cx, cy, r in ((64, 76, 6), (22, 36, 4), (108, 40, 5)):
        ell(d, cx, cy, r, r, 230, 200)
    parts.append(img)
    img, d = part()  # 4 neuron
    for a0 in np.linspace(0, 6.28, 6, endpoint=False):
        a = a0 + rng.uniform(-0.3, 0.3)
        mid = (64 + np.cos(a) * 34, 64 + np.sin(a) * 34)
        end = (64 + np.cos(a + 0.25) * 58, 64 + np.sin(a + 0.25) * 58)
        line(d, [(64, 64), mid, end], 225, 5)
        line(d, [mid, (64 + np.cos(a - 0.3) * 52, 64 + np.sin(a - 0.3) * 52)], 225, 3)
    ell(d, 64, 64, 19, 19, 255)
    ell(d, 64, 64, 8, 8, 150)
    parts.append(img)
    img, d = part()  # 5 mucus
    for cx, cy, r in ((52, 62, 34), (82, 70, 28), (64, 44, 22), (38, 82, 18)):
        ell(d, cx, cy, r, r, 210, 150)
    ell(d, 44, 46, 9, 6, 255, 210)
    parts.append(img)
    img, d = part()  # 6 platelet
    pts = []
    for i in range(16):
        r = 46 if i % 2 == 0 else 27
        a = i / 16 * 6.283
        pts.append(((64 + np.cos(a) * r) * k, (64 + np.sin(a) * r) * k))
    d.polygon(pts, fill=(215, 215, 215, 255))
    ell(d, 64, 64, 16, 16, 255)
    parts.append(img)
    img, d = part()  # 7 bubble
    ell(d, 64, 64, 52, 52, 255, 255, 4)
    ell(d, 46, 44, 12, 8, 255, 220)
    parts.append(img)
    for i, p_img in enumerate(parts):
        atlas.paste(_down(p_img, cell, cell), ((i % 4) * cell, (i // 4) * cell))
    out = ROOT / "assets" / "processed" / "overhaul" / "props.png"
    atlas.save(out, optimize=True)
    print(f"wrote {out.relative_to(ROOT)}")


def build_evolution_sfx() -> None:
    """Phase S3-S5 (overhaul): each evolved weapon gets its own sound, so an
    evolution is heard as well as seen. Own RNG, so the other sounds never
    change when these are rebuilt (python3 tools/build_assets.py --evo-sfx)."""
    rng = np.random.default_rng(4747)

    def hiss(dur: float, bright: float = 0.6) -> np.ndarray:
        """Sizzle: white noise with random crackle spikes, high-passed."""
        n = rng.uniform(-1, 1, int(RATE * dur))
        crackle = (rng.uniform(0, 1, n.size) > 0.985) * rng.uniform(-1, 1, n.size) * 3.0
        x = n * bright + crackle
        return np.diff(x, prepend=0.0)  # first difference = a cheap high-pass

    # Fever Spike, pulse 1: a deep heat whump (the explosion recording an
    # octave down + a sub drop) that dies into a crackling sizzle.
    boom = sample("joth_chunky_explosion/chunky_explosion.wav", 0.55, pitch=0.62, fade=0.3)
    fever = mix(boom * 0.8, body(110, 34, 0.5, 1.0), np.concatenate([np.zeros(int(0.04 * RATE)), env(hiss(0.7), attack=0.05, decay_pow=1.6) * 0.35]))
    write("fever", fever, 0.9)
    # Pulse 2: higher and sharper, a white-hot crack with a brighter sizzle.
    crack = sample("joth_chunky_explosion/chunky_explosion.wav", 0.35, pitch=1.05, fade=0.2)
    fever2 = mix(crack * 0.75, body(220, 70, 0.3, 0.8), env(osc(1800, 600, 0.12, "tri"), decay_pow=1.4) * 0.25,
                 env(hiss(0.55, 0.9), attack=0.01, decay_pow=1.8) * 0.4)
    write("fever2", fever2, 0.85)

    # Neural Storm: an electric crackle (a burst of sharp clicks, each a
    # tiny high-passed noise snap) over a falling zap and a short low thud.
    dur = 0.38
    clicks = np.zeros(int(RATE * dur))
    t = 0.0
    while t < dur - 0.02:
        i = int(t * RATE)
        snap = env(rng.uniform(-1, 1, int(0.006 * RATE)), attack=0.0005, decay_pow=2.0) * rng.uniform(0.4, 1.0)
        clicks[i: i + snap.size] += snap[: clicks.size - i]
        t += rng.uniform(0.008, 0.03) * (1.0 + 2.0 * t / dur)  # dense, then thinning out
    clicks = np.diff(clicks, prepend=0.0) * (1.0 - np.linspace(0, 1, clicks.size)) ** 1.5
    zap = env(osc(2600, 500, 0.22, "saw"), attack=0.002, decay_pow=1.8) * 0.3
    hum = env(osc(120, 120, 0.3, "square"), attack=0.003, decay_pow=2.5) * 0.12  # a mains-like buzz under it
    write("neural", mix(clicks * 0.9, zap, hum, body(140, 60, 0.12, 0.6)), 0.8)

    # Cytotoxic Storm volley: the plain shot's chirp an octave down with a
    # punchy recorded hit and a low push, so a volley sounds heavy.
    storm = mix(env(osc(900, 260, 0.1, "square"), decay_pow=1.4) * 0.35,
                sample("qubodup_punch/punch01.wav", 0.14, pitch=1.4) * 0.6, body(150, 60, 0.12, 0.7))
    write("storm", storm, 0.6)
    # Immune Wall: a soft rubbery bonk when an antibody hits, with a small
    # rising sparkle (the heal) on top.
    bonk = mix(env(osc(240, 110, 0.12, "sine"), attack=0.002, decay_pow=2.4),
               sample("ezduzziteh_squish/squish_03.wav", 0.1, pitch=1.6) * 0.25)
    sparkle = env(osc(1300, 2100, 0.09, "sine"), attack=0.01, decay_pow=1.6) * 0.18
    write("wall", mix(bonk, np.concatenate([np.zeros(int(0.03 * RATE)), sparkle])), 0.6)


def build_gulp_sfx() -> None:
    """The swallow (balance.devour): a wet, rounded "blup" with a squish.
    Own function so nothing else changes (python3 tools/build_assets.py --gulp)."""
    blup = mix(env(osc(520, 150, 0.11, "sine"), attack=0.004, decay_pow=1.6),
               np.concatenate([np.zeros(int(0.02 * RATE)), env(osc(230, 430, 0.07, "sine"), attack=0.004, decay_pow=2.0) * 0.7]),
               sample("ezduzziteh_squish/squish_03.wav", 0.09, pitch=1.2) * 0.3)
    write("gulp", blup, 0.75)


def build_item_art() -> None:
    """The items (data/items.json) in the chest's chunky style: a 512x512
    atlas of gumball (0,0), soda can (256,0), coin heads (0,256) and coin
    tails (256,256). Own function so nothing else changes (--items)."""
    k = 4
    size = 256 * k

    def disc(cx, cy, r, ry=None):
        ry = r if ry is None else ry

        def paint(d, fill, grow):
            d.ellipse([(cx - r) * k - grow, (cy - ry) * k - grow, (cx + r) * k + grow, (cy + ry) * k + grow], fill=fill)
        return paint

    def poly(pts):
        def paint(d, fill, grow):
            q = [(x * k, y * k) for x, y in pts]
            d.polygon(q, fill=fill)
            if grow:
                d.line(q + [q[0], q[1]], fill=fill, width=int(grow * 2), joint="curve")
        return paint

    def soft(alpha_fn, rgb):  # a smooth shade over the whole cell
        y, x = np.mgrid[0:size, 0:size] / k
        a = np.clip(alpha_fn(x, y), 0, 1) * 255
        return Image.fromarray(np.dstack([np.full_like(a, c) for c in rgb] + [a]).astype(np.uint8), "RGBA")

    def inside(img, shape, extra):  # `extra` painted only where `shape` is
        m = Image.new("L", (size, size), 0)
        shape(ImageDraw.Draw(m), 255, 0)
        img.alpha_composite(Image.composite(extra, Image.new("RGBA", (size, size), (0, 0, 0, 0)), m))

    # Gumball: a big candy sphere, darker below, a ribbon of lighter candy, wet highlights.
    ball = disc(128, 128, 116)
    gum = _chest_part(k, ball, (255, 150, 214), (226, 44, 140), (12, 244))
    inside(gum, ball, soft(lambda x, y: (np.hypot(x - 104, y - 96) - 96) / 70.0 * 0.55, (128, 8, 92)))
    ribbon = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    ImageDraw.Draw(ribbon).arc([-40 * k, 70 * k, 236 * k, 330 * k], 232, 330, fill=(255, 196, 232, 120), width=26 * k)
    inside(gum, ball, ribbon)
    inside(gum, ball, soft(lambda x, y: (1.0 - np.hypot((x - 82) / 46.0, (y - 66) / 30.0)) * 2.2, (255, 255, 255)))
    d = ImageDraw.Draw(gum)
    d.ellipse([136 * k, 38 * k, 154 * k, 52 * k], fill=(255, 255, 255, 220))
    inside(gum, ball, soft(lambda x, y: np.clip(1.0 - np.abs(np.hypot(x - 128, y - 128) - 104) / 7.0, 0, 1) * np.clip((x + y - 330) / 60.0, 0, 1) * 0.7, (255, 170, 226)))

    # Soda can: blue, silver rims, a white fizz star, foam bursting out of the top.
    can = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    foam = [(94, 42, 22), (166, 40, 24), (128, 28, 26), (70, 62, 15), (188, 62, 16), (128, 52, 34)]
    for cx, cy, r in foam:
        can.alpha_composite(_chest_part(k, disc(cx, cy, r), (255, 255, 255), (206, 236, 255), (cy - r, cy + r)))
    can.alpha_composite(_chest_part(k, poly([(82, 62), (174, 62), (186, 80), (70, 80)]), (244, 250, 255), (150, 172, 200), (62, 80)))
    body = _rrect(66, 78, 190, 230, 16, k)
    can.alpha_composite(_chest_part(k, body, (62, 176, 255), (22, 84, 206), (78, 230)))
    inside(can, body, soft(lambda x, y: (x - 150) / 60.0 * 0.5, (6, 24, 96)))
    band = _rrect(60, 126, 196, 186, 0, k)
    stripe = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    ImageDraw.Draw(stripe).polygon([(60 * k, 150 * k), (196 * k, 122 * k), (196 * k, 172 * k), (60 * k, 200 * k)], fill=(255, 86, 96, 255))
    inside(can, body, stripe)
    star = []
    for i in range(16):
        a = 2 * np.pi * i / 16 - np.pi / 2
        r = 42 if i % 2 == 0 else 27
        star.append((128 + r * np.cos(a), 160 + r * np.sin(a)))
    can.alpha_composite(_chest_part(k, poly(star), (255, 255, 255), (255, 236, 150), (118, 202)))
    for cx, cy, r in [(118, 166, 11), (138, 152, 8), (140, 172, 5)]:  # its bubbles
        ImageDraw.Draw(can).ellipse([(cx - r) * k, (cy - r) * k, (cx + r) * k, (cy + r) * k], fill=(44, 140, 240, 255))
        ImageDraw.Draw(can).ellipse([(cx - r * 0.5) * k, (cy - r * 0.6) * k, cx * k, (cy - r * 0.1) * k], fill=(255, 255, 255, 255))
    shine = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    ImageDraw.Draw(shine).rounded_rectangle([78 * k, 90 * k, 90 * k, 218 * k], 6 * k, fill=(255, 255, 255, 130))
    inside(can, body, shine)
    can.alpha_composite(_chest_part(k, _rrect(72, 224, 184, 240, 7, k), (236, 244, 255), (136, 158, 190), (224, 240)))

    # The coin: a ridged gold rim, your cell on heads, a scowling germ on tails.
    def coin(rim, face_col):
        c = _chest_part(k, disc(128, 128, 114), CHEST_GOLD_HI, rim, (14, 242))
        dr = ImageDraw.Draw(c)
        for i in range(48):
            a = 2 * np.pi * i / 48
            dr.line([((128 + 100 * np.cos(a)) * k, (128 + 100 * np.sin(a)) * k), ((128 + 112 * np.cos(a)) * k, (128 + 112 * np.sin(a)) * k)], fill=(170, 100, 24, 255), width=2 * k)
        inner = disc(128, 128, 90)
        m = Image.new("L", (size, size), 0)
        inner(ImageDraw.Draw(m), 255, 4 * k)
        c.paste(Image.new("RGBA", (size, size), (150, 84, 18, 255)), (0, 0), m)
        m2 = Image.new("L", (size, size), 0)
        inner(ImageDraw.Draw(m2), 255, 0)
        c.paste(Image.new("RGBA", (size, size), face_col + (255,)), (0, 0), m2)
        inside(c, inner, soft(lambda x, y: (1.0 - np.hypot(x - 100, y - 88) / 120.0) * 0.7, (255, 246, 190)))
        return c

    gold_ink = (120, 60, 14, 255)
    heads = coin(CHEST_GOLD_DARK, (255, 204, 70))
    heads.alpha_composite(_chest_part(k, disc(128, 132, 58), (255, 250, 214), (255, 214, 96), (74, 190)))
    for x in (106, 150):
        ImageDraw.Draw(heads).ellipse([(x - 9) * k, 124 * k, (x + 9) * k, 150 * k], fill=gold_ink)
        ImageDraw.Draw(heads).ellipse([(x - 5) * k, 127 * k, (x + 2) * k, 135 * k], fill=(255, 255, 255, 255))
    ImageDraw.Draw(heads).arc([110 * k, 136 * k, 146 * k, 172 * k], 20, 160, fill=gold_ink, width=6 * k)
    # the bandana, with its knot
    heads.alpha_composite(_chest_part(k, poly([(180, 100), (212, 84), (206, 108), (216, 126), (184, 116)]), (236, 92, 60), (170, 44, 40), (84, 126)))
    heads.alpha_composite(_chest_part(k, poly([(72, 104), (84, 88), (128, 80), (172, 88), (184, 104), (184, 118), (128, 108), (72, 118)]), (255, 116, 74), (198, 52, 44), (80, 118)))
    tails = coin((186, 92, 40), (240, 160, 60))
    spikes = []
    for i in range(20):
        a = 2 * np.pi * i / 20
        r = 72 if i % 2 == 0 else 52
        spikes.append((128 + r * np.cos(a), 130 + r * np.sin(a)))
    tails.alpha_composite(_chest_part(k, poly(spikes), (190, 66, 60), (108, 24, 48), (58, 202)))
    td = ImageDraw.Draw(tails)
    for sx in (-1, 1):
        cx = 128 + sx * 23
        td.ellipse([(cx - 14) * k, 112 * k, (cx + 14) * k, 142 * k], fill=(255, 244, 190, 255))
        td.ellipse([(cx - sx * 4 - 6) * k, 122 * k, (cx - sx * 4 + 6) * k, 137 * k], fill=(50, 10, 26, 255))
        td.polygon([((cx - sx * 20) * k, 122 * k), ((cx + sx * 20) * k, 102 * k), ((cx + sx * 20) * k, 112 * k), ((cx - sx * 16) * k, 130 * k)], fill=(50, 10, 26, 255))
    td.rounded_rectangle([100 * k, 154 * k, 156 * k, 172 * k], 6 * k, fill=(50, 10, 26, 255))
    for i in range(4):  # teeth
        td.polygon([((103 + i * 13) * k, 155 * k), ((114 + i * 13) * k, 155 * k), ((108.5 + i * 13) * k, 166 * k)], fill=(255, 250, 230, 255))

    atlas = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
    for img, at in ((gum, (0, 0)), (can, (256, 0)), (heads, (0, 256)), (tails, (256, 256))):
        atlas.paste(img.resize((256, 256), Image.LANCZOS), at)
    out = ROOT / "assets" / "processed" / "overhaul" / "items.png"
    atlas.save(out, optimize=True)
    print(f"wrote {out.relative_to(ROOT)}")


def build_item_sfx() -> None:
    """The items' sounds: gum (a sticky smack), gum_pop (the bubble bursting),
    kick (a rubbery boing), fizz (the can letting go), clank (it hits a wall),
    coin_flip, and gold (germs turning to metal). Own RNG (--items)."""
    rng = np.random.default_rng(61)
    n = lambda dur: int(dur * RATE)

    def hiss(dur: float, smooth: int = 1) -> np.ndarray:
        x = rng.uniform(-1, 1, n(dur) + smooth)
        return np.convolve(x, np.ones(smooth) / smooth, "valid")[: n(dur)]

    def later(at: float, x: np.ndarray) -> np.ndarray:
        return np.concatenate([np.zeros(n(at)), x])

    write("gum", mix(env(osc(300, 620, 0.06, "sine"), attack=0.003, decay_pow=1.8), sample("ezduzziteh_squish/squish_03.wav", 0.07, pitch=1.7) * 0.35), 0.5)
    snap = np.diff(hiss(0.05), prepend=0.0)
    write("gum_pop", mix(env(snap, attack=0.0005, decay_pow=3.0) * 0.8, body(220, 60, 0.28, 0.9), later(0.02, env(osc(900, 180, 0.2, "sine"), decay_pow=1.6) * 0.4),
                         later(0.04, sample("ezduzziteh_squish/squish_03.wav", 0.16, pitch=0.8) * 0.5)), 0.9)
    write("kick", mix(body(190, 70, 0.16, 0.9), env(osc(180, 420, 0.18, "sine") , attack=0.005, decay_pow=1.4) * 0.6, sample("qubodup_punch/punch01.wav", 0.1, pitch=1.2) * 0.4), 0.8)
    h = hiss(1.1)
    fizz = np.diff(h, prepend=0.0) * np.linspace(1.0, 0.1, h.size) ** 1.3
    crack = env(np.diff(hiss(0.03), prepend=0.0), attack=0.0005, decay_pow=2.0)
    write("fizz", mix(crack * 1.0, later(0.02, env(fizz, attack=0.02, decay_pow=0.7) * 0.8), body(120, 60, 0.2, 0.5)), 0.75)
    clank = sum(env(osc(f, f * 0.98, 0.2, "sine"), attack=0.001, decay_pow=3.0) * a for f, a in ((880, 0.5), (1430, 0.35), (2210, 0.25), (3170, 0.15)))
    write("clank", mix(clank, body(160, 70, 0.1, 0.7)), 0.7)
    ring = sum(env(osc(f, f, 0.5, "sine"), attack=0.001, decay_pow=2.2) * a for f, a in ((2093, 0.5), (3136, 0.35), (5274, 0.2)))
    write("coin_flip", mix(ring, *[later(0.09 * i, env(osc(2600, 2700, 0.03, "sine"), decay_pow=2.0) * 0.22 * (1 - i / 14)) for i in range(1, 12)]), 0.55)
    gold = mix(*[later(0.055 * i, sum(env(osc(f * m, f * m, 0.4, "sine"), attack=0.002, decay_pow=2.0) * a for m, a in ((1, 0.5), (2.76, 0.2)))) for i, f in enumerate((784, 988, 1175, 1568, 1976))])
    write("gold", gold, 0.7)


if __name__ == "__main__":
    import sys
    if "--items" in sys.argv:
        build_item_art()
        build_item_sfx()
        raise SystemExit(0)
    if "--gulp" in sys.argv:
        build_gulp_sfx()
        raise SystemExit(0)
    if "--evo-sfx" in sys.argv:  # only the evolved-weapon sounds (fast)
        build_evolution_sfx()
        raise SystemExit(0)
    if "--pickups" in sys.argv:
        build_pickup_art()
        raise SystemExit(0)
    if "--chest" in sys.argv:  # only the chest art and sounds (fast)
        build_chest_art()
        build_chest_sfx()
        raise SystemExit(0)
    if "--germs" in sys.argv:  # only the germ atlas (fast)
        build_overhaul_germs()
        raise SystemExit(0)
    if "--overhaul" in sys.argv:  # only the overhaul art (fast)
        build_overhaul_art()
        raise SystemExit(0)
    build_sfx()
    build_background()
    build_overhaul_art()
    build_evolution_sfx()
    build_gulp_sfx()
    build_chest_sfx()
    build_item_art()
    build_item_sfx()
