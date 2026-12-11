import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../services/app_style.dart';
import '../services/music_mode.dart';
import 'app_palette.dart';

export 'app_palette.dart';

/// Colores de un modo. Rock = negro, rojo y ámbar. Pulso (todos los
/// géneros) = negro azulado, violeta y cian.
class _Tone {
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
  const _Tone({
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

const _rock = _Tone(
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

const _pulso = _Tone(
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
const _amp = _Tone(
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

const _ampPulso = _Tone(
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
const _min = _Tone(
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

const _minPulso = _Tone(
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

_Tone get _t {
  final g = MusicModeService.general;
  switch (AppStyleService.style.value) {
    case AppStyle.amplificador:
      return g ? _ampPulso : _amp;
    case AppStyle.minimal:
      return g ? _minPulso : _min;
    case AppStyle.clasico:
    // Cristal usa los colores de siempre; el vidrio lo ponen los widgets.
    case AppStyle.cristal:
      return g ? _pulso : _rock;
  }
}

/// Paleta de la app. Cambia con el modo de música (ver [MusicModeService]).
class AppColors {
  AppColors._();

  static Color get bg => _t.bg;
  static Color get surface => _t.surface;
  static Color get surfaceHigh => _t.surfaceHigh;
  static Color get outline => _t.outline;
  /// Acento principal (rojo en rock, violeta en Pulso).
  static Color get red => _t.red;
  /// Acento para botones con texto blanco (contraste ≥ 4,5:1).
  static Color get redBtn => _t.redBtn;
  static Color get redDeep => _t.redDeep;
  /// Acento secundario (ámbar en rock, cian en Pulso).
  static Color get amber => _t.amber;

  /// Nombres semánticos (el código nuevo usa estos; «red» y «amber» siguen
  /// por compatibilidad, pero en Pulso no son rojo ni ámbar).
  static Color get primary => _t.red;
  static Color get secondary => _t.amber;
  static const Color text = Color(0xFFF4F4F6);
  /// Texto de cuerpo un poco más suave que [text].
  static const Color textBody = Color(0xFFD0D0D8);
  static Color get textDim => _t.textDim;
  /// Texto terciario. Sigue pasando AA (≈4,6:1 sobre [bg]).
  static Color get textFaint => _t.textFaint;
  /// Acento para texto e iconos sobre superficies oscuras (AA).
  static Color get redText => _t.redText;
  static Color get redSoft => _t.redSoft;
  static Color get surfaceWarm => _t.surfaceWarm;
  static Color get borderAccent => _t.amber.withValues(alpha: 0.20);
  static const Color borderSubtle = Color(0x1FFFFFFF);
  static const Color scrim = Color(0x66000000);
  static Color get amberTint => _t.amber.withValues(alpha: 0.10);
  static Color get amberLine => _t.amber.withValues(alpha: 0.35);
  /// Línea de acento sobre la barra de navegación.
  static Color get navLine => _t.red.withValues(alpha: 0.40);

  static LinearGradient get accent => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: _t.accent,
      );

  static LinearGradient get heroGradient => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: _t.hero,
        stops: const [0, 0.55, 1],
      );

  /// Velo inferior para que el texto se lea sobre degradados de color.
  static const LinearGradient bottomScrim = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    // 55 % abajo (antes 25 %): subtítulos legibles sobre collages claros.
    colors: [Color(0x00000000), Color(0x8C000000)],
  );
}

/// Única paleta de tarjetas (mixes, géneros, ánimos).
class AppPalettes {
  AppPalettes._();
  static List<Color> get fire => _t.cards[0];
  static List<Color> get graphite => _t.cards[1];
  static List<Color> get wine => _t.cards[2];
  static List<Color> get amber => _t.cards[3];
  static List<Color> get rust => _t.cards[4];
  static List<Color> get steel => _t.cards[5];
  static List<Color> get burgundy => _t.cards[6];
  static List<Color> get brass => _t.cards[7];

  static List<List<Color>> get cards => _t.cards;
}

/// Escala tipográfica: Oswald (rock) o Space Grotesk (Pulso) en títulos,
/// Roboto en cuerpo.
class AppType {
  AppType._();
  static const double display = 32;
  static const double headline = 26;
  static const double title = 22;
  static const double titleSm = 18;
  static const double body = 15;
  static const double bodySm = 14;
  static const double label = 13;
  static const double caption = 12;
  static const double micro = 11;

  /// Familia de los títulos según el modo.
  static String get head => _t.head;

  /// Nombre semántico de [oswald] (en Pulso la fuente no es Oswald).
  static TextStyle brand(double size,
          {Color color = AppColors.text, double height = 1.05}) =>
      oswald(size, color: color, height: height);

  /// Título grande de marca.
  static TextStyle oswald(double size,
          {Color color = AppColors.text, double height = 1.05}) =>
      TextStyle(
        fontFamily: head,
        fontSize: size,
        height: height,
        color: color,
        fontWeight: _t.headWeight >= 650 ? FontWeight.w700 : FontWeight.w500,
        fontVariations: [FontVariation('wght', _t.headWeight)],
        letterSpacing: _t.headLs ?? 0.5,
      );

  /// Etiqueta sobre tarjetas de color (rojo o violeta): ámbar claro en
  /// rock y cian claro en Pulso, para pasar 4,5:1 en todo el degradado.
  static TextStyle get overlineOnAccent => overline.copyWith(color: _t.onAccent);

  /// Etiqueta en mayúsculas espaciadas (ej. TU MIX).
  static TextStyle get overline => TextStyle(
        fontSize: caption,
        letterSpacing: 1.6,
        fontWeight: FontWeight.w800,
        color: AppColors.amber,
      );
}

class AppSpace {
  AppSpace._();
  static const double xs = 4, sm = 8, md = 12, lg = 16, xl = 20, xxl = 24, xxxl = 32;
}

class AppRadius {
  AppRadius._();
  /// Carátula en lista = sm, tarjetas = lg, hero y banners = xl.
  static const double xs = 4, sm = 8, md = 12, lg = 16, xl = 24, pill = 999;
}

class AppShadow {
  AppShadow._();
  /// Sombra de tarjeta según el estilo (Minimal: ninguna).
  static List<BoxShadow> get card => AppStyleService.minimal
      ? const <BoxShadow>[]
      : const [
          BoxShadow(
              color: Color(0x73000000), blurRadius: 18, offset: Offset(0, 6)),
        ];
  /// Brillo de color: solo en Clásico.
  static List<BoxShadow> get glow => AppLook.glow
      ? [
          BoxShadow(
              color: AppColors.red.withValues(alpha: 0.45),
              blurRadius: 28,
              offset: const Offset(0, 10)),
        ]
      : const <BoxShadow>[];
}

/// Lo que cambia entre estilos además de los colores. Cada pantalla pregunta
/// aquí en vez de preguntar por el estilo.
class AppLook {
  AppLook._();
  static bool get _min => AppStyleService.minimal;
  static bool get _amp => AppStyleService.amp;
  /// Clásico puro: Cristal ya no hereda su brillo rojo ni el patrón de púas.
  static bool get classic => !_min && !_amp && !AppStyleService.cristal;
  /// Estilo Minimal / Amplificador (las pantallas preguntan aquí, no al
  /// servicio, para que todo lo del estilo viva en un solo lugar).
  static bool get minimal => _min;
  static bool get amp => _amp;
  /// Estilo Cristal: fondo de color en movimiento y paneles de vidrio.
  static bool get glass => AppStyleService.cristal;

  /// Fondo difuminado con la carátula (reproductor).
  static bool get blurBackdrop => !_min;
  /// Color de la carátula en fondos y en el mini reproductor.
  static bool get coverTint => !_min;
  /// Brillos y sombras de color.
  static bool get glow => classic;
  /// Barra de color junto a los títulos de sección.
  static bool get sectionBar => !_min;
  /// Barra en degradado (si no, color liso).
  static bool get sectionGradient => classic;
  /// Patrón de púas e ícono de marca de agua en las tarjetas.
  static bool get cardPattern => classic;
  /// Títulos en mayúsculas (solo rock y no Minimal).
  static bool get uppercaseTitles => !MusicModeService.general && !_min;
  /// Textura de tolex (Amplificador).
  static bool get tolex => _amp;

  /// Esquinas: Minimal más rectas; Amplificador «de gabinete».
  static double r(double base) {
    if (_min) return math.max(4, base * 0.5);
    if (_amp) return math.max(4, base * 0.42);
    return base;
  }

  /// Sombra de tarjeta (Minimal sin sombra).
  static List<BoxShadow> get shadow => _min
      ? const <BoxShadow>[]
      : const [
          BoxShadow(
              color: Color.fromRGBO(0, 0, 0, 0.35),
              blurRadius: 16,
              offset: Offset(0, 6)),
        ];

  /// Color de respaldo del fondo del reproductor (sin carátula).
  static Color get backdrop {
    if (_min) return AppColors.bg;
    return Color.lerp(AppColors.redDeep, AppColors.bg, 0.25)!;
  }

  /// Fondo de relleno (logos, esqueletos, carátulas vacías) en el tono del
  /// estilo, no azulado.
  static Color get fill => AppColors.surfaceHigh;
  static Color get shimmer =>
      Color.lerp(AppColors.surfaceHigh, AppColors.text, 0.08)!;

  /// Escribe un título con la regla de mayúsculas del estilo.
  static String title(String s) => uppercaseTitles ? s.toUpperCase() : s;
}

class AppMotion {
  AppMotion._();
  static const Duration fast = Duration(milliseconds: 180);
  static const Duration base = Duration(milliseconds: 260);
  static const Duration slow = Duration(milliseconds: 500);

  /// true si el sistema pidió reducir animaciones.
  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  static Duration of(BuildContext context, Duration d) =>
      reduced(context) ? Duration.zero : d;
}

class AppTheme {
  AppTheme._();

  static ThemeData dark() {
    AppPalette.current = _palette;
    final scheme = ColorScheme.dark(
      primary: AppColors.red,
      onPrimary: Colors.white,
      secondary: AppColors.amber,
      onSecondary: Colors.black,
      surface: AppColors.surface,
      onSurface: AppColors.text,
      error: Color(0xFFFF6B5E),
      outline: AppColors.outline,
    );

    final base = ThemeData(brightness: Brightness.dark, useMaterial3: true)
        .textTheme
        .apply(bodyColor: AppColors.text, displayColor: AppColors.text);

    TextStyle? osw(TextStyle? t, double ls) => t?.copyWith(
          fontFamily: AppType.head,
          fontWeight:
              _t.headWeight >= 650 ? FontWeight.w700 : FontWeight.w500,
          fontVariations: [FontVariation('wght', _t.headWeight)],
          // Space Grotesk e Inter ya son anchas: sin espaciado extra.
          letterSpacing: _t.headLs == null ? ls : _t.headLs! + 0.1,
        );

    final textTheme = base.copyWith(
      displaySmall: osw(base.displaySmall, 0.5),
      headlineMedium: osw(base.headlineMedium, 0.5),
      headlineSmall: osw(base.headlineSmall, 0.3),
      titleLarge: osw(base.titleLarge, 1.2),
      titleMedium: base.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      labelLarge: base.labelLarge?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: 0.2,
      ),
    );

    return ThemeData(
      extensions: [_palette()],
      // Onda simple en vez del destello de Material 3 (se repetía mucho).
      splashFactory: InkRipple.splashFactory,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.bg,
      canvasColor: AppColors.bg,
      textTheme: textTheme,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: ZoomPageTransitionsBuilder(),
        },
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor:
            AppLook.glass ? Colors.transparent : AppColors.surface,
        indicatorColor: AppLook.glass
            ? Colors.white.withValues(alpha: 0.16)
            : _t.nav ?? AppColors.amber.withValues(alpha: 0.20),
        indicatorShape: const StadiumBorder(),
        height: 68,
        elevation: 0,
        // El ícono elegido en blanco y los demás en gris: sin esto Flutter
        // pinta el elegido en negro y casi no se ve.
        iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
              size: 24,
              color: s.contains(WidgetState.selected)
                  ? AppColors.text
                  : AppColors.textDim,
            )),
        labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
              fontSize: 12,
              fontWeight: s.contains(WidgetState.selected)
                  ? FontWeight.w700
                  : FontWeight.w500,
              color: s.contains(WidgetState.selected)
                  ? AppColors.text
                  : AppColors.textDim,
            )),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surfaceHigh,
        hintStyle: TextStyle(color: AppColors.textFaint),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          borderSide: BorderSide(color: AppColors.red, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.redBtn,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 50),
          padding: const EdgeInsets.symmetric(horizontal: 24),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        ),
      ),
      // Hojas inferiores con las esquinas del estilo.
      // Rayas divisorias casi invisibles (antes salían blancas).
      dividerTheme: DividerThemeData(color: AppColors.outline, thickness: 1, space: 1),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
              top: Radius.circular(AppLook.r(AppRadius.xl))),
        ),
      ),
      // Botones de texto en el rojo claro (≥4,5:1 sobre las superficies).
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: AppColors.redText),
      ),
      // Chip elegido: ámbar con texto oscuro (11:1). Blanco sobre ámbar
      // daba 1,8:1 y no se leía.
      tabBarTheme: TabBarThemeData(
        labelStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
        unselectedLabelStyle:
            const TextStyle(fontWeight: FontWeight.w500, fontSize: 14),
        labelColor: AppColors.text,
        unselectedLabelColor: AppColors.textDim,
        indicatorColor: AppColors.red,
      ),
            chipTheme: ChipThemeData(
        backgroundColor: AppColors.surfaceHigh,
        selectedColor: AppColors.amber,
        checkmarkColor: const Color(0xFF14110A),
        side: BorderSide(color: AppColors.outline),
        shape: const StadiumBorder(),
        labelStyle: TextStyle(
          color: WidgetStateColor.resolveWith((st) =>
              st.contains(WidgetState.selected)
                  ? const Color(0xFF14110A)
                  : AppColors.text),
          fontWeight: FontWeight.w700,
          fontSize: 13,
        ),
      ),
      sliderTheme: const SliderThemeData(
        trackHeight: 4,
        activeTrackColor: Colors.white,
        inactiveTrackColor: Color.fromRGBO(255, 255, 255, 0.18),
        thumbColor: Colors.white,
        overlayColor: Color.fromRGBO(255, 255, 255, 0.12),
        thumbShape: RoundSliderThumbShape(enabledThumbRadius: 6),
        overlayShape: RoundSliderOverlayShape(overlayRadius: 16),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: AppColors.red,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.surfaceHigh,
        contentTextStyle: const TextStyle(color: AppColors.text),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
      ),
      dividerColor: AppColors.outline,
    );
  }
}

/// Pantallas de lectura (letras, asistente): la letra del sistema puede
/// crecer hasta 2× (el resto de la app se limita a 1,6×).
class ReadingScale extends StatelessWidget {
  final Widget child;
  const ReadingScale({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final system = MediaQueryData.fromView(View.of(context)).textScaler;
    return MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: system.clamp(maxScaleFactor: 2.0)),
      child: child,
    );
  }
}

/// Limita la letra grande del sistema en piezas densas (pestañas, chips,
/// tarjetas pequeñas, mini player) para que no se corten. El texto normal
/// sigue creciendo hasta 1,6×.
class Dense extends StatelessWidget {
  final Widget child;
  final double max;
  const Dense({super.key, required this.child, this.max = 1.2});

  @override
  Widget build(BuildContext context) =>
      MediaQuery.withClampedTextScaling(maxScaleFactor: max, child: child);
}

/// Alto de una fila horizontal (tarjetas con texto debajo) que crece con
/// la letra grande del sistema, para que el texto no se corte.
double rowHeight(BuildContext context, double base, {double text = 44}) {
  final k = MediaQuery.textScalerOf(context).scale(100) / 100;
  return base + (k - 1).clamp(0.0, 0.5) * text;
}

/// La paleta del estilo activo para el tema (ver [AppPalette]).
AppPalette _palette() => AppPalette(
      bg: AppColors.bg,
      surface: AppColors.surface,
      surfaceHigh: AppColors.surfaceHigh,
      outline: AppColors.outline,
      primary: AppColors.primary,
      primaryButton: AppColors.redBtn,
      secondary: AppColors.secondary,
      textDim: AppColors.textDim,
      textFaint: AppColors.textFaint,
      primaryText: AppColors.redText,
    );
