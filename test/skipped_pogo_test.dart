import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/data/repositories/pogo_repository.dart';
import 'package:rockplay/features/pogo/pogo_screen.dart';
import 'package:rockplay/features/skipped/skipped_viewmodel.dart';
import 'package:rockplay/theme/app_theme.dart';

class _FakeSkipped implements SkippedRepository {
  int n = 5;
  List<String> named = ['A', 'B', 'A', 'C'];
  @override
  int get total => n;
  @override
  List<String> names() => named;
  @override
  List<String> session() => const ['Canción X: embed 150'];
  @override
  Future<void> clear() async {
    n = 0;
    named = [];
  }
}

class _FakePogo implements PogoRepository {
  final String? url;
  var stopped = false;
  _FakePogo(this.url);
  @override
  Future<String?> start() async => url;
  @override
  Future<void> stop() async => stopped = true;
  @override
  final ValueListenable<List<String>> log = ValueNotifier(const ['Ana: De música ligera']);
}

Widget _app(PogoRepository p) => ProviderScope(
      overrides: [pogoRepositoryProvider.overrideWithValue(p)],
      child: MaterialApp(theme: AppTheme.dark(), home: const PogoScreen()),
    );

void main() {
  test('versiones reemplazadas: agrupa repetidas, lo último primero', () {
    final s = SkippedState.from(5, ['A', 'B', 'A', 'C'], const []);
    expect(s.saved, ['C', 'A  (2 versiones)', 'B']);
    expect(s.unnamed, 1);
    expect(s.empty, isFalse);
    expect(SkippedState.from(0, const [], const []).empty, isTrue);
  });

  test('«Olvidar todas» deja la lista vacía', () async {
    final c = ProviderContainer(overrides: [
      skippedRepositoryProvider.overrideWithValue(_FakeSkipped()),
    ]);
    addTearDown(c.dispose);
    c.listen(skippedViewModelProvider, (_, __) {});
    expect(c.read(skippedViewModelProvider).total, 5);
    await c.read(skippedViewModelProvider.notifier).clear();
    final s = c.read(skippedViewModelProvider);
    expect(s.total, 0);
    expect(s.session, isNotEmpty); // lo de la sesión no se borra
  });

  testWidgets('Pogo sin wifi explica qué hacer', (t) async {
    await t.pumpWidget(_app(_FakePogo(null)));
    await t.pump();
    expect(find.textContaining('Conéctate a un wifi'), findsOneWidget);
  });

  testWidgets('Pogo con wifi muestra la dirección y lo que pusieron', (t) async {
    final p = _FakePogo('http://192.168.1.5:8080');
    await t.pumpWidget(_app(p));
    await t.pump();
    expect(find.text('http://192.168.1.5:8080'), findsOneWidget);
    expect(find.text('Ana: De música ligera'), findsOneWidget);
  });
}
