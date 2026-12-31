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

/// Navega [seconds] aunque no quede nadie contra quien combatir: sin enemigos, el combate se daría por ganado.
void sail(Battle b, double seconds) {
  for (var t = 0.0; t < seconds; t += Battle.tick) {
    b
      ..outcome = Outcome.ongoing
      ..advance(Battle.tick);
  }
}

void main() {
  test('un barco gira con inercia, pierde arrancada al virar y frena al llegar', () {
    final b = battle('mar', 1), s = b.fleet(Side.auria).firstWhere((x) => x.cls.id == 'destroyer');
    for (final e in b.fleet(Side.vorn).toList()) {
      e.withdrawn = true;
    }
    s
      ..heading = 0
      ..speed = s.maxSpeed;
    b.orderMove(s, b.terrain.nearestSea(s.pos + const V2(-1500, 0)));
    final to = s.dest!;
    var before = s.heading, yaw = 0.0, slowest = s.speed;
    for (var i = 0; i < 6000 && s.dest != null; i++) {
      sail(b, Battle.tick);
      final now = (s.heading - before) / Battle.tick;
      expect((now - yaw).abs(), lessThan(0.02), reason: 'el giro no puede arrancar ni parar en seco');
      (before, yaw) = (s.heading, now);
      if (i < 1200 && s.speed < slowest) slowest = s.speed;
    }
    expect(slowest, lessThan(s.maxSpeed * 0.9));
    expect(s.dest, isNull);
    expect(s.speed, lessThan(s.maxSpeed * 0.6), reason: 'llega frenando');
    sail(b, 20);
    expect(s.speed, lessThan(0.5));
    expect(s.pos.dist(to), lessThan(90), reason: 'no se pasa de largo');
  });

  test('la derrota que se enseña es la que se navega', () {
    final b = battle('mar', 2), s = b.fleet(Side.auria).first;
    for (final x in [...b.ships]) {
      if (x != s) x.withdrawn = true;
    }
    final to = b.terrain.nearestSea(s.pos.toward(b.size * 0.5, 1400) + const V2(300, 300));
    final plan = b.plot(s, to);
    b.orderMove(s, to);
    for (var i = 0; i < 40; i++) {
      sail(b, 1);
      expect(plan.map((p) => p.dist(s.pos)).reduce((a, c) => a < c ? a : c), lessThan(45));
    }
  });

  test('una orden de ataque se cumple sola, y con alto el fuego nadie dispara por su cuenta', () {
    final a = battle('mar', 3), own = a.fleet(Side.auria).toList(), foe = a.fleet(Side.vorn).first;
    a.tracks[Side.auria]![foe] = Track(foe.pos)..identified = true;
    own[1].radarOn = true;
    a.orderAttack(own, foe);
    for (var t = 0; t < 200 && !own.any((s) => s.asm < s.cls.asm); t++) {
      a.advance(1);
    }
    expect(own.any((s) => s.asm < s.cls.asm), isTrue);

    final b = battle('mar', 3, alerted: true)..setWeaponsFree(false);
    b.fleet(Side.auria).first.radarOn = true;
    b.advance(120);
    expect(b.fleet(Side.auria).every((s) => s.asm == s.cls.asm), isTrue);
  });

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
