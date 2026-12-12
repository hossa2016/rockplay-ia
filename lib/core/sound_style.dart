import 'dart:ui' show Color;

/// Cómo se ve el reproductor según el sonido de lo que suena. Sale del
/// preajuste del ecualizador que la app eligió para la canción (que a su vez
/// sale del artista y del género), así no hace falta otra consulta.
class SoundStyle {
  /// Nombre corto que se muestra («Metal», «Acústico»…). Vacío = normal.
  final String label;

  /// Cuánto se oscurece el fondo teñido (0 = igual que siempre).
  final double darken;

  /// Ajuste de la saturación del color de acento (1 = igual).
  final double saturation;

  /// Abrir la letra al empezar la canción (géneros de voz).
  final bool lyricsFirst;

  const SoundStyle(
      {this.label = '',
      this.darken = 0,
      this.saturation = 1,
      this.lyricsFirst = false});

  static const SoundStyle normal = SoundStyle();

  /// Estilo para el preajuste [preset] del ecualizador.
  static SoundStyle of(String preset) => switch (preset) {
        // Pesado: fondo más oscuro y acento más intenso.
        'Metal' => const SoundStyle(label: 'Metal', darken: 0.45, saturation: 1.25),
        'Punk' => const SoundStyle(label: 'Punk', darken: 0.3, saturation: 1.3),
        'Grunge' => const SoundStyle(label: 'Grunge', darken: 0.35, saturation: 0.8),
        'Urbano' => const SoundStyle(label: 'Urbano', darken: 0.25, saturation: 1.15),
        // Suave y de voz: fondo más claro y la letra a la vista.
        'Acústico' => const SoundStyle(label: 'Acústico', darken: -0.1, saturation: 0.75, lyricsFirst: true),
        'Voces' => const SoundStyle(label: 'Voces', darken: -0.1, saturation: 0.85, lyricsFirst: true),
        _ => normal,
      };

  /// [c] con este estilo aplicado (oscurecido o aclarado hacia [bg]).
  Color tint(Color c, Color bg) {
    var out = c;
    if (darken > 0) out = Color.lerp(out, const Color(0xFF000000), darken)!;
    if (darken < 0) out = Color.lerp(out, bg, -darken)!;
    return out;
  }
}
