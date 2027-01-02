import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/models/song.dart';
import 'package:rockplay/services/ai_client.dart';
import 'package:rockplay/services/assistant_service.dart';

void main() {
  group('Gemini: leer la respuesta', () {
    test('junta las partes y omite el pensamiento', () {
      final t = AiClient.geminiText({
        'candidates': [
          {
            'finishReason': 'STOP',
            'content': {
              'parts': [
                {'text': 'pensando…', 'thought': true},
                {'text': '{"a":'},
                {'text': '1}'},
              ]
            }
          }
        ]
      });
      expect(t, '{"a":1}');
    });

    test('un bloqueo se dice como bloqueo, no como «sin conexión»', () {
      expect(
          () => AiClient.geminiText({
                'candidates': [
                  {'finishReason': 'SAFETY', 'content': {'parts': []}}
                ]
              }),
          throwsA(isA<AiFailure>().having(
              (e) => e.reason, 'reason', 'bloqueada por el filtro')));
      expect(
          () => AiClient.geminiText({
                'promptFeedback': {'blockReason': 'OTHER'}
              }),
          throwsA(isA<AiFailure>()));
    });

    test('una respuesta cortada se reconoce', () {
      expect(
          () => AiClient.geminiText({
                'candidates': [
                  {
                    'finishReason': 'MAX_TOKENS',
                    'content': {
                      'parts': [
                        {'text': '{"songs":[{"a":'}
                      ]
                    }
                  }
                ]
              }),
          throwsA(isA<AiFailure>()
              .having((e) => e.reason, 'reason', 'respuesta cortada')));
    });
  });

  test('quita canciones repetidas tras corregir nombres', () {
    final l = AssistantService.dedupe([
      Song(title: 'Plush', artist: 'Stone Temple Pilots'),
      Song(title: 'plush', artist: 'stone temple pilots'),
      Song(title: 'Creep', artist: 'Stone Temple Pilots'),
    ]);
    expect(l.length, 2);
    expect(l.first.title, 'Plush');
  });

  test('los topes con clave de amigo son más bajos', () {
    for (final f in AiFeature.values) {
      expect(AiBudget.friendLimits[f]! <= (AiBudget.limits[f] ?? 40), isTrue);
    }
    expect(AiBudget.friendLimits[AiFeature.asistente], lessThan(20));
  });
}
