import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/bisindo_word.dart';
import '../models/recognition_models.dart';
import '../services/screen_wakelock_service.dart';
import '../services/sign_recognition_service.dart';
import '../state/app_state.dart';
import '../theme/isyara_theme.dart';
import '../widgets/ar_trajectory_painter.dart';
import '../widgets/human_sign_video_player.dart';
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
  bool _wakelockHeld = false;
  bool _showSkeleton = true;
  bool _isCompleting = false;
  bool _showingInlineTutorial = false;
  double _tutorialSpeed = 1.0;
  bool _tutorialPlaying = true;
  DateTime _promptStartedAt = DateTime.now();

  SignRecognitionResult? _latestResult;
  PracticeFeedback? _feedback;
  DateTime? _lastErrorHapticAt;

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
    _showingInlineTutorial = !appState.hasSeenTutorial(_currentPrompt.word.id);
    _promptStartedAt = DateTime.now();

    _service = context.read<SignRecognitionService>();
    _acquireWakelock();
    _service.updateConfig(
      adaptivePace: appState.settings.adaptivePace,
      customDialects: appState.customDialects,
      targetWord: _currentPrompt.word,
      swapHandedness: appState.settings.swapHandedness,
    );
    _service.clearBuffer();
    _service.init();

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

    if (!_showingInlineTutorial) {
      _initFrontCamera();
    }
  }

  Future<void> _initFrontCamera() async {
    if (_cameraController != null || _showingInlineTutorial) return;
    try {
      final cameras = await availableCameras();
      if (!mounted || _showingInlineTutorial) return;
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
      if (!mounted || _showingInlineTutorial) {
        await controller.dispose();
        return;
      }

      _cameraController = controller;
      setState(() => _cameraReady = true);
      _acquireWakelock();
      await _startImageStream(controller, front.sensorOrientation,
          front.lensDirection == CameraLensDirection.front);
    } catch (_) {
      if (!mounted) return;
      setState(() => _cameraReady = false);
    }
  }

  Future<void> _startImageStream(
    CameraController controller,
    int sensorOrientation,
    bool isFront,
  ) async {
    if (_isStreaming || _showingInlineTutorial) return;
    try {
      await controller.startImageStream((image) {
        _service.processCameraImage(
          image,
          sensorOrientation,
          isFrontCamera: isFront,
        );
      });
      _isStreaming = true;
    } catch (e) {
      debugPrint('Camera image stream skipped: $e');
    }
  }

  void _acquireWakelock() {
    if (_wakelockHeld) return;
    _wakelockHeld = true;
    unawaited(ScreenWakelockService.acquireCameraWakelock());
  }

  void _releaseWakelock() {
    if (!_wakelockHeld) return;
    _wakelockHeld = false;
    unawaited(ScreenWakelockService.releaseCameraWakelock());
  }

  Future<void> _pauseStreamForTutorial() async {
    final controller = _cameraController;
    if (controller != null && _isStreaming) {
      try {
        await controller.stopImageStream();
      } catch (_) {}
      _isStreaming = false;
    }
  }

  Future<void> _finishInlineTutorial() async {
    final appState = context.read<AppState>();
    await appState.markTutorialSeen(_currentPrompt.word.id);
    if (!mounted) return;
    setState(() {
      _showingInlineTutorial = false;
      _promptStartedAt = DateTime.now();
      _latestResult = null;
      _feedback = null;
    });
    _service.clearBuffer();
    if (_cameraController == null) {
      unawaited(_initFrontCamera());
    } else {
      _acquireWakelock();
      final cam = _cameraController!.description;
      unawaited(_startImageStream(
        _cameraController!,
        cam.sensorOrientation,
        cam.lensDirection == CameraLensDirection.front,
      ));
    }
  }

  Future<void> _completeAndContinue() async {
    if (_isCompleting) return;
    final appState = context.read<AppState>();
    final elapsedMs =
        DateTime.now().difference(_promptStartedAt).inMilliseconds;
    unawaited(appState.recordAbPracticeResult(
      variant: appState.settings.demoVariant,
      durationMs: elapsedMs,
    ));

    if (_queueIndex + 1 < _queue.length) {
      if (appState.settings.hapticEnabled) {
        HapticFeedback.selectionClick();
      }
      final nextIndex = _queueIndex + 1;
      final nextWord = _queue[nextIndex].word;
      final needTutorial = !appState.hasSeenTutorial(nextWord.id);
      if (needTutorial) {
        await _pauseStreamForTutorial();
      }
      if (!mounted) return;
      setState(() {
        _queueIndex = nextIndex;
        _showingInlineTutorial = needTutorial;
        _promptStartedAt = DateTime.now();
        _latestResult = null;
        _feedback = null;
      });
      _service.clearBuffer();
      _service.updateConfig(
        adaptivePace: appState.settings.adaptivePace,
        customDialects: appState.customDialects,
        targetWord: nextWord,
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
    _releaseWakelock();
    _guideController.dispose();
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

            // Either Just-in-Time Single-Word Tutorial OR Live Camera Practice
            if (_showingInlineTutorial) ...[
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'KOSAKATA BARU',
                        style: TextStyle(
                          fontFamily: 'Nunito',
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                          color: p.secondary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        currentWord.label,
                        style: Theme.of(context).textTheme.displaySmall,
                      ),
                      const SizedBox(height: 12),
                      Builder(
                        builder: (context) {
                          final appState = context.watch<AppState>();
                          final demoVariant = appState.settings.demoVariant;
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              IsyaraAbDemoToggle(
                                variant: demoVariant,
                                onChanged: (next) => appState.updateSettings(
                                  appState.settings.copyWith(demoVariant: next),
                                ),
                              ),
                              const SizedBox(height: 12),
                              IsyaraCard(
                                padding: const EdgeInsets.all(12),
                                child: demoVariant == 'human_video'
                                    ? HumanSignVideoPlayer(
                                        word: currentWord,
                                        height: 230,
                                        speed: _tutorialSpeed,
                                        loop: true,
                                      )
                                    : Column(
                                        children: [
                                          IsyaraSignIllustration(
                                            key: ValueKey('inline_${currentWord.id}'),
                                            word: currentWord,
                                            speed: _tutorialSpeed,
                                            isPlaying: _tutorialPlaying,
                                            loop: true,
                                            height: 230,
                                          ),
                                          const SizedBox(height: 8),
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            children: [
                                              Wrap(
                                                spacing: 8,
                                                children: [
                                                  for (final spd in [0.5, 1.0])
                                                    ChoiceChip(
                                                      label: Text('${spd.toStringAsFixed(1)}x'),
                                                      selected: _tutorialSpeed == spd,
                                                      onSelected: (_) => setState(
                                                        () => _tutorialSpeed = spd,
                                                      ),
                                                    ),
                                                ],
                                              ),
                                              IsyaraIconButton(
                                                icon: _tutorialPlaying
                                                    ? Icons.pause_rounded
                                                    : Icons.play_arrow_rounded,
                                                semanticLabel: _tutorialPlaying
                                                    ? 'Jeda'
                                                    : 'Putar',
                                                onPressed: () => setState(
                                                  () => _tutorialPlaying =
                                                      !_tutorialPlaying,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                              ),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 14),
                      SignStepsCard(word: currentWord),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: IsyaraTactileButton(
                  label: 'Praktikkan Sekarang',
                  icon: Icons.videocam_rounded,
                  fullWidth: true,
                  onPressed: _finishInlineTutorial,
                ),
              ),
            ] else ...[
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
                    landmarkListenable: _service.latestFrameNotifier,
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
                            ? 'Belum tepat: ${feedback!.diagnosticHint}'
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
                        fontFamilyFallback: const ['Nunito'],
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
