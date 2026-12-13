import 'dart:convert';


import '../models/song.dart';
import 'song_fix.dart';
import 'prefs.dart';
import 'app_log.dart';
import 'pref_keys.dart';

/// Arreglos de datos entre versiones. El de canciones de «Todos los géneros»
/// en el historial de rock (fix_mode_mix_v1) ya corrió en la compilación 249
/// y se quitó en dic. 2026; queda el de títulos dudosos, que se reintenta
/// hasta que Deezer responde.
class ModeCleanup {
  ModeCleanup._();

  /// Corrige canciones guardadas con título o artista dudoso («1993 /
  /// Killing In The Name», canales como artista) en historial, favoritas,
  /// la cola guardada y las escuchas, de los dos modos. Se marca como hecho
  /// solo si Deezer respondió; si no, reintenta en la siguiente apertura.
  static Future<void> fixTitles() async {
    try {
      final sp = await Prefs.get();
      if (sp.getBool('fix_titles_v4') == true) return;
      var pending = 0;
      final fixes = <String, Song>{};

      Future<Map<String, dynamic>> fix(Map<String, dynamic> j) async {
        final s = Song.fromJson(j);
        if (!SongFix.doubtful(s)) return j;
        final f = await SongFix.verify(s);
        if (f.title == s.title && f.artist == s.artist) {
          pending++;
          return j;
        }
        fixes['${s.artist}|${s.title}'] = f;
        return {...j, 'title': f.title, 'artist': f.artist};
      }

      for (final key in [PrefKeys.history, PrefKeys.general(PrefKeys.history), PrefKeys.favorites, PrefKeys.general(PrefKeys.favorites)]) {
        final list = sp.getStringList(key);
        if (list == null) continue;
        final out = <String>[];
        for (final raw in list) {
          try {
            out.add(jsonEncode(await fix(jsonDecode(raw) as Map<String, dynamic>)));
          } catch (err) {
            AppLog.w('mode_cleanup', err);
            out.add(raw);
          }
        }
        await sp.setStringList(key, out);
      }
      final q = sp.getString(PrefKeys.queue);
      if (q != null) {
        final j = jsonDecode(q) as Map<String, dynamic>;
        j['s'] = [
          for (final e in (j['s'] as List))
            await fix(Map<String, dynamic>.from(e as Map))
        ];
        await sp.setString(PrefKeys.queue, jsonEncode(j));
      }
      for (final key in [PrefKeys.plays, PrefKeys.general(PrefKeys.plays)]) {
        final raw = sp.getString(key);
        if (raw == null) continue;
        final list = jsonDecode(raw) as List;
        for (final e in list) {
          final l = e as List;
          final k = '${l[1]}|${l[2]}';
          // Escuchas sueltas (ya fuera del historial) también se corrigen.
          if (!fixes.containsKey(k)) {
            final s0 = Song(title: '${l[2]}', artist: '${l[1]}');
            if (SongFix.doubtful(s0)) {
              final f0 = await SongFix.verify(s0);
              if (f0.title != s0.title || f0.artist != s0.artist) fixes[k] = f0;
            }
          }
          final f = fixes[k];
          if (f != null) {
            l[1] = f.artist;
            l[2] = f.title;
          }
        }
        await sp.setString(key, jsonEncode(list));
      }
      // Quedaron dudosas sin respuesta (sin internet): se reintenta luego,
      // como mucho 5 veces.
      final tries = (sp.getInt('fix_titles_tries4') ?? 0) + 1;
      await sp.setInt('fix_titles_tries4', tries);
      if (pending == 0 || tries >= 5) await sp.setBool('fix_titles_v4', true);
    } catch (e) { AppLog.w('mode_cleanup', e); }
  }
}
