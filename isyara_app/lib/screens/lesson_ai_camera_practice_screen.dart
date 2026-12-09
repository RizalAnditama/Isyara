import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/bisindo_word.dart';
import '../models/recognition_models.dart';
import '../services/sign_recognition_service.dart';
import '../state/app_state.dart';
import '../theme/isyara_theme.dart';
import '../widgets/ar_trajectory_painter.dart';
import '../widgets/isyara_camera_viewport.dart';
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
  late SignRecognitionService _service;
  late AnimationController _guideController;
  late List<PracticePromptItem> _queue;
  int _queueIndex = 0;

  CameraController? _cameraController;
  bool _cameraReady = false;
  bool _isStreaming = false;
  bool _showSkeleton = true;
  bool _isCompleting = false;

  List<List<HandLandmark3D>> _hands3D = const [];
  List<String> _handedness = const [];
  List<Offset> _pose2D = const [];
  double? _frameAspectRatio;
  SignRecognitionResult? _latestResult;
  PracticeFeedback? _feedback;
  DateTime? _lastErrorHapticAt;

  StreamSubscription<LandmarkFrame>? _landmarkSub;
  StreamSubscription<SignRecognitionResult>? _resultSub;
  StreamSubscription<PracticeFeedback>? _feedbackSub;

  PracticePromptItem get _currentPrompt => _queue[_queueIndex];

  @override
  void initState() {
    super.initState();

    _guideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2100),
    )..repeat();

    final appState = context.read<AppState>();
    _showSkeleton = appState.settings.skeletonOverlay;
    _queue = appState.buildPracticeSessionQueue(widget.word);

    _service = context.read<SignRecognitionService>();
    _service.updateConfig(
      adaptivePace: appState.settings.adaptivePace,
      customDialects: appState.customDialects,
      targetWord: _currentPrompt.word,
      swapHandedness: appState.settings.swapHandedness,
    );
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
      } else if (hapticEnabled && result.evaluation == SignEvaluation.retry) {
        final now = DateTime.now();
        final shouldPulse = _lastErrorHapticAt == null ||
            now.difference(_lastErrorHapticAt!).inMilliseconds >= 1800;
        if (shouldPulse) {
          _lastErrorHapticAt = now;
          HapticFeedback.heavyImpact();
        }
      }
      setState(() {
        _latestResult = result;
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
        debugPrint('Camera image stream skipped: $e');
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _cameraReady = false);
    }
  }

  Future<void> _completeAndContinue() async {
    if (_isCompleting) return;
    final appState = context.read<AppState>();
    if (_queueIndex + 1 < _queue.length) {
      if (appState.settings.hapticEnabled) {
        HapticFeedback.selectionClick();
      }
      setState(() {
        _queueIndex += 1;
        _latestResult = null;
        _feedback = null;
        _hands3D = const [];
        _handedness = const [];
        _pose2D = const [];
      });
      _service.clearBuffer();
      _service.updateConfig(
        adaptivePace: appState.settings.adaptivePace,
        customDialects: appState.customDialects,
        targetWord: _currentPrompt.word,
        swapHandedness: appState.settings.swapHandedness,
      );
      return;
    }

    setState(() => _isCompleting = true);
    if (appState.settings.hapticEnabled) {
      HapticFeedback.mediumImpact();
    }
    await appState.completeLesson(widget.word.id, widget.word.xpReward);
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
    final eval = _latestResult?.evaluation;
    final canContinue = eval == SignEvaluation.correct || !_cameraReady;
    final item = _currentPrompt;
    final currentWord = item.word;

    final Color viewportBorderColor = switch (eval) {
      SignEvaluation.correct => p.primaryBright,
      SignEvaluation.almost => p.bee,
      SignEvaluation.retry => p.error,
      null => p.primary,
    };

    final double progressFactor = ((_queueIndex +
                (eval == SignEvaluation.correct ? 1.0 : 0.35)) /
            _queue.length)
        .clamp(0.05, 1.0);

    return Scaffold(
      backgroundColor: p.surface,
      body: SafeArea(
        child: Column(
          children: [
            // Header: Back + Chunky Progress Bar + Skeleton Toggle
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
                                  color:
                                      p.primaryHighlight.withValues(alpha: 0.75),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${_queueIndex + 1}/${_queue.length}',
                    style: TextStyle(
                      fontFamily: 'Nunito',
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: p.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 10),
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

            // Target Prompt + Quick Tutorial Sheet Button
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: Row(
                children: [
                  Expanded(
                    child: RichText(
                      text: TextSpan(
                        style: Theme.of(context).textTheme.headlineSmall,
                        children: [
                          TextSpan(
                            text: item.isReview
                                ? 'Ulasan: '
                                : 'Tunjukkan: ',
                          ),
                          TextSpan(
                            text: currentWord.label,
                            style: TextStyle(color: p.primary),
                          ),
                          if (!item.isReview)
                            TextSpan(
                              text:
                                  ' (${item.attemptNumber}/${item.totalAttempts})',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: p.onSurfaceVariant,
                              ),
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
                      showSignTutorialSheet(context, currentWord);
                    },
                  ),
                ],
              ),
            ),

            // Unobstructed Camera Viewport + 3D Hands + Accessible Dual-Hand Path Guide
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: IsyaraCameraViewport(
                  controller: _cameraController,
                  isReady: _cameraReady,
                  borderColor: viewportBorderColor,
                  borderWidth: 4,
                  hands3D: _hands3D,
                  handedness: _handedness,
                  pose2D: _pose2D,
                  frameAspectRatio: _frameAspectRatio,
                  showSkeleton: _showSkeleton,
                  ghostGuideOverlay: (_showSkeleton && eval != SignEvaluation.correct)
                      ? IgnorePointer(
                          child: AnimatedBuilder(
                            animation: _guideController,
                            builder: (context, _) {
                              return CustomPaint(
                                painter: ArTrajectoryPainter(
                                  trajectoryPoints:
                                      currentWord.trajectoryPoints,
                                  secondaryTrajectoryPoints:
                                      currentWord.secondaryTrajectoryPoints,
                                  progress: _guideController.value,
                                  palette: p,
                                  highlightWarning:
                                      eval == SignEvaluation.retry,
                                  curved: currentWord.curvedTrajectory,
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
            const SizedBox(height: 12),

            // Clean Stitch Footer
            _PracticeFooter(
              result: _latestResult,
              feedback: _feedback,
              xpReward: widget.word.xpReward,
              isCompleting: _isCompleting,
              onContinue: canContinue && !_isCompleting
                  ? _completeAndContinue
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _PracticeFooter extends StatelessWidget {
  final SignRecognitionResult? result;
  final PracticeFeedback? feedback;
  final int xpReward;
  final bool isCompleting;
  final VoidCallback? onContinue;

  const _PracticeFooter({
    required this.result,
    required this.feedback,
    required this.xpReward,
    required this.isCompleting,
    required this.onContinue,
  });

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final eval = result?.evaluation;
    final isSuccess = eval == SignEvaluation.correct;

    final Color bg = switch (eval) {
      SignEvaluation.correct => p.primaryContainer,
      SignEvaluation.retry => p.errorContainer,
      _ => p.surface,
    };
    final Color border = switch (eval) {
      SignEvaluation.correct => p.primaryBright,
      SignEvaluation.almost => p.bee,
      SignEvaluation.retry => p.error,
      null => p.outline,
    };
    final Color fg = switch (eval) {
      SignEvaluation.correct => p.onPrimaryContainer,
      SignEvaluation.retry => p.onErrorContainer,
      _ => p.onSurface,
    };
    final IconData icon = switch (eval) {
      SignEvaluation.correct => Icons.check_circle_rounded,
      SignEvaluation.almost => Icons.adjust_rounded,
      SignEvaluation.retry => Icons.error_outline_rounded,
      null => Icons.pan_tool_alt_rounded,
    };
    final String title = switch (eval) {
      SignEvaluation.correct => 'Benar!',
      SignEvaluation.almost => 'Hampir',
      SignEvaluation.retry => 'Coba Lagi',
      null => 'Peragakan gerakan',
    };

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
            children: [
              Icon(icon, color: fg, size: 28),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!isSuccess && feedback != null) ...[
                      Row(
                        children: [
                          Text(
                            'Akurasi ${feedback!.accuracyPercent}%',
                            style: TextStyle(
                              fontFamily: 'Nunito',
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                              color: feedback!.accuracyPercent >= 65
                                  ? p.primary
                                  : (eval == SignEvaluation.retry
                                      ? p.error
                                      : p.secondary),
                            ),
                          ),
                          if (feedback!.expressionLabel.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                '• ${feedback!.expressionLabel}',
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
                      if (eval != SignEvaluation.correct) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Wrap(
                            spacing: 10,
                            runSpacing: 4,
                            children: [
                              _GateStatusItem(
                                label: 'Tangan',
                                ok: feedback!.handCountOk,
                              ),
                              _GateStatusItem(
                                label: 'Jari',
                                ok: feedback!.handshapeOk,
                              ),
                              _GateStatusItem(
                                label: 'Posisi',
                                ok: feedback!.zoneOk,
                              ),
                              _GateStatusItem(
                                label: 'Jalur',
                                ok: feedback!.trajectoryOk,
                              ),
                            ],
                          ),
                        ),
                      ],
                      Text(
                        eval == SignEvaluation.retry
                            ? 'Belum tepat — ${feedback!.diagnosticHint}'
                            : feedback!.diagnosticHint,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Nunito',
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: eval == SignEvaluation.retry
                              ? p.error
                              : p.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 4),
                    ],
                    Text(
                      title,
                      style: TextStyle(
                        fontFamily: 'Fredoka',
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: fg,
                      ),
                    ),
                    if (isSuccess && result != null)
                      Text(
                        '${result!.confidencePercent}%',
                        style: TextStyle(
                          fontFamily: 'Nunito',
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [FontFeature.tabularFigures()],
                          color: fg,
                        ),
                      ),
                  ],
                ),
              ),
              if (isSuccess)
                Text(
                  '+$xpReward XP',
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: fg,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          IsyaraTactileButton(
            label: isCompleting ? 'Menyimpan...' : 'Lanjutkan',
            fullWidth: true,
            onPressed: onContinue,
          ),
        ],
      ),
    );
  }
}

class _GateStatusItem extends StatelessWidget {
  final String label;
  final bool ok;

  const _GateStatusItem({required this.label, required this.ok});

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final color = ok ? p.primary : p.error;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          ok ? Icons.check_circle_rounded : Icons.cancel_rounded,
          size: 14,
          color: color,
        ),
        const SizedBox(width: 3),
        Text(
          label,
          style: TextStyle(
            fontFamily: 'Nunito',
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
      ],
    );
  }
}
