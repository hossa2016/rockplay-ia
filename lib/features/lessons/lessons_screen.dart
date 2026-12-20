import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/app_theme.dart';
import '../../widgets/player_route.dart';
import 'lessons_viewmodel.dart';

/// Lecciones de historia: rutas escuchables con un dato narrado por el
/// locutor antes de cada canción, y el progreso guardado.
class LessonsScreen extends ConsumerWidget {
  const LessonsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(lessonsRepositoryProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Lecciones de historia')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Text('Escucha la historia: cada canción llega con un dato contado por el locutor.',
              style: TextStyle(color: context.palette.textDim, height: 1.4)),
          const SizedBox(height: 12),
          for (final l in repo.lessons())
            Consumer(
              builder: (context, ref, _) {
                final done = ref.watch(lessonProgressProvider(l)).value ?? 0;
                return Card(
                  child: ListTile(
                    leading: Icon(Icons.school_rounded, color: context.palette.amber),
                    title: Text(l.title,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(LessonLogic.subtitle(l, done),
                        style: TextStyle(color: context.palette.textDim)),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => LessonScreen(lesson: l))),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

class LessonScreen extends ConsumerWidget {
  final Lesson lesson;
  const LessonScreen({super.key, required this.lesson});

  Future<void> _play(WidgetRef ref, List<LessonStep> s, int from) async {
    if (s.isEmpty) return;
    nowSource.value = LessonLogic.source(lesson);
    await ref.read(lessonsRepositoryProvider).play(lesson, s, from);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(lessonStepsProvider(lesson));
    final s = a.isLoading ? null : (a.value ?? const <LessonStep>[]);
    final done = ref.watch(lessonProgressProvider(lesson)).value ?? 0;
    return Scaffold(
      appBar: AppBar(title: Text(lesson.title)),
      body: s == null
          ? const Center(child: CircularProgressIndicator())
          : s.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text('No pude armar la lección ahora (hace falta la IA).',
                        style: TextStyle(color: context.palette.textDim)),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  children: [
                    Row(children: [
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                          onPressed: () => _play(ref, s, 0),
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: const Text('Empezar'),
                        ),
                      ),
                      if (done > 0 && done < s.length) ...[
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                            onPressed: () => _play(ref, s, done),
                            child: Text('Seguir (${done + 1})'),
                          ),
                        ),
                      ],
                    ]),
                    const SizedBox(height: 12),
                    for (var i = 0; i < s.length; i++)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          backgroundColor:
                              i < done ? context.palette.amber : context.palette.surfaceHigh,
                          child: Text('${i + 1}',
                              style: TextStyle(
                                  color: i < done ? Colors.black : AppColors.text)),
                        ),
                        title: Text('${s[i].artist} – ${s[i].title}',
                            style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(s[i].fact,
                            style: TextStyle(color: context.palette.textDim, height: 1.35)),
                        onTap: () => _play(ref, s, i),
                      ),
                    Text(
                        lesson.curated
                            ? 'Ruta curada a mano.'
                            : 'Generada por IA. Cada canción se verificó en Deezer; los datos no los revisó una persona.',
                        style: TextStyle(
                            color: context.palette.textFaint, fontSize: AppType.caption)),
                    if (!lesson.curated)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: () async {
                            await ref.read(lessonsRepositoryProvider).forget(lesson);
                            ref.invalidate(lessonStepsProvider(lesson));
                          },
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text('Regenerar'),
                        ),
                      ),
                  ],
                ),
    );
  }
}
