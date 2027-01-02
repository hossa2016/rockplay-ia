import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/app_log.dart';
import '../services/update_check.dart';
import '../theme/app_theme.dart';
import 'liquid_glass.dart';

/// Aviso en Inicio cuando hay una versión nueva publicada en GitHub.
class UpdateBanner extends StatefulWidget {
  const UpdateBanner({super.key});

  @override
  State<UpdateBanner> createState() => _UpdateBannerState();
}

class _UpdateBannerState extends State<UpdateBanner> {
  final UpdateCheck _u = UpdateCheck.instance;

  @override
  void initState() {
    super.initState();
    _u.start();
  }

  Future<void> _download() async {
    try {
      await launchUrl(Uri.parse(UpdateCheck.apkUrl),
          mode: LaunchMode.externalApplication);
    } catch (e) {
      AppLog.w('update_banner', e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int?>(
      valueListenable: _u.available,
      builder: (context, n, _) {
        if (n == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
            decoration: BoxDecoration(
              color: glassFill(context, context.palette.surface),
              borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
              border: Border.all(color: glassEdge(context, context.palette.outline)),
            ),
            child: Row(children: [
              Icon(Icons.system_update_rounded, color: context.palette.red),
              const SizedBox(width: 12),
              Expanded(
                child: Text('Hay una versión nueva de la app (compilación $n).',
                    style: const TextStyle(fontSize: AppType.label, height: 1.3)),
              ),
              TextButton(onPressed: _download, child: const Text('Descargar')),
              IconButton(
                tooltip: 'Cerrar',
                icon: const Icon(Icons.close_rounded),
                onPressed: _u.close,
              ),
            ]),
          ),
        );
      },
    );
  }
}
