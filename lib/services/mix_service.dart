import 'dart:async';
import 'dart:math';


import '../models/song.dart';
import '../models/mix_def.dart';
import 'amp_tuner.dart';

export '../models/mix_def.dart';
import 'mode_catalog.dart';
import 'music_mode.dart';
import 'library_service.dart';
import 'music_api_service.dart';
import 'data_saver.dart';
import 'block_service.dart';
import 'stats_service.dart';
import 'prefs.dart';
import 'download_service.dart';
import 'app_log.dart';
import 'package:http/http.dart' as http;

/// Mixes armados con canciones de YouTube de varios artistas a la vez.
class MixService {
  // Lo que cambia entre Solo rock y Todos los géneros sale de ModeCatalog.
  static List<MixDef> get genre => ModeCatalog.genre;
  static List<MixDef> get mood => ModeCatalog.mood;


  static List<String> _own(MixDef m) => ModeCatalog.own(m);

  /// Artistas del mix (primero los propios, al azar; luego los de mixes
  /// parecidos, al azar), sin repetir. Úsalo con `keepOrder: true`.
  static List<String> pool(MixDef m) {
    final own = _own(m)..shuffle();
    final seen = <String>{...own};
    final extra = <String>[];
    final nb = ModeCatalog.neighbors;
    for (final t in nb[m.title] ?? const <String>[]) {
      final def = [...genre, ...mood].where((d) => d.title == t);
      if (def.isEmpty) continue;
      for (final a in _own(def.first)) {
        if (seen.add(a)) extra.add(a);
      }
    }
    extra.shuffle();
    return [...own, ...extra];
  }

  /// Artistas para una lista por ánimo hecha sin IA: primero los propios
  /// del ánimo y, al final, los de listas vecinas como máximo [extraShare]
  /// del total (antes se revolvían todos y ganaban los vecinos). [from] dice
  /// de qué lista vecina viene cada uno (clave: artista en minúsculas).
  static ({List<String> artists, Map<String, String> from}) moodPool(MixDef m,
      {double extraShare = 0.25}) {
    final own = _own(m)..shuffle();
    final seen = <String>{...own};
    final extra = <(String, String)>[];
    final nb = ModeCatalog.neighbors;
    for (final t in nb[m.title] ?? const <String>[]) {
      final def = [...genre, ...mood].where((d) => d.title == t);
      if (def.isEmpty) continue;
      for (final a in _own(def.first)) {
        if (seen.add(a)) extra.add((a, t));
      }
    }
    extra.shuffle();
    return moodMix(own, extra, extraShare: extraShare);
  }

  /// La parte sin catálogos de [moodPool] (para las pruebas).
  static ({List<String> artists, Map<String, String> from}) moodMix(
      List<String> own, List<(String, String)> extra,
      {double extraShare = 0.25}) {
    final room = extraShare >= 1
        ? extra.length
        : (own.length * extraShare / (1 - extraShare)).floor();
    final take = extra.take(room).toList();
    return (
      artists: [...own, for (final e in take) e.$1],
      from: {for (final e in take) e.$1.toLowerCase(): e.$2},
    );
  }

  static String _cleanArtist(String a) => SongMeta.cleanChannel(a);

  /// Artistas de arranque de cada modo (cuando aún hay pocos datos).
  static List<String> get modeSeeds => ModeCatalog.seeds;

  static List<String>? _paCache;
  static String _paMode = '';
  static DateTime _paAt = DateTime(2000);

  /// «Afinar Tu mix»: géneros que el usuario quiere sumar (como el Flow
  /// Tuner de Deezer). Cada modo guarda los suyos.
  /// ¿Hay internet de verdad? Pide una página mínima de Google (máximo
  /// 4 s). Con datos sin saldo o un wifi con página de ingreso, la
  /// respuesta no es la esperada y cuenta como «sin internet».
  static Future<bool> online() async {
    try {
      final r = await http
          .get(Uri.parse('https://www.gstatic.com/generate_204'))
          .timeout(const Duration(seconds: 4));
      return r.statusCode == 204;
    } catch (err) {
      AppLog.w('mix_service', err);
      return false;
    }
  }

  /// Tu mix sin internet: tus MP3 y descargadas de los artistas que más
  /// escuchas primero, y el resto al azar.
  static List<Song> offlineMix(List<String> artists, {int max = 60}) {
    final dl = DownloadService.instance;
    final all = [
      for (final mp3 in const [true, false])
        for (final o in dl.itemsOf(mp3: mp3)) o.song
    ];
    if (all.isEmpty) return const [];
    final want = {for (final a in artists) SongMeta.artistKey(a)};
    final mine = <Song>[], rest = <Song>[];
    for (final s in all) {
      // Ni bloqueadas ni en descanso.
      if (BlockService.instance.isBlockedSong(s)) continue;
      (want.contains(SongMeta.artistKey(s.artist)) ? mine : rest).add(s);
    }
    mine.shuffle();
    rest.shuffle();
    return [...mine.take(max ~/ 2 + max ~/ 4), ...rest].take(max).toList()
      ..shuffle();
  }

  static Future<List<String>> tuneGenres() async {
    try {
      return (await Prefs.get()).getStringList(modeKey('mix_tune_v1')) ??
          const <String>[];
    } catch (err) {
      AppLog.w('mix_service', err);
      return const <String>[];
    }
  }

  /// Géneros que se quitan de Tu mix.
  static Future<List<String>> tuneOutGenres() async {
    try {
      return (await Prefs.get()).getStringList(modeKey('mix_tune_out_v1')) ??
          const <String>[];
    } catch (err) {
      AppLog.w('mix_service', err);
      return const <String>[];
    }
  }

  static Future<void> setTuneGenres(List<String> add,
      [List<String> out = const []]) async {
    try {
      final p = await Prefs.get();
      await p.setStringList(modeKey('mix_tune_v1'), add);
      await p.setStringList(modeKey('mix_tune_out_v1'), out);
    } catch (e) { AppLog.w('mix_service', e); }
  }

  /// Tus artistas, más los de los géneros elegidos al afinar.
  static Future<List<String>> tunedArtists() async {
    var base = await personalArtists();
    final sel = (await tuneGenres()).toSet();
    final out = (await tuneOutGenres()).toSet();
    if (out.isNotEmpty) {
      // Fuera los artistas de los géneros quitados.
      final drop = {
        for (final g in genre)
          if (out.contains(g.title))
            for (final a in g.artists) a.toLowerCase()
      };
      base = [for (final a in base) if (!drop.contains(a.toLowerCase())) a];
    }
    // Afinador de distorsión: si está encendido, las perillas mandan.
    final amp = await AmpTuner.load();
    if (amp.enabled) return amp.apply(base, genre);
    if (sel.isEmpty) return base;
    final extra = <String>[
      for (final g in genre)
        if (sel.contains(g.title)) ...g.artists
    ]..shuffle();
    final seen = {for (final a in base) a.toLowerCase()};
    final add = [
      for (final a in extra)
        if (seen.add(a.toLowerCase())) a
    ].take(base.isEmpty ? 20 : 12);
    return [...base, ...add]..shuffle();
  }

  /// Artistas más presentes en favoritos (peso 2), historial (peso 1) y
  /// escuchas de los últimos 30 días (1 por escucha).
  /// Bandas elegidas a mano en «Elige tus bandas» (por modo).
  static Future<List<String>> seedArtists() async {
    try {
      final sp = await Prefs.get();
      return sp.getStringList(modeKey('seed_artists')) ?? const [];
    } catch (err) {
      AppLog.w('mix_service', err);
      return const [];
    }
  }

  static Future<void> setSeedArtists(List<String> names) async {
    try {
      final sp = await Prefs.get();
      await sp.setStringList(modeKey('seed_artists'), names);
    } catch (e) { AppLog.w('mix_service', e); }
    _paCache = null;
  }

  static Future<List<String>> personalArtists() async {
    final mk = modeKey('pa');
    if (_paCache != null &&
        _paMode == mk &&
        DateTime.now().difference(_paAt) < const Duration(minutes: 10)) {
      return _paCache!;
    }
    final score = <String, int>{};
    final display = <String, String>{};
    final titles = <String>{};
    void add(List<Song> list, int w) {
      for (final s in list) {
        titles.add(SongMeta.artistKey(s.title));
      }
      for (final s in list) {
        final a = _cleanArtist(s.artist);
        if (a.isEmpty || !SongMeta.isPlausibleArtist(a)) continue;
        final k = SongMeta.artistKey(a);
        if (k.isEmpty) continue;
        display.putIfAbsent(k, () => a);
        score[k] = (score[k] ?? 0) + w;
      }
    }

    try {
      add(await LibraryService.instance.favorites(), 2);
      add(await LibraryService.instance.history(), 1);
    } catch (e) { AppLog.w('mix_service', e); }
    // Las escuchas también cuentan: el historial guarda cada canción una
    // sola vez, así que 6 escuchas de un artista valían 1.
    try {
      for (final p in await StatsService.instance.plays(days: 30)) {
        final a = _cleanArtist(p.artist);
        if (a.isEmpty || !SongMeta.isPlausibleArtist(a)) continue;
        final k = SongMeta.artistKey(a);
        if (k.isEmpty) continue;
        display.putIfAbsent(k, () => a);
        score[k] = (score[k] ?? 0) + 1;
      }
    } catch (e) { AppLog.w('mix_service', e); }
    // Bandas elegidas en el primer uso («Elige 3 bandas»): cuentan como
    // favoritas fuertes, así Tu mix funciona desde el primer día.
    for (final a in await seedArtists()) {
      final k = SongMeta.artistKey(a);
      if (k.isEmpty) continue;
      display.putIfAbsent(k, () => a);
      score[k] = (score[k] ?? 0) + 3;
    }
    // Fuera: nombres que en realidad son títulos de canción («Killing In
    // The Name» guardado como artista) y los que aparecen una sola vez.
    final keys = score.keys
        .where((k) => score[k]! >= 2 && !titles.contains(k))
        .toList()
      ..sort((a, b) => score[b]!.compareTo(score[a]!));
    final out = [for (final k in keys.take(30)) display[k]!];
    _paCache = out;
    _paMode = mk;
    _paAt = DateTime.now();
    return out;
  }

  /// Canciones que sonaron en los últimos 3 días (videoId y título|artista).
  /// Los mixes las dejan al final: así no salen siempre las mismas.
  static Set<String> _heard = <String>{};
  static DateTime? _heardAt;

  static Future<void> _loadHeard() async {
    final at = _heardAt;
    if (at != null && DateTime.now().difference(at).inMinutes < 10) return;
    _heardAt = DateTime.now();
    try {
      final out = <String>{};
      for (final p in await StatsService.instance.plays(days: 3)) {
        if (p.videoId.isNotEmpty) out.add(p.videoId);
        out.add(BlockService.songKeyOf(p.title, p.artist));
      }
      _heard = out;
    } catch (e) { AppLog.w('mix_service', e); }
  }

  static bool _wasHeard(Song s) =>
      (s.videoId.isNotEmpty && _heard.contains(s.videoId)) ||
      _heard.contains(BlockService.songKeyOf(s.title, s.artist));

  /// Emite la lista acumulada (intercalando artistas) a medida que llegan
  /// resultados de YouTube.
  static Stream<List<Song>> buildMix(List<String> artists,
      {int pick = 70, int perArtist = 4, bool keepOrder = false}) {
    final ctrl = StreamController<List<Song>>();
    final names = List<String>.of(artists);
    if (!keepOrder) names.shuffle();
    final maxA = DataSaver.instance.mixArtists;
    final maxS = DataSaver.instance.mixSongs;
    final chosen = names.take(pick < maxA ? pick : maxA).toList();
    final api = MusicApiService();
    final got = List<List<Song>>.filled(chosen.length, <Song>[]);
    var cancelled = false;
    var pending = chosen.length;

    void emit() {
      if (cancelled || ctrl.isClosed) return;
      final seen = <String>{};
      final out = <Song>[];
      var i = 0;
      var any = true;
      // Lo escuchado hace poco va al final de cada artista.
      final lists = [
        for (final l in got)
          [...l.where((s) => !_wasHeard(s)), ...l.where(_wasHeard)]
      ];
      while (any) {
        any = false;
        for (final l in lists) {
          if (i < l.length) {
            any = true;
            if (!BlockService.instance.isBlockedSong(l[i]) && seen.add(l[i].videoId)) out.add(l[i]);
          }
        }
        i++;
      }
      ctrl.add(out.length > maxS ? out.take(maxS).toList() : out);
    }

    ctrl.onCancel = () {
      cancelled = true;
      try {
        api.dispose();
      } catch (e) { AppLog.w('mix_service', e); }
    };

    if (chosen.isEmpty) {
      ctrl.close();
      return ctrl.stream;
    }
    unawaited(_loadHeard());
    Future<void> job(int i) async {
      try {
        // Sufijo aleatorio y reserva: cada mix sale distinto.
        const suffixes = ['official audio', 'lyrics', 'official video', 'audio'];
        final suffix = suffixes[Random().nextInt(suffixes.length)];
        List<Song> last = <Song>[];
        await for (final l in api.searchStream('${chosen[i]} $suffix',
            max: perArtist * 3, maxPages: 2, mustMention: chosen[i])) {
          if (cancelled) return;
          last = l;
          got[i] = l.take(perArtist).toList();
          emit();
        }
        // Lo no escuchado en los últimos 3 días primero, ANTES de recortar
        // (antes se recortaba al azar y lo reciente seguía entrando).
        final fresh = last.where((s) => !_wasHeard(s)).toList()..shuffle();
        final heard = last.where(_wasHeard).toList()..shuffle();
        got[i] = [...fresh, ...heard].take(perArtist).toList();
        emit();
      } catch (e) { AppLog.w('mix_service', e); } finally {
        pending--;
        if (pending == 0 && !cancelled && !ctrl.isClosed) {
          try {
            api.dispose();
          } catch (e) { AppLog.w('mix_service', e); }
          unawaited(ctrl.close());
        }
      }
    }

    // Máximo 14 búsquedas a la vez.
    var nextJob = 0;
    Future<void> worker() async {
      while (!cancelled) {
        final i = nextJob++;
        if (i >= chosen.length) return;
        await job(i);
      }
    }

    for (var w = 0; w < 14; w++) {
      worker();
    }
    return ctrl.stream;
  }
}
