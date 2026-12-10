package com.rockplayia.rockplay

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
 * Graba lo que suena en la app (Android 10+) en archivos AAC (.m4a).
 * Una sesión (un permiso) puede guardar varias canciones: [rotate] cierra
 * el archivo actual y abre otro sin volver a pedir permiso.
 */
class CaptureService : Service() {
    companion object {
        var onStarted: ((Boolean) -> Unit)? = null
        @Volatile private var instance: CaptureService? = null
        private val main = Handler(Looper.getMainLooper())

        fun active(): Boolean = instance != null

        /** Termina la sesión. keep=false borra el archivo en curso. */
        fun stop(keep: Boolean, done: (Long) -> Unit) {
            val s = instance ?: return done(-1)
            s.finishAll(keep, done)
        }

        /** Cierra el archivo actual (lo guarda o lo borra) y sigue en [newPath]. */
        fun rotate(newPath: String, keep: Boolean, done: (Long) -> Unit) {
            val s = instance ?: return done(-1)
            s.rotateTo(newPath, keep, done)
        }

        fun setPaused(p: Boolean) {
            instance?.paused = p
        }
    }

    /** Un archivo: codificador AAC + contenedor MP4. */
    private class Segment(val path: String, val rate: Int) {
        private val codec: MediaCodec = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_AUDIO_AAC)
        private val muxer = MediaMuxer(path, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        private val info = MediaCodec.BufferInfo()
        private var track = -1
        private var started = false
        private var frames = 0L
        var bytes = 0L
        var failed = false

        init {
            val mf = MediaFormat.createAudioFormat(MediaFormat.MIMETYPE_AUDIO_AAC, rate, 2)
            mf.setInteger(MediaFormat.KEY_AAC_PROFILE, MediaCodecInfo.CodecProfileLevel.AACObjectLC)
            mf.setInteger(MediaFormat.KEY_BIT_RATE, 192000)
            mf.setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, 16384)
            codec.configure(mf, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            codec.start()
        }

        fun feed(buf: ByteArray, n: Int) {
            if (failed) return
            try {
                var off = 0
                while (off < n) {
                    val idx = codec.dequeueInputBuffer(10000)
                    if (idx < 0) {
                        drain(false)
                        continue
                    }
                    val ib = codec.getInputBuffer(idx)!!
                    ib.clear()
                    val len = minOf(n - off, ib.remaining())
                    ib.put(buf, off, len)
                    codec.queueInputBuffer(idx, 0, len, frames * 1_000_000L / rate, 0)
                    frames += (len / 4).toLong()
                    off += len
                    drain(false)
                }
            } catch (e: Throwable) {
                failed = true
            }
        }

        private fun drain(toEnd: Boolean) {
            while (true) {
                val out = codec.dequeueOutputBuffer(info, if (toEnd) 10000 else 0)
                if (out == MediaCodec.INFO_TRY_AGAIN_LATER) {
                    if (toEnd) continue else return
                }
                if (out == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                    track = muxer.addTrack(codec.outputFormat)
                    muxer.start()
                    started = true
                    continue
                }
                if (out < 0) continue
                val ob = codec.getOutputBuffer(out)!!
                if (info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG != 0) info.size = 0
                if (info.size > 0 && started) {
                    ob.position(info.offset)
                    ob.limit(info.offset + info.size)
                    muxer.writeSampleData(track, ob, info)
                    bytes += info.size
                }
                codec.releaseOutputBuffer(out, false)
                if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) return
            }
        }

        /** Cierra el archivo. Devuelve bytes (o -1 si falló). */
        fun close(keep: Boolean): Long {
            var result = bytes
            try {
                if (!failed) {
                    var idx = -1
                    var tries = 0
                    while (idx < 0 && tries++ < 50) idx = codec.dequeueInputBuffer(10000)
                    if (idx >= 0) {
                        codec.queueInputBuffer(idx, 0, 0, frames * 1_000_000L / rate,
                            MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                        drain(true)
                    }
                }
            } catch (_: Throwable) {
                result = -1
            }
            try {
                codec.stop()
                codec.release()
            } catch (_: Throwable) {}
            try {
                if (started) muxer.stop()
                muxer.release()
            } catch (_: Throwable) {
                result = -1
            }
            if (failed) result = -1
            if (!keep || result <= 0) {
                try {
                    File(path).delete()
                } catch (_: Throwable) {}
            }
            return if (keep) result else 0
        }
    }

    private var projection: MediaProjection? = null
    private var record: AudioRecord? = null
    private var reader: Thread? = null
    @Volatile private var running = false
    @Volatile var paused = false
    private val lock = Object()
    private var seg: Segment? = null
    private val rate = 44100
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
        if (!ok) cleanup()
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
            .setContentText("Guardando canciones para escucharlas sin internet")
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setOngoing(true)
            .build()
        startForeground(7101, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION)
        instance = this
        val path = intent.getStringExtra("path") ?: return false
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
        mp.registerCallback(object : MediaProjection.Callback() {
            override fun onStop() {
                // El usuario detuvo el permiso desde Android.
                main.post { finishAll(false) { } }
            }
        }, main)
        val cfg = AudioPlaybackCaptureConfiguration.Builder(mp)
            .addMatchingUsage(AudioAttributes.USAGE_MEDIA)
            .addMatchingUsage(AudioAttributes.USAGE_UNKNOWN)
            .addMatchingUsage(AudioAttributes.USAGE_GAME)
            // Solo el audio de RockPlay (el video de YouTube suena dentro de
            // la app): ni notificaciones ni música de otras apps.
            .addMatchingUid(android.os.Process.myUid())
            .build()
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
        synchronized(lock) { seg = Segment(path, rate) }
        running = true
        rec.startRecording()
        reader = Thread {
            val buf = ByteArray(8192)
            while (running) {
                val n = rec.read(buf, 0, buf.size)
                if (n <= 0) continue
                if (paused) continue
                synchronized(lock) { seg?.feed(buf, n) }
            }
        }.also { it.start() }
        return true
    }

    fun rotateTo(newPath: String, keep: Boolean, done: (Long) -> Unit) {
        Thread {
            val old: Segment?
            synchronized(lock) {
                old = seg
                seg = try {
                    Segment(newPath, rate)
                } catch (_: Throwable) {
                    null
                }
            }
            val b = old?.close(keep) ?: -1
            main.post { done(b) }
        }.start()
    }

    fun finishAll(keep: Boolean, done: (Long) -> Unit) {
        if (finishing) return done(-1)
        finishing = true
        Thread {
            running = false
            try {
                reader?.join(3000)
            } catch (_: Throwable) {}
            val old: Segment?
            synchronized(lock) {
                old = seg
                seg = null
            }
            val b = old?.close(keep) ?: -1
            main.post {
                cleanup()
                done(b)
            }
        }.start()
    }

    private fun cleanup() {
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
        instance = null
        try {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } catch (_: Throwable) {}
        stopSelf()
    }
}
