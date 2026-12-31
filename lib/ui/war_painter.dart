import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../campaign/bases.dart';
import '../campaign/war.dart';
import '../sim/theater.dart';
import '../sim/v2.dart';
import 'images.dart';
import 'theme.dart';

/// Ventana sobre el mapa: escala y esquina superior izquierda, en píxeles del mapa.
class MapView extends ChangeNotifier {
  MapView(this.size);
  final V2 size;
  Size screen = Size.zero;
  double zoom = 0;
  Offset origin = Offset.zero;

  static const maxZoom = 2.4;
  double get minZoom => math.max(screen.width / size.x, screen.height / size.y);

  Offset toScreen(V2 p) => (Offset(p.x, p.y) - origin) * zoom;
  V2 toMap(Offset p) => V2(p.dx / zoom + origin.dx, p.dy / zoom + origin.dy);

  void set(double z, Offset o) {
    zoom = z.clamp(minZoom, math.max(minZoom, maxZoom));
    origin = Offset(o.dx.clamp(0, math.max(0, size.x - screen.width / zoom)), o.dy.clamp(0, math.max(0, size.y - screen.height / zoom)));
    notifyListeners();
  }

  /// Acerca o aleja dejando fijo el punto [focus] de la pantalla.
  void zoomBy(double k, [Offset? focus]) {
    final f = focus ?? screen.center(Offset.zero);
    final z = (zoom * k).clamp(minZoom, math.max(minZoom, maxZoom)).toDouble();
    set(z, origin + f / zoom - f / z);
  }

  /// Lleva [p] al centro de la parte libre de la pantalla.
  void centerOn(V2 p, {double? zoom, Offset? at}) {
    final z = math.max(zoom ?? this.zoom, minZoom);
    set(z, Offset(p.x, p.y) - (at ?? screen.center(Offset.zero)) / z);
  }
}

Color ownerColor(Owner o) => switch (o) {
  Owner.auria => C.auria,
  Owner.vorn => C.vorn,
  Owner.siege => C.gold,
};

/// Todo lo que se mueve sobre la carta. Tamaño de lectura constante a cualquier zoom.
class WarPainter extends CustomPainter {
  WarPainter(this.war, this.view, this.img, this.cards, this.time, this.selected, {required Listenable repaint}) : super(repaint: repaint);

  final War war;
  final MapView view;
  final GameImages img;

  /// Miniaturas de las ciudades, según se van cargando.
  final Map<String, ui.Image> cards;
  final double Function() time;
  final Object? Function() selected;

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

  @override
  void paint(Canvas c, Size size) {
    final screen = Offset.zero & size, t = time();
    _cities(c, screen);
    _watch(c);
    _courses(c, t);
    for (final v in war.convoys) {
      final ours = v.owner == Owner.auria;
      if (!ours && !v.seen) continue;
      final next = v.route.firstOrNull ?? v.pos;
      final a = (next - v.pos).angle;
      for (var i = 0; i < 3; i++) {
        final p = view.toScreen(v.pos) - Offset(math.cos(a), math.sin(a)) * (i * 21.0);
        _merchant(c, p, a, 0.8, ours ? C.gold : C.vorn);
      }
    }
    _places(c, screen);
    for (final g in war.groups) {
      _group(c, g, t);
    }
    _fleet(c, t);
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
      _dashedCircle(c, view.toScreen(war.dock(b.def.id)), _px(b.def.sees), _stroke(C.vorn.withValues(alpha: 0.7), 1.3));
    }
    final f = view.toScreen(war.pos);
    final r = _px(war.radar ? Rule.radar : Rule.lookout);
    c.drawCircle(f, r, Paint()..color = C.foam.withValues(alpha: 0.05));
    c.drawCircle(f, r, _stroke(C.foam.withValues(alpha: 0.75), 1.4));
    if (war.recon case final p? when war.hours < war.reconUntil) {
      c.drawCircle(view.toScreen(p), _px(Rule.reconSees), _stroke(C.gold, 1.4));
    }
    for (final g in war.groups) {
      if (g.sight case final s? when s.firm && war.hours - s.hour < 0.2) {
        _dashedCircle(
          c,
          view.toScreen(g.pos),
          _px(war.radar ? Rule.groupSees : Rule.groupSeesSilent),
          _stroke(C.vorn.withValues(alpha: 0.55), 1.1),
        );
      }
    }
  }

  void _line(Canvas c, V2 from, List<V2> pts, Color color, double dash, double phase, double width) {
    if (pts.isEmpty) return;
    final path = Path()..moveTo(view.toScreen(from).dx, view.toScreen(from).dy);
    for (final p in pts) {
      final o = view.toScreen(p);
      path.lineTo(o.dx, o.dy);
    }
    final paint = _stroke(color, width)..strokeCap = StrokeCap.round;
    for (final m in path.computeMetrics()) {
      for (var d = -phase % (dash * 2); d < m.length; d += dash * 2) {
        c.drawPath(m.extractPath(math.max(0, d), math.min(m.length, d + dash)), paint);
      }
    }
  }

  void _courses(Canvas c, double t) {
    for (final v in war.convoys) {
      if (v.owner == Owner.auria) _line(c, v.pos, v.route, C.gold, 4, 0, 1.6);
    }
    _line(c, war.pos, war.route, C.foam, 8, -t * 10, 2.4);
    if (war.route.lastOrNull case final p?) {
      c.drawCircle(view.toScreen(p), 6, _stroke(C.foam, 2));
    }
  }

  void _places(Canvas c, Rect screen) {
    final names = {for (final b in war.bases.values) b.def.name: b};
    final sel = selected();
    for (final p in war.map.places) {
      final b = names[p.name];
      if (p.rank == 2 && view.zoom < 0.55) continue;
      final q = view.toScreen(b == null ? p.at : war.map.regions[b.def.id]!.port!);
      if (!screen.inflate(120).contains(q)) continue;
      var gap = 9.0;
      if (b != null) {
        final col = ownerColor(b.owner), on = sel == b;
        c.drawCircle(q, 11, Paint()..color = C.navyDeep);
        c.drawCircle(q, 11, _stroke(col, on ? 4 : 2.4));
        c.drawCircle(q, 5, Paint()..color = col);
        if (on) c.drawCircle(q, 17, _stroke(C.gold, 1.4));
        gap = 17;
      } else if (p.kind == PlaceKind.city) {
        c.drawCircle(q, 5, Paint()..color = C.land);
        c.drawCircle(q, 3.4, Paint()..color = C.navy);
      } else if (p.side != 'c') {
        gap = 8 + 26 * view.zoom;
      }
      Offset place(TextPainter l) => switch (p.side) {
        'n' => q + Offset(-l.width / 2, -l.height - gap),
        's' => q + Offset(-l.width / 2, gap),
        'e' => q + Offset(gap, -l.height / 2),
        'w' => q + Offset(-l.width - gap, -l.height / 2),
        _ => q - Offset(l.width / 2, l.height / 2),
      };
      final gold = label(p.name, C.gold, strong: b != null);
      final o = place(gold);
      final land = war.map.sea.isLand(view.toMap(o + Offset(gold.width / 2, gold.height / 2)));
      (land ? label(p.name, C.navy, strong: b != null) : gold).paint(c, o);
    }
  }

  void _group(Canvas c, Group g, double t) {
    final s = g.sight;
    if (s == null) return;
    final age = war.hours - s.hour, live = s.firm && age < 0.2;
    if (age > 14) return;
    final p = view.toScreen(live ? g.pos : s.at), fade = live ? 1.0 : (1 - age / 14).clamp(0.25, 0.9);
    final col = C.vorn.withValues(alpha: fade);
    if (selected() == g) c.drawCircle(p, 33, _stroke(C.gold, 1.6));
    if (live) {
      final next = g.route.firstOrNull ?? g.pos;
      c.drawCircle(p, 25, Paint()..color = const Color(0xF2F2D9D8));
      c.drawCircle(p, 25, _stroke(col, 2.2));
      _sprite(c, 'raider', p, (next - g.pos).angle, 40, 1);
    } else {
      final r = math.max(16.0, _px(s.firm ? 6 : 11)) + math.sin(t * 3) * 1.5;
      c.drawCircle(p, r, Paint()..color = C.vorn.withValues(alpha: 0.16 * fade));
      _dashedCircle(c, p, r, _stroke(col, 1.8));
      final q = label('?', C.vorn, strong: true);
      q.paint(c, p - Offset(q.width / 2, q.height / 2));
    }
    if (g.known) {
      final l = label(g.name, const Color(0xFFFF9C8F));
      l.paint(c, p + Offset(-l.width / 2, 30));
    }
  }

  void _sprite(Canvas c, String name, Offset at, double angle, double len, double alpha) {
    final i = img['assets/ships/${name}_top.webp'];
    c.save();
    c.translate(at.dx, at.dy);
    c.rotate(angle);
    c.drawImageRect(
      i,
      Rect.fromLTWH(0, 0, i.width.toDouble(), i.height.toDouble()),
      Rect.fromCenter(center: Offset.zero, width: len, height: len * i.height / i.width),
      Paint()
        ..filterQuality = FilterQuality.medium
        ..color = Color.fromRGBO(255, 255, 255, alpha),
    );
    c.restore();
  }

  void _fleet(Canvas c, double t) {
    final p = view.toScreen(war.pos);
    if (war.radar) {
      final k = (t % 2) / 2;
      c.drawCircle(p, 34 + k * 46, _stroke(C.auria.withValues(alpha: 1 - k), 2));
    }
    c.drawCircle(p, 34, Paint()..color = const Color(0xF2D3DDF5));
    c.drawCircle(p, 34, _stroke(C.auria, 3));
    final next = war.route.firstOrNull;
    final a = next == null ? -math.pi / 2 : (next - war.pos).angle;
    for (final (name, dx, dy, len) in const [('carrier', -2.0, 0.0, 48.0), ('destroyer', 8.0, -15.0, 25.0), ('frigate', 6.0, 15.0, 22.0)]) {
      final o = Offset(math.cos(a) * dx - math.sin(a) * dy, math.sin(a) * dx + math.cos(a) * dy);
      _sprite(c, name, p + o, a, len, 1);
    }
    final l = label('Grupo Siete', C.foam, strong: true);
    l.paint(c, p + Offset(-l.width / 2, 39));
  }

  /// Mercante de papel: casco claro y carga del color de su bando.
  void _merchant(Canvas c, Offset p, double a, double k, Color cargo) {
    c.save();
    c.translate(p.dx, p.dy);
    c.rotate(a);
    c.scale(k);
    c.drawPath(_hull, Paint()..color = C.navyDeep);
    c.drawPath(_hull, Paint()..color = C.land);
    c.drawPath(_hull, _stroke(C.navyDeep, 1.4));
    for (var i = 0; i < 4; i++) {
      c.drawRect(Rect.fromLTWH(-5.5 + i * 3.6, -1.8, 2.8, 3.6), Paint()..color = cargo);
    }
    c.restore();
  }

  static final _hull = Path()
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
  MapFlow(this.view) : super(repaint: view);
  final MapView view;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) => BoxConstraints.tight(Size(view.size.x, view.size.y));

  @override
  void paintChildren(FlowPaintingContext context) => context.paintChild(
    0,
    transform: Matrix4.identity()
      ..scaleByDouble(view.zoom, view.zoom, 1, 1)
      ..translateByDouble(-view.origin.dx, -view.origin.dy, 0, 1),
  );

  @override
  bool shouldRepaint(MapFlow old) => old.view != view;
}
