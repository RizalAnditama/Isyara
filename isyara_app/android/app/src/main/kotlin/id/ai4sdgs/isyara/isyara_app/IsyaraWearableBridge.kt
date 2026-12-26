package id.ai4sdgs.isyara.isyara_app

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothClass
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothGatt
import android.bluetooth.BluetoothGattCallback
import android.bluetooth.BluetoothGattCharacteristic
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

/**
 * Companion BLE GATT / Wear OS relay bridge (`isyara/wearable`).
 * - Discovers paired wearable devices safely under Android 12+ BLUETOOTH_CONNECT guards.
 * - Transmits ONLY semantic alert categories & burst timings (Zero-Raw-Data Storage).
 * - Uses Wear OS Data Layer reflection when bundled or BLE Immediate Alert Service (0x1802 / 0x2A06).
 * - Never blocks phone haptics if watch companion is absent or disconnects.
 */
class IsyaraWearableBridge(
    private val context: Context
) : MethodChannel.MethodCallHandler {

    companion object {
        private const val TAG = "IsyaraWearableBridge"
        private val IMMEDIATE_ALERT_SERVICE_UUID: UUID =
            UUID.fromString("00001802-0000-1000-8000-00805f9b34fb")
        private val ALERT_LEVEL_CHAR_UUID: UUID =
            UUID.fromString("00002a06-0000-1000-8000-00805f9b34fb")

        private val backgroundExecutor = Executors.newSingleThreadExecutor()

        @Volatile
        private var activeDeviceAddress: String? = null

        @Volatile
        private var activeDeviceName: String? = null

        fun dispatchFromService(
            context: Context,
            category: String,
            title: String,
            pocketBoost: Boolean,
            patternMs: LongArray
        ) {
            val address = activeDeviceAddress ?: return
            backgroundExecutor.execute {
                try {
                    val bridge = IsyaraWearableBridge(context.applicationContext)
                    val ok = bridge.transmitOffPhone(
                        address = address,
                        category = category,
                        title = title,
                        pocketBoost = pocketBoost,
                        patternMs = patternMs
                    )
                    if (!ok) {
                        activeDeviceAddress = null
                        activeDeviceName = null
                    }
                } catch (_: Exception) {
                }
            }
        }
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val relayExecutor = Executors.newSingleThreadExecutor()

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

                val address = activeDeviceAddress
                if (address == null) {
                    result.success(mapOf("delivered" to false, "reason" to "no_companion"))
                    return
                }

                relayExecutor.execute {
                    val delivered = transmitOffPhone(
                        address = address,
                        category = category,
                        title = title,
                        pocketBoost = pocketBoost,
                        patternMs = patternMs
                    )
                    if (!delivered) {
                        activeDeviceName = null
                        activeDeviceAddress = null
                    }
                    mainHandler.post {
                        result.success(
                            mapOf(
                                "delivered" to delivered,
                                if (!delivered) "reason" to "companion_unreachable" else "deviceName" to (activeDeviceName ?: "")
                            )
                        )
                    }
                }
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

    private fun transmitOffPhone(
        address: String,
        category: String,
        title: String,
        pocketBoost: Boolean,
        patternMs: LongArray
    ): Boolean {
        val payloadJson = JSONObject().apply {
            put("category", category)
            put("title", title)
            put("pocketBoostEnabled", pocketBoost)
            put("patternMs", JSONArray(patternMs.toList()))
        }.toString().toByteArray(Charsets.UTF_8)

        if (trySendWearOsDataLayerMessage(payloadJson)) {
            return true
        }
        return trySendBleImmediateAlert(address, pocketBoost)
    }

    private fun trySendWearOsDataLayerMessage(payload: ByteArray): Boolean {
        return try {
            val wearableCls = Class.forName("com.google.android.gms.wearable.Wearable")
            val tasksCls = Class.forName("com.google.android.gms.tasks.Tasks")
            val awaitMethod = tasksCls.getMethod("await", Class.forName("com.google.android.gms.tasks.Task"), Long::class.javaPrimitiveType, TimeUnit::class.java)

            val nodeClient = wearableCls.getMethod("getNodeClient", Context::class.java).invoke(null, context)
            val nodesTask = nodeClient.javaClass.getMethod("getConnectedNodes").invoke(nodeClient)
            @Suppress("UNCHECKED_CAST")
            val nodes = awaitMethod.invoke(null, nodesTask, 1500L, TimeUnit.MILLISECONDS) as? List<Any>
            if (nodes.isNullOrEmpty()) return false

            val msgClient = wearableCls.getMethod("getMessageClient", Context::class.java).invoke(null, context)
            val sendMethod = msgClient.javaClass.getMethod("sendMessage", String::class.java, String::class.java, ByteArray::class.java)
            var sentAny = false
            for (node in nodes) {
                val nodeId = node.javaClass.getMethod("getId").invoke(node) as? String ?: continue
                val sendTask = sendMethod.invoke(msgClient, nodeId, "/isyara/feelsound_alert", payload)
                awaitMethod.invoke(null, sendTask, 1500L, TimeUnit.MILLISECONDS)
                sentAny = true
            }
            sentAny
        } catch (_: Throwable) {
            false
        }
    }

    @SuppressLint("MissingPermission")
    @Suppress("DEPRECATION")
    private fun trySendBleImmediateAlert(address: String, pocketBoost: Boolean): Boolean {
        if (!hasBluetoothConnectPermission()) return false
        return try {
            val manager = context.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
            val device = manager?.adapter?.getRemoteDevice(address) ?: return false
            val latch = CountDownLatch(1)
            var writeTriggered = false

            val gatt = device.connectGatt(
                context,
                false,
                object : BluetoothGattCallback() {
                    override fun onConnectionStateChange(gatt: BluetoothGatt, status: Int, newState: Int) {
                        if (newState == BluetoothProfile.STATE_CONNECTED) {
                            gatt.discoverServices()
                        } else if (newState == BluetoothProfile.STATE_DISCONNECTED) {
                            latch.countDown()
                        }
                    }

                    override fun onServicesDiscovered(gatt: BluetoothGatt, status: Int) {
                        val svc = gatt.getService(IMMEDIATE_ALERT_SERVICE_UUID)
                        val chr = svc?.getCharacteristic(ALERT_LEVEL_CHAR_UUID)
                        if (chr != null) {
                            val alertLevel = byteArrayOf(if (pocketBoost) 0x02 else 0x01)
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                                gatt.writeCharacteristic(
                                    chr,
                                    alertLevel,
                                    BluetoothGattCharacteristic.WRITE_TYPE_NO_RESPONSE
                                )
                                writeTriggered = true
                            } else {
                                chr.value = alertLevel
                                writeTriggered = gatt.writeCharacteristic(chr)
                            }
                        }
                        latch.countDown()
                    }
                }
            )
            latch.await(1500L, TimeUnit.MILLISECONDS)
            gatt?.disconnect()
            gatt?.close()
            writeTriggered
        } catch (e: Exception) {
            Log.w(TAG, "BLE Immediate Alert skipped: ${e.message}")
            false
        }
    }

    fun release() {
        relayExecutor.shutdownNow()
    }
}
