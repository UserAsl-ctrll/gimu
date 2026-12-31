import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gimu/main.dart';
import 'package:gimu/sim/specs.dart';
import 'package:gimu/sim/squad.dart';
import 'package:gimu/ui/sheets.dart';
import 'package:gimu/ui/world_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Una partida de verdad, tocando la pantalla. También caza desbordes de diseño.
void main() {
  test('todo lo que descarga el juego lo entrega cualquier servidor web', () {
    // Un visor que no conoce una extensión puede negarse a servirla, y el juego no pasa de la carga.
    final files = Directory('assets').listSync(recursive: true).whereType<File>().map((f) => f.path);
    expect(files.where((f) => !RegExp(r'\.(webp|json|ttf|txt)$').hasMatch(f)), isEmpty);
  });

  // Con la tipografía real; la de pruebas es mucho más ancha.
  setUpAll(() async {
    for (final (family, files) in [
      ('Barlow', ['Barlow-Regular', 'Barlow-SemiBold']),
      ('BarlowCondensed', ['BarlowCondensed-Medium', 'BarlowCondensed-Bold']),
      ('JosefinSans', ['JosefinSans']),
    ]) {
      final l = FontLoader(family);
      for (final f in files) {
        l.addFont(rootBundle.load('assets/fonts/$f.ttf'));
      }
      await l.load();
    }
  });

  for (final size in const [Size(360, 640), Size(412, 860), Size(800, 360), Size(1280, 800)]) {
    testWidgets('jugar a ${size.width.round()}×${size.height.round()}', (t) async {
      SharedPreferences.setMockInitialValues({});
      rootBundle.clear(); // lo que dejó a medias la prueba anterior no vale aquí
      t.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(t.view.reset);

      Future<void> beat([int ms = 300]) => t.pump(Duration(milliseconds: ms));
      Future<void> tap(Finder f) async {
        expect(f, findsWidgets);
        await t.ensureVisible(f.first);
        await beat(16);
        await t.tap(f.first);
        await beat();
      }

      Future<void> until(Finder f) async {
        for (var i = 0; i < 100 && f.evaluate().isEmpty; i++) {
          await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
          await beat(50);
        }
        expect(f, findsWidgets);
      }

      await t.pumpWidget(const GimuApp());
      await until(find.text('Tomar el mando'));
      await tap(find.text('Tomar el mando'));
      WorldScreenState screen() => t.state(find.byType(WorldScreen));
      final s = screen(), w = s.world, q = w.mine.first;

      // La historia se cuenta con el mundo ya andando.
      final from = q.pos;
      await tap(find.text('Seguir'));
      for (var i = 0; i < 20; i++) {
        await beat(100);
      }
      expect(q.pos.dist(from), greaterThan(5));
      await tap(find.text('Tomar el mando'));

      // Tocar el mar y mandar.
      s.cam.look(q.pos, zoom: 0.02);
      await beat();
      final sea = w.map.sea.nearestSea(w.map.lonLat(56.95, 25.7));
      s.cam.look(sea, zoom: 0.04);
      await beat();
      final spot = s.cam.toScreen(sea);
      await t.tapAt(spot);
      await beat();
      await tap(find.text('Ir aquí'));
      expect(q.duty, Duty.go);
      expect(q.goal!.dist(sea), lessThan(1500));

      // Encargar una misión.
      s.open(Panel.quests);
      await beat();
      await tap(find.text('Encargarlo'));
      expect(q.duty, Duty.assault);
      expect(s.desk.shown, isNull);

      // Todas las fichas caben.
      for (final o in <Object>[Panel.career, q.ships.first, ...w.bases.values, w.squads.firstWhere((x) => x.side == Side.vorn)]) {
        w.intelUntil = 1e9;
        s.open(o);
        await beat();
        final list = find.descendant(of: find.byType(Sheet), matching: find.byType(Scrollable));
        if (list.evaluate().isNotEmpty) await t.drag(list.first, const Offset(0, -1500));
        await beat();
        s.open(null);
        await beat();
      }

      // Un combate entero, sin cambiar de pantalla ni que nadie mueva la cámara.
      s.command(q, Duty.attack, prey: w.squads.firstWhere((x) => x.name.startsWith('Patrulla')));
      s.setSpeed(60);
      s.cam.look(q.pos, zoom: 0.03);
      await beat();
      final eye = s.cam.center, zoom = s.cam.zoom;
      var fought = false, slowed = false;
      for (var i = 0; i < 900 && !(fought && w.danger == 0); i++) {
        await beat(100);
        fought |= w.danger >= 2;
        slowed |= w.danger >= 2 && s.pace < 8;
      }
      expect(fought && slowed, isTrue);
      expect(find.byType(WorldScreen), findsOneWidget);
      expect(s.cam.center.dist(eye), lessThan(0.01));
      expect(s.cam.zoom, zoom);

      // Contestar la radio.
      if (w.call == null) w.ring('ludmila');
      await beat();
      s.open(Panel.radio);
      await beat();
      await tap(find.text(w.call!.choices.first.label));
      expect(w.call, isNull);
      expect(t.takeException(), isNull);
    });
  }
}
