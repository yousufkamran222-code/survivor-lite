#!/usr/bin/env python3
"""Painted key art for the store covers: the white cell, mouth wide open,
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


def germ(im, x, y, r, kind, colour, look, spin=0.0, alpha=255):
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
    if alpha < 255:
        layer.putalpha(layer.getchannel("A").point(lambda a: a * alpha // 255))
    im.alpha_composite(layer, (int(x) - pad, int(y) - pad))


def hero(im, x, y, r, face, gape=True, halo=True):
    """The white cell, lunging toward `face`, mouth open (`gape`) or set."""
    if halo:
        glow(im, x, y, r * 1.35, CYAN, 120)
    d = ImageDraw.Draw(im)
    for k in range(30):  # cilia
        a = math.tau * k / 30
        if abs((a - face + math.pi) % math.tau - math.pi) < 0.75:
            continue
        a2 = a - 0.12
        d.line([(x + math.cos(a) * r, y + math.sin(a) * r), (x + math.cos(a2) * r * 1.2, y + math.sin(a2) * r * 1.2)], fill=(214, 236, 255), width=int(r * 0.055))
    d.ellipse([x - r * 1.08, y - r * 1.08, x + r * 1.08, y + r * 1.08], fill=INK)
    d.ellipse([x - r, y - r, x + r, y + r], fill=(190, 208, 236))
    d.ellipse([x - r * 0.93, y - r * 0.95, x + r * 0.86, y + r * 0.82], fill=(240, 246, 255))
    # Mouth: a wide gape on the side it is lunging to.
    mx, my = x + math.cos(face) * r * 0.42, y + math.sin(face) * r * 0.42 + r * 0.16
    mr = r * 0.52
    if gape:
        d.ellipse([mx - mr * 1.12, my - mr * 1.02, mx + mr * 1.12, my + mr * 1.02], fill=INK)
        d.ellipse([mx - mr, my - mr * 0.9, mx + mr, my + mr * 0.9], fill=(92, 22, 66))
        d.ellipse([mx - mr * 0.6, my + mr * 0.08, mx + mr * 0.62, my + mr * 0.84], fill=(255, 112, 150))
    else:  # a confident grin
        box = [mx - mr * 0.85, my - mr * 0.95, mx + mr * 0.85, my + mr * 0.45]
        d.chord(box, 12, 168, fill=(92, 22, 66), outline=INK, width=int(r * 0.075))
    # Nucleus and eyes (big, fierce).
    nx, ny = x - math.cos(face) * r * 0.55, y - math.sin(face) * r * 0.2 + r * 0.3
    d.ellipse([nx - r * 0.24, ny - r * 0.24, nx + r * 0.24, ny + r * 0.24], fill=CYAN)
    d.ellipse([nx - r * 0.16, ny - r * 0.17, nx - r * 0.02, ny - r * 0.04], fill=(225, 255, 255))
    for side in (-1, 1):
        ex, ey = x + math.cos(face) * r * 0.2 + side * r * 0.3, y - r * 0.5
        er = r * 0.25
        d.ellipse([ex - er * 1.16, ey - er * 1.16, ex + er * 1.16, ey + er * 1.16], fill=INK)
        d.ellipse([ex - er, ey - er, ex + er, ey + er], fill=(255, 255, 255))
        px, py = ex + math.cos(face) * er * 0.4, ey + math.sin(face) * er * 0.4 + er * 0.1
        pr = er * 0.55
        d.ellipse([px - pr, py - pr, px + pr, py + pr], fill=INK)
        d.ellipse([px - pr * 0.6, py - pr * 0.65, px - pr * 0.05, py - pr * 0.1], fill=(255, 255, 255))
        d.line([(ex + side * er * 1.15, ey - er * 1.7), (ex - side * er * 1.0, ey - er * 0.98)], fill=INK, width=int(r * 0.09))  # lowered toward the middle: hungry


def mascot(out, size, gape):
    """The cover's hero as a game sprite (facing right, transparent): body
    radius = 0.38 of the texture, so cilia and outline fit."""
    big = size * SS * 2
    im = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    hero(im, big / 2, big / 2, big * 0.38, -0.12, gape=gape, halo=False)
    im.resize((size, size), Image.LANCZOS).save(out)
    print(out, size)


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

    # The far crowd first (smaller, dimmer), then the near ones.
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
    hero(im, hx, hy, r, face)
    # The catch: one germ half way into the mouth, another tumbling after it.
    mx, my = hx + r * 0.98, hy + r * 0.14
    germ(im, mx, my, r * 0.27, "spiky", VIOLET, away(mx, my), spin=0.4)
    germ(im, hx + r * 1.42, hy - r * 0.22, r * 0.19, "blob", GREEN, math.pi, spin=2.0)
    im.resize((w, h), Image.LANCZOS).convert("RGB").save(out)
    print(out, w, h)


if __name__ == "__main__":
    if "--mascot" in sys.argv:  # the in-game / menu hero sprites
        mascot("assets/processed/overhaul/mascot.png", 256, False)
        mascot("assets/processed/overhaul/mascot_gape.png", 256, True)
        raise SystemExit(0)
    art(sys.argv[1], int(sys.argv[2]), int(sys.argv[3]))
