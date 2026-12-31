import 'dart:math' as math;

import '../sim/specs.dart';
import '../sim/squad.dart';
import '../sim/theater.dart';
import '../sim/units.dart';
import '../sim/v2.dart';
import 'bases.dart';
import 'world.dart';

/// El estado mayor de Vorn: reparte rondas, junta fuerzas contra ti, retira lo que está roto y no deja de traer suministros.
/// Solo sabe lo que ven sus barcos y sus radares.
class Staff {
  Staff(this.world);
  final World world;

  double _supplyAt = 8, _reinforceAt = 34, _counterAt = 40;
  int _runs = 0, _wave = 0;

  Map<String, dynamic> toJson() => {'s': _supplyAt, 'r': _reinforceAt, 'c': _counterAt, 'n': _runs, 'w': _wave};
  void restore(Map<String, dynamic> j) {
    _supplyAt = (j['s'] as num).toDouble();
    _reinforceAt = (j['r'] as num).toDouble();
    _counterAt = (j['c'] as num).toDouble();
    _runs = j['n'];
    _wave = j['w'];
  }

  V2 _at(double lon, double lat) => world.map.sea.nearestSea(world.map.lonLat(lon, lat));
  V2 get _west => _at(54.44, 26.06);

  Squad _group(String name, List<(ShipClass, String)> crew, List<V2> beat, {String? home, V2? at}) {
    final p = at ?? beat.first, sea = world.map.sea;
    return world.raise(
      name,
      Side.vorn,
      [for (final (i, (c, n)) in crew.indexed) Ship(n, c, sea.nearestSea(p + V2(i * 420.0, i.isEven ? 0 : 420)), heading: 2)],
      beat: beat,
      home: home,
      stance: Stance.hunt,
    )..duty = Duty.patrol;
  }

  void deploy() {
    _group(
      'Patrulla de la bocana',
      [(raider, 'Burian'), (corvette, 'Avispa 3')],
      [_at(56.72, 26.22), _at(57.15, 25.98), _at(56.95, 25.80)],
    );
    _group(
      'Cazadores de Salamah',
      [(raider, 'Kurgan'), (corvette, 'Avispa 7'), (corvette, 'Avispa 9')],
      [_at(56.60, 26.62), _at(56.05, 26.46), _at(56.78, 26.34)],
    );
    _group('Escuadra del Voivoda', [(cruiser, 'Voivoda'), (raider, 'Sarmat')], [_at(56.40, 27.00), _at(56.62, 26.93)], home: 'bandar');
    _group('Flotilla de poniente', [(raider, 'Irbis'), (corvette, 'Avispa 14')], [_at(55.22, 26.08), _at(54.78, 26.12), _at(55.55, 26.30)]);
    _group('Lanchas de Jasab', [(corvette, 'Avispa 21')], [_at(56.40, 26.32), _at(56.30, 26.42)], home: 'jasab');
    _group('Guardia de Larak', [(corvette, 'Avispa 25')], [_at(56.45, 26.78), _at(56.25, 26.72)], home: 'larak');
  }

  static double _worth(Iterable<Ship> s) => s.fold(0, (a, x) => a + x.hull * 0.4 + x.asm * 9 + x.sam * 1.5);

  /// Todos los que oyen la señal van a mirar.
  void alarm(V2 at) {
    for (final q in world.squads) {
      if (q.side == Side.vorn && q.home == null && !q.merchant && q.duty == Duty.patrol && q.pos.dist(at) < 20000) {
        q
          ..duty = Duty.go
          ..goal = at;
      }
    }
  }

  void think(double dt) {
    final h = world.hours;
    for (final q in [...world.squads]) {
      if (q.side == Side.vorn && !q.merchant && q.alive) _lead(q);
    }
    if (h > _supplyAt) {
      _supplyAt = h + 9;
      _supply();
    }
    if (h > _reinforceAt) {
      _reinforceAt = h + 26;
      if (world.bases.values.every((b) => b.owner != Owner.vorn)) {
        _return();
      } else if (!world.holds('abumusa') && world.fleet(Side.vorn).where((s) => s.warship).length < 13) {
        final n = ++_wave;
        _group(
          'Refuerzo $n',
          [(raider, 'Tarkan $n'), (corvette, 'Avispa ${30 + n * 2}'), if (n > 1) (corvette, 'Avispa ${31 + n * 2}')],
          [_at(55.22, 26.08), _at(56.05, 26.46), _at(56.60, 26.62)],
          at: _west,
        );
        world.say(Tone.alert, 'Barcos de refuerzo de Vorn entran por poniente. Mientras Abu Musa sea suya, vendrán más.', at: _west);
      }
    }
    if (h > _counterAt) {
      _counterAt = h + 22;
      _counter();
    }
  }

  /// Sin bases en el Estrecho, Vorn vuelve desde poniente: cada vez con más barcos y a por un puerto distinto.
  void _return() {
    final n = ++_wave, ports = world.bases.values.where((b) => b.open).toList(), to = ports[world.rng.nextInt(ports.length)];
    final q = _group(
      'Escuadra de poniente $n',
      [
        (n % 3 == 0 ? cruiser : raider, 'Boyar $n'),
        for (var i = 0; i < math.min(1 + n ~/ 2, 3); i++) (raider, 'Tarkan $n${'ABC'[i]}'),
        for (var i = 0; i < math.min(1 + n ~/ 2, 3); i++) (corvette, 'Avispa ${30 + n * 3 + i}'),
      ],
      [_at(55.22, 26.08), _at(56.05, 26.46), _at(56.60, 26.62)],
      at: _west,
    );
    world.order(q, Duty.assault, base: to.def.id);
    world.say(Tone.alert, 'Vorn vuelve: ${q.ships.length} barcos entran por poniente hacia ${to.def.name}.', at: _west);
  }

  String? _haven(V2 p) {
    String? best;
    var bd = double.infinity;
    for (final b in world.bases.values) {
      if (b.owner != Owner.vorn) continue;
      final d = b.dock.dist(p);
      if (d < bd) (best, bd) = (b.def.id, d);
    }
    return best;
  }

  void _lead(Squad q) {
    if (q.docked) {
      if (q.ships.every((s) => World.wants(s) < 0.15) ||
          world.bases[q.ships.first.berth]!.owner != Owner.vorn ||
          world.bases[q.ships.first.berth]!.supply < 8) {
        q.strength0 = math.max(q.strength, 1);
        world.order(q, Duty.patrol);
      }
      return;
    }
    if (q.duty == Duty.assault) {
      if (q.strength < q.strength0 * 0.45 || world.bases[q.base]!.side == Side.vorn) world.order(q, Duty.patrol);
      return;
    }
    if (q.strength < q.strength0 * 0.4 || q.ships.every((s) => s.asm == 0)) {
      final haven = _haven(q.pos);
      if (haven == null) return;
      if (q.duty != Duty.dock) world.order(q, Duty.dock, base: haven);
      return;
    }
    if (q.duty == Duty.dock) return;
    // El blanco más cercano que conocen sus barcos.
    Squad? prey;
    var bd = q.home == null ? 22000.0 : 15000.0;
    final from = q.home == null ? q.pos : world.dock(q.home!);
    for (final t in world.squads) {
      if (t.side != Side.auria || t.docked || !t.alive) continue;
      final k = world.whereabouts(Side.vorn, t);
      if (k == null || k.$2.age > 420) continue;
      final d = k.$1.dist(from) * (t.armed ? 1 : 0.8);
      if (d < bd) (prey, bd) = (t, d);
    }
    if (prey == null) {
      if (q.duty == Duty.attack || q.duty == Duty.hold) world.order(q, Duty.patrol);
      return;
    }
    if (q.duty == Duty.attack && q.prey == prey) return;
    final at = world.whereabouts(Side.vorn, prey)!.$1;
    final friends = world.squads
        .where((o) => o.side == Side.vorn && !o.merchant && o.alive && !o.docked && (o == q || o.pos.dist(at) < 15000))
        .toList();
    final ours = _worth(friends.expand((o) => o.ships)),
        theirs = _worth(world.fleet(Side.auria).where((s) => s.warship && s.pos.dist(prey!.pos) < 9000));
    if (ours > theirs * 0.5 || q.home != null && bd < 12000) {
      world.order(q, Duty.attack, prey: prey);
    }
  }

  static const _loads = ['conservas y combustible', 'repuestos y munición', 'gasóleo', 'misiles y medicinas'];

  void _supply() {
    final open = world.bases.values.where((b) => b.owner == Owner.vorn).toList()..sort((a, b) => a.supply.compareTo(b.supply));
    if (open.isEmpty) return;
    final n = ++_runs, load = _loads[n % _loads.length];
    world.raise('Convoy Z-$n', Side.vorn, [
        Ship('Zarya $n', freighter, _west, side: Side.vorn, cargo: load),
        Ship('Zarya $n B', freighter, world.map.sea.nearestSea(_west + const V2(-450, 0)), side: Side.vorn, cargo: load),
        if (n.isEven) Ship('Avispa ${60 + n}', corvette, world.map.sea.nearestSea(_west + const V2(300, 700))),
      ])
      ..duty = Duty.dock
      ..base = open.first.def.id;
  }

  /// Contraataque sobre una base que le hayas quitado.
  void _counter() {
    final lost = world.bases.values.where((b) => b.open && b.def.owner == Owner.vorn).toList();
    if (lost.isEmpty) return;
    Squad? best;
    for (final q in world.squads) {
      if (q.side != Side.vorn || q.merchant || q.home != null || q.docked || q.duty != Duty.patrol) continue;
      if (best == null || q.strength > best.strength) best = q;
    }
    if (best == null || best.strength < 120) return;
    lost.sort((a, b) => a.dock.dist(best!.pos).compareTo(b.dock.dist(best.pos)));
    world.order(best, Duty.assault, base: lost.first.def.id);
    world.say(Tone.alert, '${best.name} navega hacia ${lost.first.def.name} para recuperarla.', at: lost.first.pos);
  }

  /// Km entre dos puntos.
  static int km(V2 a, V2 b) => (a.dist(b) / Scale.perKm).round();
}
