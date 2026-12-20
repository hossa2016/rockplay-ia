import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/pogo_service.dart';

/// Pogo: el servidor en la red local para que otros agreguen canciones.
abstract interface class PogoRepository {
  /// Enciende Pogo; la dirección para el QR, o null sin wifi.
  Future<String?> start();
  Future<void> stop();

  /// Lo que han puesto los invitados.
  ValueListenable<List<String>> get log;
}

class AppPogoRepository implements PogoRepository {
  const AppPogoRepository();

  @override
  Future<String?> start() => PogoService.instance.start();

  @override
  Future<void> stop() => PogoService.instance.stop();

  @override
  ValueListenable<List<String>> get log => PogoService.instance.log;
}

final pogoRepositoryProvider =
    Provider<PogoRepository>((ref) => const AppPogoRepository());

/// Enciende Pogo al abrir la pantalla (sigue encendido al salir).
final pogoUrlProvider = FutureProvider.autoDispose<String?>(
    (ref) => ref.watch(pogoRepositoryProvider).start());
