// El aviso del asistente distingue el límite por minuto del diario.
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/services/ai_client.dart';

void main() {
  test('Gemini: quotaId por día o por minuto', () {
    expect(
        AiFailure.reason429(
            '{"error":{"details":[{"violations":[{"quotaId":"GenerateRequestsPerDayPerProjectPerModel-FreeTier"}]}]}}',
            const {}),
        AiFailure.perDay);
    expect(
        AiFailure.reason429(
            '{"error":{"details":[{"violations":[{"quotaId":"GenerateRequestsPerMinutePerProjectPerModel-FreeTier"}]}]}}',
            const {}),
        AiFailure.perMinute);
  });

  test('Groq: RPD es diario y TPM por minuto', () {
    expect(
        AiFailure.reason429(
            'Rate limit reached for model on requests per day (RPD): Limit 1000',
            const {}),
        AiFailure.perDay);
    expect(
        AiFailure.reason429(
            'Rate limit reached on tokens per minute (TPM): Limit 6000',
            const {}),
        AiFailure.perMinute);
  });

  test('sin pista: retry-after corto es por minuto; si no, no se sabe', () {
    expect(AiFailure.reason429('', const {'retry-after': '12'}),
        AiFailure.perMinute);
    expect(AiFailure.reason429('', const {}), AiFailure.unknownLimit);
  });

  test('en varias notas, el límite por minuto gana', () {
    expect(
        AiFailure.limitIn(
            'Gemini: ${AiFailure.perDay} · Groq: ${AiFailure.perMinute}'),
        AiLimit.minute);
    expect(AiFailure.limitIn('Gemini: ${AiFailure.perDay}'), AiLimit.day);
    expect(AiFailure.limitIn('Groq: sin conexión'), AiLimit.none);
    expect(AiFailure.limitIn(null), AiLimit.none);
  });

  test('qué fallos vale la pena reintentar', () {
    expect(AiFailure.retryable('Groq: ${AiFailure.perMinute}'), isTrue);
    expect(AiFailure.retryable('Gemini: sin conexión o tardó demasiado'), isTrue);
    expect(AiFailure.retryable('Groq: respuesta vacía'), isTrue);
    expect(AiFailure.retryable('Gemini: ${AiFailure.perDay}'), isFalse);
    expect(AiFailure.retryable('Groq: sin clave'), isFalse);
    expect(AiFailure.retryable(null), isFalse);
  });
}
