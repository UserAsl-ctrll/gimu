import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../sim/v2.dart';

/// Cámara del mapa y del combate. Nunca enseña nada fuera de [min]–[max].
class MapCamera extends ChangeNotifier {
  MapCamera(this.min, this.max, {required this.maxZoom}) : center = (min + max) * 0.5;

  final V2 min, max;
  final double maxZoom;
  Size screen = Size.zero;
  V2 center;

  /// Píxeles de pantalla por unidad del mundo.
  double zoom = 0;

  V2? _goal;
  double _goalZoom = 1;
  Offset _fling = Offset.zero;

  /// Lo que la cámara acompaña hasta que se mueva el mapa con el dedo.
  V2? Function()? follow;

  double get minZoom => math.max(screen.width / (max.x - min.x), screen.height / (max.y - min.y));

  Offset toScreen(V2 p) => Offset((p.x - center.x) * zoom + screen.width / 2, (p.y - center.y) * zoom + screen.height / 2);
  V2 toWorld(Offset o) => V2((o.dx - screen.width / 2) / zoom + center.x, (o.dy - screen.height / 2) / zoom + center.y);

  /// Trozo de mundo a la vista.
  Rect get visible {
    final a = toWorld(Offset.zero), b = toWorld(screen.bottomRight(Offset.zero));
    return Rect.fromLTRB(a.x, a.y, b.x, b.y);
  }

  double _fit(double z) => z.clamp(minZoom, math.max(minZoom, maxZoom)).toDouble();

  V2 _inside(V2 c, double z) {
    final w = screen.width / 2 / z, h = screen.height / 2 / z;
    double axis(double v, double lo, double hi) => lo > hi ? (lo + hi) / 2 : v.clamp(lo, hi).toDouble();
    return V2(axis(c.x, min.x + w, max.x - w), axis(c.y, min.y + h, max.y - h));
  }

  void _set(V2 c, double z) {
    zoom = _fit(z);
    center = _inside(c, zoom);
    notifyListeners();
  }

  /// Cambia el hueco disponible (giro de pantalla, ficha abierta) sin perder el centro.
  void resize(Size s) {
    if (s == screen || s.isEmpty) return;
    screen = s;
    if (zoom > 0) {
      zoom = _fit(zoom);
      center = _inside(center, zoom);
    }
  }

  void look(V2 p, {double? zoom}) {
    follow = null;
    stop();
    _set(p, zoom ?? this.zoom);
  }

  /// Viaja con suavidad hasta [p].
  void glide(V2 p, {double? zoom}) {
    follow = null;
    _fling = Offset.zero;
    _goalZoom = _fit(zoom ?? this.zoom);
    _goal = _inside(p, _goalZoom);
  }

  /// Encuadra [points] con aire alrededor, en el hueco que dejan los mandos ([hud]).
  ///
  /// Si no cabe todo, manda [keep]: eso se ve siempre y el resto, hasta donde llegue la pantalla.
  void frame(
    Iterable<V2> points, {
    Iterable<V2>? keep,
    double margin = 0,
    double? closest,
    EdgeInsets hud = EdgeInsets.zero,
    bool jump = false,
  }) {
    if (points.isEmpty) return;
    final free = hud.deflateSize(screen);
    final (a, b) = _box(points);
    final z = math.min(free.width / (b.x - a.x + margin * 2), free.height / (b.y - a.y + margin * 2));
    final k = _fit(math.min(z, closest ?? maxZoom));
    var to = (a + b) * 0.5;
    if (keep != null && keep.isNotEmpty) {
      final (c, d) = _box(keep);
      double axis(double v, double lo, double hi, double half) =>
          hi - half > lo + half ? (lo + hi) / 2 : v.clamp(hi - half, lo + half).toDouble();
      to = V2(axis(to.x, c.x, d.x, free.width / 2 / k - 44 / k), axis(to.y, c.y, d.y, free.height / 2 / k - 44 / k));
    }
    to = to - V2(hud.left - hud.right, hud.top - hud.bottom) * (0.5 / k);
    jump ? look(to, zoom: k) : glide(to, zoom: k);
  }

  static (V2, V2) _box(Iterable<V2> points) {
    var a = points.first, b = a;
    for (final p in points) {
      a = V2(math.min(a.x, p.x), math.min(a.y, p.y));
      b = V2(math.max(b.x, p.x), math.max(b.y, p.y));
    }
    return (a, b);
  }

  void stop() {
    _goal = null;
    _fling = Offset.zero;
  }

  void panBy(Offset d) {
    follow = null;
    _set(center - V2(d.dx, d.dy) * (1 / zoom), zoom);
  }

  /// Acerca o aleja dejando quieto el punto [focus] de la pantalla.
  void zoomAt(double k, [Offset? focus]) {
    stop();
    final f = focus ?? screen.center(Offset.zero), before = toWorld(f), z = _fit(zoom * k);
    _set(before - V2(f.dx - screen.width / 2, f.dy - screen.height / 2) * (1 / z), z);
  }

  void fling(Offset velocity) => _fling = velocity;

  /// Inercia y viajes. Se llama una vez por fotograma.
  void tick(double dt) {
    if (follow?.call() case final p?) _goal = _inside(p, _goalZoom = _fit(_goal == null ? zoom : _goalZoom));
    if (_goal case final g?) {
      final k = 1 - math.exp(-dt * 7);
      _set(center + (g - center) * k, zoom * math.pow(_goalZoom / zoom, k));
      if ((g - center).length * zoom < 0.6 && (_goalZoom / zoom - 1).abs() < 0.004) _goal = null;
    } else if (_fling.distance > 12) {
      panBy(_fling * dt);
      _fling *= math.exp(-dt * 4.2);
    }
  }
}

/// Orden que se da arrastrando: desde lo agarrado hasta el dedo.
class DragOrder {
  DragOrder(this.from, this.to);
  final Object from;
  Offset to;

  /// Ya ha salido del borde: a partir de ahí, volver a él mueve el mapa.
  bool free = false;
}

/// Dedos y ratón sobre el mapa.
///
/// Un dedo mueve el mapa, dos lo acercan, un toque elige. Si el dedo empieza sobre algo que
/// [grab] reconoce, arrastrar no mueve el mapa: traza una orden que termina en [onDrop].
class MapGestures extends StatefulWidget {
  const MapGestures({
    super.key,
    required this.cam,
    required this.onTap,
    required this.onDrop,
    required this.grab,
    this.onHold,
    required this.child,
  });
  final MapCamera cam;
  final void Function(Offset) onTap;
  final Object? Function(Offset) grab;
  final void Function(Object from, Offset to) onDrop;

  /// Dejar el dedo quieto.
  final void Function(Offset)? onHold;
  final Widget child;

  @override
  State<MapGestures> createState() => MapGesturesState();
}

class MapGesturesState extends State<MapGestures> {
  MapCamera get cam => widget.cam;

  /// Lo que se mueve un dedo sin querer al tocar.
  static const _slop = 11.0, _edge = 46.0, _long = 0.5;

  final Map<int, Offset> _at = {};
  VelocityTracker? _speed;
  Offset _down = Offset.zero;
  Object? _held;
  bool _moved = false;
  double _still = 0;

  /// Orden que se está trazando ahora mismo.
  DragOrder? drag;

  void _start(PointerDownEvent e) {
    cam.stop();
    _at[e.pointer] = e.localPosition;
    if (_at.length > 1) {
      _moved = true;
      drag = null;
      _held = null;
      _speed = null;
      return;
    }
    _moved = false;
    _still = 0;
    _down = e.localPosition;
    _held = widget.grab(_down);
    _speed = VelocityTracker.withKind(e.kind)..addPosition(e.timeStamp, e.localPosition);
  }

  void _move(PointerMoveEvent e) {
    final was = _at[e.pointer];
    if (was == null) return;
    if (_at.length == 1) {
      _speed?.addPosition(e.timeStamp, e.localPosition);
      if (!_moved && (e.localPosition - _down).distance < _slop) return;
      if (!_moved && _held != null) {
        drag = DragOrder(_held!, e.localPosition);
        HapticFeedback.selectionClick();
      }
      // El primer paso recupera lo que se tardó en reconocer el gesto: el mapa va pegado al dedo.
      final from = _moved ? was : _down;
      _moved = true;
      drag == null ? cam.panBy(e.localPosition - from) : drag!.to = e.localPosition;
      _at[e.pointer] = e.localPosition;
      return;
    }
    if (_at.keys.take(2).contains(e.pointer)) {
      final other = _at[_at.keys.firstWhere((k) => k != e.pointer)]!;
      final before = (was - other).distance, after = (e.localPosition - other).distance;
      cam.panBy((e.localPosition - was) / 2);
      if (before > 8 && after > 8) cam.zoomAt(after / before, (e.localPosition + other) / 2);
    }
    _at[e.pointer] = e.localPosition;
  }

  void _end(PointerEvent e, {bool cancel = false}) {
    if (_at.remove(e.pointer) == null || _at.isNotEmpty) return;
    final d = drag, held = _held;
    drag = null;
    _held = null;
    if (cancel) return;
    if (d != null) {
      widget.onDrop(held!, e.localPosition);
    } else if (!_moved) {
      widget.onTap(e.localPosition);
    } else {
      final v = _speed?.getVelocity().pixelsPerSecond ?? Offset.zero;
      if (v.distance > 120) cam.fling(v);
    }
    _speed = null;
  }

  /// Una orden que empieza fuera del mapa, en la tarjeta del grupo.
  void carry(Object from, Offset to) => drag = DragOrder(from, to);

  void release({bool cancel = false}) {
    final d = drag;
    drag = null;
    if (d != null && !cancel) widget.onDrop(d.from, d.to);
  }

  /// Con una orden junto al borde, el mapa avanza solo. Se llama una vez por fotograma.
  void tick(double dt) {
    if (_at.length == 1 && !_moved && widget.onHold != null && (_still += dt) > _long) {
      _moved = true;
      _held = null;
      _speed = null;
      widget.onHold!(_down);
    }
    final d = drag, p = d?.to;
    if (p == null) return;
    double push(double v, double size) => v < _edge ? _edge - v : (v > size - _edge ? size - _edge - v : 0);
    final o = Offset(push(p.dx, cam.screen.width), push(p.dy, cam.screen.height));
    if (o == Offset.zero) d!.free = true;
    if (o != Offset.zero && d!.free) cam.panBy(o * (dt * 9));
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: _start,
    onPointerMove: _move,
    onPointerUp: _end,
    onPointerCancel: (e) => _end(e, cancel: true),
    onPointerSignal: (e) {
      if (e is PointerScrollEvent) cam.zoomAt(math.exp(-e.scrollDelta.dy * 0.0016), e.localPosition);
      if (e is PointerScaleEvent) cam.zoomAt(e.scale, e.localPosition);
    },
    child: widget.child,
  );
}

/// 0 por debajo de [a], 1 por encima de [b] y suave en medio.
double smooth(double a, double b, double v) {
  final t = ((v - a) / (b - a)).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}
