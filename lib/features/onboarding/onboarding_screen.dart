import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/app_theme.dart';
import '../../widgets/rock_decor.dart';
import 'onboarding_viewmodel.dart';

/// Guía de bienvenida: pantallas deslizables con lo que hace la app.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final PageController _pc = PageController();
  int _i = 0;

  late final List<OnboardingPage> _pages =
      OnboardingLogic.pages(ref.read(onboardingRepositoryProvider));

  Future<void> _finish() async {
    await ref.read(onboardingRepositoryProvider).markSeen();
    if (mounted) Navigator.of(context).pop();
  }

  void _next() {
    if (_i >= _pages.length - 1) {
      _finish();
    } else {
      _pc.nextPage(
          duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
    }
  }

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final last = _i == _pages.length - 1;
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          // En la última página no hay nada que saltar: el botón no se
          // muestra (antes quedaba vacío pero enfocable con TalkBack).
          Align(
            alignment: Alignment.centerRight,
            child: last
                ? const SizedBox(height: 48)
                : TextButton(
                    style: TextButton.styleFrom(minimumSize: const Size(64, 48)),
                    onPressed: _finish,
                    child: const Text('Saltar'),
                  ),
          ),
          Expanded(
            child: PageView.builder(
              controller: _pc,
              itemCount: _pages.length,
              onPageChanged: (v) => setState(() => _i = v),
              itemBuilder: (context, k) {
                final p = _pages[k];
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (k == 0)
                        const PickLogo(size: 140)
                      else
                      Container(
                        width: 140,
                        height: 140,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [context.palette.red, context.palette.redDeep],
                          ),
                        ),
                        child: Icon(p.icon, size: 68, color: Colors.white),
                      ),
                      const SizedBox(height: 32),
                      Text(p.title,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: AppType.headline, fontFamily: context.type.head, fontVariations: [FontVariation('wght', 700)], fontWeight: FontWeight.w700)),
                      const SizedBox(height: 14),
                      Text(p.text,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: AppType.body,
                              height: 1.45,
                              color: context.palette.textDim)),
                    ],
                  ),
                );
              },
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var k = 0; k < _pages.length; k++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: k == _i ? 22 : 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: k == _i ? context.palette.red : context.palette.outline,
                    borderRadius: BorderRadius.circular(AppRadius.xs),
                  ),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
                onPressed: _next,
                child: Text(last ? 'Empezar' : 'Siguiente'),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
