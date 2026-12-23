import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';

import 'features/share/shared_import.dart';
import 'features/shell/main_shell.dart';
import 'features/mode/mode_pick_screen.dart';
import 'services/flyer_inbox.dart';
import 'services/habit_reminders.dart';
import 'services/concert_night.dart';
import 'services/concert_service.dart';
import 'services/radar_service.dart';
import 'features/prep/prep_screen.dart';
import 'features/flyers/flyers_screen.dart';
import 'services/app_style.dart';
import 'services/music_mode.dart';
import 'theme/app_theme.dart';
import 'widgets/embed_overlay.dart';
import 'widgets/liquid_intro.dart';
import 'services/intro_day.dart';
import 'services/app_log.dart';
import 'services/key_share.dart';
import 'features/key_share/key_share_screen.dart';
import 'core/app_navigator.dart';
import 'core/app_routes.dart';
import 'app_router.dart';
import 'services/cut_diag.dart';

class RockPlayApp extends StatefulWidget {
  const RockPlayApp({super.key});

  @override
  State<RockPlayApp> createState() => _RockPlayAppState();
}

class _RockPlayAppState extends State<RockPlayApp> with WidgetsBindingObserver {
  // Un navegador por modo: al cambiar de modo se rearma todo (cambian
  // géneros y datos). Al cambiar solo el estilo, la navegación se conserva
  // (sigues en Ajustes) y todas las pantallas se repintan.

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Texto compartido al abrir la app (después de la intro).
    Future<void>.delayed(const Duration(seconds: 3), _checkShare);
    Future<void>.delayed(const Duration(seconds: 25), _refreshSaver);
    // El ahorro del sistema puede cambiar con la pantalla apagada: se revisa
    // cada 5 minutos (una llamada barata).
    _saverTimer = Timer.periodic(const Duration(minutes: 5), (_) => _refreshSaver());
  }

  Timer? _saverTimer;

  // La navegación, una por modo: al cambiar de modo se hace otra (empieza en
  // Inicio). Con el mismo modo se conserva dónde estabas.
  late GoRouter _router = _newRouter();
  String _routerMode = MusicModeService.mode.value.name;

  GoRouter _newRouter() => createRouter(
        navigatorKey: AppNavigator.rootKey(
            AppNavigator.currentMode = MusicModeService.mode.value.name),
        home: (_) => const _IntroGate(),
      );

  GoRouter _routerFor(String mode) {
    if (mode != _routerMode) {
      _routerMode = mode;
      final old = _router;
      _router = _newRouter();
      // Se cierra cuando la pantalla ya dejó de usarla.
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    }
    return _router;
  }

  Future<void> _refreshSaver() async {
    await AppStyleService.refreshSystemSaver();
    AppStyleService.setConcertTonight(await HabitReminders.concertToday());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    CutDiag.log('flutter', 'ciclo de la app: ${state.name}');
    unawaited(CutDiag.pull());
    if (state == AppLifecycleState.resumed) {
      _checkShare();
      _refreshSaver();
    }
  }

  /// Buzón de flyers: si llegó un texto desde «Compartir», se abre para
  /// revisarlo y guardarlo.
  Future<void> _checkShare() async {
    final nav = AppNavigator.rootKey(MusicModeService.mode.value.name).currentState;
    final t = await FlyerInbox.take();
    if (t == null) return;
    // Claves del asistente que te mandó un amigo por WhatsApp.
    final keyCode = KeyShare.find(t);
    if (keyCode != null && nav != null && nav.mounted) {
      await KeyShareImport.run(nav.context, keyCode);
      return;
    }
    // Una lista o un video de YouTube de un amigo: se ofrece reproducir o
    // guardar (antes caía en «Confirmar flyer»).
    if (nav != null && nav.mounted &&
        await SharedImport.handle(nav.context, t)) {
      return;
    }
    // ¿Es la quiniela de un amigo? Se guarda y se abre la previa.
    final friend = ConcertNight.parseCode(t);
    final where = ConcertNight.codeConcert(t);
    if (friend != null && where != null) {
      await ConcertNight.addFriend(where.$1, where.$2, friend.$1, friend.$2);
      Concert? c;
      try {
        for (final m in await RadarService.instance.matches()) {
          final d = m.$1.date;
          if (d != null &&
              m.$1.band.toLowerCase() == where.$1.toLowerCase() &&
              ConcertNight.day(d) == ConcertNight.day(where.$2)) {
            c = m.$1;
            break;
          }
        }
      } catch (e) { AppLog.w('app', e); }
      c ??= Concert(band: where.$1, city: '', venue: '', date: where.$2);
      await _router.openPrep(where.$1, c);
      return;
    }
    // Código viejo (sin banda ni fecha): no es un flyer; se carga desde
    // Prepárate › Quiniela de un amigo (el texto queda en el portapapeles).
    if (friend != null) {
      await Clipboard.setData(ClipboardData(text: t));
      return;
    }
    await _router.openFlyerConfirm(t);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _saverTimer?.cancel();
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Al cambiar de modo se recrea la navegación (colores, fuentes, textos
    // y géneros) y se vuelve a Inicio. El reproductor oculto de YouTube
    // (EmbedOverlay) queda fuera de esa parte, así la música no se corta.
    return AnimatedBuilder(
      animation: Listenable.merge(
          [
            MusicModeService.mode,
            AppStyleService.style,
            AppStyleService.darkGlass,
            AppStyleService.reduceGlass,
          ]),
      builder: (context, _) => MaterialApp.router(
        routerConfig: _routerFor(MusicModeService.mode.value.name),
        title: MusicModeService.appName,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.dark(),
        darkTheme: AppTheme.dark(),
        themeMode: ThemeMode.dark,
        // Textos del sistema (Atrás, Copiar, Pegar…) en español de Colombia.
        locale: const Locale('es', 'CO'),
        supportedLocales: const [Locale('es', 'CO'), Locale('es')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        // Sin mínimo (quien usa letra pequeña la ve pequeña); máximo 1,6 en
        // la app y hasta 2,0 en las pantallas de lectura (ReadingScale).
        builder: (context, child) => MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.6,
          // Ahorro de batería: se apagan las animaciones que se repiten
          // (disco, pulsos, ondas); las pantallas leen esto por MediaQuery.
          child: ValueListenableBuilder<bool>(
            valueListenable: AppStyleService.batterySaver,
            builder: (context, saver, _) {
              final mq = MediaQuery.of(context);
              return MediaQuery(
                data: saver ? mq.copyWith(disableAnimations: true) : mq,
                child: EmbedOverlay(
                    // La llave rearma las pantallas al cambiar de modo; el
                    // reproductor oculto de YouTube queda fuera y no se corta.
                    child: KeyedSubtree(
                        key: ValueKey(_routerMode),
                        child: child ?? const SizedBox.shrink())),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Arranque con marca «cristal líquido» (ver [LiquidIntro]): una gota cae,
/// se vuelve una lente de vidrio con el logo y se desvanece sobre Inicio
/// (que ya carga por debajo). Tocar la pantalla la salta.
class _IntroGate extends StatefulWidget {
  const _IntroGate();

  @override
  State<_IntroGate> createState() => _IntroGateState();
}

class _IntroGateState extends State<_IntroGate>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: LiquidIntro.duration);
  // La primera apertura de cada día, si está activada en Ajustes. No se
  // repite al cambiar de modo ni al volver de segundo plano; no sale al
  // abrir desde el widget, un atajo o una alarma, y tocarla la salta.
  bool _done = _shown || IntroDay.seenToday || !IntroDay.enabled;
  static bool _shown = false;

  @override
  void initState() {
    super.initState();
    _shown = true;
    if (_done) {
      _c.value = 1;
      return;
    }
    IntroDay.mark();
    IntroDay.skipRequest.addListener(_skip);
    _c.forward().whenComplete(() {
      if (mounted) setState(() => _done = true);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context) && !_done) {
      _c.value = 1;
      _done = true;
    }
  }

  void _skip() {
    if (_done) return;
    _c.stop();
    setState(() => _done = true);
  }

  @override
  void dispose() {
    IntroDay.skipRequest.removeListener(_skip);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      // Primera vez: «¿Qué vas a escuchar?» antes de Inicio.
      ValueListenableBuilder<bool>(
        valueListenable: MusicModeService.chosenN,
        builder: (context, chosen, _) =>
            chosen ? const MainShell() : const ModePickScreen(),
      ),
      if (!_done)
        // Tocar la pantalla salta la animación.
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _skip,
          child: Semantics(
            label: 'Animación de inicio. Toca para saltarla.',
            child: LiquidIntro(anim: _c),
          ),
        ),
    ]);
  }
}
