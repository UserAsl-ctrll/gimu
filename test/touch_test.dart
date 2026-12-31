import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gimu/sim/v2.dart';
import 'package:gimu/ui/map_view.dart';
import 'package:material_ui/material_ui.dart';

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

    testWidgets('dejar el dedo quieto no es un toque; una orden puede venir de fuera del mapa', (t) async {
      final held = <Offset>[], drops = <Offset>[], key = GlobalKey<MapGesturesState>();
      phone(t);
      cam = MapCamera(V2.zero, const V2(9000, 6000), maxZoom: 4)..resize(size);
      cam.look(const V2(4500, 3000), zoom: 0.5);
      taps = [];
      await t.pumpWidget(
        MapGestures(
          key: key,
          cam: cam,
          onTap: taps.add,
          onHold: held.add,
          grab: (_) => null,
          onDrop: (_, p) => drops.add(p),
          child: const SizedBox.expand(),
        ),
      );
      final g = await t.startGesture(const Offset(100, 100));
      for (var i = 0; i < 40; i++) {
        key.currentState!.tick(0.016);
      }
      await g.up();
      expect(held, [const Offset(100, 100)]);
      expect(taps, isEmpty);

      // Nace en el borde: el mapa no se mueve hasta que el dedo sale de él y vuelve.
      final from = cam.center, m = key.currentState!..carry('grupo', const Offset(385, 200));
      m.tick(0.1);
      expect(cam.center.dist(from), 0);
      m.drag!.to = const Offset(200, 300);
      m.tick(0.1);
      m.drag!.to = const Offset(385, 300);
      m.tick(0.1);
      expect(cam.center.x, greaterThan(from.x));
      m.release();
      expect(drops, [const Offset(385, 300)]);
    });

    testWidgets('la rueda del ratón también acerca', (t) async {
      await map(t);
      final m = TestPointer(9, PointerDeviceKind.mouse)..hover(const Offset(100, 100));
      await t.sendEventToBinding(m.scroll(const Offset(0, -300)));
      expect(cam.zoom, greaterThan(0.5));
    });
  });
}
