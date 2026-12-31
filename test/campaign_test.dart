import 'package:flutter_test/flutter_test.dart';
import 'package:gimu/campaign/campaign.dart';
import 'package:gimu/campaign/story.dart';
import 'package:gimu/sim/battle.dart';
import 'package:gimu/sim/specs.dart';
import 'package:gimu/sim/units.dart';
import 'package:gimu/sim/v2.dart';

void main() {
  test('guardar y cargar conserva la partida; un guardado roto no rompe nada', () {
    final c = Campaign()..choose(operations[0].choices[0]);
    c.fleet[1]
      ..hull = 42.5
      ..log.add('x');
    expect(Campaign.decode(c.encode())!.encode(), c.encode());
    expect(Campaign.decode('{mal'), isNull);
    expect(Campaign.decode('{"op":1}'), isNull);
  });

  test('daños, munición e historial pasan de la batalla a la flota', () {
    final c = Campaign()..decided = true;
    final b = c.startBattle(seed: 1);
    final s = b.ships.firstWhere((s) => s.id == 'marea');
    s
      ..hull = 50
      ..asm = 2
      ..kills = 1;
    b.outcome = Outcome.victory;
    c.finish(b);
    final f = c.fleet.firstWhere((f) => f.id == 'marea');
    expect((f.hull, f.asm, f.kills, f.log.length), (50, 2, 1, 1));
    expect((c.op, c.decided), (1, false));
  });

  test('no se pierden aviones al terminar con patrullas en vuelo', () {
    final c = Campaign();
    final b = c.startBattle(seed: 1);
    b.ships.removeWhere((s) => s.side == Side.vorn && s.cls.id != 'corvette');
    final carrier = b.flagship!;
    b.launch(carrier, FlightTask.patrol, carrier.pos + const V2(300, 0));
    for (final t in [5, 90, 20]) {
      b.advance(t.toDouble());
      final aloft = b.flights.fold(0, (a, f) => a + f.count);
      expect(carrier.jets + aloft + b.rearming(carrier), 8);
    }
  });

  test('no se puede gastar de más ni superar el máximo', () {
    final c = Campaign()..supplies = 10;
    final f = c.fleet[2]..asm = 0;
    expect(c.buy(f, Supply.asm, 99), isTrue);
    expect((f.asm, c.supplies), (3, 1));
    expect(c.buy(f, Supply.hull), isFalse);
  });

  test('las decisiones cambian el combate', () {
    Battle at(int op, String flag) => (Campaign(op: op, flags: {flag})).startBattle(seed: 1);
    expect(at(1, 'interrogatorio').tracks[Side.auria], isNotEmpty);
    expect(at(1, '').tracks[Side.auria], isEmpty);
    expect(at(2, 'desertor').sites.where((s) => s.kind == SiteKind.battery && s.alive).length, 1);
    expect(at(2, 'bombardeo').ships.length, at(2, '').ships.length - 1);
  });

  test('los cuatro finales son alcanzables', () {
    expect(
      {
        for (final m in [20, 80])
          for (final p in [20, 80]) Campaign(mando: m, pueblo: p).ending.title,
      }.length,
      4,
    );
  });
}
