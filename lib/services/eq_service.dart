import 'package:audio_session/audio_session.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import 'dart:io';

import '../models/song.dart';
import 'music_mode.dart';
import 'app_style.dart';
import 'embed_bridge.dart';
import 'prefs.dart';
import 'app_log.dart';

part 'eq/eq_curves.dart';

/// Sugerencia del asistente para una canción.
class EqSuggestion {
  final String preset;
  final String reason;
  final String source; // Gemini, Groq o Reglas
  const EqSuggestion(this.preset, this.reason, this.source);
}

/// Ecualizador de 10 bandas.
/// - YouTube integrado: filtros de Web Audio dentro del WebView del reproductor.
/// - Radio / just_audio: AndroidEqualizer del sistema.
class EqService extends ChangeNotifier {
  EqService._();
  static final EqService instance = EqService._();

  static const List<int> freqs = [31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000];
  static const List<String> labels = ['31', '62', '125', '250', '500', '1k', '2k', '4k', '8k', '16k'];

  static const Map<String, List<double>> presets = {
    'Rock': [5, 4, 3, 1, -1, -1, 1, 3, 4, 5],
    'Metal': [6, 5, 2, 0, -2, -1, 2, 4, 5, 4],
    'Grunge': [4, 4, 3, 2, 0, -1, 1, 2, 2, 2],
    'Punk': [3, 3, 2, 0, 0, 1, 3, 4, 4, 3],
    'Clásico': [3, 3, 2, 1, 0, 0, 1, 2, 3, 3],
    'Acústico': [2, 2, 1, 1, 0, 1, 2, 3, 3, 2],
    'En vivo': [2, 2, 1, 0, -1, 0, 1, 2, 3, 3],
    'Voces': [-2, -1, 0, 1, 3, 4, 4, 3, 1, 0],
    'Graves': [7, 6, 4, 2, 0, 0, 0, 0, 0, 0],
    'Plano': [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    // Modo «Todos los géneros».
    'Pop': [-1, 0, 2, 3, 3, 2, 1, 1, 2, 2],
    'Urbano': [7, 6, 4, 1, -1, 0, 1, 1, 2, 2],
    'Salsa': [3, 3, 1, 0, 1, 2, 3, 4, 3, 2],
  };

  /// Nombres viejos (antes había dos por curva) → el único actual.
  static const Map<String, String> _renamed = {
    'Voz': 'Voces',
    'Más graves': 'Graves',
  };

  static const List<String> _rockNames = [
    'Rock', 'Metal', 'Grunge', 'Punk', 'Clásico', 'Acústico', 'En vivo',
    'Voces', 'Graves', 'Plano',
  ];
  static const List<String> _generalNames = [
    'Pop', 'Urbano', 'Salsa', 'Acústico', 'Voces', 'Graves', 'En vivo', 'Plano',
  ];

  /// Preajustes que se muestran en el modo actual.
  static List<String> get visible =>
      MusicModeService.general ? _generalNames : _rockNames;

  static String get defaultPreset => GenreProfile.current.eqDefault;

  /// Al cambiar de modo: si el preajuste no existe en el nuevo, se pasa al
  /// de por defecto (los ajustes personalizados se respetan).
  void syncMode() {
    // La sugerencia era del otro modo («Pop» en rock): se descarta y se
    // pide de nuevo para la canción actual.
    if (suggestion != null && !visible.contains(suggestion!.preset)) {
      suggestion = null;
      suggestionFor = '';
      final s = _lastSong;
      if (auto && s != null && !s.isRadio) unawaited(_suggestAndApply(s));
      notifyListeners();
    }
    if (preset == 'Personalizado' || visible.contains(preset)) return;
    applyPreset(defaultPreset);
  }

  /// Ecualizador del sistema para el reproductor just_audio (radio y audio directo).
  final AndroidEqualizer androidEq = AndroidEqualizer();

  bool enabled = true;
  bool auto = false;
  /// Recordar un preajuste por audífono o salida (parlante, Bluetooth…).
  bool perDevice = false;
  String device = 'Parlante del teléfono';
  Map<String, String> _devPreset = {};
  String preset = defaultPreset;
  List<double> gains = List<double>.from(presets[defaultPreset]!);

  /// Estado del ecualizador en el reproductor de YouTube, para mostrarlo.
  String embedStatus = '';
  EqSuggestion? suggestion;
  String suggestionFor = '';
  bool suggesting = false;

  final Map<String, EqSuggestion> _cache = {};

  Future<void> _saveCache() async {
    try {
      final entries = _cache.entries.toList();
      final keep = entries.length > 400 ? entries.sublist(entries.length - 400) : entries;
      final p = await Prefs.get();
      await p.setString('eq_cache', jsonEncode({
        for (final e in keep) e.key: [e.value.preset, e.value.reason, e.value.source]
      }));
    } catch (e) { AppLog.w('eq_service', e); }
  }
  Timer? _timer;
  bool _inited = false;

  /// La canción que suena y si está sonando los pasa main.dart al
  /// arrancar: el ecualizador no importa el reproductor (antes armaban un
  /// ciclo reproductor → ecualizador → reproductor).
  Stream<Song?> _songs = const Stream<Song?>.empty();
  bool Function() _isPlaying = () => false;

  Future<void> init(
      {required Stream<Song?> songs, required bool Function() isPlaying}) async {
    if (_inited) return;
    _inited = true;
    _songs = songs;
    _isPlaying = isPlaying;
    try {
      final p = await Prefs.get();
      enabled = p.getBool('eq_on') ?? true;
      auto = p.getBool('eq_auto') ?? false;
      perDevice = p.getBool('eq_per_device') ?? false;
      autoNoise = p.getBool('eq_auto_noise') ?? false;
      if (autoNoise) _startAutoNoise();
      final dp = p.getString('eq_dev_presets');
      if (dp != null) {
        _devPreset = (jsonDecode(dp) as Map).map((k, v) => MapEntry('$k', '$v'));
      }
      preset = p.getString('eq_preset') ?? defaultPreset;
      preset = _renamed[preset] ?? preset;
      final c = p.getString('eq_cache');
      if (c != null) {
        final m = jsonDecode(c) as Map<String, dynamic>;
        m.forEach((k, v) {
          if (v is List && v.length == 3) {
            _cache[k] = EqSuggestion(v[0].toString(), v[1].toString(), v[2].toString());
          }
        });
      }
      final g = p.getString('eq_gains');
      if (g != null) {
        final l = (jsonDecode(g) as List).map((e) => (e as num).toDouble()).toList();
        if (l.length == 10) gains = l;
      }
    } catch (e) { AppLog.w('eq_service', e); }
    // Preajuste guardado de rock («Metal») abriendo en modo general.
    syncMode();
    // YouTube puede cambiar el elemento de video al pasar de canción: se
    // reaplica cada 3 s durante los primeros 15 s de cada canción y después
    // solo cada 30 s (antes era cada 3 s siempre; ahorra batería).
    _startTimer();
    try {
      _songs.listen(_onSong);
    } catch (e) { AppLog.w('eq_service', e); }
    unawaited(applyAll());
    unawaited(_watchDevices());
  }

  /// Salida actual: audífonos Bluetooth/cable si hay, si no el parlante.
  Future<void> _watchDevices() async {
    try {
      final session = await AudioSession.instance;
      Future<void> check() async {
        final ds = await session.getDevices(includeInputs: false);
        AudioDevice? best;
        // Por nombre del tipo: cubre Bluetooth clásico, LE Audio/BLE,
        // cable y USB-C (los nombres exactos cambian entre versiones).
        final wanted = RegExp(r'bluetooth|ble|headset|headphones|usb|hearing',
            caseSensitive: false);
        for (final d in ds) {
          if (wanted.hasMatch(d.type.name)) {
            best = d;
            break;
          }
        }
        final name = best == null
            ? 'Parlante del teléfono'
            : (best.name.trim().isEmpty ? 'Audífonos' : best.name.trim());
        _earType = best == null ? '' : best.type.name;
        if (name == device) return;
        device = name;
        final pr = _devPreset[name];
        if (perDevice && pr != null && presets.containsKey(pr)) {
          applyPreset(pr);
        } else {
          notifyListeners();
        }
      }

      await check();
      session.devicesChangedEventStream.listen((_) async {
        try {
          await check();
        } catch (e) { AppLog.w('eq_service', e); }
      });
    } catch (e) { AppLog.w('eq_service', e); }
  }

  Future<void> setPerDevice(bool v) async {
    perDevice = v;
    if (v && preset != 'Personalizado') _devPreset[device] = preset;
    await _save();
    notifyListeners();
  }

  Future<void> _save() async {
    try {
      final p = await Prefs.get();
      await p.setBool('eq_on', enabled);
      await p.setBool('eq_auto', auto);
      await p.setBool('eq_per_device', perDevice);
      await p.setString('eq_dev_presets', jsonEncode(_devPreset));
      await p.setString('eq_preset', preset);
      await p.setString('eq_gains', jsonEncode(gains));
    } catch (e) { AppLog.w('eq_service', e); }
  }

  // ------------------------------------------------------------ cambios

  void setEnabled(bool v) {
    enabled = v;
    _changed();
  }

  void setAuto(bool v) {
    auto = v;
    _changed();
    if (v) {
      final s = _lastSong;
      if (s != null) unawaited(_suggestAndApply(s));
    }
  }

  void applyPreset(String name) {
    name = _renamed[name] ?? name;
    final p = presets[name];
    if (p == null) return;
    preset = name;
    if (perDevice) _devPreset[device] = name;
    gains = List<double>.from(p);
    _changed();
  }

  void setGain(int band, double db) {
    gains[band] = db.clamp(-12, 12).toDouble();
    preset = 'Personalizado';
    _changed();
  }

  void _changed() {
    notifyListeners();
    unawaited(_save());
    unawaited(applyAll());
  }

  Future<void> applyAll() async {
    await _applyEmbed();
    await applyAndroid();
  }

  // ------------------------------------------------------------ ruido ambiente

  /// «Compensar el ruido de alrededor» (0 = silencio, 1 = mucho ruido). Se
  /// suma a la curva elegida sin cambiarla: más graves y más presencia,
  /// que es lo primero que se pierde en la calle o el bus.
  double noiseLevel = 0;
  static const List<double> _noiseCurve = [3, 3, 2, 1, 0, 0, 1, 2, 1.5, 0];

  /// Curva efectiva: la elegida + la compensación de ruido.
  List<double> get _eff => [
        for (var i = 0; i < gains.length; i++)
          gains[i] + _noiseCurve[i] * noiseLevel
      ];

  /// Escucha 2 s con el micrófono (mejor con audífonos puestos) y ajusta la
  /// compensación. Devuelve el nivel medido en dBFS, o null si no se pudo.
  /// El audio no se guarda: el archivo temporal se borra al terminar.
  Future<double?> measureNoise({bool ask = true}) async {
    if (ask) {
      if (!await Permission.microphone.request().isGranted) return null;
    } else if (!await Permission.microphone.isGranted) {
      return null;
    }
    final rec = AudioRecorder();
    final dir = await getTemporaryDirectory();
    final path = '${dir.path}/ruido.m4a';
    final samples = <double>[];
    try {
      await rec.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: path);
      for (var i = 0; i < 10; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        final a = await rec.getAmplitude();
        if (a.current.isFinite && a.current > -160) samples.add(a.current);
      }
    } catch (err) {
      AppLog.w('eq_service', err);
      return null;
    } finally {
      try {
        await rec.stop();
      } catch (e) { AppLog.w('eq_service', e); }
      try {
        await rec.dispose();
      } catch (e) { AppLog.w('eq_service', e); }
      try {
        await File(path).delete();
      } catch (e) { AppLog.w('eq_service', e); }
    }
    if (samples.isEmpty) return null;
    samples.sort();
    final db = samples[samples.length ~/ 2]; // mediana
    noiseLevel = ((db + 55) / 35).clamp(0.0, 1.0);
    await applyAll();
    notifyListeners();
    return db;
  }

  /// Medición automática cada 10 minutos, solo con la app abierta (el
  /// sistema no deja usar el micrófono en segundo plano sin avisar).
  bool autoNoise = false;
  Timer? _noiseTimer;

  Future<void> setAutoNoise(bool v) async {
    if (v && !await Permission.microphone.request().isGranted) return;
    autoNoise = v;
    try {
      final p = await Prefs.get();
      await p.setBool('eq_auto_noise', v);
    } catch (e) { AppLog.w('eq_service', e); }
    if (v) {
      _startAutoNoise();
      if (onHeadphones) unawaited(measureNoise(ask: false));
    } else {
      _noiseTimer?.cancel();
      _noiseTimer = null;
    }
    notifyListeners();
  }

  DateTime _songAt = DateTime.now();
  int _eqTicks = 0;

  String _earType = '';

  /// Para medir ruido: cable, USB, audífonos de llamada y BLE de audífono
  /// son audífonos. Un Bluetooth normal (A2DP) puede ser un parlante, así
  /// que solo cuenta si el nombre parece de audífonos.
  bool get onHeadphones {
    if (device.isEmpty || device == 'Parlante del teléfono') return false;
    final t = _earType.toLowerCase();
    if (RegExp(r'wired|usb|sco|hearing|bleheadset').hasMatch(t)) return true;
    if (t.contains('speaker')) return false;
    return looksLikeEarphones(device);
  }

  static bool looksLikeEarphones(String name) => RegExp(
          r'bud|pod|ear|head|auricular|aud[ií]fono|wh-|wf-|wi-|qc|jabra|beats|tws|freeclip|live\d|dots',
          caseSensitive: false)
      .hasMatch(name);

  bool _playingNow() {
    try {
      return _isPlaying();
    } catch (err) {
      AppLog.w('eq_service', err);
      return false;
    }
  }

  void _startAutoNoise() {
    _noiseTimer?.cancel();
    _noiseTimer = Timer.periodic(const Duration(minutes: 10), (_) {
      if (!autoNoise) return;
      if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return;
      // Con el parlante el micrófono oye la propia música y la compensación
      // subiría en bucle; sin música no hace falta (ahorra batería).
      if (!onHeadphones || !_playingNow() || AppStyleService.batterySaver.value) return;
      unawaited(measureNoise(ask: false));
    });
  }

  void clearNoise() {
    noiseLevel = 0;
    applyAll();
    notifyListeners();
  }

  // ------------------------------------------------------------ YouTube (Web Audio)

  bool _busy = false;
  Future<void> _applyEmbed() async {
    if (_busy) return;
    final c = EmbedBridge.instance.controller;
    if (c == null) return;
    _busy = true;
    try {
      final r = await c.webViewController
          .runJavaScriptReturningResult(_js())
          .timeout(const Duration(seconds: 3));
      var s = r.toString();
      if (s.length >= 2 && s.startsWith('"') && s.endsWith('"')) s = s.substring(1, s.length - 1);
      if (s != embedStatus) {
        embedStatus = s;
        notifyListeners();
      }
    } catch (e) { AppLog.w('eq_service', e); } finally {
      _busy = false;
    }
  }

  // ------------------------------------------------------------ just_audio (Android)

  Future<void> applyAndroid() async {
    try {
      await androidEq.setEnabled(enabled);
      if (!enabled) return;
      final params = await androidEq.parameters.timeout(const Duration(seconds: 4));
      for (final band in params.bands) {
        final db = _gainAt(band.centerFrequency).clamp(params.minDecibels, params.maxDecibels);
        await band.setGain(db.toDouble());
      }
    } catch (err) {
      AppLog.w('eq_service', err);
      // Sin fuente cargada todavía: se aplica al cargar la siguiente.
    }
  }

  // ------------------------------------------------------------ asistente

  Song? _lastSong;

  /// Revisa el ecualizador del video cada 3 s mientras suena. Tras un minuto
  /// sin sonar se detiene del todo (antes despertaba la app cada 3 s aunque
  /// no sonara nada) y vuelve a arrancar con la siguiente canción.
  void _startTimer() {
    if (_timer != null) return;
    var idle = 0;
    _timer = Timer.periodic(const Duration(seconds: 3), (t) {
      // Solo mientras suena (en pausa no hace falta reaplicar).
      if (!EmbedBridge.instance.isActive) {
        if (++idle >= 20) {
          t.cancel();
          _timer = null;
        }
        return;
      }
      idle = 0;
      final fresh = DateTime.now().difference(_songAt).inSeconds < 15;
      if (fresh || (_eqTicks++ % 10) == 0) _applyEmbed();
    });
  }

  void _onSong(Song? s) {
    _lastSong = s;
    _songAt = DateTime.now();
    _startTimer();
    // El reproductor de radio/audio directo crea su sesión al cargar: reaplicar.
    unawaited(Future<void>.delayed(const Duration(seconds: 2), applyAndroid));
    if (s == null || s.isRadio) return;
    final key = '${MusicModeService.general ? 'g|' : ''}${s.artist}|${s.title}';
    if (key == suggestionFor) return;
    if (auto) {
      unawaited(_suggestAndApply(s));
    } else {
      suggestion = null;
      suggestionFor = '';
      notifyListeners();
    }
  }

  Future<void> _suggestAndApply(Song s) async {
    final gen = MusicModeService.generation;
    final r = await suggest(s);
    if (gen != MusicModeService.generation) return;
    if (r != null && visible.contains(r.preset) && auto && presets.containsKey(r.preset)) applyPreset(r.preset);
  }

  Future<EqSuggestion?> suggestCurrent() async {
    final s = _lastSong;
    if (s == null || s.isRadio) return null;
    return suggest(s);
  }

  Song? get currentSong => _lastSong;

  Future<EqSuggestion?> suggest(Song s) async {
    final key = '${MusicModeService.general ? 'g|' : ''}${s.artist}|${s.title}';
    final cached = _cache[key];
    if (cached != null && visible.contains(cached.preset)) {
      suggestion = cached;
      suggestionFor = key;
      notifyListeners();
      return cached;
    }
    // Reglas primero: si el artista o el título ya lo dicen, no se gasta IA.
    EqSuggestion? out = _rules(s, known: true);
    if (out != null) {
      _cache[key] = out;
      unawaited(_saveCache());
      suggestion = out;
      suggestionFor = key;
      notifyListeners();
      return out;
    }
    // Sin pista clara: la regla por género decide al instante (antes se
    // preguntaba a la IA; tardaba y gastaba cuota).
    out = _rules(s)!;
    _cache[key] = out;
    unawaited(_saveCache());
    suggestion = out;
    suggestionFor = key;
    suggesting = false;
    notifyListeners();
    return out;
  }

  static const Map<String, List<String>> _artists = {
    'Metal': ['metallica', 'slayer', 'megadeth', 'system of a down', 'slipknot', 'korn', 'mudvayne',
      'pantera', 'iron maiden', 'judas priest', 'sepultura', 'lamb of god', 'disturbed', 'tool',
      'black sabbath', 'motörhead', 'motorhead', 'avenged sevenfold', 'gojira', 'rammstein',
      'trivium', 'machine head', 'deftones', 'mastodon', 'anthrax', 'testament', 'dream theater',
      'linkin park', 'papa roach', 'godsmack', 'five finger death punch', 'kreator'],
    'Grunge': ['nirvana', 'pearl jam', 'soundgarden', 'alice in chains', 'stone temple pilots',
      'silverchair', 'audioslave', 'temple of the dog', 'mudhoney', 'screaming trees', 'bush', 'hole'],
    'Punk': ['ramones', 'green day', 'blink-182', 'blink 182', 'the offspring', 'offspring',
      'sex pistols', 'the clash', 'rancid', 'bad religion', 'nofx', 'sum 41', 'misfits',
      'dead kennedys', 'pennywise', 'social distortion', 'rise against', 'the casualties'],
    'Clásico': ['led zeppelin', 'the beatles', 'beatles', 'rolling stones', 'queen', 'ac/dc', 'acdc',
      'deep purple', 'pink floyd', 'the doors', 'creedence', 'kiss', 'the who', 'aerosmith',
      'guns n\' roses', 'guns n roses', 'scorpions', 'bon jovi', 'van halen', 'eagles', 'boston',
      'rush', 'def leppard', 'whitesnake', 'soda stereo', 'héroes del silencio', 'heroes del silencio'],
  };

  static const Map<String, List<String>> _generalArtists = {
    'Urbano': ['bad bunny', 'karol g', 'j balvin', 'daddy yankee', 'feid', 'maluma', 'ozuna',
      'rauw alejandro', 'anuel', 'myke towers', 'nicky jam', 'don omar', 'wisin', 'farruko',
      'blessd', 'ryan castro', 'sech', 'arcángel', 'jhayco', 'quevedo', 'young miko', 'eminem',
      'drake', 'kendrick lamar', 'travis scott', '50 cent', 'dr. dre'],
    'Salsa': ['grupo niche', 'marc anthony', 'joe arroyo', 'héctor lavoe', 'hector lavoe',
      'celia cruz', 'willie colón', 'willie colon', 'rubén blades', 'ruben blades', 'guayacán',
      'guayacan', 'oscar d\'león', 'fruko', 'gilberto santa rosa', 'victor manuelle',
      'gran combo', 'frankie ruiz', 'eddie santiago', 'jerry rivera', 'la india', 'tito nieves'],
    'Acústico': ['norah jones', 'jorge drexler', 'natalia lafourcade', 'ed sheeran',
      'jack johnson', 'john mayer', 'bon iver', 'ludovico einaudi', 'chopin', 'debussy'],
    'Voces': ['adele', 'luis miguel', 'whitney houston', 'ella fitzgerald', 'laura pausini',
      'marco antonio solís', 'ricardo arjona', 'alejandro sanz', 'rocío dúrcal', 'juan gabriel',
      'diomedes díaz', 'silvestre dangond', 'jorge celedón', 'binomio de oro'],
    'Graves': ['calvin harris', 'david guetta', 'avicii', 'daft punk', 'martin garrix', 'tiësto',
      'skrillex', 'marshmello', 'swedish house mafia', 'major lazer', 'diplo'],
  };

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
