import 'dart:convert';

import 'package:http/http.dart' as http;

/// «Probar clave»: una llamada mínima a cada servicio para saber si la clave
/// funciona (sin gastar el tope diario de la app).
class KeyTester {
  KeyTester._();

  static String _why(int code) {
    if (code == 401 || code == 403) return 'la clave no es válida';
    if (code == 429) return 'sin cuota por ahora (vuelve a probar más tarde)';
    return 'error $code';
  }

  /// Devuelve null si funciona, o el motivo si no.
  static Future<String?> test(String service, String key) async {
    final k = key.trim();
    if (k.isEmpty) return 'falta la clave';
    try {
      http.Response r;
      switch (service) {
        case 'gemini':
          r = await http.get(Uri.parse(
              'https://generativelanguage.googleapis.com/v1beta/models?key=$k'));
        case 'groq':
          r = await http.get(Uri.parse('https://api.groq.com/openai/v1/models'),
              headers: {'Authorization': 'Bearer $k'});
        case 'tavily':
          r = await http.post(Uri.parse('https://api.tavily.com/search'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({'api_key': k, 'query': 'rock', 'max_results': 1}));
        case 'setlist':
          r = await http.get(
              Uri.https('api.setlist.fm', '/rest/1.0/search/artists',
                  {'artistName': 'Metallica', 'p': '1'}),
              headers: {'x-api-key': k, 'Accept': 'application/json'});
        case 'apify':
          r = await http.get(Uri.parse('https://api.apify.com/v2/users/me'),
              headers: {'Authorization': 'Bearer $k'});
        case 'audd':
          r = await http.post(Uri.parse('https://api.audd.io/'),
              body: {'api_token': k, 'url': 'https://audd.tech/example.mp3'});
          if (r.statusCode == 200) {
            final j = jsonDecode(r.body);
            if (j is Map && j['status'] == 'error') {
              return 'la clave no es válida o no tiene saldo';
            }
          }
        default:
          return 'servicio desconocido';
      }
      return r.statusCode == 200 ? null : _why(r.statusCode);
    } catch (_) {
      return 'sin conexión';
    }
  }
}
