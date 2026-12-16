import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'app_log.dart';

/// «Probar clave»: una llamada mínima a cada servicio para saber si la clave
/// funciona (sin gastar el tope diario de la app).
class KeyTester {
  KeyTester._();

  static String _why(int code) {
    if (code == 401 || code == 403) return 'la clave no es válida';
    if (code == 429) return 'sin cuota por ahora (vuelve a probar más tarde)';
    return 'error $code';
  }

  static const Duration _limit = Duration(seconds: 12);

  /// Devuelve null si funciona, o el motivo si no.
  static Future<String?> test(String service, String key) async {
    final k = key.trim();
    if (k.isEmpty) return 'falta la clave';
    try {
      http.Response r;
      switch (service) {
        case 'gemini':
          // La clave en la cabecera, no en la URL (igual que el resto).
          r = await http.get(
              Uri.parse(
                  'https://generativelanguage.googleapis.com/v1beta/models'),
              headers: {'x-goog-api-key': k}).timeout(_limit);
        case 'groq':
          r = await http.get(Uri.parse('https://api.groq.com/openai/v1/models'),
              headers: {'Authorization': 'Bearer $k'}).timeout(_limit);
        case 'tavily':
          // Consulta de uso: no gasta créditos de búsqueda.
          r = await http.get(Uri.parse('https://api.tavily.com/usage'),
              headers: {'Authorization': 'Bearer $k'}).timeout(_limit);
          if (r.statusCode == 404) {
            return k.startsWith('tvly-')
                ? null
                : 'no parece una clave de Tavily (empieza por «tvly-»)';
          }
        case 'setlist':
          r = await http.get(
              Uri.https('api.setlist.fm', '/rest/1.0/search/artists',
                  {'artistName': 'Metallica', 'p': '1'}),
              headers: {'x-api-key': k, 'Accept': 'application/json'}).timeout(_limit);
        case 'apify':
          r = await http.get(Uri.parse('https://api.apify.com/v2/users/me'),
              headers: {'Authorization': 'Bearer $k'}).timeout(_limit);
        case 'audiotag':
          // «info» no gasta saldo: solo dice si la clave sirve.
          r = await http.post(Uri.parse('https://audiotag.info/api'),
              body: {'action': 'info', 'apikey': k}).timeout(_limit);
          if (r.statusCode != 200) return _why(r.statusCode);
          final j = jsonDecode(r.body);
          if (j is Map && j['success'] == true) return null;
          final e = j is Map ? (j['error'] ?? '').toString() : '';
          return e.contains('api key')
              ? 'la clave no es válida o no está activa'
              : 'el servicio no respondió (prueba más tarde)';
        case 'audd':
          // Reconocer una canción gasta saldo: solo se revisa el formato.
          return RegExp(r'^[A-Za-z0-9]{20,64}$').hasMatch(k)
              ? null
              : 'no parece una clave de AudD (letras y números, sin espacios)';
        default:
          return 'servicio desconocido';
      }
      return r.statusCode == 200 ? null : _why(r.statusCode);
    } on TimeoutException {
      return 'el servicio no respondió (prueba más tarde)';
    } catch (err) {
      AppLog.w('key_tester', err);
      return 'sin conexión';
    }
  }
}
