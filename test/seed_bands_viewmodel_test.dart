import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/features/taste/seed_bands_viewmodel.dart';

class _FakeSeed implements SeedRepository {
  List<String> saved = const ['Soda Stereo', 'Los Prisioneros'];
  List<String>? wrote;
  @override
  List<SeedGroup> groups() => const [
        (title: 'Rock en español', artists: ['Soda Stereo', 'Caifanes']),
      ];
  @override
  Future<List<String>> load() async => saved;
  @override
  Future<void> save(List<String> names) async => wrote = names;
  @override
  String get title => 'Elige tus bandas';
  @override
  String get otherLabel => 'Otra banda';
}

void main() {
  late _FakeSeed fake;
  late ProviderContainer c;
  SeedBandsViewModel vm() => c.read(seedBandsViewModelProvider.notifier);
  SeedState st() => c.read(seedBandsViewModelProvider);

  setUp(() {
    fake = _FakeSeed();
    c = ProviderContainer(
        overrides: [seedRepositoryProvider.overrideWithValue(fake)]);
    c.listen(seedBandsViewModelProvider, (_, __) {});
  });
  tearDown(() => c.dispose());

  test('carga lo guardado; lo que no está en los grupos va a «a mano»',
      () async {
    await Future<void>.delayed(Duration.zero);
    expect(st().selected, {'Soda Stereo', 'Los Prisioneros'});
    expect(st().custom, ['Los Prisioneros']);
    expect(st().button, 'Elige 1 más');
  });

  test('marcar, agregar a mano y guardar', () async {
    await Future<void>.delayed(Duration.zero);
    vm().toggle('Caifanes', true);
    expect(st().left, 0);
    expect(st().button, 'Listo (3)');
    expect(vm().addCustom('  '), isFalse);
    expect(vm().addCustom(' Aterciopelados '), isTrue);
    expect(vm().addCustom('Aterciopelados'), isTrue);
    expect(st().custom, ['Los Prisioneros', 'Aterciopelados']);
    vm().toggle('Soda Stereo', false);
    await vm().save();
    expect(fake.wrote, unorderedEquals(['Los Prisioneros', 'Caifanes', 'Aterciopelados']));
  });
}
