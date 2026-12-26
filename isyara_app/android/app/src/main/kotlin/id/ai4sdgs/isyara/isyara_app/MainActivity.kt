package id.ai4sdgs.isyara.isyara_app

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val DEFAULT_KEEP_SCREEN_MS = 30L * 60L * 1000L
    }

    private var visionBridge: IsyaraVisionBridge? = null
    private var audioBridge: IsyaraAudioBridge? = null
    private var speechBridge: IsyaraSpeechBridge? = null
    private var wearableBridge: IsyaraWearableBridge? = null
    private val screenHandler = Handler(Looper.getMainLooper())
    private var keepScreenActive = false
    private var keepScreenUntilElapsedMs = 0L
    private var screenWakeLock: PowerManager.WakeLock? = null

    private val clearScreenFlagRunnable = Runnable {
        clearKeepScreenOn()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        val vision = IsyaraVisionBridge(applicationContext)
        visionBridge = vision
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "isyara/vision"
        ).setMethodCallHandler(vision)

        val audio = IsyaraAudioBridge(applicationContext)
        audioBridge = audio
        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "isyara/audio_stream"
        ).setStreamHandler(audio)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "isyara/audio_control"
        ).setMethodCallHandler(audio)

        val speech = IsyaraSpeechBridge(applicationContext)
        speechBridge = speech
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "isyara/speech"
        ).setMethodCallHandler(speech)
        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "isyara/speech_events"
        ).setStreamHandler(speech)

        val wearable = IsyaraWearableBridge(applicationContext)
        wearableBridge = wearable
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "isyara/wearable"
        ).setMethodCallHandler(wearable)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "isyara/screen"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "keepScreenOn" -> {
                    val timeoutMs = (call.argument<Number>("timeoutMs")?.toLong()
                        ?: DEFAULT_KEEP_SCREEN_MS).coerceAtLeast(1000L)
                    applyKeepScreenOn(timeoutMs)
                    result.success(true)
                }
                "releaseScreenOn" -> {
                    clearKeepScreenOn()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun acquireScreenWakeLock(timeoutMs: Long) {
        try {
            val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return
            val existing = screenWakeLock ?: pm.newWakeLock(
                PowerManager.SCREEN_BRIGHT_WAKE_LOCK or PowerManager.ON_AFTER_RELEASE,
                "Isyara:CameraScreenOn"
            ).apply {
                setReferenceCounted(false)
                screenWakeLock = this
            }
            if (existing.isHeld) {
                existing.release()
            }
            existing.acquire(timeoutMs)
        } catch (_: Exception) {
        }
    }

    private fun releaseWakeLockOnly() {
        try {
            val wl = screenWakeLock
            if (wl != null && wl.isHeld) {
                wl.release()
            }
        } catch (_: Exception) {
        }
    }

    private fun applyKeepScreenOn(timeoutMs: Long) {
        keepScreenActive = true
        keepScreenUntilElapsedMs = SystemClock.elapsedRealtime() + timeoutMs
        screenHandler.removeCallbacks(clearScreenFlagRunnable)
        screenHandler.postDelayed(clearScreenFlagRunnable, timeoutMs)
        runOnUiThread {
            window?.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            window?.decorView?.keepScreenOn = true
        }
        acquireScreenWakeLock(timeoutMs)
    }

    private fun clearKeepScreenOn() {
        keepScreenActive = false
        keepScreenUntilElapsedMs = 0L
        screenHandler.removeCallbacks(clearScreenFlagRunnable)
        runOnUiThread {
            window?.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            window?.decorView?.keepScreenOn = false
        }
        releaseWakeLockOnly()
    }

    override fun onResume() {
        super.onResume()
        IsyaraFeelSoundService.isAppInForeground = true
        if (keepScreenActive) {
            val remaining = keepScreenUntilElapsedMs - SystemClock.elapsedRealtime()
            if (remaining > 0L) {
                applyKeepScreenOn(remaining)
            } else {
                clearKeepScreenOn()
            }
        }
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus && keepScreenActive) {
            val remaining = keepScreenUntilElapsedMs - SystemClock.elapsedRealtime()
            if (remaining > 0L) {
                applyKeepScreenOn(remaining)
            } else {
                clearKeepScreenOn()
            }
        }
    }

    override fun onPause() {
        IsyaraFeelSoundService.isAppInForeground = false
        releaseWakeLockOnly()
        super.onPause()
    }

    override fun onDestroy() {
        clearKeepScreenOn()
        visionBridge?.dispose()
        audioBridge?.detachFlutter()
        speechBridge?.dispose()
        wearableBridge?.release()
        super.onDestroy()
    }
}
