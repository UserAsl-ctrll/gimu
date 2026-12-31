import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../campaign/campaign.dart';
import '../campaign/story.dart';
import '../sim/battle.dart';
import '../sim/specs.dart';
import '../sim/units.dart';
import '../sim/v2.dart';
import 'battle_painter.dart';
import 'fx.dart';
import 'images.dart';
import 'theme.dart';
import 'unit_card.dart';

class _Frame extends ChangeNotifier {
  void tick() => notifyListeners();
}

class BattleScreen extends StatefulWidget {
  const BattleScreen({
    super.key,
    required this.campaign,
    required this.battle,
    required this.brief,
    required this.images,
    required this.onEnd,
  });

  final Campaign campaign;
  final Battle battle;
  final Brief brief;
  final GameImages images;
  final void Function(Battle) onEnd;

  @override
  State<BattleScreen> createState() => BattleScreenState();
}

class BattleScreenState extends State<BattleScreen> with SingleTickerProviderStateMixin implements CardHost {
  @override
  Battle get battle => widget.battle;
  @override
  Campaign get campaign => widget.campaign;

  final cam = BattleCamera();
  final sel = BattleSelection();
  final fx = Fx();
  final _frame = _Frame();
  late final Ticker _ticker = createTicker(_onTick);
  Duration _last = Duration.zero;
  double _hudT = 0, _endT = 0, _zoom0 = 1;
  double speed = 0;
  bool _briefing = true, _ended = false, _askRetreat = false;
  (Ship, FlightTask)? _aiming;
  (String, double)? _alert;
  final List<String> _log = [];

  static const _speeds = [0.0, 1.0, 2.0, 4.0];

  @override
  void initState() {
    super.initState();
    sel.own.addAll(battle.fleet(Side.auria));
    cam.center = battle.fleet(Side.auria).fold(V2.zero, (a, s) => a + s.pos) * (1 / battle.fleet(Side.auria).length);
    _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  void _onTick(Duration now) {
    final dt = math.min((now - _last).inMicroseconds / 1e6, 0.1);
    _last = now;
    final g = dt * speed;
    if (g > 0) {
      battle.advance(g);
      for (final e in battle.drainEvents()) {
        fx.onEvent(e);
        if (e.kind == EventKind.log) {
          _log.insert(0, e.text);
          if (_log.length > 3) _log.removeLast();
        } else if (e.kind == EventKind.alert) {
          _alert = (e.text, battle.time + 6);
          if (speed > 1) speed = 1; // nada importante pasa a cámara rápida
        }
      }
      fx.update(battle, g);
      sel.own.removeWhere((s) => !s.alive);
    }
    _frame.tick();
    if ((_hudT += dt) > 0.12) {
      _hudT = 0;
      setState(() {});
    }
    if (battle.outcome != Outcome.ongoing && !_ended && (_endT += dt) > (battle.outcome == Outcome.retreat ? 0 : 2.2)) {
      _ended = true;
      widget.onEnd(battle);
    }
  }

  // -------------------------------------------------------------------- CardHost

  @override
  void changed() => setState(() {});

  @override
  void closeCard() => setState(() => sel.inspected = null);

  @override
  void aim(Ship from, FlightTask task) => setState(() {
    _aiming = (from, task);
    if (MediaQuery.sizeOf(context).width < 760) sel.inspected = null;
  });

  // --------------------------------------------------------------------- entrada

  Unit? _hitTest(Offset p) {
    Unit? best;
    var bd = double.infinity;
    void test(Unit u, V2 at, double r) {
      final d = (cam.toScreen(at) - p).distance;
      if (d < r && d < bd) (best, bd) = (u, d);
    }

    for (final s in battle.ships) {
      if (!s.alive) continue;
      final r = math.max(26.0, shownLength(s, cam.zoom) * 0.42);
      if (s.side == Side.auria) {
        test(s, s.pos, r);
      } else if (battle.trackOf(Side.auria, s) case final t?) {
        test(s, t.firm ? s.pos : t.pos, r);
      }
    }
    for (final s in battle.sites) {
      if (s.alive) test(s, s.pos, math.max(24, s.radius * cam.zoom));
    }
    return best;
  }

  void _tap(Offset p) {
    if (_briefing || _askRetreat) return;
    setState(() {
      if (_aiming case final a?) {
        battle.launch(a.$1, a.$2, cam.toWorld(p));
        _aiming = null;
        return;
      }
      final u = _hitTest(p);
      if (u != null) {
        sel.inspected = u;
        if (u is Ship && u.side == Side.auria) _select({u});
      } else if (sel.own.isNotEmpty) {
        _move(cam.toWorld(p));
      }
    });
  }

  void _select(Set<Ship> s) => sel.own
    ..clear()
    ..addAll(s);

  /// Varios barcos conservan su formación.
  void _move(V2 to) {
    final g = sel.own.toList();
    final c = g.fold(V2.zero, (a, s) => a + s.pos) * (1 / g.length);
    for (final s in g) {
      var off = s.pos - c;
      if (off.length > 700) off = off * (700 / off.length);
      battle.orderMove(s, to + off);
    }
  }

  /// Alterna entre ver todo el campo y volver a la flota.
  void _overview() => setState(() {
    final fit = math.min(cam.view.width / battle.size.x, cam.view.height / battle.size.y);
    if (cam.zoom > fit * 1.3) {
      cam.zoom = fit;
      cam.center = battle.size * 0.5;
    } else {
      final f = battle.fleet(Side.auria);
      cam.center = f.fold(V2.zero, (a, s) => a + s.pos) * (1 / math.max(1, f.length));
      cam.zoom = 0.4;
    }
  });

  void _zoomAt(Offset p, double k) {
    final before = cam.toWorld(p);
    cam.zoom *= k;
    cam.clamp(battle.size);
    cam.center = cam.center + (before - cam.toWorld(p));
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.space) {
      setState(() => speed = speed == 0 ? 1 : 0);
    } else if (k == LogicalKeyboardKey.escape) {
      setState(() {
        _aiming = null;
        sel.inspected = null;
      });
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  // -------------------------------------------------------------------- interfaz

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= 760;
    final card = sel.inspected == null ? null : UnitCard(sel.inspected!, this, key: ValueKey(sel.inspected));
    return Scaffold(
      backgroundColor: C.seaDark,
      body: Focus(
        autofocus: true,
        onKeyEvent: _key,
        child: Stack(
          children: [
            Positioned.fill(
              child: Listener(
                onPointerSignal: (e) {
                  if (e is PointerScrollEvent) _zoomAt(e.localPosition, math.exp(-e.scrollDelta.dy * 0.0014));
                },
                child: GestureDetector(
                  onTapUp: (d) => _tap(d.localPosition),
                  onScaleStart: (_) => _zoom0 = cam.zoom,
                  onScaleUpdate: (d) {
                    if (d.pointerCount > 1) _zoomAt(d.localFocalPoint, _zoom0 * d.scale / cam.zoom);
                    cam.center = cam.center - V2(d.focalPointDelta.dx, d.focalPointDelta.dy) * (1 / cam.zoom);
                  },
                  child: CustomPaint(
                    painter: BattlePainter(battle, cam, sel, fx, widget.images, repaint: _frame),
                    size: Size.infinite,
                  ),
                ),
              ),
            ),
            SafeArea(
              child: wide
                  ? Row(
                      children: [
                        Expanded(child: _hud(true)),
                        if (card != null) SizedBox(width: math.min(390, size.width * 0.44), child: card),
                      ],
                    )
                  : Column(
                      children: [
                        Expanded(child: _hud(false)),
                        if (card != null) SizedBox(height: size.height * 0.54, child: card),
                      ],
                    ),
            ),
            if (_briefing) _briefingPanel(),
            if (_askRetreat) _retreatPanel(),
          ],
        ),
      ),
    );
  }

  Widget _hud(bool wide) {
    final alert = _alert != null && _alert!.$2 > battle.time ? _alert!.$1 : null;
    return Padding(
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final v in _speeds)
                _hudBtn(
                  v == 0 ? null : '×${v.round()}',
                  icon: v == 0 ? Icons.pause : null,
                  tip: v == 0 ? 'Pausa' : 'Velocidad ${v.round()}',
                  on: speed == v,
                  tap: () => setState(() => speed = v),
                ),
              _hudBtn(null, icon: Icons.zoom_out_map, tip: 'Ver todo el mapa', on: false, tap: _overview),
              _hudBtn('Retirada', on: false, tap: () => _modalSpeed(retreat: true, to: 0)),
            ],
          ),
          const SizedBox(height: 8),
          // Informativo: si falta sitio se recorta, nunca tapa los mandos.
          Expanded(
            child: IgnorePointer(
              child: LayoutBuilder(
                builder: (_, box) => Stack(
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (box.maxHeight > 110 || (alert == null && _aiming == null)) Flexible(child: _objectives()),
                        if (alert != null || _aiming != null)
                          Container(
                            margin: const EdgeInsets.only(top: 8),
                            color: _aiming != null ? C.yellow : C.red,
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                            child: Text(
                              _aiming != null ? 'Toca el mapa para enviar la aeronave' : alert!,
                              style: T.strong.copyWith(color: _aiming != null ? C.ink : C.foam, fontSize: 19),
                            ),
                          ),
                      ],
                    ),
                    if (box.maxHeight > 210) Align(alignment: Alignment.bottomLeft, child: _logLines()),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          if (wide || sel.inspected == null) _fleetStrip(),
        ],
      ),
    );
  }

  Widget _logLines() => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final (i, l) in _log.reversed.indexed)
        Text(
          l,
          style: T.label.copyWith(
            color: C.foam.withValues(alpha: i == _log.length - 1 ? 1 : 0.6),
            shadows: const [Shadow(blurRadius: 4), Shadow(blurRadius: 2)],
          ),
        ),
    ],
  );

  Widget _hudBtn(String? label, {IconData? icon, String? tip, required bool on, required VoidCallback tap}) => Semantics(
    label: tip ?? label,
    button: true,
    child: Material(
      color: on ? C.foam : const Color(0xCC111740),
      borderRadius: BorderRadius.circular(3),
      child: InkWell(
        onTap: tap,
        child: Container(
          height: 44,
          constraints: const BoxConstraints(minWidth: 46),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Center(
            widthFactor: 1,
            child: icon != null
                ? Icon(icon, color: on ? C.ink : C.foam, size: 22)
                : Text(label!, style: T.strong.copyWith(color: on ? C.ink : C.foam)),
          ),
        ),
      ),
    ),
  );

  Widget _objectives() => Container(
    color: const Color(0xB3111740),
    padding: const EdgeInsets.fromLTRB(10, 7, 12, 8),
    child: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final o in battle.objectives.where((o) => o.primary))
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(o.done(battle) ? Icons.check_box : Icons.check_box_outline_blank, size: 17, color: o.done(battle) ? C.good : C.foam),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(o.label, style: T.label.copyWith(color: C.foam)),
                ),
              ],
            ),
        ],
      ),
    ),
  );

  Widget _fleetStrip() {
    final own = battle.ships.where((s) => s.side == Side.auria).toList();
    final all = sel.own.length > 1;
    return SizedBox(
      height: 62,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          if (own.where((s) => s.alive).length > 1)
            _chip(
              on: all,
              tap: () => setState(() {
                _select(battle.fleet(Side.auria).toSet());
                sel.inspected = null;
              }),
              child: Center(
                child: Text('Todos', style: T.strong.copyWith(color: all ? C.ink : C.foam)),
              ),
            ),
          for (final s in own)
            _chip(
              on: !all && sel.own.contains(s),
              tap: !s.alive
                  ? null
                  : () => setState(() {
                      if (sel.inspected == s) cam.center = s.pos;
                      _select({s});
                      sel.inspected = s;
                    }),
              child: SizedBox(
                width: 118,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            s.name,
                            overflow: TextOverflow.ellipsis,
                            style: T.strong.copyWith(color: !all && sel.own.contains(s) ? C.ink : C.foam),
                          ),
                        ),
                        if (s.fire > 0.05) const Icon(Icons.local_fire_department, size: 16, color: C.alert),
                        if (s.radarOn) const Icon(Icons.radar, size: 15, color: C.good),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Image.asset(s.cls.topImage, height: 16, width: 118, fit: BoxFit.contain, alignment: Alignment.centerLeft),
                    const SizedBox(height: 4),
                    Bar(s.health, color: healthColor(s.health), height: 4, track: const Color(0x55000000)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _chip({required bool on, required Widget child, VoidCallback? tap}) => Padding(
    padding: const EdgeInsets.only(right: 6),
    child: Opacity(
      opacity: tap == null ? 0.4 : 1,
      child: Material(
        color: on ? C.foam : const Color(0xCC111740),
        borderRadius: BorderRadius.circular(3),
        child: InkWell(
          onTap: tap,
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), child: child),
        ),
      ),
    ),
  );

  void _modalSpeed({bool retreat = false, required double to}) => setState(() {
    _briefing = false;
    _askRetreat = retreat;
    speed = to;
  });

  Widget _modal(List<Widget> children) => Positioned.fill(
    child: ColoredBox(
      color: const Color(0x99080B22),
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: ColoredBox(
                color: C.paper,
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _briefingPanel() {
    final brief = widget.brief;
    Text p(String s) => Text(s, style: T.body.copyWith(color: C.ink));
    return _modal([
      Text(brief.title, style: T.title.copyWith(color: C.ink, fontSize: 34)),
      const SizedBox(height: 10),
      p(brief.orders),
      const SizedBox(height: 14),
      Text('Consejo del Estado Mayor', style: T.strong.copyWith(color: C.red)),
      p(brief.advice),
      if (campaign.victories == 0) ...[
        const SizedBox(height: 14),
        Text('Cómo se manda', style: T.strong.copyWith(color: C.red)),
        p(
          'Toca el agua para mover los barcos elegidos. Toca un barco para abrir su ficha y darle órdenes. Toca un enemigo para atacarlo. Arrastra y pellizca para mirar el mapa. Puedes dar órdenes en pausa.',
        ),
      ],
      const SizedBox(height: 18),
      Btn('A sus puestos', onPaper: true, filled: true, color: C.red, onTap: () => _modalSpeed(to: 1)),
    ]);
  }

  Widget _retreatPanel() => _modal([
    Text('¿Ordenar la retirada?', style: T.h2.copyWith(color: C.ink)),
    const SizedBox(height: 8),
    Text(
      'Salvas los barcos que quedan, con sus daños. Pierdes confianza del mando y volvéis hacia puerto.',
      style: T.body.copyWith(color: C.ink),
    ),
    const SizedBox(height: 16),
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        Btn('Seguir combatiendo', onPaper: true, filled: true, onTap: () => _modalSpeed(to: 1)),
        Btn('Retirarse', onPaper: true, color: C.red, onTap: battle.retreat),
      ],
    ),
  ]);
}
