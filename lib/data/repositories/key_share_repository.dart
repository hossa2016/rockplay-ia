import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/ai_settings.dart';
import '../../services/app_log.dart';
import '../../services/concert_service.dart';
import '../../services/key_share.dart';
import '../../services/share_service.dart';

/// Compartir y recibir las claves del asistente con un QR cifrado.
abstract interface class KeyShareRepository {
  /// Clave corta nueva para cifrar (se dice en persona).
  String newPin();
  String showPin(String pin);

  /// Nombre legible de cada clave («Groq», «Gemini»…).
  Map<String, String> get names;

  /// Claves de pago (AudD, Apify, Tavily): no se comparten por defecto.
  Set<String> get paid;

  /// Mis claves guardadas.
  Future<Map<String, String>> myKeys();
  Future<String> pack(Map<String, String> keys, String pin);

  /// El código «rpk…» dentro de un texto, si hay.
  String? find(String text);

  /// Las claves del código; null si la clave no coincide o venció.
  Future<Map<String, String>?> unpack(String code, String pin);

  /// Guarda las claves de un amigo (y lo anota para cuidar su cupo).
  Future<void> saveFromFriend(Map<String, String> keys);

  /// Manda el código por otra app (sin la clave).
  Future<void> sendText(String code);

  /// Sin capturas ni miniatura en Recientes mientras se ve la clave.
  Future<void> secure(bool on);
  /// PIN, patrón o huella del teléfono (true sin bloqueo configurado).
  Future<bool> confirmDevice();
  void warn(Object e);
}

class AppKeyShareRepository implements KeyShareRepository {
  const AppKeyShareRepository();
  static const MethodChannel _win = MethodChannel('rockplay/capture');

  @override
  String newPin() => KeyShare.newPin();

  @override
  String showPin(String pin) => KeyShare.showPin(pin);

  @override
  Map<String, String> get names => KeyShare.names;

  @override
  Set<String> get paid => KeyShare.paid;

  @override
  Future<Map<String, String>> myKeys() async {
    await AiSettings.instance.load();
    return KeyShare.currentKeys();
  }

  @override
  Future<String> pack(Map<String, String> keys, String pin) => KeyShare.pack(keys, pin);

  @override
  String? find(String text) => KeyShare.find(text);

  @override
  Future<Map<String, String>?> unpack(String code, String pin) => KeyShare.unpack(code, pin);

  @override
  Future<void> saveFromFriend(Map<String, String> keys) async {
    await AiSettings.instance.load();
    await AiSettings.instance.restoreKeys(keys);
    if (keys.containsKey('ai_gemini_key') || keys.containsKey('ai_groq_key')) {
      await AiSettings.instance.markFromFriend(true);
    }
    // Claves de búsqueda (Tavily/Apify) compartidas: la agenda de
    // conciertos se actualiza con menos frecuencia para no gastar la cuota
    // de quien las compartió.
    if (keys.containsKey('ai_tavily_key') || keys.containsKey('ai_apify_key')) {
      await ConcertService.markSharedSearchKeys();
    }
  }

  @override
  Future<void> sendText(String code) => ShareService.text(
      'Claves de RockPlay IA. En la app: Ajustes › Claves del asistente › '
      'Recibir claves › Pegar código. La clave te la digo en persona o '
      'por otro medio (no por este chat).\n\n$code');

  @override
  Future<bool> confirmDevice() async {
    try {
      return await _win.invokeMethod<bool>('confirmDevice') ?? true;
    } catch (e) {
      AppLog.w('key_share', e);
      return true;
    }
  }

  @override
  Future<void> secure(bool on) async {
    try {
      await _win.invokeMethod<bool>('secure', {'on': on});
    } catch (e) {
      AppLog.w('key_share', e);
    }
  }

  @override
  void warn(Object e) => AppLog.w('key_share_screen', e);
}

final keyShareRepositoryProvider =
    Provider<KeyShareRepository>((ref) => const AppKeyShareRepository());
