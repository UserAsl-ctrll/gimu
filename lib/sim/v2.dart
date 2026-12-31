import 'dart:math' as math;

/// Vector 2D inmutable. x hacia el este, y hacia el sur (como la pantalla).
class V2 {
  const V2(this.x, this.y);
  V2.polar(double angle, double r) : x = math.cos(angle) * r, y = math.sin(angle) * r;

  static const zero = V2(0, 0);

  final double x, y;

  V2 operator +(V2 o) => V2(x + o.x, y + o.y);
  V2 operator -(V2 o) => V2(x - o.x, y - o.y);
  V2 operator *(double k) => V2(x * k, y * k);

  double get length => math.sqrt(x * x + y * y);
  double get angle => math.atan2(y, x);
  double dist(V2 o) => (this - o).length;
  double dot(V2 o) => x * o.x + y * o.y;

  /// Avanza hacia [o] como mucho [d] metros.
  V2 toward(V2 o, double d) {
    final l = dist(o);
    return l <= d ? o : this + (o - this) * (d / l);
  }
}

/// Diferencia angular con signo en (-π, π].
double angleDiff(double from, double to) {
  var d = (to - from) % (2 * math.pi);
  if (d > math.pi) d -= 2 * math.pi;
  return d;
}

/// Distancia del punto [c] al segmento [a]-[b].
double segmentDist(V2 a, V2 b, V2 c) {
  final ab = b - a;
  final l2 = ab.dot(ab);
  final t = l2 == 0 ? 0.0 : ((c - a).dot(ab) / l2).clamp(0.0, 1.0);
  return c.dist(a + ab * t);
}
