import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:rockplay/app_router.dart';
import 'package:rockplay/core/app_routes.dart';
import 'package:rockplay/data/repositories/phone_repository.dart';
import 'package:rockplay/data/repositories/song_list_repository.dart';
import 'package:rockplay/features/help/phone_guide_screen.dart';
import 'package:rockplay/features/song_list/song_list_screen.dart';
import 'package:rockplay/models/song.dart';
import 'package:rockplay/theme/app_theme.dart';

class _FakePhone implements PhoneRepository {
  @override
  Future<void> openAutostart() async {}
  @override
  Future<void> openBattery() async {}
}

class _FakeList implements SongListRepository {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  late GoRouter router;

  Future<void> start(WidgetTester t) async {
    router = createRouter(
      navigatorKey: GlobalKey<NavigatorState>(),
      home: (_) => const Scaffold(body: Text('inicio')),
    );
    addTearDown(router.dispose);
    await t.pumpWidget(ProviderScope(
      overrides: [
        phoneRepositoryProvider.overrideWithValue(_FakePhone()),
        songListRepositoryProvider.overrideWithValue(_FakeList()),
      ],
      child: MaterialApp.router(theme: AppTheme.dark(), routerConfig: router),
    ));
    await t.pumpAndSettle();
  }

  SongListArgs args(String title) => SongListArgs(
      title: title, songs: [Song(title: 'Signos', artist: 'Soda Stereo')]);

  test('cada dirección tiene su pantalla y ninguna se repite', () {
    final wanted = RegExp(r"static const \w+ = '(/[^']*)'")
        .allMatches(File('lib/core/app_routes.dart').readAsStringSync())
        .map((m) => m.group(1)!)
        .toList();
    final r = createRouter(
        navigatorKey: GlobalKey<NavigatorState>(),
        home: (_) => const SizedBox());
    addTearDown(r.dispose);
    final have = [
      for (final x in r.configuration.routes) (x as GoRoute).path
    ];
    expect(have.length, have.toSet().length);
    expect(have.toSet(), wanted.toSet());
  });

  testWidgets('pasa los datos y vuelve con «Atrás»', (t) async {
    await start(t);
    router.openSongList(args('Mi lista')).ignore();
    await t.pumpAndSettle();
    expect(find.text('Mi lista'), findsOneWidget);
    expect(find.text('Signos'), findsOneWidget);
    // El botón Atrás de Android.
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byType(SongListScreen), findsNothing);
    expect(find.text('inicio'), findsOneWidget);
  });

  testWidgets('la misma pantalla se puede abrir dos veces', (t) async {
    await start(t);
    router.openSongList(args('Una')).ignore();
    await t.pumpAndSettle();
    router.openSongList(args('Dos')).ignore();
    await t.pumpAndSettle();
    expect(find.text('Dos'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('Una'), findsOneWidget);
  });

  testWidgets('volver de golpe a Inicio cierra todo', (t) async {
    await start(t);
    router.openSongList(args('Una')).ignore();
    await t.pumpAndSettle();
    router.open<void>(RoutePath.phoneGuide).ignore();
    await t.pumpAndSettle();
    Navigator.of(t.element(find.byType(PhoneGuideScreen)))
        .popUntil((r) => r.isFirst);
    await t.pumpAndSettle();
    expect(find.text('inicio'), findsOneWidget);
    expect(router.canPop(), isFalse);
    // Y se puede seguir navegando.
    router.open<void>(RoutePath.phoneGuide).ignore();
    await t.pumpAndSettle();
    expect(find.byType(PhoneGuideScreen), findsOneWidget);
  });

  testWidgets('devuelve el resultado al cerrar', (t) async {
    await start(t);
    final got = router.open<Object?>(RoutePath.phoneGuide);
    await t.pumpAndSettle();
    Navigator.of(t.element(find.byType(PhoneGuideScreen))).pop('Caifanes');
    await t.pumpAndSettle();
    expect(await got, 'Caifanes');
  });

  testWidgets('sin datos o con una dirección rara no se rompe', (t) async {
    await start(t);
    router.go(RoutePath.songList);
    await t.pumpAndSettle();
    expect(find.text('inicio'), findsOneWidget);
    router.go('/no-existe');
    await t.pumpAndSettle();
    expect(find.text('inicio'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 20)); // guarda el registro
  });

  test('los datos de una pantalla se recuerdan mientras se usan', () {
    final k = ExtraKeeper();
    final a = args('x');
    final id = k.encode(a);
    expect(id, isA<int>());
    expect(k.encode(a), id);
    expect(k.decode(id), same(a));
    expect(k.encode(null), isNull);
    expect(k.decode(null), isNull);
    expect(k.decode(999), isNull);
  });
}
