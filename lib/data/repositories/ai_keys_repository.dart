import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/ai_client.dart';
import '../../services/ai_settings.dart';
import '../../services/key_tester.dart';
import '../../services/lastfm_service.dart';

export '../../services/ai_client.dart' show AiFeature;

/// Las claves y modelos que se editan en «Claves del asistente».
@immutable
class AiKeys {
  final String gemini, groq, tavily, setlist, audd, audiotag, apify;
  final String groqModel, geminiModel;
  const AiKeys({
    this.gemini = '',
    this.groq = '',
    this.tavily = '',
    this.setlist = '',
    this.audd = '',
    this.audiotag = '',
    this.apify = '',
    this.groqModel = '',
    this.geminiModel = '',
  });
}

/// Todo lo que la pantalla de claves necesita de fuera: guardar claves
/// (cifradas), probarlas, el uso de IA del día y Last.fm.
abstract class AiKeysRepository {
  Future<AiKeys> load();

  /// Guarda en el teléfono. [ownKey]: escribiste una clave propia (ya no es
  /// la compartida de un amigo).
  Future<void> save(AiKeys k, {required bool ownKey});

  /// Lo guardado ahora mismo (sin volver a leer el almacenamiento).
  AiKeys get current;

  /// null si la clave funciona; si no, por qué.
  Future<String?> test(String service, String key);

  Future<Map<AiFeature, int>> usage();
  int limitOf(AiFeature f);

  /// El almacenamiento cifrado no respondió: las claves duran hasta cerrar.
  bool get secureFailed;

  ValueListenable<bool> get lastFmConnected;
  ValueListenable<String> get lastFmError;
  String get lastFmUser;
  Future<String?> connectLastFm(
      String key, String secret, String user, String password);
  Future<void> disconnectLastFm();
}

class AppAiKeysRepository implements AiKeysRepository {
  AiSettings get _s => AiSettings.instance;

  @override
  AiKeys get current => AiKeys(
        gemini: _s.geminiKey,
        groq: _s.groqKey,
        tavily: _s.tavilyKey,
        setlist: _s.setlistKey,
        audd: _s.auddKey,
        audiotag: _s.audiotagKey,
        apify: _s.apifyKey,
        groqModel: _s.groqModel,
        geminiModel: _s.geminiModel,
      );

  @override
  Future<AiKeys> load() async {
    await _s.load();
    return current;
  }

  @override
  Future<void> save(AiKeys k, {required bool ownKey}) async {
    if (ownKey) await _s.markFromFriend(false);
    _s.groqKey = k.groq;
    _s.geminiKey = k.gemini;
    _s.tavilyKey = k.tavily;
    _s.setlistKey = k.setlist;
    _s.auddKey = k.audd;
    _s.audiotagKey = k.audiotag;
    _s.apifyKey = k.apify;
    _s.groqModel = k.groqModel;
    _s.geminiModel = k.geminiModel;
    await _s.save();
  }

  @override
  Future<String?> test(String service, String key) =>
      KeyTester.test(service, key);

  @override
  Future<Map<AiFeature, int>> usage() => AiBudget.usage();

  @override
  int limitOf(AiFeature f) => AiBudget.limitOf(f);

  @override
  bool get secureFailed => AiSettings.secureFailed;

  LastFmService get _lfm => LastFmService.instance;

  @override
  ValueListenable<bool> get lastFmConnected => _lfm.connected;
  @override
  ValueListenable<String> get lastFmError => _lfm.lastError;
  @override
  String get lastFmUser => _lfm.user;
  @override
  Future<String?> connectLastFm(
          String key, String secret, String user, String password) =>
      _lfm.connect(key, secret, user, password);
  @override
  Future<void> disconnectLastFm() => _lfm.disconnect();
}

final aiKeysRepositoryProvider =
    Provider<AiKeysRepository>((ref) => AppAiKeysRepository());
