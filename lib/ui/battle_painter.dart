import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../sim/battle.dart';
import '../sim/specs.dart';
import '../sim/units.dart';
import '../sim/v2.dart';
import 'fx.dart';
import 'glyphs.dart';
import 'images.dart';
import 'map_view.dart';
import 'sprites.dart';
import 'theme.dart';

/// Lo que el jugador tiene seleccionado y ve en pantalla.
class BattleSelection {
  final Set<Ship> own = {};
  Unit? inspected;

  /// Segundos reales de pantalla: mueve las animaciones aunque el combate esté en pausa.
  double now = 0;

  /// Dónde se ha dado la última orden, y cuándo.
  (V2, double)? ping;

  final Map<Ship, (double, V2?, List<V2>)> _courses = {};

  /// Rumbo previsto de [s], con sus viradas. Calcularlo cuesta: se renueva unas pocas veces por segundo.
  List<V2> course(Battle b, Ship s, [V2? to]) {
    final old = _courses[s];
    final fresh = old != null && now - old.$1 < (to == null ? 0.4 : 0.08) && old.$1 >= (ping?.$2 ?? 0);
    if (fresh && (old.$2 == null) == (to == null)) return old.$3;
    final c = b.plot(s, to);
    _courses[s] = (now, to, c);
    return c;
  }
}

/// Dónde está cada cosa ahora mismo, entre un paso de la simulación y el siguiente.
extension Smooth on Battle {
  V2 shipNow(Ship s) => s.pos + s.helm.velocity * lag;
  V2 flightNow(Flight f) => f.pos + V2.polar(f.heading, f.speed * lag);
  V2 missileNow(Missile m) => m.pos + V2.polar(m.heading, Missile.speed * lag);
}

/// Largo en pantalla. De lejos es un icono pequeño; de cerca, el barco a su escala.
double shownLength(Ship s, double zoom) => math.max(s.cls.length * zoom, iconLength(s));
double iconLength(Ship s) => 13 + s.cls.length * 0.075;

/// Cuánto se ve del barco real (1) y cuánto del icono (0).
double detail(double real, double icon) => smooth(icon * 0.95, icon * 1.5, real);

/// Lo que queda fuera de la pantalla y merece un aviso en el borde.
List<(Unit, Offset, double)> edgeMarks(Battle b, MapCamera cam, EdgeInsets hud) {
  final box = (hud + const EdgeInsets.all(22)).deflateRect(Offset.zero & cam.screen);
  if (box.width < 60 || box.height < 60) return const [];
  final out = <(Unit, Offset, double)>[], c = box.center;
  void add(Unit u, V2 at) {
    final o = cam.toScreen(at);
    if ((Offset.zero & cam.screen).inflate(6).contains(o)) return;
    final d = o - c;
    final k = math.min(box.width / 2 / math.max(d.dx.abs(), 1e-6), box.height / 2 / math.max(d.dy.abs(), 1e-6));
    final e = c + d * k;
    if (out.every((m) => (m.$2 - e).distance > 40)) out.add((u, e, d.direction));
  }

  b.tracks[Side.auria]!.forEach((u, t) => u.alive ? add(u, t.firm ? u.pos : t.pos) : null);
  for (final s in b.fleet(Side.auria)) {
    add(s, s.pos);
  }
  return out;
}

class BattlePainter extends CustomPainter {
  BattlePainter(
    this.battle,
    this.cam,
    this.sel,
    this.fx,
    this.img, {
    required this.dpr,
    required this.hud,
    required this.drag,
    this.aimed,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final Battle battle;
  final MapCamera cam;
  final BattleSelection sel;
  final Fx fx;
  final GameImages img;
  final double dpr;

  /// Franjas que tapan los mandos.
  final EdgeInsets hud;
  final DragOrder? Function() drag;

  /// Enemigo que hay bajo un punto de la pantalla.
  final Unit? Function(Offset)? aimed;
  LabelSpace _space = LabelSpace();

  static final _sprite = Paint()..filterQuality = FilterQuality.medium;

  @override
  void paint(Canvas canvas, Size size) {
    _space = LabelSpace();
    final z = cam.zoom, t = battle.time;
    canvas.clipRect(Offset.zero & size);
    // Un impacto se nota un instante, sin marear.
    final jolt = fx.shake * fx.shake * 5;
    canvas.translate(math.sin(sel.now * 61) * jolt, math.cos(sel.now * 47) * jolt);
    _sea(canvas, Rect.fromLTWH(-6, -6, size.width + 12, size.height + 12), t);

    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(z);
    canvas.translate(-cam.center.x, -cam.center.y);
    _wakes(canvas);
    if (battle.ground case final g? when img.has(g)) {
      final im = img[g], art = img.art(g), k = im.width / battle.size.x, v = cam.visible;
      if (art != null && z * dpr > k * 2.2) {
        canvas.scale(1 / k);
        art.paint(canvas, Rect.fromLTRB(v.left * k, v.top * k, v.right * k, v.bottom * k));
      } else {
        canvas.drawImageRect(
          im,
          Rect.fromLTWH(0, 0, im.width.toDouble(), im.height.toDouble()),
          Rect.fromLTWH(0, 0, battle.size.x, battle.size.y),
          _sprite,
        );
      }
    }
    canvas.restore();

    _ranges(canvas);
    _orders(canvas);
    for (final s in battle.ships) {
      if (s.alive && (s.side == Side.auria || battle.sees(Side.auria, s))) _ship(canvas, s);
    }
    fx.sinking.forEach((s, t) {
      if (t >= Fx.sinkTime) return;
      final k = 1 - t / Fx.sinkTime, len = shownLength(s, cam.zoom) / s.cls.length * (0.86 + 0.14 * k);
      img
          .sprite(s.cls.topImage)
          .draw(
            canvas,
            cam.toScreen(s.pos),
            s.heading + (1 - k) * 0.25,
            Size(s.cls.imageLength * len, s.cls.imageBeam * len),
            alpha: k,
            foam: k,
            tint: ColorFilter.mode(C.sea.withValues(alpha: 0.75 * (1 - k)), BlendMode.srcATop),
          );
    });
    _shells(canvas);
    _particles(canvas, fx.smoke, BlendMode.srcOver, 0.5);
    _missiles(canvas);
    _flights(canvas);
    _particles(canvas, fx.glow, BlendMode.plus, 0.9);
    _sites(canvas);
    _contacts(canvas, t);
    _labels(canvas);
    _edges(canvas);
    _gesture(canvas);
  }

  // --------------------------------------------------------------------- fondo

  void _sea(Canvas canvas, Rect area, double t) {
    void layer(String path, double tile, double dx, double dy, double alpha) {
      final im = img[path];
      final k = tile / im.width * cam.zoom;
      final o = cam.toScreen(V2(dx, dy));
      final m = Matrix4.identity()
        ..translateByDouble(o.dx, o.dy, 0, 1)
        ..scaleByDouble(k, k, 1, 1);
      canvas.drawRect(
        area,
        Paint()
          ..color = Color.fromRGBO(255, 255, 255, alpha)
          ..shader = ImageShader(im, TileMode.repeated, TileMode.repeated, m.storage, filterQuality: FilterQuality.medium),
      );
    }

    // A poco zoom el oleaje se agranda: evita el moaré y conserva textura.
    final k = math.max(1.0, 0.42 / cam.zoom);
    layer('assets/world/sea.webp', 520 * k, t * 3, t * 1.5, 1);
    layer('assets/world/glint.webp', 370 * k, -t * 4, t * 3.4, 0.22);
    // De cerca aparece el oleaje menudo: el agua no se emborrona.
    final near = smooth(0.7, 1.5, cam.zoom);
    if (near > 0) {
      layer('assets/world/sea.webp', 120, t * 1.6, t * 0.8, near);
      layer('assets/world/glint.webp', 86, -t * 2, t * 1.7, near * 0.16);
    }
    canvas.drawRect(
      area,
      Paint()
        ..shader = ui.Gradient.radial(
          area.center,
          area.longestSide * 0.62,
          const [Color(0x000D1233), Color(0x000D1233), Color(0x99080B22)],
          const [0, 0.55, 1],
        ),
    );
  }

  static Paint _stroke(Color c, double w) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w;

  /// Estelas: nacen en la popa, siguen la curva del rumbo, se abren y se deshacen.
  void _wakes(Canvas canvas) {
    final foam = img['assets/world/wake.webp'];
    fx.wakes.forEach((s, w) {
      if (w.points.isEmpty || !(s.side == Side.auria || battle.sees(Side.auria, s))) return;
      // De lejos el barco se dibuja mayor de lo que es, y su estela también.
      final big = shownLength(s, cam.zoom) / (s.cls.length * cam.zoom), beam = s.cls.beam * big;
      final at = battle.shipNow(s), ahead = V2.polar(s.heading, s.cls.length * big);
      final power = s.alive ? smooth(0, 0.7, s.speed / 28) : 0.0;
      Knot knot(V2 p, double half, double a) => (Offset(p.x, p.y), half, a);
      ribbon(
        canvas,
        [
          for (final (i, (p, born, force)) in w.points.indexed)
            if (p.dist(at) > s.cls.length * 0.45 * big)
              knot(
                p,
                beam * (0.55 + (fx.now - born) * 0.085 * force),
                math.min(1, i / 10) * force * 0.8 * math.pow(math.max(0, 1 - (fx.now - born) / Fx.wakeLife), 1.6),
              ),
          if (s.alive) ...[
            knot(at - ahead * 0.42, beam * 0.56, power * 0.85),
            knot(at, beam * 0.72, power * 0.6),
            knot(at + ahead * 0.38, beam * 0.42, power * 0.5),
            knot(at + ahead * 0.49, beam * 0.12, 0),
          ],
        ],
        const Color(0xFFF1F6F7),
        texture: foam,
        repeat: 128 / (beam * 1.6),
      );
    });
  }

  // --------------------------------------------------------- órdenes y alcances

  void _dashed(Canvas c, Offset center, double r, Color color, {double w = 1.2}) {
    if (r < 6) return;
    final n = (r / 5).clamp(16, 120).toInt();
    final p = Path();
    for (var i = 0; i < n; i++) {
      p.addArc(Rect.fromCircle(center: center, radius: r), i * 2 * math.pi / n, math.pi / n);
    }
    c.drawPath(p, _stroke(color, w));
  }

  void _ranges(Canvas canvas) {
    final u = sel.inspected;
    if (u == null || !u.alive) return;
    if (u is Site) {
      if (u.kind == SiteKind.battery) _dashed(canvas, cam.toScreen(u.pos), Site.range * cam.zoom, C.alert.withValues(alpha: 0.6));
      return;
    }
    final s = u as Ship;
    final enemy = s.side == Side.vorn;
    if (enemy && !(battle.trackOf(Side.auria, s)?.identified ?? false)) return;
    final o = cam.toScreen(enemy ? battle.trackOf(Side.auria, s)!.pos : s.pos);
    void ring(double r, Color c, String label) {
      if (r <= 0) return;
      _dashed(canvas, o, r * cam.zoom, c.withValues(alpha: 0.65));
      _text(canvas, label, o + Offset(0, -r * cam.zoom - 9), c, 13);
    }

    ring(s.cls.asmRange, enemy ? C.alert : C.yellow, 'Misiles ${km(s.cls.asmRange)}');
    ring(s.cls.gunRange, enemy ? C.alert : C.foam, 'Cañón');
    if (!enemy && s.radarOn) ring(s.radarRange, C.ally, 'Radar ${km(s.radarRange)}');
  }

  /// Traza un rumbo con una línea fina que nace en [from], y marca dónde acaba.
  void _course(Canvas canvas, Offset from, List<V2> pts, Color c, double width) {
    if (pts.length < 2) return;
    // Lo que ya se ha recorrido desde que se calculó no se pinta.
    var near = 0;
    for (var i = 1; i < pts.length; i++) {
      if ((cam.toScreen(pts[i]) - from).distance < (cam.toScreen(pts[near]) - from).distance) near = i;
    }
    final path = Path()..moveTo(from.dx, from.dy);
    for (final p in pts.skip(near + 1)) {
      final o = cam.toScreen(p);
      path.lineTo(o.dx, o.dy);
    }
    canvas.drawPath(path, _stroke(c, width)..strokeJoin = StrokeJoin.round);
    final end = cam.toScreen(pts.last), d = end - (pts.length > 2 ? cam.toScreen(pts[pts.length - 3]) : from);
    if (d.distance < 0.1) return;
    final n = Offset(-d.dy, d.dx) / d.distance * 5;
    canvas.drawLine(end - n, end + n, _stroke(c, width));
  }

  void _orders(Canvas canvas) {
    for (final s in battle.fleet(Side.auria)) {
      if (s.dest == null) continue;
      final c = C.foam.withValues(alpha: sel.own.contains(s) ? 0.5 : 0.18);
      _course(canvas, cam.toScreen(battle.shipNow(s)), sel.course(battle, s), c, 1.2);
    }
    for (final f in battle.flights) {
      if (f.side != Side.auria || f.returning) continue;
      canvas.drawCircle(cam.toScreen(f.dest), 4, _stroke(C.foam.withValues(alpha: 0.35), 1));
    }
  }

  // ------------------------------------------------------------------ unidades

  /// El barco se separa del agua como en una foto aérea: al sol, con su sombra, su espuma y su estela.
  void _ship(Canvas canvas, Ship s) {
    final o = cam.toScreen(battle.shipNow(s));
    final len = shownLength(s, cam.zoom), k = len / s.cls.length;
    if (!(Offset.zero & cam.screen).inflate(len).contains(o)) return;
    final near = detail(s.cls.length * cam.zoom, iconLength(s));
    if (near > 0) {
      img
          .sprite(s.cls.topImage)
          .draw(
            canvas,
            o,
            s.heading,
            Size(s.cls.imageLength * k, s.cls.imageBeam * k),
            shadow: sun * (s.cls.beam * k * 0.3),
            foam: smooth(0, 0.8, s.speed / 28),
            alpha: near,
          );
    }
    Glyphs.draw(
      canvas,
      s.cls.jets > 0 ? Glyphs.carrier : Glyphs.ship,
      o,
      s.heading,
      len,
      s.side == Side.auria ? C.ally : C.alert,
      alpha: 1 - near,
    );
    if (s.decoyT > 0) _dashed(canvas, o, 60 * cam.zoom + 14, C.foam.withValues(alpha: 0.35));
  }

  /// Tamaño del icono de una aeronave: de lejos nunca es menor.
  static const airIcon = 21.0;

  void _flights(Canvas canvas) {
    for (final f in battle.flights) {
      final o = cam.toScreen(battle.flightNow(f)), c = f.side == Side.auria ? C.ally : C.alert;
      final im = img.sprite(f.isHeli ? 'assets/ships/heli_top.webp' : 'assets/ships/jet_top.webp');
      // Vuelan alto: se ven algo mayores que en cubierta, y su sombra cae lejos.
      final real = 18 * cam.zoom * 2.4, w = math.max(real, airIcon), near = detail(real, airIcon);
      if (near > 0) {
        for (var i = 0; i < f.count; i++) {
          final off = V2.polar(f.heading + math.pi * 0.72, i * w * 1.05);
          im.draw(canvas, o + Offset(off.x, off.y), f.heading, Size(w, w * 14 / 18), shadow: sun * (w * 0.95), alpha: near);
        }
      }
      Glyphs.draw(canvas, f.isHeli ? Glyphs.heli : Glyphs.jet, o, f.heading, w, c, alpha: 1 - near);
      if (f.isHeli && near > 0) _rotor(canvas, o, w * 0.46, near);
    }
  }

  /// Rotor girando: el disco que se ve en una foto, con las palas movidas.
  void _rotor(Canvas canvas, Offset o, double r, double alpha) {
    const pale = Color(0xFFE2E8EB);
    canvas.drawCircle(
      o,
      r,
      Paint()
        ..shader = ui.Gradient.radial(
          o,
          r,
          [
            for (final a in const [0.02, 0.10, 0.20, 0.0]) pale.withValues(alpha: a * alpha),
          ],
          const [0, 0.55, 0.93, 1],
        ),
    );
    canvas.save();
    canvas.translate(o.dx, o.dy);
    canvas.rotate((battle.time + battle.lag) * 19);
    for (var b = 0; b < 4; b++) {
      canvas.rotate(math.pi / 2);
      canvas.drawArc(
        Rect.fromCircle(center: Offset.zero, radius: r * 0.96),
        0,
        0.5,
        true,
        Paint()
          ..shader = ui.Gradient.sweep(
            Offset.zero,
            [pale.withValues(alpha: 0), pale.withValues(alpha: 0.2 * alpha), pale.withValues(alpha: 0)],
            const [0, 0.6, 1],
            TileMode.clamp,
            0,
            0.5,
          ),
      );
    }
    canvas.restore();
  }

  void _missiles(Canvas canvas) {
    final near = smooth(1.2, 2.4, cam.zoom);
    // Humo: una cinta continua que se ensancha y se deshace.
    fx.trails.forEach((m, t) {
      final live = switch (m) {
        final Missile m when m.alive => battle.missileNow(m),
        final Interceptor i when i.alive => i.pos,
        _ => null,
      };
      Knot knot(V2 p, double age, double force) {
        final k = (1 - age / Fx.trailLife).clamp(0.0, 1.0);
        return (cam.toScreen(p), math.max((2.2 + age * 3.4) * cam.zoom, 1.1) * (0.6 + 0.4 * force), 0.62 * k * k * force);
      }

      ribbon(
        canvas,
        [for (final (p, born, force) in t.points) knot(p, fx.now - born, force), if (live != null) knot(live, 0, t.points.last.$3)],
        const Color(0xFFE3E8EA),
        texture: img.puff,
        repeat: 0,
      );
    });
    for (final m in battle.missiles) {
      final o = cam.toScreen(battle.missileNow(m));
      final d = Offset(math.cos(m.heading), math.sin(m.heading)), n = Offset(-d.dy, d.dx);
      final l = math.max(9 * cam.zoom, 7.0), w = l * 0.075;
      final c = m.side == Side.auria ? C.ally : C.alert;
      if (near > 0) {
        // Llama, aletas y cuerpo.
        canvas.drawPath(
          Path()..addPolygon([
            o - d * l * 0.46 + n * w,
            o - d * l * (0.95 + 0.12 * math.sin(battle.time * 60)),
            o - d * l * 0.46 - n * w,
          ], true),
          Paint()..color = const Color(0xFFFFC46B),
        );
        canvas.drawPath(
          Path()..addPolygon([o - d * l * 0.18, o - d * l * 0.46 + n * w * 3.4, o - d * l * 0.46 - n * w * 3.4], true),
          Paint()..color = const Color(0xFF7D8790),
        );
      }
      canvas.drawLine(
        o - d * l * 0.45,
        o + d * l * 0.45,
        _stroke(Color.lerp(c, const Color(0xFFE6EAEC), near)!, math.max(2.2, w * 2))..strokeCap = StrokeCap.round,
      );
      if (near > 0) {
        canvas.drawLine(o + d * l * 0.2, o + d * l * 0.24, _stroke(c, w * 2));
      } else {
        canvas.drawCircle(o - d * l * 0.6, 1.8, Paint()..color = const Color(0xFFFFE0A0));
      }
    }
    for (final i in battle.interceptors) {
      canvas.drawCircle(cam.toScreen(i.pos), math.max(1.7, cam.zoom), Paint()..color = C.foam);
    }
  }

  void _shells(Canvas canvas) {
    for (final s in battle.shells) {
      final o = cam.toScreen(s.pos);
      final d = s.aim - s.pos;
      final l = math.max(d.length, 1);
      canvas.drawLine(o, o - Offset(d.x / l, d.y / l) * 8, _stroke(const Color(0xFFFFD48A), 1.8));
    }
  }

  void _particles(Canvas canvas, List<Particle> list, BlendMode mode, double alpha) {
    if (list.isEmpty) return;
    final tf = <RSTransform>[], rects = <Rect>[], colors = <Color>[];
    const src = Rect.fromLTWH(0, 0, 64, 64);
    final minR = 1.6 / cam.zoom;
    final view = (Offset.zero & cam.screen).inflate(60);
    for (final p in list) {
      final o = cam.toScreen(V2(p.x, p.y));
      if (!view.contains(o)) continue;
      final k = 1 - p.life / p.max;
      final r = math.max(p.r0 + (p.r1 - p.r0) * k, minR) * cam.zoom;
      final s = r / 32;
      tf.add(RSTransform(s, 0, o.dx - r, o.dy - r));
      rects.add(src);
      colors.add(p.color.withValues(alpha: alpha * (1 - k) * (k < 0.08 ? k / 0.08 : 1)));
    }
    if (tf.isEmpty) return;
    canvas.drawAtlas(img.puff, tf, rects, colors, BlendMode.modulate, null, Paint()..blendMode = mode);
  }

  // ------------------------------------------------------------------- rótulos

  TextPainter _label(String s, Color c, double size, {bool bold = false}) => TextPainter(
    text: TextSpan(
      text: s,
      style: (bold ? T.strong : T.label).copyWith(
        color: c,
        fontSize: size,
        shadows: const [
          Shadow(color: Color(0xDD080B22), blurRadius: 4),
          Shadow(color: Color(0xDD080B22), blurRadius: 2),
        ],
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  void _text(Canvas canvas, String s, Offset center, Color c, double size, {bool bold = false}) {
    final p = _label(s, c, size, bold: bold);
    p.paint(canvas, center - Offset(p.width / 2, p.height / 2));
    p.dispose();
  }

  /// Nombre y barra de vida de algo que ocupa [r] píxeles alrededor de [o]. Se omite si no cabe.
  void _name(Canvas canvas, String s, Offset o, double r, Color c, {double? health, bool must = false, Color? bar, bool on = false}) {
    final p = _label(s, c, 14, bold: true);
    final size = Size(math.max(p.width, 34), p.height + (health == null ? 0 : 6));
    final at = _space.place(size, must: must, [
      o + Offset(-size.width / 2, r + 4),
      o + Offset(-size.width / 2, -r - 4 - size.height),
      o + Offset(r + 6, -size.height / 2),
      o + Offset(-r - 6 - size.width, -size.height / 2),
    ]);
    if (at != null) {
      if (on) {
        canvas.drawRRect(
          RRect.fromRectAndRadius((at & size).inflate(4), const Radius.circular(3)),
          Paint()..color = const Color(0xB3080B22),
        );
      }
      p.paint(canvas, at + Offset((size.width - p.width) / 2, 0));
      if (health != null) {
        final b = Rect.fromLTWH(at.dx + size.width / 2 - 17, at.dy + p.height + 1.5, 34, 3);
        canvas.drawRect(b, Paint()..color = const Color(0xAA080B22));
        canvas.drawRect(Rect.fromLTWH(b.left, b.top, b.width * health, b.height), Paint()..color = bar ?? c);
      }
    }
    p.dispose();
  }

  void _sites(Canvas canvas) {
    for (final s in battle.sites) {
      final o = cam.toScreen(s.pos);
      if (!s.alive) {
        canvas.drawCircle(o, math.max(s.radius * 0.8 * cam.zoom, 6), Paint()..color = const Color(0x66110D0B));
        continue;
      }
      final civil = s.kind == SiteKind.port;
      final c = civil ? C.foam : C.alert;
      final r = math.max(s.radius * cam.zoom, 11.0);
      final on = sel.inspected == s;
      canvas.drawRect(Rect.fromCenter(center: o, width: r * 2, height: r * 2), _stroke(c.withValues(alpha: on ? 1 : 0.65), on ? 2.4 : 1.3));
      if (s.health < 1) {
        final b = Rect.fromLTWH(o.dx - r, o.dy + r + 3, r * 2, 3);
        canvas.drawRect(b, Paint()..color = const Color(0x99080B22));
        canvas.drawRect(Rect.fromLTWH(b.left, b.top, b.width * s.health, 3), Paint()..color = c);
      }
      _space.block(Rect.fromCircle(center: o, radius: r));
      if (cam.zoom > 0.24 || on) _name(canvas, s.kind.label, o, r, c, must: on);
    }
  }

  void _labels(Canvas canvas) {
    final seen = [
      for (final s in battle.ships)
        if (s.alive && (s.side == Side.auria || battle.sees(Side.auria, s))) s,
    ];
    final spots = {for (final s in seen) s: cam.toScreen(battle.shipNow(s))};
    // Alto y ancho que ocupa el barco según su rumbo.
    double reach(Ship s) => math.max(shownLength(s, cam.zoom) * 0.5 * math.sin(s.heading).abs(), shownLength(s, cam.zoom) * 0.14) + 5;
    for (final s in seen) {
      final h = reach(s), w = math.max(shownLength(s, cam.zoom) * 0.5 * math.cos(s.heading).abs(), 6.0);
      _space.block(Rect.fromCenter(center: spots[s]!, width: w * 1.6, height: h * 1.6));
    }
    for (final f in battle.flights) {
      final r = math.max(18 * cam.zoom * 2.4, airIcon) * 0.5, own = f.side == Side.auria;
      _name(canvas, f.isHeli ? 'Helicóptero' : 'Cazas', cam.toScreen(battle.flightNow(f)), r + 2, own ? C.ally : C.alert);
    }
    // Primero lo elegido: si falta sitio, sobra lo demás.
    seen.sort((a, b) => (sel.inspected == b ? 1 : 0) - (sel.inspected == a ? 1 : 0));
    for (final s in seen) {
      final own = s.side == Side.auria, o = spots[s]!;
      // Con toda la flota elegida no hace falta señalar a nadie.
      final on = sel.inspected == s || (sel.own.length == 1 && sel.own.contains(s));
      _name(
        canvas,
        own ? s.name : s.cls.type.split(' ').first,
        o,
        reach(s),
        own ? (on ? Colors.white : C.ally) : C.alert,
        health: s.health,
        bar: own ? healthColor(s.health) : C.alert,
        must: sel.inspected == s,
        on: on,
      );
      if (own && s.radarOn) {
        // Pulso: recuerda que estás emitiendo.
        final k = (sel.now * 0.45) % 1;
        canvas.drawCircle(o, shownLength(s, cam.zoom) * 0.4 + 44 * k, _stroke(C.foam.withValues(alpha: 0.22 * (1 - k)), 1));
      }
    }
  }

  /// Flechas hacia lo que no cabe en la pantalla. Tocarlas lleva la cámara hasta allí.
  void _edges(Canvas canvas) {
    for (final (u, at, angle) in edgeMarks(battle, cam, hud)) {
      final own = u.side == Side.auria, c = own ? C.ally : C.alert;
      Glyphs.arrow(canvas, at, angle, c);
      if (u is Ship) Glyphs.draw(canvas, u.cls.jets > 0 ? Glyphs.carrier : Glyphs.ship, at, own ? u.heading : 0, 20, c);
    }
  }

  /// Orden que se está trazando con el dedo, y eco de la última.
  void _gesture(Canvas canvas) {
    if (sel.ping case (final at, final t) when sel.now - t < 0.7) {
      final k = (sel.now - t) / 0.7;
      canvas.drawCircle(cam.toScreen(at), 8 + 26 * k, _stroke(C.foam.withValues(alpha: 0.7 * (1 - k)), 1.4));
    }
    final d = drag();
    if (d == null) return;
    final s = d.from as Ship, a = cam.toScreen(battle.shipNow(s)), foe = aimed?.call(d.to), c = foe == null ? C.foam : C.alert;
    if ((d.to - a).distance < 8) return;
    if (foe != null) {
      canvas.drawLine(a, d.to, _stroke(c.withValues(alpha: 0.8), 1.6));
      canvas.drawCircle(d.to, 30, _stroke(c, 1.6));
    } else {
      // El camino que harán de verdad, con sus viradas, mientras se mueve el dedo.
      final group = sel.own.contains(s) ? sel.own : {s};
      for (final (x, p) in battle.stations(group, cam.toWorld(d.to) + (group.length > 1 ? _lead(group, s) : V2.zero))) {
        _course(
          canvas,
          cam.toScreen(battle.shipNow(x)),
          sel.course(battle, x, p),
          c.withValues(alpha: x == s ? 0.95 : 0.45),
          x == s ? 2 : 1.4,
        );
      }
    }
    final m = s.pos.dist(cam.toWorld(d.to));
    // El rótulo va por encima del dedo, no debajo.
    _text(canvas, foe == null ? '${km(m)}, ${(m / s.cls.speed).round()} s' : 'Atacar', d.to - const Offset(0, 58), C.foam, 18, bold: true);
  }

  /// Lo que hay del barco [s] al centro de su grupo: el dedo lleva el barco, no el centro.
  static V2 _lead(Set<Ship> group, Ship s) => group.fold(V2.zero, (a, x) => a + x.pos) * (1 / group.length) - s.pos;

  void _contacts(Canvas canvas, double t) {
    battle.tracks[Side.auria]!.forEach((u, tr) {
      if (tr.firm || !u.alive) return;
      final o = cam.toScreen(tr.pos);
      final fade = tr.age <= 0 ? 1.0 : (1 - tr.age / 16).clamp(0.25, 1.0);
      final r = math.max(420 * cam.zoom, 15.0);
      canvas.drawCircle(o, r, Paint()..color = C.alert.withValues(alpha: 0.09 * fade));
      _dashed(canvas, o, r, C.alert.withValues(alpha: 0.75 * fade), w: 1.5);
      final d = Path()
        ..addPolygon([o + const Offset(0, -7), o + const Offset(7, 0), o + const Offset(0, 7), o + const Offset(-7, 0)], true);
      canvas.drawPath(d, Paint()..color = const Color(0xAA080B22));
      canvas.drawPath(d, _stroke(sel.inspected == u ? C.yellow : C.alert, 1.8));
      _space.block(Rect.fromCircle(center: o, radius: 8));
      _name(canvas, tr.identified ? (u as Ship).cls.type.split(' ').first : '¿?', o, 8, C.alert, must: sel.inspected == u);
    });
  }

  @override
  bool shouldRepaint(BattlePainter old) => false;
}
