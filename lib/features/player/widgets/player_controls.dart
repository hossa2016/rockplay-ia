part of '../player_screen.dart';

/// Barra de progreso, botones de reproducción y controles.
extension _PlayerControls on _PlayerScreenState {
  Widget _progress() {
    return ListenableBuilder(
      listenable: Listenable.merge([pb.position, pb.duration, pb.playing]),
      builder: (context, _) {
        final total = (pb.duration.value ?? Duration.zero).inMilliseconds;
        final totalD = total > 0 ? total.toDouble() : 1.0;
        final posMs = pb.position.value.inMilliseconds.toDouble();
        final value = (_drag ?? posMs).clamp(0.0, totalD).toDouble();
        final shown = Duration(milliseconds: value.round());
        final remaining =
            Duration(milliseconds: total > 0 ? total - value.round() : 0);
        final minimal = context.look.minimal;
        final dragging = _drag != null;
        // Cristal: tubo de vidrio con líquido (sin punto salvo al arrastrar).
        final liquid = context.look.glass &&
            !AppMotion.reduced(context) &&
            !GlassCard.reduced;
        // Clásico y Amplificador: onda de Material 3 Expressive mientras
        // suena (se aplana en pausa o con «reducir movimiento»).
        final wavy = !liquid && !minimal;
        final wave = wavy && pb.playing.value && !AppMotion.reduced(context);
        // Firma de cada estilo en la barra: púa (Clásico), punto solo al
        // tocar y pista fina (Minimal), punto normal (Amplificador).
        final theme = SliderTheme.of(context).copyWith(
          activeTrackColor: minimal ? AppColors.text : _accent,
          inactiveTrackColor: minimal
              ? context.palette.outline
              : const Color.fromRGBO(255, 255, 255, 0.18),
          thumbColor: Colors.white,
          trackHeight: liquid ? _LiquidTrack.tube : (minimal ? 2 : 4),
          trackShape: liquid
              ? _LiquidTrack(_accent, posMs / 140)
              : wavy
                  ? _WavyTrack(wave ? 1 : 0, posMs / 160)
                  : null,
          thumbShape: liquid
              ? RoundSliderThumbShape(enabledThumbRadius: dragging ? 7 : 0)
              : minimal
              ? RoundSliderThumbShape(enabledThumbRadius: dragging ? 5 : 0)
              : context.look.classic
                  ? const _PickThumb()
                  : const RoundSliderThumbShape(enabledThumbRadius: 6),
        );
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            children: [
              LayoutBuilder(builder: (context, box) {
                final frac = total > 0 ? value / totalD : 0.0;
                final x = 24 + (box.maxWidth - 48) * frac;
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    SliderTheme(
                      data: theme,
                      child: Slider(
                        value: total > 0 ? value : 0.0,
                        min: 0.0,
                        max: totalD,
                        // TalkBack dice «1:42 de 3:58», no un porcentaje.
                        semanticFormatterCallback: (v) =>
                            '${_PlayerScreenState._fmt(Duration(milliseconds: v.round()))} de '
                            '${_PlayerScreenState._fmt(Duration(milliseconds: totalD.round()))}',
                        onChanged: total > 0
                            ? (v) {
                                // Un «clic» cada 10 s al arrastrar.
                                final t = v ~/ 10000;
                                if (t != _dragTick) {
                                  _dragTick = t;
                                  HapticFeedback.selectionClick();
                                }
                                _rebuild(() => _drag = v);
                              }
                            : null,
                        onChangeEnd: (v) {
                          _pc
                              .seek(Duration(milliseconds: v.round()));
                          _dragTick = -1;
                          _rebuild(() => _drag = null);
                        },
                      ),
                    ),
                    // Globo con el tiempo mientras arrastras.
                    if (dragging)
                      Positioned(
                        left: (x - 30).clamp(0.0, box.maxWidth - 60),
                        top: -30,
                        child: IgnorePointer(
                          child: Container(
                            width: 60,
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: context.palette.surfaceHigh,
                              borderRadius:
                                  BorderRadius.circular(AppRadius.sm),
                            ),
                            child: Text(_PlayerScreenState._fmt(shown),
                                style: context.type.oswald(14)),
                          ),
                        ),
                      ),
                  ],
                );
              }),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(_PlayerScreenState._fmt(shown), style: _timeStyle(context)),
                    // Antes de que cargue: la duración conocida de la
                    // canción (Deezer o la lista), no «--:--».
                    Text(
                        total > 0
                            ? '-${_PlayerScreenState._fmt(remaining)}'
                            : ((pb.song.value?.durationMs ?? 0) > 0
                                ? _PlayerScreenState._fmt(Duration(
                                    milliseconds: pb.song.value!.durationMs))
                                : '--:--'),
                        style: _timeStyle(context)),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  static TextStyle _timeStyle(BuildContext context) => TextStyle(
    fontSize: AppType.caption,
    color: context.palette.textDim,
    fontWeight: FontWeight.w500,
    fontFeatures: [ui.FontFeature.tabularFigures()],
  );

  Widget _controls(BuildContext context, Song song) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: ListenableBuilder(
        listenable: Listenable.merge([pb.playing, pb.loading, pb.index, pb.queue]),
        builder: (context, _) {
          final svc = _pc;
          final loading = pb.loading.value;
          final playing = pb.playing.value;
          final minimal = context.look.minimal;
          final side = minimal ? context.palette.textFaint : context.palette.textDim;
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                iconSize: minimal ? 24 : 26,
                tooltip: 'Aleatorio',
                color: side,
                icon: const Icon(Icons.shuffle_rounded),
                onPressed: () {
                  HapticFeedback.selectionClick();
                  svc.queueShuffle();
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(SnackBar(
                        content: const Text('Mezclé lo que sigue'),
                        duration: const Duration(seconds: 4),
                        action: SnackBarAction(
                            label: 'Deshacer', onPressed: svc.queueUnshuffle)));
                },
              ),
              IconButton(
                iconSize: minimal ? 40 : 44,
                color: Colors.white,
                disabledColor: context.palette.textFaint,
                tooltip: 'Anterior',
                icon: const Icon(Icons.skip_previous_rounded),
                onPressed: svc.hasPrevious
                    ? () {
                        HapticFeedback.lightImpact();
                        svc.previous();
                      }
                    : null,
              ),
              Pressable(child: _playButton(svc, loading, playing)),
              IconButton(
                iconSize: minimal ? 40 : 44,
                color: Colors.white,
                disabledColor: context.palette.textFaint,
                tooltip: 'Siguiente',
                icon: const Icon(Icons.skip_next_rounded),
                onPressed: svc.hasNext
                    ? () {
                        HapticFeedback.lightImpact();
                        svc.next();
                      }
                    : null,
              ),
              ValueListenableBuilder<int>(
                valueListenable: pb.repeat,
                builder: (context, rep, _) {
                  final on = rep != 0;
                  // Minimal: activo = blanco con un punto (no por color).
                  final c = on
                      ? (minimal ? AppColors.text : context.palette.amber)
                      : side;
                  return IconButton(
                    iconSize: minimal ? 24 : 26,
                    tooltip: rep == 0
                        ? 'Repetir: no'
                        : rep == 1
                            ? 'Repetir lista'
                            : 'Repetir una',
                    color: c,
                    icon: Column(mainAxisSize: MainAxisSize.min, children: [
                      Icon(rep == 2
                          ? Icons.repeat_one_rounded
                          : Icons.repeat_rounded),
                      if (minimal && on)
                        Container(
                          margin: const EdgeInsets.only(top: 2),
                          width: 4,
                          height: 4,
                          decoration: BoxDecoration(
                              shape: BoxShape.circle, color: AppColors.text),
                        ),
                    ]),
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      svc.setRepeat((rep + 1) % 3);
                    },
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _playButton(PlayerController svc, bool loading, bool playing) {
    final minimal = context.look.minimal;
    // El color de la carátula va solo aquí, oscurecido para que el ícono
    // blanco se lea (≥3:1).
    final hsl = HSLColor.fromColor(_accent);
    final base = hsl.withLightness(math.min(hsl.lightness, 0.45)).toColor();
    final dark = hsl.withLightness(0.30).toColor();
    final size = minimal ? 72.0 : 76.0;
    final iconColor = minimal ? context.palette.bg : Colors.white;
    // Material 3 Expressive: redondo en pausa y cuadrado redondeado
    // mientras suena, con un pequeño rebote.
    final radius = BorderRadius.circular(playing ? size * 0.32 : size / 2);
    return AnimatedContainer(
      duration: AppMotion.of(context, AppMotion.slow),
      curve: AppMotion.reduced(context) ? Curves.linear : Curves.easeOutBack,
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: radius,
        color: minimal ? AppColors.text : null,
        gradient: minimal
            ? null
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: context.look.glow ? [base, dark] : [base, base],
              ),
        boxShadow: context.look.glow
            ? [
                BoxShadow(
                  color: base.withValues(alpha: 0.45),
                  blurRadius: 28,
                  offset: const Offset(0, 10),
                ),
              ]
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: radius),
        clipBehavior: Clip.antiAlias,
        child: Semantics(
          button: true,
          label: playing ? 'Pausar' : 'Reproducir',
          child: InkWell(
          customBorder: RoundedRectangleBorder(borderRadius: radius),
          onTap: () {
            HapticFeedback.mediumImpact();
            playing ? svc.pause() : svc.play();
          },
          child: Center(
            child: AnimatedSwitcher(
              duration: AppMotion.of(context, AppMotion.fast),
              transitionBuilder: (c, a) => ScaleTransition(
                  scale: a,
                  child: RotationTransition(
                      turns: Tween<double>(begin: -0.12, end: 0).animate(a),
                      child: c)),
              child: loading
                  ? SizedBox(
                      key: const ValueKey<String>('load'),
                      width: 30,
                      height: 30,
                      child: CircularProgressIndicator(
                        strokeWidth: minimal ? 2 : 3,
                        color: iconColor,
                      ),
                    )
                  : context.look.glass && !AppMotion.reduced(context)
                      // Cristal: el símbolo se funde de play a pausa.
                      ? MeltPlayIcon(
                          key: const ValueKey<String>('melt'),
                          playing: playing,
                          size: 44,
                          color: iconColor,
                        )
                      : Icon(
                          playing
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          key: ValueKey<bool>(playing),
                          size: minimal ? 36 : 44,
                          color: iconColor,
                        ),
            ),
          ),
        ),
        ),
      ),
    );
  }
}
