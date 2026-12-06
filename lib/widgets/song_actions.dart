import 'download_action.dart';
import '../services/download_service.dart';
import 'package:flutter/material.dart';

import '../screens/artist_screen.dart';

import '../models/song.dart';
import '../services/playback_service.dart';
import '../theme/app_theme.dart';
import 'add_to_playlist.dart';
import '../services/share_service.dart';
import '../services/block_service.dart';
import 'playback_ui.dart';

/// Menú al mantener pulsada una canción: cola y listas.
void showSongActions(BuildContext context, Song song) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.surface,
    builder: (sheet) {
      void done(String msg) {
        Navigator.of(sheet).pop();
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(msg)));
      }

      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                song.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 6),
            ListTile(
              leading: const Icon(Icons.queue_play_next_rounded),
              title: const Text('Tocar a continuación'),
              onTap: () {
                PlaybackService.instance.queuePlayNext(song);
                done('Sonará a continuación');
              },
            ),
            ListTile(
              leading: const Icon(Icons.playlist_play_rounded),
              title: const Text('Añadir al final de la cola'),
              onTap: () {
                PlaybackService.instance.queueAdd(song);
                done('Añadida a la cola');
              },
            ),
            if (!song.isRadio)
              ListTile(
                leading: const Icon(Icons.person_outline_rounded),
                title: const Text('Ver artista'),
                onTap: () {
                  Navigator.of(sheet).pop();
                  Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => ArtistScreen(name: song.artist)));
                },
              ),
            ListTile(
              leading: const Icon(Icons.playlist_add_rounded),
              title: const Text('Añadir a lista'),
              onTap: () {
                Navigator.of(sheet).pop();
                showAddToPlaylist(context, song);
              },
            ),
            ListTile(
              leading: const Icon(Icons.share_rounded),
              title: const Text('Compartir'),
              onTap: () {
                Navigator.of(sheet).pop();
                ShareService.song(song);
              },
            ),
            if (!song.isRadio)
              ListTile(
                leading: Icon(DownloadService.instance.isSaved(song)
                    ? Icons.download_done_rounded
                    : Icons.download_rounded),
                title: Text(DownloadService.instance.isSaved(song)
                    ? (song.query.startsWith('local:')
                        ? 'Borrar del teléfono'
                        : 'Quitar descarga')
                    : 'Descargar (sin internet)'),
                onTap: () {
                  Navigator.of(sheet).pop();
                  toggleDownload(context, song);
                },
              ),
            if (!song.isRadio)
              ListTile(
                leading: const Icon(Icons.thumb_down_alt_outlined),
                title: const Text('No volver a poner esta canción'),
                onTap: () async {
                  await BlockService.instance.addSong(song);
                  PlaybackUi.instance.bumpLibrary();
                  if (!sheet.mounted) return;
                  Navigator.of(sheet).pop();
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    persist: false,
                    content: Text('No volverá a sonar «${song.title}».'),
                    action: SnackBarAction(
                      label: 'Deshacer',
                      onPressed: () async {
                        await BlockService.instance
                            .removeSong(BlockService.songLabel(song));
                        PlaybackUi.instance.bumpLibrary();
                      },
                    ),
                  ));
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      );
    },
  );
}
