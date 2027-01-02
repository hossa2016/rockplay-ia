part of 'audio_handler.dart';

/// Arranque: escuchas del reproductor, del video y del sistema, y la
/// publicación del estado (notificación, pantalla de bloqueo, carro).
/// Separado de audio_handler.dart solo para ordenar: mismos métodos.
extension _Inicio on RockPlayAudioHandler {
  Future<void> _init() async {
    await BadVideos.load();
    _badIds.addAll(BadVideos.ids);
    final eb = EmbedBridge.instance;
    eb.onPlaying = (p) {
      // Suena la radio o un archivo: un aviso tardío del video (o el video
      // arrancando por la insistencia de «play») no debe pisar el estado,
      // y el video no debe sonar encima.
      if (!_useEmbed || _radio) {
        if (p) {
          eb.stopNudge();
          unawaited(eb.pause());
        }
        return;
      }
      if (p) _rec.played();
      // Con «Ver video», una pausa en el propio video es tuya: el vigilante
      // no debe reanudarla. Solo con la app a la vista: fuera de ella la
      // pausa la hace Android al ocultar la ventana, y tomarla como tuya
      // soltaba el servicio en primer plano y Android congelaba la app.
      final life = WidgetsBinding.instance.lifecycleState;
      if (!p &&
          eb.slot.value != null &&
          eb.state == yt.PlayerState.paused &&
          !_interrupted &&
          (life == null || life == AppLifecycleState.resumed)) {
        _stopWanting('el video se pausó con la app abierta', explicit: true);
      }
      _embedPlaying = p;
      _s.playing.add(p);
      _broadcast();
    };
    eb.onTick = (pos, dur) {
      _embedPos = pos;
      // Con radio o MP3 el video oculto sigue informando su posición:
      // no debe pisar la barra ni la duración de lo que suena.
      if (!_useEmbed || _radio) return;
      eb.fadeInSecs = FadePrefs.inMs / 1000;
      eb.fadeOutSecs = FadePrefs.outMs / 1000;
      if (_embedPlaying) _edgeFade(pos, dur ?? _s.duration.valueOrNull);
      if (!_resolving) {
        _s.position.add(pos);
        if (dur != null && _s.duration.valueOrNull != dur) {
          _s.duration.add(dur);
          if (_index >= 0 &&
              _index < _songs.length &&
              dur.inSeconds > 0 &&
              (_songs[_index].durationMs - dur.inMilliseconds).abs() > 1500) {
            _songs[_index] = _songs[_index].withDuration(dur);
            _scheduleSave();
          }
          final item = mediaItem.value;
          if (item != null) mediaItem.add(item.copyWith(duration: dur));
        }
      }
    };
    // Se guarda en un campo para poder cancelarlo (antes quedaba suelto).
    _embedSaveTimer?.cancel();
    // Cada 45 s (antes 20): menos escrituras a disco; al pausar o salir
    // también se guarda.
    _embedSaveTimer = Timer.periodic(const Duration(seconds: 45), (_) {
      if (_embedPlaying || (_wantPlay && !_radio && _player.playing)) {
        _savePos();
      }
    });
    eb.onEnded = () {
      // Terminó el video anterior mientras se busca el siguiente, o ya
      // suena otra cosa: no es el final de lo que se escucha.
      if (_resolving || !_useEmbed || _radio) return;
      if (_sleep.endOfSong) {
        _clearSleep();
        _stopWanting('temporizador de dormir', explicit: true);
        unawaited(StopLog.record(
            'El temporizador de dormir apagó la música (al terminar la canción).'));
        EmbedBridge.instance.pause();
        return;
      }
      final rep = _s.repeat.value;
      if (rep == 2 && _index >= 0) {
        EmbedBridge.instance.rearm();
        EmbedBridge.instance.seek(Duration.zero);
        EmbedBridge.instance.play();
      } else if (hasNextTrack) {
        _endedAt = DateTime.now();
        _startAt(_index + 1);
      } else if (rep == 1 && _songs.isNotEmpty) {
        _startAt(0);
      } else {
        // Terminó la cola: si se puede, sigue con música parecida.
        _tryContinue().then((ok) {
          if (ok) return;
          _stopWanting('terminó la cola', explicit: true);
          _embedPlaying = false;
          _s.playing.add(false);
          _broadcast();
        });
      }
    };
    eb.onError = (m) => _onEmbedError(m);
    // Pausa de Android con la pantalla apagada: si es una llamada (no da el
    // sonido), se espera a que cuelgues en vez de sonar encima.
    eb.onForeignPause = () {
      unawaited(() async {
        if (!await _askFocus()) {
          AppLog.i('audio', 'Pausa de Android durante una llamada: espero.');
          if (_wantPlay && !_interrupted) _markCall();
          return;
        }
        if (_wantPlay && !_interrupted) {
          AppLog.i('audio', 'Pausa de Android sin llamada: reanudo.');
          unawaited(eb.resumeNow());
        }
      }());
    };
    _syncWatchdog();
    try {
      final session = await AudioSession.instance;
      await session.configure(AudioSessionConfiguration.music());
      // Llamadas y otras apps: el video de YouTube no pausa solo; se hace
      // aquí y se reanuda al terminar la interrupción.
      // Al sonar, el estado «Cargando…» desaparece solo.
      _s.playing.listen((p) {
        if (p && _s.status.valueOrNull != null) _s.status.add(null);
      });
      session.interruptionEventStream.listen((e) {
        // Videos de YouTube: el propio video pide el sonido y eso llega aquí
        // como si fuera una llamada (la pausaba sin parar). Para ellos las
        // llamadas las detecta el vigilante (ver _checkStall).
        CutDiag.log('audio', 'Android: sonido ${e.begin ? 'interrumpido' : 'devuelto'} (${e.type.name})');
        if (!_radio) return;
        if (e.begin) {
          // «unknown» = otra app tomó el sonido para siempre.
          if (e.type == AudioInterruptionType.duck) return;
          if (e.type == AudioInterruptionType.unknown) {
            // En radio sí es otra app (Spotify, un video): pausar normal.
            if (_radio && _wantPlay) unawaited(pause());
            return;
          }
          if (!_wantPlay) return;
          _markCall();
          if (_radio) {
            unawaited(_player.pause());
          } else if (_useEmbed) {
            unawaited(EmbedBridge.instance.pause());
          }
        } else if (_interrupted) {
          // Terminó la llamada: Android a veces avisa y a veces no; si no
          // avisa, el vigilante lo descubre (ver _checkStall).
          unawaited(_resumeAfterCall());
        }
      });
      // Audífonos desconectados: pausar (no seguir por el parlante).
      // Si era Bluetooth y vuelve el mismo en 5 min, se sigue solo.
      session.becomingNoisyEventStream.listen((_) {
        if (!_wantPlay) return;
        final bt = _lastBt;
        AppLog.i('audio', bt == null
            ? 'Se desconectaron los audífonos'
            : 'Se desconectó «$bt» (¿se quedó sin batería?)');
        unawaited(pause());
        if (bt != null && BtResume.on.value) {
          _btWait.noisy(bt, DateTime.now());
          unawaited(StopLog.record(
              'Se desconectó «$bt» (¿se apagó o se quedó sin batería?). Si vuelve en 5 minutos, sigo sonando.'));
        }
      });
      unawaited(BtResume.load());
      Future<void> seeBt() async {
        try {
          final ds = await session.getDevices(includeInputs: false);
          for (final d in ds) {
            if (BtResume.isBt(d.type.name) && d.name.trim().isNotEmpty) {
              _lastBt = d.name.trim();
              return;
            }
          }
        } catch (e) { AppLog.w('audio_handler', e); }
      }
      unawaited(seeBt());
      session.devicesChangedEventStream.listen((e) {
        for (final d in e.devicesAdded) {
          if (!d.isOutput || !BtResume.isBt(d.type.name)) continue;
          final name = d.name.trim();
          if (name.isNotEmpty) _lastBt = name;
          if (!_wantPlay && BtResume.on.value &&
              _btWait.back(name, DateTime.now())) {
            AppLog.i('audio', 'Volvió «$name»: sigo sonando');
            unawaited(play());
          }
        }
      });
    } catch (e) { AppLog.w('audio_handler', e); }

    _player.playbackEventStream.listen(
      (_) => _broadcast(),
      onError: (Object e, StackTrace st) => _recover(),
    );
    _player.playingStream.listen((p) {
      if (_video) return;
      _s.playing.add(p);
      _broadcast();
    });
    _player.positionStream.listen((p) {
      if (!_resolving && !_radio) _s.position.add(p);
      // Archivo guardado: el fundido de entrada/salida también (antes se
      // quedaba al 30 % porque solo lo subía el video).
      if (!_useEmbed && !_radio && _player.playing) {
        _edgeFade(p, _player.duration);
      }
    });
    _player.durationStream.listen((d) {
      if (_radio) return; // la radio no tiene duración
      _s.duration.add(d);
      final item = mediaItem.value;
      if (d != null && item != null && item.duration != d) {
        mediaItem.add(item.copyWith(duration: d));
      }
    });
    _player.processingStateStream.listen((st) {
      if (st == ProcessingState.completed && !_resolving && !_radio) {
        // Igual que con YouTube: «dormir al terminar» y «repetir canción».
        if (_sleep.endOfSong) {
          _clearSleep();
          _stopWanting('temporizador de dormir', explicit: true);
          unawaited(StopLog.record(
              'El temporizador de dormir apagó la música (al terminar la canción).'));
          unawaited(_player.pause());
          unawaited(_player.seek(Duration.zero));
          return;
        }
        if (_s.repeat.value == 2 && _index >= 0) {
          unawaited(_player.seek(Duration.zero));
          unawaited(_player.play());
          return;
        }
        if (hasNextTrack) {
          _startAt(_index + 1);
        } else if (_s.repeat.value == 1 && _songs.isNotEmpty) {
          _startAt(0);
        } else {
          _tryContinue().then((ok) {
            if (ok) return;
            _player.pause();
            _player.seek(Duration.zero);
          });
        }
      }
    });
  }

  void _broadcast() {
    final playing = _engine.playing;
    // El truco de «sigo visible» (MainActivity) solo mientras un video
    // debe sonar: en pausa, radio o MP3 no despierta al teléfono.
    EmbedBridge.instance.setWanted(_video && _wantPlay);
    // Para Android, mientras quieras música (cambio de canción, búsqueda o
    // carga), la app sigue «sonando»: así el servicio en primer plano no se
    // cae y HyperOS no congela la app entre canciones.
    final keep = playing ||
        (_video && _wantPlay) ||
        // Entre MP3 o mientras conecta la radio tampoco se suelta.
        (_wantPlay && _resolving) ||
        // En llamada: la notificación sigue para poder reanudar al colgar.
        (_interrupted && _wantPlay);
    final ps = _video
        ? ProcessingState.ready
        : _player.processingState;
    final busy = _resolving ||
        ps == ProcessingState.loading ||
        ps == ProcessingState.buffering;
    _s.loading.add(busy);

    final AudioProcessingState aps;
    if (_resolving) {
      aps = AudioProcessingState.loading;
    } else {
      aps = const {
        ProcessingState.idle: AudioProcessingState.idle,
        ProcessingState.loading: AudioProcessingState.loading,
        ProcessingState.buffering: AudioProcessingState.buffering,
        ProcessingState.ready: AudioProcessingState.ready,
        ProcessingState.completed: AudioProcessingState.completed,
      }[ps]!;
    }

    playbackState.add(PlaybackState(
      controls: [
        MediaControl.skipToPrevious,
        if (keep) MediaControl.pause else MediaControl.play,
        MediaControl.skipToNext,
      ],
      systemActions: _radio
          ? const <MediaAction>{}
          : const {
              MediaAction.seek,
              MediaAction.seekForward,
              MediaAction.seekBackward,
            },
      androidCompactActionIndices: const [0, 1, 2],
      processingState: aps,
      playing: keep,
      updatePosition: _radio
          ? Duration.zero
          : _engine.position,
      bufferedPosition: _player.bufferedPosition,
      speed: _player.speed,
      queueIndex: _index < 0 ? null : _index,
    ));
  }
}
