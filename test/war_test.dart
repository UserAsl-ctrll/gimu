import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:gimu/campaign/bases.dart';
import 'package:gimu/campaign/campaign.dart';
import 'package:gimu/campaign/story.dart';
import 'package:gimu/campaign/war.dart';
import 'package:gimu/sim/battle.dart';

import 'support.dart';

/// Juega la campaña entera: mapa, decisiones, puertos y combates de verdad.
/// [patient] espera en puerto hasta tener la flota lista.
({Campaign c, int battles, int retries, int evaded, List<String> lost}) campaign(
  int seed, {
  bool patient = true,
  List<String> plan = const ['jasab', 'larak', 'bandar'],
}) {
  var c = Campaign(theater, war: War(theater, seed: seed));
  final r = math.Random(seed);
  final lost = <String>[];
  var battles = 0, retries = 0, evaded = 0;
  bool free(String id) => c.war.bases[id]!.owner == Owner.auria;
  for (var i = 0; i < 6000 && !c.finished; i++) {
    final w = c.war;
    if (c.chapter case final k?) {
      c.choose(k, chapters[k].choices[r.nextInt(2)]);
      continue;
    }
    if (w.contact case final k?) {
      final weak = c.active.any((s) => s.hull < s.cls.hull * 0.45);
      if (k.kind == ContactKind.convoy && k.foes.isEmpty) {
        c.captureConvoy();
        continue;
      }
      if (weak && !k.spotted) {
        evaded++;
        w.pass();
        continue;
      }
      final before = c.encode();
      final b = c.startBattle(k, seed: r.nextInt(1 << 20));
      autoplay(b);
      if (b.outcome == Outcome.ongoing) b.retreat();
      battles++;
      if (b.outcome != Outcome.victory) lost.add('${c.briefOf(k).title}×${k.foes.length}');
      c.finish(k, b);
      if (c.sunk && retries < 3) {
        retries++; // el jugador puede repetir un combate perdido
        c = Campaign.decode(theater, before)!;
        c.war.pass();
      }
      continue;
    }
    if (w.grainReady && (free('larak') || w.reserves < 1.6)) w.sendGrain();
    if (!w.moving) {
      final target = plan.where((id) => !free(id)).firstOrNull ?? 'bandar';
      final ready = patient ? 0.92 : 0.6;
      final hurt = c.active.any((s) => s.hull < s.cls.hull * ready || s.asm < s.cls.asm * ready);
      if (w.docked != null && free(w.docked!) && c.supplies > 0) {
        for (final s in c.active) {
          for (final k in [Supply.hull, Supply.asm, Supply.sam, Supply.jets]) {
            c.buy(s, k, 99);
          }
        }
        c.leavePort();
      }
      final home = w.docked != null && free(w.docked!);
      if (hurt && !home) {
        w.goTo(free('jasab') ? 'jasab' : 'fuyaira');
      } else if (!hurt || !patient || w.reserves < 1.2) {
        w.goTo(target);
      }
    }
    c.advance(0.5);
  }
  return (c: c, battles: battles, retries: retries, evaded: evaded, lost: lost);
}

void main() {
  test('la campaña se gana jugando razonablemente y se pierde si abandonas Dubái', () {
    int play(bool patient) {
      var won = 0, tries = 0, hours = 0.0, grain = 0;
      for (var s = 0; s < 24; s++) {
        final r = campaign(s, patient: patient);
        if (r.c.war.liberated && r.retries == 0) won++;
        tries += r.retries;
        hours += r.c.war.hours;
        grain += r.c.war.delivered;
        // ignore: avoid_print
        print(
          '$s ${r.c.ending.title}: ${r.c.war.hours.round()} h, reservas ${r.c.war.reserves.toStringAsFixed(1)}, grano ${r.c.war.delivered}, '
          '${r.battles} combates, perdidos ${r.lost.join(', ')}; mando ${r.c.mando}, pueblo ${r.c.pueblo}, suministros ${r.c.supplies}',
        );
      }
      // ignore: avoid_print
      print(
        '${patient ? 'paciente' : 'con prisa'}: $won/24 a la primera, $tries repeticiones, media ${(hours / 24).round()} h, $grain convoyes',
      );
      return won;
    }

    final calm = play(true), rush = play(false);
    // Las dos maneras de jugar sirven, y ninguna es un trámite.
    for (final won in [calm, rush]) {
      expect(won, inInclusiveRange(9, 21));
    }
    final idle = Campaign(theater)..choose(0, chapters[0].choices[1]);
    idle.war.goTo('fuyaira');
    idle.advance(24 * 4);
    expect(idle.war.starved, isTrue);
  });

  test('ningún grupo ni convoy navega sobre tierra', () {
    final w = War(theater);
    w.goTo('dubai');
    for (var i = 0; i < 1200; i++) {
      w.advance(0.1);
      if (w.contact != null) w.pass();
      if (w.grainReady) w.sendGrain();
      for (final p in [w.pos, for (final g in w.groups) g.pos, for (final c in w.convoys) c.pos]) {
        expect(theater.sea.isLand(p), isFalse, reason: 'hora ${w.hours} ${p.x},${p.y}');
      }
    }
  });

  test('todas las bases se comunican por mar', () {
    final w = War(theater);
    for (final a in baseDefs) {
      expect(theater.km(w.dock(a.id), theater.regions[a.id]!.port!), lessThan(6), reason: a.id);
      for (final b in baseDefs) {
        expect(theater.sea.path(w.dock(a.id), w.dock(b.id)), isNotEmpty, reason: '${a.id} → ${b.id}');
      }
    }
  });

  test('los convoyes de Vorn alimentan sus bases; apresarlos las vacía', () {
    double supply(bool intercept) {
      final w = War(theater);
      for (var i = 0; i < 1500; i++) {
        w.advance(0.1);
        w.reserves = 5;
        if (intercept) w.convoys.removeWhere((c) => c.owner == Owner.vorn);
      }
      return w.bases.values.where((b) => b.owner == Owner.vorn).fold(0.0, (a, b) => a + b.supply);
    }

    expect(supply(false), greaterThan(supply(true) + 60));
  });

  test('en silencio se pasa más desapercibido que con el radar encendido', () {
    double seen(bool radar) {
      final w = War(theater)..radar = radar;
      var n = 0.0;
      w.moveTo(theater.lonLat(56.75, 25.75));
      for (var i = 0; i < 60; i++) {
        w.advance(0.1);
        if (w.contact != null) w.pass();
        if (w.known != null && w.hours - w.known!.hour < 0.5) n++;
      }
      return n;
    }

    expect(seen(false), lessThan(seen(true)));
  });
}
