# Funciones de RockPlay IA

Cada carpeta es una función de la app con todo lo suyo:

- `<función>_screen.dart`: la pantalla. Solo dibuja; los diálogos, la navegación y los controladores de texto o scroll viven aquí.
- `<función>_viewmodel.dart`: el estado de la pantalla (Riverpod `Notifier`), los proveedores de datos y las reglas puras (`XLogic` / `XData`), con pruebas en `test/`.
- `widgets/`: las piezas de la pantalla que son partes (`part of`) de ella.

Los datos llegan por los repositorios de `lib/data/repositories`, nunca directo de `lib/services`. Así, en las pruebas se cambian por versiones en memoria.

`test/architecture_test.dart` lo revisa:

- Los ViewModels solo pueden importar de `lib/services` utilidades sin datos ni red: `app_log`, `music_mode`, `text_norm`, `day_part` y `cover_color`.
- Las pantallas tienen una lista fija de servicios que todavía usan (reproductor, descargas, avisos). Esa lista puede bajar, nunca subir: lo nuevo se agrega a un repositorio.
- No puede haber ciclos de imports.

| Carpeta | Pantalla |
| --- | --- |
| `shell` | Armazón: pestañas, barra de navegación, accesos directos, widget y alarmas |
| `home` | Inicio (la pestaña) |
| `search` | Buscar |
| `library` | Mi música |
| `player` | Reproductor (el motor de audio y video sigue en `lib/services`) |
| `concerts` | Conciertos |
| `log` | Registro de errores (Ajustes › Ayuda) |
| `live` | Pasaporte de conciertos, Tu año en vivo y Bitácora de discos |
| `help` | Ayuda: Si la música se corta |
| `taste` | Mi gusto musical y Elige tus bandas |
| `skipped` | Versiones reemplazadas (Ajustes y reproductor) |
| `pogo` | Pogo: escuchar en grupo |
| `riff` | Árbol del riff |
| `stats` | Tus números y la tarjeta Tu mes / Tu año |
| `onboarding` | Guía de bienvenida |
| `share` | Lo compartido con la app (listas y videos) |
| `data` | Almacenamiento y datos móviles |
| `flyers` | Buzón de flyers y Nuevo flyer |
| `amp` | Afinador de distorsión |
| `lessons` | Lecciones de historia |
| `trivia` | Trivia del riff |
| `hubs` | Menús En vivo, Aprender y Laboratorio |
| `song_list` | Lista de canciones (mixes y listas propias) |
| `key_share` | Compartir y recibir claves del asistente |
| `artist` | Ficha de artista |
| `mode` | Elegir modo de música (primera vez y Ajustes) |
| `radio` | Radio en vivo |
| `rehearsal` | Modo ensayo |
| `dj` | Mix de artista |
| `alarms` | Despertador: crear o editar una alarma y la pantalla cuando suena |

Todas las pantallas viven aquí: `lib/screens` ya no existe. Cada pantalla pide los datos a un repositorio de `lib/data/repositories` (o a su ViewModel), nunca a `lib/services` directamente.
