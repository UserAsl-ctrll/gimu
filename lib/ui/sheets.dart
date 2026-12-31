import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../sim/squad.dart';
import '../sim/theater.dart';
import '../sim/units.dart';
import '../world/quests.dart';
import '../world/story.dart';
import '../world/world.dart';
import 'cards.dart';
import 'hud.dart';
import 'icons.dart';
import 'people.dart';
import 'theme.dart';
import 'world_screen.dart';

/// Fichas que no son de una cosa del mapa.
enum Panel { quests, career, radio }

/// Ficha abierta sobre el mundo, que sigue andando detrás. Mide lo que su contenido.
class Sheet extends StatelessWidget {
  const Sheet({super.key, required this.screen, required this.what, required this.onClose, required this.side});
  final WorldScreenState screen;
  final Object what;
  final VoidCallback onClose;

  /// Entra por el lado en vez de por abajo.
  final bool side;

  @override
  Widget build(BuildContext context) {
    final body = switch (what) {
      final Ship s when s.friend => ShipCard(screen, s),
      final Ship s => NeutralCard(s),
      final Squad q when q.side.isFoe => ContactCard(screen, q),
      final Squad q => ConvoyCard(screen, q),
      final Base b => BaseCard(screen, b),
      final Site s => BaseCard(screen, screen.world.bases[s.base]!),
      Panel.quests => _Quests(screen),
      Panel.radio => _Radio(screen),
      _ => _Career(screen),
    };
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 1, end: 0),
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      builder: (_, v, child) => FractionalTranslation(translation: side ? Offset(v, 0) : Offset(0, v), child: child),
      child: Plate(
        cut: 16,
        child: Stack(
          children: [
            SingleChildScrollView(
              child: Padding(
                padding: EdgeInsets.only(bottom: 14 + MediaQuery.paddingOf(context).bottom),
                child: SizedBox(width: double.infinity, child: body),
              ),
            ),
            Positioned(
              right: 9,
              top: 9,
              child: Knob('Cerrar', icon: I.cross, size: 40, onTap: onClose),
            ),
          ],
        ),
      ),
    );
  }
}

// --------------------------------------------------------------- piezas comunes

/// Cabecera con ilustración: el nombre va encima, sobre lo oscuro.
class Hero2 extends StatelessWidget {
  const Hero2(this.asset, this.title, this.sub, {super.key, this.height = 178, this.ink = C.gold, this.align = Alignment.center});
  final String asset, title, sub;
  final double height;
  final Color ink;
  final Alignment align;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(
          asset,
          fit: BoxFit.cover,
          alignment: align,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, _, _) => const SizedBox(),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x00142539), Color(0x33142539), Color(0xF01B2F48)],
              stops: [0.3, 0.55, 1],
            ),
          ),
        ),
        Positioned(
          left: 18,
          right: 18,
          bottom: 8,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: T.h2.copyWith(fontSize: 32, shadows: halo)),
              Text(
                sub,
                style: T.label.copyWith(color: ink, fontSize: 17, shadows: halo),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class Pad extends StatelessWidget {
  const Pad(this.child, {super.key, this.top = 12});
  final Widget child;
  final double top;

  @override
  Widget build(BuildContext context) => Padding(padding: EdgeInsets.fromLTRB(16, top, 16, 0), child: child);
}

class Heading extends StatelessWidget {
  const Heading(this.text, {super.key, this.icon, this.trailing});
  final String text;
  final IconData? icon;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Pad(
    top: 16,
    Row(
      children: [
        if (icon != null) ...[Icon(icon, color: C.gold, size: 22), const SizedBox(width: 8)],
        Expanded(child: Text(text, style: T.strong.copyWith(fontSize: 20))),
        ?trailing,
      ],
    ),
  );
}

/// Icono, barra y cifra. Sin nombre: el icono ya lo dice, y quien lo necesite lo oye en el lector de pantalla.
class Meter extends StatelessWidget {
  const Meter(this.icon, this.label, this.value, this.text, {super.key, this.color, this.parts = 1});
  final IconData icon;
  final String label, text;
  final double value;
  final Color? color;
  final int parts;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$label: $text',
    excludeSemantics: true,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 22, color: C.mute),
          const SizedBox(width: 10),
          SizedBox(
            width: 86,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(label, style: T.label.copyWith(color: C.foam)),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Bar(value, color: color ?? healthColor(value), parts: parts),
          ),
          SizedBox(
            width: 56,
            child: Text(text, textAlign: TextAlign.right, style: T.strong),
          ),
        ],
      ),
    ),
  );
}

/// Lo que se gana o se pierde, con sus iconos.
class GainRow extends StatelessWidget {
  const GainRow({super.key, this.supplies = 0, this.mando = 0, this.pueblo = 0, this.size = 18});
  final int supplies, mando, pueblo;
  final double size;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 16,
    runSpacing: 4,
    children: [
      for (final (icon, n, name) in [(I.crate, supplies, 'suministros'), (I.ministry, mando, 'Ministerio'), (I.people, pueblo, 'pueblo')])
        if (n != 0)
          Semantics(
            label: '$name $n',
            excludeSemantics: true,
            child: Fact(icon, '${n > 0 ? '+' : '−'}${n.abs()}', size: size, color: n > 0 ? C.good : C.bad),
          ),
    ],
  );
}

/// Lo que no hace falta para jugar, a un toque.
class More extends StatefulWidget {
  const More(this.label, this.children, {super.key});
  final String label;
  final List<Widget> children;

  @override
  State<More> createState() => _MoreState();
}

class _MoreState extends State<More> {
  bool _open = false;

  @override
  Widget build(BuildContext context) => Pad(
    top: 14,
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Press(
          label: widget.label,
          onTap: () => setState(() => _open = !_open),
          builder: (_) => Plate(
            metal: Metal.well,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Row(
              children: [
                const Icon(I.info, size: 20, color: C.mute),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(widget.label, style: T.label.copyWith(color: C.foam)),
                ),
                Icon(_open ? Icons.expand_less : Icons.expand_more, color: C.mute),
              ],
            ),
          ),
        ),
        if (_open)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: widget.children),
          ),
      ],
    ),
  );
}

// -------------------------------------------------------------------- encargos

class _Quests extends StatelessWidget {
  const _Quests(this.screen);
  final WorldScreenState screen;

  @override
  Widget build(BuildContext context) {
    final w = screen.world, hand = screen.desk.hand;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Pad(top: 16, Text('Encargos', style: T.h2.copyWith(fontSize: 30))),
        Pad(top: 2, Text(hand == null ? 'No tienes ningún grupo en la mar' : 'Los cumplirá ${hand.name}', style: T.label)),
        for (final (i, q) in w.board.quests.indexed) Pad(_card(w, q, hand, i == 0)),
      ],
    );
  }

  Widget _card(World w, Quest q, Squad? hand, bool first) {
    final at = w.board.place(q), going = hand != null && onIt(q, hand);
    return Plate(
      metal: Metal.well,
      cut: 11,
      edge: going ? C.good : null,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Plate(
                metal: Metal.steel,
                cut: 8,
                child: SizedBox(width: 54, height: 54, child: Icon(q.icon, color: C.gold, size: 34)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(q.title, style: T.strong.copyWith(fontSize: 21)),
                    const SizedBox(height: 3),
                    Wrap(
                      spacing: 14,
                      children: [
                        if (hand != null) Fact(I.route, '${(hand.pos.dist(at) / Scale.perKm).round()} km', size: 16, tint: C.mute),
                        if (q.until case final t?) Fact(I.hourglass, span(math.max(0, t - w.time) / Scale.hour), size: 16, tint: C.mute),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          Text(q.text, style: T.body.copyWith(color: C.foam.withValues(alpha: 0.86), fontSize: 14.5)),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: GainRow(supplies: q.supplies.round(), mando: q.mando.round(), pueblo: q.pueblo.round()),
              ),
              Knob('Ver ${q.title}', icon: I.pin, size: 42, onTap: () => screen.lookAt(at, close: true)),
              const SizedBox(width: 8),
              if (going)
                const Fact(I.check, 'En ello', tint: C.good, color: C.good)
              else
                Btn(
                  'Zarpar',
                  metal: first ? Metal.gold : Metal.steel,
                  dense: true,
                  onTap: hand == null ? null : () => screen.assign(q, hand),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------------- radio

/// Una llamada. Cada frase con la cara de quien la dice; al final, qué se contesta.
/// El mundo no espera: si nadie contesta, decide el silencio.
class _Radio extends StatefulWidget {
  const _Radio(this.screen);
  final WorldScreenState screen;

  @override
  State<_Radio> createState() => _RadioState();
}

class _RadioState extends State<_Radio> {
  int _i = 0;

  @override
  Widget build(BuildContext context) {
    final w = widget.screen.world, c = w.call;
    if (c == null) return const SizedBox();
    final i = _i.clamp(0, c.lines.length - 1), last = i == c.lines.length - 1;
    final (who, text) = c.lines[i];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Pad(
          top: 16,
          Padding(
            padding: const EdgeInsets.only(right: 48),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(c.title, style: T.h2.copyWith(fontSize: 28)),
                const SizedBox(height: 4),
                Fact(I.hourglass, 'Esperan ${span(w.callLeft)}', size: 16, tint: C.warn, color: C.mute),
              ],
            ),
          ),
        ),
        Pad(
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: last ? null : () => setState(() => _i = i + 1),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Face(who, size: 104, edge: C.gold),
                const SizedBox(width: 14),
                Expanded(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 124),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(who, style: T.strong.copyWith(color: C.gold, fontSize: 19)),
                        const SizedBox(height: 5),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 180),
                          layoutBuilder: (now, old) => Stack(children: [...old, ?now]),
                          child: Text('«$text»', key: ValueKey(i), style: T.body.copyWith(fontSize: 17, height: 1.35)),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (!last)
          Pad(
            SizedBox(
              width: double.infinity,
              child: Btn('Seguir', icon: I.play, metal: Metal.gold, onTap: () => setState(() => _i = i + 1)),
            ),
          )
        else
          for (final Choice k in c.choices)
            Pad(
              top: 10,
              Press(
                label: k.label,
                onTap: () => widget.screen.answer(k),
                builder: (d) => Padding(
                  padding: EdgeInsets.only(top: d * 3),
                  child: Plate(
                    metal: Metal.steel,
                    lip: 4 - d * 3,
                    padding: const EdgeInsets.fromLTRB(15, 10, 15, 11),
                    child: SizedBox(
                      width: double.infinity,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(k.label, style: T.strong.copyWith(fontSize: 20)),
                          const SizedBox(height: 2),
                          Text(k.effect, style: T.label.copyWith(color: C.foam.withValues(alpha: 0.85), fontSize: 15.5)),
                          const SizedBox(height: 6),
                          GainRow(supplies: k.supplies, mando: k.mando, pueblo: k.pueblo, size: 17),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
      ],
    );
  }
}

// ----------------------------------------------------------------------- mando

class _Career extends StatelessWidget {
  const _Career(this.screen);
  final WorldScreenState screen;

  @override
  Widget build(BuildContext context) {
    final w = screen.world, next = World.ranks.elementAtOrNull(w.rank + 1), base = World.ranks[w.rank].$1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Pad(
          top: 16,
          Row(
            children: [
              Plate(
                edge: C.gold,
                child: const SizedBox(width: 74, height: 74, child: Icon(I.rank, color: C.gold, size: 52)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 46),
                      child: Text(w.title, style: T.h2.copyWith(fontSize: 28)),
                    ),
                    Text(w.clock, style: T.label),
                    const SizedBox(height: 8),
                    if (next != null) ...[
                      Bar((w.renown - base) / (next.$1 - base), color: C.gold),
                      const SizedBox(height: 4),
                      Text(
                        '${(next.$1 - w.renown).ceil()} de renombre para ${next.$2.toLowerCase()}',
                        style: T.label.copyWith(fontSize: 14.5),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        Pad(Meter(I.ministry, 'Ministerio', w.mando / 100, '${w.mando.round()}', color: C.own)),
        Pad(top: 0, Meter(I.people, 'Pueblo', w.pueblo / 100, '${w.pueblo.round()}', color: C.own)),
        Heading(
          'Tu flota',
          icon: I.fleet,
          trailing: Text('${w.fleetShips.length} de ${w.fleetLimit}', style: T.strong),
        ),
        Pad(
          top: 10,
          LayoutBuilder(
            builder: (_, box) => Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [for (final s in w.fleetShips) SizedBox(width: (box.maxWidth - 10) / 2, child: _tile(s))],
            ),
          ),
        ),
        More('Por qué estás aquí', [
          for (final p in intro)
            Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: Text(p, style: T.body),
            ),
        ]),
        const Heading('Bitácora', icon: I.log),
        for (final n in w.notes.reversed.take(24))
          GestureDetector(
            onTap: n.at == null ? null : () => screen.lookAt(n.at!, close: true),
            child: Pad(
              top: 9,
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 46, child: Text(w.stamp(n.time), style: T.label.copyWith(fontSize: 15))),
                  Padding(
                    padding: const EdgeInsets.only(top: 6, right: 10),
                    child: SizedBox.square(dimension: 7, child: ColoredBox(color: toneInk(n.tone))),
                  ),
                  Expanded(
                    child: Text(n.who == null ? n.text : '${n.who}: ${n.text}', style: T.body.copyWith(fontSize: 14.5, height: 1.25)),
                  ),
                ],
              ),
            ),
          ),
        Pad(top: 18, Text('Iconos de game-icons.net (Lorc, Delapouite, Skoll y otros), CC BY 3.0.', style: T.label.copyWith(fontSize: 13))),
      ],
    );
  }

  Widget _tile(Ship s) => Press(
    label: s.name,
    onTap: () => screen.open(s),
    builder: (_) => Plate(
      metal: Metal.well,
      edge: s.officer!.pending > 0 ? C.gold : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Image.asset(s.cls.heroImage, height: 78, width: double.infinity, fit: BoxFit.cover),
          Padding(
            padding: const EdgeInsets.fromLTRB(9, 7, 9, 9),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(s.name, style: T.strong)),
                    if (s.officer!.pending > 0)
                      const Icon(I.up, color: C.gold, size: 18)
                    else
                      Text('Nv. ${s.officer!.level}', style: T.label),
                  ],
                ),
                const SizedBox(height: 5),
                Bar(s.health, color: healthColor(s.health), height: 6),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
