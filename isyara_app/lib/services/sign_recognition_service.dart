import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

import '../data/bisindo_curriculum.dart';
import '../models/bisindo_handshape.dart';
import '../models/bisindo_word.dart';
import '../models/recognition_models.dart';
import 'fast_dtw_engine.dart';

class _InferenceRequest {
  final List<List<double>> frames30;
  final SendPort replyTo;

  const _InferenceRequest(this.frames30, this.replyTo);
}

class _InferenceResponse {
  final int classIndex;
  final double confidence;

  const _InferenceResponse(this.classIndex, this.confidence);
}

class _HeadPoseSample {
  final int timestampMs;
  final double pitch;
  final double yaw;
  final double roll;

  const _HeadPoseSample({
    required this.timestampMs,
    required this.pitch,
    required this.yaw,
    required this.roll,
  });
}

/// Persistent Dart Isolate entry point for Bi-GRU TFLite sequence inference.
/// Keeps UI thread strictly at 60 FPS.
void _bisindoInferenceIsolateMain(Map<String, dynamic> initArgs) {
  final SendPort mainSendPort = initArgs['sendPort'] as SendPort;
  final Uint8List modelBytes = initArgs['modelBytes'] as Uint8List;
  final int numClasses = initArgs['numClasses'] as int;

  Interpreter? interpreter;
  try {
    final options = InterpreterOptions()..threads = 2;
    interpreter = Interpreter.fromBuffer(modelBytes, options: options);
  } catch (e) {
    debugPrint('BISINDO Isolate Interpreter init failed: $e');
  }

  final receivePort = ReceivePort();
  mainSendPort.send(receivePort.sendPort);

  receivePort.listen((message) {
    if (message is _InferenceRequest) {
      if (interpreter == null) {
        message.replyTo.send(const _InferenceResponse(0, 0.0));
        return;
      }
      try {
        // Shape: [1, 30, 144]
        final input = [message.frames30];
        final output = [List<double>.filled(numClasses, 0.0)];
        interpreter.run(input, output);
        final probs = output[0];
        var bestIdx = 0;
        var bestVal = -1.0;
        for (var i = 0; i < probs.length; i++) {
          if (probs[i] > bestVal) {
            bestVal = probs[i];
            bestIdx = i;
          }
        }
        message.replyTo.send(_InferenceResponse(bestIdx, bestVal));
      } catch (e) {
        debugPrint('BISINDO Isolate inference error: $e');
        message.replyTo.send(const _InferenceResponse(0, 0.0));
      }
    } else if (message == 'dispose') {
      interpreter?.close();
      receivePort.close();
    }
  });
}

/// On-device BISINDO Sign Recognition Service:
/// - Streams YUV camera frames strictly in RAM to native MediaPipe Hands/Pose/Face via MethodChannel('isyara/vision')
/// - Tracks 3D hands (up to 2), upper-body pose, and Face blendshapes + Head Nod/Shake NMM
/// - Emits real-time PracticeFeedback (accuracy 0..100 + specific error diagnostic) every frame
/// - Runs TFLite Bi-GRU sequence model inside a background Dart Isolate + Few-Shot FastDTW
class SignRecognitionService {
  static const MethodChannel _visionChannel = MethodChannel('isyara/vision');
  static const int _modelWindowFrames = 30;
  static const int _featureDim = 144;

  final FastDtwEngine _fastDtw = const FastDtwEngine();

  bool _initialized = false;
  bool _nativeBridgeReady = false;
  bool _isModelLoaded = false;
  bool _busyProcessingFrame = false;

  Isolate? _isolate;
  SendPort? _isolateSendPort;
  List<String> _labels = [];

  final List<LandmarkFrame> _frameBuffer = [];
  final List<NmmMarker> _nmmHistory = [];
  final List<_HeadPoseSample> _headHistory = [];
  final Map<String, List<HandLandmark3D>> _smoothedHandsByLabel = {};
  double? _baselinePitch;
  double? _baselineYaw;
  double _smoothedAccuracy = 0.0;
  double _windowBestZoneScore = 0.0;
  double _windowPeakAccuracy = 0.0;
  int _goodFrameStreak = 0;
  int _targetMotionWindows = 0;

  final StreamController<LandmarkFrame> _landmarkController =
      StreamController<LandmarkFrame>.broadcast();
  final StreamController<SignRecognitionResult> _resultController =
      StreamController<SignRecognitionResult>.broadcast();
  final StreamController<PracticeFeedback> _feedbackController =
      StreamController<PracticeFeedback>.broadcast();

  List<CustomDialectEntry> _customDialects = [];
  bool _adaptivePace = true;
  bool _swapHandedness = false;
  BisindoWord? _targetWord;

  Stream<LandmarkFrame> get landmarkStream => _landmarkController.stream;
  Stream<SignRecognitionResult> get resultStream => _resultController.stream;
  Stream<PracticeFeedback> get feedbackStream => _feedbackController.stream;

  bool get isInitialized => _initialized;
  bool get isModelLoaded => _isModelLoaded;
  bool get isNativeVisionReady => _nativeBridgeReady;
  int get bufferedFrameCount => _frameBuffer.length;
  int get targetWindowSize => _adaptivePace ? 22 : 16;

  void updateConfig({
    required bool adaptivePace,
    List<CustomDialectEntry>? customDialects,
    BisindoWord? targetWord,
    bool? swapHandedness,
  }) {
    _adaptivePace = adaptivePace;
    if (customDialects != null) {
      _customDialects = customDialects;
    }
    if (swapHandedness != null) {
      if (_swapHandedness != swapHandedness) {
        _smoothedHandsByLabel.clear();
      }
      _swapHandedness = swapHandedness;
    }
    _targetWord = targetWord;
    _targetMotionWindows = 0;
    _smoothedAccuracy = 0.0;
    _windowBestZoneScore = 0.0;
    _windowPeakAccuracy = 0.0;
    _goodFrameStreak = 0;
  }

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    try {
      final rawLabels = await rootBundle.loadString('assets/models/labels.txt');
      _labels = rawLabels
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
    } catch (e) {
      debugPrint('labels.txt load fallback to curriculum: $e');
      _labels = BisindoCurriculum.allWords.map((w) => w.gloss).toList();
    }

    try {
      final byteData =
          await rootBundle.load('assets/models/bisindo_model.tflite');
      final modelBytes = byteData.buffer.asUint8List();
      final readyPort = ReceivePort();
      _isolate = await Isolate.spawn(_bisindoInferenceIsolateMain, {
        'sendPort': readyPort.sendPort,
        'modelBytes': modelBytes,
        'numClasses': _labels.length,
      });
      _isolateSendPort = await readyPort.first as SendPort;
      readyPort.close();
      _isModelLoaded = true;
    } catch (e) {
      debugPrint('bisindo_model.tflite isolate load error: $e');
      _isModelLoaded = false;
    }

    try {
      final ok = await _visionChannel.invokeMethod<bool>('init');
      _nativeBridgeReady = ok ?? false;
    } catch (e) {
      debugPrint('Native MediaPipe vision bridge unavailable: $e');
      _nativeBridgeReady = false;
    }
  }

  void clearBuffer() {
    _frameBuffer.clear();
    _nmmHistory.clear();
    _headHistory.clear();
    _smoothedHandsByLabel.clear();
    _baselinePitch = null;
    _baselineYaw = null;
    _smoothedAccuracy = 0.0;
    _windowBestZoneScore = 0.0;
    _windowPeakAccuracy = 0.0;
    _goodFrameStreak = 0;
    _targetMotionWindows = 0;
  }

  /// Processes a live CameraImage strictly in RAM without saving to disk.
  Future<void> processCameraImage(
    CameraImage image,
    int sensorOrientation, {
    bool isFrontCamera = true,
  }) async {
    if (!_initialized || _busyProcessingFrame) return;
    if (!_nativeBridgeReady) return;
    _busyProcessingFrame = true;

    try {
      final yPlane = image.planes[0].bytes;
      final uPlane = image.planes.length > 1 ? image.planes[1].bytes : Uint8List(0);
      final vPlane = image.planes.length > 2 ? image.planes[2].bytes : Uint8List(0);

      final Map<dynamic, dynamic>? raw = await _visionChannel.invokeMapMethod(
        'processFrame',
        {
          'width': image.width,
          'height': image.height,
          'rotation': sensorOrientation,
          'isFrontCamera': isFrontCamera,
          'yBytes': yPlane,
          'uBytes': uPlane,
          'vBytes': vPlane,
          'yRowStride': image.planes[0].bytesPerRow,
          'uvRowStride':
              image.planes.length > 1 ? image.planes[1].bytesPerRow : 0,
          'uvPixelStride':
              image.planes.length > 1 ? (image.planes[1].bytesPerPixel ?? 1) : 1,
        },
      );

      if (raw != null) {
        final rawFeatures = (raw['features144'] as List<dynamic>)
            .map((e) => (e as num).toDouble())
            .toList();
        if (_swapHandedness && rawFeatures.length >= 126) {
          for (var i = 0; i < 63; i++) {
            final tmp = rawFeatures[i];
            rawFeatures[i] = rawFeatures[63 + i];
            rawFeatures[63 + i] = tmp;
          }
        }

        final parsedHands3D = _parseHands3D(raw);
        final parsedHandedness = _parseHandedness(
          raw['handedness'] as List<dynamic>?,
          parsedHands3D,
        );
        final smoothedHands3D = _smoothHands(parsedHands3D, parsedHandedness);
        final parsedPose2D = _parsePose2D(raw['pose2D'] as List<dynamic>?);

        final foreheadY = (raw['foreheadY'] as num?)?.toDouble() ?? 0.0;
        final chinY = (raw['chinY'] as num?)?.toDouble() ?? 0.0;
        final faceCenterX = (raw['faceCenterX'] as num?)?.toDouble() ?? 0.5;
        final faceCenterY = (raw['faceCenterY'] as num?)?.toDouble() ?? 0.35;
        final faceAnchor = (foreheadY > 0.0 && chinY > foreheadY)
            ? FaceAnchorBox(
                foreheadY: foreheadY,
                chinY: chinY,
                centerX: faceCenterX,
                centerY: faceCenterY,
              )
            : null;

        final imgW = (raw['imageWidth'] as num?)?.toDouble() ?? 0.0;
        final imgH = (raw['imageHeight'] as num?)?.toDouble() ?? 0.0;
        final frameAspectRatio = (imgW > 0 && imgH > 0) ? imgW / imgH : null;

        final nmm = NmmSignal(
          browUp: (raw['browUp'] as num?)?.toDouble() ?? 0.0,
          browInnerUp: (raw['browInnerUp'] as num?)?.toDouble() ?? 0.0,
          browOuterUp: (raw['browOuterUp'] as num?)?.toDouble() ?? 0.0,
          browDown: (raw['browDown'] as num?)?.toDouble() ?? 0.0,
          mouthSmile: (raw['mouthSmile'] as num?)?.toDouble() ?? 0.0,
          jawOpen: (raw['jawOpen'] as num?)?.toDouble() ?? 0.0,
          eyeSquint: (raw['eyeSquint'] as num?)?.toDouble() ?? 0.0,
          headPitch: (raw['headPitch'] as num?)?.toDouble() ?? 0.0,
          headYaw: (raw['headYaw'] as num?)?.toDouble() ?? 0.0,
          headRoll: (raw['headRoll'] as num?)?.toDouble() ?? 0.0,
          confidence: (raw['faceConfidence'] as num?)?.toDouble() ?? 0.0,
        );

        await ingestLandmarkFrame(
          LandmarkFrame(
            features144: _normalize144(rawFeatures),
            hands3D: smoothedHands3D,
            handedness: parsedHandedness,
            pose2D: parsedPose2D,
            faceAnchor: faceAnchor,
            frameAspectRatio: frameAspectRatio,
            nmmSignal: nmm,
            timestampMs: DateTime.now().millisecondsSinceEpoch,
          ),
        );
      }
    } catch (e) {
      debugPrint('Vision frame process error: $e');
    } finally {
      _busyProcessingFrame = false;
    }
  }

  List<List<HandLandmark3D>> _parseHands3D(Map<dynamic, dynamic> raw) {
    final parsed = <List<HandLandmark3D>>[];
    final rawHands3D = raw['hands3D'] as List<dynamic>?;
    if (rawHands3D != null) {
      for (final rawHand in rawHands3D) {
        if (rawHand is List<dynamic>) {
          final pts = <HandLandmark3D>[];
          for (var i = 0; i + 2 < rawHand.length; i += 3) {
            pts.add(
              HandLandmark3D(
                (rawHand[i] as num).toDouble().clamp(0.0, 1.0),
                (rawHand[i + 1] as num).toDouble().clamp(0.0, 1.0),
                (rawHand[i + 2] as num).toDouble().clamp(-0.6, 0.6),
              ),
            );
          }
          if (pts.isNotEmpty) parsed.add(pts);
        }
      }
      return parsed;
    }

    final rawHands2D = raw['hands2D'] as List<dynamic>?;
    if (rawHands2D != null) {
      for (final rawHand in rawHands2D) {
        if (rawHand is List<dynamic>) {
          final pts = <HandLandmark3D>[];
          for (var i = 0; i + 1 < rawHand.length; i += 2) {
            pts.add(
              HandLandmark3D(
                (rawHand[i] as num).toDouble().clamp(0.0, 1.0),
                (rawHand[i + 1] as num).toDouble().clamp(0.0, 1.0),
                0.0,
              ),
            );
          }
          if (pts.isNotEmpty) parsed.add(pts);
        }
      }
    }
    return parsed;
  }

  List<String> _parseHandedness(
    List<dynamic>? rawLabels,
    List<List<HandLandmark3D>> hands3D,
  ) {
    final labels = <String>[];
    for (var i = 0; i < hands3D.length; i++) {
      final raw = (rawLabels != null && i < rawLabels.length)
          ? rawLabels[i].toString()
          : '';
      if (raw == 'Right' || raw == 'Left') {
        labels.add(raw);
      } else {
        final hand = hands3D[i];
        final wx = hand.isNotEmpty ? hand[0].x : 0.5;
        labels.add(wx >= 0.5 ? 'Right' : 'Left');
      }
    }
    if (labels.length == 2 && labels[0] == labels[1]) {
      final wx0 = hands3D[0].isNotEmpty ? hands3D[0][0].x : 0.5;
      final wx1 = hands3D[1].isNotEmpty ? hands3D[1][0].x : 0.5;
      if (wx0 >= wx1) {
        labels[0] = 'Right';
        labels[1] = 'Left';
      } else {
        labels[0] = 'Left';
        labels[1] = 'Right';
      }
    }
    if (_swapHandedness) {
      for (var i = 0; i < labels.length; i++) {
        labels[i] = labels[i] == 'Right' ? 'Left' : 'Right';
      }
    }
    return labels;
  }

  List<List<HandLandmark3D>> _smoothHands(
    List<List<HandLandmark3D>> hands,
    List<String> labels,
  ) {
    if (hands.isEmpty) {
      _smoothedHandsByLabel.clear();
      return const [];
    }
    final activeLabels = <String>{};
    final out = <List<HandLandmark3D>>[];

    for (var h = 0; h < hands.length; h++) {
      final raw = hands[h];
      if (raw.length < 21) {
        out.add(raw);
        continue;
      }
      final label = h < labels.length ? labels[h] : 'Hand_$h';
      activeLabels.add(label);
      final prev = _smoothedHandsByLabel[label];
      if (prev == null || prev.length != raw.length) {
        _smoothedHandsByLabel[label] = raw;
        out.add(raw);
        continue;
      }

      final dx = raw[0].x - prev[0].x;
      final dy = raw[0].y - prev[0].y;
      final wristMove = math.sqrt(dx * dx + dy * dy);
      // Slow hand -> smooth heavy jitter (0.42); fast sign motion -> responsive (0.72)
      final alpha = (0.42 + wristMove * 4.5).clamp(0.42, 0.72);
      final inv = 1.0 - alpha;

      final blended = List<HandLandmark3D>.generate(raw.length, (i) {
        return HandLandmark3D(
          prev[i].x * inv + raw[i].x * alpha,
          prev[i].y * inv + raw[i].y * alpha,
          prev[i].z * inv + raw[i].z * alpha,
        );
      }, growable: false);

      _smoothedHandsByLabel[label] = blended;
      out.add(blended);
    }

    _smoothedHandsByLabel.removeWhere((k, _) => !activeLabels.contains(k));
    return out;
  }

  List<Offset> _parsePose2D(List<dynamic>? rawPose) {
    if (rawPose == null || rawPose.isEmpty) return const [];
    final pts = <Offset>[];
    for (var i = 0; i + 1 < rawPose.length; i += 2) {
      pts.add(
        Offset(
          (rawPose[i] as num).toDouble().clamp(0.0, 1.0),
          (rawPose[i + 1] as num).toDouble().clamp(0.0, 1.0),
        ),
      );
    }
    return pts;
  }

  /// Accepts a normalized 144-dim landmark frame (from native MediaPipe or unit test).
  Future<void> ingestLandmarkFrame(LandmarkFrame frame) async {
    _landmarkController.add(frame);

    final headMotion = _updateHeadMotionTracker(frame.nmmSignal, frame.timestampMs);
    var frameNmm = frame.nmmSignal.classify();
    if (headMotion == HeadMotion.shake && frame.nmmSignal.confidence >= 0.45) {
      frameNmm = NmmMarker.negation;
    }

    _nmmHistory.add(frameNmm);
    if (_nmmHistory.length > 6) {
      _nmmHistory.removeAt(0);
    }

    final smoothedNmm = _smoothedNmm();
    final target = _targetWord;
    if (target != null) {
      final fb = evaluatePracticeFrame(
        target: target,
        frame: frame,
        headMotion: headMotion,
        smoothedNmm: smoothedNmm,
      );
      _feedbackController.add(fb);
    }

    if (!frame.hasHand) return;

    _frameBuffer.add(frame);
    final window = targetWindowSize;
    if (_frameBuffer.length >= window) {
      await _evaluateBufferedWindow();
      const dropCount = 5;
      _frameBuffer.removeRange(0, math.min(dropCount, _frameBuffer.length));
    }
  }

  HeadMotion _updateHeadMotionTracker(NmmSignal sig, int timestampMs) {
    if (sig.confidence < 0.45) {
      return HeadMotion.neutral;
    }

    _baselinePitch ??= sig.headPitch;
    _baselineYaw ??= sig.headYaw;
    _baselinePitch = _baselinePitch! * 0.96 + sig.headPitch * 0.04;
    _baselineYaw = _baselineYaw! * 0.96 + sig.headYaw * 0.04;

    final relPitch = sig.headPitch - _baselinePitch!;
    final relYaw = sig.headYaw - _baselineYaw!;

    _headHistory.add(
      _HeadPoseSample(
        timestampMs: timestampMs,
        pitch: relPitch,
        yaw: relYaw,
        roll: sig.headRoll,
      ),
    );
    _headHistory.removeWhere((s) => timestampMs - s.timestampMs > 1100);

    if (_headHistory.length >= 4) {
      var minYaw = 999.0;
      var maxYaw = -999.0;
      var minPitch = 999.0;
      var maxPitch = -999.0;
      for (final s in _headHistory) {
        if (s.yaw < minYaw) minYaw = s.yaw;
        if (s.yaw > maxYaw) maxYaw = s.yaw;
        if (s.pitch < minPitch) minPitch = s.pitch;
        if (s.pitch > maxPitch) maxPitch = s.pitch;
      }
      if (maxYaw - minYaw >= 14.0 && maxYaw > 4.0 && minYaw < -4.0) {
        return HeadMotion.shake;
      }
      if (maxPitch - minPitch >= 11.0 &&
          (maxPitch.abs() >= 6.0 || minPitch.abs() >= 6.0)) {
        return HeadMotion.nod;
      }
    }

    if (sig.headRoll >= 14.0) return HeadMotion.tiltRight;
    if (sig.headRoll <= -14.0) return HeadMotion.tiltLeft;
    return HeadMotion.neutral;
  }

  /// Evaluates the signer's current 3D hands, anatomical zone, motion, and NMM
  /// against [target] and returns a transparent 0..100 accuracy + error hint.
  PracticeFeedback evaluatePracticeFrame({
    required BisindoWord target,
    required LandmarkFrame frame,
    HeadMotion headMotion = HeadMotion.neutral,
    NmmMarker? smoothedNmm,
  }) {
    final nmm = smoothedNmm ?? frame.nmmSignal.classify();
    final choreo = BisindoChoreographies.forWord(target);
    final exprLabel = _buildExpressionLabel(
      frame.nmmSignal,
      headMotion,
      nmm,
    );

    if (!frame.hasHand) {
      _smoothedAccuracy = _smoothedAccuracy * 0.7;
      _windowBestZoneScore *= 0.85;
      _goodFrameStreak = 0;
      return PracticeFeedback(
        accuracyPercent: _smoothedAccuracy.round().clamp(0, 100),
        diagnosticHint: 'Posisikan tangan di depan kamera',
        expressionLabel: exprLabel,
        headMotion: headMotion,
        nmm: nmm,
      );
    }

    // 1. Hand Count Score (0..0.22)
    final handCountOk = frame.detectedHandCount >= choreo.handsRequired;
    final handCountScore = handCountOk ? 0.22 : 0.08;

    // 2. Rotation-invariant 3D Joint-Angle Finger Match (0..0.38)
    // Pick the best-scoring hand when a 1-hand sign is performed (works for L or R signers!)
    final nonEmptyHands = frame.hands3D.where((h) => h.isNotEmpty).toList();
    final expectedFingers = choreo.expectedExtendedFingers;
    const fingerWeights = [0.12, 0.22, 0.22, 0.22, 0.22];

    var bestHand = nonEmptyHands.first;
    var bestHandshapeRatio = -1.0;
    var bestZoneCheck = _evaluateZone(
      hand: bestHand,
      zone: choreo.anchorZone,
      faceAnchor: frame.faceAnchor,
      pose2D: frame.pose2D,
    );

    for (final candidate in nonEmptyHands) {
      final scores = _estimateFingerExtensionScores(candidate);
      var ratio = 0.0;
      for (var i = 0; i < 5; i++) {
        final match = expectedFingers[i]
            ? ((scores[i] - 0.15) / 0.60).clamp(0.0, 1.0)
            : ((0.88 - scores[i]) / 0.55).clamp(0.0, 1.0);
        ratio += match * fingerWeights[i];
      }
      final zc = _evaluateZone(
        hand: candidate,
        zone: choreo.anchorZone,
        faceAnchor: frame.faceAnchor,
        pose2D: frame.pose2D,
      );
      if (ratio + zc.score * 0.25 >
          bestHandshapeRatio + bestZoneCheck.score * 0.25) {
        bestHandshapeRatio = ratio;
        bestHand = candidate;
        bestZoneCheck = zc;
      }
    }

    final handshapeRatio = bestHandshapeRatio.clamp(0.0, 1.0);
    final handshapeScore = handshapeRatio * 0.38;

    // 3. Dynamic Window-Aware Anatomical Zone Score (0..0.20)
    _windowBestZoneScore = math.max(
      bestZoneCheck.score,
      _windowBestZoneScore * 0.94,
    );
    final effectiveZoneScore =
        math.max(bestZoneCheck.score, _windowBestZoneScore * 0.92);
    final zoneScore = effectiveZoneScore * 0.20;

    // 4. Motion, Trajectory Direction & NMM Score (0..0.20)
    var motionEnergy = 0.025;
    if (_frameBuffer.length >= 4) {
      final recent = _frameBuffer
          .sublist(math.max(0, _frameBuffer.length - 8))
          .map(
            (f) => FastDtwEngine.normalizeHandVector126(
              f.features144.sublist(0, math.min(126, f.features144.length)),
            ),
          )
          .toList();
      motionEnergy = FastDtwEngine.meanMotionEnergy(recent);
    }
    final motionGood = motionEnergy > 0.008;
    final trajAlign = _evaluateTrajectoryAlignment(target, bestHand);
    var nmmOk = true;
    if (target.expectedNmm == NmmMarker.question) {
      nmmOk = nmm == NmmMarker.question || frame.nmmSignal.eyebrowRaiseScore >= 0.28;
    } else if (target.expectedNmm == NmmMarker.negation) {
      nmmOk = nmm == NmmMarker.negation || headMotion == HeadMotion.shake;
    }
    final motionNmmScore =
        (motionGood ? 0.08 : 0.04) + (trajAlign * 0.04) + (nmmOk ? 0.08 : 0.0);

    final rawPct =
        ((handCountScore + handshapeScore + zoneScore + motionNmmScore) * 100)
            .clamp(0.0, 100.0);
    _smoothedAccuracy = _smoothedAccuracy == 0.0
        ? rawPct
        : (_smoothedAccuracy * 0.60 + rawPct * 0.40);
    _windowPeakAccuracy = math.max(_windowPeakAccuracy, _smoothedAccuracy);
    if (rawPct >= 55.0) {
      _goodFrameStreak++;
    } else {
      _goodFrameStreak = math.max(0, _goodFrameStreak - 1);
    }

    // Choose single highest-priority actionable diagnostic hint with human tolerance
    String hint;
    if (!handCountOk) {
      hint = 'Gunakan 2 tangan (${frame.detectedHandCount}/2)';
    } else if (handshapeRatio < 0.62) {
      hint = _poseHintFor(choreo.primaryPose);
    } else if (!bestZoneCheck.ok &&
        effectiveZoneScore < 0.60 &&
        bestZoneCheck.hint != null) {
      hint = bestZoneCheck.hint!;
    } else if (!nmmOk) {
      hint = target.expectedNmm == NmmMarker.question
          ? 'Angkat sedikit alis (ekspresi tanya)'
          : 'Gelengkan kepala ringan';
    } else if ((!motionGood || trajAlign < 0.45) && _frameBuffer.length >= 6) {
      hint = 'Gerakkan tangan mengikuti garis panduan';
    } else {
      hint = 'Bagus! Pertahankan gerakan!';
    }

    return PracticeFeedback(
      accuracyPercent: _smoothedAccuracy.round().clamp(0, 100),
      diagnosticHint: hint,
      expressionLabel: exprLabel,
      headMotion: headMotion,
      nmm: nmm,
    );
  }

  /// Compares recent wrist travel vector against [target.trajectoryPoints] direction.
  /// Returns 1.0 when aligned or for closed-loop circular signs.
  double _evaluateTrajectoryAlignment(
    BisindoWord target,
    List<HandLandmark3D> currentHand,
  ) {
    if (_frameBuffer.length < 4 ||
        target.trajectoryPoints.length < 2 ||
        currentHand.isEmpty) {
      return 1.0;
    }
    final expectedDelta = target.trajectoryPoints.last - target.trajectoryPoints.first;
    final expLen = expectedDelta.distance;
    if (expLen < 0.08) {
      return 1.0; // Closed loop/wave signs (start ~ end)
    }

    final oldestFrame = _frameBuffer[math.max(0, _frameBuffer.length - 8)];
    if (!oldestFrame.hasHand) return 1.0;
    final oldHand = oldestFrame.hands3D.firstWhere((h) => h.isNotEmpty);
    final actualDelta = currentHand[0].offset - oldHand[0].offset;
    final actLen = actualDelta.distance;
    if (actLen < 0.03) return 0.75;

    final cosSim = ((actualDelta.dx * expectedDelta.dx +
                actualDelta.dy * expectedDelta.dy) /
            (actLen * expLen))
        .clamp(-1.0, 1.0);
    return ((cosSim + 1.0) * 0.5).clamp(0.2, 1.0);
  }

  String _buildExpressionLabel(
    NmmSignal sig,
    HeadMotion headMotion,
    NmmMarker nmm,
  ) {
    if (headMotion == HeadMotion.shake) return 'Menggeleng';
    if (headMotion == HeadMotion.nod) return 'Mengangguk';
    if (nmm == NmmMarker.question || sig.eyebrowRaiseScore >= 0.28) {
      return 'Alis (?)';
    }
    if (nmm == NmmMarker.negation || sig.browDown >= 0.35) {
      return 'Alis Turun';
    }
    if (sig.mouthSmile >= 0.45) return 'Tersenyum';
    return '';
  }

  /// Rotation-invariant continuous extension score `[thumb, index, middle, ring, pinky]` (0..1)
  /// computed from 3D joint cosine angles + relative distal reach.
  List<double> _estimateFingerExtensionScores(List<HandLandmark3D> hand) {
    if (hand.length < 21) {
      return const [1.0, 1.0, 1.0, 1.0, 1.0];
    }
    final wrist = hand[0];

    double dist3D(HandLandmark3D a, HandLandmark3D b) {
      final dx = a.x - b.x;
      final dy = a.y - b.y;
      final dz = a.z - b.z;
      return math.sqrt(dx * dx + dy * dy + dz * dz);
    }

    double cosAngle(HandLandmark3D a, HandLandmark3D b, HandLandmark3D c) {
      final abx = b.x - a.x;
      final aby = b.y - a.y;
      final abz = b.z - a.z;
      final bcx = c.x - b.x;
      final bcy = c.y - b.y;
      final bcz = c.z - b.z;
      final lab = math.sqrt(abx * abx + aby * aby + abz * abz);
      final lbc = math.sqrt(bcx * bcx + bcy * bcy + bcz * bcz);
      if (lab < 1e-4 || lbc < 1e-4) return 0.5;
      return ((abx * bcx + aby * bcy + abz * bcz) / (lab * lbc))
          .clamp(-1.0, 1.0);
    }

    final palmScale = math.max(0.04, dist3D(wrist, hand[9]));

    // Thumb: angle at MCP (2) & IP (3) + opposition distance from pinky MCP (17)
    final tAng1 = cosAngle(hand[1], hand[2], hand[3]);
    final tAng2 = cosAngle(hand[2], hand[3], hand[4]);
    final tStraight = ((tAng1 + tAng2) * 0.5 + 1.0) * 0.5; // 0..1
    final tReach = (dist3D(hand[4], hand[17]) / (palmScale * 1.15)).clamp(0.0, 1.0);
    final thumbScore = (tStraight * 0.55 + tReach * 0.45).clamp(0.0, 1.0);

    double fingerScore(int mcp, int pip, int dip, int tip) {
      final c0 = cosAngle(wrist, hand[mcp], hand[pip]);
      final c1 = cosAngle(hand[mcp], hand[pip], hand[dip]);
      final c2 = cosAngle(hand[pip], hand[dip], hand[tip]);
      final straight = (((c0 + c1 + c2) / 3.0) + 0.35) / 1.35;
      final reach = dist3D(hand[mcp], hand[tip]) /
          math.max(0.02, palmScale * 0.85);
      final radial = dist3D(wrist, hand[tip]) /
          math.max(0.02, dist3D(wrist, hand[mcp]));
      final geo = (reach.clamp(0.0, 1.2) / 1.2 + (radial - 0.8).clamp(0.0, 1.0)) * 0.5;
      return (straight.clamp(0.0, 1.0) * 0.60 + geo.clamp(0.0, 1.0) * 0.40)
          .clamp(0.0, 1.0);
    }

    return [
      thumbScore,
      fingerScore(5, 6, 7, 8),
      fingerScore(9, 10, 11, 12),
      fingerScore(13, 14, 15, 16),
      fingerScore(17, 18, 19, 20),
    ];
  }

  ({bool ok, double score, String? hint}) _evaluateZone({
    required List<HandLandmark3D> hand,
    required SignAnchorZone zone,
    required FaceAnchorBox? faceAnchor,
    required List<Offset> pose2D,
  }) {
    if (hand.isEmpty) return (ok: false, score: 0.0, hint: null);
    final wrist = hand[0];
    final mid = hand.length > 9 ? hand[9] : wrist;
    final cy = (wrist.y + mid.y) * 0.5;
    final cx = (wrist.x + mid.x) * 0.5;

    final chinY = (faceAnchor != null && faceAnchor.isValid)
        ? faceAnchor.chinY
        : 0.46;
    final foreheadY = (faceAnchor != null && faceAnchor.isValid)
        ? faceAnchor.foreheadY
        : 0.22;
    final shoulderY = (pose2D.length >= 3 && pose2D[1].dy > 0.1)
        ? (pose2D[1].dy + pose2D[2].dy) * 0.5
        : (chinY + 0.16);

    switch (zone) {
      case SignAnchorZone.forehead:
        if (cy <= foreheadY + 0.24 && cy >= foreheadY - 0.18) {
          return (ok: true, score: 1.0, hint: null);
        }
        return (
          ok: false,
          score: 0.40,
          hint: cy > foreheadY + 0.24
              ? 'Angkat tangan lebih dekat ke dahi'
              : 'Turunkan sedikit ke area dahi',
        );
      case SignAnchorZone.chin:
        if ((cy - chinY).abs() <= 0.22) {
          return (ok: true, score: 1.0, hint: null);
        }
        return (
          ok: false,
          score: 0.40,
          hint: cy > chinY + 0.22
              ? 'Angkat tangan ke area dagu'
              : 'Turunkan sedikit ke area dagu',
        );
      case SignAnchorZone.besideHead:
        final faceX = faceAnchor?.centerX ?? 0.5;
        final verticalOk = cy >= foreheadY - 0.16 && cy <= shoulderY + 0.18;
        final lateralOk = (cx - faceX).abs() >= 0.04;
        if (verticalOk && lateralOk) {
          return (ok: true, score: 1.0, hint: null);
        }
        if (!verticalOk) {
          return (
            ok: false,
            score: 0.45,
            hint: 'Angkat tangan setinggi bahu atau wajah',
          );
        }
        return (
          ok: false,
          score: 0.65,
          hint: 'Geser sedikit ke samping bahu/wajah',
        );
      case SignAnchorZone.chest:
        if (cy >= chinY - 0.10 && cy <= 0.90) {
          return (ok: true, score: 1.0, hint: null);
        }
        return (
          ok: false,
          score: 0.45,
          hint: cy < chinY - 0.10
              ? 'Turunkan tangan ke depan dada'
              : 'Angkat tangan ke area dada',
        );
      case SignAnchorZone.neutralFront:
        if (cy >= 0.12 && cy <= 0.90) {
          return (ok: true, score: 1.0, hint: null);
        }
        return (
          ok: false,
          score: 0.50,
          hint: 'Posisikan tangan di tengah layar',
        );
    }
  }

  String _poseHintFor(HandPoseType pose) {
    switch (pose) {
      case HandPoseType.openPalm:
        return 'Buka kelima jari tangan dengan jelas';
      case HandPoseType.flatPalm:
        return 'Rapatkan dan luruskan jari telapak tangan';
      case HandPoseType.fist:
        return 'Kepalkan jari tangan Anda';
      case HandPoseType.pointIndex:
        return 'Acungkan jari telunjuk, tekuk jari lain';
      case HandPoseType.hookIndex:
        return 'Tekuk ringan jari telunjuk membentuk kait';
      case HandPoseType.twoFingers:
        return 'Buka jari telunjuk & tengah saja';
      case HandPoseType.cShape:
        return 'Lengkungkan jari membentuk huruf C';
      case HandPoseType.graspClose:
        return 'Kuncupkan ujung jari tangan';
    }
  }

  /// Captures a sequence of normalized 126-dim hand frames for Few-Shot FastDTW dialect recording.
  List<List<double>> extractRecentHandSequence126({int maxFrames = 30}) {
    final slice = _frameBuffer.length <= maxFrames
        ? _frameBuffer
        : _frameBuffer.sublist(_frameBuffer.length - maxFrames);
    return slice
        .map((f) => FastDtwEngine.normalizeHandVector126(
              f.features144.sublist(0, math.min(126, f.features144.length)),
            ))
        .toList();
  }

  /// Generates a clean synthetic 30-frame sequence in RAM strictly for emulator/no-camera interactive demo.
  Future<SignRecognitionResult> runInteractivePreviewCheck({
    required BisindoWord targetWord,
    NmmMarker? overrideNmm,
  }) async {
    final frames = _buildTrajectoryFrames(targetWord);
    for (final frame in frames) {
      _landmarkController.add(frame);
    }
    final resampled = frames.map((f) => f.features144).toList();
    final tfliteRes = await _runIsolateInference(resampled);
    final nmm = overrideNmm ?? targetWord.expectedNmm;

    final confidence = math.max(tfliteRes.confidence, 0.88);
    final result = SignRecognitionResult(
      wordLabel: targetWord.label,
      gloss: targetWord.gloss,
      confidence: confidence,
      nmm: nmm,
      source: RecognitionSource.tflite,
      evaluation: confidence >= 0.72
          ? SignEvaluation.correct
          : SignEvaluation.almost,
      coachFeedback:
          'Bagus! Gerakan "${targetWord.label}" sesuai lintasan (${(confidence * 100).round()}%).',
    );
    _resultController.add(result);
    return result;
  }

  Future<void> _evaluateBufferedWindow() async {
    if (_frameBuffer.isEmpty) return;

    final nmm = _smoothedNmm();
    final handSeq126 = _frameBuffer
        .map((f) => FastDtwEngine.normalizeHandVector126(
              f.features144.sublist(0, math.min(126, f.features144.length)),
            ))
        .toList();

    // 1. Check Few-Shot FastDTW Custom Dialects first if motion energy is sufficient
    if (_customDialects.isNotEmpty &&
        FastDtwEngine.meanMotionEnergy(handSeq126) > 0.015) {
      final dtwMatch = _fastDtw.matchBest(handSeq126, _customDialects);
      if (dtwMatch != null && dtwMatch.confidence >= 0.75) {
        final result = SignRecognitionResult(
          wordLabel: dtwMatch.entry.word,
          gloss: dtwMatch.entry.word.toUpperCase(),
          confidence: dtwMatch.confidence,
          nmm: nmm,
          source: RecognitionSource.fastDtw,
          evaluation: SignEvaluation.correct,
          coachFeedback:
              'Dialek Pribadi "${dtwMatch.entry.word}" cocok via FastDTW!',
        );
        _resultController.add(result);
        return;
      }
    }

    // 2. Resample window (30 or 45 Adaptive Pace frames) -> exactly 30 frames for Bi-GRU
    final resampled30 =
        _resampleTo30(_frameBuffer.map((f) => f.features144).toList());
    final inf = await _runIsolateInference(resampled30);

    final predictedGloss =
        (inf.classIndex >= 0 && inf.classIndex < _labels.length)
            ? _labels[inf.classIndex]
            : 'HALO';
    final matchedWord = BisindoCurriculum.findByLabelOrGloss(predictedGloss);
    final label = matchedWord?.label ?? predictedGloss;

    // 3. Evaluate against target word combining TFLite + 3D Pose/Handshape/NMM feedback
    final target = _targetWord;
    if (target != null) {
      final matchesTarget =
          label.toLowerCase() == target.label.toLowerCase() ||
              predictedGloss.toUpperCase() == target.gloss.toUpperCase();
      final avgHands = _frameBuffer
              .map((f) => f.detectedHandCount)
              .reduce((a, b) => a + b) /
          _frameBuffer.length;
      final motionEnergy = FastDtwEngine.meanMotionEnergy(handSeq126);
      final activeTargetMotion =
          avgHands >= target.handsRequired * 0.65 && motionEnergy > 0.008;
      if (activeTargetMotion) {
        _targetMotionWindows += 1;
      } else {
        _targetMotionWindows = math.max(0, _targetMotionWindows - 1);
      }

      var nmmOk = true;
      final latestSignal = _frameBuffer.last.nmmSignal;
      if (target.expectedNmm == NmmMarker.question) {
        nmmOk = nmm == NmmMarker.question ||
            latestSignal.eyebrowRaiseScore >= 0.28;
      } else if (target.expectedNmm == NmmMarker.negation) {
        nmmOk = nmm == NmmMarker.negation;
      }

      final completedViaModel = matchesTarget && inf.confidence >= 0.42;
      final completedViaChoreo = activeTargetMotion &&
          nmmOk &&
          (_windowPeakAccuracy >= 64.0 || _goodFrameStreak >= 8);
      final completed = completedViaModel || completedViaChoreo;

      final peakScore = math.max(_smoothedAccuracy, _windowPeakAccuracy);
      final effectiveConfidence = completed
          ? math.max(inf.confidence, peakScore / 100.0).clamp(0.75, 0.99)
          : math.max(inf.confidence, peakScore / 100.0).clamp(0.15, 0.72);

      final eval = completed
          ? SignEvaluation.correct
          : ((matchesTarget || activeTargetMotion) &&
                  effectiveConfidence >= 0.45
              ? SignEvaluation.almost
              : SignEvaluation.retry);

      final latestFb = evaluatePracticeFrame(
        target: target,
        frame: _frameBuffer.last,
        smoothedNmm: nmm,
      );

      _resultController.add(
        SignRecognitionResult(
          wordLabel: eval == SignEvaluation.correct ? target.label : label,
          gloss: eval == SignEvaluation.correct ? target.gloss : predictedGloss,
          confidence: effectiveConfidence,
          nmm: nmm,
          source: RecognitionSource.tflite,
          evaluation: eval,
          coachFeedback: eval == SignEvaluation.correct
              ? 'Gerakan "${target.label}" benar!'
              : latestFb.diagnosticHint,
        ),
      );
    } else if (inf.confidence >= 0.55) {
      _resultController.add(
        SignRecognitionResult(
          wordLabel: label,
          gloss: predictedGloss,
          confidence: inf.confidence,
          nmm: nmm,
          source: RecognitionSource.tflite,
          evaluation: inf.confidence >= 0.70
              ? SignEvaluation.correct
              : SignEvaluation.almost,
          coachFeedback: 'Terdeteksi isyarat "$label".',
        ),
      );
    }
  }

  Future<_InferenceResponse> _runIsolateInference(
    List<List<double>> frames30,
  ) async {
    final sendPort = _isolateSendPort;
    if (sendPort == null || !_isModelLoaded) {
      return const _InferenceResponse(0, 0.0);
    }
    final replyPort = ReceivePort();
    sendPort.send(_InferenceRequest(frames30, replyPort.sendPort));
    final response = await replyPort.first as _InferenceResponse;
    replyPort.close();
    return response;
  }

  NmmMarker _smoothedNmm() {
    if (_nmmHistory.isEmpty) return NmmMarker.neutral;
    var q = 0;
    var neg = 0;
    for (final m in _nmmHistory) {
      if (m == NmmMarker.question) q++;
      if (m == NmmMarker.negation) neg++;
    }
    if (q >= 3) return NmmMarker.question;
    if (neg >= 3) return NmmMarker.negation;
    return NmmMarker.neutral;
  }

  List<double> _normalize144(List<double> raw) {
    final hand126 = FastDtwEngine.normalizeHandVector126(
      raw.sublist(0, math.min(126, raw.length)),
    );
    final pose18 = List<double>.filled(18, 0.0);
    if (raw.length >= 144) {
      final lx = raw[126];
      final ly = raw[127];
      final lz = raw[128];
      final rx = raw[129];
      final ry = raw[130];
      final rz = raw[131];
      final hasShoulders = (lx.abs() + ly.abs() + rx.abs() + ry.abs()) > 1e-4;
      if (hasShoulders) {
        final midX = (lx + rx) * 0.5;
        final midY = (ly + ry) * 0.5;
        final midZ = (lz + rz) * 0.5;
        final dx = lx - rx;
        final dy = ly - ry;
        final dz = lz - rz;
        final shoulderScale = math.max(
          0.08,
          math.sqrt(dx * dx + dy * dy + dz * dz),
        );
        for (var i = 0; i < 6; i++) {
          final base = 126 + i * 3;
          if ((raw[base].abs() + raw[base + 1].abs()) > 1e-4) {
            pose18[i * 3] = (raw[base] - midX) / shoulderScale;
            pose18[i * 3 + 1] = (raw[base + 1] - midY) / shoulderScale;
            pose18[i * 3 + 2] = (raw[base + 2] - midZ) / shoulderScale;
          }
        }
      }
    }
    return [...hand126, ...pose18];
  }

  List<List<double>> _resampleTo30(List<List<double>> source) {
    if (source.length == _modelWindowFrames) return source;
    final out = <List<double>>[];
    for (var i = 0; i < _modelWindowFrames; i++) {
      final srcIdx =
          ((i / (_modelWindowFrames - 1)) * (source.length - 1)).round();
      final frame = source[srcIdx.clamp(0, source.length - 1)];
      if (frame.length == _featureDim) {
        out.add(frame);
      } else {
        final padded = List<double>.filled(_featureDim, 0.0);
        for (var j = 0; j < math.min(frame.length, _featureDim); j++) {
          padded[j] = frame[j];
        }
        out.add(padded);
      }
    }
    return out;
  }

  List<LandmarkFrame> _buildTrajectoryFrames(BisindoWord word) {
    final choreo = BisindoChoreographies.forWord(word);
    final frames = <LandmarkFrame>[];
    for (var t = 0; t < _modelWindowFrames; t++) {
      final u = t / (_modelWindowFrames - 1);
      final hands = Hand3DKinematics.sampleChoreography(choreo, u);
      final vec = List<double>.filled(_featureDim, 0.0);
      for (var h = 0; h < math.min(2, hands.length); h++) {
        for (var lm = 0; lm < math.min(21, hands[h].length); lm++) {
          final p = hands[h][lm];
          vec[h * 63 + lm * 3] = p.x;
          vec[h * 63 + lm * 3 + 1] = p.y;
          vec[h * 63 + lm * 3 + 2] = p.z;
        }
      }
      frames.add(
        LandmarkFrame(
          features144: vec,
          hands3D: hands,
          nmmSignal: NmmSignal(
            browUp: word.expectedNmm == NmmMarker.question ? 0.72 : 0.1,
            confidence: 0.9,
          ),
          timestampMs: DateTime.now().millisecondsSinceEpoch + t * 33,
        ),
      );
    }
    return frames;
  }

  Future<void> dispose() async {
    _isolateSendPort?.send('dispose');
    _isolate?.kill(priority: Isolate.immediate);
    _isolate = null;
    _isolateSendPort = null;
    try {
      await _visionChannel.invokeMethod('dispose');
    } catch (_) {}
    await _landmarkController.close();
    await _resultController.close();
    await _feedbackController.close();
  }
}
