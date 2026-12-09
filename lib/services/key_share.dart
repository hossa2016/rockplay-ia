import 'dart:convert';
import 'dart:math';

import 'ai_settings.dart';
import 'key_vault.dart';
import 'app_log.dart';

/// Compartir las claves del asistente con un amigo: un código «rpk1.…»
/// (va en un QR o por WhatsApp) cifrado con una clave corta que se dice
/// aparte. Sin esa clave el código no sirve.
class KeyShare {
  KeyShare._();

  static const String prefix = 'rpk1.';

  /// Letras y números fáciles de dictar (sin 0/O, 1/I/L).
  static const String _abc = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

  /// Clave nueva de 8 caracteres (~39 bits). Se muestra como «ABCD-EFGH».
  static String newPin([Random? r]) {
    final rnd = r ?? Random.secure();
    return List.generate(8, (_) => _abc[rnd.nextInt(_abc.length)]).join();
  }

  /// «abcd efgh», «ABCD-EFGH» → «ABCDEFGH».
  static String normPin(String s) =>
      s.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  static String showPin(String pin) =>
      pin.length == 8 ? '${pin.substring(0, 4)}-${pin.substring(4)}' : pin;

  /// Solo las claves que tienen algo.
  static Map<String, String> currentKeys() {
    final m = AiSettings.instance.keysMap();
    m.removeWhere((_, v) => v.trim().isEmpty);
    return m;
  }

  /// De pago o con saldo limitado: no van marcadas por defecto.
  static const Set<String> paid = {
    'ai_audd_key',
    'ai_apify_key',
    'ai_tavily_key',
  };

  /// Nombre legible de cada clave.
  static const Map<String, String> names = {
    'ai_groq_key': 'Groq',
    'ai_gemini_key': 'Gemini',
    'ai_tavily_key': 'Tavily',
    'ai_apify_key': 'Apify',
    'ai_setlist_key': 'setlist.fm',
    'ai_audd_key': 'AudD',
  };

  static Future<String> pack(Map<String, String> keys, String pin) async {
    final box = await KeyVault.seal(jsonEncode(keys), normPin(pin));
    final raw = base64Url.encode(utf8.encode(jsonEncode(box)));
    return prefix + raw.replaceAll('=', '');
  }

  /// Busca un código dentro de un texto (por ejemplo, un mensaje de WhatsApp).
  static String? find(String text) =>
      RegExp(r'rpk1\.[A-Za-z0-9_\-]{20,}').firstMatch(text)?.group(0);

  /// Las claves del código, o null si la clave corta no es la correcta o el
  /// código está dañado.
  static Future<Map<String, String>?> unpack(String code, String pin) async {
    try {
      var raw = code.trim().substring(prefix.length);
      while (raw.length % 4 != 0) {
        raw += '=';
      }
      final box = jsonDecode(utf8.decode(base64Url.decode(raw)));
      if (box is! Map) return null;
      final txt = await KeyVault.open(box.cast<String, dynamic>(), normPin(pin));
      if (txt == null) return null;
      final m = jsonDecode(txt);
      if (m is! Map) return null;
      final out = <String, String>{};
      for (final e in m.entries) {
        if (names.containsKey(e.key) && e.value is String && (e.value as String).isNotEmpty) {
          out[e.key as String] = e.value as String;
        }
      }
      return out;
    } catch (err) {
      AppLog.w('key_share', err);
      return null;
    }
  }
}
