import 'dart:math' as math;

import 'helm.dart';
import 'specs.dart';
import 'v2.dart';

enum ShipSystem {
  propulsion('Propulsión'),
  sensors('Sensores'),
  weapons('Armas'),
  deck('Cubierta de vuelo');

  const ShipSystem(this.label);
  final String label;
}

enum DamageControl {
  fire('Incendios'),
  flood('Inundación'),
  systems('Sistemas');

  const DamageControl(this.label);
  final String label;
}

/// Rasgo del comandante: cambia cómo rinde su barco.
enum Trait {
  gunner('Artillero', 'Cañones un 30 % más precisos.'),
  engineer('Ingeniera', 'Control de averías un 40 % más rápido.'),
  hunter('Cazadora', 'Navegando en silencio la detectan un 25 % más tarde.'),
  shield('Escudo', 'Defensa aérea un 10 % más certera.'),
  none('Sin rasgo', '');

  const Trait(this.label, this.effect);
  final String label, effect;
}

/// Todo lo que puede recibir un impacto.
abstract class Unit {
  Unit(this.name, this.side, this.pos, this.hull, this.maxHull);

  final String name;
  final Side side;
  V2 pos;
  double hull;
  final double maxHull;

  bool get alive => hull > 0;
  double get health => (hull / maxHull).clamp(0, 1);
  double get radius;
}

class Ship extends Unit {
  Ship({
    required this.id,
    required String name,
    required this.cls,
    required V2 pos,
    double heading = 0,
    double? hull,
    int? asm,
    int? sam,
    int? jets,
    this.trait = Trait.none,
    this.veterancy = 0,
    this.radarOn = false,
  }) : helm = Helm(heading: heading),
       asm = asm ?? cls.asm,
       sam = sam ?? cls.sam,
       jets = jets ?? cls.jets,
       helis = cls.helis,
       decoys = cls.decoys,
       channelBusy = List.filled(cls.channels, 0),
       super(name, cls.side, pos, hull ?? cls.hull, cls.hull);

  final String id;
  final ShipClass cls;
  final Trait trait;

  /// 0..3. Cada nivel mejora un 4 % la defensa y la puntería.
  final int veterancy;

  final Helm helm;
  double get heading => helm.heading;
  set heading(double v) => helm.heading = v;
  double get speed => helm.speed;
  set speed(double v) => helm.speed = v;
  V2? dest;

  /// Blanco al que tiene orden de batir: se pone a tiro y dispara sin que haya que repetírselo.
  Unit? prey;

  /// Velocidad que no pasa: así una flota llega junta.
  double pace = double.infinity;

  /// Puntos por los que pasa hasta [dest] rodeando la costa.
  List<V2> route = [];

  double fire = 0, flood = 0;
  final Map<ShipSystem, double> systems = {for (final s in ShipSystem.values) s: 1.0};
  DamageControl focus = DamageControl.fire;

  int asm, sam, jets, helis, decoys;
  bool radarOn;
  bool holdFire = false;
  double decoyT = 0, asmCool = 0, gunCool = 0, ciwsCool = 0, deckCool = 0;
  final List<double> channelBusy;

  // Registro para el historial del barco.
  int kills = 0, hitsTaken = 0, intercepts = 0;

  // Memoria de la IA.
  List<V2> patrol = const [];
  int patrolIndex = 0;
  bool ambush = false, fleeing = false, withdrawn = false;
  double aiCool = 0;

  @override
  bool get alive => hull > 0 && !withdrawn;

  @override
  double get radius => cls.length * 0.42;

  double sys(ShipSystem s) => systems[s]!;
  double get skill => 1 + veterancy * 0.04;
  double get radarRange => radarOn ? cls.radar * (0.35 + 0.65 * sys(ShipSystem.sensors)) : 0;
  double get maxSpeed => cls.speed * (0.25 + 0.75 * sys(ShipSystem.propulsion)) * (1 - 0.5 * flood);
  bool get canLaunchMissiles => asm > 0 && asmCool <= 0 && sys(ShipSystem.weapons) > 0.25;
  bool get canFly => deckCool <= 0 && sys(ShipSystem.deck) > 0.35;
}

enum SiteKind {
  battery('Batería costera', 'Misiles antibuque. Dispara a lo que vea su radar.'),
  radar('Estación de radar', 'Los ojos de la isla. Sin ella, las baterías quedan casi ciegas.'),
  depot('Depósito de munición', 'Mientras exista, las baterías se recargan.'),
  port('Puerto civil', 'Destruirlo castiga a la población. La historia lo recordará.');

  const SiteKind(this.label, this.info);
  final String label, info;
}

class Site extends Unit {
  Site(this.kind, String name, V2 pos, {double hull = 70, this.missiles = 0}) : super(name, Side.vorn, pos, hull, hull);

  final SiteKind kind;
  int missiles;
  double cool = 0, reload = 0;

  static const range = 2700.0;

  @override
  double get radius => kind == SiteKind.port ? 90 : 36;
}

class Missile {
  Missile(this.side, this.pos, this.target, this.aim, this.damage, this.shooter) : heading = (aim - pos).angle;

  static const speed = 230.0;

  final Side side;
  final Ship? shooter;
  V2 pos, aim;
  double heading, damage;

  /// Blanco asignado; el buscador puede engancharse a otro al llegar.
  Unit target;
  bool locked = false, lost = false, alive = true;
  double decoyCheck = 0;
  int engaged = 0;
}

/// Misil antiaéreo en vuelo contra un misil o una patrulla aérea.
class Interceptor {
  Interceptor(this.pos, this.from, this.pk, {this.missile, this.flight});
  static const speed = 420.0;
  V2 pos;
  final Ship? from;
  final double pk;
  final Missile? missile;
  final Flight? flight;
  bool alive = true;
}

class Shell {
  Shell(this.pos, this.aim, this.target, this.damage, this.hit, this.shooter);
  static const speed = 520.0;
  V2 pos;
  final V2 aim;
  final Unit target;
  final double damage;
  final bool hit;
  final Ship shooter;
  bool alive = true;
}

enum FlightTask { patrol, strike, scout }

class Flight {
  Flight(this.home, this.task, this.count, this.dest, {this.target}) : pos = home.pos, heading = home.heading;

  final Ship home;
  final FlightTask task;
  int count;
  V2 pos, dest;
  double heading;
  Unit? target;
  double station = 0;
  bool returning = false;
  int shots = 4;
  double cool = 0;

  Side get side => home.side;
  bool get isHeli => task == FlightTask.scout;
  double get speed => isHeli ? 95 : 190;
  double get vision => isHeli ? 1150 : 1500;
  double get endurance => isHeli ? 110 : 80;
}

/// Lo que un bando cree saber de una unidad enemiga.
class Track {
  Track(this.pos);
  V2 pos;

  /// true: posición exacta. false: solo se oye su radar.
  bool firm = false;

  /// Alguna vez se vio con claridad: se conoce su clase.
  bool identified = false;
  double age = 0;
  V2 noise = V2.zero;
}

math.Random seeded(int seed) => math.Random(seed);
