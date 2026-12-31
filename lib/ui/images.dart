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
    'assets/world/sea.webp',
    'assets/world/glint.webp',
  ];

  static Future<ui.Image> decode(String path, {int? width}) async {
    final data = await rootBundle.load(path);
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List(), targetWidth: width);
    return (await codec.getNextFrame()).image;
  }

  String? _ground;

  /// Terreno del combate: es grande, así que solo hay uno en memoria.
  Future<void> loadGround(String path) async {
    if (_ground == path) return;
    final next = await decode(path);
    _map.remove(_ground)?.dispose();
    _map[path] = next;
    _ground = path;
  }

  static Future<GameImages> load(void Function(double) progress) async {
    final map = <String, ui.Image>{};
    await Future.wait([
      for (final p in paths)
        () async {
          map[p] = await decode(p);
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
