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
  final String signSystemId;
  final String? conceptId;
  final String regionTag;
  final String communityTag;
  final String source; // 'self_recorded' | 'community_import'

  /// Up to 3 recorded samples, each is T frames of 144-dim (or legacy 126-dim) features
  final List<List<List<double>>> samples;
  final DateTime createdAt;

  const CustomDialectEntry({
    this.id,
    required this.word,
    this.signSystemId = 'bisindo',
    this.conceptId,
    this.regionTag = 'Dialek Lokal',
    this.communityTag = '',
    this.source = 'self_recorded',
    required this.samples,
    required this.createdAt,
  });

  int get featureDim =>
      (samples.isNotEmpty && samples.first.isNotEmpty)
          ? samples.first.first.length
          : 144;

  Map<String, dynamic> toDbMap() {
    return {
      if (id != null) 'id': id,
      'word': word,
      'sign_system_id': signSystemId,
      'concept_id': conceptId,
      'region_tag': regionTag,
      'community_tag': communityTag,
      'source': source,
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
      signSystemId:
          (map['sign_system_id'] as String? ?? 'bisindo').trim().toLowerCase(),
      conceptId: map['concept_id'] as String?,
      regionTag: map['region_tag'] as String? ?? 'Dialek Lokal',
      communityTag: (map['community_tag'] as String? ?? '').trim(),
      source: (map['source'] as String? ?? 'self_recorded').trim(),
      samples: parsedSamples,
      createdAt: DateTime.tryParse(map['created_at'] as String? ?? '') ??
          DateTime.now(),
    );
  }

  /// Governance export: strictly anonymized vector coordinates without video/face data
  Map<String, dynamic> toAnonymousSkeletonJson() {
    return {
      'schema': 'isyara-skeleton-pack-v2',
      'privacy': 'zero-raw-video-zero-face-coordinates',
      'word': word,
      'sign_system_id': signSystemId,
      if (conceptId != null && conceptId!.isNotEmpty) 'concept_id': conceptId,
      'region_tag': regionTag,
      if (communityTag.isNotEmpty) 'community_tag': communityTag,
      'source': source,
      'sample_count': samples.length,
      'feature_dim': featureDim,
      'samples': samples,
      'exported_at': DateTime.now().toIso8601String(),
    };
  }
}

class SkeletonPackBundle {
  static const String schemaV2 = 'isyara-skeleton-pack-v2';
  static const Set<String> _forbiddenKeys = {
    'video',
    'video_url',
    'video_bytes',
    'image',
    'image_bytes',
    'face_landmarks',
    'face_coordinates',
    'raw_frame',
    'audio_pcm',
  };

  final String schema;
  final String signSystemId;
  final String license;
  final String communityTag;
  final List<CustomDialectEntry> entries;

  const SkeletonPackBundle({
    this.schema = schemaV2,
    required this.signSystemId,
    this.license = 'CC BY 4.0',
    this.communityTag = '',
    required this.entries,
  });

  String toJsonString() {
    return const JsonEncoder.withIndent('  ').convert({
      'schema': schema,
      'privacy': 'zero-raw-video-zero-face-coordinates',
      'sign_system_id': signSystemId,
      'license': license,
      if (communityTag.isNotEmpty) 'community_tag': communityTag,
      'exported_at': DateTime.now().toIso8601String(),
      'entries': entries.map((e) => e.toAnonymousSkeletonJson()).toList(),
    });
  }

  static void _rejectForbiddenMediaKeys(dynamic node) {
    if (node is Map) {
      for (final key in node.keys) {
        final norm = key.toString().toLowerCase();
        if (_forbiddenKeys.contains(norm)) {
          throw FormatException(
            'Rejected payload violating Zero-Raw-Data Storage: "$key"',
          );
        }
        _rejectForbiddenMediaKeys(node[key]);
      }
    } else if (node is List) {
      for (final item in node) {
        _rejectForbiddenMediaKeys(item);
      }
    }
  }

  factory SkeletonPackBundle.fromJsonString(String raw) {
    final decoded = jsonDecode(raw);
    _rejectForbiddenMediaKeys(decoded);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid skeleton pack JSON object');
    }

    final defaultSignSystem =
        (decoded['sign_system_id'] as String? ?? 'bisindo')
            .trim()
            .toLowerCase();
    final defaultCommunity =
        (decoded['community_tag'] as String? ?? '').trim();
    final license = (decoded['license'] as String? ?? 'CC BY 4.0').trim();
    final rawEntries = decoded['entries'] as List<dynamic>?;

    final parsed = <CustomDialectEntry>[];
    if (rawEntries != null) {
      for (final item in rawEntries) {
        if (item is Map<String, dynamic>) {
          parsed.add(_entryFromMap(item, defaultSignSystem, defaultCommunity));
        }
      }
    } else if (decoded.containsKey('samples')) {
      // Backward-compatible single-entry v1 or v2 object
      parsed.add(_entryFromMap(decoded, defaultSignSystem, defaultCommunity));
    }

    return SkeletonPackBundle(
      schema: (decoded['schema'] as String? ?? schemaV2).trim(),
      signSystemId: defaultSignSystem,
      license: license,
      communityTag: defaultCommunity,
      entries: parsed,
    );
  }

  static CustomDialectEntry _entryFromMap(
    Map<String, dynamic> map,
    String defaultSignSystem,
    String defaultCommunity,
  ) {
    final rawSamples = (map['samples'] as List<dynamic>?) ?? const [];
    final samples = rawSamples
        .map(
          (s) => (s as List<dynamic>)
              .map(
                (f) => (f as List<dynamic>)
                    .map((v) => (v as num).toDouble())
                    .toList(growable: false),
              )
              .toList(growable: false),
        )
        .toList(growable: false);

    return CustomDialectEntry(
      word: (map['word'] as String? ?? '').trim(),
      signSystemId: (map['sign_system_id'] as String? ?? defaultSignSystem)
          .trim()
          .toLowerCase(),
      conceptId: (map['concept_id'] ?? map['conceptId']) as String?,
      regionTag: (map['region_tag'] as String? ?? 'Komunitas').trim(),
      communityTag:
          (map['community_tag'] as String? ?? defaultCommunity).trim(),
      source: 'community_import',
      samples: samples,
      createdAt: DateTime.now(),
    );
  }
}
