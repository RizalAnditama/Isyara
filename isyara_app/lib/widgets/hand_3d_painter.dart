import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/recognition_models.dart';
import '../theme/isyara_theme.dart';

class _BoneSegment3D {
  final int a;
  final int b;
  final double baseRadius;
  final double tipRadius;

  const _BoneSegment3D(this.a, this.b, this.baseRadius, this.tipRadius);
}

class _ProjectedBone {
  final Offset pA;
  final Offset pB;
  final double avgZ;
  final double rA;
  final double rB;
  final bool isTip;

  const _ProjectedBone({
    required this.pA,
    required this.pB,
    required this.avgZ,
    required this.rA,
    required this.rB,
    required this.isTip,
  });
}

/// Renders volumetric 3D shaded hands (palm volume, depth-sorted tapered cylindrical
/// fingers with Lambertian directional lighting, specular ridge, and soft joints)
/// over 21 MediaPipe 3D hand landmarks, with optional subtle upper-body pose framing.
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
    this.opacity = 0.72,
    this.isGhostGuide = false,
    required this.palette,
  });

  static const List<_BoneSegment3D> _handSegments = [
    // Thumb
    _BoneSegment3D(1, 2, 1.05, 0.92),
    _BoneSegment3D(2, 3, 0.90, 0.78),
    _BoneSegment3D(3, 4, 0.76, 0.64),
    // Index
    _BoneSegment3D(5, 6, 0.88, 0.76),
    _BoneSegment3D(6, 7, 0.74, 0.64),
    _BoneSegment3D(7, 8, 0.62, 0.54),
    // Middle
    _BoneSegment3D(9, 10, 0.90, 0.78),
    _BoneSegment3D(10, 11, 0.76, 0.66),
    _BoneSegment3D(11, 12, 0.64, 0.55),
    // Ring
    _BoneSegment3D(13, 14, 0.84, 0.72),
    _BoneSegment3D(14, 15, 0.70, 0.60),
    _BoneSegment3D(15, 16, 0.58, 0.50),
    // Pinky
    _BoneSegment3D(17, 18, 0.76, 0.64),
    _BoneSegment3D(18, 19, 0.62, 0.54),
    _BoneSegment3D(19, 20, 0.52, 0.44),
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

  (Color highlight, Color base, Color shadow, Color rim) _handColors(
    int handIndex,
  ) {
    if (isGhostGuide) {
      return (
        const Color(0xFFFFFFFF),
        const Color(0xFF7BE0FF),
        const Color(0xFF0088CC),
        const Color(0xFFFFFFFF),
      );
    }
    if (palette.isHighContrast) {
      return handIndex == 0
          ? (
              const Color(0xFFA6FFC8),
              palette.primary,
              const Color(0xFF007A3D),
              Colors.white,
            )
          : (
              const Color(0xFFB3E8FF),
              palette.secondary,
              const Color(0xFF02689E),
              Colors.white,
            );
    }
    if (handIndex == 0) {
      return (
        const Color(0xFFB5FF5E),
        const Color(0xFF58CC02),
        const Color(0xFF2E7D00),
        const Color(0xFFFFFFFF),
      );
    }
    return (
      const Color(0xFF8BE2FF),
      const Color(0xFF1CB0F6),
      const Color(0xFF006499),
      const Color(0xFFFFFFFF),
    );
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
      _paintVolumetricHand(canvas, size, raw, colorSlot, isGhostGuide ? '' : label);
    }
  }

  void _paintSubtlePoseArms(Canvas canvas, Size size) {
    // pose2D indices: 0=nose, 1=L-shoulder, 2=R-shoulder, 3=L-elbow, 4=R-elbow, 5=L-wrist, 6=R-wrist
    bool valid(Offset o) => o.dx > 0.001 && o.dy > 0.001 && o.dx < 1.0 && o.dy < 1.0;

    final armPaint = Paint()
      ..color = palette.secondary.withValues(alpha: (opacity * 0.28).clamp(0.05, 0.35))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final chains = [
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

  void _paintVolumetricHand(
    Canvas canvas,
    Size size,
    List<HandLandmark3D> raw,
    int handIndex,
    String handednessLabel,
  ) {
    final pts = raw
        .map((lm) => _mapPoint(lm.x, lm.y, size))
        .toList(growable: false);

    final wrist = pts[0];
    final middleMcp = pts[9];
    final indexMcp = pts[5];
    final pinkyMcp = pts[17];

    final palmLen = math.max(18.0, (middleMcp - wrist).distance);
    final palmWidth = math.max(14.0, (pinkyMcp - indexMcp).distance);
    final unitRadius =
        ((palmLen * 0.145) + (palmWidth * 0.19)).clamp(4.2, 22.0);

    final (hiCol, baseCol, shdCol, rimCol) = _handColors(handIndex);

    // 1. Soft 3D Palm Cushion + Thumb Thenar Muscle Pad
    final palmPath = _buildSmoothPalmPath(pts, padding: unitRadius * 0.72);
    final shadowShift = Offset(unitRadius * 0.2, unitRadius * 0.3);

    canvas.save();
    canvas.translate(shadowShift.dx, shadowShift.dy);
    canvas.drawPath(
      palmPath,
      Paint()
        ..color = Colors.black.withValues(alpha: (0.20 * opacity).clamp(0.0, 0.35))
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.restore();

    final palmBounds = palmPath.getBounds();
    final palmGrad = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          hiCol.withValues(alpha: opacity),
          baseCol.withValues(alpha: opacity),
          shdCol.withValues(alpha: opacity),
        ],
        stops: const [0.0, 0.55, 1.0],
      ).createShader(palmBounds);
    canvas.drawPath(palmPath, palmGrad);

    // Subtle metacarpal knuckle highlight ridge across 5-9-13-17
    final ridgePath = Path()
      ..moveTo(pts[5].dx, pts[5].dy)
      ..quadraticBezierTo(pts[9].dx, pts[9].dy, pts[13].dx, pts[13].dy)
      ..lineTo(pts[17].dx, pts[17].dy);
    canvas.drawPath(
      ridgePath,
      Paint()
        ..color = hiCol.withValues(alpha: (0.45 * opacity).clamp(0.0, 1.0))
        ..style = PaintingStyle.stroke
        ..strokeWidth = unitRadius * 0.55
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    canvas.drawPath(
      palmPath,
      Paint()
        ..color = rimCol.withValues(alpha: (0.45 * opacity).clamp(0.0, 1.0))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );

    // Thumb base web cushion (0 -> 1 -> 2)
    _drawTaperedCylinder(
      canvas: canvas,
      pA: pts[0],
      pB: pts[1],
      rA: unitRadius * 1.15,
      rB: unitRadius * 1.05,
      lightFactor: 0.72,
      hiCol: hiCol,
      baseCol: baseCol,
      shdCol: shdCol,
      rimCol: rimCol,
      drawTipCap: false,
    );

    // 2. Depth-sorted 3D Tapered Finger Capsules
    final projected = <_ProjectedBone>[];
    for (final seg in _handSegments) {
      final zA = raw[seg.a].z;
      final zB = raw[seg.b].z;
      final avgZ = (zA + zB) * 0.5;
      // Depth perspective boost: closer (negative z) appears slightly larger
      final perspA = (1.0 - zA * 1.35).clamp(0.82, 1.24);
      final perspB = (1.0 - zB * 1.35).clamp(0.82, 1.24);

      projected.add(
        _ProjectedBone(
          pA: pts[seg.a],
          pB: pts[seg.b],
          avgZ: avgZ,
          rA: unitRadius * seg.baseRadius * perspA,
          rB: unitRadius * seg.tipRadius * perspB,
          isTip: _tipNodes.contains(seg.b),
        ),
      );
    }

    // Painter's algorithm: higher Z (farther away) rendered first, lower Z (closer) on top
    projected.sort((x, y) => y.avgZ.compareTo(x.avgZ));

    for (final bone in projected) {
      final depthShade = (0.85 - bone.avgZ * 1.8).clamp(0.45, 1.0);
      _drawTaperedCylinder(
        canvas: canvas,
        pA: bone.pA,
        pB: bone.pB,
        rA: bone.rA,
        rB: bone.rB,
        lightFactor: depthShade,
        hiCol: hiCol,
        baseCol: baseCol,
        shdCol: shdCol,
        rimCol: rimCol,
        drawTipCap: bone.isTip,
      );
    }

    if (handednessLabel.isNotEmpty) {
      final letter = handednessLabel == 'Left' ? 'L' : 'R';
      final badgeR = math.max(9.0, unitRadius * 1.05);
      canvas.drawCircle(
        wrist,
        badgeR,
        Paint()..color = shdCol.withValues(alpha: (0.9 * opacity).clamp(0.0, 1.0)),
      );
      canvas.drawCircle(
        wrist,
        badgeR,
        Paint()
          ..color = rimCol.withValues(alpha: (0.85 * opacity).clamp(0.0, 1.0))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: letter,
          style: TextStyle(
            fontFamily: 'Nunito',
            fontSize: badgeR * 1.18,
            fontWeight: FontWeight.w900,
            color: Colors.white.withValues(alpha: opacity.clamp(0.0, 1.0)),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, wrist - Offset(tp.width * 0.5, tp.height * 0.5));
    }
  }

  Path _buildSmoothPalmPath(List<Offset> pts, {required double padding}) {
    final cx = _palmIndices.map((i) => pts[i].dx).reduce((a, b) => a + b) /
        _palmIndices.length;
    final cy = _palmIndices.map((i) => pts[i].dy).reduce((a, b) => a + b) /
        _palmIndices.length;
    final center = Offset(cx, cy);

    Offset expand(Offset pt, double pad) {
      final diff = pt - center;
      final dist = diff.distance;
      if (dist < 1e-3) return pt;
      return pt + diff / dist * pad;
    }

    final poly = [
      expand(pts[0], padding * 0.75),
      expand(pts[1], padding * 0.65),
      expand(pts[2], padding * 0.55),
      expand(pts[5], padding * 0.90),
      expand(pts[9], padding * 0.80),
      expand(pts[13], padding * 0.80),
      expand(pts[17], padding * 0.92),
    ];

    final path = Path();
    final firstMid = Offset.lerp(poly.last, poly.first, 0.5)!;
    path.moveTo(firstMid.dx, firstMid.dy);
    for (var i = 0; i < poly.length; i++) {
      final curr = poly[i];
      final next = poly[(i + 1) % poly.length];
      final mid = Offset.lerp(curr, next, 0.5)!;
      path.quadraticBezierTo(curr.dx, curr.dy, mid.dx, mid.dy);
    }
    path.close();
    return path;
  }

  void _drawTaperedCylinder({
    required Canvas canvas,
    required Offset pA,
    required Offset pB,
    required double rA,
    required double rB,
    required double lightFactor,
    required Color hiCol,
    required Color baseCol,
    required Color shdCol,
    required Color rimCol,
    required bool drawTipCap,
  }) {
    final delta = pB - pA;
    final len = delta.distance;
    if (len < 1.0) return;

    final dir = delta / len;
    final perp = Offset(-dir.dy, dir.dx);

    final a1 = pA + perp * rA;
    final a2 = pA - perp * rA;
    final b1 = pB + perp * rB;
    final b2 = pB - perp * rB;

    final capsule = Path()
      ..moveTo(a1.dx, a1.dy)
      ..lineTo(b1.dx, b1.dy)
      ..arcToPoint(b2, radius: Radius.circular(rB), clockwise: false)
      ..lineTo(a2.dx, a2.dy)
      ..arcToPoint(a1, radius: Radius.circular(rA), clockwise: false)
      ..close();

    // Soft ambient shadow behind capsule
    canvas.save();
    canvas.translate(1.5, 2.5);
    canvas.drawPath(
      capsule,
      Paint()
        ..color = Colors.black.withValues(alpha: (0.16 * opacity).clamp(0.0, 0.3)),
    );
    canvas.restore();

    // Cylindrical perpendicular shading across segment
    final litMid = Color.lerp(shdCol, hiCol, lightFactor)!;
    final baseMid = Color.lerp(shdCol, baseCol, lightFactor)!;

    final mid = Offset.lerp(pA, pB, 0.5)!;
    final maxR = math.max(rA, rB) * 1.15;
    final gradRect = Rect.fromCenter(center: mid, width: maxR * 2, height: maxR * 2);

    canvas.drawPath(
      capsule,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment(-perp.dx, -perp.dy),
          end: Alignment(perp.dx, perp.dy),
          colors: [
            litMid.withValues(alpha: opacity),
            baseMid.withValues(alpha: opacity),
            shdCol.withValues(alpha: opacity),
          ],
          stops: const [0.0, 0.52, 1.0],
        ).createShader(gradRect),
    );

    // Specular highlight strip on lit side
    final specStart = Offset.lerp(pA, pB, 0.14)! - perp * rA * 0.36;
    final specEnd = Offset.lerp(pA, pB, 0.84)! - perp * rB * 0.36;
    canvas.drawLine(
      specStart,
      specEnd,
      Paint()
        ..color = Colors.white.withValues(alpha: (0.42 * opacity * lightFactor).clamp(0.0, 0.6))
        ..strokeWidth = math.max(1.2, rB * 0.32)
        ..strokeCap = StrokeCap.round,
    );

    // Subtle knuckle joint crease at pA
    canvas.drawCircle(
      pA,
      rA * 0.96,
      Paint()
        ..color = baseMid.withValues(alpha: (0.55 * opacity).clamp(0.0, 1.0)),
    );

    // Fingertip dome highlight
    if (drawTipCap) {
      canvas.drawCircle(
        pB - perp * rB * 0.18,
        rB * 0.62,
        Paint()
          ..color = Colors.white.withValues(alpha: (0.35 * opacity).clamp(0.0, 0.5)),
      );
    }

    // Crisp rim outline
    canvas.drawPath(
      capsule,
      Paint()
        ..color = rimCol.withValues(alpha: (0.36 * opacity).clamp(0.0, 0.7))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.25,
    );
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
