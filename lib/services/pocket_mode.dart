import 'app_log.dart';
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../models/song.dart';
import 'alarm_service.dart';
import 'download_service.dart';
import 'playback_service.dart';
import 'prefs.dart';
import 'radio_service.dart';
import '../widgets/player_route.dart';

/// «Modo bolsillo»: con la pantalla apagada, las canciones de YouTube gastan
/// mucha más batería (el teléfono decodifica un video que nadie ve). Si está
/// activo y la siguiente canción es de YouTube, la música sigue con tus
/// descargas o, si no tienes, con tu última emisora.
class PocketMode with WidgetsBindingObserver {
  PocketMode._();
  static final PocketMode instance = PocketMode._();

  final ValueNotifier<bool> on = ValueNotifier<bool>(false);
  bool _away = false;
  bool _switching = false;
  // Vive lo que vive la app (servicio único): no se cancela.
  // ignore: cancel_subscriptions
  StreamSubscription<Song?>? _sub;

  /// Se puede llamar más de una vez: solo la primera hace algo.
  bool _inited = false;

  Future<void> init() async {
    if (_inited) return;
    _inited = true;
    final sp = await Prefs.get();
    on.value = sp.getBool('pocket_mode') ?? false;
    WidgetsBinding.instance.addObserver(this);
    _sub ??= PlaybackService.instance.currentSong.listen(_onSong);
  }

  Future<void> set(bool v) async {
    on.value = v;
    final sp = await Prefs.get();
    await sp.setBool('pocket_mode', v);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _away = state == AppLifecycleState.paused || state == AppLifecycleState.hidden;
  }

  /// YouTube = ni radio ni archivo en el teléfono.
  static bool isStreamed(Song s) =>
      !s.isRadio && !s.query.startsWith('local:') && !DownloadService.instance.isOffline(s);

  static const MethodChannel _ch = MethodChannel('rockplay/capture');

  /// Pantalla realmente apagada (no solo «usando otra app»).
  Future<bool> _screenOff() async {
    try {
      return !(await _ch.invokeMethod<bool>('screenOn') ?? true);
    } catch (err) {
      AppLog.w('pocket_mode', err);
      return false;
    }
  }

  Future<void> _onSong(Song? s) async {
    if (!on.value || !_away || _switching || s == null) return;
    if (!isStreamed(s)) return;
    if (!await _screenOff()) return;
    _switching = true;
    // Se guarda la cola para poder volver (desde el aviso).
    final q = PlaybackService.instance.queueNow;
    if (q.isNotEmpty) {
      _saved = List<Song>.of(q);
      _savedIndex = PlaybackService.instance.indexNow;
    }
    try {
      final downloads = List<Song>.of(DownloadService.instance.songs);
      if (downloads.length >= 3) {
        // Primero las del mismo artista, luego el resto al azar.
        downloads.shuffle();
        downloads.sort((a, b) => (b.artist == s.artist ? 1 : 0) - (a.artist == s.artist ? 1 : 0));
        nowSource.value = 'Modo bolsillo · tus descargas';
        await PlaybackService.instance.playQueue(downloads.take(100).toList(), 0);
        unawaited(_tell('Seguí con tus descargas para cuidar la batería.'));
        return;
      }
      final st = await RadioService.instance.last();
      if (st != null) {
        nowSource.value = 'Modo bolsillo · radio';
        await PlaybackService.instance.playQueue([st.toSong()], 0);
        unawaited(_tell('Seguí con ${st.name} para cuidar la batería.'));
      }
    } catch (e) { AppLog.w('pocket_mode', e); } finally {
      // Una sola vez por salida de la app.
      Future<void>.delayed(const Duration(seconds: 5), () => _switching = false);
      _away = false;
    }
  }

  List<Song>? _saved;
  int _savedIndex = 0;
  bool get canRestore => _saved != null;

  /// Vuelve a la cola que sonaba antes del cambio (empieza en la canción
  /// de YouTube que se saltó).
  Future<void> restore() async {
    final q = _saved;
    if (q == null) return;
    _saved = null;
    nowSource.value = 'Tu cola';
    await PlaybackService.instance.playQueue(q, _savedIndex.clamp(0, q.length - 1));
  }

  Future<void> _tell(String body) => AlarmService.instance.notify(
      799998, 'Modo bolsillo', '$body Toca para volver a tu cola.',
      route: 'go:pocket-back');
}
