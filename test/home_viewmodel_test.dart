import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/core/providers.dart';
import 'package:rockplay/models/song.dart';
import 'package:rockplay/features/home/home_viewmodel.dart';
import 'package:rockplay/services/concert_service.dart';
import 'package:rockplay/services/day_part.dart';
import 'package:rockplay/services/music_mode.dart';

Concert _c(String band, {String venue = 'Sala Uno', DateTime? date}) => Concert(
    band: band,
    city: 'Bogotá',
    venue: venue,
    date: date ?? DateTime(2027, 3, 14),
    kind: 'escenario');

ProviderContainer _container() {
  final c = ProviderContainer(overrides: [
    musicModeProvider.overrideWithValue(MusicMode.rock),
    homeRecentProvider.overrideWith((ref) async => HomeRecent(
        recent: [Song(title: 'Lithium', artist: 'Nirvana')],
        favCount: 3)),
  ]);
  addTearDown(c.dispose);
  c.listen(homeViewModelProvider, (_, __) {});
  return c;
}

void main() {
  group('HomeData', () {
    test('saludo según la hora y el nombre', () {
      expect(HomeData.greeting(DayPart.manana, ''), 'Buenos días');
      expect(HomeData.greeting(DayPart.noche, 'Ana'), 'Buenas noches, Ana');
      expect(HomeData.greeting(DayPart.madrugada, ''), 'Todavía despierto');
    });

    test('mix de la hora', () {
      // Lunes 7 a. m.: energía; sábado 10 a. m.: carretera; 23 h: tranquilo.
      expect(HomeData.firstMoodFor(DateTime(2026, 12, 7, 7)), 'Energía');
      expect(HomeData.firstMoodFor(DateTime(2026, 12, 12, 10)), 'Para manejar');
      expect(HomeData.firstMoodFor(DateTime(2026, 12, 9, 23)), 'Tranquilo');
    });

    test('nombres cortos de un mix', () {
      expect(HomeData.names(const []), '');
      expect(HomeData.names(const ['Tool']), 'Tool');
      expect(HomeData.names(const ['Tool', 'Ghost']), 'Tool, Ghost');
      expect(HomeData.names(const ['Tool', 'Ghost', 'Muse']), 'Tool, Ghost y más');
    });

    test('día de los mixes: cambia a las 5 a. m.', () {
      expect(homeMixDay(DateTime(2026, 12, 10, 4)), 9);
      expect(homeMixDay(DateTime(2026, 12, 10, 6)), 10);
    });

    test('semillas de emergentes en rock: 6, sin repetir', () {
      final s = HomeData.emergingSeeds(const ['Tool'],
          general: false,
          favGenres: const [],
          modeSeeds: const [],
          random: math.Random(1));
      expect(s.length, 6);
      expect(s.toSet().length, 6);
      expect(s, contains('Tool'));
    });

    test('semillas en Pulso: máximo 3 tuyas y el resto de tus géneros', () {
      final mine = ['A', 'B', 'C', 'D', 'E'];
      final s = HomeData.emergingSeeds(mine,
          general: true,
          favGenres: const ['Salsa'],
          modeSeeds: const ['Morat', 'Feid'],
          random: math.Random(2));
      expect(s.where(mine.contains).length, 3);
      expect(s.length, lessThanOrEqualTo(6));
      expect(HomeData.genreOfSeed['Grupo Niche'], 'Salsa');
    });

    test('aviso de concierto: palabra completa, sin tributos ni repetidos', () {
      final concerts = [
        _c('Ghost'), // lo muestra la tarjeta de Conciertos
        _c('Tributo a Kiss'),
        _c("Kissin' Dynamite"),
        _c('Kiss', venue: 'Movistar Arena'),
      ];
      final n = HomeData.nudgeFor(const ['Ghost', 'Kiss'], concerts);
      expect(n?.band, 'Kiss');
      expect(n?.text, contains('14 mar'));
      expect(n?.text, contains('Movistar Arena'));
      // Ya está en «En vivo para ti»: no se repite.
      expect(HomeData.nudgeFor(const ['Kiss'], concerts, above: 'Kiss'), isNull);
      expect(HomeData.nudgeFor(const ['Metallica'], concerts), isNull);
    });
  });

  group('HomeViewModel', () {
    test('filtros y aviso cerrado; refrescar lo vuelve a mostrar', () async {
      final c = _container();
      final vm = c.read(homeViewModelProvider.notifier);
      vm.setScene('Punk');
      vm.setDisc(2);
      vm.closeNudge();
      var s = c.read(homeViewModelProvider);
      expect(s.sceneFilter, 'Punk');
      expect(s.disc, 2);
      expect(s.nudgeClosed, isTrue);
      await vm.refresh();
      s = c.read(homeViewModelProvider);
      expect(s.nudgeClosed, isFalse);
      expect(s.sceneFilter, 'Punk');
    });

    test('Tu mix no arranca dos veces', () {
      final c = _container();
      final vm = c.read(homeViewModelProvider.notifier);
      expect(vm.startMix(), isTrue);
      expect(vm.startMix(), isFalse);
      expect(c.read(homeViewModelProvider).mixStarting, isTrue);
      vm.endMix();
      expect(c.read(homeViewModelProvider).mixStarting, isFalse);
      expect(vm.startMix(), isTrue);
    });

    test('lo reciente y las favoritas', () async {
      final c = _container();
      c.listen(homeRecentProvider, (_, __) {});
      final r = await c.read(homeRecentProvider.future);
      expect(r.recent.single.title, 'Lithium');
      expect(r.favCount, 3);
    });
  });
}
