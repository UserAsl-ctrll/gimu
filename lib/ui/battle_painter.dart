import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../sim/battle.dart';
import '../sim/specs.dart';
import '../sim/units.dart';
import '../sim/v2.dart';
import 'fx.dart';
import 'images.dart';
import 'theme.dart';

/// Cámara: centro en metros y zoom en píxeles por metro.
class BattleCamera {
  V2 center = const V2(1500, 3000);
  double zoom = 0.4;
  Size view = Size.zero;

  Offset toScreen(V2 p) => Offset((p.x - center.x) * zoom + view.width / 2, (p.y - center.y) * zoom + view.height / 2);
  V2 toWorld(Offset o) => V2((o.dx - view.width / 2) / zoom + center.x, (o.dy - view.height / 2) / zoom + center.y);

  void clamp(V2 world) {
    final fit = math.min(view.width / world.x, view.height / world.y);
    zoom = zoom.clamp(math.max(fit * 0.9, 0.05), 3.2);
    center = V2(center.x.clamp(0, world.x), center.y.clamp(0, world.y));
  }
}

/// Lo que el jugador tiene seleccionado y ve en pantalla.
class BattleSelection {
  final Set<Ship> own = {};
  Unit? inspected;
}

/// Longitud en pantalla: a poco zoom se exagera para que el barco siga legible.
double shownLength(Ship s, double zoom) => math.max(s.cls.length * zoom, 24 + s.cls.length * 0.12);

class BattlePainter extends CustomPainter {
  BattlePainter(this.battle, this.cam, this.sel, this.fx, this.img, {required Listenable repaint}) : super(repaint: repaint);

  final Battle battle;
  final BattleCamera cam;
  final BattleSelection sel;
  final Fx fx;
  final GameImages img;

  static final _sprite = Paint()..filterQuality = FilterQuality.medium;

  @override
  void paint(Canvas canvas, Size size) {
    cam.view = size;
    cam.clamp(battle.size);
    final z = cam.zoom, t = battle.time;
    canvas.clipRect(Offset.zero & size);
    _sea(canvas, size, t);

    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(z);
    canvas.translate(-cam.center.x, -cam.center.y);
    _wakes(canvas);
    for (final i in battle.islands) {
      final im = img[i.image];
      canvas.drawImageRect(
        im,
        Rect.fromLTWH(0, 0, im.width.toDouble(), im.height.toDouble()),
        Rect.fromCenter(center: Offset(i.pos.x, i.pos.y), width: i.size.x, height: i.size.y),
        _sprite,
      );
    }
    canvas.restore();

    _bounds(canvas);
    _ranges(canvas);
    _orders(canvas);
    for (final s in battle.ships) {
      if (s.alive && (s.side == Side.auria || battle.sees(Side.auria, s))) _ship(canvas, s);
    }
    fx.sinking.forEach((s, t) {
      if (t >= Fx.sinkTime) return;
      final k = 1 - t / Fx.sinkTime, len = shownLength(s, cam.zoom) / s.cls.length * (0.86 + 0.14 * k);
      final im = img[s.cls.topImage], o = cam.toScreen(s.pos);
      canvas.save();
      canvas.translate(o.dx, o.dy);
      canvas.rotate(s.heading + (1 - k) * 0.25);
      canvas.drawImageRect(
        im,
        Rect.fromLTWH(0, 0, im.width.toDouble(), im.height.toDouble()),
        Rect.fromCenter(center: Offset.zero, width: s.cls.imageLength * len, height: s.cls.imageBeam * len),
        Paint()
          ..filterQuality = FilterQuality.medium
          ..color = Color.fromRGBO(255, 255, 255, k)
          ..colorFilter = ColorFilter.mode(C.sea.withValues(alpha: 0.75 * (1 - k)), BlendMode.srcATop),
      );
      canvas.restore();
    });
    _shells(canvas);
    _particles(canvas, fx.smoke, BlendMode.srcOver, 0.5);
    _missiles(canvas);
    _flights(canvas);
    _particles(canvas, fx.glow, BlendMode.plus, 0.9);
    _sites(canvas);
    _labels(canvas);
    _contacts(canvas, t);
  }

  // --------------------------------------------------------------------- fondo

  void _sea(Canvas canvas, Size size, double t) {
    void layer(String path, double tile, double dx, double dy, double alpha) {
      final im = img[path];
      final k = tile / im.width * cam.zoom;
      final o = cam.toScreen(V2(dx, dy));
      final m = Matrix4.identity()
        ..translateByDouble(o.dx, o.dy, 0, 1)
        ..scaleByDouble(k, k, 1, 1);
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..color = Color.fromRGBO(255, 255, 255, alpha)
          ..shader = ImageShader(im, TileMode.repeated, TileMode.repeated, m.storage, filterQuality: FilterQuality.medium),
      );
    }

    // A poco zoom el oleaje se agranda: evita el moaré y conserva textura.
    final k = math.max(1.0, 0.42 / cam.zoom);
    layer('assets/world/sea.webp', 520 * k, t * 3, t * 1.5, 1);
    layer('assets/world/glint.webp', 370 * k, -t * 4, t * 3.4, 0.75);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.radial(
          size.center(Offset.zero),
          size.longestSide * 0.62,
          const [Color(0x00081B26), Color(0x00081B26), Color(0x99061722)],
          const [0, 0.55, 1],
        ),
    );
  }

  void _bounds(Canvas canvas) {
    final r = Rect.fromPoints(cam.toScreen(V2.zero), cam.toScreen(battle.size));
    final p = Path()
      ..addRect(Offset.zero & cam.view)
      ..addRect(r)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(p, Paint()..color = const Color(0x88061722));
    canvas.drawRect(r, _stroke(C.line, 1));
  }

  static Paint _stroke(Color c, double w) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w;

  void _wakes(Canvas canvas) {
    fx.wakes.forEach((s, w) {
      if (w.length < 3 || !(s.side == Side.auria || battle.sees(Side.auria, s))) return;
      final half = s.cls.beam * 0.42;
      for (final (spread, alpha) in [(1.5, 0.05), (1.0, 0.07), (0.6, 0.10), (0.25, 0.16)]) {
        final left = <Offset>[], right = <Offset>[];
        for (var i = 0; i < w.length; i++) {
          final dir = (w[math.min(i + 1, w.length - 1)] - w[math.max(i - 1, 0)]);
          final l = math.max(dir.length, 0.01);
          final age = 1 - i / w.length;
          final r = half * (0.75 + age * spread * 1.5);
          final n = V2(-dir.y / l * r, dir.x / l * r);
          left.add(Offset(w[i].x + n.x, w[i].y + n.y));
          right.add(Offset(w[i].x - n.x, w[i].y - n.y));
        }
        canvas.drawPath(
          Path()..addPolygon([...left, ...right.reversed], true),
          Paint()
            ..shader = ui.Gradient.linear(Offset(w.first.x, w.first.y), Offset(w.last.x, w.last.y), [
              const Color(0x00E6F4F8),
              Color.fromRGBO(230, 244, 248, alpha * (s.speed / s.cls.speed).clamp(0.2, 1)),
            ]),
        );
      }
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

  void _orders(Canvas canvas) {
    for (final s in battle.fleet(Side.auria)) {
      final d = s.dest;
      if (d == null) continue;
      final a = cam.toScreen(s.pos), b = cam.toScreen(d);
      final on = sel.own.contains(s);
      final c = C.ally.withValues(alpha: on ? 0.75 : 0.28);
      final len = (b - a).distance;
      final dir = len == 0 ? Offset.zero : (b - a) / len;
      for (var k = 0.0; k < len; k += 11) {
        canvas.drawLine(a + dir * k, a + dir * math.min(k + 5, len), _stroke(c, 1.4));
      }
      canvas.drawCircle(b, 4, _stroke(c, 1.6));
    }
    for (final f in battle.flights) {
      if (f.side != Side.auria || f.returning) continue;
      canvas.drawCircle(cam.toScreen(f.dest), 5, _stroke(C.ally.withValues(alpha: 0.5), 1.2));
    }
  }

  // ------------------------------------------------------------------ unidades

  void _sprite3(Canvas canvas, ui.Image im, Offset at, double heading, double w, double h, {double shadow = 0}) {
    canvas.save();
    if (shadow > 0) {
      canvas.save();
      canvas.translate(at.dx + shadow, at.dy + shadow * 1.2);
      canvas.rotate(heading);
      canvas.drawImageRect(
        im,
        Rect.fromLTWH(0, 0, im.width.toDouble(), im.height.toDouble()),
        Rect.fromCenter(center: Offset.zero, width: w, height: h),
        Paint()
          ..filterQuality = FilterQuality.medium
          ..colorFilter = const ColorFilter.mode(Color(0x66030D13), BlendMode.srcIn),
      );
      canvas.restore();
    }
    canvas.translate(at.dx, at.dy);
    canvas.rotate(heading);
    canvas.drawImageRect(
      im,
      Rect.fromLTWH(0, 0, im.width.toDouble(), im.height.toDouble()),
      Rect.fromCenter(center: Offset.zero, width: w, height: h),
      _sprite,
    );
    canvas.restore();
  }

  void _ship(Canvas canvas, Ship s) {
    final o = cam.toScreen(s.pos);
    final len = shownLength(s, cam.zoom), k = len / s.cls.length;
    if (sel.own.contains(s) || sel.inspected == s) {
      final c = s.side == Side.auria ? C.ally : C.alert;
      canvas.save();
      canvas.translate(o.dx, o.dy);
      canvas.rotate(s.heading);
      final r = Rect.fromCenter(center: Offset.zero, width: len + 20, height: s.cls.beam * k + 18);
      canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(r.height / 2)), Paint()..color = c.withValues(alpha: 0.13));
      canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(r.height / 2)), _stroke(c.withValues(alpha: 0.9), 1.6));
      canvas.restore();
    }
    _sprite3(canvas, img[s.cls.topImage], o, s.heading, s.cls.imageLength * k, s.cls.imageBeam * k, shadow: 4 * k);
    if (s.decoyT > 0) _dashed(canvas, o, 60 * cam.zoom + 14, C.foam.withValues(alpha: 0.6));
  }

  void _flights(Canvas canvas) {
    for (final f in battle.flights) {
      final o = cam.toScreen(f.pos);
      final im = img[f.isHeli ? 'assets/ships/heli_top.webp' : 'assets/ships/jet_top.webp'];
      final w = math.max(18 * cam.zoom * 1.6, 21.0);
      for (var i = 0; i < f.count; i++) {
        final off = V2.polar(f.heading + math.pi * 0.72, i * w * 1.05);
        final at = o + Offset(off.x, off.y);
        _sprite3(canvas, im, at, f.heading, w, w * 14 / 18, shadow: w * 0.35);
        if (f.isHeli) {
          final a = battle.time * 26;
          for (var b = 0; b < 2; b++) {
            final d = Offset(math.cos(a + b * math.pi / 2), math.sin(a + b * math.pi / 2)) * (w * 0.42);
            canvas.drawLine(at - d, at + d, _stroke(const Color(0xAA15191B), 1.3));
          }
        }
      }
      canvas.drawCircle(o, w * 0.75, _stroke((f.side == Side.auria ? C.ally : C.alert).withValues(alpha: 0.35), 1));
    }
  }

  void _missiles(Canvas canvas) {
    for (final m in battle.missiles) {
      final o = cam.toScreen(m.pos);
      final d = Offset(math.cos(m.heading), math.sin(m.heading));
      final l = math.max(9 * cam.zoom, 9.0);
      final c = m.side == Side.auria ? C.ally : C.alert;
      canvas.drawCircle(o, 6.5, Paint()..color = c.withValues(alpha: 0.22));
      canvas.drawLine(o - d * l * 0.5, o + d * l * 0.5, _stroke(c, 2.6)..strokeCap = StrokeCap.round);
      canvas.drawCircle(o - d * l * 0.6, 2.2, Paint()..color = const Color(0xFFFFE0A0));
    }
    for (final i in battle.interceptors) {
      canvas.drawCircle(cam.toScreen(i.pos), 2, Paint()..color = C.foam);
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
    final view = (Offset.zero & cam.view).inflate(60);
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

  void _text(Canvas canvas, String s, Offset center, Color c, double size, {bool bold = false}) {
    final p = TextPainter(
      text: TextSpan(
        text: s,
        style: (bold ? T.strong : T.label).copyWith(
          color: c,
          fontSize: size,
          shadows: const [
            Shadow(color: Color(0xDD061722), blurRadius: 4),
            Shadow(color: Color(0xDD061722), blurRadius: 2),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    p.paint(canvas, center - Offset(p.width / 2, p.height / 2));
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
        canvas.drawRect(b, Paint()..color = const Color(0x99061722));
        canvas.drawRect(Rect.fromLTWH(b.left, b.top, b.width * s.health, 3), Paint()..color = c);
      }
      if (cam.zoom > 0.16 || on) _text(canvas, s.kind.label, o - Offset(0, r + 10), c, 14, bold: on);
    }
  }

  void _labels(Canvas canvas) {
    for (final s in battle.ships) {
      if (!s.alive) continue;
      final own = s.side == Side.auria;
      if (!own && !battle.sees(Side.auria, s)) continue;
      final o = cam.toScreen(s.pos);
      final len = shownLength(s, cam.zoom);
      final y = o.dy + math.max(len * 0.5 * math.sin(s.heading).abs(), s.cls.beam * len / s.cls.length / 2) + 13;
      final c = own ? C.ally : C.alert;
      _text(canvas, own ? s.name : s.cls.type.split(' ').first, Offset(o.dx, y), c, 14, bold: true);
      final b = Rect.fromCenter(center: Offset(o.dx, y + 11), width: 40, height: 3.5);
      canvas.drawRect(b, Paint()..color = const Color(0xAA061722));
      canvas.drawRect(Rect.fromLTWH(b.left, b.top, b.width * s.health, b.height), Paint()..color = own ? healthColor(s.health) : C.alert);
      if (own && s.radarOn) {
        // Pulso: recuerda que estás emitiendo.
        final k = (battle.time * 0.45) % 1;
        canvas.drawCircle(o, len * 0.4 + 60 * k, _stroke(C.ally.withValues(alpha: 0.4 * (1 - k)), 1.3));
      }
    }
  }

  void _contacts(Canvas canvas, double t) {
    battle.tracks[Side.auria]!.forEach((u, tr) {
      if (tr.firm || !u.alive) return;
      final o = cam.toScreen(tr.pos);
      final fade = tr.age <= 0 ? 1.0 : (1 - tr.age / 16).clamp(0.25, 1.0);
      final r = math.max(420 * cam.zoom, 20.0);
      canvas.drawCircle(o, r, Paint()..color = C.alert.withValues(alpha: 0.09 * fade));
      _dashed(canvas, o, r, C.alert.withValues(alpha: 0.75 * fade), w: 1.5);
      final d = Path()
        ..addPolygon([o + const Offset(0, -9), o + const Offset(9, 0), o + const Offset(0, 9), o + const Offset(-9, 0)], true);
      canvas.drawPath(d, Paint()..color = const Color(0xAA061722));
      canvas.drawPath(d, _stroke(sel.inspected == u ? C.yellow : C.alert, 1.8));
      _text(canvas, tr.identified ? (u as Ship).cls.type.split(' ').first : '¿?', o + const Offset(0, 20), C.alert, 14, bold: true);
    });
  }

  @override
  bool shouldRepaint(BattlePainter old) => false;
}
