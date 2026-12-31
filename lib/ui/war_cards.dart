import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../campaign/bases.dart';
import '../campaign/campaign.dart';
import '../campaign/war.dart';
import '../sim/scenario.dart';
import '../sim/specs.dart';
import '../sim/theater.dart';
import '../sim/units.dart';
import 'coach.dart';
import 'theme.dart';
import 'war_painter.dart';
import 'war_screen.dart';

/// Marco azul y oro de las fichas del mapa.
class _Sheet extends StatelessWidget {
  const _Sheet({
    required this.title,
    required this.sub,
    required this.color,
    required this.host,
    required this.children,
    this.hero,
    this.actions = const [],
  });
  final String title, sub;
  final Color color;
  final WarScreenState host;
  final Widget? hero;
  final List<Widget> children, actions;

  @override
  Widget build(BuildContext context) => Material(
    color: C.navyDeep,
    child: DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(border: Border.all(color: C.gold.withValues(alpha: 0.6))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetGrip(
            onUp: () => host.expand(true),
            onDown: () => host.expand(false),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 4, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title.toUpperCase(), style: T.map.copyWith(color: C.gold, fontSize: 24, letterSpacing: 3)),
                        const SizedBox(height: 2),
                        Text(sub, style: T.label.copyWith(color: color)),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => host.select(null),
                    icon: const Icon(Icons.close, color: C.foam),
                    tooltip: 'Cerrar ficha',
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                ?hero,
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
                ),
              ],
            ),
          ),
          if (actions.isNotEmpty)
            Container(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: C.gold.withValues(alpha: 0.35))),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, a) in actions.indexed) ...[if (i > 0) const SizedBox(height: 8), a],
                ],
              ),
            ),
        ],
      ),
    ),
  );
}

Widget _head(String s) => Padding(
  padding: const EdgeInsets.only(top: 14, bottom: 4),
  child: Text(s, style: T.strong.copyWith(color: C.gold)),
);

Widget _body(String s) => Text(s, style: T.body.copyWith(color: C.foam, fontSize: 15));

Widget _go(String label, {String? sub, VoidCallback? onTap, Color color = C.gold, bool filled = true, IconData? icon}) =>
    Btn(label, sub: sub, color: color, filled: filled, icon: icon, onTap: onTap);

/// Barcos de Vorn conocidos, con su silueta.
class FoeList extends StatelessWidget {
  const FoeList(this.foes, {super.key});
  final List<Foe> foes;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final f in foes)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            children: [
              Container(
                width: 92,
                height: 26,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                color: C.land,
                child: Image.asset(shipClass(f.classId).topImage, fit: BoxFit.contain),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${f.name.split(' ').first}, ${shipClass(f.classId).type.toLowerCase()}',
                  style: T.label.copyWith(color: C.foam),
                ),
              ),
              SizedBox(
                width: 54,
                child: Bar(f.hull / shipClass(f.classId).hull, color: healthColor(f.hull / shipClass(f.classId).hull), track: C.line),
              ),
            ],
          ),
        ),
    ],
  );
}

/// La miniatura sin el mar vacío de alrededor.
class _Miniature extends StatelessWidget {
  const _Miniature(this.region, this.label);
  final Region region;
  final String label;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, box) {
      final [l, t, r, b] = region.crop;
      final ratio = (region.max.x - region.min.x) / (region.max.y - region.min.y);
      final w = math.min(box.maxWidth / (r - l), 300 * ratio / (b - t)), h = w / ratio;
      return Center(
        child: SizedBox(
          width: w * (r - l),
          height: h * (b - t),
          child: ClipRect(
            child: Stack(
              children: [
                Positioned(
                  left: -w * l,
                  top: -h * t,
                  width: w,
                  height: h,
                  child: Image.asset(region.card, fit: BoxFit.fill, filterQuality: FilterQuality.medium, semanticLabel: label),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// Ficha de una ciudad o base: su miniatura, su estado y lo que puedes hacer en ella.
class BaseCard extends StatelessWidget {
  const BaseCard({super.key, required this.base, required this.campaign, required this.host, required this.onPort});
  final BaseState base;
  final Campaign campaign;
  final WarScreenState host;
  final VoidCallback onPort;

  @override
  Widget build(BuildContext context) {
    final w = campaign.war, d = base.def, r = w.map.regions[d.id]!;
    final here = w.docked == d.id, enemy = base.owner == Owner.vorn;
    final trip = here ? '' : sailing(w, w.dock(d.id));
    final batteries = r.sites.where((s) => s.$1 == SiteKind.battery).length;
    final near = [
      for (final g in w.groups)
        if (g.sight case final s? when s.firm && w.hours - s.hour < 3 && w.km(s.at, w.dock(d.id)) < Rule.support + 6) g,
    ];
    return _Sheet(
      title: d.name,
      sub: '${d.kind}. ${base.owner.label}',
      color: ownerColor(base.owner),
      host: host,
      hero: Container(color: C.navy, padding: const EdgeInsets.symmetric(vertical: 6), child: _Miniature(r, 'Miniatura de ${d.name}')),
      actions: [
        if (enemy)
          _go('Atacar ${d.name}', sub: 'Llegas en $trip', icon: Icons.gps_fixed, color: C.vorn, onTap: () => host.order(() => w.goTo(d.id)))
        else if (here && base.owner == Owner.auria)
          _go('Reparar y cargar', sub: 'Amarrados, los barcos se reparan solos poco a poco', icon: Icons.anchor, onTap: onPort)
        else if (!here)
          _go('Navegar a ${d.name}', sub: 'Llegas en $trip', icon: Icons.anchor, onTap: () => host.order(() => w.goTo(d.id))),
        if (base.owner == Owner.siege)
          _go(
            w.grainReady ? 'Enviar un convoy de grano' : 'Todavía no hay convoy listo',
            sub: 'Sale de Fuyaira. Dales escolta o despeja la ruta',
            icon: Icons.grain,
            filled: here,
            onTap: w.grainReady ? () => host.order(w.sendGrain) : null,
          ),
      ],
      children: [
        _body(d.value),
        if (enemy) ...[
          _head('Defensas'),
          _body(
            [
              '$batteries ${batteries == 1 ? 'batería costera' : 'baterías costeras'}',
              if (r.sites.any((s) => s.$1 == SiteKind.radar)) 'estación de radar',
              'depósito de munición',
            ].join(', '),
          ),
          const SizedBox(height: 8),
          Text(
            'Suministro ${base.supply.round()} %. ${base.supply >= 60
                ? 'Baterías al completo'
                : base.supply >= 30
                ? 'Baterías a medias'
                : 'Baterías sin misiles'}',
            style: T.label.copyWith(color: C.foam),
          ),
          const SizedBox(height: 4),
          Bar(base.supply / 100, color: C.vorn, track: C.line),
          const SizedBox(height: 6),
          Text('Baja cuando sus convoyes no llegan.', style: T.small.copyWith(color: C.mute)),
          _head('Barcos en la base'),
          FoeList([...base.guard, for (final g in near.take(1)) ...g.ships]),
          if (near.isEmpty) Text('Una patrulla cercana acudiría en su ayuda.', style: T.small.copyWith(color: C.mute)),
        ],
        if (base.owner == Owner.siege) ...[
          _head('Reservas: ${days(w.reserves)}'),
          Bar(w.reserves / Rule.maxReserves, color: C.gold, track: C.line),
          const SizedBox(height: 6),
          Text('Convoyes recibidos: ${w.delivered}', style: T.small.copyWith(color: C.mute)),
        ],
        _head('La ciudad'),
        _body(d.history),
      ],
    );
  }
}

class GroupCard extends StatelessWidget {
  const GroupCard({super.key, required this.group, required this.campaign, required this.host});
  final Group group;
  final Campaign campaign;
  final WarScreenState host;

  @override
  Widget build(BuildContext context) {
    final w = campaign.war, s = group.sight, h = s == null ? 0 : (w.hours - s.hour).round();
    return _Sheet(
      title: group.known ? group.name : 'Contacto',
      sub: s == null || h < 1 ? 'A la vista' : (s.firm ? 'Visto hace $h h' : 'Radar oído hace $h h'),
      color: C.vorn,
      host: host,
      actions: [
        _go(
          'Ir a por ellos',
          sub: 'La flota los persigue mientras tengas su posición',
          icon: Icons.gps_fixed,
          color: C.vorn,
          onTap: () => host.order(() => w.intercept(group)),
        ),
      ],
      children: [
        if (group.known) ...[
          FoeList(group.ships),
          if (group.rest > w.hours) Padding(padding: const EdgeInsets.only(top: 8), child: _body('Se retiran a reparar daños.')),
        ] else
          _body('Alguien tiene el radar encendido por esa zona. Acércate en silencio o manda aviones para saber quién es.'),
        const SizedBox(height: 10),
        _body('Si llegáis sin que os vean, elegís vosotros: atacar por sorpresa o dejarlos pasar.'),
      ],
    );
  }
}

class _Modal extends StatelessWidget {
  const _Modal({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xB3080B22),
    child: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Material(
              color: C.navyDeep,
              shape: Border.all(color: C.gold.withValues(alpha: 0.7)),
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(title.toUpperCase(), style: T.map.copyWith(color: C.gold, fontSize: 24, letterSpacing: 2, height: 1.2)),
                    const SizedBox(height: 10),
                    ...children,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Encuentro: combatir, esquivar, apresar.
class ContactPanel extends StatelessWidget {
  const ContactPanel({super.key, required this.contact, required this.campaign, required this.onFight, required this.answer});
  final Contact contact;
  final Campaign campaign;
  final VoidCallback onFight;
  final void Function(VoidCallback) answer;

  @override
  Widget build(BuildContext context) {
    final w = campaign.war, k = contact;
    final (title, text) = switch (k.kind) {
      ContactKind.group when k.escort => ('Atacan el convoy', 'Los barcos de Vorn van a por el grano. Estáis a tiempo de interponeros.'),
      ContactKind.group when k.spotted => ('Os han encontrado', 'Vienen directos hacia vosotros. Ya no hay forma de evitarlos.'),
      ContactKind.group => (
        'Barcos de Vorn',
        'Los tenéis delante y no les ha dado tiempo a reaccionar. Si atacáis, la sorpresa es vuestra.',
      ),
      ContactKind.convoy when k.foes.isEmpty => (
        'Convoy de Vorn',
        'Tres mercantes sin escolta, rumbo a ${w.bases[k.convoy!.to]!.def.name}. Las tripulaciones son civiles.',
      ),
      ContactKind.convoy => ('Convoy con escolta', 'Suministros para ${w.bases[k.convoy!.to]!.def.name}, protegidos por dos corbetas.'),
      ContactKind.base => (
        'Frente a ${k.base!.def.name}',
        k.spotted ? 'Las baterías os esperan.' : 'Nadie ha dado la alarma. Podéis entrar por sorpresa.',
      ),
    };
    final weak = [
      for (final s in campaign.active)
        if (s.hull < s.cls.hull * 0.5) s.name,
    ];
    Widget b(String label, String? sub, VoidCallback f, {Color color = C.gold, bool filled = false}) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: _go(label, sub: sub, color: color, filled: filled, onTap: f),
    );
    return _Modal(
      title: title,
      children: [
        _body(text),
        if (k.foes.isNotEmpty) ...[const SizedBox(height: 12), FoeList(k.foes)],
        if (weak.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            '${weak.join(' y ')} ${weak.length == 1 ? 'está' : 'están'} con menos de medio casco.',
            style: T.label.copyWith(color: const Color(0xFFFF9C8F)),
          ),
        ],
        const SizedBox(height: 10),
        if (k.kind == ContactKind.convoy && k.foes.isEmpty) ...[
          b(
            'Apresarlo',
            '+${Campaign.captured} suministros. Cuesta 2 horas y Vorn sabrá dónde estáis',
            () => answer(campaign.captureConvoy),
            filled: true,
          ),
          b('Hundirlo', 'Rápido y sin aviso. El mando lo aprueba; el pueblo, no', () => answer(campaign.sinkConvoy), color: C.vorn),
        ] else
          b('Entrar en combate', null, onFight, color: C.vorn, filled: true),
        if (!k.spotted) b(k.kind == ContactKind.base ? 'Esperar fuera' : 'Dejarlos pasar', null, () => answer(w.pass)),
      ],
    );
  }
}

class HelpPanel extends StatelessWidget {
  const HelpPanel({super.key, required this.first, required this.onDone, required this.onLessons});

  /// Al empezar basta con la misión: el resto lo enseña el tutorial.
  final bool first;
  final VoidCallback onDone, onLessons;

  @override
  Widget build(BuildContext context) => _Modal(
    title: 'Abre el Estrecho',
    children: [
      _body('Libera Bandar Abbas antes de que Dubái se quede sin comida.'),
      if (!first)
        for (final (h, t) in const [
          ('Moverte', 'Arrastra desde la flota, o toca el mar.'),
          ('Mirar', 'Toca una ciudad o un barco para abrir su ficha.'),
          ('Ocultarte', 'Los círculos rojos son lo que vigila Vorn. Con el radar encendido ves más lejos, pero te oyen.'),
          ('Ganar tiempo', 'Envía grano a Dubái y corta los convoyes que alimentan las bases de Vorn.'),
        ]) ...[const SizedBox(height: 10), Text(h, style: T.strong.copyWith(color: C.gold)), _body(t)],
      const SizedBox(height: 18),
      _go(first ? 'Tomar el mando' : 'Seguir', onTap: onDone),
      if (!first) ...[const SizedBox(height: 8), _go('Repetir el tutorial', filled: false, onTap: onLessons)],
    ],
  );
}
