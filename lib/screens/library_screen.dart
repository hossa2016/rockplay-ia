import 'dart:async';
import 'offline_screen.dart';
import '../services/download_service.dart';
import 'package:flutter/material.dart';
import 'artist_screen.dart';
import '../services/radar_service.dart';
import '../services/artist_info_service.dart';
import 'package:flutter/services.dart';

import '../models/song.dart';
import '../services/library_service.dart';
import '../services/playlist_service.dart';
import '../widgets/add_to_playlist.dart';
import '../widgets/cover_art.dart';
import 'stats_screen.dart';
import '../widgets/undo.dart';
import 'song_list_screen.dart';
import '../theme/app_theme.dart';
import '../widgets/music_card.dart';
import '../widgets/playback_ui.dart';
import '../widgets/player_route.dart';
import '../widgets/section_header.dart';
import '../widgets/state_views.dart';
import '../services/music_mode.dart';
import '../widgets/app_button.dart';
import 'search_hub.dart';
import '../services/import_service.dart';
import '../services/energy_sort.dart';
import '../widgets/progress_dialog.dart';
import '../services/prefs.dart';
import '../services/assistant_service.dart';
import '../widgets/nav_signals.dart';
import '../services/mix_service.dart';
import '../widgets/voice_input.dart';
import '../services/app_log.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  List<Song> _favs = [];
  List<Song> _hist = [];
  List<Playlist> _lists = [];
  Set<String> _pinned = <String>{};

  Future<void> _togglePin(Playlist p) async {
    final sp = await Prefs.get();
    final l = sp.getStringList(modeKey('pinned_lists_v1')) ?? <String>[];
    if (l.contains(p.id)) {
      l.remove(p.id);
    } else {
      l.add(p.id);
    }
    await sp.setStringList(modeKey('pinned_lists_v1'), l);
    await _load();
  }
  List<Playlist> _others = [];
  int _otherFavs = 0;
  bool _loading = true;
  // Búsqueda y orden propios de cada pestaña (0 favoritos, 1 historial):
  // lo que filtras en una no aparece filtrado en la otra.
  final List<String> _qs = ['', ''];
  final List<int> _sorts = [0, 0];
  final List<TextEditingController> _qcs = [
    TextEditingController(),
    TextEditingController(),
  ];
  /// Las entradas escalonadas solo la primera vez que se ve cada pestaña.
  final List<bool> _shown = [false, false];
  /// Buscador escondido tras la lupa (así la lista se ve antes).
  final List<bool> _searchOpen = [false, false];

  bool _failed = false;

  @override
  void initState() {
    super.initState();
    PlaybackUi.instance.libraryRevision.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    PlaybackUi.instance.libraryRevision.removeListener(_load);
    for (final c in _qcs) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _showOthers() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                  'Listas de ${MusicModeService.general ? 'Solo rock' : 'Todos los géneros'}. «Traer» las muestra en los dos modos.',
                  style: TextStyle(color: AppColors.textDim, height: 1.4)),
            ),
            for (final p in _others)
              ListTile(
                title: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text('${thousands(p.songs.length)} canciones'),
                trailing: TextButton(
                  onPressed: () async {
                    await PlaylistService.instance.setBoth(p.id, true);
                    if (ctx.mounted) Navigator.of(ctx).pop();
                    PlaybackUi.instance.bumpLibrary();
                  },
                  child: const Text('Traer'),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _load() async {
    try {
      final f = await LibraryService.instance.favorites();
      final h = await LibraryService.instance.history();
      final pl = await PlaylistService.instance.all();
      final ot = await PlaylistService.instance.others();
      final of = await LibraryService.instance.otherModeFavoritesCount();
      final pins =
          (await Prefs.get()).getStringList(modeKey('pinned_lists_v1')) ??
              const <String>[];
      if (!mounted) return;
      setState(() {
        _favs = f;
        _hist = h;
        _pinned = pins.toSet();
        // Fijadas arriba, en el orden en que se fijaron.
        _lists = [
          for (final id in pins)
            ...pl.where((p) => p.id == id),
          ...pl.where((p) => !_pinned.contains(p.id)),
        ];
        _others = ot;
        _otherFavs = of;
        _loading = false;
        _failed = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  Future<void> _unfavorite(Song s) async {
    try {
      await LibraryService.instance.toggleFavorite(s);
    } catch (e) { AppLog.w('library_screen', e); }
    PlaybackUi.instance.bumpLibrary();
    if (!mounted) return;
    final m = ScaffoldMessenger.of(context);
    m.clearSnackBars();
    m.showSnackBar(SnackBar(
      duration: const Duration(seconds: 4),
      persist: false,
      content: const Text('Quitada de favoritos'),
      action: SnackBarAction(
        label: 'Deshacer',
        onPressed: () async {
          try {
            await LibraryService.instance.toggleFavorite(s);
          } catch (e) { AppLog.w('library_screen', e); }
          PlaybackUi.instance.bumpLibrary();
        },
      ),
    ));
  }

  Future<void> _confirmClearHistory() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Borrar historial'),
        content: const Text(
            'Se borrarán todas las canciones que has escuchado. Tus favoritos no se tocan.'),
        actions: [
          TextButton(
              style: TextButton.styleFrom(foregroundColor: AppColors.textDim),
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancelar')),
          TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Borrar')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await LibraryService.instance.clearHistory();
    } catch (e) { AppLog.w('library_screen', e); }
    PlaybackUi.instance.bumpLibrary();
    if (mounted) unawaited(_load());
  }

  Widget _list(List<Song> songs, {required bool favorites}) {
    if (_loading) return const SkeletonList();
    if (_failed) {
      return StateMessage(
        icon: Icons.error_outline_rounded,
        title: 'No se pudo cargar',
        message: 'Hubo un problema al leer tu biblioteca.',
        actionLabel: 'Reintentar',
        onAction: _load,
        isError: true,
      );
    }
    if (songs.isEmpty) {
      final other = favorites ? _otherFavs : 0;
      final otherName =
          MusicModeService.general ? 'Solo rock' : 'Todos los géneros';
      return favorites
          ? StateMessage(
              icon: Icons.favorite_border_rounded,
              title: 'Aún no tienes favoritos',
              message: other > 0
                  ? 'Toca el corazón en el reproductor para guardar tus temas. Tienes $other en $otherName.'
                  : 'Toca el corazón en el reproductor para guardar tus temas.',
              // Si hay favoritas en el otro modo, se ofrece ir allá.
              actionLabel: other > 0 ? 'Ver en $otherName' : 'Buscar canciones',
              onAction: other > 0
                  ? () => MusicModeService.set(MusicModeService.general
                      ? MusicMode.rock
                      : MusicMode.general)
                  : () {
                      searchHubWantMode.value = 0; // segmento Canciones
                      mainTabWant.value = 1;
                    },
            )
          : const StateMessage(
              icon: Icons.history_rounded,
              title: 'Nada por aquí todavía',
              message: 'Lo que escuches aparecerá en tu historial.',
            );
    }
    final k = favorites ? 0 : 1;
    final animate = !_shown[k];
    if (animate) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _shown[k] = true);
    }
    final all = songs;
    final q = _qs[k].trim().toLowerCase();
    if (q.isNotEmpty) {
      songs = songs
          .where((x) =>
              x.title.toLowerCase().contains(q) ||
              x.artist.toLowerCase().contains(q))
          .toList();
    }
    if (_sorts[k] == 1) {
      songs = List<Song>.of(songs)
        ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    } else if (_sorts[k] == 2) {
      songs = List<Song>.of(songs)
        ..sort((a, b) => a.artist.toLowerCase().compareTo(b.artist.toLowerCase()));
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 16),
      itemCount: songs.length + 2,
      itemBuilder: (context, i) {
        if (i == 0) {
          // Una sola fila: Reproducir a la izquierda; lupa, orden y borrar
          // como íconos. El buscador solo aparece al tocar la lupa.
          const sortNames = ['Recientes', 'A–Z', 'Artista'];
          final searching = _searchOpen[k] || _qs[k].isNotEmpty;
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${thousands(songs.length)} ${songs.length == 1 ? 'canción' : 'canciones'}'
                  ' · ${sortNames[_sorts[k]]}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.textDim, fontSize: AppType.caption),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    // El botón ocupa el espacio libre: «Reproducir» no se
                    // parte en dos renglones («Repro/ducir»).
                    Expanded(
                      child: AppButton.primary(
                        label: 'Reproducir',
                        icon: Icons.play_arrow_rounded,
                        onPressed: songs.isEmpty
                            ? null
                            : () => playSongs(context, songs, 0,
                                source: favorites ? 'Favoritos' : 'Historial'),
                      ),
                    ),
                    const SizedBox(width: 4),
                    if (all.length > 6)
                      IconButton(
                        tooltip: 'Buscar en esta lista',
                        isSelected: searching,
                        icon: const Icon(Icons.search_rounded),
                        onPressed: () => setState(() {
                          _searchOpen[k] = !searching;
                          if (searching) {
                            _qcs[k].clear();
                            _qs[k] = '';
                          }
                        }),
                      ),
                    PopupMenuButton<int>(
                      tooltip: 'Ordenar',
                      icon: const Icon(Icons.sort_rounded),
                      initialValue: _sorts[k],
                      onSelected: (v) => setState(() => _sorts[k] = v),
                      itemBuilder: (_) => [
                        for (var j = 0; j < sortNames.length; j++)
                          CheckedPopupMenuItem(
                            value: j,
                            checked: _sorts[k] == j,
                            child: Text(sortNames[j]),
                          ),
                      ],
                    ),
                    if (!favorites)
                      // Borrar va dentro de un menú: así no se toca sin querer.
                      PopupMenuButton<int>(
                        tooltip: 'Más opciones',
                        icon: const Icon(Icons.more_vert_rounded),
                        onSelected: (_) => _confirmClearHistory(),
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 0,
                            child: ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.delete_outline_rounded),
                              title: Text('Borrar historial'),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
                if (searching) ...[
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: TextField(
                      controller: _qcs[k],
                      autofocus: _qs[k].isEmpty,
                      onChanged: (v) => setState(() => _qs[k] = v),
                      decoration: InputDecoration(
                        hintText: 'Buscar en esta lista',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: IconButton(
                          tooltip: 'Cerrar búsqueda',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => setState(() {
                            _qcs[k].clear();
                            _qs[k] = '';
                            _searchOpen[k] = false;
                          }),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          );
        }
        if (i == 1) return const SizedBox(height: 4);
        final idx = i - 2;
        final song = songs[idx];
        return FadeIn(
          order: idx,
          enabled: animate,
          child: MusicCard(
            song: song,
            onTap: () => playSongs(context, songs, idx, source: favorites ? 'Favoritos' : 'Historial'),
            trailing: favorites
                ? IconButton(
                    tooltip: 'Quitar de favoritos',
                    icon: Icon(Icons.favorite_rounded,
                        color: AppColors.redText),
                    onPressed: () => _unfavorite(song),
                  )
                : null,
          ),
        );
      },
    );
  }

  /// Borra la lista y ofrece «Deshacer».
  Future<void> _deleteList(Playlist p) async {
    final r = await PlaylistService.instance.delete(p.id);
    PlaybackUi.instance.bumpLibrary();
    if (r == null || !mounted) return;
    showUndo(context, 'Lista «${p.name}» borrada', () async {
      await PlaylistService.instance.restore(r.$1, r.$2);
      PlaybackUi.instance.bumpLibrary();
    });
  }

  Future<void> _importList() async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Importar lista'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
                'Pega el enlace de una lista pública de YouTube, o una canción por línea: «Artista - Canción». También sirve el CSV de TuneMyMusic (para traer listas de Spotify).',
                style: TextStyle(color: AppColors.textDim, fontSize: AppType.label)),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              minLines: 4,
              maxLines: 10,
              decoration: const InputDecoration(
                  hintText: 'https://youtube.com/playlist?list=…\nSoda Stereo - De música ligera'),
            ),
          ],
        ),
        actions: [
          TextButton(
              style: TextButton.styleFrom(foregroundColor: AppColors.textDim),
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Importar')),
        ],
      ),
    );
    final text = ctrl.text;
    // Se libera después de la animación de cierre del diálogo.
    WidgetsBinding.instance.addPostFrameCallback((_) => ctrl.dispose());
    if (ok != true || text.trim().isEmpty || !mounted) return;
    final m = ScaffoldMessenger.of(context);
    final (_, close) = showProgress(context,
        ImportService.isYoutube(text) ? 'Leyendo la lista de YouTube…' : 'Importando…');
    try {
      final (name, songs) = await ImportService.parse(text);
      close();
      if (songs.isEmpty) {
        m.showSnackBar(const SnackBar(
            content: Text('No encontré canciones en eso. Revisa el formato.')));
        return;
      }
      final p = await PlaylistService.instance.create(name);
      final n = await PlaylistService.instance.addMany(p.id, songs);
      PlaybackUi.instance.bumpLibrary();
      m.showSnackBar(SnackBar(content: Text('Lista «$name» con $n canciones.')));
    } catch (_) {
      close();
      m.showSnackBar(const SnackBar(
          content: Text('No se pudo importar (¿la lista es pública?).')));
    }
  }

  Future<void> _aiList() async {
    final c = TextEditingController();
    final t = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('¿Qué lista quieres?'),
        content: TextField(
          controller: c,
          autofocus: true,
          maxLines: 3,
          minLines: 1,
          decoration: InputDecoration(
              hintText: byMode('Ej: rock en español de los 90 para manejar', 'Ej: salsa de los 90 para manejar'),
              // También se puede decir en voz alta.
              suffixIcon: IconButton(
                tooltip: 'Decirlo por voz',
                icon: Icon(Icons.mic_rounded, color: AppColors.amber),
                onPressed: () async {
                  final t = await listenVoice(d,
                      hint: byMode('Ej: rock en español de los 90', 'Ej: salsa de los 90'));
                  if (t != null) c.text = t;
                },
              )),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(d, c.text.trim()),
              child: const Text('Crear')),
        ],
      ),
    );
    c.dispose();
    if (t == null || t.isEmpty || !mounted) return;
    // Se arma y se guarda sola. Sin clave de IA usa las reglas simples
    // (género, década, ánimo y artistas que nombres).
    final m = ScaffoldMessenger.of(context);
    // Se puede cancelar (la espera ya no es a ciegas).
    var cancelled = false;
    final nav = Navigator.of(context);
    unawaited(showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (d) => AlertDialog(
        content: const Row(children: [
          SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.5)),
          SizedBox(width: 16),
          Expanded(child: Text('Armando tu lista…')),
        ]),
        actions: [
          TextButton(
              onPressed: () {
                cancelled = true;
                Navigator.pop(d);
              },
              child: const Text('Cancelar')),
        ],
      ),
    ));
    void close() {
      if (!cancelled) nav.pop();
    }
    // Con tus gustos: los artistas que más escuchas guían la lista.
    var taste = '';
    try {
      final mine = (await MixService.personalArtists()).take(8).toList();
      if (mine.isNotEmpty) taste = ' Para guiarte, escucho mucho: ${mine.join(', ')}.';
    } catch (e) { AppLog.w('library_screen', e); }
    try {
      final r = await AssistantService.instance
          .ask('Arma una lista: $t.$taste', const []);
      if (cancelled) return;
      close();
      if (r.songs.isEmpty) {
        m.showSnackBar(const SnackBar(
            persist: false,
            content: Text('No encontré canciones para eso. Prueba con otras palabras.')));
        return;
      }
      final name = r.title.trim().isEmpty ? t : r.title.trim();
      final p = await PlaylistService.instance.create(name);
      int n;
      try {
        n = await PlaylistService.instance.addMany(p.id, r.songs);
      } catch (_) {
        // No queda una lista vacía si algo falló al guardar.
        await PlaylistService.instance.delete(p.id);
        rethrow;
      }
      PlaybackUi.instance.bumpLibrary();
      m.showSnackBar(SnackBar(
          persist: false,
          content: Text(r.source == 'Reglas simples'
              ? 'Lista «$name» con $n canciones (sin IA, con reglas simples).'
              : 'Lista «$name» con $n canciones.')));
    } catch (_) {
      if (cancelled) return;
      close();
      m.showSnackBar(const SnackBar(
          persist: false,
          content: Text('No pude armar la lista. Revisa tu conexión.')));
    }
  }

  Future<void> _newList() async {
    final name = await askPlaylistName(context);
    if (name == null || name.trim().isEmpty) return;
    await PlaylistService.instance.create(name);
    PlaybackUi.instance.bumpLibrary();
  }

  Widget _listsTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      children: [
        // Un solo botón: crear vacía, con IA o importar (antes 3 filas).
        ListTile(
          contentPadding: EdgeInsets.zero,
          minVerticalPadding: 8,
          leading: Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: AppColors.surfaceHigh,
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(color: AppColors.redText),
            ),
            child: Icon(Icons.add_rounded, color: AppColors.redText),
          ),
          title: const Text('Nueva lista',
              style: TextStyle(fontWeight: FontWeight.w700)),
          // Lista vacía con un toque; IA e importar a la derecha.
          onTap: _newList,
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
              tooltip: 'Crear con IA',
              icon: Icon(Icons.auto_awesome_rounded, color: AppColors.amber),
              onPressed: _aiList,
            ),
            IconButton(
              tooltip: 'Importar lista',
              icon: Icon(Icons.download_rounded, color: AppColors.textDim),
              onPressed: _importList,
            ),
          ]),
        ),
        // Mismo estilo de estado vacío que Favoritos e Historial.
        if (_lists.isEmpty && _others.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 24),
            child: StateMessage(
              icon: Icons.queue_music_rounded,
              title: DownloadService.instance.items.isEmpty
                  ? 'Aún no tienes listas'
                  : 'Aún no creas listas propias',
              message: 'Crea una arriba o guarda la que arme el asistente.',
              compact: true,
            ),
          ),
        // Las listas del otro modo no desaparecen: se ven y se pueden traer.
        if (_others.isNotEmpty)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.swap_horiz_rounded, color: AppColors.textDim),
            title: Text(
                'Tienes ${_others.length} ${_others.length == 1 ? 'lista' : 'listas'} en ${MusicModeService.general ? 'Solo rock' : 'Todos los géneros'}',
                style: TextStyle(color: AppColors.textDim)),
            trailing: Text('Ver ›',
                style: TextStyle(
                    color: AppColors.redText, fontWeight: FontWeight.w700)),
            onTap: _showOthers,
          ),
        for (final p in _lists)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: SizedBox(
              width: 52,
              height: 52,
              child: CoverArt(
                  url: p.songs.isEmpty ? '' : p.songs.first.image, radius: AppRadius.sm),
            ),
            title: Row(children: [
              if (_pinned.contains(p.id))
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Icon(Icons.push_pin_rounded,
                      size: 16, color: AppColors.amber),
                ),
              Expanded(
                child: Text(p.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            ]),
            subtitle: Text(
                '${thousands(p.songs.length)} canciones${p.inBoth ? ' · en los dos modos' : ''}',
                style: TextStyle(color: AppColors.textDim)),
            trailing: PopupMenuButton<String>(
              icon: Icon(Icons.more_vert_rounded,
                  color: AppColors.textDim),
              onSelected: (v) async {
                if (v == 'pin') {
                  await _togglePin(p);
                  return;
                }
                if (v == 'rename') {
                  final n = await askPlaylistName(context);
                  if (n == null || n.trim().isEmpty) return;
                  await PlaylistService.instance.rename(p.id, n);
                } else if (v == 'energy') {
                  final m = ScaffoldMessenger.of(context);
                  final (set, close) = showProgress(
                      context, 'Midiendo la energía de cada canción…');
                  final sorted = await EnergySort.sort(p.songs,
                      progress: (d, t) => set('Midiendo la energía… $d de $t'));
                  close();
                  if (sorted == null) {
                    m.showSnackBar(const SnackBar(
                        content: Text('No encontré el ritmo de suficientes canciones para ordenarla.')));
                    return;
                  }
                  await PlaylistService.instance.setOrder(p.id, sorted);
                  m.showSnackBar(const SnackBar(
                      content: Text('Lista ordenada: sube la energía y luego baja.')));
                } else if (v == 'both') {
                  await PlaylistService.instance.setBoth(p.id, !p.inBoth);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(p.inBoth
                            ? 'Ahora «${p.name}» solo se ve en este modo'
                            : 'Ahora «${p.name}» se ve en los dos modos')));
                  }
                } else {
                  await _deleteList(p);
                  return;
                }
                PlaybackUi.instance.bumpLibrary();
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                    value: 'pin',
                    child: Text(_pinned.contains(p.id)
                        ? 'Dejar de fijar'
                        : 'Fijar arriba')),
                const PopupMenuItem(value: 'rename', child: Text('Renombrar')),
                const PopupMenuItem(value: 'energy', child: Text('Ordenar por energía')),
                PopupMenuItem(
                    value: 'both',
                    child: Text(p.inBoth
                        ? 'Solo en este modo'
                        : 'Mostrar en los dos modos')),
                const PopupMenuItem(value: 'delete', child: Text('Borrar lista')),
              ],
            ),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => SongListScreen(
                title: p.name,
                subtitle: 'Tu lista',
                songs: p.songs,
                emptyMessage:
                    'Lista vacía. Guarda canciones desde el reproductor.',
                playlistId: p.id,
                onRemove: (s) async {
                  await PlaylistService.instance.removeSong(p.id, s);
                  PlaybackUi.instance.bumpLibrary();
                },
                onDeleteList: () async {
                  Navigator.of(context).pop();
                  await _deleteList(p);
                },
              ),
            )),
          ),
        // Al final: se usa poco.
        // Artistas que sigues: antes no había dónde verlos.
        FutureBuilder<List<String>>(
          future: RadarService.instance.followed(),
          builder: (context, snap) {
            final n = snap.data?.length ?? 0;
            if (n == 0) return const SizedBox.shrink();
            return ListTile(
              contentPadding: EdgeInsets.zero,
              minVerticalPadding: 8,
              leading: Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: AppColors.surfaceHigh,
                  borderRadius: BorderRadius.circular(AppLook.r(AppRadius.sm)),
                ),
                child: Icon(Icons.notifications_active_rounded,
                    color: AppColors.amber),
              ),
              title: Text('Artistas que sigues ($n)',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('Te aviso si anuncian concierto en Colombia',
                  style: TextStyle(color: AppColors.textDim)),
              onTap: () async {
                await Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => const FollowedArtistsScreen()));
                if (mounted) setState(() {});
              },
            );
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: _TabJump(child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PageHeader(
                title: 'Mi música',
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  // Solo íconos: el encabezado cabe en una línea.
                  // Con etiqueta: antes era solo un ícono y pasaba inadvertido.
                  TextButton.icon(
                    style: TextButton.styleFrom(foregroundColor: AppColors.amber),
                    icon: const Icon(Icons.insights_rounded),
                    label: const Text('Tus números'),
                    onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                            builder: (_) => const StatsScreen())),
                  ),
                  // Ajustes vive solo en Inicio (un solo lugar).
                ]),
              ),
              Container(
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppLook.r(AppRadius.lg)),
                  border: Border.all(color: AppColors.outline),
                ),
                child: Dense(child: TabBar(
                  dividerColor: Colors.transparent,
                  indicatorSize: TabBarIndicatorSize.tab,
                  indicator: BoxDecoration(
                    color: AppColors.redBtn,
                    borderRadius: BorderRadius.circular(AppLook.r(AppRadius.md)),
                  ),
                  labelColor: Colors.white,
                  unselectedLabelColor: AppColors.textDim,
                  // 13 sp para las 4: «Guardadas» ya no se ve más chica.
                  labelStyle: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 13),
                  unselectedLabelStyle: const TextStyle(
                      fontWeight: FontWeight.w600, fontSize: 13),
                  onTap: (_) => HapticFeedback.selectionClick(),
                  // 4 pestañas que caben en pantalla. «Guardadas» junta Mis
                  // MP3 y Descargadas (con un selector adentro).
                  labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                  // Con letra grande el texto se achica en vez de cortarse
                  // («Guardada»).
                  tabs: [
                    for (final t in const ['Favoritos', 'Listas', 'Guardadas', 'Historial'])
                      Tab(
                          height: 48,
                          child: Dense(
                            max: 1.0,
                            child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(t, maxLines: 1)),
                          )),
                  ],
                )),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: TabBarView(
                  children: [
                    _list(_favs, favorites: true),
                    _listsTab(),
                    const _PhoneTab(),
                    _list(_hist, favorites: false),
                  ],
                ),
              ),
            ],
          ),
        ),
      )),
    );
  }
}

/// Pide abrir una pestaña de Mi música desde fuera (0 favoritos, 1 listas,
/// 2 teléfono, 3 historial).
final ValueNotifier<int> libraryWantTab = ValueNotifier<int>(-1);

class _TabJump extends StatefulWidget {
  final Widget child;
  const _TabJump({required this.child});

  @override
  State<_TabJump> createState() => _TabJumpState();
}

class _TabJumpState extends State<_TabJump> {
  @override
  void initState() {
    super.initState();
    libraryWantTab.addListener(_jump);
    // La pestaña se construye al abrirla: atiende lo que se pidió antes.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _jump();
    });
  }

  void _jump() {
    final i = libraryWantTab.value;
    if (i < 0) return;
    libraryWantTab.value = -1;
    try {
      DefaultTabController.of(context).animateTo(i);
    } catch (e) { AppLog.w('library_screen', e); }
  }

  @override
  void dispose() {
    libraryWantTab.removeListener(_jump);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}


/// Artistas que sigues (avisos de concierto): verlos, abrirlos y dejar de
/// seguirlos sin entrar a cada uno.
class FollowedArtistsScreen extends StatefulWidget {
  const FollowedArtistsScreen({super.key});

  @override
  State<FollowedArtistsScreen> createState() => _FollowedArtistsScreenState();
}

class _FollowedArtistsScreenState extends State<FollowedArtistsScreen> {
  List<String> _l = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final l = await RadarService.instance.followed();
    if (mounted) {
      setState(() {
        _l = l;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const AppTitle('Artistas que sigues')),
      body: _loading
          ? const SkeletonList(count: 6)
          : _l.isEmpty
              ? const StateMessage(
                  icon: Icons.notifications_none_rounded,
                  title: 'No sigues a nadie todavía',
                  message:
                      'En la página de un artista toca la campana para que te avise de sus conciertos.',
                )
              : ListView(
                  children: [
                    for (final a in _l)
                      ListTile(
                        minVerticalPadding: 12,
                        // Foto del artista (círculo de 40 dp).
                        leading: FutureBuilder<ArtistInfo?>(
                          future: ArtistInfoService.instance.artist(a),
                          builder: (context, snap) {
                            final pic = snap.data?.picture ?? '';
                            return ClipOval(
                              child: pic.isEmpty
                                  ? Container(
                                      width: 40,
                                      height: 40,
                                      color: AppColors.surfaceHigh,
                                      child: Icon(Icons.person_rounded,
                                          size: 22, color: AppColors.textDim))
                                  : Image.network(pic,
                                      width: 40,
                                      height: 40,
                                      cacheWidth: 120,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => Container(
                                          width: 40,
                                          height: 40,
                                          color: AppColors.surfaceHigh)),
                            );
                          },
                        ),
                        title: Text(a,
                            style: const TextStyle(fontWeight: FontWeight.w700)),
                        onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                                builder: (_) => ArtistScreen(name: a))),
                        trailing: TextButton(
                          onPressed: () async {
                            await RadarService.instance.toggleFollow(a);
                            if (!context.mounted) return;
                            showUndo(context, 'Ya no sigues a $a', () async {
                              await RadarService.instance.toggleFollow(a);
                              await _load();
                            });
                            await _load();
                          },
                          child: const Text('Dejar de seguir'),
                        ),
                      ),
                  ],
                ),
    );
  }
}


/// Atrás del sistema en Mi música: si hay un artista o año abierto en la
/// pestaña Teléfono, lo cierra (y no se va a Inicio).
bool Function()? libraryBackHook;

/// Pestaña «Teléfono»: Mis MP3 | Descargadas, cada una con su total.
class _PhoneTab extends StatefulWidget {
  const _PhoneTab();
  @override
  State<_PhoneTab> createState() => _PhoneTabState();
}

class _PhoneTabState extends State<_PhoneTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  int _seg = 0;
  final Set<int> _seen = <int>{0};
  final _mp3Key = GlobalKey<OfflineScreenState>();
  final _webKey = GlobalKey<OfflineScreenState>();

  @override
  void initState() {
    super.initState();
    libraryBackHook = _back;
  }

  @override
  void dispose() {
    if (libraryBackHook == _back) libraryBackHook = null;
    super.dispose();
  }

  bool _back() {
    try {
      if (DefaultTabController.of(context).index != 2) return false;
    } catch (_) {
      return false;
    }
    final k = _seg == 0 ? _mp3Key : _webKey;
    return k.currentState?.handleBack() ?? false;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final dl = DownloadService.instance;
    return Column(children: [
      ValueListenableBuilder<int>(
        valueListenable: dl.revision,
        builder: (context, _, __) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
          child: Dense(
            child: SegmentedButton<int>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                    value: 0,
                    label: Text(
                        'Mis MP3 · ${thousands(dl.itemsOf(mp3: true).length)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis)),
                ButtonSegment(
                    value: 1,
                    label: Text(
                        'Descargadas · ${thousands(dl.itemsOf(mp3: false).length)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis)),
              ],
              selected: {_seg},
              onSelectionChanged: (v) => setState(() {
                _seg = v.first;
                _seen.add(_seg);
              }),
            ),
          ),
        ),
      ),
      Expanded(
        // Descargadas se arma la primera vez que se abre (no antes).
        child: IndexedStack(index: _seg, children: [
          OfflineScreen(key: _mp3Key, mp3: true, embedded: true),
          if (_seen.contains(1))
            OfflineScreen(key: _webKey, mp3: false, embedded: true)
          else
            const SizedBox.shrink(),
        ]),
      ),
    ]);
  }
}
