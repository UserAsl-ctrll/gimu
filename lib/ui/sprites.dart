import 'dart:math' as math;
import 'dart:ui';

/// Naves vistas desde arriba, para que destaquen sobre el mar: aclaradas y con el contorno de su bando.
abstract final class Sprites {
  /// El gris naval casi se confunde con el azul del mar. Esto lo sube sin perder las sombras de la cubierta.
  static const lit = ColorFilter.matrix([
    1.45, 0, 0, 0, 24, //
    0, 1.45, 0, 0, 27, //
    0, 0, 1.45, 0, 30, //
    0, 0, 0, 1, 0,
  ]);

  static Future<Image> light(Image im) async {
    final rec = PictureRecorder();
    Canvas(rec).drawImage(im, Offset.zero, Paint()..colorFilter = lit);
    final out = await rec.endRecording().toImage(im.width, im.height);
    im.dispose();
    return out;
  }

  /// Pinta [im] centrada en [at]. [rim] es el color del contorno, que mide lo mismo a cualquier zoom.
  static void draw(
    Canvas c,
    Image im,
    Offset at,
    double angle,
    Size size, {
    Color? rim,
    double shadow = 0,
    double alpha = 1,
    ColorFilter? tint,
  }) {
    final src = Rect.fromLTWH(0, 0, im.width.toDouble(), im.height.toDouble());
    void put(Offset o, Paint p) {
      c.save();
      c.translate(o.dx, o.dy);
      c.rotate(angle);
      c.drawImageRect(
        im,
        src,
        Rect.fromCenter(center: Offset.zero, width: size.width, height: size.height),
        p..filterQuality = FilterQuality.medium,
      );
      c.restore();
    }

    Paint flat(Color color) => Paint()..colorFilter = ColorFilter.mode(color.withValues(alpha: color.a * alpha), BlendMode.srcIn);

    if (shadow > 0) put(at + Offset(shadow, shadow * 1.2), flat(const Color(0x80030716)));
    if (rim != null) {
      // Primero un borde oscuro que separa del agua y encima el del bando.
      for (final (w, color) in [(3.2, const Color(0xFF080B22)), (1.7, rim)]) {
        final p = flat(color);
        for (var i = 0; i < 8; i++) {
          put(at + Offset.fromDirection(i * math.pi / 4, w), p);
        }
      }
    }
    put(
      at,
      Paint()
        ..color = Color.fromRGBO(255, 255, 255, alpha)
        ..colorFilter = tint,
    );
  }
}
