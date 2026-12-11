import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/theme/app_theme.dart';

void main() {
  testWidgets('el tema trae la paleta del estilo y context.palette la lee',
      (tester) async {
    late AppPalette p;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Builder(builder: (context) {
        p = context.palette;
        return const SizedBox();
      }),
    ));
    expect(p.primary, AppColors.primary);
    expect(p.textDim, AppColors.textDim);
  });

  test('lerp mezcla dos paletas', () {
    final a = AppPalette.current();
    final b = a.copyWith(primary: const Color(0xFF000000));
    expect(a.lerp(b, 1).primary, const Color(0xFF000000));
    expect(a.lerp(b, 0).primary, a.primary);
  });
}
