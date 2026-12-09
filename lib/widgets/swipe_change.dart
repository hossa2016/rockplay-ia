import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../screens/radio_screen.dart';
import '../services/playback_service.dart';
import '../services/radio_service.dart';
import '../theme/app_theme.dart';
import 'playback_ui.dart';

/// Pasa a la canción siguiente (dir = 1) o anterior (dir = -1). En la radio,
/// a la emisora guardada siguiente o anterior. Devuelve false si no hay a
/// dónde ir, y avisa por qué.
Future<bool> swipeStep(BuildContext context, int dir) async {
  final svc = PlaybackService.instance;
  final song = PlaybackUi.instance.song.value;
  final m = ScaffoldMessenger.maybeOf(context);
  void say(String t) => m
    ?..hideCurrentSnackBar()
    ..showSnackBar(
        SnackBar(content: Text(t), duration: const Duration(seconds: 2)));
  if (song != null && song.isRadio) {
    final l = await RadioService.instance.saved();
    if (l.length < 2) {
      say('Guarda más emisoras para cambiar deslizando.');
      return false;
    }
    var i = l.indexWhere((s) => s.id == song.query || s.name == song.title);
    i = i < 0 ? 0 : (i + dir) % l.length;
    if (i < 0) i += l.length;
    if (!context.mounted) return false;
    unawaited(HapticFeedback.selectionClick());
    playStation(context, l[i]);
    return true;
  }
  if (dir > 0 && !svc.hasNext) {
    say('No hay más canciones en la cola.');
    return false;
  }
  if (dir < 0 && !svc.hasPrevious) {
    say('Es la primera canción de la cola.');
    return false;
  }
  unawaited(HapticFeedback.selectionClick());
  unawaited(dir > 0 ? svc.next() : svc.previous());
  return true;
}

/// Zona que sigue al dedo a los lados: al soltar pasada la mitad del umbral
/// (o con un gesto rápido) cambia de canción/emisora; si no, vuelve.
class SwipeToChange extends StatefulWidget {
  final Widget child;
  /// Distancia para cambiar (dp).
  final double threshold;
  const SwipeToChange({super.key, required this.child, this.threshold = 70});

  @override
  State<SwipeToChange> createState() => _SwipeToChangeState();
}

class _SwipeToChangeState extends State<SwipeToChange> {
  double _dx = 0;
  bool _anim = false;

  Future<void> _end(double v) async {
    final dir = (_dx < -widget.threshold || v < -300)
        ? 1
        : (_dx > widget.threshold || v > 300)
            ? -1
            : 0;
    if (dir == 0) {
      setState(() {
        _anim = true;
        _dx = 0;
      });
      return;
    }
    final ok = await swipeStep(context, dir);
    if (!mounted) return;
    setState(() {
      _anim = true;
      _dx = 0;
    });
    if (!ok) unawaited(HapticFeedback.heavyImpact());
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: (_) => _anim = false,
      onHorizontalDragUpdate: (d) => setState(() => _dx += d.delta.dx),
      onHorizontalDragEnd: (d) => _end(d.primaryVelocity ?? 0),
      onHorizontalDragCancel: () => setState(() {
        _anim = true;
        _dx = 0;
      }),
      child: AnimatedContainer(
        duration: _anim
            ? AppMotion.of(context, AppMotion.base)
            : Duration.zero,
        curve: Curves.easeOutBack,
        transform: Matrix4.translationValues(_dx * 0.6, 0, 0),
        child: widget.child,
      ),
    );
  }
}
