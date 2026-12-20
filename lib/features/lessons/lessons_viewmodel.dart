import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/lessons_repository.dart';

export '../../data/repositories/lessons_repository.dart'
    show LessonsRepository, Lesson, LessonStep, lessonsRepositoryProvider;

class LessonLogic {
  LessonLogic._();

  static String subtitle(Lesson l, int done) =>
      '${done == 0 ? 'Sin empezar' : 'Vas en la canción $done'}'
      '${l.curated ? ' · curada a mano' : ''}';

  static String source(Lesson l) => 'Lección · ${l.title}';
}

final lessonProgressProvider = FutureProvider.autoDispose
    .family<int, Lesson>((ref, l) => ref.watch(lessonsRepositoryProvider).progress(l));

final lessonStepsProvider = FutureProvider.autoDispose
    .family<List<LessonStep>, Lesson>((ref, l) => ref.watch(lessonsRepositoryProvider).steps(l));
