/// Ciudades y bases del Estrecho. El lugar es real; los bandos, no.
library;

enum Owner {
  auria('Bandera de Auria'),
  vorn('Ocupada por Vorn'),
  siege('Ciudad sitiada');

  const Owner(this.label);
  final String label;
}

class BaseDef {
  const BaseDef(
    this.id,
    this.name,
    this.kind,
    this.owner, {
    this.supply = 100,
    this.guard = const [],
    this.landing = true,
    this.sees = 26,
    required this.value,
    required this.history,
    this.freed = '',
  });

  final String id, name, kind;
  final Owner owner;
  final double supply;

  /// Clases de los barcos que nunca dejan la base.
  final List<String> guard;
  final bool landing;

  /// Alcance de sus vigías, en km.
  final double sees;

  /// Por qué importa: lo que gana quien la tiene.
  final String value;
  final String history;

  /// Qué ocurre al liberarla.
  final String freed;
}

const baseDefs = [
  BaseDef(
    'fuyaira',
    'Fuyaira',
    'Puerto base',
    Owner.auria,
    sees: 34,
    value: 'Tu único puerto seguro. Aquí reparas, cargas y das salida a los convoyes de grano.',
    history:
        'Queda fuera del Estrecho, de cara al océano. Cuando se cerró el paso, todos los barcos del Golfo que estaban '
        'en la mar acabaron fondeados aquí, sin sitio adonde ir.',
  ),
  BaseDef(
    'dubai',
    'Dubái',
    'Puerto aliado',
    Owner.siege,
    sees: 30,
    value: 'Tres millones de personas con comida para pocos días. Cada convoy que llega les da uno más. Si se agotan, la guerra termina.',
    history:
        'Vorn no la ha atacado: solo ha cerrado la puerta. Las grúas siguen iluminadas toda la noche para que '
        'cualquier barco que entre sepa que lo esperan.',
  ),
  BaseDef(
    'jasab',
    'Jasab',
    'Base de lanchas',
    Owner.vorn,
    supply: 72,
    guard: ['corvette'],
    value: 'Un puerto entre fiordos, en pleno Estrecho. Si lo liberas, podrás reparar y cargar sin volver a Fuyaira.',
    history:
        'Los pescadores conocen cada recodo de los fiordos y llevan un mes contando en voz baja las corbetas que '
        'entran y salen. Falta quien les pregunte.',
    freed: 'Al arriar la bandera de Vorn, los pescadores sacan las barcas y escoltan al Albor hasta el muelle.',
  ),
  BaseDef(
    'larak',
    'Larak',
    'Isla radar',
    Owner.vorn,
    supply: 78,
    guard: ['corvette'],
    landing: false,
    sees: 72,
    value: 'Su radar ve todo el Estrecho y guía a las patrullas hacia ti y hacia tus convoyes. Si cae, los ojos pasan a ser tuyos.',
    history:
        'Una isla de sal y roca con cuatrocientos vecinos y una antena que gira día y noche. '
        'Los niños la llaman «la lavadora».',
    freed: 'La antena de Larak se detiene. Por la tarde vuelve a girar, esta vez para vosotros.',
  ),
  BaseDef(
    'abumusa',
    'Abu Musa',
    'Isla de misiles',
    Owner.vorn,
    supply: 66,
    guard: ['corvette'],
    value: 'Guarda la entrada de poniente. Mientras sea de Vorn, le seguirán llegando barcos de refuerzo.',
    history:
        'Un islote con un solo cerro que ha cambiado de bandera tantas veces que en la escuela guardan una caja '
        'con todas.',
    freed: 'En Abu Musa sacan la caja de las banderas y os preguntan cuál toca ahora.',
  ),
  BaseDef(
    'bandar',
    'Bandar Abbas',
    'Cuartel general de Vorn',
    Owner.vorn,
    supply: 92,
    guard: ['corvette'],
    sees: 34,
    value: 'El mando de la ocupación. Si liberas la ciudad, el bloqueo termina.',
    history:
        'El mayor puerto del Estrecho. Vorn lo tomó en una noche y desde entonces nadie enciende las luces del paseo. '
        'Hay doscientas familias refugiadas en los almacenes del muelle.',
    freed: 'El primer bote toca el muelle a las 06:12. Nadie dispara.',
  ),
];

BaseDef baseDef(String id) => baseDefs.firstWhere((b) => b.id == id);
