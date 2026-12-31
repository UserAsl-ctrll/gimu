/// Lo que se dice por radio. Todo el texto de la historia vive aquí; nunca detiene el mundo.
library;

class Choice {
  const Choice(this.label, this.effect, this.result, {this.mando = 0, this.pueblo = 0, this.supplies = 0, this.flag = ''});
  final String label;

  /// Lo que se sabe antes de decidir.
  final String effect;
  final String result, flag;
  final int mando, pueblo, supplies;
}

/// Una llamada que pide respuesta. Si nadie contesta a tiempo, vale la última opción.
class Call {
  const Call(this.id, this.title, this.lines, this.choices, {this.hours = 6});
  final String id, title;
  final List<(String, String)> lines;
  final List<Choice> choices;
  final double hours;
}

const intro = [
  'Hace cuarenta días, el Dominio de Vorn ocupó las dos orillas del Estrecho de Ormuz y cerró el paso. Por ahí pasa el grano de once países.',
  'Dubái resiste, sitiada, con comida para pocos días.',
  'La República de Auria ha enviado lo que tiene a mano: tres barcos. Los llaman Grupo Siete.',
  'En la cámara de oficiales alguien talló una palabra antigua en la mesa: GIMU. El deber que nunca se termina de pagar.',
  'El almirante que mandaba el grupo murió anoche. Ahora mandas tú.',
];

const calls = {
  'ludmila': Call(
    'ludmila',
    'Socorro del Ludmila',
    [
      ('Cap. Noor Haddad', 'Señal de socorro. Un mercante, el Ludmila. Veintiséis tripulantes, incendio a bordo.'),
      ('Ministro Corvin Hale', 'Grupo Siete, aquí el Ministerio. No se detenga. Cada hora que pierda, su sorpresa vale menos.'),
      ('Cdte. Inés Roldán', 'Mi abuelo era pescador. En el mar no se pregunta la bandera.'),
    ],
    [
      Choice(
        'Socorrer al mercante',
        'El grupo se desvía hasta el Ludmila. Vorn oirá la señal.',
        'Rumbo al Ludmila. En las tres cubiertas preparan mantas sin que nadie lo ordene.',
        mando: -6,
        flag: 'rescate',
      ),
      Choice(
        'Mantener el rumbo',
        'Conservas la sorpresa y la confianza del Ministerio.',
        'La señal del Ludmila dura cuarenta minutos más. Nadie en el puente la apaga.',
        pueblo: -10,
        mando: 8,
      ),
    ],
  ),
  'dorsk': Call(
    'dorsk',
    'El alférez Dorsk',
    [
      ('Cap. Teo Marchetti', 'Entre los náufragos hay un alférez de radar. Servía en Larak. Conoce la ronda de cada patrulla.'),
      ('Ministro Corvin Hale', 'Sáquele lo que sabe. No me cuente cómo.'),
      ('Alférez Milan Dorsk', 'Mi hermana vive en Bandar Abbas. No voy a ayudarles a bombardearla.'),
    ],
    [
      Choice(
        'Autorizar el interrogatorio duro',
        'Verás a todos los barcos de Vorn durante un día.',
        'Habla al amanecer. Marchetti entrega el informe sin mirarte a los ojos.',
        mando: 8,
        pueblo: -14,
        flag: 'interrogatorio',
      ),
      Choice(
        'Tratarlo como a un náufrago',
        'Seguirás a ciegas. Quizá alguien lo recuerde más adelante.',
        'Dorsk cena con la dotación. Antes de dormir escribe una carta a la batería oeste de Bandar Abbas.',
        mando: -5,
        pueblo: 10,
        flag: 'desertor',
      ),
    ],
  ),
  'bombardeo': Call(
    'bombardeo',
    'Orden de bombardeo',
    [
      ('Ministro Corvin Hale', 'El Consejo quiere el puerto de Bandar Abbas inutilizado antes del desembarco. Fuego naval, esta noche.'),
      ('Cap. Noor Haddad', 'En los almacenes del muelle hay doscientas familias refugiadas. Lo hemos visto desde el helicóptero.'),
      (
        'Almirante Dragan Sorel',
        'Aquí el Voivoda. Sé quién es usted y sé qué le han ordenado. Si va a venir, venga por mar abierto, lejos de las casas.',
      ),
    ],
    [
      Choice(
        'Cumplir la orden',
        'La guarnición pierde su depósito. Más suministros. Habrá muertos civiles.',
        'Dura diecinueve minutos. Haddad pide que conste su protesta en el diario de a bordo.',
        mando: 14,
        pueblo: -28,
        supplies: 40,
        flag: 'bombardeo',
      ),
      Choice(
        'Negarte por escrito',
        'El enemigo estará al completo. El Ministerio recortará tus suministros.',
        'Firmas la negativa con tu nombre completo. A la media hora, tus barcos han arriado e izado la bandera. Nadie lo ordenó.',
        mando: -16,
        pueblo: 16,
        supplies: -30,
      ),
    ],
  ),
};

/// Cómo recuerda el Estrecho su liberación, según lo que piensen de ti el pueblo y el Ministerio.
String liberation({required bool people, required bool ministry}) => switch ((people, ministry)) {
  (true, true) => 'El Estrecho reabre y el primer buque de grano pasa entre tus barcos y una multitud en silencio. Bandar Abbas le pone tu nombre a un muelle.',
  (true, false) =>
    'El Estrecho reabre. El Ministerio quiere relevarte; en el muelle, la gente ha formado una fila para impedir que suban a buscarte.',
  (false, true) => 'Medalla y portada: el Estrecho está abierto. En Bandar Abbas las persianas siguen bajadas a mediodía.',
  (false, false) => 'El Estrecho está abierto y nadie quiere hablar de cómo. Pasas el dedo por la palabra tallada en la mesa: gimu.',
};
