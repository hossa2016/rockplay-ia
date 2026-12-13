part of '../player_screen.dart';

/// Portada, disco, gesto para cambiar de canción y controles extra.
extension _PlayerCover on _PlayerScreenState {
  /// Acciones de abajo: tres a la vista (añadir, letra, cola). Tocar, voz y
  /// dormir están en el menú ⋮ (antes eran 6 botones). En la radio, que no
  /// tiene letra ni cola, se ven voz y dormir.
  Widget _extraControls(BuildContext context, Song song) {
    Widget btn(IconData icon, String label, VoidCallback onTap,
        {bool on = false}) {
      // Encendido: el color de la carátula (el mismo del botón de play).
      final c = on
          ? (context.look.minimal ? AppColors.text : _accent)
          : (context.look.minimal ? context.palette.textFaint : context.palette.textDim);
      // Flexible: con letra grande o «Dormir 25 min» la etiqueta se encoge
      // en vez de cortarse («A una li…»).
      return Expanded(
        child: Semantics(
          button: true,
          label: label,
          child: InkWell(
            borderRadius: BorderRadius.circular(context.look.r(AppRadius.md)),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
                child: ExcludeSemantics(child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: context.look.minimal ? 22 : 24, color: c),
                    const SizedBox(height: 4),
                    // Nunca se parte una palabra («Añadi-r»): cada renglón
                    // (máx. 2, cortando entre palabras) se encoge si no cabe.
                    for (final line in _PlayerScreenState._labelLines(label))
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(line,
                            maxLines: 1,
                            softWrap: false,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                fontSize: AppType.caption,
                                fontWeight: FontWeight.w600,
                                height: 1.1,
                                color: c)),
                      ),
                  ],
                )),
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: ListenableBuilder(
        listenable: Listenable.merge([pb.sleepLabel, DjVoice.instance.on]),
        builder: (context, _) => Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            if (!song.isRadio) ...[
              btn(Icons.playlist_add_rounded, 'Añadir',
                  () => showAddToPlaylist(context, song)),
              btn(_lyrics ? Icons.lyrics_rounded : Icons.lyrics_outlined,
                  'Letra', () => _rebuild(() => _lyrics = !_lyrics),
                  on: _lyrics),
              btn(Icons.queue_music_rounded, 'Cola', () => _showQueue(context)),
            ],
            if (song.isRadio) ...[
              // El locutor se enciende aquí mismo (antes solo en Ajustes).
              btn(
                  DjVoice.instance.on.value
                      ? Icons.record_voice_over_rounded
                      : Icons.voice_over_off_rounded,
                  'Voz',
                  () => DjVoice.instance.set(!DjVoice.instance.on.value),
                  on: DjVoice.instance.on.value),
              btn(Icons.bedtime_outlined,
                  pb.sleepLabel.value == null ? 'Dormir' : pb.sleepLabel.value!,
                  _sleepSheet,
                  on: pb.sleepLabel.value != null),
            ],
          ],
        ),
      ),
    );
  }

  Widget _noCover(Song song) {
    return Container(
      padding: const EdgeInsets.all(22),
      alignment: Alignment.bottomLeft,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [context.palette.redDeep, context.palette.surfaceWarm, context.palette.surface],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('SIN PORTADA',
              style: TextStyle(
                  fontSize: AppType.caption,
                  letterSpacing: 2,
                  fontWeight: FontWeight.w700,
                  color: context.palette.amber)),
          const SizedBox(height: 6),
          Text(song.artist.toUpperCase(),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: AppType.display, fontFamily: context.type.head, fontVariations: [FontVariation('wght', 700)], fontWeight: FontWeight.w700, height: 1.0)),
        ],
      ),
    );
  }

  Widget _cover(Song song) {
    return LayoutBuilder(builder: (context, box) {
      final art = _art;
      // Siempre cuadrada: sin portada real, se recorta el centro del video
      // (sin las bandas negras de las miniaturas de YouTube).
      final square = art.isNotEmpty;
      // Sin las barras falsas, la portada usa todo el ancho útil (≈334 dp).
      final w = math.max(160.0, math.min(box.maxWidth - 56, box.maxHeight - 12));
      final fallback = song.image;
      final thumb = square
          ? art
          : (fallback.isNotEmpty || song.videoId.isEmpty
              ? fallback
              : 'https://i.ytimg.com/vi/${song.videoId}/hqdefault.jpg');
      if (_PlayerScreenState._showVideo) {
        // 16:9 exacto y a todo el ancho: antes el alto mínimo de 200 dp
        // dejaba franjas negras arriba y abajo.
        // Bajo el video queda el botón de pantalla completa (fuera del
        // video: encima de él no se vería).
        final vw = math.max(
            200.0, math.min(box.maxWidth - 16, (box.maxHeight - 56) * 16 / 9));
        final vh = vw * 9 / 16;
        return Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(
              key: _slotKey,
              width: vw,
              height: vh,
              // Mientras el video aparece se ve la miniatura (antes un
              // recuadro negro que parecía que no funcionaba).
              child: ColoredBox(
                color: Colors.black,
                child: thumb.isEmpty
                    ? null
                    : Opacity(
                        opacity: 0.6,
                        child: CoverArt(url: thumb, radius: 0, seed: song.artist),
                      ),
              ),
            ),
            if (!song.isRadio)
              TextButton.icon(
                onPressed: _enterFullscreen,
                icon: const Icon(Icons.fullscreen_rounded),
                label: const Text('Pantalla completa'),
              ),
          ]),
        );
      }
      final radius = context.look.r(context.look.minimal ? 16 : AppRadius.md);
      return _swipeable(
        Center(
          child: AnimatedScale(
            // Quieta mientras suena; al pausar baja un poco (como Apple Music).
            scale: pb.playing.value || _reduced ? 1.0 : 0.94,
            duration: AppMotion.of(context, AppMotion.base),
            curve: Curves.easeOutCubic,
            child: Hero(
              tag: kNowPlayingHero,
              child: Container(
                width: w,
                height: w,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(radius),
                  border: context.look.minimal
                      ? Border.all(color: context.palette.outline)
                      : null,
                  boxShadow: context.look.minimal
                      ? null
                      : const [
                          BoxShadow(
                              color: Color.fromRGBO(0, 0, 0, 0.45),
                              blurRadius: 24,
                              offset: Offset(0, 12)),
                        ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(radius),
                  child: Transform.scale(
                    scale: square ? 1.0 : 1.34,
                    child: thumb.isEmpty
                        ? _noCover(song)
                        : SavedImage(
                            thumb,
                            error: fallback.isEmpty || fallback == thumb
                                ? _noCover(song)
                                : SavedImage(fallback, error: _noCover(song)),
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    });
  }

  /// Confirma el deslizamiento: la portada sale por un lado, cambia la
  /// canción y la nueva entra por el otro (antes rebotaba al centro).
  Future<void> _commitSwipe(bool toNext) async {
    final svc = PlaybackService.instance;
    final radio = pb.song.value?.isRadio ?? false;
    // Sin a dónde ir: vuelve al centro y dice por qué (antes no pasaba nada).
    if (!radio && (toNext ? !svc.hasNext : !svc.hasPrevious)) {
      await swipeStep(context, toNext ? 1 : -1);
      if (!mounted) return;
      unawaited(HapticFeedback.heavyImpact());
      _rebuild(() {
        _swipeAnim = true;
        _swipe = 0;
      });
      return;
    }
    final w = MediaQuery.sizeOf(context).width;
    _rebuild(() {
      _swipeAnim = true;
      _swipe = toNext ? -w : w;
    });
    await Future<void>.delayed(const Duration(milliseconds: 170));
    if (!mounted) return;
    // Canción siguiente/anterior, o emisora guardada siguiente/anterior.
    final ok = await swipeStep(context, toNext ? 1 : -1);
    if (!mounted) return;
    if (!ok) {
      _rebuild(() {
        _swipeAnim = true;
        _swipe = 0;
      });
      return;
    }
    _rebuild(() {
      _swipeAnim = false;
      _swipe = toNext ? w * 0.6 : -w * 0.6;
    });
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    _rebuild(() {
      _swipeAnim = true;
      _swipe = 0;
    });
  }

  /// Deslizar la portada (o el disco) a los lados cambia de canción.
  Widget _swipeable(Widget child) {
    // TalkBack: deslizar la carátula también como acciones.
    return Semantics(
      customSemanticsActions: {
        const CustomSemanticsAction(label: 'Siguiente canción'):
            PlaybackService.instance.next,
        const CustomSemanticsAction(label: 'Canción anterior'):
            PlaybackService.instance.previous,
      },
      child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: (_) => _swipeAnim = false,
      onHorizontalDragUpdate: (d) => _rebuild(() => _swipe += d.delta.dx),
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (_swipe < -70 || v < -400) {
          _commitSwipe(true);
        } else if (_swipe > 70 || v > 400) {
          _commitSwipe(false);
        } else {
          _rebuild(() {
            _swipeAnim = true;
            _swipe = 0;
          });
        }
      },
      onHorizontalDragCancel: () => _rebuild(() {
        _swipeAnim = true;
        _swipe = 0;
      }),
      child: AnimatedContainer(
        duration: _swipeAnim
            ? AppMotion.of(context, const Duration(milliseconds: 170))
            : Duration.zero,
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(_swipe, 0, 0),
        child: Opacity(
          opacity: (1 - _swipe.abs() / 500).clamp(0.3, 1.0),
          child: child,
        ),
      ),
    ));
  }

  Widget _visual(Song song) {
    if (!_disc || _PlayerScreenState._showVideo) return _cover(song);
    return LayoutBuilder(builder: (context, box) {
      // Amplificador: debajo va el vúmetro (su «firma»).
      final vu = context.look.amp ? 64.0 : 0.0;
      final disc = math.max(
          120.0, math.min(box.maxWidth - 64, box.maxHeight - 16 - vu));
      return _swipeable(Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              RotationTransition(
                turns: _spin,
                child: SizedBox(
                  width: disc,
                  height: disc,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          // Negro del estilo (no azulado sobre el marrón).
                          color: Color.lerp(Colors.black, context.palette.bg, 0.6),
                          boxShadow: context.look.glow
                              ? [
                                  BoxShadow(
                                    color: context.palette.red.withValues(alpha: 0.35),
                                    blurRadius: 40,
                                  ),
                                ]
                              : const [
                                  BoxShadow(
                                      color: Color.fromRGBO(0, 0, 0, 0.5),
                                      blurRadius: 24),
                                ],
                        ),
                      ),
                      CustomPaint(
                        size: Size.square(disc),
                        painter: _GroovesPainter(),
                      ),
                      CoverArt(
                        url: _art.isNotEmpty ? _art : song.image,
                        size: disc * 0.46,
                        radius: disc * 0.23,
                        shadow: false,
                      ),
                      Container(
                        width: disc * 0.05,
                        height: disc * 0.05,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: context.palette.bg,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // Brazo dorado (solo Amplificador); no gira con el disco.
              if (context.look.amp)
                IgnorePointer(
                  child: CustomPaint(
                    size: Size.square(disc),
                    painter: TonearmPainter(context.palette.amber),
                  ),
                ),
            ],
          ),
          if (context.look.amp) ...[
            const SizedBox(height: 12),
            VuMeter(on: pb.playing.value),
          ],
        ],
      ));
    });
  }
}
