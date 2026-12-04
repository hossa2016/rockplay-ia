package __PKG__

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioPlaybackCaptureConfiguration
import android.media.AudioRecord
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaFormat
import android.media.MediaMuxer
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import java.io.File

/**
 * Graba lo que suena en la app (Android 10+) y lo guarda en AAC (.m4a).
 * Necesita el permiso de «grabar pantalla/audio» que Android pide cada vez.
 */
class CaptureService : Service() {
    companion object {
        var onStarted: ((Boolean) -> Unit)? = null
        @Volatile private var instance: CaptureService? = null

        fun stop(done: (Long) -> Unit) {
            val s = instance
            if (s == null) {
                done(-1)
                return
            }
            s.finish(true, done)
        }

        fun cancel() {
            instance?.finish(false) { }
        }
    }

    private var projection: MediaProjection? = null
    private var record: AudioRecord? = null
    private var worker: Thread? = null
    @Volatile private var running = false
    @Volatile private var bytesOut = 0L
    private var path = ""
    private var finishing = false

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val ok = try {
            intent != null && begin(intent)
        } catch (e: Throwable) {
            false
        }
        onStarted?.invoke(ok)
        onStarted = null
        if (!ok) cleanup(false)
        return START_NOT_STICKY
    }

    @SuppressLint("MissingPermission")
    private fun begin(intent: Intent): Boolean {
        if (Build.VERSION.SDK_INT < 29) return false
        val nm = getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(
            NotificationChannel("capture", "Guardar canciones", NotificationManager.IMPORTANCE_LOW)
        )
        val n = Notification.Builder(this, "capture")
            .setContentTitle("RockPlay IA")
            .setContentText("Guardando la canción para escucharla sin internet…")
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setOngoing(true)
            .build()
        startForeground(7101, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION)
        instance = this
        path = intent.getStringExtra("path") ?: return false
        val code = intent.getIntExtra("code", 0)
        val data: Intent = (if (Build.VERSION.SDK_INT >= 33) {
            intent.getParcelableExtra("data", Intent::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra("data")
        }) ?: return false
        val mpm = getSystemService(MediaProjectionManager::class.java)
        val mp = mpm.getMediaProjection(code, data) ?: return false
        projection = mp
        mp.registerCallback(object : MediaProjection.Callback() {}, Handler(Looper.getMainLooper()))
        val cfg = AudioPlaybackCaptureConfiguration.Builder(mp)
            .addMatchingUsage(AudioAttributes.USAGE_MEDIA)
            .addMatchingUsage(AudioAttributes.USAGE_UNKNOWN)
            .addMatchingUsage(AudioAttributes.USAGE_GAME)
            .build()
        val rate = 44100
        val fmt = AudioFormat.Builder()
            .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
            .setSampleRate(rate)
            .setChannelMask(AudioFormat.CHANNEL_IN_STEREO)
            .build()
        val minBuf = AudioRecord.getMinBufferSize(rate, AudioFormat.CHANNEL_IN_STEREO, AudioFormat.ENCODING_PCM_16BIT)
        val rec = AudioRecord.Builder()
            .setAudioFormat(fmt)
            .setBufferSizeInBytes(maxOf(minBuf * 4, 65536))
            .setAudioPlaybackCaptureConfig(cfg)
            .build()
        if (rec.state != AudioRecord.STATE_INITIALIZED) {
            rec.release()
            return false
        }
        record = rec
        running = true
        rec.startRecording()
        worker = Thread { encodeLoop(rec, rate) }.also { it.start() }
        return true
    }

    private fun encodeLoop(rec: AudioRecord, rate: Int) {
        var codec: MediaCodec? = null
        var muxer: MediaMuxer? = null
        var track = -1
        var muxStarted = false
        var total = 0L
        try {
            val mf = MediaFormat.createAudioFormat(MediaFormat.MIMETYPE_AUDIO_AAC, rate, 2)
            mf.setInteger(MediaFormat.KEY_AAC_PROFILE, MediaCodecInfo.CodecProfileLevel.AACObjectLC)
            mf.setInteger(MediaFormat.KEY_BIT_RATE, 192000)
            mf.setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, 16384)
            val c = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_AUDIO_AAC)
            codec = c
            c.configure(mf, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            c.start()
            val m = MediaMuxer(path, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            muxer = m
            val buf = ByteArray(8192)
            val info = MediaCodec.BufferInfo()
            var eosSent = false
            var done = false
            var frames = 0L
            while (!done) {
                if (!eosSent) {
                    val inIdx = c.dequeueInputBuffer(10000)
                    if (inIdx >= 0) {
                        val ib = c.getInputBuffer(inIdx)!!
                        ib.clear()
                        val want = minOf(buf.size, ib.remaining())
                        val n = if (running) rec.read(buf, 0, want) else -1
                        val pts = frames * 1_000_000L / rate
                        if (n < 0) {
                            c.queueInputBuffer(inIdx, 0, 0, pts, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                            eosSent = true
                        } else {
                            ib.put(buf, 0, n)
                            c.queueInputBuffer(inIdx, 0, n, pts, 0)
                            frames += (n / 4).toLong()
                        }
                    }
                }
                var outIdx = c.dequeueOutputBuffer(info, 10000)
                while (outIdx != MediaCodec.INFO_TRY_AGAIN_LATER) {
                    if (outIdx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                        track = m.addTrack(c.outputFormat)
                        m.start()
                        muxStarted = true
                    } else if (outIdx >= 0) {
                        val ob = c.getOutputBuffer(outIdx)!!
                        if (info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG != 0) info.size = 0
                        if (info.size > 0 && muxStarted) {
                            ob.position(info.offset)
                            ob.limit(info.offset + info.size)
                            m.writeSampleData(track, ob, info)
                            total += info.size
                        }
                        c.releaseOutputBuffer(outIdx, false)
                        if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) {
                            done = true
                            break
                        }
                    }
                    outIdx = c.dequeueOutputBuffer(info, 0)
                }
            }
        } catch (e: Throwable) {
            total = -1
        }
        try {
            codec?.stop()
            codec?.release()
        } catch (_: Throwable) {}
        try {
            if (muxStarted) muxer?.stop()
            muxer?.release()
        } catch (_: Throwable) {
            total = -1
        }
        bytesOut = total
    }

    fun finish(keep: Boolean, done: (Long) -> Unit) {
        if (finishing) return
        finishing = true
        Thread {
            running = false
            try {
                worker?.join(8000)
            } catch (_: Throwable) {}
            val bytes = bytesOut
            Handler(Looper.getMainLooper()).post {
                cleanup(keep && bytes > 0)
                done(if (keep) bytes else 0)
            }
        }.start()
    }

    private fun cleanup(keepFile: Boolean) {
        running = false
        try {
            record?.stop()
        } catch (_: Throwable) {}
        try {
            record?.release()
        } catch (_: Throwable) {}
        record = null
        try {
            projection?.stop()
        } catch (_: Throwable) {}
        projection = null
        if (!keepFile && path.isNotEmpty()) {
            try {
                File(path).delete()
            } catch (_: Throwable) {}
        }
        instance = null
        try {
            if (Build.VERSION.SDK_INT >= 24) stopForeground(STOP_FOREGROUND_REMOVE)
        } catch (_: Throwable) {}
        stopSelf()
    }
}
