"""Retratos de quien habla por radio: dos luces, una fría y otra cálida, y pocas formas. Uso: python art/faces.py [nombre ...]

Todo es original y sale de unos pocos números por persona; nadie es un retrato de alguien real.
"""
import sys
import zlib
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter, median_filter

OUT = Path(__file__).parent.parent / "assets" / "faces"
W, H, K = 100, 120, 8  # lienzo en unidades, y píxeles por unidad


def rgb(h):
    return np.array([int(h[i : i + 2], 16) / 255 for i in (1, 3, 5)])


def spline(pts, n=14):
    """Curva cerrada y suave por los puntos dados."""
    p, out = np.array(pts, float), []
    m = len(p)
    for i in range(m):
        a, b, c, d = p[i - 1], p[i], p[(i + 1) % m], p[(i + 2) % m]
        t = np.linspace(0, 1, n, endpoint=False)[:, None]
        out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t**2 + (3 * b - a - 3 * c + d) * t**3))
    return np.concatenate(out)


class Canvas:
    def __init__(self, bg):
        self.img, self.dy = bg.copy(), 0.0

    def mask(self, pts, blur=0.0, smooth=True):
        im = Image.new("L", (W * K, H * K))
        q = (spline(pts) if smooth else np.array(pts, float)) + [0, self.dy]
        ImageDraw.Draw(im).polygon([tuple(v * K) for v in q], fill=255)
        return gaussian_filter(np.asarray(im) / 255.0, max(blur, 0.09) * K)

    def put(self, m, color, alpha=1.0):
        c = rgb(color) if isinstance(color, str) else color
        a = np.clip(m * alpha, 0, 1)[..., None]
        self.img = self.img * (1 - a) + c * a

    def shape(self, pts, color, blur=0.0, alpha=1.0, inside=None, smooth=True):
        m = self.mask(pts, blur, smooth)
        self.put(m if inside is None else m * inside, color, alpha)
        return m

    def rim(self, m, color, dx, width=1.0, power=0.8):
        """Filo de luz en el lado del que viene."""
        s = np.roll(m, int(-dx * width * K), 1)
        self.img = self.img + (gaussian_filter(np.clip(m - s, 0, 1), 0.35 * K) * m)[..., None] * rgb(color) * power


def mirror(pts, cx=50):
    return pts + [(2 * cx - x, y) for x, y in reversed(pts)]


SKIN = {"clara": ("#d9a184", "#7d4a42"), "tostada": ("#bd8159", "#623a30"), "morena": ("#8f5a3c", "#43261f"), "oscura": ("#66402e", "#2c1a18")}
HAIR = {"negro": "#17141a", "castaño": "#3a241c", "gris": "#8b8f96", "blanco": "#c3c6c9", "rubio": "#9a713f", "rojo": "#6d2f1c"}

PEOPLE = {
    "marchetti": dict(skin="tostada", hair="gris", style="corto", beard=0.75, cap=True, jaw=1.06, age=0.8),
    "haddad": dict(skin="morena", hair="negro", style="moño", jaw=0.9, age=0.35, woman=True, cap=True),
    "roldan": dict(skin="clara", hair="castaño", style="recogido", jaw=0.88, age=0.1, woman=True),
    "hale": dict(skin="clara", hair="blanco", style="atras", jaw=0.98, age=1.0, dress="civil", bg="ministerio"),
    "dorsk": dict(skin="clara", hair="rubio", style="corto", jaw=0.92, age=0.0, dress="vorn", bg="vorn"),
    "ferran": dict(skin="tostada", hair="negro", style="recogido", jaw=0.9, age=0.4, woman=True, cap=True),
    "zabala": dict(skin="clara", hair="castaño", style="corto", jaw=1.1, age=0.5, beard=1.0),
    "azad": dict(skin="morena", hair="negro", style="recogido", jaw=0.9, age=0.3, woman=True),
    "leal": dict(skin="oscura", hair="negro", style="corto", jaw=1.04, age=0.4, cap=True),
    "rey": dict(skin="clara", hair="rojo", style="recogido", jaw=0.88, age=0.1, woman=True, cap=True),
    "nasser": dict(skin="morena", hair="negro", style="corto", jaw=1.0, age=0.5, beard=0.9),
    "lind": dict(skin="clara", hair="blanco", style="recogido", jaw=0.92, age=0.8, woman=True),
    "sanz": dict(skin="tostada", hair="negro", style="atras", jaw=1.02, age=0.2),
    "radio": dict(skin="tostada", hair="negro", style="corto", jaw=1.0, age=0.3, silhouette=True),
}
BACK = {"puente": ("#0c1c30", "#2f6488", "#9fd4e8"), "ministerio": ("#1c1416", "#6b4a34", "#f0cf94"), "vorn": ("#140c10", "#6a2a22", "#ff9a6a")}


def background(kind, seed):
    a, b, c = (rgb(x) for x in BACK[kind])
    v, u = np.mgrid[0 : 1 : H * K * 1j, 0 : 1 : W * K * 1j]
    g = np.exp(-(((u - 0.68) / 0.42) ** 2 + ((v - 0.3) / 0.38) ** 2))[..., None]
    img = a * (1 - g * 0.85) + b * g * 0.85
    r = np.random.default_rng(seed)
    # Ventanas del puente, desenfocadas.
    bars = np.zeros((H * K, W * K))
    for x in np.arange(-6, 106, 19) + r.uniform(-3, 3):
        bars[int(14 * K) : int(46 * K), max(0, int(x * K)) : max(0, int((x + 15) * K))] = 1
    bars = gaussian_filter(bars, 2.6 * K) * (0.2 + 0.8 * u)
    return img + bars[..., None] * c * 0.24


def portrait(name, p):
    seed = zlib.crc32(name.encode())
    c = Canvas(background(p.get("bg", "puente"), seed))
    lit, dark = (rgb(x) for x in SKIN[p["skin"]])
    hair, j, age, woman = rgb(HAIR[p["hair"]]), p["jaw"], p["age"], p.get("woman", False)
    dress = p.get("dress", "marina")
    cloth = {"marina": "#1a2a42", "civil": "#2b2526", "vorn": "#38413a"}[dress]
    trim = {"marina": "#dcb35a", "civil": "#a88a5a", "vorn": "#b04a34"}[dress]

    if p["style"] == "moño":
        c.shape([(43, 14), (50, 6), (57, 14), (50, 20)], hair)

    # Cuerpo, con el cuello metido entre los hombros.
    c.dy = -12.5
    sh = 0.92 if woman else 1.04
    body = mirror([(50, 84), (50 - 11 * sh, 86), (50 - 27 * sh, 92), (50 - 38 * sh, 99), (50 - 45 * sh, 138), (50, 140)])
    mb = c.shape(body, cloth)
    c.shape([(50, 84), (66, 88), (84, 95), (97, 140), (52, 140)], rgb(cloth) * 0.45, blur=3, inside=mb, alpha=0.85)
    neck = [(42.5, 62), (41.5, 80), (39, 88), (50, 99), (61, 88), (58.5, 80), (57.5, 62)]
    mn = c.shape(neck, lit * 0.8)
    c.shape([(42, 62), (43, 76), (56, 82), (66, 92), (62, 60)], dark * 0.75, blur=1.4, inside=mn)
    # Camisa, corbata y solapas.
    c.shape([(39, 86), (50, 97), (61, 86), (63, 90), (54, 106), (50, 124), (46, 106), (37, 90)], "#cfd8de" if dress != "vorn" else "#59645a", smooth=False, blur=0.15)
    if dress != "vorn":
        c.shape([(48, 97), (52, 97), (53.5, 103), (52, 124), (48, 124), (46.5, 103)], "#10151d", smooth=False)
    for s in (1, -1):
        X = lambda x: 50 + s * (x - 50)
        tone = rgb(cloth) * (1.35 if s < 0 else 0.7)
        c.shape([(X(63), 86), (X(66), 90), (X(56), 112), (X(50.5), 122), (X(53), 106), (X(60), 90)], tone, smooth=False, blur=0.15)
        if dress == "marina":
            c.shape([(X(76), 92), (X(88), 96.5), (X(87), 101), (X(74), 96)], rgb(trim) * (1.0 if s < 0 else 0.5), smooth=False, blur=0.2)
            for k in range(2):
                c.shape([(X(78 + 4 * k), 92.8 + 1.5 * k), (X(79.4 + 4 * k), 93.3 + 1.5 * k), (X(78 + 4 * k), 97.4 + 1.5 * k), (X(76.6 + 4 * k), 96.9 + 1.5 * k)], "#1a2a42", smooth=False)
    if dress == "marina":
        for k, col in enumerate(("#3f7fb0", "#c84a3c", "#dcb35a")):
            c.shape([(29 + 4 * k, 107), (32.6 + 4 * k, 107), (32.6 + 4 * k, 109.4), (29 + 4 * k, 109.4)], col, smooth=False, blur=0.12, alpha=0.9)
    if dress == "vorn":
        c.shape([(38, 89), (45, 94), (43, 99), (35, 94)], trim, smooth=False, blur=0.2)

    # Orejas y cara.
    c.dy = 0.0
    for s in (1, -1):
        X = lambda x: 50 + s * (x - 50)
        c.shape([(X(64), 43), (X(67.5), 42), (X(67), 50), (X(64), 54)], lit * 0.85 if s < 0 else dark * 0.8, blur=0.25)
    w = 15.2 * (0.95 if woman else 1.0)
    face = mirror([(50, 22), (50 - w * 0.75, 25), (50 - w, 36), (50 - w * 0.99, 47), (50 - w * 0.86 * j, 57), (50 - w * 0.56 * j, 65.5), (50 - w * 0.24 * j, 69.5)])
    mf = c.shape(face, lit)
    # Modelado: frente y pómulo al sol, media cara en sombra.
    c.shape([(38, 26), (50, 25), (47, 34), (37, 35)], lit * 1.14, blur=2.2, inside=mf, alpha=0.8)
    c.shape([(36, 46), (45, 47), (43, 54), (37, 54)], lit * 1.16, blur=1.8, inside=mf, alpha=0.75)
    shade = [(55, 20), (54, 33), (51.6, 39), (52.4, 46), (54.6, 52), (52.4, 55.5), (55, 60), (53.5, 65), (55, 72), (72, 72), (72, 20)]
    c.shape(shade, dark, blur=0.9, inside=mf, alpha=0.93)
    c.shape([(60, 47), (64, 45), (63, 54), (58, 60)], dark * 1.5, blur=1.6, inside=mf, alpha=0.55)
    c.shape([(36, 55), (42, 60), (45, 70), (32, 70)], dark * 1.25, blur=2.2, inside=mf, alpha=0.5)

    # Ojos.
    for s in (1, -1):
        X = lambda x: 50 + s * (x - 50)
        deep = dark * (0.8 if s < 0 else 0.5)
        c.shape([(X(53), 41), (X(58), 39.4), (X(63), 41.5), (X(62), 46), (X(56), 46.5), (X(53), 44.5)], deep, blur=1.0, inside=mf, alpha=0.62)
        eye = c.mask([(X(54), 43.9), (X(57.4), 42.1), (X(61.2), 43.5), (X(57.6), 44.9)], 0.12)
        c.put(eye, "#bdb8b0" if s < 0 else "#6f6967")
        c.shape([(X(56.4), 42), (X(58.6), 42), (X(58.8), 44.6), (X(56.4), 44.8)], "#1c1512", inside=eye, blur=0.12)
        c.shape([(X(53.6), 43.4), (X(57.4), 41.4), (X(61.8), 43.2), (X(57.4), 42.3)], "#120c0c", blur=0.14, alpha=0.95 if woman else 0.75)
        thick = 0.85 if woman else 1.35
        c.shape([(X(52.8), 39.6), (X(57), 37.2), (X(62.4), 38.8), (X(57), 37.2 + thick)], hair * 0.7 if p["hair"] not in ("blanco", "gris") else hair * 0.6, blur=0.25, alpha=0.95)
        if age > 0.4:
            c.shape([(X(54), 47.4), (X(58), 48.6), (X(61.5), 47), (X(58), 49.1)], dark, blur=0.35, alpha=0.6 * age)
    # Nariz y boca.
    c.shape([(48.2, 40), (49.8, 40), (50.4, 51), (48.2, 52.6)], lit * 1.2, blur=0.7, alpha=0.6)
    c.shape([(50.2, 41), (51.6, 46), (54.2, 52.4), (51, 54.2), (47, 53.4), (50, 52.2)], dark * 0.72, blur=0.45, alpha=0.75)
    lip = rgb("#9c4a42") if woman else dark * 1.25
    c.shape([(44.6, 59), (48.4, 57.7), (50, 58.2), (51.6, 57.7), (55.4, 59), (50, 59.6)], lip * 0.8, blur=0.2, alpha=0.9)
    c.shape([(45.4, 59.5), (50, 60), (54.8, 59.5), (50, 62)], lip * (1.2 if woman else 1.1), blur=0.35, alpha=0.8 if woman else 0.5)
    c.shape([(44.4, 59), (50, 59.2), (55.8, 59), (50, 59.9)], "#2a1210", blur=0.12, alpha=0.85)
    c.shape([(46, 63.2), (50, 64.2), (54, 63.2), (50, 65)], dark, blur=0.6, alpha=0.5)
    if age > 0.45:
        for s in (1, -1):
            X = lambda x: 50 + s * (x - 50)
            c.shape([(X(54.5), 52), (X(57.6), 57), (X(57), 61), (X(56.4), 57)], dark * 0.9, blur=0.4, alpha=0.7 * age)
        c.shape([(42, 31.5), (50, 30.8), (58, 31.5), (50, 31.5)], dark, blur=0.3, alpha=0.6 * age, inside=mf)
    if p.get("beard"):
        chin = mirror([(50, 56.2), (45, 56.2), (42.6, 60), (39, 55), (50 - w, 46), (50 - w * 0.95 * j, 58), (50 - w * 0.6 * j, 68), (50, 72.5)])
        mouth = c.mask([(45.5, 58), (50, 57.8), (54.5, 58), (50, 62.4)], 0.5)
        m = c.mask(chin, 0.7) * (1 - mouth * 0.9)
        c.put(m * (1 - 0.0), hair * 0.95, p["beard"] * 0.92)
        c.put(m * c.mask(shade, 1.2), hair * 0.35, p["beard"] * 0.75)

    # Pelo.
    if p["style"]:
        top = {"corto": 17.5, "atras": 15.5, "recogido": 16.5, "moño": 16}[p["style"]]
        line = {"corto": 28.5, "atras": 27, "recogido": 27.5, "moño": 27}[p["style"]]
        side = {"corto": 42, "atras": 43, "recogido": 45, "moño": 44}[p["style"]]
        part = 45 if p["style"] == "recogido" else 50
        pts = [(50, top), (39, top + 2.4), (33.4, 28), (33.6, side), (35.6, side - 2), (36.6, 34), (part - 5, line), (part, line - 1.4), (57, line), (63.4, 34), (64.4, side - 2), (66.4, side), (66.6, 28), (61, top + 2.4)]
        mh = c.shape(pts, hair)
        c.shape([(54, 12), (56, 30), (70, 46), (72, 12)], hair * 0.35, blur=2, inside=mh, alpha=0.9)
        for k in range(7):
            x = 37 + k * 2.6
            c.shape([(x, top + 3.4), (x + 0.5, top + 3.2), (x - 1.4, 27), (x - 1.8, 27)], np.clip(hair * 1.9 + 0.05, 0, 1), blur=0.25, inside=mh, alpha=0.4)
    if p.get("cap"):
        crown = mirror([(50, 6.5), (34, 9), (26.5, 16), (31, 23.5), (50, 24.5)])
        mc = c.shape(crown, "#e6ebee")
        c.shape([(52, 4), (56, 26), (80, 26), (80, 4)], "#5d7286", blur=3, inside=mc, alpha=0.9)
        band = [(33.2, 21), (50, 22.6), (66.8, 21), (66.6, 28.4), (50, 30.4), (33.4, 28.4)]
        mbd = c.shape(band, "#111a28", smooth=False, blur=0.15)
        c.shape([(33.4, 26.6), (50, 28.6), (66.6, 26.6), (66.6, 28.2), (50, 30.2), (33.4, 28.2)], trim, smooth=False, blur=0.15, inside=mbd)
        c.shape([(50, 13.5), (53.6, 18), (52.4, 24), (50, 26), (47.6, 24), (46.4, 18)], trim, blur=0.2)
        c.shape([(50, 16), (51.6, 19.6), (50, 23), (48.4, 19.6)], "#23344c", blur=0.2)
        # Visera y la sombra que echa sobre los ojos.
        c.shape(mirror([(50, 31), (40, 31), (33.6, 32), (34, 38), (42, 40.6), (50, 41.4)]), dark * 0.5, blur=1.3, inside=mf, alpha=0.62)
        mv = c.shape(mirror([(50, 29.6), (40, 29.2), (33.2, 27.6), (33.8, 32), (41, 35), (50, 35.8)]), "#0c1119")
        c.shape([(35.6, 30), (42, 32), (48, 32.8), (42, 33)], "#7d93a8", blur=0.5, inside=mv, alpha=0.8)

    # Contraluces: frío a la derecha, cálido a la izquierda.
    who = np.clip(mf + mb + mn, 0, 1)
    if p["style"] and "mh" in locals():
        who = np.clip(who + mh, 0, 1)
    if p.get("cap"):
        who = np.clip(who + mc + mbd + mv, 0, 1)
    cool = {"puente": "#8fd0ea", "ministerio": "#f2c98a", "vorn": "#ff8d5c"}[p.get("bg", "puente")]
    if p.get("silhouette"):
        c.put(who, "#0a1420", 0.93)
    c.rim(who, cool, 1, 1.5, 0.95)
    c.rim(who, "#ffd9a8", -1, 0.8, 0.3)

    # Pincel: el detalle fino se alisa por manchas, y un grano leve lo une todo.
    im = np.clip(c.img, 0, 1)
    im = np.dstack([median_filter(im[..., k], size=7) for k in range(3)])
    r = np.random.default_rng(seed)
    stroke = gaussian_filter(r.normal(size=im.shape[:2]), (2.2, 5))
    im = im * (1 + 0.05 * (stroke / stroke.std())[..., None] * 0.6)
    v, u = np.mgrid[-1 : 1 : H * K * 1j, -1 : 1 : W * K * 1j]
    im *= (1 - 0.35 * np.clip((u**2 + v**2) / 2, 0, 1) ** 1.5)[..., None]
    im = np.clip(0.46 + (im - 0.46) * 1.1, 0, 1)
    out = Image.fromarray((im * 255).astype(np.uint8)).crop((11 * K, 3 * K, 89 * K, int(96.6 * K))).resize((320, 384), Image.LANCZOS)
    OUT.mkdir(parents=True, exist_ok=True)
    out.save(OUT / f"{name}.webp", quality=86, method=6)


if __name__ == "__main__":
    for n in sys.argv[1:] or PEOPLE:
        portrait(n, PEOPLE[n])
        print(n, flush=True)
