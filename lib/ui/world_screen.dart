import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../sim/specs.dart';
import '../sim/squad.dart';
import '../sim/units.dart';
import '../sim/v2.dart';
import '../world/bases.dart';
import '../world/quests.dart';
import '../world/story.dart';
import '../world/world.dart';
import 'fx.dart';
import 'hud.dart';
import 'images.dart';
import 'map_view.dart';
import 'sheets.dart';
import 'theme.dart';
import 'world_painter.dart';

class _Frame extends ChangeNotifier {
  void tick() => notifyListeners();
}

/// La única pantalla del juego: el Estrecho, en marcha. Todo ocurre donde ocurre; la cámara solo la mueve quien juega.
class WorldScreen extends StatefulWidget {
  const WorldScreen({super.key, required this.world, required this.images, required this.onSave, this.fresh = false});
  final World world;
  final GameImages images;
  final VoidCallback onSave;

  /// Partida nueva: se cuenta de qué va, con el mundo ya andando.
  final bool fresh;

  @override
  State<WorldScreen> createState() => WorldScreenState();
}

class WorldScreenState extends State<WorldScreen> with SingleTickerProviderStateMixin {
  World get world => widget.world;

  late final cam = MapCamera(world.map.min, world.map.max, maxZoom: 2.6);
  final desk = Desk(), _fx = Fx(), _frame = _Frame();
  final _touch = GlobalKey<MapGesturesState>();
  final Map<String, ui.Image> _cards = {};
  late final Ticker _ticker = createTicker(_onTick);
  Duration _last = Duration.zero;
  double _hudT = 0, _saveT = 0;

  /// Velocidad elegida, y la que lleva el reloj ahora mismo.
  double speed = 1, pace = 1;

  /// En un combate el reloj afloja solo; si aun así se cambia a mano, manda la mano hasta que cambie el peligro.
  int _danger = 0;
  bool _mine = false;
  static const speeds = [1.0, 5.0, 20.0, 60.0];
  static const _calm = [60.0, 20.0, 4.0, 1.5];

  int _line = -1;
  double _lineT = 0;

  late final _painter = WorldPainter(
    world,
    cam,
    desk,
    _fx,
    widget.images,
    _cards,
    dpr: MediaQuery.devicePixelRatioOf(context),
    hud: () => _rim,
    drag: () => _touch.currentState?.drag,
    repaint: Listenable.merge([cam, _frame]),
  );

  @override
  void initState() {
    super.initState();
    desk.hand = world.mine.firstOrNull;
    if (widget.fresh) _line = 0;
    _ticker.start();
    for (final b in baseDefs) {
      GameImages.soft(world.map.regions[b.id]!.card, width: 1200).then((i) => mounted ? _cards[b.id] = i : i.dispose(), onError: (_) {});
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _frame.dispose();
    cam.dispose();
    for (final i in _cards.values) {
      i.dispose();
    }
    super.dispose();
  }

  // --------------------------------------------------------------------- reloj

  /// Lo más deprisa que puede ir el reloj con lo que está pasando.
  double get limit => _mine ? speeds.last : _calm[_danger];

  void _onTick(Duration now) {
    final dt = math.min((now - _last).inMicroseconds / 1e6, 0.1);
    _last = now;
    desk.now += dt;
    cam.tick(dt);
    _touch.currentState?.tick(dt);
    // El mundo no se detiene al encontrarse dos fuerzas: solo afloja el paso para que se vea.
    final want = math.min(speed, limit);
    pace = want == 0 ? 0 : pace + (want - pace) * (1 - math.exp(-dt * (want < pace ? 5 : 1.5)));
    if (pace > 0) {
      run(dt * pace);
      if ((_saveT += dt) > 8) {
        _saveT = 0;
        widget.onSave();
      }
    }
    if (_line >= 0 && (_lineT += dt) > 7) _next();
    _frame.tick();
    if ((_hudT += dt) > 0.2) {
      _hudT = 0;
      final d = world.danger;
      if (d != _danger) {
        if (d == 3 && _danger < 2) HapticFeedback.heavyImpact();
        if (d > _danger || d == 0) _mine = false;
        _danger = d;
      }
      _tidy();
      setState(() {});
    }
  }

  /// Deja pasar [dt] segundos en el mundo, con lo que se ve de ellos.
  void run(double dt) {
    world.advance(dt);
    final v = cam.visible.inflate(3000);
    bool near(V2 p) => cam.zoom > 0.02 && v.contains(Offset(p.x, p.y));
    for (final e in world.drainEvents()) {
      if (near(e.pos)) _fx.onEvent(e);
    }
    _fx.update(world, dt, near);
  }

  void setSpeed(double v) => setState(() {
    speed = v;
    if (v > 0) _mine = v > _calm[_danger];
    if (pace == 0) pace = 1;
  });

  /// Nada en la mano ni en la ficha que ya no exista.
  void _tidy() {
    if (desk.hand == null || !world.squads.contains(desk.hand)) desk.hand = world.mine.firstOrNull;
    final s = desk.shown;
    if ((s is Ship && !s.alive) ||
        (s is Squad && !world.squads.contains(s)) ||
        (s is Site && !s.alive) ||
        (s is Squad && s.side == Side.vorn && world.whereabouts(Side.auria, s) == null) ||
        (s == Panel.radio && world.call == null)) {
      desk.shown = null;
    }
  }

  // ------------------------------------------------------------------- entrada

  bool get _wide => MediaQuery.sizeOf(context).width >= 760;
  double get _sheetH => math.min(MediaQuery.sizeOf(context).height * 0.52, 440);

  /// Lo que tapan los mandos.
  EdgeInsets get _free {
    final safe = MediaQuery.paddingOf(context), open = desk.shown != null;
    return EdgeInsets.fromLTRB(10, safe.top + 64, 70 + (open && _wide ? 380 : 0), safe.bottom + (open && !_wide ? _sheetH : 150));
  }

  /// Por dónde van las flechas del borde: tampoco debajo de los avisos.
  EdgeInsets get _rim => _free + EdgeInsets.only(top: _wide || _recent.isEmpty ? 0 : 130);

  void _layout(Size s) {
    final first = cam.screen == Size.zero;
    cam.resize(s);
    if (first) _show(desk.hand, jump: true);
  }

  /// Lleva la cámara al grupo y lo acompaña hasta que se mueva el mapa con el dedo.
  void _show(Squad? q, {bool jump = false}) {
    if (q == null || !q.alive) return;
    cam.frame([for (final s in q.ships) s.pos], margin: 260, closest: 0.42, hud: _free, jump: jump);
    cam.follow = () {
      if (!q.alive) return null;
      var c = V2.zero;
      for (final s in q.ships) {
        c += world.shipNow(s);
      }
      final h = _free;
      return c * (1 / q.ships.length) - V2(h.left - h.right, h.top - h.bottom) * (0.5 / cam.zoom);
    };
  }

  double _dist(V2 p, Offset o) => (cam.toScreen(p) - o).distance;

  Object? _hit(Offset o) {
    Object? best;
    var bd = 30.0;
    void near(Object u, V2 at, [double r = 0]) {
      final d = _dist(at, o) - r;
      if (d < bd) (best, bd) = (u, d);
    }

    final far = cam.zoom < 0.022;
    for (final q in world.squads) {
      if (q.docked || q.lead == null) continue;
      if (q.side == Side.vorn && (far || !(world.whereabouts(Side.auria, q)?.$2.firm ?? false))) {
        if (world.whereabouts(Side.auria, q) case (final at, _)) near(q, at);
      } else if (far) {
        near(q, q.pos);
      } else {
        for (final s in q.ships) {
          if (world.sees(Side.auria, s)) near(s, world.shipNow(s), shownLength(s, cam.zoom) * 0.3);
        }
      }
    }
    if (best != null) return best;
    if (cam.zoom > 0.05) {
      for (final s in world.sites) {
        if (s.alive && s.kind != SiteKind.port) near(s, s.pos);
      }
      if (best != null) return best;
    }
    for (final b in world.bases.values) {
      near(b, world.map.regions[b.def.id]!.port!, 6);
    }
    return best;
  }

  void _tap(Offset o) {
    for (final (q, there, at, _) in WorldPainter.edgeMarks(world, cam, _rim, desk.hand)) {
      if ((at - o).distance >= 26) continue;
      if (q.side == Side.vorn) return lookAt(there);
      return setState(() => _pick(q, go: true));
    }
    final u = _hit(o);
    setState(() {
      desk.mark = null;
      switch (u) {
        case null:
          // Con una ficha abierta, tocar el mar la cierra; si no, marca adónde ir.
          if (desk.shown != null) {
            desk.shown = null;
          } else if (desk.hand != null) {
            final p = cam.toWorld(o);
            if (!world.map.sea.isLand(p)) desk.mark = p;
          }
        case final Squad q when q.side == Side.auria && !q.merchant:
          desk.hand = q;
          desk.shown = null;
        case final Ship s when s.side == Side.auria && s.warship:
          desk.hand = s.squad;
          desk.shown = s;
        case final Ship s when s.side == Side.vorn:
          desk.shown = s.squad;
        case final Ship s when s.side == Side.auria:
          desk.shown = s.squad;
        default:
          desk.shown = u;
      }
    });
  }

  void _pick(Squad q, {bool go = false}) {
    desk
      ..hand = q
      ..mark = null;
    if (go) _show(q);
  }

  void _drop(Object from, Offset to) {
    final q = from as Squad, u = _hit(to);
    switch (u) {
      case final Base b:
        command(q, b.open ? Duty.dock : Duty.assault, base: b.def.id);
      case final Site s when s.side == Side.vorn:
        command(q, Duty.assault, base: s.base);
      case final Ship s when s.side == Side.vorn:
        command(q, Duty.attack, prey: s.squad);
      case final Squad s when s.side == Side.vorn:
        command(q, Duty.attack, prey: s);
      case final Squad s when s.side == Side.auria && s.merchant:
        command(q, Duty.escort, ward: s);
      case final Ship s when s.side == Side.auria && !s.warship:
        command(q, Duty.escort, ward: s.squad);
      default:
        command(q, Duty.go, goal: cam.toWorld(to));
    }
  }

  Object? _grab(Offset o) => switch (_hit(o)) {
    final Squad q when q.side == Side.auria && !q.merchant => q,
    final Ship s when s.side == Side.auria && s.warship => s.squad,
    _ => null,
  };

  /// Una orden a un grupo. El cómo es cosa suya.
  void command(Squad q, Duty duty, {V2? goal, Squad? prey, Squad? ward, String? base}) {
    world.order(q, duty, goal: goal, prey: prey, ward: ward, base: base);
    HapticFeedback.lightImpact();
    world.flags.add('sabe:mandar');
    setState(() {
      desk
        ..hand = q
        ..mark = null
        ..shown = null
        ..ping = (goal ?? prey?.pos ?? ward?.pos ?? (base == null ? q.pos : world.dock(base)), desk.now);
    });
  }

  void open(Object? o) => setState(
    () => desk
      ..shown = desk.shown == o ? null : o
      ..mark = null,
  );

  /// Hace algo desde una ficha y la vuelve a pintar.
  void act(void Function() f) => setState(f);

  void choose(Squad q) => setState(() {
    if (q == desk.hand) _show(q);
    desk
      ..hand = q
      ..mark = null;
  });

  void unmark() => setState(() => desk.mark = null);

  void stance(Squad q) {
    setState(() => q.stance = Stance.values[(q.stance.index + 1) % Stance.values.length]);
    world.say(Tone.info, '${q.name}: ${q.stance.label.toLowerCase()}. ${q.stance.info}');
  }

  void patrol(Squad q, V2 at) {
    final sea = world.map.sea;
    command(q, Duty.patrol, goal: at);
    q
      ..beat = [
        for (final a in const [0.0, 2.1, 4.2]) sea.nearestSea(at + V2.polar(a, 3500)),
      ]
      ..beatIndex = 0;
  }

  void join(Squad from, Squad into) => setState(() {
    world.join(from, into);
    desk.hand = into;
  });

  void assign(Quest q, Squad s) {
    world.board.assign(q, s);
    world.flags.add('sabe:mandar');
    setState(() {
      desk
        ..shown = null
        ..ping = (q.at ?? q.squad!.pos, desk.now);
    });
  }

  void answer(Choice c) => setState(() {
    world.answer(c);
    desk.shown = null;
  });

  void lookAt(V2 p, {double? zoom}) => cam.glide(p, zoom: zoom ?? math.max(cam.zoom, 0.02));

  // -------------------------------------------------------------------- dibujo

  void _next() => setState(() {
    _lineT = 0;
    _line = _line + 1 < intro.length ? _line + 1 : -1;
  });

  /// Avisos que aún no ha dado tiempo a leer: diez segundos de pantalla cada uno, corra lo que corra el reloj.
  final _seen = Expando<double>();
  List<Note> get _recent {
    final last = world.notes.length > 3 ? world.notes.sublist(world.notes.length - 3) : world.notes;
    return [
      for (final n in last)
        if (desk.now - (_seen[n] ??= desk.now) < 10) n,
    ];
  }

  /// Una pista, solo mientras haga falta.
  String? get _hint {
    if (_line >= 0 || desk.shown != null || desk.mark != null || _danger > 0) return null;
    if (!world.flags.contains('sabe:mandar')) return 'Abre Encargos, o toca el mar y manda al grupo.';
    if (!world.flags.contains('sabe:reloj')) return speed >= 20 ? null : 'El viaje es largo: sube el reloj.';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.paddingOf(context), hand = desk.hand, shown = desk.shown;
    if (speed >= 20) world.flags.add('sabe:reloj');
    final capped = pace < speed - 0.5 && speed > limit;
    return Scaffold(
      backgroundColor: C.navy,
      body: LayoutBuilder(
        builder: (_, box) {
          _layout(box.biggest);
          final sheet = shown == null
              ? null
              : Sheet(key: ValueKey(shown is Enum ? shown : identityHashCode(shown)), screen: this, what: shown, onClose: () => open(null));
          return Stack(
            children: [
              Positioned.fill(
                child: MapGestures(
                  key: _touch,
                  cam: cam,
                  onTap: _tap,
                  grab: _grab,
                  onDrop: _drop,
                  child: RepaintBoundary(
                    child: CustomPaint(painter: _painter, size: Size.infinite),
                  ),
                ),
              ),
              Positioned(
                left: 8,
                right: 8,
                top: safe.top + 6,
                child: Align(
                  alignment: Alignment.topLeft,
                  child: _TopBar(world, onTap: () => open(Panel.career)),
                ),
              ),
              if (_line < 0)
                Positioned(
                  left: 10,
                  top: safe.top + 66,
                  width: math.min(box.maxWidth - 84, 420),
                  child: Feed(_recent, onTap: (n) => n.at == null ? open(Panel.career) : lookAt(n.at!)),
                ),
              Positioned(
                right: 8,
                top: safe.top + 66,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    ClockPad(speed: speed, speeds: speeds, onChanged: setSpeed),
                    if (capped) ...[
                      const SizedBox(height: 4),
                      Text(
                        '×${pace.toStringAsFixed(pace < 2 ? 1 : 0).replaceAll('.', ',')}\ncombate',
                        textAlign: TextAlign.right,
                        style: T.label.copyWith(color: C.yellow, fontSize: 13, shadows: halo),
                      ),
                    ],
                    const SizedBox(height: 8),
                    HudButton('Encargos', icon: Icons.assignment_outlined, on: shown == Panel.quests, onTap: () => open(Panel.quests)),
                    if (world.call != null) ...[const SizedBox(height: 8), RadioButton(onTap: () => open(Panel.radio))],
                  ],
                ),
              ),
              if (_line >= 0)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: safe.bottom + 20,
                  child: _Prologue(intro[_line], onNext: _next, onSkip: () => setState(() => _line = -1)),
                )
              else if (sheet == null || _wide)
                Positioned(
                  left: 8,
                  right: sheet == null ? 8 : 392,
                  bottom: safe.bottom + 8,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_hint case final h?)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8, left: 2),
                          child: DecoratedBox(
                            decoration: BoxDecoration(color: const Color(0xA80B1030), borderRadius: BorderRadius.circular(3)),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                              child: Text(
                                h,
                                style: T.body.copyWith(color: C.foam, shadows: halo),
                              ),
                            ),
                          ),
                        ),
                      SquadStrip(screen: this),
                      if (hand != null) ...[const SizedBox(height: 6), CommandBar(screen: this, squad: hand)],
                    ],
                  ),
                ),
              if (sheet != null)
                _wide
                    ? Positioned(right: 0, top: safe.top + 60, bottom: 0, width: 380, child: sheet)
                    : Positioned(left: 0, right: 0, bottom: 0, height: _sheetH + safe.bottom, child: sheet),
              Positioned(
                right: 6,
                bottom: 2,
                child: IgnorePointer(
                  child: sheet != null && !_wide
                      ? const SizedBox()
                      : Text('© OpenStreetMap, Overture Maps', style: T.small.copyWith(color: C.foam.withValues(alpha: 0.5), fontSize: 9)),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

const halo = [Shadow(color: Color(0xE6080B22), blurRadius: 8), Shadow(color: Color(0xE6080B22), blurRadius: 3)];

/// Hora, víveres de Dubái, suministros y confianza, de un vistazo.
class _TopBar extends StatelessWidget {
  const _TopBar(this.world, {required this.onTap});
  final World world;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    Widget fact(String label, String value, {bool bad = false}) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, maxLines: 1, style: T.label.copyWith(color: C.mute, fontSize: 12)),
        Text(value, maxLines: 1, style: T.strong.copyWith(color: bad ? C.alert : C.foam, fontSize: 16)),
      ],
    );
    return Semantics(
      button: true,
      label: 'Mando',
      child: Material(
        color: hudBack,
        borderRadius: BorderRadius.circular(3),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                children: [
                  fact(world.title, world.clock),
                  const SizedBox(width: 18),
                  fact('Suministros', '${world.supplies.round()}', bad: world.supplies < 10),
                  const SizedBox(width: 18),
                  fact(
                    'Víveres en Dubái',
                    world.reserves < 0.05 ? 'agotados' : '${world.reserves.toStringAsFixed(1).replaceAll('.', ',')} días',
                    bad: world.reserves < 1,
                  ),
                  const SizedBox(width: 18),
                  fact('Ministerio', '${world.mando.round()}', bad: world.mando < 20),
                  const SizedBox(width: 18),
                  fact('Pueblo', '${world.pueblo.round()}', bad: world.pueblo < 20),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Prologue extends StatelessWidget {
  const _Prologue(this.text, {required this.onNext, required this.onSkip});
  final String text;
  final VoidCallback onNext, onSkip;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 350),
              child: Text(
                text,
                key: ValueKey(text),
                style: T.body.copyWith(color: C.foam, fontSize: 19, height: 1.4, shadows: halo),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Btn('Seguir', filled: true, onTap: onNext),
                const SizedBox(width: 10),
                Btn('Tomar el mando', onTap: onSkip),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
