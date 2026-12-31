import 'package:flutter_test/flutter_test.dart';
import 'package:gimu/campaign/bases.dart';
import 'package:gimu/campaign/campaign.dart';
import 'package:gimu/campaign/story.dart';
import 'package:gimu/campaign/war.dart';
import 'package:gimu/sim/battle.dart';
import 'package:gimu/sim/scenario.dart';
import 'package:gimu/sim/specs.dart';
import 'package:gimu/sim/units.dart';
import 'package:gimu/sim/v2.dart';

import 'support.dart';

Contact assault(Campaign c, String id) => Contact(ContactKind.base, base: c.war.bases[id], foes: [...c.war.bases[id]!.guard]);

void main() {
  test('guardar y cargar conserva la partida; un guardado roto no rompe nada', () {
    final c = Campaign(theater)..choose(0, chapters[0].choices[0]);
    c.fleet[1]
      ..hull = 42.5
      ..log.add('x');
    c.war.goTo('jasab');
    c.advance(3);
    c.war.sendGrain();
    c.advance(3);
    expect(Campaign.decode(theater, c.encode())!.encode(), c.encode());
    expect(Campaign.decode(theater, '{mal'), isNull);
    expect(Campaign.decode(theater, '{"op":1}'), isNull);
  });

  test('daños, munición e historial pasan de la batalla a la flota', () {
    final c = Campaign(theater), k = assault(c, 'jasab');
    final b = c.startBattle(k, seed: 1);
    b.ships.firstWhere((s) => s.id == 'marea')
      ..hull = 50
      ..asm = 2
      ..kills = 1;
    b.outcome = Outcome.victory;
    c.finish(k, b);
    final f = c.fleet.firstWhere((f) => f.id == 'marea');
    expect((f.hull, f.asm, f.kills, f.log.length), (50, 2, 1, 1));
    expect((c.war.bases['jasab']!.owner, c.war.docked), (Owner.auria, 'jasab'));
  });

  test('los barcos de Vorn hundidos no vuelven y los dañados siguen dañados', () {
    final c = Campaign(theater), g = c.war.groups.first;
    final k = Contact(ContactKind.group, group: g, foes: [...g.ships]);
    final b = c.startBattle(k, seed: 1), foes = b.fleet(Side.vorn).toList();
    foes[0].hull = 30;
    foes[1].hull = 0;
    b.outcome = Outcome.retreat;
    c.finish(k, b);
    expect(g.ships.length, 2);
    expect(g.ships.first.hull, 30);
  });

  test('no se pierden aviones al terminar con patrullas en vuelo', () {
    final c = Campaign(theater);
    final b = c.startBattle(Contact(ContactKind.group, foes: [Foe('corvette', 'A')]), seed: 1);
    final carrier = b.flagship!;
    b.launch(carrier, FlightTask.patrol, carrier.pos + const V2(300, 0));
    for (final t in [5, 90, 20]) {
      b.advance(t.toDouble());
      final aloft = b.flights.fold(0, (a, f) => a + f.count);
      expect(carrier.jets + aloft + b.rearming(carrier), 8);
    }
  });

  test('no se puede gastar de más ni superar el máximo, y reparar cuesta horas', () {
    final c = Campaign(theater)..supplies = 10;
    final f = c.fleet[2]..asm = 0;
    expect(c.buy(f, Supply.asm, 99), isTrue);
    expect((f.asm, c.supplies), (3, 1));
    expect(c.buy(f, Supply.hull), isFalse);
    c.leavePort();
    expect(c.war.hours, closeTo(0.6, 0.06));
  });

  test('las decisiones y el suministro cambian el combate', () {
    Battle at(String id, Choice? choice, {double? supply}) {
      final c = Campaign(theater);
      if (choice != null) c.choose(1, choice);
      if (supply != null) c.war.bases[id]!.supply = supply;
      return c.startBattle(assault(c, id), seed: 1);
    }

    int batteries(Battle b) => b.sites.where((s) => s.kind == SiteKind.battery && s.alive).length;
    final [hard, kind] = chapters[1].choices;
    final [shell, refuse] = chapters[2].choices;
    expect(at('bandar', hard).tracks[Side.auria], isNotEmpty);
    expect(batteries(at('bandar', kind)), 1);
    expect(batteries(at('bandar', null)), 2);
    expect(at('bandar', shell).ships.length, at('bandar', refuse).ships.length - 1);
    final dry = at('abumusa', null, supply: 10), full = at('abumusa', null, supply: 100);
    expect(dry.sites.fold<int>(0, (a, s) => a + s.missiles), lessThan(full.sites.fold<int>(0, (a, s) => a + s.missiles)));
  });

  test('todos los finales son alcanzables', () {
    expect({
      for (final m in [20, 80])
        for (final p in [20, 80]) Campaign(theater, mando: m, pueblo: p).ending.title,
      (Campaign(theater)..war.reserves = 0).ending.title,
      (Campaign(theater)..fleet.first.lost = true).ending.title,
    }, hasLength(6));
  });
}
