import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_tones.dart';

export 'app_tones.dart' show AppTone;

/// Todo lo que cambia con el estilo y el modo, dentro del tema de Flutter.
///
/// Los widgets lo leen con `context.palette`, `context.look` y
/// `context.type`: así dependen del tema y se repintan solos cuando cambia
/// el estilo, sin repintar la app entera. `AppColors`, `AppLook`, `AppType`
/// y `AppShadow` quedan para el código sin `BuildContext` (avisos, widget
/// de inicio) y leen esta misma paleta.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.tone,
    this.minimal = false,
    this.amp = false,
    this.glass = false,
    this.general = false,
  });

  /// La paleta del estilo y el modo activos ahora (la arma app_theme.dart).
  static AppPalette Function() current = () => const AppPalette(tone: toneRock);

  final AppTone tone;

  /// Estilo Minimal, Amplificador o Cristal; [general] = modo Pulso.
  final bool minimal, amp, glass, general;

  // ------------------------------------------------------------- Colores

  Color get bg => tone.bg;
  Color get surface => tone.surface;
  Color get surfaceHigh => tone.surfaceHigh;
  Color get outline => tone.outline;

  /// Acento principal (rojo en rock, violeta en Pulso).
  Color get red => tone.red;
  Color get primary => tone.red;

  /// Acento para botones con texto blanco (contraste ≥ 4,5:1).
  Color get redBtn => tone.redBtn;
  Color get primaryButton => tone.redBtn;
  Color get redDeep => tone.redDeep;

  /// Acento secundario (ámbar en rock, cian en Pulso).
  Color get amber => tone.amber;
  Color get secondary => tone.amber;

  Color get text => textConst;
  static const Color textConst = Color(0xFFF4F4F6);
  Color get textBody => const Color(0xFFD0D0D8);
  Color get textDim => tone.textDim;
  Color get textFaint => tone.textFaint;

  /// Acento para texto e iconos sobre superficies oscuras (AA).
  Color get redText => tone.redText;
  Color get primaryText => tone.redText;
  Color get redSoft => tone.redSoft;
  Color get surfaceWarm => tone.surfaceWarm;
  Color get onAccent => tone.onAccent;
  Color? get nav => tone.nav;
  Color get borderAccent => tone.amber.withValues(alpha: 0.20);
  Color get borderSubtle => const Color(0x1FFFFFFF);
  Color get scrim => const Color(0x66000000);
  Color get amberTint => tone.amber.withValues(alpha: 0.10);
  Color get amberLine => tone.amber.withValues(alpha: 0.35);

  /// Línea de acento sobre la barra de navegación.
  Color get navLine => tone.red.withValues(alpha: 0.40);

  LinearGradient get accent => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: tone.accent,
      );

  LinearGradient get heroGradient => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: tone.hero,
        stops: const [0, 0.55, 1],
      );

  /// Velo inferior para que el texto se lea sobre degradados de color.
  LinearGradient get bottomScrim => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0x00000000), Color(0x8C000000)],
      );

  // ---------------------------------------------------------- Tarjetas

  List<List<Color>> get cards => tone.cards;
  List<Color> get cardFire => tone.cards[0];
  List<Color> get cardGraphite => tone.cards[1];
  List<Color> get cardWine => tone.cards[2];
  List<Color> get cardAmber => tone.cards[3];
  List<Color> get cardRust => tone.cards[4];
  List<Color> get cardSteel => tone.cards[5];
  List<Color> get cardBurgundy => tone.cards[6];
  List<Color> get cardBrass => tone.cards[7];

  /// Forma de las pantallas (brillos, esquinas, mayúsculas).
  AppLookData get look => AppLookData(this);

  /// Fuentes de títulos del estilo. No se llama `type`: ese nombre ya lo
  /// usa ThemeExtension como llave para encontrar la paleta en el tema, y
  /// pisarlo hacía que `extension<AppPalette>()` nunca la encontrara.
  AppTypeData get fonts => AppTypeData(this);

  @override
  AppPalette copyWith({
    AppTone? tone,
    bool? minimal,
    bool? amp,
    bool? glass,
    bool? general,
  }) =>
      AppPalette(
        tone: tone ?? this.tone,
        minimal: minimal ?? this.minimal,
        amp: amp ?? this.amp,
        glass: glass ?? this.glass,
        general: general ?? this.general,
      );

  /// Cambia de golpe a mitad de la animación del tema (los estilos no se
  /// mezclan bien: fuentes, esquinas y degradados).
  @override
  AppPalette lerp(covariant AppPalette? other, double t) =>
      other == null || t < 0.5 ? this : other;

  @override
  bool operator ==(Object other) =>
      other is AppPalette &&
      identical(other.tone, tone) &&
      other.minimal == minimal &&
      other.amp == amp &&
      other.glass == glass &&
      other.general == general;

  @override
  int get hashCode => Object.hash(tone, minimal, amp, glass, general);
}

/// Lo que cambia entre estilos además de los colores. Cada pantalla pregunta
/// aquí en vez de preguntar por el estilo.
class AppLookData {
  const AppLookData(this.p);
  final AppPalette p;

  /// Clásico puro: Cristal no hereda su brillo rojo ni el patrón de púas.
  bool get classic => !p.minimal && !p.amp && !p.glass;
  bool get minimal => p.minimal;
  bool get amp => p.amp;

  /// Estilo Cristal: fondo de color en movimiento y paneles de vidrio.
  bool get glass => p.glass;

  /// Fondo difuminado con la carátula (reproductor).
  bool get blurBackdrop => !p.minimal;

  /// Color de la carátula en fondos y en el mini reproductor.
  bool get coverTint => !p.minimal;

  /// Brillos y sombras de color.
  bool get glow => classic;

  /// Barra de color junto a los títulos de sección.
  bool get sectionBar => !p.minimal;

  /// Barra en degradado (si no, color liso).
  bool get sectionGradient => classic;

  /// Patrón de púas e ícono de marca de agua en las tarjetas.
  bool get cardPattern => classic;

  /// Títulos en mayúsculas (solo rock y no Minimal).
  bool get uppercaseTitles => !p.general && !p.minimal;

  /// Textura de tolex (Amplificador).
  bool get tolex => p.amp;

  /// Esquinas: Minimal más rectas; Amplificador «de gabinete».
  double r(double base) {
    if (p.minimal) return math.max(4, base * 0.5);
    if (p.amp) return math.max(4, base * 0.42);
    return base;
  }

  /// Sombra de tarjeta (Minimal sin sombra).
  List<BoxShadow> get shadow => p.minimal
      ? const <BoxShadow>[]
      : const [
          BoxShadow(
              color: Color.fromRGBO(0, 0, 0, 0.35),
              blurRadius: 16,
              offset: Offset(0, 6)),
        ];

  /// Sombra de tarjeta más marcada (Minimal: ninguna).
  List<BoxShadow> get cardShadow => p.minimal
      ? const <BoxShadow>[]
      : const [
          BoxShadow(
              color: Color(0x73000000), blurRadius: 18, offset: Offset(0, 6)),
        ];

  /// Brillo de color: solo en Clásico.
  List<BoxShadow> get glowShadow => glow
      ? [
          BoxShadow(
              color: p.red.withValues(alpha: 0.45),
              blurRadius: 28,
              offset: const Offset(0, 10)),
        ]
      : const <BoxShadow>[];

  /// Color de respaldo del fondo del reproductor (sin carátula).
  Color get backdrop =>
      p.minimal ? p.bg : Color.lerp(p.redDeep, p.bg, 0.25)!;

  /// Fondo de relleno (logos, esqueletos, carátulas vacías).
  Color get fill => p.surfaceHigh;
  Color get shimmer => Color.lerp(p.surfaceHigh, p.text, 0.08)!;

  /// Escribe un título con la regla de mayúsculas del estilo.
  String title(String s) => uppercaseTitles ? s.toUpperCase() : s;
}

/// Títulos de marca: Oswald (rock), Space Grotesk (Pulso) o Inter.
class AppTypeData {
  const AppTypeData(this.p);
  final AppPalette p;

  String get head => p.tone.head;

  TextStyle brand(double size,
          {Color color = AppPalette.textConst, double height = 1.05}) =>
      oswald(size, color: color, height: height);

  TextStyle oswald(double size,
          {Color color = AppPalette.textConst, double height = 1.05}) =>
      TextStyle(
        fontFamily: head,
        fontSize: size,
        height: height,
        color: color,
        fontWeight:
            p.tone.headWeight >= 650 ? FontWeight.w700 : FontWeight.w500,
        fontVariations: [FontVariation('wght', p.tone.headWeight)],
        letterSpacing: p.tone.headLs ?? 0.5,
      );

  /// Etiqueta en mayúsculas espaciadas (ej. TU MIX).
  TextStyle get overline => TextStyle(
        fontSize: 12,
        letterSpacing: 1.6,
        fontWeight: FontWeight.w800,
        color: p.amber,
      );

  /// Etiqueta sobre tarjetas de color.
  TextStyle get overlineOnAccent => overline.copyWith(color: p.onAccent);
}

extension AppPaletteContext on BuildContext {
  /// La paleta del tema (se repinta sola al cambiar de estilo o de modo).
  AppPalette get palette =>
      Theme.of(this).extension<AppPalette>() ?? AppPalette.current();

  /// Forma del estilo (brillos, esquinas, mayúsculas).
  AppLookData get look => palette.look;

  /// Fuentes de títulos del estilo.
  AppTypeData get type => palette.fonts;
}
