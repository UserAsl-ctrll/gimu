import 'dart:convert';
import 'dart:math' as math;

import '../sim/combat.dart';
import '../sim/specs.dart';
import '../sim/squad.dart';
import '../sim/theater.dart';
import '../sim/units.dart';
import '../sim/v2.dart';
import 'bases.dart';
import 'guide.dart';
import 'quests.dart';
import 'staff.dart';
import 'story.dart';

class Base {
  Base(this.def, this.pos, this.dock) : owner = def.owner, supply = def.supply;

  final BaseDef def;

  /// La ciudad, y el agua de su muelle.
  final V2 pos, dock;
  Owner owner;
  double supply;
  double _build = 0;

  Side get side => owner == Owner.vorn ? Side.vorn : Side.auria;

  /// Tus barcos reparan y cargan aquí.
  bool get open => owner == Owner.auria;
}

enum Tone { info, radio, alert, good, bad }

/// Una línea del cuaderno de bitácora.
class Note {
  const Note(this.time, this.tone, this.text, {this.at, this.who});
  final double time;
  final Tone tone;
  final String text;
  final V2? at;

  /// Quién habla, si es una voz.
  final String? who;
}

enum FeatKind { rank, freed, level, sunk, lost, quest, prize }

/// Lo que se gana, para pintarlo con su icono en vez de contarlo.
typedef Gains = ({int supplies, int mando, int pueblo});

/// Algo que merece celebrarse o llorarse. La interfaz decide con cuánto ruido.
class Feat {
  const Feat(this.kind, this.title, this.text, {this.at, this.ship, this.gains = (supplies: 0, mando: 0, pueblo: 0)});
  final FeatKind kind;
  final String title, text;
  final V2? at;
  final Ship? ship;
  final Gains gains;
}

/// El Estrecho entero, siempre en marcha: tus grupos, los de Vorn, el tráfico, las bases y lo que se te encarga.
class World extends Combat with Tactics {
  World(this.map, {int seed = 7, bool empty = false})
    : bases = {
        for (final d in baseDefs)
          d.id: Base(
            d,
            map.places.firstWhere((p) => p.name == d.name).at,
            map.sea.nearestSea(map.regions[d.id]!.port ?? map.regions[d.id]!.center),
          ),
      },
      super(map.sea, map.min, map.max, seed) {
    for (final b in bases.values) {
      for (final (kind, at) in map.regions[b.def.id]!.sites) {
        sites.add(Site(kind, b.def.id, at, b.side));
      }
    }
    staff = Staff(this);
    board = Board(this);
    if (empty) return;
    time = 7 * Scale.hour;
    raise('Grupo Siete', Side.auria, [
      Ship('Albor', carrier, map.start, heading: -0.9, officer: Officer('Cap. Teo Marchetti', Perk.engineer)),
      Ship('Centinela', destroyer, map.start + const V2(620, -260), heading: -0.9, officer: Officer('Cap. Noor Haddad', Perk.shield)),
      Ship('Marea', frigate, map.start + const V2(-120, -680), heading: -0.9, officer: Officer('Cdte. Inés Roldán', Perk.lookout)),
    ]);
    // La partida empieza ya en marcha, saliendo de Fuyaira.
    for (final s in ships) {
      s.speed = 10;
    }
    order(mine.first, Duty.go, goal: map.start + V2.polar(-0.9, 5200));
    staff.deploy();
    board.open();
    traffic();
  }

  final Theater map;
  final Map<String, Base> bases;
  late final Staff staff;
  late final Board board;

  // ---------------------------------------------------------------- tu carrera

  /// `mando`: lo que confía en ti el Ministerio (te da suministros). `pueblo`: lo que piensa de ti el Estrecho.
  double mando = 55, pueblo = 50, supplies = 60, renown = 0;

  /// Días de comida que le quedan a Dubái.
  double reserves = 4;
  static const maxReserves = 6.0;

  final Set<String> flags = {};
  Call? call;
  double _callUntil = 0, intelUntil = 0;
  final List<Note> notes = [];
  int nextId = 1;
  double _slowT = 0;

  double get hours => time / Scale.hour;
  int get day => hours ~/ 24 + 1;

  /// Luz del día: 1 a pleno sol, 0 de noche cerrada.
  double get light => ((math.sin((hours % 24 - 6) / 12 * math.pi)) * 3 + 0.5).clamp(0, 1);
  String get clock => 'Día $day · ${stamp(time)}';

  /// Hora del reloj en el segundo [t] del mundo.
  String stamp(double t) {
    final m = (t / Scale.hour * 60).floor() % 1440;
    return '${'${m ~/ 60}'.padLeft(2, '0')}:${'${m % 60}'.padLeft(2, '0')}';
  }

  /// Horas que quedan para contestar la llamada.
  double get callLeft => math.max(0, _callUntil - time) / Scale.hour;

  static const ranks = [
    (0, 'Capitán de fragata'),
    (150, 'Capitán de navío'),
    (400, 'Contralmirante'),
    (800, 'Vicealmirante'),
    (1400, 'Almirante'),
  ];
  int get rank => ranks.lastIndexWhere((r) => renown >= r.$1);
  String get title => ranks[rank].$2;

  /// Barcos que el Ministerio deja mandar a alguien de tu empleo.
  int get fleetLimit => 4 + rank;

  Iterable<Squad> get mine => squads.where((q) => q.side == Side.auria && !q.merchant && q.alive);
  Iterable<Ship> get fleetShips => ships.where((s) => s.side == Side.auria && s.warship && s.alive);

  void say(Tone tone, String text, {V2? at, String? who}) {
    notes.add(Note(time, tone, text, at: at, who: who));
    if (notes.length > 80) notes.removeAt(0);
  }

  /// Hazañas que aún no se han enseñado.
  final List<Feat> feats = [];
  void feat(Feat f) {
    feats.add(f);
    if (feats.length > 12) feats.removeAt(0);
  }

  void credit({double mando = 0, double pueblo = 0, double supplies = 0, double renown = 0}) {
    this
      ..mando = (this.mando + mando).clamp(0, 100)
      ..pueblo = (this.pueblo + pueblo).clamp(0, 100)
      ..supplies = math.max(0, this.supplies + supplies);
    final before = rank;
    this.renown += renown;
    if (rank > before) {
      say(Tone.good, 'Ascendido a $title. El Ministerio te confía hasta $fleetLimit barcos.');
      feat(Feat(FeatKind.rank, title, 'Ya puedes mandar $fleetLimit barcos'));
    }
  }

  /// Experiencia para los comandantes de [who].
  void train(Iterable<Ship> who, double xp) {
    for (final s in who) {
      final o = s.officer;
      if (o == null) continue;
      final before = o.level;
      o.xp += xp;
      if (o.level > before) {
        say(Tone.good, '${o.name}, del ${s.name}, sube a nivel ${o.level}. Elige qué aprende.', at: s.pos);
        feat(Feat(FeatKind.level, o.name, 'Nivel ${o.level}, a bordo del ${s.name}', at: s.pos, ship: s));
      }
    }
  }

  void reward(Squad? q, double xp) => train(q?.ships ?? fleetShips, xp);

  // ------------------------------------------------------------------- grupos

  Squad raise(String name, Side side, List<Ship> crew, {Stance stance = Stance.guard, List<V2> beat = const [], String? home}) {
    final q = Squad(nextId++, name, side, crew, stance: stance, beat: beat, home: home);
    squads.add(q);
    ships.addAll(crew);
    return q;
  }

  /// Un barco sale del grupo y forma el suyo.
  Squad detach(Ship s) {
    final from = s.squad;
    from.ships.remove(s);
    s
      ..guide = null
      ..route = [];
    final q = Squad(nextId++, 'Grupo ${s.name}', s.side, [s], stance: from.stance);
    squads.add(q);
    return q;
  }

  static const joinRange = 6000.0;
  Iterable<Squad> joinable(Squad q) => mine.where((o) => o != q && o.pos.dist(q.pos) < joinRange && o.docked == q.docked);

  void join(Squad from, Squad into) {
    for (final s in from.ships) {
      s.squad = into;
      into.ships.add(s);
    }
    from.ships.clear();
    squads.remove(from);
  }

  // ------------------------------------------------------------------ órdenes

  void order(Squad q, Duty duty, {V2? goal, Squad? prey, Squad? ward, String? base}) {
    for (final s in q.ships) {
      s.berth = null;
    }
    q
      ..duty = duty
      ..goal = goal == null ? null : map.sea.nearestSea(goal)
      ..prey = prey
      ..ward = ward
      ..base = base
      ..landing = 0
      ..sorties = 0
      ..stubborn = q.spent;
  }

  /// Los reactores salen contra el blanco del grupo sin esperar a los barcos.
  bool canStrike(Squad q) => !q.docked && (q.duty == Duty.attack || q.duty == Duty.assault) && q.ships.any((s) => s.jets >= 2);
  void airStrike(Squad q) {
    final t = q.duty == Duty.assault ? sitesOf(q.base!).where((s) => s.kind == SiteKind.battery).firstOrNull : q.prey?.lead;
    if (t == null) return;
    q
      ..strikeOn = t
      ..sorties = 2;
  }

  /// Tus puertos, del más cercano al más lejano.
  List<Base> havens(V2 p) => bases.values.where((b) => b.open).toList()..sort((a, b) => a.dock.dist(p).compareTo(b.dock.dist(p)));

  bool holds(String base) => bases[base]!.owner == Owner.auria;

  /// Baterías y radares que aún protegen una base.
  int defences(String base) =>
      sitesOf(base).where((s) => s.side == Side.vorn && (s.kind == SiteKind.battery || s.kind == SiteKind.radar)).length;

  // ------------------------------------------------------------------- puerto

  /// Lo que falta por reparar o cargar en un barco, de 0 (listo) a 1.
  static double wants(Ship s) {
    final c = s.cls;
    double gap(int have, int full) => full == 0 ? 0 : 1 - have / full;
    return math.max(
      1 - s.health,
      math.max(gap(s.asm, c.asm), math.max(gap(s.sam, c.sam), math.max(gap(s.jets, c.jets), gap(s.decoys, c.decoys) * 0.5))),
    );
  }

  /// En el muelle todo se hace solo: primero el casco, después la munición. Se zarpa cuando se quiera.
  void _refit(Ship s, double dt, {required double Function(double cost) pay}) {
    s
      ..fire = 0
      ..flood = 0;
    for (final k in ShipSystem.values) {
      s.systems[k] = math.min(1, s.systems[k]! + dt / 900);
    }
    if (s.hull < s.maxHull) {
      final heal = math.min(s.maxHull - s.hull, dt * 0.06);
      s.hull += heal * (0.25 + 0.75 * pay(heal * 0.15));
    }
    double chance(double seconds) => dt / seconds;
    if (s.asm < s.cls.asm && rng.nextDouble() < chance(60) && pay(1) == 1) s.asm++;
    if (s.sam < s.cls.sam && rng.nextDouble() < chance(28) && pay(0.3) == 1) s.sam++;
    if (s.jets + s.away < s.cls.jets && rng.nextDouble() < chance(160) && pay(4) == 1) s.jets++;
    if (s.helis + s.awayHelis < s.cls.helis && rng.nextDouble() < chance(200) && pay(3) == 1) s.helis++;
    if (s.decoys < s.cls.decoys && rng.nextDouble() < chance(60)) s.decoys++;
  }

  static const prices = {'frigate': 90, 'destroyer': 150};
  static const _names = ['Alisio', 'Bitácora', 'Galerna', 'Rompiente', 'Lucero', 'Estela', 'Barlovento', 'Cabo Norte'];
  static const _officers = [
    'Cdte. Lucía Ferrán',
    'Cap. Iker Zabala',
    'Cdte. Samira Azad',
    'Cap. Bruno Leal',
    'Cdte. Aitana Rey',
    'Cap. Omar Nasser',
    'Cdte. Greta Lind',
    'Cap. Diego Sanz',
  ];

  bool canCommission(String cls) => fleetShips.length < fleetLimit && supplies >= prices[cls]!;

  /// Entra en servicio un barco nuevo, amarrado en [base].
  Ship commission(String cls, String base, {bool free = false}) {
    if (!free) supplies -= prices[cls]!;
    final n = flags.where((f) => f.startsWith('alta')).length;
    flags.add('alta$n');
    final b = bases[base]!,
        s = Ship(
          _names[n % _names.length],
          shipClass(cls),
          b.dock,
          heading: 1.2,
          officer: Officer(_officers[n % _officers.length], Perk.values[(n * 3 + 1) % Perk.values.length]),
        )..berth = base;
    ships.add(s);
    final here = mine.where((q) => q.docked && q.base == base).firstOrNull;
    if (here == null) {
      squads.add(Squad(nextId++, 'Grupo ${s.name}', Side.auria, [s])..base = base);
    } else {
      s.squad = here;
      here.ships.add(s);
    }
    say(Tone.good, 'El ${s.name} entra en servicio en ${b.def.name}. Lo manda ${s.officer!.name}.', at: b.dock);
    return s;
  }

  // ------------------------------------------------------------ lo que ocurre

  @override
  V2 dock(String base) => bases[base]!.dock;

  @override
  Iterable<(V2, double)> watchers(Side by) sync* {
    for (final b in bases.values) {
      if (b.side == by) yield (b.pos, 5200);
    }
    for (final s in sites) {
      if (s.alive && s.side == by && s.kind == SiteKind.radar) yield (s.pos, Site.radarRange);
      if (s.alive && s.side == by && s.kind == SiteKind.battery) yield (s.pos, Site.eyes);
    }
    for (final q in squads) {
      if (q.side == Side.auria && by == Side.auria && q.merchant && q.alive) yield (q.pos, 3600);
    }
    if (by == Side.auria && time < intelUntil) yield (map.size * 0.5, 1e6);
  }

  String _the(Squad q) => q.ships.length == 1 ? 'el ${q.ships.first.name}' : q.name;

  /// La voz de un comandante de [q].
  void _voice(Squad q, String text, {Tone tone = Tone.radio, V2? at, Ship? from}) {
    final s = from ?? q.ships.where((s) => s.officer != null).firstOrNull;
    say(tone, text, at: at ?? s?.pos, who: s?.officer?.name);
  }

  Squad? _closest(V2 p) {
    Squad? best;
    for (final q in mine) {
      if (best == null || q.pos.dist(p) < best.pos.dist(p)) best = q;
    }
    return best;
  }

  final Map<Object, double> _said = {};

  /// Una misma noticia no se repite en [every] segundos.
  bool _once(Object key, double every) {
    if (time - (_said[key] ?? -1e9) < every) return false;
    _said[key] = time;
    return true;
  }

  @override
  void onContact(Side by, Ship s, {required bool firm}) {
    if (by != Side.auria || !_once((s.squad.id, firm), 1500)) return;
    final q = _closest(s.pos), at = trackOf(by, s)?.pos ?? s.pos;
    if (q == null || q.pos.dist(at) > 30000) return;
    final km = (q.pos.dist(at) / Scale.perKm).round();
    if (!firm) {
      _voice(q, 'Oímos un radar de Vorn hacia allí, a unos $km km.', at: at);
    } else if (s.squad.merchant) {
      _voice(q, 'Convoy de Vorn a la vista, a $km km.', at: at);
    } else {
      _voice(
        q,
        '${s.squad.name} a la vista: ${s.squad.ships.length == 1 ? 'un barco' : '${s.squad.ships.length} barcos'}, a $km km.',
        at: at,
        tone: Tone.alert,
      );
    }
  }

  @override
  void onMissiles(Side target, Missile m) {
    if (target != Side.auria || m.target is! Ship) return;
    final s = m.target as Ship;
    if (!_once((s.squad.id, 'vampiro'), 60)) return;
    final secs = (m.pos.dist(s.pos) / Missile.speed).round();
    say(Tone.alert, 'Misiles hacia el ${s.name}. Impacto en $secs segundos.', at: s.pos, who: s.officer?.name);
  }

  @override
  void onHit(Ship s, ShipSystem sys) {
    if (s.side != Side.auria || !s.alive || !_once((s, 'hit'), 20)) return;
    if (!s.warship) {
      say(Tone.bad, 'Han alcanzado al ${s.name}.', at: s.pos);
      return;
    }
    train([s], 6);
    say(Tone.bad, 'Nos han alcanzado. ${sys.label} al ${(s.sys(sys) * 100).round()} %.', at: s.pos, who: s.officer?.name);
  }

  @override
  void onSunk(Ship s, Ship? by) {
    final q = s.squad;
    q.ships.remove(s);
    if (s.side == Side.auria) {
      if (s.warship) {
        say(Tone.bad, 'El ${s.name} se hunde. ${s.cls.crew ~/ 2} supervivientes en el agua.', at: s.pos);
        feat(Feat(FeatKind.lost, 'Hemos perdido el ${s.name}', '${s.cls.crew ~/ 2} supervivientes en el agua', at: s.pos, ship: s));
        credit(mando: -6);
        if (fleetShips.isEmpty) later(1, _relief);
      } else {
        say(Tone.bad, 'Vorn ha hundido el ${s.name}, con ${s.cargo}.', at: s.pos);
        credit(pueblo: -3, mando: -2);
      }
    } else if (s.side == Side.vorn) {
      if (by?.side == Side.auria || (by == null && _closest(s.pos) != null && _closest(s.pos)!.pos.dist(s.pos) < 25000)) {
        final who = by?.squad ?? _closest(s.pos);
        say(Tone.good, '${s.name} hundido.', at: s.pos, who: who?.lead?.officer?.name);
        if (by?.side == Side.auria) by!.log.add('Hundió ${s.name} (${s.cls.type.toLowerCase()}).');
        final loot = s.warship ? 10 : 0;
        feat(Feat(FeatKind.sunk, '${s.name} hundido', s.cls.type, at: s.pos, ship: s, gains: (supplies: loot, mando: 2, pueblo: 0)));
        credit(mando: 2, renown: s.cls.hull / 4, supplies: loot.toDouble());
        train(by == null ? const [] : [by], 45);
        reward(who, 15);
        Guide.onSunk(this, s, by);
      }
    }
    if (q.ships.isEmpty) _disband(q);
  }

  void _disband(Squad q) {
    squads.remove(q);
    board.onGone(q);
  }

  /// Nadie se queda sin barco: el Ministerio manda otro, y lo cobra en confianza.
  void _relief() {
    credit(mando: -12);
    supplies = math.max(supplies, 95);
    say(Tone.info, 'Te recogen del agua. En Fuyaira te espera otro barco, y nadie en el muelle te mira.', at: bases['fuyaira']!.dock);
    commission('frigate', 'fuyaira', free: true);
  }

  @override
  void onSiteDown(Site s, Side by) {
    if (by != Side.auria) return;
    final name = bases[s.base]!.def.name;
    say(Tone.good, '${s.kind.label} de $name destruid${s.kind == SiteKind.depot ? 'o' : 'a'}.', at: s.pos);
    credit(renown: 12);
    reward(_closest(s.pos), 12);
    if (defences(s.base) == 0) say(Tone.radio, '$name ya no puede defenderse. Acercaos al muelle y desembarcad.', at: s.pos);
  }

  @override
  void onLanded(Squad q, String base) {
    final b = bases[base]!, mineNow = q.side == Side.auria;
    b
      ..owner = mineNow ? (base == 'dubai' ? Owner.siege : Owner.auria) : Owner.vorn
      ..supply = 60;
    for (final s in sites.where((s) => s.base == base && s.kind != SiteKind.port)) {
      s
        ..side = q.side
        ..hull = s.maxHull * 0.5
        ..missiles = 2;
    }
    q
      ..duty = Duty.dock
      ..landing = 0;
    if (mineNow) {
      say(Tone.good, '${b.def.name}, liberada. ${b.def.freed}', at: b.pos);
      feat(Feat(FeatKind.freed, '${b.def.name}, liberada', b.def.freed, at: b.pos, gains: (supplies: 40, mando: 6, pueblo: 8)));
      credit(mando: 6, pueblo: 8, supplies: 40, renown: 90);
      reward(q, 70);
      for (final s in q.ships) {
        s.log.add('Liberó ${b.def.name}.');
      }
      if (base == 'bandar' && flags.add('libre')) {
        say(
          Tone.good,
          liberation(people: pueblo >= 60, ministry: mando >= 50),
          at: b.pos,
        );
      }
    } else {
      say(Tone.bad, 'Vorn ha vuelto a tomar ${b.def.name}.', at: b.pos);
      credit(mando: -6, pueblo: -6);
    }
    board.refresh();
  }

  @override
  void onDocked(Squad q) {
    final id = q.base;
    if (id == null) {
      if (q.side == Side.civil || q.merchant) _leave(q);
      q.duty = Duty.hold;
      return;
    }
    final b = bases[id]!;
    if (q.merchant) {
      if (q.side == Side.auria && id == 'dubai') {
        final n = q.ships.where((s) => !s.warship).length;
        reserves = math.min(maxReserves, reserves + 0.45 * n);
        say(Tone.good, 'El convoy entra en Dubái. Las grúas no han parado de aplaudir con los focos.', at: b.pos);
        credit(pueblo: 5, mando: 3);
      } else if (q.side == Side.vorn && b.owner == Owner.vorn) {
        b.supply = math.min(100, b.supply + 40);
      }
      _leave(q);
      return;
    }
    if (b.side != q.side || b.owner == Owner.siege) {
      q.duty = Duty.hold;
      return;
    }
    for (final s in q.ships) {
      if (s.pos.dist(b.dock) > 2600) continue;
      s
        ..berth = id
        ..route = []
        ..guide = null
        ..radarOn = false
        ..doing = 'En el muelle';
    }
    if (q.docked) {
      q.duty = Duty.hold;
      if (q.side == Side.auria) _voice(q, 'Amarrados en ${b.def.name}. Empiezan las reparaciones y la carga.');
    }
  }

  /// Un grupo termina su viaje y sale del mundo.
  void _leave(Squad q) {
    ships.removeWhere(q.ships.contains);
    squads.remove(q);
    board.onArrived(q);
  }

  @override
  void onLost(Squad q) {
    if (q.side == Side.auria) _voice(q, 'Ya no los tenemos. Quedamos a la espera de órdenes.');
  }

  /// Un mercante enemigo sin escolta se rinde: se aborda, no se hunde.
  void _board(Squad q) {
    final prey = q.prey;
    if (q.duty != Duty.attack || prey == null || !prey.alive || prey.ships.any((s) => s.warship)) return;
    if (!q.ships.any((s) => prey.ships.any((p) => p.pos.dist(s.pos) < 1500))) return;
    final n = prey.ships.length;
    feat(Feat(FeatKind.prize, 'Convoy apresado', prey.ships.first.cargo, at: q.pos, gains: (supplies: 22 * n, mando: 3, pueblo: 0)));
    credit(supplies: 22.0 * n, mando: 3, renown: 25);
    reward(q, 20);
    _voice(
      q,
      'El convoy para máquinas y arría la bandera. ${prey.ships.first.cargo[0].toUpperCase()}${prey.ships.first.cargo.substring(1)}: ${22 * n} de suministros.',
      tone: Tone.good,
    );
    for (final s in prey.ships) {
      s.side = Side.civil;
    }
    final free = Squad(nextId++, 'Presa', Side.civil, [...prey.ships])
      ..duty = Duty.dock
      ..base = 'fuyaira';
    prey.ships.clear();
    squads
      ..remove(prey)
      ..add(free);
    board.onCaptured(prey);
    q.duty = Duty.hold;
  }

  // -------------------------------------------------------------------- pulso

  @override
  void think(double dt) {
    super.think(dt);
    if ((_slowT += dt) < 5) return;
    final d = _slowT;
    _slowT = 0;
    final day = d / Scale.hour / 24;
    for (final b in bases.values) {
      if (b.owner == Owner.vorn) b.supply = math.max(0, b.supply - 26 * day);
      if (b.owner != Owner.siege) _rebuild(b, d);
    }
    for (final s in ships) {
      if (s.berth case final id?) {
        final b = bases[id]!;
        _refit(
          s,
          d,
          pay: s.side == Side.auria
              ? (c) => supplies < c ? 0 : _spend(() => supplies -= c)
              : (c) => b.supply < 8 ? 0 : _spend(() => b.supply -= c * 0.12),
        );
      }
    }
    reserves = math.max(0, reserves - day);
    if (reserves == 0) {
      credit(pueblo: -24 * day);
      if (_once('hambre', 6 * Scale.hour)) {
        say(Tone.bad, 'Dubái no tiene comida. Hay colas de noche en los muelles vacíos.', at: bases['dubai']!.pos);
      }
    }
    // Envío del Ministerio, según lo que confíe en ti.
    credit(supplies: (20 + mando * 0.7) * day);
    for (final q in [...mine]) {
      _board(q);
    }
    for (final q in mine) {
      if (q.docked || q.stubborn || !q.spent || q.duty == Duty.dock || q.threat is! Ship || q.threatDist > 20000) continue;
      if (q.duty == Duty.assault && defences(q.base!) == 0 && q.threatDist > 9000) continue; // ya solo falta desembarcar
      final haven = havens(q.pos).first;
      final dry = q.ships.every((s) => s.asm == 0);
      order(q, Duty.dock, base: haven.def.id);
      q.stubborn = false;
      _voice(
        q,
        '${dry ? 'Sin misiles antibuque' : 'Estamos muy tocados'}. Rompemos el contacto y volvemos a ${haven.def.name}.',
        tone: Tone.alert,
      );
    }
    staff.think(d);
    board.think(d);
    if (squads.where((q) => q.side == Side.civil).length < 6) traffic(1);
    _story();
  }

  double _spend(void Function() f) {
    f();
    return 1;
  }

  void _rebuild(Base b, double dt) {
    if (b.supply < 30 && b.owner == Owner.vorn) return;
    final down = sites.where((s) => s.base == b.def.id && !s.alive && s.side == b.side).firstOrNull;
    if (down == null || ships.any((s) => s.alive && s.side == Combat.foeOf(b.side) && s.pos.dist(b.pos) < 16000)) return;
    if ((b._build += dt) < 7 * Scale.hour) return;
    b._build = 0;
    down
      ..hull = down.maxHull * 0.7
      ..missiles = 2;
    if (b.side == Side.vorn && _once((b, 'obra'), 100)) {
      say(Tone.info, 'Vorn ha reparado ${down.kind.label.toLowerCase()} en ${b.def.name}.', at: down.pos);
    }
  }

  // ------------------------------------------------------------------ tráfico

  static const _merchants = [
    'Ibn Battuta',
    'Perla de Omán',
    'Santa Rita',
    'Oriental Grace',
    'Karpathos',
    'Mar de Aral',
    'Nordlys',
    'Al Dana',
    'Tres Hermanos',
    'Hai Long',
  ];
  static const _cargoes = ['cemento', 'fruta', 'contenedores vacíos', 'sal', 'chatarra', 'madera'];

  /// Rutas neutrales: van de puerto a puerto y al salir del mundo entra otro.
  void traffic([int count = 6]) {
    final p = map.lonLat;
    final ports = [p(57.95, 24.95), p(57.7, 25.55), p(56.47, 25.22), p(55.15, 25.42), p(54.62, 25.30), p(54.75, 26.42), p(54.45, 25.95)];
    for (var i = 0; i < count; i++) {
      final a = rng.nextInt(ports.length), b = (a + 1 + rng.nextInt(ports.length - 1)) % ports.length;
      final from = map.sea.nearestSea(ports[a]), to = map.sea.nearestSea(ports[b]);
      final route = map.sea.path(from, to);
      if (route.isEmpty) continue;
      // Los primeros ya están a medio camino.
      final at = count > 1 ? from.toward(route.first, from.dist(route.first) * rng.nextDouble()) : from;
      final name = _merchants[nextId % _merchants.length];
      final s = Ship(
        name,
        freighter,
        map.sea.nearestSea(at),
        side: Side.civil,
        heading: (route.first - from).angle,
        cargo: _cargoes[nextId % _cargoes.length],
      );
      raise(name, Side.civil, [s])
        ..duty = Duty.dock
        ..goal = to;
    }
  }

  // ----------------------------------------------------------------- historia

  void ring(String id) {
    if (!flags.add('call:$id')) return;
    call = calls[id];
    _callUntil = time + call!.hours * Scale.hour;
    say(Tone.radio, 'Llamada: ${call!.title}. Esperan respuesta.');
  }

  void _story() {
    if (call != null) {
      if (time > _callUntil) answer(call!.choices.last);
      return;
    }
    final lead = mine.firstOrNull?.pos;
    if (lead == null) return;
    if (lead.dist(map.start) > 3500 || hours > 10) ring('ludmila');
    if (flags.contains('náufragos')) ring('dorsk');
    if (mine.any((q) => q.pos.dist(bases['bandar']!.pos) < 26000) && !holds('bandar')) ring('bombardeo');
  }

  void answer(Choice c) {
    call = null;
    credit(mando: c.mando.toDouble(), pueblo: c.pueblo.toDouble(), supplies: c.supplies.toDouble());
    if (c.flag.isNotEmpty) flags.add(c.flag);
    say(Tone.radio, c.result);
    switch (c.flag) {
      case 'rescate':
        final q = mine.first, at = map.sea.nearestSea(map.lonLat(56.72, 25.42));
        final quest = board.rescue('El Ludmila', at, 'veintiséis tripulantes');
        final wreck = raise('Ludmila', Side.civil, [Ship('Ludmila', freighter, at, heading: 2.2, cargo: 'grano')..fire = 0.5]);
        wreck.duty = Duty.hold;
        order(q, Duty.go, goal: quest.at);
        staff.alarm(at);
      case 'interrogatorio':
        intelUntil = time + 24 * Scale.hour;
      case 'desertor':
        final west = sites.where((s) => s.base == 'bandar' && s.kind == SiteKind.battery).firstOrNull;
        if (west != null) west.missiles = 0;
        west?.cool = 1e9;
      case 'bombardeo':
        final depot = sites.where((s) => s.base == 'bandar' && s.kind == SiteKind.depot).firstOrNull;
        if (depot != null && depot.alive) hit(depot, 999, mine.first.lead, depot.pos);
        bases['bandar']!.supply = 25;
    }
  }

  // ----------------------------------------------------------------- el pulso

  /// Cuánto conviene frenar el reloj: 0 calma, 1 enemigo cerca, 2 combate, 3 misiles contra ti.
  int get danger {
    if (missiles.any((m) => m.side == Side.vorn && m.known && !m.lost && m.target.side == Side.auria)) return 3;
    if (mine.any((q) => !q.docked && time < q.hotUntil)) return 2;
    if (mine.any((q) => !q.docked && q.threat is Ship && q.threatDist < 13000)) return 1;
    return 0;
  }

  // ----------------------------------------------------------------- guardado

  static const version = 4;

  String encode() => jsonEncode({
    'v': version, 'time': time, 'next': nextId, 'me': [mando, pueblo, supplies, renown, reserves, intelUntil], //
    'flags': flags.toList(), 'call': call?.id, 'until': _callUntil,
    'bases': {
      for (final b in bases.values) b.def.id: [b.owner.name, b.supply],
    },
    'sites': [
      for (final s in sites) [s.side.name, s.hull, s.missiles, s.cool],
    ],
    'squads': [for (final q in squads) q.toJson()],
    'staff': staff.toJson(),
    'board': board.toJson(),
    'notes': [
      for (final n in notes.skip(math.max(0, notes.length - 25))) [n.time, n.tone.name, n.text, n.at?.x, n.at?.y, n.who],
    ],
  });

  /// Nulo si no hay partida, o es de otra versión.
  static World? decode(Theater map, String? raw, {int seed = 11}) {
    if (raw == null) return null;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      if (j['v'] != version) return null;
      double d(dynamic v) => (v as num).toDouble();
      final w = World(map, seed: seed, empty: true)
        ..time = d(j['time'])
        ..nextId = j['next']
        ..flags.addAll(List<String>.from(j['flags']))
        ..call = j['call'] == null ? null : calls[j['call']]
        .._callUntil = d(j['until']);
      final [mando, pueblo, supplies, renown, reserves, intel] = [for (final v in j['me']) d(v)];
      w
        ..mando = mando
        ..pueblo = pueblo
        ..supplies = supplies
        ..renown = renown
        ..reserves = reserves
        ..intelUntil = intel;
      for (final MapEntry(:key, :value) in (j['bases'] as Map<String, dynamic>).entries) {
        w.bases[key]!
          ..owner = Owner.values.byName(value[0])
          ..supply = d(value[1]);
      }
      for (final (i, s) in (j['sites'] as List).indexed) {
        w.sites[i]
          ..side = Side.values.byName(s[0])
          ..hull = d(s[1])
          ..missiles = s[2]
          ..cool = d(s[3]);
      }
      final read = [for (final q in j['squads']) Squad.read(q)];
      Squad? find(int? id) => id == null ? null : read.map((r) => r.$1).where((q) => q.id == id).firstOrNull;
      for (final (q, prey, ward) in read) {
        q
          ..prey = find(prey)
          ..ward = find(ward);
        w.squads.add(q);
        w.ships.addAll(q.ships);
      }
      w.staff.restore(j['staff']);
      w.board.restore(j['board'], find);
      for (final n in j['notes']) {
        w.notes.add(Note(d(n[0]), Tone.values.byName(n[1]), n[2], at: n[3] == null ? null : V2(d(n[3]), d(n[4])), who: n[5]));
      }
      return w;
    } catch (_) {
      return null;
    }
  }

  String describe(Squad q) => switch (q.duty) {
    _ when q.docked => 'En ${bases[q.ships.first.berth]!.def.name}',
    Duty.hold => 'A la espera de órdenes',
    Duty.go => 'En ruta',
    Duty.patrol => 'De patrulla',
    Duty.attack => q.prey == null ? 'Atacando' : 'Contra ${_the(q.prey!)}',
    Duty.assault => q.landing > 0 ? 'Desembarcando en ${bases[q.base]!.def.name}' : 'Asalto a ${bases[q.base]!.def.name}',
    Duty.escort => 'Escoltando ${q.ward == null ? '' : _the(q.ward!)}',
    Duty.dock => 'Rumbo a ${q.base == null ? 'puerto' : bases[q.base]!.def.name}',
    Duty.retire => 'En retirada',
  };
}
