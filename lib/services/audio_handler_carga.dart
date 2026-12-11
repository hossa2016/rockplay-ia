part of 'audio_handler.dart';

/// Carga y avance: YouTube (embed), radio, vistas previas, recuperación y búsqueda de otra versión.
/// Separado de audio_handler.dart solo para ordenar: mismos métodos.
extension _Carga on RockPlayAudioHandler {
  Future<void> _startAt(int index,
      {Duration? resumeAt, bool fresh = false}) async {
    _wantPlay = true;
    _wd.reset();
    final live = index >= 0 && index < _songs.length && _songs[index].isRadio;
    _vol.fadeIn = !live && resumeAt == null;
    _vol.edge = _vol.fadeIn ? 0.3 : 1;
    _applyVol();
    // Guardada en el teléfono: suena del archivo, sin internet.
    final local = index >= 0 &&
        index < _songs.length &&
        DownloadService.instance.fileFor(_songs[index]) != null;
    if (!local &&
        (!DataSaver.instance.audioOnly ||
            _audioFails >= 2 ||
            (index >= 0 && index < _songs.length && _songs[index].isRadio))) {
      if (!_useEmbed) {
        // Venía sonando un archivo guardado: se detiene antes del video.
        try {
          await _player.stop();
        } catch (e) { AppLog.w('audio_handler', e); }
      }
      _useEmbed = true;
      return _startEmbed(index);
    }
    if (_useEmbed) {
      _useEmbed = false;
      _embedPlaying = false;
      try {
        unawaited(EmbedBridge.instance.pause());
      } catch (e) { AppLog.w('audio_handler', e); }
    }
    final gen = ++_gen;
    var i = index;
    var fails = 0;
    var forceFresh = fresh;
    if (resumeAt == null) _recoveredIndex = -1;

    while (true) {
      if (gen != _gen) return;
      _setIndex(i);
      _resolving = true;
      unawaited(_player.pause());
      StreamResolver.onProgress = (m) {};
      final t0 = DateTime.now();
      _tick?.cancel();
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!_resolving) {
          _tick?.cancel();
          return;
        }
        final secs = DateTime.now().difference(t0).inSeconds;
        _s.status.add(secs < 2 ? null : 'Cargando…');
      });
      if (fails == 0) _s.error.add(null);
      _broadcast();

      final song = _songs[i];
      String? failure;
      try {
        final ok = await _loadSong(i, gen, forceFresh)
            .timeout(const Duration(seconds: 20));
        if (ok == null) return; // reemplazada por otra carga
        if (ok) {
          _resolving = false;
          _s.status.add(null);
          _audioFails = 0;
          if (_notice.isNotEmpty) {
            _emitError(_notice);
            _notice = '';
          }
          if (resumeAt != null) await _player.seek(resumeAt);
          unawaited(_player.play());
          _broadcast();
          final current = _songs[i];
          unawaited(LibraryService.instance
              .addToHistory(current)
              .catchError((_) {}));
          _prefetchNext();
          return;
        }
        failure = 'No se pudo reproducir. $_lastDetail';
      } on StreamResolveException catch (e) {
        failure = e.message;
        AppLog.i('audio', '«${song.title}»: ${e.message}');
      } catch (e, st) {
        failure = 'Error: $e | etapa: $_stage | $_lastDetail';
        AppLog.e('audio', '«${song.title}» ($_stage): $e', st);
      }

      if (gen != _gen) return;
      if (fails == 0 && !_radio) {
        // Solo audio falló: usar el reproductor de YouTube para esta canción.
        _audioFails++;
        _tick?.cancel();
        _s.error.add(null);
        _s.status.add(null);
        _resolving = false;
        _s.status.add(null);
        _useEmbed = true;
        try {
          await _player.stop();
        } catch (e) { AppLog.w('audio_handler', e); }
        return _startEmbed(i);
      }
      fails++;
      forceFresh = false;
      resumeAt = null;
      // El detalle técnico queda en el registro, nunca en pantalla.
      SkipLog.add('«${song.title}»: ${failure}');
      final goOn = i + 1 < _songs.length && fails < RockPlayAudioHandler._maxConsecutiveFailures;
      // El texto dice la verdad: solo «Pasé a la siguiente» si la hay.
      _emitError(
          goOn
              ? 'Esta canción no se puede reproducir aquí. Pasé a la siguiente.'
              : 'Esta canción no se puede reproducir aquí.',
          video: song.videoId);
      if (goOn) {
        i++;
        continue;
      }
      // Sin más canciones o demasiados fallos seguidos: detenerse.
      _resolving = false;
      _s.status.add(null);
      _tick?.cancel();
      _s.status.add(null);
      try {
        await _player.stop();
      } catch (e) { AppLog.w('audio_handler', e); }
      if (fails >= RockPlayAudioHandler._maxConsecutiveFailures) {
        _emitError('Varias canciones seguidas no se pudieron reproducir. '
            'Toca ▶ para reintentar.');
        unawaited(StopLog.record(
            'Se detuvo por varios errores seguidos. Último: ${failure}'));
      }
      _broadcast();
      return;
    }
  }

  /// El video no se puede incrustar (o falló): prueba otra versión de la misma
  /// canción (letra / audio / Topic); si no hay, salta a la siguiente.
  Future<void> _onEmbedError(String message) async {
    if (_index < 0 || _index >= _songs.length) return;
    final idx = _index;
    final gen = _gen;
    final song = _songs[idx];
    if (song.videoId.isEmpty || _handledErrFor == song.videoId) return;
    _handledErrFor = song.videoId;
    _badIds.add(song.videoId);
    unawaited(BadVideos.add(song.videoId, title: song.title, artist: song.artist));
    final tries = (_altTries[idx] ?? 0) + 1;
    _altTries[idx] = tries;

    if (tries <= 4) {
      final base = RockPlayAudioHandler._cleanQuery(song.query.isNotEmpty
          ? song.query
          : '${song.title} ${song.artist}');
      const suffixes = ['topic', 'official audio', 'lyrics', 'audio'];
      final api = MusicApiService();
      String? id;
      try {
        id = await api.findEmbeddable(
            '$base ${suffixes[(tries - 1) % suffixes.length]}', _badIds);
        if (id != null) _embedOk.add(id);
      } catch (e) { AppLog.w('audio_handler', e); } finally {
        try {
          api.dispose();
        } catch (e) { AppLog.w('audio_handler', e); }
      }
      if (gen != _gen || idx != _index) return;
      if (id != null) {
        final alt = song.withVideoId(id);
        _replaceSong(idx, alt);
        _s.error.add(null);
        _s.status.add(null);
        _applyLoudness(alt, file: false);
        EmbedBridge.instance.load(id);
        return;
      }
    }
    _chainSkips++;
    SkipLog.add('«${song.title}»: ${message.replaceFirst('YouTube no permite reproducir este video aquí', 'bloqueado por YouTube')} · ${MusicApiService.lastDebug}');
    if (_chainSkips >= 4) {
      // Varias seguidas sin sonar: no seguir saltando en silencio.
      _chainSkips = 0;
      _resolving = false;
      _s.status.add(null);
      _wantPlay = false;
      _broadcast();
      unawaited(StopLog.record(
          'Se detuvo: varias canciones seguidas están bloqueadas por YouTube.'));
      _emitError('Se detuvo: varias canciones seguidas no están disponibles. '
          'Toca siguiente para probar otra.',
          seconds: 3600);
      return;
    }
    final shortTitle = song.title.length > 34
        ? '${song.title.substring(0, 34)}…'
        : song.title;
    _emitError('Omitimos «$shortTitle»: no está disponible.', seconds: 12);
    if (hasNextTrack) {
      Future<void>.delayed(const Duration(milliseconds: 900), () {
        if (idx == _index && gen == _gen && hasNextTrack) {
          _startAt(idx + 1);
        }
      });
    }
  }

  /// Modo YouTube IFrame: solo busca el videoId y se lo pasa al WebView.
  /// Emisora en vivo: just_audio reproduce la transmisión directamente.
  Future<void> _startRadio(int index) async {
    final gen = ++_gen;
    _setIndex(index);
    _s.error.add(null);
    _s.status.add(null);
    _embedPlaying = false;
    unawaited(EmbedBridge.instance.pause());
    _radio = true;
    _resolving = true;
    _s.playing.add(false);
    // La radio no tiene avance: barra en cero y sin duración.
    _s.position.add(Duration.zero);
    _s.duration.add(null);
    _broadcast();
    final song = _songs[index];
    try {
      await _player.setUrl(song.url).timeout(const Duration(seconds: 25));
      unawaited(EqService.instance.applyAndroid());
      if (gen != _gen) return;
      _resolving = false;
      _s.status.add(null);
      await _icySub?.cancel();
      RadioNow.reset();
      _icySub = _player.icyMetadataStream.listen((m) {
        final t = (m?.info?.title ?? '').trim();
        if (t.isEmpty || !_radio || _index != index || index >= _songs.length) {
          return;
        }
        final cur = _songs[index];
        unawaited(RadioNow.heard(cur.title, t));
        if (cur.artist == t) return;
        _songs[index] = Song(
            title: cur.title,
            artist: t,
            album: cur.album,
            image: cur.image,
            url: cur.url,
            query: cur.query);
        _s.currentSong.add(_songs[index]);
        mediaItem.add(_item(_songs[index], index));
      });
      unawaited(_player.play());
      _broadcast();
    } catch (err) {
      AppLog.w('audio_handler_carga', err);
      if (gen != _gen) return;
      _resolving = false;
      _s.status.add(null);
      _emitError('No se pudo conectar con la emisora.');
      _broadcast();
    }
  }

  Future<void> _startEmbed(int index) async {
    if (index >= 0 && index < _songs.length && _songs[index].isRadio) {
      return _startRadio(index);
    }
    if (_radio) {
      _radio = false;
      RadioNow.reset();
      await _icySub?.cancel();
      _icySub = null;
      try {
        await _player.stop();
      } catch (e) { AppLog.w('audio_handler', e); }
    }
    final gen = ++_gen;
    _setIndex(index);
    // Título o artista dudoso (canal de letras, «♫Lyrics»): se corrige al
    // empezar a sonar, no solo al guardar en el historial.
    final cur = _songs[index];
    if (SongFix.doubtful(cur)) {
      unawaited(SongFix.verify(cur).then((f) {
        if (index >= _songs.length) return;
        final now = _songs[index];
        // Misma canción (aunque ya tenga su video): solo cambia el texto.
        if (now.title == cur.title &&
            now.artist == cur.artist &&
            (f.title != cur.title || f.artist != cur.artist)) {
          _replaceSong(index, now.withMeta(title: f.title, artist: f.artist));
        }
      }));
    }
    _s.error.add(null);
    _s.status.add(null);
    _altTries.remove(index);
    _handledErrFor = '';
    _embedPos = Duration.zero;
    _embedPlaying = false;
    _s.playing.add(false);
    _resolving = true;
    _broadcast();
    var song = _songs[index];
    try {
      if (song.videoId.isEmpty) {
        final q =
            song.query.isNotEmpty ? song.query : '${song.artist} ${song.title}';
        _s.status.add('Cargando…');
        String? id;
        Object? lastErr;
        final dbg = <String>[];
        for (final qq in [
          q,
          '$q official audio',
          '${song.title} ${song.artist}',
        ]) {
          // Instancia nueva por intento: evita conexiones colgadas.
          final api = MusicApiService();
          try {
            id = await api
                .findEmbeddable(qq, _badIds)
                .timeout(const Duration(seconds: 25));
            if (id != null) _embedOk.add(id);
          } catch (e) {
            lastErr = e;
          } finally {
            try {
              api.dispose();
            } catch (e) { AppLog.w('audio_handler', e); }
          }
          if (gen != _gen) return;
          if (id != null) break;
          dbg.add('${lastErr != null ? 'error ${lastErr.toString().split('\n').first}' : MusicApiService.lastDebug}');
          _s.status.add('Buscando otra versión…');
        }
        _s.status.add(null);
        if (id == null) {
          _resolving = false;
          _s.status.add(null);
          _embedFails++;
          final goOn = _embedFails < 3 && index + 1 < _songs.length;
          _emitError(
              goOn
                  ? 'Esta canción no se puede reproducir aquí. Pasé a la siguiente.'
                  : 'Esta canción no se puede reproducir aquí.',
              seconds: 8,
              video: song.videoId);
          _broadcast();
          if (goOn) {
            Future<void>.delayed(const Duration(milliseconds: 600), () {
              if (gen == _gen) _startAt(index + 1);
            });
          } else {
            _wantPlay = false;
          }
          return;
        }
        _embedFails = 0;
        song = song.withVideoId(id);
        _replaceSong(index, song);
      }
    } catch (e) {
      if (gen != _gen) return;
      _resolving = false;
      _s.status.add(null);
      SkipLog.add('Buscando «${song.title}» en YouTube: $e');
      // Sin red: no se queda «sonando» sin sonido (el vigilante reintentaba
      // para siempre y mantenía el servicio en primer plano).
      _wantPlay = false;
      _emitError('Se cortó la conexión. Toca ▶ para reintentar.');
      _broadcast();
      return;
    }
    // Comprueba antes de cargar que el video se puede incrustar: así el
    // cambio a otra versión ocurre sin mostrar el error gris.
    if (!_embedOk.contains(song.videoId)) {
      final ok = await _embeddable(song.videoId, 4);
      if (gen != _gen) return;
      if (ok) {
        _embedOk.add(song.videoId);
      } else {
        _resolving = false;
        _s.status.add(null);
        _broadcast();
        unawaited(_onEmbedError('no incrustable'));
        return;
      }
    }
    _resolving = false;
    _s.status.add(null);
    // La posición guardada es solo de la canción restaurada (antes la
    // primera que tocabas al abrir la app empezaba a mitad).
    final rs = index == _resumeIdx ? _resumeAt : null;
    _resumeAt = null;
    _resumeIdx = -1;
    _applyLoudness(song, file: false);
    // Pausaste mientras buscaba («Cargando…»): se deja lista, sin sonar.
    EmbedBridge.instance.load(song.videoId,
        start: rs == null ? 0 : rs.inMilliseconds / 1000.0,
        autoplay: _wantPlay);
    _broadcast();
    _prefetchAhead(gen);
  }

  Future<bool> _embeddable(String id, int seconds) =>
      MusicApiService.embeddable(id, seconds);

  Future<String?> _altFind(String q) async {
    final api = MusicApiService();
    try {
      return await api
          .findEmbeddable(q, _badIds)
          .timeout(const Duration(seconds: 25));
    } catch (err) {
      AppLog.w('audio_handler_carga', err);
      return null;
    } finally {
      try {
        api.dispose();
      } catch (e) { AppLog.w('audio_handler', e); }
    }
  }

  /// Deja lista la canción n: con videoId que se pueda incrustar (buscando
  /// otra versión si hace falta). true = lista, false = no hay forma,
  /// null = la cola cambió mientras tanto.
  Future<bool?> _prepare(int n, int gen) async {
    if (_songs[n].isRadio) return true;
    if (DownloadService.instance.fileFor(_songs[n]) != null) return true;
    var s0 = _songs[n];
    final title = s0.title;
    final base = RockPlayAudioHandler._cleanQuery(
        s0.query.isNotEmpty ? s0.query : '${s0.artist} ${s0.title}');
    var ok = s0.videoId.isNotEmpty && _embedOk.contains(s0.videoId);
    if (!ok && s0.videoId.isNotEmpty) {
      ok = await _embeddable(s0.videoId, 6);
      if (!ok) {
        _badIds.add(s0.videoId);
        unawaited(BadVideos.add(s0.videoId, title: s0.title, artist: s0.artist));
      }
    }
    if (gen != _gen) return null;
    if (!ok) {
      for (final q in [
        '$base topic',
        '$base official audio',
        '$base lyrics',
        base,
      ]) {
        final id = await _altFind(q);
        if (gen != _gen) return null;
        if (id != null) {
          s0 = s0.withVideoId(id);
          ok = true;
          break;
        }
      }
    }
    if (gen != _gen || n >= _songs.length || _songs[n].title != title) {
      return null;
    }
    if (!ok) return false;
    if (s0.videoId != _songs[n].videoId) _replaceSong(n, s0);
    _embedOk.add(s0.videoId);
    return true;
  }

  /// Mientras suena la actual, prepara las 3 siguientes. Las que no se pueden
  /// reproducir en la app se quitan de la cola sin que se note el salto.
  void _prefetchAhead(int gen) {
    if (_prefBusy) return;
    _prefBusy = true;
    () async {
      try {
        var n = _index + 1;
        var done = 0;
        while (done < 3 && n < _songs.length && gen == _gen) {
          final title = _songs[n].title;
          final r = await _prepare(n, gen);
          if (r == null) break;
          if (r == false) {
            if (n < _songs.length && _songs[n].title == title) {
              _songs.removeAt(n);
              _publishQueue();
            }
            continue; // la siguiente ocupa ahora el lugar n
          }
          done++;
          n++;
        }
      } catch (e) { AppLog.w('audio_handler', e); } finally {
        _prefBusy = false;
      }
    }();
  }

  /// true = cargada; false = falló; null = superada por otra carga.
  Future<bool?> _loadSong(int i, int gen, bool fresh) async {
    var song = _songs[i];
    final lf = DownloadService.instance.fileFor(song);
    if (lf != null) {
      _applyLoudness(song, file: true);
      try {
        _stage = 'archivo guardado';
        await _player.setAudioSource(AudioSource.file(lf));
        return gen == _gen ? true : null;
      } on PlayerInterruptedException {
        return null;
      } catch (e) {
        _lastDetail = 'archivo: $e';
      }
    }
    if (song.videoId.isEmpty) {
      final q = song.query.isNotEmpty ? song.query : '${song.artist} ${song.title}';
      _stage = 'buscando';
      final id = await _api.findVideoId(q);
      if (gen != _gen) return null;
      if (id == null) return false;
      song = song.withVideoId(id);
      _replaceSong(i, song);
    }
    final exclude = <String>{};
    final down = _ytDownUntil;
    if (down != null && DateTime.now().isBefore(down)) {
      return _loadPreview(song, gen);
    }
    for (var attempt = 0; attempt < 2; attempt++) {
      _stage = 'resolviendo';
      ResolvedStream rs;
      try {
        rs = await _resolver.resolve(
          song.videoId,
          force: fresh || attempt > 0,
          exclude: exclude,
        );
      } on StreamResolveException {
        // YouTube bloquea esta conexión: usar vista previa de Deezer (30 s).
        _ytDownUntil = DateTime.now().add(const Duration(minutes: 3));
        return _loadPreview(song, gen);
      }
      if (gen != _gen) return null;
      try {
        _stage = 'cargando ${rs.source}';
        _lastDetail = 'probó ${rs.source}';
        await _player
            .setAudioSource(AudioSource.uri(
              rs.uri,
              headers: rs.headers.isEmpty ? null : rs.headers,
            ))
            .timeout(const Duration(seconds: 20));
        if (gen != _gen) return null;
        return true;
      } on PlayerInterruptedException {
        return null;
      } catch (e) {
        _lastDetail = '${rs.source}: $e';
        // Típicamente 403 / URL caducada: descarta y reintenta una vez
        // evitando la misma fuente.
        _resolver.invalidate(song.videoId);
        exclude.add(rs.source);
        if (attempt == 1) return false;
      }
    }
    return false;
  }

  /// Respaldo: vista previa de 30 s desde Deezer (sin clave, sin bloqueo).
  Future<bool?> _loadPreview(Song song, int gen) async {
    _stage = 'vista previa';
    final q = song.query.isNotEmpty ? song.query : '${song.artist} ${song.title}';
    String? url;
    try {
      url = await _deezer.previewUrl(q);
    } catch (e) {
      _lastDetail = 'deezer: $e';
      return false;
    }
    if (gen != _gen) return null;
    if (url == null) {
      _lastDetail = 'deezer: sin vista previa para "$q"';
      return false;
    }
    try {
      await _player
          .setAudioSource(AudioSource.uri(Uri.parse(url)))
          .timeout(const Duration(seconds: 20));
      if (gen != _gen) return null;
      _notice =
          'Vista previa de 30 s: YouTube bloquea el audio completo en esta conexión.';
      return true;
    } on PlayerInterruptedException {
      return null;
    } catch (e) {
      _lastDetail = 'preview: $e';
      return false;
    }
  }

  /// Error durante la reproducción (URL caducada, 403 a mitad de canción):
  /// reintenta una vez con URL nueva desde la misma posición; si vuelve a
  /// fallar, salta a la siguiente.
  Future<void> _recover() async {
    if (_radio) {
      if (!_resolving) {
        _emitError('Se cortó la transmisión. Toca ▶ para reconectar.');
        _broadcast();
      }
      return;
    }
    if (_resolving || _index < 0) return;
    final song = _songs[_index];
    if (_recoveredIndex == _index) {
      _emitError('Se interrumpió «${song.title}».');
      if (hasNextTrack) {
        await _startAt(_index + 1);
      } else {
        await _player.pause();
      }
      return;
    }
    _recoveredIndex = _index;
    final pos = _player.position;
    _resolver.invalidate(song.videoId);
    await _startAt(_index, resumeAt: pos, fresh: true);
  }

  /// Resuelve en segundo plano la siguiente canción (videoId + URL).
  void _prefetchNext() {
    final n = _index + 1;
    if (n >= _songs.length || _prefetchedFor == n) return;
    _prefetchedFor = n;
    final gen = _gen;
    () async {
      try {
        var s = _songs[n];
        if (s.videoId.isEmpty) {
          final q = s.query.isNotEmpty ? s.query : '${s.artist} ${s.title}';
          final id = await _api.findVideoId(q);
          if (id == null || gen != _gen) return;
          s = s.withVideoId(id);
          _replaceSong(n, s);
        }
        await _resolver.resolve(s.videoId);
      } catch (err) {
        AppLog.w('audio_handler_carga', err);
        _prefetchedFor = -2; // permitir reintento en la carga real
      }
    }();
  }

  void _emitError(String msg, {int seconds = 40, String? video}) {
    _s.errorVideo.add(video == null || video.isEmpty ? null : video);
    _s.error.add(msg);
    Future<void>.delayed(Duration(seconds: seconds), () {
      if (_s.error.valueOrNull == msg) _s.error.add(null);
    });
  }

  // --------------------------------------------------------------- Estado
}
