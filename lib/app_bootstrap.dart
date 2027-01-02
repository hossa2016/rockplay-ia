import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'theme/app_theme.dart';
import 'services/alarm_service.dart';
import 'services/data_saver.dart';
import 'services/library_service.dart';
import 'services/stats_service.dart';
import 'services/block_service.dart';
import 'services/concert_service.dart';
import 'services/radar_service.dart';
import 'services/eq_service.dart';
import 'services/mode_cleanup.dart';
import 'services/app_log.dart';
import 'services/app_style.dart';
import 'services/intro_day.dart';
import 'services/auto_browse.dart';
import 'services/habit_reminders.dart';
import 'services/pocket_mode.dart';
import 'services/prefs.dart';
import 'services/prefs_janitor.dart';
import 'services/music_mode.dart';
import 'services/playback_service.dart';
import 'services/playback_ui.dart';
import 'widgets/cover_art.dart';
import 'services/release_watch.dart';
import 'services/dj_voice.dart';
import 'services/lastfm_service.dart';
import 'services/source_config.dart';
import 'services/home_widget_sync.dart';
import 'services/play_history.dart';
import 'services/cut_diag.dart';
import 'services/band_feed.dart';

AppLifecycleListener? _backupOnPause;

/// El arranque de la app, en orden y documentado (antes estaba todo en
/// main() y el orden entre los ~30 servicios era implícito).
///
/// 1. [_wire]: conecta servicios que no se importan entre sí (caché ↔
///    biblioteca, conciertos ↔ radar, ecualizador ↔ reproductor). Va primero porque no toca disco ni red.
/// 2. Lo que define cómo se ve todo: registro de errores, modo de música,
///    estilo, intro del día. Se espera.
/// 3. Arreglo de títulos dudosos (ModeCleanup.fixTitles), sin esperar.
/// 4. Caché, reproductor y alarmas, a la vez (Future.wait). Cada init()
///    tiene su guarda: llamarlo dos veces no hace nada.
/// 5. Lo que puede esperar (bloqueados, novedades, avisos) va sin esperar.
abstract final class AppBootstrap {
  static bool _ran = false;

  static Future<void> run() async {
    if (_ran) return;
    _ran = true;
    _wire();
    // Registro de errores: lo que falle queda en Ajustes › Registro.
    AppLog.install();
    unawaited(AppLog.load());
    unawaited(CutDiag.load());
    // Primero el modo de música: define colores, textos y géneros.
    await MusicModeService.load();
    await AppStyleService.load();
    await IntroDay.load();
    unawaited(AutoBrowse.load());
    unawaited(SongArtwork.warm());
    // Servidores de respaldo de YouTube: la lista se edita en GitHub
    // (config/fuentes.json) y llega sin instalar otra versión.
    unawaited(SourceConfig.init());
    unawaited(
        Future<void>.delayed(const Duration(seconds: 20), ReleaseWatch.check));
    unawaited(ModeCleanup.fixTitles());
    // Archivos de respaldo de la base de datos (historial, listas…).
    unawaited(Future<void>.delayed(const Duration(seconds: 30), Prefs.backup));
    // Y cada vez que sales de la app: si la base tarda en abrir la próxima
    // vez, los archivos de respaldo ya tienen lo último (antes podían ser
    // de la sesión anterior y se perdían favoritos o listas).
    _backupOnPause ??= AppLifecycleListener(onPause: () => unawaited(Prefs.backup()));
    // Barras del sistema: en Cristal la de navegación es transparente (se ve
    // el vidrio de abajo); se actualiza al cambiar de modo o de estilo.
    void systemBars() =>
        SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          systemNavigationBarColor:
              AppLook.glass ? Colors.transparent : AppColors.surface,
          systemNavigationBarContrastEnforced: false,
          systemNavigationBarIconBrightness: Brightness.light,
        ));
    systemBars();
    AppStyleService.style.addListener(systemBars);
    MusicModeService.mode.addListener(() {
      EqService.instance.syncMode();
      unawaited(AlarmService.instance.scheduleAll());
      ConcertService.instance.resetForMode();
      systemBars();
    });
    // Lo demás arranca a la vez (antes iba en fila, uno tras otro).
    Future<void> safe(Future<void> Function() f) async {
      try {
        await f();
      } catch (e) {
        AppLog.w('main', e);
      }
    }

    await Future.wait([
      safe(DataSaver.instance.load),
      safe(() async {
        // La interfaz debe abrir aunque el audio falle al iniciar.
        await PlaybackService.instance.init();
        PlaybackUi.instance.start();
        HomeWidgetSync.instance.start();
        unawaited(BandFeed.instance.start());
        PlayHistory.instance.start();
        unawaited(DjVoice.instance.init());
        unawaited(PocketMode.instance.init());
        unawaited(LastFmService.instance.init());
        unawaited(EqService.instance.init(
            songs: PlaybackService.instance.currentSong,
            isPlaying: () => PlaybackService.instance.isPlaying));
      }),
      safe(() async {
        await AlarmService.instance.init();
        // Reprogramar alarmas carga las zonas horarias: después de abrir.
        unawaited(Future<void>.delayed(
            const Duration(seconds: 3), AlarmService.instance.scheduleAll));
        // Avisos de hábito (concierto mañana, setlist publicado).
        unawaited(Future<void>.delayed(
            const Duration(seconds: 20), HabitReminders.schedule));
        // Limpieza semanal de cachés viejas.
        unawaited(Future<void>.delayed(
            const Duration(seconds: 40), () => PrefsJanitor.run()));
        ConcertService.instance.resetForMode();
      }),
    ]);
    // Artistas bloqueados: quien los usa llama a ensureLoaded; no hace falta
    // esperarlos para abrir la pantalla.
    unawaited(safe(BlockService.instance.ensureLoaded));
  }

  static void _wire() {
    // Portadas que la caché conserva siempre: favoritos y las más escuchadas.
    DataSaver.keepSource = () async {
      final favs = await LibraryService.instance.favorites();
      final top =
          StatsService.topSongs(await StatsService.instance.plays(), n: 100);
      return {
        for (final s in favs)
          if (s.image.isNotEmpty) s.image,
        for (final t in top)
          if (t.sample != null && t.sample!.image.isNotEmpty) t.sample!.image,
      };
    };
    // Conciertos ↔ radar de tus bandas.
    ConcertService.radarBands = RadarService.instance.bands;
    ConcertService.onNewConcerts = RadarService.instance.notifyNew;
  }
}
