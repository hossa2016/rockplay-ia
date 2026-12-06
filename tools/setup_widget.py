"""Agrega el widget de pantalla de inicio «Seguir escuchando» (home_widget).

Ejecutar en la raíz del proyecto, después de `flutter create` y de
setup_android.py. Idempotente.
"""
import glob
import os
import re
import sys

MAIN = os.path.join("android", "app", "src", "main")
MANIFEST = os.path.join(MAIN, "AndroidManifest.xml")
if not os.path.exists(MANIFEST):
    sys.exit(f"No existe {MANIFEST}")

# Paquete: el de MainActivity.kt que generó flutter create.
acts = glob.glob(os.path.join(MAIN, "kotlin", "**", "MainActivity.kt"), recursive=True)
if not acts:
    sys.exit("No encontré MainActivity.kt")
src = open(acts[0], encoding="utf-8").read()
pkg = re.search(r"^package\s+([\w.]+)", src, re.M).group(1)
kdir = os.path.dirname(acts[0])

KT = f'''package {pkg}

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/** Widget «Seguir escuchando»: muestra lo último que sonó y abre la app. */
class NowPlayingWidget : HomeWidgetProvider() {{
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences
    ) {{
        for (id in appWidgetIds) {{
            val views = RemoteViews(context.packageName, R.layout.now_playing_widget)
            views.setTextViewText(
                R.id.np_title,
                widgetData.getString("np_title", null) ?: "Tu mix te espera"
            )
            views.setTextViewText(
                R.id.np_artist,
                widgetData.getString("np_artist", null)
                    ?: ("Toca para abrir " + (widgetData.getString("np_brand", null) ?: "RockPlay IA"))
            )
            // Play o pausa según lo que esté pasando (ícono, título y lo que
            // lee TalkBack).
            val playing = widgetData.getBoolean("np_playing", false)
            views.setImageViewResource(
                R.id.np_play,
                if (playing) R.drawable.np_ic_pause else R.drawable.np_ic_play
            )
            views.setContentDescription(R.id.np_play, if (playing) "Pausar" else "Reproducir")
            views.setTextViewText(R.id.np_label, if (playing) "SONANDO" else "SEGUIR ESCUCHANDO")
            // Portada pequeña (archivo que deja la app); si no hay, el ícono.
            val cover = widgetData.getString("np_cover", null)
            var shown = false
            if (!cover.isNullOrEmpty()) {{
                try {{
                    val o = android.graphics.BitmapFactory.Options()
                    o.inSampleSize = 4
                    val bmp = android.graphics.BitmapFactory.decodeFile(cover, o)
                    if (bmp != null) {{
                        views.setImageViewBitmap(R.id.np_cover, bmp)
                        shown = true
                    }}
                }} catch (e: Exception) {{}}
            }}
            if (!shown) views.setImageViewResource(R.id.np_cover, R.mipmap.ic_launcher)
            fun open(uri: String?) = HomeWidgetLaunchIntent.getActivity(
                context,
                MainActivity::class.java,
                if (uri == null) null else android.net.Uri.parse(uri)
            )
            views.setOnClickPendingIntent(R.id.np_root, open(null))
            // Botones: Tu mix, la última emisora y reconocer canción.
            views.setOnClickPendingIntent(R.id.np_mix, open("rockplay://mix"))
            views.setOnClickPendingIntent(R.id.np_radio, open("rockplay://radio"))
            views.setOnClickPendingIntent(R.id.np_listen, open("rockplay://reconocer"))
            // Pausa y siguiente sin abrir la app (botones multimedia).
            fun media(code: Int, req: Int): android.app.PendingIntent {{
                val i = android.content.Intent(android.content.Intent.ACTION_MEDIA_BUTTON)
                    .setClassName(context, "com.ryanheise.audioservice.MediaButtonReceiver")
                    .putExtra(
                        android.content.Intent.EXTRA_KEY_EVENT,
                        android.view.KeyEvent(android.view.KeyEvent.ACTION_DOWN, code)
                    )
                return android.app.PendingIntent.getBroadcast(
                    context, req, i,
                    android.app.PendingIntent.FLAG_IMMUTABLE or
                        android.app.PendingIntent.FLAG_UPDATE_CURRENT
                )
            }}
            views.setOnClickPendingIntent(
                R.id.np_play, media(android.view.KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE, 71))
            views.setOnClickPendingIntent(
                R.id.np_next, media(android.view.KeyEvent.KEYCODE_MEDIA_NEXT, 72))
            appWidgetManager.updateAppWidget(id, views)
        }}
    }}
}}
'''
open(os.path.join(kdir, "NowPlayingWidget.kt"), "w", encoding="utf-8").write(KT)

os.makedirs(os.path.join(MAIN, "res", "layout"), exist_ok=True)
os.makedirs(os.path.join(MAIN, "res", "xml"), exist_ok=True)
os.makedirs(os.path.join(MAIN, "res", "drawable"), exist_ok=True)

open(os.path.join(MAIN, "res", "drawable", "np_widget_bg.xml"), "w", encoding="utf-8").write(
    '''<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <gradient android:angle="0" android:startColor="#FF5A0F0D" android:endColor="#FF14141A" />
    <corners android:radius="24dp" />
    <stroke android:width="1dp" android:color="#33FFB02E" />
</shape>
''')

# Íconos de verdad (antes emojis de colores) y botones redondeados.
def _vec(name, path):
    open(os.path.join(MAIN, "res", "drawable", name), "w", encoding="utf-8").write(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<vector xmlns:android="http://schemas.android.com/apk/res/android" '
        'android:width="24dp" android:height="24dp" android:viewportWidth="24" '
        'android:viewportHeight="24">\n'
        f'    <path android:fillColor="#FFF4F4F6" android:pathData="{path}" />\n'
        '</vector>\n')

_vec("np_ic_play.xml", "M8,5v14l11,-7z")
_vec("np_ic_pause.xml", "M6,19h4L10,5L6,5v14zM14,5v14h4L18,5h-4z")
_vec("np_ic_next.xml", "M6,18l8.5,-6L6,6v12zM16,6v12h2L18,6h-2z")
open(os.path.join(MAIN, "res", "drawable", "np_btn_bg.xml"), "w", encoding="utf-8").write(
    '''<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <solid android:color="#26FFFFFF" />
    <corners android:radius="14dp" />
</shape>
''')

open(os.path.join(MAIN, "res", "layout", "now_playing_widget.xml"), "w", encoding="utf-8").write(
    '''<?xml version="1.0" encoding="utf-8"?>
<LinearLayout xmlns:android="http://schemas.android.com/apk/res/android"
    android:id="@+id/np_root"
    android:layout_width="match_parent"
    android:layout_height="match_parent"
    android:background="@drawable/np_widget_bg"
    android:orientation="vertical"
    android:gravity="center_vertical"
    android:padding="16dp">

    <TextView
        android:id="@+id/np_label"
        android:layout_width="wrap_content"
        android:layout_height="wrap_content"
        android:text="SEGUIR ESCUCHANDO"
        android:textColor="#FFFFB02E"
        android:textSize="11sp"
        android:textStyle="bold"
        android:letterSpacing="0.15" />

    <LinearLayout
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:gravity="center_vertical"
        android:orientation="horizontal">

    <ImageView
        android:id="@+id/np_cover"
        android:layout_width="48dp"
        android:layout_height="48dp"
        android:layout_marginEnd="10dp"
        android:scaleType="centerCrop"
        android:contentDescription="Portada"
        android:src="@mipmap/ic_launcher" />

    <LinearLayout
        android:layout_width="0dp"
        android:layout_height="wrap_content"
        android:layout_weight="1"
        android:orientation="vertical">

    <TextView
        android:id="@+id/np_title"
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:layout_marginTop="4dp"
        android:ellipsize="end"
        android:maxLines="1"
        android:text="Tu mix te espera"
        android:textColor="#FFF4F4F6"
        android:textSize="17sp"
        android:textStyle="bold" />

    <TextView
        android:id="@+id/np_artist"
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:ellipsize="end"
        android:maxLines="1"
        android:text="Toca para abrir RockPlay IA"
        android:textColor="#FFA6A6B2"
        android:textSize="13sp" />
    </LinearLayout>

        <ImageView
            android:id="@+id/np_play"
            android:layout_width="48dp"
            android:layout_height="48dp"
            android:padding="10dp"
            android:contentDescription="Reproducir o pausar"
            android:src="@drawable/np_ic_play" />

        <ImageView
            android:id="@+id/np_next"
            android:layout_width="48dp"
            android:layout_height="48dp"
            android:padding="10dp"
            android:contentDescription="Siguiente"
            android:src="@drawable/np_ic_next" />
    </LinearLayout>

    <LinearLayout
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:layout_marginTop="10dp"
        android:orientation="horizontal">

        <TextView
            android:id="@+id/np_mix"
            android:layout_width="0dp"
            android:layout_height="48dp"
            android:layout_weight="1"
            android:gravity="center"
            android:background="@drawable/np_btn_bg"
            android:text="Tu mix"
            android:textColor="#FFF4F4F6"
            android:textSize="13sp"
            android:textStyle="bold" />

        <TextView
            android:id="@+id/np_radio"
            android:layout_width="0dp"
            android:layout_height="48dp"
            android:layout_weight="1"
            android:layout_marginStart="6dp"
            android:gravity="center"
            android:background="@drawable/np_btn_bg"
            android:text="Radio"
            android:textColor="#FFF4F4F6"
            android:textSize="13sp"
            android:textStyle="bold" />

        <TextView
            android:id="@+id/np_listen"
            android:layout_width="0dp"
            android:layout_height="48dp"
            android:layout_weight="1"
            android:layout_marginStart="6dp"
            android:gravity="center"
            android:background="@drawable/np_btn_bg"
            android:text="¿Qué suena?"
            android:textColor="#FFFFB02E"
            android:textSize="13sp"
            android:textStyle="bold" />
    </LinearLayout>
</LinearLayout>
''')

open(os.path.join(MAIN, "res", "xml", "now_playing_widget_info.xml"), "w", encoding="utf-8").write(
    '''<?xml version="1.0" encoding="utf-8"?>
<appwidget-provider xmlns:android="http://schemas.android.com/apk/res/android"
    android:initialLayout="@layout/now_playing_widget"
    android:minWidth="250dp"
    android:minHeight="140dp"
    android:targetCellWidth="4"
    android:targetCellHeight="2"
    android:resizeMode="horizontal"
    android:updatePeriodMillis="0"
    android:widgetCategory="home_screen" />
''')

m = open(MANIFEST, encoding="utf-8").read()
if "NowPlayingWidget" not in m:
    rec = '''
        <receiver
            android:name=".NowPlayingWidget"
            android:exported="true"
            android:label="Seguir escuchando">
            <intent-filter>
                <action android:name="android.appwidget.action.APPWIDGET_UPDATE" />
            </intent-filter>
            <meta-data
                android:name="android.appwidget.provider"
                android:resource="@xml/now_playing_widget_info" />
        </receiver>
'''
    m = m.replace("</application>", rec + "    </application>", 1)
    open(MANIFEST, "w", encoding="utf-8").write(m)
# Los botones del widget abren la app con un enlace (rockplay://…).
m = open(MANIFEST, encoding="utf-8").read()
if "es.antonborri.home_widget.action.LAUNCH" not in m:
    i = m.index('android:name=".MainActivity"')
    j = m.index("</activity>", i)
    m = m[:j] + '''    <intent-filter>
                <action android:name="es.antonborri.home_widget.action.LAUNCH" />
            </intent-filter>
        ''' + m[j:]
    open(MANIFEST, "w", encoding="utf-8").write(m)
print(f"Widget agregado en {pkg}")
