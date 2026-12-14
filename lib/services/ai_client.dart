import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'ai_settings.dart';
import 'prefs.dart';
import 'app_log.dart';

/// Para qué se usa cada llamada (cada uso tiene su tope diario).
enum AiFeature { asistente, locutor, letras, conciertos, ensayo, otros }

/// Presupuesto diario de llamadas por uso. Las cuotas gratis de Gemini y
/// Groq se recortan sin aviso: así el locutor (que habla cada 3 canciones)
/// no se come lo que necesita el asistente.
class AiBudget {
  AiBudget._();
  static const Map<AiFeature, int> limits = {
    AiFeature.asistente: 120,
    AiFeature.locutor: 30,
    AiFeature.letras: 60,
    AiFeature.conciertos: 30,
    AiFeature.ensayo: 30,
    AiFeature.otros: 40,
  };
  static const _key = 'ai_budget_v1';

  static String get _today {
    final d = DateTime.now();
    return '${d.year}-${d.month}-${d.day}';
  }

  static Future<Map<String, int>> _read() async {
    try {
      final sp = await Prefs.get();
      final j = jsonDecode(sp.getString(_key) ?? '{}');
      if (j is Map && j['day'] == _today && j['n'] is Map) {
        return (j['n'] as Map)
            .map((k, v) => MapEntry('$k', v is int ? v : 0));
      }
    } catch (e) { AppLog.w('ai_client', e); }
    return {};
  }

  /// Llamadas de hoy por uso.
  static Future<Map<AiFeature, int>> usage() async {
    final n = await _read();
    return {for (final f in AiFeature.values) f: n[f.name] ?? 0};
  }

  /// Tope de hoy. Con la clave de un amigo el locutor gasta menos: esa
  /// cuota gratis la comparten varios teléfonos.
  static int limitOf(AiFeature f) {
    if (f == AiFeature.locutor && AiSettings.instance.fromFriend) return 15;
    return limits[f] ?? 40;
  }

  /// ¿Queda cupo hoy para este uso? (no gasta nada)
  static Future<bool> has(AiFeature f) async {
    final n = await _read();
    return (n[f.name] ?? 0) < limitOf(f);
  }

  // Una cuenta a la vez: dos usos simultáneos ya no pisan el conteo.
  static Future<void> _lock = Future<void>.value();

  /// Gasta una llamada; false si ese uso ya llegó a su tope de hoy.
  static Future<bool> take(AiFeature f) {
    final done = _lock.then((_) => _take(f));
    _lock = done.then((_) {}, onError: (_) {});
    return done;
  }

  static Future<bool> _take(AiFeature f) async {
    final n = await _read();
    final used = n[f.name] ?? 0;
    if (used >= limitOf(f)) return false;
    n[f.name] = used + 1;
    try {
      final sp = await Prefs.get();
      await sp.setString(_key, jsonEncode({'day': _today, 'n': n}));
    } catch (e) { AppLog.w('ai_client', e); }
    return true;
  }
}

class AiMessage {
  final bool fromUser;
  final String text;
  const AiMessage(this.fromUser, this.text);
}

class AiFailure implements Exception {
  final String provider;
  final String reason;
  const AiFailure(this.provider, this.reason);
  @override
  String toString() => '$provider: $reason';

  /// Razones de un 429. Gemini y Groq tienen límite por minuto (se libera
  /// en segundos) y por día (hasta mañana): antes se decía siempre «por
  /// hoy».
  static const String perMinute = 'límite por minuto alcanzado';
  static const String perDay = 'límite diario alcanzado';
  static const String unknownLimit = 'límite diario o por minuto alcanzado';

  /// La IA tardó demasiado (o se cortó la conexión).
  static const String slow = 'tardó demasiado';

  /// ¿Vale la pena volver a pedirle a la IA en un rato? Límite por minuto,
  /// demora o respuesta vacía o rota. El límite del día no: hasta mañana.
  static bool retryable(String? text) {
    final t = text ?? '';
    return limitIn(t) == AiLimit.minute ||
        t.contains(slow) ||
        t.contains('respuesta vacía') ||
        t.contains('respuesta no válida');
  }

  /// Qué límite dice [text] (una razón o varias notas juntas). Si alguno
  /// es por minuto, gana: vale la pena reintentar pronto.
  static AiLimit limitIn(String? text) {
    final t = text ?? '';
    if (t.contains(perMinute)) return AiLimit.minute;
    if (t.contains(perDay)) return AiLimit.day;
    if (t.contains(unknownLimit)) return AiLimit.unknown;
    return AiLimit.none;
  }

  /// Lee el cuerpo y las cabeceras de un 429 para saber qué límite fue.
  static String reason429(String body, Map<String, String> headers) {
    final b = body.toLowerCase();
    // Gemini: «…PerDay…» / «…PerMinute…» en quotaId. Groq: «requests per
    // day (RPD)», «tokens per minute (TPM)».
    if (RegExp(r'perday|per day|\(rpd\)|\(tpd\)').hasMatch(b)) return perDay;
    if (RegExp(r'perminute|per minute|\(rpm\)|\(tpm\)').hasMatch(b)) {
      return perMinute;
    }
    // Sin pista en el texto: una espera corta en «retry-after» es por minuto.
    final wait = int.tryParse((headers['retry-after'] ?? '').trim());
    if (wait != null && wait <= 120) return perMinute;
    return unknownLimit;
  }
}

/// Límite de la IA que se alcanzó (para el aviso del asistente).
enum AiLimit { none, minute, day, unknown }

/// Llama a Groq o a Gemini (planes gratuitos). Devuelve el texto de la
/// respuesta (JSON) o lanza [AiFailure].
class AiClient {
  AiClient._();
  static final AiClient instance = AiClient._();

  static const List<String> _groqFallbacks = [
    'openai/gpt-oss-120b',
    'openai/gpt-oss-20b',
    'qwen/qwen3.6-27b',
  ];

  /// Todas las peticiones piden JSON: con 0,45 las respuestas se salen
  /// menos del formato y se parecen más a lo pedido (antes 0,8).
  static const double _temperature = 0.45;

  /// [budget]: tiempo total para esta petición (con los modelos de
  /// respaldo incluidos). Antes podía tardar más de 2 minutos en fallar.
  Future<String> groq(String system, List<AiMessage> msgs,
      {AiFeature feature = AiFeature.otros,
      Duration budget = const Duration(seconds: 40)}) async {
    final s = AiSettings.instance;
    if (s.groqKey.trim().isEmpty) throw const AiFailure('Groq', 'sin clave');
    // Solo se descuenta si hay respuesta: un fallo de Gemini más el
    // reintento en Groq contaba doble.
    if (!await AiBudget.has(feature)) {
      throw const AiFailure('Groq', 'tope diario de este uso alcanzado');
    }
    final deadline = DateTime.now().add(budget);
    final models = <String>[
      s.groqModel,
      for (final m in _groqFallbacks)
        if (m != s.groqModel) m,
    ];
    AiFailure? last;
    for (final model in models) {
      final left = deadline.difference(DateTime.now());
      if (left < const Duration(seconds: 3)) break;
      try {
        final r = await _groqOnce(model, system, msgs, left);
        unawaited(AiBudget.take(feature));
        return r;
      } on AiFailure catch (e) {
        last = e;
        // Prueba otro modelo si este no existe, fue retirado o agotó su
        // cupo (en Groq los límites son por modelo).
        if (e.reason != 'modelo no encontrado' &&
            AiFailure.limitIn(e.reason) == AiLimit.none) {
          rethrow;
        }
      }
    }
    throw last ?? const AiFailure('Groq', 'sin conexión o tardó demasiado');
  }

  Future<String> _groqOnce(String model, String system, List<AiMessage> msgs,
      Duration timeout) async {
    final s = AiSettings.instance;
    try {
      final r = await http
          .post(
            Uri.parse('https://api.groq.com/openai/v1/chat/completions'),
            headers: {
              'Authorization': 'Bearer ${s.groqKey.trim()}',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'model': model,
              'temperature': _temperature,
              'max_completion_tokens': 9000,
              'response_format': {'type': 'json_object'},
              if (model.startsWith('openai/gpt-oss')) 'reasoning_effort': 'low',
              'messages': [
                {'role': 'system', 'content': system},
                for (final m in msgs)
                  {'role': m.fromUser ? 'user' : 'assistant', 'content': m.text},
              ],
            }),
          )
          .timeout(timeout);
      if (r.statusCode != 200) {
        throw AiFailure(
            'Groq',
            r.statusCode == 429
                ? AiFailure.reason429(utf8.decode(r.bodyBytes), r.headers)
                : _why(r.statusCode));
      }
      final j = jsonDecode(utf8.decode(r.bodyBytes));
      final t = j['choices'][0]['message']['content'];
      if (t is! String || t.trim().isEmpty) {
        throw const AiFailure('Groq', 'respuesta vacía');
      }
      return t;
    } on AiFailure {
      rethrow;
    } catch (err) {
      AppLog.w('ai_client', err);
      throw const AiFailure('Groq', 'sin conexión o tardó demasiado');
    }
  }

  Future<String> gemini(String system, List<AiMessage> msgs,
      {AiFeature feature = AiFeature.otros,
      Duration budget = const Duration(seconds: 30)}) async {
    final s = AiSettings.instance;
    if (s.geminiKey.trim().isEmpty) {
      throw const AiFailure('Gemini', 'sin clave');
    }
    if (!await AiBudget.has(feature)) {
      throw const AiFailure('Gemini', 'tope diario de este uso alcanzado');
    }
    final deadline = DateTime.now().add(budget);
    String r;
    try {
      r = await _geminiOnce(system, msgs, budget);
    } on AiFailure catch (e) {
      // 503 = servidor saturado: un reintento suele bastar (si queda tiempo).
      final left = deadline.difference(DateTime.now());
      if (e.reason != 'error 503' || left < const Duration(seconds: 6)) rethrow;
      await Future<void>.delayed(const Duration(seconds: 2));
      r = await _geminiOnce(system, msgs, left - const Duration(seconds: 2));
    }
    unawaited(AiBudget.take(feature));
    return r;
  }

  Future<String> _geminiOnce(
      String system, List<AiMessage> msgs, Duration timeout) async {
    final s = AiSettings.instance;
    try {
      final r = await http
          .post(
            Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/'
                '${s.geminiModel}:generateContent'),
            headers: {
              'x-goog-api-key': s.geminiKey.trim(),
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'systemInstruction': {
                'parts': [
                  {'text': system}
                ]
              },
              'contents': [
                for (final m in msgs)
                  {
                    'role': m.fromUser ? 'user' : 'model',
                    'parts': [
                      {'text': m.text}
                    ],
                  },
              ],
              'generationConfig': {
                'temperature': _temperature,
                'responseMimeType': 'application/json',
              },
            }),
          )
          .timeout(timeout);
      if (r.statusCode != 200) {
        throw AiFailure(
            'Gemini',
            r.statusCode == 429
                ? AiFailure.reason429(utf8.decode(r.bodyBytes), r.headers)
                : _why(r.statusCode));
      }
      final j = jsonDecode(utf8.decode(r.bodyBytes));
      final t = j['candidates'][0]['content']['parts'][0]['text'];
      if (t is! String || t.trim().isEmpty) {
        throw const AiFailure('Gemini', 'respuesta vacía');
      }
      return t;
    } on AiFailure {
      rethrow;
    } catch (err) {
      AppLog.w('ai_client', err);
      throw const AiFailure('Gemini', 'sin conexión o tardó demasiado');
    }
  }

  static String _why(int code) {
    if (code == 429) return AiFailure.unknownLimit;
    if (code == 401 || code == 403) return 'clave rechazada';
    if (code == 404) return 'modelo no encontrado';
    // 400 es una petición mal formada (antes se confundía con un modelo
    // retirado y se probaban los demás modelos en vano).
    if (code == 400) return 'petición no válida';
    return 'error $code';
  }
}
