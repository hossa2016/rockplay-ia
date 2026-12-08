"""Parchea android/app/src/main/AndroidManifest.xml para RockPlay.

Ejecutar en la raíz del proyecto, después de `flutter create --platforms=android`.
Idempotente.
"""
import os
import re
import sys

MANIFEST = os.path.join("android", "app", "src", "main", "AndroidManifest.xml")
if not os.path.exists(MANIFEST):
    sys.exit(f"No existe {MANIFEST}")

m = open(MANIFEST, encoding="utf-8").read()
try:
    pub = open("pubspec.yaml", encoding="utf-8").read()
except OSError:
    pub = ""
uses_audio_service = "audio_service" in pub or "just_audio_background" in pub

# --- namespace tools (lo necesitan tools:ignore del service/receiver) ---
if "xmlns:tools=" not in m:
    m = re.sub(
        r"<manifest\b",
        '<manifest xmlns:tools="http://schemas.android.com/tools"',
        m,
        count=1,
    )

# --- permisos ---
PERMS = [
    "android.permission.INTERNET",
    "android.permission.ACCESS_NETWORK_STATE",
    "android.permission.WAKE_LOCK",
    "android.permission.FOREGROUND_SERVICE",
    "android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK",
    "android.permission.POST_NOTIFICATIONS",
    "android.permission.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS",
    # Chromecast: encontrarlo en el wifi (multicast) y saber la red.
    "android.permission.ACCESS_WIFI_STATE",
    "android.permission.CHANGE_WIFI_MULTICAST_STATE",
]
block = ""
for p in PERMS:
    if f'android:name="{p}"' not in m:
        block += f'    <uses-permission android:name="{p}"/>\n'
if block:
    m = re.sub(r"(<manifest\b[^>]*>\s*\n)", lambda x: x.group(1) + block, m, count=1)

# --- Locutor (flutter_tts): Android 11+ pide declarar el servicio de voz ---
if "android.intent.action.TTS_SERVICE" not in m:
    q = ('    <queries>\n'
         '        <intent>\n'
         '            <action android:name="android.intent.action.TTS_SERVICE"/>\n'
         '        </intent>\n'
         '    </queries>\n')
    m = re.sub(r"(<manifest\b[^>]*>\s*\n)", lambda x: x.group(1) + q, m, count=1)

# --- Dictado por voz (speech_to_text): Android 11+ pide declararlo ---
if "android.speech.RecognitionService" not in m:
    q = ('    <queries>\n'
         '        <intent>\n'
         '            <action android:name="android.speech.RecognitionService"/>\n'
         '        </intent>\n'
         '    </queries>\n')
    m = re.sub(r"(<manifest\b[^>]*>\s*\n)", lambda x: x.group(1) + q, m, count=1)

# --- <application>: nombre y cleartext ---
def patch_application(match):
    tag = match.group(0)
    if re.search(r'android:label="[^"]*"', tag):
        tag = re.sub(r'android:label="[^"]*"', 'android:label="RockPlay IA"', tag, count=1)
    else:
        tag = tag.replace("<application", '<application android:label="RockPlay IA"', 1)
    if "android:usesCleartextTraffic" not in tag:
        tag = tag.replace("<application", '<application android:usesCleartextTraffic="true"', 1)
    return tag

m = re.sub(r"<application\b[^>]*>", patch_application, m, count=1)

# --- audio_service ---
if uses_audio_service:
    # MainActivity propia (hereda de AudioServiceActivity) con el canal para
    # «grabar mientras suena»; antes se usaba AudioServiceActivity directo.
    m = m.replace(
        'android:name="com.ryanheise.audioservice.AudioServiceActivity"',
        'android:name=".MainActivity"',
    )
    if "com.ryanheise.audioservice.AudioService\"" not in m:
        extra = '''
        <service
            android:name="com.ryanheise.audioservice.AudioService"
            android:foregroundServiceType="mediaPlayback"
            android:exported="true"
            tools:ignore="Instantiatable">
            <intent-filter>
                <action android:name="android.media.browse.MediaBrowserService" />
            </intent-filter>
        </service>

        <receiver
            android:name="com.ryanheise.audioservice.MediaButtonReceiver"
            android:exported="true"
            tools:ignore="Instantiatable">
            <intent-filter>
                <action android:name="android.intent.action.MEDIA_BUTTON" />
            </intent-filter>
        </receiver>
'''
        m = m.replace("</application>", extra + "    </application>", 1)

# --- Buzón de flyers: «Compartir» texto (p. ej. la descripción de un
# concierto en Instagram) con RockPlay IA ---
if "android.intent.action.SEND" not in m:
    share = ('\n            <intent-filter>\n'
             '                <action android:name="android.intent.action.SEND" />\n'
             '                <category android:name="android.intent.category.DEFAULT" />\n'
             '                <data android:mimeType="text/plain" />\n'
             '            </intent-filter>\n'
             '            <intent-filter>\n'
             '                <action android:name="android.intent.action.SEND" />\n'
             '                <category android:name="android.intent.category.DEFAULT" />\n'
             '                <data android:mimeType="image/*" />\n'
             '            </intent-filter>')
    m, n = re.subn(r'(android\.intent\.category\.LAUNCHER"\s*/>\s*</intent-filter>)',
                   lambda x: x.group(1) + share, m, count=1)
    if n == 0:
        print("AVISO: no se encontró el intent-filter LAUNCHER para el buzón de flyers")

# --- Android Auto: la app aparece como reproductor de música en el carro ---
if "com.google.android.gms.car.application" not in m:
    meta = ('        <meta-data android:name="com.google.android.gms.car.application"\n'
            '            android:resource="@xml/automotive_app_desc"/>\n')
    m = m.replace("</application>", meta + "    </application>", 1)
xml_dir = os.path.join("android", "app", "src", "main", "res", "xml")
os.makedirs(xml_dir, exist_ok=True)
with open(os.path.join(xml_dir, "automotive_app_desc.xml"), "w", encoding="utf-8") as f:
    f.write('<?xml version="1.0" encoding="utf-8"?>\n'
            '<automotiveApp>\n    <uses name="media"/>\n</automotiveApp>\n')

# --- Grabar mientras suena (Android 10+): servicio y archivos Kotlin ---
if 'android.permission.FOREGROUND_SERVICE_MEDIA_PROJECTION' not in m:
    m = re.sub(r"(<manifest\b[^>]*>\s*\n)",
               lambda x: x.group(1) + '    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_MEDIA_PROJECTION"/>\n',
               m, count=1)
if '.CaptureService"' not in m:
    svc = ('        <service android:name=".CaptureService"\n'
           '            android:foregroundServiceType="mediaProjection"\n'
           '            android:exported="false"/>\n')
    m = m.replace("</application>", svc + "    </application>", 1)
import glob
acts = glob.glob(os.path.join("android", "app", "src", "main", "kotlin", "**", "MainActivity.kt"), recursive=True)
if acts:
    act_dir = os.path.dirname(acts[0])
    pkg = None
    for line in open(acts[0], encoding="utf-8"):
        if line.startswith("package "):
            pkg = line.split()[1].strip()
            break
    if pkg:
        src = os.path.join(os.path.dirname(os.path.abspath(__file__)), "android_src")
        for name in ("MainActivity.kt", "CaptureService.kt"):
            code = open(os.path.join(src, name), encoding="utf-8").read().replace("__PKG__", pkg)
            open(os.path.join(act_dir, name), "w", encoding="utf-8").write(code)

# --- Reconocer canción: micrófono ---
if 'android.permission.RECORD_AUDIO' not in m:
    m = re.sub(r"(<manifest\b[^>]*>\s*\n)",
               lambda x: x.group(1) + '    <uses-permission android:name="android.permission.RECORD_AUDIO"/>\n',
               m, count=1)

open(MANIFEST, "w", encoding="utf-8").write(m)
print("AndroidManifest.xml parcheado")

# --- ML Kit (flyer por foto): solo se usa el alfabeto latino; los demás
# reconocedores no se incluyen y R8 no debe exigirlos. Flutter suma
# android/app/proguard-rules.pro a la compilación release. ---
import os as _os
_pg = _os.path.join("android", "app", "proguard-rules.pro")
_rules = """-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
"""
_old = open(_pg, encoding="utf-8").read() if _os.path.exists(_pg) else ""
if "mlkit.vision.text.chinese" not in _old:
    with open(_pg, "a", encoding="utf-8") as f:
        f.write(("\n" if _old and not _old.endswith("\n") else "") + _rules)
