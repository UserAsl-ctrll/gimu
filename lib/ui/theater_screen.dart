import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../campaign/theater.dart';
import 'images.dart';
import 'theme.dart';

/// Mapa estratégico: la carta se arrastra y se acerca; encima, rutas, tráfico y flota.
class TheaterScreen extends StatefulWidget {
  const TheaterScreen({super.key, required this.theater, required this.images});
  final Theater theater;
  final GameImages images;

  @override
  State<TheaterScreen> createState() => TheaterScreenState();
}

class TheaterScreenState extends State<TheaterScreen> with SingleTickerProviderStateMixin {
  final _time = ValueNotifier(0.0);
  late final Ticker _ticker = createTicker((t) => _time.value = t.inMicroseconds / 1e6)..start();
  late final _overlay = _Overlay(widget.theater, widget.images, view, _time);

  /// Escala y esquina superior izquierda visible, en píxeles del mapa.
  final view = ValueNotifier((zoom: 0.0, origin: Offset.zero));
  Size _screen = Size.zero;
  double _pinch = 1;

  Size get _map => widget.theater.size;
  double get _minZoom => math.max(_screen.width / _map.width, _screen.height / _map.height);
  static const _maxZoom = 1.4;

  @override
  void dispose() {
    _ticker.dispose();
    _overlay.dispose();
    _time.dispose();
    view.dispose();
    super.dispose();
  }

  void _set(double zoom, Offset origin) {
    final z = clampDouble(zoom, _minZoom, math.max(_minZoom, _maxZoom));
    view.value = (
      zoom: z,
      origin: Offset(
        origin.dx.clamp(0, math.max(0, _map.width - _screen.width / z)),
        origin.dy.clamp(0, math.max(0, _map.height - _screen.height / z)),
      ),
    );
  }

  /// Acerca o aleja dejando fijo el punto [focus] de la pantalla.
  void zoomBy(double factor, [Offset? focus]) {
    final f = focus ?? _screen.center(Offset.zero);
    final v = view.value;
    final z = clampDouble(v.zoom * factor, _minZoom, math.max(_minZoom, _maxZoom));
    _set(z, v.origin + f / v.zoom - f / z);
  }

  void centerOn(Offset p, [double? zoom]) {
    final z = math.max(zoom ?? view.value.zoom, _minZoom);
    _set(z, p - _screen.center(Offset.zero) / z);
  }

  void _layout(Size s) {
    if (s == _screen) return;
    final first = _screen == Size.zero;
    final middle = first ? Offset.zero : view.value.origin + _screen.center(Offset.zero) / view.value.zoom;
    _screen = s;
    first ? centerOn(Offset(_map.width * 0.57, _map.height * 0.45), 0) : centerOn(middle);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: LayoutBuilder(
      builder: (_, box) {
        _layout(box.biggest);
        return Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              child: Listener(
                onPointerSignal: (e) {
                  if (e is PointerScrollEvent) zoomBy(math.exp(-e.scrollDelta.dy / 500), e.localPosition);
                },
                child: GestureDetector(
                  onScaleStart: (_) => _pinch = 1,
                  onScaleUpdate: (d) {
                    final v = view.value;
                    _set(v.zoom, v.origin - d.focalPointDelta / v.zoom);
                    zoomBy(d.scale / _pinch, d.localFocalPoint);
                    _pinch = d.scale;
                  },
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ClipRect(
                        child: Flow(
                          delegate: _MapFlow(view, _map),
                          children: [Image.asset(widget.theater.image, fit: BoxFit.fill, filterQuality: FilterQuality.medium)],
                        ),
                      ),
                      RepaintBoundary(child: CustomPaint(painter: _overlay)),
                    ],
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Spacer(),
                    _MapButton(Icons.add, 'Acercar', () => zoomBy(1.5)),
                    const SizedBox(height: 6),
                    _MapButton(Icons.remove, 'Alejar', () => zoomBy(1 / 1.5)),
                    const SizedBox(height: 6),
                    _MapButton(Icons.my_location, 'Ir a la flota', () => centerOn(widget.theater.fleetAt, 0.75)),
                    const SizedBox(height: 10),
                    Container(
                      color: const Color(0xE6EFE6CF),
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      child: Text('© OpenStreetMap, Overture Maps', style: T.small.copyWith(color: C.ink, fontSize: 11)),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _MapButton extends StatelessWidget {
  const _MapButton(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    excludeSemantics: true,
    onTap: onTap,
    child: Material(
      color: C.ink,
      borderRadius: BorderRadius.circular(3),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(3),
        child: SizedBox.square(dimension: 46, child: Icon(icon, color: C.foam, size: 22)),
      ),
    ),
  );
}

/// Mueve la carta sin reconstruir ni redibujar la imagen.
class _MapFlow extends FlowDelegate {
  _MapFlow(this.view, this.size) : super(repaint: view);
  final ValueNotifier<({double zoom, Offset origin})> view;
  final Size size;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) => BoxConstraints.tight(size);

  @override
  void paintChildren(FlowPaintingContext context) {
    final v = view.value;
    context.paintChild(
      0,
      transform: Matrix4.identity()
        ..scaleByDouble(v.zoom, v.zoom, 1, 1)
        ..translateByDouble(-v.origin.dx, -v.origin.dy, 0, 1),
    );
  }

  @override
  bool shouldRepaint(_MapFlow old) => old.view != view || old.size != size;
}

/// Rutas, mercantes, flota y rótulos: tamaño de lectura constante a cualquier zoom.
class _Overlay extends CustomPainter {
  _Overlay(this.t, this.img, this.view, this.time) : super(repaint: Listenable.merge([view, time])) {
    final r = math.Random(7);
    for (final l in t.lanes) {
      final n = (l.length / 420).round();
      for (var i = 0; i < n; i++) {
        _traffic.add((lane: l, start: (i + r.nextDouble() * 0.6) / n, type: r.nextInt(3), scale: 0.85 + r.nextDouble() * 0.35));
      }
    }
    for (final p in t.places) {
      _labels[p] = TextPainter(
        text: TextSpan(
          text: p.name,
          style: switch (p.kind) {
            PlaceKind.country => T.strong.copyWith(color: const Color(0xFF3A2A1F), fontSize: 20, letterSpacing: 5, shadows: halo),
            PlaceKind.city => T.strong.copyWith(color: C.ink, shadows: halo),
            PlaceKind.island => T.label.copyWith(color: C.ink, shadows: halo),
          },
        ),
        textDirection: TextDirection.ltr,
      )..layout();
    }
  }

  static const _paper = Color(0xCCEFE6CF);
  static const halo = [
    Shadow(color: _paper, blurRadius: 3),
    Shadow(color: _paper, blurRadius: 3, offset: Offset(1, 1)),
    Shadow(color: _paper, blurRadius: 3, offset: Offset(-1, -1)),
  ];

  final Theater t;
  final GameImages img;
  final ValueNotifier<({double zoom, Offset origin})> view;
  final ValueNotifier<double> time;
  final _traffic = <({Lane lane, double start, int type, double scale})>[];
  final _labels = <Place, TextPainter>{};
  late final _group = TextPainter(
    text: TextSpan(
      text: 'Grupo Siete',
      style: T.strong.copyWith(color: C.foam),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  void dispose() {
    for (final l in [..._labels.values, _group]) {
      l.dispose();
    }
  }

  @override
  void paint(Canvas c, Size size) {
    final (:zoom, :origin) = view.value;
    final screen = (Offset.zero & size).inflate(80);
    Offset at(Offset p) => (p - origin) * zoom;

    final dash = Paint()
      ..color = const Color(0xFF2F4F5C)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    for (final l in t.lanes) {
      for (var d = 0.0; d < l.length; d += 13 / zoom) {
        final a = at(l.sample(d).$1);
        if (screen.contains(a)) c.drawLine(a, at(l.sample(math.min(l.length, d + 6 / zoom)).$1), dash);
      }
    }

    final k = (zoom / 0.45).clamp(0.75, 1.9);
    for (final s in _traffic) {
      final d = (s.start * s.lane.length + time.value * 7) % s.lane.length;
      final (p, a) = s.lane.sample(d);
      final q = at(p);
      if (!screen.contains(q)) continue;
      final fade = (math.min(d, s.lane.length - d) / 60).clamp(0.0, 1.0);
      _merchant(c, q, a, k * s.scale, s.type, fade);
    }

    _fleet(c, at(t.fleetAt), k);

    for (final MapEntry(key: p, value: l) in _labels.entries) {
      if (p.rank == 2 && zoom < 0.42) continue;
      final q = at(p.at);
      if (!screen.contains(q)) continue;
      if (p.kind == PlaceKind.city) {
        c.drawCircle(q, 5, Paint()..color = _paper.withValues(alpha: 1));
        c.drawCircle(q, 3.4, Paint()..color = C.red);
      }
      final gap = p.kind == PlaceKind.city ? 8.0 : 8 + 26 * zoom;
      l.paint(c, switch (p.side) {
        'n' => q + Offset(-l.width / 2, -l.height - gap),
        's' => q + Offset(-l.width / 2, gap),
        'e' => q + Offset(gap, -l.height / 2),
        'w' => q + Offset(-l.width - gap, -l.height / 2),
        _ => q - Offset(l.width / 2, l.height / 2),
      });
    }
  }

  /// Petrolero, portacontenedores o granelero visto desde arriba, con estela y sombra.
  void _merchant(Canvas c, Offset p, double a, double k, int type, double fade) {
    Color col(int v) => Color(v).withValues(alpha: fade * (v >>> 24) / 255);
    c.save();
    c.translate(p.dx, p.dy);
    c.save();
    c.translate(2.2 * k, 2.4 * k);
    c.rotate(a);
    c.scale(k);
    c.drawPath(_hull, Paint()..color = col(0x59102028));
    c.restore();
    c.rotate(a);
    c.scale(k);
    c.drawPath(
      Path()
        ..moveTo(-12, -2)
        ..lineTo(-36, -5.5)
        ..lineTo(-36, 5.5)
        ..lineTo(-12, 2)
        ..close(),
      Paint()..shader = ui.Gradient.linear(const Offset(-12, 0), const Offset(-36, 0), [col(0xB3FFFFFF), col(0x00FFFFFF)]),
    );
    c.drawPath(_hull, Paint()..color = col(const [0xFF7A2E26, 0xFF24435A, 0xFF3C4A41][type]));
    final fill = Paint();
    if (type == 1) {
      for (var i = 0; i < 7; i++) {
        for (var j = 0; j < 2; j++) {
          fill.color = col(const [0xFFC9583B, 0xFFD9A441, 0xFF5B8FA8, 0xFFE6E1D3][(i * 3 + j * 5) % 4]);
          c.drawRect(Rect.fromLTWH(-6.0 + i * 2.2, -2.5 + j * 2.6, 1.9, 2.3), fill);
        }
      }
    } else {
      fill.color = col(type == 0 ? 0xFFA9584A : 0xFF9BA38F);
      c.drawRect(const Rect.fromLTRB(-6, -2.2, 9, 2.2), fill);
      fill.color = col(0xFFE0D8C4);
      type == 0
          ? c.drawRect(const Rect.fromLTRB(-6, -0.35, 9, 0.35), fill)
          : [for (var i = 0; i < 4; i++) c.drawRect(Rect.fromLTWH(-5.0 + i * 3.5, -1.4, 2.4, 2.8), fill)];
    }
    c.drawRect(const Rect.fromLTRB(-11, -2.6, -7.6, 2.6), Paint()..color = col(0xFFF1ECDF));
    c.restore();
  }

  static final _hull = Path()
    ..moveTo(-12.5, -2.7)
    ..lineTo(8, -3.1)
    ..quadraticBezierTo(12, -2.2, 14, 0)
    ..quadraticBezierTo(12, 2.2, 8, 3.1)
    ..lineTo(-12.5, 2.7)
    ..close();

  void _fleet(Canvas c, Offset p, double k) {
    final pulse = (time.value % 3) / 3;
    c.drawCircle(p, 40 * k * (1 + pulse * 0.5), Paint()..color = C.red.withValues(alpha: 0.22 * (1 - pulse)));
    c.drawCircle(p, 40 * k, Paint()..color = C.red.withValues(alpha: 0.12));
    c.drawCircle(
      p,
      40 * k,
      Paint()
        ..color = C.red
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    c.save();
    c.translate(p.dx, p.dy);
    c.rotate(t.fleetHeading + math.pi / 2);
    c.scale(k);
    for (final (name, at, len) in const [
      ('carrier', Offset(-3, 0), 46.0),
      ('destroyer', Offset(10, -19), 25.0),
      ('frigate', Offset(6, 19), 22.0),
    ]) {
      final i = img['assets/ships/${name}_top.webp'];
      final r = Rect.fromCenter(center: at, width: len, height: len * i.height / i.width);
      c.drawImageRect(i, Offset.zero & Size(i.width.toDouble(), i.height.toDouble()), r, Paint()..filterQuality = FilterQuality.medium);
    }
    c.restore();
    final tag = Rect.fromCenter(center: p + Offset(0, 40 * k + 16), width: _group.width + 16, height: 24);
    c.drawRect(tag, Paint()..color = C.red);
    _group.paint(c, tag.center - Offset(_group.width / 2, _group.height / 2));
  }

  @override
  bool shouldRepaint(_Overlay old) => old != this;
}
