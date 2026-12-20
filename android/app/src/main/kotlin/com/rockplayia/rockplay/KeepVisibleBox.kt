package com.rockplayia.rockplay

import android.content.Context
import android.view.View
import android.widget.FrameLayout

/**
 * Caja alrededor del WebView del video de YouTube.
 *
 * Al apagar la pantalla, Android le avisa a la ventana que dejó de verse y
 * el WebView (Chromium) pausa el video y lo vuelve a cargar al recibir de
 * nuevo «visible»: eso era el corte de 1–2 s (visto con el diagnóstico del
 * corte: aviso de oculta → pause a los 3 ms → play → ~0,5 s cargando).
 *
 * Mientras [keep] es true (hay un video que debe sonar), la caja le pasa
 * siempre «visible» al WebView: el aviso de ocultar no le llega y el video
 * no se detiene. Con la música en pausa le pasa el valor real, para que
 * Chromium deje de dibujar y no gaste batería.
 */
class KeepVisibleBox(context: Context) : FrameLayout(context) {
    var keep = true
    var onBlocked: ((Int) -> Unit)? = null

    override fun dispatchWindowVisibilityChanged(visibility: Int) {
        if (keep && visibility != View.VISIBLE) {
            onBlocked?.invoke(visibility)
            super.dispatchWindowVisibilityChanged(View.VISIBLE)
        } else {
            super.dispatchWindowVisibilityChanged(visibility)
        }
    }
}
