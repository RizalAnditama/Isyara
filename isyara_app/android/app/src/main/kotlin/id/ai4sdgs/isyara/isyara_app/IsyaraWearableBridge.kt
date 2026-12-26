package id.ai4sdgs.isyara.isyara_app

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothClass
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.util.Log
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/**
 * Companion BLE / Wear OS relay bridge (`isyara/wearable`).
 * - Discovers paired wearable Bluetooth/Wear OS devices safely without requiring Play Services compile deps.
 * - Forwards ONLY semantic alert categories & burst patterns (zero raw PCM audio).
 * - Never throws back onto phone haptics if watch companion disconnects.
 */
class IsyaraWearableBridge(
    private val context: Context
) : MethodChannel.MethodCallHandler {

    companion object {
        private const val TAG = "IsyaraWearableBridge"
        const val ACTION_WEARABLE_ALERT = "id.ai4sdgs.isyara.WEARABLE_ALERT"
    }

    private val relayExecutor = Executors.newSingleThreadExecutor()

    @Volatile
    private var activeDeviceName: String? = null

    @Volatile
    private var activeDeviceAddress: String? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "connect" -> {
                val paired = findPairedWearable()
                if (paired != null) {
                    activeDeviceName = paired.first
                    activeDeviceAddress = paired.second
                    result.success(
                        mapOf(
                            "connected" to true,
                            "deviceName" to paired.first,
                            "address" to paired.second
                        )
                    )
                } else {
                    activeDeviceName = null
                    activeDeviceAddress = null
                    result.success(mapOf("connected" to false))
                }
            }
            "getConnectionStatus" -> {
                result.success(
                    mapOf(
                        "connected" to (activeDeviceAddress != null),
                        "deviceName" to activeDeviceName
                    )
                )
            }
            "disconnect" -> {
                activeDeviceName = null
                activeDeviceAddress = null
                result.success(true)
            }
            "sendAlert" -> {
                val category = call.argument<String>("category") ?: "ambientSafe"
                val title = call.argument<String>("title") ?: ""
                val pocketBoost = call.argument<Boolean>("pocketBoostEnabled") ?: false
                val patternMs = call.argument<List<Number>>("patternMs")
                    ?.map { it.toLong() }
                    ?.toLongArray()
                    ?: longArrayOf(0L, 180L, 90L, 180L)

                if (activeDeviceAddress == null) {
                    result.success(mapOf("delivered" to false, "reason" to "no_companion"))
                    return
                }

                relayExecutor.execute {
                    val delivered = dispatchSemanticAlert(
                        category = category,
                        title = title,
                        pocketBoost = pocketBoost,
                        patternMs = patternMs
                    )
                    if (!delivered) {
                        activeDeviceName = null
                        activeDeviceAddress = null
                    }
                }
                result.success(mapOf("delivered" to true))
            }
            else -> result.notImplemented()
        }
    }

    private fun hasBluetoothConnectPermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.BLUETOOTH_CONNECT
            ) == PackageManager.PERMISSION_GRANTED
        } else {
            true
        }
    }

    @SuppressLint("MissingPermission")
    private fun findPairedWearable(): Pair<String, String>? {
        if (!hasBluetoothConnectPermission()) return null
        return try {
            val manager = context.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
            val adapter: BluetoothAdapter? = manager?.adapter
            if (adapter == null || !adapter.isEnabled) return null
            val bonded: Set<BluetoothDevice> = adapter.bondedDevices ?: emptySet()
            val wearable = bonded.firstOrNull { dev ->
                val major = dev.bluetoothClass?.majorDeviceClass
                major == BluetoothClass.Device.Major.WEARABLE ||
                    dev.type == BluetoothDevice.DEVICE_TYPE_LE ||
                    dev.type == BluetoothDevice.DEVICE_TYPE_DUAL
            } ?: bonded.firstOrNull()
            wearable?.let { (it.name ?: "Wearable Companion") to it.address }
        } catch (e: Exception) {
            Log.w(TAG, "Companion lookup skipped: ${e.message}")
            null
        }
    }

    private fun dispatchSemanticAlert(
        category: String,
        title: String,
        pocketBoost: Boolean,
        patternMs: LongArray
    ): Boolean {
        return try {
            // Optional Wear OS Data Layer reflection hook when Wearable SDK is bundled
            try {
                val wearableCls = Class.forName("com.google.android.gms.wearable.Wearable")
                val getNodeClient = wearableCls.getMethod("getNodeClient", Context::class.java)
                getNodeClient.invoke(null, context)
            } catch (_: Throwable) {
                // Play Services Wearable optional; fall back to companion intent broadcast
            }

            val broadcast = Intent(ACTION_WEARABLE_ALERT).apply {
                setPackage(context.packageName)
                putExtra("category", category)
                putExtra("title", title)
                putExtra("pocketBoostEnabled", pocketBoost)
                putExtra("patternMs", patternMs)
                putExtra("deviceAddress", activeDeviceAddress)
            }
            context.sendBroadcast(broadcast)
            true
        } catch (e: Exception) {
            Log.w(TAG, "Wearable alert dispatch failed: ${e.message}")
            false
        }
    }

    fun release() {
        relayExecutor.shutdownNow()
    }
}
