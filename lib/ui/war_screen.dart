import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../campaign/bases.dart';
import '../campaign/campaign.dart';
import '../campaign/war.dart';
import '../sim/v2.dart';
import 'images.dart';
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

  late final view = MapView(war.map.size);
  final _frame = _Frame();
  late final Ticker _ticker = createTicker(_onTick);
  Duration _last = Duration.zero;
  double _time = 0, _hudT = 0, _saveT = 0, _pinch = 1;
  double speed = 0;
  bool _aiming = false, _help = false;
  final Map<String, ui.Image> _cards = {};

  /// Lo que enseña la ficha: una base, un grupo o nada.
  Object? selected;
  final List<WarEvent> _log = [];

  /// Horas de guerra por segundo a velocidad ×1.
  static const _pace = 0.2;
  static const _speeds = [0.0, 1.0, 4.0, 10.0];

  late final _painter = WarPainter(
    war,
    view,
    widget.images,
    _cards,
    () => _time,
    () => selected,
    repaint: Listenable.merge([view, _frame]),
  );

  @override
  void initState() {
    super.initState();
    _help = war.hours == 0;
    _ticker.start();
    for (final b in baseDefs) {
      GameImages.decode(war.map.regions[b.id]!.card, width: 1200).then((i) => mounted ? _cards[b.id] = i : i.dispose());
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

  void _onTick(Duration now) {
    final dt = math.min((now - _last).inMicroseconds / 1e6, 0.1);
    _last = now;
    _time += dt;
    if (speed > 0 && war.contact == null) {
      c.advance(dt * speed * _pace);
      _news();
      if (war.contact != null) {
        setState(() => speed = 0);
        view.centerOn(war.pos);
      }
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
    _frame.tick();
    if ((_hudT += dt) > 0.15) {
      _hudT = 0;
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

  void _layout(Size s) {
    if (s == view.screen) return;
    final first = view.screen == Size.zero;
    // La primera vez se enseña todo el Estrecho; después, la flota.
    final fresh = first && war.hours == 0;
    final middle = fresh
        ? war.map.lonLat(56.2, 26.1)
        : first
        ? war.pos
        : view.toMap(view.screen.center(Offset.zero));
    view.screen = s;
    // Tras el primer encuadre, un giro de pantalla conserva el centro.
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? view.centerOn(middle) : null);
    if (first) {
      view.zoom = fresh ? view.minZoom : math.max(view.minZoom, math.min(0.62, s.shortestSide / 1100));
      view.origin = Offset(middle.x, middle.y) - s.center(Offset.zero) / view.zoom;
    }
  }

  void _tap(Offset p) {
    if (war.contact != null || _help) return;
    final at = view.toMap(p);
    setState(() {
      if (_aiming) {
        war.sendRecon(at);
        _aiming = false;
        return;
      }
      for (final g in war.groups) {
        final s = g.sight;
        if (s == null || war.hours - s.hour > 14) continue;
        final q = view.toScreen(s.firm && war.hours - s.hour < 0.2 ? g.pos : s.at);
        if ((q - p).distance < 30) {
          select(g);
          return;
        }
      }
      for (final b in war.bases.values) {
        if ((view.toScreen(war.map.regions[b.def.id]!.port!) - p).distance < 34) {
          select(b);
          return;
        }
      }
      // La miniatura entera también es la ciudad.
      if (war.map.sea.isLand(at)) {
        final b = war.bases.values.where((b) => war.km(war.map.regions[b.def.id]!.city!, at) < 12).firstOrNull;
        select(b);
        return;
      }
      selected = null;
      war.moveTo(at);
      if (speed == 0) speed = 1;
    });
  }

  void select(Object? o) => setState(() {
    selected = o;
    if (o is BaseState) {
      final s = view.screen, wide = s.width >= 760;
      view.centerOn(
        war.map.regions[o.def.id]!.center,
        zoom: math.max(view.zoom, 0.8),
        at: wide ? Offset((s.width - 380) / 2, s.height / 2) : Offset(s.width / 2, s.height * 0.27),
      );
    }
  });

  /// Orden dada desde una ficha: se cierra y el reloj arranca.
  void order(VoidCallback f) => setState(() {
    f();
    selected = null;
    if (speed == 0) speed = 1;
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
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: C.navy,
    body: Focus(
      autofocus: true,
      onKeyEvent: _key,
      child: LayoutBuilder(
        builder: (_, box) {
          _layout(box.biggest);
          final wide = box.maxWidth >= 760;
          final card = switch (selected) {
            final BaseState b => BaseCard(key: ValueKey(b), base: b, campaign: c, host: this, onPort: widget.onPort),
            final Group g => GroupCard(key: ValueKey(g), group: g, campaign: c, host: this),
            _ => null,
          };
          return Stack(
            fit: StackFit.expand,
            children: [
              Listener(
                onPointerSignal: (e) {
                  if (e is PointerScrollEvent) view.zoomBy(math.exp(-e.scrollDelta.dy / 500), e.localPosition);
                },
                child: GestureDetector(
                  onTapUp: (d) => _tap(d.localPosition),
                  onScaleStart: (_) => _pinch = 1,
                  onScaleUpdate: (d) {
                    view.set(view.zoom, view.origin - d.focalPointDelta / view.zoom);
                    view.zoomBy(d.scale / _pinch, d.localFocalPoint);
                    _pinch = d.scale;
                  },
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ClipRect(
                        child: Flow(
                          delegate: MapFlow(view),
                          children: [Image.asset(war.map.image, fit: BoxFit.fill, filterQuality: FilterQuality.medium)],
                        ),
                      ),
                      RepaintBoundary(child: CustomPaint(painter: _painter)),
                    ],
                  ),
                ),
              ),
              SafeArea(
                child: wide
                    ? Row(
                        children: [
                          Expanded(child: _hud(true)),
                          if (card != null) SizedBox(width: 380, child: card),
                        ],
                      )
                    : Column(
                        children: [
                          Expanded(child: _hud(false)),
                          if (card != null) SizedBox(height: box.maxHeight * 0.56, child: card),
                        ],
                      ),
              ),
              if (war.contact case final k?) ContactPanel(contact: k, campaign: c, onFight: () => widget.onFight(k), answer: _answer),
              if (_help) HelpPanel(onDone: () => setState(() => _help = false)),
            ],
          );
        },
      ),
    ),
  );

  Widget _hud(bool wide) {
    final low = !wide && selected != null; // con la ficha abierta solo queda el reloj
    return Padding(
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _status(),
          const SizedBox(height: 6),
          _clock(),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(child: low ? const SizedBox() : _messages()),
                if (!low) _zoomButtons(),
              ],
            ),
          ),
          if (!low) ...[const SizedBox(height: 8), _orders()],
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
        _Chip('Dubái: comida para ${days(r)}', r < 1 ? C.vorn : C.gold, icon: Icons.grain, bar: r / Rule.maxReserves),
        _Chip('Suministros ${c.supplies}', C.gold),
        _Chip(seen ? 'Vorn os ha visto' : 'Sin detectar', seen ? C.vorn : C.foam, icon: seen ? Icons.visibility : Icons.visibility_off),
      ],
    );
  }

  Widget _clock() => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final v in _speeds)
        Padding(
          padding: const EdgeInsets.only(right: 6),
          child: MapButton(
            v == 0 ? 'Pausa' : 'Velocidad ${v.round()}',
            icon: v == 0 ? Icons.pause : null,
            text: v == 0 ? null : '×${v.round()}',
            on: speed == v,
            onTap: () => setState(() => speed = v),
          ),
        ),
    ],
  );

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
                        WarEventKind.alert => const Color(0xFFFF9C8F),
                        WarEventKind.bad => const Color(0xFFFF9C8F),
                        WarEventKind.good => C.gold,
                        WarEventKind.info => C.foam,
                      }),
                    ),
                  ),
              if (box.maxHeight > 60)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: const BoxDecoration(
                      color: Color(0xE60D1233),
                      border: Border(left: BorderSide(color: C.gold, width: 3)),
                    ),
                    child: Text(
                      _aiming ? 'Toca el punto que quieres reconocer.' : c.next,
                      style: T.small.copyWith(color: C.foam, fontSize: 15),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _zoomButtons() => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.bottomRight,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        MapButton('Acercar', icon: Icons.add, onTap: () => view.zoomBy(1.5)),
        const SizedBox(height: 6),
        MapButton('Alejar', icon: Icons.remove, onTap: () => view.zoomBy(1 / 1.5)),
        const SizedBox(height: 6),
        MapButton('Ir a la flota', icon: Icons.my_location, onTap: () => view.centerOn(war.pos)),
        const SizedBox(height: 4),
        Text(
          '© OpenStreetMap, Overture Maps',
          style: T.small.copyWith(color: C.foam, fontSize: 10, shadows: const [Shadow(blurRadius: 3)]),
        ),
      ],
    ),
  );

  Widget _orders() {
    final wait = war.reconAt - war.hours, home = war.bases[war.docked];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          MapButton(
            'Radar',
            icon: Icons.radar,
            text: war.radar ? 'Radar encendido' : 'Radar en silencio',
            on: war.radar,
            onTap: () => setState(() => war.radar = !war.radar),
          ),
          const SizedBox(width: 6),
          MapButton(
            'Reconocimiento aéreo',
            icon: Icons.flight,
            text: wait > 0 ? 'Aviones en ${wait.ceil()} h' : 'Reconocer',
            on: _aiming,
            onTap: wait > 0 ? null : () => setState(() => _aiming = !_aiming),
          ),
          const SizedBox(width: 6),
          MapButton(
            'Convoy de grano',
            icon: Icons.grain,
            text: war.grainReady
                ? 'Enviar grano a Dubái'
                : war.convoys.any((v) => v.owner == Owner.auria)
                ? 'Convoy en camino'
                : 'Grano en ${(war.grainAt - war.hours).ceil()} h',
            onTap: war.grainReady ? () => order(war.sendGrain) : null,
          ),
          if (home?.owner == Owner.auria) ...[
            const SizedBox(width: 6),
            MapButton('Puerto', icon: Icons.anchor, text: 'Entrar en ${home!.def.name}', on: true, onTap: widget.onPort),
          ] else if (war.moving) ...[
            const SizedBox(width: 6),
            MapButton('Detener la flota', icon: Icons.stop, text: 'Parar', onTap: () => setState(war.stop)),
          ],
        ],
      ),
    );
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
      color: const Color(0xE60D1233),
      borderRadius: BorderRadius.circular(3),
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

/// Mando sobre el mapa. [onTap] nulo = todavía no se puede.
class MapButton extends StatelessWidget {
  const MapButton(this.label, {super.key, this.icon, this.text, this.on = false, this.onTap});
  final String label;
  final IconData? icon;
  final String? text;
  final bool on;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final fg = on ? C.navyDeep : C.foam;
    return Semantics(
      button: true,
      label: label,
      child: Opacity(
        opacity: onTap == null ? 0.65 : 1,
        child: Material(
          color: on ? C.gold : const Color(0xE60D1233),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(3),
            side: BorderSide(color: C.gold.withValues(alpha: on ? 1 : 0.5)),
          ),
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44, minWidth: 46),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: text == null ? 0 : 12),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (icon != null) Icon(icon, color: fg, size: 20),
                    if (icon != null && text != null) const SizedBox(width: 7),
                    if (text != null) Text(text!, style: T.strong.copyWith(color: fg)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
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
