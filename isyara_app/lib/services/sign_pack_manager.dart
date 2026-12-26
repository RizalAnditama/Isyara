import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../data/bisindo_curriculum.dart';
import '../models/recognition_models.dart';
import '../models/sign_system_pack.dart';

class SignPackException implements Exception {
  final String message;
  const SignPackException(this.message);
  @override
  String toString() => 'SignPackException: $message';
}

/// Manages built-in (`assets/packs/<id>/`) and Phase 2 downloaded `.zip`
/// Sign System packs (`<appDocumentsDir>/sign_packs/<id>/active/`).
class SignPackManager {
  static const List<String> builtInPackIds = ['bisindo', 'asl', 'bim'];

  final Map<String, InstalledSignPack> _packs = {};
  final Map<String, Map<String, dynamic>> _choreographyCache = {};
  final Set<String> _rollbackAvailableIds = {};
  bool _initialized = false;

  Map<String, InstalledSignPack> get installedPacks =>
      Map.unmodifiable(_packs);

  InstalledSignPack? getPack(String signSystemId) =>
      _packs[signSystemId.trim().toLowerCase()];

  bool canRollback(String signSystemId) =>
      _rollbackAvailableIds.contains(signSystemId.trim().toLowerCase());

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    for (final id in builtInPackIds) {
      try {
        final rawManifest =
            await rootBundle.loadString('assets/packs/$id/manifest.json');
        final manifest = SignSystemPackManifest.fromJsonString(rawManifest);
        _packs[id] = InstalledSignPack(
          manifest: manifest,
          isBuiltIn: true,
          hasVideoClips: false,
        );
      } catch (e) {
        debugPrint('Built-in pack "$id" manifest skipped: $e');
      }
    }

    await _scanLocalInstalledPacks();
  }

  Future<Directory?> _packsRootDir() async {
    try {
      final docs = await getApplicationDocumentsDirectory();
      return Directory(p.join(docs.path, 'sign_packs'));
    } catch (_) {
      return null;
    }
  }

  Future<void> _scanLocalInstalledPacks() async {
    final root = await _packsRootDir();
    if (root == null || !await root.exists()) return;

    await for (final entity in root.list()) {
      if (entity is! Directory) continue;
      final activeDir = Directory(p.join(entity.path, 'active'));
      final manifestFile = File(p.join(activeDir.path, 'manifest.json'));
      if (!await manifestFile.exists()) continue;
      try {
        final manifest = SignSystemPackManifest.fromJsonString(
          await manifestFile.readAsString(),
        );
        if (!manifest.hasCommercialSafeAttribution) continue;
        final videosDir = Directory(p.join(activeDir.path, 'videos'));
        final hasVideos = await videosDir.exists();
        final installed = await _registerInstalledLocalPack(
          manifest: manifest,
          activeDir: activeDir,
          hasVideos: hasVideos,
        );
        final prevDir = Directory(p.join(entity.path, 'previous'));
        if (await prevDir.exists()) {
          _rollbackAvailableIds.add(installed.manifest.signSystemId);
        } else {
          _rollbackAvailableIds.remove(installed.manifest.signSystemId);
        }
      } catch (e) {
        debugPrint('Failed loading local pack in ${activeDir.path}: $e');
      }
    }
  }

  /// Validates and installs a downloadable `.zip` Sign System pack atomically:
  /// staging -> extension & path-traversal checks -> schema & license checks
  /// -> per-file SHA-256 verification -> atomic promotion to `active/`.
  Future<InstalledSignPack> installPackZipBytes(Uint8List zipBytes) async {
    final root = await _packsRootDir();
    if (root == null) {
      throw const SignPackException('Local storage unavailable for pack install');
    }
    return installPackZipBytesToRoot(zipBytes, root);
  }

  Future<InstalledSignPack> installPackZipBytesToRoot(
    Uint8List zipBytes,
    Directory packsRoot,
  ) async {
    final archive = ZipDecoder().decodeBytes(zipBytes);
    ArchiveFile? manifestEntry;
    for (final file in archive.files) {
      if (!file.isFile) continue;
      final norm = _sanitizeArchiveRelativePath(file.name);
      if (norm == 'manifest.json') {
        manifestEntry = file;
        break;
      }
    }
    if (manifestEntry == null) {
      throw const SignPackException('Pack zip is missing manifest.json');
    }

    final manifestJson = utf8.decode(manifestEntry.content as List<int>);
    final manifest = SignSystemPackManifest.fromJsonString(manifestJson);

    if (manifest.minAppSchemaVersion >
        SignSystemPackManifest.currentAppPackSchemaVersion) {
      throw SignPackException(
        'Pack requires schema v${manifest.minAppSchemaVersion}, '
        'app supports v${SignSystemPackManifest.currentAppPackSchemaVersion}',
      );
    }
    if (!manifest.hasCommercialSafeAttribution) {
      throw const SignPackException(
        'Pack license or dataset attribution is non-commercial (NC/C-UDA)',
      );
    }

    final packRoot = Directory(p.join(packsRoot.path, manifest.signSystemId));
    final stagingDir = Directory(p.join(packRoot.path, '.staging'));
    final activeDir = Directory(p.join(packRoot.path, 'active'));
    final prevDir = Directory(p.join(packRoot.path, 'previous'));

    if (await stagingDir.exists()) {
      await stagingDir.delete(recursive: true);
    }
    await stagingDir.create(recursive: true);

    final extractedChecksums = <String, String>{};
    for (final file in archive.files) {
      if (!file.isFile) continue;
      final rel = _sanitizeArchiveRelativePath(file.name);
      final ext = p.extension(rel).toLowerCase();
      if (!SignSystemPackManifest.allowedExtensions.contains(ext)) {
        await stagingDir.delete(recursive: true);
        throw SignPackException('Disallowed file extension in pack: $rel');
      }
      final bytes = Uint8List.fromList(file.content as List<int>);
      final dest = File(p.joinAll([stagingDir.path, ...rel.split('/')]));
      await dest.parent.create(recursive: true);
      await dest.writeAsBytes(bytes, flush: true);
      if (rel != 'manifest.json') {
        extractedChecksums[rel] = sha256.convert(bytes).toString().toLowerCase();
      }
    }

    // Verify all declared SHA-256 digests in manifest.json
    for (final entry in manifest.fileChecksums.entries) {
      final actual = extractedChecksums[entry.key];
      if (actual == null || actual != entry.value) {
        await stagingDir.delete(recursive: true);
        throw SignPackException('SHA-256 mismatch or missing file: ${entry.key}');
      }
    }

    var hasPrevious = false;
    if (await activeDir.exists()) {
      if (await prevDir.exists()) {
        await prevDir.delete(recursive: true);
      }
      await activeDir.rename(prevDir.path);
      hasPrevious = true;
    }
    await stagingDir.rename(activeDir.path);

    if (hasPrevious) {
      _rollbackAvailableIds.add(manifest.signSystemId);
    } else {
      _rollbackAvailableIds.remove(manifest.signSystemId);
    }

    final hasVideos = await Directory(p.join(activeDir.path, 'videos')).exists();
    return _registerInstalledLocalPack(
      manifest: manifest,
      activeDir: activeDir,
      hasVideos: hasVideos,
    );
  }

  Future<InstalledSignPack> _registerInstalledLocalPack({
    required SignSystemPackManifest manifest,
    required Directory activeDir,
    required bool hasVideos,
  }) async {
    final installed = InstalledSignPack(
      manifest: manifest,
      isBuiltIn: false,
      localDirectoryPath: activeDir.path,
      hasVideoClips: hasVideos,
    );
    _packs[manifest.signSystemId] = installed;
    _choreographyCache.remove(manifest.signSystemId);

    final curriculumFile = File(p.join(activeDir.path, 'curriculum.json'));
    if (await curriculumFile.exists()) {
      try {
        final rawCurriculum = await curriculumFile.readAsString();
        final words = SignSystemCatalog.parsePackCurriculumJson(
          rawCurriculum,
          signSystemId: manifest.signSystemId,
        );
        if (words.isNotEmpty) {
          SignSystemCatalog.registerPackWords(manifest.signSystemId, words);
        }
      } catch (e) {
        debugPrint('Failed registering pack curriculum for ${manifest.signSystemId}: $e');
      }
    }
    return installed;
  }

  Future<InstalledSignPack> rollbackPack(String signSystemId) async {
    final root = await _packsRootDir();
    if (root == null) {
      throw const SignPackException('Local storage unavailable for rollback');
    }
    return rollbackPackToRoot(signSystemId, root);
  }

  Future<InstalledSignPack> rollbackPackToRoot(
    String signSystemId,
    Directory packsRoot,
  ) async {
    final id = signSystemId.trim().toLowerCase();
    final packRoot = Directory(p.join(packsRoot.path, id));
    final prevDir = Directory(p.join(packRoot.path, 'previous'));
    final activeDir = Directory(p.join(packRoot.path, 'active'));

    if (!await prevDir.exists()) {
      throw SignPackException('No previous version available to roll back "$id"');
    }
    final manifestFile = File(p.join(prevDir.path, 'manifest.json'));
    if (!await manifestFile.exists()) {
      throw SignPackException('Rollback snapshot missing manifest.json for "$id"');
    }
    final manifest =
        SignSystemPackManifest.fromJsonString(await manifestFile.readAsString());

    if (await activeDir.exists()) {
      await activeDir.delete(recursive: true);
    }
    await prevDir.rename(activeDir.path);
    _rollbackAvailableIds.remove(id);

    final hasVideos = await Directory(p.join(activeDir.path, 'videos')).exists();
    return _registerInstalledLocalPack(
      manifest: manifest,
      activeDir: activeDir,
      hasVideos: hasVideos,
    );
  }

  Future<void> uninstallPack(String signSystemId) async {
    final id = signSystemId.trim().toLowerCase();
    if (builtInPackIds.contains(id)) {
      throw SignPackException('Built-in pack "$id" cannot be uninstalled');
    }
    final root = await _packsRootDir();
    if (root == null) {
      throw const SignPackException('Local storage unavailable for uninstall');
    }
    return uninstallPackFromRoot(id, root);
  }

  Future<void> uninstallPackFromRoot(
    String signSystemId,
    Directory packsRoot,
  ) async {
    final id = signSystemId.trim().toLowerCase();
    if (builtInPackIds.contains(id)) {
      throw SignPackException('Built-in pack "$id" cannot be uninstalled');
    }
    final packRoot = Directory(p.join(packsRoot.path, id));
    if (await packRoot.exists()) {
      await packRoot.delete(recursive: true);
    }
    _packs.remove(id);
    _choreographyCache.remove(id);
    _rollbackAvailableIds.remove(id);
    SignSystemCatalog.unregisterPackWords(id);
  }

  static String _sanitizeArchiveRelativePath(String rawPath) {
    final normalized = rawPath.replaceAll('\\', '/').trim();
    if (normalized.isEmpty ||
        normalized.startsWith('/') ||
        normalized.contains('..') ||
        normalized.contains(':')) {
      throw SignPackException('Unsafe archive path: $rawPath');
    }
    return normalized;
  }

  Future<Map<String, dynamic>?> loadChoreographies(String signSystemId) async {
    final id = signSystemId.trim().toLowerCase();
    if (_choreographyCache.containsKey(id)) {
      return _choreographyCache[id];
    }

    String? raw;
    final pack = _packs[id];
    if (pack != null && !pack.isBuiltIn && pack.localDirectoryPath != null) {
      final f = File(p.join(pack.localDirectoryPath!, 'choreography.json'));
      if (await f.exists()) {
        raw = await f.readAsString();
      }
    } else {
      try {
        raw = await rootBundle.loadString('assets/packs/$id/choreography.json');
      } catch (_) {
        raw = null;
      }
    }
    if (raw == null) return null;

    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final choreos = decoded['choreographies'] as Map<String, dynamic>?;
    if (choreos != null) {
      _choreographyCache[id] = choreos;
    }
    return choreos;
  }

  Future<({Uint8List? modelBytes, List<String> labels, bool isFastDtwOnly})>
      loadRecognitionAssets(String signSystemId) async {
    final id = signSystemId.trim().toLowerCase();
    final pack = _packs[id];
    if (pack != null && pack.manifest.isFastDtwOnly) {
      return (modelBytes: null, labels: const <String>[], isFastDtwOnly: true);
    }

    if (pack != null && !pack.isBuiltIn && pack.localDirectoryPath != null) {
      final modelFile = File(p.join(pack.localDirectoryPath!, 'model.tflite'));
      final labelsFile = File(p.join(pack.localDirectoryPath!, 'labels.txt'));
      if (await modelFile.exists() && await labelsFile.exists()) {
        final bytes = await modelFile.readAsBytes();
        final labels = (await labelsFile.readAsString())
            .split('\n')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList(growable: false);
        return (modelBytes: bytes, labels: labels, isFastDtwOnly: false);
      }
      return (modelBytes: null, labels: const <String>[], isFastDtwOnly: true);
    }

    try {
      final rawLabels =
          await rootBundle.loadString('assets/packs/$id/labels.txt');
      final labels = rawLabels
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList(growable: false);
      final byteData = await rootBundle.load('assets/packs/$id/model.tflite');
      return (
        modelBytes: byteData.buffer.asUint8List(),
        labels: labels,
        isFastDtwOnly: false,
      );
    } catch (_) {
      return (modelBytes: null, labels: const <String>[], isFastDtwOnly: true);
    }
  }

  Future<List<CustomDialectEntry>> loadSeedFastDtwTemplates(
    String signSystemId,
  ) async {
    final id = signSystemId.trim().toLowerCase();
    String? raw;
    final pack = _packs[id];
    if (pack != null && !pack.isBuiltIn && pack.localDirectoryPath != null) {
      final f = File(
        p.join(pack.localDirectoryPath!, 'fastdtw_templates.json'),
      );
      if (await f.exists()) {
        raw = await f.readAsString();
      }
    } else {
      try {
        raw = await rootBundle
            .loadString('assets/packs/$id/fastdtw_templates.json');
      } catch (_) {
        raw = null;
      }
    }
    if (raw == null) return const [];
    final bundle = SkeletonPackBundle.fromJsonString(raw);
    return bundle.entries;
  }
}
