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
  m
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
        persist: false,
        content: Text('Descargando «${song.title}»… la ves en Mi música → Listas → Sin internet.')));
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
