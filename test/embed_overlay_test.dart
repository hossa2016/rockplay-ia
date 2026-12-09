import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rockplay/widgets/embed_overlay.dart';

/// Igual que YoutubePlayer 6: dibuja su contenido con un OverlayPortal.
class _PortalProbe extends StatefulWidget {
  const _PortalProbe();
  @override
  State<_PortalProbe> createState() => _PortalProbeState();
}

class _PortalProbeState extends State<_PortalProbe> {
  final c = OverlayPortalController()..show();
  @override
  Widget build(BuildContext context) => OverlayPortal(
        controller: c,
        overlayChildBuilder: (_) => const Text('portal'),
        child: const SizedBox(),
      );
}

void main() {
  testWidgets('EmbedOverlay da un Overlay a lo que va dentro', (t) async {
    await t.pumpWidget(MaterialApp(
      builder: (_, child) => EmbedOverlay(child: child!),
      home: const Scaffold(body: Text('inicio')),
    ));
    expect(t.takeException(), isNull);
    expect(find.text('inicio'), findsOneWidget);

    // Lo que monta EmbedOverlay (por encima del Navigator) ya tiene Overlay.
    final ctx = t.element(find.byType(Navigator));
    expect(Overlay.maybeOf(ctx, rootOverlay: true), isNotNull);

    await t.pumpWidget(MaterialApp(
      builder: (_, child) =>
          EmbedOverlay(child: Stack(children: [child!, const _PortalProbe()])),
      home: const Scaffold(body: Text('inicio')),
    ));
    await t.pump();
    expect(t.takeException(), isNull);
    expect(find.text('portal'), findsOneWidget);
  });
}
