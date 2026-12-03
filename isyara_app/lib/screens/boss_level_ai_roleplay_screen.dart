import 'dart:async';

import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../data/bisindo_curriculum.dart';
import '../models/bisindo_word.dart';
import '../models/recognition_models.dart';
import '../services/sign_recognition_service.dart';
import '../state/app_state.dart';
import '../theme/isyara_theme.dart';
import '../widgets/ar_trajectory_painter.dart';
import '../widgets/isyara_components.dart';

class BossLevelAiRoleplayScreen extends StatefulWidget {
  final RoleplayScenario scenario;

  const BossLevelAiRoleplayScreen({
    super.key,
    required this.scenario,
  });

  @override
  State<BossLevelAiRoleplayScreen> createState() =>
      _BossLevelAiRoleplayScreenState();
}

class _BossLevelAiRoleplayScreenState extends State<BossLevelAiRoleplayScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _guideController;
  late SignRecognitionService _service;

  CameraController? _cameraController;
  bool _cameraReady = false;
  bool _isStreaming = false;
  String? _cameraUnavailableReason;

  int _stepIndex = 0;
  bool _simulating = false;
  bool _completing = false;
  final Set<int> _passedSteps = {};

  List<Offset> _handPoints = const [];
  SignRecognitionResult? _latestResult;

  StreamSubscription<LandmarkFrame>? _landmarkSub;
  StreamSubscription<SignRecognitionResult>? _resultSub;

  RoleplayStep? get _currentStep {
    if (widget.scenario.steps.isEmpty) return null;
    return widget.scenario.steps[
        _stepIndex.clamp(0, widget.scenario.steps.length - 1)];
  }

  BisindoWord get _expectedWord {
    final step = _currentStep;
    if (step == null) return BisindoCurriculum.allWords.first;
    return BisindoCurriculum.findById(step.expectedWordId);
  }

  @override
  void initState() {
    super.initState();
    _guideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );

    _service = context.read<SignRecognitionService>();
    _syncServiceTarget();
    _service.clearBuffer();
    _service.init();

    _landmarkSub = _service.landmarkStream.listen((frame) {
      if (!mounted) return;
      setState(() => _handPoints = frame.handPoints2D);
    });

    _resultSub = _service.resultStream.listen((result) {
      if (!mounted) return;
      final hapticEnabled = context.read<AppState>().settings.hapticEnabled;
      if (hapticEnabled) {
        HapticFeedback.mediumImpact();
      }
      setState(() {
        _latestResult = result;
        if (result.evaluation == SignEvaluation.correct) {
          _passedSteps.add(_stepIndex);
        }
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

  void _syncServiceTarget() {
    final appState = context.read<AppState>();
    _service.updateConfig(
      adaptivePace: appState.settings.adaptivePace,
      customDialects: appState.customDialects,
      targetWord: _expectedWord,
    );
  }

  Future<void> _initFrontCamera() async {
    try {
      final cameras = await availableCameras();
      if (!mounted) return;
      if (cameras.isEmpty) {
        setState(() {
          _cameraReady = false;
          _cameraUnavailableReason =
              'Kamera tidak tersedia. Gunakan tombol Simulasikan Langkah.';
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
        debugPrint('Boss level image stream skipped: $e');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _cameraReady = false;
        _cameraUnavailableReason =
            'Kamera tidak aktif. Gunakan tombol Simulasikan Langkah.';
      });
    }
  }

  Future<void> _simulateStep() async {
    if (_simulating) return;
    final step = _currentStep;
    if (step == null) return;

    setState(() => _simulating = true);
    try {
      final res = await _service.runInteractivePreviewCheck(
        targetWord: _expectedWord,
        overrideNmm: step.expectedNmm,
      );
      if (!mounted) return;
      setState(() {
        _latestResult = res;
        if (res.evaluation == SignEvaluation.correct) {
          _passedSteps.add(_stepIndex);
        }
      });
    } finally {
      if (mounted) {
        setState(() => _simulating = false);
      }
    }
  }

  void _goToNextStep() {
    if (_stepIndex >= widget.scenario.steps.length - 1) return;
    HapticFeedback.selectionClick();
    setState(() {
      _stepIndex += 1;
      _latestResult = null;
      _handPoints = const [];
    });
    _service.clearBuffer();
    _syncServiceTarget();
  }

  Future<void> _completeBossLevel() async {
    if (_completing) return;
    setState(() => _completing = true);
    final appState = context.read<AppState>();
    if (appState.settings.hapticEnabled) {
      HapticFeedback.mediumImpact();
    }
    await appState.completeLesson(
      widget.scenario.id,
      widget.scenario.xpReward,
    );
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
    final settings = context.watch<AppState>().settings;
    final totalSteps =
        widget.scenario.steps.isEmpty ? 1 : widget.scenario.steps.length;
    final step = _currentStep;
    final expectedWord = _expectedWord;
    final nmm = step?.expectedNmm ?? NmmMarker.neutral;
    final hasNextStep = _stepIndex < totalSteps - 1;
    final stepPassed = _passedSteps.contains(_stepIndex);
    final progressFactor = ((_stepIndex + 1) / totalSteps).clamp(0.0, 1.0);

    final bool showWarning = _latestResult?.evaluation == SignEvaluation.retry;
    final String coachText = _latestResult?.coachFeedback ??
        step?.hint ??
        'Peragakan isyarat ${expectedWord.label}.';

    return Scaffold(
      backgroundColor: p.surface,
      body: SafeArea(
        child: Column(
          children: [
            // Header: Close + Purple Boss Progress Bar + Trophy Pill
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  IsyaraIconButton(
                    icon: Icons.close_rounded,
                    semanticLabel: 'Tutup Roleplay',
                    onPressed: () => Navigator.pop(context),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Semantics(
                      label:
                          'Progres Boss Level langkah ${_stepIndex + 1} dari $totalSteps',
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
                              color: p.beetle,
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: p.surface,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: p.outline, width: 2),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.emoji_events_rounded,
                          color: p.bee,
                          size: 18,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${_stepIndex + 1}/$totalSteps',
                          style: TextStyle(
                            fontFamily: 'Nunito',
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: p.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Scrollable Main Roleplay Content
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // NPC Prompt Bubble Card
                    IsyaraCard(
                      backgroundColor: p.surfaceContainer,
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: p.surface,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: p.outline, width: 2),
                            ),
                            child: Icon(
                              isyaraIconFromKey(widget.scenario.iconKey),
                              color: p.secondary,
                              size: 28,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      widget.scenario.npcRole.toUpperCase(),
                                      style: TextStyle(
                                        fontFamily: 'Nunito',
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.7,
                                        color: p.secondary,
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: p.primaryContainer,
                                        borderRadius:
                                            BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        'Balas: ${expectedWord.label}',
                                        style: TextStyle(
                                          fontFamily: 'Nunito',
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                          color: p.onPrimaryContainer,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '"${step?.npcPrompt ?? widget.scenario.title}"',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Camera Viewport + NMM Context Chip + AR Overlay
                    Container(
                      height: 270,
                      decoration: BoxDecoration(
                        color: p.surfaceContainer,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: p.beetle, width: 4),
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
                            Center(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  20,
                                  54,
                                  20,
                                  54,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.videocam_off_rounded,
                                      size: 40,
                                      color: p.onSurfaceVariant,
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      widget.scenario.locationTag,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontFamily: 'Fredoka',
                                        fontSize: 17,
                                        fontWeight: FontWeight.w700,
                                        color: p.onSurface,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _cameraUnavailableReason ??
                                          'Menyiapkan kamera roleplay...',
                                      textAlign: TextAlign.center,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: 'Nunito',
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: p.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),

                          AnimatedBuilder(
                            animation: _guideController,
                            builder: (context, _) {
                              return CustomPaint(
                                painter: ArTrajectoryPainter(
                                  trajectoryPoints:
                                      expectedWord.trajectoryPoints,
                                  progress: _guideController.value,
                                  palette: p,
                                  highlightWarning: showWarning,
                                ),
                              );
                            },
                          ),

                          if (settings.skeletonOverlay)
                            CustomPaint(
                              painter: SkeletonLandmarkPainter(
                                handPoints: _handPoints,
                                palette: p,
                              ),
                            ),

                          // Top Privacy Badge & NMM Chip
                          Positioned(
                            top: 10,
                            left: 10,
                            right: 10,
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              alignment: WrapAlignment.spaceBetween,
                              children: [
                                const IsyaraPrivacyBadge(),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: p.surface.withValues(alpha: 0.94),
                                    borderRadius: BorderRadius.circular(999),
                                    border:
                                        Border.all(color: p.outline, width: 2),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.sentiment_satisfied_rounded,
                                        size: 16,
                                        color: p.beetle,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        _nmmLabel(nmm),
                                        style: TextStyle(
                                          fontFamily: 'Nunito',
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                          color: p.onSurface,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // AI Corrective Coach Pill
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: showWarning
                            ? p.errorContainer
                            : p.primaryContainer,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: showWarning ? p.error : p.primaryBright,
                          width: 2,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            showWarning
                                ? Icons.error_outline_rounded
                                : Icons.tips_and_updates_rounded,
                            color: showWarning
                                ? p.onErrorContainer
                                : p.onPrimaryContainer,
                            size: 24,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              coachText,
                              style: TextStyle(
                                fontFamily: 'Nunito',
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: showWarning
                                    ? p.onErrorContainer
                                    : p.onPrimaryContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Live Simulation & Step Navigation Controls
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        IsyaraTactileButton(
                          label: _simulating
                              ? 'Memeriksa...'
                              : 'Simulasikan Langkah',
                          icon: Icons.auto_awesome_rounded,
                          backgroundColor: p.secondary,
                          shadowColor: p.secondaryShadow,
                          textColor: p.onSecondary,
                          fullWidth: !hasNextStep || !stepPassed,
                          onPressed: _simulating ? null : _simulateStep,
                        ),
                        if (hasNextStep && stepPassed)
                          IsyaraTactileButton(
                            label: 'Langkah Berikutnya',
                            icon: Icons.skip_next_rounded,
                            backgroundColor: p.beetle,
                            shadowColor: p.outline,
                            textColor: p.onBeetle,
                            fullWidth: true,
                            onPressed: _goToNextStep,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            // Footer Primary CTA
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: IsyaraTactileButton(
                label: _completing
                    ? 'Menyimpan...'
                    : 'Selesaikan Boss Level',
                icon: Icons.emoji_events_rounded,
                fullWidth: true,
                onPressed: _completing ? null : _completeBossLevel,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
