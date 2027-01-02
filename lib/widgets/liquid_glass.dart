import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../models/song.dart';
import '../services/app_style.dart';
import '../services/cover_color.dart';
import '../services/playback_ui.dart';
import '../services/song_artwork.dart';
import '../services/tilt.dart';
import '../theme/app_theme.dart';
import '../theme/swatch.dart';

/// Manchas de color suaves (estilo Cristal). Se pintan con degradados
/// radiales, que cuestan mucho menos que un desenfoque real.
class LiquidBlobsPainter extends CustomPainter {
  /// Fase de la deriva (0..1, se repite).
  final double phase;
  /// Cuánto han crecido las manchas (0 = nada, 1 = completas).
  final double bloom;
  final Color a, b, c;
  final Color bg;
  /// Intensidad de las manchas (1 = la intro; menos detrás del contenido,
  /// para que el texto se lea bien).
  final double strength;
  /// Velo oscuro encima de las manchas (0..1): más contraste para el texto.
  final double veil;

  LiquidBlobsPainter({
    required this.phase,
    required this.a,
    required this.b,
    required this.c,
    required this.bg,
    this.bloom = 1,
    this.strength = 1,
    this.veil = 0,
    super.repaint,
  });

  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawRect(Offset.zero & s, Paint()..color = bg);
    if (bloom <= 0) return;
    final p = phase * 2 * math.pi;
    void blob(Color col, double alpha, double cx, double cy, double r,
        double dx, double dy, double k) {
      // Con la intensidad alta del color de la canción puede pasar de 1.
      final al = (alpha * strength).clamp(0.0, 1.0);
      final center = Offset(
        s.width * cx + math.sin(p * k) * dx,
        s.height * cy + math.cos(p * k * 0.8) * dy,
      );
      final radius = r * s.width * bloom * (1 + 0.08 * math.sin(p * k * 1.3));
      final paint = Paint()
        ..shader = RadialGradient(colors: [
          col.withValues(alpha: al),
          col.withValues(alpha: al * 0.45),
          col.withValues(alpha: 0),
        ], stops: const [0, 0.45, 1])
            .createShader(Rect.fromCircle(center: center, radius: radius));
      canvas.drawCircle(center, radius, paint);
    }

    blob(c, 0.95, 0.15, 0.82, 0.75, 40, 50, 1);
    blob(a, 0.85, 0.12, 0.22, 0.72, 50, 60, 1);
    blob(b, 0.55, 0.85, 0.48, 0.62, 60, 45, 2);
    if (veil > 0) {
      canvas.drawRect(Offset.zero & s,
          Paint()..color = Colors.black.withValues(alpha: veil));
    }
  }

  @override
  bool shouldRepaint(LiquidBlobsPainter o) =>
      o.phase != phase ||
      o.bloom != bloom ||
      o.a != a ||
      o.b != b ||
      o.c != c ||
      o.bg != bg ||
      o.strength != strength ||
      o.veil != veil;
}

/// Fondo vivo del estilo Cristal: el color del modo se mueve despacio
/// detrás de todo.
///
/// Cuida la batería: se repinta a 15 cuadros por segundo (no 60), se detiene
/// con «reducir animaciones», con «Reducir transparencia» o en teléfonos de
/// gama baja, y Flutter lo pausa solo cuando otra pantalla lo tapa o la app
/// pasa a segundo plano. Las manchas van atenuadas y con un velo para que el
/// texto encima tenga buen contraste.
class LiquidBackdrop extends StatefulWidget {
  /// Tamaño de las manchas (el reproductor las usa más grandes).
  final double bloom;
  const LiquidBackdrop({super.key, this.bloom = 1});

  @override
  State<LiquidBackdrop> createState() => _LiquidBackdropState();
}

class _LiquidBackdropState extends State<LiquidBackdrop> {
  static const _period = 24; // segundos por vuelta
  static const _fps = 15;

  // Un temporizador a 15 cuadros por segundo, no un AnimationController:
  // el controlador pedía un cuadro en cada vsync (60–120 Hz) aunque solo se
  // repintara 15 veces.
  Timer? _t;
  ValueListenable<TickerModeData>? _mode;
  // Cuadro actual: solo entonces se repinta.
  final ValueNotifier<int> _frame = ValueNotifier<int>(0);

  bool get _visible =>
      (_mode?.value.enabled ?? true) &&
      (WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed) ==
          AppLifecycleState.resumed;

  AppLifecycleListener? _life;

  // Colores de la carátula que suena (null: los de la app).
  CoverPalette? _pal;
  // Para el cambio suave de una canción a otra.
  CoverPalette? _from;
  String _songKey = '';

  void _onSong() {
    final s = PlaybackUi.instance.song.value;
    final k = s == null ? '' : '${s.artist}|${s.title}|${s.image}';
    if (k == _songKey) return;
    _songKey = k;
    if (s == null) return _setPal(null);
    final peek = CoverColor.palettePeek(SongArtwork.peek(s));
    if (peek != null) _setPal(peek);
    _load(s, k);
  }

  Future<void> _load(Song s, String k) async {
    final url = await SongArtwork.of(s);
    final p = await CoverColor.paletteOf(url);
    // Si mientras tanto cambió la canción, no pisa la nueva.
    if (!mounted || k != _songKey) return;
    // Sin color (portada gris o sin imágenes con datos): se queda el
    // anterior si había uno, para no saltar al rojo entre canciones.
    if (p != null) _setPal(p);
  }

  void _setPal(CoverPalette? p) {
    if (!mounted || p == _pal) return;
    setState(() {
      _from = _shown;
      _fromLevel = _shownLevel;
      _pal = p;
    });
  }

  // Lo que se ve ahora (a mitad de un cambio, el color intermedio).
  CoverPalette? _shown;
  // Intensidad y velo, también con cambio suave.
  (double, double)? _fromLevel, _shownLevel;

  void _start() {
    if (_t != null) return;
    _t = Timer.periodic(const Duration(milliseconds: 1000 ~/ _fps), (_) {
      _frame.value = (_frame.value + 1) % (_period * _fps);
    });
  }

  void _stop() {
    _t?.cancel();
    _t = null;
  }

  @override
  void initState() {
    super.initState();
    AppStyleService.reduceGlass.addListener(_sync);
    AppStyleService.darkGlass.addListener(_sync);
    AppStyleService.batterySaver.addListener(_sync);
    // Con la app en fondo o la pantalla apagada el temporizador se detiene
    // de verdad (antes seguía despertando la app 15 veces por segundo).
    _life = AppLifecycleListener(onStateChange: (_) => _sync());
    PlaybackUi.instance.song.addListener(_onSong);
    _onSong();
  }

  bool get _still =>
      AppMotion.reduced(context) ||
      AppStyleService.reduceGlass.value ||
      AppStyleService.batterySaver.value ||
      AppStyleService.lowEnd;

  void _sync() {
    if (!mounted) return;
    if (_still || !_visible) {
      _stop();
    } else {
      _start();
    }
    setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final m = TickerMode.getValuesNotifier(context);
    if (m != _mode) {
      _mode?.removeListener(_sync);
      _mode = m..addListener(_sync);
    }
    _sync();
  }

  @override
  void dispose() {
    AppStyleService.reduceGlass.removeListener(_sync);
    AppStyleService.batterySaver.removeListener(_sync);
    AppStyleService.darkGlass.removeListener(_sync);
    PlaybackUi.instance.song.removeListener(_onSong);
    _mode?.removeListener(_sync);
    _life?.dispose();
    _stop();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = AppStyleService.reduceGlass.value;
    final brand = CoverPalette(
        context.palette.red, context.palette.amber, context.palette.redDeep);
    final target = _pal ?? brand;
    final from = _from ?? target;
    // Con color de la canción se ve más (prototipo aprobado: 125 % y velo 4 %).
    final song = _pal != null;
    final dark = AppStyleService.darkGlass.value;
    final level = dark
        // Cristal oscuro: el color queda de resplandor sobre casi negro.
        ? (reduce ? 0.45 : 0.75, reduce ? 0.6 : 0.5)
        : song
            ? (reduce ? 0.6 : 1.25, reduce ? 0.3 : 0.04)
            : (reduce ? 0.35 : 0.55, reduce ? 0.35 : 0.22);
    final fromLevel = _fromLevel ?? level;
    return RepaintBoundary(
      child: TweenAnimationBuilder<double>(
        key: ValueKey((target, level)),
        tween: Tween(begin: 0, end: 1),
        duration: _still ? Duration.zero : const Duration(milliseconds: 1200),
        curve: Curves.easeInOut,
        builder: (context, t, _) {
          final pal = CoverPalette.lerp(from, target, t);
          _shown = pal;
          final strength = fromLevel.$1 + (level.$1 - fromLevel.$1) * t;
          final veil = fromLevel.$2 + (level.$2 - fromLevel.$2) * t;
          _shownLevel = (strength, veil);
          return ValueListenableBuilder<int>(
            valueListenable: _frame,
            builder: (context, f, _) => CustomPaint(
              size: Size.infinite,
              painter: LiquidBlobsPainter(
                phase: f / (_period * _fps),
                bloom: widget.bloom,
                a: pal.a,
                b: pal.b,
                c: pal.c,
                bg: context.palette.bg,
                strength: strength,
                veil: veil,
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Tarjeta de cristal del estilo Cristal (TU MIX y los accesos de Inicio):
/// lámina blanca translúcida con borde claro, más luz arriba y sombra.
/// Sin desenfoque: detrás solo están las manchas del fondo, que ya son
/// suaves, así que se ve igual y no cuesta nada al desplazar.
/// Con «Reducir transparencia», una lámina oscura casi opaca.
class GlassCard {
  const GlassCard._();

  /// «Reducir transparencia» activo (para pantallas que no leen Ajustes).
  static bool get reduced => AppStyleService.reduceGlass.value;

  static BoxDecoration of(double radius, {bool hero = false}) {
    final br = BorderRadius.circular(radius);
    if (AppStyleService.reduceGlass.value) {
      return BoxDecoration(
        borderRadius: br,
        color: Swatch.glassDark.withValues(alpha: 0.9),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      );
    }
    if (AppStyleService.darkGlass.value) {
      // Cristal oscuro: vidrio ahumado, borde más marcado para distinguirlo.
      return BoxDecoration(
        borderRadius: br,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Swatch.glassDarkTop.withValues(alpha: hero ? 0.78 : 0.72),
            Swatch.glassDarkBottom.withValues(alpha: 0.78),
          ],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.22), width: 1.5),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.5),
              blurRadius: 26,
              offset: const Offset(0, 10)),
        ],
      );
    }
    // Prototipo aprobado: 10 % de blanco (TU MIX, del 16 % al 4 %).
    return BoxDecoration(
      borderRadius: br,
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: hero
            ? [
                Colors.white.withValues(alpha: 0.16),
                Colors.white.withValues(alpha: 0.04),
              ]
            : [
                Colors.white.withValues(alpha: 0.13),
                Colors.white.withValues(alpha: 0.08),
              ],
      ),
      border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
      boxShadow: [
        BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 24,
            offset: const Offset(0, 8)),
      ],
    );
  }
}

/// true si se dibuja el vidrio del estilo Cristal (no con «Reducir
/// transparencia»).
bool glassOn(BuildContext context) =>
    context.look.glass && !AppStyleService.reduceGlass.value;

/// Relleno de una superficie: en Cristal, vidrio translúcido (ahumado en
/// el Cristal oscuro); en los demás estilos, [solid]. Para unificar las
/// tarjetas de Buscar, Asistente y el resto con las de Inicio.
Color glassFill(BuildContext context, Color solid) {
  if (!glassOn(context)) return solid;
  return AppStyleService.darkGlass.value
      ? Swatch.glassScrim
      : Colors.white.withValues(alpha: 0.10);
}

/// Borde de una superficie: en Cristal, el borde claro del vidrio.
Color glassEdge(BuildContext context, Color solid) {
  if (!glassOn(context)) return solid;
  return Colors.white
      .withValues(alpha: AppStyleService.darkGlass.value ? 0.22 : 0.18);
}

/// [GlassCard] que se actualiza al momento si cambia «Reducir
/// transparencia» (antes quedaba la versión vieja hasta reiniciar).
class GlassCardBox extends StatelessWidget {
  final double radius;
  final bool hero;
  final Widget child;
  const GlassCardBox(
      {super.key, required this.radius, required this.child, this.hero = false});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge(
            [AppStyleService.reduceGlass, AppStyleService.darkGlass]),
        builder: (context, c) => DecoratedBox(
            decoration: GlassCard.of(radius, hero: hero),
            child: Stack(children: [
              Positioned.fill(child: GlassGrain(radius: radius)),
              c!,
              Positioned.fill(child: GlassFinish(radius: radius)),
            ])),
        child: child,
      );
}

/// Acabado del vidrio (estilo Cristal) encima de tarjetas y paneles: un
/// borde que dobla la luz como una lente (refracción aproximada: arista de arriba brillante, laterales
/// con luz suave y sombra adentro abajo). Con «Reducir transparencia» no
/// se dibuja.
class GlassFinish extends StatelessWidget {
  final double radius;
  const GlassFinish({super.key, required this.radius});

  static const grain = AssetImage('assets/glass/grain.png');

  @override
  Widget build(BuildContext context) {
    if (AppStyleService.reduceGlass.value) return const SizedBox.shrink();
    final br = BorderRadius.circular(radius);
    return IgnorePointer(
      child: RepaintBoundary(
        child: ClipRRect(
          borderRadius: br,
          child: CustomPaint(painter: _RimPainter(radius)),
        ),
      ),
    );
  }
}

/// Grano de vidrio esmerilado. Va DETRÁS del contenido (portadas, textos y
/// botones quedan limpios) y fino: la textura se dibuja a escala 3, un
/// punto por píxel del teléfono en vez de puntos gruesos.
class GlassGrain extends StatelessWidget {
  final double radius;
  const GlassGrain({super.key, required this.radius});

  @override
  Widget build(BuildContext context) {
    if (AppStyleService.reduceGlass.value) return const SizedBox.shrink();
    return IgnorePointer(
      child: RepaintBoundary(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: const DecoratedBox(
            decoration: BoxDecoration(
              image: DecorationImage(
                  image: GlassFinish.grain,
                  repeat: ImageRepeat.repeat,
                  scale: 3,
                  opacity: 0.6),
            ),
          ),
        ),
      ),
    );
  }
}

class _RimPainter extends CustomPainter {
  final double radius;
  const _RimPainter(this.radius);

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    final rr = RRect.fromRectAndRadius(r.deflate(0.75), Radius.circular(radius));
    // Borde de la lente: más claro arriba a la izquierda, tenue abajo.
    canvas.drawRRect(
        rr,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white.withValues(alpha: 0.80),
              Colors.white.withValues(alpha: 0.20),
              Colors.white.withValues(alpha: 0.42),
            ],
            stops: const [0, 0.55, 1],
          ).createShader(r));
    // Luz que entra por los lados y sombra adentro abajo (grosor del vidrio).
    final side = math.min(26.0, size.width * 0.10);
    canvas.drawRect(
        Rect.fromLTWH(0, 0, side, size.height),
        Paint()
          ..shader = LinearGradient(colors: [
            Colors.white.withValues(alpha: 0.18),
            Colors.white.withValues(alpha: 0),
          ]).createShader(Rect.fromLTWH(0, 0, side, size.height)));
    canvas.drawRect(
        Rect.fromLTWH(size.width - side, 0, side, size.height),
        Paint()
          ..shader = LinearGradient(colors: [
            Colors.white.withValues(alpha: 0),
            Colors.white.withValues(alpha: 0.18),
          ]).createShader(Rect.fromLTWH(size.width - side, 0, side, size.height)));
    final bottom = math.min(26.0, size.height * 0.35);
    canvas.drawRect(
        Rect.fromLTWH(0, size.height - bottom, size.width, bottom),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.black.withValues(alpha: 0),
              Colors.black.withValues(alpha: 0.30),
            ],
          ).createShader(
              Rect.fromLTWH(0, size.height - bottom, size.width, bottom)));
  }

  @override
  bool shouldRepaint(_RimPainter old) => old.radius != radius;
}

/// Brillo del vidrio (estilo Cristal): una franja de luz que se mueve al
/// inclinar el teléfono. [above]: encima del contenido (paneles oscuros);
/// si no, detrás de una tarjeta translúcida. Apagado con «Reducir
/// movimiento», «Reducir transparencia», ahorro de batería o gama baja.
class GlassSheen extends StatefulWidget {
  final Widget child;
  final double radius;
  final bool above;
  const GlassSheen(
      {super.key, required this.child, required this.radius, this.above = false});

  /// Degradado para una inclinación [x] (-1 a 1). Prototipo aprobado:
  /// franja al 45 %, de ±16 %, que va del 0 % al 70 % del ancho.
  static LinearGradient gradientFor(double x) {
    final t = (x * 2.5).clamp(-1.0, 1.0);
    final p = 0.35 + 0.35 * t;
    final angle = (25 + 20 * t) * math.pi / 180;
    double c(double v) => v.clamp(0.0, 1.0);
    return LinearGradient(
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
      transform: GradientRotation(angle),
      colors: [
        Colors.white.withValues(alpha: 0),
        // Antes 45 %: se notaba demasiado al mover el teléfono.
        // 45 % → 30 % → 20 %: que se note, pero sin encandilar.
        Colors.white.withValues(alpha: 0.20),
        Colors.white.withValues(alpha: 0),
      ],
      stops: [c(p - 0.16), c(p), c(p + 0.16)],
    );
  }

  @override
  State<GlassSheen> createState() => _GlassSheenState();
}

class _GlassSheenState extends State<GlassSheen> {
  bool _on = false;

  @override
  void initState() {
    super.initState();
    AppStyleService.reduceGlass.addListener(_check);
    AppStyleService.batterySaver.addListener(_check);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _check();
  }

  void _check() {
    if (!mounted) return;
    final on = context.look.glass &&
        !AppMotion.reduced(context) &&
        !AppStyleService.reduceGlass.value &&
        !AppStyleService.batterySaver.value &&
        !AppStyleService.lowEnd;
    if (on == _on) return;
    on ? Tilt.acquire() : Tilt.release();
    setState(() => _on = on);
  }

  @override
  void dispose() {
    AppStyleService.reduceGlass.removeListener(_check);
    AppStyleService.batterySaver.removeListener(_check);
    if (_on) Tilt.release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_on) return widget.child;
    final sheen = Positioned.fill(
      child: IgnorePointer(
        child: RepaintBoundary(
          child: ValueListenableBuilder<double>(
            valueListenable: Tilt.value,
            builder: (context, x, _) => DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(widget.radius),
                gradient: GlassSheen.gradientFor(x),
              ),
            ),
          ),
        ),
      ),
    );
    return Stack(
      children: widget.above
          ? [widget.child, sheen]
          : [sheen, widget.child],
    );
  }
}

/// Panel de vidrio: desenfoca lo que hay detrás, con borde claro y un
/// brillo arriba, como una lámina de cristal.
///
/// Con «Reducir transparencia» o en gama baja no desenfoca (lo más caro):
/// queda una lámina oscura translúcida con el mismo borde y brillo.
/// [grouped]: comparte la captura del fondo con los demás paneles bajo el
/// mismo [BackdropGroup] (la barra y el mini reproductor de Inicio).
class GlassPanel extends StatelessWidget {
  final Widget child;
  final double radius;
  final double blur;
  /// Tinte opcional (por ejemplo, el color de la carátula).
  final Color? tint;
  final EdgeInsetsGeometry? padding;
  final bool shadow;
  final bool grouped;

  /// Desenfoque real (caro: se recalcula en cada cuadro). Solo en el
  /// reproductor; la barra de Inicio y el mini reproductor, que van encima
  /// de listas que se desplazan, usan la lámina translúcida sin desenfoque.
  final bool realBlur;

  /// Casi opaca (la isla de abajo): lo que pasa por detrás no se lee.
  final bool solid;

  const GlassPanel({
    super.key,
    required this.child,
    this.radius = AppRadius.xl,
    this.blur = 14,
    this.tint,
    this.padding,
    this.shadow = true,
    this.grouped = false,
    this.realBlur = false,
    this.solid = false,
  });

  @override
  Widget build(BuildContext context) {
    final br = BorderRadius.circular(radius);
    // El tinte de la carátula se oscurece: el texto blanco encima debe
    // leerse (antes quedaba en unos 3:1).
    final t = tint == null ? null : Color.lerp(tint, Colors.black, 0.45)!;
    final real = realBlur && AppStyleService.realBlur;
    // Sin desenfoque real la lámina debe tapar casi todo: con 0.55 el
    // contenido de detrás se leía a través de la barra y el mini reproductor.
    // La isla (solid) con desenfoque real queda translúcida al 55 %: se ve
    // el color de detrás, pero borroso (el texto de atrás no se lee).
    final base = Colors.black.withValues(
        alpha: real ? (solid ? 0.55 : 0.40) : (solid ? 0.95 : 0.86));
    final body = Stack(children: [
      DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: br,
          // Base oscura + reflejo claro: contraste para el texto. (Un
          // degradado tapa al color, así que la base va mezclada en él.)
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.alphaBlend(
                  (t ?? Colors.white).withValues(alpha: t == null ? 0.12 : 0.40),
                  base),
              Color.alphaBlend(Colors.white.withValues(alpha: 0.03), base),
            ],
          ),
          border:
              Border.all(color: Colors.white.withValues(alpha: 0.24), width: 1),
        ),
        // Grano detrás del contenido: solo sobre el vidrio.
        child: Stack(children: [
          Positioned.fill(child: GlassGrain(radius: radius)),
          Padding(padding: padding ?? EdgeInsets.zero, child: child),
        ]),
      ),
      Positioned.fill(child: GlassFinish(radius: radius)),
      // Brillo de la arista superior.
      Positioned(
        top: 0,
        left: radius * 0.6,
        right: radius * 0.6,
        height: 1.4,
        child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [
                Colors.white.withValues(alpha: 0),
                Colors.white.withValues(alpha: 0.65),
                Colors.white.withValues(alpha: 0),
              ]),
            ),
          ),
        ),
      ),
    ]);
    final filter = ImageFilter.blur(sigmaX: blur, sigmaY: blur);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: br,
        boxShadow: shadow
            ? const [
                BoxShadow(
                    color: Swatch.shadowSoft,
                    blurRadius: 16,
                    offset: Offset(0, 8)),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: br,
        child: !real
            ? body
            : grouped
                ? BackdropFilter.grouped(filter: filter, child: body)
                : BackdropFilter(filter: filter, child: body),
      ),
    );
  }
}

/// Pantalla secundaria con el fondo vivo del estilo Cristal detrás (antes
/// Ajustes, Artista, Radio, Conciertos y Tus números salían en negro liso y
/// la app parecía de dos estilos). Fuera de Cristal no cambia nada.
class GlassPage extends StatelessWidget {
  final Widget child;
  const GlassPage({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    if (!glassOn(context)) return child;
    // Ya hay un fondo vivo más arriba (la ruta lo pone): no se repite.
    if (context.findAncestorWidgetOfExactType<_GlassMark>() != null) {
      return child;
    }
    final t = Theme.of(context);
    return Stack(fit: StackFit.expand, children: [
      const LiquidBackdrop(),
      _GlassMark(child: Theme(
        data: t.copyWith(
          scaffoldBackgroundColor: Colors.transparent,
          appBarTheme: t.appBarTheme.copyWith(
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
          ),
        ),
        child: child,
      )),
    ]);
  }
}

class _GlassMark extends StatelessWidget {
  final Widget child;
  const _GlassMark({required this.child});
  @override
  Widget build(BuildContext context) => child;
}

/// Fila de vidrio para listas que no usan MusicCard (listas, artistas,
/// años, álbumes). Fuera de Cristal devuelve [child] tal cual.
/// [inner]: margen por dentro, para filas con contentPadding en cero.
class GlassRow extends StatelessWidget {
  final Widget child;
  final EdgeInsets margin;
  final EdgeInsets inner;
  const GlassRow({
    super.key,
    required this.child,
    this.margin = const EdgeInsets.symmetric(vertical: 3),
    this.inner = EdgeInsets.zero,
  });

  @override
  Widget build(BuildContext context) {
    if (!glassOn(context)) return child;
    return Padding(
      padding: margin,
      child: Material(
        color: glassFill(context, context.palette.surface),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(context.look.r(AppRadius.md)),
          side: BorderSide(color: glassEdge(context, context.palette.outline)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: inner, child: child),
      ),
    );
  }
}
