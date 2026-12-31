import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../campaign/bases.dart';
import '../campaign/war.dart';
import '../sim/specs.dart';
import '../sim/theater.dart';
import '../sim/v2.dart';
import 'glyphs.dart';
import 'images.dart';
import 'map_view.dart';
import 'sprites.dart';
import 'theme.dart';

Color ownerColor(Owner o) => switch (o) {
  Owner.auria => C.auria,
  Owner.vorn => C.vorn,
  Owner.siege => C.gold,
};

/// Todo lo que va sobre la carta. De lejos, iconos; de cerca, los barcos.
class WarPainter extends CustomPainter {
  WarPainter(
    this.war,
    this.view,
    this.img,
    this.cards,
    this.time,
    this.selected, {
    required this.dpr,
    required this.fleet,
    required this.drag,
    required this.ping,
    required this.aimed,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final War war;
  final MapCamera view;
  final GameImages img;

  /// Miniaturas de las ciudades, según se van cargando.
  final Map<String, ui.Image> cards;
  final double Function() time;
  final Object? Function() selected;
  final double Function() dpr;
  final List<ShipClass> Function() fleet;
  final DragOrder? Function() drag;

  /// Última orden: dónde y cuándo.
  final (V2, double)? Function() ping;

  /// Lo que hay bajo un punto de la pantalla: una base, un grupo o nada.
  final Object? Function(Offset) aimed;
  LabelSpace _space = LabelSpace();

  // Memoria del dibujo: proas que giran poco a poco y el rastro de cada grupo.
  final Map<Object, double> _bow = {};
  final Map<Object, List<V2>> _past = {};
  double _last = 0, _dt = 0;
  (double, List<V2>)? _plan;

  /// Rumbo dibujado de [k]: gira poco a poco hacia [want]. Sin rumbo nuevo, se queda como estaba.
  double _heading(Object k, double? want) {
    final a = _bow[k] ?? want ?? -math.pi / 2;
    want ??= a;
    return _bow[k] = a + angleDiff(a, want) * (1 - math.exp(-_dt * 3.2));
  }

  static final _text = <(String, Color, bool), TextPainter>{};

  /// Rótulo cacheado. Con halo del color contrario para leerse sobre costa y puntos.
  static TextPainter label(String s, Color c, {bool strong = false}) => _text.putIfAbsent(
    (s, c, strong),
    () => TextPainter(
      text: TextSpan(
        text: strong ? s.toUpperCase() : s,
        style: T.map.copyWith(
          color: c,
          fontSize: strong ? 15 : 14,
          letterSpacing: strong ? 1.6 : 0.4,
          fontWeight: strong ? FontWeight.w700 : FontWeight.w600,
          shadows: [
            for (final o in const [Offset(1, 1), Offset(-1, -1), Offset(1, -1), Offset(-1, 1)])
              Shadow(color: c == C.navy ? C.land : C.navy, blurRadius: 2, offset: o),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(),
  );

  double _px(double km) => km / war.map.kmPerPixel * view.zoom;

  /// Radio del icono de un grupo de barcos y tamaño de los barcos dibujados.
  static const badge = 15.0;
  static double near(double zoom) => smooth(0.5, 0.8, zoom);
  double get _near => near(view.zoom);
  double get _hull => 66 * view.zoom;

  @override
  void paint(Canvas c, Size size) {
    final screen = Offset.zero & size, t = time();
    _dt = (t - _last).clamp(0.0, 0.1).toDouble();
    _last = t;
    _space = LabelSpace();
    c.clipRect(screen);
    final art = img.art(war.map.image);
    if (art != null && view.zoom * dpr() > 1.3) {
      c.save();
      c.scale(view.zoom);
      final v = view.visible;
      c.translate(-v.left, -v.top);
      art.paint(c, v, fine: view.zoom > 1.1);
      c.restore();
    }
    _water(c, screen, t);
    _cities(c, screen);
    _watch(c);
    _courses(c, t);
    _convoys(c);
    // El sitio de los barcos se reserva antes de repartir los rótulos.
    _space.block(Rect.fromCircle(center: view.toScreen(war.posNow), radius: ui.lerpDouble(badge, _hull * 0.5, _near)!));
    _places(c, screen);
    for (final g in war.groups) {
      _group(c, g, t);
    }
    _fleet(c, t);
    _seas(c, screen);
    _gesture(c, t);
  }

  /// Oleaje de cerca. Solo aclara lo oscuro, así que la tierra queda como estaba.
  void _water(Canvas c, Rect screen, double t) {
    final k = smooth(0.7, 1.4, view.zoom);
    if (k == 0) return;
    final im = img['assets/world/sea.webp'], s = 150 * view.zoom / im.width, o = view.toScreen(V2(t * 1.2, t * 0.6));
    final m = Matrix4.identity()
      ..translateByDouble(o.dx, o.dy, 0, 1)
      ..scaleByDouble(s, s, 1, 1);
    c.drawRect(
      screen,
      Paint()
        ..blendMode = BlendMode.lighten
        ..color = Color.fromRGBO(255, 255, 255, k)
        ..shader = ui.ImageShader(im, TileMode.repeated, TileMode.repeated, m.storage, filterQuality: FilterQuality.medium),
    );
  }

  void _cities(Canvas c, Rect screen) {
    for (final MapEntry(key: id, value: im) in cards.entries) {
      final r = war.map.regions[id]!;
      final to = Rect.fromPoints(view.toScreen(r.min), view.toScreen(r.max));
      if (!to.overlaps(screen)) continue;
      c.drawImageRect(
        im,
        Rect.fromLTWH(0, 0, im.width.toDouble(), im.height.toDouble()),
        to,
        Paint()..filterQuality = FilterQuality.medium,
      );
    }
  }

  static Paint _stroke(Color c, double w) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w;

  void _dashedCircle(Canvas c, Offset o, double r, Paint p) {
    final n = (r * 0.42).clamp(24, 160).round();
    for (var i = 0; i < n; i++) {
      c.drawArc(Rect.fromCircle(center: o, radius: r), i * 2 * math.pi / n, math.pi / n, false, p);
    }
  }

  /// Hasta dónde ven los vigías de Vorn y hasta dónde veis vosotros.
  void _watch(Canvas c) {
    for (final b in war.bases.values) {
      if (b.owner != Owner.vorn) continue;
      _dashedCircle(c, view.toScreen(war.dock(b.def.id)), _px(b.def.sees), _stroke(C.vorn.withValues(alpha: 0.55), 1.1));
    }
    final f = view.toScreen(war.posNow);
    final r = _px(war.radar ? Rule.radar : Rule.lookout);
    c.drawCircle(f, r, Paint()..color = C.foam.withValues(alpha: 0.05));
    c.drawCircle(f, r, _stroke(C.foam.withValues(alpha: 0.35), 1));
    if (war.recon case final p? when war.hours < war.reconUntil) {
      c.drawCircle(view.toScreen(p), _px(Rule.reconSees), _stroke(C.gold, 1.4));
    }
    for (final g in war.groups) {
      if (g.sight case final s? when s.firm && war.hours - s.hour < 0.2) {
        _dashedCircle(
          c,
          view.toScreen(war.groupNow(g)),
          _px(war.radar ? Rule.groupSees : Rule.groupSeesSilent),
          _stroke(C.vorn.withValues(alpha: 0.55), 1.1),
        );
      }
    }
  }

  void _line(Canvas c, V2 from, List<V2> pts, Color color, double width) {
    if (pts.isEmpty) return;
    final a = view.toScreen(from), path = Path()..moveTo(a.dx, a.dy);
    for (final p in pts) {
      final o = view.toScreen(p);
      path.lineTo(o.dx, o.dy);
    }
    c.drawPath(path, _stroke(color, width)..strokeJoin = StrokeJoin.round);
  }

  void _courses(Canvas c, double t) {
    for (final v in war.convoys) {
      if (v.owner == Owner.auria) _line(c, war.convoyNow(v), v.route, C.gold.withValues(alpha: 0.7), 1.2);
    }
    _line(c, war.posNow, war.route, C.foam.withValues(alpha: 0.65), 1.4);
    if (war.route.lastOrNull case final p?) c.drawCircle(view.toScreen(p), 3, Paint()..color = C.foam);
  }

  void _convoys(Canvas c) {
    final k = _near;
    for (final v in war.convoys) {
      final ours = v.owner == Owner.auria;
      if (!ours && !v.seen) continue;
      final next = v.route.firstOrNull ?? v.pos, a = _heading(v, (next - v.pos).angle), o = view.toScreen(war.convoyNow(v));
      final scale = ui.lerpDouble(0.62, 0.9 * view.zoom + 0.2, k)!;
      for (var i = 0; i < (k > 0.3 ? 3 : 1); i++) {
        _merchant(c, o - Offset(math.cos(a), math.sin(a)) * (i * 31.0 * scale), a, scale, ours ? C.gold : C.vorn);
      }
    }
  }

  /// Nombres de los mares: crecen con el mapa, pero nunca tapan lo demás.
  void _seas(Canvas c, Rect screen) {
    for (final s in war.map.seas) {
      final size = (s.height * view.zoom).clamp(17.0, 46.0);
      final p = TextPainter(
        text: TextSpan(
          text: s.rows.join('\n'),
          style: T.map.copyWith(color: C.gold.withValues(alpha: 0.75), fontSize: size, letterSpacing: size * 0.13),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      )..layout();
      final o = view.toScreen(s.at) - Offset(p.width / 2, p.height / 2);
      if ((o & p.size).overlaps(screen) && _space.place(p.size, [o]) != null) p.paint(c, o);
      p.dispose();
    }
  }

  /// Orden que se traza con el dedo y eco de la última.
  void _gesture(Canvas c, double t) {
    if (ping() case (final at, final from) when t - from < 0.7) {
      final k = (t - from) / 0.7;
      c.drawCircle(view.toScreen(at), 8 + 26 * k, _stroke(C.foam.withValues(alpha: 0.7 * (1 - k)), 1.4));
    }
    final d = drag();
    if (d == null) return;
    final a = view.toScreen(war.posNow), len = (d.to - a).distance;
    if (len < 8) return;
    final to = aimed(d.to), foe = to is Group || (to is BaseState && to.owner == Owner.vorn);
    // La derrota real, rodeando la costa, y lo que se tarda.
    if (_plan == null || t - _plan!.$1 > 0.08) _plan = (t, war.map.sea.path(war.pos, view.toWorld(d.to)));
    var h = 0.0, from = war.pos;
    for (final p in _plan!.$2) {
      h += war.km(from, p) / Rule.fleetSpeed;
      from = p;
    }
    _line(c, war.posNow, _plan!.$2, foe ? C.vorn : C.foam, 1.8);
    c.drawCircle(d.to, foe ? 24 : 5, _stroke(foe ? C.vorn : C.foam, 1.6));
    final eta = h < 1 ? '${(h * 60).round()} min' : '${h.toStringAsFixed(1).replaceAll('.', ',')} h';
    final l = label(
      switch (to) {
        Group() => 'Interceptar, $eta',
        BaseState(owner: Owner.vorn) => 'Atacar ${to.def.name}, $eta',
        _ => eta,
      },
      C.foam,
      strong: true,
    );
    l.paint(c, d.to - Offset(l.width / 2, 66)); // por encima del dedo
  }

  void _places(Canvas c, Rect screen) {
    final names = {for (final b in war.bases.values) b.def.name: b};
    final sel = selected(), far = 1 - smooth(0.35, 0.6, view.zoom);
    // Las bases primero: si falta sitio, sobran los demás nombres.
    final list = [...war.map.places]..sort((a, b) => (names[b.name] == null ? 0 : 1) - (names[a.name] == null ? 0 : 1));
    for (final p in list) {
      final b = names[p.name];
      if (p.rank == 2 && view.zoom < 0.55) continue;
      final q = view.toScreen(b == null ? p.at : war.map.regions[b.def.id]!.port!);
      if (!screen.inflate(120).contains(q)) continue;
      var gap = 8.0;
      if (b != null) {
        final col = ownerColor(b.owner), on = sel == b, r = 9.0 - 2 * far;
        c.drawCircle(q, r, Paint()..color = C.navyDeep);
        c.drawCircle(q, r, _stroke(col, on ? 3.6 : 2.2));
        c.drawCircle(q, r * 0.45, Paint()..color = col);
        if (on) c.drawCircle(q, r + 6, _stroke(C.gold, 1.6));
        _space.block(Rect.fromCircle(center: q, radius: r));
        gap = r + 5;
      } else if (p.kind == PlaceKind.city) {
        c.drawCircle(q, 4, Paint()..color = C.land);
        c.drawCircle(q, 2.6, Paint()..color = C.navy);
      } else if (p.side != 'c') {
        gap = 6 + 26 * view.zoom;
      }
      final gold = label(p.name, C.gold, strong: b != null), z = gold.size;
      final sides = {
        'n': Offset(-z.width / 2, -z.height - gap),
        's': Offset(-z.width / 2, gap),
        'e': Offset(gap, -z.height / 2),
        'w': Offset(-z.width - gap, -z.height / 2),
        'c': Offset(-z.width / 2, -z.height / 2),
      };
      final o = _space.place(z, [
        q + sides[p.side]!,
        if (b != null) ...sides.values.take(4).map((s) => q + s),
      ], must: sel == b && b != null);
      if (o == null) continue;
      final land = war.map.sea.isLand(view.toWorld(o + Offset(z.width / 2, z.height / 2)));
      (land ? label(p.name, C.navy, strong: b != null) : gold).paint(c, o);
    }
  }

  /// Dónde se pinta un grupo enemigo. Si está encima de la flota, se aparta para que se vean los dos.
  static Offset? spot(War war, MapCamera view, Group g) {
    final s = g.sight;
    if (s == null || war.hours - s.hour > 14) return null;
    final live = s.firm && war.hours - s.hour < 0.2;
    final p = view.toScreen(live ? war.groupNow(g) : s.at), f = view.toScreen(war.posNow), d = p - f;
    final room = live ? ui.lerpDouble(badge * 2 + 6, 66 * view.zoom * 0.8, near(view.zoom))! : 0.0;
    if (d.distance >= room) return p;
    return f + (d.distance < 1 ? const Offset(0.7, 0.7) : d / d.distance) * room;
  }

  void _group(Canvas c, Group g, double t) {
    final p = spot(war, view, g);
    if (p == null) return;
    final s = g.sight!, age = war.hours - s.hour, live = s.firm && age < 0.2;
    final fade = live ? 1.0 : (1 - age / 14).clamp(0.25, 0.9), col = C.vorn.withValues(alpha: fade);
    var r = badge;
    if (live) {
      final next = g.route.firstOrNull, a = next == null ? null : (next - g.pos).angle;
      _ships(c, g, war.groupNow(g), p, a, C.vorn, [for (final f in g.ships) shipClass(f.classId)]);
      r = ui.lerpDouble(badge, _hull * 0.34, _near)!;
    } else {
      r = math.max(13.0, _px(s.firm ? 6 : 11)) + math.sin(t * 3) * 1.5;
      c.drawCircle(p, r, Paint()..color = C.vorn.withValues(alpha: 0.16 * fade));
      _dashedCircle(c, p, r, _stroke(col, 1.8));
      final q = label('?', C.vorn, strong: true);
      q.paint(c, p - Offset(q.width / 2, q.height / 2));
    }
    if (selected() == g) c.drawCircle(p, r + 7, _stroke(C.foam.withValues(alpha: 0.6), 1.2));
    if (g.known) _tag(c, label(g.name, const Color(0xFFE0A398)), p, r + 5);
  }

  void _tag(Canvas c, TextPainter l, Offset p, double r) {
    final o = _space.place(l.size, [
      p + Offset(-l.width / 2, r),
      p + Offset(-l.width / 2, -r - l.height),
      p + Offset(r, -l.height / 2),
      p + Offset(-r - l.width, -l.height / 2),
    ]);
    if (o != null) l.paint(c, o);
  }

  /// Un grupo de barcos: insignia de lejos, formación con estela de cerca.
  void _ships(Canvas c, Object who, V2 now, Offset p, double? want, Color color, List<ShipClass> ships) {
    final k = _near, a = _heading(who, want), past = _past[who] ??= [];
    if (past.isEmpty || past.last.dist(now) > 2.5) past.add(now);
    // Parados, la estela se deshace.
    if (past.length > 60 || (want == null && past.length > 1)) past.removeAt(0);
    if (k < 1) {
      final dark = Paint()..color = C.navyDeep.withValues(alpha: 1 - k);
      c.drawCircle(p, badge + 1.5, dark);
      c.drawCircle(p, badge - 0.5, Paint()..color = color.withValues(alpha: 1 - k));
      final lead = ships.isNotEmpty && ships.first.jets > 0;
      Glyphs.draw(c, lead ? Glyphs.carrier : Glyphs.ship, p, a, 21, C.land, alpha: 1 - k);
    }
    if (k == 0) return;
    // De mayor a menor: el grande en cabeza y los demás a los lados.
    final list = [...ships]..sort((x, y) => y.length.compareTo(x.length));
    final unit = _hull / 232, d = Offset(math.cos(a), math.sin(a)), n = Offset(-d.dy, d.dx);
    for (final (i, s) in list.take(5).indexed) {
      final len = s.length * math.max(unit, 0.16), side = i.isEven ? 1 : -1, row = (i + 1) ~/ 2;
      final at = i == 0 ? p : p + n * (side * row * _hull * 0.3) - d * (row * _hull * 0.16);
      final w = s.beam * len / s.length, off = at - p, knots = <Knot>[];
      // Estela por donde ha pasado el grupo, no una cola recta.
      var run = 0.0, from = view.toScreen(now);
      for (final q in past.reversed) {
        final o = view.toScreen(q);
        run += (o - from).distance;
        from = o;
        final age = run / (len * 1.9);
        if (age > 1) break;
        if (run > len * 0.4) knots.add((o + off, w * (0.6 + age * 0.9), 0.7 * k * (1 - age) * (1 - age)));
      }
      final moving = knots.isNotEmpty;
      ribbon(
        c,
        [
          ...knots.reversed,
          if (moving) ...[
            (at - d * len * 0.35, w * 0.6, 0.65 * k),
            (at + d * len * 0.38, w * 0.4, 0.4 * k),
            (at + d * len * 0.49, w * 0.1, 0),
          ],
        ],
        C.foam,
        texture: img['assets/world/wake.webp'],
        repeat: 80 / math.max(w, 1),
      );
      final sprite = img.sprite(s.topImage);
      sprite.draw(
        c,
        at,
        a,
        Size(len, len * sprite.hull.height / sprite.hull.width),
        shadow: sun * (w * 0.3),
        foam: moving ? 0.8 : 0.1,
        alpha: k,
      );
    }
  }

  void _fleet(Canvas c, double t) {
    final p = view.toScreen(war.posNow), r = ui.lerpDouble(badge, _hull * 0.42, _near)!;
    if (war.radar) {
      final k = (t % 2) / 2;
      c.drawCircle(p, r + k * 40, _stroke(C.foam.withValues(alpha: 0.3 * (1 - k)), 1));
    }
    final next = war.route.firstOrNull;
    _ships(c, war, war.posNow, p, next == null ? null : (next - war.pos).angle, C.auria, fleet());
    _tag(c, label('Grupo Siete', C.foam, strong: true), p, r + 5);
  }

  /// Mercante de papel: casco claro y carga del color de su bando.
  void _merchant(Canvas c, Offset p, double a, double k, Color cargo) {
    c.save();
    c.translate(p.dx, p.dy);
    c.rotate(a);
    c.scale(k);
    c.drawPath(_boat, Paint()..color = C.navyDeep);
    c.drawPath(_boat, Paint()..color = C.land);
    c.drawPath(_boat, _stroke(C.navyDeep, 1.4));
    for (var i = 0; i < 4; i++) {
      c.drawRect(Rect.fromLTWH(-5.5 + i * 3.6, -1.8, 2.8, 3.6), Paint()..color = cargo);
    }
    c.restore();
  }

  static final _boat = Path()
    ..moveTo(-12.5, -3.2)
    ..lineTo(8, -3.4)
    ..quadraticBezierTo(12, -2.4, 14, 0)
    ..quadraticBezierTo(12, 2.4, 8, 3.4)
    ..lineTo(-12.5, 3.2)
    ..close();

  @override
  bool shouldRepaint(WarPainter old) => true;
}

/// Mueve la carta sin reconstruir ni redibujar la imagen.
class MapFlow extends FlowDelegate {
  MapFlow(this.view, this.size) : super(repaint: view);
  final MapCamera view;
  final V2 size;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) => BoxConstraints.tight(Size(size.x, size.y));

  @override
  void paintChildren(FlowPaintingContext context) => context.paintChild(
    0,
    transform: Matrix4.identity()
      ..scaleByDouble(view.zoom, view.zoom, 1, 1)
      ..translateByDouble(-view.visible.left, -view.visible.top, 0, 1),
  );

  @override
  bool shouldRepaint(MapFlow old) => old.view != view;
}
