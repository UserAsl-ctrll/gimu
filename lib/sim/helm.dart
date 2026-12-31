import 'dart:math' as math;

import 'specs.dart';
import 'v2.dart';

/// Cómo se mueve un casco: el giro tiene inercia, la popa derrapa hacia fuera y virar cuesta arrancada.
///
/// Lo usan igual el barco que navega y la estela de rumbo que se enseña antes de dar una orden.
class Helm {
  Helm({this.heading = 0, this.speed = 0, this.yaw = 0});
  Helm.of(Helm h) : heading = h.heading, speed = h.speed, yaw = h.yaw;

  double heading, speed;

  /// Velocidad de giro, en radianes por segundo.
  double yaw;
  V2 velocity = V2.zero;

  /// Segundos que tarda el casco en obedecer al timón.
  static double lag(ShipClass c) => c.length / 24;
  static double acceleration(ShipClass c) => c.speed / (14 + c.length / 5);

  /// Giro máximo a la velocidad actual. Sin arrancada, el timón apenas manda.
  double _limit(ShipClass c) => c.turn * 2 * (0.35 + 0.65 * (speed / c.speed).clamp(0, 1));

  /// Gobierna hacia [bearing] (nulo: mantiene) a la velocidad [want], y devuelve el avance.
  V2 step(ShipClass c, double dt, {double? bearing, required double want}) {
    final top = _limit(c), slow = lag(c);
    final aim = bearing == null ? 0.0 : (angleDiff(heading, bearing) / (slow * 2.4)).clamp(-top, top);
    yaw += (aim - yaw) * math.min(1, dt / slow);
    heading += yaw * dt;
    final gap = want * (1 - 0.3 * (yaw.abs() / (c.turn * 2)).clamp(0, 1)) - speed, a = acceleration(c) * dt;
    speed += (gap * math.min(1, dt * 0.8)).clamp(-a * 1.3, a);
    velocity = V2.polar(heading - (yaw * slow * 0.55).clamp(-0.22, 0.22), speed);
    return velocity * dt;
  }

  /// Mantiene el puesto [at], que se mueve con [v]: iguala rumbo y velocidad, y corrige lo que falte.
  V2 keep(V2 pos, V2 at, V2 v, ShipClass c, double dt, {required double top, double sheer = 0}) {
    final off = at - pos, d = off.length, course = v.length > 0.5 ? v.angle : heading;
    if (d < c.length * 0.8 && v.length < 0.5) return step(c, dt, want: 0);
    // Apunta por delante del puesto para entrar en él sin cruzarlo.
    final aim = off + V2.polar(course, 90 + c.length * 2.5 + d * 0.25);
    final ahead = off.dot(V2.polar(heading, 1));
    final turning = angleDiff(heading, aim.angle).abs() > 1.2 ? 0.6 : 1.0;
    return step(c, dt, bearing: aim.angle + sheer, want: ((v.length + ahead / 26) * turning).clamp(d > 400 ? top * 0.35 : 0, top));
  }

  /// Gobierna hasta el final de [route] pasando por sus puntos y frenando a tiempo.
  V2 follow(V2 pos, List<V2> route, ShipClass c, double dt, {required double top, double sheer = 0}) {
    var left = 0.0, from = pos;
    for (final p in route) {
      left += from.dist(p);
      from = p;
    }
    final bearing = (route.first - pos).angle, off = angleDiff(heading, bearing).abs();
    // Frena con la distancia justa, y afloja para virar en poco sitio si el punto queda de través.
    var want = math.min(top, math.sqrt(2 * acceleration(c) * 0.75 * math.max(0, left - 60)) + 0.4);
    if (off > 0.9) want *= pos.dist(route.first) < c.speed / c.turn * 0.8 ? 0.35 : 0.75;
    return step(c, dt, bearing: bearing + sheer, want: want);
  }
}
