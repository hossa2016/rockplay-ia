package com.rockplayia.rockplay

import android.app.PendingIntent
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.service.quicksettings.TileService

/**
 * Botón de Ajustes rápidos «¿Qué suena?»: abre RockPlay con la hoja de
 * reconocer lista (en un concierto o un bar, sin buscar la app). Grabar
 * sigue pidiendo un toque dentro de la app.
 */
class ListenTile : TileService() {
    override fun onClick() {
        super.onClick()
        val i = Intent(this, MainActivity::class.java)
            .setAction("es.antonborri.home_widget.action.LAUNCH")
            .setData(Uri.parse("rockplay://reconocer"))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        if (Build.VERSION.SDK_INT >= 34) {
            val pi = PendingIntent.getActivity(
                this, 81, i,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            )
            startActivityAndCollapse(pi)
        } else {
            @Suppress("DEPRECATION", "StartActivityAndCollapseDeprecated")
            startActivityAndCollapse(i)
        }
    }
}
