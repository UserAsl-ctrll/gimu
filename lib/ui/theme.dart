import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Colores tomados del propio barco: papel de plano, tinta, minio y cubierta.
abstract final class C {
  static const paper = Color(0xFFDDE4E5);
  static const paperDark = Color(0xFFC6D0D3);
  static const ink = Color(0xFF13222C);
  static const inkSoft = Color(0xFF4A5C66);
  static const sea = Color(0xFF1B2257);
  static const seaDark = Color(0xFF0D1233);
  static const line = Color(0x33FFFFFF);
  static const foam = Color(0xFFE6EEF0);
  static const mute = Color(0xFF9DB3BD);
  static const red = Color(0xFFB9382C);
  static const alert = Color(0xFFD87A66);
  static const yellow = Color(0xFFE3AE3A);
  static const ally = Color(0xFFC3D3DB);
  static const good = Color(0xFF5E9E7E);

  // Mapa estratégico: azul de carta, tierra de papel y oro.
  static const navy = Color(0xFF232B62);
  static const navyDeep = Color(0xFF111740);
  static const land = Color(0xFFF2EDF3);
  static const gold = Color(0xFFD9BC7F);
  static const auria = Color(0xFF6E8FBD);
  static const vorn = Color(0xFFBF4E3E);
}

abstract final class T {
  static const _c = 'BarlowCondensed';
  static const title = TextStyle(fontFamily: _c, fontWeight: FontWeight.w700, fontSize: 40, height: 1.0);
  static const h2 = TextStyle(fontFamily: _c, fontWeight: FontWeight.w700, fontSize: 24, height: 1.05);
  static const label = TextStyle(fontFamily: _c, fontWeight: FontWeight.w500, fontSize: 16, height: 1.15);
  static const strong = TextStyle(fontFamily: _c, fontWeight: FontWeight.w700, fontSize: 17, height: 1.15);
  static const body = TextStyle(fontFamily: 'Barlow', fontSize: 16, height: 1.45);
  static const map = TextStyle(fontFamily: 'JosefinSans', fontWeight: FontWeight.w600, fontSize: 15, height: 1.1);
  static const small = TextStyle(fontFamily: 'Barlow', fontSize: 14, height: 1.35);
}

ThemeData theme() => ThemeData(
  useMaterial3: true,
  fontFamily: 'Barlow',
  colorScheme: ColorScheme.fromSeed(seedColor: C.sea, brightness: Brightness.dark),
  scaffoldBackgroundColor: C.seaDark,
);

/// Botón único del juego. [onTap] nulo = desactivado.
class Btn extends StatelessWidget {
  const Btn(
    this.label, {
    super.key,
    this.onTap,
    this.sub,
    this.icon,
    this.color,
    this.onPaper = false,
    this.filled = false,
    this.dense = false,
  });

  final String label;
  final String? sub;
  final IconData? icon;
  final VoidCallback? onTap;
  final Color? color;
  final bool onPaper, filled, dense;

  @override
  Widget build(BuildContext context) {
    final on = onTap != null;
    final base = color ?? (onPaper ? C.ink : C.foam);
    final light = ThemeData.estimateBrightnessForColor(base) == Brightness.light;
    final fg = filled ? (light ? C.ink : C.foam) : base;
    return Opacity(
      opacity: on ? 1 : 0.42,
      child: Material(
        color: filled ? base : base.withValues(alpha: 0.08),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(3),
          side: BorderSide(color: base.withValues(alpha: filled ? 1 : 0.45)),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(3),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: dense ? 38 : 46, minWidth: 44),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: dense ? 10 : 14, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: sub == null ? MainAxisAlignment.center : MainAxisAlignment.start,
                children: [
                  if (icon != null) ...[Icon(icon, size: 19, color: fg), if (label.isNotEmpty) const SizedBox(width: 7)],
                  if (label.isNotEmpty)
                    Flexible(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: sub == null ? CrossAxisAlignment.center : CrossAxisAlignment.start,
                        children: [
                          Text(
                            label,
                            style: T.strong.copyWith(color: fg),
                            textAlign: sub == null ? TextAlign.center : null,
                          ),
                          if (sub != null) Text(sub!, style: T.small.copyWith(color: fg.withValues(alpha: 0.8), fontSize: 13)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Barra de estado fina.
class Bar extends StatelessWidget {
  const Bar(this.value, {super.key, this.color = C.good, this.height = 6, this.track});
  final double value, height;
  final Color color;
  final Color? track;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: ColoredBox(
      color: track ?? C.ink.withValues(alpha: 0.18),
      child: FractionallySizedBox(
        alignment: Alignment.centerLeft,
        widthFactor: value.clamp(0, 1),
        child: ColoredBox(color: color),
      ),
    ),
  );
}

Color healthColor(double h) => h > 0.6 ? C.good : (h > 0.3 ? C.yellow : C.red);

/// Rumbo de compás, con sus tres cifras.
String bearing(double angle) => ((angle * 180 / math.pi + 90).round() % 360).toString().padLeft(3, '0');
String km(double m) => '${(m / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';
String thousands(int n) => n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => '.');
