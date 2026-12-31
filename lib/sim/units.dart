import 'dart:math' as math;

import 'helm.dart';
import 'specs.dart';
import 'squad.dart';
import 'v2.dart';

enum ShipSystem {
  propulsion('Propulsión'),
  sensors('Sensores'),
  weapons('Armas'),
  deck('Cubierta de vuelo');

  const ShipSystem(this.label);
  final String label;
}

enum DamageControl { fire, flood, systems }

/// Lo que un comandante aprende y su barco aplica solo.
enum Perk {
  gunner('Artillería', 'Cañones un 30 % más precisos.'),
  engineer('Averías', 'Apaga fuegos y achica agua un 40 % más rápido.'),
  quiet('Marcha silenciosa', 'Sin radar, lo descubren un 25 % más tarde.'),
  shield('Defensa aérea', 'Sus antiaéreos aciertan un 12 % más.'),
  loader('Recarga rápida', 'Vuelve a tener listos los misiles un 35 % antes.'),
  lookout('Buen oído', 'Su radar alcanza un 20 % más.'),
  engines('Máquinas afinadas', 'Un 10 % más de velocidad.');

  const Perk(this.label, this.effect);
  final String label, effect;
}

/// Comandante de un barco tuyo. Gana experiencia con lo que hace su dotación.
class Officer {
  Officer(this.name, Perk first, {this.xp = 0}) : perks = {first};
  Officer.fromJson(Map<String, dynamic> j)
    : name = j['name'],
      perks = {for (final p in j['perks']) Perk.values.byName(p)},
      xp = (j['xp'] as num).toDouble();

  final String name;
  final Set<Perk> perks;
  double xp;

  static const _steps = [100.0, 250.0, 450.0, 700.0];
  int get level => 1 + _steps.where((s) => xp >= s).length;

  /// Avance hacia el siguiente nivel, de 0 a 1.
  double get progress =>
      level > _steps.length ? 1 : (xp - (level == 1 ? 0 : _steps[level - 2])) / (_steps[level - 1] - (level == 1 ? 0 : _steps[level - 2]));

  /// Mejoras ganadas y sin elegir.
  int get pending => math.max(0, level - perks.length);

  /// Las dos que se ofrecen ahora. Siempre las mismas para el mismo comandante y nivel.
  List<Perk> get offer => pending == 0
      ? const []
      : (Perk.values.where((p) => !perks.contains(p)).toList()..shuffle(math.Random(name.length * 31 + perks.length))).take(2).toList();

  Map<String, dynamic> toJson() => {
    'name': name,
    'perks': [for (final p in perks) p.name],
    'xp': xp,
  };
}

/// Todo lo que puede recibir un impacto.
abstract class Unit {
  Unit(this.name, this.side, this.pos, this.hull, this.maxHull);

  final String name;
  Side side;
  V2 pos;
  double hull;
  final double maxHull;

  bool get alive => hull > 0;
  double get health => (hull / maxHull).clamp(0, 1);
  double get radius;
}

class Ship extends Unit {
  Ship(String name, this.cls, V2 pos, {Side? side, double heading = 0, this.officer, this.cargo = ''})
    : helm = Helm(heading: heading),
      asm = cls.asm,
      sam = cls.sam,
      jets = cls.jets,
      helis = cls.helis,
      decoys = cls.decoys,
      channelBusy = List.filled(cls.channels, 0, growable: false),
      super(name, side ?? cls.side, pos, cls.hull, cls.hull);

  factory Ship.fromJson(Map<String, dynamic> j) {
    double d(String k) => (j[k] as num).toDouble();
    final s = Ship(
      j['name'],
      shipClass(j['cls']),
      V2(d('x'), d('y')),
      side: Side.values.byName(j['side']),
      heading: d('h'),
      officer: j['officer'] == null ? null : Officer.fromJson(j['officer']),
      cargo: j['cargo'],
    );
    final [int asm, int sam, int jets, int helis, int decoys, int kills, int stops, int hits] = List<int>.from(j['n']);
    return s
      ..hull = d('hull')
      ..speed = d('v')
      ..berth = j['berth']
      ..asm = asm
      ..sam = sam
      ..jets = jets
      ..helis = helis
      ..decoys = decoys
      ..kills = kills
      ..intercepts = stops
      ..hitsTaken = hits
      ..log.addAll(List<String>.from(j['log']));
  }

  Map<String, dynamic> toJson() => {
    'name': name, 'cls': cls.id, 'side': side.name, 'x': pos.x, 'y': pos.y, 'h': heading, 'v': speed, 'hull': hull, 'cargo': cargo, //
    'officer': officer?.toJson(), 'berth': berth, 'log': log,
    'n': [asm, sam, jets + away, helis + awayHelis, decoys, kills, intercepts, hitsTaken],
  };

  final ShipClass cls;
  final Officer? officer;

  /// Lo que lleva un mercante.
  final String cargo;
  final Helm helm;
  double get heading => helm.heading;
  double get speed => helm.speed;
  set speed(double v) => helm.speed = v;

  late Squad squad;

  /// Puerto en el que está amarrado.
  String? berth;

  // Gobierno. Lo decide su grupo: ir a un punto, o guardar un puesto junto a otro barco.
  List<V2> route = [];
  V2? get dest => route.lastOrNull;
  Ship? guide;
  V2 slot = V2.zero;
  double pace = double.infinity;

  /// Segundos que lleva maniobrando para esquivar.
  double evade = 0;

  double fire = 0, flood = 0;
  final Map<ShipSystem, double> systems = {for (final s in ShipSystem.values) s: 1.0};
  int asm, sam, jets, helis, decoys;
  bool radarOn = false;

  /// Aparatos en el aire o rearmándose.
  int away = 0, awayHelis = 0;
  double decoyT = 0, asmCool = 0, gunCool = 0, ciwsCool = 0, deckCool = 0;
  final List<double> channelBusy;

  /// Qué está haciendo ahora mismo, en palabras.
  String doing = '';

  int kills = 0, hitsTaken = 0, intercepts = 0;
  final List<String> log = [];

  bool get warship => cls.sam > 0;

  @override
  double get radius => cls.length * 0.42;

  bool has(Perk p) => officer?.perks.contains(p) ?? false;
  double sys(ShipSystem s) => systems[s]!;
  double get skill => 1 + ((officer?.level ?? 1) - 1) * 0.04;
  double get radarReach => cls.radar * (has(Perk.lookout) ? 1.2 : 1) * (0.35 + 0.65 * sys(ShipSystem.sensors));
  double get radarRange => radarOn ? radarReach : 0;
  double get maxSpeed => cls.speed * (has(Perk.engines) ? 1.1 : 1) * (0.3 + 0.7 * sys(ShipSystem.propulsion)) * (1 - 0.5 * flood);
  bool get armed => asm > 0 && sys(ShipSystem.weapons) > 0.25;
  bool get canFly => deckCool <= 0 && sys(ShipSystem.deck) > 0.35;
}

enum SiteKind {
  battery('Batería costera', 'Misiles antibuque. Dispara a lo que vea su radar.'),
  radar('Estación de radar', 'Los ojos de la base. Sin ella, las baterías solo ven lo que tienen delante.'),
  depot('Depósito de munición', 'Mientras exista, las baterías se recargan.'),
  port('Puerto civil', 'Tus barcos nunca le disparan.');

  const SiteKind(this.label, this.info);
  final String label, info;
}

class Site extends Unit {
  Site(this.kind, this.base, V2 pos, Side side, {this.missiles = 4}) : super(kind.label, side, pos, _hull(kind), _hull(kind));
  static double _hull(SiteKind k) => k == SiteKind.port ? 200 : 90;

  final SiteKind kind;

  /// Base a la que pertenece.
  final String base;
  int missiles;
  double cool = 0, reload = 0;

  static const range = 11000.0, radarRange = 14500.0, eyes = 5500.0;

  @override
  double get radius => kind == SiteKind.port ? 90 : 40;
}

class Missile {
  Missile(this.side, this.pos, this.target, this.aim, this.damage, this.shooter) : heading = (aim - pos).angle;

  /// Misil subsónico: cruza doce kilómetros de mapa en tres minutos de reloj.
  static const speed = 270.0, seeker = 2600.0;

  final Side side;
  final Ship? shooter;
  V2 pos, aim;
  double heading, damage;

  /// Blanco asignado; el buscador puede engancharse a otro al llegar.
  Unit target;
  bool locked = false, lost = false, alive = true;

  /// El otro bando lo ha detectado.
  bool known = false;
  double decoyCheck = 0;
  int engaged = 0;
}

/// Misil antiaéreo en vuelo contra un misil o una aeronave.
class Interceptor {
  Interceptor(this.pos, this.from, this.pk, {this.missile, this.flight});
  static const speed = 850.0;
  V2 pos;
  final Ship? from;
  final double pk;
  final Missile? missile;
  final Flight? flight;
  bool alive = true;
}

class Shell {
  Shell(this.pos, this.aim, this.target, this.damage, this.hit, this.shooter);
  static const speed = 780.0;
  V2 pos;
  final V2 aim;
  final Unit target;
  final double damage;
  final bool hit;
  final Ship shooter;
  bool alive = true;
}

enum FlightTask {
  patrol('Patrulla aérea'),
  strike('Pareja de ataque'),
  scout('Helicóptero');

  const FlightTask(this.label);
  final String label;
}

class Flight {
  Flight(this.home, this.task, this.count, this.dest, {this.target}) : pos = home.pos, heading = home.heading;

  final Ship home;
  final FlightTask task;
  int count;
  V2 pos, dest;
  double heading;
  Unit? target;
  double aloft = 0;
  bool returning = false;
  int shots = 4;
  double cool = 0;

  Side get side => home.side;
  bool get isHeli => task == FlightTask.scout;
  double get speed => isHeli ? 72 : 215;
  double get vision => isHeli ? 7000 : 9500;
  double get endurance => isHeli ? 620 : 480;
}

/// Lo que un bando cree saber de una unidad enemiga.
class Track {
  Track(this.pos);
  V2 pos;

  /// true: posición exacta. false: es lo último que se supo.
  bool firm = false;

  /// Alguna vez se vio con claridad: se conoce su clase.
  bool identified = false;

  /// Segundos desde la última noticia.
  double age = 0;
  V2 noise = V2.zero;

  static const memory = 900.0;
}
