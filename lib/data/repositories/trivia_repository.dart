import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/app_log.dart';
import '../../services/playback_service.dart';
import '../../services/playback_ui.dart';
import '../../services/riff_trivia.dart';

export '../../services/riff_trivia.dart' show TriviaRound;

/// «Trivia del riff»: rondas, racha del reto diario y el reproductor
/// principal (se pausa mientras se juega).
abstract interface class TriviaRepository {
  Future<List<TriviaRound>> build({required bool daily});

  /// Racha y resultados: 'day', 'streak', 'best', 'score', 'total'.
  Future<Map<String, dynamic>> stats();
  Future<Map<String, dynamic>> saveDaily(int score);
  String today();

  /// Pausa la música si sonaba; true si había que pausarla.
  bool pauseMain();
  void resumeMain();

  /// La canción de la ronda queda de siguiente en la cola.
  void queueNext(TriviaRound r);

  /// Anota en el registro de errores que el fragmento no sonó.
  void warn(Object e);
}

class AppTriviaRepository implements TriviaRepository {
  const AppTriviaRepository();

  @override
  Future<List<TriviaRound>> build({required bool daily}) => RiffTrivia.build(daily: daily);

  @override
  Future<Map<String, dynamic>> stats() => RiffTrivia.stats();

  @override
  Future<Map<String, dynamic>> saveDaily(int score) => RiffTrivia.saveDaily(score);

  @override
  String today() => RiffTrivia.today();

  @override
  bool pauseMain() {
    final was = PlaybackUi.instance.playing.value;
    if (was) PlaybackService.instance.pause();
    return was;
  }

  @override
  void resumeMain() => PlaybackService.instance.play();

  @override
  void queueNext(TriviaRound r) =>
      PlaybackService.instance.queuePlayNext(RiffTrivia.songOf(r));

  @override
  void warn(Object e) => AppLog.w('trivia_screen', e);
}

final triviaRepositoryProvider =
    Provider<TriviaRepository>((ref) => const AppTriviaRepository());
