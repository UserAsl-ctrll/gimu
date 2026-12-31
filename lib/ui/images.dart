import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart' hide Color;

import '../sim/specs.dart';
import 'cards.dart';
import 'people.dart';
import 'sprites.dart';
import 'theme.dart';
import 'vector_art.dart';

/// Del azul añil de la carta al del océano. La tierra, que es casi blanca, no cambia.
const ocean = ui.ColorFilter.matrix([
  1.2, 0, -0.2, 0, 0, //
  -0.25, 1, 0.25, 0, 0,
  -0.1, 0, 1.1, 0, 0,
  0, 0, 0, 1, 0,
]);

ui.Color dyeOcean(ui.Color c) {
  final d = c.b - c.r;
  double k(double v) => v.clamp(0, 1).toDouble();
  return ui.Color.from(alpha: c.a, red: k(c.r - 0.2 * d), green: k(c.g + 0.25 * d), blue: k(c.b + 0.1 * d));
}

/// Pide de antemano retratos e ilustraciones: una ficha que se abre con huecos parece rota.
Future<void> warm(BuildContext context) => Future.wait([
  for (final p in [...allFaces, for (final c in shipClasses) c.heroImage])
    precacheImage(AssetImage(p), context, onError: (e, _) => debugPrint('Sin $p: $e')),
]);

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
    'assets/world/depth.webp',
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
    final rec = ui.PictureRecorder(), c = ui.Canvas(rec)..drawImage(im, ui.Offset.zero, ui.Paint()..colorFilter = ocean);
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
      _art[path] = VectorArt(await _vectors(path), dye: dyeOcean);
    } catch (e) {
      debugPrint('Sin detalle de cerca para $path: $e');
    }
  }

  static Future<ByteData> _vectors(String path) async =>
      ByteData.sublistView(base64Decode(jsonDecode(await rootBundle.loadString(path.replaceFirst('.webp', '.vec.json'), cache: false))));

  /// Vista desde el agua, de la carta solo queda la tierra, con sus curvas de nivel.
  static const _bands = [Color(0xFF3A6C98), Color(0xFF32608A), Color(0xFF2A547B), Color(0xFF22476B)];

  /// La carta, de papel para verla de lejos y con la costa en azul, como las ciudades, para verla desde el agua.
  VectorArt? chart, coast;
  Future<void> loadMap(String path) async {
    _map[path] = await decode(path);
    try {
      final d = await _vectors(path);
      chart = VectorArt(d, background: C.navy, dye: dyeOcean);
      coast = VectorArt(d, dye: (_) => const Color(0xFF43779F), relief: _bands);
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
