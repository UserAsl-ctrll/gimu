import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../campaign/bases.dart';
import '../campaign/campaign.dart';
import '../campaign/war.dart';
import '../sim/v2.dart';
import 'coach.dart';
import 'hud.dart';
import 'images.dart';
import 'map_view.dart';
import 'theme.dart';
import 'war_cards.dart';
import 'war_painter.dart';

class _Frame extends ChangeNotifier {
  void tick() => notifyListeners();
}

/// El mapa de Ormuz: aquí se decide adónde va la flota y cuándo se combate.
class WarScreen extends StatefulWidget {
  const WarScreen({
    super.key,
    required this.campaign,
    required this.images,
    required this.onPort,
    required this.onFight,
    required this.onChapter,
    required this.onSave,
  });

  final Campaign campaign;
  final GameImages images;
  final VoidCallback onPort, onSave;

  /// Hay que contar algo antes de seguir: un capítulo o un final.
  final VoidCallback onChapter;
  final void Function(Contact) onFight;

  @override
  State<WarScreen> createState() => WarScreenState();
}

class WarScreenState extends State<WarScreen> with SingleTickerProviderStateMixin {
  Campaign get c => widget.campaign;
  War get war => c.war;

  late final view = MapCamera(war.map.min, war.map.max, maxZoom: 2.4);
  final _touch = GlobalKey<MapGesturesState>(), _field = GlobalKey(), _grain = GlobalKey(), _recon = GlobalKey();
  Coach? _coach;
  (V2, double)? _ping;
  final _frame = _Frame();
  late final Ticker _ticker = createTicker(_onTick);
  Duration _last = Duration.zero;
  double _time = 0, _hudT = 0, _saveT = 0;
  double speed = 0;
  bool _aiming = false, _help = false, _open = false;
  final Map<String, ui.Image> _cards = {};

  /// Lo que enseña la ficha: una base, un grupo o nada.
  Object? selected;
  final List<WarEvent> _log = [];

  /// Horas de guerra por segundo a velocidad ×1.
  static const _pace = 0.2;
  static const _speeds = [1.0, 4.0, 10.0];

  late final _painter = WarPainter(
    war,
    view,
    widget.images,
    _cards,
    () => _time,
    () => selected,
    dpr: () => MediaQuery.devicePixelRatioOf(context),
    fleet: () => [for (final s in c.active) s.cls],
    drag: () => _touch.currentState?.drag,
    ping: () => _ping,
    aimed: _hit,
    repaint: Listenable.merge([view, _frame]),
  );

  @override
  void initState() {
    super.initState();
    _help = war.hours == 0;
    if (_help) _coach = _lessons();
    _ticker.start();
    for (final b in baseDefs) {
      GameImages.soft(war.map.regions[b.id]!.card, width: 1200).then((i) => mounted ? _cards[b.id] = i : i.dispose());
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _frame.dispose();
    view.dispose();
    for (final i in _cards.values) {
      i.dispose();
    }
    super.dispose();
  }

  Contact? _met;

  /// Las flotas se han encontrado: la cámara baja hasta ellas y empieza el combate, sin preguntar.
  void _encounter(Contact k) {
    _met = k;
    speed = 0;
    selected = null;
    _aiming = false;
    view.glide(war.pos, zoom: k.unarmed ? view.zoom : math.max(view.zoom, 1.9));
    if (!k.unarmed) {
      HapticFeedback.heavyImpact();
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? widget.onFight(k) : null);
    }
    setState(() {});
  }

  void _onTick(Duration now) {
    final dt = math.min((now - _last).inMicroseconds / 1e6, 0.1);
    _last = now;
    _time += dt;
    view.tick(dt);
    _touch.currentState?.tick(dt);
    if (speed > 0 && war.contact == null) {
      c.advance(dt * speed * _pace);
      _news();
      if ((_saveT += dt) > 5) {
        _saveT = 0;
        widget.onSave();
      }
      if (c.finished) {
        _ticker.stop();
        widget.onChapter();
        return;
      }
    }
    if (war.contact case final k? when !identical(k, _met)) _encounter(k);
    _frame.tick();
    if ((_hudT += dt) > 0.15) {
      _hudT = 0;
      if (!_help) _coach?.check();
      if (_coach?.step == null) _coach = null;
      setState(() {});
    }
  }

  void _news() {
    for (final e in war.drain()) {
      _log.insert(0, e);
      if (_log.length > 3) _log.removeLast();
      // Nada importante pasa a cámara rápida.
      if (e.kind != WarEventKind.info) speed = math.min(speed, 1);
    }
  }

  // --------------------------------------------------------------------- entrada

  bool get _narrow => MediaQuery.sizeOf(context).width < 760;

  void _layout(Size s) {
    final first = view.screen == Size.zero;
    view.resize(s);
    if (!first) return;
    // La primera vez se enseña todo el Estrecho; después, la flota.
    war.hours == 0
        ? view.look(war.map.lonLat(56.3, 26.1), zoom: view.minZoom)
        : view.look(war.pos, zoom: math.max(view.minZoom * 1.6, 0.5));
  }

  // ------------------------------------------------------------------- tutorial

  Coach _lessons() {
    Rect around(V2 p, double r) => Rect.fromCircle(center: view.toScreen(p), radius: r);
    final jasab = war.map.regions['jasab']!.port!;
    (V2, double)? start;
    return Coach([
      CoachStep(
        'Mueve el mapa con un dedo. Acércate y aléjate con dos.',
        done: () {
          start ??= (view.center, view.zoom);
          final (at, zoom) = start!;
          return view.toScreen(at).distance > 0 && (at.dist(view.center) * view.zoom > 70 || (view.zoom / zoom - 1).abs() > 0.25);
        },
      ),
      CoachStep(
        'Toca Jasab, la base de Vorn más cercana.',
        done: () => selected is BaseState,
        show: () => _bring(jasab),
        target: () => around(jasab, 24),
      ),
      CoachStep('Esta es su ficha: defensas, suministro y barcos. Ciérrala para seguir.', done: () => selected == null),
      CoachStep(
        'Dubái come gracias a tus convoyes. Envía el primero.',
        done: () => war.convoys.any((v) => v.owner == Owner.auria),
        target: () => rectOf(_grain, _field),
      ),
      CoachStep(
        'Los círculos rojos son lo que vigila Vorn. Pulsa Reconocer y toca el mar: los aviones te dirán quién hay.',
        done: () => war.recon != null,
        target: () => _aiming ? null : rectOf(_recon, _field),
      ),
      CoachStep(
        'Arrastra desde tu flota hasta donde quieras ir. El tiempo corre desde que zarpas.',
        done: () => war.moving,
        show: () => _bring(war.pos),
        drag: () {
          final a = view.toScreen(war.pos);
          return (a, a + const Offset(34, -130));
        },
      ),
    ]);
  }

  /// Lleva la cámara a [p] si no está a la vista.
  void _bring(V2 p) {
    final seen = (Offset.zero & view.screen).deflate(60).contains(view.toScreen(p));
    if (!seen || view.zoom > 1.4) view.glide(p, zoom: view.zoom.clamp(view.minZoom, 0.6));
  }

  /// El reloj arranca con la primera orden, salvo que el tutorial siga explicando.
  void _run() {
    if (speed == 0 && (_coach == null || war.moving)) speed = 1;
  }

  // -------------------------------------------------------------------- órdenes

  Object? _grab(Offset p) {
    if (war.contact != null || _help || _aiming) return null;
    return (view.toScreen(war.pos) - p).distance < math.max(30, 26 * view.zoom) ? war : null;
  }

  void _sail(V2 to) {
    selected = null;
    war.moveTo(to);
    _ping = (to, _time);
    // De cerca, la flota se saldría enseguida: la cámara la acompaña hasta que se mueva el mapa.
    if (view.zoom > 0.8) view.follow = () => war.posNow;
    HapticFeedback.lightImpact();
    _run();
  }

  /// Lo que hay bajo el dedo: un grupo o una base.
  Object? _hit(Offset p) {
    for (final g in war.groups) {
      if (WarPainter.spot(war, view, g) case final q? when (q - p).distance < math.max(30, 24 * view.zoom)) return g;
    }
    for (final b in war.bases.values) {
      if ((view.toScreen(war.map.regions[b.def.id]!.port!) - p).distance < 32) return b;
    }
    // La miniatura entera también es la ciudad.
    final at = view.toWorld(p);
    if (!war.map.sea.isLand(at)) return null;
    return war.bases.values.where((b) => war.km(war.map.regions[b.def.id]!.city!, at) < 12).firstOrNull;
  }

  void _tap(Offset p) {
    if (war.contact != null || _help) return;
    final at = view.toWorld(p);
    if (_aiming) {
      return setState(() {
        war.sendRecon(at);
        _ping = (at, _time);
        _aiming = false;
      });
    }
    final o = _hit(p);
    if (o != null || war.map.sea.isLand(at)) return select(o);
    setState(() => selected == null ? _sail(at) : selected = null);
  }

  /// Fin de un arrastre desde la flota: ir hasta allí, atacar esa base o perseguir a ese grupo.
  void _drop(Object _, Offset p) => setState(() {
    switch (_hit(p)) {
      case final Group g:
        selected = null;
        war.intercept(g);
        _run();
      case final BaseState b:
        select(b);
      default:
        _sail(view.toWorld(p));
    }
  });

  void select(Object? o) {
    setState(() {
      selected = o;
      _open = false;
    });
    if (o is! BaseState) return;
    // Con la ficha abierta queda menos mapa: la ciudad se encuadra en lo que queda.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) view.glide(war.map.regions[o.def.id]!.center, zoom: math.max(view.zoom, 0.9));
    });
  }

  /// Ficha a media altura o completa.
  void expand(bool open) => open || _open ? setState(() => _open = open) : select(null);

  /// Orden dada desde una ficha: se cierra y el reloj arranca.
  void order(VoidCallback f) => setState(() {
    f();
    selected = null;
    _run();
  });

  void _answer(VoidCallback f) {
    f();
    widget.onSave();
    setState(() {});
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    if (e.logicalKey == LogicalKeyboardKey.space) {
      setState(() => speed = speed == 0 ? 1 : 0);
    } else if (e.logicalKey == LogicalKeyboardKey.escape) {
      setState(() {
        selected = null;
        _aiming = false;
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
    final card = switch (selected) {
      final BaseState b => BaseCard(key: ValueKey(b), base: b, campaign: c, host: this, onPort: widget.onPort),
      final Group g => GroupCard(key: ValueKey(g), group: g, campaign: c, host: this),
      _ => null,
    };
    return Scaffold(
      backgroundColor: C.navy,
      body: Focus(
        autofocus: true,
        onKeyEvent: _key,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_narrow)
              Column(
                children: [
                  Expanded(child: _map()),
                  if (card != null) SizedBox(height: size.height * (_open ? 0.84 : 0.5), child: card),
                ],
              )
            else
              Row(
                children: [
                  Expanded(child: _map()),
                  if (card != null) SafeArea(left: false, child: SizedBox(width: 380, child: card)),
                ],
              ),
            if (war.contact case final k? when k.unarmed) ConvoyPanel(contact: k, campaign: c, answer: _answer),
            if (_help)
              HelpPanel(
                first: war.hours == 0 && _coach != null,
                onDone: () => setState(() => _help = false),
                onLessons: () => setState(() {
                  _help = false;
                  speed = 0;
                  _coach = _lessons();
                }),
              ),
          ],
        ),
      ),
    );
  }

  Widget _map() => LayoutBuilder(
    builder: (_, box) {
      _layout(box.biggest);
      return Stack(
        key: _field,
        fit: StackFit.expand,
        children: [
          MapGestures(
            key: _touch,
            cam: view,
            onTap: _tap,
            grab: _grab,
            onDrop: _drop,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ClipRect(
                  child: Flow(
                    delegate: MapFlow(view, war.map.size),
                    children: [Image.asset(war.map.image, fit: BoxFit.fill, filterQuality: FilterQuality.medium)],
                  ),
                ),
                RepaintBoundary(child: CustomPaint(painter: _painter)),
              ],
            ),
          ),
          if (_coach != null && !_help && war.contact == null)
            IgnorePointer(
              child: CustomPaint(painter: CoachPainter(_coach!, () => _time, repaint: _frame)),
            ),
          SafeArea(bottom: !_narrow || selected == null, child: _controls()),
        ],
      );
    },
  );

  Widget _controls() {
    final low = _narrow && selected != null; // con la ficha abierta manda la ficha
    final coach = _coach == null || _help
        ? null
        : CoachBanner(_coach!..avoid(view.screen.height), onNext: () => setState(_coach!.next), onSkip: () => setState(_coach!.skip));
    final below = _coach?.low ?? false;
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          IgnorePointer(child: _status()),
          if (coach != null && !below) ...[const SizedBox(height: 8), Align(alignment: Alignment.topLeft, child: coach)],
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: coach != null
                      ? (below ? Align(alignment: Alignment.bottomLeft, heightFactor: 1, child: coach) : const SizedBox())
                      : (low ? const SizedBox() : _messages()),
                ),
                const SizedBox(width: 8),
                if (!low) _pad(),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '© OpenStreetMap, Overture Maps',
            textAlign: TextAlign.right,
            style: T.small.copyWith(color: C.foam, fontSize: 10, shadows: const [Shadow(blurRadius: 3), Shadow(blurRadius: 1)]),
          ),
          if (!low) ...[const SizedBox(height: 4), Align(alignment: Alignment.bottomLeft, child: _orders())],
        ],
      ),
    );
  }

  Widget _status() {
    final r = war.reserves, seen = war.known != null && war.hours - war.known!.hour < 1;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        _Chip('Día ${war.day}, ${(war.hours % 24).floor().toString().padLeft(2, '0')}:00', C.foam),
        _Chip('Dubái: ${days(r)}', r < 1 ? const Color(0xFFE0A398) : C.gold, icon: Icons.grain, bar: r / Rule.maxReserves),
        _Chip('${c.supplies}', C.gold, icon: Icons.inventory_2_outlined),
        _Chip(
          seen ? 'Os han visto' : 'Ocultos',
          seen ? const Color(0xFFE0A398) : C.foam,
          icon: seen ? Icons.visibility : Icons.visibility_off,
        ),
      ],
    );
  }

  Widget _messages() => IgnorePointer(
    child: LayoutBuilder(
      builder: (_, box) => ClipRect(
        child: OverflowBox(
          alignment: Alignment.bottomLeft,
          maxHeight: double.infinity,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (box.maxHeight > 120)
                for (final (i, e) in _log.reversed.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Opacity(
                      opacity: i == _log.length - 1 ? 1 : 0.7,
                      child: _Chip(e.text, switch (e.kind) {
                        WarEventKind.alert || WarEventKind.bad => const Color(0xFFE0A398),
                        WarEventKind.good => C.gold,
                        WarEventKind.info => C.foam,
                      }),
                    ),
                  ),
              if (_aiming)
                const Notice('Toca el mar que quieres reconocer', color: C.gold)
              else if (box.maxHeight > 60)
                Container(
                  constraints: const BoxConstraints(maxWidth: 440),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: const BoxDecoration(
                    color: hudBack,
                    border: Border(left: BorderSide(color: C.gold, width: 3)),
                  ),
                  child: Text(c.next, style: T.small.copyWith(color: C.foam)),
                ),
            ],
          ),
        ),
      ),
    ),
  );

  /// Mandos del pulgar derecho.
  Widget _pad() => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.bottomRight,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        HudButton('Ayuda', icon: Icons.question_mark, onTap: () => setState(() => _help = true)),
        const SizedBox(height: 8),
        HudButton(
          'Ir a la flota',
          icon: Icons.my_location,
          onTap: () {
            view.glide(war.pos, zoom: view.zoom < 0.85 ? 1.1 : view.minZoom * 1.2);
            view.follow = () => war.posNow;
          },
        ),
        const SizedBox(height: 8),
        ClockPad(speed: speed, speeds: _speeds, onChanged: (v) => setState(() => speed = v)),
      ],
    ),
  );

  Widget _orders() {
    final wait = war.reconAt - war.hours, home = war.bases[war.docked];
    final sailing = war.convoys.any((v) => v.owner == Owner.auria);
    return TileRow([
      ActionTile(
        'Radar',
        icon: Icons.radar,
        sub: war.radar ? 'encendido' : 'en silencio',
        on: war.radar,
        onTap: () => setState(() => war.radar = !war.radar),
      ),
      ActionTile(
        'Reconocer',
        key: _recon,
        icon: Icons.flight,
        sub: wait > 0 ? 'en ${wait.ceil()} h' : 'aviones listos',
        on: _aiming,
        onTap: wait > 0 ? null : () => setState(() => _aiming = !_aiming),
      ),
      ActionTile(
        'Enviar grano',
        key: _grain,
        icon: Icons.grain,
        sub: war.grainReady ? 'a Dubái' : (sailing ? 'en camino' : 'en ${(war.grainAt - war.hours).ceil()} h'),
        onTap: war.grainReady ? () => order(war.sendGrain) : null,
      ),
      if (home?.owner == Owner.auria)
        ActionTile('Puerto', icon: Icons.anchor, sub: home!.def.name, filled: true, onTap: widget.onPort)
      else if (war.moving)
        ActionTile('Parar', icon: Icons.stop, sub: 'la flota', onTap: () => setState(war.stop)),
    ]);
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.text, this.color, {this.icon, this.bar});
  final String text;
  final Color color;
  final IconData? icon;
  final double? bar;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
    decoration: BoxDecoration(
      color: hudBack,
      borderRadius: BorderRadius.circular(5),
      border: Border.all(color: color.withValues(alpha: 0.35)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[Icon(icon, size: 16, color: color), const SizedBox(width: 6)],
        Flexible(
          child: Text(text, style: T.label.copyWith(color: color)),
        ),
        if (bar != null) ...[
          const SizedBox(width: 8),
          SizedBox(
            width: 46,
            child: Bar(bar!, color: color, track: C.line, height: 5),
          ),
        ],
      ],
    ),
  );
}

String days(double d) {
  if (d >= 1.95) return '${d.toStringAsFixed(1).replaceAll('.', ',')} días';
  final h = (d * 24).round();
  return h == 1 ? '1 hora' : '$h horas';
}

/// Tiempo de navegación desde la flota.
String sailing(War w, V2 to) {
  final r = w.map.sea.path(w.pos, to);
  var from = w.pos, km = 0.0;
  for (final p in r) {
    km += w.km(from, p);
    from = p;
  }
  final h = km / Rule.fleetSpeed;
  return h < 1 ? 'menos de una hora' : '${h.round()} ${h.round() == 1 ? 'hora' : 'horas'}';
}
