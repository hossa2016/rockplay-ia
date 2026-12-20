import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/features/amp/amp_viewmodel.dart';

class _FakeAmp implements AmpRepository {
  AmpTuner? saved;
  @override
  Future<AmpTuner> load() async => const AmpTuner(gain: 0.8);
  @override
  Future<void> save(AmpTuner t) async => saved = t;
  @override
  List<String> nearest(AmpTuner t) => t.gain > 0.7 ? ['Metal', 'Punk'] : ['Pop rock'];
}

void main() {
  test('carga, guarda cada cambio y dice a qué suena', () async {
    final fake = _FakeAmp();
    final c = ProviderContainer(overrides: [ampRepositoryProvider.overrideWithValue(fake)]);
    addTearDown(c.dispose);
    c.listen(ampViewModelProvider, (_, __) {});
    expect(c.read(ampViewModelProvider), isNull);
    await Future<void>.delayed(Duration.zero);
    final t = c.read(ampViewModelProvider)!;
    expect(t.gain, 0.8);
    final vm = c.read(ampViewModelProvider.notifier);
    expect(vm.soundsLike, ''); // apagado
    await vm.set(t.copyWith(enabled: true));
    expect(fake.saved!.enabled, isTrue);
    expect(vm.soundsLike, 'Ahora suena más a: Metal, Punk.');
    await vm.set(c.read(ampViewModelProvider)!.copyWith(gain: 0.2));
    expect(vm.soundsLike, 'Ahora suena más a: Pop rock.');
  });
}
