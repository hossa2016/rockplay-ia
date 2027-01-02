package com.rockplayia.rockplay

import android.app.Activity
import android.content.Context
import android.content.BroadcastReceiver
import android.content.Intent
import android.content.IntentFilter
import android.media.projection.MediaProjectionManager
import android.os.Build
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugins.webviewflutter.WebViewFlutterAndroidExternalApi
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature

/** Actividad principal: la de audio_service + canal para «grabar mientras suena». */
class MainActivity : AudioServiceActivity() {
    private var pending: MethodChannel.Result? = null
    private var pendingPath: String? = null
    private var mcLock: android.net.wifi.WifiManager.MulticastLock? = null
    /** WebView del video de YouTube (lo registra «keepVisible»). */
    private var videoView: java.lang.ref.WeakReference<android.webkit.WebView>? = null
    private val ui = android.os.Handler(android.os.Looper.getMainLooper())
    private var sharedText: String? = null

    // Estilo Cristal: inclinación del teléfono para el brillo del vidrio.
    private var tiltSink: EventChannel.EventSink? = null
    private var tiltListener: android.hardware.SensorEventListener? = null
    private var lastTilt = 0L

    private fun startTilt(sink: EventChannel.EventSink) {
        stopTilt()
        val sm = getSystemService(Context.SENSOR_SERVICE) as android.hardware.SensorManager
        val s = sm.getDefaultSensor(android.hardware.Sensor.TYPE_GRAVITY)
            ?: sm.getDefaultSensor(android.hardware.Sensor.TYPE_ACCELEROMETER)
        if (s == null) {
            sink.endOfStream()
            return
        }
        tiltSink = sink
        val l = object : android.hardware.SensorEventListener {
            override fun onSensorChanged(e: android.hardware.SensorEvent) {
                // Unas 15 lecturas por segundo bastan para un brillo suave.
                val now = android.os.SystemClock.uptimeMillis()
                if (now - lastTilt < 66) return
                lastTilt = now
                // Inclinar a la derecha: positivo (-1 a 1).
                val x = (-e.values[0] / 9.81f).coerceIn(-1f, 1f)
                tiltSink?.success(x.toDouble())
            }
            override fun onAccuracyChanged(s: android.hardware.Sensor?, a: Int) {}
        }
        tiltListener = l
        sm.registerListener(l, s, android.hardware.SensorManager.SENSOR_DELAY_UI)
    }

    private fun stopTilt() {
        tiltListener?.let {
            (getSystemService(Context.SENSOR_SERVICE) as android.hardware.SensorManager)
                .unregisterListener(it)
        }
        tiltListener = null
        tiltSink = null
    }

    private fun takeShare(i: Intent?) {
        if (i == null) return
        // Abierta desde «Recientes»: Android repite el intent viejo.
        if (i.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return
        if (i.action == Intent.ACTION_SEND && i.type?.startsWith("text/") == true) {
            val t = i.getStringExtra(Intent.EXTRA_TEXT)
            if (!t.isNullOrBlank()) sharedText = t.take(60000) // listas «rpl1.» largas
            // Se consume: al girar la pantalla no se vuelve a ofrecer.
            i.action = Intent.ACTION_MAIN
            i.removeExtra(Intent.EXTRA_TEXT)
        }
    }

    /**
     * Mostrarse sobre la pantalla de bloqueo solo cuando suena una alarma
     * (antes estaba fijo en el manifiesto: con el teléfono bloqueado se
     * podía usar toda la app, también «Compartir mis claves»).
     */
    private fun overLock(on: Boolean) {
        if (Build.VERSION.SDK_INT >= 27) {
            setShowWhenLocked(on)
            setTurnScreenOn(on)
        } else {
            @Suppress("DEPRECATION")
            val f = android.view.WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                android.view.WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
            if (on) window.addFlags(f) else window.clearFlags(f)
        }
    }

    /**
     * Abierta desde el aviso de una ALARMA (su payload es el id numérico).
     * Los avisos de conciertos o lanzamientos no cuentan: antes dejaban la
     * app usable sobre la pantalla de bloqueo.
     */
    private fun fromNotification(i: Intent?): Boolean {
        if (i?.action != "SELECT_NOTIFICATION") return false
        val p = i.getStringExtra("payload") ?: return false
        return p.isNotEmpty() && p.all { it.isDigit() }
    }

    // ---- Diagnóstico del corte (apagado por defecto; ver CutDiag en Flutter).
    // Guarda «milisegundos|texto» y Flutter lo trae cada 2 s.
    @Volatile private var diagOn = false
    private val diagBuf = ArrayList<String>()

    private fun diag(msg: String) {
        if (!diagOn) return
        synchronized(diagBuf) {
            diagBuf.add("${System.currentTimeMillis()}|$msg")
            if (diagBuf.size > 300) diagBuf.removeAt(0)
        }
    }

    /** La página de YouTube cuenta lo que le pasa (solo texto corto). */
    private inner class DiagJs {
        @android.webkit.JavascriptInterface
        fun log(m: String) = diag("youtube: " + m.take(120))
    }

    private val screenReceiver = object : BroadcastReceiver() {
        override fun onReceive(c: Context?, i: Intent?) {
            when (i?.action) {
                Intent.ACTION_SCREEN_OFF -> diag("android: pantalla apagada")
                Intent.ACTION_SCREEN_ON -> diag("android: pantalla encendida")
            }
        }
    }

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        if (fromNotification(intent)) overLock(true)
        super.onCreate(savedInstanceState)
        try {
            val f = IntentFilter().apply {
                addAction(Intent.ACTION_SCREEN_OFF)
                addAction(Intent.ACTION_SCREEN_ON)
            }
            if (Build.VERSION.SDK_INT >= 33) {
                registerReceiver(screenReceiver, f, Context.RECEIVER_NOT_EXPORTED)
            } else {
                @Suppress("UnspecifiedRegisterReceiverFlag")
                registerReceiver(screenReceiver, f)
            }
        } catch (e: Exception) {}
        // Recreada (rotación, cambio de tema): el intent ya se usó.
        if (savedInstanceState == null) takeShare(intent)
    }

    /**
     * Al salir de la app o apagar la pantalla, Android avisa a la ventana que
     * dejó de verse y el WebView pausa el video. Se le vuelve a decir que
     * está visible (varias veces, porque el aviso de Android llega un poco
     * después de onStop) para que el video siga sonando.
     */
    /** La caja que protege el video (ver KeepVisibleBox). */
    private var box: java.lang.ref.WeakReference<KeepVisibleBox>? = null

    /**
     * Mete el WebView del video dentro de una KeepVisibleBox, en el mismo
     * lugar y tamaño. Se intenta hasta que el WebView ya tenga padre (al
     * crearse todavía no lo tiene). Se hace al abrir el reproductor, antes
     * de que suene, así el cambio no corta nada.
     */
    private fun protectVideo(tries: Int = 0) {
        val wv = videoView?.get() ?: return
        val parent = wv.parent as? android.view.ViewGroup
        if (parent is KeepVisibleBox) return
        if (parent == null) {
            if (tries < 20) ui.postDelayed({ protectVideo(tries + 1) }, 250)
            return
        }
        try {
            val i = parent.indexOfChild(wv)
            val lp = wv.layoutParams
            parent.removeView(wv)
            val b = KeepVisibleBox(this)
            b.keep = videoWanted
            b.onBlocked = { v -> diag("android: quiso ocultar el video (${if (v == android.view.View.GONE) "gone" else "invisible"}); la caja lo evitó") }
            b.addView(wv, android.widget.FrameLayout.LayoutParams(
                android.view.ViewGroup.LayoutParams.MATCH_PARENT,
                android.view.ViewGroup.LayoutParams.MATCH_PARENT))
            parent.addView(b, i, lp)
            box = java.lang.ref.WeakReference(b)
            diag("android: video dentro de la caja protectora")
        } catch (e: Exception) {
            diag("android: no se pudo poner la caja: ${e.javaClass.simpleName}")
        }
    }

    private fun keepVideoShown() {
        diag("android: se le repite al video que está visible")
        for (ms in longArrayOf(0, 250, 1000, 2500)) {
            ui.postDelayed({
                try {
                    videoView?.get()?.dispatchWindowVisibilityChanged(android.view.View.VISIBLE)
                } catch (e: Exception) {}
            }, ms)
        }
    }

    /** Mientras la app no está a la vista, Android vuelve a ocultar la
     *  ventana cada tanto: se repite el aviso cada segundo. */
    private var stopped = false
    /** Flutter avisa si hay un video que debe sonar (en pausa, radio o MP3
     *  no hace falta despertar cada segundo). Por defecto, sí. */
    private var videoWanted = true
    private val reshowLoop = object : Runnable {
        override fun run() {
            if (!stopped || !videoWanted) return
            try {
                videoView?.get()?.dispatchWindowVisibilityChanged(android.view.View.VISIBLE)
            } catch (e: Exception) {}
            ui.postDelayed(this, 1000)
        }
    }

    override fun onPause() {
        super.onPause()
        diag("android: onPause")
        keepVideoShown()
    }

    override fun onResume() {
        super.onResume()
        diag("android: onResume")
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        diag("android: la ventana ${if (hasFocus) "recibe" else "pierde"} el foco")
    }

    override fun onDestroy() {
        try { unregisterReceiver(screenReceiver) } catch (e: Exception) {}
        super.onDestroy()
    }

    override fun onStop() {
        super.onStop()
        diag("android: onStop")
        keepVideoShown()
        stopped = true
        ui.removeCallbacks(reshowLoop)
        ui.postDelayed(reshowLoop, 1000)
    }

    override fun onStart() {
        super.onStart()
        diag("android: onStart")
        stopped = false
        ui.removeCallbacks(reshowLoop)
    }

    override fun onNewIntent(intent: Intent) {
        if (fromNotification(intent)) overLock(true)
        super.onNewIntent(intent)
        setIntent(intent)
        takeShare(intent)
    }

    // Red: avisa a la app cuando se va o vuelve internet (para esperar en
    // vez de saltar canciones, y reintentar al volver).
    private var netCb: android.net.ConnectivityManager.NetworkCallback? = null
    private var confirmPending: MethodChannel.Result? = null

    private fun startNet(sink: EventChannel.EventSink) {
        stopNet()
        val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as android.net.ConnectivityManager
        val main = android.os.Handler(mainLooper)
        fun online(): Boolean {
            val caps = cm.getNetworkCapabilities(cm.activeNetwork) ?: return false
            return caps.hasCapability(android.net.NetworkCapabilities.NET_CAPABILITY_INTERNET)
        }
        sink.success(online())
        val cb = object : android.net.ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: android.net.Network) {
                main.post { sink.success(true) }
            }
            override fun onLost(network: android.net.Network) {
                // Puede quedar otra red (de Wi-Fi a datos): se pregunta.
                main.postDelayed({ sink.success(online()) }, 800)
            }
        }
        netCb = cb
        try {
            cm.registerDefaultNetworkCallback(cb)
        } catch (e: Exception) {
            netCb = null
        }
    }

    private fun stopNet() {
        netCb?.let {
            try {
                (getSystemService(Context.CONNECTIVITY_SERVICE) as android.net.ConnectivityManager)
                    .unregisterNetworkCallback(it)
            } catch (e: Exception) {}
        }
        netCb = null
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "rockplay/net")
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(args: Any?, sink: EventChannel.EventSink) = startNet(sink)
                override fun onCancel(args: Any?) = stopNet()
            })
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "rockplay/tilt")
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(args: Any?, sink: EventChannel.EventSink) = startTilt(sink)
                override fun onCancel(args: Any?) = stopTilt()
            })
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "rockplay/capture")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    // Chromecast: sin este «candado» Android tira los
                    // paquetes multicast y no se encuentra el aparato.
                    "multicast" -> {
                        try {
                            val wm = applicationContext.getSystemService(Context.WIFI_SERVICE)
                                as android.net.wifi.WifiManager
                            if (call.argument<Boolean>("on") == true) {
                                if (mcLock == null) {
                                    mcLock = wm.createMulticastLock("rockplay_cast")
                                    mcLock?.setReferenceCounted(false)
                                }
                                mcLock?.acquire()
                            } else {
                                mcLock?.release()
                            }
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }
                    "supported" -> result.success(Build.VERSION.SDK_INT >= 29)
                    // Ícono de la app: se activa un alias y se apagan los demás.
                    "setIcon" -> {
                        val want = call.argument<String>("name") ?: "Original"
                        if (want !in ICONS) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        try {
                            val pm = packageManager
                            // Primero el nuevo: nunca queda la app sin ícono.
                            pm.setComponentEnabledSetting(
                                android.content.ComponentName(this, "$packageName.Icon$want"),
                                android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
                                android.content.pm.PackageManager.DONT_KILL_APP)
                            for (n in ICONS) if (n != want) pm.setComponentEnabledSetting(
                                android.content.ComponentName(this, "$packageName.Icon$n"),
                                android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                                android.content.pm.PackageManager.DONT_KILL_APP)
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }
                    "getIcon" -> {
                        val pm = packageManager
                        val on = ICONS.firstOrNull { n ->
                            val st = pm.getComponentEnabledSetting(
                                android.content.ComponentName(this, "$packageName.Icon$n"))
                            st == android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_ENABLED ||
                                (st == android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_DEFAULT && n == "Original")
                        }
                        result.success(on ?: "Original")
                    }
                    // Marca del teléfono (guía de Xiaomi: inicio automático).
                    "maker" -> result.success(Build.MANUFACTURER ?: "")
                    // ¿La conexión activa es WiFi (o cable)? Más fiable que
                    // adivinar por el nombre de la interfaz (con el hotspot
                    // encendido «wlan» existe aunque uses datos).
                    "onWifi" -> {
                        try {
                            val cm = getSystemService(android.content.Context.CONNECTIVITY_SERVICE)
                                as android.net.ConnectivityManager
                            if (Build.VERSION.SDK_INT < 23) {
                                result.success(null)
                                return@setMethodCallHandler
                            }
                            val caps = cm.getNetworkCapabilities(cm.activeNetwork)
                            val wifi = caps != null && (
                                caps.hasTransport(android.net.NetworkCapabilities.TRANSPORT_WIFI) ||
                                caps.hasTransport(android.net.NetworkCapabilities.TRANSPORT_ETHERNET)) &&
                                !caps.hasTransport(android.net.NetworkCapabilities.TRANSPORT_CELLULAR)
                            result.success(wifi)
                        } catch (e: Exception) {
                            result.success(null)
                        }
                    }
                    // Buzón de flyers: texto compartido desde otra app.
                    "sharedText" -> {
                        result.success(sharedText)
                        sharedText = null
                    }
                    // Estilo Cristal: en teléfonos de gama baja se apaga el
                    // desenfoque (poca RAM o el sistema lo marca como «low RAM»).
                    // Video de YouTube con la pantalla apagada: YouTube lo pausa
                    // cuando la página «deja de verse». Este script, que corre
                    // al inicio de cada página de YouTube (también en su
                    // iframe), hace que siempre parezca visible.
                    "keepVisible" -> {
                        try {
                            val id = (call.argument<Number>("id"))?.toLong()
                            @Suppress("DEPRECATION")
                            val wv = if (id == null) null
                                else WebViewFlutterAndroidExternalApi.getWebView(flutterEngine, id)
                            if (wv != null) videoView = java.lang.ref.WeakReference(wv)
                            if (wv != null) ui.post { protectVideo() }
                            // Solo anota texto cuando el diagnóstico está encendido.
                            try { wv?.addJavascriptInterface(DiagJs(), "RockDiag") } catch (e: Exception) {}
                            if (wv != null &&
                                WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT)) {
                                WebViewCompat.addDocumentStartJavaScript(wv, KEEP_VISIBLE_JS, YOUTUBE_ORIGINS)
                                result.success(true)
                            } else {
                                result.success(false)
                            }
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }
                    // El video se pausó fuera de la app sin que nadie lo pidiera.
                    "videoWanted" -> {
                        val on = call.argument<Boolean>("on") ?: true
                        val was = videoWanted
                        videoWanted = on
                        box?.get()?.keep = on
                        if (on && !was && stopped) {
                            // Volvió a sonar desde la notificación: de nuevo.
                            keepVideoShown()
                            ui.removeCallbacks(reshowLoop)
                            ui.postDelayed(reshowLoop, 1000)
                        }
                        result.success(true)
                    }
                    "diag" -> {
                        diagOn = call.argument<Boolean>("on") ?: false
                        if (!diagOn) synchronized(diagBuf) { diagBuf.clear() }
                        result.success(true)
                    }
                    "diagEvents" -> {
                        val out = synchronized(diagBuf) { ArrayList(diagBuf).also { diagBuf.clear() } }
                        result.success(out)
                    }
                    "reshowVideo" -> {
                        keepVideoShown()
                        result.success(videoView?.get() != null)
                    }
                    // Flutter: fin de la alarma (o notificación que no era alarma).
                    "overLock" -> {
                        overLock(call.argument<Boolean>("on") ?: false)
                        result.success(true)
                    }
                    // Pantalla con secretos (QR de claves): sin capturas ni
                    // miniatura en Recientes.
                    // Pide el PIN, patrón o huella del teléfono (antes de
                    // compartir las claves). Sin bloqueo configurado: pasa.
                    // Para el informe de reproducción: lo que explica los
                    // cortes en Xiaomi (ahorro, restricción, WebView).
                    "deviceInfo" -> {
                        val pm = getSystemService(Context.POWER_SERVICE) as android.os.PowerManager
                        val am = getSystemService(Context.ACTIVITY_SERVICE) as android.app.ActivityManager
                        fun prop(k: String): String = try {
                            val c = Class.forName("android.os.SystemProperties")
                            c.getMethod("get", String::class.java).invoke(null, k) as String
                        } catch (e: Exception) { "" }
                        val rom = prop("ro.mi.os.version.name").ifEmpty {
                            prop("ro.miui.ui.version.name") }.let { if (it.isEmpty()) "" else "HyperOS/MIUI $it" }
                        val wv = if (android.os.Build.VERSION.SDK_INT >= 26)
                            android.webkit.WebView.getCurrentWebViewPackage()?.let { "${it.packageName} ${it.versionName}" }
                            else null
                        result.success(mapOf(
                            "model" to "${android.os.Build.MANUFACTURER} ${android.os.Build.MODEL}",
                            "rom" to rom,
                            "webview" to (wv ?: "?"),
                            "powerSave" to pm.isPowerSaveMode,
                            "ignoresBattery" to pm.isIgnoringBatteryOptimizations(packageName),
                            "bgRestricted" to (if (android.os.Build.VERSION.SDK_INT >= 28) am.isBackgroundRestricted else false),
                        ))
                    }
                    "confirmDevice" -> {
                        val km = getSystemService(Context.KEYGUARD_SERVICE) as android.app.KeyguardManager
                        if (!km.isDeviceSecure) {
                            result.success(true)
                        } else {
                            @Suppress("DEPRECATION")
                            val i = km.createConfirmDeviceCredentialIntent(
                                "Compartir tus claves", "Confirma que eres tú")
                            if (i == null) {
                                result.success(true)
                            } else {
                                confirmPending = result
                                @Suppress("DEPRECATION")
                                startActivityForResult(i, REQ_CONFIRM)
                            }
                        }
                    }
                    "secure" -> {
                        val f = android.view.WindowManager.LayoutParams.FLAG_SECURE
                        if (call.argument<Boolean>("on") == true) window.addFlags(f)
                        else window.clearFlags(f)
                        result.success(true)
                    }
                    "screenOn" -> {
                        val pm = getSystemService(Context.POWER_SERVICE) as android.os.PowerManager
                        result.success(pm.isInteractive)
                    }
                    "powerSave" -> {
                        val pm = getSystemService(Context.POWER_SERVICE) as android.os.PowerManager
                        result.success(pm.isPowerSaveMode)
                    }
                    "lowEnd" -> {
                        try {
                            val am = getSystemService(Context.ACTIVITY_SERVICE) as android.app.ActivityManager
                            val mi = android.app.ActivityManager.MemoryInfo()
                            am.getMemoryInfo(mi)
                            result.success(am.isLowRamDevice || mi.totalMem < 3500L * 1024 * 1024)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }
                    "start" -> {
                        if (Build.VERSION.SDK_INT < 29) {
                            result.success(false)
                        } else {
                            pending?.success(false)
                            pending = result
                            pendingPath = call.argument<String>("path")
                            val mpm = getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
                            @Suppress("DEPRECATION")
                            startActivityForResult(mpm.createScreenCaptureIntent(), REQ)
                        }
                    }
                    "stop" -> CaptureService.stop(call.argument<Boolean>("keep") ?: true) { bytes ->
                        result.success(bytes)
                    }
                    "rotate" -> CaptureService.rotate(
                        call.argument<String>("path") ?: "",
                        call.argument<Boolean>("keep") ?: false
                    ) { bytes -> result.success(bytes) }
                    "pause" -> {
                        CaptureService.setPaused(call.argument<Boolean>("on") ?: false)
                        result.success(true)
                    }
                    "active" -> result.success(CaptureService.active())
                    else -> result.notImplemented()
                }
            }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQ_CONFIRM) {
            confirmPending?.success(resultCode == Activity.RESULT_OK)
            confirmPending = null
            return
        }
        if (requestCode != REQ) return
        val r = pending ?: return
        pending = null
        if (resultCode != Activity.RESULT_OK || data == null) {
            r.success(false)
            return
        }
        CaptureService.onStarted = { ok -> runOnUiThread { r.success(ok) } }
        val i = Intent(this, CaptureService::class.java).apply {
            putExtra("code", resultCode)
            putExtra("data", data)
            putExtra("path", pendingPath)
        }
        try {
            if (Build.VERSION.SDK_INT >= 26) startForegroundService(i) else startService(i)
        } catch (e: Throwable) {
            CaptureService.onStarted = null
            r.success(false)
        }
    }


    companion object {
        const val REQ = 4711
        const val REQ_CONFIRM = 4712
        private val ICONS = listOf("Original", "Rojo", "Dorado", "Bn", "Cristal")
        // Páginas donde corre KEEP_VISIBLE_JS: solo las del reproductor de
        // YouTube. La página base de youtube_player_iframe es
        // www.youtube-nocookie.com (modo privado, por defecto) y el video va
        // en un iframe de youtube-nocookie.com o youtube.com. Antes era
        // setOf("*"): cualquier página que abriera ese WebView.
        private val YOUTUBE_ORIGINS = setOf(
            "https://www.youtube-nocookie.com",
            "https://youtube-nocookie.com",
            "https://*.youtube-nocookie.com",
            "https://www.youtube.com",
            "https://youtube.com",
            "https://*.youtube.com",
        )
        private const val KEEP_VISIBLE_JS = """
(function(){try{
  var d=document;
  function def(o,k,v){try{Object.defineProperty(o,k,{get:function(){return v},configurable:true});}catch(e){}}
  def(d,'hidden',false); def(d,'webkitHidden',false);
  def(d,'visibilityState','visible'); def(d,'webkitVisibilityState','visible');
  try{d.hasFocus=function(){return true};}catch(e){}
  var L=function(m){try{if(window.RockDiag)window.RockDiag.log(m+(window.top===window?' (página)':' (iframe)'));}catch(e){}};
  var stop=function(e){L('aviso '+e.type+' (bloqueado)');e.stopImmediatePropagation();};
  ['pause','play','playing','waiting','stalled'].forEach(function(t){
    d.addEventListener(t,function(e){if(e.target&&e.target.tagName==='VIDEO')L('video '+t);},true);
  });
  ['visibilitychange','webkitvisibilitychange','pagehide','freeze','blur'].forEach(function(t){
    window.addEventListener(t,stop,true); d.addEventListener(t,stop,true);
  });
}catch(e){}})();
"""
    }
}
