"""Descarga los datos reales de una zona: relieve, fondo marino, calles y lugares.

Uso: python fetch.py ZONA CARPETA_DE_DATOS
Fuentes: Terrain Tiles (AWS Open Data) y Overture Maps / OpenStreetMap (ODbL).
"""
import io
import json
import math
import re
import sys
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np
import pyarrow.parquet as pq
from PIL import Image

sys.path.insert(0, str(Path(__file__).parent))
from zones import ZONES  # noqa: E402

ZOOM = 11
S3 = "https://overturemaps-us-west-2.s3.amazonaws.com/"
RELEASE = "2026-12-16.0"
ROADS = ["motorway", "trunk", "primary", "secondary", "tertiary", "residential", "unclassified", "living_street"]


def get(url, rng=None, tries=4):
    for k in range(tries):
        try:
            r = urllib.request.Request(url, headers={"Range": f"bytes={rng[0]}-{rng[1]}"} if rng else {})
            return urllib.request.urlopen(r, timeout=60).read()
        except Exception:
            if k == tries - 1:
                raise


def tile_xy(lon, lat):
    n = 2**ZOOM
    return (lon + 180) / 360 * n, (1 - math.asinh(math.tan(math.radians(lat))) / math.pi) / 2 * n


def dem(box, out):
    x0, y0 = tile_xy(box[0], box[3])
    x1, y1 = tile_xy(box[2], box[1])
    X, Y = range(int(x0), int(x1) + 1), range(int(y0), int(y1) + 1)
    full = np.zeros((len(Y) * 256, len(X) * 256), np.float32)

    def one(p):
        x, y = p
        raw = get(f"https://elevation-tiles-prod.s3.amazonaws.com/terrarium/{ZOOM}/{x}/{y}.png")
        a = np.asarray(Image.open(io.BytesIO(raw)).convert("RGB")).astype(np.float32)
        full[(y - Y[0]) * 256 : (y - Y[0] + 1) * 256, (x - X[0]) * 256 : (x - X[0] + 1) * 256] = a[..., 0] * 256 + a[..., 1] + a[..., 2] / 256 - 32768

    with ThreadPoolExecutor(24) as ex:
        list(ex.map(one, [(x, y) for x in X for y in Y]))
    a, b = round((x0 - X[0]) * 256), round((y0 - Y[0]) * 256)
    full = full[b : b + round((y1 - y0) * 256), a : a + round((x1 - x0) * 256)]
    np.save(out / "dem.npy", full)
    print("relieve", full.shape, full.min(), full.max(), flush=True)


class Remote(io.RawIOBase):
    """Fichero remoto leído por rangos: solo se bajan los bloques necesarios."""

    def __init__(self, url, size):
        self.url, self.size, self.pos = url, size, 0

    def seekable(self):
        return True

    def readable(self):
        return True

    def seek(self, o, w=0):
        self.pos = o if w == 0 else (self.pos + o if w == 1 else self.size + o)
        return self.pos

    def tell(self):
        return self.pos

    def read(self, n=-1):
        n = self.size - self.pos if n < 0 else min(n, self.size - self.pos)
        if n <= 0:
            return b""
        d = get(self.url, (self.pos, self.pos + n - 1))
        self.pos += len(d)
        return d


def overture(prefix, box, columns):
    """Filas de Overture dentro de la caja, usando las estadísticas de cada bloque."""
    files, token = [], ""
    while True:
        page = get(f"{S3}?list-type=2&prefix=release/{RELEASE}/{prefix}{token}").decode()
        files += re.findall(r"<Key>([^<]+\.parquet)</Key>.*?<Size>(\d+)</Size>", page)
        m = re.search(r"<NextContinuationToken>([^<]+)<", page)
        if not m:
            break
        token = "&continuation-token=" + urllib.request.quote(m[1], safe="")

    def scan(f):
        pf = pq.ParquetFile(Remote(S3 + f[0], int(f[1])))
        md, hits = pf.metadata, []
        idx = {md.schema.column(i).path: i for i in range(md.num_columns)}
        for g in range(md.num_row_groups):
            st = lambda c: md.row_group(g).column(idx["bbox." + c]).statistics
            if st("xmin").min < box[2] and st("xmax").max > box[0] and st("ymin").min < box[3] and st("ymax").max > box[1]:
                hits.append((f, g))
        return hits

    with ThreadPoolExecutor(24) as ex:
        groups = [h for hs in ex.map(scan, files) for h in hs]
    print(prefix, len(files), "ficheros,", len(groups), "bloques", flush=True)

    def read(fg):
        f, g = fg
        rows = pq.ParquetFile(Remote(S3 + f[0], int(f[1]))).read_row_group(g, columns=columns).to_pylist()
        return [r for r in rows if r["bbox"]["xmin"] < box[2] and r["bbox"]["xmax"] > box[0] and r["bbox"]["ymin"] < box[3] and r["bbox"]["ymax"] > box[1]]

    with ThreadPoolExecutor(8) as ex:
        return [r for rs in ex.map(read, groups) for r in rs]


def roads(box, out):
    import shapely

    rows = overture("theme=transportation/type=segment/", box, ["geometry", "class", "bbox"])
    data = [[ROADS.index(r["class"]), np.round(shapely.get_coordinates(shapely.from_wkb(r["geometry"])), 5).tolist()] for r in rows if r["class"] in ROADS]
    (out / "roads.json").write_text(json.dumps(data))
    print("calles", len(data), flush=True)


def land(box, out):
    """Polígonos de tierra (línea de costa e islas)."""
    import shapely

    rows = overture("theme=base/type=land/", box, ["geometry", "subtype", "class", "bbox"])
    data = []
    for r in rows:
        if r["subtype"] == "land":
            for g in shapely.get_parts(shapely.from_wkb(r["geometry"])):
                if g.geom_type == "Polygon":
                    data.append([np.round(shapely.get_coordinates(x), 5).tolist() for x in [g.exterior, *g.interiors]])
    (out / "land.json").write_text(json.dumps(data))
    print("costa", len(data), "polígonos", flush=True)


if __name__ == "__main__":
    zone, out = ZONES[sys.argv[1]], Path(sys.argv[2])
    out.mkdir(parents=True, exist_ok=True)
    what = sys.argv[3:] or ["dem", "roads", "land"]
    for w in what:
        {"dem": dem, "roads": roads, "land": land}[w](zone["box"], out)
