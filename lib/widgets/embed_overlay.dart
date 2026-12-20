import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../models/song.dart';
import '../services/data_saver.dart';
import '../services/embed_bridge.dart';
import '../services/playback_ui.dart';
import '../theme/app_theme.dart';

/// Aloja el WebView del reproductor de YouTube sobre toda la app. Cuando la
/// pantalla del reproductor está abierta, se coloca en su hueco; si no, se
/// deja fuera de pantalla (pero montado) para que la música siga.
class EmbedOverlay extends StatefulWidget {
  const EmbedOverlay({super.key, required this.child});
  final Widget child;

  @override
  State<EmbedOverlay> createState() => _EmbedOverlayState();
}

class _EmbedOverlayState extends State<EmbedOverlay> {
  final EmbedBridge eb = EmbedBridge.instance;
  YoutubePlayerController? _c;

  /// Todo el contenido va dentro de un [Overlay] propio. YoutubePlayer
  /// (youtube_player_iframe 6) dibuja el WebView con un OverlayPortal, que
  /// necesita un Overlay arriba; este widget está por encima del Navigator
  /// (en MaterialApp.builder), donde no había ninguno. Sin él, el
  /// reproductor fallaba con «No Overlay widget found» y el video de
  /// YouTube nunca cargaba.
  late final OverlayEntry _entry =
      OverlayEntry(builder: _content, maintainState: true);

  void _recheckSize() => DataSaver.instance.checkVideoSize();

  void _resize() => _entry.markNeedsBuild();

  @override
  void dispose() {
    PlaybackUi.instance.song.removeListener(_recheckSize);
    DataSaver.instance.smallVideo.removeListener(_resize);
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    // Ahorro con datos móviles: se revisa la red en cada canción.
    PlaybackUi.instance.song.addListener(_recheckSize);
    DataSaver.instance.smallVideo.addListener(_resize);
    DataSaver.instance.load().then((_) => _recheckSize());
    _c = eb.controller;
    eb.created.listen((c) {
      if (!mounted) return;
      _c = c;
      _entry.markNeedsBuild();
    });
  }

  @override
  void didUpdateWidget(EmbedOverlay old) {
    super.didUpdateWidget(old);
    // El contenido vive en la entrada del Overlay: hay que avisarle que
    // cambió (por ejemplo, el Navigator de otro modo de música).
    _entry.markNeedsBuild();
  }

  @override
  Widget build(BuildContext context) => Overlay(initialEntries: [_entry]);

  /// El WebView del video. En Android va como vista nativa (Hybrid
  /// Composition) y no como textura pintada por Flutter: al salir a otra
  /// app Flutter deja de pintar y, con textura, el video se quedaba
  /// «cargando» sin sonar. La clave mantiene el mismo WebView al pasar de
  /// oculto a visible o a pantalla completa.
  Widget _videoView(YoutubePlayerController c) {
    final p = c.webViewController.platform;
    if (p is AndroidWebViewController) {
      return WebViewWidget.fromPlatformCreationParams(
        key: _viewKey,
        params: AndroidWebViewWidgetCreationParams(
          controller: p,
          displayWithHybridComposition: true,
        ),
      );
    }
    return WebViewWidget(key: _viewKey, controller: c.webViewController);
  }

  final GlobalKey _viewKey = GlobalKey();

  Widget _content(BuildContext context) {
    return Stack(
      textDirection: TextDirection.ltr,
      children: [
        Positioned.fill(child: widget.child),
        if (_c != null)
          ValueListenableBuilder<bool>(
            valueListenable: eb.fullscreen,
            builder: (context, full, _) => ValueListenableBuilder<Rect?>(
              valueListenable: eb.slot,
              builder: (context, r, _) {
                final size = MediaQuery.of(context).size;
                final rect = full
                    ? Rect.fromLTWH(0, 0, size.width, size.height)
                    // Reproductor escondido: 640×360. YouTube elige la
                    // calidad según el tamaño; con 320×180 bajaba a la
                    // mínima a los pocos segundos y el audio perdía volumen
                    // y nitidez.
                    : (r ??
                        (DataSaver.instance.smallVideo.value
                            // Ahorro con datos móviles (opción en Datos).
                            ? const Rect.fromLTWH(-700, 0, 256, 144)
                            : const Rect.fromLTWH(-700, 0, 640, 360)));
                return Positioned(
                  left: rect.left,
                  top: rect.top,
                  width: rect.width,
                  height: rect.height,
                  child: ColoredBox(
                    color: Colors.black,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: _videoView(_c!),
                        ),
                        // Video bloqueado: se tapa la página de error de
                        // YouTube mientras se busca otra versión.
                        ValueListenableBuilder<bool>(
                          valueListenable: eb.blocked,
                          builder: (context, b, _) => b
                              ? const Positioned.fill(child: _BlockedCover())
                              : const SizedBox.shrink(),
                        ),
                        if (full)
                          Positioned(
                            top: 12,
                            right: 12,
                            child: Material(
                              color: Colors.black54,
                              shape: const CircleBorder(),
                              // Sin «tooltip»: este botón está por encima
                              // del Navigator, donde no hay Overlay, y el
                              // tooltip fallaba con «No Overlay widget
                              // found» en cada cuadro de la pantalla
                              // completa. La etiqueta va para el lector de
                              // pantalla.
                              child: IconButton(
                                icon: const Icon(Icons.close_rounded,
                                    color: Colors.white,
                                    semanticLabel: 'Salir de pantalla completa'),
                                onPressed: () {
                                  eb.fullscreen.value = false;
                                  SystemChrome.setPreferredOrientations(
                                      DeviceOrientation.values);
                                  SystemChrome.setEnabledSystemUIMode(
                                      SystemUiMode.edgeToEdge);
                                },
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

/// Lo que se ve en lugar de la página de error de YouTube: la portada
/// atenuada y un aviso en español.
class _BlockedCover extends StatelessWidget {
  const _BlockedCover();

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black,
      child: ValueListenableBuilder<Song?>(
        valueListenable: PlaybackUi.instance.song,
        builder: (context, song, _) {
          final img = song?.image ?? '';
          return Stack(fit: StackFit.expand, children: [
            if (img.startsWith('http'))
              Opacity(
                opacity: 0.3,
                child: Image.network(img,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const SizedBox.shrink()),
              ),
            const Center(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white70),
                  ),
                  SizedBox(height: 10),
                  Text('YouTube bloqueó esta versión',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: AppType.bodySm,
                          fontWeight: FontWeight.w600)),
                  SizedBox(height: 4),
                  Text('Buscando otra o pasando a la siguiente…',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white70, fontSize: AppType.caption)),
                ]),
              ),
            ),
          ]);
        },
      ),
    );
  }
}
