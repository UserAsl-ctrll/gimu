import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import '../sim/specs.dart';

/// Imágenes decodificadas para el lienzo táctico.
class GameImages {
  GameImages._(this._map, this.puff);

  final Map<String, ui.Image> _map;

  /// Mancha suave blanca: humo, fuego y espuma se tiñen a partir de ella.
  final ui.Image puff;

  ui.Image operator [](String path) => _map[path]!;

  static final paths = [
    for (final c in shipClasses) c.topImage,
    'assets/ships/jet_top.webp',
    'assets/ships/heli_top.webp',
    for (final w in ['sea', 'glint', 'kessar', 'talos', 'islet1', 'islet2']) 'assets/world/$w.webp',
  ];

  static Future<GameImages> load(void Function(double) progress) async {
    final map = <String, ui.Image>{};
    await Future.wait([
      for (final p in paths)
        () async {
          final data = await rootBundle.load(p);
          final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
          map[p] = (await codec.getNextFrame()).image;
          progress(map.length / paths.length);
        }(),
    ]);
    final rec = ui.PictureRecorder();
    ui.Canvas(rec).drawCircle(
      const ui.Offset(32, 32),
      32,
      ui.Paint()
        ..shader = ui.Gradient.radial(
          const ui.Offset(32, 32),
          32,
          const [ui.Color(0xFFFFFFFF), ui.Color(0x99FFFFFF), ui.Color(0x00FFFFFF)],
          const [0, 0.45, 1],
        ),
    );
    return GameImages._(map, await rec.endRecording().toImage(64, 64));
  }
}
