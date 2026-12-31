import 'dart:math' as math;
import 'dart:ui';

import '../sim/battle.dart';
import '../sim/units.dart';
import '../sim/v2.dart';

class Particle {
  Particle(this.x, this.y, this.vx, this.vy, this.life, this.r0, this.r1, this.color, {this.glow = false}) : max = life;
  double x, y, vx, vy, life;
  final double max, r0, r1;
  final Color color;
  final bool glow;
}

/// Efectos visuales: solo miran la simulación, nunca la modifican.
class Fx {
  final List<Particle> smoke = [], glow = [];
  final Map<Ship, List<V2>> wakes = {};

  /// Barcos hundiéndose y segundos que llevan bajo el agua.
  final Map<Ship, double> sinking = {};
  static const sinkTime = 14.0;
  final _r = math.Random();
  double _t = 0;

  static const _maxParticles = 1400;
  static const _fire = Color(0xFFFFA24A), _hot = Color(0xFFFFE9B8), _grey = Color(0xFFB9C2C4), _black = Color(0xFF1D2021);

  void _add(Particle p) {
    final l = p.glow ? glow : smoke;
    if (l.length < _maxParticles) l.add(p);
  }

  double _j(double a) => (_r.nextDouble() - 0.5) * 2 * a;

  void onEvent(BattleEvent e) {
    final p = e.pos, s = e.size;
    switch (e.kind) {
      case EventKind.explosion || EventKind.sunk:
        final big = e.kind == EventKind.sunk ? 1.8 : 1.0;
        for (var i = 0; i < 14 * s * big; i++) {
          _add(Particle(p.x, p.y, _j(46), _j(46), 0.35 + _r.nextDouble() * 0.5, 9 * s, 26 * s * big, i.isEven ? _fire : _hot, glow: true));
        }
        for (var i = 0; i < 12 * s * big; i++) {
          _add(
            Particle(p.x + _j(12), p.y + _j(12), _j(16) + 5, _j(16) - 4, 2.2 + _r.nextDouble() * 3.4 * big, 9 * s, 40 * s * big, _black),
          );
        }
      case EventKind.splash:
        for (var i = 0; i < 12 * s; i++) {
          _add(Particle(p.x, p.y, _j(20), _j(20), 0.6 + _r.nextDouble() * 0.7, 4, 15 * s, const Color(0xFFEAF6FA)));
        }
      case EventKind.intercept:
        for (var i = 0; i < 9 * s; i++) {
          _add(Particle(p.x, p.y, _j(60), _j(60), 0.2 + _r.nextDouble() * 0.35, 5, 17, _hot, glow: true));
          _add(Particle(p.x, p.y, _j(18), _j(18), 1 + _r.nextDouble() * 1.6, 6, 24, _grey));
        }
      case EventKind.launch:
        for (var i = 0; i < 10; i++) {
          final decoy = e.text == 'decoy';
          _add(Particle(p.x, p.y, _j(decoy ? 90 : 18), _j(decoy ? 90 : 18), 1.4 + _r.nextDouble() * 2, 6, decoy ? 34 : 30, _grey));
        }
      case EventKind.muzzle:
        _add(Particle(p.x, p.y, 0, 0, 0.12, 12, 18, _hot, glow: true));
        _add(Particle(p.x, p.y, _j(8), _j(8), 0.9, 5, 16, _grey));
      case EventKind.log || EventKind.alert:
        break;
    }
  }

  void update(Battle b, double dt) {
    if (dt <= 0) return;
    _t += dt;
    for (final l in [smoke, glow]) {
      for (final p in l) {
        p
          ..life -= dt
          ..x += (p.vx + 3) * dt
          ..y += p.vy * dt
          ..vx *= 1 - 1.3 * dt
          ..vy *= 1 - 1.3 * dt;
      }
      l.removeWhere((p) => p.life <= 0);
    }
    for (final m in b.missiles) {
      final back = V2.polar(m.heading, -8);
      _add(Particle(m.pos.x + back.x, m.pos.y + back.y, _j(3), _j(3), 1.5 + _r.nextDouble(), 3, 11, _grey));
    }
    for (final i in b.interceptors) {
      _add(Particle(i.pos.x, i.pos.y, _j(2), _j(2), 0.8, 2, 7, const Color(0xFFE8EEF0)));
    }
    if (_t < 0.1) return;
    _t -= 0.1;
    for (final s in b.ships) {
      if (s.hull <= 0) {
        final t = sinking[s] = (sinking[s] ?? 0) + 0.1;
        if (wakes[s] case final w? when w.isNotEmpty) w.removeAt(0);
        if (t < sinkTime * 0.8) {
          final at = s.pos + V2.polar(s.heading, _j(s.cls.length * 0.4));
          _add(Particle(at.x, at.y, _j(6) + 6, _j(6), 3, 6, 34, t < 6 ? _black : const Color(0xFFDDEBF0)));
          if (t < 6) _add(Particle(at.x, at.y, 0, 0, 0.45, 6, 20, _fire, glow: true));
        }
        continue;
      }
      if (s.fire > 0.05) {
        for (var i = 0; i < (s.fire * 4).ceil(); i++) {
          final at = s.pos + V2.polar(s.heading, _j(s.cls.length * 0.25));
          _add(Particle(at.x, at.y, _j(6) + 8, _j(5) - 5, 3 + _r.nextDouble() * 3, 6, 26 + 30 * s.fire, _black));
          _add(Particle(at.x, at.y, _j(5), _j(5), 0.4, 5, 10 + 10 * s.fire, _fire, glow: true));
        }
      }
      final w = wakes.putIfAbsent(s, () => []);
      final stern = s.pos - V2.polar(s.heading, s.cls.length * 0.44);
      if (s.speed > 2 && (w.isEmpty || w.last.dist(stern) > 14)) w.add(stern);
      if (w.length > 46 || (s.speed <= 2 && w.isNotEmpty)) w.removeAt(0);
    }
    for (final s in b.sites) {
      if (!s.alive && _r.nextDouble() < 0.7) {
        _add(Particle(s.pos.x + _j(20), s.pos.y + _j(20), 9, -6, 5 + _r.nextDouble() * 4, 10, 60, _black));
        if (_r.nextDouble() < 0.3) _add(Particle(s.pos.x + _j(16), s.pos.y + _j(16), 0, 0, 0.5, 6, 18, _fire, glow: true));
      }
    }
  }
}
