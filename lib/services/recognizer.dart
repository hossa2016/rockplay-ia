import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';

import 'ai_settings.dart';
import 'app_log.dart';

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
      } catch (e) { AppLog.w('recognizer', e); }
    }
    final f = File(path);
    if (!f.existsSync() || f.lengthSync() < 2000) {
      throw const RecognizeError('No se pudo grabar. Prueba de nuevo.');
    }
    try {
      return await _ask(path, key);
    } finally {
      // La grabación del micrófono no se queda en el teléfono.
      try {
        if (f.existsSync()) f.deleteSync();
      } catch (e) { AppLog.w('recognizer', e); }
    }
  }

  Future<Recognized?> _ask(String path, String key) async {
    final req = http.MultipartRequest('POST', Uri.parse('https://api.audd.io/'))
      ..fields['api_token'] = key
      ..files.add(await http.MultipartFile.fromPath('file', path));
    final http.StreamedResponse res;
    try {
      res = await req.send().timeout(const Duration(seconds: 25));
    } catch (err) {
      AppLog.w('recognizer', err);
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

  /// Radio: toma ~10 segundos de la señal de la emisora (sin micrófono ni
  /// permisos) y pregunta qué canción es.
  Future<Recognized?> recognizeStream(String url) async {
    await AiSettings.instance.load();
    final key = AiSettings.instance.auddKey.trim();
    if (key.isEmpty) throw const RecognizeError('falta_clave');
    if (url.isEmpty || url.contains('.m3u8')) {
      throw const RecognizeError('Esta emisora no se puede reconocer (usa otro tipo de señal).');
    }
    final dir = await getTemporaryDirectory();
    final client = http.Client();
    String path;
    try {
      final req = http.Request('GET', Uri.parse(url))
        ..headers['Icy-MetaData'] = '0'
        ..headers['User-Agent'] = 'RockPlayIA/1.0';
      final res = await client.send(req).timeout(const Duration(seconds: 12));
      if (res.statusCode >= 400) {
        throw const RecognizeError('La emisora no respondió. Prueba en un momento.');
      }
      final ct = (res.headers['content-type'] ?? '').toLowerCase();
      final ext = ct.contains('aac') || ct.contains('mp4')
          ? 'aac'
          : ct.contains('ogg')
              ? 'ogg'
              : 'mp3';
      path = '${dir.path}/radio_clip.$ext';
      final f = File(path);
      final sink = f.openWrite();
      var got = 0;
      final sw = Stopwatch()..start();
      try {
        await for (final b in res.stream.timeout(const Duration(seconds: 8))) {
          sink.add(b);
          got += b.length;
          // ~10 s a 128 kbps, o 14 s como máximo.
          if (got >= 180000 || sw.elapsed.inSeconds >= 14) break;
        }
      } catch (e) { AppLog.w('recognizer', e); }
      await sink.close();
      if (got < 20000) {
        throw const RecognizeError('No llegó suficiente sonido de la emisora.');
      }
    } on RecognizeError {
      rethrow;
    } catch (err) {
      AppLog.w('recognizer', err);
      throw const RecognizeError('No pude escuchar la emisora. Revisa tu internet.');
    } finally {
      client.close();
    }
    return _ask(path, key);
  }
}

class RecognizeError implements Exception {
  final String message;
  const RecognizeError(this.message);
  @override
  String toString() => message;
}
