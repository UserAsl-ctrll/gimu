"""Kit de construcción naval: geometría y materiales reutilizables.

Ejes: X = eslora (proa +X), Y = manga (babor +Y), Z = altura (flotación z=0).
Unidades: metros. Un `Builder` acumula caras por material y crea la malla al final.
"""
import math

import bpy
from mathutils import Matrix, Vector

TAU = math.tau


# ---------------------------------------------------------------- materiales
def _lin(hex_):
    c = [int(hex_[i : i + 2], 16) / 255 for i in (1, 3, 5)]
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c) + (1,)


def material(name, color, rough=0.6, metal=0.0, wear=0.0, panels=None, streaks=0.0, emit=0.0, grime="#3a2a20"):
    """Pintura procedural. panels: 'xz' (costados) o 'xy' (cubiertas) dibuja planchas."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    N, L = nt.nodes, nt.links
    bsdf = next(n for n in N if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if emit:
        bsdf.inputs["Emission Color"].default_value = _lin(color)
        bsdf.inputs["Emission Strength"].default_value = emit

    rgb = N.new("ShaderNodeRGB")
    rgb.outputs[0].default_value = _lin(color)
    out = rgb.outputs[0]
    geo = N.new("ShaderNodeNewGeometry")

    def noise(scale, detail=6):
        mp = N.new("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = scale
        L.new(geo.outputs["Position"], mp.inputs["Vector"])
        n = N.new("ShaderNodeTexNoise")
        n.inputs["Scale"].default_value = 1.0
        n.inputs["Detail"].default_value = detail
        L.new(mp.outputs[0], n.inputs["Vector"])
        return n.outputs[0]

    def ramp(src, lo, hi, top=1.0):
        r = N.new("ShaderNodeMapRange")
        r.inputs["From Min"].default_value = lo
        r.inputs["From Max"].default_value = hi
        r.inputs["To Max"].default_value = top
        L.new(src, r.inputs["Value"])
        return r.outputs[0]

    def mix(a, colour, fac):
        x = N.new("ShaderNodeMixRGB")
        x.inputs[2].default_value = _lin(colour)
        L.new(a, x.inputs[1])
        L.new(fac, x.inputs[0])
        return x.outputs[0]

    if wear:
        out = mix(out, "#000000", ramp(noise((0.12, 0.12, 0.12)), 0.35, 0.75, wear))
        out = mix(out, "#ffffff", ramp(noise((0.5, 1.6, 1.6), 9), 0.5, 0.85, wear * 0.22))
    if streaks:
        out = mix(out, grime, ramp(noise((0.75, 0.75, 0.05), 7), 0.56, 0.78, streaks))
    if panels:
        sep = N.new("ShaderNodeSeparateXYZ")
        com = N.new("ShaderNodeCombineXYZ")
        L.new(geo.outputs["Position"], sep.inputs[0])
        L.new(sep.outputs["X"], com.inputs["X"])
        L.new(sep.outputs["Z" if panels == "xz" else "Y"], com.inputs["Y"])
        br = N.new("ShaderNodeTexBrick")
        br.inputs["Scale"].default_value = 1.0
        br.inputs["Brick Width"].default_value = 7.0
        br.inputs["Row Height"].default_value = 2.4
        br.inputs["Mortar Size"].default_value = 0.035
        br.inputs["Color1"].default_value = (0, 0, 0, 1)
        br.inputs["Color2"].default_value = (0.13, 0.13, 0.13, 1)
        br.inputs["Mortar"].default_value = (0.62, 0.62, 0.62, 1)
        L.new(com.outputs[0], br.inputs["Vector"])
        out = mix(out, "#101316", ramp(br.outputs["Color"], 0, 1, 0.55))
    L.new(out, bsdf.inputs["Base Color"])
    return m


def palette(faction):
    """Cada marina tiene su identidad: gris claro/cubierta pizarra o gris verdoso/óxido."""
    p = {
        "auria": dict(hull="#9aa3a9", sup="#aab2b7", deck="#4d545a", bottom="#7c2420", grime="#4a3a30"),
        "vorn": dict(hull="#66726f", sup="#74807c", deck="#6e3b2c", bottom="#2f4a3c", grime="#3b2116"),
        "civil": dict(hull="#27435c", sup="#d9d6cb", deck="#8a4a36", bottom="#7c2420", grime="#4a2c1c"),
    }[faction]
    g = p["grime"]
    return {
        "hull": material("hull", p["hull"], 0.55, wear=0.18, panels="xz", streaks=0.45, grime=g),
        "sup": material("sup", p["sup"], 0.55, wear=0.14, panels="xz", streaks=0.30, grime=g),
        "deck": material("deck", p["deck"], 0.85, wear=0.30, panels="xy"),
        "flight": material("flight", "#3f4447", 0.9, wear=0.40, panels="xy"),
        "bottom": material("bottom", p["bottom"], 0.7, wear=0.30, streaks=0.35, grime="#20302a"),
        "boot": material("boot", "#16181a", 0.6, wear=0.1),
        "dark": material("dark", "#24282b", 0.6, wear=0.1),
        "black": material("black", "#0c0d0e", 0.7),
        "glass": material("glass", "#0b1c26", 0.08, 0.3),
        "white": material("white", "#d6d8d4", 0.6, wear=0.12),
        "line": material("line", "#d9d8cf", 0.8, wear=0.35),
        "yellow": material("yellow", "#c79a2c", 0.8, wear=0.3),
        "red": material("red", "#a8322a", 0.7, wear=0.2),
        "orange": material("orange", "#c8642a", 0.6, wear=0.1),
        "bronze": material("bronze", "#a87a34", 0.3, 0.9),
        "steel": material("steel", "#878d90", 0.4, 0.6),
        "jet": material("jet", "#6d777e", 0.5, wear=0.15),
        "jet2": material("jet2", "#565f66", 0.5, wear=0.15),
        "radar": material("radar", "#30373b", 0.45),
    }


# ------------------------------------------------------------------ geometría
class Builder:
    def __init__(self):
        self.parts = {}
        self.M = Matrix.Identity(4)
        self.stack = []
        self.texts = []

    # -- transformaciones
    def push(self, x=0, y=0, z=0, rot=0, s=1.0, sy=1.0):
        self.stack.append(self.M.copy())
        self.M = self.M @ Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(rot), 4, "Z") @ Matrix.Diagonal((s, s * sy, s, 1))
        return self

    def __enter__(self):
        return self

    def __exit__(self, *_):
        self.M = self.stack.pop()

    def add(self, mat, verts, faces):
        V, F = self.parts.setdefault(mat, ([], []))
        o = len(V)
        V.extend(tuple(self.M @ Vector(v)) for v in verts)
        F.extend(tuple(i + o for i in f) for f in faces)

    # -- primitivas
    def box(self, x0, x1, y0, y1, z0, z1, mat, tf=0, tb=0, ts=0, top=None):
        """Caja con caras inclinadas hacia dentro: tf proa, tb popa, ts costados."""
        v = [(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0),
             (x0 + tb, y0 + ts, z1), (x1 - tf, y0 + ts, z1), (x1 - tf, y1 - ts, z1), (x0 + tb, y1 - ts, z1)]
        self.add(mat, v, [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (3, 2, 1, 0)])
        self.add(top or mat, v[4:], [(0, 1, 2, 3)])

    def prism(self, poly, z0, z1, mat, top=None):
        n = len(poly)
        v = [(x, y, z0) for x, y in poly] + [(x, y, z1) for x, y in poly]
        self.add(mat, v, [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)] + [tuple(range(n))[::-1]])
        self.add(top or mat, v[n:], [tuple(range(n))])

    def tube(self, p0, p1, r0, mat, r1=None, seg=12, sq=1.0):
        p0, p1 = Vector(p0), Vector(p1)
        r1 = r0 if r1 is None else r1
        d = (p1 - p0).normalized()
        a = d.cross(Vector((0, 0, 1)) if abs(d.z) < 0.95 else Vector((1, 0, 0))).normalized()
        b = d.cross(a)
        v = []
        for p, r in ((p0, r0), (p1, r1)):
            for i in range(seg):
                t = TAU * i / seg
                v.append(tuple(p + a * (r * math.cos(t)) + b * (r * sq * math.sin(t))))
        f = [(i, (i + 1) % seg, seg + (i + 1) % seg, seg + i) for i in range(seg)]
        f += [tuple(range(seg))[::-1], tuple(range(seg, 2 * seg))]
        self.add(mat, v, f)

    def dome(self, x, y, z, r, mat, squash=1.0, full=False, seg=18):
        rings = 9
        lo = -math.pi / 2 if full else 0
        v, f = [], []
        for j in range(rings + 1):
            a = lo + (math.pi / 2 - lo) * j / rings
            for i in range(seg):
                t = TAU * i / seg
                v.append((x + r * math.cos(a) * math.cos(t), y + r * math.cos(a) * math.sin(t), z + r * squash * math.sin(a)))
        for j in range(rings):
            for i in range(seg):
                k = (i + 1) % seg
                f.append((j * seg + i, j * seg + k, (j + 1) * seg + k, (j + 1) * seg + i))
        self.add(mat, v, f)

    def loft(self, sections, mat, seg=16):
        """sections: (x, z, semiancho, semialto) de popa a proa. Fuselajes y torpedos."""
        v, f = [], []
        for x, z, w, h in sections:
            for i in range(seg):
                t = TAU * i / seg
                v.append((x, w * math.cos(t), z + h * math.sin(t)))
        for j in range(len(sections) - 1):
            for i in range(seg):
                k = (i + 1) % seg
                f.append((j * seg + i, j * seg + k, (j + 1) * seg + k, (j + 1) * seg + i))
        f += [tuple(range(seg)), tuple(range(len(v) - seg, len(v)))]
        self.add(mat, v, f)

    def stripe(self, x0, y0, x1, y1, w, z, mat="line", dash=0, gap=0):
        d = math.hypot(x1 - x0, y1 - y0)
        ux, uy = (x1 - x0) / d, (y1 - y0) / d
        t = 0.0
        while t < d:
            e = min(d, t + (dash or d))
            pts = [(x0 + ux * a - uy * s, y0 + uy * a + ux * s) for a, s in ((t, -w / 2), (e, -w / 2), (e, w / 2), (t, w / 2))]
            self.add(mat, [(x, y, z) for x, y in pts], [(0, 1, 2, 3)])
            t = e + gap
            if not dash:
                break

    def ring(self, x, y, z, r, w, mat="line", seg=48):
        v = []
        for i in range(seg):
            t = TAU * i / seg
            v += [(x + (r - w / 2) * math.cos(t), y + (r - w / 2) * math.sin(t), z), (x + (r + w / 2) * math.cos(t), y + (r + w / 2) * math.sin(t), z)]
        self.add(mat, v, [(2 * i, 2 * i + 1, (2 * i + 3) % (2 * seg), (2 * i + 2) % (2 * seg)) for i in range(seg)])

    def text(self, s, x, y, z, size, mat, side=False, rot=0):
        self.texts.append((s, (x, y, z), size, mat, side, rot))

    # -- casco
    def hull(self, L, B, draft, deck, rake=0.05, flare=0.22, transom=0.8, fine=1.9, entry=0.55, mats=("hull", "deck")):
        """Casco por secciones. deck: altura de cubierta, función de s∈[0,1] (popa→proa)."""
        n = 72
        deckf = deck if callable(deck) else (lambda s: deck)

        def shape(s, p, tr):
            if s < 0.25:
                k = s / 0.25
                return tr + (1 - tr) * math.sin(k * math.pi / 2)
            if s > entry:
                return max(0.0, 1 - ((s - entry) / (1 - entry)) ** p)
            return 1.0

        self.deck_half = lambda s: max(0.12, B / 2 * shape(s, fine + 0.7, transom + 0.08))
        above = [1, 0.8, 0.6, 0.4, 0.2, 0.06]
        below = [0, 0.15, 0.4, 0.65, 0.85, 1.0]
        rows = []
        for i in range(n + 1):
            s = 1 - (1 - i / n) ** 1.0
            dz = deckf(s)
            hd, hw = self.deck_half(s), B / 2 * (1 - flare * 0.35) * shape(s, fine - 0.45, transom)
            row = []
            for a in above:
                stem = L - rake * L * (1 - a) ** 1.15
                row.append((s * stem, max(0.10, hw + (hd - hw) * a ** 1.5), dz * a))
            for b in below:
                stem = L * (1 - rake) - 0.012 * L * b
                rise = draft * (max(0, (0.16 - s) / 0.16) ** 1.4) * 0.72
                fat = 1.5 + 3.2 * math.sin(min(1, max(0, s)) * math.pi)
                w = hw * max(0.0, 1 - b ** fat) ** (1 / fat)
                row.append((s * stem, max(0.08, w), -(draft - rise) * b))
            rows.append(row)
        m = len(rows[0])
        for sgn in (1, -1):
            for lo, hi, mat in ((0, len(above) - 1, mats[0]), (len(above) - 1, len(above) + 1, "boot"), (len(above) + 1, m - 1, "bottom")):
                v, f = [], []
                w = hi - lo + 1
                for r in rows:
                    v += [(x, y * sgn, z) for x, y, z in r[lo : hi + 1]]
                for i in range(n):
                    for j in range(w - 1):
                        q = (i * w + j, (i + 1) * w + j, (i + 1) * w + j + 1, i * w + j + 1)
                        f.append(q if sgn < 0 else q[::-1])
                self.add(mat, v, f)
        v, f = [], []
        for r in rows:
            x, y, z = r[0]
            v += [(x, -y, z), (x, y, z)]
        self.add(mats[1], v, [(2 * i, 2 * i + 2, 2 * i + 3, 2 * i + 1) for i in range(n)])
        r = rows[0]
        v = [(x, y, z) for x, y, z in r] + [(x, -y, z) for x, y, z in r]
        self.add(mats[0], v, [(j, j + 1, m + j + 1, m + j) for j in range(m - 1)])
        self.L, self.deckf = L, deckf

    # -- equipo naval
    def rails(self, s0, s1, inset=0.25, sides=(1, -1), z=0.0, step=2.2):
        for sgn in sides:
            prev = None
            k = int((s1 - s0) * self.L / step)
            for i in range(k + 1):
                s = s0 + (s1 - s0) * i / k
                p = (s * self.L, sgn * max(0.1, self.deck_half(s) - inset), self.deckf(s) + z)
                self.tube(p, (p[0], p[1], p[2] + 1.1), 0.045, "steel", seg=4)
                if prev:
                    for h in (0.55, 1.1):
                        self.tube((prev[0], prev[1], prev[2] + h), (p[0], p[1], p[2] + h), 0.035, "steel", seg=4)
                prev = p

    def windows(self, x0, x1, y0, y1, z, h=0.9, step=1.35, pad=0.03):
        """Banda de ventanas en las cuatro caras de un bloque."""
        def row(a0, a1, place):
            k = max(1, int((a1 - a0) / step))
            w = (a1 - a0) / k
            for i in range(k):
                place(a0 + i * w + w * 0.12, a0 + (i + 1) * w - w * 0.12)
        for y in (y0 - pad, y1 + pad):
            row(x0 + 0.4, x1 - 0.4, lambda a, b, y=y: self.box(a, b, y - 0.02, y + 0.02, z, z + h, "glass"))
        for x in (x0 - pad, x1 + pad):
            row(y0 + 0.4, y1 - 0.4, lambda a, b, x=x: self.box(x - 0.02, x + 0.02, a, b, z, z + h, "glass"))

    def doors(self, xs, y, z, mat="dark"):
        for x in xs:
            self.box(x - 0.42, x + 0.42, y - 0.05, y + 0.05, z + 0.15, z + 2.0, mat)

    def gun(self, x, z, s=1.0, rot=0):
        with self.push(x, 0, z, rot, s):
            self.tube((0, 0, 0), (0, 0, 0.5), 2.3, "dark", seg=24)
            v = [(-2.7, -1.7, 0.4), (2.0, -1.7, 0.4), (3.2, 0, 0.5), (2.0, 1.7, 0.4), (-2.7, 1.7, 0.4),
                 (-2.0, -1.0, 2.9), (0.4, -0.9, 2.9), (1.0, 0, 2.6), (0.4, 0.9, 2.9), (-2.0, 1.0, 2.9)]
            self.add("sup", v, [(i, (i + 1) % 5, 5 + (i + 1) % 5, 5 + i) for i in range(5)] + [(5, 6, 7, 8, 9)])
            self.tube((1.6, 0, 1.7), (3.6, 0, 1.85), 0.34, "sup")
            self.tube((3.6, 0, 1.85), (8.4, 0, 2.25), 0.15, "steel", 0.12)
            self.tube((8.2, 0, 2.23), (8.9, 0, 2.29), 0.2, "dark")

    def ciws(self, x, y, z, rot=0, s=1.0):
        with self.push(x, y, z, rot, s):
            self.tube((0, 0, 0), (0, 0, 0.7), 1.15, "sup")
            self.box(-0.8, 0.8, -0.85, 0.85, 0.7, 2.1, "sup", 0.2, 0.2, 0.1)
            self.tube((-0.1, 0, 2.0), (-0.1, 0, 3.1), 0.62, "white")
            self.dome(-0.1, 0, 3.1, 0.62, "white")
            for dy in (-0.12, 0.12):
                self.tube((0.6, dy, 1.5), (2.5, dy, 1.7), 0.09, "dark")

    def vls(self, x, y, z, cols, rows, cell=1.05, mat="sup"):
        w, h = cols * cell, rows * cell
        self.box(x - 0.4, x + w + 0.4, y - h / 2 - 0.4, y + h / 2 + 0.4, z, z + 0.35, mat)
        for i in range(cols):
            for j in range(rows):
                a, b = x + i * cell, y - h / 2 + j * cell
                self.box(a + 0.1, a + cell - 0.1, b + 0.1, b + cell - 0.1, z + 0.35, z + 0.47, "dark" if (i // 4 + j // 4) % 2 else "steel")

    def canisters(self, x, y, z, n=4, rot=90, length=5.2, r=0.42, tilt=0.32):
        """Lanzadores inclinados de misiles antibuque."""
        with self.push(x, y, z, rot):
            self.box(-length * 0.35, length * 0.35, -n * 0.25 - 0.2, n * 0.25 + 0.2, 0, 0.35, "dark")
            for i in range(n):
                yy = (i % (n // 2) - (n // 2 - 1) / 2) * (2.3 * r)
                zz = 0.7 + (i // (n // 2)) * 2.1 * r
                self.tube((-length / 2, yy, zz), (length / 2, yy, zz + length * tilt), r, "sup")
                self.tube((length / 2, yy, zz + length * tilt), (length / 2 + 0.12, yy, zz + length * tilt + 0.04), r * 1.08, "dark")

    def radar_bar(self, x, y, z, w=7.0, h=1.5, rot=20):
        with self.push(x, y, z, rot):
            self.tube((0, 0, -1.0), (0, 0, 0.1), 0.35, "sup")
            self.box(-0.25, 0.3, -w / 2, w / 2, 0.1, 0.1 + h, "radar", 0.1, 0, 0.2)
            for i in range(int(w / 0.7)):
                self.box(0.3, 0.36, -w / 2 + 0.25 + i * 0.7, -w / 2 + 0.33 + i * 0.7, 0.2, h, "steel")

    def panel(self, x, y, z, r, axis, mat="radar"):
        """Antena plana octogonal (radar de matriz en fase)."""
        pts = [(r * math.cos(TAU * (i + 0.5) / 8), r * math.sin(TAU * (i + 0.5) / 8)) for i in range(8)]
        sgn = 1 if axis[0] != "-" else -1
        k = axis[-1]
        for rr, off, m in ((1.12, 0.06, "dark"), (1.0, 0.1, mat)):
            v = [(x + off * sgn, y + a * rr, z + b * rr) if k == "x" else (x + a * rr, y + off * sgn, z + b * rr) for a, b in pts]
            self.add(m, v, [tuple(range(8))])

    def whips(self, pts, h=8, r=0.05):
        for x, y, z in pts:
            self.tube((x, y, z), (x, y, z + h), r, "dark", r * 0.6, seg=5)
            self.tube((x, y, z), (x, y, z + 0.8), 0.16, "white", seg=6)

    def yard(self, x, z, w, mat="sup"):
        self.tube((x, -w / 2, z), (x, w / 2, z), 0.1, mat, seg=6)
        for i in range(5):
            y = -w / 2 + w * i / 4
            self.tube((x, y, z), (x, y, z + 0.9 + 0.4 * (i % 2)), 0.07, "dark", seg=5)

    def rafts(self, xs, y, z):
        for x in xs:
            self.tube((x - 0.75, y, z + 0.5), (x + 0.75, y, z + 0.5), 0.38, "white")
            for d in (-0.4, 0.4):
                self.tube((x + d - 0.04, y, z + 0.5), (x + d + 0.04, y, z + 0.5), 0.41, "dark")

    def rhib(self, x, y, z, rot=0, s=1.0):
        with self.push(x, y, z, rot, s):
            self.loft([(-3.6, 0.7, 1.0, 0.5), (1.4, 0.7, 1.05, 0.5), (3.0, 0.9, 0.6, 0.35), (3.7, 1.0, 0.1, 0.1)], "orange")
            self.box(-3.0, 1.8, -0.6, 0.6, 0.9, 1.25, "dark")
            self.box(-1.2, 0.2, -0.4, 0.4, 1.2, 2.0, "sup", 0.3)

    def helipad(self, x, y, z, r=6.0, letter="H"):
        self.ring(x, y, z, r, 0.35)
        self.ring(x, y, z, 0.8, 0.25)
        self.stripe(x - r, y, x + r, y, 0.25, z, dash=1.2, gap=0.8)

    def running_gear(self, x, y, z, shaft=18, r=2.1):
        for sgn in (1, -1):
            self.tube((x, y * sgn, z), (x + shaft, y * sgn * 0.8, z + 1.6), 0.28, "steel")
            self.tube((x - 0.9, y * sgn, z), (x + 0.4, y * sgn, z), 0.42, "bronze", 0.5)
            for i in range(5):
                with self.push(x - 0.2, y * sgn, z):
                    a = TAU * i / 5 + 0.3
                    c, s = math.cos(a), math.sin(a)
                    v = [(-0.15, 0.3 * c, 0.3 * s), (0.35, r * c - 0.6 * s, r * s + 0.6 * c), (0.0, r * 1.05 * c, r * 1.05 * s), (-0.35, r * c + 0.6 * s, r * s - 0.6 * c)]
                    self.add("bronze", v, [(0, 1, 2, 3)])
            self.box(x - 5.0, x - 2.2, y * sgn - 0.18, y * sgn + 0.18, z - r, z + 2.6, "bottom", 0.4, -0.3)

    def anchor(self, s, z):
        for sgn in (1, -1):
            y = sgn * (self.deck_half(s) * 0.86)
            x = s * self.L
            self.tube((x, y, z), (x, y + sgn * 0.5, z), 0.55, "dark")
            self.tube((x, y + sgn * 0.55, z - 1.6), (x, y + sgn * 0.4, z), 0.16, "black", seg=6)
            self.tube((x - 0.8, y + sgn * 0.5, z - 1.3), (x + 0.8, y + sgn * 0.5, z - 1.3), 0.18, "black", seg=6)

    # -- aeronaves
    def jet(self, x, y, z, rot=0, body="jet", gear=True):
        with self.push(x, y, z, rot):
            h = 1.9 if gear else 0
            with self.push(0, 0, h):
                self.loft([(-7.2, 0.1, 0.75, 0.55), (-4.5, 0.1, 1.35, 0.7), (0, 0.1, 1.4, 0.75), (3.2, 0.1, 0.95, 0.7), (5.5, 0.05, 0.6, 0.5), (7.6, -0.05, 0.1, 0.1)], body)
                for s in (1, -1):
                    w = lambda pts, zz, t, m: self.prism([(a, b * s) for a, b in (pts if s > 0 else pts[::-1])], zz - t, zz + t, m)
                    w([(2.2, 1.0), (-3.4, 5.3), (-4.8, 5.3), (-4.6, 1.0)], 0.1, 0.08, body + "2" if body == "jet" else body)
                    w([(5.0, 0.4), (2.2, 1.5), (0.5, 1.2), (0.5, 0.4)], 0.25, 0.05, body)
                    w([(-5.2, 0.9), (-7.2, 3.1), (-8.3, 3.1), (-7.6, 0.8)], 0.0, 0.06, body)
                    v = [(-4.4, s * 1.0, 0.5), (-7.2, s * 1.05, 0.5), (-7.9, s * 1.9, 3.1), (-6.7, s * 1.9, 3.1)]
                    self.add("jet2", v + [(a, b + 0.12 * s, c) for a, b, c in v], [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)])
                    self.tube((-7.2, s * 0.62, 0.1), (-8.1, s * 0.62, 0.1), 0.5, "dark", 0.4)
                    self.tube((-1.6, s * 3.0, -0.35), (1.6, s * 3.0, -0.35), 0.16, "white", seg=8)
                    self.box(1.0, 3.0, s * 1.1 - 0.35, s * 1.1 + 0.35, -0.5, 0.35, "dark")
                with self.push(3.1, 0, 0.55, 0, 1, 0.42):
                    self.dome(0, 0, 0, 1.7, "glass", 0.48)
            if gear:
                for a, b in ((4.2, 0), (-2, 1.2), (-2, -1.2)):
                    self.tube((a, b, 0.3), (a, b, 1.6), 0.1, "steel", seg=6)
                    self.tube((a, b - 0.15, 0.35), (a, b + 0.15, 0.35), 0.35, "black")

    def heli(self, x, y, z, rot=0, blades=True, folded=False):
        with self.push(x, y, z, rot):
            self.loft([(-3.2, 2.0, 0.5, 0.6), (-1.5, 1.6, 1.05, 1.1), (1.8, 1.55, 1.1, 1.15), (3.6, 1.35, 0.85, 0.8), (4.8, 1.15, 0.2, 0.25)], "jet")
            self.loft([(-9.0, 2.5, 0.16, 0.2), (-3.0, 2.05, 0.48, 0.55)], "jet")
            self.box(-2.0, 1.6, -0.7, 0.7, 2.5, 3.3, "jet2", 0.6, 0.5, 0.15)
            self.box(2.4, 4.2, -0.75, 0.75, 1.5, 2.25, "glass", 1.0, 0, 0.15)
            v = [(-8.4, 0, 2.5), (-9.6, 0, 4.7), (-8.8, 0, 4.8), (-7.6, 0, 2.6)]
            self.add("jet2", [(a, 0.1, c) for a, _, c in v] + [(a, -0.1, c) for a, _, c in v], [(0, 1, 2, 3), (7, 6, 5, 4), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6)])
            self.box(-8.9, -7.9, -1.5, 1.5, 2.6, 2.7, "jet2")
            self.tube((0, 0, 3.2), (0, 0, 3.9), 0.2, "dark")
            if blades:
                for i in range(4):
                    a = math.radians((180 + (i - 1.5) * 7) if folded else i * 90 + 28)
                    d = (math.cos(a), math.sin(a))
                    n = (-d[1] * 0.24, d[0] * 0.24)
                    v = [(d[0] * r + n[0] * k, d[1] * r + n[1] * k, 3.85 - 0.02 * r) for r, k in ((0.3, -1), (7.0, -1), (7.0, 1), (0.3, 1))]
                    self.add("dark", v, [(0, 1, 2, 3)])
            for a, b in ((2.6, 0), (-1.2, 1.2), (-1.2, -1.2)):
                self.tube((a, b - 0.15, 0.35), (a, b + 0.15, 0.35), 0.35, "black")
                self.tube((a, b, 0.35), (a, b * 0.7, 1.0), 0.09, "steel", seg=6)

    # -- a Blender
    def build(self, mats):
        for name, (V, F) in self.parts.items():
            me = bpy.data.meshes.new(name)
            me.from_pydata(V, [], F)
            me.materials.append(mats[name])
            me.update()
            bpy.context.collection.objects.link(bpy.data.objects.new(name, me))
        for s, pos, size, mat, side, rot in self.texts:
            cu = bpy.data.curves.new("t", "FONT")
            cu.body, cu.size, cu.align_x, cu.align_y = s, size, "CENTER", "CENTER"
            cu.offset = size * 0.018
            cu.materials.append(mats[mat])
            o = bpy.data.objects.new("t", cu)
            o.location = pos
            o.visible_shadow = False
            o.rotation_euler = (math.pi / 2 if side else 0, 0, math.radians(rot))
            bpy.context.collection.objects.link(o)
