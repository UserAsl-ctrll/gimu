import 'dart:convert';
import 'dart:math' as math;

import '../sim/battle.dart';
import '../sim/scenario.dart';
import '../sim/specs.dart';
import '../sim/units.dart';
import '../sim/v2.dart';
import 'story.dart';

/// Un barco de tu flota entre operaciones: conserva daños, munición e historial.
class FleetShip {
  FleetShip({
    required this.id,
    required this.name,
    required this.classId,
    required this.captain,
    required this.trait,
    double? hull,
    int? asm,
    int? sam,
    int? jets,
    this.kills = 0,
    this.intercepts = 0,
    this.hits = 0,
    this.lost = false,
    List<String>? log,
  }) : hull = hull ?? shipClass(classId).hull,
       asm = asm ?? shipClass(classId).asm,
       sam = sam ?? shipClass(classId).sam,
       jets = jets ?? shipClass(classId).jets,
       log = log ?? [];

  factory FleetShip.fromJson(Map<String, dynamic> j) => FleetShip(
    id: j['id'],
    name: j['name'],
    classId: j['cls'],
    captain: j['captain'],
    trait: Trait.values.byName(j['trait']),
    hull: (j['hull'] as num).toDouble(),
    asm: j['asm'],
    sam: j['sam'],
    jets: j['jets'],
    kills: j['kills'],
    intercepts: j['intercepts'],
    hits: j['hits'],
    lost: j['lost'],
    log: List<String>.from(j['log']),
  );

  final String id, name, classId, captain;
  final Trait trait;
  double hull;
  int asm, sam, jets, kills, intercepts, hits;
  bool lost;
  final List<String> log;

  ShipClass get cls => shipClass(classId);
  int get veterancy => math.min(3, (kills * 2 + intercepts ~/ 6 + log.length) ~/ 3);

  Map<String, dynamic> toJson() => {
    'id': id, 'name': name, 'cls': classId, 'captain': captain, 'trait': trait.name, 'hull': hull, 'asm': asm, 'sam': sam, //
    'jets': jets, 'kills': kills, 'intercepts': intercepts, 'hits': hits, 'lost': lost, 'log': log,
  };

  Ship deploy() => Ship(
    id: id,
    name: name,
    cls: cls,
    pos: V2.zero,
    hull: hull,
    asm: asm,
    sam: sam,
    jets: jets,
    trait: trait,
    veterancy: veterancy,
    radarOn: false,
  );
}

enum Supply {
  hull('Casco', 3),
  asm('Misiles antibuque', 3),
  sam('Misiles antiaéreos', 1),
  jets('Aviones', 8);

  const Supply(this.label, this.cost);
  final String label;

  /// Coste por lote (casco: 10 puntos; resto: 1 unidad).
  final int cost;
}

/// Resumen de una operación para la pantalla de resultados.
class Report {
  Report(this.outcome, this.lines, this.mando, this.pueblo);
  final Outcome outcome;
  final List<(String, bool)> lines;
  final int mando, pueblo;
}

/// Estado de la partida. `mando`: confianza de tus superiores (da suministros).
/// `pueblo`: lo que la gente del Estrecho piensa de ti (cambia el final).
class Campaign {
  Campaign({
    this.op = 0,
    this.mando = 55,
    this.pueblo = 50,
    this.supplies = 0,
    this.civil = 0,
    Set<String>? flags,
    List<FleetShip>? fleet,
    this.decided = false,
  }) : flags = flags ?? {},
       fleet = fleet ?? _startingFleet();

  factory Campaign.fromJson(Map<String, dynamic> j) => Campaign(
    op: j['op'],
    mando: j['mando'],
    pueblo: j['pueblo'],
    supplies: j['supplies'],
    civil: (j['civil'] as num).toDouble(),
    flags: Set<String>.from(j['flags']),
    fleet: [for (final s in j['fleet']) FleetShip.fromJson(s)],
    decided: j['decided'],
  );

  static List<FleetShip> _startingFleet() => [
    FleetShip(id: 'albor', name: 'Albor', classId: 'carrier', captain: 'Cap. Teo Marchetti', trait: Trait.engineer),
    FleetShip(id: 'centinela', name: 'Centinela', classId: 'destroyer', captain: 'Cap. Noor Haddad', trait: Trait.shield),
    FleetShip(id: 'marea', name: 'Marea', classId: 'frigate', captain: 'Cdte. Inés Roldán', trait: Trait.hunter),
  ];

  int op, mando, pueblo, supplies;
  double civil;

  /// La decisión previa a la operación actual ya está tomada.
  bool decided;
  final Set<String> flags;
  final List<FleetShip> fleet;

  bool get finished => op >= operations.length;
  Iterable<FleetShip> get active => fleet.where((s) => !s.lost);

  Map<String, dynamic> toJson() => {
    'v': 1, 'op': op, 'mando': mando, 'pueblo': pueblo, 'supplies': supplies, 'civil': civil, 'decided': decided, //
    'flags': flags.toList(), 'fleet': [for (final s in fleet) s.toJson()],
  };

  String encode() => jsonEncode(toJson());

  static Campaign? decode(String? raw) {
    if (raw == null) return null;
    try {
      return Campaign.fromJson(jsonDecode(raw));
    } catch (_) {
      return null; // partida ilegible: se empieza de nuevo
    }
  }

  void choose(Choice c) {
    mando = (mando + c.mando).clamp(0, 100);
    pueblo = (pueblo + c.pueblo).clamp(0, 100);
    supplies = math.max(0, supplies + c.supplies);
    if (c.flag != null) flags.add(c.flag!);
    decided = true;
  }

  Battle startBattle({int? seed}) => buildScenario(
    op,
    [for (final s in active) s.deploy()],
    ScenarioFlags(
      alerted: op == 0 && flags.contains('rescate'),
      intel: op == 1 && flags.contains('interrogatorio'),
      defector: op == 2 && flags.contains('desertor'),
      portShelled: op == 2 && flags.contains('bombardeo'),
    ),
    seed: seed ?? DateTime.now().millisecondsSinceEpoch & 0xffffff,
  );

  // -------------------------------------------------------------- suministros

  int missing(FleetShip s, Supply k) => switch (k) {
    Supply.hull => ((s.cls.hull - s.hull) / 10).ceil(),
    Supply.asm => s.cls.asm - s.asm,
    Supply.sam => s.cls.sam - s.sam,
    Supply.jets => s.cls.jets - s.jets,
  };

  bool buy(FleetShip s, Supply k, [int n = 1]) {
    n = math.min(n, math.min(missing(s, k), supplies ~/ k.cost));
    if (n <= 0) return false;
    supplies -= n * k.cost;
    switch (k) {
      case Supply.hull:
        s.hull = math.min(s.cls.hull, s.hull + n * 10);
      case Supply.asm:
        s.asm += n;
      case Supply.sam:
        s.sam += n;
      case Supply.jets:
        s.jets += n;
    }
    return true;
  }

  // --------------------------------------------------------------- resultados

  Report finish(Battle b) {
    final won = b.outcome == Outcome.victory;
    final name = operations[math.min(op, operations.length - 1)].name;
    var dm = won ? 10 : -15, dp = 0;
    final lines = <(String, bool)>[];
    for (final o in b.objectives) {
      final ok = o.done(b);
      lines.add((o.label, ok));
      if (!o.primary && won) dm += ok ? 5 : 0;
    }
    civil += b.civilDamage;
    if (b.sites.any((s) => s.kind == SiteKind.port)) {
      dp = b.civilDamage < 20 ? (won ? 12 : 0) : -(b.civilDamage / 5).round().clamp(4, 35);
      lines.add((b.civilDamage < 20 ? 'La población civil está a salvo' : 'Hay víctimas civiles en el puerto', b.civilDamage < 20));
    }
    for (final s in b.ships.where((s) => s.side == Side.auria)) {
      final f = fleet.firstWhere((f) => f.id == s.id);
      f
        ..hull = math.max(0, s.hull)
        ..asm = s.asm
        ..sam = s.sam
        // Los que siguen en vuelo o rearmándose vuelven a bordo.
        ..jets = s.jets + b.flights.where((x) => x.home == s && !x.isHeli).fold<int>(0, (a, x) => a + x.count) + b.rearming(s)
        ..kills += s.kills
        ..intercepts += s.intercepts
        ..hits += s.hitsTaken
        ..lost = !s.alive;
      final deeds = [
        if (s.kills > 0) '${s.kills} ${s.kills == 1 ? 'hundimiento' : 'hundimientos'}',
        if (s.intercepts > 0) '${s.intercepts} misiles derribados',
        if (s.hitsTaken > 0) '${s.hitsTaken} ${s.hitsTaken == 1 ? 'impacto recibido' : 'impactos recibidos'}',
      ];
      f.log.add('$name: ${s.alive ? (deeds.isEmpty ? 'sin novedad' : deeds.join(', ')) : 'hundido en combate'}.');
      if (!s.alive) {
        lines.add(('${s.name} hundido', false));
        dm -= 8;
      }
    }
    mando = (mando + dm).clamp(0, 100);
    pueblo = (pueblo + dp).clamp(0, 100);
    if (won) {
      op++;
      decided = false;
      supplies += 45 + (mando * 0.7).round();
    } else {
      supplies += 25 + (mando * 0.4).round();
    }
    return Report(b.outcome, lines, dm, dp);
  }

  /// Sin portaaviones no hay campaña.
  bool get over => fleet.any((s) => s.classId == 'carrier' && s.lost);

  Ending get ending {
    if (pueblo >= 60 && mando >= 50) return endings[0];
    if (pueblo >= 60) return endings[1];
    if (mando >= 50) return endings[2];
    return endings[3];
  }
}
