"""Ilustraciones: cada barco en la mar, en perspectiva, y la portada. Mismos modelos que las vistas técnicas.

Uso: python art/hero.py [--draft] [title | barco ...]
"""
import math
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector
from PIL import Image

sys.path.insert(0, str(Path(__file__).parent))
from kit import Builder, palette  # noqa: E402
from render import reset, snap, sun  # noqa: E402
from ships import SHIPS  # noqa: E402

OUT = Path(__file__).parent.parent / "assets" / "art"


def node(nt, kind, **inputs):
    n = nt.nodes.new(kind)
    for k, v in inputs.items():
        n.inputs[k.replace("_", " ")].default_value = v
    return n


def ramp(nt, stops, src):
    r = nt.nodes.new("ShaderNodeValToRGB")
    while len(r.color_ramp.elements) < len(stops):
        r.color_ramp.elements.new(0.5)
    for e, (p, c) in zip(r.color_ramp.elements, stops):
        e.position, e.color = p, (*c, 1)
    nt.links.new(src, r.inputs[0])
    return r.outputs[0]


def sky(sc, horizon, zenith, glow, cloud, sun_dir, cover, power, tight=0.0):
    """Cielo pintado: degradado, resplandor junto al sol y nubes en perspectiva."""
    nt = sc.world.node_tree
    nt.nodes.clear()
    L = nt.links.new
    tc, sep = nt.nodes.new("ShaderNodeTexCoord"), nt.nodes.new("ShaderNodeSeparateXYZ")
    L(tc.outputs["Generated"], sep.inputs[0])
    base = ramp(nt, [(0.0, horizon), (0.1, tuple((h + z) / 2 for h, z in zip(horizon, zenith))), (0.55, zenith)], sep.outputs[2])
    dot = nt.nodes.new("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    dot.inputs[1].default_value = Vector(sun_dir).normalized()
    L(tc.outputs["Generated"], dot.inputs[0])
    halo = ramp(nt, [(0.55 + 0.25 * tight, (0, 0, 0)), (0.9 + 0.06 * tight, tuple(g * 0.35 for g in glow)), (0.992 + 0.0075 * tight, glow), (1.0, tuple(g * 5 for g in glow))], dot.outputs["Value"])
    # Nubes: ruido sobre un techo plano, que se aprieta hacia el horizonte.
    up = nt.nodes.new("ShaderNodeMath")
    up.operation = "ADD"
    up.inputs[1].default_value = 0.09
    L(sep.outputs[2], up.inputs[0])
    div = nt.nodes.new("ShaderNodeVectorMath")
    div.operation = "DIVIDE"
    comb = nt.nodes.new("ShaderNodeCombineXYZ")
    for i in range(3):
        L(up.outputs[0], comb.inputs[i])
    L(tc.outputs["Generated"], div.inputs[0])
    L(comb.outputs[0], div.inputs[1])
    noise = node(nt, "ShaderNodeTexNoise", Scale=0.75, Detail=9.0, Roughness=0.58, Distortion=0.35)
    L(div.outputs[0], noise.inputs["Vector"])
    mask = ramp(nt, [(1 - cover - 0.1, (0, 0, 0)), (1 - cover + 0.12, (1, 1, 1))], noise.outputs[0])
    shade = ramp(nt, [(1 - cover, tuple(c * 1.0 for c in cloud)), (1 - cover + 0.2, tuple(c * 0.42 for c in cloud))], noise.outputs[0])
    lit = nt.nodes.new("ShaderNodeMixRGB")
    lit.blend_type = "ADD"
    lit.inputs[0].default_value = 1
    L(base, lit.inputs[1])
    L(halo, lit.inputs[2])
    full = nt.nodes.new("ShaderNodeMixRGB")
    L(mask, full.inputs[0])
    L(lit.outputs[0], full.inputs[1])
    warm = nt.nodes.new("ShaderNodeMixRGB")
    warm.blend_type = "ADD"
    warm.inputs[0].default_value = 0.6
    L(shade, warm.inputs[1])
    L(halo, warm.inputs[2])
    L(warm.outputs[0], full.inputs[2])
    bg = node(nt, "ShaderNodeBackground", Strength=power)
    L(full.outputs[0], bg.inputs[0])
    out = nt.nodes.new("ShaderNodeOutputWorld")
    L(bg.outputs[0], out.inputs[0])


def waves(n=512, size=420.0, wind=(11, 5), height=0.55, seed=3):
    """Oleaje de Phillips, periódico: el mismo trozo sirve para todo el mar."""
    r = np.random.default_rng(seed)
    k = np.fft.fftfreq(n, size / n) * 2 * np.pi
    KX, KY = np.meshgrid(k, k)
    K = np.hypot(KX, KY)
    K[0, 0] = 1
    V = math.hypot(*wind)
    Lw = V * V / 9.81
    P = np.exp(-1 / (K * Lw) ** 2) / K**4 * (0.08 + ((KX * wind[0] + KY * wind[1]) / (K * V)) ** 2) * np.exp(-((K * 0.5) ** 2))
    P[0, 0] = 0
    H = np.fft.ifft2(np.fft.fft2(r.standard_normal((n, n))) * np.sqrt(P)).real
    return H / H.std() * height, size


def sea(ships, color, rough=0.09):
    """Mar con olas, y espuma donde un casco la levanta. ships: (x, y, rumbo, eslora, manga)."""
    H, size = waves()
    n = H.shape[0]
    # Malla fina cerca y gruesa lejos: el horizonte no necesita olas de un metro.
    s = np.linspace(-1, 1, 900)
    ax = np.sign(s) * (np.abs(s) * 260 + np.abs(s) ** 5 * 7000)
    X, Y = np.meshgrid(ax, ax)
    u, v = (X / size * n) % n, (Y / size * n) % n
    i, j = u.astype(int), v.astype(int)
    fu, fv = u - i, v - j
    Z = (H[j % n, i % n] * (1 - fu) + H[j % n, (i + 1) % n] * fu) * (1 - fv) + (H[(j + 1) % n, i % n] * (1 - fu) + H[(j + 1) % n, (i + 1) % n] * fu) * fv
    Z *= np.exp(-np.hypot(X, Y) / 2600)
    foam = np.clip((Z - 1.15) * 0.55, 0, 0.5)
    for sx, sy, a, L, B in ships:
        dx, dy = X - sx, Y - sy
        x, y = dx * math.cos(a) + dy * math.sin(a), np.abs(-dx * math.sin(a) + dy * math.cos(a))
        t = np.clip((L - x) / L, 0, 1)  # 0 en la proa
        half = B / 2 * np.clip(np.minimum(1, (t / 0.34) ** 0.75), 0, 1)
        d = y - half
        along = (x > -4) & (x < L + 1)
        foam += np.where(along, np.exp(-np.clip(d, 0, None) / (0.9 + 2.2 * t)) * (0.85 - 0.35 * t), 0)
        # Bigote de proa y estela.
        arm = B * 0.5 + np.clip(L - x, 0, None) * 0.2
        foam += np.where(x < L - 2, np.exp(-(((y - arm) / (2 + np.clip(L - x, 0, None) * 0.035)) ** 2)) * np.exp(-np.clip(L - x, 0, None) / (L * 0.7)) * 0.95, 0)
        Z += np.where(x < L, np.exp(-(((y - arm) / (4 + np.clip(L - x, 0, None) * 0.03)) ** 2)) * np.exp(-np.clip(L - x, 0, None) / (L * 0.5)) * 0.9, 0)
        back = np.clip(-x, 0, None)
        foam += np.where(x < 0, np.exp(-((y / (B * 0.55 + back * 0.06)) ** 2)) * np.exp(-back / (L * 1.5)) * 0.95, 0)
    m = bpy.data.meshes.new("sea")
    N = len(ax)
    q = np.arange(N * N).reshape(N, N)
    faces = np.stack([q[:-1, :-1], q[:-1, 1:], q[1:, 1:], q[1:, :-1]], -1).reshape(-1, 4)
    m.from_pydata(np.stack([X, Y, Z], -1).reshape(-1, 3).tolist(), [], faces.tolist())
    m.polygons.foreach_set("use_smooth", np.ones(len(faces), bool))
    col = m.attributes.new("foam", "FLOAT", "POINT")
    col.data.foreach_set("value", np.clip(foam, 0, 1.4).ravel().astype(np.float32))
    o = bpy.data.objects.new("sea", m)
    bpy.context.collection.objects.link(o)

    mat = bpy.data.materials.new("sea")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    L = nt.links.new
    water = node(nt, "ShaderNodeBsdfPrincipled", Base_Color=(*color, 1), Roughness=rough, IOR=1.33)
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    rip = node(nt, "ShaderNodeTexNoise", Scale=0.55, Detail=7.0, Roughness=0.62)
    L(geo.outputs["Position"], rip.inputs["Vector"])
    bump = node(nt, "ShaderNodeBump", Strength=0.32, Distance=0.5)
    L(rip.outputs[0], bump.inputs["Height"])
    L(bump.outputs[0], water.inputs["Normal"])
    white = node(nt, "ShaderNodeBsdfPrincipled", Base_Color=(0.86, 0.91, 0.94, 1), Roughness=0.8)
    at = nt.nodes.new("ShaderNodeAttribute")
    at.attribute_name = "foam"
    lace = node(nt, "ShaderNodeTexNoise", Scale=0.42, Detail=10.0, Roughness=0.72, Distortion=1.2)
    L(geo.outputs["Position"], lace.inputs["Vector"])
    add = nt.nodes.new("ShaderNodeMath")
    add.operation = "MULTIPLY_ADD"
    add.inputs[1].default_value = 0.75
    L(at.outputs["Fac"], add.inputs[0])
    L(lace.outputs[0], add.inputs[2])
    k = ramp(nt, [(0.68, (0, 0, 0)), (0.98, (1, 1, 1))], add.outputs[0])
    mix = nt.nodes.new("ShaderNodeMixShader")
    L(k, mix.inputs[0])
    L(water.outputs[0], mix.inputs[1])
    L(white.outputs[0], mix.inputs[2])
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    L(mix.outputs[0], out.inputs[0])
    m.materials.append(mat)


def put(name, x, y, angle):
    """Coloca un barco con la popa en (x, y). Devuelve lo que el mar necesita saber de él."""
    before = set(bpy.data.objects)
    b = Builder()
    L, faction = SHIPS[name](b)
    b.build(palette(faction))
    pts = np.array([v for V, _ in b.parts.values() for v in V])
    low = pts[(pts[:, 2] < 0.5) & (pts[:, 2] > -2)]
    for o in set(bpy.data.objects) - before:
        o.rotation_euler = (0, 0, angle)
        o.location = (x, y, 0)
    return x, y, angle, L, 2 * np.abs(low[:, 1]).max()


def shoot(sc, eye, look, lens, w, h, spp, exposure=0.0):
    cam = bpy.data.cameras.new("c")
    cam.lens, cam.clip_end = lens, 30000
    o = bpy.data.objects.new("c", cam)
    o.location = eye
    o.rotation_euler = (Vector(look) - Vector(eye)).to_track_quat("-Z", "Y").to_euler()
    bpy.context.collection.objects.link(o)
    sc.camera = o
    sc.render.film_transparent = False
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.look = "AgX - Medium High Contrast"
    sc.view_settings.exposure = exposure
    sc.render.resolution_x, sc.render.resolution_y = w, h
    return snap(sc, spp)[..., :3]


def grade(img, cool=(0.0, 0.012, 0.03), punch=1.25):
    """Etalonaje: sombras frías, contraste y algo menos de luz en las esquinas."""
    x = np.clip(img, 0, 1)
    l = x.mean(-1, keepdims=True)
    x = l + (x - l) * 1.28
    x = np.clip(0.44 + (x - 0.44) * punch, 0, 1)
    x = x + np.array(cool) * (1 - l) ** 2
    h, w = x.shape[:2]
    v, u = np.mgrid[-1 : 1 : h * 1j, -1 : 1 : w * 1j]
    return x * (1 - 0.3 * np.clip((u**2 + v**2) / 2, 0, 1) ** 1.3)[..., None]


def save(img, name):
    img = grade(img)
    OUT.mkdir(parents=True, exist_ok=True)
    p = OUT / f"{name}.webp"
    Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8)).save(p, quality=84, method=6)
    print(p.name, img.shape[1], "x", img.shape[0], p.stat().st_size // 1024, "KB", flush=True)


def dawn(sc, d):
    sky(sc, (0.58, 0.27, 0.13), (0.012, 0.07, 0.2), (1.0, 0.42, 0.13), (0.3, 0.17, 0.17), d, 0.52, 1.0, tight=1.0)


def title(draft):
    sc = reset()
    d = (-0.42, 1, 0.075)
    dawn(sc, d)
    sun((-0.8, 0.15, -0.28), 5.0, 2, (1, 0.66, 0.38))
    sun((-0.3, 0.8, -0.5), 0.9, 20, (0.45, 0.62, 1))
    fleet = [put("destroyer", 0, 0, math.radians(-66)), put("carrier", -195, 330, math.radians(-70)), put("frigate", 62, 250, math.radians(-72))]
    sea(fleet, (0.008, 0.035, 0.06))
    k = 0.35 if draft else 1
    save(shoot(sc, (88, -262, 7), (34, -70, 24), 62, int(1500 * k), int(1500 * k), 24 if draft else 96), "title")


def card(name, draft):
    sc = reset()
    vorn = name in ("cruiser", "raider", "corvette")
    d = (-0.75, -0.35, 0.3) if vorn else (-0.6, -0.62, 0.42)
    if vorn:
        sky(sc, (0.5, 0.27, 0.2), (0.05, 0.06, 0.09), (0.9, 0.35, 0.15), (0.2, 0.17, 0.18), d, 0.6, 1.0)
        sun(tuple(-c for c in d), 3.2, 3, (1, 0.72, 0.5))
    else:
        sky(sc, (0.42, 0.62, 0.8), (0.035, 0.14, 0.36), (0.8, 0.6, 0.35), (0.8, 0.8, 0.82), d, 0.47, 0.8)
        sun(tuple(-c for c in d), 4.2, 1.5, (1, 0.9, 0.76))
    s = put(name, 0, 0, 0)
    L = s[3]
    sea([s], (0.02, 0.05, 0.06) if vorn else (0.012, 0.075, 0.13))
    a, r = math.radians(-31), L * 0.98
    look = (L * 0.52, 0, L * 0.05)
    eye = (L * 0.5 + r * math.cos(a), r * math.sin(a), L * 0.055 + 3)
    k = 0.5 if draft else 1
    save(shoot(sc, eye, look, 34, int(1080 * k), int(608 * k), 16 if draft else 64, exposure=0.75 if vorn else 0.0), name)


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("-")]
    draft = "--draft" in sys.argv
    for n in args or ["title", *SHIPS]:
        title(draft) if n == "title" else card(n, draft)
