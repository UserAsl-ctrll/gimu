import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Título que aparece sobre la acción y se va solo. No detiene nada ni pide tocar nada.
class TitleCard extends StatelessWidget {
  const TitleCard(this.title, {super.key, this.text, this.seconds = 6});
  final String title;
  final String? text;
  final double seconds;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: seconds),
      duration: Duration(milliseconds: (seconds * 1000).round()),
      builder: (_, t, child) => Opacity(opacity: ((t / 0.6).clamp(0, 1) * ((seconds - t) / 1.2).clamp(0, 1)).toDouble(), child: child),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  title.toUpperCase(),
                  style: T.map.copyWith(color: C.foam, fontSize: 30, letterSpacing: 5, height: 1.15, shadows: _halo),
                ),
              ),
              if (text != null) ...[
                const SizedBox(height: 10),
                Text(
                  text!,
                  textAlign: TextAlign.center,
                  style: T.body.copyWith(color: C.foam, shadows: _halo),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );

  static const _halo = [Shadow(color: Color(0xE6080B22), blurRadius: 14), Shadow(color: Color(0xCC080B22), blurRadius: 4)];
}
