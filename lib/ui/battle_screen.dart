import 'dart:math' as math;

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
import 'coach.dart';
import 'fx.dart';
import 'hud.dart';
import 'images.dart';
import 'map_view.dart';
import 'quick_card.dart';
import 'theme.dart';
import 'title_card.dart';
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

  late final cam = MapCamera(V2.zero, battle.size, maxZoom: 4);
  final sel = BattleSelection();
  final fx = Fx();
  final _frame = _Frame();
  late final Ticker _ticker = createTicker(_onTick);
  Duration _last = Duration.zero;
  double _hudT = 0, _endT = 0;
  double speed = 1;
  bool _ended = false, _askRetreat = false, _open = false;
  final _touch = GlobalKey<MapGesturesState>(), _field = GlobalKey(), _fire = GlobalKey();
  Coach? _coach;
  late bool _wasEngaged = battle.engaged;
  (Ship, FlightTask)? _aiming;
  (String, double)? _alert;
  final List<String> _log = [];

  static const _speeds = [1.0, 2.0, 4.0];

  @override
  void initState() {
    super.initState();
    sel.own.addAll(battle.fleet(Side.auria));
    if (campaign.victories == 0 && !campaign.flags.contains(taught)) _coach = _lessons();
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
    sel.now += dt;
    cam.tick(dt);
    _touch.currentState?.tick(dt);
    final g = dt * speed;
    if (g > 0) {
      battle.advance(g);
      if (battle.engaged && !_wasEngaged) {
        _wasEngaged = true;
        HapticFeedback.heavyImpact();
      }
      for (final e in battle.drainEvents()) {
        fx.onEvent(e);
        if (e.kind == EventKind.log) {
          _note(e.text);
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
      _teach();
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
  void closeCard() => setState(() {
    // De la ficha completa se vuelve a la rápida; de la rápida, al mapa.
    _narrow && _open ? _open = false : sel.inspected = null;
  });

  @override
  void openCard() => setState(() => _open = true);

  @override
  void aim(Ship from, FlightTask task) => setState(() {
    _aiming = (from, task);
    if (_narrow) sel.inspected = null;
  });

  @override
  void engage(Unit t) => setState(() {
    if (sel.own.isEmpty) _select(battle.fleet(Side.auria).toSet());
    final on = battle.fleet(Side.auria).where((s) => s.prey == t).toList();
    if (on.isNotEmpty) return on.forEach(battle.stop);
    battle.orderAttack(sel.own, t);
    _note('${_who(sel.own)}: a por ${t is Ship ? 'el blanco' : t.name}');
    HapticFeedback.mediumImpact();
  });

  String _who(Iterable<Ship> g) => g.length == 1 ? g.first.name : 'Grupo';

  void _note(String text) {
    _log.insert(0, text);
    if (_log.length > 3) _log.removeLast();
  }

  bool get _narrow => MediaQuery.sizeOf(context).width < 760;

  void _inspect(Unit u) {
    sel.inspected = u;
    _open = false;
    // Con la ficha abierta queda menos mapa: que lo elegido siga a la vista.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final at = _seenAt(u);
      if (at != null && !_hud.deflateRect(Offset.zero & cam.screen).contains(cam.toScreen(at))) cam.glide(at);
    });
  }

  // ------------------------------------------------------------------- tutorial

  /// Marca de que ya se sabe combatir.
  static const taught = 'tutorial';

  Coach _lessons() {
    final own = battle.fleet(Side.auria), escort = own.firstWhere((s) => s.cls.asm > 0);
    Unit? foe() {
      final seen = battle.tracks[Side.auria]!.keys.where((u) => u.alive).toList()
        ..sort((a, b) => a.pos.dist(escort.pos).compareTo(b.pos.dist(escort.pos)));
      return seen.firstOrNull;
    }

    Rect? spot(V2? p) => p == null ? null : Rect.fromCircle(center: cam.toScreen(p), radius: 24);
    final fired = escort.asm + own.fold(0, (a, s) => a + s.asm);
    return Coach([
      CoachStep(
        'Arrastra desde un barco para fijar su rumbo. La línea es la derrota real, con sus viradas.',
        done: () => sel.ping != null,
        drag: () {
          final a = cam.toScreen(escort.pos), to = cam.screen.center(Offset.zero) - a;
          return (a, a + (to.distance < 60 ? const Offset(0, -110) : to * (120 / to.distance)));
        },
      ),
      CoachStep(
        'Sin contactos. Toca un barco y enciende su radar: verás más lejos, pero os oirán.',
        done: () => foe() != null,
        target: () => own.any((s) => s.radarOn) ? null : spot(escort.pos),
        clock: true,
      ),
      CoachStep(
        'Contacto. Tócalo, o toca su flecha en el borde de la pantalla.',
        done: () => sel.inspected?.side == Side.vorn,
        target: () {
          final u = foe();
          if (u == null) return null;
          // Fuera de la pantalla, lo que se toca es su flecha del borde.
          for (final (m, at, _) in edgeMarks(battle, cam, _hud)) {
            if (m == u) return Rect.fromCircle(center: at, radius: 20);
          }
          return spot(_seenAt(u));
        },
      ),
      CoachStep(
        'Pulsa Atacar: los barcos se ponen a tiro y disparan a la vez para saturar su defensa.',
        done: () => escort.asm + own.fold(0, (a, s) => a + s.asm) < fired || battle.flights.any((f) => f.task == FlightTask.strike),
        target: () => rectOf(_fire, _field),
        clock: true,
      ),
      CoachStep(
        'Con fuego libre, la escolta responde sola una vez empezado el combate. Puedes pausar y dar órdenes en cualquier momento.',
        clock: true,
      ),
    ]);
  }

  void _teach() {
    final c = _coach;
    if (c == null || !c.check()) return;
    _lesson();
  }

  /// Ajusta el reloj al paso en curso, o termina el tutorial.
  void _lesson() {
    final step = _coach?.step;
    if (step == null) {
      _coach = null;
      campaign.flags.add(taught);
    }
    speed = step?.clock ?? true ? 1 : 0;
  }

  // --------------------------------------------------------------------- entrada

  /// Dónde cree la flota que está [u]; nulo si no se sabe.
  V2? _seenAt(Unit u) {
    if (u is! Ship || u.side == Side.auria) return u.pos;
    final t = battle.trackOf(Side.auria, u);
    return t == null ? null : (t.firm ? u.pos : t.pos);
  }

  /// Lo que hay bajo el dedo. El margen es el de una yema, no el de un ratón.
  Unit? _hitTest(Offset p, [bool Function(Unit)? only]) {
    Unit? best;
    var bd = double.infinity;
    for (final u in <Unit>[...battle.ships, ...battle.sites]) {
      if (!u.alive || !(only?.call(u) ?? true)) continue;
      final at = _seenAt(u);
      if (at == null) continue;
      final r = u is Ship ? math.max(32.0, shownLength(u, cam.zoom) * 0.46) : math.max(30.0, (u as Site).radius * cam.zoom);
      final d = (cam.toScreen(at) - p).distance;
      if (d < r && d < bd) (best, bd) = (u, d);
    }
    return best;
  }

  Unit? _foeAt(Offset p) => _hitTest(p, (u) => u.side == Side.vorn);

  Object? _grab(Offset p) => _askRetreat || _aiming != null ? null : _hitTest(p, (u) => u.side == Side.auria && u is Ship);

  void _tap(Offset p) {
    if (_askRetreat) return;
    setState(() {
      if (_aiming case final a?) {
        final at = cam.toWorld(p);
        battle.launch(a.$1, a.$2, at);
        sel.ping = (at, sel.now);
        _aiming = null;
        return;
      }
      for (final (u, at, _) in edgeMarks(battle, cam, _hud)) {
        if ((at - p).distance < 30) return cam.glide(_seenAt(u) ?? u.pos);
      }
      final u = _hitTest(p);
      if (u != null) {
        _inspect(u);
        if (u is Ship && u.side == Side.auria) _select({u});
      } else if (sel.own.isNotEmpty) {
        _order(cam.toWorld(p));
      }
    });
  }

  /// Fin de un arrastre desde un barco: ir hasta allí, o a por ese enemigo.
  void _drop(Object from, Offset p) => setState(() {
    final s = from as Ship;
    if (!s.alive) return;
    if (!sel.own.contains(s)) _select({s});
    final foe = _foeAt(p);
    if (foe != null) {
      _inspect(foe);
      if (foe is! Site || foe.kind != SiteKind.port) {
        battle.orderAttack(sel.own, foe);
        _note('${_who(sel.own)}: a por ${foe is Ship ? 'el blanco' : foe.name}');
        HapticFeedback.mediumImpact();
      }
    } else {
      _order(cam.toWorld(p) + _middle(sel.own) - s.pos);
    }
  });

  void _select(Set<Ship> s) => sel.own
    ..clear()
    ..addAll(s);

  V2 _middle(Iterable<Ship> g) => g.fold(V2.zero, (a, s) => a + s.pos) * (1 / math.max(1, g.length));

  /// Varios barcos conservan su formación.
  void _order(V2 to) {
    battle.orderGroup(sel.own, to);
    sel.ping = (to, sel.now);
    _note('${_who(sel.own)}: rumbo ${bearing((to - _middle(sel.own)).angle)}, ${km(to.dist(_middle(sel.own)))}');
    HapticFeedback.lightImpact();
  }

  /// Franjas del mapa que tapan los mandos.
  EdgeInsets get _hud => MediaQuery.paddingOf(context) + const EdgeInsets.fromLTRB(0, 62, 58, 78);

  /// Alterna entre la flota de cerca y todo lo que se sabe del enemigo.
  void _overview({bool first = false}) {
    final own = [for (final s in battle.fleet(Side.auria)) s.pos];
    final foes = [
      for (final u in battle.tracks[Side.auria]!.keys)
        if (u.alive) ?_seenAt(u),
    ];
    final all = first || cam.zoom > 0.3;
    cam.frame(
      all
          ? [
              ...own,
              ...foes,
              for (final s in battle.sites)
                if (s.alive && !first) s.pos,
            ]
          : own,
      margin: all ? 700 : 260,
      closest: 0.6,
    );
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
    final size = MediaQuery.sizeOf(context), u = sel.inspected;
    final card = u == null ? null : UnitCard(u, this, key: ValueKey(u));
    return Scaffold(
      backgroundColor: C.seaDark,
      body: Focus(
        autofocus: true,
        onKeyEvent: _key,
        child: Stack(
          children: [
            // La ficha no tapa el mapa: le quita sitio, y así todo sigue al alcance.
            if (_narrow)
              Column(
                children: [
                  Expanded(child: _map()),
                  if (u != null && !_open) QuickCard(u, this, key: ValueKey(('rápida', u)), fireKey: _fire),
                  if (u != null && _open)
                    SizedBox(
                      height: size.height * 0.66,
                      child: ColoredBox(
                        color: C.navyDeep,
                        child: SafeArea(top: false, child: card!),
                      ),
                    ),
                ],
              )
            else
              Row(
                children: [
                  Expanded(child: _map()),
                  if (card != null)
                    SafeArea(
                      left: false,
                      child: SizedBox(width: math.min(390, size.width * 0.44), child: card),
                    ),
                ],
              ),
            if (_askRetreat) _retreatPanel(),
          ],
        ),
      ),
    );
  }

  Widget _map() => LayoutBuilder(
    builder: (context, box) {
      final first = cam.screen == Size.zero;
      cam.resize(box.biggest);
      if (first) {
        // Entra pegada a la flota, donde se quedó el mapa, y se abre hasta ver la zona.
        cam.look(_middle(battle.fleet(Side.auria)), zoom: 0.8);
        _overview(first: true);
      }
      return Stack(
        key: _field,
        fit: StackFit.expand,
        children: [
          MapGestures(
            key: _touch,
            cam: cam,
            onTap: _tap,
            grab: _grab,
            onDrop: _drop,
            child: CustomPaint(
              size: Size.infinite,
              painter: BattlePainter(
                battle,
                cam,
                sel,
                fx,
                widget.images,
                dpr: MediaQuery.devicePixelRatioOf(context),
                hud: _hud,
                drag: () => _touch.currentState?.drag,
                aimed: _foeAt,
                repaint: _frame,
              ),
            ),
          ),
          if (_coach != null)
            IgnorePointer(
              child: CustomPaint(painter: CoachPainter(_coach!, () => sel.now, repaint: _frame)),
            ),
          Align(
            alignment: const Alignment(0, -0.6),
            child: TitleCard(widget.brief.title, text: _coach == null ? widget.brief.orders : null),
          ),
          SafeArea(bottom: !_narrow || sel.inspected == null, child: _controls()),
        ],
      );
    },
  );

  Widget _controls() {
    final alert = _alert != null && _alert!.$2 > battle.time ? _alert!.$1 : null;
    final coach = _coach == null
        ? null
        : CoachBanner(
            _coach!..avoid(cam.screen.height),
            onNext: () => setState(() {
              _coach!.next();
              _lesson();
            }),
            onSkip: () => setState(() {
              _coach!.skip();
              _lesson();
            }),
          );
    final low = _coach?.low ?? false, slim = _narrow && _open && sel.inspected != null; // con la ficha entera solo queda sitio para mirar
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!slim)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: IgnorePointer(
                    child: Align(alignment: Alignment.topLeft, child: _objectives()),
                  ),
                ),
                const SizedBox(width: 8),
                // Mientras nadie os haya visto se puede pasar de largo, sin coste.
                battle.engaged
                    ? HudButton('Retirada', text: 'Retirada', size: 40, onTap: () => _modalSpeed(retreat: true, to: 0))
                    : HudButton('Pasar de largo', text: 'Pasar de largo', size: 40, onTap: battle.retreat),
              ],
            ),
          const SizedBox(height: 8),
          if (_aiming != null)
            Align(
              alignment: Alignment.topLeft,
              child: Notice('Toca dónde enviar la aeronave', color: C.gold, onCancel: () => setState(() => _aiming = null)),
            )
          else if (coach != null && !low)
            Align(alignment: Alignment.topLeft, child: coach)
          else if (alert != null)
            IgnorePointer(
              child: Align(alignment: Alignment.topLeft, child: Notice(alert)),
            ),
          if (!slim)
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: coach != null && low && _aiming == null
                        ? Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: Align(alignment: Alignment.bottomLeft, heightFactor: 1, child: coach),
                          )
                        : IgnorePointer(child: LayoutBuilder(builder: (_, box) => box.maxHeight > 130 ? _logLines() : const SizedBox())),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.bottomRight,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        HudButton(
                          battle.weaponsFree ? 'Fuego libre' : 'Alto el fuego',
                          text: battle.weaponsFree ? 'Fuego libre' : 'Alto el fuego',
                          on: !battle.weaponsFree,
                          size: 40,
                          onTap: () => setState(() => battle.setWeaponsFree(!battle.weaponsFree)),
                        ),
                        const SizedBox(height: 8),
                        HudButton('Ver todo', icon: Icons.zoom_out_map, onTap: _overview),
                        const SizedBox(height: 8),
                        ClockPad(speed: speed, speeds: _speeds, onChanged: (v) => setState(() => speed = v)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          if (!slim) _fleetStrip(),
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

  Widget _objectives() => Container(
    decoration: BoxDecoration(color: hudBack, borderRadius: BorderRadius.circular(3)),
    padding: const EdgeInsets.fromLTRB(10, 7, 12, 8),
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
  );

  /// Los tres barcos, siempre a la vista. Tocar dos veces lleva la cámara al barco.
  Widget _fleetStrip() {
    final own = battle.ships.where((s) => s.side == Side.auria).toList();
    final all = sel.own.length > 1;
    return Align(
      alignment: Alignment.bottomLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SizedBox(
          height: 62,
          child: Row(
            children: [
              if (own.where((s) => s.alive).length > 1)
                SizedBox(
                  width: 62,
                  child: _chip(
                    on: all,
                    tap: () => setState(() {
                      _select(battle.fleet(Side.auria).toSet());
                      sel.inspected = null;
                    }),
                    child: Center(
                      child: Text('Todos', style: T.strong.copyWith(color: all ? C.navyDeep : C.foam)),
                    ),
                  ),
                ),
              for (final s in own) ...[
                const SizedBox(width: 6),
                Expanded(
                  child: _chip(
                    on: !all && sel.own.contains(s),
                    tap: !s.alive
                        ? null
                        : () => setState(() {
                            if (sel.inspected == s) {
                              // La cámara lo acompaña hasta que se mueva el mapa.
                              cam.glide(s.pos, zoom: math.max(cam.zoom, 0.9));
                              cam.follow = () => s.alive ? battle.shipNow(s) : null;
                            }
                            _select({s});
                            _inspect(s);
                          }),
                    child: _shipChip(s, !all && sel.own.contains(s)),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _shipChip(Ship s, bool on) => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              s.name,
              overflow: TextOverflow.ellipsis,
              style: T.strong.copyWith(color: on ? C.navyDeep : C.foam),
            ),
          ),
          if (s.alive && s.fire > 0.05) const Icon(Icons.local_fire_department, size: 16, color: C.alert),
          if (s.radarOn) Icon(Icons.radar, size: 15, color: on ? C.navyDeep : C.ally),
        ],
      ),
      const SizedBox(height: 3),
      _plan(s),
      const SizedBox(height: 4),
      Bar(s.health, color: healthColor(s.health), height: 4, track: const Color(0x55000000)),
    ],
  );

  Widget _plan(Ship s) => SizedBox(
    height: 16,
    child: RawImage(image: widget.images.sprite(s.cls.topImage).hull, fit: BoxFit.contain, alignment: Alignment.centerLeft),
  );

  Widget _chip({required bool on, required Widget child, VoidCallback? tap}) => Opacity(
    opacity: tap == null ? 0.4 : 1,
    child: Material(
      color: on ? C.foam : hudBack,
      borderRadius: BorderRadius.circular(3),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: tap,
        child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), child: child),
      ),
    ),
  );

  void _modalSpeed({bool retreat = false, required double to}) => setState(() {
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
