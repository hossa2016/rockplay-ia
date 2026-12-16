import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'prefs.dart';
import 'app_log.dart';

/// Claves y opciones del asistente. Se guardan solo en este teléfono; las
/// claves, cifradas (almacenamiento seguro de Android).
class AiSettings {
  AiSettings._();
  static final AiSettings instance = AiSettings._();

  static const String defaultGroqModel = 'openai/gpt-oss-120b';
  static const String defaultGeminiModel = 'gemini-flash-latest';

  String groqKey = '';
  String geminiKey = '';
  /// Buscador web gratuito (1.000 búsquedas al mes) para los conciertos.
  String tavilyKey = '';
  /// Apify: lee el Instagram de tus bares (crédito gratis mensual).
  String apifyKey = '';
  /// setlist.fm: setlists de los conciertos (gratis, uso no comercial).
  String setlistKey = '';
  /// AudD: reconoce la canción que suena (por el micrófono). De pago.
  String auddKey = '';
  /// AudioTag: también reconoce canciones; gratis (uso no comercial).
  String audiotagKey = '';
  String groqModel = defaultGroqModel;
  String geminiModel = defaultGeminiModel;
  bool learn = true;
  static const List<int> maxOptions = [20, 40, 60, 80, 100];
  // 40 por defecto (antes 100): más rápido, menos canciones inventadas y
  // menos consultas a Deezer al verificarlas.
  int maxSongs = 40;
  bool _loaded = false;

  static const FlutterSecureStorage _sec = FlutterSecureStorage(
      aOptions: AndroidOptions(encryptedSharedPreferences: true));
  static const List<String> keyNames = [
    'ai_groq_key',
    'ai_gemini_key',
    'ai_tavily_key',
    'ai_apify_key',
    'ai_setlist_key',
    'ai_audd_key',
    'ai_audiotag_key',
  ];

  /// Claves que no se pudieron leer (fallo del almacenamiento cifrado):
  /// no se sobrescriben con vacío al guardar.
  static final Set<String> _unreadable = {};

  /// Lee una clave cifrada; si aún estaba en texto plano, la mueve.
  static Future<String> _readKey(SharedPreferences sp, String k) async {
    try {
      final v = await _sec.read(key: k);
      if (v != null) return v;
      final old = sp.getString(k);
      if (old != null) {
        await _sec.write(key: k, value: old);
        await sp.remove(k);
        return old;
      }
    } catch (err) {
      AppLog.w('ai_settings', err);
      // Una clave vieja en texto plano se usa en esta sesión, pero no se
      // vuelve a escribir así.
      final plain = sp.getString(k);
      if (plain == null) _unreadable.add(k);
      secureFailed = true;
      return plain ?? '';
    }
    return '';
  }

  /// El almacenamiento cifrado falló: las claves nuevas solo viven en la
  /// memoria hasta cerrar la app (nunca se guardan en texto plano).
  static bool secureFailed = false;

  static Future<void> _writeKey(SharedPreferences sp, String k, String v) async {
    // Si no se pudo leer y sigue vacía, se deja la que hay guardada.
    if (v.isEmpty && _unreadable.contains(k)) return;
    _unreadable.remove(k);
    try {
      await _sec.write(key: k, value: v);
      await sp.remove(k);
    } catch (err) {
      AppLog.w('ai_settings', err);
      // Antes se guardaba en texto plano: ya no. Queda solo en memoria.
      secureFailed = true;
    }
  }

  /// Claves actuales (para la copia de seguridad, si el usuario lo pide).
  Map<String, String> keysMap() => {
        'ai_groq_key': groqKey,
        'ai_gemini_key': geminiKey,
        'ai_tavily_key': tavilyKey,
        'ai_apify_key': apifyKey,
        'ai_setlist_key': setlistKey,
        'ai_audd_key': auddKey,
        'ai_audiotag_key': audiotagKey,
      };

  /// Restaura claves desde una copia.
  Future<void> restoreKeys(Map<String, dynamic> m) async {
    String g(String k, String cur) =>
        (m[k] is String && (m[k] as String).isNotEmpty) ? m[k] as String : cur;
    groqKey = g('ai_groq_key', groqKey);
    geminiKey = g('ai_gemini_key', geminiKey);
    tavilyKey = g('ai_tavily_key', tavilyKey);
    apifyKey = g('ai_apify_key', apifyKey);
    setlistKey = g('ai_setlist_key', setlistKey);
    auddKey = g('ai_audd_key', auddKey);
    audiotagKey = g('ai_audiotag_key', audiotagKey);
    await save();
  }

  /// Las claves de IA llegaron de un amigo (QR): la cuota gratis la
  /// comparten varios teléfonos.
  bool fromFriend = false;

  Future<void> markFromFriend(bool v) async {
    fromFriend = v;
    try {
      final sp = await Prefs.get();
      await sp.setBool('ai_keys_from_friend_v1', v);
    } catch (e) { AppLog.w('ai_settings', e); }
  }

  Future<void> load() async {
    if (_loaded) return;
    try {
      final sp = await Prefs.get();
      fromFriend = sp.getBool('ai_keys_from_friend_v1') ?? false;
      groqKey = await _readKey(sp, 'ai_groq_key');
      geminiKey = await _readKey(sp, 'ai_gemini_key');
      tavilyKey = await _readKey(sp, 'ai_tavily_key');
      apifyKey = await _readKey(sp, 'ai_apify_key');
      setlistKey = await _readKey(sp, 'ai_setlist_key');
      auddKey = await _readKey(sp, 'ai_audd_key');
      audiotagKey = await _readKey(sp, 'ai_audiotag_key');
      groqModel = sp.getString('ai_groq_model') ?? defaultGroqModel;
      // Modelos que Groq ya retiró: usa el actual.
      if (groqModel == 'llama-3.3-70b-versatile' ||
          groqModel == 'llama-3.1-8b-instant') {
        groqModel = defaultGroqModel;
      }
      geminiModel = sp.getString('ai_gemini_model') ?? defaultGeminiModel;
      learn = sp.getBool('ai_learn') ?? true;
      maxSongs = (sp.getInt('ai_max') ?? 40).clamp(20, 100);
    } catch (e) { AppLog.w('ai_settings', e); }
    _loaded = true;
  }

  Future<void> save() async {
    try {
      final sp = await Prefs.get();
      await _writeKey(sp, 'ai_groq_key', groqKey.trim());
      await _writeKey(sp, 'ai_gemini_key', geminiKey.trim());
      await _writeKey(sp, 'ai_tavily_key', tavilyKey.trim());
      await _writeKey(sp, 'ai_apify_key', apifyKey.trim());
      await _writeKey(sp, 'ai_setlist_key', setlistKey.trim());
      await _writeKey(sp, 'ai_audd_key', auddKey.trim());
      await _writeKey(sp, 'ai_audiotag_key', audiotagKey.trim());
      await sp.setString('ai_groq_model',
          groqModel.trim().isEmpty ? defaultGroqModel : groqModel.trim());
      await sp.setString('ai_gemini_model',
          geminiModel.trim().isEmpty ? defaultGeminiModel : geminiModel.trim());
      await sp.setBool('ai_learn', learn);
      await sp.setInt('ai_max', maxSongs);
    } catch (e) { AppLog.w('ai_settings', e); }
  }
}
