import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/shared_import_repository.dart';
import '../../models/song.dart';
import '../../theme/app_theme.dart';
import '../../widgets/player_route.dart';
import '../../widgets/progress_dialog.dart';
import '../../data/repositories/friends_repository.dart';
import '../../core/app_routes.dart';

/// Lo que un amigo te pasó por WhatsApp y compartiste con RockPlay: una
/// lista «rpl1.…», una lista de YouTube o un video suelto. Antes todo eso
/// abría «Confirmar flyer».
class SharedImport {
  SharedImport._();

  /// El texto sin enlaces ni espacios de más.
  static String _withoutLinks(String text) => text
      .replaceAll(RegExp(r'https?://\S+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  /// ¿El texto es solo un enlace (con, como mucho, un título corto)?
  static bool justLink(String text) =>
      _withoutLinks(text).length <= 120 && '\n'.allMatches(text.trim()).length <= 3;

  /// Título del video compartido: el texto que acompaña al enlace.
  static String videoTitle(String text) {
    final t = _withoutLinks(text);
    return t.isEmpty || t.length > 120 ? 'Video compartido' : t;
  }

  /// Lo que se muestra en el diálogo: cuántas y las primeras 4.
  static String preview(List<Song> songs) =>
      '${songs.length} ${songs.length == 1 ? 'canción' : 'canciones'}'
      '${songs.isEmpty ? '' : ':\n${songs.take(4).map((s) => '• ${s.artist.isEmpty ? s.title : '${s.artist} - ${s.title}'}').join('\n')}'}'
      '${songs.length > 4 ? '\n…' : ''}';

  /// true si [text] era algo de esto y ya se atendió.
  static Future<bool> handle(BuildContext context, String text) async {
    final repo = ProviderScope.containerOf(context, listen: false)
        .read(sharedImportRepositoryProvider);
    // Código de gusto o de banda de un amigo: a «Con amigos».
    final friends = ProviderScope.containerOf(context, listen: false)
        .read(friendsRepositoryProvider);
    if (friends.tasteCode(text) != null || friends.bandCode(text) != null) {
      await context.router.openFriends(code: text.trim());
      return true;
    }
    final code = repo.listCode(text);
    if (code != null) {
      final r = repo.unpack(code);
      if (r == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('La lista llegó cortada. Pide que te la reenvíen.')));
        return true;
      }
      await _offer(context, repo, r.$1, r.$2);
      return true;
    }
    // Solo si lo compartido es básicamente el enlace: un flyer o un texto
    // largo que de paso trae un enlace de YouTube sigue siendo un flyer.
    if (repo.isYoutubeList(text) && justLink(text)) {
      final m = ScaffoldMessenger.of(context);
      final (_, close) = showProgress(context, 'Leyendo la lista…');
      try {
        final (name, songs) = await repo.readYoutubeList(text);
        close();
        if (!context.mounted) return true;
        if (songs.isEmpty) {
          m.showSnackBar(const SnackBar(
              content: Text('No encontré canciones en esa lista.')));
          return true;
        }
        await _offer(context, repo, name, songs);
      } catch (_) {
        close();
        m.showSnackBar(const SnackBar(
            content: Text('No se pudo leer la lista (¿es pública?).')));
      }
      return true;
    }
    final id = repo.videoId(text);
    if (id != null) {
      final s = Song(title: videoTitle(text), artist: '', videoId: id);
      playSongs(context, [s], 0, source: 'Compartida', openFull: true);
      return true;
    }
    return false;
  }

  static Future<void> _offer(BuildContext context, SharedImportRepository repo,
      String title, List<Song> songs) async {
    final choice = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(preview(songs), style: TextStyle(color: context.palette.textDim)),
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
    final n = await repo.save(title, songs);
    m.showSnackBar(SnackBar(
        content: Text('Guardé «$title» en Mi música › Listas ($n canciones).')));
  }
}
