import 'package:flutter/painting.dart';

/// Colores fijos con nombre, fuera del tema.
///
/// Son colores que no cambian con el estilo elegido: las muestras de
/// cada estilo y modo (para elegirlos), la pantalla de elegir modo (antes
/// de que exista tema), el aspecto de amplificador y lo que va encima de
/// portadas y arte. Todo lo demás sale de `context.palette`.
/// La prueba de arquitectura no deja escribir `Color(0x…)` en lib/features.
abstract final class Swatch {
  /// Ámbar del modo rock (acentos, anillos).
  static const Color rockAmber = Color(0xFFFFB02E);
  /// Ámbar del rock al 20 %: líneas finas.
  static const Color rockAmberLine = Color(0x33FFB02E);
  /// Ámbar claro (texto sobre rojo).
  static const Color rockAmberSoft = Color(0xFFFFD27A);
  /// Ámbar cálido del asistente.
  static const Color amberWarm = Color(0xFFF0B04B);
  /// Rojo del botón del modo rock.
  static const Color rockRed = Color(0xFFC92B26);
  /// Rojo vivo del rock (botón reproducir).
  static const Color rockRedBright = Color(0xFFE5332E);
  /// Rojo de las tarjetas del rock.
  static const Color rockRedCard = Color(0xFFB3201B);
  /// Granate del rock (fondos).
  static const Color rockMaroon = Color(0xFF5A0F0D);
  /// Rojo casi negro del rock.
  static const Color rockRedDeep = Color(0xFF3A0A08);
  /// Fondo rojizo oscuro del rock.
  static const Color rockInk = Color(0xFF1A1014);
  /// Fondo del rock.
  static const Color rockBg = Color(0xFF0A0A0D);
  /// Punto rojo de «en vivo».
  static const Color liveRed = Color(0xFFE5484D);
  /// Violeta de Pulso.
  static const Color pulseViolet = Color(0xFF5B3FE0);
  /// Violeta vivo de Pulso (botón reproducir).
  static const Color pulseVioletBright = Color(0xFF6A4CF0);
  /// Lila de Pulso (anillos).
  static const Color pulseLilac = Color(0xFFB8A8FF);
  /// Cian de Pulso.
  static const Color pulseCyan = Color(0xFF2EC5D3);
  /// Violeta casi negro de Pulso.
  static const Color pulseInk = Color(0xFF15103A);
  /// Violeta oscuro de Pulso (fondos).
  static const Color pulseDeep = Color(0xFF2A1F6B);
  /// Fondo de Pulso.
  static const Color pulseBg = Color(0xFF0B0A14);
  /// Fondo de la pantalla de elegir modo.
  static const Color nightBg = Color(0xFF0B0B12);
  /// Tarjeta de la pantalla de elegir modo.
  static const Color nightCard = Color(0xFF15151F);
  /// Chip de la pantalla de elegir modo.
  static const Color nightChip = Color(0xFF1F1F2C);
  /// Borde de la pantalla de elegir modo.
  static const Color nightLine = Color(0xFF2E2E40);
  /// Borde suave de la pantalla de elegir modo.
  static const Color nightLineSoft = Color(0xFF262636);
  /// Ícono apagado de la pantalla de elegir modo.
  static const Color nightMuted = Color(0xFF55556A);
  /// Texto secundario de la pantalla de elegir modo.
  static const Color nightText = Color(0xFFA9A9BC);
  /// Fondo del estilo Amplificador.
  static const Color ampBg = Color(0xFF15120F);
  /// Naranja del estilo Amplificador.
  static const Color ampOrange = Color(0xFFB8561A);
  /// Marrón del estilo Amplificador.
  static const Color ampBrown = Color(0xFF2E1406);
  /// Línea del estilo Amplificador.
  static const Color ampLine = Color(0xFF3A3226);
  /// Panel del afinador.
  static const Color ampPanel = Color(0xFF1A1714);
  /// Borde del panel del afinador.
  static const Color ampPanelEdge = Color(0xFF3A332B);
  /// Rótulos de las perillas.
  static const Color ampLabel = Color(0xFFE8DCC8);
  /// Rótulos menores de las perillas.
  static const Color ampLabelDim = Color(0xFFB8AC98);
  /// Marcas de las perillas.
  static const Color ampTick = Color(0xFF8A7F6E);
  /// Perilla, lado iluminado.
  static const Color ampKnobLight = Color(0xFF4A423A);
  /// Punto de la perilla.
  static const Color ampKnobDot = Color(0xFFF5EBDC);
  /// Fondo del dial del ecualizador.
  static const Color ampDial = Color(0xFF0E0C0A);
  /// Aguja del dial del ecualizador.
  static const Color ampDialNeedle = Color(0xFFEADBB4);
  /// Fondo del estilo Minimal.
  static const Color minimalBg = Color(0xFF0B0B0C);
  /// Tarjeta del estilo Minimal.
  static const Color minimalCard = Color(0xFF1C1C1F);
  /// Línea del estilo Minimal.
  static const Color minimalLine = Color(0xFF26262A);
  /// Blanco del estilo Minimal (botón reproducir).
  static const Color minimalInk = Color(0xFFF4F4F6);
  /// Texto sobre arte o portada (blanco al 90 %).
  static const Color onArt = Color(0xE6FFFFFF);
  /// Borde de vidrio (blanco al 33 %).
  static const Color glassLine = Color(0x55FFFFFF);
  /// Vidrio, arriba (blanco al 25 %).
  static const Color glassTop = Color(0x40FFFFFF);
  /// Ícono grande sobre arte (blanco al 18 %).
  static const Color onArtFaint = Color(0x2EFFFFFF);
  /// Vidrio, abajo (blanco al 8 %).
  static const Color glassBottom = Color(0x14FFFFFF);
  /// Dibujo de fondo sobre arte (blanco al 6 %).
  static const Color onArtPattern = Color(0x0FFFFFFF);
  /// Texto e íconos sobre fondo claro.
  static const Color onLightInk = Color(0xFF111118);
  /// Vidrio oscuro (estilo Cristal sobre fondo claro).
  static const Color glassDark = Color(0xFF1C1D22);
  /// Vidrio oscuro, arriba.
  static const Color glassDarkTop = Color(0xFF28282E);
  /// Vidrio oscuro, abajo.
  static const Color glassDarkBottom = Color(0xFF0A0A0C);
  /// Velo bajo el vidrio (negro al 72 %).
  static const Color glassScrim = Color(0xB8121216);
  /// Sombra suave (negro al 33 %).
  static const Color shadowSoft = Color(0x55000000);
  /// Rojo de la tarjeta para compartir.
  static const Color shareRed = Color(0xFF7A1411);
  /// Fondo oscuro de la tarjeta para compartir.
  static const Color shareInk = Color(0xFF140808);
  /// Texto de la tarjeta para compartir.
  static const Color shareText = Color(0xFFF1E6DA);
  /// Rayo del decorado de rock.
  static const Color boltInk = Color(0xFF0E0C10);
  /// Tinta del medidor VU.
  static const Color vuInk = Color(0xFF1A140C);

  /// Portadas de relleno de Pulso (cuando la canción no trae imagen).
  static const List<List<Color>> coverPulso = [
    [Color(0xFF3A2C8C), Color(0xFF15142A)],
    [Color(0xFF233E7A), Color(0xFF111628)],
    [Color(0xFF14505A), Color(0xFF0E1A20)],
    [Color(0xFF4A2A6E), Color(0xFF16122A)],
    [Color(0xFF2A2A3A), Color(0xFF111118)],
  ];

  /// Portadas de relleno del rock.
  static const List<List<Color>> coverRock = [
    [Color(0xFF6B1A16), Color(0xFF17171E)],
    [Color(0xFF7A2A22), Color(0xFF1A1114)],
    [Color(0xFF5A3A12), Color(0xFF17171E)],
    [Color(0xFF3A1A24), Color(0xFF14141A)],
    [Color(0xFF2A2A33), Color(0xFF111116)],
  ];
}
