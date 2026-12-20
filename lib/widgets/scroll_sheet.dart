import 'package:flutter/material.dart';

/// Hoja inferior que siempre se puede desplazar.
///
/// Con la letra grande del teléfono, una hoja con `Column` fija cortaba lo
/// de abajo sin dejar desplazarse (en «Copia de seguridad» quedaban ocultos
/// el interruptor de claves y «Exportar copia»). Esta llamada usa la altura
/// completa disponible (hasta [maxHeightFraction] de la pantalla) y pone el
/// contenido dentro de un desplazamiento: si cabe, se ve igual que antes.
///
/// Solo para hojas cuyo contenido es una columna; las que ya tienen su
/// propia lista (`ListView`, `DraggableScrollableSheet`) siguen con
/// `showModalBottomSheet`.
Future<T?> showScrollSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool? showDragHandle,
  Color? backgroundColor,
  // Se acepta para no cambiar las llamadas; siempre es true.
  bool isScrollControlled = true,
  double maxHeightFraction = 0.9,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    showDragHandle: showDragHandle,
    backgroundColor: backgroundColor,
    builder: (c) => ConstrainedBox(
      constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(c).height * maxHeightFraction),
      // Sube el contenido sobre el teclado (campo de contraseña, etc.).
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
        child: SingleChildScrollView(child: builder(c)),
      ),
    ),
  );
}
