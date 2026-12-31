import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Colores con un solo significado cada uno. El oro es siempre «esto es lo que toca ahora».
abstract final class C {
  static const ink = Color(0xFF0B1826);
  static const foam = Color(0xFFF1F6F8);
  static const mute = Color(0xFFA9BECC);

  // Mar y carta.
  static const sea = Color(0xFF164472), seaDark = Color(0xFF071421);
  static const navy = Color(0xFF173B69), navyDeep = Color(0xFF0A1C31);
  static const land = Color(0xFFF2EDF3);

  // Quién es quién: azul propio, rojo hostil, amarillo sin identificar, gris neutral. Siempre con su forma.
  static const own = Color(0xFF63BDF0), ownFill = Color(0xFF1F78B8);
  static const foe = Color(0xFFFF7C68), foeFill = Color(0xFFC93A28);
  static const doubt = Color(0xFFFFCB52);
  static const civil = Color(0xFFC6CCC6);

  // Estado.
  static const gold = Color(0xFFF4C452), goldDeep = Color(0xFFB9771A);
  static const good = Color(0xFF63D297), warn = Color(0xFFFFB648), bad = Color(0xFFFF6B57);
  static const line = Color(0x2EFFFFFF);
}

abstract final class T {
  static const _c = 'BarlowCondensed';
  static const title = TextStyle(fontFamily: _c, fontWeight: FontWeight.w700, fontSize: 40, height: 1.0, color: C.foam);
  static const h2 = TextStyle(fontFamily: _c, fontWeight: FontWeight.w700, fontSize: 26, height: 1.0, color: C.foam);
  static const strong = TextStyle(fontFamily: _c, fontWeight: FontWeight.w700, fontSize: 18, height: 1.1, color: C.foam);
  static const label = TextStyle(fontFamily: _c, fontWeight: FontWeight.w500, fontSize: 16, height: 1.15, color: C.mute);
  static const body = TextStyle(fontFamily: 'Barlow', fontSize: 15.5, height: 1.38, color: C.foam);
  static const map = TextStyle(fontFamily: 'JosefinSans', fontWeight: FontWeight.w600, fontSize: 15, height: 1.1);
}

const halo = [Shadow(color: Color(0xE6040C16), blurRadius: 8), Shadow(color: Color(0xE6040C16), blurRadius: 3)];

ThemeData theme() => ThemeData(
  useMaterial3: true,
  fontFamily: 'Barlow',
  colorScheme: ColorScheme.fromSeed(seedColor: C.sea, brightness: Brightness.dark),
  scaffoldBackgroundColor: C.seaDark,
);

// ------------------------------------------------------------------ materiales

/// De qué está hecha una pieza. [gold] es para una sola cosa en pantalla.
enum Metal {
  /// Panel sobre el mapa.
  hull(Color(0xF22C4663), Color(0xF5142539), Color(0x8CB9D6E8), Color(0xFF060E18)),

  /// Botón.
  steel(Color(0xFF4E7599), Color(0xFF27435F), Color(0xB3CBE4F3), Color(0xFF0D1C2C)),
  gold(Color(0xFFFFE091), Color(0xFFE9A52B), Color(0xFFFFF3CC), Color(0xFF7E4C0C)),
  red(Color(0xFFF0705A), Color(0xFFB03020), Color(0xCCFFC9BE), Color(0xFF4E110A)),

  /// Hueco: lo que no se puede tocar, o el fondo de una lista.
  well(Color(0x8C06101C), Color(0x7306101C), Color(0x33B9D6E8), Color(0x00000000));

  const Metal(this.top, this.bottom, this.edge, this.lip);
  final Color top, bottom, edge, lip;

  Color get ink => this == gold ? const Color(0xFF2B1A03) : C.foam;
}

/// Chapa con las esquinas cortadas, luz en el canto de arriba, y sombra. Todo lo que hay sobre el mapa es una de estas.
class Plate extends StatelessWidget {
  const Plate({
    super.key,
    this.metal = Metal.hull,
    this.cut = 9,
    this.lip = 0,
    this.padding = EdgeInsets.zero,
    this.edge,
    required this.child,
  });
  final Metal metal;

  /// Tamaño del corte, y grosor del canto de abajo: lo que se hunde al pulsar.
  final double cut, lip;
  final EdgeInsets padding;
  final Color? edge;
  final Widget child;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _PlatePainter(metal, cut, lip, edge ?? metal.edge),
    child: Padding(
      padding: EdgeInsets.only(bottom: lip),
      child: ClipPath(
        clipper: _Cut(cut),
        child: Padding(padding: padding, child: child),
      ),
    ),
  );

  static Path outline(Rect r, double c) => Path()
    ..addPolygon([
      Offset(r.left + c, r.top),
      Offset(r.right - c * 0.35, r.top),
      Offset(r.right, r.top + c * 0.35),
      Offset(r.right, r.bottom - c),
      Offset(r.right - c, r.bottom),
      Offset(r.left + c * 0.35, r.bottom),
      Offset(r.left, r.bottom - c * 0.35),
      Offset(r.left, r.top + c),
    ], true);
}

class _Cut extends CustomClipper<Path> {
  const _Cut(this.cut);
  final double cut;

  @override
  Path getClip(Size size) => Plate.outline(Offset.zero & size, cut);

  @override
  bool shouldReclip(_Cut old) => old.cut != cut;
}

class _PlatePainter extends CustomPainter {
  const _PlatePainter(this.m, this.cut, this.lip, this.edge);
  final Metal m;
  final double cut, lip;
  final Color edge;

  @override
  void paint(Canvas canvas, Size size) {
    final face = Rect.fromLTWH(0, 0, size.width, size.height - lip), p = Plate.outline(face, cut);
    if (m != Metal.well) {
      canvas.drawPath(
        Plate.outline(Offset.zero & size, cut).shift(const Offset(0, 3)),
        Paint()
          ..color = const Color(0x7A020810)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
    }
    if (lip > 0) canvas.drawPath(Plate.outline(Offset.zero & size, cut), Paint()..color = m.lip);
    canvas.drawPath(
      p,
      Paint()
        ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [m.top, m.bottom]).createShader(face),
    );
    canvas
      ..save()
      ..clipPath(p);
    // Luz en el canto de arriba, y un reflejo que cruza la chapa.
    if (m != Metal.well) {
      canvas.drawRect(Rect.fromLTWH(0, 0, face.width, 1.6), Paint()..color = edge);
      final sheen = m == Metal.hull ? 0.05 : 0.16;
      canvas.drawRect(
        Rect.fromLTWH(0, 0, face.width, face.height * 0.48),
        Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: sheen),
      );
    }
    canvas.restore();
    canvas.drawPath(
      p,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = edge,
    );
  }

  @override
  bool shouldRepaint(_PlatePainter old) => old.m != m || old.edge != edge || old.lip != lip || old.cut != cut;
}

/// Algo que se pulsa: se hunde en el mismo instante en que se toca.
class Press extends StatefulWidget {
  const Press({super.key, required this.label, required this.onTap, required this.builder});
  final String label;
  final VoidCallback? onTap;

  /// Recibe lo hundido que está, de 0 a 1.
  final Widget Function(double down) builder;

  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> {
  bool _down = false;

  void _set(bool v) {
    if (mounted && _down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: widget.onTap != null,
    label: widget.label,
    onTap: widget.onTap,
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap == null ? null : (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      onTap: widget.onTap,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: _down ? 1 : 0),
        duration: Duration(milliseconds: _down ? 50 : 140),
        curve: _down ? Curves.easeOut : Curves.easeOutBack,
        builder: (_, v, _) => Transform.scale(scale: 1 - 0.03 * v, child: widget.builder(v.clamp(0, 1))),
      ),
    ),
  );
}

/// Botón con texto. Un solo [Metal.gold] a la vez: lo que toca ahora.
class Btn extends StatelessWidget {
  const Btn(this.label, {super.key, this.onTap, this.sub, this.icon, this.metal = Metal.steel, this.dense = false});
  final String label;
  final String? sub;
  final IconData? icon;
  final VoidCallback? onTap;
  final Metal metal;
  final bool dense;

  static const _lip = 4.0;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: onTap == null ? 0.45 : 1,
    child: Press(
      label: label,
      onTap: onTap,
      builder: (d) => Padding(
        padding: EdgeInsets.only(top: d * (_lip - 1)),
        child: Plate(
          metal: metal,
          lip: _lip - d * (_lip - 1),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: dense ? 42 : 52, minWidth: 48),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: dense ? 14 : 18, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[Icon(icon, size: dense ? 20 : 26, color: metal.ink), const SizedBox(width: 9)],
                  Flexible(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: icon == null ? CrossAxisAlignment.center : CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          textAlign: icon == null ? TextAlign.center : null,
                          style: T.strong.copyWith(color: metal.ink, fontSize: dense ? 17 : 20),
                        ),
                        if (sub != null)
                          Text(
                            sub!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: T.label.copyWith(color: metal.ink.withValues(alpha: 0.78), fontSize: 14.5),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Mando con icono, del tamaño de un pulgar. [badge] cuenta algo que espera.
class Knob extends StatelessWidget {
  const Knob(
    this.label, {
    super.key,
    this.icon,
    this.text,
    this.caption,
    this.metal = Metal.steel,
    this.size = 52,
    this.badge = 0,
    this.edge,
    this.onTap,
  });

  /// Lo que lee un lector de pantalla.
  final String label;
  final IconData? icon;
  final String? text, caption;
  final Metal metal;
  final double size;
  final int badge;
  final Color? edge;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Press(
    label: label,
    onTap: onTap,
    builder: (d) => Stack(
      clipBehavior: Clip.none,
      children: [
        Padding(
          padding: EdgeInsets.only(top: d * 3),
          child: Opacity(
            opacity: onTap == null ? 0.6 : 1,
            child: Plate(
              metal: metal,
              lip: 4 - d * 3,
              edge: edge,
              child: SizedBox(
                width: size,
                height: size + (caption == null ? 0 : 10),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (icon != null)
                      Icon(icon, color: metal.ink, size: size * (caption == null ? 0.56 : 0.5))
                    else
                      Text(
                        text!,
                        style: T.strong.copyWith(color: metal.ink, fontSize: size * 0.38),
                      ),
                    if (caption != null) ...[
                      const SizedBox(height: 2),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(caption!, style: T.strong.copyWith(color: metal.ink, fontSize: 14.5)),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        if (badge > 0)
          Positioned(
            right: -4,
            top: -5,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: C.bad,
                shape: BoxShape.circle,
                border: Border.all(color: C.ink, width: 2),
              ),
              child: SizedBox(
                width: 23,
                height: 23,
                child: Center(
                  child: Text('$badge', style: T.strong.copyWith(fontSize: 14, color: Colors.white, height: 1)),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

// --------------------------------------------------------------------- estado

/// Barra gruesa y con relieve. Al bajar deja un rastro claro que la alcanza un instante después.
class Bar extends StatelessWidget {
  const Bar(this.value, {super.key, this.color = C.good, this.height = 9, this.parts = 1});
  final double value, height;
  final Color color;

  /// Divisiones, para contar de un vistazo.
  final int parts;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: value.clamp(0, 1)),
    duration: const Duration(milliseconds: 650),
    curve: Curves.easeInCubic,
    builder: (_, ghost, _) =>
        CustomPaint(painter: _BarPainter(value.clamp(0, 1), math.max(ghost, value), color, parts), size: Size(double.infinity, height)),
  );
}

class _BarPainter extends CustomPainter {
  const _BarPainter(this.v, this.ghost, this.color, this.parts);
  final double v, ghost;
  final Color color;
  final int parts;

  @override
  void paint(Canvas canvas, Size s) => paintBar(canvas, Offset.zero & s, v, ghost, color, parts: parts);

  @override
  bool shouldRepaint(_BarPainter old) => old.v != v || old.ghost != ghost || old.color != color;
}

/// La misma barra en una ficha y sobre el mapa.
void paintBar(Canvas canvas, Rect r, double v, double ghost, Color color, {int parts = 1}) {
  canvas.drawRect(r.inflate(1), Paint()..color = const Color(0xE6040B14));
  if (ghost > v) {
    canvas.drawRect(Rect.fromLTWH(r.left + r.width * v, r.top, r.width * (ghost - v), r.height), Paint()..color = const Color(0xE6FFF1E0));
  }
  final fill = Rect.fromLTWH(r.left, r.top, r.width * v, r.height);
  canvas
    ..drawRect(fill, Paint()..color = color)
    ..drawRect(Rect.fromLTWH(r.left, r.top, fill.width, r.height * 0.42), Paint()..color = const Color(0x4DFFFFFF));
  for (var i = 1; i < parts; i++) {
    canvas.drawRect(Rect.fromLTWH(r.left + r.width * i / parts - 0.6, r.top, 1.2, r.height), Paint()..color = const Color(0xE6040B14));
  }
}

Color healthColor(double h) => h > 0.6 ? C.good : (h > 0.3 ? C.warn : C.bad);

/// Icono y cifra: lo que en otro sitio sería una frase.
class Fact extends StatelessWidget {
  const Fact(this.icon, this.text, {super.key, this.color = C.foam, this.tint = C.gold, this.size = 17});
  final IconData icon;
  final String text;
  final Color color, tint;
  final double size;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: size * 1.25, color: tint),
      SizedBox(width: size * 0.32),
      Text(
        text,
        style: T.strong.copyWith(color: color, fontSize: size),
      ),
    ],
  );
}

String km(double m) => '${(m / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';
String thousands(int n) => n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => '.');

/// Horas y minutos, como se dirían.
String span(double h) => h < 1 ? '${(h * 60).round()} min' : '${h.floor()} h ${((h % 1) * 60).floor().toString().padLeft(2, '0')}';
