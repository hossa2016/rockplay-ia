import 'package:flutter/material.dart';

import '../models/song.dart';
import '../services/download_service.dart';

/// Descarga o quita la descarga de [song] y avisa con un mensaje corto.
Future<void> toggleDownload(BuildContext context, Song song) async {
  final dl = DownloadService.instance;
  await dl.load();
  final m = ScaffoldMessenger.of(context);
  if (dl.isSaved(song)) {
    await dl.remove(song);
    m
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
          persist: false, content: Text('Se quitó «${song.title}» de Sin internet.')));
    return;
  }
  final k = DownloadService.keyOf(song);
  // Aviso que muestra el avance (%) mientras descarga.
  m
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
        persist: false,
        duration: const Duration(minutes: 10),
        content: ValueListenableBuilder<Map<String, double>>(
          valueListenable: dl.progress,
          builder: (context, p, _) {
            final v = p[k];
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(v == null || v == 0
                    ? 'Preparando «${song.title}»…'
                    : 'Descargando «${song.title}» · ${(v * 100).round()} %'),
                const SizedBox(height: 8),
                LinearProgressIndicator(value: v == null || v == 0 ? null : v),
              ],
            );
          },
        )));
  try {
    await dl.download(song);
    m
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
          persist: false, content: Text('«${song.title}» ya suena sin internet.')));
  } catch (e) {
    m
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(persist: false, content: Text('$e')));
  }
}
