part of '../settings_hub_screen.dart';

/// Selectores y diálogos de Ajustes (estilo, tamaños, filtros, emisora, fundido).
extension _SettingsPickers on _SettingsHubScreenState {
  Future<void> _pickStyle() async {
    final cur = AppStyleService.style.value;
    final picked = await showModalBottomSheet<AppStyle>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
         child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
                child: Text('Estilo', style: context.type.oswald(AppType.title)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 14),
                child: Text(
                    'Así se ve cada uno. La música sigue sonando al cambiarlo.',
                    style: TextStyle(
                        fontSize: AppType.label, color: context.palette.textDim)),
              ),
              // 2 × 2: vistas previas más grandes y legibles que 4 en fila.
              for (final pair in const [
                [AppStyle.clasico, AppStyle.amplificador],
                [AppStyle.minimal, AppStyle.cristal],
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final st in pair)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: _StylePreview(
                              style: st,
                              selected: st == cur,
                              onTap: () => Navigator.pop(ctx, st),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(AppStyleService.describe(cur),
                    style: TextStyle(
                        fontSize: AppType.label, color: context.palette.textDim)),
              ),
              StatefulBuilder(
                builder: (ctx, set) => Column(children: [
                  SwitchListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                    title: const Text('Animación de inicio'),
                    subtitle: Text('La primera vez que abres la app cada día.',
                        style: TextStyle(
                            color: context.palette.textDim, fontSize: AppType.caption)),
                    value: IntroDay.enabled,
                    onChanged: (v) async {
                      await IntroDay.setEnabled(v);
                      set(() {});
                    },
                  ),
                  if (cur == AppStyle.cristal)
                    SwitchListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                      title: const Text('Reducir transparencia'),
                      subtitle: Text(
                          AppStyleService.lowEnd
                              ? 'Este teléfono ya usa el vidrio liviano para cuidar la batería.'
                              : 'Vidrio sin desenfoque y fondo quieto: más contraste y menos batería.',
                          style: TextStyle(
                              color: context.palette.textDim, fontSize: AppType.caption)),
                      value: AppStyleService.reduceGlass.value,
                      onChanged: (v) async {
                        await AppStyleService.setReduceGlass(v);
                        set(() {});
                      },
                    ),
                ]),
              ),
            ],
          ),
         ),
        ),
      ),
    );
    if (picked == null || picked == cur) return;
    await AppStyleService.set(picked);
  }

  /// Caja de ícono común (la misma de cada fila de Ajustes).
  Widget _iconBox(IconData icon) => Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: context.palette.surfaceHigh,
          borderRadius: BorderRadius.circular(context.look.r(AppRadius.md)),
        ),
        child: Icon(icon, size: 22),
      );

  /// Fila con interruptor, alineada con las demás filas.
  Widget _switchRow(IconData icon, String title, String subtitle, bool value,
      ValueChanged<bool> onChanged) {
    return Semantics(
      toggled: value,
      label: title,
      child: InkWell(
        onTap: () => onChanged(!value),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(children: [
              _iconBox(icon),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: TextStyle(
                            fontSize: AppType.body, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(subtitle,
                        style: TextStyle(
                            fontSize: AppType.label, color: context.palette.textDim)),
                  ],
                ),
              ),
              Switch(value: value, onChanged: onChanged),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _group(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
        child: Text(t,
            style: TextStyle(
                fontSize: AppType.caption,
                letterSpacing: 1.5,
                fontWeight: FontWeight.w700,
                color: context.palette.amber)),
      );

  Widget _box(List<Widget> rows) => Container(
        decoration: BoxDecoration(
          color: context.palette.surface,
          borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
          border: Border.all(color: context.palette.outline),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) Divider(height: 1, color: context.palette.outline),
            rows[i],
          ],
        ]),
      );

  Widget _row(IconData icon, String title, String value, VoidCallback onTap,
      {String? badge, String? tip}) {
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 64),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: context.palette.surfaceHigh,
                borderRadius: BorderRadius.circular(context.look.r(AppRadius.md)),
              ),
              child: Icon(icon, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          fontSize: AppType.body, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(value,
                      style: TextStyle(
                          fontSize: AppType.label, color: context.palette.textDim)),
                  if (tip != null && HelpSettings.showTips.value) ...[
                    const SizedBox(height: 4),
                    Text(tip,
                        style: TextStyle(
                            fontSize: AppType.caption,
                            height: 1.3,
                            color: context.palette.textFaint)),
                  ],
                ],
              ),
            ),
            if (badge != null)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Text(badge,
                    style: TextStyle(
                        color: context.palette.amber,
                        fontWeight: FontWeight.w800)),
              ),
            Icon(Icons.chevron_right_rounded,
                color: context.palette.textDim),
          ]),
        ),
      ),
    );
  }

  Widget _chips(List<int> opts, int cur, void Function(int) on) => Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final n in opts)
            ChoiceChip(
              label: Text('$n'),
              selected: cur == n,
              onSelected: (_) => on(n),
            ),
        ],
      );

  void _pickListSize() {
    showDialog<void>(
      context: context,
      builder: (c) => StatefulBuilder(builder: (c, set) {
        final ai = AiSettings.instance;
        return AlertDialog(
          title: const Text('Canciones por lista'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                  'Máximo de canciones que trae el asistente. Menos canciones = respuesta más rápida y menos gasto de tu cuota gratis.',
                  style: TextStyle(color: context.palette.textDim, fontSize: AppType.caption)),
              const SizedBox(height: 12),
              _chips(AiSettings.maxOptions, ai.maxSongs, (n) {
                set(() => ai.maxSongs = n);
                ai.save();
              }),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('Listo')),
          ],
        );
      }),
    ).then((_) => _load());
  }

  void _pickMixSize() {
    showDialog<void>(
      context: context,
      builder: (c) => StatefulBuilder(builder: (c, set) {
        final ds = DataSaver.instance;
        return AlertDialog(
          title: const Text('Tamaño de los mixes'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    'Aplica a Tu mix, los mixes por género y el Mix de artista. Menos = carga más rápida y menos datos.',
                    style:
                        TextStyle(color: context.palette.textDim, fontSize: AppType.caption)),
                const SizedBox(height: 12),
                const Text('Canciones (máximo)',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                _chips(DataSaver.mixSongOptions, ds.mixSongs, (n) {
                  set(() => ds.mixSongs = n);
                  ds.save();
                }),
                const SizedBox(height: 12),
                const Text('Artistas (máximo)',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                _chips(DataSaver.mixArtistOptions, ds.mixArtists, (n) {
                  set(() => ds.mixArtists = n);
                  ds.save();
                }),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('Listo')),
          ],
        );
      }),
    ).then((_) => _load());
  }

  void _showSkipped() => showSkippedDialog(context).then((_) => _load());

  /// «Filtros»: artistas bloqueados y canciones que no sonaron, juntos.
  void _showFilters() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.palette.surface,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 18, 20, 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Filtros',
                  style: TextStyle(
                      fontSize: AppType.titleSm, fontWeight: FontWeight.w800)),
            ),
          ),
          ListTile(
            minVerticalPadding: 12,
            leading: const Icon(Icons.block_rounded),
            title: const Text('Bloqueados y en descanso'),
            subtitle: Text(
                '${BlockService.instance.names.length} artistas, ${BlockService.instance.songs.length} canciones y ${BlockService.instance.rested.length} en descanso',
                style: TextStyle(color: context.palette.textDim)),
            onTap: () {
              Navigator.pop(c);
              _showBlocked();
            },
          ),
          ListTile(
            minVerticalPadding: 12,
            leading: const Icon(Icons.bug_report_outlined),
            title: const Text('Versiones reemplazadas'),
            subtitle: Text(
                '${BadVideos.ids.length} que YouTube no deja reproducir',
                style: TextStyle(color: context.palette.textDim)),
            onTap: () {
              Navigator.pop(c);
              _showSkipped();
            },
          ),
          const SizedBox(height: 8),
        ]),
      ),
    );
  }

  Future<void> _pickStation() async {
    final dj = DjVoice.instance;
    final ctrl = TextEditingController(text: dj.station.value);
    var every = dj.every.value;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => DisposeWith([ctrl], child: StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: const Text('Tu emisora'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: ctrl,
              maxLength: 30,
              decoration: const InputDecoration(
                  labelText: 'Nombre', hintText: 'Ej.: Radio Garaje'),
            ),
            const SizedBox(height: 8),
            const Align(
                alignment: Alignment.centerLeft,
                child: Text('El locutor habla cada…')),
            const SizedBox(height: 6),
            Wrap(spacing: 8, children: [
              for (final n in DjVoice.everyOptions)
                ChoiceChip(
                  label: Text('$n canciones'),
                  selected: every == n,
                  onSelected: (_) => set(() => every = n),
                ),
            ]),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Guardar')),
          ],
        ),
      )),
    );
    if (ok == true) {
      await dj.setStation(ctrl.text);
      await dj.setEvery(every);
    }
  }

  Future<void> _pickFade() async {
    final v = await showDialog<int>(
      context: context,
      builder: (c) => SimpleDialog(
        title: const Text('Paso entre canciones'),
        children: [
          for (var i = 0; i < FadePrefs.labels.length; i++)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(c, i),
              child: Row(children: [
                Icon(
                    FadePrefs.mode.value == i
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_off_rounded,
                    color: FadePrefs.mode.value == i
                        ? context.palette.amber
                        : context.palette.textDim),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(const [
                    'Sin transición (corte directo)',
                    'Suave (2 segundos)',
                    'Larga (6 segundos)'
                  ][i]),
                ),
              ]),
            ),
        ],
      ),
    );
    if (v != null) await FadePrefs.set(v);
  }

  void _showBlocked() {
    showDialog<void>(
      context: context,
      builder: (c) => StatefulBuilder(builder: (c, set) {
        final names = BlockService.instance.names;
        final songs = BlockService.instance.songs;
        final rest = BlockService.instance.rested;
        return AlertDialog(
          title: const Text('Bloqueados y en descanso'),
          content: SizedBox(
            width: double.maxFinite,
            child: names.isEmpty && songs.isEmpty && rest.isEmpty
                ? const Text('No has bloqueado ni puesto a descansar ninguna canción.')
                : ListView(shrinkWrap: true, children: [
                    // «No me gusta › Descansar 30 días»: vuelven solas.
                    if (rest.isNotEmpty) ...[
                      Text('EN DESCANSO',
                          style: TextStyle(
                              fontSize: AppType.caption,
                              fontWeight: FontWeight.w800,
                              color: context.palette.amber)),
                      for (final r in rest)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(r.$2),
                          subtitle: Text(
                              'Vuelve el ${r.$3.day}/${r.$3.month}',
                              style: TextStyle(color: context.palette.textDim)),
                          trailing: TextButton(
                            onPressed: () async {
                              await BlockService.instance.unrestKey(r.$1);
                              set(() {});
                            },
                            child: const Text('Quitar'),
                          ),
                        ),
                      const SizedBox(height: 12),
                    ],
                    if (names.isNotEmpty)
                      Text('ARTISTAS',
                          style: TextStyle(
                              fontSize: AppType.caption,
                              fontWeight: FontWeight.w800,
                              color: context.palette.amber)),
                    for (final n in names)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(n),
                        trailing: TextButton(
                          onPressed: () async {
                            await BlockService.instance.remove(n);
                            set(() {});
                          },
                          child: const Text('Desbloquear'),
                        ),
                      ),
                    if (songs.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text('CANCIONES',
                          style: TextStyle(
                              fontSize: AppType.caption,
                              fontWeight: FontWeight.w800,
                              color: context.palette.amber)),
                      for (final n in songs)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(n),
                          trailing: TextButton(
                            onPressed: () async {
                              await BlockService.instance.removeSong(n);
                              set(() {});
                            },
                            child: const Text('Desbloquear'),
                          ),
                        ),
                    ],
                  ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('Cerrar')),
          ],
        );
      }),
    ).then((_) => _load());
  }
}
