package id.ai4sdgs.isyara.isyara_app

import android.Manifest
import android.animation.ValueAnimator
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.TextView
import androidx.core.content.ContextCompat
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * Persistent foreground microphone service keeping FeelSound Radar Suara & Suara Taktil
 * running continuously even when Isyara is minimized or swiped from Recents.
 * Processes 16 kHz mono PCM strictly in RAM, triggers vibrations, and renders
 * system-wide screen-border highlights over other apps via TYPE_APPLICATION_OVERLAY.
 */
class IsyaraFeelSoundService : Service() {

    companion object {
        const val ACTION_START_OR_UPDATE = "id.ai4sdgs.isyara.ACTION_START_FEELSOUND"
        const val ACTION_STOP = "id.ai4sdgs.isyara.ACTION_STOP_FEELSOUND"
        const val ACTION_FLASH_OVERLAY = "id.ai4sdgs.isyara.ACTION_FLASH_OVERLAY"

        const val EXTRA_TITLE = "title"
        const val EXTRA_IS_DANGER = "isDanger"

        private const val FG_CHANNEL_ID = "isyara_feelsound_fg"
        private const val ALERT_CHANNEL_ID = "isyara_feelsound_alerts"
        private const val NOTIF_ID = 2401
        private const val ALERT_NOTIF_ID = 2402

        @Volatile var isServiceRunning = false
        @Volatile var isAppInForeground = true
        @Volatile var isFlutterAttached = false

        @Volatile var radarEnabled = false
        @Volatile var ambientTactileEnabled = false
        @Volatile var hapticEnabled = true
        @Volatile var pocketBoostEnabled = false
        @Volatile var tactileFocusMode = "Semua Suara"
        @Volatile var tactileSensitivity = 0.70

        @Volatile var enabledCategories: Set<Int> = setOf(0, 1, 2, 3)

        @Volatile var pcmListener: ((ByteArray) -> Unit)? = null
        @Volatile var errorListener: ((String, String) -> Unit)? = null

        fun getVibrator(context: Context): Vibrator? {
            return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val vm = context.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
                vm?.defaultVibrator
            } else {
                @Suppress("DEPRECATION")
                context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
            }
        }

        fun vibrateSingle(context: Context, durationMs: Long, amplitude: Int) {
            val vib = getVibrator(context) ?: return
            if (!vib.hasVibrator()) return
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val amp = if (vib.hasAmplitudeControl()) {
                    amplitude.coerceIn(1, 255)
                } else {
                    VibrationEffect.DEFAULT_AMPLITUDE
                }
                val effect = VibrationEffect.createOneShot(durationMs.coerceAtLeast(10L), amp)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    try {
                        val attrs = VibrationAttributes.Builder()
                            .setUsage(VibrationAttributes.USAGE_ACCESSIBILITY)
                            .build()
                        vib.vibrate(effect, attrs)
                        return
                    } catch (_: Throwable) {
                    }
                }
                @Suppress("DEPRECATION")
                vib.vibrate(effect)
            } else {
                @Suppress("DEPRECATION")
                vib.vibrate(durationMs)
            }
        }

        fun vibratePattern(context: Context, timings: LongArray, amplitudes: IntArray?) {
            val vib = getVibrator(context) ?: return
            if (!vib.hasVibrator()) return
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val effect = if (vib.hasAmplitudeControl() && amplitudes != null && amplitudes.size == timings.size) {
                    VibrationEffect.createWaveform(timings, amplitudes, -1)
                } else {
                    VibrationEffect.createWaveform(timings, -1)
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    try {
                        val attrs = VibrationAttributes.Builder()
                            .setUsage(VibrationAttributes.USAGE_ACCESSIBILITY)
                            .build()
                        vib.vibrate(effect, attrs)
                        return
                    } catch (_: Throwable) {
                    }
                }
                @Suppress("DEPRECATION")
                vib.vibrate(effect)
            } else {
                @Suppress("DEPRECATION")
                vib.vibrate(timings, -1)
            }
        }
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val sampleRate = 16000
    private val fftSize = 1024

    private val isRecording = AtomicBoolean(false)
    private val streamGeneration = AtomicInteger(0)
    private var streamThread: Thread? = null
    private var wakeLock: PowerManager.WakeLock? = null

    private var activeOverlayView: View? = null
    private var overlayAnimator: ValueAnimator? = null
    private val removeOverlayRunnable = Runnable { removeScreenOverlay() }

    // Background DSP state (used when Flutter Engine is detached / closed)
    private var bgNoiseFloor = 0.08
    private var bgHasNoiseInit = false
    private var bgPrevRms = 0.0
    private var bgPrevBass = 0.0
    private var bgIgnoreMicUntilMs = 0L
    private var bgLastHapticMs = 0L
    private var bgLastAlertMs = 0L
    private var bgSirenStreak = 0
    private var bgHornStreak = 0
    private var bgVoiceStreak = 0

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        ensureNotificationChannels()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                radarEnabled = false
                ambientTactileEnabled = false
                stopRecordingLoop()
                releasePartialWakeLock()
                removeScreenOverlay()
                try {
                    getVibrator(applicationContext)?.cancel()
                } catch (_: Throwable) {
                }
                isServiceRunning = false
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                    stopForeground(STOP_FOREGROUND_REMOVE)
                } else {
                    @Suppress("DEPRECATION")
                    stopForeground(true)
                }
                stopSelf()
                return START_NOT_STICKY
            }
            ACTION_FLASH_OVERLAY -> {
                val title = intent.getStringExtra(EXTRA_TITLE) ?: "Peringatan Suara FeelSound"
                val isDanger = intent.getBooleanExtra(EXTRA_IS_DANGER, true)
                showScreenHighlightOverlay(title, isDanger)
                if (!radarEnabled && !ambientTactileEnabled && !isServiceRunning) {
                    stopSelf()
                }
                return START_STICKY
            }
            else -> {
                if (!hasMicPermission()) {
                    errorListener?.invoke("MIC_PERMISSION_DENIED", "Izin mikrofon diperlukan")
                    isServiceRunning = false
                    stopSelf()
                    return START_NOT_STICKY
                }
                val notif = buildForegroundNotification()
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    startForeground(
                        NOTIF_ID,
                        notif,
                        ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
                    )
                } else {
                    startForeground(NOTIF_ID, notif)
                }
                isServiceRunning = true
                acquirePartialWakeLock()
                startRecordingLoop()
                return START_STICKY
            }
        }
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        // Deliberately DO NOT stop FeelSound when user swipes Isyara from Recents.
        // Only the explicit Stop action or notification button ends background listening.
        super.onTaskRemoved(rootIntent)
    }

    override fun onDestroy() {
        isServiceRunning = false
        stopRecordingLoop()
        releasePartialWakeLock()
        removeScreenOverlay()
        super.onDestroy()
    }

    private fun hasMicPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.RECORD_AUDIO
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun ensureNotificationChannels() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
            val fgChannel = NotificationChannel(
                FG_CHANNEL_ID,
                "FeelSound Latar Belakang",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Menjaga Radar Suara & Suara Taktil tetap aktif walau aplikasi ditutup"
            }
            val alertChannel = NotificationChannel(
                ALERT_CHANNEL_ID,
                "Peringatan Suara FeelSound",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "Notifikasi cepat saat suara bahaya terdeteksi di latar belakang"
                enableLights(true)
                lightColor = Color.RED
            }
            nm.createNotificationChannel(fgChannel)
            nm.createNotificationChannel(alertChannel)
        }
    }

    private fun buildForegroundNotification(): Notification {
        val openIntent = packageManager.getLaunchIntentForPackage(packageName)?.apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        } ?: Intent(this, MainActivity::class.java)
        val openPending = PendingIntent.getActivity(
            this,
            1,
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val stopIntent = Intent(this, IsyaraFeelSoundService::class.java).apply {
            action = ACTION_STOP
        }
        val stopPending = PendingIntent.getService(
            this,
            2,
            stopIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val activeText = when {
            radarEnabled && ambientTactileEnabled -> "Radar Suara & Suara Taktil aktif"
            radarEnabled -> "Radar Suara aktif mendeteksi sekitar"
            ambientTactileEnabled -> "Suara Taktil aktif mengonversi suara"
            else -> "FeelSound aktif di latar belakang"
        }

        val iconRes = if (applicationInfo.icon != 0) applicationInfo.icon else android.R.drawable.ic_btn_speak_now

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, FG_CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }

        return builder
            .setContentTitle("Isyara FeelSound")
            .setContentText(activeText)
            .setSmallIcon(iconRes)
            .setOngoing(true)
            .setContentIntent(openPending)
            .addAction(
                Notification.Action.Builder(
                    android.R.drawable.ic_media_pause,
                    "Hentikan",
                    stopPending
                ).build()
            )
            .build()
    }

    private fun acquirePartialWakeLock() {
        try {
            val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return
            val wl = wakeLock ?: pm.newWakeLock(
                PowerManager.PARTIAL_WAKE_LOCK,
                "Isyara:FeelSoundBackground"
            ).apply {
                setReferenceCounted(false)
                wakeLock = this
            }
            if (!wl.isHeld) {
                wl.acquire(4L * 60L * 60L * 1000L) // 4h renewable lock
            }
        } catch (_: Throwable) {
        }
    }

    private fun releasePartialWakeLock() {
        try {
            val wl = wakeLock
            if (wl != null && wl.isHeld) wl.release()
        } catch (_: Throwable) {
        }
    }

    private fun startRecordingLoop() {
        if (!hasMicPermission() || isRecording.get()) return
        val token = streamGeneration.incrementAndGet()
        isRecording.set(true)

        streamThread = Thread {
            val minBuf = AudioRecord.getMinBufferSize(
                sampleRate,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT
            )
            val safeBuf = (if (minBuf > 0) minBuf * 2 else 4096).coerceAtLeast(4096)
            val chunkBytes = fftSize * 2 // 1024 PCM16 samples (~64 ms)

            var recorder: AudioRecord? = null
            try {
                val sources = intArrayOf(
                    MediaRecorder.AudioSource.MIC,
                    MediaRecorder.AudioSource.VOICE_RECOGNITION,
                    MediaRecorder.AudioSource.DEFAULT
                )
                for (src in sources) {
                    val candidate = try {
                        AudioRecord(
                            src,
                            sampleRate,
                            AudioFormat.CHANNEL_IN_MONO,
                            AudioFormat.ENCODING_PCM_16BIT,
                            safeBuf
                        )
                    } catch (_: Exception) {
                        null
                    }
                    if (candidate != null && candidate.state == AudioRecord.STATE_INITIALIZED) {
                        recorder = candidate
                        break
                    } else {
                        try {
                            candidate?.release()
                        } catch (_: Exception) {
                        }
                    }
                }

                val activeRecorder = recorder
                if (activeRecorder == null || activeRecorder.state != AudioRecord.STATE_INITIALIZED) {
                    errorListener?.invoke("AUDIO_RECORD_INIT_FAILED", "Mikrofon tidak dapat diinisialisasi")
                    return@Thread
                }

                activeRecorder.startRecording()
                val buffer = ByteArray(chunkBytes)
                while (isRecording.get() && streamGeneration.get() == token) {
                    val read = activeRecorder.read(buffer, 0, buffer.size)
                    if (read > 0) {
                        val copy = buffer.copyOf(read)
                        val listener = pcmListener
                        if (isFlutterAttached && listener != null) {
                            mainHandler.post { pcmListener?.invoke(copy) }
                        } else {
                            processBackgroundChunk(copy)
                        }
                    } else if (read == AudioRecord.ERROR_INVALID_OPERATION ||
                        read == AudioRecord.ERROR_BAD_VALUE ||
                        read == AudioRecord.ERROR_DEAD_OBJECT
                    ) {
                        errorListener?.invoke("AUDIO_RECORD_READ_ERROR", "Stream mikrofon terputus ($read)")
                        break
                    }
                }
            } catch (t: Throwable) {
                errorListener?.invoke("AUDIO_RECORD_ERROR", t.message ?: "Gagal membaca mikrofon")
            } finally {
                try {
                    recorder?.stop()
                } catch (_: Exception) {
                }
                try {
                    recorder?.release()
                } catch (_: Exception) {
                }
                if (streamGeneration.get() == token) {
                    isRecording.set(false)
                }
            }
        }.apply {
            name = "IsyaraFeelSoundBgLoop"
            start()
        }
    }

    private fun stopRecordingLoop() {
        streamGeneration.incrementAndGet()
        isRecording.set(false)
        val t = streamThread
        streamThread = null
        try {
            t?.join(150)
        } catch (_: Exception) {
        }
    }

    private fun processBackgroundChunk(pcmBytes: ByteArray) {
        if (!radarEnabled && !ambientTactileEnabled) return
        val sampleCount = min(fftSize, pcmBytes.size / 2)
        if (sampleCount < 64) return

        val re = DoubleArray(fftSize)
        val im = DoubleArray(fftSize)
        var sumSq = 0.0
        for (i in 0 until sampleCount) {
            val lo = pcmBytes[i * 2].toInt() and 0xff
            val hi = pcmBytes[i * 2 + 1].toInt()
            val s = ((hi shl 8) or lo).toShort() / 32768.0
            sumSq += s * s
            val w = 0.5 * (1.0 - cos((2.0 * PI * i) / (fftSize - 1)))
            re[i] = s * w
        }
        val rmsEnergy = (sqrt(sumSq / sampleCount) * 4.5).coerceIn(0.0, 1.0)
        fftInPlace(re, im)

        val binHz = sampleRate.toDouble() / fftSize
        var subBassSum = 0.0
        var subBassCount = 0
        val bandSqSums = DoubleArray(7)
        val starts = doubleArrayOf(20.0, 65.0, 140.0, 250.0, 600.0, 1400.0, 2800.0)
        val ends = doubleArrayOf(65.0, 140.0, 250.0, 600.0, 1400.0, 2800.0, 5000.0)

        for (k in 1 until fftSize / 2) {
            val freq = k * binHz
            val mag = sqrt(re[k] * re[k] + im[k] * im[k]) / (fftSize / 2)
            if (freq in 20.0..250.0) {
                subBassSum += mag
                subBassCount++
            }
            for (b in 0..6) {
                if (freq >= starts[b] && freq < ends[b]) {
                    bandSqSums[b] += mag * mag
                    break
                }
            }
        }

        val subBass = if (subBassCount > 0) (subBassSum / subBassCount * 4.5).coerceIn(0.0, 1.0) else 0.0
        val bands = DoubleArray(7) { b -> (sqrt(bandSqSums[b]) * 1.65).coerceIn(0.06, 1.0) }
        val isBeatOnset = subBass > 0.24 && subBass > (bgPrevBass * 1.32 + 0.04)
        bgPrevBass = bgPrevBass * 0.72 + subBass * 0.28

        val nowMs = System.currentTimeMillis()
        val inBlankout = nowMs < bgIgnoreMicUntilMs

        val activeEnergy = when (tactileFocusMode) {
            "Bass & Ketukan" -> subBass
            "Suara & Vokal" -> max((bands[3] + bands[4] + bands[5]) / 3.0, rmsEnergy * 0.85).coerceIn(0.0, 1.0)
            else -> (rmsEnergy * 0.65 + bands.max() * 0.35).coerceIn(0.0, 1.0)
        }

        if (!inBlankout) {
            if (!bgHasNoiseInit) {
                bgNoiseFloor = activeEnergy.coerceIn(0.02, 0.25)
                bgHasNoiseInit = true
            } else if (activeEnergy < bgNoiseFloor * 1.35) {
                bgNoiseFloor = (bgNoiseFloor * 0.88 + activeEnergy * 0.12).coerceIn(0.02, 0.28)
            } else {
                bgNoiseFloor = (bgNoiseFloor * 0.992 + min(activeEnergy, bgNoiseFloor * 1.40) * 0.008)
                    .coerceIn(0.02, 0.28)
            }
        }

        val gate = (bgNoiseFloor * 1.42 + (1.0 - tactileSensitivity) * 0.22 + 0.045)
            .coerceIn(0.06, 0.50)
        val excess = if (activeEnergy <= gate) {
            0.0
        } else {
            ((activeEnergy - gate) / max(0.15, 1.0 - gate)).coerceIn(0.0, 1.0)
        }

        // 1. Background Suara Taktil
        if (ambientTactileEnabled && hapticEnabled && !inBlankout && excess >= 0.03) {
            val cooldownMs = if (isBeatOnset || excess >= 0.55) {
                115L
            } else {
                (215.0 - excess * 90.0).roundToInt().coerceIn(115, 215).toLong()
            }
            if ((nowMs - bgLastHapticMs) >= cooldownMs) {
                val hasAmp = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    getVibrator(this)?.hasAmplitudeControl() == true
                } else {
                    false
                }
                val amp = (42.0 + excess.pow(0.85) * 213.0).roundToInt().coerceIn(42, 255)
                val dur = if (hasAmp) {
                    (18.0 + excess * 62.0).roundToInt().coerceIn(18, 80).toLong()
                } else {
                    (16.0 + excess.pow(0.90) * 92.0).roundToInt().coerceIn(16, 108).toLong()
                }
                bgLastHapticMs = nowMs
                bgIgnoreMicUntilMs = nowMs + dur + 70L
                vibrateSingle(this, dur, amp)
            }
        }

        // 2. Background Radar Suara (vibration + system-wide screen highlight overlay)
        if (radarEnabled && !inBlankout && (nowMs - bgLastAlertMs) >= 900L) {
            val totalB = bands.sum().coerceAtLeast(0.25)
            val transientKnock = rmsEnergy >= 0.22 &&
                rmsEnergy >= (bgNoiseFloor * 3.5 + 0.14) &&
                bgPrevRms < rmsEnergy * 0.58 &&
                (bands[3] + bands[4] + bands[5] + bands[6]) >= 0.35

            val highRatio = (bands[5] + bands[6]) / totalB
            if (rmsEnergy >= max(0.22, bgNoiseFloor * 2.5 + 0.12) && highRatio >= 0.44) {
                bgSirenStreak++
            } else {
                bgSirenStreak = 0
            }

            if (rmsEnergy >= 0.34 && bands[3] >= 0.45 && bands[3] > bands[5] * 1.40) {
                bgHornStreak++
            } else {
                bgHornStreak = 0
            }

            val vocalRatio = (bands[3] + bands[4] + bands[5]) / totalB
            if (rmsEnergy >= max(0.18, bgNoiseFloor * 2.6 + 0.10) && vocalRatio >= 0.48) {
                bgVoiceStreak++
            } else {
                bgVoiceStreak = 0
            }

            var detectedCat: Int? = null
            if (enabledCategories.contains(0) && bgSirenStreak >= 3) {
                detectedCat = 0
            } else if (enabledCategories.contains(1) && bgHornStreak >= 4) {
                detectedCat = 1
            } else if (enabledCategories.contains(2) && transientKnock) {
                detectedCat = 2
            } else if (enabledCategories.contains(3) && bgVoiceStreak >= 3) {
                detectedCat = 3
            }

            if (detectedCat != null) {
                bgLastAlertMs = nowMs
                bgSirenStreak = 0
                bgHornStreak = 0
                bgVoiceStreak = 0
                triggerRadarAlertFromBg(detectedCat, nowMs)
            }
        }
        bgPrevRms = rmsEnergy
    }

    private fun triggerRadarAlertFromBg(cat: Int, nowMs: Long) {
        val (title, isDanger) = when (cat) {
            0 -> "Sirine & Alarm Terdeteksi" to true
            1 -> "Klakson Terdeteksi" to true
            2 -> "Bel Pintu / Ketukan" to false
            else -> "Panggilan Suara Sekitar" to false
        }

        if (hapticEnabled) {
            if (pocketBoostEnabled) {
                when (cat) {
                    0 -> {
                        val p = longArrayOf(0, 480, 110, 480, 110, 480)
                        bgIgnoreMicUntilMs = nowMs + p.sum() + 120L
                        vibratePattern(this, p, intArrayOf(0, 255, 0, 255, 0, 255))
                    }
                    1 -> {
                        val p = longArrayOf(0, 380, 90, 380)
                        bgIgnoreMicUntilMs = nowMs + p.sum() + 110L
                        vibratePattern(this, p, intArrayOf(0, 255, 0, 255))
                    }
                    2 -> {
                        val p = longArrayOf(0, 350, 90, 180)
                        bgIgnoreMicUntilMs = nowMs + p.sum() + 100L
                        vibratePattern(this, p, intArrayOf(0, 255, 0, 230))
                    }
                    else -> {
                        bgIgnoreMicUntilMs = nowMs + 360L + 100L
                        vibrateSingle(this, 360L, 255)
                    }
                }
            } else {
                when (cat) {
                    0 -> {
                        val p = longArrayOf(0, 240, 90, 240, 90, 240)
                        bgIgnoreMicUntilMs = nowMs + p.sum() + 80L
                        vibratePattern(this, p, intArrayOf(0, 255, 0, 255, 0, 255))
                    }
                    1 -> {
                        val p = longArrayOf(0, 120, 80, 120)
                        bgIgnoreMicUntilMs = nowMs + p.sum() + 80L
                        vibratePattern(this, p, intArrayOf(0, 255, 0, 255))
                    }
                    2 -> {
                        val p = longArrayOf(0, 65, 65, 65, 65, 65)
                        bgIgnoreMicUntilMs = nowMs + p.sum() + 80L
                        vibratePattern(this, p, intArrayOf(0, 185, 0, 185, 0, 185))
                    }
                    else -> {
                        bgIgnoreMicUntilMs = nowMs + 140L + 75L
                        vibrateSingle(this, 140L, 200)
                    }
                }
            }
        }

        showScreenHighlightOverlay(title, isDanger)

        val (catName, relayPattern) = when (cat) {
            0 -> "sirenAlarm" to if (pocketBoostEnabled) longArrayOf(0, 480, 110, 480, 110, 480) else longArrayOf(0, 240, 90, 240, 90, 240)
            1 -> "vehicleHorn" to if (pocketBoostEnabled) longArrayOf(0, 380, 90, 380) else longArrayOf(0, 120, 80, 120)
            2 -> "doorbellKnock" to if (pocketBoostEnabled) longArrayOf(0, 350, 90, 180) else longArrayOf(0, 65, 65, 65, 65, 65)
            else -> "voiceCall" to if (pocketBoostEnabled) longArrayOf(0, 360) else longArrayOf(0, 140)
        }
        IsyaraWearableBridge.dispatchFromService(
            context = applicationContext,
            category = catName,
            title = title,
            pocketBoost = pocketBoostEnabled,
            patternMs = relayPattern
        )
    }

    private fun fftInPlace(re: DoubleArray, im: DoubleArray) {
        val n = re.size
        var j = 0
        for (i in 1 until n) {
            var bit = n shr 1
            while ((j and bit) != 0) {
                j = j xor bit
                bit = bit shr 1
            }
            j = j xor bit
            if (i < j) {
                val tr = re[i]; re[i] = re[j]; re[j] = tr
                val ti = im[i]; im[i] = im[j]; im[j] = ti
            }
        }
        var len = 2
        while (len <= n) {
            val ang = -2.0 * PI / len
            val wLenRe = cos(ang)
            val wLenIm = sin(ang)
            var i = 0
            while (i < n) {
                var wRe = 1.0
                var wIm = 0.0
                for (k in 0 until len / 2) {
                    val uRe = re[i + k]
                    val uIm = im[i + k]
                    val vRe = re[i + k + len / 2] * wRe - im[i + k + len / 2] * wIm
                    val vIm = re[i + k + len / 2] * wIm + im[i + k + len / 2] * wRe
                    re[i + k] = uRe + vRe
                    im[i + k] = uIm + vIm
                    re[i + k + len / 2] = uRe - vRe
                    im[i + k + len / 2] = uIm - vIm
                    val nextRe = wRe * wLenRe - wIm * wLenIm
                    wIm = wRe * wLenIm + wIm * wLenRe
                    wRe = nextRe
                }
                i += len
            }
            len = len shl 1
        }
    }

    fun showScreenHighlightOverlay(title: String, isDanger: Boolean) {
        mainHandler.post {
            val accentColor = if (isDanger) Color.parseColor("#FF4B4B") else Color.parseColor("#58CC02")
            val bgTintColor = if (isDanger) Color.argb(42, 255, 75, 75) else Color.argb(36, 88, 204, 2)

            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M || Settings.canDrawOverlays(this)) {
                try {
                    removeScreenOverlay()
                    val wm = getSystemService(Context.WINDOW_SERVICE) as? WindowManager ?: return@post
                    val container = FrameLayout(this)

                    val density = resources.displayMetrics.density
                    val borderDrawable = GradientDrawable().apply {
                        setColor(bgTintColor)
                        setStroke((10f * density).toInt(), accentColor)
                    }
                    container.background = borderDrawable

                    val badge = TextView(this).apply {
                        text = title
                        setTextColor(Color.WHITE)
                        textSize = 15f
                        typeface = Typeface.DEFAULT_BOLD
                        setPadding(
                            (18f * density).toInt(),
                            (10f * density).toInt(),
                            (18f * density).toInt(),
                            (10f * density).toInt()
                        )
                        background = GradientDrawable().apply {
                            setColor(accentColor)
                            cornerRadius = 999f
                        }
                    }
                    val badgeLp = FrameLayout.LayoutParams(
                        FrameLayout.LayoutParams.WRAP_CONTENT,
                        FrameLayout.LayoutParams.WRAP_CONTENT,
                        Gravity.TOP or Gravity.CENTER_HORIZONTAL
                    ).apply {
                        topMargin = (42f * density).toInt()
                    }
                    container.addView(badge, badgeLp)

                    val layoutType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
                    } else {
                        @Suppress("DEPRECATION")
                        WindowManager.LayoutParams.TYPE_SYSTEM_ALERT
                    }
                    val lp = WindowManager.LayoutParams(
                        WindowManager.LayoutParams.MATCH_PARENT,
                        WindowManager.LayoutParams.MATCH_PARENT,
                        layoutType,
                        WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                            WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or
                            WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
                        PixelFormat.TRANSLUCENT
                    )
                    wm.addView(container, lp)
                    activeOverlayView = container

                    overlayAnimator = ValueAnimator.ofFloat(0.45f, 1.0f).apply {
                        duration = 280L
                        repeatMode = ValueAnimator.REVERSE
                        repeatCount = ValueAnimator.INFINITE
                        addUpdateListener { anim ->
                            container.alpha = anim.animatedValue as Float
                        }
                        start()
                    }

                    mainHandler.removeCallbacks(removeOverlayRunnable)
                    mainHandler.postDelayed(removeOverlayRunnable, 2200L)
                    return@post
                } catch (_: Throwable) {
                }
            }

            // Fallback heads-up alert notification if overlay permission isn't granted
            postHeadsUpAlertNotification(title)
        }
    }

    private fun removeScreenOverlay() {
        mainHandler.removeCallbacks(removeOverlayRunnable)
        overlayAnimator?.cancel()
        overlayAnimator = null
        val view = activeOverlayView
        activeOverlayView = null
        if (view != null) {
            try {
                val wm = getSystemService(Context.WINDOW_SERVICE) as? WindowManager
                if (view.isAttachedToWindow) {
                    wm?.removeViewImmediate(view)
                }
            } catch (_: Throwable) {
            }
        }
    }

    private fun postHeadsUpAlertNotification(title: String) {
        try {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
            val openIntent = packageManager.getLaunchIntentForPackage(packageName) ?: return
            val pending = PendingIntent.getActivity(
                this,
                3,
                openIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            val iconRes = if (applicationInfo.icon != 0) applicationInfo.icon else android.R.drawable.ic_dialog_alert
            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(this, ALERT_CHANNEL_ID)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(this)
            }
            val notif = builder
                .setContentTitle("Radar FeelSound")
                .setContentText(title)
                .setSmallIcon(iconRes)
                .setAutoCancel(true)
                .setContentIntent(pending)
                .build()
            nm.notify(ALERT_NOTIF_ID, notif)
        } catch (_: Throwable) {
        }
    }
}
