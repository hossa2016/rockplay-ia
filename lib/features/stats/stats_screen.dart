import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_navigator.dart';
import '../../theme/app_theme.dart';
import '../../widgets/player_route.dart';
import '../../widgets/section_header.dart';
import '../../widgets/state_views.dart';
import '../live/passport_screen.dart';
import 'month_card_screen.dart';
import 'stats_viewmodel.dart';

/// Lo que más escuchas: artistas y canciones por semana, mes o siempre.
class StatsScreen extends ConsumerStatefulWidget {
  const StatsScreen({super.key});

  @override
  ConsumerState<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends ConsumerState<StatsScreen> {
  StatsViewModel get _vm => ref.read(statsViewModelProvider.notifier);

  Future<void> _clear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Borrar lo aprendido'),
        content: const Text(
            'Se borra el registro de lo que has escuchado (Tus números). Tus favoritos y listas no se tocan.'),
        actions: [
          TextButton(
              style: TextButton.styleFrom(foregroundColor: context.palette.textDim),
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancelar')),
          TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Borrar')),
        ],
      ),
    );
    if (ok != true) return;
    await _vm.clear();
  }

  Widget _summary(MonthSummary? m, IconData icon, String title, String more) {
    if (m == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Material(
        color: context.palette.surfaceHigh,
        borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          minVerticalPadding: 12,
          leading: Icon(icon, color: context.palette.amber),
          title: Text(context.look.title(title),
              style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text('${m.plays} escuchas · $more',
              style: TextStyle(color: context.palette.textDim)),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => MonthCardScreen(summary: m))),
        ),
      ),
    );
  }

  Widget _bar(String label, int count, int max, {VoidCallback? onTap}) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontWeight: FontWeight.w600, fontSize: AppType.bodySm)),
                ),
                const SizedBox(width: 12),
                Text('$count',
                    style: TextStyle(
                        color: context.palette.textDim,
                        fontFeatures: const [FontFeature.tabularFigures()])),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.xs),
              child: LinearProgressIndicator(
                value: max == 0 ? 0 : count / max,
                minHeight: 6,
                color: context.palette.redText,
                backgroundColor: const Color.fromRGBO(255, 255, 255, 0.08),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(statsViewModelProvider);
    final sum = ref.watch(summariesProvider).value;
    final artists = st.artists;
    final songs = st.songs;
    final plays = st.plays;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Volver',
                    icon: const Icon(Icons.arrow_back_rounded),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const PageHeader(
                title: 'Tus números',
                subtitle: 'Lo que más escuchas y lo que la app sabe de tu gusto'),
            // Bitácora de discos y pasaporte de conciertos.
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => const PassportScreen())),
                  icon: const Icon(Icons.badge_outlined),
                  label: const Text('Pasaporte de conciertos'),
                ),
              ]),
            ),
            // «Tu año en rock» (solo en diciembre y enero).
            _summary(sum?.year, Icons.emoji_events_rounded,
                'Tu ${sum?.year?.month} en rock', 'ver tu año'),
            // «Tu mes» (antes estaba entre los mixes diarios de Inicio).
            _summary(sum?.month, Icons.insights_rounded, 'Tu ${sum?.month?.month}',
                'ver tu resumen'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 8,
                children: [
                  for (var i = 0; i < 3; i++)
                    ChoiceChip(
                      label: Text(StatsLogic.ranges[i]),
                      selected: st.range == i,
                      onSelected: (_) => _vm.setRange(i),
                    ),
                ],
              ),
            ),
            if (st.loading)
              const SkeletonList(count: 6, shrinkWrap: true)
            else if (plays.isEmpty)
              const StateMessage(
                icon: Icons.insights_rounded,
                title: 'Todavía sin datos',
                message:
                    'No hay canciones en este período. Escucha música y vuelve aquí.',
              )
            else ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
                // El dato principal, grande; la explicación, debajo.
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('${plays.length}',
                        style: context.type.oswald(48, height: 1.0)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                            st.countText,
                            style: TextStyle(
                                fontSize: AppType.body,
                                color: context.palette.textDim)),
                      ),
                    ),
                  ],
                ),
              ),
              const SectionTitle('Artistas más escuchados'),
              for (final a in artists)
                _bar(a.name, a.count, artists.first.count,
                    onTap: () => AppNavigator.openArtist(context, a.name)),
              const SectionTitle('Canciones más escuchadas'),
              for (final s in songs)
                _bar(s.name, s.count, songs.first.count,
                    onTap: s.sample == null
                        ? null
                        : () => playSongs(
                            context, [for (final x in songs) StatsLogic.song(x.sample!)],
                            songs.indexOf(s))),
            ],
            const SizedBox(height: 16),
            // Antes «Tu gusto» era otra pantalla con lo mismo: ahora vive aquí.
            const SectionTitle('Lo que aprende el asistente'),
            SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              title: const Text('Aprender de lo que escucho'),
              subtitle: Text(
                  'Usa tus escuchas para personalizar listas y mixes. No sale de tu teléfono, salvo nombres de artistas al pedir una lista a la IA.',
                  style: TextStyle(color: context.palette.textDim)),
              value: st.learn,
              onChanged: _vm.setLearn,
            ),
            if (st.pattern.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                child: Row(children: [
                  Icon(Icons.schedule_rounded, size: 18, color: context.palette.textDim),
                  const SizedBox(width: 8),
                  Expanded(
                      child: Text(st.pattern,
                          style: TextStyle(color: AppColors.textBody))),
                ]),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: _clear,
                  child: Text('Borrar lo aprendido',
                      style: TextStyle(color: context.palette.redText)),
                ),
              ),
            ),

          ],
        ),
      ),
    );
  }
}
