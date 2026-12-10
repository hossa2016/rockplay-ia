import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../data/repositories/concert_repository.dart';
import '../../services/concert_service.dart';
import '../../services/music_mode.dart';
import '../../services/radar_service.dart';

/// Filtros que elige el usuario en la pantalla de Conciertos.
class ConcertsFilters {
  final String city;
  final String genre;

  /// Solo los conciertos de esta banda (el aviso de Inicio lleva directo).
  final String? focus;

  const ConcertsFilters({
    this.city = ConcertsLogic.all,
    this.genre = ConcertsLogic.allGenres,
    this.focus,
  });

  ConcertsFilters copyWith({String? city, String? genre, bool clearFocus = false}) =>
      ConcertsFilters(
        city: city ?? this.city,
        genre: genre ?? this.genre,
        focus: clearFocus ? null : focus,
      );
}

/// ViewModel de Conciertos: guarda los filtros y expone las acciones.
/// No sabe nada de widgets; la pantalla solo lo lee y le avisa los toques.
class ConcertsViewModel extends Notifier<ConcertsFilters> {
  ConcertsViewModel(this.focusBand);

  final String? focusBand;

  @override
  ConcertsFilters build() => ConcertsFilters(focus: focusBand);

  void setCity(String city) => state = state.copyWith(city: city);
  void setGenre(String genre) => state = state.copyWith(genre: genre);
  void clearFocus() => state = state.copyWith(clearFocus: true);

  Future<void> refresh() => ref.read(concertRepositoryProvider).refresh();

  /// Bares que sigue el usuario: uno por línea. Después muestra la pestaña
  /// Bares y busca de nuevo.
  Future<void> saveBars(String text) async {
    final svc = ref.read(concertRepositoryProvider);
    await svc.saveBars(text.split('\n'));
    if (!ref.mounted) return;
    state = state.copyWith(city: ConcertsLogic.bars);
    unawaited(svc.refresh());
  }
}

/// Un ViewModel por pantalla abierta (el argumento es la banda enfocada).
final concertsViewModelProvider = NotifierProvider.autoDispose
    .family<ConcertsViewModel, ConcertsFilters, String?>(ConcertsViewModel.new);

/// Lo que la pantalla dibuja, ya calculado.
class ConcertsView {
  final ConcertsFilters filters;
  final List<Concert> list;
  final bool loading;
  final String status;
  final String emptyText;
  final List<String> myBands;
  final bool showGenres;
  final String log;

  const ConcertsView({
    required this.filters,
    required this.list,
    required this.loading,
    required this.status,
    required this.emptyText,
    required this.myBands,
    required this.showGenres,
    required this.log,
  });

  /// La banda tuya en ese concierto, si hay.
  String? mineOf(Concert c) => RadarService.matchBand(c, myBands);
}

final concertsViewProvider =
    Provider.autoDispose.family<ConcertsView, String?>((ref, focus) {
  final s = ref.watch(concertStateProvider);
  final f = ref.watch(concertsViewModelProvider(focus));
  final bands = ref.watch(myBandsProvider).value ?? const <String>[];
  final general = ref.watch(musicModeProvider) == MusicMode.general;
  final list = ConcertsLogic.filter(
    s.items,
    f,
    general: general,
    favGenres: ref.watch(favGenresProvider),
    myBands: bands,
    isBar: ref.watch(isBarProvider),
  );
  return ConcertsView(
    filters: f,
    list: list,
    loading: s.loading,
    status: ConcertsLogic.status(s),
    emptyText: ConcertsLogic.emptyText(f.city, loading: s.loading, myBands: bands),
    myBands: bands,
    showGenres: general,
    log: ref.watch(concertLogProvider),
  );
});

/// Reglas de la pantalla, sin estado: se prueban sin widgets ni servicios.
class ConcertsLogic {
  ConcertsLogic._();

  static const String mine = 'Tus bandas';
  static const String all = 'Todas';
  static const String bars = 'Bares';
  static const String others = 'Otras';
  static const List<String> cities = [
    mine, all, 'Bogotá', 'Medellín', 'Cali', bars, others,
  ];
  static const List<String> _main = ['bogot', 'medell', 'cali'];

  /// Filtro por género (solo en el modo «Todos los géneros»).
  static const String allGenres = 'Todos';
  static const String myGenres = 'Mis géneros';
  static const List<String> genres = [
    allGenres,
    myGenres,
    'Pop',
    'Salsa',
    'Urbano',
    'Vallenato',
    'Rock',
    'Electrónica',
    'Jazz y clásica',
    'Otros',
  ];
  static const Map<String, List<String>> _genreWords = {
    'Pop': ['pop', 'pop latino', 'balada', 'baladas'],
    'Salsa': ['salsa', 'tropical', 'merengue', 'bachata'],
    'Urbano': ['urban', 'regue', 'trap', 'hip', 'rap'],
    'Vallenato': ['vallenato', 'regional', 'popular'],
    'Rock': ['rock', 'metal', 'punk', 'grunge', 'indie', 'alternativ'],
    'Electrónica': ['electrónica', 'electronica', 'house', 'techno', 'edm'],
    'Jazz y clásica': ['jazz', 'clásica', 'clasica', 'sinfónica', 'ópera', 'opera'],
  };

  /// Tus géneros favoritos (Ajustes) llevados a los grupos del filtro.
  static const Map<String, String> _favMap = {
    'Pop': 'Pop',
    'Pop latino': 'Pop',
    'Baladas': 'Pop',
    'Salsa': 'Salsa',
    'Reguetón': 'Urbano',
    'Vallenato': 'Vallenato',
    'Rock': 'Rock',
    'Electrónica': 'Electrónica',
    'Jazz': 'Jazz y clásica',
    'Clásica': 'Jazz y clásica',
  };

  static bool inGenre(Concert c, String g, List<String> favGenres) {
    if (g == myGenres) {
      final groups = {for (final f in favGenres) _favMap[f] ?? f};
      return groups.any((x) => inGenre(c, x, favGenres));
    }
    final t = c.genre.toLowerCase();
    if (g == 'Otros') {
      return !_genreWords.keys.any((k) => inGenre(c, k, favGenres));
    }
    // Palabra completa (o prefijo de palabra): «popular» no es «pop».
    final words = t.split(RegExp(r'[^a-záéíóúñü]+'));
    return (_genreWords[g] ?? const []).any((w) => w.contains(' ')
        ? t.contains(w)
        : words.any((x) => x == w || (w.length >= 5 && x.startsWith(w))));
  }

  static bool _isMain(String city) {
    final c = city.toLowerCase();
    return _main.any(c.contains);
  }

  static List<Concert> filter(
    List<Concert> all,
    ConcertsFilters f, {
    required bool general,
    required List<String> favGenres,
    required List<String> myBands,
    required bool Function(Concert) isBar,
  }) {
    final focus = f.focus?.toLowerCase();
    if (focus != null && focus.isNotEmpty) {
      // Palabra completa: «Ghost» no es «Ghostemane».
      final re = RegExp(
          '(^|[^a-záéíóúñü0-9])${RegExp.escape(focus)}(\$|[^a-záéíóúñü0-9])');
      final only = all
          .where((c) => !isTribute(c) && re.hasMatch(c.band.toLowerCase()))
          .toList();
      if (only.isNotEmpty) return only;
    }
    if (general && f.genre != allGenres) {
      all = all.where((c) => inGenre(c, f.genre, favGenres)).toList();
    }
    switch (f.city) {
      case mine:
        return all.where((c) => RadarService.matchBand(c, myBands) != null).toList();
      case ConcertsLogic.all:
        return all;
      case bars:
        return all.where(isBar).toList();
      case others:
        return all.where((c) => !_isMain(concertCity(c))).toList();
    }
    final k = f.city.toLowerCase().substring(0, 4);
    return all.where((c) => concertCity(c).toLowerCase().contains(k)).toList();
  }

  /// Línea de estado de arriba.
  static String status(ConcertState s) => s.loading
      ? 'Buscando conciertos en internet…'
      : s.noKey
          ? 'Falta una clave de Gemini o Groq (Ajustes → Inteligencia artificial).'
          : s.error ?? concertsUpdatedLabel(s.updatedAt);

  /// Mensaje cuando el filtro no deja ningún concierto.
  static String emptyText(String city,
          {required bool loading, required List<String> myBands}) =>
      loading
          ? 'Esto puede tardar hasta un minuto.'
          : city == mine
              ? (myBands.isEmpty
                  ? 'Escucha música para que sepa cuáles son tus bandas, o sigue a un artista desde su página.'
                  : 'Ninguna de tus bandas tiene conciertos anunciados en Colombia por ahora. Te aviso cuando aparezca uno.')
              : city == bars
                  ? 'Todavía no hay toques en tus bares.\n\nPara leer sus flyers de Instagram, toca la copa de arriba y escribe el @usuario de cada bar.'
                  : 'No hay conciertos encontrados${city == ConcertsLogic.all ? '' : ' en esta ciudad'}.';

  /// Encabezado de mes («DICIEMBRE 2026») o «FECHA POR CONFIRMAR».
  static String group(Concert c) {
    final d = c.date;
    if (d == null) return 'FECHA POR CONFIRMAR';
    return '${kMonthsLong[d.month - 1]} ${d.year}'.toUpperCase();
  }

  /// «Hoy», «Mañana», «En 5 días» (vacío si ya pasó o no hay fecha).
  static String daysTo(DateTime? d, {DateTime? now}) {
    if (d == null) return '';
    final n0 = now ?? DateTime.now();
    final n = DateTime(d.year, d.month, d.day)
        .difference(DateTime(n0.year, n0.month, n0.day))
        .inDays;
    if (n < 0) return '';
    return n == 0 ? 'Hoy' : (n == 1 ? 'Mañana' : 'En $n días');
  }

  /// Separa el nombre de la gira entre paréntesis al final.
  static (String, String) tourSplit(String t) {
    final m = RegExp(r'^(.+?)\s*\(([^()]{6,})\)\s*$').firstMatch(t);
    if (m == null) return (t, '');
    return (m.group(1)!.trim(), m.group(2)!.trim());
  }

  /// Para festivales "Festival X (Banda A, Banda B)" busca la primera banda.
  static String bandQuery(String band) {
    final i = band.indexOf('(');
    if (i < 0) return band;
    final inside = band.substring(i + 1).replaceAll(')', '');
    final first = inside.split(',').first.trim();
    return first.isEmpty ? band.substring(0, i).trim() : first;
  }
}
