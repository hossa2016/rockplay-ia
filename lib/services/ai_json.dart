import 'dart:convert';

import 'ai_client.dart';
import 'ai_settings.dart';
import 'app_log.dart';

/// Pide un JSON a la IA (Gemini y, si falla, Groq). Null si no hay clave o
/// ninguna respondió bien.
class AiJson {
  AiJson._();

  static Future<bool> available() async {
    await AiSettings.instance.load();
    final s = AiSettings.instance;
    return s.geminiKey.trim().isNotEmpty || s.groqKey.trim().isNotEmpty;
  }

  static Future<dynamic> ask(String system, String user,
      {AiFeature feature = AiFeature.otros}) async {
    if (!await available()) return null;
    final msgs = [AiMessage(true, user)];
    // 25 s: una letra entera para traducir no cabía en 15.
    const t = Duration(seconds: 25);
    final tries = <Future<String> Function()>[
      () => AiClient.instance.gemini(system, msgs, feature: feature, budget: t),
      () => AiClient.instance.groq(system, msgs, feature: feature, budget: t),
    ];
    for (final t in tries) {
      try {
        final raw = await t();
        final j = _decode(raw);
        if (j != null) return j;
      } catch (e) { AppLog.w('ai_json', e); }
    }
    return null;
  }

  static dynamic _decode(String raw) {
    var t = raw.trim();
    t = t.replaceAll(RegExp(r'^```(json)?', multiLine: true), '').replaceAll('```', '').trim();
    try {
      return jsonDecode(t);
    } catch (e) { AppLog.w('ai_json', e); }
    final a = t.indexOf(RegExp(r'[\[{]'));
    final b = t.lastIndexOf(RegExp(r'[\]}]'));
    if (a >= 0 && b > a) {
      try {
        return jsonDecode(t.substring(a, b + 1));
      } catch (e) { AppLog.w('ai_json', e); }
    }
    return null;
  }
}
