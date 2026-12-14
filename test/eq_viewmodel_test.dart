import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/data/repositories/eq_repository.dart';
import 'package:rockplay/features/eq/eq_viewmodel.dart';

class _FakeEq extends ChangeNotifier implements EqRepository {
  EqSnapshot snap = const EqSnapshot(preset: 'Rock', gains: [0, 0]);
  int suggested = 0;
  final List<String> calls = [];

  @override
  Listenable get changes => this;
  @override
  EqSnapshot read() => snap;
  @override
  List<String> get visiblePresets => const ['Plano', 'Rock'];
  @override
  List<String> get bandLabels => const ['31', '62'];
  @override
  void setEnabled(bool v) {
    snap = EqSnapshot(enabled: v, preset: snap.preset, gains: snap.gains);
    notifyListeners();
  }

  @override
  void applyPreset(String name) {
    calls.add('preset:$name');
    snap = EqSnapshot(preset: name, gains: snap.gains);
    notifyListeners();
  }

  @override
  void setGain(int band, double db) => calls.add('gain:$band:$db');
  @override
  Future<void> suggestCurrent() async => suggested++;
  @override
  Future<double?> measureNoise() async => 62;
  @override
  void setAuto(bool v) {}
  @override
  Future<void> setPerDevice(bool v) async {}
  @override
  void clearNoise() {}
  @override
  Future<void> setAutoNoise(bool v) async {}
}

void main() {
  late _FakeEq fake;
  late ProviderContainer c;
  EqViewModel vm() => c.read(eqViewModelProvider.notifier);
  EqSnapshot st() => c.read(eqViewModelProvider);

  setUp(() {
    fake = _FakeEq();
    c = ProviderContainer(
        overrides: [eqRepositoryProvider.overrideWithValue(fake)]);
    c.listen(eqViewModelProvider, (_, __) {});
  });
  tearDown(() => c.dispose());

  test('sin sugerencia pide una al abrir', () async {
    await Future<void>.delayed(Duration.zero);
    expect(fake.suggested, 1);
  });

  test('refleja los cambios del ecualizador', () {
    expect(st().preset, 'Rock');
    vm().applyPreset('Plano');
    expect(st().preset, 'Plano');
    vm().setEnabled(false);
    expect(st().enabled, isFalse);
    vm().setGain(1, 3);
    expect(fake.calls, ['preset:Plano', 'gain:1:3.0']);
  });

  test('textos de estado y de la medición de ruido', () {
    expect(EqViewModel.statusText('activo'),
        'Activo en las canciones de YouTube y en la radio');
    expect(EqViewModel.statusText(''),
        'Se aplica cuando empiece a sonar una canción');
    expect(EqViewModel.statusText('error: sin permiso'),
        'No se pudo aplicar en YouTube (sin permiso)');
    expect(EqViewModel.noiseMessage(null, 0), 'No pude usar el micrófono.');
    expect(EqViewModel.noiseMessage(61.6, 0.5),
        'Listo: ruido de 62 dB, compensación 50 %.');
  });
}
