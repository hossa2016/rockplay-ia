import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/concert_service.dart';
import '../services/download_service.dart';
import '../services/library_service.dart';
import '../services/music_mode.dart';
import '../services/playback_service.dart';
import '../services/playlist_service.dart';
import '../services/radar_service.dart';
import '../widgets/playback_ui.dart';

/// Providers de la app (Riverpod).
///
/// Etapa 1 de la migración: los servicios siguen siendo los mismos
/// singletons de siempre; aquí solo se envuelven. Así las pantallas nuevas
/// (o migradas) los reciben por `ref` y en las pruebas se pueden cambiar
/// por uno falso con `overrideWithValue`, sin tocar los servicios reales.
/// Las pantallas viejas siguen usando `XService.instance` sin cambios.

// ---------------------------------------------------------------- Servicios

final playbackServiceProvider =
    Provider<PlaybackService>((ref) => PlaybackService.instance);
final libraryServiceProvider =
    Provider<LibraryService>((ref) => LibraryService.instance);
final playlistServiceProvider =
    Provider<PlaylistService>((ref) => PlaylistService.instance);
final downloadServiceProvider =
    Provider<DownloadService>((ref) => DownloadService.instance);
final concertServiceProvider =
    Provider<ConcertService>((ref) => ConcertService.instance);
final radarServiceProvider =
    Provider<RadarService>((ref) => RadarService.instance);

// ------------------------------------------- Puente con los ValueNotifier

/// Lee [n] y vuelve a calcular el provider cada vez que cambia. Es el
/// puente entre los `ValueNotifier` de los servicios y Riverpod: el
/// servicio no se entera de que existe Riverpod.
T watchListenable<T>(Ref ref, ValueListenable<T> n) {
  void changed() => ref.invalidateSelf();
  n.addListener(changed);
  ref.onDispose(() => n.removeListener(changed));
  return n.value;
}

/// Modo activo (RockPlay o Pulso).
final musicModeProvider =
    Provider<MusicMode>((ref) => watchListenable(ref, MusicModeService.mode));

/// Géneros favoritos de Pulso (Ajustes).
final favGenresProvider = Provider<List<String>>(
    (ref) => watchListenable(ref, PulsoPrefs.favGenres));

// --------------------------------------------------------------- Conciertos

/// Estado de la búsqueda de conciertos (lista, cargando, error…).
final concertStateProvider = Provider<ConcertState>(
    (ref) => watchListenable(ref, ref.watch(concertServiceProvider).state));

/// Detalle técnico de la última búsqueda de conciertos.
final concertLogProvider = Provider<String>(
    (ref) => watchListenable(ref, ref.watch(concertServiceProvider).lastLog));

/// ¿El concierto es en un bar? (depende de los bares que sigue el usuario).
final isBarProvider = Provider<bool Function(Concert)>(
    (ref) => ref.watch(concertServiceProvider).isBar);

/// Tus bandas (seguidas, más escuchadas y de favoritas).
final myBandsProvider = FutureProvider.autoDispose<List<String>>(
    (ref) => ref.watch(radarServiceProvider).bands());

// ----------------------------------------------------------------- Biblioteca

/// Sube cada vez que cambian favoritos, historial o listas.
final libraryRevisionProvider = Provider<int>(
    (ref) => watchListenable(ref, PlaybackUi.instance.libraryRevision));

/// Avisa a toda la app que la biblioteca cambió.
final libraryBumpProvider =
    Provider<void Function()>((ref) => PlaybackUi.instance.bumpLibrary);
