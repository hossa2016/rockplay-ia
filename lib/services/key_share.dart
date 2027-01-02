import 'dart:convert';
import 'dart:math';

import 'ai_settings.dart';
import 'key_vault.dart';
import 'app_log.dart';

/// Compartir las claves del asistente con un amigo: un código «rpk2.…»
/// (va en un QR o por WhatsApp) cifrado con una clave corta que se dice
/// aparte. Sin esa clave el código no sirve, y a las 24 horas vence.
///
/// Los códigos «rpk1.» (clave de 8 caracteres, sin vencimiento) de versiones
/// anteriores se siguen pudiendo abrir.
class KeyShare {
  KeyShare._();

  static const String prefix = 'rpk2.';
  static const String _prefixV1 = 'rpk1.';

  /// Cuánto sirve un código nuevo.
  static const Duration lifetime = Duration(hours: 24);

  /// Letras y números fáciles de dictar (sin 0/O, 1/I/L).
  static const String _abc = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

  /// Largo de la clave: 12 caracteres son unos 59 bits (las de 8 eran unos
  /// 39): con PBKDF2 de 300.000 vueltas, adivinarla por fuerza bruta ya no
  /// es práctico, y el código vence antes.
  static const int pinLength = 12;

  /// Clave nueva. Se muestra como «ABCD-EFGH-JKMN».
  static String newPin([Random? r]) {
    final rnd = r ?? Random.secure();
    return List.generate(pinLength, (_) => _abc[rnd.nextInt(_abc.length)]).join();
  }

  /// «abcd efgh», «ABCD-EFGH» → «ABCDEFGH».
  static String normPin(String s) =>
      s.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  /// En grupos de 4: «ABCD-EFGH-JKMN».
  static String showPin(String pin) => pin.length % 4 == 0 && pin.length > 4
      ? [for (var i = 0; i < pin.length; i += 4) pin.substring(i, i + 4)].join('-')
      : pin;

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
    'ai_audiotag_key': 'AudioTag',
  };

  static Future<String> pack(Map<String, String> keys, String pin,
      {DateTime? now}) async {
    final exp = (now ?? DateTime.now()).add(lifetime).millisecondsSinceEpoch;
    // El vencimiento va dentro de lo cifrado: no se puede cambiar sin la clave.
    final box = await KeyVault.seal(
        jsonEncode({'exp': exp, 'k': keys}), normPin(pin));
    final raw = base64Url.encode(utf8.encode(jsonEncode(box)));
    return prefix + raw.replaceAll('=', '');
  }

  /// Busca un código dentro de un texto (por ejemplo, un mensaje de WhatsApp).
  static String? find(String text) =>
      RegExp(r'rpk[12]\.[A-Za-z0-9_\-]{20,}').firstMatch(text)?.group(0);

  /// Las claves del código, o null si la clave corta no es la correcta, el
  /// código está dañado o ya venció.
  static Future<Map<String, String>?> unpack(String code, String pin,
      {DateTime? now}) async {
    try {
      final c = code.trim();
      final v2 = c.startsWith(prefix);
      // Los códigos viejos «rpk1.» (clave corta y sin vencimiento) ya no se
      // aceptan: un código olvidado en un chat podía abrirse a la fuerza.
      if (!v2) return null;
      var raw = c.substring(prefix.length);
      while (raw.length % 4 != 0) {
        raw += '=';
      }
      final box = jsonDecode(utf8.decode(base64Url.decode(raw)));
      if (box is! Map) return null;
      final txt = await KeyVault.open(box.cast<String, dynamic>(), normPin(pin));
      if (txt == null) return null;
      var m = jsonDecode(txt);
      if (m is! Map) return null;
      if (v2) {
        final exp = m['exp'];
        if (exp is! int ||
            (now ?? DateTime.now()).millisecondsSinceEpoch > exp) {
          return null;
        }
        m = m['k'];
        if (m is! Map) return null;
      }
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
