part of 'audio_handler.dart';

/// Cola: publicación, índice, temporizador, guardado en disco y Android Auto.
/// Separado de audio_handler.dart solo para ordenar: mismos métodos.
extension _Cola on RockPlayAudioHandler {
  /// Al acabar la cola: agrega canciones parecidas al último artista y
  /// sigue sonando (se puede apagar en Ajustes). Devuelve si lo hizo.
  Future<bool> _tryContinue() async {
    if (_continuing || _radio || _songs.isEmpty || _index < 0) return false;
    await AutoContinue.load();
    if (!AutoContinue.on.value) return false;
    _continuing = true;
    try {
      final last = _songs[_index];
      if (last.isRadio || last.artist.trim().isEmpty) return false;
      _s.status.add('Sigo con música parecida a ${last.artist}…');
      final skip = <String>{
        for (final s in _songs) BlockService.songKeyOf(s.title, s.artist)
      };
      final more = await DeezerService().continueAfter(last.artist, skip: skip);
      if (more.isEmpty) {
        _s.status.add(null);
        return false;
      }
      final at = _songs.length;
      _songs = [..._songs, ...more];
      _publishQueue();
      await _startAt(at);
      return true;
    } catch (err) {
      AppLog.w('audio_handler_cola', err);
      _s.status.add(null);
      return false;
    } finally {
      _continuing = false;
    }
  }

  void _publishQueue() {
    _scheduleSave();
    _s.queue.add(List<Song>.unmodifiable(_songs));
    queue.add([for (var i = 0; i < _songs.length; i++) _item(_songs[i], i)]);
  }

  MediaItem _item(Song s, int i, {Duration? duration}) {
    // Carátula: la de la canción o, si no hay, la miniatura del video
    // (así se ve también en la notificación, la pantalla de bloqueo y widgets).
    final art = s.image.isNotEmpty
        ? s.image
        : (s.videoId.isNotEmpty ? 'https://i.ytimg.com/vi/${s.videoId}/hqdefault.jpg' : '');
    return MediaItem(
      id: s.videoId.isNotEmpty ? s.videoId : 'q$i:${s.query}',
      title: RockPlayAudioHandler._unescape(s.title),
      artist: RockPlayAudioHandler._unescape(s.artist),
      album: s.album.isEmpty ? null : s.album,
      artUri: art.isEmpty ? null : Uri.tryParse(art),
      duration: duration,
    );
  }

  void _setIndex(int i) {
    _index = i;
    _scheduleSave();
    final song = _songs[i];
    _s.currentIndex.add(i);
    _s.currentSong.add(song);
    _s.position.add(Duration.zero);
    _s.duration.add(
        song.durationMs > 0 ? Duration(milliseconds: song.durationMs) : null);
    mediaItem.add(_item(song, i));
  }

  void _replaceSong(int i, Song song) {
    _songs[i] = song;
    _publishQueue();
    if (i == _index) {
      _s.currentSong.add(song);
      mediaItem.add(_item(song, i, duration: _player.duration));
    }
  }

  // ----------------------------------------------------------- Carga/avance

  Future<List<Song>> _browseList(String cat) async {
    try {
      switch (cat) {
        case 'cola':
          return List<Song>.of(_songs);
        case 'fav':
          return await LibraryService.instance.favorites();
        case 'hist':
          return await LibraryService.instance.history();
        case 'radio':
          return [for (final r in await RadioService.instance.saved()) r.toSong()];
        case 'busq':
          return _autoSearch;
        case 'mix':
          final artists = await MixService.tunedArtists();
          if (artists.isEmpty) return await LibraryService.instance.favorites();
          return await MixService.buildMix(artists, pick: 30, perArtist: 3).last;
      }
    } catch (e) { AppLog.w('audio_handler', e); }
    return <Song>[];
  }

  void _clearSleep() {
    _sleepTimer?.cancel();
    _sleepAt = null;
    _sleepEndOfSong = false;
    _s.sleepLabel.add(null);
    _sleepVol = 1;
    _applyVol();
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(seconds: 2), _saveNow);
  }

  /// Solo la canción y el segundo: una clave pequeña. Antes se reescribía
  /// la cola entera (hasta 700 canciones) cada 45 s mientras sonaba.
  Future<void> _savePos() async {
    try {
      if (_songs.isEmpty || _index < 0 || _index >= _songs.length) return;
      final s = _songs[_index];
      await FileStore.write(
        'queue_pos_v1',
        jsonEncode({
          'i': _index,
          'k': '${s.videoId}|${s.title}',
          'p': _radio
              ? 0
              : (_useEmbed ? _embedPos : _player.position).inSeconds,
          'd': _radio ? null : _s.duration.valueOrNull?.inSeconds,
        }),
      );
    } catch (e) { AppLog.w('audio_handler', e); }
  }

  Future<void> _saveNow() async {
    try {
      if (_songs.isEmpty || _index < 0) return;
      unawaited(_savePos());
      final sp = await Prefs.get();
      await sp.setString(
        PrefKeys.queue,
        jsonEncode({
          'i': _index,
          'p': (_useEmbed && !_radio ? _embedPos : _player.position)
              .inSeconds,
          'd': _s.duration.valueOrNull?.inSeconds,
          's': [for (final s in _songs.take(700)) s.toJson()],
        }),
      );
    } catch (e) { AppLog.w('audio_handler', e); }
  }

  /// Corrige en segundo plano los títulos dudosos de la cola restaurada
  /// («Shakira · No», canales de productoras), sin esperar a que suenen.
  Future<void> _fixQueueTitles() async {
    var n = 0;
    for (var i = 0; i < _songs.length && n < 30; i++) {
      final cur = _songs[i];
      if (cur.isRadio || !SongFix.doubtful(cur)) continue;
      n++;
      final f = await SongFix.verify(cur);
      if (i < _songs.length &&
          identical(_songs[i], cur) &&
          (f.title != cur.title || f.artist != cur.artist)) {
        _replaceSong(i, cur.withMeta(title: f.title, artist: f.artist));
        _scheduleSave();
      }
    }
  }
}
