import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/bisindo_curriculum.dart';
import '../models/bisindo_word.dart';
import '../models/recognition_models.dart';
import '../services/sign_recognition_service.dart';
import '../state/app_state.dart';
import '../theme/isyara_theme.dart';
import '../widgets/ar_trajectory_painter.dart';
import '../widgets/isyara_camera_viewport.dart';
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

class _BossLevelAiRoleplayScreenState
    extends State<BossLevelAiRoleplayScreen>
    with SingleTickerProviderStateMixin {
  late SignRecognitionService _service;
  late AnimationController _guideController;

  CameraController? _cameraController;
  bool _cameraReady = false;
  bool _isStreaming = false;

  int _stepIndex = 0;
  bool _completing = false;
  final Set<int> _passedSteps = {};

  List<List<HandLandmark3D>> _hands3D = const [];
  List<String> _handedness = const [];
  List<Offset> _pose2D = const [];
  double? _frameAspectRatio;
  SignRecognitionResult? _latestResult;
  PracticeFeedback? _feedback;

  StreamSubscription<LandmarkFrame>? _landmarkSub;
  StreamSubscription<SignRecognitionResult>? _resultSub;
  StreamSubscription<PracticeFeedback>? _feedbackSub;

  RoleplayStep? get _currentStep {
    if (widget.scenario.steps.isEmpty) return null;
    return widget.scenario
        .steps[_stepIndex.clamp(0, widget.scenario.steps.length - 1)];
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
      duration: const Duration(milliseconds: 2100),
    )..repeat();

    _service = context.read<SignRecognitionService>();
    _syncServiceTarget();
    _service.clearBuffer();
    _service.init();

    _landmarkSub = _service.landmarkStream.listen((frame) {
      if (!mounted) return;
      setState(() {
        _hands3D = frame.hands3D;
        _handedness = frame.handedness;
        _pose2D = frame.pose2D;
        _frameAspectRatio = frame.frameAspectRatio;
      });
    });

    _resultSub = _service.resultStream.listen((result) {
      if (!mounted) return;
      final hapticEnabled = context.read<AppState>().settings.hapticEnabled;
      if (hapticEnabled && result.evaluation == SignEvaluation.correct) {
        HapticFeedback.mediumImpact();
      }
      setState(() {
        _latestResult = result;
        if (result.evaluation == SignEvaluation.correct) {
          _passedSteps.add(_stepIndex);
        }
      });
    });

    _feedbackSub = _service.feedbackStream.listen((feedback) {
      if (!mounted) return;
      setState(() {
        _feedback = feedback;
      });
    });

    _initFrontCamera();
  }

  void _syncServiceTarget() {
    final appState = context.read<AppState>();
    _service.updateConfig(
      adaptivePace: appState.settings.adaptivePace,
      customDialects: appState.customDialects,
      targetWord: _expectedWord,
      swapHandedness: appState.settings.swapHandedness,
    );
  }

  Future<void> _initFrontCamera() async {
    try {
      final cameras = await availableCameras();
      if (!mounted) return;
      if (cameras.isEmpty) {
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

      try {
        await controller.startImageStream((image) {
          _service.processCameraImage(
            image,
            front.sensorOrientation,
            isFrontCamera: front.lensDirection == CameraLensDirection.front,
          );
        });
        _isStreaming = true;
      } catch (e) {
        debugPrint('Boss level image stream skipped: $e');
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _cameraReady = false);
    }
  }

  void _goToNextStep() {
    if (_stepIndex >= widget.scenario.steps.length - 1) return;
    HapticFeedback.selectionClick();
    setState(() {
      _stepIndex += 1;
      _latestResult = null;
      _feedback = null;
      _hands3D = const [];
      _handedness = const [];
      _pose2D = const [];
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
    _guideController.dispose();
    _landmarkSub?.cancel();
    _resultSub?.cancel();
    _feedbackSub?.cancel();
    _service.clearBuffer();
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

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final settings = context.watch<AppState>().settings;
    final totalSteps =
        widget.scenario.steps.isEmpty ? 1 : widget.scenario.steps.length;
    final step = _currentStep;
    final expectedWord = _expectedWord;
    final hasNextStep = _stepIndex < totalSteps - 1;
    final stepPassed = _passedSteps.contains(_stepIndex);
    final canAdvance = stepPassed || !_cameraReady;
    final progressFactor = ((_stepIndex + 1) / totalSteps).clamp(0.0, 1.0);

    return Scaffold(
      backgroundColor: p.surface,
      body: SafeArea(
        child: Column(
          children: [
            // Header: Close + Purple Boss Progress Bar + Trophy Counter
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
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.emoji_events_rounded,
                        color: p.bee,
                        size: 22,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${_stepIndex + 1}/$totalSteps',
                        style: TextStyle(
                          fontFamily: 'Nunito',
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [FontFeature.tabularFigures()],
                          color: p.onSurface,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // NPC Prompt Card
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: IsyaraCard(
                backgroundColor: p.surfaceContainer,
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Icon(
                      isyaraIconFromKey(widget.scenario.iconKey),
                      color: p.secondary,
                      size: 30,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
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
                          const SizedBox(height: 2),
                          Text(
                            '"${step?.npcPrompt ?? widget.scenario.title}"',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Target Prompt + Quick Tutorial Sheet Button
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Row(
                children: [
                  Expanded(
                    child: RichText(
                      text: TextSpan(
                        style: Theme.of(context).textTheme.titleMedium,
                        children: [
                          const TextSpan(text: 'Jawab: '),
                          TextSpan(
                            text: expectedWord.label,
                            style: TextStyle(color: p.primary),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IsyaraIconButton(
                    icon: Icons.ondemand_video_rounded,
                    semanticLabel: 'Lihat Tutorial Gerakan',
                    backgroundColor: p.surface,
                    iconColor: p.secondary,
                    borderColor: p.secondary,
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      showSignTutorialSheet(context, expectedWord);
                    },
                  ),
                ],
              ),
            ),

            // Unobstructed Camera Viewport + 3D Hands + Dual-Hand Path Guide
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: IsyaraCameraViewport(
                  controller: _cameraController,
                  isReady: _cameraReady,
                  borderColor: stepPassed ? p.primaryBright : p.beetle,
                  borderWidth: 4,
                  hands3D: _hands3D,
                  handedness: _handedness,
                  pose2D: _pose2D,
                  frameAspectRatio: _frameAspectRatio,
                  showSkeleton: settings.skeletonOverlay,
                  ghostGuideOverlay: (settings.skeletonOverlay && !stepPassed)
                      ? IgnorePointer(
                          child: AnimatedBuilder(
                            animation: _guideController,
                            builder: (context, _) {
                              return CustomPaint(
                                painter: ArTrajectoryPainter(
                                  trajectoryPoints:
                                      expectedWord.trajectoryPoints,
                                  secondaryTrajectoryPoints:
                                      expectedWord.secondaryTrajectoryPoints,
                                  progress: _guideController.value,
                                  palette: p,
                                  highlightWarning: _latestResult?.evaluation ==
                                      SignEvaluation.retry,
                                  curved: expectedWord.curvedTrajectory,
                                ),
                                child: const SizedBox.expand(),
                              );
                            },
                          ),
                        )
                      : null,
                ),
              ),
            ),

            if (!stepPassed && _feedback != null) ...[
              Builder(
                builder: (context) {
                  final isRetry =
                      _latestResult?.evaluation == SignEvaluation.retry;
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              'Akurasi ${_feedback!.accuracyPercent}%',
                              style: TextStyle(
                                fontFamily: 'Nunito',
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                                color: _feedback!.accuracyPercent >= 65
                                    ? p.primary
                                    : (isRetry ? p.error : p.secondary),
                              ),
                            ),
                            if (_feedback!.expressionLabel.isNotEmpty) ...[
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  '• ${_feedback!.expressionLabel}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: 'Nunito',
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: p.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isRetry
                              ? 'Belum tepat — ${_feedback!.diagnosticHint}'
                              : _feedback!.diagnosticHint,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Nunito',
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: isRetry ? p.error : p.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],

            if (stepPassed)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: p.primaryContainer,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: p.primaryBright, width: 2),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.check_circle_rounded,
                        color: p.onPrimaryContainer,
                        size: 22,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Benar: ${expectedWord.label}',
                          style: TextStyle(
                            fontFamily: 'Nunito',
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: p.onPrimaryContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            // Footer Primary CTA
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: hasNextStep
                  ? IsyaraTactileButton(
                      label: 'Langkah Berikutnya',
                      icon: Icons.arrow_forward_rounded,
                      fullWidth: true,
                      onPressed: canAdvance ? _goToNextStep : null,
                    )
                  : IsyaraTactileButton(
                      label: _completing
                          ? 'Menyimpan...'
                          : 'Selesaikan Boss Level',
                      icon: Icons.emoji_events_rounded,
                      fullWidth: true,
                      onPressed:
                          canAdvance && !_completing ? _completeBossLevel : null,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
