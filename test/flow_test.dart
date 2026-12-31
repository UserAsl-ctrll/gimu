import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gimu/main.dart';
import 'package:gimu/sim/battle.dart';
import 'package:gimu/sim/specs.dart';
import 'package:gimu/ui/battle_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Recorre la campaña completa por la interfaz. También caza desbordes de diseño.
void main() {
  // Con la tipografía real; la de pruebas es mucho más ancha.
  setUpAll(() async {
    for (final (family, files) in [
      ('Barlow', ['Barlow-Regular', 'Barlow-SemiBold']),
      ('BarlowCondensed', ['BarlowCondensed-Medium', 'BarlowCondensed-Bold']),
    ]) {
      final l = FontLoader(family);
      for (final f in files) {
        l.addFont(rootBundle.load('assets/fonts/$f.ttf'));
      }
      await l.load();
    }
  });

  for (final size in const [Size(360, 640), Size(800, 360), Size(1280, 800)]) {
    testWidgets('campaña completa a ${size.width.round()}×${size.height.round()}', (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(t.view.reset);

      Future<void> tap(String text) async {
        final f = find.text(text).first;
        await t.ensureVisible(f);
        await t.pump();
        await t.tap(f);
        await t.pump(const Duration(milliseconds: 300));
      }

      BattleScreenState battle() => t.state<BattleScreenState>(find.byType(BattleScreen));

      Future<void> fight(Outcome o) async {
        await tap('Zarpar');
        final s = battle();
        // Abre la ficha de cada unidad propia y enemiga en sus tres pestañas.
        for (final u in [...s.battle.ships, ...s.battle.sites]) {
          s.sel.inspected = u;
          s.changed();
          await t.pump(const Duration(milliseconds: 50));
          for (final tab in ['Barco', 'Historia']) {
            if (find.text(tab).evaluate().isNotEmpty) await tap(tab);
          }
        }
        s.closeCard();
        await t.pump(const Duration(milliseconds: 200));
        if (o == Outcome.defeat) {
          for (final x in s.battle.fleet(Side.auria).toList()) {
            x.hull = 0;
          }
        }
        s.battle.outcome = o;
        for (var i = 0; i < 40; i++) {
          await t.pump(const Duration(milliseconds: 100));
        }
      }

      await t.runAsync(() async {
        await t.pumpWidget(const GimuApp());
        for (var i = 0; i < 100 && find.text('Tomar el mando').evaluate().isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
          await t.pump();
        }
      });
      await tap('Tomar el mando');
      await tap('Abrir la carta del Estrecho');
      await tap('Socorrer al mercante');
      await tap('Preparar la flota');
      await tap('Hacerse a la mar');
      await fight(Outcome.defeat);
      await tap('Repetir la operación');
      await tap('Hacerse a la mar');
      await fight(Outcome.victory);
      await tap('Continuar');
      await tap('Tratarlo como a un náufrago');
      await tap('Preparar la flota');
      await tap('Hacerse a la mar');
      await fight(Outcome.victory);
      await tap('Continuar');
      await tap('Negarte por escrito');
      await tap('Preparar la flota');
      await tap('Hacerse a la mar');
      await fight(Outcome.victory);
      await tap('Continuar');
      expect(find.text('Volver al inicio'), findsOneWidget);
      await tap('Volver al inicio');
      expect(find.text('Tomar el mando'), findsOneWidget);
    });
  }
}
