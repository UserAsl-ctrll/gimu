/// Guion: operaciones, decisiones y finales. Todo el texto de la historia vive aquí.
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

class Operation {
  const Operation({
    required this.name,
    required this.place,
    required this.date,
    required this.x,
    required this.y,
    required this.scene,
    required this.dilemma,
    required this.choices,
    required this.briefing,
    required this.advice,
    required this.after,
  });

  final String name, place, date;

  /// Posición en la carta del Estrecho (0..1).
  final double x, y;
  final List<(String, String)> scene;
  final String dilemma;
  final List<Choice> choices;
  final String briefing, advice, after;
}

class Ending {
  const Ending(this.title, this.text);
  final String title, text;
}

const intro = [
  'Hace cuarenta días, el Dominio de Vorn cerró el Estrecho de Kessar. Por ahí pasa el grano de once países.',
  'La República de Auria ha enviado lo que tiene a mano: tres barcos. Los llaman Grupo Siete.',
  'En la cámara de oficiales alguien talló una palabra antigua en la mesa: GIMU. El deber que nunca se termina de pagar.',
  'El almirante que mandaba el grupo murió anoche. Ahora mandas tú.',
];

const operations = [
  Operation(
    name: 'Primera Luz',
    place: 'Bocana de poniente',
    date: 'Día 41 del bloqueo',
    x: 0.20,
    y: 0.62,
    scene: [
      ('Cap. Noor Haddad', 'Señal de socorro, a doce millas. Un mercante de Vorn, el Ludmila. Veintiséis tripulantes, incendio a bordo.'),
      ('Ministro Corvin Hale', 'Grupo Siete, aquí el Ministerio. No se detenga. Cada hora que pierda, su sorpresa vale menos.'),
      ('Cdte. Inés Roldán', 'Mi abuelo pescaba aquí. En el mar no se pregunta la bandera.'),
    ],
    dilemma: 'El Ludmila se quema. Socorrerlo revelará tu posición a la patrulla enemiga.',
    choices: [
      Choice(
        'Socorrer al mercante',
        'Las corbetas enemigas sabrán que vienes y saldrán a buscarte.',
        'Veinticuatro hombres suben al Albor envueltos en mantas. Uno de ellos repite un nombre: Kessar. Es de allí.',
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
    briefing:
        'Un destructor clase Burian patrulla la bocana con el radar encendido. Le acompañan corbetas Avispa que esperan '
        'apagadas detrás de las islas. Expúlsalos y abre la puerta del Estrecho.',
    advice:
        'Su radar se oye antes de que él te vea. Quédate en silencio, explora con aviones o helicóptero '
        'y dispara tú primero con varios barcos a la vez.',
    after: 'La bocana es vuestra. Entre los restos, la Marea recoge a once marineros de Vorn con vida.',
  ),
  Operation(
    name: 'Ojos de Talos',
    place: 'Isla de Talos',
    date: 'Día 44 del bloqueo',
    x: 0.50,
    y: 0.34,
    scene: [
      ('Cap. Teo Marchetti', 'Uno de los prisioneros es alférez de radar. Servía en Talos. Conoce cada turno de guardia.'),
      ('Ministro Corvin Hale', 'Sáquele lo que sabe. No me cuente cómo.'),
      ('Alférez Milan Dorsk', 'Tengo una hermana en Kessar. No voy a ayudarles a bombardearla.'),
    ],
    dilemma: 'El alférez Dorsk sabe dónde está cada barco enemigo. No quiere hablar.',
    choices: [
      Choice(
        'Autorizar el interrogatorio duro',
        'Conocerás las posiciones enemigas al empezar el combate.',
        'Habla al amanecer. Marchetti entrega el informe sin mirarte a los ojos.',
        mando: 8,
        pueblo: -14,
        flag: 'interrogatorio',
      ),
      Choice(
        'Tratarlo como a un náufrago',
        'Entrarás a ciegas. Quizá alguien lo recuerde más adelante.',
        'Dorsk cena con la dotación. Antes de dormir pide papel y escribe una carta a la batería oeste de Kessar.',
        mando: -5,
        pueblo: 10,
        flag: 'desertor',
      ),
    ],
    briefing:
        'La estación de radar de Talos ve todo el centro del Estrecho y dirige una batería costera. '
        'Mientras funcione, no habrá sorpresa posible. Destruye el radar y la batería.',
    advice:
        'Sin radar, la batería solo ve lo que tiene encima. Sin depósito, no se recarga. '
        'El puerto es civil: tus barcos no le dispararán salvo que tú lo ordenes.',
    after: 'Talos se queda ciega. Desde el puerto, alguien enciende una sábana blanca con una linterna detrás.',
  ),
  Operation(
    name: 'Kessar',
    place: 'Ciudad de Kessar',
    date: 'Día 48 del bloqueo',
    x: 0.80,
    y: 0.52,
    scene: [
      ('Ministro Corvin Hale', 'El Consejo quiere el puerto de Kessar inutilizado antes del desembarco. Fuego naval, esta noche.'),
      ('Cap. Noor Haddad', 'En el puerto hay doscientas familias refugiadas. Lo hemos visto con el dron.'),
      ('Almirante Dragan Sorel', 'Aquí el Voivoda. Sé quién es usted y sé qué le han ordenado. Le espero al sur, lejos de las casas.'),
    ],
    dilemma: 'Tienes una orden legal y firmada de bombardear el puerto.',
    choices: [
      Choice(
        'Cumplir la orden',
        'Una corbeta menos y una guarnición debilitada. Más suministros. Habrá muertos civiles.',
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
    briefing:
        'Última operación. Dos baterías, un radar en la colina y el crucero Voivoda con su escolta. '
        'Silencia las baterías, acerca el Albor al puerto y desembarca.',
    advice:
        'El Voivoda dispara desde más lejos que tú y coordina sus andanadas para que lleguen juntas. Mantén el grupo unido, '
        'una patrulla aérea por delante y ataca el depósito pronto.',
    after: 'El primer bote toca el muelle a las 06:12. Nadie dispara.',
  ),
];

const endings = [
  Ending(
    'El deber cumplido',
    'Kessar reabre el Estrecho y el primer buque de grano pasa entre el Grupo Siete y una multitud en silencio. '
        'El Ministerio te asciende. La ciudad le pone tu nombre a un muelle. Solo guardas una de las dos cartas.',
  ),
  Ending(
    'Consejo de guerra',
    'Te relevan del mando en el mismo puerto que salvaste. El proceso dura catorce meses. '
        'Cada mañana hay gente de Kessar en la puerta del tribunal, y cada mañana traen pan.',
  ),
  Ending(
    'Razón de Estado',
    'Desfile, medalla, portada. El Estrecho está abierto. En Kessar las persianas siguen bajadas a mediodía, '
        'y Haddad ha pedido el traslado a un barco que no mandes tú.',
  ),
  Ending(
    'Lo que queda',
    'El Estrecho está abierto y nadie quiere hablar de cómo. El Ministerio culpa al Grupo Siete; Kessar, también. '
        'Vuelves a la cámara de oficiales, pasas el dedo por la palabra tallada y entiendes por qué nunca se termina de pagar.',
  ),
];

const defeatText = Ending(
  'El Albor se hunde',
  'Sin portaaviones no hay Grupo Siete. El bloqueo durará otros ocho meses. '
      'En la lista de rescatados, tu nombre va el último, como pediste.',
);
