import 'package:flutter/material.dart';

import '../models/song.dart';
import '../services/import_service.dart';
import '../services/list_share.dart';
import '../services/playlist_service.dart';
import '../theme/app_theme.dart';
import '../services/playback_ui.dart';
import '../widgets/player_route.dart';
import '../widgets/progress_dialog.dart';

/// Lo que un amigo te pasó por WhatsApp y compartiste con RockPlay: una
/// lista «rpl1.…», una lista de YouTube o un video suelto. Antes todo eso
/// abría «Confirmar flyer».
class SharedImport {
  SharedImport._();

  /// true si [text] era algo de esto y ya se atendió.
  /// ¿El texto es solo un enlace (con, como mucho, un título corto)?
  static bool _justLink(String text) {
    final rest = text
        .replaceAll(RegExp(r'https?://\S+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return rest.length <= 120 && '\n'.allMatches(text.trim()).length <= 3;
  }

  static Future<bool> handle(BuildContext context, String text) async {
    final code = ListShare.find(text);
    if (code != null) {
      final r = ListShare.unpack(code);
      if (r == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('La lista llegó cortada. Pide que te la reenvíen.')));
        return true;
      }
      await _offer(context, r.$1, r.$2);
      return true;
    }
    // Solo si lo compartido es básicamente el enlace: un flyer o un texto
    // largo que de paso trae un enlace de YouTube sigue siendo un flyer.
    if (ImportService.isYoutube(text) && _justLink(text)) {
      final m = ScaffoldMessenger.of(context);
      final (_, close) = showProgress(context, 'Leyendo la lista de YouTube…');
      try {
        final (name, songs) = await ImportService.parse(text);
        close();
        if (!context.mounted) return true;
        if (songs.isEmpty) {
          m.showSnackBar(const SnackBar(
              content: Text('No encontré canciones en esa lista.')));
          return true;
        }
        await _offer(context, name, songs);
      } catch (_) {
        close();
        m.showSnackBar(const SnackBar(
            content: Text('No se pudo leer la lista (¿es pública?).')));
      }
      return true;
    }
    final id = ListShare.videoIdOf(text);
    if (id != null) {
      // El texto que acompaña al enlace suele ser el título del video.
      final title = text
          .replaceAll(RegExp(r'https?://\S+'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      final s = Song(
          title: title.isEmpty || title.length > 120
              ? 'Video compartido'
              : title,
          artist: '',
          videoId: id);
      playSongs(context, [s], 0, source: 'Compartida', openFull: true);
      return true;
    }
    return false;
  }

  static Future<void> _offer(
      BuildContext context, String title, List<Song> songs) async {
    final choice = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(
            '${songs.length} ${songs.length == 1 ? 'canción' : 'canciones'}'
            '${songs.isEmpty ? '' : ':\n${songs.take(4).map((s) => '• ${s.artist.isEmpty ? s.title : '${s.artist} - ${s.title}'}').join('\n')}'}'
            '${songs.length > 4 ? '\n…' : ''}',
            style: TextStyle(color: context.palette.textDim)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Cancelar')),
          TextButton(
              onPressed: () => Navigator.pop(c, 'save'),
              child: const Text('Guardar')),
          FilledButton(
              onPressed: () => Navigator.pop(c, 'play'),
              child: const Text('Reproducir')),
        ],
      ),
    );
    if (choice == null || !context.mounted) return;
    if (choice == 'play') {
      playSongs(context, songs, 0, source: title, openFull: true);
      return;
    }
    final m = ScaffoldMessenger.of(context);
    final p = await PlaylistService.instance.create(title);
    final n = await PlaylistService.instance.addMany(p.id, songs);
    PlaybackUi.instance.bumpLibrary();
    m.showSnackBar(SnackBar(
        content: Text('Guardé «$title» en Mi música › Listas ($n canciones).')));
  }
}
