"""Escribe assets/theater/ZONA.json: lugares, regiones y mar navegable.

Uso: python export.py ZONA CARPETA_DE_DATOS   (después de render_map.py y cities.py)
"""
import base64
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).parent))
from cities import KM, region_frame  # noqa: E402
from cities import W as TILE  # noqa: E402
from geo import ROOT, Pen, merc  # noqa: E402
from render_map import MARGIN, W, coast, frame  # noqa: E402
from zones import ZONES  # noqa: E402

CELL = 16  # píxeles del mapa por casilla
FIELD, STEP = (9000, 6000), 75  # campo de batalla y su casilla


def grid(mask, cell):
    """Máscara de tierra a casillas de un bit."""
    rows, cols = mask.shape
    return dict(cell=cell, cols=cols, rows=rows, bits=base64.b64encode(np.packbits(mask.ravel())).decode())


def crop(rid):
    """Parte de la ficha que no está vacía, en fracciones."""
    im = Image.open(ROOT / f"assets/theater/regions/{rid}_card.webp")
    x0, y0, x1, y1 = im.getchannel("A").point(lambda v: 255 * (v > 40)).getbbox()
    w, h = im.size
    return [round(v, 4) for v in (max(0, x0 / w - 0.02), max(0, y0 / h - 0.03), min(1, x1 / w + 0.02), min(1, y1 / h + 0.03))]


def main(name, data):
    z = ZONES[name]
    f = frame(z)
    H = f.h + 2 * MARGIN
    im = Image.new("L", (W, H), 255)  # fuera del marco no se navega
    Pen.K = 1
    d = Pen(im)
    d.rectangle([MARGIN, MARGIN, W - MARGIN, H - MARGIN], fill=0)
    inner = Image.new("L", (f.w, f.h), 0)
    Pen(inner).geom(coast(z, f, data), 255, 0)
    im.paste(inner, (MARGIN, MARGIN))
    a = np.asarray(im)[: H // CELL * CELL, : W // CELL * CELL].astype(float) / 255
    sea = a.reshape(H // CELL, CELL, W // CELL, CELL).mean((1, 3)) > 0.3
    at = lambda lon, lat: [round(float(v) + MARGIN, 1) for v in f.xy(lon, lat)]
    regions = {}
    for rid, r in z["regions"].items():
        rf = region_frame(r)
        tile = np.asarray(Image.open(ROOT / f"assets/theater/regions/{rid}.webp").convert("RGBA").getchannel("A").resize((FIELD[0] // STEP * 8, FIELD[1] // STEP * 8), Image.BOX))
        solid = (tile > 170).reshape(FIELD[1] // STEP, 8, FIELD[0] // STEP, 8).mean((1, 3)) > 0.3
        unit = lambda lon, lat: [round(float(v) * FIELD[0] / TILE) for v in rf.xy(lon, lat)]
        x0, y0 = at(rf.box[0], rf.box[3])
        x1, y1 = at(rf.box[2], rf.box[1])
        regions[rid] = dict(
            rect=[x0, y0, x1, y1], land=grid(solid, STEP),
            city=at(*r["city"]) if r["city"] else None,
            port=at(*r["port"][:2]) if r["port"] else None,
            crop=crop(rid) if r["city"] and r["port"] else None,
            sites=[[k, *unit(lon, lat)] for k, lon, lat in r["sites"]],
        )
    doc = dict(
        name=z["name"], image=f"assets/theater/{name}.webp", width=W, height=H, kmPerPixel=round(f.km_px, 5), start=at(*z["start"]),
        geo=[z["box"][0], float(merc(z["box"][3])), f.w / (z["box"][2] - z["box"][0]), f.h / float(merc(z["box"][3]) - merc(z["box"][1])), MARGIN],
        places=[dict(name=p[0], at=at(p[1], p[2]), kind=p[3], rank=p[4], side=p[5]) for p in z["places"]],
        seas=[dict(rows=t[0], at=at(t[1], t[2]), size=t[3]) for t in z["seas"]],
        sea=grid(sea, CELL), field=list(FIELD), regions=regions,
    )
    out = ROOT / "assets/theater" / f"{name}.json"
    out.write_text(json.dumps(doc, ensure_ascii=False, separators=(",", ":")))
    print("regiones", len(regions), "lugares", len(z["places"]), out.stat().st_size // 1024, "KB,", KM, "km por región")


if __name__ == "__main__":
    main(sys.argv[1], Path(sys.argv[2]))
