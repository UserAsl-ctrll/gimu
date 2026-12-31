import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'campaign/campaign.dart';
import 'campaign/war.dart';
import 'sim/battle.dart';
import 'sim/theater.dart';
import 'ui/battle_screen.dart';
import 'ui/campaign_screens.dart';
import 'ui/images.dart';
import 'ui/theme.dart';
import 'ui/war_screen.dart';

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

enum _Stage { title, intro, story, war, port, battle, report, ending }

/// Guarda la partida en el dispositivo. Si no hay almacenamiento, se juega igual.
class SaveStore {
  static const _key = 'gimu.campaign';

  static Future<Campaign?> load(Theater map) async {
    try {
      return Campaign.decode(map, (await SharedPreferences.getInstance()).getString(_key));
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(Campaign? c) async {
    try {
      final p = await SharedPreferences.getInstance();
      c == null ? await p.remove(_key) : await p.setString(_key, c.encode());
    } catch (_) {}
  }
}

/// Recorrido: título → escena y decisión → mapa ⇄ puerto, combate e informe → final.
class GameFlow extends StatefulWidget {
  const GameFlow({super.key});

  @override
  State<GameFlow> createState() => _GameFlowState();
}

class _GameFlowState extends State<GameFlow> {
  GameImages? _images;
  double _progress = 0;
  Campaign? _saved;
  String? _failed;
  late Theater _map;
  late Campaign _c;
  _Stage _stage = _Stage.title;
  Report? _report;
  int _chapter = 0;
  Contact? _contact;
  Battle? _battle;

  /// Partida justo antes del combate, para poder repetirlo si se pierde.
  String? _beforeFight;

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
      await images.loadArt(map.image, background: C.navy);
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

  void _go(_Stage s) {
    SaveStore.save(_c);
    setState(() {
      _stage = s;
      if (s == _Stage.story) _chapter = _c.chapter!;
    });
  }

  _Stage get _resume => _c.finished ? _Stage.ending : (_c.chapter != null ? _Stage.story : _Stage.war);

  /// Del mapa al combate, pasando por la decisión que toque.
  Future<void> _fight(Contact k) async {
    _contact = k;
    if (_c.chapter != null) return _go(_Stage.story);
    _beforeFight = _c.encode();
    final b = _c.startBattle(k);
    // El terreno se carga mientras la cámara baja sobre las flotas.
    try {
      await (_images!.loadGround(b.ground!), Future<void>.delayed(const Duration(milliseconds: 900))).wait;
    } catch (e) {
      debugPrint('Terreno: $e'); // sin la costa dibujada se puede combatir igual
    }
    if (!mounted) return;
    _battle = b;
    _go(_Stage.battle);
  }

  void _end(Battle b) {
    if (b.outcome == Outcome.retreat && !b.engaged) {
      // Nadie os vio: se pasa de largo y la guerra sigue.
      _c.war.pass();
      _contact = null;
      return _go(_resume);
    }
    _report = _c.finish(_contact!, b);
    _contact = null;
    _go(_Stage.report);
  }

  @override
  Widget build(BuildContext context) {
    if (_images == null) {
      return Scaffold(
        body: Center(
          child: SizedBox(
            width: 220,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('GIMU', style: T.title.copyWith(fontSize: 64, color: C.foam)),
                const SizedBox(height: 12),
                Bar(_progress, color: C.foam, track: C.line),
                if (_failed case final f?) ...[
                  const SizedBox(height: 16),
                  Text(
                    f,
                    textAlign: TextAlign.center,
                    style: T.body.copyWith(color: C.foam),
                  ),
                  const SizedBox(height: 12),
                  Btn('Reintentar', filled: true, onTap: _load),
                ],
              ],
            ),
          ),
        ),
      );
    }
    // Del mapa al combate se funde sin corte: es la misma mar vista más de cerca.
    return AnimatedSwitcher(
      duration: Duration(milliseconds: _stage == _Stage.battle ? 700 : 260),
      layoutBuilder: (now, before) => Stack(fit: StackFit.expand, children: [...before, ?now]),
      child: KeyedSubtree(key: ValueKey((_stage, _chapter)), child: _screen()),
    );
  }

  Widget _screen() {
    return switch (_stage) {
      _Stage.title => TitleScreen(
        onContinue: _saved == null
            ? null
            : () {
                _c = _saved!;
                _go(_resume);
              },
        onNew: () {
          _c = Campaign(_map);
          _go(_Stage.intro);
        },
      ),
      _Stage.intro => IntroScreen(onDone: () => _go(_Stage.story)),
      _Stage.story => StoryScreen(
        key: ValueKey(_chapter),
        campaign: _c,
        chapter: _chapter,
        onDone: () => _contact == null ? _go(_resume) : _fight(_contact!),
      ),
      _Stage.war => WarScreen(
        campaign: _c,
        images: _images!,
        onPort: () => _go(_Stage.port),
        onFight: _fight,
        onChapter: () => _go(_resume),
        onSave: () => SaveStore.save(_c),
      ),
      _Stage.port => PortScreen(
        campaign: _c,
        onSail: () {
          _c.leavePort();
          _go(_resume);
        },
        onChanged: () => SaveStore.save(_c),
      ),
      _Stage.battle => BattleScreen(campaign: _c, battle: _battle!, brief: _c.briefOf(_contact!), images: _images!, onEnd: _end),
      _Stage.report => ReportScreen(
        campaign: _c,
        report: _report!,
        onDone: () => _go(_resume),
        onRetry: _beforeFight == null || _report!.outcome != Outcome.defeat
            ? null
            : () {
                _c = Campaign.decode(_map, _beforeFight)!..flags.addAll(_c.flags.where((f) => f == BattleScreenState.taught));
                // Tiempo para cambiar de rumbo antes de volver a encontrarse.
                _c.war.quietUntil = _c.war.hours + 2;
                _go(_resume);
              },
      ),
      _Stage.ending => EndingScreen(
        campaign: _c,
        ending: _c.ending,
        onDone: () {
          SaveStore.save(null);
          setState(() {
            _saved = null;
            _stage = _Stage.title;
          });
        },
      ),
    };
  }
}
