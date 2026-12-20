import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/features/key_share/key_share_viewmodel.dart';

void main() {
  const names = {'ai_groq_key': 'Groq', 'ai_audd_key': 'AudD'};
  const paid = {'ai_audd_key', 'ai_tavily_key'};

  test('marca por defecto todas menos las de pago', () {
    expect(KeyShareLogic.defaultSelection(['ai_groq_key', 'ai_audd_key'], paid), {'ai_groq_key'});
    // Si solo hay de pago, se marcan igual.
    expect(KeyShareLogic.defaultSelection(['ai_audd_key'], paid), {'ai_audd_key'});
  });

  test('avisa solo si una clave propia cambiaría', () {
    expect(
        KeyShareLogic.clash({'ai_groq_key': 'mia', 'ai_audd_key': ''},
            {'ai_groq_key': 'del amigo', 'ai_audd_key': 'x'}, names),
        ['Groq']);
    expect(KeyShareLogic.clash({'ai_groq_key': 'igual'}, {'ai_groq_key': 'igual'}, names), isEmpty);
  });

  test('nombres legibles', () {
    expect(KeyShareLogic.label('ai_audd_key', names, paid), 'AudD (de pago)');
    expect(KeyShareLogic.label('ai_groq_key', names, paid), 'Groq');
    expect(KeyShareLogic.list(['ai_groq_key', 'otra'], names), 'Groq, otra');
  });
}
