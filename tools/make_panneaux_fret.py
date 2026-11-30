"""Panneaux, marquages au sol et étiquettes du niveau 1 (aéroport de fret), en espagnol.
Textes fictifs, aucune marque réelle. Polices système seulement pour peindre (non distribuées).

python tools/make_panneaux_fret.py [nom …]   → assets/decor/gen/fret/*.png
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from PIL import Image, ImageChops, ImageDraw, ImageFilter  # noqa: E402
import make_decor_textures as mdt  # noqa: E402

OUT = os.path.join(mdt.ROOT, "assets", "decor", "gen", "fret")
font = mdt.font


def save(img, nom):
    os.makedirs(OUT, exist_ok=True)
    img.save(os.path.join(OUT, nom), optimize=True)
    print("  ", nom, img.size)


def centre(d, y, txt, f, w, fill, x0=0):
    bb = d.textbbox((0, 0), txt, font=f)
    d.text((x0 + (w - (bb[2] - bb[0])) / 2 - bb[0], y), txt, font=f, fill=fill)


def usure(im, seed, force=0.5, rouille=0.0, alpha_trous=0.0):
    """Salit et use un panneau peint (taches, éclats, rouille aux bords). Renvoie RGBA."""
    w, h = im.size
    s = max(w, h)
    n = mdt.fbm(s, seed, base=4, octaves=5).crop((0, 0, w, h))
    sale = n.point(lambda v: int(255 - force * 90 * max(0, v - 110) / 145))
    im = ImageChops.multiply(im.convert("RGB"), Image.merge("RGB", [sale] * 3))
    if rouille > 0:
        r = mdt.fbm(s, seed + 5, base=8, octaves=4).crop((0, 0, w, h))
        bord = Image.new("L", (w, h), 0)
        d = ImageDraw.Draw(bord)
        m = int(s * 0.04)
        d.rectangle((0, 0, w, h), fill=255)
        d.rectangle((m, m, w - m, h - m), fill=0)
        bord = bord.filter(ImageFilter.GaussianBlur(m))
        masque = ImageChops.multiply(mdt.contrast(r, 120, 200), bord.point(lambda v: min(255, v * 2)))
        masque = masque.point(lambda v: int(v * rouille))
        im = Image.composite(Image.new("RGB", (w, h), (92, 48, 22)), im, masque)
    a = Image.new("L", (w, h), 255)
    if alpha_trous > 0:
        t = mdt.fbm(s, seed + 9, base=10, octaves=4).crop((0, 0, w, h))
        a = mdt.contrast(t, int(255 * (1 - alpha_trous)) - 20, int(255 * (1 - alpha_trous)) + 20).point(lambda v: 255 - v)
    return mdt.rgba(im, a)


def peinture_sol(im, seed, effacement=0.45):
    """Marquage au sol : alpha rongé par l'usure (passages de roues, éclats)."""
    w, h = im.size
    s = max(w, h)
    n = mdt.fbm(s, seed, base=6, octaves=6).crop((0, 0, w, h))
    g = mdt.noise_tile(s, 64, seed + 3).crop((0, 0, w, h))
    seuil = int(255 * effacement)
    usure_a = ImageChops.multiply(mdt.contrast(n, seuil - 40, seuil + 30), mdt.contrast(g, 30, 140))
    a = ImageChops.multiply(im.split()[3] if im.mode == "RGBA" else Image.new("L", (w, h), 255), usure_a)
    c = im.convert("RGB")
    sale = n.point(lambda v: int(170 + 85 * v / 255))
    c = ImageChops.multiply(c, Image.merge("RGB", [sale] * 3))
    return mdt.rgba(c, a)


# ---------------------------------------------------------------- panneaux muraux (tôle peinte)

def panneau_peligro():
    w, h = 512, 640
    im = Image.new("RGB", (w, h), (238, 236, 228))
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, w, 150), fill=(205, 30, 25))
    centre(d, 20, "PELIGRO", font("impact.ttf", 110), w, (255, 255, 255))
    # triangle avec chariot élévateur stylisé
    d.polygon([(w / 2, 175), (w / 2 + 150, 435), (w / 2 - 150, 435)], fill=(250, 200, 20), outline=(20, 20, 20))
    d.line([(w / 2, 175), (w / 2 + 150, 435), (w / 2 - 150, 435), (w / 2, 175)], fill=(20, 20, 20), width=14)
    d.rectangle((w / 2 - 55, 330, w / 2 + 25, 385), fill=(20, 20, 20))
    d.rectangle((w / 2 - 40, 295, w / 2 + 5, 330), outline=(20, 20, 20), width=8)
    d.rectangle((w / 2 + 30, 270, w / 2 + 40, 395), fill=(20, 20, 20))
    d.rectangle((w / 2 + 40, 385, w / 2 + 80, 395), fill=(20, 20, 20))
    for x in (w / 2 - 40, w / 2 + 10):
        d.ellipse((x - 14, 380, x + 14, 408), fill=(20, 20, 20))
    centre(d, 460, "MONTACARGAS", font("arialbd.ttf", 54), w, (20, 20, 20))
    centre(d, 525, "EN OPERACIÓN", font("arialbd.ttf", 54), w, (20, 20, 20))
    centre(d, 600, "Res. DGAC-SEG 117/2019", font("arial.ttf", 22), w, (60, 60, 60))
    save(usure(im, 11, 0.7, 0.6), "panneau_peligro.png")


def panneau_zona_carga():
    w, h = 1024, 384
    im = Image.new("RGB", (w, h), (250, 196, 20))
    d = ImageDraw.Draw(im)
    for i in range(-4, 40):
        x = i * 60
        d.polygon([(x, 0), (x + 30, 0), (x + 30 - 48, 48), (x - 48, 48)], fill=(25, 25, 25))
        d.polygon([(x, h - 48), (x + 30, h - 48), (x + 30 - 48, h), (x - 48, h)], fill=(25, 25, 25))
    centre(d, 70, "ZONA DE CARGA", font("impact.ttf", 170), w, (20, 20, 20))
    centre(d, 262, "SOLO PERSONAL AUTORIZADO", font("arialbd.ttf", 44), w, (20, 20, 20))
    save(usure(im, 12, 0.8, 0.7), "panneau_zona_carga.png")


def panneau_salida():
    w, h = 768, 256
    im = Image.new("RGB", (w, h), (20, 130, 60))
    d = ImageDraw.Draw(im)
    d.rectangle((8, 8, w - 8, h - 8), outline=(235, 245, 235), width=8)
    # personnage qui court + flèche
    c = (240, 250, 240)
    d.ellipse((70, 40, 110, 80), fill=c)
    d.line([(85, 85), (70, 150), (40, 200)], fill=c, width=20)
    d.line([(70, 150), (115, 175), (110, 215)], fill=c, width=20)
    d.line([(82, 100), (125, 120), (150, 100)], fill=c, width=16)
    d.line([(82, 100), (45, 120)], fill=c, width=16)
    d.polygon([(660, 80), (740, 128), (660, 176), (660, 150), (560, 150), (560, 106), (660, 106)], fill=c)
    centre(d, 70, "SALIDA", font("arialbd.ttf", 108), 360, c, x0=165)
    save(usure(im, 13, 0.5), "panneau_salida.png")


def panneau_aduana():
    w, h = 1024, 512
    im = Image.new("RGB", (w, h), (24, 58, 120))
    d = ImageDraw.Draw(im)
    d.rectangle((14, 14, w - 14, h - 14), outline=(230, 230, 230), width=6)
    d.ellipse((60, 120, 260, 320), outline=(230, 200, 80), width=10)
    d.polygon([(160, 150), (185, 215), (250, 220), (200, 260), (220, 320), (160, 285), (100, 320), (120, 260), (70, 220), (135, 215)], fill=(230, 200, 80))
    d.text((300, 80), "ADUANA", font=font("arialbd.ttf", 150), fill=(245, 245, 245))
    d.text((305, 290), "REPÚBLICA DE CALIMAR", font=font("arialbd.ttf", 52), fill=(230, 200, 80))
    d.text((305, 370), "Control aduanero · Área restringida", font=font("arial.ttf", 44), fill=(235, 235, 235))
    save(usure(im, 14, 0.45, 0.2), "panneau_aduana.png")


def panneau_prohibido_fumar():
    w, h = 512, 640
    im = Image.new("RGB", (w, h), (240, 240, 235))
    d = ImageDraw.Draw(im)
    d.ellipse((76, 40, 436, 400), outline=(205, 28, 22), width=40)
    d.rectangle((140, 205, 350, 240), fill=(30, 30, 30))
    d.rectangle((350, 205, 385, 240), fill=(230, 120, 40))
    for k in range(3):
        d.arc((350 + k * 8, 130 - k * 14, 395 + k * 8, 200 - k * 14), 200, 340, fill=(90, 90, 90), width=6)
    d.line((130, 340, 382, 100), fill=(205, 28, 22), width=40)
    centre(d, 430, "PROHIBIDO", font("impact.ttf", 92), w, (20, 20, 20))
    centre(d, 535, "FUMAR", font("impact.ttf", 80), w, (205, 28, 22))
    save(usure(im, 15, 0.6, 0.5), "panneau_prohibido_fumar.png")


def panneau_chaleco():
    w, h = 512, 640
    im = Image.new("RGB", (w, h), (240, 240, 235))
    d = ImageDraw.Draw(im)
    d.ellipse((96, 40, 416, 360), fill=(20, 80, 160))
    c = (245, 245, 245)
    d.polygon([(200, 120), (312, 120), (350, 170), (330, 300), (182, 300), (162, 170)], fill=c)
    d.polygon([(230, 120), (256, 170), (282, 120)], fill=(20, 80, 160))
    d.rectangle((185, 220, 327, 236), fill=(20, 80, 160))
    centre(d, 400, "USO OBLIGATORIO", font("arialbd.ttf", 52), w, (20, 20, 20))
    centre(d, 470, "DE CHALECO", font("arialbd.ttf", 52), w, (20, 20, 20))
    centre(d, 540, "REFLECTANTE", font("arialbd.ttf", 52), w, (20, 20, 20))
    save(usure(im, 16, 0.6, 0.4), "panneau_chaleco.png")


def panneau_velocidad():
    w, h = 512, 512
    im = Image.new("RGB", (w, h), (240, 240, 235))
    d = ImageDraw.Draw(im)
    d.ellipse((40, 20, 472, 452), outline=(205, 28, 22), width=50)
    centre(d, 110, "10", font("arialbd.ttf", 200), w, (20, 20, 20))
    centre(d, 330, "km/h", font("arialbd.ttf", 60), w, (20, 20, 20))
    save(usure(im, 17, 0.6, 0.5), "panneau_velocidad.png")


def panneau_puerta():
    """Numéro de quai / porte peint au pochoir sur la tôle."""
    for n, txt in ((1, "PUERTA 3"), (2, "ANDÉN 7")):
        w, h = 768, 256
        im = Image.new("RGB", (w, h), (250, 196, 20))
        d = ImageDraw.Draw(im)
        centre(d, 30, txt, font("impact.ttf", 180), w, (25, 25, 25))
        save(usure(im, 18 + n, 0.8, 0.6, 0.12), "panneau_quai_%d.png" % n)


# ---------------------------------------------------------------- marquages au sol (alpha rongé)

def sol_hachures():
    """Bande jaune et noire raccordable horizontalement (1024 × 128 = 4 m × 0,5 m)."""
    w, h = 1024, 128
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    pas = 128
    for i in range(-2, w // pas + 3):
        x = i * pas
        d.polygon([(x, 0), (x + pas / 2, 0), (x + pas / 2 - h, h), (x - h, h)], fill=(232, 182, 26, 255))
        d.polygon([(x + pas / 2, 0), (x + pas, 0), (x + pas - h, h), (x + pas / 2 - h, h)], fill=(22, 22, 22, 255))
    save(peinture_sol(im, 21, 0.25), "sol_hachures.png")


def sol_ligne():
    """Ligne jaune continue (1024 × 64, raccordable selon la longueur)."""
    w, h = 1024, 64
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rectangle((0, 10, w, h - 10), fill=(226, 178, 30, 255))
    save(peinture_sol(im, 22, 0.25), "sol_ligne.png")


def sol_fleche():
    w, h = 256, 512
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.polygon([(128, 20), (236, 170), (165, 170), (165, 490), (91, 490), (91, 170), (20, 170)], fill=(235, 235, 225, 255))
    save(peinture_sol(im, 23, 0.28), "sol_fleche.png")


def sol_texte():
    for nom, txt, coul in (("sol_zona_carga", "ZONA DE CARGA", (232, 182, 26)), ("sol_peligro", "PELIGRO", (232, 182, 26)),
                           ("sol_alto", "ALTO", (235, 235, 225)), ("sol_aduana", "ADUANA", (235, 235, 225))):
        f = font("impact.ttf", 150)
        tmp = Image.new("RGBA", (10, 10))
        bb = ImageDraw.Draw(tmp).textbbox((0, 0), txt, font=f)
        w, h = bb[2] - bb[0] + 60, 200
        im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        ImageDraw.Draw(im).text((30 - bb[0], 25 - bb[1] + 10), txt, font=f, fill=coul + (255,))
        save(peinture_sol(im, 24 + len(txt), 0.27), nom + ".png")


# ---------------------------------------------------------------- étiquettes de colis, plaques

def code_barres(d, x, y, w, h, seed):
    r = random.Random(seed)
    cx = x
    while cx < x + w:
        e = r.choice((2, 2, 3, 4, 6))
        if r.random() < 0.55:
            d.rectangle((cx, y, cx + e - 1, y + h), fill=(15, 15, 15))
        cx += e


def etiquettes():
    villes = [("PUERTO CENIZA", "PCZ"), ("SAN ELOY", "SEL"), ("VALDORA", "VDA"), ("PUERTO CENIZA", "PCZ")]
    contenus = ["REPUESTOS AGRÍCOLAS", "MATERIAL AGRÍCOLA", "ELECTRODOMÉSTICOS", "PIEZAS DE MAQUINARIA"]
    for i in range(4):
        w, h = 512, 384
        im = Image.new("RGB", (w, h), (246, 244, 236))
        d = ImageDraw.Draw(im)
        d.rectangle((0, 0, w - 1, h - 1), outline=(20, 20, 20), width=4)
        d.rectangle((0, 0, w, 70), fill=(20, 20, 20))
        d.text((16, 10), "CALIMAR CARGO", font=font("arialbd.ttf", 44), fill=(246, 244, 236))
        d.text((16, 84), "DESTINO", font=font("arial.ttf", 22), fill=(40, 40, 40))
        d.text((16, 110), villes[i][0], font=font("arialbd.ttf", 38), fill=(15, 15, 15))
        d.text((400, 92), villes[i][1], font=font("arialbd.ttf", 56), fill=(15, 15, 15))
        d.text((16, 166), "CONTENIDO: " + contenus[i], font=font("arial.ttf", 24), fill=(30, 30, 30))
        d.text((16, 196), "AWB 729-%08d  BULTO %d/%d" % (40217733 + i * 1311, i + 2, 12), font=font("consola.ttf", 24), fill=(30, 30, 30))
        code_barres(d, 16, 236, 480, 90, 30 + i)
        d.text((16, 334), "PESO %d,%d kg" % (18 + i * 7, i * 3), font=font("arialbd.ttf", 30), fill=(15, 15, 15))
        save(usure(im, 40 + i, 0.35), "etiquette_%d.png" % (i + 1))
    # pictogrammes imprimés sur carton (encre noire sur fond transparent)
    w, h = 512, 256
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for k, x in enumerate((30, 150)):
        d.polygon([(x + 50, 30), (x + 90, 90), (x + 64, 90), (x + 64, 150), (x + 36, 150), (x + 36, 90), (x + 10, 90)], fill=(25, 22, 20, 230))
    d.rectangle((20, 170, 240, 176), fill=(25, 22, 20, 230))
    d.text((270, 40), "FRÁGIL", font=font("arialbd.ttf", 64), fill=(170, 25, 20, 235))
    d.text((270, 120), "ESTE LADO", font=font("arialbd.ttf", 40), fill=(25, 22, 20, 230))
    d.text((270, 170), "ARRIBA", font=font("arialbd.ttf", 40), fill=(25, 22, 20, 230))
    a = im.split()[3]
    n = mdt.fbm(512, 77, base=8, octaves=4).crop((0, 0, w, h))
    a = ImageChops.multiply(a, mdt.contrast(n, 20, 120))
    im.putalpha(a)
    save(im, "carton_fragil.png")


def plaque_uld():
    w, h = 512, 256
    im = Image.new("RGB", (w, h), (215, 215, 210))
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, w - 1, h - 1), outline=(40, 40, 40), width=6)
    d.text((20, 20), "AKE 40217 ZZ", font=font("arialbd.ttf", 66), fill=(20, 20, 20))
    d.text((20, 110), "MAX GROSS 1588 KG", font=font("arialbd.ttf", 34), fill=(20, 20, 20))
    d.text((20, 156), "TARE 82 KG", font=font("arialbd.ttf", 34), fill=(20, 20, 20))
    d.text((20, 204), "NO APILAR · NO STACK", font=font("arial.ttf", 30), fill=(160, 20, 20))
    save(usure(im, 50, 0.6, 0.0), "plaque_uld.png")


def marquage_conteneur():
    """Marquages peints du conteneur (code fictif, tare, masse brute) : blanc sur transparent."""
    w, h = 1024, 512
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    blanc = (235, 235, 230, 255)
    d.text((20, 10), "CDMU 482017", font=font("arialbd.ttf", 120), fill=blanc)
    d.rectangle((850, 20, 960, 130), outline=blanc, width=8)
    d.text((878, 18), "3", font=font("arialbd.ttf", 100), fill=blanc)
    d.text((20, 150), "22G1", font=font("arialbd.ttf", 100), fill=blanc)
    for k, l in enumerate(("MAX. GROSS  30.480 KG", "TARE          2.230 KG", "NET           28.250 KG", "CU. CAP.       33,2 CU.M")):
        d.text((20, 290 + k * 52), l, font=font("arialbd.ttf", 42), fill=blanc)
    a = im.split()[3]
    n = mdt.fbm(1024, 88, base=8, octaves=5).crop((0, 0, w, h))
    im.putalpha(ImageChops.multiply(a, mdt.contrast(n, 30, 150)))
    save(im, "marquage_conteneur.png")


def ecran_vert():
    """Écran cathodique allumé (terminal de la douane) : texte vert, lignes de balayage."""
    w, h = 512, 384
    im = Image.new("RGB", (w, h), (6, 14, 8))
    d = ImageDraw.Draw(im)
    f = font("consola.ttf", 20)
    lignes = ["SIDUC v3.2  ADUANA PUERTO CENIZA", "-" * 36, "MANIFIESTO  0317/27  VUELO CZ-4410",
              "AWB 729-40217733  REP. AGRICOLAS", "AWB 729-40219044  MAT. AGRICOLA", "AWB 729-40220355  ELECTRODOM.",
              "ESTADO: INSPECCION PENDIENTE", "", "> LIBERAR CARGA (S/N)? S", "> CLAVE: ******", "ACCESO CONCEDIDO", "_"]
    for i, l in enumerate(lignes):
        d.text((18, 16 + i * 29), l, font=f, fill=(90, 230, 120))
    for y in range(0, h, 3):
        d.line((0, y, w, y), fill=(0, 0, 0))
    im = im.filter(ImageFilter.GaussianBlur(0.7))
    save(im, "ecran_terminal.png")


TOUT = {
    "panneau_peligro": panneau_peligro, "panneau_zona_carga": panneau_zona_carga, "panneau_salida": panneau_salida,
    "panneau_aduana": panneau_aduana, "panneau_prohibido_fumar": panneau_prohibido_fumar, "panneau_chaleco": panneau_chaleco,
    "panneau_velocidad": panneau_velocidad, "panneau_puerta": panneau_puerta,
    "sol_hachures": sol_hachures, "sol_ligne": sol_ligne, "sol_fleche": sol_fleche, "sol_texte": sol_texte,
    "etiquettes": etiquettes, "plaque_uld": plaque_uld, "marquage_conteneur": marquage_conteneur, "ecran_vert": ecran_vert,
}

if __name__ == "__main__":
    for n in (sys.argv[1:] or list(TOUT)):
        print(n)
        TOUT[n]()
