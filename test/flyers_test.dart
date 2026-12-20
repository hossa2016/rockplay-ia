import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/features/flyers/flyers_screen.dart';
import 'package:rockplay/features/flyers/flyers_viewmodel.dart';
import 'package:rockplay/theme/app_theme.dart';

class _FakeFlyers implements FlyerRepository {
  List<Flyer> list = [
    Flyer(band: 'Aterciopelados', venue: 'Teatro Colsubsidio', time: '8 pm', date: DateTime(2027, 2, 14)),
  ];
  @override
  Future<Flyer> parse(String text) async => const Flyer(band: 'Leído', city: 'Cali');
  @override
  Future<List<Flyer>> upcoming() async => list;
  @override
  Future<void> add(Flyer f) async => list = [f, ...list];
  @override
  Future<void> remove(Flyer f) async => list = list.where((x) => x != f).toList();
  @override
  DateTime now() => DateTime(2026, 12, 20);
}

void main() {
  test('fecha y subtítulo del flyer', () {
    expect(FlyerLogic.date(null), 'Sin fecha');
    expect(FlyerLogic.date(DateTime(2027, 2, 14)), '14 feb 2027');
    expect(FlyerLogic.subtitle(Flyer(band: 'X', time: '8 pm', city: 'Bogotá', date: DateTime(2027, 1, 3))),
        '3 ene 2027 · 8 pm · Bogotá');
  });

  test('sin banda no se guarda; con banda se limpian los espacios', () {
    expect(FlyerLogic.build(band: '   '), isNull);
    final f = FlyerLogic.build(band: ' Caifanes ', venue: ' Movistar ', raw: 'texto')!;
    expect(f.band, 'Caifanes');
    expect(f.venue, 'Movistar');
    expect(f.raw, 'texto');
  });

  testWidgets('el buzón muestra los flyers y borra', (t) async {
    final fake = _FakeFlyers();
    await t.pumpWidget(ProviderScope(
      overrides: [flyerRepositoryProvider.overrideWithValue(fake)],
      child: MaterialApp(theme: AppTheme.dark(), home: const FlyersScreen()),
    ));
    await t.pump();
    expect(find.text('Aterciopelados'), findsOneWidget);
    expect(find.text('14 feb 2027 · 8 pm · Teatro Colsubsidio'), findsOneWidget);
    await t.tap(find.byTooltip('Borrar'));
    await t.pump();
    await t.pump();
    expect(find.text('Todavía no hay flyers guardados.'), findsOneWidget);
  });

  testWidgets('el flyer compartido llega leído', (t) async {
    await t.pumpWidget(ProviderScope(
      overrides: [flyerRepositoryProvider.overrideWithValue(_FakeFlyers())],
      child: MaterialApp(theme: AppTheme.dark(), home: const FlyerConfirmScreen(text: 'flyer')),
    ));
    await t.pump();
    expect(find.text('Leído'), findsOneWidget);
    expect(find.text('Cali'), findsOneWidget);
  });
}
