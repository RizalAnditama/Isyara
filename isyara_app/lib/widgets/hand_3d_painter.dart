import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/recognition_models.dart';
import '../theme/isyara_theme.dart';

class _BoneEdge {
  final int a;
  final int b;
  final bool isDistal;

  const _BoneEdge(this.a, this.b, {this.isDistal = false});
}

/// Renders a slim, screen-space AR 3D skeleton over 21 MediaPipe landmarks
/// (translucent palm outline, sleek tapered rounded finger segments, small joint
/// markers, and a compact R/L wrist indicator) without obstructing the user's hand.
class Hand3DMeshPainter extends CustomPainter {
  final List<List<HandLandmark3D>> hands;
  final List<String> handedness;
  final List<Offset> pose2D;
  final double? frameAspectRatio;
  final double opacity;
  final bool isGhostGuide;
  final IsyaraPalette palette;

  const Hand3DMeshPainter({
    required this.hands,
    this.handedness = const [],
    this.pose2D = const [],
    this.frameAspectRatio,
    this.opacity = 0.78,
    this.isGhostGuide = false,
    required this.palette,
  });

  static const List<_BoneEdge> _edges = [
    // Thumb
    _BoneEdge(0, 1),
    _BoneEdge(1, 2),
    _BoneEdge(2, 3, isDistal: true),
    _BoneEdge(3, 4, isDistal: true),
    // Index
    _BoneEdge(0, 5),
    _BoneEdge(5, 6),
    _BoneEdge(6, 7, isDistal: true),
    _BoneEdge(7, 8, isDistal: true),
    // Middle
    _BoneEdge(0, 9),
    _BoneEdge(9, 10),
    _BoneEdge(10, 11, isDistal: true),
    _BoneEdge(11, 12, isDistal: true),
    // Ring
    _BoneEdge(0, 13),
    _BoneEdge(13, 14),
    _BoneEdge(14, 15, isDistal: true),
    _BoneEdge(15, 16, isDistal: true),
    // Pinky
    _BoneEdge(0, 17),
    _BoneEdge(17, 18),
    _BoneEdge(18, 19, isDistal: true),
    _BoneEdge(19, 20, isDistal: true),
    // Knuckle arch
    _BoneEdge(5, 9),
    _BoneEdge(9, 13),
    _BoneEdge(13, 17),
  ];

  static const Set<int> _tipNodes = {4, 8, 12, 16, 20};
  static const List<int> _palmIndices = [0, 1, 2, 5, 9, 13, 17];

  Offset _mapPoint(double dx, double dy, Size size) {
    final srcAspect = frameAspectRatio;
    if (srcAspect == null || srcAspect <= 0 || size.height <= 0) {
      return Offset(dx * size.width, dy * size.height);
    }
    final previewAspect = size.width / size.height;
    if ((srcAspect - previewAspect).abs() < 0.02) {
      return Offset(dx * size.width, dy * size.height);
    }
    double nx;
    double ny;
    if (srcAspect > previewAspect) {
      nx = (dx - 0.5) * (srcAspect / previewAspect) + 0.5;
      ny = dy;
    } else {
      nx = dx;
      ny = (dy - 0.5) * (previewAspect / srcAspect) + 0.5;
    }
    return Offset(nx * size.width, ny * size.height);
  }

  (Color base, Color shadow) _handColors(int handIndex) {
    if (isGhostGuide) {
      return (const Color(0xFF7BE0FF), const Color(0xFF0088CC));
    }
    if (palette.isHighContrast) {
      return handIndex == 0
          ? (palette.primary, const Color(0xFF007A3D))
          : (palette.secondary, const Color(0xFF02689E));
    }
    if (handIndex == 0) {
      return (const Color(0xFF58CC02), const Color(0xFF2E7D00));
    }
    return (const Color(0xFF1CB0F6), const Color(0xFF006499));
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    if (pose2D.length >= 7 && !isGhostGuide) {
      _paintSubtlePoseArms(canvas, size);
    }

    for (var h = 0; h < hands.length; h++) {
      final raw = hands[h];
      if (raw.length < 21) continue;
      final label = h < handedness.length
          ? handedness[h]
          : (h == 0 ? 'Right' : 'Left');
      final colorSlot = label == 'Left' ? 1 : 0;
      _paintSlimSkeleton(canvas, size, raw, colorSlot, isGhostGuide ? '' : label);
    }
  }

  void _paintSubtlePoseArms(Canvas canvas, Size size) {
    bool valid(Offset o) =>
        o.dx > 0.001 && o.dy > 0.001 && o.dx < 1.0 && o.dy < 1.0;

    final armPaint = Paint()
      ..color = palette.secondary.withValues(alpha: (opacity * 0.24).clamp(0.05, 0.28))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    const chains = [
      [1, 2],
      [1, 3, 5],
      [2, 4, 6],
    ];
    for (final chain in chains) {
      final path = Path();
      var count = 0;
      for (final idx in chain) {
        final raw = pose2D[idx];
        if (!valid(raw)) {
          count = 0;
          break;
        }
        final p = _mapPoint(raw.dx, raw.dy, size);
        if (count == 0) {
          path.moveTo(p.dx, p.dy);
        } else {
          path.lineTo(p.dx, p.dy);
        }
        count++;
      }
      if (count >= 2) {
        canvas.drawPath(path, armPaint);
      }
    }
  }

  void _paintSlimSkeleton(
    Canvas canvas,
    Size size,
    List<HandLandmark3D> raw,
    int handIndex,
    String handednessLabel,
  ) {
    final pts = raw
        .map((lm) => _mapPoint(lm.x, lm.y, size))
        .toList(growable: false);

    final indexMcp = pts[5];
    final pinkyMcp = pts[17];
    final palmWidth = math.max(12.0, (pinkyMcp - indexMcp).distance);
    final boneWidth = (palmWidth * 0.030).clamp(2.0, 3.6);
    final dotRadius = (boneWidth * 0.72).clamp(1.8, 3.0);

    final (baseCol, shdCol) = _handColors(handIndex);

    // Subtle translucent palm boundary (zero expansion padding)
    final palmPath = Path()..moveTo(pts[_palmIndices.first].dx, pts[_palmIndices.first].dy);
    for (var i = 1; i < _palmIndices.length; i++) {
      final p = pts[_palmIndices[i]];
      palmPath.lineTo(p.dx, p.dy);
    }
    palmPath.close();

    canvas.drawPath(
      palmPath,
      Paint()
        ..color = baseCol.withValues(alpha: (0.10 * opacity).clamp(0.02, 0.14)),
    );
    canvas.drawPath(
      palmPath,
      Paint()
        ..color = baseCol.withValues(alpha: (0.48 * opacity).clamp(0.15, 0.65))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeJoin = StrokeJoin.round,
    );

    // Depth-sorted sleek skeleton edges
    final sortedEdges = List<_BoneEdge>.from(_edges)
      ..sort((x, y) {
        final zx = (raw[x.a].z + raw[x.b].z) * 0.5;
        final zy = (raw[y.a].z + raw[y.b].z) * 0.5;
        return zy.compareTo(zx);
      });

    for (final edge in sortedEdges) {
      final avgZ = (raw[edge.a].z + raw[edge.b].z) * 0.5;
      final depthShade = (0.95 - avgZ * 1.4).clamp(0.55, 1.0);
      final col = Color.lerp(shdCol, baseCol, depthShade)!;
      final strokeW = edge.isDistal ? boneWidth * 0.72 : boneWidth;
      canvas.drawLine(
        pts[edge.a],
        pts[edge.b],
        Paint()
          ..color = col.withValues(alpha: (0.88 * opacity).clamp(0.25, 0.92))
          ..strokeWidth = strokeW
          ..strokeCap = StrokeCap.round,
      );
    }

    // Crisp joint dots + subtle white fingertip tips
    final jointFill = Paint()
      ..color = baseCol.withValues(alpha: (0.92 * opacity).clamp(0.35, 0.96));
    final jointOutline = Paint()
      ..color = Colors.white.withValues(alpha: (0.85 * opacity).clamp(0.25, 0.92))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    final tipDotPaint = Paint()
      ..color = Colors.white.withValues(alpha: (0.92 * opacity).clamp(0.35, 0.98));

    for (var i = 0; i < pts.length; i++) {
      final pt = pts[i];
      canvas.drawCircle(pt, dotRadius, jointFill);
      canvas.drawCircle(pt, dotRadius, jointOutline);
      if (_tipNodes.contains(i)) {
        canvas.drawCircle(pt, 1.4, tipDotPaint);
      }
    }

    // Compact wrist R/L indicator
    if (handednessLabel.isNotEmpty) {
      final wrist = pts[0];
      final letter = handednessLabel == 'Left' ? 'L' : 'R';
      const badgeR = 8.5;
      canvas.drawCircle(
        wrist,
        badgeR,
        Paint()..color = shdCol.withValues(alpha: (0.90 * opacity).clamp(0.3, 0.95)),
      );
      canvas.drawCircle(
        wrist,
        badgeR,
        Paint()
          ..color = Colors.white.withValues(alpha: (0.90 * opacity).clamp(0.3, 0.95))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: letter,
          style: TextStyle(
            fontFamily: 'Nunito',
            fontSize: 10.0,
            fontWeight: FontWeight.w900,
            color: Colors.white.withValues(alpha: opacity.clamp(0.3, 1.0)),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, wrist - Offset(tp.width * 0.5, tp.height * 0.5));
    }
  }

  @override
  bool shouldRepaint(covariant Hand3DMeshPainter oldDelegate) {
    return oldDelegate.hands != hands ||
        oldDelegate.handedness != handedness ||
        oldDelegate.pose2D != pose2D ||
        oldDelegate.frameAspectRatio != frameAspectRatio ||
        oldDelegate.opacity != opacity ||
        oldDelegate.isGhostGuide != isGhostGuide ||
        oldDelegate.palette.isHighContrast != palette.isHighContrast;
  }
}
