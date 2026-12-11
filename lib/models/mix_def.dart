import 'package:flutter/widgets.dart';

/// Un mix de género: título, colores y artistas semilla.
class MixDef {
  final String title;
  final String subtitle;
  final IconData icon;
  final List<Color> colors;
  final List<String> artists;

  const MixDef(this.title, this.subtitle, this.icon, this.colors, this.artists);
}
