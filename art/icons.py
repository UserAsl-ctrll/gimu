"""Icono de la aplicación para Android, iOS y web, a partir del propio arte."""
import re
from pathlib import Path

from PIL import Image

R = Path(__file__).parent.parent
S = 1024
sea = Image.open(R / "assets/world/sea.webp").convert("RGB").resize((S, S), Image.LANCZOS)
ship = Image.open(R / "assets/ships/destroyer_top.webp").convert("RGBA")
ship = ship.resize((1180, round(1180 * ship.height / ship.width * 1.25)), Image.LANCZOS).rotate(45, expand=True, resample=Image.BICUBIC)
shadow = Image.new("RGBA", ship.size, (3, 13, 19, 0))
shadow.putalpha(ship.getchannel("A").point(lambda a: a * 0.55))
at = ((S - ship.width) // 2, (S - ship.height) // 2)
sea.paste(shadow, (at[0] + 22, at[1] + 30), shadow)
sea.paste(ship, at, ship)

for p in [*R.glob("android/app/src/main/res/mipmap-*/ic_launcher.png"), *R.glob("ios/Runner/Assets.xcassets/AppIcon.appiconset/*.png"), *R.glob("web/icons/*.png"), R / "web/favicon.png"]:
    n = Image.open(p).width
    sea.resize((n, n), Image.LANCZOS).save(p)
    print(re.sub(f"^{R}/", "", str(p)), n)
