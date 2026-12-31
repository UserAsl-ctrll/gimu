import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../sim/specs.dart';
import 'sprites.dart';
import 'theme.dart';
import 'vector_art.dart';

/// Imágenes decodificadas para el lienzo táctico.
class GameImages {
  GameImages._(this._map, this._sprites, this.puff);

  final Map<String, ui.Image> _map;
  final Map<String, Sprite> _sprites;

  /// Mancha suave blanca: humo, fuego y espuma se tiñen a partir de ella.
  final ui.Image puff;

  ui.Image operator [](String path) => _map[path]!;

  bool has(String path) => _map.containsKey(path);

  /// Barco o aeronave vistos desde arriba.
  Sprite sprite(String path) => _sprites[path]!;

  static final paths = [
    for (final c in shipClasses) c.topImage,
    'assets/ships/jet_top.webp',
    'assets/ships/heli_top.webp',
    'assets/world/sea.webp',
    'assets/world/glint.webp',
    'assets/world/wake.webp',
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
  final Set<String> _asked = {};

  /// Dibujo en vectores de [path], para verlo de cerca. Nulo mientras no llegue: vale con la imagen.
  VectorArt? art(String path) => _art[path];

  /// Lo pide si aún no lo tiene. Es un lujo, no un requisito: si falla, se avisa en la consola y el juego sigue.
  Future<void> loadArt(String path) async {
    if (!_asked.add(path)) return;
    try {
      _art[path] = VectorArt(await _vectors(path));
    } catch (e) {
      debugPrint('Sin detalle de cerca para $path: $e');
    }
  }

  static Future<ByteData> _vectors(String path) async =>
      ByteData.sublistView(base64Decode(jsonDecode(await rootBundle.loadString(path.replaceFirst('.webp', '.vec.json'), cache: false))));

  /// Vista desde el agua, de la carta solo queda la tierra, con sus curvas de nivel.
  static const _bands = [Color(0xFF364288), Color(0xFF303B7C), Color(0xFF29336C), Color(0xFF222B5E)];

  /// La carta, de papel para verla de lejos y con la costa en azul, como las ciudades, para verla desde el agua.
  VectorArt? chart, coast;
  Future<void> loadMap(String path) async {
    _map[path] = await decode(path);
    try {
      final d = await _vectors(path);
      chart = VectorArt(d, background: C.navy);
      coast = VectorArt(d, dye: (_) => const Color(0xFF3D4A94), relief: _bands);
    } catch (e) {
      debugPrint('Sin detalle de cerca para la carta: $e');
    }
  }

  static Future<GameImages> load(void Function(double) progress) async {
    final map = <String, ui.Image>{}, sprites = <String, Sprite>{};
    await Future.wait([
      for (final p in paths)
        () async {
          final im = await decode(p);
          p.endsWith('_top.webp') ? sprites[p] = await Sprite.of(im) : map[p] = im;
          progress((map.length + sprites.length) / paths.length);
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
    return GameImages._(map, sprites, await rec.endRecording().toImage(64, 64));
  }
}
