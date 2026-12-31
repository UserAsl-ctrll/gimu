"""Dibuja el mapa estratégico: cartel en azul, blanco y oro.

Uso: python render_map.py ZONA CARPETA_DE_DATOS
Salida: assets/theater/ZONA.webp
"""
import math
import sys
from pathlib import Path

import numpy as np
import shapely
from PIL import Image
from scipy.ndimage import distance_transform_edt, gaussian_filter

sys.path.insert(0, str(Path(__file__).parent))
from geo import ROOT, Frame, Pen, faceted, font, grain, rgb, schematic  # noqa: E402
from zones import ZONES  # noqa: E402

W, MARGIN = 4096, 96
NAVY, LAND, GOLD, DOT = rgb("#232b62"), rgb("#f2edf3"), rgb("#c9a56b"), rgb("#a3aedb")


def frame(zone):
    """La carta sin márgenes. export.py usa la misma para colocar todo encima."""
    return Frame(zone["box"], W - 2 * MARGIN)


def icon(d, kind, x, y, s, c, w=3.2):
    q = lambda *pts: [(x + a * s, y + b * s) for a, b in pts]
    if kind == "peak":
        d.path(q((-1, 0.6), (-0.25, -0.7), (0.15, -0.05), (0.4, -0.4), (1, 0.6)), c, w)
        d.path(q((-0.25, -0.7), (-0.32, -0.15), (-0.12, 0.05)), c, w * 0.8)
    elif kind == "palm":
        d.path(q((0, 0.9), (0.06, 0.2), (0, -0.35)), c, w)
        for a, b in ((-0.75, -0.25), (-0.5, -0.85), (0.5, -0.85), (0.75, -0.25)):
            d.path(q((0, -0.35), (a * 0.55, b - 0.12), (a, b + 0.12)), c, w)
    elif kind == "tent":
        d.path(q((-0.9, 0.6), (0.08, -0.75)), c, w)
        d.path(q((-0.08, -0.75), (0.9, 0.6), (-0.9, 0.6)), c, w)
        d.path(q((-0.28, 0.6), (0, -0.1), (0.28, 0.6)), c, w)
    elif kind == "dune":
        for a, b in ((-0.6, -0.2), (0, 0.15), (0.6, -0.25), (-0.3, 0.6), (0.4, 0.65)):
            d.path(q((a, b), (a + 0.08, b + 0.28)), c, w)
    elif kind == "wave":
        for dx, dy in ((0, 0), (0.55, 0.8)):
            pts = [(-1.6 + dx + i * 0.05, dy - abs(math.sin((i * 0.05) * math.pi / 0.64)) * 0.26) for i in range(65)]
            d.path(q(*pts), c, w * 0.85)


def coast(zone, f, data):
    """La costa facetada que comparten el mapa, las ciudades y el combate."""
    land = f.land(data)
    # las islas con nombre se conservan aunque sean pequeñas, algo aumentadas
    extra = []
    for p in zone["places"]:
        if p[3] != "island":
            continue
        for g in shapely.get_parts(land.intersection(shapely.Point(*f.xy(p[1], p[2])).buffer(46))):
            if g.geom_type == "Polygon" and 60 < g.area < 2600:
                extra.append(shapely.affinity.scale(g, 1.45, 1.45).buffer(3).simplify(3.5))
    return shapely.union_all([faceted(land, 4.2, 420), *extra])


def main(name, data):
    z = ZONES[name]
    f = frame(z)
    H = f.h + 2 * MARGIN
    k = Pen.K
    im = Image.new("RGB", (W * k, H * k), NAVY)
    d = Pen(im)
    move = lambda g: shapely.transform(g, lambda a: a + MARGIN)
    base = move(coast(z, f, data).intersection(shapely.box(0, 0, f.w, f.h)))

    # retícula cada medio grado; de trazos, los cuartos
    x0, y0, x1, y1 = MARGIN, MARGIN, W - MARGIN, H - MARGIN
    w, s, e, n = z["box"]
    grid = tuple(int(a * 0.7 + b * 0.3) for a, b in zip(GOLD, NAVY))
    for i in range(math.ceil(w * 2), math.floor(e * 2) + 1):
        x = MARGIN + float(f.xy(i / 2, n)[0])
        d.path([(x, y0), (x, y1)], grid, 2)
    for i in range(math.ceil(s * 4), math.floor(n * 4) + 1):
        y = MARGIN + float(f.xy(w, i / 4)[1])
        if i % 2 == 0:
            d.path([(x0, y), (x1, y)], grid, 2)
        elif i % 4 == 1:
            for a in np.arange(x0, x1, 34):
                d.path([(a, y), (min(a + 20, x1), y)], grid, 1.6)

    # trama de puntos junto a la costa
    mask = Image.new("L", (W, H), 0)
    Pen.K = 1
    Pen(mask).geom(base, 255, 0)
    Pen.K = k
    on = np.asarray(mask) > 0
    dist = distance_transform_edt(~on)
    step = 11.0
    for j, y in enumerate(np.arange(y0 + 4, y1, step * 0.866)):
        for x in np.arange(x0 + 4 + (j % 2) * step / 2, x1, step):
            if 5 < dist[int(y), int(x)] < 47:
                d.dot(x, y, 2.3, DOT)

    d.geom(base, LAND, NAVY)
    inner = tuple(int(a * 0.72 + b * 0.28) for a, b in zip(LAND, NAVY))
    inside = base.buffer(-14)
    for line in schematic(f.roads(data, {0, 1}), 34, 1.2):
        g = shapely.LineString(line + MARGIN).intersection(inside)
        for part in shapely.get_parts(g):
            if part.geom_type == "LineString" and part.length > 30:
                d.path(shapely.get_coordinates(part), inner, 3)

    # iconos: montañas donde las hay, jaimas en la arena, palmeras en la costa
    r = np.random.default_rng(11)
    z_dem = np.zeros((H, W), np.float32)
    z_dem[MARGIN:-MARGIN, MARGIN:-MARGIN] = f.dem(data, z["box"])
    high = gaussian_filter(z_dem, 18)
    deep = distance_transform_edt(on)
    busy = [(float(a) + MARGIN, float(b) + MARGIN, 150) for a, b in (f.xy(p[1], p[2]) for p in z["places"])]
    spots, tries = [], 0
    while len(spots) < 190 and tries < 9000:
        tries += 1
        x, y = r.uniform(x0 + 70, x1 - 70), r.uniform(y0 + 70, y1 - 70)
        if deep[int(y), int(x)] < 48 or any(math.hypot(x - a, y - b) < c for a, b, c in busy):
            continue
        h = high[int(y), int(x)]
        kind = "peak" if h > 330 else (r.choice(["tent", "dune", "dune", "palm"]) if y > H * 0.55 and x < W * 0.62 else r.choice(["palm", "palm", "dune"]))
        if kind != "peak" and r.random() < 0.55:
            continue
        gap = 92 if kind == "peak" else 120
        busy.append((x, y, gap))
        spots.append((kind, x, y))
    for kind, x, y in spots:
        icon(d, kind, x, y, {"peak": 34, "palm": 24, "tent": 25, "dune": 24}[kind], NAVY)
    busy += [(float(a) + MARGIN, float(b) + MARGIN, 260) for a, b in (f.xy(t[1], t[2]) for t in z["seas"])]
    waves = 0
    while waves < 9:
        x, y = r.uniform(x0 + 120, x1 - 120), r.uniform(y0 + 120, y1 - 120)
        if dist[int(y), int(x)] > 120 and all(math.hypot(x - a, y - b) > c + 160 for a, b, c in busy):
            icon(d, "wave", x, y, 34, LAND)
            busy.append((x, y, 330))
            waves += 1

    for rows, lon, lat, size in z["seas"]:
        x, y = (float(v) + MARGIN for v in f.xy(lon, lat))
        fo = font(size * k)
        for i, row in enumerate(rows):
            gap = size * 0.13 * k
            total = sum(fo.getlength(c) + gap for c in row) - gap
            cx = x * k - total / 2
            for c in row:
                d.text((cx, (y + i * size * 1.08) * k), c, font=fo, fill=GOLD, anchor="ls")
                cx += fo.getlength(c) + gap

    # marco
    im.paste(NAVY, (0, 0, W * k, MARGIN * k)), im.paste(NAVY, (0, (H - MARGIN) * k, W * k, H * k))
    im.paste(NAVY, (0, 0, MARGIN * k, H * k)), im.paste(NAVY, ((W - MARGIN) * k, 0, W * k, H * k))
    d.path([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], GOLD, 3, closed=True)
    d.path([(x0 - 14, y0 - 14), (x1 + 14, y0 - 14), (x1 + 14, y1 + 14), (x0 - 14, y1 + 14)], GOLD, 1.6, closed=True)
    small = font(23 * k)
    dm = lambda v, a: f"{int(v)}° {round((v % 1) * 60):02d}′ {a}"
    for i in range(math.ceil(w * 2), math.floor(e * 2) + 1):
        x = (MARGIN + float(f.xy(i / 2, n)[0])) * k
        d.text((x, (y0 - 34) * k), dm(i / 2, "E"), font=small, fill=GOLD, anchor="ms")
    d.text((x0 * k, (y1 + 58) * k), z["title"], font=font(30 * k), fill=GOLD, anchor="ls")
    credit = "COSTA Y CARRETERAS © COLABORADORES DE OPENSTREETMAP, VÍA OVERTURE MAPS (ODBL). NO APTO PARA NAVEGAR."
    d.text((x1 * k, (y1 + 56) * k), credit, font=font(18 * k, 400), fill=GOLD, anchor="rs")

    im = grain(im.resize((W, H), Image.LANCZOS), 1.7)
    out = ROOT / "assets/theater"
    out.mkdir(parents=True, exist_ok=True)
    im.save(out / f"{name}.webp", quality=88, method=4)
    print(im.size, (out / f"{name}.webp").stat().st_size // 1024, "KB")


if __name__ == "__main__":
    main(sys.argv[1], Path(sys.argv[2]))
