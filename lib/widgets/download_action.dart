import '../services/auto_save.dart';
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../core/friendly_error.dart';
import '../models/song.dart';
import '../services/capture_service.dart';
import '../services/download_service.dart';
import '../services/playback_service.dart';
import '../theme/app_theme.dart';
import '../services/playback_ui.dart';

/// Descarga o quita la descarga de [song]. Si YouTube no deja bajarla
/// directo, ofrece grabarla mientras suena.
Future<void> toggleDownload(BuildContext context, Song song) async {
  final dl = DownloadService.instance;
  await dl.load();
  if (!context.mounted) return;
  final m = ScaffoldMessenger.of(context);
  if (dl.isSaved(song)) {
    await dl.remove(song);
    m
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
          persist: false, content: Text('Se quitó «${song.title}» de Descargadas.')));
    return;
  }
  final k = DownloadService.keyOf(song);
  // Aviso que muestra el avance (%) mientras descarga.
  m
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
        persist: false,
        duration: const Duration(minutes: 10),
        content: ValueListenableBuilder<Map<String, double>>(
          valueListenable: dl.progress,
          builder: (context, p, _) {
            final v = p[k];
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(v == null || v == 0
                    ? 'Buscando cómo bajar «${song.title}»…'
                    : 'Descargando «${song.title}» · ${(v * 100).round()} %'),
                const SizedBox(height: 8),
                LinearProgressIndicator(value: v == null || v == 0 ? null : v),
              ],
            );
          },
        )));
  try {
    // Si en 25 s no empezó a bajar, YouTube lo está bloqueando: se pasa
    // directo a «grabar mientras suena» en vez de quedarse esperando.
    final job = dl.download(song);
    unawaited(job.catchError((_) {}));
    final watch = Completer<void>();
    final t0 = DateTime.now();
    final timer = Timer.periodic(const Duration(seconds: 2), (t) {
      final v = dl.progress.value[k] ?? 0;
      if (v == 0 && DateTime.now().difference(t0).inSeconds >= 25) {
        t.cancel();
        dl.cancel(k);
        if (!watch.isCompleted) watch.completeError('lento');
      }
    });
    try {
      await Future.any([job, watch.future]);
    } finally {
      timer.cancel();
    }
    m
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
          persist: false, content: Text('«${song.title}» ya suena sin internet.')));
  } catch (e) {
    m.hideCurrentSnackBar();
    if (!context.mounted) return;
    // Con «Guardar lo que escucho» encendido: basta con que suene entera.
    if (AutoSave.instance.on.value) {
      final cur = PlaybackUi.instance.song.value;
      if (cur != null && DownloadService.keyOf(cur) == k) {
        await AutoSave.instance.restartCurrent();
        m.showSnackBar(const SnackBar(
            persist: false,
            content: Text('La pongo desde el inicio: se guardará cuando termine.')));
      } else {
        m.showSnackBar(const SnackBar(
            persist: false,
            content: Text('Ponla y déjala sonar completa: se guardará sola.')));
      }
      return;
    }
    // Plan B: grabarla mientras suena.
    if (await Capture.supported() && context.mounted) {
      final go = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('YouTube no deja bajarla directo'),
          content: const Text(
              'Puedo guardarla mientras suena: la canción se reproduce completa y queda '
              'guardada para escucharla sin internet.\n\n'
              'Tarda lo que dura la canción. Android te pedirá permiso para grabar el sonido '
              'de la app. No cambies de canción hasta que termine.'),
          actions: [
            TextButton(
                style: TextButton.styleFrom(foregroundColor: context.palette.textDim),
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Cancelar')),
            FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Grabar mientras suena')),
          ],
        ),
      );
      if (go == true && context.mounted) {
        await recordWhilePlaying(context, song);
      }
      return;
    }
    m.showSnackBar(SnackBar(persist: false, content: Text(friendlyError(e))));
  }
}

bool _recBusy = false;

/// Reproduce [song] desde el inicio y la graba hasta que termina.
Future<void> recordWhilePlaying(BuildContext context, Song song) async {
  if (_recBusy) return;
  final m = ScaffoldMessenger.of(context);
  void say(String t) => m
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(persist: false, content: Text(t)));

  final mic = await Permission.microphone.request();
  if (!mic.isGranted) {
    say('Android necesita el permiso de micrófono para grabar el sonido de la app.');
    return;
  }
  final svc = PlaybackService.instance;
  final ui = PlaybackUi.instance;
  final path = await DownloadService.instance.newRecordingPath();
  await svc.pause();
  final ok = await Capture.start(path);
  if (!ok) {
    say('Sin ese permiso no puedo grabarla.');
    return;
  }
  _recBusy = true;
  await svc.setRecording(true);

  bool same(Song? s) =>
      s != null &&
      DownloadService.keyOf(s) == DownloadService.keyOf(song);
  if (same(ui.song.value)) {
    await svc.seek(Duration.zero);
    await svc.play();
  } else {
    await svc.playQueue([song], 0);
  }

  final done = Completer<void>();
  var started = false;
  var maxPos = Duration.zero;
  Duration? total;
  void check() {
    final s = ui.song.value;
    final pos = ui.position.value;
    final d = ui.duration.value;
    if (same(s)) {
      if (pos > maxPos) maxPos = pos;
      if (d != null && d.inSeconds > 5) total = d;
      if (pos.inSeconds >= 1) started = true;
      final t = total;
      if (started && t != null && pos >= t - const Duration(milliseconds: 1200)) {
        if (!done.isCompleted) done.complete();
      }
    } else if (started || !same(s)) {
      // Cambió de canción (o se acabó la cola y siguió otra).
      if (started && !done.isCompleted) done.complete();
    }
  }

  ui.position.addListener(check);
  ui.song.addListener(check);
  m
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      persist: false,
      duration: const Duration(minutes: 30),
      content: ValueListenableBuilder<Duration>(
        valueListenable: ui.position,
        builder: (context, pos, _) {
          final t = total ?? ui.duration.value;
          final v = (t == null || t.inMilliseconds == 0)
              ? null
              : (pos.inMilliseconds / t.inMilliseconds).clamp(0.0, 1.0);
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(v == null
                  ? 'Preparando la grabación de «${song.title}»…'
                  : 'Grabando «${song.title}» · ${(v * 100).round()} % · no cambies de canción'),
              const SizedBox(height: 8),
              LinearProgressIndicator(value: v),
            ],
          );
        },
      ),
      action: SnackBarAction(
        label: 'Cancelar',
        onPressed: () {
          if (!done.isCompleted) done.completeError('cancel');
        },
      ),
    ));

  var cancelled = false;
  try {
    // Tope: 20 minutos.
    await done.future.timeout(const Duration(minutes: 20));
  } catch (_) {
    cancelled = true;
  }
  ui.position.removeListener(check);
  ui.song.removeListener(check);
  await svc.setRecording(false);
  _recBusy = false;

  final t = total;
  final covered = t == null || t.inMilliseconds == 0
      ? 0.0
      : maxPos.inMilliseconds / t.inMilliseconds;
  if (cancelled || covered < 0.9) {
    await Capture.cancel();
    say(cancelled
        ? 'Grabación cancelada.'
        : 'Se cambió de canción antes de terminar; no se guardó. Prueba de nuevo.');
    return;
  }
  final bytes = await Capture.stop();
  if (bytes < 50000 || !File(path).existsSync()) {
    say('No se grabó sonido. Prueba de nuevo con el volumen de la app activo.');
    return;
  }
  await DownloadService.instance.addRecorded(song, path, File(path).lengthSync());
  say('«${song.title}» ya suena sin internet.');
}
