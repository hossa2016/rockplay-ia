import 'package:flutter/material.dart';

import '../services/music_mode.dart';
import '../theme/app_theme.dart';

/// Título grande de pantalla.
class PageHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;

  const PageHeader(
      {super.key, required this.title, this.subtitle, this.trailing});

  @override
  Widget build(BuildContext context) {
    final head = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.look.title(title),
            style: Theme.of(context).textTheme.displaySmall),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(
            subtitle!,
            style: TextStyle(
                color: context.palette.textDim, fontSize: AppType.bodySm),
          ),
        ],
      ],
    );
    // Con letra grande, los botones bajan a su propia fila: así el título
    // no se parte letra por letra.
    final big = MediaQuery.textScalerOf(context).scale(10) > 12;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
      child: big && trailing != null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                head,
                const SizedBox(height: 6),
                Align(alignment: Alignment.centerLeft, child: trailing!),
              ],
            )
          : Row(
              children: [
                Expanded(child: head),
                if (trailing != null) trailing!,
              ],
            ),
    );
  }
}

/// Título de sección con acción opcional.
class SectionTitle extends StatelessWidget {
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;
  final EdgeInsetsGeometry padding;

  /// Único estilo de encabezado de sección de la app: barra roja-ámbar +
  /// título en Oswald mayúsculas. La acción va en gris (no ámbar).
  const SectionTitle(this.text,
      {super.key,
      this.actionLabel,
      this.onAction,
      this.padding = const EdgeInsets.fromLTRB(16, 24, 12, 12)});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        children: [
          // Barra junto al título: degradado en Clásico, lisa en
          // Amplificador y ninguna en Minimal.
          if (MusicModeService.rock && context.look.sectionBar) Container(
            width: 4,
            height: 22,
            margin: const EdgeInsets.only(right: 10),
            decoration: BoxDecoration(
              color: context.look.sectionGradient ? null : context.palette.amber,
              gradient: context.look.sectionGradient
                  ? LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [context.palette.red, context.palette.amber],
                    )
                  : null,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(context.look.title(text),
                  maxLines: 1, style: Theme.of(context).textTheme.titleLarge),
            ),
          ),
          if (actionLabel != null && onAction != null)
            TextButton(
              onPressed: onAction,
              child: Text(
                actionLabel!,
                style: TextStyle(
                    color: context.palette.textDim, fontWeight: FontWeight.w700),
              ),
            ),
        ],
      ),
    );
  }
}

/// Campo de búsqueda en píldora, con botón de borrar.
class AppSearchField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final VoidCallback onSubmit;
  /// Si se da, con el campo vacío aparece el micrófono «¿Qué suena?».
  final VoidCallback? onMic;

  const AppSearchField({
    super.key,
    required this.controller,
    required this.hint,
    required this.onSubmit,
    this.icon = Icons.search_rounded,
    this.onMic,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: controller,
        builder: (context, value, _) {
          return TextField(
            controller: controller,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => onSubmit(),
            cursorColor: context.palette.red,
            style: const TextStyle(fontSize: AppType.bodyLg),
            decoration: InputDecoration(
              hintText: hint,
              prefixIcon: Icon(icon, color: context.palette.textDim),
              suffixIcon: value.text.isEmpty
                  ? (onMic == null
                      ? null
                      : IconButton(
                          tooltip: '¿Qué suena? Reconocer canción',
                          icon: Icon(Icons.hearing_rounded,
                              color: context.palette.amber),
                          onPressed: onMic,
                        ))
                  : IconButton(
                      tooltip: 'Borrar búsqueda',
                      icon: Icon(Icons.close_rounded,
                          color: context.palette.textDim),
                      onPressed: controller.clear,
                    ),
            ),
          );
        },
      ),
    );
  }
}

/// Título de AppBar con la regla del modo: mayúsculas en rock, normal en Pulso.
class AppTitle extends StatelessWidget {
  const AppTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(context.look.title(text));
}
