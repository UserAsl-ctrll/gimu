import 'dart:math' as math;
import 'dart:ui';

import '../sim/combat.dart';
import '../sim/units.dart';
import '../sim/v2.dart';

class Particle {
  Particle(this.x, this.y, this.vx, this.vy, this.life, this.r0, this.r1, this.color, {this.glow = false}) : max = life;
  double x, y, vx, vy, life;
  final double max, r0, r1;
  final Color color;
  final bool glow;
}

/// Rastro que deja algo al pasar: cada punto recuerda cuándo se hizo y con qué fuerza.
class Trail {
  final List<(V2 at, double born, double force)> points = [];

  void add(V2 at, double now, double gap, [double force = 1]) {
    if (points.isEmpty || points.last.$1.dist(at) > gap) points.add((at, now, force));
  }

  void fade(double now, double life) {
    while (points.isNotEmpty && now - points.first.$2 > life) {
      points.removeAt(0);
    }
  }
}

/// Daño que se ve subir desde donde ha entrado. Los impactos seguidos en el mismo sitio se suman.
class Pop {
  Pop(this.on, this.damage, this.born);
  final Unit on;
  double damage, born;
}

/// Efectos visuales: solo miran la simulación, nunca la modifican.
class Fx {
  final List<Particle> smoke = [], glow = [];
  final Map<Ship, Trail> wakes = {};

  /// Humo de los misiles; sigue en el aire un rato después de que caigan.
  final Map<Object, Trail> trails = {};
  static const wakeLife = 40.0, trailLife = 5.0;

  /// Segundos de pantalla: los números y destellos se leen igual vaya como vaya el reloj del mundo.
  double clock = 0;
  static const popLife = 0.95, flashLife = 0.12;
  final List<Pop> pops = [];
  final Map<Unit, double> flashes = {}, _ghost = {}, _since = {};

  /// Vida que se le veía a [u] hace un momento: la barra baja de golpe y este rastro la alcanza.
  double ghost(Unit u) => _ghost[u] ?? u.health;

  void tick(double dt, Iterable<Unit> units) {
    clock += dt;
    pops.removeWhere((p) => clock - p.born > popLife);
    flashes.removeWhere((_, t) => clock - t > flashLife);
    for (final u in units) {
      final g = _ghost[u] ?? u.health;
      if (g <= u.health) {
        _ghost[u] = u.health;
        _since.remove(u);
      } else if (clock - (_since[u] ??= clock) > 0.3) {
        _ghost[u] = math.max(u.health, g - dt * 0.9);
      }
    }
  }

  void _pop(Unit on, double damage) {
    flashes[on] = clock;
    if (damage < 1) return;
    for (final p in pops) {
      if (p.on == on && clock - p.born < 0.4) {
        p.damage += damage;
        return;
      }
    }
    if (pops.length >= 6) pops.removeAt(0);
    pops.add(Pop(on, damage, clock));
  }

  /// Tiempo del combate que han vivido los efectos.
  double now = 0;

  /// Sacudida de la cámara tras un impacto cercano (0..1).
  double shake = 0;

  /// Segundos que tarda un barco en irse al fondo.
  static const sinkTime = 45.0;
  final _r = math.Random();
  double _t = 0;

  static const _maxParticles = 1400;
  static const _fire = Color(0xFFFFA24A), _hot = Color(0xFFFFE9B8), _grey = Color(0xFFB9C2C4), _black = Color(0xFF1D2021);

  void _add(Particle p) {
    final l = p.glow ? glow : smoke;
    if (l.length < _maxParticles) l.add(p);
  }

  double _j(double a) => (_r.nextDouble() - 0.5) * 2 * a;

  void onEvent(SeaEvent e) {
    final p = e.pos, s = e.size;
    if (e.on case final u?) _pop(u, e.damage);
    if (e.kind == EventKind.explosion || e.kind == EventKind.sunk) shake = math.min(1, shake + 0.35 * s);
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
    }
  }

  /// [near] dice qué trozo del mundo merece efectos: el que se ve.
  void update(Combat b, double dt, bool Function(V2) near) {
    if (dt <= 0) return;
    _t += dt;
    now += dt;
    shake *= math.exp(-dt * 5);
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
      trails.putIfAbsent(m, Trail.new).add(m.pos - V2.polar(m.heading, 5), now, 10);
    }
    for (final i in b.interceptors) {
      trails.putIfAbsent(i, Trail.new).add(i.pos, now, 14, 0.6);
    }
    trails.removeWhere((_, t) => (t..fade(now, trailLife)).points.isEmpty);
    if (_t < 0.1) return;
    _t -= 0.1;
    for (final (s, since) in b.wrecks) {
      final t = b.time - since;
      wakes[s]?.fade(now, wakeLife);
      if (t > sinkTime * 0.8 || !near(s.pos)) continue;
      final at = s.pos + V2.polar(s.heading, _j(s.cls.length * 0.4));
      _add(Particle(at.x, at.y, _j(6) + 6, _j(6), 3, 6, 34, t < 20 ? _black : const Color(0xFFDDEBF0)));
      if (t < 20) _add(Particle(at.x, at.y, 0, 0, 0.45, 6, 20, _fire, glow: true));
    }
    wakes.removeWhere((s, w) => w.points.isEmpty && !s.alive);
    for (final s in b.ships) {
      if (!near(s.pos)) {
        wakes.remove(s);
        continue;
      }
      if (s.fire > 0.05) {
        for (var i = 0; i < (s.fire * 4).ceil(); i++) {
          final at = s.pos + V2.polar(s.heading, _j(s.cls.length * 0.25));
          _add(Particle(at.x, at.y, _j(6) + 8, _j(5) - 5, 3 + _r.nextDouble() * 3, 6, 26 + 30 * s.fire, _black));
          _add(Particle(at.x, at.y, _j(5), _j(5), 0.4, 5, 10 + 10 * s.fire, _fire, glow: true));
        }
      }
      wakes.putIfAbsent(s, Trail.new)
        ..fade(now, wakeLife)
        ..add(s.pos - V2.polar(s.heading, s.cls.length * 0.4), now, 14, (s.speed / 14).clamp(0, 1));
    }
    for (final s in b.sites) {
      if (!s.alive && near(s.pos) && _r.nextDouble() < 0.7) {
        _add(Particle(s.pos.x + _j(20), s.pos.y + _j(20), 9, -6, 5 + _r.nextDouble() * 4, 10, 60, _black));
        if (_r.nextDouble() < 0.3) _add(Particle(s.pos.x + _j(16), s.pos.y + _j(16), 0, 0, 0.5, 6, 18, _fire, glow: true));
      }
    }
  }
}
