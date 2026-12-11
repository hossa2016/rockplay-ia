import 'package:flutter/material.dart';

/// Colores de un modo. Rock = negro, rojo y ámbar. Pulso (todos los
/// géneros) = negro azulado, violeta y cian.
class AppTone {
  final Color bg, surface, surfaceHigh, outline, red, redBtn, redDeep, amber,
      textDim, textFaint, redText, redSoft, surfaceWarm;
  final List<Color> accent, hero;
  final List<List<Color>> cards;
  final String head;
  /// Peso de los títulos (700 = grueso; Minimal usa uno más fino).
  final double headWeight;
  /// Espaciado de los títulos; null = el de cada estilo de texto.
  final double? headLs;
  /// Fondo del botón elegido en la barra de pestañas.
  final Color? nav;
  /// Etiqueta sobre tarjetas de color (TU MIX).
  final Color onAccent;
  const AppTone({
    required this.bg,
    required this.surface,
    required this.surfaceHigh,
    required this.outline,
    required this.red,
    required this.redBtn,
    required this.redDeep,
    required this.amber,
    required this.textDim,
    required this.textFaint,
    required this.redText,
    required this.redSoft,
    required this.surfaceWarm,
    required this.accent,
    required this.hero,
    required this.cards,
    required this.head,
    this.headWeight = 700,
    this.headLs,
    this.nav,
    this.onAccent = const Color(0xFFFFD27A),
  });
}

const toneRock = AppTone(
  bg: Color(0xFF0A0A0D),
  surface: Color(0xFF14141A),
  surfaceHigh: Color(0xFF1E1E26),
  outline: Color(0xFF2B2B35),
  red: Color(0xFFE5332E),
  redBtn: Color(0xFFC92B26),
  redDeep: Color(0xFF7A1411),
  amber: Color(0xFFFFB02E),
  textDim: Color(0xFFA6A6B2),
  textFaint: Color(0xFF8A8A98),
  redText: Color(0xFFFF5A52),
  redSoft: Color(0xFFF08A7E),
  surfaceWarm: Color(0xFF1A1014),
  accent: [Color(0xFFE5332E), Color(0xFFB3201B)],
  hero: [Color(0xFFB3201B), Color(0xFF5A0F0D), Color(0xFF1A1014)],
  cards: [
    // Inicio más oscuro: el texto claro encima pasa 4,5:1 (antes ~3,9-4,4).
    [Color(0xFFA82B16), Color(0xFF2C0A05)],
    [Color(0xFF4A4A56), Color(0xFF16161C)],
    [Color(0xFF7A1411), Color(0xFF1A1014)],
    [Color(0xFF8A5A2A), Color(0xFF241608)],
    [Color(0xFF8A2A24), Color(0xFF2A0D0B)],
    [Color(0xFF5A5A66), Color(0xFF1C1C22)],
    [Color(0xFF6B2A3A), Color(0xFF220A12)],
    [Color(0xFF7A6A2A), Color(0xFF241E08)],
  ],
  head: 'Oswald',
);

const tonePulso = AppTone(
  bg: Color(0xFF0B0B12),
  surface: Color(0xFF15151F),
  surfaceHigh: Color(0xFF1F1F2C),
  outline: Color(0xFF2E2E40),
  red: Color(0xFF6A4CF0),
  redBtn: Color(0xFF5B3FE0),
  redDeep: Color(0xFF2A1F6B),
  amber: Color(0xFF2EC5D3),
  textDim: Color(0xFFA9A9BC),
  textFaint: Color(0xFF8D8DA3),
  redText: Color(0xFFB8A8FF),
  redSoft: Color(0xFFCFC4FF),
  surfaceWarm: Color(0xFF141429),
  accent: [Color(0xFF6A4CF0), Color(0xFF4B33C4)],
  hero: [Color(0xFF5B3FE0), Color(0xFF2A1F6B), Color(0xFF141429)],
  cards: [
    [Color(0xFF5B3FE0), Color(0xFF15103A)],
    [Color(0xFF17707A), Color(0xFF07262A)],
    [Color(0xFF9B3FB5), Color(0xFF2A0F33)],
    [Color(0xFF3A5BD9), Color(0xFF0E1640)],
    [Color(0xFFC0407A), Color(0xFF330F22)],
    [Color(0xFF4A4A60), Color(0xFF16161E)],
    [Color(0xFF1F7A5E), Color(0xFF0A2A20)],
    [Color(0xFF7A5AE0), Color(0xFF1C1440)],
  ],
  head: 'SpaceGrotesk',
  headLs: -0.3,
  nav: Color(0xFF26214A),
  onAccent: Color(0xFFB5F1F6),
);

// ---- Amplificador: tolex, dorado y la luz naranja de las válvulas.
const toneAmp = AppTone(
  bg: Color(0xFF15120F),
  surface: Color(0xFF1E1A15),
  surfaceHigh: Color(0xFF2A241C),
  outline: Color(0xFF3A3226),
  red: Color(0xFFFF8A3D),
  redBtn: Color(0xFFB8561A),
  redDeep: Color(0xFF6A3410),
  amber: Color(0xFFC9A24A),
  textDim: Color(0xFFB8A780),
  textFaint: Color(0xFF9A8C6C),
  redText: Color(0xFFFF9A5A),
  redSoft: Color(0xFFFFC08A),
  surfaceWarm: Color(0xFF221A12),
  accent: [Color(0xFFD9692A), Color(0xFFA8461A)],
  hero: [Color(0xFF7A4418), Color(0xFF3A2410), Color(0xFF1A140E)],
  cards: [
    [Color(0xFFB8561A), Color(0xFF2E1406)],
    [Color(0xFF5A4E3A), Color(0xFF1C1812)],
    [Color(0xFF7A2A14), Color(0xFF22100A)],
    [Color(0xFF9A7A2A), Color(0xFF2A2008)],
    [Color(0xFF8A4A24), Color(0xFF2A160B)],
    [Color(0xFF6A5E48), Color(0xFF1E1A14)],
    [Color(0xFF6B2A1A), Color(0xFF220E08)],
    [Color(0xFFA88A3A), Color(0xFF2A220C)],
  ],
  head: 'Oswald',
  nav: Color(0xFF3A2A18),
  onAccent: Color(0xFFFFE2A8),
);

const toneAmpPulso = AppTone(
  bg: Color(0xFF15120F),
  surface: Color(0xFF1E1A15),
  surfaceHigh: Color(0xFF2A241C),
  outline: Color(0xFF3A3226),
  red: Color(0xFF8A6CF5),
  redBtn: Color(0xFF5B3FE0),
  redDeep: Color(0xFF2A1F6B),
  amber: Color(0xFFC9A24A),
  textDim: Color(0xFFB8A780),
  textFaint: Color(0xFF9A8C6C),
  redText: Color(0xFFB8A8FF),
  redSoft: Color(0xFFCFC4FF),
  surfaceWarm: Color(0xFF1E1822),
  accent: [Color(0xFF6A4CF0), Color(0xFF4B33C4)],
  hero: [Color(0xFF4B33A4), Color(0xFF2A1F4B), Color(0xFF1A140E)],
  cards: [
    [Color(0xFF5B3FE0), Color(0xFF15103A)],
    [Color(0xFF5A4E3A), Color(0xFF1C1812)],
    [Color(0xFF9B3FB5), Color(0xFF2A0F33)],
    [Color(0xFF9A7A2A), Color(0xFF2A2008)],
    [Color(0xFFC0407A), Color(0xFF330F22)],
    [Color(0xFF6A5E48), Color(0xFF1E1A14)],
    [Color(0xFF17707A), Color(0xFF07262A)],
    [Color(0xFFA88A3A), Color(0xFF2A220C)],
  ],
  head: 'SpaceGrotesk',
  headLs: -0.3,
  nav: Color(0xFF3A2A18),
  onAccent: Color(0xFFFFE2A8),
);

// ---- Minimal: negro, blanco y un solo acento, sin degradados.
const toneMin = AppTone(
  bg: Color(0xFF0B0B0C),
  surface: Color(0xFF131315),
  surfaceHigh: Color(0xFF1C1C1F),
  outline: Color(0xFF26262A),
  red: Color(0xFFE5332E),
  redBtn: Color(0xFFC92B26),
  redDeep: Color(0xFF3A1A19),
  amber: Color(0xFFD9D9DC),
  textDim: Color(0xFF9A9AA0),
  textFaint: Color(0xFF85858C),
  redText: Color(0xFFFF6A62),
  redSoft: Color(0xFFF08A7E),
  surfaceWarm: Color(0xFF131315),
  accent: [Color(0xFFC92B26), Color(0xFFC92B26)],
  hero: [Color(0xFF1C1C1F), Color(0xFF1C1C1F), Color(0xFF1C1C1F)],
  cards: [
    [Color(0xFF2A2A2E), Color(0xFF1C1C1F)],
    [Color(0xFF232326), Color(0xFF18181A)],
    [Color(0xFF3A1A19), Color(0xFF1C1C1F)],
    [Color(0xFF303034), Color(0xFF1C1C1F)],
    [Color(0xFF26262A), Color(0xFF151517)],
    [Color(0xFF34343A), Color(0xFF1C1C1F)],
    [Color(0xFF2E2224), Color(0xFF18181A)],
    [Color(0xFF2C2C30), Color(0xFF1A1A1C)],
  ],
  head: 'Inter',
  headWeight: 500,
  headLs: -0.6,
  nav: Color(0xFF26262A),
  onAccent: Color(0xFFF4F4F6),
);

const toneMinPulso = AppTone(
  bg: Color(0xFF0B0B0C),
  surface: Color(0xFF131315),
  surfaceHigh: Color(0xFF1C1C1F),
  outline: Color(0xFF26262A),
  red: Color(0xFF7A5CF5),
  redBtn: Color(0xFF5B3FE0),
  redDeep: Color(0xFF221C3A),
  amber: Color(0xFFD9D9DC),
  textDim: Color(0xFF9A9AA0),
  textFaint: Color(0xFF85858C),
  redText: Color(0xFFB8A8FF),
  redSoft: Color(0xFFCFC4FF),
  surfaceWarm: Color(0xFF131315),
  accent: [Color(0xFF5B3FE0), Color(0xFF5B3FE0)],
  hero: [Color(0xFF1C1C1F), Color(0xFF1C1C1F), Color(0xFF1C1C1F)],
  cards: [
    [Color(0xFF2A2A2E), Color(0xFF1C1C1F)],
    [Color(0xFF232326), Color(0xFF18181A)],
    [Color(0xFF241E3A), Color(0xFF1C1C1F)],
    [Color(0xFF303034), Color(0xFF1C1C1F)],
    [Color(0xFF26262A), Color(0xFF151517)],
    [Color(0xFF34343A), Color(0xFF1C1C1F)],
    [Color(0xFF22222E), Color(0xFF18181A)],
    [Color(0xFF2C2C30), Color(0xFF1A1A1C)],
  ],
  head: 'Inter',
  headWeight: 500,
  headLs: -0.6,
  nav: Color(0xFF26262A),
  onAccent: Color(0xFFF4F4F6),
);

