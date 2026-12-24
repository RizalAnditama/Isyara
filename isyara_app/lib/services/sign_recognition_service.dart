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
import 'sign_pack_manager.dart';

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
  bool _isFastDtwOnly = false;
  bool _busyProcessingFrame = false;

  String _activeSignSystemId = 'bisindo';
  SignPackManager? _packManager;
  List<CustomDialectEntry> _packSeedTemplates = const [];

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
  int _goodFrameStreak = 0;
  int _missedHandFrames = 0;
  final List<({double handshape, double acc, double traj, double zone})>
      _recentFrameMetrics = [];

  final StreamController<LandmarkFrame> _landmarkController =
      StreamController<LandmarkFrame>.broadcast();
  final ValueNotifier<LandmarkFrame?> latestFrameNotifier =
      ValueNotifier<LandmarkFrame?>(null);
  final StreamController<SignRecognitionResult> _resultController =
      StreamController<SignRecognitionResult>.broadcast();
  final StreamController<PracticeFeedback> _feedbackController =
      StreamController<PracticeFeedback>.broadcast();

  List<CustomDialectEntry> _customDialects = [];
  bool _adaptivePace = true;
  bool _swapHandedness = false;
  BisindoWord? _targetWord;
  int _lastLatencyMs = 0;

  Stream<LandmarkFrame> get landmarkStream => _landmarkController.stream;
  Stream<SignRecognitionResult> get resultStream => _resultController.stream;
  Stream<PracticeFeedback> get feedbackStream => _feedbackController.stream;

  bool get isInitialized => _initialized;
  bool get isModelLoaded => _isModelLoaded;
  bool get isNativeVisionReady => _nativeBridgeReady;
  int get bufferedFrameCount => _frameBuffer.length;
  int get lastLatencyMs => _lastLatencyMs;
  String get activeSignSystemId => _activeSignSystemId;
  bool get isFastDtwOnly => _isFastDtwOnly;
  int get targetWindowSize => _adaptivePace ? 22 : 16;

  void attachPackManager(SignPackManager packManager) {
    _packManager = packManager;
  }

  Future<void> setActiveSignSystem(
    String signSystemId, {
    SignPackManager? packManager,
  }) async {
    final normalized = signSystemId.trim().toLowerCase();
    if (packManager != null) _packManager = packManager;
    if (normalized.isEmpty) return;
    if (_activeSignSystemId == normalized && _initialized) return;
    _activeSignSystemId = normalized;
    clearBuffer();
    if (_initialized) {
      await _loadActivePackModel();
    }
  }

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
    _resetWindowState();
  }

  void _resetWindowState() {
    _smoothedAccuracy = 0.0;
    _windowBestZoneScore = 0.0;
    _goodFrameStreak = 0;
    _missedHandFrames = 0;
    _recentFrameMetrics.clear();
    latestFrameNotifier.value = null;
  }

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    await _loadActivePackModel();

    try {
      final ok = await _visionChannel.invokeMethod<bool>('init');
      _nativeBridgeReady = ok ?? false;
    } catch (e) {
      debugPrint('Native MediaPipe vision bridge unavailable: $e');
      _nativeBridgeReady = false;
    }
  }

  Future<void> _loadActivePackModel() async {
    _isolateSendPort?.send('dispose');
    _isolate?.kill(priority: Isolate.immediate);
    _isolate = null;
    _isolateSendPort = null;
    _isModelLoaded = false;
    _isFastDtwOnly = false;

    final sys = _activeSignSystemId;
    Uint8List? modelBytes;
    List<String> labels = const [];
    bool fastDtwOnly = false;

    final pm = _packManager;
    if (pm != null) {
      await pm.init();
      final assets = await pm.loadRecognitionAssets(sys);
      modelBytes = assets.modelBytes;
      labels = assets.labels;
      fastDtwOnly = assets.isFastDtwOnly;
      _packSeedTemplates = await pm.loadSeedFastDtwTemplates(sys);
    } else {
      try {
        final rawLabels =
            await rootBundle.loadString('assets/packs/$sys/labels.txt');
        labels = rawLabels
            .split('\n')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();
        final byteData =
            await rootBundle.load('assets/packs/$sys/model.tflite');
        modelBytes = byteData.buffer.asUint8List();
      } catch (_) {
        if (sys == 'bisindo') {
          try {
            final rawLabels =
                await rootBundle.loadString('assets/models/labels.txt');
            labels = rawLabels
                .split('\n')
                .map((e) => e.trim())
                .where((e) => e.isNotEmpty)
                .toList();
            final byteData =
                await rootBundle.load('assets/models/bisindo_model.tflite');
            modelBytes = byteData.buffer.asUint8List();
          } catch (e) {
            debugPrint('Fallback bisindo model load failed: $e');
          }
        } else {
          fastDtwOnly = true;
        }
      }
    }

    _labels = labels.isNotEmpty
        ? labels
        : SignSystemCatalog.wordsFor(sys).map((w) => w.gloss).toList();
    _isFastDtwOnly = fastDtwOnly || modelBytes == null;

    if (!_isFastDtwOnly && modelBytes != null) {
      try {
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
        debugPrint('SignSystem "$sys" TFLite isolate load error: $e');
        _isModelLoaded = false;
      }
    }
  }

  void clearBuffer() {
    _frameBuffer.clear();
    _nmmHistory.clear();
    _headHistory.clear();
    _smoothedHandsByLabel.clear();
    _baselinePitch = null;
    _baselineYaw = null;
    _resetWindowState();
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
          'needFaceNmm': _targetWord?.expectedNmm != NmmMarker.neutral,
          'needPose': _targetWord != null,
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
        _lastLatencyMs = (raw['latencyMs'] as num?)?.toInt() ?? _lastLatencyMs;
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
    latestFrameNotifier.value = frame;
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
      final detailed = _evaluatePracticeFrameDetailed(
        target: target,
        frame: frame,
        headMotion: headMotion,
        smoothedNmm: smoothedNmm,
      );
      _feedbackController.add(detailed.feedback);
      if (frame.hasHand) {
        _frameBuffer.add(frame);
        _recentFrameMetrics.add((
          handshape: detailed.handshapeRatio,
          acc: detailed.rawPct,
          traj: detailed.trajScore,
          zone: detailed.zoneScore,
        ));
      }
    } else if (frame.hasHand) {
      _frameBuffer.add(frame);
    }

    if (!frame.hasHand) return;

    final window = targetWindowSize;
    if (_frameBuffer.length >= window) {
      await _evaluateBufferedWindow();
      const dropCount = 5;
      _frameBuffer.removeRange(0, math.min(dropCount, _frameBuffer.length));
      if (_recentFrameMetrics.isNotEmpty) {
        _recentFrameMetrics.removeRange(
          0,
          math.min(dropCount, _recentFrameMetrics.length),
        );
      }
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
    return _evaluatePracticeFrameDetailed(
      target: target,
      frame: frame,
      headMotion: headMotion,
      smoothedNmm: smoothedNmm,
    ).feedback;
  }

  ({
    PracticeFeedback feedback,
    double handshapeRatio,
    double rawPct,
    double trajScore,
    double zoneScore,
  }) _evaluatePracticeFrameDetailed({
    required BisindoWord target,
    required LandmarkFrame frame,
    HeadMotion headMotion = HeadMotion.neutral,
    NmmMarker? smoothedNmm,
    bool recordMetrics = true,
  }) {
    final nmm = smoothedNmm ?? frame.nmmSignal.classify();
    final choreo = BisindoChoreographies.forWord(target);
    final exprLabel = _buildExpressionLabel(
      frame.nmmSignal,
      headMotion,
      nmm,
    );

    if (!frame.hasHand) {
      if (recordMetrics) {
        _missedHandFrames++;
        if (_missedHandFrames >= 4) {
          _smoothedAccuracy = _smoothedAccuracy * 0.75;
          _goodFrameStreak = math.max(0, _goodFrameStreak - 1);
        }
        if (_missedHandFrames >= 8) {
          _windowBestZoneScore *= 0.85;
        }
      }
      return (
        feedback: PracticeFeedback(
          accuracyPercent: _smoothedAccuracy.round().clamp(0, 100),
          diagnosticHint: 'Posisikan tangan di depan kamera',
          expressionLabel: exprLabel,
          headMotion: headMotion,
          nmm: nmm,
          handCountOk: false,
          handshapeOk: false,
          zoneOk: false,
          trajectoryOk: false,
          nmmOk: target.expectedNmm == NmmMarker.neutral,
        ),
        handshapeRatio: 0.0,
        rawPct: 0.0,
        trajScore: 0.0,
        zoneScore: 0.0,
      );
    }

    if (recordMetrics) {
      _missedHandFrames = 0;
    }

    // 1. Strict Hand Count Gate
    final handCountOk = frame.detectedHandCount >= choreo.handsRequired;
    final handCountScore = handCountOk ? 0.10 : 0.02;

    // 2. Rotation-invariant 3D Joint-Angle Finger Match (supports 1 & 2 hands)
    final nonEmptyHands = frame.hands3D.where((h) => h.isNotEmpty).toList();
    double scorePose(List<HandLandmark3D> hand, HandPoseType pose) {
      final scores = _estimateFingerExtensionScores(hand);
      final expected = Hand3DKinematics.expectedFingersForPose(pose);

      if (pose == HandPoseType.pointIndex) {
        double dist3(HandLandmark3D a, HandLandmark3D b) {
          final dx = a.x - b.x;
          final dy = a.y - b.y;
          final dz = a.z - b.z;
          return math.sqrt(dx * dx + dy * dy + dz * dz);
        }
        final palmScale = hand.length >= 21
            ? math.max(0.04, dist3(hand[0], hand[9]))
            : 0.1;
        final indexMiddleSep = hand.length >= 21
            ? dist3(hand[8], hand[12]) / palmScale
            : 0.0;
        final indexPalmSep = hand.length >= 21
            ? dist3(hand[8], hand[10]) / palmScale
            : 0.0;

        final maxOther = math.max(scores[2], math.max(scores[3], scores[4]));
        final indexExt = ((scores[1] - 0.25) / 0.42).clamp(0.0, 1.0);
        final indexDom = ((scores[1] - maxOther + 0.05) / 0.30).clamp(0.0, 1.0);
        final sepScore = ((math.max(indexMiddleSep, indexPalmSep) - 0.22) / 0.30)
            .clamp(0.0, 1.0);
        var indexMatch = math.max(indexExt, indexDom);
        final mMatch = ((0.74 - scores[2]) / 0.40).clamp(0.0, 1.0);
        final rMatch = ((0.74 - scores[3]) / 0.40).clamp(0.0, 1.0);
        final pMatch = ((0.74 - scores[4]) / 0.40).clamp(0.0, 1.0);
        if (mMatch >= 0.65 &&
            rMatch >= 0.65 &&
            pMatch >= 0.65 &&
            (scores[1] >= 0.28 ||
                scores[1] >= maxOther + 0.06 ||
                indexMiddleSep >= 0.32)) {
          indexMatch = math.max(indexMatch, math.max(0.82, sepScore));
        } else {
          indexMatch = math.max(indexMatch, sepScore * 0.85);
        }
        final thumbMatch = ((0.90 - scores[0]) / 0.45).clamp(0.45, 1.0);
        var ratio = thumbMatch * 0.05 +
            indexMatch * 0.38 +
            mMatch * 0.19 +
            rMatch * 0.19 +
            pMatch * 0.19;
        var contradictionCount = 0;
        if (indexMatch < 0.35) contradictionCount++;
        if (mMatch < 0.35) contradictionCount++;
        if (rMatch < 0.35) contradictionCount++;
        if (pMatch < 0.35) contradictionCount++;
        if (contradictionCount >= 2) {
          ratio *= 0.55;
        }
        return ratio.clamp(0.0, 1.0);
      }

      if (pose == HandPoseType.flatPalm) {
        final ext = scores.sublist(1).where((s) => s >= 0.34).length;
        final thumbMatch = ((scores[0] - 0.15) / 0.40).clamp(0.55, 1.0);
        var ratio = thumbMatch * 0.06;
        var contradictionCount = 0;
        for (var i = 1; i <= 4; i++) {
          final m = ((scores[i] - 0.25) / 0.40).clamp(0.0, 1.0);
          if (m < 0.35) contradictionCount++;
          ratio += m * 0.235;
        }
        if (ext >= 3) {
          ratio = math.max(ratio, 0.78);
        } else if (contradictionCount >= 2) {
          ratio *= 0.55;
        }
        return ratio.clamp(0.0, 1.0);
      }

      const weights = [0.12, 0.22, 0.22, 0.22, 0.22];
      var ratio = 0.0;
      var contradictionCount = 0;
      for (var i = 0; i < 5; i++) {
        final match = expected[i]
            ? ((scores[i] - 0.35) / 0.45).clamp(0.0, 1.0)
            : ((0.68 - scores[i]) / 0.40).clamp(0.0, 1.0);
        if (match < 0.35) contradictionCount++;
        ratio += match * weights[i];
      }
      if (contradictionCount >= 2) {
        ratio *= 0.55;
      }
      return ratio.clamp(0.0, 1.0);
    }

    var bestHand = nonEmptyHands.first;
    var bestPrimaryRatio = -1.0;
    var bestZoneCheck = _evaluateZone(
      hand: bestHand,
      zone: choreo.anchorZone,
      faceAnchor: frame.faceAnchor,
      pose2D: frame.pose2D,
    );

    final secondaryPose = choreo.keyframes
        .map((k) => k.secondaryPose)
        .firstWhere((p) => p != null, orElse: () => null);

    var handshapeRatio = 0.0;
    if (choreo.handsRequired >= 2 && nonEmptyHands.length >= 2) {
      final sPose = secondaryPose ?? choreo.primaryPose;
      final p0 = scorePose(nonEmptyHands[0], choreo.primaryPose);
      final s1 = scorePose(nonEmptyHands[1], sPose);
      final p1 = scorePose(nonEmptyHands[1], choreo.primaryPose);
      final s0 = scorePose(nonEmptyHands[0], sPose);

      final comboA = p0 * 0.60 + s1 * 0.40;
      final comboB = p1 * 0.60 + s0 * 0.40;
      if (comboA >= comboB) {
        handshapeRatio = comboA;
        bestHand = nonEmptyHands[0];
        bestZoneCheck = _evaluateZone(
          hand: bestHand,
          zone: choreo.anchorZone,
          faceAnchor: frame.faceAnchor,
          pose2D: frame.pose2D,
        );
      } else {
        handshapeRatio = comboB;
        bestHand = nonEmptyHands[1];
        bestZoneCheck = _evaluateZone(
          hand: bestHand,
          zone: choreo.anchorZone,
          faceAnchor: frame.faceAnchor,
          pose2D: frame.pose2D,
        );
      }
    } else {
      for (final candidate in nonEmptyHands) {
        final ratio = scorePose(candidate, choreo.primaryPose);
        final zc = _evaluateZone(
          hand: candidate,
          zone: choreo.anchorZone,
          faceAnchor: frame.faceAnchor,
          pose2D: frame.pose2D,
        );
        if (ratio + zc.score * 0.25 >
            bestPrimaryRatio + bestZoneCheck.score * 0.25) {
          bestPrimaryRatio = ratio;
          bestHand = candidate;
          bestZoneCheck = zc;
        }
      }
      handshapeRatio = bestPrimaryRatio.clamp(0.0, 1.0);
    }

    // 3. Anatomical Zone Score
    if (recordMetrics) {
      _windowBestZoneScore = math.max(
        bestZoneCheck.score,
        _windowBestZoneScore * 0.90,
      );
    }
    final effectiveZoneScore = math.max(
      bestZoneCheck.score,
      _windowBestZoneScore * 0.85,
    );

    // 4. Human-Tolerant Trajectory Corridor, Motion & Direction Score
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
    final trajEval = _evaluateTrajectoryAlignment(
      target,
      frame,
      bestHand,
      motionEnergy,
    );

    // 5. Non-Manual Markers (NMM): only rewarded when word expects NMM
    var nmmOk = true;
    if (target.expectedNmm == NmmMarker.question) {
      nmmOk = nmm == NmmMarker.question ||
          frame.nmmSignal.eyebrowRaiseScore >= 0.28;
    } else if (target.expectedNmm == NmmMarker.negation) {
      nmmOk = nmm == NmmMarker.negation || headMotion == HeadMotion.shake;
    }

    final double weightedScore;
    if (target.expectedNmm == NmmMarker.neutral) {
      weightedScore = handCountScore +
          handshapeRatio * 0.45 +
          effectiveZoneScore * 0.20 +
          trajEval.score * 0.25;
    } else {
      weightedScore = handCountScore +
          handshapeRatio * 0.38 +
          effectiveZoneScore * 0.18 +
          trajEval.score * 0.22 +
          (nmmOk ? 0.12 : 0.0);
    }

    var rawPct = (weightedScore * 100).clamp(0.0, 100.0);
    if (!handCountOk) {
      rawPct = math.min(rawPct, 42.0);
    } else if (handshapeRatio < 0.55) {
      rawPct = math.min(rawPct, 54.0);
    }

    if (recordMetrics) {
      _smoothedAccuracy = _smoothedAccuracy == 0.0
          ? rawPct
          : (_smoothedAccuracy * 0.60 + rawPct * 0.40);
      final allFrameGatesOk = handCountOk &&
          handshapeRatio >= 0.66 &&
          effectiveZoneScore >= 0.60 &&
          trajEval.ok &&
          nmmOk &&
          rawPct >= 68.0;
      if (allFrameGatesOk) {
        _goodFrameStreak++;
      } else {
        _goodFrameStreak = math.max(0, _goodFrameStreak - 1);
      }
    }

    final handshapeOk = handshapeRatio >= 0.66;
    final zoneOk = bestZoneCheck.ok || effectiveZoneScore >= 0.60;
    final trajectoryOk = _frameBuffer.length < 6 ? true : trajEval.ok;

    // Specific highest-priority diagnostic emphasizing exact user mistake
    final String hint;
    if (!handCountOk) {
      hint = 'Gunakan 2 tangan (${frame.detectedHandCount}/2)';
    } else if (!handshapeOk) {
      hint = 'Jari belum tepat: ${_poseHintFor(choreo.primaryPose)}';
    } else if (!zoneOk) {
      hint = bestZoneCheck.hint ?? 'Posisikan tangan sesuai area panduan';
    } else if (!nmmOk) {
      hint = target.expectedNmm == NmmMarker.question
          ? 'Angkat sedikit alis (ekspresi tanya)'
          : 'Gelengkan kepala ringan';
    } else if (!trajectoryOk) {
      hint = trajEval.hint ?? 'Ikuti pola arah gerakan (tidak harus persis di garis)';
    } else {
      hint = 'Bagus! Pertahankan gerakan!';
    }

    return (
      feedback: PracticeFeedback(
        accuracyPercent: _smoothedAccuracy.round().clamp(0, 100),
        diagnosticHint: hint,
        expressionLabel: exprLabel,
        headMotion: headMotion,
        nmm: nmm,
        handCountOk: handCountOk,
        handshapeOk: handshapeOk,
        zoneOk: zoneOk,
        trajectoryOk: trajectoryOk,
        nmmOk: nmmOk,
      ),
      handshapeRatio: handshapeRatio,
      rawPct: rawPct,
      trajScore: trajEval.ok ? trajEval.score : math.min(trajEval.score, 0.45),
      zoneScore: bestZoneCheck.score,
    );
  }

  /// Evaluates translation-invariant wrist motion pattern, 1-hand / 2-hand
  /// coordination, travel distance, and directional alignment.
  /// Users do not need to place hands strictly over the drawn guide line as long
  /// as they trace the matching gesture shape, direction, and hand count.
  ({double score, bool ok, String? hint}) _evaluateTrajectoryAlignment(
    BisindoWord target,
    LandmarkFrame currentFrame,
    List<HandLandmark3D> currentHand,
    double motionEnergy,
  ) {
    if (_frameBuffer.length < 4 ||
        target.trajectoryPoints.isEmpty ||
        currentHand.isEmpty) {
      return (score: 0.50, ok: true, hint: null);
    }

    final slice = _frameBuffer
        .sublist(math.max(0, _frameBuffer.length - 12));

    List<Offset> extractWristTrack({
      required bool wantLeftHand,
      int? fallbackIndex,
    }) {
      final track = <Offset>[];
      for (final f in slice) {
        final hands = f.hands3D;
        if (hands.isEmpty) continue;
        List<HandLandmark3D>? picked;
        if (f.handedness.length == hands.length) {
          final idx = f.handedness.indexOf(wantLeftHand ? 'Left' : 'Right');
          if (idx >= 0) picked = hands[idx];
        }
        if (picked == null &&
            fallbackIndex != null &&
            fallbackIndex < hands.length) {
          picked = hands[fallbackIndex];
        }
        picked ??= wantLeftHand && hands.length >= 2 ? hands[1] : hands.first;
        if (picked.isNotEmpty) {
          track.add(picked[0].offset);
        }
      }
      return track;
    }

    Offset centroidOf(List<Offset> pts) {
      var sx = 0.0;
      var sy = 0.0;
      for (final p in pts) {
        sx += p.dx;
        sy += p.dy;
      }
      return Offset(sx / pts.length, sy / pts.length);
    }

    double rmsRadiusOf(List<Offset> centered) {
      var sq = 0.0;
      for (final p in centered) {
        sq += p.dx * p.dx + p.dy * p.dy;
      }
      return math.sqrt(sq / centered.length);
    }

    double trackTravel(List<Offset> track) {
      var dist = 0.0;
      for (var i = 1; i < track.length; i++) {
        dist += (track[i] - track[i - 1]).distance;
      }
      return dist;
    }

    double patternScoreFor(
      List<Offset> track,
      List<Offset> poly, {
      bool allowMirrorX = false,
      bool allowStationaryBase = false,
    }) {
      if (track.isEmpty || poly.isEmpty) return 0.7;

      // 1. Absolute corridor bonus if the user directly traces on top of the guide
      double absMeanDist(List<Offset> targetPoly) {
        var distSum = 0.0;
        for (final pt in track) {
          distSum += _distanceToPolyline(pt, targetPoly);
        }
        return distSum / track.length;
      }

      var bestAbsDist = absMeanDist(poly);
      if (allowMirrorX) {
        final mirroredAbs =
            poly.map((p) => Offset(1.0 - p.dx, p.dy)).toList(growable: false);
        bestAbsDist = math.min(bestAbsDist, absMeanDist(mirroredAbs));
      }
      final double absScore;
      if (bestAbsDist <= 0.14) {
        absScore = 1.0;
      } else if (bestAbsDist < 0.34) {
        absScore = (1.0 - ((bestAbsDist - 0.14) / 0.20) * 0.90).clamp(0.10, 1.0);
      } else {
        absScore = 0.0;
      }

      // 2. Translation-invariant shape pattern matching (shift/position independent)
      if (track.length < 2 || poly.length < 2) {
        return math.max(absScore, 0.72);
      }
      final cT = centroidOf(track);
      final cP = centroidOf(poly);
      final centeredTrack =
          track.map((p) => p - cT).toList(growable: false);
      final centeredPoly =
          poly.map((p) => p - cP).toList(growable: false);
      final spanT = rmsRadiusOf(centeredTrack);
      final spanP = rmsRadiusOf(centeredPoly);

      // Static hold/base hands (e.g. non-dominant hand in pagi/nama/belajar/kapan)
      final isStaticPoly = spanP < (allowStationaryBase ? 0.055 : 0.035);
      if (isStaticPoly) {
        if (spanT <= 0.10) return math.max(absScore, 1.0);
        if (spanT <= 0.18) {
          return math.max(
            absScore,
            (1.0 - ((spanT - 0.10) / 0.08) * 0.55).clamp(0.35, 1.0),
          );
        }
        return math.max(absScore, 0.35);
      }

      if (spanT < 0.014) {
        return math.max(absScore, 0.25);
      }

      final scale = (spanP / spanT).clamp(0.55, 1.80);
      final scaledTrack =
          centeredTrack.map((p) => p * scale).toList(growable: false);

      double meanShapeDist(List<Offset> refPoly) {
        var distSum = 0.0;
        for (final pt in scaledTrack) {
          distSum += _distanceToPolyline(pt, refPoly);
        }
        return distSum / scaledTrack.length;
      }

      var minShapeDist = meanShapeDist(centeredPoly);
      if (allowMirrorX) {
        final mirroredCentered =
            centeredPoly.map((p) => Offset(-p.dx, p.dy)).toList(growable: false);
        minShapeDist = math.min(minShapeDist, meanShapeDist(mirroredCentered));
      }

      final normErr = minShapeDist / math.max(0.06, spanP);
      final double shapeScore;
      if (normErr <= 0.58) {
        shapeScore = 1.0;
      } else if (normErr < 1.38) {
        shapeScore =
            (1.0 - ((normErr - 0.58) / 0.80) * 0.85).clamp(0.15, 1.0);
      } else {
        shapeScore = 0.15;
      }

      return math.max(absScore, shapeScore);
    }

    final rightTrack = extractWristTrack(wantLeftHand: false, fallbackIndex: 0);
    if (rightTrack.length < 3) {
      return (score: 0.68, ok: true, hint: null);
    }

    var primaryTrack = rightTrack;
    var corridorScore = patternScoreFor(
      rightTrack,
      target.trajectoryPoints,
      allowMirrorX: target.handsRequired == 1,
    );
    var travelDist = trackTravel(rightTrack);

    if (target.handsRequired >= 2 &&
        target.secondaryTrajectoryPoints.isNotEmpty &&
        currentFrame.detectedHandCount >= 2) {
      final leftTrack =
          extractWristTrack(wantLeftHand: true, fallbackIndex: 1);
      if (leftTrack.length >= 3) {
        final directScore = corridorScore * 0.55 +
            patternScoreFor(
                  leftTrack,
                  target.secondaryTrajectoryPoints,
                  allowStationaryBase: true,
                ) *
                0.45;
        final swappedScore = patternScoreFor(
                  leftTrack,
                  target.trajectoryPoints,
                  allowMirrorX: true,
                ) *
                0.55 +
            patternScoreFor(
                  rightTrack,
                  target.secondaryTrajectoryPoints,
                  allowMirrorX: true,
                  allowStationaryBase: true,
                ) *
                0.45;
        if (swappedScore > directScore) {
          corridorScore = swappedScore;
          primaryTrack = leftTrack;
        } else {
          corridorScore = directScore;
        }
        travelDist = math.max(travelDist, trackTravel(leftTrack));
      }
    }

    final isHoldFriendly = target.allowHoldGesture;
    final isForwardPush = target.isForwardPush;

    // Measure Z-axis push toward camera via apparent 2D palm-scale growth
    var scaleTravel = 0.0;
    var netScaleGrowth = 0.0;
    if (isForwardPush) {
      double? firstScale;
      double? prevScale;
      var maxScale = 0.0;
      for (final f in slice) {
        if (f.hands3D.isEmpty || f.hands3D.first.length <= 9) continue;
        final h = f.hands3D.first;
        final s = (h[0].offset - h[9].offset).distance;
        firstScale ??= s;
        if (s > maxScale) maxScale = s;
        if (prevScale != null) {
          scaleTravel += (s - prevScale).abs();
        }
        prevScale = s;
      }
      if (firstScale != null) {
        netScaleGrowth = maxScale - firstScale;
      }
    }
    final pushedForward =
        isForwardPush && (netScaleGrowth >= 0.012 || scaleTravel >= 0.022);
    if (pushedForward) {
      corridorScore = math.max(corridorScore, 0.85);
    }

    final effectiveTravel = travelDist + (isForwardPush ? scaleTravel * 2.2 : 0.0);
    final motionOk = isHoldFriendly
        ? (effectiveTravel >= 0.020 ||
            motionEnergy >= 0.006 ||
            corridorScore >= 0.75)
        : (effectiveTravel >= 0.065 || motionEnergy >= 0.014 || pushedForward);
    final double motionScore;
    if (effectiveTravel >= (isHoldFriendly ? 0.020 : 0.065) ||
        pushedForward ||
        (isHoldFriendly && corridorScore >= 0.75)) {
      motionScore = 1.0;
    } else if (effectiveTravel >= (isHoldFriendly ? 0.010 : 0.035) ||
        motionEnergy >= (isHoldFriendly ? 0.005 : 0.010)) {
      motionScore = 0.60;
    } else {
      motionScore = 0.20;
    }

    var dirScore = 1.0;
    var dirReversed = false;
    if (!isHoldFriendly &&
        target.trajectoryPoints.length >= 2 &&
        !target.curvedTrajectory) {
      final expectedDelta =
          target.trajectoryPoints.last - target.trajectoryPoints.first;
      final expLen = expectedDelta.distance;
      if (expLen >= 0.09) {
        final actualDelta = primaryTrack.last - primaryTrack.first;
        final actLen = actualDelta.distance;
        if (pushedForward && actualDelta.dy >= -0.06) {
          dirScore = 1.0;
        } else if (isForwardPush &&
            target.id == 'terima_kasih' &&
            actualDelta.dy >= -0.05) {
          dirScore = math.max(dirScore, 0.80);
        } else if (actLen >= 0.04) {
          var cosSim = ((actualDelta.dx * expectedDelta.dx +
                      actualDelta.dy * expectedDelta.dy) /
                  (actLen * expLen))
              .clamp(-1.0, 1.0);
          if (target.handsRequired == 1) {
            final mirroredCos = ((actualDelta.dx * (-expectedDelta.dx) +
                        actualDelta.dy * expectedDelta.dy) /
                    (actLen * expLen))
                .clamp(-1.0, 1.0);
            cosSim = math.max(cosSim, mirroredCos);
          }
          if (cosSim >= 0.25) {
            dirScore = 1.0;
          } else if (cosSim >= 0.05) {
            dirScore = 0.60;
          } else {
            dirScore = 0.15;
            dirReversed = true;
          }
        }
      }
    }

    final score =
        (corridorScore * 0.45 + motionScore * 0.30 + dirScore * 0.25)
            .clamp(0.0, 1.0);
    final ok = score >= 0.60 &&
        motionOk &&
        !dirReversed &&
        corridorScore >= 0.45;

    String? hint;
    if (!ok) {
      if (!motionOk) {
        hint = 'Gerakkan tangan (jangan diam) mengikuti pola';
      } else if (corridorScore < 0.50) {
        hint = 'Ikuti pola arah gerakan (tidak harus persis di garis)';
      } else if (dirReversed) {
        hint = 'Arah gerakan terbalik: ikuti urutan titik';
      } else {
        hint = 'Ikuti pola arah gerakan tangan sesuai contoh';
      }
    }

    return (score: score, ok: ok, hint: hint);
  }

  double _distanceToPolyline(Offset pt, List<Offset> poly) {
    if (poly.isEmpty) return 1.0;
    if (poly.length == 1) return (pt - poly.first).distance;
    var minDist = double.infinity;
    for (var i = 0; i < poly.length - 1; i++) {
      final a = poly[i];
      final b = poly[i + 1];
      final ab = b - a;
      final lenSq = ab.dx * ab.dx + ab.dy * ab.dy;
      if (lenSq < 1e-6) {
        final d = (pt - a).distance;
        if (d < minDist) minDist = d;
        continue;
      }
      final t =
          (((pt.dx - a.dx) * ab.dx + (pt.dy - a.dy) * ab.dy) / lenSq).clamp(
        0.0,
        1.0,
      );
      final proj = Offset(a.dx + ab.dx * t, a.dy + ab.dy * t);
      final d = (pt - proj).distance;
      if (d < minDist) minDist = d;
    }
    return minDist;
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
        if (cy <= foreheadY + 0.28 && cy >= foreheadY - 0.18) {
          return (ok: true, score: 1.0, hint: null);
        }
        return (
          ok: false,
          score: 0.40,
          hint: cy > foreheadY + 0.28
              ? 'Angkat tangan lebih dekat ke dahi'
              : 'Turunkan sedikit ke area dahi',
        );
      case SignAnchorZone.chin:
        final topY = hand.length > 12 ? math.min(cy, hand[12].y) : cy;
        if ((topY >= foreheadY - 0.12 && topY <= chinY + 0.30) ||
            (cy >= foreheadY && cy <= 0.84)) {
          return (ok: true, score: 1.0, hint: null);
        }
        return (
          ok: false,
          score: 0.40,
          hint: topY > chinY + 0.30
              ? 'Angkat ujung jari ke area dagu lalu dorong ke depan'
              : 'Turunkan sedikit ke area dagu',
        );
      case SignAnchorZone.besideHead:
        final faceX = faceAnchor?.centerX ?? 0.5;
        final verticalOk = cy >= foreheadY - 0.18 && cy <= shoulderY + 0.22;
        final lateralOk = (cx - faceX).abs() >= 0.04;
        if (verticalOk) {
          return (ok: true, score: lateralOk ? 1.0 : 0.85, hint: null);
        }
        return (
          ok: false,
          score: 0.45,
          hint: 'Angkat tangan setinggi bahu atau wajah',
        );
      case SignAnchorZone.chest:
        if (cy >= chinY - 0.14 && cy <= 0.92) {
          return (ok: true, score: 1.0, hint: null);
        }
        return (
          ok: false,
          score: 0.45,
          hint: cy < chinY - 0.14
              ? 'Turunkan tangan ke depan dada'
              : 'Angkat tangan ke area dada',
        );
      case SignAnchorZone.neutralFront:
        if (cy >= 0.10 && cy <= 0.92) {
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
      case HandPoseType.fPinch:
        return 'Pertemukan ujung ibu jari dan jari telunjuk';
    }
  }

  /// Captures a sequence of normalized 126-dim hand frames for legacy FastDTW callers.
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

  /// Captures a sequence of normalized 144-dim (Hands + Upper Pose) frames for Few-Shot FastDTW.
  List<List<double>> extractRecentSequence144({int maxFrames = 30}) {
    final slice = _frameBuffer.length <= maxFrames
        ? _frameBuffer
        : _frameBuffer.sublist(_frameBuffer.length - maxFrames);
    return slice
        .map((f) => FastDtwEngine.normalizeFeatureVector144(f.features144))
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
    final seq144 = _frameBuffer
        .map((f) => FastDtwEngine.normalizeFeatureVector144(f.features144))
        .toList();

    // 1. Check Few-Shot FastDTW Custom Dialects (filtered by active Sign System)
    if (_customDialects.isNotEmpty &&
        FastDtwEngine.meanMotionEnergy(seq144) > 0.015) {
      final dtwMatch = _fastDtw.matchBest(
        seq144,
        _customDialects,
        activeSignSystemId: _activeSignSystemId,
      );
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

    // 2. If active Sign System is fastdtw_only (no TFLite), match against pack seed templates
    if (_isFastDtwOnly) {
      if (_packSeedTemplates.isNotEmpty &&
          FastDtwEngine.meanMotionEnergy(seq144) > 0.012) {
        final seedMatch = _fastDtw.matchBest(
          seq144,
          _packSeedTemplates,
          activeSignSystemId: _activeSignSystemId,
        );
        if (seedMatch != null && seedMatch.confidence >= 0.65) {
          final matchedWord = SignSystemCatalog.findByLabelOrGloss(
            seedMatch.entry.conceptId ?? seedMatch.entry.word,
            signSystemId: _activeSignSystemId,
          );
          _resultController.add(
            SignRecognitionResult(
              wordLabel: matchedWord?.label ?? seedMatch.entry.word,
              gloss: matchedWord?.gloss ?? seedMatch.entry.word.toUpperCase(),
              confidence: seedMatch.confidence,
              nmm: nmm,
              source: RecognitionSource.fastDtw,
              evaluation: SignEvaluation.correct,
              coachFeedback:
                  'Cocok via paket FastDTW ${seedMatch.entry.signSystemId.toUpperCase()}!',
            ),
          );
        }
      }
      return;
    }

    // 3. Resample window (30 or 45 Adaptive Pace frames) -> exactly 30 frames for Bi-GRU
    final resampled30 =
        _resampleTo30(_frameBuffer.map((f) => f.features144).toList());
    final inf = await _runIsolateInference(resampled30);

    final predictedGloss =
        (inf.classIndex >= 0 && inf.classIndex < _labels.length)
            ? _labels[inf.classIndex]
            : 'HALO';
    final matchedWord = SignSystemCatalog.findByLabelOrGloss(
      predictedGloss,
      signSystemId: _activeSignSystemId,
    );
    final label = matchedWord?.label ?? predictedGloss;

    // 4. Evaluate against target word combining TFLite + strict biomechanical gates
    final target = _targetWord;
    if (target != null) {
      final matchesTarget =
          label.toLowerCase() == target.label.toLowerCase() ||
              predictedGloss.toUpperCase() == target.gloss.toUpperCase();

      final sufficientHandFrames = _frameBuffer
          .where((f) => f.detectedHandCount >= target.handsRequired)
          .length;
      final handCountGate =
          (sufficientHandFrames / _frameBuffer.length) >= 0.65;

      double avgHandshape = 0.0;
      double meanWindowAcc = 0.0;
      double windowBestZone = _windowBestZoneScore;
      double windowBestTraj = 0.0;
      if (_recentFrameMetrics.isNotEmpty) {
        for (final m in _recentFrameMetrics) {
          avgHandshape += m.handshape;
          meanWindowAcc += m.acc;
          if (m.zone > windowBestZone) windowBestZone = m.zone;
          if (m.traj > windowBestTraj) windowBestTraj = m.traj;
        }
        avgHandshape /= _recentFrameMetrics.length;
        meanWindowAcc /= _recentFrameMetrics.length;
      }

      final isHoldFriendly = target.allowHoldGesture;
      final isForwardPush = target.isForwardPush;
      final motionEnergy = FastDtwEngine.meanMotionEnergy(seq144);
      var wristTravelPrimary = 0.0;
      var wristTravelSecondary = 0.0;
      var scaleTravel = 0.0;
      for (var i = 1; i < _frameBuffer.length; i++) {
        final prev = _frameBuffer[i - 1].hands3D;
        final curr = _frameBuffer[i].hands3D;
        if (prev.isNotEmpty &&
            prev.first.isNotEmpty &&
            curr.isNotEmpty &&
            curr.first.isNotEmpty) {
          wristTravelPrimary +=
              (curr.first[0].offset - prev.first[0].offset).distance;
          if (isForwardPush &&
              prev.first.length > 9 &&
              curr.first.length > 9) {
            final sPrev = (prev.first[0].offset - prev.first[9].offset).distance;
            final sCurr = (curr.first[0].offset - curr.first[9].offset).distance;
            scaleTravel += (sCurr - sPrev).abs();
          }
        }
        if (prev.length >= 2 &&
            prev[1].isNotEmpty &&
            curr.length >= 2 &&
            curr[1].isNotEmpty) {
          wristTravelSecondary +=
              (curr[1][0].offset - prev[1][0].offset).distance;
        }
      }
      final wristTravel = math.max(wristTravelPrimary, wristTravelSecondary) +
          (isForwardPush ? scaleTravel * 2.2 : 0.0);
      final hasMotion = wristTravel >= (isHoldFriendly ? 0.020 : 0.065) ||
          motionEnergy > (isHoldFriendly ? 0.006 : 0.012) ||
          (isHoldFriendly && avgHandshape >= 0.68 && windowBestZone >= 0.70);

      var nmmOk = true;
      final latestSignal = _frameBuffer.last.nmmSignal;
      if (target.expectedNmm == NmmMarker.question) {
        nmmOk = nmm == NmmMarker.question ||
            latestSignal.eyebrowRaiseScore >= 0.28;
      } else if (target.expectedNmm == NmmMarker.negation) {
        nmmOk = nmm == NmmMarker.negation;
      }

      final handshapeGate = avgHandshape >= 0.66;
      final zoneGate = windowBestZone >= 0.60;
      final trajectoryGate =
          windowBestTraj >= (isHoldFriendly ? 0.55 : 0.60) && hasMotion;
      final allGatesOk =
          handCountGate && handshapeGate && zoneGate && trajectoryGate && nmmOk;

      final completedViaModel =
          allGatesOk && matchesTarget && inf.confidence >= 0.55;
      final completedViaChoreo =
          allGatesOk && meanWindowAcc >= 70.0 && _goodFrameStreak >= 5;
      final completed = completedViaModel || completedViaChoreo;

      final latestDetailed = _evaluatePracticeFrameDetailed(
        target: target,
        frame: _frameBuffer.last,
        smoothedNmm: nmm,
        recordMetrics: false,
      );
      final latestFb = latestDetailed.feedback;

      final SignEvaluation eval;
      if (completed) {
        eval = SignEvaluation.correct;
      } else if (handCountGate &&
          avgHandshape >= 0.62 &&
          zoneGate &&
          trajectoryGate &&
          nmmOk &&
          meanWindowAcc >= 64.0) {
        eval = SignEvaluation.almost;
      } else {
        eval = SignEvaluation.retry;
      }

      final double effectiveConfidence;
      if (eval == SignEvaluation.correct) {
        effectiveConfidence =
            math.max(inf.confidence, meanWindowAcc / 100.0).clamp(0.75, 0.99);
      } else if (eval == SignEvaluation.almost) {
        effectiveConfidence = (meanWindowAcc / 100.0).clamp(0.50, 0.72);
      } else {
        effectiveConfidence = (meanWindowAcc / 100.0).clamp(0.12, 0.49);
      }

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
    latestFrameNotifier.dispose();
  }
}
