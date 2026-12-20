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
/// a AudioTag (gratis) y, si no la encuentra y hay clave, a AudD (de pago).
/// Si ninguno la reconoce, escucha un poco más y vuelve a preguntar una vez.
/// Claves propias en Ajustes → Inteligencia artificial.
class Recognizer {
  Recognizer._();
  static final Recognizer instance = Recognizer._();

  final AudioRecorder _rec = AudioRecorder();

  bool get hasKey =>
      AiSettings.instance.audiotagKey.trim().isNotEmpty ||
      AiSettings.instance.auddKey.trim().isNotEmpty;

  /// (servicio, clave) en orden: AudioTag (gratis) y luego AudD. Vacía si
  /// no hay ninguna clave.
  List<(String, String)> _keys() {
    final at = AiSettings.instance.audiotagKey.trim();
    final ad = AiSettings.instance.auddKey.trim();
    return [
      if (at.isNotEmpty) ('audiotag', at),
      if (ad.isNotEmpty) ('audd', ad),
    ];
  }

  /// Prueba cada servicio en orden y devuelve la primera canción que
  /// encuentre. Si ninguno la encuentra: null cuando al menos uno respondió
  /// «no la conozco»; si todos fallaron, lanza el primer error (el del
  /// servicio principal, que es el que más le sirve al usuario).
  static Future<Recognized?> firstFound(
      Iterable<Future<Recognized?> Function()> asks) async {
    RecognizeError? firstError;
    var answered = false;
    for (final ask in asks) {
      try {
        final r = await ask();
        if (r != null) return r;
        answered = true;
      } on RecognizeError catch (e) {
        AppLog.i('recognizer', 'servicio falló: ${e.message}');
        firstError ??= e;
      }
    }
    if (answered || firstError == null) return null;
    throw firstError;
  }

  Future<Recognized?> _askAll(String path, List<(String, String)> keys) =>
      firstFound([for (final k in keys) () => _ask(path, k)]);

  /// Devuelve la canción, null si no la reconoció. Lanza [RecognizeError]
  /// con un mensaje en español si algo falla. Si nadie la reconoce, graba
  /// otra vez un poco más largo y pregunta de nuevo; [onRetry] avisa a la
  /// pantalla para que lo diga.
  Future<Recognized?> listen({void Function()? onRetry}) async {
    await AiSettings.instance.load();
    final keys = _keys();
    if (keys.isEmpty) throw const RecognizeError('falta_clave');
    final p = await Permission.microphone.request();
    if (!p.isGranted) {
      throw const RecognizeError('Necesito permiso para usar el micrófono.');
    }
    // AudioTag reconoce mejor con algo más de audio (pide 5 s como mínimo).
    final first = Duration(seconds: keys.first.$1 == 'audiotag' ? 12 : 9);
    final r = await _recordAndAsk(first, keys);
    if (r != null) return r;
    onRetry?.call();
    return _recordAndAsk(first + const Duration(seconds: 6), keys);
  }

  Future<Recognized?> _recordAndAsk(
      Duration length, List<(String, String)> keys) async {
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
      return await _askAll(path, keys);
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
  /// permisos) y pregunta qué canción es. Si nadie la reconoce, toma un
  /// trozo más largo y pregunta otra vez.
  Future<Recognized?> recognizeStream(String url, {void Function()? onRetry}) async {
    await AiSettings.instance.load();
    final keys = _keys();
    if (keys.isEmpty) throw const RecognizeError('falta_clave');
    if (url.isEmpty || url.contains('.m3u8')) {
      throw const RecognizeError('Esta emisora no se puede reconocer (usa otro tipo de señal).');
    }
    final r = await _grabAndAsk(url, keys, 180000, 14);
    if (r != null) return r;
    onRetry?.call();
    return _grabAndAsk(url, keys, 300000, 22);
  }

  /// Baja unos segundos de la emisora (hasta [maxBytes] o [maxSecs]) y
  /// pregunta a los servicios.
  Future<Recognized?> _grabAndAsk(String url, List<(String, String)> keys,
      int maxBytes, int maxSecs) async {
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
          // ~10 s a 128 kbps (o más en el reintento), con tope de tiempo.
          if (got >= maxBytes || sw.elapsed.inSeconds >= maxSecs) break;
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
    try {
      return await _askAll(path, keys);
    } finally {
      try {
        final f = File(path);
        if (f.existsSync()) f.deleteSync();
      } catch (e) { AppLog.w('recognizer', e); }
    }
  }
}

class RecognizeError implements Exception {
  final String message;
  const RecognizeError(this.message);
  @override
  String toString() => message;
}
