/// Catálogo de barcos. Para añadir uno: dibújalo en art/ships.py y descríbelo aquí.
library;

enum Side {
  auria('República de Auria'),
  vorn('Dominio de Vorn'),

  /// Tráfico neutral. No lucha y nadie le dispara.
  civil('Bandera neutral');

  const Side(this.label);
  final String label;
}

class ShipClass {
  const ShipClass({
    required this.id,
    required this.name,
    required this.type,
    required this.side,
    required this.length,
    required this.beam,
    required this.imageLength,
    required this.imageBeam,
    required this.displacement,
    required this.crew,
    required this.year,
    required this.hull,
    required this.speed,
    required this.turn,
    required this.radar,
    required this.asm,
    required this.asmRange,
    required this.asmDamage,
    required this.salvo,
    required this.sam,
    required this.samRange,
    required this.samPk,
    required this.channels,
    required this.ciws,
    required this.gunDamage,
    required this.gunRange,
    this.jets = 0,
    this.helis = 0,
    this.decoys = 3,
    required this.role,
    required this.history,
    required this.strength,
    required this.weakness,
  });

  final String id, name, type;
  final Side side;

  /// Medidas en metros; velocidad en metros por segundo. image*: lo que abarca el sprite, incluido su margen.
  final double length, beam, imageLength, imageBeam;
  final int displacement, crew, year;

  final double hull, speed, turn, radar;

  /// Misiles antibuque.
  final int asm, salvo;
  final double asmRange, asmDamage;

  /// Misiles antiaéreos. channels: blancos simultáneos.
  final int sam, channels;
  final double samRange, samPk;

  final int ciws;
  final double gunDamage, gunRange;
  final int jets, helis, decoys;

  final String role, history, strength, weakness;

  /// «clase Albor», para usar dentro de una frase.
  String get inText => name.replaceFirst('Clase', 'clase');
  String get topImage => 'assets/ships/${id}_top.webp';
  String get sideImage => 'assets/ships/${id}_side.webp';
}

const carrier = ShipClass(
  id: 'carrier',
  name: 'Clase Albor',
  type: 'Portaaviones de asalto',
  side: Side.auria,
  length: 232,
  beam: 50,
  imageLength: 238.9,
  imageBeam: 61.2,
  displacement: 34200,
  crew: 1180,
  year: 2009,
  hull: 320,
  speed: 14.5,
  turn: 0.008,
  radar: 10500,
  asm: 0,
  asmRange: 0,
  asmDamage: 0,
  salvo: 0,
  sam: 16,
  samRange: 3000,
  samPk: 0.5,
  channels: 2,
  ciws: 4,
  gunDamage: 0,
  gunRange: 0,
  jets: 8,
  helis: 2,
  decoys: 4,
  role: 'Mando del grupo, ala embarcada y tropas de desembarco. Es el único barco que puede tomar una ciudad.',
  history:
      'Los astilleros de Lindar lo empezaron como buque hospital. La crisis del Estrecho cambió los planos a mitad de obra: '
      'donde iban los quirófanos hoy está el hangar. La dotación veterana aún llama «la enfermería» a la cubierta 4.',
  strength: 'Ve y golpea más lejos que nadie sin exponerse.',
  weakness: 'Lento, enorme y sin artillería. Si se queda solo, está perdido.',
);

const destroyer = ShipClass(
  id: 'destroyer',
  name: 'Clase Centinela',
  type: 'Destructor de defensa aérea',
  side: Side.auria,
  length: 154,
  beam: 20,
  imageLength: 156,
  imageBeam: 22,
  displacement: 7800,
  crew: 212,
  year: 2014,
  hull: 160,
  speed: 16.5,
  turn: 0.015,
  radar: 12000,
  asm: 24,
  asmRange: 13000,
  asmDamage: 34,
  salvo: 8,
  sam: 40,
  samRange: 6200,
  samPk: 0.56,
  channels: 4,
  ciws: 2,
  gunDamage: 5,
  gunRange: 4200,
  helis: 1,
  role: 'Paraguas del grupo: derriba misiles dirigidos a cualquier barco propio dentro de su alcance.',
  history:
      'Nació de una derrota. En el cabo Merrin, cuatro misiles hundieron al Halcón en once minutos y el país lo vio en directo. '
      'El Centinela se diseñó para una sola frase del informe final: «Nunca más sin cobertura».',
  strength: 'Tres blancos a la vez y el mejor radar de la flota.',
  weakness: 'Su radar encendido se oye desde muy lejos.',
);

const frigate = ShipClass(
  id: 'frigate',
  name: 'Clase Marea',
  type: 'Fragata polivalente',
  side: Side.auria,
  length: 124,
  beam: 16.4,
  imageLength: 126,
  imageBeam: 18.4,
  displacement: 3900,
  crew: 128,
  year: 2018,
  hull: 105,
  speed: 15.6,
  turn: 0.018,
  radar: 9000,
  asm: 16,
  asmRange: 12000,
  asmDamage: 32,
  salvo: 8,
  sam: 20,
  samRange: 4000,
  samPk: 0.48,
  channels: 2,
  ciws: 1,
  gunDamage: 4,
  gunRange: 4000,
  helis: 1,
  role: 'Exploradora. Navega en silencio, encuentra al enemigo y golpea primero.',
  history:
      'Pagada por suscripción popular en los puertos pesqueros del norte. En su cámara hay una placa con 40.112 nombres. '
      'Ninguno es de un ministro.',
  strength: 'Rápida y ágil. Ideal como vigía adelantada.',
  weakness: 'Casco ligero: dos impactos la dejan fuera de combate.',
);

const cruiser = ShipClass(
  id: 'cruiser',
  name: 'Clase Voivoda',
  type: 'Crucero lanzamisiles',
  side: Side.vorn,
  length: 186,
  beam: 21.5,
  imageLength: 188,
  imageBeam: 23.9,
  displacement: 11900,
  crew: 480,
  year: 1988,
  hull: 230,
  speed: 16,
  turn: 0.011,
  radar: 12500,
  asm: 24,
  asmRange: 16500,
  asmDamage: 44,
  salvo: 8,
  sam: 36,
  samRange: 6200,
  samPk: 0.5,
  channels: 3,
  ciws: 4,
  gunDamage: 7,
  gunRange: 4600,
  role: 'Asesino de portaaviones. Dieciséis tubos pesados pensados para una sola andanada.',
  history:
      'El último de su clase. Vorn vendió los demás como chatarra para pagar la reforma de este. '
      'Su almirante duerme a bordo desde hace seis años y dicen que no ha vuelto a pisar tierra.',
  strength: 'Pega desde más lejos que tú y pega más fuerte.',
  weakness: 'Electrónica antigua: una andanada grande y simultánea lo satura.',
);

const raider = ShipClass(
  id: 'raider',
  name: 'Clase Burian',
  type: 'Destructor',
  side: Side.vorn,
  length: 142,
  beam: 17.4,
  imageLength: 144,
  imageBeam: 19.4,
  displacement: 6300,
  crew: 260,
  year: 1997,
  hull: 140,
  speed: 16.5,
  turn: 0.015,
  radar: 10500,
  asm: 16,
  asmRange: 12500,
  asmDamage: 32,
  salvo: 8,
  sam: 22,
  samRange: 4800,
  samPk: 0.44,
  channels: 2,
  ciws: 2,
  gunDamage: 5,
  gunRange: 4200,
  role: 'Caballo de batalla de Vorn: escolta, patrulla y castigo.',
  history:
      'Construido para el hielo del norte y destinado al Estrecho por castigo político. '
      'Las tuberías revientan con el calor y la dotación pinta las averías en el mamparo del comedor, con fecha.',
  strength: 'Equilibrado y resistente.',
  weakness: 'Solo atiende dos blancos aéreos a la vez.',
);

const corvette = ShipClass(
  id: 'corvette',
  name: 'Clase Avispa',
  type: 'Corbeta lanzamisiles',
  side: Side.vorn,
  length: 66,
  beam: 11.4,
  imageLength: 70.6,
  imageBeam: 13.6,
  displacement: 560,
  crew: 38,
  year: 2003,
  hull: 52,
  speed: 20,
  turn: 0.03,
  radar: 7000,
  asm: 4,
  asmRange: 10000,
  asmDamage: 30,
  salvo: 4,
  sam: 4,
  samRange: 2200,
  samPk: 0.35,
  channels: 1,
  ciws: 1,
  gunDamage: 3,
  gunRange: 3400,
  decoys: 1,
  role: 'Emboscada costera. Espera apagada tras una isla, dispara y huye.',
  history:
      'Se fabrican en un antiguo astillero de yates. Vorn las considera munición: '
      'sus comandantes tienen de media veintiséis años.',
  strength: 'Pequeña, veloz y difícil de ver.',
  weakness: 'Un solo impacto suele bastar.',
);

const freighter = ShipClass(
  id: 'freighter',
  name: 'Clase Ludmila',
  type: 'Granelero',
  side: Side.civil,
  length: 168,
  beam: 27,
  imageLength: 170,
  imageBeam: 29,
  displacement: 41000,
  crew: 24,
  year: 2006,
  hull: 150,
  speed: 8,
  turn: 0.007,
  radar: 5000,
  asm: 0,
  asmRange: 0,
  asmDamage: 0,
  salvo: 0,
  sam: 0,
  samRange: 0,
  samPk: 0,
  channels: 0,
  ciws: 0,
  gunDamage: 0,
  gunRange: 0,
  decoys: 0,
  role: 'Lleva grano, combustible o repuestos. Sin él, los puertos del Estrecho duran días.',
  history:
      'Hay ochocientos iguales por el mundo y ninguno sale en las noticias hasta que falta. '
      'La tripulación cobra lo mismo con guerra que sin ella.',
  strength: 'Aguanta más castigo del que parece.',
  weakness: 'Lento y sin defensa alguna.',
);

const shipClasses = [carrier, destroyer, frigate, cruiser, raider, corvette, freighter];
ShipClass shipClass(String id) => shipClasses.firstWhere((c) => c.id == id);
