import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Letras e íconos reales para las capturas (sin esto, las pruebas dibujan
/// cuadros en vez de texto): los de la app y Roboto, la letra de Android,
/// que viene con Flutter.
Future<void> cargarFuentes() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final manifest =
      jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
  for (final f in manifest.cast<Map<String, dynamic>>()) {
    final loader = FontLoader(f['family'] as String);
    for (final a in (f['fonts'] as List).cast<Map<String, dynamic>>()) {
      loader.addFont(rootBundle.load(a['asset'] as String));
    }
    await loader.load();
  }

  final root = Platform.environment['FLUTTER_ROOT'];
  final dir = Directory('$root/bin/cache/artifacts/material_fonts');
  final files = dir
      .listSync()
      .whereType<File>()
      .where((f) => f.uri.pathSegments.last.startsWith('Roboto-'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  expect(files, isNotEmpty, reason: 'No está Roboto en ${dir.path}');
  // «FlutterTest» es la letra de cuadros que se usa cuando un texto no dice
  // su familia (algunos botones): se reemplaza por Roboto, como en Android.
  for (final family in const ['Roboto', 'FlutterTest']) {
    final loader = FontLoader(family);
    for (final f in files) {
      loader.addFont(f.readAsBytes().then(ByteData.sublistView));
    }
    await loader.load();
  }
}
