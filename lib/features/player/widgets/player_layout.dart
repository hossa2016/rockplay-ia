part of '../player_screen.dart';

/// Barra superior, menús y contenido central del reproductor.
extension _PlayerLayout on _PlayerScreenState {
  Widget _topBar(BuildContext context) => _topBarInner(context);

  Widget _topBarInner(BuildContext context) {
    final radio = pb.song.value?.isRadio ?? false;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
      child: Row(
        children: [
          IconButton(
            iconSize: 32,
            tooltip: 'Cerrar',
            color: context.look.coverTint ? null : context.palette.textDim,
            icon: const Icon(Icons.keyboard_arrow_down_rounded),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: Listenable.merge([pb.queue, nowSource]),
              builder: (context, _) {
                final q = pb.queue.value;
                // El origen real («Tu mix», «Favoritos», «Metallica»…), en
                // su forma normal; las mayúsculas las pone el estilo.
                final src = radio
                    ? 'Radio en vivo'
                    : nowSource.value ??
                        (q.length > 1
                            ? 'Tu cola · ${thousands(q.length)} canciones'
                            : 'Una canción');
                final upper = context.look.uppercaseTitles;
                final quiet = context.look.minimal;
                return Column(
                  children: [
                    Text(
                      upper ? 'SONANDO DESDE' : 'Sonando desde',
                      style: TextStyle(
                        fontSize: AppType.caption,
                        letterSpacing: upper ? 1.5 : 0,
                        fontWeight: quiet ? FontWeight.w500 : FontWeight.w700,
                        color: quiet ? context.palette.textFaint : context.palette.textDim,
                      ),
                    ),
                    // Dos líneas: «TU COLA · 36 CANCIONES» ya no se corta.
                    Text(
                      upper ? src.toUpperCase() : src,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: AppType.bodySm,
                          fontWeight:
                              quiet ? FontWeight.w600 : FontWeight.w800),
                    ),
                    // «Guardar lo que escucho» encendido: aviso visible.
                    ValueListenableBuilder<bool>(
                      valueListenable: AutoSave.instance.on,
                      builder: (context, on, _) => !on
                          ? const SizedBox.shrink()
                          : ValueListenableBuilder<int>(
                              valueListenable: AutoSave.instance.savedCount,
                              builder: (context, n, _) => Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const _PulseDot(color: Color(0xFFE5484D), size: 6),
                                    const SizedBox(width: 5),
                                    Flexible(
                                      child: Text(
                                        n == 0
                                            ? 'Guardando lo que escuchas'
                                            : 'Guardando · $n ${n == 1 ? 'guardada' : 'guardadas'}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            fontSize: AppType.caption,
                                            color: context.palette.amber),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                    ),
                  ],
                );
              },
            ),
          ),
          // Mandar a la TV: Chromecast (radio y guardadas) o YouTube.
          ValueListenableBuilder<CastNow?>(
            valueListenable: CastService.instance.now,
            builder: (context, c, _) => IconButton(
              tooltip: c != null ? 'Sonando en ${c.device}' : 'Mandar a la TV',
              icon: Icon(
                  c != null ? Icons.cast_connected_rounded : Icons.cast_rounded,
                  color: c != null
                      ? context.palette.amber
                      : (context.look.coverTint ? null : context.palette.textDim)),
              onPressed: () =>
                  showCastSheet(context, onYoutubeTv: _watchOnTv),
            ),
          ),
          radio ? _radioMenu() : _songMenu(),
        ],
      ),
    );
  }



  /// Menú ⋮ corto (antes 13 opciones). Locutor y «Guardar lo que escucho»
  /// viven en Ajustes; el artista se abre tocando su nombre; la TV tiene
  /// su ícono arriba.
  Widget _songMenu() {
    final view = _PlayerScreenState._showVideo ? 'video' : (_disc ? 'disc' : 'cover');
    const names = {'cover': 'Portada', 'disc': 'Disco', 'video': 'Video'};
    final saved = pb.song.value != null &&
        DownloadService.instance.isSaved(pb.song.value!);
    return PopupMenuButton<String>(
      tooltip: 'Más opciones',
      icon: Icon(Icons.more_vert_rounded,
          color: context.look.coverTint ? null : context.palette.textDim),
      color: context.palette.surfaceHigh,
      onSelected: (v) {
        switch (v) {
          case 'v_cover':
            if (_PlayerScreenState._showVideo) _setVideo(false);
            _rebuild(() => _disc = false);
            _syncAnim();
          case 'v_disc':
            if (_PlayerScreenState._showVideo) _setVideo(false);
            _rebuild(() => _disc = true);
            _syncAnim();
          case 'v_video':
            _setVideo(true);
            _syncAnim();
          case 'eq':
            Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const EqScreen()));
          case 'share':
            final s = pb.song.value;
            if (s != null) ShareService.song(s);
          case 'dl':
            final s = pb.song.value;
            if (s != null) toggleDownload(context, s);
          case 'dislike':
            _dislike();
          case 'rehearsal':
            final s = pb.song.value;
            if (s != null) showRehearsal(context, s);
          case 'voice':
            DjVoice.instance.set(!DjVoice.instance.on.value);
          case 'sleep':
            _sleepSheet();
        }
      },
      itemBuilder: (_) => [
        // Vista: tres opciones normales con marca (TalkBack las lee bien).
        PopupMenuItem<String>(
          enabled: false,
          height: 32,
          child: Text('VISTA',
              style: context.type.overline.copyWith(color: context.palette.textDim)),
        ),
        // Con datos móviles «Video» se oculta (salvo que se permita en
        // Ajustes › Almacenamiento).
        for (final v in [
          'cover',
          'disc',
          if (EmbedBridge.instance.videoViewAllowed.value || view == 'video')
            'video'
        ])
          CheckedPopupMenuItem<String>(
            value: 'v_$v',
            checked: view == v,
            child: Text(names[v]!),
          ),
        const PopupMenuDivider(),
        // Antes eran botones abajo del reproductor.
        const PopupMenuItem(
          value: 'rehearsal',
          child: ListTile(
            dense: true,
            leading: Icon(Icons.piano_rounded),
            title: Text('Tocar (modo ensayo)'),
          ),
        ),
        PopupMenuItem(
          value: 'voice',
          child: ListTile(
            dense: true,
            leading: Icon(DjVoice.instance.on.value
                ? Icons.record_voice_over_rounded
                : Icons.voice_over_off_rounded),
            title: Text(DjVoice.instance.on.value
                ? 'Apagar el locutor'
                : 'Encender el locutor'),
          ),
        ),
        PopupMenuItem(
          value: 'sleep',
          child: ListTile(
            dense: true,
            leading: const Icon(Icons.bedtime_outlined),
            title: Text(pb.sleepLabel.value == null
                ? 'Dormir'
                : 'Dormir · ${pb.sleepLabel.value}'),
          ),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem(
          value: 'eq',
          child: ListTile(
            dense: true,
            leading: Icon(Icons.equalizer_rounded),
            title: Text('Ecualizador'),
          ),
        ),
        const PopupMenuItem(
          value: 'share',
          child: ListTile(
            dense: true,
            leading: Icon(Icons.share_rounded),
            title: Text('Compartir'),
          ),
        ),
        PopupMenuItem(
          value: 'dl',
          child: ListTile(
            dense: true,
            leading: Icon(saved
                ? Icons.download_done_rounded
                : Icons.download_rounded),
            title: Text(saved ? 'Quitar descarga' : 'Descargar (sin internet)'),
          ),
        ),
        const PopupMenuItem(
          value: 'dislike',
          child: ListTile(
            dense: true,
            leading: Icon(Icons.thumb_down_alt_outlined),
            title: Text('No me gusta…'),
          ),
        ),
      ],
    );
  }

  Widget _radioMenu() {
    return PopupMenuButton<String>(
      tooltip: 'Más opciones',
      icon: Icon(Icons.more_vert_rounded,
          color: context.look.coverTint ? null : context.palette.textDim),
      color: context.palette.surfaceHigh,
      onOpened: () async {
        final st = await RadioService.instance.last();
        if (st == null) return;
        final v = await RadioService.instance.isSaved(st.id);
        if (mounted) _rebuild(() => _stationSaved = v);
      },
      onSelected: (v) async {
        final m = ScaffoldMessenger.of(context);
        switch (v) {
          case 'save':
            final st = await RadioService.instance.last();
            if (st == null) return;
            if (_stationSaved) {
              await RadioService.instance.remove(st.id);
              m.showSnackBar(
                  SnackBar(content: Text('Quitada de tus emisoras: ${st.name}')));
            } else {
              await RadioService.instance.save(st);
              m.showSnackBar(
                  SnackBar(content: Text('Guardada en tus emisoras: ${st.name}')));
            }
          case 'share':
            final s = pb.song.value;
            if (s != null) unawaited(ShareService.song(s));
          case 'eq':
            Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const EqScreen()));
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'save',
          child: ListTile(
            dense: true,
            leading: Icon(_stationSaved
                ? Icons.bookmark_rounded
                : Icons.bookmark_border_rounded),
            title: Text(
                _stationSaved ? 'Quitar de mis emisoras' : 'Guardar emisora'),
          ),
        ),
        const PopupMenuItem(
          value: 'share',
          child: ListTile(
            dense: true,
            leading: Icon(Icons.share_rounded),
            title: Text('Compartir'),
          ),
        ),
        const PopupMenuItem(
          value: 'eq',
          child: ListTile(
            dense: true,
            leading: Icon(Icons.equalizer_rounded),
            title: Text('Ecualizador'),
          ),
        ),
      ],
    );
  }

  Widget _content(BuildContext context, Song song) {
    _ensureInfo(song);
    _ensureAccent(song);
    if (song.isRadio) return _radioContent(context, song);
    // Con la letra abierta: solo letra, barra y controles pequeños.
    if (_lyrics) {
      return Column(
        children: [
          _topBar(context),
          Expanded(child: _pullToClose(LyricsView(song: song))),
          _status(),
          _progress(),
          _lyricsControls(),
          const SizedBox(height: 8),
        ],
      );
    }
    final info = _info;
    final rawTitle = info?.title ?? song.title;
    return Column(
      children: [
        _topBar(context),
        Expanded(child: _visual(song)),
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 12, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Un renglón; si no cabe, dos. Al tocarlo se ve entero.
                      GestureDetector(
                        onTap: () => _rebuild(() => _titleOpen = !_titleOpen),
                        child: _titleOpen
                            ? Text(
                                context.look.title(rawTitle),
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: context.type.oswald(24, height: 1.2),
                              )
                            : LayoutBuilder(builder: (context, c) {
                                final t = context.look.title(rawTitle);
                                final st = context.type.oswald(24, height: 1.2);
                                // Solo se desvanece si de verdad no cabe.
                                final tp = TextPainter(
                                  text: TextSpan(text: t, style: st),
                                  maxLines: 1,
                                  textDirection: TextDirection.ltr,
                                  textScaler: MediaQuery.textScalerOf(context),
                                )..layout();
                                final fits = tp.width <= c.maxWidth;
                                tp.dispose();
                                final line = Text(t,
                                    maxLines: 1,
                                    softWrap: false,
                                    overflow: TextOverflow.fade,
                                    style: st);
                                if (fits) return line;
                                // Largo: dos renglones un poco más chicos
                                // (antes se cortaba a media letra con un
                                // desvanecido y no se sabía el nombre).
                                return Text(t,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.type.oswald(21, height: 1.15));
                              }),
                      ),
                      const SizedBox(height: 2),
                      // El artista se puede tocar: abre su página.
                      InkWell(
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                        onTap: _openArtist,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 48),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            widthFactor: 1,
                            child: Text(
                              '${info?.artist ?? song.artist} ›',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: context.look.minimal ? 15 : 16,
                                color: context.palette.textDim,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Pressable(child: FavoriteButton(song: song)),
              ]),
              if (info != null && info.meta.isNotEmpty)
                Text(
                  info.meta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: AppType.label,
                    color: context.palette.textFaint,
                    fontWeight: FontWeight.w500,
                  ),
                ),
            ],
          ),
        ),
        _errorBanner(),
        _status(),
        _rehearsalChip(),
        _glassDock([
          _progress(),
          _controls(context, song),
          _extraControls(context, song),
        ]),
      ],
    );
  }

  /// Cristal: barra y controles sobre una lámina de vidrio (la carátula
  /// difuminada se ve a través). Los demás estilos, sin cambios.
  Widget _glassDock(List<Widget> kids) {
    final col = Column(mainAxisSize: MainAxisSize.min, children: kids);
    if (!context.look.glass) return col;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
      child: GlassSheen(
        radius: 28,
        above: true,
        child: GlassPanel(
          realBlur: true,
          radius: 28,
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: col,
        ),
      ),
    );
  }

  /// Ensayo activo (bucle, velocidad o tono siguen tras cerrar la hoja):
  /// se muestra para que no parezca que la canción suena rara.
  Widget _rehearsalChip() => ValueListenableBuilder<int>(
        valueListenable: RehearsalSession.instance.changed,
        builder: (context, _, __) {
          final r = RehearsalSession.instance;
          if (!r.active) return const SizedBox.shrink();
          final parts = [
            if (r.speed != 1) '${(r.speed * 100).round()} %',
            if (r.semi.round() != 0) '${r.semi.round() > 0 ? '+' : ''}${r.semi.round()} st',
            if (r.loop) 'bucle A–B',
          ];
          return Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: InputChip(
              avatar: const Icon(Icons.piano_rounded, size: 18),
              label: Text('Ensayo: ${parts.join(' · ')}'),
              onPressed: () => showRehearsal(context, pb.song.value!),
              onDeleted: r.stopAll,
              deleteButtonTooltipMessage: 'Quitar ensayo',
            ),
          );
        },
      );

  /// «Cargando…» y similares: un renglón gris que desaparece solo.
  Widget _status() {
    return ValueListenableBuilder<String?>(
      valueListenable: pb.status,
      builder: (context, st, _) => AnimatedSize(
        duration: AppMotion.of(context, AppMotion.fast),
        child: st == null || st.isEmpty
            ? const SizedBox(width: double.infinity, height: 8)
            : Padding(
                padding: const EdgeInsets.fromLTRB(28, 8, 28, 0),
                child: Row(children: [
                  _PulseDot(color: context.palette.amber),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(st,
                        style: TextStyle(
                            fontSize: AppType.caption,
                            color: context.palette.textFaint)),
                  ),
                ]),
              ),
      ),
    );
  }

  /// Controles pequeños con la letra abierta.
  Widget _lyricsControls() {
    return ListenableBuilder(
      listenable: Listenable.merge([pb.playing, pb.loading, pb.index]),
      builder: (context, _) {
        final svc = PlaybackService.instance;
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              iconSize: 32,
              tooltip: 'Anterior',
              onPressed: svc.hasPrevious
                  ? () {
                      HapticFeedback.lightImpact();
                      svc.previous();
                    }
                  : null,
              icon: const Icon(Icons.skip_previous_rounded),
            ),
            const SizedBox(width: 12),
            IconButton.filled(
              iconSize: 32,
              // Mismo color que el play principal de cada estilo.
              style: IconButton.styleFrom(
                  backgroundColor: context.look.minimal
                      ? AppColors.text
                      : context.palette.redBtn,
                  foregroundColor: context.look.minimal
                      ? context.palette.bg
                      : Colors.white,
                  minimumSize: const Size(56, 56)),
              tooltip: pb.playing.value ? 'Pausar' : 'Reproducir',
              onPressed: () {
                HapticFeedback.mediumImpact();
                pb.playing.value ? svc.pause() : svc.play();
              },
              icon: Icon(pb.playing.value
                  ? Icons.pause_rounded
                  : Icons.play_arrow_rounded),
            ),
            const SizedBox(width: 12),
            IconButton(
              iconSize: 32,
              tooltip: 'Siguiente',
              onPressed: svc.hasNext
                  ? () {
                      HapticFeedback.lightImpact();
                      svc.next();
                    }
                  : null,
              icon: const Icon(Icons.skip_next_rounded),
            ),
            const SizedBox(width: 12),
            Flexible(
              child: TextButton.icon(
                style: TextButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    foregroundColor: context.palette.amber),
                onPressed: () => _rebuild(() => _lyrics = false),
                icon: const Icon(Icons.close_rounded, size: 18),
                label: const Text('Ocultar letra',
                    maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ),
          ],
        );
      },
    );
  }
}
