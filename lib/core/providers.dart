import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/music_mode.dart';
import '../services/playback_ui.dart';
import '../data/repositories/concert_repository.dart';

/// Providers de la app (Riverpod).
///
/// Estado compartido por varias pantallas. Los datos guardados o de
/// internet llegan por los repositorios de lib/data/repositories; aquí
/// quedan el modo, los ajustes y los puentes con los ValueNotifier.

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

/// Textos y gustos del modo activo («tus bandas» o «tus artistas»…).
final modeProfileProvider = Provider<GenreProfile>((ref) {
  ref.watch(musicModeProvider);
  return MusicModeService.profile;
});

/// Pulso (todos los géneros) en vez de solo rock.
final isGeneralProvider =
    Provider<bool>((ref) => ref.watch(musicModeProvider) == MusicMode.general);

/// Para widgets sin `ref`: el perfil del modo desde el contexto. La app
/// se vuelve a armar al cambiar de modo, así que no hace falta escuchar.
GenreProfile modeProfileOf(BuildContext c) =>
    ProviderScope.containerOf(c, listen: false).read(modeProfileProvider);

/// Texto según el modo, desde el contexto: `byModeOf(c, rock, pulso)`.
String byModeOf(BuildContext c, String rock, String general) =>
    ProviderScope.containerOf(c, listen: false).read(isGeneralProvider)
        ? general
        : rock;

/// Géneros favoritos de Pulso (Ajustes).
final favGenresProvider = Provider<List<String>>(
    (ref) => watchListenable(ref, PulsoPrefs.favGenres));

// --------------------------------------------------------------- Conciertos

/// Estado de la búsqueda de conciertos (lista, cargando, error…).
final concertStateProvider = Provider<ConcertState>(
    (ref) => watchListenable(ref, ref.watch(concertRepositoryProvider).state));

/// Detalle técnico de la última búsqueda de conciertos.
final concertLogProvider = Provider<String>(
    (ref) => watchListenable(ref, ref.watch(concertRepositoryProvider).log));

/// ¿El concierto es en un bar? (depende de los bares que sigue el usuario).
final isBarProvider = Provider<bool Function(Concert)>(
    (ref) => ref.watch(concertRepositoryProvider).isBar);

/// Tus bandas (seguidas, más escuchadas y de favoritas).
final myBandsProvider = FutureProvider.autoDispose<List<String>>(
    (ref) => ref.watch(concertRepositoryProvider).myBands());

// ----------------------------------------------------------------- Biblioteca

/// Sube cada vez que cambian favoritos, historial o listas.
final libraryRevisionProvider = Provider<int>(
    (ref) => watchListenable(ref, PlaybackUi.instance.libraryRevision));

/// Avisa a toda la app que la biblioteca cambió.
final libraryBumpProvider =
    Provider<void Function()>((ref) => PlaybackUi.instance.bumpLibrary);
