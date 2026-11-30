"""Masque d'usure des conteneurs (raccordable) pour shaders/conteneur.gdshader.

R = plaques de rouille / peinture écaillée, G = coulures verticales, B = éclats et rayures.
python tools/make_conteneur_textures.py   → assets/decor/gen/fret/conteneur_usure.png (1024², 1 tuile = 2,4 m)
"""
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from PIL import Image, ImageDraw, ImageFilter  # noqa: E402
import make_decor_textures as mdt  # noqa: E402

OUT = os.path.join(mdt.ROOT, "assets", "decor", "gen", "fret")
S = 1024


def plaques():
    n = mdt.fbm(S, 301, base=4, octaves=6)
    return mdt.contrast(n, 120, 200)


def coulures():
    # bruit étiré verticalement : fines traînées qui partent du haut de chaque tuile
    n = mdt.noise_tile(S, 64, 302).resize((S, S))  # 64 cellules en largeur
    big = mdt.noise_tile(S, 8, 303)
    col = Image.new("L", (S, 16))
    px = n.load()
    for x in range(S):
        for y in range(16):
            col.putpixel((x, y), px[x, y * 4])
    col = col.resize((S, S), Image.BICUBIC)
    col = mdt.contrast(col, 140, 230)
    out = Image.new("L", (S, S))
    c, b = col.load(), big.load()
    o = out.load()
    for y in range(S):
        for x in range(S):
            o[x, y] = int(c[x, y] * (0.4 + 0.6 * b[x, y] / 255.0))
    return out


def eclats():
    rnd = random.Random(304)
    im = Image.new("L", (S, S), 0)
    d = ImageDraw.Draw(im)
    for _ in range(420):
        x, y, r = rnd.randrange(S), rnd.randrange(S), rnd.uniform(1.5, 7)
        for dx in (-S, 0, S):
            for dy in (-S, 0, S):
                d.ellipse((x + dx - r, y + dy - r * rnd.uniform(0.5, 1), x + dx + r, y + dy + r), fill=rnd.randint(150, 255))
    for _ in range(90):  # rayures (manutention)
        x, y = rnd.randrange(S), rnd.randrange(S)
        lx, ly = rnd.uniform(-160, 160), rnd.uniform(-20, 20)
        for dx in (-S, 0, S):
            for dy in (-S, 0, S):
                d.line((x + dx, y + dy, x + dx + lx, y + dy + ly), fill=rnd.randint(110, 220), width=rnd.choice((1, 2, 2, 3)))
    return im.filter(ImageFilter.GaussianBlur(0.6))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    img = Image.merge("RGB", [plaques(), coulures(), eclats()])
    img.save(os.path.join(OUT, "conteneur_usure.png"), optimize=True)
    print("conteneur_usure.png", img.size)
