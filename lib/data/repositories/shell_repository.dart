import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/alarm_service.dart';
import '../../services/app_log.dart';
import '../../services/concert_service.dart';
import '../../services/help_settings.dart';
import '../../services/intro_day.dart';
import '../../services/mix_service.dart';
import '../../services/pocket_mode.dart';
import '../../services/radar_service.dart';
import '../../services/radio_service.dart';
import '../../services/stats_service.dart';

export '../../services/alarm_service.dart' show Alarm;
export '../../services/concert_service.dart' show Concert;
export '../../services/radio_service.dart' show RadioStation;

/// Lo que la barra principal atiende: alarmas que suenan, avisos tocados,
/// el primer uso y guardar al salir.
abstract interface class ShellRepository {
  /// Avisa cuando hay una alarma por sonar.
  Listenable get ringRequest;

  /// Avisa cuando se tocó un aviso («go:prep:…», «go:flyers»…).
  Listenable get routeRequest;

  /// El aviso pendiente, y lo marca atendido.
  String? takeRoute();

  /// La alarma que toca sonar ahora (null si ninguna o ya está sonando).
  Future<Alarm?> dueAlarm();
  bool get ringing;
  Future<void> overLock(bool on);

  Future<void> restorePocket();
  Future<List<Concert>> myConcerts();

  /// Salta la intro animada (se va directo a lo pedido).
  void skipIntro();
  Future<void> flushStats();
  Future<RadioStation?> lastStation();
  Future<void> loadHelp();
  Future<bool> onboardingSeen();

  /// Sin bandas elegidas ni historial: hay que pedir bandas.
  Future<bool> needsSeedBands();
  void warn(Object e);
}

class ShellLogic {
  ShellLogic._();

  /// Concierto de [band] (y de la fecha `yyyy-MM-dd…` si viene) para abrir
  /// su previa desde un aviso.
  static Concert? concertFor(List<Concert> l, String band, [String? date]) {
    for (final c in l) {
      final d = c.date;
      if (c.band.toLowerCase() == band.toLowerCase() &&
          d != null &&
          (date == null || d.toIso8601String().startsWith(date))) {
        return c;
      }
    }
    return null;
  }
}

class AppShellRepository implements ShellRepository {
  const AppShellRepository();
  AlarmService get _a => AlarmService.instance;

  @override
  Listenable get ringRequest => _a.ringRequest;

  @override
  Listenable get routeRequest => _a.routeRequest;

  @override
  String? takeRoute() {
    final r = _a.routeRequest.value;
    _a.routeRequest.value = null;
    return r;
  }

  @override
  Future<Alarm?> dueAlarm() async {
    final id = await _a.dueAlarm();
    if (id == null || _a.ringingId == id) return null;
    return _a.byId(id);
  }

  @override
  bool get ringing => _a.ringingId != null;

  @override
  Future<void> overLock(bool on) => AlarmService.overLock(on);

  @override
  Future<void> restorePocket() => PocketMode.instance.restore();

  @override
  Future<List<Concert>> myConcerts() async {
    try {
      return [for (final m in await RadarService.instance.matches()) m.$1];
    } catch (e) {
      AppLog.w('home_screen', e);
      return const [];
    }
  }

  @override
  void skipIntro() => IntroDay.skip();

  @override
  Future<void> flushStats() => StatsService.instance.flush();

  @override
  Future<RadioStation?> lastStation() => RadioService.instance.last();

  @override
  Future<void> loadHelp() => HelpSettings.load();

  @override
  Future<bool> onboardingSeen() => HelpSettings.onboardingSeen();

  @override
  Future<bool> needsSeedBands() async =>
      (await MixService.seedArtists()).isEmpty && (await MixService.personalArtists()).isEmpty;

  @override
  void warn(Object e) => AppLog.w('home_screen', e);
}

final shellRepositoryProvider =
    Provider<ShellRepository>((ref) => const AppShellRepository());
