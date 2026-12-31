import 'package:material_ui/material_ui.dart';

import '../sim/specs.dart';
import '../sim/units.dart';
import 'theme.dart';

/// Lámina del barco: perfil y planta a la misma escala, como un plano naval.
/// Sobre la planta se marcan las zonas dañadas.
class ShipPlate extends StatelessWidget {
  const ShipPlate(
    this.cls, {
    super.key,
    this.systems,
    this.unknown = false,
    this.zoomable = true,
    this.compact = false,
    this.padding = const EdgeInsets.fromLTRB(14, 12, 14, 12),
  });

  final ShipClass cls;
  final Map<ShipSystem, double>? systems;

  /// compact: las dos vistas en paralelo, para pantallas pequeñas.
  final bool unknown, zoomable, compact;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    Widget art(String path) {
      final im = Image.asset(path, filterQuality: FilterQuality.medium, fit: BoxFit.fitWidth, width: double.infinity);
      return unknown ? ColorFiltered(colorFilter: const ColorFilter.mode(Color(0xCC4A5C66), BlendMode.srcIn), child: im) : im;
    }

    final plan = Stack(
      children: [
        art(cls.topImage),
        if (systems case final sys? when !unknown)
          Positioned.fill(
            child: Row(
              children: [
                for (final (flex, keys) in [
                  (30, [ShipSystem.propulsion, ShipSystem.deck]),
                  (35, [ShipSystem.sensors]),
                  (35, [ShipSystem.weapons]),
                ])
                  Expanded(flex: flex, child: _zone(keys.map((k) => sys[k]!).reduce((a, b) => a < b ? a : b))),
              ],
            ),
          ),
      ],
    );
    final plate = ColoredBox(
      color: C.paper,
      child: CustomPaint(
        painter: _Grid(),
        child: Padding(
          padding: padding,
          child: compact
              ? Row(
                  children: [
                    Expanded(child: art(cls.sideImage)),
                    const SizedBox(width: 12),
                    Expanded(child: plan),
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [art(cls.sideImage), const SizedBox(height: 10), plan, const SizedBox(height: 8), _Scale(cls)],
                ),
        ),
      ),
    );
    if (!zoomable || unknown) return plate;
    return Semantics(
      button: true,
      label: 'Ampliar plano de ${cls.name}',
      child: GestureDetector(onTap: () => showPlate(context, cls), child: plate),
    );
  }

  Widget _zone(double v) => v >= 0.74
      ? const SizedBox.expand()
      : Container(margin: const EdgeInsets.symmetric(horizontal: 1), color: (v < 0.35 ? C.red : C.yellow).withValues(alpha: 0.42));
}

class _Scale extends StatelessWidget {
  const _Scale(this.cls);
  final ShipClass cls;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, c) {
      final perM = c.maxWidth / cls.imageLength;
      return Row(
        children: [
          Container(width: 50 * perM, height: 4, color: C.ink),
          const SizedBox(width: 6),
          Text('50 m', style: T.label.copyWith(color: C.inkSoft, fontSize: 13)),
        ],
      );
    },
  );
}

class _Grid extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0x1413222C)
      ..strokeWidth = 1;
    for (var x = 0.0; x < size.width; x += 24) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), p);
    }
    for (var y = 0.0; y < size.height; y += 24) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
    }
  }

  @override
  bool shouldRepaint(_) => false;
}

/// Plano a pantalla completa con zoom.
void showPlate(BuildContext context, ShipClass cls) {
  Navigator.of(context).push(
    PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 180),
      transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
      pageBuilder: (context, _, _) => Scaffold(
        backgroundColor: C.paper,
        body: SafeArea(
          child: Stack(
            children: [
              Positioned.fill(
                child: InteractiveViewer(
                  maxScale: 7,
                  child: Center(
                    child: SingleChildScrollView(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1500),
                        child: ShipPlate(cls, zoomable: false, padding: const EdgeInsets.fromLTRB(28, 72, 28, 28)),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 28,
                top: 14,
                right: 80,
                child: IgnorePointer(
                  child: Text('${cls.name}. ${cls.type}', style: T.h2.copyWith(color: C.ink)),
                ),
              ),
              Positioned(
                right: 14,
                top: 10,
                child: Btn('', icon: Icons.close, onPaper: true, onTap: () => Navigator.of(context).pop()),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Datos de clase e historia, comunes a la ficha de combate y a la de puerto.
class ClassFacts extends StatelessWidget {
  const ClassFacts(this.cls, {super.key});
  final ShipClass cls;

  @override
  Widget build(BuildContext context) {
    final rows = [
      ('Eslora y manga', '${cls.length.round()} × ${cls.beam.round()} m'),
      ('Desplazamiento', '${thousands(cls.displacement)} t'),
      ('Dotación', '${thousands(cls.crew)}, desde ${cls.year}'),
      ('Radar', km(cls.radar)),
      if (cls.asm > 0) ('Antibuque', '${cls.asm} misiles, ${km(cls.asmRange)}'),
      ('Antiaéreo', '${cls.sam} misiles, ${cls.channels} ${cls.channels == 1 ? 'blanco' : 'blancos'} a la vez'),
      if (cls.gunRange > 0) ('Cañón', km(cls.gunRange)),
      if (cls.jets > 0) ('Ala aérea', '${cls.jets} cazas, ${cls.helis} helicópteros'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(cls.role, style: T.body.copyWith(color: C.ink, fontSize: 15)),
        const SizedBox(height: 10),
        for (final (k, v) in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 116,
                  child: Text(k, style: T.label.copyWith(color: C.inkSoft)),
                ),
                Expanded(
                  child: Text(v, style: T.strong.copyWith(color: C.ink)),
                ),
              ],
            ),
          ),
        const SizedBox(height: 10),
        Text('A favor', style: T.strong.copyWith(color: C.good)),
        Text(cls.strength, style: T.small.copyWith(color: C.ink)),
        const SizedBox(height: 6),
        Text('En contra', style: T.strong.copyWith(color: C.red)),
        Text(cls.weakness, style: T.small.copyWith(color: C.ink)),
      ],
    );
  }
}
