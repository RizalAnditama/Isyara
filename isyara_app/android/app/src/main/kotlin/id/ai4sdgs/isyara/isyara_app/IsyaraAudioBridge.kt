package id.ai4sdgs.isyara.isyara_app

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.AudioTrack
import android.media.MediaRecorder
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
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
 * FeelSound native audio & haptic bridge:
 * - EventChannel("isyara/audio_stream"): streams 16 kHz mono PCM16 chunks in RAM (never written to disk)
 * - MethodChannel("isyara/audio_control"):
 *   - setConductiveEq(enabled): non-medical 1,000-3,000 Hz vocal peaking biquad EQ (+9 dB @ 2000 Hz)
 *     routed to bone-conduction headset / earpiece with feedback-safe soft limiter.
 *   - getHapticCapabilities / vibrateEffect: Android LRA amplitude vs ERM fallback.
 */
class IsyaraAudioBridge(private val context: Context) :
    EventChannel.StreamHandler, MethodChannel.MethodCallHandler {

    private val mainHandler = Handler(Looper.getMainLooper())
    private val sampleRate = 16000
    private val isStreaming = AtomicBoolean(false)
    private val isEqActive = AtomicBoolean(false)

    private var streamThread: Thread? = null
    private var eqThread: Thread? = null
    private var eventSink: EventChannel.EventSink? = null

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
        startPcmStream()
    }

    override fun onCancel(arguments: Any?) {
        stopPcmStream()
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
                val vib = getVibrator()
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
                vibrateSingle(duration, amplitude)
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
                    vibratePattern(timings, amplitudes)
                }
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    private fun hasMicPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.RECORD_AUDIO
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun startPcmStream() {
        if (isStreaming.get() || !hasMicPermission()) return
        isStreaming.set(true)

        streamThread = Thread {
            val minBuf = AudioRecord.getMinBufferSize(
                sampleRate,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT
            ).coerceAtLeast(2048)
            val chunkBytes = 2048 // 1024 PCM16 samples (~64ms) matching Dart FFT size

            var recorder: AudioRecord? = null
            try {
                recorder = AudioRecord(
                    MediaRecorder.AudioSource.MIC,
                    sampleRate,
                    AudioFormat.CHANNEL_IN_MONO,
                    AudioFormat.ENCODING_PCM_16BIT,
                    minBuf
                )
                if (recorder.state != AudioRecord.STATE_INITIALIZED) {
                    recorder.release()
                    recorder = AudioRecord(
                        MediaRecorder.AudioSource.DEFAULT,
                        sampleRate,
                        AudioFormat.CHANNEL_IN_MONO,
                        AudioFormat.ENCODING_PCM_16BIT,
                        minBuf
                    )
                }
                if (recorder.state != AudioRecord.STATE_INITIALIZED) {
                    isStreaming.set(false)
                    return@Thread
                }
                recorder.startRecording()
                val buffer = ByteArray(chunkBytes)
                while (isStreaming.get()) {
                    val read = recorder.read(buffer, 0, buffer.size)
                    if (read > 0) {
                        val copy = buffer.copyOf(read)
                        mainHandler.post { eventSink?.success(copy) }
                    }
                }
            } catch (_: Exception) {
            } finally {
                try {
                    recorder?.stop()
                    recorder?.release()
                } catch (_: Exception) {
                }
                isStreaming.set(false)
            }
        }.apply {
            name = "IsyaraAudioStream"
            start()
        }
    }

    private fun stopPcmStream() {
        isStreaming.set(false)
        streamThread = null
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

    private fun getVibrator(): Vibrator? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val vm = context.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
            vm?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        }
    }

    private fun vibrateSingle(durationMs: Long, amplitude: Int) {
        val vib = getVibrator() ?: return
        if (!vib.hasVibrator()) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val amp = if (vib.hasAmplitudeControl()) amplitude else VibrationEffect.DEFAULT_AMPLITUDE
            val effect = VibrationEffect.createOneShot(durationMs, amp)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                val attrs = VibrationAttributes.Builder()
                    .setUsage(VibrationAttributes.USAGE_ACCESSIBILITY)
                    .build()
                vib.vibrate(effect, attrs)
            } else {
                @Suppress("DEPRECATION")
                vib.vibrate(effect)
            }
        } else {
            @Suppress("DEPRECATION")
            vib.vibrate(durationMs)
        }
    }

    private fun vibratePattern(timings: LongArray, amplitudes: IntArray?) {
        val vib = getVibrator() ?: return
        if (!vib.hasVibrator()) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val effect = if (vib.hasAmplitudeControl() && amplitudes != null) {
                VibrationEffect.createWaveform(timings, amplitudes, -1)
            } else {
                VibrationEffect.createWaveform(timings, -1)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                val attrs = VibrationAttributes.Builder()
                    .setUsage(VibrationAttributes.USAGE_ACCESSIBILITY)
                    .build()
                vib.vibrate(effect, attrs)
            } else {
                @Suppress("DEPRECATION")
                vib.vibrate(effect)
            }
        } else {
            @Suppress("DEPRECATION")
            vib.vibrate(timings, -1)
        }
    }

    fun dispose() {
        stopPcmStream()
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
