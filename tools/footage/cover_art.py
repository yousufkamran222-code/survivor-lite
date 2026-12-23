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


def hero_parts(out):
    """The cover's cell in layers, so the game can turn its face any way
    (CosmeticArt.draw_hero_face draws them). Body radius R = 64 px; each part is
    centred in its cell. Atlas 352x336: body 0,0 and cilia 176,0 (176 px);
    y 176: eye, pupil, left brow, right brow; y 256: nucleus, grin, gape (80)."""
    k = 4  # supersampling
    R = 64 * k
    atlas = Image.new("RGBA", (352 * k, 336 * k), (0, 0, 0, 0))

    def cell(x, y, size):
        return Image.new("RGBA", (size * k, size * k), (0, 0, 0, 0)), (x * k, y * k), size * k / 2.0

    def put(im, at):
        atlas.alpha_composite(im, at)

    def disc(d, x, y, r, fill):
        d.ellipse([x - r, y - r, x + r, y + r], fill=fill)

    im, at, c = cell(0, 0, 176)  # body: ink outline, shade, lit face (light from the top left)
    d = ImageDraw.Draw(im)
    disc(d, c, c, R * 1.08, INK)
    disc(d, c, c, R, (190, 208, 236))
    d.ellipse([c - R * 0.93, c - R * 0.95, c + R * 0.86, c + R * 0.82], fill=(240, 246, 255))
    put(im, at)
    im, at, c = cell(176, 0, 176)  # cilia, with the gap toward +x (the game turns them)
    d = ImageDraw.Draw(im)
    for i in range(30):
        a = math.tau * i / 30
        if abs((a + math.pi) % math.tau - math.pi) < 0.75:
            continue
        a2 = a - 0.12
        d.line([(c + math.cos(a) * R, c + math.sin(a) * R), (c + math.cos(a2) * R * 1.2, c + math.sin(a2) * R * 1.2)], fill=(214, 236, 255), width=int(R * 0.055))
    put(im, at)
    er = R * 0.25
    im, at, c = cell(0, 176, 80)  # eye
    d = ImageDraw.Draw(im)
    disc(d, c, c, er * 1.16, INK)
    disc(d, c, c, er, (255, 255, 255))
    put(im, at)
    im, at, c = cell(80, 176, 80)  # pupil
    d = ImageDraw.Draw(im)
    pr = er * 0.55
    disc(d, c, c, pr, INK)
    d.ellipse([c - pr * 0.6, c - pr * 0.65, c - pr * 0.05, c - pr * 0.1], fill=(255, 255, 255))
    put(im, at)
    for x, side in ((160, -1), (240, 1)):  # brows, lowered toward the middle, around the eye's centre
        im, at, c = cell(x, 176, 80)
        ImageDraw.Draw(im).line([(c + side * er * 1.15, c - er * 1.7), (c - side * er * 1.0, c - er * 0.98)], fill=INK, width=int(R * 0.09))
        put(im, at)
    im, at, c = cell(0, 256, 80)  # nucleus
    d = ImageDraw.Draw(im)
    disc(d, c, c, R * 0.24, CYAN)
    d.ellipse([c - R * 0.16, c - R * 0.17, c - R * 0.02, c - R * 0.04], fill=(225, 255, 255))
    put(im, at)
    mr = R * 0.52
    im, at, c = cell(80, 256, 80)  # grin (centred on the mouth point)
    ImageDraw.Draw(im).chord([c - mr * 0.85, c - mr * 0.95, c + mr * 0.85, c + mr * 0.45], 12, 168, fill=(92, 22, 66), outline=INK, width=int(R * 0.075))
    put(im, at)
    im, at, c = cell(160, 256, 80)  # gape
    d = ImageDraw.Draw(im)
    d.ellipse([c - mr * 1.12, c - mr * 1.02, c + mr * 1.12, c + mr * 1.02], fill=INK)
    d.ellipse([c - mr, c - mr * 0.9, c + mr, c + mr * 0.9], fill=(92, 22, 66))
    d.ellipse([c - mr * 0.6, c + mr * 0.08, c + mr * 0.62, c + mr * 0.84], fill=(255, 112, 150))
    put(im, at)
    atlas.resize((352, 336), Image.LANCZOS).save(out)
    print(out)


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
    mx, my = hx + r * 0.98, hy + r * 0.14
    germ(im, mx, my, r * 0.27, "spiky", VIOLET, away(mx, my), spin=0.4)
    germ(im, hx + r * 1.42, hy - r * 0.22, r * 0.19, "blob", GREEN, math.pi, spin=2.0)
    im.resize((w, h), Image.LANCZOS).convert("RGB").save(out)
    print(out, w, h)


if __name__ == "__main__":
    if sys.argv[1] == "--parts":  # the in-game / menu hero, in layers
        hero_parts("assets/processed/overhaul/hero_face.png")
        raise SystemExit(0)
    art(sys.argv[1], int(sys.argv[2]), int(sys.argv[3]))
