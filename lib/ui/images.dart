import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import '../sim/specs.dart';
import 'sprites.dart';
import 'vector_art.dart';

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

  /// Como [decode], con los bordes desvanecidos: la ciudad se funde con el mapa.
  static Future<ui.Image> soft(String path, {required int width}) async {
    final im = await decode(path, width: width), w = im.width.toDouble(), h = im.height.toDouble();
    final rec = ui.PictureRecorder(), c = ui.Canvas(rec)..drawImage(im, ui.Offset.zero, ui.Paint());
    for (final to in [ui.Offset(w, 0), ui.Offset(0, h)]) {
      c.drawRect(
        ui.Rect.fromLTWH(0, 0, w, h),
        ui.Paint()
          ..blendMode = ui.BlendMode.dstIn
          ..shader = ui.Gradient.linear(
            ui.Offset.zero,
            to,
            const [ui.Color(0x00000000), ui.Color(0xFF000000), ui.Color(0xFF000000), ui.Color(0x00000000)],
            const [0, 0.14, 0.86, 1],
          ),
      );
    }
    final out = await rec.endRecording().toImage(im.width, im.height);
    im.dispose();
    return out;
  }

  final Map<String, VectorArt> _art = {};

  /// El mismo dibujo que la imagen [path], en vectores, para verlo de cerca.
  VectorArt art(String path) => _art[path]!;

  Future<void> loadArt(String path, {ui.Color? background}) async =>
      _art[path] ??= VectorArt(await rootBundle.load(path.replaceFirst('.webp', '.vec')), background: background);

  String? _ground;

  /// Terreno del combate: es grande, así que solo hay uno en memoria.
  Future<void> loadGround(String path) async {
    if (_ground == path) return;
    final (next, _) = await (decode(path), loadArt(path)).wait;
    _map.remove(_ground)?.dispose();
    _art.remove(_ground)?.dispose();
    _map[path] = next;
    _ground = path;
  }

  static Future<GameImages> load(void Function(double) progress) async {
    final map = <String, ui.Image>{};
    await Future.wait([
      for (final p in paths)
        () async {
          final im = await decode(p);
          map[p] = p.endsWith('_top.webp') ? await Sprites.light(im) : im;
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
