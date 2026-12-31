"""Fuente de iconos del juego, a partir de game-icons.net (CC BY 3.0). Uso: python art/glyphs.py icons.json

icons.json es el del paquete npm @iconify-json/game-icons. Para añadir un icono: una línea en ICONS.
"""
import json
import re
import sys
from pathlib import Path

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.cu2quPen import Cu2QuPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.svgLib.path import parse_path

ROOT = Path(__file__).parent.parent
ICONS = {
    "fleet": "battleship", "convoy": "cargo-ship", "sinking": "sinking-ship", "helm": "ship-wheel", "anchor": "anchor",
    "radar": "radar-sweep", "aim": "crosshair", "missile": "rocket", "salvo": "missile-swarm", "shells": "heavy-bullets",
    "guard": "checked-shield", "silent": "sight-disabled", "jet": "jet-fighter", "heli": "helicopter", "takeoff": "airplane-departure",
    "crate": "wooden-crate", "grain": "wheat", "repair": "auto-repair", "medal": "star-medal", "rank": "rank-3", "map": "treasure-map",
    "compass": "compass", "radio": "radio-tower", "spy": "binoculars", "pause": "pause-button", "play": "play-button", "fast": "fast-forward-button",
    "blast": "bright-explosion", "star": "round-star", "check": "check-mark", "cross": "cancel", "fire": "fire", "gun": "cannon",
    "log": "notebook", "people": "three-friends", "ministry": "congress", "flag": "flying-flag", "patrol": "cycle", "halt": "halt",
    "pin": "position-marker", "dock": "harbor-dock", "lifebuoy": "life-buoy", "speed": "speedometer", "skull": "death-skull", "up": "upgrade",
    "lock": "padlock", "finger": "click", "hourglass": "sands-of-time", "swords": "crossed-swords", "cap": "captain-hat-profile", "gears": "gears",
    "lighthouse": "lighthouse", "laurels": "laurels", "warning": "hazard-sign", "join": "convergence-target", "split": "divergence",
    "talk": "talk", "ear": "sound-waves", "ammo": "ammo-box", "info": "info", "battery": "missile-pod", "route": "path-distance", "back": "return-arrow", "sun": "sun", "moon": "moon",
}


def main(src):
    icons = json.loads(Path(src).read_text())["icons"]
    glyphs, cmap = {".notdef": TTGlyphPen(None).glyph()}, {}
    for i, (name, key) in enumerate(ICONS.items()):
        pen = TTGlyphPen(None)
        for d in re.findall(r'\bd="([^"]+)"', icons[key]["body"]):
            parse_path(d, TransformPen(Cu2QuPen(pen, 0.6), (1.9, 0, 0, -1.9, 12, 988)))
        glyphs[name], cmap[0xE000 + i] = pen.glyph(), name
    fb = FontBuilder(1000, isTTF=True)
    fb.setupGlyphOrder(list(glyphs))
    fb.setupCharacterMap(cmap)
    fb.setupGlyf(glyphs)
    fb.setupHorizontalMetrics({g: (1000, 0) for g in glyphs})
    fb.setupHorizontalHeader(ascent=1000, descent=0)
    fb.setupNameTable({"familyName": "GimuIcons", "styleName": "Regular"})
    fb.setupOS2(sTypoAscender=1000, sTypoDescender=0, usWinAscent=1000, usWinDescent=0)
    fb.setupPost()
    fb.save(ROOT / "assets" / "fonts" / "GimuIcons.ttf")
    rows = "\n".join(f"  static const {n} = IconData({hex(0xE000 + i)}, fontFamily: _f);" for i, n in enumerate(ICONS))
    (ROOT / "lib" / "ui" / "icons.dart").write_text(
        "// Lo escribe art/glyphs.py. Dibujos de game-icons.net (Lorc, Delapouite, Skoll y otros), CC BY 3.0.\n"
        "import 'package:material_ui/material_ui.dart';\n\nabstract final class I {\n  static const _f = 'GimuIcons';\n" + rows + "\n}\n"
    )


if __name__ == "__main__":
    main(sys.argv[1])
