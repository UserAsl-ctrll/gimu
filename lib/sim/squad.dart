import 'dart:math' as math;

import 'combat.dart';
import 'specs.dart';
import 'units.dart';
import 'v2.dart';

/// Lo que se le encarga a un grupo. El cómo lo pone el grupo.
enum Duty { hold, go, patrol, attack, assault, escort, dock, retire }

enum Stance {
  silent('Sigilo', 'Radares apagados. No dispara si no le atacan.'),
  guard('Defensa', 'Radar encendido. Responde a quien os amenace y sigue con lo suyo.'),
  hunt('Caza', 'Radar encendido. Ataca todo barco de Vorn que tenga a tiro.');

  const Stance(this.label, this.info);
  final String label, info;
}

/// Barcos que navegan y luchan como uno solo.
class Squad {
  Squad(this.id, this.name, this.side, this.ships, {this.stance = Stance.guard, this.beat = const [], this.home}) {
    for (final s in ships) {
      s.squad = this;
    }
    strength0 = strength;
    axis = ships.firstOrNull?.heading ?? 0;
  }

  final int id;
  String name;
  final Side side;
  final List<Ship> ships;
  Duty duty = Duty.hold;
  Stance stance;

  /// Destino, blanco, base o protegido, según el encargo.
  V2? goal;
  Squad? prey, ward;
  String? base;

  /// Ronda habitual, y base que guarda si no se aleja de ella.
  List<V2> beat;
  int beatIndex = 0;
  String? home;

  /// Hacia dónde mira la formación: gira despacio hacia la amenaza o el rumbo.
  double axis = 0;

  /// Amenaza armada más próxima, dónde está y a qué distancia.
  Unit? threat;
  V2? threatAt;
  double threatDist = double.infinity;

  /// Hasta cuándo está en combate.
  double hotUntil = -1;

  /// Segundos de desembarco cumplidos y parejas de ataque pedidas.
  double landing = 0;
  Unit? strikeOn;
  int sorties = 0;

  double strength0 = 0, scoutAt = 0, _fireAt = 0, _patience = 0;

  bool get alive => ships.isNotEmpty;
  bool get docked => ships.isNotEmpty && ships.every((s) => s.berth != null);
  bool get armed => ships.any((s) => s.warship);
  bool get merchant => ships.isNotEmpty && !ships.first.warship;

  /// El barco al que siguen los demás: el portaaviones, el mercante o el mayor.
  Ship? get lead {
    Ship? best;
    double rank(Ship s) => (s.cls.id == 'carrier' || !s.warship ? 1000 : 0) + s.cls.length;
    for (final s in ships) {
      if (s.alive && (best == null || rank(s) > rank(best))) best = s;
    }
    return best;
  }

  V2 get pos => lead?.pos ?? V2.zero;

  /// Fuerza que le queda: casco y misiles.
  double get strength => ships.fold(0, (a, s) => a + (s.warship ? s.hull * 0.4 + s.asm * 9 + s.sam * 1.5 : 0));

  /// Tú has insistido: no se retira por su cuenta hasta volver a puerto.
  bool stubborn = false;

  /// Sin misiles, o con la mitad de los barcos rotos: ya no puede ganar.
  bool get spent {
    final war = ships.where((s) => s.warship);
    return war.where((s) => s.cls.asm > 0).every((s) => s.asm == 0) || war.where((s) => s.health < 0.4).length * 2 > war.length;
  }

  double get speed => ships.fold(99, (a, s) => math.min(a, s.maxSpeed));

  Map<String, dynamic> toJson() => {
    'id': id, 'name': name, 'side': side.name, 'ships': [for (final s in ships) s.toJson()], 'duty': duty.name, 'stance': stance.name, //
    'goal': _j(goal),
    'prey': prey?.id,
    'ward': ward?.id,
    'base': base,
    'home': home,
    'beat': [for (final p in beat) _j(p)],
    'bi': beatIndex,
    'str': strength0,
  };

  /// Lee un grupo. Devuelve también los números de los grupos a los que apunta, para enlazarlos después.
  static (Squad, int?, int?) read(Map<String, dynamic> j) {
    final q =
        Squad(
            j['id'],
            j['name'],
            Side.values.byName(j['side']),
            [for (final s in j['ships']) Ship.fromJson(s)],
            stance: Stance.values.byName(j['stance']),
            beat: [for (final p in j['beat']) _v(p)!],
            home: j['home'],
          )
          ..duty = Duty.values.byName(j['duty'])
          ..goal = _v(j['goal'])
          ..base = j['base']
          ..beatIndex = j['bi']
          ..strength0 = (j['str'] as num).toDouble();
    return (q, j['prey'], j['ward']);
  }

  static List<double>? _j(V2? p) => p == null ? null : [p.x, p.y];
  static V2? _v(List<dynamic>? p) => p == null ? null : V2((p[0] as num).toDouble(), (p[1] as num).toDouble());
}

/// Cómo combate un grupo. Vale igual para los tuyos y para los de Vorn: gana quien mejor manda, no quien hace trampas.
mixin Tactics on Combat {
  final List<Squad> squads = [];

  V2 dock(String base);
  void onDocked(Squad q);
  void onLanded(Squad q, String base);
  void onLost(Squad q);

  Iterable<Site> sitesOf(String base) => sites.where((s) => s.base == base && s.alive);

  /// Dónde cree [by] que está [t]: el barco suyo visto hace menos.
  (V2, Track)? whereabouts(Side by, Squad t) {
    (V2, Track)? best;
    for (final s in t.ships) {
      final k = trackOf(by, s);
      if (k != null && (best == null || k.age < best.$2.age || (k.firm && !best.$2.firm))) best = (k.pos, k);
    }
    return best;
  }

  double _brainT = 0;

  @override
  void think(double dt) {
    _brainT += dt;
    if (_brainT < 1) return;
    for (final q in [...squads]) {
      if (q.alive) _command(q, _brainT);
    }
    _brainT = 0;
  }

  @override
  bool gunsFree(Ship s) =>
      s.squad.stance == Stance.hunt || time < s.squad.hotUntil || s.squad.duty == Duty.attack || s.squad.duty == Duty.assault;

  void _command(Squad q, double dt) {
    final lead = q.lead!;
    _watch(q, lead);
    if (q.docked) return;
    final hot = time < q.hotUntil;
    for (final s in q.ships) {
      // De noche y sin radar se llega antes; con misiles en el aire, se enciende todo.
      s.radarOn = hot || (q.stance != Stance.silent && (q.side == Side.auria || s == lead || s.cls.id == 'cruiser'));
      s.doing = _state(q, s);
    }
    _steer(q, lead, dt);
    if (q.side == Side.civil) return;
    if (time >= q._fireAt) {
      q._fireAt = time + 2;
      _fire(q);
    }
    _air(q, lead);
    _dodge(q);
  }

  String _state(Squad q, Ship s) {
    if (s.fire > 0.12) return 'Apagando un incendio';
    if (s.flood > 0.12) return 'Achicando agua';
    if (s.asmCool > 3 && s.doing.startsWith('Lanzando')) return s.doing;
    return switch (q.duty) {
      Duty.attack || Duty.assault => s.asm > 0 ? 'En posición de tiro' : 'Cubriendo al grupo',
      Duty.escort => 'Escoltando',
      Duty.retire => 'Rompiendo contacto',
      _ => s == q.lead ? 'En cabeza' : 'En su puesto',
    };
  }

  // ------------------------------------------------------------------ amenaza

  void _watch(Squad q, Ship lead) {
    q
      ..threat = null
      ..threatAt = null
      ..threatDist = double.infinity;
    if (q.side == Side.civil) return;
    void weigh(Unit u, V2 at) {
      final d = lead.pos.dist(at);
      if (d >= q.threatDist) return;
      q
        ..threat = u
        ..threatAt = at
        ..threatDist = d;
    }

    tracks[q.side]!.forEach((u, t) {
      if (u is Ship && u.warship && t.age < 240) weigh(u, t.pos);
    });
    for (final s in sites) {
      if (s.alive && s.side == Combat.foeOf(q.side) && s.kind == SiteKind.battery && s.pos.dist(lead.pos) < Site.range * 1.3) {
        weigh(s, s.pos);
      }
    }
    if (missiles.any((m) => m.known && m.side != q.side && q.ships.contains(m.target))) q.hotUntil = time + 100;
  }

  // ----------------------------------------------------------------- maniobra

  void _sail(Ship s, V2 to, {double pace = double.infinity}) {
    s
      ..guide = null
      ..pace = pace;
    // No se vuelve a trazar la ruta por un cambio pequeño para lo que queda.
    if (s.dest?.dist(to) case final d? when d < math.max(350, s.pos.dist(to) * 0.08)) return;
    if (s.route.isEmpty && s.pos.dist(to) < 250) return;
    s.route = sea.path(s.pos, to);
  }

  void _steer(Squad q, Ship lead, double dt) {
    final cruise = q.speed * 0.94;
    switch (q.duty) {
      case Duty.hold:
        lead.route = [];
        lead.guide = null;
      case Duty.go || Duty.retire || Duty.dock:
        final to = q.duty == Duty.go ? q.goal! : (q.base == null ? q.goal! : dock(q.base!));
        _sail(lead, to, pace: cruise);
        if (lead.route.isEmpty && lead.pos.dist(to) < 700) {
          q.duty == Duty.go ? q.duty = Duty.hold : onDocked(q);
        }
      case Duty.patrol:
        if (q.beat.isEmpty) {
          q.duty = Duty.hold;
        } else {
          final to = q.beat[q.beatIndex % q.beat.length];
          _sail(lead, to, pace: q.speed * 0.7);
          if (lead.route.isEmpty) q.beatIndex++;
        }
      case Duty.escort:
        final w = q.ward?.lead;
        if (w == null || !q.ward!.alive) {
          q
            ..ward = null
            ..duty = Duty.hold;
          onLost(q);
        } else if (lead.pos.dist(w.pos) > 5000) {
          _sail(lead, w.pos + w.helm.velocity * 60, pace: cruise);
        } else {
          lead
            ..route = []
            ..guide = w
            ..slot = V2.polar(w.heading + 0.5, 1100);
        }
      case Duty.attack:
        final at = q.prey == null || !q.prey!.alive ? null : whereabouts(q.side, q.prey!);
        if (at == null) {
          final sunk = !(q.prey?.alive ?? false); // eso ya se ha dicho
          q
            ..prey = null
            ..duty = Duty.hold;
          if (!sunk) onLost(q);
          return _steer(q, lead, dt);
        }
        final soft = q.prey!.ships.every((s) => !s.warship);
        if (_ring(q, lead, at.$1, cruise, soft: soft)) return;
      case Duty.assault:
        final targets = sitesOf(q.base!).where((s) => s.kind != SiteKind.port && s.kind != SiteKind.depot);
        final guns = targets.where((s) => s.kind == SiteKind.battery);
        if (guns.isNotEmpty || targets.isNotEmpty) {
          final near = (guns.isEmpty ? targets : guns).reduce((a, b) => a.pos.dist(lead.pos) < b.pos.dist(lead.pos) ? a : b);
          if (_ring(q, lead, near.pos, cruise)) return;
        } else {
          final to = dock(q.base!);
          _sail(lead, to, pace: cruise);
          final danger = q.threat is Ship && q.threatDist < 6000;
          if (lead.pos.dist(to) < 2200 && !danger) {
            lead.route = [];
            q.landing += dt * (lead.cls.id == 'carrier' ? 1 : 0.45);
            if (q.landing >= landingTime) onLanded(q, q.base!);
          }
        }
    }
    _form(q, lead, dt);
  }

  /// Segundos que tardan los botes en tomar un puerto.
  static const landingTime = 75.0;

  /// Cada barco a su distancia: quien lleva misiles rodea al blanco justo dentro de su alcance; quien no, se queda atrás.
  /// Falso mientras aún estén lejos y convenga seguir en formación.
  bool _ring(Squad q, Ship lead, V2 at, double cruise, {bool soft = false}) {
    final shooters = q.ships.where((s) => s.armed).toList(),
        unarmed = q.threat == null || (q.threat is Ship && (q.threat! as Ship).asm == 0);
    if (lead.pos.dist(at) > 19000 || soft) {
      _sail(lead, at, pace: cruise);
      return false;
    }
    if (shooters.isEmpty && !unarmed && !q.ships.any((s) => s.cls.gunRange > 0)) {
      _sail(lead, at + (lead.pos - at) * (15000 / math.max(1, lead.pos.dist(at))));
      return false;
    }
    var i = 0;
    for (final s in q.ships) {
      final d = s.pos.dist(at);
      final double keep;
      if (s.armed) {
        keep = s.cls.asmRange * 0.84;
      } else if (s.cls.gunRange > 0 && (shooters.isEmpty || unarmed)) {
        keep = s.cls.gunRange * 0.7;
      } else {
        keep = 13200;
      }
      final from = (s.pos - at).angle, side = i++ % 2 == 0 ? 1 : -1;
      if (d > keep * 1.06) {
        // Se abren en abanico para llegar por varios sitios a la vez.
        _sail(s, sea.nearestSea(at + V2.polar(from + side * 0.12, keep * 0.98)));
      } else if (d < keep * 0.6) {
        _sail(s, sea.nearestSea(at + V2.polar(from, keep * 0.9)));
      } else if (s.route.isEmpty) {
        // Ya a tiro: siguen con arrancada, cruzando por delante.
        _sail(s, sea.nearestSea(at + V2.polar(from + side * 0.3, keep * 0.96)), pace: s.maxSpeed * 0.7);
      }
    }
    return true;
  }

  static const _angles = [0.0, 0.95, -0.95, 1.9, -1.9, 2.8];

  /// Pantalla alrededor del barco principal, orientada a la amenaza. Los mercantes van en columna.
  void _form(Squad q, Ship lead, double dt) {
    final near = q.threatDist < 18000;
    final want = near ? (q.threatAt! - lead.pos).angle : (lead.speed > 2 ? lead.heading : q.axis);
    q.axis += angleDiff(q.axis, want).clamp(-0.02 * dt, 0.02 * dt);
    var i = 0, row = 0;
    for (final s in [...q.ships]..sort((a, b) => b.sam.compareTo(a.sam))) {
      if (s == lead) continue;
      final V2 slot;
      if (!s.warship) {
        slot = V2.polar(lead.heading, -520.0 * ++row);
      } else {
        // Un barco malherido se pone a cubierto, detrás.
        final hurt = s.health < 0.35, k = i++;
        slot = V2.polar(q.axis + (hurt ? math.pi : _angles[k % _angles.length]), (near ? 1250.0 : 700.0) + k * 70);
      }
      final to = lead.pos + slot;
      if (s.pos.dist(to) > 5000 || !sea.clear(s.pos, to)) {
        _sail(s, sea.nearestSea(to));
      } else {
        s
          ..route = []
          ..guide = lead
          ..slot = slot;
      }
    }
  }

  /// Con un misil encima, cae a una banda y mete avante toda.
  void _dodge(Squad q) {
    for (final s in q.ships) {
      Missile? near;
      var bd = 6500.0;
      for (final m in missiles) {
        if (m.target != s || !m.known || m.lost) continue;
        final d = m.pos.dist(s.pos);
        if (d < bd) (near, bd) = (m, d);
      }
      if (near == null) {
        s.evade = 0;
        continue;
      }
      final b = (near.pos - s.pos).angle, port = angleDiff(s.heading, b + 1.9), star = angleDiff(s.heading, b - 1.9);
      s
        ..evade = (port.abs() < star.abs() ? port : star).clamp(-0.8, 0.8)
        ..pace = double.infinity
        ..doing = 'Esquivando y defendiéndose';
    }
  }

  // --------------------------------------------------------- dirección de tiro

  /// Misiles que hacen falta para hundir [t] contando con lo que derribe su defensa.
  int need(Unit t, double damage) {
    var n = (t.hull / damage * 1.15).ceil();
    if (t is Ship) {
      for (final o in fleet(t.side)) {
        if (o.sam > 0 && o.pos.dist(t.pos) < 5000) n += o.cls.channels + (o == t ? o.cls.ciws ~/ 2 : 0);
      }
    }
    return math.min(n, 18);
  }

  void _fire(Squad q) {
    final hot = time < q.hotUntil, ordered = q.duty == Duty.attack || q.duty == Duty.assault;
    if (!ordered && !hot && !(q.stance == Stance.hunt) && !(q.stance == Stance.guard && q.threatDist < 8500)) return;
    final shooters = q.ships.where((s) => s.armed && s.asmCool <= 0).toList();
    if (shooters.isEmpty) return;
    // Los vecinos del mismo bando se suman a la andanada.
    for (final s in fleet(q.side)) {
      if (s.squad != q && s.armed && s.asmCool <= 0 && time < s.squad.hotUntil && s.pos.dist(q.pos) < 9000) shooters.add(s);
    }
    Unit? best;
    var score = 0.0;
    void weigh(Unit t, double value) {
      final d = shooters.map((s) => s.pos.dist(placeOf(q.side, t)) / s.cls.asmRange).reduce(math.min);
      if (d >= 1) return;
      final flying = missiles.where((m) => m.side == q.side && m.target == t && !m.lost).length;
      if (flying >= need(t, 32) * 0.7) return;
      final v = value * (1.5 - d) * (1.6 - t.health);
      if (v > score) (best, score) = (t, v);
    }

    tracks[q.side]!.forEach((u, t) {
      if (u is! Ship || !u.warship || (!t.firm && t.age > 8) || (t.age == 0 && !t.firm)) return;
      final chosen = q.duty == Duty.attack && u.squad == q.prey;
      weigh(u, (u.cls.jets > 0 ? 2.0 : 1) * (u.asm > 0 ? 1.3 : 0.8) * (chosen ? 1.6 : 1));
    });
    if (q.side == Side.vorn) {
      // Vorn sí dispara a los mercantes.
      tracks[Side.vorn]!.forEach((u, t) => u is Ship && !u.warship && t.firm ? weigh(u, 0.6) : null);
    }
    if (q.duty == Duty.assault) {
      for (final s in sitesOf(q.base!)) {
        if (s.kind == SiteKind.battery) weigh(s, 1.1);
        if (s.kind == SiteKind.radar) weigh(s, 1.4);
      }
    }
    final t = best;
    if (t == null) {
      q._patience = time;
      return;
    }
    final able = shooters.where((s) => canFire(s, t)).toList()..sort((a, b) => b.asm.compareTo(a.asm));
    if (able.isEmpty) return;
    final want = t is Site ? 4 : (!(t as Ship).warship ? 4 : need(t, able.first.cls.asmDamage));
    final ready = able.fold(0, (a, s) => a + math.min(s.asm, s.cls.salvo));
    final coming = q.ships.any((s) => s.armed && !able.contains(s) && s.asmCool < 20);
    // Mejor una andanada grande que varias pequeñas: espera a los demás, pero no para siempre.
    if (ready < want * 0.75 && coming && time - q._patience < 40 && !(hot && time - q._patience > 12)) return;
    q._patience = time;
    final salvo = <Ship, int>{for (final s in able) s: 0};
    for (var left = math.min(want, ready), i = 0; left > 0; i++) {
      final s = able[i % able.length];
      if (salvo[s]! >= math.min(s.asm, s.cls.salvo)) continue;
      salvo[s] = salvo[s]! + 1;
      left--;
    }
    fireTogether(t, salvo);
    q.hotUntil = math.max(q.hotUntil, time + 60);
  }

  // ------------------------------------------------------------------ aviación

  void _air(Squad q, Ship lead) {
    final mine = flights.where((f) => f.home.squad == q && !f.returning).toList(), hot = time < q.hotUntil;
    if (q.ships.where((s) => s.cls.jets > 0).firstOrNull case final deck?) {
      // Patrulla aérea entre la amenaza y el grupo.
      final cap = mine.where((f) => f.task == FlightTask.patrol).firstOrNull;
      if (q.threatAt case final at? when hot || (q.threatDist < 20000 && q.stance != Stance.silent)) {
        final post = lead.pos.toward(at, 4500);
        cap == null ? launch(deck, FlightTask.patrol, post) : cap.dest = post;
      }
      // Ataque pedido por ti, o el que acompaña a la andanada.
      if (q.sorties > 0 && q.strikeOn != null) {
        if (!q.strikeOn!.alive) {
          q.sorties = 0;
        } else if (launch(deck, FlightTask.strike, placeOf(q.side, q.strikeOn!), target: q.strikeOn)) {
          q.sorties--;
        }
      } else if (deck.jets >= 4 && mine.where((f) => f.task == FlightTask.strike).length < 2) {
        final t = _airTarget(q);
        if (t != null && placeOf(q.side, t).dist(lead.pos) < 19000) launch(deck, FlightTask.strike, placeOf(q.side, t), target: t);
      }
    }
    // Un helicóptero va a mirar lo que solo se ha oído, o abre camino.
    final scout = mine.where((f) => f.isHeli).firstOrNull;
    V2? look;
    var bd = 15000.0;
    tracks[q.side]!.forEach((u, t) {
      final d = t.pos.dist(lead.pos);
      if (!t.firm && t.age < 420 && d < bd) (look, bd) = (t.pos, d);
    });
    look ??= q.stance != Stance.silent && lead.route.isNotEmpty && lead.pos.dist(lead.route.last) > 9000
        ? lead.pos + V2.polar(lead.heading, 8000)
        : null;
    if (look == null) return;
    if (scout != null) {
      scout.dest = look!;
    } else if (time > q.scoutAt) {
      final from = q.ships.where((s) => canLaunch(s, FlightTask.scout)).firstOrNull;
      if (from != null && launch(from, FlightTask.scout, look!)) q.scoutAt = time + 240;
    }
  }

  Unit? _airTarget(Squad q) {
    if (q.duty == Duty.assault) {
      return sitesOf(q.base!).where((s) => s.kind == SiteKind.battery).firstOrNull;
    }
    if (q.duty != Duty.attack) return null;
    return q.prey?.ships.where((s) => s.warship && sees(q.side, s)).firstOrNull;
  }
}
