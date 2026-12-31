import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Portada: la misma imagen mientras carga y para empezar, así no hay ningún salto.
class Cover extends StatelessWidget {
  const Cover({super.key, this.progress, this.failed, this.onRetry, this.actions = const []});

  /// Lo que lleva cargado; nulo cuando ya está.
  final double? progress;
  final String? failed;
  final VoidCallback? onRetry;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: LayoutBuilder(
      builder: (_, c) {
        final wide = c.maxWidth > c.maxHeight * 1.15, low = c.maxHeight < 420;
        return Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(
              'assets/art/title.webp',
              fit: BoxFit.cover,
              alignment: wide ? const Alignment(0, -0.1) : const Alignment(0.05, 0),
              filterQuality: FilterQuality.medium,
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x99071421), Color(0x00071421), Color(0x00071421), Color(0xF2071421)],
                  stops: [0, 0.3, 0.55, 0.95],
                ),
              ),
            ),
            SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(24, low ? 12 : 38, 24, low ? 16 : 34),
                child: Column(
                  children: [
                    _Logo(size: low ? 78 : (wide ? 132 : c.maxWidth * 0.31)),
                    const Spacer(),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 340),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: failed != null
                            ? [
                                Text(failed!, textAlign: TextAlign.center, style: T.body),
                                const SizedBox(height: 14),
                                Btn('Reintentar', metal: Metal.gold, onTap: onRetry),
                              ]
                            : progress != null
                            ? [Bar(progress!, color: C.gold, height: 12)]
                            : [
                                for (final (i, a) in actions.indexed) ...[if (i > 0) const SizedBox(height: 11), a],
                              ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _Logo extends StatelessWidget {
  const _Logo({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      ShaderMask(
        shaderCallback: (r) => const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFFFFF), Color(0xFFFFE9B4), Color(0xFFE9A52B)],
          stops: [0.2, 0.55, 0.9],
        ).createShader(r),
        blendMode: BlendMode.modulate,
        child: Text(
          'GIMU',
          style: T.title.copyWith(
            fontSize: size,
            letterSpacing: size * 0.05,
            height: 0.95,
            color: Colors.white,
            shadows: const [Shadow(color: Color(0xCC071421), blurRadius: 18, offset: Offset(0, 5))],
          ),
        ),
      ),
      Text(
        'El Estrecho es tuyo',
        style: T.strong.copyWith(fontSize: size * 0.2, letterSpacing: size * 0.012, shadows: halo),
      ),
    ],
  );
}

class TitleScreen extends StatelessWidget {
  const TitleScreen({super.key, this.onContinue, required this.onNew});
  final VoidCallback? onContinue;
  final VoidCallback onNew;

  @override
  Widget build(BuildContext context) => Cover(
    actions: [
      if (onContinue != null) Btn('Continuar', metal: Metal.gold, onTap: onContinue),
      Btn(onContinue == null ? 'Tomar el mando' : 'Empezar de nuevo', metal: onContinue == null ? Metal.gold : Metal.steel, onTap: onNew),
    ],
  );
}
