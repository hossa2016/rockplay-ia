import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/features/settings/settings_viewmodel.dart';
import 'package:rockplay/data/repositories/settings_repository.dart';

/// Repositorio falso: solo lo que usa el ViewModel.
class _FakeSettings extends Fake implements SettingsRepository {
  final ChangeNotifier _n = ChangeNotifier();
  bool saver = false, system = false, nightOn = true, dev = false;
  String? night = 'Foo Fighters';
  int max = 40;

  void ping() => _n.notifyListeners(); // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member

  @override
  Listenable get changes => _n;
  @override
  Future<void> load() async {}
  @override
  bool get generalMode => false;
  @override
  String get appName => 'RockPlay IA';
  @override
  String get myArtistsLabel => 'Mis bandas';
  @override
  AppStyle get style => AppStyle.clasico;
  @override
  String styleLabel(AppStyle s) => 'Clásico';
  @override
  String get geminiKey => '';
  @override
  String get groqKey => 'gsk';
  @override
  bool get eqEnabled => true;
  @override
  String get eqPreset => 'Rock';
  @override
  bool get loudness => true;
  @override
  int get fadeMode => 1;
  @override
  List<String> get fadeLabels => const ['Sin transición', 'Suave', 'Larga'];
  @override
  bool get djOn => true;
  @override
  int get djEvery => 3;
  @override
  String get station => '';
  @override
  List<String> get blockedNames => const ['Nickelback'];
  @override
  bool get autoContinue => true;
  @override
  bool get btResume => true;
  @override
  bool get autoSave => false;
  @override
  bool get pocketMode => false;
  @override
  bool get batterySaver => saver;
  @override
  bool get systemSaver => system;
  @override
  Future<void> setSaver(bool v) async => saver = v;
  @override
  String? get concertNight => night;
  @override
  bool get concertNightOn => nightOn;
  @override
  Future<void> setConcertNightOn(bool v) async => nightOn = v;
  @override
  bool get habitReminders => true;
  @override
  bool get autoBrowse => true;
  @override
  Future<int> cacheBytes() async => 1024;
  @override
  bool get videoOnMobile => true;
  @override
  Future<DateTime?> lastBackup() async => null;
  @override
  Future<bool> backupDue() async => true;
  @override
  bool get devMode => dev;
  @override
  Future<void> setDevMode(bool v) async => dev = v;
  @override
  int get maxSongs => max;
  @override
  Future<void> setMaxSongs(int n) async => max = n;
  @override
  int get mixSongs => 500;
  @override
  int get mixArtists => 100;
  @override
  bool get showTips => false;
}

void main() {
  late _FakeSettings fake;
  late ProviderContainer c;

  setUp(() {
    fake = _FakeSettings();
    c = ProviderContainer(
        overrides: [settingsRepositoryProvider.overrideWithValue(fake)]);
    c.listen(settingsViewModelProvider, (_, __) {});
  });
  tearDown(() => c.dispose());

  test('arma los textos de la pantalla', () async {
    await c.read(settingsViewModelProvider.notifier).refresh();
    final s = c.read(settingsViewModelProvider);
    expect(s.aiLabel, 'Groq activa');
    expect(s.eqLabel, 'Activo · Rock');
    expect(s.fadeLabel, 'Suave');
    expect(s.blockedLabel, '1 artista bloqueado');
    expect(s.stationLabel, 'Sin nombre · habla cada 3 canciones');
    expect(s.cacheBytes, 1024);
    expect(s.backupDue, isTrue);
    expect(s.backupLabel(DateTime(2026, 12, 13)), 'Nunca la has hecho');
  });

  test('apagar el ahorro apaga también la noche de concierto', () async {
    fake.saver = true;
    final vm = c.read(settingsViewModelProvider.notifier);
    expect(await vm.setBatterySaver(false), isNull);
    expect(fake.saver, isFalse);
    expect(fake.nightOn, isFalse);
  });

  test('con el ahorro del teléfono no se puede apagar aquí', () async {
    fake.system = true;
    fake.saver = true;
    final msg =
        await c.read(settingsViewModelProvider.notifier).setBatterySaver(false);
    expect(msg, isNotNull);
    expect(fake.saver, isTrue);
  });

  test('7 toques seguidos activan el modo para desarrolladores', () {
    final vm = c.read(settingsViewModelProvider.notifier);
    final t0 = DateTime(2026, 12, 13, 10);
    for (var i = 0; i < 6; i++) {
      expect(vm.versionTap(t0.add(Duration(milliseconds: 500 * i))), isNull);
    }
    expect(vm.versionTap(t0.add(const Duration(seconds: 3))), isTrue);
    expect(fake.dev, isTrue);
  });

  test('cambiar el tamaño de las listas se ve en la foto', () async {
    await c.read(settingsViewModelProvider.notifier).setMaxSongs(80);
    expect(c.read(settingsViewModelProvider).maxSongs, 80);
  });

  test('un cambio en un ajuste rehace la foto', () {
    fake.max = 60;
    fake.ping();
    expect(c.read(settingsViewModelProvider).maxSongs, 60);
  });
}
