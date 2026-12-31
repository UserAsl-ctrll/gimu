"""Compone la carta estratégica: tinta y papel sobre relieve real iluminado.

Uso: python render_map.py ZONA CARPETA_DE_DATOS [--draft]
Salida: assets/theater/ZONA.webp. Después, export.py escribe lugares y rutas.
"""
import json
import math
import sys
from pathlib import Path

import bpy
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.ndimage import distance_transform_edt, gaussian_filter, map_coordinates

ROOT = Path(__file__).parent.parent.parent
sys.path[:0] = [str(Path(__file__).parent), str(ROOT / "art")]
from render import reset, snap, sun  # noqa: E402
from zones import ZONES  # noqa: E402

Image.MAX_IMAGE_PIXELS = None
SERIF = "/usr/share/fonts/truetype/liberation/LiberationSerif-Regular.ttf"
ITALIC = SERIF.replace("Regular", "Italic")
W, SIDE, TOP, BOTTOM = 4096, 150, 230, 230  # hoja y márgenes, en píxeles
EXAGGERATION = 5.0  # altura respecto a la escala horizontal

rgb = lambda h: np.array([int(h[i : i + 2], 16) / 255 for i in (1, 3, 5)], np.float32)
merc = lambda lat: math.asinh(math.tan(math.radians(lat)))


def ramp(v, stops):
    xs = [s[0] for s in stops]
    cs = np.array([rgb(s[1]) for s in stops])
    return np.dstack([np.interp(v, xs, cs[:, k]) for k in range(3)]).astype(np.float32)


def sstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


class Sheet:
    def __init__(self, zone, data):
        self.z, self.data = zone, data
        self.box = zone["box"]
        self.aw = W - 2 * SIDE
        w, s, e, n = self.box
        self.ah = round(self.aw * (merc(n) - merc(s)) / math.radians(e - w))
        self.h = self.ah + TOP + BOTTOM
        self.km_px = math.cos(math.radians((s + n) / 2)) * 111.32 * (e - w) / self.aw

    def xy(self, lon, lat, k=1):
        """Posición en el área de la carta (sin márgenes), en píxeles × k."""
        w, s, e, n = self.box
        return (lon - w) / (e - w) * self.aw * k, (merc(n) - merc(lat)) / (merc(n) - merc(s)) * self.ah * k

    def points(self, coords, k):
        a = np.asarray(coords, np.float64)
        w, s, e, n = self.box
        x = (a[:, 0] - w) / (e - w) * self.aw * k
        y = (merc(n) - np.arcsinh(np.tan(np.radians(a[:, 1])))) / (merc(n) - merc(s)) * self.ah * k
        return [tuple(p) for p in np.stack([x, y], 1).tolist()]

    def load(self):
        k = 2
        m = Image.new("L", (self.aw * k, self.ah * k), 0)
        d = ImageDraw.Draw(m)
        for poly in json.loads((self.data / "land.json").read_text()):
            for i, ring in enumerate(poly):
                if len(ring) > 2:
                    d.polygon(self.points(ring, k), fill=0 if i else 255)
        self.land = np.asarray(m.resize((self.aw, self.ah), Image.BOX)).astype(np.float32) / 255
        raw = np.load(self.data / "dem.npy")
        yy, xx = np.mgrid[0 : self.ah, 0 : self.aw].astype(np.float32)
        z = map_coordinates(raw, [yy * (raw.shape[0] - 1) / (self.ah - 1), xx * (raw.shape[1] - 1) / (self.aw - 1)], order=1)
        sea = np.minimum(gaussian_filter(np.minimum(z, 0), 5), -1.5)
        self.elev = np.where(self.land > 0.5, np.maximum(z, 3), sea)

    # ---------------------------------------------------------------- tinta
    def contours(self, step, width):
        z = gaussian_filter(self.elev, 1.2)
        gy, gx = np.gradient(z)
        g = np.hypot(gx, gy) + 1e-4
        d = np.abs((z + step / 2) % step - step / 2) / g
        return np.clip(width - d, 0, 1) * np.clip(step / 6 / g, 0, 1)

    def draw_roads(self):
        k = 2
        style = [(5, 0.95), (4, 0.85), (3, 0.75), (3, 0.62), (2, 0.55), (1, 0.62), (1, 0.42), (1, 0.62)]
        out = np.zeros((self.ah, self.aw), np.float32)
        rows = json.loads((self.data / "roads.json").read_text())
        for cls in reversed(range(len(style))):
            width, alpha = style[cls]
            m = Image.new("L", (self.aw * k, self.ah * k), 0)
            d = ImageDraw.Draw(m)
            for c, pts in rows:
                if c == cls and len(pts) > 1:
                    d.line(self.points(pts, k), fill=255, width=width)
            out = np.maximum(out, np.asarray(m.resize((self.aw, self.ah), Image.BOX)).astype(np.float32) / 255 * alpha)
        return out * (self.land > 0.3)

    def compose(self):
        r = np.random.default_rng(3)
        z, land = self.elev, self.land[..., None]
        soil = ramp(z + gaussian_filter(r.standard_normal(z.shape), 40) * 900, [(0, "#eee3c8"), (120, "#ead9b0"), (420, "#e0ba7c"), (900, "#cf9550"), (1600, "#b5713a"), (2600, "#8c4f2d")])
        water = ramp(-z, [(0, "#dbe0d6"), (25, "#cfd9d3"), (70, "#c0cfcd"), (150, "#afc3c5"), (900, "#93adb4")])
        img = water * (1 - land) + soil * land

        def ink(mask, colour, alpha):
            nonlocal img
            a = (np.clip(mask, 0, 1) * alpha)[..., None]
            img = img * (1 - a) + rgb(colour) * a

        on = self.land > 0.5
        ink(self.contours(200, 0.9) * on, "#7a4a28", 0.42)
        ink(self.contours(1000, 1.5) * on, "#6b3b1e", 0.55)
        ink(self.contours(50, 0.8) * ~on, "#5d7d86", 0.34)
        ink(self.draw_roads(), "#4a2f1d", 0.9)
        off = distance_transform_edt(~on)
        for dist, a in ((5, 0.55), (11, 0.38), (19, 0.25), (29, 0.15)):  # aguas costeras a la antigua
            ink(np.clip(1.1 - np.abs(off - dist), 0, 1), "#4f717c", a)
        edge = np.clip(1.4 - np.abs(off - distance_transform_edt(on)), 0, 1)
        ink(edge, "#3a2a1f", 0.8)

        sheet = np.empty((self.h, W, 3), np.float32)
        sheet[:] = rgb("#e9dfc6")
        sheet[TOP : TOP + self.ah, SIDE : SIDE + self.aw] = img
        stain = gaussian_filter(r.standard_normal((self.h // 8, W // 8)), 30)
        stain = np.asarray(Image.fromarray(stain / stain.std()).resize((W, self.h), Image.BICUBIC))
        sheet *= (1 - 0.022 * stain - 0.012 * r.standard_normal((self.h, W)))[..., None]
        return self.lettering(Image.fromarray((np.clip(sheet, 0, 1) * 255).astype(np.uint8)))

    def lettering(self, im):
        d = ImageDraw.Draw(im, "RGBA")
        ink = (58, 42, 31)
        x0, y0, x1, y1 = SIDE, TOP, SIDE + self.aw, TOP + self.ah
        w, s, e, n = self.box
        f = lambda size: ImageFont.truetype(SERIF, size)
        dms = lambda v, a: f"{int(v)}°{round((v % 1) * 60):02d}′ {a}"
        for i in range(math.ceil(w * 2), math.floor(e * 2) + 1):  # cuadrícula cada 30′
            x = x0 + self.xy(i / 2, n)[0]
            d.line([(x, y0), (x, y1)], fill=(*ink, 70), width=2)
            for y in (y0 - 62, y1 + 34):
                d.text((x, y), dms(i / 2, "E"), font=f(25), fill=ink, anchor="ma")
        for i in range(math.ceil(s * 2), math.floor(n * 2) + 1):
            y = y0 + self.xy(w, i / 2)[1]
            d.line([(x0, y), (x1, y)], fill=(*ink, 70), width=2)
            d.text((x0 - 30, y), dms(i / 2, "N").split(" ")[0], font=f(23), fill=ink, anchor="rm")
            d.text((x1 + 30, y), dms(i / 2, "N").split(" ")[0], font=f(23), fill=ink, anchor="lm")
        d.rectangle([x0, y0, x1, y1], outline=ink, width=4)
        d.rectangle([x0 - 18, y0 - 18, x1 + 18, y1 + 18], outline=ink, width=2)
        d.text((W / 2, 56), "  ".join(" ".join(p) for p in self.z["title"].split()), font=f(74), fill=ink, anchor="ma")
        # escala en kilómetros
        km = 50 / self.km_px
        bx, by = x0, y1 + 118
        for i in range(2):
            d.rectangle([bx + i * km, by, bx + (i + 1) * km, by + 12], outline=ink, width=3, fill=ink if i == 0 else None)
        for i in range(3):
            d.text((bx + i * km, by + 22), f"{i * 50}" + (" km" if i == 2 else ""), font=f(25), fill=ink, anchor="ma")
        d.text((x1, y1 + 112), "Calles y costa © colaboradores de OpenStreetMap, vía Overture Maps (ODbL).", font=f(25), fill=ink, anchor="ra")
        d.text((x1, y1 + 148), "Relieve: Mapzen Terrain Tiles (SRTM, GMTED2010, ETOPO1). No apto para navegar.", font=f(25), fill=ink, anchor="ra")
        for t in self.z["seas"]:
            self.spaced(im, *t)
        return im

    def spaced(self, im, text, a, b, size, bend):
        """Rótulo de mar: letras espaciadas a lo largo de un arco entre dos puntos."""
        ax, ay = self.xy(*a)
        bx, by = self.xy(*b)
        font = ImageFont.truetype(ITALIC, size)
        n = len(text) - 1
        for i, ch in enumerate(text):
            if ch == " ":
                continue
            t = i / n
            k = 4 * t * (1 - t) * bend
            x, y = ax + (bx - ax) * t + (ay - by) * k, ay + (by - ay) * t + (bx - ax) * k
            dk = 4 * (1 - 2 * t) * bend
            ang = math.degrees(math.atan2(by - ay + (bx - ax) * dk, bx - ax + (ay - by) * dk))
            g = Image.new("L", (size * 2, size * 2), 0)
            ImageDraw.Draw(g).text((size, size), ch, font=font, fill=215, anchor="mm")
            g = g.rotate(-ang, Image.BICUBIC)
            im.paste((52, 78, 90), (round(SIDE + x - size), round(TOP + y - size)), g)

    # --------------------------------------------------------------- relieve
    def render(self, texture, draft):
        q = 4 if draft else 2
        full = np.zeros((self.h, W), np.float32)
        km = self.elev / 1000
        inside = np.where(self.elev > 0, km * EXAGGERATION + 0.35, km * 0.9).clip(-1.6, None)
        # hacia el marco el relieve se posa en el papel
        yy, xx = np.mgrid[0 : self.ah, 0 : self.aw]
        rim = np.minimum.reduce([yy, xx, self.ah - 1 - yy, self.aw - 1 - xx])
        full[TOP : TOP + self.ah, SIDE : SIDE + self.aw] = inside * sstep(0, 5, rim)
        hz = gaussian_filter(full, q / 3)[::q, ::q] / self.km_px  # en píxeles de la hoja
        ny, nx = hz.shape
        X, Y = np.meshgrid(np.linspace(0, W, nx), np.linspace(self.h, 0, ny))
        sc = reset()
        me = bpy.data.meshes.new("sheet")
        me.vertices.add(nx * ny)
        me.vertices.foreach_set("co", np.stack([X, Y, hz], -1).astype(np.float32).ravel())
        i = np.arange((ny - 1) * nx).reshape(ny - 1, nx)[:, :-1].ravel()
        quads = np.stack([i + nx, i + nx + 1, i + 1, i], -1).astype(np.int32)
        me.loops.add(quads.size)
        me.loops.foreach_set("vertex_index", quads.ravel())
        me.polygons.add(len(quads))
        me.polygons.foreach_set("loop_start", np.arange(0, quads.size, 4, dtype=np.int32))
        me.polygons.foreach_set("use_smooth", np.ones(len(quads), bool))
        me.update(calc_edges=True)
        path = self.data / "texture.png"
        texture.save(path, compress_level=1)
        m = bpy.data.materials.new("paper")
        m.use_nodes = True
        N, L = m.node_tree.nodes, m.node_tree.links
        bsdf = next(k for k in N if k.type == "BSDF_PRINCIPLED")
        bsdf.inputs["Roughness"].default_value = 0.95
        bsdf.inputs["Specular IOR Level"].default_value = 0.1
        t, g, mp = N.new("ShaderNodeTexImage"), N.new("ShaderNodeNewGeometry"), N.new("ShaderNodeMapping")
        t.image = bpy.data.images.load(str(path))
        t.extension = "EXTEND"
        mp.inputs["Scale"].default_value = (1 / W, 1 / self.h, 0)
        L.new(g.outputs["Position"], mp.inputs[0])
        L.new(mp.outputs[0], t.inputs[0])
        L.new(t.outputs[0], bsdf.inputs["Base Color"])
        me.materials.append(m)
        bpy.context.collection.objects.link(bpy.data.objects.new("sheet", me))
        bg = next(k for k in sc.world.node_tree.nodes if k.type == "BACKGROUND")
        bg.inputs[0].default_value = (0.70, 0.80, 0.98, 1)
        bg.inputs[1].default_value = 0.42
        sun((0.80, -0.62, -0.52), 4.4, 4.0, (1, 0.90, 0.74))
        cam = bpy.data.cameras.new("c")
        cam.type, cam.ortho_scale, cam.clip_end = "ORTHO", max(W, self.h), 10000
        o = bpy.data.objects.new("c", cam)
        o.location = (W / 2, self.h / 2, 5000)
        bpy.context.collection.objects.link(o)
        sc.camera = o
        k = 0.4 if draft else 1
        sc.render.resolution_x, sc.render.resolution_y = int(W * k), int(self.h * k)
        return snap(sc, 12 if draft else 28)[..., :3]


if __name__ == "__main__":
    name, data = sys.argv[1], Path(sys.argv[2])
    s = Sheet(ZONES[name], data)
    s.load()
    img = s.render(s.compose(), "--draft" in sys.argv)
    out = ROOT / "assets" / "theater"
    out.mkdir(parents=True, exist_ok=True)
    Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8)).save(out / f"{name}.webp", quality=84, method=6)
    np.save(data / "land.npy", s.land > 0.5)
    print(img.shape, (out / f"{name}.webp").stat().st_size // 1024, "KB")
