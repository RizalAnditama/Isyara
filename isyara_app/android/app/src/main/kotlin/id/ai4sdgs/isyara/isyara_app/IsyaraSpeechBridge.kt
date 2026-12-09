package id.ai4sdgs.isyara.isyara_app

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Native Android SpeechRecognizer bridge for Mode Meja Bicara live captioning.
 * Runs exclusively on Main Looper and cleans up in-memory state immediately on stop/dispose.
 */
class IsyaraSpeechBridge(private val context: Context) :
    MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    private val mainHandler = Handler(Looper.getMainLooper())
    private var eventSink: EventChannel.EventSink? = null
    private var recognizer: SpeechRecognizer? = null
    private var shouldKeepListening = false
    private var continuousMode = true
    private var activeLocale = "id-ID"
    private var consecutiveHardErrors = 0

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isAvailable" -> {
                val avail = SpeechRecognizer.isRecognitionAvailable(context)
                result.success(avail)
            }
            "startListening" -> {
                val locale = call.argument<String>("locale") ?: "id-ID"
                val continuous = call.argument<Boolean>("continuous") ?: true
                start(locale, continuous, result)
            }
            "stopListening" -> {
                stop()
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

    private fun emitEvent(map: Map<String, Any?>) {
        mainHandler.post {
            eventSink?.success(map)
        }
    }

    private fun start(locale: String, continuous: Boolean, result: MethodChannel.Result) {
        if (!hasMicPermission()) {
            emitEvent(
                mapOf(
                    "type" to "error",
                    "code" to SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS,
                    "message" to "Izin mikrofon diperlukan untuk Speech-to-Text"
                )
            )
            result.success(false)
            return
        }
        if (!SpeechRecognizer.isRecognitionAvailable(context)) {
            emitEvent(
                mapOf(
                    "type" to "error",
                    "code" to -1,
                    "message" to "Layanan Speech-to-Text tidak tersedia di perangkat"
                )
            )
            result.success(false)
            return
        }

        mainHandler.post {
            activeLocale = locale
            continuousMode = continuous
            shouldKeepListening = true
            consecutiveHardErrors = 0
            startSingleSession()
        }
        result.success(true)
    }

    private fun startSingleSession() {
        if (!shouldKeepListening) return
        try {
            recognizer?.destroy()
        } catch (_: Exception) {
        }
        recognizer = null

        try {
            val sr = SpeechRecognizer.createSpeechRecognizer(context)
            sr.setRecognitionListener(object : RecognitionListener {
                override fun onReadyForSpeech(params: Bundle?) {
                    consecutiveHardErrors = 0
                    emitEvent(mapOf("type" to "status", "listening" to true))
                }

                override fun onBeginningOfSpeech() {}

                override fun onRmsChanged(rmsdB: Float) {}

                override fun onBufferReceived(buffer: ByteArray?) {}

                override fun onEndOfSpeech() {}

                override fun onError(error: Int) {
                    val softRetry = error == SpeechRecognizer.ERROR_NO_MATCH ||
                        error == SpeechRecognizer.ERROR_SPEECH_TIMEOUT ||
                        error == SpeechRecognizer.ERROR_AUDIO ||
                        error == SpeechRecognizer.ERROR_CLIENT ||
                        error == SpeechRecognizer.ERROR_RECOGNIZER_BUSY

                    if (shouldKeepListening && continuousMode && softRetry) {
                        mainHandler.postDelayed({
                            if (shouldKeepListening) startSingleSession()
                        }, 320L)
                        return
                    }

                    if (shouldKeepListening && continuousMode && consecutiveHardErrors < 2) {
                        consecutiveHardErrors++
                        mainHandler.postDelayed({
                            if (shouldKeepListening) startSingleSession()
                        }, 650L)
                        return
                    }

                    shouldKeepListening = false
                    emitEvent(mapOf("type" to "status", "listening" to false))
                    emitEvent(
                        mapOf(
                            "type" to "error",
                            "code" to error,
                            "message" to errorMessageFor(error)
                        )
                    )
                }

                override fun onResults(results: Bundle?) {
                    consecutiveHardErrors = 0
                    val text = results
                        ?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                        ?.firstOrNull()
                        ?.trim()
                        ?: ""
                    if (text.isNotEmpty()) {
                        emitEvent(mapOf("type" to "final", "text" to text))
                    }
                    if (shouldKeepListening && continuousMode) {
                        mainHandler.postDelayed({
                            if (shouldKeepListening) startSingleSession()
                        }, 200L)
                    } else {
                        shouldKeepListening = false
                        emitEvent(mapOf("type" to "status", "listening" to false))
                    }
                }

                override fun onPartialResults(partialResults: Bundle?) {
                    val text = partialResults
                        ?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                        ?.firstOrNull()
                        ?.trim()
                        ?: ""
                    if (text.isNotEmpty()) {
                        emitEvent(mapOf("type" to "partial", "text" to text))
                    }
                }

                override fun onEvent(eventType: Int, params: Bundle?) {}
            })

            recognizer = sr
            val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                putExtra(
                    RecognizerIntent.EXTRA_LANGUAGE_MODEL,
                    RecognizerIntent.LANGUAGE_MODEL_FREE_FORM
                )
                putExtra(RecognizerIntent.EXTRA_LANGUAGE, activeLocale)
                putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
                putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
            }
            sr.startListening(intent)
        } catch (t: Throwable) {
            shouldKeepListening = false
            emitEvent(mapOf("type" to "status", "listening" to false))
            emitEvent(
                mapOf(
                    "type" to "error",
                    "code" to -2,
                    "message" to (t.message ?: "Gagal memulai Speech-to-Text")
                )
            )
        }
    }

    private fun stop() {
        mainHandler.post {
            shouldKeepListening = false
            try {
                recognizer?.stopListening()
                recognizer?.cancel()
                recognizer?.destroy()
            } catch (_: Exception) {
            }
            recognizer = null
            emitEvent(mapOf("type" to "status", "listening" to false))
        }
    }

    fun dispose() {
        stop()
        eventSink = null
    }

    private fun errorMessageFor(code: Int): String {
        return when (code) {
            SpeechRecognizer.ERROR_AUDIO -> "Kesalahan audio mikrofon"
            SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> "Izin mikrofon ditolak"
            SpeechRecognizer.ERROR_NETWORK,
            SpeechRecognizer.ERROR_NETWORK_TIMEOUT ->
                "Butuh koneksi atau paket bahasa offline Google"
            SpeechRecognizer.ERROR_SERVER -> "Layanan Speech-to-Text bermasalah"
            else -> "Speech-to-Text berhenti ($code)"
        }
    }
}
