// Combate ya empezado, para revisar el aspecto: flutter run -t tool/demo_battle.dart
// ?at=dubai cambia de base; ?zoom=2 fija el encuadre; ?card abre una ficha; ?jet mira la última aeronave, con ?heli un helicóptero; ?first enseña el tutorial.
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:gimu/campaign/campaign.dart';
import 'package:gimu/campaign/war.dart';
import 'package:gimu/sim/specs.dart';
import 'package:gimu/sim/theater.dart';
import 'package:gimu/sim/units.dart';
import 'package:gimu/sim/v2.dart';
import 'package:gimu/ui/battle_screen.dart';
import 'package:gimu/ui/images.dart';
import 'package:gimu/ui/theme.dart';
import 'package:material_ui/material_ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final img = await GameImages.load((_) {});
  final map = Theater(jsonDecode(await rootBundle.loadString(Theater.asset)));
  final c = Campaign(map)..victories = Uri.base.queryParameters['first'] == null ? 1 : 0;
  final id = Uri.base.queryParameters['at'] ?? 'bandar', base = c.war.bases[id]!;
  c.war.pos = c.war.dock(id == 'jasab' ? 'larak' : 'jasab');
  final k = Contact(ContactKind.base, base: base, foes: [...base.guard, ...c.war.groups[2].ships], spotted: true);
  final battle = c.startBattle(k, seed: 4);
  await img.loadGround(battle.ground!);
  final key = GlobalKey<BattleScreenState>();
  runApp(
    MaterialApp(
      theme: theme(),
      debugShowCheckedModeBanner: false,
      home: BattleScreen(key: key, campaign: c, battle: battle, brief: c.briefOf(k), images: img, onEnd: (_) {}),
    ),
  );
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final s = key.currentState!, b = s.battle;
    final own = b.fleet(Side.auria).toList();
    final foes = b.fleet(Side.vorn).toList();
    own[1].radarOn = true;
    // Escena ya empezada, frente al puerto.
    final near = battle.terrain.nearestSea(battle.port!.pos + const V2(900, 2100));
    for (final (i, o) in own.indexed) {
      o.pos = battle.terrain.nearestSea(near + V2(i * 330.0, i.isOdd ? -260 : 240));
      o.heading = -1.6;
      b.orderMove(o, battle.port!.pos + const V2(300, 900));
      o.speed = 25;
    }
    own[2]
      ..fire = 0.5
      ..hull = 55
      ..systems[ShipSystem.weapons] = 0.3;
    foes[0].pos = battle.terrain.nearestSea(near + const V2(1500, -700));
    b.launch(own[0], FlightTask.patrol, near + const V2(700, -500));
    if (Uri.base.queryParameters['heli'] != null) b.launch(own[2], FlightTask.scout, near + const V2(900, 500));
    b.advance(4);
    b.fireTogether(foes[0], {own[1]: 6, own[2]: 4});
    final zoom = Uri.base.queryParameters['zoom'];
    s.cam.look(near + const V2(300, -300), zoom: zoom == null ? 0.3 : double.parse(zoom));
    if (Uri.base.queryParameters['jet'] != null) s.cam.look(b.flights.last.pos, zoom: s.cam.zoom);
    if (Uri.base.queryParameters['card'] != null) s.sel.inspected = own[2];
  });
}
