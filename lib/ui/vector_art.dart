import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

/// Dibujo vectorial del mapa y las ciudades: el mismo de la imagen, pero nítido a cualquier zoom.
///
/// Lo escribe `Tape` en `art/theater/geo.py`, que documenta el formato. Se reparte en casillas y
/// solo se preparan las que se ven.
class VectorArt {
  VectorArt(this._d, {this.background, Color Function(Color)? dye, this.relief}) {
    var at = 2;
    for (var n = _d.getUint16(0, Endian.little); n > 0; n--, at += 4) {
      final c = Color(_d.getUint32(at, Endian.little));
      _colors.add(dye?.call(c) ?? c);
    }
    while (at < _d.lengthInBytes) {
      at = _index(at);
    }
  }

  final ByteData _d;

  /// Color de fondo de cada casilla, si el dibujo no es transparente.
  final Color? background;

  /// Tonos de la tierra según se acerca a la orilla, de dentro afuera. Con ellos no se dibuja ningún trazo.
  final List<Color>? relief;
  final List<Color> _colors = [];
  final Map<int, List<int>> _ops = {};
  final Map<int, Picture> _pictures = {};

  static const _cell = 256.0, _origin = 2048.0, _row = 1000;

  double _v(int at) => _d.getInt16(at, Endian.little) / 8 + _origin;

  /// Apunta la orden que empieza en [op] en las casillas que toca. Devuelve dónde empieza la siguiente.
  int _index(int op) {
    var at = op + 6;
    var x0 = double.infinity, y0 = double.infinity, x1 = -double.infinity, y1 = -double.infinity;
    for (var r = _d.getUint8(op + 5); r > 0; r--) {
      final n = _d.getUint16(at, Endian.little);
      at += 2;
      for (var i = 0; i < n; i++, at += 4) {
        final x = _v(at), y = _v(at + 2);
        x0 = math.min(x0, x);
        x1 = math.max(x1, x);
        y0 = math.min(y0, y);
        y1 = math.max(y1, y);
      }
    }
    final w = _d.getUint16(op + 3, Endian.little) / 16 + 1;
    for (var j = ((y0 - w) / _cell).floor(); j <= (y1 + w) ~/ _cell; j++) {
      for (var i = ((x0 - w) / _cell).floor(); i <= (x1 + w) ~/ _cell; i++) {
        if (i >= 0 && j >= 0) (_ops[j * _row + i] ??= []).add(op);
      }
    }
    return at;
  }

  Picture _draw(int i, int j, double thin) {
    final rec = PictureRecorder(), box = Rect.fromLTWH(i * _cell, j * _cell, _cell, _cell);
    final c = Canvas(rec)..clipRect(box.inflate(0.5), doAntiAlias: false); // se solapan un pelo: sin costuras
    if (background case final b?) c.drawRect(box, Paint()..color = b);
    for (final op in _ops[j * _row + i] ?? const <int>[]) {
      final kind = _d.getUint8(op);
      final width = _d.getUint16(op + 3, Endian.little) / 8;
      if (relief != null && kind != 0) continue;
      final paint = Paint()..color = _colors[_d.getUint16(op + 1, Endian.little)];
      var at = op + 6;
      final rings = [
        for (var r = _d.getUint8(op + 5); r > 0; r--)
          () {
            final n = _d.getUint16(at, Endian.little);
            at += 2;
            return [for (var k = 0; k < n; k++, at += 4) Offset(_v(at), _v(at + 2))];
          }(),
      ];
      if (kind == 0) {
        final p = Path()..fillType = PathFillType.evenOdd;
        for (final r in rings) {
          p.addPolygon(r, true);
        }
        c.drawPath(p, paint);
        if (relief case final tones?) {
          // Bandas hacia dentro desde la orilla, como las curvas de nivel de las ciudades.
          c.save();
          c.clipPath(p);
          final band = Paint()
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round;
          for (final (i, t) in tones.indexed) {
            band
              ..color = t
              ..strokeWidth = const [34.0, 21.0, 11.0, 4.0][i];
            c.drawPath(p, band);
          }
          c.restore();
        }
        continue;
      }
      paint
        ..strokeWidth = kind == 2 ? width : width * thin
        ..strokeCap = kind == 2 || width > 1.5 ? StrokeCap.round : StrokeCap.butt
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      switch (kind) {
        case 1:
          c.drawPath(Path()..addPolygon(rings.first, false), paint);
        case 2:
          c.drawPoints(PointMode.points, rings.first, paint);
        default:
          c.drawPoints(PointMode.lines, rings.first, paint);
      }
    }
    return rec.endRecording();
  }

  /// Pinta lo que cae en [view], en las unidades del propio dibujo.
  ///
  /// Con [fine] las líneas van a mitad de grosor: de cerca, un trazo de carta no debe parecer una carretera.
  void paint(Canvas c, Rect view, {bool fine = false}) {
    final base = fine ? _row * _row : 0;
    for (var j = math.max(0, view.top ~/ _cell); j <= view.bottom ~/ _cell; j++) {
      for (var i = math.max(0, view.left ~/ _cell); i <= view.right ~/ _cell; i++) {
        c.drawPicture(_pictures[base + j * _row + i] ??= _draw(i, j, fine ? 0.5 : 1));
      }
    }
  }

  void dispose() {
    for (final p in _pictures.values) {
      p.dispose();
    }
    _pictures.clear();
  }
}
