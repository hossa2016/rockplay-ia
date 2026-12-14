import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/data/repositories/ai_keys_repository.dart';
import 'package:rockplay/features/ai_keys/ai_keys_viewmodel.dart';

class _FakeKeys extends Fake implements AiKeysRepository {
  AiKeys stored = const AiKeys(gemini: 'AIza-viejo', groq: '');
  bool? lastOwn;
  final List<String> tested = [];

  @override
  Future<AiKeys> load() async => stored;
  @override
  AiKeys get current => stored;
  @override
  Future<void> save(AiKeys k, {required bool ownKey}) async {
    stored = k;
    lastOwn = ownKey;
  }

  @override
  Future<String?> test(String service, String key) async {
    tested.add(service);
    return key == 'mala' ? 'clave no válida' : null;
  }

  @override
  ValueListenable<bool> get lastFmConnected => ValueNotifier(false);
}

void main() {
  late _FakeKeys fake;
  late ProviderContainer c;
  AiKeysViewModel vm() => c.read(aiKeysViewModelProvider.notifier);
  AiKeysState st() => c.read(aiKeysViewModelProvider);

  setUp(() {
    fake = _FakeKeys();
    c = ProviderContainer(
        overrides: [aiKeysRepositoryProvider.overrideWithValue(fake)]);
    c.listen(aiKeysViewModelProvider, (_, __) {});
  });
  tearDown(() => c.dispose());

  test('carga las claves guardadas', () async {
    expect(st().ready, isFalse);
    await Future<void>.delayed(Duration.zero);
    expect(st().ready, isTrue);
    expect(st().saved.gemini, 'AIza-viejo');
  });

  test('una clave de IA nueva propia deja de ser «de un amigo»', () async {
    await vm().save(const AiKeys(gemini: 'AIza-nuevo'));
    expect(fake.lastOwn, isTrue);
    await vm().save(const AiKeys(gemini: 'AIza-nuevo', tavily: 'tvly-1'));
    expect(fake.lastOwn, isFalse);
    expect(st().saved.tavily, 'tvly-1');
  });

  test('«Probar» reconoce el servicio y arma el mensaje', () async {
    expect(await vm().test('Gemini (Google)', 'ok'), 'Gemini (Google): funciona ✓');
    expect(await vm().test('Groq', 'mala'), 'Groq: clave no válida');
    expect(await vm().test('AudD (reconocer canciones)', 'ok'),
        startsWith('AudD (reconocer canciones): el formato se ve bien'));
    expect(fake.tested, ['gemini', 'groq', 'audd']);
    expect(AiKeysViewModel.serviceOf('Apify (Instagram de tus bares)'), 'apify');
    expect(AiKeysViewModel.serviceOf('setlist.fm (previa del concierto)'), 'setlist');
  });

  test('avisa si solo hay Gemini', () async {
    expect(vm().onlyGemini, isTrue);
    fake.stored = const AiKeys(gemini: 'a', groq: 'g');
    expect(vm().onlyGemini, isFalse);
  });
}
