import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import '../models/song.dart';
import 'ai_client.dart';
import 'ai_json.dart';
import 'artist_info_service.dart';
import 'deezer_service.dart';
import 'music_mode.dart';
import 'prefs.dart';
import 'app_log.dart';

/// Un artista relacionado en el árbol, con la razón.
class RiffLink {
  final String artist;
  final String why;
  const RiffLink(this.artist, this.why);
}

/// Árbol del riff de un artista: de quién viene y a quién influyó.
class RiffTree {
  final List<RiffLink> roots;
  final List<RiffLink> heirs;
  const RiffTree(this.roots, this.heirs);
  bool get isEmpty => roots.isEmpty && heirs.isEmpty;
}

/// Un paso de una lección: canción + dato que narra el locutor.
class LessonStep {
  final String artist;
  final String title;
  final String fact;
  const LessonStep(this.artist, this.title, this.fact);
  Song get song => Song(title: title, artist: artist, query: '$artist $title');
}

/// Una ruta de historia («Del blues al grunge en 20 canciones»).
class Lesson {
  final String id;
  final String title;
  final String brief; // qué pedirle a la IA
  /// Curada a mano (archivo del repo): no la genera la IA.
  final String? asset;
  const Lesson(this.id, this.title, this.brief, {this.asset});
  bool get curated => asset != null;
}

/// Árbol del riff y lecciones de historia narradas.
///
/// Todo lo genera la IA una vez y se guarda en el teléfono (no se gasta
/// cuota cada vez). Las lecciones guardan hasta qué paso llegaste.
class RockHistory {
  RockHistory._();

  static List<Lesson> get lessons => MusicModeService.general
      ? const [
          Lesson('salsa', 'La salsa: de Nueva York a Cali', 'la historia de la salsa desde Nueva York hasta Cali'),
          Lesson('vallenato', 'El vallenato en 15 canciones', 'la historia del vallenato de los juglares a hoy'),
          Lesson('reggaeton', 'Del dancehall al reguetón', 'cómo el dancehall y el rap en español llevaron al reguetón'),
          Lesson('pop80', 'El pop de los 80 a hoy', 'la evolución del pop desde los 80'),
          Lesson('colombia', 'Rock colombiano: de los 70 a Rock al Parque', '',
              asset: 'assets/lessons/rock_colombiano.json'),
        ]
      : const [
          Lesson('blues-grunge', 'Del blues al grunge en 20 canciones', 'el camino del blues al grunge'),
          Lesson('rocknroll', 'El nacimiento del rock and roll', 'los orígenes del rock and roll en los 50'),
          Lesson('punk', 'El punk en 15 canciones', 'la historia del punk de los 70 a hoy'),
          Lesson('metal', 'Metal: de Black Sabbath al nu metal', 'la evolución del heavy metal'),
          // Curada a mano: es la cara local de la app y no puede tener errores.
          Lesson('espanol', 'Rock en español: de los 80 a hoy', '',
              asset: 'assets/lessons/rock_espanol.json'),
          // Curada con fuentes colombianas (reemplaza a la de Medellín, que
          // la IA inventaba con facilidad).
          Lesson('colombia', 'Rock colombiano: de los 70 a Rock al Parque', '',
              asset: 'assets/lessons/rock_colombiano.json'),
        ];

  /// Cuánto dura lo generado por IA antes de volver a pedirlo.
  static const Duration _ttl = Duration(days: 30);

  static String _wrap(dynamic j) =>
      jsonEncode({'at': DateTime.now().millisecondsSinceEpoch, 'j': j});

  /// Lo guardado si no caducó (las cachés viejas, sin fecha, se renuevan).
  static dynamic _fresh(String? raw) {
    if (raw == null) return null;
    try {
      final m = jsonDecode(raw);
      if (m is Map && m['at'] is num &&
          DateTime.now().millisecondsSinceEpoch - (m['at'] as num) <
              _ttl.inMilliseconds) {
        return m['j'];
      }
    } catch (e) { AppLog.w('rock_history', e); }
    return null;
  }

  /// Borra lo generado para pedirlo de nuevo (botón «Regenerar»).
  static Future<void> forgetTree(String artist) async {
    final sp = await Prefs.get();
    await sp.remove(modeKey('riff_${artist.toLowerCase()}'));
  }

  static Future<void> forgetLesson(Lesson l) async {
    final sp = await Prefs.get();
    await sp.remove(modeKey('lesson_${l.id}'));
  }

  static String _n(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9áéíóúñü]'), '');

  /// Solo artistas que existen en Deezer con ese nombre (la IA a veces
  /// inventa o confunde nombres).
  static Future<List<RiffLink>> _verifyArtists(List<RiffLink> l) async {
    final out = <RiffLink>[];
    for (final e in l) {
      try {
        final a = await ArtistInfoService.instance.artist(e.artist);
        if (a != null && _n(a.name) == _n(e.artist)) {
          out.add(RiffLink(a.name, e.why));
        }
      } catch (e) { AppLog.w('rock_history', e); }
    }
    return out;
  }

  // ---- Árbol del riff ----

  static Future<RiffTree> tree(String artist) async {
    final ck = modeKey('riff_${artist.toLowerCase()}');
    final sp = await Prefs.get();
    final cached = _fresh(sp.getString(ck));
    if (cached != null) return _treeFrom(cached);
    final j = await AiJson.ask(
      feature: AiFeature.otros,
      'Eres historiador musical. Respondes SOLO JSON y solo con artistas '
          'reales y relaciones documentadas; si no sabes, deja la lista vacía.',
      'Artista: $artist.\nDame hasta 6 influencias principales (de quién viene '
          'su sonido) y hasta 6 herederos (artistas a los que influyó), cada uno '
          'con una razón de máximo 10 palabras.\nFormato: {"raices":[{"artista":"...",'
          '"por_que":"..."}],"herederos":[{"artista":"...","por_que":"..."}]}',
    );
    final raw = _treeFrom(j);
    // Se verifica cada artista en Deezer antes de mostrarlo y guardarlo.
    final t = RiffTree(
        await _verifyArtists(raw.roots), await _verifyArtists(raw.heirs));
    if (!t.isEmpty) {
      await sp.setString(
          ck,
          _wrap({
            'raices': [for (final e in t.roots) {'artista': e.artist, 'por_que': e.why}],
            'herederos': [for (final e in t.heirs) {'artista': e.artist, 'por_que': e.why}],
          }));
    }
    return t;
  }

  static RiffTree _treeFrom(dynamic j) {
    List<RiffLink> read(dynamic l) => [
          for (final e in (l is List ? l : const []))
            if (e is Map && '${e['artista'] ?? ''}'.trim().isNotEmpty)
              RiffLink('${e['artista']}'.trim(), '${e['por_que'] ?? ''}'.trim())
        ];
    if (j is! Map) return const RiffTree([], []);
    return RiffTree(read(j['raices']), read(j['herederos']));
  }

  // ---- Lecciones ----

  static Future<List<LessonStep>> steps(Lesson l) async {
    if (l.asset != null) {
      try {
        return _stepsFrom(jsonDecode(await rootBundle.loadString(l.asset!)));
      } catch (err) {
        AppLog.w('rock_history', err);
        return const [];
      }
    }
    final ck = modeKey('lesson_${l.id}');
    final sp = await Prefs.get();
    final cached = _fresh(sp.getString(ck));
    if (cached != null) return _stepsFrom(cached);
    final j = await AiJson.ask(
      feature: AiFeature.otros,
      'Eres locutor y profesor de historia de la música. Español neutro. '
          'Respondes SOLO JSON con canciones reales, en orden cronológico.',
      'Arma una lección escuchable sobre ${l.brief}: entre 12 y 20 canciones. '
          'Para cada una, un dato de 1 o 2 frases (año y por qué importa).\n'
          'Formato: {"pasos":[{"artista":"...","cancion":"...","dato":"..."}]}',
    );
    // Solo canciones que existen en Deezer: lo inventado se descarta.
    final s = <LessonStep>[];
    final dz = DeezerService();
    for (final x in _stepsFrom(j)) {
      if (await dz.trackExists(x.artist, x.title)) s.add(x);
    }
    if (s.length >= 5) {
      await sp.setString(ck, _wrap({
        'pasos': [
          for (final x in s) {'artista': x.artist, 'cancion': x.title, 'dato': x.fact}
        ]
      }));
    }
    return s.length >= 5 ? s : const [];
  }

  static List<LessonStep> _stepsFrom(dynamic j) {
    if (j is! Map) return const [];
    return [
      for (final e in (j['pasos'] as List? ?? const []))
        if (e is Map &&
            '${e['artista'] ?? ''}'.trim().isNotEmpty &&
            '${e['cancion'] ?? ''}'.trim().isNotEmpty)
          LessonStep('${e['artista']}'.trim(), '${e['cancion']}'.trim(),
              '${e['dato'] ?? ''}'.trim())
    ];
  }

  static Future<int> progress(Lesson l) async {
    final sp = await Prefs.get();
    return sp.getInt(modeKey('lesson_done_${l.id}')) ?? 0;
  }

  static Future<void> setProgress(Lesson l, int n) async {
    final sp = await Prefs.get();
    final cur = sp.getInt(modeKey('lesson_done_${l.id}')) ?? 0;
    if (n > cur) await sp.setInt(modeKey('lesson_done_${l.id}'), n);
  }
}
