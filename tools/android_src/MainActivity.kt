package __PKG__

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.media.projection.MediaProjectionManager
import android.os.Build
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** Actividad principal: la de audio_service + canal para «grabar mientras suena». */
class MainActivity : AudioServiceActivity() {
    private var pending: MethodChannel.Result? = null
    private var pendingPath: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "rockplay/capture")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "supported" -> result.success(Build.VERSION.SDK_INT >= 29)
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
    }
}
