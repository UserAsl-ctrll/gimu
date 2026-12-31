import 'package:material_ui/material_ui.dart';

import 'theme.dart';

class TitleScreen extends StatelessWidget {
  const TitleScreen({super.key, this.onContinue, required this.onNew});
  final VoidCallback? onContinue;
  final VoidCallback onNew;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Container(
      decoration: const BoxDecoration(
        color: C.sea,
        image: DecorationImage(image: AssetImage('assets/world/sea.webp'), repeat: ImageRepeat.repeat, scale: 1.4),
      ),
      child: LayoutBuilder(
        builder: (_, c) {
          final wide = c.maxWidth > 700, shipW = wide ? c.maxWidth * 0.86 : c.maxWidth * 1.5;
          Widget ship(String name, double x, double w) => Align(
            alignment: Alignment(x, 0),
            child: Image.asset('assets/ships/${name}_top.webp', width: shipW * w),
          );
          return Stack(
            children: [
              Positioned(
                left: wide ? c.maxWidth * 0.2 : -c.maxWidth * 0.12,
                top: c.maxHeight * (wide ? 0.05 : 0.1),
                width: shipW,
                child: Transform.rotate(
                  angle: -0.16,
                  child: Column(
                    spacing: shipW * 0.05,
                    children: [ship('frigate', 0.5, 0.5), ship('carrier', 0, 1), ship('destroyer', -0.1, 0.62)],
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
                            'El Estrecho de Ormuz, entero y abierto. Tú das las órdenes; tus barcos saben qué hacer.',
                            style: T.body.copyWith(color: C.foam, fontSize: 18),
                          ),
                          const SizedBox(height: 22),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              if (onContinue != null) Btn('Continuar', filled: true, onTap: onContinue),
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
    ),
  );
}
