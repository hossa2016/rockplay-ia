import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/ai_keys_repository.dart';

export '../../data/repositories/ai_keys_repository.dart'
    show AiKeys, AiKeysRepository, AiFeature;

/// Foto de «Claves del asistente».
class AiKeysState {
  /// Ya se leyeron las claves guardadas.
  final bool ready;

  /// Claves guardadas (para llenar los campos al abrir o tras recibirlas).
  final AiKeys saved;

  const AiKeysState({this.ready = false, this.saved = const AiKeys()});
}

/// ViewModel de «Claves del asistente»: cargar, guardar y probar claves.
/// Los campos de texto y lo que se ve u oculta viven en la pantalla.
class AiKeysViewModel extends Notifier<AiKeysState> {
  AiKeysRepository get repo => ref.read(aiKeysRepositoryProvider);

  @override
  AiKeysState build() {
    Future<void>.microtask(_load);
    return const AiKeysState();
  }

  Future<void> _load() async {
    final k = await repo.load();
    if (ref.mounted) state = AiKeysState(ready: true, saved: k);
  }

  /// Tras recibir claves de un amigo: lo que quedó guardado.
  void refresh() => state = AiKeysState(ready: true, saved: repo.current);

  /// ¿Escribiste una clave de IA propia (distinta de la guardada)?
  static bool isOwnKey(AiKeys before, AiKeys now) =>
      (now.gemini.isNotEmpty && now.gemini != before.gemini) ||
      (now.groq.isNotEmpty && now.groq != before.groq);

  Future<void> save(AiKeys k) async {
    await repo.save(k, ownKey: isOwnKey(repo.current, k));
    if (ref.mounted) state = AiKeysState(ready: true, saved: k);
  }

  /// Servicio de una tarjeta por su nombre («Gemini (Google)» → gemini).
  static String serviceOf(String name) {
    final n = name.toLowerCase();
    for (final s in const ['gemini', 'groq', 'tavily', 'setlist', 'audiotag', 'audd']) {
      if (n.startsWith(s)) return s;
    }
    return 'apify';
  }

  /// Texto del resultado de «Probar».
  static String testMessage(String name, String? err) {
    if (err != null) return '$name: $err';
    return serviceOf(name) == 'audd'
        ? '$name: el formato se ve bien. Para no gastar saldo, se comprueba de verdad la primera vez que reconozcas una canción.'
        : '$name: funciona ✓';
  }

  Future<String> test(String name, String key) async =>
      testMessage(name, await repo.test(serviceOf(name), key));

  Future<Map<AiFeature, int>> usage() => repo.usage();
  int limitOf(AiFeature f) => repo.limitOf(f);

  /// Aviso: con solo Gemini gratis la cuota diaria es muy corta.
  bool get onlyGemini =>
      repo.current.groq.trim().isEmpty && repo.current.gemini.trim().isNotEmpty;

  Future<String?> connectLastFm(
          String key, String secret, String user, String password) =>
      repo.connectLastFm(key, secret, user, password);
}

final aiKeysViewModelProvider =
    NotifierProvider.autoDispose<AiKeysViewModel, AiKeysState>(
        AiKeysViewModel.new);
