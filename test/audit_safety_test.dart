import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/services/backup_service.dart';
import 'package:rockplay/services/concert_service.dart';

void main() {
  group('BackupService.restorable', () {
    test('restaura los datos normales del usuario', () {
      for (final k in [
        'fav_genres',
        'music_mode',
        'radio_stations_v2',
        'quiz_best'
      ]) {
        expect(BackupService.restorable(k), isTrue, reason: k);
      }
    });

    test('no restaura claves, secretos ni estado interno', () {
      for (final k in [
        'groq_key',
        'api_keys',
        'lfm_session',
        'apify_token',
        'backup_password',
        'share_pin',
        'ai_keys_from_friend_v1',
        'was_playing',
        'backup_snooze',
        'flutter.algo',
        'Mayusculas',
        'con espacio',
        '',
      ]) {
        expect(BackupService.restorable(k), isFalse, reason: k);
      }
    });

    test('una palabra que solo contiene «key» no se confunde', () {
      expect(BackupService.restorable('monkey_mode'), isTrue);
      expect(BackupService.restorable('spinner_style'), isTrue);
    });

    test('las claves viejas en claro solo se detectan si vienen', () {
      expect(
          BackupService.hasLegacyKeys({
            'keys': {'groq': 'x'}
          }),
          isTrue);
      expect(BackupService.hasLegacyKeys({'data': {}}), isFalse);
    });
  });

  group('Concert.safeTicket', () {
    test('acepta https de una boletera conocida', () {
      expect(Concert.safeTicket(' https://www.tuboleta.com/evento/1 '),
          'https://www.tuboleta.com/evento/1');
    });

    test('rechaza http, otros dominios y esquemas raros', () {
      for (final u in [
        'http://www.tuboleta.com/evento/1',
        'https://tuboleta.com.estafa.co/pago',
        'https://boletas-baratas.co/x',
        'intent://tuboleta.com#Intent;end',
        'javascript:alert(1)',
        '',
      ]) {
        expect(Concert.safeTicket(u), '', reason: u);
      }
    });
  });
}
