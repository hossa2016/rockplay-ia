import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/data/repositories/taste_repository.dart';
import 'package:rockplay/features/taste/taste_viewmodel.dart';

class _FakeTaste implements TasteRepository {
  String about = 'grunge';
  String avoid = '';
  int saves = 0;

  @override
  int get maxText => 10;

  @override
  Future<TasteData> load() async => TasteData(
      about: about, avoid: avoid, learn: true, longTerm: const ['Nirvana']);

  @override
  Future<void> save({required String about, required String avoid}) async {
    saves++;
    this.about = about;
    this.avoid = avoid;
  }
}

void main() {
  test('carga lo guardado y lo aprendido', () async {
    final fake = _FakeTaste();
    final c = ProviderContainer(
        overrides: [tasteRepositoryProvider.overrideWithValue(fake)]);
    addTearDown(c.dispose);
    final sub = c.listen(tasteViewModelProvider, (_, __) {});
    addTearDown(sub.close);
    final d = await c.read(tasteViewModelProvider.future);
    expect(d.about, 'grunge');
    expect(d.longTerm, ['Nirvana']);
  });

  test('guarda recortado al máximo y sin espacios de sobra', () async {
    final fake = _FakeTaste();
    final c = ProviderContainer(
        overrides: [tasteRepositoryProvider.overrideWithValue(fake)]);
    addTearDown(c.dispose);
    final sub = c.listen(tasteViewModelProvider, (_, __) {});
    addTearDown(sub.close);
    await c.read(tasteViewModelProvider.future);
    await c
        .read(tasteViewModelProvider.notifier)
        .save('  rock en español de los 90  ', ' baladas ');
    expect(fake.saves, 1);
    expect(fake.about, 'rock en es');
    expect(fake.avoid, 'baladas');
  });
}
