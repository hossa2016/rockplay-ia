import '../../models/song.dart';

/// Cola del reproductor: canciones, posición y ediciones (quitar, mover,
/// barajar). Sin audio ni plataforma: se prueba sola.
class QueueManager {
  List<Song> songs = <Song>[];
  int index = -1;

  /// Lo que seguía antes del último «Aleatorio» (para Deshacer).
  List<Song>? _beforeShuffle;

  bool get isEmpty => songs.isEmpty;
  int get length => songs.length;
  bool get hasCurrent => index >= 0 && index < songs.length;
  Song? get current => hasCurrent ? songs[index] : null;
  bool get hasNext => index >= 0 && index + 1 < songs.length;
  bool get hasPrevious => index > 0;

  /// Qué sigue al terminar o al pulsar «siguiente».
  /// [repeat]: 0 = no repetir, 1 = repetir lista, 2 = repetir canción.
  /// [manual]: el usuario pulsó «siguiente» (no repite la misma canción).
  /// null = se acabó la cola.
  int? nextIndex(int repeat, {bool manual = false}) {
    if (!manual && repeat == 2 && index >= 0) return index;
    if (hasNext) return index + 1;
    if (repeat == 1 && songs.isNotEmpty) return 0;
    return null;
  }

  /// Quita la canción [i] (nunca la que suena). Devuelve si cambió.
  bool remove(int i) {
    if (i < 0 || i >= songs.length || i == index) return false;
    songs.removeAt(i);
    if (i < index) index--;
    return true;
  }

  /// [to] como lo entrega ReorderableListView (antes de quitar el elemento).
  bool move(int from, int to) {
    if (from < 0 || from >= songs.length) return false;
    if (to > from) to--;
    to = to.clamp(0, songs.length - 1);
    if (from == to) return false;
    final s = songs.removeAt(from);
    songs.insert(to, s);
    if (from == index) {
      index = to;
    } else if (from < index && to >= index) {
      index--;
    } else if (from > index && to <= index) {
      index++;
    }
    return true;
  }

  void insertNext(Song s) => songs.insert(index + 1, s);

  void add(Song s) => songs.add(s);

  void addAll(Iterable<Song> more) => songs = [...songs, ...more];

  /// Baraja solo lo que viene después de la canción actual.
  bool shuffleRest() {
    if (index < 0 || index + 1 >= songs.length) return false;
    _beforeShuffle = songs.sublist(index + 1);
    final rest = songs.sublist(index + 1)..shuffle();
    songs = [...songs.sublist(0, index + 1), ...rest];
    return true;
  }

  /// Deshace el último «Aleatorio» (si la cola no cambió de tamaño).
  bool unshuffle() {
    final b = _beforeShuffle;
    _beforeShuffle = null;
    if (b == null || index < 0 || songs.length - index - 1 != b.length) {
      return false;
    }
    songs = [...songs.sublist(0, index + 1), ...b];
    return true;
  }

  /// Datos para guardar en disco (como mucho [max] canciones).
  Map<String, dynamic> snapshot(
          {required int positionSec, int? durationSec, int max = 700}) =>
      {
        'i': index,
        'p': positionSec,
        'd': durationSec,
        's': [for (final s in songs.take(max)) s.toJson()],
      };

  /// Lee lo que guardó [snapshot]. null si no sirve.
  static ({List<Song> songs, int index, int position, int? duration})?
      parse(Map<String, dynamic> j) {
    final raw = j['s'];
    if (raw is! List || raw.isEmpty) return null;
    final list = [
      for (final e in raw)
        if (e is Map) Song.fromJson(Map<String, dynamic>.from(e))
    ];
    if (list.isEmpty) return null;
    final i = ((j['i'] as num?)?.toInt() ?? 0).clamp(0, list.length - 1);
    return (
      songs: list,
      index: i,
      position: (j['p'] as num?)?.toInt() ?? 0,
      duration: (j['d'] as num?)?.toInt(),
    );
  }

  /// Clave que identifica la canción guardada con la posición.
  static String posKey(Song s) => '${s.videoId}|${s.title}';

  /// La posición más reciente (guardada aparte): solo vale si apunta a la
  /// misma canción de [songs].
  static ({int index, int position, int? duration})? parsePos(
      Map<String, dynamic> q, List<Song> songs) {
    final qi = (q['i'] as num?)?.toInt() ?? -1;
    if (qi < 0 || qi >= songs.length || q['k'] != posKey(songs[qi])) {
      return null;
    }
    return (
      index: qi,
      position: (q['p'] as num?)?.toInt() ?? 0,
      duration: (q['d'] as num?)?.toInt(),
    );
  }
}
