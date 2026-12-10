import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/core/providers.dart';
import 'package:rockplay/features/concerts/concerts_viewmodel.dart';
import 'package:rockplay/services/concert_service.dart';
import 'package:rockplay/services/music_mode.dart';

Concert _c(String band, String city,
        {String venue = 'Sala Uno',
        DateTime? date,
        String genre = '',
        String kind = 'escenario'}) =>
    Concert(
        band: band,
        city: city,
        venue: venue,
        date: date ?? DateTime(2027, 3, 14),
        genre: genre,
        kind: kind);

final _items = [
  _c('Ghost', 'Bogotá'),
  _c('Ghostemane', 'Medellín'),
  _c('Tributo a Ghost', 'Cali'),
  _c('Los Gaitanes', 'Pasto', genre: 'Vallenato'),
  _c('La Rata Rock', 'Bogotá', venue: 'La Rata Rock Bar', kind: 'bar'),
  _c('Niche', 'Cali', genre: 'Salsa'),
];

ProviderContainer _container({
  List<Concert>? items,
  List<String> bands = const ['Ghost'],
  MusicMode mode = MusicMode.rock,
  List<String> fav = const [],
  bool loading = false,
}) {
  final c = ProviderContainer(overrides: [
    concertStateProvider
        .overrideWithValue(ConcertState(items: items ?? _items, loading: loading)),
    concertLogProvider.overrideWithValue(''),
    myBandsProvider.overrideWith((ref) async => bands),
    musicModeProvider.overrideWithValue(mode),
    favGenresProvider.overrideWithValue(fav),
    isBarProvider.overrideWithValue((c) => c.kind == 'bar'),
  ]);
  addTearDown(c.dispose);
  return c;
}

/// Lee la vista ya con «tus bandas» cargadas.
Future<ConcertsView> _view(ProviderContainer c, [String? focus]) async {
  c.listen(concertsViewProvider(focus), (_, __) {});
  await c.read(myBandsProvider.future);
  return c.read(concertsViewProvider(focus));
}

List<String> _bands(ConcertsView v) => v.list.map((e) => e.band).toList();

void main() {
  test('sin filtros muestra todo', () async {
    final v = await _view(_container());
    expect(v.list.length, _items.length);
    expect(v.showGenres, isFalse);
  });

  test('filtro por ciudad, bares y otras', () async {
    final c = _container();
    // Primero escuchar: con autoDispose, un ViewModel sin oyentes se descarta.
    c.listen(concertsViewProvider(null), (_, __) {});
    final vm = c.read(concertsViewModelProvider(null).notifier);

    vm.setCity('Bogotá');
    expect(_bands(c.read(concertsViewProvider(null))),
        ['Ghost', 'La Rata Rock']);

    vm.setCity(ConcertsLogic.bars);
    expect(_bands(c.read(concertsViewProvider(null))), ['La Rata Rock']);

    vm.setCity(ConcertsLogic.others);
    expect(_bands(c.read(concertsViewProvider(null))), ['Los Gaitanes']);
  });

  test('«Tus bandas» usa palabra completa y no cuenta tributos', () async {
    final c = _container();
    final v0 = await _view(c);
    expect(v0.mineOf(_items[0]), 'Ghost');
    expect(v0.mineOf(_items[1]), isNull);
    c.read(concertsViewModelProvider(null).notifier).setCity(ConcertsLogic.mine);
    expect(_bands(c.read(concertsViewProvider(null))), ['Ghost']);
  });

  test('banda enfocada y quitar el foco', () async {
    final c = _container();
    final v = await _view(c, 'Ghost');
    expect(_bands(v), ['Ghost']);
    expect(v.filters.focus, 'Ghost');
    c.read(concertsViewModelProvider('Ghost').notifier).clearFocus();
    final after = c.read(concertsViewProvider('Ghost'));
    expect(after.filters.focus, isNull);
    expect(after.list.length, _items.length);
  });

  test('género solo aplica en Pulso', () async {
    final rock = _container();
    rock.listen(concertsViewProvider(null), (_, __) {});
    rock.read(concertsViewModelProvider(null).notifier).setGenre('Salsa');
    expect(rock.read(concertsViewProvider(null)).list.length, _items.length);

    final pulso = _container(mode: MusicMode.general, fav: const ['Vallenato']);
    pulso.listen(concertsViewProvider(null), (_, __) {});
    final vm = pulso.read(concertsViewModelProvider(null).notifier);
    vm.setGenre('Salsa');
    expect(_bands(pulso.read(concertsViewProvider(null))), ['Niche']);
    vm.setGenre(ConcertsLogic.myGenres);
    expect(_bands(pulso.read(concertsViewProvider(null))), ['Los Gaitanes']);
    expect(pulso.read(concertsViewProvider(null)).showGenres, isTrue);
  });

  test('textos de estado y de lista vacía', () async {
    final loading = await _view(_container(items: const [], loading: true));
    expect(loading.status, 'Buscando conciertos en internet…');
    expect(loading.emptyText, 'Esto puede tardar hasta un minuto.');

    final c = _container(items: const [], bands: const []);
    await _view(c);
    c.read(concertsViewModelProvider(null).notifier).setCity(ConcertsLogic.mine);
    expect(c.read(concertsViewProvider(null)).emptyText,
        startsWith('Escucha música'));
    c.read(concertsViewModelProvider(null).notifier).setCity('Cali');
    expect(c.read(concertsViewProvider(null)).emptyText,
        'No hay conciertos encontrados en esta ciudad.');
  });

  test('ayudas: gira, festival, días y grupo', () {
    expect(ConcertsLogic.tourSplit('The Strokes (Reality Awaits 2026)'),
        ('The Strokes', 'Reality Awaits 2026'));
    expect(ConcertsLogic.bandQuery('Festival X (Banda A, Banda B)'), 'Banda A');
    final now = DateTime(2026, 12, 10, 20);
    expect(ConcertsLogic.daysTo(DateTime(2026, 12, 10), now: now), 'Hoy');
    expect(ConcertsLogic.daysTo(DateTime(2026, 12, 11), now: now), 'Mañana');
    expect(ConcertsLogic.daysTo(DateTime(2026, 12, 15), now: now), 'En 5 días');
    expect(ConcertsLogic.daysTo(DateTime(2026, 12, 9), now: now), '');
    expect(ConcertsLogic.group(_items[0]), 'MARZO 2027');
  });

  test('watchListenable sigue al ValueNotifier', () {
    final n = ValueNotifier<int>(1);
    final p = Provider<int>((ref) => watchListenable(ref, n));
    final c = ProviderContainer();
    addTearDown(c.dispose);
    c.listen(p, (_, __) {});
    expect(c.read(p), 1);
    n.value = 5;
    expect(c.read(p), 5);
  });
}
