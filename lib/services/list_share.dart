import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:typed_data';

import '../models/song.dart';
import 'app_log.dart';

/// Compartir una lista completa con un amigo: un código «rpl1.…» (JSON
/// comprimido) que va al final del mensaje de WhatsApp. Al compartirlo con
/// RockPlay, la lista se abre entera con un toque (antes solo viajaban
/// 15 canciones y al importarlas el artista quedaba como «• Artista»).
class ListShare {
  ListShare._();

  static const String prefix = 'rpl1.';
  static const int maxSongs = 300;

  static String pack(String title, List<Song> songs) {
    final j = jsonEncode({
      't': title,
      's': [
        for (final s in songs.take(maxSongs))
          [s.artist, s.title, s.videoId],
      ],
    });
    final z = gzip.encode(utf8.encode(j));
    return prefix + base64Url.encode(z).replaceAll('=', '');
  }

  /// (título, canciones) o null si el código no sirve.
  static (String, List<Song>)? unpack(String code) {
    try {
      var b = code.trim();
      if (!b.startsWith(prefix)) return null;
      b = b.substring(prefix.length);
      // 300 canciones caben en mucho menos: un código más largo no es
      // nuestro (y se descomprime por partes, con tope, sin inflar todo).
      if (b.length > 40000) return null;
      while (b.length % 4 != 0) {
        b += '=';
      }
      final out0 = BytesBuilder(copy: false);
      var bomb = false;
      final sink = ByteConversionSink.withCallback((_) {});
      final dec = gzip.decoder.startChunkedConversion(
        _CapSink(out0, 200000, () => bomb = true, sink),
      );
      dec.add(base64Url.decode(b));
      dec.close();
      if (bomb) return null;
      final raw = out0.takeBytes();
      final j = jsonDecode(utf8.decode(raw));
      if (j is! Map) return null;
      final title = _cut('${j['t'] ?? 'Lista compartida'}'.trim(), 80);
      final out = <Song>[];
      for (final e in (j['s'] as List?) ?? const []) {
        if (e is! List || e.length < 2) continue;
        final a = _cut('${e[0]}'.trim(), 150), t = _cut('${e[1]}'.trim(), 150);
        if (a.isEmpty && t.isEmpty) continue;
        final v = e.length > 2 ? '${e[2]}'.trim() : '';
        out.add(Song(
          title: t,
          artist: a,
          // Solo ids con forma de YouTube (11 caracteres seguros).
          videoId: RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(v) ? v : '',
        ));
        if (out.length >= maxSongs) break;
      }
      if (out.isEmpty) return null;
      return (title.isEmpty ? 'Lista compartida' : title, out);
    } catch (err) {
      AppLog.w('list_share', err);
      return null;
    }
  }

  /// El código dentro de un texto más largo (el mensaje de WhatsApp).
  static String? find(String text) {
    final m = RegExp(r'rpl1\.[A-Za-z0-9_-]+').firstMatch(text);
    return m?.group(0);
  }

  /// Id del video de un enlace de YouTube suelto (youtu.be/…, watch?v=…).
  static String? videoIdOf(String text) {
    final m = RegExp(
            r'(?:youtu\.be/|youtube\.com/(?:watch\?(?:[^ ]*&)?v=|shorts/|embed/))([A-Za-z0-9_-]{11})')
        .firstMatch(text);
    return m?.group(1);
  }
}


String _cut(String s, int n) => s.length <= n ? s : s.substring(0, n);

/// Corta la descompresión al pasar [max] bytes (protege de un «zip bomb»).
class _CapSink implements Sink<List<int>> {
  _CapSink(this.out, this.max, this.onOver, this.done);
  final BytesBuilder out;
  final int max;
  final void Function() onOver;
  final Sink<List<int>> done;
  bool _over = false;

  @override
  void add(List<int> data) {
    if (_over) return;
    if (out.length + data.length > max) {
      _over = true;
      onOver();
      return;
    }
    out.add(data);
  }

  @override
  void close() => done.close();
}
