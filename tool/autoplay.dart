// Juega la partida sin pantalla, cumpliendo encargos con un criterio simple, y cuenta lo que pasa.
// Sirve para equilibrar: dart run tool/autoplay.dart [semilla] [horas] [-v]
import 'dart:convert';
import 'dart:io';

import 'package:gimu/sim/specs.dart';
import 'package:gimu/sim/squad.dart';
import 'package:gimu/sim/theater.dart';
import 'package:gimu/world/quests.dart';
import 'package:gimu/world/world.dart';

void main(List<String> args) {
  final seed = int.parse(args.elementAtOrNull(0) ?? '1'),
      hours = double.parse(args.elementAtOrNull(1) ?? '60'),
      verbose = args.contains('-v');
  final map = Theater(jsonDecode(File(Theater.asset).readAsStringSync()));
  final w = World(map, seed: seed), watch = Stopwatch()..start();
  var told = 0.0, bandar = double.nan, worst = 0;
  while (w.hours < 5.5 + hours) {
    final t = watch.elapsedMicroseconds;
    w.advance(1);
    worst = worst > watch.elapsedMicroseconds - t ? worst : watch.elapsedMicroseconds - t;
    w.drainEvents();
    if (w.call case final c?) w.answer(c.choices.first);
    for (final q in [...w.mine]) {
      for (final s in q.ships) {
        while (s.officer!.offer.isNotEmpty) {
          s.officer!.perks.add(s.officer!.offer.first);
        }
      }
      final wants = q.ships.map(World.wants).reduce((a, b) => a > b ? a : b);
      if (q.docked) {
        if (w.canCommission('frigate')) w.commission('frigate', q.ships.first.berth!);
        if (wants > 0.12) continue;
      }
      if (q.duty == Duty.hold || q.duty == Duty.go && q.goal!.dist(q.pos) < 900) {
        if (!q.docked &&
            (q.ships.any((s) => s.health < 0.6) ||
                q.ships.fold(0, (a, s) => a + s.asm) < q.ships.fold(0, (a, s) => a + s.cls.asm) * 0.45)) {
          final near = w.bases.values.where((b) => b.open).reduce((a, b) => a.dock.dist(q.pos) < b.dock.dist(q.pos) ? a : b);
          w.order(q, Duty.dock, base: near.def.id);
        } else {
          final weak = q.strength < 230 || q.ships.length < 3;
          final list = w.board.quests.where((x) => x.kind != QuestKind.free && !(weak && x.kind == QuestKind.hunt)).toList();
          final quest =
              list.where((x) => x.kind == QuestKind.escort && w.holds('jasab')).firstOrNull ??
              (weak ? null : w.board.quests.where((x) => x.kind == QuestKind.free).firstOrNull) ??
              list.firstOrNull ??
              (weak ? null : w.board.quests.firstOrNull);
          if (quest != null) w.board.assign(quest, q);
        }
      }
    }
    if (verbose) {
      for (final n in w.notes.where((n) => n.time > told)) {
        stdout.writeln(
          '${n.time ~/ 900}h${(n.time % 900 ~/ 15).toString().padLeft(2, '0')} ${n.tone.name.padRight(5)} ${n.who == null ? '' : '${n.who}: '}${n.text}',
        );
      }
      told = w.time;
    }
    if (bandar.isNaN && w.holds('bandar')) bandar = w.hours;
  }
  stdout.writeln(
    'semilla $seed: ${w.clock} · ${w.title} · barcos ${w.fleetShips.length} · Vorn ${w.fleet(Side.vorn).where((s) => s.warship).length} · '
    'bases ${w.bases.values.where((b) => b.open).map((b) => b.def.id).join(',')} · mando ${w.mando.round()} pueblo ${w.pueblo.round()} '
    'sum ${w.supplies.round()} dubái ${w.reserves.toStringAsFixed(1)} · bandar $bandar · ${watch.elapsedMilliseconds} ms, peor paso ${worst / 1000} ms',
  );
}
