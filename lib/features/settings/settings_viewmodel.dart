import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/settings_repository.dart';

export '../../data/repositories/settings_repository.dart'
    show AppStyle, SettingsRepository;

/// Lo que muestra Ajustes en un momento dado (una foto de los ajustes).
class SettingsState {
  final bool general;
  final String appName;
  final String myArtistsLabel;
  final AppStyle style;
  final String styleLabel;
  final bool aiOn;
  final String aiLabel;
  final String eqLabel;
  final bool loudness;
  final int fadeMode;
  final String fadeLabel;
  final bool djOn;
  final int djEvery;
  final String station;
  final int blockedCount;
  final bool autoContinue;
  final bool btResume;
  final bool autoSave;
  final bool pocketMode;
  final bool batterySaver;
  final bool systemSaver;
  final String? concertNight;
  final bool concertNightOn;
  final bool habitReminders;
  final bool autoBrowse;
  final int cacheBytes;
  final bool videoOnMobile;
  final DateTime? lastBackup;
  final bool backupDue;
  final bool devMode;
  final int maxSongs;
  final int mixSongs;
  final int mixArtists;
  final bool showTips;

  const SettingsState({
    required this.general,
    required this.appName,
    required this.myArtistsLabel,
    required this.style,
    required this.styleLabel,
    required this.aiOn,
    required this.aiLabel,
    required this.eqLabel,
    required this.loudness,
    required this.fadeMode,
    required this.fadeLabel,
    required this.djOn,
    required this.djEvery,
    required this.station,
    required this.blockedCount,
    required this.autoContinue,
    this.btResume = true,
    required this.autoSave,
    required this.pocketMode,
    required this.batterySaver,
    required this.systemSaver,
    required this.concertNight,
    required this.concertNightOn,
    required this.habitReminders,
    required this.autoBrowse,
    required this.cacheBytes,
    required this.videoOnMobile,
    required this.lastBackup,
    required this.backupDue,
    required this.devMode,
    required this.maxSongs,
    required this.mixSongs,
    required this.mixArtists,
    required this.showTips,
  });

  /// «Tu emisora»: nombre y cada cuánto habla el locutor.
  String get stationLabel =>
      '${station.isEmpty ? 'Sin nombre' : station}'
      '${djOn ? ' · habla cada $djEvery canciones' : ' · el Locutor IA está apagado'}';

  String get blockedLabel => blockedCount == 0
      ? 'Ningún artista bloqueado'
      : '$blockedCount ${blockedCount == 1 ? 'artista bloqueado' : 'artistas bloqueados'}';

  /// «Última: hace 3 días».
  String backupLabel(DateTime now) {
    final l = lastBackup;
    if (l == null) return 'Nunca la has hecho';
    final d = now.difference(l).inDays;
    return d == 0 ? 'Última: hoy' : 'Última: hace $d ${d == 1 ? 'día' : 'días'}';
  }
}

/// ViewModel de Ajustes: lee la foto de los ajustes del repositorio, la
/// rehace cuando algo cambia y pasa cada cambio al repositorio.
class SettingsViewModel extends Notifier<SettingsState> {
  SettingsRepository get _repo => ref.read(settingsRepositoryProvider);

  int _bytes = 0;
  DateTime? _lastBackup;
  bool _backupDue = false;

  @override
  SettingsState build() {
    final repo = ref.watch(settingsRepositoryProvider);
    void changed() => state = _snap(repo);
    repo.changes.addListener(changed);
    ref.onDispose(() => repo.changes.removeListener(changed));
    unawaited(Future<void>.microtask(refresh));
    return _snap(repo);
  }

  SettingsState _snap(SettingsRepository r) {
    final gem = r.geminiKey.trim().isNotEmpty;
    final groq = r.groqKey.trim().isNotEmpty;
    final fade = r.fadeMode;
    return SettingsState(
      general: r.generalMode,
      appName: r.appName,
      myArtistsLabel: r.myArtistsLabel,
      style: r.style,
      styleLabel: r.styleLabel(r.style),
      aiOn: gem || groq,
      aiLabel: gem
          ? 'Gemini activa'
          : groq
              ? 'Groq activa'
              : 'Sin claves · usa reglas simples',
      eqLabel: r.eqEnabled ? 'Activo · ${r.eqPreset}' : 'Apagado',
      loudness: r.loudness,
      fadeMode: fade,
      fadeLabel: fade >= 0 && fade < r.fadeLabels.length ? r.fadeLabels[fade] : '',
      djOn: r.djOn,
      djEvery: r.djEvery,
      station: r.station,
      blockedCount: r.blockedNames.length,
      autoContinue: r.autoContinue,
      btResume: r.btResume,
      autoSave: r.autoSave,
      pocketMode: r.pocketMode,
      batterySaver: r.batterySaver,
      systemSaver: r.systemSaver,
      concertNight: r.concertNight,
      concertNightOn: r.concertNightOn,
      habitReminders: r.habitReminders,
      autoBrowse: r.autoBrowse,
      cacheBytes: _bytes,
      videoOnMobile: r.videoOnMobile,
      lastBackup: _lastBackup,
      backupDue: _backupDue,
      devMode: r.devMode,
      maxSongs: r.maxSongs,
      mixSongs: r.mixSongs,
      mixArtists: r.mixArtists,
      showTips: r.showTips,
    );
  }

  /// Vuelve a leer lo que tarda (caché, copia de seguridad, claves). Se
  /// llama al abrir Ajustes y al volver de un diálogo o pantalla.
  Future<void> refresh() async {
    final r = _repo;
    await r.load();
    _bytes = await r.cacheBytes();
    _lastBackup = await r.lastBackup();
    _backupDue = await r.backupDue();
    if (!ref.mounted) return;
    state = _snap(r);
  }

  SettingsRepository get repo => _repo;

  Future<void> setStyle(AppStyle s) => _repo.setStyle(s);
  Future<void> setLoudness(bool v) => _repo.setLoudness(v);
  Future<void> setFade(int i) => _repo.setFade(i);
  Future<void> setDj(bool v) => _repo.setDj(v);
  Future<void> setStation(String name, int every) =>
      _repo.setStation(name, every);
  Future<void> setAutoContinue(bool v) => _repo.setAutoContinue(v);
  Future<void> setBtResume(bool v) => _repo.setBtResume(v);
  Future<String?> setAutoSave(bool v) => _repo.setAutoSave(v);
  Future<void> setPocketMode(bool v) => _repo.setPocketMode(v);
  Future<void> setConcertNightOn(bool v) => _repo.setConcertNightOn(v);
  Future<void> setHabitReminders(bool v) => _repo.setHabitReminders(v);
  Future<void> setAutoBrowse(bool v) => _repo.setAutoBrowse(v);
  Future<void> setShowTips(bool v) => _repo.setShowTips(v);
  Future<void> resetTips() => _repo.resetTips();

  Future<void> setMaxSongs(int n) async {
    await _repo.setMaxSongs(n);
    state = _snap(_repo);
  }

  Future<void> setMixSize({int? songs, int? artists}) async {
    await _repo.setMixSize(songs: songs, artists: artists);
    state = _snap(_repo);
  }

  /// Ahorro de batería. Si lo activó el ahorro del teléfono no se puede
  /// apagar aquí: devuelve el texto para avisarlo. Al apagarlo también se
  /// apaga el modo noche de concierto de hoy, que depende de él.
  Future<String?> setBatterySaver(bool v) async {
    final r = _repo;
    if (r.systemSaver) {
      return 'Se apaga solo al quitar el ahorro de batería del teléfono.';
    }
    if (!v && r.concertNight != null && r.concertNightOn) {
      await r.setConcertNightOn(false);
    }
    await r.setSaver(v);
    return null;
  }

  int _taps = 0;
  DateTime _lastTap = DateTime(2000);

  /// Toque en la versión: 7 seguidos (menos de 2 s entre uno y otro)
  /// encienden o apagan el modo para desarrolladores. Devuelve el nuevo
  /// estado, o null si todavía no van 7.
  bool? versionTap([DateTime? at]) {
    final now = at ?? DateTime.now();
    _taps = now.difference(_lastTap) < const Duration(seconds: 2) ? _taps + 1 : 1;
    _lastTap = now;
    if (_taps < 7) return null;
    _taps = 0;
    final on = !_repo.devMode;
    unawaited(_repo.setDevMode(on));
    return on;
  }
}

final settingsViewModelProvider =
    NotifierProvider.autoDispose<SettingsViewModel, SettingsState>(
        SettingsViewModel.new);
