"""Hoja de contacto para revisar el arte: python sheet.py salida.png [nombre ...]"""
import sys
from pathlib import Path

from PIL import Image

D = Path(__file__).parent.parent / "assets" / "ships"
names = sys.argv[2:] or sorted({p.stem.rsplit("_", 1)[0] for p in D.glob("*_side.webp")})
ims = [Image.open(D / f"{n}_{v}.webp") for n in names for v in ("side", "top")]
W = max(i.width for i in ims) + 20
sheet = Image.new("RGB", (W, sum(i.height + 14 for i in ims)), "#c9d3d8")
y = 7
for i in ims:
    sheet.paste(i, (10, y), i)
    y += i.height + 14
sheet.save(sys.argv[1])
