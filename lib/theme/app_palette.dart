import 'package:flutter/material.dart';

/// Colores del estilo activo dentro del tema de Flutter.
///
/// `AppColors.x` lee el estilo con getters estáticos: los widgets no se
/// enteran solos de un cambio de estilo y app.dart repinta todo el árbol
/// (`_restyle`). Con `context.palette.x` el widget depende del tema y se
/// repinta solo cuando cambia. El código nuevo usa `context.palette`; lo
/// viejo se pasa por partes. Cuando no quede `AppColors.` con colores del
/// estilo, se puede quitar `_restyle`.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.bg,
    required this.surface,
    required this.surfaceHigh,
    required this.outline,
    required this.primary,
    required this.primaryButton,
    required this.secondary,
    required this.textDim,
    required this.textFaint,
    required this.primaryText,
  });

  /// La paleta del estilo y el modo activos ahora (la arma app_theme.dart).
  static AppPalette Function() current = () => const AppPalette(
        bg: Color(0xFF0E0E10),
        surface: Color(0xFF1A1A1E),
        surfaceHigh: Color(0xFF26262B),
        outline: Color(0x33FFFFFF),
        primary: Color(0xFFE53935),
        primaryButton: Color(0xFFC62828),
        secondary: Color(0xFFFFB300),
        textDim: Color(0xFFB0B0B8),
        textFaint: Color(0xFF8E8E96),
        primaryText: Color(0xFFFF6B5E),
      );

  final Color bg, surface, surfaceHigh, outline;

  /// Acento principal (rojo en rock, violeta en Pulso) y su versión para
  /// botones con texto blanco y para texto sobre fondo oscuro.
  final Color primary, primaryButton, primaryText;

  /// Acento secundario (ámbar en rock, cian en Pulso).
  final Color secondary;
  final Color textDim, textFaint;

  Color get text => const Color(0xFFF4F4F6);

  @override
  AppPalette copyWith({
    Color? bg,
    Color? surface,
    Color? surfaceHigh,
    Color? outline,
    Color? primary,
    Color? primaryButton,
    Color? secondary,
    Color? textDim,
    Color? textFaint,
    Color? primaryText,
  }) =>
      AppPalette(
        bg: bg ?? this.bg,
        surface: surface ?? this.surface,
        surfaceHigh: surfaceHigh ?? this.surfaceHigh,
        outline: outline ?? this.outline,
        primary: primary ?? this.primary,
        primaryButton: primaryButton ?? this.primaryButton,
        secondary: secondary ?? this.secondary,
        textDim: textDim ?? this.textDim,
        textFaint: textFaint ?? this.textFaint,
        primaryText: primaryText ?? this.primaryText,
      );

  @override
  AppPalette lerp(covariant AppPalette? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppPalette(
      bg: l(bg, other.bg),
      surface: l(surface, other.surface),
      surfaceHigh: l(surfaceHigh, other.surfaceHigh),
      outline: l(outline, other.outline),
      primary: l(primary, other.primary),
      primaryButton: l(primaryButton, other.primaryButton),
      secondary: l(secondary, other.secondary),
      textDim: l(textDim, other.textDim),
      textFaint: l(textFaint, other.textFaint),
      primaryText: l(primaryText, other.primaryText),
    );
  }
}

extension AppPaletteContext on BuildContext {
  /// La paleta del tema (se repinta sola al cambiar de estilo o de modo).
  AppPalette get palette =>
      Theme.of(this).extension<AppPalette>() ?? AppPalette.current();
}
