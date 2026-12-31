import 'dart:math' as math;

import '../sim/scenario.dart';
import '../sim/theater.dart';
import '../sim/v2.dart';
import 'bases.dart';

/// Alcances en km y velocidades en km/h del mapa estratégico.
abstract final class Rule {
  static const fleetSpeed = 40.0, patrolSpeed = 28.0, huntSpeed = 44.0, convoySpeed = 27.0;
  static const lookout = 24.0, radar = 58.0, heardAt = 88.0, groupSees = 26.0, groupSeesSilent = 17.0;

  /// Horas que tarda un grupo en reaccionar al descubriros: más cerca que eso, hay sorpresa.
  static const reaction = 0.3;
  static const contact = 7.0, assault = 15.0, support = 28.0, rally = 16.0;
  static const reconRange = 130.0, reconSees = 34.0, reconLasts = 2.0, reconEvery = 6.0;
  static const reserves = 3.0, grainEvery = 16.0, grainDays = 1.25, maxReserves = 5.0;
  static const supplyRunEvery = 9.0, supplyRun = 40.0, supplyPerDay = 26.0;
  static const reinforceEvery = 34.0;
}

/// Lo último que sabes de un grupo enemigo.
class Sight {
  Sight(this.at, this.hour, {required this.firm});
  Sight.fromJson(List<dynamic> j) : at = _v(j), hour = (j[2] as num).toDouble(), firm = j[3];
  final V2 at;
  final double hour;

  /// true: visto. false: solo se ha oído su radar.
  final bool firm;
  List<dynamic> toJson() => [at.x, at.y, hour, firm];
}

class Group {
  Group(this.id, this.name, this.ships, this.pos, this.beat, {this.guard = false, this.beatIndex = 0, this.rest = 0, this.known = false});
  Group.fromJson(Map<String, dynamic> j)
    : id = j['id'],
      name = j['name'],
      ships = [for (final s in j['ships']) Foe.fromJson(s)],
      pos = _v(j['pos']),
      beat = [for (final p in j['beat']) _v(p)],
      guard = j['guard'],
      beatIndex = j['bi'],
      rest = (j['rest'] as num).toDouble(),
      known = j['known'],
      sight = j['sight'] == null ? null : Sight.fromJson(j['sight']);

  final int id;
  final String name;
  final List<Foe> ships;
  V2 pos;

  /// Ronda habitual.
  final List<V2> beat;

  /// No se aleja de su ronda aunque te vean lejos.
  bool guard;
  int beatIndex;

  /// Hora hasta la que no busca pelea: se está reparando.
  double rest;

  /// Conoces su composición.
  bool known;
  Sight? sight;

  List<V2> route = [];
  bool hunting = false;
  double _plan = 0;

  Map<String, dynamic> toJson() => {
    'id': id, 'name': name, 'ships': [for (final s in ships) s.toJson()], 'pos': _j(pos), 'beat': [for (final p in beat) _j(p)], //
    'guard': guard, 'bi': beatIndex, 'rest': rest, 'known': known, 'sight': sight?.toJson(),
  };
}

class Convoy {
  Convoy(this.id, this.owner, this.to, this.pos, {this.escort = 0});
  Convoy.fromJson(Map<String, dynamic> j)
    : id = j['id'],
      owner = Owner.values.byName(j['owner']),
      to = j['to'],
      pos = _v(j['pos']),
      escort = j['escort'];

  final int id;
  final Owner owner;

  /// Base de destino.
  final String to;
  V2 pos;

  /// Corbetas que lo protegen (solo Vorn).
  final int escort;
  List<V2> route = [];
  bool seen = false;

  Map<String, dynamic> toJson() => {'id': id, 'owner': owner.name, 'to': to, 'pos': _j(pos), 'escort': escort};
}

class BaseState {
  BaseState(this.def)
    : owner = def.owner,
      supply = def.supply,
      guard = [for (final (i, c) in def.guard.indexed) Foe(c, 'Avispa ${def.name} ${i + 1}')];
  BaseState.fromJson(Map<String, dynamic> j)
    : def = baseDef(j['id']),
      owner = Owner.values.byName(j['owner']),
      supply = (j['supply'] as num).toDouble(),
      guard = [for (final s in j['guard']) Foe.fromJson(s)];

  final BaseDef def;
  Owner owner;
  double supply;
  final List<Foe> guard;
  Map<String, dynamic> toJson() => {
    'id': def.id,
    'owner': owner.name,
    'supply': supply,
    'guard': [for (final s in guard) s.toJson()],
  };
}

enum ContactKind { group, convoy, base }

/// La flota se ha encontrado con algo y el tiempo se para hasta que decidas.
class Contact {
  const Contact(this.kind, {this.group, this.convoy, this.base, this.foes = const [], this.spotted = false, this.escort = false});
  final ContactKind kind;
  final Group? group;
  final Convoy? convoy;
  final BaseState? base;

  /// Barcos que lucharán, con los refuerzos cercanos incluidos.
  final List<Foe> foes;

  /// Vorn sabe dónde estás: no puedes evitarlo.
  final bool spotted;

  /// Atacan al convoy de grano que proteges.
  final bool escort;

  /// Mercantes solos: no hay combate, hay que decidir qué se hace con ellos.
  bool get unarmed => kind == ContactKind.convoy && foes.isEmpty;
}

enum WarEventKind { info, alert, good, bad }

class WarEvent {
  const WarEvent(this.kind, this.text, this.at);
  final WarEventKind kind;
  final String text;
  final V2 at;
}

/// Guerra sobre el mapa, en tiempo continuo. Dart puro y determinista.
class War {
  War(this.map, {this.seed = 7}) : pos = map.start, bases = {for (final d in baseDefs) d.id: BaseState(d)} {
    final p = map.lonLat;
    groups.addAll([
      Group(
        _next++,
        'Patrulla de la bocana',
        [Foe('raider', 'Burian'), Foe('corvette', 'Avispa 3'), Foe('corvette', 'Avispa 5')], //
        p(57.05, 25.95),
        [p(56.85, 25.62), p(57.20, 25.45), p(56.80, 26.10)],
      ),
      Group(
        _next++,
        'Cazadores de Salamah',
        [Foe('raider', 'Kurgan'), Foe('corvette', 'Avispa 7'), Foe('corvette', 'Avispa 9')], //
        p(56.45, 26.62),
        [p(56.60, 26.64), p(56.05, 26.46), p(56.78, 26.34)],
      ),
      Group(
        _next++,
        'Escuadra del Voivoda',
        [Foe('cruiser', 'Voivoda'), Foe('raider', 'Sarmat')], //
        p(56.42, 26.98),
        [p(56.40, 27.00), p(56.62, 26.93)],
        guard: true,
      ),
      Group(
        _next++,
        'Flotilla de poniente',
        [Foe('raider', 'Irbis'), Foe('corvette', 'Avispa 14')], //
        p(55.10, 26.08),
        [p(55.22, 26.08), p(54.78, 26.12), p(55.55, 26.30)],
      ),
    ]);
  }

  War.fromJson(this.map, Map<String, dynamic> j)
    : seed = j['seed'],
      hours = (j['hours'] as num).toDouble(),
      pos = _v(j['pos']),
      radar = j['radar'],
      docked = j['docked'],
      reserves = (j['reserves'] as num).toDouble(),
      grainAt = (j['grainAt'] as num).toDouble(),
      reconAt = (j['reconAt'] as num).toDouble(),
      intelUntil = (j['intel'] as num).toDouble(),
      quietUntil = (j['quiet'] as num).toDouble(),
      delivered = j['delivered'],
      _supplyAt = (j['supplyAt'] as num).toDouble(),
      _reinforceAt = (j['reinforceAt'] as num).toDouble(),
      _runs = j['runs'],
      _next = j['next'],
      known = j['known'] == null ? null : Sight.fromJson(j['known']),
      bases = {for (final b in j['bases']) b['id'] as String: BaseState.fromJson(b)} {
    groups.addAll([for (final g in j['groups']) Group.fromJson(g)]);
    convoys.addAll([for (final c in j['convoys']) Convoy.fromJson(c)]);
    for (final c in convoys) {
      c.route = map.sea.path(c.pos, dock(c.to));
    }
  }

  Map<String, dynamic> toJson() => {
    'seed': seed, 'hours': hours, 'pos': _j(pos), 'radar': radar, 'docked': docked, 'reserves': reserves, 'grainAt': grainAt, //
    'reconAt': reconAt,
    'intel': intelUntil,
    'quiet': quietUntil,
    'delivered': delivered,
    'supplyAt': _supplyAt,
    'reinforceAt': _reinforceAt,
    'runs': _runs, 'next': _next, 'known': known?.toJson(), 'bases': [for (final b in bases.values) b.toJson()],
    'groups': [for (final g in groups) g.toJson()], 'convoys': [for (final c in convoys) c.toJson()],
  };

  static const step = 0.05;

  final Theater map;
  final int seed;
  double hours = 0;

  // Tu flota.
  V2 pos;
  List<V2> route = [];
  bool radar = false;

  /// Puerto amigo en el que está amarrada.
  String? docked;

  /// Base o grupo al que se dirige.
  String? target;
  Group? chase;

  /// Días de comida que le quedan a Dubái.
  double reserves = Rule.reserves;

  /// Hora a la que hay un convoy de grano listo en Fuyaira.
  double grainAt = 0;
  double reconAt = 0, reconUntil = 0, intelUntil = 0;
  V2? recon;

  /// Hasta esta hora no se fuerza otro encuentro (acabas de esquivar o retirarte).
  double quietUntil = 0;
  int delivered = 0;

  /// Dónde cree Vorn que estás.
  Sight? known;

  /// Desde cuándo os sigue sin perderos.
  double _seenSince = 0;
  bool get tracked => known != null && hours - known!.hour < 1 && hours - _seenSince > Rule.reaction;

  final Map<String, BaseState> bases;
  final List<Group> groups = [];
  final List<Convoy> convoys = [];
  Contact? contact;
  int _next = 1, _runs = 0;
  double _supplyAt = 6, _reinforceAt = Rule.reinforceEvery, _acc = 0;
  List<WarEvent> _events = [];
  final Map<String, V2> _docks = {};

  List<WarEvent> drain() {
    final e = _events;
    _events = [];
    return e;
  }

  void _say(WarEventKind k, String t, V2 at) => _events.add(WarEvent(k, t, at));

  double km(V2 a, V2 b) => map.km(a, b);
  double _px(double km) => km / map.kmPerPixel;
  int get day => 41 + hours ~/ 24;
  bool get starved => reserves <= 0;
  bool get liberated => bases['bandar']!.owner == Owner.auria;
  bool get moving => route.isNotEmpty;

  /// Fondeadero de una base: el mar que hay frente a su puerto.
  V2 dock(String id) => _docks.putIfAbsent(id, () => map.sea.nearestSea(map.regions[id]!.port!));

  /// Paso de poniente, por donde Vorn mete suministros y refuerzos.
  V2 get _west => map.sea.nearestSea(map.lonLat(54.40, 26.06));

  // ------------------------------------------------------------------ órdenes

  void moveTo(V2 p) {
    target = null;
    chase = null;
    _sail(p);
  }

  void goTo(String base) {
    if (docked == base) return;
    chase = null;
    target = base;
    _sail(dock(base));
  }

  void intercept(Group g) {
    target = null;
    chase = g;
    _sail(g.sight?.at ?? g.pos);
  }

  void stop() {
    route = [];
    target = null;
    chase = null;
  }

  void _sail(V2 p) {
    final r = map.sea.path(pos, p);
    if (r.isEmpty) return;
    route = r;
    docked = null;
  }

  double get eta => _length(pos, route) / Rule.fleetSpeed;

  double _length(V2 from, List<V2> r) {
    var d = 0.0;
    for (final p in r) {
      d += km(from, p);
      from = p;
    }
    return d;
  }

  bool get grainReady => hours >= grainAt && !convoys.any((c) => c.owner == Owner.auria);

  void sendGrain() {
    if (!grainReady) return;
    grainAt = hours + Rule.grainEvery;
    final c = Convoy(_next++, Owner.auria, 'dubai', dock('fuyaira'));
    c.route = map.sea.path(c.pos, dock('dubai'));
    convoys.add(c);
    _say(WarEventKind.info, 'El convoy de grano sale hacia Dubái', c.pos);
  }

  bool canRecon(V2 p) => hours >= reconAt && km(pos, p) <= Rule.reconRange;

  void sendRecon(V2 p) {
    if (!canRecon(p)) return;
    recon = p;
    reconAt = hours + Rule.reconEvery;
    reconUntil = hours + Rule.reconLasts;
  }

  // --------------------------------------------------------------------- reloj

  /// Avanza [h] horas; se detiene en cuanto hay un encuentro.
  void advance(double h) {
    _acc += h;
    while (_acc >= step && contact == null && !starved) {
      _acc -= step;
      _tick(step);
    }
    if (contact != null) _acc = 0;
  }

  void _tick(double dt) {
    hours += dt;
    reserves = math.max(0, reserves - dt / 24);
    for (final b in bases.values) {
      if (b.owner == Owner.vorn) b.supply = math.max(0, b.supply - Rule.supplyPerDay * dt / 24);
    }
    _moveFleet(dt);
    _spawn();
    for (final g in groups) {
      _think(g, dt);
    }
    _moveConvoys(dt);
    _sense();
    _meet();
  }

  /// Avanza [from] por [r] y consume los puntos alcanzados.
  V2 _along(V2 from, List<V2> r, double d) {
    while (r.isNotEmpty) {
      final l = from.dist(r.first);
      if (l > d) return from.toward(r.first, d);
      d -= l;
      from = r.removeAt(0);
    }
    return from;
  }

  /// Punto de [r] al que llegaría [from] tras [d], sin tocar la ruta.
  static V2 _ahead(V2 from, List<V2> r, double d) {
    for (final p in r) {
      final l = from.dist(p);
      if (l > d) return from.toward(p, d);
      d -= l;
      from = p;
    }
    return from;
  }

  double _speedOf(Group g) => g.hunting && g.rest <= hours ? Rule.huntSpeed : Rule.patrolSpeed;

  // El reloj avanza a pasos; para dibujar, cada cosa se adelanta lo que falta del siguiente.
  V2 get posNow => _ahead(pos, route, _px(Rule.fleetSpeed * _acc));
  V2 groupNow(Group g) => _ahead(g.pos, g.route, _px(_speedOf(g) * _acc));
  V2 convoyNow(Convoy c) => _ahead(c.pos, c.route, _px(Rule.convoySpeed * _acc));

  void _moveFleet(double dt) {
    if (chase case final g?) {
      if (!groups.contains(g) || g.sight == null || hours - g.sight!.hour > 6) {
        chase = null;
      } else if (route.isEmpty || route.last.dist(g.sight!.at) > _px(3)) {
        _sail(g.sight!.at);
      }
    }
    if (route.isEmpty) return;
    pos = _along(pos, route, _px(Rule.fleetSpeed * dt));
    if (target case final id?) {
      final b = bases[id]!;
      if (b.owner == Owner.vorn) {
        if (km(pos, dock(id)) < Rule.assault) {
          route = [];
          target = null;
          final near = [
            for (final g in groups)
              if (km(g.pos, dock(id)) < Rule.support + 6) g,
          ]..sort((x, y) => x.pos.dist(pos).compareTo(y.pos.dist(pos)));
          contact = Contact(ContactKind.base, base: b, foes: [...b.guard, for (final g in near.take(1)) ...g.ships], spotted: tracked);
        }
      } else if (route.isEmpty) {
        target = null;
        docked = id;
        _say(WarEventKind.good, 'La flota amarra en ${b.def.name}', pos);
      }
    }
  }

  void _spawn() {
    if (hours >= _supplyAt) {
      _supplyAt = hours + Rule.supplyRunEvery;
      final needy = bases.values.where((b) => b.owner == Owner.vorn).toList()..sort((a, b) => a.supply.compareTo(b.supply));
      if (needy.isNotEmpty) {
        final to = needy[_runs % math.min(2, needy.length)].def.id;
        final c = Convoy(_next++, Owner.vorn, to, _west, escort: _runs.isOdd ? 2 : 0);
        c.route = map.sea.path(c.pos, dock(to));
        convoys.add(c);
        _runs++;
      }
    }
    if (hours >= _reinforceAt) {
      _reinforceAt = hours + Rule.reinforceEvery;
      if (bases['abumusa']!.owner == Owner.vorn && groups.length < 4) {
        final n = 20 + _next;
        groups.add(
          Group(
            _next++,
            'Refuerzo de poniente',
            [Foe('raider', 'Buran $n'), Foe('corvette', 'Avispa $n')],
            _west,
            [map.lonLat(55.22, 26.08), map.lonLat(56.05, 26.46), map.lonLat(56.60, 26.64)],
          ),
        );
        _say(WarEventKind.alert, 'Entran refuerzos de Vorn por poniente', _west);
      }
    }
    // Sin Larak, o con la guerra avanzada, el Voivoda sale a buscarte.
    if (bases['larak']!.owner != Owner.vorn || hours > 60) {
      for (final g in groups) {
        g.guard = false;
      }
    }
  }

  void _think(Group g, double dt) {
    if (g.rest > hours) {
      g.pos = _along(g.pos, g.route, _px(Rule.patrolSpeed * dt));
      if (g.rest - hours < dt) {
        for (final s in g.ships) {
          s.hull = math.max(s.hull, Foe(s.classId, '').hull * 0.8);
          s.asm = Foe(s.classId, '').asm;
        }
      }
      return;
    }
    if (hours >= g._plan) {
      g._plan = hours + 0.4;
      V2? prey;
      var reach = _px(g.guard ? 48 : 140);
      if (known case final k? when hours - k.hour < 5 && docked == null) {
        final d = g.pos.dist(k.at);
        if (d < reach) (prey, reach) = (k.at, d);
      }
      for (final c in convoys) {
        if (c.owner != Owner.auria) continue;
        final d = g.pos.dist(c.pos);
        if (d < reach && _vornSees(c.pos, Rule.groupSees * 0.8, 0.8)) (prey, reach) = (c.pos, d);
      }
      g.hunting = prey != null;
      if (prey != null) {
        g.route = map.sea.path(g.pos, prey);
      } else if (g.route.isEmpty) {
        g.beatIndex = (g.beatIndex + 1) % g.beat.length;
        g.route = map.sea.path(g.pos, g.beat[g.beatIndex]);
      }
    }
    g.pos = _along(g.pos, g.route, _px((g.hunting ? Rule.huntSpeed : Rule.patrolSpeed) * dt));
  }

  bool _vornSees(V2 p, double near, double k) =>
      groups.any((g) => g.rest <= hours && km(g.pos, p) < near) ||
      bases.values.any((b) => b.owner == Owner.vorn && km(dock(b.def.id), p) < b.def.sees * k);

  void _moveConvoys(double dt) {
    for (final c in [...convoys]) {
      c.pos = _along(c.pos, c.route, _px(Rule.convoySpeed * dt));
      final to = bases[c.to]!;
      if (c.owner == Owner.auria) {
        final hunter = groups.where((g) => g.rest <= hours && km(g.pos, c.pos) < Rule.contact).firstOrNull;
        if (hunter != null) {
          if (km(pos, c.pos) < Rule.support && docked == null) {
            _engage(hunter, spotted: true, escort: true);
            return;
          }
          convoys.remove(c);
          grain.add(false);
          _say(WarEventKind.bad, '${hunter.name} hunde el convoy de grano', c.pos);
          continue;
        }
      }
      if (c.route.isNotEmpty) continue;
      convoys.remove(c);
      if (c.owner == Owner.auria) {
        reserves = math.min(Rule.maxReserves, reserves + Rule.grainDays);
        delivered++;
        grain.add(true);
        _say(WarEventKind.good, 'El convoy entra en Dubái: un día más de comida', c.pos);
      } else if (to.owner == Owner.vorn) {
        to.supply = math.min(100, to.supply + Rule.supplyRun);
        if (c.seen) _say(WarEventKind.info, '${to.def.name} recibe suministros de Vorn', c.pos);
      }
    }
  }

  /// Convoyes de grano resueltos (true: entregado) que la campaña aún no ha contado.
  final List<bool> grain = [];

  bool _weSee(V2 p) =>
      km(pos, p) < (radar ? Rule.radar : Rule.lookout) ||
      (recon != null && hours < reconUntil && km(recon!, p) < Rule.reconSees) ||
      hours < intelUntil ||
      bases.values.any((b) => b.owner != Owner.vorn && km(dock(b.def.id), p) < b.def.sees) ||
      convoys.any((c) => c.owner == Owner.auria && km(c.pos, p) < 14);

  void _sense() {
    for (final g in groups) {
      final old = g.sight;
      if (_weSee(g.pos)) {
        if (old == null || !old.firm || hours - old.hour > 3) _say(WarEventKind.alert, 'A la vista: ${g.name}', g.pos);
        g.sight = Sight(g.pos, hours, firm: true);
        g.known = true;
      } else if (old != null && hours - old.hour > 0.2 && _weSee(old.at)) {
        g.sight = null; // ya no están donde se les vio
      } else if (km(pos, g.pos) < Rule.heardAt * 0.75 && (old == null || hours - old.hour > 1)) {
        // Se oye su radar: sabes que hay algo, no exactamente dónde.
        if (old == null || hours - old.hour > 5) _say(WarEventKind.alert, 'Se oye un radar enemigo', g.pos);
        final r = math.Random(seed * 31 + g.id * 7 + hours ~/ 1);
        g.sight = Sight(g.pos + V2.polar(r.nextDouble() * 6.283, _px(4 + r.nextDouble() * 9)), hours, firm: false);
      }
    }
    for (final c in convoys) {
      if (c.owner == Owner.vorn) c.seen = _weSee(c.pos);
    }
    if (docked != null) return;
    // Recién esquivados, los grupos siguen de largo.
    final near = hours < quietUntil ? 0.0 : (radar ? Rule.groupSees : Rule.groupSeesSilent);
    if (known == null || hours - known!.hour > 1) _seenSince = hours;
    if (_vornSees(pos, near, 1)) {
      if (known == null || hours - known!.hour > 4) _say(WarEventKind.alert, 'Vorn os ha visto', pos);
      known = Sight(pos, hours, firm: true);
    } else if (radar && (known == null || hours - known!.hour > 0.8) && groups.any((g) => km(g.pos, pos) < Rule.heardAt)) {
      if (known == null || hours - known!.hour > 4) _say(WarEventKind.alert, 'Vorn oye vuestro radar', pos);
      final r = math.Random(seed * 17 + hours ~/ 1);
      known = Sight(map.sea.nearestSea(pos + V2.polar(r.nextDouble() * 6.283, _px(3 + r.nextDouble() * 8))), hours, firm: false);
    }
  }

  void _engage(Group g, {required bool spotted, bool escort = false}) {
    // Solo acude un grupo vecino: el más próximo.
    final near = [
      for (final o in groups)
        if (o != g && o.rest <= hours && km(o.pos, pos) < Rule.rally) o,
    ]..sort((a, b) => a.pos.dist(pos).compareTo(b.pos.dist(pos)));
    g.known = true;
    contact = Contact(
      ContactKind.group,
      group: g,
      foes: [...g.ships, for (final o in near.take(1)) ...o.ships],
      spotted: spotted,
      escort: escort,
    );
    chase = null;
  }

  void _meet() {
    if (contact != null || docked != null) return;
    if (hours >= quietUntil) {
      final g = groups.where((g) => g.rest <= hours && km(g.pos, pos) < Rule.contact).firstOrNull;
      if (g != null) {
        _engage(g, spotted: tracked);
        return;
      }
    }
    final c = convoys.where((c) => c.owner == Owner.vorn && c.seen && km(c.pos, pos) < Rule.contact && !_let.contains(c.id)).firstOrNull;
    if (c != null) {
      contact = Contact(
        ContactKind.convoy,
        convoy: c,
        foes: [for (var i = 0; i < c.escort; i++) Foe('corvette', 'Escolta ${c.id}-${i + 1}')],
      );
    }
  }

  final Set<int> _let = {};

  // --------------------------------------------------------- después del contacto

  /// Esquivar un grupo que no te ha visto, o dejar ir a un convoy.
  void pass() {
    if (contact?.convoy case final c?) _let.add(c.id);
    known = null;
    quietUntil = hours + 3;
    contact = null;
  }

  /// Apresarlo lleva tiempo, y la radio del mercante os delata.
  void takeConvoy() {
    convoys.remove(contact?.convoy);
    contact = null;
    known = Sight(pos, hours, firm: false);
    _rush(2);
  }

  /// Vorn sabe dónde estáis: los grupos cercanos salen a buscaros.
  void reveal() => known = Sight(pos, hours, firm: true);

  /// Pasa el tiempo en puerto: reparar y cargar cuesta horas.
  void wait(double h) {
    while (h > 0 && contact == null) {
      _tick(step);
      h -= step;
    }
  }

  void _rush(double h) {
    hours += h;
    reserves = math.max(0, reserves - h / 24);
  }

  void sinkConvoy() {
    convoys.remove(contact?.convoy);
    contact = null;
  }

  /// Aplica el resultado de un combate: [alive] son los barcos de Vorn que siguen a flote.
  void settle(Contact c, {required bool won, required Map<String, (double, int)> alive}) {
    contact = null;
    quietUntil = hours + (won ? 1 : 7);
    bool keep(Foe f) {
      final s = alive[f.name];
      if (s == null) return false;
      f
        ..hull = s.$1
        ..asm = s.$2;
      return true;
    }

    final names = {for (final f in c.foes) f.name};
    for (final g in [...groups]) {
      if (!g.ships.any((s) => names.contains(s.name))) continue;
      g.ships.removeWhere((s) => names.contains(s.name) && !keep(s));
      if (g.ships.isEmpty) {
        groups.remove(g);
      } else if (won) {
        g.rest = hours + 20;
        g.route = map.sea.path(g.pos, g.beat.first);
      } else {
        g.rest = hours + 5;
      }
    }
    if (c.base case final b?) {
      b.guard.removeWhere((s) => !keep(s));
      if (won) {
        b
          ..owner = Owner.auria
          ..supply = 100
          ..guard.clear();
        convoys.removeWhere((x) => x.owner == Owner.vorn && x.to == b.def.id);
        pos = dock(b.def.id);
        docked = b.def.id;
      }
    }
    if (c.convoy != null && won) convoys.remove(c.convoy);
    route = [];
    target = null;
    chase = null;
    known = null;
    _rush(1);
    if (!won) {
      // Retirada: tres horas de camino hacia el puerto amigo más próximo.
      final home = [
        for (final b in bases.values)
          if (b.owner == Owner.auria) dock(b.def.id),
      ]..sort((a, b) => a.dist(pos).compareTo(b.dist(pos)));
      final r = map.sea.path(pos, home.first);
      pos = _along(pos, r, _px(Rule.fleetSpeed * 1.2));
      _rush(2);
    }
  }
}

List<double> _j(V2 p) => [p.x, p.y];
V2 _v(List<dynamic> p) => V2((p[0] as num).toDouble(), (p[1] as num).toDouble());
