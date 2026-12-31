import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'sim/theater.dart';
import 'ui/images.dart';
import 'ui/theme.dart';
import 'ui/title_screen.dart';
import 'ui/world_screen.dart';
import 'world/guide.dart';
import 'world/world.dart';

void main() {
  setUrlStrategy(null); // un juego no necesita tocar la URL
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const GimuApp());
}

class GimuApp extends StatelessWidget {
  const GimuApp({super.key});

  @override
  Widget build(BuildContext context) =>
      MaterialApp(title: 'GIMU', debugShowCheckedModeBanner: false, theme: theme(), home: const GameFlow());
}

/// Guarda la partida en el dispositivo. Si no hay almacenamiento, se juega igual.
class SaveStore {
  static const _key = 'gimu.world';

  static Future<World?> load(Theater map) async {
    try {
      return World.decode(map, (await SharedPreferences.getInstance()).getString(_key));
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(World w) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_key, w.encode());
    } catch (_) {}
  }
}

/// Título y mundo. No hay más pantallas: todo lo demás ocurre dentro.
class GameFlow extends StatefulWidget {
  const GameFlow({super.key});

  @override
  State<GameFlow> createState() => _GameFlowState();
}

class _GameFlowState extends State<GameFlow> {
  GameImages? _images;
  double _progress = 0;
  World? _saved, _world;
  String? _failed;
  late Theater _map;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _failed = null);
    try {
      final map = Theater(jsonDecode(await rootBundle.loadString(Theater.asset))), saved = await SaveStore.load(map);
      final images = await GameImages.load((p) {
        if (mounted) setState(() => _progress = p);
      });
      await images.loadMap(map.image);
      if (!mounted) return;
      await warm(context);
      if (!mounted) return;
      setState(() {
        _map = map;
        _saved = saved;
        _images = images;
      });
    } catch (e) {
      // Nunca una pantalla de carga muda: se dice y se puede reintentar.
      debugPrint('Carga: $e');
      if (mounted) setState(() => _failed = 'No se han podido descargar los datos del juego. Revisa la conexión.');
    }
  }

  void _play(World w) => setState(() => _world = w);

  @override
  Widget build(BuildContext context) {
    if (_images == null) {
      return Cover(progress: _progress, failed: _failed, onRetry: _load);
    }
    final w = _world;
    if (w == null) {
      return TitleScreen(
        onContinue: _saved == null ? null : () => _play(_saved!),
        onNew: () {
          final w = World(_map, seed: DateTime.now().millisecondsSinceEpoch & 0xffffff);
          Guide.begin(w);
          _play(w);
        },
      );
    }
    return WorldScreen(world: w, images: _images!, onSave: () => SaveStore.save(w));
  }
}
