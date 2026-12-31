import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'v2.dart';

/// Tierra y mar en casillas. La usan igual el mapa estratégico y el combate:
/// dónde se navega, qué tapa la costa y cómo rodearla.
class Terrain {
  Terrain(this.cols, this.rows, this.cell, this._land) : _shore = Uint8List(cols * rows) {
    for (var y = 0; y < rows; y++) {
      for (var x = 0; x < cols; x++) {
        if (_land[y * cols + x] == 0) continue;
        for (var j = math.max(0, y - 1); j <= math.min(rows - 1, y + 1); j++) {
          for (var i = math.max(0, x - 1); i <= math.min(cols - 1, x + 1); i++) {
            _shore[j * cols + i] = 1;
          }
        }
      }
    }
    _closePockets();
  }

  /// Las dársenas y lagunas sin salida al mar principal no se navegan.
  void _closePockets() {
    final zone = Int32List(cols * rows);
    var zones = 0, main = 0, size = 0;
    for (var i = 0; i < zone.length; i++) {
      if (_shore[i] == 1 || zone[i] != 0) continue;
      zones++;
      var n = 0;
      final stack = [i];
      zone[i] = zones;
      while (stack.isNotEmpty) {
        final k = stack.removeLast(), x = k % cols, y = k ~/ cols;
        n++;
        for (final (nx, ny) in [(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)]) {
          if (nx < 0 || ny < 0 || nx >= cols || ny >= rows) continue;
          final m = ny * cols + nx;
          if (_shore[m] == 1 || zone[m] != 0) continue;
          zone[m] = zones;
          stack.add(m);
        }
      }
      if (n > size) (main, size) = (zones, n);
    }
    for (var i = 0; i < zone.length; i++) {
      if (zone[i] != main) _shore[i] = 1;
    }
  }

  factory Terrain.fromJson(Map<String, dynamic> j) {
    final bytes = base64Decode(j['bits']);
    final int cols = j['cols'], rows = j['rows'];
    return Terrain(
      cols,
      rows,
      (j['cell'] as num).toDouble(),
      Uint8List.fromList([for (var i = 0; i < cols * rows; i++) (bytes[i >> 3] >> (7 - (i & 7))) & 1]),
    );
  }

  /// Mar abierto, sin tierra.
  factory Terrain.open(V2 size, [double cell = 75]) {
    final c = (size.x / cell).ceil(), r = (size.y / cell).ceil();
    return Terrain(c, r, cell, Uint8List(c * r));
  }

  final int cols, rows;
  final double cell;
  final Uint8List _land;

  /// Tierra más una casilla de resguardo: por aquí no se traza rumbo.
  final Uint8List _shore;

  int _index(V2 p) => (p.y ~/ cell).clamp(0, rows - 1) * cols + (p.x ~/ cell).clamp(0, cols - 1);
  V2 _center(int i) => V2((i % cols + 0.5) * cell, (i ~/ cols + 0.5) * cell);

  bool isLand(V2 p) => _land[_index(p)] == 1;
  bool navigable(V2 p) => _shore[_index(p)] == 0;

  /// ¿Se puede ir en línea recta sin rozar la costa?
  bool clear(V2 a, V2 b) {
    final n = math.max(1, (a.dist(b) / (cell * 0.45)).ceil());
    for (var i = 0; i <= n; i++) {
      if (_shore[_index(a + (b - a) * (i / n))] == 1) return false;
    }
    return true;
  }

  /// Línea de visión: la corta cualquier franja de tierra de dos casillas.
  bool sight(V2 a, V2 b) {
    final n = math.max(1, (a.dist(b) / (cell * 0.5)).ceil());
    var run = 0;
    for (var i = 0; i <= n; i++) {
      run = _land[_index(a + (b - a) * (i / n))] == 1 ? run + 1 : 0;
      if (run >= 4) return false;
    }
    return true;
  }

  /// El punto navegable más próximo a [p].
  V2 nearestSea(V2 p) {
    if (navigable(p)) return p;
    var best = p, bd = double.infinity;
    final cx = (p.x ~/ cell).clamp(0, cols - 1), cy = (p.y ~/ cell).clamp(0, rows - 1);
    for (var r = 1; r < math.max(cols, rows); r++) {
      if (bd < (r - 1) * cell) break;
      for (var y = math.max(0, cy - r); y <= math.min(rows - 1, cy + r); y++) {
        final edge = (y - cy).abs() == r;
        for (var x = cx - r; x <= cx + r; x += edge ? 1 : 2 * r) {
          if (x < 0 || x >= cols || _shore[y * cols + x] == 1) continue;
          final c = _center(y * cols + x), d = c.dist(p);
          if (d < bd) (best, bd) = (c, d);
        }
      }
    }
    return best;
  }

  /// Aparta de la costa un barco que la roza.
  V2 offshore(V2 p, double step) {
    if (navigable(p)) return p;
    var away = V2.zero;
    final cx = p.x ~/ cell, cy = p.y ~/ cell;
    for (var y = math.max(0, cy - 1); y <= math.min(rows - 1, cy + 1); y++) {
      for (var x = math.max(0, cx - 1); x <= math.min(cols - 1, cx + 1); x++) {
        if (_land[y * cols + x] == 1) {
          final d = p - _center(y * cols + x), l = math.max(1.0, d.length);
          away = away + d * (1 / (l * l));
        }
      }
    }
    return away.length == 0 ? p : p + away * (step / away.length);
  }

  /// Ruta por mar de [from] a [to] (A* y después se estira). Vacía si no hay paso.
  List<V2> path(V2 from, V2 to) {
    final a = nearestSea(from), b = nearestSea(to);
    if (navigable(from) && clear(a, b)) return [b];
    final start = _index(a), goal = _index(b);
    final gx = goal % cols, gy = goal ~/ cols;
    final cost = Float64List(cols * rows)..fillRange(0, cols * rows, double.infinity);
    final prev = Int32List(cols * rows)..fillRange(0, cols * rows, -1);
    final open = _Heap();
    double h(int i) {
      final dx = (i % cols - gx).abs(), dy = (i ~/ cols - gy).abs();
      return math.max(dx, dy) + 0.4142 * math.min(dx, dy);
    }

    cost[start] = 0;
    open.push(start, h(start));
    while (open.isNotEmpty) {
      final i = open.pop();
      if (i == goal) break;
      final x = i % cols, y = i ~/ cols;
      for (var j = -1; j <= 1; j++) {
        for (var k = -1; k <= 1; k++) {
          final nx = x + k, ny = y + j;
          if ((j == 0 && k == 0) || nx < 0 || ny < 0 || nx >= cols || ny >= rows) continue;
          final n = ny * cols + nx;
          if (_shore[n] == 1) continue;
          final c = cost[i] + (j != 0 && k != 0 ? 1.4142 : 1);
          if (c < cost[n] - 1e-9) {
            cost[n] = c;
            prev[n] = i;
            open.push(n, c + h(n));
          }
        }
      }
    }
    if (goal != start && prev[goal] == -1) return const [];
    final cells = <V2>[b];
    for (var i = prev[goal]; i != -1 && i != start; i = prev[i]) {
      cells.add(_center(i));
    }
    cells.add(a);
    final pts = cells.reversed.toList(), out = <V2>[if (!navigable(from)) a];
    var i = 0;
    while (i < pts.length - 1) {
      var j = pts.length - 1;
      while (j > i + 1 && !clear(pts[i], pts[j])) {
        j--;
      }
      out.add(pts[j]);
      i = j;
    }
    return out;
  }
}

class _Heap {
  final List<int> _id = [];
  final List<double> _key = [];

  bool get isNotEmpty => _id.isNotEmpty;

  void push(int id, double key) {
    _id.add(id);
    _key.add(key);
    var i = _id.length - 1;
    while (i > 0) {
      final p = (i - 1) >> 1;
      if (_key[p] <= _key[i]) break;
      _swap(i, p);
      i = p;
    }
  }

  int pop() {
    final top = _id.first;
    final id = _id.removeLast(), key = _key.removeLast();
    if (_id.isNotEmpty) {
      _id[0] = id;
      _key[0] = key;
      var i = 0;
      while (true) {
        var m = i;
        for (final c in [2 * i + 1, 2 * i + 2]) {
          if (c < _id.length && _key[c] < _key[m]) m = c;
        }
        if (m == i) break;
        _swap(i, m);
        i = m;
      }
    }
    return top;
  }

  void _swap(int a, int b) {
    final i = _id[a], k = _key[a];
    _id[a] = _id[b];
    _key[a] = _key[b];
    _id[b] = i;
    _key[b] = k;
  }
}
