package com.rockplayia.rockplay

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/** Widget «Seguir escuchando»: muestra lo último que sonó y abre la app. */
class NowPlayingWidget : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences
    ) {
        for (id in appWidgetIds) {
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
            if (!cover.isNullOrEmpty()) {
                try {
                    val o = android.graphics.BitmapFactory.Options()
                    o.inSampleSize = 4
                    val bmp = android.graphics.BitmapFactory.decodeFile(cover, o)
                    if (bmp != null) {
                        views.setImageViewBitmap(R.id.np_cover, bmp)
                        shown = true
                    }
                } catch (e: Exception) {}
            }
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
            fun media(code: Int, req: Int): android.app.PendingIntent {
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
            }
            views.setOnClickPendingIntent(
                R.id.np_play, media(android.view.KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE, 71))
            views.setOnClickPendingIntent(
                R.id.np_next, media(android.view.KeyEvent.KEYCODE_MEDIA_NEXT, 72))
            views.setOnClickPendingIntent(
                R.id.np_prev, media(android.view.KeyEvent.KEYCODE_MEDIA_PREVIOUS, 73))
            appWidgetManager.updateAppWidget(id, views)
        }
    }
}
