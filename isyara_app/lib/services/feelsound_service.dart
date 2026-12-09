import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:tflite_flutter/tflite_flutter.dart';
import 'package:vibration/vibration.dart';

import '../models/feelsound_models.dart';

class _AudioIsolatePacket {
  final List<double> pcmNormalized;
  final SendPort replyTo;

  const _AudioIsolatePacket(this.pcmNormalized, this.replyTo);
}

class _AudioIsolateOutput {
  final int topClassIndex;
  final double topScore;
  final double subBassEnergy;
  final double rmsEnergy;
  final List<double> bandEnergies;
  final bool isBeatOnset;

  const _AudioIsolateOutput({
    required this.topClassIndex,
    required this.topScore,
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
    final bandSums = List<double>.filled(7, 0.0);
    final bandCounts = List<int>.filled(7, 0);

    for (var k = 1; k < fftSize ~/ 2; k++) {
      final freq = k * binHz;
      final mag = math.sqrt(re[k] * re[k] + im[k] * im[k]) / (fftSize / 2);

      if (freq >= 20.0 && freq <= 250.0) {
        subBassSum += mag;
        subBassCount++;
      }

      for (var b = 0; b < bandRanges.length; b++) {
        if (freq >= bandRanges[b].$1 && freq < bandRanges[b].$2) {
          bandSums[b] += mag;
          bandCounts[b]++;
          break;
        }
      }
    }

    final subBass = subBassCount > 0
        ? (subBassSum / subBassCount * 4.5).clamp(0.0, 1.0)
        : 0.0;
    final bands = List<double>.generate(7, (b) {
      if (bandCounts[b] == 0) return 0.08;
      return (bandSums[b] / bandCounts[b] * 4.0).clamp(0.06, 1.0);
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

  final ring = List<double>.filled(yamnetInputLen, 0.0);
  final receivePort = ReceivePort();
  mainSendPort.send(receivePort.sendPort);

  receivePort.listen((msg) {
    if (msg is _AudioIsolatePacket) {
      final fft = FeelSoundFftAnalyzer.analyze(msg.pcmNormalized);

      // Slide into YAMNet 15600-sample (0.975s) RAM ring buffer
      final chunk = msg.pcmNormalized;
      if (chunk.length >= yamnetInputLen) {
        ring.setRange(
          0,
          yamnetInputLen,
          chunk.sublist(chunk.length - yamnetInputLen),
        );
      } else {
        ring.setRange(0, yamnetInputLen - chunk.length, ring.sublist(chunk.length));
        ring.setRange(yamnetInputLen - chunk.length, yamnetInputLen, chunk);
      }

      var bestIdx = 0;
      var bestScore = 0.0;
      if (interpreter != null) {
        try {
          final inTensor = interpreter.getInputTensor(0);
          final floatWave = Float32List.fromList(ring);
          final inputObj =
              inTensor.shape.length == 2 ? [floatWave] : floatWave;
          final outTensor = interpreter.getOutputTensor(0);
          final outputObj = outTensor.shape.length == 2
              ? [List<double>.filled(yamnetNumClasses, 0.0)]
              : List<double>.filled(yamnetNumClasses, 0.0);

          interpreter.run(inputObj, outputObj);

          final scores = outTensor.shape.length == 2
              ? (outputObj as List<List<double>>)[0]
              : (outputObj as List<double>);
          for (var i = 0; i < scores.length; i++) {
            if (scores[i] > bestScore) {
              bestScore = scores[i];
              bestIdx = i;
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
/// - Runs YAMNet TFLite (521 AudioSet classes) + 1024-pt Sub-Bass FFT (20–250 Hz) in a Dart Isolate
/// - Maps dangers/calls/music to distinct LRA (amplitude 0-255) or ERM duration haptic patterns
/// - Throttles haptic updates at >= 60 ms to prevent Android vibrator thread saturation
/// - Non-medical 1.000–3.000 Hz Conductive Aid EQ via native AudioTrack/AudioRecord bridge
/// - Zero audio storage on disk.
class FeelSoundService {
  static const EventChannel _audioStreamChannel =
      EventChannel('isyara/audio_stream');
  static const MethodChannel _audioControlChannel =
      MethodChannel('isyara/audio_control');

  bool _initialized = false;
  bool _isYamnetLoaded = false;
  bool _isListening = false;
  bool _hasAmplitudeControl = false;
  bool _hapticEnabled = true;
  bool _conductiveEqEnabled = false;
  bool _ambientTactileMode = false;
  String _tactileFocusMode = 'Semua Suara';
  double _tactileSensitivity = 0.70;
  String _beatStyle = 'Pop';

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

  DateTime _lastHapticAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastAlertAt = DateTime.fromMillisecondsSinceEpoch(0);

  final StreamController<FeelSoundEvent> _eventController =
      StreamController<FeelSoundEvent>.broadcast();
  final StreamController<MusicSpectrumFrame> _musicController =
      StreamController<MusicSpectrumFrame>.broadcast();

  Stream<FeelSoundEvent> get eventStream => _eventController.stream;
  Stream<MusicSpectrumFrame> get musicStream => _musicController.stream;

  bool get isListening => _isListening;
  bool get isYamnetLoaded => _isYamnetLoaded;
  bool get hasAmplitudeControl => _hasAmplitudeControl;
  bool get isConductiveEqEnabled => _conductiveEqEnabled;
  bool get isAmbientTactileMode => _ambientTactileMode;
  String get tactileFocusMode => _tactileFocusMode;
  double get tactileSensitivity => _tactileSensitivity;
  String get beatStyle => _beatStyle;

  bool isCategoryEnabled(SoundAlertCategory category) =>
      _enabledCategories.contains(category);

  void setCategoryEnabled(SoundAlertCategory category, bool enabled) {
    if (enabled) {
      _enabledCategories.add(category);
    } else {
      _enabledCategories.remove(category);
    }
  }

  void setAmbientTactileMode(bool enabled) {
    _ambientTactileMode = enabled;
  }

  void setTactileFocusMode(String mode) {
    _tactileFocusMode = mode;
  }

  void setTactileSensitivity(double value) {
    _tactileSensitivity = value.clamp(0.2, 1.0);
  }

  void setHapticEnabled(bool enabled) {
    _hapticEnabled = enabled;
  }

  void setBeatStyle(String style) {
    _beatStyle = style;
  }

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    try {
      _hasAmplitudeControl = await Vibration.hasAmplitudeControl();
    } catch (_) {
      _hasAmplitudeControl = false;
    }

    try {
      final csv =
          await rootBundle.loadString('assets/models/yamnet_class_map.csv');
      final lines = csv.split('\n');
      _yamnetLabels = [];
      for (var i = 1; i < lines.length; i++) {
        final line = lines[i].trim();
        if (line.isEmpty) continue;
        final parts = line.split(',');
        _yamnetLabels.add(parts.length >= 3 ? parts.sublist(2).join(',') : line);
      }
    } catch (e) {
      debugPrint('yamnet_class_map.csv load skipped: $e');
    }

    try {
      final bytes = await rootBundle.load('assets/models/yamnet.tflite');
      final readyPort = ReceivePort();
      _isolate = await Isolate.spawn(_feelsoundIsolateMain, {
        'sendPort': readyPort.sendPort,
        'yamnetBytes': bytes.buffer.asUint8List(),
      });
      _isolateSendPort = await readyPort.first as SendPort;
      readyPort.close();
      _isYamnetLoaded = true;
    } catch (e) {
      debugPrint('yamnet.tflite isolate load failed: $e');
      _isYamnetLoaded = false;
    }
  }

  Future<void> startListening() async {
    await init();
    if (_isListening) return;
    _isListening = true;

    try {
      _audioSub = _audioStreamChannel.receiveBroadcastStream().listen(
        (dynamic chunk) {
          if (chunk is Uint8List) {
            _handlePcmBytes(chunk);
          } else if (chunk is List<dynamic>) {
            final doubles = chunk.map((e) => (e as num).toDouble()).toList();
            _handleNormalizedPcm(doubles);
          }
        },
        onError: (Object err) {
          debugPrint('FeelSound audio stream error: $err');
        },
      );
    } catch (e) {
      debugPrint('Audio stream unavailable: $e');
    }
  }

  Future<void> stopListening() async {
    _isListening = false;
    await _audioSub?.cancel();
    _audioSub = null;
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

  /// Triggers semantic tactile signatures via Android USAGE_ACCESSIBILITY native bridge (with ERM/plugin fallback).
  Future<void> triggerSemanticHaptic(SoundAlertCategory category) async {
    if (!_hapticEnabled) return;
    final now = DateTime.now();
    if (now.difference(_lastHapticAt).inMilliseconds < 60) return;
    _lastHapticAt = now;

    Future<void> playPattern(List<int> pattern, List<int> intensities) async {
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
          // Klakson: 2 denyut pendek kuat
          await playPattern([0, 120, 80, 120], [0, 255, 0, 255]);
        case SoundAlertCategory.sirenAlarm:
          // Sirine / Alarm Darurat: denyut panjang berulang
          await playPattern([0, 280, 100, 280, 100, 280], [0, 255, 0, 255, 0, 255]);
        case SoundAlertCategory.doorbellKnock:
          // Bel Pintu / Ketukan: 3 ketukan lembut cepat
          await playPattern([0, 60, 60, 60, 60, 60], [0, 170, 0, 170, 0, 170]);
        case SoundAlertCategory.voiceCall:
          try {
            await _audioControlChannel.invokeMethod('vibrateEffect', {
              'durationMs': 140,
              'amplitude': 200,
            });
          } catch (_) {
            await Vibration.vibrate(duration: 140, amplitude: 200);
          }
        case SoundAlertCategory.music:
          await _triggerMusicPulse(0.75);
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
        bpmEstimate: _beatStyle == 'Pop' ? 120 : (_beatStyle == 'Lo-Fi' ? 84 : 72),
        amplitude0to255: (intensity * 255).round().clamp(40, 255),
      ),
    );
    await _triggerAmbientHaptic(intensity, ignoreNoiseGate: true);
  }

  /// Emits a semantic alert for live demo / testing when user triggers "Uji Getaran"
  /// or when YAMNet classifies a sound in real time.
  Future<void> emitTestAlert(SoundAlertCategory category) async {
    final event = _buildEventForCategory(category, 'Uji Radar Lokal', 0.94);
    _eventController.add(event);
    await triggerSemanticHaptic(category);
  }

  static SoundAlertCategory mapYamnetLabelToCategory(String label) {
    final l = label.toLowerCase();
    if (l.contains('siren') ||
        l.contains('alarm') ||
        l.contains('smoke detector') ||
        l.contains('fire engine') ||
        l.contains('ambulance')) {
      return SoundAlertCategory.sirenAlarm;
    }
    if (l.contains('horn') ||
        l.contains('honk') ||
        l.contains('toot') ||
        l.contains('car') ||
        l.contains('motorcycle')) {
      return SoundAlertCategory.vehicleHorn;
    }
    if (l.contains('doorbell') ||
        l.contains('knock') ||
        l.contains('ding') ||
        l.contains('bell')) {
      return SoundAlertCategory.doorbellKnock;
    }
    if (l.contains('shout') || l.contains('scream') || l.contains('speech')) {
      return SoundAlertCategory.voiceCall;
    }
    if (l.contains('music') ||
        l.contains('singing') ||
        l.contains('drum') ||
        l.contains('bass') ||
        l.contains('guitar')) {
      return SoundAlertCategory.music;
    }
    return SoundAlertCategory.ambientSafe;
  }

  void _handlePcmBytes(Uint8List bytes) {
    final sampleCount = bytes.length ~/ 2;
    final normalized = List<double>.filled(sampleCount, 0.0);
    final bd = ByteData.sublistView(bytes);
    for (var i = 0; i < sampleCount; i++) {
      normalized[i] = bd.getInt16(i * 2, Endian.little) / 32768.0;
    }
    _handleNormalizedPcm(normalized);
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
          return math.max(midAvg, bandEnergies[4] * 0.90).clamp(0.0, 1.0);
        }
        return rmsEnergy.clamp(0.0, 1.0);
      default:
        var peakBand = 0.0;
        for (final b in bandEnergies) {
          if (b > peakBand) peakBand = b;
        }
        return math.max(rmsEnergy, peakBand).clamp(0.0, 1.0);
    }
  }

  Future<void> _handleNormalizedPcm(List<double> pcm) async {
    final sendPort = _isolateSendPort;
    if (sendPort == null) {
      final fft = FeelSoundFftAnalyzer.analyze(pcm);
      final activeEnergy = _computeActiveTactileEnergy(
        fft.subBassEnergy,
        fft.rmsEnergy,
        fft.bandEnergies,
      );
      _publishMusicFrame(activeEnergy, fft.bandEnergies, fft.isBeatOnset);
      if (_ambientTactileMode) {
        final noiseGate = (1.0 - _tactileSensitivity) * 0.20 + 0.035;
        if (activeEnergy >= noiseGate) {
          await _triggerAmbientHaptic(activeEnergy);
        }
      }
      return;
    }

    final reply = ReceivePort();
    sendPort.send(_AudioIsolatePacket(pcm, reply.sendPort));
    final out = await reply.first as _AudioIsolateOutput;
    reply.close();

    final activeEnergy = _computeActiveTactileEnergy(
      out.subBassEnergy,
      out.rmsEnergy,
      out.bandEnergies,
    );
    _publishMusicFrame(activeEnergy, out.bandEnergies, out.isBeatOnset);

    if (_ambientTactileMode) {
      final noiseGate = (1.0 - _tactileSensitivity) * 0.20 + 0.035;
      if (activeEnergy >= noiseGate) {
        await _triggerAmbientHaptic(activeEnergy);
      }
    }

    final rawLabel =
        (out.topClassIndex >= 0 && out.topClassIndex < _yamnetLabels.length)
            ? _yamnetLabels[out.topClassIndex]
            : 'Ambient';
    final category = mapYamnetLabelToCategory(rawLabel);

    if (_enabledCategories.contains(category) &&
        category != SoundAlertCategory.ambientSafe &&
        category != SoundAlertCategory.music &&
        out.topScore >= 0.32) {
      final now = DateTime.now();
      if (now.difference(_lastAlertAt).inMilliseconds >= 900) {
        _lastAlertAt = now;
        _eventController.add(_buildEventForCategory(category, rawLabel, out.topScore));
        await triggerSemanticHaptic(category);
      }
    } else if (!_ambientTactileMode &&
        category == SoundAlertCategory.music &&
        out.isBeatOnset) {
      await _triggerMusicPulse(out.subBassEnergy);
    }
  }

  Future<void> _triggerAmbientHaptic(
    double energy, {
    bool ignoreNoiseGate = false,
  }) async {
    if (!_hapticEnabled) return;
    final now = DateTime.now();
    if (now.difference(_lastHapticAt).inMilliseconds < 75) return;
    if (!ignoreNoiseGate) {
      final noiseGate = (1.0 - _tactileSensitivity) * 0.20 + 0.035;
      if (energy < noiseGate) return;
    }
    _lastHapticAt = now;

    final scaled = (energy * (0.65 + _tactileSensitivity * 0.55)).clamp(0.0, 1.0);
    final amp = (45 + scaled * 210).round().clamp(45, 255);
    final dur = (35 + scaled * 45).round().clamp(35, 80);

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

  void _publishMusicFrame(
    double subBass,
    List<double> bands,
    bool onset,
  ) {
    final amp = (subBass * 255).round().clamp(0, 255);
    _musicController.add(
      MusicSpectrumFrame(
        subBassEnergy: subBass,
        bandEnergies: bands,
        isBeatOnset: onset,
        bpmEstimate: onset ? 116 : 0,
        amplitude0to255: amp,
      ),
    );
  }

  Future<void> _triggerMusicPulse(double intensity) async {
    if (!_hapticEnabled) return;
    final now = DateTime.now();
    // Critical 60 ms throttle window (~16 Hz max haptic tick)
    if (now.difference(_lastHapticAt).inMilliseconds < 60) return;
    if (intensity < 0.16) return; // Noise gate
    _lastHapticAt = now;

    try {
      if (_hasAmplitudeControl) {
        final amp = (intensity * 255).round().clamp(40, 255);
        await Vibration.vibrate(duration: 48, amplitude: amp);
      } else {
        // ERM fallback: crisp duration pulse
        final dur = (25 + intensity * 45).round().clamp(25, 70);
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
    await _eventController.close();
    await _musicController.close();
  }
}
