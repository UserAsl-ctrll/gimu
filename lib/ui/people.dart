import 'package:material_ui/material_ui.dart';

import '../sim/units.dart';
import 'icons.dart';
import 'theme.dart';

/// Quién tiene retrato (`art/faces.py`), por apellido. Quien no, sale a contraluz.
const _faces = {
  'marchetti', 'haddad', 'roldán', 'hale', 'dorsk', 'ferrán', 'zabala', 'azad', 'leal', 'rey', 'nasser', 'lind', 'sanz', //
};
const faceAssets = 'assets/faces/';

/// Todos los retratos, para tenerlos listos antes de que nadie hable.
Iterable<String> get allFaces => {'radio', ..._faces}.map(faceOf);

String faceOf(String? who) {
  final last = (who ?? '').split(' ').last.toLowerCase();
  if (!_faces.contains(last)) return '${faceAssets}radio.webp';
  return '$faceAssets${last.replaceAll('á', 'a')}.webp';
}

class Face extends StatelessWidget {
  const Face(this.who, {super.key, this.size = 48, this.edge = C.own});
  final String? who;
  final double size;
  final Color edge;

  @override
  Widget build(BuildContext context) => Plate(
    cut: size * 0.16,
    edge: edge,
    child: Image.asset(
      faceOf(who),
      width: size,
      height: size * 1.12,

      fit: BoxFit.cover,
      alignment: const Alignment(0, -0.5),
      filterQuality: FilterQuality.medium,
    ),
  );
}

extension PerkIcon on Perk {
  IconData get icon => switch (this) {
    Perk.gunner => I.gun,
    Perk.engineer => I.repair,
    Perk.quiet => I.silent,
    Perk.shield => I.guard,
    Perk.loader => I.salvo,
    Perk.lookout => I.radar,
    Perk.engines => I.speed,
  };
}

/// Nivel de un comandante, en estrellas.
class Stars extends StatelessWidget {
  const Stars(this.level, {super.key, this.size = 14});
  final int level;
  final double size;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [for (var i = 1; i <= 5; i++) Icon(I.star, size: size, color: i <= level ? C.gold : const Color(0x40FFFFFF))],
  );
}
