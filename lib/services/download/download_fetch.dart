part of '../download_service.dart';

/// Bajar el audio de una canción con reintentos y progreso.
/// Separado de download_service.dart solo para ordenar.
extension _DownloadFetch on DownloadService {
  Future<void> _download(Song input) async {
    await load();
    if (input.isRadio) throw 'La radio en vivo no se puede descargar.';
    if (isSaved(input)) return;
    final k = DownloadService.keyOf(input);
    if (progress.value.containsKey(k)) return;
    _cancel.remove(k);
    _setProgress(k, 0);
    File? tmp;
    try {
      var song = input;
      if (song.videoId.isEmpty) {
        final api = MusicApiService();
        try {
          final q = song.query.isNotEmpty ? song.query : '${song.artist} ${song.title}';
          final id = await api.findVideoId(q);
          if (id == null) throw 'No encontré esa canción en YouTube.';
          song = song.withVideoId(id);
        } finally {
          try {
            api.dispose();
          } catch (e) { AppLog.w('download_service', e); }
        }
      }
      _checkCancel(k);
      final rs = await StreamResolver.instance.resolve(song.videoId, force: true);
      _checkCancel(k);
      final dir = await _dir();
      final ext = rs.source.contains('webm') ? 'webm' : 'm4a';
      final path = '${dir.path}/${song.videoId}.$ext';
      tmp = File('$path.part');
      if (tmp.existsSync()) tmp.deleteSync();
      final sink = tmp.openWrite();
      final client = http.Client();
      var got = 0;
      try {
        got = await ChunkedFetch.run(
          client: client,
          first: rs,
          renew: () async {
            StreamResolver.instance.invalidate(song.videoId);
            return StreamResolver.instance.resolve(song.videoId, force: true);
          },
          write: sink.add,
          checkCancel: () => _checkCancel(k),
          onProgress: (p) => _setProgress(k, p),
        );
      } finally {
        await sink.close();
        client.close();
      }
      if (got < 50000) throw 'La descarga salió vacía. Prueba de nuevo.';
      final f = await tmp.rename(path);
      _items.insert(0, OfflineEntry(song, f.path, got,
          DateTime.now().millisecondsSinceEpoch ~/ 1000,
          MusicModeService.mode.value.name));
      await _save();
    } catch (e) {
      try {
        if (tmp != null && tmp.existsSync()) tmp.deleteSync();
      } catch (e) { AppLog.w('download_service', e); }
      if (e is String) rethrow;
      throw 'No se pudo descargar. Revisa tu internet y prueba de nuevo.';
    } finally {
      _setProgress(k, null);
    }
  }
}
