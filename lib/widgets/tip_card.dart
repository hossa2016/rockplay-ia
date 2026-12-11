import 'package:flutter/material.dart';

import '../services/help_settings.dart';
import '../theme/app_theme.dart';
import '../services/prefs.dart';
import '../services/app_log.dart';

/// Consejo corto que aparece una sola vez en una pantalla.
class TipCard extends StatefulWidget {
  final String id;
  final String text;
  const TipCard({super.key, required this.id, required this.text});

  @override
  State<TipCard> createState() => _TipCardState();
}

class _TipCardState extends State<TipCard> {
  bool _seen = true;

  @override
  void initState() {
    super.initState();
    HelpSettings.tipSeen(widget.id).then((v) async {
      if (!v) {
        // Cada consejo sale solo las primeras 3 veces; luego se retira solo.
        try {
          final sp = await Prefs.get();
          final k = 'tip_views_${widget.id}';
          final n = (sp.getInt(k) ?? 0) + 1;
          await sp.setInt(k, n);
          if (n > 3) {
            await HelpSettings.markTip(widget.id, true);
            v = true;
          }
        } catch (e) { AppLog.w('tip_card', e); }
      }
      if (mounted) setState(() => _seen = v);
    });
  }

  Future<void> _close() async {
    setState(() => _seen = true);
    await HelpSettings.markTip(widget.id, true);
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: HelpSettings.showTips,
      builder: (context, on, _) {
        // Los consejos de una sola vez salen aunque las explicaciones de
        // Ajustes estén apagadas.
        final once = HelpSettings.onceTips.contains(widget.id);
        if ((!on && !once) || _seen) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 8, 2, 8),
            decoration: BoxDecoration(
              color: context.palette.amberTint,
              borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
              border:
                  Border.all(color: context.palette.amberLine),
            ),
            child: Row(children: [
              Icon(Icons.lightbulb_outline_rounded,
                  color: context.palette.amber, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(widget.text,
                    style: const TextStyle(fontSize: AppType.bodySm, height: 1.35)),
              ),
              SizedBox(
                width: 48,
                height: 48,
                child: IconButton(
                  tooltip: 'Entendido',
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: _close,
                ),
              ),
            ]),
          ),
        );
      },
    );
  }
}
