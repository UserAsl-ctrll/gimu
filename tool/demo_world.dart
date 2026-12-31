// Un momento concreto del mundo, para revisar el aspecto: flutter run -t tool/demo_world.dart
// ?s=fight un combate en la bocana, ?s=assault el asalto a Jasab, ?s=start el comienzo.
// ?t=segundos que ya han pasado, ?zoom= y ?lon=&lat= encuadran; ?open=quests|career|radio|ship|foe|jasab abre una ficha. ?cost mide la simulación.
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:gimu/sim/specs.dart';
import 'package:gimu/sim/squad.dart';
import 'package:gimu/sim/theater.dart';
import 'package:gimu/sim/v2.dart';
import 'package:gimu/ui/images.dart';
import 'package:gimu/ui/sheets.dart';
import 'package:gimu/ui/theme.dart';
import 'package:gimu/ui/world_screen.dart';
import 'package:gimu/world/guide.dart';
import 'package:gimu/world/world.dart';
import 'package:material_ui/material_ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final q = Uri.base.queryParameters, img = await GameImages.load((_) {});
  final map = Theater(jsonDecode(await rootBundle.loadString(Theater.asset)));
  await img.loadMap(map.image);
  final w = World(map, seed: 4)..flags.add('sabe:mandar'), me = w.mine.first;
  if (q['s'] == 'start') Guide.begin(w);
  if (q['s'] == 'fight') w.order(me, Duty.attack, prey: w.squads.firstWhere((s) => s.name.startsWith('Patrulla')));
  if (q['s'] == 'fight') w.intelUntil = 1e9;
  if (q['s'] == 'assault') w.order(me, Duty.assault, base: 'jasab');
  for (var t = double.parse(q['t'] ?? '0'); t > 0; t--) {
    w.advance(1);
    w.drainEvents();
  }
  final key = GlobalKey<WorldScreenState>();
  runApp(
    MaterialApp(
      theme: theme(),
      debugShowCheckedModeBanner: false,
      home: WorldScreen(key: key, world: w, images: img, onSave: () {}),
    ),
  );
  await Future<void>.delayed(const Duration(milliseconds: 600));
  final s = key.currentState!, zoom = double.tryParse(q['zoom'] ?? '');
  V2? at() => switch (q['at']) {
    'foe' => w.fleet(Side.vorn).firstOrNull?.pos,
    'missile' => w.missiles.firstOrNull?.pos,
    'air' => w.flights.firstOrNull?.pos,
    final String b => w.dock(b),
    _ => q['lon'] == null ? null : map.lonLat(double.parse(q['lon']!), double.parse(q['lat']!)),
  };
  void aim() => zoom == null && at() == null ? null : s.cam.look(at() ?? w.mine.first.pos, zoom: zoom);
  aim();
  // Unos segundos ya con la cámara puesta: estelas, humo y salvas a medio camino.
  for (var t = double.parse(q['run'] ?? '20'); t > 0; t -= 0.1) {
    s.run(0.1);
  }
  aim();
  if (q['cost'] != null) {
    final c = Stopwatch()..start();
    var worst = 0;
    for (var i = 0; i < 1200; i++) {
      final a = c.elapsedMicroseconds;
      w.advance(0.5);
      if (c.elapsedMicroseconds - a > worst) worst = c.elapsedMicroseconds - a;
    }
    debugPrint('coste: ${(c.elapsedMicroseconds / 600000).toStringAsFixed(2)} ms por segundo de mundo, peor paso ${worst ~/ 1000} ms');
  }
  final open = switch (q['open']) {
    null => null,
    'quests' => Panel.quests,
    'career' => Panel.career,
    'radio' => Panel.radio,
    'ship' => me.ships.last,
    'level' => () {
      w.train([me.ships.first], 120);
      return me.ships.first;
    }(),
    'freed' || 'rank' => () {
      q['open'] == 'rank' ? w.credit(renown: 200) : w.onLanded(me, 'jasab');
      return null;
    }(),
    'foe' => w.squads.where((s) => s.side == Side.vorn && w.whereabouts(Side.auria, s) != null).firstOrNull,
    final b => w.bases[b],
  };
  if (open != null) s.open(open);
  if (q['speed'] != null) s.setSpeed(double.parse(q['speed']!));
}
