// Pruebas de la lógica que más se usa: reconocer la misma canción escrita
// de formas distintas y contar lo más escuchado. Corren en GitHub antes de
// construir cada versión.
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/services/mix_service.dart';
import 'package:rockplay/models/song.dart';
import 'package:rockplay/services/block_service.dart';
import 'package:rockplay/services/download_service.dart';
import 'package:rockplay/services/stats_service.dart';
import 'package:rockplay/services/library_service.dart';
import 'package:rockplay/services/amp_tuner.dart';
import 'package:rockplay/services/concert_night.dart';
import 'package:rockplay/services/key_vault.dart';
import 'package:rockplay/services/radio_now.dart';
import 'package:rockplay/services/record_log.dart';
import 'package:rockplay/services/rock_history.dart';
import 'package:rockplay/services/lesson_narrator.dart';
import 'package:rockplay/services/flyer_inbox.dart';
import 'package:rockplay/services/live_mix.dart';
import 'package:rockplay/services/prefs_janitor.dart';
import 'package:rockplay/services/riff_trivia.dart';
import 'package:rockplay/services/eq_service.dart';
import 'package:rockplay/services/source_config.dart';
import 'package:rockplay/services/app_log.dart';
import 'dart:io';

void main() {
  group('Normalizar nombres', () {
    test('quita acentos, mayúsculas y signos', () {
      expect(BlockService.norm('Canción Ñoña!'), 'cancionnona');
    });
    test('ignora artículos iniciales del artista', () {
      expect(BlockService.normName('The Beatles'),
          BlockService.normName('Beatles'));
      expect(BlockService.normName('Los Prisioneros'),
          BlockService.normName('prisioneros'));
    });
  });

  group('Misma canción, distinta versión', () {
    test('(Live) y (Remastered) cuentan como la misma', () {
      final a = BlockService.songKeyOf('Seven Nation Army (Live)', 'The White Stripes');
      final b = BlockService.songKeyOf('Seven Nation Army [Remastered]', 'White Stripes');
      expect(a, b);
    });
    test('canciones distintas no se confunden', () {
      expect(BlockService.songKeyOf('Creep', 'Radiohead'),
          isNot(BlockService.songKeyOf('Karma Police', 'Radiohead')));
    });
  });

  group('Clave de descarga', () {
    test('usa el video si lo hay', () {
      final s = Song(title: 'X', artist: 'Y', videoId: 'abc123');
      expect(DownloadService.keyOf(s), 'v:abc123');
    });
    test('sin video, usa título y artista', () {
      final s = Song(title: 'Lamento Boliviano (En vivo)', artist: 'Enanitos Verdes');
      expect(DownloadService.keyOf(s), startsWith('k:'));
      expect(DownloadService.keyOf(s),
          DownloadService.keyOf(Song(title: 'Lamento Boliviano', artist: 'Enanitos Verdes')));
    });
  });

  group('Nombres de MP3', () {
    test('año, disco y pista pasan al final', () {
      expect(DownloadService.cleanName(
              '2010 - 0 - 13 - We No Speak Americano (Panamericano)',
              'Yolanda Be Cool'),
          ('We No Speak Americano (Panamericano) (2010)', 'Yolanda Be Cool'));
      expect(DownloadService.cleanName('1983 - 0 - 12 - Owner Of A Lonely Heart', 'Yes').$1,
          'Owner Of A Lonely Heart (1983)');
    });
    test('año guardado como artista', () {
      expect(DownloadService.cleanName('A-ha - Take On Me', '1985'),
          ('Take On Me (1985)', 'A-ha'));
    });
    test('números que no son año no se tocan', () {
      expect(DownloadService.cleanName('99 Luftballons', 'Nena').$1, '99 Luftballons');
      expect(DownloadService.cleanName('1999', 'Prince').$1, '1999');
    });
    test('solo número de pista', () {
      expect(DownloadService.cleanName('07 - Creep', 'Radiohead').$1, 'Creep');
    });
  });

  group('Favoritos e historial con MP3', () {
    test('cada MP3 tiene su propia clave', () {
      final a = Song(title: 'Creep', artist: 'Radiohead', query: 'local:1');
      final b = Song(title: 'Karma Police', artist: 'Radiohead', query: 'local:2');
      expect(LibraryService.keyOf(a), isNot(LibraryService.keyOf(b)));
      expect(LibraryService.keyOf(a), isNotEmpty);
    });
    test('los de YouTube usan su video', () {
      expect(LibraryService.keyOf(Song(title: 'X', artist: 'Y', videoId: 'abc')), 'abc');
    });
    test('nombres viejos de MP3 se arreglan al leerlos', () {
      final s = Song.fromJson({
        'title': '1983 - 0 - 12 - Owner Of A Lonely Heart',
        'artist': 'Yes',
        'query': 'local:9',
      });
      expect(s.title, 'Owner Of A Lonely Heart (1983)');
    });
  });

  group('Lo más escuchado', () {
    PlayEntry p(String t, String a) => PlayEntry(0, a, t, '', '');
    test('agrupa versiones de la misma canción', () {
      final top = StatsService.topSongs([
        p('Creep', 'Radiohead'),
        p('Creep (Live)', 'Radiohead'),
        p('Karma Police', 'Radiohead'),
      ]);
      expect(top.first.count, 2);
      expect(top.first.name, startsWith('Creep'));
      expect(top.length, 2);
    });
    test('respeta el límite n', () {
      final plays = [for (var i = 0; i < 20; i++) p('Canción $i', 'Banda')];
      expect(StatsService.topSongs(plays, n: 5).length, 5);
    });
  });

  group('Auditoría: lógica nueva', () {
    test('la copia de seguridad cifra y descifra las claves', () async {
      final box = await KeyVault.seal('{"groq":"gsk_123"}', 'clave-larga');
      expect(box['ct'], isNot(contains('gsk_123')));
      expect(await KeyVault.open(box, 'clave-larga'), '{"groq":"gsk_123"}');
    });
    test('contraseña equivocada no abre la copia', () async {
      final box = await KeyVault.seal('secreto', 'correcta');
      expect(await KeyVault.open(box, 'otra'), isNull);
    });
    test('quiniela: 3 por la primera, 3 por la última y 1 por acierto', () {
      const bet = SetlistBet('Intro', 'Final', ['A', 'B', 'Z'], 0);
      final s = ConcertNight.score(bet, ['Intro', 'A', 'B', 'C', 'Final']);
      expect(s.opener, isTrue);
      expect(s.closer, isTrue);
      expect(s.hits, 2);
      expect(s.points, 8);
    });
    test('afinador: ganancia alta elige géneros pesados', () {
      const t = AmpTuner(enabled: true, gain: 1, era: 0.4, language: 0);
      expect(t.nearestGenres(MixService.genre).first.title, 'Heavy metal');
    });
    test('afinador: idioma español elige rock en español', () {
      const t = AmpTuner(enabled: true, gain: 0.45, era: 0.5, language: 1);
      expect(t.nearestGenres(MixService.genre).first.title, 'Rock en español');
    });
    test('afinador: descubrir al máximo mete más artistas nuevos', () {
      final base = [for (var i = 0; i < 30; i++) 'Mía $i'];
      final poco = const AmpTuner(enabled: true, discovery: 0).apply(base, MixService.genre);
      final mucho = const AmpTuner(enabled: true, discovery: 1).apply(base, MixService.genre);
      int mias(List<String> l) => l.where((a) => a.startsWith('Mía')).length;
      expect(mias(poco), greaterThan(mias(mucho)));
    });
    test('radio: separa artista y canción del título de la emisora', () {
      final p = RadioNow.parse('Soda Stereo - De Música Ligera');
      expect(p, isNotNull);
      expect(p!.$1, 'Soda Stereo');
      expect(p.$2, 'De Música Ligera');
    });
  });

  group('Auditoría v2: arreglos', () {
    test('lecciones: empareja por artista Y título', () {
      const steps = [
        LessonStep('Soda Stereo', 'Persiana americana', 'a'),
        LessonStep('Soda Stereo', 'De música ligera', 'b'),
      ];
      expect(LessonNarrator.match(steps, 'Soda Stereo', 'De Música Ligera (Remastered)'), 1);
      expect(LessonNarrator.match(steps, 'Soda Stereo', 'Persiana Americana'), 0);
      expect(LessonNarrator.match(steps, 'Caifanes', 'Afuera'), -1);
    });
    test('bitácora: normaliza títulos con versiones y paréntesis', () {
      expect(RecordLog.norm('Smells Like Teen Spirit (Remastered 2021)'),
          RecordLog.norm('smells like teen spirit'));
      expect(RecordLog.norm('Come As You Are - Live'), RecordLog.norm('Come as you are'));
    });
  });

  group('Buzón de flyers y mix en vivo', () {
    final now = DateTime(2026, 12, 7);
    test('fecha con barras y con mes en palabras', () {
      expect(FlyerInbox.guessDate('Sábado 19/12 en el Ace of Spades', now: now),
          DateTime(2026, 12, 19));
      expect(FlyerInbox.guessDate('Viernes 15 de marzo, 9 pm', now: now),
          DateTime(2027, 3, 15));
      expect(FlyerInbox.guessDate('sin fecha aquí', now: now), isNull);
    });
    test('reconoce versiones en vivo', () {
      expect(LiveMix.isLive(Song(title: 'Lithium (Live at Reading)', artist: 'Nirvana')), isTrue);
      expect(LiveMix.isLive(Song(title: 'Lamento Boliviano - En Vivo', artist: 'Enanitos Verdes')), isTrue);
      expect(LiveMix.isLive(Song(title: 'Lithium', artist: 'Nirvana')), isFalse);
    });
  });

  group('Fase 5', () {
    final now = DateTime(2026, 12, 7);
    test('limpieza de preferencias viejas', () {
      final old = now.subtract(const Duration(days: 40)).millisecondsSinceEpoch;
      final fresh = now.subtract(const Duration(days: 2)).millisecondsSinceEpoch;
      expect(PrefsJanitor.shouldRemove('rehearsal_a|b', '{"at":$old,"j":{}}', now), isTrue);
      expect(PrefsJanitor.shouldRemove('rehearsal_a|b', '{"at":$fresh,"j":{}}', now), isFalse);
      expect(PrefsJanitor.shouldRemove('riff_trivia_v1', '{"day":"x","streak":3}', now), isFalse);
      expect(PrefsJanitor.shouldRemove('cn_bet_x_2025-01-02', '{}', now), isTrue);
      expect(PrefsJanitor.shouldRemove('cn_bet_x_2026-11-02', '{}', now), isFalse);
    });
    test('quiniela de amigo: sin repetidas y con tope', () {
      final b = SetlistBet.fromJson({
        'o': 'A', 'c': 'B',
        'p': ['Lithium', 'lithium', 'LITHIUM', 'Breed', 'Polly', 'Dive', 'Sliver', 'Drain You', 'Lounge Act'],
      });
      expect(b.picks.length, SetlistBet.maxPicks);
      expect(b.picks.where((p) => p.toLowerCase() == 'lithium').length, 1);
    });
  });

  group('Fase 6', () {
    test('código de quiniela con concierto', () {
      final b = SetlistBet('Lithium', 'Breed', ['Polly'], 1);
      final code = ConcertNight.betCode(b, 'Ana', band: 'Nirvana', date: DateTime(2027, 3, 5));
      final w = ConcertNight.codeConcert('Mira: $code');
      expect(w?.$1, 'Nirvana');
      expect(w?.$2, DateTime(2027, 3, 5));
      expect(ConcertNight.parseCode(code)?.$1, 'Ana');
      expect(ConcertNight.codeConcert(ConcertNight.betCode(b, 'Ana')), isNull);
    });
    test('cuadrícula del riff del día', () {
      expect(RiffTrivia.grid([true, false, true]), '🟩🟥🟩');
    });
    test('nombres de audífonos frente a parlantes', () {
      expect(EqService.looksLikeEarphones('Galaxy Buds2 Pro'), isTrue);
      expect(EqService.looksLikeEarphones('WH-1000XM5'), isTrue);
      expect(EqService.looksLikeEarphones('JBL Flip 6'), isFalse);
    });
  });

  group('Servidores de respaldo (config/fuentes.json)', () {
    test('el archivo del repo es válido', () {
      final cfg = SourceConfig.parse(File('config/fuentes.json').readAsStringSync());
      expect(cfg, isNotNull);
      expect(cfg!.invidious.length + cfg.piped.length, greaterThan(0));
    });
    test('limpia, quita repetidos y descarta lo que no es https', () {
      final cfg = SourceConfig.parse('{"invidious": ["https://a.example/", '
          '"https://a.example", "http://b.example", "nada", 5, '
          '"https://c.example?x=1"], "piped": ["https://p.example"]}');
      expect(cfg!.invidious, ['https://a.example']);
      expect(cfg.piped, ['https://p.example']);
    });
    test('mal escrito o vacío: se ignora', () {
      expect(SourceConfig.parse('{"invidious": ['), isNull);
      expect(SourceConfig.parse('{"invidious": [], "piped": []}'), isNull);
      expect(SourceConfig.parse('[]'), isNull);
      expect(SourceConfig.parse(''), isNull);
    });
  });

  group('Registro de errores', () {
    test('avisos repetidos seguidos se juntan en una línea', () {
      final before = AppLog.lines.length;
      AppLog.w('prueba', 'sin conexión');
      AppLog.w('prueba', 'sin conexión');
      AppLog.w('prueba', 'sin conexión');
      expect(AppLog.lines.length, before + 1);
      expect(AppLog.lines.last, endsWith('W [prueba] sin conexión (×3)'));
      AppLog.w('prueba', 'otro fallo');
      expect(AppLog.lines.length, before + 2);
    });
    test('los avisos largos se recortan', () {
      AppLog.w('prueba', 'x' * 1000);
      expect(AppLog.lines.last.length, lessThan(300));
    });
  });
}
