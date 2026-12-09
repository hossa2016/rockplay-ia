import 'dart:async';

import '../models/song.dart';
import 'ai_client.dart';
import 'ai_json.dart';
import 'artist_info_service.dart';
import 'concert_service.dart';
import 'dj_voice.dart';
import 'genre_profile.dart';
import 'playback_service.dart';
import 'radar_service.dart';
import 'release_watch.dart';
import 'mix_service.dart';
import 'app_log.dart';

/// «Emisora personal» v1: el locutor narra cosas tuyas.
///
/// - [weekend]: la agenda de conciertos de los próximos 4 días en tu ciudad
///   y, después, una canción de cada banda que toca.
/// - [morning]: los «buenos días» del despertador con la fecha, tus
///   conciertos que se acercan y los lanzamientos nuevos de tus artistas.
///
/// Solo usa datos reales de la app (conciertos, radar, lanzamientos): a la
/// IA se le prohíbe inventar. Sin IA, arma frases simples con los mismos
/// datos.
class StationVoice {
  StationVoice._();

  static const _days = ['', 'lunes', 'martes', 'miércoles', 'jueves',
      'viernes', 'sábado', 'domingo'];
  static const _months = ['', 'enero', 'febrero', 'marzo', 'abril', 'mayo',
      'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre',
      'diciembre'];

  static String _dayName(DateTime d) => _days[d.weekday];

  /// Conciertos con fecha desde hoy hasta dentro de [days] días.
  static Future<List<Concert>> _upcoming(int days) async {
    await ConcertService.instance.ensureLoaded();
    final now = DateTime.now();
    final from = DateTime(now.year, now.month, now.day);
    final to = from.add(Duration(days: days));
    final list = [
      for (final c in ConcertService.instance.state.value.items)
        if (c.date != null && !c.date!.isBefore(from) && c.date!.isBefore(to))
          c,
    ]..sort((a, b) => a.date!.compareTo(b.date!));
    return list;
  }

  static Future<String> _narrate(String task, List<String> facts,
      String fallback) async {
    if (facts.isEmpty) return fallback;
    try {
      final j = await AiJson.ask(
        feature: AiFeature.locutor,
        'Eres locutor de una emisora ${GenreProfile.current.stationKind} en '
            'Colombia. Hablas en español neutro, cálido y breve. Respondes '
            'SOLO JSON.',
        '$task\nUsa SOLO estos datos, sin inventar fechas, lugares ni '
            'bandas:\n- ${facts.join('\n- ')}\nFormato: {"texto":"..."}',
      );
      if (j is Map && '${j['texto'] ?? ''}'.trim().isNotEmpty) {
        return '${j['texto']}'.trim();
      }
    } catch (e) { AppLog.w('station_voice', e); }
    return fallback;
  }

  /// Guion de la agenda del finde (próximos 4 días).
  static Future<(String, List<Concert>)> weekendScript() async {
    final list = await _upcoming(4);
    if (list.isEmpty) {
      return (
        'Por ahora no tengo conciertos para los próximos días. Actualiza la '
            'agenda en Conciertos y te la cuento.',
        const <Concert>[],
      );
    }
    final mine = <String>{
      for (final m in await RadarService.instance.matches()) m.$1.band
    };
    final top = list.take(8).toList();
    final facts = [
      for (final c in top)
        '${c.title}${c.venue.isNotEmpty ? ' en ${c.venue}' : ''}'
            '${c.city.isNotEmpty ? ', ${c.city}' : ''}, el ${_dayName(c.date!)}'
            '${c.time.isNotEmpty ? ' a las ${c.time}' : ''}'
            '${mine.contains(c.band) ? ' (una de tus bandas)' : ''}',
    ];
    final fallback = 'Esto suena en los próximos días: ${facts.join('; ')}.';
    final text = await _narrate(
        'Escribe un boletín hablado de máximo 80 palabras con la agenda de '
            'conciertos de los próximos días. Destaca las bandas del usuario.',
        facts,
        fallback);
    return (text, top);
  }

  /// Narra la agenda y después pone una canción de cada banda que toca.
  /// Devuelve el guion (la pantalla lo muestra mientras suena).
  static Future<String> weekend() async {
    final (text, concerts) = await weekendScript();
    await DjVoice.instance.say(text);
    final songs = <Song>[];
    for (final c in concerts) {
      if (c.lineupUnknown || songs.length >= 8) continue;
      try {
        final a = await ArtistInfoService.instance.artist(c.band);
        if (a == null) continue;
        final t = await ArtistInfoService.instance.topTracks(a.id, a.name);
        if (t.isNotEmpty) songs.add(t.first);
      } catch (e) { AppLog.w('station_voice', e); }
    }
    if (songs.isNotEmpty) {
      await PlaybackService.instance.playQueue(songs, 0);
    }
    return text;
  }

  /// Los «buenos días» del despertador (se dicen sobre la música, que baja).
  static Future<void> morning() async {
    final now = DateTime.now();
    final facts = <String>[
      'Hoy es ${_dayName(now)} ${now.day} de ${_months[now.month]}.',
    ];
    try {
      for (final m in (await RadarService.instance.matches()).take(2)) {
        final d = m.$1.date;
        if (d == null) continue;
        final left = DateTime(d.year, d.month, d.day)
            .difference(DateTime(now.year, now.month, now.day))
            .inDays;
        if (left < 0 || left > 30) continue;
        facts.add(left == 0
            ? '${m.$1.band} toca hoy${m.$1.venue.isNotEmpty ? ' en ${m.$1.venue}' : ''}.'
            : 'Faltan $left días para ${m.$1.band}'
                '${m.$1.venue.isNotEmpty ? ' en ${m.$1.venue}' : ''}.');
      }
    } catch (e) { AppLog.w('station_voice', e); }
    try {
      await ReleaseWatch.ensureLoaded();
      final names = (await MixService.personalArtists()).take(8).toList();
      if (names.isNotEmpty) {
        final rel = await ArtistInfoService.instance
            .recentReleases(names)
            .timeout(const Duration(seconds: 8));
        for (final r in rel.take(2)) {
          facts.add('${r.artist} tiene disco nuevo: ${r.album.title}.');
        }
      }
    } catch (e) { AppLog.w('station_voice', e); }
    final greet = now.hour < 12 ? 'Buenos días' : 'Hola';
    final fallback = '$greet. ${facts.join(' ')}';
    final text = await _narrate(
        'Escribe los buenos días de un despertador en máximo 45 palabras, '
            'animado pero sin gritar.',
        facts,
        fallback);
    await DjVoice.instance.say(text);
  }
}
