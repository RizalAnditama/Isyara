import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/isyara_theme.dart';
import 'ar_trajectory_painter.dart';

/// Shared unobstructed camera viewport that stacks `CameraPreview` and
/// `SkeletonLandmarkPainter` inside the exact same sized aspect box before
/// `FittedBox(fit: BoxFit.cover)` crops to the card dimensions.
class IsyaraCameraViewport extends StatelessWidget {
  final CameraController? controller;
  final bool isReady;
  final double? height;
  final Color? borderColor;
  final double borderWidth;
  final double borderRadius;
  final List<List<Offset>> hands2D;
  final double? frameAspectRatio;
  final bool showSkeleton;
  final Widget? trajectoryOverlay;

  const IsyaraCameraViewport({
    super.key,
    required this.controller,
    required this.isReady,
    this.height,
    this.borderColor,
    this.borderWidth = 3,
    this.borderRadius = 20,
    this.hands2D = const [],
    this.frameAspectRatio,
    this.showSkeleton = true,
    this.trajectoryOverlay,
  });

  @override
  Widget build(BuildContext context) {
    final p = IsyaraPalette.of(context);
    final ctrl = controller;
    final ready =
        isReady && ctrl != null && ctrl.value.isInitialized && ctrl.value.previewSize != null;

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
              child: CameraPreview(
                ctrl,
                child: showSkeleton
                    ? SizedBox.expand(
                        child: CustomPaint(
                          painter: SkeletonLandmarkPainter(
                            hands: hands2D,
                            frameAspectRatio: frameAspectRatio,
                            palette: p,
                          ),
                        ),
                      )
                    : null,
              ),
            ),
          ),
          if (trajectoryOverlay != null) IgnorePointer(child: trajectoryOverlay!),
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
          if (showSkeleton && hands2D.isNotEmpty)
            IgnorePointer(
              child: SizedBox.expand(
                child: CustomPaint(
                  painter: SkeletonLandmarkPainter(
                    hands: hands2D,
                    frameAspectRatio: frameAspectRatio,
                    palette: p,
                  ),
                ),
              ),
            ),
          if (trajectoryOverlay != null) IgnorePointer(child: trajectoryOverlay!),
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
