"""Datos geográficos de una zona proyectados a píxeles, y su versión esquemática."""
import base64
import json
import math
import struct
from collections import defaultdict
from pathlib import Path

import numpy as np
import shapely
from PIL import Image, ImageDraw, ImageFont

Image.MAX_IMAGE_PIXELS = None
ROOT = Path(__file__).parent.parent.parent
FONT = ROOT / "assets/fonts/JosefinSans.ttf"

merc = lambda lat: np.arcsinh(np.tan(np.radians(lat)))


def rgb(h):
    return tuple(int(h[i : i + 2], 16) for i in (1, 3, 5))


def font(size, weight=600):
    f = ImageFont.truetype(str(FONT), size)
    f.set_variation_by_axes([weight])
    return f


class Frame:
    """Ventana geográfica (oeste, sur, este, norte) dibujada con `width` píxeles."""

    def __init__(self, box, width):
        w, s, e, n = self.box = box
        self.w = width
        self.h = round(width * (merc(n) - merc(s)) / math.radians(e - w))
        self.km_px = math.cos(math.radians((s + n) / 2)) * 111.32 * (e - w) / width

    @classmethod
    def around(cls, lon, lat, km_wide, aspect, width):
        dx = km_wide / 2 / (111.32 * math.cos(math.radians(lat)))
        dy = km_wide / aspect / 2 / 110.57
        f = cls((lon - dx, lat - dy, lon + dx, lat + dy), width)
        f.h = round(width / aspect)
        return f

    def xy(self, lon, lat):
        w, s, e, n = self.box
        return (np.asarray(lon) - w) / (e - w) * self.w, (merc(n) - merc(np.asarray(lat))) / (merc(n) - merc(s)) * self.h

    def project(self, coords):
        a = np.asarray(coords, float)
        return np.stack(self.xy(a[:, 0], a[:, 1]), 1)

    def land(self, data, pad=200):
        """Tierra como una sola geometría, en píxeles."""
        window = shapely.box(-pad, -pad, self.w + pad, self.h + pad)
        parts = []
        for poly in json.loads((data / "land.json").read_text()):
            if len(poly[0]) > 3:
                g = shapely.Polygon(self.project(poly[0]), [self.project(r) for r in poly[1:] if len(r) > 3])
                if g.intersects(window):
                    parts.append(shapely.make_valid(g).intersection(window))
        return shapely.union_all(parts)

    def dem(self, data, zone_box):
        """Altura en metros sobre la ventana."""
        from scipy.ndimage import map_coordinates

        raw = np.load(data / "dem.npy", mmap_mode="r")
        zone = Frame(zone_box, raw.shape[1])
        zone.h = raw.shape[0]
        w, s, e, n = self.box
        x0, y0 = zone.xy(w, n)
        x1, y1 = zone.xy(e, s)
        a = np.array(raw[max(0, int(y0) - 2) : int(y1) + 3, max(0, int(x0) - 2) : int(x1) + 3])
        yy, xx = np.mgrid[0 : self.h, 0 : self.w].astype(np.float32)
        oy, ox = max(0, int(y0) - 2), max(0, int(x0) - 2)
        return map_coordinates(a, [y0 - oy + yy * (y1 - y0) / self.h, x0 - ox + xx * (x1 - x0) / self.w], order=1, mode="nearest")

    def roads(self, data, classes, pad=200):
        out = []
        for cls, pts in json.loads((data / "roads.json").read_text()):
            if cls in classes and len(pts) > 1:
                p = self.project(pts)
                if p[:, 0].max() > -pad and p[:, 0].min() < self.w + pad and p[:, 1].max() > -pad and p[:, 1].min() < self.h + pad:
                    out.append(p)
        return out


def polygons(g):
    return [p for p in shapely.get_parts(g) if p.geom_type == "Polygon" and p.area > 0]


def faceted(land, tolerance, min_area):
    """Costa angulosa de cartel: sin ruido, con pocos vértices."""
    g = land.buffer(tolerance * 0.5).buffer(-tolerance * 0.9).buffer(tolerance * 0.4)
    big = shapely.union_all([p for p in polygons(g) if p.area >= min_area])
    holes = lambda p: shapely.Polygon(p.exterior, [r for r in p.interiors if shapely.Polygon(r).area > min_area * 2])
    return shapely.union_all([shapely.make_valid(holes(p)) for p in polygons(big.simplify(tolerance))])


def schematic(lines, cell, tolerance=1.3, min_len=3):
    """Red de carreteras a 45°: agrupa las reales en una rejilla y endereza cada tramo."""
    weight = defaultdict(int)
    for p in lines:
        seg = np.hypot(*np.diff(p, axis=0).T)
        n = np.maximum(1, (seg / (cell * 0.35)).astype(int))
        dense = np.vstack([p[i] + (p[i + 1] - p[i]) * (np.arange(n[i]) / n[i])[:, None] for i in range(len(seg))] + [p[-1:]])
        cells = np.round(dense / cell).astype(int)
        prev = None
        for c in map(tuple, cells.tolist()):
            if prev and c != prev and max(abs(c[0] - prev[0]), abs(c[1] - prev[1])) == 1:
                weight[tuple(sorted((prev, c)))] += 1
            prev = c
    adj = defaultdict(set)
    for a, b in weight:
        adj[a].add(b)
        adj[b].add(a)
    key = lambda a, b: tuple(sorted((a, b)))

    def cut(a, b):
        adj[a].discard(b)
        adj[b].discard(a)

    # quita ciclos mínimos: donde van varias paralelas queda una
    for _ in range(3):
        for a, b in sorted(weight, key=weight.get):
            if b not in adj[a]:
                continue
            seen, front = {a}, [a]
            for _ in range(5):
                front = [y for x in front for y in adj[x] if y not in seen and not (x == a and y == b)]
                seen.update(front)
            if b in seen:
                cut(a, b)
    # poda ramales cortos
    for _ in range(min_len):
        for a in [k for k, v in adj.items() if len(v) == 1]:
            for b in list(adj[a]):
                if len(adj[b]) > 2:
                    cut(a, b)
    # fuera los trozos sueltos
    left = set(adj)
    while left:
        group, front = set(), [left.pop()]
        while front:
            x = front.pop()
            group.add(x)
            front += [y for y in adj[x] if y not in group]
        left -= group
        if len(group) < 9:
            for a in group:
                adj[a].clear()
    chains, used = [], set()
    nodes = [k for k, v in adj.items() if v and len(v) != 2]
    for a in nodes:
        for b in adj[a]:
            if key(a, b) in used:
                continue
            chain = [a, b]
            used.add(key(a, b))
            while len(adj[chain[-1]]) == 2:
                nxt = next(x for x in adj[chain[-1]] if x != chain[-2])
                if key(chain[-1], nxt) in used:
                    break
                used.add(key(chain[-1], nxt))
                chain.append(nxt)
            if len(chain) > min_len or min(len(adj[chain[0]]), len(adj[chain[-1]])) > 1:
                chains.append(octilinear(np.array(chain, float), tolerance) * cell)
    return chains


def octilinear(c, tolerance):
    """Rehace una cadena con tramos largos horizontales, verticales o a 45°."""
    base = shapely.LineString(c)
    v = shapely.get_coordinates(base.simplify(tolerance))
    out = [v[0]]
    for a, b in zip(v, v[1:]):
        d = b - a
        m = min(abs(d))
        diag = np.sign(d) * m
        options = [a + diag, b - diag]
        out.append(min(options, key=lambda q: base.distance(shapely.Point(q))))
        out.append(b)
    keep = [out[0]]
    for p in out[1:]:
        if np.hypot(*(p - keep[-1])) > 1e-6:
            keep.append(p)
    return np.array(keep)


def grain(im, amount, seed=3):
    """Grano de papel impreso."""
    a = np.asarray(im).astype(np.float32)
    r = np.random.default_rng(seed)
    n = r.standard_normal(a.shape[:2]).astype(np.float32)
    n = n + np.asarray(Image.fromarray(r.standard_normal((a.shape[0] // 3, a.shape[1] // 3)).astype(np.float32)).resize((a.shape[1], a.shape[0]), Image.BICUBIC))
    a[..., :3] += (n * amount)[..., None]
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), im.mode)


class Tape:
    """Graba el dibujo como vectores. El juego lo usa al acercar, para que todo siga nítido.

    Formato (little-endian): n.º de colores u16, colores ARGB u32 y órdenes hasta el final.
    Orden: tipo u8, color u16, grosor u16 (1/8 px) y contornos u8, cada uno con n u16 y sus puntos
    i16 (1/8 px desde ORIGIN). Lo lee lib/ui/vector_art.dart.
    """

    FILL, LINE, DOTS, SEGMENTS = range(4)
    ORIGIN = 2048

    def __init__(self):
        self.colors, self.ops = {}, []

    def add(self, kind, color, rings, width=0, alpha=255):
        argb = alpha << 24 | color[0] << 16 | color[1] << 8 | color[2]
        rings = [np.clip(np.round((np.asarray(r, float)[:, :2] - self.ORIGIN) * 8), -32768, 32767).astype("<i2") for r in rings]
        if kind == self.LINE and len(rings[0]) == 2:
            kind = self.SEGMENTS
        key = (kind, self.colors.setdefault(argb, len(self.colors)), round(width * 8))
        if kind in (self.DOTS, self.SEGMENTS):  # las marcas iguales y vecinas van en una sola orden
            for op in self.ops[-3:]:
                if op[0] not in (self.DOTS, self.SEGMENTS):
                    continue
                if op[:3] == [*key] and abs(op[3][0][0] - rings[0][0]).max() < 1600 and len(op[3]) < 400:
                    op[3].append(rings[0])
                    return
        self.ops.append([*key, rings])

    def geom(self, g, color, alpha=255):
        for p in polygons(g):
            rings = [shapely.get_coordinates(r) for r in (p.exterior, *p.interiors)]
            self.add(self.FILL, color, rings[:255], alpha=alpha)

    def save(self, path):
        out = [struct.pack("<H", len(self.colors)), *(struct.pack("<I", c) for c in self.colors)]
        for kind, color, width, rings in self.ops:
            if kind in (self.DOTS, self.SEGMENTS):
                rings = [np.vstack(rings)]
            out.append(struct.pack("<BHHB", kind, color, width, len(rings)))
            out += [struct.pack("<H", len(r)) + r.tobytes() for r in rings]
        # En texto: hay servidores web que se niegan a entregar extensiones binarias que no conocen.
        path.write_text(json.dumps(base64.b64encode(b"".join(out)).decode()))


class Pen(ImageDraw.ImageDraw):
    """Dibujo a doble resolución con las coordenadas finales. Lo pintado en color también va a la cinta."""

    K = 2
    tape = None

    def _rec(self, *a, **k):
        if Pen.tape and self.mode != "L":
            Pen.tape.add(*a, **k)

    def path(self, pts, fill, width, closed=False):
        p = [(x * self.K, y * self.K) for x, y in (list(pts) + [pts[0]] if closed else pts)]
        self._rec(Tape.LINE, fill, [list(pts) + [pts[0]] if closed else pts], width)
        w = width * self.K
        self.line(p, fill=fill, width=round(w), joint="curve")
        if w > 3:
            for x, y in (p[0], p[-1]):
                self.ellipse([x - w / 2, y - w / 2, x + w / 2, y + w / 2], fill=fill)

    def shape(self, pts, fill):
        self._rec(Tape.FILL, fill, [pts])
        self.polygon([(x * self.K, y * self.K) for x, y in pts], fill=fill)

    def dot(self, x, y, r, fill):
        self._rec(Tape.DOTS, fill, [[(x, y)]], 2 * r)
        k = self.K
        self.ellipse([(x - r) * k, (y - r) * k, (x + r) * k, (y + r) * k], fill=fill)

    def geom(self, g, fill, hole):
        if Pen.tape and self.mode != "L":
            Pen.tape.geom(g, fill)
        k = self.K
        for p in polygons(g):
            self.polygon([(x * k, y * k) for x, y in shapely.get_coordinates(p.exterior)], fill=fill)
            for r in p.interiors:
                self.polygon([(x * k, y * k) for x, y in shapely.get_coordinates(r)], fill=hole)
