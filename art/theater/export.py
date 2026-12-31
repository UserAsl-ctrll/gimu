"""Escribe assets/theater/ZONA.json: lugares y rutas ya en píxeles del mapa.

Uso: python export.py ZONA CARPETA_DE_DATOS   (después de render_map.py)
Falla si una ruta toca tierra.
"""
import json
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from render_map import ROOT, SIDE, TOP, W, Sheet  # noqa: E402
from zones import ZONES  # noqa: E402


def smooth(points, step=24):
    """Catmull-Rom por todos los puntos, con muestras a distancia casi constante."""
    p = np.array([2 * np.array(points[0]) - points[1], *points, 2 * np.array(points[-1]) - points[-2]], float)
    out = []
    for a, b, c, d in zip(p, p[1:], p[2:], p[3:]):
        n = max(2, int(np.hypot(*(c - b)) / step))
        t = np.linspace(0, 1, n, endpoint=False)[:, None]
        out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t**2 + (3 * b - a - 3 * c + d) * t**3))
    return np.vstack([*out, p[-2:-1]])


if __name__ == "__main__":
    name, data = sys.argv[1], Path(sys.argv[2])
    z = ZONES[name]
    s, land = Sheet(z, data), np.load(data / "land.npy")
    lanes = []
    for i, lane in enumerate(z["lanes"]):
        pts = smooth([s.xy(*p) for p in lane])
        for x, y in pts:
            xi, yi = int(np.clip(x, 0, s.aw - 1)), int(np.clip(y, 0, s.ah - 1))
            if land[max(0, yi - 8) : yi + 9, max(0, xi - 8) : xi + 9].any():
                w, so, e, n = s.box
                sys.exit(f"la ruta {i} toca tierra cerca de lon {w + x / s.aw * (e - w):.2f}, lat ~{n - y / s.ah * (n - so):.2f}")
        lanes.append((pts + [SIDE, TOP]).round(1).tolist())
    at = lambda lon, lat: [round(s.xy(lon, lat)[0] + SIDE, 1), round(s.xy(lon, lat)[1] + TOP, 1)]
    doc = dict(
        name=z["name"], image=f"assets/theater/{name}.webp", width=W, height=s.h, kmPerPixel=round(s.km_px, 5),
        places=[dict(name=p[0], at=at(p[1], p[2]), kind=p[3], rank=p[4], side=p[5]) for p in z["places"]],
        lanes=lanes, fleet=dict(at=at(*z["fleet"][:2]), heading=z["fleet"][2]),
    )
    (ROOT / "assets/theater" / f"{name}.json").write_text(json.dumps(doc, ensure_ascii=False, separators=(",", ":")))
    print("rutas", len(lanes), "lugares", len(z["places"]))
