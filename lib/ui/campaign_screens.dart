import 'package:material_ui/material_ui.dart';

import '../campaign/campaign.dart';
import '../campaign/story.dart';
import '../sim/battle.dart';
import '../sim/theater.dart';
import 'ship_plate.dart';
import 'theme.dart';
import 'unit_card.dart';

/// Fondo marino común a las pantallas de campaña.
class SeaBackdrop extends StatelessWidget {
  const SeaBackdrop({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Container(
      decoration: const BoxDecoration(
        color: C.sea,
        image: DecorationImage(image: AssetImage('assets/world/sea.webp'), repeat: ImageRepeat.repeat, scale: 1.4),
      ),
      child: child,
    ),
  );
}

class TitleScreen extends StatelessWidget {
  const TitleScreen({super.key, this.onContinue, required this.onNew});
  final VoidCallback? onContinue;
  final VoidCallback onNew;

  @override
  Widget build(BuildContext context) => SeaBackdrop(
    child: LayoutBuilder(
      builder: (_, c) {
        final wide = c.maxWidth > 700;
        final shipW = wide ? c.maxWidth * 0.86 : c.maxWidth * 1.5;
        return Stack(
          children: [
            Positioned(
              left: wide ? c.maxWidth * 0.2 : -c.maxWidth * 0.12,
              top: c.maxHeight * (wide ? 0.05 : 0.1),
              width: shipW,
              child: Transform.rotate(
                angle: -0.16,
                child: Column(
                  children: [
                    Align(
                      alignment: const Alignment(0.5, 0),
                      child: Image.asset('assets/ships/frigate_top.webp', width: shipW * 0.5),
                    ),
                    SizedBox(height: shipW * 0.05),
                    Image.asset('assets/ships/carrier_top.webp', width: shipW),
                    SizedBox(height: shipW * 0.05),
                    Align(
                      alignment: const Alignment(-0.1, 0),
                      child: Image.asset('assets/ships/destroyer_top.webp', width: shipW * 0.62),
                    ),
                  ],
                ),
              ),
            ),
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomLeft,
                    end: Alignment.topRight,
                    colors: [Color(0xF2080B22), Color(0x99080B22), Color(0x00080B22)],
                    stops: [0.1, 0.42, 0.72],
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Align(
                alignment: Alignment.bottomLeft,
                child: SingleChildScrollView(
                  padding: EdgeInsets.all(wide ? 44 : 24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'GIMU',
                          style: T.title.copyWith(fontSize: wide ? 124 : 92, color: C.foam, height: 0.95),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Tres barcos, un estrecho cerrado y órdenes que quizá no debas cumplir.',
                          style: T.body.copyWith(color: C.foam, fontSize: 18),
                        ),
                        const SizedBox(height: 22),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            if (onContinue != null) Btn('Continuar campaña', filled: true, onTap: onContinue),
                            Btn(onContinue == null ? 'Tomar el mando' : 'Empezar de nuevo', filled: onContinue == null, onTap: onNew),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

/// Página de papel sobre el mar: guion, resultados y finales.
class PaperPage extends StatelessWidget {
  const PaperPage({super.key, required this.children, this.maxWidth = 640});
  final List<Widget> children;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => SeaBackdrop(
    child: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: Container(
              color: C.paper,
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
            ),
          ),
        ),
      ),
    ),
  );
}

class IntroScreen extends StatelessWidget {
  const IntroScreen({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) => PaperPage(
    children: [
      for (final l in intro)
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Text(l, style: T.body.copyWith(color: C.ink, fontSize: 19)),
        ),
      const SizedBox(height: 6),
      Btn('Abrir el mapa del Estrecho', onPaper: true, filled: true, onTap: onDone),
    ],
  );
}

/// Franja del mapa con el lugar donde ocurre la escena.
class MapStrip extends StatelessWidget {
  const MapStrip(this.map, this.chapter, {super.key});
  final Theater map;
  final Chapter chapter;

  static const _zoom = 0.5;

  @override
  Widget build(BuildContext context) => SizedBox(
    // En el móvil manda la decisión: tiene que caber sin deslizar.
    height: MediaQuery.sizeOf(context).height < 900 && MediaQuery.sizeOf(context).width < 760 ? 96 : 190,
    child: LayoutBuilder(
      builder: (_, box) {
        final p = map.lonLat(chapter.lon, chapter.lat);
        final w = map.size.x * _zoom, h = map.size.y * _zoom;
        final left = (box.maxWidth / 2 - p.x * _zoom).clamp(box.maxWidth - w, 0.0),
            top = (box.maxHeight / 2 - p.y * _zoom).clamp(box.maxHeight - h, 0.0);
        return ClipRect(
          child: Stack(
            children: [
              Positioned(
                left: left,
                top: top,
                width: w,
                height: h,
                child: Image.asset(map.image, fit: BoxFit.fill, filterQuality: FilterQuality.medium),
              ),
              Positioned(
                left: left + p.x * _zoom - 13,
                top: top + p.y * _zoom - 13,
                child: Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: C.vorn,
                    border: Border.all(color: C.land, width: 3),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

/// Medidores de la campaña.
class Standing extends StatelessWidget {
  const Standing(this.c, {super.key});
  final Campaign c;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final (label, v, color) in [('Mando', c.mando, C.ink), ('Pueblo', c.pueblo, C.red)]) ...[
        if (label == 'Pueblo') const SizedBox(width: 18),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('$label $v', style: T.strong.copyWith(color: C.ink)),
              const SizedBox(height: 4),
              Bar(v / 100, color: color, height: 7),
            ],
          ),
        ),
      ],
    ],
  );
}

/// Escena y decisión de un capítulo.
class StoryScreen extends StatefulWidget {
  const StoryScreen({super.key, required this.campaign, required this.chapter, required this.onDone});
  final Campaign campaign;
  final int chapter;
  final VoidCallback onDone;

  @override
  State<StoryScreen> createState() => _StoryScreenState();
}

class _StoryScreenState extends State<StoryScreen> {
  Choice? _made;

  @override
  Widget build(BuildContext context) {
    final op = chapters[widget.chapter];
    return PaperPage(
      maxWidth: 760,
      children: [
        MapStrip(widget.campaign.war.map, op),
        const SizedBox(height: 16),
        Text(op.place, style: T.title.copyWith(color: C.ink)),
        Text('Día ${widget.campaign.war.day} del bloqueo', style: T.label.copyWith(color: C.inkSoft)),
        const SizedBox(height: 14),
        if (_made == null) ...[
          for (final (who, what) in op.scene)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(who, style: T.strong.copyWith(color: C.red)),
                  Text(what, style: T.body.copyWith(color: C.ink)),
                ],
              ),
            ),
          Text(op.dilemma, style: T.h2.copyWith(color: C.ink)),
          const SizedBox(height: 12),
          for (final c in op.choices)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Btn(
                c.label,
                sub: c.effect,
                onPaper: true,
                onTap: () => setState(() {
                  widget.campaign.choose(widget.chapter, c);
                  _made = c;
                }),
              ),
            ),
        ] else ...[
          Text(_made!.result, style: T.body.copyWith(color: C.ink, fontSize: 19)),
          const SizedBox(height: 18),
          Standing(widget.campaign),
          const SizedBox(height: 20),
          Btn('Seguir', onPaper: true, filled: true, onTap: widget.onDone),
        ],
      ],
    );
  }
}

/// Puerto: revisar barcos y repartir suministros limitados.
class PortScreen extends StatefulWidget {
  const PortScreen({super.key, required this.campaign, required this.onSail, required this.onChanged});
  final Campaign campaign;
  final VoidCallback onSail, onChanged;

  @override
  State<PortScreen> createState() => _PortScreenState();
}

class _PortScreenState extends State<PortScreen> {
  Campaign get c => widget.campaign;
  late FleetShip _ship = c.active.first;
  int _tab = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: C.paper,
    body: SafeArea(
      child: LayoutBuilder(
        builder: (_, box) {
          final wide = box.maxWidth > 820;
          final drawing = ShipPlate(_ship.cls);
          final detail = _detail();
          return Column(
            children: [
              _header(),
              Expanded(
                child: wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: Center(child: SingleChildScrollView(child: drawing)),
                          ),
                          Container(
                            width: 400,
                            color: C.paperDark.withValues(alpha: 0.5),
                            child: SingleChildScrollView(child: detail),
                          ),
                        ],
                      )
                    : ListView(children: [drawing, detail]),
              ),
              _footer(),
            ],
          );
        },
      ),
    ),
  );

  Widget _header() => Container(
    width: double.infinity,
    color: C.ink,
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Puerto de ${c.war.bases[c.war.docked]?.def.name ?? 'Fuyaira'}', style: T.h2.copyWith(color: C.foam)),
        const SizedBox(height: 6),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final s in c.fleet)
                InkWell(
                  onTap: s.lost ? null : () => setState(() => _ship = s),
                  child: Container(
                    height: 46,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    color: s == _ship ? C.paper : null,
                    child: Text(
                      s.lost ? '${s.name} (hundido)' : s.name,
                      style: T.strong.copyWith(color: s == _ship ? C.ink : C.foam.withValues(alpha: s.lost ? 0.4 : 1), fontSize: 19),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _detail() => Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(_ship.name, style: T.title.copyWith(color: C.ink)),
        Text('${_ship.cls.type}, ${_ship.cls.inText}', style: T.label.copyWith(color: C.inkSoft)),
        const SizedBox(height: 12),
        Row(
          children: [
            for (final (i, n) in const ['Pertrechos', 'Barco', 'Historia'].indexed) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: Btn(n, dense: true, onPaper: true, filled: _tab == i, onTap: () => setState(() => _tab = i)),
              ),
            ],
          ],
        ),
        const SizedBox(height: 14),
        switch (_tab) {
          0 => _supplies(),
          1 => ClassFacts(_ship.cls),
          _ => ShipStory(_ship.cls, _ship),
        },
      ],
    ),
  );

  Widget _supplies() {
    final s = _ship;
    int have(Supply k) => switch (k) {
      Supply.hull => s.hull.round(),
      Supply.asm => s.asm,
      Supply.sam => s.sam,
      Supply.jets => s.jets,
    };
    int max(Supply k) => switch (k) {
      Supply.hull => s.cls.hull.round(),
      Supply.asm => s.cls.asm,
      Supply.sam => s.cls.sam,
      Supply.jets => s.cls.jets,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final k in Supply.values)
          if (max(k) > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${k.label}: ${have(k)} de ${max(k)}', style: T.strong.copyWith(color: C.ink)),
                        const SizedBox(height: 4),
                        Bar(have(k) / max(k), color: healthColor(have(k) / max(k))),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Btn(
                    c.missing(s, k) == 0 ? 'Completo' : '+${k == Supply.hull ? 10 : 1} por ${k.cost}',
                    dense: true,
                    onPaper: true,
                    onTap: c.missing(s, k) > 0 && c.supplies >= k.cost ? () => _buy(k, 1) : null,
                  ),
                  if (c.missing(s, k) > 1) ...[
                    const SizedBox(width: 6),
                    Btn('Todo', dense: true, onPaper: true, onTap: c.supplies >= k.cost ? () => _buy(k, 999) : null),
                  ],
                ],
              ),
            ),
        Text(
          'Cada 12 horas el Ministerio envía ${c.shipment} suministros, según lo que confíe en ti. '
          'Mientras la flota esté amarrada, el casco se repara solo un ${(Campaign.freeRepair * 100).round()} % por hora.',
          style: T.small.copyWith(color: C.inkSoft),
        ),
      ],
    );
  }

  void _buy(Supply k, int n) {
    setState(() => c.buy(_ship, k, n));
    widget.onChanged();
  }

  Widget _footer() => Container(
    color: C.ink,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    child: Row(
      children: [
        Expanded(
          child: Text(
            'Suministros ${c.supplies}${c.dockHours > 0.5 ? '. Obras: ${c.dockHours.round()} h' : ''}',
            style: T.h2.copyWith(color: C.yellow),
          ),
        ),
        Btn('Volver al mapa', filled: true, onTap: widget.onSail),
      ],
    ),
  );
}

class ReportScreen extends StatelessWidget {
  const ReportScreen({super.key, required this.campaign, required this.report, required this.onDone, this.onRetry});
  final Campaign campaign;
  final Report report;
  final VoidCallback onDone;

  /// Solo tras una derrota: vuelve al mapa, justo antes del combate.
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final won = report.outcome == Outcome.victory;
    String d(int v) => v >= 0 ? '+$v' : '$v';
    return PaperPage(
      children: [
        Text(
          won
              ? '${report.brief.title}: victoria'
              : (report.outcome == Outcome.retreat ? 'El Grupo Siete se retira' : '${report.brief.title}: derrota'),
          style: T.title.copyWith(color: won ? C.ink : C.red),
        ),
        const SizedBox(height: 12),
        if (won) ...[Text(report.brief.after, style: T.body.copyWith(color: C.ink, fontSize: 18)), const SizedBox(height: 16)],
        if (onRetry != null) ...[Text(report.brief.advice, style: T.body.copyWith(color: C.ink, fontSize: 18)), const SizedBox(height: 16)],
        for (final (l, ok) in report.lines)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(ok ? Icons.check : Icons.close, size: 20, color: ok ? C.good : C.red),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(l, style: T.body.copyWith(color: C.ink)),
                ),
              ],
            ),
          ),
        const SizedBox(height: 16),
        Standing(campaign),
        const SizedBox(height: 6),
        Text(
          'Mando ${d(report.mando)}   Pueblo ${d(report.pueblo)}   Suministros ${d(report.supplies)}',
          style: T.label.copyWith(color: C.inkSoft),
        ),
        const SizedBox(height: 18),
        if (onRetry != null) ...[
          Btn('Volver a antes del combate', onPaper: true, filled: true, color: C.red, onTap: onRetry),
          const SizedBox(height: 8),
        ],
        Btn(onRetry == null ? 'Continuar' : 'Aceptar la derrota', onPaper: true, filled: onRetry == null, onTap: onDone),
      ],
    );
  }
}

class EndingScreen extends StatelessWidget {
  const EndingScreen({super.key, required this.campaign, required this.ending, required this.onDone});
  final Campaign campaign;
  final Ending ending;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) => PaperPage(
    children: [
      Text(ending.title, style: T.title.copyWith(color: C.ink, fontSize: 46)),
      const SizedBox(height: 14),
      Text(ending.text, style: T.body.copyWith(color: C.ink, fontSize: 19)),
      const SizedBox(height: 22),
      for (final s in campaign.fleet) ...[
        Text(s.name, style: T.h2.copyWith(color: s.lost ? C.red : C.ink)),
        for (final l in s.log) Text(l, style: T.small.copyWith(color: C.ink)),
        const SizedBox(height: 12),
      ],
      const SizedBox(height: 8),
      Btn('Volver al inicio', onPaper: true, filled: true, onTap: onDone),
    ],
  );
}
