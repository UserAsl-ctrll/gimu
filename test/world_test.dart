import 'package:flutter_test/flutter_test.dart';
import 'package:gimu/sim/specs.dart';
import 'package:gimu/sim/squad.dart';
import 'package:gimu/world/bases.dart';
import 'package:gimu/world/guide.dart';
import 'package:gimu/world/quests.dart';
import 'package:gimu/world/world.dart';

import 'support.dart';

void main() {
  test('guardar y cargar conserva el mundo; un guardado roto no rompe nada', () {
    final w = World(map, seed: 3);
    w.order(w.mine.first, Duty.assault, base: 'jasab');
    run(w, 1500);
    final raw = w.encode(), back = World.decode(map, raw)!;
    expect(back.encode(), raw);
    expect(back.mine.first.duty, w.mine.first.duty);
    run(back, 300);
    for (final bad in [null, '', '{}', 'x', raw.substring(0, raw.length ~/ 2)]) {
      expect(World.decode(map, bad), isNull);
    }
  });

  test('todas las bases se comunican por mar y nadie navega por tierra', () {
    for (final a in baseDefs) {
      for (final b in baseDefs) {
        if (a.id != b.id) {
          expect(map.sea.path(map.sea.nearestSea(map.regions[a.id]!.port!), map.sea.nearestSea(map.regions[b.id]!.port!)), isNotEmpty);
        }
      }
    }
    final w = World(map, seed: 8);
    for (var i = 0; i < 60; i++) {
      run(w, 60);
      for (final s in w.ships) {
        if (s.berth == null) expect(map.sea.isLand(s.pos), isFalse, reason: '${s.name} en tierra');
      }
    }
  });

  test('el mundo vive sin que nadie mande: hay encargos, tráfico y movimientos de Vorn', () {
    final w = World(map, seed: 6);
    final at = {
      for (final q in w.squads)
        if (q.side == Side.vorn) q: q.pos,
    };
    run(w, 6 * 900);
    expect(at.entries.where((e) => e.key.alive && e.key.pos.dist(e.value) > 1000), isNotEmpty);
    expect(w.board.quests.length, greaterThan(1));
    expect(w.ships.where((s) => s.side == Side.civil), isNotEmpty);
  });

  test('los primeros minutos: se manda, se hunde, se sube de nivel y la guía se va sola', () {
    final w = World(map, seed: 11);
    Guide.begin(w);
    final q = w.mine.first, prey = w.squads.last;
    expect(Guide.now(w, q)!.at, prey.pos);
    w.order(q, Duty.attack, prey: prey);
    run(w, 240);
    expect(prey.alive, isFalse);
    expect(w.feats.map((f) => f.kind), containsAll([FeatKind.sunk, FeatKind.level]));
    final o = w.fleetShips.firstWhere((s) => s.officer!.pending > 0).officer!;
    expect(Guide.now(w, q)!.text, contains(o.name.split(' ').last));
    o.perks.add(o.offer.first);
    w.board.assign(w.board.quests.first, q);
    w.flags.add('sabe:reloj');
    expect(Guide.now(w, q), isNull);
    expect(w.flags, isNot(contains('guía')));
  });

  test('un encargo se asigna y el grupo se pone a ello', () {
    final w = World(map, seed: 6), q = w.mine.first;
    final free = w.board.quests.firstWhere((x) => x.kind == QuestKind.free);
    w.board.assign(free, q);
    expect(q.duty, Duty.assault);
    expect(q.base, free.base);
  });

  test('perder la flota no acaba la partida: llega un relevo', () {
    final w = World(map, seed: 6);
    for (final s in [...w.fleetShips]) {
      w.hit(s, 9999, null, s.pos);
    }
    run(w, 900 * 24, until: () => w.mine.isNotEmpty && w.time > 900 * 7 + 60);
    expect(w.mine, isNotEmpty);
  });

  test('en puerto se repara y se carga solo, y se paga', () {
    final w = World(map, seed: 6), q = w.mine.first, s = q.ships.last;
    s
      ..hull = 40
      ..asm = 0;
    w.supplies = 200;
    w.order(q, Duty.dock, base: 'fuyaira');
    run(w, 900 * 24, until: () => q.docked && World.wants(s) < 0.02);
    expect(s.hull, greaterThan(90));
    expect(s.asm, s.cls.asm);
    expect(w.supplies, lessThan(200 + 24 * 10));
  });
}
