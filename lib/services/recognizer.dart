import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';

import 'ai_settings.dart';

class Recognized {
  final String artist;
  final String title;
  final String album;
  const Recognized(this.artist, this.title, this.album);
}

/// «¿Qué suena?»: graba unos segundos con el micrófono y se los pregunta
/// a AudD (clave propia en Ajustes → Inteligencia artificial).
class Recognizer {
  Recognizer._();
  static final Recognizer instance = Recognizer._();

  final AudioRecorder _rec = AudioRecorder();

  bool get hasKey => AiSettings.instance.auddKey.trim().isNotEmpty;

  /// Devuelve la canción, null si no la reconoció. Lanza [RecognizeError]
  /// con un mensaje en español si algo falla.
  Future<Recognized?> listen({Duration length = const Duration(seconds: 9)}) async {
    await AiSettings.instance.load();
    final key = AiSettings.instance.auddKey.trim();
    if (key.isEmpty) throw const RecognizeError('falta_clave');
    final p = await Permission.microphone.request();
    if (!p.isGranted) {
      throw const RecognizeError('Necesito permiso para usar el micrófono.');
    }
    final dir = await getTemporaryDirectory();
    final path = '${dir.path}/que_suena.m4a';
    try {
      await _rec.start(
          const RecordConfig(
              encoder: AudioEncoder.aacLc, sampleRate: 44100, bitRate: 128000),
          path: path);
      await Future<void>.delayed(length);
    } finally {
      try {
        await _rec.stop();
      } catch (_) {}
    }
    final f = File(path);
    if (!f.existsSync() || f.lengthSync() < 2000) {
      throw const RecognizeError('No se pudo grabar. Prueba de nuevo.');
    }
    final req = http.MultipartRequest('POST', Uri.parse('https://api.audd.io/'))
      ..fields['api_token'] = key
      ..files.add(await http.MultipartFile.fromPath('file', path));
    final http.StreamedResponse res;
    try {
      res = await req.send().timeout(const Duration(seconds: 25));
    } catch (_) {
      throw const RecognizeError('Sin conexión. Revisa tu internet.');
    }
    final body = await res.stream.bytesToString();
    final j = jsonDecode(body);
    if (j is! Map) throw const RecognizeError('Respuesta rara del servicio.');
    if (j['status'] == 'error') {
      final code = (j['error'] is Map) ? (j['error']['error_code'] ?? 0) : 0;
      if (code == 900 || code == 901) {
        throw const RecognizeError('La clave de AudD no es válida o se acabó su cupo.');
      }
      throw const RecognizeError('El servicio no respondió bien. Prueba en un rato.');
    }
    final r = j['result'];
    if (r is! Map) return null;
    final artist = (r['artist'] ?? '').toString();
    final title = (r['title'] ?? '').toString();
    if (title.isEmpty) return null;
    return Recognized(artist, title, (r['album'] ?? '').toString());
  }
}

class RecognizeError implements Exception {
  final String message;
  const RecognizeError(this.message);
  @override
  String toString() => message;
}
