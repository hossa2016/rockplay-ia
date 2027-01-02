import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/app_theme.dart';
import '../../widgets/card_share.dart';
import 'live_viewmodel.dart';
import '../../widgets/state_views.dart';
import '../../widgets/liquid_glass.dart';

/// Pasaporte de conciertos: un sello por cada concierto al que fuiste, con
/// las canciones que sonaron y tu puntaje en la quiniela.
class PassportScreen extends ConsumerWidget {
  const PassportScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(passportProvider).value;
    return Scaffold(
      appBar: AppBar(title: const Text('Mi pasaporte de conciertos')),
      body: l == null
          ? const SkeletonList()
          : l.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Todavía no hay sellos. Después de un concierto, abre «Prepárate» '
                      'de esa banda y toca «Fui: sellar en mi pasaporte».',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: context.palette.textDim, height: 1.4),
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  children: [
                    Text(PassportLogic.summary(l),
                        style: context.type.oswald(20).copyWith(color: AppColors.text)),
                    const SizedBox(height: 4),
                    TextButton.icon(
                      style: TextButton.styleFrom(alignment: Alignment.centerLeft),
                      onPressed: () {
                        final c = PassportLogic.card(l);
                        showCardShare(context,
                            kicker: c.kicker, title: c.title, lines: c.lines, text: c.text);
                      },
                      icon: const Icon(Icons.share_rounded, size: 18),
                      label: const Text('Compartir'),
                    ),
                    const SizedBox(height: 8),
                    for (final s in l) _StampCard(s),
                  ],
                ),
    );
  }
}

class _StampCard extends StatelessWidget {
  final Stamp s;
  const _StampCard(this.s);

  @override
  Widget build(BuildContext context) {
    final extra = PassportLogic.extra(s);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: glassFill(context, context.palette.surface),
        borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
        border: Border.all(color: context.palette.amber.withValues(alpha: 0.5)),
      ),
      child: Row(children: [
        Icon(Icons.approval_rounded, color: context.palette.amber, size: 32),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(s.band, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppType.bodyLg)),
            Text(PassportLogic.where(s), style: TextStyle(color: context.palette.textDim)),
            if (extra.isNotEmpty)
              Text(extra,
                  style: TextStyle(color: context.palette.textFaint, fontSize: AppType.caption)),
          ]),
        ),
      ]),
    );
  }
}
