import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/features/onboarding/onboarding_screen.dart';
import 'package:rockplay/features/onboarding/onboarding_viewmodel.dart';
import 'package:rockplay/theme/app_theme.dart';

class _FakeOnb implements OnboardingRepository {
  @override
  final bool general;
  bool seen = false;
  _FakeOnb(this.general);
  @override
  String get appName => general ? 'Pulso' : 'RockPlay IA';
  @override
  Future<void> markSeen() async => seen = true;
}

void main() {
  test('la guía cambia con el modo', () {
    final rock = OnboardingLogic.pages(_FakeOnb(false));
    final pulso = OnboardingLogic.pages(_FakeOnb(true));
    expect(rock.length, 3);
    expect(rock.first.title, 'Te damos la bienvenida a RockPlay IA');
    expect(pulso.first.title, 'Te damos la bienvenida a Pulso');
    expect(rock.last.text, contains('rock para estudiar de noche'));
    expect(pulso.last.text, contains('salsa para una tarde con amigos'));
  });

  testWidgets('al terminar la marca como vista', (t) async {
    final fake = _FakeOnb(false);
    await t.pumpWidget(ProviderScope(
      overrides: [onboardingRepositoryProvider.overrideWithValue(fake)],
      child: MaterialApp(
        theme: AppTheme.dark(),
        home: Builder(
          builder: (c) => TextButton(
            onPressed: () => Navigator.of(c).push(
                MaterialPageRoute<void>(builder: (_) => const OnboardingScreen())),
            child: const Text('abrir'),
          ),
        ),
      ),
    ));
    await t.tap(find.text('abrir'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    expect(find.byType(OnboardingScreen), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      final b = find.byType(FilledButton);
      await t.ensureVisible(b.first);
      await t.tap(b.first);
      await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    }
    expect(fake.seen, isTrue);
    expect(find.byType(OnboardingScreen), findsNothing);
    expect(find.text('abrir'), findsOneWidget);
  });
}
