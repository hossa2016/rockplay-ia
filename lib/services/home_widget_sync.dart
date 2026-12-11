import 'dart:async';
import 'dart:io';

import 'package:flutter/painting.dart' show FileImage, MemoryImage, NetworkImage;
import 'package:home_widget/home_widget.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../models/song.dart';
import 'app_log.dart';
import 'data_saver.dart';
import 'music_mode.dart';
import 'playback_ui.dart';
import 'song_artwork.dart';

/// Widget de la pantalla del celular («Seguir escuchando»): título, artista,
/// portada y botón de play/pausa según lo que suena.
class HomeWidgetSync {
  HomeWidgetSync._();
  static final HomeWidgetSync instance = HomeWidgetSync._();

  bool _started = false;

  void start() {
    if (_started) return;
    _started = true;
    final ui = PlaybackUi.instance;
    ui.song.addListener(() => _updateWidget(ui.song.value));
    ui.playing.addListener(() => _widgetPlaying(ui.playing.value));
    // Al cambiar de modo, el widget dice el nombre nuevo.
    MusicModeService.mode.addListener(() {
      _wPlaying = null;
      _widgetPlaying(ui.playing.value);
    });
  }

  String _widgetKey = '';
  bool? _wPlaying;

  /// El widget muestra pausa mientras suena y play si está en pausa.
  Future<void> _widgetPlaying(bool v) async {
    if (_wPlaying == v) return;
    _wPlaying = v;
    try {
      await HomeWidget.saveWidgetData<bool>('np_playing', v);
      await HomeWidget.saveWidgetData<String>(
          'np_brand', MusicModeService.appName);
      await HomeWidget.updateWidget(androidName: 'NowPlayingWidget');
    } catch (e) { AppLog.w('home_widget_sync', e); }
  }

  /// Widget de pantalla de inicio «Seguir escuchando».
  Future<void> _updateWidget(Song? s) async {
    if (s == null) return;
    final k = '${s.title}|${s.artist}';
    if (k == _widgetKey) return;
    _widgetKey = k;
    try {
      await HomeWidget.saveWidgetData<String>('np_title', s.title);
      await HomeWidget.saveWidgetData<String>(
          'np_artist', s.isRadio ? 'Radio en vivo' : s.artist);
      await HomeWidget.updateWidget(androidName: 'NowPlayingWidget');
    } catch (e) { AppLog.w('home_widget_sync', e); }
    unawaited(_widgetCover(s, k));
  }

  /// Portada pequeña en el widget: la del MP3 o una copia de la de internet.
  Future<void> _widgetCover(Song s, String k) async {
    try {
      var url = s.isRadio ? s.image : await SongArtwork.of(s);
      if (k != _widgetKey) return;
      var path = '';
      if (url.startsWith('/')) {
        path = url;
      } else if (url.startsWith('http')) {
        // La carátula pasa por el ahorro de datos: se usa lo que ya bajó
        // (sin pedirla dos veces) y con datos móviles se respeta «sin
        // imágenes».
        final ds = DataSaver.instance;
        final p = await ds.image(url);
        List<int>? bytes;
        if (p is FileImage) {
          path = p.file.path;
        } else if (p is MemoryImage) {
          bytes = p.bytes;
        } else if (p is NetworkImage &&
            (!ds.noMobileImages || await ds.onWifi())) {
          final r =
              await http.get(Uri.parse(url)).timeout(const Duration(seconds: 8));
          if (r.statusCode == 200) bytes = r.bodyBytes;
        }
        if (bytes != null && bytes.length > 500) {
          final dir = await getApplicationDocumentsDirectory();
          final f = File('${dir.path}/widget_cover.jpg');
          await f.writeAsBytes(bytes, flush: true);
          path = f.path;
        }
      }
      if (k != _widgetKey) return;
      await HomeWidget.saveWidgetData<String>('np_cover', path);
      await HomeWidget.updateWidget(androidName: 'NowPlayingWidget');
    } catch (e) { AppLog.w('home_widget_sync', e); }
  }
}
