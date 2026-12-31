import 'dart:math' as math;

import 'helm.dart';
import 'specs.dart';
import 'terrain.dart';
import 'units.dart';
import 'v2.dart';

enum EventKind { explosion, splash, intercept, launch, muzzle, sunk, log, alert }

/// Lo que ocurre en la batalla. La interfaz lo convierte en efectos y mensajes.
class BattleEvent {
  const BattleEvent(this.kind, this.pos, {this.text = '', this.size = 1});
  final EventKind kind;
  final V2 pos;
  final String text;
  final double size;
}

class Objective {
  const Objective(this.label, this.done, {this.primary = true});
  final String label;
  final bool Function(Battle) done;
  final bool primary;
}

enum Outcome { ongoing, victory, defeat, retreat }

/// Simulación completa de un combate. Sin dependencias de Flutter y
/// determinista: misma semilla y mismas órdenes, mismo resultado.
class Battle {
  Battle({
    required this.size,
    Terrain? terrain,
    this.ground,
    required this.ships,
    required this.sites,
    required this.objectives,
    int seed = 1,
  }) : terrain = terrain ?? Terrain.open(size),
       rng = math.Random(seed);

  static const tick = 0.05;
  static const landingRange = 1150.0;
  static const landingTime = 45.0;

  final V2 size;
  final Terrain terrain;

  /// Imagen del terreno, si lo hay.
  final String? ground;
  final List<Ship> ships;
  final List<Site> sites;
  final List<Objective> objectives;
  final math.Random rng;

  final List<Missile> missiles = [];
  final List<Interceptor> interceptors = [];
  final List<Shell> shells = [];
  final List<Flight> flights = [];
  final List<(double, void Function())> _queue = [];
  final Map<Ship, int> _rearming = {};

  /// Aviones en el hangar que aún no pueden despegar.
  int rearming(Ship s) => _rearming[s] ?? 0;

  final Map<Side, Map<Unit, Track>> tracks = {Side.auria: {}, Side.vorn: {}};

  List<BattleEvent> _events = [];
  Outcome outcome = Outcome.ongoing;
  double time = 0, civilDamage = 0, landing = 0;
  bool landingOrdered = false;
  double _senseT = 0, _acc = 0, _alertT = -99;

  /// Segundos simulados a medias: lo que hay que adelantar cada cosa para dibujarla sin saltos.
  double get lag => _acc;

  /// Ya hay combate: alguien ha disparado o Vorn os tiene localizados. Antes, aún se puede pasar de largo.
  bool engaged = false;

  /// Vacía y devuelve los sucesos desde la última llamada.
  List<BattleEvent> drainEvents() {
    final e = _events;
    _events = [];
    return e;
  }

  void _emit(EventKind k, V2 p, {String text = '', double size = 1}) => _events.add(BattleEvent(k, p, text: text, size: size));
  void log(String text, [V2 p = V2.zero]) => _emit(EventKind.log, p, text: text);

  Iterable<Ship> fleet(Side s) => ships.where((x) => x.side == s && x.alive);
  Site? get port => sites.where((s) => s.kind == SiteKind.port).firstOrNull;
  bool get batteriesDown => !sites.any((s) => s.kind == SiteKind.battery && s.alive);
  Ship? get flagship => ships.where((s) => s.cls.id == 'carrier' && s.alive).firstOrNull;

  Track? trackOf(Side by, Unit u) => tracks[by]![u];
  bool sees(Side by, Unit u) => u is Site || (trackOf(by, u)?.firm ?? false);

  // ------------------------------------------------------------------ órdenes

  void orderMove(Ship s, V2 p) {
    s
      ..prey = null
      ..route = _routeTo(s, p)
      ..dest = s.route.lastOrNull
      ..pace = double.infinity;
  }

  List<V2> _routeTo(Ship s, V2 p) => terrain.path(s.pos, terrain.nearestSea(V2(p.x.clamp(80, size.x - 80), p.y.clamp(80, size.y - 80))));

  /// Mueve un grupo sin romper su formación: los rápidos esperan y todos llegan a la vez.
  void orderGroup(Iterable<Ship> group, V2 to) {
    if (group.isEmpty) return;
    for (final (s, p) in stations(group, to)) {
      orderMove(s, p);
    }
    final hours = {for (final s in group) s: _length(s.pos, s.route) / math.max(1, s.maxSpeed)};
    final last = hours.values.reduce(math.max);
    if (last < 1) return;
    hours.forEach((s, t) => s.pace = s.maxSpeed * (t / last).clamp(0.4, 1));
  }

  /// Puesto de cada barco cuando el grupo llegue a [to].
  List<(Ship, V2)> stations(Iterable<Ship> group, V2 to) {
    final c = group.fold(V2.zero, (a, s) => a + s.pos) * (1 / group.length);
    return [
      for (final s in group)
        () {
          final off = s.pos - c;
          return (s, to + (off.length > 700 ? off * (700 / off.length) : off));
        }(),
    ];
  }

  static double _length(V2 from, List<V2> route) {
    var d = 0.0;
    for (final p in route) {
      d += from.dist(p);
      from = p;
    }
    return d;
  }

  /// Camino que hará de verdad [s] hasta [to] (o hasta su destino), con sus viradas. No cambia nada.
  List<V2> plot(Ship s, [V2? to]) {
    final route = to == null ? [...s.route] : _routeTo(s, to), helm = Helm.of(s.helm), out = [s.pos];
    var p = s.pos;
    for (var t = 0; t < 1600 && route.isNotEmpty && p.dist(route.last) > _arrived; t++) {
      _trim(p, route);
      p = p + helm.follow(p, route, s.cls, 0.2, top: s.maxSpeed);
      if (t % 5 == 4) out.add(p);
    }
    return out;
  }

  void stop(Ship s) => s
    ..prey = null
    ..route = []
    ..dest = null;

  /// Batir [t] hasta hundirlo. Cada barco se pone a su distancia y disparan juntos; quien no lleva misiles se queda atrás.
  void orderAttack(Iterable<Ship> group, Unit t) {
    for (final s in group) {
      s.prey = t;
    }
    _directT = 0;
  }

  /// Fuego libre: una vez empezado el combate, la escolta responde a los barcos enemigos que tenga a tiro.
  /// Antes de que os descubran nadie dispara sin orden: la sorpresa la administras tú.
  bool weaponsFree = true;

  void setWeaponsFree(bool on) {
    weaponsFree = on;
    for (final s in fleet(Side.auria)) {
      s.holdFire = !on;
    }
  }

  double _directT = 0;

  int _inbound(Unit t) => missiles.where((m) => m.side == Side.auria && m.target == t).length;

  /// Dirección de tiro: cumple las órdenes de ataque y, con fuego libre, reparte blancos.
  void _direct(double dt) {
    if ((_directT -= dt) > 0) return;
    _directT = 1;
    final own = fleet(Side.auria).toList();
    final reach = own.fold(0.0, (a, s) => math.max(a, s.cls.asmRange));
    for (final s in own) {
      final t = s.prey;
      if (t == null) continue;
      final at = t is Site ? t.pos : trackOf(s.side, t)?.pos;
      if (!t.alive || at == null) {
        stop(s);
        if (t.alive) log('${s.name}: contacto perdido', s.pos);
        continue;
      }
      final keep = s.cls.asm > 0 ? s.cls.asmRange * 0.78 : reach * 1.15, d = s.pos.dist(at);
      if (d > keep) {
        // Sin repetir la ruta mientras el blanco siga por donde estaba.
        if (s.dest == null || s.dest!.dist(at) > keep * 0.6) {
          s
            ..route = _routeTo(s, at)
            ..dest = s.route.lastOrNull
            ..pace = double.infinity;
        }
      } else {
        s
          ..route = []
          ..dest = null;
      }
    }
    void open(Unit t, Iterable<Ship> by) {
      if (_inbound(t) >= usual(t) || !sees(Side.auria, t)) return;
      final all = volley(t);
      fireTogether(t, {for (final s in by) s: ?all[s]});
    }

    for (final t in {for (final s in own) ?s.prey}) {
      open(t, own.where((s) => s.prey == t));
    }
    if (!weaponsFree || !engaged) return;
    final foes = fleet(Side.vorn).where((e) => !e.fleeing && sees(Side.auria, e)).toList();
    for (final s in own.where((s) => s.prey == null && s.cls.asm > 0)) {
      foes.sort((a, b) => a.pos.dist(s.pos).compareTo(b.pos.dist(s.pos)));
      if (foes.where((e) => cannotFire(s, e) == null && _inbound(e) < usual(e)).firstOrNull case final e?) {
        open(e, own.where((s) => s.prey == null));
      }
    }
  }

  void setRadar(Ship s, bool on) => s.radarOn = on;

  void useDecoys(Ship s) {
    if (s.decoys <= 0 || s.decoyT > 0) return;
    s.decoys--;
    s.decoyT = 9;
    _emit(EventKind.launch, s.pos, text: 'decoy');
  }

  /// Motivo por el que no se puede disparar, o null si se puede.
  String? cannotFire(Ship s, Unit t) {
    if (s.cls.asm == 0) return 'Este barco no lleva misiles antibuque';
    if (s.asm <= 0) return 'Sin misiles antibuque';
    if (s.sys(ShipSystem.weapons) <= 0.25) return 'Armas averiadas';
    if (s.asmCool > 0) return 'Recargando (${s.asmCool.ceil()} s)';
    if (t is Ship && trackOf(s.side, t) == null) return 'Contacto perdido';
    final p = trackOf(s.side, t)?.pos ?? t.pos;
    if (s.pos.dist(p) > s.cls.asmRange) return 'Fuera de alcance';
    return null;
  }

  bool fireSalvo(Ship s, Unit t, int n) {
    if (cannotFire(s, t) != null) return false;
    n = math.min(n, math.min(s.asm, s.cls.salvo));
    s.asm -= n;
    s.asmCool = 7 + n * 0.8;
    for (var i = 0; i < n; i++) {
      _queue.add((
        time + i * 0.45,
        () {
          if (!s.alive) return;
          final aim = t is Site ? t.pos : (trackOf(s.side, t)?.pos ?? t.pos);
          missiles.add(Missile(s.side, s.pos, t, aim, s.cls.asmDamage, s));
          _emit(EventKind.launch, s.pos);
        },
      ));
    }
    if (s.side == Side.auria) log('${s.name}: ${n == 1 ? 'un misil' : '$n misiles'} en el aire', s.pos);
    return true;
  }

  /// Andanada conjunta: cada barco dispara con el retardo justo para que todos
  /// los misiles lleguen a la vez y saturen la defensa. Devuelve cuántos disparan.
  int fireTogether(Unit t, Map<Ship, int> salvo, {double extraCooldown = 0}) {
    final group = salvo.keys.where((s) => cannotFire(s, t) == null && salvo[s]! > 0).toList();
    if (group.isEmpty) return 0;
    double range(Ship s) => s.pos.dist(trackOf(s.side, t)?.pos ?? t.pos);
    final far = group.map(range).reduce(math.max);
    for (final s in group) {
      s.ambush = false;
      final wait = (far - range(s)) / Missile.speed;
      s.asmCool = wait + 0.5; // reservado hasta su turno
      _queue.add((
        time + wait,
        () {
          s.asmCool = 0;
          if (s.alive && t.alive) fireSalvo(s, t, salvo[s]!);
          s.asmCool += extraCooldown;
        },
      ));
    }
    return group.length;
  }

  /// Misiles que se suelen lanzar por barco contra [t].
  static int usual(Unit t) => t is Site ? 3 : 4;

  /// Andanada habitual: todos los que ahora mismo pueden disparar contra [t].
  Map<Ship, int> volley(Unit t) => {
    for (final s in fleet(Side.auria))
      if (s.asm > 0 && cannotFire(s, t) == null) s: math.min(usual(t), math.min(s.asm, s.cls.salvo)),
  };

  String? cannotLaunch(Ship s, FlightTask task) {
    final heli = task == FlightTask.scout;
    if (heli ? s.helis <= 0 : s.jets < 2) return heli ? 'Helicóptero fuera' : 'Sin aviones listos';
    if (s.sys(ShipSystem.deck) <= 0.35) return 'Cubierta de vuelo dañada';
    if (s.deckCool > 0) return 'Cubierta ocupada (${s.deckCool.ceil()} s)';
    return null;
  }

  bool launch(Ship s, FlightTask task, V2 dest, {Unit? target}) {
    if (cannotLaunch(s, task) != null) return false;
    final heli = task == FlightTask.scout;
    heli ? s.helis-- : s.jets -= 2;
    s.deckCool = heli ? 4 : 9;
    flights.add(Flight(s, task, heli ? 1 : 2, dest, target: target));
    log(
      '${s.name}: ${switch (task) {
        FlightTask.patrol => 'patrulla aérea en vuelo',
        FlightTask.strike => 'pareja de ataque en vuelo',
        FlightTask.scout => 'helicóptero en vuelo',
      }}',
      s.pos,
    );
    return true;
  }

  String? get cannotLand {
    final f = flagship, p = port;
    if (f == null || p == null) return 'No hay puerto que tomar';
    if (!batteriesDown) return 'Primero hay que callar las baterías costeras';
    if (f.pos.dist(p.pos) > landingRange) return 'Acerca el portaaviones al puerto';
    return null;
  }

  void retreat() => outcome = Outcome.retreat;

  // --------------------------------------------------------------------- bucle

  /// Avanza [dt] segundos en pasos fijos.
  void advance(double dt) {
    _acc += dt;
    while (_acc >= tick && outcome == Outcome.ongoing) {
      _acc -= tick;
      _step(tick);
    }
  }

  void _step(double dt) {
    time += dt;
    if (missiles.isNotEmpty || shells.isNotEmpty) engaged = true;
    final due = _queue.where((q) => q.$1 <= time).toList();
    _queue.removeWhere((q) => q.$1 <= time);
    for (final q in due) {
      q.$2();
    }
    _senseT -= dt;
    if (_senseT <= 0) {
      _senseT = 0.25;
      _sense(Side.auria, 0.25);
      _sense(Side.vorn, 0.25);
    }
    for (final s in ships) {
      if (!s.alive) continue;
      _damage(s, dt);
      if (!s.alive) continue;
      if (s.side == Side.vorn) _think(s, dt);
      _navigate(s, dt);
      _defend(s, dt);
      _guns(s, dt);
    }
    _direct(dt);
    for (final s in sites) {
      _battery(s, dt);
    }
    for (final f in flights) {
      _fly(f, dt);
    }
    flights.removeWhere((f) => f.count <= 0);
    for (final m in missiles) {
      _missile(m, dt);
    }
    for (final i in interceptors) {
      _interceptor(i, dt);
    }
    for (final s in shells) {
      _shell(s, dt);
    }
    missiles.removeWhere((m) => !m.alive);
    interceptors.removeWhere((m) => !m.alive);
    shells.removeWhere((m) => !m.alive);
    _judge(dt);
  }

  void _judge(double dt) {
    if (landingOrdered) {
      if (cannotLand == null) {
        landing += dt;
      } else {
        landingOrdered = false;
        log('Desembarco interrumpido');
      }
    }
    final hadFlag = ships.any((s) => s.cls.id == 'carrier');
    if ((hadFlag && flagship == null) || fleet(Side.auria).isEmpty) {
      outcome = Outcome.defeat;
    } else if (objectives.where((o) => o.primary).every((o) => o.done(this))) {
      outcome = Outcome.victory;
    }
  }

  // ----------------------------------------------------------------- detección

  bool _los(V2 a, V2 b) => terrain.sight(a, b);

  static double _signature(Ship s) => (0.66 + s.cls.length / 420) * (!s.radarOn && s.trait == Trait.hunter ? 0.75 : 1);

  bool _firm(Side by, Ship e) {
    final sig = _signature(e);
    for (final o in fleet(by)) {
      final d = o.pos.dist(e.pos);
      if (d < math.max(900 * sig, o.radarRange * sig) && _los(o.pos, e.pos)) return true;
    }
    for (final f in flights) {
      if (f.side == by && f.pos.dist(e.pos) < f.vision) return true;
    }
    if (by == Side.vorn) {
      for (final s in sites) {
        if (!s.alive) continue;
        if (s.kind == SiteKind.radar && s.pos.dist(e.pos) < 3500 * sig) return true;
        if (s.kind == SiteKind.battery && s.pos.dist(e.pos) < 1000 * sig) return true;
      }
    }
    return false;
  }

  bool _heard(Side by, Ship e) {
    if (!e.radarOn) return false;
    for (final o in fleet(by)) {
      if (o.pos.dist(e.pos) < e.cls.radar * 1.6 && _los(o.pos, e.pos)) return true;
    }
    return false;
  }

  void _sense(Side by, double dt) {
    final map = tracks[by]!;
    for (final e in ships) {
      if (e.side == by) continue;
      if (!e.alive) {
        map.remove(e);
        continue;
      }
      final firm = _firm(by, e);
      if (firm && by == Side.vorn) engaged = true;
      if (firm || _heard(by, e)) {
        final isNew = !map.containsKey(e);
        final t = map.putIfAbsent(e, () => Track(e.pos)..noise = _noise());
        if (isNew && by == Side.auria) {
          _emit(EventKind.alert, e.pos, text: firm ? 'Contacto: ${e.cls.type.toLowerCase()}' : 'Emisión de radar enemiga detectada');
        }
        if (rng.nextDouble() < dt / 9) t.noise = _noise();
        t.firm = firm;
        t.identified |= firm;
        t.age = 0;
        t.pos = firm ? e.pos : e.pos + t.noise;
      } else if (map[e] case final t?) {
        t.firm = false;
        t.age += dt;
        if (t.age > 16) map.remove(e);
      }
    }
  }

  V2 _noise() => V2.polar(rng.nextDouble() * math.pi * 2, 180 + rng.nextDouble() * 380);

  /// ¿Sabe el bando que viene algo por el aire? Los misiles vuelan rasantes: un
  /// radar naval los ve tarde. Un barco adelantado o una patrulla aérea dan
  /// segundos de ventaja a toda la formación.
  bool _airAware(Ship self, V2 p) {
    if (self.pos.dist(p) < 520) return true;
    if (fleet(self.side).any((o) => o.radarOn && o.pos.dist(p) < o.radarRange * 0.36)) return true;
    return flights.any((f) => f.side == self.side && f.task == FlightTask.patrol && f.pos.dist(p) < f.vision);
  }

  // ---------------------------------------------------------------- navegación

  static const _arrived = 42.0;

  /// Quita de la ruta los puntos que ya no hacen falta.
  void _trim(V2 pos, List<V2> route) {
    while (route.length > 1 && (pos.dist(route.first) < 90 || terrain.clear(pos, route[1]))) {
      route.removeAt(0);
    }
  }

  /// Cuánto se aparta del rumbo para no abordar a quien tiene delante.
  double _sheer(Ship s) {
    var turn = 0.0;
    for (final o in ships) {
      if (identical(o, s) || !o.alive) continue;
      final to = o.pos - s.pos, room = (o.cls.length + s.cls.length) * 0.95, d = to.length;
      if (d > room || d < 1) continue;
      final side = angleDiff(s.heading, to.angle);
      if (side.abs() < 1.3) turn += (side >= 0 ? -1 : 1) * (1 - d / room) * 1.1;
    }
    return turn.clamp(-0.9, 0.9);
  }

  void _navigate(Ship s, double dt) {
    if (s.dest case final d? when s.pos.dist(d) < _arrived) s.dest = null;
    final V2 move;
    if (s.dest == null) {
      move = s.helm.step(s.cls, dt, want: 0);
    } else {
      _trim(s.pos, s.route);
      move = s.helm.follow(s.pos, s.route, s.cls, dt, top: math.min(s.maxSpeed, s.pace), sheer: _sheer(s));
    }
    var p = s.pos + move;
    p = terrain.offshore(p, s.cls.speed * dt * 0.7);
    if (terrain.isLand(p)) {
      p = terrain.offshore(s.pos, s.cls.speed * dt);
      s.speed *= 0.9;
    }
    for (final o in ships) {
      if (identical(o, s) || !o.alive) continue;
      final gap = (o.cls.length + s.cls.length) * 0.34, d = p.dist(o.pos);
      if (d < gap && d > 1) p = p + (p - o.pos) * ((gap - d) / d * 0.04);
    }
    if (terrain.isLand(p)) p = s.pos;
    s.pos = V2(p.x.clamp(20, size.x - 20), p.y.clamp(20, size.y - 20));
  }

  // --------------------------------------------------------------------- daños

  void _damage(Ship s, double dt) {
    double down(double v) => math.max(0, v - dt);
    s.asmCool = down(s.asmCool);
    s.gunCool = down(s.gunCool);
    s.ciwsCool = down(s.ciwsCool);
    s.deckCool = down(s.deckCool);
    s.decoyT = down(s.decoyT);
    for (var i = 0; i < s.channelBusy.length; i++) {
      s.channelBusy[i] = down(s.channelBusy[i]);
    }
    if (s.fire <= 0 && s.flood <= 0 && s.systems.values.every((v) => v >= 0.75)) return;
    final crew = s.trait == Trait.engineer ? 1.4 : 1.0;
    double effort(DamageControl d) => (s.focus == d ? 0.034 : 0.009) * crew;
    if (s.side == Side.vorn) {
      s.focus = s.fire > 0.15 ? DamageControl.fire : (s.flood > 0.15 ? DamageControl.flood : DamageControl.systems);
    }
    if (s.fire > 0) s.fire = (s.fire + (0.014 * s.fire - effort(DamageControl.fire)) * dt).clamp(0, 1);
    if (s.flood > 0) s.flood = (s.flood + (0.010 * s.flood - effort(DamageControl.flood)) * dt).clamp(0, 1);
    for (final k in ShipSystem.values) {
      if (s.systems[k]! < 0.75) {
        s.systems[k] = math.min(0.75, s.systems[k]! + effort(DamageControl.systems) * 0.6 * dt);
      }
    }
    s.hull -= (s.fire * 1.5 + s.flood * 1.1) * dt;
    if (!s.alive) _sink(s, null);
  }

  void _sink(Ship s, Ship? by) {
    s.hull = 0;
    by?.kills++;
    _emit(EventKind.sunk, s.pos, size: s.cls.length / 100);
    log(s.side == Side.auria ? 'Se hunde: ${s.name}' : 'Hundido: ${s.cls.type.toLowerCase()} de Vorn', s.pos);
  }

  void _hit(Unit u, double dmg, Ship? by, V2 at, {bool heavy = true}) {
    if (!u.alive) return;
    if (u is Site) {
      u.hull -= dmg;
      _emit(EventKind.explosion, at, size: heavy ? 1.6 : 0.6);
      if (u.kind == SiteKind.port) civilDamage += dmg;
      if (!u.alive) {
        u.hull = 0;
        _emit(EventKind.sunk, u.pos, size: u.kind == SiteKind.depot ? 3 : 1.6);
        log('${u.kind.label} fuera de combate', u.pos);
        if (u.kind == SiteKind.depot) civilDamage += 12;
      }
      return;
    }
    final s = u as Ship;
    s.hull -= dmg * (0.8 + rng.nextDouble() * 0.4);
    if (heavy) {
      s.hitsTaken++;
      final where = rng.nextDouble(); // popa 0 → proa 1
      final sys = where < 0.3
          ? (s.cls.helis + s.cls.jets > 0 && rng.nextBool() ? ShipSystem.deck : ShipSystem.propulsion)
          : (where < 0.65 ? ShipSystem.sensors : ShipSystem.weapons);
      s.systems[sys] = math.max(0, s.systems[sys]! - (0.3 + rng.nextDouble() * 0.45));
      s.fire = math.min(1, s.fire + 0.14 + rng.nextDouble() * 0.26);
      s.flood = math.min(1, s.flood + (rng.nextDouble() < 0.5 ? 0.12 + rng.nextDouble() * 0.2 : 0));
      if (s.side == Side.auria) log('Impacto en ${s.name}. Avería en ${sys.label.toLowerCase()}', s.pos);
    }
    _emit(EventKind.explosion, at, size: heavy ? 1.4 : 0.45);
    if (!s.alive) _sink(s, by);
  }

  // ------------------------------------------------------------ defensa aérea

  void _defend(Ship s, double dt) {
    final incoming = [
      for (final m in missiles)
        if (m.side != s.side && m.alive && !m.lost) (m, m.pos.dist(s.pos)),
    ]..sort((a, b) => a.$2.compareTo(b.$2));

    if (incoming.isNotEmpty && s.side == Side.auria && time - _alertT > 12 && _airAware(s, incoming.first.$1.pos)) {
      _alertT = time;
      _emit(EventKind.alert, incoming.first.$1.pos, text: 'Misiles entrantes');
    }

    final pk = s.cls.samPk * s.skill * (s.trait == Trait.shield ? 1.1 : 1) * (0.5 + 0.5 * s.sys(ShipSystem.sensors));
    for (var c = 0; c < s.channelBusy.length && s.sam > 0; c++) {
      if (s.channelBusy[c] > 0 || s.sys(ShipSystem.weapons) < 0.15) continue;
      final m = incoming.where((e) => e.$2 < s.cls.samRange && e.$1.engaged < 1 && _airAware(s, e.$1.pos)).firstOrNull;
      if (m != null) {
        m.$1.engaged++;
        interceptors.add(Interceptor(s.pos, s, pk, missile: m.$1));
      } else {
        final f = flights.where((f) => f.side != s.side && f.pos.dist(s.pos) < s.cls.samRange * 0.8 && _airAware(s, f.pos)).firstOrNull;
        if (f == null) break;
        interceptors.add(Interceptor(s.pos, s, pk * 0.5, flight: f));
      }
      s.channelBusy[c] = m != null ? 4.0 : 6.0;
      s.sam--;
    }

    if (s.ciwsCool <= 0 && incoming.isNotEmpty && incoming.first.$2 < 300 && s.sys(ShipSystem.weapons) > 0.1) {
      s.ciwsCool = 1.3 / s.cls.ciws;
      _emit(EventKind.muzzle, s.pos);
      if (rng.nextDouble() < 0.2 * s.skill) {
        incoming.first.$1.alive = false;
        s.intercepts++;
        _emit(EventKind.intercept, incoming.first.$1.pos);
      }
    }
  }

  void _interceptor(Interceptor i, double dt) {
    final target = i.missile?.pos ?? i.flight!.pos;
    final gone = i.missile != null ? !i.missile!.alive : i.flight!.count <= 0;
    if (gone) {
      i.alive = false;
      return;
    }
    i.pos = i.pos.toward(target, Interceptor.speed * dt);
    if (i.pos.dist(target) > 14) return;
    i.alive = false;
    final hit = rng.nextDouble() < i.pk;
    if (i.missile case final m?) {
      m.engaged--;
      if (hit) {
        m.alive = false;
        i.from?.intercepts++;
      }
    } else if (hit) {
      i.flight!.count--;
      log(i.flight!.side == Side.auria ? 'Hemos perdido una aeronave' : 'Aeronave enemiga derribada', target);
    }
    _emit(EventKind.intercept, target, size: hit ? 1 : 0.4);
  }

  // ------------------------------------------------------------------- ofensa

  void _missile(Missile m, double dt) {
    if (!m.alive) return;
    if (!m.lost && !m.locked) {
      if (m.target is Ship) {
        final t = trackOf(m.side, m.target);
        if (t != null && m.target.alive) m.aim = t.pos;
      }
      if (m.pos.dist(m.aim) < 520) {
        if (m.target is Site) {
          m.locked = true;
        } else {
          final near = ships.where((s) => s.alive && s.side != m.side && s.pos.dist(m.pos) < 620).toList()
            ..sort((a, b) => a.pos.dist(m.aim).compareTo(b.pos.dist(m.aim)));
          if (near.isNotEmpty) {
            m.target = near.first;
            m.locked = true;
          } else if (m.pos.dist(m.aim) < 20) {
            m.lost = true;
          }
        }
      }
    }
    if (m.locked) {
      if (!m.target.alive) {
        m.locked = false;
        m.lost = true;
      } else {
        m.aim = m.target.pos;
        final t = m.target;
        if (t is Ship && t.decoyT > 0 && (m.decoyCheck -= dt) <= 0) {
          m.decoyCheck = 0.6;
          if (rng.nextDouble() < 0.11) {
            m.locked = false;
            m.lost = true;
          }
        }
      }
    }
    final want = m.lost ? m.heading + 0.25 * dt : (m.aim - m.pos).angle;
    m.heading += angleDiff(m.heading, want).clamp(-2.4 * dt, 2.4 * dt);
    m.pos = m.pos + V2.polar(m.heading, Missile.speed * dt);
    if (m.lost) {
      if (rng.nextDouble() < dt * 0.6) {
        m.alive = false;
        _emit(EventKind.splash, m.pos, size: 1.2);
      }
    } else if (m.locked && m.pos.dist(m.target.pos) < 16) {
      m.alive = false;
      final t = m.target;
      final at = t is Ship ? t.pos + V2.polar(t.heading, (rng.nextDouble() - 0.5) * t.cls.length * 0.7) : t.pos;
      _hit(t, m.damage, m.shooter, at);
    }
  }

  void _guns(Ship s, double dt) {
    if (s.cls.gunRange == 0 || s.gunCool > 0 || s.holdFire || s.sys(ShipSystem.weapons) < 0.3) return;
    Unit? best;
    var bd = s.cls.gunRange;
    for (final e in ships) {
      if (e.side == s.side || !e.alive || !sees(s.side, e)) continue;
      final d = e.pos.dist(s.pos);
      if (d < bd) (best, bd) = (e, d);
    }
    // Contra tierra solo por iniciativa propia a objetivos militares.
    if (best == null && s.side == Side.auria) {
      for (final e in sites) {
        if (!e.alive || e.kind == SiteKind.port) continue;
        final d = e.pos.dist(s.pos);
        if (d < bd) (best, bd) = (e, d);
      }
    }
    if (best == null) return;
    s.gunCool = 1.9;
    final aimSkill = (s.trait == Trait.gunner ? 1.3 : 1.0) * s.skill;
    final p = (0.72 - 0.4 * bd / s.cls.gunRange) * aimSkill;
    final hit = rng.nextDouble() < p;
    final off = hit ? V2.zero : V2.polar(rng.nextDouble() * math.pi * 2, 50 + rng.nextDouble() * 70);
    final lead = best is Ship ? V2.polar(best.heading, best.speed * bd / Shell.speed) : V2.zero;
    shells.add(Shell(s.pos + V2.polar(s.heading, s.cls.length * 0.3), best.pos + lead + off, best, s.cls.gunDamage, hit, s));
    _emit(EventKind.muzzle, s.pos + V2.polar(s.heading, s.cls.length * 0.36));
  }

  void _shell(Shell s, double dt) {
    s.pos = s.pos.toward(s.aim, Shell.speed * dt);
    if (s.pos.dist(s.aim) > 1) return;
    s.alive = false;
    if (s.hit) {
      _hit(s.target, s.damage, s.shooter, s.aim, heavy: false);
    } else {
      _emit(EventKind.splash, s.aim, size: 0.7);
    }
  }

  void _battery(Site s, double dt) {
    if (s.kind != SiteKind.battery || !s.alive) return;
    s.cool = math.max(0, s.cool - dt);
    if (sites.any((d) => d.kind == SiteKind.depot && d.alive)) {
      s.reload += dt;
      if (s.reload > 30 && s.missiles < 4) {
        s.reload = 0;
        s.missiles++;
      }
    }
    if (s.cool > 0 || s.missiles < 2) return;
    final target = _bestTarget(Side.vorn, s.pos, Site.range, firmOnly: true);
    if (target == null) return;
    s.cool = 20;
    for (var i = 0; i < 2; i++) {
      s.missiles--;
      missiles.add(Missile(Side.vorn, s.pos + V2(i * 14.0, 0), target, target.pos, 26, null));
    }
    _emit(EventKind.launch, s.pos);
  }

  // ------------------------------------------------------------------ aviación

  void _fly(Flight f, double dt) {
    f.cool = math.max(0, f.cool - dt);
    f.station += dt;
    if (f.target case final t?) {
      if (!t.alive) {
        f.returning = true;
      } else {
        f.dest = t is Site ? t.pos : (trackOf(f.side, t)?.pos ?? f.dest);
      }
    }
    if (f.station > f.endurance) f.returning = true;

    if (f.returning && !f.home.alive) {
      // Sin cubierta: se posa en otro barco o amerriza.
      f.count = 0;
      log('Tripulaciones rescatadas del agua', f.pos);
      return;
    }
    final goal = f.returning ? f.home.pos : f.dest;
    final d = f.pos.dist(goal);
    var want = (goal - f.pos).angle;
    if (!f.returning && f.task != FlightTask.strike && d < 320) want += math.pi / 2 * (1.25 - d / 640);
    final rate = (f.isHeli ? 1.6 : 1.1) * dt;
    f.heading += angleDiff(f.heading, want).clamp(-rate, rate);
    f.pos = f.pos + V2.polar(f.heading, f.speed * dt);

    if (f.returning && d < 90) {
      final home = f.home, n = f.count;
      if (f.isHeli) {
        _queue.add((time + 15, () => home.helis += n));
      } else {
        _rearming[home] = rearming(home) + n;
        _queue.add((
          time + 30,
          () {
            home.jets += n;
            _rearming[home] = rearming(home) - n;
          },
        ));
      }
      f.home.deckCool = math.max(f.home.deckCool, 5);
      f.count = 0;
      return;
    }
    if (f.task == FlightTask.strike && !f.returning && d < 1050) {
      final t = f.target;
      if (t != null && (t is Site || sees(f.side, t))) {
        for (var i = 0; i < f.count * 2; i++) {
          missiles.add(Missile(f.side, f.pos + V2.polar(f.heading + 1.57, (i - 1.5) * 9), t, t.pos, 27, f.home));
        }
        _emit(EventKind.launch, f.pos);
        f.returning = true;
      } else if (d < 60) {
        f.returning = true;
      }
    }
    if (f.task == FlightTask.patrol && f.shots > 0 && f.cool <= 0) {
      final m = missiles.where((m) => m.side != f.side && !m.lost && m.engaged < 1 && m.pos.dist(f.pos) < 850).firstOrNull;
      if (m != null) {
        f.cool = 2.2;
        f.shots--;
        m.engaged++;
        interceptors.add(Interceptor(f.pos, null, 0.55, missile: m));
      }
    }
  }

  // ----------------------------------------------------------------- IA enemiga

  Ship? _bestTarget(Side by, V2 from, double range, {bool firmOnly = false}) {
    Ship? best;
    var score = 0.0;
    tracks[by]!.forEach((u, t) {
      if (u is! Ship || !u.alive || (firmOnly && !t.firm) || t.age > 4) return;
      final d = from.dist(t.pos);
      if (d > range) return;
      final v = (u.cls.id == 'carrier' ? 2.2 : 1) * (t.firm ? 1 : 0.5) * (1.4 - d / range) * (1.5 - u.health);
      if (v > score) (best, score) = (u, v);
    });
    return best;
  }

  void _coordinate(Ship leader, Ship target) {
    final at = trackOf(leader.side, target)!.pos;
    fireTogether(target, {
      for (final o in fleet(leader.side))
        if (o == leader || (!o.fleeing && o.pos.dist(at) < o.cls.asmRange * 0.95)) o: o.cls.salvo,
    }, extraCooldown: 16);
  }

  /// Salida más próxima del campo por mar, sin pasar junto a [threat].
  V2 _escape(Ship s, V2 threat) {
    var best = s.pos, score = double.infinity;
    for (var i = 0; i < 24; i++) {
      final k = i % 6 / 5;
      final p = switch (i ~/ 6) {
        0 => V2(80 + k * (size.x - 160), 80),
        1 => V2(80 + k * (size.x - 160), size.y - 80),
        2 => V2(80, 80 + k * (size.y - 160)),
        _ => V2(size.x - 80, 80 + k * (size.y - 160)),
      };
      final v = s.pos.dist(p) - 0.8 * threat.dist(p);
      if (v < score && terrain.navigable(p) && terrain.path(s.pos, p).isNotEmpty) (best, score) = (p, v);
    }
    return best;
  }

  void _think(Ship s, double dt) {
    s.aiCool -= dt;
    if (s.aiCool > 0) return;
    s.aiCool = 1;

    final incoming = missiles.where((m) => m.side != s.side && m.pos.dist(s.pos) < 1700).length;
    if (incoming > 0) {
      s.radarOn = true;
      if (incoming >= 2) useDecoys(s);
    }

    final edge = math.min(math.min(s.pos.x, size.x - s.pos.x), math.min(s.pos.y, size.y - s.pos.y));
    if (s.fleeing && edge < 130) {
      s.withdrawn = true;
      log('${s.cls.type} de Vorn se retira', s.pos);
      return;
    }

    final map = tracks[s.side]!;
    Unit? near;
    var nd = double.infinity;
    map.forEach((u, t) {
      final d = s.pos.dist(t.pos);
      if (d < nd) (near, nd) = (u, d);
    });

    if (near == null) {
      if (s.fleeing && s.dest == null) orderMove(s, _escape(s, size * 0.5));
      if (s.fleeing) return;
      // En mar abierto nadie espera para siempre: acaban viniendo.
      if (sites.isEmpty && time > 150) {
        final foe = fleet(Side.auria).firstOrNull;
        s.ambush = false;
        if (foe != null && s.dest == null) orderMove(s, foe.pos + V2.polar(rng.nextDouble() * math.pi * 2, 900));
        return;
      }
      if (s.dest == null && s.patrol.isNotEmpty) {
        s.patrolIndex = (s.patrolIndex + 1) % s.patrol.length;
        orderMove(s, s.patrol[s.patrolIndex]);
      }
      return;
    }
    final tr = map[near]!;
    final away = (s.pos - tr.pos) * (1 / math.max(nd, 1));

    if (s.health < 0.3 || (s.asm == 0 && s.cls.id == 'corvette')) {
      if (!s.fleeing || s.dest == null) orderMove(s, _escape(s, tr.pos));
      s.fleeing = true;
      return;
    }
    // Una emboscada espera a tener el blanco claro y cerca.
    if (s.ambush && time < 120 && !(tr.firm && nd < s.cls.asmRange * 0.8) && s.hitsTaken == 0) return;
    s.ambush = false;

    if (!tr.firm && nd < s.cls.radar * 1.1 && s.cls.id != 'corvette') s.radarOn = true;

    final target = _bestTarget(s.side, s.pos, s.cls.asmRange * 0.95, firmOnly: s.cls.id == 'corvette');
    if (target != null && s.canLaunchMissiles) {
      _coordinate(s, target);
    }
    // Solo os oye: tiene que acercarse para tener blanco.
    final blind = !tr.firm && target == null && time > 90 ? 0.4 : 1.0;
    final keep = blind * (s.asm > 0 ? s.cls.asmRange * 0.72 : s.cls.gunRange * 0.7);
    final off = V2(-away.y, away.x) * 260;
    orderMove(s, tr.pos + away * keep + off);
  }
}
