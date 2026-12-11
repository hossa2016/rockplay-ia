part of '../player_screen.dart';

extension _PlayerCards on _PlayerScreenState {
  Widget _errorBanner() {
    return ValueListenableBuilder<String?>(
      valueListenable: pb.error,
      builder: (context, err, _) {
        if (err == null || err.isEmpty) return const SizedBox.shrink();
        if (err.startsWith('Se detuvo: varias')) return _stoppedCard();
        final song = pb.song.value;
        // Cada aviso con el botón que le corresponde, y ninguno más.
        final skipped = err.startsWith('Omitimos');
        // El video de la canción que FALLÓ (no la que suena ahora).
        final failedId = pb.errorVideo.value;
        final blocked = err.contains('no se puede reproducir aquí') &&
            failedId != null &&
            song != null &&
            !song.isRadio;
        final quiet = context.look.minimal;
        final fg = quiet ? AppColors.text : context.palette.amber;
        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 10, 24, 0),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
            decoration: BoxDecoration(
              color: quiet ? context.palette.surface : context.palette.amberTint,
              borderRadius: BorderRadius.circular(context.look.r(AppRadius.md)),
              border: Border.all(
                  color: quiet ? context.palette.outline : context.palette.amberLine),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.info_outline_rounded,
                        color: context.palette.amber, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        err,
                        style: TextStyle(
                          color: fg,
                          fontSize: AppType.label,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ],
                ),
                if (skipped || blocked)
                  Wrap(spacing: 8, children: [
                    if (skipped)
                      TextButton(
                          onPressed: _showSkipped,
                          child: const Text('Ver cuáles')),
                    if (blocked)
                      TextButton(
                        onPressed: () => launchUrl(
                            Uri.parse(
                                'https://www.youtube.com/watch?v=$failedId'),
                            mode: LaunchMode.externalApplication),
                        child: const Text('Abrir en YouTube'),
                      ),
                  ]),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _stoppedCard() {
    final last = SkipLog.entries.take(4).toList();
    String name(String e) {
      final a = e.indexOf('«');
      final b = e.indexOf('»');
      return (a >= 0 && b > a) ? e.substring(a + 1, b) : e;
    }

    final song = pb.song.value;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: context.palette.amberTint,
          borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
          border:
              Border.all(color: context.palette.amberLine),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(
                child: Text('LA MÚSICA SE DETUVO',
                    style: TextStyle(
                        color: context.palette.amber,
                        fontSize: AppType.caption,
                        letterSpacing: 1.5,
                        fontWeight: FontWeight.w800)),
              ),
              SizedBox(
                width: 48,
                height: 48,
                child: IconButton(
                  padding: EdgeInsets.zero,
                  tooltip: 'Cerrar aviso',
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () => pb.error.value = null,
                ),
              ),
            ]),
            const SizedBox(height: 6),
            const Text(
                'Las últimas canciones no se pueden reproducir en apps porque '
                'YouTube las bloquea. No es un problema de tu teléfono ni de '
                'tu internet.',
                style: TextStyle(fontSize: AppType.label, height: 1.35)),
            const SizedBox(height: 8),
            for (final e in last)
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 36),
                child: Row(children: [
                  Expanded(
                    child: Text(name(e),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: AppType.bodySm, fontWeight: FontWeight.w700)),
                  ),
                  Text('Bloqueada',
                      style: TextStyle(
                          color: context.palette.amber,
                          fontSize: AppType.caption,
                          fontWeight: FontWeight.w700)),
                ]),
              ),
            const SizedBox(height: 4),
            Wrap(spacing: 8, children: [
              FilledButton(
                style:
                    FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: () {
                  pb.error.value = null;
                  Navigator.of(context).maybePop();
                },
                child: const Text('Seguir con otro artista'),
              ),
              TextButton(
                  onPressed: _showSkipped, child: const Text('Ver cuáles')),
              if (song != null &&
                  (pb.errorVideo.value ?? song.videoId).isNotEmpty &&
                  !song.isRadio)
                TextButton(
                  onPressed: () => launchUrl(
                      Uri.parse(
                          'https://www.youtube.com/watch?v=${pb.errorVideo.value ?? song.videoId}'),
                      mode: LaunchMode.externalApplication),
                  child: const Text('Abrir en YouTube'),
                ),
            ]),
          ],
        ),
      ),
    );
  }
}
