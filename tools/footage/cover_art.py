#!/usr/bin/env python3
"""Painted key art for the store covers: the default cell (Bandana), mouth wide open,
swallowing germs while the rest flee. A screenshot's sprites are too small to
read as a thumbnail; this uses the game's colours and characters at cover size.

  python3 tools/footage/cover_art.py OUT.png WIDTH HEIGHT
  python3 tools/footage/cover.py OUT.png COVER.png WIDTH HEIGHT   # adds the title

Deterministic. Needs Pillow.
"""
import math
import random
import sys

from PIL import Image, ImageDraw, ImageFilter

SS = 2  # supersampling
INK = (16, 10, 34)
GREEN = (93, 255, 143)
VIOLET = (197, 139, 255)
RED = (255, 90, 74)
ORANGE = (255, 160, 64)
PINK = (255, 79, 216)
CYAN = (92, 225, 230)


def mix(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def background(w, h, cx, cy):
    small = Image.new("RGB", (w // 8, h // 8))
    px = small.load()
    reach = math.hypot(w, h) / 8 * 0.62
    for y in range(small.height):
        for x in range(small.width):
            t = min(1.0, math.hypot(x - cx / 8, y - cy / 8) / reach)
            px[x, y] = mix((38, 104, 150), (9, 16, 36), t ** 0.85)
    return small.resize((w, h), Image.BICUBIC).convert("RGBA")


def glow(im, x, y, r, colour, alpha):
    pad = int(r * 2.2)
    g = Image.new("RGBA", (pad * 2, pad * 2), (0, 0, 0, 0))
    ImageDraw.Draw(g).ellipse([pad - r, pad - r, pad + r, pad + r], fill=colour + (alpha,))
    g = g.filter(ImageFilter.GaussianBlur(r * 0.35))
    im.alpha_composite(g, (int(x) - pad, int(y) - pad))


def blob(x, y, r, lobes, depth, spin):
    pts = []
    for k in range(144):
        a = math.tau * k / 144
        rr = r * (1.0 + depth * math.sin(lobes * a + spin))
        pts.append((x + math.cos(a) * rr, y + math.sin(a) * rr))
    return pts


def spiky(x, y, r, spikes, spin):
    pts = []
    for k in range(spikes * 2):
        a = math.tau * k / (spikes * 2) + spin
        rr = r * (1.22 if k % 2 == 0 else 0.86)
        pts.append((x + math.cos(a) * rr, y + math.sin(a) * rr))
    return pts


def eyes(d, x, y, r, look, size=0.34, scared=True):
    """Two googly eyes; `look` = where the pupils point (radians)."""
    for side in (-1, 1):
        ex = x + side * r * 0.36
        ey = y - r * 0.08
        er = r * size
        d.ellipse([ex - er - r * 0.05, ey - er - r * 0.05, ex + er + r * 0.05, ey + er + r * 0.05], fill=INK)
        d.ellipse([ex - er, ey - er, ex + er, ey + er], fill=(255, 255, 255))
        pr = er * (0.42 if scared else 0.55)
        px = ex + math.cos(look) * er * 0.42
        py = ey + math.sin(look) * er * 0.42
        d.ellipse([px - pr, py - pr, px + pr, py + pr], fill=INK)
        d.ellipse([px - pr * 0.55, py - pr * 0.65, px - pr * 0.05, py - pr * 0.15], fill=(255, 255, 255))
        if scared:  # raised brows
            d.line([(ex - side * er * 0.9, ey - er * 1.55), (ex + side * er * 0.8, ey - er * 1.15)], fill=INK, width=max(2, int(r * 0.09)))


def germ(im, x, y, r, kind, colour, look, spin=0.0, alpha=255, haze=0.0):
    pad = int(r * 2.0)
    layer = Image.new("RGBA", (pad * 2, pad * 2), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    c = pad
    shape = (lambda rr: spiky(c, c, rr, 11, spin)) if kind == "spiky" else (lambda rr: blob(c, c, rr, 7, 0.09, spin))
    d.polygon(shape(r * 1.12), fill=INK)
    d.polygon(shape(r), fill=mix(colour, INK, 0.28))
    inner = [(c + (px - c) * 0.86 - r * 0.05, c + (py - c) * 0.86 - r * 0.08) for px, py in shape(r)]
    d.polygon(inner, fill=colour)
    d.ellipse([c - r * 0.62, c - r * 0.66, c - r * 0.2, c - r * 0.36], fill=mix(colour, (255, 255, 255), 0.55))
    eyes(d, c, c, r, look)
    my = c + r * 0.42  # a small round "oh no" mouth
    d.ellipse([c - r * 0.14, my - r * 0.12, c + r * 0.14, my + r * 0.16], fill=INK)
    if haze > 0.0:  # further away: tinted toward the water, still solid
        water = Image.new("RGBA", layer.size, (22, 52, 86, 255))
        water.putalpha(layer.getchannel("A"))
        layer = Image.blend(layer, water, haze)
    if alpha < 255:
        layer.putalpha(layer.getchannel("A").point(lambda a: a * alpha // 255))
    im.alpha_composite(layer, (int(x) - pad, int(y) - pad))


def bolt(im, x, y, ang, length, width, colour):
    """One glowing shot with a tapering tail, head at (x, y) heading `ang`."""
    pad = int(length + width * 6)
    layer = Image.new("RGBA", (pad * 2, pad * 2), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    ux, uy = math.cos(ang), math.sin(ang)
    for k in range(14):  # tail: fading, thinning dots
        t = k / 14.0
        s = width * (1.0 - 0.75 * t)
        px, py = pad - ux * length * t, pad - uy * length * t
        d.ellipse([px - s, py - s, px + s, py + s], fill=colour + (int(230 * (1.0 - t)),))
    halo_layer = layer.filter(ImageFilter.GaussianBlur(width * 1.3))
    halo_layer.alpha_composite(layer)
    d = ImageDraw.Draw(halo_layer)
    s = width * 0.62
    d.ellipse([pad - s, pad - s, pad + s, pad + s], fill=(255, 255, 255, 255))
    im.alpha_composite(halo_layer, (int(x) - pad, int(y) - pad))


def pop(im, x, y, r, colour, rng):
    """A germ bursting: a white flash, droplets of its colour."""
    glow(im, x, y, r * 0.9, colour, 170)
    d = ImageDraw.Draw(im)
    for k in range(13):
        a = math.tau * k / 13 + rng.uniform(-0.2, 0.2)
        far, s = r * rng.uniform(0.75, 1.5), r * rng.uniform(0.1, 0.24)
        px, py = x + math.cos(a) * far, y + math.sin(a) * far
        d.ellipse([px - s - r * 0.04, py - s - r * 0.04, px + s + r * 0.04, py + s + r * 0.04], fill=INK)
        d.ellipse([px - s, py - s, px + s, py + s], fill=colour)
    d.polygon(spiky(x, y, r * 0.55, 8, rng.uniform(0, 1)), fill=(255, 246, 214))
    d.ellipse([x - r * 0.3, y - r * 0.3, x + r * 0.3, y + r * 0.3], fill=(255, 255, 255))


def antibody(im, x, y, r, ang):
    """The game's orbiting Y."""
    d = ImageDraw.Draw(im)
    tips = [ang, ang + 2.45, ang - 2.45]
    for width, colour in ((r * 0.5, INK), (r * 0.3, (190, 240, 255))):
        for a in tips:
            ex, ey = x + math.cos(a) * r, y + math.sin(a) * r
            d.line([(x, y), (ex, ey)], fill=colour, width=int(width))
            d.ellipse([ex - width / 2, ey - width / 2, ex + width / 2, ey + width / 2], fill=colour)
        d.ellipse([x - width / 2, y - width / 2, x + width / 2, y + width / 2], fill=colour)


def stroke(d, pts, colour, width):
    """A thick polyline with round joints and ends."""
    d.line(pts, fill=colour, width=int(width), joint="curve")
    for px, py in (pts[0], pts[-1]):
        d.ellipse([px - width / 2, py - width / 2, px + width / 2, py + width / 2], fill=colour)


def hero(im, x, y, r, face, gape=True, halo=True):
    """The player's default cell (HeroArt "bandana"), lunging toward `face`:
    a red headband with streaming tails, mouth wide open (`gape`) or grinning."""
    if halo:
        glow(im, x, y, r * 1.35, CYAN, 120)
    d = ImageDraw.Draw(im)
    band_red = (255, 61, 94)
    hx, hy = math.cos(face), math.sin(face)
    # Tails, behind the ball.
    kx, ky = -hx * 0.85, -hy * 0.85 - 0.42
    k = min(1.0, 0.95 / math.hypot(kx, ky))
    kx, ky = x + kx * k * r, y + ky * k * r
    for side in (-1, 1):
        a = face + math.pi + side * 0.3
        pts = []
        for n in range(25):
            f = n / 24.0
            wave = math.sin(f * 5.5 + side * 1.3) * r * 0.16 * f
            pts.append((kx + math.cos(a) * r * 1.65 * f - math.sin(a) * wave, ky + math.sin(a) * r * 1.65 * f + math.cos(a) * wave))
        stroke(d, pts, INK, r * 0.4)
        stroke(d, pts, band_red, r * 0.24)
    d.ellipse([x - r * 1.09, y - r * 1.09, x + r * 1.09, y + r * 1.09], fill=INK)
    d.ellipse([x - r, y - r, x + r, y + r], fill=(196, 214, 240))
    d.ellipse([x - r * 0.93, y - r * 0.95, x + r * 0.86, y + r * 0.82], fill=(243, 241, 255))
    # The band across the brow, following the round of the ball.
    by, half = (-0.49 + hy * 0.07) * r, 0.19 * r
    band = []
    for edge, order in ((-half, range(21)), (half, range(20, -1, -1))):
        for n in order:
            t = -1.0 + 2.0 * n / 20.0
            yy = by + edge
            wide = math.sqrt(max(r * r - yy * yy, 0.0))
            band.append((x + t * wide, y + yy + (1.0 - t * t) * r * 0.08))
    d.polygon(band, fill=band_red)
    stroke(d, band + band[:2], INK, r * 0.08)
    ex0, ey0 = x + hx * 0.5 * r, y + by + r * 0.07
    d.ellipse([ex0 - r * 0.09, ey0 - r * 0.09, ex0 + r * 0.09, ey0 + r * 0.09], fill=(255, 255, 255))
    # Eyes (big, fierce); they lift a little to make room for the gulp.
    lift = 0.1 if gape else 0.0
    for side in (-1, 1):
        squeeze = 1.0 - 0.14 * max(0.0, side * hx)
        ex = x + (hx * 0.34 + side * 0.31) * r
        ey = y + (0.06 - lift + hy * 0.17) * r
        er = r * 0.25 * squeeze
        d.ellipse([ex - er * 1.2, ey - er * 1.2, ex + er * 1.2, ey + er * 1.2], fill=INK)
        d.ellipse([ex - er, ey - er, ex + er, ey + er], fill=(255, 255, 255))
        px, py = ex + hx * er * 0.38, ey + hy * er * 0.38 + er * 0.08
        pr = er * 0.56
        d.ellipse([px - pr, py - pr, px + pr, py + pr], fill=INK)
        d.ellipse([px - pr * 0.6, py - pr * 0.65, px - pr * 0.05, py - pr * 0.1], fill=(255, 255, 255))
        stroke(d, [(ex + side * er * 1.15, ey - er * 1.7), (ex - side * er, ey - er * 0.98)], INK, r * 0.11 * squeeze)
    mx, my = x + hx * 0.4 * r, y + (0.49 + hy * 0.13) * r
    if gape:
        my += 0.04 * r
        rx, ry = r * 0.52, r * 0.42
        d.ellipse([mx - rx * 1.12, my - ry * 1.12, mx + rx * 1.12, my + ry * 1.12], fill=INK)
        d.ellipse([mx - rx, my - ry, mx + rx, my + ry], fill=(74, 16, 54))
        d.ellipse([mx - rx * 0.62, my + ry * 0.08, mx + rx * 0.62, my + ry * 0.92], fill=(255, 111, 150))
    else:  # a confident grin with a bar of teeth
        w2, h2 = r * 0.4, r * 0.25
        smile = [(mx + math.cos(math.pi * n / 24) * w2, my + math.sin(math.pi * n / 24) * h2) for n in range(25)]
        d.polygon(smile, fill=(74, 16, 54))
        d.rectangle([mx - w2 * 0.78, my, mx + w2 * 0.78, my + h2 * 0.36], fill=(255, 255, 255))
        stroke(d, smile + smile[:2], INK, r * 0.08)


def art(out, w, h):
    rng = random.Random(7)
    W, H = w * SS, h * SS
    unit = min(W, H * 1.25)
    wide = w > h
    square = abs(w - h) < 2
    hx, hy = W * (0.40 if wide else 0.42), H * (0.66 if wide else (0.68 if square else 0.62))
    r = unit * (0.175 if wide else (0.215 if square else 0.235))
    face = -0.12
    im = background(W, H, hx + r, hy)
    d = ImageDraw.Draw(im)
    for _ in range(90):  # floating specks
        x, y, s = rng.random() * W, rng.random() * H, rng.random() * unit * 0.006 + 2
        d.ellipse([x - s, y - s, x + s, y + s], fill=(120, 190, 225, 90))
    for k in range(9):  # speed lines behind the lunge
        y = hy + (k - 4) * r * 0.24 + rng.uniform(-10, 10)
        x1 = hx - r * rng.uniform(1.25, 1.5)
        d.line([(x1 - r * rng.uniform(0.6, 1.5), y + r * 0.12), (x1, y)], fill=(150, 225, 255, 170), width=int(r * 0.05))

    def away(x, y):  # pupils look back at the hero
        return math.atan2(hy - y, hx - x)

    # A horde pouring in from the far side: rows of small dim germs, deeper = dimmer.
    cols = [(GREEN, "blob"), (VIOLET, "spiky"), (VIOLET, "spiky"), (GREEN, "blob"), (ORANGE, "blob"), (RED, "blob"), (PINK, "spiky")]
    horde = []
    top = H * (0.36 if wide else 0.34)
    for i in range(70 if wide else 58):
        fx = rng.uniform(0.66, 1.02) if wide else rng.uniform(0.62, 1.04)
        y = rng.uniform(top, H * 0.99)
        horde.append((y, W * fx, rng.choice(cols), rng.uniform(0.022, 0.036), int(95 + 115 * (fx - 0.62) / 0.4), i))
    for y, x, (col, kind), s, a, i in sorted(horde, key=lambda g: g[0]):
        germ(im, x, y, unit * s, kind, col, away(x, y), spin=i, haze=1.0 - max(80, min(a, 210)) / 255.0)
    # The far crowd (smaller, dimmer), then the near ones.
    far = [(0.08, 0.44, VIOLET, "spiky"), (0.93, 0.34, GREEN, "blob"), (0.90, 0.90, ORANGE, "blob"), (0.12, 0.90, GREEN, "blob"),
           (0.66, 0.40, PINK, "spiky"), (0.30, 0.34, RED, "blob"), (0.97, 0.62, VIOLET, "spiky"), (0.04, 0.68, ORANGE, "spiky")]
    for i, (fx, fy, col, kind) in enumerate(far):
        x, y = W * fx, H * (fy if wide else 0.3 + fy * 0.72)
        germ(im, x, y, unit * 0.038, kind, col, away(x, y), spin=i, alpha=215)
    near = [(2.35, -0.62, 0.44, GREEN, "blob"), (2.55, 0.55, 0.34, VIOLET, "spiky"), (1.9, 0.95, 0.30, RED, "blob"),
            (1.65, -1.05, 0.25, VIOLET, "spiky"), (3.05, -0.05, 0.27, ORANGE, "blob")]
    for i, (dx, dy, s, col, kind) in enumerate(near):
        x = hx + r * (dx if wide else dx * 0.78)
        y = hy + r * dy
        glow(im, x, y, r * s, col, 70)
        germ(im, x, y, r * s, kind, col, away(x, y), spin=i * 1.3)
    # Under attack: volleys from the cell into the crowd, germs bursting.
    for ang, dists in ((-0.62, (1.55, 2.2, 2.95)), (0.50, (1.6, 2.35, 3.1)), (-0.06, (2.55, 3.45))):
        for dist in dists:
            bx, by = hx + math.cos(ang) * r * dist, hy + math.sin(ang) * r * dist
            bolt(im, bx, by, ang, r * 0.55, r * 0.085, (255, 92, 214))
    for dx, dy, s, col in ((3.5, -0.95, 0.30, GREEN), (3.6, 1.0, 0.34, VIOLET), (2.9, -0.55, 0.2, ORANGE)):
        x = hx + r * (dx if wide else dx * 0.72)
        pop(im, x, hy + r * dy, r * s, col, rng)
    hero(im, hx, hy, r, face)
    for ax, ay, ang in ((-0.55, -1.45, -1.9), (0.35, 1.45, 1.4), (-1.55, 0.35, 2.9)):
        antibody(im, hx + r * ax, hy + r * ay, r * 0.2, ang)
    # The catch: one germ half way into the mouth, another tumbling after it.
    mx, my = hx + r * 0.98, hy + r * 0.42
    germ(im, mx, my, r * 0.27, "spiky", VIOLET, away(mx, my), spin=0.4)
    germ(im, hx + r * 1.42, hy - r * 0.22, r * 0.19, "blob", GREEN, math.pi, spin=2.0)
    im.resize((w, h), Image.LANCZOS).convert("RGB").save(out)
    print(out, w, h)


if __name__ == "__main__":
    art(sys.argv[1], int(sys.argv[2]), int(sys.argv[3]))
