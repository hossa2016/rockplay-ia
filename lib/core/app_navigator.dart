import 'package:flutter/material.dart';

import 'app_routes.dart';

/// Navegación entre pestañas en un solo lugar (las pantallas que se abren
/// encima van con `context.router`: ver app_routes.dart).
///
/// Cualquier parte de la app pide ir a algo con un método ([searchFor],
/// [openRadio], [openLibrary]…). Cada pantalla escucha su señal y la
/// consume (la vuelve a su valor vacío) al atenderla; si la pestaña aún no
/// existe, la atiende al construirse.
///
/// Antes eran 6 `ValueNotifier` globales repartidos en pantallas y
/// `RockPlayApp.navContext`: importar una pantalla para navegar a otra
/// armaba ciclos de imports.
abstract final class AppNavigator {
  // Pestañas principales.
  static const int home = 0, search = 1, library = 2, assistant = 3;

  // Segmentos de Buscar.
  static const int searchSongs = 0, searchRadio = 2;

  // Pestañas de Mi música.
  static const int libraryFavorites = 0, libraryHistory = 3;

  /// Pestaña principal pedida (-1: nada). La escucha Inicio.
  static final ValueNotifier<int> mainTab = ValueNotifier<int>(-1);

  /// Pestaña de Mi música pedida (-1: nada).
  static final ValueNotifier<int> libraryTab = ValueNotifier<int>(-1);

  /// Segmento de Buscar pedido (-1: nada).
  static final ValueNotifier<int> searchMode = ValueNotifier<int>(-1);

  /// Texto para buscar en cuanto se abra Buscar.
  static final ValueNotifier<String?> searchQuery = ValueNotifier<String?>(null);

  /// Acción de Inicio ('mix', 'mixnow').
  static final ValueNotifier<String?> homeAction = ValueNotifier<String?>(null);

  /// Pedido para el asistente.
  static final ValueNotifier<String?> assistantPrompt =
      ValueNotifier<String?>(null);

  static void showTab(int tab) => mainTab.value = tab;

  /// Abre Buscar › Canciones y busca [q].
  static void searchFor(String q) {
    searchMode.value = searchSongs;
    searchQuery.value = q;
    showTab(search);
  }

  /// Abre Buscar › Canciones sin texto.
  static void openSearchSongs() {
    searchMode.value = searchSongs;
    showTab(search);
  }

  /// Abre Buscar › Radio.
  static void openRadio() {
    searchMode.value = searchRadio;
    showTab(search);
  }

  /// Abre Mi música en [tab].
  static void openLibrary(int tab) {
    libraryTab.value = tab;
    showTab(library);
  }

  /// Abre Inicio y hace [action].
  static void homeDo(String action) {
    homeAction.value = action;
    showTab(home);
  }

  /// Abre la página del artista [name].
  static Future<void> openArtist(BuildContext context, String name) =>
      context.router.openArtist(name);

  // ------------------------------------------------ Navegador de la app

  /// Un navegador por modo de música (al cambiar de modo se rearma todo).
  static final Map<String, GlobalKey<NavigatorState>> _keys = {};

  /// La llave del navegador raíz de [mode].
  static GlobalKey<NavigatorState> rootKey(String mode) =>
      _keys.putIfAbsent(mode, () => GlobalKey<NavigatorState>());

  /// Modo activo (lo fija la app al armar el navegador).
  static String currentMode = '';

  /// Un contexto debajo del navegador de la app, para mostrar una hoja o un
  /// diálogo cuando la pantalla que lo pidió ya no está (p. ej. Android la
  /// recargó mientras elegías archivos).
  static BuildContext? get context =>
      _keys[currentMode]?.currentState?.overlay?.context;
}
