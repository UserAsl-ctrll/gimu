import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gimu/campaign/theater.dart';
import 'package:gimu/ui/images.dart';
import 'package:gimu/ui/theater_screen.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final size in const [Size(360, 640), Size(800, 360), Size(1920, 1080)]) {
    testWidgets('el mapa nunca enseña fuera de la carta a ${size.width.round()}×${size.height.round()}', (t) async {
      t.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(t.view.reset);
      late Theater th;
      late GameImages img;
      await t.runAsync(() async {
        th = await Theater.load('ormuz');
        img = await GameImages.load((_) {});
        await rootBundle.load(th.image);
      });
      final sheet = Offset.zero & th.size;
      for (final p in [th.fleetAt, for (final p in th.places) p.at]) {
        expect(sheet.contains(p), isTrue);
      }
      await t.pumpWidget(
        MaterialApp(
          home: TheaterScreen(theater: th, images: img),
        ),
      );
      final s = t.state<TheaterScreenState>(find.byType(TheaterScreen));
      expect(t.getSize(find.byType(Flow)), size, reason: 'la carta llena la pantalla');
      void check() {
        final v = s.view.value;
        final seen = v.origin & (size / v.zoom);
        expect(seen.left >= 0 && seen.top >= 0 && seen.right <= th.size.width + 0.01 && seen.bottom <= th.size.height + 0.01, isTrue);
      }

      check();
      for (final d in const [Offset(3000, 3000), Offset(-9000, -9000), Offset(500, 9000)]) {
        await t.drag(find.byType(TheaterScreen), d);
        await t.pump(const Duration(milliseconds: 100));
        check();
        s.zoomBy(1.7, const Offset(20, 30));
        check();
      }
      s.zoomBy(100);
      check();
      s.zoomBy(0.001);
      check();
      s.centerOn(th.fleetAt, 0.75);
      await t.pump();
      check();
    });
  }
}
