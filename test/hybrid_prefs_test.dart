import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/services/prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('migra las claves grandes a archivos y las sigue leyendo', () async {
    SharedPreferences.setMockInitialValues({
      'plays_v1': '[1,2,3]',
      'history': '["a"]',
      'g_favorites': '["x"]',
      'app_style': 'cristal',
    });
    final sp = await SharedPreferences.getInstance();
    final dir = await Directory.systemTemp.createTemp('prefs_big');
    final h = (await HybridPrefs.open(sp, dir))!;
    expect(sp.containsKey('plays_v1'), isFalse); // salió de SharedPreferences
    expect(h.getString('plays_v1'), '[1,2,3]');
    expect(h.getString('g_favorites'), '["x"]');
    expect(h.getString('app_style'), 'cristal');
    expect(h.getKeys(), containsAll(['plays_v1', 'history', 'app_style']));

    await h.setString('queue_v1', '{"i":0}');
    await h.remove('history');
    // Otra apertura lee lo mismo desde los archivos.
    final h2 = (await HybridPrefs.open(sp, dir))!;
    expect(h2.getString('queue_v1'), '{"i":0}');
    expect(h2.containsKey('history'), isFalse);
    expect(h2.getString('plays_v1'), '[1,2,3]');
    await dir.delete(recursive: true);
  });
}
