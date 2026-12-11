/// Une el «Atrás» del sistema de una pantalla madre con una pantalla hija
/// sin `GlobalKey` entre pantallas: la hija se registra con [attach] y la
/// madre llama a [handle].
class BackHandle {
  bool Function()? _handler;

  /// La hija dice qué hacer con «Atrás» (true si lo atendió).
  void attach(bool Function() handler) => _handler = handler;

  void detach(bool Function() handler) {
    // Las funciones de un mismo método de un mismo objeto son iguales (==).
    if (_handler == handler) _handler = null;
  }

  /// true si la hija atendió el «Atrás».
  bool handle() => _handler?.call() ?? false;
}
