import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gimu/main.dart';
import 'package:gimu/sim/specs.dart';
import 'package:gimu/sim/squad.dart';
import 'package:gimu/ui/hud.dart';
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
    WidgetController.hitTestWarningShouldBeFatal = true;
    for (final (family, files) in [
      ('GimuIcons', ['GimuIcons']),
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

      // Dos fotogramas: en el primero nacen las animaciones y en el segundo ya han terminado.
      Future<void> beat([int ms = 300]) async {
        await t.pump(const Duration(milliseconds: 1));
        await t.pump(Duration(milliseconds: ms));
      }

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

      // Se aprende jugando: arrastrar el grupo desde su tarjeta hasta el enemigo que ya se ve.
      expect(find.text('Arrastra tu grupo hasta el enemigo'), findsOneWidget);
      final prey = w.squads.firstWhere((x) => x.name == 'Corbeta averiada');
      final target = s.cam.toScreen(prey.pos);
      expect((Offset.zero & size).contains(target), isTrue, reason: 'el primer enemigo tiene que verse');
      final g = await t.startGesture(t.getCenter(find.byType(SquadRail)));
      for (final k in const [0.3, 0.6, 1.0]) {
        await g.moveTo(Offset.lerp(t.getCenter(find.byType(SquadRail)), target, k)!);
        await beat(60);
      }
      expect(s.pace, lessThan(1), reason: 'mientras se da una orden, el mundo va despacio');
      await g.up();
      await beat();
      expect(q.duty, Duty.attack);
      expect(q.prey, prey);
      for (var i = 0; i < 900 && prey.alive; i++) {
        await beat(100);
      }
      expect(prey.alive, isFalse);
      for (var i = 0; i < 40; i++) {
        await beat(100);
      }
      // Hundirla sube de nivel a alguien, y se elige una de dos.
      await tap(find.text('Subir de nivel'));
      final o = w.fleetShips.firstWhere((x) => x.officer!.pending > 0).officer!;
      await tap(find.text(o.offer.first.label));
      expect(o.pending, 0);

      // Tocar el mar es mandar allí; dejar el dedo, quedarse de ronda.
      s.cam.look(w.map.sea.nearestSea(w.map.lonLat(56.95, 25.7)), zoom: 0.04);
      await beat();
      final spot = size.center(Offset.zero), sea = s.cam.toWorld(spot);
      await t.tapAt(spot);
      await beat();
      expect(q.duty, Duty.go);
      expect(q.goal!.dist(sea), lessThan(1500));
      final hold = await t.startGesture(spot);
      for (var i = 0; i < 8; i++) {
        await beat(100);
      }
      await hold.up();
      expect(q.duty, Duty.patrol);

      // Encargar una misión.
      await tap(find.text('Encargos'));
      await tap(find.descendant(of: find.byType(Sheet), matching: find.text('Zarpar')));
      expect(q.duty, isNot(Duty.patrol));
      expect(w.board.current!.id, w.board.tracked);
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
      while (find.text('Seguir').evaluate().isNotEmpty) {
        await tap(find.text('Seguir'));
      }
      await tap(find.text(w.call!.choices.first.label));
      expect(w.call, isNull);
      expect(t.takeException(), isNull);
    });
  }
}
