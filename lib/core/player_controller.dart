import '../models/song.dart';

/// Lo que la pantalla del reproductor puede pedirle al reproductor.
///
/// `PlaybackService` lo cumple; las pantallas lo reciben por
/// `playerControllerProvider` y las pruebas pueden pasar uno falso. Es el
/// primer paso de la fase 3 (motores de audio con interfaz común).
abstract interface class PlayerController {
  Future<void> playQueue(List<Song> songs, int index);
  Future<void> play();
  Future<void> pause();
  Future<void> next();
  Future<void> previous();
  Future<void> seek(Duration position);
  bool get hasNext;
  bool get hasPrevious;

  Future<void> queueRemove(int i);
  Future<void> queueMove(int from, int to);
  Future<void> queueShuffle();
  Future<void> queueUnshuffle();

  /// 0 sin repetir, 1 la cola, 2 la canción.
  Future<void> setRepeat(int mode);
}
