package id.ai4sdgs.isyara.isyara_app

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var visionBridge: IsyaraVisionBridge? = null
    private var audioBridge: IsyaraAudioBridge? = null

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
    }

    override fun onDestroy() {
        visionBridge?.dispose()
        audioBridge?.dispose()
        super.onDestroy()
    }
}
