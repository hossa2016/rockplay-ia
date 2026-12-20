import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/data/repositories/mode_repository.dart';
import 'package:rockplay/features/mode/mode_pick_screen.dart';
import 'package:rockplay/theme/app_theme.dart';

class _FakeMode implements ModeRepository {
  final picked = <MusicMode>[];
  @override
  final ValueNotifier<MusicMode> mode = ValueNotifier(MusicMode.rock);
  @override
  Future<void> set(MusicMode m) async => picked.add(m);
  @override
  final ValueListenable<List<String>> favGenres = ValueNotifier(const []);
  @override
  List<String> get allGenres => const ['Salsa'];
  @override
  Future<void> setGenres(List<String> g) async {}
  @override
  final ValueListenable<String> brand = ValueNotifier('Pulso');
  @override
  Future<void> setBrand(String b) async {}
  @override
  final ValueListenable<String> userName = ValueNotifier('');
  @override
  Future<void> setUserName(String n) async {}
}

void main() {
  testWidgets('la primera vez guarda el modo elegido', (t) async {
    final fake = _FakeMode();
    await t.pumpWidget(ProviderScope(
      overrides: [modeRepositoryProvider.overrideWithValue(fake)],
      child: MaterialApp(theme: AppTheme.dark(), home: const ModePickScreen()),
    ));
    await t.pump();
    await t.tap(find.byType(ModeOption).last);
    await t.pump();
    final go = find.text('Continuar');
    await t.ensureVisible(go);
    await t.tap(go);
    expect(fake.picked, [MusicMode.general]);
  });
}
