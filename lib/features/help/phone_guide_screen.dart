import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/phone_repository.dart';
import '../../theme/app_theme.dart';
import '../../widgets/liquid_glass.dart';

/// Ajustes › Ayuda › Si la música se corta: 3 pasos para que el sistema no
/// cierre la app en segundo plano (sobre todo en Xiaomi).
class PhoneGuideScreen extends ConsumerWidget {
  const PhoneGuideScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final phone = ref.read(phoneRepositoryProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Si la música se corta')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Text(
            'Algunos teléfonos, sobre todo Xiaomi, Redmi y POCO, cierran las '
            'apps en segundo plano. Si la música se corta con la pantalla '
            'apagada o el despertador no suena después de reiniciar, revisa '
            'estos 3 pasos. La app no cambia nada sola: tú activas cada uno.',
            style: TextStyle(
                color: context.palette.textDim, height: 1.4, fontSize: AppType.body),
          ),
          const SizedBox(height: 16),
          _Step(
            n: 1,
            title: 'Inicio automático',
            text: 'Activa RockPlay en la lista de «Inicio automático». Así el '
                'sistema la deja seguir sonando y arrancar el despertador.',
            button: 'Abrir Inicio automático',
            onTap: phone.openAutostart,
          ),
          _Step(
            n: 2,
            title: 'Batería sin restricciones',
            text: 'En los ajustes de la app entra a «Ahorro de batería» (o '
                '«Batería») y elige «Sin restricciones».',
            button: 'Abrir ajustes de la app',
            onTap: phone.openBattery,
          ),
          const _Step(
            n: 3,
            title: 'Fijar la app en recientes',
            text: 'Abre las apps recientes, mantén presionada (o desliza hacia '
                'abajo) la tarjeta de RockPlay y toca el candado. Así no se '
                'cierra al limpiar la memoria.',
          ),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step(
      {required this.n,
      required this.title,
      required this.text,
      this.button,
      this.onTap});

  final int n;
  final String title;
  final String text;
  final String? button;
  final Future<void> Function()? onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: glassFill(context, context.palette.surface),
        borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
        border: Border.all(color: glassEdge(context, context.palette.outline)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CircleAvatar(
          radius: 14,
          backgroundColor: context.palette.red,
          child: Text('$n',
              style: const TextStyle(
                  color: Colors.white, fontWeight: FontWeight.w700)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                style: const TextStyle(
                    fontWeight: FontWeight.w700, fontSize: AppType.body)),
            const SizedBox(height: 4),
            Text(text,
                style: TextStyle(
                    color: context.palette.textDim,
                    height: 1.35,
                    fontSize: AppType.label)),
            if (button != null && onTap != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: OutlinedButton(onPressed: onTap, child: Text(button!)),
              ),
          ]),
        ),
      ]),
    );
  }
}
