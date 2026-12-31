import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../world/world.dart';
import 'cards.dart';
import 'icons.dart';
import 'people.dart';
import 'sheets.dart';
import 'theme.dart';

/// Celebra lo que se consigue, con el ruido que merece: ascender para el mundo y llena la pantalla;
/// lo demás pasa por arriba y se va solo.
class Fanfare extends StatefulWidget {
  const Fanfare(this.feat, {super.key, required this.onDone});
  final Feat feat;
  final VoidCallback onDone;

  static bool big(Feat f) => f.kind == FeatKind.rank;

  @override
  State<Fanfare> createState() => _FanfareState();
}

class _FanfareState extends State<Fanfare> with SingleTickerProviderStateMixin {
  bool get _big => Fanfare.big(widget.feat);
  late final _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: _big ? 5200 : 2600),
  )..forward().whenComplete(() => mounted ? widget.onDone() : null);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  (IconData, Color) get _look => switch (widget.feat.kind) {
    FeatKind.rank => (I.rank, C.gold),
    FeatKind.freed => (I.flag, C.gold),
    FeatKind.level => (I.up, C.gold),
    FeatKind.sunk => (I.sinking, C.gold),
    FeatKind.lost => (I.sinking, C.bad),
    FeatKind.quest => (I.medal, C.gold),
    FeatKind.prize => (I.crate, C.gold),
  };

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: !_big, // un aviso que pasa nunca se queda con un toque del mapa
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onDone,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) {
          final s = _c.value * _c.duration!.inMilliseconds / 1000, end = _c.duration!.inMilliseconds / 1000;
          final up = Curves.easeOutBack.transform((s / 0.34).clamp(0, 1)), out = ((end - s) / 0.25).clamp(0.0, 1.0);
          return Opacity(opacity: math.min((s / 0.12).clamp(0, 1), out), child: _big ? _rank(s, up) : _banner(s, up));
        },
      ),
    ),
  );

  Widget _rank(double s, double up) => ColoredBox(
    color: const Color(0xD9071421),
    child: CustomPaint(
      painter: _Rays(s, C.gold),
      child: Center(
        child: Transform.scale(
          scale: 0.6 + 0.4 * up,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 190,
                    height: 190,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Icon(I.laurels, size: 190, color: C.goldDeep),
                        Padding(
                          padding: EdgeInsets.only(bottom: 14),
                          child: Icon(I.rank, size: 96, color: C.gold),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text('Ascenso', style: T.strong.copyWith(color: C.gold, fontSize: 24)),
                  Text(widget.feat.title, style: T.title.copyWith(fontSize: 46)),
                  const SizedBox(height: 10),
                  Fact(I.fleet, widget.feat.text, size: 22),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _banner(double s, double up) {
    final f = widget.feat;
    final (icon, ink) = _look;
    return Transform.scale(
      scale: 0.82 + 0.18 * up,
      child: Plate(
        cut: 13,
        edge: ink,
        child: Stack(
          children: [
            if (f.ship case final ship? when f.kind != FeatKind.level)
              Positioned.fill(
                child: Image.asset(ship.cls.heroImage, fit: BoxFit.cover, alignment: const Alignment(0, 0.1)),
              ),
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(gradient: LinearGradient(colors: [Color(0xFA142539), Color(0xCC142539), Color(0x33142539)])),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 16, 12),
              child: Row(
                children: [
                  if (f.kind == FeatKind.level)
                    Face(f.title, size: 58, edge: ink)
                  else
                    SizedBox(
                      width: 58,
                      height: 62,
                      child: Icon(icon, size: 46 + 8 * math.max(0, 1 - s * 3), color: ink),
                    ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(f.title, maxLines: 2, style: T.h2.copyWith(shadows: halo)),
                        const SizedBox(height: 2),
                        Text(
                          f.text,
                          maxLines: f.kind == FeatKind.freed ? 3 : 1,
                          overflow: TextOverflow.ellipsis,
                          style: T.label.copyWith(color: C.foam, shadows: halo),
                        ),
                        if (f.gains.supplies + f.gains.mando + f.gains.pueblo != 0) ...[
                          const SizedBox(height: 7),
                          GainRow(supplies: f.gains.supplies, mando: f.gains.mando, pueblo: f.gains.pueblo),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Rayos que giran despacio detrás de la insignia.
class _Rays extends CustomPainter {
  const _Rays(this.t, this.color);
  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(const Offset(0, -60)), r = size.longestSide * 0.8;
    final p = Path();
    for (var i = 0; i < 14; i++) {
      final a = t * 0.12 + i * math.pi / 7;
      p
        ..moveTo(c.dx, c.dy)
        ..lineTo(c.dx + math.cos(a) * r, c.dy + math.sin(a) * r)
        ..lineTo(c.dx + math.cos(a + 0.16) * r, c.dy + math.sin(a + 0.16) * r);
    }
    canvas.drawPath(
      p,
      Paint()
        ..shader = RadialGradient(colors: [color.withValues(alpha: 0.42), color.withValues(alpha: 0)])
            .createShader(Rect.fromCircle(center: c, radius: r * 0.62)),
    );
  }

  @override
  bool shouldRepaint(_Rays old) => old.t != t;
}
