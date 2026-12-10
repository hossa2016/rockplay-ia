import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/services/playlist_service.dart';
import 'package:rockplay/widgets/add_to_playlist.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<ImportTarget?> open(WidgetTester t, Future<void> Function() act,
      {bool existing = false}) async {
    ImportTarget? got;
    var done = false;
    await t.pumpWidget(MaterialApp(
      home: Scaffold(body: Builder(
        builder: (c) => TextButton(
          onPressed: () async {
            got = await pickImportTarget(c, 3, existing: existing);
            done = true;
          },
          child: const Text('abrir'),
        ),
      )),
    ));
    // Las preferencias se abren de verdad (fuera del reloj falso del test).
    await t.runAsync(() => PlaylistService.instance.all());
    await t.tap(find.text('abrir'));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await t.pumpAndSettle();
    expect(
        find.text(existing
            ? '¿En qué lista guardo las 3 canciones?'
            : '¿Dónde guardo las 3 canciones?'),
        findsOneWidget);
    await act();
    await t.pumpAndSettle();
    expect(done, isTrue);
    return got;
  }

  testWidgets('lista nueva con nombre', (t) async {
    final r = await open(t, () async {
      await t.tap(find.text('En una lista nueva'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'Mis clásicos');
      await t.tap(find.text('Crear'));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    });
    expect(r?.list?.name, 'Mis clásicos');
    final all = await t.runAsync(() => PlaylistService.instance.all());
    expect(all!.map((p) => p.name), contains('Mis clásicos'));
  });

  testWidgets('solo Mis MP3', (t) async {
    final r = await open(t, () async {
      await t.tap(find.text('Solo en «Mis MP3»'));
    });
    expect(r, isNotNull);
    expect(r!.list, isNull);
  });

  testWidgets('MP3 que ya tienes: sin «Solo en Mis MP3»', (t) async {
    final r = await open(t, () async {
      expect(find.text('Solo en «Mis MP3»'), findsNothing);
      await t.tap(find.text('En una lista nueva'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'Rock viejo');
      await t.tap(find.text('Crear'));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    }, existing: true);
    expect(r?.list?.name, 'Rock viejo');
  });
}
