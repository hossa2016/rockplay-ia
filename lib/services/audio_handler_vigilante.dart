part of 'audio_handler.dart';

/// Vigilante: llamadas, foco de audio y video detenido.
/// Separado de audio_handler.dart solo para ordenar: mismos métodos.
extension _Vigilante on RockPlayAudioHandler {
  /// Cada 4 s: si debería sonar y el video está quieto (YouTube no arrancó
  /// la siguiente con la pantalla apagada, se quedó cargando o el WebView
  /// se pausó), lo reanima: play → recargar en el mismo punto → siguiente.
  /// Pausa por llamada: se conserva la notificación (para que HyperOS no
  /// congele la app) y se reanuda al colgar.
  void _markCall() {
    _interrupted = true;
    _callWait = true;
    _interruptedAt = DateTime.now();
    _wd.reset();
    _broadcast();
  }

  /// Pide el sonido a Android. Durante una llamada lo niega: así se sabe si
  /// la llamada sigue.
  Future<bool> _askFocus() async {
    try {
      final session = await AudioSession.instance;
      final ok = await session.setActive(true);
      // Con videos solo es una pregunta: se suelta enseguida para no
      // quitarle el sonido al propio video.
      if (ok && !_radio) await session.setActive(false);
      return ok;
    } catch (err) {
      AppLog.w('audio_handler_vigilante', err);
      return true;
    }
  }

  Future<void> _resumeAfterCall() async {
    if (_probing) return;
    _probing = true;
    try {
      if (!await _askFocus()) return; // la llamada sigue
      _interrupted = false;
      _callWait = false;
      _interruptedAt = null;
      _wd.reset();
      if (!_wantPlay || _index < 0 || _index >= _songs.length) {
        _broadcast();
        return;
      }
      if (_radio) {
        // En vivo: reconectar en vez de tocar el búfer viejo.
        if (!_resolving) unawaited(_startRadio(_index));
      } else {
        unawaited(_engine.resume());
      }
      _broadcast();
    } finally {
      _probing = false;
    }
  }

  void _checkStall() {
    if (_interrupted) {
      final since = _interruptedAt;
      if (since != null &&
          DateTime.now().difference(since) > const Duration(minutes: 45)) {
        // Llamada muy larga: no seguir esperando; queda en pausa.
        _interrupted = false;
        _callWait = false;
        _interruptedAt = null;
        _stopWanting('llamada de más de 45 minutos', explicit: true);
        _broadcast();
      } else if (_callWait && _wantPlay) {
        unawaited(_resumeAfterCall());
      }
      return;
    }
    final watching = _wantPlay && _video && !_resolving && !_netWaiting;
    if (watching && (_index < 0 || _index >= _songs.length)) return;
    final pos = _embedPos;
    final eb = EmbedBridge.instance;
    final life = WidgetsBinding.instance.lifecycleState;
    // Fuera de la app el video dice «sonando» pero la posición no se
    // actualiza (las consultas van más lentas). No se toca: pedir el
    // sonido para descartar una llamada le quitaba el audio al video y
    // lo pausaba cada ~12 s. Las pausas de Android las reanuda EmbedBridge.
    final away =
        life != null && life != AppLifecycleState.resumed && eb.isActive;
    final wasLogged = _wd.awayLogged;
    final action = _wd.check(
        watching: watching, pos: pos, playing: _embedPlaying, away: away);
    if (watching && away && !wasLogged && !_wd.awayLogged) {
      _wd.awayLogged = true;
      AppLog.i('audio', 'Fuera de la app: ${eb.state.name}, posición ${pos.inSeconds} s');
    }
    if (action == StallAction.none) return;
    final vid = _songs[_index].videoId;
    if (action == StallAction.awayReload) {
      // Pantalla apagada y el video quieto ~1 min: si Android no da el
      // sonido es una llamada (esperar); si no, recargar donde iba.
      unawaited(() async {
        if (!await _askFocus()) {
          if (_wantPlay && !_interrupted) _markCall();
          return;
        }
        if (_interrupted || !_wantPlay || vid.isEmpty) return;
        if (!NetState.online.value && !await NetState.check()) {
          AppLog.i('audio', 'Pantalla apagada sin red: espero la red.');
          _waitNet(_index, _gen);
          return;
        }
        AppLog.i('audio', 'Pantalla apagada: el video no avanzaba; lo recargo en ${pos.inSeconds} s.');
        eb.load(vid, start: pos.inMilliseconds / 1000.0);
      }());
      return;
    }
    if (action == StallAction.askFocus) {
      // ~8 s quieta. Si Android no da el sonido, hay una llamada: esperar
      // en vez de recargar y saltar canciones.
      unawaited(() async {
        if (!await _askFocus()) {
          if (_wantPlay && !_interrupted) {
            _markCall();
            unawaited(eb.pause());
          }
          return;
        }
        if (!_interrupted) unawaited(_engine.resume());
      }());
    } else if (action == StallAction.reload && vid.isNotEmpty) {
      // ~16 s y ~24 s: recargar el video donde iba.
      eb.load(vid, start: pos.inMilliseconds / 1000.0);
    } else if (action == StallAction.skip) {
      final life = WidgetsBinding.instance.lifecycleState;
      if (life != null && life != AppLifecycleState.resumed) {
        // Fuera de la app el sistema (o YouTube) detuvo el video: saltar
        // no sirve, la siguiente tampoco sonaría. Se queda en esta canción
        // y el vigilante la reanuda al volver.
        AppLog.i('audio', '«${_songs[_index].title}»: detenida fuera de la app (${life.name}); no se salta.');
        return;
      }
      // ~32 s sin sonar con la app abierta: pasar a la siguiente.
      SkipLog.add('«${_songs[_index].title}»: se quedó sin sonar fuera de la app; pasé a la siguiente.');
      if (hasNextTrack) {
        _startAt(_index + 1);
      } else if (_s.repeat.value == 1 && _songs.isNotEmpty) {
        _startAt(0);
      }
    }
  }
}
