# RockPlay IA

App personal de música rock con asistente de IA (Gemini → Groq → reglas simples). Cada función de IA tiene un tope diario de llamadas (Ajustes › Claves del asistente).

APK: GitHub → Releases → «ultima» (o Actions → última ejecución → Artifacts → RockPlayIA-APK).

## Compilar en tu computador

Todo lo necesario está en el repo (librerías con versiones fijas en
`pubspec.lock` y la carpeta `android/` ya configurada):

```
flutter pub get
flutter run            # o: flutter build apk --release
```

Usa Flutter 3.47.9 (la misma versión que GitHub Actions). Sin la clave de
firma, la APK sale firmada con la clave de debug: sirve para probar, pero no
actualiza la que ya está instalada en los teléfonos.

Para actualizar una librería: cambia su versión en `pubspec.yaml`, corre
`flutter pub get` y sube también el `pubspec.lock` que cambió.

Las claves de Groq y Gemini se pegan dentro de la app (pestaña Asistente → engranaje «Ajustes de la IA»). No se guardan en el código.

## Dónde se guardan tus datos

Favoritos, historial, escuchas, listas, cola y chat están en una base de datos
([drift](https://drift.simonbinder.eu)) dentro del teléfono: `db/rockplay.db`.
Los ajustes pequeños siguen en SharedPreferences.

- `prefs_big/`: archivos de respaldo. Se ponen al día 30 segundos después de
  abrir la app; si la base se daña, de ahí se recupera todo.
- `prefs_big_antes_de_db/`: copia de los archivos tal como estaban antes de
  pasar a la base. No se toca más.

Si cambias las tablas (`lib/services/db/app_database.dart`), sube
`schemaVersion`, escribe la migración y corre `dart run build_runner build`.

## Servidores de respaldo de YouTube

Si la vía directa de YouTube falla, la app prueba servidores Invidious y Piped.
Su lista está en `config/fuentes.json` y se edita desde GitHub (el lápiz ✏️ del
archivo): los teléfonos la bajan en unas 6 horas, sin instalar otra versión.
Solo direcciones `https://`. Si el archivo queda mal escrito, la revisión
«Revisar lista de servidores» sale en rojo y la app sigue usando la última
lista buena. Editar este archivo no genera una APK nueva.

## Firma

Las APK se firman con una clave que **no** está en el repositorio: vive en los
Secrets de GitHub (Settings › Secrets and variables › Actions):

- `RELEASE_KEYSTORE_B64`: el archivo de la clave en base64.
- `RELEASE_KEYSTORE_PASSWORD`: su contraseña (alias `rockplay`).

`android/app/build.gradle.kts` lee la contraseña de la variable de entorno
`RELEASE_KEYSTORE_PASSWORD` y la clave de `android/app/release.keystore`
(ignorada por git). Nunca se escribe en un archivo del repo.

Sin esos dos secrets la compilación se detiene con un aviso. Guarda una copia
de la clave fuera de GitHub: si se pierde, las actualizaciones obligan a
desinstalar la app.

## Leer un error de un amigo

La APK sale ofuscada: en el registro de errores los nombres del código salen cambiados. Cada versión publica en la release «ultima» un archivo `simbolos-<compilación>.zip` (se guardan las últimas 10). Con el número de compilación que trae el registro:

```
unzip simbolos-256.zip
flutter symbolize -i error.txt -d symbols/app.android-arm64.symbols
```

## Instalar el APK desde 2027 (verificación de desarrolladores de Android)

Desde enero de 2027 Android exige que las apps vengan de un desarrollador
verificado. Mientras RockPlay IA no tenga cuenta verificada, quien instale el
APK debe activar una vez la opción de «apps de desarrolladores sin verificar»:

1. Ajustes › Información del teléfono › toca 7 veces «Número de compilación»
   para activar las Opciones de desarrollador.
2. En Opciones de desarrollador, activa la instalación de apps de
   desarrolladores sin verificar y confirma con tu huella o PIN.
3. Reinicia el teléfono. Android pide esperar 24 horas antes de la primera
   instalación; después se instala y actualiza como siempre.

Para evitar esa espera, el dueño del repo puede registrar una cuenta gratuita
de distribución limitada (hasta 20 dispositivos) en la consola de Android
Developer y verificarla con su documento.

## Capturas

`test/capturas` dibuja varias pantallas y las compara con las imágenes
aprobadas de `test/capturas/imagenes`. Si un cambio altera su aspecto, la
revisión «Analizar» sale en rojo y deja un archivo `capturas` para descargar
(Actions › la ejecución › Artifacts) con dos carpetas:

- `failures`: la diferencia entre lo aprobado y lo nuevo.
- `imagenes`: cómo se ve ahora.

Si el cambio era a propósito, apruébalo desde el teléfono: Actions ›
«Actualizar capturas» › Run workflow › elige la rama del PR. Las imágenes
nuevas quedan en esa rama y las ves en el PR antes de unirlo.

Las imágenes dependen de la versión de Flutter: al actualizarla puede que haya
que aprobarlas de nuevo.

## Prueba en el teléfono después de cada APK

GitHub compila y corre las pruebas, pero no puede probar la app en un teléfono. Después de instalar cada APK nuevo, haz esta prueba en el Xiaomi:

1. **Pantalla apagada con Wi-Fi.** Pon un mix, bloquea el teléfono y déjalo 1 hora.
2. **Pantalla apagada con datos móviles.** Apaga el Wi-Fi y repite el paso 1.
3. **Anota** si hubo cortes, cuánta batería gastó RockPlay (Ajustes › Batería) y cuántos datos (Ajustes › Redes móviles › Uso de datos).
4. **Prueba lo nuevo de esa versión** (sale en el título de cada PR). Para la de diciembre de 2026, por ejemplo: radio en Solo rock, «Otra lista» en el asistente, «Pantalla completa» en la vista Video y la vista Video con datos.

Lo esperado: ningún corte en la hora. Con datos móviles, el gasto por hora sirve para comparar entre versiones: si sube mucho de una a otra, algo cambió.

| Compilación | Fecha | Cortes (Wi-Fi / datos) | Batería en 1 h | Datos en 1 h | Notas |
| --- | --- | --- | --- | --- | --- |
| | | | | | |
