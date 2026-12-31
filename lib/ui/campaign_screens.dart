import 'package:material_ui/material_ui.dart';

import '../campaign/campaign.dart';
import '../campaign/story.dart';
import '../sim/battle.dart';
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
                    colors: [Color(0xF2061722), Color(0x99061722), Color(0x00061722)],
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
      Btn('Abrir la carta del Estrecho', onPaper: true, filled: true, onTap: onDone),
    ],
  );
}

/// Carta del Estrecho: dónde estás y qué viene después.
class ChartStrip extends StatelessWidget {
  const ChartStrip(this.op, {super.key});
  final int op;

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 2.5,
    child: LayoutBuilder(
      builder: (_, c) {
        final w = c.maxWidth, h = c.maxHeight;
        Widget isle(String n, double x, double y, double s) =>
            Positioned(left: w * (x - s / 2), top: h * y - w * s * 0.36, width: w * s, child: Image.asset('assets/world/$n.webp'));
        return ClipRect(
          child: DecoratedBox(
            decoration: const BoxDecoration(
              image: DecorationImage(image: AssetImage('assets/world/sea.webp'), repeat: ImageRepeat.repeat, scale: 3),
            ),
            child: Stack(
              children: [
                isle('islet1', 0.30, 0.34, 0.12),
                isle('islet2', 0.36, 0.82, 0.10),
                isle('talos', 0.53, 0.40, 0.21),
                isle('islet1', 0.60, 0.88, 0.09),
                isle('kessar', 0.83, 0.42, 0.33),
                Positioned.fill(child: CustomPaint(painter: _Route(op))),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _Route extends CustomPainter {
  _Route(this.op);
  final int op;

  @override
  void paint(Canvas canvas, Size size) {
    final pts = [
      Offset(size.width * 0.03, size.height * 0.7),
      for (final o in operations) Offset(o.x * size.width, o.y * size.height + size.height * 0.18),
    ];
    final line = Paint()
      ..color = C.foam
      ..strokeWidth = 2;
    for (var i = 1; i < pts.length; i++) {
      final done = i <= op + 1;
      final d = pts[i] - pts[i - 1], n = (d.distance / 12).ceil();
      for (var k = 0; k < n; k++) {
        if (!done && k.isOdd) continue;
        canvas.drawLine(
          pts[i - 1] + d * (k / n),
          pts[i - 1] + d * ((k + 0.75) / n),
          line..color = C.foam.withValues(alpha: done ? 0.95 : 0.5),
        );
      }
    }
    for (var i = 0; i < operations.length; i++) {
      final now = i == op, o = pts[i + 1];
      canvas.drawCircle(o, now ? 10 : 7, Paint()..color = now ? C.red : (i < op ? C.good : C.seaDark));
      canvas.drawCircle(
        o,
        now ? 10 : 7,
        Paint()
          ..color = C.foam
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      final t = TextPainter(
        text: TextSpan(
          text: operations[i].name,
          style: T.strong.copyWith(color: C.foam, shadows: const [Shadow(blurRadius: 5), Shadow(blurRadius: 3)]),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      t.paint(canvas, Offset((o.dx - t.width / 2).clamp(4, size.width - t.width - 4), o.dy + 34 > size.height ? o.dy - 32 : o.dy + 12));
    }
  }

  @override
  bool shouldRepaint(_Route old) => old.op != op;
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

/// Escena y decisión antes de cada operación.
class StoryScreen extends StatefulWidget {
  const StoryScreen({super.key, required this.campaign, required this.onDone});
  final Campaign campaign;
  final VoidCallback onDone;

  @override
  State<StoryScreen> createState() => _StoryScreenState();
}

class _StoryScreenState extends State<StoryScreen> {
  Choice? _made;

  @override
  Widget build(BuildContext context) {
    final op = operations[widget.campaign.op];
    return PaperPage(
      maxWidth: 760,
      children: [
        ChartStrip(widget.campaign.op),
        const SizedBox(height: 16),
        Text(op.place, style: T.title.copyWith(color: C.ink)),
        Text(op.date, style: T.label.copyWith(color: C.inkSoft)),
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
                  widget.campaign.choose(c);
                  _made = c;
                }),
              ),
            ),
        ] else ...[
          Text(_made!.result, style: T.body.copyWith(color: C.ink, fontSize: 19)),
          const SizedBox(height: 18),
          Standing(widget.campaign),
          const SizedBox(height: 20),
          Btn('Preparar la flota', onPaper: true, filled: true, onTap: widget.onDone),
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
        Text('Operación ${operations[c.op].name}', style: T.h2.copyWith(color: C.foam)),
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
          c.op == 0 && s.log.isEmpty
              ? 'La flota sale con todo a bordo. Después de cada combate habrá que elegir qué reponer.'
              : 'Los suministros dependen de la confianza del mando. Lo que no gastes se guarda.',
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
          child: Text('Suministros ${c.supplies}', style: T.h2.copyWith(color: C.yellow)),
        ),
        Btn('Hacerse a la mar', filled: true, onTap: widget.onSail),
      ],
    ),
  );
}

class ReportScreen extends StatelessWidget {
  const ReportScreen({
    super.key,
    required this.campaign,
    required this.report,
    required this.opName,
    required this.after,
    required this.onDone,
    this.onRetry,
  });
  final Campaign campaign;
  final Report report;
  final String opName, after;
  final VoidCallback onDone;

  /// Solo tras una derrota: vuelve al puerto como si no hubieras zarpado.
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final won = report.outcome == Outcome.victory;
    String d(int v) => v >= 0 ? '+$v' : '$v';
    return PaperPage(
      children: [
        Text(
          won
              ? 'Operación $opName cumplida'
              : (report.outcome == Outcome.retreat ? 'El Grupo Siete se retira' : 'Operación $opName fallida'),
          style: T.title.copyWith(color: won ? C.ink : C.red),
        ),
        const SizedBox(height: 12),
        if (won) ...[Text(after, style: T.body.copyWith(color: C.ink, fontSize: 18)), const SizedBox(height: 16)],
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
        Text('Mando ${d(report.mando)}   Pueblo ${d(report.pueblo)}', style: T.label.copyWith(color: C.inkSoft)),
        const SizedBox(height: 18),
        if (onRetry != null) ...[
          Btn('Repetir la operación', onPaper: true, filled: true, color: C.red, onTap: onRetry),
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
