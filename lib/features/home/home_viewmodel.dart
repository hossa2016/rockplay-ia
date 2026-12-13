import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../data/repositories/activity_repository.dart';
import '../../data/repositories/concert_repository.dart';
import '../../data/repositories/library_repository.dart';
import '../../models/song.dart';
import '../../services/app_log.dart';
import '../../services/day_part.dart';
import '../../services/music_mode.dart';
import '../../services/text_norm.dart';
import '../../theme/app_theme.dart';
import '../../widgets/live_for_you.dart';
import '../../data/repositories/catalog_repository.dart';

/// Para no gastar red en vano: si falla, se muestra vacío o «Reintentar».
Duration? _noRetry(int _, Object __) => null;

// ------------------------------------------------------------------- Datos

/// Lo último escuchado y cuántas favoritas hay.
class HomeRecent {
  final List<Song> recent;
  final int favCount;
  const HomeRecent({this.recent = const [], this.favCount = 0});
}

final homeRecentProvider = FutureProvider.autoDispose<HomeRecent>((ref) async {
  ref.watch(libraryRevisionProvider);
  ref.watch(musicModeProvider);
  final lib = ref.watch(libraryRepositoryProvider);
  try {
    final h = await lib.history();
    final fav = (await lib.favorites()).length;
    return HomeRecent(recent: h.take(12).toList(), favCount: fav);
  } catch (e) {
    AppLog.w('home_vm', e);
    return const HomeRecent();
  }
}, retry: _noRetry);

/// Día de los mixes diarios: cambia a las 5 a. m., no a medianoche.
int homeMixDay([DateTime? now]) =>
    (now ?? DateTime.now()).subtract(const Duration(hours: 5)).day;

/// 2 a 4 mixes diarios. El argumento es [homeMixDay]: al cambiar el día se
/// arman otros.
/// Los 3 artistas en los que se basa «Tu mix» (favoritas, historial y
/// escuchas del último mes), para decirlo en la tarjeta.
final mixBasisProvider =
    FutureProvider.autoDispose<List<String>>((ref) async {
  ref.watch(musicModeProvider);
  try {
    final l = await ref.watch(catalogRepositoryProvider).personalArtists();
    return l.toSet().take(3).toList();
  } catch (e) {
    AppLog.w('home_vm', e);
    return const [];
  }
});

final dailyMixesProvider =
    FutureProvider.autoDispose.family<List<MixDef>, int>((ref, day) {
  ref.watch(musicModeProvider);
  return HomeData.buildDaily(ref.watch(catalogRepositoryProvider));
}, retry: _noRetry);

/// Discos nuevos de tus artistas (lo nuevo primero).
final releasesProvider =
    FutureProvider.autoDispose<List<ReleaseItem>>((ref) async {
  ref.watch(musicModeProvider);
  final cat = ref.watch(catalogRepositoryProvider);
  var names = <String>[];
  try {
    names = await cat.personalArtists();
  } catch (e) {
    AppLog.w('home_vm', e);
  }
  names = names.toSet().take(12).toList();
  final act = ref.watch(activityRepositoryProvider);
  await act.loadSeenReleases();
  final l = await cat.recentReleases(names);
  l.sort((a, b) => (act.isNewRelease(b.album.id) ? 1 : 0) -
      (act.isNewRelease(a.album.id) ? 1 : 0));
  return l;
}, retry: _noRetry);

/// Artistas emergentes parecidos a los tuyos.
final emergingProvider =
    FutureProvider.autoDispose<List<ArtistInfo>>((ref) async {
  final general = ref.watch(musicModeProvider) == MusicMode.general;
  final fav = ref.read(favGenresProvider);
  final cat = ref.watch(catalogRepositoryProvider);
  var seeds = <String>[];
  try {
    seeds = await cat.personalArtists();
  } catch (e) {
    AppLog.w('home_vm', e);
  }
  seeds = HomeData.emergingSeeds(seeds,
      general: general,
      favGenres: fav,
      modeSeeds: cat.modeSeeds,
      random: math.Random());
  return cat.emerging(seeds, groupOf: HomeData.genreOfSeed);
}, retry: _noRetry);

/// ¿Toca recordar la copia de seguridad? (cambia al hacer una).
final backupDueProvider = FutureProvider.autoDispose<bool>((ref) {
  final act = ref.watch(activityRepositoryProvider);
  watchListenable(ref, act.backupDone);
  return act.backupDue();
}, retry: _noRetry);

/// La última emisora escuchada (cambia al oír otra).
final lastRadioProvider = FutureProvider.autoDispose<RadioStation?>((ref) {
  final act = ref.watch(activityRepositoryProvider);
  watchListenable(ref, act.lastRadioChanged);
  return act.lastRadio();
}, retry: _noRetry);

/// Aviso del asistente: una banda que escuchas toca pronto.
class HomeNudge {
  final String title;
  final String text;
  final IconData icon;
  final String band;
  const HomeNudge(this.title, this.text, this.icon, {this.band = ''});
}

final nudgeProvider = FutureProvider.autoDispose<HomeNudge?>((ref) async {
  ref.watch(musicModeProvider);
  try {
    final top = await ref.read(activityRepositoryProvider).topArtists();
    if (top.isEmpty) return null;
    final svc = ref.read(concertRepositoryProvider);
    await svc.ensureLoaded();
    return HomeData.nudgeFor(top, svc.state.value.items,
        above: liveForYouShown.value?.band);
  } catch (_) {
    return null;
  }
}, retry: _noRetry);

// ------------------------------------------------------------------ Estado

/// Lo que elige el usuario en Inicio.
class HomeUi {
  /// Descubrir: 0 emergentes, 1 lanzamientos, 2 Hecho en Colombia.
  final int disc;
  final String sceneFilter;
  final bool mixStarting;
  final bool nudgeClosed;

  /// «Más tarde» en el aviso de copia de seguridad.
  final bool backupHidden;

  const HomeUi({
    this.disc = 0,
    this.sceneFilter = 'Todo',
    this.mixStarting = false,
    this.nudgeClosed = false,
    this.backupHidden = false,
  });

  HomeUi copyWith({
    int? disc,
    String? sceneFilter,
    bool? mixStarting,
    bool? nudgeClosed,
    bool? backupHidden,
  }) =>
      HomeUi(
        disc: disc ?? this.disc,
        sceneFilter: sceneFilter ?? this.sceneFilter,
        mixStarting: mixStarting ?? this.mixStarting,
        nudgeClosed: nudgeClosed ?? this.nudgeClosed,
        backupHidden: backupHidden ?? this.backupHidden,
      );
}

class HomeViewModel extends Notifier<HomeUi> {
  /// Discos que se ven en Lanzamientos (quedan vistos al salir de ahí).
  List<String> _relIds = const [];
  bool _tracking = false;
  int _disc = 0;

  @override
  HomeUi build() {
    ref.watch(musicModeProvider);
    _tracking = false;
    _relIds = const [];
    _disc = 0;
    // Al salir de Inicio con Lanzamientos abierto, quedan vistos.
    ref.onDispose(() {
      if (_disc == 1) _markReleasesSeen();
    });
    return const HomeUi();
  }

  void _markReleasesSeen() {
    if (_relIds.isNotEmpty) {
      unawaited(ref.read(activityRepositoryProvider).markReleasesSeen(_relIds));
    }
  }

  /// Anota los discos de Lanzamientos cuando llegan (sin pedirlos antes de
  /// abrir esa pestaña).
  void _trackReleases() {
    if (_tracking) return;
    _tracking = true;
    ref.listen<AsyncValue<List<ReleaseItem>>>(releasesProvider, (_, n) {
      final l = n.value;
      if (l != null) _relIds = [for (final r in l) r.album.id];
    }, fireImmediately: true);
  }

  void setDisc(int i) {
    if (_disc == 1 && i != 1) _markReleasesSeen();
    if (i == 1) _trackReleases();
    _disc = i;
    state = state.copyWith(disc: i);
  }

  void setScene(String f) => state = state.copyWith(sceneFilter: f);
  void closeNudge() => state = state.copyWith(nudgeClosed: true);

  /// ¿Empezó? false si ya estaba armando Tu mix (no se toca dos veces).
  bool startMix() {
    if (state.mixStarting) return false;
    state = state.copyWith(mixStarting: true);
    return true;
  }

  void endMix() {
    if (ref.mounted) state = state.copyWith(mixStarting: false);
  }

  void snoozeBackup() {
    unawaited(ref.read(activityRepositoryProvider).snoozeBackup());
    state = state.copyWith(backupHidden: true);
  }

  void retryReleases() => ref.invalidate(releasesProvider);
  void retryEmerging() => ref.invalidate(emergingProvider);

  /// Deslizar hacia abajo: todo se vuelve a pedir.
  Future<void> refresh() async {
    state = state.copyWith(nudgeClosed: false);
    ref.invalidate(dailyMixesProvider);
    ref.invalidate(nudgeProvider);
    ref.invalidate(releasesProvider);
    ref.invalidate(emergingProvider);
    ref.invalidate(homeRecentProvider);
    try {
      await ref.read(homeRecentProvider.future);
    } catch (e) {
      AppLog.w('home_vm', e);
    }
  }
}

final homeViewModelProvider =
    NotifierProvider.autoDispose<HomeViewModel, HomeUi>(HomeViewModel.new);

// ------------------------------------------------------------------ Reglas

/// Cálculos de Inicio, sin estado de pantalla.
class HomeData {
  HomeData._();

  /// Artistas de referencia por género favorito (Pulso).
  static const Map<String, List<String>> genreSeeds = {
    'Pop': ['Dua Lipa', 'Taylor Swift'],
    'Pop latino': ['Morat', 'Sebastián Yatra'],
    'Baladas': ['Ricardo Arjona', 'Laura Pausini'],
    'Salsa': ['Grupo Niche', 'Marc Anthony'],
    'Reguetón': ['Feid', 'Karol G'],
    'Vallenato': ['Silvestre Dangond', 'Carlos Vives'],
    'Rock': ['Soda Stereo', 'Foo Fighters'],
    'Electrónica': ['Bomba Estéreo', 'Calvin Harris'],
    'Jazz': ['Norah Jones', 'Michael Bublé'],
    'Clásica': ['Ludovico Einaudi', 'Yo-Yo Ma'],
  };

  /// Género de cada artista de referencia (tope de 2 nuevos por género).
  static final Map<String, String> genreOfSeed = {
    for (final e in genreSeeds.entries)
      for (final a in e.value) a: e.key,
  };

  /// Saludo según la hora y tu nombre.
  static String greeting(DayPart part, String name) {
    final base = switch (part) {
      DayPart.madrugada => 'Todavía despierto',
      DayPart.manana => 'Buenos días',
      DayPart.tarde => 'Buenas tardes',
      DayPart.noche => 'Buenas noches',
    };
    return name.isEmpty ? base : '$base, $name';
  }

  /// Mixes de ánimo ordenados para esta hora: tranquilo de noche, con
  /// energía de mañana, de carretera el fin de semana.
  static String firstMoodFor(DateTime now) {
    final weekend = now.weekday >= DateTime.saturday;
    final p = dayPart(now);
    if (p == DayPart.madrugada || now.hour >= 22) return 'Tranquilo';
    if (weekend && p != DayPart.noche && now.hour >= 8) return 'Para manejar';
    if (p == DayPart.manana) return 'Energía';
    if (p == DayPart.noche || now.hour >= 17) return 'Para entrenar';
    return 'Nostalgia';
  }

  static List<MixDef> hourMixes([DateTime? now]) {
    final first = firstMoodFor(now ?? DateTime.now());
    final l = List<MixDef>.of(MixCatalog.mood);
    l.sort((x, y) => (x.title == first ? 0 : 1) - (y.title == first ? 0 : 1));
    return l;
  }

  /// «System of a Down, Mudvayne y más».
  static String names(List<String> a) => a.length <= 1
      ? (a.isEmpty ? '' : a.first)
      : '${a.take(2).join(', ')}${a.length > 2 ? ' y más' : ''}';

  /// Semillas de «Artistas emergentes».
  static List<String> emergingSeeds(List<String> mine,
      {required bool general,
      required List<String> favGenres,
      required List<String> modeSeeds,
      required math.Random random}) {
    var seeds = List<String>.of(mine);
    if (general) {
      // Cuota de variedad: como máximo la mitad de las semillas son tuyas;
      // el resto sale de tus géneros favoritos o de las semillas del modo.
      final own = (seeds.toSet().toList()..shuffle(random)).take(3).toList();
      final other = <String>[
        // El rock no cuenta como «otro género» en Pulso: ya lo tienes.
        for (final g in favGenres)
          if (g != 'Rock') ...(genreSeeds[g] ?? const <String>[]),
        ...modeSeeds,
      ]..shuffle(random);
      final keys = own.map(SongMeta.artistKey).toSet();
      seeds = [...own];
      for (final o in other) {
        if (seeds.length >= 6) break;
        if (keys.add(SongMeta.artistKey(o))) seeds.add(o);
      }
      return seeds;
    }
    if (seeds.length < 3) {
      seeds = [
        ...seeds,
        'Nirvana', 'Foo Fighters', 'Soda Stereo', 'Pearl Jam', 'Green Day',
        'Metallica',
      ];
    }
    return (seeds.toSet().toList()..shuffle(random)).take(6).toList();
  }

  /// Aviso de concierto de una banda que escuchas. No repite el que ya
  /// muestra la tarjeta de Conciertos ni el de «En vivo para ti» ([above]).
  static HomeNudge? nudgeFor(List<String> top, List<Concert> concerts,
      {String? above}) {
    final shownInCard =
        concerts.where((c) => !c.lineupUnknown && !isTribute(c)).firstOrNull;
    // Palabras completas: «Kiss» no es «Kissin' Dynamite».
    bool sameBand(String band, String artist) =>
        ' ${TextNorm.words(band)} '.contains(' ${TextNorm.words(artist)} ');
    for (final a in top) {
      if (above != null && sameBand(above, a)) continue;
      for (final c in concerts) {
        if (identical(c, shownInCard)) continue;
        if (!isTribute(c) && sameBand(c.band, a)) {
          final city = concertCity(c);
          final d = c.date;
          final when = d != null
              ? '${d.day} ${kMonthsShort[d.month - 1].toLowerCase()}'
              : (c.when.isEmpty ? 'Fecha por confirmar' : c.when);
          return HomeNudge(
            '$a en ${city.isEmpty ? 'Colombia' : city}',
            '$when${c.venue.isEmpty ? ' · lugar por confirmar' : ' · ${c.venue}'}',
            Icons.confirmation_number_outlined,
            band: a,
          );
        }
      }
    }
    return null;
  }

  /// Artistas parecidos de los mixes diarios, por día (estables al refrescar).
  static final Map<String, List<String>> _relatedCache = {};

  /// 2 a 4 mixes diarios que se renuevan solos cada mañana (5 a. m.).
  static Future<List<MixDef>> buildDaily(CatalogRepository cat) async {
    var arts = <String>[];
    try {
      arts = await cat.personalArtists();
    } catch (e) {
      AppLog.w('home_vm', e);
    }
    final uniq = <String>[];
    final seen = <String>{};
    for (final a in arts) {
      if (seen.add(a.toLowerCase())) uniq.add(a);
    }
    // Pocos datos: se completa con artistas de arranque del modo hasta 6.
    final mine = uniq.length;
    if (uniq.length < 6) {
      for (final a in cat.modeSeeds) {
        if (uniq.length >= 6) break;
        if (seen.add(a.toLowerCase())) uniq.add(a);
      }
    }
    // Si dominan los de arranque, se dice con honestidad.
    final starter = mine * 2 < uniq.length;
    final d = DateTime.now().subtract(const Duration(hours: 5));
    final seed = d.year * 400 + d.month * 32 + d.day;
    uniq.shuffle(math.Random(seed));
    final n = uniq.length >= 12 ? 4 : (uniq.length >= 8 ? 3 : 2);
    // Reparto parejo (sin mínimo de 3: con 6 artistas, 3 y 3).
    final per = (uniq.length / n).ceil().clamp(1, 10).toInt();
    final groups = [
      for (var i = 0; i < n; i++)
        if (uniq.skip(i * per).isNotEmpty) uniq.skip(i * per).take(per).toList()
    ];
    // Descubrimiento: el Mix diario 1 es «lo de siempre»; los demás suman 3
    // artistas parecidos (Deezer) que no escuchas.
    final extra = await Future.wait([
      for (var i = 0; i < groups.length; i++)
        i == 0 || starter
            ? Future.value(const <String>[])
            : _related(cat, groups[i], seen, seed + i),
    ]);
    return [
      for (var i = 0; i < groups.length; i++)
        MixDef(
          'Mix diario ${i + 1}',
          starter
              ? 'Para empezar · se ajusta a lo que escuches'
              : extra[i].isEmpty
                  ? names(groups[i])
                  : '${names(groups[i].take(2).toList())} y parecidos',
          const [
            Icons.today_rounded,
            Icons.bolt_rounded,
            Icons.album_rounded,
            Icons.graphic_eq_rounded
          ][i % 4],
          AppPalettes.cards[i % AppPalettes.cards.length],
          [...groups[i], ...extra[i]],
        ),
    ];
  }

  /// Hasta 3 artistas parecidos a los de [group] que no están en [mine].
  static Future<List<String>> _related(CatalogRepository cat,
      List<String> group, Set<String> mine, int seed) async {
    final ck = '$seed|${group.first}';
    final hit = _relatedCache[ck];
    if (hit != null) return hit;
    try {
      final similar = await cat
          .similarArtists(group.first)
          .timeout(const Duration(seconds: 6));
      if (similar == null) return const <String>[];
      final out = <String>[];
      final mineK = {for (final m in mine) TextNorm.key(m)};
      for (final a in similar.toList()..shuffle(math.Random(seed))) {
        if (mineK.contains(TextNorm.key(a)) || cat.isBlockedArtist(a)) continue;
        out.add(a);
        if (out.length == 3) break;
      }
      return _relatedCache[ck] = out;
    } catch (_) {
      return const <String>[];
    }
  }
}
