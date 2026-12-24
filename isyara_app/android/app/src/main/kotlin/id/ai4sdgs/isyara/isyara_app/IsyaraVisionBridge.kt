package id.ai4sdgs.isyara.isyara_app

import android.content.Context
import android.graphics.Bitmap
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.util.Log
import com.google.mediapipe.framework.image.BitmapImageBuilder
import com.google.mediapipe.tasks.components.containers.NormalizedLandmark
import com.google.mediapipe.tasks.core.BaseOptions
import com.google.mediapipe.tasks.core.Delegate
import com.google.mediapipe.tasks.vision.core.RunningMode
import com.google.mediapipe.tasks.vision.facelandmarker.FaceLandmarker
import com.google.mediapipe.tasks.vision.handlandmarker.HandLandmarker
import com.google.mediapipe.tasks.vision.poselandmarker.PoseLandmarker
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.asin
import kotlin.math.atan2

/**
 * On-device MediaPipe Hands + Pose + Face (NMM) bridge tuned for smooth
 * real-time throughput on mid-range mobile SoCs (e.g. Helio G99 / Mali-G57):
 * - Single in-flight frame gate (drops stale camera frames instead of queuing lag)
 * - GPU delegate with automatic CPU fallback across Landmarkers
 * - Precomputed LUT integer YUV_420_888 -> 224px upright RGB conversion
 * - Conditional staggered Pose/Face NMM evaluation
 */
class IsyaraVisionBridge(private val context: Context) : MethodChannel.MethodCallHandler {
    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    private val isProcessing = AtomicBoolean(false)

    private var handLandmarker: HandLandmarker? = null
    private var handLandmarkerImage: HandLandmarker? = null
    private var poseLandmarker: PoseLandmarker? = null
    private var faceLandmarker: FaceLandmarker? = null
    private var isInitialized = false
    private var usingGpuDelegate = false
    private var frameCounter = 0
    private var emptyHandStreak = 0
    private var lastTimestampMs = 0L
    private var lastProcessedMs = 0L

    @Volatile private var currentThermalStatus = PowerManager.THERMAL_STATUS_NONE
    @Volatile private var minFrameIntervalMs = 50L // 20 FPS default
    private var thermalListenerRegistered = false
    private var powerManager: PowerManager? = null
    private val thermalListener = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
        PowerManager.OnThermalStatusChangedListener { status ->
            applyThermalState(status)
        }
    } else {
        null
    }

    private var cachedPixels = IntArray(0)
    private var reusableBitmap: Bitmap? = null
    private var lutKey = ""
    private var cachedDstW = 0
    private var cachedDstH = 0
    private var lutYIdx = IntArray(0)
    private var lutUvIdx = IntArray(0)

    private val lastPose18 = DoubleArray(18)
    private val lastPose2D = DoubleArray(14)
    private var lastBrowInnerUp = 0.0
    private var lastBrowOuterUp = 0.0
    private var lastBrowUp = 0.0
    private var lastBrowDown = 0.0
    private var lastMouthSmile = 0.0
    private var lastJawOpen = 0.0
    private var lastEyeSquint = 0.0
    private var lastHeadPitch = 0.0
    private var lastHeadYaw = 0.0
    private var lastHeadRoll = 0.0
    private var lastFaceConfidence = 0.0
    private var lastForeheadY = 0.0
    private var lastChinY = 0.0
    private var lastFaceCenterX = 0.5
    private var lastFaceCenterY = 0.35

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "init" -> initLandmarkers(result)
            "processFrame" -> processFrame(call, result)
            "dispose" -> {
                dispose()
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    private fun createHandLandmarker(
        useGpu: Boolean,
        runningMode: RunningMode = RunningMode.VIDEO
    ): HandLandmarker {
        val baseBuilder = BaseOptions.builder()
            .setModelAssetPath("hand_landmarker.task")
        if (useGpu) {
            baseBuilder.setDelegate(Delegate.GPU)
        }
        val minConf = if (runningMode == RunningMode.IMAGE) 0.12f else 0.15f
        val optsBuilder = HandLandmarker.HandLandmarkerOptions.builder()
            .setBaseOptions(baseBuilder.build())
            .setNumHands(2)
            .setMinHandDetectionConfidence(minConf)
            .setMinHandPresenceConfidence(minConf)
            .setRunningMode(runningMode)
        if (runningMode != RunningMode.IMAGE) {
            optsBuilder.setMinTrackingConfidence(0.15f)
        }
        return HandLandmarker.createFromOptions(context, optsBuilder.build())
    }

    private fun createPoseLandmarker(useGpu: Boolean): PoseLandmarker {
        val baseBuilder = BaseOptions.builder()
            .setModelAssetPath("pose_landmarker_lite.task")
        if (useGpu) {
            baseBuilder.setDelegate(Delegate.GPU)
        }
        val opts = PoseLandmarker.PoseLandmarkerOptions.builder()
            .setBaseOptions(baseBuilder.build())
            .setNumPoses(1)
            .setMinPoseDetectionConfidence(0.45f)
            .setRunningMode(RunningMode.VIDEO)
            .build()
        return PoseLandmarker.createFromOptions(context, opts)
    }

    private fun createFaceLandmarker(useGpu: Boolean): FaceLandmarker {
        val baseBuilder = BaseOptions.builder()
            .setModelAssetPath("face_landmarker.task")
        if (useGpu) {
            baseBuilder.setDelegate(Delegate.GPU)
        }
        val opts = FaceLandmarker.FaceLandmarkerOptions.builder()
            .setBaseOptions(baseBuilder.build())
            .setNumFaces(1)
            .setOutputFaceBlendshapes(true)
            .setOutputFacialTransformationMatrixes(true)
            .setRunningMode(RunningMode.VIDEO)
            .build()
        return FaceLandmarker.createFromOptions(context, opts)
    }

    private fun applyThermalState(status: Int) {
        currentThermalStatus = status
        minFrameIntervalMs = when {
            status >= PowerManager.THERMAL_STATUS_SEVERE -> 125L // 8 FPS
            status == PowerManager.THERMAL_STATUS_MODERATE -> 83L // 12 FPS
            else -> 50L // 20 FPS (NONE / LIGHT)
        }
        // Automatically demote from GPU delegate back to CPU under sustained SEVERE+ throttling
        if (usingGpuDelegate && status >= PowerManager.THERMAL_STATUS_SEVERE) {
            executor.execute {
                try {
                    handLandmarker?.close()
                    handLandmarker = createHandLandmarker(useGpu = false, runningMode = RunningMode.VIDEO)
                    usingGpuDelegate = false
                    Log.w("IsyaraVisionBridge", "Thermal Governor demoted HandLandmarker GPU -> CPU")
                } catch (_: Throwable) {
                }
            }
        }
    }

    private fun refreshThermalHeadroom() {
        val pm = powerManager ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            var status = pm.currentThermalStatus
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                try {
                    val headroom = pm.getThermalHeadroom(5)
                    if (!headroom.isNaN() && headroom >= 1.0f && status < PowerManager.THERMAL_STATUS_SEVERE) {
                        status = PowerManager.THERMAL_STATUS_SEVERE
                    } else if (!headroom.isNaN() && headroom >= 0.85f && status < PowerManager.THERMAL_STATUS_MODERATE) {
                        status = PowerManager.THERMAL_STATUS_MODERATE
                    }
                } catch (_: Throwable) {
                }
            }
            applyThermalState(status)
        }
    }

    private fun initLandmarkers(result: MethodChannel.Result) {
        if (isInitialized) {
            result.success(true)
            return
        }
        executor.execute {
            try {
                powerManager = context.getSystemService(Context.POWER_SERVICE) as? PowerManager
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && !thermalListenerRegistered) {
                    thermalListener?.let { listener ->
                        try {
                            powerManager?.addThermalStatusListener(executor, listener)
                            thermalListenerRegistered = true
                        } catch (_: Throwable) {
                        }
                    }
                    refreshThermalHeadroom()
                }

                // Prefer GPU delegate when thermal status allows; automatic CPU fallback on failure
                val preferGpu = currentThermalStatus < PowerManager.THERMAL_STATUS_SEVERE
                if (preferGpu) {
                    try {
                        handLandmarker = createHandLandmarker(useGpu = true, runningMode = RunningMode.VIDEO)
                        usingGpuDelegate = true
                    } catch (gpuErr: Throwable) {
                        Log.w("IsyaraVisionBridge", "GPU delegate unavailable, falling back to CPU", gpuErr)
                        handLandmarker = createHandLandmarker(useGpu = false, runningMode = RunningMode.VIDEO)
                        usingGpuDelegate = false
                    }
                } else {
                    handLandmarker = createHandLandmarker(useGpu = false, runningMode = RunningMode.VIDEO)
                    usingGpuDelegate = false
                }

                handLandmarkerImage = createHandLandmarker(useGpu = false, runningMode = RunningMode.IMAGE)
                poseLandmarker = createPoseLandmarker(useGpu = false)
                faceLandmarker = createFaceLandmarker(useGpu = false)

                isInitialized = true
                mainHandler.post { result.success(true) }
            } catch (t: Throwable) {
                Log.e("IsyaraVisionBridge", "initLandmarkers failed", t)
                isInitialized = false
                mainHandler.post { result.success(false) }
            }
        }
    }

    private fun processFrame(call: MethodCall, result: MethodChannel.Result) {
        if (!isInitialized) {
            result.success(null)
            return
        }
        val nowUptime = SystemClock.uptimeMillis()
        if ((nowUptime - lastProcessedMs) < minFrameIntervalMs) {
            result.success(null)
            return
        }
        if (!isProcessing.compareAndSet(false, true)) {
            result.success(null)
            return
        }
        lastProcessedMs = nowUptime
        val width = call.argument<Int>("width") ?: 0
        val height = call.argument<Int>("height") ?: 0
        val rotation = call.argument<Int>("rotation") ?: 0
        val isFrontCamera = call.argument<Boolean>("isFrontCamera") ?: true
        val needFaceNmm = call.argument<Boolean>("needFaceNmm") ?: false
        val needPose = call.argument<Boolean>("needPose") ?: false
        val yBytes = call.argument<ByteArray>("yBytes")
        val uBytes = call.argument<ByteArray>("uBytes")
        val vBytes = call.argument<ByteArray>("vBytes")
        val yRowStride = call.argument<Int>("yRowStride") ?: width
        val uvRowStride = call.argument<Int>("uvRowStride") ?: (width / 2)
        val uvPixelStride = call.argument<Int>("uvPixelStride") ?: 1

        if (width <= 0 || height <= 0 || yBytes == null || uBytes == null || vBytes == null) {
            isProcessing.set(false)
            result.success(null)
            return
        }

        val frameStartMs = SystemClock.uptimeMillis()
        executor.execute {
            try {
                val bitmap = yuv420ToRotatedRgbBitmap(
                    srcW = width,
                    srcH = height,
                    rotation = rotation,
                    isFrontCamera = isFrontCamera,
                    yBytes = yBytes,
                    uBytes = uBytes,
                    vBytes = vBytes,
                    yRowStride = yRowStride,
                    uvRowStride = uvRowStride,
                    uvPixelStride = uvPixelStride
                )

                val timestampMs = maxOf(lastTimestampMs + 1L, SystemClock.uptimeMillis())
                lastTimestampMs = timestampMs

                val mpImage = BitmapImageBuilder(bitmap).build()
                val features = DoubleArray(144)
                val hands2D = ArrayList<List<Double>>(2)
                val hands3D = ArrayList<List<Double>>(2)
                val handednessLabels = ArrayList<String>(2)

                // 1. Hands (up to 2 hands * 21 landmarks * 3 = 126) via VIDEO tracking
                //    with stateless IMAGE-mode fallback to catch sideways/pointing fingers
                var handResult = handLandmarker?.detectForVideo(mpImage, timestampMs)
                if (handResult == null || handResult.landmarks().isEmpty()) {
                    emptyHandStreak++
                    val allowImageFallback =
                        currentThermalStatus < PowerManager.THERMAL_STATUS_MODERATE
                    if (allowImageFallback && emptyHandStreak % 2 == 1) {
                        val fallback = handLandmarkerImage?.detect(mpImage)
                        if (fallback != null && fallback.landmarks().isNotEmpty()) {
                            handResult = fallback
                            emptyHandStreak = 0
                        }
                    }
                } else {
                    emptyHandStreak = 0
                }
                if (handResult != null) {
                    val hands = handResult.landmarks()
                    val handCats = handResult.handedness()
                    val count = minOf(2, hands.size)
                    val resolved = ArrayList<Pair<String, List<NormalizedLandmark>>>(count)

                    for (h in 0 until count) {
                        val lmList = hands[h]
                        var label = handCats.getOrNull(h)?.firstOrNull()?.categoryName() ?: ""
                        // Because bitmap is pre-mirrored for selfie preview, MediaPipe's internal
                        // mirror convention flips its output categoryName on front camera.
                        if (isFrontCamera) {
                            label = when (label) {
                                "Right" -> "Left"
                                "Left" -> "Right"
                                else -> label
                            }
                        }
                        if (label != "Right" && label != "Left") {
                            val wristX = if (lmList.isNotEmpty()) lmList[0].x().toDouble() else 0.5
                            label = if (isFrontCamera) {
                                if (wristX >= 0.5) "Right" else "Left"
                            } else {
                                if (wristX < 0.5) "Right" else "Left"
                            }
                        }
                        resolved.add(Pair(label, lmList))
                    }

                    // Disambiguate if both hands received the same noisy handedness label
                    if (resolved.size == 2 && resolved[0].first == resolved[1].first) {
                        val wx0 = if (resolved[0].second.isNotEmpty()) resolved[0].second[0].x().toDouble() else 0.5
                        val wx1 = if (resolved[1].second.isNotEmpty()) resolved[1].second[0].x().toDouble() else 0.5
                        val rightIdx = if (isFrontCamera) {
                            if (wx0 >= wx1) 0 else 1
                        } else {
                            if (wx0 <= wx1) 0 else 1
                        }
                        val leftIdx = 1 - rightIdx
                        resolved[rightIdx] = Pair("Right", resolved[rightIdx].second)
                        resolved[leftIdx] = Pair("Left", resolved[leftIdx].second)
                    }

                    // Populate display lists + canonical features slots ([0..62]=Right, [63..125]=Left)
                    for (pair in resolved) {
                        val label = pair.first
                        val lmList = pair.second
                        val slotOffset = if (label == "Left") 63 else 0
                        val pts2D = ArrayList<Double>(42)
                        val pts3D = ArrayList<Double>(63)
                        for (i in 0 until minOf(21, lmList.size)) {
                            val lm = lmList[i]
                            val lx = lm.x().toDouble()
                            val ly = lm.y().toDouble()
                            val lz = lm.z().toDouble()
                            features[slotOffset + i * 3] = lx
                            features[slotOffset + i * 3 + 1] = ly
                            features[slotOffset + i * 3 + 2] = lz
                            pts2D.add(lx)
                            pts2D.add(ly)
                            pts3D.add(lx)
                            pts3D.add(ly)
                            pts3D.add(lz)
                        }
                        hands2D.add(pts2D)
                        hands3D.add(pts3D)
                        handednessLabels.add(label)
                    }
                }

                val curFrame = frameCounter++
                if (curFrame % 30 == 0) {
                    refreshThermalHeadroom()
                }
                val isCriticalThermal =
                    currentThermalStatus >= PowerManager.THERMAL_STATUS_CRITICAL

                // 2. Staggered Upper Pose (suspended at CRITICAL thermal state)
                if (!isCriticalThermal && needPose && (curFrame % 12 == 2)) {
                    val poseResult = poseLandmarker?.detectForVideo(mpImage, timestampMs)
                    if (poseResult != null && poseResult.landmarks().isNotEmpty()) {
                        val pose = poseResult.landmarks()[0]
                        val upperIndices = intArrayOf(11, 12, 13, 14, 15, 16)
                        for (idxPos in upperIndices.indices) {
                            val lmIdx = upperIndices[idxPos]
                            if (lmIdx < pose.size) {
                                val lm = pose[lmIdx]
                                lastPose18[idxPos * 3] = lm.x().toDouble()
                                lastPose18[idxPos * 3 + 1] = lm.y().toDouble()
                                lastPose18[idxPos * 3 + 2] = lm.z().toDouble()
                            }
                        }
                        val pose2dIndices = intArrayOf(0, 11, 12, 13, 14, 15, 16)
                        for (idxPos in pose2dIndices.indices) {
                            val lmIdx = pose2dIndices[idxPos]
                            if (lmIdx < pose.size) {
                                val lm = pose[lmIdx]
                                lastPose2D[idxPos * 2] = lm.x().toDouble()
                                lastPose2D[idxPos * 2 + 1] = lm.y().toDouble()
                            }
                        }
                    } else {
                        lastPose18.fill(0.0)
                        lastPose2D.fill(0.0)
                    }
                }
                for (i in 0 until 18) {
                    features[126 + i] = lastPose18[i]
                }

                // 3. Conditional Face NMM (suspended at CRITICAL thermal state)
                val faceInterval = if (needFaceNmm) 4 else 20
                if (!isCriticalThermal && curFrame % faceInterval == 0) {
                    var browInnerUp = 0.0
                    var browOuterUpSum = 0.0
                    var browOuterCount = 0
                    var browDownSum = 0.0
                    var browDownCount = 0
                    var mouthSmileSum = 0.0
                    var mouthSmileCount = 0
                    var jawOpen = 0.0
                    var eyeSquintSum = 0.0
                    var eyeSquintCount = 0
                    var headPitch = 0.0
                    var headYaw = 0.0
                    var headRoll = 0.0
                    var faceConfidence = 0.0
                    var foreheadY = 0.0
                    var chinY = 0.0
                    var faceCenterX = 0.5
                    var faceCenterY = 0.35

                    val faceResult = faceLandmarker?.detectForVideo(mpImage, timestampMs)
                    if (faceResult != null && faceResult.faceLandmarks().isNotEmpty()) {
                        faceConfidence = 0.9
                        val faceLms = faceResult.faceLandmarks()[0]
                        if (faceLms.size > 152) {
                            foreheadY = faceLms[10].y().toDouble()
                            chinY = faceLms[152].y().toDouble()
                            faceCenterX = faceLms[1].x().toDouble()
                            faceCenterY = faceLms[1].y().toDouble()
                        }

                        val blendOpt = faceResult.faceBlendshapes()
                        if (blendOpt.isPresent && blendOpt.get().isNotEmpty()) {
                            val cats = blendOpt.get()[0]
                            for (c in cats) {
                                val score = c.score().toDouble()
                                when (c.categoryName()) {
                                    "browInnerUp" -> browInnerUp = score
                                    "browOuterUpLeft", "browOuterUpRight" -> {
                                        browOuterUpSum += score
                                        browOuterCount++
                                    }
                                    "browDownLeft", "browDownRight" -> {
                                        browDownSum += score
                                        browDownCount++
                                    }
                                    "mouthSmileLeft", "mouthSmileRight" -> {
                                        mouthSmileSum += score
                                        mouthSmileCount++
                                    }
                                    "jawOpen" -> jawOpen = score
                                    "eyeSquintLeft", "eyeSquintRight" -> {
                                        eyeSquintSum += score
                                        eyeSquintCount++
                                    }
                                }
                            }
                        }

                        val matOpt = faceResult.facialTransformationMatrixes()
                        if (matOpt.isPresent && matOpt.get().isNotEmpty()) {
                            val m = matOpt.get()[0]
                            if (m.size >= 11) {
                                headPitch = Math.toDegrees(asin((-m[6]).toDouble().coerceIn(-1.0, 1.0)))
                                headYaw = Math.toDegrees(atan2(m[2].toDouble(), m[10].toDouble()))
                                headRoll = Math.toDegrees(atan2(m[4].toDouble(), m[5].toDouble()))
                            }
                        }
                    }

                    val browOuterAvg = if (browOuterCount > 0) browOuterUpSum / browOuterCount else 0.0
                    lastBrowInnerUp = browInnerUp
                    lastBrowOuterUp = browOuterAvg
                    lastBrowUp = maxOf(browInnerUp, browOuterAvg)
                    lastBrowDown = if (browDownCount > 0) browDownSum / browDownCount else 0.0
                    lastMouthSmile = if (mouthSmileCount > 0) mouthSmileSum / mouthSmileCount else 0.0
                    lastJawOpen = jawOpen
                    lastEyeSquint = if (eyeSquintCount > 0) eyeSquintSum / eyeSquintCount else 0.0
                    lastHeadPitch = headPitch
                    lastHeadYaw = headYaw
                    lastHeadRoll = headRoll
                    lastFaceConfidence = faceConfidence
                    lastForeheadY = foreheadY
                    lastChinY = chinY
                    lastFaceCenterX = faceCenterX
                    lastFaceCenterY = faceCenterY
                }

                val payload = hashMapOf<String, Any>(
                    "features144" to features.toList(),
                    "hands2D" to hands2D,
                    "hands3D" to hands3D,
                    "handedness" to handednessLabels,
                    "pose2D" to lastPose2D.toList(),
                    "imageWidth" to bitmap.width,
                    "imageHeight" to bitmap.height,
                    "browInnerUp" to lastBrowInnerUp,
                    "browOuterUp" to lastBrowOuterUp,
                    "browUp" to lastBrowUp,
                    "browDown" to lastBrowDown,
                    "mouthSmile" to lastMouthSmile,
                    "jawOpen" to lastJawOpen,
                    "eyeSquint" to lastEyeSquint,
                    "headPitch" to lastHeadPitch,
                    "headYaw" to lastHeadYaw,
                    "headRoll" to lastHeadRoll,
                    "faceConfidence" to lastFaceConfidence,
                    "foreheadY" to lastForeheadY,
                    "chinY" to lastChinY,
                    "faceCenterX" to lastFaceCenterX,
                    "faceCenterY" to lastFaceCenterY,
                    "latencyMs" to (SystemClock.uptimeMillis() - frameStartMs).toInt()
                )
                mainHandler.post { result.success(payload) }
            } catch (t: Throwable) {
                Log.e("IsyaraVisionBridge", "processFrame failed", t)
                mainHandler.post { result.success(null) }
            } finally {
                isProcessing.set(false)
            }
        }
    }

    /**
     * Precomputed LUT integer YUV_420_888 -> upright downscaled ARGB Bitmap (max 480px).
     * Eliminates per-pixel floating-point math, NV21 copy, JPEG compression, and Bitmap copy.
     */
    private fun yuv420ToRotatedRgbBitmap(
        srcW: Int,
        srcH: Int,
        rotation: Int,
        isFrontCamera: Boolean,
        yBytes: ByteArray,
        uBytes: ByteArray,
        vBytes: ByteArray,
        yRowStride: Int,
        uvRowStride: Int,
        uvPixelStride: Int
    ): Bitmap {
        val normRot = ((rotation % 360) + 360) % 360
        val key = "${srcW}x${srcH}_r${normRot}_f${isFrontCamera}_ys${yRowStride}_uvs${uvRowStride}_uvp$uvPixelStride"

        if (key != lutKey) {
            val uprightW = if (normRot == 90 || normRot == 270) srcH else srcW
            val uprightH = if (normRot == 90 || normRot == 270) srcW else srcH
            val maxSide = maxOf(uprightW, uprightH).coerceAtLeast(1)
            val scale = if (maxSide > 480) 480.0 / maxSide else 1.0
            cachedDstW = maxOf(2, (uprightW * scale).toInt() and 0x7FFFFFFE)
            cachedDstH = maxOf(2, (uprightH * scale).toInt() and 0x7FFFFFFE)
            val total = cachedDstW * cachedDstH
            lutYIdx = IntArray(total)
            lutUvIdx = IntArray(total)

            var pos = 0
            for (dy in 0 until cachedDstH) {
                val uy = (dy + 0.5) / cachedDstH
                for (dx in 0 until cachedDstW) {
                    val nx = (dx + 0.5) / cachedDstW
                    val ux = if (isFrontCamera) (1.0 - nx) else nx
                    val sxn: Double
                    val syn: Double
                    when (normRot) {
                        90 -> {
                            sxn = uy
                            syn = 1.0 - ux
                        }
                        180 -> {
                            sxn = 1.0 - ux
                            syn = 1.0 - uy
                        }
                        270 -> {
                            sxn = 1.0 - uy
                            syn = ux
                        }
                        else -> {
                            sxn = ux
                            syn = uy
                        }
                    }
                    val sx = (sxn * srcW).toInt().coerceIn(0, srcW - 1)
                    val sy = (syn * srcH).toInt().coerceIn(0, srcH - 1)
                    lutYIdx[pos] = sy * yRowStride + sx
                    lutUvIdx[pos] = (sy shr 1) * uvRowStride + (sx shr 1) * uvPixelStride
                    pos++
                }
            }
            lutKey = key
        }

        val dstW = cachedDstW
        val dstH = cachedDstH
        val total = dstW * dstH
        if (cachedPixels.size < total) {
            cachedPixels = IntArray(total)
        }
        val existing = reusableBitmap
        val bmp = if (existing != null && existing.width == dstW && existing.height == dstH) {
            existing
        } else {
            existing?.recycle()
            Bitmap.createBitmap(dstW, dstH, Bitmap.Config.ARGB_8888).also {
                reusableBitmap = it
            }
        }

        val ySize = yBytes.size
        val uSize = uBytes.size
        val vSize = vBytes.size

        for (i in 0 until total) {
            val yIdx = lutYIdx[i]
            val uvIdx = lutUvIdx[i]
            val yVal = if (yIdx < ySize) (yBytes[yIdx].toInt() and 0xFF) else 0
            val uVal = (if (uvIdx < uSize) (uBytes[uvIdx].toInt() and 0xFF) else 128) - 128
            val vVal = (if (uvIdx < vSize) (vBytes[uvIdx].toInt() and 0xFF) else 128) - 128

            val yScaled = 1192 * maxOf(0, yVal - 16)
            var r = (yScaled + 1634 * vVal) shr 10
            var g = (yScaled - 833 * vVal - 400 * uVal) shr 10
            var b = (yScaled + 2066 * uVal) shr 10
            if (r < 0) r = 0 else if (r > 255) r = 255
            if (g < 0) g = 0 else if (g > 255) g = 255
            if (b < 0) b = 0 else if (b > 255) b = 255

            cachedPixels[i] = (0xFF shl 24) or (r shl 16) or (g shl 8) or b
        }

        bmp.setPixels(cachedPixels, 0, dstW, 0, 0, dstW, dstH)
        return bmp
    }

    fun dispose() {
        isInitialized = false
        emptyHandStreak = 0
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && thermalListenerRegistered) {
            thermalListener?.let { listener ->
                try {
                    powerManager?.removeThermalStatusListener(listener)
                } catch (_: Throwable) {
                }
            }
            thermalListenerRegistered = false
        }
        try {
            handLandmarker?.close()
            handLandmarkerImage?.close()
            poseLandmarker?.close()
            faceLandmarker?.close()
        } catch (_: Exception) {
        }
        handLandmarker = null
        handLandmarkerImage = null
        poseLandmarker = null
        faceLandmarker = null
        reusableBitmap?.recycle()
        reusableBitmap = null
    }
}
