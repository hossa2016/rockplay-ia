import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/app_theme.dart';
import '../../widgets/undo.dart';
import 'skipped_viewmodel.dart';

/// Lista de canciones que la app saltó (videos que YouTube no deja
/// reproducir). Se abre desde Ajustes y desde el reproductor.
Future<void> showSkippedDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (_) => const _SkippedDialog(),
  );
}

class _SkippedDialog extends ConsumerWidget {
  const _SkippedDialog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(skippedViewModelProvider);
    final small = TextStyle(color: context.palette.textDim, fontSize: AppType.caption);
    return AlertDialog(
      title: const Text('Versiones reemplazadas'),
      content: SizedBox(
        width: double.maxFinite,
        child: s.empty
            ? const Text('Todavía no se ha saltado ninguna.')
            : ListView(shrinkWrap: true, children: [
                Text(
                    '${s.total} versiones de YouTube no se pueden reproducir en apps. La app ya las cambia por otra versión de la misma canción; no tienes que hacer nada.',
                    style: small),
                const SizedBox(height: 10),
                for (final e in s.saved)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(e, style: const TextStyle(fontSize: AppType.bodySm)),
                  ),
                if (s.unnamed > 0)
                  Text('Y ${s.unnamed} más guardadas antes, sin nombre.', style: small),
                if (s.session.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Text('De esta sesión (motivo técnico)',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  for (final e in s.session)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(e, style: const TextStyle(fontSize: AppType.caption)),
                    ),
                ],
              ]),
      ),
      actions: [
        if (s.total > 0)
          TextButton(
            onPressed: () async {
              final ok = await confirmAction(context,
                  title: '¿Olvidar todas?',
                  message:
                      'Volverán a salir en tus búsquedas y la app intentará reproducirlas otra vez.',
                  confirmLabel: 'Olvidar');
              if (!ok) return;
              await ref.read(skippedViewModelProvider.notifier).clear();
            },
            child: const Text('Olvidar todas'),
          ),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cerrar')),
      ],
    );
  }
}
