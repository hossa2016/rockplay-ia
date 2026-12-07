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
