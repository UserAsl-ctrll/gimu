import 'package:flutter_test/flutter_test.dart';
import 'package:gimu/sim/battle.dart';
import 'package:gimu/sim/scenario.dart';
import 'package:gimu/sim/specs.dart';
import 'package:gimu/sim/units.dart';
import 'package:gimu/sim/v2.dart';

List<Ship> fleet() => [
  Ship(id: 'a', name: 'Albor', cls: carrier, pos: V2.zero),
  Ship(id: 'c', name: 'Centinela', cls: destroyer, pos: V2.zero, trait: Trait.shield, radarOn: true),
  Ship(id: 'm', name: 'Marea', cls: frigate, pos: V2.zero, trait: Trait.hunter),
];

/// Jugador automático razonable: avanza agrupado, dispara a lo que ve y desembarca.
Battle autoplay(int op, int seed, {bool passive = false}) {
  final f = fleet();
  final b = buildScenario(op, f, const ScenarioFlags(), seed: seed);
  final goal = switch (op) {
    0 => const V2(6300, 3000),
    1 => const V2(5000, 3300),
    _ => const V2(5800, 3300),
  };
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
        b.launch(s, FlightTask.patrol, s.pos + const V2(2500, 0));
      }
      if (t % 10 == 0) {
        final lead = b.fleet(Side.auria).first.pos;
        final off = switch (s.id) {
          'a' => V2.zero,
          'c' => const V2(350, -150),
          _ => const V2(450, 200),
        };
        final step = s.id == 'a' ? s.pos.toward(op == 2 && b.batteriesDown ? const V2(6500, 3150) : goal, 700) : lead + off;
        b.orderMove(s, step);
      }
    }
    if (op == 2 && b.cannotLand == null) b.landingOrdered = true;
  }
  return b;
}

/// Novato: radar siempre encendido, sin aviones ni señuelos y reacciona cada 8 s.
Battle novice(int op, int seed) {
  final f = fleet();
  final b = buildScenario(op, f, const ScenarioFlags(), seed: seed);
  for (final s in f) {
    s.radarOn = true;
    b.orderMove(s, s.pos + const V2(3500, 0));
  }
  for (var t = 0; t < 1200 && b.outcome == Outcome.ongoing; t += 8) {
    b.advance(8);
    final seen = b.fleet(Side.vorn).where((e) => b.sees(Side.auria, e)).firstOrNull;
    if (seen != null) b.fireTogether(seen, {f[1]: 4, f[2]: 4});
    if (t > 200 && t % 80 == 0) {
      for (final s in f.where((s) => s.alive)) {
        b.orderMove(s, (seen?.pos ?? const V2(6000, 3000)) + (s.id == 'a' ? const V2(-1200, 0) : V2.zero));
      }
    }
  }
  return b;
}

void main() {
  test('un novato puede con la primera operación', () {
    final r = [for (var s = 0; s < 40; s++) novice(0, s).outcome];
    // ignore: avoid_print
    print(
      'novato op0: ${r.where((o) => o == Outcome.victory).length}/40 victorias, ${r.where((o) => o == Outcome.defeat).length} derrotas',
    );
    expect(r.where((o) => o == Outcome.victory).length, greaterThan(26));
  });

  test('misma semilla, mismo resultado', () {
    final a = autoplay(0, 5), b = autoplay(0, 5);
    expect(a.time, b.time);
    expect(a.ships.map((s) => s.hull), b.ships.map((s) => s.hull));
  });

  test('las tres operaciones se pueden ganar y no son un paseo', () {
    final result = <(int, double)>[];
    for (var op = 0; op < 3; op++) {
      var wins = 0, losses = 0;
      final times = <int>[];
      var dmg = 0.0;
      for (var seed = 0; seed < 20; seed++) {
        final b = autoplay(op, seed);
        if (b.outcome == Outcome.victory) wins++;
        times.add(b.time.round());
        final own = b.ships.where((s) => s.side == Side.auria);
        losses += own.where((s) => !s.alive).length;
        dmg += own.fold(0.0, (a, s) => a + 1 - s.health) / 3;
      }
      times.sort();
      // ignore: avoid_print
      print(
        'op$op victorias $wins/20, barcos perdidos $losses/60, daño medio ${(dmg / 20 * 100).round()} %, mediana ${times[10]} s, máx ${times.last}',
      );
      result.add((wins, dmg));
    }
    for (final (op, (wins, dmg)) in result.indexed) {
      expect(wins, greaterThan(op == 2 ? 6 : 12), reason: 'op $op');
      expect(dmg, greaterThan(0.4), reason: 'op $op sin riesgo');
    }
  });

  test('un radar encendido se oye; en silencio, no', () {
    final a = Ship(id: 'c', name: 'C', cls: destroyer, pos: const V2(1000, 1000));
    final e = Ship(id: 'e', name: 'E', cls: raider, pos: const V2(5500, 1000));
    final b = Battle(size: const V2(9000, 6000), islands: [], ships: [a, e], sites: [], objectives: [Objective('x', (_) => false)]);
    b.advance(1);
    expect(b.trackOf(Side.vorn, a), isNull);
    b.setRadar(a, true);
    b.advance(1);
    expect(b.trackOf(Side.vorn, a)?.firm, isFalse);
  });

  test('ningún barco acaba en tierra y se rodean las islas', () {
    final f = fleet();
    final b = buildScenario(2, f, const ScenarioFlags());
    b.ships.removeWhere((s) => s.side == Side.vorn);
    for (final s in b.sites) {
      s.hull = 0;
    }
    f[2].pos = const V2(5000, 2200);
    b.orderMove(f[2], const V2(8200, 2200));
    for (var i = 0; i < 400; i++) {
      b.advance(1);
      for (final isl in b.islands) {
        for (final (c, r) in isl.blocks) {
          expect(f[2].pos.dist(isl.pos + c), greaterThan(r));
        }
      }
    }
    expect(f[2].pos.dist(const V2(8200, 2200)), lessThan(120));
  });

  test('sin depósito las baterías no se recargan', () {
    final s = [Site(SiteKind.battery, 'b', V2.zero), Site(SiteKind.depot, 'd', const V2(100, 0))];
    final b = Battle(
      size: const V2(9000, 6000),
      islands: [],
      ships: [Ship(id: 'c', name: 'C', cls: destroyer, pos: const V2(8000, 5000))],
      sites: s,
      objectives: [Objective('x', (_) => false)],
    );
    b.advance(65);
    expect(s[0].missiles, 2);
    s[1].hull = 0;
    b.advance(65);
    expect(s[0].missiles, 2);
  });
}
