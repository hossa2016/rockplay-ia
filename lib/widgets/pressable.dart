import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Se encoge un poco al presionar y vuelve con un rebote suave.
/// No captura el toque: el hijo sigue recibiendo onTap.
///
/// Solo reacciona a un toque de verdad: si el dedo se desliza (por ejemplo al
/// mover un carrusel) la tarjeta no «parpadea».
class Pressable extends StatefulWidget {
  final Widget child;
  final double scale;
  const Pressable({super.key, required this.child, this.scale = 0.94});

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;
  Offset _start = Offset.zero;
  Timer? _hold;

  void _set(bool v) {
    if (mounted && _down != v) setState(() => _down = v);
  }

  @override
  void dispose() {
    _hold?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = AppMotion.reduced(context);
    return Listener(
      onPointerDown: (e) {
        _start = e.position;
        _hold?.cancel();
        // Espera un instante: si es un deslizamiento, no se encoge.
        _hold = Timer(const Duration(milliseconds: 90), () => _set(true));
      },
      onPointerMove: (e) {
        if ((e.position - _start).distance > 8) {
          _hold?.cancel();
          _set(false);
        }
      },
      onPointerUp: (_) {
        final quick = _hold?.isActive ?? false;
        _hold?.cancel();
        if (quick) {
          // Toque rápido: un encogido breve para que se note.
          _set(true);
          Future<void>.delayed(const Duration(milliseconds: 90), () => _set(false));
        } else {
          _set(false);
        }
      },
      onPointerCancel: (_) {
        _hold?.cancel();
        _set(false);
      },
      child: AnimatedScale(
        scale: _down && !reduced ? widget.scale : 1,
        duration: Duration(milliseconds: _down ? 90 : 260),
        curve: _down ? Curves.easeOut : Curves.easeOutBack,
        child: widget.child,
      ),
    );
  }
}
