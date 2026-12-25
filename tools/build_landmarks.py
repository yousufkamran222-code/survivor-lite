#!/usr/bin/env python3
"""Paints the campaign's floor landmarks: assets/processed/overhaul/land_<organ>.png.

One 1024x512 sheet per organ, 4x2 cells of 256 px, drawn under the germs by
WorldView._draw_landmarks (one draw call, fixed to the ground):
  cells 0-5 big landmarks, 6 a scatter of small bits, 7 a soft round shade.
Everything is lit from the top left through a height map, and kept darker and
flatter than the germs (no eyes, no black outline) so it reads as ground.
Run: python3 tools/build_landmarks.py [organ ...]   (needs numpy + Pillow)
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parent.parent / "assets" / "processed" / "overhaul"
C = 256          # cell
K = 3            # supersampling
N = C * K
YY, XX = np.mgrid[0:N, 0:N].astype(np.float32) / K
_F = np.fft.rfftfreq(N)[None, :] ** 2 + np.fft.fftfreq(N)[:, None] ** 2


def blur(m, s):
    """Gaussian blur, s in cell pixels."""
    return np.fft.irfft2(np.fft.rfft2(m) * np.exp(-2 * (np.pi * s * K) ** 2 * _F), s=m.shape).astype(np.float32)


def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def draw(fn):
    im = Image.new("L", (N, N), 0)
    fn(ImageDraw.Draw(im))
    return np.asarray(im, np.float32) / 255.0


def poly(pts):
    return draw(lambda d: d.polygon([(float(x) * K, float(y) * K) for x, y in pts], fill=255))


def blob(cx, cy, r, rng, rough=0.12, sy=1.0, rot=0.0, waves=(2, 7)):
    a = np.linspace(0, 2 * np.pi, 160, endpoint=False)
    rr = np.ones_like(a)
    for k in range(*waves):
        rr += rough / k * 2 * rng.normal() * np.sin(k * a + rng.uniform(0, 7))
    x, y = np.cos(a) * r * rr, np.sin(a) * r * rr * sy
    return poly(zip(cx + x * np.cos(rot) - y * np.sin(rot), cy + x * np.sin(rot) + y * np.cos(rot)))


def disc(cx, cy, r, soft=0.8):
    return 1 - ss(r - soft, r + soft, np.hypot(XX - cx, YY - cy))


def tube(pts, w0, w1=None):
    """A round-ended stroke through pts, tapering from w0 to w1 (widths)."""
    w1 = w0 if w1 is None else w1
    pts = np.array(pts, float)
    seg = np.hypot(*np.diff(pts, axis=0).T)
    t = np.concatenate([[0], np.cumsum(seg)])
    u = np.linspace(0, t[-1], max(int(t[-1] / 1.2), 2))
    xs, ys = np.interp(u, t, pts[:, 0]), np.interp(u, t, pts[:, 1])
    ws = np.interp(u, [0, t[-1]], [w0, w1]) / 2

    def go(d):
        for x, y, w in zip(xs, ys, ws):
            d.ellipse([(x - w) * K, (y - w) * K, (x + w) * K, (y + w) * K], fill=255)
    return draw(go)


def curve(x0, y0, ang, length, rng, bend=0.5, steps=14):
    pts = [(x0, y0)]
    da = rng.normal(0, bend / steps * 2.2)
    for _ in range(steps):
        ang += da + rng.normal(0, bend / steps)
        x0 += np.cos(ang) * length / steps
        y0 += np.sin(ang) * length / steps
        pts.append((x0, y0))
    return pts, ang


class Cell:
    """Premultiplied RGBA canvas."""

    def __init__(self):
        self.rgb = np.zeros((N, N, 3), np.float32)
        self.a = np.zeros((N, N), np.float32)

    def over(self, col, a):
        a = np.clip(a, 0, 1)
        col = np.asarray(col, np.float32)
        self.rgb = self.rgb * (1 - a[..., None]) + col * a[..., None]
        self.a = self.a * (1 - a) + a

    def shade(self, col, a):
        """Colour only where something is painted already."""
        a = np.clip(a, 0, 1)
        self.rgb = self.rgb * (1 - a[..., None]) + np.asarray(col, np.float32) * (a * self.a)[..., None]

    def relief(self, mask, col, h=6.0, lift=1.0, light=(255, 225, 215), dark=(20, 4, 10), shadow=0.4, edge=0.55, alpha=1.0, spec=0.35):
        """A raised (lift > 0) or sunken (lift < 0) piece of tissue."""
        hm = (blur(mask, h) + blur(mask, h * 0.4) * 0.6) * mask
        gy, gx = np.gradient(blur(hm, 0.8))
        l = -(gx + gy) * K * h * 0.62 * lift          # + faces the light (top left)
        if shadow > 0:
            sh = np.roll(np.roll(blur(mask, h * 0.7), int(h * 0.5 * K), 0), int(h * 0.35 * K), 1)
            self.over(dark, sh * shadow * (1 - mask))
        self.over(col, mask * alpha)
        self.shade(dark, np.clip(-l, 0, 1) * mask * 0.75)
        self.shade(light, np.clip(l, 0, 1) * mask * spec)
        rim = mask * (1 - ss(0.5, 0.95, blur(mask, 1.6)))
        self.shade(dark, rim * edge)

    def fade(self, k):
        """Thins what is painted so far (ends that melt into the ground)."""
        self.rgb = self.rgb * k[..., None]
        self.a = self.a * k

    def glow(self, mask, col, s, k):
        self.over(col, blur(mask, s) * k * (1 - mask))

    def image(self):
        a = np.maximum(self.a, 1e-4)[..., None]
        out = np.dstack([np.clip(self.rgb / a, 0, 255), self.a * 255])
        im = Image.fromarray(out.astype(np.uint8), "RGBA")
        # premultiplied downscale, so edges keep their colour
        pm = np.asarray(im, np.float32).copy()
        pm[..., :3] *= pm[..., 3:] / 255
        ch = [np.asarray(Image.fromarray(pm[..., i], "F").resize((C, C), Image.BOX)) for i in range(4)]
        al = np.maximum(ch[3], 0.5)
        rgb = np.dstack([np.clip(ch[i] / al * 255, 0, 255) for i in range(3)])
        fade = np.clip(np.minimum.reduce([np.arange(C)[None, :] + 0 * np.arange(C)[:, None], np.arange(C)[:, None] + 0 * np.arange(C)[None, :],
                                          C - 1 - np.arange(C)[None, :] + 0 * np.arange(C)[:, None], C - 1 - np.arange(C)[:, None] + 0 * np.arange(C)[None, :]]) / 6.0, 0, 1)
        return Image.fromarray(np.dstack([rgb, ch[3] * fade]).astype(np.uint8), "RGBA")


def noise(rng, s):
    n = blur(rng.normal(size=(N, N)).astype(np.float32), s)
    return n / (np.abs(n).max() + 1e-6)


def hole(c, cx, cy, r, rng, lip, inner, deep, rough=0.08, sy=1.0, rings=3):
    """A round opening: swollen lip, then steps down into the dark."""
    st = rng.bit_generator.state
    m = blob(cx, cy, r * 1.32, rng, rough, sy)
    c.glow(m, lip, 9, 0.35)
    c.relief(m, lip, 8, 1.0)
    for i in range(rings):
        t = (i + 1) / rings
        rng.bit_generator.state = st
        m2 = blob(cx, cy, r * (1.02 - 0.24 * i), rng, rough * (1 + 0.4 * i), sy)
        col = np.array(inner) * (1 - t) + np.array(deep) * t
        c.relief(m2, col, 4, -1.0, shadow=0, edge=0.7, spec=0.25)
    c.shade(deep, blur(m2, 3) * m2 * 0.9)


def scatter(rng, n, fn, keep=0.0, r=104):
    pts = []
    for _ in range(400):
        if len(pts) >= n:
            break
        a, d = rng.uniform(0, 7), r * np.sqrt(rng.uniform(keep, 1))
        p = (128 + np.cos(a) * d, 128 + np.sin(a) * d)
        if all(np.hypot(p[0] - q[0], p[1] - q[1]) > 30 for q in pts):
            pts.append(p)
            fn(*p)


def gash(c, pts, half, rng, lip=(196, 70, 74), inner=(98, 12, 26), deep=(36, 0, 10)):
    pts = np.array(pts, float)
    d = np.gradient(pts, axis=0)
    nrm = np.stack([-d[:, 1], d[:, 0]], 1) / (np.hypot(*d.T)[:, None] + 1e-6)
    t = np.sin(np.linspace(0, np.pi, len(pts))) ** 0.7
    j1, j2 = rng.uniform(0.82, 1.18, len(pts)), rng.uniform(0.82, 1.18, len(pts))

    def m(h):
        return poly(np.concatenate([pts + nrm * (h * t * j1)[:, None], (pts - nrm * (h * t * j2)[:, None])[::-1]]))
    c.glow(m(half * 1.35), (214, 90, 90), 8, 0.5)
    c.relief(m(half * 1.35), lip, 6, 1.0)
    c.relief(m(half * 0.8), inner, 4, -1.0, shadow=0)
    c.over(deep, blur(m(half * 0.42), 0.8))


# ------------------------------------------------------------------ the Wound
def wound(i, c, rng):
    red, dark = (150, 26, 42), (70, 10, 22)
    if i == 0:  # a forked cut
        p, _ = curve(24, 150, -0.35, 214, rng, 0.35, 18)
        gash(c, p, 17, rng)
        q, _ = curve(p[8][0], p[8][1], 0.95, 92, rng, 0.3, 12)
        gash(c, q, 11, rng)
    elif i == 1:  # an old cut, stitched shut
        p, _ = curve(26, 112, 0.18, 208, rng, 0.35, 18)
        c.relief(tube(p, 34), (150, 78, 78), 9, 1.0, alpha=0.8, shadow=0.25)
        c.over((92, 14, 30), blur(tube(p, 7), 0.8))
        c.over((40, 2, 12), blur(tube(p, 3), 0.6))
        for k in range(2, len(p) - 1, 3):
            x, y = p[k]
            a = np.arctan2(p[k + 1][1] - p[k - 1][1], p[k + 1][0] - p[k - 1][0]) + np.pi / 2 + rng.normal(0, 0.12)
            e = [(x - np.cos(a) * 24, y - np.sin(a) * 24), (x + np.cos(a) * 24, y + np.sin(a) * 24)]
            for q in e:
                c.over((60, 8, 20), disc(q[0], q[1], 4.6, 1.5) * 0.9)
            c.relief(tube(e, 5.2), (74, 82, 112), 2.2, 1.0, light=(215, 225, 255), shadow=0.6)
    elif i == 2:  # a scab
        m = blob(128, 128, 92, rng, 0.16, 0.74, 0.3)
        c.glow(m, (205, 84, 80), 8, 0.75)
        c.relief(m, (112, 34, 34), 7, 1.0)
        n = noise(rng, 5) + 0.6 * noise(rng, 2)
        c.shade((150, 62, 46), ss(0.1, 0.6, n) * m * 0.7)
        crack = 1 - ss(0.0, 0.055, np.abs(noise(rng, 9)))
        c.shade((38, 4, 12), crack * blur(m, 2) * 0.9)
        c.shade((214, 130, 96), np.roll(crack, K * 2, 0) * m * 0.22)
    elif i == 3:  # the splinter that caused it
        m = blob(104, 150, 46, rng, 0.12, 0.7)
        c.glow(m, (214, 84, 84), 12, 0.6)
        c.relief(m, (184, 66, 70), 9, 1.0)
        c.over((60, 4, 18), blur(blob(104, 148, 24, rng, 0.15, 0.55), 1.5))
        s = poly([(92, 150), (116, 158), (222, 46), (214, 30), (196, 34)])
        c.relief(s, (146, 104, 66), 5, 1.0, light=(255, 232, 190), dark=(44, 22, 14), shadow=0.6)
        for k in range(5):
            c.shade((84, 54, 34), tube([(98 + k * 4, 148 + k), (198 + k * 5, 36 + k * 4)], 1.3) * s * 0.8)
        c.over((70, 6, 20), blur(blob(100, 156, 20, rng, 0.15, 0.5), 2) * 0.85)
    elif i == 4:  # pores with hairs
        for (x, y, r) in ((92, 104, 27), (166, 142, 32), (98, 186, 20)):
            hole(c, x, y, r * 0.62, rng, (150, 80, 78), (92, 34, 40), (34, 6, 14), 0.05, 0.8, 2)
            p, _ = curve(x, y, -1.1 + rng.normal(0, 0.3), 62 + r, rng, 1.1)
            c.relief(tube(p, 6.5, 1.2), (66, 42, 46), 2, 1.0, light=(230, 190, 180), shadow=0.45)
    elif i == 5:  # a blister beside dried blood
        c.over(dark, blur(blob(150, 158, 62, rng, 0.25, 0.6), 1.5) * 0.7)
        c.over(red, blur(blob(146, 152, 46, rng, 0.25, 0.55), 1.5) * 0.7)
        for (x, y, r) in ((104, 104, 46), (168, 100, 22), (76, 172, 17)):
            m = blob(x, y, r, rng, 0.05)
            c.glow(m, (220, 110, 104), 7, 0.5)
            c.relief(m, (196, 116, 104), r * 0.3, 1.0, alpha=0.92)
            c.shade((255, 236, 224), blur(blob(x - r * 0.35, y - r * 0.42, r * 0.2, rng, 0.1, 0.6, -0.6), 1.2) * 0.75)
    else:
        def bit(x, y):
            r = rng.uniform(3, 11)
            c.relief(blob(x, y, r, rng, 0.2, rng.uniform(0.6, 1)), (126, 18, 36), r * 0.35, 1.0, shadow=0.25)
        scatter(rng, 13, bit)


# ------------------------------------------------------------ the Bloodstream
def red_cell(c, x, y, r, rng, sy=0.8, rot=0.0, col=(158, 24, 40)):
    m = blob(x, y, r, rng, 0.03, sy, rot)
    c.relief(m, col, r * 0.24, 1.0, light=(255, 150, 150), dark=(38, 0, 10), shadow=0.5)
    d = blob(x, y, r * 0.52, rng, 0.05, sy, rot)
    c.shade((84, 6, 20), blur(d, r * 0.09) * 0.85)
    c.shade((230, 96, 104), np.clip(np.roll(blur(d, r * 0.07), int(r * 0.1 * K), (0, 1)[0]) - blur(d, r * 0.07), 0, 1) * 0.8)


def blood(i, c, rng):
    if i == 0:  # a pile of red cells
        for (x, y, r, a) in ((86, 150, 48, 0.4), (170, 158, 46, -0.4), (142, 92, 50, 0.2), (72, 84, 30, -0.7), (206, 100, 27, 0.9)):
            red_cell(c, x, y, r, rng, rng.uniform(0.66, 0.9), a)
    elif i == 1:  # a side vessel opening
        hole(c, 128, 128, 72, rng, (150, 34, 50), (104, 10, 28), (22, 0, 8), 0.05, 0.82, 4)
        for a in np.arange(0, 6.28, 0.42):
            p = [(128 + np.cos(a) * 80, 128 + np.sin(a) * 66), (128 + np.cos(a) * 98, 128 + np.sin(a) * 81)]
            c.shade((84, 8, 24), blur(tube(p, 4, 2), 0.8) * 0.7)
    elif i == 2:  # a clot caught in its net
        m = blob(128, 130, 78, rng, 0.2, 0.8)
        c.glow(m, (190, 40, 58), 9, 0.5)
        c.relief(m, (96, 10, 24), 9, 1.0, light=(255, 130, 130))
        c.shade((140, 28, 40), ss(0.1, 0.7, noise(rng, 7)) * m * 0.7)
        near = ss(0.05, 0.45, blur(m, 9))
        for _ in range(26):
            a = rng.uniform(0, 7)
            x, y = 128 + rng.normal(0, 34), 130 + rng.normal(0, 30)
            p, _ = curve(x - np.cos(a) * 80, y - np.sin(a) * 80, a, 160, rng, 0.9)
            t = tube(p, 3.4, 2.4)
            c.over((40, 0, 10), np.roll(blur(t, 0.6), K * 2, 0) * near * 0.35)
            c.over((206, 150, 138), blur(t, 0.4) * near * 0.62)
    elif i == 3:  # fatty plaque on the wall
        for (x, y, r) in ((128, 140, 58), (78, 118, 38), (180, 122, 42), (130, 88, 34), (86, 172, 24), (186, 174, 22)):
            m = blob(x, y, r, rng, 0.1, 0.85)
            c.relief(m, (176, 122, 78), r * 0.26, 1.0, light=(255, 232, 178), dark=(60, 14, 16), shadow=0.45)
        c.shade((132, 40, 44), blur(ss(0.2, 0.6, noise(rng, 6)), 1) * 0.35)
    elif i == 4:  # raised veins branching
        def branch(x, y, a, ln, w, n):
            p, a2 = curve(x, y, a, ln, rng, 0.6)
            out.append((p, w, w * 0.62))
            if n:
                for s in (-1, 1):
                    branch(p[-1][0], p[-1][1], a2 + s * rng.uniform(0.4, 0.75), ln * 0.72, w * 0.62, n - 1)
        out = []
        branch(18, 134, 0.0, 100, 25, 3)
        m = np.maximum.reduce([tube(p, a, b) for p, a, b in out])
        c.glow(m, (170, 30, 48), 7, 0.4)
        c.relief(m, (128, 18, 38), 5, 1.0, light=(255, 140, 146))
    elif i == 5:  # a valve: three leaflets meeting in the middle
        m = blob(128, 128, 90, rng, 0.05, 0.92)
        c.glow(m, (170, 34, 52), 8, 0.4)
        c.relief(m, (138, 28, 44), 9, 1.0, light=(255, 150, 150))
        inner = blob(128, 128, 64, rng, 0.04, 0.92)
        c.relief(inner, (40, 2, 14), 5, -1.0, shadow=0)
        for k in range(3):
            a = -np.pi / 2 + k * 2 * np.pi / 3
            d = np.abs(np.angle(np.exp(1j * (np.arctan2((YY - 128) / 0.92, XX - 128) - a))))
            r = np.hypot(XX - 128, (YY - 128) / 0.92)
            side = np.sin(np.clip(np.pi / 3 - d, 0, 2)) * r  # distance to the leaflet's straight edge
            leaf = ss(0.35, 0.65, blur((side > 4.5 + 5 * (1 - r / 64)).astype(np.float32) * inner, 2))
            c.relief(leaf, (172, 58, 66), 9, 1.0, light=(255, 178, 170), shadow=0.4)
    else:
        scatter(rng, 9, lambda x, y: red_cell(c, x, y, rng.uniform(7, 15), rng, rng.uniform(0.6, 1), rng.uniform(0, 3)))


# -------------------------------------------------------------------- the Lungs
def bubble(c, x, y, r, rng, col=(150, 112, 138), a=0.85):
    m = blob(x, y, r, rng, 0.04)
    c.relief(m, col, r * 0.3, 1.0, light=(255, 222, 240), dark=(26, 14, 34), shadow=0.45, alpha=a)
    c.shade((92, 62, 92), blur(disc(x + r * 0.12, y + r * 0.14, r * 0.55), r * 0.16) * 0.5)
    c.shade((255, 240, 250), blur(blob(x - r * 0.38, y - r * 0.42, r * 0.17, rng, 0.1, 0.6, -0.7), 1.0) * 0.7)


def lungs(i, c, rng):
    if i == 0:  # a bunch of air sacs on their stalk
        p, _ = curve(206, 222, -2.35, 120, rng, 0.3)
        c.relief(tube(p, 26, 18), (134, 92, 112), 6, 1.0)
        for (x, y, r) in ((150, 176, 32), (190, 138, 34), (96, 170, 34), (72, 118, 36), (110, 72, 34), (166, 82, 38), (126, 122, 42)):
            bubble(c, x, y, r, rng)
    elif i == 1:  # an airway: rings of cartilage going down
        m = blob(128, 128, 100, rng, 0.05, 0.86)
        c.glow(m, (170, 126, 150), 8, 0.4)
        c.relief(m, (142, 104, 126), 9, 1.0, light=(255, 222, 238))
        for k in range(5):
            r = 82 - k * 14
            t = k / 4
            c.relief(blob(128, 128 + k * 2, r, rng, 0.03, 0.86), np.array((104, 70, 92)) * (1 - t) + np.array((14, 6, 20)) * t, 4, -1.0,
                     light=(236, 196, 218), dark=(12, 4, 18), shadow=0, edge=0.8, spec=0.55)
    elif i == 2:  # one big sac wrapped in capillaries
        bubble(c, 128, 128, 84, rng)
        body = disc(128, 128, 82)
        for k in range(9):
            a = k * 0.7 + rng.normal(0, 0.15)
            p, a2 = curve(128 + np.cos(a) * 90, 128 + np.sin(a) * 90, a + np.pi + rng.normal(0, 0.5), 100, rng, 1.3)
            v = tube(p, 6, 2) * body
            c.shade((172, 48, 72), blur(v, 0.6) * 0.8)
            c.shade((255, 170, 180), np.clip(blur(v, 0.6) - np.roll(blur(v, 0.6), K * 2, 0), 0, 1) * 0.35)
    elif i == 3:  # soot settled in the tissue
        c.over((22, 18, 28), blur(blob(128, 128, 78, rng, 0.3, 0.8), 12) * 0.65)
        for _ in range(46):
            a, d = rng.uniform(0, 7), abs(rng.normal(0, 46))
            r = rng.uniform(2.5, 11) * (1.2 - d / 140)
            if r > 1.5:
                c.relief(blob(128 + np.cos(a) * d, 128 + np.sin(a) * d * 0.85, r, rng, 0.3, 0.8, a, (3, 9)), (38, 34, 48), r * 0.3, 1.0, light=(190, 190, 220), shadow=0.35)
    elif i == 4:  # an airway forking under the surface
        def branch(x, y, a, ln, w, n):
            p, a2 = curve(x, y, a, ln, rng, 0.45)
            out.append(tube(p, w, w * 0.66))
            ends.append((p, w))
            if n:
                for s in (-1, 1):
                    branch(p[-1][0], p[-1][1], a2 + s * rng.uniform(0.45, 0.7), ln * 0.7, w * 0.66, n - 1)
            else:
                tips.append(p[-1])
        out, ends, tips = [], [], []
        branch(128, 244, -np.pi / 2, 86, 32, 3)
        m = np.maximum.reduce(out)
        c.relief(m, (132, 94, 116), 6, 1.0, light=(255, 220, 236))
        for p, w in ends[:3]:
            for k in range(2, len(p) - 1, 3):
                a = np.arctan2(p[k][1] - p[k - 1][1], p[k][0] - p[k - 1][0]) + np.pi / 2
                h = w * 0.42
                c.shade((74, 46, 70), blur(tube([(p[k][0] - np.cos(a) * h, p[k][1] - np.sin(a) * h), (p[k][0] + np.cos(a) * h, p[k][1] + np.sin(a) * h)], 3), 0.5) * m * 0.75)
        for x, y in tips:
            bubble(c, x, y, rng.uniform(9, 14), rng)
    elif i == 5:  # open sacs, like a cut sponge
        for (x, y, r) in ((92, 96, 40), (166, 92, 34), (134, 160, 44), (68, 164, 25), (200, 152, 24)):
            hole(c, x, y, r * 0.74, rng, (150, 112, 136), (86, 58, 84), (26, 14, 34), 0.08, 0.9, 2)
    else:
        scatter(rng, 11, lambda x, y: bubble(c, x, y, rng.uniform(5, 13), rng))


# ---------------------------------------------------------------------- the Gut
def gut(i, c, rng):
    tissue = (164, 92, 52)
    lit, dk = (255, 220, 160), (44, 14, 6)
    if i == 0:  # a tuft of villi
        pts = [(128, 128)] + [(128 + np.cos(a) * 42, 132 + np.sin(a) * 36) for a in np.arange(0, 6.2, 1.05)] + \
              [(128 + np.cos(a) * 82, 134 + np.sin(a) * 70) for a in np.arange(0.2, 6.3, 0.57)]
        for x, y in sorted(pts, key=lambda q: q[1]):
            dx, dy = (x - 128) * 0.28, (y - 128) * 0.28 - 13
            m = tube([(x, y), (x + dx * 0.5, y + dy * 0.6), (x + dx, y + dy)], 27, 22)
            c.relief(m, tissue, 6, 1.0, light=lit, dark=dk, shadow=0.5)
            c.shade((206, 128, 78), blur(disc(x + dx, y + dy, 7), 2.5) * 0.65)
    elif i == 1:  # a gland opening
        hole(c, 128, 128, 58, rng, (158, 88, 50), (98, 42, 22), (28, 8, 4), 0.06, 0.85, 3)
        for a in np.arange(0.1, 6.3, 0.52):
            x, y = 128 + np.cos(a) * 92, 128 + np.sin(a) * 78
            c.relief(blob(x, y, 14, rng, 0.08), (150, 82, 48), 4, 1.0, light=lit, dark=dk, shadow=0.35)
    elif i == 2:  # yesterday's corn and a pea
        c.over((52, 20, 8), blur(blob(128, 146, 84, rng, 0.2, 0.7), 8) * 0.55)
        for (x, y, r, a) in ((88, 110, 32, 0.3), (156, 158, 35, -0.5), (102, 178, 27, 1.1)):
            ca, sa = np.cos(a), np.sin(a)
            shp = [(-1.05, 0.15), (-0.85, -0.7), (0, -0.95), (0.85, -0.7), (1.05, 0.15), (0.5, 1.0), (-0.5, 1.0)]
            m = ss(0.4, 0.6, blur(poly([(x + (u * ca - v * sa) * r, y + (u * sa + v * ca) * r) for u, v in shp]), 5))
            c.relief(m, (188, 142, 46), r * 0.24, 1.0, light=(255, 240, 176), dark=(74, 34, 6), shadow=0.55)
            c.shade((226, 206, 150), blur(disc(x - sa * r * 0.68, y + ca * r * 0.68, r * 0.24), 2) * 0.7)
        m = blob(182, 94, 27, rng, 0.03)
        c.relief(m, (104, 122, 52), 8, 1.0, light=(232, 246, 170), dark=(26, 34, 8), shadow=0.55)
        c.shade((62, 78, 28), blur(tube([(170, 104), (190, 112)], 2.6), 0.5) * 0.7)
    elif i == 3:  # a capsule that came apart
        a = -0.5
        ux, uy = np.cos(a), np.sin(a)

        def half(cx, cy, col, s):
            m = tube([(cx, cy), (cx + ux * 42 * s, cy + uy * 42 * s)], 54)
            cut = ((XX - cx) * ux + (YY - cy) * uy) * s > 0
            m = m * cut
            c.relief(m, col, 9, 1.0, light=(255, 244, 236), dark=(46, 14, 12), shadow=0.6, spec=0.5)
            c.shade((255, 250, 244), blur(tube([(cx + ux * 10 * s + 6 * uy, cy + uy * 10 * s - 14), (cx + ux * 36 * s + 6 * uy, cy + uy * 36 * s - 14)], 5), 1.5) * m * 0.55)
        half(150, 112, (160, 62, 52), 1)
        half(104, 146, (188, 170, 146), -1)
        for _ in range(26):
            t = rng.uniform(-0.4, 1.2)
            x, y = 104 + 46 * t + rng.normal(0, 15), 146 - 34 * t + rng.normal(0, 17) + 10
            c.relief(blob(x, y, rng.uniform(3, 5.4), rng, 0.05), [(206, 176, 120), (178, 96, 66)][rng.integers(2)], 1.6, 1.0, light=lit, dark=dk, shadow=0.4)
    elif i == 4:  # folds of the wall
        for k in range(5):
            y = 50 + k * 39
            w = 100 - abs(k - 2) * 18
            xs = np.linspace(-1, 1, 24)
            p = [(128 + x * w + (k % 2 - 0.5) * 16, y + np.sin(x * 2.6 + k * 1.7) * 10 + x * x * 12) for x in xs]
            c.relief(tube(p, 36), tissue if k % 2 else (150, 82, 46), 8, 1.0, light=lit, dark=dk, shadow=0.55)
        c.fade(1 - ss(52, 112, np.hypot((XX - 128) * 0.95, YY - 128)))
    elif i == 5:  # a sore
        m = blob(128, 128, 88, rng, 0.14, 0.82)
        c.glow(m, (196, 84, 56), 11, 0.55)
        c.relief(m, (176, 82, 56), 9, 1.0, light=lit, dark=dk)
        c.relief(blob(128, 130, 58, rng, 0.16, 0.8), (116, 34, 28), 6, -1.0, light=lit, dark=dk, shadow=0)
        m = blob(128, 132, 42, rng, 0.2, 0.75)
        c.shade((184, 152, 86), (0.45 + 0.4 * noise(rng, 5)) * blur(m, 2))
    else:
        def bit(x, y):
            r = rng.uniform(4, 10)
            col = [(176, 126, 48), (142, 74, 40), (112, 118, 52), (182, 146, 98)][rng.integers(4)]
            c.relief(blob(x, y, r, rng, 0.3, rng.uniform(0.6, 1), rng.uniform(0, 3)), col, r * 0.35, 1.0, light=lit, dark=dk, shadow=0.45)
        scatter(rng, 12, bit)


# -------------------------------------------------------------------- the Brain
def brain(i, c, rng):
    lit, dk = (255, 200, 250), (26, 2, 36)
    flesh, bright = (142, 62, 136), (232, 150, 222)

    def neuron(x, y, r, arms, reach, col=flesh, axon=None):
        parts = []

        def arm(px, py, a, ln, w, n):
            p, a2 = curve(px, py, a, ln, rng, 0.42)
            parts.append(tube(p, w, max(w * 0.4, 2.0)))
            if n:
                for s in (-1, 1):
                    arm(p[-1][0], p[-1][1], a2 + s * rng.uniform(0.35, 0.8), ln * 0.62, max(w * 0.42, 2.4), n - 1)
        a0 = rng.uniform(0, 6)
        for k in range(arms):
            a = a0 + k * 2 * np.pi / arms + rng.normal(0, 0.14)
            if axon is not None and abs(np.angle(np.exp(1j * (a - axon)))) < 0.55:
                continue
            arm(x + np.cos(a) * r * 0.6, y + np.sin(a) * r * 0.6, a, reach, r * 0.62, 2)
        m = np.maximum.reduce(parts + [blob(x, y, r, rng, 0.14)])
        m = ss(0.35, 0.65, blur(m, 1.6))
        c.glow(m, (190, 70, 190), 9, 0.55)
        c.relief(m, col, 5, 1.0, light=lit, dark=dk, shadow=0.45)
        c.shade(bright, blur(disc(x, y, r * 0.42), 2.2) * 0.75)
        c.shade((255, 240, 255), blur(disc(x - r * 0.1, y - r * 0.12, r * 0.16), 1.2) * 0.8)

    def folds(sy):
        m = blob(128, 128, 98, rng, 0.1, sy)
        c.glow(m, (176, 74, 170), 9, 0.4)
        c.relief(m, (134, 64, 128), 9, 1.0, light=lit, dark=dk)
        n = blur(rng.normal(size=(N, N)).astype(np.float32), 9)
        n = n / n.std()
        for _ in range(5):  # sharpen into an even labyrinth, like a cortex
            n = blur(n, 5) - blur(n, 9.5)
            n = np.tanh(n / n.std() * 1.6)
        gy, gx = np.gradient(blur(n, 1.2))
        l = -(gx + gy) * K * 4.5
        groove = 1 - ss(-0.75, 0.05, n)
        inside = ss(0.35, 0.8, blur(m, 3))
        c.shade(dk, groove * inside * 0.75)
        c.shade(dk, np.clip(-l, 0, 1) * inside * 0.5)
        c.shade(lit, np.clip(l, 0, 1) * inside * (1 - groove) * 0.5)

    if i == 0:
        neuron(128, 128, 26, 6, 48)
    elif i == 1:  # a long nerve cell: axon in its beaded sheath
        neuron(66, 74, 21, 6, 34, axon=0.72)
        p, a = curve(78, 86, 0.72, 176, rng, 0.35, 28)
        c.relief(tube(p, 6), flesh, 2, 1.0, light=lit, dark=dk)
        for k in range(3, len(p) - 4, 5):
            c.relief(tube(p[k:k + 4], 20), (176, 128, 176), 5, 1.0, light=(255, 236, 255), dark=dk, shadow=0.5)
        for s in (-0.7, 0.0, 0.7):
            q, _ = curve(p[-1][0], p[-1][1], a + s, 34, rng, 0.4)
            c.relief(tube(q, 5, 3), flesh, 2, 1.0, light=lit, dark=dk)
            c.relief(disc(q[-1][0], q[-1][1], 6.5), (196, 110, 190), 2.4, 1.0, light=lit, dark=dk)
    elif i == 2:
        folds(0.84)
    elif i == 3:  # a star cell holding on to a vessel
        p, _ = curve(12, 206, -0.22, 244, rng, 0.35)
        c.relief(tube(p, 34), (120, 34, 74), 9, 1.0, light=(255, 160, 190), dark=dk)
        c.fade(1 - ss(70, 120, np.abs(XX - 128)))
        neuron(128, 108, 20, 8, 40, (110, 78, 158))
    elif i == 4:  # a synapse: the gap where the signal jumps
        for s in (-1, 1):
            x = 128 + s * 46
            q, _ = curve(128 + s * 122, 128 + s * 62, np.pi * (s > 0) - s * -0.5 * (1 if s > 0 else -1), 70, rng, 0.3)
            m = np.maximum(tube([(128 + s * 122, 128 + s * 54), (128 + s * 88, 128 + s * 26), (x, 128)], 24, 34), blob(x, 128, 36, rng, 0.05, 1.18))
            m = ss(0.35, 0.65, blur(m, 3))
            c.glow(m, (190, 70, 190), 8, 0.5)
            c.relief(m, flesh if s < 0 else (118, 72, 156), 8, 1.0, light=lit, dark=dk, shadow=0.5)
            for _ in range(7):
                a, d = rng.uniform(0, 7), rng.uniform(0, 22)
                c.shade(bright, blur(disc(x + np.cos(a) * d, 128 + np.sin(a) * d, 4.6), 0.8) * 0.65)
        c.over((255, 214, 255), blur(poly([(128 + (k % 2 * 2 - 1) * 4, 92 + k * 9) for k in range(9)] + [(130 + (k % 2 * 2 - 1) * 4, 92 + k * 9) for k in range(8, -1, -1)]), 1.6) * 0.9)
    elif i == 5:
        folds(0.66)
    else:
        def bit(x, y):  # torn twigs of nerve (never round and pink: that is an enemy shot)
            a, ln = rng.uniform(0, 7), rng.uniform(15, 26)
            p, a2 = curve(x - np.cos(a) * ln / 2, y - np.sin(a) * ln / 2, a, ln, rng, 0.9)
            parts = [tube(p, 5, 2.6)]
            for s in (-1, 1):
                q, _ = curve(p[-1][0], p[-1][1], a2 + s * rng.uniform(0.5, 1.0), ln * 0.5, rng, 0.5)
                parts.append(tube(q, 3, 1.4))
            c.relief(np.maximum.reduce(parts), (112, 56, 124), 1.8, 1.0, light=lit, dark=dk, shadow=0.3)
        scatter(rng, 9, bit)


ORGANS = {"wound": wound, "blood": blood, "lungs": lungs, "gut": gut, "brain": brain}


def main():
    for name in sys.argv[1:] or ORGANS:
        sheet = Image.new("RGBA", (C * 4, C * 2), (0, 0, 0, 0))
        for i in range(7):
            c = Cell()
            ORGANS[name](i, c, np.random.default_rng(900 + i * 17 + len(name) * 101))
            sheet.paste(c.image(), ((i % 4) * C, (i // 4) * C))
        d = np.hypot(np.arange(C) - C / 2 + 0.5, (np.arange(C) - C / 2 + 0.5)[:, None]) / (C / 2 - 4)
        soft = (np.clip(1 - d, 0, 1) ** 1.5 * 255).astype(np.uint8)
        sheet.paste(Image.fromarray(np.dstack([np.full((C, C, 3), 255, np.uint8), soft]), "RGBA"), (3 * C, C))
        p = OUT / f"land_{name}.png"
        sheet.save(p, optimize=True)
        print("wrote", p.relative_to(OUT.parent.parent.parent), p.stat().st_size // 1024, "KB")


if __name__ == "__main__":
    main()
