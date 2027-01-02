import 'package:flutter/material.dart';

import '../services/app_style.dart';
import '../services/music_mode.dart';
import 'app_palette.dart';
import 'app_tones.dart';

export 'app_palette.dart';

AppTone get _t {
  final g = MusicModeService.general;
  switch (AppStyleService.style.value) {
    case AppStyle.amplificador:
      return g ? toneAmpPulso : toneAmp;
    case AppStyle.minimal:
      return g ? toneMinPulso : toneMin;
    case AppStyle.clasico:
    // Cristal usa los colores de siempre; el vidrio lo ponen los widgets.
    case AppStyle.cristal:
      return g ? tonePulso : toneRock;
  }
}

/// Paleta de la app sin `BuildContext` (avisos, widget de inicio, tema).
/// En widgets se usa `context.palette`, que se repinta solo.
class AppColors {
  AppColors._();
  static AppPalette get _p => currentPalette();

  static Color get bg => _p.bg;
  static Color get surface => _p.surface;
  static Color get surfaceHigh => _p.surfaceHigh;
  static Color get outline => _p.outline;
  static Color get red => _p.red;
  static Color get redBtn => _p.redBtn;
  static Color get redDeep => _p.redDeep;
  static Color get amber => _p.amber;
  static Color get primary => _p.primary;
  static Color get secondary => _p.secondary;
  static const Color text = AppPalette.textConst;
  static const Color textBody = Color(0xFFD0D0D8);
  static Color get textDim => _p.textDim;
  static Color get textFaint => _p.textFaint;
  static Color get redText => _p.redText;
  static Color get redSoft => _p.redSoft;
  static Color get surfaceWarm => _p.surfaceWarm;
  static Color get borderAccent => _p.borderAccent;
  static const Color borderSubtle = Color(0x1FFFFFFF);
  static const Color scrim = Color(0x66000000);
  static Color get amberTint => _p.amberTint;
  static Color get amberLine => _p.amberLine;
  static Color get navLine => _p.navLine;
  static LinearGradient get accent => _p.accent;
  static LinearGradient get heroGradient => _p.heroGradient;
  static const LinearGradient bottomScrim = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0x00000000), Color(0x8C000000)],
  );
}

/// Única paleta de tarjetas (mixes, géneros, ánimos).
class AppPalettes {
  AppPalettes._();
  static List<Color> get fire => currentPalette().cardFire;
  static List<Color> get graphite => currentPalette().cardGraphite;
  static List<Color> get wine => currentPalette().cardWine;
  static List<Color> get amber => currentPalette().cardAmber;
  static List<Color> get rust => currentPalette().cardRust;
  static List<Color> get steel => currentPalette().cardSteel;
  static List<Color> get burgundy => currentPalette().cardBurgundy;
  static List<Color> get brass => currentPalette().cardBrass;
  static List<List<Color>> get cards => currentPalette().cards;
}

/// Escala tipográfica: Oswald (rock) o Space Grotesk (Pulso) en títulos,
/// Roboto en cuerpo.
class AppType {
  AppType._();
  static const double display = 32;
  static const double headline = 26;
  static const double title = 22;
  static const double titleSm = 18;
  static const double bodyLg = 16;
  static const double body = 15;
  static const double bodySm = 14;
  static const double label = 13;
  static const double caption = 12;
  static const double micro = 11;
  static const double tiny = 10;
  static const double subhead = 20;

  static AppTypeData get _ty => currentPalette().fonts;

  /// Familia de los títulos según el modo.
  static String get head => _ty.head;

  /// Nombre semántico de [oswald] (en Pulso la fuente no es Oswald).
  static TextStyle brand(double size,
          {Color color = AppColors.text, double height = 1.05}) =>
      _ty.brand(size, color: color, height: height);

  /// Título grande de marca.
  static TextStyle oswald(double size,
          {Color color = AppColors.text, double height = 1.05}) =>
      _ty.oswald(size, color: color, height: height);

  static TextStyle get overlineOnAccent => _ty.overlineOnAccent;

  /// Etiqueta en mayúsculas espaciadas (ej. TU MIX).
  static TextStyle get overline => _ty.overline;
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
  static List<BoxShadow> get card => currentPalette().look.cardShadow;
  static List<BoxShadow> get glow => currentPalette().look.glowShadow;
}

/// Forma del estilo sin `BuildContext`; en widgets, `context.look`.
class AppLook {
  AppLook._();
  static AppLookData get _l => currentPalette().look;
  static bool get classic => _l.classic;
  static bool get minimal => _l.minimal;
  static bool get amp => _l.amp;
  static bool get glass => _l.glass;
  static bool get blurBackdrop => _l.blurBackdrop;
  static bool get coverTint => _l.coverTint;
  static bool get glow => _l.glow;
  static bool get sectionBar => _l.sectionBar;
  static bool get sectionGradient => _l.sectionGradient;
  static bool get cardPattern => _l.cardPattern;
  static bool get uppercaseTitles => _l.uppercaseTitles;
  static bool get tolex => _l.tolex;
  static double r(double base) => _l.r(base);
  static List<BoxShadow> get shadow => _l.shadow;
  static Color get backdrop => _l.backdrop;
  static Color get fill => _l.fill;
  static Color get shimmer => _l.shimmer;
  static String title(String s) => _l.title(s);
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
    AppPalette.current = currentPalette;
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

    // Cristal: tarjetas, chips y campos de vidrio en toda la app (no solo
    // en Inicio). Ahumado en el Cristal oscuro.
    final glassUi = AppLook.glass && !AppStyleService.reduceGlass.value;
    final dark = AppStyleService.darkGlass.value;
    final glassFill = dark
        ? const Color(0xB8121216)
        : Colors.white.withValues(alpha: 0.10);
    final glassEdge = Colors.white.withValues(alpha: dark ? 0.22 : 0.18);
    return ThemeData(
      extensions: [currentPalette()],
      cardTheme: glassUi
          ? CardThemeData(
              color: glassFill,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.lg),
                side: BorderSide(color: glassEdge),
              ),
            )
          : null,
      // Onda simple en vez del destello de Material 3 (se repetía mucho).
      splashFactory: InkRipple.splashFactory,
      // Cristal: la onda es luz blanca que se abre como en el agua, sin
      // el gris de fondo al mantener el dedo.
      splashColor: AppLook.glass ? Colors.white.withValues(alpha: 0.22) : null,
      highlightColor: AppLook.glass ? Colors.transparent : null,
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
        fillColor: glassUi ? glassFill : AppColors.surfaceHigh,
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
      // Botones con contorno: borde con 3:1 sobre el fondo (antes 1,4:1 y
      // «Aleatorio» parecía texto suelto, no un botón).
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          side: BorderSide(color: AppColors.textFaint, width: 1.2),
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
        backgroundColor: glassUi ? glassFill : AppColors.surfaceHigh,
        selectedColor: AppColors.amber,
        checkmarkColor: const Color(0xFF14110A),
        side: BorderSide(color: glassUi ? glassEdge : AppColors.outline),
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

AppPalette? _cached;

/// La paleta del estilo y el modo activos (la misma que va en el tema).
AppPalette currentPalette() {
  final p = AppPalette(
    tone: _t,
    minimal: AppStyleService.minimal,
    amp: AppStyleService.amp,
    glass: AppStyleService.cristal,
    general: MusicModeService.general,
  );
  final c = _cached;
  if (c == p) return c!;
  return _cached = p;
}
