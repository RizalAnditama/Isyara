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

  const ArTrajectoryPainter({
    required this.trajectoryPoints,
    required this.progress,
    required this.palette,
    this.highlightWarning = false,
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

    // 1. Start and End Target Zone Rings
    final start = scaled.first;
    final end = scaled.last;

    _drawTargetRing(
      canvas: canvas,
      center: start,
      outerRadius: 16,
      innerRadius: 7,
      fillColor: palette.surface.withValues(alpha: 0.35),
      strokeColor: ribbonColor,
    );

    if (scaled.length >= 2) {
      _drawTargetRing(
        canvas: canvas,
        center: end,
        outerRadius: 20,
        innerRadius: 10,
        fillColor: accentColor.withValues(alpha: 0.25),
        strokeColor: ringBorderColor,
      );
    }

    // 2. Translucent Directional Ribbon + Crisp Guide Line + Arrow Chevrons
    if (scaled.length >= 2) {
      final path = Path()..moveTo(scaled.first.dx, scaled.first.dy);
      for (var i = 1; i < scaled.length; i++) {
        path.lineTo(scaled[i].dx, scaled[i].dy);
      }

      final ribbonPaint = Paint()
        ..color = ribbonColor.withValues(alpha: 0.28)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 14
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(path, ribbonPaint);

      final guideLinePaint = Paint()
        ..color = accentColor.withValues(alpha: 0.9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(path, guideLinePaint);

      // Draw directional chevrons along each segment midpoint & near end
      for (var i = 0; i < scaled.length - 1; i++) {
        final a = scaled[i];
        final b = scaled[i + 1];
        if ((b - a).distance < 12) continue;
        final mid = Offset.lerp(a, b, 0.55)!;
        final angle = math.atan2(b.dy - a.dy, b.dx - a.dx);
        _drawChevron(canvas, mid, angle, accentColor);
      }
    }

    // 3. Animated Guide Dot along trajectory
    final dotPos = _samplePoint(scaled, progress.clamp(0.0, 1.0));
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

  void _drawTargetRing({
    required Canvas canvas,
    required Offset center,
    required double outerRadius,
    required double innerRadius,
    required Color fillColor,
    required Color strokeColor,
  }) {
    canvas.drawCircle(center, outerRadius, Paint()..color = fillColor);
    canvas.drawCircle(
      center,
      outerRadius,
      Paint()
        ..color = strokeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
    canvas.drawCircle(
      center,
      innerRadius,
      Paint()
        ..color = strokeColor.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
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

  Offset _samplePoint(List<Offset> points, double t) {
    if (points.length == 1) return points.first;
    final seg = t * (points.length - 1);
    final idx = seg.floor().clamp(0, points.length - 2);
    final frac = seg - idx;
    return Offset.lerp(points[idx], points[idx + 1], frac)!;
  }

  @override
  bool shouldRepaint(covariant ArTrajectoryPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.highlightWarning != highlightWarning ||
        oldDelegate.palette.isHighContrast != palette.isHighContrast ||
        oldDelegate.trajectoryPoints != trajectoryPoints;
  }
}

/// Paints normalized (0..1) hand skeleton bones and landmark joints over a camera preview.
class SkeletonLandmarkPainter extends CustomPainter {
  final List<Offset> handPoints;
  final IsyaraPalette palette;

  const SkeletonLandmarkPainter({
    required this.handPoints,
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

  @override
  void paint(Canvas canvas, Size size) {
    if (handPoints.isEmpty || size.isEmpty) return;

    final scaled = handPoints
        .map((pt) => Offset(pt.dx * size.width, pt.dy * size.height))
        .toList();

    final outlineBonePaint = Paint()
      ..color = palette.surface.withValues(alpha: 0.7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final bonePaint = Paint()
      ..color = palette.primaryHighlight
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    void drawChain(List<int> indices, int offset) {
      if (indices.length < 2) return;
      final path = Path();
      var started = false;
      for (final rawIdx in indices) {
        final idx = offset + rawIdx;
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
        drawChain(chain, 0);
      }
      if (scaled.length >= 42) {
        for (final chain in _mediaPipe21Chains) {
          drawChain(chain, 21);
        }
      }
    } else if (scaled.length >= 10) {
      for (final chain in _compact10Chains) {
        drawChain(chain, 0);
      }
    } else if (scaled.length >= 2) {
      drawChain(List<int>.generate(scaled.length, (i) => i), 0);
    }

    final jointFill = Paint()..color = palette.primaryBright;
    final jointStroke = Paint()
      ..color = palette.surface
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    for (var i = 0; i < scaled.length; i++) {
      final radius = i % 4 == 0 ? 5.0 : 4.0;
      canvas.drawCircle(scaled[i], radius, jointFill);
      canvas.drawCircle(scaled[i], radius, jointStroke);
    }
  }

  @override
  bool shouldRepaint(covariant SkeletonLandmarkPainter oldDelegate) {
    return oldDelegate.handPoints != handPoints ||
        oldDelegate.palette.isHighContrast != palette.isHighContrast;
  }
}
