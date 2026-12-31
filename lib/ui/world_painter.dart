import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../sim/combat.dart';
import '../sim/specs.dart';
import '../sim/squad.dart';
import '../sim/theater.dart';
import '../sim/units.dart';
import '../sim/v2.dart';
import '../world/bases.dart';
import '../world/quests.dart';
import '../world/world.dart';
import 'fx.dart';
import 'glyphs.dart';
import 'images.dart';
import 'map_view.dart';
import 'sprites.dart';
import 'theme.dart';

/// Dónde está cada cosa ahora mismo, entre un paso de la simulación y el siguiente.
extension Smooth on Combat {
  V2 shipNow(Ship s) => s.berth != null ? s.pos : s.pos + s.helm.velocity * lag;
  V2 flightNow(Flight f) => f.pos + V2.polar(f.heading, f.speed * lag);
  V2 missileNow(Missile m) => m.pos + V2.polar(m.heading, Missile.speed * lag);
}

/// Lo que el jugador tiene en la mano y en pantalla.
class Desk {
  /// Grupo que recibirá las órdenes.
  Squad? hand;

  /// Lo que enseña la ficha: un barco, un grupo, una base.
  Object? shown;

  /// Punto del mar que se ha tocado.
  V2? mark;

  /// Dónde se dio la última orden, y cuándo.
  (V2, double)? ping;

  /// Segundos de pantalla: mueven las animaciones aunque el mundo esté en pausa.
  double now = 0;
}

Color ownerColor(Owner o) => switch (o) {
  Owner.auria => C.auria,
  Owner.vorn => C.vorn,
  Owner.siege => C.gold,
};

/// Largo en pantalla. De lejos es un icono pequeño; de cerca, el barco a su escala.
double shownLength(Ship s, double zoom) => math.max(s.cls.length * zoom, iconLength(s));
double iconLength(Ship s) => 13 + s.cls.length * 0.075;

/// Cuánto se ve del barco real (1) y cuánto del icono (0).
double _detail(double real, double icon) => smooth(icon * 0.55, icon * 0.95, real);

/// Todo el Estrecho, de la carta entera a la cubierta de un barco, sin cambiar de pantalla.
class WorldPainter extends CustomPainter {
  WorldPainter(
    this.world,
    this.cam,
    this.desk,
    this.fx,
    this.img,
    this.cards, {
    required this.dpr,
    required this.hud,
    required this.drag,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final World world;
  final MapCamera cam;
  final Desk desk;
  final Fx fx;
  final GameImages img;

  /// Miniaturas de las ciudades, según se van cargando.
  final Map<String, ui.Image> cards;
  final double dpr;
  final EdgeInsets Function() hud;
  final DragOrder? Function() drag;
  LabelSpace _space = LabelSpace();

  Theater get map => world.map;

  /// 0: se ve la carta. 1: se ve el agua.
  double get _near => smooth(0.034, 0.058, cam.zoom);

  /// 1: cada grupo es una sola insignia. 0: se ven sus barcos.
  double get _far => 1 - smooth(0.018, 0.027, cam.zoom);

  @override
  void paint(Canvas canvas, Size size) {
    final screen = Offset.zero & size;
    _space = LabelSpace();
    canvas.clipRect(screen);
    // Un impacto se nota un instante, y solo si se está mirando de cerca.
    final jolt = fx.shake * fx.shake * 5 * _near;
    canvas.translate(math.sin(desk.now * 61) * jolt, math.cos(desk.now * 47) * jolt);
    _ground(canvas, screen.inflate(6));
    if (world.light < 1) {
      canvas.drawRect(screen.inflate(8), Paint()..color = const Color(0xFF060A24).withValues(alpha: 0.42 * (1 - world.light)));
    }
    _watch(canvas);
    _courses(canvas);
    _wrecks(canvas);
    for (final s in world.ships) {
      if (_visible(s)) _ship(canvas, s);
    }
    _shells(canvas);
    _particles(canvas, fx.smoke, BlendMode.srcOver, 0.5);
    _missiles(canvas);
    _flights(canvas);
    _particles(canvas, fx.glow, BlendMode.plus, 0.9);
    _sites(canvas);
    _groups(canvas);
    _places(canvas, screen);
    _quests(canvas, screen);
    _names(canvas);
    _seas(canvas, screen);
    _edges(canvas);
    _gesture(canvas);
  }

  bool _visible(Ship s) => s.alive && s.berth == null && world.sees(Side.auria, s);

  // --------------------------------------------------------------------- fondo

  void _ground(Canvas canvas, Rect area) {
    final k = _near, v = cam.visible, u = map.unit, z = cam.zoom;
    final sheet = Rect.fromLTRB(v.left / u, v.top / u, v.right / u, v.bottom / u);
    void inWorld(double scale, void Function() draw, [V2 at = V2.zero]) {
      canvas.save();
      final o = cam.toScreen(at);
      canvas.translate(o.dx, o.dy);
      canvas.scale(scale);
      draw();
      canvas.restore();
    }

    if (k < 1) {
      final chart = img.chart;
      if (chart != null && z * u * dpr > 1.3) {
        inWorld(z * u, () => chart.paint(canvas, sheet, fine: z * u > 1.1));
      } else {
        canvas.drawImageRect(img[map.image], sheet, Offset.zero & cam.screen, Paint()..filterQuality = FilterQuality.medium);
      }
      for (final MapEntry(key: id, value: im) in cards.entries) {
        final r = map.regions[id]!, to = Rect.fromPoints(cam.toScreen(r.min), cam.toScreen(r.max));
        if (!to.overlaps(area)) continue;
        canvas.drawImageRect(
          im,
          Rect.fromLTWH(0, 0, im.width.toDouble(), im.height.toDouble()),
          to,
          Paint()..filterQuality = FilterQuality.medium,
        );
      }
    }
    if (k == 0) return;
    if (k < 1) canvas.saveLayer(area, Paint()..color = Color.fromRGBO(0, 0, 0, k));
    _sea(canvas, area);
    final close = [
      for (final r in map.regions.values)
        if (r.max.x > v.left && r.min.x < v.right && r.max.y > v.top && r.min.y < v.bottom)
          (r, img.art(r.image), Rect.fromPoints(cam.toScreen(r.min), cam.toScreen(r.max))),
    ];
    // La ciudad detallada sustituye a la costa de la carta, fundiéndose en los bordes.
    final swap = close.any((c) => c.$2 != null);
    if (swap) canvas.saveLayer(area, Paint());
    if (img.coast case final coast?) inWorld(z * u, () => coast.paint(canvas, sheet, fine: true));
    for (final (_, art, box) in close) {
      if (art == null) continue;
      final soft = box.width * 0.05;
      canvas.drawRect(
        box.deflate(soft),
        Paint()
          ..blendMode = BlendMode.dstOut
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, soft / 2),
      );
    }
    if (swap) canvas.restore();
    for (final (r, art, box) in close) {
      if (art == null) {
        img.loadArt(r.image);
        continue;
      }
      // El dibujo de la ciudad mide 4096 de ancho.
      final per = (r.max.x - r.min.x) / 4096, part = box.intersect(area);
      canvas.saveLayer(part, Paint());
      inWorld(
        z * per,
        () => art.paint(
          canvas,
          Rect.fromLTRB((v.left - r.min.x) / per, (v.top - r.min.y) / per, (v.right - r.min.x) / per, (v.bottom - r.min.y) / per),
        ),
        r.min,
      );
      const fade = [Color(0x00000000), Color(0xFF000000), Color(0xFF000000), Color(0x00000000)];
      final m = 0.1 * box.width / box.height;
      for (final (to, at) in [(box.topRight, 0.1), (box.bottomLeft, m)]) {
        canvas.drawRect(
          part.inflate(2),
          Paint()
            ..blendMode = BlendMode.dstIn
            ..shader = ui.Gradient.linear(box.topLeft, to, fade, [0, at, 1 - at, 1]),
        );
      }
      canvas.restore();
    }
    if (k < 1) canvas.restore();
  }

  void _sea(Canvas canvas, Rect area) {
    final t = world.time + world.lag;
    void layer(String path, double tile, double dx, double dy, double alpha) {
      final im = img[path], k = tile / im.width * cam.zoom, side = tile * cam.zoom, o = cam.toScreen(V2(dx, dy));
      final m = Matrix4.identity()
        ..translateByDouble(o.dx % side, o.dy % side, 0, 1)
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
    final close = smooth(0.7, 1.5, cam.zoom);
    if (close > 0) {
      layer('assets/world/sea.webp', 120, t * 1.6, t * 0.8, close);
      layer('assets/world/glint.webp', 86, -t * 2, t * 1.7, close * 0.16);
    }
    _wakes(canvas);
  }

  static Paint _stroke(Color c, double w) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w;

  /// Estelas: nacen en la popa, siguen la curva del rumbo, se abren y se deshacen.
  void _wakes(Canvas canvas) {
    final foam = img['assets/world/wake.webp'], z = cam.zoom;
    fx.wakes.forEach((s, w) {
      if (w.points.isEmpty || (s.alive && !_visible(s))) return;
      // De lejos el barco se dibuja mayor de lo que es, y su estela también.
      final big = shownLength(s, z) / (s.cls.length * z), beam = s.cls.beam * big;
      final at = world.shipNow(s), ahead = V2.polar(s.heading, s.cls.length * big);
      final power = s.alive ? smooth(0, 0.7, s.speed / 14) : 0.0;
      Knot knot(V2 p, double half, double a) => (cam.toScreen(p), half * z, a);
      ribbon(
        canvas,
        [
          for (final (i, (p, born, force)) in w.points.indexed)
            if (p.dist(at) > s.cls.length * 0.45 * big)
              knot(
                p,
                beam * (0.55 + (fx.now - born) * 0.07 * force),
                math.min(1, i / 8) * force * 0.8 * math.pow(math.max(0, 1 - (fx.now - born) / Fx.wakeLife), 1.6),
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
        repeat: 80 / (beam * z),
      );
    });
  }

  // --------------------------------------------------------- órdenes y alcances

  void _dashed(Canvas c, Offset center, double r, Color color, {double w = 1.1}) {
    if (r < 6 || !(Offset.zero & cam.screen).inflate(r).contains(center)) return;
    final n = (r / 5).clamp(16, 120).toInt(), p = Path();
    for (var i = 0; i < n; i++) {
      p.addArc(Rect.fromCircle(center: center, radius: r), i * 2 * math.pi / n, math.pi / n);
    }
    c.drawPath(p, _stroke(color, w));
  }

  /// Lo que alcanza Vorn desde tierra, lo que veis vosotros, y los alcances de lo que se está mirando.
  void _watch(Canvas canvas) {
    for (final s in world.sites) {
      if (!s.alive || s.side != Side.vorn) continue;
      final o = cam.toScreen(s.pos);
      if (s.kind == SiteKind.radar) _dashed(canvas, o, Site.radarRange * cam.zoom, C.vorn.withValues(alpha: 0.45));
      if (s.kind == SiteKind.battery && (desk.shown is Base && (desk.shown! as Base).def.id == s.base || desk.shown == s)) {
        _dashed(canvas, o, Site.range * cam.zoom, C.alert.withValues(alpha: 0.7), w: 1.4);
      }
    }
    if (desk.hand case final q? when q.alive && !q.docked) {
      final lead = q.lead!, o = cam.toScreen(world.shipNow(lead));
      final sees = q.ships.map((s) => math.max(Combat.eyes, s.radarRange)).reduce(math.max) * cam.zoom;
      canvas.drawCircle(o, sees, Paint()..color = C.foam.withValues(alpha: 0.035));
      canvas.drawCircle(o, sees, _stroke(C.foam.withValues(alpha: 0.22), 1));
    }
    if (desk.shown case final Ship s when s.alive && (s.side == Side.auria || world.sees(Side.auria, s))) {
      final o = cam.toScreen(world.shipNow(s));
      if (s.cls.asmRange > 0) {
        _dashed(canvas, o, s.cls.asmRange * cam.zoom, (s.side == Side.auria ? C.yellow : C.alert).withValues(alpha: 0.6));
      }
    }
  }

  void _line(Canvas c, V2 from, Iterable<V2> pts, Color color, double width) {
    if (pts.isEmpty) return;
    final a = cam.toScreen(from), path = Path()..moveTo(a.dx, a.dy);
    for (final p in pts) {
      final o = cam.toScreen(p);
      path.lineTo(o.dx, o.dy);
    }
    c.drawPath(path, _stroke(color, width)..strokeJoin = StrokeJoin.round);
  }

  void _courses(Canvas canvas) {
    for (final q in world.squads) {
      final lead = q.lead;
      if (q.side != Side.auria || lead == null || lead.berth != null || lead.route.isEmpty) continue;
      final on = q == desk.hand, c = (q.merchant ? C.gold : C.foam).withValues(alpha: on ? 0.7 : 0.35);
      _line(canvas, world.shipNow(lead), lead.route, c, on ? 1.6 : 1.1);
      canvas.drawCircle(cam.toScreen(lead.route.last), on ? 3.5 : 2.5, Paint()..color = c);
    }
    // Contra quién va el grupo.
    if (desk.hand?.prey case final p? when desk.hand!.duty == Duty.attack) {
      if (world.whereabouts(Side.auria, p) case (final at, _)) {
        final o = cam.toScreen(at);
        canvas.drawCircle(o, 24, _stroke(C.alert.withValues(alpha: 0.8), 1.5));
      }
    }
  }

  // ------------------------------------------------------------------ unidades

  Color _ink(Side s) => switch (s) {
    Side.auria => C.ally,
    Side.vorn => C.alert,
    Side.civil => const Color(0xFFB9B7A8),
  };

  /// El barco se separa del agua como en una foto aérea: al sol, con su sombra, su espuma y su estela.
  void _ship(Canvas canvas, Ship s) {
    final o = cam.toScreen(world.shipNow(s)), len = shownLength(s, cam.zoom), k = len / s.cls.length;
    if (!(Offset.zero & cam.screen).inflate(len).contains(o)) return;
    final near = _detail(s.cls.length * cam.zoom, iconLength(s));
    if (near > 0) {
      img
          .sprite(s.cls.topImage)
          .draw(
            canvas,
            o,
            s.heading,
            Size(s.cls.imageLength * k, s.cls.imageBeam * k),
            shadow: sun * (s.cls.beam * k * 0.3),
            foam: smooth(0, 0.8, s.speed / 14),
            alpha: near,
          );
    }
    final icon = (1 - near) * (1 - _far);
    if (icon > 0) {
      Glyphs.draw(
        canvas,
        s.cls.jets > 0 ? Glyphs.carrier : Glyphs.ship,
        o,
        s.heading,
        len * (s.warship ? 1 : 0.8),
        _ink(s.side),
        alpha: icon,
      );
    }
    if (s.decoyT > 0) _dashed(canvas, o, 60 * cam.zoom + 14, C.foam.withValues(alpha: 0.35));
  }

  void _wrecks(Canvas canvas) {
    for (final (s, since) in world.wrecks) {
      final t = world.time - since, k = 1 - t / Fx.sinkTime;
      if (k <= 0) continue;
      final len = shownLength(s, cam.zoom) / s.cls.length * (0.86 + 0.14 * k);
      img
          .sprite(s.cls.topImage)
          .draw(
            canvas,
            cam.toScreen(s.pos),
            s.heading + (1 - k) * 0.25,
            Size(s.cls.imageLength * len, s.cls.imageBeam * len),
            alpha: k * (1 - _far),
            foam: k,
            tint: ColorFilter.mode(C.sea.withValues(alpha: 0.75 * (1 - k)), BlendMode.srcATop),
          );
    }
  }

  static const airIcon = 19.0;

  void _flights(Canvas canvas) {
    final icon = 1 - _far;
    for (final f in world.flights) {
      if (f.side == Side.vorn && !world.ships.any((s) => s.side == Side.auria && s.pos.dist(f.pos) < 9000)) continue;
      final o = cam.toScreen(world.flightNow(f));
      final im = img.sprite(f.isHeli ? 'assets/ships/heli_top.webp' : 'assets/ships/jet_top.webp');
      // Vuelan alto: se ven algo mayores que en cubierta, y su sombra cae lejos.
      final real = 18 * cam.zoom * 2, w = math.max(real, airIcon), near = _detail(real, airIcon);
      if (near > 0) {
        for (var i = 0; i < f.count; i++) {
          final off = V2.polar(f.heading + math.pi * 0.72, i * w * 1.05);
          im.draw(canvas, o + Offset(off.x, off.y), f.heading, Size(w, w * 14 / 18), shadow: sun * (w * 0.95), alpha: near);
        }
      }
      Glyphs.draw(canvas, f.isHeli ? Glyphs.heli : Glyphs.jet, o, f.heading, w * (0.65 + 0.35 * icon), _ink(f.side), alpha: 1 - near);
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
    canvas.rotate(desk.now * 19);
    for (var b = 0; b < 4; b++) {
      canvas.rotate(math.pi / 2);
      canvas.drawArc(
        Rect.fromCircle(center: Offset.zero, radius: r * 0.96),
        0,
        0.22,
        true,
        Paint()..color = pale.withValues(alpha: 0.16 * alpha),
      );
    }
    canvas.restore();
  }

  void _missiles(Canvas canvas) {
    final near = smooth(1.2, 2.4, cam.zoom), z = cam.zoom;
    // Humo: una cinta continua que se ensancha y se deshace.
    fx.trails.forEach((m, t) {
      final live = switch (m) {
        final Missile m when m.alive => world.missileNow(m),
        final Interceptor i when i.alive => i.pos,
        _ => null,
      };
      Knot knot(V2 p, double age, double force) {
        final k = (1 - age / Fx.trailLife).clamp(0.0, 1.0);
        return (cam.toScreen(p), math.max((2.2 + age * 3) * z, 1.0) * (0.6 + 0.4 * force), 0.62 * k * k * force);
      }

      ribbon(
        canvas,
        [for (final (p, born, force) in t.points) knot(p, fx.now - born, force), if (live != null) knot(live, 0, t.points.last.$3)],
        const Color(0xFFE3E8EA),
        texture: img.puff,
        repeat: 0,
      );
    });
    for (final m in world.missiles) {
      if (m.side == Side.vorn && !m.known) continue;
      final o = cam.toScreen(world.missileNow(m)), d = Offset(math.cos(m.heading), math.sin(m.heading)), n = Offset(-d.dy, d.dx);
      final l = math.max(9 * z, 10.0), w = l * 0.075, c = _ink(m.side);
      if (near > 0) {
        canvas.drawPath(
          Path()
            ..addPolygon([o - d * l * 0.46 + n * w, o - d * l * (0.95 + 0.12 * math.sin(desk.now * 60)), o - d * l * 0.46 - n * w], true),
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
        _stroke(Color.lerp(c, const Color(0xFFE6EAEC), near)!, math.max(2.0, w * 2))..strokeCap = StrokeCap.round,
      );
      if (near == 0) canvas.drawCircle(o - d * l * 0.6, 1.6, Paint()..color = const Color(0xFFFFE0A0));
    }
    for (final i in world.interceptors) {
      canvas.drawCircle(cam.toScreen(i.pos), math.max(1.5, z), Paint()..color = C.foam);
    }
  }

  void _shells(Canvas canvas) {
    for (final s in world.shells) {
      final o = cam.toScreen(s.pos), d = s.aim - s.pos, l = math.max(d.length, 1);
      canvas.drawLine(o, o - Offset(d.x / l, d.y / l) * 8, _stroke(const Color(0xFFFFD48A), 1.6));
    }
  }

  void _particles(Canvas canvas, List<Particle> list, BlendMode mode, double alpha) {
    if (list.isEmpty) return;
    final tf = <RSTransform>[], rects = <Rect>[], colors = <Color>[];
    const src = Rect.fromLTWH(0, 0, 64, 64);
    final minR = 1.6 / cam.zoom, view = (Offset.zero & cam.screen).inflate(60);
    for (final p in list) {
      final o = cam.toScreen(V2(p.x, p.y));
      if (!view.contains(o)) continue;
      final k = 1 - p.life / p.max, r = math.max(p.r0 + (p.r1 - p.r0) * k, minR) * cam.zoom;
      tf.add(RSTransform(r / 32, 0, o.dx - r, o.dy - r));
      rects.add(src);
      colors.add(p.color.withValues(alpha: alpha * (1 - k) * (k < 0.08 ? k / 0.08 : 1)));
    }
    if (tf.isEmpty) return;
    canvas.drawAtlas(img.puff, tf, rects, colors, BlendMode.modulate, null, Paint()..blendMode = mode);
  }

  // ------------------------------------------------------------------- rótulos

  static final _text = <(String, Color, double, bool), TextPainter>{};

  /// Rótulo cacheado, con un halo suave para leerse sobre agua y costa.
  static TextPainter label(String s, Color c, {double size = 14, bool chart = false}) {
    if (_text.length > 500) _text.clear();
    return _text.putIfAbsent((s, c, size, chart), () {
      final halo = c == C.navy ? C.land : const Color(0xFF080B22);
      return TextPainter(
        text: TextSpan(
          text: s,
          style:
              (chart
                      ? T.map.copyWith(letterSpacing: size > 14 ? 1.4 : 0.4, fontWeight: size > 14 ? FontWeight.w700 : FontWeight.w600)
                      : T.strong)
                  .copyWith(
                    color: c,
                    fontSize: size,
                    shadows: [
                      Shadow(color: halo.withValues(alpha: 0.87), blurRadius: 4),
                      Shadow(color: halo.withValues(alpha: 0.87), blurRadius: 2),
                    ],
                  ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
    });
  }

  /// Nombre, y barra de vida, de algo que ocupa [r] píxeles alrededor de [o]. Se omite si no cabe.
  void _name(
    Canvas canvas,
    String s,
    Offset o,
    double r,
    Color c, {
    double? health,
    bool must = false,
    double size = 14,
    bool chart = false,
  }) {
    final p = label(s, c, size: size, chart: chart), box = Size(math.max(p.width, 34), p.height + (health == null ? 0 : 6));
    final at = _space.place(box, must: must, [
      o + Offset(-box.width / 2, r + 4),
      o + Offset(-box.width / 2, -r - 4 - box.height),
      o + Offset(r + 6, -box.height / 2),
      o + Offset(-r - 6 - box.width, -box.height / 2),
    ]);
    if (at == null) return;
    p.paint(canvas, at + Offset((box.width - p.width) / 2, 0));
    if (health == null) return;
    final b = Rect.fromLTWH(at.dx + box.width / 2 - 17, at.dy + p.height + 1.5, 34, 3);
    canvas.drawRect(b, Paint()..color = const Color(0xAA080B22));
    canvas.drawRect(Rect.fromLTWH(b.left, b.top, b.width * health, 3), Paint()..color = healthColor(health));
  }

  void _sites(Canvas canvas) {
    if (cam.zoom < 0.03) return;
    for (final s in world.sites) {
      final o = cam.toScreen(s.pos);
      if (!(Offset.zero & cam.screen).inflate(60).contains(o)) continue;
      if (!s.alive) {
        canvas.drawCircle(o, math.max(s.radius * 0.8 * cam.zoom, 5), Paint()..color = const Color(0x66110D0B));
        continue;
      }
      if (s.kind == SiteKind.port) continue;
      final c = _ink(s.side), r = math.max(s.radius * cam.zoom, 9.0), on = desk.shown == s;
      // Cuatro esquinas: señalan sin tapar.
      for (final (x, y) in const [(-1.0, -1.0), (1.0, -1.0), (1.0, 1.0), (-1.0, 1.0)]) {
        canvas.drawPath(
          Path()..addPolygon([o + Offset(x * r, y * r * 0.45), o + Offset(x * r, y * r), o + Offset(x * r * 0.45, y * r)], false),
          _stroke(c.withValues(alpha: on ? 1 : 0.8), on ? 2.4 : 1.6),
        );
      }
      _space.block(Rect.fromCircle(center: o, radius: r));
      _name(canvas, s.kind.label, o, r, c, health: s.health < 1 ? s.health : null, must: on);
    }
  }

  static const badge = 14.0;

  /// Insignia de cada grupo cuando sus barcos ya no se distinguen, y los contactos que no se ven bien.
  void _groups(Canvas canvas) {
    final far = _far;
    for (final q in world.squads) {
      final lead = q.lead;
      if (lead == null || q.docked) continue;
      if (q.side == Side.vorn) {
        final seen = world.whereabouts(Side.auria, q);
        if (seen == null) continue;
        final (at, t) = seen;
        if (!t.firm) {
          _doubt(canvas, q, at, t);
          continue;
        }
      }
      if (far == 0) continue;
      final p = cam.toScreen(world.shipNow(lead)),
          c = q.merchant && q.side == Side.auria
              ? C.gold
              : switch (q.side) {
                  Side.auria => C.auria,
                  Side.vorn => C.vorn,
                  Side.civil => C.navyDeep,
                };
      if (q.side == Side.civil) {
        Glyphs.draw(canvas, Glyphs.ship, p, lead.heading, 13, const Color(0xFFB9B7A8), alpha: far);
        continue;
      }
      final r = q.merchant ? badge - 3 : badge;
      canvas.drawCircle(p + const Offset(0, 1.5), r + 1.5, Paint()..color = C.navyDeep.withValues(alpha: 0.75 * far));
      canvas.drawCircle(p, r, Paint()..color = c.withValues(alpha: far));
      if (q == desk.hand || q == desk.shown) canvas.drawCircle(p, r + 5, _stroke(C.foam.withValues(alpha: 0.75 * far), 1.4));
      if (world.time < q.hotUntil && q.side == Side.auria) {
        final k = (desk.now * 0.8) % 1;
        canvas.drawCircle(p, r + 4 + 16 * k, _stroke(C.alert.withValues(alpha: 0.8 * (1 - k) * far), 1.6));
      }
      Glyphs.draw(canvas, lead.cls.jets > 0 ? Glyphs.carrier : Glyphs.ship, p, lead.heading, r * 1.45, C.land, alpha: far);
      _space.block(Rect.fromCircle(center: p, radius: r));
      if (far > 0.5) {
        _name(canvas, q.name, p, r, q.side == Side.vorn ? const Color(0xFFE9B3A8) : C.foam, chart: true, must: q == desk.hand);
      }
    }
  }

  /// Un contacto dudoso: un círculo que crece con el tiempo que hace que no se sabe de él.
  void _doubt(Canvas canvas, Squad q, V2 at, Track t) {
    final o = cam.toScreen(at), fade = (1 - t.age / Track.memory).clamp(0.3, 1.0), r = math.max((1100 + t.age * 7) * cam.zoom, 13.0);
    if (!(Offset.zero & cam.screen).inflate(r).contains(o)) return;
    canvas.drawCircle(o, r, Paint()..color = C.vorn.withValues(alpha: 0.14 * fade));
    _dashed(canvas, o, r, C.alert.withValues(alpha: 0.75 * fade), w: 1.4);
    final p = label('?', C.alert, size: 18);
    p.paint(canvas, o - Offset(p.width / 2, p.height / 2));
    _space.block(Rect.fromCircle(center: o, radius: 10));
    if (t.identified) _name(canvas, q.name, o, 12, const Color(0xFFE9B3A8), chart: true);
  }

  void _names(Canvas canvas) {
    if (_far > 0.5) return;
    final seen = [
      for (final s in world.ships)
        if (_visible(s)) s,
    ];
    final screen = (Offset.zero & cam.screen).inflate(30);
    final spots = {for (final s in seen) s: cam.toScreen(world.shipNow(s))}..removeWhere((_, o) => !screen.contains(o));
    double reach(Ship s) => math.max(shownLength(s, cam.zoom) * 0.5 * math.sin(s.heading).abs(), shownLength(s, cam.zoom) * 0.14) + 4;
    for (final s in spots.keys) {
      final w = math.max(shownLength(s, cam.zoom) * 0.5 * math.cos(s.heading).abs(), 6.0);
      _space.block(Rect.fromCenter(center: spots[s]!, width: w * 1.6, height: reach(s) * 1.6));
    }
    // Primero lo elegido y los de guerra: si falta sitio, sobra lo demás.
    int rank(Ship s) => desk.shown == s ? 0 : (s.squad == desk.hand ? 1 : (s.warship ? 2 : 3));
    final order = spots.keys.toList()..sort((a, b) => rank(a) - rank(b));
    for (final s in order) {
      final own = s.side == Side.auria;
      _name(
        canvas,
        s.name,
        spots[s]!,
        reach(s),
        desk.shown == s ? Colors.white : (s.side == Side.vorn ? const Color(0xFFE9A496) : (own ? C.foam : const Color(0xFFC9C7BA))),
        health: s.warship || s.health < 1 ? s.health : null,
        must: desk.shown == s,
      );
    }
  }

  void _places(Canvas canvas, Rect screen) {
    final names = {for (final b in world.bases.values) b.def.name: b}, z = cam.zoom * map.unit;
    // Las bases primero: si falta sitio, sobran los demás nombres.
    final list = [...map.places]..sort((a, b) => (names[b.name] == null ? 0 : 1) - (names[a.name] == null ? 0 : 1));
    for (final p in list) {
      final b = names[p.name];
      if (p.rank == 2 && z < 0.5) continue;
      final q = cam.toScreen(b == null ? p.at : map.regions[b.def.id]!.port!);
      if (!screen.inflate(120).contains(q)) continue;
      var gap = 8.0;
      if (b != null) {
        final col = ownerColor(b.owner), on = desk.shown == b, r = 7.5 + 2 * smooth(0.3, 0.6, z);
        canvas.drawCircle(q, r, Paint()..color = C.navyDeep);
        canvas.drawCircle(q, r, _stroke(col, on ? 3.6 : 2.2));
        canvas.drawCircle(q, r * 0.45, Paint()..color = col);
        if (on) canvas.drawCircle(q, r + 6, _stroke(C.gold, 1.6));
        _space.block(Rect.fromCircle(center: q, radius: r));
        gap = r + 5;
      } else if (p.kind == PlaceKind.city) {
        canvas.drawCircle(q, 4, Paint()..color = C.land);
        canvas.drawCircle(q, 2.6, Paint()..color = C.navy);
      } else if (p.side != 'c') {
        gap = 6 + 26 * z;
      }
      final here = b == null ? 0 : world.mine.where((m) => m.docked && m.ships.first.berth == b.def.id).length;
      final text = here == 0 ? p.name : '${p.name} ⚓', size = b == null ? 14.0 : 15.0;
      final gold = label(text, C.gold, size: size, chart: true), s = gold.size;
      final sides = {
        'n': Offset(-s.width / 2, -s.height - gap),
        's': Offset(-s.width / 2, gap),
        'e': Offset(gap, -s.height / 2),
        'w': Offset(-s.width - gap, -s.height / 2),
        'c': Offset(-s.width / 2, -s.height / 2),
      };
      final o = _space.place(s, [
        q + sides[p.side]!,
        if (b != null) ...sides.values.take(4).map((s) => q + s),
      ], must: desk.shown == b && b != null);
      if (o == null) continue;
      final paper = _near < 0.5 && map.sea.isLand(cam.toWorld(o + Offset(s.width / 2, s.height / 2)));
      (paper ? label(text, C.navy, size: size, chart: true) : gold).paint(canvas, o);
    }
  }

  /// Marca de cada encargo que tiene un sitio.
  void _quests(Canvas canvas, Rect screen) {
    for (final q in world.board.quests) {
      final at = switch (q.kind) {
        QuestKind.free => null,
        QuestKind.escort => null,
        QuestKind.hunt || QuestKind.capture => world.whereabouts(Side.auria, q.squad!) == null ? world.board.rumour(q.squad!) : null,
        _ => q.at,
      };
      if (at == null) continue;
      final o = cam.toScreen(at);
      if (!screen.inflate(20).contains(o)) continue;
      const r = 7.0;
      final d = Path()
        ..addPolygon([o + const Offset(0, -r), o + const Offset(r, 0), o + const Offset(0, r), o + const Offset(-r, 0)], true);
      canvas.drawPath(d.shift(const Offset(0, 1.5)), Paint()..color = C.navyDeep);
      canvas.drawPath(d, Paint()..color = C.gold);
      _space.block(Rect.fromCircle(center: o, radius: r));
      _name(canvas, q.title, o, r, C.gold, chart: true);
    }
  }

  /// Nombres de los mares: crecen con el mapa, pero nunca tapan lo demás.
  void _seas(Canvas canvas, Rect screen) {
    final fade = 1 - _near;
    if (fade == 0) return;
    for (final s in map.seas) {
      final size = (s.height * cam.zoom).clamp(17.0, 46.0).roundToDouble();
      final rows = [for (final r in s.rows) label(r, C.gold.withValues(alpha: 0.7), size: size, chart: true)];
      final h = rows.first.height,
          w = rows.map((r) => r.width).reduce(math.max),
          o = cam.toScreen(s.at) - Offset(w / 2, h * rows.length / 2);
      if (!(o & Size(w, h * rows.length)).overlaps(screen) || _space.place(Size(w, h * rows.length), [o]) == null) continue;
      for (final (i, r) in rows.indexed) {
        r.paint(canvas, o + Offset((w - r.width) / 2, h * i));
      }
    }
  }

  static const _edgeReach = 20000.0;

  /// Flechas hacia tus grupos, y hacia los contactos cercanos al que mandas, cuando no caben en pantalla.
  /// Tocarlas lleva la cámara hasta allí.
  static List<(Squad, V2, Offset, double)> edgeMarks(World w, MapCamera cam, EdgeInsets hud, Squad? hand) {
    final screen = Offset.zero & cam.screen, box = (hud + const EdgeInsets.all(22)).deflateRect(screen);
    if (box.width < 60 || box.height < 60) return const [];
    final out = <(Squad, V2, Offset, double)>[], c = box.center;
    void mark(Squad q, V2 at) {
      final o = cam.toScreen(at);
      if (screen.contains(o)) return;
      final d = o - c, k = math.min(box.width / 2 / math.max(d.dx.abs(), 1e-6), box.height / 2 / math.max(d.dy.abs(), 1e-6)), e = c + d * k;
      if (out.every((m) => (m.$3 - e).distance > 40)) out.add((q, at, e, d.direction));
    }

    for (final q in w.mine) {
      mark(q, q.pos);
    }
    if (hand == null || hand.docked) return out;
    for (final q in w.squads) {
      if (q.side != Side.vorn || !q.alive) continue;
      final at = w.whereabouts(Side.auria, q)?.$1;
      if (at != null && at.dist(hand.pos) < _edgeReach) mark(q, at);
    }
    return out;
  }

  void _edges(Canvas canvas) {
    for (final (q, _, at, angle) in edgeMarks(world, cam, hud(), desk.hand)) {
      final c = q.side == Side.vorn ? C.alert : (world.time < q.hotUntil ? C.yellow : C.ally), s = q.lead!;
      Glyphs.arrow(canvas, at, angle, c);
      Glyphs.draw(canvas, s.cls.jets > 0 ? Glyphs.carrier : Glyphs.ship, at, s.heading, 20, c);
    }
  }

  // ------------------------------------------------------------------- órdenes

  (double, V2, List<V2>)? _plan;

  /// Camino que haría el grupo, y horas de reloj que tardaría. Se recalcula unas pocas veces por segundo.
  (List<V2>, double) _course(Squad q, V2 to) {
    final from = q.pos;
    if (_plan == null || desk.now - _plan!.$1 > 0.12 && _plan!.$2.dist(to) > 1) {
      _plan = (desk.now, to, map.sea.path(from, map.sea.nearestSea(to)));
    }
    var d = 0.0, at = from;
    for (final p in _plan!.$3) {
      d += at.dist(p);
      at = p;
    }
    return (_plan!.$3, d / math.max(q.speed * 0.94, 1) / Scale.hour);
  }

  static String span(double h) => h < 1 ? '${(h * 60).round()} min' : '${h.floor()} h ${((h % 1) * 60).round().toString().padLeft(2, '0')}';

  void _gesture(Canvas canvas) {
    if (desk.ping case (final at, final t) when desk.now - t < 0.7) {
      final k = (desk.now - t) / 0.7;
      canvas.drawCircle(cam.toScreen(at), 8 + 26 * k, _stroke(C.foam.withValues(alpha: 0.7 * (1 - k)), 1.4));
    }
    final d = drag(), q = d == null ? desk.hand : d.from as Squad, to = d == null ? desk.mark : cam.toWorld(d.to);
    if (q == null || to == null || !q.alive) return;
    final (route, h) = _course(q, to);
    final o = cam.toScreen(to);
    _line(canvas, q.pos, route, C.foam.withValues(alpha: 0.9), 1.8);
    canvas.drawCircle(o, 6, _stroke(C.foam, 1.6));
    canvas.drawCircle(o, 2, Paint()..color = C.foam);
    final p = label(route.isEmpty ? 'Sin paso' : span(h), C.foam, size: 17);
    p.paint(canvas, o - Offset(p.width / 2, d == null ? 30 : 62)); // por encima del dedo
  }

  @override
  bool shouldRepaint(WorldPainter old) => true;
}
