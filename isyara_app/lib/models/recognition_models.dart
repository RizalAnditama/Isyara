import 'dart:convert';
import 'dart:ui';

enum NmmMarker { neutral, question, negation }

enum SignEvaluation { correct, almost, retry }

enum RecognitionSource { tflite, fastDtw }

class NmmSignal {
  final double browUp;
  final double browDown;
  final double headPitch;
  final double headYaw;
  final double confidence;

  const NmmSignal({
    this.browUp = 0.0,
    this.browDown = 0.0,
    this.headPitch = 0.0,
    this.headYaw = 0.0,
    this.confidence = 0.0,
  });

  NmmMarker classify() {
    if (confidence < 0.45) return NmmMarker.neutral;
    if (browUp >= 0.48 || (browUp >= 0.35 && headPitch.abs() >= 10)) {
      return NmmMarker.question;
    }
    if (browDown >= 0.45 || headYaw.abs() >= 16) {
      return NmmMarker.negation;
    }
    return NmmMarker.neutral;
  }
}

class LandmarkFrame {
  /// 144 features: 21*3 hand 1 + 21*3 hand 2 + 6*3 upper pose
  final List<double> features144;

  /// Normalized 2D overlay points (0..1) per detected hand (up to 2 hands)
  final List<List<Offset>> hands2D;

  /// Aspect ratio (width / height) of the upright camera analysis frame
  final double? frameAspectRatio;

  /// Facial Non-Manual Marker signal
  final NmmSignal nmmSignal;

  /// Timestamp in milliseconds
  final int timestampMs;

  const LandmarkFrame({
    required this.features144,
    required this.hands2D,
    this.frameAspectRatio,
    required this.nmmSignal,
    required this.timestampMs,
  });

  List<Offset> get handPoints2D => hands2D.expand((h) => h).toList();
  bool get hasHand => hands2D.any((h) => h.isNotEmpty);
  int get detectedHandCount => hands2D.where((h) => h.isNotEmpty).length;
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
