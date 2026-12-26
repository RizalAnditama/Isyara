import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;

class PackDatasetSource {
  final String name;
  final String license;

  const PackDatasetSource({
    required this.name,
    required this.license,
  });

  factory PackDatasetSource.fromMap(Map<String, dynamic> map) {
    return PackDatasetSource(
      name: (map['name'] as String? ?? '').trim(),
      license: (map['license'] as String? ?? '').trim(),
    );
  }
}

class SignPackAttribution {
  final String organization;
  final List<String> reviewers;
  final String validationStatus; // 'community_verified' | 'draft_seed'
  final List<PackDatasetSource> datasetSources;

  const SignPackAttribution({
    required this.organization,
    this.reviewers = const [],
    this.validationStatus = 'draft_seed',
    this.datasetSources = const [],
  });

  factory SignPackAttribution.fromMap(Map<String, dynamic> map) {
    return SignPackAttribution(
      organization: (map['organization'] as String? ?? 'Isyara Community').trim(),
      reviewers: ((map['reviewers'] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toList(growable: false),
      validationStatus:
          (map['validationStatus'] as String? ?? 'draft_seed').trim(),
      datasetSources: ((map['datasetSources'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(PackDatasetSource.fromMap)
          .toList(growable: false),
    );
  }
}

class SignSystemPackManifest {
  static const int currentAppPackSchemaVersion = 1;
  static const Set<String> allowedExtensions = {
    '.json',
    '.tflite',
    '.txt',
    '.mp4',
    '.webm',
  };

  final String schemaVersion;
  final String signSystemId;
  final String iso639_3;
  final String displayName;
  final String defaultAppLocale;
  final String packVersion;
  final int minAppSchemaVersion;
  final String license;
  final String recognitionMode; // 'tflite_and_dtw' | 'fastdtw_only'
  final SignPackAttribution attribution;
  final Map<String, String> fileChecksums;

  const SignSystemPackManifest({
    required this.schemaVersion,
    required this.signSystemId,
    required this.iso639_3,
    required this.displayName,
    required this.defaultAppLocale,
    required this.packVersion,
    required this.minAppSchemaVersion,
    required this.license,
    required this.recognitionMode,
    required this.attribution,
    required this.fileChecksums,
  });

  bool get isFastDtwOnly => recognitionMode == 'fastdtw_only';

  static bool isLicenseCommercialSafe(String rawLicense) {
    final norm = rawLicense.trim().toUpperCase();
    if (norm.isEmpty) return false;
    if (norm.contains('NC') || norm.contains('C-UDA') || norm.contains('NON-COMMERCIAL')) {
      return false;
    }
    return true;
  }

  bool get hasCommercialSafeAttribution {
    if (!isLicenseCommercialSafe(license)) return false;
    for (final src in attribution.datasetSources) {
      if (!isLicenseCommercialSafe(src.license)) return false;
    }
    return true;
  }

  factory SignSystemPackManifest.fromJsonString(String raw) {
    return SignSystemPackManifest.fromMap(
      jsonDecode(raw) as Map<String, dynamic>,
    );
  }

  factory SignSystemPackManifest.fromMap(Map<String, dynamic> map) {
    final checksumsRaw =
        (map['fileChecksums'] as Map<String, dynamic>?) ?? const {};
    return SignSystemPackManifest(
      schemaVersion: (map['schemaVersion'] as String? ?? '1.0').trim(),
      signSystemId:
          (map['signSystemId'] as String? ?? 'bisindo').trim().toLowerCase(),
      iso639_3: (map['iso639_3'] as String? ?? '').trim(),
      displayName: (map['displayName'] as String? ?? '').trim(),
      defaultAppLocale: (map['defaultAppLocale'] as String? ?? 'en-US').trim(),
      packVersion: (map['packVersion'] as String? ?? '1.0.0').trim(),
      minAppSchemaVersion:
          (map['minAppSchemaVersion'] as num?)?.toInt() ?? 1,
      license: (map['license'] as String? ?? '').trim(),
      recognitionMode:
          (map['recognitionMode'] as String? ?? 'fastdtw_only').trim(),
      attribution: SignPackAttribution.fromMap(
        (map['attribution'] as Map<String, dynamic>?) ?? const {},
      ),
      fileChecksums: checksumsRaw.map(
        (k, v) => MapEntry(k.toString(), v.toString().toLowerCase()),
      ),
    );
  }
}

class InstalledSignPack {
  final SignSystemPackManifest manifest;
  final bool isBuiltIn;
  final String? localDirectoryPath;
  final bool hasVideoClips;

  const InstalledSignPack({
    required this.manifest,
    required this.isBuiltIn,
    this.localDirectoryPath,
    this.hasVideoClips = false,
  });

  Future<File?> resolveVideoClipFile(String conceptId) async {
    if (isBuiltIn || localDirectoryPath == null) return null;
    final localMp4 = File(p.join(localDirectoryPath!, 'videos', '$conceptId.mp4'));
    return (await localMp4.exists()) ? localMp4 : null;
  }
}
