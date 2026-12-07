import subprocess

p = "pubspec.yaml"
lines = open(p, encoding="utf-8").read().split("\n")
SDK = '  sdk: ">=3.5.0 <4.0.0"'
done = False
for i, l in enumerate(lines):
    if l.strip() == "environment:" and not l.startswith((" ", "\t")):
        j = i + 1
        while j < len(lines) and (lines[j].startswith((" ", "\t")) or lines[j].strip() == ""):
            if lines[j].strip().startswith("sdk:"):
                lines[j] = SDK
                done = True
                break
            j += 1
        break
if not done:
    lines += ["", "environment:", SDK]
open(p, "w", encoding="utf-8").write("\n".join(lines))

PINNED = [
    "youtube_explode_dart:^3.1.0",
    "just_audio:^0.10.5",
    "audio_service:^0.18.18",
    "share_plus:^10.1.4",
    "qr_flutter:^4.1.0",
    "flutter_local_notifications:^19.4.2",
    "file_picker:^10.3.3",
    "flutter_secure_storage:^9.2.4",
    "flutter_tts:^4.2.3",
    "crypto:^3.0.6",
    "android_intent_plus:^5.3.0",
    # Buzón de flyers por foto: lee el texto del flyer en el teléfono, sin red.
    "google_mlkit_text_recognition:^0.15.0",
]
# Sin versión: pub elige la compatible con las anteriores.
# Versiones fijas (las que compilaron en la 163): así una versión nueva de
# un paquete no rompe la app sin que cambie nada del código.
FREE = [
    "audio_session:0.2.4",
    "rxdart:0.28.0",
    "permission_handler:11.4.0",
    "shared_preferences:2.5.6",
    "path_provider:2.1.6",
    "http:^1.2.0",
    "youtube_player_iframe:6.0.4",
    "webview_flutter:4.14.1",
    "webview_flutter_android:4.14.1",
    "url_launcher:6.3.3",
    "package_info_plus:9.0.1",
    "quick_actions:1.1.1",
    "home_widget:0.10.0",
    "timezone:0.10.1",
    "flutter_volume_controller:2.0.2",
    "record:7.2.0",
    "audio_metadata_reader:1.8.1",
    "speech_to_text:7.5.0",
    "multicast_dns:0.3.3+1",
]

try:
    subprocess.run(["flutter", "pub", "add", *PINNED, *FREE], check=True)
except subprocess.CalledProcessError:
    # Respaldo: si algún pin no resuelve (p. ej. SDK de Flutter más viejo),
    # deja que pub resuelva las últimas versiones compatibles.
    print("Fallo con versiones fijadas; reintentando sin versiones...")
    subprocess.run(
        ["flutter", "pub", "add", *[d.split(":")[0] for d in PINNED], *[d.split(":")[0] for d in FREE]],
        check=True,
    )
