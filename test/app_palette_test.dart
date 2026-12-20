import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/theme/app_theme.dart';
import 'package:rockplay/services/app_style.dart';
import 'package:rockplay/theme/app_tones.dart';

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

  testWidgets('la paleta se encuentra en el tema (no solo por el respaldo)',
      (tester) async {
    AppPalette? p;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Builder(builder: (context) {
        p = Theme.of(context).extension<AppPalette>();
        return const SizedBox();
      }),
    ));
    // Antes AppPalette.type pisaba la llave de ThemeExtension y esto daba
    // null.
    expect(p, isNotNull);
  });

  test('lerp cambia de estilo a mitad de la animación', () {
    const a = AppPalette(tone: toneRock);
    const b = AppPalette(tone: tonePulso, general: true);
    expect(a.lerp(b, 0.2), same(a));
    expect(a.lerp(b, 0.8), same(b));
  });

  test('cada estilo da su forma', () {
    const min = AppPalette(tone: toneMin, minimal: true);
    expect(min.look.r(16), 8);
    expect(min.look.shadow, isEmpty);
    expect(min.look.uppercaseTitles, isFalse);
    const rock = AppPalette(tone: toneRock);
    expect(rock.look.classic, isTrue);
    expect(rock.look.title('hola'), 'HOLA');
    expect(rock.fonts.head, toneRock.head);
    const pulso = AppPalette(tone: tonePulso, general: true);
    expect(pulso.look.title('hola'), 'hola');
  });

  test('las clases estáticas leen la misma paleta que el tema', () {
    expect(AppColors.primary, currentPalette().primary);
    expect(AppLook.classic, currentPalette().look.classic);
    expect(identical(currentPalette(), currentPalette()), isTrue);
  });

  testWidgets('un widget const se repinta solo al cambiar de estilo',
      (tester) async {
    final seen = <bool>[];
    await tester.pumpWidget(AnimatedBuilder(
      animation: AppStyleService.style,
      builder: (_, __) => MaterialApp(
        theme: AppTheme.dark(),
        home: _Probe(seen),
      ),
    ));
    expect(seen.last, isFalse);
    AppStyleService.style.value = AppStyle.minimal;
    await tester.pumpAndSettle();
    expect(seen.last, isTrue);
    AppStyleService.style.value = AppStyle.clasico;
    await tester.pumpAndSettle();
    expect(seen.last, isFalse);
  });
}

class _Probe extends StatelessWidget {
  const _Probe(this.seen);
  final List<bool> seen;
  @override
  Widget build(BuildContext context) {
    seen.add(context.look.minimal);
    return const SizedBox();
  }
}

