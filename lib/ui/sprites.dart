import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

/// Una nave vista desde arriba, lista para separarse del agua como en una foto aérea:
/// casco al sol, sombra y espuma. Sin contornos.
///
/// Las tres capas salen de la misma imagen al cargarla: añadir un barco no pide nada más.
class Sprite {
  Sprite._(this.hull, this._shade, this._foam, this._pad);

  final Image hull;

  /// Silueta difuminada, para tapar luz o para hacer espuma.
  final Image _shade, _foam;

  /// Margen de las capas difuminadas, en proporción al largo y al ancho del casco.
  final Size _pad;

  static const _small = 0.3;

  static Future<Sprite> of(Image im) async {
    final w = im.width.toDouble(), h = im.height.toDouble(), all = Rect.fromLTWH(0, 0, w, h);
    Future<Image> bake(double width, double height, void Function(Canvas) draw) async {
      final rec = PictureRecorder();
      draw(Canvas(rec));
      return rec.endRecording().toImage(width.round(), height.round());
    }

    // Al sol: aclara medios tonos sin quemar los blancos ni perder las sombras, y con luz cálida.
    final hull = await bake(w, h, (c) {
      c
        ..saveLayer(all, Paint())
        ..drawImage(im, Offset.zero, Paint())
        ..drawImage(
          im,
          Offset.zero,
          Paint()
            ..blendMode = BlendMode.screen
            ..color = const Color(0xCCFFFFFF),
        )
        ..drawRect(
          all,
          Paint()
            ..blendMode = BlendMode.modulate
            ..color = const Color(0xFFFFF8EC),
        )
        ..drawImage(im, Offset.zero, Paint()..blendMode = BlendMode.dstIn)
        ..restore();
    });

    final pad = h * 0.6, sw = (w + pad * 2) * _small, sh = (h + pad * 2) * _small;
    void silhouette(Canvas c, Color color, double blur) {
      c
        ..saveLayer(null, Paint()..imageFilter = ImageFilter.blur(sigmaX: blur, sigmaY: blur, tileMode: TileMode.decal))
        ..scale(_small)
        ..drawImage(im, Offset(pad, pad), Paint()..colorFilter = ColorFilter.mode(color, BlendMode.srcIn))
        ..restore();
    }

    final shade = await bake(sw, sh, (c) => silhouette(c, const Color(0xFF040817), h * _small * 0.075));
    final foam = await bake(sw, sh, (c) {
      silhouette(c, const Color(0xFFF3F8FA), h * _small * 0.05);
      silhouette(c, const Color(0xFFF3F8FA), h * _small * 0.11);
      // Rota a trozos: una línea continua parecería un contorno dibujado.
      final r = math.Random(3);
      for (var i = 0; i < 260; i++) {
        c.drawCircle(
          Offset(r.nextDouble() * sw, r.nextDouble() * sh),
          sh * (0.02 + r.nextDouble() * 0.05),
          Paint()
            ..blendMode = BlendMode.dstOut
            ..color = Color.fromRGBO(0, 0, 0, 0.35 + r.nextDouble() * 0.6)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, sh * 0.02),
        );
      }
    });
    im.dispose();
    return Sprite._(hull, shade, foam, Size(pad / w, pad / h));
  }

  /// Pinta la nave de tamaño [size]. [shadow] es lo que se separa su sombra: poco en un barco, mucho en un avión.
  /// [foam] es la espuma del costado (0 parado, 1 a toda máquina).
  void draw(
    Canvas c,
    Offset at,
    double angle,
    Size size, {
    Offset shadow = Offset.zero,
    double foam = -1,
    double alpha = 1,
    ColorFilter? tint,
  }) {
    if (alpha <= 0) return;
    void put(Image im, Offset o, Size s, Paint p) {
      c.save();
      c.translate(o.dx, o.dy);
      c.rotate(angle);
      c.drawImageRect(
        im,
        Rect.fromLTWH(0, 0, im.width.toDouble(), im.height.toDouble()),
        Rect.fromCenter(center: Offset.zero, width: s.width, height: s.height),
        p..filterQuality = FilterQuality.medium,
      );
      c.restore();
    }

    Paint veil(double a) => Paint()..color = Color.fromRGBO(255, 255, 255, (a * alpha).clamp(0, 1));
    final soft = Size(size.width * (1 + _pad.width * 2), size.height * (1 + _pad.height * 2));
    if (foam >= 0) {
      // En el agua: un halo de agua oscura, y la espuma pegada al casco.
      put(_shade, at, soft, veil(0.3));
      put(_foam, at, soft, veil(0.22 + 0.5 * foam));
    }
    if (shadow != Offset.zero) put(_shade, at + shadow, soft, veil(foam >= 0 ? 0.85 : 0.75));
    put(hull, at, size, veil(1)..colorFilter = tint);
  }
}

/// El sol entra por arriba a la izquierda, como en el relieve del mapa.
const sun = Offset(0.62, 0.78);

/// Punto de una cinta: dónde, medio ancho y opacidad.
typedef Knot = (Offset at, double half, double alpha);

/// Cinta continua que sigue una curva: estelas de barco y de misil. Con [texture], la repite a lo largo;
/// si [repeat] es 0, solo toma su sección central y la cinta sale con los bordes suaves.
void ribbon(Canvas c, List<Knot> knots, Color color, {Image? texture, double repeat = 1}) {
  final n = knots.length;
  if (n < 2) return;
  final at = Float32List(n * 4), uv = Float32List(n * 4), tint = Int32List(n * 2);
  final w = texture?.width.toDouble() ?? 0;
  var run = repeat == 0 ? (texture?.height ?? 0) / 2 : 0.0;
  for (var i = 0; i < n; i++) {
    final (p, half, a) = knots[i];
    final d = knots[math.min(i + 1, n - 1)].$1 - knots[math.max(i - 1, 0)].$1, l = math.max(d.distance, 1e-3);
    final o = Offset(-d.dy, d.dx) * (half / l);
    if (i > 0) run += (p - knots[i - 1].$1).distance * repeat;
    at.setAll(i * 4, [p.dx + o.dx, p.dy + o.dy, p.dx - o.dx, p.dy - o.dy]);
    uv.setAll(i * 4, [0, run, w, run]);
    final argb = color.withValues(alpha: (color.a * a).clamp(0, 1)).toARGB32();
    tint.setAll(i * 2, [argb, argb]);
  }
  c.drawVertices(
    Vertices.raw(VertexMode.triangleStrip, at, textureCoordinates: texture == null ? null : uv, colors: tint),
    BlendMode.modulate,
    texture == null
        ? (Paint()..color = const Color(0xFFFFFFFF))
        : (Paint()
            ..shader = ImageShader(
              texture,
              TileMode.clamp,
              TileMode.repeated,
              Float64List.fromList(const [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]),
              filterQuality: FilterQuality.low,
            )),
  );
}
