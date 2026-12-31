import 'package:material_ui/material_ui.dart';

import 'theme.dart';

const hudBack = Color(0xE00B1030);

/// Mando cuadrado, del tamaño de un pulgar.
class HudButton extends StatelessWidget {
  const HudButton(this.label, {super.key, this.icon, this.text, this.on = false, this.size = 46, this.onTap});

  /// Lo que lee un lector de pantalla.
  final String label;
  final IconData? icon;
  final String? text;
  final bool on;
  final double size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final fg = on ? C.navyDeep : C.foam;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: on ? C.foam : hudBack,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(3),
          side: BorderSide(color: C.foam.withValues(alpha: on ? 0 : 0.14)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: size,
            width: text != null && text!.length > 3 ? null : size,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: text != null && text!.length > 3 ? 11 : 0),
              child: Center(
                widthFactor: 1,
                child: icon != null
                    ? Icon(icon, color: fg, size: size * 0.46)
                    : Text(text!, style: T.strong.copyWith(color: fg, fontSize: 16)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Reloj del juego: pausa grande y velocidad que va rotando.
class ClockPad extends StatefulWidget {
  const ClockPad({super.key, required this.speed, required this.speeds, required this.onChanged});
  final double speed;
  final List<double> speeds;
  final ValueChanged<double> onChanged;

  @override
  State<ClockPad> createState() => _ClockPadState();
}

class _ClockPadState extends State<ClockPad> {
  late double _run = widget.speed > 0 ? widget.speed : widget.speeds.first;

  @override
  void didUpdateWidget(ClockPad old) {
    super.didUpdateWidget(old);
    if (widget.speed > 0) _run = widget.speed;
  }

  @override
  Widget build(BuildContext context) {
    final stopped = widget.speed == 0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        HudButton(
          'Velocidad ${_run.round()}',
          text: '×${_run.round()}',
          onTap: () {
            setState(() => _run = widget.speeds[(widget.speeds.indexOf(_run) + 1) % widget.speeds.length]);
            if (!stopped) widget.onChanged(_run);
          },
        ),
        const SizedBox(height: 8),
        HudButton(
          stopped ? 'Reanudar' : 'Pausa',
          icon: stopped ? Icons.play_arrow : Icons.pause,
          on: stopped,
          size: 54,
          onTap: () => widget.onChanged(stopped ? _run : 0),
        ),
      ],
    );
  }
}

/// Orden grande con icono: varias se reparten el ancho de la pantalla.
class ActionTile extends StatelessWidget {
  const ActionTile(
    this.label, {
    super.key,
    required this.icon,
    this.sub,
    this.on = false,
    this.color = C.gold,
    this.filled = false,
    this.onTap,
  });
  final String label;
  final String? sub;
  final IconData icon;
  final bool on, filled;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final full = on || filled, light = ThemeData.estimateBrightnessForColor(color) == Brightness.light;
    final fg = on
        ? C.navyDeep
        : full
        ? (light ? C.navyDeep : C.foam)
        : C.foam;
    return Semantics(
      button: true,
      child: Material(
        color: onTap == null || !full ? hudBack : (on ? C.foam : color),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(3),
          side: BorderSide(color: C.foam.withValues(alpha: full && onTap != null ? 0 : 0.14)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Opacity(
            opacity: onTap == null ? 0.55 : 1,
            child: SizedBox(
              height: 58,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, color: onTap == null ? C.foam : fg, size: 18),
                    const SizedBox(height: 2),
                    FittedBox(
                      child: Text(label, style: T.strong.copyWith(color: onTap == null ? C.foam : fg, height: 1.1)),
                    ),
                    if (sub != null)
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          sub!,
                          style: T.label.copyWith(color: (onTap == null ? C.foam : fg).withValues(alpha: 0.85), fontSize: 13, height: 1.1),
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
}

/// Fila de órdenes del mismo ancho.
class TileRow extends StatelessWidget {
  const TileRow(this.tiles, {super.key});
  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 560),
    child: Row(
      children: [
        for (final (i, t) in tiles.indexed) ...[if (i > 0) const SizedBox(width: 6), Expanded(child: t)],
      ],
    ),
  );
}
