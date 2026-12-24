#!/usr/bin/env python3
"""Builds loading.js (the web builds' startup screen) from template.js, the
display font, the germ atlas and hero.webp (a HeroArt render of the Bandana
cell). Run from anywhere; needs Pillow. The build scripts copy loading.js."""
import base64, io, json, os

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))


def uri(data, kind):
    return "data:%s;base64,%s" % (kind, base64.b64encode(data).decode())


def germ(atlas, enemies, row, px=96):
    """One germ facing down-right: its tinted body with its eyes on top."""
    box = (8 * 64, row * 64, 9 * 64, (row + 1) * 64)
    body = atlas.crop(box)
    detail = atlas.crop((box[0], (row + 8) * 64, box[2], (row + 9) * 64))
    rgb = bytes.fromhex(enemies[row]["color"].lstrip("#"))
    r, g, b, a = body.split()
    tinted = [c.point(lambda v, m=m: v * m // 255) for c, m in zip((r, g, b), rgb)]
    im = Image.merge("RGBA", tinted + [a])
    im.alpha_composite(detail)
    out = io.BytesIO()
    im.resize((px, px), Image.LANCZOS).save(out, "WEBP", quality=80, method=6)
    return uri(out.getvalue(), "image/webp")


def main():
    enemies = json.load(open(os.path.join(ROOT, "data/enemies.json")))
    atlas = Image.open(os.path.join(ROOT, "assets/processed/overhaul/germs_df.png")).convert("RGBA")
    js = open(os.path.join(HERE, "template.js")).read()
    js = js.replace("__HERO__", uri(open(os.path.join(HERE, "hero.webp"), "rb").read(), "image/webp"))
    js = js.replace("__GERMS__", json.dumps([germ(atlas, enemies, i) for i in range(7)]))
    font = open(os.path.join(ROOT, "assets/raw/lilita_one/LilitaOne-Regular.ttf"), "rb").read()
    js = js.replace("__FONT__", uri(font, "font/ttf"))
    open(os.path.join(HERE, "loading.js"), "w").write(js)
    print("loading.js", len(js) // 1024, "KB")


if __name__ == "__main__":
    main()
