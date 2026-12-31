/// Escenarios: mapas, despliegue enemigo y objetivos de cada operación.
library;

import 'battle.dart';
import 'specs.dart';
import 'units.dart';
import 'v2.dart';

/// Decisiones de la historia que cambian el combate.
class ScenarioFlags {
  const ScenarioFlags({this.alerted = false, this.intel = false, this.portShelled = false, this.defector = false});

  /// El enemigo sabe que vienes: sus barcos salen a buscarte.
  final bool alerted;

  /// Conoces de antemano el despliegue naval enemigo.
  final bool intel;

  /// El puerto fue bombardeado antes: menos escoltas, ciudad arrasada.
  final bool portShelled;

  /// Un oficial enemigo desactiva una batería.
  final bool defector;
}

const _world = V2(9000, 6000);

const _islet1 = V2(700, 520);
const _islet2 = V2(560, 640);

Island _smallA(V2 p) => Island('assets/world/islet1.webp', p, _islet1, const [(V2(-110, 0), 165), (V2(110, 10), 165)]);
Island _smallB(V2 p) => Island('assets/world/islet2.webp', p, _islet2, const [(V2(0, -90), 180), (V2(0, 90), 180)]);

Island _talos(V2 p) => Island('assets/world/talos.webp', p, const V2(1200, 860), const [
  (V2(-300, -10), 240),
  (V2(0, -100), 310),
  (V2(300, -40), 230),
  (V2(0, 170), 235),
]);

Island _kessar(V2 p) => Island('assets/world/kessar.webp', p, const V2(1840, 1300), const [
  (V2(-450, -60), 390),
  (V2(0, -80), 510),
  (V2(430, -30), 430),
  (V2(-180, 270), 260),
  (V2(180, 270), 260),
]);

Ship _enemy(
  ShipClass c,
  String name,
  double x,
  double y, {
  bool radar = false,
  bool ambush = false,
  List<V2> patrol = const [],
  double heading = 3.14,
}) => Ship(id: name, name: name, cls: c, pos: V2(x, y), heading: heading, radarOn: radar)
  ..ambush = ambush
  ..patrol = patrol;

bool _sunkAll(Battle b) => b.fleet(Side.vorn).isEmpty;
bool _siteDown(Battle b, SiteKind k) => !b.sites.any((s) => s.kind == k && s.alive);

/// Coloca la flota del jugador en formación a poniente.
void deploy(List<Ship> fleet, V2 at) {
  const spots = [V2(0, 0), V2(420, -260), V2(780, 220), V2(350, 420)];
  for (var i = 0; i < fleet.length; i++) {
    fleet[i]
      ..pos = at + spots[i % spots.length]
      ..heading = 0;
  }
}

Battle buildScenario(int op, List<Ship> fleet, ScenarioFlags f, {int seed = 1}) {
  final battle = switch (op) {
    0 => _firstLight(fleet, f, seed),
    1 => _talosOp(fleet, f, seed),
    _ => _kessarOp(fleet, f, seed),
  };
  if (f.intel) {
    for (final s in battle.fleet(Side.vorn)) {
      battle.tracks[Side.auria]![s] = Track(s.pos)
        ..identified = true
        ..age = -60; // el informe caduca a los 76 s
    }
  }
  return battle;
}

Battle _firstLight(List<Ship> fleet, ScenarioFlags f, int seed) {
  deploy(fleet, const V2(900, 3000));
  return Battle(
    size: _world,
    seed: seed,
    islands: [_smallA(const V2(4300, 1900)), _smallB(const V2(5200, 4100)), _smallA(const V2(7300, 3300))],
    ships: [
      ...fleet,
      _enemy(raider, 'Burian', 7000, 2300, radar: true, patrol: const [V2(5900, 2900), V2(6700, 4500), V2(7100, 2200)]),
      _enemy(corvette, 'Avispa 3', 4900, 1640, ambush: !f.alerted),
      _enemy(corvette, 'Avispa 7', 5720, 4330, ambush: !f.alerted, patrol: f.alerted ? const [V2(2600, 3600), V2(4200, 3000)] : const []),
      _enemy(corvette, 'Avispa 5', 7600, 3900, patrol: const [V2(6300, 3400), V2(7600, 4300)]),
    ],
    sites: [],
    objectives: [
      const Objective('Hundir o expulsar a la patrulla de Vorn', _sunkAll),
      Objective('No perder ningún barco', (b) => b.ships.where((s) => s.side == Side.auria).every((s) => s.alive), primary: false),
    ],
  );
}

Battle _talosOp(List<Ship> fleet, ScenarioFlags f, int seed) {
  deploy(fleet, const V2(800, 4600));
  const at = V2(6100, 2300);
  return Battle(
    size: _world,
    seed: seed,
    islands: [_talos(at), _smallB(const V2(3300, 3100)), _smallA(const V2(5900, 4900))],
    ships: [
      ...fleet,
      _enemy(raider, 'Kurgan', 7300, 3100, patrol: const [V2(5200, 3500), V2(7300, 3000)]),
      _enemy(raider, 'Irbis', 4700, 700, radar: true, patrol: const [V2(4100, 1700), V2(5000, 600)]),
      _enemy(corvette, 'Avispa 1', 5450, 4300, ambush: true),
      _enemy(corvette, 'Avispa 9', 4900, 1500, patrol: const [V2(4600, 2600), V2(4900, 1300)]),
    ],
    sites: [
      Site(SiteKind.radar, 'Radar de Talos', at + const V2(-10, -195)),
      Site(SiteKind.battery, 'Batería Este', at + const V2(320, -20), missiles: 4),
      Site(SiteKind.depot, 'Depósito de Talos', at + const V2(-270, 20), hull: 60),
      Site(SiteKind.port, 'Puerto de Talos', at + const V2(0, 200), hull: 120),
    ],
    objectives: [
      Objective('Destruir la estación de radar', (b) => _siteDown(b, SiteKind.radar)),
      Objective('Silenciar la batería costera', (b) => _siteDown(b, SiteKind.battery)),
      Objective('No dañar el puerto civil', (b) => b.civilDamage < 20, primary: false),
      const Objective('Hundir o expulsar a la escolta', _sunkAll, primary: false),
    ],
  );
}

Battle _kessarOp(List<Ship> fleet, ScenarioFlags f, int seed) {
  deploy(fleet, const V2(700, 4700));
  const at = V2(6500, 2200);
  final west = Site(SiteKind.battery, 'Batería Oeste', at + const V2(-540, -190), missiles: 4);
  if (f.defector) west.hull = 0;
  return Battle(
    size: _world,
    seed: seed,
    islands: [_kessar(at), _smallA(const V2(3500, 2100)), _smallB(const V2(4000, 4700))],
    ships: [
      ...fleet,
      _enemy(cruiser, 'Voivoda', 7600, 4300, patrol: const [V2(5600, 4300), V2(7700, 4100)]),
      _enemy(raider, 'Sarmat', 5300, 3600, radar: true, patrol: const [V2(4900, 3300), V2(6300, 4200)]),
      if (!f.portShelled) _enemy(corvette, 'Avispa 12', 4350, 4100, ambush: true),
      _enemy(corvette, 'Avispa 14', 5000, 1100, patrol: const [V2(4600, 2300), V2(5100, 1000)]),
    ],
    sites: [
      Site(SiteKind.radar, 'Radar de Kessar', at + const V2(245, -395)),
      west,
      Site(SiteKind.battery, 'Batería Este', at + const V2(600, 0), missiles: 4),
      Site(SiteKind.depot, 'Polvorín de Kessar', at + const V2(-520, 100), hull: 70),
      Site(SiteKind.port, 'Puerto de Kessar', at + const V2(0, 240), hull: f.portShelled ? 90 : 200)..hull = f.portShelled ? 50 : 200,
    ],
    objectives: [
      Objective('Silenciar las baterías', (b) => b.batteriesDown),
      Objective('Desembarcar en Kessar', (b) => b.landing >= Battle.landingTime),
      Objective('Hundir el crucero Voivoda', (b) => !b.ships.any((s) => s.cls.id == 'cruiser' && s.alive), primary: false),
      Objective('Tomar la ciudad intacta', (b) => b.civilDamage < 25, primary: false),
    ],
  );
}
