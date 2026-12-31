import 'dart:math' as math;

import 'specs.dart';
import 'terrain.dart';
import 'units.dart';
import 'v2.dart';

enum EventKind { explosion, splash, intercept, launch, muzzle, sunk }

/// Algo que se ve en el mar. La interfaz lo convierte en efectos.
class SeaEvent {
  const SeaEvent(this.kind, this.pos, {this.text = '', this.size = 1, this.on, this.damage = 0});
  final EventKind kind;
  final V2 pos;
  final String text;
  final double size;

  /// Quién lo sufre, y cuánto casco le cuesta.
  final Unit? on;
  final double damage;
}

/// Física de todo lo que flota, vuela y explota, en cualquier punto del mundo y a la vez.
///
/// No decide nada: la táctica la pone cada grupo (`squad.dart`). Sin dependencias de Flutter y
/// determinista: misma semilla y mismas órdenes, mismo resultado.
abstract class Combat {
  Combat(this.sea, this.min, this.max, int seed) : rng = math.Random(seed);

  final Terrain sea;

  /// Esquinas del mar navegable.
  final V2 min, max;
  final math.Random rng;

  final List<Ship> ships = [];
  final List<Site> sites = [];
  final List<Missile> missiles = [];
  final List<Interceptor> interceptors = [];
  final List<Shell> shells = [];
  final List<Flight> flights = [];
  final List<(double, void Function())> _queue = [];
  final Map<Side, Map<Unit, Track>> tracks = {Side.auria: {}, Side.vorn: {}};
  List<SeaEvent> _events = [];

  /// Barcos que se están hundiendo, y desde cuándo.
  final List<(Ship, double)> wrecks = [];

  /// Segundos de mundo.
  double time = 0;
  double _senseT = 0, _shieldT = 0, _acc = 0;

  /// Segundos a medias: lo que hay que adelantar cada cosa para dibujarla sin saltos.
  double get lag => _acc;

  /// Paso fino con algo en el aire; largo en calma, para que el mundo pueda correr deprisa.
  static const fine = 0.1, calm = 0.5;
  double get _pace => missiles.isEmpty && shells.isEmpty && interceptors.isEmpty ? (flights.isEmpty ? calm : 0.25) : fine;

  List<SeaEvent> drainEvents() {
    final e = _events;
    _events = [];
    return e;
  }

  /// Deja algo para cuando acabe el paso en curso.
  void later(double wait, void Function() what) => _queue.add((time + wait, what));

  void emit(EventKind k, V2 p, {String text = '', double size = 1, Unit? on, double damage = 0}) =>
      _events.add(SeaEvent(k, p, text: text, size: size, on: on, damage: damage));

  // Lo que el mundo quiere saber.
  void onSunk(Ship s, Ship? by);
  void onHit(Ship s, ShipSystem sys);
  void onSiteDown(Site s, Side by);
  void onContact(Side by, Ship s, {required bool firm});
  void onMissiles(Side target, Missile m);
  void think(double dt);

  static Side foeOf(Side s) => s == Side.auria ? Side.vorn : Side.auria;
  Iterable<Ship> fleet(Side s) => ships.where((x) => x.side == s && x.alive);
  Track? trackOf(Side by, Unit u) => tracks[by]![u];

  /// ¿Tiene [by] la posición exacta de [u]? Lo fijo a tierra y lo neutral se conoce siempre.
  bool sees(Side by, Unit u) => u is Site || u.side == by || u.side == Side.civil || (trackOf(by, u)?.firm ?? false);

  // --------------------------------------------------------------------- bucle

  void advance(double dt) {
    _acc += dt;
    for (var h = _pace; _acc >= h; h = _pace) {
      _acc -= h;
      step(h);
    }
  }

  void step(double dt) {
    time += dt;
    if (_queue.isNotEmpty) {
      final due = _queue.where((q) => q.$1 <= time).toList();
      _queue.removeWhere((q) => q.$1 <= time);
      for (final q in due) {
        q.$2();
      }
    }
    if ((_senseT -= dt) <= 0) {
      _senseT = 1;
      _sense(Side.auria, 1);
      _sense(Side.vorn, 1);
    }
    think(dt);
    for (final s in ships) {
      if (!s.alive) continue;
      _wear(s, dt);
      if (!s.alive) continue;
      _navigate(s, dt);
      _guns(s, dt);
    }
    if (missiles.isNotEmpty || flights.isNotEmpty) {
      if ((_shieldT -= dt) <= 0) {
        _shieldT = 0.3;
        _detect();
        _shield(Side.auria);
        _shield(Side.vorn);
      }
      _lastDitch();
    }
    for (final s in sites) {
      _battery(s, dt);
    }
    for (final f in flights) {
      _fly(f, dt);
    }
    for (final m in missiles) {
      _missile(m, dt);
    }
    for (final i in interceptors) {
      _interceptor(i, dt);
    }
    for (final s in shells) {
      _shell(s, dt);
    }
    flights.removeWhere((f) => f.count <= 0);
    missiles.removeWhere((m) => !m.alive);
    interceptors.removeWhere((m) => !m.alive);
    shells.removeWhere((m) => !m.alive);
    ships.removeWhere((s) => !s.alive);
    wrecks.removeWhere((w) => time - w.$2 > 60);
  }

  // ----------------------------------------------------------------- detección

  /// Lo grande y lo que va deprisa se ve desde más lejos.
  static double signature(Ship s) => (0.7 + s.cls.length / 460) * (!s.radarOn && s.has(Perk.quiet) ? 0.75 : 1);

  /// Alcance de los vigías, sin encender nada.
  static const eyes = 4200.0;

  /// Vigías propios de cada bando en tierra: (dónde, alcance).
  Iterable<(V2, double)> watchers(Side by) => const [];

  bool _firm(Side by, Ship e, List<(V2, double)> posts) {
    final sig = signature(e);
    for (final o in fleet(by)) {
      final d = o.pos.dist(e.pos);
      if (d < math.max(eyes * sig, o.radarRange * sig) && sea.sight(o.pos, e.pos)) return true;
    }
    for (final (p, r) in posts) {
      if (p.dist(e.pos) < r * sig) return true;
    }
    return flights.any((f) => f.side == by && f.pos.dist(e.pos) < f.vision);
  }

  bool _heard(Side by, Ship e) => e.radarOn && fleet(by).any((o) => o.pos.dist(e.pos) < e.cls.radar * 1.5 && sea.sight(o.pos, e.pos));

  void _sense(Side by, double dt) {
    final map = tracks[by]!, posts = watchers(by).toList();
    map.removeWhere((u, _) => !u.alive || u.side == by);
    for (final e in ships) {
      if (e.side != foeOf(by) || !e.alive) continue;
      final firm = _firm(by, e, posts);
      if (firm || _heard(by, e)) {
        final old = map[e], t = old ?? (map[e] = Track(e.pos)..noise = _noise());
        if (old == null || (firm && (!old.identified || old.age > 300))) onContact(by, e, firm: firm);
        if (rng.nextDouble() < dt / 25) t.noise = _noise();
        t
          ..firm = firm
          ..identified = t.identified || firm
          ..age = 0
          ..pos = firm ? e.pos : e.pos + t.noise;
      } else if (map[e] case final t?) {
        t
          ..firm = false
          ..age += dt;
        if (t.age > Track.memory) map.remove(e);
      }
    }
  }

  V2 _noise() => V2.polar(rng.nextDouble() * math.pi * 2, 500 + rng.nextDouble() * 1100);

  /// Los misiles vuelan rasantes: un radar naval los ve tarde. Con el radar apagado solo se oye su buscador, ya cerca.
  void _detect() {
    for (final m in missiles) {
      if (m.known) continue;
      final to = foeOf(m.side), near = m.pos.dist(m.target.pos);
      m.known =
          fleet(to).any((o) {
            final d = o.pos.dist(m.pos);
            return d < o.radarRange * 0.75 || d < 1800 || (near < 5600 && d < 6400);
          }) ||
          flights.any((f) => f.side == to && !f.isHeli && f.pos.dist(m.pos) < f.vision);
      if (m.known) onMissiles(to, m);
    }
  }

  // ---------------------------------------------------------------- navegación

  /// Cuánto se aparta del rumbo para no abordar a quien tiene delante.
  double _sheer(Ship s) {
    var turn = 0.0;
    for (final o in ships) {
      if (identical(o, s) || !o.alive || o.berth != null) continue;
      final to = o.pos - s.pos, room = (o.cls.length + s.cls.length) * 1.3, d = to.length;
      if (d > room || d < 1) continue;
      final side = angleDiff(s.heading, to.angle);
      if (side.abs() < 1.4) turn += (side >= 0 ? -1 : 1) * (1 - d / room) * 1.1;
    }
    return turn.clamp(-0.9, 0.9);
  }

  /// Quita de la ruta los puntos que ya no hacen falta.
  void _trim(V2 pos, List<V2> route) {
    while (route.length > 1 && (pos.dist(route.first) < 260 || sea.clear(pos, route[1]))) {
      route.removeAt(0);
    }
  }

  void _navigate(Ship s, double dt) {
    if (s.berth != null) {
      s.speed = 0;
      return;
    }
    if (s.route.length == 1 && s.pos.dist(s.route.first) < 60 + s.cls.length * 0.7) s.route.clear();
    final V2 move;
    final top = math.min(s.maxSpeed, s.pace);
    if (s.route.isNotEmpty) {
      _trim(s.pos, s.route);
      move = s.helm.follow(s.pos, s.route, s.cls, dt, top: top, sheer: _sheer(s) + s.evade);
    } else if (s.guide case final g? when g.alive) {
      move = s.helm.keep(s.pos, g.pos + s.slot, g.helm.velocity, s.cls, dt, top: s.maxSpeed, sheer: _sheer(s) + s.evade);
    } else {
      move = s.helm.step(s.cls, dt, want: 0);
    }
    var p = s.pos + move;
    p = sea.offshore(p, s.cls.speed * dt * 0.7);
    if (sea.isLand(p)) {
      p = sea.offshore(s.pos, s.cls.speed * dt);
      s.speed *= 1 - 0.5 * dt;
    }
    for (final o in ships) {
      if (identical(o, s) || !o.alive || o.berth != null) continue;
      final gap = (o.cls.length + s.cls.length) * 0.4, d = p.dist(o.pos);
      if (d < gap && d > 1) p = p + (p - o.pos) * ((gap - d) / d * 0.4 * dt);
    }
    if (sea.isLand(p)) p = s.pos;
    s.pos = V2(p.x.clamp(min.x, max.x), p.y.clamp(min.y, max.y));
  }

  // --------------------------------------------------------------------- daños

  void _wear(Ship s, double dt) {
    double down(double v) => v <= 0 ? 0 : math.max(0, v - dt);
    s
      ..asmCool = down(s.asmCool)
      ..gunCool = down(s.gunCool)
      ..ciwsCool = down(s.ciwsCool)
      ..deckCool = down(s.deckCool)
      ..decoyT = down(s.decoyT);
    for (var i = 0; i < s.channelBusy.length; i++) {
      s.channelBusy[i] = down(s.channelBusy[i]);
    }
    if (s.fire <= 0 && s.flood <= 0 && s.systems.values.every((v) => v >= 0.75)) return;
    // La dotación ataca primero lo que más prisa corre.
    final focus = s.fire > 0.12 ? DamageControl.fire : (s.flood > 0.12 ? DamageControl.flood : DamageControl.systems);
    final crew = s.has(Perk.engineer) ? 1.4 : 1.0;
    double effort(DamageControl d) => (focus == d ? 0.022 : 0.006) * crew;
    if (s.fire > 0) s.fire = (s.fire + (0.009 * s.fire - effort(DamageControl.fire)) * dt).clamp(0, 1);
    if (s.flood > 0) s.flood = (s.flood + (0.006 * s.flood - effort(DamageControl.flood)) * dt).clamp(0, 1);
    for (final k in ShipSystem.values) {
      final v = s.systems[k]!;
      if (v < 0.75) s.systems[k] = math.min(0.75, v + effort(DamageControl.systems) * 0.35 * dt);
    }
    s.hull -= (s.fire * 0.9 + s.flood * 0.7) * dt;
    if (!s.alive) _sink(s, null);
  }

  void _sink(Ship s, Ship? by) {
    s.hull = 0;
    by?.kills++;
    wrecks.add((s, time));
    emit(EventKind.sunk, s.pos, size: s.cls.length / 100);
    onSunk(s, by);
  }

  void hit(Unit u, double dmg, Ship? by, V2 at, {bool heavy = true, Side? from}) {
    if (!u.alive) return;
    final real = u is Site ? dmg : dmg * (0.8 + rng.nextDouble() * 0.4);
    emit(EventKind.explosion, at, size: heavy ? 1.4 : 0.45, on: u, damage: math.min(real, u.hull));
    if (u is Site) {
      u.hull -= dmg;
      if (u.alive) return;
      u.hull = 0;
      emit(EventKind.sunk, u.pos, size: u.kind == SiteKind.depot ? 3 : 1.6);
      onSiteDown(u, by?.side ?? from ?? foeOf(u.side));
      return;
    }
    final s = u as Ship;
    s.hull -= real;
    if (heavy) {
      s.hitsTaken++;
      final where = rng.nextDouble(); // popa 0, proa 1
      final sys = where < 0.3
          ? (s.cls.helis + s.cls.jets > 0 && rng.nextBool() ? ShipSystem.deck : ShipSystem.propulsion)
          : (where < 0.65 ? ShipSystem.sensors : ShipSystem.weapons);
      s.systems[sys] = math.max(0, s.systems[sys]! - (0.25 + rng.nextDouble() * 0.4));
      s.fire = math.min(1, s.fire + 0.14 + rng.nextDouble() * 0.24);
      if (rng.nextBool()) s.flood = math.min(1, s.flood + 0.1 + rng.nextDouble() * 0.2);
      onHit(s, sys);
    }
    if (!s.alive) _sink(s, by);
  }

  // ------------------------------------------------------------ defensa aérea

  /// Los barcos de un bando comparten lo que ven: cada misil lo ataca quien mejor lo tiene, y nadie gasta dos veces.
  void _shield(Side side) {
    final threats = [
      for (final m in missiles)
        if (m.side != side && m.alive && m.known && !m.lost) (m, m.pos.dist(m.target.pos) / Missile.speed),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
    final guns = [
      for (final s in fleet(side))
        if (s.sam > 0 && s.sys(ShipSystem.weapons) > 0.15) s,
    ];
    bool free(Ship s) => s.sam > 0 && s.channelBusy.any((v) => v <= 0);
    void shoot(Ship s, double d, {Missile? m, Flight? f}) {
      final pk = s.cls.samPk * s.skill * (s.has(Perk.shield) ? 1.12 : 1) * (0.5 + 0.5 * s.sys(ShipSystem.sensors));
      s.channelBusy[s.channelBusy.indexWhere((v) => v <= 0)] = d / (Interceptor.speed + (m == null ? 0 : Missile.speed)) + 1.6;
      s.sam--;
      m?.engaged++;
      interceptors.add(Interceptor(s.pos, s, m == null ? pk * 0.5 : pk, missile: m, flight: f));
    }

    for (final (m, left) in threats) {
      while (m.engaged < (left < 9 ? 2 : 1)) {
        Ship? best;
        var bd = double.infinity;
        for (final s in guns) {
          if (!free(s)) continue;
          final d = s.pos.dist(m.pos);
          // A igualdad de distancia, tira el que lleva más misiles.
          if (d < s.cls.samRange && d - s.sam * 20 < bd) (best, bd) = (s, d - s.sam * 20);
        }
        if (best == null) break;
        shoot(best, best.pos.dist(m.pos), m: m);
      }
    }
    if (threats.isNotEmpty) return;
    for (final f in flights) {
      if (f.side != foeOf(side) || interceptors.any((i) => i.flight == f)) continue;
      final s = guns.where((s) => free(s) && s.radarOn && s.pos.dist(f.pos) < s.cls.samRange * 0.85).firstOrNull;
      if (s != null) shoot(s, s.pos.dist(f.pos), f: f);
    }
  }

  /// Cañones antimisil y señuelos, con el misil ya encima.
  void _lastDitch() {
    for (final m in missiles) {
      if (!m.alive || m.lost || m.target is! Ship) continue;
      for (final s in ships) {
        if (s.side != foeOf(m.side) || !s.alive) continue;
        final d = s.pos.dist(m.pos);
        if (d < 3400 && m.known && m.target == s && s.decoys > 0 && s.decoyT <= 0) {
          s
            ..decoys -= 1
            ..decoyT = 14;
          emit(EventKind.launch, s.pos, text: 'decoy');
        }
        if (d > 800 || s.ciwsCool > 0 || s.cls.ciws == 0 || s.sys(ShipSystem.weapons) < 0.1) continue;
        s.ciwsCool = 1.3 / s.cls.ciws;
        emit(EventKind.muzzle, s.pos + V2.polar(rng.nextDouble() * 6.3, s.cls.length * 0.3), size: 0.6);
        if (rng.nextDouble() < 0.17 * s.skill) {
          m.alive = false;
          s.intercepts++;
          emit(EventKind.intercept, m.pos);
          break;
        }
      }
    }
  }

  void _interceptor(Interceptor i, double dt) {
    final target = i.missile?.pos ?? i.flight!.pos;
    if (i.missile != null ? !i.missile!.alive : i.flight!.count <= 0) {
      i.alive = false;
      return;
    }
    i.pos = i.pos.toward(target, Interceptor.speed * dt);
    if (i.pos.dist(target) > 40) return;
    i.alive = false;
    final hit = rng.nextDouble() < i.pk;
    if (i.missile case final m?) {
      m.engaged--;
      if (hit) {
        m.alive = false;
        i.from?.intercepts++;
      }
    } else if (hit) {
      final f = i.flight!..count -= 1;
      f.isHeli ? f.home.awayHelis-- : f.home.away--;
    }
    emit(EventKind.intercept, target, size: hit ? 1 : 0.4);
  }

  // ------------------------------------------------------------------- ofensa

  /// Último dato de dónde está [t], según [by].
  V2 placeOf(Side by, Unit t) => t is Site ? t.pos : (trackOf(by, t)?.pos ?? t.pos);

  bool canFire(Ship s, Unit t) =>
      s.armed && s.asmCool <= 0 && t.alive && (t is Site || trackOf(s.side, t) != null) && s.pos.dist(placeOf(s.side, t)) < s.cls.asmRange;

  /// Andanada conjunta: cada barco dispara con el retardo justo para que todos los misiles lleguen a la vez.
  void fireTogether(Unit t, Map<Ship, int> salvo) {
    final group = salvo.keys.where((s) => canFire(s, t) && salvo[s]! > 0).toList();
    if (group.isEmpty) return;
    double range(Ship s) => s.pos.dist(placeOf(s.side, t));
    final far = group.map(range).reduce(math.max);
    for (final s in group) {
      final wait = (far - range(s)) / Missile.speed, n = math.min(salvo[s]!, math.min(s.asm, s.cls.salvo));
      s.asmCool = wait + (24 + n * 2.0) * (s.has(Perk.loader) ? 0.65 : 1);
      s.doing = 'Lanzando ${n == 1 ? 'un misil' : '$n misiles'}';
      for (var i = 0; i < n; i++) {
        _queue.add((
          time + wait + i * 0.9,
          () {
            if (!s.alive || !t.alive || s.asm <= 0) return;
            s.asm--;
            missiles.add(Missile(s.side, s.pos, t, placeOf(s.side, t), s.cls.asmDamage, s));
            emit(EventKind.launch, s.pos);
          },
        ));
      }
    }
  }

  void _missile(Missile m, double dt) {
    if (!m.alive) return;
    if (!m.lost && !m.locked) {
      if (m.target is Ship && m.target.alive && (trackOf(m.side, m.target)?.firm ?? false)) m.aim = m.target.pos;
      if (m.pos.dist(m.aim) < Missile.seeker) {
        if (m.target is Site) {
          m.locked = true;
        } else {
          Ship? near;
          var bd = Missile.seeker;
          for (final s in ships) {
            if (!s.alive || s.side != foeOf(m.side)) continue;
            final d = s.pos.dist(m.aim) + (s == m.target ? -400 : 0);
            if (d < bd) (near, bd) = (s, d);
          }
          if (near != null) {
            m
              ..target = near
              ..locked = true;
          } else if (m.pos.dist(m.aim) < 60) {
            m.lost = true;
          }
        }
      }
    }
    if (m.locked) {
      final t = m.target;
      if (!t.alive) {
        m
          ..locked = false
          ..lost = true;
      } else {
        m.aim = t.pos;
        if (t is Ship && t.decoyT > 0 && (m.decoyCheck -= dt) <= 0) {
          m.decoyCheck = 0.6;
          if (rng.nextDouble() < 0.035) {
            m
              ..locked = false
              ..lost = true;
          }
        }
      }
    }
    final reach = m.pos.dist(m.aim), rate = (reach < 900 ? 1.6 : 0.4) * dt;
    final want = m.lost ? m.heading + 0.2 * dt : (m.aim - m.pos).angle;
    m.heading += angleDiff(m.heading, want).clamp(-rate, rate);
    m.pos = m.pos + V2.polar(m.heading, Missile.speed * dt);
    if (m.lost) {
      if (rng.nextDouble() < dt * 0.35) {
        m.alive = false;
        emit(EventKind.splash, m.pos, size: 1.2);
      }
    } else if (m.locked && m.pos.dist(m.target.pos) < math.max(30, Missile.speed * dt * 0.7)) {
      m.alive = false;
      final t = m.target;
      // Las baterías y los radares tienen su propia defensa de punto.
      if (t is Site && t.kind != SiteKind.depot && rng.nextDouble() < 0.45) {
        emit(EventKind.intercept, m.pos);
        return;
      }
      final at = t is Ship ? t.pos + V2.polar(t.heading, (rng.nextDouble() - 0.5) * t.cls.length * 0.7) : t.pos;
      hit(t, m.damage, m.shooter, at, from: m.side);
    }
  }

  /// ¿Puede [s] abrir fuego de cañón? Lo dice la postura de su grupo.
  bool gunsFree(Ship s);

  void _guns(Ship s, double dt) {
    if (s.cls.gunRange == 0 || s.gunCool > 0 || s.side == Side.civil || s.sys(ShipSystem.weapons) < 0.3 || !gunsFree(s)) return;
    Unit? best;
    var bd = s.cls.gunRange;
    for (final e in ships) {
      if (e.side != foeOf(s.side) || !e.alive || !sees(s.side, e)) continue;
      if (!e.warship && s.side == Side.auria) continue; // a los mercantes se les aborda
      final d = e.pos.dist(s.pos);
      if (d < bd) (best, bd) = (e, d);
    }
    if (best == null) {
      for (final e in sites) {
        if (!e.alive || e.kind == SiteKind.port || e.side != foeOf(s.side)) continue;
        final d = e.pos.dist(s.pos);
        if (d < bd) (best, bd) = (e, d);
      }
    }
    if (best == null) return;
    s.gunCool = 2.6;
    final p = (0.66 - 0.42 * bd / s.cls.gunRange) * (s.has(Perk.gunner) ? 1.3 : 1.0) * s.skill;
    final hit = rng.nextDouble() < p;
    final off = hit ? V2.zero : V2.polar(rng.nextDouble() * math.pi * 2, 60 + rng.nextDouble() * 120);
    final lead = best is Ship ? best.helm.velocity * (bd / Shell.speed) : V2.zero;
    shells.add(Shell(s.pos + V2.polar(s.heading, s.cls.length * 0.3), best.pos + lead + off, best, s.cls.gunDamage, hit, s));
    emit(EventKind.muzzle, s.pos + V2.polar(s.heading, s.cls.length * 0.36));
  }

  void _shell(Shell s, double dt) {
    s.pos = s.pos.toward(s.aim, Shell.speed * dt);
    if (s.pos.dist(s.aim) > 1) return;
    s.alive = false;
    s.hit ? hit(s.target, s.damage, s.shooter, s.aim, heavy: false) : emit(EventKind.splash, s.aim, size: 0.7);
  }

  void _battery(Site s, double dt) {
    if (s.kind != SiteKind.battery || !s.alive) return;
    s.cool = math.max(0, s.cool - dt);
    if (s.missiles < 4 && sites.any((d) => d.base == s.base && d.kind == SiteKind.depot && d.alive)) {
      if ((s.reload += dt) > 90) {
        s
          ..reload = 0
          ..missiles += 1;
      }
    }
    if (s.cool > 0 || s.missiles < 2) return;
    Ship? target;
    var bd = Site.range;
    for (final e in fleet(foeOf(s.side))) {
      final d = e.pos.dist(s.pos);
      if (d < bd && sees(s.side, e)) (target, bd) = (e, d);
    }
    if (target == null) return;
    s.cool = 55;
    final t = target;
    for (var i = 0; i < 2; i++) {
      s.missiles--;
      _queue.add((
        time + i * 1.2,
        () {
          missiles.add(Missile(s.side, s.pos, t, t.pos, 28, null));
          emit(EventKind.launch, s.pos);
        },
      ));
    }
  }

  // ------------------------------------------------------------------ aviación

  bool canLaunch(Ship s, FlightTask task) => (task == FlightTask.scout ? s.helis > 0 : s.jets >= 2) && s.canFly && s.berth == null;

  bool launch(Ship s, FlightTask task, V2 dest, {Unit? target}) {
    if (!canLaunch(s, task)) return false;
    final heli = task == FlightTask.scout;
    s
      ..jets -= heli ? 0 : 2
      ..away += heli ? 0 : 2
      ..helis -= heli ? 1 : 0
      ..awayHelis += heli ? 1 : 0;
    s.deckCool = heli ? 12 : 22;
    flights.add(Flight(s, task, heli ? 1 : 2, dest, target: target));
    return true;
  }

  void _fly(Flight f, double dt) {
    f
      ..cool = math.max(0, f.cool - dt)
      ..aloft += dt;
    if (f.target case final t?) {
      t.alive ? f.dest = placeOf(f.side, t) : f.returning = true;
    }
    if (f.aloft > f.endurance) f.returning = true;
    if (f.returning && !f.home.alive) {
      f.count = 0; // sin cubierta: ameriza, y la dotación se rescata
      return;
    }
    final goal = f.returning ? f.home.pos : f.dest, d = f.pos.dist(goal);
    var want = (goal - f.pos).angle;
    final orbit = f.isHeli ? 700.0 : 1900.0;
    if (!f.returning && f.task != FlightTask.strike && d < orbit) want += math.pi / 2 * (1.25 - d / orbit / 2);
    final landing = f.returning && d < 2600, v = landing ? f.speed * 0.5 : f.speed;
    final rate = (f.isHeli || landing ? 0.7 : 0.24) * dt;
    f.heading += angleDiff(f.heading, want).clamp(-rate, rate);
    f.pos = f.pos + V2.polar(f.heading, v * dt);

    if (f.returning && d < 170) {
      final home = f.home, n = f.count, heli = f.isHeli;
      _queue.add((
        time + (heli ? 60 : 150),
        () {
          home
            ..jets += heli ? 0 : n
            ..away -= heli ? 0 : n
            ..helis += heli ? n : 0
            ..awayHelis -= heli ? n : 0;
        },
      ));
      home.deckCool = math.max(home.deckCool, 10);
      f.count = 0;
      return;
    }
    if (f.task == FlightTask.strike && !f.returning && d < 6000) {
      if (f.target case final t? when sees(f.side, t)) {
        for (var i = 0; i < f.count * 2; i++) {
          missiles.add(Missile(f.side, f.pos + V2.polar(f.heading + 1.57, (i - 1.5) * 12), t, t.pos, 27, f.home));
        }
        emit(EventKind.launch, f.pos);
        f.returning = true;
      } else if (d < 500) {
        f.returning = true;
      }
    }
    if (f.task == FlightTask.patrol && f.shots > 0 && f.cool <= 0) {
      final m = missiles.where((m) => m.side != f.side && !m.lost && m.engaged < 1 && m.pos.dist(f.pos) < 5200).firstOrNull;
      if (m != null) {
        f
          ..cool = 3.5
          ..shots -= 1;
        m
          ..engaged += 1
          ..known = true;
        interceptors.add(Interceptor(f.pos, null, 0.55, missile: m));
      }
    }
  }
}
