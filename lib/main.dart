import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'campaign/campaign.dart';
import 'campaign/story.dart';
import 'sim/battle.dart';
import 'ui/battle_screen.dart';
import 'ui/campaign_screens.dart';
import 'ui/images.dart';
import 'ui/theme.dart';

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

enum _Stage { title, intro, story, port, battle, report, ending }

/// Guarda la partida en el dispositivo. Si no hay almacenamiento, se juega igual.
class SaveStore {
  static const _key = 'gimu.campaign';

  static Future<Campaign?> load() async {
    try {
      return Campaign.decode((await SharedPreferences.getInstance()).getString(_key));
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

/// Recorrido: título → escena y decisión → puerto → combate → informe → … → final.
class GameFlow extends StatefulWidget {
  const GameFlow({super.key});

  @override
  State<GameFlow> createState() => _GameFlowState();
}

class _GameFlowState extends State<GameFlow> {
  GameImages? _images;
  double _progress = 0;
  Campaign? _saved;
  Campaign _c = Campaign();
  _Stage _stage = _Stage.title;
  Report? _report;
  int _reportOp = 0;

  /// Partida justo antes de zarpar, para poder repetir una operación perdida.
  String? _beforeSailing;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final saved = await SaveStore.load();
    final images = await GameImages.load((p) {
      if (mounted) setState(() => _progress = p);
    });
    if (!mounted) return;
    setState(() {
      _saved = saved;
      _images = images;
    });
  }

  void _go(_Stage s) {
    SaveStore.save(_c);
    setState(() => _stage = s);
  }

  _Stage get _resume => _c.finished || _c.over ? _Stage.ending : (_c.decided ? _Stage.port : _Stage.story);

  void _end(Battle b) {
    _reportOp = _c.op;
    _report = _c.finish(b);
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
              ],
            ),
          ),
        ),
      );
    }
    return switch (_stage) {
      _Stage.title => TitleScreen(
        onContinue: _saved == null
            ? null
            : () {
                _c = _saved!;
                _go(_resume);
              },
        onNew: () {
          _c = Campaign();
          _go(_Stage.intro);
        },
      ),
      _Stage.intro => IntroScreen(onDone: () => _go(_Stage.story)),
      _Stage.story => StoryScreen(key: ValueKey(_c.op), campaign: _c, onDone: () => _go(_Stage.port)),
      _Stage.port => PortScreen(
        campaign: _c,
        onSail: () {
          _beforeSailing = _c.encode();
          _go(_Stage.battle);
        },
        onChanged: () => SaveStore.save(_c),
      ),
      _Stage.battle => BattleScreen(campaign: _c, images: _images!, onEnd: _end),
      _Stage.report => ReportScreen(
        campaign: _c,
        report: _report!,
        opName: operations[_reportOp].name,
        after: operations[_reportOp].after,
        onDone: () => _go(_resume),
        onRetry: _beforeSailing == null || _report!.outcome != Outcome.defeat
            ? null
            : () {
                _c = Campaign.decode(_beforeSailing)!;
                _go(_Stage.port);
              },
      ),
      _Stage.ending => EndingScreen(
        campaign: _c,
        ending: _c.over ? defeatText : _c.ending,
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
