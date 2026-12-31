// Mapa a mitad de campaña, para revisar el aspecto: flutter run -t tool/demo_war.dart
// ?card=dubai abre una ficha; ?zoom=0.4 fija el encuadre.
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:gimu/campaign/bases.dart';
import 'package:gimu/campaign/campaign.dart';
import 'package:gimu/campaign/war.dart';
import 'package:gimu/sim/theater.dart';
import 'package:gimu/ui/images.dart';
import 'package:gimu/ui/theme.dart';
import 'package:gimu/ui/war_screen.dart';
import 'package:material_ui/material_ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final img = await GameImages.load((_) {});
  final map = Theater(jsonDecode(await rootBundle.loadString(Theater.asset)));
  await img.loadArt(map.image, background: C.navy);
  final c = Campaign(map)
    ..done.addAll([0, 1])
    ..victories = 1;
  final w = c.war, q = Uri.base.queryParameters;
  w.bases['jasab']!.owner = Owner.auria;
  w.moveTo(map.lonLat(56.95, 25.95));
  w.sendGrain();
  for (var i = 0; i < 60; i++) {
    w.advance(0.1);
    if (w.contact != null) w.pass();
  }
  w.groups[1]
    ..known = true
    ..sight = Sight(w.groups[1].pos, w.hours, firm: true);
  w.groups[2].sight = Sight(w.groups[2].pos, w.hours - 2, firm: false);
  w.moveTo(map.lonLat(56.62, 26.55));
  w.drain();
  final key = GlobalKey<WarScreenState>();
  runApp(
    MaterialApp(
      theme: theme(),
      debugShowCheckedModeBanner: false,
      home: WarScreen(key: key, campaign: c, images: img, onPort: () {}, onFight: (_) {}, onChapter: () {}, onSave: () {}),
    ),
  );
  await Future<void>.delayed(const Duration(seconds: 1));
  final s = key.currentState!;
  if (q['card'] case final id?) s.select(w.bases[id] ?? w.groups[1]);
  if (q['zoom'] case final z?) s.view.look(w.pos, zoom: double.parse(z));
}
