import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/swatch.dart';

/// Botón principal con una sola regla en toda la app:
/// - sobre fondo oscuro: relleno del color de marca y texto blanco;
/// - sobre una tarjeta de color ([onColor] = true): relleno blanco y texto
///   oscuro, para que no se pierda contra la tarjeta.
/// Alto mínimo 48 dp y esquinas de píldora.
class AppButton extends StatelessWidget {
  const AppButton.primary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.onColor = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool onColor;

  @override
  Widget build(BuildContext context) {
    // La letra del tema (sin familia propia: la del teléfono).
    final family = Theme.of(context)
        .filledButtonTheme
        .style
        ?.textStyle
        ?.resolve(const {})?.fontFamily;
    final style = FilledButton.styleFrom(
      backgroundColor: onColor ? Colors.white : context.palette.redBtn,
      foregroundColor: onColor ? Swatch.onLightInk : Colors.white,
      minimumSize: const Size(0, 48),
      padding: const EdgeInsets.symmetric(horizontal: 18),
      shape: const StadiumBorder(),
      textStyle: TextStyle(fontWeight: FontWeight.w800, fontFamily: family),
    );
    return icon == null
        ? FilledButton(style: style, onPressed: onPressed, child: Text(label))
        : FilledButton.icon(
            style: style,
            onPressed: onPressed,
            icon: Icon(icon, size: 20),
            label: Text(label));
  }
}
