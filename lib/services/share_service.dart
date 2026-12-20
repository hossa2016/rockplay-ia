import 'package:share_plus/share_plus.dart';

import '../models/song.dart';
import 'app_log.dart';
import 'list_share.dart';

/// Comparte una canción o una lista con el enlace de YouTube (WhatsApp y
/// demás apps muestran la portada sola a partir del enlace).
class ShareService {
  ShareService._();

  static String _link(Song s) => s.videoId.isNotEmpty
      ? 'https://youtu.be/${s.videoId}'
      : 'https://www.youtube.com/results?search_query=${Uri.encodeQueryComponent('${s.artist} ${s.title}')}';

  static Future<void> song(Song s) async {
    final text = '🎸 ${s.title} — ${s.artist}\n${_link(s)}';
    try {
      await SharePlus.instance.share(ShareParams(text: text));
    } catch (e) { AppLog.w('share_service', e); }
  }

  static Future<void> list(String title, List<Song> songs) async {
    final lines = [
      '🎸 $title (${songs.length} canciones)',
      for (final s in songs.take(10)) '• ${s.artist} - ${s.title}',
      if (songs.length > 10) '…y ${songs.length - 10} más',
      '',
      // La lista entera: con RockPlay se abre con un toque.
      'Ábrela completa en RockPlay (Compartir → RockPlay):',
      ListShare.pack(title, songs),
    ];
    try {
      await SharePlus.instance.share(ShareParams(text: lines.join('\n')));
    } catch (e) { AppLog.w('share_service', e); }
  }

  /// Comparte un texto cualquiera (por ejemplo, el puntaje de la quiniela).
  static Future<void> text(String t) async {
    try {
      await SharePlus.instance.share(ShareParams(text: t));
    } catch (e) { AppLog.w('share_service', e); }
  }
}
