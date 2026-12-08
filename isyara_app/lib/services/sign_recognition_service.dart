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
  double? _baselinePitch;
  double? _baselineYaw;
  double _smoothedAccuracy = 0.0;

  final StreamController<LandmarkFrame> _landmarkController =
      StreamController<LandmarkFrame>.broadcast();
  final StreamController<SignRecognitionResult> _resultController =
      StreamController<SignRecognitionResult>.broadcast();
  final StreamController<PracticeFeedback> _feedbackController =
      StreamController<PracticeFeedback>.broadcast();

  List<CustomDialectEntry> _customDialects = [];
  bool _adaptivePace = true;
  BisindoWord? _targetWord;
  int _targetMotionWindows = 0;

  Stream<LandmarkFrame> get landmarkStream => _landmarkController.stream;
  Stream<SignRecognitionResult> get resultStream => _resultController.stream;
  Stream<PracticeFeedback> get feedbackStream => _feedbackController.stream;

  bool get isInitialized => _initialized;
  bool get isModelLoaded => _isModelLoaded;
  bool get isNativeVisionReady => _nativeBridgeReady;
  int get bufferedFrameCount => _frameBuffer.length;
  int get targetWindowSize => _adaptivePace ? 45 : _modelWindowFrames;

  void updateConfig({
    required bool adaptivePace,
    List<CustomDialectEntry>? customDialects,
    BisindoWord? targetWord,
  }) {
    _adaptivePace = adaptivePace;
    if (customDialects != null) {
      _customDialects = customDialects;
    }
    _targetWord = targetWord;
    _targetMotionWindows = 0;
    _smoothedAccuracy = 0.0;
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
    _baselinePitch = null;
    _baselineYaw = null;
    _smoothedAccuracy = 0.0;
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

        final parsedHands3D = _parseHands3D(raw);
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
            hands3D: parsedHands3D,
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
      final dropCount = math.max(1, window ~/ 2);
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
      _smoothedAccuracy = _smoothedAccuracy * 0.65;
      return PracticeFeedback(
        accuracyPercent: _smoothedAccuracy.round().clamp(0, 100),
        diagnosticHint: 'Posisikan tangan di depan kamera',
        expressionLabel: exprLabel,
        headMotion: headMotion,
        nmm: nmm,
      );
    }

    // 1. Hand Count Score (0..0.25)
    final handCountOk = frame.detectedHandCount >= choreo.handsRequired;
    final handCountScore = handCountOk ? 0.25 : 0.08;

    // 2. 3D Finger Handshape Match Score (0..0.35)
    final primaryHand = frame.hands3D.firstWhere((h) => h.isNotEmpty);
    final fingerStates = _estimateExtendedFingers(primaryHand);
    final expectedFingers = choreo.expectedExtendedFingers;
    var matchingFingers = 0;
    for (var i = 0; i < 5; i++) {
      if (fingerStates[i] == expectedFingers[i]) matchingFingers++;
    }
    final handshapeRatio = matchingFingers / 5.0;
    final handshapeScore = handshapeRatio * 0.35;

    // 3. Anatomical Zone Match Score (0..0.20)
    final zoneCheck = _evaluateZone(
      hand: primaryHand,
      zone: choreo.anchorZone,
      faceAnchor: frame.faceAnchor,
      pose2D: frame.pose2D,
    );
    final zoneScore = zoneCheck.score * 0.20;

    // 4. Motion & NMM Score (0..0.20)
    var motionEnergy = 0.025;
    if (_frameBuffer.length >= 6) {
      final recent = _frameBuffer
          .sublist(math.max(0, _frameBuffer.length - 10))
          .map(
            (f) => FastDtwEngine.normalizeHandVector126(
              f.features144.sublist(0, math.min(126, f.features144.length)),
            ),
          )
          .toList();
      motionEnergy = FastDtwEngine.meanMotionEnergy(recent);
    }
    final motionGood = motionEnergy > 0.015;
    var nmmOk = true;
    if (target.expectedNmm == NmmMarker.question) {
      nmmOk = nmm == NmmMarker.question || frame.nmmSignal.eyebrowRaiseScore >= 0.30;
    } else if (target.expectedNmm == NmmMarker.negation) {
      nmmOk = nmm == NmmMarker.negation || headMotion == HeadMotion.shake;
    }
    final motionNmmScore = (motionGood ? 0.12 : 0.05) + (nmmOk ? 0.08 : 0.0);

    final rawPct =
        ((handCountScore + handshapeScore + zoneScore + motionNmmScore) * 100)
            .clamp(0.0, 100.0);
    _smoothedAccuracy = _smoothedAccuracy == 0.0
        ? rawPct
        : (_smoothedAccuracy * 0.7 + rawPct * 0.3);

    // Choose single highest-priority actionable diagnostic hint
    String hint;
    if (!handCountOk) {
      hint = 'Gunakan 2 tangan (${frame.detectedHandCount}/2)';
    } else if (handshapeRatio < 0.75) {
      hint = _poseHintFor(choreo.primaryPose);
    } else if (!zoneCheck.ok && zoneCheck.hint != null) {
      hint = zoneCheck.hint!;
    } else if (!nmmOk) {
      hint = target.expectedNmm == NmmMarker.question
          ? 'Angkat sedikit alis (ekspresi tanya)'
          : 'Gelengkan kepala ringan';
    } else if (!motionGood && _frameBuffer.length >= 6) {
      hint = 'Gerakkan tangan sesuai arah panduan';
    } else {
      hint = 'Pertahankan gerakan!';
    }

    return PracticeFeedback(
      accuracyPercent: _smoothedAccuracy.round().clamp(0, 100),
      diagnosticHint: hint,
      expressionLabel: exprLabel,
      headMotion: headMotion,
      nmm: nmm,
    );
  }

  String _buildExpressionLabel(
    NmmSignal sig,
    HeadMotion headMotion,
    NmmMarker nmm,
  ) {
    if (headMotion == HeadMotion.shake) return 'Menggeleng';
    if (headMotion == HeadMotion.nod) return 'Mengangguk';
    if (nmm == NmmMarker.question || sig.eyebrowRaiseScore >= 0.32) {
      return 'Alis (?)';
    }
    if (nmm == NmmMarker.negation || sig.browDown >= 0.35) {
      return 'Alis Turun';
    }
    if (sig.mouthSmile >= 0.45) return 'Tersenyum';
    return '';
  }

  /// Estimates `[thumb, index, middle, ring, pinky]` extension from 21 hand landmarks.
  List<bool> _estimateExtendedFingers(List<HandLandmark3D> hand) {
    if (hand.length < 21) {
      return const [true, true, true, true, true];
    }
    final wrist = hand[0];
    double dist3D(HandLandmark3D a, HandLandmark3D b) {
      final dx = a.x - b.x;
      final dy = a.y - b.y;
      final dz = a.z - b.z;
      return math.sqrt(dx * dx + dy * dy + dz * dz);
    }

    final palmScale = math.max(0.04, dist3D(wrist, hand[9]));
    final thumbExtended =
        dist3D(hand[4], hand[17]) > dist3D(hand[2], hand[17]) * 1.15 &&
            dist3D(hand[4], hand[5]) > palmScale * 0.42;

    bool fingerExtended(int mcp, int pip, int tip) {
      return dist3D(wrist, hand[tip]) > dist3D(wrist, hand[pip]) * 1.07 &&
          dist3D(hand[mcp], hand[tip]) > palmScale * 0.55;
    }

    return [
      thumbExtended,
      fingerExtended(5, 6, 8),
      fingerExtended(9, 10, 12),
      fingerExtended(13, 14, 16),
      fingerExtended(17, 18, 20),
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
        : (chinY + 0.14);

    switch (zone) {
      case SignAnchorZone.forehead:
        if (cy <= foreheadY + 0.18 && cy >= foreheadY - 0.15) {
          return (ok: true, score: 1.0, hint: null);
        }
        return (
          ok: false,
          score: 0.35,
          hint: cy > foreheadY + 0.18
              ? 'Angkat tangan lebih dekat ke dahi'
              : 'Turunkan sedikit ke area dahi',
        );
      case SignAnchorZone.chin:
        if ((cy - chinY).abs() <= 0.16) {
          return (ok: true, score: 1.0, hint: null);
        }
        return (
          ok: false,
          score: 0.35,
          hint: cy > chinY + 0.16
              ? 'Angkat tangan ke area dagu'
              : 'Turunkan sedikit ke area dagu',
        );
      case SignAnchorZone.besideHead:
        final faceX = faceAnchor?.centerX ?? 0.5;
        final verticalOk = cy >= foreheadY - 0.12 && cy <= shoulderY + 0.10;
        final lateralOk = (cx - faceX).abs() >= 0.08;
        if (verticalOk && lateralOk) {
          return (ok: true, score: 1.0, hint: null);
        }
        if (!verticalOk) {
          return (
            ok: false,
            score: 0.4,
            hint: 'Angkat tangan setinggi bahu/kepala',
          );
        }
        return (
          ok: false,
          score: 0.55,
          hint: 'Geser tangan sedikit ke samping wajah',
        );
      case SignAnchorZone.chest:
        if (cy >= chinY - 0.04 && cy <= 0.85) {
          return (ok: true, score: 1.0, hint: null);
        }
        return (
          ok: false,
          score: 0.4,
          hint: cy < chinY - 0.04
              ? 'Turunkan tangan ke depan dada'
              : 'Angkat tangan ke area dada',
        );
      case SignAnchorZone.neutralFront:
        if (cy >= 0.16 && cy <= 0.84) {
          return (ok: true, score: 1.0, hint: null);
        }
        return (
          ok: false,
          score: 0.45,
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
          avgHands >= target.handsRequired * 0.6 && motionEnergy > 0.02;
      if (activeTargetMotion) {
        _targetMotionWindows += 1;
      } else {
        _targetMotionWindows = 0;
      }

      final completedViaModel = matchesTarget && inf.confidence >= 0.45;
      final completedViaChoreo = activeTargetMotion &&
          (_smoothedAccuracy >= 72.0 || _targetMotionWindows >= 2);
      final completed = completedViaModel || completedViaChoreo;

      final effectiveConfidence = completed
          ? math.max(inf.confidence, _smoothedAccuracy / 100.0).clamp(0.76, 0.99)
          : math.max(inf.confidence, _smoothedAccuracy / 100.0).clamp(0.1, 0.72);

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
    for (var i = 0; i < 18 && 126 + i < raw.length; i++) {
      pose18[i] = raw[126 + i];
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
