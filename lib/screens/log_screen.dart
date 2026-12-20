import 'dart:io';

import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:share_plus/share_plus.dart';

import '../services/app_log.dart';
import '../services/music_mode.dart';
import '../theme/app_theme.dart';

/// Ajustes › Ayuda › Reportar un problema: lo que falló, para revisarlo o enviarlo.
///
/// «E» son errores; «W», avisos (algo falló pero la app siguió, por ejemplo
/// sin conexión). «Enviar» abre el menú de compartir (WhatsApp, correo...)
/// con la versión de la app y del teléfono arriba, para poder ayudarte.
class LogScreen extends StatefulWidget {
  /// Lo que va en el reporte: las últimas [max] líneas, la más reciente
  /// primero. Si WhatsApp o el pegado cortan el texto, se pierde lo viejo y
  /// no lo que acaba de pasar.
  static List<String> forReport(List<String> lines, {int max = 150}) =>
      lines.reversed.take(max).toList();

  const LogScreen({super.key});

  @override
  State<LogScreen> createState() => _LogScreenState();
}

class _LogScreenState extends State<LogScreen> {
  bool _onlyErrors = false;

  static bool _isError(String l) => l.contains(' E [');
  static bool _isWarn(String l) => l.contains(' W [');

  /// Encabezado del reporte: versión, compilación, Android y modo.
  static Future<String> _header() async {
    var app = 'RockPlay IA';
    try {
      final p = await PackageInfo.fromPlatform();
      app = '${p.appName} ${p.version} (compilación ${p.buildNumber})';
    } catch (e) { AppLog.w('log_screen', e); }
    final mode = MusicModeService.general ? 'Pulso' : 'Rock';
    return 'Reporte de $app\n'
        'Teléfono: ${Platform.operatingSystem} ${Platform.operatingSystemVersion}\n'
        'Modo: $mode\n'
        'Fecha: ${DateTime.now().toString().substring(0, 16)}\n'
        '----';
  }

  Future<void> _send(List<String> lines) async {
    final text = '${await _header()}\n(lo más reciente primero)\n'
        '${LogScreen.forReport(lines).join('\n')}';
    await SharePlus.instance
        .share(ShareParams(text: text, subject: 'Registro de RockPlay IA'));
  }

  @override
  Widget build(BuildContext context) {
    final all = AppLog.lines;
    final errors = all.where(_isError).length;
    final warns = all.where(_isWarn).length;
    final shown = (_onlyErrors ? all.where(_isError) : all).toList().reversed.toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Registro de errores'),
        actions: [
          IconButton(
            tooltip: 'Borrar',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: all.isEmpty
                ? null
                : () async {
                    await AppLog.clear();
                    if (mounted) setState(() {});
                  },
          ),
        ],
      ),
      floatingActionButton: all.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _send(all),
              icon: const Icon(Icons.send_rounded),
              label: const Text('Enviar'),
            ),
      body: all.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Sin errores registrados.',
                    style: TextStyle(color: context.palette.textDim)),
              ),
            )
          : Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Row(children: [
                  Expanded(
                    child: Text('$errors errores · $warns avisos',
                        style: TextStyle(color: context.palette.textDim)),
                  ),
                  FilterChip(
                    label: const Text('Solo errores'),
                    selected: _onlyErrors,
                    onSelected: (v) => setState(() => _onlyErrors = v),
                  ),
                ]),
              ),
              Expanded(
                child: ListView.builder(
                  // Espacio abajo para que el botón Enviar no tape la última línea.
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
                  itemCount: shown.length,
                  itemBuilder: (_, i) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: SelectableText(
                      shown[i],
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                        color: _isError(shown[i])
                            ? context.palette.amber
                            : context.palette.textDim,
                      ),
                    ),
                  ),
                ),
              ),
            ]),
    );
  }
}
