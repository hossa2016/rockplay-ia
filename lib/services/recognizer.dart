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
/// a AudioTag (gratis) o, si no hay clave de AudioTag, a AudD (de pago).
/// Claves propias en Ajustes → Inteligencia artificial.
class Recognizer {
  Recognizer._();
  static final Recognizer instance = Recognizer._();

  final AudioRecorder _rec = AudioRecorder();

  bool get hasKey =>
      AiSettings.instance.audiotagKey.trim().isNotEmpty ||
      AiSettings.instance.auddKey.trim().isNotEmpty;

  /// (servicio, clave): AudioTag primero; null si no hay ninguna.
  (String, String)? _key() {
    final at = AiSettings.instance.audiotagKey.trim();
    if (at.isNotEmpty) return ('audiotag', at);
    final ad = AiSettings.instance.auddKey.trim();
    if (ad.isNotEmpty) return ('audd', ad);
    return null;
  }

  /// Devuelve la canción, null si no la reconoció. Lanza [RecognizeError]
  /// con un mensaje en español si algo falla.
  Future<Recognized?> listen({Duration? length}) async {
    await AiSettings.instance.load();
    final key = _key();
    if (key == null) throw const RecognizeError('falta_clave');
    // AudioTag reconoce mejor con algo más de audio (pide 5 s como mínimo).
    length ??= Duration(seconds: key.$1 == 'audiotag' ? 12 : 9);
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

  Future<Recognized?> _ask(String path, (String, String) key) =>
      key.$1 == 'audiotag' ? _askAudioTag(path, key.$2) : _askAudd(path, key.$2);

  static const _audiotag = 'https://audiotag.info/api';

  /// AudioTag: se sube el audio, devuelve un turno («token») y se pregunta
  /// cada medio segundo hasta que tenga el resultado (máx. ~30 s).
  Future<Recognized?> _askAudioTag(String path, String key) async {
    final req = http.MultipartRequest('POST', Uri.parse(_audiotag))
      ..fields['action'] = 'identify'
      ..fields['apikey'] = key
      ..files.add(await http.MultipartFile.fromPath('file', path));
    Map<dynamic, dynamic> j;
    try {
      final res = await req.send().timeout(const Duration(seconds: 25));
      j = _map(await res.stream.bytesToString());
    } on RecognizeError {
      rethrow;
    } catch (err) {
      AppLog.w('recognizer', err);
      throw const RecognizeError('Sin conexión. Revisa tu internet.');
    }
    if (j['success'] != true) throw _audioTagError(j['error']);
    final token = (j['token'] ?? '').toString();
    if (token.isEmpty) throw const RecognizeError('Respuesta rara del servicio.');
    for (var i = 0; i < 60; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      Map<dynamic, dynamic> r;
      try {
        final res = await http.post(Uri.parse(_audiotag), body: {
          'action': 'get_result',
          'apikey': key,
          'token': token,
        }).timeout(const Duration(seconds: 10));
        r = _map(res.body);
      } on RecognizeError {
        rethrow;
      } catch (err) {
        AppLog.w('recognizer', err);
        continue;
      }
      if (r['success'] != true) throw _audioTagError(r['error']);
      final result = (r['result'] ?? '').toString();
      if (result == 'wait') continue;
      if (result != 'found') return null;
      return pickAudioTag(r['data']);
    }
    throw const RecognizeError('El servicio tardó demasiado. Prueba de nuevo.');
  }

  /// El candidato con más confianza de la respuesta de AudioTag. Cada
  /// canción viene como lista: [título, artista, álbum, año].
  static Recognized? pickAudioTag(Object? data) {
    if (data is! List) return null;
    Recognized? best;
    var bestConf = -1.0;
    for (final c in data) {
      if (c is! Map) continue;
      final conf = double.tryParse('${c['confidence']}') ?? 0;
      final tracks = c['tracks'];
      if (tracks is! List || tracks.isEmpty || tracks.first is! List) continue;
      final t = tracks.first as List;
      if (t.length < 2) continue;
      final title = '${t[0]}'.trim();
      final artist = '${t[1]}'.trim();
      if (title.isEmpty || conf <= bestConf) continue;
      bestConf = conf;
      best = Recognized(artist, title, t.length > 2 ? '${t[2]}'.trim() : '');
    }
    return best;
  }

  static Map<dynamic, dynamic> _map(String body) {
    try {
      final j = jsonDecode(body);
      if (j is Map) return j;
    } catch (e) {
      AppLog.w('recognizer', e);
    }
    throw const RecognizeError('Respuesta rara del servicio.');
  }

  static RecognizeError _audioTagError(Object? e) {
    final m = (e ?? '').toString().toLowerCase();
    AppLog.i('recognizer', 'AudioTag: $m');
    if (m.contains('api key')) {
      return const RecognizeError('La clave de AudioTag no es válida o no está activa.');
    }
    if (m.contains('credit')) {
      return const RecognizeError('Se acabó el cupo gratis de AudioTag de este mes.');
    }
    if (m.contains('too short') || m.contains('no audio')) {
      return const RecognizeError('No se oyó bien. Acércate a la música y prueba de nuevo.');
    }
    return const RecognizeError('El servicio no respondió bien. Prueba en un rato.');
  }

  Future<Recognized?> _askAudd(String path, String key) async {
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
    final key = _key();
    if (key == null) throw const RecognizeError('falta_clave');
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
