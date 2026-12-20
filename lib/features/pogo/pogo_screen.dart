import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../data/repositories/pogo_repository.dart';
import '../../theme/app_theme.dart';

/// Pogo: los demás escanean el QR y agregan canciones a tu cola desde su
/// navegador. Sigue encendido al salir (la fiesta no se corta por mirar
/// otra pantalla); se apaga con el botón o solo tras 30 min sin uso.
class PogoScreen extends ConsumerWidget {
  const PogoScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(pogoUrlProvider);
    final starting = a.isLoading;
    final url = a.value;
    final pogo = ref.read(pogoRepositoryProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Pogo: escuchar en grupo')),
      body: starting
          ? const Center(child: CircularProgressIndicator())
          : url == null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                        'Conéctate a un wifi: Pogo funciona en la red local, así tus amigos agregan canciones desde su teléfono.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: context.palette.textDim, height: 1.4)),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  children: [
                    Text('Que escaneen este código (mismo wifi). Cada uno puede poner 3 canciones cada 10 minutos.',
                        style: TextStyle(color: context.palette.textDim, height: 1.4)),
                    const SizedBox(height: 8),
                    // La página va por http en la red local: en un wifi
                    // público, quien vea el código (o espíe la red) entra.
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Icon(Icons.wifi_lock_rounded, size: 18, color: context.palette.amber),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                            'Úsalo en tu casa o en un wifi de confianza. En un wifi público (café, centro comercial) cualquiera en esa red podría entrar y poner canciones.',
                            style: TextStyle(
                                color: context.palette.textDim,
                                fontSize: AppType.label,
                                height: 1.4)),
                      ),
                    ]),
                    const SizedBox(height: 16),
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        color: Colors.white,
                        child: QrImageView(
                          data: url,
                          size: 230,
                          semanticsLabel: 'Código QR de Pogo',
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Center(
                      child: SelectableText(url,
                          style: TextStyle(color: context.palette.textDim)),
                    ),
                    const SizedBox(height: 16),
                    const Text('Lo que han puesto',
                        style: TextStyle(fontWeight: FontWeight.w800)),
                    ValueListenableBuilder<List<String>>(
                      valueListenable: pogo.log,
                      builder: (context, l, _) => Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (l.isEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text('Todavía nada.',
                                  style: TextStyle(color: context.palette.textDim)),
                            ),
                          for (final e in l)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(e),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    FilledButton.tonalIcon(
                      onPressed: () async {
                        await pogo.stop();
                        if (context.mounted) Navigator.of(context).pop();
                      },
                      icon: const Icon(Icons.power_settings_new_rounded),
                      label: const Text('Apagar Pogo'),
                    ),
                    const SizedBox(height: 8),
                    Text('Puedes salir de esta pantalla: Pogo sigue encendido hasta que lo apagues o pasen 30 minutos sin uso.',
                        style: TextStyle(color: context.palette.textFaint, fontSize: AppType.caption)),
                  ],
                ),
    );
  }
}
