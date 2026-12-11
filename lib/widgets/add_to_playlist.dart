import 'package:flutter/material.dart';

import '../models/song.dart';
import '../services/playlist_service.dart';
import '../theme/app_theme.dart';
import '../services/playback_ui.dart';
import '../core/format.dart';

/// Pide el nombre de una lista nueva. Devuelve null si se cancela.
Future<String?> askPlaylistName(BuildContext context) {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: context.palette.surface,
      title: const Text('Nueva lista'),
      content: TextField(
        controller: c,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(hintText: 'Nombre de la lista'),
        onSubmitted: (v) => Navigator.of(ctx).pop(v),
      ),
      actions: [
        TextButton(
          style: TextButton.styleFrom(foregroundColor: context.palette.textDim),
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Cancelar'),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(c.text),
          child: const Text('Crear'),
        ),
      ],
    ),
  );
}

/// Hoja inferior para guardar [song] en una lista (o crear una nueva).
Future<void> showAddToPlaylist(BuildContext context, Song song) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  // Tus MP3 no tienen video: se guardan por su archivo («local:…»).
  if (song.videoId.isEmpty && !song.query.startsWith('local:')) {
    messenger?.showSnackBar(const SnackBar(
        content: Text('Espera a que cargue la canción para guardarla.')));
    return;
  }
  final lists = await PlaylistService.instance.all();
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: context.palette.surface,
    builder: (sheetCtx) {
      return StatefulBuilder(builder: (ctx, _) {
        Future<void> addTo(Playlist p) async {
          final ok = await PlaylistService.instance.addSong(p.id, song);
          PlaybackUi.instance.bumpLibrary();
          if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
          messenger
            ?..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(
              content: Text(
                  ok ? 'Añadida a «${p.name}»' : 'Ya estaba en «${p.name}»'),
            ));
        }

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: context.palette.outline,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text('Añadir a una lista',
                        style: Theme.of(ctx).textTheme.titleLarge),
                  ),
                ),
                ListTile(
                  leading: Icon(Icons.add_rounded, color: context.palette.amber),
                  title: const Text('Nueva lista'),
                  onTap: () async {
                    final name = await askPlaylistName(ctx);
                    if (name == null) return;
                    final p = await PlaylistService.instance.create(name);
                    await addTo(p);
                  },
                ),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final p in lists)
                        ListTile(
                          leading: const Icon(Icons.queue_music_rounded),
                          title: Text(p.name),
                          subtitle:
                              Text('${thousands(p.songs.length)} canciones'),
                          onTap: () => addTo(p),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      });
    },
  );
}

/// Dónde guardar MP3 recién cargados.
class ImportTarget {
  /// null = solo en «Mis MP3».
  final Playlist? list;
  const ImportTarget(this.list);
}

/// Al cargar [count] MP3: «Solo en Mis MP3», una lista nueva (con el nombre
/// que escribas) o una de tus listas. Siempre quedan también en «Mis MP3».
/// Devuelve null si se cancela (no se carga nada).
///
/// [existing]: canciones que ya están en «Mis MP3» (solo se elige la lista).
Future<ImportTarget?> pickImportTarget(BuildContext context, int count,
    {bool existing = false}) async {
  final lists = await PlaylistService.instance.all();
  if (!context.mounted) return null;
  final what = count == 1 ? 'la canción' : 'las ${thousands(count)} canciones';
  return showModalBottomSheet<ImportTarget>(
    context: context,
    backgroundColor: context.palette.surface,
    isScrollControlled: true,
    builder: (sheetCtx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetCtx).height * 0.75),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: context.palette.outline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                      existing
                          ? '¿En qué lista guardo $what?'
                          : '¿Dónde guardo $what?',
                      style: Theme.of(sheetCtx).textTheme.titleLarge),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                      existing
                          ? 'Siguen también en «Mis MP3»; no se copia nada.'
                          : 'Siempre quedan también en «Mis MP3».',
                      style: TextStyle(color: context.palette.textDim)),
                ),
              ),
              ListTile(
                leading: Icon(Icons.add_rounded, color: context.palette.amber),
                title: const Text('En una lista nueva'),
                subtitle: const Text('Tú le pones el nombre'),
                onTap: () async {
                  final name = await askPlaylistName(sheetCtx);
                  if (name == null) return;
                  final p = await PlaylistService.instance.create(name);
                  if (sheetCtx.mounted) {
                    Navigator.of(sheetCtx).pop(ImportTarget(p));
                  }
                },
              ),
              if (!existing)
                ListTile(
                  leading: const Icon(Icons.library_music_rounded),
                  title: const Text('Solo en «Mis MP3»'),
                  onTap: () =>
                      Navigator.of(sheetCtx).pop(const ImportTarget(null)),
                ),
              if (lists.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text('O en una de tus listas',
                        style: TextStyle(color: context.palette.textDim)),
                  ),
                ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final p in lists)
                      ListTile(
                        leading: const Icon(Icons.queue_music_rounded),
                        title: Text(p.name),
                        subtitle:
                            Text('${thousands(p.songs.length)} canciones'),
                        onTap: () =>
                            Navigator.of(sheetCtx).pop(ImportTarget(p)),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
