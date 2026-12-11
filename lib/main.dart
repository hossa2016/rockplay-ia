import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'services/playback_service.dart';
import 'app_bootstrap.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppBootstrap.run();
  // ProviderScope: raíz de Riverpod (ver lib/core/providers.dart).
  runApp(const ProviderScope(child: RockPlayApp()));
  // Permisos con la app ya en pantalla, después de la intro.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    Future<void>.delayed(const Duration(milliseconds: 2500),
        PlaybackService.instance.askPermissions);
  });
}
