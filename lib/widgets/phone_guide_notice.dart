import 'package:flutter/material.dart';

import '../features/help/phone_guide_screen.dart';
import '../services/phone_guide.dart';
import '../theme/app_theme.dart';

/// Aviso de una sola vez en Inicio, solo en Xiaomi/Redmi/POCO: lleva a la
/// guía «Si la música se corta».
class PhoneGuideNotice extends StatefulWidget {
  const PhoneGuideNotice({super.key});

  @override
  State<PhoneGuideNotice> createState() => _PhoneGuideNoticeState();
}

class _PhoneGuideNoticeState extends State<PhoneGuideNotice> {
  bool _show = false;

  @override
  void initState() {
    super.initState();
    PhoneGuide.shouldNotice().then((v) {
      if (mounted && v) setState(() => _show = true);
    });
  }

  void _close() {
    setState(() => _show = false);
    PhoneGuide.noticeSeen();
  }

  @override
  Widget build(BuildContext context) {
    if (!_show) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
        decoration: BoxDecoration(
          color: context.palette.surface,
          borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
          border: Border.all(color: context.palette.outline),
        ),
        child: Row(children: [
          Icon(Icons.phone_android_rounded, color: context.palette.amber),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
                'En Xiaomi, activa «Inicio automático» para que la música no se corte.',
                style: TextStyle(fontSize: AppType.label, height: 1.3)),
          ),
          TextButton(
            onPressed: () {
              _close();
              Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => const PhoneGuideScreen()));
            },
            child: const Text('Ver cómo'),
          ),
          IconButton(
            tooltip: 'Cerrar',
            icon: const Icon(Icons.close_rounded),
            onPressed: _close,
          ),
        ]),
      ),
    );
  }
}
