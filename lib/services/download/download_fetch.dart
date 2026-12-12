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
      var rs = await StreamResolver.instance.resolve(song.videoId, force: true);
      _checkCancel(k);
      final dir = await _dir();
      final ext = rs.source.contains('webm') ? 'webm' : 'm4a';
      final path = '${dir.path}/${song.videoId}.$ext';
      tmp = File('$path.part');
      if (tmp.existsSync()) tmp.deleteSync();
      final sink = tmp.openWrite();
      final client = http.Client();
      var got = 0;
      int? total = int.tryParse(rs.uri.queryParameters['clen'] ?? '');
      // Por partes de 1 MB. En los servidores de YouTube la parte va en la
      // dirección («&range=»): así no frenan la descarga a la velocidad de
      // reproducción, que era lo que la dejaba «descargando» sin avanzar.
      const chunk = 1024 * 1024;
      var fails = 0;
      try {
        while (total == null || got < total) {
          _checkCancel(k);
          var end = got + chunk - 1;
          if (total != null && end >= total) end = total - 1;
          final gv = rs.uri.host.contains('googlevideo');
          final uri = gv
              ? rs.uri.replace(queryParameters: {
                  ...rs.uri.queryParameters,
                  'range': '$got-$end',
                })
              : rs.uri;
          final headers = <String, String>{
            ...rs.headers,
            if (!gv) 'Range': 'bytes=$got-$end',
          };
          http.Response res;
          try {
            res = await client
                .get(uri, headers: headers)
                .timeout(const Duration(seconds: 25));
          } catch (err) {
            AppLog.w('download_service', err);
            if (++fails > 3) throw 'Se cortó la conexión. Prueba de nuevo.';
            continue;
          }
          if (res.statusCode == 403 || res.statusCode == 410) {
            // Dirección vencida: se pide una nueva y se sigue donde iba.
            if (++fails > 3) {
              throw 'YouTube no dejó descargarla (error ${res.statusCode}).';
            }
            StreamResolver.instance.invalidate(song.videoId);
            rs = await StreamResolver.instance.resolve(song.videoId, force: true);
            total ??= int.tryParse(rs.uri.queryParameters['clen'] ?? '');
            continue;
          }
          if (res.statusCode != 200 && res.statusCode != 206) {
            throw 'YouTube no dejó descargarla (error ${res.statusCode}).';
          }
          final cr = res.headers['content-range'];
          if (total == null && cr != null && cr.contains('/')) {
            total = int.tryParse(cr.split('/').last);
          }
          final bytes = res.bodyBytes;
          if (bytes.isEmpty) break;
          // Respuesta completa sin partes (otro servidor): es el archivo entero.
          // Si el servidor no hizo caso a la parte y mandó todo, se termina
          // ahí (antes podía repetir el archivo entero sin fin).
          final whole = (!gv && res.statusCode == 200) || bytes.length > chunk * 1.5;
          sink.add(bytes);
          got += bytes.length;
          fails = 0;
          if (total != null && total > 0) {
            _setProgress(k, (got / total).clamp(0.0, 1.0));
          }
          if (whole) break;
          if (total == null && bytes.length < chunk) break;
        }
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
