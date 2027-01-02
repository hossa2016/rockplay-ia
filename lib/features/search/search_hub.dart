import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/app_navigator.dart';
import '../radio/radio_screen.dart';
import '../../theme/app_theme.dart';
import 'search_screen.dart';
import '../../widgets/section_header.dart';
import '../../widgets/pressable.dart';
import '../../widgets/liquid_glass.dart';

/// Pestaña Buscar: canciones, mix de artista o radio en vivo.
class SearchHub extends StatefulWidget {
  const SearchHub({super.key});

  @override
  State<SearchHub> createState() => _SearchHubState();
}

class _SearchHubState extends State<SearchHub> {
  int _mode = 0;

  @override
  void initState() {
    super.initState();
    AppNavigator.searchMode.addListener(_wantMode);
    // La pestaña se construye al abrirla: atiende lo que se pidió antes.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _wantMode();
    });
  }

  void _wantMode() {
    final m = AppNavigator.searchMode.value;
    if (m < 0) return;
    AppNavigator.searchMode.value = -1;
    // Antes: 0 canciones, 1 por artista, 2 radio. «Por artista» ya no es
    // pestaña: se abre desde «Mix ▸» o desde la página del artista.
    if (mounted) setState(() => _mode = m == 2 ? 1 : 0);
  }

  @override
  void dispose() {
    AppNavigator.searchMode.removeListener(_wantMode);
    super.dispose();
  }

  Widget _seg(String label, int i) {
    final on = _mode == i;
    return Expanded(
      child: Semantics(
        button: true,
        selected: on,
        child: Pressable(scale: 0.96, child: GestureDetector(
          onTap: () {
            if (_mode != i) HapticFeedback.selectionClick();
            setState(() => _mode = i);
          },
          child: AnimatedContainer(
            duration: AppMotion.of(context, AppMotion.fast),
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on ? context.palette.redBtn : Colors.transparent,
              borderRadius: BorderRadius.circular(context.look.r(AppRadius.md)),
            ),
            // Misma letra en las 3 pestañas; si no cabe, 2 renglones.
            child: Text(label,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: AppType.bodySm,
                      // No solo color: el elegido también va en negrita.
                      fontWeight: on ? FontWeight.w800 : FontWeight.w500,
                      color: on ? Colors.white : context.palette.textDim)),
          ),
        )),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // Mismo encabezado grande que Mi música (antes Buscar no tenía
            // título y la jerarquía «saltaba» al cambiar de pestaña).
            const PageHeader(title: 'Buscar'),
            Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 0),
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: glassFill(context, context.palette.surface),
                borderRadius: BorderRadius.circular(context.look.r(AppRadius.lg)),
                border: Border.all(color: glassEdge(context, context.palette.outline)),
              ),
              child: Dense(child: IntrinsicHeight(child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                _seg('Canciones', 0),
                _seg('Radio', 1),
              ]))),
            ),
            Expanded(
              child: IndexedStack(
                index: _mode,
                children: const [
                  SearchScreen(),
                  RadioScreen(embedded: true),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
