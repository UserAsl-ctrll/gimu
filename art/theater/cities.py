"""Dibuja ciudades, puertos y bases en miniatura: papel recortado en azul noche, carreteras a 45° y sombras duras.

Uso: python cities.py ZONA CARPETA_DE_DATOS [región ...]
Salida: assets/theater/regions/REGIÓN.webp (campo de batalla) y REGIÓN_card.webp (mapa y ficha), con el mar transparente.
REGIÓN.vec.json son los mismos trazos del campo de batalla en vectores, para acercarse sin que se emborrone.
"""
import math
import sys
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import numpy as np
import shapely
from contourpy import contour_generator
from PIL import Image
from scipy.ndimage import gaussian_filter
from shapely.affinity import affine_transform, translate

sys.path.insert(0, str(Path(__file__).parent))
from geo import ROOT, Frame, Pen, Tape, grain, polygons, rgb, schematic  # noqa: E402
from render_map import coast, frame  # noqa: E402
from zones import ZONES  # noqa: E402

W, H, KM = 4096, 2731, 36.0
# Azul noche: destaca sobre la tierra blanca del mapa. El relieve se aclara al subir.
GROUND, ROAD, INK, PALE, GOLD = rgb("#1b2356"), rgb("#090d26"), rgb("#05071a"), rgb("#b9c4ee"), rgb("#c9a56b")
RELIEF = ["#212b63", "#28336f", "#303c7c", "#39468a", "#435198", "#4f5ea6", "#5d6cb4"]
LIFT = (0.0, -0.66)  # cuánto sube en pantalla cada píxel de altura
CAST = (0.95, 0.62)  # sombra por píxel de altura


def region_frame(r):
    return Frame.around(*r["at"], KM, W / H, W)


def rect(cx, cy, w, h, a=0):
    c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
    return [(cx + x * c - y * s, cy + x * s + y * c) for x, y in ((-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2))]


def ring(cx, cy, r, n=28):
    return [(cx + r * math.cos(i * 2 * math.pi / n), cy + r * math.sin(i * 2 * math.pi / n)) for i in range(n)]


def mix(a, b, t):
    return tuple(int(x * (1 - t) + y * t) for x, y in zip(a, b))


class City:
    def __init__(self, zone, rid, data):
        self.z, self.r, self.data = zone, zone["regions"][rid], data
        self.f = region_frame(self.r)
        self.rng = np.random.default_rng(sum(map(ord, rid)))
        zf = frame(zone)
        # del píxel del mapa al de esta ventana
        x0, y0 = zf.xy(self.f.box[0], self.f.box[3])
        x1, y1 = zf.xy(self.f.box[2], self.f.box[1])
        kx, ky = W / (x1 - x0), H / (y1 - y0)
        self.land = affine_transform(coast(zone, zf, data), [kx, 0, 0, ky, -x0 * kx, -y0 * ky]).intersection(shapely.box(-60, -60, W + 60, H + 60))
        self.im = Image.new("RGBA", (W * Pen.K, H * Pen.K), (*GROUND, 0))
        self.d = Pen(self.im)
        self.solids = []  # (y, función de dibujo)
        self.shadow = []  # polígonos
        self.taken = []

    def at(self, lonlat):
        x, y = self.f.xy(lonlat[0], lonlat[1])
        return float(x), float(y)

    # ------------------------------------------------------------ volúmenes
    def prism(self, foot, h, roof="#8797d6", wall="#4c5aa2", detail=None, base=0):
        roof, wall = rgb(roof), rgb(wall)
        g = shapely.Polygon(foot)
        cx, cy = g.centroid.x, g.centroid.y
        if shapely.is_ccw(g.exterior):
            foot = foot[::-1]  # en pantalla, sentido horario
        up = lambda p, k=h: (p[0] + LIFT[0] * k, p[1] + LIFT[1] * k)
        moved = translate(g, CAST[0] * (h + base), CAST[1] * (h + base))
        self.shadow.append(shapely.union_all([g, moved]).convex_hull)

        def draw(d):
            f0 = [up(p, base) for p in foot]
            for a, b in zip(f0, f0[1:] + f0[:1]):
                nx, ny = b[1] - a[1], -(b[0] - a[0])
                # normal exterior hacia el espectador (sur)
                l = math.hypot(nx, ny) or 1
                if (nx * (cx - (a[0] + b[0]) / 2) + ny * (cy + LIFT[1] * base - (a[1] + b[1]) / 2)) > 0:
                    nx, ny = -nx, -ny
                if ny <= 0.01 * l:
                    continue
                c = mix(wall, INK, 0.16 + 0.34 * max(0, nx / l))
                d.shape([a, b, up(b), up(a)], c)
                if detail == "windows" and h > 22:
                    for k in np.arange(9, h - 4, 9):
                        d.path([(a[0] * 0.94 + b[0] * 0.06, a[1] * 0.94 + b[1] * 0.06 + LIFT[1] * k), (b[0] * 0.94 + a[0] * 0.06, b[1] * 0.94 + a[1] * 0.06 + LIFT[1] * k)], GOLD if (k + cx) % 5 < 1.1 else mix(c, INK, 0.5), 2.4)
            top = [up(p, base + h) for p in foot]
            d.shape(top, roof)
            d.path(top, mix(roof, (255, 255, 255), 0.4), 1.6, closed=True)
            tc = (cx, cy + LIFT[1] * (base + h))
            inner = [(tc[0] + (x - tc[0]) * 0.78, tc[1] + (y - tc[1]) * 0.78) for x, y in top]
            if detail == "windows":
                d.path(inner, mix(roof, INK, 0.16), 1.6, closed=True)
                d.shape(rect(tc[0] - 3, tc[1] - 2, 9, 7), mix(roof, INK, 0.3))
            elif detail == "shed":  # cubierta en dientes de sierra
                for t in (0.2, 0.4, 0.6, 0.8):
                    p = [(top[0][i] * (1 - t) + top[1][i] * t) for i in (0, 1)]
                    q = [(top[3][i] * (1 - t) + top[2][i] * t) for i in (0, 1)]
                    d.path([p, q], mix(roof, INK, 0.28), 2.6)

        self.solids.append((cy, draw))

    def tank(self, x, y, r, h, tone="#93a2de"):
        roof = rgb(tone)
        c = shapely.Point(x, y).buffer(r)
        self.shadow.append(shapely.union_all([c, translate(c, CAST[0] * h, CAST[1] * h)]).convex_hull)

        def draw(d):
            n = 14
            for i in range(n):
                a, b = -r + 2 * r * i / n, -r + 2 * r * (i + 1) / n
                t = (i + 0.5) / n
                c = mix(mix(roof, INK, 0.18), INK, 0.12 + 0.5 * t**1.5)
                ya, yb = math.sqrt(max(0, r * r - a * a)), math.sqrt(max(0, r * r - b * b))
                d.shape([(x + a, y + ya), (x + b, y + yb), (x + b, y + LIFT[1] * h), (x + a, y + LIFT[1] * h)], c)
            d.dot(x, y + LIFT[1] * h, r, roof)
            d.dot(x, y + LIFT[1] * h, r * 0.72, mix(roof, INK, 0.08))
            d.dot(x - r * 0.1, y + LIFT[1] * h - r * 0.1, r * 0.6, roof)

        self.solids.append((y, draw))

    def dome(self, x, y, r):
        self.prism(rect(x, y, r * 2.6, r * 2.2), r * 0.5, "#6a79bc")
        c = shapely.Point(x, y).buffer(r)
        self.shadow.append(shapely.union_all([c, translate(c, CAST[0] * r * 2, CAST[1] * r * 2)]).convex_hull)

        def draw(d):
            for i in range(9):
                t = i / 8
                d.dot(x - r * 0.28 * t, y - r * 0.85 - r * 0.3 * t, r * (1 - 0.78 * t), mix((78, 92, 160), (232, 238, 255), t**0.7))

        self.solids.append((y + 1, draw))

    # --------------------------------------------------------------- suelo
    def ground(self):
        d, K = self.d, Pen.K
        Pen.tape.geom(translate(self.land, 9, 13), (16, 18, 34), 150)
        Pen.tape.geom(self.land, GROUND)
        under = Image.new("L", self.im.size, 0)
        Pen(under).geom(translate(self.land, 9, 13), 150, 0)
        self.im.paste((16, 18, 34), (0, 0), under)
        self.im.putalpha(under)
        d = self.d = Pen(self.im)
        full = Image.new("L", self.im.size, 0)
        Pen(full).geom(self.land, 255, 0)
        self.im.paste((*GROUND, 255), (0, 0), full)
        for p in polygons(self.land):
            Pen(self.im).path(shapely.get_coordinates(p.exterior), rgb("#7e8ed2"), 5, closed=True)
        self.landmask = np.asarray(full.resize((W, H), Image.BOX)) > 127

        dem = np.where(self.landmask, self.f.dem(self.data, self.z["box"]), 0)
        dem = gaussian_filter(dem, 13)
        gen = contour_generator(z=np.pad(dem[::8, ::8], 1, constant_values=-99))
        for i, lvl in enumerate([45, 110, 200, 320, 470, 660, 900]):
            g = self.areas(gen, lvl, 8, 10, 1500)
            if g.is_empty:
                break
            self.drop(translate(g, 9, 9), 74, 5)
            d = self.d = Pen(self.im)
            self.fill(g, rgb(RELIEF[i]))
            for p in polygons(g):
                d.path(shapely.get_coordinates(p.exterior), mix(rgb(RELIEF[i]), PALE, 0.32), 1.8, closed=True)
        self.dem = dem

        # suelo urbano según la densidad real de calles
        cells = np.zeros((H // 16 + 1, W // 16 + 1), np.float32)
        for p in self.f.roads(self.data, {2, 3, 4, 5, 6, 7}, 0):
            q = (p / 16).astype(int)
            ok = (q[:, 0] >= 0) & (q[:, 1] >= 0) & (q[:, 0] < cells.shape[1]) & (q[:, 1] < cells.shape[0])
            np.add.at(cells, (q[ok, 1], q[ok, 0]), 1)
        self.urban = gaussian_filter(np.minimum(cells, 6), 3.2)
        if self.r["city"]:
            x, y = self.at(self.r["city"])
            yy, xx = np.mgrid[0 : cells.shape[0], 0 : cells.shape[1]]
            self.urban = np.maximum(self.urban, 2.1 * np.exp(-((xx - x / 16) ** 2 + (yy - y / 16) ** 2) / 2 / 13**2))
        gen = contour_generator(z=np.pad(self.urban, 1, constant_values=-9))
        for lvl, c in ((0.3, "#182050"), (1.0, "#141b46"), (2.3, "#10163b")):
            self.fill(self.areas(gen, lvl, 16, 20, 5000), rgb(c), 0.72)
        self.d = Pen(self.im)

    def areas(self, gen, lvl, scale, tol, small):
        g = [shapely.make_valid(shapely.Polygon((l - 1) * scale).simplify(tol)) for l in gen.lines(lvl) if len(l) > 3]
        g = sorted((p for p in g if p.area > small), key=lambda p: -p.area)
        out = shapely.Polygon()
        for p in g:  # un contorno dentro de otro es un hueco
            out = out.symmetric_difference(p)
        return shapely.make_valid(out).intersection(self.land)

    def fill(self, g, c, alpha=1.0):
        m = Image.new("L", self.im.size, 0)
        Pen(m).geom(g, round(255 * alpha), 0)
        Pen.tape.geom(g, c, round(255 * alpha))
        solid = Image.new("RGBA", self.im.size, (*c, 255))
        keep = self.im.getchannel("A")
        self.im.paste(solid, (0, 0), m)
        self.im.putalpha(Image.fromarray(np.maximum(np.asarray(keep), np.asarray(self.im.getchannel("A")))))
        self.d = Pen(self.im)

    def drop(self, g, strength, blur):
        """Sombra proyectada sobre lo ya dibujado."""
        Pen.tape.geom(g.intersection(self.land), INK, round(strength * 0.8))
        m = Image.new("L", (W, H), 0)
        k, Pen.K = Pen.K, 1
        Pen(m).geom(g, strength, 0)
        Pen.K = k
        a = np.asarray(m).astype(np.float32)
        m = Image.fromarray(gaussian_filter(a, blur).astype(np.uint8) if blur else m).resize(self.im.size, Image.BILINEAR)
        alpha = np.asarray(self.im.getchannel("A"))
        m = Image.fromarray(np.where(alpha > 0, np.asarray(m), 0).astype(np.uint8))
        self.im.paste((*INK, 255), (0, 0), m)
        self.im.putalpha(Image.fromarray(alpha))
        self.d = Pen(self.im)

    def free(self, x, y, r):
        if not (r < x < W - r and r < y < H - r) or not self.landmask[int(y), int(x)]:
            return False
        p = shapely.Point(x, y).buffer(r)
        return shapely.contains(self.inside, p) and not self.blocked.intersects(p) and all(math.hypot(x - a, y - b) > r + c for a, b, c in self.taken)

    def roads(self):
        shapely.prepare(self.land)
        clip = self.land.buffer(-16)
        parts = lambda ls: [shapely.get_coordinates(p) for l in ls for p in shapely.get_parts(shapely.LineString(l).intersection(clip)) if p.geom_type == "LineString" and p.length > 40]
        thin = parts(schematic(self.f.roads(self.data, {3, 4}), 84, 1.2))
        major = self.f.roads(self.data, {0, 1})
        major = major if len(major) > 40 else self.f.roads(self.data, {0, 1, 2})
        thick = parts(schematic(major, 112, 1.2))
        if not thick and self.r["city"]:  # islas sin carretera principal: la calle mayor
            thick = parts(schematic(self.f.roads(self.data, {2, 3, 4, 5, 6}), 92, 1.2))
        for p in thin:
            self.d.path(p, rgb("#3b488d"), 5)
        shade = shapely.union_all([shapely.LineString(p).buffer(11) for p in thick]) if thick else shapely.Polygon()
        self.drop(translate(shade, 4, 5), 90, 2)
        for p in thick:
            self.d.path(p, ROAD, 20)
        for p in thick:
            l = shapely.LineString(p)
            for i, s in enumerate(np.arange(14, l.length - 14, 27)):
                a, b = l.interpolate(s), l.interpolate(s + 12)
                n = np.array([-(b.y - a.y), b.x - a.x])
                n = n / (np.hypot(*n) or 1) * (4.2 if i % 3 else -4.2)
                self.d.path([(a.x + n[0], a.y + n[1]), (b.x + n[0], b.y + n[1])], PALE, 3.4)
        self.blocked = shapely.union_all([shade.buffer(3), *[shapely.LineString(p).buffer(1) for p in thin if self.density(*p[len(p) // 2]) < 0.8]])
        ends = {}
        for p in thick:
            for q in (p[0], p[-1]):
                ends[tuple(np.round(q / 24).astype(int))] = ends.get(tuple(np.round(q / 24).astype(int)), 0) + 1
        hubs = sorted((k for k, v in ends.items() if v >= 3), key=lambda k: -self.density(k[0] * 24, k[1] * 24))
        kept = []
        for a, b in hubs:
            if all(math.hypot(a * 24 - x, b * 24 - y) > 460 for x, y in kept) and len(kept) < 5:
                kept.append((a * 24, b * 24))
        self.hubs = kept
        shapely.prepare(self.blocked)
        self.inside = self.land.buffer(-14)
        shapely.prepare(self.inside)

    def density(self, x, y):
        return float(self.urban[min(int(y / 16), self.urban.shape[0] - 1), min(int(x / 16), self.urban.shape[1] - 1)])

    # ----------------------------------------------------------- contenido
    def block(self, x, y, s, dense):
        r, a = self.rng, float(self.rng.choice([0, 0, 0, 45]))
        kind = r.random()
        if dense > 1.5 and kind < 0.42:
            for _ in range(2):
                w = s * r.uniform(0.32, 0.5)
                self.prism(rect(x + r.uniform(-0.3, 0.3) * s, y + r.uniform(-0.3, 0.3) * s, w, w * r.uniform(0.8, 1.2), a), s * r.uniform(1.0, 2.1), detail="windows")
        elif kind < 0.55:
            w = s * 0.95
            self.prism(rect(x, y - s * 0.28, w, s * 0.32, a), s * r.uniform(0.35, 0.8), detail="windows")
            self.prism(rect(x, y + s * 0.3, w, s * 0.32, a), s * r.uniform(0.3, 0.6), "#7484c6", detail="windows")
        elif kind < 0.72:
            self.prism(rect(x, y, s * 1.05, s * 0.72, a), s * 0.32, "#7b8bcc", detail="shed")
        elif kind < 0.86:
            for i in range(3):
                self.prism(rect(x + (i - 1) * s * 0.36, y, s * 0.24, s * 0.95, a if a == 0 else 0), s * r.uniform(0.25, 0.55), detail="windows")
        elif kind < 0.93:
            for i, j in ((0, 0), (1, 0), (0, 1), (1, 1)):
                self.tank(x + (i - 0.5) * s * 0.5, y + (j - 0.5) * s * 0.5, s * 0.2, s * 0.32)
        else:
            self.prism(rect(x, y, s * 0.5, s * 0.5, 45), s * r.uniform(1.4, 2.4), "#a9b6ea", detail="windows")

    def buildings(self):
        r = self.rng
        spots = [(x + r.uniform(-9, 9), y + r.uniform(-9, 9)) for y in range(40, H - 30, 57) for x in range(40, W - 30, 60)]
        for x, y in spots:
            q = self.density(x, y)
            if r.random() < min(0.95, (q - 0.45) * 0.5):
                s = r.uniform(36, 52)
                if self.free(x, y, s * 0.56):
                    self.block(x, y, s, q)
                    self.taken.append((x, y, s * 0.5))
        # campos y arboledas fuera de la ciudad
        for _ in range(900):
            x, y = r.uniform(60, W - 60), r.uniform(60, H - 60)
            s = r.uniform(70, 130)
            if self.density(x, y) > 0.6 or self.dem[int(y), int(x)] > 60 or not self.free(x, y, s):
                continue
            self.taken.append((x, y, s))
            if r.random() < 0.42:
                a = float(r.choice([0, 45, 90, 135]))
                c = mix(GROUND, INK, r.uniform(0.12, 0.26))
                self.d.shape(rect(x, y, s * 1.3, s * 0.95, a), c)
                for t in np.linspace(-0.42, 0.42, 9):
                    p = rect(x, y, s * 1.3, s * 0.95 * 2 * abs(t) + 0.1, a)
                    self.d.path(p[:2] if t < 0 else p[2:], rgb("#33407f"), 3)
            else:
                self.grove(x, y, s)

    def grove(self, x, y, s):
        r, a = self.rng, []
        for j, b in enumerate(np.arange(-s, s, 17)):
            for c in np.arange(-s + (j % 2) * 9.5, s, 19):
                if max(abs(b), abs(c), (abs(b) + abs(c)) * 0.72) < s * 0.86 and r.random() < 0.9:
                    a.append((x + c, y + b))
        for p, q in a:
            self.d.dot(p + 4, q + 3.5, 6, mix(GROUND, INK, 0.62))
        for p, q in a:
            self.d.dot(p, q, 5.6, rgb("#3d4a90"))
            self.d.dot(p - 1.4, q - 1.6, 3.1, rgb("#5d6cb4"))

    def plane(self, x, y, s, a, c="#e3e9fd"):
        shape = [(1, 0), (0.86, 0.07), (0.3, 0.09), (-0.12, 0.78), (-0.3, 0.78), (-0.1, 0.09), (-0.68, 0.07), (-0.86, 0.32), (-0.97, 0.32), (-0.88, 0)]
        shape += [(p, -q) for p, q in shape[::-1][1:-1]]
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        pts = [(x + (p * ca - q * sa) * s, y + (p * sa + q * ca) * s) for p, q in shape]
        self.shadow.append(shapely.Polygon([(p + 7, q + 6) for p, q in pts]))
        self.solids.append((y, lambda d: d.shape(pts, rgb(c))))

    def airfield(self):
        x, y = self.at(self.r["air"])
        a = self.r["air"][2]
        L = 560 if self.r["city"] and self.density(x, y) >= 0 else 400
        strip = shapely.Polygon(rect(x, y, L, 40, a))
        while not shapely.contains(self.land, strip) and L > 200:
            L -= 40
            strip = shapely.Polygon(rect(x, y, L, 40, a))
        self.d.shape(rect(x, y, L + 40, 108, a), mix(GROUND, INK, 0.16))
        self.d.shape(rect(x, y, L, 34, a), ROAD)
        c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
        for t in np.arange(-L / 2 + 26, L / 2 - 30, 38):
            self.d.path([(x + c * t, y + s * t), (x + c * (t + 18), y + s * (t + 18))], PALE, 3)
        for i in range(4):
            t = -L * 0.25 + i * L * 0.16
            self.plane(x + c * t - s * 40, y + s * t + c * 40, 23, a - 90)
        for t in np.arange(-L / 2, L / 2 + 1, 60):
            self.taken.append((x + c * t, y + s * t, 74))

    def port(self):
        x, y = self.at(self.r["port"])
        a = math.radians(self.r["port"][2])
        out, side = np.array([math.cos(a), math.sin(a)]), np.array([-math.sin(a), math.cos(a)])
        p = np.array([x, y])
        # busca el borde del agua en la dirección del puerto
        for _ in range(240):
            if not shapely.contains_xy(self.land, *p):
                break
            p = p + out * 6
        while not shapely.contains_xy(self.land, *(p - out * 6)) and np.hypot(*(p - [x, y])) < 900:
            p = p - out * 6
        self.dock = tuple(p)
        quay = "#46549b"
        deg = math.degrees(a)
        q = p - out * 40
        self.prism(rect(*(q + out * 30), 84, 460, deg), 7, quay, "#1a2254")
        piers = (-190, -60, 70, 200)
        for i, s in enumerate(piers):
            c = q + side * s + out * 170
            self.prism(rect(*c, 250, 44, deg), 7, quay, "#1a2254")
            for j in range(3):  # contenedores
                for k in range(2):
                    b = c + out * (-70 + j * 58) + side * (k * 17 - 9)
                    h = 8 * int(self.rng.integers(1, 4))
                    self.prism(rect(*b, 40, 13, deg), h, str(self.rng.choice(["#a9b6ea", "#c9a56b", "#5565b0", "#7282c4"])), "#2c3873", base=7)
            for j in (0, 1):  # grúas pórtico
                b = c + out * (-40 + j * 90) + side * 17
                self.crane(b, out, side)
            v = c + side * 42 + out * 10
            self.vessel(v, deg, 150 if i % 2 else 120)
        for i in range(3):
            for j in range(2):
                b = q - out * (95 + j * 62) + side * (-140 + i * 62)
                if shapely.contains_xy(self.inside, *b):
                    self.tank(b[0], b[1], 25, 26)
        for i in range(2):
            b = q - out * 110 + side * (90 + i * 92)
            if shapely.contains_xy(self.inside, *b):
                self.prism(rect(*b, 100, 70, deg), 26, "#7b8bcc", detail="shed")
        for s in np.arange(-260, 300, 70):
            for t in (0, -90, -170):
                b = q + side * s + out * t
                self.taken.append((b[0], b[1], 52))

    def crane(self, b, out, side):
        gold = GOLD
        foot = shapely.LineString([b - side * 20, b + side * 46]).buffer(3)
        self.shadow.append(translate(foot, 30, 20))

        def draw(d):
            for s in (-12, 12):
                for t in (-12, 12):
                    f = b + out * s + side * t
                    d.path([f, (f[0], f[1] - 34)], mix(gold, INK, 0.4), 3)
            top = lambda v: (v[0], v[1] - 36)
            d.path([top(b - side * 24), top(b + side * 48)], gold, 7)
            d.path([top(b - out * 12), top(b + out * 12)], gold, 5)

        self.solids.append((b[1] + 14, draw))

    def vessel(self, c, a, s):
        k = s / 2
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        T = lambda pts: [(c[0] + (p * ca - q * sa) * k, c[1] + (p * sa + q * ca) * k) for p, q in pts]
        hull = T([(-1, -0.15), (0.72, -0.17), (1, 0), (0.72, 0.17), (-1, 0.15)])
        self.shadow.append(translate(shapely.Polygon(hull), 8, 7))

        def draw(d):
            d.shape(hull, (222, 229, 252))
            d.shape(T([(-0.55, -0.1), (0.62, -0.1), (0.62, 0.1), (-0.55, 0.1)]), (70, 84, 152))
            for i in range(4):
                d.shape(T([(-0.5 + i * 0.28, -0.08), (-0.28 + i * 0.28, -0.08), (-0.28 + i * 0.28, 0.08), (-0.5 + i * 0.28, 0.08)]), rgb(["#a9b6ea", "#c9a56b", "#7282c4", "#5565b0"][i]))
            d.shape(T([(-0.93, -0.12), (-0.68, -0.12), (-0.68, 0.12), (-0.93, 0.12)]), (244, 247, 255))

        self.solids.append((c[1], draw))

    def military(self):
        for kind, lon, lat in self.r["sites"]:
            x, y = self.at((lon, lat))
            if kind == "port":
                continue
            self.taken.append((x, y, 120))
            pad = [(x + a * 1.0, y + b * 1.0) for a, b in ((-95, -40), (-60, -75), (60, -75), (95, -40), (95, 40), (60, 75), (-60, 75), (-95, 40))]
            self.d.shape([(a + 5, b + 6) for a, b in pad], mix(GROUND, INK, 0.6))
            self.d.shape(pad, rgb("#2b3673"))
            self.d.path(pad, GOLD, 3, closed=True)
            if kind == "radar":
                self.dome(x - 34, y + 8, 30)
                self.dome(x + 40, y - 18, 20)
                self.prism(rect(x + 38, y + 40, 60, 24), 16, "#7282c4", detail="shed")
            elif kind == "battery":
                for a, b in ((-52, -28), (52, -28), (-52, 36), (52, 36)):
                    self.d.dot(x + a, y + b, 27, mix(GROUND, INK, 0.5))
                    self.d.dot(x + a, y + b, 21, rgb("#46549b"))
                    for t in (-7, 7):
                        self.prism(rect(x + a, y + b + t, 32, 8, -28), 9, "#a9b6ea", "#46549b")
                self.prism(rect(x, y + 4, 26, 30), 20, "#6a79bc", detail="windows")
            else:
                for i in range(3):
                    for j in range(2):
                        self.prism(rect(x - 54 + i * 54, y - 26 + j * 56, 38, 34), 15, "#6474ba", "#323e80", detail="shed")

    def finish(self):
        shade = shapely.union_all([g.buffer(0) for g in self.shadow]) if self.shadow else shapely.Polygon()
        Pen.tape.geom(shade.intersection(self.land), INK, 196)
        Pen.tape.geom(shade.difference(self.land), INK, 122)
        # también sobre el agua, para que muelles y barcos se apoyen
        m = Image.new("L", self.im.size, 0)
        Pen(m).geom(shade, 196, 0)
        a = np.asarray(self.im.getchannel("A"))
        self.im.paste((*INK, 255), (0, 0), m)
        self.im.putalpha(Image.fromarray(np.maximum(a, (np.asarray(m) * 0.62).astype(np.uint8))))
        self.d = Pen(self.im)
        for _, f in sorted(self.solids, key=lambda s: s[0]):
            f(self.d)
        for x, y in getattr(self, "hubs", []):
            self.d.dot(x + 3, y + 4, 21, mix(ROAD, INK, 0.7))
            self.d.dot(x, y, 20, ROAD)
            self.d.dot(x, y, 13, GOLD)
            self.d.dot(x, y, 5.5, ROAD)
        return grain(self.im.resize((W, H), Image.LANCZOS), 1.6)


def card(im, seed, city):
    """Versión para el mapa y la ficha: silueta escalonada, como un país recortado."""
    r = np.random.default_rng(seed)
    n, pts = 26, []
    for i in range(n):
        a = i * 2 * math.pi / n
        k = r.uniform(0.86, 0.985)
        e = max(abs(math.cos(a)), abs(math.sin(a)), (abs(math.cos(a)) + abs(math.sin(a))) * 0.8)
        pts.append((W / 2 * (1 + math.cos(a) / e * k), H / 2 * (1 + math.sin(a) / e * k)))
    q = [tuple(np.round(np.array(p) / 70) * 70) for p in pts]
    step = [q[0]]
    for p in q[1:] + q[:1]:
        o = np.array(step[-1])
        d = np.array(p) - o
        m = min(abs(d))
        step += [tuple(o + np.sign(d) * m), p]
    m = Image.new("L", im.size, 0)
    k, Pen.K = Pen.K, 1
    Pen(m).shape(step, 255)
    # El puerto y el centro nunca se cortan.
    for spot in (city.r["city"], city.r["port"][:2]):
        x, y = city.at(spot)
        Pen(m).rectangle([x - 560, y - 420, x + 560, y + 420], fill=255)
    here = shapely.Point(*city.at(city.r["city"]))
    for p in polygons(city.land):
        x0, y0, x1, y1 = p.bounds
        whole = x0 > 0 and y0 > 0 and x1 < W and y1 < H
        if whole or p.distance(here) > 40:
            Pen(m).geom(p.buffer(14), 255 if whole else 0, 0)
    Pen.K = k
    im = im.copy()
    im.putalpha(Image.fromarray(np.minimum(np.asarray(im.getchannel("A")), np.asarray(m))))
    return im.resize((1500, round(1500 * H / W)), Image.LANCZOS)


def build(name, rid, data):
    Pen.tape = Tape()
    c = City(ZONES[name], rid, data)
    c.ground()
    c.roads()
    c.military()
    if c.r["air"]:
        c.airfield()
    if c.r["port"]:
        c.port()
    c.buildings()
    im = c.finish()
    out = ROOT / "assets/theater/regions"
    out.mkdir(parents=True, exist_ok=True)
    im.save(out / f"{rid}.webp", quality=84, method=4)
    Pen.tape.save(out / f"{rid}.vec.json")
    Pen.tape = None
    if c.r["city"] and c.r["port"]:
        card(im, len(rid), c).save(out / f"{rid}_card.webp", quality=86, method=4)
    return f"{rid}: {(out / f'{rid}.webp').stat().st_size // 1024} KB"


if __name__ == "__main__":
    name, data = sys.argv[1], Path(sys.argv[2])
    ids = sys.argv[3:] or list(ZONES[name]["regions"])
    with ProcessPoolExecutor(3) as ex:
        for r in ex.map(build, [name] * len(ids), ids, [data] * len(ids)):
            print(r, flush=True)
