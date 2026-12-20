import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/features/lessons/lessons_viewmodel.dart';

const _l = Lesson('blues', 'Del blues al grunge', 'brief');
const _c = Lesson('col', 'Rock colombiano', '', asset: 'x.json');

class _FakeLessons implements LessonsRepository {
  int stepsAsked = 0;
  final forgotten = <Lesson>[];
  (Lesson, int)? played;
  @override
  List<Lesson> lessons() => const [_l, _c];
  @override
  Future<int> progress(Lesson l) async => l == _l ? 3 : 0;
  @override
  Future<List<LessonStep>> steps(Lesson l) async {
    stepsAsked++;
    return const [LessonStep('Muddy Waters', 'Hoochie Coochie Man', 'Chicago, 1954')];
  }

  @override
  Future<void> forget(Lesson l) async => forgotten.add(l);
  @override
  Future<void> play(Lesson l, List<LessonStep> steps, int from) async => played = (l, from);
}

void main() {
  test('subtítulo y fuente', () {
    expect(LessonLogic.subtitle(_l, 0), 'Sin empezar');
    expect(LessonLogic.subtitle(_l, 4), 'Vas en la canción 4');
    expect(LessonLogic.subtitle(_c, 0), 'Sin empezar · curada a mano');
    expect(LessonLogic.source(_l), 'Lección · Del blues al grunge');
  });

  test('progreso y pasos por lección; regenerar vuelve a pedirlos', () async {
    final fake = _FakeLessons();
    final c = ProviderContainer(overrides: [lessonsRepositoryProvider.overrideWithValue(fake)]);
    addTearDown(c.dispose);
    c.listen(lessonStepsProvider(_l), (_, __) {});
    expect(await c.read(lessonProgressProvider(_l).future), 3);
    expect((await c.read(lessonStepsProvider(_l).future)).single.fact, 'Chicago, 1954');
    await fake.forget(_l);
    c.invalidate(lessonStepsProvider(_l));
    await c.read(lessonStepsProvider(_l).future);
    expect(fake.stepsAsked, 2);
  });
}
