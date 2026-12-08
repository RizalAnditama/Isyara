package id.ai4sdgs.isyara.isyara_app

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageFormat
import android.graphics.Matrix
import android.graphics.Rect
import android.graphics.YuvImage
import android.os.Handler
import android.os.Looper
import com.google.mediapipe.framework.image.BitmapImageBuilder
import com.google.mediapipe.tasks.core.BaseOptions
import com.google.mediapipe.tasks.vision.core.RunningMode
import com.google.mediapipe.tasks.vision.facelandmarker.FaceLandmarker
import com.google.mediapipe.tasks.vision.handlandmarker.HandLandmarker
import com.google.mediapipe.tasks.vision.poselandmarker.PoseLandmarker
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors
import kotlin.math.asin
import kotlin.math.atan2

/**
 * On-device MediaPipe Hands + Pose + Face (NMM) bridge.
 * Processes YUV camera frames strictly in RAM and returns only anonymous
 * 144-dim landmark vectors + 2D overlay points + NMM signals. Zero disk writes.
 */
class IsyaraVisionBridge(private val context: Context) : MethodChannel.MethodCallHandler {
    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    private var handLandmarker: HandLandmarker? = null
    private var poseLandmarker: PoseLandmarker? = null
    private var faceLandmarker: FaceLandmarker? = null
    private var isInitialized = false
    private var frameCounter = 0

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

    private fun initLandmarkers(result: MethodChannel.Result) {
        if (isInitialized) {
            result.success(true)
            return
        }
        executor.execute {
            try {
                val handOpts = HandLandmarker.HandLandmarkerOptions.builder()
                    .setBaseOptions(
                        BaseOptions.builder().setModelAssetPath("hand_landmarker.task").build()
                    )
                    .setNumHands(2)
                    .setMinHandDetectionConfidence(0.40f)
                    .setMinHandPresenceConfidence(0.40f)
                    .setMinTrackingConfidence(0.40f)
                    .setRunningMode(RunningMode.IMAGE)
                    .build()
                handLandmarker = HandLandmarker.createFromOptions(context, handOpts)

                val poseOpts = PoseLandmarker.PoseLandmarkerOptions.builder()
                    .setBaseOptions(
                        BaseOptions.builder().setModelAssetPath("pose_landmarker_lite.task").build()
                    )
                    .setNumPoses(1)
                    .setMinPoseDetectionConfidence(0.45f)
                    .setRunningMode(RunningMode.IMAGE)
                    .build()
                poseLandmarker = PoseLandmarker.createFromOptions(context, poseOpts)

                val faceOpts = FaceLandmarker.FaceLandmarkerOptions.builder()
                    .setBaseOptions(
                        BaseOptions.builder().setModelAssetPath("face_landmarker.task").build()
                    )
                    .setNumFaces(1)
                    .setOutputFaceBlendshapes(true)
                    .setOutputFacialTransformationMatrixes(true)
                    .setRunningMode(RunningMode.IMAGE)
                    .build()
                faceLandmarker = FaceLandmarker.createFromOptions(context, faceOpts)

                isInitialized = true
                mainHandler.post { result.success(true) }
            } catch (e: Exception) {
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
        val width = call.argument<Int>("width") ?: 0
        val height = call.argument<Int>("height") ?: 0
        val rotation = call.argument<Int>("rotation") ?: 0
        val isFrontCamera = call.argument<Boolean>("isFrontCamera") ?: true
        val yBytes = call.argument<ByteArray>("yBytes")
        val uBytes = call.argument<ByteArray>("uBytes")
        val vBytes = call.argument<ByteArray>("vBytes")
        val yRowStride = call.argument<Int>("yRowStride") ?: width
        val uvRowStride = call.argument<Int>("uvRowStride") ?: (width / 2)
        val uvPixelStride = call.argument<Int>("uvPixelStride") ?: 1

        if (width <= 0 || height <= 0 || yBytes == null || uBytes == null || vBytes == null) {
            result.success(null)
            return
        }

        executor.execute {
            var rawBitmap: Bitmap? = null
            var rotatedBitmap: Bitmap? = null
            try {
                val nv21 = yuv420ToNv21(
                    width,
                    height,
                    yBytes,
                    uBytes,
                    vBytes,
                    yRowStride,
                    uvRowStride,
                    uvPixelStride
                )
                val yuvImage = YuvImage(nv21, ImageFormat.NV21, width, height, null)
                val jpegStream = ByteArrayOutputStream()
                yuvImage.compressToJpeg(Rect(0, 0, width, height), 75, jpegStream)
                val jpegBytes = jpegStream.toByteArray()
                rawBitmap = BitmapFactory.decodeByteArray(jpegBytes, 0, jpegBytes.size)
                    ?: run {
                        mainHandler.post { result.success(null) }
                        return@execute
                    }

                val matrix = Matrix().apply {
                    if (rotation != 0) {
                        postRotate(rotation.toFloat())
                    }
                    if (isFrontCamera) {
                        postScale(-1f, 1f)
                    }
                }
                rotatedBitmap = if (rotation != 0 || isFrontCamera) {
                    Bitmap.createBitmap(
                        rawBitmap,
                        0,
                        0,
                        rawBitmap.width,
                        rawBitmap.height,
                        matrix,
                        true
                    )
                } else {
                    rawBitmap
                }

                val mpImage = BitmapImageBuilder(rotatedBitmap).build()
                val features = DoubleArray(144)
                val hands2D = ArrayList<List<Double>>(2)
                val hands3D = ArrayList<List<Double>>(2)

                // 1. Hands (up to 2 hands * 21 landmarks * 3 = 126) on every frame
                val handResult = handLandmarker?.detect(mpImage)
                if (handResult != null) {
                    val hands = handResult.landmarks()
                    for (h in 0 until minOf(2, hands.size)) {
                        val lmList = hands[h]
                        val base = h * 63
                        val pts2D = ArrayList<Double>(42)
                        val pts3D = ArrayList<Double>(63)
                        for (i in 0 until minOf(21, lmList.size)) {
                            val lm = lmList[i]
                            val lx = lm.x().toDouble()
                            val ly = lm.y().toDouble()
                            val lz = lm.z().toDouble()
                            features[base + i * 3] = lx
                            features[base + i * 3 + 1] = ly
                            features[base + i * 3 + 2] = lz
                            pts2D.add(lx)
                            pts2D.add(ly)
                            pts3D.add(lx)
                            pts3D.add(ly)
                            pts3D.add(lz)
                        }
                        hands2D.add(pts2D)
                        hands3D.add(pts3D)
                    }
                }

                val runHeavyModels = (frameCounter % 2 == 0)
                frameCounter++

                // 2. Upper Pose (landmarks 11..16 = 18 floats, plus 2D 7 keypoints) every 2nd frame
                if (runHeavyModels) {
                    lastPose2D.fill(0.0)
                    val poseResult = poseLandmarker?.detect(mpImage)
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
                    }
                }
                for (i in 0 until 18) {
                    features[126 + i] = lastPose18[i]
                }

                // 3. Face Non-Manual Markers (NMM: detailed blendshapes + 3D Euler + anchors) every 2nd frame
                if (runHeavyModels) {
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

                    val faceResult = faceLandmarker?.detect(mpImage)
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
                    "pose2D" to lastPose2D.toList(),
                    "imageWidth" to rotatedBitmap.width,
                    "imageHeight" to rotatedBitmap.height,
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
                    "faceCenterY" to lastFaceCenterY
                )
                mainHandler.post { result.success(payload) }
            } catch (e: Exception) {
                mainHandler.post { result.success(null) }
            } finally {
                if (rotatedBitmap != null && rotatedBitmap != rawBitmap) {
                    rotatedBitmap.recycle()
                }
                rawBitmap?.recycle()
            }
        }
    }

    private fun yuv420ToNv21(
        width: Int,
        height: Int,
        y: ByteArray,
        u: ByteArray,
        v: ByteArray,
        yRowStride: Int,
        uvRowStride: Int,
        uvPixelStride: Int
    ): ByteArray {
        val nv21 = ByteArray(width * height * 3 / 2)
        var pos = 0
        for (row in 0 until height) {
            val srcOffset = row * yRowStride
            val len = minOf(width, y.size - srcOffset)
            if (len > 0) {
                System.arraycopy(y, srcOffset, nv21, pos, len)
            }
            pos += width
        }
        val uvHeight = height / 2
        val uvWidth = width / 2
        for (row in 0 until uvHeight) {
            for (col in 0 until uvWidth) {
                val uvIdx = row * uvRowStride + col * uvPixelStride
                val vVal = if (uvIdx < v.size) v[uvIdx] else 128.toByte()
                val uVal = if (uvIdx < u.size) u[uvIdx] else 128.toByte()
                if (pos + 1 < nv21.size) {
                    nv21[pos++] = vVal
                    nv21[pos++] = uVal
                }
            }
        }
        return nv21
    }

    fun dispose() {
        isInitialized = false
        try {
            handLandmarker?.close()
            poseLandmarker?.close()
            faceLandmarker?.close()
        } catch (_: Exception) {
        }
        handLandmarker = null
        poseLandmarker = null
        faceLandmarker = null
    }
}
