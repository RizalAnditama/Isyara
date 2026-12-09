package id.ai4sdgs.isyara.isyara_app

import android.os.Handler
import android.os.Looper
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
    private val screenHandler = Handler(Looper.getMainLooper())
    private val clearScreenFlagRunnable = Runnable {
        window?.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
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

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "isyara/screen"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "keepScreenOn" -> {
                    val timeoutMs = call.argument<Number>("timeoutMs")?.toLong()
                        ?: DEFAULT_KEEP_SCREEN_MS
                    screenHandler.removeCallbacks(clearScreenFlagRunnable)
                    window?.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    if (timeoutMs > 0L) {
                        screenHandler.postDelayed(clearScreenFlagRunnable, timeoutMs)
                    }
                    result.success(true)
                }
                "releaseScreenOn" -> {
                    screenHandler.removeCallbacks(clearScreenFlagRunnable)
                    window?.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        screenHandler.removeCallbacks(clearScreenFlagRunnable)
        window?.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        visionBridge?.dispose()
        audioBridge?.dispose()
        super.onDestroy()
    }
}
