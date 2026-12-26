import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../data/bisindo_curriculum.dart';
import '../models/sign_system_pack.dart';
import 'sign_pack_manager.dart';

class SignPackRegistryEntry {
  final String signSystemId;
  final String displayName;
  final String iso639_3;
  final String defaultAppLocale;
  final String packVersion;
  final int minAppSchemaVersion;
  final int sizeBytes;
  final String license;
  final String validationStatus;
  final List<String> reviewers;
  final String downloadUrl;
  final String sha256;

  const SignPackRegistryEntry({
    required this.signSystemId,
    required this.displayName,
    required this.iso639_3,
    required this.defaultAppLocale,
    required this.packVersion,
    required this.minAppSchemaVersion,
    required this.sizeBytes,
    required this.license,
    required this.validationStatus,
    required this.reviewers,
    required this.downloadUrl,
    required this.sha256,
  });

  String get formattedSize {
    if (sizeBytes >= 1024 * 1024) {
      return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    final kb = (sizeBytes / 1024).ceil();
    return '$kb KB';
  }

  SignPackRegistryEntry copyWith({
    String? packVersion,
    int? sizeBytes,
    String? downloadUrl,
    String? sha256,
    String? validationStatus,
    List<String>? reviewers,
  }) {
    return SignPackRegistryEntry(
      signSystemId: signSystemId,
      displayName: displayName,
      iso639_3: iso639_3,
      defaultAppLocale: defaultAppLocale,
      packVersion: packVersion ?? this.packVersion,
      minAppSchemaVersion: minAppSchemaVersion,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      license: license,
      validationStatus: validationStatus ?? this.validationStatus,
      reviewers: reviewers ?? this.reviewers,
      downloadUrl: downloadUrl ?? this.downloadUrl,
      sha256: sha256 ?? this.sha256,
    );
  }

  factory SignPackRegistryEntry.fromMap(Map<String, dynamic> map) {
    return SignPackRegistryEntry(
      signSystemId:
          (map['signSystemId'] as String? ?? '').trim().toLowerCase(),
      displayName: (map['displayName'] as String? ?? '').trim(),
      iso639_3: (map['iso639_3'] as String? ?? '').trim(),
      defaultAppLocale: (map['defaultAppLocale'] as String? ?? 'en-US').trim(),
      packVersion: (map['packVersion'] as String? ?? '1.0.0').trim(),
      minAppSchemaVersion: (map['minAppSchemaVersion'] as num?)?.toInt() ?? 1,
      sizeBytes: (map['sizeBytes'] as num?)?.toInt() ?? 0,
      license: (map['license'] as String? ?? '').trim(),
      validationStatus:
          (map['validationStatus'] as String? ?? 'draft_seed').trim(),
      reviewers: ((map['reviewers'] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toList(growable: false),
      downloadUrl: (map['downloadUrl'] as String? ?? '').trim(),
      sha256: (map['sha256'] as String? ?? '').trim().toLowerCase(),
    );
  }
}

/// Commercial-safe ASEAN & Regional Sign Pack catalog client & seed pack builder.
class SignPackRegistryService {
  static const List<
      ({
        String id,
        String iso,
        String displayName,
        String locale,
        String seedVersion,
      })> aseanPackSpecs = [
    (
      id: 'fil',
      iso: 'psp',
      displayName: 'Filipino Sign Language (FSL)',
      locale: 'fil-PH',
      seedVersion: '1.0.0',
    ),
    (
      id: 'th',
      iso: 'tsq',
      displayName: 'Thai Sign Language (ThSL)',
      locale: 'th-TH',
      seedVersion: '1.0.0',
    ),
    (
      id: 'vi',
      iso: 'hab',
      displayName: 'Vietnamese Sign Language (VSL)',
      locale: 'vi-VN',
      seedVersion: '1.0.0',
    ),
    (
      id: 'km',
      iso: 'csx',
      displayName: 'Cambodian Sign Language (CSL)',
      locale: 'km-KH',
      seedVersion: '1.0.0',
    ),
    (
      id: 'my',
      iso: 'ysm',
      displayName: 'Myanmar Sign Language (MSL)',
      locale: 'my-MM',
      seedVersion: '1.0.0',
    ),
  ];

  /// Parses remote JSON pack registry and enforces schema + commercial-safe license filter.
  static List<SignPackRegistryEntry> parseCatalog(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) return const [];
    final rawPacks = decoded['packs'] as List<dynamic>?;
    if (rawPacks == null) return const [];

    final entries = <SignPackRegistryEntry>[];
    for (final raw in rawPacks) {
      if (raw is! Map<String, dynamic>) continue;
      final entry = SignPackRegistryEntry.fromMap(raw);
      if (entry.signSystemId.isEmpty) continue;
      if (entry.minAppSchemaVersion >
          SignSystemPackManifest.currentAppPackSchemaVersion) {
        continue;
      }
      if (!SignSystemPackManifest.isLicenseCommercialSafe(entry.license)) {
        continue;
      }
      entries.add(entry);
    }
    return entries;
  }

  /// Builds local commercial-safe (`CC BY 4.0`) starter ASEAN FastDTW catalog entries
  /// so community reviewers can test download/install/rollback cleanly offline or online.
  List<SignPackRegistryEntry> buildAseanSeedCatalog() {
    final out = <SignPackRegistryEntry>[];
    for (final spec in aseanPackSpecs) {
      final zipBytes = buildSeedPackZipBytes(spec.id);
      out.add(
        SignPackRegistryEntry(
          signSystemId: spec.id,
          displayName: spec.displayName,
          iso639_3: spec.iso,
          defaultAppLocale: spec.locale,
          packVersion: spec.seedVersion,
          minAppSchemaVersion: 1,
          sizeBytes: zipBytes.length,
          license: 'CC BY 4.0',
          validationStatus: 'draft_seed',
          reviewers: const ['Isyara Open Review'],
          downloadUrl: 'isyara-seed://${spec.id}-${spec.seedVersion}.zip',
          sha256: sha256.convert(zipBytes).toString().toLowerCase(),
        ),
      );
    }
    return out;
  }

  Uint8List buildSeedPackZipBytes(
    String signSystemId, {
    String? packVersion,
  }) {
    final spec = aseanPackSpecs.firstWhere(
      (s) => s.id == signSystemId.trim().toLowerCase(),
      orElse: () => (
        id: signSystemId.trim().toLowerCase(),
        iso: 'sgn',
        displayName: '${signSystemId.toUpperCase()} Community Pack',
        locale: 'en-US',
        seedVersion: packVersion ?? '1.0.0',
      ),
    );
    final version = packVersion ?? spec.seedVersion;
    final words = SignSystemCatalog.wordsFor(spec.id);

    final labelsBytes = Uint8List.fromList(
      utf8.encode('${words.map((w) => w.conceptId).join('\n')}\n'),
    );
    final curriculumBytes = Uint8List.fromList(
      utf8.encode(
        jsonEncode({
          'signSystemId': spec.id,
          'items': words
              .map(
                (w) => {
                  'conceptId': w.conceptId,
                  'signSystemId': spec.id,
                  'gloss': w.gloss,
                  'labels': w.localizedLabels,
                  'unitId': w.unitId,
                  'category': w.category.name,
                  'handsRequired': w.handsRequired,
                  'expectedNmm': w.expectedNmm.name,
                  'allowHoldGesture': w.allowHoldGesture,
                  'isForwardPush': w.isForwardPush,
                  'iconKey': w.iconKey,
                  'xpReward': w.xpReward,
                  'localVideoAsset': 'assets/videos/${spec.id}/${w.conceptId}.mp4',
                },
              )
              .toList(growable: false),
        }),
      ),
    );

    final manifestBytes = Uint8List.fromList(
      utf8.encode(
        jsonEncode({
          'schemaVersion': '1.0',
          'signSystemId': spec.id,
          'iso639_3': spec.iso,
          'displayName': spec.displayName,
          'defaultAppLocale': spec.locale,
          'packVersion': version,
          'minAppSchemaVersion': 1,
          'license': 'CC BY 4.0',
          'recognitionMode': 'fastdtw_only',
          'attribution': {
            'organization': 'Isyara Open Review',
            'reviewers': ['Isyara Open Review'],
            'validationStatus': 'draft_seed',
            'datasetSources': [
              {'name': 'Isyara ASEAN Seed', 'license': 'CC BY 4.0'},
            ],
          },
          'fileChecksums': {
            'labels.txt': sha256.convert(labelsBytes).toString().toLowerCase(),
            'curriculum.json':
                sha256.convert(curriculumBytes).toString().toLowerCase(),
          },
        }),
      ),
    );

    final archive = Archive()
      ..addFile(ArchiveFile('manifest.json', manifestBytes.length, manifestBytes))
      ..addFile(ArchiveFile('labels.txt', labelsBytes.length, labelsBytes))
      ..addFile(
        ArchiveFile('curriculum.json', curriculumBytes.length, curriculumBytes),
      );
    return Uint8List.fromList(ZipEncoder().encode(archive)!);
  }

  Future<InstalledSignPack> installEntry(
    SignPackRegistryEntry entry, {
    required SignPackManager manager,
    Directory? packsRootOverride,
    Future<Uint8List> Function(String url)? fetchZipBytes,
  }) async {
    if (!SignSystemPackManifest.isLicenseCommercialSafe(entry.license)) {
      throw SignPackException(
        'Pack "${entry.signSystemId}" blocked: non-commercial license (${entry.license})',
      );
    }
    if (entry.minAppSchemaVersion >
        SignSystemPackManifest.currentAppPackSchemaVersion) {
      throw SignPackException(
        'Pack "${entry.signSystemId}" requires schema v${entry.minAppSchemaVersion}',
      );
    }

    final Uint8List zipBytes;
    if (fetchZipBytes != null) {
      zipBytes = await fetchZipBytes(entry.downloadUrl);
    } else if (entry.downloadUrl.startsWith('isyara-seed://')) {
      zipBytes = buildSeedPackZipBytes(
        entry.signSystemId,
        packVersion: entry.packVersion,
      );
    } else {
      zipBytes = await _downloadHttpsBytes(entry.downloadUrl);
    }

    final actualSha = sha256.convert(zipBytes).toString().toLowerCase();
    if (entry.sha256.isNotEmpty && actualSha != entry.sha256.toLowerCase()) {
      throw SignPackException(
        'Download SHA-256 mismatch for "${entry.signSystemId}"',
      );
    }

    if (packsRootOverride != null) {
      return manager.installPackZipBytesToRoot(zipBytes, packsRootOverride);
    }
    return manager.installPackZipBytes(zipBytes);
  }

  Future<Uint8List> _downloadHttpsBytes(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https') {
      throw SignPackException('Only HTTPS pack URLs are allowed: $url');
    }
    final client = HttpClient();
    try {
      final req = await client.getUrl(uri);
      final resp = await req.close();
      if (resp.statusCode != HttpStatus.ok) {
        throw SignPackException(
          'HTTP ${resp.statusCode} downloading pack from $url',
        );
      }
      return Uint8List.fromList(await consolidateHttpClientResponseBytes(resp));
    } finally {
      client.close(force: true);
    }
  }
}
