import '../sim/specs.dart';
import '../sim/squad.dart';
import '../sim/theater.dart';
import '../sim/units.dart';
import '../sim/v2.dart';
import 'bases.dart';
import 'world.dart';

enum QuestKind {
  free('Liberar'),
  escort('Escolta'),
  hunt('Caza'),
  capture('Presa'),
  rescue('Rescate'),
  scout('Reconocimiento');

  const QuestKind(this.label);
  final String label;
}

/// Algo que alguien necesita. Sale del estado del mundo y se cumple solo al ocurrir.
class Quest {
  Quest(
    this.kind,
    this.id,
    this.title,
    this.text,
    this.giver, {
    this.supplies = 0,
    this.mando = 0,
    this.pueblo = 0,
    this.until,
    this.at,
    this.base,
    this.squad,
  });

  final QuestKind kind;
  final String id, title, text, giver;
  final double supplies, mando, pueblo;

  /// Hora límite.
  final double? until;
  final V2? at;
  final String? base;
  Squad? squad;
  double work = 0;

  String get prize => [
    if (supplies > 0) '${supplies.round()} suministros',
    if (mando > 0) 'Ministerio +${mando.round()}',
    if (pueblo > 0) 'Pueblo +${pueblo.round()}',
  ].join(' · ');

  Map<String, dynamic> toJson() => {
    'k': kind.name, 'id': id, 't': title, 'x': text, 'g': giver, 's': supplies, 'm': mando, 'p': pueblo, 'u': until, //
    'at': at == null ? null : [at!.x, at!.y], 'b': base, 'q': squad?.id, 'w': work,
  };
  static Quest fromJson(Map<String, dynamic> j, Squad? Function(int?) find) {
    double d(String k) => (j[k] as num).toDouble();
    return Quest(
      QuestKind.values.byName(j['k']),
      j['id'],
      j['t'],
      j['x'],
      j['g'],
      supplies: d('s'),
      mando: d('m'),
      pueblo: d('p'),
      until: j['u'] == null ? null : d('u'),
      at: j['at'] == null ? null : V2((j['at'][0] as num).toDouble(), (j['at'][1] as num).toDouble()),
      base: j['b'],
      squad: find(j['q']),
    )..work = d('w');
  }
}

class Board {
  Board(this.world);
  final World world;
  final List<Quest> quests = [];
  double _grainAt = 11, _nextAt = 8;
  int _n = 0;

  Map<String, dynamic> toJson() => {
    'q': [for (final q in quests) q.toJson()],
    'g': _grainAt,
    'n': _n,
    'a': _nextAt,
    't': tracked,
  };
  void restore(Map<String, dynamic> j, Squad? Function(int?) find) {
    quests.addAll([for (final q in j['q']) Quest.fromJson(q, find)]);
    _grainAt = (j['g'] as num).toDouble();
    _nextAt = (j['a'] as num).toDouble();
    _n = j['n'];
    tracked = j['t'];
  }

  void open() => refresh();

  /// El que se lleva entre manos: el único que ocupa pantalla.
  String? tracked;
  Quest? get current => quests.where((q) => q.id == tracked).firstOrNull ?? quests.firstOrNull;

  /// Dónde se cumple.
  V2 place(Quest q) => q.at ?? rumour(q.squad!);

  static const _plan = ['jasab', 'larak', 'abumusa', 'bandar'];
  static const _why = {
    'jasab': 'Un puerto en mitad del Estrecho para reparar sin volver a Fuyaira. Lo guardan una batería y una lancha.',
    'larak': 'Su radar guía a todas las patrullas. Si cae, Vorn se queda ciego en el centro del Estrecho.',
    'abumusa': 'Por ahí entran los refuerzos de Vorn. Dos baterías en un islote.',
    'bandar': 'El cuartel general. Dos baterías, un radar y el Voivoda. Ve con todo.',
  };

  /// Siempre hay una base por liberar.
  void refresh() {
    quests.removeWhere((q) => q.kind == QuestKind.free && world.holds(q.base!));
    if (quests.any((q) => q.kind == QuestKind.free)) return;
    final next = _plan.where((b) => !world.holds(b)).firstOrNull;
    if (next == null) return;
    final b = world.bases[next]!;
    quests.insert(
      0,
      Quest(
        QuestKind.free,
        'libre:$next',
        'Liberar ${b.def.name}',
        _why[next]!,
        'Alto Mando',
        supplies: 40,
        mando: 6,
        pueblo: 8,
        at: b.pos,
        base: next,
      ),
    );
  }

  Quest rescue(String title, V2 at, String who) {
    final q = Quest(
      QuestKind.rescue,
      'rescate:${_n++}',
      title,
      'Hay $who en el agua o a punto de estarlo. Llega y recógelos.',
      'Canal 16',
      pueblo: 12,
      supplies: 10,
      at: at,
      until: world.time + 9 * Scale.hour,
    );
    quests.add(q);
    return q;
  }

  void _done(Quest q, Squad? by) {
    quests.remove(q);
    if (q.kind != QuestKind.free) {
      world.say(Tone.good, '${q.title}: cumplido. ${q.prize}.', at: by?.pos ?? q.at);
      world.feat(
        Feat(
          FeatKind.quest,
          q.title,
          q.kind.label,
          at: by?.pos ?? q.at,
          gains: (supplies: q.supplies.round(), mando: q.mando.round(), pueblo: q.pueblo.round()),
        ),
      );
      world.credit(mando: q.mando, pueblo: q.pueblo, supplies: q.supplies, renown: 35);
      world.reward(by, 30);
    }
  }

  void _fail(Quest q, String why) {
    quests.remove(q);
    world.say(Tone.bad, '${q.title}: $why', at: q.at ?? q.squad?.pos);
  }

  Quest? _of(Squad s) => quests.where((q) => q.squad == s).firstOrNull;

  void onGone(Squad s) {
    final q = _of(s);
    if (q == null) return;
    q.kind == QuestKind.hunt
        ? _done(q, null)
        : _fail(q, q.kind == QuestKind.escort ? 'el convoy se ha perdido.' : 'ya no hay nada que apresar.');
  }

  void onArrived(Squad s) {
    final q = _of(s);
    if (q == null) return;
    q.kind == QuestKind.escort ? _done(q, world.mine.where((m) => m.ward == s).firstOrNull) : _fail(q, 'ha llegado a puerto.');
  }

  void onCaptured(Squad s) {
    final q = _of(s);
    if (q != null) _done(q, world.mine.where((m) => m.prey == s).firstOrNull);
  }

  void think(double dt) {
    refresh();
    final h = world.hours;
    for (final q in [...quests]) {
      if (q.kind == QuestKind.escort) {
        final c = q.squad!, met = world.mine.any((m) => m.ward == c && m.pos.dist(c.pos) < 5000);
        if (c.duty == Duty.hold && (met || world.time > q.until!)) {
          c.duty = Duty.dock;
          world.say(
            Tone.radio,
            met ? 'Convoy en marcha. Gracias por venir.' : 'No podemos esperar más. Salimos solos.',
            at: c.pos,
            who: 'Patrón del ${c.lead!.name}',
          );
        }
        continue;
      }
      if (q.until case final t? when world.time > t && q.work == 0) {
        _fail(q, 'demasiado tarde.');
        if (q.kind == QuestKind.rescue) world.credit(pueblo: -5);
        continue;
      }
      switch (q.kind) {
        case QuestKind.rescue:
          final s = world.mine.where((m) => !m.docked && m.ships.any((s) => s.pos.dist(q.at!) < 1500)).firstOrNull;
          if (s == null) break;
          if (q.work == 0) world.say(Tone.radio, 'Botes al agua. Los estamos subiendo.', at: q.at, who: s.lead?.officer?.name);
          if ((q.work += dt) < 40) break;
          if (q.title == 'El Ludmila') {
            world.flags.add('náufragos');
            final wreck = world.squads.where((s) => s.name == 'Ludmila').firstOrNull;
            if (wreck?.lead case final ship?) world.hit(ship, 999, null, ship.pos);
          }
          _done(q, s);
        case QuestKind.scout:
          final s =
              world.mine.where((m) => m.ships.any((s) => s.pos.dist(q.at!) < 9500)).firstOrNull ??
              world.flights.where((f) => f.side == Side.auria && f.pos.dist(q.at!) < 5000).firstOrNull?.home.squad;
          if (s != null) _done(q, s);
        default:
      }
    }
    if (h > _grainAt) {
      _grainAt = h + 13;
      _grain();
    }
    if (h > _nextAt) {
      _nextAt = h + 5 + world.rng.nextDouble() * 4;
      if (quests.length < 5) _invent();
    }
  }

  /// El grano sale cada trece horas, vaya alguien con él o no.
  void _grain() {
    final home = world.bases['fuyaira']!, sea = world.map.sea, n = ++_n;
    if (world.squads.any((q) => q.side == Side.auria && q.merchant)) return;
    final c = world.raise('Convoy de grano', Side.auria, [
      for (final (i, name) in const ['Esperanza', 'Trigal', 'Buen Año'].indexed)
        Ship(
          '$name $n',
          freighter,
          sea.nearestSea(home.dock + V2(500 + i * 450, -300)),
          side: Side.auria,
          heading: 0,
          cargo: 'nueve mil toneladas de trigo',
        ),
    ])..base = 'dubai';
    quests.add(
      Quest(
        QuestKind.escort,
        'grano:$n',
        'Grano para Dubái',
        'Tres mercantes cargados en Fuyaira tienen que cruzar el Estrecho. Esperan escolta cuatro horas; después saldrán solos.',
        'Puerto de Dubái',
        supplies: 25,
        mando: 3,
        pueblo: 6,
        squad: c,
        until: world.time + 4 * Scale.hour,
      ),
    );
    world.say(Tone.info, 'Un convoy de grano espera en Fuyaira para cruzar a Dubái. Pide escolta.', at: home.dock);
  }

  void _invent() {
    final w = world, h = w.time;
    final options = <Quest Function()>[
      for (final s in w.squads)
        if (s.side == Side.vorn && _of(s) == null)
          if (s.merchant)
            () => Quest(
              QuestKind.capture,
              'presa:${s.id}',
              'Apresar ${s.name}',
              'Lleva ${s.lead!.cargo} a ${w.bases[s.base]?.def.name ?? 'Vorn'}. Córtale el paso: si no le queda escolta, se rendirá.',
              'Inteligencia naval',
              supplies: 20,
              mando: 4,
              squad: s,
            )
          else if (s.home == null)
            () => Quest(
              QuestKind.hunt,
              'caza:${s.id}',
              'Hundir ${s.name}',
              'Lleva semanas parando mercantes. Son ${s.ships.length} barcos.',
              'Capitanía de Fuyaira',
              supplies: 35,
              mando: 5,
              pueblo: 3,
              squad: s,
            ),
      for (final b in w.bases.values)
        if (b.owner == Owner.vorn)
          () => Quest(
            QuestKind.scout,
            'mirar:${b.def.id}:${_n++}',
            'Fotografiar ${b.def.name}',
            'Acércate a unos cuarenta kilómetros, o manda el helicóptero, y vuelve con fotos de sus defensas.',
            'Inteligencia naval',
            supplies: 15,
            mando: 3,
            at: b.pos,
            base: b.def.id,
            until: h + 16 * Scale.hour,
          ),
      () => rescue(
        const ['Pesquero a la deriva', 'Balsa a la vista', 'Dhow volcado'][_n % 3],
        w.map.sea.nearestSea(w.map.lonLat(55.3 + w.rng.nextDouble() * 1.6, 25.8 + w.rng.nextDouble() * 0.6)),
        const ['once pescadores', 'una familia de Qeshm', 'siete marineros'][_n % 3],
      ),
    ];
    final q = options[w.rng.nextInt(options.length)]();
    if (!quests.contains(q)) quests.add(q);
    w.say(Tone.info, '${q.giver}: ${q.title}.', at: q.at);
  }

  /// La orden que cumple un encargo.
  void assign(Quest q, Squad s) {
    tracked = q.id;
    world.flags.add('sabe:encargo');
    switch (q.kind) {
      case QuestKind.free:
        world.order(s, Duty.assault, base: q.base);
      case QuestKind.escort:
        world.order(s, Duty.escort, ward: q.squad);
      case QuestKind.hunt || QuestKind.capture:
        final seen = world.whereabouts(Side.auria, q.squad!) != null;
        seen ? world.order(s, Duty.attack, prey: q.squad) : world.order(s, Duty.go, goal: rumour(q.squad!));
      case QuestKind.rescue || QuestKind.scout:
        world.order(s, Duty.go, goal: q.kind == QuestKind.scout ? q.at!.toward(s.pos, 8500) : q.at);
    }
  }

  /// Por dónde se dice que anda un grupo que nadie ve.
  V2 rumour(Squad s) => world.whereabouts(Side.auria, s)?.$1 ?? (s.beat.isEmpty ? s.pos : s.beat[s.beatIndex % s.beat.length]);
}
