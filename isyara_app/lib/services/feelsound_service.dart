import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:tflite_flutter/tflite_flutter.dart';
import 'package:vibration/vibration.dart';

import '../models/feelsound_models.dart';
import 'wearable_alert_relay.dart';

class _AudioIsolatePacket {
  final List<double> pcmNormalized;
  final bool runYamnet;
  final SendPort replyTo;

  const _AudioIsolatePacket(
    this.pcmNormalized,
    this.runYamnet,
    this.replyTo,
  );
}

class _AudioIsolateOutput {
  final int topClassIndex;
  final double topScore;
  final List<double> categoryScores;
  final List<int> categoryBestIndices;
  final double subBassEnergy;
  final double rmsEnergy;
  final List<double> bandEnergies;
  final bool isBeatOnset;

  const _AudioIsolateOutput({
    required this.topClassIndex,
    required this.topScore,
    required this.categoryScores,
    required this.categoryBestIndices,
    required this.subBassEnergy,
    required this.rmsEnergy,
    required this.bandEnergies,
    required this.isBeatOnset,
  });
}

/// Pure Dart 1024-point Radix-2 Cooley-Tukey FFT analyzer for Sub-Bass (20–250 Hz),
/// broadband RMS energy, and 7 visual equalizer bands. Public for unit verification.
class FeelSoundFftAnalyzer {
  static const int fftSize = 1024;
  static const int sampleRate = 16000;

  static double _prevBassEnergy = 0.0;

  static void resetState() {
    _prevBassEnergy = 0.0;
  }

  static ({
    double subBassEnergy,
    double rmsEnergy,
    List<double> bandEnergies,
    bool isBeatOnset,
  }) analyze(List<double> samples) {
    final re = List<double>.filled(fftSize, 0.0);
    final im = List<double>.filled(fftSize, 0.0);

    final copyLen = math.min(samples.length, fftSize);
    var sumSq = 0.0;
    for (var i = 0; i < copyLen; i++) {
      final s = samples[i];
      sumSq += s * s;
      // Hann window to avoid spectral leakage
      final w = 0.5 * (1.0 - math.cos((2.0 * math.pi * i) / (fftSize - 1)));
      re[i] = s * w;
    }
    final rms = copyLen > 0 ? math.sqrt(sumSq / copyLen) : 0.0;
    final rmsEnergy = (rms * 4.5).clamp(0.0, 1.0);

    _fftInPlace(re, im);

    final binHz = sampleRate / fftSize; // ~15.625 Hz per bin
    var subBassSum = 0.0;
    var subBassCount = 0;

    // 7 perceptual frequency bands (Hz)
    const bandRanges = [
      (20.0, 65.0),
      (65.0, 140.0),
      (140.0, 250.0),
      (250.0, 600.0),
      (600.0, 1400.0),
      (1400.0, 2800.0),
      (2800.0, 5000.0),
    ];
    final bandSqSums = List<double>.filled(7, 0.0);

    for (var k = 1; k < fftSize ~/ 2; k++) {
      final freq = k * binHz;
      final mag = math.sqrt(re[k] * re[k] + im[k] * im[k]) / (fftSize / 2);

      if (freq >= 20.0 && freq <= 250.0) {
        subBassSum += mag;
        subBassCount++;
      }

      for (var b = 0; b < bandRanges.length; b++) {
        if (freq >= bandRanges[b].$1 && freq < bandRanges[b].$2) {
          bandSqSums[b] += mag * mag;
          break;
        }
      }
    }

    final subBass = subBassCount > 0
        ? (subBassSum / subBassCount * 4.5).clamp(0.0, 1.0)
        : 0.0;
    final bands = List<double>.generate(7, (b) {
      final bandRms = math.sqrt(bandSqSums[b]) * 1.65;
      return bandRms.clamp(0.06, 1.0);
    });

    final onset = subBass > 0.24 && subBass > (_prevBassEnergy * 1.32 + 0.04);
    _prevBassEnergy = _prevBassEnergy * 0.72 + subBass * 0.28;

    return (
      subBassEnergy: subBass,
      rmsEnergy: rmsEnergy,
      bandEnergies: bands,
      isBeatOnset: onset,
    );
  }

  static void _fftInPlace(List<double> re, List<double> im) {
    final n = re.length;
    var j = 0;
    for (var i = 1; i < n; i++) {
      var bit = n >> 1;
      while ((j & bit) != 0) {
        j ^= bit;
        bit >>= 1;
      }
      j ^= bit;
      if (i < j) {
        final tr = re[i];
        re[i] = re[j];
        re[j] = tr;
        final ti = im[i];
        im[i] = im[j];
        im[j] = ti;
      }
    }

    for (var len = 2; len <= n; len <<= 1) {
      final ang = -2.0 * math.pi / len;
      final wLenRe = math.cos(ang);
      final wLenIm = math.sin(ang);
      for (var i = 0; i < n; i += len) {
        var wRe = 1.0;
        var wIm = 0.0;
        for (var k = 0; k < len ~/ 2; k++) {
          final uRe = re[i + k];
          final uIm = im[i + k];
          final vRe =
              re[i + k + len ~/ 2] * wRe - im[i + k + len ~/ 2] * wIm;
          final vIm =
              re[i + k + len ~/ 2] * wIm + im[i + k + len ~/ 2] * wRe;
          re[i + k] = uRe + vRe;
          im[i + k] = uIm + vIm;
          re[i + k + len ~/ 2] = uRe - vRe;
          im[i + k + len ~/ 2] = uIm - vIm;
          final nextWRe = wRe * wLenRe - wIm * wLenIm;
          wIm = wRe * wLenIm + wIm * wLenRe;
          wRe = nextWRe;
        }
      }
    }
  }
}

void _feelsoundIsolateMain(Map<String, dynamic> initArgs) {
  final SendPort mainSendPort = initArgs['sendPort'] as SendPort;
  final Uint8List yamnetBytes = initArgs['yamnetBytes'] as Uint8List;
  final List<int> categoryMap = List<int>.from(
    initArgs['categoryMap'] as List<dynamic>? ?? const <int>[],
  );

  Interpreter? interpreter;
  var yamnetInputLen = 15600;
  var yamnetNumClasses = 521;
  try {
    interpreter = Interpreter.fromBuffer(
      yamnetBytes,
      options: InterpreterOptions()..threads = 2,
    );
    final inShape = interpreter.getInputTensor(0).shape;
    if (inShape.isNotEmpty) yamnetInputLen = inShape.last;
    final outShape = interpreter.getOutputTensor(0).shape;
    if (outShape.isNotEmpty) yamnetNumClasses = outShape.last;
  } catch (e) {
    debugPrint('YAMNet Isolate init error: $e');
  }

  final ringFloat = Float32List(yamnetInputLen);
  final receivePort = ReceivePort();
  mainSendPort.send(receivePort.sendPort);

  receivePort.listen((msg) {
    if (msg is _AudioIsolatePacket) {
      final fft = FeelSoundFftAnalyzer.analyze(msg.pcmNormalized);

      // Slide into YAMNet 15600-sample (0.975s) RAM ring buffer without allocations
      final chunk = msg.pcmNormalized;
      if (chunk.length >= yamnetInputLen) {
        final offset = chunk.length - yamnetInputLen;
        for (var i = 0; i < yamnetInputLen; i++) {
          ringFloat[i] = chunk[offset + i];
        }
      } else if (chunk.isNotEmpty) {
        final keep = yamnetInputLen - chunk.length;
        for (var i = 0; i < keep; i++) {
          ringFloat[i] = ringFloat[i + chunk.length];
        }
        for (var i = 0; i < chunk.length; i++) {
          ringFloat[keep + i] = chunk[i];
        }
      }

      var bestIdx = 0;
      var bestScore = 0.0;
      final catScores = List<double>.filled(6, 0.0);
      final catBestIdx = List<int>.filled(6, -1);

      if (interpreter != null && msg.runYamnet) {
        try {
          final inBytes = ringFloat.buffer.asUint8List();
          final outTensor = interpreter.getOutputTensor(0);
          final outputObj = outTensor.shape.length == 2
              ? [List<double>.filled(yamnetNumClasses, 0.0)]
              : List<double>.filled(yamnetNumClasses, 0.0);

          interpreter.run(inBytes, outputObj);

          final scores = outTensor.shape.length == 2
              ? (outputObj as List<List<double>>)[0]
              : (outputObj as List<double>);
          for (var i = 0; i < scores.length; i++) {
            final s = scores[i];
            if (s > bestScore) {
              bestScore = s;
              bestIdx = i;
            }
            if (i < categoryMap.length) {
              final cat = categoryMap[i];
              if (cat >= 0 && cat < 6 && s > catScores[cat]) {
                catScores[cat] = s;
                catBestIdx[cat] = i;
              }
            }
          }
        } catch (e) {
          debugPrint('YAMNet run error: $e');
        }
      }

      msg.replyTo.send(
        _AudioIsolateOutput(
          topClassIndex: bestIdx,
          topScore: bestScore,
          categoryScores: catScores,
          categoryBestIndices: catBestIdx,
          subBassEnergy: fft.subBassEnergy,
          rmsEnergy: fft.rmsEnergy,
          bandEnergies: fft.bandEnergies,
          isBeatOnset: fft.isBeatOnset,
        ),
      );
    } else if (msg == 'dispose') {
      interpreter?.close();
      receivePort.close();
    }
  });
}

/// FeelSound On-Device Audio-to-Haptic & Conductive EQ Service:
/// - Runs multi-label YAMNet TFLite (521 AudioSet classes) + Acoustic DSP fallback in RAM
/// - Uses adaptive room noise floor + vibration blankout so motor vibration never self-triggers
/// - Maps dangers/calls/music/ambient intensity to dynamic LRA or ERM haptic pulses
/// - Non-medical 1,000–3,000 Hz Conductive Aid EQ via native AudioTrack/AudioRecord bridge
/// - Zero audio storage on disk.
class FeelSoundService {
  static const EventChannel _audioStreamChannel =
      EventChannel('isyara/audio_stream');
  static const MethodChannel _audioControlChannel =
      MethodChannel('isyara/audio_control');

  bool _initialized = false;
  bool _isYamnetLoaded = false;
  bool _isListening = false;
  bool _radarActive = false;
  bool _canDrawOverlays = false;
  bool _isProcessingAudio = false;
  bool _hasAmplitudeControl = false;
  bool _hapticEnabled = true;
  bool _pocketBoostEnabled = false;
  bool _conductiveEqEnabled = false;
  bool _ambientTactileMode = false;
  String _tactileFocusMode = 'Semua Suara';
  double _tactileSensitivity = 0.70;
  String _beatStyle = 'Pop';
  String? _lastAudioError;
  WearableAlertRelay _wearableRelay = const Phase2WearableRelayStub();

  final Set<SoundAlertCategory> _enabledCategories = {
    SoundAlertCategory.sirenAlarm,
    SoundAlertCategory.vehicleHorn,
    SoundAlertCategory.doorbellKnock,
    SoundAlertCategory.voiceCall,
  };

  Isolate? _isolate;
  SendPort? _isolateSendPort;
  StreamSubscription<dynamic>? _audioSub;
  List<String> _yamnetLabels = [];

  int _chunkCounter = 0;
  int _lastHapticMs = 0;
  int _ignoreMicUntilMs = 0;
  int _lastAlertMs = 0;
  int _yamnetHangoverUntilMs = 0;
  bool _lastYamnetGatedRun = false;
  double _noiseFloor = 0.08;
  bool _hasNoiseFloorInit = false;
  double _prevRmsEnergy = 0.0;
  int _sirenStreak = 0;
  int _hornStreak = 0;
  int _voiceStreak = 0;
  ({int durationMs, int amplitude, double excess})? _lastTactilePulse;

  final StreamController<FeelSoundEvent> _eventController =
      StreamController<FeelSoundEvent>.broadcast();
  final StreamController<MusicSpectrumFrame> _musicController =
      StreamController<MusicSpectrumFrame>.broadcast();

  Stream<FeelSoundEvent> get eventStream => _eventController.stream;
  Stream<MusicSpectrumFrame> get musicStream => _musicController.stream;

  bool get isListening => _isListening;
  bool get isRadarActive => _radarActive;
  bool get canDrawOverlays => _canDrawOverlays;
  bool get isYamnetLoaded => _isYamnetLoaded;
  bool get hasAmplitudeControl => _hasAmplitudeControl;
  bool get isPocketBoostEnabled => _pocketBoostEnabled;
  bool get isConductiveEqEnabled => _conductiveEqEnabled;
  bool get isAmbientTactileMode => _ambientTactileMode;
  String get tactileFocusMode => _tactileFocusMode;
  double get tactileSensitivity => _tactileSensitivity;
  String get beatStyle => _beatStyle;
  String? get lastAudioError => _lastAudioError;

  final StreamController<void> _stateController =
      StreamController<void>.broadcast();
  Stream<void> get stateStream => _stateController.stream;

  @visibleForTesting
  ({int durationMs, int amplitude, double excess})? get lastTactilePulse =>
      _lastTactilePulse;

  @visibleForTesting
  double get currentNoiseFloor => _noiseFloor;

  @visibleForTesting
  bool get lastYamnetGatedRun => _lastYamnetGatedRun;

  void attachWearableRelay(WearableAlertRelay relay) {
    _wearableRelay = relay;
  }

  void setPocketBoostEnabled(bool enabled) {
    _pocketBoostEnabled = enabled;
    if (enabled) {
      unawaited(_wearableRelay.connect());
    }
    unawaited(_syncNativeServiceConfig());
  }

  Future<bool> connectWearable() => _wearableRelay.connect();

  bool isCategoryEnabled(SoundAlertCategory category) =>
      _enabledCategories.contains(category);

  void setCategoryEnabled(SoundAlertCategory category, bool enabled) {
    if (enabled) {
      _enabledCategories.add(category);
    } else {
      _enabledCategories.remove(category);
    }
    unawaited(_syncNativeServiceConfig());
  }

  void setAmbientTactileMode(bool enabled) {
    _ambientTactileMode = enabled;
    if (!enabled) {
      _lastTactilePulse = null;
    }
    unawaited(_syncNativeServiceConfig());
  }

  void setTactileFocusMode(String mode) {
    _tactileFocusMode = mode;
    unawaited(_syncNativeServiceConfig());
  }

  void setTactileSensitivity(double value) {
    _tactileSensitivity = value.clamp(0.2, 1.0);
    unawaited(_syncNativeServiceConfig());
  }

  void setHapticEnabled(bool enabled) {
    _hapticEnabled = enabled;
    unawaited(_syncNativeServiceConfig());
  }

  void setBeatStyle(String style) {
    _beatStyle = style;
  }

  void _resetRuntimeAudioState() {
    _chunkCounter = 0;
    _isProcessingAudio = false;
    _lastHapticMs = 0;
    _ignoreMicUntilMs = 0;
    _lastAlertMs = 0;
    _noiseFloor = 0.08;
    _hasNoiseFloorInit = false;
    _prevRmsEnergy = 0.0;
    _sirenStreak = 0;
    _hornStreak = 0;
    _voiceStreak = 0;
    _lastAudioError = null;
    _lastTactilePulse = null;
    FeelSoundFftAnalyzer.resetState();
  }

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    try {
      final caps = await _audioControlChannel
          .invokeMapMethod<String, dynamic>('getHapticCapabilities');
      if (caps != null && caps.containsKey('hasAmplitudeControl')) {
        _hasAmplitudeControl = caps['hasAmplitudeControl'] == true;
      } else {
        _hasAmplitudeControl = await Vibration.hasAmplitudeControl();
      }
    } catch (_) {
      try {
        _hasAmplitudeControl = await Vibration.hasAmplitudeControl();
      } catch (_) {
        _hasAmplitudeControl = false;
      }
    }

    final categoryMap = <int>[];
    try {
      final csv =
          await rootBundle.loadString('assets/models/yamnet_class_map.csv');
      final lines = csv.split('\n');
      _yamnetLabels = [];
      for (var i = 1; i < lines.length; i++) {
        final line = lines[i].trim();
        if (line.isEmpty) continue;
        final parts = line.split(',');
        final rawLabel = parts.length >= 3 ? parts.sublist(2).join(',') : line;
        final label = rawLabel.replaceAll('"', '').trim();
        _yamnetLabels.add(label);
        categoryMap.add(mapYamnetLabelToCategory(label).index);
      }
    } catch (e) {
      debugPrint('yamnet_class_map.csv load skipped: $e');
    }

    try {
      final bytes = await rootBundle.load('assets/models/yamnet.tflite');
      final readyPort = ReceivePort();
      _isolate = await Isolate.spawn(_feelsoundIsolateMain, {
        'sendPort': readyPort.sendPort,
        'yamnetBytes': bytes.buffer
            .asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        'categoryMap': categoryMap,
      });
      _isolateSendPort = await readyPort.first as SendPort;
      readyPort.close();
      _isYamnetLoaded = true;
    } catch (e) {
      debugPrint('yamnet.tflite isolate load failed: $e');
      _isYamnetLoaded = false;
    }

    try {
      final svcState = await _audioControlChannel
          .invokeMapMethod<String, dynamic>('getServiceState');
      if (svcState != null) {
        _radarActive = svcState['radarEnabled'] == true;
        _ambientTactileMode = svcState['ambientTactileEnabled'] == true;
        _canDrawOverlays = svcState['canDrawOverlays'] == true;
        if (svcState['running'] == true && (_radarActive || _ambientTactileMode)) {
          _attachAudioStreamOnly();
        }
      }
    } catch (_) {}
  }

  Map<String, dynamic> _buildServiceConfigPayload() {
    return {
      'radarEnabled': _radarActive,
      'ambientTactileEnabled': _ambientTactileMode,
      'hapticEnabled': _hapticEnabled,
      'pocketBoostEnabled': _pocketBoostEnabled,
      'tactileFocusMode': _tactileFocusMode,
      'tactileSensitivity': _tactileSensitivity,
      'enabledCategories': _enabledCategories.map((c) => c.index).toList(),
    };
  }

  Future<void> _syncNativeServiceConfig() async {
    try {
      await _audioControlChannel.invokeMethod(
        'updateServiceConfig',
        _buildServiceConfigPayload(),
      );
    } catch (_) {}
  }

  Future<bool> checkOverlayPermission() async {
    try {
      final granted =
          await _audioControlChannel.invokeMethod<bool>('canDrawOverlays');
      _canDrawOverlays = granted == true;
      return _canDrawOverlays;
    } catch (_) {
      return _canDrawOverlays;
    }
  }

  Future<void> requestOverlayPermission() async {
    try {
      await _audioControlChannel.invokeMethod('requestOverlayPermission');
    } catch (_) {}
  }

  Future<void> syncFromNativeService() async {
    try {
      final svcState = await _audioControlChannel
          .invokeMapMethod<String, dynamic>('getServiceState');
      if (svcState == null) return;
      _radarActive = svcState['radarEnabled'] == true;
      _ambientTactileMode = svcState['ambientTactileEnabled'] == true;
      _canDrawOverlays = svcState['canDrawOverlays'] == true;
      final bgRunning = svcState['running'] == true;
      if (bgRunning && (_radarActive || _ambientTactileMode)) {
        _attachAudioStreamOnly();
      } else if (!bgRunning && !_radarActive && !_ambientTactileMode) {
        _isListening = false;
      }
      if (!_stateController.isClosed) _stateController.add(null);
    } catch (_) {}
  }

  void _attachAudioStreamOnly() {
    if (_audioSub != null) {
      _isListening = true;
      return;
    }
    _isListening = true;
    try {
      _audioSub = _audioStreamChannel.receiveBroadcastStream().listen(
        (dynamic chunk) {
          if (_isProcessingAudio) return;
          if (chunk is Uint8List) {
            unawaited(_handlePcmBytes(chunk));
          } else if (chunk is List<dynamic>) {
            final doubles = chunk.map((e) => (e as num).toDouble()).toList();
            unawaited(_handleNormalizedPcm(doubles));
          }
        },
        onError: (Object err) {
          _lastAudioError = err.toString();
          debugPrint('FeelSound audio stream error: $err');
        },
      );
    } catch (e) {
      _lastAudioError = e.toString();
    }
  }

  Future<void> setRadarActive(bool enabled) async {
    _radarActive = enabled;
    await _applyActiveModes();
  }

  Future<void> setAmbientTactileActive(bool enabled) async {
    _ambientTactileMode = enabled;
    if (!enabled) {
      _lastTactilePulse = null;
    }
    await _applyActiveModes();
  }

  Future<void> _applyActiveModes() async {
    await init();
    if (_radarActive || _ambientTactileMode) {
      if (!_isListening) {
        _resetRuntimeAudioState();
      }
      try {
        await _audioControlChannel.invokeMethod(
          'startBackgroundService',
          _buildServiceConfigPayload(),
        );
      } catch (_) {}
      _attachAudioStreamOnly();
      await checkOverlayPermission();
    } else {
      await stopListening();
    }
    if (!_stateController.isClosed) _stateController.add(null);
  }

  Future<void> startListening() async {
    _radarActive = true;
    await _applyActiveModes();
  }

  Future<void> stopListening() async {
    _isListening = false;
    _radarActive = false;
    _ambientTactileMode = false;
    _isProcessingAudio = false;
    _lastTactilePulse = null;
    await _audioSub?.cancel();
    _audioSub = null;
    try {
      await _audioControlChannel.invokeMethod('stopBackgroundService');
    } catch (_) {
      try {
        await _audioControlChannel.invokeMethod('cancelVibration');
      } catch (_) {
        try {
          await Vibration.cancel();
        } catch (_) {}
      }
    }
    if (!_stateController.isClosed) _stateController.add(null);
  }

  Future<void> setConductiveEq(bool enabled) async {
    _conductiveEqEnabled = enabled;
    try {
      await _audioControlChannel.invokeMethod('setConductiveEq', {
        'enabled': enabled,
      });
    } catch (e) {
      debugPrint('Conductive EQ channel skipped: $e');
    }
  }

  /// Triggers semantic tactile signatures via Android USAGE_ACCESSIBILITY native bridge.
  Future<void> triggerSemanticHaptic(SoundAlertCategory category) async {
    if (!_hapticEnabled) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (nowMs - _lastHapticMs < 80) return;

    Future<void> playPattern(List<int> pattern, List<int> intensities) async {
      final totalMs = pattern.fold<int>(0, (sum, v) => sum + v);
      _lastHapticMs = nowMs;
      _ignoreMicUntilMs = nowMs + totalMs + 80;
      try {
        await _audioControlChannel.invokeMethod('vibratePattern', {
          'timings': pattern,
          'amplitudes': intensities,
        });
        return;
      } catch (_) {}
      await Vibration.vibrate(
        pattern: pattern,
        intensities: _hasAmplitudeControl ? intensities : [],
      );
    }

    try {
      switch (category) {
        case SoundAlertCategory.vehicleHorn:
          if (_pocketBoostEnabled) {
            await playPattern([0, 380, 90, 380], [0, 255, 0, 255]);
          } else {
            await playPattern([0, 120, 80, 120], [0, 255, 0, 255]);
          }
        case SoundAlertCategory.sirenAlarm:
          if (_pocketBoostEnabled) {
            await playPattern(
              [0, 480, 110, 480, 110, 480],
              [0, 255, 0, 255, 0, 255],
            );
          } else {
            await playPattern(
              [0, 240, 90, 240, 90, 240],
              [0, 255, 0, 255, 0, 255],
            );
          }
        case SoundAlertCategory.doorbellKnock:
          if (_pocketBoostEnabled) {
            await playPattern([0, 350, 90, 180], [0, 255, 0, 230]);
          } else {
            await playPattern([0, 65, 65, 65, 65, 65], [0, 185, 0, 185, 0, 185]);
          }
        case SoundAlertCategory.voiceCall:
          final dur = _pocketBoostEnabled ? 360 : 140;
          final amp = _pocketBoostEnabled ? 255 : 200;
          _lastHapticMs = nowMs;
          _ignoreMicUntilMs = nowMs + dur + 90;
          try {
            await _audioControlChannel.invokeMethod('vibrateEffect', {
              'durationMs': dur,
              'amplitude': amp,
            });
          } catch (_) {
            await Vibration.vibrate(duration: dur, amplitude: amp);
          }
        case SoundAlertCategory.music:
          await _triggerMusicPulse(0.75, nowMs: nowMs);
        case SoundAlertCategory.ambientSafe:
          break;
      }
    } catch (e) {
      debugPrint('Vibration skipped: $e');
    }
  }

  /// Triggers a live test pulse in Demo / Tactile Mode.
  Future<void> triggerMusicTestPulse({double intensity = 0.85}) async {
    final bands = List<double>.generate(7, (i) {
      final base = _beatStyle == 'Pop'
          ? 0.85
          : (_beatStyle == 'Lo-Fi' ? 0.60 : 0.45);
      return (base * (1.0 - (i * 0.08))).clamp(0.15, 1.0);
    });
    _musicController.add(
      MusicSpectrumFrame(
        subBassEnergy: intensity,
        bandEnergies: bands,
        isBeatOnset: true,
        bpmEstimate:
            _beatStyle == 'Pop' ? 120 : (_beatStyle == 'Lo-Fi' ? 84 : 72),
        amplitude0to255: (intensity * 255).round().clamp(40, 255),
      ),
    );
    await _triggerAmbientHaptic(
      intensity,
      isBeatOnset: true,
      ignoreNoiseGate: true,
    );
  }

  /// Emits a semantic alert for live demo / testing when user triggers "Uji Getaran"
  /// or when YAMNet/DSP classifies a sound in real time.
  Future<void> emitTestAlert(SoundAlertCategory category) async {
    final event = _buildEventForCategory(category, 'Uji Radar Lokal', 0.94);
    _eventController.add(event);
    await triggerSemanticHaptic(category);
  }

  static SoundAlertCategory mapYamnetLabelToCategory(String label) {
    final l = label.replaceAll('"', '').trim().toLowerCase();
    if (l.isEmpty) return SoundAlertCategory.ambientSafe;

    // Exclude false-positive substrings (e.g. "belly laugh" -> bell, "engine knocking" -> knock)
    if (l.contains('belly') ||
        l.contains('wedding') ||
        l.contains('sanding') ||
        l.contains('field recording') ||
        l.contains('engine knocking')) {
      return SoundAlertCategory.ambientSafe;
    }

    if (l.contains('siren') ||
        l.contains('alarm') ||
        l.contains('smoke detector') ||
        l.contains('fire engine') ||
        l.contains('ambulance') ||
        l.contains('police') ||
        l.contains('emergency') ||
        l.contains('buzzer')) {
      return SoundAlertCategory.sirenAlarm;
    }

    if (l.contains('french horn')) {
      return SoundAlertCategory.music;
    }
    if (l.contains('horn') ||
        l.contains('honk') ||
        l.contains('toot') ||
        l.contains('skidding') ||
        l.contains('motorcycle')) {
      return SoundAlertCategory.vehicleHorn;
    }

    if (l.contains('doorbell') ||
        l.contains('ding-dong') ||
        l.contains('knock') ||
        l.contains('ding') ||
        l.contains('clapping') ||
        l.contains('bell') ||
        l.contains('ringtone')) {
      return SoundAlertCategory.doorbellKnock;
    }

    if (l.contains('shout') ||
        l.contains('scream') ||
        l.contains('yell') ||
        l.contains('bellow') ||
        l.contains('speech') ||
        l.contains('conversation')) {
      return SoundAlertCategory.voiceCall;
    }

    if (l.contains('music') ||
        l.contains('singing') ||
        l.contains('drum') ||
        l.contains('bass') ||
        l.contains('guitar') ||
        l.contains('synthesizer')) {
      return SoundAlertCategory.music;
    }
    return SoundAlertCategory.ambientSafe;
  }

  Future<void> _handlePcmBytes(Uint8List bytes) async {
    final sampleCount = bytes.length ~/ 2;
    if (sampleCount == 0) return;
    final normalized = List<double>.filled(sampleCount, 0.0);
    final bd = ByteData.sublistView(bytes);
    for (var i = 0; i < sampleCount; i++) {
      normalized[i] = bd.getInt16(i * 2, Endian.little) / 32768.0;
    }
    await _handleNormalizedPcm(normalized);
  }

  @visibleForTesting
  Future<void> processTestPcmChunk(
    List<double> pcmNormalized, {
    int? nowMsOverride,
  }) async {
    await _handleNormalizedPcm(pcmNormalized, nowMsOverride: nowMsOverride);
  }

  double _computeActiveTactileEnergy(
    double subBassEnergy,
    double rmsEnergy,
    List<double> bandEnergies,
  ) {
    switch (_tactileFocusMode) {
      case 'Bass & Ketukan':
        return subBassEnergy.clamp(0.0, 1.0);
      case 'Suara & Vokal':
        if (bandEnergies.length >= 6) {
          final midAvg =
              (bandEnergies[3] + bandEnergies[4] + bandEnergies[5]) / 3.0;
          return math.max(midAvg, rmsEnergy * 0.85).clamp(0.0, 1.0);
        }
        return rmsEnergy.clamp(0.0, 1.0);
      default:
        var peakBand = 0.0;
        for (final b in bandEnergies) {
          if (b > peakBand) peakBand = b;
        }
        return (rmsEnergy * 0.65 + peakBand * 0.35).clamp(0.0, 1.0);
    }
  }

  Future<void> _handleNormalizedPcm(
    List<double> pcm, {
    int? nowMsOverride,
  }) async {
    if (_isProcessingAudio) return;
    _isProcessingAudio = true;

    try {
      final nowMs = nowMsOverride ?? DateTime.now().millisecondsSinceEpoch;
      final inBlankout = nowMs < _ignoreMicUntilMs;

      _AudioIsolateOutput out;
      final fftPre = FeelSoundFftAnalyzer.analyze(pcm);
      final gateFloor = (_noiseFloor * 1.25 + 0.03).clamp(0.05, 0.30);
      final hasAudioEnergy =
          fftPre.rmsEnergy > gateFloor || fftPre.subBassEnergy > 0.12;
      if (hasAudioEnergy && !inBlankout) {
        _yamnetHangoverUntilMs = nowMs + 1000;
      }
      final withinHangover = nowMs <= _yamnetHangoverUntilMs;
      final shouldRunYamnet =
          (_chunkCounter % 4) == 0 && !inBlankout && (hasAudioEnergy || withinHangover);
      _lastYamnetGatedRun = shouldRunYamnet;

      final sendPort = _isolateSendPort;
      if (sendPort == null || !shouldRunYamnet) {
        out = _AudioIsolateOutput(
          topClassIndex: 0,
          topScore: 0.0,
          categoryScores: const [0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
          categoryBestIndices: const [-1, -1, -1, -1, -1, -1],
          subBassEnergy: fftPre.subBassEnergy,
          rmsEnergy: fftPre.rmsEnergy,
          bandEnergies: fftPre.bandEnergies,
          isBeatOnset: fftPre.isBeatOnset,
        );
      } else {
        final reply = ReceivePort();
        sendPort.send(_AudioIsolatePacket(pcm, true, reply.sendPort));
        out = await reply.first as _AudioIsolateOutput;
        reply.close();
      }
      _chunkCounter++;

      final activeEnergy = _computeActiveTactileEnergy(
        out.subBassEnergy,
        out.rmsEnergy,
        out.bandEnergies,
      );

      // Update adaptive room noise floor ONLY outside motor vibration blankout
      if (!inBlankout) {
        if (!_hasNoiseFloorInit) {
          _noiseFloor = activeEnergy.clamp(0.02, 0.25);
          _hasNoiseFloorInit = true;
        } else if (activeEnergy < _noiseFloor * 1.35) {
          _noiseFloor =
              (_noiseFloor * 0.88 + activeEnergy * 0.12).clamp(0.02, 0.28);
        } else {
          _noiseFloor = (_noiseFloor * 0.992 +
                  math.min(activeEnergy, _noiseFloor * 1.40) * 0.008)
              .clamp(0.02, 0.28);
        }
      }

      final gate = (_noiseFloor * 1.42 +
              (1.0 - _tactileSensitivity) * 0.22 +
              0.045)
          .clamp(0.06, 0.50);
      final excess = activeEnergy <= gate
          ? 0.0
          : ((activeEnergy - gate) / math.max(0.15, 1.0 - gate)).clamp(0.0, 1.0);

      // Display clean sound above room noise floor (silences constant motor/noise bars)
      final visualEnergy = inBlankout ? 0.0 : excess;
      final scaledBands = List<double>.generate(
        out.bandEnergies.length,
        (i) => inBlankout
            ? 0.08
            : (0.08 + out.bandEnergies[i] * (0.25 + excess * 0.75))
                .clamp(0.08, 1.0),
      );
      _publishMusicFrame(
        visualEnergy,
        scaledBands,
        out.isBeatOnset && !inBlankout,
      );

      if (_ambientTactileMode && !inBlankout && excess >= 0.03) {
        await _triggerAmbientHaptic(
          excess,
          isBeatOnset: out.isBeatOnset,
          nowMs: nowMs,
        );
      }

      await _evaluateRadarDetection(out, inBlankout: inBlankout, nowMs: nowMs);
      _prevRmsEnergy = out.rmsEnergy;
    } finally {
      _isProcessingAudio = false;
    }
  }

  Future<void> _evaluateRadarDetection(
    _AudioIsolateOutput out, {
    required bool inBlankout,
    required int nowMs,
  }) async {
    if (!_radarActive) return;
    // Never let phone's own motor rumble fire Radar alerts
    if (inBlankout) return;
    if (nowMs - _lastAlertMs < 900) return;

    SoundAlertCategory? bestCat;
    var bestScore = 0.0;
    var bestRawLabel = 'Suara Sekitar';

    // 1. Multi-label YAMNet evaluation across ALL enabled alert categories
    const alertCats = [
      SoundAlertCategory.sirenAlarm,
      SoundAlertCategory.vehicleHorn,
      SoundAlertCategory.doorbellKnock,
      SoundAlertCategory.voiceCall,
    ];
    for (final cat in alertCats) {
      if (!_enabledCategories.contains(cat)) continue;
      final score = cat.index < out.categoryScores.length
          ? out.categoryScores[cat.index]
          : 0.0;
      final threshold = cat == SoundAlertCategory.voiceCall ? 0.24 : 0.18;
      final minRms = cat == SoundAlertCategory.voiceCall ? 0.06 : 0.04;
      if (score >= threshold && out.rmsEnergy >= minRms && score > bestScore) {
        bestScore = score;
        bestCat = cat;
        final labelIdx = cat.index < out.categoryBestIndices.length
            ? out.categoryBestIndices[cat.index]
            : -1;
        if (labelIdx >= 0 && labelIdx < _yamnetLabels.length) {
          bestRawLabel = _yamnetLabels[labelIdx];
        }
      }
    }

    // 2. Acoustic DSP Fallback for impulses / sustained alarms / horns / calls
    if (bestCat == null && out.bandEnergies.length >= 7) {
      final b = out.bandEnergies;
      final totalB = b.fold<double>(0.0, (s, v) => s + v);
      final denom = math.max(0.25, totalB);

      final transientKnock = out.rmsEnergy >= 0.22 &&
          out.rmsEnergy >= (_noiseFloor * 3.5 + 0.14) &&
          _prevRmsEnergy < out.rmsEnergy * 0.58 &&
          (b[3] + b[4] + b[5] + b[6]) >= 0.35;

      final highRatio = (b[5] + b[6]) / denom;
      if (out.rmsEnergy >= math.max(0.22, _noiseFloor * 2.5 + 0.12) &&
          highRatio >= 0.44) {
        _sirenStreak++;
      } else {
        _sirenStreak = 0;
      }

      if (out.rmsEnergy >= 0.34 &&
          b[3] >= 0.45 &&
          b[3] > b[5] * 1.40) {
        _hornStreak++;
      } else {
        _hornStreak = 0;
      }

      final vocalRatio = (b[3] + b[4] + b[5]) / denom;
      if (out.rmsEnergy >= math.max(0.18, _noiseFloor * 2.6 + 0.10) &&
          vocalRatio >= 0.48) {
        _voiceStreak++;
      } else {
        _voiceStreak = 0;
      }

      if (_enabledCategories.contains(SoundAlertCategory.sirenAlarm) &&
          _sirenStreak >= 3) {
        bestCat = SoundAlertCategory.sirenAlarm;
        bestScore = 0.74;
        bestRawLabel = 'Deteksi Akustik Sirine / Alarm';
      } else if (_enabledCategories.contains(SoundAlertCategory.vehicleHorn) &&
          _hornStreak >= 4) {
        bestCat = SoundAlertCategory.vehicleHorn;
        bestScore = 0.72;
        bestRawLabel = 'Deteksi Akustik Klakson';
      } else if (_enabledCategories.contains(SoundAlertCategory.doorbellKnock) &&
          transientKnock) {
        bestCat = SoundAlertCategory.doorbellKnock;
        bestScore = 0.78;
        bestRawLabel = 'Deteksi Akustik Ketukan / Bel';
      } else if (_enabledCategories.contains(SoundAlertCategory.voiceCall) &&
          _voiceStreak >= 3) {
        bestCat = SoundAlertCategory.voiceCall;
        bestScore = 0.70;
        bestRawLabel = 'Deteksi Akustik Panggilan Suara';
      }
    }

    if (bestCat != null) {
      _lastAlertMs = nowMs;
      _sirenStreak = 0;
      _hornStreak = 0;
      _voiceStreak = 0;
      final ev = _buildEventForCategory(bestCat, bestRawLabel, bestScore);
      _eventController.add(ev);
      unawaited(
        _wearableRelay.sendAlert(ev, pocketBoostEnabled: _pocketBoostEnabled),
      );
      try {
        await _audioControlChannel.invokeMethod('flashScreenOverlay', {
          'title': ev.title,
          'isDanger': ev.shouldFlashScreen,
          'forceEvenIfForeground': false,
        });
      } catch (_) {}
      await triggerSemanticHaptic(bestCat);
    } else if (!_ambientTactileMode &&
        out.categoryScores.length > SoundAlertCategory.music.index &&
        out.categoryScores[SoundAlertCategory.music.index] >= 0.32 &&
        out.isBeatOnset) {
      await _triggerMusicPulse(out.subBassEnergy, nowMs: nowMs);
    }
  }

  Future<bool> _triggerAmbientHaptic(
    double excess, {
    bool isBeatOnset = false,
    bool ignoreNoiseGate = false,
    int? nowMs,
  }) async {
    if (!_hapticEnabled) return false;
    final ts = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    if (!ignoreNoiseGate) {
      if (ts < _ignoreMicUntilMs) return false;
      if (excess < 0.03) return false;
    }

    final e = excess.clamp(0.0, 1.0);
    final cooldownMs = (isBeatOnset || e >= 0.55)
        ? 115
        : (215 - e * 90).round().clamp(115, 215);
    if (!ignoreNoiseGate && (ts - _lastHapticMs) < cooldownMs) return false;

    final int amp = (42 + math.pow(e, 0.85) * 213).round().clamp(42, 255);
    final int dur = _hasAmplitudeControl
        ? (18 + e * 62).round().clamp(18, 80)
        : (16 + math.pow(e, 0.90) * 92).round().clamp(16, 108);

    _lastHapticMs = ts;
    _ignoreMicUntilMs = ts + dur + 70;
    _lastTactilePulse = (durationMs: dur, amplitude: amp, excess: e);

    try {
      await _audioControlChannel.invokeMethod('vibrateEffect', {
        'durationMs': dur,
        'amplitude': amp,
      });
      return true;
    } catch (_) {}

    try {
      if (_hasAmplitudeControl) {
        await Vibration.vibrate(duration: dur, amplitude: amp);
      } else {
        await Vibration.vibrate(duration: dur);
      }
    } catch (_) {}
    return true;
  }

  void _publishMusicFrame(
    double energy,
    List<double> bands,
    bool onset,
  ) {
    final amp = (energy * 255).round().clamp(0, 255);
    _musicController.add(
      MusicSpectrumFrame(
        subBassEnergy: energy,
        bandEnergies: bands,
        isBeatOnset: onset,
        bpmEstimate: onset ? 116 : 0,
        amplitude0to255: amp,
      ),
    );
  }

  Future<void> _triggerMusicPulse(double intensity, {int? nowMs}) async {
    if (!_hapticEnabled) return;
    final ts = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    if (ts - _lastHapticMs < 110) return;
    if (intensity < 0.20) return;

    final dur = _hasAmplitudeControl
        ? 45
        : (20 + intensity * 60).round().clamp(20, 80);
    final amp = (intensity * 255).round().clamp(45, 255);
    _lastHapticMs = ts;
    _ignoreMicUntilMs = ts + dur + 70;

    try {
      await _audioControlChannel.invokeMethod('vibrateEffect', {
        'durationMs': dur,
        'amplitude': amp,
      });
      return;
    } catch (_) {}

    try {
      if (_hasAmplitudeControl) {
        await Vibration.vibrate(duration: dur, amplitude: amp);
      } else {
        await Vibration.vibrate(duration: dur);
      }
    } catch (_) {}
  }

  FeelSoundEvent _buildEventForCategory(
    SoundAlertCategory category,
    String rawLabel,
    double confidence,
  ) {
    switch (category) {
      case SoundAlertCategory.sirenAlarm:
        return FeelSoundEvent(
          category: category,
          title: 'Sirine & Alarm Terdeteksi',
          rawLabel: rawLabel,
          confidence: confidence,
          timestamp: DateTime.now(),
          shouldFlashScreen: true,
          hapticSignatureName: 'Getaran SOS Panjang',
        );
      case SoundAlertCategory.vehicleHorn:
        return FeelSoundEvent(
          category: category,
          title: 'Klakson Terdeteksi',
          rawLabel: rawLabel,
          confidence: confidence,
          timestamp: DateTime.now(),
          shouldFlashScreen: true,
          hapticSignatureName: '2 Denyut Pendek Kuat',
        );
      case SoundAlertCategory.doorbellKnock:
        return FeelSoundEvent(
          category: category,
          title: 'Bel Pintu / Ketukan',
          rawLabel: rawLabel,
          confidence: confidence,
          timestamp: DateTime.now(),
          shouldFlashScreen: false,
          hapticSignatureName: '3 Ketukan Lembut',
        );
      case SoundAlertCategory.voiceCall:
        return FeelSoundEvent(
          category: category,
          title: 'Panggilan Suara Sekitar',
          rawLabel: rawLabel,
          confidence: confidence,
          timestamp: DateTime.now(),
          shouldFlashScreen: false,
          hapticSignatureName: 'Getaran Singkat',
        );
      case SoundAlertCategory.music:
        return FeelSoundEvent(
          category: category,
          title: 'Musik Taktil Aktif',
          rawLabel: rawLabel,
          confidence: confidence,
          timestamp: DateTime.now(),
          shouldFlashScreen: false,
          hapticSignatureName: 'Ritme Sub-Bass',
        );
      case SoundAlertCategory.ambientSafe:
        return FeelSoundEvent(
          category: category,
          title: 'Lingkungan Tenang',
          rawLabel: rawLabel,
          confidence: confidence,
          timestamp: DateTime.now(),
          shouldFlashScreen: false,
          hapticSignatureName: 'Siaga',
        );
    }
  }

  Future<void> dispose() async {
    await stopListening();
    _isolateSendPort?.send('dispose');
    _isolate?.kill(priority: Isolate.immediate);
    _isolate = null;
    _isolateSendPort = null;
    await _stateController.close();
    await _eventController.close();
    await _musicController.close();
  }
}
