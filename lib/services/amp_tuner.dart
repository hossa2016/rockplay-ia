import 'dart:convert';

import '../models/mix_def.dart';
import 'music_mode.dart';
import 'prefs.dart';
import 'app_log.dart';

/// «Afinador de distorsión»: cuatro perillas de amplificador que mueven
/// Tu mix y las recomendaciones.
///
/// - Ganancia: suave ↔ pesado.
/// - Época: clásicos ↔ actual.
/// - Descubrimiento: lo de siempre ↔ bandas nuevas para ti.
/// - Idioma: inglés ↔ español.
///
/// Cada género del catálogo tiene su lugar en esas escalas; las perillas
/// eligen los géneros más cercanos y cuánto de lo nuevo entra en el mix.
class AmpTuner {
  final bool enabled;
  final double gain, era, discovery, language;
  const AmpTuner(
      {this.enabled = false,
      this.gain = 0.5,
      this.era = 0.5,
      this.discovery = 0.3,
      this.language = 0.3});

  AmpTuner copyWith(
          {bool? enabled,
          double? gain,
          double? era,
          double? discovery,
          double? language}) =>
      AmpTuner(
        enabled: enabled ?? this.enabled,
        gain: gain ?? this.gain,
        era: era ?? this.era,
        discovery: discovery ?? this.discovery,
        language: language ?? this.language,
      );

  /// Posición de cada género: (ganancia, época, idioma).
  static const Map<String, List<double>> _place = {
    // Modo Rock
    'Baladas rock': [0.10, 0.35, 0.0],
    'Indie y brit': [0.30, 0.80, 0.0],
    'Rock en español': [0.45, 0.50, 1.0],
    'Rock clásico': [0.40, 0.05, 0.0],
    'Rock 80s': [0.50, 0.30, 0.0],
    'Alternativo 2000s': [0.55, 0.85, 0.0],
    'Grunge y 90s': [0.65, 0.55, 0.0],
    'Hard rock': [0.75, 0.35, 0.0],
    'Punk rock': [0.80, 0.45, 0.0],
    'Heavy metal': [1.00, 0.40, 0.0],
    // Modo Pulso
    'Clásica': [0.05, 0.05, 0.0],
    'Baladas': [0.10, 0.40, 0.6],
    'Jazz': [0.20, 0.20, 0.0],
    'Pop': [0.40, 0.80, 0.2],
    'Pop latino': [0.45, 0.75, 1.0],
    'Vallenato': [0.50, 0.50, 1.0],
    'Salsa': [0.60, 0.40, 1.0],
    'Reguetón': [0.70, 0.90, 1.0],
    'Rock': [0.80, 0.50, 0.3],
    'Electrónica': [0.85, 0.85, 0.0],
  };

  static String _key() => modeKey('amp_tuner_v1');

  static Future<AmpTuner> load() async {
    try {
      final sp = await Prefs.get();
      final j = jsonDecode(sp.getString(_key()) ?? '{}') as Map;
      double d(String k, double def) => (j[k] as num?)?.toDouble() ?? def;
      return AmpTuner(
        enabled: j['on'] == true,
        gain: d('g', 0.5),
        era: d('e', 0.5),
        discovery: d('d', 0.3),
        language: d('l', 0.3),
      );
    } catch (err) {
      AppLog.w('amp_tuner', err);
      return const AmpTuner();
    }
  }

  Future<void> save() async {
    final sp = await Prefs.get();
    await sp.setString(
        _key(),
        jsonEncode({
          'on': enabled,
          'g': gain,
          'e': era,
          'd': discovery,
          'l': language,
        }));
  }

  /// Los 3 géneros de [genres] más cercanos a las perillas.
  List<MixDef> nearestGenres(List<MixDef> genres) {
    final scored = <(MixDef, double)>[];
    for (final g in genres) {
      final p = _place[g.title];
      if (p == null) continue;
      final dist = (p[0] - gain).abs() + (p[1] - era).abs() + (p[2] - language).abs();
      scored.add((g, dist));
    }
    scored.sort((a, b) => a.$2.compareTo(b.$2));
    return [for (final s in scored.take(3)) s.$1];
  }

  /// Arma la lista de artistas del mix: parte de tus artistas ([base]) y
  /// mezcla artistas de los géneros cercanos según el descubrimiento.
  List<String> apply(List<String> base, List<MixDef> genres) {
    final keepBase = (30 - 22 * discovery).round().clamp(4, 30);
    final extraN = (4 + 26 * discovery).round();
    final near = nearestGenres(genres);
    final extra = <String>[
      for (final g in near) ...g.artists,
    ]..shuffle();
    final seen = <String>{};
    final mine = [
      for (final a in base.take(keepBase))
        if (seen.add(a.toLowerCase())) a
    ];
    final add = [
      for (final a in extra)
        if (seen.add(a.toLowerCase())) a
    ].take(extraN);
    return [...mine, ...add]..shuffle();
  }
}
