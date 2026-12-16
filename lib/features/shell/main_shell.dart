import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quick_actions/quick_actions.dart';
import '../../services/concert_service.dart';
import '../../services/stats_service.dart';
import '../../services/mix_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/mini_player.dart';
import '../assistant/assistant_screen.dart';
import '../../screens/alarm_ring_screen.dart';
import '../../services/alarm_service.dart';
import '../library/library_screen.dart';
import '../../screens/search_hub.dart';
import '../../services/help_settings.dart';
import '../../screens/onboarding_screen.dart';
import '../../services/radio_service.dart';
import '../../widgets/liquid_glass.dart';
import '../../services/intro_day.dart';
import '../../screens/seed_bands_screen.dart';
import '../../services/pocket_mode.dart';
import '../../screens/pogo_screen.dart';
import '../../services/radar_service.dart';
import '../prep/prep_screen.dart';
import '../../screens/flyers_screen.dart';
import 'dart:async';
import 'package:home_widget/home_widget.dart';
import '../../widgets/recognize_sheet.dart';
import '../../services/app_log.dart';
import '../../core/app_navigator.dart';
import '../../widgets/radio_play.dart';
import '../home/home_screen.dart';

/// Contenedor principal: pestañas + mini-reproductor sobre la navegación.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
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
    AppNavigator.mainTab.removeListener(_onTabWant);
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
          AppNavigator.homeDo('mix');
        } else if (type == 'radio') {
          AppNavigator.openRadio();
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
        AppNavigator.homeDo('mixnow'); // suena directo
      case 'radio':
        final st = await RadioService.instance.last();
        if (!mounted) return;
        if (st != null) {
          playStation(context, st);
        } else {
          AppNavigator.openRadio();
        }
      case 'reconocer':
        // La abre el widget u otra app: espera el toque antes de grabar.
        final q = await showRecognizeSheet(context, autoStart: false);
        if (q == null || !mounted) return;
        AppNavigator.searchFor(q);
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
    AppNavigator.mainTab.addListener(_onTabWant);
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
    final t = AppNavigator.mainTab.value;
    if (t < 0 || !mounted) return;
    AppNavigator.mainTab.value = -1;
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
        backgroundColor: context.look.glass ? Colors.transparent : null,
        // Cristal: Inicio se desliza por detrás de la barra y el mini
        // reproductor (el vidrio desenfoca el contenido de verdad). Las
        // demás pestañas guardan su margen para no tapar nada.
        extendBody: context.look.glass,
        body: IndexedStack(
          index: _tab,
          children: [
            // Las pestañas ocultas no animan (IndexedStack no apaga sus
            // tickers: las barras de «sonando» obligaban a dibujar 60–120
            // cuadros por segundo aunque no se vieran) y se construyen la
            // primera vez que se abren.
            _tabBox(0, () => HomeTab(onNavigate: _go)),
            _tabBox(1, () => _inset(const SearchHub())),
            _tabBox(2, () => _inset(const LibraryScreen())),
            _tabBox(3, () => _inset(const AssistantScreen())),
          ],
        ),
        bottomNavigationBar: _navShade(Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Cristal: el mini reproductor va dentro de la isla (_glassNav).
            if (!context.look.glass) const MiniPlayer(),
            if (context.look.glass) _glassNav() else Container(
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(color: context.palette.navLine, width: 1),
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
    if (!context.look.glass) return bar;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            context.palette.bg.withValues(alpha: 0),
            context.palette.bg.withValues(alpha: 0.9),
            context.palette.bg,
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
    if (!context.look.glass) return tab;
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
    if (!context.look.glass) return scaffold;
    // BackdropGroup: la barra y el mini reproductor comparten una sola
    // captura del fondo (antes cada uno hacía la suya en cada cuadro).
    return Stack(fit: StackFit.expand, children: [
      const Positioned.fill(child: LiquidBackdrop()),
      BackdropGroup(child: scaffold),
    ]);
  }

  /// Cristal: una sola isla de vidrio con el mini reproductor arriba, una
  /// línea fina y las secciones abajo (antes eran dos cápsulas).
  Widget _glassNav() {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
        child: GlassSheen(
          radius: 30,
          above: true,
          child: GlassPanel(
          radius: 30,
          grouped: true,
          solid: true,
          // Desenfoque real: más transparente sin que se lea lo de atrás
          // (con ahorro de batería o gama baja vuelve a la lámina opaca).
          realBlur: true,
          // Sin el margen de arriba: NavigationBar lo sumaba por dentro (el
          // alto de la barra de estado) y la barra quedaba con un hueco
          // vacío encima de los íconos.
          child: MediaQuery.removePadding(
            context: context,
            removeBottom: true,
            removeTop: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const MiniPlayer(inIsland: true),
                Dense(
                  child: NavigationBar(
                    selectedIndex: _tab,
                    onDestinationSelected: _go,
                    height: 62,
                    backgroundColor: Colors.transparent,
                    labelBehavior:
                        NavigationDestinationLabelBehavior.alwaysShow,
                    destinations: _destinations,
                  ),
                ),
              ],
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


