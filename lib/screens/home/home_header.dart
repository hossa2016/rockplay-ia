part of '../home_screen.dart';

extension _HomeHeader on _HomeTabState {
  /// Cabecera que se encoge al hacer scroll: frase grande + última portada.
  Widget _sliverHeader(BuildContext context) {
    // Cabecera fija y baja: más música a la vista (se quitaron la frase
    // grande y la carátula girada).
    return SliverAppBar(
      pinned: true,
      automaticallyImplyLeading: false,
      backgroundColor: AppColors.bg,
      surfaceTintColor: Colors.transparent,
      toolbarHeight: 64,
      titleSpacing: 16,
      // Tocar el logo cambia de modo al instante (antes: Ajustes › Modo).
      title: Semantics(
        button: true,
        label: 'Cambiar modo de música',
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          onTap: _quickMode,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const PickLogo(size: 28),
              const SizedBox(width: 10),
              // Marca y saludo en la misma cabecera (antes el saludo
              // ocupaba su propia franja).
              Flexible(
                child: ValueListenableBuilder<String>(
                  valueListenable: PulsoPrefs.userName,
                  builder: (context, _, __) => Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ValueListenableBuilder<String>(
                          valueListenable: PulsoPrefs.brand,
                          builder: (context, b, _) => Text(
                              byMode('ROCKPLAY', b),
                              style: AppType.oswald(20, height: 1.1))),
                      Text(
                        AppLook.uppercaseTitles
                            ? _greeting().toUpperCase()
                            : _greeting(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.overline.copyWith(fontSize: 10),
                      ),
                    ],
                  ),
                ),
              ),
              Icon(Icons.expand_more_rounded,
                  size: 20, color: AppColors.textDim),
            ]),
          ),
        ),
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
    final m = await showModalBottomSheet<MusicMode>(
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
              subtitle: const Text('La música que suena no se detiene'),
              trailing: MusicModeService.mode.value == o
                  ? Icon(Icons.check_rounded, color: AppColors.amber)
                  : null,
              onTap: () => Navigator.pop(c, o),
            ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (m != null && m != MusicModeService.mode.value) {
      await MusicModeService.set(m);
    }
  }
}
