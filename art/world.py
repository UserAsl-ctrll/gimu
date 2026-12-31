"""Genera el escenario: islas, ciudad portuaria y mar en mosaico.

Uso: python world.py [--draft] [sea|islas...]
Las posiciones de los objetivos (en metros, centro de la isla) deben coincidir
con lib/sim/scenario.dart.
"""
import math
import random
import sys
from pathlib import Path

import bpy
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

sys.path.insert(0, str(Path(__file__).parent))
from kit import Builder, material  # noqa: E402
from render import reset, save, sun, view  # noqa: E402

OUT = Path(__file__).parent.parent / "assets" / "world"


def fbm(shape, seed, octaves=6, base=90.0):
    r = np.random.default_rng(seed)
    out = np.zeros(shape)
    for o in range(octaves):
        n = gaussian_filter(r.standard_normal(shape), base / 2**o, mode="wrap")
        out += n / n.std() * 0.5**o
    return out / out.std()


def sstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


class Island:
    """Campo de alturas en metros con zonas aplanadas para construir."""

    step = 4.0

    def __init__(self, w, h, seed, relief=60, rough=0.33):
        self.w, self.h = w, h
        nx, ny = int(w / self.step), int(h / self.step)
        self.x = np.linspace(-w / 2, w / 2, nx)
        self.y = np.linspace(-h / 2, h / 2, ny)
        X, Y = np.meshgrid(self.x, self.y)
        n = fbm((ny, nx), seed, base=min(nx, ny) / 9)
        d = np.sqrt((X / (w * 0.40)) ** 2 + (Y / (h * 0.40)) ** 2)
        f = 1 - d + n * rough * 0.42
        self.z = np.where(f > 0, 2 + relief * np.clip(f, 0, None) ** 1.5 * (1 + 0.35 * n), f * 85)
        self.X, self.Y, self.rng = X, Y, random.Random(seed)

    def flatten(self, x0, x1, y0, y1, z, soft=45):
        dx = np.maximum(np.maximum(x0 - self.X, self.X - x1), 0)
        dy = np.maximum(np.maximum(y0 - self.Y, self.Y - y1), 0)
        k = 1 - sstep(0, soft, np.hypot(dx, dy)) if soft else (dx + dy == 0).astype(float)
        self.z = self.z * (1 - k) + z * k

    def at(self, x, y):
        j = int(np.clip((x + self.w / 2) / self.step, 0, len(self.x) - 1))
        i = int(np.clip((y + self.h / 2) / self.step, 0, len(self.y) - 1))
        return float(self.z[i, j])

    def mesh(self):
        gy, gx = np.gradient(self.z, self.step)
        slope = np.hypot(gx, gy)
        n = fbm(self.z.shape, 5, base=7)
        n2 = fbm(self.z.shape, 9, base=22)
        c = lambda h: np.array([(int(h[i : i + 2], 16) / 255) ** 2.2 for i in (1, 3, 5)])
        col = np.broadcast_to(c("#6f7348"), (*self.z.shape, 3)).copy()
        mix = lambda k, h: col.__setitem__(slice(None), col * (1 - k[..., None]) + c(h) * k[..., None])
        mix(sstep(-0.6, 1.0, n2) * 0.7, "#8d8258")
        mix(sstep(0.0, 1.2, n) * 0.75, "#454f2e")
        mix(sstep(0.35, 0.75, slope + n * 0.08), "#85796a")
        mix(1 - sstep(2.5, 6.0, self.z + n * 0.8), "#cdb98a")
        mix(1 - sstep(-3.0, 0.6, self.z), "#7fae9d")
        mix(1 - sstep(-16.0, -3.0, self.z), "#2d6a78")
        ny, nx = self.z.shape
        me = bpy.data.meshes.new("terrain")
        zc = np.where(self.z < 0, self.z * 0.15, self.z)
        V = np.stack([self.X, self.Y, zc], -1).reshape(-1, 3)
        i = np.arange((ny - 1) * nx).reshape(ny - 1, nx)[:, :-1].ravel()
        me.from_pydata(V.tolist(), [], np.stack([i, i + 1, i + nx + 1, i + nx], -1).tolist())
        a = me.color_attributes.new("c", "FLOAT_COLOR", "POINT")
        a.data.foreach_set("color", np.concatenate([col, np.ones((ny, nx, 1))], -1).astype(np.float32).ravel())
        m = material("terrain", "#ffffff", 0.95)
        N, L = m.node_tree.nodes, m.node_tree.links
        v = N.new("ShaderNodeVertexColor")
        v.layer_name = "c"
        L.new(v.outputs[0], next(k for k in N if k.type == "BSDF_PRINCIPLED").inputs["Base Color"])
        me.materials.append(m)
        me.polygons.foreach_set("use_smooth", np.ones(len(me.polygons), bool))
        bpy.context.collection.objects.link(bpy.data.objects.new("terrain", me))


MATS = {
    "road": ("#4a4a48", 0.95), "roof1": ("#a65f42", 0.9), "roof2": ("#b7ab97", 0.9), "roof3": ("#8b8f90", 0.8),
    "roof4": ("#8f5540", 0.9), "roof5": ("#d2cbbb", 0.9), "wall": ("#c9bfa9", 0.9), "tower": ("#8fa0a8", 0.35),
    "concrete": ("#9b978c", 0.9), "tank": ("#d5d5cd", 0.5), "steel": ("#6d7478", 0.5), "tree": ("#33402a", 1.0),
    "tree2": ("#46532f", 1.0), "crane": ("#b9482f", 0.6), "sand": ("#b7a271", 1.0), "sup": ("#66706a", 0.7),
    "dark": ("#24282b", 0.6), "white": ("#dcdcd6", 0.6), "radar": ("#30373b", 0.5), "c1": ("#9c3f33", 0.7),
    "c2": ("#2f5f86", 0.7), "c3": ("#c08a35", 0.7), "line": ("#d9d8cf", 0.8), "yellow": ("#c79a2c", 0.8),
}


def city(b, isl, x0, x1, y0, y1, centre, hi=46):
    r = isl.rng
    bw, bh, st = 62, 46, 11
    z = isl.at((x0 + x1) / 2, (y0 + y1) / 2)
    b.box(x0 - st, x1 + st, y0 - st, y1 + st, z - 3, z + 0.3, "road")
    x = x0
    while x < x1 - 8:
        y = y0
        while y < y1 - 8:
            xe, ye = min(x + bw, x1), min(y + bh, y1)
            b.box(x, xe, y, ye, z, z + 0.6, "concrete")
            if r.random() < 0.09:
                for _ in range(26):
                    tree(b, r, r.uniform(x + 3, xe - 3), r.uniform(y + 3, ye - 3), z)
            else:
                d = math.hypot((x + xe) / 2 - centre[0], ((y + ye) / 2 - centre[1]) * 1.3)
                nx, ny = r.choice([(2, 2), (3, 2), (2, 1), (4, 2), (3, 2)])
                for i in range(nx):
                    for j in range(ny):
                        a0, a1 = x + (xe - x) * i / nx + 1.4, x + (xe - x) * (i + 1) / nx - 1.4
                        c0, c1 = y + (ye - y) * j / ny + 1.4, y + (ye - y) * (j + 1) / ny - 1.4
                        if a1 - a0 < 4 or c1 - c0 < 4 or r.random() < 0.05:
                            continue
                        h = 6 + r.random() * 9 + (hi * r.random() ** 1.6 if d < 170 else 0)
                        tall = h > 28
                        b.box(a0, a1, c0, c1, z, z + h, "tower" if tall else "wall", top=r.choice(["roof3", "roof2"] if tall else ["roof1", "roof1", "roof4", "roof2", "roof5"]))
                        for _ in range(r.randint(1, 3)):
                            p, q = r.uniform(a0 + 1, a1 - 3), r.uniform(c0 + 1, c1 - 3)
                            b.box(p, p + 2, q, q + 2, z + h, z + h + 1.6, "steel")
            y += bh + st
        x += bw + st


def tree(b, r, x, y, z):
    b.dome(x, y, z, r.uniform(2.2, 4.4), r.choice(["tree", "tree2"]), 1.1, seg=7)


def forest(b, isl, n, avoid):
    r, k = isl.rng, 0
    for _ in range(n * 12):
        x, y = r.uniform(-isl.w / 2, isl.w / 2), r.uniform(-isl.h / 2, isl.h / 2)
        z = isl.at(x, y)
        if z > 7 and not any(a < x < c and d < y < e for a, c, d, e in avoid) and math.sin(x * 0.021) + math.cos(y * 0.027 + x * 0.008) > 0.1:
            tree(b, r, x, y, z - 0.4)
            k += 1
            if k >= n:
                break


def port(b, isl, x0, x1, yq, z=4.5, piers=3):
    """Muelle orientado al sur (yq = línea de atraque)."""
    r = isl.rng
    b.box(x0, x1, yq, yq + 110, -6, z, "concrete")
    for i in range(piers):
        x = x0 + 60 + (x1 - x0 - 120) * i / max(1, piers - 1)
        b.box(x - 13, x + 13, yq - 190, yq, -6, z, "concrete")
        b.stripe(x, yq - 186, x, yq, 0.8, z + 0.05, "yellow", 6, 5)
        for y in range(int(yq - 180), int(yq), 16):
            for s in (-12.5, 12.5):
                b.tube((x + s, y, z), (x + s, y, z + 1.2), 0.7, "dark", seg=6)
    for i in range(piers + 1):  # grúas pórtico
        x = x0 + 40 + (x1 - x0 - 80) * i / piers
        y = yq + 14
        for dx in (-9, 9):
            for dy in (-9, 9):
                b.tube((x + dx, y + dy, z), (x + dx * 0.6, y + dy, z + 32), 0.9, "crane", seg=6)
        b.box(x - 7, x + 7, y - 11, y + 11, z + 30, z + 33, "crane")
        b.box(x - 1.8, x + 1.8, y - 52, y + 24, z + 34, z + 37, "crane")
        b.box(x - 3, x + 3, y + 12, y + 20, z + 37, z + 41, "white")
    for i in range(int((x1 - x0) / 15)):  # contenedores
        for j in range(4):
            if r.random() < 0.72:
                x, y = x0 + 8 + i * 15, yq + 34 + j * 6.2
                b.box(x, x + 12, y, y + 5, z, z + 2.6 * r.randint(1, 4), r.choice(["c1", "c2", "c3", "roof3", "white"]))
    k = int((x1 - x0) / 62)
    for i in range(k):  # almacenes
        x = x0 + 6 + i * 62
        b.box(x, x + 52, yq + 66, yq + 100, z, z + 11, "wall", top="roof3")
        for t in range(6):
            b.box(x + 4 + t * 8, x + 7 + t * 8, yq + 70, yq + 96, z + 11, z + 11.6, "roof5")


def battery(b, isl, x, y, rot):
    z = isl.at(x, y)
    b.tube((x, y, z - 6), (x, y, z + 0.5), 46, "sand", seg=40)
    b.ring(x, y, z + 0.6, 38, 1.2, "concrete")
    for a in (-55, 0, 55):
        t = math.radians(rot + a)
        px, py = x + 25 * math.cos(t), y + 25 * math.sin(t)
        b.tube((px, py, z), (px, py, z + 2.4), 11, "sand", 9.5, seg=20)
        b.tube((px, py, z + 2.4), (px, py, z + 2.6), 8, "concrete", seg=20)
        with b.push(px, py, z + 2.6, rot + a * 0.4):
            b.box(-7, 6, -3.2, 3.2, 0, 2.2, "sup")
            for k in (-1.7, 1.7):
                b.tube((-6, k, 2.8), (7, k, 5.6), 1.25, "sup")
                b.tube((7, k, 5.6), (7.4, k, 5.7), 1.35, "dark")
    with b.push(x, y, z, rot):
        b.box(-22, -8, -7, 7, 0, 5, "concrete", 1, 1, 1)
        b.tube((-15, 0, 5), (-15, 0, 9), 0.8, "steel")
        b.box(-15.5, -14.5, -5, 5, 9, 11.4, "radar")


def radar_station(b, isl, x, y):
    z = isl.at(x, y)
    b.tube((x, y, z - 8), (x, y, z + 0.6), 40, "concrete", seg=36)
    b.tube((x, y, z), (x, y, z + 9), 12, "sup", 9, seg=20)
    b.dome(x, y, z + 9, 12.5, "white", 1.0, seg=26)
    b.box(x - 32, x - 16, y - 9, y + 9, z, z + 6, "wall", top="roof3")
    b.box(x + 17, x + 29, y - 7, y + 5, z, z + 5, "wall", top="roof3")
    for a in range(0, 360, 90):
        t = math.radians(a + 45)
        p = (x + 30 * math.cos(t), y + 30 * math.sin(t))
        b.tube((*p, z), (*p, z + 24), 0.6, "crane", 0.3, seg=6)


def depot(b, isl, x, y, cols=3, rows=2):
    z = isl.at(x, y)
    b.box(x - cols * 19, x + cols * 19, y - rows * 19, y + rows * 19, z - 5, z + 0.5, "concrete")
    for i in range(cols):
        for j in range(rows):
            cx, cy = x + (i - (cols - 1) / 2) * 36, y + (j - (rows - 1) / 2) * 36
            b.ring(cx, cy, z + 1.0, 16.5, 1.2, "sand")
            b.tube((cx, cy, z), (cx, cy, z + 13), 12.5, "tank", seg=32)
            b.dome(cx, cy, z + 13, 12.5, "tank", 0.14, seg=32)
            b.ring(cx, cy, z + 13.3, 11.8, 0.5, "steel")
            b.tube((cx, cy, z + 1), (cx, y, z + 1), 0.7, "steel", seg=6)


def airstrip(b, isl, x0, x1, y):
    z = isl.at((x0 + x1) / 2, y) + 0.4
    b.box(x0, x1, y - 18, y + 18, z - 5, z, "road")
    b.stripe(x0 + 40, y, x1 - 40, y, 1.2, z + 0.05, "line", 14, 12)
    for e, s in ((x0, 1), (x1, -1)):
        for k in range(-3, 4):
            b.stripe(e + s * 8, y + k * 4.2, e + s * 30, y + k * 4.2, 2.2, z + 0.05)
    for i in range(4):
        b.box(x0 + 60 + i * 42, x0 + 92 + i * 42, y + 32, y + 60, z - 4, z + 9, "sup", top="roof3")


def kessar(b):
    isl = Island(1840, 1300, 23, relief=95)
    isl.flatten(-430, 430, -230, 200, 6, 120)
    isl.flatten(-380, 380, -520, -250, -12, 60)
    isl.flatten(-620, -430, -170, -30, 6, 60)
    isl.flatten(-600, -480, 130, 250, 16, 70)
    isl.flatten(540, 660, -60, 60, 16, 70)
    isl.flatten(200, 290, 350, 440, 62, 80)
    isl.flatten(-330, 80, 290, 380, 14, 60)
    port(b, isl, -360, 360, -290, piers=4)
    city(b, isl, -410, 410, -165, 215, (40, -20))
    depot(b, isl, -520, -100)
    battery(b, isl, -540, 190, 200)
    battery(b, isl, 600, 0, -40)
    radar_station(b, isl, 245, 395)
    airstrip(b, isl, -330, 80, 335)
    forest(b, isl, 900, [(-440, 430, -300, 240), (-640, -440, -180, 250), (540, 660, -60, 60), (195, 295, 345, 445), (-340, 90, 285, 405)])
    return isl


def talos(b):
    isl = Island(1200, 860, 41, relief=105, rough=0.42)
    isl.flatten(-190, 190, -170, 40, 6, 80)
    isl.flatten(-200, 200, -420, -205, -12, 60)
    isl.flatten(-60, 40, 150, 240, 70, 90)
    isl.flatten(270, 370, -30, 70, 16, 60)
    isl.flatten(-330, -220, -60, 20, 7, 60)
    port(b, isl, -170, 170, -225, piers=2)
    city(b, isl, -170, 170, -100, 30, (0, -40), 8)
    radar_station(b, isl, -10, 195)
    battery(b, isl, 320, 20, -30)
    depot(b, isl, -270, -20, 2, 2)
    forest(b, isl, 520, [(-200, 200, -240, 50), (-60, 45, 145, 245), (265, 375, -35, 75), (-330, -215, -70, 30)])
    return isl


def islet(seed, w, h):
    def make(b):
        isl = Island(w, h, seed, relief=70, rough=0.55)
        forest(b, isl, 260, [])
        return isl
    return make


ISLANDS = dict(kessar=kessar, talos=talos, islet1=islet(7, 700, 520), islet2=islet(77, 560, 640))


def render_island(name, draft):
    sc = reset()
    b = Builder()
    isl = ISLANDS[name](b)
    b.build({k: material(k, *v, wear=0.12) for k, v in MATS.items()})
    isl.mesh()
    sun((0.55, -0.62, -0.85), 3.9, 1.0, (1, 0.93, 0.82))
    ppm = 0.6 if draft else 1.5
    img = view(sc, name, (0, 0, 400), (0, 0, 0), isl.w, isl.h, ppm, 12 if draft else 40, ink=0.18)
    h, w = img.shape[:2]
    z = np.asarray(Image.fromarray(isl.z[::-1].astype(np.float32)).resize((w, h), Image.BICUBIC))
    built = np.zeros_like(z)  # muelles: opacos aunque estén sobre el agua
    for V, F in b.parts.values():
        a = np.array(V)
        a = a[a[:, 2] > 2]
        if len(a):
            j = np.clip(((a[:, 0] + isl.w / 2) * ppm).astype(int), 0, w - 1)
            i = np.clip(((isl.h / 2 - a[:, 1]) * ppm).astype(int), 0, h - 1)
            built[i, j] = 1
    V, F = b.parts["concrete"] if "concrete" in b.parts else ([], [])
    for f in F:
        q = np.array([V[k] for k in f])
        if len(f) == 4 and q[:, 2].min() > 4 and np.ptp(q[:, 2]) < 0.1:
            j0, j1 = ((q[:, 0].min() + isl.w / 2) * ppm, (q[:, 0].max() + isl.w / 2) * ppm)
            i0, i1 = ((isl.h / 2 - q[:, 1].max()) * ppm, (isl.h / 2 - q[:, 1].min()) * ppm)
            built[max(0, int(i0)) : int(i1) + 1, max(0, int(j0)) : int(j1) + 1] = 1
    alpha = np.maximum(sstep(-20, 1.0, z) ** 1.25, built)
    e = np.minimum.reduce([*np.meshgrid(np.minimum(np.arange(w), np.arange(w)[::-1]), np.minimum(np.arange(h), np.arange(h)[::-1]))])
    img[..., 3] = alpha * sstep(0, 40 * ppm, e)
    save(img, OUT / f"{name}.webp", 86)


def render_sea(n=768, size=520.0):
    """Mar estadístico (espectro de Phillips): periódico, así encaja sin costuras."""
    for idx, (wind, seed, chop) in enumerate((((13, 5), 1, 1.0), ((6, -8), 2, 1.0))):
        r = np.random.default_rng(seed)
        k = np.fft.fftfreq(n, size / n) * 2 * np.pi
        KX, KY = np.meshgrid(k, k)
        K = np.hypot(KX, KY)
        K[0, 0] = 1
        V = math.hypot(*wind)
        Lw = V * V / 9.81
        c = (KX * wind[0] + KY * wind[1]) / (K * V)
        P = np.exp(-1 / (K * Lw) ** 2) / K**4 * (0.15 + c**2) * np.exp(-((K * 0.55) ** 2))
        P[0, 0] = 0
        H = np.fft.ifft2(np.fft.fft2(r.standard_normal((n, n))) * np.sqrt(P)).real
        H /= H.std()
        gx = (np.roll(H, -1, 1) - np.roll(H, 1, 1)) * 0.9
        gy = (np.roll(H, -1, 0) - np.roll(H, 1, 0)) * 0.9
        nz = 1 / np.sqrt(1 + gx**2 + gy**2)
        s = np.array([-0.55, -0.5, 0.67])
        lam = np.clip((-gx * s[0] - gy * s[1] + s[2]) * nz, 0, 1)
        spec = np.clip((-gx * -0.36 - gy * -0.33 + 0.87) * nz, 0, 1) ** 60
        rgb = lambda h: np.array([int(h[i : i + 2], 16) / 255 for i in (1, 3, 5)])
        if idx == 0:
            t = np.clip((lam - 0.35) / 0.6, 0, 1)[..., None]
            img = rgb("#0c2a3a") * (1 - t) + rgb("#2b5d70") * t
            img = img + (spec * 0.16)[..., None]
            Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8)).save(OUT / "sea.webp", quality=88)
        else:
            a = np.clip((lam - 0.62) * 0.9 + spec * 0.35, 0, 0.6)
            img = np.dstack([np.full((n, n), 0.62), np.full((n, n), 0.82), np.full((n, n), 0.88), a])
            Image.fromarray((img * 255).astype(np.uint8)).save(OUT / "glint.webp", quality=80)


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    args = [a for a in sys.argv[1:] if not a.startswith("-")]
    for n in args or ["sea", *ISLANDS]:
        render_sea() if n == "sea" else render_island(n, "--draft" in sys.argv)
