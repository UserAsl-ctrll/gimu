import '../sim/specs.dart';
import '../sim/squad.dart';
import '../sim/units.dart';
import '../sim/v2.dart';
import 'world.dart';

/// Una sola cosa que aprender, ahora y en el sitio. [from] y [at] dibujan el gesto en el mapa.
class Lesson {
  const Lesson(this.text, {this.from, this.at, this.shown});
  final String text;
  final V2? from, at;

  /// Lo que hay que tener abierto para que valga la pista; nulo, el mapa.
  final Object? shown;
}

/// Los primeros minutos: se aprende mandando, contra un enemigo de verdad que ya no puede defenderse.
///
/// Cada lección mira el mundo y desaparece sola cuando se hace lo que dice, lo haya leído alguien o no.
abstract final class Guide {
  static const _prey = 'Corbeta averiada';

  static void begin(World w) {
    w.flags.add('guía');
    final us = w.mine.first..stance = Stance.silent;
    w.order(us, Duty.hold);
    final at = w.map.sea.nearestSea(us.pos + V2.polar(-1.25, 1700));
    final s = Ship('Avispa 1', corvette, at, heading: -0.4)
      ..hull = 34
      ..asm = 0
      ..sam = 0
      ..decoys = 0
      ..fire = 0.45;
    s.systems[ShipSystem.weapons] = 0;
    s.systems[ShipSystem.propulsion] = 0.1;
    w.raise(_prey, Side.vorn, [s]).duty = Duty.hold;
    w.say(Tone.radio, 'Corbeta de Vorn al norte, ardiendo y sin gobierno. Es el momento.', at: at, who: us.lead?.officer?.name);
    // Los vigías ya la han visto cuando empieza la partida.
    w
      ..advance(1)
      ..drainEvents();
  }

  /// Hundirla enseña lo siguiente: que las tripulaciones crecen.
  static void onSunk(World w, Ship s, Ship? by) {
    if (s.squad.name != _prey) return;
    for (final q in w.mine) {
      q.stance = Stance.guard;
    }
    if (by?.officer case final o? when o.level == 1) w.train([by!], 100 - o.xp);
  }

  static Lesson? now(World w, Squad? hand) {
    if (!w.flags.contains('guía') || hand == null) return null;
    final prey = w.squads.where((q) => q.name == _prey && q.alive).firstOrNull;
    if (prey != null) {
      return hand.duty == Duty.attack || w.missiles.isNotEmpty
          ? const Lesson('Tus capitanes hacen el resto')
          : Lesson('Arrastra tu grupo hasta el enemigo', from: hand.pos, at: prey.pos);
    }
    for (final s in w.fleetShips) {
      if (s.officer!.pending > 0) return Lesson('Elige qué aprende ${s.officer!.name.split(' ').last}');
    }
    if (!w.flags.contains('sabe:encargo')) return const Lesson('Elige tu primer encargo');
    if (!w.flags.contains('sabe:reloj')) return const Lesson('El viaje es largo: acelera el reloj');
    w.flags.remove('guía');
    return null;
  }
}
