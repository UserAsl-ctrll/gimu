import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../sim/specs.dart';
import '../sim/squad.dart';
import '../sim/theater.dart';
import '../sim/units.dart';
import '../world/quests.dart';
import '../world/story.dart';
import '../world/world.dart';
import 'cards.dart';
import 'icons.dart';
import 'people.dart';
import 'sheets.dart';
import 'theme.dart';
import 'world_screen.dart';

/// Lo que hay siempre sobre el mapa. Reglas: un icono antes que una palabra, un solo aviso a la vez,
/// una sola pieza de oro y nada en el centro.

// ---------------------------------------------------------------------- arriba

/// Empleo, reloj, suministros y víveres. Lo demás está en la ficha de mando.
class TopStrip extends StatelessWidget {
  const TopStrip(this.world, {super.key, required this.onTap});
  final World world;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final w = world, night = w.light < 0.5, next = World.ranks.elementAtOrNull(w.rank + 1), base = World.ranks[w.rank].$1;
    return Press(
      label: 'Mando: ${w.title}',
      onTap: onTap,
      builder: (d) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Plate(
            edge: C.gold,
            child: SizedBox(
              width: 50,
              height: 46,
              child: Column(
                children: [
                  const Expanded(child: Icon(I.rank, color: C.gold, size: 33)),
                  Bar(next == null ? 1 : (w.renown - base) / (next.$1 - base), color: C.gold, height: 4),
                ],
              ),
            ),
          ),
          const SizedBox(width: 6),
          Plate(
            padding: const EdgeInsets.symmetric(horizontal: 13),
            child: SizedBox(
              height: 46,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(night ? I.moon : I.sun, color: night ? C.own : C.gold, size: 19),
                  const SizedBox(width: 6),
                  SizedBox(width: 41, child: Text(w.stamp(w.time), style: T.strong.copyWith(fontSize: 19))),
                  const SizedBox(width: 14),
                  Fact(I.crate, '${w.supplies.round()}', size: 19, color: w.supplies < 10 ? C.bad : C.foam),
                  const SizedBox(width: 14),
                  Fact(
                    I.grain,
                    '${w.reserves.toStringAsFixed(1).replaceAll('.', ',')} d',
                    size: 19,
                    color: w.reserves < 1 ? C.bad : C.foam,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

extension QuestLook on Quest {
  IconData get icon => switch (kind) {
    QuestKind.free => I.flag,
    QuestKind.escort => I.convoy,
    QuestKind.hunt => I.swords,
    QuestKind.capture => I.anchor,
    QuestKind.rescue => I.lifebuoy,
    QuestKind.scout => I.spy,
  };
}

/// ¿Está ya [s] cumpliendo [q]?
bool onIt(Quest q, Squad s) => switch (q.kind) {
  QuestKind.free => s.duty == Duty.assault && s.base == q.base,
  QuestKind.escort => s.duty == Duty.escort && s.ward == q.squad,
  QuestKind.hunt || QuestKind.capture => s.duty == Duty.attack && s.prey == q.squad,
  _ => s.duty == Duty.go && s.goal != null && s.goal!.dist(q.at!) < 9000,
};

/// El encargo que se lleva entre manos. Solo uno; los demás esperan en su ficha.
class Tracker extends StatelessWidget {
  const Tracker(this.screen, this.quest, {super.key});
  final WorldScreenState screen;
  final Quest quest;

  @override
  Widget build(BuildContext context) {
    final w = screen.world, hand = screen.desk.hand, at = w.board.place(quest), going = w.mine.any((s) => onIt(quest, s));
    final far = hand == null ? null : hand.pos.dist(at) / Scale.perKm;
    return Press(
      label: 'Encargo: ${quest.title}',
      onTap: () => screen.lookAt(at),
      builder: (_) => Plate(
        cut: 8,
        padding: const EdgeInsets.fromLTRB(8, 5, 12, 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(quest.icon, color: C.gold, size: 25),
            const SizedBox(width: 9),
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(quest.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.strong),
                  Text(
                    [
                      if (far != null) '${far.round()} km',
                      if (quest.until case final t?) 'quedan ${span(math.max(0, t - w.time) / Scale.hour)}',
                      if (going) 'en marcha',
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.label.copyWith(color: going ? C.good : C.mute, fontSize: 15),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Color toneInk(Tone t) => switch (t) {
  Tone.alert => C.warn,
  Tone.good => C.good,
  Tone.bad => C.bad,
  _ => C.own,
};

/// Lo último que han dicho, con su cara. Uno a la vez: el resto queda en la bitácora.
class Toast extends StatelessWidget {
  const Toast(this.note, {super.key, required this.onTap});
  final Note note;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = toneInk(note.tone);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      builder: (_, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(-26 * (1 - v), 0), child: child),
      ),
      child: Press(
        label: note.who == null ? note.text : '${note.who}: ${note.text}',
        onTap: onTap,
        builder: (_) => Plate(
          cut: 8,
          edge: ink.withValues(alpha: 0.75),
          child: IntrinsicHeight(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (note.who != null)
                  Image.asset(faceOf(note.who), width: 52, height: 56, fit: BoxFit.cover, alignment: const Alignment(0, -0.5))
                else
                  SizedBox(
                    width: 44,
                    height: 44,
                    child: Icon(
                      switch (note.tone) {
                        Tone.good => I.medal,
                        Tone.bad => I.warning,
                        Tone.alert => I.warning,
                        _ => I.radio,
                      },
                      color: ink,
                      size: 25,
                    ),
                  ),
                ColoredBox(color: ink, child: const SizedBox(width: 3)),
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 6, 12, 6),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (note.who case final who?) Text(who, style: T.strong.copyWith(color: ink, fontSize: 15)),
                        Text(note.text, maxLines: 2, overflow: TextOverflow.ellipsis, style: T.body.copyWith(fontSize: 14.5, height: 1.22)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Misiles en camino: cuántos, contra quién y cuánto falta. Tocarlo lleva allí.
class Incoming extends StatelessWidget {
  const Incoming(this.screen, {super.key});
  final WorldScreenState screen;

  @override
  Widget build(BuildContext context) {
    final w = screen.world;
    final salvo = [
      for (final m in w.missiles)
        if (m.side == Side.vorn && m.known && !m.lost && m.target.side == Side.auria) m,
    ];
    if (salvo.isEmpty) return const SizedBox();
    double left(Missile m) => m.pos.dist(m.target.pos) / Missile.speed;
    final first = salvo.reduce((a, b) => left(a) < left(b) ? a : b), beat = 0.55 + 0.45 * math.sin(screen.desk.now * 7).abs();
    return Press(
      label: 'Misiles contra ${first.target.name}',
      onTap: () => screen.lookAt(first.target.pos, zoom: 0.16),
      builder: (_) => Plate(
        metal: Metal.red,
        edge: Color.lerp(Metal.red.edge, C.foam, beat),
        padding: const EdgeInsets.fromLTRB(10, 5, 14, 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(I.salvo, color: C.foam.withValues(alpha: beat), size: 27),
            const SizedBox(width: 9),
            Flexible(
              child: Text(
                '${salvo.length == 1 ? '1 misil' : '${salvo.length} misiles'} contra ${first.target.name}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: T.strong,
              ),
            ),
            const SizedBox(width: 12),
            Text('${left(first).round()} s', style: T.h2.copyWith(fontSize: 25)),
          ],
        ),
      ),
    );
  }
}

// --------------------------------------------------------------------- derecha

extension DutyIcon on Squad {
  IconData get icon => docked
      ? I.anchor
      : switch (duty) {
          Duty.hold => I.halt,
          Duty.go => I.pin,
          Duty.patrol => I.patrol,
          Duty.attack => I.swords,
          Duty.assault => I.flag,
          Duty.escort => I.guard,
          Duty.dock => I.dock,
          Duty.retire => I.back,
        };
}

/// Tus grupos, en el borde del pulgar. Tocar elige, tocar otra vez lleva la cámara, arrastrar al mapa ordena.
class SquadRail extends StatelessWidget {
  const SquadRail(this.screen, {super.key});
  final WorldScreenState screen;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [for (final q in screen.world.mine) Padding(padding: const EdgeInsets.only(bottom: 9), child: _SquadCard(screen, q))],
  );
}

class _SquadCard extends StatelessWidget {
  const _SquadCard(this.screen, this.q);
  final WorldScreenState screen;
  final Squad q;

  @override
  Widget build(BuildContext context) {
    final w = screen.world, on = q == screen.desk.hand, hot = w.time < q.hotUntil && !q.docked;
    final learns = q.ships.any((s) => (s.officer?.pending ?? 0) > 0);
    return GestureDetector(
      onPanStart: q.docked && !q.alive ? null : (d) => screen.carry(q, d.globalPosition),
      onPanUpdate: (d) => screen.carryTo(d.globalPosition),
      onPanEnd: (_) => screen.release(),
      onPanCancel: () => screen.release(cancel: true),
      child: Press(
        label: '${q.name}: ${w.describe(q)}',
        onTap: () => screen.choose(q),
        builder: (_) => Stack(
          clipBehavior: Clip.none,
          children: [
            Plate(
              edge: on ? C.gold : (hot ? Color.lerp(C.bad, C.foam, 0.5 + 0.5 * math.sin(screen.desk.now * 6)) : null),
              child: SizedBox(
                width: 72,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ColoredBox(
                      color: hot ? const Color(0x80B03020) : (on ? const Color(0x5963BDF0) : const Color(0x2663BDF0)),
                      child: SizedBox(
                        height: 42,
                        width: 72,
                        child: Opacity(
                          opacity: hot ? 0.75 : 1,
                          child: Image.asset(q.lead!.cls.heroImage, fit: BoxFit.cover, alignment: const Alignment(0.1, 0.1)),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(6, 5, 6, 5),
                      child: Row(
                        children: [
                          Icon(q.icon, size: 16, color: on ? C.gold : C.foam),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Column(
                              children: [
                                for (final s in q.ships.take(4))
                                  Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 1),
                                    child: Bar(s.health, height: 3.5, color: healthColor(s.health)),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (learns) const Positioned(left: -7, top: -7, child: _Badge(I.up)),
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.icon);
  final IconData icon;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: C.gold,
      shape: BoxShape.circle,
      border: Border.all(color: C.ink, width: 2),
    ),
    child: SizedBox(width: 24, height: 24, child: Icon(icon, size: 14, color: C.ink)),
  );
}

// ----------------------------------------------------------------------- abajo

/// Reloj del juego: pausa y velocidad.
class ClockPad extends StatelessWidget {
  const ClockPad({super.key, required this.speed, required this.speeds, required this.onChanged, this.capped});
  final double speed;
  final List<double> speeds;
  final ValueChanged<double> onChanged;

  /// Lo que lleva de verdad cuando un combate lo ha frenado.
  final double? capped;

  @override
  Widget build(BuildContext context) {
    final stopped = speed == 0, next = speeds[(speeds.indexOf(speed) + 1) % speeds.length];
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Knob(
          stopped ? 'Reanudar' : 'Pausa',
          icon: stopped ? I.play : I.pause,
          size: 46,
          metal: stopped ? Metal.gold : Metal.steel,
          onTap: () => onChanged(stopped ? 1 : 0),
        ),
        const SizedBox(width: 6),
        Press(
          label: 'Velocidad ${speed.round()}',
          onTap: () => onChanged(next),
          builder: (d) => Padding(
            padding: EdgeInsets.only(top: d * 3),
            child: Plate(
              metal: Metal.steel,
              lip: 4 - d * 3,
              edge: capped == null ? null : C.warn,
              padding: const EdgeInsets.symmetric(horizontal: 11),
              child: SizedBox(
                height: 46,
                child: Row(
                  children: [
                    Icon(I.fast, size: 19, color: capped == null ? C.foam : C.warn),
                    const SizedBox(width: 6),
                    SizedBox(
                      width: 34,
                      child: Text(
                        '×${(capped ?? speed).toStringAsFixed((capped ?? speed) < 3 && (capped ?? speed) % 1 > 0.05 ? 1 : 0).replaceAll('.', ',')}',
                        style: T.strong.copyWith(fontSize: 20, color: capped == null ? C.foam : C.warn),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Lo que toca ahora, en oro y donde llega el pulgar. Como mucho una cosa.
class Prime extends StatelessWidget {
  const Prime(this.screen, {super.key});
  final WorldScreenState screen;

  @override
  Widget build(BuildContext context) {
    final w = screen.world;
    if (w.call case final Call c) {
      return _button(
        'Contestar',
        '${c.lines.first.$1.split(' ').last}, quedan ${span(w.callLeft)}',
        I.radio,
        () => screen.open(Panel.radio),
      );
    }
    for (final s in w.fleetShips) {
      if (s.officer!.pending > 0) return _button('Subir de nivel', s.officer!.name, I.up, () => screen.open(s));
    }
    final q = w.board.current, hand = screen.desk.hand;
    if (q != null && hand != null && hand.duty == Duty.hold && !hand.docked && w.danger == 0) {
      return _button('Zarpar', q.title, q.icon, () => screen.assign(q, hand));
    }
    return const SizedBox();
  }

  Widget _button(String label, String sub, IconData icon, VoidCallback go) => TweenAnimationBuilder<double>(
    key: ValueKey('$label$sub'.split(',').first),
    tween: Tween(begin: 0, end: 1),
    duration: const Duration(milliseconds: 320),
    curve: Curves.easeOutBack,
    builder: (_, v, child) => Transform.scale(scale: 0.8 + 0.2 * v, alignment: Alignment.centerLeft, child: child),
    child: Btn(label, sub: sub, icon: icon, metal: Metal.gold, onTap: go),
  );
}

/// El grupo que manda ahora y sus órdenes, entre los dos botones grandes de las esquinas.
class Dock extends StatelessWidget {
  const Dock(this.screen, {super.key, this.clock});
  final WorldScreenState screen;

  /// Reloj, si va en la misma fila que el nombre del grupo.
  final Widget? clock;

  @override
  Widget build(BuildContext context) {
    final w = screen.world, q = screen.desk.hand;
    final size = MediaQuery.sizeOf(context).width < 390 ? 54.0 : 60.0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: q?.lead == null
                  ? const SizedBox()
                  : Press(
                      label: 'Ficha de ${q!.lead!.name}',
                      onTap: () => screen.open(q.lead),
                      builder: (_) => Plate(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Image.asset(
                              faceOf(q.lead!.officer?.name),
                              width: 46,
                              height: 50,
                              fit: BoxFit.cover,
                              alignment: const Alignment(0, -0.5),
                            ),
                            Flexible(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(10, 0, 14, 0),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(q.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.strong.copyWith(fontSize: 19)),
                                    Text(
                                      w.describe(q),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: T.label.copyWith(fontSize: 15),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
            if (clock != null) ...[const SizedBox(width: 8), clock!],
          ],
        ),
        const SizedBox(height: 7),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Knob(
              'Encargos',
              icon: I.log,
              caption: 'Encargos',
              size: size,
              badge: w.board.quests.length,
              onTap: () => screen.open(Panel.quests),
            ),
            Expanded(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final o in q == null ? const <Widget>[] : _orders(q, size - 4))
                    Flexible(
                      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 3), child: o),
                    ),
                ],
              ),
            ),
            Knob(
              screen.afar ? 'Volver al grupo' : 'Carta',
              icon: screen.afar ? I.helm : I.map,
              caption: screen.afar ? 'Grupo' : 'Carta',
              size: size,
              onTap: screen.chart,
            ),
          ],
        ),
      ],
    );
  }

  List<Widget> _orders(Squad q, double size) {
    final w = screen.world, haven = w.havens(q.pos).first, joins = w.joinable(q).firstOrNull;
    Widget order(String label, String caption, IconData icon, VoidCallback? go, {Metal metal = Metal.hull}) =>
        Knob(label, icon: icon, caption: caption, size: size, metal: metal, onTap: go);
    return [
      order('Postura: ${q.stance.label}', q.stance.label, switch (q.stance) {
        Stance.silent => I.silent,
        Stance.guard => I.guard,
        Stance.hunt => I.aim,
      }, () => screen.stance(q)),
      if (w.canStrike(q))
        order(
          'Ataque aéreo',
          q.sorties > 0 ? 'Saliendo' : 'Cazas ${q.ships.fold(0, (a, s) => a + s.jets)}',
          I.takeoff,
          q.sorties > 0 ? null : () => screen.act(() => w.airStrike(q)),
          metal: Metal.steel,
        )
      else if (q.duty == Duty.go && q.goal != null)
        order('Patrullar', 'Patrullar', I.patrol, () => screen.patrol(q, q.goal!)),
      if (q.duty != Duty.hold) order('Alto', 'Alto', I.halt, () => screen.command(q, Duty.hold)),
      if (q.docked)
        order('Muelle', 'Muelle', I.repair, () => screen.open(w.bases[q.ships.first.berth]))
      else if (q.duty != Duty.dock)
        order('A puerto, ${haven.def.name}', haven.def.name, I.anchor, () => screen.command(q, Duty.dock, base: haven.def.id)),
      if (joins != null) order('Reunir con ${joins.name}', 'Reunir', I.join, () => screen.join(q, joins)),
    ];
  }
}

/// Una frase corta, junto a un dedo. Se va sola al hacer lo que dice.
class Hint extends StatelessWidget {
  const Hint(this.text, this.now, {super.key});
  final String text;
  final double now;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Transform.translate(
      offset: Offset(0, 2.5 * math.sin(now * 3)),
      child: Plate(
        edge: C.gold,
        padding: const EdgeInsets.fromLTRB(11, 8, 15, 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(I.finger, color: C.gold, size: 26),
            const SizedBox(width: 9),
            Flexible(child: Text(text, style: T.strong.copyWith(fontSize: 19))),
          ],
        ),
      ),
    ),
  );
}
