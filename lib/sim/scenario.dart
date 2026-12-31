/// Convierte lo que pasa en el mapa estratégico en un combate concreto.
library;

import 'dart:math' as math;

import 'battle.dart';
import 'specs.dart';
import 'terrain.dart';
import 'theater.dart';
import 'units.dart';
import 'v2.dart';

/// Barco de Vorn que sobrevive entre combates.
class Foe {
  Foe(this.classId, this.name, {double? hull, int? asm}) : hull = hull ?? shipClass(classId).hull, asm = asm ?? shipClass(classId).asm;
  Foe.fromJson(Map<String, dynamic> j) : classId = j['cls'], name = j['name'], hull = (j['hull'] as num).toDouble(), asm = j['asm'];

  final String classId, name;
  double hull;
  int asm;

  Map<String, dynamic> toJson() => {'cls': classId, 'name': name, 'hull': hull, 'asm': asm};
}

/// Todo lo que decide cómo empieza un combate.
class Engagement {
  const Engagement({
    required this.region,
    required this.foes,
    this.place,
    this.landing = false,
    this.supply = 100,
    this.approach = 0,
    this.alerted = true,
    this.intel = false,
    this.defector = false,
    this.shelled = false,
  });

  final Region region;
  final List<Foe> foes;

  /// Nombre de la base atacada; null si es un combate en la mar.
  final String? place;

  /// La base solo cae si desembarcas.
  final bool landing;

  /// Suministro de la base (0..100): cortar sus convoyes la debilita.
  final double supply;

  /// Rumbo desde el centro de la zona hacia tu flota: por ahí entras.
  final double approach;

  /// Saben que vienes. Si no, tardan en reaccionar y conoces sus posiciones.
  final bool alerted;
  final bool intel, defector, shelled;
}

bool _expelled(Battle b) => b.fleet(Side.vorn).isEmpty;

const _spots = [V2(0, 0), V2(420, -260), V2(480, 260), V2(-200, 420)];

Battle buildBattle(Engagement e, List<Ship> fleet, V2 field, {int seed = 1}) {
  final r = math.Random(seed), land = e.region.land;
  final center = field * 0.5;
  final sites = _sites(e);
  final at = _entry(land, field, e.approach, sites, center);
  final heading = (center - at).angle;
  for (var i = 0; i < fleet.length; i++) {
    final s = _spots[i % _spots.length];
    fleet[i]
      ..pos = land.nearestSea(at + V2(math.cos(heading) * s.x - math.sin(heading) * s.y, math.sin(heading) * s.x + math.cos(heading) * s.y))
      ..heading = heading;
  }

  // Una base se defiende de cerca; en la mar, se cruzan de vuelta encontrada.
  final guard = sites.isEmpty ? null : sites.firstWhere((s) => s.kind == SiteKind.port, orElse: () => sites.first).pos;
  final foes = <Ship>[];
  for (final (i, f) in e.foes.indexed) {
    final hide = f.classId == 'corvette' && !e.alerted;
    final p = _station(land, field, at, guard, foes, r, hide: hide);
    V2 near(double d) => land.nearestSea(p + V2.polar(r.nextDouble() * math.pi * 2, d));
    foes.add(
      Ship(
          id: f.name,
          name: f.name,
          cls: shipClass(f.classId),
          pos: p,
          heading: (at - p).angle,
          hull: f.hull,
          asm: e.supply < 30 ? f.asm ~/ 2 : f.asm,
          radarOn: i == 0 && f.classId != 'corvette',
        )
        ..ambush = hide
        ..patrol = e.alerted ? [land.nearestSea(at.toward(p, 1800)), near(500)] : [near(1100), near(900), p],
    );
  }

  final battle = Battle(
    size: field,
    seed: seed,
    terrain: land,
    ground: e.region.image,
    ships: [...fleet, ...foes],
    sites: sites,
    objectives: [
      if (sites.any((s) => s.kind == SiteKind.radar))
        Objective('Destruir la estación de radar', (b) => !b.sites.any((s) => s.kind == SiteKind.radar && s.alive), primary: !e.landing),
      if (sites.any((s) => s.kind == SiteKind.battery)) Objective('Silenciar las baterías', (b) => b.batteriesDown),
      if (e.landing) Objective('Desembarcar en ${e.place}', (b) => b.landing >= Battle.landingTime),
      if (foes.isNotEmpty) Objective('Hundir o expulsar a los barcos de Vorn', _expelled, primary: sites.isEmpty),
      if (sites.isEmpty)
        Objective('No perder ningún barco', (b) => b.ships.where((s) => s.side == Side.auria).every((s) => s.alive), primary: false)
      else
        Objective('No dañar el puerto civil', (b) => b.civilDamage < 20, primary: false),
    ],
  );
  // La flota llega navegando, no aparece parada.
  for (final s in fleet) {
    s.speed = s.maxSpeed * 0.6;
  }
  battle.orderGroup(fleet, at + V2.polar(heading, 900));
  if (e.intel || !e.alerted) {
    for (final s in foes) {
      if (s.ambush && !e.intel) continue;
      battle.tracks[Side.auria]![s] = Track(s.pos)
        ..identified = true
        ..age = -60; // el informe caduca a los 76 s
    }
  }
  return battle;
}

List<Site> _sites(Engagement e) {
  if (e.place == null) return [];
  final out = <Site>[];
  var batteries = 0;
  for (final (kind, at) in e.region.sites) {
    out.add(switch (kind) {
      SiteKind.battery => Site(
        kind,
        'Batería ${batteries++ == 0 ? 'principal' : 'secundaria'}',
        at,
        missiles: e.supply >= 60 ? 4 : (e.supply >= 30 ? 2 : 0),
      )..hull = e.defector && batteries == 1 ? 0 : 70,
      SiteKind.radar => Site(kind, 'Radar de ${e.place}', at),
      // Un depósito vacío no recarga nada: cuenta como destruido.
      SiteKind.depot => Site(kind, 'Depósito de ${e.place}', at)..hull = e.supply < 30 ? 0 : 70,
      SiteKind.port => Site(kind, 'Puerto de ${e.place}', at, hull: 200)..hull = e.shelled ? 50 : 200,
    });
  }
  return out;
}

/// Punto de entrada: en el borde por el que llegas, con mar y lejos de las baterías.
V2 _entry(Terrain land, V2 field, double approach, List<Site> sites, V2 center) {
  final hub = land.nearestSea(center);
  V2? best;
  var score = double.infinity;
  for (var i = 0; i < 48; i++) {
    final a = i * math.pi / 24, c = math.cos(a), s = math.sin(a);
    final k = math.min((field.x / 2 - 700) / math.max(c.abs(), 1e-6), (field.y / 2 - 600) / math.max(s.abs(), 1e-6));
    final p = center + V2(c * k, s * k);
    if (!_spots.every((o) => land.navigable(p + o)) || land.path(p, hub).isEmpty) continue;
    final battery = sites.where((s) => s.kind == SiteKind.battery).fold(9999.0, (m, s) => math.min(m, s.pos.dist(p)));
    final v = angleDiff(approach, a).abs() + math.max(0, 3900 - battery) / 500;
    if (v < score) (best, score) = (p, v);
  }
  return best ?? hub;
}

V2 _station(Terrain land, V2 field, V2 fleet, V2? guard, List<Ship> others, math.Random r, {required bool hide}) {
  V2? best;
  var score = -double.infinity;
  for (var i = 0; i < 160; i++) {
    final p = V2(500 + r.nextDouble() * (field.x - 1000), 450 + r.nextDouble() * (field.y - 900));
    final d = p.dist(fleet);
    if (!land.navigable(p) || d < 3300 || others.any((o) => o.pos.dist(p) < 450)) continue;
    var v = -(d - (hide ? 3700 : 4700)).abs() / 1000;
    if (guard != null) v -= p.dist(guard) / 700;
    if (hide && !land.sight(p, fleet)) v += 3;
    if (v > score && land.path(p, fleet).isNotEmpty) (best, score) = (p, v);
  }
  return best ?? land.nearestSea(field * 0.5);
}
