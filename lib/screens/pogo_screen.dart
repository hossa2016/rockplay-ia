import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../services/pogo_service.dart';
import '../theme/app_theme.dart';

/// Pogo: los demás escanean el QR y agregan canciones a tu cola desde su
/// navegador. Se apaga al salir de esta pantalla.
class PogoScreen extends StatefulWidget {
  const PogoScreen({super.key});

  @override
  State<PogoScreen> createState() => _PogoScreenState();
}

class _PogoScreenState extends State<PogoScreen> {
  bool _starting = true;
  String? _url;

  @override
  void initState() {
    super.initState();
    PogoService.instance.start().then((u) {
      if (mounted) {
        setState(() {
          _url = u;
          _starting = false;
        });
      }
    });
  }

  @override
  void dispose() {
    PogoService.instance.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Pogo: escuchar en grupo')),
      body: _starting
          ? const Center(child: CircularProgressIndicator())
          : _url == null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                        'Conéctate a un wifi: Pogo funciona en la red local, así tus amigos agregan canciones desde su teléfono.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.textDim, height: 1.4)),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  children: [
                    Text('Que escaneen este código (mismo wifi). Cada uno puede poner 3 canciones cada 10 minutos.',
                        style: TextStyle(color: AppColors.textDim, height: 1.4)),
                    const SizedBox(height: 16),
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        color: Colors.white,
                        child: QrImageView(
                          data: _url!,
                          size: 230,
                          semanticsLabel: 'Código QR de Pogo',
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Center(
                      child: SelectableText(_url!,
                          style: TextStyle(color: AppColors.textDim)),
                    ),
                    const SizedBox(height: 16),
                    const Text('Lo que han puesto',
                        style: TextStyle(fontWeight: FontWeight.w800)),
                    ValueListenableBuilder<List<String>>(
                      valueListenable: PogoService.instance.log,
                      builder: (context, l, _) => Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (l.isEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text('Todavía nada.',
                                  style: TextStyle(color: AppColors.textDim)),
                            ),
                          for (final e in l)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(e),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text('Pogo se apaga al salir de esta pantalla o tras 30 minutos sin uso.',
                        style: TextStyle(color: AppColors.textFaint, fontSize: AppType.caption)),
                  ],
                ),
    );
  }
}
