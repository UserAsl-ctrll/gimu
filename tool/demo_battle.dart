// Combate ya empezado, para revisar el aspecto: flutter run -t tool/demo_battle.dart
import 'package:gimu/campaign/campaign.dart';
import 'package:gimu/sim/scenario.dart';
import 'package:gimu/sim/specs.dart';
import 'package:gimu/sim/units.dart';
import 'package:gimu/sim/v2.dart';
import 'package:gimu/ui/battle_screen.dart';
import 'package:gimu/ui/images.dart';
import 'package:gimu/ui/theme.dart';
import 'package:material_ui/material_ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final img = await GameImages.load((_) {});
  final key = GlobalKey<BattleScreenState>();
  runApp(
    MaterialApp(
      theme: theme(),
      debugShowCheckedModeBanner: false,
      home: BattleScreen(key: key, campaign: Campaign(op: 2, decided: true), images: img, onEnd: (_) {}, seed: 4),
    ),
  );
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final s = key.currentState!, b = s.battle;
    final own = b.fleet(Side.auria).toList();
    final foes = b.fleet(Side.vorn).toList();
    deploy(own, const V2(4850, 3250));
    own[1].radarOn = true;
    for (final o in own) {
      b.orderMove(o, o.pos + const V2(900, 150));
      o.speed = 25;
    }
    own[2]
      ..fire = 0.5
      ..hull = 55
      ..systems[ShipSystem.weapons] = 0.3;
    foes[0].pos = const V2(6900, 3900);
    foes[1].pos = const V2(6200, 3400);
    b.launch(own[0], FlightTask.patrol, const V2(5600, 3300));
    b.advance(4);
    b.fireTogether(foes[1], {own[1]: 6, own[2]: 4});
    s.cam
      ..center = const V2(5650, 3250)
      ..zoom = MediaQuery.sizeOf(key.currentContext!).width < 760 ? 0.33 : 0.62;
    s.sel.inspected = Uri.base.queryParameters['card'] == 'foe' ? foes[1] : own[2];
  });
}
