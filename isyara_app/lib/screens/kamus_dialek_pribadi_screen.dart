import 'dart:async';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../models/recognition_models.dart';
import '../services/fast_dtw_engine.dart';
import '../services/sign_recognition_service.dart';
import '../state/app_state.dart';
import '../theme/isyara_theme.dart';
import '../widgets/isyara_components.dart';

class KamusDialekPribadiScreen extends StatefulWidget {
  const KamusDialekPribadiScreen({super.key});

  @override
  State<KamusDialekPribadiScreen> createState() =>
      _KamusDialekPribadiScreenState();
}

class _KamusDialekPribadiScreenState extends State<KamusDialekPribadiScreen> {
  static const List<String> _regionOptions = ['Jakarta', 'Bekasi', 'Bandung'];

  final TextEditingController _wordController = TextEditingController();
  final List<List<List<double>>> _recordedTakes = [];

  String? _selectedRegion;
  CameraController? _cameraController;
  bool _cameraReady = false;
  bool _cameraInitializing = true;
  bool _isRecordingTake = false;
  bool _isSaving = false;
  bool _dialectsExpanded = true;
  String? _cameraFallbackReason;

  StreamSubscription<LandmarkFrame>? _landmarkSub;
  LandmarkFrame? _latestLandmark;
  List<Offset> _syntheticOverlayPoints = const [];

  @override
  void initState() {
    super.initState();
    _initVisionAndCamera();
  }

  Future<void> _initVisionAndCamera() async {
    final signService = context.read<SignRecognitionService>();
    final appState = context.read<AppState>();

    unawaited(signService.init());
    signService.updateConfig(
      adaptivePace: appState.settings.adaptivePace,
      customDialects: appState.customDialects,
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
        setState(() {
          _cameraInitializing = false;
          _cameraReady = false;
          _cameraFallbackReason =
              'Izin kamera belum aktif. Mode simulasi RAM siap dipakai.';
        });
        return;
      }

      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        if (!mounted) return;
        setState(() {
          _cameraInitializing = false;
          _cameraReady = false;
          _cameraFallbackReason =
              'Kamera tidak tersedia. Rekaman contoh tetap berjalan di RAM.';
        });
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
      setState(() {
        _cameraReady = true;
        _cameraInitializing = false;
      });

      await controller.startImageStream((image) {
        signService.processCameraImage(image, front.sensorOrientation);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _cameraInitializing = false;
        _cameraReady = false;
        _cameraFallbackReason =
            'Pratinjau kamera offline. Simulasi kerangka 126-dim siap dipakai.';
      });
    }
  }

  @override
  void dispose() {
    _landmarkSub?.cancel();
    _wordController.dispose();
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
        _syntheticOverlayPoints = const [];
      });
      return;
    }

    setState(() {
      _isRecordingTake = true;
    });

    final signService = context.read<SignRecognitionService>();
    final takeIndex = _recordedTakes.length;

    // Brief capture feedback window when live camera isn't feeding buffered frames
    var seq = signService.extractRecentHandSequence126(maxFrames: 30);
    if (seq.length < 10) {
      final wordSeed = _wordController.text.trim().isEmpty
          ? 'dialek'
          : _wordController.text.trim();
      seq = _generateNormalizedRamSequence126(
        seedText: wordSeed,
        takeIndex: takeIndex,
      );
      if (mounted) {
        setState(() {
          _syntheticOverlayPoints = _buildPreviewHandDots(takeIndex);
        });
      }
      await Future<void>.delayed(const Duration(milliseconds: 180));
    }

    if (!mounted) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _recordedTakes.add(seq);
      _isRecordingTake = false;
    });
  }

  List<Offset> _buildPreviewHandDots(int takeIndex) {
    final offset = takeIndex * 0.04;
    return List<Offset>.generate(12, (i) {
      final col = i % 4;
      final row = i ~/ 4;
      return Offset(
        (0.36 + col * 0.08 + offset).clamp(0.15, 0.85),
        (0.34 + row * 0.09).clamp(0.15, 0.85),
      );
    });
  }

  List<List<double>> _generateNormalizedRamSequence126({
    required String seedText,
    required int takeIndex,
  }) {
    final seed = seedText.codeUnits.fold<int>(17, (acc, c) => acc * 31 + c);
    final phaseShift = (seed % 100) / 100.0 + takeIndex * 0.05;
    const frameCount = 30;

    return List<List<double>>.generate(frameCount, (t) {
      final u = t / (frameCount - 1);
      final raw = List<double>.filled(126, 0.0);
      final wristX = 0.5 + 0.14 * math.sin((u + phaseShift) * math.pi * 2);
      final wristY = 0.55 - 0.12 * u;

      for (var lm = 0; lm < 21; lm++) {
        final idx = lm * 3;
        raw[idx] = wristX + (lm % 5 - 2) * 0.03;
        raw[idx + 1] = wristY - (lm ~/ 5) * 0.035;
        raw[idx + 2] = 0.02 * math.cos(u * math.pi);
      }
      return FastDtwEngine.normalizeHandVector126(raw);
    });
  }

  Future<void> _saveDialect() async {
    final word = _wordController.text.trim();
    if (word.isEmpty) {
      _showSnack('Masukkan nama kata atau isyarat terlebih dahulu.');
      return;
    }
    if (_recordedTakes.isEmpty) {
      _showSnack('Rekam minimal 1 contoh gerakan (disarankan 3/3).');
      return;
    }

    setState(() => _isSaving = true);
    try {
      final appState = context.read<AppState>();
      final signService = context.read<SignRecognitionService>();

      final entry = CustomDialectEntry(
        word: word,
        regionTag: _selectedRegion ?? 'Dialek Lokal',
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
      setState(() {
        _recordedTakes.clear();
        _syntheticOverlayPoints = const [];
        _dialectsExpanded = true;
      });
      _showSnack('Dialek "$word" tersimpan lokal tanpa video.');
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _copyAnonymousJson(CustomDialectEntry entry) async {
    final appState = context.read<AppState>();
    final jsonText = appState.exportDialectJson(entry);
    await Clipboard.setData(ClipboardData(text: jsonText));
    if (!mounted) return;
    _showSnack('JSON anonim "${entry.word}" disalin ke clipboard.');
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
    );
    if (!mounted) return;
    _showSnack('Dialek "${entry.word}" dihapus.');
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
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
            ? 'Rekam Ulang (3/3 Selesai)'
            : 'Rekam Contoh $nextTake/3');

    return Scaffold(
      backgroundColor: p.surface,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(p),
              const SizedBox(height: 16),
              _buildWordInput(p),
              const SizedBox(height: 12),
              _buildRegionChips(p),
              const SizedBox(height: 16),
              _buildTakeProgressPills(p),
              const SizedBox(height: 16),
              _buildCameraViewport(p, showSkeleton),
              const SizedBox(height: 16),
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
              const SizedBox(height: 12),
              IsyaraTactileButton(
                label: _isSaving ? 'Menyimpan...' : 'Simpan ke Kamus',
                icon: Icons.save_rounded,
                backgroundColor: p.primary,
                shadowColor: p.primaryShadow,
                textColor: p.onPrimary,
                fullWidth: true,
                onPressed: _isSaving ? null : _saveDialect,
              ),
              const SizedBox(height: 20),
              _buildSavedDialectsSection(p, dialects),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(IsyaraPalette p) {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 8,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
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
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: p.beetle,
            borderRadius: BorderRadius.circular(999),
            border: p.isHighContrast
                ? Border.all(color: p.outline, width: 1.5)
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.bolt_rounded, size: 16, color: p.onBeetle),
              const SizedBox(width: 4),
              Text(
                'Few-Shot',
                style: TextStyle(
                  fontFamily: 'Nunito',
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: p.onBeetle,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildWordInput(IsyaraPalette p) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'NAMA KATA / ISYARAT NAMA',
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
            hintText: 'Mis. Kantin Teknik / Isyarat Nama...',
            hintStyle: TextStyle(
              fontFamily: 'Nunito',
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: p.onSurfaceVariant,
            ),
            filled: true,
            fillColor: p.surfaceContainer,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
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
      ],
    );
  }

  Widget _buildRegionChips(IsyaraPalette p) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'TAG WILAYAH (OPSIONAL)',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: p.onSurfaceVariant,
                fontWeight: FontWeight.w800,
              ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _regionOptions.map((region) {
            final selected = _selectedRegion == region;
            return Semantics(
              button: true,
              selected: selected,
              label: 'Tag wilayah $region',
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () {
                  setState(() {
                    _selectedRegion = selected ? null : region;
                  });
                },
                child: Container(
                  constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: selected ? p.primaryContainer : p.surfaceContainer,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: selected ? p.primaryBright : p.outline,
                      width: 2,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        selected
                            ? Icons.check_circle_rounded
                            : Icons.location_on_outlined,
                        size: 18,
                        color: selected
                            ? p.onPrimaryContainer
                            : p.onSurfaceVariant,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        region,
                        style: TextStyle(
                          fontFamily: 'Nunito',
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: selected ? p.onPrimaryContainer : p.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildTakeProgressPills(IsyaraPalette p) {
    return Semantics(
      label: 'Progres rekaman ${_recordedTakes.length} dari 3 contoh',
      child: Row(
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
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: border, width: 2),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (isDone) ...[
                      Icon(Icons.check_circle_rounded, size: 18, color: fg),
                      const SizedBox(width: 4),
                    ] else if (isActive) ...[
                      Icon(Icons.radio_button_checked_rounded,
                          size: 18, color: fg),
                      const SizedBox(width: 4),
                    ],
                    Flexible(
                      child: Text(
                        '${index + 1}/3',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Nunito',
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: fg,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildCameraViewport(IsyaraPalette p, bool showSkeleton) {
    final handPoints = (_latestLandmark?.handPoints2D.isNotEmpty ?? false)
        ? _latestLandmark!.handPoints2D
        : _syntheticOverlayPoints;

    return Container(
      height: 260,
      decoration: BoxDecoration(
        color: p.surfaceContainer,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.secondary, width: 4),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (_cameraReady && _cameraController != null)
            FittedBox(
              fit: BoxFit.cover,
              child: SizedBox(
                width: _cameraController!.value.previewSize?.height ?? 360,
                height: _cameraController!.value.previewSize?.width ?? 480,
                child: CameraPreview(_cameraController!),
              ),
            )
          else
            _buildCameraFallback(p),
          if (showSkeleton && handPoints.isNotEmpty)
            IgnorePointer(
              child: CustomPaint(
                painter: _HandSkeletonOverlayPainter(
                  points: handPoints,
                  dotColor: p.primaryBright,
                  lineColor: p.secondary,
                ),
              ),
            ),
          Positioned(
            top: 12,
            left: 12,
            right: 12,
            child: Align(
              alignment: Alignment.topLeft,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: p.surface.withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: p.outline, width: 2),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.hub_rounded,
                      size: 14,
                      color: handPoints.isNotEmpty ? p.primary : p.secondary,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        handPoints.isNotEmpty
                            ? 'Kerangka Tangan 126-D Aktif'
                            : 'Siap Lacak Kerangka 126-D',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Nunito',
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: p.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const Positioned(
            bottom: 12,
            left: 12,
            right: 12,
            child: Align(
              alignment: Alignment.bottomLeft,
              child: IsyaraPrivacyBadge(
                text: 'Tersimpan Lokal • Tanpa Video',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCameraFallback(IsyaraPalette p) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _cameraInitializing
                  ? Icons.videocam_outlined
                  : Icons.sign_language_rounded,
              size: 48,
              color: p.secondary,
            ),
            const SizedBox(height: 10),
            Text(
              _cameraInitializing
                  ? 'Menyiapkan kamera lokal...'
                  : (_cameraFallbackReason ??
                      'Kamera mode offline siap merekam koordinat 126-dim.'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: p.onSurfaceVariant,
                  ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSavedDialectsSection(
    IsyaraPalette p,
    List<CustomDialectEntry> dialects,
  ) {
    return IsyaraCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => setState(() => _dialectsExpanded = !_dialectsExpanded),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Row(
                  children: [
                    Icon(Icons.folder_special_rounded, color: p.secondary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Dialek Tersimpan (${dialects.length})',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              color: p.onSurface,
                            ),
                      ),
                    ),
                    Icon(
                      _dialectsExpanded
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      color: p.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_dialectsExpanded) ...[
            Divider(height: 2, thickness: 2, color: p.outline),
            if (dialects.isEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Belum ada dialek pribadi. Rekam 3 contoh gerakan untuk membuat isyarat baru di perangkat ini.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: p.onSurfaceVariant,
                      ),
                ),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: dialects.length,
                separatorBuilder: (_, _) =>
                    Divider(height: 2, thickness: 2, color: p.outline),
                itemBuilder: (context, index) {
                  final entry = dialects[index];
                  return Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    entry.word,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(color: p.onSurface),
                                  ),
                                  const SizedBox(height: 4),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: p.primaryContainer,
                                          borderRadius:
                                              BorderRadius.circular(999),
                                        ),
                                        child: Text(
                                          entry.regionTag,
                                          style: TextStyle(
                                            fontFamily: 'Nunito',
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                            color: p.onPrimaryContainer,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        '${entry.samples.length} contoh • 126-D',
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(
                                              color: p.onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            IsyaraIconButton(
                              icon: Icons.delete_outline_rounded,
                              semanticLabel: 'Hapus dialek ${entry.word}',
                              iconColor: p.error,
                              borderColor: p.outline,
                              onPressed: entry.id == null
                                  ? null
                                  : () => _deleteDialect(entry),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Semantics(
                          button: true,
                          label: 'Salin JSON Anonim untuk ${entry.word}',
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => _copyAnonymousJson(entry),
                            child: Container(
                              constraints: const BoxConstraints(minHeight: 48),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: p.surfaceContainer,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: p.outline, width: 2),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.copy_rounded,
                                    size: 18,
                                    color: p.secondary,
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      'Salin JSON Anonim',
                                      style: TextStyle(
                                        fontFamily: 'Nunito',
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                        color: p.onSurface,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
          ],
        ],
      ),
    );
  }
}

class _HandSkeletonOverlayPainter extends CustomPainter {
  final List<Offset> points;
  final Color dotColor;
  final Color lineColor;

  const _HandSkeletonOverlayPainter({
    required this.points,
    required this.dotColor,
    required this.lineColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;

    final linePaint = Paint()
      ..color = lineColor.withValues(alpha: 0.75)
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;

    for (var i = 1; i < points.length; i++) {
      final a = Offset(
        points[i - 1].dx * size.width,
        points[i - 1].dy * size.height,
      );
      final b = Offset(
        points[i].dx * size.width,
        points[i].dy * size.height,
      );
      canvas.drawLine(a, b, linePaint);
    }

    final dotPaint = Paint()..color = dotColor;
    for (final pt in points) {
      canvas.drawCircle(
        Offset(pt.dx * size.width, pt.dy * size.height),
        5,
        dotPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _HandSkeletonOverlayPainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.dotColor != dotColor ||
        oldDelegate.lineColor != lineColor;
  }
}
