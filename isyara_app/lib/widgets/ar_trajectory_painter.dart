import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/isyara_theme.dart';

/// Paints an augmented-reality BISINDO trajectory guide over a camera viewport:
/// translucent directional ribbon, arrow chevrons, start/end target zone rings,
/// and an animated guide dot driven by [progress] (0..1).
class ArTrajectoryPainter extends CustomPainter {
  final List<Offset> trajectoryPoints;
  final double progress;
  final IsyaraPalette palette;
  final bool highlightWarning;
  final bool curved;

  const ArTrajectoryPainter({
    required this.trajectoryPoints,
    required this.progress,
    required this.palette,
    this.highlightWarning = false,
    this.curved = true,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (trajectoryPoints.isEmpty || size.isEmpty) return;

    final scaled = trajectoryPoints
        .map((pt) => Offset(pt.dx * size.width, pt.dy * size.height))
        .toList();

    final Color ribbonColor =
        highlightWarning ? palette.error : palette.secondary;
    final Color accentColor =
        highlightWarning ? palette.streak : palette.primaryBright;
    final Color ringBorderColor =
        highlightWarning ? palette.error : palette.primaryBright;

    final path = _buildPath(scaled);

    // 1. Accessible Curved / Straight Directional Ribbon + Arrow Chevrons
    if (scaled.length >= 2) {
      final ribbonPaint = Paint()
        ..color = ribbonColor.withValues(alpha: 0.26)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 14
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(path, ribbonPaint);

      final guideLinePaint = Paint()
        ..color = accentColor.withValues(alpha: 0.92)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(path, guideLinePaint);

      // Draw directional chevrons along each segment midpoint
      for (var i = 0; i < scaled.length - 1; i++) {
        final a = scaled[i];
        final b = scaled[i + 1];
        if ((b - a).distance < 16) continue;
        final mid = Offset.lerp(a, b, 0.55)!;
        final angle = math.atan2(b.dy - a.dy, b.dx - a.dx);
        _drawChevron(canvas, mid, angle, accentColor);
      }
    }

    // 2. Numbered Point-to-Point Accessible Guide Nodes (1, 2, 3...)
    for (var i = 0; i < scaled.length; i++) {
      final pt = scaled[i];
      final isFirst = i == 0;
      final isLast = i == scaled.length - 1;
      final nodeStroke = isFirst
          ? ribbonColor
          : (isLast ? ringBorderColor : accentColor);
      _drawNumberedNode(
        canvas: canvas,
        center: pt,
        index: i + 1,
        fillColor: palette.surface.withValues(alpha: 0.92),
        strokeColor: nodeStroke,
        highlightEnd: isLast && scaled.length >= 2,
      );
    }

    // 3. Animated Guide Dot along exact curve/segment metric
    final dotPos = _samplePathPoint(path, scaled, progress.clamp(0.0, 1.0));
    canvas.drawCircle(
      dotPos,
      15,
      Paint()..color = accentColor.withValues(alpha: 0.32),
    );
    canvas.drawCircle(
      dotPos,
      10,
      Paint()..color = accentColor,
    );
    canvas.drawCircle(
      dotPos,
      10,
      Paint()
        ..color = palette.surface
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
  }

  Path _buildPath(List<Offset> scaled) {
    final path = Path()..moveTo(scaled.first.dx, scaled.first.dy);
    if (scaled.length == 1) return path;
    if (!curved || scaled.length < 3) {
      for (var i = 1; i < scaled.length; i++) {
        path.lineTo(scaled[i].dx, scaled[i].dy);
      }
      return path;
    }
    for (var i = 1; i < scaled.length - 1; i++) {
      final mid = Offset(
        (scaled[i].dx + scaled[i + 1].dx) / 2,
        (scaled[i].dy + scaled[i + 1].dy) / 2,
      );
      path.quadraticBezierTo(scaled[i].dx, scaled[i].dy, mid.dx, mid.dy);
    }
    path.lineTo(scaled.last.dx, scaled.last.dy);
    return path;
  }

  void _drawNumberedNode({
    required Canvas canvas,
    required Offset center,
    required int index,
    required Color fillColor,
    required Color strokeColor,
    required bool highlightEnd,
  }) {
    const double radius = 14;
    if (highlightEnd) {
      canvas.drawCircle(
        center,
        20,
        Paint()..color = strokeColor.withValues(alpha: 0.22),
      );
    }
    canvas.drawCircle(center, radius, Paint()..color = fillColor);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = strokeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
    final tp = TextPainter(
      text: TextSpan(
        text: '$index',
        style: TextStyle(
          color: strokeColor,
          fontSize: 12,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(center.dx - tp.width / 2, center.dy - tp.height / 2));
  }

  void _drawChevron(Canvas canvas, Offset center, double angle, Color color) {
    const double arm = 8.0;
    const double spread = 0.58;
    final p1 = Offset(
      center.dx - arm * math.cos(angle - spread),
      center.dy - arm * math.sin(angle - spread),
    );
    final p2 = Offset(
      center.dx - arm * math.cos(angle + spread),
      center.dy - arm * math.sin(angle + spread),
    );
    final chevronPath = Path()
      ..moveTo(p1.dx, p1.dy)
      ..lineTo(center.dx, center.dy)
      ..lineTo(p2.dx, p2.dy);

    canvas.drawPath(
      chevronPath,
      Paint()
        ..color = palette.surface.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(
      chevronPath,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  Offset _samplePathPoint(Path path, List<Offset> points, double t) {
    final metrics = path.computeMetrics().toList();
    if (metrics.isEmpty) return points.first;
    final totalLength = metrics.fold<double>(0, (sum, m) => sum + m.length);
    if (totalLength <= 0.001) return points.first;
    var remaining = t * totalLength;
    for (final metric in metrics) {
      if (remaining <= metric.length) {
        return metric.getTangentForOffset(remaining)?.position ?? points.first;
      }
      remaining -= metric.length;
    }
    return points.last;
  }

  @override
  bool shouldRepaint(covariant ArTrajectoryPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.highlightWarning != highlightWarning ||
        oldDelegate.curved != curved ||
        oldDelegate.palette.isHighContrast != palette.isHighContrast ||
        oldDelegate.palette.isDark != palette.isDark ||
        oldDelegate.trajectoryPoints != trajectoryPoints;
  }
}

/// Paints normalized (0..1) 1-hand or 2-hand skeleton bones and landmark joints over a camera preview.
class SkeletonLandmarkPainter extends CustomPainter {
  final List<List<Offset>> hands;
  final double? frameAspectRatio;
  final IsyaraPalette palette;

  const SkeletonLandmarkPainter({
    required this.hands,
    this.frameAspectRatio,
    required this.palette,
  });

  static const List<List<int>> _mediaPipe21Chains = [
    [0, 1, 2, 3, 4],
    [0, 5, 6, 7, 8],
    [0, 9, 10, 11, 12],
    [0, 13, 14, 15, 16],
    [0, 17, 18, 19, 20],
    [5, 9, 13, 17],
  ];

  static const List<List<int>> _compact10Chains = [
    [0, 1, 2, 3],
    [1, 4, 5],
    [1, 6, 7],
    [1, 8, 9],
  ];

  Offset _mapPoint(Offset pt, Size size) {
    final srcAspect = frameAspectRatio;
    if (srcAspect == null || srcAspect <= 0 || size.height <= 0) {
      return Offset(pt.dx * size.width, pt.dy * size.height);
    }
    final previewAspect = size.width / size.height;
    if ((srcAspect - previewAspect).abs() < 0.02) {
      return Offset(pt.dx * size.width, pt.dy * size.height);
    }
    double nx;
    double ny;
    if (srcAspect > previewAspect) {
      nx = (pt.dx - 0.5) * (srcAspect / previewAspect) + 0.5;
      ny = pt.dy;
    } else {
      nx = pt.dx;
      ny = (pt.dy - 0.5) * (previewAspect / srcAspect) + 0.5;
    }
    return Offset(nx * size.width, ny * size.height);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (hands.isEmpty || size.isEmpty) return;

    final outlineBonePaint = Paint()
      ..color = palette.surface.withValues(alpha: 0.78)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final jointStroke = Paint()
      ..color = palette.surface
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    for (var h = 0; h < hands.length; h++) {
      final rawPts = hands[h];
      if (rawPts.isEmpty) continue;

      final scaled = rawPts.map((pt) => _mapPoint(pt, size)).toList();
      final isFirstHand = h == 0;

      final bonePaint = Paint()
        ..color = isFirstHand ? palette.primaryHighlight : palette.secondary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;

      final jointFill = Paint()
        ..color = isFirstHand ? palette.primaryBright : palette.secondary;

      void drawChain(List<int> indices) {
        if (indices.length < 2) return;
        final path = Path();
        var started = false;
        for (final idx in indices) {
          if (idx >= scaled.length) return;
          final pt = scaled[idx];
          if (!started) {
            path.moveTo(pt.dx, pt.dy);
            started = true;
          } else {
            path.lineTo(pt.dx, pt.dy);
          }
        }
        if (started) {
          canvas.drawPath(path, outlineBonePaint);
          canvas.drawPath(path, bonePaint);
        }
      }

      if (scaled.length >= 21) {
        for (final chain in _mediaPipe21Chains) {
          drawChain(chain);
        }
      } else if (scaled.length >= 10) {
        for (final chain in _compact10Chains) {
          drawChain(chain);
        }
      } else if (scaled.length >= 2) {
        drawChain(List<int>.generate(scaled.length, (i) => i));
      }

      for (var i = 0; i < scaled.length; i++) {
        final radius = i % 4 == 0 ? 5.0 : 4.0;
        canvas.drawCircle(scaled[i], radius, jointFill);
        canvas.drawCircle(scaled[i], radius, jointStroke);
      }
    }
  }

  @override
  bool shouldRepaint(covariant SkeletonLandmarkPainter oldDelegate) {
    return oldDelegate.hands != hands ||
        oldDelegate.frameAspectRatio != frameAspectRatio ||
        oldDelegate.palette.isHighContrast != palette.isHighContrast;
  }
}
