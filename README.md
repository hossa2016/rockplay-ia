# RockPlay IA

App personal de música rock con asistente de IA (Gemini → Groq → reglas simples). Cada función de IA tiene un tope diario de llamadas (Ajustes › Claves del asistente).

APK: GitHub → Actions → última ejecución → Artifacts → RockPlayIA-APK.

Las claves de Groq y Gemini se pegan dentro de la app (pestaña Asistente → engranaje «Ajustes de la IA»). No se guardan en el código.

## Firma

Las APK se firman con una clave que **no** está en el repositorio: vive en los
Secrets de GitHub (Settings › Secrets and variables › Actions):

- `RELEASE_KEYSTORE_B64`: el archivo de la clave en base64.
- `RELEASE_KEYSTORE_PASSWORD`: su contraseña (alias `rockplay`).

Sin esos dos secrets la compilación se detiene con un aviso. Guarda una copia
de la clave fuera de GitHub: si se pierde, las actualizaciones obligan a
desinstalar la app.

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
