import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/song.dart';
import '../../services/app_log.dart';
import '../../services/data_saver.dart';
import '../../services/deezer_service.dart';
import '../../services/mix_service.dart';
import '../../services/music_api_service.dart';
import '../../services/music_mode.dart';
import '../../services/prefs.dart';

export '../../services/deezer_service.dart' show RadioResult;

/// Una vuelta del mix: lo que hay hasta ahora y si ya terminó.
typedef DjProgress = ({RadioResult? result, bool done});

/// Mix de artista: el artista y ~100 parecidos, buscados en YouTube.
abstract interface class DjRepository {
  Future<List<String>> pinned();
  Future<void> savePinned(List<String> l);

  /// Tus artistas más escuchados, en orden.
  Future<List<String>> personalArtists();

  /// Semillas del modo para completar sugerencias.
  List<String> get seeds;
  bool get general;
  String get exampleArtist;

  /// Arma el mix. Va avisando con listas parciales (a partir de 60
  /// canciones y 5 s); la última trae `done: true` (con `result: null` si
  /// no encontró el artista). Lanza si no hay conexión. Si [stop] da true
  /// (se cerró la pantalla), deja de buscar.
  Stream<DjProgress> mix(String name, {bool Function()? stop});
}

class DjLogic {
  DjLogic._();

  /// Primero el artista; luego los parecidos intercalados (1 de cada uno),
  /// sin repetir video y hasta [max] canciones.
  static List<Song> assemble(List<List<Song>> got, int max) {
    final seen = <String>{};
    final tracks = <Song>[];
    if (got.isEmpty) return tracks;
    for (final t in got[0]) {
      if (seen.add(t.videoId)) tracks.add(t);
    }
    var k = 0;
    var any = true;
    while (any && tracks.length < max) {
      any = false;
      for (var i = 1; i < got.length; i++) {
        if (k < got[i].length) {
          any = true;
          final t = got[i][k];
          if (seen.add(t.videoId)) tracks.add(t);
        }
      }
      k++;
    }
    return tracks;
  }

  /// Sugerencias: tus más escuchados (sin repetir con las fijadas ni
  /// falsos artistas, barajados entre sí) y semillas del modo hasta 8. En
  /// Pulso, como máximo 4 salen de lo tuyo para abrir otros géneros.
  static List<String> suggestions(
      List<String> pinned, List<String> mine, List<String> seeds, bool general,
      {bool shuffle = true}) {
    final seen = pinned.map(SongMeta.artistKey).toSet();
    final top = <String>[];
    for (final n in mine) {
      final k = SongMeta.artistKey(n);
      if (k.isEmpty || seen.contains(k) || !SongMeta.isPlausibleArtist(n)) continue;
      seen.add(k);
      top.add(n);
      if (top.length >= 12) break;
    }
    if (shuffle) top.shuffle();
    final auto = top.take(general ? 4 : 8).toList();
    if (auto.length + pinned.length < 8) {
      final d = List<String>.of(seeds);
      if (shuffle) d.shuffle();
      for (final s in d) {
        if (auto.length + pinned.length >= 8) break;
        if (seen.add(SongMeta.artistKey(s))) auto.add(s);
      }
    }
    return auto;
  }
}

class AppDjRepository implements DjRepository {
  const AppDjRepository();
  static const String _pinKey = 'dj_pinned_v1';
  static const List<String> _suffixes = [
    'official audio',
    'lyrics',
    'official video',
    'audio',
  ];

  @override
  Future<List<String>> pinned() async {
    try {
      final prefs = await Prefs.get();
      return prefs.getStringList(_pinKey) ?? <String>[];
    } catch (e) {
      AppLog.w('dj_screen', e);
      return <String>[];
    }
  }

  @override
  Future<void> savePinned(List<String> l) async {
    try {
      final prefs = await Prefs.get();
      await prefs.setStringList(_pinKey, l);
    } catch (e) {
      AppLog.w('dj_screen', e);
    }
  }

  @override
  Future<List<String>> personalArtists() async {
    try {
      return await MixService.personalArtists();
    } catch (e) {
      AppLog.w('dj_screen', e);
      return const [];
    }
  }

  @override
  List<String> get seeds => MixService.modeSeeds;

  @override
  bool get general => MusicModeService.general;

  @override
  String get exampleArtist => MusicModeService.profile.exampleArtist;

  @override
  Stream<DjProgress> mix(String name, {bool Function()? stop}) async* {
    final deezer = DeezerService();
    // 1) Artistas parecidos (Deezer, rápido). Si falla, solo el artista.
    var artistName = name;
    var similar = <String>[];
    try {
      final base = await deezer.similarOnly(name).timeout(const Duration(seconds: 10));
      if (base != null) {
        artistName = base.artistName;
        similar = base.similar;
      }
    } catch (e) {
      AppLog.w('dj_screen', e);
    }

    // 2) Canciones directamente de YouTube (ya traen el video listo).
    // ~100 artistas, pocas canciones de cada uno (~500 en total).
    // Los 40 más parecidos siempre; el resto de la lista, al azar (hasta 99).
    final similarPicked = <String>[
      ...similar.take(40),
      ...(List<String>.of(similar.skip(40).toList())..shuffle()).take(59),
    ];
    final maxA = DataSaver.instance.mixArtists;
    if (similarPicked.length > maxA - 1) {
      similarPicked.removeRange(maxA - 1, similarPicked.length);
    }
    final queries = <String>[
      '$artistName ${_suffixes[DateTime.now().millisecond % _suffixes.length]}',
      for (final sn in similarPicked)
        '$sn ${_suffixes[DateTime.now().microsecond % _suffixes.length]}',
    ];
    final got = List<List<Song>>.filled(queries.length, <Song>[]);
    final api = MusicApiService();
    final maxSongs = DataSaver.instance.mixSongs;

    Future<void> job(int i) async {
      try {
        var last = <Song>[];
        await for (final l in api.searchStream(queries[i],
            max: i == 0 ? 90 : 15,
            maxPages: i == 0 ? 4 : 2,
            mustMention: i == 0 ? artistName : similarPicked[i - 1])) {
          last = l;
          got[i] = l.take(i == 0 ? 30 : 5).toList();
        }
        final pool = List<Song>.of(last)..shuffle();
        got[i] = pool.take(i == 0 ? 30 : 5).toList();
      } catch (e) {
        AppLog.w('dj_screen', e);
      }
    }

    // Hasta 16 búsquedas a la vez.
    var nextJob = 0;
    Future<void> worker() async {
      while (true) {
        final i = nextJob++;
        if (i >= queries.length) return;
        await job(i);
      }
    }

    var finished = false;
    Future<void> runAll() async {
      try {
        await Future.wait([for (var w = 0; w < 16; w++) worker()])
            .timeout(const Duration(seconds: 75));
      } catch (e) {
        AppLog.w('dj_screen', e);
      }
      finished = true;
    }

    unawaited(runAll());

    // Muestra la lista en cuanto hay una buena base y sigue llenándola.
    final t0 = DateTime.now();
    var revealed = false;
    var lastUpdate = DateTime.now();
    try {
      while (!finished) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
        if (stop?.call() ?? false) return;
        final partial = DjLogic.assemble(got, maxSongs);
        final secs = DateTime.now().difference(t0).inSeconds;
        final now = DateTime.now();
        if ((!revealed && partial.length >= 60 && secs >= 5) ||
            (revealed && now.difference(lastUpdate).inSeconds >= 4)) {
          revealed = true;
          lastUpdate = now;
          yield (
            result: RadioResult(artistName: artistName, similar: similar, tracks: partial),
            done: false,
          );
        }
      }
    } finally {
      // Si la pantalla se cerró (se canceló la escucha), también se corta.
      api.dispose();
    }
    final tracks = DjLogic.assemble(got, maxSongs);
    if (tracks.isNotEmpty) {
      yield (
        result: RadioResult(artistName: artistName, similar: similar, tracks: tracks),
        done: true,
      );
      return;
    }
    // 3) Respaldo: lista de Deezer (sin video; se busca al reproducir).
    final r = await deezer.artistRadio(name).timeout(const Duration(seconds: 25));
    yield (result: (r == null || r.tracks.isEmpty) ? null : r, done: true);
  }
}

final djRepositoryProvider = Provider<DjRepository>((ref) => const AppDjRepository());
