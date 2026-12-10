import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:quick_actions/quick_actions.dart';

import '../../services/concert_service.dart';
import '../../services/stats_service.dart';
import '../concerts/concerts_screen.dart';

import '../../models/song.dart';
import '../../services/artist_info_service.dart';
import '../../services/block_service.dart';
import '../../services/text_norm.dart';
import '../../services/mix_service.dart';
import '../../screens/song_list_screen.dart';
import '../../services/day_part.dart';
import '../../services/music_mode.dart';
import '../../theme/app_theme.dart';
import '../../widgets/cover_art.dart';
import '../../widgets/mini_player.dart';
import '../../widgets/music_card.dart';
import '../../widgets/playback_ui.dart';
import '../../widgets/player_route.dart';
import '../../widgets/rock_decor.dart';
import '../../widgets/section_header.dart';
import '../../widgets/state_views.dart';
import '../../screens/artist_screen.dart';
import '../../screens/assistant_screen.dart';
import '../search/search_screen.dart';
import '../../screens/alarm_ring_screen.dart';
import '../../services/alarm_service.dart';
import '../../widgets/concerts_card.dart';
import '../../widgets/pressable.dart';
import '../library/library_screen.dart';
import '../../screens/search_hub.dart';
import '../../services/help_settings.dart';
import '../../screens/onboarding_screen.dart';
import '../../screens/settings_hub_screen.dart';
import '../../services/data_saver.dart';
import '../../services/radio_service.dart';
import '../../screens/radio_screen.dart';
import '../../widgets/nav_signals.dart';
import '../../widgets/liquid_glass.dart';
import '../../widgets/liquid_intro.dart';
import '../../services/intro_day.dart';
import '../../screens/seed_bands_screen.dart';
import '../../screens/hubs_screen.dart';
import '../../services/pocket_mode.dart';
import '../../screens/pogo_screen.dart';
import '../../services/radar_service.dart';
import '../../screens/prep_screen.dart';
import '../../screens/flyers_screen.dart';
import '../../widgets/live_for_you.dart';
import '../../services/backup_service.dart';
import '../../services/local_scene.dart';
import '../../services/release_watch.dart';
import '../../services/download_service.dart';
import '../../services/recent_sources.dart';
import 'dart:async';
import 'package:home_widget/home_widget.dart';
import '../../widgets/recognize_sheet.dart';
import '../../screens/dj_screen.dart';
import '../../services/app_log.dart';
import 'home_viewmodel.dart';

part 'widgets/home_widgets.dart';
part 'widgets/home_sections.dart';
part 'widgets/home_header.dart';
part 'widgets/home_discover.dart';
part 'widgets/home_rows.dart';

/// Contenedor principal: pestañas + mini-reproductor sobre la navegación.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  /// Pestaña abierta: se conserva al cambiar de estilo (la app se rearma).
  static int lastTab = 0;
  int _tab = lastTab;
  bool _ringOpen = false;

  /// Si hay una alarma sonando, abre su pantalla (al abrir o volver a la app).
  /// Tocaron un aviso de hábito: abre la previa del concierto o el buzón.
  Future<void> _onRoute() async {
    final r = AlarmService.instance.routeRequest.value;
    if (r == null || !mounted) return;
    AlarmService.instance.routeRequest.value = null;
    final nav = Navigator.of(context);
    if (r == 'go:pocket-back') {
      await PocketMode.instance.restore();
    } else if (r == 'go:pogo') {
      await nav.push(MaterialPageRoute<void>(builder: (_) => const PogoScreen()));
    } else if (r == 'go:flyers') {
      await nav.push(MaterialPageRoute<void>(builder: (_) => const FlyersScreen()));
    } else if (r.startsWith('go:prep:')) {
      final parts = r.substring(8).split('|');
      final band = parts.first;
      Concert? c;
      try {
        for (final m in await RadarService.instance.matches()) {
          final d = m.$1.date;
          if (m.$1.band.toLowerCase() == band.toLowerCase() &&
              d != null &&
              (parts.length < 2 || d.toIso8601String().startsWith(parts[1]))) {
            c = m.$1;
            break;
          }
        }
      } catch (e) { AppLog.w('home_screen', e); }
      if (!mounted) return;
      await nav.push(MaterialPageRoute<void>(
          builder: (_) => PrepScreen(band: band, concert: c)));
    }
  }

  Future<void> _checkAlarm() async {
    if (_ringOpen) return;
    _ringOpen = true;
    final id = await AlarmService.instance.dueAlarm();
    final a = id == null ? null : await AlarmService.instance.byId(id);
    if (a == null || !mounted || AlarmService.instance.ringingId == id) {
      // Sin alarma sonando: nada de mostrarse sobre la pantalla de bloqueo.
      if (AlarmService.instance.ringingId == null) {
        unawaited(AlarmService.overLock(false));
      }
      _ringOpen = false;
      return;
    }
    IntroDay.skip();
    await Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute<void>(
            fullscreenDialog: true,
            builder: (_) => AlarmRingScreen(alarm: a)));
    _ringOpen = false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkAlarm();
    // Guarda las escuchas pendientes al salir de la app.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      StatsService.instance.flush();
    }

  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AlarmService.instance.ringRequest.removeListener(_checkAlarm);
    AlarmService.instance.routeRequest.removeListener(_onRoute);
    mainTabWant.removeListener(_onTabWant);
    _widgetSub?.cancel();
    super.dispose();
  }

  /// Atajos al mantener pulsado el ícono de la app.
  void _setupShortcuts() {
    try {
      const qa = QuickActions();
      qa.initialize((type) {
        IntroDay.skip();
        if (!mounted) return;
        if (type == 'mix') {
          _go(0);
          homeWantAction.value = 'mix';
        } else if (type == 'radio') {
          _go(1);
          searchHubWantMode.value = 2;
        } else if (type == 'asistente') {
          _go(3);
        }
      });
      qa.setShortcutItems(const [
        ShortcutItem(type: 'mix', localizedTitle: 'Tu mix'),
        ShortcutItem(type: 'radio', localizedTitle: 'Radio en vivo'),
        ShortcutItem(type: 'asistente', localizedTitle: 'Asistente'),
      ]);
    } catch (e) { AppLog.w('home_screen', e); }
  }

  StreamSubscription<Uri?>? _widgetSub;
  static bool _widgetLaunchHandled = false;

  /// Botones del widget de la pantalla del celular.
  Future<void> _onWidget(Uri? u) async {
    if (u == null || !mounted) return;
    IntroDay.skip();
    switch (u.host) {
      case 'mix':
        _go(0);
        homeWantAction.value = 'mixnow'; // suena directo
      case 'radio':
        final st = await RadioService.instance.last();
        if (!mounted) return;
        if (st != null) {
          playStation(context, st);
        } else {
          _go(1);
          searchHubWantMode.value = 2;
        }
      case 'reconocer':
        // La abre el widget u otra app: espera el toque antes de grabar.
        final q = await showRecognizeSheet(context, autoStart: false);
        if (q == null || !mounted) return;
        _go(1);
        searchHubWantMode.value = 0;
        searchWantQuery.value = q;
    }
  }

  @override
  void initState() {
    super.initState();
    _setupShortcuts();
    try {
      // Solo una vez por arranque: la pantalla se recrea al cambiar de
      // modo y no debe repetir la acción del widget.
      if (!_widgetLaunchHandled) {
        _widgetLaunchHandled = true;
        HomeWidget.initiallyLaunchedFromHomeWidget().then(_onWidget);
      }
      _widgetSub = HomeWidget.widgetClicked.listen(_onWidget);
    } catch (e) { AppLog.w('home_screen', e); }
    WidgetsBinding.instance.addObserver(this);
    AlarmService.instance.ringRequest.addListener(_checkAlarm);
    AlarmService.instance.routeRequest.addListener(_onRoute);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onRoute());
    mainTabWant.addListener(_onTabWant);
    HelpSettings.load();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _checkAlarm();
      if (_ringOpen || !mounted) return;
      final seen = await HelpSettings.onboardingSeen();
      if (!seen && mounted) {
        await Navigator.of(context).push(MaterialPageRoute<void>(
            fullscreenDialog: true,
            builder: (_) => const OnboardingScreen()));
        // Primer uso: se piden las bandas para que Tu mix funcione ya.
        if (mounted &&
            (await MixService.seedArtists()).isEmpty &&
            (await MixService.personalArtists()).isEmpty &&
            mounted) {
          await SeedBandsScreen.open(context);
        }
      }
    });
  }

  void _onTabWant() {
    final t = mainTabWant.value;
    if (t < 0 || !mounted) return;
    mainTabWant.value = -1;
    _go(t);
  }

  void _go(int i) {
    HapticFeedback.selectionClick();
    ScaffoldMessenger.of(context).clearSnackBars();
    setState(() => _tab = lastTab = i);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        // En Mi música › Teléfono, primero se cierra el artista o año.
        if (_tab == 2 && (libraryBackHook?.call() ?? false)) return;
        _go(0);
      },
      child: _glassShell(Scaffold(
        // Cristal: fondo transparente para que se vea el color en movimiento.
        backgroundColor: AppLook.glass ? Colors.transparent : null,
        // Cristal: Inicio se desliza por detrás de la barra y el mini
        // reproductor (el vidrio desenfoca el contenido de verdad). Las
        // demás pestañas guardan su margen para no tapar nada.
        extendBody: AppLook.glass,
        body: IndexedStack(
          index: _tab,
          children: [
            // Las pestañas ocultas no animan (IndexedStack no apaga sus
            // tickers: las barras de «sonando» obligaban a dibujar 60–120
            // cuadros por segundo aunque no se vieran) y se construyen la
            // primera vez que se abren.
            _tabBox(0, () => _HomeTab(onNavigate: _go)),
            _tabBox(1, () => _inset(const SearchHub())),
            _tabBox(2, () => _inset(const LibraryScreen())),
            _tabBox(3, () => _inset(const AssistantScreen())),
          ],
        ),
        bottomNavigationBar: _navShade(Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const MiniPlayer(),
            if (AppLook.glass) _glassNav() else Container(
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(color: AppColors.navLine, width: 1),
                ),
              ),
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Dense(child: NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: _go,
              labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home_rounded),
                  label: 'Inicio',
                ),
                NavigationDestination(
                  icon: Icon(Icons.search_rounded),
                  selectedIcon: Icon(Icons.search_rounded),
                  label: 'Buscar',
                ),
                NavigationDestination(
                  icon: Icon(Icons.library_music_outlined),
                  selectedIcon: Icon(Icons.library_music_rounded),
                  label: 'Mi música',
                ),
                NavigationDestination(
                  icon: Icon(Icons.auto_awesome_outlined),
                  selectedIcon: Icon(Icons.auto_awesome_rounded),
                  label: 'Asistente',
                ),
              ],
            ))),
            ),
          ],
        )),
      )),
    );
  }

  final Set<int> _built = <int>{};

  Widget _tabBox(int i, Widget Function() make) {
    if (i == _tab) _built.add(i);
    if (!_built.contains(i)) return const SizedBox.shrink();
    return TickerMode(enabled: i == _tab, child: make());
  }

  /// Cristal: sombra de fondo detrás del mini reproductor y la barra, para
  /// que el contenido que pasa por detrás (y por el hueco entre ambos) no
  /// se lea a través del vidrio.
  Widget _navShade(Widget bar) {
    if (!AppLook.glass) return bar;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppColors.bg.withValues(alpha: 0),
            AppColors.bg.withValues(alpha: 0.9),
            AppColors.bg,
          ],
          // Opaco abajo: los títulos ya no se transparentan bajo la barra.
          stops: const [0, 0.2, 0.45],
        ),
      ),
      child: bar,
    );
  }

  /// Con la barra encima (Cristal), estas pestañas reservan su espacio.
  Widget _inset(Widget tab) {
    if (!AppLook.glass) return tab;
    return Builder(builder: (c) {
      final b = MediaQuery.paddingOf(c).bottom;
      return Padding(
        padding: EdgeInsets.only(bottom: b),
        child: MediaQuery.removePadding(
            context: c, removeBottom: true, child: tab),
      );
    });
  }

  /// Cristal: el fondo vivo queda detrás de toda la pantalla principal.
  Widget _glassShell(Widget scaffold) {
    if (!AppLook.glass) return scaffold;
    // BackdropGroup: la barra y el mini reproductor comparten una sola
    // captura del fondo (antes cada uno hacía la suya en cada cuadro).
    return Stack(fit: StackFit.expand, children: [
      const Positioned.fill(child: LiquidBackdrop()),
      BackdropGroup(child: scaffold),
    ]);
  }

  /// Cristal: barra de pestañas flotante de vidrio.
  Widget _glassNav() {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
        child: GlassPanel(
          radius: 34,
          grouped: true,
          // Sin el margen de arriba: NavigationBar lo sumaba por dentro (el
          // alto de la barra de estado) y la barra quedaba con un hueco
          // vacío encima de los íconos.
          child: MediaQuery.removePadding(
            context: context,
            removeBottom: true,
            removeTop: true,
            child: Dense(
              child: NavigationBar(
                selectedIndex: _tab,
                onDestinationSelected: _go,
                height: 64,
                labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                destinations: _destinations,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

const _destinations = [
  NavigationDestination(
    icon: Icon(Icons.home_outlined),
    selectedIcon: Icon(Icons.home_rounded),
    label: 'Inicio',
  ),
  NavigationDestination(
    icon: Icon(Icons.search_rounded),
    selectedIcon: Icon(Icons.search_rounded),
    label: 'Buscar',
  ),
  NavigationDestination(
    icon: Icon(Icons.library_music_outlined),
    selectedIcon: Icon(Icons.library_music_rounded),
    label: 'Mi música',
  ),
  NavigationDestination(
    icon: Icon(Icons.auto_awesome_outlined),
    selectedIcon: Icon(Icons.auto_awesome_rounded),
    label: 'Asistente',
  ),
];

/// Acción pedida desde un atajo del ícono (ej. 'mix').
final ValueNotifier<String?> homeWantAction = ValueNotifier<String?>(null);

class _HomeTab extends ConsumerStatefulWidget {
  final ValueChanged<int> onNavigate;
  const _HomeTab({required this.onNavigate});

  @override
  ConsumerState<_HomeTab> createState() => _HomeTabState();
}

/// Inicio solo dibuja: los datos y lo que elige el usuario viven en
/// [homeViewModelProvider] y los proveedores de home_viewmodel.dart.
class _HomeTabState extends ConsumerState<_HomeTab> {
  HomeViewModel get _vm => ref.read(homeViewModelProvider.notifier);
  HomeUi get _ui => ref.watch(homeViewModelProvider);
  int get _disc => _ui.disc;
  String get _sceneFilter => _ui.sceneFilter;
  bool get _mixStarting => _ui.mixStarting;
  bool get _nudgeClosed => _ui.nudgeClosed;

  HomeRecent? get _home => ref.watch(homeRecentProvider).value;
  bool get _loading => _home == null;
  List<Song> get _recent => _home?.recent ?? const [];
  int get _favCount => _home?.favCount ?? 0;

  /// Títulos de los mixes diarios (para no repetirlos en los accesos).
  Set<String> get _dailyTitles => {
        for (final m
            in ref.watch(dailyMixesProvider(homeMixDay())).value ?? const <MixDef>[])
          m.title
      };

  @override
  void initState() {
    super.initState();
    homeWantAction.addListener(_wantAction);
    _homeScroll.addListener(_onHomeScroll);
    StopLog.load();
    RecentSources.instance.load();
  }

  @override
  void dispose() {
    _homeScroll.removeListener(_onHomeScroll);
    _homeScroll.dispose();
    _scrolledN.dispose();
    homeWantAction.removeListener(_wantAction);
    super.dispose();
  }

  void _wantAction() {
    final a = homeWantAction.value;
    if (a == null) return;
    homeWantAction.value = null;
    if (a == 'mix') _playMix();
    if (a == 'mixnow') _playMixNow();
  }

  // Portada nítida: la carátula de Deezer (500 px) en lugar de la miniatura
  // de YouTube ampliada; mientras llega, la miniatura.


  String _greeting() => HomeData.greeting(dayPart(), PulsoPrefs.userName.value);

  List<MixDef> _hourMixes() => HomeData.hourMixes();

  Widget _nudgeCard() {
    return Builder(
      builder: (context) {
        final n = ref.watch(nudgeProvider).value;
        final above = liveForYouShown.value;
        if (n == null ||
            _nudgeClosed ||
            (above != null &&
                TextNorm.words(above.band) == TextNorm.words(n.band))) {
          return const SizedBox.shrink();
        }
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
          child: Material(
            color: AppColors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppLook.r(AppRadius.lg)),
              side: BorderSide(color: AppColors.outline),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () {
                Navigator.of(context).push(MaterialPageRoute<String>(
                    builder: (_) => ConcertsScreen(focusBand: n.band))).then((band) {
                  if (band != null && band.isNotEmpty) _listenBand(band);
                });
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 4, 14),
                child: Row(children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                        shape: BoxShape.circle, gradient: AppColors.accent),
                    child: Icon(n.icon, color: Colors.white, size: 18),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(n.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: AppType.bodySm,
                                fontWeight: FontWeight.w800)),
                        const SizedBox(height: 2),
                        Text(n.text,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: AppType.label,
                                height: 1.3,
                                color: AppColors.textDim)),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Ocultar sugerencia',
                    icon: Icon(Icons.close_rounded,
                        color: AppColors.textDim, size: 20),
                    onPressed: _vm.closeNudge,
                  ),
                ]),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    // Se escuchan aquí y no solo dentro de los builders anidados, para que
    // los datos no se suelten (ni se vuelvan a pedir) al redibujar.
    ref.watch(homeViewModelProvider);
    ref.watch(homeRecentProvider);
    ref.watch(dailyMixesProvider(homeMixDay()));
    ref.watch(lastRadioProvider);
    ref.watch(backupDueProvider);
    ref.watch(nudgeProvider);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: RefreshIndicator(
        color: AppColors.red,
        onRefresh: _vm.refresh,
        child: Stack(children: [
        CustomScrollView(
          controller: _homeScroll,
          slivers: [
            ValueListenableBuilder<bool>(
                valueListenable: _scrolledN,
                builder: (context, scrolled, _) =>
                    _sliverHeader(context, scrolled)),
            SliverPadding(
              padding: const EdgeInsets.only(top: 0, bottom: 24),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  _stopNotice(),
                  _backupNotice(),
                  _quickAccess(),
                  // Diferenciador arriba: concierto de tus bandas pronto.
                  const LiveForYou(),
                  _personalMix(),
                  const HomeHubsRow(),
                  _dailyRow(),
                  const SizedBox(height: 4),
                  SectionTitle(
                    'Seguir escuchando',
                    actionLabel: _recent.isEmpty ? null : 'Ver historial',
                    onAction: () {
                      widget.onNavigate(2);
                      libraryWantTab.value = 3; // Historial
                    },
                  ),
                  _recentSection(),
                  const SizedBox(height: 12),
                  // Orden: lo tuyo primero, luego descubrir y conciertos.
                  _nudgeCard(),
                  const SectionTitle('Descubrir'),
                  KeyedSubtree(key: _discKey, child: _discoverChips()),
                  const SizedBox(height: 14),
                  _discoverBody(),
                  const SizedBox(height: 24),
                  ConcertsCard(onListen: _listenBand),
                ]),
              ),
            ),
            // Cristal: el contenido pasa por detrás de la barra de vidrio;
            // este espacio deja ver el final de la lista sobre ella.
            SliverToBoxAdapter(
                child: SizedBox(height: MediaQuery.paddingOf(context).bottom)),
          ],
        ),
        // Franja bajo la barra de estado (hora, batería): sin ella, al
        // bajar, las tarjetas pasaban por detrás de los íconos del sistema.
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: MediaQuery.paddingOf(context).top,
          child: IgnorePointer(
            child: ValueListenableBuilder<bool>(
              valueListenable: _scrolledN,
              builder: (context, scrolled, _) => AnimatedOpacity(
                opacity: scrolled ? 1 : 0,
                duration: const Duration(milliseconds: 150),
                child: ColoredBox(color: AppColors.bg),
              ),
            ),
          ),
        ),
        ]),
      ),
    );
  }

  final GlobalKey _discKey = GlobalKey();

  /// Acceso rápido «Lanzamientos»: baja hasta Descubrir con esa pestaña.
  void _openReleases() {
    HapticFeedback.selectionClick();
    _vm.setDisc(1);
    // Descubrir puede no estar construido todavía (lista perezosa): se
    // baja de a poco hasta que aparece y luego se centra.
    var tries = 0;
    void step(_) {
      if (!mounted) return;
      final ctx = _discKey.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(ctx,
            alignment: 0.1,
            duration: AppMotion.of(context, AppMotion.slow),
            curve: Curves.easeOutCubic);
        return;
      }
      if (!_homeScroll.hasClients || tries++ > 8) return;
      final p = _homeScroll.position;
      _homeScroll.jumpTo((p.pixels + 700).clamp(0.0, p.maxScrollExtent));
      WidgetsBinding.instance.addPostFrameCallback(step);
    }
    WidgetsBinding.instance.addPostFrameCallback(step);
  }

  final ScrollController _homeScroll = ScrollController();

  /// true cuando Inicio ya no está arriba del todo (fondo de la cabecera).
  final ValueNotifier<bool> _scrolledN = ValueNotifier<bool>(false);

  void _onHomeScroll() {
    final s = _homeScroll.hasClients && _homeScroll.offset > 8;
    if (s != _scrolledN.value) _scrolledN.value = s;
  }



}
