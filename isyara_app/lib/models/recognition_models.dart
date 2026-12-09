import 'dart:convert';
import 'dart:ui';

enum NmmMarker { neutral, question, negation }

enum SignEvaluation { correct, almost, retry }

enum RecognitionSource { tflite, fastDtw }

enum HeadMotion { neutral, nod, shake, tiltLeft, tiltRight }

class HandLandmark3D {
  final double x;
  final double y;
  final double z;

  const HandLandmark3D(this.x, this.y, this.z);

  Offset get offset => Offset(x, y);
}

class FaceAnchorBox {
  final double foreheadY;
  final double chinY;
  final double centerX;
  final double centerY;

  const FaceAnchorBox({
    required this.foreheadY,
    required this.chinY,
    required this.centerX,
    required this.centerY,
  });

  bool get isValid => chinY > foreheadY && foreheadY > 0.0 && chinY <= 1.0;
}

class NmmSignal {
  final double browUp;
  final double browInnerUp;
  final double browOuterUp;
  final double browDown;
  final double mouthSmile;
  final double jawOpen;
  final double eyeSquint;
  final double headPitch;
  final double headYaw;
  final double headRoll;
  final double confidence;

  const NmmSignal({
    this.browUp = 0.0,
    this.browInnerUp = 0.0,
    this.browOuterUp = 0.0,
    this.browDown = 0.0,
    this.mouthSmile = 0.0,
    this.jawOpen = 0.0,
    this.eyeSquint = 0.0,
    this.headPitch = 0.0,
    this.headYaw = 0.0,
    this.headRoll = 0.0,
    this.confidence = 0.0,
  });

  double get eyebrowRaiseScore {
    if (browInnerUp > 0.0 || browOuterUp > 0.0) {
      return (browInnerUp + browOuterUp * 2.0) / 3.0;
    }
    return browUp;
  }

  NmmMarker classify() {
    if (confidence < 0.45) return NmmMarker.neutral;
    if (eyebrowRaiseScore >= 0.35 ||
        browUp >= 0.42 ||
        (eyebrowRaiseScore >= 0.28 && headPitch.abs() >= 8.0)) {
      return NmmMarker.question;
    }
    if (browDown >= 0.35 || headYaw.abs() >= 14.0) {
      return NmmMarker.negation;
    }
    return NmmMarker.neutral;
  }
}

class PracticeFeedback {
  final int accuracyPercent;
  final String diagnosticHint;
  final String expressionLabel;
  final HeadMotion headMotion;
  final NmmMarker nmm;
  final bool handCountOk;
  final bool handshapeOk;
  final bool zoneOk;
  final bool trajectoryOk;
  final bool nmmOk;

  const PracticeFeedback({
    required this.accuracyPercent,
    required this.diagnosticHint,
    this.expressionLabel = '',
    this.headMotion = HeadMotion.neutral,
    this.nmm = NmmMarker.neutral,
    this.handCountOk = true,
    this.handshapeOk = true,
    this.zoneOk = true,
    this.trajectoryOk = true,
    this.nmmOk = true,
  });
}

class LandmarkFrame {
  /// 144 features: 21*3 hand 1 + 21*3 hand 2 + 6*3 upper pose
  final List<double> features144;

  /// Normalized 3D landmarks (0..1 x/y, relative z) per detected hand (up to 2)
  final List<List<HandLandmark3D>> hands3D;

  /// Canonical handedness labels matching [hands3D] ('Right' or 'Left')
  final List<String> handedness;

  /// Normalized 2D upper-body pose points (nose, L/R shoulders, L/R elbows, L/R wrists)
  final List<Offset> pose2D;

  /// Facial landmark anchors (forehead, chin, nose center)
  final FaceAnchorBox? faceAnchor;

  /// Aspect ratio (width / height) of the upright camera analysis frame
  final double? frameAspectRatio;

  /// Facial Non-Manual Marker signal
  final NmmSignal nmmSignal;

  /// Timestamp in milliseconds
  final int timestampMs;

  LandmarkFrame({
    required this.features144,
    List<List<HandLandmark3D>>? hands3D,
    List<List<Offset>>? hands2D,
    this.handedness = const [],
    this.pose2D = const [],
    this.faceAnchor,
    this.frameAspectRatio,
    required this.nmmSignal,
    required this.timestampMs,
  }) : hands3D = hands3D ??
            (hands2D ?? const [])
                .map(
                  (h) => h
                      .map((o) => HandLandmark3D(o.dx, o.dy, 0.0))
                      .toList(growable: false),
                )
                .toList(growable: false);

  List<List<Offset>> get hands2D => hands3D
      .map((h) => h.map((lm) => lm.offset).toList(growable: false))
      .toList(growable: false);

  List<Offset> get handPoints2D =>
      hands3D.expand((h) => h.map((lm) => lm.offset)).toList(growable: false);

  bool get hasHand => hands3D.any((h) => h.isNotEmpty);
  int get detectedHandCount => hands3D.where((h) => h.isNotEmpty).length;
}

class SignRecognitionResult {
  final String wordLabel;
  final String gloss;
  final double confidence;
  final NmmMarker nmm;
  final RecognitionSource source;
  final SignEvaluation evaluation;
  final String coachFeedback;

  const SignRecognitionResult({
    required this.wordLabel,
    required this.gloss,
    required this.confidence,
    required this.nmm,
    required this.source,
    required this.evaluation,
    required this.coachFeedback,
  });

  int get confidencePercent => (confidence * 100).round().clamp(0, 100);
}

class CustomDialectEntry {
  final int? id;
  final String word;
  final String regionTag;

  /// Up to 3 recorded samples, each is T frames of 126-dim wrist-normalized hand features
  final List<List<List<double>>> samples;
  final DateTime createdAt;

  const CustomDialectEntry({
    this.id,
    required this.word,
    this.regionTag = 'Dialek Lokal',
    required this.samples,
    required this.createdAt,
  });

  Map<String, dynamic> toDbMap() {
    return {
      if (id != null) 'id': id,
      'word': word,
      'region_tag': regionTag,
      'samples_json': jsonEncode(samples),
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory CustomDialectEntry.fromDbMap(Map<String, dynamic> map) {
    final decoded = jsonDecode(map['samples_json'] as String) as List<dynamic>;
    final parsedSamples = decoded
        .map(
          (sample) => (sample as List<dynamic>)
              .map(
                (frame) => (frame as List<dynamic>)
                    .map((v) => (v as num).toDouble())
                    .toList(),
              )
              .toList(),
        )
        .toList();
    return CustomDialectEntry(
      id: map['id'] as int?,
      word: map['word'] as String,
      regionTag: map['region_tag'] as String? ?? 'Dialek Lokal',
      samples: parsedSamples,
      createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ??
          DateTime.now(),
    );
  }

  /// Governance export: strictly anonymized vector coordinates without video/face data
  Map<String, dynamic> toAnonymousSkeletonJson() {
    return {
      'schema': 'isyara-bisindo-skeleton-v1',
      'privacy': 'zero-raw-video-zero-face-coordinates',
      'word': word,
      'region_tag': regionTag,
      'sample_count': samples.length,
      'feature_dim': 126,
      'samples': samples,
      'exported_at': DateTime.now().toIso8601String(),
    };
  }
}
