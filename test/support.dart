import 'dart:convert';
import 'dart:io';

import 'package:gimu/sim/specs.dart';
import 'package:gimu/sim/squad.dart';
import 'package:gimu/sim/theater.dart';
import 'package:gimu/sim/units.dart';
import 'package:gimu/sim/v2.dart';
import 'package:gimu/world/world.dart';

final map = Theater(jsonDecode(File(Theater.asset).readAsStringSync()));

/// Mar abierto frente a Fuyaira.
final open = map.lonLat(57.0, 25.6);

/// Deja pasar [seconds], o hasta que [until] se cumpla. Devuelve los segundos que han pasado.
double run(World w, double seconds, {bool Function()? until}) {
  final start = w.time;
  while (w.time - start < seconds && !(until?.call() ?? false)) {
    w.advance(1);
    w.drainEvents();
  }
  return w.time - start;
}

List<Ship> crew(String name, List<ShipClass> classes, V2 at) => [
  for (final (i, c) in classes.indexed)
    Ship('$name$i', c, map.sea.nearestSea(at + V2(i * 500.0, i * 300.0)), officer: Officer('Cap. $name$i', Perk.quiet)),
];

/// Dos fuerzas que ya saben una de la otra, a unos 18 km de juego.
(World, Squad, Squad) duel(List<ShipClass> mine, List<ShipClass> theirs, {int seed = 1}) {
  final w = World(map, seed: seed, empty: true);
  final me = w.raise('Prueba', Side.auria, crew('a', mine, open));
  final it = w.raise('Rival', Side.vorn, crew('b', theirs, open + const V2(16000, -9000)), stance: Stance.hunt);
  for (final s in me.ships) {
    w.tracks[Side.vorn]![s] = Track(s.pos);
  }
  for (final s in it.ships) {
    w.tracks[Side.auria]![s] = Track(s.pos);
  }
  w
    ..order(me, Duty.attack, prey: it)
    ..order(it, Duty.attack, prey: me);
  return (w, me, it);
}
