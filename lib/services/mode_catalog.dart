import '../models/mix_def.dart';
import 'artist_pools.dart';
import 'general_catalog.dart';
import 'music_mode.dart';
import 'rock_catalog.dart';

/// Un solo lugar para el catálogo de cada modo (Solo rock o Todos los
/// géneros): mixes, artistas, mixes vecinos y artistas de arranque. Antes
/// cada servicio preguntaba el modo por su cuenta.
class ModeCatalog {
  ModeCatalog._();

  static bool get _general => MusicModeService.general;

  static List<MixDef> get genre =>
      _general ? GeneralCatalog.genre : RockCatalog.genre;

  static List<MixDef> get mood =>
      _general ? GeneralCatalog.mood : RockCatalog.mood;

  /// Artistas por nombre de mix.
  static Map<String, List<String>> get pools =>
      _general ? GeneralCatalog.pools : kMixArtistPools;

  /// Mixes parecidos a cada mix (para completar listas).
  static Map<String, List<String>> get neighbors =>
      _general ? GeneralCatalog.neighbors : RockCatalog.neighbors;

  /// Artistas de arranque (cuando aún hay pocos datos).
  static List<String> get seeds => _general
      ? const ['Shakira', 'Karol G', 'Carlos Vives', 'Grupo Niche',
          'Bad Bunny', 'Dua Lipa', 'Morat', 'Silvestre Dangond']
      : RockCatalog.seeds;

  /// Artistas de respaldo cuando una lista no tiene de dónde sacar.
  static List<String> get fallback =>
      (_general ? GeneralCatalog.pools['Pop latino'] : kMixArtistPools['Rock clásico']) ??
      const <String>[];

  /// Artistas propios de un mix, sin repetir.
  static List<String> own(MixDef m) => _general
      ? <String>{
          ...m.artists,
          ...(GeneralCatalog.pools[m.title] ?? const <String>[]),
        }.toList()
      : <String>{
          ...(kMixArtistPools[m.title] ?? const <String>[]),
          ...m.artists,
          ...(RockCatalog.extra[m.title] ?? const <String>[]),
          if (m.title == 'Rock en español') ...RockCatalog.esExtra,
        }.toList();
}
