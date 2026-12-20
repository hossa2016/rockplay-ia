// Reglas de arquitectura que se revisan solas (auditoría A1/A7).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Archivo → archivos de lib/ que importa (los `part` cuentan como su dueño).
Map<String, Set<String>> _graph() {
  final files = Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .map((f) => f.path.replaceAll('\\', '/'))
      .toList();
  final owner = <String, String>{};
  final partOf = RegExp(r"^part of '([^']+)';", multiLine: true);
  for (final f in files) {
    final m = partOf.firstMatch(File(f).readAsStringSync());
    if (m != null) owner[f] = _resolve(f, m.group(1)!);
  }
  String own(String f) => owner[f] ?? f;
  final imp = RegExp(r"^import '([^']+)'", multiLine: true);
  final g = <String, Set<String>>{};
  for (final f in files) {
    final from = own(f);
    g.putIfAbsent(from, () => <String>{});
    for (final m in imp.allMatches(File(f).readAsStringSync())) {
      final u = m.group(1)!;
      String? to;
      if (u.startsWith('package:rockplay/')) {
        to = 'lib/${u.substring('package:rockplay/'.length)}';
      } else if (!u.startsWith('package:') && !u.startsWith('dart:')) {
        to = _resolve(f, u);
      }
      if (to != null) g[from]!.add(own(to));
    }
  }
  return g;
}

String _resolve(String from, String rel) {
  final parts = from.split('/')..removeLast();
  for (final p in rel.split('/')) {
    if (p == '..') {
      parts.removeLast();
    } else if (p != '.') {
      parts.add(p);
    }
  }
  return parts.join('/');
}

void main() {
  test('no hay ciclos de imports en lib/', () {
    final g = _graph();
    // Tarjan: componentes fuertemente conexos de más de un archivo.
    var n = 0;
    final idx = <String, int>{}, low = <String, int>{};
    final stack = <String>[], on = <String>{};
    final cycles = <List<String>>[];
    void visit(String v) {
      idx[v] = low[v] = n++;
      stack.add(v);
      on.add(v);
      for (final w in g[v] ?? const <String>{}) {
        if (!idx.containsKey(w)) {
          visit(w);
          low[v] = low[v]! < low[w]! ? low[v]! : low[w]!;
        } else if (on.contains(w)) {
          low[v] = low[v]! < idx[w]! ? low[v]! : idx[w]!;
        }
      }
      if (low[v] == idx[v]) {
        final comp = <String>[];
        String w;
        do {
          w = stack.removeLast();
          on.remove(w);
          comp.add(w);
        } while (w != v);
        if (comp.length > 1) cycles.add(comp..sort());
      }
    }

    for (final v in g.keys) {
      if (!idx.containsKey(v)) visit(v);
    }
    expect(cycles, isEmpty,
        reason: 'Ciclos de imports (rómpelos con core/ o inyectando):\n'
            '${cycles.map((c) => c.join(' ↔ ')).join('\n')}');
  });

  test('core/ no depende de pantallas ni de features', () {
    final g = _graph();
    final bad = [
      for (final e in g.entries)
        if (e.key.startsWith('lib/core/'))
          for (final t in e.value)
            if (t.startsWith('lib/screens/') || t.startsWith('lib/features/'))
              '${e.key} → $t'
    ];
    expect(bad, isEmpty, reason: bad.join('\n'));
  });

  // A7: features/ no habla con lib/services directamente.
  // - Los ViewModels piden los datos a lib/data/repositories y solo usan
  //   utilidades sin datos guardados ni red.
  // - Las pantallas todavía usan algunos servicios (reproductor, descargas,
  //   avisos). Esta lista es el máximo: puede bajar, nunca subir. Para
  //   algo nuevo, agrégalo a un repositorio.
  const vmAllowed = {
    'app_log',
    'music_mode',
    'text_norm',
    'day_part',
    'cover_color'
  };
  const screenAllowed = <String, Set<String>>{
    'features/concerts/concerts_screen.dart': {'music_mode', 'radar_service'},
    'features/home/home_screen.dart': {
      'artist_info_service',
      'block_service',
      'text_norm',
      'mix_service',
      'day_part',
      'music_mode',
      'playback_ui',
      'data_saver',
      'radio_service',
      'backup_service',
      'local_scene',
      'release_watch',
      'download_service',
      'recent_sources',
      'app_log'
    },
    'features/library/library_screen.dart': {
      'download_service',
      'radar_service',
      'artist_info_service',
      'playlist_service',
      'music_mode',
      'import_service',
      'app_log'
    },
    'features/player/player_screen.dart': {
      'auto_save',
      'download_service',
      'auto_continue',
      'cover_color',
      'embed_bridge',
      'share_service',
      'track_info_service',
      'block_service',
      'mix_service',
      'dj_voice',
      'playback_service',
      'playback_ui',
      'radio_service',
      'radio_now',
      'artist_info_service',
      'help_settings',
      'cast_service',
      'app_log'
    },
    'features/search/search_screen.dart': {
      'music_mode',
      'lyrics_service',
      'mix_service'
    },
    'features/shell/main_shell.dart': {
      'concert_service',
      'stats_service',
      'mix_service',
      'alarm_service',
      'help_settings',
      'radio_service',
      'intro_day',
      'pocket_mode',
      'radar_service',
      'app_log'
    },
  };

  test('features/ usa servicios solo por repositorios (o los ya permitidos)',
      () {
    final bad = <String>[];
    for (final e in _graph().entries) {
      if (!e.key.startsWith('lib/features/')) continue;
      final file = e.key.substring(4);
      final allowed = file.endsWith('_viewmodel.dart')
          ? vmAllowed
          : (screenAllowed[file] ?? const <String>{});
      for (final t in e.value) {
        if (!t.startsWith('lib/services/')) continue;
        final name =
            t.substring('lib/services/'.length).replaceAll('.dart', '');
        if (!allowed.contains(name)) bad.add('$file → services/$name');
      }
    }
    expect(bad, isEmpty,
        reason:
            'Pídelo por un repositorio de lib/data/repositories:\n${bad.join('\n')}');
  });

  test('las pantallas leen el estilo del tema, no de clases estáticas', () {
    // AppColors/AppLook/AppType/AppShadow con valores del estilo solo se
    // usan donde no hay BuildContext. En pantallas y widgets va
    // context.palette / context.look / context.type, que se repintan solos.
    final rx = RegExp(
        r'AppColors\.(bg|surface|surfaceHigh|outline|red|redBtn|redDeep|amber|primary|secondary|textDim|textFaint|redText|redSoft|surfaceWarm|borderAccent|amberTint|amberLine|navLine|accent|heroGradient)\b'
        r'|AppLook\.|AppShadow\.|AppPalettes\.'
        r'|AppType\.(head|brand|oswald|overline|overlineOnAccent)\b');
    // Datos o estado inicial sin BuildContext (se recalculan al usarse).
    const allowed = {
      'lib/features/home/home_viewmodel.dart',
      'lib/features/player/player_viewmodel.dart',
      'lib/features/player/player_screen.dart',
      'lib/features/song_list/song_list_screen.dart',
    };
    final bad = <String>[];
    for (final dir in ['lib/features', 'lib/widgets', 'lib/core']) {
      for (final f in Directory(dir).listSync(recursive: true).whereType<File>()) {
        if (!f.path.endsWith('.dart') || allowed.contains(f.path)) continue;
        final lines = f.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          if (rx.hasMatch(lines[i])) bad.add('${f.path}:${i + 1}');
        }
      }
    }
    expect(bad, isEmpty);
  });

  test('no vuelven las pantallas sueltas en lib/screens', () {
    // Fase 2 · paso 8: las 31 pantallas pasaron a lib/features con su
    // repositorio. Una pantalla nueva va en su carpeta de features.
    expect(Directory('lib/screens').existsSync(), isFalse);
  });

  test('features y widgets no escriben colores sueltos (van en el tema o en Swatch)', () {
    final bad = <String>[];
    for (final f in [
      ...Directory('lib/features').listSync(recursive: true),
      ...Directory('lib/widgets').listSync(recursive: true),
    ].whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (lines[i].contains('Color(0x')) bad.add('${f.path}:${i + 1}');
      }
    }
    expect(bad, isEmpty,
        reason: 'Usa context.palette o un nombre de lib/theme/swatch.dart:\n${bad.join('\n')}');
  });

  test('tamaños de letra de la escala (AppType), salvo números gigantes', () {
    // Solo las cifras de portada (30 o más) van con su tamaño propio.
    final rx = RegExp(r'fontSize: (\d+)(?![\d.])');
    final bad = <String>[];
    for (final f in [
      ...Directory('lib/features').listSync(recursive: true),
      ...Directory('lib/widgets').listSync(recursive: true),
    ].whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        for (final m in rx.allMatches(lines[i])) {
          if (int.parse(m.group(1)!) < 30) bad.add('${f.path}:${i + 1}');
        }
      }
    }
    expect(bad, isEmpty, reason: 'Usa AppType.*:\n${bad.join('\n')}');
  });
}
