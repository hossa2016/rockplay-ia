import 'dart:async';
import '../../screens/offline_screen.dart';
import '../../services/download_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../screens/artist_screen.dart';
import '../../services/radar_service.dart';
import '../../services/artist_info_service.dart';
import 'package:flutter/services.dart';

import '../../models/song.dart';
import '../../services/playlist_service.dart';
import '../../widgets/add_to_playlist.dart';
import '../../widgets/cover_art.dart';
import '../../screens/stats_screen.dart';
import '../../widgets/undo.dart';
import '../../screens/song_list_screen.dart';
import '../../theme/app_theme.dart';
import '../../widgets/music_card.dart';
import '../../widgets/player_route.dart';
import '../../widgets/section_header.dart';
import '../../widgets/state_views.dart';
import '../../services/music_mode.dart';
import '../../widgets/app_button.dart';
import '../../screens/search_hub.dart';
import '../../services/import_service.dart';
import '../../widgets/progress_dialog.dart';
import '../../widgets/nav_signals.dart';
import '../../widgets/voice_input.dart';
import '../../services/app_log.dart';

import '../../core/providers.dart';
import 'library_viewmodel.dart';
import '../../widgets/dispose_with.dart';

part 'widgets/library_lists.dart';

/// Mi música. Solo dibuja: los datos vienen de [libraryDataProvider] y
/// las acciones y filtros de [LibraryViewModel].
class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  LibraryViewModel get _vm => ref.read(libraryViewModelProvider.notifier);

  /// Texto del buscador de cada pestaña (favoritos, historial).
  final Map<SongTab, TextEditingController> _qcs = {
    SongTab.favorites: TextEditingController(),
    SongTab.history: TextEditingController(),
  };

  /// Las entradas escalonadas solo la primera vez que se ve cada pestaña.
  final Set<SongTab> _shown = <SongTab>{};

  @override
  void dispose() {
    for (final c in _qcs.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _say(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(persist: false, content: Text(text)));
  }

  Future<void> _showOthers(List<Playlist> others) async {
    final general = ref.read(musicModeProvider) == MusicMode.general;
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
                  'Listas de ${LibraryLogic.otherModeName(general)}. «Traer» las muestra en los dos modos.',
                  style: TextStyle(color: AppColors.textDim, height: 1.4)),
            ),
            for (final p in others)
              ListTile(
                title: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text('${thousands(p.songs.length)} canciones'),
                trailing: TextButton(
                  onPressed: () async {
                    await _vm.bringOther(p);
                    if (ctx.mounted) Navigator.of(ctx).pop();
                  },
                  child: const Text('Traer'),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _unfavorite(Song s) async {
    final vm = _vm;
    await vm.toggleFavorite(s);
    if (!mounted) return;
    final m = ScaffoldMessenger.of(context);
    m.clearSnackBars();
    m.showSnackBar(SnackBar(
      duration: const Duration(seconds: 4),
      persist: false,
      content: const Text('Quitada de favoritos'),
      action: SnackBarAction(
        label: 'Deshacer',
        onPressed: () => vm.toggleFavorite(s),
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
    await _vm.clearHistory();
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(libraryDataProvider);
    final filters = ref.watch(libraryViewModelProvider);
    final d = data.value;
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
                    _list(data, d?.favorites ?? const [], SongTab.favorites,
                        filters.favorites),
                    _listsTab(d ?? const LibraryData()),
                    const _PhoneTab(),
                    _list(data, d?.history ?? const [], SongTab.history,
                        filters.history),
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
