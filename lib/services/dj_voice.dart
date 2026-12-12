import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../models/song.dart';
import 'playback_ui.dart';
import 'ai_client.dart';
import 'ai_json.dart';
import 'artist_info_service.dart';
import 'playback_service.dart';
import 'prefs.dart';
import 'genre_profile.dart';
import 'app_log.dart';

/// Locutor con IA en español: cada N canciones (3 por defecto) baja la música y presenta lo
/// que viene («Eso fue System of a Down… ahora, Turnstile»). Usa la voz del
/// propio teléfono (gratis); el texto lo escribe Gemini/Groq o, sin clave,
/// una frase simple.
class DjVoice {
  DjVoice._();
  static final DjVoice instance = DjVoice._();

  final ValueNotifier<bool> on = ValueNotifier<bool>(false);
  final FlutterTts _tts = FlutterTts();
  bool _ready = false;
  Song? _prev;
  String _lastKey = '';
  int _count = 0;
  /// Presentaciones hechas: solo 1 de cada [_aiEvery] usa la IA.
  int _talks = 0;
  static const int _aiEvery = 3;
  final Random _rnd = Random();
  bool _speaking = false;

  /// Cada cuántas canciones habla (2, 3, 5 u 8).
  final ValueNotifier<int> every = ValueNotifier<int>(3);
  static const List<int> everyOptions = [2, 3, 5, 8];

  /// Nombre de la emisora («Radio Garaje»); vacío = sin nombre.
  final ValueNotifier<String> station = ValueNotifier<String>('');

  /// Canciones pedidas desde Pogo: «artista|título» → quién la pidió.
  final Map<String, String> requests = {};

  void requested(Song s, String who) {
    requests['${s.artist}|${s.title}'.toLowerCase()] = who;
    if (requests.length > 50) requests.remove(requests.keys.first);
  }

  Future<void> setEvery(int n) async {
    every.value = n;
    final sp = await Prefs.get();
    await sp.setInt('dj_every', n);
  }

  Future<void> setStation(String name) async {
    final v = name.trim();
    station.value = v.length > 30 ? v.substring(0, 30) : v;
    final sp = await Prefs.get();
    await sp.setString('dj_station', station.value);
  }

  /// Se puede llamar más de una vez: solo la primera hace algo.
  bool _inited = false;

  Future<void> init() async {
    if (_inited) return;
    _inited = true;
    final sp = await Prefs.get();
    on.value = sp.getBool('dj_voice') ?? false;
    every.value = sp.getInt('dj_every') ?? 3;
    station.value = sp.getString('dj_station') ?? '';
    PlaybackUi.instance.song.addListener(_onSong);
  }

  Future<void> set(bool v) async {
    on.value = v;
    final sp = await Prefs.get();
    await sp.setBool('dj_voice', v);
    _count = every.value - 1; // que hable en la próxima canción
  }

  bool _ok = false;

  Future<void> _prepare() async {
    if (_ready) return;
    _ready = true;
    try {
      _tts.setErrorHandler((_) => PlaybackService.instance.duck(false));
      final langs = (await _tts.getLanguages as List?)?.map((e) => '$e').toList() ?? [];
      final lang = ['es-CO', 'es-US', 'es-MX', 'es-ES']
          .firstWhere(langs.contains, orElse: () => 'es-US');
      await _tts.setLanguage(lang);
      await _tts.setSpeechRate(0.5);
      await _tts.setPitch(GenreProfile.current.voicePitch);
      await _tts.awaitSpeakCompletion(true);
      // Sin motor de voz instalado no se baja la música.
      final engines = await _tts.getEngines;
      _ok = engines is List && engines.isNotEmpty;
    } catch (err) {
      AppLog.w('dj_voice', err);
      _ok = false; // sin motor de voz: no se baja la música
    }
  }

  void _onSong() {
    final s = PlaybackUi.instance.song.value;
    if (s == null || s.isRadio) return;
    final key = '${s.artist}|${s.title}';
    if (key == _lastKey) return;
    _lastKey = key;
    final prev = _prev;
    _prev = s;
    if (!on.value || prev == null) return;
    // Una canción pedida desde Pogo se presenta siempre, con dedicatoria.
    final who = requests.remove(key.toLowerCase());
    if (who == null && ++_count < every.value) return;
    _count = 0;
    unawaited(_talk(prev, s, who: who));
  }

  /// Presentación entre canciones. Casi siempre sale de plantillas con
  /// datos reales (disco y la primera frase de Wikipedia), sin gastar IA.
  /// Una de cada [_aiEvery] la escribe la IA, si hay clave y cupo, para
  /// variar (antes todas usaban IA: hasta 80 llamadas al día).
  Future<String> _line(Song prev, Song next, {String? who}) async {
    final name = station.value;
    final ded = who == null ? '' : ' La pidió $who.';
    // Datos reales: la biografía de Wikipedia del artista que viene.
    var bio = '';
    try {
      bio = (await ArtistInfoService.instance.bio(next.artist)) ?? '';
      if (bio.length > 600) bio = bio.substring(0, 600);
    } catch (e) { AppLog.w('dj_voice', e); }
    final useAi = who != null || (_talks++ % _aiEvery) == _aiEvery - 1;
    if (useAi) {
      try {
        final j = await AiJson.ask(feature: AiFeature.locutor,
          'Eres locutor de una emisora ${GenreProfile.current.stationKind} '
              '${name.isEmpty ? '' : 'llamada «$name» '}'
              'en Colombia. Hablas en español neutro, cálido y breve. Respondes SOLO JSON.',
          'Presenta la transición en máximo 25 palabras. Usa SOLO datos de la '
              'biografía dada; si no hay biografía, no des datos (nada de fechas '
              'ni discos inventados).\n'
              'Biografía de ${next.artist}: ${bio.isEmpty ? '(no hay)' : bio}\n'
              'Acaba de sonar: "${prev.title}" de ${prev.artist}.\n'
              'Ahora suena: "${next.title}" de ${next.artist}.\n'
              '${who == null ? '' : 'Esta canción la pidió $who desde su teléfono: dedícasela.\n'}'
              '${name.isEmpty ? '' : 'Menciona el nombre de la emisora una vez.\n'}'
              'Formato: {"texto":"..."}',
        );
        if (j is Map && '${j['texto'] ?? ''}'.trim().isNotEmpty) {
          return '${j['texto']}'.trim();
        }
      } catch (e) { AppLog.w('dj_voice', e); }
    }
    return templateLine(prev, next,
        station: name, bio: bio, dedication: ded, pick: _rnd.nextInt(1 << 20));
  }

  /// Plantilla sin IA. Pública para las pruebas: [pick] elige la variante.
  static String templateLine(Song prev, Song next,
      {String station = '', String bio = '', String dedication = '', int pick = 0}) {
    final intro = station.isEmpty ? '' : 'Estás en $station. ';
    final fact = firstSentence(bio);
    final album = next.album.trim();
    final openers = <String>[
      'Eso fue ${prev.artist}. Ahora, ${next.title}, de ${next.artist}.',
      'Veníamos con ${prev.title}. Sigue ${next.artist} con ${next.title}.',
      'Después de ${prev.artist}, suena ${next.artist}: ${next.title}.',
    ];
    var t = '$intro${openers[pick % openers.length]}';
    if (album.isNotEmpty && album.toLowerCase() != next.title.toLowerCase()) {
      t += ' Viene del disco $album.';
    } else if (fact.isNotEmpty) {
      t += ' $fact';
    }
    return '$t$dedication';
  }

  /// Primera frase de la biografía, si es corta (para leerla en voz alta).
  static String firstSentence(String bio) {
    final b = bio.trim();
    if (b.isEmpty) return '';
    final m = RegExp(r'^(.{20,160}?[.!?])(\s|$)').firstMatch(b);
    if (m == null) return '';
    // Sin paréntesis de Wikipedia («(Seattle, 1967)»): se leen mal.
    return m.group(1)!.replaceAll(RegExp(r'\s*\([^)]*\)'), '').trim();
  }

  /// Dice un texto con la voz del locutor (agenda del finde, buenos días
  /// del despertador). [duck]: baja la música mientras habla.
  Future<void> say(String text, {bool duck = true}) async {
    if (_speaking) return;
    _speaking = true;
    try {
      await _prepare();
      if (!_ok) return;
      await _tts.setPitch(GenreProfile.current.voicePitch);
      if (duck) await PlaybackService.instance.duck(true);
      await _tts.speak(text).timeout(const Duration(seconds: 60));
    } catch (e) { AppLog.w('dj_voice', e); } finally {
      if (duck) await PlaybackService.instance.duck(false);
      _speaking = false;
    }
  }

  Future<void> _talk(Song prev, Song next, {String? who}) async {
    if (_speaking) return;
    _speaking = true;
    try {
      await _prepare();
      if (!_ok) return;
      // El tono sigue al modo actual.
      await _tts.setPitch(GenreProfile.current.voicePitch);
      final text = await _line(prev, next, who: who);
      // Que la canción arranque un momento antes de hablar.
      await Future<void>.delayed(const Duration(seconds: 4));
      if (!PlaybackUi.instance.playing.value) return;
      await PlaybackService.instance.duck(true);
      // Tiempo límite: si el motor de voz no responde, la música vuelve.
      await _tts.speak(text).timeout(const Duration(seconds: 25));
    } catch (e) { AppLog.w('dj_voice', e); } finally {
      await PlaybackService.instance.duck(false);
      _speaking = false;
    }
  }
}
