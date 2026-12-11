import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/song.dart';
import '../../services/assistant_service.dart';
import '../../services/energy_sort.dart';
import '../../services/import_service.dart';
import '../../services/music_mode.dart';
import '../../services/prefs.dart';

export '../../services/assistant_service.dart' show AssistantResult;

// Herramientas de Mi música que salen de la app (asistente, importar,
// BPM de Deezer) y las listas fijadas. Antes vivían en
// library_viewmodel.dart, que importaba los servicios. Cada una es un
// proveedor: en las pruebas se cambian con `overrideWithValue`.

/// Listas fijadas arriba (por modo).
class PinStore {
  const PinStore();
  String get _key => modeKey('pinned_lists_v1');
  Future<List<String>> load() async =>
      (await Prefs.get()).getStringList(_key) ?? const [];
  Future<void> save(List<String> ids) async =>
      (await Prefs.get()).setStringList(_key, ids);
}

final pinStoreProvider = Provider<PinStore>((ref) => const PinStore());

/// Arma una lista con el asistente (IA o reglas simples).
typedef AskAssistant = Future<AssistantResult> Function(String text);
final askAssistantProvider = Provider<AskAssistant>(
    (ref) => (t) => AssistantService.instance.ask(t, const []));

/// Lee una lista importada (enlace de YouTube o «Artista - Canción»).
final importParserProvider =
    Provider<Future<(String, List<Song>)> Function(String)>(
        (ref) => ImportService.parse);

/// Ordena por energía (BPM de Deezer); null si faltan datos.
typedef EnergySorter = Future<List<Song>?> Function(List<Song> songs,
    void Function(int done, int total) progress);
final energySorterProvider = Provider<EnergySorter>(
    (ref) => (s, p) => EnergySort.sort(s, progress: p));

