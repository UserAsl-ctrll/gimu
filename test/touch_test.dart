import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gimu/campaign/campaign.dart';
import 'package:gimu/campaign/war.dart';
import 'package:gimu/sim/specs.dart';
import 'package:gimu/sim/v2.dart';
import 'package:gimu/ui/battle_screen.dart';
import 'package:gimu/ui/images.dart';
import 'package:gimu/ui/map_view.dart';
import 'package:gimu/ui/war_screen.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

/// Todo lo que se hace con los dedos, en una pantalla de móvil.
void main() {
  const size = Size(390, 844);

  void phone(WidgetTester t) {
    t.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  group('gestos', () {
    late MapCamera cam;
    late List<Offset> taps;
    late List<(Object, Offset)> drops;
    Object? held;

    Future<void> map(WidgetTester t) async {
      phone(t);
      cam = MapCamera(V2.zero, const V2(9000, 6000), maxZoom: 4)..resize(size);
      cam.look(const V2(4500, 3000), zoom: 0.5);
      (taps, drops, held) = ([], [], null);
      await t.pumpWidget(
        MapGestures(cam: cam, onTap: taps.add, grab: (_) => held, onDrop: (o, p) => drops.add((o, p)), child: const SizedBox.expand()),
      );
    }

    testWidgets('el mapa va pegado al dedo y no se sale', (t) async {
      await map(t);
      final under = cam.toWorld(const Offset(200, 400));
      await t.timedDragFrom(const Offset(200, 400), const Offset(-120, 90), const Duration(milliseconds: 400));
      expect((cam.toScreen(under) - const Offset(80, 490)).distance, lessThan(1));
      expect(taps, isEmpty);
      for (final way in const [Offset(900, 900), Offset(-900, -900)]) {
        for (var i = 0; i < 12; i++) {
          await t.dragFrom(size.center(Offset.zero), way);
          for (var k = 0; k < 20; k++) {
            cam.tick(0.016);
          }
        }
        final v = cam.visible;
        expect(v.left >= -0.01 && v.top >= -0.01 && v.right <= 9000.01 && v.bottom <= 6000.01, isTrue);
      }
    });

    testWidgets('pellizcar acerca lo que hay entre los dedos', (t) async {
      await map(t);
      const a = Offset(150, 300), b = Offset(250, 300);
      final middle = cam.toWorld((a + b) / 2);
      final one = await t.startGesture(a, pointer: 1), two = await t.startGesture(b, pointer: 2);
      for (var i = 0; i < 10; i++) {
        await one.moveBy(const Offset(-10, 0));
        await two.moveBy(const Offset(10, 0));
      }
      await one.up();
      await two.up();
      expect(cam.zoom, closeTo(1.5, 0.02));
      expect((cam.toScreen(middle) - (a + b) / 2).distance, lessThan(2));
      expect(taps, isEmpty);
      cam.zoomAt(0.001);
      expect(cam.zoom, cam.minZoom);
      expect(cam.visible.height, closeTo(6000, 1));
    });

    testWidgets('un toque tembloroso sigue siendo un toque', (t) async {
      await map(t);
      final g = await t.startGesture(const Offset(100, 100));
      await g.moveBy(const Offset(6, 5));
      await g.up();
      expect(taps, hasLength(1));
    });

    testWidgets('arrastrar desde un barco da una orden; otro dedo la anula', (t) async {
      await map(t);
      held = 'barco';
      final from = cam.center;
      await t.dragFrom(const Offset(100, 100), const Offset(90, 200));
      expect(drops.single, ('barco', const Offset(190, 300)));
      expect(cam.center.dist(from), lessThan(0.01));
      final g = await t.startGesture(const Offset(100, 100), pointer: 5);
      await g.moveBy(const Offset(60, 60));
      final h = await t.startGesture(const Offset(300, 300), pointer: 6);
      await h.up();
      await g.up();
      expect(drops, hasLength(1));
    });

    testWidgets('la rueda del ratón también acerca', (t) async {
      await map(t);
      final m = TestPointer(9, PointerDeviceKind.mouse)..hover(const Offset(100, 100));
      await t.sendEventToBinding(m.scroll(const Offset(0, -300)));
      expect(cam.zoom, greaterThan(0.5));
    });
  });

  testWidgets('el tutorial del mapa se completa con los dedos', (t) async {
    phone(t);
    final images = (await t.runAsync(() => GameImages.load((_) {})))!;
    final c = Campaign(theater)..done.add(0);
    await t.runAsync(() => images.loadArt(c.war.map.image));
    await t.pumpWidget(
      MaterialApp(
        home: WarScreen(campaign: c, images: images, onPort: () {}, onFight: (_) {}, onChapter: () {}, onSave: () {}),
      ),
    );
    final s = t.state<WarScreenState>(find.byType(WarScreen));
    Future<void> wait() async {
      for (var i = 0; i < 24; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
    }

    void step(int n) => expect(find.text('$n de 6'), findsOneWidget);
    await t.tap(find.text('Tomar el mando'));
    await wait();
    step(1);
    await t.dragFrom(const Offset(200, 500), const Offset(-90, 0));
    await wait();
    step(2);
    s.view.look(c.war.map.regions['jasab']!.port!);
    await t.tapAt(s.view.toScreen(c.war.map.regions['jasab']!.port!));
    await wait();
    step(3);
    await t.tap(find.byTooltip('Cerrar ficha'));
    await wait();
    step(4);
    await t.tap(find.text('Enviar grano'));
    await wait();
    step(5);
    expect(s.speed, 0, reason: 'el reloj espera a que se zarpe');
    await t.tap(find.text('Reconocer'));
    await wait();
    s.view.look(c.war.map.lonLat(56.6, 25.9));
    await t.tapAt(size.center(Offset.zero));
    await wait();
    step(6);
    s.view.look(c.war.pos);
    await wait();
    await t.dragFrom(s.view.toScreen(c.war.pos), const Offset(20, -120));
    expect(c.war.moving, isTrue);
    await wait();
    expect(find.text('6 de 6'), findsNothing);
    expect(s.speed, greaterThan(0));
    // Arrastrar la flota hasta una base abre su ficha.
    s.speed = 0;
    s.view.look((c.war.pos + c.war.map.regions['jasab']!.port!) * 0.5, zoom: s.view.minZoom);
    await t.pump();
    final a = s.view.toScreen(c.war.pos), b = s.view.toScreen(c.war.map.regions['jasab']!.port!);
    await t.dragFrom(a, b - a);
    await t.pump();
    expect(s.selected, c.war.bases['jasab']);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('el combate abre con toda la flota a la vista, venga de donde venga', (t) async {
    phone(t);
    final images = (await t.runAsync(() => GameImages.load((_) {})))!;
    for (final (i, way) in const [V2(60, 0), V2(-60, 0), V2(0, 60), V2(0, -60)].indexed) {
      final c = Campaign(theater)..done.add(0);
      final g = c.war.groups.first, k = Contact(ContactKind.group, group: g, foes: [...g.ships]);
      c.war
        ..pos = g.pos + way
        ..contact = k;
      final b = c.startBattle(k, seed: i);
      // A propósito sin cargar el terreno: si la descarga falla, se combate igual.
      await t.pumpWidget(
        MaterialApp(
          home: BattleScreen(key: ValueKey(i), campaign: c, battle: b, brief: c.briefOf(k), images: images, onEnd: (_) {}),
        ),
      );
      final s = t.state<BattleScreenState>(find.byType(BattleScreen));
      for (var n = 0; n < 60; n++) {
        await t.pump(const Duration(milliseconds: 100));
        if (n < 15) continue; // la cámara aún se está abriendo
        for (final x in b.fleet(Side.auria)) {
          expect(const Rect.fromLTRB(0, 0, 390, 780).contains(s.cam.toScreen(x.pos)), isTrue, reason: '${x.name}, entrada $i, ${n / 10} s');
        }
      }
    }
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('el tutorial del combate se completa con los dedos', (t) async {
    phone(t);
    final images = (await t.runAsync(() => GameImages.load((_) {})))!;
    final c = Campaign(theater)..done.add(0);
    final g = c.war.groups.first, k = Contact(ContactKind.group, group: g, foes: [...g.ships], spotted: true);
    c.war.contact = k;
    final b = c.startBattle(k, seed: 3);
    await t.runAsync(() => images.loadGround(b.ground!));
    await t.pumpWidget(
      MaterialApp(
        home: BattleScreen(campaign: c, battle: b, brief: c.briefOf(k), images: images, onEnd: (_) {}),
      ),
    );
    final s = t.state<BattleScreenState>(find.byType(BattleScreen));
    Future<void> until(bool Function() ok) async {
      for (var i = 0; i < 3000 && !ok(); i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(ok(), isTrue);
      await t.pump(const Duration(milliseconds: 200));
    }

    bool step(int n) => find.text('$n de 5').evaluate().isNotEmpty;
    await until(() => step(1));
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 100)); // la cámara se abre desde la flota
    }
    final own = b.fleet(Side.auria).toList(), escort = own.firstWhere((x) => x.cls.asm > 0);
    // Toda la flota va hacia el enemigo arrastrando un solo barco.
    final from = s.cam.toScreen(escort.pos);
    await t.dragFrom(from, const Offset(0, -150));
    expect(own.every((x) => x.dest != null), isTrue, reason: 'arrastrar un barco elegido mueve a todos los elegidos');
    await until(() => step(2) || step(3));
    if (step(2)) {
      await t.tapAt(s.cam.toScreen(escort.pos));
      await t.pump(const Duration(milliseconds: 100));
      await t.tap(find.text('Radar'));
      await until(() => step(3));
    }
    expect(s.speed, 1, reason: 'el combate no se para para dar lecciones');
    final foe = b.tracks[Side.auria]!.keys.firstWhere((u) => u.alive);
    s.cam.look(b.tracks[Side.auria]![foe]!.pos);
    await t.pump();
    await t.tapAt(s.cam.toScreen(b.tracks[Side.auria]![foe]!.pos));
    await until(() => step(4));
    await t.tap(find.text('Atacar'));
    expect(own.every((x) => x.prey == foe), isTrue);
    await until(() => step(5));
    await t.tap(find.text('Entendido'));
    await t.pump(const Duration(milliseconds: 200));
    expect(find.text('5 de 5'), findsNothing);
    expect(c.flags, contains(BattleScreenState.taught));
    await t.pumpWidget(const SizedBox());
  });
}
