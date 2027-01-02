part of 'audio_handler.dart';

/// Carga y avance: YouTube (embed), radio, vistas previas, recuperación y búsqueda de otra versión.
/// Separado de audio_handler.dart solo para ordenar: mismos métodos.
extension _Carga on RockPlayAudioHandler {
  Future<void> _startAt(int index,
      {Duration? resumeAt, bool fresh = false}) async {
    _wantPlay = true;
    _wd.reset();
    _clearNetWait();
    final live = index >= 0 && index < _songs.length && _songs[index].isRadio;
    _vol.fadeIn = !live && resumeAt == null;
    _vol.edge = _vol.fadeIn ? 0.3 : 1;
    _applyVol();
    // Guardada en el teléfono: suena del archivo, sin internet.
    final local = index >= 0 &&
        index < _songs.length &&
        DownloadService.instance.fileFor(_songs[index]) != null;
    // El turno se toma antes de cualquier espera: si tocas otra canción
    // mientras tanto, gana la última que tocaste (antes podía ganar la
    // primera al venir de la radio).
    final mine = ++_gen;
    if (!local) {
      if (!_useEmbed) {
        // Venía sonando un archivo guardado: se detiene antes del video.
        try {
          await _fileEngine.release();
        } catch (e) { AppLog.w('audio_handler', e); }
        if (mine != _gen) return;
      }
      _useEmbed = true;
      return _startEmbed(index);
    }
    await _leaveRadio();
    if (mine != _gen || index >= _songs.length) return;
    if (_useEmbed) {
      _useEmbed = false;
      // Suena un archivo: se suelta el video.
      unawaited(_embedEngine.release().catchError(
          (Object e) => AppLog.w('audio_handler', e)));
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
          return;
        }
        failure = 'No se pudo reproducir. $_lastDetail';
      } catch (e, st) {
        failure = 'Error: $e | etapa: $_stage | $_lastDetail';
        AppLog.e('audio', '«${song.title}» ($_stage): $e', st);
      }

      if (gen != _gen) return;
      if (fails == 0 && !_radio) {
        // Solo audio falló: usar el reproductor de YouTube para esta canción.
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
      SkipLog.add('«${song.title}»: $failure');
      final goOn = RecoveryPolicy.continueAfterLoadFailure(
          fails: fails, index: i, length: _songs.length);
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
      if (RecoveryPolicy.tooManyLoadFailures(fails)) {
        _emitError('Varias canciones seguidas no se pudieron reproducir. '
            'Toca ▶ para reintentar.');
        unawaited(StopLog.record(
            'Se detuvo por varios errores seguidos. Último: $failure'));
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
    if (!await NetState.check()) {
      // Sin red el video «falla», pero no es malo: se espera la red y se
      // vuelve a cargar el mismo, sin marcarlo para siempre.
      if (gen != _gen || idx != _index) return;
      _handledErrFor = '';
      _waitNet(idx, gen);
      return;
    }
    _badIds.add(song.videoId);
    unawaited(BadVideos.add(song.videoId, title: song.title, artist: song.artist));
    final suffix = _rec.nextAltSuffix(idx);

    if (suffix != null) {
      // Mientras busca otra versión: que se vea y que el vigilante no la
      // dé por atascada (antes recargaba el video bloqueado y saltaba).
      _resolving = true;
      _s.status.add('Buscando otra versión…');
      _broadcast();
      final base = RockPlayAudioHandler._cleanQuery(song.query.isNotEmpty
          ? song.query
          : '${song.title} ${song.artist}');
      final api = MusicApiService();
      String? id;
      try {
        id = await api.findEmbeddable('$base $suffix', _badIds);
        if (id != null) _embedOk.add(id);
      } catch (e) { AppLog.w('audio_handler', e); } finally {
        try {
          api.dispose();
        } catch (e) { AppLog.w('audio_handler', e); }
      }
      if (gen != _gen || idx != _index) return;
      _resolving = false;
      _s.status.add(null);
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
    final stop = _rec.skippedBlocked();
    SkipLog.add('«${song.title}»: ${message.replaceFirst('YouTube no permite reproducir este video aquí', 'bloqueado por YouTube')} · ${MusicApiService.lastDebug}');
    if (stop) {
      // Varias seguidas sin sonar: no seguir saltando en silencio.
      _resolving = false;
      _s.status.add(null);
      _stopWanting('varias canciones seguidas bloqueadas');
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
    _clearNetWait();
    final gen = ++_gen;
    _setIndex(index);
    _s.error.add(null);
    _s.status.add(null);
    _embedPlaying = false;
    // Suena la radio: se suelta el video (deja de bajar datos).
    unawaited(EmbedBridge.instance.release());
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
      _radioRetries = 0;
      _broadcast();
    } catch (err) {
      AppLog.w('audio_handler_carga', err);
      if (gen != _gen) return;
      _resolving = false;
      _s.status.add(null);
      if (_wantPlay && _retryRadio(index, gen)) return;
      _emitError('No se pudo conectar con la emisora.');
      _broadcast();
    }
  }

  /// La emisora se cayó o no conectó: sin red, espera a que vuelva; con
  /// red, reintenta sola hasta 3 veces (a los 3, 6 y 12 s). false = ya se
  /// intentó bastante.
  bool _retryRadio(int index, int gen) {
    if (!NetState.online.value) {
      _waitNet(index, gen, radio: true);
      return true;
    }
    if (_radioRetries >= 3) {
      _radioRetries = 0;
      return false;
    }
    final wait = Duration(seconds: 3 << _radioRetries);
    _radioRetries++;
    _s.status.add('Reconectando la emisora…');
    _broadcast();
    AppLog.i('audio', 'Radio: reintento $_radioRetries en ${wait.inSeconds} s');
    Future<void>.delayed(wait, () {
      if (gen != _gen || index != _index || !_wantPlay) return;
      _startRadio(index);
    });
    return true;
  }

  /// Sin red o red muy lenta: se queda en esta canción (sin saltar) con el
  /// aviso «Sin conexión», y la vuelve a intentar cuando vuelve internet o,
  /// si la red estaba pero lenta, cada 15 s.
  void _waitNet(int index, int gen, {bool radio = false}) {
    _clearNetWait();
    _netWaiting = true;
    _resolving = false;
    _embedPlaying = false;
    _s.playing.add(false);
    _s.status.add(NetState.online.value
        ? 'La red está muy lenta. Reintento en unos segundos…'
        : 'Sin conexión. Sigo cuando vuelva la red.');
    _broadcast();
    AppLog.i('audio', 'Esperando la red para «${index < _songs.length ? _songs[index].title : '?'}»');
    void go() {
      _clearNetWait();
      if (gen != _gen || index != _index || !_wantPlay ||
          index >= _songs.length) {
        _s.status.add(null);
        return;
      }
      _s.status.add(null);
      if (radio) {
        unawaited(_startRadio(index));
      } else {
        unawaited(_startEmbed(index));
      }
    }

    void onNet() {
      if (NetState.online.value) go();
    }

    NetState.online.addListener(onNet);
    _netUnlisten = () => NetState.online.removeListener(onNet);
    _netPoll = Timer.periodic(const Duration(seconds: 15), (_) async {
      if (await NetState.check()) go();
    });
  }

  void _clearNetWait() {
    _netUnlisten?.call();
    _netUnlisten = null;
    _netPoll?.cancel();
    _netPoll = null;
    if (_netWaiting) {
      _netWaiting = false;
      _s.status.add(null);
    }
  }

  /// Cuántas veces seguidas esta canción falló por red (con red lenta).
  int _bumpNetTries(int index) {
    if (_netTriesIdx != index) {
      _netTriesIdx = index;
      _netTries = 0;
    }
    return ++_netTries;
  }

  /// Venía sonando una emisora: se apaga el modo radio antes de otra cosa.
  /// Antes solo lo hacía el video; un MP3 después de la radio seguía en
  /// «modo radio» y por eso su barra quedaba en 0:00 y sin duración.
  Future<void> _leaveRadio() async {
    if (!_radio) return;
    _radio = false;
    RadioNow.reset();
    await _icySub?.cancel();
    _icySub = null;
    try {
      await _player.stop();
    } catch (e) { AppLog.w('audio_handler', e); }
  }

  Future<void> _startEmbed(int index) async {
    if (index >= 0 && index < _songs.length && _songs[index].isRadio) {
      return _startRadio(index);
    }
    final gen = ++_gen;
    _clearNetWait();
    await _leaveRadio();
    if (gen != _gen || index < 0 || index >= _songs.length) return;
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
    _rec.forgetTries(index);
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
        var netErrs = 0;
        var tries = 0;
        final dbg = <String>[];
        for (final qq in [
          q,
          '$q official audio',
          '${song.title} ${song.artist}',
        ]) {
          // Instancia nueva por intento: evita conexiones colgadas.
          final api = MusicApiService();
          tries++;
          try {
            id = await api
                .findEmbeddable(qq, _badIds)
                .timeout(const Duration(seconds: 15));
            if (id != null) _embedOk.add(id);
            lastErr = null;
          } catch (e) {
            lastErr = e;
            if (NetState.isNetError(e)) netErrs++;
          } finally {
            try {
              api.dispose();
            } catch (e) { AppLog.w('audio_handler', e); }
          }
          if (gen != _gen) return;
          if (id != null) break;
          // Primer intento falló por red y no hay internet: no sigue
          // probando (antes gastaba ~70 s en «Buscando otra versión…»).
          if (lastErr != null && netErrs == tries && !await NetState.check()) {
            break;
          }
          if (gen != _gen) return;
          dbg.add(lastErr != null
              ? 'error ${lastErr.toString().split('\n').first}'
              : MusicApiService.lastDebug);
          _s.status.add('Buscando otra versión…');
        }
        _s.status.add(null);
        if (id == null && netErrs > 0 && netErrs == tries) {
          // Todo falló por red: sin internet, o tan lenta que no responde.
          // Se espera (hasta 3 veces con red lenta) en vez de saltar.
          final offline = !NetState.online.value || !await NetState.check();
          if (gen != _gen) return;
          if (offline || _bumpNetTries(index) <= 3) {
            SkipLog.add('«${song.title}»: sin red al buscarla; espero.');
            _waitNet(index, gen);
            return;
          }
        }
        if (id == null) {
          _resolving = false;
          _s.status.add(null);
          final goOn =
              _rec.embedNotFound(index: index, length: _songs.length);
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
            _stopWanting('no se encontró la canción en YouTube');
          }
          return;
        }
        _rec.resetEmbedFailures();
        song = song.withVideoId(id);
        _replaceSong(index, song);
      }
    } catch (e) {
      if (gen != _gen) return;
      _resolving = false;
      _s.status.add(null);
      SkipLog.add('Buscando «${song.title}» en YouTube: $e');
      // Sin red: espera con el aviso y sigue sola cuando vuelva.
      _waitNet(index, gen);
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
    if (!_wantPlay) _keepGoingAfterEnd();
    EmbedBridge.instance.load(song.videoId,
        start: rs == null ? 0 : rs.inMilliseconds / 1000.0,
        autoplay: _wantPlay);
    _broadcast();
    _prefetchAhead(gen);
  }

  Future<bool> _embeddable(String id, int seconds) =>
      MusicApiService.embeddable(id, seconds);

  /// (videoId, falló por red). Sin red no es lo mismo que «no existe».
  Future<(String?, bool)> _altFind(String q) async {
    final api = MusicApiService();
    try {
      return (
        await api
            .findEmbeddable(q, _badIds)
            .timeout(const Duration(seconds: 20)),
        false
      );
    } catch (err) {
      AppLog.w('audio_handler_carga', err);
      return (null, NetState.isNetError(err));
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
    // Sin red no se decide nada: la canción se queda en la cola.
    if (!NetState.online.value) return null;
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
    var netFail = false;
    if (!ok) {
      for (final q in [
        '$base topic',
        '$base official audio',
        '$base lyrics',
        base,
      ]) {
        final (id, net) = await _altFind(q);
        if (gen != _gen) return null;
        if (net) netFail = true;
        if (id != null) {
          s0 = s0.withVideoId(id);
          ok = true;
          break;
        }
        // Falló por red: no seguir gastando datos en las otras búsquedas.
        if (net) break;
      }
    }
    // Con red lenta no se sabe si existe: se deja en la cola (antes se
    // quitaba y las canciones del mix «desaparecían»).
    if (!ok && netFail) return null;
    if (gen != _gen || n >= _songs.length || _songs[n].title != title) {
      return null;
    }
    if (!ok) return false;
    if (s0.videoId != _songs[n].videoId) _replaceSong(n, s0);
    _embedOk.add(s0.videoId);
    return true;
  }

  /// Mientras suena la actual, prepara las siguientes (3 con Wi-Fi, 1 con
  /// datos móviles). Las que no se pueden reproducir en la app se quitan de
  /// la cola sin que se note el salto.
  void _prefetchAhead(int gen) {
    if (_prefBusy) return;
    _prefBusy = true;
    () async {
      try {
        final ahead =
            DataSaver.aheadFor(wifi: await DataSaver.instance.onWifi());
        var n = _index + 1;
        var done = 0;
        while (done < ahead && n < _songs.length && gen == _gen) {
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
    // Sin archivo guardado: la canción se toca con el reproductor de YouTube
    // (ver _startAt). La vía de «solo audio» se retiró porque YouTube la
    // bloquea.
    return false;
  }

  /// Error durante la reproducción (URL caducada, 403 a mitad de canción):
  /// reintenta una vez con URL nueva desde la misma posición; si vuelve a
  /// fallar, salta a la siguiente.
  Future<void> _recover() async {
    if (_radio) {
      if (!_resolving) {
        // Se cayó la emisora: se reconecta sola (o espera la red).
        if (_wantPlay && _index >= 0 && _retryRadio(_index, _gen)) return;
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
    await _startAt(_index, resumeAt: pos, fresh: true);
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
