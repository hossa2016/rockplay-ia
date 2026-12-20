import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/concert_service.dart';
import '../../services/radar_service.dart';

export '../../services/concert_service.dart'
    show BandMatch, Concert, ConcertState, concertCity, concertsUpdatedLabel, isTribute, kMonthsLong, kMonthsShort;

/// Conciertos en Colombia y las bandas que te importan.
abstract interface class ConcertRepository {
  /// Lista, cargando y error de la última búsqueda.
  ValueListenable<ConcertState> get state;

  /// Detalle técnico de la última búsqueda.
  ValueListenable<String> get log;

  /// Bares que sigues (uno por renglón en Ajustes).
  List<String> get bars;
  bool isBar(Concert c);

  Future<void> ensureLoaded();
  Future<void> refresh();
  Future<void> saveBars(List<String> bars);

  /// Tus bandas: seguidas, más escuchadas y de favoritas.
  Future<List<String>> myBands();

  /// Las que sigues para recibir avisos.
  Future<List<String>> followed();

  /// Lo agrega al calendario del teléfono; false si no hubo app que lo
  /// recibiera (entonces se abre [calendarUri] en el navegador).
  Future<bool> addToCalendar(Concert c);
  Uri calendarUri(Concert c);
}

/// Conciertos de las fuentes en internet, guardados en el teléfono.
class LiveConcertRepository implements ConcertRepository {
  LiveConcertRepository(this._c, this._r);
  final ConcertService _c;
  final RadarService _r;

  @override
  ValueListenable<ConcertState> get state => _c.state;
  @override
  ValueListenable<String> get log => _c.lastLog;
  @override
  List<String> get bars => _c.bars;
  @override
  bool isBar(Concert c) => _c.isBar(c);
  @override
  Future<void> ensureLoaded() => _c.ensureLoaded();
  @override
  Future<void> refresh() => _c.refresh();
  @override
  Future<void> saveBars(List<String> bars) => _c.saveBars(bars);
  @override
  Future<List<String>> myBands() => _r.bands();
  @override
  Future<List<String>> followed() => _r.followed();
  @override
  Future<bool> addToCalendar(Concert c) => RadarService.addToCalendar(c);
  @override
  Uri calendarUri(Concert c) => RadarService.calendarUri(c);
}

final concertRepositoryProvider = Provider<ConcertRepository>((ref) =>
    LiveConcertRepository(ConcertService.instance, RadarService.instance));
