import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gimu/campaign/bases.dart';
import 'package:gimu/campaign/war.dart';
import 'package:gimu/main.dart';
import 'package:gimu/sim/battle.dart';
import 'package:gimu/sim/specs.dart';
import 'package:gimu/ui/battle_screen.dart';
import 'package:gimu/ui/war_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Recorre la campaña completa por la interfaz. También caza desbordes de diseño.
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

  for (final size in const [Size(360, 640), Size(800, 360), Size(1280, 800)]) {
    testWidgets('campaña completa a ${size.width.round()}×${size.height.round()}', (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(t.view.reset);

      Future<void> tap(String text) async {
        expect(find.text(text), findsWidgets);
        final f = find.text(text).first;
        await t.ensureVisible(f);
        await t.pump();
        await t.tap(f);
        await t.pump(const Duration(milliseconds: 300));
      }

      Future<void> until(Finder f) async {
        for (var i = 0; i < 100 && f.evaluate().isEmpty; i++) {
          await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
          await t.pump(const Duration(milliseconds: 50));
        }
        expect(f, findsWidgets);
      }

      WarScreenState map() => t.state<WarScreenState>(find.byType(WarScreen));

      Future<void> fight(Outcome o) async {
        await until(find.byType(BattleScreen));
        for (var i = 0; i < 10; i++) {
          await t.pump(const Duration(milliseconds: 100));
        }
        final s = t.state<BattleScreenState>(find.byType(BattleScreen));
        if (find.text('Saltar').evaluate().isNotEmpty) await tap('Saltar');
        expect(s.speed, 1);
        // Abre la ficha de cada unidad propia y enemiga en todas sus pestañas.
        for (final u in [...s.battle.ships, ...s.battle.sites]) {
          s.sel.inspected = u;
          s.changed();
          await t.pump(const Duration(milliseconds: 50));
          s.openCard();
          await t.pump(const Duration(milliseconds: 50));
          for (final tab in ['Barco', 'Historia']) {
            if (find.text(tab).evaluate().isNotEmpty) await tap(tab);
          }
        }
        s
          ..closeCard()
          ..closeCard();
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

      /// Pone a la flota frente a la base y pulsa el botón de atacar de su ficha.
      Future<void> attack(String id) async {
        final s = map(), w = s.war;
        for (final g in w.groups) {
          g
            ..pos = w.map.lonLat(57.3, 25.0)
            ..rest = 9999;
        }
        w
          ..pos = w.dock(id)
          ..docked = null;
        s.select(w.bases[id]);
        await t.pump(const Duration(milliseconds: 100));
        await tap('Atacar ${w.bases[id]!.def.name}');
      }

      await t.runAsync(() async {
        await t.pumpWidget(const GimuApp());
        for (var i = 0; i < 100 && find.text('Tomar el mando').evaluate().isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
          await t.pump();
        }
      });
      await tap('Tomar el mando');
      await tap('Abrir el mapa del Estrecho');
      await tap('Mantener el rumbo');
      await tap('Seguir');
      await tap('Tomar el mando'); // misión
      await tap('Saltar'); // tutorial
      await t.tap(find.byIcon(Icons.question_mark));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('Repetir el tutorial'), findsOneWidget);
      await tap('Seguir');

      // Mapa: fichas de todas las bases y grupos, zoom y órdenes.
      final s = map(), w = s.war;
      for (final g in w.groups) {
        g
          ..sight = Sight(g.pos, w.hours, firm: g.id.isEven)
          ..known = g.id.isEven;
      }
      for (final o in [...w.bases.values, ...w.groups]) {
        s.select(o);
        await t.pump(const Duration(milliseconds: 100));
        expect(find.byTooltip('Cerrar ficha'), findsOneWidget);
      }
      s.select(null);
      for (final k in [8.0, 0.01, 3.0]) {
        s.view.zoomAt(k, const Offset(20, 30));
        await t.pump(const Duration(milliseconds: 100));
        final v = s.view.visible, lo = w.map.min, hi = w.map.max;
        expect(
          v.left >= lo.x - 0.01 && v.top >= lo.y - 0.01 && v.right <= hi.x + 0.01 && v.bottom <= hi.y + 0.01,
          isTrue,
          reason: 'fuera de la carta',
        );
      }
      await tap('Radar');
      expect(w.radar, isTrue);
      await tap('Reconocer');
      await tap('Reconocer');
      await tap('Enviar grano');
      expect(w.convoys, isNotEmpty);

      // Unos mercantes solos no son un combate: se decide qué hacer con ellos.
      for (final button in ['Dejarlo pasar', 'Apresarlo']) {
        w.contact = Contact(ContactKind.convoy, convoy: Convoy(90, Owner.vorn, 'larak', w.pos));
        await until(find.text(button));
        await tap(button);
        expect(w.contact, isNull);
      }
      // Dos flotas que se encuentran combaten sin que nadie lo confirme; si no os han visto, se puede pasar de largo.
      w.contact = Contact(ContactKind.group, group: w.groups.first, foes: [...w.groups.first.ships]);
      await until(find.byType(BattleScreen));
      if (find.text('Saltar').evaluate().isNotEmpty) await tap('Saltar');
      await tap('Pasar de largo');
      await until(find.byType(WarScreen));
      for (var i = 0; i < 8; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(w.contact, isNull);

      await attack('jasab');
      await fight(Outcome.defeat);
      await tap('Volver a antes del combate');
      await attack('jasab');
      await fight(Outcome.victory);
      await tap('Continuar');
      await tap('Tratarlo como a un náufrago');
      await tap('Seguir');
      await tap('Puerto');
      if (find.text('Barco').evaluate().isEmpty) await t.drag(find.byType(ListView), const Offset(0, -300));
      await t.pump();
      for (final tab in ['Barco', 'Historia', 'Pertrechos']) {
        await tap(tab);
      }
      await tap('Volver al mapa');
      await attack('bandar');
      await until(find.text('Negarte por escrito'));
      await tap('Negarte por escrito');
      await tap('Seguir');
      await fight(Outcome.victory);
      await tap('Continuar');
      expect(find.text('Volver al inicio'), findsOneWidget);
      await tap('Volver al inicio');
      expect(find.text('Tomar el mando'), findsOneWidget);
    });
  }
}
