# Cris d'alerte des gardes : prépare des WAV mono 44,1 kHz 16 bits dans assets/sons/ à partir des
# enregistrements CC0 de Freesound rangés dans _sources/sons/voix/ (aperçus « hq » des fiches,
# voir CREDITS.md, section « Voix »). Découpe chaque cri (énergie), normalise, fondus courts.
#   blender -b --factory-startup -P tools/blender/prepare_voix.py            (fabrique)
#   blender -b --factory-startup -P tools/blender/prepare_voix.py -- analyse (liste les segments)
import os
import sys
import wave

import aud
import numpy as np

RACINE = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SOURCES = os.path.join(RACINE, "_sources", "sons", "voix")
SORTIE = os.path.join(RACINE, "assets", "sons")
FREQ = 44100

# fichier source → liste de (nom de sortie, début s, fin s) ; None = fichier entier (silences rognés)
DECOUPES = {
    "471720_7367930-hq.mp3": [("alerte_cuidado", None, None)],
    "585662_2175308-hq.mp3": [("alerte_vamos", None, None)],
}


def lire(chemin):
    s = aud.Sound(chemin).resample(FREQ, False).rechannel(1)
    d = np.asarray(s.data(), dtype=np.float32)
    return d.reshape(-1)


def segments(x, seuil_db=-32.0, fen=0.02, silence=0.25):
    n = int(FREQ * fen)
    nb = len(x) // n
    rms = np.sqrt(np.mean(x[: nb * n].reshape(nb, n) ** 2, axis=1) + 1e-12)
    db = 20 * np.log10(rms / (np.max(rms) + 1e-12))
    actif = db > seuil_db
    segs = []
    debut = None
    trou = 0
    for i, a in enumerate(actif):
        if a:
            if debut is None:
                debut = i
            trou = 0
        elif debut is not None:
            trou += 1
            if trou * fen > silence:
                segs.append((debut * fen, (i - trou + 1) * fen))
                debut = None
    if debut is not None:
        segs.append((debut * fen, nb * fen))
    return segs


def ecrire(nom, x):
    x = x - np.mean(x)
    pic = np.max(np.abs(x)) + 1e-9
    x = x / pic * 0.89  # -1 dBFS
    f = int(0.008 * FREQ)
    x[:f] *= np.linspace(0, 1, f)
    g = int(0.05 * FREQ)
    x[-g:] *= np.linspace(1, 0, g)
    chemin = os.path.join(SORTIE, nom + ".wav")
    with wave.open(chemin, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(FREQ)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())
    print("écrit", chemin, "%.2f s" % (len(x) / FREQ))


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if args and args[0] == "analyse":
        for f in sorted(os.listdir(SOURCES)):
            if f.endswith(".mp3"):
                x = lire(os.path.join(SOURCES, f))
                print(f, "%.2f s" % (len(x) / FREQ), ["%.2f-%.2f" % s for s in segments(x)])
        return
    for f, coupes in DECOUPES.items():
        x = lire(os.path.join(SOURCES, f))
        for nom, a, b in coupes:
            if a is None:
                segs = segments(x)
                a, b = segs[0][0], segs[-1][1]
            a = max(0.0, a - 0.03)
            b = min(len(x) / FREQ, b + 0.12)
            ecrire(nom, x[int(a * FREQ): int(b * FREQ)].copy())


main()
