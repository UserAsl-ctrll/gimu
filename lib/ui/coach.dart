import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'glyphs.dart';
import 'hud.dart';
import 'theme.dart';

/// Un paso del tutorial: se supera haciendo lo que pide.
class CoachStep {
  CoachStep(this.text, {this.done, this.target, this.drag, this.show, this.clock = false});
  final String text;

  /// Nulo: se pasa con «Entendido».
  final bool Function()? done;

  /// Lo que hay que tocar, en la pantalla del mapa.
  final Rect? Function()? target;

  /// Gesto de arrastre que se enseña: desde dónde y hasta dónde.
  final (Offset, Offset)? Function()? drag;

  /// Al empezar el paso: lleva la cámara a donde haga falta.
  final VoidCallback? show;

  /// Si el tiempo corre durante este paso.
  final bool clock;
}

/// Tutorial jugando: enseña una cosa cada vez y espera a que se haga.
class Coach {
  Coach(this.steps);
  final List<CoachStep> steps;
  int _i = 0;

  int get index => _i;
  CoachStep? get step => _i < steps.length ? steps[_i] : null;

  void next() {
    _i++;
    step?.show?.call();
  }

  void skip() => _i = steps.length;

  /// Si el cartel va abajo: nunca tapa lo que señala.
  bool low = false;

  void avoid(double height) {
    final y = step?.target?.call()?.center.dy ?? step?.drag?.call()?.$1.dy;
    if (y == null) return;
    if (y < height * 0.42) low = true;
    if (y > height * 0.58) low = false;
  }

  /// Avanza si el paso ya está hecho. Devuelve si ha cambiado algo.
  bool check() {
    final from = _i;
    while (step?.done?.call() ?? false) {
      next();
    }
    return _i != from;
  }
}

class CoachBanner extends StatelessWidget {
  const CoachBanner(this.coach, {super.key, required this.onNext, required this.onSkip});
  final Coach coach;
  final VoidCallback onNext, onSkip;

  @override
  Widget build(BuildContext context) {
    final s = coach.step;
    if (s == null) return const SizedBox();
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 460),
      child: Material(
        color: hudBack,
        shape: const Border(left: BorderSide(color: C.gold, width: 3)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 6, 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Text(s.text, style: T.strong.copyWith(color: C.foam, height: 1.25)),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 36),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${coach.index + 1} de ${coach.steps.length}',
                        maxLines: 1,
                        style: T.label.copyWith(color: C.mute, fontSize: 15),
                      ),
                    ),
                    if (coach.index < coach.steps.length - 1)
                      TextButton(
                        onPressed: onSkip,
                        child: Text('Saltar', style: T.label.copyWith(color: C.mute)),
                      ),
                    if (s.done == null)
                      TextButton(
                        onPressed: onNext,
                        child: Text('Entendido', style: T.strong.copyWith(color: C.gold)),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Señala en la pantalla lo que pide el paso: un marco que late o un dedo que arrastra.
class CoachPainter extends CustomPainter {
  CoachPainter(this.coach, this.now, {required Listenable repaint}) : super(repaint: repaint);
  final Coach coach;
  final double Function() now;

  @override
  void paint(Canvas canvas, Size size) {
    final s = coach.step, t = now();
    if (s == null) return;
    final line = Paint()
      ..color = C.gold
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    // Si no se ve lo que hay que tocar, una flecha dice hacia dónde está.
    final at = s.target?.call()?.center ?? s.drag?.call()?.$1;
    if (at != null && !(Offset.zero & size).contains(at)) {
      final room = Rect.fromLTRB(34, 190, size.width - 100, size.height - 190);
      final edge = Offset(at.dx.clamp(room.left, room.right), at.dy.clamp(room.top, math.max(room.top, room.bottom)));
      return Glyphs.arrow(canvas, edge, (at - edge).direction, C.gold);
    }
    if (s.target?.call() case final r?) {
      final k = 5 + 4 * math.sin(t * 5);
      canvas.drawRRect(RRect.fromRectAndRadius(r.inflate(k), const Radius.circular(9)), line);
    }
    if (s.drag?.call() case (final a, final b)?) {
      final k = (t % 2.2) / 1.5, p = Offset.lerp(a, b, Curves.easeInOut.transform(k.clamp(0, 1)))!;
      final fade = k > 1 ? (1 - (k - 1) / 0.46).clamp(0.0, 1.0) : 1.0;
      canvas.drawLine(a, p, line..color = C.gold.withValues(alpha: 0.8 * fade));
      canvas.drawCircle(p, 11, line);
      canvas.drawCircle(p, 3, Paint()..color = C.gold.withValues(alpha: fade));
    }
  }

  @override
  bool shouldRepaint(CoachPainter old) => old.coach != coach;
}

/// Aviso breve sobre el mapa.
class Notice extends StatelessWidget {
  const Notice(this.text, {super.key, this.color = C.red, this.onCancel});
  final String text;
  final Color color;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    const fg = C.foam;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: hudBack,
        border: Border(left: BorderSide(color: color, width: 3)),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(12, onCancel == null ? 8 : 0, onCancel == null ? 12 : 0, onCancel == null ? 8 : 0),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(text, style: T.strong.copyWith(color: fg)),
            ),
            if (onCancel != null)
              IconButton(
                onPressed: onCancel,
                tooltip: 'Cancelar',
                icon: const Icon(Icons.close, color: fg),
              ),
          ],
        ),
      ),
    );
  }
}

/// Dónde está en pantalla el mando con la clave [k], visto desde [inside].
Rect? rectOf(GlobalKey k, GlobalKey inside) {
  final a = k.currentContext?.findRenderObject(), b = inside.currentContext?.findRenderObject();
  if (a is! RenderBox || b is! RenderBox || !a.hasSize || !b.hasSize) return null;
  return a.localToGlobal(Offset.zero, ancestor: null) - b.localToGlobal(Offset.zero) & a.size;
}

/// Tirador de las fichas de móvil: deslizar arriba abre, abajo cierra.
class SheetGrip extends StatelessWidget {
  const SheetGrip({super.key, required this.child, required this.onUp, required this.onDown});
  final Widget child;
  final VoidCallback onUp, onDown;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onVerticalDragEnd: (d) {
      final v = d.primaryVelocity ?? 0;
      if (v < -80) onUp();
      if (v > 80) onDown();
    },
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 7),
        Container(
          width: 40,
          height: 4,
          decoration: BoxDecoration(color: C.foam.withValues(alpha: 0.35), borderRadius: BorderRadius.circular(2)),
        ),
        child,
      ],
    ),
  );
}

/// Fondo de las fichas rápidas.
const sheetBox = BoxDecoration(
  color: hudBack,
  border: Border(top: BorderSide(color: Color(0x33E6EEF0))),
);
