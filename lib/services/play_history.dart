import 'dart:async';

import '../models/song.dart';
import 'app_log.dart';
import 'library_service.dart';
import 'playback_ui.dart';
import 'stats_service.dart';

/// Anota en el historial y en tus números lo que suena al menos 30 segundos.
class PlayHistory {
  PlayHistory._();
  static final PlayHistory instance = PlayHistory._();

  bool _started = false;
  String _lastLogged = '';

  void start() {
    if (_started) return;
    _started = true;
    final ui = PlaybackUi.instance;
    ui.song.addListener(() => _logLater(ui.song.value));
  }

  Timer? _logTimer;
  String _pendingKey = '';

  /// Cuenta como escuchada solo si suena 30 segundos (antes contaba aunque
  /// la saltaras al segundo y se inflaban tus números).
  void _logLater(Song? s) {
    if (s == null || s.isRadio) return;
    final k = LibraryService.keyOf(s);
    if (k.isEmpty || k == _pendingKey || k == _lastLogged) return;
    _pendingKey = k;
    _logTimer?.cancel();
    _logTimer = Timer(const Duration(seconds: 30), () {
      final cur = PlaybackUi.instance.song.value;
      if (cur != null && LibraryService.keyOf(cur) == k) _logHistory(cur);
      _pendingKey = '';
    });
  }

  Future<void> _logHistory(Song? s) async {
    // Tus MP3 también van al historial y a tus números (antes se saltaban).
    if (s == null || s.isRadio) return;
    final k = LibraryService.keyOf(s);
    if (k.isEmpty || k == _lastLogged) return;
    _lastLogged = k;
    try {
      await LibraryService.instance.addToHistory(s);
      await StatsService.instance.record(s);
      PlaybackUi.instance.bumpLibrary();
    } catch (e) { AppLog.w('play_history', e); }
  }
}
