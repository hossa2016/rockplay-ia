part of '../home_screen.dart';

extension _HomeHeader on _HomeTabState {
  /// Cabecera que se encoge al hacer scroll: frase grande + última portada.
  Widget _sliverHeader(BuildContext context, bool scrolled) {
    // Cabecera fija y baja: más música a la vista (se quitaron la frase
    // grande y la carátula girada).
    // Se esconde al bajar y vuelve al subir: más música a la vista.
    return SliverAppBar(
      pinned: false,
      floating: true,
      snap: true,
      automaticallyImplyLeading: false,
      // Cristal: sin franja oscura arriba del todo (se ve el color de
      // fondo); al volver a aparecer con la lista bajada, fondo casi opaco
      // para que el título no quede encima de las tarjetas.
      backgroundColor: context.look.glass && !scrolled
          ? Colors.transparent
          : context.palette.bg,
      surfaceTintColor: Colors.transparent,
      toolbarHeight: 72,
      titleSpacing: 16,
      // Arriba: logo y marca (tocar cambia de modo). Abajo, aparte y
      // legible, el saludo (ya no es parte del botón).
      title: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            button: true,
            label: 'Cambiar modo de música',
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadius.pill),
              onTap: _quickMode,
              // 48 dp de alto: fácil de tocar.
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                // Destino del vuelo final de la animación de inicio.
                KeyedSubtree(
                    key: introLogoTarget, child: const PickLogo(size: 26)),
                const SizedBox(width: 8),
                ValueListenableBuilder<String>(
                    valueListenable: _hx(context).brand,
                    builder: (context, b, _) => Text(_hx(context).general ? b : 'ROCKPLAY',
                        style: context.type.oswald(20, height: 1.1))),
                Icon(Icons.expand_more_rounded,
                    size: 20, color: context.palette.textDim),
              ]),
              ),
            ),
          ),
          ValueListenableBuilder<String>(
            valueListenable: _hx(context).userName,
            builder: (context, _, __) => Text(
              _greeting(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: AppType.label,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textBody),
            ),
          ),
        ],
      ),
      actions: [
        IconButton(
          tooltip: 'Ajustes',
          icon: const Icon(Icons.settings_rounded),
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => const SettingsHubScreen())),
        ),
        const SizedBox(width: 4),
      ],
    );
  }

  Future<void> _quickMode() async {
    final m = await showScrollSheet<MusicMode>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final o in const [MusicMode.rock, MusicMode.general])
            ListTile(
              minTileHeight: 56,
              leading: Icon(o == MusicMode.rock
                  ? Icons.bolt_rounded
                  : Icons.graphic_eq_rounded),
              title: Text(o == MusicMode.rock
                  ? 'Solo rock'
                  : 'Todos los géneros'),
              // Dice qué cambia: nombre, color, géneros, radio y asistente.
              subtitle: Text(o == MusicMode.rock
                  ? 'RockPlay en rojo: géneros, radio y asistente solo de rock. La música que suena no se detiene.'
                  : 'Pulso en morado: pop, salsa, reguetón y más, con su propia radio y asistente. La música que suena no se detiene.'),
              trailing: _hx(context).mode.value == o
                  ? Icon(Icons.check_rounded, color: context.palette.amber)
                  : null,
              onTap: () => Navigator.pop(c, o),
            ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    final hx = _hx(context);
    if (m != null && m != hx.mode.value) {
      await hx.setMode(m);
    }
  }
}
