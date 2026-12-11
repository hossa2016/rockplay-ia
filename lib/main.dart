import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'theme/app_theme.dart';
import 'services/alarm_service.dart';
import 'services/data_saver.dart';
import 'services/block_service.dart';
import 'services/concert_service.dart';
import 'services/eq_service.dart';
import 'services/mode_cleanup.dart';
import 'services/app_log.dart';
import 'services/app_style.dart';
import 'services/intro_day.dart';
import 'services/auto_browse.dart';
import 'services/habit_reminders.dart';
import 'services/pocket_mode.dart';
import 'services/prefs_janitor.dart';
import 'services/music_mode.dart';
import 'services/playback_service.dart';
import 'widgets/playback_ui.dart';
import 'widgets/cover_art.dart';
import 'services/release_watch.dart';
import 'services/dj_voice.dart';
import 'services/lastfm_service.dart';
import 'services/source_config.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Registro de errores: lo que falle queda en Ajustes › Registro.
  AppLog.install();
  unawaited(AppLog.load());
  // Primero el modo de música: define colores, textos y géneros.
  await MusicModeService.load();
  await AppStyleService.load();
  await IntroDay.load();
  unawaited(AutoBrowse.load());
  unawaited(SongArtwork.warm());
  // Servidores de respaldo de YouTube: la lista se edita en GitHub
  // (config/fuentes.json) y llega sin instalar otra versión.
  unawaited(SourceConfig.init());
  unawaited(Future<void>.delayed(const Duration(seconds: 20), ReleaseWatch.check));
  await ModeCleanup.run();
  unawaited(ModeCleanup.fixTitles());
  // Barras del sistema: en Cristal la de navegación es transparente (se ve
  // el vidrio de abajo); se actualiza al cambiar de modo o de estilo.
  void systemBars() => SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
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
    } catch (e) { AppLog.w('main', e); }
  }

  await Future.wait([
    safe(DataSaver.instance.load),
    safe(() async {
      // La interfaz debe abrir aunque el audio falle al iniciar.
      await PlaybackService.instance.init();
      PlaybackUi.instance.start();
      unawaited(DjVoice.instance.init());
      unawaited(PocketMode.instance.init());
      unawaited(LastFmService.instance.init());
      unawaited(EqService.instance.init());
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
  // ProviderScope: raíz de Riverpod (ver lib/core/providers.dart).
  runApp(const ProviderScope(child: RockPlayApp()));
  // Permisos con la app ya en pantalla, después de la intro.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    Future<void>.delayed(const Duration(milliseconds: 2500),
        PlaybackService.instance.askPermissions);
  });
}
