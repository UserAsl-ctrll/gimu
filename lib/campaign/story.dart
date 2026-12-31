/// Guion: decisiones, órdenes de combate y finales. Todo el texto de la historia vive aquí.
library;

class Choice {
  const Choice(this.label, this.effect, this.result, {this.mando = 0, this.pueblo = 0, this.supplies = 0, this.flag});
  final String label;

  /// Lo que el jugador sabe antes de decidir.
  final String effect;
  final String result;
  final int mando, pueblo, supplies;
  final String? flag;
}

/// Una decisión de la campaña. El orden de [chapters] es el orden en que llegan.
class Chapter {
  const Chapter({
    required this.place,
    required this.lon,
    required this.lat,
    required this.scene,
    required this.dilemma,
    required this.choices,
  });

  final String place;

  /// Dónde ocurre, en el mapa.
  final double lon, lat;
  final List<(String, String)> scene;
  final String dilemma;
  final List<Choice> choices;
}

/// Órdenes para un combate y lo que se cuenta al ganarlo.
class Brief {
  const Brief(this.title, this.orders, this.advice, this.after);
  final String title, orders, advice, after;
}

class Ending {
  const Ending(this.title, this.text);
  final String title, text;
}

const intro = [
  'Hace cuarenta días, el Dominio de Vorn ocupó las dos orillas del Estrecho de Ormuz y cerró el paso. Por ahí pasa el grano de once países.',
  'Dubái resiste, sitiada, con comida para tres días.',
  'La República de Auria ha enviado lo que tiene a mano: tres barcos. Los llaman Grupo Siete.',
  'En la cámara de oficiales alguien talló una palabra antigua en la mesa: GIMU. El deber que nunca se termina de pagar.',
  'El almirante que mandaba el grupo murió anoche. Ahora mandas tú.',
];

const chapters = [
  Chapter(
    place: 'Golfo de Omán',
    lon: 56.62,
    lat: 25.30,
    scene: [
      ('Cap. Noor Haddad', 'Señal de socorro, a doce millas. Un mercante de Vorn, el Ludmila. Veintiséis tripulantes, incendio a bordo.'),
      ('Ministro Corvin Hale', 'Grupo Siete, aquí el Ministerio. No se detenga. Cada hora que pierda, su sorpresa vale menos.'),
      ('Cdte. Inés Roldán', 'Mi abuelo era pescador. En el mar no se pregunta la bandera.'),
    ],
    dilemma: 'El Ludmila se quema. Socorrerlo revelará tu posición a la patrulla enemiga.',
    choices: [
      Choice(
        'Socorrer al mercante',
        'La patrulla de la bocana sabrá dónde estás y saldrá a buscarte.',
        'Veinticuatro hombres suben al Albor envueltos en mantas. Uno de ellos repite un nombre: Bandar Abbas. Tiene allí a su mujer.',
        pueblo: 14,
        mando: -6,
        flag: 'rescate',
      ),
      Choice(
        'Mantener el rumbo',
        'Conservas la sorpresa. El Ministerio lo aprobará.',
        'La señal del Ludmila dura cuarenta minutos más. Nadie en el puente la apaga.',
        pueblo: -10,
        mando: 8,
      ),
    ],
  ),
  Chapter(
    place: 'A bordo del Albor',
    lon: 56.60,
    lat: 26.20,
    scene: [
      ('Cap. Teo Marchetti', 'Entre los náufragos hay un alférez de radar. Servía en Larak. Conoce la ronda de cada patrulla.'),
      ('Ministro Corvin Hale', 'Sáquele lo que sabe. No me cuente cómo.'),
      ('Alférez Milan Dorsk', 'Mi hermana vive en Bandar Abbas. No voy a ayudarles a bombardearla.'),
    ],
    dilemma: 'El alférez Dorsk sabe dónde está cada barco de Vorn. No quiere hablar.',
    choices: [
      Choice(
        'Autorizar el interrogatorio duro',
        'Verás a todos los barcos enemigos en el mapa durante un día.',
        'Habla al amanecer. Marchetti entrega el informe sin mirarte a los ojos.',
        mando: 8,
        pueblo: -14,
        flag: 'interrogatorio',
      ),
      Choice(
        'Tratarlo como a un náufrago',
        'Seguirás a ciegas. Quizá alguien lo recuerde más adelante.',
        'Dorsk cena con la dotación. Antes de dormir pide papel y escribe una carta a la batería oeste de Bandar Abbas.',
        mando: -5,
        pueblo: 10,
        flag: 'desertor',
      ),
    ],
  ),
  Chapter(
    place: 'Frente a Bandar Abbas',
    lon: 56.33,
    lat: 27.05,
    scene: [
      ('Ministro Corvin Hale', 'El Consejo quiere el puerto inutilizado antes del desembarco. Fuego naval, esta noche.'),
      ('Cap. Noor Haddad', 'En los almacenes del muelle hay doscientas familias refugiadas. Lo hemos visto con el dron.'),
      (
        'Almirante Dragan Sorel',
        'Aquí el Voivoda. Sé quién es usted y sé qué le han ordenado. Si va a venir, venga por mar abierto, lejos de las casas.',
      ),
    ],
    dilemma: 'Tienes una orden legal y firmada de bombardear el puerto.',
    choices: [
      Choice(
        'Cumplir la orden',
        'La guarnición pierde su corbeta y parte de sus misiles. Más suministros. Habrá muertos civiles.',
        'El Centinela dispara durante diecinueve minutos. Haddad pide que conste su protesta en el diario de a bordo.',
        mando: 14,
        pueblo: -28,
        supplies: 20,
        flag: 'bombardeo',
      ),
      Choice(
        'Negarte por escrito',
        'El enemigo estará al completo. El Ministerio recortará tus suministros.',
        'Firmas la negativa con tu nombre completo. A la media hora, los tres barcos han arriado e izado la bandera. Nadie lo ordenó.',
        mando: -16,
        pueblo: 16,
        supplies: -15,
      ),
    ],
  ),
];

/// Por base atacada, y además «mar», «convoy» y «escolta».
const briefs = {
  'mar': Brief(
    'Combate en la mar',
    'Los barcos de Vorn están a menos de siete kilómetros. Húndelos o expúlsalos.',
    'Su radar se oye antes de que él te vea. Quédate en silencio, explora con aviones o helicóptero '
        'y dispara tú primero con varios barcos a la vez.',
    'La mar se queda en silencio. La Marea recoge a once marineros de Vorn con vida.',
  ),
  'escolta': Brief(
    'Defensa del convoy',
    'Vorn se lanza contra los barcos de grano. Interponte y expúlsalos antes de que los alcancen.',
    'Ya saben que estáis ahí: enciende el radar, pon una patrulla aérea por delante y concentra el fuego.',
    'Los mercantes hacen sonar la sirena, uno detrás de otro, y siguen rumbo a Dubái.',
  ),
  'convoy': Brief(
    'Escolta de Vorn',
    'Dos corbetas protegen el convoy. Si las expulsas, la carga es tuya.',
    'Las corbetas son rápidas y aguantan poco. No dejes que se acerquen juntas.',
    'El convoy para máquinas y arría la bandera. Son conservas, combustible y repuestos.',
  ),
  'jasab': Brief(
    'Jasab',
    'Una batería guarda la boca del puerto y las lanchas se esconden entre los fiordos. Calla la batería, acerca el Albor y desembarca.',
    'Las montañas tapan la vista a los dos bandos: úsalas para acercarte. Sin depósito, la batería no se recarga.',
    'Al arriar la bandera de Vorn, los pescadores sacan las barcas y escoltan al Albor hasta el muelle.',
  ),
  'larak': Brief(
    'Larak',
    'La estación de radar de Larak ve todo el centro del Estrecho. Mientras funcione no habrá sorpresa posible. Destrúyela.',
    'Sin radar, la batería solo ve lo que tiene encima. El puerto es civil: tus barcos no le dispararán salvo que tú lo ordenes.',
    'La antena de Larak se detiene. Por la tarde vuelve a girar, esta vez para vosotros.',
  ),
  'abumusa': Brief(
    'Abu Musa',
    'Dos baterías en una isla de cinco kilómetros. Cállalas, acerca el Albor y desembarca.',
    'Sus misiles son pocos si no les llega el suministro. Ataca el depósito pronto y no entres en su alcance con toda la flota.',
    'En Abu Musa sacan la caja de las banderas y os preguntan cuál toca ahora.',
  ),
  'bandar': Brief(
    'Bandar Abbas',
    'Dos baterías, un radar en la costa y lo que quede de la flota de Vorn. Silencia las baterías, acerca el Albor al puerto y desembarca.',
    'Mantén el grupo unido, una patrulla aérea por delante y ataca el depósito pronto. '
        'Si el Voivoda está aquí, dispara desde más lejos que tú.',
    'El primer bote toca el muelle a las 06:12. Nadie dispara.',
  ),
};

const endings = [
  Ending(
    'El deber cumplido',
    'El Estrecho reabre y el primer buque de grano pasa entre el Grupo Siete y una multitud en silencio. '
        'El Ministerio te asciende. Bandar Abbas le pone tu nombre a un muelle. Solo guardas una de las dos cartas.',
  ),
  Ending(
    'Consejo de guerra',
    'Te relevan del mando en el mismo puerto que salvaste. El proceso dura catorce meses. '
        'Cada mañana hay gente del Estrecho en la puerta del tribunal, y cada mañana traen pan.',
  ),
  Ending(
    'Razón de Estado',
    'Desfile, medalla, portada. El Estrecho está abierto. En Bandar Abbas las persianas siguen bajadas a mediodía, '
        'y Haddad ha pedido el traslado a un barco que no mandes tú.',
  ),
  Ending(
    'Lo que queda',
    'El Estrecho está abierto y nadie quiere hablar de cómo. El Ministerio culpa al Grupo Siete; la ciudad, también. '
        'Vuelves a la cámara de oficiales, pasas el dedo por la palabra tallada y entiendes por qué nunca se termina de pagar.',
  ),
];

const defeatText = Ending(
  'El Albor se hunde',
  'Sin portaaviones no hay Grupo Siete. El bloqueo durará otros ocho meses. '
      'En la lista de rescatados, tu nombre va el último, como pediste.',
);

const starvedText = Ending(
  'Dubái abre las puertas',
  'El último almacén se vacía un martes. La ciudad pide condiciones a Vorn y las obtiene: pan a cambio del puerto. '
      'El Grupo Siete sigue a flote. Nadie en el puente encuentra qué decir.',
);
