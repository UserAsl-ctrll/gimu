import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Siluetas planas para ver de lejos. Miden 1 de largo y apuntan a la derecha.
abstract final class Glyphs {
  static Path _mirror(List<(double, double)> half) =>
      Path()..addPolygon([for (final (x, y) in half) Offset(x, y), for (final (x, y) in half.reversed) Offset(x, -y)], true);

  static final ship = _mirror(const [(0.5, 0), (0.34, 0.075), (0.12, 0.115), (-0.4, 0.115), (-0.5, 0.085)]);

  /// Cubierta corrida con la pista oblicua hacia un lado.
  static final carrier = Path()
    ..addPolygon(const [
      Offset(0.5, -0.06),
      Offset(0.5, 0.06),
      Offset(0.34, 0.13),
      Offset(-0.42, 0.13),
      Offset(-0.5, 0.09),
      Offset(-0.5, -0.1),
      Offset(-0.3, -0.2),
      Offset(0.1, -0.2),
      Offset(0.24, -0.11),
    ], true);

  static final jet = _mirror(const [
    (0.5, 0),
    (0.3, 0.06),
    (0.12, 0.08),
    (-0.2, 0.42),
    (-0.32, 0.42),
    (-0.22, 0.1),
    (-0.38, 0.24),
    (-0.48, 0.24),
    (-0.42, 0.05),
  ]);

  static final heli = _mirror(const [(0.36, 0), (0.28, 0.13), (0.02, 0.15), (-0.12, 0.05), (-0.46, 0.035), (-0.5, 0.12)]);

  /// Pinta [p] con [length] píxeles de largo y un filo oscuro que la separa del agua.
  static void draw(Canvas c, Path p, Offset at, double angle, double length, Color color, {double alpha = 1}) {
    if (alpha <= 0) return;
    c.save();
    c.translate(at.dx, at.dy);
    c.rotate(angle);
    c.scale(length);
    c.drawPath(
      p,
      Paint()
        ..color = const Color(0xFF080B22).withValues(alpha: 0.85 * alpha)
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 4 / length,
    );
    c.drawPath(p, Paint()..color = color.withValues(alpha: alpha));
    c.restore();
  }

  /// Flecha en el borde de la pantalla hacia algo que no se ve.
  static void arrow(Canvas c, Offset at, double angle, Color color) {
    c.drawCircle(at, 17, Paint()..color = const Color(0xE60D1233));
    c.drawCircle(
      at,
      17,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
    final d = Offset(math.cos(angle), math.sin(angle)), n = Offset(-d.dy, d.dx);
    c.drawPath(Path()..addPolygon([at + d * 26, at + d * 19 + n * 6, at + d * 19 - n * 6], true), Paint()..color = color);
  }
}

/// Coloca rótulos sin que se pisen: prueba varios sitios y, si no hay hueco, no lo pone.
class LabelSpace {
  final List<Rect> _taken = [];

  void block(Rect r) => _taken.add(r);

  /// Esquina superior izquierda del primer sitio libre de [options].
  Offset? place(Size size, Iterable<Offset> options, {bool must = false}) {
    for (final o in options) {
      final r = (o & size).deflate(1);
      if (_taken.any(r.overlaps)) continue;
      _taken.add(r);
      return o;
    }
    if (!must) return null;
    _taken.add(options.first & size);
    return options.first;
  }
}
