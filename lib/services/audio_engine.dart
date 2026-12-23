import 'dart:async';

import 'package:just_audio/just_audio.dart';

import '../models/song.dart';
import 'embed_bridge.dart';

/// Un motor de audio: lo que suena ahora (fase 3 de la auditoría).
///
/// El reproductor tenía, repartido en ~15 lugares, «si es video de YouTube
/// usa EmbedBridge; si no, just_audio». Ahora pregunta al motor activo y
/// cada motor sabe cómo hacerlo. Hay dos:
/// - [EmbedEngine]: video de YouTube incrustado (EmbedBridge).
/// - [FileEngine]: archivo, MP3 descargado o radio (just_audio).
abstract interface class AudioEngine {
  /// Está sonando (no en pausa ni cargando).
  bool get playing;
  Duration get position;
  Future<void> pause();
  Future<void> seek(Duration position);

  /// Hay que volver a cargar [s] en vez de reanudar (el video no tiene
  /// id o el reproductor se cerró; el archivo quedó sin cargar).
  bool needsReload(Song s);

  /// Sigue lo que estaba cargado. No espera a que termine de sonar.
  Future<void> resume();

  /// Deja de sonar y suelta lo cargado, porque va a sonar el otro motor.
  Future<void> release();
}

/// Video de YouTube. La posición y el «sonando» llegan por los avisos de
/// EmbedBridge (cada medio segundo), así que el reproductor los anota aquí.
class EmbedEngine implements AudioEngine {
  @override
  bool playing = false;
  @override
  Duration position = Duration.zero;

  EmbedBridge get _e => EmbedBridge.instance;

  @override
  Future<void> pause() => _e.pause();

  @override
  Future<void> seek(Duration position) => _e.seek(position);

  @override
  bool needsReload(Song s) => s.videoId.isEmpty || _e.controller == null;

  @override
  Future<void> resume() => _e.play();

  @override
  Future<void> release() async {
    playing = false;
    // Se suelta el video: deja de bajar datos.
    await _e.release();
  }
}

/// Archivo, MP3 o radio con just_audio.
class FileEngine implements AudioEngine {
  FileEngine(this._p);
  final AudioPlayer _p;

  @override
  bool get playing => _p.playing;

  @override
  Duration get position => _p.position;

  @override
  Future<void> pause() => _p.pause();

  @override
  Future<void> seek(Duration position) => _p.seek(position);

  @override
  bool needsReload(Song s) => _p.processingState == ProcessingState.idle;

  @override
  Future<void> resume() async {
    // Terminó: vuelve a empezar la misma canción.
    if (_p.processingState == ProcessingState.completed) {
      await _p.seek(Duration.zero);
    }
    // play() de just_audio termina cuando se pausa: no se espera.
    unawaited(_p.play());
  }

  @override
  Future<void> release() => _p.stop();
}
