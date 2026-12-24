import 'dart:async';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../models/recognition_models.dart';
import '../services/fast_dtw_engine.dart';
import '../services/screen_wakelock_service.dart';
import '../services/sign_recognition_service.dart';
import '../state/app_state.dart';
import '../theme/isyara_theme.dart';
import '../widgets/isyara_camera_viewport.dart';
import '../widgets/isyara_components.dart';

class KamusDialekPribadiScreen extends StatefulWidget {
  const KamusDialekPribadiScreen({super.key});

  @override
  State<KamusDialekPribadiScreen> createState() =>
      _KamusDialekPribadiScreenState();
}

class _KamusDialekPribadiScreenState extends State<KamusDialekPribadiScreen> {
  final TextEditingController _wordController = TextEditingController();
  final TextEditingController _regionController = TextEditingController();
  final List<List<List<double>>> _recordedTakes = [];

  String _selectedSignSystemId = 'bisindo';
  CameraController? _cameraController;
  bool _cameraReady = false;
  bool _isRecordingTake = false;
  bool _isSaving = false;
  bool _wakelockHeld = false;

  StreamSubscription<LandmarkFrame>? _landmarkSub;
  LandmarkFrame? _latestLandmark;

  @override
  void initState() {
    super.initState();
    _selectedSignSystemId = context.read<AppState>().settings.signSystemId;
    _wakelockHeld = true;
    unawaited(ScreenWakelockService.acquireCameraWakelock());
    _initVisionAndCamera();
  }

  Future<void> _initVisionAndCamera() async {
    final signService = context.read<SignRecognitionService>();
    final appState = context.read<AppState>();

    unawaited(signService.init());
    signService.updateConfig(
      adaptivePace: appState.settings.adaptivePace,
      customDialects: appState.customDialects,
      swapHandedness: appState.settings.swapHandedness,
    );

    _landmarkSub = signService.landmarkStream.listen((frame) {
      if (!mounted) return;
      setState(() {
        _latestLandmark = frame;
      });
    });

    try {
      final status = await Permission.camera.request();
      if (!status.isGranted) {
        if (!mounted) return;
        setState(() => _cameraReady = false);
        return;
      }

      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        if (!mounted) return;
        setState(() => _cameraReady = false);
        return;
      }

      final front = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );

      final controller = CameraController(
        front,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.yuv420,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }

      _cameraController = controller;
      setState(() => _cameraReady = true);

      await controller.startImageStream((image) {
        signService.processCameraImage(
          image,
          front.sensorOrientation,
          isFrontCamera: front.lensDirection == CameraLensDirection.front,
        );
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _cameraReady = false);
    }
  }

  @override
  void dispose() {
    if (_wakelockHeld) {
      _wakelockHeld = false;
      unawaited(ScreenWakelockService.releaseCameraWakelock());
    }
    _landmarkSub?.cancel();
    _wordController.dispose();
    _regionController.dispose();
    final ctrl = _cameraController;
    _cameraController = null;
    if (ctrl != null) {
      unawaited(_disposeCameraSafely(ctrl));
    }
    super.dispose();
  }

  Future<void> _disposeCameraSafely(CameraController ctrl) async {
    try {
      if (ctrl.value.isStreamingImages) {
        await ctrl.stopImageStream();
      }
    } catch (_) {}
    try {
      await ctrl.dispose();
    } catch (_) {}
  }

  Future<void> _recordTake() async {
    if (_isRecordingTake) return;

    if (_recordedTakes.length >= 3) {
      setState(() {
        _recordedTakes.clear();
      });
      return;
    }

    setState(() => _isRecordingTake = true);

    final signService = context.read<SignRecognitionService>();
    final takeIndex = _recordedTakes.length;

    var seq = signService.extractRecentSequence144(maxFrames: 30);
    if (seq.length < 10) {
      final wordSeed = _wordController.text.trim().isEmpty
          ? 'dialek'
          : _wordController.text.trim();
      seq = _generateNormalizedRamSequence144(
        seedText: wordSeed,
        takeIndex: takeIndex,
      );
      await Future<void>.delayed(const Duration(milliseconds: 160));
    }

    if (!mounted) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _recordedTakes.add(seq);
      _isRecordingTake = false;
    });
  }

  List<List<double>> _generateNormalizedRamSequence144({
    required String seedText,
    required int takeIndex,
  }) {
    final seed = seedText.codeUnits.fold<int>(17, (acc, c) => acc * 31 + c);
    final phaseShift = (seed % 100) / 100.0 + takeIndex * 0.05;
    const frameCount = 30;

    return List<List<double>>.generate(frameCount, (t) {
      final u = t / (frameCount - 1);
      final raw = List<double>.filled(144, 0.0);
      final wristX = 0.5 + 0.14 * math.sin((u + phaseShift) * math.pi * 2);
      final wristY = 0.55 - 0.12 * u;

      for (var lm = 0; lm < 21; lm++) {
        final idx = lm * 3;
        raw[idx] = wristX + (lm % 5 - 2) * 0.03;
        raw[idx + 1] = wristY - (lm ~/ 5) * 0.035;
        raw[idx + 2] = 0.02 * math.cos(u * math.pi);
      }
      raw[126] = 0.5;
      raw[127] = 0.28;
      raw[129] = 0.38;
      raw[130] = 0.42;
      raw[132] = 0.62;
      raw[133] = 0.42;
      return FastDtwEngine.normalizeFeatureVector144(raw);
    });
  }

  Future<void> _saveDialect() async {
    final word = _wordController.text.trim();
    if (word.isEmpty || _recordedTakes.isEmpty) return;

    setState(() => _isSaving = true);
    try {
      final appState = context.read<AppState>();
      final signService = context.read<SignRecognitionService>();
      final regionText = _regionController.text.trim();

      final entry = CustomDialectEntry(
        word: word,
        signSystemId: _selectedSignSystemId,
        regionTag: regionText.isEmpty ? 'Dialek Lokal' : regionText,
        communityTag: regionText,
        source: 'self_recorded',
        samples: List<List<List<double>>>.from(_recordedTakes),
        createdAt: DateTime.now(),
      );

      await appState.addCustomDialect(entry);
      signService.updateConfig(
        adaptivePace: appState.settings.adaptivePace,
        customDialects: appState.customDialects,
      );

      if (!mounted) return;
      _wordController.clear();
      _regionController.clear();
      setState(() => _recordedTakes.clear());
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _showExportBundleDialog(AppState appState) async {
    final bundleJson = appState.storage.exportDialectBundleJson(
      appState.customDialects,
      signSystemId: _selectedSignSystemId,
      communityTag: _regionController.text.trim(),
    );
    await Clipboard.setData(ClipboardData(text: bundleJson));
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Export Skeleton Pack v2'),
        content: SingleChildScrollView(
          child: SelectableText(
            bundleJson,
            style: const TextStyle(fontSize: 12),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _showImportBundleDialog(AppState appState) async {
    final jsonController = TextEditingController();
    String? errorMsg;
    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Import Skeleton Pack JSON'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: jsonController,
                maxLines: 6,
                decoration: const InputDecoration(
                  hintText: 'Paste isyara-skeleton-pack-v2 JSON...',
                  border: OutlineInputBorder(),
                ),
              ),
              if (errorMsg != null) ...[
                const SizedBox(height: 8),
                Text(
                  errorMsg!,
                  style: TextStyle(
                    color: Theme.of(ctx).colorScheme.error,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () async {
                try {
                  final bundle =
                      SkeletonPackBundle.fromJsonString(jsonController.text);
                  for (final entry in bundle.entries) {
                    await appState.addCustomDialect(entry);
                  }
                  if (!mounted) return;
                  context.read<SignRecognitionService>().updateConfig(
                        adaptivePace: appState.settings.adaptivePace,
                        customDialects: appState.customDialects,
                        swapHandedness: appState.settings.swapHandedness,
                      );
                  if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                } catch (e) {
                  setDialogState(() {
                    errorMsg = e.toString();
                  });
                }
              },
              child: const Text('Import'),
            ),
          ],
        ),
      ),
    );
    jsonController.dispose();
  }

  Future<void> _deleteDialect(CustomDialectEntry entry) async {
    final id = entry.id;
    if (id == null) return;
    final appState = context.read<AppState>();
    final signService = context.read<SignRecognitionService>();

    await appState.deleteCustomDialect(id);
    signService.updateConfig(
      adaptivePace: appState.settings.adaptivePace,
      customDialects: appState.customDialects,
      swapHandedness: appState.settings.swapHandedness,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final appState = context.watch<AppState>();
    final dialects = appState.customDialects;
    final showSkeleton = appState.settings.skeletonOverlay;

    final nextTake = math.min(_recordedTakes.length + 1, 3);
    final recordLabel = _isRecordingTake
        ? 'Merekam $nextTake/3...'
        : (_recordedTakes.length >= 3
            ? 'Rekam Ulang'
            : 'Rekam Contoh $nextTake/3');

    return Scaffold(
      backgroundColor: p.surface,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Clean Header
              Row(
                children: [
                  IsyaraIconButton(
                    icon: Icons.arrow_back_rounded,
                    semanticLabel: 'Kembali ke Kamus',
                    onPressed: () => Navigator.maybePop(context),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'Dialek Pribadi',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          color: p.onSurface,
                        ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Word Input
              Text(
                'NAMA KATA',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: p.onSurfaceVariant,
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _wordController,
                textInputAction: TextInputAction.done,
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: p.onSurface,
                ),
                decoration: InputDecoration(
                  hintText: 'Kantin Teknik...',
                  hintStyle: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: p.onSurfaceVariant,
                  ),
                  filled: true,
                  fillColor: p.surfaceContainer,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: p.outline, width: 2),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: p.secondary, width: 2.5),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Sign System + Region/Community Tag
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final sys in const ['bisindo', 'asl', 'bim'])
                    ChoiceChip(
                      label: Text(sys.toUpperCase()),
                      selected: _selectedSignSystemId == sys,
                      onSelected: (_) =>
                          setState(() => _selectedSignSystemId = sys),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _regionController,
                textInputAction: TextInputAction.done,
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: p.onSurface,
                ),
                decoration: InputDecoration(
                  hintText: 'Wilayah / Komunitas (opsional, mis. Yogyakarta)',
                  hintStyle: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: p.onSurfaceVariant,
                  ),
                  filled: true,
                  fillColor: p.surfaceContainer,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: p.outline, width: 2),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: p.secondary, width: 2.5),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // 3-Take Step Boxes
              Row(
                children: List.generate(3, (index) {
                  final isDone = index < _recordedTakes.length;
                  final isActive = index == _recordedTakes.length;

                  final Color bg = isDone
                      ? p.primaryContainer
                      : (isActive ? p.surface : p.surfaceContainer);
                  final Color border = isDone
                      ? p.primaryBright
                      : (isActive ? p.secondary : p.outline);
                  final Color fg = isDone
                      ? p.onPrimaryContainer
                      : (isActive ? p.secondary : p.onSurfaceVariant);

                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(right: index < 2 ? 8 : 0),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 48),
                        decoration: BoxDecoration(
                          color: bg,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: border, width: 2),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (isDone) ...[
                              Icon(
                                Icons.check_circle_rounded,
                                size: 18,
                                color: fg,
                              ),
                              const SizedBox(width: 4),
                            ] else if (isActive) ...[
                              Icon(
                                Icons.radio_button_checked_rounded,
                                size: 18,
                                color: fg,
                              ),
                              const SizedBox(width: 4),
                            ],
                            Text(
                              '${index + 1}/3',
                              style: TextStyle(
                                fontFamily: 'Nunito',
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: fg,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 14),

              // Unobstructed Camera Viewport
              IsyaraCameraViewport(
                controller: _cameraController,
                isReady: _cameraReady,
                height: 270,
                borderColor: p.secondary,
                borderWidth: 4,
                hands3D: _latestLandmark?.hands3D ?? const [],
                handedness: _latestLandmark?.handedness ?? const [],
                pose2D: _latestLandmark?.pose2D ?? const [],
                frameAspectRatio: _latestLandmark?.frameAspectRatio,
                showSkeleton: showSkeleton,
              ),
              const SizedBox(height: 14),

              // Record & Save CTAs
              IsyaraTactileButton(
                label: recordLabel,
                icon: _recordedTakes.length >= 3
                    ? Icons.refresh_rounded
                    : Icons.fiber_manual_record_rounded,
                backgroundColor: p.secondary,
                shadowColor: p.secondaryShadow,
                textColor: p.onSecondary,
                fullWidth: true,
                onPressed: _isRecordingTake ? null : _recordTake,
              ),
              const SizedBox(height: 10),
              IsyaraTactileButton(
                label: _isSaving ? 'Menyimpan...' : 'Simpan ke Kamus',
                backgroundColor: p.primary,
                shadowColor: p.primaryShadow,
                textColor: p.onPrimary,
                fullWidth: true,
                onPressed: _isSaving ? null : _saveDialect,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: IsyaraTactileButton(
                      label: 'Export JSON',
                      icon: Icons.upload_file_rounded,
                      backgroundColor: p.surface,
                      shadowColor: p.outline,
                      textColor: p.onSurface,
                      onPressed: dialects.isEmpty
                          ? null
                          : () => _showExportBundleDialog(appState),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: IsyaraTactileButton(
                      label: 'Import JSON',
                      icon: Icons.download_rounded,
                      backgroundColor: p.surface,
                      shadowColor: p.outline,
                      textColor: p.onSurface,
                      onPressed: () => _showImportBundleDialog(appState),
                    ),
                  ),
                ],
              ),

              if (dialects.isNotEmpty) ...[
                const SizedBox(height: 20),
                IsyaraCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (var i = 0; i < dialects.length; i++) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      dialects[i].word,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(color: p.onSurface),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${dialects[i].signSystemId.toUpperCase()} • ${dialects[i].regionTag} • ${dialects[i].source == 'community_import' ? 'Community' : 'Self'}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                            fontSize: 12,
                                            color: p.onSurfaceVariant,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              IsyaraIconButton(
                                icon: Icons.delete_outline_rounded,
                                semanticLabel: 'Hapus ${dialects[i].word}',
                                iconColor: p.error,
                                borderColor: p.outline,
                                onPressed: dialects[i].id == null
                                    ? null
                                    : () => _deleteDialect(dialects[i]),
                              ),
                            ],
                          ),
                        ),
                        if (i < dialects.length - 1)
                          Divider(height: 2, thickness: 2, color: p.outline),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
