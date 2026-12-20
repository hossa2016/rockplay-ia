part of '../assistant_screen.dart';

/// Burbujas, tarjetas de lista y avisos del asistente.
extension _AssistantWidgets on _AssistantScreenState {
  Widget _chip(String label, VoidCallback onTap) => Material(
        color: glassFill(context, context.palette.surfaceHigh),
        shape: StadiumBorder(side: BorderSide(color: glassEdge(context, context.palette.outline))),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: _busy ? null : onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Center(
                widthFactor: 1,
                child: Text(label,
                    style: const TextStyle(
                        fontSize: AppType.bodySm, fontWeight: FontWeight.w600)),
              ),
            ),
          ),
        ),
      );

  /// Aviso claro cuando la IA no respondió (cuota gratis agotada o error)
  /// y la lista salió con reglas simples.
  Widget _quotaBanner(ChatMsg m, String detail) {
    final limit = _vm.limitIn(detail);
    // Por minuto: la app reintenta sola en 60 s (ver _retryLater).
    final String text = switch (limit) {
      AiLimit.minute =>
        'La IA está ocupada (límite por minuto), así que usé reglas simples. Lo intento de nuevo solo en un minuto.',
      AiLimit.day => _vm.fromFriend
          ? 'Se acabó por hoy la cuota gratis de la clave que te compartieron (la usan varios teléfonos), así que usé reglas simples. Saca tu propia clave gratis de Gemini en Ajustes › Inteligencia artificial: toma 2 minutos.'
          : 'Se acabó tu cuota gratis de IA por hoy, así que usé reglas simples. Mañana vuelve a pensar con IA.',
      _ => detail.contains(AiFailure.slow)
          ? 'La IA tardó demasiado, así que usé reglas simples. Lo intento de nuevo solo en un minuto.'
          : 'La IA no respondió ahora, así que usé reglas simples.',
    };
    final canRetry = limit != AiLimit.day;
    // Una línea discreta bajo la lista (antes un recuadro ámbar grande): la
    // lista ya dice «Hecha sin IA».
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.sm, left: 2, right: 2),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(Icons.info_outline_rounded,
              color: context.palette.textDim, size: 15),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                text,
                style: TextStyle(
                    fontSize: AppType.caption,
                    height: 1.35,
                    color: context.palette.textDim),
              ),
              if (canRetry)
                TextButton.icon(
                  onPressed: _busy ? null : () => _retryAi(m),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Reintentar con IA'),
                ),
            ],
          ),
        ),
      ]),
    );
  }

  Future<void> _retryAi(ChatMsg m) async {
    final ok = await _vm.retryWithAi(m);
    if (!mounted) return;
    final mm = ScaffoldMessenger.of(context);
    mm.clearSnackBars();
    mm.showSnackBar(SnackBar(
        duration: const Duration(seconds: 3),
        content: Text(ok
            ? 'Listo: la IA armó la lista.'
            : 'La IA sigue sin responder. Intenta más tarde.')));
  }


  Widget _infoBanner(String text) => Container(
        margin: const EdgeInsets.only(top: AppSpace.sm),
        padding: const EdgeInsets.all(AppSpace.md),
        decoration: BoxDecoration(
          color: context.palette.amberTint,
          borderRadius: BorderRadius.circular(context.look.r(AppRadius.md)),
          border: Border.all(color: context.palette.amberLine),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.info_outline_rounded,
              color: context.palette.amber, size: 20),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Text(text,
                style: TextStyle(
                    fontSize: AppType.label,
                    height: 1.35,
                    color: context.palette.amber)),
          ),
        ]),
      );

  void _clearChat() {
    final old = _vm.clear();
    showUndo(context, 'Conversación borrada', () {
      if (mounted) _vm.restore(old);
    });
  }

  Widget _avatar(double size) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
            shape: BoxShape.circle, gradient: context.palette.accent),
        child: Icon(Icons.auto_awesome_rounded,
            color: Colors.white, size: size * 0.5),
      );

  Widget _bubble(ChatMsg m, bool last) {
    final r = m.result;
    final user = m.fromUser;
    final box = Container(
      constraints: const BoxConstraints(maxWidth: 300),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        // Rojo sólido (≥4,5:1 con texto blanco), sin degradado.
        // Cristal: tus mensajes en vidrio dorado, los del asistente en vidrio.
        color: user
            ? (glassOn(context)
                ? Swatch.amberWarm.withValues(alpha: 0.30)
                : context.palette.redBtn)
            : glassFill(context, context.palette.surface),
        border: user ? null : Border.all(color: glassEdge(context, context.palette.outline)),
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(context.look.r(AppRadius.lg)),
          topRight: Radius.circular(context.look.r(AppRadius.lg)),
          bottomLeft: Radius.circular(user ? context.look.r(AppRadius.lg) : AppRadius.xs),
          bottomRight: Radius.circular(user ? AppRadius.xs : context.look.r(AppRadius.lg)),
        ),
      ),
      child: Text(m.text,
          style: TextStyle(
              fontSize: AppType.body,
              height: 1.45,
              color: user ? Colors.white : AppColors.text)),
    );
    if (user) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Align(alignment: Alignment.centerRight, child: box),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _avatar(32),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Align(alignment: Alignment.centerLeft, child: box),
                if (r != null && r.songs.isNotEmpty) _playlistCard(r, () => _close(m)),
                // Por qué eligió cada canción (transparencia del asistente).
                if (r != null && r.why.isNotEmpty) _whyList(r),
                if (r != null && r.source == 'Reglas simples' && !_noKeys)
                  _quotaBanner(m, r.note ?? ''),
                // Si la lista salió con IA (aunque fuera con el segundo
                // servicio), no se habla de servicios: solo lo que le
                // importa al usuario (p. ej. lanzamientos no consultados).
                if (r != null && r.note != null && r.source != 'Reglas simples' &&
                    r.note!.toLowerCase().contains('lanzamiento'))
                  _infoBanner('No pude consultar los lanzamientos ahora.'),
                if (r != null && last && r.songs.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Dense(
                      max: 1.15,
                      child: Wrap(spacing: 8, runSpacing: 8, children: [
                        // Lista repetida del día: pedir una nueva (gasta IA).
                        if (_reused[r] != null)
                          _chip('Otra lista', () => _send(_reused[r]!, fresh: true)),
                        _chip('Ampliar a ${_vm.maxSongs}', () => _expand(r)),
                        for (final t in _vm.tweaks) _chip(t, () => _send(t)),
                      ]),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<List<Color>> get _grads => context.palette.cards;

  BoxDecoration _grad(int i) => BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: _grads[i % _grads.length],
        ),
      );

  Widget _whyList(AssistantResult r) {
    final rows = [
      for (final s in r.songs)
        if (r.why[AssistantResult.whyKey(s)] != null)
          (s, r.why[AssistantResult.whyKey(s)]!)
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: Text('Por qué elegí estas canciones',
            style: TextStyle(
                fontSize: AppType.label,
                fontWeight: FontWeight.w700,
                color: context.palette.textDim)),
        children: [
          for (final e in rows.take(20))
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text.rich(TextSpan(children: [
                  TextSpan(
                      text: '${e.$1.artist} – ${e.$1.title}: ',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  TextSpan(
                      text: e.$2, style: TextStyle(color: context.palette.textDim)),
                ])),
              ),
            ),
          if (rows.length > 20)
            Align(
              alignment: Alignment.centerLeft,
              child: Text('…y ${rows.length - 20} más.',
                  style: TextStyle(color: context.palette.textFaint)),
            ),
        ],
      ),
    );
  }

  Widget _mosaic(double size, List<Song> songs) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(context.look.r(AppRadius.md)),
      child: SizedBox(
        width: size,
        height: size,
        child: Column(children: [
          for (var r = 0; r < 2; r++)
            Expanded(
              child: Row(children: [
                for (var c = 0; c < 2; c++)
                  Expanded(
                    child: Container(
                        margin: EdgeInsets.only(
                            right: c == 0 ? 1 : 0, bottom: r == 0 ? 1 : 0),
                        decoration: _grad(r * 2 + c),
                        child: (r * 2 + c) < songs.length &&
                                songs[r * 2 + c].image.isNotEmpty
                            ? CoverArt(
                                url: songs[r * 2 + c].image,
                                radius: 0,
                                seed: songs[r * 2 + c].artist)
                            : null),
                  ),
              ]),
            ),
        ]),
      ),
    );
  }

  Widget _playlistCard(AssistantResult r, VoidCallback onClose) {
    // Letra a máx. 1,2×: con la escala 2× del chat el título se partía a
    // mitad de palabra («Descubrimie/nto»).
    return Dense(child: _playlistCardBody(r, onClose));
  }

  Widget _playlistCardBody(AssistantResult r, VoidCallback onClose) {
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: glassFill(context, context.palette.surface),
        border: Border.all(color: glassEdge(context, context.palette.outline)),
        borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            _mosaic(56, r.songs),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(r.title,
                      maxLines: 2,
                      softWrap: true,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: AppType.body, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 3),
                  Text('${thousands(r.songs.length)} canciones',
                      style: TextStyle(
                          color: context.palette.textDim, fontSize: AppType.caption)),
                  const SizedBox(height: 6),
                  // «Hecha con IA» / «Hecha sin IA»; al tocarla dice cuál.
                  Builder(builder: (context) {
                    final ai = r.source == 'Gemini' || r.source == 'Groq';
                    return InkWell(
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      onTap: () => ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(SnackBar(
                            content: Text(ai
                                ? 'Usé ${r.source}.'
                                : 'La IA no respondió; usé reglas simples.'))),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          color: glassFill(context, context.palette.surfaceHigh),
                          border: Border.all(
                              color: ai ? context.palette.amberLine : glassEdge(context, context.palette.outline)),
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          if (ai) ...[
                            Icon(Icons.auto_awesome_rounded,
                                size: 13, color: context.palette.amber),
                            const SizedBox(width: 4),
                          ],
                          Flexible(
                            child: Text(ai ? 'Hecha con IA' : 'Hecha sin IA',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontSize: AppType.caption,
                                    fontWeight: FontWeight.w700,
                                    color: ai
                                        ? context.palette.amber
                                        : context.palette.textDim)),
                          ),
                        ]),
                      ),
                    );
                  }),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Cerrar lista',
              onPressed: onClose,
              icon: Icon(Icons.close_rounded,
                  color: context.palette.textDim, size: 22),
            ),
          ]),
          const SizedBox(height: 8),
          for (var i = 0; i < r.songs.length && i < 3; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [
                SizedBox(
                  width: 40,
                  height: 40,
                  child: CoverArt(
                      url: r.songs[i].image,
                      radius: AppRadius.sm,
                      seed: r.songs[i].artist),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(r.songs[i].title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: AppType.bodySm)),
                        Text(r.songs[i].artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: context.palette.textDim, fontSize: AppType.caption)),
                      ]),
                ),
              ]),
            ),
          if (r.songs.length > 3)
            InkWell(
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => SongListScreen(
                        title: r.title,
                        subtitle: '${thousands(r.songs.length)} canciones',
                        songs: r.songs,
                        emptyMessage: 'Lista vacía.',
                      ))),
              child: Container(
                height: 48,
                alignment: Alignment.centerLeft,
                child: Text('Ver las ${r.songs.length - 3} restantes',
                    style: TextStyle(
                        color: context.palette.amber,
                        fontSize: AppType.label,
                        fontWeight: FontWeight.w700)),
              ),
            ),
          const SizedBox(height: 8),
          // Principal arriba a lo ancho; secundarios en dos columnas: con
          // letra grande nada queda cortado.
          Dense(
            max: 1.15,
            child: Column(children: [
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                      backgroundColor: context.palette.redBtn,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 48),
                      shape: const StadiumBorder()),
                  onPressed: () => playSongs(context, r.songs, 0, source: 'Asistente'),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Reproducir'),
                ),
              ),
              const SizedBox(height: 8),
              // Con letra grande no caben juntos: van uno debajo del otro.
              Builder(builder: (context) {
                final shuffleBtn = OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        side: BorderSide(color: glassEdge(context, context.palette.outline)),
                        shape: const StadiumBorder()),
                    onPressed: () {
                      final mix = List<Song>.of(r.songs)..shuffle();
                      playSongs(context, mix, 0, source: 'Asistente');
                    },
                    icon: const Icon(Icons.shuffle_rounded, size: 20),
                    label: const Text('Aleatorio',
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                  );
                final saveBtn = OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        side: BorderSide(color: glassEdge(context, context.palette.outline)),
                        shape: const StadiumBorder()),
                    onPressed: () => _save(r),
                    icon: const Icon(Icons.add_rounded, size: 20),
                    label: const Text('Guardar',
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                  );
                if (MediaQuery.textScalerOf(context).scale(10) > 13) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [shuffleBtn, const SizedBox(height: 8), saveBtn],
                  );
                }
                return Row(children: [
                  Expanded(child: shuffleBtn),
                  const SizedBox(width: 8),
                  Expanded(child: saveBtn),
                ]);
              }),
            ]),
          ),
        ],
      ),
    );
  }

  List<List<Object>> get _moodTiles => [
    ['Con energía', context.palette.cardFire],
    ['Melancólico', context.palette.cardGraphite],
    ['Para concentrarme', context.palette.cardSteel],
    ['De carretera', context.palette.cardRust],
    ['Quiero algo nuevo', context.palette.cardAmber],
    _vm.generalMode
        ? ['Para bailar', context.palette.cardBurgundy]
        : ['Para entrenar', context.palette.cardBurgundy],
  ];

  Widget _moodTile(List<Object> t) {
    final r = context.look.r(AppRadius.lg);
    // Cristal: tarjeta de vidrio con el color del ánimo en una esquina.
    if (glassOn(context)) {
      return GlassCardBox(
        radius: r,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(r),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: _busy ? null : () => _send(t[0] as String),
            child: Stack(children: [
              Positioned(
                right: -16,
                bottom: -16,
                child: Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(colors: t[1] as List<Color>),
                  ),
                ),
              ),
              Container(
                constraints: const BoxConstraints(minHeight: 64),
                alignment: Alignment.center,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Text(t[0] as String,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: AppType.body,
                        height: 1.1)),
              ),
            ]),
          ),
        ),
      );
    }
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: t[1] as List<Color>,
          ),
        ),
        child: InkWell(
          onTap: _busy ? null : () => _send(t[0] as String),
          child: Container(
            constraints: const BoxConstraints(minHeight: 64),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Text(t[0] as String,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontWeight: FontWeight.w800, fontSize: AppType.body, height: 1.1)),
          ),
        ),
      ),
    );
  }

  /// Cristal: «¿Qué suena hoy?» como la tarjeta de TU MIX en Inicio.
  Widget _glassHero(Widget child) => glassOn(context)
      ? GlassCardBox(
          radius: context.look.r(AppRadius.xl), hero: true, child: child)
      : child;

  Widget _welcome() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _glassHero(Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: glassOn(context)
              ? null
              : BoxDecoration(
                  gradient: context.palette.heroGradient,
                  borderRadius:
                      BorderRadius.circular(context.look.r(AppRadius.xl)),
                  border: Border.all(color: context.palette.borderAccent),
                ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('¿QUÉ SUENA HOY?', style: context.type.overlineOnAccent),
              const SizedBox(height: 6),
              Text(context.look.title('Cuéntame cómo estás\ny armo tu lista'),
                  style: context.type.oswald(20, height: 1.15)),
            ],
          ),
        )),
        const SizedBox(height: 16),
        const SectionTitle('Elige un ánimo',
            padding: EdgeInsets.fromLTRB(0, 0, 0, 10)),
        Dense(child: GridView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          // Alto según la letra (con letra grande la casilla crece).
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            mainAxisExtent: rowHeight(context, 64),
          ),
          children: [for (final t in _moodTiles) _moodTile(t)],
        )),
      ],
    );
  }
}
