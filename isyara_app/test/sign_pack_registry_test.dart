import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isyara_app/data/bisindo_curriculum.dart';
import 'package:isyara_app/services/sign_pack_manager.dart';
import 'package:isyara_app/services/sign_pack_registry_service.dart';

Uint8List _buildTestAseanZip({
  required String signSystemId,
  required String packVersion,
  String haloGloss = 'HELLO_FIL',
  String haloLabel = 'Kumusta',
}) {
  final labelsBytes = utf8.encode('halo\n');
  final curriculumBytes = utf8.encode(
    jsonEncode({
      'signSystemId': signSystemId,
      'items': [
        {
          'conceptId': 'halo',
          'signSystemId': signSystemId,
          'gloss': haloGloss,
          'labels': {'en': haloLabel, 'fil': haloLabel},
          'unitId': 'unit_1',
          'category': 'sapaan',
          'handsRequired': 1,
          'expectedNmm': 'neutral',
          'allowHoldGesture': false,
          'isForwardPush': false,
          'iconKey': 'waving_hand',
          'xpReward': 15,
          'localVideoAsset': 'assets/videos/$signSystemId/halo.mp4',
        },
      ],
    }),
  );

  final manifestBytes = utf8.encode(
    jsonEncode({
      'schemaVersion': '1.0',
      'signSystemId': signSystemId,
      'iso639_3': 'psp',
      'displayName': 'Filipino Sign Language (FSL)',
      'defaultAppLocale': 'fil-PH',
      'packVersion': packVersion,
      'minAppSchemaVersion': 1,
      'license': 'CC BY 4.0',
      'recognitionMode': 'fastdtw_only',
      'attribution': {
        'organization': 'Isyara Community',
        'reviewers': ['Maria Santos', 'Rizal A.'],
        'validationStatus': 'community_verified',
        'datasetSources': [
          {'name': 'FSL Community Seed', 'license': 'CC BY 4.0'},
        ],
      },
      'fileChecksums': {
        'labels.txt': sha256.convert(labelsBytes).toString().toLowerCase(),
        'curriculum.json':
            sha256.convert(curriculumBytes).toString().toLowerCase(),
      },
    }),
  );

  final archive = Archive()
    ..addFile(ArchiveFile('manifest.json', manifestBytes.length, manifestBytes))
    ..addFile(ArchiveFile('labels.txt', labelsBytes.length, labelsBytes))
    ..addFile(
      ArchiveFile('curriculum.json', curriculumBytes.length, curriculumBytes),
    );
  return Uint8List.fromList(ZipEncoder().encode(archive)!);
}

void main() {
  group('SignPackRegistryService & Lifecycle Seam (#13)', () {
    test('parseCatalog filters commercial-safe schema v1+ entries with metadata',
        () async {
      final rawCatalog = jsonEncode({
        'packs': [
          {
            'signSystemId': 'fil',
            'displayName': 'Filipino Sign Language (FSL)',
            'iso639_3': 'psp',
            'defaultAppLocale': 'fil-PH',
            'packVersion': '1.0.0',
            'minAppSchemaVersion': 1,
            'sizeBytes': 245760,
            'license': 'CC BY 4.0',
            'validationStatus': 'community_verified',
            'reviewers': ['Maria Santos'],
            'downloadUrl': 'https://example.org/packs/fil-1.0.0.zip',
            'sha256': 'a' * 64,
          },
          {
            'signSystemId': 'nc_bad',
            'displayName': 'Restricted NonCommercial Pack',
            'defaultAppLocale': 'th-TH',
            'packVersion': '1.0.0',
            'minAppSchemaVersion': 1,
            'sizeBytes': 12345,
            'license': 'CC BY-NC 4.0',
            'validationStatus': 'draft_seed',
            'reviewers': [],
            'downloadUrl': 'https://example.org/packs/bad.zip',
            'sha256': 'b' * 64,
          },
          {
            'signSystemId': 'future_schema',
            'displayName': 'Unsupported Future Pack',
            'defaultAppLocale': 'vi-VN',
            'packVersion': '2.0.0',
            'minAppSchemaVersion': 99,
            'sizeBytes': 12345,
            'license': 'CC BY 4.0',
            'validationStatus': 'draft_seed',
            'reviewers': [],
            'downloadUrl': 'https://example.org/packs/future.zip',
            'sha256': 'c' * 64,
          },
        ],
      });

      final entries = SignPackRegistryService.parseCatalog(rawCatalog);
      expect(entries.length, 1);
      expect(entries.single.signSystemId, 'fil');
      expect(entries.single.sizeBytes, 245760);
      expect(entries.single.validationStatus, 'community_verified');
      expect(entries.single.reviewers, ['Maria Santos']);

      final registry = SignPackRegistryService();
      final rawSha = sha256.convert(utf8.encode(rawCatalog)).toString();
      final remoteEntries = await registry.fetchRemoteCatalog(
        'https://example.org/catalog.json',
        expectedSha256: rawSha,
        fetchString: (_) async => rawCatalog,
      );
      expect(remoteEntries.length, 1);
      await expectLater(
        registry.fetchRemoteCatalog(
          'https://example.org/catalog.json',
          expectedSha256: 'f' * 64,
          fetchString: (_) async => rawCatalog,
        ),
        throwsA(isA<SignPackException>()),
      );
    });

    test('installs from registry with sha256 check, upgrades, rolls back, and uninstalls',
        () async {
      final tempRoot =
          Directory.systemTemp.createTempSync('isyara_registry_test_');
      try {
        final manager = SignPackManager();
        final registry = SignPackRegistryService();
        final zipV1 = _buildTestAseanZip(
          signSystemId: 'fil',
          packVersion: '1.0.0',
          haloGloss: 'KUMUSTA_V1',
        );
        final zipV2 = _buildTestAseanZip(
          signSystemId: 'fil',
          packVersion: '1.1.0',
          haloGloss: 'KUMUSTA_V2',
        );

        final entryV1 = SignPackRegistryEntry(
          signSystemId: 'fil',
          displayName: 'Filipino Sign Language (FSL)',
          iso639_3: 'psp',
          defaultAppLocale: 'fil-PH',
          packVersion: '1.0.0',
          minAppSchemaVersion: 1,
          sizeBytes: zipV1.length,
          license: 'CC BY 4.0',
          validationStatus: 'community_verified',
          reviewers: const ['Maria Santos'],
          downloadUrl: 'https://example.org/fil-1.0.0.zip',
          sha256: sha256.convert(zipV1).toString().toLowerCase(),
        );

        // Tampered download is rejected before install
        await expectLater(
          registry.installEntry(
            entryV1,
            manager: manager,
            packsRootOverride: tempRoot,
            fetchZipBytes: (_) async => Uint8List.fromList([1, 2, 3]),
          ),
          throwsA(isA<SignPackException>()),
        );

        // Clean v1.0.0 install registers curriculum into SignSystemCatalog
        final installedV1 = await registry.installEntry(
          entryV1,
          manager: manager,
          packsRootOverride: tempRoot,
          fetchZipBytes: (_) async => zipV1,
        );
        expect(installedV1.manifest.packVersion, '1.0.0');
        expect(manager.canRollback('fil'), isFalse);
        expect(SignSystemCatalog.findById('halo', signSystemId: 'fil').gloss,
            'KUMUSTA_V1');

        // Upgrade to v1.1.0 preserves v1.0.0 backup and enables rollback
        final entryV2 = entryV1.copyWith(
          packVersion: '1.1.0',
          sizeBytes: zipV2.length,
          sha256: sha256.convert(zipV2).toString().toLowerCase(),
        );
        final installedV2 = await registry.installEntry(
          entryV2,
          manager: manager,
          packsRootOverride: tempRoot,
          fetchZipBytes: (_) async => zipV2,
        );
        expect(installedV2.manifest.packVersion, '1.1.0');
        expect(manager.canRollback('fil'), isTrue);
        expect(SignSystemCatalog.findById('halo', signSystemId: 'fil').gloss,
            'KUMUSTA_V2');

        // Rollback restores v1.0.0 and updates SignSystemCatalog
        final rolledBack = await manager.rollbackPackToRoot('fil', tempRoot);
        expect(rolledBack.manifest.packVersion, '1.0.0');
        expect(SignSystemCatalog.findById('halo', signSystemId: 'fil').gloss,
            'KUMUSTA_V1');

        // Uninstall removes downloaded pack cleanly, while built-in packs remain protected
        await manager.uninstallPackFromRoot('fil', tempRoot);
        expect(manager.getPack('fil'), isNull);
        await expectLater(
          manager.uninstallPackFromRoot('bisindo', tempRoot),
          throwsA(isA<SignPackException>()),
        );
      } finally {
        if (tempRoot.existsSync()) tempRoot.deleteSync(recursive: true);
      }
    });
  });
}
