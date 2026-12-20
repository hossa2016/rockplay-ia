import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/data/repositories/phone_repository.dart';
import 'package:rockplay/features/help/phone_guide_screen.dart';
import 'package:rockplay/theme/app_theme.dart';

class _FakePhone implements PhoneRepository {
  final calls = <String>[];
  @override
  Future<void> openAutostart() async => calls.add('autostart');
  @override
  Future<void> openBattery() async => calls.add('battery');
}

void main() {
  testWidgets('los botones abren los ajustes del teléfono', (tester) async {
    final fake = _FakePhone();
    await tester.pumpWidget(ProviderScope(
      overrides: [phoneRepositoryProvider.overrideWithValue(fake)],
      child: MaterialApp(theme: AppTheme.dark(), home: const PhoneGuideScreen()),
    ));
    for (final t in ['Abrir Inicio automático', 'Abrir ajustes de la app']) {
      await tester.ensureVisible(find.text(t));
      await tester.tap(find.text(t));
    }
    expect(fake.calls, ['autostart', 'battery']);
  });
}
