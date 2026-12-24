package id.ai4sdgs.isyara.isyara_app

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.AudioTrack
import android.media.MediaRecorder
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.pow
import kotlin.math.sin
import kotlin.math.tanh

/**
 * FeelSound native audio, background service & haptic bridge:
 * - EventChannel("isyara/audio_stream"): forwards 16 kHz mono PCM16 chunks from IsyaraFeelSoundService
 * - MethodChannel("isyara/audio_control"):
 *   - setConductiveEq(enabled): non-medical 1,000-3,000 Hz vocal peaking biquad EQ (+9 dB @ 2000 Hz)
 *   - getHapticCapabilities / vibrateEffect / vibratePattern / cancelVibration
 *   - startBackgroundService / updateServiceConfig / stopBackgroundService / getServiceState
 *   - canDrawOverlays / requestOverlayPermission / flashScreenOverlay
 */
class IsyaraAudioBridge(private val context: Context) :
    EventChannel.StreamHandler, MethodChannel.MethodCallHandler {

    private val mainHandler = Handler(Looper.getMainLooper())
    private val sampleRate = 16000
    private val isEqActive = AtomicBoolean(false)

    private var eqThread: Thread? = null
    private var eventSink: EventChannel.EventSink? = null

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
        IsyaraFeelSoundService.isFlutterAttached = true
        IsyaraFeelSoundService.pcmListener = { bytes ->
            eventSink?.success(bytes)
        }
        IsyaraFeelSoundService.errorListener = { code, msg ->
            mainHandler.post {
                eventSink?.error(code, msg, null)
            }
        }
        if (!IsyaraFeelSoundService.isServiceRunning) {
            ensureForegroundServiceStarted()
        }
    }

    override fun onCancel(arguments: Any?) {
        // Detach Flutter stream listener WITHOUT stopping the persistent service
        // if Radar Suara or Suara Taktil is still active.
        IsyaraFeelSoundService.pcmListener = null
        IsyaraFeelSoundService.isFlutterAttached = false
        eventSink = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "setConductiveEq" -> {
                val enabled = call.argument<Boolean>("enabled") ?: false
                if (enabled) startConductiveEq() else stopConductiveEq()
                result.success(enabled)
            }
            "getHapticCapabilities" -> {
                val vib = IsyaraFeelSoundService.getVibrator(context)
                val hasVib = vib?.hasVibrator() ?: false
                val hasAmp = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    vib?.hasAmplitudeControl() ?: false
                } else {
                    false
                }
                result.success(
                    hashMapOf(
                        "hasVibrator" to hasVib,
                        "hasAmplitudeControl" to hasAmp
                    )
                )
            }
            "vibrateEffect" -> {
                val duration = (call.argument<Int>("durationMs") ?: 50).toLong()
                val amplitude = (call.argument<Int>("amplitude") ?: 180).coerceIn(1, 255)
                IsyaraFeelSoundService.vibrateSingle(context, duration, amplitude)
                result.success(true)
            }
            "vibratePattern" -> {
                val timingsRaw = call.argument<List<Number>>("timings")
                val ampsRaw = call.argument<List<Number>>("amplitudes")
                if (timingsRaw != null && timingsRaw.isNotEmpty()) {
                    val timings = LongArray(timingsRaw.size) { i ->
                        timingsRaw[i].toLong().coerceAtLeast(0L)
                    }
                    val amplitudes = if (ampsRaw != null && ampsRaw.size == timings.size) {
                        IntArray(ampsRaw.size) { i -> ampsRaw[i].toInt().coerceIn(0, 255) }
                    } else {
                        null
                    }
                    IsyaraFeelSoundService.vibratePattern(context, timings, amplitudes)
                }
                result.success(true)
            }
            "cancelVibration" -> {
                try {
                    IsyaraFeelSoundService.getVibrator(context)?.cancel()
                } catch (_: Throwable) {
                }
                result.success(true)
            }
            "startBackgroundService" -> {
                applyServiceConfig(call)
                val started = ensureForegroundServiceStarted()
                result.success(started)
            }
            "updateServiceConfig" -> {
                applyServiceConfig(call)
                if (IsyaraFeelSoundService.isServiceRunning) {
                    val i = Intent(context, IsyaraFeelSoundService::class.java).apply {
                        action = IsyaraFeelSoundService.ACTION_START_OR_UPDATE
                    }
                    try {
                        context.startService(i)
                    } catch (_: Throwable) {
                    }
                }
                result.success(true)
            }
            "stopBackgroundService" -> {
                stopForegroundService()
                result.success(true)
            }
            "getServiceState" -> {
                val canOverlay = Build.VERSION.SDK_INT < Build.VERSION_CODES.M ||
                    Settings.canDrawOverlays(context)
                result.success(
                    hashMapOf(
                        "running" to IsyaraFeelSoundService.isServiceRunning,
                        "radarEnabled" to IsyaraFeelSoundService.radarEnabled,
                        "ambientTactileEnabled" to IsyaraFeelSoundService.ambientTactileEnabled,
                        "isAppInForeground" to IsyaraFeelSoundService.isAppInForeground,
                        "canDrawOverlays" to canOverlay
                    )
                )
            }
            "canDrawOverlays" -> {
                val canOverlay = Build.VERSION.SDK_INT < Build.VERSION_CODES.M ||
                    Settings.canDrawOverlays(context)
                result.success(canOverlay)
            }
            "requestOverlayPermission" -> {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && !Settings.canDrawOverlays(context)) {
                    try {
                        val intent = Intent(
                            Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                            Uri.parse("package:${context.packageName}")
                        ).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        context.startActivity(intent)
                        result.success(true)
                    } catch (_: Throwable) {
                        result.success(false)
                    }
                } else {
                    result.success(true)
                }
            }
            "flashScreenOverlay" -> {
                val title = call.argument<String>("title") ?: "Peringatan Suara FeelSound"
                val isDanger = call.argument<Boolean>("isDanger") ?: true
                val force = call.argument<Boolean>("forceEvenIfForeground") ?: false
                if ((force || !IsyaraFeelSoundService.isAppInForeground) &&
                    IsyaraFeelSoundService.isServiceRunning
                ) {
                    val i = Intent(context, IsyaraFeelSoundService::class.java).apply {
                        action = IsyaraFeelSoundService.ACTION_FLASH_OVERLAY
                        putExtra(IsyaraFeelSoundService.EXTRA_TITLE, title)
                        putExtra(IsyaraFeelSoundService.EXTRA_IS_DANGER, isDanger)
                    }
                    try {
                        context.startService(i)
                    } catch (_: Throwable) {
                    }
                }
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    private fun applyServiceConfig(call: MethodCall) {
        call.argument<Boolean>("radarEnabled")?.let {
            IsyaraFeelSoundService.radarEnabled = it
        }
        call.argument<Boolean>("ambientTactileEnabled")?.let {
            IsyaraFeelSoundService.ambientTactileEnabled = it
        }
        call.argument<Boolean>("hapticEnabled")?.let {
            IsyaraFeelSoundService.hapticEnabled = it
        }
        call.argument<Boolean>("pocketBoostEnabled")?.let {
            IsyaraFeelSoundService.pocketBoostEnabled = it
        }
        call.argument<String>("tactileFocusMode")?.let {
            IsyaraFeelSoundService.tactileFocusMode = it
        }
        call.argument<Number>("tactileSensitivity")?.let {
            IsyaraFeelSoundService.tactileSensitivity = it.toDouble()
        }
        call.argument<List<Number>>("enabledCategories")?.let { cats ->
            IsyaraFeelSoundService.enabledCategories = cats.map { it.toInt() }.toSet()
        }
    }

    private fun ensureForegroundServiceStarted(): Boolean {
        if (!hasMicPermission()) return false
        val intent = Intent(context, IsyaraFeelSoundService::class.java).apply {
            action = IsyaraFeelSoundService.ACTION_START_OR_UPDATE
        }
        return try {
            ContextCompat.startForegroundService(context, intent)
            true
        } catch (_: Throwable) {
            false
        }
    }

    private fun stopForegroundService() {
        IsyaraFeelSoundService.radarEnabled = false
        IsyaraFeelSoundService.ambientTactileEnabled = false
        val intent = Intent(context, IsyaraFeelSoundService::class.java).apply {
            action = IsyaraFeelSoundService.ACTION_STOP
        }
        try {
            context.startService(intent)
        } catch (_: Throwable) {
            try {
                context.stopService(Intent(context, IsyaraFeelSoundService::class.java))
            } catch (_: Throwable) {
            }
        }
    }

    private fun hasMicPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.RECORD_AUDIO
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun startConductiveEq() {
        if (isEqActive.get() || !hasMicPermission()) return
        isEqActive.set(true)

        eqThread = Thread {
            val minIn = AudioRecord.getMinBufferSize(
                sampleRate,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT
            ).coerceAtLeast(1024)
            val minOut = AudioTrack.getMinBufferSize(
                sampleRate,
                AudioFormat.CHANNEL_OUT_MONO,
                AudioFormat.ENCODING_PCM_16BIT
            ).coerceAtLeast(1024)

            // 2nd-order Peaking EQ centered at 2000 Hz, Q=1.2, +9 dB (compensates skull low-pass)
            val biquad = PeakingBiquad(sampleRate.toDouble(), 2000.0, 1.2, 9.0)

            var recorder: AudioRecord? = null
            var track: AudioTrack? = null
            try {
                recorder = AudioRecord(
                    MediaRecorder.AudioSource.VOICE_COMMUNICATION,
                    sampleRate,
                    AudioFormat.CHANNEL_IN_MONO,
                    AudioFormat.ENCODING_PCM_16BIT,
                    minIn
                )
                track = AudioTrack.Builder()
                    .setAudioAttributes(
                        AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_MEDIA)
                            .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                            .build()
                    )
                    .setAudioFormat(
                        AudioFormat.Builder()
                            .setSampleRate(sampleRate)
                            .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                            .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                            .build()
                    )
                    .setBufferSizeInBytes(minOut)
                    .setTransferMode(AudioTrack.MODE_STREAM)
                    .build()

                if (recorder.state != AudioRecord.STATE_INITIALIZED) {
                    isEqActive.set(false)
                    return@Thread
                }
                recorder.startRecording()
                track.play()

                val pcm = ShortArray(512)
                while (isEqActive.get()) {
                    val read = recorder.read(pcm, 0, pcm.size)
                    if (read > 0) {
                        for (i in 0 until read) {
                            val x = pcm[i] / 32768.0
                            val y = tanh(biquad.process(x) * 0.9)
                            pcm[i] = (y * 30000.0).toInt().coerceIn(-32767, 32767).toShort()
                        }
                        track.write(pcm, 0, read)
                    }
                }
            } catch (_: Exception) {
            } finally {
                try {
                    recorder?.stop()
                    recorder?.release()
                    track?.stop()
                    track?.release()
                } catch (_: Exception) {
                }
                isEqActive.set(false)
            }
        }.apply {
            name = "IsyaraConductiveEq"
            start()
        }
    }

    private fun stopConductiveEq() {
        isEqActive.set(false)
        eqThread = null
    }

    fun detachFlutter() {
        IsyaraFeelSoundService.pcmListener = null
        IsyaraFeelSoundService.errorListener = null
        IsyaraFeelSoundService.isFlutterAttached = false
        eventSink = null
        stopConductiveEq()
    }

    private class PeakingBiquad(
        sampleRate: Double,
        centerHz: Double,
        q: Double,
        gainDb: Double
    ) {
        private val a = 10.0.pow(gainDb / 40.0)
        private val w0 = 2.0 * PI * centerHz / sampleRate
        private val alpha = sin(w0) / (2.0 * q)
        private val cosW0 = cos(w0)

        private val a0 = 1.0 + alpha / a
        private val b0 = (1.0 + alpha * a) / a0
        private val b1 = (-2.0 * cosW0) / a0
        private val b2 = (1.0 - alpha * a) / a0
        private val a1 = (-2.0 * cosW0) / a0
        private val a2 = (1.0 - alpha / a) / a0

        private var x1 = 0.0
        private var x2 = 0.0
        private var y1 = 0.0
        private var y2 = 0.0

        fun process(x: Double): Double {
            val y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
            x2 = x1
            x1 = x
            y2 = y1
            y1 = y
            return y
        }
    }
}
