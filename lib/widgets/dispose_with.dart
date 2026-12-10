import 'package:flutter/widgets.dart';

/// Libera [notifiers] (p. ej. los TextEditingController de un diálogo) cuando
/// este widget sale del árbol de verdad: al terminar la animación de cierre
/// del diálogo, después de que el TextField deja de escucharlos. Liberarlos
/// justo después del `await showDialog` da error porque el diálogo aún se
/// está cerrando, y no liberarlos deja la memoria tomada.
///
/// ```dart
/// final c = TextEditingController();
/// await showDialog(context: context, builder: (_) => DisposeWith([c], child: AlertDialog(...)));
/// c.text; // leer el texto después sí se puede
/// ```
class DisposeWith extends StatefulWidget {
  const DisposeWith(this.notifiers, {super.key, required this.child});

  final List<ChangeNotifier> notifiers;
  final Widget child;

  @override
  State<DisposeWith> createState() => _DisposeWithState();
}

class _DisposeWithState extends State<DisposeWith> {
  @override
  void dispose() {
    for (final n in widget.notifiers) {
      n.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
