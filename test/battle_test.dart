import 'package:flutter_test/flutter_test.dart';
import 'package:gimu/sim/battle.dart';
import 'package:gimu/sim/scenario.dart';
import 'package:gimu/sim/specs.dart';
import 'package:gimu/sim/units.dart';
import 'package:gimu/sim/v2.dart';

import 'support.dart';

Battle battle(String id, int seed, {bool alerted = false, double supply = 80}) => buildBattle(
  engagement(id, alerted: alerted, supply: supply),
  fleet(),
  theater.field,
  seed: seed,
);

void main() {
  test('un novato puede con el primer combate', () {
    final r = [for (var s = 0; s < 40; s++) (battle('mar', s)..let(novice)).outcome];
    final wins = r.where((o) => o == Outcome.victory).length;
    // ignore: avoid_print
    print('novato, primer combate: $wins/40 victorias, ${r.where((o) => o == Outcome.defeat).length} derrotas');
    expect(wins, greaterThan(26));
  });

  test('misma semilla, mismo resultado', () {
    final a = battle('mar', 5)..let(autoplay), b = battle('mar', 5)..let(autoplay);
    expect(a.time, b.time);
    expect(a.ships.map((s) => s.hull), b.ships.map((s) => s.hull));
  });

  for (final (id, least) in [('mar', 12), ('jasab', 11), ('larak', 11), ('abumusa', 11), ('bandar', 6)]) {
    test('$id se puede ganar y no es un paseo', () {
      var wins = 0, losses = 0, dmg = 0.0;
      final times = <int>[];
      for (var seed = 0; seed < 20; seed++) {
        final b = battle(id, seed, alerted: seed.isOdd)..let(autoplay);
        if (b.outcome == Outcome.victory) wins++;
        times.add(b.time.round());
        final own = b.ships.where((s) => s.side == Side.auria);
        losses += own.where((s) => !s.alive).length;
        dmg += own.fold(0.0, (a, s) => a + 1 - s.health) / 3;
      }
      times.sort();
      // ignore: avoid_print
      print('$id: $wins/20, barcos perdidos $losses/60, daño ${(dmg / 20 * 100).round()} %, mediana ${times[10]} s, máx ${times.last}');
      expect(wins, greaterThan(least));
      expect(dmg, greaterThan(0.4), reason: 'sin riesgo');
    });
  }

  test('todo combate empieza con los barcos en el agua, comunicados y fuera de alcance', () {
    for (final r in theater.regions.values) {
      for (var k = 0; k < 12; k++) {
        final own = fleet();
        final b = buildBattle(
          Engagement(
            region: r,
            foes: [Foe('raider', 'R'), Foe('corvette', 'C'), Foe('corvette', 'D')],
            place: r.sites.isEmpty ? null : r.id,
            approach: k * 0.5236,
          ),
          own,
          theater.field,
          seed: k,
        );
        for (final s in b.ships) {
          expect(b.terrain.navigable(s.pos), isTrue, reason: '${r.id} ${s.name}');
          expect(b.terrain.path(own.first.pos, s.pos), isNotEmpty, reason: '${r.id} ${s.name}');
        }
        for (final e in b.fleet(Side.vorn)) {
          expect(e.pos.dist(own.first.pos), greaterThan(2800), reason: r.id);
        }
        if (b.port case final p?) {
          expect(b.terrain.nearestSea(p.pos).dist(p.pos), lessThan(Battle.landingRange - 100), reason: 'se puede desembarcar en ${r.id}');
        }
      }
    }
  });

  test('un radar encendido se oye; en silencio, no', () {
    final a = Ship(id: 'c', name: 'C', cls: destroyer, pos: const V2(1000, 1000));
    final e = Ship(id: 'e', name: 'E', cls: raider, pos: const V2(5500, 1000));
    final b = Battle(size: const V2(9000, 6000), ships: [a, e], sites: [], objectives: [Objective('x', (_) => false)]);
    b.advance(1);
    expect(b.trackOf(Side.vorn, a), isNull);
    b.setRadar(a, true);
    b.advance(1);
    expect(b.trackOf(Side.vorn, a)?.firm, isFalse);
  });

  test('ningún barco pisa tierra y se rodea la costa', () {
    for (final id in ['jasab', 'bandar', 'larak', 'abumusa']) {
      final b = battle(id, 3);
      b.ships.removeWhere((s) => s.side == Side.vorn);
      b.objectives.add(Objective('x', (_) => false));
      for (final s in b.sites) {
        s.hull = 0;
      }
      final own = b.ships.toList(), goal = b.terrain.nearestSea(b.port!.pos);
      for (final s in own) {
        b.orderMove(s, goal);
      }
      for (var i = 0; i < 500; i++) {
        b.advance(1);
        for (final s in own) {
          expect(b.terrain.isLand(s.pos), isFalse, reason: '$id ${s.name} $i');
        }
      }
      expect(own.map((s) => s.pos.dist(goal)).reduce((a, b) => a < b ? a : b), lessThan(250), reason: id);
    }
  });

  test('sin depósito las baterías no se recargan', () {
    final s = [Site(SiteKind.battery, 'b', V2.zero), Site(SiteKind.depot, 'd', const V2(100, 0))];
    final b = Battle(
      size: const V2(9000, 6000),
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

extension on Battle {
  void let(void Function(Battle) f) => f(this);
}
