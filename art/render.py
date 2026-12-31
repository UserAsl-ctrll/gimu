"""Genera las vistas (planta y perfil) de cada barco.

Uso: python render.py [--draft] [nombre ...]
Un único modelo produce ambas vistas, así siempre coinciden.
"""
import math
import sys
import tempfile
from pathlib import Path

import bpy
import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).parent))
from kit import Builder, palette  # noqa: E402
from ships import SHIPS  # noqa: E402

OUT = Path(__file__).parent.parent / "assets" / "ships"
PPM = 10  # píxeles por metro


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.use_denoising = True
    sc.render.film_transparent = True
    sc.view_settings.view_transform = "Standard"
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.use_nodes = True
    bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs[0].default_value = (0.62, 0.74, 0.9, 1)
    bg.inputs[1].default_value = 0.75
    return sc


def sun(direction, power, angle=2.0, color=(1, 0.95, 0.86)):
    from mathutils import Vector
    d = bpy.data.lights.new("sun", "SUN")
    d.energy, d.angle, d.color = power, math.radians(angle), color
    o = bpy.data.objects.new("sun", d)
    o.rotation_euler = Vector(direction).to_track_quat("-Z", "Y").to_euler()
    bpy.context.collection.objects.link(o)
    return o


def outline_material():
    """Codifica normal y profundidad para extraer el entintado de aristas."""
    m = bpy.data.materials.new("outline")
    m.use_nodes = True
    N, L = m.node_tree.nodes, m.node_tree.links
    N.clear()
    g = N.new("ShaderNodeNewGeometry")
    v = N.new("ShaderNodeVectorMath")
    v.operation = "MULTIPLY_ADD"
    v.inputs[1].default_value = v.inputs[2].default_value = (0.5, 0.5, 0.5)
    e = N.new("ShaderNodeEmission")
    o = N.new("ShaderNodeOutputMaterial")
    L.new(g.outputs["True Normal"], v.inputs[0])
    L.new(v.outputs[0], e.inputs[0])
    L.new(e.outputs[0], o.inputs[0])
    return m


def snap(sc, samples):
    with tempfile.TemporaryDirectory() as d:
        sc.cycles.samples = samples
        sc.render.image_settings.file_format = "PNG"
        sc.render.filepath = d + "/r.png"
        bpy.ops.render.render(write_still=True)
        return np.asarray(Image.open(d + "/r.png").convert("RGBA")).astype(np.float32) / 255


def view(sc, name, loc, rot, w_m, h_m, ppm, samples, ink=0.55):
    cam = bpy.data.cameras.new("c")
    cam.type = "ORTHO"
    cam.ortho_scale = max(w_m, h_m)
    cam.clip_end = 1000
    o = bpy.data.objects.new("c", cam)
    o.location, o.rotation_euler = loc, rot
    bpy.context.collection.objects.link(o)
    sc.camera = o
    sc.render.resolution_x, sc.render.resolution_y = int(w_m * ppm), int(h_m * ppm)
    img = snap(sc, samples)
    # entintado: aristas donde cambia la normal o la silueta
    sc.view_layers[0].material_override = outline_material()
    sc.cycles.use_denoising = False
    n = snap(sc, 8)
    sc.view_layers[0].material_override = None
    sc.cycles.use_denoising = True
    rgb = n[..., :3] * n[..., 3:]
    dx = np.abs(np.diff(rgb, axis=1, prepend=rgb[:, :1])).sum(-1)
    dy = np.abs(np.diff(rgb, axis=0, prepend=rgb[:1])).sum(-1)
    e = np.clip((dx + dy - 0.12) * 1.1, 0, 1)
    img[..., :3] *= (1 - ink * e)[..., None]
    return img


def save(img, path, quality=90):
    path.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8)).save(path, quality=quality, method=6)
    print(path.name, img.shape[1], "x", img.shape[0], path.stat().st_size // 1024, "KB", flush=True)


def render_ship(name, draft):
    sc = reset()
    b = Builder()
    L, faction = SHIPS[name](b)
    b.build(palette(faction))
    ppm, spp = (5, 12) if draft else (PPM, 48)
    pts = np.array([v for V, _ in b.parts.values() for v in V])
    lo, hi = pts.min(0), pts.max(0)
    beam = 2 * max(abs(lo[1]), abs(hi[1])) + 2
    cx, wx = L / 2, 2 * max(L / 2 - lo[0], hi[0] - L / 2) + 2
    s = sun((0.45, -0.6, -1.0), 3.6)
    top = view(sc, "top", (cx, 0, 200), (0, 0, 0), wx, beam, ppm, spp)
    bpy.data.objects.remove(s)
    sun((0.5, 0.75, -0.8), 3.8)
    z0, z1 = lo[2] - 0.5, hi[2] + 1
    side = view(sc, "side", (cx, -200, (z0 + z1) / 2), (math.pi / 2, 0, 0), wx, z1 - z0, ppm, spp)
    save(top, OUT / f"{name}_top.webp")
    save(side, OUT / f"{name}_side.webp")
    print(f"META {name}: length={L} top={wx:.1f}x{beam:.1f} side={wx:.1f}x{z1-z0:.1f} waterline={-z0/(z1-z0):.4f}", flush=True)


def render_aircraft(draft):
    for kind in ("jet", "heli"):
        sc = reset()
        b = Builder()
        b.jet(0, 0, 0, 0, gear=False) if kind == "jet" else b.heli(0, 0, 0, 0, blades=False)
        b.build(palette("auria"))
        sun((0.45, -0.6, -1.0), 3.6)
        save(view(sc, kind, (-1 if kind == "heli" else 0, 0, 50), (0, 0, 0), 18, 14, 16, 48), OUT / f"{kind}_top.webp")


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("-")]
    draft = "--draft" in sys.argv
    for n in args or [*SHIPS, "aircraft"]:
        render_aircraft(draft) if n == "aircraft" else render_ship(n, draft)
