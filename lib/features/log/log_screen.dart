import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/app_theme.dart';
import 'log_viewmodel.dart';

/// Ajustes › Ayuda › Reportar un problema: lo que falló, para revisarlo o enviarlo.
///
/// «E» son errores; «W», avisos (algo falló pero la app siguió, por ejemplo
/// sin conexión). «Enviar» abre el menú de compartir (WhatsApp, correo...)
/// con la versión de la app y del teléfono arriba, para poder ayudarte.
class LogScreen extends ConsumerWidget {
  const LogScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(logViewModelProvider);
    final vm = ref.read(logViewModelProvider.notifier);
    final empty = s.lines.isEmpty;
    final shown = s.shown;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Registro y diagnóstico'),
        actions: [
          IconButton(
            tooltip: 'Borrar',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: empty ? null : vm.clear,
          ),
        ],
      ),
      floatingActionButton: empty
          ? null
          : FloatingActionButton.extended(
              onPressed: vm.send,
              icon: const Icon(Icons.send_rounded),
              label: Text(s.onlyPlayback ? 'Enviar informe' : 'Enviar'),
            ),
      body: Column(children: [
        ValueListenableBuilder<bool>(
          valueListenable: ref.read(logRepositoryProvider).cutDiag,
          builder: (_, on, __) => SwitchListTile(
            title: const Text('Diagnóstico del corte'),
            subtitle: Text(
                on
                    ? 'Anotando. Con la app abierta, apaga la pantalla 2 o 3 veces, espera a que vuelva a sonar y luego toca Enviar.'
                    : 'Anota con detalle qué pasa al apagar la pantalla con la app abierta. No cambia cómo suena.',
                style: TextStyle(color: context.palette.textDim)),
            value: on,
            onChanged: vm.setCutDiag,
          ),
        ),
        Expanded(child: _body(context, s, vm, empty, shown)),
      ]),
    );
  }

  Widget _body(BuildContext context, LogState s, LogViewModel vm, bool empty,
      List<String> shown) {
    return empty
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
                    child: Text('${s.errors} errores · ${s.warnings} avisos',
                        style: TextStyle(color: context.palette.textDim)),
                  ),
                  FilterChip(
                    label: const Text('Reproducción'),
                    selected: s.onlyPlayback,
                    onSelected: vm.setOnlyPlayback,
                  ),
                  const SizedBox(width: 6),
                  FilterChip(
                    label: const Text('Solo errores'),
                    selected: s.onlyErrors,
                    onSelected: vm.setOnlyErrors,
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
                        fontSize: AppType.caption,
                        color: LogLogic.isError(shown[i])
                            ? context.palette.amber
                            : context.palette.textDim,
                      ),
                    ),
                  ),
                ),
              ),
            ]);
  }
}
