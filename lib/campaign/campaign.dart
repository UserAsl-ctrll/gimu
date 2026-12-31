import 'dart:convert';
import 'dart:math' as math;

import '../sim/battle.dart';
import '../sim/scenario.dart';
import '../sim/specs.dart';
import '../sim/theater.dart';
import '../sim/units.dart';
import '../sim/v2.dart';
import 'bases.dart';
import 'story.dart';
import 'war.dart';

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
  hull('Casco', 2, 0.5),
  asm('Misiles antibuque', 3, 0.2),
  sam('Misiles antiaéreos', 1, 0.1),
  jets('Aviones', 8, 0.5);

  const Supply(this.label, this.cost, this.hours);
  final String label;

  /// Coste por lote (casco: 10 puntos; resto: 1 unidad).
  final int cost;

  /// Horas de muelle por lote. Los barcos se atienden a la vez que corre la guerra.
  final double hours;
}

/// Resumen de un combate para la pantalla de resultados.
class Report {
  Report(this.brief, this.outcome, this.lines, this.mando, this.pueblo, this.supplies);
  final Brief brief;
  final Outcome outcome;
  final List<(String, bool)> lines;
  final int mando, pueblo, supplies;
}

/// Estado de la partida. `mando`: confianza de tus superiores (da suministros).
/// `pueblo`: lo que la gente del Estrecho piensa de ti (cambia el final).
class Campaign {
  Campaign(
    Theater map, {
    this.mando = 55,
    this.pueblo = 50,
    this.supplies = 40,
    this.civil = 0,
    this.victories = 0,
    Set<int>? done,
    Set<String>? flags,
    List<FleetShip>? fleet,
    War? war,
  }) : done = done ?? {},
       flags = flags ?? {},
       fleet = fleet ?? _startingFleet(),
       war = war ?? War(map);

  factory Campaign.fromJson(Theater map, Map<String, dynamic> j) => Campaign(
    map,
    mando: j['mando'],
    pueblo: j['pueblo'],
    supplies: j['supplies'],
    civil: (j['civil'] as num).toDouble(),
    victories: j['victories'],
    done: Set<int>.from(j['done']),
    flags: Set<String>.from(j['flags']),
    fleet: [for (final s in j['fleet']) FleetShip.fromJson(s)],
    war: War.fromJson(map, j['war']),
  );

  static List<FleetShip> _startingFleet() => [
    FleetShip(id: 'albor', name: 'Albor', classId: 'carrier', captain: 'Cap. Teo Marchetti', trait: Trait.engineer),
    FleetShip(id: 'centinela', name: 'Centinela', classId: 'destroyer', captain: 'Cap. Noor Haddad', trait: Trait.shield),
    FleetShip(id: 'marea', name: 'Marea', classId: 'frigate', captain: 'Cdte. Inés Roldán', trait: Trait.hunter),
  ];

  int mando, pueblo, supplies, victories;
  double civil;

  /// Capítulos de la historia ya decididos.
  final Set<int> done;
  final Set<String> flags;
  final List<FleetShip> fleet;
  final War war;

  Iterable<FleetShip> get active => fleet.where((s) => !s.lost);

  Map<String, dynamic> toJson() => {
    'v': 2, 'mando': mando, 'pueblo': pueblo, 'supplies': supplies, 'civil': civil, 'victories': victories, //
    'done': done.toList(), 'flags': flags.toList(), 'fleet': [for (final s in fleet) s.toJson()], 'war': war.toJson(),
  };

  String encode() => jsonEncode(toJson());

  static Campaign? decode(Theater map, String? raw) {
    if (raw == null) return null;
    try {
      return Campaign.fromJson(map, jsonDecode(raw));
    } catch (_) {
      return null; // partida ilegible o de otra versión: se empieza de nuevo
    }
  }

  // ----------------------------------------------------------------- historia

  static const _last = 2;

  /// Capítulo que toca contar ahora, si hay alguno.
  int? get chapter {
    if (!done.contains(0)) return 0;
    if (victories > 0 && !done.contains(1)) return 1;
    if (war.contact?.base?.def.id == 'bandar' && !done.contains(_last)) return _last;
    return null;
  }

  void choose(int chapter, Choice c) {
    done.add(chapter);
    mando = (mando + c.mando).clamp(0, 100);
    pueblo = (pueblo + c.pueblo).clamp(0, 100);
    supplies = math.max(0, supplies + c.supplies);
    if (c.flag != null) flags.add(c.flag!);
    if (c.flag == 'rescate') war.reveal();
    if (c.flag == 'interrogatorio') war.intelUntil = war.hours + 24;
    if (c.flag == 'bombardeo') {
      final b = war.bases['bandar']!;
      war.contact?.foes.removeWhere(b.guard.contains);
      b.guard.clear();
      b.supply = math.min(b.supply, 55);
    }
  }

  // ------------------------------------------------------------------ la guerra

  /// Avanza el mapa y cuenta los convoyes de grano que han llegado o caído.
  void advance(double hours) {
    final from = war.hours;
    war.advance(hours);
    supplies += (war.hours ~/ shipmentEvery - from ~/ shipmentEvery) * shipment;
    // Amarrados en puerto propio, las dotaciones reparan sin gastar suministros.
    if (war.bases[war.docked]?.owner == Owner.auria) {
      for (final s in active) {
        s.hull = math.min(s.cls.hull, s.hull + s.cls.hull * freeRepair * (war.hours - from));
      }
    }
    _countGrain();
  }

  /// Envío periódico del Ministerio: depende de lo que confíe en ti.
  static const shipmentEvery = 12;
  int get shipment => 6 + mando ~/ 4;

  /// Parte del casco que recupera por hora un barco amarrado.
  static const freeRepair = 0.02;

  void _countGrain() {
    for (final arrived in war.grain) {
      mando = (mando + (arrived ? 4 : -4)).clamp(0, 100);
      pueblo = (pueblo + (arrived ? 6 : -6)).clamp(0, 100);
      if (arrived) supplies += 20;
    }
    war.grain.clear();
  }

  static const captured = 25;

  void captureConvoy() {
    war.takeConvoy();
    supplies += captured;
  }

  void sinkConvoy() {
    war.sinkConvoy();
    mando = math.min(100, mando + 3);
    pueblo = math.max(0, pueblo - 5);
  }

  /// Qué conviene hacer ahora, en una frase.
  String get next {
    bool free(String id) => war.bases[id]!.owner == Owner.auria;
    if (war.reserves < 2.5 && war.grainReady) return 'Dubái se queda sin comida. Envía el convoy de grano y dale escolta.';
    if (victories == 0) return 'Una patrulla de Vorn guarda la bocana. Acércate en silencio, o ve directo a Jasab.';
    if (!free('jasab')) return 'Libera Jasab: tendrás un puerto en mitad del Estrecho.';
    if (!free('larak')) return 'Destruye el radar de Larak y Vorn dejará de verte venir.';
    if (!free('bandar')) return 'Corta los convoyes de Vorn para debilitar Bandar Abbas, y después libérala.';
    return 'El Estrecho está abierto.';
  }

  Brief briefOf(Contact c) => switch (c.kind) {
    ContactKind.base => briefs[c.base!.def.id]!,
    ContactKind.convoy => briefs['convoy']!,
    ContactKind.group => briefs[c.escort ? 'escolta' : 'mar']!,
  };

  Battle startBattle(Contact c, {int? seed}) {
    final map = war.map, b = c.base;
    final region = b == null ? map.nearest(war.pos) : map.regions[b.def.id]!;
    final battle = buildBattle(
      Engagement(
        region: region,
        foes: c.foes,
        place: b?.def.name,
        landing: b?.def.landing ?? false,
        supply: b?.supply ?? 100,
        approach: map.bearing(region, war.pos),
        alerted: c.spotted || c.kind == ContactKind.convoy,
        intel: war.hours < war.intelUntil,
        defector: b?.def.id == 'bandar' && flags.contains('desertor'),
        shelled: b?.def.id == 'bandar' && flags.contains('bombardeo'),
      ),
      [for (final s in active) s.deploy()],
      map.field,
      seed: seed ?? DateTime.now().millisecondsSinceEpoch & 0xffffff,
    );
    // Si no os han descubierto, todavía podéis pasar de largo.
    return battle..engaged = c.spotted;
  }

  // -------------------------------------------------------------- suministros

  int missing(FleetShip s, Supply k) => switch (k) {
    Supply.hull => ((s.cls.hull - s.hull) / 10).ceil(),
    Supply.asm => s.cls.asm - s.asm,
    Supply.sam => s.cls.sam - s.sam,
    Supply.jets => s.cls.jets - s.jets,
  };

  /// Horas de trabajo pendientes en el muelle. Se cumplen al zarpar.
  double dockHours = 0;

  void leavePort() {
    war.wait(dockHours);
    dockHours = 0;
    _countGrain();
  }

  bool buy(FleetShip s, Supply k, [int n = 1]) {
    n = math.min(n, math.min(missing(s, k), supplies ~/ k.cost));
    if (n <= 0) return false;
    supplies -= n * k.cost;
    dockHours += n * k.hours;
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

  Report finish(Contact c, Battle b) {
    final won = b.outcome == Outcome.victory;
    final brief = briefOf(c), atBase = c.kind == ContactKind.base;
    var dm = won ? (atBase ? 5 : 3) : -10, dp = c.escort && won ? 5 : 0;
    final lines = <(String, bool)>[];
    for (final o in b.objectives) {
      final ok = o.done(b);
      lines.add((o.label, ok));
      if (!o.primary && won) dm += ok ? 1 : 0;
    }
    civil += b.civilDamage;
    if (b.sites.any((s) => s.kind == SiteKind.port)) {
      dp = b.civilDamage < 20 ? (won ? 8 : 0) : -(b.civilDamage / 5).round().clamp(4, 35);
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
      f.log.add('${brief.title}: ${s.alive ? (deeds.isEmpty ? 'sin novedad' : deeds.join(', ')) : 'hundido en combate'}.');
      if (!s.alive) {
        lines.add(('${s.name} hundido', false));
        dm -= 8;
      }
    }
    mando = (mando + dm).clamp(0, 100);
    pueblo = (pueblo + dp).clamp(0, 100);
    // Un puerto liberado trae sus almacenes; en la mar solo queda lo que flota.
    final gain = !won ? 0 : (c.kind == ContactKind.convoy ? captured : (atBase ? 30 : 12) + (mando * (atBase ? 0.4 : 0.2)).round());
    supplies += gain;
    if (won) victories++;
    war.settle(
      c,
      won: won,
      alive: {
        for (final s in b.ships)
          if (s.side == Side.vorn && s.hull > 0) s.name: (s.hull, s.asm),
      },
    );
    return Report(brief, b.outcome, lines, dm, dp, gain);
  }

  /// Sin portaaviones no hay campaña.
  bool get sunk => fleet.any((s) => s.classId == 'carrier' && s.lost);
  bool get finished => sunk || war.starved || war.liberated;

  Ending get ending {
    if (sunk) return defeatText;
    if (war.starved) return starvedText;
    if (pueblo >= 60 && mando >= 50) return endings[0];
    if (pueblo >= 60) return endings[1];
    if (mando >= 50) return endings[2];
    return endings[3];
  }
}
