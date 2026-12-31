import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../sim/combat.dart';
import '../sim/specs.dart';
import '../sim/squad.dart';
import '../sim/units.dart';
import '../sim/v2.dart';
import '../world/bases.dart';
import '../world/quests.dart';
import '../world/guide.dart';
import '../world/story.dart';
import '../world/world.dart';
import 'cards.dart';
import 'fanfare.dart';
import 'fx.dart';
import 'hud.dart';
import 'icons.dart';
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
  const WorldScreen({super.key, required this.world, required this.images, required this.onSave});
  final World world;
  final GameImages images;
  final VoidCallback onSave;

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

  /// Un barco que se va al fondo a la vista merece un instante a cámara lenta.
  double _slow = 0;
  Feat? _feat;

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
    under: _under,
    repaint: Listenable.merge([cam, _frame]),
  );

  @override
  void initState() {
    super.initState();
    desk.hand = world.mine.firstOrNull;
    desk.lesson = Guide.now(world, desk.hand);
    world.feats.clear();
    _ticker.start();
    for (final b in baseDefs) {
      GameImages.soft(world.map.regions[b.id]!.card, width: 1200).then((i) => mounted ? _cards[b.id] = i : i.dispose(), onError: (_) {});
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    warm(context);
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
  double get limit {
    if (_slow > 0) return 0.3;
    if (_feat != null && Fanfare.big(_feat!)) return 0;
    if (_touch.currentState?.drag != null) return 0.25;
    if (desk.shown == Panel.radio) return 1;
    return _mine ? speeds.last : _calm[_danger];
  }

  void _onTick(Duration now) {
    final dt = math.min((now - _last).inMicroseconds / 1e6, 0.1);
    _last = now;
    desk.now += dt;
    cam.tick(dt);
    _touch.currentState?.tick(dt);
    _slow = math.max(0, _slow - dt);
    _fx.tick(dt, [...world.ships, ...world.sites]);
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
      if (!near(e.pos)) continue;
      _fx.onEvent(e);
      if (e.kind == EventKind.sunk && pace < 3 && e.size > 0.5) _slow = 0.35;
    }
    _fx.update(world, dt, near);
  }

  void setSpeed(double v) => setState(() {
    speed = v;
    if (v > 1) world.flags.add('sabe:reloj');
    if (v > 0) _mine = v > _calm[_danger];
    if (pace == 0) pace = 1;
  });

  /// Nada en la mano ni en la ficha que ya no exista.
  void _tidy() {
    if (desk.hand == null || !world.squads.contains(desk.hand)) desk.hand = world.mine.firstOrNull;
    desk.lesson = Guide.now(world, desk.hand);
    // Un ascenso espera a que acabe el tiroteo; lo demás se cuenta según llega.
    if (_feat == null && desk.shown == null) {
      final i = world.feats.indexWhere((f) => !Fanfare.big(f) || _danger == 0);
      if (i >= 0) _feat = world.feats.removeAt(i);
    }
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
  double get _sheetH => MediaQuery.sizeOf(context).height * 0.64;

  /// Lo que tapan los mandos.
  EdgeInsets get _free {
    final safe = MediaQuery.paddingOf(context), open = desk.shown != null, h = MediaQuery.sizeOf(context).height;
    return EdgeInsets.fromLTRB(
      10,
      safe.top + 62,
      86 + (open && _wide ? 392 : 0),
      safe.bottom + (open && !_wide ? h * 0.44 : (_wide ? 130 : 160)),
    );
  }

  /// Por dónde van las flechas del borde: tampoco debajo de los avisos.
  EdgeInsets get _rim => _free + EdgeInsets.only(top: _wide ? 0 : 70);

  void _layout(Size s) {
    final first = cam.screen == Size.zero;
    cam.resize(s);
    if (!first) return;
    final aim = desk.lesson?.at, q = desk.hand;
    aim == null || q == null
        ? _show(q, jump: true)
        : cam.frame(
            [aim, for (final s in q.ships) s.pos],
            margin: _wide ? 60 : 160,
            closest: 0.5,
            hud: _free + (_wide ? EdgeInsets.zero : const EdgeInsets.only(top: 80, bottom: 50)),
            jump: true,
          );
  }

  /// Lleva la cámara al grupo y lo acompaña hasta que se mueva el mapa con el dedo.
  void _show(Squad? q, {bool jump = false}) {
    if (q == null || !q.alive) return;
    cam.frame([for (final s in q.ships) s.pos], margin: 240, closest: 0.5, hud: _free, jump: jump);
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

  /// Tocar elige; tocar el mar manda allí al grupo.
  void _tap(Offset o) {
    for (final (q, there, at, _) in WorldPainter.edgeMarks(world, cam, _rim, desk.hand)) {
      if ((at - o).distance >= 26) continue;
      if (q == null || q.side == Side.vorn) return lookAt(there);
      return setState(() => _pick(q, go: true));
    }
    final u = _hit(o);
    if (u == null) {
      final p = cam.toWorld(o);
      if (desk.shown != null) return setState(() => desk.shown = null);
      if (desk.hand case final q? when !world.map.sea.isLand(p)) command(q, Duty.go, goal: p);
      return;
    }
    setState(() {
      switch (u) {
        case final Squad q when q.side == Side.auria && !q.merchant:
          desk
            ..hand = q
            ..shown = null;
        case final Ship s when s.friend:
          desk.shown = desk.hand == s.squad ? s : null;
          desk.hand = s.squad;
        case final Ship s when s.side != Side.civil:
          desk.shown = s.squad;
        default:
          desk.shown = u;
      }
    });
  }

  /// Dejar el dedo en el mar: quedarse rondando allí.
  void _hold(Offset o) {
    final p = cam.toWorld(o);
    if (desk.hand case final q? when desk.shown == null && !world.map.sea.isLand(p)) patrol(q, p);
  }

  // Una orden que empieza en la tarjeta del grupo y acaba en el mapa.
  void carry(Squad q, Offset at) {
    setState(() => desk.shown = null);
    _touch.currentState?.carry(q, at);
  }

  void carryTo(Offset at) => _touch.currentState?.drag?.to = at;

  void release({bool cancel = false}) {
    // Soltarla otra vez en su sitio es pensárselo mejor.
    final d = _touch.currentState?.drag;
    _touch.currentState?.release(cancel: cancel || (d != null && !d.free && d.to.dx > cam.screen.width - 84));
  }

  void _pick(Squad q, {bool go = false}) {
    desk.hand = q;
    if (go) _show(q);
  }

  /// La orden que hay bajo el dedo, y a qué se refiere.
  (Duty, Object?) _meant(Offset o) => switch (_hit(o)) {
    final Base b => (b.open ? Duty.dock : Duty.assault, b),
    final Site s when s.side == Side.vorn => (Duty.assault, world.bases[s.base]),
    final Ship s when s.side == Side.vorn => (Duty.attack, s.squad),
    final Squad q when q.side == Side.vorn => (Duty.attack, q),
    final Ship s when s.side == Side.auria && !s.warship => (Duty.escort, s.squad),
    final Squad q when q.side == Side.auria && q.merchant => (Duty.escort, q),
    _ => (Duty.go, null),
  };

  (String, IconData, Color, Offset?) _under(Offset o) {
    final (duty, on) = _meant(o);
    final at = switch (on) {
      final Base b => world.map.regions[b.def.id]!.port!,
      final Squad q => q.side == Side.vorn ? world.whereabouts(Side.auria, q)?.$1 : q.pos,
      _ => null,
    };
    final (verb, icon, ink) = switch (duty) {
      Duty.attack => ('Atacar', I.swords, C.foe),
      Duty.assault => ('Asaltar', I.flag, C.foe),
      Duty.escort => ('Escoltar', I.guard, C.good),
      Duty.dock => ('Amarrar', I.anchor, C.gold),
      _ => ('Navegar', I.pin, C.own),
    };
    return (verb, icon, ink, at == null ? null : cam.toScreen(at));
  }

  void _drop(Object from, Offset to) {
    final q = from as Squad;
    final (duty, on) = _meant(to);
    switch (on) {
      case final Base b:
        command(q, duty, base: b.def.id);
      case final Squad s:
        duty == Duty.attack ? command(q, duty, prey: s) : command(q, duty, ward: s);
      default:
        command(q, duty, goal: cam.toWorld(to));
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
    setState(() {
      desk
        ..hand = q
        ..shown = null
        ..ping = (goal ?? prey?.pos ?? ward?.pos ?? (base == null ? q.pos : world.dock(base)), desk.now);
    });
  }

  void open(Object? o) => setState(() => desk.shown = desk.shown == o ? null : o);

  /// Hace algo desde una ficha y la vuelve a pintar.
  void act(void Function() f) => setState(f);

  void choose(Squad q) => setState(() {
    if (q == desk.hand) _show(q);
    desk.hand = q;
  });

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
    setState(() {
      desk
        ..shown = null
        ..ping = (world.board.place(q), desk.now);
    });
  }

  void answer(Choice c) => setState(() {
    world.answer(c);
    desk.shown = null;
  });

  void learn(Officer o, Perk p) => setState(() {
    o.perks.add(p);
    HapticFeedback.mediumImpact();
    if (o.pending == 0) desk.shown = null;
  });

  /// Lleva la cámara a [p]; [close] quita la ficha para verlo.
  void lookAt(V2 p, {double? zoom, bool close = false}) {
    if (close) setState(() => desk.shown = null);
    cam.glide(p, zoom: zoom ?? math.max(cam.zoom, 0.05));
  }

  /// ¿Se ve la carta en vez de los barcos?
  bool get afar => cam.zoom < 0.03;

  /// De la carta entera al grupo, y vuelta.
  void chart() => setState(() {
    desk.shown = null;
    if (desk.hand case final q?) afar ? _show(q) : cam.glide(q.pos, zoom: math.max(cam.minZoom * 1.3, 0.012));
  });

  // -------------------------------------------------------------------- dibujo

  /// El último aviso: ocho segundos de pantalla, corra lo que corra el reloj.
  final _seen = Expando<double>();
  Note? get _toast {
    final last = world.notes.length > 3 ? world.notes.sublist(world.notes.length - 3) : world.notes;
    for (final n in last) {
      _seen[n] ??= desk.now;
    }
    return last.where((n) => desk.now - _seen[n]! < 8).lastOrNull;
  }

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.paddingOf(context), shown = desk.shown, wide = _wide;
    final capped = pace < speed - 0.5 && speed > limit ? pace : null;
    return Scaffold(
      backgroundColor: C.navy,
      body: LayoutBuilder(
        builder: (_, box) {
          _layout(box.biggest);
          final sheet = shown == null
              ? null
              : Sheet(
                  key: ValueKey(shown is Enum ? shown : identityHashCode(shown)),
                  screen: this,
                  what: shown,
                  side: wide,
                  onClose: () => open(null),
                );
          final clock = ClockPad(speed: speed, speeds: speeds, onChanged: setSpeed, capped: capped);
          final hint = desk.lesson != null && sheet == null ? Hint(desk.lesson!.text, desk.now) : null;
          final column = math.min(box.maxWidth - 98 - (wide && sheet != null ? 392 : 0), 390.0);
          return Stack(
            children: [
              Positioned.fill(
                child: MapGestures(
                  key: _touch,
                  cam: cam,
                  onTap: _tap,
                  onHold: _hold,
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
                top: safe.top + 7,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.topLeft,
                  child: TopStrip(world, onTap: () => open(Panel.career)),
                ),
              ),
              Positioned(
                left: 8,
                top: safe.top + 61,
                width: column,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 7,
                  children: [
                    if (world.board.current case final q? when !world.flags.contains('guía') || q.id == world.board.tracked)
                      Tracker(this, q),
                    Incoming(this),
                    if (_toast case final n? when _feat == null)
                      Toast(n, key: ObjectKey(n), onTap: () => n.at == null ? open(Panel.career) : lookAt(n.at!)),
                  ],
                ),
              ),
              if (sheet == null || wide)
                Positioned(
                  right: sheet == null ? 8 : 400,
                  top: safe.top + 63,
                  bottom: safe.bottom + (wide ? 20 : 170),
                  child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.topRight, child: SquadRail(this)),
                ),
              if (sheet == null && wide)
                Positioned(
                  left: 8,
                  right: 100,
                  bottom: safe.bottom + 8,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Flexible(
                        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460), child: Dock(this)),
                      ),
                      const SizedBox(width: 14),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 8,
                        children: [?hint, Prime(this), clock],
                      ),
                    ],
                  ),
                )
              else if (sheet == null)
                Positioned(
                  left: 8,
                  right: 8,
                  bottom: safe.bottom + 15,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (hint != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: hint),
                      Prime(this),
                      const SizedBox(height: 10),
                      Dock(this, clock: clock),
                    ],
                  ),
                ),
              if (sheet != null)
                wide
                    ? Positioned(
                        right: 6,
                        top: safe.top + 6,
                        bottom: 6,
                        width: 386,
                        child: Align(alignment: Alignment.topRight, child: sheet),
                      )
                    : Positioned(
                        left: 4,
                        right: 4,
                        bottom: 0,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxHeight: _sheetH + safe.bottom),
                          child: sheet,
                        ),
                      ),
              if (_feat case final f? when sheet == null)
                Fanfare.big(f)
                    ? Positioned.fill(
                        child: Fanfare(f, key: ObjectKey(f), onDone: _done),
                      )
                    : Positioned(
                        left: 0,
                        right: 0,
                        top: safe.top + (box.maxHeight < 500 ? 62 : 122),
                        child: Center(
                          child: SizedBox(
                            width: math.min(box.maxWidth - 24, 400),
                            child: Fanfare(f, key: ObjectKey(f), onDone: _done),
                          ),
                        ),
                      ),
              Positioned(
                right: 6,
                bottom: 1,
                child: IgnorePointer(
                  child: sheet != null && !wide
                      ? const SizedBox()
                      : Text('© OpenStreetMap, Overture Maps', style: T.label.copyWith(color: C.foam.withValues(alpha: 0.6), fontSize: 10)),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _done() => setState(() => _feat = null);
}
