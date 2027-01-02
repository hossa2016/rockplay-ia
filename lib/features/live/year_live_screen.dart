import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/app_theme.dart';
import '../../widgets/card_share.dart';
import 'live_viewmodel.dart';
import '../../widgets/state_views.dart';
import '../../widgets/liquid_glass.dart';

/// «Tu año en vivo»: los conciertos del año (pasaporte), los puntos de la
/// quiniela y lo que más escuchaste, en una tarjeta para compartir.
class YearLiveScreen extends ConsumerWidget {
  const YearLiveScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final y = ref.watch(yearLiveProvider).value;
    final year = ref.watch(liveRepositoryProvider).now().year;
    return Scaffold(
      appBar: AppBar(title: Text('Tu $year en vivo')),
      body: y == null
          ? const SkeletonList()
          : ListView(padding: const EdgeInsets.all(20), children: [
              Text('${y.stamps.length}',
                  style: const TextStyle(fontSize: 56, fontWeight: FontWeight.w900, height: 1)),
              Text(y.stamps.length == 1 ? 'concierto este año' : 'conciertos este año',
                  style: TextStyle(color: context.palette.textDim, fontSize: AppType.bodyLg)),
              const SizedBox(height: 16),
              if (y.stamps.isEmpty)
                Text(
                    'Todavía no hay sellos este año. Después de un concierto, en Prepárate toca «Fui» para ponerle el sello a tu pasaporte.',
                    style: TextStyle(color: context.palette.textDim, height: 1.4)),
              for (final s in y.stamps)
                GlassRow(margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 3), child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.confirmation_number_outlined),
                  title: Text(s.band, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(YearLive.subtitle(s),
                      style: TextStyle(color: context.palette.textDim)),
                  trailing: s.points > 0 ? Text('${s.points} pts') : null,
                )),
              const SizedBox(height: 12),
              if (y.cities.length > 1) Text('Ciudades: ${y.cities.join(', ')}'),
              if (y.points > 0) Text('Puntos de quiniela: ${y.points}'),
              if (y.top.isNotEmpty) ...[
                const SizedBox(height: 16),
                const Text('Lo que más escuchaste', style: TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                for (var i = 0; i < y.top.length; i++)
                  Text('${i + 1}. ${y.top[i].name} · ${y.top[i].count} veces'),
                Text('${y.plays} canciones en el año',
                    style: TextStyle(color: context.palette.textFaint, fontSize: AppType.caption)),
              ],
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: () {
                  final c = y.card;
                  showCardShare(context,
                      kicker: c.kicker, title: c.title, lines: c.lines, text: c.text);
                },
                icon: const Icon(Icons.ios_share_rounded),
                label: const Text('Compartir mi año'),
              ),
            ]),
    );
  }
}
