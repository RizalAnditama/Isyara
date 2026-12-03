import 'dart:async';

import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/bisindo_word.dart';
import '../models/recognition_models.dart';
import '../services/sign_recognition_service.dart';
import '../state/app_state.dart';
import '../theme/isyara_theme.dart';
import '../widgets/ar_trajectory_painter.dart';
import '../widgets/isyara_components.dart';

class LessonAiCameraPracticeScreen extends StatefulWidget {
  final BisindoWord word;

  const LessonAiCameraPracticeScreen({
    super.key,
    required this.word,
  });

  @override
  State<LessonAiCameraPracticeScreen> createState() =>
      _LessonAiCameraPracticeScreenState();
}

class _LessonAiCameraPracticeScreenState
    extends State<LessonAiCameraPracticeScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _guideController;
  late SignRecognitionService _service;

  CameraController? _cameraController;
  bool _cameraReady = false;
  bool _isStreaming = false;
  String? _cameraUnavailableReason;

  bool _showSkeleton = true;
  bool _runningPreviewCheck = false;
  bool _isCompleting = false;

  List<Offset> _handPoints = const [];
  NmmMarker _currentNmm = NmmMarker.neutral;
  SignRecognitionResult? _latestResult;

  StreamSubscription<LandmarkFrame>? _landmarkSub;
  StreamSubscription<SignRecognitionResult>? _resultSub;

  @override
  void initState() {
    super.initState();
    _guideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );

    final appState = context.read<AppState>();
    _showSkeleton = appState.settings.skeletonOverlay;
    _currentNmm = widget.word.expectedNmm;

    _service = context.read<SignRecognitionService>();
    _service.updateConfig(
      adaptivePace: appState.settings.adaptivePace,
      customDialects: appState.customDialects,
      targetWord: widget.word,
    );
    _service.clearBuffer();
    _service.init();

    _landmarkSub = _service.landmarkStream.listen((frame) {
      if (!mounted) return;
      setState(() {
        _handPoints = frame.handPoints2D;
        _currentNmm = frame.nmmSignal.classify();
      });
    });

    _resultSub = _service.resultStream.listen((result) {
      if (!mounted) return;
      final hapticEnabled = context.read<AppState>().settings.hapticEnabled;
      if (hapticEnabled) {
        HapticFeedback.mediumImpact();
      }
      setState(() {
        _latestResult = result;
        _currentNmm = result.nmm;
      });
    });

    _initFrontCamera();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    if (reducedMotion) {
      _guideController.stop();
      _guideController.value = 0.5;
    } else if (!_guideController.isAnimating) {
      _guideController.repeat();
    }
  }

  Future<void> _initFrontCamera() async {
    try {
      final cameras = await availableCameras();
      if (!mounted) return;
      if (cameras.isEmpty) {
        setState(() {
          _cameraReady = false;
          _cameraUnavailableReason =
              'Kamera tidak terdeteksi. Gunakan tombol Uji Gerakan AI.';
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
        _cameraUnavailableReason = null;
      });

      try {
        await controller.startImageStream((image) {
          _service.processCameraImage(image, front.sensorOrientation);
        });
        _isStreaming = true;
      } catch (e) {
        debugPrint('Camera image stream skipped: $e');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _cameraReady = false;
        _cameraUnavailableReason =
            'Kamera tidak tersedia atau izin ditolak. Mode simulasi siap digunakan.';
      });
    }
  }

  Future<void> _runPreviewCheck() async {
    if (_runningPreviewCheck) return;
    setState(() => _runningPreviewCheck = true);
    try {
      await _service.runInteractivePreviewCheck(targetWord: widget.word);
    } finally {
      if (mounted) {
        setState(() => _runningPreviewCheck = false);
      }
    }
  }

  Future<void> _completeAndContinue() async {
    if (_isCompleting) return;
    setState(() => _isCompleting = true);
    final appState = context.read<AppState>();
    if (appState.settings.hapticEnabled) {
      HapticFeedback.mediumImpact();
    }
    await appState.completeLesson(widget.word.id, widget.word.xpReward);
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  void dispose() {
    _landmarkSub?.cancel();
    _resultSub?.cancel();
    _service.clearBuffer();
    _guideController.dispose();
    final controller = _cameraController;
    _cameraController = null;
    if (controller != null) {
      if (_isStreaming) {
        controller.stopImageStream().catchError((_) {}).whenComplete(() {
          controller.dispose();
        });
      } else {
        controller.dispose();
      }
    }
    super.dispose();
  }

  String _nmmLabel(NmmMarker marker) {
    switch (marker) {
      case NmmMarker.question:
        return 'NMM: Tanya (?)';
      case NmmMarker.negation:
        return 'NMM: Negasi (X)';
      case NmmMarker.neutral:
        return 'NMM: Netral';
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final appState = context.watch<AppState>();
    final hapticOn = appState.settings.hapticEnabled;
    final eval = _latestResult?.evaluation;

    final Color viewportBorderColor;
    switch (eval) {
      case SignEvaluation.correct:
        viewportBorderColor = p.primary;
        break;
      case SignEvaluation.almost:
        viewportBorderColor = p.bee;
        break;
      case SignEvaluation.retry:
        viewportBorderColor = p.error;
        break;
      case null:
        viewportBorderColor = p.primary;
        break;
    }

    final double progressFactor =
        eval == SignEvaluation.correct ? 1.0 : 0.75;

    return Scaffold(
      backgroundColor: p.surface,
      body: SafeArea(
        child: Column(
          children: [
            // Header: Back + Progress Bar + Skeleton Toggle
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  IsyaraIconButton(
                    icon: Icons.arrow_back_rounded,
                    semanticLabel: 'Kembali',
                    onPressed: () => Navigator.pop(context),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Semantics(
                      label:
                          'Progres latihan kamera ${(progressFactor * 100).round()} persen',
                      child: Container(
                        height: 16,
                        decoration: BoxDecoration(
                          color: p.surfaceContainer,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: p.outline, width: 2),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: FractionallySizedBox(
                          alignment: Alignment.centerLeft,
                          widthFactor: progressFactor,
                          child: Container(
                            decoration: BoxDecoration(
                              color: p.primaryBright,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Align(
                              alignment: Alignment.topCenter,
                              child: Container(
                                height: 5,
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: p.primaryHighlight.withValues(alpha: 0.75),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  IsyaraIconButton(
                    icon: Icons.accessibility_rounded,
                    semanticLabel: 'Toggle Skeleton Landmark',
                    backgroundColor:
                        _showSkeleton ? p.primaryContainer : p.surface,
                    iconColor: _showSkeleton
                        ? p.onPrimaryContainer
                        : p.onSurfaceVariant,
                    borderColor:
                        _showSkeleton ? p.primaryBright : p.outline,
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      setState(() => _showSkeleton = !_showSkeleton);
                    },
                  ),
                ],
              ),
            ),

            // Target Prompt + Camera Viewport
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Title + NMM Badge + Window Pill
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        RichText(
                          text: TextSpan(
                            style: Theme.of(context).textTheme.headlineSmall,
                            children: [
                              const TextSpan(text: 'Tunjukkan: '),
                              TextSpan(
                                text: widget.word.label,
                                style: TextStyle(color: p.primary),
                              ),
                            ],
                          ),
                        ),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: p.beetle,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.sentiment_satisfied_rounded,
                                    size: 16,
                                    color: p.onBeetle,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    _nmmLabel(_currentNmm),
                                    style: TextStyle(
                                      fontFamily: 'Nunito',
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: p.onBeetle,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: p.surfaceContainer,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: p.outline, width: 2),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.timer_rounded,
                                    size: 16,
                                    color: p.beetle,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    '${_service.targetWindowSize} Frame',
                                    style: TextStyle(
                                      fontFamily: 'Nunito',
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: p.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Camera Viewport
                    Container(
                      height: 310,
                      decoration: BoxDecoration(
                        color: p.surfaceContainer,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: viewportBorderColor,
                          width: 4,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (_cameraReady &&
                              _cameraController != null &&
                              _cameraController!.value.isInitialized)
                            FittedBox(
                              fit: BoxFit.cover,
                              child: SizedBox(
                                width: _cameraController!
                                        .value.previewSize?.height ??
                                    320,
                                height: _cameraController!
                                        .value.previewSize?.width ??
                                    480,
                                child: CameraPreview(_cameraController!),
                              ),
                            )
                          else
                            _OfflineCameraPlaceholder(
                              reason: _cameraUnavailableReason ??
                                  'Menyiapkan kamera depan...',
                            ),

                          // AR Trajectory Overlay
                          AnimatedBuilder(
                            animation: _guideController,
                            builder: (context, _) {
                              return CustomPaint(
                                painter: ArTrajectoryPainter(
                                  trajectoryPoints:
                                      widget.word.trajectoryPoints,
                                  progress: _guideController.value,
                                  palette: p,
                                  highlightWarning:
                                      eval == SignEvaluation.retry,
                                ),
                              );
                            },
                          ),

                          // Toggleable Hand Skeleton Landmark Overlay
                          if (_showSkeleton)
                            CustomPaint(
                              painter: SkeletonLandmarkPainter(
                                handPoints: _handPoints,
                                palette: p,
                              ),
                            ),

                          // Top Privacy Badge
                          const Positioned(
                            top: 12,
                            left: 12,
                            right: 12,
                            child: Align(
                              alignment: Alignment.topLeft,
                              child: IsyaraPrivacyBadge(),
                            ),
                          ),

                          // Interactive Preview / Simulation Trigger
                          Positioned(
                            bottom: 12,
                            right: 12,
                            left: 12,
                            child: Align(
                              alignment: Alignment.bottomRight,
                              child: IsyaraTactileButton(
                                label: _runningPreviewCheck
                                    ? 'Menganalisis...'
                                    : 'Uji Gerakan AI',
                                icon: Icons.auto_awesome_rounded,
                                backgroundColor: p.secondary,
                                shadowColor: p.secondaryShadow,
                                textColor: p.onSecondary,
                                minHeight: 48,
                                onPressed: _runningPreviewCheck
                                    ? null
                                    : _runPreviewCheck,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Bottom Colour-Independent Feedback Banner + Lanjutkan CTA
            _PracticeResultBanner(
              result: _latestResult,
              word: widget.word,
              hapticEnabled: hapticOn,
              isCompleting: _isCompleting,
              onContinue: _completeAndContinue,
            ),
          ],
        ),
      ),
    );
  }
}

class _OfflineCameraPlaceholder extends StatelessWidget {
  final String reason;

  const _OfflineCameraPlaceholder({required this.reason});

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    return Container(
      color: p.surfaceContainer,
      padding: const EdgeInsets.fromLTRB(20, 56, 20, 72),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.videocam_off_rounded,
              size: 44,
              color: p.onSurfaceVariant,
            ),
            const SizedBox(height: 8),
            Text(
              'Pratinjau Kamera Offline',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Fredoka',
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: p.onSurface,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              reason,
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Nunito',
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: p.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PracticeResultBanner extends StatelessWidget {
  final SignRecognitionResult? result;
  final BisindoWord word;
  final bool hapticEnabled;
  final bool isCompleting;
  final VoidCallback onContinue;

  const _PracticeResultBanner({
    required this.result,
    required this.word,
    required this.hapticEnabled,
    required this.isCompleting,
    required this.onContinue,
  });

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final eval = result?.evaluation;

    late final String title;
    late final IconData icon;
    late final Color bg;
    late final Color border;
    late final Color fg;

    switch (eval) {
      case SignEvaluation.correct:
        title = 'Benar!';
        icon = Icons.check_circle_rounded;
        bg = p.primaryContainer;
        border = p.primaryBright;
        fg = p.onPrimaryContainer;
        break;
      case SignEvaluation.almost:
        title = 'Hampir Benar';
        icon = Icons.adjust_rounded;
        bg = p.surfaceContainer;
        border = p.bee;
        fg = p.onSurface;
        break;
      case SignEvaluation.retry:
        title = 'Coba Lagi';
        icon = Icons.error_outline_rounded;
        bg = p.errorContainer;
        border = p.error;
        fg = p.onErrorContainer;
        break;
      case null:
        title = 'Menunggu Gerakan';
        icon = Icons.pan_tool_alt_rounded;
        bg = p.surfaceContainer;
        border = p.outline;
        fg = p.onSurface;
        break;
    }

    final confidenceSubtitle = result != null
        ? 'Kecocokan ${result!.confidencePercent}% • ${hapticEnabled ? 'Haptic Aktif' : 'Haptic Nonaktif'}'
        : 'Ikuti jalur panah AR di layar';

    final coachTip = result?.coachFeedback ?? word.coachingTip;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: bg,
        border: Border(top: BorderSide(color: border, width: 2)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: fg, size: 30),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontFamily: 'Fredoka',
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: fg,
                      ),
                    ),
                    Text(
                      confidenceSubtitle,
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
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: p.surface,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: border, width: 1.5),
                ),
                child: Text(
                  '+${word.xpReward} XP',
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: p.onSurface,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: p.surface.withValues(alpha: 0.78),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: border.withValues(alpha: 0.6), width: 1.5),
            ),
            child: Row(
              children: [
                Icon(Icons.tips_and_updates_rounded, size: 18, color: fg),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    coachTip,
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: p.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          IsyaraTactileButton(
            label: isCompleting ? 'Menyimpan...' : 'Lanjutkan',
            icon: Icons.arrow_forward_rounded,
            fullWidth: true,
            onPressed: isCompleting ? null : onContinue,
          ),
        ],
      ),
    );
  }
}
