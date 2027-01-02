import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/ai_settings.dart';
import '../../services/app_icon.dart';
import '../../services/app_style.dart';
import '../../services/auto_browse.dart';
import '../../services/auto_continue.dart';
import '../../services/auto_save.dart';
import '../../services/backup_service.dart';
import '../../services/block_service.dart';
import '../../services/data_saver.dart';
import '../../services/dj_voice.dart';
import '../../services/eq_service.dart';
import '../../services/habit_reminders.dart';
import '../../services/help_settings.dart';
import '../../services/intro_day.dart';
import '../../services/loudness_service.dart';
import '../../services/music_mode.dart';
import '../../services/pocket_mode.dart';
import '../../services/bt_resume.dart';

export '../../services/app_style.dart' show AppStyle;

/// Todo lo que Ajustes lee y cambia. La pantalla y su ViewModel no tocan
/// los servicios: pasan por aquí (así se puede probar con uno falso).
abstract interface class SettingsRepository {
  /// Avisa cuando cambia cualquier ajuste que se ve en la pantalla.
  Listenable get changes;

  /// Carga lo que hace falta antes de mostrar (claves, caché, filtros).
  Future<void> load();

  // --- General
  bool get generalMode;
  String get appName;
  String get myArtistsLabel;
  AppStyle get style;
  Future<void> setStyle(AppStyle s);
  String styleLabel(AppStyle s);
  String styleDescription(AppStyle s);
  bool get introEnabled;
  Future<void> setIntroEnabled(bool v);
  bool get reduceGlass;
  bool get lowEnd;
  Future<void> setReduceGlass(bool v);
  bool get darkGlass;
  Future<void> setDarkGlass(bool v);
  /// Ícono del escritorio: (id, nombre, imagen).
  List<(String, String, String)> get appIcons;
  Future<String> appIcon();
  Future<bool> setAppIcon(String id);
  String get geminiKey;
  String get groqKey;

  // --- Sonido
  bool get eqEnabled;
  String get eqPreset;
  bool get loudness;
  Future<void> setLoudness(bool v);
  int get fadeMode;
  List<String> get fadeLabels;
  Future<void> setFade(int i);
  bool get djOn;
  Future<void> setDj(bool v);
  int get djEvery;
  List<int> get djEveryOptions;
  String get station;
  Future<void> setStation(String name, int every);

  // --- Tu gusto
  List<String> get blockedNames;
  List<String> get blockedSongs;
  List<(String, String, DateTime)> get rested;
  Future<void> unblock(String name);
  Future<void> unblockSong(String label);
  Future<void> unrest(String key);
  int get badVideoCount;

  // --- Reproducción
  bool get autoContinue;
  Future<void> setAutoContinue(bool v);
  bool get btResume;
  Future<void> setBtResume(bool v);
  bool get autoSave;

  /// null si se encendió; si no, el texto del error para mostrar.
  Future<String?> setAutoSave(bool v);
  bool get pocketMode;
  Future<void> setPocketMode(bool v);

  // --- Batería y avisos
  bool get batterySaver;
  bool get systemSaver;
  Future<void> setSaver(bool v);
  String? get concertNight;
  bool get concertNightOn;
  Future<void> setConcertNightOn(bool v);
  bool get habitReminders;
  Future<void> setHabitReminders(bool v);
  bool get autoBrowse;
  Future<void> setAutoBrowse(bool v);

  // --- Datos
  Future<int> cacheBytes();
  /// «Permitir la vista Video con datos móviles».
  bool get videoOnMobile;
  Future<DateTime?> lastBackup();
  Future<bool> backupDue();
  Future<int> exportBackup({bool keys = false, String? password});
  Future<Map<String, dynamic>?> pickBackup();
  bool hasSealedKeys(Map<String, dynamic> j);
  bool hasLegacyKeys(Map<String, dynamic> j);
  Future<Map<String, dynamic>?> openKeys(Map<String, dynamic> j, String pw);
  Future<int> restoreBackup(Map<String, dynamic> j,
      {required bool merge, Map<String, dynamic>? keys, bool legacyKeys = false});
  bool get devMode;
  Future<void> setDevMode(bool v);

  // --- Avanzado
  int get maxSongs;
  List<int> get maxSongOptions;
  Future<void> setMaxSongs(int n);
  int get mixSongs;
  int get mixArtists;
  List<int> get mixSongOptions;
  List<int> get mixArtistOptions;
  Future<void> setMixSize({int? songs, int? artists});

  // --- Ayuda
  bool get showTips;
  Future<void> setShowTips(bool v);
  Future<void> resetTips();
}

class AppSettingsRepository implements SettingsRepository {
  AppSettingsRepository();

  AiSettings get _ai => AiSettings.instance;
  DataSaver get _ds => DataSaver.instance;
  BlockService get _bl => BlockService.instance;
  DjVoice get _dj => DjVoice.instance;

  @override
  late final Listenable changes = Listenable.merge([
    MusicModeService.mode,
    AppStyleService.style,
    AppStyleService.reduceGlass,
    AppStyleService.saverManual,
    AppStyleService.systemSaver,
    AppStyleService.batterySaver,
    AppStyleService.concertNight,
    AppStyleService.concertNightOn,
    LoudnessService.on,
    FadePrefs.mode,
    _dj.on,
    _dj.every,
    _dj.station,
    AutoContinue.on,
    BtResume.on,
    AutoSave.instance.on,
    PocketMode.instance.on,
    HabitReminders.on,
    AutoBrowse.on,
    HelpSettings.showTips,
    HelpSettings.devMode,
    EqService.instance,
  ]);

  @override
  Future<void> load() async {
    await _ai.load();
    await _ds.load();
    await _bl.ensureLoaded();
    await BadVideos.load();
  }

  @override
  bool get generalMode => MusicModeService.general;
  @override
  String get appName => MusicModeService.appName;
  @override
  String get myArtistsLabel => MusicModeService.profile.myArtists;
  @override
  AppStyle get style => AppStyleService.style.value;
  @override
  Future<void> setStyle(AppStyle s) => AppStyleService.set(s);
  @override
  String styleLabel(AppStyle s) => AppStyleService.label(s);
  @override
  String styleDescription(AppStyle s) => AppStyleService.describe(s);
  @override
  bool get introEnabled => IntroDay.enabled;
  @override
  Future<void> setIntroEnabled(bool v) => IntroDay.setEnabled(v);
  @override
  bool get reduceGlass => AppStyleService.reduceGlass.value;
  @override
  bool get lowEnd => AppStyleService.lowEnd;
  @override
  Future<void> setReduceGlass(bool v) => AppStyleService.setReduceGlass(v);
  @override
  bool get darkGlass => AppStyleService.darkGlass.value;
  @override
  Future<void> setDarkGlass(bool v) => AppStyleService.setDarkGlass(v);
  @override
  List<(String, String, String)> get appIcons => AppIcon.options;
  @override
  Future<String> appIcon() => AppIcon.current();
  @override
  Future<bool> setAppIcon(String id) => AppIcon.set(id);
  @override
  String get geminiKey => _ai.geminiKey;
  @override
  String get groqKey => _ai.groqKey;

  @override
  bool get eqEnabled => EqService.instance.enabled;
  @override
  String get eqPreset => EqService.instance.preset;
  @override
  bool get loudness => LoudnessService.on.value;
  @override
  Future<void> setLoudness(bool v) => LoudnessService.instance.set(v);
  @override
  int get fadeMode => FadePrefs.mode.value;
  @override
  List<String> get fadeLabels => FadePrefs.labels;
  @override
  Future<void> setFade(int i) => FadePrefs.set(i);
  @override
  bool get djOn => _dj.on.value;
  @override
  Future<void> setDj(bool v) => _dj.set(v);
  @override
  int get djEvery => _dj.every.value;
  @override
  List<int> get djEveryOptions => DjVoice.everyOptions;
  @override
  String get station => _dj.station.value;
  @override
  Future<void> setStation(String name, int every) async {
    await _dj.setStation(name);
    await _dj.setEvery(every);
  }

  @override
  List<String> get blockedNames => _bl.names;
  @override
  List<String> get blockedSongs => _bl.songs;
  @override
  List<(String, String, DateTime)> get rested => _bl.rested;
  @override
  Future<void> unblock(String name) => _bl.remove(name);
  @override
  Future<void> unblockSong(String label) => _bl.removeSong(label);
  @override
  Future<void> unrest(String key) => _bl.unrestKey(key);
  @override
  int get badVideoCount => BadVideos.ids.length;

  @override
  bool get autoContinue => AutoContinue.on.value;
  @override
  Future<void> setAutoContinue(bool v) => AutoContinue.set(v);

  @override
  bool get btResume => BtResume.on.value;

  @override
  Future<void> setBtResume(bool v) => BtResume.set(v);
  @override
  bool get autoSave => AutoSave.instance.on.value;
  @override
  Future<String?> setAutoSave(bool v) async {
    if (!v) {
      await AutoSave.instance.disable();
      return null;
    }
    return AutoSave.instance.enable();
  }

  @override
  bool get pocketMode => PocketMode.instance.on.value;
  @override
  Future<void> setPocketMode(bool v) => PocketMode.instance.set(v);

  @override
  bool get batterySaver => AppStyleService.batterySaver.value;
  @override
  bool get systemSaver => AppStyleService.systemSaver.value;
  @override
  Future<void> setSaver(bool v) => AppStyleService.setSaver(v);
  @override
  String? get concertNight => AppStyleService.concertNight.value;
  @override
  bool get concertNightOn => AppStyleService.concertNightOn.value;
  @override
  Future<void> setConcertNightOn(bool v) =>
      AppStyleService.setConcertNightOn(v);
  @override
  bool get habitReminders => HabitReminders.on.value;
  @override
  Future<void> setHabitReminders(bool v) => HabitReminders.setEnabled(v);
  @override
  bool get autoBrowse => AutoBrowse.on.value;
  @override
  Future<void> setAutoBrowse(bool v) => AutoBrowse.setEnabled(v);

  @override
  Future<int> cacheBytes() => _ds.sizeBytes();
  @override
  bool get videoOnMobile => _ds.videoOnMobile;
  @override
  Future<DateTime?> lastBackup() => BackupService.lastBackup();
  @override
  Future<bool> backupDue() => BackupService.due();
  @override
  Future<int> exportBackup({bool keys = false, String? password}) =>
      BackupService.export(keys: keys, password: password);
  @override
  Future<Map<String, dynamic>?> pickBackup() => BackupService.pick();
  @override
  bool hasSealedKeys(Map<String, dynamic> j) => BackupService.hasSealedKeys(j);
  @override
  bool hasLegacyKeys(Map<String, dynamic> j) => BackupService.hasLegacyKeys(j);
  @override
  Future<Map<String, dynamic>?> openKeys(Map<String, dynamic> j, String pw) =>
      BackupService.openKeys(j, pw);
  @override
  Future<int> restoreBackup(Map<String, dynamic> j,
          {required bool merge,
          Map<String, dynamic>? keys,
          bool legacyKeys = false}) =>
      BackupService.restore(j,
          merge: merge, keys: keys, legacyKeys: legacyKeys);
  @override
  bool get devMode => HelpSettings.devMode.value;
  @override
  Future<void> setDevMode(bool v) => HelpSettings.setDevMode(v);

  @override
  int get maxSongs => _ai.maxSongs;
  @override
  List<int> get maxSongOptions => AiSettings.maxOptions;
  @override
  Future<void> setMaxSongs(int n) async {
    _ai.maxSongs = n;
    await _ai.save();
  }

  @override
  int get mixSongs => _ds.mixSongs;
  @override
  int get mixArtists => _ds.mixArtists;
  @override
  List<int> get mixSongOptions => DataSaver.mixSongOptions;
  @override
  List<int> get mixArtistOptions => DataSaver.mixArtistOptions;
  @override
  Future<void> setMixSize({int? songs, int? artists}) async {
    if (songs != null) _ds.mixSongs = songs;
    if (artists != null) _ds.mixArtists = artists;
    await _ds.save();
  }

  @override
  bool get showTips => HelpSettings.showTips.value;
  @override
  Future<void> setShowTips(bool v) => HelpSettings.setShowTips(v);
  @override
  Future<void> resetTips() => HelpSettings.resetTips();
}

final settingsRepositoryProvider =
    Provider<SettingsRepository>((ref) => AppSettingsRepository());
