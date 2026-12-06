import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'screens/home_screen.dart';
import 'screens/mode_pick_screen.dart';
import 'services/app_style.dart';
import 'services/music_mode.dart';
import 'theme/app_theme.dart';
import 'widgets/embed_overlay.dart';
import 'widgets/liquid_intro.dart';
import 'services/prefs.dart';

class RockPlayApp extends StatefulWidget {
  const RockPlayApp({super.key});

  @override
  State<RockPlayApp> createState() => _RockPlayAppState();
}

class _RockPlayAppState extends State<RockPlayApp> {
  // Un navegador por modo: al cambiar de modo se rearma todo (cambian
  // géneros y datos). Al cambiar solo el estilo, la navegación se conserva
  // (sigues en Ajustes) y todas las pantallas se repintan.
  static final Map<String, GlobalKey<NavigatorState>> _navKeys = {};

  @override
  void initState() {
    super.initState();
    AppStyleService.style.addListener(_restyle);
  }

  @override
  void dispose() {
    AppStyleService.style.removeListener(_restyle);
    super.dispose();
  }

  /// Fuerza a cada pantalla abierta a volver a dibujarse con el estilo
  /// nuevo, sin perder su estado.
  void _restyle() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      void mark(Element e) {
        e.markNeedsBuild();
        e.visitChildren(mark);
      }

      (context as Element).visitChildren(mark);
    });
  }

  @override
  Widget build(BuildContext context) {
    // Al cambiar de modo se recrea la navegación (colores, fuentes, textos
    // y géneros) y se vuelve a Inicio. El reproductor oculto de YouTube
    // (EmbedOverlay) queda fuera de esa parte, así la música no se corta.
    return AnimatedBuilder(
      animation: Listenable.merge(
          [MusicModeService.mode, AppStyleService.style]),
      builder: (context, _) => MaterialApp(
        navigatorKey: _navKeys.putIfAbsent(
            MusicModeService.mode.value.name, () => GlobalKey<NavigatorState>()),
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
        builder: (context, child) => MediaQuery.withClampedTextScaling(
          minScaleFactor: 1.0,
          maxScaleFactor: 1.6,
          child: EmbedOverlay(child: child ?? const SizedBox.shrink()),
        ),
        home: const _IntroGate(),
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
  // Sale cada vez que se abre la app desde cero (antes: solo la primera
  // vez del día). No se repite al cambiar de modo ni al volver de segundo
  // plano, y tocar la pantalla la salta.
  bool _done = _shown;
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
            chosen ? const HomeScreen() : const ModePickScreen(),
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


/// La animación de entrada se ve la primera vez de cada día, no en cada
/// arranque.
class IntroDay {
  static bool seenToday = false;
  static const _key = 'intro_day_v1';
  static String get _today {
    final d = DateTime.now();
    return '${d.year}-${d.month}-${d.day}';
  }

  static Future<void> load() async {
    try {
      final sp = await Prefs.get();
      seenToday = sp.getString(_key) == _today;
    } catch (_) {}
  }

  static Future<void> mark() async {
    try {
      final sp = await Prefs.get();
      await sp.setString(_key, _today);
    } catch (_) {}
  }
}
