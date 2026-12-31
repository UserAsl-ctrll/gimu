import 'dart:convert';
import 'dart:io';

import 'package:gimu/sim/battle.dart';
import 'package:gimu/sim/scenario.dart';
import 'package:gimu/sim/specs.dart';
import 'package:gimu/sim/theater.dart';
import 'package:gimu/sim/units.dart';
import 'package:gimu/sim/v2.dart';

final theater = Theater(jsonDecode(File(Theater.asset).readAsStringSync()));

List<Ship> fleet() => [
  Ship(id: 'a', name: 'Albor', cls: carrier, pos: V2.zero),
  Ship(id: 'c', name: 'Centinela', cls: destroyer, pos: V2.zero, trait: Trait.shield, radarOn: true),
  Ship(id: 'm', name: 'Marea', cls: frigate, pos: V2.zero, trait: Trait.hunter),
];

/// Los combates que de verdad se dan en la campaña.
Engagement engagement(String id, {bool alerted = false, double supply = 80}) {
  final (region, foes, place, landing, approach) = switch (id) {
    'mar' => ('dibba', [Foe('raider', 'Burian'), Foe('corvette', 'A1'), Foe('corvette', 'A2')], null, false, 1.2),
    'jasab' => ('jasab', [Foe('corvette', 'A1'), Foe('raider', 'Kurgan'), Foe('corvette', 'A2')], 'Jasab', true, -1.2),
    'larak' => ('larak', [Foe('corvette', 'A1'), Foe('raider', 'Sarmat')], 'Larak', false, 1.5),
    'abumusa' => ('abumusa', [Foe('corvette', 'A1'), Foe('raider', 'Irbis')], 'Abu Musa', true, 0.0),
    _ => ('bandar', [Foe('corvette', 'A1'), Foe('cruiser', 'Voivoda'), Foe('raider', 'Sarmat')], 'Bandar Abbas', true, 1.5),
  };
  return Engagement(
    region: theater.regions[region]!,
    foes: foes,
    place: place,
    landing: landing,
    approach: approach,
    alerted: alerted,
    supply: supply,
  );
}

/// Jugador automático razonable: avanza agrupado, dispara a lo que ve y desembarca.
void autoplay(Battle b, {bool passive = false}) {
  final f = b.fleet(Side.auria).toList();
  for (final s in f) {
    if (s.cls.id == 'destroyer') s.radarOn = true;
  }
  final center = b.size * 0.5, port = b.port?.pos;
  final landing = b.objectives.any((o) => o.primary && o.label.startsWith('Desembarcar'));
  for (var t = 0; t < 1500 && b.outcome == Outcome.ongoing; t++) {
    b.advance(1);
    if (passive) continue;
    for (final s in f.where((s) => s.alive)) {
      if (b.missiles.any((m) => m.side == Side.vorn && m.target == s && m.pos.dist(s.pos) < 700)) b.useDecoys(s);
      final seen = b.fleet(Side.vorn).where((e) => b.sees(Side.auria, e)).toList()
        ..sort((x, y) => x.pos.dist(s.pos).compareTo(y.pos.dist(s.pos)));
      final sites = b.sites.where((e) => e.alive && e.kind != SiteKind.port).toList()
        ..sort((x, y) => x.pos.dist(s.pos).compareTo(y.pos.dist(s.pos)));
      final Unit? target = seen.firstOrNull ?? sites.firstOrNull;
      if (target != null) {
        if (b.missiles.where((m) => m.side == Side.auria && m.target == target).length < 4) b.fireSalvo(s, target, target is Site ? 3 : 4);
        if (s.cls.id == 'carrier' && t % 12 == 0) b.launch(s, FlightTask.strike, target.pos, target: target);
      } else if (s.cls.id == 'carrier' && t % 40 == 0) {
        b.launch(s, FlightTask.patrol, s.pos.toward(center, 2500));
      }
      if (t % 10 == 0) {
        final lead = b.fleet(Side.auria).first.pos;
        final guess = b.fleet(Side.vorn).firstOrNull?.pos ?? center;
        final goal = landing && b.batteriesDown ? port! : (sites.firstOrNull?.pos ?? (t < 300 ? center : guess));
        final off = switch (s.cls.id) {
          'carrier' => V2.zero,
          'destroyer' => const V2(350, -150),
          _ => const V2(450, 200),
        };
        final step = b.terrain.path(s.pos, goal).firstOrNull ?? goal;
        b.orderMove(s, s.cls.id == 'carrier' ? s.pos.toward(step, 700) : lead + off);
      }
    }
    if (landing && b.cannotLand == null) b.landingOrdered = true;
  }
}

/// Novato: radar siempre encendido, sin aviones ni señuelos y reacciona cada 8 s.
void novice(Battle b) {
  final f = b.fleet(Side.auria).toList(), center = b.size * 0.5;
  for (final s in f) {
    s.radarOn = true;
    b.orderMove(s, s.pos.toward(center, 3500));
  }
  for (var t = 0; t < 1200 && b.outcome == Outcome.ongoing; t += 8) {
    b.advance(8);
    final seen = b.fleet(Side.vorn).where((e) => b.sees(Side.auria, e)).firstOrNull;
    if (seen != null) b.fireTogether(seen, {f[1]: 4, f[2]: 4});
    if (t > 200 && t % 80 == 0) {
      for (final s in f.where((s) => s.alive)) {
        final to = seen?.pos ?? center;
        b.orderMove(s, s.cls.id == 'carrier' ? s.pos.toward(to, s.pos.dist(to) - 1200) : to);
      }
    }
  }
}
