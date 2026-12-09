import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/recognition_models.dart';
import '../services/screen_wakelock_service.dart';
import '../services/sign_recognition_service.dart';
import '../state/app_state.dart';
import '../theme/isyara_theme.dart';
import '../widgets/isyara_camera_viewport.dart';
import '../widgets/isyara_components.dart';

/// Mandatory first-time (and re-triggerable from Settings) camera check where user
/// raises both hands and confirms Right (R) vs Left (L) detection parity.
class CameraCalibrationScreen extends StatefulWidget {
  final bool fromSettings;

  const CameraCalibrationScreen({
    super.key,
    this.fromSettings = false,
  });

  @override
  State<CameraCalibrationScreen> createState() =>
      _CameraCalibrationScreenState();
}

class _CameraCalibrationScreenState extends State<CameraCalibrationScreen> {
  late SignRecognitionService _service;
  CameraController? _cameraController;
  bool _cameraReady = false;
  bool _isStreaming = false;
  bool _swapHandedness = false;
  bool _saving = false;
  bool _wakelockHeld = false;

  List<List<HandLandmark3D>> _hands3D = const [];
  List<String> _handedness = const [];
  List<Offset> _pose2D = const [];
  double? _frameAspectRatio;

  StreamSubscription<LandmarkFrame>? _landmarkSub;

  @override
  void initState() {
    super.initState();
    final appState = context.read<AppState>();
    _swapHandedness = appState.settings.swapHandedness;

    _service = context.read<SignRecognitionService>();
    _service.updateConfig(
      adaptivePace: appState.settings.adaptivePace,
      customDialects: appState.customDialects,
      targetWord: null,
      swapHandedness: _swapHandedness,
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
      if (!_wakelockHeld) {
        _wakelockHeld = true;
        unawaited(ScreenWakelockService.acquireCameraWakelock());
      }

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
        debugPrint('Calibration camera stream skipped: $e');
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _cameraReady = false);
    }
  }

  Future<void> _toggleSwapHandedness() async {
    HapticFeedback.selectionClick();
    final nextSwap = !_swapHandedness;
    setState(() {
      _swapHandedness = nextSwap;
      _hands3D = const [];
      _handedness = const [];
    });
    final appState = context.read<AppState>();
    _service.updateConfig(
      adaptivePace: appState.settings.adaptivePace,
      customDialects: appState.customDialects,
      targetWord: null,
      swapHandedness: nextSwap,
    );
    await appState.updateSettings(
      appState.settings.copyWith(swapHandedness: nextSwap),
    );
  }

  Future<void> _confirmAndContinue() async {
    if (_saving) return;
    setState(() => _saving = true);
    HapticFeedback.mediumImpact();
    final appState = context.read<AppState>();
    await appState.updateSettings(
      appState.settings.copyWith(
        cameraCalibrated: true,
        swapHandedness: _swapHandedness,
      ),
    );
    if (!mounted) return;
    if (widget.fromSettings && Navigator.canPop(context)) {
      Navigator.pop(context);
    } else {
      Navigator.pushNamedAndRemoveUntil(context, '/', (_) => false);
    }
  }

  @override
  void dispose() {
    if (_wakelockHeld) {
      _wakelockHeld = false;
      unawaited(ScreenWakelockService.releaseCameraWakelock());
    }
    _landmarkSub?.cancel();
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
    final hasRight = _handedness.contains('Right');
    final hasLeft = _handedness.contains('Left');
    final bothDetected = hasRight && hasLeft;

    final String statusText;
    if (bothDetected) {
      statusText = 'Kanan (R) & Kiri (L) terdeteksi. Pastikan tidak tertukar.';
    } else if (_hands3D.isNotEmpty) {
      final sideLabel = hasRight ? 'Kanan (R)' : 'Kiri (L)';
      statusText = 'Terdeteksi $sideLabel. Angkat kedua tangan sekaligus.';
    } else {
      statusText = 'Angkat kedua tangan di depan kamera';
    }

    return Scaffold(
      backgroundColor: p.surface,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  if (widget.fromSettings) ...[
                    IsyaraIconButton(
                      icon: Icons.arrow_back_rounded,
                      semanticLabel: 'Kembali',
                      onPressed: () => Navigator.pop(context),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Text(
                      'Cek Kamera Kanan & Kiri',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ),
                ],
              ),
            ),

            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
              child: Row(
                children: [
                  _HandStatusDot(
                    label: 'R = Kanan',
                    color: p.primary,
                    active: hasRight,
                  ),
                  const SizedBox(width: 12),
                  _HandStatusDot(
                    label: 'L = Kiri',
                    color: p.secondary,
                    active: hasLeft,
                  ),
                ],
              ),
            ),

            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: IsyaraCameraViewport(
                  controller: _cameraController,
                  isReady: _cameraReady,
                  borderColor: bothDetected ? p.primaryBright : p.secondary,
                  borderWidth: 4,
                  hands3D: _hands3D,
                  handedness: _handedness,
                  pose2D: _pose2D,
                  frameAspectRatio: _frameAspectRatio,
                  showSkeleton: true,
                ),
              ),
            ),

            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    statusText,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: bothDetected ? p.primary : p.onSurfaceVariant,
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  const SizedBox(height: 12),
                  IsyaraTactileButton(
                    label: _swapHandedness
                        ? 'Tukar Kanan & Kiri (Ditukar)'
                        : 'Tukar Kanan & Kiri',
                    icon: Icons.swap_horiz_rounded,
                    backgroundColor: p.surface,
                    shadowColor: p.outline,
                    textColor: p.onSurface,
                    borderColor: _swapHandedness ? p.secondary : p.outline,
                    fullWidth: true,
                    onPressed: _toggleSwapHandedness,
                  ),
                  const SizedBox(height: 10),
                  IsyaraTactileButton(
                    label: _saving ? 'Menyimpan...' : 'Sudah Benar, Lanjutkan',
                    icon: Icons.check_circle_rounded,
                    fullWidth: true,
                    onPressed: _saving ? null : _confirmAndContinue,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HandStatusDot extends StatelessWidget {
  final String label;
  final Color color;
  final bool active;

  const _HandStatusDot({
    required this.label,
    required this.color,
    required this.active,
  });

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: active ? color : p.outline,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            fontFamily: 'Nunito',
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: active ? p.onSurface : p.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
