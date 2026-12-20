import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/features/data/data_viewmodel.dart';

class _FakeData implements DataRepository {
  DataPrefs saved = const DataPrefs(cacheMb: 100);
  int bytes = 5 * 1024 * 1024;
  final videoChecks = <bool>[];

  @override
  List<int> get limitsMb => const [50, 100, 250, 500, 1000];
  @override
  Future<DataPrefs> load() async => saved;
  @override
  Future<void> save(DataPrefs p, {bool video = false}) async {
    saved = p;
    videoChecks.add(video);
    if (p.cacheMb == 0) bytes = 0;
  }

  @override
  Future<int> sizeBytes() async => bytes;
  @override
  Future<void> clearCache() async => bytes = 0;
  @override
  List<String> skipped() => const [];
}

void main() {
  late _FakeData fake;
  late ProviderContainer c;
  DataViewModel vm() => c.read(dataViewModelProvider.notifier);
  DataState st() => c.read(dataViewModelProvider);

  setUp(() {
    fake = _FakeData();
    c = ProviderContainer(overrides: [dataRepositoryProvider.overrideWithValue(fake)]);
    c.listen(dataViewModelProvider, (_, __) {});
  });
  tearDown(() => c.dispose());

  test('tamaños legibles', () {
    expect(DataState.size(812 * 1024), '812 KB');
    expect(DataState.size((3.4 * 1024 * 1024).round()), '3,4 MB');
    expect(DataState.limitLabel(1000), '1 GB');
    expect(DataState.limitLabel(250), '250 MB');
  });

  test('carga lo guardado y el espacio en uso', () async {
    await Future<void>.delayed(Duration.zero);
    expect(st().prefs.cacheMb, 100);
    expect(DataState.size(st().bytes), '5,0 MB');
  });

  test('cambiar ajustes guarda; solo los de video revisan la calidad', () async {
    await Future<void>.delayed(Duration.zero);
    await vm().setCache(0);
    expect(fake.saved.cacheMb, 0);
    expect(st().bytes, 0);
    await vm().setNoMobileImages(true);
    await vm().setLowVideoMobile(true);
    await vm().setVideoOnMobile(true);
    expect(fake.saved.noMobileImages && fake.saved.lowVideoMobile && fake.saved.videoOnMobile,
        isTrue);
    expect(fake.videoChecks, [false, false, true, true]);
  });

  test('borrar el caché actualiza lo que se ve', () async {
    await Future<void>.delayed(Duration.zero);
    await vm().clearCache();
    expect(st().bytes, 0);
  });
}
