import 'package:flutter/material.dart';

import '../services/block_service.dart';
import '../theme/app_theme.dart';
import '../widgets/undo.dart';

/// Lista de canciones que la app saltó (videos que YouTube no deja
/// reproducir). Se abre desde Ajustes y desde el reproductor.
Future<void> showSkippedDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
      builder: (c) => StatefulBuilder(builder: (c, set) {
        final counts = <String, int>{};
        for (final v in BadVideos.names.values.toList().reversed) {
          counts[v] = (counts[v] ?? 0) + 1;
        }
        final saved = [
          for (final e in counts.entries)
            e.value > 1 ? '${e.key}  (${e.value} versiones)' : e.key
        ];
        final unnamed = BadVideos.ids.length - BadVideos.names.length;
        return AlertDialog(
          title: const Text('Versiones reemplazadas'),
          content: SizedBox(
            width: double.maxFinite,
            child: BadVideos.ids.isEmpty && SkipLog.entries.isEmpty
                ? const Text('Todavía no se ha saltado ninguna.')
                : ListView(shrinkWrap: true, children: [
                    Text(
                        '${BadVideos.ids.length} versiones de YouTube no se pueden reproducir en apps. La app ya las cambia por otra versión de la misma canción; no tienes que hacer nada.',
                        style: TextStyle(
                            color: context.palette.textDim, fontSize: AppType.caption)),
                    const SizedBox(height: 10),
                    for (final e in saved)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(e, style: const TextStyle(fontSize: AppType.bodySm)),
                      ),
                    if (unnamed > 0)
                      Text('Y $unnamed más guardadas antes, sin nombre.',
                          style: TextStyle(
                              color: context.palette.textDim, fontSize: AppType.caption)),
                    if (SkipLog.entries.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      const Text('De esta sesión (motivo técnico)',
                          style: TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 6),
                      for (final e in SkipLog.entries)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(e,
                              style: const TextStyle(fontSize: AppType.caption)),
                        ),
                    ],
                  ]),
          ),
          actions: [
            if (BadVideos.ids.isNotEmpty)
              TextButton(
                onPressed: () async {
                  final ok = await confirmAction(c,
                      title: '¿Olvidar todas?',
                      message:
                          'Volverán a salir en tus búsquedas y la app intentará reproducirlas otra vez.',
                      confirmLabel: 'Olvidar');
                  if (!ok) return;
                  await BadVideos.clear();
                  set(() {});
                },
                child: const Text('Olvidar todas'),
              ),
            TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('Cerrar')),
          ],
        );
      }),
  );
}
