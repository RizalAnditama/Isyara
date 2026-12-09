import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../models/recognition_models.dart';
import '../theme/isyara_theme.dart';
import 'hand_3d_painter.dart';

/// Shared unobstructed camera viewport that stacks `CameraPreview` and
/// `Hand3DMeshPainter` inside the exact same sized aspect box before
/// `FittedBox(fit: BoxFit.cover)` crops to the card dimensions.
class IsyaraCameraViewport extends StatelessWidget {
  final CameraController? controller;
  final bool isReady;
  final double? height;
  final Color? borderColor;
  final double borderWidth;
  final double borderRadius;
  final List<List<HandLandmark3D>> hands3D;
  final List<List<Offset>> hands2D;
  final List<String> handedness;
  final List<Offset> pose2D;
  final double? frameAspectRatio;
  final ValueListenable<LandmarkFrame?>? landmarkListenable;
  final bool showSkeleton;
  final Widget? ghostGuideOverlay;

  const IsyaraCameraViewport({
    super.key,
    required this.controller,
    required this.isReady,
    this.height,
    this.borderColor,
    this.borderWidth = 3,
    this.borderRadius = 20,
    this.hands3D = const [],
    this.hands2D = const [],
    this.handedness = const [],
    this.pose2D = const [],
    this.frameAspectRatio,
    this.landmarkListenable,
    this.showSkeleton = true,
    this.ghostGuideOverlay,
  });

  List<List<HandLandmark3D>> _resolveHands([LandmarkFrame? liveFrame]) {
    if (liveFrame != null && liveFrame.hands3D.isNotEmpty) {
      return liveFrame.hands3D;
    }
    if (hands3D.isNotEmpty) return hands3D;
    if (hands2D.isEmpty) return const [];
    return hands2D
        .map(
          (hand) => hand
              .map((o) => HandLandmark3D(o.dx, o.dy, 0.0))
              .toList(growable: false),
        )
        .toList(growable: false);
  }

  Widget _buildHandPaintLayer(
    IsyaraPalette p, {
    double? fallbackAspect,
  }) {
    final listenable = landmarkListenable;
    if (listenable != null) {
      return RepaintBoundary(
        child: ValueListenableBuilder<LandmarkFrame?>(
          valueListenable: listenable,
          builder: (context, frame, _) {
            return SizedBox.expand(
              child: CustomPaint(
                painter: Hand3DMeshPainter(
                  hands: frame?.hands3D ?? const [],
                  handedness: frame?.handedness ?? const [],
                  pose2D: frame?.pose2D ?? const [],
                  frameAspectRatio: frame?.frameAspectRatio ?? fallbackAspect,
                  opacity: 0.78,
                  isGhostGuide: false,
                  palette: p,
                ),
              ),
            );
          },
        ),
      );
    }

    final resolvedHands = _resolveHands();
    return RepaintBoundary(
      child: SizedBox.expand(
        child: CustomPaint(
          painter: Hand3DMeshPainter(
            hands: resolvedHands,
            handedness: handedness,
            pose2D: pose2D,
            frameAspectRatio: frameAspectRatio ?? fallbackAspect,
            opacity: 0.78,
            isGhostGuide: false,
            palette: p,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final ctrl = controller;
    final ready =
        isReady && ctrl != null && ctrl.value.isInitialized && ctrl.value.previewSize != null;
    final resolvedHands = _resolveHands();

    Widget content;
    if (ready) {
      final ps = ctrl.value.previewSize!;
      final previewW = math.min(ps.width, ps.height);
      final previewH = math.max(ps.width, ps.height);

      content = Stack(
        fit: StackFit.expand,
        children: [
          FittedBox(
            fit: BoxFit.cover,
            clipBehavior: Clip.hardEdge,
            child: SizedBox(
              width: previewW,
              height: previewH,
              child: CameraPreview(ctrl),
            ),
          ),
          if (showSkeleton)
            Positioned.fill(
              child: IgnorePointer(
                child: _buildHandPaintLayer(
                  p,
                  fallbackAspect: previewH > 0 ? previewW / previewH : null,
                ),
              ),
            ),
          if (ghostGuideOverlay != null) IgnorePointer(child: ghostGuideOverlay!),
        ],
      );
    } else {
      content = Stack(
        fit: StackFit.expand,
        children: [
          Center(
            child: Icon(
              Icons.videocam_rounded,
              size: 48,
              color: p.disabled,
            ),
          ),
          if (showSkeleton && (landmarkListenable != null || resolvedHands.isNotEmpty))
            IgnorePointer(child: _buildHandPaintLayer(p)),
          if (ghostGuideOverlay != null) IgnorePointer(child: ghostGuideOverlay!),
        ],
      );
    }

    final innerRadius = math.max(0.0, borderRadius - borderWidth);
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: p.surfaceContainer,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color: borderColor ?? p.outline,
          width: borderWidth,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(innerRadius),
        child: content,
      ),
    );
  }
}
