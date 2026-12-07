import 'dart:convert';

import '../models/song.dart';
import 'ai_client.dart';
import 'ai_json.dart';
import 'music_mode.dart';
import 'prefs.dart';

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
  const Lesson(this.id, this.title, this.brief);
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
          Lesson('rockcol', 'Rock colombiano', 'la historia del rock colombiano'),
        ]
      : const [
          Lesson('blues-grunge', 'Del blues al grunge en 20 canciones', 'el camino del blues al grunge'),
          Lesson('rocknroll', 'El nacimiento del rock and roll', 'los orígenes del rock and roll en los 50'),
          Lesson('punk', 'El punk en 15 canciones', 'la historia del punk de los 70 a hoy'),
          Lesson('metal', 'Metal: de Black Sabbath al nu metal', 'la evolución del heavy metal'),
          Lesson('espanol', 'Rock en español: de los 80 a hoy', 'la historia del rock en español'),
          Lesson('medellin90', 'La escena de Medellín en los 90', 'la escena rock y metal de Medellín en los años 90'),
        ];

  // ---- Árbol del riff ----

  static Future<RiffTree> tree(String artist) async {
    final ck = modeKey('riff_${artist.toLowerCase()}');
    final sp = await Prefs.get();
    try {
      final raw = sp.getString(ck);
      if (raw != null) return _treeFrom(jsonDecode(raw));
    } catch (_) {}
    final j = await AiJson.ask(
      feature: AiFeature.otros,
      'Eres historiador musical. Respondes SOLO JSON y solo con artistas '
          'reales y relaciones documentadas; si no sabes, deja la lista vacía.',
      'Artista: $artist.\nDame hasta 6 influencias principales (de quién viene '
          'su sonido) y hasta 6 herederos (artistas a los que influyó), cada uno '
          'con una razón de máximo 10 palabras.\nFormato: {"raices":[{"artista":"...",'
          '"por_que":"..."}],"herederos":[{"artista":"...","por_que":"..."}]}',
    );
    final t = _treeFrom(j);
    if (!t.isEmpty) await sp.setString(ck, jsonEncode(j));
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
    final ck = modeKey('lesson_${l.id}');
    final sp = await Prefs.get();
    try {
      final raw = sp.getString(ck);
      if (raw != null) return _stepsFrom(jsonDecode(raw));
    } catch (_) {}
    final j = await AiJson.ask(
      feature: AiFeature.otros,
      'Eres locutor y profesor de historia de la música. Español neutro. '
          'Respondes SOLO JSON con canciones reales, en orden cronológico.',
      'Arma una lección escuchable sobre ${l.brief}: entre 12 y 20 canciones. '
          'Para cada una, un dato de 1 o 2 frases (año y por qué importa).\n'
          'Formato: {"pasos":[{"artista":"...","cancion":"...","dato":"..."}]}',
    );
    final s = _stepsFrom(j);
    if (s.length >= 5) await sp.setString(ck, jsonEncode(j));
    return s;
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
