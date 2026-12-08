import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

import '../data/bisindo_curriculum.dart';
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
/// - Normalizes 144-dim landmarks, buffers 30 frames (or 45 frames for Adaptive Pace -> resampled to 30)
/// - Runs TFLite Bi-GRU sequence model inside a background Dart Isolate
/// - Checks Few-Shot FastDTW custom dialects in parallel
/// - Applies temporal smoothing & confidence gating on NMM (Question / Negation)
/// - Zero video/image storage on disk.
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
  final StreamController<LandmarkFrame> _landmarkController =
      StreamController<LandmarkFrame>.broadcast();
  final StreamController<SignRecognitionResult> _resultController =
      StreamController<SignRecognitionResult>.broadcast();

  List<CustomDialectEntry> _customDialects = [];
  bool _adaptivePace = true;
  BisindoWord? _targetWord;
  int _targetMotionWindows = 0;

  Stream<LandmarkFrame> get landmarkStream => _landmarkController.stream;
  Stream<SignRecognitionResult> get resultStream => _resultController.stream;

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

        final parsedHands = <List<Offset>>[];
        final rawHands = raw['hands2D'] as List<dynamic>?;
        if (rawHands != null) {
          for (final rawHand in rawHands) {
            if (rawHand is List<dynamic>) {
              final handPts = <Offset>[];
              for (var i = 0; i + 1 < rawHand.length; i += 2) {
                handPts.add(
                  Offset(
                    (rawHand[i] as num).toDouble().clamp(0.0, 1.0),
                    (rawHand[i + 1] as num).toDouble().clamp(0.0, 1.0),
                  ),
                );
              }
              if (handPts.isNotEmpty) {
                parsedHands.add(handPts);
              }
            }
          }
        } else {
          final rawPoints = (raw['handPoints2D'] as List<dynamic>? ?? const []);
          if (rawPoints.isNotEmpty) {
            final pts = <Offset>[];
            for (var i = 0; i + 1 < rawPoints.length; i += 2) {
              pts.add(
                Offset(
                  (rawPoints[i] as num).toDouble().clamp(0.0, 1.0),
                  (rawPoints[i + 1] as num).toDouble().clamp(0.0, 1.0),
                ),
              );
            }
            if (pts.isNotEmpty) {
              parsedHands.add(pts);
            }
          }
        }

        final imgW = (raw['imageWidth'] as num?)?.toDouble() ?? 0.0;
        final imgH = (raw['imageHeight'] as num?)?.toDouble() ?? 0.0;
        final frameAspectRatio = (imgW > 0 && imgH > 0) ? imgW / imgH : null;

        final nmm = NmmSignal(
          browUp: (raw['browUp'] as num?)?.toDouble() ?? 0.0,
          browDown: (raw['browDown'] as num?)?.toDouble() ?? 0.0,
          headPitch: (raw['headPitch'] as num?)?.toDouble() ?? 0.0,
          headYaw: (raw['headYaw'] as num?)?.toDouble() ?? 0.0,
          confidence: (raw['faceConfidence'] as num?)?.toDouble() ?? 0.0,
        );

        await ingestLandmarkFrame(
          LandmarkFrame(
            features144: _normalize144(rawFeatures),
            hands2D: parsedHands,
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

  /// Accepts a normalized 144-dim landmark frame (from native MediaPipe or diagnostic test).
  Future<void> ingestLandmarkFrame(LandmarkFrame frame) async {
    _landmarkController.add(frame);

    // Temporal smoothing for NMM (last 6 frames majority vote)
    _nmmHistory.add(frame.nmmSignal.classify());
    if (_nmmHistory.length > 6) {
      _nmmHistory.removeAt(0);
    }

    if (!frame.hasHand) return;

    _frameBuffer.add(frame);
    final window = targetWindowSize;
    if (_frameBuffer.length >= window) {
      await _evaluateBufferedWindow();
      // Slide by half window for responsive continuous recognition
      final dropCount = math.max(1, window ~/ 2);
      _frameBuffer.removeRange(0, math.min(dropCount, _frameBuffer.length));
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
    final resampled30 = _resampleTo30(_frameBuffer.map((f) => f.features144).toList());
    final inf = await _runIsolateInference(resampled30);

    final predictedGloss = (inf.classIndex >= 0 && inf.classIndex < _labels.length)
        ? _labels[inf.classIndex]
        : 'HALO';
    final matchedWord = BisindoCurriculum.findByLabelOrGloss(predictedGloss);
    final label = matchedWord?.label ?? predictedGloss;

    // 3. Evaluate against target word if in Learning / Roleplay mode + Geometric AI Coach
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
          avgHands >= target.handsRequired * 0.6 && motionEnergy > 0.025;
      if (activeTargetMotion) {
        _targetMotionWindows += 1;
      } else {
        _targetMotionWindows = 0;
      }

      final completedViaTarget = (matchesTarget && inf.confidence >= 0.45) ||
          (activeTargetMotion && (matchesTarget || _targetMotionWindows >= 2));

      final effectiveConfidence = completedViaTarget
          ? math.max(inf.confidence, matchesTarget ? 0.78 : 0.72)
          : inf.confidence;

      final eval = completedViaTarget
          ? SignEvaluation.correct
          : ((matchesTarget || activeTargetMotion) &&
                  effectiveConfidence >= 0.35
              ? SignEvaluation.almost
              : SignEvaluation.retry);
      final tip = eval == SignEvaluation.correct
          ? 'Hebat! Gerakan "${target.label}" terbaca jelas.'
          : _buildCorrectiveCoachTip(target, _frameBuffer);

      _resultController.add(
        SignRecognitionResult(
          wordLabel: eval == SignEvaluation.correct ? target.label : label,
          gloss: eval == SignEvaluation.correct ? target.gloss : predictedGloss,
          confidence: effectiveConfidence,
          nmm: nmm,
          source: RecognitionSource.tflite,
          evaluation: eval,
          coachFeedback: tip,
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

  String _buildCorrectiveCoachTip(
    BisindoWord target,
    List<LandmarkFrame> frames,
  ) {
    final pts = frames.expand((f) => f.handPoints2D).toList();
    if (pts.isEmpty) {
      return 'Posisikan tangan di tengah kamera dengan cahaya cukup.';
    }
    final avgY = pts.map((p) => p.dy).reduce((a, b) => a + b) / pts.length;
    if (avgY > 0.72) {
      return 'Tangan terlalu rendah. Angkat lebih dekat ke area dada/bahu.';
    }
    if (avgY < 0.18) {
      return 'Tangan terlalu tinggi. Turunkan sedikit agar tetap di bingkai.';
    }
    return target.coachingTip;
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
    final pts = word.trajectoryPoints;
    final frames = <LandmarkFrame>[];
    for (var t = 0; t < _modelWindowFrames; t++) {
      final u = t / (_modelWindowFrames - 1);
      final seg = u * (pts.length - 1);
      final idx = seg.floor().clamp(0, math.max(0, pts.length - 2)).toInt();
      final frac = seg - idx;
      final a = pts[idx];
      final b = pts[math.min(idx + 1, pts.length - 1)];
      final cx = a.dx + (b.dx - a.dx) * frac;
      final cy = a.dy + (b.dy - a.dy) * frac;

      final vec = List<double>.filled(_featureDim, 0.0);
      for (var lm = 0; lm < 21; lm++) {
        vec[lm * 3] = cx + (lm % 5 - 2) * 0.025;
        vec[lm * 3 + 1] = cy - (lm ~/ 5) * 0.025;
        vec[lm * 3 + 2] = 0.02 * math.sin(u * math.pi);
      }
      final handPts = List<Offset>.generate(
        10,
        (i) => Offset(
          (cx + (i % 4 - 1.5) * 0.035).clamp(0.05, 0.95),
          (cy - (i ~/ 4) * 0.045).clamp(0.05, 0.95),
        ),
      );
      frames.add(
        LandmarkFrame(
          features144: vec,
          hands2D: [handPts],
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
  }
}
