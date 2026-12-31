import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:gimu/sim/combat.dart';
import 'package:gimu/sim/specs.dart';
import 'package:gimu/sim/squad.dart';
import 'package:gimu/sim/units.dart';
import 'package:gimu/sim/v2.dart';
import 'package:gimu/world/world.dart';

import 'support.dart';

void main() {
  test('un barco vira despacio, pierde arrancada y frena al llegar', () {
    final w = World(map, seed: 1, empty: true);
    final q = w.raise('Prueba', Side.auria, crew('a', [destroyer], open)), s = q.ships.first..helm.heading = 0;
    w.order(q, Duty.go, goal: open + const V2(-6000, 0));
    var turn = 0.0, before = s.heading, slow = 99.0;
    for (var t = 0; t < 400; t++) {
      run(w, 1);
      final d = (s.heading - before + math.pi) % (2 * math.pi) - math.pi;
      turn = math.max(turn, d.abs());
      before = s.heading;
      if (t > 20 && t < 60) slow = math.min(slow, s.speed);
    }
    expect(turn, lessThan(0.09), reason: 'ningún barco gira cinco grados en un segundo');
    expect(slow, lessThan(s.cls.speed * 0.9));
    run(w, 900, until: () => q.duty == Duty.hold && s.speed < 1);
    expect(s.pos.dist(open + const V2(-6000, 0)), lessThan(900));
    expect(s.speed, lessThan(3));
  });

  test('una orden basta: el grupo busca, dispara, se defiende y gana sin más ayuda', () {
    var won = 0, times = <double>[];
    for (var seed = 1; seed <= 6; seed++) {
      final (w, me, it) = duel([carrier, destroyer, frigate], [raider, corvette], seed: seed);
      times.add(run(w, 2000, until: () => !it.alive || !me.alive));
      if (!it.alive && me.ships.length == 3) won++;
    }
    expect(won, greaterThanOrEqualTo(5));
    expect(times.every((t) => t > 120), isTrue, reason: 'un combate dura minutos, no segundos: $times');
  });

  test('siempre hay tiempo para defenderse de un misil', () {
    for (var seed = 1; seed <= 4; seed++) {
      final (w, me, _) = duel([destroyer, frigate], [raider, corvette], seed: seed);
      final flight = <Missile, double>{}, seen = <Missile, double>{};
      run(
        w,
        900,
        until: () {
          for (final m in w.missiles) {
            if (m.side != Side.vorn) continue;
            flight.putIfAbsent(m, () => w.time);
            if (m.known) seen.putIfAbsent(m, () => m.pos.dist(m.target.pos) / Missile.speed);
          }
          return !me.alive;
        },
      );
      if (seen.isEmpty) continue;
      final warning = seen.values.toList()..sort();
      expect(warning[warning.length ~/ 2], greaterThan(12), reason: 'aviso mediano, en segundos');
    }
  });

  test('juntos paran más misiles que por separado', () {
    int leaks(List<ShipClass> fleet) {
      var hits = 0;
      for (var seed = 1; seed <= 8; seed++) {
        final (w, me, _) = duel(fleet, [raider, raider], seed: seed);
        final all = [...me.ships];
        run(w, 1200, until: () => !me.alive);
        hits += all.first.hitsTaken;
      }
      return hits;
    }

    expect(leaks([frigate, destroyer, frigate]), lessThan(leaks([frigate])));
  });

  test('misma semilla, mismo resultado', () {
    String play() {
      final (w, me, it) = duel([destroyer, frigate], [raider, corvette], seed: 5);
      run(w, 600);
      return [
        for (final s in [...me.ships, ...it.ships]) '${s.pos.x} ${s.hull} ${s.asm} ${s.sam}',
      ].join(',');
    }

    expect(play(), play());
  });

  test('un encuentro no saca a nadie del mundo: lo demás sigue navegando', () {
    final w = World(map, seed: 4), me = w.mine.first;
    w
      ..intelUntil = 1e9
      ..order(me, Duty.attack, prey: w.squads.firstWhere((q) => q.name.startsWith('Patrulla')));
    run(w, 3000, until: () => w.danger >= 2);
    expect(w.danger, greaterThanOrEqualTo(2));
    final far = {
      for (final s in w.ships)
        if (s.side == Side.civil && s.speed > 2) s: s.pos,
    };
    run(w, 20);
    expect(far, isNotEmpty);
    expect(far.entries.every((e) => !e.key.alive || e.key.pos.dist(e.value) > 20), isTrue);
  });

  test('callar una batería basta para desembarcar y tomar la base', () {
    var taken = 0;
    for (var seed = 1; seed <= 3; seed++) {
      final w = World(map, seed: seed, empty: true);
      final q = w.raise(
        'Prueba',
        Side.auria,
        crew('a', [destroyer, destroyer, frigate, frigate], w.dock('jasab') + const V2(9000, -14000)),
      );
      w.order(q, Duty.assault, base: 'jasab');
      run(w, 5000, until: () => w.holds('jasab') || !q.alive);
      if (w.holds('jasab')) taken++;
    }
    expect(taken, greaterThanOrEqualTo(2));
  });

  test('en silencio se pasa más desapercibido que con el radar encendido', () {
    final s = crew('a', [destroyer], open).first;
    final loud = Combat.signature(s..radarOn = true);
    expect(Combat.signature((s..radarOn = false)..officer!.perks.add(Perk.quiet)), lessThan(loud));
  });
}
