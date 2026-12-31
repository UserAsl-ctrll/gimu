import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../sim/specs.dart';
import '../sim/squad.dart';
import '../sim/theater.dart';
import '../sim/units.dart';
import '../world/bases.dart';
import '../world/quests.dart';
import '../world/story.dart';
import '../world/world.dart';
import 'hud.dart';
import 'ship_plate.dart';
import 'theme.dart';
import 'world_painter.dart';
import 'world_screen.dart';

/// Fichas que no son de una cosa del mapa.
enum Panel { quests, career, radio }

// --------------------------------------------------------------------- mandos

/// Lo último que ha pasado. Se desvanece solo; tocarlo lleva la cámara allí.
class Feed extends StatelessWidget {
  const Feed(this.notes, {super.key, required this.onTap});
  final List<Note> notes;
  final ValueChanged<Note> onTap;

  static Color ink(Tone t) => switch (t) {
    Tone.alert => C.yellow,
    Tone.good => const Color(0xFFA9D6BC),
    Tone.bad => const Color(0xFFF0A08F),
    _ => C.foam,
  };

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final n in notes)
          GestureDetector(
            onTap: () => onTap(n),
            child: Container(
              margin: const EdgeInsets.only(bottom: 4),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(color: const Color(0xA80B1030), borderRadius: BorderRadius.circular(3)),
              child: Text.rich(
                TextSpan(
                  children: [
                    if (n.who != null)
                      TextSpan(
                        text: '${n.who}  ',
                        style: T.strong.copyWith(color: C.gold, fontSize: 14),
                      ),
                    TextSpan(text: n.text),
                  ],
                ),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: T.small.copyWith(color: ink(n.tone), fontSize: 13.5, height: 1.25),
              ),
            ),
          ),
      ],
    );
  }
}

class RadioButton extends StatelessWidget {
  const RadioButton({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Llamada de radio',
    excludeSemantics: true,
    child: Material(
      color: C.gold,
      borderRadius: BorderRadius.circular(3),
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 46,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.podcasts, color: C.navyDeep, size: 20),
                const SizedBox(width: 6),
                Text('Contestar', style: T.strong.copyWith(color: C.navyDeep)),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Tus grupos. Tocar uno lo pone a tus órdenes; tocarlo otra vez lleva la cámara hasta él.
class SquadStrip extends StatelessWidget {
  const SquadStrip({super.key, required this.screen});
  final WorldScreenState screen;

  @override
  Widget build(BuildContext context) {
    final w = screen.world, hand = screen.desk.hand;
    return SizedBox(
      height: 50,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final q in w.mine)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Material(
                color: q == hand ? const Color(0xF2243065) : hudBack,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(3),
                  side: BorderSide(color: w.time < q.hotUntil && !q.docked ? C.alert : C.foam.withValues(alpha: q == hand ? 0.5 : 0.14)),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => screen.choose(q),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(q.name, style: T.strong.copyWith(color: C.foam, height: 1.05)),
                            const SizedBox(width: 10),
                            for (final s in q.ships)
                              Padding(
                                padding: const EdgeInsets.only(right: 3),
                                child: SizedBox(
                                  width: 18,
                                  child: Bar(s.health, height: 4, color: healthColor(s.health), track: C.line),
                                ),
                              ),
                          ],
                        ),
                        Text(w.describe(q), style: T.label.copyWith(color: C.mute, fontSize: 13)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Órdenes del grupo elegido. Son pocas y de conjunto: lo demás lo hacen los comandantes.
class CommandBar extends StatelessWidget {
  const CommandBar({super.key, required this.screen, required this.squad});
  final WorldScreenState screen;
  final Squad squad;

  @override
  Widget build(BuildContext context) {
    final w = screen.world, q = squad, mark = screen.desk.mark;
    if (mark != null) {
      return TileRow([
        ActionTile(
          'Ir aquí',
          icon: Icons.near_me,
          filled: true,
          onTap: () => screen.command(q, Duty.go, goal: mark),
        ),
        ActionTile('Patrullar', icon: Icons.sync, sub: 'la zona', onTap: () => screen.patrol(q, mark)),
        ActionTile('Cancelar', icon: Icons.close, onTap: screen.unmark),
      ]);
    }
    final haven = w.havens(q.pos).first, joins = w.joinable(q).firstOrNull;
    return TileRow([
      ActionTile(
        q.stance.label,
        icon: switch (q.stance) {
          Stance.silent => Icons.visibility_off_outlined,
          Stance.guard => Icons.shield_outlined,
          Stance.hunt => Icons.gps_fixed,
        },
        sub: 'postura',
        onTap: () => screen.stance(q),
      ),
      if (w.canStrike(q))
        ActionTile(
          q.sorties > 0 ? 'Saliendo' : 'Ataque aéreo',
          icon: Icons.flight_takeoff,
          sub: '${q.ships.fold(0, (a, s) => a + s.jets)} cazas',
          on: q.sorties > 0,
          onTap: q.sorties > 0 ? null : () => w.airStrike(q),
        ),
      if (q.duty != Duty.hold) ActionTile('Alto', icon: Icons.stop, sub: 'y esperad', onTap: () => screen.command(q, Duty.hold)),
      if (!q.docked)
        ActionTile(
          'A puerto',
          icon: Icons.anchor,
          sub: haven.def.name,
          onTap: () => screen.command(q, Duty.dock, base: haven.def.id),
        )
      else
        ActionTile(
          'Muelle',
          icon: Icons.anchor,
          sub: 'reparar, alistar',
          filled: true,
          onTap: () => screen.open(w.bases[q.ships.first.berth]),
        ),
      if (joins != null) ActionTile('Reunir', icon: Icons.merge, sub: joins.name, onTap: () => screen.join(q, joins)),
    ]);
  }
}

// --------------------------------------------------------------------- fichas

/// Ficha abierta sobre el mundo, que sigue andando detrás.
class Sheet extends StatelessWidget {
  const Sheet({super.key, required this.screen, required this.what, required this.onClose});
  final WorldScreenState screen;
  final Object what;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final body = switch (what) {
      final Ship s when s.side == Side.auria && s.warship => _ShipSheet(screen, s),
      final Ship s => _NeutralSheet(screen, s),
      final Squad q => _ContactSheet(screen, q),
      final Base b => _BaseSheet(screen, b),
      final Site s => _BaseSheet(screen, screen.world.bases[s.base]!),
      Panel.quests => _QuestSheet(screen),
      Panel.radio => _RadioSheet(screen),
      _ => _CareerSheet(screen),
    };
    return Material(
      color: const Color(0xF70E1438),
      child: Stack(
        children: [
          Positioned.fill(
            child: ListView(padding: EdgeInsets.fromLTRB(16, 14, 16, 16 + MediaQuery.paddingOf(context).bottom), children: [body]),
          ),
          Positioned(
            right: 6,
            top: 6,
            child: HudButton('Cerrar', icon: Icons.close, size: 42, onTap: onClose),
          ),
        ],
      ),
    );
  }
}

class _Head extends StatelessWidget {
  const _Head(this.title, this.sub, {this.color = C.mute});
  final String title, sub;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 52, bottom: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: T.h2.copyWith(color: C.foam)),
        Text(sub, style: T.label.copyWith(color: color)),
      ],
    ),
  );
}

TextStyle get _p => T.small.copyWith(color: C.foam.withValues(alpha: 0.9), fontSize: 14.5);
Widget _title(String s) => Padding(
  padding: const EdgeInsets.only(top: 16, bottom: 6),
  child: Text(s, style: T.strong.copyWith(color: C.gold)),
);

Widget _row(String k, String v, {Color? color}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 3),
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SizedBox(
        width: 128,
        child: Text(k, style: T.label.copyWith(color: C.mute)),
      ),
      Expanded(
        child: Text(v, style: T.strong.copyWith(color: color ?? C.foam)),
      ),
    ],
  ),
);

Widget _meter(String k, double v, String text, {Color? color}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 4),
  child: Row(
    children: [
      SizedBox(
        width: 128,
        child: Text(k, style: T.label.copyWith(color: C.mute)),
      ),
      Expanded(
        child: Bar(v, color: color ?? healthColor(v), track: C.line),
      ),
      SizedBox(
        width: 62,
        child: Text(
          text,
          textAlign: TextAlign.right,
          style: T.strong.copyWith(color: C.foam),
        ),
      ),
    ],
  ),
);

/// Tu barco: quién lo manda, cómo está y qué hace ahora. No se le dan órdenes sueltas.
class _ShipSheet extends StatelessWidget {
  const _ShipSheet(this.screen, this.s);
  final WorldScreenState screen;
  final Ship s;

  @override
  Widget build(BuildContext context) {
    final o = s.officer!, c = s.cls, w = screen.world;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Head(s.name, '${c.type}, ${s.squad.name}. ${s.berth != null ? 'En el muelle' : s.doing}'),
        ShipPlate(c, systems: s.systems, compact: true),
        const SizedBox(height: 10),
        _meter('Casco', s.health, '${s.hull.round()}/${s.maxHull.round()}'),
        if (c.asm > 0) _meter('Antibuque', s.asm / c.asm, '${s.asm}/${c.asm}', color: C.ally),
        _meter('Antiaéreos', s.sam / c.sam, '${s.sam}/${c.sam}', color: C.ally),
        if (c.jets > 0) _meter('Cazas', s.jets / c.jets, '${s.jets}/${c.jets}', color: C.ally),
        for (final MapEntry(:key, :value) in s.systems.entries)
          if (value < 0.95 && !(key == ShipSystem.deck && c.helis + c.jets == 0)) _meter(key.label, value, '${(value * 100).round()} %'),
        _title('${o.name}, nivel ${o.level}'),
        Bar(o.progress, color: C.gold, track: C.line),
        const SizedBox(height: 8),
        for (final p in o.perks)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text('${p.label}. ${p.effect}', style: _p),
          ),
        if (o.offer.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text('Ha subido de nivel. ¿Qué aprende?', style: T.strong.copyWith(color: C.foam)),
          const SizedBox(height: 6),
          for (final p in o.offer)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: SizedBox(
                width: double.infinity,
                child: Btn(p.label, sub: p.effect, color: C.gold, onTap: () => screen.act(() => o.perks.add(p))),
              ),
            ),
        ],
        _title('Hoja de servicio'),
        Text('${s.kills} hundimientos, ${s.intercepts} misiles derribados, ${s.hitsTaken} impactos recibidos.', style: _p),
        for (final l in s.log.reversed.take(6)) Text(l, style: _p.copyWith(color: C.mute)),
        if (s.squad.ships.length > 1) ...[
          const SizedBox(height: 14),
          Btn('Destacar en un grupo propio', icon: Icons.call_split, onTap: () => screen.act(() => screen.desk.hand = w.detach(s))),
        ],
        _title(c.name),
        Text(c.history, style: _p),
        const SizedBox(height: 8),
        _row('Eslora', '${c.length.round()} m, ${thousands(c.displacement)} t'),
        _row('Velocidad', '${(c.speed * 1.944).round()} nudos'),
        _row('Dotación', '${thousands(c.crew)}, desde ${c.year}'),
        _row('A favor', c.strength),
        _row('En contra', c.weakness),
      ],
    );
  }
}

class _NeutralSheet extends StatelessWidget {
  const _NeutralSheet(this.screen, this.s);
  final WorldScreenState screen;
  final Ship s;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _Head(s.name, '${s.cls.type}. Bandera neutral'),
      ShipPlate(s.cls, compact: true),
      const SizedBox(height: 10),
      if (s.cargo.isNotEmpty) _row('Carga', s.cargo),
      _row('Velocidad', '${(s.speed * 1.944).round()} nudos'),
      _row('Dotación', '${s.cls.crew}'),
      const SizedBox(height: 8),
      Text(s.cls.history, style: _p),
    ],
  );
}

/// Un grupo de Vorn, con lo que se sabe de él, o un convoy tuyo.
class _ContactSheet extends StatelessWidget {
  const _ContactSheet(this.screen, this.q);
  final WorldScreenState screen;
  final Squad q;

  @override
  Widget build(BuildContext context) {
    final w = screen.world, hand = screen.desk.hand;
    if (q.side == Side.auria) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Head(q.name, q.duty == Duty.hold ? 'Espera escolta en Fuyaira' : w.describe(q), color: C.gold),
          for (final s in q.ships) _meter(s.name, s.health, '${(s.health * 100).round()} %'),
          const SizedBox(height: 8),
          Text('Lleva ${q.ships.first.cargo}. Navega a ${(q.speed * 1.944).round()} nudos.', style: _p),
          const SizedBox(height: 14),
          if (hand != null) _Act('Darle escolta', Icons.shield_outlined, hand, () => screen.command(hand, Duty.escort, ward: q)),
        ],
      );
    }
    final seen = w.whereabouts(Side.auria, q);
    if (seen == null) return const SizedBox();
    final (at, t) = seen;
    final known = [
      for (final s in q.ships)
        if (w.trackOf(Side.auria, s)?.identified ?? false) s,
    ];
    final from = hand?.pos.dist(at);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Head(
          known.isEmpty ? 'Contacto sin identificar' : q.name,
          [
            t.firm ? 'A la vista' : (t.age == 0 ? 'Solo se oye su radar' : 'Visto hace ${WorldPainter.span(t.age / Scale.hour)}'),
            if (from != null) 'a ${(from / Scale.perKm).round()} km de ${hand!.name}',
          ].join(', '),
          color: C.alert,
        ),
        if (known.isEmpty) Text('Puede ser cualquier cosa. Un helicóptero o acercarse despejarán la duda.', style: _p),
        for (final s in known) ...[
          _meter(
            '${s.cls.type.split(' ').first} ${s.name}',
            t.firm ? s.health : 1,
            t.firm ? '${(s.health * 100).round()} %' : '?',
            color: C.vorn,
          ),
        ],
        if (known.any((s) => s.warship)) ...[
          const SizedBox(height: 6),
          _row('Alcance', 'dispara desde ${(known.map((s) => s.cls.asmRange).reduce(math.max) / Scale.perKm).round()} km'),
          if (hand != null) _row('Balance', _odds(hand, known)),
          const SizedBox(height: 4),
          Text(known.firstWhere((s) => s.warship).cls.weakness, style: _p),
        ] else if (known.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text('Lleva ${known.first.cargo}. Sin escolta, se rinde al abordarlo y te quedas la carga.', style: _p),
        ],
        const SizedBox(height: 14),
        if (hand != null && !hand.merchant)
          _Act('Atacar', Icons.gps_fixed, hand, () => screen.command(hand, Duty.attack, prey: q), color: C.vorn),
      ],
    );
  }

  static String _odds(Squad mine, List<Ship> foes) {
    final theirs = foes.fold(0.0, (a, s) => a + (s.warship ? s.hull * 0.4 + s.asm * 9 + s.sam * 1.5 : 0)),
        k = mine.strength / math.max(theirs, 1);
    return k > 1.6 ? 'sois más fuertes' : (k > 0.9 ? 'fuerzas parejas' : 'son más fuertes que vosotros');
  }
}

/// Botón de orden con el grupo que la cumplirá.
class _Act extends StatelessWidget {
  const _Act(this.label, this.icon, this.squad, this.onTap, {this.color = C.gold});
  final String label;
  final IconData icon;
  final Squad squad;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: Btn(label, sub: 'con ${squad.name}', icon: icon, filled: true, color: color, onTap: onTap),
  );
}

class _BaseSheet extends StatelessWidget {
  const _BaseSheet(this.screen, this.b);
  final WorldScreenState screen;
  final Base b;

  @override
  Widget build(BuildContext context) {
    final w = screen.world, hand = screen.desk.hand, id = b.def.id, r = w.map.regions[id]!;
    final docked = [
      for (final q in w.mine)
        if (q.docked && q.ships.first.berth == id) ...q.ships,
    ];
    final sites = w.sites.where((s) => s.base == id && s.kind != SiteKind.port).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Head(b.def.name, '${b.def.kind}. ${b.owner.label}', color: ownerColor(b.owner)),
        ColoredBox(
          color: C.navy,
          child: Image.asset(
            r.card,
            height: 120,
            width: double.infinity,
            fit: BoxFit.cover,
            alignment: Alignment(0, ((b.pos.y - r.min.y) / (r.max.y - r.min.y) * 2 - 1).clamp(-1.0, 1.0)),
            errorBuilder: (_, _, _) => const SizedBox(),
          ),
        ),
        const SizedBox(height: 10),
        Text(b.def.value, style: _p),
        if (id == 'dubai') _row('Víveres', '${w.reserves.toStringAsFixed(1).replaceAll('.', ',')} días'),
        if (b.owner == Owner.vorn) ...[
          _title('Defensas'),
          for (final s in sites)
            _meter(
              s.kind.label,
              s.health,
              s.alive ? (s.kind == SiteKind.battery ? '${s.missiles} mis.' : 'activo') : 'destruida',
              color: C.vorn,
            ),
          _meter('Suministro', b.supply / 100, '${b.supply.round()} %', color: C.gold),
          const SizedBox(height: 4),
          Text(
            w.defences(id) == 0 ? 'Ya no puede defenderse. Vuestros botes tomarán el muelle en cuanto el grupo se acerque.' : 'El grupo callará las baterías desde lejos y después desembarcará. Si cortas sus convoyes, se queda sin misiles ni reparaciones.',
            style: _p,
          ),
          const SizedBox(height: 14),
          if (hand != null)
            _Act('Liberar ${b.def.name}', Icons.flag_outlined, hand, () => screen.command(hand, Duty.assault, base: id), color: C.vorn),
        ],
        if (b.open) ...[
          if (docked.isNotEmpty) _title('En el muelle'),
          for (final s in docked)
            () {
              final want = World.wants(s);
              return _meter(s.name, 1 - want, want < 0.02 ? 'listo' : '${((1 - want) * 100).round()} %');
            }(),
          if (docked.isNotEmpty)
            Text(
              w.supplies < 2
                  ? 'Faltan suministros: solo avanza el casco, y despacio.'
                  : 'Reparan y cargan solos, a cuenta de tus suministros. Zarpa cuando quieras.',
              style: _p,
            ),
          _title('Alistar un barco nuevo'),
          for (final MapEntry(key: cls, value: price) in World.prices.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: SizedBox(
                width: double.infinity,
                child: Btn(
                  '${shipClass(cls).type}, $price suministros',
                  sub: shipClass(cls).role,
                  onTap: w.canCommission(cls) ? () => screen.act(() => w.commission(cls, id)) : null,
                ),
              ),
            ),
          Text('Tienes ${w.fleetShips.length} de ${w.fleetLimit} barcos que te permite tu empleo de ${w.title.toLowerCase()}.', style: _p),
          const SizedBox(height: 14),
          if (hand != null && !hand.docked)
            _Act('Amarrar en ${b.def.name}', Icons.anchor, hand, () => screen.command(hand, Duty.dock, base: id)),
        ],
        _title('Su historia'),
        Text(b.def.history, style: _p),
        const SizedBox(height: 10),
        Btn('Ver en el mapa', icon: Icons.my_location, onTap: () => screen.lookAt(b.dock, zoom: 0.12)),
      ],
    );
  }
}

class _QuestSheet extends StatelessWidget {
  const _QuestSheet(this.screen);
  final WorldScreenState screen;

  @override
  Widget build(BuildContext context) {
    final w = screen.world, hand = screen.desk.hand;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Head('Encargos', hand == null ? 'No tienes ningún grupo en la mar' : 'Los cumplirá ${hand.name}'),
        for (final q in w.board.quests)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(q.title, style: T.strong.copyWith(color: C.foam, fontSize: 19)),
                Text(
                  [
                    q.giver,
                    if (q.until case final t?) 'quedan ${WorldPainter.span(math.max(0, t - w.time) / Scale.hour)}',
                    if (hand != null) 'a ${(hand.pos.dist(q.at ?? w.board.rumour(q.squad!)) / Scale.perKm).round()} km',
                  ].join(', '),
                  style: T.label.copyWith(color: C.mute),
                ),
                const SizedBox(height: 4),
                Text(q.text, style: _p),
                const SizedBox(height: 4),
                Text(q.prize, style: T.label.copyWith(color: C.gold)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Btn(
                      'Encargarlo',
                      filled: q.kind == QuestKind.free,
                      color: C.gold,
                      dense: true,
                      onTap: hand == null ? null : () => screen.assign(q, hand),
                    ),
                    const SizedBox(width: 8),
                    Btn('Ver', dense: true, onTap: () => screen.lookAt(q.at ?? w.board.rumour(q.squad!))),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Una llamada. El mundo no espera: si nadie contesta, decide el silencio.
class _RadioSheet extends StatelessWidget {
  const _RadioSheet(this.screen);
  final WorldScreenState screen;

  @override
  Widget build(BuildContext context) {
    final w = screen.world, c = w.call;
    if (c == null) return const SizedBox();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Head(c.title, 'Esperan respuesta ${WorldPainter.span(w.callLeft)}', color: C.gold),
        for (final (who, text) in c.lines) ...[
          Text(who, style: T.strong.copyWith(color: C.gold)),
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(text, style: _p.copyWith(fontSize: 15.5)),
          ),
        ],
        for (final Choice k in c.choices)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SizedBox(
              width: double.infinity,
              child: Btn(k.label, sub: k.effect, onTap: () => screen.answer(k)),
            ),
          ),
      ],
    );
  }
}

class _CareerSheet extends StatelessWidget {
  const _CareerSheet(this.screen);
  final WorldScreenState screen;

  @override
  Widget build(BuildContext context) {
    final w = screen.world, next = World.ranks.elementAtOrNull(w.rank + 1), base = World.ranks[w.rank].$1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Head(w.title, w.clock),
        if (next != null)
          _meter('Hasta ${next.$2.toLowerCase()}', (w.renown - base) / (next.$1 - base), '${w.renown.round()}/${next.$1}', color: C.gold),
        _meter('Ministerio', w.mando / 100, '${w.mando.round()}'),
        Text('Cuanto más confíe en ti, más suministros envía cada día.', style: _p.copyWith(color: C.mute)),
        _meter('Pueblo', w.pueblo / 100, '${w.pueblo.round()}'),
        Text('Lo que piensa de ti la gente del Estrecho. Lo recordará cuando todo acabe.', style: _p.copyWith(color: C.mute)),
        _title('Tus barcos'),
        for (final s in w.fleetShips)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: SizedBox(
              width: double.infinity,
              child: Btn(
                s.name,
                sub: '${s.officer!.name}, nivel ${s.officer!.level}${s.officer!.pending > 0 ? '. Puede aprender algo nuevo' : ''}',
                onTap: () => screen.open(s),
              ),
            ),
          ),
        _title('Bitácora'),
        for (final n in w.notes.reversed.take(30))
          InkWell(
            onTap: n.at == null ? null : () => screen.lookAt(n.at!),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 48,
                    child: Text(w.stamp(n.time), style: T.label.copyWith(color: C.mute)),
                  ),
                  Expanded(
                    child: Text(n.who == null ? n.text : '${n.who}: ${n.text}', style: _p.copyWith(color: Feed.ink(n.tone))),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
