import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../services/app_log.dart';
import '../theme/app_theme.dart';

/// Ajustes › Registro de errores: lo que falló, para revisarlo o enviarlo.
class LogScreen extends StatefulWidget {
  const LogScreen({super.key});

  @override
  State<LogScreen> createState() => _LogScreenState();
}

class _LogScreenState extends State<LogScreen> {
  @override
  Widget build(BuildContext context) {
    final lines = AppLog.lines.reversed.toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Registro de errores'),
        actions: [
          IconButton(
            tooltip: 'Compartir',
            icon: const Icon(Icons.share_rounded),
            onPressed: lines.isEmpty
                ? null
                : () => Share.share(AppLog.lines.join('\n')),
          ),
          IconButton(
            tooltip: 'Borrar',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: lines.isEmpty
                ? null
                : () async {
                    await AppLog.clear();
                    if (mounted) setState(() {});
                  },
          ),
        ],
      ),
      body: lines.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Sin errores registrados.',
                    style: TextStyle(color: AppColors.textDim)),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: lines.length,
              itemBuilder: (_, i) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: SelectableText(
                  lines[i],
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    color: lines[i].contains(' E [')
                        ? AppColors.amber
                        : AppColors.textDim,
                  ),
                ),
              ),
            ),
    );
  }
}
