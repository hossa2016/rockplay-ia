import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/lesson_narrator.dart';
import '../../services/playback_service.dart';
import '../../services/rock_history.dart';

export '../../services/rock_history.dart' show Lesson, LessonStep;

/// Lecciones de historia: rutas escuchables con un dato narrado antes de
/// cada canción.
abstract interface class LessonsRepository {
  List<Lesson> lessons();

  /// En qué canción vas (0 = sin empezar).
  Future<int> progress(Lesson l);
  Future<List<LessonStep>> steps(Lesson l);

  /// Borra la lección generada por IA para pedirla de nuevo.
  Future<void> forget(Lesson l);

  /// Suena desde [from] con el locutor contando el dato de cada canción.
  Future<void> play(Lesson l, List<LessonStep> steps, int from);
}

class AppLessonsRepository implements LessonsRepository {
  const AppLessonsRepository();

  @override
  List<Lesson> lessons() => RockHistory.lessons;

  @override
  Future<int> progress(Lesson l) => RockHistory.progress(l);

  @override
  Future<List<LessonStep>> steps(Lesson l) => RockHistory.steps(l);

  @override
  Future<void> forget(Lesson l) => RockHistory.forgetLesson(l);

  @override
  Future<void> play(Lesson l, List<LessonStep> steps, int from) {
    LessonNarrator.start(l, steps);
    return PlaybackService.instance.playQueue([for (final x in steps) x.song], from);
  }
}

final lessonsRepositoryProvider =
    Provider<LessonsRepository>((ref) => const AppLessonsRepository());
